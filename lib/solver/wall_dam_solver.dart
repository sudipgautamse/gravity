/// Geotechnical & Hydraulic Structures analysis engine for:
///   1. Retaining Wall (Cantilever & Counterfort) with piecewise constant-then-linear
///      stem and base raft thickness on both toe & heel projections.
///   2. Simple Concrete Gravity Dam monolith (variable upstream/downstream batters,
///      uplift w/ drainage gallery, silt, wave, & Westergaard + inertia seismic).
///   3. Earth / Embankment Dam (Casagrande phreatic seepage & pseudo-static seismic
///      slope stability).
///   4. Concrete Arch Dam (thin/thick Lamé cylinder theory, constant-then-linear
///      wall thickness, abutment thrust & seismic hydrodynamic load).
///
/// Units: canonical SI base units internally (m, kN shown in reports via /1000).
library;

import 'dart:math' as math;

const double _g = 9.80665;
const double _gammaW = 9.80665; // kN/m³

double _rad(double deg) => deg * math.pi / 180.0;
double _deg(double rad) => rad * 180.0 / math.pi;

// ===========================================================================
// 1. Retaining Wall (Cantilever & Counterfort)
// ===========================================================================

enum WallType {
  cantilever('Cantilever'),
  counterfort('Counterfort');

  const WallType(this.label);
  final String label;
}

enum EarthPressureTheory {
  rankine('Rankine'),
  coulomb('Coulomb');

  const EarthPressureTheory(this.label);
  final String label;
}

enum WallFunction {
  retaining('Retaining'),
  riverTraining('River'),
  liquidRetaining('Liquid');

  const WallFunction(this.label);
  final String label;
}

class RetainingWallInput {
  const RetainingWallInput({
    this.wallType = WallType.cantilever,
    this.theory = EarthPressureTheory.rankine,
    this.wallFunction = WallFunction.retaining,
    // Stem geometry (constant at top for stemConstHeight, linear taper, constant at bottom for stemConstBottomHeight)
    this.stemHeight = 5.0, // m (above top of base raft)
    this.stemTopThick = 0.30, // m
    this.stemBaseThick = 0.60, // m
    this.stemConstHeight = 1.00, // m from TOP downward (0 = taper from top)
    this.stemConstBottomHeight = 1.00, // m from BOTTOM upward (0 = taper to base)
    // Optional backfill earth height above top of raft (null = full stemHeight; 0 = pure water/liquid retaining)
    this.earthHeight,
    // Base raft geometry (constant under stem, constant for *ConstLen, then linear taper)
    this.toeProjection = 1.20, // m
    this.heelProjection = 2.60, // m
    this.raftStemThick = 0.60, // m (thickness under stem)
    this.toeTipThick = 0.35, // m
    this.heelTipThick = 0.40, // m
    this.toeConstLen = 0.40, // m from front stem face before tapering
    this.heelConstLen = 0.80, // m from rear stem face before tapering
    // Counterfort geometry (used when wallType == counterfort)
    this.counterfortSpacing = 3.0, // m c/c
    this.counterfortThick = 0.35, // m
    // Soil & load parameters (kN/m³, kPa, degrees)
    this.soilGamma = 18.0, // kN/m³ (moist)
    this.soilGammaSat = 20.5, // kN/m³ (saturated)
    this.liquidGamma = 9.80665, // kN/m³ (water/liquid unit weight)
    this.concreteGamma = 24.0, // kN/m³
    this.phiDeg = 32.0, // friction angle (°)
    this.deltaDeg = 18.0, // wall friction angle (°) for Coulomb
    this.backfillSlopeDeg = 0.0, // β (°)
    this.baseFrictionMu = 0.55, // μ
    this.surchargeQ = 10.0, // kPa
    this.waterTableHeight = 0.0, // rear water/liquid height above base raft bottom (m)
    this.frontWaterHeight = 0.0, // front/river floodwater height above base raft bottom (m)
    this.passiveDepth = 0.80, // m embedment in front of toe
    this.includePassive = false,
    this.includeUplift = true,
    this.allowableBearing = 220.0, // kPa
    // Seismic base shear coefficients
    this.kh = 0.12, // horizontal seismic coefficient (base shear coeff)
    this.kv = 0.04, // vertical seismic coefficient
    this.includeSeismic = true,
    this.includeDynamicHydro = true, // Westergaard dynamic hydrodynamic pressure
    // RC Rebar design options (IS 456:2000 Limit State)
    this.includeRebar = true,
    this.concreteFck = 25.0, // MPa (M25)
    this.steelFy = 500.0, // MPa (Fe 500)
    this.clearCoverMm = 50.0, // mm (earth face)
    this.loadFactor = 1.5, // factored design multiplier
    this.mainBarDiaMm = 16.0, // mm
    this.distBarDiaMm = 10.0, // mm
  });

  final WallType wallType;
  final EarthPressureTheory theory;
  final WallFunction wallFunction;
  final double stemHeight;
  final double stemTopThick;
  final double stemBaseThick;
  final double stemConstHeight;
  final double stemConstBottomHeight;
  final double? earthHeight;
  final double toeProjection;
  final double heelProjection;
  final double raftStemThick;
  final double toeTipThick;
  final double heelTipThick;
  final double toeConstLen;
  final double heelConstLen;
  final double counterfortSpacing;
  final double counterfortThick;
  final double soilGamma;
  final double soilGammaSat;
  final double liquidGamma;
  final double concreteGamma;
  final double phiDeg;
  final double deltaDeg;
  final double backfillSlopeDeg;
  final double baseFrictionMu;
  final double surchargeQ;
  final double waterTableHeight;
  final double frontWaterHeight;
  final double passiveDepth;
  final bool includePassive;
  final bool includeUplift;
  final double allowableBearing;
  final double kh;
  final double kv;
  final bool includeSeismic;
  final bool includeDynamicHydro;
  final bool includeRebar;
  final double concreteFck;
  final double steelFy;
  final double clearCoverMm;
  final double loadFactor;
  final double mainBarDiaMm;
  final double distBarDiaMm;

  double get effectiveEarthHeight => (earthHeight ?? stemHeight).clamp(0.0, stemHeight);
  double get baseWidth => toeProjection + stemBaseThick + heelProjection;
  double get totalHeight => stemHeight + raftStemThick;

  RetainingWallInput copyWith({
    WallType? wallType,
    EarthPressureTheory? theory,
    WallFunction? wallFunction,
    double? stemHeight,
    double? stemTopThick,
    double? stemBaseThick,
    double? stemConstHeight,
    double? stemConstBottomHeight,
    double? earthHeight,
    double? toeProjection,
    double? heelProjection,
    double? raftStemThick,
    double? toeTipThick,
    double? heelTipThick,
    double? toeConstLen,
    double? heelConstLen,
    double? counterfortSpacing,
    double? counterfortThick,
    double? soilGamma,
    double? soilGammaSat,
    double? liquidGamma,
    double? concreteGamma,
    double? phiDeg,
    double? deltaDeg,
    double? backfillSlopeDeg,
    double? baseFrictionMu,
    double? surchargeQ,
    double? waterTableHeight,
    double? frontWaterHeight,
    double? passiveDepth,
    bool? includePassive,
    bool? includeUplift,
    double? allowableBearing,
    double? kh,
    double? kv,
    bool? includeSeismic,
    bool? includeDynamicHydro,
    bool? includeRebar,
    double? concreteFck,
    double? steelFy,
    double? clearCoverMm,
    double? loadFactor,
    double? mainBarDiaMm,
    double? distBarDiaMm,
  }) =>
      RetainingWallInput(
        wallType: wallType ?? this.wallType,
        theory: theory ?? this.theory,
        wallFunction: wallFunction ?? this.wallFunction,
        stemHeight: stemHeight ?? this.stemHeight,
        stemTopThick: stemTopThick ?? this.stemTopThick,
        stemBaseThick: stemBaseThick ?? this.stemBaseThick,
        stemConstHeight: stemConstHeight ?? this.stemConstHeight,
        stemConstBottomHeight:
            stemConstBottomHeight ?? this.stemConstBottomHeight,
        earthHeight: earthHeight ?? this.earthHeight,
        toeProjection: toeProjection ?? this.toeProjection,
        heelProjection: heelProjection ?? this.heelProjection,
        raftStemThick: raftStemThick ?? this.raftStemThick,
        toeTipThick: toeTipThick ?? this.toeTipThick,
        heelTipThick: heelTipThick ?? this.heelTipThick,
        toeConstLen: toeConstLen ?? this.toeConstLen,
        heelConstLen: heelConstLen ?? this.heelConstLen,
        counterfortSpacing: counterfortSpacing ?? this.counterfortSpacing,
        counterfortThick: counterfortThick ?? this.counterfortThick,
        soilGamma: soilGamma ?? this.soilGamma,
        soilGammaSat: soilGammaSat ?? this.soilGammaSat,
        liquidGamma: liquidGamma ?? this.liquidGamma,
        concreteGamma: concreteGamma ?? this.concreteGamma,
        phiDeg: phiDeg ?? this.phiDeg,
        deltaDeg: deltaDeg ?? this.deltaDeg,
        backfillSlopeDeg: backfillSlopeDeg ?? this.backfillSlopeDeg,
        baseFrictionMu: baseFrictionMu ?? this.baseFrictionMu,
        surchargeQ: surchargeQ ?? this.surchargeQ,
        waterTableHeight: waterTableHeight ?? this.waterTableHeight,
        frontWaterHeight: frontWaterHeight ?? this.frontWaterHeight,
        passiveDepth: passiveDepth ?? this.passiveDepth,
        includePassive: includePassive ?? this.includePassive,
        includeUplift: includeUplift ?? this.includeUplift,
        allowableBearing: allowableBearing ?? this.allowableBearing,
        kh: kh ?? this.kh,
        kv: kv ?? this.kv,
        includeSeismic: includeSeismic ?? this.includeSeismic,
        includeDynamicHydro: includeDynamicHydro ?? this.includeDynamicHydro,
        includeRebar: includeRebar ?? this.includeRebar,
        concreteFck: concreteFck ?? this.concreteFck,
        steelFy: steelFy ?? this.steelFy,
        clearCoverMm: clearCoverMm ?? this.clearCoverMm,
        loadFactor: loadFactor ?? this.loadFactor,
        mainBarDiaMm: mainBarDiaMm ?? this.mainBarDiaMm,
        distBarDiaMm: distBarDiaMm ?? this.distBarDiaMm,
      );
}

class RebarZoneDesign {
  const RebarZoneDesign({
    required this.name,
    required this.factoredMoment, // kN·m/m (or kN·m for rib)
    required this.effectiveDepthMm,
    required this.astReqMm2, // mm²/m (or mm² for rib)
    required this.astProvMm2,
    required this.barDiaMm,
    required this.spacingMm, // c/c (0 when count-based for rib)
    required this.barCount, // used for counterfort rib
    required this.sectionOk,
  });

  final String name;
  final double factoredMoment;
  final double effectiveDepthMm;
  final double astReqMm2;
  final double astProvMm2;
  final double barDiaMm;
  final int spacingMm;
  final int barCount;
  final bool sectionOk;

  String get spec => barCount > 0
      ? '$barCount – ${barDiaMm.toStringAsFixed(0)}φ'
      : '${barDiaMm.toStringAsFixed(0)}φ @ $spacingMm c/c';
}

