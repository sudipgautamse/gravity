/// Full-fledged Casio fx-991EX-inspired scientific calculator sheet featuring:
/// - DEG / RAD / GRAD live angle toggle
/// - SHIFT (2nd) & HYP modes covering trig, inverse, cot/sec/csc, hyperbolic
/// - S⇔D Fraction toggle (Decimal ↔ Improper a/b ↔ Mixed w a/b)
/// - ENG engineering notation (×10³ⁿ), DMS (° ' "), FACT prime factorization
/// - log, ln, log₂, logb(base,x), 10ˣ, eˣ, x², x³, xʸ, √, ∛, nroot, 1/x, |x|
/// - n!, nPr, nCr, GCD, LCM, mod, ceil, floor, Pol, Rec, Ran#, RanInt
/// - Interactive Calculus & Solver panel (∫dx, d/dx, d²/dx², SOLVE, Σ, Π)
/// - Memory (MC/MR/M+/M−), PreAns, Ans, Copy/Paste, History tape
/// - Live User Constants & Functions chip bar
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../solver/casio_extras.dart';
import '../solver/graph_analyzer.dart';
import '../solver/math_evaluator.dart';
import '../theme/ios_theme.dart';

enum _DisplayMode { decimal, improperFrac, mixedFrac, eng, dms }

enum _CalcDrawer { none, integral, derivative, solve, summation, product }

class _CalcHistoryEntry {
  const _CalcHistoryEntry(this.expression, this.result, this.angleLabel);
  final String expression;
  final String result;
  final String angleLabel;
}

class ScientificCalculatorSheet extends StatefulWidget {
  const ScientificCalculatorSheet({
    super.key,
    this.embedded = false,
    this.env = const UserMathEnv(),
    this.angleUnit = AngleUnit.deg,
    this.onAngleUnitChanged,
  });

  final bool embedded;
  final UserMathEnv env;
  final AngleUnit angleUnit;
  final ValueChanged<AngleUnit>? onAngleUnitChanged;

  @override
  State<ScientificCalculatorSheet> createState() =>
      _ScientificCalculatorSheetState();
}

class _ScientificCalculatorSheetState extends State<ScientificCalculatorSheet> {
  String _expr = '';
  double _lastValue = 0.0;
  String _preview = '0';
  String? _error;
  String? _infoBanner;
  late AngleUnit _angleUnit;
  bool _isShift = false;
  bool _isHyp = false;
  bool _showHistory = false;
  bool _justEvaluated = false;
  bool _copied = false;
  _DisplayMode _displayMode = _DisplayMode.decimal;
  _CalcDrawer _drawer = _CalcDrawer.none;

  double _ans = 0.0;
  double _preAns = 0.0;
  double _memory = 0.0;
  final List<_CalcHistoryEntry> _history = [];

  final _calcExprCtrl = TextEditingController(text: 'x^2');
  final _calcACtrl = TextEditingController(text: '0');
  final _calcBCtrl = TextEditingController(text: '3');

  @override
  void initState() {
    super.initState();
    _angleUnit = widget.angleUnit;
  }

