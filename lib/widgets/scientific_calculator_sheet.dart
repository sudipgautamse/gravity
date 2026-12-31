/// Authentic Casio fx-991EX ClassWiz-inspired Scientific Calculator featuring:
/// - Signature matte dark graphite hardware chassis & classic pale-olive LCD
/// - Color-coded SHIFT (lime), ALPHA (cyan), dark function pills, slate digits,
///   and bright white operator / = keys with dual SHIFT (top-left) & ALPHA
///   (top-right) printed legends above every key
/// - Authentic Casio interaction method:
///   - Cursor-aware editing with Replay D-pad (◄/► move cursor, ▲/▼ recall history)
///   - One-shot SHIFT & ALPHA auto-reset after pressing a function/variable key
///   - STO / RCL memory registers (A, B, C, D, E, F, x, y, M)
///   - S⇔D (Decimal ↔ Improper a/b ↔ Mixed w a/b), ENG, DMS (° ' "), FACT
///   - Interactive CALC / SOLVE, ∫dx, d/dx, Σ, Π drawer
///   - Live DEG / RAD / GRAD cycle + User Constants & Functions bar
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

/// Hardware colors modeled closely after the Casio fx-991EX ClassWiz keypad.
class _CasioColors {
  const _CasioColors._();

  static const chassis = Color(0xFF212429);
  static const chassisEdge = Color(0xFF343942);
  static const bezel = Color(0xFF16181C);
  static const lcdBg = Color(0xFFC4D1B8);
  static const lcdBorder = Color(0xFF474E42);
  static const lcdInk = Color(0xFF172014);
  static const lcdSubInk = Color(0xFF3D4937);

  static const shiftKey = Color(0xFFB5D98A);
  static const shiftLegend = Color(0xFFC6E38E);
  static const alphaKey = Color(0xFF8CC5DE);
  static const alphaLegend = Color(0xFF7FD0F5);
  static const modeKey = Color(0xFF3A404A);
  static const dpad = Color(0xFF454C56);
  static const dpadInner = Color(0xFF2B3038);

  static const funcKey = Color(0xFF2E333B);
  static const funcText = Color(0xFFF3F6FA);
  static const digitKey = Color(0xFF6B7380);
  static const digitText = Color(0xFFFFFFFF);
  static const opKey = Color(0xFFE7EBF0);
  static const opText = Color(0xFF12161D);
  static const acKey = Color(0xFF7D8593);
  static const eqKey = Color(0xFFEFF3F8);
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
  int _cursor = 0; // authentic Casio insertion cursor inside _expr
  double _lastValue = 0.0;
  String _displayResult = '0';
  String? _error;
  String? _infoBanner;

  late AngleUnit _angleUnit;
  bool _isShift = false;
  bool _isAlpha = false;
  bool _isHyp = false;
  bool _isSto = false;
  bool _showHistory = false;
  bool _justEvaluated = false;
  _DisplayMode _displayMode = _DisplayMode.decimal;
  _CalcDrawer _drawer = _CalcDrawer.none;

  double _ans = 0.0;
  double _preAns = 0.0;
  // Built-in Casio registers A-F, x, y, M
  final Map<String, double> _regs = {
    'a': 0.0,
    'b': 0.0,
    'c': 0.0,
    'd': 0.0,
    'e': 0.0,
    'f': 0.0,
    'x': 0.0,
    'y': 0.0,
    'm': 0.0,
  };
  final List<_CalcHistoryEntry> _history = [];
  int _historyIdx = -1;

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

  UserMathEnv get _effectiveEnv {
    // Merge Casio STO/RCL registers into env (user-defined constants override).
    final userNames =
        widget.env.constants.map((c) => c.name.toLowerCase()).toSet();
    final extraConsts = <UserConstantDef>[
      for (final entry in _regs.entries)
        if (entry.key != 'e' &&
            entry.key != 'x' &&
            !userNames.contains(entry.key))
          UserConstantDef(
            name: entry.key,
            expression: MathEvaluator.formatResult(entry.value),
          ),
    ];
    return UserMathEnv(
      constants: [...widget.env.constants, ...extraConsts],
      functions: widget.env.functions,
    );
  }

  Map<String, double> get _regVars => {
        'x': _regs['x'] ?? 0.0,
        'y': _regs['y'] ?? 0.0,
      };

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

  void _consumeModifiers() {
    _isShift = false;
    _isAlpha = false;
    _isSto = false;
  }

  void _insert(String token, {bool isOperator = false, bool keepHyp = false}) {
    setState(() {
      _infoBanner = null;
      _error = null;
      _historyIdx = -1;

      if (_justEvaluated) {
        if (isOperator) {
          _expr = 'Ans$token';
          _cursor = _expr.length;
        } else {
          _expr = token;
          _cursor = _expr.length;
        }
        _justEvaluated = false;
      } else {
        final safeCur = _cursor.clamp(0, _expr.length);
        _expr = _expr.substring(0, safeCur) + token + _expr.substring(safeCur);
        _cursor = safeCur + token.length;
      }
      _consumeModifiers();
      if (!keepHyp) _isHyp = false;
      _displayMode = _DisplayMode.decimal;
    });
  }