class WallRebarResult {
  const WallRebarResult({
    required this.stemMain,
    required this.stemDist,
    required this.toeSlab,
    required this.heelSlab,
    this.counterfortRib,
    required this.tauVMpa,
    required this.tauCMpa,
    required this.shearOk,
  });

  final RebarZoneDesign stemMain;
  final RebarZoneDesign stemDist;
  final RebarZoneDesign toeSlab;
  final RebarZoneDesign heelSlab;
  final RebarZoneDesign? counterfortRib;
  final double tauVMpa;
  final double tauCMpa;
  final bool shearOk;

  bool get allOk =>
      shearOk &&
      stemMain.sectionOk &&
      toeSlab.sectionOk &&
      heelSlab.sectionOk &&
      (counterfortRib?.sectionOk ?? true);
}

class RetainingWallResult {
  const RetainingWallResult({
    required this.baseWidth,
    required this.totalHeight,
    required this.ka,
    required this.kp,
    required this.kae,
    required this.totalVertical, // kN/m
    required this.totalHorizontal, // kN/m (driving)
    required this.passiveForce, // kN/m (resisting)
    required this.upliftForce, // kN/m
    required this.waterForce, // kN/m
    required this.dynamicHydroForce, // Westergaard P_wd (kN/m)
    required this.seismicInertia, // kN/m
    required this.dynamicEarthInc, // ΔPae (kN/m)
    required this.resistingMoment, // kN·m/m about toe
    required this.overturningMoment, // kN·m/m about toe
    required this.fosOverturning,
    required this.fosSliding,
    required this.eccentricity, // m from base center (+ toward toe)
    required this.withinMiddleThird,
    required this.qToe, // kPa
    required this.qHeel, // kPa
    required this.bearingOk,
    required this.stemBaseMoment, // kN·m/m (or continuous slab moment for counterfort)
    required this.stemBaseShear, // kN/m
    required this.counterfortMoment, // kN·m per counterfort rib
    required this.overturningOk,
    required this.slidingOk,
    this.rebar,
    required this.reportText,
  });

  final double baseWidth;
  final double totalHeight;
  final double ka;
  final double kp;
  final double kae;
  final double totalVertical;
  final double totalHorizontal;
  final double passiveForce;
  final double upliftForce;
  final double waterForce;
  final double dynamicHydroForce;
  final double seismicInertia;
  final double dynamicEarthInc;
  final double resistingMoment;
  final double overturningMoment;
  final double fosOverturning;
  final double fosSliding;
  final double eccentricity;
  final bool withinMiddleThird;
  final double qToe;
  final double qHeel;
  final bool bearingOk;
  final double stemBaseMoment;
  final double stemBaseShear;
  final double counterfortMoment;
  final bool overturningOk;
  final bool slidingOk;
  final WallRebarResult? rebar;
  final String reportText;
}

// ===========================================================================
// 2. Concrete Gravity Dam Monolith
// ===========================================================================

class GravityDamInput {
  const GravityDamInput({
    this.height = 24.0, // H (m)
    this.crestWidth = 4.0, // bc (m)
    this.upstreamConstHeight = 12.0, // vertical top zone before upstream batter
    this.upstreamBatter = 0.08, // horizontal : 1 vertical
    this.downstreamConstHeight = 4.0, // vertical top zone before downstream slope
    this.downstreamBatter = 0.72, // horizontal : 1 vertical
    this.waterDepth = 21.5, // hw (m) upstream
    this.tailwaterDepth = 2.0, // ht (m) downstream
    this.siltDepth = 3.0, // hs (m)
    this.siltGammaSub = 9.0, // kN/m³ submerged silt unit weight
    this.concreteGamma = 24.0, // kN/m³
    this.baseFrictionMu = 0.70,
    this.cohesionC = 450.0, // kPa shear strength on rock foundation
    this.includeUplift = true,
    this.hasDrainageGallery = true,
    this.galleryOffsetFromHeel = 4.0, // m
    this.drainReduction = 0.66, // IS 6512 uplift reduction at gallery (~2/3 drop)
    this.includeWave = true,
    this.waveHeight = 1.2, // m
    this.kh = 0.12, // seismic base shear coefficient
    this.kv = 0.06,
    this.includeSeismic = true,
    this.includeDynamicHydro = true, // Westergaard/Zanger dynamic hydro load
    this.allowableBearing = 1200.0, // kPa
  });

  final double height;
  final double crestWidth;
  final double upstreamConstHeight;
  final double upstreamBatter;
  final double downstreamConstHeight;
  final double downstreamBatter;
  final double waterDepth;
  final double tailwaterDepth;
  final double siltDepth;
  final double siltGammaSub;
  final double concreteGamma;
  final double baseFrictionMu;
  final double cohesionC;
  final bool includeUplift;
  final bool hasDrainageGallery;
  final double galleryOffsetFromHeel;
  final double drainReduction;
  final bool includeWave;
  final double waveHeight;
  final double kh;
  final double kv;
  final bool includeSeismic;
  final bool includeDynamicHydro;
  final double allowableBearing;

  double get upstreamProj =>
      math.max(height - upstreamConstHeight, 0.0) * math.max(upstreamBatter, 0.0);
  double get downstreamProj =>
      math.max(height - downstreamConstHeight, 0.0) * math.max(downstreamBatter, 0.0);
  double get baseWidth => upstreamProj + crestWidth + downstreamProj;

  GravityDamInput copyWith({
    double? height,
    double? crestWidth,
    double? upstreamConstHeight,
    double? upstreamBatter,
    double? downstreamConstHeight,
    double? downstreamBatter,
    double? waterDepth,
    double? tailwaterDepth,
    double? siltDepth,
    double? siltGammaSub,
    double? concreteGamma,
    double? baseFrictionMu,
    double? cohesionC,
    bool? includeUplift,
    bool? hasDrainageGallery,
    double? galleryOffsetFromHeel,
    double? drainReduction,
    bool? includeWave,
    double? waveHeight,
    double? kh,
    double? kv,
    bool? includeSeismic,
    bool? includeDynamicHydro,
    double? allowableBearing,
  }) =>
      GravityDamInput(
        height: height ?? this.height,
        crestWidth: crestWidth ?? this.crestWidth,
        upstreamConstHeight: upstreamConstHeight ?? this.upstreamConstHeight,
        upstreamBatter: upstreamBatter ?? this.upstreamBatter,
        downstreamConstHeight:
            downstreamConstHeight ?? this.downstreamConstHeight,
        downstreamBatter: downstreamBatter ?? this.downstreamBatter,
        waterDepth: waterDepth ?? this.waterDepth,
        tailwaterDepth: tailwaterDepth ?? this.tailwaterDepth,
        siltDepth: siltDepth ?? this.siltDepth,
        siltGammaSub: siltGammaSub ?? this.siltGammaSub,
        concreteGamma: concreteGamma ?? this.concreteGamma,
        baseFrictionMu: baseFrictionMu ?? this.baseFrictionMu,
        cohesionC: cohesionC ?? this.cohesionC,
        includeUplift: includeUplift ?? this.includeUplift,
        hasDrainageGallery: hasDrainageGallery ?? this.hasDrainageGallery,
        galleryOffsetFromHeel:
            galleryOffsetFromHeel ?? this.galleryOffsetFromHeel,
        drainReduction: drainReduction ?? this.drainReduction,
        includeWave: includeWave ?? this.includeWave,
        waveHeight: waveHeight ?? this.waveHeight,
        kh: kh ?? this.kh,
        kv: kv ?? this.kv,
        includeSeismic: includeSeismic ?? this.includeSeismic,
        includeDynamicHydro: includeDynamicHydro ?? this.includeDynamicHydro,
        allowableBearing: allowableBearing ?? this.allowableBearing,
      );
}

class GravityDamResult {
  const GravityDamResult({
    required this.baseWidth,
    required this.selfWeight, // kN/m
    required this.hydrostaticUpstream, // kN/m
    required this.hydrostaticTail, // kN/m
    required this.upliftForce, // kN/m
    required this.siltForce, // kN/m
    required this.waveForce, // kN/m
    required this.seismicBodyInertia, // kN/m
    required this.westergaardForce, // kN/m
    this.zangerCm = 0.735, // Zanger/IS 1893 slope coeff
    required this.netVertical, // kN/m
    required this.netHorizontal, // kN/m
    required this.resistingMoment, // kN·m/m about toe
    required this.overturningMoment, // kN·m/m about toe
    required this.fosOverturning,
    required this.fosSliding,
    required this.shearFrictionFactor, // SFF
    required this.eccentricity, // m (+ toward toe)
    required this.withinMiddleThird,
    required this.sigmaToe, // kPa
    required this.sigmaHeel, // kPa
    required this.principalToeStress, // kPa
    required this.noTensionOk,
    required this.reportText,
  });

  final double baseWidth;
  final double selfWeight;
  final double hydrostaticUpstream;
  final double hydrostaticTail;
  final double upliftForce;
  final double siltForce;
  final double waveForce;
  final double seismicBodyInertia;
  final double westergaardForce;
  final double zangerCm;
  final double netVertical;
  final double netHorizontal;
  final double resistingMoment;
  final double overturningMoment;
  final double fosOverturning;
  final double fosSliding;
  final double shearFrictionFactor;
  final double eccentricity;
  final bool withinMiddleThird;
  final double sigmaToe;
  final double sigmaHeel;
  final double principalToeStress;
  final bool noTensionOk;
  final String reportText;
}

// ===========================================================================
// 3. Earth / Embankment Dam
// ===========================================================================

class EarthDamInput {
  const EarthDamInput({
    this.height = 18.0,
    this.crestWidth = 6.0,
    this.upstreamSlope = 2.5, // H:1V
    this.downstreamSlope = 2.0, // H:1V
    this.waterDepth = 15.5,
    this.gammaDry = 17.5, // kN/m³
    this.gammaSat = 20.5, // kN/m³
    this.phiDeg = 28.0,
    this.cohesionC = 18.0, // kPa
    this.permeabilityK = 1e-6, // m/s
    this.kh = 0.10, // seismic base shear coefficient
    this.includeSeismic = true,
    this.includeDynamicHydro = true, // Zanger hydrodynamic on upstream slope
  });

  final double height;
  final double crestWidth;
  final double upstreamSlope;
  final double downstreamSlope;
  final double waterDepth;
  final double gammaDry;
  final double gammaSat;
  final double phiDeg;
  final double cohesionC;
  final double permeabilityK;
  final double kh;
  final bool includeSeismic;
  final bool includeDynamicHydro;

  double get baseWidth => upstreamSlope * height + crestWidth + downstreamSlope * height;

  EarthDamInput copyWith({
    double? height,
    double? crestWidth,
    double? upstreamSlope,
    double? downstreamSlope,
    double? waterDepth,
    double? gammaDry,
    double? gammaSat,
    double? phiDeg,
    double? cohesionC,
    double? permeabilityK,
    double? kh,
    bool? includeSeismic,
    bool? includeDynamicHydro,
  }) =>
      EarthDamInput(
        height: height ?? this.height,
        crestWidth: crestWidth ?? this.crestWidth,
        upstreamSlope: upstreamSlope ?? this.upstreamSlope,
        downstreamSlope: downstreamSlope ?? this.downstreamSlope,
        waterDepth: waterDepth ?? this.waterDepth,
        gammaDry: gammaDry ?? this.gammaDry,
        gammaSat: gammaSat ?? this.gammaSat,
        phiDeg: phiDeg ?? this.phiDeg,
        cohesionC: cohesionC ?? this.cohesionC,
        permeabilityK: permeabilityK ?? this.permeabilityK,
        kh: kh ?? this.kh,
        includeSeismic: includeSeismic ?? this.includeSeismic,
        includeDynamicHydro: includeDynamicHydro ?? this.includeDynamicHydro,
      );
}

