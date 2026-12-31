/// Full-fledged iOS-styled scientific calculator sheet with DEG/RAD mode,
/// 2nd inverse & hyperbolic functions, memory registers, history tape,
/// live preview, clipboard copy, and light/dark theme support.
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../solver/math_evaluator.dart';
import '../theme/ios_theme.dart';

class _CalcHistoryEntry {
  const _CalcHistoryEntry(this.expression, this.result, this.useDegrees);
  final String expression;
  final String result;
  final bool useDegrees;
}

class ScientificCalculatorSheet extends StatefulWidget {
  const ScientificCalculatorSheet({super.key, this.embedded = false});
  final bool embedded;

  @override
  State<ScientificCalculatorSheet> createState() =>
      _ScientificCalculatorSheetState();
}

class _ScientificCalculatorSheetState extends State<ScientificCalculatorSheet> {
  String _expr = '';
  String _preview = '0';
  String? _error;
  bool _useDegrees = true;
  bool _isSecond = false;
  bool _showHistory = false;
  bool _justEvaluated = false;
  bool _copied = false;
  double _ans = 0.0;
  double _memory = 0.0;
  final List<_CalcHistoryEntry> _history = [];

  void _updatePreview() {
    if (_expr.trim().isEmpty) {
      _preview = '0';
      _error = null;
      return;
    }
    try {
      final val = MathEvaluator.evaluate(
        _expr,
        useDegrees: _useDegrees,
        ans: _ans,
      );
      _preview = MathEvaluator.formatResult(val);
      _error = null;
    } on CalcException {
      // Keep quiet live preview while expression is incomplete.
      _error = null;
    }
  }

  void _append(String token, {bool isOperator = false}) {
    setState(() {
      if (_justEvaluated) {
        if (isOperator) {
          _expr = _preview == '0' ? 'Ans$token' : '$_preview$token';
        } else {
          _expr = token;
        }
        _justEvaluated = false;
      } else {
        _expr += token;
      }
      _error = null;
      _updatePreview();
    });
  }

