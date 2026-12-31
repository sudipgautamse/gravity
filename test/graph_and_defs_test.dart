import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/solver/casio_extras.dart';
import 'package:structlab/solver/graph_analyzer.dart';
import 'package:structlab/solver/math_evaluator.dart';

void main() {
  group('Casio fx-991EX extras, User Functions & Constants, 5th-Order Graphing', () {
    test('GRAD, RAD, DEG angle units and trig reciprocals', () {
      expect(
        MathEvaluator.evaluate('sin(100)', angleUnit: AngleUnit.grad),
        closeTo(1.0, 1e-10),
      );
      expect(
        MathEvaluator.evaluate('asin(1)', angleUnit: AngleUnit.grad),
        closeTo(100.0, 1e-9),
      );
      expect(
        MathEvaluator.evaluate('cot(45)', angleUnit: AngleUnit.deg),
        closeTo(1.0, 1e-10),
      );
      expect(
        MathEvaluator.evaluate('sec(60)', angleUnit: AngleUnit.deg),
        closeTo(2.0, 1e-10),
      );
      expect(
        MathEvaluator.evaluate('csc(30)', angleUnit: AngleUnit.deg),
        closeTo(2.0, 1e-10),
      );
    });

    test('Logarithms, roots, fractions, ENG, DMS, FACT, combinatorics, Pol/Rec', () {
      expect(MathEvaluator.evaluate('log2(1024)'), closeTo(10.0, 1e-10));
      expect(MathEvaluator.evaluate('logb(3, 81)'), closeTo(4.0, 1e-10));
      expect(MathEvaluator.evaluate('log(16, 2)'), closeTo(4.0, 1e-10));
      expect(MathEvaluator.evaluate('nroot(5, 32)'), closeTo(2.0, 1e-10));
      expect(MathEvaluator.evaluate('npr(5, 2)'), closeTo(20.0, 1e-10));
      expect(MathEvaluator.evaluate('ncr(5, 2)'), closeTo(10.0, 1e-10));
      expect(MathEvaluator.evaluate('gcd(24, 36)'), closeTo(12.0, 1e-10));
      expect(MathEvaluator.evaluate('lcm(4, 6)'), closeTo(12.0, 1e-10));
      expect(MathEvaluator.evaluate('pol(3, 4)'), closeTo(5.0, 1e-10));
      expect(MathEvaluator.evaluate('recx(10, 60)', angleUnit: AngleUnit.deg), closeTo(5.0, 1e-10));
      expect(MathEvaluator.evaluate('dms(27, 30, 0)'), closeTo(27.5, 1e-10));

      final frac = MathEvaluator.toFraction(1.75)!;
      expect(frac.improperString(), '7/4');
      expect(frac.mixedString(), '1 3/4');

      expect(CasioExtras.formatEng(25000), '25×10^3');
      expect(CasioExtras.formatDms(27.5), '27° 30\' 0"');
      expect(CasioExtras.primeFactorize(360), '2^3 × 3^2 × 5');
      expect(
        CasioExtras.summation('x^2', 1, 4, useDegrees: true, env: const UserMathEnv()),
        closeTo(30.0, 1e-10),
      );
      expect(
        CasioExtras.product('x', 1, 5, useDegrees: true, env: const UserMathEnv()),
        closeTo(120.0, 1e-10),
      );
    });

    test('Unlimited user functions & constants with nesting and cycle guard', () {
      const env = UserMathEnv(
        constants: [
          UserConstantDef(name: 'w', expression: '12'),
          UserConstantDef(name: 'L', expression: '6'),
          UserConstantDef(name: 'halfL', expression: 'L/2'),
        ],
        functions: [
          UserFunctionDef(name: 'M', params: ['x'], expression: 'w*L*x/2 - w*x^2/2'),
          UserFunctionDef(name: 'M2', params: ['x'], expression: '2*M(x)'),
          UserFunctionDef(name: 'rectI', params: ['b', 'h'], expression: 'b*h^3/12'),
        ],
      );

      expect(MathEvaluator.evaluate('M(halfL)', env: env), closeTo(54.0, 1e-10));
      expect(MathEvaluator.evaluate('M2(halfL)', env: env), closeTo(108.0, 1e-10));
      expect(MathEvaluator.evaluate('rectI(3, 4)', env: env), closeTo(16.0, 1e-10));

      const cyclic = UserMathEnv(
        constants: [
          UserConstantDef(name: 'a', expression: 'b+1'),
          UserConstantDef(name: 'b', expression: 'a+1'),
        ],
      );
      expect(() => MathEvaluator.evaluate('a', env: cyclic), throwsA(isA<CalcException>()));
    });

    test('5th-order polynomial builder, roots, derivatives, integral, SOLVE', () {
      final poly = GraphAnalyzer.buildPolynomial([0, 1, 0, -1, 0, 0]); // x - x^3
      expect(poly, '-x^3 + x');
      final summary = GraphAnalyzer.analyze(
        poly,
        xMin: -2,
        xMax: 2,
        useDegrees: true,
        env: const UserMathEnv(),
        integralA: 0,
        integralB: 1,
      );
      expect(summary.roots.length, 3); // -1, 0, 1
      expect(summary.integral!, closeTo(0.25, 1e-5));

      expect(
        GraphAnalyzer.derivative1('x^5', 2, useDegrees: true, env: const UserMathEnv())!,
        closeTo(80.0, 1e-3),
      );
      expect(
        CasioExtras.solveRoot('x^3 - 8', 1.5, useDegrees: true, env: const UserMathEnv()),
        closeTo(2.0, 1e-6),
      );
    });
  });
}
