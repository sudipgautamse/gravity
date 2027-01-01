/// Interactive Wall / Dam Analysis workspace supporting:
///   1. Retaining Wall (Cantilever & Counterfort) with constant-then-linear
///      stem and base raft projections on both toe and heel sides.
///   2. Concrete Gravity Dam monolith (variable U/S & D/S batters, drainage
///      gallery uplift, silt, wave, Westergaard + body inertia seismic).
///   3. Earth / Embankment Dam (Casagrande seepage & pseudo-static seismic FOS).
///   4. Concrete Arch Dam (thin/thick Lamé cylinder, constant-then-linear
///      thickness, central angle, abutment thrust & seismic hydrodynamic load).
library;

import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../solver/wall_dam_solver.dart';
import '../theme/ios_theme.dart';

enum _WallDamMode {
  wall('Wall'),
  gravity('Gravity'),
  earth('Earth'),
  arch('Arch');

  const _WallDamMode(this.label);
  final String label;
}

class WallDamView extends StatefulWidget {
  const WallDamView({super.key});

  @override
  State<WallDamView> createState() => _WallDamViewState();
}

class _WallDamViewState extends State<WallDamView> {
  _WallDamMode _mode = _WallDamMode.wall;
  RetainingWallInput _wall = const RetainingWallInput();
  GravityDamInput _grav = const GravityDamInput();
  EarthDamInput _earth = const EarthDamInput();
  ArchDamInput _arch = const ArchDamInput();
  bool _copied = false;

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final wallRes = WallDamSolver.solveRetainingWall(_wall);
    final gravRes = WallDamSolver.solveGravityDam(_grav);
    final earthRes = WallDamSolver.solveEarthDam(_earth);
    final archRes = WallDamSolver.solveArchDam(_arch);

    final reportText = switch (_mode) {
      _WallDamMode.wall => wallRes.reportText,
      _WallDamMode.gravity => gravRes.reportText,
      _WallDamMode.earth => earthRes.reportText,
      _WallDamMode.arch => archRes.reportText,
    };