class EarthDamResult {
  const EarthDamResult({
    required this.baseWidth,
    required this.seepagePerMeter, // m³/s per m
    required this.phreaticFocusS, // Casagrande s (m)
    required this.areaPerMeter, // m²
    required this.weightPerMeter, // kN/m
    this.dynamicHydroForce = 0.0, // Zanger P_hd on U/S slope (kN/m)
    required this.fosDownstreamSeepage,
    required this.fosUpstreamRapidDrawdown,
    required this.seismicSlopeAngleDeg,
    required this.reportText,
  });

  final double baseWidth;
  final double seepagePerMeter;
  final double phreaticFocusS;
  final double areaPerMeter;
  final double weightPerMeter;
  final double dynamicHydroForce;
  final double fosDownstreamSeepage;
  final double fosUpstreamRapidDrawdown;
  final double seismicSlopeAngleDeg;
  final String reportText;
}

// ===========================================================================
// 4. Concrete Arch Dam (Cylinder Theory — Constant then Linear Thickness)
// ===========================================================================

enum ArchDamProfileType {
  singleCurvature('Single Arch', 'Single-Curvature Arch Dam'),
  doubleCurvature('Double Arch', 'Double-Curvature Gravity-Arch (Dome)');

  const ArchDamProfileType(this.shortLabel, this.label);
  final String shortLabel;
  final String label;
}

class ArchVerticalStation {
  const ArchVerticalStation({
    required this.z, // elevation above base (0..H)
    required this.xUpstream, // extrados x offset (+ downstream, - upstream)
    required this.xCenter, // centerline x offset
    required this.xDownstream, // intrados x offset
    required this.thickness, // crown thickness t(z)
    required this.abutmentThickness, // thickened thickness at abutment
  });

  final double z;
  final double xUpstream;
  final double xCenter;
  final double xDownstream;
  final double thickness;
  final double abutmentThickness;
}

class ArchDamInput {
  const ArchDamInput({
    this.profileType = ArchDamProfileType.doubleCurvature,
    this.height = 45.0,
    this.crestChord = 80.0, // canyon width at crest (m)
    this.centralAngleDeg = 120.0, // 2θc (deg), optimal ~110°-135°
    this.crestThick = 3.0, // crown thickness at crest (m)
    this.constTopHeight = 12.0, // constant thickness top zone (m)
    this.constBottomHeight = 0.0, // constant thickness bottom zone (m)
    this.baseThick = 11.0, // crown thickness at base (m)
    this.abutmentThickFactor = 1.35, // non-uniform plan ratio t_abut / t_crown (>= 1.0)
    this.verticalBulge = 5.5, // mid-height upstream arch rise f (m) for double curvature
    this.crestOverhang = 3.5, // downstream crest lean e (m) for gravity-arch dome
    this.waterDepth = 42.0,
    this.concreteGamma = 24.0,
    this.concreteStrengthFc = 35.0, // MPa
    this.kh = 0.15, // seismic base shear coefficient
    this.includeSeismic = true,
    this.includeDynamicHydro = true, // Westergaard dynamic pressure
    this.archShareFactor = 0.70, // fraction of water load taken by arch action
  });

  final ArchDamProfileType profileType;
  final double height;
  final double crestChord;
  final double centralAngleDeg;
  final double crestThick;
  final double constTopHeight;
  final double constBottomHeight;
  final double baseThick;
  final double abutmentThickFactor;
  final double verticalBulge;
  final double crestOverhang;
  final double waterDepth;
  final double concreteGamma;
  final double concreteStrengthFc;
  final double kh;
  final bool includeSeismic;
  final bool includeDynamicHydro;
  final double archShareFactor;

  ArchDamInput copyWith({
    ArchDamProfileType? profileType,
    double? height,
    double? crestChord,
    double? centralAngleDeg,
    double? crestThick,
    double? constTopHeight,
    double? constBottomHeight,
    double? baseThick,
    double? abutmentThickFactor,
    double? verticalBulge,
    double? crestOverhang,
    double? waterDepth,
    double? concreteGamma,
    double? concreteStrengthFc,
    double? kh,
    bool? includeSeismic,
    bool? includeDynamicHydro,
    double? archShareFactor,
  }) =>
      ArchDamInput(
        profileType: profileType ?? this.profileType,
        height: height ?? this.height,
        crestChord: crestChord ?? this.crestChord,
        centralAngleDeg: centralAngleDeg ?? this.centralAngleDeg,
        crestThick: crestThick ?? this.crestThick,
        constTopHeight: constTopHeight ?? this.constTopHeight,
        constBottomHeight: constBottomHeight ?? this.constBottomHeight,
        baseThick: baseThick ?? this.baseThick,
        abutmentThickFactor: abutmentThickFactor ?? this.abutmentThickFactor,
        verticalBulge: verticalBulge ?? this.verticalBulge,
        crestOverhang: crestOverhang ?? this.crestOverhang,
        waterDepth: waterDepth ?? this.waterDepth,
        concreteGamma: concreteGamma ?? this.concreteGamma,
        concreteStrengthFc: concreteStrengthFc ?? this.concreteStrengthFc,
        kh: kh ?? this.kh,
        includeSeismic: includeSeismic ?? this.includeSeismic,
        includeDynamicHydro: includeDynamicHydro ?? this.includeDynamicHydro,
        archShareFactor: archShareFactor ?? this.archShareFactor,
      );
}

class ArchDamResult {
  const ArchDamResult({
    required this.extradosRadius, // Ru (m)
    required this.intradosBaseRadius, // Rd (m)
    required this.verticalRadius, // Rv (m, double.infinity for single curvature)
    required this.baseHydroPressure, // p (kPa)
    required this.seismicDynamicPressure, // p_hd (kPa)
    required this.totalBasePressure, // kPa (arch share)
    required this.thinHoopStressMpa, // MPa (crown)
    required this.thickHoopStressMpa, // Lamé max compression at crown intrados (MPa)
    required this.verticalArchStressMpa, // meridional dome compression (MPa)
    required this.abutmentStressMpa, // reduced stress at thickened abutment (MPa)
    required this.cantileverHeelStressMpa, // U/S vertical cantilever base stress (+ comp)
    required this.cantileverToeStressMpa, // D/S vertical cantilever base stress (+ comp)
    required this.baseAbutmentThick, // t_base * abutmentThickFactor (m)
    required this.allowableStressMpa, // ~0.35 * f'c
    required this.requiredMinThick, // m (thin cylinder check)
    required this.abutmentThrustPerMeter, // kN/m vertical height at base
    required this.stressOk,
    required this.arcLengthCrest, // m
    required this.verticalProfile,
    required this.reportText,
  });

  final double extradosRadius;
  final double intradosBaseRadius;
  final double verticalRadius;
  final double baseHydroPressure;
  final double seismicDynamicPressure;
  final double totalBasePressure;
  final double thinHoopStressMpa;
  final double thickHoopStressMpa;
  final double verticalArchStressMpa;
  final double abutmentStressMpa;
  final double cantileverHeelStressMpa;
  final double cantileverToeStressMpa;
  final double baseAbutmentThick;
  final double allowableStressMpa;
  final double requiredMinThick;
  final double abutmentThrustPerMeter;
  final bool stressOk;
  final double arcLengthCrest;
  final List<ArchVerticalStation> verticalProfile;
  final String reportText;
}

// ===========================================================================
// Solvers
// ===========================================================================

class WallDamSolver {
  const WallDamSolver._();

