/// Unlimited Function Graph Plotter (up to 5th-order polynomial builder,
/// arbitrary expressions, user-defined functions & constants, isolated
/// pan/zoom canvas, trace crosshair, roots, extrema, derivatives & integrals).
library;

import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';

import '../solver/graph_analyzer.dart';
import '../solver/math_evaluator.dart';
import '../theme/ios_theme.dart';

class GraphPlotterSheet extends StatefulWidget {
  const GraphPlotterSheet({
    super.key,
    required this.graphs,
    required this.env,
    required this.angleUnit,
    required this.onGraphsChanged,
  });

  final List<GraphEntry> graphs;
  final UserMathEnv env;
  final AngleUnit angleUnit;
  final ValueChanged<List<GraphEntry>> onGraphsChanged;

  @override
  State<GraphPlotterSheet> createState() => _GraphPlotterSheetState();
}

class _GraphPlotterSheetState extends State<GraphPlotterSheet> {
  // Graph viewport in world coordinates
  double _centerX = 0.0;
  double _centerY = 0.0;
  double _scaleX = 36.0; // px per unit x
  double _scaleY = 36.0; // px per unit y

  double _startScaleX = 36.0;
  double _startScaleY = 36.0;
  double _startCenterX = 0.0;
  double _startCenterY = 0.0;
  Offset _startFocal = Offset.zero;

  bool _traceMode = false;
  double _traceX = 0.0;
  bool _showPolyBuilder = false;
  int _polyOrder = 5;
  int? _analyzedGraphId;

  final _exprCtrl = TextEditingController();
  final List<TextEditingController> _polyCtrls = [
    TextEditingController(text: '0'), // a0
    TextEditingController(text: '1'), // a1
    TextEditingController(text: '0'), // a2
    TextEditingController(text: '-0.5'), // a3
    TextEditingController(text: '0'), // a4
    TextEditingController(text: '0.05'), // a5
  ];
  final _intACtrl = TextEditingController(text: '0');
  final _intBCtrl = TextEditingController(text: '2');

