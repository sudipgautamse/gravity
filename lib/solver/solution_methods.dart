/// Moment-Area Method (Mohr's Two Theorems) and Graphical Method (Force Polygon,
/// Bow's Notation / Cremona Joint Polygons, & Funicular/Thrust Line) analysis
/// report generators derived from the exact solved structural model.
library;

import 'dart:math' as math;

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import 'solution_report.dart';

enum SolutionMethod {
  dsm('DSM', 'Direct Stiffness Method'),
  momentArea('Moment-Area', 'Mohr\'s Two Theorems (M/EI)'),
  graphical('Graphical', 'Force Polygon & Cremona');

  const SolutionMethod(this.shortLabel, this.fullName);
  final String shortLabel;
  final String fullName;
}

// ---------------------------------------------------------------------------
// Moment-Area data & exact integration
// ---------------------------------------------------------------------------

class MomentAreaPoint {
  const MomentAreaPoint({
    required this.xRatio,
    required this.x,
    required this.moment,
    required this.curvature, // M(x) / EI  [1/m]
    required this.localV, // exact transverse deflection v(x) [m]
  });

  final double xRatio;
  final double x;
  final double moment;
  final double curvature;
  final double localV;
}

class MomentAreaMemberData {
  const MomentAreaMemberData({
    required this.memberId,
    required this.label,
    required this.startNodeId,
    required this.endNodeId,
    required this.length,
    required this.ei,
    required this.areaPos,
    required this.xBarPosFromA,
    required this.areaNeg,
    required this.xBarNegFromA,
    required this.netArea,
    required this.xBarNetFromA,
    required this.xBarNetFromB,
    required this.thetaA,
    required this.thetaB,
    required this.vA,
    required this.vB,
    required this.thetaBA,
    required this.dsmThetaBA,
    required this.tBA,
    required this.dsmTBA,
    required this.tAB,
    required this.dsmTAB,
    required this.midDefl,
    required this.dsmMidDefl,
    required this.pointsOfContraflexure,
    required this.samples,
    required this.maxAbsCurvature,
    required this.isFixedFixed,
    required this.isPinnedPinned,
  });

  final int memberId;
  final String label;
  final int startNodeId;
  final int endNodeId;
  final double length;
  final double ei; // N·m²

  final double areaPos; // +M/EI area [rad]
  final double xBarPosFromA; // m
  final double areaNeg; // -M/EI area [rad] (negative value)
  final double xBarNegFromA; // m

  final double netArea; // ∫_0^L (M/EI) dx [rad]
  final double xBarNetFromA; // m (centroid of net M/EI from A)
  final double xBarNetFromB; // m (centroid of net M/EI from B)

  final double thetaA; // rad (local start rotation from DSM)
  final double thetaB; // rad (local end rotation from DSM)
  final double vA; // m (local start transverse disp)
  final double vB; // m (local end transverse disp)

  final double thetaBA; // Mohr Theorem I: ∫ M/EI dx
  final double dsmThetaBA; // DSM: θ_B - θ_A
  final double tBA; // Mohr Theorem II: ∫ (L-x) M/EI dx
  final double dsmTBA; // DSM: v_B - (v_A + θ_A * L)
  final double tAB; // Mohr Theorem II: ∫ x M/EI dx
  final double dsmTAB; // DSM: v_A - (v_B - θ_B * L)

  final double midDefl; // Moment-Area deflection at x = L/2
  final double dsmMidDefl; // DSM deflection at x = L/2

  final List<double> pointsOfContraflexure; // x [m] where M(x) = 0
  final List<MomentAreaPoint> samples;
  final double maxAbsCurvature;
  final bool isFixedFixed;
  final bool isPinnedPinned;

  bool get hasSignChange => areaPos.abs() > 1e-10 && areaNeg.abs() > 1e-10;
}

class MomentAreaAnalysis {
  const MomentAreaAnalysis({required this.members});
  final List<MomentAreaMemberData> members;

  static const _glPts = <double>[
    -0.9061798459386640,
    -0.5384693101056831,
    0.0,
    0.5384693101056831,
    0.9061798459386640,
  ];
  static const _glWts = <double>[
    0.2369268850561891,
    0.4786286704993665,
    0.5688888888888889,
    0.4786286704993665,
    0.2369268850561891,
  ];

