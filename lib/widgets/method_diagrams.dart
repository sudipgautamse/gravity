/// Interactive vector diagrams for Moment-Area (M/EI curvature, centroids,
/// tangent & tangential deviation) and Graphical Method (External Force Polygon
/// & Maxwell-Cremona joint equilibrium polygons).
library;

import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/unit_system.dart';
import '../solver/solution_methods.dart';
import '../theme/ios_theme.dart';

// ---------------------------------------------------------------------------
// 1. Moment-Area Diagram Card (M/EI + Centroids + Elastic Tangent t_{B/A})
// ---------------------------------------------------------------------------

class MomentAreaDiagramCard extends StatelessWidget {
  const MomentAreaDiagramCard({
    super.key,
    required this.data,
    required this.units,
  });

  final MomentAreaMemberData data;
  final UnitConverter units;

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'M(x)/EI Curvature & Tangential Deviation — ${data.label}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                'L = ${units.formatLength(data.length, decimals: 2)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSecondary,
                  fontFeatures: AppTypography.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 225,
            child: CustomPaint(
              painter: _MomentAreaPainter(data: data, units: units),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _StatPill(
                label: 'θ_{B/A} = A_net',
                value: '${(data.thetaBA * 1000).toStringAsFixed(3)} mrad',
                color: AppColors.accent,
              ),
              _StatPill(
                label: 't_{B/A}',
                value: units.formatDisplacement(data.tBA, decimals: 3),
                color: AppColors.moment,
              ),
              _StatPill(
                label: 't_{A/B}',
                value: units.formatDisplacement(data.tAB, decimals: 3),
                color: AppColors.deformed,
              ),
              _StatPill(
                label: 'v(L/2)',
                value: units.formatDisplacement(data.midDefl, decimals: 3),
                color: AppColors.success,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MomentAreaPainter extends CustomPainter {
  _MomentAreaPainter({required this.data, required this.units});
  final MomentAreaMemberData data;
  final UnitConverter units;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 22.0;
    const padR = 22.0;
    final w = size.width - padL - padR;
    if (w <= 20 || data.samples.length < 2) return;

    // Top band: M/EI curvature diagram
    final topBaseY = size.height * 0.30;
    final topAmp = size.height * 0.21;

    // Axis line for M/EI
    canvas.drawLine(
      Offset(padL, topBaseY),
      Offset(padL + w, topBaseY),
      Paint()
        ..color = AppColors.axisLine
        ..strokeWidth = 1.4,
    );

    _drawText(
      canvas,
      'M/EI',
      Offset(padL, 2),
      TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: AppColors.inkMuted,
      ),
    );
    _drawText(
      canvas,
      'N${data.startNodeId} (A)',
      Offset(padL, topBaseY + topAmp + 2),
      TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: AppColors.inkSecondary),
    );
    _drawText(
      canvas,
      'N${data.endNodeId} (B)',
      Offset(padL + w - 34, topBaseY + topAmp + 2),
      TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: AppColors.inkSecondary),
    );

    final maxK = data.maxAbsCurvature;
    if (maxK > 1e-14) {
      // Draw filled positive and negative regions cleanly
      final posPath = Path();
      final negPath = Path();
      final strokePath = Path();
      posPath.moveTo(padL, topBaseY);
      negPath.moveTo(padL, topBaseY);

      for (var i = 0; i < data.samples.length; i++) {
        final s = data.samples[i];
        final x = padL + s.xRatio * w;
        final dy = (s.curvature / maxK) * topAmp; // +M/EI drawn upward (concave up)
        final y = topBaseY - dy;

        if (i == 0) {
          strokePath.moveTo(x, y);
        } else {
          strokePath.lineTo(x, y);
        }
        posPath.lineTo(x, s.curvature >= 0 ? y : topBaseY);
        negPath.lineTo(x, s.curvature <= 0 ? y : topBaseY);
      }

      posPath
        ..lineTo(padL + w, topBaseY)
        ..close();
      negPath
        ..lineTo(padL + w, topBaseY)
        ..close();

      canvas.drawPath(
        posPath,
        Paint()..color = AppColors.accent.withValues(alpha: 0.22),
      );
      canvas.drawPath(
        negPath,
        Paint()..color = AppColors.moment.withValues(alpha: 0.22),
      );
      canvas.drawPath(
        strokePath,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );

      // Centroid pins for A+ and A-
      if (data.areaPos.abs() > 1e-11) {
        final cx = padL + (data.xBarPosFromA / data.length) * w;
        canvas.drawCircle(Offset(cx, topBaseY - topAmp * 0.42), 3.5, Paint()..color = AppColors.accent);
        _drawText(
          canvas,
          'A+',
          Offset(cx - 7, topBaseY - topAmp * 0.85),
          TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.accent),
        );
      }
      if (data.areaNeg.abs() > 1e-11) {
        final cx = padL + (data.xBarNegFromA / data.length) * w;
        canvas.drawCircle(Offset(cx, topBaseY + topAmp * 0.42), 3.5, Paint()..color = AppColors.moment);
        _drawText(
          canvas,
          'A−',
          Offset(cx - 7, topBaseY + topAmp * 0.52),
          TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.moment),
        );
      }