  void _backspace() {
    if (_expr.isEmpty) return;
    setState(() {
      _justEvaluated = false;
      // Remove multi-char function names cleanly when deleting.
      final match = RegExp(
        r'(asinh|acosh|atanh|asin|acos|atan|sinh|cosh|tanh|sqrt|cbrt|sin|cos|tan|log|exp|abs|mod|Ans|ln)\(?$',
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
      _preview = '0';
      _error = null;
      _justEvaluated = false;
    });
  }

  void _toggleSign() {
    setState(() {
      if (_justEvaluated) {
        if (_preview.startsWith('-')) {
          _expr = _preview.substring(1);
        } else if (_preview != '0') {
          _expr = '-$_preview';
        }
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
        useDegrees: _useDegrees,
        ans: _ans,
      );
      final formatted = MathEvaluator.formatResult(val);
      setState(() {
        _history.insert(0, _CalcHistoryEntry(_expr, formatted, _useDegrees));
        if (_history.length > 40) _history.removeLast();
        _ans = val;
        _preview = formatted;
        _error = null;
        _justEvaluated = true;
      });
    } on CalcException catch (e) {
      setState(() {
        _error = e.message;
      });
    }
  }

  void _memoryOp(String op) {
    final current = _currentNumericValue();
    setState(() {
      switch (op) {
        case 'MC':
          _memory = 0.0;
        case 'MR':
          _append(MathEvaluator.formatResult(_memory));
        case 'M+':
          if (current != null) _memory += current;
        case 'M-':
          if (current != null) _memory -= current;
      }
    });
  }

  double? _currentNumericValue() {
    if (_expr.trim().isEmpty) return _ans;
    try {
      return MathEvaluator.evaluate(_expr, useDegrees: _useDegrees, ans: _ans);
    } on CalcException {
      return null;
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

  @override
  Widget build(BuildContext context) {
    final content = SafeArea(
      top: !widget.embedded,
      child: Column(
        children: [
          // Display area
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              border: Border(bottom: BorderSide(color: AppColors.hairline)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _BadgeToggle(
                      label: _useDegrees ? 'DEG' : 'RAD',
                      active: true,
                      onTap: () {
                        setState(() {
                          _useDegrees = !_useDegrees;
                          _updatePreview();
                        });
                      },
                    ),
                    const SizedBox(width: 6),
                    _BadgeToggle(
                      label: '2nd',
                      active: _isSecond,
                      onTap: () => setState(() => _isSecond = !_isSecond),
                    ),
                    const Spacer(),
                    if (_memory.abs() > 1e-12) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.moment.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'M = ${MathEvaluator.formatResult(_memory)}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.moment,
                            fontFeatures: AppTypography.tabular,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (widget.embedded) ...[
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: Size.zero,
                        onPressed: () =>
                            setState(() => _showHistory = !_showHistory),
                        child: Icon(
                          CupertinoIcons.clock,
                          size: 18,
                          color: _showHistory
                              ? AppColors.accent
                              : AppColors.inkSecondary,
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: Size.zero,
                        onPressed: _copyResult,
                        child: Icon(
                          _copied
                              ? CupertinoIcons.checkmark_alt
                              : CupertinoIcons.doc_on_doc,
                          size: 17,
                          color: _copied ? AppColors.success : AppColors.accent,
                        ),
                      ),
                    ],
                  ],
                ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      _expr.isEmpty ? ' ' : _expr,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkSecondary,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      _error ?? _preview,
                      style: TextStyle(
                        fontSize: _error != null ? 18 : 34,
                        fontWeight: FontWeight.w700,
                        color: _error != null ? AppColors.danger : AppColors.ink,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // History tape OR keypad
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
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
              onPressed: () => setState(() => _showHistory = !_showHistory),
              child: Icon(
                CupertinoIcons.clock,
                size: 19,
                color: _showHistory ? AppColors.accent : AppColors.inkSecondary,
              ),
            ),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
              onPressed: _copyResult,
              child: Icon(
                _copied
                    ? CupertinoIcons.checkmark_alt
                    : CupertinoIcons.doc_on_doc,
                size: 18,
                color: _copied ? AppColors.success : AppColors.accent,
              ),
            ),
          ],
        ),
      ),
      child: content,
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
              _expr = entry.expression;
              _useDegrees = entry.useDegrees;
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
                  '${entry.expression}  [${entry.useDegrees ? 'DEG' : 'RAD'}]',
                  style: TextStyle(
                    fontSize: 13,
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
    final rows = <List<_KeySpec>>[
      // Memory + parens + clear
      [
        _KeySpec('MC', () => _memoryOp('MC'), kind: _KeyKind.muted),
        _KeySpec('MR', () => _memoryOp('MR'), kind: _KeyKind.muted),
        _KeySpec('M+', () => _memoryOp('M+'), kind: _KeyKind.muted),
        _KeySpec('M−', () => _memoryOp('M-'), kind: _KeyKind.muted),
        _KeySpec('AC', _clearAll, kind: _KeyKind.danger),
      ],
      // Scientific row 1
      [
        _KeySpec(
          _isSecond ? 'asin' : 'sin',
          () => _append(_isSecond ? 'asin(' : 'sin('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? 'acos' : 'cos',
          () => _append(_isSecond ? 'acos(' : 'cos('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? 'atan' : 'tan',
          () => _append(_isSecond ? 'atan(' : 'tan('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? 'eˣ' : 'ln',
          () => _append(_isSecond ? 'exp(' : 'ln('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? '10ˣ' : 'log',
          () => _append(_isSecond ? '10^' : 'log('),
          kind: _KeyKind.func,
        ),
      ],
      // Scientific row 2
      [
        _KeySpec(
          _isSecond ? 'sinh' : 'x²',
          () => _append(_isSecond ? 'sinh(' : '^2', isOperator: !_isSecond),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? 'cosh' : 'xʸ',
          () => _append(_isSecond ? 'cosh(' : '^', isOperator: !_isSecond),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? 'tanh' : '√x',
          () => _append(_isSecond ? 'tanh(' : 'sqrt('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? '∛x' : '1/x',
          () => _append(_isSecond ? 'cbrt(' : 'inv('),
          kind: _KeyKind.func,
        ),
        _KeySpec(
          _isSecond ? '|x|' : 'n!',
          () => _append(_isSecond ? 'abs(' : '!', isOperator: !_isSecond),
          kind: _KeyKind.func,
        ),
      ],
      // Constants + parens + backspace + divide
      [
        _KeySpec('π', () => _append('π'), kind: _KeyKind.func),
        _KeySpec('(', () => _append('('), kind: _KeyKind.muted),
        _KeySpec(')', () => _append(')'), kind: _KeyKind.muted),
        _KeySpec('⌫', _backspace, kind: _KeyKind.muted),
        _KeySpec('÷', () => _append('÷', isOperator: true), kind: _KeyKind.op),
      ],
      // Digits 7-9
      [
        _KeySpec('e', () => _append('e'), kind: _KeyKind.func),
        _KeySpec('7', () => _append('7')),
        _KeySpec('8', () => _append('8')),
        _KeySpec('9', () => _append('9')),
        _KeySpec('×', () => _append('×', isOperator: true), kind: _KeyKind.op),
      ],
      // Digits 4-6
      [
        _KeySpec('Ans', () => _append('Ans'), kind: _KeyKind.func),
        _KeySpec('4', () => _append('4')),
        _KeySpec('5', () => _append('5')),
        _KeySpec('6', () => _append('6')),
        _KeySpec('−', () => _append('-', isOperator: true), kind: _KeyKind.op),
      ],
      // Digits 1-3
      [
        _KeySpec('±', _toggleSign, kind: _KeyKind.func),
        _KeySpec('1', () => _append('1')),
        _KeySpec('2', () => _append('2')),
        _KeySpec('3', () => _append('3')),
        _KeySpec('+', () => _append('+', isOperator: true), kind: _KeyKind.op),
      ],
      // Bottom row
      [
        _KeySpec('mod', () => _append(' mod ', isOperator: true), kind: _KeyKind.func),
        _KeySpec('%', () => _append('%', isOperator: true), kind: _KeyKind.muted),
        _KeySpec('0', () => _append('0')),
        _KeySpec('.', () => _append('.')),
        _KeySpec('=', _evaluate, kind: _KeyKind.equals),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: Column(
        children: rows.map((row) {
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: row.map((spec) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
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

enum _KeyKind { digit, func, muted, op, danger, equals }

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
        fontSize = 20;
        weight = FontWeight.w600;
      case _KeyKind.func:
        bg = AppColors.subtleFill;
        fg = AppColors.ink;
        fontSize = 13.5;
        weight = FontWeight.w600;
      case _KeyKind.muted:
        bg = AppColors.subtleFill;
        fg = AppColors.inkSecondary;
        fontSize = 14;
        weight = FontWeight.w600;
      case _KeyKind.op:
        bg = AppColors.accentSoft;
        fg = AppColors.accent;
        fontSize = 22;
        weight = FontWeight.w700;
      case _KeyKind.danger:
        bg = AppColors.danger.withValues(alpha: 0.14);
        fg = AppColors.danger;
        fontSize = 14.5;
        weight = FontWeight.w700;
      case _KeyKind.equals:
        bg = AppColors.accent;
        fg = CupertinoColors.white;
        fontSize = 24;
        weight = FontWeight.w700;
    }

    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      color: bg,
      borderRadius: BorderRadius.circular(12),
      onPressed: spec.onTap,
      child: Center(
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
    );
  }
}

class _BadgeToggle extends StatelessWidget {
  const _BadgeToggle({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      minimumSize: Size.zero,
      color: active ? AppColors.accentSoft : AppColors.subtleFill,
      borderRadius: BorderRadius.circular(7),
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: active ? AppColors.accent : AppColors.inkSecondary,
        ),
      ),
    );
  }
}
