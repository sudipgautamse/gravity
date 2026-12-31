/// Direct Stiffness Method (DSM) solver for 2D Trusses (2 DOF/node)
/// and 2D Rigid Frames (3 DOF/node).
///
/// Captures intermediate stiffness, transformation, fixed-end force, and
/// equilibrium vectors so [SolutionReportGenerator] can output a complete
/// textbook-style step-by-step explanation for any modeled structure.
library;

import 'dart:math' as math;

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import 'linear_solver.dart';

class DsmSolver {
  const DsmSolver._();

  static const int stationsPerMember = 24;

  static AnalysisResult solve(StructuralModel model) {
    if (model.nodes.length < 2 || model.members.isEmpty) {
      return AnalysisResult.failure(
        'Add at least 2 nodes and 1 member to run analysis.',
      );
    }

    final isFrame = model.mode == AnalysisMode.frame;
    final dpn = model.mode.dofsPerNode;

    // Sort nodes deterministically by ID for readable DOF numbering.
    final sortedNodes = [...model.nodes]..sort((a, b) => a.id.compareTo(b.id));
    final nodeIndex = <int, int>{};
    for (var i = 0; i < sortedNodes.length; i++) {
      nodeIndex[sortedNodes[i].id] = i;
    }

    final nDof = sortedNodes.length * dpn;
    final dofLabels = <String>[];
    final restrainedMask = List<bool>.filled(nDof, false);
    final appliedP = List<double>.filled(nDof, 0.0);

    for (var i = 0; i < sortedNodes.length; i++) {
      final n = sortedNodes[i];
      final base = i * dpn;
      dofLabels.add('u${n.id}');
      dofLabels.add('v${n.id}');
      restrainedMask[base] = n.support.restrainX;
      restrainedMask[base + 1] = n.support.restrainY;
      appliedP[base] = n.fx;
      appliedP[base + 1] = n.fy;
      if (isFrame) {
        dofLabels.add('θ${n.id}');
        restrainedMask[base + 2] = n.support.restrainRz;
        appliedP[base + 2] = n.mz;
      }
    }

    final freeDofs = <int>[];
    final restrainedDofs = <int>[];
    for (var i = 0; i < nDof; i++) {
      if (restrainedMask[i]) {
        restrainedDofs.add(i);
      } else {
        freeDofs.add(i);
      }
    }

    if (restrainedDofs.isEmpty) {
      return AnalysisResult.failure(
        'No supports assigned. Add pinned, roller, or fixed supports.',
      );
    }

    final minRestraints = isFrame ? 3 : 3;
    if (restrainedDofs.length < minRestraints) {
      return AnalysisResult.failure(
        'Insufficient support restraints (${restrainedDofs.length}). '
        'A stable 2D structure requires at least $minRestraints independent restraints.',
      );
    }

    // Initialize global stiffness matrix [K] and fixed-end force vector {F_fixed}.
    final globalK = List<List<double>>.generate(
      nDof,
      (_) => List<double>.filled(nDof, 0.0),
    );
    final fixedEndGlobalTotal = List<double>.filled(nDof, 0.0);

    // Precompute per-member geometry, local/global matrices, and fixed-end forces.
    final sortedMembers = [...model.members]
      ..sort((a, b) => a.id.compareTo(b.id));
    final prepared = <_PreparedMember>[];

    for (final m in sortedMembers) {
      final n1 = model.nodeById(m.startNodeId);
      final n2 = model.nodeById(m.endNodeId);
      if (n1 == null || n2 == null) {
        return AnalysisResult.failure(
          'Member ${m.displayLabel} references a missing node.',
        );
      }
      final idx1 = nodeIndex[n1.id]!;
      final idx2 = nodeIndex[n2.id]!;
      final dx = n2.x - n1.x;
      final dy = n2.y - n1.y;
      final length = math.sqrt(dx * dx + dy * dy);
      if (length < 1e-6) {
        return AnalysisResult.failure(
          'Member ${m.displayLabel} has zero length.',
        );
      }
      if (m.modulusE <= 0 || m.areaA <= 0 || (isFrame && m.inertiaI <= 0)) {
        return AnalysisResult.failure(
          'Member ${m.displayLabel} must have positive E, A${isFrame ? ', and I' : ''}.',
        );
      }

      final c = dx / length;
      final s = dy / length;
      final angleDeg = math.atan2(s, c) * 180.0 / math.pi;

      final List<int> dofIdx;
      final List<List<double>> localK;
      final List<List<double>> transformT;
      final List<double> feLocal;

      if (isFrame) {
        dofIdx = [
          idx1 * 3,
          idx1 * 3 + 1,
          idx1 * 3 + 2,
          idx2 * 3,
          idx2 * 3 + 1,
          idx2 * 3 + 2,
        ];
        final e = m.modulusE;
        final a = m.areaA;
        final iz = m.inertiaI;
        final l = length;
        final l2 = l * l;
        final l3 = l2 * l;

        final eaL = e * a / l;
        final k12 = 12.0 * e * iz / l3;
        final k6 = 6.0 * e * iz / l2;
        final k4 = 4.0 * e * iz / l;
        final k2 = 2.0 * e * iz / l;

        var elemK = [
          [eaL, 0.0, 0.0, -eaL, 0.0, 0.0],
          [0.0, k12, k6, 0.0, -k12, k6],
          [0.0, k6, k4, 0.0, -k6, k2],
          [-eaL, 0.0, 0.0, eaL, 0.0, 0.0],
          [0.0, -k12, -k6, 0.0, k12, -k6],
          [0.0, k6, k2, 0.0, -k6, k4],
        ];

        transformT = [
          [c, s, 0, 0, 0, 0],
          [-s, c, 0, 0, 0, 0],
          [0, 0, 1, 0, 0, 0],
          [0, 0, 0, c, s, 0],
          [0, 0, 0, -s, c, 0],
          [0, 0, 0, 0, 0, 1],
        ];

        var elemFe = _frameFixedEndLocal(m, l);

        // Exact static condensation for internal moment hinges (e.g. 3-hinged arch crown).
        if (m.releaseStartMoment) {
          _condenseLocalDof(elemK, elemFe, 2);
        }
        if (m.releaseEndMoment) {
          _condenseLocalDof(elemK, elemFe, 5);
        }

        localK = elemK;
        feLocal = elemFe;
      } else {
        dofIdx = [
          idx1 * 2,
          idx1 * 2 + 1,
          idx2 * 2,
          idx2 * 2 + 1,
        ];
        final eaL = m.modulusE * m.areaA / length;
        localK = [
          [eaL, 0, -eaL, 0],
          [0, 0, 0, 0],
          [-eaL, 0, eaL, 0],
          [0, 0, 0, 0],
        ];
        transformT = [
          [c, s, 0, 0],
          [-s, c, 0, 0],
          [0, 0, c, s],
          [0, 0, -s, c],
        ];
        feLocal = List<double>.filled(4, 0.0);
      }

      final tT = LinearSolver.transpose(transformT);
      final kGlobal = LinearSolver.matMul(tT, LinearSolver.matMul(localK, transformT));
      final feGlobal = LinearSolver.matVec(tT, feLocal);

      // Assemble into global K and F_fixed.
      for (var r = 0; r < dofIdx.length; r++) {
        final gr = dofIdx[r];
        fixedEndGlobalTotal[gr] += feGlobal[r];
        for (var col = 0; col < dofIdx.length; col++) {
          final gc = dofIdx[col];
          globalK[gr][gc] += kGlobal[r][col];
        }
      }

      prepared.add(
        _PreparedMember(
          member: m,
          n1: n1,
          n2: n2,
          length: length,
          c: c,
          s: s,
          angleDeg: angleDeg,
          dofIdx: dofIdx,
          localK: localK,
          transformT: transformT,
          globalK: kGlobal,
          feLocal: feLocal,
          feGlobal: feGlobal,
        ),
      );
    }

    // Partition reduced free-DOF stiffness matrix [K_ff] and effective load {F_f}.
    final nf = freeDofs.length;
    final kff = List<List<double>>.generate(
      nf,
      (i) => List<double>.generate(
        nf,
        (j) => globalK[freeDofs[i]][freeDofs[j]],
      ),
    );
    final fEffFree = List<double>.generate(
      nf,
      (i) => appliedP[freeDofs[i]] - fixedEndGlobalTotal[freeDofs[i]],
    );

    // Solve [K_ff] {d_f} = {F_f}.
    final List<double> dFree;
    try {
      dFree = LinearSolver.solve(kff, fEffFree);
    } on SingularMatrixException catch (e) {
      return AnalysisResult.failure(e.message);
    }

    // Reconstruct full displacement vector {d}.
    final fullD = List<double>.filled(nDof, 0.0);
    for (var i = 0; i < nf; i++) {
      fullD[freeDofs[i]] = dFree[i];
    }

    // Compute support reactions: {R} = [K]{d} + {F_fixed} - {P}.
    final kd = LinearSolver.matVec(globalK, fullD);
    final reactionVec = List<double>.filled(nDof, 0.0);
    for (final r in restrainedDofs) {
      reactionVec[r] = kd[r] + fixedEndGlobalTotal[r] - appliedP[r];
    }

    // Build nodal displacement and reaction maps.
    final displacements = <int, NodalDisplacement>{};
    final reactions = <int, SupportReaction>{};
    var maxAbsDisp = 0.0;

    for (var i = 0; i < sortedNodes.length; i++) {
      final n = sortedNodes[i];
      final base = i * dpn;
      final ux = fullD[base];
      final uy = fullD[base + 1];
      final rz = isFrame ? fullD[base + 2] : 0.0;
      final nd = NodalDisplacement(nodeId: n.id, ux: ux, uy: uy, rz: rz);
      displacements[n.id] = nd;
      if (nd.resultant > maxAbsDisp) maxAbsDisp = nd.resultant;

      if (n.support.isRestrainedFor(model.mode)) {
        reactions[n.id] = SupportReaction(
          nodeId: n.id,
          rx: n.support.restrainX ? reactionVec[base] : 0.0,
          ry: n.support.restrainY ? reactionVec[base + 1] : 0.0,
          mz: (isFrame && n.support.restrainRz) ? reactionVec[base + 2] : 0.0,
        );
      }
    }

    // Post-process each member: end forces, stations (N, V, M, u, v), peaks.
    final memberResults = <int, MemberResult>{};
    var maxAbsAxial = 0.0;
    var maxAbsShear = 0.0;
    var maxAbsMoment = 0.0;

    for (final pm in prepared) {
      final dElemGlobal =
          List<double>.generate(pm.dofIdx.length, (k) => fullD[pm.dofIdx[k]]);
      final dElemLocal = LinearSolver.matVec(pm.transformT, dElemGlobal);
      final kLocalD = LinearSolver.matVec(pm.localK, dElemLocal);
      final fLocal = List<double>.generate(
        kLocalD.length,
        (k) => kLocalD[k] + pm.feLocal[k],
      );

      final trace = MemberSolverTrace(
        memberId: pm.member.id,
        startNodeId: pm.n1.id,
        endNodeId: pm.n2.id,
        length: pm.length,
        cosTheta: pm.c,
        sinTheta: pm.s,
        angleDeg: pm.angleDeg,
        dofIndices: pm.dofIdx,
        localK: pm.localK,
        transformT: pm.transformT,
        globalK: pm.globalK,
        fixedEndLocal: pm.feLocal,
        fixedEndGlobal: pm.feGlobal,
        globalDisp: dElemGlobal,
        localDisp: dElemLocal,
        localEndForces: fLocal,
      );

      final result = isFrame
          ? _buildFrameMemberResult(pm, dElemLocal, fLocal, trace)
          : _buildTrussMemberResult(pm, dElemLocal, fLocal, trace);

      memberResults[pm.member.id] = result;
      if (result.maxAbsAxial > maxAbsAxial) maxAbsAxial = result.maxAbsAxial;
      if (result.maxAbsShear > maxAbsShear) maxAbsShear = result.maxAbsShear;
      if (result.maxAbsMoment > maxAbsMoment) maxAbsMoment = result.maxAbsMoment;
    }

    // Global equilibrium check about the origin (0, 0).
    var appFx = 0.0;
    var appFy = 0.0;
    var appMz = 0.0;
    for (final n in sortedNodes) {
      appFx += n.fx;
      appFy += n.fy;
      appMz += n.mz + n.x * n.fy - n.y * n.fx;
    }

    // Include member loads in global applied forces/moments (frames only).
    if (isFrame) {
      for (final pm in prepared) {
        final l = pm.length;
        final c = pm.c;
        final s = pm.s;
        if (!pm.member.udl.isZero) {
          final wxTotal = pm.member.udl.wx * l;
          final wyTotal = pm.member.udl.totalTransverseForce(l);
          // Axial uniform load acts at midpoint; transverse UVL acts at exact centroid x_bar.
          if (wxTotal.abs() > 1e-12) {
            final fgx = wxTotal * c;
            final fgy = wxTotal * s;
            final mx = (pm.n1.x + pm.n2.x) * 0.5;
            final my = (pm.n1.y + pm.n2.y) * 0.5;
            appFx += fgx;
            appFy += fgy;
            appMz += mx * fgy - my * fgx;
          }
          if (wyTotal.abs() > 1e-12) {
            final xBar = pm.member.udl.centroidX(l);
            final fgx = -wyTotal * s;
            final fgy = wyTotal * c;
            final cx = pm.n1.x + xBar * c;
            final cy = pm.n1.y + xBar * s;
            appFx += fgx;
            appFy += fgy;
            appMz += cx * fgy - cy * fgx;
          }
        }
        final pl = pm.member.pointLoad;
        if (pl != null && !pl.isZero) {
          final a = pl.aRatio * l;
          final fgx = pl.px * c - pl.py * s;
          final fgy = pl.px * s + pl.py * c;
          final pxPos = pm.n1.x + a * c;
          final pyPos = pm.n1.y + a * s;
          appFx += fgx;
          appFy += fgy;
          appMz += pxPos * fgy - pyPos * fgx;
        }
      }
    }

    var rxSum = 0.0;
    var rySum = 0.0;
    var rmzSum = 0.0;
    for (final r in reactions.values) {
      final n = model.nodeById(r.nodeId)!;
      rxSum += r.rx;
      rySum += r.ry;
      rmzSum += r.mz + n.x * r.ry - n.y * r.rx;
    }

    return AnalysisResult(
      isSuccess: true,
      displacements: displacements,
      reactions: reactions,
      memberResults: memberResults,
      equilibrium: EquilibriumCheck(
        appliedFx: appFx,
        appliedFy: appFy,
        appliedMz: appMz,
        reactionFx: rxSum,
        reactionFy: rySum,
        reactionMz: rmzSum,
      ),
      maxAbsDisplacement: maxAbsDisp,
      maxAbsAxial: maxAbsAxial,
      maxAbsShear: maxAbsShear,
      maxAbsMoment: maxAbsMoment,
      nodeOrder: sortedNodes.map((n) => n.id).toList(),
      dofLabels: dofLabels,
      freeDofs: freeDofs,
      restrainedDofs: restrainedDofs,
      globalK: globalK,
      globalKff: kff,
      globalLoadVector: appliedP,
      fixedEndGlobalVector: fixedEndGlobalTotal,
      effectiveFreeLoad: fEffFree,
      displacementVector: fullD,
      reactionVector: reactionVec,
    );
  }