  static RetainingWallResult solveRetainingWall(RetainingWallInput inp) {
    final hs = math.max(inp.stemHeight, 0.5);
    final tTop = math.max(inp.stemTopThick, 0.1);
    final tBot = math.max(inp.stemBaseThick, tTop);
    final hTopConst = inp.stemConstHeight.clamp(0.0, hs);
    final hBotConst = inp.stemConstBottomHeight.clamp(0.0, math.max(hs - hTopConst, 0.0));
    final hVar = math.max(hs - hTopConst - hBotConst, 0.0);

    final bToe = math.max(inp.toeProjection, 0.0);
    final bHeel = math.max(inp.heelProjection, 0.0);
    final tB0 = math.max(inp.raftStemThick, 0.15);
    final tToeTip = inp.toeTipThick.clamp(0.1, tB0);
    final tHeelTip = inp.heelTipThick.clamp(0.1, tB0);
    final lToeConst = inp.toeConstLen.clamp(0.0, bToe);
    final lHeelConst = inp.heelConstLen.clamp(0.0, bHeel);

    final b = bToe + tBot + bHeel;
    final hTot = hs + tB0;
    final phi = _rad(inp.phiDeg.clamp(5.0, 50.0));
    final beta = _rad(inp.backfillSlopeDeg.clamp(0.0, inp.phiDeg - 2.0));
    final delta = _rad(inp.deltaDeg.clamp(0.0, inp.phiDeg * 0.8));

    // Active earth pressure coefficient Ka
    double ka;
    if (inp.theory == EarthPressureTheory.rankine) {
      final cb = math.cos(beta);
      final cp = math.cos(phi);
      final disc = math.sqrt(math.max(cb * cb - cp * cp, 0.0));
      ka = cb * (cb - disc) / math.max(cb + disc, 1e-6);
    } else {
      // Coulomb (vertical rear face θ = 0)
      final num = math.pow(math.cos(phi), 2).toDouble();
      final r = math.sqrt(
        math.max(
          math.sin(phi + delta) * math.sin(phi - beta) / math.max(math.cos(delta) * math.cos(beta), 1e-6),
          0.0,
        ),
      );
      ka = num / math.max(math.cos(delta) * math.pow(1.0 + r, 2).toDouble(), 1e-6);
    }
    final kp = math.pow(math.tan(math.pi / 4.0 + phi / 2.0), 2).toDouble();

    // Mononobe-Okabe dynamic Kae
    final kh = inp.includeSeismic ? inp.kh.clamp(0.0, 0.45) : 0.0;
    final kv = inp.includeSeismic ? inp.kv.clamp(-0.2, 0.3) : 0.0;
    double kae = ka;
    if (inp.includeSeismic && kh > 1e-5) {
      final psi = math.atan(kh / math.max(1.0 - kv, 0.2));
      if (phi - beta - psi > 0.01) {
        final num = math.pow(math.cos(phi - psi), 2).toDouble();
        final r = math.sqrt(
          math.max(
            math.sin(phi + delta) * math.sin(phi - psi - beta) /
                math.max(math.cos(delta + psi) * math.cos(beta), 1e-6),
            0.0,
          ),
        );
        kae = num /
            math.max(
              math.cos(psi) * math.cos(delta + psi) * math.pow(1.0 + r, 2).toDouble(),
              1e-6,
            );
      } else {
        kae = ka * 1.8;
      }
    }
    final dKae = math.max(kae - ka, 0.0);

    // Accumulate vertical weights (kN/m) and resisting moments about toe (x = 0)
    var sumV = 0.0;
    var sumMr = 0.0;
    var concWeight = 0.0;
    var concMomentY = 0.0; // for seismic inertia centroid height

    void addV(double w, double x, {bool isConcrete = false, double y = 0.0}) {
      sumV += w;
      sumMr += w * x;
      if (isConcrete) {
        concWeight += w;
        concMomentY += w * y;
      }
    }

    // Stem: vertical rear face at x = bToe + tBot; taper is on front face.
    // 3 zones: upper constant (tTop × hTopConst), middle linear taper (hVar),
    // and lower constant (tBot × hBotConst).
    final xRearStem = bToe + tBot;
    if (hTopConst > 1e-6) {
      addV(
        tTop * hTopConst * inp.concreteGamma,
        xRearStem - 0.5 * tTop,
        isConcrete: true,
        y: tB0 + hBotConst + hVar + 0.5 * hTopConst,
      );
    }
    if (hVar > 1e-6) {
      // Middle tapered trapezoid: rect (tTop * hVar) + triangle (0.5 * (tBot-tTop) * hVar)
      addV(
        tTop * hVar * inp.concreteGamma,
        xRearStem - 0.5 * tTop,
        isConcrete: true,
        y: tB0 + hBotConst + 0.5 * hVar,
      );
      final dt = tBot - tTop;
      if (dt > 1e-6) {
        addV(
          0.5 * dt * hVar * inp.concreteGamma,
          xRearStem - tTop - dt / 3.0,
          isConcrete: true,
          y: tB0 + hBotConst + hVar / 3.0,
        );
      }
    }
    if (hBotConst > 1e-6) {
      addV(
        tBot * hBotConst * inp.concreteGamma,
        xRearStem - 0.5 * tBot,
        isConcrete: true,
        y: tB0 + 0.5 * hBotConst,
      );
    }

    // Base raft core directly under stem
    addV(
      tBot * tB0 * inp.concreteGamma,
      bToe + 0.5 * tBot,
      isConcrete: true,
      y: 0.5 * tB0,
    );

    // Toe projection: constant tB0 for lToeConst from stem face, then linear taper to tToeTip at x=0
    final lToeVar = bToe - lToeConst;
    if (lToeConst > 1e-6) {
      addV(
        lToeConst * tB0 * inp.concreteGamma,
        bToe - 0.5 * lToeConst,
        isConcrete: true,
        y: 0.5 * tB0,
      );
    }
    if (lToeVar > 1e-6) {
      // Rectangle + triangle on top
      addV(
        lToeVar * tToeTip * inp.concreteGamma,
        0.5 * lToeVar,
        isConcrete: true,
        y: 0.5 * tToeTip,
      );
      addV(
        0.5 * lToeVar * (tB0 - tToeTip) * inp.concreteGamma,
        (2.0 / 3.0) * lToeVar,
        isConcrete: true,
        y: tToeTip + (tB0 - tToeTip) / 3.0,
      );
    }

    // Heel projection: constant tB0 for lHeelConst from rear stem face, then taper to tHeelTip at x=B
    final lHeelVar = bHeel - lHeelConst;
    if (lHeelConst > 1e-6) {
      addV(
        lHeelConst * tB0 * inp.concreteGamma,
        xRearStem + 0.5 * lHeelConst,
        isConcrete: true,
        y: 0.5 * tB0,
      );
    }
    if (lHeelVar > 1e-6) {
      addV(
        lHeelVar * tHeelTip * inp.concreteGamma,
        xRearStem + lHeelConst + 0.5 * lHeelVar,
        isConcrete: true,
        y: 0.5 * tHeelTip,
      );
      addV(
        0.5 * lHeelVar * (tB0 - tHeelTip) * inp.concreteGamma,
        xRearStem + lHeelConst + lHeelVar / 3.0,
        isConcrete: true,
        y: tHeelTip + (tB0 - tHeelTip) / 3.0,
      );
    }

    // Counterfort self-weight averaged per meter along wall
    if (inp.wallType == WallType.counterfort && inp.counterfortSpacing > 0.2) {
      final wCfAvg = (0.5 * bHeel * hs * inp.counterfortThick * inp.concreteGamma) /
          inp.counterfortSpacing;
      addV(
        wCfAvg,
        xRearStem + bHeel / 3.0,
        isConcrete: true,
        y: tB0 + hs / 3.0,
      );
    }

    // Independent Earth height (above raft top), Rear Water/Liquid height (above base bottom),
    // and Front River Water height (above base bottom).
    final gammaL = math.max(inp.liquidGamma, 0.5);
    final hEarth = inp.effectiveEarthHeight; // 0 = pure water/liquid retaining wall
    final hasEarth = hEarth > 1e-4;
    final hSoilTot = hasEarth ? hEarth + tB0 : 0.0;
    final hw = inp.waterTableHeight.clamp(0.0, hTot);
    final hfw = inp.frontWaterHeight.clamp(0.0, hTot);

    // Backfill soil & surcharge above heel (only when earthHeight > 0)
    final hSoilSub = hasEarth ? math.max(hw - tB0, 0.0).clamp(0.0, hEarth) : 0.0;
    final hSoilDry = hasEarth ? (hEarth - hSoilSub) : 0.0;
    final wSoilDry = bHeel * hSoilDry * inp.soilGamma;
    final wSoilSub = bHeel * hSoilSub * inp.soilGammaSat;
    if (hasEarth) {
      addV(wSoilDry + wSoilSub, xRearStem + 0.5 * bHeel);
      addV(inp.surchargeQ * bHeel, xRearStem + 0.5 * bHeel);
      // Extra sloped backfill wedge above heel
      if (beta > 1e-4 && bHeel > 1e-4) {
        final hWedge = bHeel * math.tan(beta);
        addV(0.5 * bHeel * hWedge * inp.soilGamma, xRearStem + (2.0 / 3.0) * bHeel);
      }
    }
    // Ponded rear water/liquid resting above backfill (or full liquid column if earthHeight == 0)
    final hLiquidAboveSoil = math.max(hw - tB0 - hEarth, 0.0);
    if (hLiquidAboveSoil > 1e-4 && bHeel > 1e-4) {
      addV(bHeel * hLiquidAboveSoil * gammaL, xRearStem + 0.5 * bHeel);
    }
    // Front/river water resting on toe projection (for river training walls)
    final hfwAboveToe = math.max(hfw - tB0, 0.0);
    if (hfwAboveToe > 1e-4 && bToe > 1e-4) {
      addV(bToe * hfwAboveToe * gammaL, 0.5 * bToe);
    }

    // Driving horizontal forces & overturning moments about toe (y=0)
    final hwInSoil = hasEarth ? math.min(hw, hSoilTot) : 0.0;
    final hDrySoil = hasEarth ? math.max(hSoilTot - hwInSoil, 0.0) : 0.0;
    final pDrySoil = hasEarth ? 0.5 * ka * inp.soilGamma * hDrySoil * hDrySoil : 0.0;
    final gammaSub = math.max(inp.soilGammaSat - gammaL, 1.0);
    final sigmaAtWt = hasEarth ? inp.soilGamma * hDrySoil : 0.0;
    final pSubRect = hasEarth ? ka * sigmaAtWt * hwInSoil : 0.0;
    final pSubTri = hasEarth ? 0.5 * ka * gammaSub * hwInSoil * hwInSoil : 0.0;
    final pSurcharge = hasEarth ? ka * inp.surchargeQ * hSoilTot : 0.0;
    final pWater = 0.5 * gammaL * hw * hw;
    final pFrontWater = 0.5 * gammaL * hfw * hfw;

    // Seismic driving forces (Mononobe-Okabe ΔPae, Westergaard dynamic hydro P_wd, wall inertia)
    final pDyn = (inp.includeSeismic && hasEarth)
        ? 0.5 * dKae * inp.soilGamma * hSoilTot * hSoilTot
        : 0.0;
    final pDynHydro = (inp.includeSeismic && inp.includeDynamicHydro && hw > 1e-4)
        ? (7.0 / 12.0) * kh * gammaL * hw * hw
        : 0.0;
    final fInertia = inp.includeSeismic ? kh * concWeight : 0.0;
    final yConc = concWeight > 1e-6 ? concMomentY / concWeight : hTot * 0.4;

    final sumH =
        pDrySoil + pSubRect + pSubTri + pSurcharge + pWater + pDynHydro + pDyn + fInertia;
    final sumMo = pDrySoil * (hwInSoil + hDrySoil / 3.0) +
        pSubRect * (hwInSoil * 0.5) +
        pSubTri * (hwInSoil / 3.0) +
        pSurcharge * (hSoilTot * 0.5) +
        pWater * (hw / 3.0) +
        pDynHydro * (0.42 * hw) +
        pDyn * (0.6 * hSoilTot) +
        fInertia * yConc;

    // Trapezoidal uplift under base raft (rear head hw at heel -> front head hfw at toe)
    final pUpHeel = (inp.includeUplift && hw > 1e-4) ? gammaL * hw : 0.0;
    final pUpToe = (inp.includeUplift && hfw > 1e-4) ? gammaL * hfw : 0.0;
    final uForce = inp.includeUplift ? 0.5 * (pUpHeel + pUpToe) * b : 0.0;
    final uMoment = inp.includeUplift ? (b * b / 6.0) * (pUpToe + 2.0 * pUpHeel) : 0.0;
    final effV = math.max((sumV * (1.0 - kv)) - uForce, 1.0);
    final totalMo = sumMo + uMoment;

    // Passive resistance & front river water pressure in front of toe
    final pPassive = inp.includePassive
        ? 0.5 * kp * inp.soilGamma * inp.passiveDepth * inp.passiveDepth
        : 0.0;
    final mrTotal =
        sumMr + pPassive * (inp.passiveDepth / 3.0) + pFrontWater * (hfw / 3.0);

    final fosOT = totalMo > 1e-6 ? mrTotal / totalMo : 99.9;
    final fosSlide = sumH > 1e-6
        ? (effV * inp.baseFrictionMu + pPassive + pFrontWater) / sumH
        : 99.9;

    // Eccentricity & Bearing pressure
    final xBar = ((mrTotal - totalMo) / effV).clamp(0.05 * b, 0.95 * b);
    final ecc = b * 0.5 - xBar;
    final withinThird = ecc.abs() <= b / 6.0;
    final bEff = math.max(3.0 * xBar, 0.1);
    double qToe;
    double qHeel;
    if (withinThird) {
      qToe = (effV / b) * (1.0 + 6.0 * ecc / b);
      qHeel = (effV / b) * (1.0 - 6.0 * ecc / b);
    } else {
      qToe = 2.0 * effV / bEff;
      qHeel = 0.0;
    }

    // Stem base design shear & moment (at y = tB0)
    final hwStem = math.max(hw - tB0, 0.0);
    final hfwStem = math.max(hfw - tB0, 0.0);
    final hwStemInSoil = hasEarth ? math.min(hwStem, hEarth) : 0.0;
    final hDryStemSoil = hasEarth ? math.max(hEarth - hwStemInSoil, 0.0) : 0.0;
    final pStemDrySoil = hasEarth ? 0.5 * ka * inp.soilGamma * hDryStemSoil * hDryStemSoil : 0.0;
    final pStemSubRect = hasEarth ? ka * inp.soilGamma * hDryStemSoil * hwStemInSoil : 0.0;
    final pStemSubTri = hasEarth ? 0.5 * ka * gammaSub * hwStemInSoil * hwStemInSoil : 0.0;
    final pStemQ = hasEarth ? ka * inp.surchargeQ * hEarth : 0.0;
    final pStemRearWater = 0.5 * gammaL * hwStem * hwStem;
    final pStemFrontWater = 0.5 * gammaL * hfwStem * hfwStem;
    final pStemDyn = (inp.includeSeismic && hasEarth)
        ? 0.5 * dKae * inp.soilGamma * hEarth * hEarth
        : 0.0;
    final pStemDynHydro =
        (inp.includeSeismic && inp.includeDynamicHydro && hwStem > 1e-4)
            ? (7.0 / 12.0) * kh * gammaL * hwStem * hwStem
            : 0.0;
    final vStemNet = (pStemDrySoil + pStemSubRect + pStemSubTri + pStemQ + pStemRearWater +
            pStemDyn + pStemDynHydro) -
        pStemFrontWater;
    final vStem = vStemNet.abs();
    final mCantSigned = pStemDrySoil * (hwStemInSoil + hDryStemSoil / 3.0) +
        pStemSubRect * (hwStemInSoil * 0.5) +
        pStemSubTri * (hwStemInSoil / 3.0) +
        pStemQ * (hEarth * 0.5) +
        pStemRearWater * (hwStem / 3.0) +
        pStemDyn * (0.6 * hEarth) +
        pStemDynHydro * (0.42 * hwStem) -
        pStemFrontWater * (hfwStem / 3.0);
    final mCant = mCantSigned.abs();
    final stemTensionFace = mCantSigned >= 0 ? 'Rear' : 'Front';

    // For counterfort walls, vertical slab spans horizontally between counterforts
    final pBaseIntensity =
        (hasEarth ? ka * (inp.soilGamma * hEarth + inp.surchargeQ) : 0.0) +
        gammaL * hwStem;
    final mCfSlab = (pBaseIntensity * inp.counterfortSpacing * inp.counterfortSpacing) / 12.0;
    final mCfRib = mCant * inp.counterfortSpacing;
    final stemMoment = inp.wallType == WallType.counterfort ? mCfSlab : mCant;

    // Optional RC Rebar Design (IS 456:2000 Limit State)
    WallRebarResult? rebarRes;
    if (inp.includeRebar) {
      final fck = inp.concreteFck.clamp(15.0, 60.0);
      final fy = inp.steelFy.clamp(250.0, 600.0);
      final coverMm = inp.clearCoverMm.clamp(20.0, 100.0);
      final lf = inp.loadFactor.clamp(1.0, 2.5);
      final mainDia = inp.mainBarDiaMm.clamp(8.0, 36.0);
      final distDia = inp.distBarDiaMm.clamp(6.0, 20.0);
      final minRatio = fy >= 415.0 ? 0.0012 : 0.0015;

      double bearingAt(double x) {
        if (withinThird) {
          return qToe + (qHeel - qToe) * (x / math.max(b, 1e-6));
        }
        return x <= bEff ? qToe * (1.0 - x / bEff) : 0.0;
      }

      double upliftAt(double x) =>
          inp.includeUplift ? pUpToe + (pUpHeel - pUpToe) * (x / math.max(b, 1e-6)) : 0.0;

      // Integrate toe cantilever moment at front face of stem (x = bToe)
      var mToe = 0.0;
      if (bToe > 1e-4) {
        const n = 20;
        final dx = bToe / n;
        for (var i = 0; i < n; i++) {
          final x = (i + 0.5) * dx;
          final dist = bToe - x;
          final tHere = (dist <= lToeConst || lToeVar <= 1e-6)
              ? tB0
              : tB0 - (tB0 - tToeTip) * ((dist - lToeConst) / lToeVar);
          final netUp = bearingAt(x) + upliftAt(x) - (tHere * inp.concreteGamma + hfwAboveToe * gammaL);
          mToe += netUp * dist * dx;
        }
      }
      mToe = math.max(mToe, 0.0);

      // Integrate heel cantilever moment at rear face of stem (x = xRearStem)
      var mHeel = 0.0;
      if (bHeel > 1e-4) {
        const n = 20;
        final dx = bHeel / n;
        final soilPerSqm = hasEarth
            ? hSoilDry * inp.soilGamma + hSoilSub * inp.soilGammaSat + inp.surchargeQ
            : 0.0;
        final liqPerSqm = hLiquidAboveSoil * gammaL;
        for (var i = 0; i < n; i++) {
          final x = xRearStem + (i + 0.5) * dx;
          final dist = x - xRearStem;
          final tHere = (dist <= lHeelConst || lHeelVar <= 1e-6)
              ? tB0
              : tB0 - (tB0 - tHeelTip) * ((dist - lHeelConst) / lHeelVar);
          final wedge = (hasEarth && beta > 1e-4) ? dist * math.tan(beta) * inp.soilGamma : 0.0;
          final down = soilPerSqm + liqPerSqm + wedge + tHere * inp.concreteGamma;
          final up = bearingAt(x) + upliftAt(x);
          mHeel += (down - up) * dist * dx;
        }
      }
      mHeel = math.max(mHeel, 0.0);

      final stemMain = _designFlexureStrip(
        name: inp.wallType == WallType.counterfort
            ? 'Stem Slab (Horiz.)'
            : 'Stem Main ($stemTensionFace)',
        serviceMomentKnM: stemMoment,
        loadFactor: lf,
        widthMm: 1000.0,
        overallDepthMm: tBot * 1000.0,
        coverMm: coverMm,
        fck: fck,
        fy: fy,
        barDiaMm: mainDia,
        minSteelRatio: minRatio,
      );

      final stemDist = _designDistributionStrip(
        name: 'Stem Dist. (Temp.)',
        overallDepthMm: tBot * 1000.0,
        coverMm: coverMm,
        barDiaMm: distDia,
        mainDiaMm: mainDia,
        minSteelRatio: minRatio,
      );

      final toeSlab = _designFlexureStrip(
        name: 'Toe Slab (Bottom)',
        serviceMomentKnM: mToe,
        loadFactor: lf,
        widthMm: 1000.0,
        overallDepthMm: tB0 * 1000.0,
        coverMm: coverMm,
        fck: fck,
        fy: fy,
        barDiaMm: mainDia,
        minSteelRatio: minRatio,
      );

      final heelSlab = _designFlexureStrip(
        name: 'Heel Slab (Top)',
        serviceMomentKnM: mHeel,
        loadFactor: lf,
        widthMm: 1000.0,
        overallDepthMm: tB0 * 1000.0,
        coverMm: coverMm,
        fck: fck,
        fy: fy,
        barDiaMm: mainDia,
        minSteelRatio: minRatio,
      );

      RebarZoneDesign? cfRib;
      if (inp.wallType == WallType.counterfort) {
        cfRib = _designFlexureStrip(
          name: 'Counterfort Rib',
          serviceMomentKnM: mCfRib,
          loadFactor: lf,
          widthMm: math.max(inp.counterfortThick * 1000.0, 150.0),
          overallDepthMm: math.max(bHeel * 1000.0, 300.0),
          coverMm: coverMm,
          fck: fck,
          fy: fy,
          barDiaMm: math.max(mainDia, 16.0),
          minSteelRatio: minRatio,
          isCountBased: true,
        );
      }

      // One-way shear check at stem base (IS 456 Table 19)
      final dStemMm = math.max(tBot * 1000.0 - coverMm - 0.5 * mainDia, 50.0);
      final tauV = (lf * vStem * 1000.0) / (1000.0 * dStemMm);
      final pt = (100.0 * stemMain.astProvMm2 / (1000.0 * dStemMm)).clamp(0.15, 3.0);
      final tauC = _shearCapacityMpa(fck, pt);
      final tauCMax = 0.62 * math.sqrt(fck);
      final shearOk = tauV <= math.min(tauC, tauCMax);

      rebarRes = WallRebarResult(
        stemMain: stemMain,
        stemDist: stemDist,
        toeSlab: toeSlab,
        heelSlab: heelSlab,
        counterfortRib: cfRib,
        tauVMpa: tauV,
        tauCMpa: tauC,
        shearOk: shearOk,
      );
    }

    final otReq = inp.includeSeismic ? 1.25 : 1.50;
    final slReq = inp.includeSeismic ? 1.15 : 1.50;
    final otOk = fosOT >= otReq;
    final slOk = fosSlide >= slReq;
    final brOk = qToe <= inp.allowableBearing;

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — ${inp.wallType.label.toUpperCase()} WALL (${inp.wallFunction.label.toUpperCase()})');
    sb.writeln('================================================================');
    sb.writeln('Geometry: Hs=${hs.toStringAsFixed(2)}m (top const ${hTopConst.toStringAsFixed(2)}m @ ${tTop.toStringAsFixed(2)}m → taper ${hVar.toStringAsFixed(2)}m → bot const ${hBotConst.toStringAsFixed(2)}m @ ${tBot.toStringAsFixed(2)}m)');
    sb.writeln('Levels: Earth H_e=${hEarth.toStringAsFixed(2)}m (above raft), Rear Liq/Water=${hw.toStringAsFixed(2)}m, Front River=${hfw.toStringAsFixed(2)}m (γ_L=${gammaL.toStringAsFixed(2)} kN/m³)');
    sb.writeln('Raft B=${b.toStringAsFixed(2)}m: Toe=${bToe.toStringAsFixed(2)}m (const ${lToeConst.toStringAsFixed(2)}m→${tToeTip.toStringAsFixed(2)}m), '
        'Heel=${bHeel.toStringAsFixed(2)}m (const ${lHeelConst.toStringAsFixed(2)}m→${tHeelTip.toStringAsFixed(2)}m), t0=${tB0.toStringAsFixed(2)}m');
    if (inp.wallType == WallType.counterfort) {
      sb.writeln('Counterfort: s_c=${inp.counterfortSpacing.toStringAsFixed(2)}m c/c, t_c=${inp.counterfortThick.toStringAsFixed(2)}m');
    }
    sb.writeln('Theory: ${inp.theory.label}   Ka=${ka.toStringAsFixed(3)}, Kp=${kp.toStringAsFixed(2)}, Kae=${kae.toStringAsFixed(3)} (kh=${kh.toStringAsFixed(2)}, kv=${kv.toStringAsFixed(2)})');
    sb.writeln();
    sb.writeln('1. FORCES (per m length)');
    sb.writeln('   ΣV (down, net uplift) = ${effV.toStringAsFixed(1)} kN/m   (Uplift U=${uForce.toStringAsFixed(1)} kN/m)');
    sb.writeln('   ΣH (driving)          = ${sumH.toStringAsFixed(1)} kN/m   (RearWat=${pWater.toStringAsFixed(1)}, DynHydro=${pDynHydro.toStringAsFixed(1)}, ΔPae=${pDyn.toStringAsFixed(1)}, Inertia=${fInertia.toStringAsFixed(1)})');
    sb.writeln('   Front River / Passive = P_fw=${pFrontWater.toStringAsFixed(1)} kN/m   |   Passive Pp=${pPassive.toStringAsFixed(1)} kN/m');
    sb.writeln();
    sb.writeln('2. STABILITY CHECKS');
    sb.writeln('   FOS Overturning = ${fosOT.toStringAsFixed(2)} (req ≥ ${otReq.toStringAsFixed(2)})  ${otOk ? 'PASS ✓' : 'FAIL'}');
    sb.writeln('   FOS Sliding     = ${fosSlide.toStringAsFixed(2)} (req ≥ ${slReq.toStringAsFixed(2)})  ${slOk ? 'PASS ✓' : 'FAIL'}');
    sb.writeln('   Eccentricity e  = ${ecc.toStringAsFixed(3)} m  (B/6 = ${(b / 6).toStringAsFixed(3)} m)  ${withinThird ? 'NO TENSION ✓' : 'CRACKED BASE'}');
    sb.writeln('   q_toe = ${qToe.toStringAsFixed(1)} kPa,  q_heel = ${qHeel.toStringAsFixed(1)} kPa  (allow ${inp.allowableBearing.toStringAsFixed(0)} kPa)  ${brOk ? 'PASS ✓' : 'EXCEEDS'}');
    sb.writeln();
    sb.writeln('3. STRUCTURAL DEMAND');
    sb.writeln('   Stem Base Shear V = ${vStem.toStringAsFixed(1)} kN/m   (Tension face: $stemTensionFace)');
    if (inp.wallType == WallType.counterfort) {
      sb.writeln('   Continuous Slab M = ${mCfSlab.toStringAsFixed(1)} kN·m/m   |   Counterfort Rib M = ${mCfRib.toStringAsFixed(1)} kN·m');
    } else {
      sb.writeln('   Cantilever Stem M = ${mCant.toStringAsFixed(1)} kN·m/m');
    }
    if (rebarRes != null) {
      sb.writeln();
      sb.writeln('4. RC REBAR SCHEDULE (IS 456:2000, M${inp.concreteFck.toStringAsFixed(0)} / Fe${inp.steelFy.toStringAsFixed(0)}, γf=${inp.loadFactor.toStringAsFixed(2)}, c=${inp.clearCoverMm.toStringAsFixed(0)}mm)');
      void writeZone(RebarZoneDesign z) {
        final unit = z.barCount > 0 ? 'mm²' : 'mm²/m';
        final status = z.sectionOk ? 'OK ✓' : 'INCREASE DEPTH';
        sb.writeln('   ${z.name.padRight(20)} : ${z.spec.padRight(14)} (Ast req=${z.astReqMm2.toStringAsFixed(0)}, prov=${z.astProvMm2.toStringAsFixed(0)} $unit)  $status');
      }
      writeZone(rebarRes.stemMain);
      writeZone(rebarRes.stemDist);
      writeZone(rebarRes.toeSlab);
      writeZone(rebarRes.heelSlab);
      if (rebarRes.counterfortRib != null) {
        writeZone(rebarRes.counterfortRib!);
      }
      sb.writeln('   Stem Base Shear Check: τv=${rebarRes.tauVMpa.toStringAsFixed(3)} MPa vs τc=${rebarRes.tauCMpa.toStringAsFixed(3)} MPa  ${rebarRes.shearOk ? 'PASS ✓' : 'SHEAR FAIL'}');
    }

    return RetainingWallResult(
      baseWidth: b,
      totalHeight: hTot,
      ka: ka,
      kp: kp,
      kae: kae,
      totalVertical: effV,
      totalHorizontal: sumH,
      passiveForce: pPassive,
      upliftForce: uForce,
      waterForce: pWater,
      dynamicHydroForce: pDynHydro,
      seismicInertia: fInertia,
      dynamicEarthInc: pDyn,
      resistingMoment: mrTotal,
      overturningMoment: totalMo,
      fosOverturning: fosOT,
      fosSliding: fosSlide,
      eccentricity: ecc,
      withinMiddleThird: withinThird,
      qToe: qToe,
      qHeel: qHeel,
      bearingOk: brOk,
      stemBaseMoment: stemMoment,
      stemBaseShear: vStem,
      counterfortMoment: mCfRib,
      overturningOk: otOk,
      slidingOk: slOk,
      rebar: rebarRes,
      reportText: sb.toString().trimRight(),
    );
  }

