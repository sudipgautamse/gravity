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
    return [
      _DiagramCard(
        title: 'Ogee Spillway Cross-Section (WES Profile)',
        trailing: 'Q = ${res.discharge.toStringAsFixed(1)} m³/s',
        child: SizedBox(
          height: 175,
          child: CustomPaint(
            painter: _OgeePainter(input: _ogee, result: res),
          ),
        ),
      ),
      const SizedBox(height: 10),
      _KpiRow([
        _Kpi('Discharge Q', '${res.discharge.toStringAsFixed(1)} m³/s', AppColors.accent),
        _Kpi('Unit q', '${res.unitDischarge.toStringAsFixed(2)} m²/s', AppColors.deformed),
        _Kpi('Coeff C', res.dischargeCoeff.toStringAsFixed(3), AppColors.success),
      ]),
      const SizedBox(height: 8),
      _KpiRow([
        _Kpi('Eff. He', '${res.effectiveHead.toStringAsFixed(2)} m', AppColors.accent),
        _Kpi('Fr₁ (Toe)', res.froudeToe.toStringAsFixed(2), AppColors.moment),
        _Kpi('Conj. y₂', '${res.conjugateDepth.toStringAsFixed(2)} m', AppColors.load),
      ]),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.accentSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Stilling Basin: ${res.basinRecommendation}',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.accent,
          ),
        ),
      ),
      const SizedBox(height: 12),
      _InputCard(
        title: 'OGEE SPILLWAY PARAMETERS (SI)',
        children: [
          _FieldRow([
            _NumInput('Crest L (m)', _ogee.crestLength, (v) => setState(() => _ogee = _ogee.copyWith(crestLength: v))),
            _NumInput('Design Hd (m)', _ogee.designHead, (v) => setState(() => _ogee = _ogee.copyWith(designHead: v))),
          ]),
          _FieldRow([
            _NumInput('Actual H (m)', _ogee.actualHead, (v) => setState(() => _ogee = _ogee.copyWith(actualHead: v))),
            _NumInput('Height P (m)', _ogee.approachHeight, (v) => setState(() => _ogee = _ogee.copyWith(approachHeight: v))),
          ]),
          _FieldRow([
            _NumInput('Piers N', _ogee.numPiers.toDouble(), (v) => setState(() => _ogee = _ogee.copyWith(numPiers: v.round().clamp(0, 40)))),
            _NumInput('Kp', _ogee.pierCoeff, (v) => setState(() => _ogee = _ogee.copyWith(pierCoeff: v))),
            _NumInput('Ka', _ogee.abutmentCoeff, (v) => setState(() => _ogee = _ogee.copyWith(abutmentCoeff: v))),
          ]),
          _FieldRow([
            _NumInput('Tailwater yt (m)', _ogee.tailwaterDepth, (v) => setState(() => _ogee = _ogee.copyWith(tailwaterDepth: v))),
            _NumInput('Subm. hd (m)', _ogee.submergedDrop, (v) => setState(() => _ogee = _ogee.copyWith(submergedDrop: v))),
          ]),
          const SizedBox(height: 4),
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
              Text(
                'Include Approach Velocity Head (V₀²/2g)',
                style: TextStyle(fontSize: 12, color: AppColors.ink),
              ),
              CupertinoSwitch(
                value: _ogee.includeVelocityHead,
                onChanged: (v) => setState(() => _ogee = _ogee.copyWith(includeVelocityHead: v)),
              ),
            ],
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildUndersluice(UndersluiceResult res) {
    return [
      _DiagramCard(
        title: 'Undersluice Gate Flow (${res.isSubmerged ? 'SUBMERGED' : 'FREE FLOW'})',
        trailing: 'Q = ${res.discharge.toStringAsFixed(1)} m³/s',
        child: SizedBox(
          height: 175,
          child: CustomPaint(
            painter: _UndersluicePainter(input: _sluice, result: res),
          ),
        ),
      ),
      const SizedBox(height: 10),
      _KpiRow([
        _Kpi('Total Q', '${res.discharge.toStringAsFixed(1)} m³/s', AppColors.accent),
        _Kpi('Regime', res.isSubmerged ? 'Submerged' : 'Free', res.isSubmerged ? AppColors.moment : AppColors.success),
        _Kpi('Cd', res.dischargeCoeff.toStringAsFixed(3), AppColors.deformed),
      ]),
      const SizedBox(height: 8),
      _KpiRow([
        _Kpi('V_vc', '${res.jetVelocity.toStringAsFixed(2)} m/s', AppColors.accent),
        _Kpi('Fr_vc', res.froudeVc.toStringAsFixed(2), AppColors.moment),
        _Kpi('Gate Thrust', '${(res.gateThrustPerBay / 1000).toStringAsFixed(0)} kN', AppColors.load),
      ]),
      const SizedBox(height: 12),
      _InputCard(
        title: 'UNDERSLUICE PARAMETERS (SI)',
        children: [
          _FieldRow([
            _NumInput('Bay Width b (m)', _sluice.bayWidth, (v) => setState(() => _sluice = _sluice.copyWith(bayWidth: v))),
            _NumInput('Bays n', _sluice.numBays.toDouble(), (v) => setState(() => _sluice = _sluice.copyWith(numBays: v.round().clamp(1, 30)))),
          ]),
          _FieldRow([
            _NumInput('Gate Open a (m)', _sluice.gateOpening, (v) => setState(() => _sluice = _sluice.copyWith(gateOpening: v))),
            _NumInput('U/S Depth y₁ (m)', _sluice.upstreamDepth, (v) => setState(() => _sluice = _sluice.copyWith(upstreamDepth: v))),
          ]),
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
    final floorY = size.height - 22.0;
    final topPad = 24.0;
    final p = math.max(input.approachHeight, 1.0);
    final hTotal = p + result.effectiveHead;
    final scaleY = (floorY - topPad) / math.max(hTotal, 1.0);
    final crestY = floorY - p * scaleY;
    final crestX = size.width * 0.28;
    final scaleX = math.min(scaleY * 1.15, (size.width * 0.50) / math.max(result.profile.last.x, 1.0));

    // Upstream reservoir water
    final usWaterY = crestY - input.actualHead * scaleY;
    canvas.drawRect(
      Rect.fromLTRB(8, usWaterY, crestX + 4, floorY),
      Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.25),
    );
    canvas.drawLine(
      Offset(8, usWaterY),
      Offset(crestX, usWaterY),
      Paint()
        ..color = const Color(0xFF0284C7)
        ..strokeWidth = 2.0,
    );

    // Concrete Ogee body
    final body = Path()..moveTo(crestX - 18, floorY);
    body.lineTo(crestX - 12, crestY + 4);
    body.quadraticBezierTo(crestX - 6, crestY, crestX, crestY);
    for (final pt in result.profile) {
      body.lineTo(crestX + pt.x * scaleX, (crestY - pt.y * scaleY).clamp(crestY, floorY));
    }
    body.lineTo(crestX + result.profile.last.x * scaleX, floorY);
    body.close();

    // Flowing nappe over crest
    final nappe = Path()..moveTo(crestX, usWaterY);
    for (final pt in result.profile) {
      final wx = crestX + pt.x * scaleX;
      final sy = (crestY - pt.y * scaleY).clamp(crestY, floorY);
      final thick = (input.actualHead * scaleY * (0.72 - 0.55 * (pt.x / math.max(result.profile.last.x, 1.0)))).clamp(4.0, 32.0);
      nappe.lineTo(wx, sy - thick);
    }
    final lastX = crestX + result.profile.last.x * scaleX;
    final twY = (floorY - input.tailwaterDepth * scaleY).clamp(topPad, floorY - 4);
    nappe.lineTo(size.width - 8, twY);
    nappe.lineTo(size.width - 8, floorY);
    nappe.lineTo(lastX, floorY);
    nappe.close();
    canvas.drawPath(nappe, Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.30));
    canvas.drawLine(
      Offset(lastX, twY),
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
        ..strokeWidth = 2.0,
    );

    // Apron floor
    canvas.drawLine(
      Offset(8, floorY),
      Offset(size.width - 8, floorY),
      Paint()
        ..color = AppColors.ink
        ..strokeWidth = 2.4,
    );

    _label(canvas, 'H=${input.actualHead.toStringAsFixed(1)}m', Offset(18, usWaterY - 14), const Color(0xFF0284C7));
    _label(canvas, 'P=${input.approachHeight.toStringAsFixed(1)}m', Offset(18, (crestY + floorY) * 0.5), AppColors.ink);
    _label(canvas, 'yt=${input.tailwaterDepth.toStringAsFixed(1)}m', Offset(size.width - 62, twY - 14), const Color(0xFF0284C7));
  }

  void _label(Canvas c, String t, Offset p, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: 9.8, fontWeight: FontWeight.w700, color: col)),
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
    final topPad = 20.0;
    final maxH = math.max(input.upstreamDepth, input.tailwaterDepth) * 1.15;
    final sy = (floorY - topPad) / math.max(maxH, 1.0);
    final gateX = size.width * 0.42;

    final y1Y = floorY - input.upstreamDepth * sy;
    final openY = floorY - input.gateOpening * sy;
    final vcY = floorY - result.venaContractaDepth * sy;
    final twY = floorY - input.tailwaterDepth * sy;

    // Upstream water
    canvas.drawRect(
      Rect.fromLTRB(8, y1Y, gateX, floorY),
      Paint()..color = const Color(0xFF0EA5E9).withValues(alpha: 0.28),
    );
    canvas.drawLine(Offset(8, y1Y), Offset(gateX, y1Y), Paint()..color = const Color(0xFF0284C7)..strokeWidth = 2);

    // Downstream jet + tailwater
    final jetEnd = gateX + 42;
    final jet = Path()
      ..moveTo(gateX, openY)
      ..quadraticBezierTo(gateX + 18, vcY, jetEnd, vcY)
      ..lineTo(size.width - 8, result.isSubmerged ? twY : twY)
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

    // Gate leaf
    canvas.drawRect(
      Rect.fromLTRB(gateX - 5, topPad - 6, gateX + 5, openY),
      Paint()..color = AppColors.memberInk,
    );
    // Floor
    canvas.drawLine(Offset(8, floorY), Offset(size.width - 8, floorY), Paint()..color = AppColors.ink..strokeWidth = 2.6);

    _label(canvas, 'y₁=${input.upstreamDepth.toStringAsFixed(1)}m', Offset(18, y1Y - 14), const Color(0xFF0284C7));
    _label(canvas, 'a=${input.gateOpening.toStringAsFixed(2)}m', Offset(gateX + 8, openY - 6), AppColors.ink);
    _label(canvas, 'yt=${input.tailwaterDepth.toStringAsFixed(1)}m', Offset(size.width - 62, twY - 14), const Color(0xFF0284C7));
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