    return Container(
      color: AppColors.groupedBg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
        children: [
          CupertinoSlidingSegmentedControl<_WallDamMode>(
            groupValue: _mode,
            backgroundColor: AppColors.subtleFill,
            thumbColor: AppColors.cardBg,
            children: {
              for (final m in _WallDamMode.values)
                m: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      m.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _mode == m
                            ? AppColors.accent
                            : AppColors.inkSecondary,
                      ),
                    ),
                  ),
                ),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _mode = v);
            },
          ),
          const SizedBox(height: 12),
          ...switch (_mode) {
            _WallDamMode.wall => _buildWall(wallRes),
            _WallDamMode.gravity => _buildGravity(gravRes),
            _WallDamMode.earth => _buildEarth(earthRes),
            _WallDamMode.arch => _buildArch(archRes),
          },
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Analysis Report',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      minimumSize: Size.zero,
                      color: _copied ? AppColors.successBg : AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(8),
                      onPressed: () => _copy(reportText),
                      child: Text(
                        _copied ? 'Copied ✓' : 'Copy Text',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _copied ? AppColors.successText : AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    reportText,
                    style: AppTypography.mono.copyWith(fontSize: 10.6, height: 1.42),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // 1. Retaining Wall (Cantilever / Counterfort)
  // -------------------------------------------------------------------------
  List<Widget> _buildWall(RetainingWallResult res) {
    return [
      _Card(
        title: '${_wall.wallType.label} Retaining Wall & Bearing',
        trailing: 'B = ${res.baseWidth.toStringAsFixed(2)} m',
        child: SizedBox(
          height: 205,
          child: CustomPaint(
            painter: _WallPainter(input: _wall, result: res),
          ),
        ),
      ),
      const SizedBox(height: 10),
      _CheckRow([
        _StatusKpi('FOS OT', res.fosOverturning.toStringAsFixed(2), res.overturningOk),
        _StatusKpi('FOS Slide', res.fosSliding.toStringAsFixed(2), res.slidingOk),
        _StatusKpi('q_toe', '${res.qToe.toStringAsFixed(0)} kPa', res.bearingOk),
      ]),
      const SizedBox(height: 8),
      _CheckRow([
        _StatusKpi('q_heel', '${res.qHeel.toStringAsFixed(0)} kPa', res.withinMiddleThird),
        _StatusKpi('Ka / Kae', '${res.ka.toStringAsFixed(2)} / ${res.kae.toStringAsFixed(2)}', true),
        _StatusKpi('Stem M', '${res.stemBaseMoment.toStringAsFixed(0)} kNm', true),
      ]),
      const SizedBox(height: 12),
      _SectionCard('WALL TYPE, FUNCTION & PRESSURE THEORY', [
        CupertinoSlidingSegmentedControl<WallFunction>(
          groupValue: _wall.wallFunction,
          backgroundColor: AppColors.subtleFill,
          thumbColor: AppColors.cardBg,
          children: {
            for (final f in WallFunction.values)
              f: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Text(
                  f.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _wall.wallFunction == f ? AppColors.accent : AppColors.inkSecondary,
                  ),
                ),
              ),
          },
          onValueChanged: (v) {
            if (v == null) return;
            final hs = _wall.stemHeight;
            setState(() {
              _wall = switch (v) {
                WallFunction.retaining => _wall.copyWith(
                    wallFunction: v,
                    earthHeight: hs,
                    waterTableHeight: 0.0,
                    frontWaterHeight: 0.0,
                    liquidGamma: 9.81,
                  ),
                WallFunction.riverTraining => _wall.copyWith(
                    wallFunction: v,
                    earthHeight: hs,
                    waterTableHeight: (hs * 0.5).clamp(0.0, _wall.totalHeight),
                    frontWaterHeight: (hs * 0.7).clamp(0.0, _wall.totalHeight),
                    liquidGamma: 9.81,
                  ),
                WallFunction.liquidRetaining => _wall.copyWith(
                    wallFunction: v,
                    earthHeight: 0.0,
                    waterTableHeight: (hs * 0.9 + _wall.raftStemThick).clamp(0.0, _wall.totalHeight),
                    frontWaterHeight: 0.0,
                    liquidGamma: 9.81,
                  ),
              };
            });
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: CupertinoSlidingSegmentedControl<WallType>(
                groupValue: _wall.wallType,
                children: {
                  for (final t in WallType.values)
                    t: Text(t.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                },
                onValueChanged: (v) {
                  if (v != null) setState(() => _wall = _wall.copyWith(wallType: v));
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CupertinoSlidingSegmentedControl<EarthPressureTheory>(
                groupValue: _wall.theory,
                children: {
                  for (final t in EarthPressureTheory.values)
                    t: Text(t.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                },
                onValueChanged: (v) {
                  if (v != null) setState(() => _wall = _wall.copyWith(theory: v));
                },
              ),
            ),
          ],
        ),
        if (_wall.wallType == WallType.counterfort) ...[
          const SizedBox(height: 8),
          _Row([
            _Num('Spacing s_c (m)', _wall.counterfortSpacing, (v) => setState(() => _wall = _wall.copyWith(counterfortSpacing: v))),
            _Num('Rib Thick t_c (m)', _wall.counterfortThick, (v) => setState(() => _wall = _wall.copyWith(counterfortThick: v))),
          ]),
        ],
      ]),
      const SizedBox(height: 10),
      _SectionCard('STEM & BASE RAFT (CONSTANT → LINEAR TAPER)', [
        _Row([
          _Num('Stem H (m)', _wall.stemHeight, (v) => setState(() => _wall = _wall.copyWith(stemHeight: v))),
          _Num('Top Thick (m)', _wall.stemTopThick, (v) => setState(() => _wall = _wall.copyWith(stemTopThick: v))),
          _Num('Base Thick (m)', _wall.stemBaseThick, (v) => setState(() => _wall = _wall.copyWith(stemBaseThick: v))),
        ]),
        _Row([
          _Num('Stem Top Const (m)', _wall.stemConstHeight, (v) => setState(() => _wall = _wall.copyWith(stemConstHeight: v))),
          _Num('Stem Bot Const (m)', _wall.stemConstBottomHeight, (v) => setState(() => _wall = _wall.copyWith(stemConstBottomHeight: v))),
          _Num('Raft @ Stem (m)', _wall.raftStemThick, (v) => setState(() => _wall = _wall.copyWith(raftStemThick: v))),
        ]),
        _Row([
          _Num('Toe Proj (m)', _wall.toeProjection, (v) => setState(() => _wall = _wall.copyWith(toeProjection: v))),
          _Num('Toe Const L (m)', _wall.toeConstLen, (v) => setState(() => _wall = _wall.copyWith(toeConstLen: v))),
          _Num('Toe Tip t (m)', _wall.toeTipThick, (v) => setState(() => _wall = _wall.copyWith(toeTipThick: v))),
        ]),
        _Row([
          _Num('Heel Proj (m)', _wall.heelProjection, (v) => setState(() => _wall = _wall.copyWith(heelProjection: v))),
          _Num('Heel Const L (m)', _wall.heelConstLen, (v) => setState(() => _wall = _wall.copyWith(heelConstLen: v))),
          _Num('Heel Tip t (m)', _wall.heelTipThick, (v) => setState(() => _wall = _wall.copyWith(heelTipThick: v))),
        ]),
      ]),
      const SizedBox(height: 10),
      _SectionCard('EARTH HEIGHT, WATER / LIQUID & SEISMIC (kh)', [
        _Row([
          _Num('Earth H (m)', _wall.effectiveEarthHeight, (v) => setState(() => _wall = _wall.copyWith(earthHeight: v.clamp(0.0, _wall.stemHeight)))),
          _Num('Rear Liq/Wt (m)', _wall.waterTableHeight, (v) => setState(() => _wall = _wall.copyWith(waterTableHeight: v))),
          _Num('Front River (m)', _wall.frontWaterHeight, (v) => setState(() => _wall = _wall.copyWith(frontWaterHeight: v))),
        ]),
        _Row([
          _Num('γ soil (kN/m³)', _wall.soilGamma, (v) => setState(() => _wall = _wall.copyWith(soilGamma: v))),
          _Num('γ liq (kN/m³)', _wall.liquidGamma, (v) => setState(() => _wall = _wall.copyWith(liquidGamma: v))),
          _Num('φ (°)', _wall.phiDeg, (v) => setState(() => _wall = _wall.copyWith(phiDeg: v))),
        ]),
        _Row([
          _Num('Surcharge q (kPa)', _wall.surchargeQ, (v) => setState(() => _wall = _wall.copyWith(surchargeQ: v))),
          _Num('μ base', _wall.baseFrictionMu, (v) => setState(() => _wall = _wall.copyWith(baseFrictionMu: v))),
          _Num('Allow q (kPa)', _wall.allowableBearing, (v) => setState(() => _wall = _wall.copyWith(allowableBearing: v))),
        ]),
        _Toggle('Include Uplift Pressure', _wall.includeUplift, (v) => setState(() => _wall = _wall.copyWith(includeUplift: v))),
        _Toggle('Include Seismic (Mononobe–Okabe)', _wall.includeSeismic, (v) => setState(() => _wall = _wall.copyWith(includeSeismic: v))),
        if (_wall.includeSeismic) ...[
          _Row([
            _Num('Base Shear Coeff kh', _wall.kh, (v) => setState(() => _wall = _wall.copyWith(kh: v))),
            _Num('Vertical Coeff kv', _wall.kv, (v) => setState(() => _wall = _wall.copyWith(kv: v))),
          ]),
          _Toggle('Dynamic Hydrodynamic (Westergaard P_wd)', _wall.includeDynamicHydro, (v) => setState(() => _wall = _wall.copyWith(includeDynamicHydro: v))),
        ],
        _Toggle('Include Passive (Toe)', _wall.includePassive, (v) => setState(() => _wall = _wall.copyWith(includePassive: v))),
        if (_wall.includePassive)
          _Row([
            _Num('Passive Depth (m)', _wall.passiveDepth, (v) => setState(() => _wall = _wall.copyWith(passiveDepth: v))),
          ]),
      ]),
      const SizedBox(height: 10),
      _SectionCard('RC REBAR DESIGN (IS 456:2000 LIMIT STATE)', [
        _Toggle('Include Rebar Design & Sketch', _wall.includeRebar, (v) => setState(() => _wall = _wall.copyWith(includeRebar: v))),
        if (_wall.includeRebar && res.rebar != null) ...[
          _Row([
            _Num('fck (MPa)', _wall.concreteFck, (v) => setState(() => _wall = _wall.copyWith(concreteFck: v))),
            _Num('fy (MPa)', _wall.steelFy, (v) => setState(() => _wall = _wall.copyWith(steelFy: v))),
            _Num('Cover (mm)', _wall.clearCoverMm, (v) => setState(() => _wall = _wall.copyWith(clearCoverMm: v))),
          ]),
          _Row([
            _Num('Load Factor', _wall.loadFactor, (v) => setState(() => _wall = _wall.copyWith(loadFactor: v))),
            _Num('Main φ (mm)', _wall.mainBarDiaMm, (v) => setState(() => _wall = _wall.copyWith(mainBarDiaMm: v))),
            _Num('Dist φ (mm)', _wall.distBarDiaMm, (v) => setState(() => _wall = _wall.copyWith(distBarDiaMm: v))),
          ]),
          const SizedBox(height: 4),
          _CheckRow([
            _StatusKpi('Stem Main', res.rebar!.stemMain.spec, res.rebar!.stemMain.sectionOk),
            _StatusKpi('Stem Dist', res.rebar!.stemDist.spec, res.rebar!.stemDist.sectionOk),
          ]),
          const SizedBox(height: 6),
          _CheckRow([
            _StatusKpi('Toe Bot', res.rebar!.toeSlab.spec, res.rebar!.toeSlab.sectionOk),
            _StatusKpi('Heel Top', res.rebar!.heelSlab.spec, res.rebar!.heelSlab.sectionOk),
          ]),
          const SizedBox(height: 6),
          _CheckRow([
            if (res.rebar!.counterfortRib != null)
              _StatusKpi('Rib Steel', res.rebar!.counterfortRib!.spec, res.rebar!.counterfortRib!.sectionOk),
            _StatusKpi(
              'Shear τv / τc',
              '${res.rebar!.tauVMpa.toStringAsFixed(2)} / ${res.rebar!.tauCMpa.toStringAsFixed(2)}',
              res.rebar!.shearOk,
            ),
          ]),
        ],
      ]),
    ];
  }

  // -------------------------------------------------------------------------
  // 2. Concrete Gravity Dam Monolith
  // -------------------------------------------------------------------------
  List<Widget> _buildGravity(GravityDamResult res) {
    return [
      _Card(
        title: 'Concrete Gravity Dam Monolith',
        trailing: 'B = ${res.baseWidth.toStringAsFixed(1)} m',
        child: SizedBox(
          height: 195,
          child: CustomPaint(painter: _GravityDamPainter(input: _grav, result: res)),
        ),
      ),
      const SizedBox(height: 10),
      _CheckRow([
        _StatusKpi('FOS OT', res.fosOverturning.toStringAsFixed(2), res.fosOverturning >= 1.5),
        _StatusKpi('FOS Slide', res.fosSliding.toStringAsFixed(2), res.fosSliding >= 1.0),
        _StatusKpi('SFF (w/c)', res.shearFrictionFactor.toStringAsFixed(2), res.shearFrictionFactor >= 2.0),
      ]),
      const SizedBox(height: 8),
      _CheckRow([
        _StatusKpi('σ_toe', '${res.sigmaToe.toStringAsFixed(0)} kPa', res.sigmaToe <= _grav.allowableBearing),
        _StatusKpi('σ_heel', '${res.sigmaHeel.toStringAsFixed(0)} kPa', res.noTensionOk),
        _StatusKpi('DynHydro P_hd', '${res.westergaardForce.toStringAsFixed(0)} kN', true),
      ]),
      const SizedBox(height: 12),
      _SectionCard('MONOLITH GEOMETRY (CONSTANT TOP → BATTER)', [
        _Row([
          _Num('Height H (m)', _grav.height, (v) => setState(() => _grav = _grav.copyWith(height: v))),
          _Num('Crest bc (m)', _grav.crestWidth, (v) => setState(() => _grav = _grav.copyWith(crestWidth: v))),
          _Num('Water hw (m)', _grav.waterDepth, (v) => setState(() => _grav = _grav.copyWith(waterDepth: v))),
        ]),
        _Row([
          _Num('U/S Const h (m)', _grav.upstreamConstHeight, (v) => setState(() => _grav = _grav.copyWith(upstreamConstHeight: v))),
          _Num('U/S Batter', _grav.upstreamBatter, (v) => setState(() => _grav = _grav.copyWith(upstreamBatter: v))),
        ]),
        _Row([
          _Num('D/S Const h (m)', _grav.downstreamConstHeight, (v) => setState(() => _grav = _grav.copyWith(downstreamConstHeight: v))),
          _Num('D/S Batter', _grav.downstreamBatter, (v) => setState(() => _grav = _grav.copyWith(downstreamBatter: v))),
        ]),
      ]),
      const SizedBox(height: 10),
      _SectionCard('LOAD CASES (UPLIFT, SILT, WAVE, SEISMIC kh)', [
        _Row([
          _Num('Tailwater (m)', _grav.tailwaterDepth, (v) => setState(() => _grav = _grav.copyWith(tailwaterDepth: v))),
          _Num('Silt Depth (m)', _grav.siltDepth, (v) => setState(() => _grav = _grav.copyWith(siltDepth: v))),
          _Num('μ base', _grav.baseFrictionMu, (v) => setState(() => _grav = _grav.copyWith(baseFrictionMu: v))),
        ]),
        _Toggle('Uplift Pressure', _grav.includeUplift, (v) => setState(() => _grav = _grav.copyWith(includeUplift: v))),
        if (_grav.includeUplift)
          _Toggle('Drainage Gallery (IS 6512)', _grav.hasDrainageGallery, (v) => setState(() => _grav = _grav.copyWith(hasDrainageGallery: v))),
        _Toggle('Wave Pressure', _grav.includeWave, (v) => setState(() => _grav = _grav.copyWith(includeWave: v))),
        _Toggle('Seismic Body Inertia', _grav.includeSeismic, (v) => setState(() => _grav = _grav.copyWith(includeSeismic: v))),
        if (_grav.includeSeismic) ...[
          _Row([
            _Num('Base Shear Coeff kh', _grav.kh, (v) => setState(() => _grav = _grav.copyWith(kh: v))),
            _Num('Vertical Coeff kv', _grav.kv, (v) => setState(() => _grav = _grav.copyWith(kv: v))),
          ]),
          _Toggle('Dynamic Hydro (Westergaard/Zanger)', _grav.includeDynamicHydro, (v) => setState(() => _grav = _grav.copyWith(includeDynamicHydro: v))),
        ],
      ]),
    ];
  }

  // -------------------------------------------------------------------------
  // 3. Earth / Embankment Dam
  // -------------------------------------------------------------------------
  List<Widget> _buildEarth(EarthDamResult res) {
    return [
      _Card(
        title: 'Earth Dam & Casagrande Phreatic Line',
        trailing: 'B = ${res.baseWidth.toStringAsFixed(1)} m',
        child: SizedBox(
          height: 175,
          child: CustomPaint(painter: _EarthDamPainter(input: _earth, result: res)),
        ),
      ),
      const SizedBox(height: 10),
      _CheckRow([
        _StatusKpi('FOS D/S', res.fosDownstreamSeepage.toStringAsFixed(2), res.fosDownstreamSeepage >= 1.2),
        _StatusKpi('FOS U/S', res.fosUpstreamRapidDrawdown.toStringAsFixed(2), res.fosUpstreamRapidDrawdown >= 1.15),
        _StatusKpi('P_hd', '${res.dynamicHydroForce.toStringAsFixed(0)} kN/m', true),
      ]),
      const SizedBox(height: 12),
      _SectionCard('EMBANKMENT GEOMETRY & SOIL', [
        _Row([
          _Num('Height H (m)', _earth.height, (v) => setState(() => _earth = _earth.copyWith(height: v))),
          _Num('Crest (m)', _earth.crestWidth, (v) => setState(() => _earth = _earth.copyWith(crestWidth: v))),
          _Num('Water hw (m)', _earth.waterDepth, (v) => setState(() => _earth = _earth.copyWith(waterDepth: v))),
        ]),
        _Row([
          _Num('U/S Slope H:1', _earth.upstreamSlope, (v) => setState(() => _earth = _earth.copyWith(upstreamSlope: v))),
          _Num('D/S Slope H:1', _earth.downstreamSlope, (v) => setState(() => _earth = _earth.copyWith(downstreamSlope: v))),
        ]),
        _Row([
          _Num('φ\' (°)', _earth.phiDeg, (v) => setState(() => _earth = _earth.copyWith(phiDeg: v))),
          _Num('c\' (kPa)', _earth.cohesionC, (v) => setState(() => _earth = _earth.copyWith(cohesionC: v))),
          _Num('γ_sat (kN/m³)', _earth.gammaSat, (v) => setState(() => _earth = _earth.copyWith(gammaSat: v))),
        ]),
        _Toggle('Seismic Pseudo-Static', _earth.includeSeismic, (v) => setState(() => _earth = _earth.copyWith(includeSeismic: v))),
        if (_earth.includeSeismic) ...[
          _Row([
            _Num('Base Shear Coeff kh', _earth.kh, (v) => setState(() => _earth = _earth.copyWith(kh: v))),
          ]),
          _Toggle('Dynamic Hydro (Zanger P_hd)', _earth.includeDynamicHydro, (v) => setState(() => _earth = _earth.copyWith(includeDynamicHydro: v))),
        ],
      ]),
    ];
  }

  // -------------------------------------------------------------------------
  // 4. Concrete Arch Dam
  // -------------------------------------------------------------------------
  List<Widget> _buildArch(ArchDamResult res) {
    final isDouble = _arch.profileType == ArchDamProfileType.doubleCurvature;
    return [
      _Card(
        title: 'Concrete Arch Dam Plan (Non-Uniform Ring)',
        trailing: 'Ru = ${res.extradosRadius.toStringAsFixed(1)} m',
        child: SizedBox(
          height: 155,
          child: CustomPaint(painter: _ArchDamPainter(input: _arch, result: res)),
        ),
      ),
      const SizedBox(height: 10),
      _Card(
        title: isDouble
            ? 'Vertical Profile (Double-Curvature Dome)'
            : 'Vertical Profile (Crown Cantilever)',
        trailing: res.verticalRadius.isFinite
            ? 'Rv = ${res.verticalRadius.toStringAsFixed(1)} m'
            : 'Rv = ∞ (Vertical)',
        child: SizedBox(
          height: 195,
          child: CustomPaint(painter: _ArchVerticalPainter(input: _arch, result: res)),
        ),
      ),
      const SizedBox(height: 10),
      _CheckRow([
        _StatusKpi('Crown σ_max', '${res.thickHoopStressMpa.toStringAsFixed(2)} MPa', res.stressOk),
        _StatusKpi('Vert σ_v', '${res.verticalArchStressMpa.toStringAsFixed(2)} MPa', res.verticalArchStressMpa <= res.allowableStressMpa),
        _StatusKpi('Abut σ', '${res.abutmentStressMpa.toStringAsFixed(2)} MPa', res.abutmentStressMpa <= res.allowableStressMpa),
      ]),
      const SizedBox(height: 8),
      _CheckRow([
        _StatusKpi('Thin σ_h', '${res.thinHoopStressMpa.toStringAsFixed(2)} MPa', res.thinHoopStressMpa <= res.allowableStressMpa),
        _StatusKpi('Base Abut t', '${res.baseAbutmentThick.toStringAsFixed(2)} m', true),
        _StatusKpi('p_hd', '${res.seismicDynamicPressure.toStringAsFixed(1)} kPa', true),
      ]),
      const SizedBox(height: 12),
      _SectionCard('ARCH CURVATURE, NON-UNIFORM THICKNESS & SEISMIC', [
        CupertinoSlidingSegmentedControl<ArchDamProfileType>(
          groupValue: _arch.profileType,
          backgroundColor: AppColors.subtleFill,
          thumbColor: AppColors.cardBg,
          children: {
            for (final t in ArchDamProfileType.values)
              t: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Text(
                  t.shortLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _arch.profileType == t ? AppColors.accent : AppColors.inkSecondary,
                  ),
                ),
              ),
          },
          onValueChanged: (v) {
            if (v != null) setState(() => _arch = _arch.copyWith(profileType: v));
          },
        ),
        const SizedBox(height: 10),
        if (isDouble)
          _Row([
            _Num('Arch Bulge f (m)', _arch.verticalBulge, (v) => setState(() => _arch = _arch.copyWith(verticalBulge: v))),
            _Num('Crest Lean e (m)', _arch.crestOverhang, (v) => setState(() => _arch = _arch.copyWith(crestOverhang: v))),
            _Num('Abut Factor (×)', _arch.abutmentThickFactor, (v) => setState(() => _arch = _arch.copyWith(abutmentThickFactor: v.clamp(1.0, 2.5)))),
          ])
        else
          _Row([
            _Num('Abut Factor (×)', _arch.abutmentThickFactor, (v) => setState(() => _arch = _arch.copyWith(abutmentThickFactor: v.clamp(1.0, 2.5)))),
          ]),
        _Row([
          _Num('Height H (m)', _arch.height, (v) => setState(() => _arch = _arch.copyWith(height: v))),
          _Num('Chord Lc (m)', _arch.crestChord, (v) => setState(() => _arch = _arch.copyWith(crestChord: v))),
          _Num('Angle 2θc (°)', _arch.centralAngleDeg, (v) => setState(() => _arch = _arch.copyWith(centralAngleDeg: v))),
        ]),
        _Row([
          _Num('Crest t (m)', _arch.crestThick, (v) => setState(() => _arch = _arch.copyWith(crestThick: v))),
          _Num('Base t (m)', _arch.baseThick, (v) => setState(() => _arch = _arch.copyWith(baseThick: v))),
        ]),
        _Row([
          _Num('Const Top (m)', _arch.constTopHeight, (v) => setState(() => _arch = _arch.copyWith(constTopHeight: v))),
          _Num('Const Bot (m)', _arch.constBottomHeight, (v) => setState(() => _arch = _arch.copyWith(constBottomHeight: v))),
        ]),
        _Row([
          _Num('Water hw (m)', _arch.waterDepth, (v) => setState(() => _arch = _arch.copyWith(waterDepth: v))),
          _Num('f\'c (MPa)', _arch.concreteStrengthFc, (v) => setState(() => _arch = _arch.copyWith(concreteStrengthFc: v))),
          _Num('Arch Share', _arch.archShareFactor, (v) => setState(() => _arch = _arch.copyWith(archShareFactor: v))),
        ]),
        _Toggle('Seismic Loads', _arch.includeSeismic, (v) => setState(() => _arch = _arch.copyWith(includeSeismic: v))),
        if (_arch.includeSeismic) ...[
          _Row([
            _Num('Base Shear Coeff kh', _arch.kh, (v) => setState(() => _arch = _arch.copyWith(kh: v))),
          ]),
          _Toggle('Dynamic Hydro (Westergaard)', _arch.includeDynamicHydro, (v) => setState(() => _arch = _arch.copyWith(includeDynamicHydro: v))),
        ],
      ]),
    ];
  }
}

