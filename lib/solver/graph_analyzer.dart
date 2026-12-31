/// Function plotting models and numerical analysis utilities:
/// - Unlimited graph entries (arbitrary expressions including up to 5th-order polynomials)
/// - Polynomial expression builder (`a₅x⁵ + a₄x⁴ + a₃x³ + a₂x² + a₁x + a₀`)
/// - Numerical f'(x), f''(x), real root finder (bisection), local extrema,
///   and definite integral (composite Simpson's rule).
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'math_evaluator.dart';

class GraphEntry {
  const GraphEntry({
    required this.id,
    required this.expression,
    required this.colorIndex,
    this.visible = true,
    this.label,
  });

  final int id;
  final String expression;
  final int colorIndex;
  final bool visible;
  final String? label;

  String get displayLabel => label ?? 'f$id(x) = $expression';

  GraphEntry copyWith({
    int? id,
    String? expression,
    int? colorIndex,
    bool? visible,
    String? label,
  }) =>
      GraphEntry(
        id: id ?? this.id,
        expression: expression ?? this.expression,
        colorIndex: colorIndex ?? this.colorIndex,
        visible: visible ?? this.visible,
        label: label ?? this.label,
      );

  static const palette = <Color>[
    Color(0xFF007AFF), // Blue
    Color(0xFF7C3AED), // Violet
    Color(0xFFDC2626), // Crimson
    Color(0xFF059669), // Emerald
    Color(0xFFD97706), // Amber
    Color(0xFF0891B2), // Cyan
    Color(0xFFDB2777), // Pink
    Color(0xFF4F46E5), // Indigo
    Color(0xFF65A30D), // Lime
    Color(0xFFEA580C), // Orange
  ];

  Color get color => palette[colorIndex % palette.length];

  static List<GraphEntry> defaults() => const [
        GraphEntry(
          id: 1,
          expression: '0.05*x^5 - 0.5*x^3 + x',
          colorIndex: 1,
          label: '5th-order polynomial',
        ),
        GraphEntry(
          id: 2,
          expression: 'sin(x)',
          colorIndex: 0,
        ),
      ];
}

class GraphExtremum {
  const GraphExtremum({
    required this.x,
    required this.y,
    required this.isMax,
  });
  final double x;
  final double y;
  final bool isMax;
}

class GraphAnalysisSummary {
  const GraphAnalysisSummary({
    required this.yIntercept,
    required this.roots,
    required this.extrema,
    this.integral,
  });

  final double? yIntercept;
  final List<double> roots;
  final List<GraphExtremum> extrema;
  final double? integral;
}

class GraphAnalyzer {
  const GraphAnalyzer._();

  /// Formats polynomial coefficients `[a0, a1, a2, a3, a4, a5]` (up to 5th order)
  /// into a clean MathEvaluator expression string.
  static String buildPolynomial(List<double> coeffs) {
    final terms = <String>[];
    for (var p = coeffs.length - 1; p >= 0; p--) {
      final c = coeffs[p];
      if (c.abs() < 1e-12) continue;
      final absC = c.abs();
      final coeffStr = (absC - absC.round()).abs() < 1e-9
          ? '${absC.round()}'
          : absC.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
      final sign = c < 0 ? '-' : '+';

      String body;
      if (p == 0) {
        body = coeffStr;
      } else if (p == 1) {
        body = coeffStr == '1' ? 'x' : '$coeffStr*x';
      } else {
        body = coeffStr == '1' ? 'x^$p' : '$coeffStr*x^$p';
      }

      if (terms.isEmpty) {
        terms.add(c < 0 ? '-$body' : body);
      } else {
        terms.add('$sign $body');
      }
    }
    return terms.isEmpty ? '0' : terms.join(' ');
  }

  static double? evalAt(
    String expr,
    double x, {
    required bool useDegrees,
    required UserMathEnv env,
  }) {
    try {
      return MathEvaluator.evaluate(
        expr,
        useDegrees: useDegrees,
        variables: {'x': x},
        env: env,
      );
    } on CalcException {
      return null;
    }
  }

  /// First derivative via central finite difference.
  static double? derivative1(
    String expr,
    double x, {
    required bool useDegrees,
    required UserMathEnv env,
  }) {
    final h = 1e-5 * (1.0 + x.abs());
    final fPlus = evalAt(expr, x + h, useDegrees: useDegrees, env: env);
    final fMinus = evalAt(expr, x - h, useDegrees: useDegrees, env: env);
    if (fPlus == null || fMinus == null) return null;
    return (fPlus - fMinus) / (2.0 * h);
  }

  /// Second derivative via central finite difference.
  static double? derivative2(
    String expr,
    double x, {
    required bool useDegrees,
    required UserMathEnv env,
  }) {
    final h = 1e-4 * (1.0 + x.abs());
    final fPlus = evalAt(expr, x + h, useDegrees: useDegrees, env: env);
    final f0 = evalAt(expr, x, useDegrees: useDegrees, env: env);
    final fMinus = evalAt(expr, x - h, useDegrees: useDegrees, env: env);
    if (fPlus == null || f0 == null || fMinus == null) return null;
    return (fPlus - 2.0 * f0 + fMinus) / (h * h);
  }

