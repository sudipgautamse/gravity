import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/data/presets.dart';
import 'package:structlab/models/structural_model.dart';
import 'package:structlab/models/unit_system.dart';
import 'package:structlab/solver/dsm_solver.dart';
import 'package:structlab/solver/solution_report.dart';

void main() {
  group('DSM Solver — Exact Textbook Verification', () {
    test('Simply supported beam with midspan point load (M=PL/4, δ=PL³/48EI)', () {
      const l = 6.0;
      const p = 20000.0; // 20 kN down
      const e = 200e9;
      const a = 50e-4;
      const iz = 8000e-8;

      const model = StructuralModel(
        name: 'SS Beam',
        mode: AnalysisMode.frame,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
          StructuralNode(id: 2, x: l, y: 0, support: SupportType.rollerX),
        ],
        members: [
          StructuralMember(
            id: 1,
            startNodeId: 1,
            endNodeId: 2,
            modulusE: e,
            areaA: a,
            inertiaI: iz,
            pointLoad: MemberPointLoad(aRatio: 0.5, py: -p),
          ),
        ],
      );

      final res = DsmSolver.solve(model);
      expect(res.isSuccess, isTrue);
      expect(res.equilibrium!.isBalanced, isTrue);
      expect(res.reactions[1]!.ry, closeTo(p / 2, 1e-2));
      expect(res.reactions[2]!.ry, closeTo(p / 2, 1e-2));

      final mr = res.memberResults[1]!;
      expect(mr.maxPositiveMoment, closeTo(p * l / 4, 1.0));
      expect(mr.maxAbsShear, closeTo(p / 2, 1.0));
      expect(
        mr.maxTransverseDeflection,
        closeTo(p * l * l * l / (48 * e * iz), 1e-6),
      );
    });

    test('Fixed-fixed beam with UDL (M_end=-wL²/12, M_mid=+wL²/24, δ=wL⁴/384EI)', () {
      const l = 8.0;
      const w = 15000.0; // 15 kN/m down
      const e = 200e9;
      const a = 60e-4;
      const iz = 10000e-8;

      const model = StructuralModel(
        name: 'Fixed-Fixed Beam',
        mode: AnalysisMode.frame,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.fixed),
          StructuralNode(id: 2, x: l, y: 0, support: SupportType.fixed),
        ],
        members: [
          StructuralMember(
            id: 1,
            startNodeId: 1,
            endNodeId: 2,
            modulusE: e,
            areaA: a,
            inertiaI: iz,
            udl: MemberDistributedLoad(wy: -w),
          ),
        ],
      );

      final res = DsmSolver.solve(model);
      expect(res.isSuccess, isTrue);
      expect(res.equilibrium!.isBalanced, isTrue);

      final mr = res.memberResults[1]!;
      expect(mr.startMoment, closeTo(-w * l * l / 12, 1.0));
      expect(mr.endMoment, closeTo(-w * l * l / 12, 1.0));
      expect(mr.maxPositiveMoment, closeTo(w * l * l / 24, 10.0));
      expect(
        mr.maxTransverseDeflection,
        closeTo(w * math.pow(l, 4) / (384 * e * iz), 1e-6),
      );
    });

    test('Cantilever beam with tip downward load (M=-PL, δ=PL³/3EI)', () {
      const l = 4.0;
      const p = 10000.0;
      const e = 200e9;
      const a = 50e-4;
      const iz = 6000e-8;

      const model = StructuralModel(
        name: 'Cantilever',
        mode: AnalysisMode.frame,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.fixed),
          StructuralNode(id: 2, x: l, y: 0, fy: -p),
        ],
        members: [
          StructuralMember(
            id: 1,
            startNodeId: 1,
            endNodeId: 2,
            modulusE: e,
            areaA: a,
            inertiaI: iz,
          ),
        ],
      );

      final res = DsmSolver.solve(model);
      expect(res.isSuccess, isTrue);
      expect(res.reactions[1]!.ry, closeTo(p, 1e-2));
      expect(res.reactions[1]!.mz, closeTo(p * l, 1e-1));
      expect(
        res.displacements[2]!.uy,
        closeTo(-p * l * l * l / (3 * e * iz), 1e-6),
      );
      expect(
        res.displacements[2]!.rz,
        closeTo(-p * l * l / (2 * e * iz), 1e-6),
      );
    });

    test('Determinate triangular truss (exact axial forces by method of joints)', () {
      // Equilateral triangle span 4 m, apex at (2, 2), vertical load -20 kN at apex
      // Slope is 45°, so diagonal compression = 10*sqrt(2) = 14.142 kN, bottom tension = 10 kN
      const model = StructuralModel(
        name: 'Triangle Truss',
        mode: AnalysisMode.truss,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
          StructuralNode(id: 2, x: 4, y: 0, support: SupportType.rollerX),
          StructuralNode(id: 3, x: 2, y: 2, fy: -20000),
        ],
        members: [
          StructuralMember(id: 1, startNodeId: 1, endNodeId: 2), // bottom tie
          StructuralMember(id: 2, startNodeId: 1, endNodeId: 3), // left chord
          StructuralMember(id: 3, startNodeId: 3, endNodeId: 2), // right chord
        ],
      );

      final res = DsmSolver.solve(model);
      expect(res.isSuccess, isTrue);
      expect(res.equilibrium!.isBalanced, isTrue);
      expect(res.memberResults[1]!.averageAxial, closeTo(10000.0, 1e-1));
      expect(
        res.memberResults[2]!.averageAxial,
        closeTo(-10000.0 * math.sqrt(2), 1e-1),
      );
      expect(
        res.memberResults[3]!.averageAxial,
        closeTo(-10000.0 * math.sqrt(2), 1e-1),
      );
    });

    test('All built-in presets solve accurately and satisfy global equilibrium', () {
      for (final preset in StructuralPresets.all()) {
        final res = DsmSolver.solve(preset);
        expect(res.isSuccess, isTrue, reason: '${preset.name} failed: ${res.errorMessage}');
        expect(
          res.equilibrium!.isBalanced,
          isTrue,
          reason: '${preset.name} equilibrium residual too large',
        );

        // Verify solution report generates cleanly in both SI and US units
        for (final sys in UnitSystem.values) {
          final report = SolutionReportGenerator.generate(
            model: preset,
            result: res,
            units: UnitConverter(sys),
            includeFullMatrices: true,
          );
          expect(report.steps.length, greaterThanOrEqualTo(7));
          expect(report.fullText, contains('GRAVITY'));
          expect(report.fullText, contains('VERIFIED'));
        }
      }
    });

    test('Detects unstable rectangular truss without bracing', () {
      const unstable = StructuralModel(
        name: 'Unbraced Box',
        mode: AnalysisMode.truss,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
          StructuralNode(id: 2, x: 4, y: 0, support: SupportType.rollerX),
          StructuralNode(id: 3, x: 4, y: 3, fx: 10000),
          StructuralNode(id: 4, x: 0, y: 3),
        ],
        members: [
          StructuralMember(id: 1, startNodeId: 1, endNodeId: 2),
          StructuralMember(id: 2, startNodeId: 2, endNodeId: 3),
          StructuralMember(id: 3, startNodeId: 3, endNodeId: 4),
          StructuralMember(id: 4, startNodeId: 4, endNodeId: 1),
        ],
      );

      final res = DsmSolver.solve(unstable);
      expect(res.isSuccess, isFalse);
      expect(res.errorMessage, isNotNull);
    });

    test('2-Hinged and 3-Hinged Parabolic Arches (exact Ds, M_crown=0, thrust H)', () {
      final arch2 = StructuralPresets.twoHingedArch();
      expect(arch2.staticIndeterminacy, 1);
      final r2 = DsmSolver.solve(arch2);
      expect(r2.isSuccess, isTrue);
      expect(r2.equilibrium!.isBalanced, isTrue);

      final arch3 = StructuralPresets.threeHingedArch();
      expect(arch3.staticIndeterminacy, 0);
      final r3 = DsmSolver.solve(arch3);
      expect(r3.isSuccess, isTrue);
      expect(r3.equilibrium!.isBalanced, isTrue);

      // Crown hinge is at end of member 6 (node 7 at x=6, y=4)
      expect(r3.memberResults[6]!.endMoment, closeTo(0.0, 1e-2));
      // Analytical horizontal thrust H for P=60 kN at crown (x=6) + P=30 kN at x=3, L=12, f=4:
      // R_left = (60*6 + 30*9)/12 = 52.5 kN, R_right = 37.5 kN
      // M_beam_at_crown (from right) = 37.5 * 6 = 225 kN·m -> H = 225 / 4 = 56.25 kN
      expect(r3.reactions[1]!.ry, closeTo(52500.0, 1.0));
      expect(r3.reactions[13]!.ry, closeTo(37500.0, 1.0));
      expect(r3.reactions[1]!.rx, closeTo(56250.0, 1.0));
      expect(r3.reactions[13]!.rx, closeTo(-56250.0, 1.0));
    });

    test('Fixed-fixed beam with triangular Linear UVL (0 -> -w0)', () {
      const l = 6.0;
      const w0 = 12000.0; // 12 kN/m peak at right end
      const e = 200e9;
      const a = 60e-4;
      const iz = 10000e-8;

      const model = StructuralModel(
        name: 'Fixed-Fixed Linear UVL',
        mode: AnalysisMode.frame,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.fixed),
          StructuralNode(id: 2, x: l, y: 0, support: SupportType.fixed),
        ],
        members: [
          StructuralMember(
            id: 1,
            startNodeId: 1,
            endNodeId: 2,
            modulusE: e,
            areaA: a,
            inertiaI: iz,
            udl: MemberDistributedLoad(
              kind: DistributedLoadKind.linearUvl,
              wy: 0.0,
              wyEnd: -w0,
            ),
          ),
        ],
      );

      final res = DsmSolver.solve(model);
      expect(res.isSuccess, isTrue);
      expect(res.equilibrium!.isBalanced, isTrue);
      expect(res.reactions[1]!.ry, closeTo(3.0 * w0 * l / 20.0, 1e-1));
      expect(res.reactions[2]!.ry, closeTo(7.0 * w0 * l / 20.0, 1e-1));

      final mr = res.memberResults[1]!;
      expect(mr.startMoment, closeTo(-w0 * l * l / 30.0, 1.0));
      expect(mr.endMoment, closeTo(-w0 * l * l / 20.0, 1.0));

      final report = SolutionReportGenerator.generate(
        model: model,
        result: res,
        units: const UnitConverter(UnitSystem.si),
      );
      expect(report.fullText, contains('Linear UVL'));
    });

    test('Simply supported beam with 2nd-degree parabolic UVL', () {
      const l = 6.0;
      const w0 = 10000.0; // peak downward intensity at midspan: w(x) = -4w0(x/L)(1-x/L)
      const quadA = 4.0 * w0 / (l * l);
      const quadB = -4.0 * w0 / l;
      const e = 200e9;
      const a = 60e-4;
      const iz = 10000e-8;

      const model = StructuralModel(
        name: 'SS Parabolic UVL',
        mode: AnalysisMode.frame,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
          StructuralNode(id: 2, x: l, y: 0, support: SupportType.rollerX),
        ],
        members: [
          StructuralMember(
            id: 1,
            startNodeId: 1,
            endNodeId: 2,
            modulusE: e,
            areaA: a,
            inertiaI: iz,
            udl: MemberDistributedLoad(
              kind: DistributedLoadKind.parabolicUvl,
              quadA: quadA,
              quadB: quadB,
              quadC: 0.0,
            ),
          ),
        ],
      );

      final res = DsmSolver.solve(model);
      expect(res.isSuccess, isTrue);
      expect(res.equilibrium!.isBalanced, isTrue);
      // Total load = 2/3 * w0 * L => symmetric reactions = w0 * L / 3
      expect(res.reactions[1]!.ry, closeTo(w0 * l / 3.0, 1e-1));
      expect(res.reactions[2]!.ry, closeTo(w0 * l / 3.0, 1e-1));

      final mr = res.memberResults[1]!;
      // Exact midspan moment = 5 * w0 * L^2 / 48
      expect(mr.maxPositiveMoment, closeTo(5.0 * w0 * l * l / 48.0, 1.0));
      expect(mr.startMoment, closeTo(0.0, 1e-2));
      expect(mr.endMoment, closeTo(0.0, 1e-2));

      final report = SolutionReportGenerator.generate(
        model: model,
        result: res,
        units: const UnitConverter(UnitSystem.us),
      );
      expect(report.fullText, contains('2nd° UVL'));
    });
  });

  group('UnitConverter round-trip accuracy', () {
    test('SI -> US -> SI round trips cleanly', () {
      const us = UnitConverter(UnitSystem.us);
      expect(us.lengthToSI(us.lengthFromSI(12.5)), closeTo(12.5, 1e-10));
      expect(us.forceToSI(us.forceFromSI(45000)), closeTo(45000, 1e-6));
      expect(us.momentToSI(us.momentFromSI(120000)), closeTo(120000, 1e-5));
      expect(us.modulusToSI(us.modulusFromSI(200e9)), closeTo(200e9, 1e-1));
      expect(us.areaToSI(us.areaFromSI(53.8e-4)), closeTo(53.8e-4, 1e-10));
      expect(us.inertiaToSI(us.inertiaFromSI(8356e-8)), closeTo(8356e-8, 1e-12));
    });
  });
}