  @override
  void didUpdateWidget(covariant ScientificCalculatorSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.angleUnit != widget.angleUnit) {
      _angleUnit = widget.angleUnit;
    }
  }

  @override
  void dispose() {
    _calcExprCtrl.dispose();
    _calcACtrl.dispose();
    _calcBCtrl.dispose();
    super.dispose();
  }

  String _formatByMode(double val) {
    switch (_displayMode) {
      case _DisplayMode.decimal:
        return MathEvaluator.formatResult(val);
      case _DisplayMode.improperFrac:
        final f = MathEvaluator.toFraction(val);
        return f?.improperString() ?? MathEvaluator.formatResult(val);
      case _DisplayMode.mixedFrac:
        final f = MathEvaluator.toFraction(val);
        return f?.mixedString() ?? MathEvaluator.formatResult(val);
      case _DisplayMode.eng:
        return CasioExtras.formatEng(val);
      case _DisplayMode.dms:
        return CasioExtras.formatDms(val);
    }
  }

  void _updatePreview() {
    if (_expr.trim().isEmpty) {
      _lastValue = 0.0;
      _preview = '0';
      _error = null;
      return;
    }
    try {
      final val = MathEvaluator.evaluate(
        _expr,
        angleUnit: _angleUnit,
        ans: _ans,
        preAns: _preAns,
        env: widget.env,
      );
      _lastValue = val;
      _preview = _formatByMode(val);
      _error = null;
    } on CalcException {
      _error = null;
    }
  }

  void _append(String token, {bool isOperator = false}) {
    setState(() {
      _infoBanner = null;
      if (_justEvaluated) {
        if (isOperator) {
          _expr = _lastValue == 0 ? 'Ans$token' : 'Ans$token';
        } else {
          _expr = token;
        }
        _justEvaluated = false;
      } else {
        _expr += token;
      }
      _error = null;
      _displayMode = _DisplayMode.decimal;
      _updatePreview();
    });
  }

  void _backspace() {
    if (_expr.isEmpty) return;
    setState(() {
      _justEvaluated = false;
      _infoBanner = null;
      final match = RegExp(
        r'(PreAns|asinh|acosh|atanh|polang|ranint|nroot|floor|round|asin|acos|atan|acot|sinh|cosh|tanh|sqrt|cbrt|log2|logb|ceil|recx|recy|sin|cos|tan|cot|sec|csc|log|exp|abs|mod|npr|ncr|gcd|lcm|pol|dms|ran|Ans|ln|pi)\(?$',
      ).firstMatch(_expr);
      if (match != null) {
        _expr = _expr.substring(0, match.start);
      } else {
        _expr = _expr.substring(0, _expr.length - 1);
      }
      _updatePreview();
    });
  }

  void _clearAll() {
    setState(() {
      _expr = '';
      _lastValue = 0.0;
      _preview = '0';
      _error = null;
      _infoBanner = null;
      _justEvaluated = false;
      _displayMode = _DisplayMode.decimal;
    });
  }

  void _toggleSign() {
    setState(() {
      if (_justEvaluated) {
        final s = MathEvaluator.formatResult(-_lastValue);
        _expr = s;
        _justEvaluated = false;
        _updatePreview();
        return;
      }
      if (_expr.isEmpty) {
        _expr = '-';
      } else if (_expr.startsWith('-(') && _expr.endsWith(')')) {
        _expr = _expr.substring(2, _expr.length - 1);
      } else if (_expr.startsWith('-') && !_expr.contains(RegExp(r'[+*/^]'))) {
        _expr = _expr.substring(1);
      } else {
        _expr = '-($_expr)';
      }
      _updatePreview();
    });
  }

  void _evaluate() {
    if (_expr.trim().isEmpty) return;
    try {
      final val = MathEvaluator.evaluate(
        _expr,
        angleUnit: _angleUnit,
        ans: _ans,
        preAns: _preAns,
        env: widget.env,
      );
      final formatted = _formatByMode(val);
      setState(() {
        _history.insert(0, _CalcHistoryEntry(_expr, formatted, _angleUnit.label));
        if (_history.length > 50) _history.removeLast();
        _preAns = _ans;
        _ans = val;
        _lastValue = val;
        _preview = formatted;
        _error = null;
        _infoBanner = null;
        _justEvaluated = true;
      });
    } on CalcException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _cycleSD() {
    setState(() {
      if (_displayMode == _DisplayMode.decimal) {
        _displayMode = _DisplayMode.improperFrac;
      } else if (_displayMode == _DisplayMode.improperFrac) {
        _displayMode = _DisplayMode.mixedFrac;
      } else {
        _displayMode = _DisplayMode.decimal;
      }
      _preview = _formatByMode(_lastValue);
    });
  }

  void _toggleEng() {
    setState(() {
      _displayMode = _displayMode == _DisplayMode.eng
          ? _DisplayMode.decimal
          : _DisplayMode.eng;
      _preview = _formatByMode(_lastValue);
    });
  }

  void _toggleDms() {
    setState(() {
      _displayMode = _displayMode == _DisplayMode.dms
          ? _DisplayMode.decimal
          : _DisplayMode.dms;
      _preview = _formatByMode(_lastValue);
    });
  }

  void _runPrimeFactor() {
    try {
      final factors = CasioExtras.primeFactorize(_lastValue);
      setState(() {
        _infoBanner = '${_lastValue.round()} = $factors';
        _error = null;
      });
    } on CalcException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _memoryOp(String op) {
    setState(() {
      switch (op) {
        case 'MC':
          _memory = 0.0;
        case 'MR':
          _append(MathEvaluator.formatResult(_memory));
        case 'M+':
          _memory += _lastValue;
        case 'M-':
          _memory -= _lastValue;
      }
    });
  }

  void _runCalculusDrawer() {
    final expr = _calcExprCtrl.text.trim();
    final a = double.tryParse(_calcACtrl.text.trim()) ?? 0.0;
    final b = double.tryParse(_calcBCtrl.text.trim()) ?? 1.0;
    final useDeg = _angleUnit == AngleUnit.deg;

    try {
      double res;
      String label;
      switch (_drawer) {
        case _CalcDrawer.integral:
          final v = GraphAnalyzer.integrate(
            expr,
            a,
            b,
            useDegrees: useDeg,
            env: widget.env,
          );
          if (v == null) throw const CalcException('Integral undefined on [a, b]');
          res = v;
          label = '∫[$a,$b] ($expr) dx';
        case _CalcDrawer.derivative:
          final v = GraphAnalyzer.derivative1(
            expr,
            a,
            useDegrees: useDeg,
            env: widget.env,
          );
          final v2 = GraphAnalyzer.derivative2(
            expr,
            a,
            useDegrees: useDeg,
            env: widget.env,
          );
          if (v == null) throw const CalcException('Derivative undefined at x₀');
          res = v;
          label = 'd/dx($expr)|x=$a';
          _infoBanner = v2 == null ? null : 'd²/dx² = ${MathEvaluator.formatResult(v2)}';
        case _CalcDrawer.solve:
          res = CasioExtras.solveRoot(
            expr,
            a,
            useDegrees: useDeg,
            env: widget.env,
          );
          label = 'SOLVE $expr = 0 (x₀=$a)';
        case _CalcDrawer.summation:
          res = CasioExtras.summation(
            expr,
            a.round(),
            b.round(),
            useDegrees: useDeg,
            env: widget.env,
          );
          label = 'Σ(${a.round()}..${b.round()}) $expr';
        case _CalcDrawer.product:
          res = CasioExtras.product(
            expr,
            a.round(),
            b.round(),
            useDegrees: useDeg,
            env: widget.env,
          );
          label = 'Π(${a.round()}..${b.round()}) $expr';
        case _CalcDrawer.none:
          return;
      }

      final formatted = MathEvaluator.formatResult(res);
      setState(() {
        _preAns = _ans;
        _ans = res;
        _lastValue = res;
        _expr = label;
        _preview = formatted;
        _history.insert(0, _CalcHistoryEntry(label, formatted, _angleUnit.label));
        _error = null;
        _justEvaluated = true;
      });
    } on CalcException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _copyResult() async {
    await Clipboard.setData(ClipboardData(text: _preview));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _pasteExpr() async {
    final data = await Clipboard.getData('text/plain');
    final txt = data?.text?.trim();
    if (txt != null && txt.isNotEmpty) {
      _append(txt);
    }
  }

  void _cycleAngleUnit() {
    final next = _angleUnit.next;
    setState(() {
      _angleUnit = next;
      _updatePreview();
    });
    widget.onAngleUnitChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final hasUserDefs =
        widget.env.constants.isNotEmpty || widget.env.functions.isNotEmpty;

    final content = SafeArea(
      top: !widget.embedded,
      child: Column(
        children: [
          // Display header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              border: Border(bottom: BorderSide(color: AppColors.hairline)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Mode badges row
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _BadgeToggle(
                        label: _angleUnit.label,
                        active: true,
                        onTap: _cycleAngleUnit,
                      ),
                      const SizedBox(width: 5),
                      _BadgeToggle(
                        label: 'SHIFT',
                        active: _isShift,
                        color: AppColors.success,
                        onTap: () => setState(() => _isShift = !_isShift),
                      ),
                      const SizedBox(width: 5),
                      _BadgeToggle(
                        label: 'HYP',
                        active: _isHyp,
                        color: AppColors.moment,
                        onTap: () => setState(() => _isHyp = !_isHyp),
                      ),
                      const SizedBox(width: 5),
                      _BadgeToggle(
                        label: _displayMode == _DisplayMode.decimal
                            ? 'S⇔D'
                            : (_displayMode == _DisplayMode.improperFrac
                                ? 'a/b'
                                : 'w a/b'),
                        active: _displayMode == _DisplayMode.improperFrac ||
                            _displayMode == _DisplayMode.mixedFrac,
                        color: AppColors.shear,
                        onTap: _cycleSD,
                      ),
                      const SizedBox(width: 5),
                      _BadgeToggle(
                        label: 'ENG',
                        active: _displayMode == _DisplayMode.eng,
                        onTap: _toggleEng,
                      ),
                      const SizedBox(width: 5),
                      _BadgeToggle(
                        label: '°\'"',
                        active: _displayMode == _DisplayMode.dms,
                        onTap: _toggleDms,
                      ),
                      const SizedBox(width: 6),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        minimumSize: Size.zero,
                        onPressed: () =>
                            setState(() => _showHistory = !_showHistory),
                        child: Icon(
                          CupertinoIcons.clock,
                          size: 16,
                          color: _showHistory
                              ? AppColors.accent
                              : AppColors.inkSecondary,
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        minimumSize: Size.zero,
                        onPressed: _copyResult,
                        child: Icon(
                          _copied
                              ? CupertinoIcons.checkmark_alt
                              : CupertinoIcons.doc_on_doc,
                          size: 16,
                          color: _copied ? AppColors.success : AppColors.accent,
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        minimumSize: Size.zero,
                        onPressed: _pasteExpr,
                        child: Icon(
                          CupertinoIcons.doc_on_clipboard,
                          size: 16,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Text(
                    _expr.isEmpty ? ' ' : _expr,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: AppColors.inkSecondary,
                      fontFeatures: AppTypography.tabular,
                    ),
                  ),
                ),
                Row(
                  children: [
                    if (_memory.abs() > 1e-12)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: AppColors.moment.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          'M',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.moment,
                          ),
                        ),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        reverse: true,
                        child: Text(
                          _error ?? _preview,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: _error != null ? 16 : 29,
                            fontWeight: FontWeight.w700,
                            color: _error != null
                                ? AppColors.danger
                                : AppColors.ink,
                            fontFeatures: AppTypography.tabular,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_infoBanner != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _infoBanner!,
                      textAlign: TextAlign.right,
                      style: AppTypography.mono.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                // User Constants & Functions quick-insert strip
                if (hasUserDefs) ...[
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 24,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        ...widget.env.constants.map(
                          (c) => Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              minimumSize: Size.zero,
                              color: AppColors.accentSoft,
                              borderRadius: BorderRadius.circular(5),
                              onPressed: () => _append(c.name),
                              child: Text(
                                c.name,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                        ...widget.env.functions.map(
                          (f) => Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              minimumSize: Size.zero,
                              color: AppColors.moment.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                              onPressed: () => _append('${f.name}('),
                              child: Text(
                                '${f.name}(',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.moment,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Optional Calculus & Solver inline drawer
          if (_drawer != _CalcDrawer.none) _buildCalculusDrawer(),

          // History OR Full Casio-style Keypad
          if (_showHistory)
            Expanded(child: _buildHistory())
          else
            Expanded(child: _buildKeypad()),
        ],
      ),
    );

    if (widget.embedded) return content;

    return CupertinoPageScaffold(
      backgroundColor: AppColors.groupedBg,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: AppColors.cardBg,
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
        middle: const Text(
          'Scientific Calculator',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ),
      child: content,
    );
  }

  Widget _buildCalculusDrawer() {
    String title;
    String aLabel;
    String? bLabel;
    switch (_drawer) {
      case _CalcDrawer.integral:
        title = 'Definite Integral ∫[a, b] f(x) dx';
        aLabel = 'a';
        bLabel = 'b';
      case _CalcDrawer.derivative:
        title = 'Derivative d/dx & d²/dx² at x₀';
        aLabel = 'x₀';
      case _CalcDrawer.solve:
        title = 'SOLVE f(x) = 0 near x₀';
        aLabel = 'x₀';
      case _CalcDrawer.summation:
        title = 'Summation Σ(x=a..b) f(x)';
        aLabel = 'a';
        bLabel = 'b';
      case _CalcDrawer.product:
        title = 'Product Π(x=a..b) f(x)';
        aLabel = 'a';
        bLabel = 'b';
      case _CalcDrawer.none:
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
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
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
              ),
              CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                onPressed: () => setState(() => _drawer = _CalcDrawer.none),
                child: Icon(
                  CupertinoIcons.xmark_circle_fill,
                  size: 16,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 5,
                child: CupertinoTextField(
                  controller: _calcExprCtrl,
                  placeholder: 'f(x), e.g. x^3 - 2*x',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                  style: AppTypography.mono.copyWith(fontSize: 12),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              SizedBox(
                width: 48,
                child: CupertinoTextField(
                  controller: _calcACtrl,
                  placeholder: aLabel,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 5,
                  ),
                  style: AppTypography.mono.copyWith(fontSize: 12),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AppColors.border),
                  ),
                ),
              ),
              if (bLabel != null) ...[
                const SizedBox(width: 5),
                SizedBox(
                  width: 48,
                  child: CupertinoTextField(
                    controller: _calcBCtrl,
                    placeholder: bLabel,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 5,
                    ),
                    style: AppTypography.mono.copyWith(fontSize: 12),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: AppColors.border),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: Size.zero,
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(7),
                onPressed: _runCalculusDrawer,
                child: const Text(
                  'Run',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CupertinoColors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistory() {
    if (_history.isEmpty) {
      return Center(
        child: Text(
          'No calculations yet',
          style: TextStyle(color: AppColors.inkMuted, fontSize: 14),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: _history.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        if (idx == _history.length) {
          return CupertinoButton(
            onPressed: () => setState(_history.clear),
            child: Text(
              'Clear History',
              style: TextStyle(
                color: AppColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
        final entry = _history[idx];
        return CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () {
            setState(() {
              _expr = entry.result;
              _showHistory = false;
              _justEvaluated = false;
              _updatePreview();
            });
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${entry.expression}  [${entry.angleLabel}]',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.inkSecondary,
                    fontFeatures: AppTypography.tabular,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '= ${entry.result}',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                    fontFeatures: AppTypography.tabular,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildKeypad() {
    final trigLabel = _isHyp
        ? (_isShift ? 'asinh' : 'sinh')
        : (_isShift ? 'sin⁻¹' : 'sin');
    final cosLabel = _isHyp
        ? (_isShift ? 'acosh' : 'cosh')
        : (_isShift ? 'cos⁻¹' : 'cos');
    final tanLabel = _isHyp
        ? (_isShift ? 'atanh' : 'tanh')
        : (_isShift ? 'tan⁻¹' : 'tan');

    final rows = <List<_KeySpec>>[
      // Calculus, Solver, Summation, Product, Memory
      [
        _KeySpec(
          'SOLVE',
          () => setState(() => _drawer = _CalcDrawer.solve),
          kind: _KeyKind.calc,
        ),
        _KeySpec(
          '∫dx',
          () => setState(() => _drawer = _CalcDrawer.integral),
          kind: _KeyKind.calc,
        ),
        _KeySpec(
          'd/dx',
          () => setState(() => _drawer = _CalcDrawer.derivative),
          kind: _KeyKind.calc,
        ),
        _KeySpec(
          _isShift ? 'Π' : 'Σ',
          () => setState(
            () => _drawer =
                _isShift ? _CalcDrawer.product : _CalcDrawer.summation,
          ),
          kind: _KeyKind.calc,
        ),
        _KeySpec(
          _isShift ? 'MC' : 'M+',
          () => _memoryOp(_isShift ? 'MC' : 'M+'),
          kind: _KeyKind.muted,
        ),
        _KeySpec(
          _isShift ? 'M−' : 'MR',
          () => _memoryOp(_isShift ? 'M-' : 'MR'),
          kind: _KeyKind.muted,
        ),
      ],
      // Logs, powers, roots, inverse/factorial
      [
        _KeySpec(
          _isShift ? 'n!' : 'x⁻¹',
          () => _append(_isShift ? '!' : '^-1', isOperator: true),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? '∛' : '√',
          () => _append(_isShift ? 'cbrt(' : 'sqrt('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? 'x³' : 'x²',
          () => _append(_isShift ? '^3' : '^2', isOperator: true),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? 'ⁿ√' : 'xʸ',
          () => _append(
            _isShift ? 'nroot(' : '^',
            isOperator: !_isShift,
          ),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? '10ˣ' : 'log',
          () => _append(_isShift ? '10^' : 'log('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? 'eˣ' : 'ln',
          () => _append(_isShift ? 'exp(' : 'ln('),
          kind: _KeyKind.func,
        ),
      ],
      // Trig, inverse, hyperbolic, cot, log_b, abs
      [
        _KeySpec(
          trigLabel,
          () => _append(
            _isHyp
                ? (_isShift ? 'asinh(' : 'sinh(')
                : (_isShift ? 'asin(' : 'sin('),
          ),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          cosLabel,
          () => _append(
            _isHyp
                ? (_isShift ? 'acosh(' : 'cosh(')
                : (_isShift ? 'acos(' : 'cos('),
          ),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          tanLabel,
          () => _append(
            _isHyp
                ? (_isShift ? 'atanh(' : 'tanh(')
                : (_isShift ? 'atan(' : 'tan('),
          ),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? 'cot⁻¹' : 'cot',
          () => _append(_isShift ? 'acot(' : 'cot('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? 'log₂' : 'logb',
          () => _append(_isShift ? 'log2(' : 'logb('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isShift ? 'FACT' : '|x|',
          _isShift ? _runPrimeFactor : () => _append('abs('),
          kind: _KeyKind.func,
        ),
      ],
      // Combinatorics, GCD/LCM, Pol/Rec, Ceil/Floor, comma, parens
      [
        _KeySpec(
          _isShift ? 'GCD' : 'nPr',
          () => _append(_isShift ? 'gcd(' : 'npr('),
          kind: _KeyKind.muted,
        ),
        _KeySpec(
          _isShift ? 'LCM' : 'nCr',
          () => _append(_isShift ? 'lcm(' : 'ncr('),
          kind: _KeyKind.muted,
        ),
        _KeySpec(
          _isShift ? 'ceil' : 'Pol',
          () => _append(_isShift ? 'ceil(' : 'pol('),
          kind: _KeyKind.muted,
        ),
        _KeySpec(
          _isShift ? 'floor' : 'Rec',
          () => _append(_isShift ? 'floor(' : 'recx('),
          kind: _KeyKind.muted,
        ),
        _KeySpec('(', () => _append('('), kind: _KeyKind.muted),
        _KeySpec(')', () => _append(')'), kind: _KeyKind.muted),
      ],
      // Digits 7-9 + mod/comma + backspace + AC
      [
        _KeySpec(
          _isShift ? 'RanInt' : ',',
          () => _append(_isShift ? 'ranint(' : ','),
          kind: _KeyKind.muted,
        ),
        _KeySpec('7', () => _append('7')),
        _KeySpec('8', () => _append('8')),
        _KeySpec('9', () => _append('9')),
        _KeySpec('⌫', _backspace, kind: _KeyKind.muted),
        _KeySpec('AC', _clearAll, kind: _KeyKind.danger),
      ],
      // Digits 4-6 + × ÷
      [
        _KeySpec(
          _isShift ? 'Ran#' : 'mod',
          () => _append(_isShift ? 'ran()' : ' mod ', isOperator: !_isShift),
          kind: _KeyKind.muted,
        ),
        _KeySpec('4', () => _append('4')),
        _KeySpec('5', () => _append('5')),
        _KeySpec('6', () => _append('6')),
        _KeySpec('×', () => _append('×', isOperator: true), kind: _KeyKind.op),
        _KeySpec('÷', () => _append('÷', isOperator: true), kind: _KeyKind.op),
      ],
      // Digits 1-3 + + −
      [
        _KeySpec('±', _toggleSign, kind: _KeyKind.func),
        _KeySpec('1', () => _append('1')),
        _KeySpec('2', () => _append('2')),
        _KeySpec('3', () => _append('3')),
        _KeySpec('+', () => _append('+', isOperator: true), kind: _KeyKind.op),
        _KeySpec('−', () => _append('-', isOperator: true), kind: _KeyKind.op),
      ],
      // Bottom row
      [
        _KeySpec(
          _isShift ? 'e' : 'π',
          () => _append(_isShift ? 'e' : 'π'),
          kind: _KeyKind.func,
        ),
        _KeySpec('0', () => _append('0')),
        _KeySpec('.', () => _append('.')),
        _KeySpec(
          _isShift ? '%' : '×10ˣ',
          () => _append(_isShift ? '%' : '*10^', isOperator: true),
          kind: _KeyKind.muted,
        ),
        _KeySpec(
          _isShift ? 'Pre' : 'Ans',
          () => _append(_isShift ? 'PreAns' : 'Ans'),
          kind: _KeyKind.func,
        ),
        _KeySpec('=', _evaluate, kind: _KeyKind.equals),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: Column(
        children: rows.map((row) {
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: row.map((spec) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2.2),
                      child: _CalcButton(spec: spec),
                    ),
                  );
                }).toList(),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

enum _KeyKind { digit, func, calc, muted, op, danger, equals }

class _KeySpec {
  const _KeySpec(this.label, this.onTap, {this.kind = _KeyKind.digit});
  final String label;
  final VoidCallback onTap;
  final _KeyKind kind;
}

class _CalcButton extends StatelessWidget {
  const _CalcButton({required this.spec});
  final _KeySpec spec;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    double fontSize;
    FontWeight weight;

    switch (spec.kind) {
      case _KeyKind.digit:
        bg = AppColors.cardBg;
        fg = AppColors.ink;
        fontSize = 18;
        weight = FontWeight.w600;
      case _KeyKind.func:
        bg = AppColors.subtleFill;
        fg = AppColors.ink;
        fontSize = 11.5;
        weight = FontWeight.w600;
      case _KeyKind.calc:
        bg = AppColors.moment.withValues(alpha: 0.14);
        fg = AppColors.moment;
        fontSize = 10.5;
        weight = FontWeight.w700;
      case _KeyKind.muted:
        bg = AppColors.subtleFill;
        fg = AppColors.inkSecondary;
        fontSize = 11.5;
        weight = FontWeight.w600;
      case _KeyKind.op:
        bg = AppColors.accentSoft;
        fg = AppColors.accent;
        fontSize = 19;
        weight = FontWeight.w700;
      case _KeyKind.danger:
        bg = AppColors.danger.withValues(alpha: 0.14);
        fg = AppColors.danger;
        fontSize = 12.5;
        weight = FontWeight.w700;
      case _KeyKind.equals:
        bg = AppColors.accent;
        fg = CupertinoColors.white;
        fontSize = 21;
        weight = FontWeight.w700;
    }

    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      color: bg,
      borderRadius: BorderRadius.circular(10),
      onPressed: spec.onTap,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              spec.label,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: weight,
                color: fg,
                fontFeatures: AppTypography.tabular,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgeToggle extends StatelessWidget {
  const _BadgeToggle({
    required this.label,
    required this.active,
    required this.onTap,
    this.color,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.accent;
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      minimumSize: Size.zero,
      color: active ? c.withValues(alpha: 0.16) : AppColors.subtleFill,
      borderRadius: BorderRadius.circular(6),
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: active ? c : AppColors.inkSecondary,
        ),
      ),
    );
  }
}