// ---------------------------------------------------------------------------
// CustomPainters
// ---------------------------------------------------------------------------

class _WallPainter extends CustomPainter {
  _WallPainter({required this.input, required this.result});
  final RetainingWallInput input;
  final RetainingWallResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final b = result.baseWidth;
    final hTot = result.totalHeight;
    final padL = 24.0;
    final padR = 54.0;
    final padT = 16.0;
    final padB = 44.0;
    final sx = (size.width - padL - padR) / math.max(b, 1.0);
    final sy = (size.height - padT - padB) / math.max(hTot, 1.0);
    final s = math.min(sx, sy);

    final baseY = size.height - padB;
    final x0 = padL + (size.width - padL - padR - b * s) * 0.4;

    Offset p(double x, double y) => Offset(x0 + x * s, baseY - y * s);

    final bToe = input.toeProjection;
    final tBot = input.stemBaseThick;
    final tTop = input.stemTopThick;
    final tB0 = input.raftStemThick;
    final hTopConst = input.stemConstHeight.clamp(0.0, input.stemHeight);
    final hBotConst = input.stemConstBottomHeight.clamp(0.0, math.max(input.stemHeight - hTopConst, 0.0));
    final lToeConst = input.toeConstLen.clamp(0.0, bToe);
    final lHeelConst = input.heelConstLen.clamp(0.0, input.heelProjection);
    final tToeTip = input.toeTipThick.clamp(0.1, tB0);
    final tHeelTip = input.heelTipThick.clamp(0.1, tB0);
    final xRear = bToe + tBot;