  /// Fixed-end forces {q_f} in local frame coordinates for member loads
  /// (handles UDL, Linear UVL, 2nd-degree parabolic UVL, and point loads).
  static List<double> _frameFixedEndLocal(StructuralMember m, double l) {
    final qf = List<double>.filled(6, 0.0);

    if (!m.udl.isZero) {
      final wx = m.udl.wx;
      qf[0] += -wx * l / 2.0;
      qf[3] += -wx * l / 2.0;
      final fe = m.udl.fixedEndTransverse(l);
      qf[1] += fe[0];
      qf[2] += fe[1];
      qf[4] += fe[2];
      qf[5] += fe[3];
    }

    // Point load (px, py) at a = aRatio * L
    final pl = m.pointLoad;
    if (pl != null && !pl.isZero) {
      final a = pl.aRatio.clamp(0.01, 0.99) * l;
      final b = l - a;
      final l2 = l * l;
      final l3 = l2 * l;

      qf[0] += -pl.px * b / l;
      qf[3] += -pl.px * a / l;
      qf[1] += -pl.py * b * b * (3.0 * a + b) / l3;
      qf[2] += -pl.py * a * b * b / l2;
      qf[4] += -pl.py * a * a * (a + 3.0 * b) / l3;
      qf[5] += pl.py * a * a * b / l2;
    }

    return qf;
  }

