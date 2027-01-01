/// Hydraulics analysis engine for:
///   1. Flow over an Ogee Spillway (USBR / WES crest, contraction, submergence,
///      profile coordinates, and hydraulic jump / stilling basin check).
///   2. Flow through a Gated Undersluice (auto Free vs Submerged flow, vena
///      contracta, hydraulic jump, energy loss, and horizontal gate thrust).
///
/// All internal computations use canonical SI base units (m, s, kg, N).
library;

import 'dart:math' as math;

const double _g = 9.80665;
const double _rhoW = 1000.0;
const double _gammaW = _rhoW * _g; // 9806.65 N/m³

enum OgeeUpstreamSlope {
  vertical('Vertical', 0.500, 1.850, 2.20),
  slope3to1('3V : 1H', 0.516, 1.836, 2.18),
  slope3to2('3V : 2H', 0.515, 1.810, 2.16),
  slope3to3('1V : 1H', 0.534, 1.776, 2.14);

  const OgeeUpstreamSlope(this.label, this.wesK, this.wesN, this.baseCdSI);
  final String label;
  final double wesK; // USBR y/Hd = -K * (x/Hd)^n
  final double wesN;
  final double baseCdSI; // High-ogee SI discharge coeff (~m^0.5/s)
}

enum OgeeSolveMode {
  givenHead('Given H → Q'),
  givenDischarge('Given Q → H');

  const OgeeSolveMode(this.label);
  final String label;
}

enum StillingBasinType {
  type1('Type I', 'USBR Type I (Horizontal Apron)'),
  type2('Type II', 'USBR Type II (Chute Blocks + Dentated Sill)'),
  type3('Type III', 'USBR Type III (Chute + Baffle + End Sill)');

  const StillingBasinType(this.shortLabel, this.label);
  final String shortLabel;
  final String label;
}

class OgeeWeirInput {
  const OgeeWeirInput({
    this.solveMode = OgeeSolveMode.givenHead,
    this.designDischarge = 250.0, // Q (m³/s) when solveMode == givenDischarge
    this.crestLength = 24.0, // L (m)
    this.designHead = 3.0, // Hd (m)
    this.actualHead = 3.2, // H (m) measured upstream above crest
    this.approachHeight = 12.0, // P (m) height of crest above river bed
    this.riverBedElev = 100.0, // EL_river (m) natural river bed elevation
    this.basinType = StillingBasinType.type3,
    this.numPiers = 2, // N piers
    this.pierCoeff = 0.01, // Kp (0.01 rounded, 0.02 square-nosed)
    this.abutmentCoeff = 0.10, // Ka (0.0–0.2)
    this.tailwaterDepth = 3.5, // yt (m) above natural river bed
    this.submergedDrop = 0.0, // optional tailwater above crest (0 = free)
    this.upstreamSlope = OgeeUpstreamSlope.vertical,
    this.includeVelocityHead = true,
  });

  final OgeeSolveMode solveMode;
  final double designDischarge;
  final double crestLength;
  final double designHead;
  final double actualHead;
  final double approachHeight;
  final double riverBedElev;
  final StillingBasinType basinType;
  final int numPiers;
  final double pierCoeff;
  final double abutmentCoeff;
  final double tailwaterDepth;
  final double submergedDrop; // height of tailwater above crest (hd)
  final OgeeUpstreamSlope upstreamSlope;
  final bool includeVelocityHead;

  OgeeWeirInput copyWith({
    OgeeSolveMode? solveMode,
    double? designDischarge,
    double? crestLength,
    double? designHead,
    double? actualHead,
    double? approachHeight,
    double? riverBedElev,
    StillingBasinType? basinType,
    int? numPiers,
    double? pierCoeff,
    double? abutmentCoeff,
    double? tailwaterDepth,
    double? submergedDrop,
    OgeeUpstreamSlope? upstreamSlope,
    bool? includeVelocityHead,
  }) =>
      OgeeWeirInput(
        solveMode: solveMode ?? this.solveMode,
        designDischarge: designDischarge ?? this.designDischarge,
        crestLength: crestLength ?? this.crestLength,
        designHead: designHead ?? this.designHead,
        actualHead: actualHead ?? this.actualHead,
        approachHeight: approachHeight ?? this.approachHeight,
        riverBedElev: riverBedElev ?? this.riverBedElev,
        basinType: basinType ?? this.basinType,
        numPiers: numPiers ?? this.numPiers,
        pierCoeff: pierCoeff ?? this.pierCoeff,
        abutmentCoeff: abutmentCoeff ?? this.abutmentCoeff,
        tailwaterDepth: tailwaterDepth ?? this.tailwaterDepth,
        submergedDrop: submergedDrop ?? this.submergedDrop,
        upstreamSlope: upstreamSlope ?? this.upstreamSlope,
        includeVelocityHead: includeVelocityHead ?? this.includeVelocityHead,
      );
}

class CrestPoint {
  const CrestPoint(this.x, this.y);
  final double x; // m downstream from crest apex
  final double y; // m (negative downward)
}

