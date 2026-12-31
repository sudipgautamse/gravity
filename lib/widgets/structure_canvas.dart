/// Interactive pan/zoom 2D drafting canvas with live structural overlays:
/// supports, nodal/member loads, Axial (N), Shear (V), Bending Moment (M),
/// Deformed Shape (Hermite cubic), and Reaction vectors.
library;

import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import '../theme/ios_theme.dart';

class StructureCanvas extends StatefulWidget {
  const StructureCanvas({
    super.key,
    required this.model,
    required this.result,
    required this.units,
    required this.tool,
    required this.diagramMode,
    required this.showReactions,
    required this.showLoads,
    required this.showLabels,
    required this.selectedNodeId,
    required this.selectedMemberId,
    required this.pendingStartNodeId,
    required this.onSelectNode,
    required this.onSelectMember,
    required this.onClearSelection,
    required this.onAddNode,
    required this.onConnectNodes,
    required this.onDeleteNode,
    required this.onDeleteMember,
    required this.onMoveNode,
    required this.onMoveNodeStart,
    required this.fitSignal,
    this.zoomInSignal = 0,
    this.zoomOutSignal = 0,
    this.deformationScale = 1.0,
    this.gridSnapSI = 0.5,
  });

  final StructuralModel model;
  final AnalysisResult result;
  final UnitConverter units;
  final EditorTool tool;
  final DiagramMode diagramMode;
  final bool showReactions;
  final bool showLoads;
  final bool showLabels;
  final int? selectedNodeId;
  final int? selectedMemberId;
  final int? pendingStartNodeId;
  final ValueChanged<int> onSelectNode;
  final ValueChanged<int> onSelectMember;
  final VoidCallback onClearSelection;
  final void Function(double xSI, double ySI) onAddNode;
  final void Function(int startId, int endId) onConnectNodes;
  final ValueChanged<int> onDeleteNode;
  final ValueChanged<int> onDeleteMember;
  final void Function(int nodeId, double xSI, double ySI) onMoveNode;
  final VoidCallback onMoveNodeStart;
  final int fitSignal;
  final int zoomInSignal;
  final int zoomOutSignal;
  final double deformationScale;
  final double gridSnapSI;

  @override
  State<StructureCanvas> createState() => _StructureCanvasState();
}

class _StructureCanvasState extends State<StructureCanvas> {
  // World (meters) <-> Screen (px) transform:
  // screen = center + (world - camCenter) * (scale, -scale)
  Offset _camCenter = const Offset(3, 2);
  double _scale = 50.0; // px per meter
  bool _hasFitted = false;
  Size _lastSize = Size.zero;

  // Gesture state
  double _startScale = 50.0;
  Offset _startCamCenter = Offset.zero;
  Offset _startFocal = Offset.zero;
  int? _draggingNodeId;
  Offset? _hoverWorld;