      // Contraflexure zero dots
      for (final xZero in data.pointsOfContraflexure) {
        final zx = padL + (xZero / data.length) * w;
        canvas.drawCircle(Offset(zx, topBaseY), 3.5, Paint()..color = AppColors.ink);
        canvas.drawCircle(Offset(zx, topBaseY), 1.8, Paint()..color = AppColors.cardBg);
      }
    }

    // Divider line
    final divY = size.height * 0.58;
    canvas.drawLine(
      Offset(padL, divY),
      Offset(padL + w, divY),
      Paint()
        ..color = AppColors.hairline
        ..strokeWidth = 1.0,
    );

    // Bottom band: Elastic curve + Tangent at A + t_{B/A} caliper
    _drawText(
      canvas,
      'Elastic Curve & Tangent from A',
      Offset(padL, divY + 4),
      TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: AppColors.inkMuted,
      ),
    );

    final botCenterY = size.height * 0.80;
    final botAmp = size.height * 0.14;

    // Determine scale covering both elastic curve v(x) and tangent line vA + thetaA * x
    var maxAbsY = 1e-12;
    for (final s in data.samples) {
      final tanV = data.vA + data.thetaA * s.x;
      maxAbsY = math.max(maxAbsY, s.localV.abs());
      maxAbsY = math.max(maxAbsY, tanV.abs());
    }
    final yScale = botAmp / maxAbsY;

    // Undeformed baseline
    canvas.drawLine(
      Offset(padL, botCenterY),
      Offset(padL + w, botCenterY),
      Paint()
        ..color = AppColors.inkMuted.withValues(alpha: 0.45)
        ..strokeWidth = 1.2,
    );

    // Elastic curve path
    final curvePath = Path();
    for (var i = 0; i < data.samples.length; i++) {
      final s = data.samples[i];
      final x = padL + s.xRatio * w;
      final y = botCenterY - s.localV * yScale;
      if (i == 0) {
        curvePath.moveTo(x, y);
      } else {
        curvePath.lineTo(x, y);
      }
    }
    canvas.drawPath(
      curvePath,
      Paint()
        ..color = AppColors.deformed
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // Dashed tangent line drawn at A
    final tanStart = Offset(padL, botCenterY - data.vA * yScale);
    final tanEndV = data.vA + data.thetaA * data.length;
    final tanEnd = Offset(padL + w, botCenterY - tanEndV * yScale);
    _drawDashedLine(
      canvas,
      tanStart,
      tanEnd,
      Paint()
        ..color = AppColors.moment
        ..strokeWidth = 1.6,
    );

    // Vertical tangential deviation bracket t_{B/A} at end B
    final curveEnd = Offset(padL + w, botCenterY - data.vB * yScale);
    if ((curveEnd.dy - tanEnd.dy).abs() > 3.0) {
      canvas.drawLine(
        tanEnd,
        curveEnd,
        Paint()
          ..color = AppColors.moment
          ..strokeWidth = 2.2,
      );
      canvas.drawCircle(tanEnd, 3.0, Paint()..color = AppColors.moment);
      canvas.drawCircle(curveEnd, 3.0, Paint()..color = AppColors.deformed);
      final midY = 0.5 * (tanEnd.dy + curveEnd.dy);
      _drawText(
        canvas,
        't_{B/A}',
        Offset(padL + w - 34, midY - 6),
        TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: AppColors.moment,
        ),
      );
    }

    // Point A marker
    canvas.drawCircle(tanStart, 3.5, Paint()..color = AppColors.deformed);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final diff = b - a;
    final len = diff.distance;
    if (len < 1) return;
    final dir = diff / len;
    var d = 0.0;
    while (d < len) {
      final dEnd = math.min(d + 5.5, len);
      canvas.drawLine(a + dir * d, a + dir * dEnd, paint);
      d += 9.5;
    }
  }

  void _drawText(Canvas canvas, String text, Offset pos, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _MomentAreaPainter oldDelegate) =>
      oldDelegate.data.memberId != data.memberId ||
      oldDelegate.units.system != units.system;
}