  static MomentAreaAnalysis compute(
    StructuralModel model,
    AnalysisResult result,
  ) {
    if (!result.isSuccess || model.mode != AnalysisMode.frame) {
      return const MomentAreaAnalysis(members: []);
    }

    final sortedMembers = [...model.members]
      ..sort((a, b) => a.id.compareTo(b.id));
    final list = <MomentAreaMemberData>[];

    for (final m in sortedMembers) {
      final mr = result.memberResults[m.id];
      if (mr == null) continue;
      final l = mr.length;
      final ei = m.modulusE * m.inertiaI;
      if (l <= 1e-12 || ei <= 0) continue;

      final pl = m.pointLoad;
      final hasPt = pl != null && !pl.isZero;
      final ptA = hasPt ? pl.aRatio.clamp(0.01, 0.99) * l : 0.0;

      double momentAt(double x) {
        final afterPt = hasPt && x > ptA;
        return mr.startMoment +
            mr.startShear * x +
            m.udl.momentContribution(x, l) +
            (afterPt ? pl.py * (x - ptA) : 0.0);
      }

      // Build smooth sub-intervals split at any point load so quadrature is exact.
      final breaks = <double>[0.0];
      if (hasPt) breaks.add(ptA);
      breaks.add(l);

      // Exact net integrals via 5-point Gauss-Legendre on each smooth span.
      var netArea = 0.0;
      var firstMomA = 0.0; // ∫ x (M/EI) dx = t_{A/B}
      var firstMomB = 0.0; // ∫ (L - x) (M/EI) dx = t_{B/A}

      for (var s = 0; s < breaks.length - 1; s++) {
        final a = breaks[s];
        final b = breaks[s + 1];
        final half = 0.5 * (b - a);
        final mid = 0.5 * (a + b);
        for (var i = 0; i < _glPts.length; i++) {
          final x = mid + half * _glPts[i];
          final k = momentAt(x) / ei;
          final w = _glWts[i] * half;
          netArea += k * w;
          firstMomA += k * x * w;
          firstMomB += k * (l - x) * w;
        }
      }

      // Compute separate positive (sagging) and negative (hogging) areas,
      // centroids, and points of contraflexure using fine sampling + bisection.
      const nFine = 80;
      var areaPos = 0.0;
      var momPosA = 0.0;
      var areaNeg = 0.0;
      var momNegA = 0.0;
      final contraflexure = <double>[];

      double prevX = 0.0;
      double prevK = momentAt(0.0) / ei;
      for (var i = 1; i <= nFine; i++) {
        final x = (i / nFine) * l;
        final k = momentAt(x) / ei;

        if ((prevK > 1e-12 && k < -1e-12) || (prevK < -1e-12 && k > 1e-12)) {
          // Bisection to locate M(x) = 0 cleanly.
          var lo = prevX;
          var hi = x;
          var kLo = prevK;
          for (var it = 0; it < 20; it++) {
            final mid = 0.5 * (lo + hi);
            final kMid = momentAt(mid) / ei;
            if (kMid.abs() < 1e-14) {
              lo = hi = mid;
              break;
            }
            if ((kLo > 0) == (kMid > 0)) {
              lo = mid;
              kLo = kMid;
            } else {
              hi = mid;
            }
          }
          final root = 0.5 * (lo + hi);
          if (root > 0.01 * l && root < 0.99 * l) {
            contraflexure.add(root);
          }
          // Split trapezoid exactly at zero crossing.
          final d1 = root - prevX;
          final a1 = 0.5 * prevK * d1;
          final c1 = prevX + d1 / 3.0;
          if (a1 >= 0) {
            areaPos += a1;
            momPosA += a1 * c1;
          } else {
            areaNeg += a1;
            momNegA += a1 * c1;
          }
          final d2 = x - root;
          final a2 = 0.5 * k * d2;
          final c2 = root + (2.0 / 3.0) * d2;
          if (a2 >= 0) {
            areaPos += a2;
            momPosA += a2 * c2;
          } else {
            areaNeg += a2;
            momNegA += a2 * c2;
          }
        } else {
          final dx = x - prevX;
          final avgK = 0.5 * (prevK + k);
          final area = avgK * dx;
          final sum = prevK.abs() + k.abs();
          final xCent = sum > 1e-18
              ? prevX + dx * (prevK.abs() + 2.0 * k.abs()) / (3.0 * sum)
              : 0.5 * (prevX + x);
          if (avgK >= 0) {
            areaPos += area;
            momPosA += area * xCent;
          } else {
            areaNeg += area;
            momNegA += area * xCent;
          }
        }

        prevX = x;
        prevK = k;
      }

      // Moment-Area midspan deflection: v(L/2) = vA + θA*(L/2) + ∫_0^{L/2} (L/2 - x)(M/EI) dx
      final halfL = 0.5 * l;
      final dLocal = mr.trace.localDisp;
      final vA = dLocal[1];
      final thetaA = dLocal[2];
      final vB = dLocal[4];
      final thetaB = dLocal[5];

      final midBreaks = <double>[0.0];
      if (hasPt && ptA < halfL) midBreaks.add(ptA);
      midBreaks.add(halfL);
      var tMidA = 0.0;
      for (var s = 0; s < midBreaks.length - 1; s++) {
        final a = midBreaks[s];
        final b = midBreaks[s + 1];
        final half = 0.5 * (b - a);
        final mid = 0.5 * (a + b);
        for (var i = 0; i < _glPts.length; i++) {
          final x = mid + half * _glPts[i];
          tMidA += (momentAt(x) / ei) * (halfL - x) * _glWts[i] * half;
        }
      }
      final midDefl = vA + thetaA * halfL + tMidA;

      // Nearest station to L/2 for DSM cross-check.
      final midStation = mr.stations.reduce(
        (best, st) => (st.xRatio - 0.5).abs() < (best.xRatio - 0.5).abs()
            ? st
            : best,
      );

      final samples = <MomentAreaPoint>[];
      var maxAbsK = 0.0;
      for (final st in mr.stations) {
        final k = st.moment / ei;
        if (k.abs() > maxAbsK) maxAbsK = k.abs();
        samples.add(
          MomentAreaPoint(
            xRatio: st.xRatio,
            x: st.x,
            moment: st.moment,
            curvature: k,
            localV: st.localV,
          ),
        );
      }

      final n1 = model.nodeById(m.startNodeId);
      final n2 = model.nodeById(m.endNodeId);
      final isFixedFixed = n1 != null &&
          n2 != null &&
          n1.support == SupportType.fixed &&
          n2.support == SupportType.fixed &&
          !m.releaseStartMoment &&
          !m.releaseEndMoment;
      final isPinnedPinned = n1 != null &&
          n2 != null &&
          (n1.support == SupportType.pinned ||
              n1.support == SupportType.rollerX ||
              n1.support == SupportType.rollerY) &&
          (n2.support == SupportType.pinned ||
              n2.support == SupportType.rollerX ||
              n2.support == SupportType.rollerY);

      list.add(
        MomentAreaMemberData(
          memberId: m.id,
          label: m.displayLabel,
          startNodeId: m.startNodeId,
          endNodeId: m.endNodeId,
          length: l,
          ei: ei,
          areaPos: areaPos,
          xBarPosFromA: areaPos.abs() > 1e-14 ? momPosA / areaPos : 0.5 * l,
          areaNeg: areaNeg,
          xBarNegFromA: areaNeg.abs() > 1e-14 ? momNegA / areaNeg : 0.5 * l,
          netArea: netArea,
          xBarNetFromA: netArea.abs() > 1e-14 ? firstMomA / netArea : 0.5 * l,
          xBarNetFromB: netArea.abs() > 1e-14 ? firstMomB / netArea : 0.5 * l,
          thetaA: thetaA,
          thetaB: thetaB,
          vA: vA,
          vB: vB,
          thetaBA: netArea,
          dsmThetaBA: thetaB - thetaA,
          tBA: firstMomB,
          dsmTBA: vB - (vA + thetaA * l),
          tAB: firstMomA,
          dsmTAB: vA - (vB - thetaB * l),
          midDefl: midDefl,
          dsmMidDefl: midStation.localV,
          pointsOfContraflexure: contraflexure,
          samples: samples,
          maxAbsCurvature: maxAbsK,
          isFixedFixed: isFixedFixed,
          isPinnedPinned: isPinnedPinned,
        ),
      );
    }

    return MomentAreaAnalysis(members: list);
  }
}

