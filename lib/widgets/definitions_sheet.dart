/// Unlimited User Functions & Constants definitions manager.
/// Every constant and function defined here is immediately available inside
/// both the Scientific Calculator and the Function Plotter.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../solver/math_evaluator.dart';
import '../theme/ios_theme.dart';

class DefinitionsSheet extends StatefulWidget {
  const DefinitionsSheet({
    super.key,
    required this.env,
    required this.angleUnit,
    required this.onEnvChanged,
    required this.onPlotFunction,
  });

  final UserMathEnv env;
  final AngleUnit angleUnit;
  final ValueChanged<UserMathEnv> onEnvChanged;
  final ValueChanged<String> onPlotFunction;

  @override
  State<DefinitionsSheet> createState() => _DefinitionsSheetState();
}

class _DefinitionsSheetState extends State<DefinitionsSheet> {
  final _cNameCtrl = TextEditingController();
  final _cExprCtrl = TextEditingController();
  final _cDescCtrl = TextEditingController();
  String? _cError;

  final _fNameCtrl = TextEditingController();
  final _fParamsCtrl = TextEditingController(text: 'x');
  final _fExprCtrl = TextEditingController();
  final _fDescCtrl = TextEditingController();
  String? _fError;

  @override
  void dispose() {
    _cNameCtrl.dispose();
    _cExprCtrl.dispose();
    _cDescCtrl.dispose();
    _fNameCtrl.dispose();
    _fParamsCtrl.dispose();
    _fExprCtrl.dispose();
    _fDescCtrl.dispose();
    super.dispose();
  }

  void _addConstant() {
    final name = _cNameCtrl.text.trim();
    final expr = _cExprCtrl.text.trim();
    if (!UserMathEnv.validNamePattern.hasMatch(name)) {
      setState(() => _cError = 'Name must start with a letter (letters, digits, _)');
      return;
    }
    if (UserMathEnv.reservedNames.contains(name.toLowerCase())) {
      setState(() => _cError = '"$name" is a reserved built-in name');
      return;
    }
    if (expr.isEmpty) {
      setState(() => _cError = 'Enter a value or expression');
      return;
    }

    final nextList = [
      ...widget.env.constants.where(
        (c) => c.name.toLowerCase() != name.toLowerCase(),
      ),
      UserConstantDef(
        name: name,
        expression: expr,
        description: _cDescCtrl.text.trim(),
      ),
    ];
    final testEnv = widget.env.copyWith(constants: nextList);
    try {
      MathEvaluator.evaluate(name, angleUnit: widget.angleUnit, env: testEnv);
    } on CalcException catch (e) {
      setState(() => _cError = e.message);
      return;
    }

    widget.onEnvChanged(testEnv);
    setState(() {
      _cNameCtrl.clear();
      _cExprCtrl.clear();
      _cDescCtrl.clear();
      _cError = null;
    });
  }

