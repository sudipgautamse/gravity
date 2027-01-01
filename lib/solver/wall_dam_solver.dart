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

class RetainingWallInput {
  const RetainingWallInput({
    this.wallType = WallType.cantilever,
    this.theory = EarthPressureTheory.rankine,
    // Stem geometry (constant thickness from top down for stemConstHeight, then linear taper)
    this.stemHeight = 5.0, // m (above top of base raft)
    this.stemTopThick = 0.30, // m
    this.stemBaseThick = 0.60, // m
    this.stemConstHeight = 1.50, // m (0 = full linear taper; ==stemHeight = uniform)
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
    this.concreteGamma = 24.0, // kN/m³
    this.phiDeg = 32.0, // friction angle (°)
    this.deltaDeg = 18.0, // wall friction angle (°) for Coulomb
    this.backfillSlopeDeg = 0.0, // β (°)
    this.baseFrictionMu = 0.55, // μ
    this.surchargeQ = 10.0, // kPa
    this.waterTableHeight = 0.0, // m above base raft bottom (0 = dry)
    this.passiveDepth = 0.80, // m embedment in front of toe
    this.includePassive = false,
    this.includeUplift = true,
    this.allowableBearing = 220.0, // kPa
    // Seismic base shear coefficients
    this.kh = 0.12, // horizontal seismic coefficient (base shear coeff)
    this.kv = 0.04, // vertical seismic coefficient
    this.includeSeismic = true,
    this.includeDynamicHydro = true, // Westergaard dynamic hydrodynamic pressure
  });

  final WallType wallType;
  final EarthPressureTheory theory;
  final double stemHeight;
  final double stemTopThick;
  final double stemBaseThick;
  final double stemConstHeight;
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
  final double concreteGamma;
  final double phiDeg;
  final double deltaDeg;
  final double backfillSlopeDeg;
  final double baseFrictionMu;
  final double surchargeQ;
  final double waterTableHeight;
  final double passiveDepth;
  final bool includePassive;
  final bool includeUplift;
  final double allowableBearing;
  final double kh;
  final double kv;
  final bool includeSeismic;
  final bool includeDynamicHydro;

  double get baseWidth => toeProjection + stemBaseThick + heelProjection;
  double get totalHeight => stemHeight + raftStemThick;

  RetainingWallInput copyWith({
    WallType? wallType,
    EarthPressureTheory? theory,
    double? stemHeight,
    double? stemTopThick,
    double? stemBaseThick,
    double? stemConstHeight,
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
    double? concreteGamma,
    double? phiDeg,
    double? deltaDeg,
    double? backfillSlopeDeg,
    double? baseFrictionMu,
    double? surchargeQ,
    double? waterTableHeight,
    double? passiveDepth,
    bool? includePassive,
    bool? includeUplift,
    double? allowableBearing,
    double? kh,
    double? kv,
    bool? includeSeismic,
    bool? includeDynamicHydro,
  }) =>
      RetainingWallInput(
        wallType: wallType ?? this.wallType,
        theory: theory ?? this.theory,
        stemHeight: stemHeight ?? this.stemHeight,
        stemTopThick: stemTopThick ?? this.stemTopThick,
        stemBaseThick: stemBaseThick ?? this.stemBaseThick,
        stemConstHeight: stemConstHeight ?? this.stemConstHeight,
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
        concreteGamma: concreteGamma ?? this.concreteGamma,
        phiDeg: phiDeg ?? this.phiDeg,
        deltaDeg: deltaDeg ?? this.deltaDeg,
        backfillSlopeDeg: backfillSlopeDeg ?? this.backfillSlopeDeg,
        baseFrictionMu: baseFrictionMu ?? this.baseFrictionMu,
        surchargeQ: surchargeQ ?? this.surchargeQ,
        waterTableHeight: waterTableHeight ?? this.waterTableHeight,
        passiveDepth: passiveDepth ?? this.passiveDepth,
        includePassive: includePassive ?? this.includePassive,
        includeUplift: includeUplift ?? this.includeUplift,
        allowableBearing: allowableBearing ?? this.allowableBearing,
        kh: kh ?? this.kh,
        kv: kv ?? this.kv,
        includeSeismic: includeSeismic ?? this.includeSeismic,
        includeDynamicHydro: includeDynamicHydro ?? this.includeDynamicHydro,
      );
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

class ArchDamInput {
  const ArchDamInput({
    this.height = 45.0,
    this.crestChord = 80.0, // canyon width at crest (m)
    this.centralAngleDeg = 120.0, // 2θc (deg), optimal ~110°-135°
    this.crestThick = 3.0,
    this.constTopHeight = 12.0, // constant thickness top zone
    this.baseThick = 11.0,
    this.waterDepth = 42.0,
    this.concreteGamma = 24.0,
    this.concreteStrengthFc = 35.0, // MPa
    this.kh = 0.15, // seismic base shear coefficient
    this.includeSeismic = true,
    this.includeDynamicHydro = true, // Westergaard dynamic pressure
    this.archShareFactor = 0.70, // fraction of water load taken by arch action
  });

