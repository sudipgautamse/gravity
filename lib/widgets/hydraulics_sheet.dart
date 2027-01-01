/// Interactive Hydraulics analysis workspace:
///   1. Flow over the Weir (Ogee Spillway — USBR/WES profile & jump check)
///   2. Flow through Undersluice (auto Free vs Submerged gate & thrust)
library;

import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../solver/hydraulics_solver.dart';
import '../theme/ios_theme.dart';

enum _HydraulicsMode {
  ogee('Ogee Weir'),
  undersluice('Undersluice');

  const _HydraulicsMode(this.label);
  final String label;
}

class HydraulicsView extends StatefulWidget {
  const HydraulicsView({super.key});

  @override
  State<HydraulicsView> createState() => _HydraulicsViewState();
}

class _HydraulicsViewState extends State<HydraulicsView> {
  _HydraulicsMode _mode = _HydraulicsMode.ogee;
  OgeeWeirInput _ogee = const OgeeWeirInput();
  UndersluiceInput _sluice = const UndersluiceInput();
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
    final ogeeRes = HydraulicsSolver.solveOgeeWeir(_ogee);
    final sluiceRes = HydraulicsSolver.solveUndersluice(_sluice);
    final reportText =
        _mode == _HydraulicsMode.ogee ? ogeeRes.reportText : sluiceRes.reportText;