// ---------------------------------------------------------------------------
// 2. Graphical Force Polygon Card (External & Maxwell-Cremona Joint Polygons)
// ---------------------------------------------------------------------------

class ForcePolygonDiagramCard extends StatelessWidget {
  const ForcePolygonDiagramCard({
    super.key,
    required this.title,
    required this.segments,
    required this.closureError,
    required this.units,
    required this.isBalanced,
  });

  final String title;
  final List<ForcePolygonSegment> segments;
  final double closureError;
  final UnitConverter units;
  final bool isBalanced;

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isBalanced ? AppColors.successBg : AppColors.warningBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isBalanced ? 'CLOSED ✓' : 'CHECK',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isBalanced ? AppColors.successText : AppColors.warningText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 210,
            child: segments.isEmpty
                ? Center(
                    child: Text(
                      'No non-zero force vectors at this joint.',
                      style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                    ),
                  )
                : CustomPaint(
                    painter: _ForcePolygonPainter(
                      segments: segments,
                      units: units,
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              _LegendDot(color: AppColors.load, label: 'Load'),
              _LegendDot(color: AppColors.reaction, label: 'Reaction'),
              _LegendDot(color: AppColors.tension, label: 'Tension (T)'),
              _LegendDot(color: AppColors.compression, label: 'Compression (C)'),
              Text(
                'Closure |ΔF| = ${units.formatForce(closureError, decimals: 3)}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSecondary,
                  fontFeatures: AppTypography.tabular,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ForcePolygonPainter extends CustomPainter {
  _ForcePolygonPainter({required this.segments, required this.units});
  final List<ForcePolygonSegment> segments;
  final UnitConverter units;

  @override
  void paint(Canvas canvas, Size size) {
    // Walk head-to-tail in force space (Y up)
    final pts = <Offset>[Offset.zero];
    var cur = Offset.zero;
    for (final s in segments) {
      cur = cur + Offset(s.fx, s.fy);
      pts.add(cur);
    }

    var minX = pts.first.dx;
    var maxX = pts.first.dx;
    var minY = pts.first.dy;
    var maxY = pts.first.dy;
    for (final p in pts) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }

    final spanX = math.max(maxX - minX, 1e-6);
    final spanY = math.max(maxY - minY, 1e-6);
    const pad = 34.0;
    final availW = math.max(size.width - pad * 2, 20.0);
    final availH = math.max(size.height - pad * 2, 20.0);

    // Handle purely vertical/collinear polygons gracefully
    final isCollinearX = (maxX - minX) < spanY * 0.02;
    final isCollinearY = (maxY - minY) < spanX * 0.02;
    final scale = isCollinearX
        ? availH / spanY
        : isCollinearY
            ? availW / spanX
            : math.min(availW / spanX, availH / spanY);

    final cx = 0.5 * (minX + maxX);
    final cy = 0.5 * (minY + maxY);

    Offset toScreen(Offset f) => Offset(
          size.width * 0.5 + (f.dx - cx) * scale,
          size.height * 0.5 - (f.dy - cy) * scale,
        );

    // Draw subtle grid background
    final gridPaint = Paint()
      ..color = AppColors.hairline
      ..strokeWidth = 0.8;
    canvas.drawLine(Offset(0, size.height * 0.5), Offset(size.width, size.height * 0.5), gridPaint);
    canvas.drawLine(Offset(size.width * 0.5, 0), Offset(size.width * 0.5, size.height), gridPaint);

    // If all vectors are collinear (e.g. vertical beam loads + reactions),
    // offset reactions slightly horizontally so both directions remain clearly visible.
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg.magnitude < 1e-6) continue;
      final isReact = seg.kind == ForceSegmentKind.reaction;
      final sideShift = (isCollinearX && isReact)
          ? const Offset(10, 0)
          : (isCollinearX ? const Offset(-10, 0) : Offset.zero);
      final vertShift = (isCollinearY && isReact)
          ? const Offset(0, 10)
          : (isCollinearY ? const Offset(0, -10) : Offset.zero);

      final p1 = toScreen(pts[i]) + sideShift + vertShift;
      final p2 = toScreen(pts[i + 1]) + sideShift + vertShift;

      Color color;
      switch (seg.kind) {
        case ForceSegmentKind.appliedLoad:
          color = AppColors.load;
        case ForceSegmentKind.reaction:
          color = AppColors.reaction;
        case ForceSegmentKind.memberForce:
          color = seg.isTension == true
              ? AppColors.tension
              : (seg.isTension == false ? AppColors.compression : AppColors.inkMuted);
      }

      _drawArrow(canvas, p1, p2, color);
      canvas.drawCircle(p1, 2.8, Paint()..color = color);

      final mid = (p1 + p2) * 0.5;
      final dir = p2 - p1;
      final len = dir.distance;
      final perp = len > 1e-3 ? Offset(-dir.dy / len, dir.dx / len) : const Offset(0, -1);
      final side = (i.isEven ? 1.0 : -1.0) * 14.0;
      final label = '${seg.bowLabel} (${units.formatNum(units.forceFromSI(seg.magnitude), decimals: 1)})';
      _drawBadge(canvas, label, mid + perp * side, color);
    }

    // Origin marker
    final origin = toScreen(Offset.zero);
    canvas.drawCircle(origin, 4.5, Paint()..color = AppColors.ink);
    canvas.drawCircle(origin, 2.2, Paint()..color = AppColors.cardBg);
  }

  void _drawArrow(Canvas canvas, Offset a, Offset b, Color color) {
    final diff = b - a;
    final len = diff.distance;
    if (len < 1) return;
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    final dir = diff / len;
    final headLen = math.min(8.5, len * 0.4);
    final perp = Offset(-dir.dy, dir.dx);
    final tip = b;
    final left = tip - dir * headLen + perp * (headLen * 0.48);
    final right = tip - dir * headLen - perp * (headLen * 0.48);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(left.dx, left.dy)
        ..lineTo(right.dx, right.dy)
        ..close(),
      Paint()..color = color,
    );
  }