  static RebarZoneDesign _designFlexureStrip({
    required String name,
    required double serviceMomentKnM,
    required double loadFactor,
    required double widthMm,
    required double overallDepthMm,
    required double coverMm,
    required double fck,
    required double fy,
    required double barDiaMm,
    required double minSteelRatio,
    bool isCountBased = false,
  }) {
    final muKnM = math.max(serviceMomentKnM, 0.0) * loadFactor;
    final muNmm = muKnM * 1e6;
    final d = math.max(overallDepthMm - coverMm - 0.5 * barDiaMm, 50.0);
    final xuMaxOverD = fy >= 500.0 ? 0.46 : (fy >= 415.0 ? 0.48 : 0.53);
    final muLim = 0.36 * fck * widthMm * d * d * xuMaxOverD * (1.0 - 0.42 * xuMaxOverD);
    var sectionOk = muNmm <= muLim;

    double astCalc;
    if (muNmm <= muLim) {
      final disc = math.max(1.0 - (4.6 * muNmm) / (fck * widthMm * d * d), 0.0);
      astCalc = (0.5 * fck / fy) * (1.0 - math.sqrt(disc)) * widthMm * d;
    } else {
      final discLim = math.max(1.0 - (4.6 * muLim) / (fck * widthMm * d * d), 0.0);
      final astLim = (0.5 * fck / fy) * (1.0 - math.sqrt(discLim)) * widthMm * d;
      astCalc = astLim + (muNmm - muLim) / (0.87 * fy * 0.8 * d);
    }

    final astMin = isCountBased
        ? (0.85 / fy) * widthMm * d
        : minSteelRatio * widthMm * overallDepthMm;
    final astReq = math.max(astCalc, astMin);
    final aBar = math.pi * barDiaMm * barDiaMm / 4.0;

    if (isCountBased) {
      final count = math.max((astReq / aBar).ceil(), 2);
      return RebarZoneDesign(
        name: name,
        factoredMoment: muKnM,
        effectiveDepthMm: d,
        astReqMm2: astReq,
        astProvMm2: count * aBar,
        barDiaMm: barDiaMm,
        spacingMm: 0,
        barCount: count,
        sectionOk: sectionOk,
      );
    }

    final maxSpacing = math.min((3.0 * d).floor(), 300);
    final rawSpacing = astReq > 1e-6 ? (1000.0 * aBar / astReq).floor() : maxSpacing;
    var spacing = (math.min(rawSpacing, maxSpacing) ~/ 5) * 5;
    if (spacing < 50) spacing = 50;
    final astProv = 1000.0 * aBar / spacing;
    if (astProv + 1e-6 < astReq) sectionOk = false;

    return RebarZoneDesign(
      name: name,
      factoredMoment: muKnM,
      effectiveDepthMm: d,
      astReqMm2: astReq,
      astProvMm2: astProv,
      barDiaMm: barDiaMm,
      spacingMm: spacing,
      barCount: 0,
      sectionOk: sectionOk,
    );
  }