  static MemberResult _buildTrussMemberResult(
    _PreparedMember pm,
    List<double> dLocal,
    List<double> fLocal,
    MemberSolverTrace trace,
  ) {
    // In a truss bar, fLocal[0] = -N, fLocal[2] = +N.
    final axial = fLocal[2];
    final stations = <MemberStation>[];
    var maxDefl = 0.0;

    for (var i = 0; i <= stationsPerMember; i++) {
      final xi = i / stationsPerMember;
      final u = dLocal[0] * (1.0 - xi) + dLocal[2] * xi;
      final v = dLocal[1] * (1.0 - xi) + dLocal[3] * xi;
      final dx = pm.c * u - pm.s * v;
      final dy = pm.s * u + pm.c * v;
      if (v.abs() > maxDefl) maxDefl = v.abs();

      stations.add(
        MemberStation(
          xRatio: xi,
          x: xi * pm.length,
          axial: axial,
          shear: 0.0,
          moment: 0.0,
          localU: u,
          localV: v,
          globalDx: dx,
          globalDy: dy,
        ),
      );
    }

    return MemberResult(
      memberId: pm.member.id,
      startNodeId: pm.n1.id,
      endNodeId: pm.n2.id,
      length: pm.length,
      cosTheta: pm.c,
      sinTheta: pm.s,
      startAxial: axial,
      endAxial: axial,
      startShear: 0.0,
      endShear: 0.0,
      startMoment: 0.0,
      endMoment: 0.0,
      stations: stations,
      maxAbsAxial: axial.abs(),
      maxAbsShear: 0.0,
      maxAbsMoment: 0.0,
      maxPositiveMoment: 0.0,
      maxNegativeMoment: 0.0,
      maxTransverseDeflection: maxDefl,
      trace: trace,
    );
  }