  @override
  void dispose() {
    _exprCtrl.dispose();
    _intACtrl.dispose();
    _intBCtrl.dispose();
    for (final c in _polyCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  int _nextId() => widget.graphs.isEmpty
      ? 1
      : widget.graphs.map((g) => g.id).reduce(math.max) + 1;

  void _addGraph(String expr, {String? label}) {
    final trimmed = expr.trim();
    if (trimmed.isEmpty) return;
    final id = _nextId();
    final next = [
      ...widget.graphs,
      GraphEntry(
        id: id,
        expression: trimmed,
        colorIndex: widget.graphs.length,
        label: label,
      ),
    ];
    widget.onGraphsChanged(next);
    _exprCtrl.clear();
  }

  void _addPolynomial() {
    final coeffs = List<double>.generate(
      _polyOrder + 1,
      (p) => double.tryParse(_polyCtrls[p].text.trim()) ?? 0.0,
    );
    final expr = GraphAnalyzer.buildPolynomial(coeffs);
    _addGraph(expr, label: 'Order-$_polyOrder poly');
    setState(() => _showPolyBuilder = false);
  }

  void _fitView() {
    setState(() {
      _centerX = 0.0;
      _centerY = 0.0;
      _scaleX = 36.0;
      _scaleY = 36.0;
    });
  }

  void _zoom(double factor) {
    setState(() {
      _scaleX = (_scaleX * factor).clamp(4.0, 400.0);
      _scaleY = (_scaleY * factor).clamp(4.0, 400.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final useDegrees = widget.angleUnit == AngleUnit.deg;
    final analyzed = _analyzedGraphId == null
        ? null
        : widget.graphs.where((g) => g.id == _analyzedGraphId).firstOrNull;

    return Column(
      children: [
        // Isolated zoomable & pannable plot canvas
        SizedBox(
          height: 270,
          width: double.infinity,
          child: ClipRect(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, constraints.maxHeight);
                final xMin = _centerX - size.width * 0.5 / _scaleX;
                final xMax = _centerX + size.width * 0.5 / _scaleX;

                return Stack(
                  children: [
                    Positioned.fill(
                      child: Listener(
                        onPointerSignal: (event) {
                          if (event is PointerScrollEvent) {
                            _zoom(event.scrollDelta.dy > 0 ? 0.88 : 1.13);
                          } else if (event is PointerScaleEvent) {
                            _zoom(event.scale);
                          }
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onScaleStart: (d) {
                            _startScaleX = _scaleX;
                            _startScaleY = _scaleY;
                            _startCenterX = _centerX;
                            _startCenterY = _centerY;
                            _startFocal = d.localFocalPoint;
                            if (_traceMode && d.pointerCount == 1) {
                              setState(() {
                                _traceX = _centerX +
                                    (d.localFocalPoint.dx - size.width * 0.5) /
                                        _scaleX;
                              });
                            }
                          },
                          onScaleUpdate: (d) {
                            if (_traceMode && d.pointerCount == 1) {
                              setState(() {
                                _traceX = _centerX +
                                    (d.localFocalPoint.dx - size.width * 0.5) /
                                        _scaleX;
                              });
                              return;
                            }
                            final nx = (_startScaleX * d.scale).clamp(4.0, 400.0);
                            final ny = (_startScaleY * d.scale).clamp(4.0, 400.0);
                            final fwX = _startCenterX +
                                (_startFocal.dx - size.width * 0.5) /
                                    _startScaleX;
                            final fwY = _startCenterY -
                                (_startFocal.dy - size.height * 0.5) /
                                    _startScaleY;
                            setState(() {
                              _scaleX = nx;
                              _scaleY = ny;
                              _centerX = fwX -
                                  (d.localFocalPoint.dx - size.width * 0.5) / nx;
                              _centerY = fwY +
                                  (d.localFocalPoint.dy - size.height * 0.5) / ny;
                            });
                          },
                          child: CustomPaint(
                            size: size,
                            painter: _GraphPainter(
                              graphs: widget.graphs,
                              env: widget.env,
                              angleUnit: widget.angleUnit,
                              centerX: _centerX,
                              centerY: _centerY,
                              scaleX: _scaleX,
                              scaleY: _scaleY,
                              traceMode: _traceMode,
                              traceX: _traceX,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Top-left Trace & angle badge
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Row(
                        children: [
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            minimumSize: Size.zero,
                            color: _traceMode
                                ? AppColors.accent
                                : AppColors.pillBg,
                            borderRadius: BorderRadius.circular(8),
                            onPressed: () =>
                                setState(() => _traceMode = !_traceMode),
                            child: Text(
                              _traceMode ? 'Trace ON' : 'Trace',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _traceMode
                                    ? CupertinoColors.white
                                    : AppColors.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.pillBg,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(
                              widget.angleUnit.label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Top-right zoom controls (-, +, Fit)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _CanvasIconBtn(
                            CupertinoIcons.minus,
                            () => _zoom(0.75),
                          ),
                          const SizedBox(width: 4),
                          _CanvasIconBtn(
                            CupertinoIcons.plus,
                            () => _zoom(1.33),
                          ),
                          const SizedBox(width: 4),
                          _CanvasIconBtn(CupertinoIcons.fullscreen, _fitView),
                        ],
                      ),
                    ),

                    // Live trace readout bar
                    if (_traceMode)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.pillBg,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                Text(
                                  'x=${_traceX.toStringAsFixed(2)}  ',
                                  style: AppTypography.mono.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                ...widget.graphs.where((g) => g.visible).map((g) {
                                  double? y;
                                  double? dy;
                                  try {
                                    y = MathEvaluator.evaluate(
                                      g.expression,
                                      angleUnit: widget.angleUnit,
                                      variables: {'x': _traceX},
                                      env: widget.env,
                                    );
                                    dy = GraphAnalyzer.derivative1(
                                      g.expression,
                                      _traceX,
                                      useDegrees: useDegrees,
                                      env: widget.env,
                                    );
                                  } on CalcException {
                                    y = null;
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: Text(
                                      'f${g.id}=${y == null ? 'undef' : y.toStringAsFixed(2)}'
                                      '${dy == null ? '' : ' (f\'=${dy.toStringAsFixed(2)})'}',
                                      style: AppTypography.mono.copyWith(
                                        fontSize: 10.8,
                                        fontWeight: FontWeight.w700,
                                        color: g.color,
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // Subtle bottom border dividing canvas from graph list
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(height: 1, color: AppColors.hairline),
                    ),
                    // Hint hidden unless empty
                    if (widget.graphs.isEmpty)
                      Center(
                        child: Text(
                          'Add a function below to plot',
                          style: TextStyle(color: AppColors.inkMuted),
                        ),
                      ),
                    // Invisible reference to keep xMin/xMax handy
                    if (xMax < xMin) const SizedBox.shrink(),
                  ],
                );
              },
            ),
          ),
        ),

        // Scrollable controls & unlimited graph list
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
            children: [
              // Add expression row
              Row(
                children: [
                  Expanded(
                    child: CupertinoTextField(
                      controller: _exprCtrl,
                      placeholder: 'y = e.g. x^5 - 3*x^3 + x  or  M(x)',
                      prefix: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          'y =',
                          style: AppTypography.mono.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      style: AppTypography.mono.copyWith(fontSize: 12.5),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      onSubmitted: (v) => _addGraph(v),
                    ),
                  ),
                  const SizedBox(width: 6),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(10),
                    onPressed: () => _addGraph(_exprCtrl.text),
                    child: const Text(
                      'Add',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: CupertinoColors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Quick Polynomial Builder toggle (up to 5th order)
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () =>
                    setState(() => _showPolyBuilder = !_showPolyBuilder),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '5th-Order Polynomial Builder (a₅x⁵ + … + a₀)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.moment,
                        ),
                      ),
                      Icon(
                        _showPolyBuilder
                            ? CupertinoIcons.chevron_up
                            : CupertinoIcons.chevron_down,
                        size: 14,
                        color: AppColors.moment,
                      ),
                    ],
                  ),
                ),
              ),

              if (_showPolyBuilder) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Order:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ...List.generate(5, (idx) {
                            final ord = idx + 1;
                            final active = _polyOrder == ord;
                            return Padding(
                              padding: const EdgeInsets.only(right: 5),
                              child: CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                color: active
                                    ? AppColors.moment
                                    : AppColors.subtleFill,
                                borderRadius: BorderRadius.circular(7),
                                onPressed: () =>
                                    setState(() => _polyOrder = ord),
                                child: Text(
                                  '$ord',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? CupertinoColors.white
                                        : AppColors.ink,
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: List.generate(_polyOrder + 1, (idx) {
                          final p = _polyOrder - idx;
                          final ctrl = _polyCtrls[p];
                          return SizedBox(
                            width: 96,
                            child: CupertinoTextField(
                              controller: ctrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                signed: true,
                                decimal: true,
                              ),
                              prefix: CupertinoButton(
                                padding: const EdgeInsets.only(left: 5),
                                minimumSize: Size.zero,
                                onPressed: () {
                                  final raw = ctrl.text.trim();
                                  ctrl.text = raw.startsWith('-')
                                      ? raw.substring(1)
                                      : '-$raw';
                                },
                                child: Text(
                                  'a$p:',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.moment,
                                  ),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 6,
                              ),
                              style: AppTypography.mono.copyWith(fontSize: 12),
                              decoration: BoxDecoration(
                                color: AppColors.canvasBg,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: AppColors.border),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 10),
                      CupertinoButton.filled(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        borderRadius: BorderRadius.circular(9),
                        onPressed: _addPolynomial,
                        child: const Text(
                          'Plot Polynomial',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),

              // Active graphs list (unlimited)
              Text(
                'GRAPHS (${widget.graphs.length} · UNLIMITED)',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 6),
              ...widget.graphs.map((g) {
                final isSelected = _analyzedGraphId == g.id;
                return Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: isSelected ? g.color : AppColors.hairline,
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          final next = widget.graphs
                              .map((x) => x.id == g.id
                                  ? x.copyWith(visible: !x.visible)
                                  : x)
                              .toList();
                          widget.onGraphsChanged(next);
                        },
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: g.visible ? g.color : AppColors.subtleFill,
                            shape: BoxShape.circle,
                            border: Border.all(color: g.color, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          'f${g.id}(x) = ${g.expression}',
                          style: AppTypography.mono.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color:
                                g.visible ? AppColors.ink : AppColors.inkMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        color: g.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                        onPressed: () {
                          setState(() {
                            _analyzedGraphId = isSelected ? null : g.id;
                          });
                        },
                        child: Text(
                          'Analyze',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: g.color,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      CupertinoButton(
                        padding: const EdgeInsets.all(4),
                        minimumSize: Size.zero,
                        onPressed: () {
                          final next = widget.graphs
                              .where((x) => x.id != g.id)
                              .toList();
                          widget.onGraphsChanged(next);
                          if (_analyzedGraphId == g.id) {
                            setState(() => _analyzedGraphId = null);
                          }
                        },
                        child: Icon(
                          CupertinoIcons.trash,
                          size: 14,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                );
              }),

              // Calculus & Roots analysis card for selected graph
              if (analyzed != null) _buildAnalysisCard(analyzed, useDegrees),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAnalysisCard(GraphEntry g, bool useDegrees) {
    final a = double.tryParse(_intACtrl.text.trim()) ?? 0.0;
    final b = double.tryParse(_intBCtrl.text.trim()) ?? 2.0;
    final summary = GraphAnalyzer.analyze(
      g.expression,
      xMin: _centerX - 8,
      xMax: _centerX + 8,
      useDegrees: useDegrees,
      env: widget.env,
      integralA: a,
      integralB: b,
    );

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: g.color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'ANALYSIS — f${g.id}(x)',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: g.color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'y-intercept : ${summary.yIntercept == null ? 'undef' : summary.yIntercept!.toStringAsFixed(4)}\n'
            'Real roots  : ${summary.roots.isEmpty ? 'none in view' : summary.roots.map((r) => r.toStringAsFixed(3)).join(', ')}\n'
            'Extrema     : ${summary.extrema.isEmpty ? 'none in view' : summary.extrema.map((e) => '${e.isMax ? 'Max' : 'Min'}(${e.x.toStringAsFixed(2)}, ${e.y.toStringAsFixed(2)})').join(' · ')}',
            style: AppTypography.mono.copyWith(fontSize: 11.2, height: 1.5),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '∫ dx  a:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkSecondary,
                ),
              ),
              const SizedBox(width: 5),
              SizedBox(
                width: 60,
                child: CupertinoTextField(
                  controller: _intACtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  style: AppTypography.mono.copyWith(fontSize: 11.5),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'b:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkSecondary,
                ),
              ),
              const SizedBox(width: 5),
              SizedBox(
                width: 60,
                child: CupertinoTextField(
                  controller: _intBCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  style: AppTypography.mono.copyWith(fontSize: 11.5),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '= ${summary.integral == null ? 'undef' : summary.integral!.toStringAsFixed(4)}',
                  style: AppTypography.mono.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CanvasIconBtn extends StatelessWidget {
  const _CanvasIconBtn(this.icon, this.onTap);
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.pillBg,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: AppColors.border),
        ),
        child: Icon(icon, size: 14, color: AppColors.inkSecondary),
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  const _GraphPainter({
    required this.graphs,
    required this.env,
    required this.angleUnit,
    required this.centerX,
    required this.centerY,
    required this.scaleX,
    required this.scaleY,
    required this.traceMode,
    required this.traceX,
  });

  final List<GraphEntry> graphs;
  final UserMathEnv env;
  final AngleUnit angleUnit;
  final double centerX;
  final double centerY;
  final double scaleX;
  final double scaleY;
  final bool traceMode;
  final double traceX;

  Offset _toScreen(double wx, double wy, Size size) => Offset(
        size.width * 0.5 + (wx - centerX) * scaleX,
        size.height * 0.5 - (wy - centerY) * scaleY,
      );

  double _gridStep(double pxPerUnit) {
    if (pxPerUnit < 12) return 5.0;
    if (pxPerUnit < 24) return 2.0;
    if (pxPerUnit > 110) return 0.5;
    if (pxPerUnit > 220) return 0.25;
    return 1.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.canvasBg);

    final minX = centerX - size.width * 0.5 / scaleX;
    final maxX = centerX + size.width * 0.5 / scaleX;
    final minY = centerY - size.height * 0.5 / scaleY;
    final maxY = centerY + size.height * 0.5 / scaleY;

    final stepX = _gridStep(scaleX);
    final stepY = _gridStep(scaleY);

    final gridPaint = Paint()
      ..color = AppColors.gridMajor
      ..strokeWidth = 0.8;
    final axisPaint = Paint()
      ..color = AppColors.inkMuted
      ..strokeWidth = 1.4;

    for (var x = (minX / stepX).floor() * stepX; x <= maxX + stepX; x += stepX) {
      final sx = _toScreen(x, 0, size).dx;
      final isAxis = x.abs() < stepX * 0.01;
      canvas.drawLine(Offset(sx, 0), Offset(sx, size.height), isAxis ? axisPaint : gridPaint);
    }
    for (var y = (minY / stepY).floor() * stepY; y <= maxY + stepY; y += stepY) {
      final sy = _toScreen(0, y, size).dy;
      final isAxis = y.abs() < stepY * 0.01;
      canvas.drawLine(Offset(0, sy), Offset(size.width, sy), isAxis ? axisPaint : gridPaint);
    }

    // Plot every visible graph curve with discontinuity breaking.
    final samples = (size.width * 1.1).clamp(180, 520).round();
    for (final g in graphs) {
      if (!g.visible) continue;
      final paint = Paint()
        ..color = g.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round;

      final path = Path();
      var penDown = false;
      double? prevSy;

      for (var i = 0; i <= samples; i++) {
        final wx = minX + (maxX - minX) * i / samples;
        double? wy;
        try {
          wy = MathEvaluator.evaluate(
            g.expression,
            angleUnit: angleUnit,
            variables: {'x': wx},
            env: env,
          );
        } on CalcException {
          wy = null;
        }
        if (wy == null || !wy.isFinite) {
          penDown = false;
          prevSy = null;
          continue;
        }
        final pt = _toScreen(wx, wy, size);
        if (prevSy != null && (pt.dy - prevSy).abs() > size.height * 1.2) {
          penDown = false;
        }
        if (pt.dy.abs() > size.height * 8) {
          penDown = false;
          prevSy = pt.dy;
          continue;
        }
        if (!penDown) {
          path.moveTo(pt.dx, pt.dy);
          penDown = true;
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
        prevSy = pt.dy;
      }
      canvas.drawPath(path, paint);

      // Trace dot
      if (traceMode) {
        try {
          final ty = MathEvaluator.evaluate(
            g.expression,
            angleUnit: angleUnit,
            variables: {'x': traceX},
            env: env,
          );
          final tp = _toScreen(traceX, ty, size);
          if (tp.dy >= -20 && tp.dy <= size.height + 20) {
            canvas.drawCircle(tp, 5, Paint()..color = g.color);
          }
        } on CalcException {
          // Skip undefined trace point.
        }
      }
    }

    if (traceMode) {
      final tx = _toScreen(traceX, 0, size).dx;
      canvas.drawLine(
        Offset(tx, 0),
        Offset(tx, size.height),
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.55)
          ..strokeWidth = 1.2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) => true;
}