// ---------------------------------------------------------------------------
// Graphical Method data (Force Polygon, Bow's Notation & Cremona Joint Polygons)
// ---------------------------------------------------------------------------

enum ForceSegmentKind { appliedLoad, reaction, memberForce }

class ForcePolygonSegment {
  const ForcePolygonSegment({
    required this.label,
    required this.bowLabel,
    required this.fx,
    required this.fy,
    required this.kind,
    this.isTension,
  });

  final String label;
  final String bowLabel;
  final double fx;
  final double fy;
  final ForceSegmentKind kind;
  final bool? isTension;

  double get magnitude => math.sqrt(fx * fx + fy * fy);
  double get angleDeg => math.atan2(fy, fx) * 180.0 / math.pi;
}

class JointPolygonData {
  const JointPolygonData({
    required this.nodeId,
    required this.segments,
    required this.closureFx,
    required this.closureFy,
  });

  final int nodeId;
  final List<ForcePolygonSegment> segments;
  final double closureFx;
  final double closureFy;

  double get closureError =>
      math.sqrt(closureFx * closureFx + closureFy * closureFy);
}

class GraphicalAnalysisData {
  const GraphicalAnalysisData({
    required this.externalSegments,
    required this.closureFx,
    required this.closureFy,
    required this.joints,
    required this.hasArchThrust,
    required this.horizontalThrust,
  });

  final List<ForcePolygonSegment> externalSegments;
  final double closureFx;
  final double closureFy;
  final List<JointPolygonData> joints;
  final bool hasArchThrust;
  final double horizontalThrust;

  double get externalClosureError =>
      math.sqrt(closureFx * closureFx + closureFy * closureFy);

  static String _bowLetter(int index) {
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    if (index < letters.length) return letters[index];
    return '${letters[index % letters.length]}${index ~/ letters.length}';
  }