  final double height;
  final double crestChord;
  final double centralAngleDeg;
  final double crestThick;
  final double constTopHeight;
  final double baseThick;
  final double waterDepth;
  final double concreteGamma;
  final double concreteStrengthFc;
  final double kh;
  final bool includeSeismic;
  final bool includeDynamicHydro;
  final double archShareFactor;

  ArchDamInput copyWith({
    double? height,
    double? crestChord,
    double? centralAngleDeg,
    double? crestThick,
    double? constTopHeight,
    double? baseThick,
    double? waterDepth,
    double? concreteGamma,
    double? concreteStrengthFc,
    double? kh,
    bool? includeSeismic,
    bool? includeDynamicHydro,
    double? archShareFactor,
  }) =>
      ArchDamInput(
        height: height ?? this.height,
        crestChord: crestChord ?? this.crestChord,
        centralAngleDeg: centralAngleDeg ?? this.centralAngleDeg,
        crestThick: crestThick ?? this.crestThick,
        constTopHeight: constTopHeight ?? this.constTopHeight,
        baseThick: baseThick ?? this.baseThick,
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
    required this.baseHydroPressure, // p (kPa)
    required this.seismicDynamicPressure, // p_hd (kPa)
    required this.totalBasePressure, // kPa (arch share)
    required this.thinHoopStressMpa, // MPa
    required this.thickHoopStressMpa, // Lamé max compression (MPa)
    required this.allowableStressMpa, // ~0.35 * f'c
    required this.requiredMinThick, // m (thin cylinder check)
    required this.abutmentThrustPerMeter, // kN/m vertical height at base
    required this.stressOk,
    required this.arcLengthCrest, // m
    required this.reportText,
  });

  final double extradosRadius;
  final double intradosBaseRadius;
  final double baseHydroPressure;
  final double seismicDynamicPressure;
  final double totalBasePressure;
  final double thinHoopStressMpa;
  final double thickHoopStressMpa;
  final double allowableStressMpa;
  final double requiredMinThick;
  final double abutmentThrustPerMeter;
  final bool stressOk;
  final double arcLengthCrest;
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
    final hConst = inp.stemConstHeight.clamp(0.0, hs);
    final hVar = hs - hConst;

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
    // Upper constant rectangle: width tTop, height hConst
    final xRearStem = bToe + tBot;
    final aStemTop = tTop * hConst;
    addV(
      aStemTop * inp.concreteGamma,
      xRearStem - 0.5 * tTop,
      isConcrete: true,
      y: tB0 + hVar + 0.5 * hConst,
    );
    // Lower tapered trapezoid: rect (tTop * hVar) + triangle (0.5 * (tBot-tTop) * hVar)
    final aStemRect = tTop * hVar;
    addV(
      aStemRect * inp.concreteGamma,
      xRearStem - 0.5 * tTop,
      isConcrete: true,
      y: tB0 + 0.5 * hVar,
    );
    final dt = tBot - tTop;
    final aStemTri = 0.5 * dt * hVar;
    addV(
      aStemTri * inp.concreteGamma,
      xRearStem - tTop - dt / 3.0,
      isConcrete: true,
      y: tB0 + hVar / 3.0,
    );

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

    // Backfill soil & surcharge above heel
    final hw = inp.waterTableHeight.clamp(0.0, hTot);
    final hDry = math.max(hTot - hw, 0.0);
    final hSoilHeel = hs;
    final hSoilSub = math.max(hw - tB0, 0.0).clamp(0.0, hSoilHeel);
    final hSoilDry = hSoilHeel - hSoilSub;
    final wSoilDry = bHeel * hSoilDry * inp.soilGamma;
    final wSoilSub = bHeel * hSoilSub * inp.soilGammaSat;
    addV(wSoilDry + wSoilSub, xRearStem + 0.5 * bHeel);
    // Surcharge above heel
    addV(inp.surchargeQ * bHeel, xRearStem + 0.5 * bHeel);