  void _drawBadge(Canvas canvas, String text, Offset center, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 9.2,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: AppTypography.tabular,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = Rect.fromCenter(
      center: center,
      width: tp.width + 6,
      height: tp.height + 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..color = AppColors.cardBg.withValues(alpha: 0.90),
    );
    tp.paint(canvas, Offset(rect.left + 3, rect.top + 1));
  }

  @override
  bool shouldRepaint(covariant _ForcePolygonPainter oldDelegate) =>
      oldDelegate.segments != segments || oldDelegate.units.system != units.system;
}

class _StatPill extends StatelessWidget {
  const _StatPill({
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSecondary,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: AppTypography.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSecondary,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Daryl L. Logan Graphical Transformation Card (x,y -> x',y', C, S, {d'})
// ---------------------------------------------------------------------------

class LoganTransformDiagramCard extends StatelessWidget {
  const LoganTransformDiagramCard({
    super.key,
    required this.data,
    required this.units,
  });

  final LoganGraphicalMemberData data;
  final UnitConverter units;

  @override
  Widget build(BuildContext context) {
    // Pick whichever end node has non-zero displacement so the projection vector
    // is always illustrative (e.g., if Node 1 is pinned/fixed at (0,0)).
    final d1Mag = math.sqrt(data.u1 * data.u1 + data.v1 * data.v1);
    final d2Mag = math.sqrt(data.u2 * data.u2 + data.v2 * data.v2);
    final useEnd = d1Mag < 1e-9 && d2Mag > 1e-9;
    final nodeLabel = useEnd ? 'N${data.endNodeId}' : 'N${data.startNodeId}';
    final uDisp = useEnd ? data.u2 : data.u1;
    final vDisp = useEnd ? data.v2 : data.v1;
    final uLoc = useEnd ? data.u2Local : data.u1Local;
    final vLoc = useEnd ? data.v2Local : data.v1Local;

    return Container(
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
            children: [
              Expanded(
                child: Text(
                  'Logan Graphical Axes & Vector Projection — ${data.label}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                'θ = ${data.angleDeg.toStringAsFixed(1)}°',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent,
                  fontFeatures: AppTypography.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: CustomPaint(
              painter: _LoganTransformPainter(
                data: data,
                nodeLabel: nodeLabel,
                uGlobal: uDisp,
                vGlobal: vDisp,
                uLocal: uLoc,
                vLocal: vLoc,
                units: units,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _StatPill(
                label: 'C = cos θ',
                value: data.cosTheta.toStringAsFixed(4),
                color: AppColors.accent,
              ),
              _StatPill(
                label: 'S = sin θ',
                value: data.sinTheta.toStringAsFixed(4),
                color: AppColors.moment,
              ),
              _StatPill(
                label: 'u\' ($nodeLabel)',
                value: units.formatDisplacement(uLoc, decimals: 3),
                color: AppColors.tension,
              ),
              _StatPill(
                label: 'v\' ($nodeLabel)',
                value: units.formatDisplacement(vLoc, decimals: 3),
                color: AppColors.deformed,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LoganTransformPainter extends CustomPainter {
  _LoganTransformPainter({
    required this.data,
    required this.nodeLabel,
    required this.uGlobal,
    required this.vGlobal,
    required this.uLocal,
    required this.vLocal,
    required this.units,
  });

  final LoganGraphicalMemberData data;
  final String nodeLabel;
  final double uGlobal;
  final double vGlobal;
  final double uLocal;
  final double vLocal;
  final UnitConverter units;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width * 0.42, size.height * 0.56);
    final axisLen = math.min(size.width, size.height) * 0.37;
    final c = data.cosTheta;
    final s = data.sinTheta;

    // 1. Global x, y axes (dashed)
    final gPaint = Paint()
      ..color = AppColors.inkMuted.withValues(alpha: 0.55)
      ..strokeWidth = 1.2;
    _drawDashedLine(canvas, Offset(origin.dx - axisLen * 0.55, origin.dy),
        Offset(origin.dx + axisLen * 1.15, origin.dy), gPaint);
    _drawDashedLine(canvas, Offset(origin.dx, origin.dy + axisLen * 0.55),
        Offset(origin.dx, origin.dy - axisLen * 0.95), gPaint);
    _drawLabel(canvas, '+x', Offset(origin.dx + axisLen * 1.18, origin.dy - 6),
        AppColors.inkMuted, 10);
    _drawLabel(canvas, '+y', Offset(origin.dx - 7, origin.dy - axisLen * 1.07),
        AppColors.inkMuted, 10);

    // Local axis screen unit vectors (+x' = (c, -s), +y' = (-s, -c))
    final ux = Offset(c, -s);
    final uy = Offset(-s, -c);

    // 2. Right-triangle legs Δx = C·L and Δy = S·L showing graphical C, S
    final memberTip = origin + ux * (axisLen * 0.90);
    final corner = Offset(memberTip.dx, origin.dy);
    final triPaint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.28)
      ..strokeWidth = 1.3;
    _drawDashedLine(canvas, memberTip, corner, triPaint);
    if (c.abs() > 0.15 && s.abs() > 0.15) {
      _drawLabel(
        canvas,
        'C=${c.toStringAsFixed(2)}',
        Offset(0.5 * (origin.dx + corner.dx) - 18, origin.dy + (s >= 0 ? 4 : -14)),
        AppColors.accent,
        9.0,
      );
      _drawLabel(
        canvas,
        'S=${s.toStringAsFixed(2)}',
        Offset(corner.dx + (c >= 0 ? 4 : -42), 0.5 * (corner.dy + memberTip.dy) - 6),
        AppColors.moment,
        9.0,
      );
    }

    // 3. Local x' and y' axes
    _drawArrow(canvas, origin, origin + ux * (axisLen * 1.02), AppColors.accent, 2.3);
    _drawArrow(canvas, origin, origin + uy * (axisLen * 0.78), AppColors.moment, 1.9);
    _drawLabel(
      canvas,
      "x'",
      origin + ux * (axisLen * 1.12) - const Offset(5, 6),
      AppColors.accent,
      11,
    );
    _drawLabel(
      canvas,
      "y'",
      origin + uy * (axisLen * 0.89) - const Offset(5, 6),
      AppColors.moment,
      11,
    );

    // 4. Angle arc θ CCW from global +x to local +x'
    final angleRad = math.atan2(s, c); // CCW from +x
    if (angleRad.abs() > 0.03) {
      final arcR = 26.0;
      canvas.drawArc(
        Rect.fromCircle(center: origin, radius: arcR),
        0,
        -angleRad, // negative sweep on screen = CCW
        false,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final midAng = angleRad * 0.5;
      final labelPt = origin + Offset(math.cos(midAng), -math.sin(midAng)) * (arcR + 12);
      _drawLabel(canvas, 'θ', labelPt - const Offset(4, 6), AppColors.accent, 10.5);
    }

    // 5. Displacement vector d = (u, v) projected orthogonally onto (x', y')
    final dMag = math.sqrt(uGlobal * uGlobal + vGlobal * vGlobal);
    if (dMag > 1e-12) {
      final vecScale = (axisLen * 0.62) / dMag;
      final dTip = origin + Offset(uGlobal * vecScale, -vGlobal * vecScale);
      final pX = origin + ux * (uLocal * vecScale);
      final pY = origin + uy * (vLocal * vecScale);

      final projPaint = Paint()
        ..color = AppColors.deformed.withValues(alpha: 0.55)
        ..strokeWidth = 1.2;
      _drawDashedLine(canvas, dTip, pX, projPaint);
      _drawDashedLine(canvas, dTip, pY, projPaint);

      _drawArrow(canvas, origin, dTip, AppColors.deformed, 2.5);
      canvas.drawCircle(pX, 3.0, Paint()..color = AppColors.tension);
      canvas.drawCircle(pY, 3.0, Paint()..color = AppColors.deformed);
      _drawLabel(
        canvas,
        'd($nodeLabel)',
        dTip + const Offset(5, -7),
        AppColors.deformed,
        9.5,
      );
    } else {
      _drawLabel(
        canvas,
        'Fixed/pinned end (d = 0)',
        Offset(10, 8),
        AppColors.inkMuted,
        9.5,
      );
    }

    // Origin joint dot
    canvas.drawCircle(origin, 4.2, Paint()..color = AppColors.ink);
    canvas.drawCircle(origin, 2.0, Paint()..color = AppColors.cardBg);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final diff = b - a;
    final len = diff.distance;
    if (len < 1) return;
    final dir = diff / len;
    var d = 0.0;
    while (d < len) {
      canvas.drawLine(a + dir * d, a + dir * math.min(d + 5.0, len), paint);
      d += 8.5;
    }
  }

  void _drawArrow(Canvas canvas, Offset a, Offset b, Color color, double width) {
    final diff = b - a;
    final len = diff.distance;
    if (len < 1) return;
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    final dir = diff / len;
    final head = math.min(8.0, len * 0.35);
    final perp = Offset(-dir.dy, dir.dx);
    canvas.drawPath(
      Path()
        ..moveTo(b.dx, b.dy)
        ..lineTo(b.dx - dir.dx * head + perp.dx * (head * 0.48),
            b.dy - dir.dy * head + perp.dy * (head * 0.48))
        ..lineTo(b.dx - dir.dx * head - perp.dx * (head * 0.48),
            b.dy - dir.dy * head - perp.dy * (head * 0.48))
        ..close(),
      Paint()..color = color,
    );
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset pos,
    Color color,
    double size,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: AppTypography.tabular,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _LoganTransformPainter oldDelegate) =>
      oldDelegate.data.memberId != data.memberId ||
      oldDelegate.units.system != units.system;
}