class StillingBasinDesign {
  const StillingBasinDesign({
    required this.type,
    required this.riverBedElev,
    required this.basinBedElev,
    required this.depressionDepth, // d = riverBedElev - basinBedElev (m)
    required this.basinLength, // L (m)
    required this.requiredTailwater, // y2_req (m)
    required this.availableTailwater, // yt + d (m)
    required this.tailwaterDeficitBeforeDep, // max(y2_req - yt, 0) (m)
    required this.toeDepth, // y1 at depressed basin floor (m)
    required this.toeVelocity, // V1 at depressed basin floor (m/s)
    required this.froudeToe, // Fr1
    required this.conjugateDepth, // y2 (m)
    required this.chuteBlockHeight, // h1 (m)
    required this.chuteBlockWidth, // w1 (m)
    required this.baffleHeight, // h3 (m, 0 for Type I & II)
    required this.baffleWidth, // w3 (m)
    required this.baffleOffset, // distance from chute blocks (m)
    required this.endSillHeight, // h2/h4 (m, 0 for Type I)
    required this.exitSlopeLength, // rising apron back to river bed (1V:2H)
    required this.note,
  });

  final StillingBasinType type;
  final double riverBedElev;
  final double basinBedElev;
  final double depressionDepth;
  final double basinLength;
  final double requiredTailwater;
  final double availableTailwater;
  final double tailwaterDeficitBeforeDep;
  final double toeDepth;
  final double toeVelocity;
  final double froudeToe;
  final double conjugateDepth;
  final double chuteBlockHeight;
  final double chuteBlockWidth;
  final double baffleHeight;
  final double baffleWidth;
  final double baffleOffset;
  final double endSillHeight;
  final double exitSlopeLength;
  final String note;
}

class OgeeWeirResult {
  const OgeeWeirResult({
    required this.discharge, // Q (m³/s)
    required this.actualHeadUsed, // H (m) — user input or solved from Q
    required this.unitDischarge, // q = Q / Le (m²/s)
    required this.effectiveLength, // Le (m)
    required this.effectiveHead, // He (m)
    required this.velocityHead, // ha = V0²/2g (m)
    required this.approachVelocity, // V0 (m/s)
    required this.dischargeCoeff, // C (SI, m^0.5/s)
    required this.submergenceFactor, // Cs (0..1)
    required this.pOverHd,
    required this.heOverHd,
    required this.toeDepth, // y1 (m)
    required this.toeVelocity, // V1 (m/s)
    required this.froudeToe, // Fr1
    required this.conjugateDepth, // y2 (m)
    required this.energyLoss, // ΔE (m)
    required this.basinRecommendation,
    required this.stillingBasin,
    required this.profile,
    required this.reportText,
  });

  final double discharge;
  final double actualHeadUsed;
  final double unitDischarge;
  final double effectiveLength;
  final double effectiveHead;
  final double velocityHead;
  final double approachVelocity;
  final double dischargeCoeff;
  final double submergenceFactor;
  final double pOverHd;
  final double heOverHd;
  final double toeDepth;
  final double toeVelocity;
  final double froudeToe;
  final double conjugateDepth;
  final double energyLoss;
  final String basinRecommendation;
  final StillingBasinDesign stillingBasin;
  final List<CrestPoint> profile;
  final String reportText;
}

enum UndersluiceSolveMode {
  givenOpening('Given Open → Q'),
  givenDischarge('Given Q → Open %');

  const UndersluiceSolveMode(this.label);
  final String label;
}

class UndersluiceInput {
  const UndersluiceInput({
    this.solveMode = UndersluiceSolveMode.givenOpening,
    this.designDischarge = 60.0, // target total Q (m³/s) when solveMode == givenDischarge
    this.bayWidth = 4.0, // b (m) length/width per bay
    this.numBays = 2,
    this.gateHeight = 2.5, // h_g (m) clear vertical height of undersluice gate
    this.openingPercent = 50.0, // 0, 10, 20, 50, 75, 100% (or custom)
    this.upstreamDepth = 5.5, // y1 (m)
    this.tailwaterDepth = 1.8, // yt (m)
    this.contractionCoeff = 0.61, // Cc
    this.velocityCoeff = 0.97, // Cv
  });

  final UndersluiceSolveMode solveMode;
  final double designDischarge;
  final double bayWidth;
  final int numBays;
  final double gateHeight;
  final double openingPercent;
  final double upstreamDepth;
  final double tailwaterDepth;
  final double contractionCoeff;
  final double velocityCoeff;

  double get totalLength => bayWidth * numBays;
  double get gateOpening => gateHeight * (openingPercent.clamp(0.0, 100.0) / 100.0);

  UndersluiceInput copyWith({
    UndersluiceSolveMode? solveMode,
    double? designDischarge,
    double? bayWidth,
    int? numBays,
    double? gateHeight,
    double? openingPercent,
    double? gateOpening, // convenience: updates openingPercent relative to gateHeight
    double? upstreamDepth,
    double? tailwaterDepth,
    double? contractionCoeff,
    double? velocityCoeff,
  }) {
    final newGateH = gateHeight ?? this.gateHeight;
    final newPct = openingPercent ??
        (gateOpening != null
            ? ((gateOpening / math.max(newGateH, 0.05)) * 100.0).clamp(0.0, 100.0)
            : this.openingPercent);
    return UndersluiceInput(
      solveMode: solveMode ?? this.solveMode,
      designDischarge: designDischarge ?? this.designDischarge,
      bayWidth: bayWidth ?? this.bayWidth,
      numBays: numBays ?? this.numBays,
      gateHeight: newGateH,
      openingPercent: newPct,
      upstreamDepth: upstreamDepth ?? this.upstreamDepth,
      tailwaterDepth: tailwaterDepth ?? this.tailwaterDepth,
      contractionCoeff: contractionCoeff ?? this.contractionCoeff,
      velocityCoeff: velocityCoeff ?? this.velocityCoeff,
    );
  }
}