    // Extra sloped backfill wedge above heel
    if (beta > 1e-4 && bHeel > 1e-4) {
      final hWedge = bHeel * math.tan(beta);
      addV(0.5 * bHeel * hWedge * inp.soilGamma, xRearStem + (2.0 / 3.0) * bHeel);
    }

    // Driving horizontal forces & overturning moments about toe (y=0)
    final pDrySoil = 0.5 * ka * inp.soilGamma * hDry * hDry;
    final gammaSub = math.max(inp.soilGammaSat - _gammaW, 1.0);
    final sigmaAtWt = inp.soilGamma * hDry;
    final pSubRect = ka * sigmaAtWt * hw;
    final pSubTri = 0.5 * ka * gammaSub * hw * hw;
    final pSurcharge = ka * inp.surchargeQ * hTot;
    final pWater = 0.5 * _gammaW * hw * hw;

    // Seismic driving forces (Mononobe-Okabe ΔPae, Westergaard dynamic hydro P_wd, wall inertia)
    final pDyn = inp.includeSeismic ? 0.5 * dKae * inp.soilGamma * hTot * hTot : 0.0;
    final pDynHydro = (inp.includeSeismic && inp.includeDynamicHydro && hw > 1e-4)
        ? (7.0 / 12.0) * kh * _gammaW * hw * hw
        : 0.0;
    final fInertia = inp.includeSeismic ? kh * concWeight : 0.0;
    final yConc = concWeight > 1e-6 ? concMomentY / concWeight : hTot * 0.4;

    final sumH =
        pDrySoil + pSubRect + pSubTri + pSurcharge + pWater + pDynHydro + pDyn + fInertia;
    final sumMo = pDrySoil * (hw + hDry / 3.0) +
        pSubRect * (hw * 0.5) +
        pSubTri * (hw / 3.0) +
        pSurcharge * (hTot * 0.5) +
        pWater * (hw / 3.0) +
        pDynHydro * (0.42 * hw) +
        pDyn * (0.6 * hTot) +
        fInertia * yConc;

    // Uplift under base raft (triangular from heel head hw to 0 at toe)
    final uForce = (inp.includeUplift && hw > 1e-4) ? 0.5 * _gammaW * hw * b : 0.0;
    final uMoment = uForce * ((2.0 / 3.0) * b);
    final effV = math.max((sumV * (1.0 - kv)) - uForce, 1.0);
    final totalMo = sumMo + uMoment;

    // Passive resistance in front of toe
    final pPassive = inp.includePassive
        ? 0.5 * kp * inp.soilGamma * inp.passiveDepth * inp.passiveDepth
        : 0.0;
    final mrTotal = sumMr + pPassive * (inp.passiveDepth / 3.0);

    final fosOT = totalMo > 1e-6 ? mrTotal / totalMo : 99.9;
    final fosSlide = sumH > 1e-6 ? (effV * inp.baseFrictionMu + pPassive) / sumH : 99.9;

    // Eccentricity & Bearing pressure
    final xBar = ((sumMr - totalMo) / effV).clamp(0.05 * b, 0.95 * b);
    final ecc = b * 0.5 - xBar;
    final withinThird = ecc.abs() <= b / 6.0;
    double qToe;
    double qHeel;
    if (withinThird) {
      qToe = (effV / b) * (1.0 + 6.0 * ecc / b);
      qHeel = (effV / b) * (1.0 - 6.0 * ecc / b);
    } else {
      final bEff = math.max(3.0 * xBar, 0.1);
      qToe = 2.0 * effV / bEff;
      qHeel = 0.0;
    }

    // Stem base design shear & moment (at y = tB0)
    final pStemSoil = 0.5 * ka * inp.soilGamma * hs * hs;
    final pStemQ = ka * inp.surchargeQ * hs;
    final pStemDyn = inp.includeSeismic ? 0.5 * dKae * inp.soilGamma * hs * hs : 0.0;
    final hwStem = math.max(hw - tB0, 0.0);
    final pStemDynHydro =
        (inp.includeSeismic && inp.includeDynamicHydro && hwStem > 1e-4)
            ? (7.0 / 12.0) * kh * _gammaW * hwStem * hwStem
            : 0.0;
    final vStem = pStemSoil + pStemQ + pStemDyn + pStemDynHydro;
    final mCant = pStemSoil * (hs / 3.0) +
        pStemQ * (hs * 0.5) +
        pStemDyn * (0.6 * hs) +
        pStemDynHydro * (0.42 * hwStem);