  static GraphicalAnalysisData compute(
    StructuralModel model,
    AnalysisResult result,
  ) {
    if (!result.isSuccess) {
      return const GraphicalAnalysisData(
        externalSegments: [],
        closureFx: 0,
        closureFy: 0,
        joints: [],
        hasArchThrust: false,
        horizontalThrust: 0,
      );
    }

    final ext = <ForcePolygonSegment>[];
    var bowIdx = 0;

    // 1. Applied nodal loads (sorted by node ID)
    final sortedNodes = [...model.nodes]..sort((a, b) => a.id.compareTo(b.id));
    for (final n in sortedNodes) {
      if (n.fx.abs() > 1e-6 || n.fy.abs() > 1e-6) {
        final a = _bowLetter(bowIdx++);
        final b = _bowLetter(bowIdx);
        ext.add(
          ForcePolygonSegment(
            label: 'P@N${n.id}',
            bowLabel: '$a$b',
            fx: n.fx,
            fy: n.fy,
            kind: ForceSegmentKind.appliedLoad,
          ),
        );
      }
    }

    // 2. Equivalent resultants of member distributed & point loads (frames)
    if (model.mode == AnalysisMode.frame) {
      final sortedMembers = [...model.members]
        ..sort((a, b) => a.id.compareTo(b.id));
      for (final m in sortedMembers) {
        final mr = result.memberResults[m.id];
        if (mr == null) continue;
        final c = mr.cosTheta;
        final s = mr.sinTheta;
        final l = mr.length;

        if (!m.udl.isZero) {
          final wxT = m.udl.wx * l;
          final wyT = m.udl.totalTransverseForce(l);
          final gFx = c * wxT - s * wyT;
          final gFy = s * wxT + c * wyT;
          if (gFx.abs() > 1e-6 || gFy.abs() > 1e-6) {
            final a = _bowLetter(bowIdx++);
            final b = _bowLetter(bowIdx);
            ext.add(
              ForcePolygonSegment(
                label: 'W(${m.displayLabel})',
                bowLabel: '$a$b',
                fx: gFx,
                fy: gFy,
                kind: ForceSegmentKind.appliedLoad,
              ),
            );
          }
        }
        final pl = m.pointLoad;
        if (pl != null && !pl.isZero) {
          final gFx = c * pl.px - s * pl.py;
          final gFy = s * pl.px + c * pl.py;
          if (gFx.abs() > 1e-6 || gFy.abs() > 1e-6) {
            final a = _bowLetter(bowIdx++);
            final b = _bowLetter(bowIdx);
            ext.add(
              ForcePolygonSegment(
                label: 'P(${m.displayLabel})',
                bowLabel: '$a$b',
                fx: gFx,
                fy: gFy,
                kind: ForceSegmentKind.appliedLoad,
              ),
            );
          }
        }
      }
    }

    // 3. Support reactions (drawn after loads to close the polygon back to origin)
    final reactIds = result.reactions.keys.toList()..sort();
    var maxRx = 0.0;
    var rxSupportCount = 0;
    for (final id in reactIds) {
      final r = result.reactions[id]!;
      if (r.rx.abs() > 1e-3) {
        rxSupportCount++;
        if (r.rx.abs() > maxRx) maxRx = r.rx.abs();
      }
      if (r.rx.abs() > 1e-6 || r.ry.abs() > 1e-6) {
        final a = _bowLetter(bowIdx++);
        final b = _bowLetter(bowIdx);
        ext.add(
          ForcePolygonSegment(
            label: 'R@N$id',
            bowLabel: '$a$b',
            fx: r.rx,
            fy: r.ry,
            kind: ForceSegmentKind.reaction,
          ),
        );
      }
    }

    var sumX = 0.0;
    var sumY = 0.0;
    for (final seg in ext) {
      sumX += seg.fx;
      sumY += seg.fy;
    }

    // 4. Joint equilibrium force polygons (Cremona / Method of Joints for trusses)
    final joints = <JointPolygonData>[];
    if (model.mode == AnalysisMode.truss) {
      for (final n in sortedNodes) {
        final segs = <ForcePolygonSegment>[];
        if (n.fx.abs() > 1e-6 || n.fy.abs() > 1e-6) {
          segs.add(
            ForcePolygonSegment(
              label: 'P@N${n.id}',
              bowLabel: 'P',
              fx: n.fx,
              fy: n.fy,
              kind: ForceSegmentKind.appliedLoad,
            ),
          );
        }
        final r = result.reactions[n.id];
        if (r != null && (r.rx.abs() > 1e-6 || r.ry.abs() > 1e-6)) {
          segs.add(
            ForcePolygonSegment(
              label: 'R@N${n.id}',
              bowLabel: 'R',
              fx: r.rx,
              fy: r.ry,
              kind: ForceSegmentKind.reaction,
            ),
          );
        }
        final connected = model.members
            .where((m) => m.startNodeId == n.id || m.endNodeId == n.id)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
        for (final m in connected) {
          final mr = result.memberResults[m.id];
          if (mr == null) continue;
          final f = mr.averageAxial; // + tension pulls away from joint
          // Unit vector pointing FROM current node n TO far node
          final isStart = m.startNodeId == n.id;
          final ux = isStart ? mr.cosTheta : -mr.cosTheta;
          final uy = isStart ? mr.sinTheta : -mr.sinTheta;
          segs.add(
            ForcePolygonSegment(
              label: m.displayLabel,
              bowLabel: m.displayLabel,
              fx: f * ux,
              fy: f * uy,
              kind: ForceSegmentKind.memberForce,
              isTension: f > 1e-3 ? true : (f < -1e-3 ? false : null),
            ),
          );
        }
        var jx = 0.0;
        var jy = 0.0;
        for (final s in segs) {
          jx += s.fx;
          jy += s.fy;
        }
        joints.add(
          JointPolygonData(
            nodeId: n.id,
            segments: segs,
            closureFx: jx,
            closureFy: jy,
          ),
        );
      }
    }

    final isArchLike = model.mode == AnalysisMode.frame &&
        rxSupportCount >= 2 &&
        maxRx > 100.0 &&
        model.nodes.any((n) => n.y > 0.5);

    return GraphicalAnalysisData(
      externalSegments: ext,
      closureFx: sumX,
      closureFy: sumY,
      joints: joints,
      hasArchThrust: isArchLike,
      horizontalThrust: maxRx,
    );
  }
}

// ---------------------------------------------------------------------------
// Report Builders for Moment-Area and Graphical Methods
// ---------------------------------------------------------------------------

extension SolutionReportMethods on SolutionReportGenerator {
  static SolutionReport generateForMethod({
    required SolutionMethod method,
    required StructuralModel model,
    required AnalysisResult result,
    required UnitConverter units,
    bool includeFullMatrices = true,
  }) {
    switch (method) {
      case SolutionMethod.dsm:
        return SolutionReportGenerator.generate(
          model: model,
          result: result,
          units: units,
          includeFullMatrices: includeFullMatrices,
        );
      case SolutionMethod.momentArea:
        return generateMomentArea(
          model: model,
          result: result,
          units: units,
        );
      case SolutionMethod.graphical:
        return generateGraphical(
          model: model,
          result: result,
          units: units,
        );
    }
  }