  static RebarZoneDesign _designDistributionStrip({
    required String name,
    required double overallDepthMm,
    required double coverMm,
    required double barDiaMm,
    required double mainDiaMm,
    required double minSteelRatio,
  }) {
    final d = math.max(overallDepthMm - coverMm - mainDiaMm - 0.5 * barDiaMm, 50.0);
    final astReq = minSteelRatio * 1000.0 * overallDepthMm;
    final aBar = math.pi * barDiaMm * barDiaMm / 4.0;
    final maxSpacing = math.min((5.0 * d).floor(), 300);
    final rawSpacing = astReq > 1e-6 ? (1000.0 * aBar / astReq).floor() : maxSpacing;
    var spacing = (math.min(rawSpacing, maxSpacing) ~/ 5) * 5;
    if (spacing < 50) spacing = 50;
    final astProv = 1000.0 * aBar / spacing;
    return RebarZoneDesign(
      name: name,
      factoredMoment: 0.0,
      effectiveDepthMm: d,
      astReqMm2: astReq,
      astProvMm2: astProv,
      barDiaMm: barDiaMm,
      spacingMm: spacing,
      barCount: 0,
      sectionOk: astProv + 1e-6 >= astReq,
    );
  }

  /// IS 456:2000 Table 19 concrete design shear strength τ_c (MPa).
  static double _shearCapacityMpa(double fck, double ptPercent) {
    final pt = ptPercent.clamp(0.15, 3.0);
    final beta = math.max((0.8 * fck) / (6.89 * pt), 1.0);
    return (0.85 * math.sqrt(0.8 * fck) * (math.sqrt(1.0 + 5.0 * beta) - 1.0)) /
        (6.0 * beta);
  }