    // Backfill soil behind stem (only up to effectiveEarthHeight; 0 = liquid retaining wall)
    final hEarth = input.effectiveEarthHeight;
    if (hEarth > 0.05) {
      final soilTop = math.min(tB0 + hEarth, hTot);
      final soilPath = Path()
        ..moveTo(p(xRear, tB0).dx, p(xRear, tB0).dy)
        ..lineTo(p(xRear, soilTop).dx, p(xRear, soilTop).dy)
        ..lineTo(p(b + 0.8, soilTop).dx, p(b + 0.8, soilTop).dy)
        ..lineTo(p(b + 0.8, tHeelTip).dx, p(b + 0.8, tHeelTip).dy)
        ..lineTo(p(b, tHeelTip).dx, p(b, tHeelTip).dy)
        ..lineTo(p(xRear + lHeelConst, tB0).dx, p(xRear + lHeelConst, tB0).dy)
        ..close();
      canvas.drawPath(soilPath, Paint()..color = const Color(0xFFD97706).withValues(alpha: 0.16));
    }

    // Rear water / liquid fill if present
    if (input.waterTableHeight > 0.05) {
      final hwShow = input.waterTableHeight.clamp(0.0, hTot);
      final wtY = p(0, hwShow).dy;
      canvas.drawRect(
        Rect.fromLTRB(p(xRear, 0).dx, wtY, p(b + 0.8, 0).dx, baseY),
        Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.24),
      );
      canvas.drawLine(
        Offset(p(xRear, 0).dx, wtY),
        Offset(p(b + 0.8, 0).dx, wtY),
        Paint()..color = const Color(0xFF0284C7)..strokeWidth = 1.6,
      );
    }

    // Front / river floodwater on toe side (for river training walls)
    if (input.frontWaterHeight > 0.05) {
      final hfwShow = input.frontWaterHeight.clamp(0.0, hTot);
      final fwY = p(0, hfwShow).dy;
      final frontWallX = p(bToe + (input.stemBaseThick - input.stemTopThick) * 0.5, 0).dx;
      canvas.drawRect(
        Rect.fromLTRB(p(-0.8, 0).dx, fwY, frontWallX, baseY),
        Paint()..color = const Color(0xFF06B6D4).withValues(alpha: 0.24),
      );
      canvas.drawLine(
        Offset(p(-0.8, 0).dx, fwY),
        Offset(p(bToe, 0).dx, fwY),
        Paint()..color = const Color(0xFF0891B2)..strokeWidth = 1.6,
      );
    }

    // Counterfort triangular rib silhouette
    if (input.wallType == WallType.counterfort) {
      final cf = Path()
        ..moveTo(p(xRear, tB0).dx, p(xRear, tB0).dy)
        ..lineTo(p(xRear, hTot - 0.1).dx, p(xRear, hTot - 0.1).dy)
        ..lineTo(p(b, tHeelTip).dx, p(b, tHeelTip).dy)
        ..close();
      canvas.drawPath(cf, Paint()..color = AppColors.accent.withValues(alpha: 0.22));
      canvas.drawPath(cf, Paint()..color = AppColors.accent..style = PaintingStyle.stroke..strokeWidth = 1.4);
    }

    // Exact piecewise wall + raft polygon (top constant -> taper -> bottom constant)
    final wall = Path()
      ..moveTo(p(0, 0).dx, p(0, 0).dy)
      ..lineTo(p(b, 0).dx, p(b, 0).dy)
      ..lineTo(p(b, tHeelTip).dx, p(b, tHeelTip).dy)
      ..lineTo(p(xRear + lHeelConst, tB0).dx, p(xRear + lHeelConst, tB0).dy)
      ..lineTo(p(xRear, tB0).dx, p(xRear, tB0).dy)
      ..lineTo(p(xRear, hTot).dx, p(xRear, hTot).dy)
      ..lineTo(p(xRear - tTop, hTot).dx, p(xRear - tTop, hTot).dy)
      ..lineTo(p(xRear - tTop, hTot - hTopConst).dx, p(xRear - tTop, hTot - hTopConst).dy)
      ..lineTo(p(bToe, tB0 + hBotConst).dx, p(bToe, tB0 + hBotConst).dy)
      ..lineTo(p(bToe, tB0).dx, p(bToe, tB0).dy)
      ..lineTo(p(bToe - lToeConst, tB0).dx, p(bToe - lToeConst, tB0).dy)
      ..lineTo(p(0, tToeTip).dx, p(0, tToeTip).dy)
      ..close();
    canvas.drawPath(wall, Paint()..color = AppColors.inkMuted.withValues(alpha: 0.42));
    canvas.drawPath(wall, Paint()..color = AppColors.memberInk..style = PaintingStyle.stroke..strokeWidth = 1.8);

    // RC Rebar layout sketch (stem rear main + distribution dots, toe bottom, heel top)
    if (input.includeRebar) {
      final coverM = (input.clearCoverMm / 1000.0).clamp(0.04, 0.14);
      final steelPaint = Paint()
        ..color = const Color(0xFFDC2626)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round;
      final dotPaint = Paint()..color = const Color(0xFFDC2626);

      // Stem main bar (vertical rear tension face with L-anchorage into base raft)
      final xStemBar = xRear - coverM;
      final yBotBar = coverM + 0.03;
      final yTopBar = hTot - coverM;
      final stemRebar = Path()
        ..moveTo(p(xStemBar, yTopBar).dx, p(xStemBar, yTopBar).dy)
        ..lineTo(p(xStemBar, yBotBar).dx, p(xStemBar, yBotBar).dy)
        ..lineTo(p(math.min(xStemBar + 0.45, b - coverM), yBotBar).dx, p(xStemBar, yBotBar).dy);
      canvas.drawPath(stemRebar, steelPaint);

      // Stem distribution bar dots along rear face
      const nDots = 6;
      for (var i = 0; i < nDots; i++) {
        final yDot = tB0 + 0.25 + (i / (nDots - 1)) * math.max(input.stemHeight - 0.55, 0.2);
        canvas.drawCircle(p(xStemBar - 0.045, yDot), 1.4, dotPaint);
      }

      // Toe slab bottom tension steel
      final toeBar = Path()
        ..moveTo(p(coverM, coverM).dx, p(coverM, coverM).dy)
        ..lineTo(p(math.min(xRear + 0.35, b - coverM), coverM).dx, p(coverM, coverM).dy);
      canvas.drawPath(toeBar, steelPaint);

      // Heel slab top tension steel (follows constant + tapered top face)
      final heelBar = Path()
        ..moveTo(p(math.max(bToe - 0.30, coverM), tB0 - coverM).dx, p(bToe, tB0 - coverM).dy)
        ..lineTo(p(xRear + lHeelConst, tB0 - coverM).dx, p(xRear + lHeelConst, tB0 - coverM).dy)
        ..lineTo(p(b - coverM, math.max(tHeelTip - coverM, coverM + 0.04)).dx, p(b - coverM, math.max(tHeelTip - coverM, coverM + 0.04)).dy);
      canvas.drawPath(heelBar, steelPaint);
    }

    // Active earth pressure triangle on right side
    final triW = 30.0;
    final xp = p(b + 0.9, 0).dx;
    final paTri = Path()
      ..moveTo(xp, p(0, hTot).dy)
      ..lineTo(xp, baseY)
      ..lineTo(xp + triW, baseY)
      ..close();
    canvas.drawPath(paTri, Paint()..color = AppColors.load.withValues(alpha: 0.25));
    canvas.drawPath(paTri, Paint()..color = AppColors.load..style = PaintingStyle.stroke..strokeWidth = 1.4);

    // Bearing pressure diagram below raft
    final qMax = math.max(result.qToe, result.qHeel);
    if (qMax > 1e-3) {
      final qToeH = (result.qToe / qMax) * 28.0;
      final qHeelH = (result.qHeel / qMax) * 28.0;
      final br = Path()
        ..moveTo(p(0, 0).dx, baseY)
        ..lineTo(p(0, 0).dx, baseY + qToeH)
        ..lineTo(p(b, 0).dx, baseY + qHeelH)
        ..lineTo(p(b, 0).dx, baseY)
        ..close();
      final brCol = result.bearingOk ? AppColors.success : AppColors.danger;
      canvas.drawPath(br, Paint()..color = brCol.withValues(alpha: 0.22));
      canvas.drawPath(br, Paint()..color = brCol..style = PaintingStyle.stroke..strokeWidth = 1.5);
      _txt(canvas, result.qToe.toStringAsFixed(0), Offset(p(0, 0).dx - 4, baseY + qToeH + 2), brCol);
      _txt(canvas, '${result.qHeel.toStringAsFixed(0)} kPa', Offset(p(b, 0).dx - 28, baseY + qHeelH + 2), brCol);
    }

    _txt(canvas, 'Pa', Offset(xp + 12, baseY - 16), AppColors.load);
  }

  void _txt(Canvas c, String t, Offset pos, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: 9.2, fontWeight: FontWeight.w700, color: col)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, pos);
  }

  @override
  bool shouldRepaint(covariant _WallPainter old) => true;
}