  static SolutionReport generateMomentArea({
    required StructuralModel model,
    required AnalysisResult result,
    required UnitConverter units,
  }) {
    if (!result.isSuccess) {
      return SolutionReportGenerator.generate(
        model: model,
        result: result,
        units: units,
      );
    }

    final isFrame = model.mode == AnalysisMode.frame;
    final steps = <SolutionStep>[];

    if (!isFrame) {
      steps.add(
        const SolutionStep(
          number: 1,
          title: 'Applicability to 2D Trusses',
          explanation:
              'The Moment-Area Method (Mohr\'s Two Theorems) computes flexural slopes and deflections by integrating bending curvature M(x)/(EI).',
          formula: 'θ_{B/A} = ∫ (M/EI) dx,   t_{B/A} = ∫ (L − x)(M/EI) dx',
          body:
              'Because ideal 2D truss members are pin-connected and carry only axial force:\n'
              '  • M(x) = 0 along every member\n'
              '  • Curvature M(x)/(EI) = 0 identically\n'
              '  • Flexural slope change θ_{B/A} = 0\n\n'
              'For truss joint deflections, use:\n'
              '  • Energy / Unit Load Method: Δ = Σ (N · n · L) / (E · A)\n'
              '  • Williot-Mohr Graphical Diagram (using axial elongations δ = NL/EA)\n'
              '  • Direct Stiffness Method (switch method tab to "DSM")\n\n'
              'Switch to the "Graphical" tab to view Maxwell/Cremona force polygons for this truss.',
        ),
      );

      final b = StringBuffer();
      b.writeln('Truss Axial Elongations δ = N·L / (E·A):');
      for (final m in [...model.members]..sort((a, b) => a.id.compareTo(b.id))) {
        final mr = result.memberResults[m.id]!;
        final delta = mr.averageAxial * mr.length / (m.modulusE * m.areaA);
        final state = mr.isTension ? 'elongation' : (mr.isCompression ? 'shortening' : 'zero');
        b.writeln(
          '  ${m.displayLabel}: N=${units.formatForce(mr.averageAxial, decimals: 2)}, '
          'L=${units.formatLength(mr.length)}, δ=${units.formatDisplacement(delta, decimals: 4)} ($state)',
        );
      }
      steps.add(
        SolutionStep(
          number: 2,
          title: 'Axial Deformations (Williot-Mohr Input)',
          explanation:
              'These exact axial length changes δ = NL/(EA) are the inputs used to construct a Williot-Mohr graphical deflection diagram for a truss.',
          formula: 'δ_i = (N_i · L_i) / (E_i · A_i)',
          body: b.toString().trimRight(),
        ),
      );
    } else {
      final ma = MomentAreaAnalysis.compute(model, result);
      final ds = model.staticIndeterminacy;

      steps.add(
        SolutionStep(
          number: 1,
          title: 'Mohr\'s Two Theorems & Sign Convention',
          explanation:
              'The Moment-Area Method uses the curvature diagram M(x)/(EI) to determine relative slopes and tangential deviations between any two points A and B on a continuous elastic curve.',
          formula:
              'Theorem I  : θ_{B/A} = θ_B − θ_A = ∫_A^B [M(x) / EI] dx  (Area of M/EI)\n'
              'Theorem II : t_{B/A} = ∫_A^B (L − x) · [M(x) / EI] dx = A · x̄_B\n'
              '             t_{A/B} = ∫_A^B x · [M(x) / EI] dx       = A · x̄_A',
          body:
              'Structure: ${model.name} (Ds = ${ds >= 0 ? '+$ds' : '$ds'})\n'
              'Sign convention (matches gravity solver):\n'
              '  • +M (sagging, tension on bottom/local −y\' face) → +M/EI (concave up, CCW slope increase)\n'
              '  • −M (hogging, tension on top/local +y\' face) → −M/EI (concave down, CW slope decrease)\n'
              '  • t_{B/A} > 0 means point B lies ABOVE the tangent drawn at A (local +y\').\n'
              '  • t_{B/A} < 0 means point B lies BELOW the tangent drawn at A (local −y\').\n'
              '  • All integrals below are evaluated with exact 5-point Gauss-Legendre\n'
              '    quadrature split at point loads (exact for UDL, Linear UVL, & 2nd° UVL).',
        ),
      );

      // Step 2: Member-by-member M/EI Areas & Centroids
      final s2 = StringBuffer();
      for (final md in ma.members) {
        final eiDisp = units.forceFromSI(1) *
            units.lengthFromSI(1) *
            units.lengthFromSI(1) *
            md.ei;
        s2.writeln(
          'Member ${md.label} (N${md.startNodeId}→N${md.endNodeId}, '
          'L = ${units.formatLength(md.length, decimals: 3)}, '
          'EI = ${eiDisp.toStringAsExponential(3)} ${units.forceUnit}·${units.lengthUnit}²):',
        );
        s2.writeln(
          '  A+ (sagging) = ${md.areaPos.toStringAsExponential(3)} rad   '
          '(x̄+ from A = ${units.formatLength(md.xBarPosFromA, decimals: 3)})',
        );
        s2.writeln(
          '  A− (hogging) = ${md.areaNeg.toStringAsExponential(3)} rad   '
          '(x̄− from A = ${units.formatLength(md.xBarNegFromA, decimals: 3)})',
        );
        s2.writeln(
          '  A_net        = ${md.netArea.toStringAsExponential(3)} rad   '
          '(x̄_A = ${units.formatLength(md.xBarNetFromA, decimals: 3)}, '
          'x̄_B = ${units.formatLength(md.xBarNetFromB, decimals: 3)})',
        );
        if (md.pointsOfContraflexure.isNotEmpty) {
          final pts = md.pointsOfContraflexure
              .map((x) => units.formatLength(x, decimals: 3))
              .join(', ');
          s2.writeln('  Point(s) of contraflexure (M = 0): x = $pts');
        }
        s2.writeln();
      }
      steps.add(
        SolutionStep(
          number: 2,
          title: 'M/EI Diagram Areas & Centroids',
          explanation:
              'Divide the bending moment diagram of each member by its flexural rigidity EI. Separate positive (sagging) and negative (hogging) regions, locate their centroids x̄ from end A and end B, and identify points of contraflexure where curvature reverses.',
          formula: 'A_net = A+ + A−,   x̄_A = [∫ x(M/EI)dx] / A_net,   x̄_B = L − x̄_A',
          body: s2.toString().trimRight(),
        ),
      );

      // Step 3: Theorem I & II verification against DSM
      final s3 = StringBuffer();
      s3.writeln(
        '${'Mem'.padRight(5)}'
        '${'θ_{B/A} (MA)'.padLeft(13)}'
        '${'θB−θA (DSM)'.padLeft(13)}'
        '${'t_{B/A} (MA)'.padLeft(13)}'
        '${'t_{B/A} (DSM)'.padLeft(13)}',
      );
      s3.writeln(
        '${''.padRight(5)}'
        '${'(mrad)'.padLeft(13)}'
        '${'(mrad)'.padLeft(13)}'
        '${'(${units.displacementUnit})'.padLeft(13)}'
        '${'(${units.displacementUnit})'.padLeft(13)}',
      );
      for (final md in ma.members) {
        final tMa = units.displacementFromSI(md.tBA);
        final tDsm = units.displacementFromSI(md.dsmTBA);
        s3.writeln(
          '${md.label.padRight(5)}'
          '${(md.thetaBA * 1000).toStringAsFixed(3).padLeft(13)}'
          '${(md.dsmThetaBA * 1000).toStringAsFixed(3).padLeft(13)}'
          '${tMa.toStringAsFixed(3).padLeft(13)}'
          '${tDsm.toStringAsFixed(3).padLeft(13)}',
        );
      }
      s3.writeln();
      s3.writeln('Reverse Tangential Deviation t_{A/B} & Midspan Deflection v(L/2):');
      for (final md in ma.members) {
        s3.writeln(
          '  ${md.label}: t_{A/B} = ${units.formatDisplacement(md.tAB, decimals: 3)} '
          '(DSM: ${units.formatDisplacement(md.dsmTAB, decimals: 3)}) | '
          'v(L/2) = ${units.formatDisplacement(md.midDefl, decimals: 3)} '
          '(DSM: ${units.formatDisplacement(md.dsmMidDefl, decimals: 3)})',
        );
      }
      steps.add(
        SolutionStep(
          number: 3,
          title: 'Mohr\'s Theorems I & II Verification',
          explanation:
              'Compare the relative slope θ_{B/A} (Theorem I) and tangential deviations t_{B/A}, t_{A/B} (Theorem II) directly against the DSM elastic curve. Near-identical values confirm exact flexural compatibility across every member.',
          formula:
              'θ_B − θ_A = A_net\n'
              't_{B/A} = v_B − (v_A + θ_A·L) = A_net · x̄_B\n'
              'v(L/2) = v_A + θ_A·(L/2) + t_{mid/A}',
          body: s3.toString().trimRight(),
        ),
      );

      // Step 4: Boundary condition & compatibility procedure
      final s4 = StringBuffer();
      if (ds > 0) {
        s4.writeln(
          'This structure is statically indeterminate (Ds = +$ds). In the Moment-Area\n'
          'method, split M(x) = M_primary(x) + M_redundant(x) into superposed M/EI\n'
          'diagrams and enforce geometric compatibility:',
        );
        s4.writeln('  • Fixed-fixed span : θ_{B/A} = 0  and  t_{B/A} = 0');
        s4.writeln('  • Propped cantilever: t_{B/A} = 0  (pin/roller on tangent from fixed end)');
        s4.writeln('  • Continuous joint : θ_{B,left} = θ_{B,right} (Three-Moment compatibility)');
      } else {
        s4.writeln(
          'This structure is statically determinate (Ds = 0). Compute reactions and\n'
          'M(x) directly from equilibrium, then apply Moment-Area for slopes & deflections:',
        );
        s4.writeln('  • Simply supported span : θ_A = −t_{B/A} / L,  v(x) = θ_A·x + t_{x/A}');
        s4.writeln('  • Cantilever from A     : θ_A = 0  ⇒  θ_B = A_net,  v_B = t_{B/A}');
      }
      s4.writeln();
      s4.writeln('Support End Rotations & Local Displacements (recovered from compatibility):');
      for (final md in ma.members) {
        s4.writeln(
          '  ${md.label}: θA = ${(md.thetaA * 1000).toStringAsFixed(3)} mrad, '
          'θB = ${(md.thetaB * 1000).toStringAsFixed(3)} mrad, '
          'vA = ${units.formatDisplacement(md.vA, decimals: 3)}, '
          'vB = ${units.formatDisplacement(md.vB, decimals: 3)}',
        );
      }
      steps.add(
        SolutionStep(
          number: 4,
          title: 'Boundary Conditions & Deflection Recovery',
          explanation:
              'Use the known support restraint conditions (zero slope at fixed ends, zero vertical offset between supports) to turn relative deviations t_{B/A} into absolute slopes θ and deflections v(x).',
          body: s4.toString().trimRight(),
        ),
      );
    }

    return _assembleReport(
      methodLabel: 'Moment-Area Method (Mohr\'s Two Theorems)',
      model: model,
      units: units,
      steps: steps,
      titleSuffix: 'Moment-Area Solution',
    );
  }