  static GravityDamResult solveGravityDam(GravityDamInput inp) {
    final h = math.max(inp.height, 1.0);
    final bc = math.max(inp.crestWidth, 0.5);
    final hUConst = inp.upstreamConstHeight.clamp(0.0, h);
    final hDConst = inp.downstreamConstHeight.clamp(0.0, h);
    final hUVar = h - hUConst;
    final hDVar = h - hDConst;
    final uProj = hUVar * math.max(inp.upstreamBatter, 0.0);
    final dProj = hDVar * math.max(inp.downstreamBatter, 0.0);
    final b = uProj + bc + dProj;

    final hw = inp.waterDepth.clamp(0.0, h);
    final ht = inp.tailwaterDepth.clamp(0.0, h * 0.8);
    final kh = inp.includeSeismic ? inp.kh.clamp(0.0, 0.45) : 0.0;
    final kv = inp.includeSeismic ? inp.kv.clamp(-0.2, 0.3) : 0.0;

    // Self-weight parts (x measured from TOE = B, so xFromToe = b - xFromHeel)
    var wTotal = 0.0;
    var mrTotal = 0.0;
    var mConcY = 0.0;

    void addW(double w, double xFromHeel, double y) {
      wTotal += w;
      mrTotal += w * (b - xFromHeel);
      mConcY += w * y;
    }

    // Center rectangular monolith under crest
    addW(bc * h * inp.concreteGamma, uProj + 0.5 * bc, 0.5 * h);
    // Upstream batter triangle
    if (uProj > 1e-6) {
      addW(0.5 * uProj * hUVar * inp.concreteGamma, (2.0 / 3.0) * uProj, hUVar / 3.0);
      // Weight of water resting on upstream battered face
      final hwOnBatter = math.min(hw, hUVar);
      if (hwOnBatter > 1e-4) {
        final wWatRect = uProj * math.max(hw - hUVar, 0.0) * _gammaW;
        mrTotal += wWatRect * (b - 0.5 * uProj);
        wTotal += wWatRect;
        final wWatTri = 0.5 * uProj * hUVar * _gammaW * (hwOnBatter / hUVar);
        mrTotal += wWatTri * (b - uProj / 3.0);
        wTotal += wWatTri;
      }
    }
    // Downstream batter triangle
    if (dProj > 1e-6) {
      addW(
        0.5 * dProj * hDVar * inp.concreteGamma,
        uProj + bc + dProj / 3.0,
        hDVar / 3.0,
      );
    }

    // Hydrostatic pressures
    final pHydro = 0.5 * _gammaW * hw * hw;
    final pTail = 0.5 * _gammaW * ht * ht;
    final pSilt = 0.5 * inp.siltGammaSub * inp.siltDepth * inp.siltDepth;
    final pWave = inp.includeWave ? 2.0 * _gammaW * inp.waveHeight * inp.waveHeight : 0.0;
    final yWave = math.min(hw + 0.375 * inp.waveHeight, h);

    // Seismic forces: dam inertia + Westergaard/Zanger hydrodynamic pressure
    final fSeisBody = inp.includeSeismic ? kh * wTotal : 0.0;
    final yBody = wTotal > 1e-6 ? mConcY / wTotal : h / 3.0;
    // Zanger / IS 1893 upstream face inclination factor Cm = 0.735 * (1 - θu/90°)
    final thetaUDeg = hUVar > 1e-6 ? _deg(math.atan(uProj / hUVar)) : 0.0;
    final cm = 0.735 * (1.0 - (thetaUDeg / 90.0)).clamp(0.25, 1.0);
    final pWestergaard = (inp.includeSeismic && inp.includeDynamicHydro)
        ? 0.726 * cm * kh * _gammaW * hw * hw
        : 0.0;

    // Uplift force & moment about toe (IS 6512 gallery reduction)
    var uForce = 0.0;
    var uMo = 0.0;
    if (inp.includeUplift && hw > 1e-4) {
      final pHeel = _gammaW * hw;
      final pToe = _gammaW * ht;
      if (inp.hasDrainageGallery && inp.galleryOffsetFromHeel > 0.1 && inp.galleryOffsetFromHeel < b - 0.5) {
        final xg = inp.galleryOffsetFromHeel;
        final pg = pToe + (1.0 - inp.drainReduction) * (pHeel - pToe);
        final u1 = 0.5 * (pHeel + pg) * xg;
        final x1 = xg * (pHeel + 2.0 * pg) / math.max(3.0 * (pHeel + pg), 1e-6);
        final l2 = b - xg;
        final u2 = 0.5 * (pg + pToe) * l2;
        final x2 = xg + l2 * (pg + 2.0 * pToe) / math.max(3.0 * (pg + pToe), 1e-6);
        uForce = u1 + u2;
        uMo = u1 * (b - x1) + u2 * (b - x2);
      } else {
        uForce = 0.5 * (pHeel + pToe) * b;
        final xBarU = b * (pHeel + 2.0 * pToe) / math.max(3.0 * (pHeel + pToe), 1e-6);
        uMo = uForce * (b - xBarU);
      }
    }

    final netV = math.max(wTotal * (1.0 - kv) - uForce, 1.0);
    final netH = math.max(pHydro + pSilt + pWave + fSeisBody + pWestergaard - pTail, 0.0);

    final mrAll = mrTotal + pTail * (ht / 3.0);
    final moAll = pHydro * (hw / 3.0) +
        pSilt * (inp.siltDepth / 3.0) +
        pWave * yWave +
        fSeisBody * yBody +
        pWestergaard * (0.412 * hw) +
        uMo;

    final fosOT = moAll > 1e-6 ? mrAll / moAll : 99.9;
    final fosSlide = netH > 1e-6 ? (netV * inp.baseFrictionMu) / netH : 99.9;
    final sff = netH > 1e-6 ? (netV * inp.baseFrictionMu + inp.cohesionC * b) / netH : 99.9;

    final xFromToe = (mrAll - moAll) / netV;
    final ecc = b * 0.5 - xFromToe; // + toward toe
    final withinThird = ecc.abs() <= b / 6.0;
    final sigmaToe = (netV / b) * (1.0 + 6.0 * ecc / b);
    final sigmaHeel = (netV / b) * (1.0 - 6.0 * ecc / b);
    final tanAlpha = hDVar > 1e-6 ? dProj / hDVar : 0.0;
    final sigma1Toe = sigmaToe * (1.0 + tanAlpha * tanAlpha);

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — CONCRETE GRAVITY DAM MONOLITH ANALYSIS');
    sb.writeln('================================================================');
    sb.writeln('H=${h.toStringAsFixed(1)}m, bc=${bc.toStringAsFixed(1)}m, B=${b.toStringAsFixed(2)}m '
        '(U/S const ${hUConst.toStringAsFixed(1)}m, batter ${inp.upstreamBatter}:1 | D/S const ${hDConst.toStringAsFixed(1)}m, batter ${inp.downstreamBatter}:1)');
    sb.writeln('Water hw=${hw.toStringAsFixed(1)}m, Tail ht=${ht.toStringAsFixed(1)}m, Seismic kh=${kh.toStringAsFixed(2)}, kv=${kv.toStringAsFixed(2)}');
    sb.writeln();
    sb.writeln('1. FORCES (per m monolith)');
    sb.writeln('   Self-Weight W        = ${wTotal.toStringAsFixed(0)} kN/m');
    sb.writeln('   Uplift U             = ${uForce.toStringAsFixed(0)} kN/m  (${inp.hasDrainageGallery ? 'w/ drainage gallery' : 'full triangular'})');
    sb.writeln('   Hydrostatic P_h / P_t= ${pHydro.toStringAsFixed(0)} / ${pTail.toStringAsFixed(0)} kN/m');
    sb.writeln('   Silt / Wave          = ${pSilt.toStringAsFixed(0)} / ${pWave.toStringAsFixed(0)} kN/m');
    sb.writeln('   Seismic Body/DynHydro= ${fSeisBody.toStringAsFixed(0)} / ${pWestergaard.toStringAsFixed(0)} kN/m (Cm=${cm.toStringAsFixed(3)})');
    sb.writeln();
    sb.writeln('2. STABILITY & STRESS CHECKS');
    sb.writeln('   FOS Overturning  = ${fosOT.toStringAsFixed(2)}');
    sb.writeln('   FOS Sliding      = ${fosSlide.toStringAsFixed(2)}   |   SFF (w/ c) = ${sff.toStringAsFixed(2)}');
    sb.writeln('   Eccentricity e   = ${ecc.toStringAsFixed(2)} m  (B/6=${(b / 6).toStringAsFixed(2)} m)  ${withinThird ? 'NO TENSION ✓' : 'TENSION AT HEEL'}');
    sb.writeln('   σ_toe = ${sigmaToe.toStringAsFixed(1)} kPa,  σ_heel = ${sigmaHeel.toStringAsFixed(1)} kPa');
    sb.writeln('   Principal Toe σ₁ = ${sigma1Toe.toStringAsFixed(1)} kPa (allow ${inp.allowableBearing.toStringAsFixed(0)} kPa)');

    return GravityDamResult(
      baseWidth: b,
      selfWeight: wTotal,
      hydrostaticUpstream: pHydro,
      hydrostaticTail: pTail,
      upliftForce: uForce,
      siltForce: pSilt,
      waveForce: pWave,
      seismicBodyInertia: fSeisBody,
      westergaardForce: pWestergaard,
      zangerCm: cm,
      netVertical: netV,
      netHorizontal: netH,
      resistingMoment: mrAll,
      overturningMoment: moAll,
      fosOverturning: fosOT,
      fosSliding: fosSlide,
      shearFrictionFactor: sff,
      eccentricity: ecc,
      withinMiddleThird: withinThird,
      sigmaToe: sigmaToe,
      sigmaHeel: sigmaHeel,
      principalToeStress: sigma1Toe,
      noTensionOk: sigmaHeel >= 0,
      reportText: sb.toString().trimRight(),
    );
  }

  static EarthDamResult solveEarthDam(EarthDamInput inp) {
    final h = math.max(inp.height, 1.0);
    final hw = inp.waterDepth.clamp(0.1, h);
    final mu = math.max(inp.upstreamSlope, 0.5);
    final md = math.max(inp.downstreamSlope, 0.5);
    final b = mu * h + inp.crestWidth + md * h;
    final area = 0.5 * (inp.crestWidth + b) * h;
    final weight = area * inp.gammaDry;

    // Casagrande basic parabola focus s = sqrt(d² + hw²) - d
    final dCas = b - 0.7 * mu * hw;
    final sFocus = math.max(math.sqrt(dCas * dCas + hw * hw) - dCas, 0.05);
    final qSeep = inp.permeabilityK * sFocus; // m³/s per m width

    // Pseudo-static infinite-slope / wedge stability check with seismic kh
    final kh = inp.includeSeismic ? inp.kh.clamp(0.0, 0.45) : 0.0;
    final seisAng = math.atan(kh);
    final phi = _rad(inp.phiDeg.clamp(5.0, 48.0));

    // Zanger dynamic hydrodynamic load on sloping upstream face
    final thetaUDeg = _deg(math.atan(mu)); // inclination from vertical
    final cmEarth = 0.735 * (1.0 - (thetaUDeg / 90.0)).clamp(0.15, 1.0);
    final pDynHydro = (inp.includeSeismic && inp.includeDynamicHydro)
        ? 0.726 * cmEarth * kh * _gammaW * hw * hw
        : 0.0;

    // Downstream steady seepage (approximate pore pressure ratio ru ~ 0.25)
    final betaD = math.atan(1.0 / md);
    const ruD = 0.25;
    final effNormD = math.cos(betaD) - kh * math.sin(betaD) - ruD / math.cos(betaD);
    final drvD = math.sin(betaD) + kh * math.cos(betaD);
    final zRef = 0.35 * h;
    final fosDs = ((inp.cohesionC / (inp.gammaSat * zRef)) + math.max(effNormD, 0.05) * math.tan(phi)) /
        math.max(drvD, 0.05);

    // Upstream rapid drawdown (buoyant driving, reduced effective normal)
    final betaU = math.atan(1.0 / mu);
    final ruU = 0.45 * (hw / h);
    final effNormU = math.cos(betaU) - kh * math.sin(betaU) - ruU / math.cos(betaU);
    final drvU = math.sin(betaU) + kh * math.cos(betaU);
    final fosUs = ((inp.cohesionC / (inp.gammaSat * zRef)) + math.max(effNormU, 0.05) * math.tan(phi)) /
        math.max(drvU, 0.05);

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — EARTH / EMBANKMENT DAM ANALYSIS');
    sb.writeln('================================================================');
    sb.writeln('H=${h.toStringAsFixed(1)}m, Crest=${inp.crestWidth.toStringAsFixed(1)}m, B=${b.toStringAsFixed(1)}m '
        '(U/S $mu:1, D/S $md:1)');
    sb.writeln('Water hw=${hw.toStringAsFixed(1)}m, k=${inp.permeabilityK.toStringAsExponential(2)} m/s, Seismic kh=${kh.toStringAsFixed(2)}');
    sb.writeln();
    sb.writeln('1. CASAGRANDE SEEPAGE & DYNAMIC HYDRODYNAMIC LOAD');
    sb.writeln('   Basic parabola focus s = ${sFocus.toStringAsFixed(3)} m');
    sb.writeln('   Seepage q = k · s      = ${qSeep.toStringAsExponential(3)} m³/s/m (${(qSeep * 86400).toStringAsFixed(3)} m³/day/m)');
    sb.writeln('   Dynamic Hydro P_hd     = ${pDynHydro.toStringAsFixed(1)} kN/m (Zanger Cm=${cmEarth.toStringAsFixed(3)})');
    sb.writeln();
    sb.writeln('2. PSEUDO-STATIC SLOPE STABILITY (Seismic θs = ${_deg(seisAng).toStringAsFixed(1)}°)');
    sb.writeln('   Downstream (steady seepage) : FOS = ${fosDs.toStringAsFixed(2)}');
    sb.writeln('   Upstream (rapid drawdown)   : FOS = ${fosUs.toStringAsFixed(2)}');

    return EarthDamResult(
      baseWidth: b,
      seepagePerMeter: qSeep,
      phreaticFocusS: sFocus,
      areaPerMeter: area,
      weightPerMeter: weight,
      dynamicHydroForce: pDynHydro,
      fosDownstreamSeepage: fosDs,
      fosUpstreamRapidDrawdown: fosUs,
      seismicSlopeAngleDeg: _deg(seisAng),
      reportText: sb.toString().trimRight(),
    );
  }