  static MemberResult _buildFrameMemberResult(
    _PreparedMember pm,
    List<double> dLocal,
    List<double> fLocal,
    MemberSolverTrace trace,
  ) {
    final l = pm.length;
    final ei = pm.member.modulusE * pm.member.inertiaI;
    final wx = pm.member.udl.wx;
    final pl = pm.member.pointLoad;
    final hasPt = pl != null && !pl.isZero;
    final ptA = hasPt ? pl.aRatio.clamp(0.01, 0.99) * l : 0.0;
    final ptB = hasPt ? l - ptA : 0.0;

    final fu1 = fLocal[0];
    final fv1 = fLocal[1];
    final fm1 = fLocal[2];

    final u1 = dLocal[0];
    final v1 = dLocal[1];
    final t1 = dLocal[2];
    final u2 = dLocal[3];
    final v2 = dLocal[4];
    final t2 = dLocal[5];

    // Collect station ratios including exact left/right of any point load
    // so shear jumps and moment kinks render razor-sharp.
    final ratios = <double>[
      for (var i = 0; i <= stationsPerMember; i++) i / stationsPerMember,
    ];
    if (hasPt) {
      final r = pl.aRatio.clamp(0.01, 0.99);
      const eps = 1e-4;
      ratios.add((r - eps).clamp(0.0, 1.0));
      ratios.add((r + eps).clamp(0.0, 1.0));
      ratios.sort();
    }

    final stations = <MemberStation>[];
    var maxAbsN = 0.0;
    var maxAbsV = 0.0;
    var maxAbsM = 0.0;
    var maxPosM = 0.0;
    var maxNegM = 0.0;
    var maxDefl = 0.0;

    for (final xi in ratios) {
      final x = xi * l;
      final afterPt = hasPt && x > ptA;
      final pxStep = afterPt ? pl.px : 0.0;
      final pyStep = afterPt ? pl.py : 0.0;

      // Exact internal equilibrium along [0, x] cut (UDL, Linear UVL, 2nd° UVL):
      final axial = -fu1 - wx * x - pxStep;
      final shear = fv1 + pm.member.udl.shearContribution(x, l) + pyStep;
      final moment = -fm1 +
          fv1 * x +
          pm.member.udl.momentContribution(x, l) +
          (afterPt ? pl.py * (x - ptA) : 0.0);

      // Local displacements: axial linear + Hermite cubic + clamped particular solution.
      final u = u1 * (1.0 - xi) + u2 * xi;

      final xi2 = xi * xi;
      final xi3 = xi2 * xi;
      final n1h = 1.0 - 3.0 * xi2 + 2.0 * xi3;
      final n2h = l * (xi - 2.0 * xi2 + xi3);
      final n3h = 3.0 * xi2 - 2.0 * xi3;
      final n4h = l * (-xi2 + xi3);
      var v = n1h * v1 + n2h * t1 + n3h * v2 + n4h * t2;

      if (ei > 0) {
        if (!pm.member.udl.isTransverseZero) {
          v += pm.member.udl.particularDeflectionEI(x, l) / ei;
        }
        if (hasPt && pl.py.abs() > 1e-9) {
          final l2 = l * l;
          final l3 = l2 * l;
          final rV1 = -pl.py * ptB * ptB * (3.0 * ptA + ptB) / l3;
          final rM1 = pl.py * ptA * ptB * ptB / l2;
          var eiv = 0.5 * rM1 * x * x + (rV1 * x * x * x) / 6.0;
          if (x > ptA) {
            final dx = x - ptA;
            eiv += (pl.py * dx * dx * dx) / 6.0;
          }
          v += eiv / ei;
        }
      }

      final dx = pm.c * u - pm.s * v;
      final dy = pm.s * u + pm.c * v;

      if (axial.abs() > maxAbsN) maxAbsN = axial.abs();
      if (shear.abs() > maxAbsV) maxAbsV = shear.abs();
      if (moment.abs() > maxAbsM) maxAbsM = moment.abs();
      if (moment > maxPosM) maxPosM = moment;
      if (moment < maxNegM) maxNegM = moment;
      if (v.abs() > maxDefl) maxDefl = v.abs();

      stations.add(
        MemberStation(
          xRatio: xi,
          x: x,
          axial: axial,
          shear: shear,
          moment: moment,
          localU: u,
          localV: v,
          globalDx: dx,
          globalDy: dy,
        ),
      );
    }

    final first = stations.first;
    final last = stations.last;

    return MemberResult(
      memberId: pm.member.id,
      startNodeId: pm.n1.id,
      endNodeId: pm.n2.id,
      length: l,
      cosTheta: pm.c,
      sinTheta: pm.s,
      startAxial: first.axial,
      endAxial: last.axial,
      startShear: first.shear,
      endShear: last.shear,
      startMoment: first.moment,
      endMoment: last.moment,
      stations: stations,
      maxAbsAxial: maxAbsN,
      maxAbsShear: maxAbsV,
      maxAbsMoment: maxAbsM,
      maxPositiveMoment: maxPosM,
      maxNegativeMoment: maxNegM,
      maxTransverseDeflection: maxDefl,
      trace: trace,
    );
  }

