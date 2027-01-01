import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/data/presets.dart';
import 'package:structlab/models/structural_model.dart';
import 'package:structlab/models/unit_system.dart';
import 'package:structlab/solver/dsm_solver.dart';
import 'package:structlab/solver/solution_methods.dart';
import 'package:structlab/widgets/solution_sheet.dart';

void main() {
  group('Moment-Area & Graphical Methods Verification', () {
    test('Moment-Area exact match on simply supported beam with midspan load', () {
      const l = 6.0;
      const p = 20000.0;
      const e = 200e9;
      const a = 50e-4;
      const iz = 8000e-8;
      const ei = e * iz;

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
      final ma = MomentAreaAnalysis.compute(model, res);
      expect(ma.members.length, 1);
      final md = ma.members.first;

      // Exact triangle area: (1/2) * L * (PL/4EI) = PL²/(8EI)
      expect(md.thetaBA, closeTo(p * l * l / (8 * ei), 1e-10));
      expect(md.thetaBA, closeTo(md.dsmThetaBA, 1e-9));
      // Symmetric tangential deviations: t_{B/A} = t_{A/B} = PL³/(16EI)
      expect(md.tBA, closeTo(p * l * l * l / (16 * ei), 1e-9));
      expect(md.tAB, closeTo(md.dsmTAB, 1e-9));
      expect(md.midDefl, closeTo(-p * l * l * l / (48 * ei), 1e-7));

      final report = SolutionReportMethods.generateMomentArea(
        model: model,
        result: res,
        units: const UnitConverter(UnitSystem.si),
      );
      expect(report.steps.length, 4);
      expect(report.fullText, contains('Mohr\'s Two Theorems'));
    });

    test('Moment-Area exact match on fixed-fixed beam with 2nd-degree UVL', () {
      const l = 6.0;
      const w0 = 10000.0;
      const model = StructuralModel(
        name: 'Fixed-Fixed Parabolic UVL',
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
            modulusE: 200e9,
            areaA: 60e-4,
            inertiaI: 10000e-8,
            udl: MemberDistributedLoad(
              kind: DistributedLoadKind.parabolicUvl,
              quadA: 4.0 * w0 / (l * l),
              quadB: -4.0 * w0 / l,
              quadC: 0.0,
            ),
          ),
        ],
      );

      final res = DsmSolver.solve(model);
      final ma = MomentAreaAnalysis.compute(model, res);
      final md = ma.members.first;

      // Both fixed-end slope change and tangential deviation MUST be zero.
      expect(md.thetaBA, closeTo(0.0, 1e-9));
      expect(md.tBA, closeTo(0.0, 1e-9));
      expect(md.pointsOfContraflexure.length, 2);
      expect(md.hasSignChange, isTrue);
    });

    test('Graphical Force Polygon closes for every built-in preset (frames, arches, trusses)', () {
      for (final preset in StructuralPresets.all()) {
        final res = DsmSolver.solve(preset);
        final ga = GraphicalAnalysisData.compute(preset, res);
        expect(ga.externalSegments, isNotEmpty);
        expect(
          ga.externalClosureError,
          lessThan(1.0),
          reason: '${preset.name} external force polygon failed to close',
        );

        if (preset.mode == AnalysisMode.truss) {
          expect(ga.joints.length, preset.nodes.length);
          for (final j in ga.joints) {
            expect(j.closureError, lessThan(1.0));
          }
        }

        final report = SolutionReportMethods.generateGraphical(
          model: preset,
          result: res,
          units: const UnitConverter(UnitSystem.si),
        );
        expect(report.steps.length, greaterThanOrEqualTo(3));
        expect(report.fullText, contains('Bow\'s Notation'));
      }
    });

    test('Graphical detects Line of Thrust on 3-hinged arch preset', () {
      final arch = StructuralPresets.threeHingedArch();
      final res = DsmSolver.solve(arch);
      final ga = GraphicalAnalysisData.compute(arch, res);
      expect(ga.hasArchThrust, isTrue);
      expect(ga.horizontalThrust, closeTo(56250.0, 1.0));

      final report = SolutionReportMethods.generateGraphical(
        model: arch,
        result: res,
        units: const UnitConverter(UnitSystem.si),
      );
      expect(report.fullText, contains('Eddy\'s Theorem'));
    });

    test('Logan Graphical Method verifies C²+S²=1, [T]^T[T]=[I], {d\'}=[T]{d}, and [C\'] stress', () {
      const model = StructuralModel(
        name: 'Logan Triangle Truss',
        mode: AnalysisMode.truss,
        nodes: [
          StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
          StructuralNode(id: 2, x: 4, y: 0, support: SupportType.rollerX),
          StructuralNode(id: 3, x: 2, y: 2, fy: -20000),
        ],
        members: [
          StructuralMember(id: 1, startNodeId: 1, endNodeId: 2),
          StructuralMember(id: 2, startNodeId: 1, endNodeId: 3),
          StructuralMember(id: 3, startNodeId: 3, endNodeId: 2),
        ],
      );

      final res = DsmSolver.solve(model);
      final la = LoganGraphicalAnalysis.compute(model, res);
      expect(la.members.length, 3);

      for (final m in la.members) {
        expect(m.cosTheta * m.cosTheta + m.sinTheta * m.sinTheta, closeTo(1.0, 1e-12));
        expect(m.orthogonalityError, lessThan(1e-12));
        expect(m.u1Local, closeTo(m.cosTheta * m.u1 + m.sinTheta * m.v1, 1e-12));
        expect(m.v1Local, closeTo(-m.sinTheta * m.u1 + m.cosTheta * m.v1, 1e-12));
        // Logan stress equation: σ = (E/L) * (u2' - u1'), F = σ * A
        final forceFromStress = m.modulusE * m.areaA * (m.u2Local - m.u1Local) / m.length;
        expect(forceFromStress, closeTo(res.memberResults[m.memberId]!.averageAxial, 1e-2));
      }

      final report = SolutionReportMethods.generateLoganGraphical(
        model: model,
        result: res,
        units: const UnitConverter(UnitSystem.si),
      );
      expect(report.steps.length, 4);
      expect(report.fullText, contains('Daryl L. Logan'));
      expect(report.fullText, contains('Logan Eq. 3.3.13'));
      expect(report.fullText, contains('[C\']'));
    });

    testWidgets('SolutionSheet switches smoothly between DSM, Moment-Area, and Graphical (Logan & Force Polygon)', (tester) async {
      final model = StructuralPresets.portalFrame();
      final res = DsmSolver.solve(model);

      await tester.pumpWidget(
        CupertinoApp(
          home: SolutionSheet(
            model: model,
            result: res,
            units: const UnitConverter(UnitSystem.si),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Direct Stiffness Method · SI Metric'), findsOneWidget);

      await tester.tap(find.text('Moment-Area'));
      await tester.pumpAndSettle();
      expect(find.text('Mohr\'s Two Theorems (M/EI) · SI Metric'), findsOneWidget);
      expect(find.textContaining('Curvature & Tangential Deviation'), findsOneWidget);

      await tester.tap(find.text('Graphical'));
      await tester.pumpAndSettle();
      expect(find.text('Logan Graphical Method ([T] & Forces) · SI Metric'), findsOneWidget);
      expect(find.textContaining('Logan Graphical Axes & Vector Projection'), findsOneWidget);

      await tester.tap(find.text('Force Polygon'));
      await tester.pumpAndSettle();
      expect(find.textContaining('External Force Polygon'), findsWidgets);

      await tester.tap(find.text('Mixed'));
      await tester.pumpAndSettle();
      expect(find.text('Mixed / Hybrid Method · SI Metric'), findsOneWidget);
      expect(find.text('Mixed Method Cross-Verification'), findsOneWidget);
    });

    test('Mixed / Hybrid method generates 5-step verified report for all built-in presets', () {
      for (final preset in StructuralPresets.all()) {
        final res = DsmSolver.solve(preset);
        final report = SolutionReportMethods.generateMixed(
          model: preset,
          result: res,
          units: const UnitConverter(UnitSystem.si),
        );
        expect(report.steps.length, 5);
        expect(report.fullText, contains('Unified Cross-Verification Scorecard'));
        expect(report.fullText, contains('PASS ✓'));
      }
    });
  });
}