  /// Composite Simpson's rule definite integral `∫[a, b] f(x) dx`.
  static double? integrate(
    String expr,
    double a,
    double b, {
    required bool useDegrees,
    required UserMathEnv env,
    int intervals = 200,
  }) {
    if ((b - a).abs() < 1e-12) return 0.0;
    final n = intervals.isEven ? intervals : intervals + 1;
    final h = (b - a) / n;
    final fa = evalAt(expr, a, useDegrees: useDegrees, env: env);
    final fb = evalAt(expr, b, useDegrees: useDegrees, env: env);
    if (fa == null || fb == null) return null;

    var sum = fa + fb;
    for (var i = 1; i < n; i++) {
      final x = a + i * h;
      final fx = evalAt(expr, x, useDegrees: useDegrees, env: env);
      if (fx == null) return null;
      sum += fx * (i.isOdd ? 4.0 : 2.0);
    }
    return sum * h / 3.0;
  }

  /// Finds y-intercept, real roots (bisection), local extrema, and optional
  /// definite integral on `[xMin, xMax]`.
  static GraphAnalysisSummary analyze(
    String expr, {
    required double xMin,
    required double xMax,
    required bool useDegrees,
    required UserMathEnv env,
    double? integralA,
    double? integralB,
    int samples = 360,
  }) {
    final yInt = evalAt(expr, 0.0, useDegrees: useDegrees, env: env);
    final xs = List<double>.generate(
      samples + 1,
      (i) => xMin + (xMax - xMin) * i / samples,
    );
    final ys = xs
        .map((x) => evalAt(expr, x, useDegrees: useDegrees, env: env))
        .toList();

    // Find roots via sign change + bisection.
    final roots = <double>[];
    for (var i = 0; i < samples; i++) {
      final y1 = ys[i];
      final y2 = ys[i + 1];
      if (y1 == null || y2 == null) continue;
      if (y1.abs() < 1e-9) {
        _addUniqueRoot(roots, xs[i], xMax - xMin);
        continue;
      }
      if ((y1 < 0 && y2 > 0) || (y1 > 0 && y2 < 0)) {
        // Guard against vertical asymptotes (e.g. tan(x), 1/x).
        if ((y2 - y1).abs() > 1e4) continue;
        final r = _bisect(expr, xs[i], xs[i + 1], y1, useDegrees, env);
        if (r != null) _addUniqueRoot(roots, r, xMax - xMin);
      }
    }

    // Find local extrema where slope changes sign.
    final extrema = <GraphExtremum>[];
    for (var i = 1; i < samples; i++) {
      final yPrev = ys[i - 1];
      final yCur = ys[i];
      final yNext = ys[i + 1];
      if (yPrev == null || yCur == null || yNext == null) continue;
      final isMax = yCur > yPrev && yCur > yNext;
      final isMin = yCur < yPrev && yCur < yNext;
      if (isMax || isMin) {
        // Verify not a jump discontinuity.
        if ((yCur - yPrev).abs() > 1e3 || (yNext - yCur).abs() > 1e3) continue;
        final refined = _refineExtremum(
          expr,
          xs[i - 1],
          xs[i + 1],
          isMax,
          useDegrees,
          env,
        );
        if (refined != null) extrema.add(refined);
      }
    }

    final integralVal = (integralA != null && integralB != null)
        ? integrate(expr, integralA, integralB, useDegrees: useDegrees, env: env)
        : null;

    return GraphAnalysisSummary(
      yIntercept: yInt,
      roots: roots,
      extrema: extrema,
      integral: integralVal,
    );
  }

  static void _addUniqueRoot(List<double> roots, double r, double span) {
    final tol = span * 1e-4;
    for (final existing in roots) {
      if ((existing - r).abs() < tol) return;
    }
    roots.add(r.abs() < 1e-10 ? 0.0 : r);
  }

  static double? _bisect(
    String expr,
    double a,
    double b,
    double fa,
    bool useDegrees,
    UserMathEnv env,
  ) {
    var lo = a;
    var hi = b;
    var fLo = fa;
    for (var iter = 0; iter < 40; iter++) {
      final mid = (lo + hi) * 0.5;
      final fMid = evalAt(expr, mid, useDegrees: useDegrees, env: env);
      if (fMid == null) return null;
      if (fMid.abs() < 1e-11 || (hi - lo) < 1e-11) return mid;
      if ((fLo < 0 && fMid < 0) || (fLo > 0 && fMid > 0)) {
        lo = mid;
        fLo = fMid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) * 0.5;
  }

  static GraphExtremum? _refineExtremum(
    String expr,
    double a,
    double b,
    bool isMax,
    bool useDegrees,
    UserMathEnv env,
  ) {
    // Golden-section search for crisp peak/valley location.
    const phi = 0.6180339887498949;
    var lo = a;
    var hi = b;
    var c = hi - phi * (hi - lo);
    var d = lo + phi * (hi - lo);
    for (var i = 0; i < 28; i++) {
      final fc = evalAt(expr, c, useDegrees: useDegrees, env: env);
      final fd = evalAt(expr, d, useDegrees: useDegrees, env: env);
      if (fc == null || fd == null) return null;
      final pickLeft = isMax ? fc > fd : fc < fd;
      if (pickLeft) {
        hi = d;
        d = c;
        c = hi - phi * (hi - lo);
      } else {
        lo = c;
        c = d;
        d = lo + phi * (hi - lo);
      }
    }
    final xBest = (lo + hi) * 0.5;
    final yBest = evalAt(expr, xBest, useDegrees: useDegrees, env: env);
    if (yBest == null) return null;
    return GraphExtremum(x: xBest, y: yBest, isMax: isMax);
  }
}