class UndersluiceResult {
  const UndersluiceResult({
    required this.isClosed,
    required this.isFullyOpenFreeSurface,
    required this.isSubmerged,
    required this.openingPercentUsed, // actual % used (or solved from Q)
    required this.dischargeExceedsCapacity,
    required this.effectiveOpening, // a = h_g * pct/100 (m)
    required this.totalLength, // n * b (m)
    required this.discharge, // total Q (m³/s)
    required this.dischargePerBay, // m³/s
    required this.unitDischarge, // q = Q / (n_b * b) (m²/s)
    required this.dischargeCoeff, // Cd
    required this.venaContractaDepth, // y_vc = Cc * a (m)
    required this.jetVelocity, // V_vc (m/s)
    required this.approachVelocity, // V1 (m/s)
    required this.froudeVc, // Fr_vc
    required this.conjugateDepth, // y2 (m)
    required this.energyLoss, // ΔE (m)
    required this.gateThrustPerBay, // F_gate (N)
    required this.submergedHeadDiff, // effective ΔH driving flow (m)
    required this.regimeLabel,
    required this.reportText,
  });

  final bool isClosed;
  final bool isFullyOpenFreeSurface;
  final bool isSubmerged;
  final double openingPercentUsed;
  final bool dischargeExceedsCapacity;
  final double effectiveOpening;
  final double totalLength;
  final double discharge;
  final double dischargePerBay;
  final double unitDischarge;
  final double dischargeCoeff;
  final double venaContractaDepth;
  final double jetVelocity;
  final double approachVelocity;
  final double froudeVc;
  final double conjugateDepth;
  final double energyLoss;
  final double gateThrustPerBay;
  final double submergedHeadDiff;
  final String regimeLabel;
  final String reportText;
}

class HydraulicsSolver {
  const HydraulicsSolver._();

  static ({
    double qTotal,
    double he,
    double v0,
    double ha,
    double le,
    double cd,
    double cs,
  }) _evalOgeeHead(OgeeWeirInput input, double h) {
    final l = math.max(input.crestLength, 0.1);
    final hd = math.max(input.designHead, 0.05);
    final p = math.max(input.approachHeight, 0.0);
    final pOverHd = p / hd;
    final pFactor = pOverHd >= 1.33
        ? 1.0
        : (0.91 + 0.09 * math.pow(pOverHd / 1.33, 0.55)).clamp(0.86, 1.0);

    var he = math.max(h, 0.01);
    var v0 = 0.0;
    var ha = 0.0;
    var le = l;
    var cd = input.upstreamSlope.baseCdSI * pFactor;
    var cs = 1.0;
    var qTotal = 0.0;

    for (var it = 0; it < 8; it++) {
      final heRatio = (he / hd).clamp(0.15, 2.2);
      final headFactor = math.pow(heRatio, 0.12).clamp(0.82, 1.09).toDouble();
      cd = input.upstreamSlope.baseCdSI * pFactor * headFactor;

      if (input.submergedDrop > 0) {
        final sRatio = (input.submergedDrop / he).clamp(0.0, 0.99);
        cs = sRatio <= 0.65
            ? 1.0
            : math.pow(1.0 - math.pow(sRatio, 1.5), 0.385).toDouble();
      } else {
        cs = 1.0;
      }

      final cEff = cd * cs;
      final contraction =
          2.0 * (input.numPiers * input.pierCoeff + input.abutmentCoeff) * he;
      le = math.max(l - contraction, l * 0.25);

      qTotal = cEff * le * math.pow(he, 1.5).toDouble();
      if (!input.includeVelocityHead) {
        v0 = 0.0;
        ha = 0.0;
        he = h;
        break;
      }
      final area0 = l * (p + h);
      v0 = area0 > 1e-6 ? qTotal / area0 : 0.0;
      ha = (v0 * v0) / (2.0 * _g);
      he = h + ha;
    }

    return (qTotal: qTotal, he: he, v0: v0, ha: ha, le: le, cd: cd, cs: cs);
  }