  static ArchDamResult solveArchDam(ArchDamInput inp) {
    final h = math.max(inp.height, 2.0);
    final chord = math.max(inp.crestChord, 5.0);
    final angRad = _rad(inp.centralAngleDeg.clamp(40.0, 165.0));
    final halfAng = 0.5 * angRad;
    final ru = chord / (2.0 * math.sin(halfAng)); // extrados radius (horizontal)
    final tCrest = math.max(inp.crestThick, 0.5);
    final tBase = math.max(inp.baseThick, tCrest);
    final hTopConst = inp.constTopHeight.clamp(0.0, h);
    final hBotConst = inp.constBottomHeight.clamp(0.0, math.max(h - hTopConst, 0.0));
    final hVar = math.max(h - hTopConst - hBotConst, 0.0);
    final abutFactor = inp.abutmentThickFactor.clamp(1.0, 2.5);
    final tBaseAbut = tBase * abutFactor;
    final rd = math.max(ru - tBase, 0.5);
    final arcLen = ru * angRad;

    final isDouble = inp.profileType == ArchDamProfileType.doubleCurvature;
    final bulge = isDouble ? math.max(inp.verticalBulge, 0.0) : 0.0;
    final lean = isDouble ? inp.crestOverhang : 0.0;
    final rv = (isDouble && bulge > 0.05)
        ? (h * h + 4.0 * bulge * bulge) / (8.0 * bulge)
        : double.infinity;

    // Generate 13 vertical crown cantilever stations (z = 0 at base to z = H at crest)
    final profile = <ArchVerticalStation>[];
    var concArea = 0.0;
    var concMomentAboutBaseMid = 0.0;
    const nSeg = 12;
    final dz = h / nSeg;
    double thickAt(double z) {
      if (z <= hBotConst) return tBase;
      if (z >= h - hTopConst) return tCrest;
      if (hVar <= 1e-6) return tBase;
      final frac = (z - hBotConst) / hVar; // 0 at bottom taper -> 1 at top taper
      // Smooth non-uniform parabolic flare toward base for arch dams
      return tBase - (tBase - tCrest) * (isDouble ? math.pow(frac, 0.80).toDouble() : frac);
    }

    for (var i = 0; i <= nSeg; i++) {
      final z = i * dz;
      final u = z / h;
      final t = thickAt(z);
      final xc = isDouble
          ? 0.5 * tBase + lean * u - 4.0 * bulge * u * (1.0 - u)
          : 0.5 * t;
      final xUs = xc - 0.5 * t;
      final xDs = xc + 0.5 * t;
      profile.add(
        ArchVerticalStation(
          z: z,
          xUpstream: xUs,
          xCenter: xc,
          xDownstream: xDs,
          thickness: t,
          abutmentThickness: t * abutFactor,
        ),
      );
      if (i > 0) {
        final prev = profile[i - 1];
        final sliceArea = 0.5 * (prev.thickness + t) * dz;
        final sliceXc = 0.5 * (prev.xCenter + xc);
        concArea += sliceArea;
        concMomentAboutBaseMid += sliceArea * (sliceXc - 0.5 * tBase);
      }
    }

    final hw = inp.waterDepth.clamp(0.1, h);
    final pHydro = _gammaW * hw; // kPa at base
    // Slight Zanger inclination factor for curved upstream face
    final slopeAngleMid = (isDouble && bulge > 0.05)
        ? _deg(math.atan((2.0 * bulge) / math.max(h, 1.0)))
        : 0.0;
    final cmFactor = (1.0 - slopeAngleMid / 90.0).clamp(0.55, 1.0);
    final pSeis = (inp.includeSeismic && inp.includeDynamicHydro)
        ? (0.875 * cmFactor * inp.kh.clamp(0.0, 0.45) * _gammaW * hw)
        : 0.0;
    final pTotal = pHydro + pSeis;
    final archShare = inp.archShareFactor.clamp(0.1, 1.0);

    // Double-curvature dome share between horizontal arch (1/Ru) & vertical arch (1/Rv)
    final curvH = 1.0 / math.max(ru, 1.0);
    final curvV = rv.isFinite ? 1.0 / math.max(rv, 1.0) : 0.0;
    final hDomeFrac = curvH / (curvH + curvV);
    final pArch = pTotal * archShare * hDomeFrac;
    final pVertArch = pTotal * archShare * (1.0 - hDomeFrac);

    // Thin cylinder hoop stress at crown (kPa -> MPa)
    final sigmaThin = (pArch * ru) / (tBase * 1000.0);
    // Thick cylinder (Lamé) max compressive hoop stress at crown intrados
    final sigmaThick = (pArch * (2.0 * ru * ru) / math.max(ru * ru - rd * rd, 1e-4)) / 1000.0;
    // Vertical meridional arch stress (double curvature dome)
    final sigmaVertArch = rv.isFinite ? (pVertArch * rv) / (tBase * 1000.0) : 0.0;
    // Non-uniform abutment hoop stress (reduced by thickening factor t_abut / t_crown)
    final sigmaAbut = (pArch * ru) / (tBaseAbut * 1000.0);

    // Vertical crown cantilever gravity-arch base stress check
    final cantShare = 1.0 - archShare;
    final wSelf = concArea * inp.concreteGamma; // kN/m
    final mWaterCant = cantShare * ((1.0 / 6.0) * _gammaW * hw * hw * hw +
        0.42 * (pSeis * hw * 0.7) * hw);
    final mOverhang = wSelf * (concArea > 1e-6 ? concMomentAboutBaseMid / concArea : 0.0);
    final mNetBase = mWaterCant - mOverhang; // + pushes downstream (tension heel, comp toe)
    final zSec = (tBase * tBase) / 6.0;
    final sigmaAxial = wSelf / tBase;
    final sigmaCantHeel = (sigmaAxial - mNetBase / zSec) / 1000.0; // MPa (+ comp)
    final sigmaCantToe = (sigmaAxial + mNetBase / zSec) / 1000.0; // MPa (+ comp)

    final sigmaAllow = 0.35 * inp.concreteStrengthFc;
    final tReq = (pArch * ru) / math.max(sigmaAllow * 1000.0, 1.0);
    final thrust = pArch * ru; // kN/m vertical slice at base

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — ${inp.profileType.label.toUpperCase()}');
    sb.writeln('================================================================');
    sb.writeln('H=${h.toStringAsFixed(1)}m, Chord Lc=${chord.toStringAsFixed(1)}m, 2θc=${inp.centralAngleDeg.toStringAsFixed(0)}°, Arc=${arcLen.toStringAsFixed(1)}m');
    sb.writeln('Vertical Crown: t_crest=${tCrest.toStringAsFixed(2)}m (const top ${hTopConst.toStringAsFixed(1)}m) → t_base=${tBase.toStringAsFixed(2)}m (const bot ${hBotConst.toStringAsFixed(1)}m)');
    sb.writeln('Non-Uniform Plan: Abutment Factor = ${abutFactor.toStringAsFixed(2)}× (t_abut base = ${tBaseAbut.toStringAsFixed(2)} m)');
    sb.writeln('Radii: Ru=${ru.toStringAsFixed(2)}m (horiz.), Rd=${rd.toStringAsFixed(2)}m, Rv=${rv.isFinite ? '${rv.toStringAsFixed(2)}m (f=${bulge.toStringAsFixed(1)}m, lean=${lean.toStringAsFixed(1)}m)' : '∞ (vertical)'}');
    sb.writeln();
    sb.writeln('1. BASE HYDROSTATIC + SEISMIC PRESSURE (Arch Share ${(archShare * 100).round()}%)');
    sb.writeln('   p_hydro = ${pHydro.toStringAsFixed(1)} kPa   |   p_Westergaard = ${pSeis.toStringAsFixed(1)} kPa (Cm=${cmFactor.toStringAsFixed(2)})');
    sb.writeln('   p_arch(horiz) = ${pArch.toStringAsFixed(1)} kPa   |   p_dome(vert) = ${pVertArch.toStringAsFixed(1)} kPa');
    sb.writeln();
    sb.writeln('2. ARCH, DOME & NON-UNIFORM ABUTMENT STRESS');
    sb.writeln('   Crown Thin σ_h       = ${sigmaThin.toStringAsFixed(2)} MPa');
    sb.writeln('   Crown Lamé σ_max     = ${sigmaThick.toStringAsFixed(2)} MPa  (allow ${sigmaAllow.toStringAsFixed(2)} MPa)  ${sigmaThick <= sigmaAllow ? 'PASS ✓' : 'EXCEEDS'}');
    sb.writeln('   Vertical Arch σ_v    = ${sigmaVertArch.toStringAsFixed(2)} MPa');
    sb.writeln('   Abutment σ_abut      = ${sigmaAbut.toStringAsFixed(2)} MPa  (at t=${tBaseAbut.toStringAsFixed(2)} m)');
    sb.writeln('   Min req. crown t     = ${tReq.toStringAsFixed(2)} m   (provided ${tBase.toStringAsFixed(2)} m)');
    sb.writeln('   Abutment Thrust T    = ${thrust.toStringAsFixed(0)} kN/m height');
    sb.writeln();
    sb.writeln('3. CROWN CANTILEVER BASE CHECK (${((1 - archShare) * 100).round()}% Cantilever Share)');
    sb.writeln('   σ_heel (U/S) = ${sigmaCantHeel.toStringAsFixed(2)} MPa   |   σ_toe (D/S) = ${sigmaCantToe.toStringAsFixed(2)} MPa');

    return ArchDamResult(
      extradosRadius: ru,
      intradosBaseRadius: rd,
      verticalRadius: rv,
      baseHydroPressure: pHydro,
      seismicDynamicPressure: pSeis,
      totalBasePressure: pArch,
      thinHoopStressMpa: sigmaThin,
      thickHoopStressMpa: sigmaThick,
      verticalArchStressMpa: sigmaVertArch,
      abutmentStressMpa: sigmaAbut,
      cantileverHeelStressMpa: sigmaCantHeel,
      cantileverToeStressMpa: sigmaCantToe,
      baseAbutmentThick: tBaseAbut,
      allowableStressMpa: sigmaAllow,
      requiredMinThick: tReq,
      abutmentThrustPerMeter: thrust,
      stressOk: sigmaThick <= sigmaAllow,
      arcLengthCrest: arcLen,
      verticalProfile: profile,
      reportText: sb.toString().trimRight(),
    );
  }
}

/// Export helper for gravity acceleration used by tests.
double get gravityAccel => _g;
