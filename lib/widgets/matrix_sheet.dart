/// Full-featured up-to-5×5 Matrix Calculator sheet supporting:
/// A+B, A−B, A×B, k·A, Aᵀ, det(A), A⁻¹, trace(A), rank(A), Swap A↔B,
/// inline ± sign toggle for iPhone negative entries, and Copy Result.
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../solver/matrix_math.dart';
import '../theme/ios_theme.dart';

class MatrixSheet extends StatefulWidget {
  const MatrixSheet({
    super.key,
    required this.matrixA,
    required this.matrixB,
    required this.onChanged,
  });

  final MatrixData matrixA;
  final MatrixData matrixB;
  final void Function(MatrixData a, MatrixData b) onChanged;

  @override
  State<MatrixSheet> createState() => _MatrixSheetState();
}

class _MatrixSheetState extends State<MatrixSheet> {
  late MatrixData _a;
  late MatrixData _b;
  bool _editA = true;
  final _scalarCtrl = TextEditingController(text: '2');
  final Map<String, TextEditingController> _cells = {};

  String _resultLabel = 'Result';
  MatrixData? _resultMatrix;
  String? _resultScalar;
  String? _error;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _a = widget.matrixA;
    _b = widget.matrixB;
    _syncControllers();
  }

  String _cellKey(bool isA, int r, int c) => '${isA ? 'A' : 'B'}_${r}_$c';

  void _syncControllers() {
    for (var i = 0; i < _a.rows; i++) {
      for (var j = 0; j < _a.cols; j++) {
        final k = _cellKey(true, i, j);
        final v = _fmt(_a.values[i][j]);
        if (_cells.containsKey(k)) {
          if (_cells[k]!.text != v) _cells[k]!.text = v;
        } else {
          _cells[k] = TextEditingController(text: v);
        }
      }
    }
    for (var i = 0; i < _b.rows; i++) {
      for (var j = 0; j < _b.cols; j++) {
        final k = _cellKey(false, i, j);
        final v = _fmt(_b.values[i][j]);
        if (_cells.containsKey(k)) {
          if (_cells[k]!.text != v) _cells[k]!.text = v;
        } else {
          _cells[k] = TextEditingController(text: v);
        }
      }
    }
  }

  String _fmt(double v) {
    if (v.abs() < 1e-10) return '0';
    if ((v - v.round()).abs() < 1e-9 && v.abs() < 1e9) return '${v.round()}';
    return v.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  @override
  void dispose() {
    _scalarCtrl.dispose();
    for (final c in _cells.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _setDim(bool isA, int newRows, int newCols) {
    final r = newRows.clamp(MatrixMath.minDim, MatrixMath.maxDim);
    final c = newCols.clamp(MatrixMath.minDim, MatrixMath.maxDim);
    setState(() {
      if (isA) {
        _a = _a.resized(r, c);
      } else {
        _b = _b.resized(r, c);
      }
      _syncControllers();
      widget.onChanged(_a, _b);
    });
  }

  void _updateCell(bool isA, int r, int c, String text) {
    final v = double.tryParse(text.trim());
    if (v == null) return;
    if (isA) {
      final copy = List<List<double>>.generate(
        _a.rows,
        (i) => [..._a.values[i]],
      );
      copy[r][c] = v;
      _a = MatrixData(copy);
    } else {
      final copy = List<List<double>>.generate(
        _b.rows,
        (i) => [..._b.values[i]],
      );
      copy[r][c] = v;
      _b = MatrixData(copy);
    }
    widget.onChanged(_a, _b);
  }

  void _toggleCellSign(bool isA, int r, int c) {
    final ctrl = _cells[_cellKey(isA, r, c)]!;
    final raw = ctrl.text.trim();
    final next = raw.startsWith('-')
        ? raw.substring(1)
        : (raw.isEmpty || raw == '0' ? '-' : '-$raw');
    ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _updateCell(isA, r, c, next);
  }

  void _runOp(String op) {
    try {
      setState(() {
        _error = null;
        _resultMatrix = null;
        _resultScalar = null;
        switch (op) {
          case 'A+B':
            _resultLabel = 'A + B';
            _resultMatrix = MatrixMath.add(_a, _b);
          case 'A-B':
            _resultLabel = 'A − B';
            _resultMatrix = MatrixMath.subtract(_a, _b);
          case 'AxB':
            _resultLabel = 'A × B (${_a.rows}×${_b.cols})';
            _resultMatrix = MatrixMath.multiply(_a, _b);
          case 'AT':
            _resultLabel = 'Aᵀ (${_a.cols}×${_a.rows})';
            _resultMatrix = MatrixMath.transpose(_a);
          case 'invA':
            _resultLabel = 'A⁻¹';
            _resultMatrix = MatrixMath.inverse(_a);
          case 'kA':
            final k = double.tryParse(_scalarCtrl.text.trim()) ?? 1.0;
            _resultLabel = '$k · A';
            _resultMatrix = MatrixMath.scalarMultiply(_a, k);
          case 'detA':
            final d = MatrixMath.determinant(_a);
            _resultLabel = 'det(A)';
            _resultScalar = _fmt(d);
          case 'traceA':
            final t = MatrixMath.trace(_a);
            _resultLabel = 'trace(A)';
            _resultScalar = _fmt(t);
          case 'rankA':
            final rk = MatrixMath.rank(_a);
            _resultLabel = 'rank(A)';
            _resultScalar = '$rk';
        }
      });
    } on MatrixException catch (e) {
      setState(() {
        _error = e.message;
        _resultMatrix = null;
        _resultScalar = null;
      });
    }
  }

  void _swapAB() {
    setState(() {
      final tmp = _a;
      _a = _b;
      _b = tmp;
      _syncControllers();
      widget.onChanged(_a, _b);
    });
  }

  Future<void> _copyResult() async {
    final text = _resultMatrix?.formatText() ?? _resultScalar;
    if (text == null) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = _editA ? _a : _b;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        // Selector A vs B + Swap
        Row(
          children: [
            Expanded(
              child: CupertinoSlidingSegmentedControl<bool>(
                backgroundColor: AppColors.subtleFill,
                thumbColor: AppColors.cardBg,
                groupValue: _editA,
                children: {
                  true: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(
                      'Matrix A (${_a.rows}×${_a.cols})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  false: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(
                      'Matrix B (${_b.rows}×${_b.cols})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                },
                onValueChanged: (v) {
                  if (v != null) setState(() => _editA = v);
                },
              ),
            ),
            const SizedBox(width: 8),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              minimumSize: Size.zero,
              color: AppColors.subtleFill,
              borderRadius: BorderRadius.circular(8),
              onPressed: _swapAB,
              child: Icon(
                CupertinoIcons.arrow_left_right,
                size: 15,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Dimension steppers (up to 5x5)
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _DimStepper(
                    label: 'Rows',
                    value: active.rows,
                    onDec: () => _setDim(_editA, active.rows - 1, active.cols),
                    onInc: () => _setDim(_editA, active.rows + 1, active.cols),
                  ),
                  _DimStepper(
                    label: 'Cols',
                    value: active.cols,
                    onDec: () => _setDim(_editA, active.rows, active.cols - 1),
                    onInc: () => _setDim(_editA, active.rows, active.cols + 1),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    minimumSize: Size.zero,
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(7),
                    onPressed: () {
                      final n = active.rows;
                      setState(() {
                        if (_editA) {
                          _a = MatrixData.identity(n);
                        } else {
                          _b = MatrixData.identity(n);
                        }
                        _syncControllers();
                        widget.onChanged(_a, _b);
                      });
                    },
                    child: Text(
                      'I',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    minimumSize: Size.zero,
                    color: AppColors.subtleFill,
                    borderRadius: BorderRadius.circular(7),
                    onPressed: () {
                      setState(() {
                        if (_editA) {
                          _a = MatrixData.zeros(_a.rows, _a.cols);
                        } else {
                          _b = MatrixData.zeros(_b.rows, _b.cols);
                        }
                        _syncControllers();
                        widget.onChanged(_a, _b);
                      });
                    },
                    child: Text(
                      '0',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Editable matrix grid (up to 5x5)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  children: List.generate(active.rows, (r) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: List.generate(active.cols, (c) {
                          final key = _cellKey(_editA, r, c);
                          final ctrl = _cells[key]!;
                          return Container(
                            width: active.cols >= 5 ? 64 : 72,
                            margin: const EdgeInsets.only(right: 6),
                            child: CupertinoTextField(
                              controller: ctrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                signed: true,
                                decimal: true,
                              ),
                              textAlign: TextAlign.center,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 8,
                              ),
                              prefix: CupertinoButton(
                                padding: EdgeInsets.zero,
                                minimumSize: Size.zero,
                                onPressed: () => _toggleCellSign(_editA, r, c),
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 3),
                                  child: Text(
                                    ctrl.text.trim().startsWith('-') ? '−' : '±',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: ctrl.text.trim().startsWith('-')
                                          ? AppColors.load
                                          : AppColors.accent,
                                    ),
                                  ),
                                ),
                              ),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                                fontFeatures: AppTypography.tabular,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.canvasBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.border),
                              ),
                              onChanged: (val) =>
                                  _updateCell(_editA, r, c, val),
                            ),
                          );
                        }),
                      ),
                    );
                  }),
                ),
              ),
              Text(
                'Supports up to 5×5 matrices · tap ± inside any cell for negative values',
                style: TextStyle(fontSize: 10.5, color: AppColors.inkMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Operations panel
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
              Text(
                'OPERATIONS',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _OpChip('A × B', () => _runOp('AxB'), primary: true),
                  _OpChip('A + B', () => _runOp('A+B')),
                  _OpChip('A − B', () => _runOp('A-B')),
                  _OpChip('Aᵀ', () => _runOp('AT')),
                  _OpChip('det(A)', () => _runOp('detA')),
                  _OpChip('A⁻¹', () => _runOp('invA')),
                  _OpChip('trace(A)', () => _runOp('traceA')),
                  _OpChip('rank(A)', () => _runOp('rankA')),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 82,
                    child: CupertinoTextField(
                      controller: _scalarCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                        decimal: true,
                      ),
                      placeholder: 'k',
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                        fontFeatures: AppTypography.tabular,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.canvasBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.border),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _OpChip('k · A', () => _runOp('kA')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Output card
        if (_error != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warningBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              _error!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.warningText,
              ),
            ),
          )
        else if (_resultMatrix != null || _resultScalar != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _resultLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(7),
                      onPressed: _copyResult,
                      child: Text(
                        _copied ? 'Copied ✓' : 'Copy',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _copied ? AppColors.success : AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    _resultMatrix?.formatText() ?? _resultScalar!,
                    style: AppTypography.mono.copyWith(
                      fontSize: _resultScalar != null ? 24 : 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DimStepper extends StatelessWidget {
  const _DimStepper({
    required this.label,
    required this.value,
    required this.onDec,
    required this.onInc,
  });

  final String label;
  final int value;
  final VoidCallback onDec;
  final VoidCallback onInc;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSecondary,
          ),
        ),
        const SizedBox(width: 5),
        CupertinoButton(
          padding: const EdgeInsets.all(4),
          minimumSize: Size.zero,
          color: AppColors.subtleFill,
          borderRadius: BorderRadius.circular(6),
          onPressed: value > MatrixMath.minDim ? onDec : null,
          child: const Icon(CupertinoIcons.minus, size: 12),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Text(
            '$value',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              fontFeatures: AppTypography.tabular,
            ),
          ),
        ),
        CupertinoButton(
          padding: const EdgeInsets.all(4),
          minimumSize: Size.zero,
          color: AppColors.subtleFill,
          borderRadius: BorderRadius.circular(6),
          onPressed: value < MatrixMath.maxDim ? onInc : null,
          child: const Icon(CupertinoIcons.plus, size: 12),
        ),
      ],
    );
  }
}

class _OpChip extends StatelessWidget {
  const _OpChip(this.label, this.onTap, {this.primary = false});
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      minimumSize: Size.zero,
      color: primary ? AppColors.accent : AppColors.accentSoft,
      borderRadius: BorderRadius.circular(9),
      onPressed: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: primary ? CupertinoColors.white : AppColors.accent,
        ),
      ),
    );
  }
}
