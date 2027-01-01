import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/screens/home_screen.dart';
import 'package:structlab/solver/hydraulics_solver.dart';
import 'package:structlab/solver/wall_dam_solver.dart';

void main() {
  group('Hydraulics Solver — Ogee Weir & Undersluice', () {
    test('Ogee spillway computes Q, Le, WES profile, and hydraulic jump', () {
      const inp = OgeeWeirInput(
        crestLength: 24,
        designHead: 3.0,
        actualHead: 3.0,
        approachHeight: 12.0,
        numPiers: 2,
      );
      final res = HydraulicsSolver.solveOgeeWeir(inp);
      expect(res.discharge, greaterThan(200.0));
      expect(res.effectiveLength, lessThan(24.0));
      expect(res.effectiveHead, greaterThan(inp.actualHead));
      expect(res.profile.first.x, 0.0);
      expect(res.profile.first.y, 0.0);
      expect(res.profile.last.y, lessThan(0.0));
      expect(res.conjugateDepth, greaterThan(res.toeDepth));
      expect(res.froudeToe, greaterThan(1.5));
      expect(res.reportText, contains('OGEE SPILLWAY'));
    });

    test('Undersluice switches automatically between Free and Submerged flow', () {
      const free = UndersluiceInput(
        bayWidth: 4.0,
        numBays: 2,
        gateOpening: 1.0,
        upstreamDepth: 6.0,
        tailwaterDepth: 1.0,
      );
      final rFree = HydraulicsSolver.solveUndersluice(free);
      expect(rFree.isSubmerged, isFalse);
      expect(rFree.discharge, greaterThan(30.0));
      expect(rFree.gateThrustPerBay, greaterThan(100000.0));

      final sub = free.copyWith(tailwaterDepth: 4.8);
      final rSub = HydraulicsSolver.solveUndersluice(sub);
      expect(rSub.isSubmerged, isTrue);
      expect(rSub.discharge, lessThan(rFree.discharge));
    });
  });

  group('Wall / Dam Solver — Variable Sections & Seismic Base Shear kh', () {
    test('Cantilever vs Counterfort retaining wall with constant-then-linear stem/raft & seismic kh', () {
      const staticWall = RetainingWallInput(
        includeSeismic: false,
        stemHeight: 5.0,
        stemTopThick: 0.30,
        stemBaseThick: 0.60,
        stemConstHeight: 1.5,
        toeProjection: 1.2,
        toeConstLen: 0.4,
        toeTipThick: 0.35,
        heelProjection: 2.6,
        heelConstLen: 0.8,
        heelTipThick: 0.40,
      );
      final rStatic = WallDamSolver.solveRetainingWall(staticWall);
      final rSeis = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(includeSeismic: true, kh: 0.15, kv: 0.05),
      );

      expect(rStatic.baseWidth, closeTo(4.4, 1e-6));
      expect(rSeis.totalHorizontal, greaterThan(rStatic.totalHorizontal));
      expect(rSeis.fosOverturning, lessThan(rStatic.fosOverturning));
      expect(rSeis.kae, greaterThan(rStatic.ka));
      expect(rSeis.dynamicEarthInc, greaterThan(0.0));
      expect(rSeis.seismicInertia, greaterThan(0.0));

      final rCf = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(wallType: WallType.counterfort, counterfortSpacing: 3.0),
      );
      expect(rCf.totalVertical, greaterThan(rStatic.totalVertical));
      expect(rCf.reportText, contains('COUNTERFORT'));

      // Dynamic hydrodynamic pressure behind wall when water table > 0 and seismic enabled
      final rWetDyn = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(
          waterTableHeight: 4.0,
          includeSeismic: true,
          includeDynamicHydro: true,
          kh: 0.15,
        ),
      );
      final rWetNoDyn = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(
          waterTableHeight: 4.0,
          includeSeismic: true,
          includeDynamicHydro: false,
          kh: 0.15,
        ),
      );
      expect(rWetDyn.dynamicHydroForce, greaterThan(0.0));
      expect(rWetNoDyn.dynamicHydroForce, 0.0);
      expect(rWetDyn.totalHorizontal, greaterThan(rWetNoDyn.totalHorizontal));
    });

    test('Concrete Gravity Dam checks drainage gallery uplift & Westergaard seismic', () {
      const base = GravityDamInput(hasDrainageGallery: false, includeSeismic: false);
      final rFull = WallDamSolver.solveGravityDam(base);
      final rDrain = WallDamSolver.solveGravityDam(base.copyWith(hasDrainageGallery: true));
      final rSeis = WallDamSolver.solveGravityDam(
        base.copyWith(hasDrainageGallery: true, includeSeismic: true, kh: 0.15),
      );

      expect(rDrain.upliftForce, lessThan(rFull.upliftForce));
      expect(rSeis.westergaardForce, greaterThan(0.0));
      expect(rSeis.zangerCm, greaterThan(0.3));
      expect(rSeis.zangerCm, lessThanOrEqualTo(0.735));
      expect(rSeis.seismicBodyInertia, greaterThan(0.0));
      expect(rSeis.principalToeStress, greaterThanOrEqualTo(rSeis.sigmaToe));
    });

    test('Earth Dam seepage & pseudo-static seismic stability', () {
      const inp = EarthDamInput(includeSeismic: false);
      final rStatic = WallDamSolver.solveEarthDam(inp);
      final rSeis = WallDamSolver.solveEarthDam(inp.copyWith(includeSeismic: true, kh: 0.12));

      expect(rStatic.seepagePerMeter, greaterThan(0.0));
      expect(rSeis.dynamicHydroForce, greaterThan(0.0));
      expect(rSeis.fosDownstreamSeepage, lessThan(rStatic.fosDownstreamSeepage));
      expect(rSeis.fosUpstreamRapidDrawdown, lessThan(rStatic.fosUpstreamRapidDrawdown));
    });

    test('Concrete Arch Dam cylinder & Lamé thick-wall stresses', () {
      const inp = ArchDamInput(includeSeismic: false);
      final rStatic = WallDamSolver.solveArchDam(inp);
      final rSeis = WallDamSolver.solveArchDam(inp.copyWith(includeSeismic: true, kh: 0.15));
      final rNoDyn = WallDamSolver.solveArchDam(
        inp.copyWith(includeSeismic: true, includeDynamicHydro: false, kh: 0.15),
      );

      expect(rStatic.thickHoopStressMpa, greaterThan(rStatic.thinHoopStressMpa));
      expect(rSeis.abutmentThrustPerMeter, greaterThan(rStatic.abutmentThrustPerMeter));
      expect(rSeis.seismicDynamicPressure, greaterThan(0.0));
      expect(rNoDyn.seismicDynamicPressure, 0.0);
    });

    testWidgets('HomeScreen switches smoothly into Hydraulics, Wall / Dam, and Dark Mode via 3-dots menu', (tester) async {
      var darkToggled = false;
      await tester.pumpWidget(
        CupertinoApp(
          home: HomeScreen(
            isDark: false,
            onToggleTheme: () => darkToggled = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Hydraulics via 3-dots menu
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
      await tester.pumpAndSettle();
      expect(find.text('Switch to Dark Mode'), findsOneWidget);
      await tester.tap(find.text('Hydraulics'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ogee Spillway Cross-Section'), findsOneWidget);

      await tester.tap(find.text('Undersluice'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Undersluice Gate Flow'), findsOneWidget);

      // Switch to Wall / Dam Analysis via 3-dots menu
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wall / Dam Analysis'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Retaining Wall & Bearing'), findsOneWidget);

      await tester.tap(find.text('Gravity'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Concrete Gravity Dam Monolith'), findsOneWidget);

      await tester.tap(find.text('Earth'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Casagrande Phreatic Line'), findsOneWidget);

      await tester.tap(find.text('Arch'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Concrete Arch Dam Plan'), findsOneWidget);

      // Toggle Dark Mode from bottom of 3-dots menu
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch to Dark Mode'));
      await tester.pumpAndSettle();
      expect(darkToggled, isTrue);

      // Verify state retention: switching back to Hydraulics keeps Undersluice active
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hydraulics'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Undersluice Gate Flow'), findsOneWidget);

      // Verify Calculator & Tools opens full-page (no modal Done button)
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Calculator & Tools'));
      await tester.pumpAndSettle();
      expect(find.text('Done'), findsNothing);
      expect(find.text('S⇔D'), findsOneWidget);
    });
  });
}