    // For counterfort walls, vertical slab spans horizontally between counterforts
    final pBaseIntensity = ka * (inp.soilGamma * hs + inp.surchargeQ);
    final mCfSlab = (pBaseIntensity * inp.counterfortSpacing * inp.counterfortSpacing) / 12.0;
    final mCfRib = mCant * inp.counterfortSpacing;
    final stemMoment = inp.wallType == WallType.counterfort ? mCfSlab : mCant;

    final otReq = inp.includeSeismic ? 1.25 : 1.50;
    final slReq = inp.includeSeismic ? 1.15 : 1.50;
    final otOk = fosOT >= otReq;
    final slOk = fosSlide >= slReq;
    final brOk = qToe <= inp.allowableBearing;

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — ${inp.wallType.label.toUpperCase()} RETAINING WALL ANALYSIS');
    sb.writeln('================================================================');
    sb.writeln('Geometry: Hs=${hs.toStringAsFixed(2)}m (t_top=${tTop.toStringAsFixed(2)}m const for ${hConst.toStringAsFixed(2)}m → t_bot=${tBot.toStringAsFixed(2)}m)');
    sb.writeln('Raft B=${b.toStringAsFixed(2)}m: Toe=${bToe.toStringAsFixed(2)}m (const ${lToeConst.toStringAsFixed(2)}m→${tToeTip.toStringAsFixed(2)}m), '
        'Heel=${bHeel.toStringAsFixed(2)}m (const ${lHeelConst.toStringAsFixed(2)}m→${tHeelTip.toStringAsFixed(2)}m), t0=${tB0.toStringAsFixed(2)}m');
    if (inp.wallType == WallType.counterfort) {
      sb.writeln('Counterfort: s_c=${inp.counterfortSpacing.toStringAsFixed(2)}m c/c, t_c=${inp.counterfortThick.toStringAsFixed(2)}m');
    }
    sb.writeln('Theory: ${inp.theory.label}   Ka=${ka.toStringAsFixed(3)}, Kp=${kp.toStringAsFixed(2)}, Kae=${kae.toStringAsFixed(3)} (kh=${kh.toStringAsFixed(2)}, kv=${kv.toStringAsFixed(2)})');
    sb.writeln();
    sb.writeln('1. FORCES (per m length)');
    sb.writeln('   ΣV (down, net uplift) = ${effV.toStringAsFixed(1)} kN/m   (Uplift U=${uForce.toStringAsFixed(1)} kN/m)');
    sb.writeln('   ΣH (driving)          = ${sumH.toStringAsFixed(1)} kN/m   (Water=${pWater.toStringAsFixed(1)}, DynHydro=${pDynHydro.toStringAsFixed(1)}, ΔPae=${pDyn.toStringAsFixed(1)}, Inertia=${fInertia.toStringAsFixed(1)})');
    sb.writeln('   Passive Pp            = ${pPassive.toStringAsFixed(1)} kN/m');
    sb.writeln();
    sb.writeln('2. STABILITY CHECKS');
    sb.writeln('   FOS Overturning = ${fosOT.toStringAsFixed(2)} (req ≥ ${otReq.toStringAsFixed(2)})  ${otOk ? 'PASS ✓' : 'FAIL'}');
    sb.writeln('   FOS Sliding     = ${fosSlide.toStringAsFixed(2)} (req ≥ ${slReq.toStringAsFixed(2)})  ${slOk ? 'PASS ✓' : 'FAIL'}');
    sb.writeln('   Eccentricity e  = ${ecc.toStringAsFixed(3)} m  (B/6 = ${(b / 6).toStringAsFixed(3)} m)  ${withinThird ? 'NO TENSION ✓' : 'CRACKED BASE'}');
    sb.writeln('   q_toe = ${qToe.toStringAsFixed(1)} kPa,  q_heel = ${qHeel.toStringAsFixed(1)} kPa  (allow ${inp.allowableBearing.toStringAsFixed(0)} kPa)  ${brOk ? 'PASS ✓' : 'EXCEEDS'}');
    sb.writeln();
    sb.writeln('3. STRUCTURAL DEMAND');
    sb.writeln('   Stem Base Shear V = ${vStem.toStringAsFixed(1)} kN/m');
    if (inp.wallType == WallType.counterfort) {
      sb.writeln('   Continuous Slab M = ${mCfSlab.toStringAsFixed(1)} kN·m/m   |   Counterfort Rib M = ${mCfRib.toStringAsFixed(1)} kN·m');
    } else {
      sb.writeln('   Cantilever Stem M = ${mCant.toStringAsFixed(1)} kN·m/m');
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
      reportText: sb.toString().trimRight(),
    );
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
    final ru = chord / (2.0 * math.sin(halfAng)); // extrados radius
    final tBase = math.max(inp.baseThick, 0.5);
    final rd = math.max(ru - tBase, 0.5);
    final arcLen = ru * angRad;