  static OgeeWeirResult solveOgeeWeir(OgeeWeirInput input) {
    final l = math.max(input.crestLength, 0.1);
    final hd = math.max(input.designHead, 0.05);
    final p = math.max(input.approachHeight, 0.0);
    final pOverHd = p / hd;

    double hUsed;
    if (input.solveMode == OgeeSolveMode.givenDischarge) {
      final qTarget = math.max(input.designDischarge, 0.1);
      // Bisection for H in [0.02, 40.0] m
      var lo = 0.02;
      var hi = math.max(hd * 4.0, 20.0);
      while (_evalOgeeHead(input, hi).qTotal < qTarget && hi < 200.0) {
        hi *= 1.5;
      }
      for (var i = 0; i < 40; i++) {
        final mid = 0.5 * (lo + hi);
        if (_evalOgeeHead(input, mid).qTotal < qTarget) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      hUsed = 0.5 * (lo + hi);
    } else {
      hUsed = math.max(input.actualHead, 0.01);
    }

    final eval = _evalOgeeHead(input, hUsed);
    final qTotal = eval.qTotal;
    final he = eval.he;
    final v0 = eval.v0;
    final ha = eval.ha;
    final le = eval.le;
    final cd = eval.cd;
    final cs = eval.cs;
    final qUnit = qTotal / le;

    // Auto-recommendation based on undepressed river-bed toe hydraulics
    final toeBase = _solveJumpAtDrop(qUnit, p + he);
    String basinRec;
    if (toeBase.fr1 < 1.7) {
      basinRec = 'Undular jump (no formal basin needed)';
    } else if (toeBase.fr1 < 2.5) {
      basinRec = 'USBR Type I / Weak jump (plain apron)';
    } else if (toeBase.fr1 < 4.5) {
      basinRec = 'USBR Type IV (oscillating jump) / Type I';
    } else if (toeBase.v1 <= 15.0) {
      basinRec = 'USBR Type III (short basin w/ baffle blocks)';
    } else {
      basinRec = 'USBR Type II (high-velocity, chute blocks & dentated sill)';
    }

    // Selected USBR Stilling Basin design with depressed bed below natural river bed
    final basin = _designStillingBasin(
      type: input.basinType,
      riverBedElev: input.riverBedElev,
      approachHeight: p,
      effectiveHead: he,
      unitDischarge: qUnit,
      tailwaterDepth: math.max(input.tailwaterDepth, 0.0),
    );

    final dE = math.pow(basin.conjugateDepth - basin.toeDepth, 3) /
        math.max(4.0 * basin.toeDepth * basin.conjugateDepth, 1e-6);

    // Generate USBR WES crest profile coordinates down to depressed basin floor
    final k = input.upstreamSlope.wesK;
    final n = input.upstreamSlope.wesN;
    final profile = <CrestPoint>[];
    final maxDrop = math.max(p + basin.depressionDepth, 0.5);
    final xMax = hd * math.pow(maxDrop / (k * hd), 1.0 / n).toDouble();
    const steps = 20;
    for (var i = 0; i <= steps; i++) {
      final x = (i / steps) * xMax;
      final y = -k * hd * math.pow(x / hd, n).toDouble();
      profile.add(CrestPoint(x, y));
    }

    final b = StringBuffer();
    b.writeln('================================================================');
    b.writeln('GRAVITY — HYDRAULICS: OGEE SPILLWAY & STILLING BASIN (USBR)');
    b.writeln('================================================================');
    b.writeln('Mode                : ${input.solveMode.label}');
    b.writeln('Crest Length L      = ${l.toStringAsFixed(2)} m  (N=${input.numPiers} piers, Kp=${input.pierCoeff}, Ka=${input.abutmentCoeff})');
    b.writeln('Design Head Hd      = ${hd.toStringAsFixed(3)} m   |   Actual Head H = ${hUsed.toStringAsFixed(3)} m');
    b.writeln('Approach Height P   = ${p.toStringAsFixed(2)} m   (P/Hd = ${pOverHd.toStringAsFixed(2)}, He/Hd = ${(he / hd).toStringAsFixed(2)})');
    b.writeln('River Bed Elev.     = EL ${input.riverBedElev.toStringAsFixed(2)} m   |   Crest Elev. = EL ${(input.riverBedElev + p).toStringAsFixed(2)} m');
    b.writeln('Upstream Face       = ${input.upstreamSlope.label} (K=${k.toStringAsFixed(3)}, n=${n.toStringAsFixed(3)})');
    b.writeln();
    b.writeln('1. EFFECTIVE HEAD & DISCHARGE');
    b.writeln('   V₀ = ${v0.toStringAsFixed(3)} m/s,  ha = V₀²/(2g) = ${ha.toStringAsFixed(4)} m');
    b.writeln('   He = H + ha = ${he.toStringAsFixed(3)} m');
    b.writeln('   Cd = ${cd.toStringAsFixed(3)} m^0.5/s  (Submergence Cs = ${cs.toStringAsFixed(3)})');
    b.writeln('   Effective Length Le = L − 2(N·Kp + Ka)·He = ${le.toStringAsFixed(3)} m');
    b.writeln('   Discharge Q = ${qTotal.toStringAsFixed(2)} m³/s   |   Unit q = ${qUnit.toStringAsFixed(3)} m²/s');
    b.writeln();
    b.writeln('2. STILLING BASIN DESIGN — ${basin.type.label.toUpperCase()}');
    b.writeln('   River Bed Elev.   = EL ${basin.riverBedElev.toStringAsFixed(2)} m');
    b.writeln('   Depression d      = ${basin.depressionDepth.toStringAsFixed(2)} m (below river bed)');
    b.writeln('   Basin Bed Elev.   = EL ${basin.basinBedElev.toStringAsFixed(2)} m');
    b.writeln('   Toe Depth y₁      = ${basin.toeDepth.toStringAsFixed(3)} m   |   Velocity V₁ = ${basin.toeVelocity.toStringAsFixed(2)} m/s');
    b.writeln('   Froude No. Fr₁    = ${basin.froudeToe.toStringAsFixed(2)}');
    b.writeln('   Conjugate y₂      = ${basin.conjugateDepth.toStringAsFixed(3)} m   |   Req. TW = ${basin.requiredTailwater.toStringAsFixed(2)} m');
    b.writeln('   Avail. TW (yt+d)  = ${basin.availableTailwater.toStringAsFixed(2)} m   |   Energy Loss ΔE = ${dE.toStringAsFixed(2)} m');
    b.writeln('   Basin Length L_B  = ${basin.basinLength.toStringAsFixed(2)} m   |   Exit Slope (1:2) = ${basin.exitSlopeLength.toStringAsFixed(2)} m');
    if (basin.chuteBlockHeight > 0) {
      b.writeln('   Chute Blocks      : h₁ = ${basin.chuteBlockHeight.toStringAsFixed(2)} m, w₁ = ${basin.chuteBlockWidth.toStringAsFixed(2)} m, s₁ = ${basin.chuteBlockWidth.toStringAsFixed(2)} m');
    }
    if (basin.baffleHeight > 0) {
      b.writeln('   Baffle Piers      : h₃ = ${basin.baffleHeight.toStringAsFixed(2)} m, w₃ = ${basin.baffleWidth.toStringAsFixed(2)} m @ ${basin.baffleOffset.toStringAsFixed(2)} m d/s');
    }
    if (basin.endSillHeight > 0) {
      final sillName = basin.type == StillingBasinType.type2 ? 'Dentated End Sill' : 'Solid End Sill';
      b.writeln('   ${sillName.padRight(18)}: h_s = ${basin.endSillHeight.toStringAsFixed(2)} m');
    }
    b.writeln('   Auto Recommendation: $basinRec');
    if (basin.note.isNotEmpty) {
      b.writeln('   Note: ${basin.note}');
    }
    b.writeln();
    b.writeln('3. WES CREST PROFILE (y/Hd = −${k.toStringAsFixed(3)}·(x/Hd)^${n.toStringAsFixed(3)})');
    for (var i = 0; i < profile.length; i += 4) {
      final pt = profile[i];
      b.writeln('   x = ${pt.x.toStringAsFixed(2).padLeft(6)} m   y = ${pt.y.toStringAsFixed(3).padLeft(7)} m');
    }
    final last = profile.last;
    if (profile.length % 4 != 1) {
      b.writeln('   x = ${last.x.toStringAsFixed(2).padLeft(6)} m   y = ${last.y.toStringAsFixed(3).padLeft(7)} m');
    }

    return OgeeWeirResult(
      discharge: qTotal,
      actualHeadUsed: hUsed,
      unitDischarge: qUnit,
      effectiveLength: le,
      effectiveHead: he,
      velocityHead: ha,
      approachVelocity: v0,
      dischargeCoeff: cd * cs,
      submergenceFactor: cs,
      pOverHd: pOverHd,
      heOverHd: he / hd,
      toeDepth: basin.toeDepth,
      toeVelocity: basin.toeVelocity,
      froudeToe: basin.froudeToe,
      conjugateDepth: basin.conjugateDepth,
      energyLoss: dE,
      basinRecommendation: basinRec,
      stillingBasin: basin,
      profile: profile,
      reportText: b.toString().trimRight(),
    );
  }

  static ({double y1, double v1, double fr1, double y2}) _solveJumpAtDrop(
    double qUnit,
    double totalDrop,
  ) {
    final drop = math.max(totalDrop, 0.1);
    var y1 = math.max(qUnit / math.sqrt(2.0 * _g * drop), 0.02);
    for (var i = 0; i < 12; i++) {
      final avail = math.max(drop - y1, 0.05);
      final vEst = 0.95 * math.sqrt(2.0 * _g * avail);
      y1 = (qUnit / vEst).clamp(0.01, drop * 0.6);
    }
    final v1 = qUnit / y1;
    final fr1 = v1 / math.sqrt(_g * y1);
    final y2 = 0.5 * y1 * (math.sqrt(1.0 + 8.0 * fr1 * fr1) - 1.0);
    return (y1: y1, v1: v1, fr1: fr1, y2: y2);
  }

  static StillingBasinDesign _designStillingBasin({
    required StillingBasinType type,
    required double riverBedElev,
    required double approachHeight,
    required double effectiveHead,
    required double unitDischarge,
    required double tailwaterDepth,
  }) {
    // Iterative depression depth d below natural river bed so that (yt + d) >= y2_req
    var dDep = 0.0;
    var jmp = _solveJumpAtDrop(unitDischarge, approachHeight + effectiveHead);
    double y2ReqFactor = switch (type) {
      StillingBasinType.type1 => 1.00,
      StillingBasinType.type2 => 1.05, // USBR Mon. 25 recommends +5% TW margin
      StillingBasinType.type3 => 0.85, // Baffle blocks allow 15% lower TW
    };
    var y2Req = y2ReqFactor * jmp.y2;

    for (var it = 0; it < 16; it++) {
      jmp = _solveJumpAtDrop(unitDischarge, approachHeight + effectiveHead + dDep);
      y2Req = y2ReqFactor * jmp.y2;
      final needed = math.max(y2Req - tailwaterDepth, 0.0);
      dDep = 0.5 * dDep + 0.5 * needed;
    }
    if (dDep < 0.02) dDep = 0.0;
    jmp = _solveJumpAtDrop(unitDischarge, approachHeight + effectiveHead + dDep);
    y2Req = y2ReqFactor * jmp.y2;
    final basinElev = riverBedElev - dDep;
    final availTw = tailwaterDepth + dDep;
    final initialDeficit = math.max(
      y2ReqFactor * _solveJumpAtDrop(unitDischarge, approachHeight + effectiveHead).y2 -
          tailwaterDepth,
      0.0,
    );

    // USBR Monograph No. 25 basin length ratios L / y2
    double lRatio;
    double hChute = 0.0;
    double wChute = 0.0;
    double hBaffle = 0.0;
    double wBaffle = 0.0;
    double baffleOff = 0.0;
    double hSill = 0.0;
    var note = '';

    final fr = jmp.fr1;
    switch (type) {
      case StillingBasinType.type1:
        lRatio = fr < 2.5 ? 4.5 : (fr < 4.5 ? 5.6 : 6.0);
        if (fr > 4.5 && jmp.v1 > 15.0) {
          note = 'Plain apron is long at high velocity; consider Type II to save length.';
        }
      case StillingBasinType.type2:
        lRatio = fr <= 4.5 ? 3.8 : (fr <= 6.0 ? 4.05 : (fr <= 8.0 ? 4.25 : 4.35));
        hChute = jmp.y1;
        wChute = jmp.y1;
        hSill = 0.20 * jmp.y2;
        if (fr < 4.5) {
          note = 'Fr₁ < 4.5: USBR Type II is intended for Fr₁ > 4.5.';
        }
      case StillingBasinType.type3:
        lRatio = fr <= 4.5 ? 2.50 : (fr <= 6.0 ? 2.65 : (fr <= 8.0 ? 2.75 : 2.80));
        hChute = jmp.y1;
        wChute = jmp.y1;
        hBaffle = (0.09 * fr + 1.0).clamp(1.2, 2.8) * jmp.y1;
        wBaffle = 0.75 * hBaffle;
        baffleOff = 0.80 * jmp.y2;
        hSill = (0.036 * fr + 1.04).clamp(1.15, 1.85) * jmp.y1;
        if (jmp.v1 > 15.0) {
          note = 'V₁ > 15 m/s: baffle piers risk cavitation; USBR recommends Type II.';
        } else if (fr < 4.5) {
          note = 'Fr₁ < 4.5: consider Type I/IV for oscillating jump.';
        }
    }

    final basinLen = lRatio * jmp.y2;
    return StillingBasinDesign(
      type: type,
      riverBedElev: riverBedElev,
      basinBedElev: basinElev,
      depressionDepth: dDep,
      basinLength: basinLen,
      requiredTailwater: y2Req,
      availableTailwater: availTw,
      tailwaterDeficitBeforeDep: initialDeficit,
      toeDepth: jmp.y1,
      toeVelocity: jmp.v1,
      froudeToe: fr,
      conjugateDepth: jmp.y2,
      chuteBlockHeight: hChute,
      chuteBlockWidth: wChute,
      baffleHeight: hBaffle,
      baffleWidth: wBaffle,
      baffleOffset: baffleOff,
      endSillHeight: hSill,
      exitSlopeLength: dDep * 2.0, // 1V:2H rising slope to river bed
      note: note,
    );
  }

  static UndersluiceResult solveUndersluice(UndersluiceInput input) {
    if (input.solveMode == UndersluiceSolveMode.givenDischarge) {
      final qTarget = math.max(input.designDischarge, 0.0);
      if (qTarget <= 1e-4) {
        return _evalUndersluiceAtPct(input, 0.0, targetQ: qTarget);
      }
      final rMax = _evalUndersluiceAtPct(input, 100.0, targetQ: qTarget);
      if (qTarget >= rMax.discharge - 1e-4) {
        return _evalUndersluiceAtPct(
          input,
          100.0,
          targetQ: qTarget,
          exceedsCap: qTarget > rMax.discharge + 0.05,
        );
      }
      var lo = 0.0;
      var hi = 100.0;
      for (var i = 0; i < 36; i++) {
        final mid = 0.5 * (lo + hi);
        if (_evalUndersluiceAtPct(input, mid).discharge < qTarget) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      return _evalUndersluiceAtPct(input, 0.5 * (lo + hi), targetQ: qTarget);
    }
    return _evalUndersluiceAtPct(input, input.openingPercent);
  }

  static UndersluiceResult _evalUndersluiceAtPct(
    UndersluiceInput input,
    double pctInput, {
    double? targetQ,
    bool exceedsCap = false,
  }) {
    final b = math.max(input.bayWidth, 0.1);
    final nb = math.max(input.numBays, 1);
    final totalLen = b * nb;
    final hg = math.max(input.gateHeight, 0.1);
    final pct = pctInput.clamp(0.0, 100.0);
    final a = hg * (pct / 100.0);
    final y1 = math.max(input.upstreamDepth, 0.05);
    final yt = math.max(input.tailwaterDepth, 0.0);
    final cc = input.contractionCoeff.clamp(0.45, 0.90);
    final cv = input.velocityCoeff.clamp(0.70, 1.00);
    final modeSuffix = targetQ != null
        ? ' (Target Q=${targetQ.toStringAsFixed(1)} m³/s${exceedsCap ? ' — EXCEEDS 100% CAP.' : ''})'
        : '';

    // Case 0: Gate fully closed (0%)
    if (pct <= 0.01 || a < 0.001) {
      final p1 = 0.5 * _gammaW * y1 * y1 * b;
      final p2 = 0.5 * _gammaW * yt * yt * b;
      final fGate = math.max(p1 - p2, 0.0);
      final sb = StringBuffer()
        ..writeln('================================================================')
        ..writeln('GRAVITY — HYDRAULICS: UNDERSLUICE / SLUICE GATE FLOW')
        ..writeln('================================================================')
        ..writeln('Bays = $nb × ${b.toStringAsFixed(2)} m (Total L = ${totalLen.toStringAsFixed(2)} m)   |   Gate Height h_g = ${hg.toStringAsFixed(2)} m')
        ..writeln('Gate Opening = 0% (CLOSED)   |   a = 0.000 m$modeSuffix')
        ..writeln('Upstream y₁ = ${y1.toStringAsFixed(2)} m   |   Tailwater yt = ${yt.toStringAsFixed(2)} m')
        ..writeln()
        ..writeln('1. REGIME: GATE CLOSED (NO FLOW)')
        ..writeln('   Discharge Q = 0.00 m³/s')
        ..writeln()
        ..writeln('2. HYDROSTATIC GATE THRUST')
        ..writeln('   F_gate = ½γ(y₁² − yt²)·b = ${(fGate / 1000).toStringAsFixed(2)} kN per bay');
      return UndersluiceResult(
        isClosed: true,
        isFullyOpenFreeSurface: false,
        isSubmerged: false,
        openingPercentUsed: pct,
        dischargeExceedsCapacity: exceedsCap,
        effectiveOpening: 0.0,
        totalLength: totalLen,
        discharge: 0.0,
        dischargePerBay: 0.0,
        unitDischarge: 0.0,
        dischargeCoeff: 0.0,
        venaContractaDepth: 0.0,
        jetVelocity: 0.0,
        approachVelocity: 0.0,
        froudeVc: 0.0,
        conjugateDepth: yt,
        energyLoss: 0.0,
        gateThrustPerBay: fGate,
        submergedHeadDiff: math.max(y1 - yt, 0.0),
        regimeLabel: 'CLOSED (0%)',
        reportText: sb.toString().trimRight(),
      );
    }

    // Case 1: Gate lifted clear of water surface (100% open with y1 <= h_g, or a >= y1)
    final isFullFreeSurface = (pct >= 99.9 && y1 <= hg) || a >= y1 - 0.01;
    if (isFullFreeSurface) {
      final isSub = yt > (2.0 / 3.0) * y1;
      final subFactor = isSub
          ? math.pow(1.0 - math.pow(((yt / y1) - 0.667).clamp(0.0, 0.33) / 0.333, 1.5), 0.385).toDouble()
          : 1.0;
      final cdOpen = 0.544 * cv; // broad-crested / rectangular open-bay factor
      final qUnit = cdOpen * subFactor * math.sqrt(_g) * math.pow(y1, 1.5).toDouble();
      final qPerBay = qUnit * b;
      final qTotal = qPerBay * nb;
      final yCrit = math.pow((qUnit * qUnit) / _g, 1.0 / 3.0).toDouble();
      final vCrit = qUnit / math.max(yCrit, 0.02);
      final fr = vCrit / math.sqrt(_g * math.max(yCrit, 0.02));
      final sb = StringBuffer()
        ..writeln('================================================================')
        ..writeln('GRAVITY — HYDRAULICS: UNDERSLUICE / SLUICE GATE FLOW')
        ..writeln('================================================================')
        ..writeln('Bays = $nb × ${b.toStringAsFixed(2)} m (Total L = ${totalLen.toStringAsFixed(2)} m)   |   Gate Height h_g = ${hg.toStringAsFixed(2)} m')
        ..writeln('Gate Opening = ${pct.toStringAsFixed(1)}% (GATE CLEAR — FREE SURFACE BAY FLOW)$modeSuffix')
        ..writeln('Upstream y₁ = ${y1.toStringAsFixed(2)} m ≤ a = ${a.toStringAsFixed(2)} m   |   Tailwater yt = ${yt.toStringAsFixed(2)} m')
        ..writeln()
        ..writeln('1. DISCHARGE (OPEN-BAY CRITICAL FLOW)')
        ..writeln('   Per-bay Q₁ = ${qPerBay.toStringAsFixed(2)} m³/s   |   Total Q = ${qTotal.toStringAsFixed(2)} m³/s')
        ..writeln('   Critical Depth yc = ${yCrit.toStringAsFixed(3)} m   |   Vc = ${vCrit.toStringAsFixed(2)} m/s   |   Fr = ${fr.toStringAsFixed(2)}')
        ..writeln('   Gate Leaf Thrust F_gate = 0.00 kN (gate lifted clear of water)');
      return UndersluiceResult(
        isClosed: false,
        isFullyOpenFreeSurface: true,
        isSubmerged: isSub,
        openingPercentUsed: pct,
        dischargeExceedsCapacity: exceedsCap,
        effectiveOpening: a,
        totalLength: totalLen,
        discharge: qTotal,
        dischargePerBay: qPerBay,
        unitDischarge: qUnit,
        dischargeCoeff: cdOpen * subFactor,
        venaContractaDepth: yCrit,
        jetVelocity: vCrit,
        approachVelocity: qUnit / y1,
        froudeVc: fr,
        conjugateDepth: yt,
        energyLoss: math.max(y1 - yt, 0.0) * 0.25,
        gateThrustPerBay: 0.0,
        submergedHeadDiff: math.max(y1 - yt, 0.0),
        regimeLabel: isSub ? 'FULL OPEN (SUBM.)' : 'FULL OPEN (FREE)',
        reportText: sb.toString().trimRight(),
      );
    }

    // Case 2: Partially open (or 100% submerged orifice with y1 > h_g)
    final aEff = math.min(a, y1 - 0.02);
    final yVc = math.max(cc * aEff, 0.01);
    final cdFree = (cc * cv) / math.sqrt(1.0 + yVc / y1);
    final qCritMax = 0.544 * cv * math.sqrt(_g) * math.pow(y1, 1.5).toDouble();
    final qFreeUnit = math.min(cdFree * aEff * math.sqrt(2.0 * _g * y1), qCritMax);
    final vVcFree = qFreeUnit / yVc;
    final frVcFree = vVcFree / math.sqrt(_g * yVc);
    final y2ConjFree = 0.5 * yVc * (math.sqrt(1.0 + 8.0 * frVcFree * frVcFree) - 1.0);

    final isSubmerged = yt > y2ConjFree;

    double qUnit;
    double cd;
    double vVc;
    double frVc;
    double y2;
    double dE;
    double headDiff;

    if (!isSubmerged) {
      qUnit = qFreeUnit;
      cd = cdFree;
      vVc = vVcFree;
      frVc = frVcFree;
      y2 = y2ConjFree;
      dE = math.pow(y2 - yVc, 3) / (4.0 * yVc * y2);
      headDiff = y1 - yVc;
    } else {
      final effHead = math.max(y1 - yt, 0.01);
      headDiff = effHead;
      final ratio = (yVc / math.max(yt, yVc + 0.01)).clamp(0.0, 0.95);
      cd = (cc * cv * math.sqrt(1.0 / (1.0 - ratio * 0.25))).clamp(0.45, 0.85);
      qUnit = cd * aEff * math.sqrt(2.0 * _g * effHead);
      vVc = qUnit / yVc;
      frVc = vVc / math.sqrt(_g * yVc);
      y2 = yt;
      final vT = yt > 1e-4 ? qUnit / yt : 0.0;
      dE = math.max((y1 + math.pow(qUnit / y1, 2) / (2 * _g)) - (yt + vT * vT / (2 * _g)), 0.0);
    }

    final qPerBay = qUnit * b;
    final qTotal = qPerBay * nb;
    final v1 = qUnit / y1;

    // Horizontal force on gate leaf per bay (momentum equation across control volume)
    final p1 = 0.5 * _gammaW * y1 * y1 * b;
    final dsDepth = isSubmerged ? yt : yVc;
    final p2 = 0.5 * _gammaW * dsDepth * dsDepth * b;
    final v2 = qUnit / math.max(dsDepth, 0.02);
    final momChange = _rhoW * qPerBay * (v2 - v1);
    final fGate = math.max(p1 - p2 - momChange, 0.0);
    final openLabel = pct >= 99.9 ? '100% (FULL)' : '${pct.toStringAsFixed(1)}%';

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — HYDRAULICS: UNDERSLUICE / SLUICE GATE FLOW');
    sb.writeln('================================================================');
    sb.writeln('Bays = $nb × ${b.toStringAsFixed(2)} m (Total L = ${totalLen.toStringAsFixed(2)} m)   |   Gate Height h_g = ${hg.toStringAsFixed(2)} m');
    sb.writeln('Gate Opening = $openLabel   |   Effective a = ${aEff.toStringAsFixed(3)} m$modeSuffix');
    sb.writeln('Upstream Depth y₁ = ${y1.toStringAsFixed(3)} m   |   Tailwater yt = ${yt.toStringAsFixed(3)} m');
    sb.writeln('Coefficients: Cc = ${cc.toStringAsFixed(2)}, Cv = ${cv.toStringAsFixed(2)}, Cd = ${cd.toStringAsFixed(3)}');
    sb.writeln();
    sb.writeln('1. FLOW REGIME CHECK');
    sb.writeln('   Vena contracta y_vc = Cc·a = ${yVc.toStringAsFixed(3)} m');
    sb.writeln('   Free-jump sequent y₂ = ${y2ConjFree.toStringAsFixed(3)} m vs Tailwater yt = ${yt.toStringAsFixed(3)} m');
    sb.writeln('   Regime: ${isSubmerged ? 'SUBMERGED FLOW (yt > y₂)' : 'FREE FLOW (yt ≤ y₂)'}');
    sb.writeln();
    sb.writeln('2. DISCHARGE & VELOCITY');
    sb.writeln(
      isSubmerged
          ? '   q = Cd · a · √(2g(y₁ − yt)) = ${qUnit.toStringAsFixed(3)} m²/s'
          : '   q = Cd · a · √(2g·y₁) = ${qUnit.toStringAsFixed(3)} m²/s',
    );
    sb.writeln('   Per-bay Q₁ = ${qPerBay.toStringAsFixed(2)} m³/s   |   Total Q = ${qTotal.toStringAsFixed(2)} m³/s');
    sb.writeln('   Jet velocity V_vc = ${vVc.toStringAsFixed(2)} m/s   (Fr_vc = ${frVc.toStringAsFixed(2)})');
    sb.writeln('   Energy loss ΔE = ${dE.toStringAsFixed(3)} m');
    sb.writeln();
    sb.writeln('3. HORIZONTAL GATE THRUST (MOMENTUM EQUATION)');
    sb.writeln('   F_gate = P₁ − P₂ − ρQ(V₂ − V₁) = ${(fGate / 1000).toStringAsFixed(2)} kN per bay');

    return UndersluiceResult(
      isClosed: false,
      isFullyOpenFreeSurface: false,
      isSubmerged: isSubmerged,
      openingPercentUsed: pct,
      dischargeExceedsCapacity: exceedsCap,
      effectiveOpening: aEff,
      totalLength: totalLen,
      discharge: qTotal,
      dischargePerBay: qPerBay,
      unitDischarge: qUnit,
      dischargeCoeff: cd,
      venaContractaDepth: yVc,
      jetVelocity: vVc,
      approachVelocity: v1,
      froudeVc: frVc,
      conjugateDepth: y2,
      energyLoss: dE,
      gateThrustPerBay: fGate,
      submergedHeadDiff: headDiff,
      regimeLabel: isSubmerged ? 'SUBMERGED' : 'FREE FLOW',
      reportText: sb.toString().trimRight(),
    );
  }
}