    return Container(
      color: AppColors.groupedBg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
        children: [
          CupertinoSlidingSegmentedControl<_HydraulicsMode>(
            groupValue: _mode,
            backgroundColor: AppColors.subtleFill,
            thumbColor: AppColors.cardBg,
            children: {
              for (final m in _HydraulicsMode.values)
                m: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    m.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _mode == m
                          ? AppColors.accent
                          : AppColors.inkSecondary,
                    ),
                  ),
                ),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _mode = v);
            },
          ),
          const SizedBox(height: 12),
          if (_mode == _HydraulicsMode.ogee)
            ..._buildOgee(ogeeRes)
          else
            ..._buildUndersluice(sluiceRes),
          const SizedBox(height: 12),
          // Copyable calculation report card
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
                        'Calculation Summary',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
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

  List<Widget> _buildOgee(OgeeWeirResult res) {
    final sb = res.stillingBasin;
    return [
      _DiagramCard(
        title: 'Ogee Spillway & ${sb.type.shortLabel} Basin',
        trailing: 'Q = ${res.discharge.toStringAsFixed(1)} m³/s',
        child: SizedBox(
          height: 190,
          child: CustomPaint(
            painter: _OgeePainter(input: _ogee, result: res),
          ),
        ),
      ),
      const SizedBox(height: 10),
      _KpiRow([
        _Kpi('Discharge Q', '${res.discharge.toStringAsFixed(1)} m³/s', AppColors.accent),
        _Kpi(
          _ogee.solveMode == OgeeSolveMode.givenDischarge ? 'Req. Head H' : 'Eff. He',
          '${(_ogee.solveMode == OgeeSolveMode.givenDischarge ? res.actualHeadUsed : res.effectiveHead).toStringAsFixed(2)} m',
          AppColors.deformed,
        ),
        _Kpi('Coeff C', res.dischargeCoeff.toStringAsFixed(3), AppColors.success),
      ]),
      const SizedBox(height: 8),
      _KpiRow([
        _Kpi('Fr₁ (Basin)', res.froudeToe.toStringAsFixed(2), AppColors.moment),
        _Kpi('V₁ (Toe)', '${res.toeVelocity.toStringAsFixed(1)} m/s', AppColors.load),
        _Kpi('Conj. y₂', '${res.conjugateDepth.toStringAsFixed(2)} m', AppColors.accent),
      ]),
      const SizedBox(height: 12),
      _InputCard(
        title: 'SPILLWAY DISCHARGE & CREST (SI)',
        children: [
          CupertinoSlidingSegmentedControl<OgeeSolveMode>(
            groupValue: _ogee.solveMode,
            backgroundColor: AppColors.subtleFill,
            thumbColor: AppColors.cardBg,
            children: {
              for (final m in OgeeSolveMode.values)
                m: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    m.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _ogee.solveMode == m ? AppColors.accent : AppColors.inkSecondary,
                    ),
                  ),
                ),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _ogee = _ogee.copyWith(solveMode: v));
            },
          ),
          const SizedBox(height: 10),
          _FieldRow([
            if (_ogee.solveMode == OgeeSolveMode.givenDischarge)
              _NumInput(
                'Discharge Q (m³/s)',
                _ogee.designDischarge,
                (v) => setState(() => _ogee = _ogee.copyWith(designDischarge: v)),
              )
            else
              _NumInput(
                'Actual H (m)',
                _ogee.actualHead,
                (v) => setState(() => _ogee = _ogee.copyWith(actualHead: v)),
              ),
            _NumInput('Crest L (m)', _ogee.crestLength, (v) => setState(() => _ogee = _ogee.copyWith(crestLength: v))),
          ]),
          _FieldRow([
            _NumInput('Design Hd (m)', _ogee.designHead, (v) => setState(() => _ogee = _ogee.copyWith(designHead: v))),
            _NumInput('Height P (m)', _ogee.approachHeight, (v) => setState(() => _ogee = _ogee.copyWith(approachHeight: v))),
          ]),
          _FieldRow([
            _NumInput('Piers N', _ogee.numPiers.toDouble(), (v) => setState(() => _ogee = _ogee.copyWith(numPiers: v.round().clamp(0, 40)))),
            _NumInput('Kp', _ogee.pierCoeff, (v) => setState(() => _ogee = _ogee.copyWith(pierCoeff: v))),
            _NumInput('Ka', _ogee.abutmentCoeff, (v) => setState(() => _ogee = _ogee.copyWith(abutmentCoeff: v))),
          ]),
          _FieldRow([
            _NumInput('Subm. hd (m)', _ogee.submergedDrop, (v) => setState(() => _ogee = _ogee.copyWith(submergedDrop: v))),
          ]),
          const SizedBox(height: 2),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: OgeeUpstreamSlope.values.map((s) {
              final active = _ogee.upstreamSlope == s;
              return CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                minimumSize: Size.zero,
                color: active ? AppColors.accent : AppColors.subtleFill,
                borderRadius: BorderRadius.circular(8),
                onPressed: () => setState(() => _ogee = _ogee.copyWith(upstreamSlope: s)),
                child: Text(
                  'U/S ${s.label}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: active ? CupertinoColors.white : AppColors.inkSecondary,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Include Approach Velocity Head (V₀²/2g)',
                  style: TextStyle(fontSize: 12, color: AppColors.ink),
                ),
              ),
              CupertinoSwitch(
                value: _ogee.includeVelocityHead,
                onChanged: (v) => setState(() => _ogee = _ogee.copyWith(includeVelocityHead: v)),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: 10),
      _InputCard(
        title: 'STILLING BASIN DESIGN (USBR TYPE I / II / III)',
        children: [
          CupertinoSlidingSegmentedControl<StillingBasinType>(
            groupValue: _ogee.basinType,
            backgroundColor: AppColors.subtleFill,
            thumbColor: AppColors.cardBg,
            children: {
              for (final t in StillingBasinType.values)
                t: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    t.shortLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _ogee.basinType == t ? AppColors.accent : AppColors.inkSecondary,
                    ),
                  ),
                ),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _ogee = _ogee.copyWith(basinType: v));
            },
          ),
          const SizedBox(height: 10),
          _FieldRow([
            _NumInput(
              'River Bed EL (m)',
              _ogee.riverBedElev,
              (v) => setState(() => _ogee = _ogee.copyWith(riverBedElev: v)),
            ),
            _NumInput(
              'Tailwater yt (m)',
              _ogee.tailwaterDepth,
              (v) => setState(() => _ogee = _ogee.copyWith(tailwaterDepth: v)),
            ),
          ]),
          _KpiRow([
            _Kpi('Basin Bed EL', '${sb.basinBedElev.toStringAsFixed(2)} m', AppColors.deformed),
            _Kpi('Depress d', '${sb.depressionDepth.toStringAsFixed(2)} m', sb.depressionDepth > 0 ? AppColors.load : AppColors.success),
            _Kpi('Length L_B', '${sb.basinLength.toStringAsFixed(1)} m', AppColors.accent),
          ]),
          if (sb.chuteBlockHeight > 0 || sb.baffleHeight > 0 || sb.endSillHeight > 0) ...[
            const SizedBox(height: 8),
            _KpiRow([
              if (sb.chuteBlockHeight > 0)
                _Kpi('Chute h₁', '${sb.chuteBlockHeight.toStringAsFixed(2)} m', AppColors.inkSecondary),
              if (sb.baffleHeight > 0)
                _Kpi('Baffle h₃', '${sb.baffleHeight.toStringAsFixed(2)} m', AppColors.moment),
              if (sb.endSillHeight > 0)
                _Kpi(sb.type == StillingBasinType.type2 ? 'Dent Sill' : 'End Sill', '${sb.endSillHeight.toStringAsFixed(2)} m', AppColors.success),
            ]),
          ],
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: sb.note.isNotEmpty ? AppColors.warningBg : AppColors.accentSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              sb.note.isNotEmpty
                  ? '⚠ ${sb.note}'
                  : 'Auto Rec: ${res.basinRecommendation}',
              style: TextStyle(
                fontSize: 11.2,
                fontWeight: FontWeight.w700,
                color: sb.note.isNotEmpty ? AppColors.warningText : AppColors.accent,
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildUndersluice(UndersluiceResult res) {
    const presets = <double>[0, 10, 20, 50, 75, 100];
    final byQ = _sluice.solveMode == UndersluiceSolveMode.givenDischarge;
    return [
      _DiagramCard(
        title: 'Undersluice (${res.regimeLabel})',
        trailing: 'Q = ${res.discharge.toStringAsFixed(1)} m³/s',
        child: SizedBox(
          height: 185,
          child: CustomPaint(
            painter: _UndersluicePainter(input: _sluice, result: res),
          ),
        ),
      ),
      const SizedBox(height: 10),
      _KpiRow([
        _Kpi('Total Q', '${res.discharge.toStringAsFixed(1)} m³/s', AppColors.accent),
        _Kpi(
          byQ ? 'Req. Open' : 'Total L',
          byQ ? '${res.openingPercentUsed.toStringAsFixed(1)}%' : '${res.totalLength.toStringAsFixed(1)} m',
          res.dischargeExceedsCapacity ? AppColors.danger : AppColors.deformed,
        ),
        _Kpi('Open a', '${res.effectiveOpening.toStringAsFixed(2)} m', AppColors.success),
      ]),
      const SizedBox(height: 8),
      _KpiRow([
        _Kpi('V_vc', '${res.jetVelocity.toStringAsFixed(2)} m/s', AppColors.accent),
        _Kpi('Fr_vc', res.froudeVc.toStringAsFixed(2), AppColors.moment),
        _Kpi('Gate Thrust', '${(res.gateThrustPerBay / 1000).toStringAsFixed(0)} kN', AppColors.load),
      ]),
      if (res.dischargeExceedsCapacity) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.warningBg,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            '⚠ Target Q (${_sluice.designDischarge.toStringAsFixed(1)} m³/s) exceeds 100% open capacity (${res.discharge.toStringAsFixed(1)} m³/s). Increase b, n, h_g, or y₁.',
            style: TextStyle(fontSize: 11.2, fontWeight: FontWeight.w700, color: AppColors.warningText),
          ),
        ),
      ],
      const SizedBox(height: 12),
      _InputCard(
        title: 'UNDERSLUICE DISCHARGE, LENGTH & OPENING',
        children: [
          CupertinoSlidingSegmentedControl<UndersluiceSolveMode>(
            groupValue: _sluice.solveMode,
            backgroundColor: AppColors.subtleFill,
            thumbColor: AppColors.cardBg,
            children: {
              for (final m in UndersluiceSolveMode.values)
                m: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    m.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _sluice.solveMode == m ? AppColors.accent : AppColors.inkSecondary,
                    ),
                  ),
                ),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _sluice = _sluice.copyWith(solveMode: v));
            },
          ),
          const SizedBox(height: 10),
          if (byQ)
            _FieldRow([
              _NumInput(
                'Discharge Q (m³/s)',
                _sluice.designDischarge,
                (v) => setState(() => _sluice = _sluice.copyWith(designDischarge: v)),
              ),
              _NumInput('U/S Depth y₁ (m)', _sluice.upstreamDepth, (v) => setState(() => _sluice = _sluice.copyWith(upstreamDepth: v))),
            ]),
          _FieldRow([
            _NumInput('Bay Length b (m)', _sluice.bayWidth, (v) => setState(() => _sluice = _sluice.copyWith(bayWidth: v))),
            _NumInput('Bays n', _sluice.numBays.toDouble(), (v) => setState(() => _sluice = _sluice.copyWith(numBays: v.round().clamp(1, 30)))),
            _NumInput('Height h_g (m)', _sluice.gateHeight, (v) => setState(() => _sluice = _sluice.copyWith(gateHeight: v))),
          ]),
          Text(
            'Gate Opening Preset (${res.openingPercentUsed.toStringAsFixed(byQ ? 1 : 0)}%  →  a = ${res.effectiveOpening.toStringAsFixed(2)} m,  Total L = ${res.totalLength.toStringAsFixed(1)} m)',
            style: TextStyle(fontSize: 10.6, fontWeight: FontWeight.w700, color: AppColors.inkSecondary),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: presets.map((pct) {
              final active = !byQ && (_sluice.openingPercent - pct).abs() < 0.5;
              final label = pct == 100 ? 'Whole' : '${pct.toInt()}%';
              return CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                minimumSize: Size.zero,
                color: active ? AppColors.accent : AppColors.subtleFill,
                borderRadius: BorderRadius.circular(8),
                onPressed: () => setState(
                  () => _sluice = _sluice.copyWith(
                    solveMode: UndersluiceSolveMode.givenOpening,
                    openingPercent: pct,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: active ? CupertinoColors.white : AppColors.inkSecondary,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          _FieldRow([
            if (!byQ) ...[
              _NumInput(
                'Custom Open (%)',
                _sluice.openingPercent,
                (v) => setState(() => _sluice = _sluice.copyWith(openingPercent: v.clamp(0.0, 100.0))),
              ),
              _NumInput('U/S Depth y₁ (m)', _sluice.upstreamDepth, (v) => setState(() => _sluice = _sluice.copyWith(upstreamDepth: v))),
            ] else ...[
              _NumInput('Tailwater yt (m)', _sluice.tailwaterDepth, (v) => setState(() => _sluice = _sluice.copyWith(tailwaterDepth: v))),
              _NumInput('Cc', _sluice.contractionCoeff, (v) => setState(() => _sluice = _sluice.copyWith(contractionCoeff: v))),
              _NumInput('Cv', _sluice.velocityCoeff, (v) => setState(() => _sluice = _sluice.copyWith(velocityCoeff: v))),
            ],
          ]),
          if (!byQ)
            _FieldRow([
              _NumInput('Tailwater yt (m)', _sluice.tailwaterDepth, (v) => setState(() => _sluice = _sluice.copyWith(tailwaterDepth: v))),
              _NumInput('Cc', _sluice.contractionCoeff, (v) => setState(() => _sluice = _sluice.copyWith(contractionCoeff: v))),
              _NumInput('Cv', _sluice.velocityCoeff, (v) => setState(() => _sluice = _sluice.copyWith(velocityCoeff: v))),
            ]),
        ],
      ),
    ];
  }
}