    final hw = inp.waterDepth.clamp(0.1, h);
    final pHydro = _gammaW * hw; // kPa at base
    final pSeis = (inp.includeSeismic && inp.includeDynamicHydro)
        ? (0.875 * inp.kh.clamp(0.0, 0.45) * _gammaW * hw) // Westergaard base intensity
        : 0.0;
    final pArch = (pHydro + pSeis) * inp.archShareFactor.clamp(0.1, 1.0);

    // Thin cylinder hoop stress (kPa -> MPa)
    final sigmaThin = (pArch * ru) / (tBase * 1000.0);
    // Thick cylinder (Lamé) max compressive hoop stress at intrados
    final sigmaThick = (pArch * (2.0 * ru * ru) / math.max(ru * ru - rd * rd, 1e-4)) / 1000.0;
    final sigmaAllow = 0.35 * inp.concreteStrengthFc;
    final tReq = (pArch * ru) / math.max(sigmaAllow * 1000.0, 1.0);
    final thrust = pArch * ru; // kN/m vertical slice at base

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — CONCRETE ARCH DAM (CYLINDER / LAMÉ THEORY)');
    sb.writeln('================================================================');
    sb.writeln('H=${h.toStringAsFixed(1)}m, Chord Lc=${chord.toStringAsFixed(1)}m, 2θc=${inp.centralAngleDeg.toStringAsFixed(0)}°, Arc=${arcLen.toStringAsFixed(1)}m');
    sb.writeln('Thickness: t_crest=${inp.crestThick.toStringAsFixed(2)}m (const ${inp.constTopHeight.toStringAsFixed(1)}m) → t_base=${tBase.toStringAsFixed(2)}m');
    sb.writeln('Radii: Ru=${ru.toStringAsFixed(2)}m (extrados), Rd=${rd.toStringAsFixed(2)}m (intrados)');
    sb.writeln();
    sb.writeln('1. BASE HYDROSTATIC + SEISMIC PRESSURE (Arch Share ${(inp.archShareFactor * 100).round()}%)');
    sb.writeln('   p_hydro = ${pHydro.toStringAsFixed(1)} kPa   |   p_Westergaard = ${pSeis.toStringAsFixed(1)} kPa');
    sb.writeln('   p_arch  = ${pArch.toStringAsFixed(1)} kPa');
    sb.writeln();
    sb.writeln('2. HOOP STRESS & ABUTMENT THRUST');
    sb.writeln('   Thin-Cylinder σ_h  = ${sigmaThin.toStringAsFixed(2)} MPa');
    sb.writeln('   Thick (Lamé) σ_max = ${sigmaThick.toStringAsFixed(2)} MPa  (allow ${sigmaAllow.toStringAsFixed(2)} MPa)  ${sigmaThick <= sigmaAllow ? 'PASS ✓' : 'EXCEEDS'}');
    sb.writeln('   Min req. thickness = ${tReq.toStringAsFixed(2)} m   (provided ${tBase.toStringAsFixed(2)} m)');
    sb.writeln('   Abutment Thrust T  = ${thrust.toStringAsFixed(0)} kN/m height');

    return ArchDamResult(
      extradosRadius: ru,
      intradosBaseRadius: rd,
      baseHydroPressure: pHydro,
      seismicDynamicPressure: pSeis,
      totalBasePressure: pArch,
      thinHoopStressMpa: sigmaThin,
      thickHoopStressMpa: sigmaThick,
      allowableStressMpa: sigmaAllow,
      requiredMinThick: tReq,
      abutmentThrustPerMeter: thrust,
      stressOk: sigmaThick <= sigmaAllow,
      arcLengthCrest: arcLen,
      reportText: sb.toString().trimRight(),
    );
  }
}

/// Export helper for gravity acceleration used by tests.
double get gravityAccel => _g;
