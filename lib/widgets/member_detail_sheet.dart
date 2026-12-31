/// Interactive zoomed member diagrams (N, V, M, Deflection) with station scrubber.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import '../theme/ios_theme.dart';

class MemberDetailSheet extends StatefulWidget {
  const MemberDetailSheet({
    super.key,
    required this.member,
    required this.memberResult,
    required this.mode,
    required this.units,
  });

  final StructuralMember member;
  final MemberResult memberResult;
  final AnalysisMode mode;
  final UnitConverter units;

  @override
  State<MemberDetailSheet> createState() => _MemberDetailSheetState();
}

class _MemberDetailSheetState extends State<MemberDetailSheet> {
  double _xRatio = 0.5;

  MemberStation _stationAt(double ratio) {
    final sts = widget.memberResult.stations;
    var best = sts.first;
    var bestDiff = (best.xRatio - ratio).abs();
    for (final s in sts) {
      final d = (s.xRatio - ratio).abs();
      if (d < bestDiff) {
        bestDiff = d;
        best = s;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final mr = widget.memberResult;
    final u = widget.units;
    final isFrame = widget.mode == AnalysisMode.frame;
    final st = _stationAt(_xRatio);

    return CupertinoPageScaffold(
      backgroundColor: AppColors.groupedBg,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: AppColors.cardBg,
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
        middle: Text(
          'Member ${m.displayLabel} (N${m.startNodeId} → N${m.endNodeId})',
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Scrubber readout card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Section x = ${u.formatLength(st.x, decimals: 2)} of ${u.formatLength(mr.length, decimals: 2)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                          fontFeatures: AppTypography.tabular,
                        ),
                      ),
                      Text(
                        '${(st.xRatio * 100).round()}%',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                          fontFeatures: AppTypography.tabular,
                        ),
                      ),
                    ],
                  ),
                  CupertinoSlider(
                    value: _xRatio,
                    onChanged: (v) => setState(() => _xRatio = v),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _MetricPill(
                        label: 'Axial N',
                        value: u.formatForce(st.axial, decimals: 2),
                        color: st.axial >= 0
                            ? AppColors.tension
                            : AppColors.compression,
                      ),
                      if (isFrame) ...[
                        _MetricPill(
                          label: 'Shear V',
                          value: u.formatForce(st.shear, decimals: 2),
                          color: AppColors.shear,
                        ),
                        _MetricPill(
                          label: 'Moment M',
                          value: u.formatMoment(st.moment, decimals: 2),
                          color: AppColors.moment,
                        ),
                        _MetricPill(
                          label: 'Deflection δ',
                          value: u.formatDisplacement(st.localV, decimals: 3),
                          color: AppColors.deformed,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            _DiagramCard(
              title: 'Axial Force Diagram — N(x) [${u.forceUnit}]',
              subtitle: mr.isTension
                  ? 'Tension (+) · Peak ${u.formatForce(mr.maxAbsAxial)}'
                  : mr.isCompression
                      ? 'Compression (−) · Peak ${u.formatForce(mr.maxAbsAxial)}'
                      : 'Zero axial force',
              color: mr.isTension ? AppColors.tension : AppColors.compression,
              stations: mr.stations,
              valueOf: (s) => u.forceFromSI(s.axial),
              cursorRatio: st.xRatio,
              flipSign: false,
            ),
            if (isFrame) ...[
              const SizedBox(height: 12),
              _DiagramCard(
                title: 'Shear Force Diagram — V(x) [${u.forceUnit}]',
                subtitle: 'Peak |V| = ${u.formatForce(mr.maxAbsShear)}',
                color: AppColors.shear,
                stations: mr.stations,
                valueOf: (s) => u.forceFromSI(s.shear),
                cursorRatio: st.xRatio,
                flipSign: false,
              ),
              const SizedBox(height: 12),
              _DiagramCard(
                title: 'Bending Moment Diagram — M(x) [${u.momentUnit}]',
                subtitle:
                    'M+ = ${u.formatMoment(mr.maxPositiveMoment)}  ·  M− = ${u.formatMoment(mr.maxNegativeMoment)} (sagging drawn down)',
                color: AppColors.moment,
                stations: mr.stations,
                valueOf: (s) => u.momentFromSI(s.moment),
                cursorRatio: st.xRatio,
                flipSign: true,
              ),
              const SizedBox(height: 12),
              _DiagramCard(
                title: 'Transverse Deflection — v\'(x) [${u.displacementUnit}]',
                subtitle:
                    'Max |δ| = ${u.formatDisplacement(mr.maxTransverseDeflection, decimals: 3)}',
                color: AppColors.deformed,
                stations: mr.stations,
                valueOf: (s) => u.displacementFromSI(s.localV),
                cursorRatio: st.xRatio,
                flipSign: false,
              ),
            ],
            const SizedBox(height: 12),

            // Element equation recap
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MEMBER EQUATIONS & PARAMETERS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'L = ${u.formatLength(mr.length, decimals: 3)}   '
                    'θ = ${u.formatNum(mr.trace.angleDeg, decimals: 2)}°   '
                    'cos θ = ${u.formatNum(mr.cosTheta, decimals: 4)}   '
                    'sin θ = ${u.formatNum(mr.sinTheta, decimals: 4)}\n'
                    'E = ${u.formatModulus(m.modulusE)}   '
                    'A = ${u.formatArea(m.areaA)}'
                    '${isFrame ? '   I = ${u.formatInertia(m.inertiaI)}' : ''}\n'
                    'End forces recovered via {f\'} = [k\'] [T] {u} + {q_f}',
                    style: AppTypography.mono.copyWith(fontSize: 11.2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: AppTypography.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagramCard extends StatelessWidget {
  const _DiagramCard({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.stations,
    required this.valueOf,
    required this.cursorRatio,
    required this.flipSign,
  });

  final String title;
  final String subtitle;
  final Color color;
  final List<MemberStation> stations;
  final double Function(MemberStation) valueOf;
  final double cursorRatio;
  final bool flipSign;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11.5,
              color: color,
              fontWeight: FontWeight.w600,
              fontFeatures: AppTypography.tabular,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 118,
            width: double.infinity,
            child: CustomPaint(
              painter: _MiniDiagramPainter(
                stations: stations,
                valueOf: valueOf,
                color: color,
                cursorRatio: cursorRatio,
                flipSign: flipSign,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniDiagramPainter extends CustomPainter {
  const _MiniDiagramPainter({
    required this.stations,
    required this.valueOf,
    required this.color,
    required this.cursorRatio,
    required this.flipSign,
  });

  final List<MemberStation> stations;
  final double Function(MemberStation) valueOf;
  final Color color;
  final double cursorRatio;
  final bool flipSign;

  @override
  void paint(Canvas canvas, Size size) {
    const padX = 14.0;
    const padY = 18.0;
    final w = size.width - padX * 2;
    final midY = size.height * 0.5;
    final halfH = (size.height - padY * 2) * 0.5;

    // Baseline
    canvas.drawLine(
      Offset(padX, midY),
      Offset(padX + w, midY),
      Paint()
        ..color = AppColors.inkMuted.withValues(alpha: 0.7)
        ..strokeWidth = 1.2,
    );

    var maxAbs = 0.0;
    for (final s in stations) {
      final v = valueOf(s).abs();
      if (v > maxAbs) maxAbs = v;
    }
    final scale = maxAbs < 1e-9 ? 0.0 : halfH / maxAbs;
    final sign = flipSign ? 1.0 : -1.0;

    final path = Path()..moveTo(padX, midY);
    final line = Path();
    for (var i = 0; i < stations.length; i++) {
      final s = stations[i];
      final x = padX + s.xRatio * w;
      final y = midY + valueOf(s) * scale * sign;
      path.lineTo(x, y);
      if (i == 0) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
    }
    path
      ..lineTo(padX + w, midY)
      ..close();

    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.16));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Cursor line
    final cx = padX + cursorRatio * w;
    canvas.drawLine(
      Offset(cx, 6),
      Offset(cx, size.height - 6),
      Paint()
        ..color = AppColors.accent.withValues(alpha: 0.5)
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniDiagramPainter old) => true;
}