class _GravityDamPainter extends CustomPainter {
  _GravityDamPainter({required this.input, required this.result});
  final GravityDamInput input;
  final GravityDamResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final b = result.baseWidth;
    final h = input.height;
    final s = math.min((size.width - 70) / math.max(b, 1), (size.height - 54) / math.max(h, 1));
    final baseY = size.height - 34.0;
    final x0 = (size.width - b * s) * 0.5;
    Offset p(double x, double y) => Offset(x0 + x * s, baseY - y * s);

    final uP = input.upstreamProj;
    final uV = math.max(h - input.upstreamConstHeight, 0.0);
    final dV = math.max(h - input.downstreamConstHeight, 0.0);

    // Upstream reservoir water
    canvas.drawRect(
      Rect.fromLTRB(10, p(0, input.waterDepth).dy, p(uP, 0).dx + 6, baseY),
      Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.25),
    );
    // Parabolic Westergaard / Zanger dynamic hydrodynamic pressure curve
    if (result.westergaardForce > 0.1 && input.waterDepth > 0.2) {
      final wTopY = p(0, input.waterDepth).dy;
      final heelX = p(0, 0).dx;
      final hydroEnv = Path()..moveTo(heelX, wTopY);
      const segs = 16;
      for (var i = 0; i <= segs; i++) {
        final t = i / segs; // 0 at surface, 1 at base
        final yy = wTopY + t * (baseY - wTopY);
        final offX = 28.0 * math.sqrt(t); // Westergaard parabola p(y) ~ sqrt(y/hw)
        hydroEnv.lineTo(heelX - offX, yy);
      }
      hydroEnv
        ..lineTo(heelX, baseY)
        ..close();
      canvas.drawPath(
        hydroEnv,
        Paint()..color = const Color(0xFF06B6D4).withValues(alpha: 0.26),
      );
      canvas.drawPath(
        hydroEnv,
        Paint()
          ..color = const Color(0xFF0891B2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    // Tailwater
    if (input.tailwaterDepth > 0.1) {
      canvas.drawRect(
        Rect.fromLTRB(p(b, 0).dx - 4, p(0, input.tailwaterDepth).dy, size.width - 10, baseY),
        Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.20),
      );
    }

    // Concrete monolith polygon
    final dam = Path()
      ..moveTo(p(0, 0).dx, p(0, 0).dy)
      ..lineTo(p(b, 0).dx, p(b, 0).dy)
      ..lineTo(p(uP + input.crestWidth, dV).dx, p(uP + input.crestWidth, dV).dy)
      ..lineTo(p(uP + input.crestWidth, h).dx, p(uP + input.crestWidth, h).dy)
      ..lineTo(p(uP, h).dx, p(uP, h).dy)
      ..lineTo(p(uP, uV).dx, p(uP, uV).dy)
      ..close();
    canvas.drawPath(dam, Paint()..color = AppColors.inkMuted.withValues(alpha: 0.42));
    canvas.drawPath(dam, Paint()..color = AppColors.memberInk..style = PaintingStyle.stroke..strokeWidth = 2);

    // Uplift trapezoid under base
    if (input.includeUplift && input.waterDepth > 0.1) {
      final up = Path()
        ..moveTo(p(0, 0).dx, baseY)
        ..lineTo(p(0, 0).dx, baseY + 22);
      if (input.hasDrainageGallery) {
        final gx = p(input.galleryOffsetFromHeel.clamp(0.5, b - 1.0), 0).dx;
        up.lineTo(gx, baseY + 9);
      }
      up
        ..lineTo(p(b, 0).dx, baseY + 3)
        ..lineTo(p(b, 0).dx, baseY)
        ..close();
      canvas.drawPath(up, Paint()..color = const Color(0xFF0284C7).withValues(alpha: 0.22));
      canvas.drawPath(up, Paint()..color = const Color(0xFF0284C7)..style = PaintingStyle.stroke..strokeWidth = 1.3);
    }
  }

  @override
  bool shouldRepaint(covariant _GravityDamPainter old) => true;
}

