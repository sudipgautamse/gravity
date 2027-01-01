import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/screens/home_screen.dart';
import 'package:structlab/solver/hydraulics_solver.dart';
import 'package:structlab/solver/wall_dam_solver.dart';
import 'package:structlab/widgets/wall_dam_sheet.dart';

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
        gateHeight: 2.0,
        openingPercent: 50.0,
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

    test('Ogee Given Q -> H solves back to target discharge and designs USBR Type I/II/III depressed basin', () {
      const qInp = OgeeWeirInput(
        solveMode: OgeeSolveMode.givenDischarge,
        designDischarge: 320.0,
        crestLength: 24.0,
        designHead: 3.0,
        approachHeight: 12.0,
        riverBedElev: 105.0,
        tailwaterDepth: 2.0,
        basinType: StillingBasinType.type1,
      );
      final r1 = HydraulicsSolver.solveOgeeWeir(qInp);
      final r2 = HydraulicsSolver.solveOgeeWeir(qInp.copyWith(basinType: StillingBasinType.type2));
      final r3 = HydraulicsSolver.solveOgeeWeir(qInp.copyWith(basinType: StillingBasinType.type3));

      expect(r1.discharge, closeTo(320.0, 0.5));
      expect(r1.stillingBasin.depressionDepth, greaterThan(0.0));
      expect(
        r1.stillingBasin.basinBedElev,
        closeTo(105.0 - r1.stillingBasin.depressionDepth, 1e-6),
      );
      expect(
        r1.stillingBasin.availableTailwater,
        greaterThanOrEqualTo(r1.stillingBasin.requiredTailwater - 0.05),
      );
      // USBR Monograph 25 lengths: Type I > Type II > Type III
      expect(r1.stillingBasin.basinLength, greaterThan(r2.stillingBasin.basinLength));
      expect(r2.stillingBasin.basinLength, greaterThan(r3.stillingBasin.basinLength));
      expect(r2.stillingBasin.endSillHeight, greaterThan(0.0));
      expect(r2.stillingBasin.baffleHeight, 0.0);
      expect(r3.stillingBasin.baffleHeight, greaterThan(0.0));
      expect(r3.stillingBasin.chuteBlockHeight, greaterThan(0.0));
    });

    test('Undersluice supports 0%, 10%, 20%, 50%, 75%, and 100% (Whole) openings', () {
      const base = UndersluiceInput(
        bayWidth: 5.0,
        numBays: 3,
        gateHeight: 3.0,
        upstreamDepth: 5.5,
        tailwaterDepth: 0.8,
      );
      final qs = <double>[];
      for (final pct in [0.0, 10.0, 20.0, 50.0, 75.0, 100.0]) {
        final r = HydraulicsSolver.solveUndersluice(base.copyWith(openingPercent: pct));
        expect(r.totalLength, closeTo(15.0, 1e-6));
        qs.add(r.discharge);
        if (pct == 0.0) {
          expect(r.isClosed, isTrue);
          expect(r.discharge, 0.0);
          expect(r.gateThrustPerBay, greaterThan(0.0));
        }
      }
      for (var i = 1; i < qs.length; i++) {
        expect(qs[i], greaterThan(qs[i - 1]));
      }

      // Free-surface open-bay flow when fully open and upstream depth <= gate height
      final rOpenBay = HydraulicsSolver.solveUndersluice(
        base.copyWith(upstreamDepth: 2.8, openingPercent: 100.0),
      );
      expect(rOpenBay.isFullyOpenFreeSurface, isTrue);
      expect(rOpenBay.gateThrustPerBay, 0.0);

      // Given Q -> Open % inverse solver round-trips accurately
      final rByQ = HydraulicsSolver.solveUndersluice(
        base.copyWith(
          solveMode: UndersluiceSolveMode.givenDischarge,
          designDischarge: 120.0,
        ),
      );
      expect(rByQ.discharge, closeTo(120.0, 0.5));
      expect(rByQ.openingPercentUsed, greaterThan(5.0));
      expect(rByQ.openingPercentUsed, lessThan(100.0));
      expect(rByQ.dischargeExceedsCapacity, isFalse);

      // Exceeding 100% capacity flags warning and clamps to 100%
      final rOver = HydraulicsSolver.solveUndersluice(
        base.copyWith(
          solveMode: UndersluiceSolveMode.givenDischarge,
          designDischarge: 5000.0,
        ),
      );
      expect(rOver.openingPercentUsed, 100.0);
      expect(rOver.dischargeExceedsCapacity, isTrue);

      // Zero discharge closes gate
      final rZero = HydraulicsSolver.solveUndersluice(
        base.copyWith(
          solveMode: UndersluiceSolveMode.givenDischarge,
          designDischarge: 0.0,
        ),
      );
      expect(rZero.isClosed, isTrue);
      expect(rZero.openingPercentUsed, 0.0);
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

      // Bottom constant stem thickness increases concrete self-weight & clamps cleanly
      final rNoBot = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(stemConstHeight: 1.0, stemConstBottomHeight: 0.0),
      );
      final rWithBot = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(stemConstHeight: 1.0, stemConstBottomHeight: 2.0),
      );
      final rClamped = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(stemConstHeight: 3.5, stemConstBottomHeight: 4.0),
      );
      expect(rWithBot.totalVertical, greaterThan(rNoBot.totalVertical));
      expect(rClamped.totalVertical, greaterThan(0.0));
      expect(rClamped.reportText, contains('bot const 1.50m'));

      // RC Rebar design (IS 456:2000)
      final reb = rStatic.rebar!;
      expect(reb.stemMain.astProvMm2, greaterThanOrEqualTo(reb.stemMain.astReqMm2));
      expect(reb.stemMain.spacingMm, inInclusiveRange(50, 300));
      expect(reb.stemDist.spacingMm, inInclusiveRange(50, 300));
      expect(reb.toeSlab.astProvMm2, greaterThanOrEqualTo(reb.toeSlab.astReqMm2));
      expect(reb.heelSlab.astProvMm2, greaterThanOrEqualTo(reb.heelSlab.astReqMm2));
      expect(reb.counterfortRib, isNull);
      expect(reb.tauCMpa, greaterThan(0.0));
      expect(rStatic.reportText, contains('RC REBAR SCHEDULE'));

      final rebCf = rCf.rebar!;
      expect(rebCf.counterfortRib, isNotNull);
      expect(rebCf.counterfortRib!.barCount, greaterThanOrEqualTo(2));
      expect(rebCf.counterfortRib!.astProvMm2, greaterThanOrEqualTo(rebCf.counterfortRib!.astReqMm2));

      final rNoRebar = WallDamSolver.solveRetainingWall(
        staticWall.copyWith(includeRebar: false),
      );
      expect(rNoRebar.rebar, isNull);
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

      // Double-curvature vertical profile & non-uniform abutment thickness
      final rDouble = WallDamSolver.solveArchDam(
        inp.copyWith(
          profileType: ArchDamProfileType.doubleCurvature,
          verticalBulge: 6.0,
          crestOverhang: 3.5,
          abutmentThickFactor: 1.5,
          constBottomHeight: 4.0,
        ),
      );
      final rSingle = WallDamSolver.solveArchDam(
        inp.copyWith(profileType: ArchDamProfileType.singleCurvature),
      );
      expect(rDouble.verticalProfile.length, 13);
      expect(rDouble.verticalProfile.first.z, 0.0);
      expect(rDouble.verticalProfile.last.z, closeTo(inp.height, 1e-6));
      expect(rDouble.verticalRadius.isFinite, isTrue);
      expect(rSingle.verticalRadius.isFinite, isFalse);
      expect(rDouble.verticalArchStressMpa, greaterThan(0.0));
      expect(rDouble.thinHoopStressMpa, lessThan(rSingle.thinHoopStressMpa));
      expect(rDouble.baseAbutmentThick, closeTo(inp.baseThick * 1.5, 1e-6));
      expect(rDouble.abutmentStressMpa, lessThan(rDouble.thinHoopStressMpa));
    });

    test('Wall supports earth height, river training front water, and pure liquid retaining mode', () {
      const liquidWall = RetainingWallInput(
        wallFunction: WallFunction.liquidRetaining,
        stemHeight: 4.5,
        earthHeight: 0.0,
        waterTableHeight: 4.0,
        frontWaterHeight: 0.0,
        liquidGamma: 9.81,
        includeSeismic: false,
      );
      final rLiq = WallDamSolver.solveRetainingWall(liquidWall);
      final rDense = WallDamSolver.solveRetainingWall(
        liquidWall.copyWith(liquidGamma: 12.0),
      );
      // Pure hydrostatic H = 0.5 * gammaL * hw^2
      expect(rLiq.totalHorizontal, closeTo(0.5 * 9.81 * 16.0, 0.1));
      expect(rDense.totalHorizontal, closeTo(0.5 * 12.0 * 16.0, 0.1));
      expect(rLiq.reportText, contains('LIQUID'));

      const bankDry = RetainingWallInput(
        wallFunction: WallFunction.riverTraining,
        stemHeight: 5.0,
        waterTableHeight: 2.5,
        frontWaterHeight: 0.0,
        includeUplift: false,
        includeSeismic: false,
      );
      final rDry = WallDamSolver.solveRetainingWall(bankDry);
      final rRiver = WallDamSolver.solveRetainingWall(
        bankDry.copyWith(frontWaterHeight: 3.5),
      );
      expect(rRiver.fosOverturning, greaterThan(rDry.fosOverturning));
      expect(rRiver.fosSliding, greaterThan(rDry.fosSliding));
      expect(rRiver.reportText, contains('Front River'));

      // With uplift enabled, front river head increases trapezoidal base uplift
      final rDryUp = WallDamSolver.solveRetainingWall(bankDry.copyWith(includeUplift: true));
      final rRiverUp = WallDamSolver.solveRetainingWall(
        bankDry.copyWith(includeUplift: true, frontWaterHeight: 3.5),
      );
      expect(rRiverUp.upliftForce, greaterThan(rDryUp.upliftForce));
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
      expect(find.textContaining('Ogee Spillway & Type III Basin'), findsOneWidget);
      expect(find.text('Given Q → H'), findsOneWidget);

      await tester.tap(find.text('Undersluice'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Undersluice ('), findsOneWidget);
      expect(find.text('Whole'), findsOneWidget);
      expect(find.text('Given Q → Open %'), findsOneWidget);
      await tester.tap(find.text('Given Q → Open %'));
      await tester.pumpAndSettle();
      expect(find.text('Discharge Q (m³/s)'), findsOneWidget);
      expect(find.text('Req. Open'), findsOneWidget);

      // Switch to Wall / Dam Analysis via 3-dots menu
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wall / Dam Analysis'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Retaining Wall & Bearing'), findsOneWidget);
      expect(find.text('River'), findsOneWidget);
      expect(find.text('Liquid'), findsOneWidget);
      expect(find.text('Stem Bot Const (m)'), findsOneWidget);
      final listScroll = find.descendant(
        of: find.byType(WallDamView),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        find.text('RC REBAR DESIGN (IS 456:2000 LIMIT STATE)'),
        300,
        scrollable: listScroll,
      );
      expect(find.text('RC REBAR DESIGN (IS 456:2000 LIMIT STATE)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Gravity'),
        -300,
        scrollable: listScroll,
      );

      await tester.tap(find.text('Gravity'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Concrete Gravity Dam Monolith'), findsOneWidget);

      await tester.tap(find.text('Earth'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Casagrande Phreatic Line'), findsOneWidget);

      await tester.tap(find.text('Arch'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Concrete Arch Dam Plan'), findsOneWidget);
      expect(find.textContaining('Vertical Profile (Double-Curvature Dome)'), findsOneWidget);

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
      expect(find.textContaining('Undersluice ('), findsOneWidget);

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