  void _handleAlphaVar(String regKey, String displayToken) {
    final key = regKey.toLowerCase();
    if (_isSto) {
      setState(() {
        _regs[key] = _lastValue;
        _infoBanner = 'Ans → ${regKey.toUpperCase()} (${MathEvaluator.formatResult(_lastValue)})';
        _consumeModifiers();
      });
      return;
    }
    _insert(displayToken);
  }

  void _moveCursor(int delta) {
    setState(() {
      _justEvaluated = false;
      _cursor = (_cursor + delta).clamp(0, _expr.length);
    });
  }

  void _replayHistory(int delta) {
    if (_history.isEmpty) return;
    setState(() {
      if (_historyIdx == -1 && delta > 0) {
        _historyIdx = 0;
      } else {
        _historyIdx = (_historyIdx + delta).clamp(0, _history.length - 1);
      }
      final item = _history[_historyIdx];
      _expr = item.expression;
      _cursor = _expr.length;
      _displayResult = item.result;
      _justEvaluated = false;
      _error = null;
    });
  }

  void _backspace() {
    if (_expr.isEmpty || _cursor <= 0) return;
    setState(() {
      _justEvaluated = false;
      _infoBanner = null;
      _error = null;
      final before = _expr.substring(0, _cursor);
      final after = _expr.substring(_cursor);
      final match = RegExp(
        r'(PreAns|asinh|acosh|atanh|polang|ranint|nroot|floor|round|asin|acos|atan|acot|sinh|cosh|tanh|sqrt|cbrt|log2|logb|ceil|recx|recy|sin|cos|tan|cot|sec|csc|log|exp|abs|mod|npr|ncr|gcd|lcm|pol|dms|ran|Ans|ln|pi)\(?$',
      ).firstMatch(before);
      final cutLen = match != null ? before.length - match.start : 1;
      _expr = before.substring(0, before.length - cutLen) + after;
      _cursor = (before.length - cutLen).clamp(0, _expr.length);
      _consumeModifiers();
    });
  }