class _EarthDamPainter extends CustomPainter {
  _EarthDamPainter({required this.input, required this.result});
  final EarthDamInput input;
  final EarthDamResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final b = result.baseWidth;
    final h = input.height;
    final s = math.min((size.width - 36) / math.max(b, 1), (size.height - 36) / math.max(h, 1));
    final baseY = size.height - 20.0;
    final x0 = (size.width - b * s) * 0.5;
    Offset p(double x, double y) => Offset(x0 + x * s, baseY - y * s);

    final muH = input.upstreamSlope * h;
    // Water reservoir
    canvas.drawRect(
      Rect.fromLTRB(8, p(0, input.waterDepth).dy, p(muH, 0).dx, baseY),
      Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.25),
    );
    // Earth embankment trapezoid
    final emb = Path()
      ..moveTo(p(0, 0).dx, baseY)
      ..lineTo(p(b, 0).dx, baseY)
      ..lineTo(p(muH + input.crestWidth, h).dx, p(muH + input.crestWidth, h).dy)
      ..lineTo(p(muH, h).dx, p(muH, h).dy)
      ..close();
    canvas.drawPath(emb, Paint()..color = const Color(0xFFB45309).withValues(alpha: 0.30));
    canvas.drawPath(emb, Paint()..color = const Color(0xFF92400E)..style = PaintingStyle.stroke..strokeWidth = 1.8);

    // Casagrande phreatic line curve
    final entryX = muH * (input.waterDepth / h);
    final ph = Path()
      ..moveTo(p(entryX, input.waterDepth).dx, p(entryX, input.waterDepth).dy)
      ..quadraticBezierTo(
        p(b * 0.55, input.waterDepth * 0.65).dx,
        p(b * 0.55, input.waterDepth * 0.65).dy,
        p(b - result.phreaticFocusS * 1.4, 0.2).dx,
        baseY - 2,
      );
    canvas.drawPath(ph, Paint()..color = const Color(0xFF0284C7)..style = PaintingStyle.stroke..strokeWidth = 2.0);
  }

  @override
  bool shouldRepaint(covariant _EarthDamPainter old) => true;
}