// ---------------------------------------------------------------------------
// CustomPainters
// ---------------------------------------------------------------------------

class _OgeePainter extends CustomPainter {
  _OgeePainter({required this.input, required this.result});
  final OgeeWeirInput input;
  final OgeeWeirResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final sb = result.stillingBasin;
    final topPad = 24.0;
    final botPad = 22.0;
    final p = math.max(input.approachHeight, 1.0);
    final hHead = result.actualHeadUsed;
    final dep = sb.depressionDepth;
    final maxDepShow = math.min(dep, p * 0.45);
    final hTotal = p + math.max(hHead, 0.5) + maxDepShow;
    final scaleY = (size.height - topPad - botPad) / math.max(hTotal, 1.0);
    final riverBedY = size.height - botPad - maxDepShow * scaleY;
    final basinY = riverBedY + maxDepShow * scaleY;
    final crestY = riverBedY - p * scaleY;
    final crestX = size.width * 0.24;
    final toeX = size.width * 0.48;
    final basinEndX = size.width * 0.84;
    final riseEndX = dep > 0.02 ? size.width * 0.92 : basinEndX;

    // Upstream reservoir water
    final usWaterY = (crestY - hHead * scaleY).clamp(topPad - 6, riverBedY);
    canvas.drawRect(
      Rect.fromLTRB(8, usWaterY, crestX + 4, riverBedY),
      Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.24),
    );
    canvas.drawLine(
      Offset(8, usWaterY),
      Offset(crestX, usWaterY),
      Paint()
        ..color = const Color(0xFF0284C7)
        ..strokeWidth = 2.0,
    );

    // Concrete Ogee body (extends down to depressed basin floor)
    final body = Path()..moveTo(crestX - 18, riverBedY);
    body.lineTo(crestX - 12, crestY + 4);
    body.quadraticBezierTo(crestX - 6, crestY, crestX, crestY);
    final lastProf = result.profile.last;
    for (final pt in result.profile) {
      final frac = pt.x / math.max(lastProf.x, 1e-6);
      final px = crestX + frac * (toeX - crestX);
      final py = (crestY - (pt.y / math.max(-lastProf.y, 1e-6)) * (basinY - crestY))
          .clamp(crestY, basinY);
      body.lineTo(px, py);
    }
    body.lineTo(toeX, basinY);
    body.lineTo(crestX - 18, basinY);
    body.close();

    // Downstream tailwater in basin + river
    final twY = (riverBedY - input.tailwaterDepth * scaleY).clamp(topPad, riverBedY - 3);
    final nappe = Path()..moveTo(crestX, usWaterY);
    for (final pt in result.profile) {
      final frac = pt.x / math.max(lastProf.x, 1e-6);
      final px = crestX + frac * (toeX - crestX);
      final sy = (crestY - (pt.y / math.max(-lastProf.y, 1e-6)) * (basinY - crestY))
          .clamp(crestY, basinY);
      final thick = (hHead * scaleY * (0.72 - 0.50 * frac)).clamp(4.0, 26.0);
      nappe.lineTo(px, sy - thick);
    }
    nappe
      ..lineTo(toeX + 18, basinY - (sb.toeDepth * scaleY).clamp(4.0, 14.0))
      ..lineTo(toeX + 42, twY)
      ..lineTo(size.width - 8, twY)
      ..lineTo(size.width - 8, riverBedY)
      ..lineTo(riseEndX, riverBedY)
      ..lineTo(basinEndX, basinY)
      ..lineTo(toeX, basinY)
      ..close();
    canvas.drawPath(nappe, Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.28));
    canvas.drawLine(
      Offset(toeX + 38, twY),
      Offset(size.width - 8, twY),
      Paint()
        ..color = const Color(0xFF0284C7)
        ..strokeWidth = 2.0,
    );

    canvas.drawPath(body, Paint()..color = AppColors.inkMuted.withValues(alpha: 0.38));
    canvas.drawPath(
      body,
      Paint()
        ..color = AppColors.memberInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9,
    );

    // Dashed natural river bed elevation reference line
    final dashPaint = Paint()
      ..color = const Color(0xFF92400E).withValues(alpha: 0.7)
      ..strokeWidth = 1.2;
    for (var dx = toeX; dx < basinEndX; dx += 8) {
      canvas.drawLine(Offset(dx, riverBedY), Offset(math.min(dx + 4, basinEndX), riverBedY), dashPaint);
    }

    // Stilling basin concrete apron + rising exit slope back to river bed
    final apron = Path()
      ..moveTo(8, riverBedY)
      ..lineTo(crestX - 18, riverBedY)
      ..moveTo(toeX, basinY)
      ..lineTo(basinEndX, basinY)
      ..lineTo(riseEndX, riverBedY)
      ..lineTo(size.width - 8, riverBedY);
    canvas.drawPath(
      apron,
      Paint()
        ..color = AppColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // USBR Stilling basin appurtenances (chute blocks, baffle piers, end sill)
    final blockPaint = Paint()..color = AppColors.memberInk;
    if (sb.chuteBlockHeight > 0) {
      final bh = (sb.chuteBlockHeight * scaleY).clamp(5.0, 12.0);
      canvas.drawRect(Rect.fromLTRB(toeX, basinY - bh, toeX + 6, basinY), blockPaint);
    }
    if (sb.baffleHeight > 0) {
      final bx = toeX + (basinEndX - toeX) * 0.42;
      final bh = (sb.baffleHeight * scaleY).clamp(7.0, 15.0);
      final bp = Path()
        ..moveTo(bx, basinY)
        ..lineTo(bx, basinY - bh)
        ..lineTo(bx + 5, basinY - bh)
        ..lineTo(bx + 9, basinY)
        ..close();
      canvas.drawPath(bp, blockPaint);
    }
    if (sb.endSillHeight > 0) {
      final sh = (sb.endSillHeight * scaleY).clamp(5.0, 12.0);
      canvas.drawRect(Rect.fromLTRB(basinEndX - 6, basinY - sh, basinEndX, basinY), blockPaint);
    }

    _label(canvas, 'H=${hHead.toStringAsFixed(1)}m', Offset(12, usWaterY - 13), const Color(0xFF0284C7));
    _label(canvas, 'P=${input.approachHeight.toStringAsFixed(1)}m', Offset(12, (crestY + riverBedY) * 0.5), AppColors.ink);
    _label(canvas, 'EL ${input.riverBedElev.toStringAsFixed(1)}', Offset(size.width - 54, riverBedY + 4), const Color(0xFF92400E));
    _label(canvas, 'yt=${input.tailwaterDepth.toStringAsFixed(1)}m', Offset(size.width - 58, twY - 13), const Color(0xFF0284C7));
    if (dep > 0.02) {
      _label(
        canvas,
        '${sb.type.shortLabel}  d=${dep.toStringAsFixed(2)}m  L=${sb.basinLength.toStringAsFixed(1)}m',
        Offset(toeX + 4, basinY + 4),
        AppColors.accent,
      );
    } else {
      _label(
        canvas,
        '${sb.type.shortLabel}  L=${sb.basinLength.toStringAsFixed(1)}m',
        Offset(toeX + 6, basinY + 4),
        AppColors.accent,
      );
    }
  }

  void _label(Canvas c, String t, Offset p, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: 9.2, fontWeight: FontWeight.w700, color: col)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, p);
  }

  @override
  bool shouldRepaint(covariant _OgeePainter old) => true;
}