  @override
  void didUpdateWidget(covariant StructureCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fitSignal != widget.fitSignal && _lastSize != Size.zero) {
      _fitToBounds(_lastSize);
    } else if (oldWidget.zoomInSignal != widget.zoomInSignal) {
      setState(() => _scale = (_scale * 1.25).clamp(8.0, 260.0));
    } else if (oldWidget.zoomOutSignal != widget.zoomOutSignal) {
      setState(() => _scale = (_scale * 0.8).clamp(8.0, 260.0));
    }
  }

  Offset _worldToScreen(double wx, double wy, Size size) {
    return Offset(
      size.width * 0.5 + (wx - _camCenter.dx) * _scale,
      size.height * 0.5 - (wy - _camCenter.dy) * _scale,
    );
  }

  Offset _screenToWorld(Offset sp, Size size) {
    return Offset(
      _camCenter.dx + (sp.dx - size.width * 0.5) / _scale,
      _camCenter.dy - (sp.dy - size.height * 0.5) / _scale,
    );
  }

  double _snap(double vSI) {
    final stepDisplay = widget.units.isSI ? 0.5 : 1.0; // 0.5 m or 1 ft
    final vDisplay = widget.units.lengthFromSI(vSI);
    final snappedDisplay = (vDisplay / stepDisplay).round() * stepDisplay;
    return widget.units.lengthToSI(snappedDisplay);
  }

  void _fitToBounds(Size size) {
    if (size.width <= 1 || size.height <= 1) return;
    if (widget.model.nodes.isEmpty) {
      _camCenter = const Offset(3, 2);
      _scale = 50;
      return;
    }

    var minX = widget.model.nodes.first.x;
    var maxX = minX;
    var minY = widget.model.nodes.first.y;
    var maxY = minY;
    for (final n in widget.model.nodes) {
      minX = math.min(minX, n.x);
      maxX = math.max(maxX, n.x);
      minY = math.min(minY, n.y);
      maxY = math.max(maxY, n.y);
    }

    final spanX = math.max(2.0, maxX - minX);
    final spanY = math.max(2.0, maxY - minY);
    final padW = math.max(60.0, size.width * 0.22);
    final padH = math.max(110.0, size.height * 0.28);
    final availW = math.max(60.0, size.width - padW * 2);
    final availH = math.max(60.0, size.height - padH * 2);
    final fitScale = math.min(availW / spanX, availH / spanY).clamp(8.0, 220.0);

    setState(() {
      _camCenter = Offset((minX + maxX) * 0.5, (minY + maxY) * 0.5);
      _scale = fitScale;
      _hasFitted = true;
    });
  }

  int? _hitTestNode(Offset localPos, Size size) {
    int? bestId;
    var bestDist = 26.0;
    for (final n in widget.model.nodes) {
      final sp = _worldToScreen(n.x, n.y, size);
      final d = (sp - localPos).distance;
      if (d < bestDist) {
        bestDist = d;
        bestId = n.id;
      }
    }
    return bestId;
  }

  int? _hitTestMember(Offset localPos, Size size) {
    int? bestId;
    var bestDist = 18.0;
    for (final m in widget.model.members) {
      final n1 = widget.model.nodeById(m.startNodeId);
      final n2 = widget.model.nodeById(m.endNodeId);
      if (n1 == null || n2 == null) continue;
      final a = _worldToScreen(n1.x, n1.y, size);
      final b = _worldToScreen(n2.x, n2.y, size);
      final d = _distanceToSegment(localPos, a, b);
      if (d < bestDist) {
        bestDist = d;
        bestId = m.id;
      }
    }
    return bestId;
  }

  double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq < 1e-6) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq)
        .clamp(0.0, 1.0);
    final proj = Offset(a.dx + t * ab.dx, a.dy + t * ab.dy);
    return (p - proj).distance;
  }

  void _handleTapUp(TapUpDetails details, Size size) {
    final pos = details.localPosition;
    final hitNode = _hitTestNode(pos, size);
    final hitMember = hitNode == null ? _hitTestMember(pos, size) : null;

    switch (widget.tool) {
      case EditorTool.select:
        if (hitNode != null) {
          widget.onSelectNode(hitNode);
        } else if (hitMember != null) {
          widget.onSelectMember(hitMember);
        } else {
          widget.onClearSelection();
        }
      case EditorTool.addNode:
        if (hitNode != null) {
          widget.onSelectNode(hitNode);
        } else {
          final w = _screenToWorld(pos, size);
          widget.onAddNode(_snap(w.dx), _snap(w.dy));
        }
      case EditorTool.addMember:
        if (hitNode != null) {
          if (widget.pendingStartNodeId == null) {
            widget.onSelectNode(hitNode);
          } else if (widget.pendingStartNodeId != hitNode) {
            widget.onConnectNodes(widget.pendingStartNodeId!, hitNode);
          } else {
            widget.onClearSelection();
          }
        } else {
          // Allow tapping empty grid to auto-add a node & connect from pending.
          final w = _screenToWorld(pos, size);
          widget.onAddNode(_snap(w.dx), _snap(w.dy));
        }
      case EditorTool.delete:
        if (hitNode != null) {
          widget.onDeleteNode(hitNode);
        } else if (hitMember != null) {
          widget.onDeleteMember(hitMember);
        }
    }
  }

  void _handleScaleStart(ScaleStartDetails details, Size size) {
    _startScale = _scale;
    _startCamCenter = _camCenter;
    _startFocal = details.localFocalPoint;

    if (details.pointerCount == 1 && widget.tool == EditorTool.select) {
      final hitNode = _hitTestNode(details.localFocalPoint, size);
      if (hitNode != null && hitNode == widget.selectedNodeId) {
        _draggingNodeId = hitNode;
        widget.onMoveNodeStart();
        return;
      }
    }
    _draggingNodeId = null;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details, Size size) {
    if (_draggingNodeId != null && details.pointerCount == 1) {
      final w = _screenToWorld(details.localFocalPoint, size);
      widget.onMoveNode(_draggingNodeId!, _snap(w.dx), _snap(w.dy));
      return;
    }

    final newScale = (_startScale * details.scale).clamp(8.0, 260.0);
    final focalWorldStart = Offset(
      _startCamCenter.dx + (_startFocal.dx - size.width * 0.5) / _startScale,
      _startCamCenter.dy - (_startFocal.dy - size.height * 0.5) / _startScale,
    );
    final newCenter = Offset(
      focalWorldStart.dx - (details.localFocalPoint.dx - size.width * 0.5) / newScale,
      focalWorldStart.dy + (details.localFocalPoint.dy - size.height * 0.5) / newScale,
    );

    setState(() {
      _scale = newScale;
      _camCenter = newCenter;
    });
  }

  void _handlePointerSignal(PointerSignalEvent event, Size size) {
    double? zoomFactor;
    if (event is PointerScrollEvent) {
      zoomFactor = event.scrollDelta.dy > 0 ? 0.9 : 1.11;
    } else if (event is PointerScaleEvent) {
      zoomFactor = event.scale;
    }
    if (zoomFactor != null) {
      final newScale = (_scale * zoomFactor).clamp(8.0, 260.0);
      final worldAtCursor = _screenToWorld(event.localPosition, size);
      setState(() {
        _scale = newScale;
        _camCenter = Offset(
          worldAtCursor.dx - (event.localPosition.dx - size.width * 0.5) / newScale,
          worldAtCursor.dy + (event.localPosition.dy - size.height * 0.5) / newScale,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          if (size != _lastSize) {
            final shouldAutoFit = !_hasFitted && size.width > 10 && size.height > 10;
            _lastSize = size;
            if (shouldAutoFit) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _fitToBounds(size);
              });
            }
          }

          return Listener(
            onPointerSignal: (e) => _handlePointerSignal(e, size),
            child: MouseRegion(
              onHover: (e) {
                if (widget.tool == EditorTool.addMember &&
                    widget.pendingStartNodeId != null) {
                  setState(() {
                    _hoverWorld = _screenToWorld(e.localPosition, size);
                  });
                }
              },
              onExit: (_) {
                if (_hoverWorld != null) setState(() => _hoverWorld = null);
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _handleTapUp(d, size),
                onScaleStart: (d) => _handleScaleStart(d, size),
                onScaleUpdate: (d) => _handleScaleUpdate(d, size),
                onScaleEnd: (_) => _draggingNodeId = null,
                child: CustomPaint(
                  size: size,
                  painter: _StructurePainter(
                    model: widget.model,
                    result: widget.result,
                    units: widget.units,
                    diagramMode: widget.diagramMode,
                    showReactions: widget.showReactions,
                    showLoads: widget.showLoads,
                    showLabels: widget.showLabels,
                    selectedNodeId: widget.selectedNodeId,
                    selectedMemberId: widget.selectedMemberId,
                    pendingStartNodeId: widget.pendingStartNodeId,
                    hoverWorld: _hoverWorld,
                    camCenter: _camCenter,
                    scale: _scale,
                    deformationScale: widget.deformationScale,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StructurePainter extends CustomPainter {
  const _StructurePainter({
    required this.model,
    required this.result,
    required this.units,
    required this.diagramMode,
    required this.showReactions,
    required this.showLoads,
    required this.showLabels,
    required this.selectedNodeId,
    required this.selectedMemberId,
    required this.pendingStartNodeId,
    required this.hoverWorld,
    required this.camCenter,
    required this.scale,
    required this.deformationScale,
  });

  final StructuralModel model;
  final AnalysisResult result;
  final UnitConverter units;
  final DiagramMode diagramMode;
  final bool showReactions;
  final bool showLoads;
  final bool showLabels;
  final int? selectedNodeId;
  final int? selectedMemberId;
  final int? pendingStartNodeId;
  final Offset? hoverWorld;
  final Offset camCenter;
  final double scale;
  final double deformationScale;

  Offset _toScreen(double wx, double wy, Size size) => Offset(
        size.width * 0.5 + (wx - camCenter.dx) * scale,
        size.height * 0.5 - (wy - camCenter.dy) * scale,
      );

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Background fill
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.canvasBg,
    );

    // 2. Adaptive drafting grid
    _drawGrid(canvas, size);

    // 3. Diagram overlays (shapes behind members; labels drawn last on top)
    final deferredBadges = <VoidCallback>[];
    if (result.isSuccess &&
        diagramMode != DiagramMode.none &&
        diagramMode != DiagramMode.deformed) {
      _drawDiagrams(canvas, size, deferredBadges);
    }

    // 4. Pending member rubber-band preview
    if (pendingStartNodeId != null && hoverWorld != null) {
      final start = model.nodeById(pendingStartNodeId!);
      if (start != null) {
        final p1 = _toScreen(start.x, start.y, size);
        final p2 = _toScreen(hoverWorld!.dx, hoverWorld!.dy, size);
        canvas.drawLine(
          p1,
          p2,
          Paint()
            ..color = AppColors.accent.withValues(alpha: 0.55)
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    // 5. Original structural members (dashed ghost if deformed mode active)
    final isDeformedMode = result.isSuccess && diagramMode == DiagramMode.deformed;
    _drawMembers(canvas, size, isGhost: isDeformedMode);

    // 6. Deformed shape overlay
    if (isDeformedMode) {
      _drawDeformedShape(canvas, size);
    }

    // 7. Supports
    _drawSupports(canvas, size);

    // 8. Applied loads
    if (showLoads) {
      _drawLoads(canvas, size);
    }

    // 9. Support reactions
    if (showReactions && result.isSuccess) {
      _drawReactions(canvas, size);
    }

    // 10. Nodes (drawn on top of members so joints stay razor crisp)
    _drawNodes(canvas, size);

    // 11. Deferred diagram numeric badges (always legible on top)
    for (final draw in deferredBadges) {
      draw();
    }

    // 12. Subtle origin axis badge & diagram legend
    _drawLegend(canvas, size);
  }

  void _drawGrid(Canvas canvas, Size size) {
    final unitM = units.lengthToSI(1.0);
    final pxPerDisplayUnit = scale * unitM;
    var stepDisplay = 1.0;
    if (pxPerDisplayUnit < 16) {
      stepDisplay = 5.0;
    } else if (pxPerDisplayUnit < 32) {
      stepDisplay = 2.0;
    } else if (pxPerDisplayUnit > 110) {
      stepDisplay = 0.5;
    }
    final stepSI = units.lengthToSI(stepDisplay);

    final minW = camCenter.dx - size.width * 0.5 / scale;
    final maxW = camCenter.dx + size.width * 0.5 / scale;
    final minH = camCenter.dy - size.height * 0.5 / scale;
    final maxH = camCenter.dy + size.height * 0.5 / scale;

    final startX = (minW / stepSI).floor() * stepSI;
    final startY = (minH / stepSI).floor() * stepSI;

    final minorPaint = Paint()
      ..color = AppColors.gridMinor
      ..strokeWidth = 1.0;
    final majorPaint = Paint()
      ..color = AppColors.gridMajor
      ..strokeWidth = 1.0;
    final axisPaint = Paint()
      ..color = AppColors.axisLine
      ..strokeWidth = 1.4;

    var i = 0;
    for (var x = startX; x <= maxW + stepSI; x += stepSI) {
      final sx = _toScreen(x, 0, size).dx;
      final isOrigin = x.abs() < stepSI * 0.01;
      final isMajor = ((x / stepSI).round() % 2 == 0);
      canvas.drawLine(
        Offset(sx, 0),
        Offset(sx, size.height),
        isOrigin ? axisPaint : (isMajor ? majorPaint : minorPaint),
      );
      if (isMajor && i % 2 == 0) {
        final label = units.formatNum(units.lengthFromSI(x), decimals: stepDisplay < 1 ? 1 : 0);
        _drawText(
          canvas,
          label,
          Offset(sx + 3, size.height - 16),
          TextStyle(fontSize: 9.5, color: AppColors.inkMuted),
          center: false,
        );
      }
      i++;
    }

    var j = 0;
    for (var y = startY; y <= maxH + stepSI; y += stepSI) {
      final sy = _toScreen(0, y, size).dy;
      final isOrigin = y.abs() < stepSI * 0.01;
      final isMajor = ((y / stepSI).round() % 2 == 0);
      canvas.drawLine(
        Offset(0, sy),
        Offset(size.width, sy),
        isOrigin ? axisPaint : (isMajor ? majorPaint : minorPaint),
      );
      if (isMajor && j % 2 == 0 && sy > 20 && sy < size.height - 24) {
        final label = units.formatNum(units.lengthFromSI(y), decimals: stepDisplay < 1 ? 1 : 0);
        _drawText(
          canvas,
          label,
          Offset(6, sy - 12),
          TextStyle(fontSize: 9.5, color: AppColors.inkMuted),
          center: false,
        );
      }
      j++;
    }
  }

  void _drawMembers(Canvas canvas, Size size, {required bool isGhost}) {
    final isTruss = model.mode == AnalysisMode.truss;
    for (final m in model.members) {
      final n1 = model.nodeById(m.startNodeId);
      final n2 = model.nodeById(m.endNodeId);
      if (n1 == null || n2 == null) continue;
      final p1 = _toScreen(n1.x, n1.y, size);
      final p2 = _toScreen(n2.x, n2.y, size);
      final isSelected = m.id == selectedMemberId;

      if (isGhost) {
        _drawDashedLine(
          canvas,
          p1,
          p2,
          Paint()
            ..color = AppColors.inkMuted.withValues(alpha: 0.7)
            ..strokeWidth = 2.0,
        );
        continue;
      }

      if (isSelected) {
        canvas.drawLine(
          p1,
          p2,
          Paint()
            ..color = AppColors.accent.withValues(alpha: 0.25)
            ..strokeWidth = 12
            ..strokeCap = StrokeCap.round,
        );
      }

      Color strokeColor = isSelected ? AppColors.accent : AppColors.memberInk;
      if (result.isSuccess && diagramMode == DiagramMode.axial && !isSelected) {
        final mr = result.memberResults[m.id];
        if (mr != null) {
          if (mr.isTension) {
            strokeColor = AppColors.tension;
          } else if (mr.isCompression) {
            strokeColor = AppColors.compression;
          } else {
            strokeColor = AppColors.inkMuted;
          }
        }
      }

      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = strokeColor
          ..strokeWidth = isSelected ? 4.2 : (isTruss ? 3.2 : 3.8)
          ..strokeCap = StrokeCap.round,
      );

      // Internal moment-release pin hinge indicators (frame mode / 3-hinged arches)
      if (!isTruss && (m.releaseStartMoment || m.releaseEndMoment)) {
        final dir = p2 - p1;
        final len = dir.distance;
        if (len > 18) {
          final u = dir / len;
          final inset = (len * 0.14).clamp(6.0, 12.0);
          final fillPaint = Paint()..color = AppColors.cardBg;
          final ringPaint = Paint()
            ..color = isSelected ? AppColors.accent : AppColors.moment
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0;
          if (m.releaseStartMoment) {
            final hp = p1 + u * inset;
            canvas.drawCircle(hp, 4.4, fillPaint);
            canvas.drawCircle(hp, 4.4, ringPaint);
          }
          if (m.releaseEndMoment) {
            final hp = p2 - u * inset;
            canvas.drawCircle(hp, 4.4, fillPaint);
            canvas.drawCircle(hp, 4.4, ringPaint);
          }
        }
      }

      // Member label
      if (showLabels && diagramMode == DiagramMode.none) {
        final mid = (p1 + p2) * 0.5;
        final dir = p2 - p1;
        final len = dir.distance;
        if (len > 36) {
          final perp = Offset(-dir.dy / len, dir.dx / len);
          final labelPos = mid + perp * 14;
          _drawBadgeText(
            canvas,
            m.displayLabel,
            labelPos,
            textColor: isSelected ? AppColors.accent : AppColors.inkSecondary,
            bgColor: AppColors.cardBg.withValues(alpha: 0.88),
          );
        }
      }
    }
  }

  void _drawDiagrams(
    Canvas canvas,
    Size size,
    List<VoidCallback> deferredBadges,
  ) {
    const maxOffsetPx = 46.0;
    double peak = 0.0;
    switch (diagramMode) {
      case DiagramMode.axial:
        peak = result.maxAbsAxial;
      case DiagramMode.shear:
        peak = result.maxAbsShear;
      case DiagramMode.moment:
        peak = result.maxAbsMoment;
      case DiagramMode.none:
      case DiagramMode.deformed:
        return;
    }
    if (peak < 1e-6) return;

    final diagScale = maxOffsetPx / peak;

    for (final m in model.members) {
      final n1 = model.nodeById(m.startNodeId);
      final n2 = model.nodeById(m.endNodeId);
      final mr = result.memberResults[m.id];
      if (n1 == null || n2 == null || mr == null) continue;

      final p1 = _toScreen(n1.x, n1.y, size);
      final p2 = _toScreen(n2.x, n2.y, size);
      // Screen-space local +y' normal: world (-s, c) -> screen (-s, -c)
      final nx = -mr.sinTheta;
      final ny = -mr.cosTheta;
      final normalScreen = Offset(nx, ny);

      if (diagramMode == DiagramMode.axial) {
        final val = mr.averageAxial;
        final isTens = val >= 0;
        final color = val.abs() < 1e-3
            ? AppColors.inkMuted
            : (isTens ? AppColors.tension : AppColors.compression);
        final off = normalScreen * (val * diagScale * (isTens ? 1 : 1));
        final path = Path()
          ..moveTo(p1.dx, p1.dy)
          ..lineTo(p1.dx + off.dx, p1.dy + off.dy)
          ..lineTo(p2.dx + off.dx, p2.dy + off.dy)
          ..lineTo(p2.dx, p2.dy)
          ..close();

        canvas.drawPath(
          path,
          Paint()..color = color.withValues(alpha: 0.20),
        );
        canvas.drawLine(
          p1 + off,
          p2 + off,
          Paint()
            ..color = color
            ..strokeWidth = 2.0,
        );
        if ((p2 - p1).distance > 34) {
          final mid = (p1 + p2) * 0.5 + off * 1.1;
          final suffix = val.abs() < 1e-3 ? '' : (isTens ? ' T' : ' C');
          final labelText =
              '${units.formatNum(units.forceFromSI(val.abs()), decimals: 1)}$suffix';
          deferredBadges.add(
            () => _drawBadgeText(
              canvas,
              labelText,
              mid,
              textColor: color,
              bgColor: AppColors.cardBg.withValues(alpha: 0.96),
              borderColor: color.withValues(alpha: 0.4),
            ),
          );
        }
        continue;
      }

      // Shear (V) or Moment (M) polyline diagram
      final isMoment = diagramMode == DiagramMode.moment;
      final baseColor = isMoment ? AppColors.moment : AppColors.shear;
      // Convention: positive sagging Moment drawn on bottom (tension face -> -local y').
      final signFlip = isMoment ? -1.0 : 1.0;

      final pts = <Offset>[];
      var peakIdx = 0;
      var peakValAbs = -1.0;

      for (var i = 0; i < mr.stations.length; i++) {
        final st = mr.stations[i];
        final val = isMoment ? st.moment : st.shear;
        final basePt = p1 + (p2 - p1) * st.xRatio;
        pts.add(basePt + normalScreen * (val * diagScale * signFlip));
        if (val.abs() > peakValAbs) {
          peakValAbs = val.abs();
          peakIdx = i;
        }
      }

      final path = Path()..moveTo(p1.dx, p1.dy);
      for (final pt in pts) {
        path.lineTo(pt.dx, pt.dy);
      }
      path
        ..lineTo(p2.dx, p2.dy)
        ..close();

      canvas.drawPath(
        path,
        Paint()..color = baseColor.withValues(alpha: 0.18),
      );
      final outline = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        outline.lineTo(pts[i].dx, pts[i].dy);
      }
      canvas.drawPath(
        outline,
        Paint()
          ..color = baseColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );

      // End ticks
      canvas.drawLine(p1, pts.first, Paint()..color = baseColor.withValues(alpha: 0.6)..strokeWidth = 1.2);
      canvas.drawLine(p2, pts.last, Paint()..color = baseColor.withValues(alpha: 0.6)..strokeWidth = 1.2);

      if (peakValAbs > 1e-2) {
        final peakSt = mr.stations[peakIdx];
        final peakVal = isMoment ? peakSt.moment : peakSt.shear;
        final formatted = isMoment
            ? units.formatNum(units.momentFromSI(peakVal), decimals: 1)
            : units.formatNum(units.forceFromSI(peakVal), decimals: 1);
        final pushSign = (peakVal * signFlip) >= 0 ? 1.0 : -1.0;
        final tangent = p2 - p1;
        final tLen = tangent.distance;
        final alongShift = tLen > 24
            ? (peakIdx == 0
                ? (tangent / tLen) * 18.0
                : (peakIdx == mr.stations.length - 1
                    ? -(tangent / tLen) * 18.0
                    : Offset.zero))
            : Offset.zero;
        final badgePos =
            pts[peakIdx] + normalScreen * (pushSign * 11.0) + alongShift;
        deferredBadges.add(
          () => _drawBadgeText(
            canvas,
            formatted,
            badgePos,
            textColor: baseColor,
            bgColor: AppColors.cardBg.withValues(alpha: 0.96),
            borderColor: baseColor.withValues(alpha: 0.4),
          ),
        );
      }
    }
  }

  void _drawDeformedShape(Canvas canvas, Size size) {
    final maxD = result.maxAbsDisplacement;
    if (maxD < 1e-12) return;
    // Target ~44 px visual peak deflection times user slider.
    final dispScalePx = (44.0 / maxD) * deformationScale;

    for (final m in model.members) {
      final n1 = model.nodeById(m.startNodeId);
      final n2 = model.nodeById(m.endNodeId);
      final mr = result.memberResults[m.id];
      if (n1 == null || n2 == null || mr == null) continue;

      final p1 = _toScreen(n1.x, n1.y, size);
      final p2 = _toScreen(n2.x, n2.y, size);
      final path = Path();
      for (var i = 0; i < mr.stations.length; i++) {
        final st = mr.stations[i];
        final base = p1 + (p2 - p1) * st.xRatio;
        final pt = Offset(
          base.dx + st.globalDx * dispScalePx,
          base.dy - st.globalDy * dispScalePx,
        );
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.deformed
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Label node with peak displacement.
    NodalDisplacement? maxNd;
    for (final nd in result.displacements.values) {
      if (maxNd == null || nd.resultant > maxNd.resultant) {
        maxNd = nd;
      }
    }
    if (maxNd != null && maxNd.resultant > 1e-9) {
      final n = model.nodeById(maxNd.nodeId);
      if (n != null) {
        final p = _toScreen(n.x, n.y, size);
        final pt = Offset(
          p.dx + maxNd.ux * dispScalePx,
          p.dy - maxNd.uy * dispScalePx,
        );
        canvas.drawCircle(pt, 5, Paint()..color = AppColors.deformed);
        _drawBadgeText(
          canvas,
          'δmax = ${units.formatDisplacement(maxNd.resultant, decimals: 2)}',
          pt + const Offset(0, -56),
          textColor: AppColors.deformed,
          bgColor: AppColors.cardBg.withValues(alpha: 0.94),
          borderColor: AppColors.deformed.withValues(alpha: 0.4),
        );
      }
    }
  }

  void _drawSupports(Canvas canvas, Size size) {
    final pStroke = Paint()
      ..color = AppColors.support
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;
    final pFill = Paint()..color = AppColors.support.withValues(alpha: 0.14);

    for (final n in model.nodes) {
      if (n.support == SupportType.none) continue;
      final p = _toScreen(n.x, n.y, size);

      switch (n.support) {
        case SupportType.fixed:
          canvas.drawLine(
            Offset(p.dx - 16, p.dy + 2),
            Offset(p.dx + 16, p.dy + 2),
            Paint()
              ..color = AppColors.support
              ..strokeWidth = 3.0,
          );
          for (var hx = -14.0; hx <= 14.0; hx += 6.0) {
            canvas.drawLine(
              Offset(p.dx + hx, p.dy + 2),
              Offset(p.dx + hx - 5, p.dy + 10),
              Paint()
                ..color = AppColors.support.withValues(alpha: 0.7)
                ..strokeWidth = 1.4,
            );
          }
        case SupportType.pinned:
          final tri = Path()
            ..moveTo(p.dx, p.dy + 2)
            ..lineTo(p.dx - 11, p.dy + 18)
            ..lineTo(p.dx + 11, p.dy + 18)
            ..close();
          canvas.drawPath(tri, pFill);
          canvas.drawPath(tri, pStroke);
          canvas.drawLine(
            Offset(p.dx - 15, p.dy + 18),
            Offset(p.dx + 15, p.dy + 18),
            pStroke,
          );
        case SupportType.rollerX:
          final tri = Path()
            ..moveTo(p.dx, p.dy + 2)
            ..lineTo(p.dx - 10, p.dy + 14)
            ..lineTo(p.dx + 10, p.dy + 14)
            ..close();
          canvas.drawPath(tri, pFill);
          canvas.drawPath(tri, pStroke);
          canvas.drawCircle(Offset(p.dx - 5, p.dy + 17.5), 3.0, pStroke);
          canvas.drawCircle(Offset(p.dx + 5, p.dy + 17.5), 3.0, pStroke);
          canvas.drawLine(
            Offset(p.dx - 15, p.dy + 21.5),
            Offset(p.dx + 15, p.dy + 21.5),
            pStroke,
          );
        case SupportType.rollerY:
          final tri = Path()
            ..moveTo(p.dx - 2, p.dy)
            ..lineTo(p.dx - 14, p.dy - 9)
            ..lineTo(p.dx - 14, p.dy + 9)
            ..close();
          canvas.drawPath(tri, pFill);
          canvas.drawPath(tri, pStroke);
          canvas.drawCircle(Offset(p.dx - 17.5, p.dy - 4.5), 3.0, pStroke);
          canvas.drawCircle(Offset(p.dx - 17.5, p.dy + 4.5), 3.0, pStroke);
          canvas.drawLine(
            Offset(p.dx - 21.5, p.dy - 14),
            Offset(p.dx - 21.5, p.dy + 14),
            pStroke,
          );
        case SupportType.none:
          break;
      }
    }
  }

  void _drawLoads(Canvas canvas, Size size) {
    final loadPaint = Paint()
      ..color = AppColors.load
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    // Nodal loads
    for (final n in model.nodes) {
      final p = _toScreen(n.x, n.y, size);
      if (n.fx.abs() > 1e-6) {
        final dir = n.fx > 0 ? 1.0 : -1.0;
        final start = Offset(p.dx - dir * 42, p.dy);
        final end = Offset(p.dx - dir * 9, p.dy);
        _drawArrow(canvas, start, end, AppColors.load, strokeWidth: 2.4);
        _drawBadgeText(
          canvas,
          units.formatForce(n.fx.abs(), decimals: 0),
          Offset(start.dx - dir * 4, start.dy - 12),
          textColor: AppColors.load,
          bgColor: AppColors.cardBg.withValues(alpha: 0.9),
        );
      }
      if (n.fy.abs() > 1e-6) {
        // Positive fy points UP in world (-Y on screen)
        final screenDir = n.fy > 0 ? -1.0 : 1.0;
        final start = Offset(p.dx, p.dy - screenDir * 44);
        final end = Offset(p.dx, p.dy - screenDir * 9);
        _drawArrow(canvas, start, end, AppColors.load, strokeWidth: 2.4);
        _drawBadgeText(
          canvas,
          units.formatForce(n.fy.abs(), decimals: 0),
          Offset(start.dx, start.dy - screenDir * 10),
          textColor: AppColors.load,
          bgColor: AppColors.cardBg.withValues(alpha: 0.9),
        );
      }
      if (model.mode == AnalysisMode.frame && n.mz.abs() > 1e-6) {
        final rect = Rect.fromCircle(center: p, radius: 18);
        final sweep = n.mz > 0 ? -math.pi * 1.25 : math.pi * 1.25;
        canvas.drawArc(
          rect,
          math.pi * 0.65,
          sweep,
          false,
          Paint()
            ..color = AppColors.load
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
        _drawBadgeText(
          canvas,
          units.formatMoment(n.mz.abs(), decimals: 0),
          Offset(p.dx + 26, p.dy - 22),
          textColor: AppColors.load,
          bgColor: AppColors.cardBg.withValues(alpha: 0.9),
        );
      }
    }

    // Member UDL & point loads (frame mode)
    if (model.mode == AnalysisMode.frame) {
      for (final m in model.members) {
        final n1 = model.nodeById(m.startNodeId);
        final n2 = model.nodeById(m.endNodeId);
        if (n1 == null || n2 == null) continue;
        final dx = n2.x - n1.x;
        final dy = n2.y - n1.y;
        final len = math.sqrt(dx * dx + dy * dy);
        if (len < 1e-6) continue;
        final c = dx / len;
        final s = dy / len;
        // Screen normal for local +y' = (-s, -c)
        final nScreen = Offset(-s, -c);

        final p1 = _toScreen(n1.x, n1.y, size);
        final p2 = _toScreen(n2.x, n2.y, size);

        if (!m.udl.isTransverseZero) {
          final isUdl = m.udl.kind == DistributedLoadKind.udl;
          final maxH = isUdl ? 24.0 : 30.0;
          const samples = 24;
          var maxAbsW = 0.0;
          var peakW = 0.0;
          var peakT = 0.5;
          for (var i = 0; i <= samples; i++) {
            final t = i / samples;
            final w = m.udl.intensityAt(t * len, len);
            if (w.abs() > maxAbsW) {
              maxAbsW = w.abs();
              peakW = w;
              peakT = t;
            }
          }

          if (maxAbsW > 1e-6) {
            final envPath = Path();
            final fillPath = Path()..moveTo(p1.dx, p1.dy);
            for (var i = 0; i <= samples; i++) {
              final t = i / samples;
              final w = m.udl.intensityAt(t * len, len);
              final base = p1 + (p2 - p1) * t;
              final tail = base + nScreen * (-(w / maxAbsW) * maxH);
              if (i == 0) {
                envPath.moveTo(tail.dx, tail.dy);
              } else {
                envPath.lineTo(tail.dx, tail.dy);
              }
              fillPath.lineTo(tail.dx, tail.dy);
            }
            fillPath
              ..lineTo(p2.dx, p2.dy)
              ..close();
            if (!isUdl) {
              canvas.drawPath(
                fillPath,
                Paint()
                  ..color = AppColors.load.withValues(alpha: 0.10)
                  ..style = PaintingStyle.fill,
              );
            }

            final count = ((p2 - p1).distance / 28).clamp(5, 12).round();
            for (var i = 0; i <= count; i++) {
              final t = i / count;
              final w = m.udl.intensityAt(t * len, len);
              final frac = w.abs() / maxAbsW;
              if (frac < 0.08) continue;
              final sgn = w >= 0 ? 1.0 : -1.0;
              final base = p1 + (p2 - p1) * t;
              final tail = base + nScreen * (-(w / maxAbsW) * maxH);
              final tip = base + nScreen * (-sgn * 3.0);
              if ((tail - tip).distance >= 7.0) {
                _drawArrow(
                  canvas,
                  tail,
                  tip,
                  AppColors.load,
                  strokeWidth: 1.5,
                  headSize: 5.5,
                );
              } else {
                canvas.drawLine(
                  tail,
                  tip,
                  loadPaint..strokeWidth = 1.4,
                );
              }
            }

            canvas.drawPath(
              envPath,
              Paint()
                ..color = AppColors.load
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.6
                ..strokeJoin = StrokeJoin.round,
            );

            final labelSign = peakW >= 0 ? 1.0 : -1.0;
            String badgeText;
            Offset badgePos;
            if (isUdl) {
              badgeText =
                  units.formatDistributedLoad(m.udl.wy.abs(), decimals: 1);
              badgePos = (p1 + p2) * 0.5 +
                  nScreen * (-labelSign * (maxH + 13.0));
            } else if (m.udl.kind == DistributedLoadKind.linearUvl) {
              final w1 = units.distributedLoadFromSI(m.udl.intensityAt(0, len));
              final w2 =
                  units.distributedLoadFromSI(m.udl.intensityAt(len, len));
              final sameSign = (w1 * w2) >= 0;
              final s1 = units.formatNum(sameSign ? w1.abs() : w1, decimals: 1);
              final s2 = units.formatNum(sameSign ? w2.abs() : w2, decimals: 1);
              badgeText = '$s1 → $s2 ${units.distributedLoadUnit}';
              badgePos = p1 +
                  (p2 - p1) * peakT +
                  nScreen * (-labelSign * (maxH + 13.0));
            } else {
              badgeText =
                  'w(x) max ${units.formatDistributedLoad(peakW.abs(), decimals: 1)}';
              badgePos = p1 +
                  (p2 - p1) * peakT +
                  nScreen * (-labelSign * (maxH + 14.0));
            }

            _drawBadgeText(
              canvas,
              badgeText,
              badgePos,
              textColor: AppColors.load,
              bgColor: AppColors.cardBg.withValues(alpha: 0.92),
            );
          }
        }

        final pl = m.pointLoad;
        if (pl != null && !pl.isZero && pl.py.abs() > 1e-6) {
          final sign = pl.py > 0 ? 1.0 : -1.0;
          final base = p1 + (p2 - p1) * pl.aRatio;
          final start = base + nScreen * (-sign * 46);
          final end = base + nScreen * (-sign * 4);
          _drawArrow(canvas, start, end, AppColors.load, strokeWidth: 2.6, headSize: 8);
          _drawBadgeText(
            canvas,
            units.formatForce(pl.py.abs(), decimals: 1),
            start + nScreen * (-sign * 13),
            textColor: AppColors.load,
            bgColor: AppColors.cardBg.withValues(alpha: 0.94),
          );
        }
      }
    }
  }

  void _drawReactions(Canvas canvas, Size size) {
    for (final r in result.reactions.values) {
      final n = model.nodeById(r.nodeId);
      if (n == null) continue;
      final p = _toScreen(n.x, n.y, size);
      if (r.ry.abs() > 1.0) {
        final dir = r.ry > 0 ? -1.0 : 1.0;
        final start = Offset(p.dx, p.dy + (r.ry > 0 ? 48 : -48));
        final end = Offset(p.dx, p.dy + (r.ry > 0 ? 24 : -24));
        _drawArrow(canvas, start, end, AppColors.reaction, strokeWidth: 2.2, headSize: 7);
        _drawBadgeText(
          canvas,
          'Ry ${units.formatNum(units.forceFromSI(r.ry), decimals: 1)}',
          Offset(p.dx, start.dy - dir * 11),
          textColor: AppColors.reaction,
          bgColor: AppColors.cardBg.withValues(alpha: 0.92),
          borderColor: AppColors.reaction.withValues(alpha: 0.3),
        );
      }
      if (r.rx.abs() > 1.0) {
        final dir = r.rx > 0 ? 1.0 : -1.0;
        final start = Offset(p.dx - dir * 52, p.dy + 4);
        final end = Offset(p.dx - dir * 20, p.dy + 4);
        _drawArrow(canvas, start, end, AppColors.reaction, strokeWidth: 2.2, headSize: 7);
        _drawBadgeText(
          canvas,
          'Rx ${units.formatNum(units.forceFromSI(r.rx), decimals: 1)}',
          Offset(start.dx - dir * 22, start.dy),
          textColor: AppColors.reaction,
          bgColor: AppColors.cardBg.withValues(alpha: 0.95),
          borderColor: AppColors.reaction.withValues(alpha: 0.35),
        );
      }
      if (model.mode == AnalysisMode.frame && r.mz.abs() > 1.0) {
        final yOff = r.ry.abs() > 1.0 ? 78.0 : 34.0;
        _drawBadgeText(
          canvas,
          'M ${units.formatNum(units.momentFromSI(r.mz), decimals: 1)}',
          Offset(p.dx, p.dy + yOff),
          textColor: AppColors.reaction,
          bgColor: AppColors.cardBg.withValues(alpha: 0.95),
          borderColor: AppColors.reaction.withValues(alpha: 0.35),
        );
      }
    }
  }

  void _drawNodes(Canvas canvas, Size size) {
    final isTruss = model.mode == AnalysisMode.truss;
    for (final n in model.nodes) {
      final p = _toScreen(n.x, n.y, size);
      final isSelected = n.id == selectedNodeId;
      final isPending = n.id == pendingStartNodeId;

      if (isSelected || isPending) {
        canvas.drawCircle(
          p,
          13,
          Paint()..color = AppColors.accent.withValues(alpha: 0.2),
        );
      }

      canvas.drawCircle(
        p,
        isSelected ? 6.5 : 5.2,
        Paint()..color = isTruss ? AppColors.cardBg : (isSelected ? AppColors.accent : AppColors.memberInk),
      );
      canvas.drawCircle(
        p,
        isSelected ? 6.5 : 5.2,
        Paint()
          ..color = isSelected || isPending ? AppColors.accent : AppColors.memberInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.6 : 2.0,
      );

      if (showLabels) {
        _drawText(
          canvas,
          '${n.id}',
          p + const Offset(10, -10),
          TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: isSelected ? AppColors.accent : AppColors.inkSecondary,
          ),
        );
      }
    }
  }

  void _drawLegend(Canvas canvas, Size size) {
    // Bottom-left tiny scale & units badge
    _drawBadgeText(
      canvas,
      'Units: ${units.forceUnit}, ${units.lengthUnit}',
      Offset(56, size.height - 26),
      textColor: AppColors.inkSecondary,
      bgColor: AppColors.cardBg.withValues(alpha: 0.85),
    );
  }

  void _drawArrow(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color, {
    double strokeWidth = 2.0,
    double headSize = 7.0,
  }) {
    final p = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(start, end, p);
    final dir = end - start;
    final len = dir.distance;
    if (len < 1e-3) return;
    final u = dir / len;
    final perp = Offset(-u.dy, u.dx);
    final left = end - u * headSize + perp * (headSize * 0.55);
    final right = end - u * headSize - perp * (headSize * 0.55);
    final head = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    canvas.drawPath(head, Paint()..color = color);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 6.0;
    const gap = 5.0;
    final vec = b - a;
    final len = vec.distance;
    if (len < 1e-3) return;
    final u = vec / len;
    var dist = 0.0;
    while (dist < len) {
      final dEnd = math.min(dist + dash, len);
      canvas.drawLine(a + u * dist, a + u * dEnd, paint);
      dist += dash + gap;
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset pos,
    TextStyle style, {
    bool center = true,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final offset = center
        ? Offset(pos.dx - tp.width * 0.5, pos.dy - tp.height * 0.5)
        : pos;
    tp.paint(canvas, offset);
  }

  void _drawBadgeText(
    Canvas canvas,
    String text,
    Offset pos, {
    required Color textColor,
    required Color bgColor,
    Color? borderColor,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 9.8,
          fontWeight: FontWeight.w700,
          color: textColor,
          fontFeatures: AppTypography.tabular,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: pos,
        width: tp.width + 8,
        height: tp.height + 4,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(rect, Paint()..color = bgColor);
    if (borderColor != null) {
      canvas.drawRRect(
        rect,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }
    tp.paint(canvas, Offset(pos.dx - tp.width * 0.5, pos.dy - tp.height * 0.5));
  }

  @override
  bool shouldRepaint(covariant _StructurePainter old) => true;
}