class _ArchDamPainter extends CustomPainter {
  _ArchDamPainter({required this.input, required this.result});
  final ArchDamInput input;
  final ArchDamResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.90);
    final ang = input.centralAngleDeg * math.pi / 180.0;
    final rScale = (size.height * 0.72) / math.max(result.extradosRadius, 1.0);
    final rOut = result.extradosRadius * rScale;
    final tCrownPx = (input.baseThick * rScale).clamp(9.0, rOut * 0.28);
    final abutFactor = input.abutmentThickFactor.clamp(1.0, 2.5);

    final start = -math.pi * 0.5 - ang * 0.5;
    const segs = 28;
    final arch = Path();
    for (var i = 0; i <= segs; i++) {
      final a = start + (i / segs) * ang;
      final pt = Offset(center.dx + rOut * math.cos(a), center.dy + rOut * math.sin(a));
      if (i == 0) {
        arch.moveTo(pt.dx, pt.dy);
      } else {
        arch.lineTo(pt.dx, pt.dy);
      }
    }
    // Non-uniform intrados: thicker at abutments (u = ±1) than crown (u = 0)
    for (var i = segs; i >= 0; i--) {
      final frac = i / segs;
      final u = 2.0 * frac - 1.0; // -1 at left abutment, 0 at crown, +1 at right abutment
      final tHere = tCrownPx * (1.0 + (abutFactor - 1.0) * u * u);
      final rIn = math.max(rOut - tHere, rOut * 0.45);
      final a = start + frac * ang;
      arch.lineTo(center.dx + rIn * math.cos(a), center.dy + rIn * math.sin(a));
    }
    arch.close();

    // Reservoir water arc upstream
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: rOut + 14),
      start,
      ang,
      false,
      Paint()
        ..color = const Color(0xFF0EA5E9).withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 20,
    );

    canvas.drawPath(arch, Paint()..color = AppColors.inkMuted.withValues(alpha: 0.45));
    canvas.drawPath(arch, Paint()..color = result.stressOk ? AppColors.memberInk : AppColors.danger..style = PaintingStyle.stroke..strokeWidth = 1.9);

    // Label crown vs abutment thickness
    final tp = TextPainter(
      text: TextSpan(
        text: '2θc=${input.centralAngleDeg.toStringAsFixed(0)}° · t_c=${input.baseThick.toStringAsFixed(1)}m → t_a=${result.baseAbutmentThick.toStringAsFixed(1)}m · T=${(result.abutmentThrustPerMeter / 1000).toStringAsFixed(1)} MN/m',
        style: TextStyle(fontSize: 9.2, fontWeight: FontWeight.w700, color: AppColors.accent),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.width - tp.width) * 0.5, size.height - 17));
  }

  @override
  bool shouldRepaint(covariant _ArchDamPainter old) => true;
}

class _ArchVerticalPainter extends CustomPainter {
  _ArchVerticalPainter({required this.input, required this.result});
  final ArchDamInput input;
  final ArchDamResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = result.verticalProfile;
    if (pts.length < 2) return;

    final h = math.max(input.height, 2.0);
    var minX = 0.0;
    var maxX = input.baseThick;
    for (final pt in pts) {
      if (pt.xUpstream < minX) minX = pt.xUpstream;
      if (pt.xDownstream > maxX) maxX = pt.xDownstream;
    }
    final spanX = math.max(maxX - minX, 8.0);
    const padL = 52.0;
    const padR = 46.0;
    const padT = 18.0;
    const padB = 26.0;

    final sy = (size.height - padT - padB) / h;
    final sx = (size.width - padL - padR) / math.max(spanX * 1.4, 12.0);
    final s = math.min(sy, sx * 1.45);
    final baseY = size.height - padB;
    final midX = (minX + maxX) * 0.5;
    final xOrigin = size.width * 0.52 - midX * s;