  static SolutionReport generateGraphical({
    required StructuralModel model,
    required AnalysisResult result,
    required UnitConverter units,
  }) {
    if (!result.isSuccess) {
      return SolutionReportGenerator.generate(
        model: model,
        result: result,
        units: units,
      );
    }

    final isFrame = model.mode == AnalysisMode.frame;
    final ga = GraphicalAnalysisData.compute(model, result);
    final eq = result.equilibrium!;
    final steps = <SolutionStep>[];

    // Step 1: Bow's Notation & External Force Polygon
    final s1 = StringBuffer();
    s1.writeln(
      'Scale Tip: Draw forces head-to-tail at a convenient scale (e.g. 1 cm = 10 ${units.forceUnit}).',
    );
    s1.writeln();
    s1.writeln(
      '${'Bow'.padRight(5)}${'Vector'.padRight(10)}'
      '${'Fx (${units.forceUnit})'.padLeft(11)}'
      '${'Fy (${units.forceUnit})'.padLeft(11)}'
      '${'|F|'.padLeft(10)}'
      '${'Angle'.padLeft(8)}',
    );
    for (final seg in ga.externalSegments) {
      s1.writeln(
        '${seg.bowLabel.padRight(5)}'
        '${seg.label.padRight(10)}'
        '${units.formatNum(units.forceFromSI(seg.fx), decimals: 2).padLeft(11)}'
        '${units.formatNum(units.forceFromSI(seg.fy), decimals: 2).padLeft(11)}'
        '${units.formatNum(units.forceFromSI(seg.magnitude), decimals: 2).padLeft(10)}'
        '${seg.angleDeg.toStringAsFixed(1).padLeft(7)}°',
      );
    }
    s1.writeln();
    s1.writeln(
      'Polygon Closure Residual: '
      'ΔFx = ${units.formatForce(ga.closureFx, decimals: 4)}, '
      'ΔFy = ${units.formatForce(ga.closureFy, decimals: 4)}  '
      '(|ΔF| = ${units.formatForce(ga.externalClosureError, decimals: 4)})',
    );
    s1.writeln(
      eq.isBalanced
          ? 'Closure Status: CLOSED ✓ (External equilibrium verified graphically)'
          : 'Closure Status: CHECK — Polygon does not close within tolerance',
    );

    steps.add(
      SolutionStep(
        number: 1,
        title: 'Bow\'s Notation & External Force Polygon',
        explanation:
            'Label the spaces between external forces clockwise using capital letters (A, B, C, ...). Plot each applied load vector (and member load resultant) head-to-tail to scale, followed by the support reactions. Static equilibrium requires the polygon to close exactly back to the starting point A.',
        formula: 'AB + BC + CD + ... + RA = 0   (Closed Force Polygon)',
        body: s1.toString().trimRight(),
      ),
    );

    if (!isFrame) {
      // Step 2: Cremona / Maxwell Reciprocal Diagram Joint-by-Joint Polygons
      final s2 = StringBuffer();
      s2.writeln('Joint-by-Joint Closed Force Polygons (pin equilibrium):');
      for (final j in ga.joints) {
        s2.writeln('Node N${j.nodeId} (closure error = ${units.formatForce(j.closureError, decimals: 3)}):');
        for (final seg in j.segments) {
          final tag = seg.kind == ForceSegmentKind.memberForce
              ? (seg.isTension == true
                  ? 'T (away from pin)'
                  : (seg.isTension == false ? 'C (toward pin)' : '0-force'))
              : (seg.kind == ForceSegmentKind.reaction ? 'Reaction' : 'Load');
          s2.writeln(
            '  ${seg.label.padRight(7)} '
            'Fx=${units.formatNum(units.forceFromSI(seg.fx), decimals: 2).padLeft(8)}, '
            'Fy=${units.formatNum(units.forceFromSI(seg.fy), decimals: 2).padLeft(8)}  '
            '|F|=${units.formatNum(units.forceFromSI(seg.magnitude), decimals: 2).padLeft(8)} ${units.forceUnit}  [$tag]',
          );
        }
      }
      steps.add(
        SolutionStep(
          number: 2,
          title: 'Maxwell-Cremona Joint Force Polygons',
          explanation:
              'Start at a joint with at most 2 unknown member forces. Draw the known vectors head-to-tail, then draw lines parallel to the two unknown members until they intersect, closing the joint polygon. Arrow direction relative to the joint tells Tension (pulling away) vs Compression (pushing in).',
          formula: 'At every joint:  Σ F_vector = 0   (Closed Force Triangle / Polygon)',
          body: s2.toString().trimRight(),
        ),
      );

      // Step 3: Member force summary & graphical construction order
      final s3 = StringBuffer();
      s3.writeln('Graphical Force Scaling Table (measure vector lengths directly):');
      for (final m in [...model.members]..sort((a, b) => a.id.compareTo(b.id))) {
        final mr = result.memberResults[m.id]!;
        final state = mr.isTension
            ? 'TENSION (T)'
            : (mr.isCompression ? 'COMPRESSION (C)' : 'ZERO-FORCE');
        s3.writeln(
          '  ${m.displayLabel.padRight(5)} (N${m.startNodeId}–N${m.endNodeId}): '
          '${units.formatForce(mr.averageAxial.abs(), decimals: 2).padLeft(10)}  '
          '@ ${(math.atan2(mr.sinTheta, mr.cosTheta) * 180 / math.pi).toStringAsFixed(1)}°  → $state',
        );
      }
      steps.add(
        SolutionStep(
          number: 3,
          title: 'Member Force Scaling & T/C Summary',
          explanation:
              'Transfer each member line length from the reciprocal Maxwell-Cremona force diagram back onto the truss geometry. Multiply measured length by your chosen force scale (e.g. kN/cm) to obtain member magnitudes.',
          body: s3.toString().trimRight(),
        ),
      );
    } else {
      // Frame / Beam / Arch Graphical Method: Funicular Polygon, Graphical Integration & Line of Thrust
      final s2 = StringBuffer();
      s2.writeln('Differential / Integral Graphical Relations along each member:');
      s2.writeln('  1. Shear Diagram V(x)    = area under load diagram w(x)');
      s2.writeln('  2. Moment Diagram M(x)   = area under shear diagram V(x)');
      s2.writeln('  3. Slope Change Δθ(x)    = area under curvature diagram M(x)/EI');
      s2.writeln('  4. Deflection v(x)       = area under slope diagram θ(x)');
      s2.writeln();
      for (final m in [...model.members]..sort((a, b) => a.id.compareTo(b.id))) {
        final mr = result.memberResults[m.id]!;
        final areaW = m.udl.totalTransverseForce(mr.length);
        final ptLoad = m.pointLoad?.py ?? 0.0;
        s2.writeln(
          '  ${m.displayLabel} (L=${units.formatLength(mr.length)}): '
          'ΔV = V_end − V_start = ${units.formatForce(mr.endShear - mr.startShear, decimals: 2)} '
          '(Area under w + Pt = ${units.formatForce(areaW + ptLoad, decimals: 2)}) | '
          'M: ${units.formatMoment(mr.startMoment, decimals: 1)} → ${units.formatMoment(mr.endMoment, decimals: 1)}',
        );
      }
      steps.add(
        SolutionStep(
          number: 2,
          title: 'Graphical Integration (w → V → M → θ → v)',
          explanation:
              'For beams and frames, the graphical method constructs successive curves by area integration: the slope of V(x) equals w(x), the slope of M(x) equals V(x), and a jump in V(x) equals the applied point load.',
          formula: 'dV/dx = w(x),   dM/dx = V(x),   dθ/dx = M(x)/(EI),   dv/dx = θ(x)',
          body: s2.toString().trimRight(),
        ),
      );

      final s3 = StringBuffer();
      if (ga.hasArchThrust) {
        s3.writeln(
          'Funicular Polygon / Line of Thrust Detected (Arch Action):\n'
          '  • Pole Distance (Horizontal Thrust) H = ${units.formatForce(ga.horizontalThrust, decimals: 2)}\n'
          '  • At every section x along the arch, bending moment equals:\n'
          '      M(x) = H · e(x)\n'
          '    where e(x) = y_thrust(x) − y_arch(x) is the vertical offset between\n'
          '    the funicular line of thrust and the arch centerline.',
        );
        s3.writeln();
        s3.writeln('Member Peak Eccentricity e_max = |M_max| / H:');
        for (final m in [...model.members]..sort((a, b) => a.id.compareTo(b.id))) {
          final mr = result.memberResults[m.id]!;
          final ecc = mr.maxAbsMoment / ga.horizontalThrust;
          s3.writeln(
            '  ${m.displayLabel}: |M_max| = ${units.formatMoment(mr.maxAbsMoment, decimals: 2)}  '
            '⇒  e_max = ${units.formatLength(ecc, decimals: 3)}',
          );
        }
      } else {
        s3.writeln(
          'To construct the Funicular (Link) Polygon by hand:\n'
          '  1. Choose any pole O at horizontal distance H from the vertical load line.\n'
          '  2. Draw polar rays OA, OB, OC, ... to each vertex of the force polygon.\n'
          '  3. Transfer lines parallel to each ray across the corresponding load spaces.\n'
          '  4. The closing string determines the support reactions by drawing a parallel\n'
          '     ray through pole O back onto the load line.\n'
          '  5. Bending moment at any section is M(x) = H · (vertical ordinate y(x)).',
        );
      }
      steps.add(
        SolutionStep(
          number: 3,
          title: ga.hasArchThrust
              ? 'Funicular Polygon & Arch Line of Thrust'
              : 'Funicular (Link) Polygon Procedure',
          explanation: ga.hasArchThrust
              ? 'By Eddy\'s Theorem, the bending moment in a 2-hinged or 3-hinged arch is proportional to the vertical distance between the funicular polygon (line of thrust) and the physical arch axis.'
              : 'The funicular (link) polygon graphically resolves parallel or inclined loads into support reactions and directly scales the bending moment diagram using pole distance H.',
          formula: 'M(x) = H · e(x)   (Eddy\'s Theorem / Pole Distance Method)',
          body: s3.toString().trimRight(),
        ),
      );
    }

    return _assembleReport(
      methodLabel: 'Graphical Method (Force Polygon, Bow\'s Notation & Funicular)',
      model: model,
      units: units,
      steps: steps,
      titleSuffix: 'Graphical Solution',
    );
  }