  void _clearAll() {
    setState(() {
      _expr = '';
      _cursor = 0;
      _lastValue = 0.0;
      _displayResult = '0';
      _error = null;
      _infoBanner = null;
      _justEvaluated = false;
      _historyIdx = -1;
      _displayMode = _DisplayMode.decimal;
      _consumeModifiers();
      _isHyp = false;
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
        variables: _regVars,
        env: _effectiveEnv,
      );
      final formatted = _formatByMode(val);
      setState(() {
        _history.insert(0, _CalcHistoryEntry(_expr, formatted, _angleUnit.label));
        if (_history.length > 50) _history.removeLast();
        _historyIdx = -1;
        _preAns = _ans;
        _ans = val;
        _lastValue = val;
        _displayResult = formatted;
        _error = null;
        _infoBanner = null;
        _justEvaluated = true;
        _consumeModifiers();
      });
    } on CalcException catch (e) {
      setState(() {
        _error = 'Syntax/Math ERROR: ${e.message}';
        _consumeModifiers();
      });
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
      _displayResult = _formatByMode(_lastValue);
      _consumeModifiers();
    });
  }

  void _toggleEng() {
    setState(() {
      _displayMode = _displayMode == _DisplayMode.eng
          ? _DisplayMode.decimal
          : _DisplayMode.eng;
      _displayResult = _formatByMode(_lastValue);
      _consumeModifiers();
    });
  }

  void _toggleDms() {
    setState(() {
      _displayMode = _displayMode == _DisplayMode.dms
          ? _DisplayMode.decimal
          : _DisplayMode.dms;
      _displayResult = _formatByMode(_lastValue);
      _consumeModifiers();
    });
  }

  void _runPrimeFactor() {
    try {
      final factors = CasioExtras.primeFactorize(_lastValue);
      setState(() {
        _infoBanner = '${_lastValue.round()} = $factors';
        _error = null;
        _consumeModifiers();
      });
    } on CalcException catch (e) {
      setState(() {
        _error = e.message;
        _consumeModifiers();
      });
    }
  }

  void _memoryPlus(bool subtract) {
    setState(() {
      _regs['m'] = (_regs['m'] ?? 0.0) + (subtract ? -_lastValue : _lastValue);
      _infoBanner =
          'M = ${MathEvaluator.formatResult(_regs['m']!)} (${subtract ? 'M−' : 'M+'})';
      _consumeModifiers();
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
            env: _effectiveEnv,
          );
          if (v == null) throw const CalcException('Integral undefined on [a,b]');
          res = v;
          label = '∫[$a,$b]($expr)dx';
        case _CalcDrawer.derivative:
          final v = GraphAnalyzer.derivative1(
            expr,
            a,
            useDegrees: useDeg,
            env: _effectiveEnv,
          );
          final v2 = GraphAnalyzer.derivative2(
            expr,
            a,
            useDegrees: useDeg,
            env: _effectiveEnv,
          );
          if (v == null) throw const CalcException('Derivative undefined at x₀');
          res = v;
          label = 'd/dx($expr)|x=$a';
          _infoBanner = v2 == null
              ? null
              : 'd²/dx² = ${MathEvaluator.formatResult(v2)}';
        case _CalcDrawer.solve:
          res = CasioExtras.solveRoot(
            expr,
            a,
            useDegrees: useDeg,
            env: _effectiveEnv,
          );
          label = 'SOLVE($expr=0, x₀=$a)';
        case _CalcDrawer.summation:
          res = CasioExtras.summation(
            expr,
            a.round(),
            b.round(),
            useDegrees: useDeg,
            env: _effectiveEnv,
          );
          label = 'Σ(${a.round()}..${b.round()}) $expr';
        case _CalcDrawer.product:
          res = CasioExtras.product(
            expr,
            a.round(),
            b.round(),
            useDegrees: useDeg,
            env: _effectiveEnv,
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
        _cursor = _expr.length;
        _displayResult = formatted;
        _history.insert(0, _CalcHistoryEntry(label, formatted, _angleUnit.label));
        _error = null;
        _justEvaluated = true;
      });
    } on CalcException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _cycleAngleUnit() {
    final next = _angleUnit.next;
    setState(() {
      _angleUnit = next;
      _consumeModifiers();
    });
    widget.onAngleUnitChanged?.call(next);
  }

  Future<void> _copyResult() async {
    await Clipboard.setData(ClipboardData(text: _displayResult));
    if (!mounted) return;
    setState(() {
      _infoBanner = 'Copied: $_displayResult ✓';
      _consumeModifiers();
    });
  }

  Future<void> _pasteExpr() async {
    final data = await Clipboard.getData('text/plain');
    final txt = data?.text?.trim();
    if (txt != null && txt.isNotEmpty) {
      _insert(txt);
    }
  }

  String get _exprWithCursor {
    final safe = _cursor.clamp(0, _expr.length);
    return '${_expr.substring(0, safe)}│${_expr.substring(safe)}';
  }

  @override
  Widget build(BuildContext context) {
    final content = Container(
      color: _CasioColors.chassis,
      child: SafeArea(
        top: !widget.embedded,
        child: Column(
          children: [
            // Classic Casio fx-991EX LCD Screen
            _buildLcdScreen(),

            // Optional Calculus / Solver drawer
            if (_drawer != _CalcDrawer.none) _buildCalculusDrawer(),

            // User constants & functions strip (if any)
            if (widget.env.constants.isNotEmpty ||
                widget.env.functions.isNotEmpty)
              _buildUserDefsStrip(),

            // History view OR Authentic Casio ClassWiz Keypad
            if (_showHistory)
              Expanded(child: _buildHistory())
            else
              Expanded(child: _buildCasioKeypad()),
          ],
        ),
      ),
    );

    if (widget.embedded) return content;

    return CupertinoPageScaffold(
      backgroundColor: _CasioColors.chassis,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: _CasioColors.bezel,
        border: const Border(bottom: BorderSide(color: _CasioColors.chassisEdge)),
        middle: const Text(
          'fx-991EX · gravity',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: CupertinoColors.white,
          ),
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

  Widget _buildLcdScreen() {
    final hasM = (_regs['m'] ?? 0.0).abs() > 1e-12;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 7),
      decoration: BoxDecoration(
        color: _CasioColors.lcdBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _CasioColors.lcdBorder, width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Authentic Casio LCD top annunciator strip
          Row(
            children: [
              _LcdBadge('S', active: _isShift),
              const SizedBox(width: 4),
              _LcdBadge('A', active: _isAlpha),
              const SizedBox(width: 4),
              _LcdBadge('STO', active: _isSto),
              const SizedBox(width: 4),
              _LcdBadge('HYP', active: _isHyp),
              const SizedBox(width: 4),
              _LcdBadge('M', active: hasM),
              const SizedBox(width: 4),
              _LcdBadge(
                _angleUnit.label,
                active: true,
                onTap: _cycleAngleUnit,
              ),
              const Spacer(),
              Text(
                _displayMode == _DisplayMode.improperFrac
                    ? 'a/b'
                    : _displayMode == _DisplayMode.mixedFrac
                        ? 'w a/b'
                        : _displayMode == _DisplayMode.eng
                            ? 'ENG'
                            : _displayMode == _DisplayMode.dms
                                ? 'DMS'
                                : 'Math ▲▼',
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: _CasioColors.lcdSubInk,
                  fontFeatures: AppTypography.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          // Top expression line with blinking-style insertion cursor
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Text(
              _justEvaluated ? _expr : _exprWithCursor,
              style: TextStyle(
                fontFamily: AppTypography.monoFamily,
                fontFamilyFallback: AppTypography.monoFallback,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _CasioColors.lcdInk,
                fontFeatures: AppTypography.tabular,
              ),
            ),
          ),
          const SizedBox(height: 2),
          // Bottom right result line
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Text(
              _error ?? _displayResult,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: AppTypography.monoFamily,
                fontFamilyFallback: AppTypography.monoFallback,
                fontSize: _error != null ? 13 : 26,
                fontWeight: FontWeight.w800,
                color: _CasioColors.lcdInk,
                fontFeatures: AppTypography.tabular,
              ),
            ),
          ),
          if (_infoBanner != null)
            Text(
              _infoBanner!,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: AppTypography.monoFamily,
                fontFamilyFallback: AppTypography.monoFallback,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: _CasioColors.lcdSubInk,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildUserDefsStrip() {
    return SizedBox(
      height: 24,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          ...widget.env.constants.map(
            (c) => Padding(
              padding: const EdgeInsets.only(right: 5),
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                minimumSize: Size.zero,
                color: _CasioColors.funcKey,
                borderRadius: BorderRadius.circular(5),
                onPressed: () => _insert(c.name),
                child: Text(
                  c.name,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _CasioColors.alphaLegend,
                  ),
                ),
              ),
            ),
          ),
          ...widget.env.functions.map(
            (f) => Padding(
              padding: const EdgeInsets.only(right: 5),
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                minimumSize: Size.zero,
                color: _CasioColors.funcKey,
                borderRadius: BorderRadius.circular(5),
                onPressed: () => _insert('${f.name}('),
                child: Text(
                  '${f.name}(',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _CasioColors.shiftLegend,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalculusDrawer() {
    String title;
    String aLabel;
    String? bLabel;
    switch (_drawer) {
      case _CalcDrawer.integral:
        title = '∫dx  Definite Integral [a, b]';
        aLabel = 'a';
        bLabel = 'b';
      case _CalcDrawer.derivative:
        title = 'd/dx  Derivative at x₀';
        aLabel = 'x₀';
      case _CalcDrawer.solve:
        title = 'SOLVE  f(x) = 0 near x₀';
        aLabel = 'x₀';
      case _CalcDrawer.summation:
        title = 'Σ  Summation (x = a..b)';
        aLabel = 'a';
        bLabel = 'b';
      case _CalcDrawer.product:
        title = 'Π  Product (x = a..b)';
        aLabel = 'a';
        bLabel = 'b';
      case _CalcDrawer.none:
        return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _CasioColors.bezel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _CasioColors.chassisEdge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _CasioColors.shiftLegend,
                  ),
                ),
              ),
              CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                onPressed: () => setState(() => _drawer = _CalcDrawer.none),
                child: const Icon(
                  CupertinoIcons.xmark_circle_fill,
                  size: 16,
                  color: _CasioColors.digitKey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                flex: 5,
                child: CupertinoTextField(
                  controller: _calcExprCtrl,
                  placeholder: 'f(x)',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: _CasioColors.lcdInk,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: BoxDecoration(
                    color: _CasioColors.lcdBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              SizedBox(
                width: 46,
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
                  style: const TextStyle(
                    fontSize: 12,
                    color: _CasioColors.lcdInk,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: BoxDecoration(
                    color: _CasioColors.lcdBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
              if (bLabel != null) ...[
                const SizedBox(width: 5),
                SizedBox(
                  width: 46,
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
                    style: const TextStyle(
                      fontSize: 12,
                      color: _CasioColors.lcdInk,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: BoxDecoration(
                      color: _CasioColors.lcdBg,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                minimumSize: Size.zero,
                color: _CasioColors.shiftKey,
                borderRadius: BorderRadius.circular(6),
                onPressed: _runCalculusDrawer,
                child: const Text(
                  '=',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: _CasioColors.lcdInk,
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
      return const Center(
        child: Text(
          'No replay history yet',
          style: TextStyle(color: _CasioColors.digitKey, fontSize: 14),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _history.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, idx) {
        if (idx == _history.length) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CupertinoButton(
                onPressed: () => setState(() => _showHistory = false),
                child: const Text(
                  'Back to Keypad',
                  style: TextStyle(color: _CasioColors.alphaLegend),
                ),
              ),
              CupertinoButton(
                onPressed: () => setState(_history.clear),
                child: const Text(
                  'CLR All',
                  style: TextStyle(color: _CasioColors.shiftLegend),
                ),
              ),
            ],
          );
        }
        final e = _history[idx];
        return CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () {
            setState(() {
              _expr = e.expression;
              _cursor = _expr.length;
              _displayResult = e.result;
              _showHistory = false;
              _justEvaluated = false;
            });
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _CasioColors.lcdBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _CasioColors.lcdBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${e.expression}  [${e.angleLabel}]',
                  style: const TextStyle(
                    fontSize: 12,
                    color: _CasioColors.lcdSubInk,
                    fontFeatures: AppTypography.tabular,
                  ),
                ),
                Text(
                  '= ${e.result}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _CasioColors.lcdInk,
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

  Widget _buildCasioKeypad() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
      child: Column(
        children: [
          // Top control cluster: SHIFT / ALPHA / REPLAY D-PAD / MODE / HIST
          Expanded(
            flex: 12,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _RoundPillKey(
                              label: 'SHIFT',
                              bg: _CasioColors.shiftKey,
                              fg: _CasioColors.lcdInk,
                              glow: _isShift,
                              onTap: () => setState(() {
                                _isShift = !_isShift;
                                if (_isShift) _isAlpha = false;
                              }),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _RoundPillKey(
                              label: 'ALPHA',
                              bg: _CasioColors.alphaKey,
                              fg: _CasioColors.lcdInk,
                              glow: _isAlpha,
                              onTap: () => setState(() {
                                _isAlpha = !_isAlpha;
                                if (_isAlpha) _isShift = false;
                              }),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: _CasioKey(
                                label: 'CALC',
                                shiftText: 'SOLVE',
                                onTap: () => setState(
                                  () => _drawer = _CalcDrawer.solve,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _CasioKey(
                                label: '∫dx',
                                shiftText: 'd/dx',
                                onTap: () {
                                  setState(() {
                                    _drawer = _isShift
                                        ? _CalcDrawer.derivative
                                        : _CalcDrawer.integral;
                                    _consumeModifiers();
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                // Signature oval Casio Replay D-pad
                _ReplayPad(
                  onUp: () => _replayHistory(1),
                  onDown: () => _replayHistory(-1),
                  onLeft: () => _moveCursor(-1),
                  onRight: () => _moveCursor(1),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _RoundPillKey(
                              label: _angleUnit.label,
                              bg: _CasioColors.modeKey,
                              fg: CupertinoColors.white,
                              onTap: _cycleAngleUnit,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _RoundPillKey(
                              label: _showHistory ? 'KEY' : 'HIST',
                              bg: _CasioColors.modeKey,
                              fg: _CasioColors.shiftLegend,
                              onTap: () => setState(
                                () => _showHistory = !_showHistory,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: _CasioKey(
                                label: 'x⁻¹',
                                shiftText: 'x!',
                                onTap: () {
                                  final tok = _isShift ? '!' : '^-1';
                                  _insert(tok, isOperator: true);
                                },
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _CasioKey(
                                label: 'Log□',
                                shiftText: 'Σ',
                                alphaText: 'Π',
                                onTap: () {
                                  if (_isShift) {
                                    setState(() {
                                      _drawer = _CalcDrawer.summation;
                                      _consumeModifiers();
                                    });
                                  } else if (_isAlpha) {
                                    setState(() {
                                      _drawer = _CalcDrawer.product;
                                      _consumeModifiers();
                                    });
                                  } else {
                                    _insert('logb(');
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Row: a/b, √, x², xʸ, Log, Ln
          _keyRow([
            _CasioKey(
              label: 'a/b',
              shiftText: 'mod',
              alphaText: 'log₂',
              onTap: () {
                if (_isShift) {
                  _insert(' mod ', isOperator: true);
                } else if (_isAlpha) {
                  _insert('log2(');
                } else {
                  _insert('/');
                }
              },
            ),
            _CasioKey(
              label: '√□',
              shiftText: '∛',
              onTap: () => _insert(_isShift ? 'cbrt(' : 'sqrt('),
            ),
            _CasioKey(
              label: 'x²',
              shiftText: 'x³',
              onTap: () => _insert(_isShift ? '^3' : '^2', isOperator: true),
            ),
            _CasioKey(
              label: 'xʸ',
              shiftText: 'ⁿ√',
              onTap: () =>
                  _insert(_isShift ? 'nroot(' : '^', isOperator: !_isShift),
            ),
            _CasioKey(
              label: 'Log',
              shiftText: '10ˣ',
              onTap: () => _insert(_isShift ? '10^' : 'log('),
            ),
            _CasioKey(
              label: 'Ln',
              shiftText: 'eˣ',
              alphaText: 'e',
              onTap: () {
                if (_isAlpha) {
                  _insert('e');
                } else {
                  _insert(_isShift ? 'exp(' : 'ln(');
                }
              },
            ),
          ], flex: 9),

          // Row: (-), °'", hyp, Sin, Cos, Tan
          _keyRow([
            _CasioKey(
              label: '(−)',
              shiftText: 'Pol',
              alphaText: 'a',
              onTap: () {
                if (_isShift) {
                  _insert('pol(');
                } else if (_isAlpha) {
                  _handleAlphaVar('a', 'a');
                } else {
                  _insert('-');
                }
              },
            ),
            _CasioKey(
              label: '° \'"',
              shiftText: 'FACT',
              alphaText: 'b',
              onTap: () {
                if (_isShift) {
                  _runPrimeFactor();
                } else if (_isAlpha) {
                  _handleAlphaVar('b', 'b');
                } else {
                  _toggleDms();
                }
              },
            ),
            _CasioKey(
              label: 'hyp',
              shiftText: '|x|',
              alphaText: 'c',
              onTap: () {
                if (_isShift) {
                  _insert('abs(');
                } else if (_isAlpha) {
                  _handleAlphaVar('c', 'c');
                } else {
                  setState(() => _isHyp = !_isHyp);
                }
              },
            ),
            _CasioKey(
              label: _isHyp ? 'sinh' : 'Sin',
              shiftText: _isHyp ? 'asinh' : 'Sin⁻¹',
              alphaText: 'd',
              onTap: () {
                if (_isAlpha) {
                  _handleAlphaVar('d', 'd');
                } else {
                  _insert(
                    _isHyp
                        ? (_isShift ? 'asinh(' : 'sinh(')
                        : (_isShift ? 'asin(' : 'sin('),
                  );
                }
              },
            ),
            _CasioKey(
              label: _isHyp ? 'cosh' : 'Cos',
              shiftText: _isHyp ? 'acosh' : 'Cos⁻¹',
              alphaText: 'e',
              onTap: () {
                if (_isAlpha) {
                  _handleAlphaVar('e', 'e');
                } else {
                  _insert(
                    _isHyp
                        ? (_isShift ? 'acosh(' : 'cosh(')
                        : (_isShift ? 'acos(' : 'cos('),
                  );
                }
              },
            ),
            _CasioKey(
              label: _isHyp ? 'tanh' : 'Tan',
              shiftText: _isHyp ? 'atanh' : 'Tan⁻¹',
              alphaText: 'f',
              onTap: () {
                if (_isAlpha) {
                  _handleAlphaVar('f', 'f');
                } else {
                  _insert(
                    _isHyp
                        ? (_isShift ? 'atanh(' : 'tanh(')
                        : (_isShift ? 'atan(' : 'tan('),
                  );
                }
              },
            ),
          ], flex: 9),

          // Row: RCL/STO, ENG/Cot, (, ), S⇔D, M+/M-
          _keyRow([
            _CasioKey(
              label: 'RCL',
              shiftText: 'STO',
              alphaText: 'M',
              onTap: () {
                if (_isShift) {
                  setState(() {
                    _isSto = true;
                    _isShift = false;
                    _isAlpha = true;
                  });
                } else if (_isAlpha) {
                  _handleAlphaVar('m', 'm');
                } else {
                  _insert(MathEvaluator.formatResult(_regs['m'] ?? 0.0));
                }
              },
            ),
            _CasioKey(
              label: 'ENG',
              shiftText: 'Cot',
              alphaText: 'Cot⁻¹',
              onTap: () {
                if (_isShift) {
                  _insert('cot(');
                } else if (_isAlpha) {
                  _insert('acot(');
                } else {
                  _toggleEng();
                }
              },
            ),
            _CasioKey(
              label: '(',
              shiftText: '%',
              alphaText: ',',
              onTap: () {
                if (_isShift) {
                  _insert('%', isOperator: true);
                } else if (_isAlpha) {
                  _insert(',');
                } else {
                  _insert('(');
                }
              },
            ),
            _CasioKey(
              label: ')',
              shiftText: ',',
              alphaText: 'x',
              onTap: () {
                if (_isShift) {
                  _insert(',');
                } else if (_isAlpha) {
                  _handleAlphaVar('x', 'x');
                } else {
                  _insert(')');
                }
              },
            ),
            _CasioKey(
              label: 'S⇔D',
              shiftText: 'Rec',
              alphaText: 'y',
              onTap: () {
                if (_isShift) {
                  _insert('recx(');
                } else if (_isAlpha) {
                  _handleAlphaVar('y', 'y');
                } else {
                  _cycleSD();
                }
              },
            ),
            _CasioKey(
              label: 'M+',
              shiftText: 'M−',
              alphaText: 'm',
              onTap: () {
                if (_isAlpha) {
                  _handleAlphaVar('m', 'm');
                } else {
                  _memoryPlus(_isShift);
                }
              },
            ),
          ], flex: 9),

          // Digit rows (5 columns, authentic Casio slate & white keys!)
          _keyRow([
            _CasioKey(
              label: '7',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'Copy',
              onTap: () => _isShift ? _copyResult() : _insert('7'),
            ),
            _CasioKey(
              label: '8',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'Paste',
              onTap: () => _isShift ? _pasteExpr() : _insert('8'),
            ),
            _CasioKey(
              label: '9',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'Ran#',
              alphaText: 'RanInt',
              onTap: () {
                if (_isShift) {
                  _insert('ran()');
                } else if (_isAlpha) {
                  _insert('ranint(');
                } else {
                  _insert('9');
                }
              },
            ),
            _CasioKey(
              label: '⌫',
              bg: _CasioColors.acKey,
              fg: _CasioColors.digitText,
              fontSize: 17,
              onTap: _backspace,
            ),
            _CasioKey(
              label: 'AC',
              bg: _CasioColors.acKey,
              fg: _CasioColors.digitText,
              fontSize: 15,
              shiftText: 'CLR',
              onTap: _clearAll,
            ),
          ], flex: 10),

          _keyRow([
            _CasioKey(
              label: '4',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'nPr',
              alphaText: 'GCD',
              onTap: () {
                if (_isShift) {
                  _insert('npr(');
                } else if (_isAlpha) {
                  _insert('gcd(');
                } else {
                  _insert('4');
                }
              },
            ),
            _CasioKey(
              label: '5',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'nCr',
              alphaText: 'LCM',
              onTap: () {
                if (_isShift) {
                  _insert('ncr(');
                } else if (_isAlpha) {
                  _insert('lcm(');
                } else {
                  _insert('5');
                }
              },
            ),
            _CasioKey(
              label: '6',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'sec',
              alphaText: 'csc',
              onTap: () {
                if (_isShift) {
                  _insert('sec(');
                } else if (_isAlpha) {
                  _insert('csc(');
                } else {
                  _insert('6');
                }
              },
            ),
            _CasioKey(
              label: '×',
              bg: _CasioColors.opKey,
              fg: _CasioColors.opText,
              fontSize: 22,
              shiftText: 'nPr',
              alphaText: 'GCD',
              onTap: () {
                if (_isShift) {
                  _insert('npr(');
                } else if (_isAlpha) {
                  _insert('gcd(');
                } else {
                  _insert('×', isOperator: true);
                }
              },
            ),
            _CasioKey(
              label: '÷',
              bg: _CasioColors.opKey,
              fg: _CasioColors.opText,
              fontSize: 22,
              shiftText: 'nCr',
              alphaText: 'LCM',
              onTap: () {
                if (_isShift) {
                  _insert('ncr(');
                } else if (_isAlpha) {
                  _insert('lcm(');
                } else {
                  _insert('÷', isOperator: true);
                }
              },
            ),
          ], flex: 10),

          _keyRow([
            _CasioKey(
              label: '1',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'Pol',
              alphaText: 'Ceil',
              onTap: () {
                if (_isShift) {
                  _insert('pol(');
                } else if (_isAlpha) {
                  _insert('ceil(');
                } else {
                  _insert('1');
                }
              },
            ),
            _CasioKey(
              label: '2',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'Rec',
              alphaText: 'Floor',
              onTap: () {
                if (_isShift) {
                  _insert('recx(');
                } else if (_isAlpha) {
                  _insert('floor(');
                } else {
                  _insert('2');
                }
              },
            ),
            _CasioKey(
              label: '3',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'round',
              alphaText: 'abs',
              onTap: () {
                if (_isShift) {
                  _insert('round(');
                } else if (_isAlpha) {
                  _insert('abs(');
                } else {
                  _insert('3');
                }
              },
            ),
            _CasioKey(
              label: '+',
              bg: _CasioColors.opKey,
              fg: _CasioColors.opText,
              fontSize: 22,
              shiftText: 'Pol',
              alphaText: 'Ceil',
              onTap: () {
                if (_isShift) {
                  _insert('pol(');
                } else if (_isAlpha) {
                  _insert('ceil(');
                } else {
                  _insert('+', isOperator: true);
                }
              },
            ),
            _CasioKey(
              label: '−',
              bg: _CasioColors.opKey,
              fg: _CasioColors.opText,
              fontSize: 22,
              shiftText: 'Rec',
              alphaText: 'Floor',
              onTap: () {
                if (_isShift) {
                  _insert('recx(');
                } else if (_isAlpha) {
                  _insert('floor(');
                } else {
                  _insert('-', isOperator: true);
                }
              },
            ),
          ], flex: 10),

          _keyRow([
            _CasioKey(
              label: '0',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 19,
              shiftText: 'Copy',
              alphaText: 'Paste',
              onTap: () {
                if (_isShift) {
                  _copyResult();
                } else if (_isAlpha) {
                  _pasteExpr();
                } else {
                  _insert('0');
                }
              },
            ),
            _CasioKey(
              label: '.',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 22,
              shiftText: 'Ran#',
              alphaText: 'RanInt',
              onTap: () {
                if (_isShift) {
                  _insert('ran()');
                } else if (_isAlpha) {
                  _insert('ranint(');
                } else {
                  _insert('.');
                }
              },
            ),
            _CasioKey(
              label: 'Exp',
              bg: _CasioColors.digitKey,
              fg: _CasioColors.digitText,
              fontSize: 14,
              shiftText: 'π',
              alphaText: 'e',
              onTap: () {
                if (_isShift) {
                  _insert('π');
                } else if (_isAlpha) {
                  _insert('e');
                } else {
                  _insert('*10^', isOperator: true);
                }
              },
            ),
            _CasioKey(
              label: 'Ans',
              bg: _CasioColors.eqKey,
              fg: _CasioColors.opText,
              fontSize: 15,
              alphaText: 'PreAns',
              onTap: () => _insert(_isAlpha ? 'PreAns' : 'Ans'),
            ),
            _CasioKey(
              label: '=',
              bg: _CasioColors.eqKey,
              fg: _CasioColors.opText,
              fontSize: 24,
              shiftText: 'History',
              onTap: () {
                if (_isShift) {
                  setState(() {
                    _showHistory = true;
                    _consumeModifiers();
                  });
                } else {
                  _evaluate();
                }
              },
            ),
          ], flex: 10),
        ],
      ),
    );
  }

  Widget _keyRow(List<Widget> keys, {required int flex}) {
    return Expanded(
      flex: flex,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < keys.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: keys[i]),
          ],
        ],
      ),
    );
  }
}

class _LcdBadge extends StatelessWidget {
  const _LcdBadge(this.label, {required this.active, this.onTap});
  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: active ? _CasioColors.lcdInk : const Color(0x00000000),
        borderRadius: BorderRadius.circular(2.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: active
              ? _CasioColors.lcdBg
              : _CasioColors.lcdSubInk.withValues(alpha: 0.3),
        ),
      ),
    );
    if (onTap == null) return box;
    return GestureDetector(onTap: onTap, child: box);
  }
}

class _RoundPillKey extends StatelessWidget {
  const _RoundPillKey({
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
    this.glow = false,
  });

  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Container(
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: glow ? CupertinoColors.white : const Color(0x33000000),
            width: glow ? 1.8 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class _ReplayPad extends StatelessWidget {
  const _ReplayPad({
    required this.onUp,
    required this.onDown,
    required this.onLeft,
    required this.onRight,
  });

  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onLeft;
  final VoidCallback onRight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 54,
      decoration: BoxDecoration(
        color: _CasioColors.dpad,
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: _CasioColors.bezel, width: 1.8),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: _CasioColors.dpadInner,
              shape: BoxShape.circle,
            ),
          ),
          Positioned(
            top: 2,
            child: GestureDetector(
              onTap: onUp,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Icon(
                  CupertinoIcons.arrowtriangle_up_fill,
                  size: 10,
                  color: CupertinoColors.white,
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 2,
            child: GestureDetector(
              onTap: onDown,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Icon(
                  CupertinoIcons.arrowtriangle_down_fill,
                  size: 10,
                  color: CupertinoColors.white,
                ),
              ),
            ),
          ),
          Positioned(
            left: 3,
            child: GestureDetector(
              onTap: onLeft,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                child: Icon(
                  CupertinoIcons.arrowtriangle_left_fill,
                  size: 10,
                  color: CupertinoColors.white,
                ),
              ),
            ),
          ),
          Positioned(
            right: 3,
            child: GestureDetector(
              onTap: onRight,
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                child: Icon(
                  CupertinoIcons.arrowtriangle_right_fill,
                  size: 10,
                  color: CupertinoColors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CasioKey extends StatelessWidget {
  const _CasioKey({
    required this.label,
    required this.onTap,
    this.shiftText,
    this.alphaText,
    this.bg = _CasioColors.funcKey,
    this.fg = _CasioColors.funcText,
    this.fontSize = 12,
  });

  final String label;
  final VoidCallback onTap;
  final String? shiftText;
  final String? alphaText;
  final Color bg;
  final Color fg;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Dual printed Casio SHIFT (lime) / ALPHA (cyan) legend strip above key
        SizedBox(
          height: 11,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (shiftText != null)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      shiftText!,
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: _CasioColors.shiftLegend,
                      ),
                    ),
                  ),
                )
              else
                const SizedBox.shrink(),
              if (alphaText != null)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      alphaText!,
                      style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: _CasioColors.alphaLegend,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            onPressed: onTap,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0x44000000),
                  width: 0.9,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      color: fg,
                      fontFeatures: AppTypography.tabular,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