class _UndersluicePainter extends CustomPainter {
  _UndersluicePainter({required this.input, required this.result});
  final UndersluiceInput input;
  final UndersluiceResult result;

  @override
  void paint(Canvas canvas, Size size) {
    final floorY = size.height - 22.0;
    final topPad = 24.0;
    final maxH = math.max(math.max(input.upstreamDepth, input.tailwaterDepth), input.gateHeight) * 1.18;
    final sy = (floorY - topPad) / math.max(maxH, 1.0);
    final gateX = size.width * 0.42;

    final y1Y = floorY - input.upstreamDepth * sy;
    final hgY = floorY - input.gateHeight * sy;
    final openY = floorY - result.effectiveOpening * sy;
    final vcY = floorY - result.venaContractaDepth * sy;
    final twY = floorY - input.tailwaterDepth * sy;

    // Upstream water
    canvas.drawRect(
      Rect.fromLTRB(8, y1Y, gateX, floorY),
      Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.28),
    );
    canvas.drawLine(Offset(8, y1Y), Offset(gateX, y1Y), Paint()..color = const Color(0xFF0284C7)..strokeWidth = 2);

    // Downstream jet + tailwater
    if (result.isClosed) {
      if (input.tailwaterDepth > 0.05) {
        canvas.drawRect(
          Rect.fromLTRB(gateX + 4, twY, size.width - 8, floorY),
          Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.20),
        );
        canvas.drawLine(Offset(gateX + 4, twY), Offset(size.width - 8, twY), Paint()..color = const Color(0xFF0284C7)..strokeWidth = 2);
      }
    } else {
      final jetEnd = gateX + 42;
      final jet = Path()
        ..moveTo(gateX, result.isFullyOpenFreeSurface ? y1Y : openY)
        ..quadraticBezierTo(gateX + 18, vcY, jetEnd, vcY)
        ..lineTo(size.width - 8, twY)
        ..lineTo(size.width - 8, floorY)
        ..lineTo(gateX, floorY)
        ..close();
      canvas.drawPath(jet, Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.30));
      if (result.isSubmerged) {
        canvas.drawRect(
          Rect.fromLTRB(gateX + 4, twY, size.width - 8, floorY),
          Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.22),
        );
      }
      canvas.drawLine(Offset(jetEnd, twY), Offset(size.width - 8, twY), Paint()..color = const Color(0xFF0284C7)..strokeWidth = 2);
    }

    // Lintel / full bay opening frame marker
    final framePaint = Paint()
      ..color = AppColors.inkMuted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(gateX - 10, hgY), Offset(gateX + 10, hgY), framePaint);

    // Gate leaf (bottom sits at opening 'a'; top extends up above hgY)
    final leafH = math.max(input.gateHeight * sy, 14.0);
    final leafTop = math.max(openY - leafH, 6.0);
    canvas.drawRect(
      Rect.fromLTRB(gateX - 5, leafTop, gateX + 5, openY),
      Paint()..color = result.isClosed ? AppColors.danger : AppColors.memberInk,
    );
    // Floor
    canvas.drawLine(Offset(8, floorY), Offset(size.width - 8, floorY), Paint()..color = AppColors.ink..strokeWidth = 2.6);

    _label(canvas, 'y₁=${input.upstreamDepth.toStringAsFixed(1)}m', Offset(14, y1Y - 13), const Color(0xFF0284C7));
    _label(
      canvas,
      '${result.openingPercentUsed.toStringAsFixed(input.solveMode == UndersluiceSolveMode.givenDischarge ? 1 : 0)}% (a=${result.effectiveOpening.toStringAsFixed(2)}m)',
      Offset(gateX + 8, openY - 6),
      AppColors.ink,
    );
    _label(canvas, 'h_g=${input.gateHeight.toStringAsFixed(1)}m', Offset(gateX + 10, hgY - 11), AppColors.inkMuted);
    _label(canvas, 'yt=${input.tailwaterDepth.toStringAsFixed(1)}m', Offset(size.width - 62, twY - 13), const Color(0xFF0284C7));
    _label(canvas, 'F=${(result.gateThrustPerBay / 1000).toStringAsFixed(0)}kN', Offset(gateX - 66, (y1Y + openY) * 0.5), AppColors.load);
  }

  void _label(Canvas c, String t, Offset p, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: 9.8, fontWeight: FontWeight.w700, color: col)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, p);
  }

  @override
  bool shouldRepaint(covariant _UndersluicePainter old) => true;
}

// ---------------------------------------------------------------------------
// Shared compact UI helpers
// ---------------------------------------------------------------------------

class _DiagramCard extends StatelessWidget {
  const _DiagramCard({required this.title, required this.trailing, required this.child});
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
              Expanded(
                child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink)),
              ),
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

class _Kpi {
  const _Kpi(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;
}

class _KpiRow extends StatelessWidget {
  const _KpiRow(this.items);
  final List<_Kpi> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.hairline),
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
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: items[i].color, fontFeatures: AppTypography.tabular),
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

class _InputCard extends StatelessWidget {
  const _InputCard({required this.title, required this.children});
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

class _FieldRow extends StatelessWidget {
  const _FieldRow(this.children);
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

class _NumInput extends StatefulWidget {
  const _NumInput(this.label, this.value, this.onChanged);
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_NumInput> createState() => _NumInputState();
}

class _NumInputState extends State<_NumInput> {
  late TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _fmt(widget.value));
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

  @override
  void didUpdateWidget(covariant _NumInput oldWidget) {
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
        Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.inkSecondary)),
        const SizedBox(height: 3),
        CupertinoTextField(
          controller: _ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink, fontFeatures: AppTypography.tabular),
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