  static SolutionReport _assembleReport({
    required String methodLabel,
    required StructuralModel model,
    required UnitConverter units,
    required List<SolutionStep> steps,
    required String titleSuffix,
  }) {
    final buf = StringBuffer();
    buf.writeln('================================================================');
    buf.writeln('GRAVITY — ${model.mode.label.toUpperCase()} ANALYSIS ($titleSuffix)');
    buf.writeln('Structure : ${model.name}');
    buf.writeln('Method    : $methodLabel');
    buf.writeln('Units     : ${units.system.label} (${units.system.summary})');
    buf.writeln('================================================================');
    buf.writeln();

    for (final step in steps) {
      buf.writeln('STEP ${step.number}: ${step.title}');
      buf.writeln('-' * 64);
      buf.writeln(step.explanation);
      if (step.formula != null && step.formula!.isNotEmpty) {
        buf.writeln();
        buf.writeln('Governing Equation(s):');
        buf.writeln(step.formula);
      }
      buf.writeln();
      buf.writeln(step.body);
      buf.writeln();
    }

    buf.writeln('================================================================');
    buf.writeln('END OF SOLUTION — Generated by gravity for iOS');
    buf.writeln('================================================================');

    return SolutionReport(
      title: '${model.name} — $titleSuffix',
      subtitle:
          '${model.mode.label} · ${model.nodes.length} nodes · ${model.members.length} members · ${units.system.label}',
      steps: steps,
      fullText: buf.toString(),
    );
  }
}