  void _addFunction() {
    final name = _fNameCtrl.text.trim();
    final paramsRaw = _fParamsCtrl.text
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final expr = _fExprCtrl.text.trim();

    if (!UserMathEnv.validNamePattern.hasMatch(name)) {
      setState(() => _fError = 'Name must start with a letter (letters, digits, _)');
      return;
    }
    if (UserMathEnv.reservedNames.contains(name.toLowerCase())) {
      setState(() => _fError = '"$name" is a reserved built-in name');
      return;
    }
    if (paramsRaw.isEmpty ||
        paramsRaw.any((p) => !UserMathEnv.validNamePattern.hasMatch(p))) {
      setState(() => _fError = 'Enter valid comma-separated parameter(s), e.g. x or b, h');
      return;
    }
    if (expr.isEmpty) {
      setState(() => _fError = 'Enter the function expression');
      return;
    }

    final nextList = [
      ...widget.env.functions.where(
        (f) => f.name.toLowerCase() != name.toLowerCase(),
      ),
      UserFunctionDef(
        name: name,
        params: paramsRaw,
        expression: expr,
        description: _fDescCtrl.text.trim(),
      ),
    ];
    final testEnv = widget.env.copyWith(functions: nextList);

    // Quick validation probe with parameter values = 1.0 (warn only if syntax fails)
    try {
      final args = List.filled(paramsRaw.length, '1').join(',');
      MathEvaluator.evaluate(
        '$name($args)',
        angleUnit: widget.angleUnit,
        env: testEnv,
      );
    } on CalcException catch (e) {
      if (!e.message.contains('Domain') && !e.message.contains('zero')) {
        setState(() => _fError = e.message);
        return;
      }
    }

    widget.onEnvChanged(testEnv);
    setState(() {
      _fNameCtrl.clear();
      _fExprCtrl.clear();
      _fDescCtrl.clear();
      _fError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        // User Functions section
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
              Text(
                'USER FUNCTIONS (${widget.env.functions.length} · UNLIMITED)',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: _DefInput(label: 'Name', hint: 'f', controller: _fNameCtrl),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: _DefInput(
                      label: 'Params',
                      hint: 'x or b,h',
                      controller: _fParamsCtrl,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _DefInput(
                label: 'Expression',
                hint: 'e.g. x^5 - 3*x^3 + x  or  b*h^3/12',
                controller: _fExprCtrl,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _DefInput(
                      label: 'Note (optional)',
                      hint: 'Beam moment formula',
                      controller: _fDescCtrl,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(9),
                      onPressed: _addFunction,
                      child: const Text(
                        'Save',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: CupertinoColors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_fError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _fError!,
                  style: TextStyle(fontSize: 11.5, color: AppColors.danger),
                ),
              ],
              const SizedBox(height: 10),
              ...widget.env.functions.map((fn) {
                return Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.canvasBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${fn.signature} = ${fn.expression}',
                              style: AppTypography.mono.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (fn.description.isNotEmpty)
                              Text(
                                fn.description,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.inkSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (fn.params.length == 1)
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          color: AppColors.moment.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(7),
                          onPressed: () =>
                              widget.onPlotFunction('${fn.name}(x)'),
                          child: Text(
                            'Plot',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.moment,
                            ),
                          ),
                        ),
                      const SizedBox(width: 4),
                      CupertinoButton(
                        padding: const EdgeInsets.all(4),
                        minimumSize: Size.zero,
                        onPressed: () {
                          final next = widget.env.functions
                              .where((x) => x.name != fn.name)
                              .toList();
                          widget.onEnvChanged(
                            widget.env.copyWith(functions: next),
                          );
                        },
                        child: Icon(
                          CupertinoIcons.trash,
                          size: 15,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // User Constants section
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
              Text(
                'USER CONSTANTS (${widget.env.constants.length} · UNLIMITED)',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _DefInput(label: 'Name', hint: 'Ec', controller: _cNameCtrl),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 4,
                    child: _DefInput(
                      label: 'Value / Expression',
                      hint: 'e.g. 4700*sqrt(25)',
                      controller: _cExprCtrl,
                      allowToggleSign: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _DefInput(
                      label: 'Note (optional)',
                      hint: 'Concrete modulus MPa',
                      controller: _cDescCtrl,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(9),
                      onPressed: _addConstant,
                      child: const Text(
                        'Save',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: CupertinoColors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_cError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _cError!,
                  style: TextStyle(fontSize: 11.5, color: AppColors.danger),
                ),
              ],
              const SizedBox(height: 10),
              ...widget.env.constants.map((cn) {
                String valStr;
                try {
                  final v = MathEvaluator.evaluate(
                    cn.name,
                    angleUnit: widget.angleUnit,
                    env: widget.env,
                  );
                  valStr = MathEvaluator.formatResult(v);
                } on CalcException catch (e) {
                  valStr = e.message;
                }
                return Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.canvasBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.hairline),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${cn.name} = $valStr',
                              style: AppTypography.mono.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.accent,
                              ),
                            ),
                            Text(
                              cn.description.isNotEmpty
                                  ? '${cn.expression}  ·  ${cn.description}'
                                  : cn.expression,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.all(4),
                        minimumSize: Size.zero,
                        onPressed: () {
                          final next = widget.env.constants
                              .where((x) => x.name != cn.name)
                              .toList();
                          widget.onEnvChanged(
                            widget.env.copyWith(constants: next),
                          );
                        },
                        child: Icon(
                          CupertinoIcons.trash,
                          size: 15,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}

class _DefInput extends StatelessWidget {
  const _DefInput({
    required this.label,
    required this.hint,
    required this.controller,
    this.allowToggleSign = false,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool allowToggleSign;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSecondary,
          ),
        ),
        const SizedBox(height: 3),
        CupertinoTextField(
          controller: controller,
          placeholder: hint,
          prefix: allowToggleSign
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  onPressed: () {
                    final raw = controller.text.trim();
                    final next = raw.startsWith('-') ? raw.substring(1) : '-$raw';
                    controller.value = TextEditingValue(
                      text: next,
                      selection: TextSelection.collapsed(offset: next.length),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      '±',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                )
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          style: AppTypography.mono.copyWith(fontSize: 12.5),
          decoration: BoxDecoration(
            color: AppColors.canvasBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
        ),
      ],
    );
  }
}
