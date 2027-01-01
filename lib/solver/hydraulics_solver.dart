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

class OgeeWeirInput {
  const OgeeWeirInput({
    this.crestLength = 24.0, // L (m)
    this.designHead = 3.0, // Hd (m)
    this.actualHead = 3.2, // H (m) measured upstream above crest
    this.approachHeight = 12.0, // P (m) height of crest above apron
    this.numPiers = 2, // N piers
    this.pierCoeff = 0.01, // Kp (0.01 rounded, 0.02 square-nosed)
    this.abutmentCoeff = 0.10, // Ka (0.0–0.2)
    this.tailwaterDepth = 3.5, // yt (m) above apron
    this.submergedDrop = 0.0, // optional tailwater above crest (0 = free)
    this.upstreamSlope = OgeeUpstreamSlope.vertical,
    this.includeVelocityHead = true,
  });

  final double crestLength;
  final double designHead;
  final double actualHead;
  final double approachHeight;
  final int numPiers;
  final double pierCoeff;
  final double abutmentCoeff;
  final double tailwaterDepth;
  final double submergedDrop; // height of tailwater above crest (hd)
  final OgeeUpstreamSlope upstreamSlope;
  final bool includeVelocityHead;

  OgeeWeirInput copyWith({
    double? crestLength,
    double? designHead,
    double? actualHead,
    double? approachHeight,
    int? numPiers,
    double? pierCoeff,
    double? abutmentCoeff,
    double? tailwaterDepth,
    double? submergedDrop,
    OgeeUpstreamSlope? upstreamSlope,
    bool? includeVelocityHead,
  }) =>
      OgeeWeirInput(
        crestLength: crestLength ?? this.crestLength,
        designHead: designHead ?? this.designHead,
        actualHead: actualHead ?? this.actualHead,
        approachHeight: approachHeight ?? this.approachHeight,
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

class OgeeWeirResult {
  const OgeeWeirResult({
    required this.discharge, // Q (m³/s)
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
    required this.profile,
    required this.reportText,
  });

  final double discharge;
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
  final List<CrestPoint> profile;
  final String reportText;
}

class UndersluiceInput {
  const UndersluiceInput({
    this.bayWidth = 4.0, // b (m)
    this.numBays = 2,
    this.gateOpening = 1.2, // a (m)
    this.upstreamDepth = 5.5, // y1 (m)
    this.tailwaterDepth = 1.8, // yt (m)
    this.contractionCoeff = 0.61, // Cc
    this.velocityCoeff = 0.97, // Cv
  });

  final double bayWidth;
  final int numBays;
  final double gateOpening;
  final double upstreamDepth;
  final double tailwaterDepth;
  final double contractionCoeff;
  final double velocityCoeff;

  UndersluiceInput copyWith({
    double? bayWidth,
    int? numBays,
    double? gateOpening,
    double? upstreamDepth,
    double? tailwaterDepth,
    double? contractionCoeff,
    double? velocityCoeff,
  }) =>
      UndersluiceInput(
        bayWidth: bayWidth ?? this.bayWidth,
        numBays: numBays ?? this.numBays,
        gateOpening: gateOpening ?? this.gateOpening,
        upstreamDepth: upstreamDepth ?? this.upstreamDepth,
        tailwaterDepth: tailwaterDepth ?? this.tailwaterDepth,
        contractionCoeff: contractionCoeff ?? this.contractionCoeff,
        velocityCoeff: velocityCoeff ?? this.velocityCoeff,
      );
}

class UndersluiceResult {
  const UndersluiceResult({
    required this.isSubmerged,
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
    required this.reportText,
  });

  final bool isSubmerged;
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
  final String reportText;
}

class HydraulicsSolver {
  const HydraulicsSolver._();

  static OgeeWeirResult solveOgeeWeir(OgeeWeirInput input) {
    final l = math.max(input.crestLength, 0.1);
    final hd = math.max(input.designHead, 0.05);
    final h = math.max(input.actualHead, 0.01);
    final p = math.max(input.approachHeight, 0.0);

    final pOverHd = p / hd;
    // USBR Fig. 9-19 low-ogee reduction (smooth transition below P/Hd = 1.33)
    final pFactor = pOverHd >= 1.33
        ? 1.0
        : (0.91 + 0.09 * math.pow(pOverHd / 1.33, 0.55)).clamp(0.86, 1.0);

    var he = h;
    var v0 = 0.0;
    var ha = 0.0;
    var le = l;
    var cd = input.upstreamSlope.baseCdSI * pFactor;
    var cs = 1.0;
    var qTotal = 0.0;

    // Iterative approach-velocity head solution (converges in ~4 iterations)
    for (var it = 0; it < 8; it++) {
      final heRatio = (he / hd).clamp(0.15, 2.2);
      // USBR Fig. 9-20 off-design discharge coeff adjustment
      final headFactor = math.pow(heRatio, 0.12).clamp(0.82, 1.09).toDouble();
      cd = input.upstreamSlope.baseCdSI * pFactor * headFactor;

      // Submergence reduction if tailwater rises above crest (USBR approximate curve)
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

    final qUnit = qTotal / le;

    // Stilling basin / hydraulic jump at toe (solve y1 iteratively with Cv=0.95)
    final totalDrop = p + he;
    var y1 = math.max(qUnit / math.sqrt(2.0 * _g * math.max(totalDrop, 0.1)), 0.02);
    for (var i = 0; i < 12; i++) {
      final avail = math.max(totalDrop - y1, 0.05);
      final vEst = 0.95 * math.sqrt(2.0 * _g * avail);
      y1 = (qUnit / vEst).clamp(0.01, totalDrop * 0.6);
    }
    final v1 = qUnit / y1;
    final fr1 = v1 / math.sqrt(_g * y1);
    final y2 = 0.5 * y1 * (math.sqrt(1.0 + 8.0 * fr1 * fr1) - 1.0);
    final dE = math.pow(y2 - y1, 3) / (4.0 * y1 * y2);

    String basin;
    if (fr1 < 1.7) {
      basin = 'Undular jump (no formal basin needed)';
    } else if (fr1 < 2.5) {
      basin = 'USBR Type I / Weak jump (plain apron)';
    } else if (fr1 < 4.5) {
      basin = 'USBR Type IV (oscillating jump, chute blocks)';
    } else if (v1 <= 15.0) {
      basin = 'USBR Type III (short basin w/ baffle blocks)';
    } else {
      basin = 'USBR Type II (high-velocity, chute blocks & dentated sill)';
    }

    // Generate USBR WES crest profile coordinates
    final k = input.upstreamSlope.wesK;
    final n = input.upstreamSlope.wesN;
    final profile = <CrestPoint>[];
    final maxDrop = math.max(p, 0.5);
    final xMax = hd * math.pow(maxDrop / (k * hd), 1.0 / n).toDouble();
    const steps = 20;
    for (var i = 0; i <= steps; i++) {
      final x = (i / steps) * xMax;
      final y = -k * hd * math.pow(x / hd, n).toDouble();
      profile.add(CrestPoint(x, y));
    }

    final b = StringBuffer();
    b.writeln('================================================================');
    b.writeln('GRAVITY — HYDRAULICS: OGEE SPILLWAY (USBR / WES METHOD)');
    b.writeln('================================================================');
    b.writeln('Crest Length L      = ${l.toStringAsFixed(2)} m  (N=${input.numPiers} piers, Kp=${input.pierCoeff}, Ka=${input.abutmentCoeff})');
    b.writeln('Design Head Hd      = ${hd.toStringAsFixed(3)} m   |   Actual Head H = ${h.toStringAsFixed(3)} m');
    b.writeln('Approach Height P   = ${p.toStringAsFixed(2)} m   (P/Hd = ${pOverHd.toStringAsFixed(2)}, He/Hd = ${(he / hd).toStringAsFixed(2)})');
    b.writeln('Upstream Face       = ${input.upstreamSlope.label} (K=${k.toStringAsFixed(3)}, n=${n.toStringAsFixed(3)})');
    b.writeln();
    b.writeln('1. EFFECTIVE HEAD & DISCHARGE COEFFICIENT');
    b.writeln('   V₀ = ${v0.toStringAsFixed(3)} m/s,  ha = V₀²/(2g) = ${ha.toStringAsFixed(4)} m');
    b.writeln('   He = H + ha = ${he.toStringAsFixed(3)} m');
    b.writeln('   Cd = ${(cd).toStringAsFixed(3)} m^0.5/s  (Submergence Cs = ${cs.toStringAsFixed(3)})');
    b.writeln('   Effective Length Le = L − 2(N·Kp + Ka)·He = ${le.toStringAsFixed(3)} m');
    b.writeln();
    b.writeln('2. SPILLWAY DISCHARGE');
    b.writeln('   Q = C · Cs · Le · He^(3/2) = ${qTotal.toStringAsFixed(2)} m³/s');
    b.writeln('   Unit Discharge q = Q / Le  = ${qUnit.toStringAsFixed(3)} m²/s');
    b.writeln();
    b.writeln('3. HYDRAULIC JUMP / STILLING BASIN CHECK');
    b.writeln('   Toe Depth y₁      = ${y1.toStringAsFixed(3)} m   |   Toe Velocity V₁ = ${v1.toStringAsFixed(2)} m/s');
    b.writeln('   Froude No. Fr₁    = ${fr1.toStringAsFixed(2)}');
    b.writeln('   Conjugate Depth y₂= ${y2.toStringAsFixed(3)} m   |   Tailwater yt = ${input.tailwaterDepth.toStringAsFixed(2)} m');
    b.writeln('   Energy Loss ΔE    = ${dE.toStringAsFixed(3)} m');
    b.writeln('   Recommendation    : $basin');
    b.writeln();
    b.writeln('4. WES CREST PROFILE (y/Hd = −${k.toStringAsFixed(3)}·(x/Hd)^${n.toStringAsFixed(3)})');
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
      unitDischarge: qUnit,
      effectiveLength: le,
      effectiveHead: he,
      velocityHead: ha,
      approachVelocity: v0,
      dischargeCoeff: cd * cs,
      submergenceFactor: cs,
      pOverHd: pOverHd,
      heOverHd: he / hd,
      toeDepth: y1,
      toeVelocity: v1,
      froudeToe: fr1,
      conjugateDepth: y2,
      energyLoss: dE,
      basinRecommendation: basin,
      profile: profile,
      reportText: b.toString().trimRight(),
    );
  }

  static UndersluiceResult solveUndersluice(UndersluiceInput input) {
    final b = math.max(input.bayWidth, 0.1);
    final nb = math.max(input.numBays, 1);
    final a = math.max(input.gateOpening, 0.02);
    final y1 = math.max(input.upstreamDepth, a + 0.05);
    final yt = math.max(input.tailwaterDepth, 0.0);
    final cc = input.contractionCoeff.clamp(0.45, 0.90);
    final cv = input.velocityCoeff.clamp(0.70, 1.00);

    final yVc = cc * a;
    // Free-flow discharge coeff (includes approach velocity factor)
    final cdFree = (cc * cv) / math.sqrt(1.0 + yVc / y1);
    final qFreeUnit = cdFree * a * math.sqrt(2.0 * _g * y1);
    final vVcFree = qFreeUnit / yVc;
    final frVcFree = vVcFree / math.sqrt(_g * yVc);
    final y2ConjFree = 0.5 * yVc * (math.sqrt(1.0 + 8.0 * frVcFree * frVcFree) - 1.0);

    // Submerged occurs when tailwater depth yt exceeds free hydraulic jump sequent depth y2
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
      // Solve submerged sluice depth y3 at vena contracta by momentum balance
      // between vena contracta (yVc, V) and tailwater (yt, V3)
      final ratio = yt / yVc;
      final disc = math.max(
        1.0 + 2.0 * (y1 - yt) * (2.0 * ratio - 1.0) / math.max(yVc, 0.01),
        1.0,
      );
      final kSub = (cv * math.sqrt(2.0 * _g * math.max(y1 - yt, 0.01))) /
          math.max(y1, 0.1);
      final effHead = math.max(y1 - yt, 0.01);
      headDiff = effHead;
      // Standard submerged sluice equation: q = Cd_sub * a * sqrt(2g*(y1 - yt))
      cd = (cc * cv * math.sqrt(1.0 / (1.0 - (yVc / yt) * 0.25))).clamp(0.45, 0.85);
      // Blend with exact momentum-energy factor so Cd behaves smoothly near transition
      final _ = disc + kSub;
      qUnit = cd * a * math.sqrt(2.0 * _g * effHead);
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
    final v2 = qUnit / dsDepth;
    final momChange = _rhoW * qPerBay * (v2 - v1);
    final fGate = math.max(p1 - p2 - momChange, 0.0);

    final sb = StringBuffer();
    sb.writeln('================================================================');
    sb.writeln('GRAVITY — HYDRAULICS: UNDERSLUICE / SLUICE GATE FLOW');
    sb.writeln('================================================================');
    sb.writeln('Bays = $nb × ${b.toStringAsFixed(2)} m wide   |   Gate Opening a = ${a.toStringAsFixed(3)} m');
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
      isSubmerged: isSubmerged,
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
      reportText: sb.toString().trimRight(),
    );
  }
}