  /// Eliminates a released local rotational DOF `r` (index 2 or 5) via exact
  /// static condensation so the member carries zero bending moment at that end.
  static void _condenseLocalDof(
    List<List<double>> k,
    List<double> fe,
    int r,
  ) {
    final krr = k[r][r];
    if (krr.abs() < 1e-18) return;

    final colR = List<double>.generate(k.length, (i) => k[i][r]);
    final rowR = [...k[r]];
    final feR = fe[r];

    for (var i = 0; i < k.length; i++) {
      if (i == r) continue;
      final factor = colR[i] / krr;
      fe[i] -= factor * feR;
      for (var j = 0; j < k.length; j++) {
        if (j == r) continue;
        k[i][j] -= factor * rowR[j];
      }
    }
    fe[r] = 0.0;
    for (var i = 0; i < k.length; i++) {
      k[i][r] = 0.0;
      k[r][i] = 0.0;
    }
  }
}

class _PreparedMember {
  const _PreparedMember({
    required this.member,
    required this.n1,
    required this.n2,
    required this.length,
    required this.c,
    required this.s,
    required this.angleDeg,
    required this.dofIdx,
    required this.localK,
    required this.transformT,
    required this.globalK,
    required this.feLocal,
    required this.feGlobal,
  });

  final StructuralMember member;
  final StructuralNode n1;
  final StructuralNode n2;
  final double length;
  final double c;
  final double s;
  final double angleDeg;
  final List<int> dofIdx;
  final List<List<double>> localK;
  final List<List<double>> transformT;
  final List<List<double>> globalK;
  final List<double> feLocal;
  final List<double> feGlobal;
}
