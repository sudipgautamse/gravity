import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/solver/math_evaluator.dart';

void main() {
  group('MathEvaluator — Scientific Calculator', () {
    test('Basic arithmetic and operator precedence', () {
      expect(MathEvaluator.evaluate('2+3*4'), closeTo(14.0, 1e-10));
      expect(MathEvaluator.evaluate('(2+3)*4'), closeTo(20.0, 1e-10));
      expect(MathEvaluator.evaluate('10/4-0.5'), closeTo(2.0, 1e-10));
      expect(MathEvaluator.evaluate('2^3^2'), closeTo(512.0, 1e-10));
      expect(MathEvaluator.evaluate('-5+2'), closeTo(-3.0, 1e-10));
      expect(MathEvaluator.evaluate('2^-3'), closeTo(0.125, 1e-10));
      expect(MathEvaluator.evaluate('17 mod 5'), closeTo(2.0, 1e-10));
    });

    test('Trig functions in DEG and RAD modes', () {
      expect(MathEvaluator.evaluate('sin(30)', useDegrees: true), closeTo(0.5, 1e-10));
      expect(MathEvaluator.evaluate('cos(60)', useDegrees: true), closeTo(0.5, 1e-10));
      expect(MathEvaluator.evaluate('tan(45)', useDegrees: true), closeTo(1.0, 1e-10));
      expect(MathEvaluator.evaluate('asin(0.5)', useDegrees: true), closeTo(30.0, 1e-9));
      expect(MathEvaluator.evaluate('acos(0.5)', useDegrees: true), closeTo(60.0, 1e-9));
      expect(MathEvaluator.evaluate('atan(1)', useDegrees: true), closeTo(45.0, 1e-9));

      expect(
        MathEvaluator.evaluate('sin(pi/6)', useDegrees: false),
        closeTo(0.5, 1e-10),
      );
      expect(
        MathEvaluator.evaluate('cos(pi)', useDegrees: false),
        closeTo(-1.0, 1e-10),
      );
    });

    test('Logs, roots, hyperbolic, factorial, percent, implicit multiply', () {
      expect(MathEvaluator.evaluate('sqrt(144)'), closeTo(12.0, 1e-10));
      expect(MathEvaluator.evaluate('cbrt(-27)'), closeTo(-3.0, 1e-10));
      expect(MathEvaluator.evaluate('log(1000)'), closeTo(3.0, 1e-10));
      expect(MathEvaluator.evaluate('ln(e^4)'), closeTo(4.0, 1e-10));
      expect(MathEvaluator.evaluate('5!'), closeTo(120.0, 1e-10));
      expect(MathEvaluator.evaluate('50%'), closeTo(0.5, 1e-10));
      expect(MathEvaluator.evaluate('2π'), closeTo(2 * math.pi, 1e-10));
      expect(MathEvaluator.evaluate('2(3+4)'), closeTo(14.0, 1e-10));
      expect(MathEvaluator.evaluate('2sin(30)', useDegrees: true), closeTo(1.0, 1e-10));
      expect(MathEvaluator.evaluate('Ans*3', ans: 7), closeTo(21.0, 1e-10));
      expect(MathEvaluator.evaluate('sinh(0)'), closeTo(0.0, 1e-10));
      expect(MathEvaluator.evaluate('cosh(0)'), closeTo(1.0, 1e-10));
      expect(MathEvaluator.evaluate('abs(-9.5)'), closeTo(9.5, 1e-10));
    });

    test('Error handling for invalid expressions', () {
      expect(() => MathEvaluator.evaluate('5/0'), throwsA(isA<CalcException>()));
      expect(() => MathEvaluator.evaluate('sqrt(-4)'), throwsA(isA<CalcException>()));
      expect(() => MathEvaluator.evaluate('ln(0)'), throwsA(isA<CalcException>()));
      expect(() => MathEvaluator.evaluate('(2+3'), throwsA(isA<CalcException>()));
      expect(() => MathEvaluator.evaluate('asin(2)'), throwsA(isA<CalcException>()));
    });
  });
}
