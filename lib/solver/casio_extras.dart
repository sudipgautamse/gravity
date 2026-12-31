/// Additional Casio fx-991EX / engineering calculator utilities:
/// - Exact rational & mixed Fraction formatting (`S⇔D`)
/// - Engineering notation (`ENG`, exponent multiple of 3)
/// - Degrees-Minutes-Seconds (`° ' "`) conversion
/// - Prime factorization (`FACT`)
/// - Summation (`Σ`), Product (`Π`), and Numerical Root Solver (`SOLVE`)
library;

import 'dart:math' as math;

import 'math_evaluator.dart';

class FractionValue {
  const FractionValue(this.numerator, this.denominator);
  final int numerator;
  final int denominator;

  double toDecimal() => numerator / denominator;
  bool get isInteger => denominator == 1;

  String improperString() =>
      isInteger ? '$numerator' : '$numerator/$denominator';

  String mixedString() {
    if (isInteger) return '$numerator';
    final absNum = numerator.abs();
    if (absNum < denominator) return improperString();
    final whole = absNum ~/ denominator;
    final rem = absNum % denominator;
    final sign = numerator < 0 ? '-' : '';
    if (rem == 0) return '$sign$whole';
    return '$sign$whole $rem/$denominator';
  }
}

class CasioExtras {
  const CasioExtras._();

  /// Formats a number in Engineering Notation (`m × 10^(3k)`).
  static String formatEng(double value, {int decimals = 4}) {
    if (value == 0 || value.abs() < 1e-14 || !value.isFinite) return '0';
    final sign = value < 0 ? '-' : '';
    final absV = value.abs();
    final exp10 = (math.log(absV) / math.ln10).floor();
    final engExp = (exp10 / 3.0).floor() * 3;
    final mantissa = absV / math.pow(10, engExp);
    final mStr = mantissa
        .toStringAsFixed(decimals)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    if (engExp == 0) return '$sign$mStr';
    return '$sign$mStr×10^$engExp';
  }

  /// Formats decimal degrees as `DD° MM' SS.SS"`.
  static String formatDms(double degrees) {
    if (!degrees.isFinite) return '—';
    final sign = degrees < 0 ? '-' : '';
    var rem = degrees.abs();
    final d = rem.floor();
    rem = (rem - d) * 60.0;
    final m = rem.floor();
    final s = (rem - m) * 60.0;
    final sStr = s.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$sign$d° $m\' $sStr"';
  }

  /// Prime factorization (`FACT`) of a positive integer up to 10^12.
  static String primeFactorize(double value) {
    if (!value.isFinite ||
        value < 2 ||
        value > 1e12 ||
        (value - value.roundToDouble()).abs() > 1e-9) {
      throw const CalcException('FACT requires an integer ≥ 2 (up to 10¹²)');
    }
    var n = value.round();
    final factors = <int, int>{};
    while (n % 2 == 0) {
      factors[2] = (factors[2] ?? 0) + 1;
      n ~/= 2;
    }
    var d = 3;
    while (d * d <= n) {
      while (n % d == 0) {
        factors[d] = (factors[d] ?? 0) + 1;
        n ~/= d;
      }
      d += 2;
    }
    if (n > 1) {
      factors[n] = (factors[n] ?? 0) + 1;
    }
    final keys = factors.keys.toList()..sort();
    return keys
        .map((p) => factors[p]! == 1 ? '$p' : '$p^${factors[p]}')
        .join(' × ');
  }

  /// Discrete summation `Σ(k=start..end) expr` (uses variable `x`).
  static double summation(
    String expr,
    int start,
    int end, {
    required bool useDegrees,
    required UserMathEnv env,
  }) {
    if (end < start) {
      throw const CalcException('Upper limit must be ≥ lower limit');
    }
    if (end - start > 50000) {
      throw const CalcException('Summation range exceeds 50,000 steps');
    }
    var sum = 0.0;
    for (var k = start; k <= end; k++) {
      sum += MathEvaluator.evaluate(
        expr,
        useDegrees: useDegrees,
        variables: {'x': k.toDouble()},
        env: env,
      );
    }
    return sum;
  }

  /// Discrete product `Π(k=start..end) expr` (uses variable `x`).
  static double product(
    String expr,
    int start,
    int end, {
    required bool useDegrees,
    required UserMathEnv env,
  }) {
    if (end < start) {
      throw const CalcException('Upper limit must be ≥ lower limit');
    }
    if (end - start > 1000) {
      throw const CalcException('Product range exceeds 1,000 steps');
    }
    var prod = 1.0;
    for (var k = start; k <= end; k++) {
      prod *= MathEvaluator.evaluate(
        expr,
        useDegrees: useDegrees,
        variables: {'x': k.toDouble()},
        env: env,
      );
    }
    return prod;
  }

  /// Numerical equation solver `SOLVE`: finds root of `f(x) = 0` near `guess`
  /// using damped Newton-Raphson with secant fallback.
  static double solveRoot(
    String expr,
    double guess, {
    required bool useDegrees,
    required UserMathEnv env,
  }) {
    var x = guess;
    for (var i = 0; i < 80; i++) {
      final fx = MathEvaluator.evaluate(
        expr,
        useDegrees: useDegrees,
        variables: {'x': x},
        env: env,
      );
      if (fx.abs() < 1e-11) return x.abs() < 1e-12 ? 0.0 : x;

      final h = 1e-6 * (1.0 + x.abs());
      final fPlus = MathEvaluator.evaluate(
        expr,
        useDegrees: useDegrees,
        variables: {'x': x + h},
        env: env,
      );
      final fMinus = MathEvaluator.evaluate(
        expr,
        useDegrees: useDegrees,
        variables: {'x': x - h},
        env: env,
      );
      final df = (fPlus - fMinus) / (2.0 * h);
      if (df.abs() < 1e-14 || !df.isFinite) {
        x += 0.1;
        continue;
      }
      final step = (fx / df).clamp(-50.0, 50.0);
      x -= step;
      if (step.abs() < 1e-12) return x.abs() < 1e-12 ? 0.0 : x;
    }
    final check = MathEvaluator.evaluate(
      expr,
      useDegrees: useDegrees,
      variables: {'x': x},
      env: env,
    );
    if (check.abs() < 1e-5) return x.abs() < 1e-12 ? 0.0 : x;
    throw const CalcException('No root converged near initial guess');
  }
}