    Offset p(double x, double z) => Offset(xOrigin + x * s, baseY - z * s);

    // Reservoir water polygon up to curved upstream face
    final hw = input.waterDepth.clamp(0.1, h);
    final waterPath = Path()..moveTo(8, p(0, hw).dy);
    for (final pt in pts.reversed) {
      if (pt.z <= hw + 0.01) {
        waterPath.lineTo(p(pt.xUpstream, pt.z).dx, p(pt.xUpstream, pt.z).dy);
      }
    }
    waterPath
      ..lineTo(p(pts.first.xUpstream, 0).dx, baseY)
      ..lineTo(8, baseY)
      ..close();
    canvas.drawPath(waterPath, Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.25));
    final hwY = p(0, hw).dy;
    canvas.drawLine(
      Offset(8, hwY),
      Offset(p(pts.last.xUpstream, hw).dx, hwY),
      Paint()..color = const Color(0xFF0284C7)..strokeWidth = 1.8,
    );

    // Westergaard dynamic hydrodynamic parabola on curved upstream face
    if (result.seismicDynamicPressure > 0.1) {
      final hydro = Path();
      var started = false;
      for (final pt in pts.reversed) {
        if (pt.z <= hw + 0.01) {
          final depthFrac = ((hw - pt.z) / hw).clamp(0.0, 1.0);
          final offPx = 22.0 * math.sqrt(depthFrac);
          final px = p(pt.xUpstream, pt.z).dx - offPx;
          final py = p(pt.xUpstream, pt.z).dy;
          if (!started) {
            hydro.moveTo(p(pt.xUpstream, pt.z).dx, py);
            started = true;
          }
          hydro.lineTo(px, py);
        }
      }
      for (final pt in pts) {
        if (pt.z <= hw + 0.01) {
          hydro.lineTo(p(pt.xUpstream, pt.z).dx, p(pt.xUpstream, pt.z).dy);
        }
      }
      hydro.close();
      canvas.drawPath(hydro, Paint()..color = const Color(0xFF06B6D4).withValues(alpha: 0.24));
      canvas.drawPath(
        hydro,
        Paint()..color = const Color(0xFF0891B2)..style = PaintingStyle.stroke..strokeWidth = 1.3,
      );
    }

    // Arch dam vertical crown section polygon
    final body = Path()..moveTo(p(pts.first.xUpstream, pts.first.z).dx, p(pts.first.xUpstream, pts.first.z).dy);
    for (final pt in pts) {
      body.lineTo(p(pt.xUpstream, pt.z).dx, p(pt.xUpstream, pt.z).dy);
    }
    for (final pt in pts.reversed) {
      body.lineTo(p(pt.xDownstream, pt.z).dx, p(pt.xDownstream, pt.z).dy);
    }
    body.close();
    canvas.drawPath(body, Paint()..color = AppColors.inkMuted.withValues(alpha: 0.45));
    canvas.drawPath(
      body,
      Paint()
        ..color = result.stressOk ? AppColors.memberInk : AppColors.danger
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Dashed centerline curve showing double-curvature arch axis
    final dashPaint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.85)
      ..strokeWidth = 1.3;
    for (var i = 0; i < pts.length - 1; i++) {
      final a = p(pts[i].xCenter, pts[i].z);
      final b = p(pts[i + 1].xCenter, pts[i + 1].z);
      canvas.drawLine(a, Offset.lerp(a, b, 0.55)!, dashPaint);
    }

    // Foundation bedrock datum
    canvas.drawLine(Offset(8, baseY), Offset(size.width - 8, baseY), Paint()..color = AppColors.ink..strokeWidth = 2.4);

    // Crisp labels
    final topPt = pts.last;
    final botPt = pts.first;
    _lbl(canvas, 'hw=${hw.toStringAsFixed(0)}m', Offset(12, hwY - 12), const Color(0xFF0284C7));
    _lbl(canvas, 't_c=${topPt.thickness.toStringAsFixed(1)}m', Offset(p(topPt.xDownstream, topPt.z).dx + 6, p(0, topPt.z).dy - 4), AppColors.ink);
    _lbl(canvas, 't_b=${botPt.thickness.toStringAsFixed(1)}m', Offset(p(botPt.xDownstream, 0).dx + 6, baseY - 14), AppColors.ink);
    if (input.profileType == ArchDamProfileType.doubleCurvature) {
      _lbl(
        canvas,
        'f=${input.verticalBulge.toStringAsFixed(1)}m  e=${input.crestOverhang.toStringAsFixed(1)}m  (Double Arch)',
        Offset((size.width - 175) * 0.5, size.height - 17),
        AppColors.accent,
      );
    } else {
      _lbl(
        canvas,
        'Single-Curvature Vertical Extrados  H=${h.toStringAsFixed(0)}m',
        Offset((size.width - 195) * 0.5, size.height - 17),
        AppColors.accent,
      );
    }
  }

  void _lbl(Canvas c, String t, Offset pos, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: 9.2, fontWeight: FontWeight.w700, color: col)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, pos);
  }

  @override
  bool shouldRepaint(covariant _ArchVerticalPainter old) => true;
}

// ---------------------------------------------------------------------------
// Shared UI widgets
// ---------------------------------------------------------------------------

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.trailing, required this.child});
  final String title;
  final String trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink))),
              Text(trailing, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.accent, fontFeatures: AppTypography.tabular)),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _StatusKpi {
  const _StatusKpi(this.label, this.value, this.ok);
  final String label;
  final String value;
  final bool ok;
}

class _CheckRow extends StatelessWidget {
  const _CheckRow(this.items);
  final List<_StatusKpi> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: items[i].ok ? AppColors.cardBg : AppColors.warningBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: items[i].ok ? AppColors.hairline : AppColors.warning.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(items[i].label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      items[i].value,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: items[i].ok ? AppColors.successText : AppColors.warningText,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: AppColors.inkMuted)),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: children[i]),
          ],
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.label, this.value, this.onChanged);
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.ink))),
          CupertinoSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _Num extends StatefulWidget {
  const _Num(this.label, this.value, this.onChanged);
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_Num> createState() => _NumState();
}

class _NumState extends State<_Num> {
  late TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _fmt(widget.value));
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

  @override
  void didUpdateWidget(covariant _Num oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.value - widget.value).abs() > 1e-9 &&
        (double.tryParse(_ctrl.text) ?? double.nan) != widget.value) {
      _ctrl.text = _fmt(widget.value);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.2, fontWeight: FontWeight.w600, color: AppColors.inkSecondary)),
        const SizedBox(height: 3),
        CupertinoTextField(
          controller: _ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w600, color: AppColors.ink, fontFeatures: AppTypography.tabular),
          decoration: BoxDecoration(
            color: AppColors.canvasBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          onChanged: (txt) {
            final parsed = double.tryParse(txt.trim());
            if (parsed != null && parsed >= 0) widget.onChanged(parsed);
          },
        ),
      ],
    );
  }
}
