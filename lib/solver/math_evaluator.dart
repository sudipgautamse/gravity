/// Pure-Dart recursive-descent scientific expression evaluator.
///
/// Supports:
/// - DEG/RAD trig, inverse & hyperbolic functions, logs, roots, powers,
///   factorials, percent, mod, constants (π, e, Ans)
/// - Unlimited user-defined constants (numeric or expression-based)
/// - Unlimited user-defined functions with 1 or more parameters (e.g.
///   `f(x) = x^5 - 3x^3 + 2x - 1`, `I(b, h) = b*h^3/12`), including nested
///   composition with recursion/cycle protection
/// - Implicit multiplication (`2x^5`, `2sin(30)`, `2π`, `3(4+5)`)
library;

import 'dart:math' as math;

import 'casio_extras.dart';
export 'casio_extras.dart' show FractionValue;

class CalcException implements Exception {
  const CalcException(this.message);
  final String message;

  @override
  String toString() => message;
}

class UserConstantDef {
  const UserConstantDef({
    required this.name,
    required this.expression,
    this.description = '',
  });

  final String name;
  final String expression;
  final String description;

  UserConstantDef copyWith({
    String? name,
    String? expression,
    String? description,
  }) =>
      UserConstantDef(
        name: name ?? this.name,
        expression: expression ?? this.expression,
        description: description ?? this.description,
      );
}

class UserFunctionDef {
  const UserFunctionDef({
    required this.name,
    required this.params,
    required this.expression,
    this.description = '',
  });

  final String name;
  final List<String> params;
  final String expression;
  final String description;

  String get signature => '$name(${params.join(', ')})';

  UserFunctionDef copyWith({
    String? name,
    List<String>? params,
    String? expression,
    String? description,
  }) =>
      UserFunctionDef(
        name: name ?? this.name,
        params: params ?? this.params,
        expression: expression ?? this.expression,
        description: description ?? this.description,
      );
}

class UserMathEnv {
  const UserMathEnv({
    this.constants = const [],
    this.functions = const [],
  });

  final List<UserConstantDef> constants;
  final List<UserFunctionDef> functions;

  static const reservedNames = <String>{
    'pi',
    'e',
    'ans',
    'x',
    'mod',
    'sin',
    'cos',
    'tan',
    'asin',
    'acos',
    'atan',
    'sinh',
    'cosh',
    'tanh',
    'asinh',
    'acosh',
    'atanh',
    'sqrt',
    'cbrt',
    'ln',
    'log',
    'log2',
    'logb',
    'exp',
    'abs',
    'inv',
  };

  static final validNamePattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*$');

  UserConstantDef? findConstant(String name) {
    final key = name.toLowerCase();
    for (final c in constants) {
      if (c.name.toLowerCase() == key) return c;
    }
    return null;
  }

  UserFunctionDef? findFunction(String name) {
    final key = name.toLowerCase();
    for (final f in functions) {
      if (f.name.toLowerCase() == key) return f;
    }
    return null;
  }

  static UserMathEnv defaults() => const UserMathEnv(
        constants: [
          UserConstantDef(
            name: 'g',
            expression: '9.81',
            description: 'Gravitational acceleration (m/s²)',
          ),
          UserConstantDef(
            name: 'Es',
            expression: '200',
            description: 'Steel modulus (GPa)',
          ),
          UserConstantDef(
            name: 'fy',
            expression: '500',
            description: 'Rebar yield strength (MPa)',
          ),
        ],
        functions: [
          UserFunctionDef(
            name: 'M',
            params: ['x'],
            expression: '12*x - 2*x^2',
            description: 'Simply supported beam moment (kN·m)',
          ),
          UserFunctionDef(
            name: 'Irect',
            params: ['b', 'h'],
            expression: 'b*h^3/12',
            description: 'Rectangular moment of inertia',
          ),
        ],
      );

  UserMathEnv copyWith({
    List<UserConstantDef>? constants,
    List<UserFunctionDef>? functions,
  }) =>
      UserMathEnv(
        constants: constants ?? this.constants,
        functions: functions ?? this.functions,
      );
}

enum AngleUnit {
  deg('DEG', math.pi / 180.0, 180.0 / math.pi),
  rad('RAD', 1.0, 1.0),
  grad('GRAD', math.pi / 200.0, 200.0 / math.pi);

  const AngleUnit(this.label, this.toRad, this.fromRad);
  final String label;
  final double toRad;
  final double fromRad;

  AngleUnit get next {
    switch (this) {
      case AngleUnit.deg:
        return AngleUnit.rad;
      case AngleUnit.rad:
        return AngleUnit.grad;
      case AngleUnit.grad:
        return AngleUnit.deg;
    }
  }
}

class MathEvaluator {
  const MathEvaluator._();

  static const int _maxDepth = 16;
  static final math.Random _rng = math.Random();

  static double evaluate(
    String expression, {
    bool useDegrees = true,
    AngleUnit? angleUnit,
    double ans = 0.0,
    double preAns = 0.0,
    Map<String, double> variables = const {},
    UserMathEnv env = const UserMathEnv(),
  }) {
    final unit = angleUnit ?? (useDegrees ? AngleUnit.deg : AngleUnit.rad);
    return _evalInternal(
      expression,
      angleUnit: unit,
      ans: ans,
      preAns: preAns,
      variables: variables,
      env: env,
      depth: 0,
      constStack: const {},
    );
  }

  static double _evalInternal(
    String expression, {
    required AngleUnit angleUnit,
    required double ans,
    required double preAns,
    required Map<String, double> variables,
    required UserMathEnv env,
    required int depth,
    required Set<String> constStack,
  }) {
    if (depth > _maxDepth) {
      throw const CalcException('Recursion depth exceeded');
    }

    final cleaned = expression
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('π', 'pi')
        .replaceAll('√', 'sqrt')
        .replaceAll('∛', 'cbrt')
        .replaceAll(' ', '')
        .trim();

    if (cleaned.isEmpty) {
      throw const CalcException('Enter an expression');
    }

    final lowerVars = <String, double>{
      for (final entry in variables.entries) entry.key.toLowerCase(): entry.value,
    };

    final tokens = _tokenize(cleaned, lowerVars, env);
    final parser = _Parser(
      tokens,
      angleUnit: angleUnit,
      ans: ans,
      preAns: preAns,
      variables: lowerVars,
      env: env,
      depth: depth,
      constStack: constStack,
    );
    final value = parser.parseExpression();
    if (!parser.isAtEnd) {
      throw CalcException('Unexpected token "${parser.peek().raw}"');
    }
    if (value.isNaN) {
      throw const CalcException('Undefined result');
    }
    if (!value.isFinite) {
      throw const CalcException('Division by zero or overflow');
    }
    return value.abs() < 1e-14 ? 0.0 : value;
  }

  static String formatResult(double value) {
    if (value == 0 || value.abs() < 1e-14) return '0';
    final absVal = value.abs();
    if (absVal >= 1e12 || absVal < 1e-8) {
      return value
          .toStringAsExponential(8)
          .replaceAll(RegExp(r'\.?0+e'), 'e');
    }
    final fixed = value.toStringAsFixed(10);
    final trimmed = fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return trimmed == '-0' ? '0' : trimmed;
  }

  /// Converts a floating-point number to a reduced rational fraction `num/den`
  /// (and optional mixed form like `1 3/4`) using continued fractions.
  static FractionValue? toFraction(
    double value, {
    int maxDenominator = 10000,
    double tolerance = 1e-9,
  }) {
    if (!value.isFinite) return null;
    if (value.abs() < tolerance) return const FractionValue(0, 1);

    final neg = value < 0;
    final x = value.abs();

    var h1 = 1;
    var h2 = 0;
    var k1 = 0;
    var k2 = 1;
    var b = x;

    for (var i = 0; i < 40; i++) {
      final a = b.floor();
      final h = a * h1 + h2;
      final k = a * k1 + k2;
      if (k > maxDenominator) break;
      h2 = h1;
      h1 = h;
      k2 = k1;
      k1 = k;
      if ((x - h1 / k1).abs() <= tolerance * math.max(1.0, x)) {
        return FractionValue(neg ? -h1 : h1, k1);
      }
      final frac = b - a;
      if (frac < 1e-12) break;
      b = 1.0 / frac;
    }

    if ((x - h1 / k1).abs() <= 1e-6 * math.max(1.0, x)) {
      return FractionValue(neg ? -h1 : h1, k1);
    }
    return null;
  }

  static List<_Token> _tokenize(
    String s,
    Map<String, double> lowerVars,
    UserMathEnv env,
  ) {
    final raw = <_Token>[];
    var i = 0;

    while (i < s.length) {
      final ch = s[i];

      // Number literal (including scientific notation like 1.5e-4 or 2E6)
      if (_isDigit(ch) || (ch == '.' && i + 1 < s.length && _isDigit(s[i + 1]))) {
        final start = i;
        var hasDot = false;
        while (i < s.length && (_isDigit(s[i]) || (s[i] == '.' && !hasDot))) {
          if (s[i] == '.') hasDot = true;
          i++;
        }
        // Check scientific notation E/e followed by optional +/- and digits
        if (i < s.length && (s[i] == 'E' || s[i] == 'e')) {
          var j = i + 1;
          if (j < s.length && (s[j] == '+' || s[j] == '-')) j++;
          if (j < s.length && _isDigit(s[j])) {
            i = j;
            while (i < s.length && _isDigit(s[i])) {
              i++;
            }
          }
        }
        final text = s.substring(start, i);
        final numVal = double.tryParse(text);
        if (numVal == null) {
          throw CalcException('Invalid number "$text"');
        }
        raw.add(_Token(_TokenType.number, text, numVal));
        continue;
      }

      // Identifier (function, constant, variable, or mod operator).
      // Allow underscores and trailing digits only when followed by '(' or matching
      // a defined user identifier so `17mod5`, `2x`, and `sin30` still split cleanly.
      if (_isAlpha(ch)) {
        final start = i;
        while (i < s.length && _isAlpha(s[i])) {
          i++;
        }
        // Allow underscores and digits inside user-defined names like `I_1`, `c2`
        if (i < s.length && (s[i] == '_' || _isDigit(s[i]))) {
          final alphaOnly = s.substring(start, i).toLowerCase();
          final alphaIsKnown = alphaOnly == 'mod' ||
              _isBuiltinFunc(alphaOnly) ||
              _isBuiltinConstant(alphaOnly) ||
              lowerVars.containsKey(alphaOnly) ||
              env.findConstant(alphaOnly) != null ||
              env.findFunction(alphaOnly) != null;
          if (!alphaIsKnown) {
            while (i < s.length &&
                (_isAlpha(s[i]) || _isDigit(s[i]) || s[i] == '_')) {
              i++;
            }
          } else {
            // Check if a longer user-defined name starts here (e.g. `c1` vs `c`).
            var probe = i;
            while (probe < s.length &&
                (_isAlpha(s[probe]) || _isDigit(s[probe]) || s[probe] == '_')) {
              probe++;
            }
            final candidate = s.substring(start, probe).toLowerCase();
            if (_isBuiltinFunc(candidate) ||
                _isBuiltinConstant(candidate) ||
                env.findConstant(candidate) != null ||
                env.findFunction(candidate) != null ||
                lowerVars.containsKey(candidate)) {
              i = probe;
            }
          }
        }
        final name = s.substring(start, i).toLowerCase();
        if (name == 'mod') {
          raw.add(const _Token(_TokenType.op, 'mod'));
        } else {
          raw.add(_Token(_TokenType.ident, name));
        }
        continue;
      }

      // Operators & punctuation
      switch (ch) {
        case '+':
        case '-':
        case '*':
        case '/':
        case '^':
        case '%':
        case '!':
          raw.add(_Token(_TokenType.op, ch));
        case '(':
          raw.add(const _Token(_TokenType.lparen, '('));
        case ')':
          raw.add(const _Token(_TokenType.rparen, ')'));
        case ',':
          raw.add(const _Token(_TokenType.comma, ','));
        default:
          throw CalcException('Invalid character "$ch"');
      }
      i++;
    }

    // Insert implicit multiplication tokens (e.g. 2pi, 2x, 2(3+4), )2, )(, 2sin(30)).
    final out = <_Token>[];
    for (var k = 0; k < raw.length; k++) {
      final cur = raw[k];
      if (out.isNotEmpty) {
        final prev = out.last;
        final prevEndsValue = prev.type == _TokenType.number ||
            prev.type == _TokenType.rparen ||
            prev.raw == '!' ||
            prev.raw == '%' ||
            (prev.type == _TokenType.ident &&
                _isValueIdent(prev.raw, lowerVars, env));
        final curStartsValue = cur.type == _TokenType.number ||
            cur.type == _TokenType.lparen ||
            cur.type == _TokenType.ident;
        if (prevEndsValue && curStartsValue) {
          out.add(const _Token(_TokenType.op, '*'));
        }
      }
      out.add(cur);
    }

    return out;
  }

  static bool _isDigit(String ch) {
    final c = ch.codeUnitAt(0);
    return c >= 48 && c <= 57;
  }

  static bool _isAlpha(String ch) {
    final c = ch.codeUnitAt(0);
    return (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
  }

  static bool _isBuiltinConstant(String name) =>
      name == 'pi' || name == 'e' || name == 'ans' || name == 'preans';

  static bool _isBuiltinFunc(String name) {
    switch (name) {
      case 'sin':
      case 'cos':
      case 'tan':
      case 'cot':
      case 'sec':
      case 'csc':
      case 'asin':
      case 'acos':
      case 'atan':
      case 'acot':
      case 'sinh':
      case 'cosh':
      case 'tanh':
      case 'asinh':
      case 'acosh':
      case 'atanh':
      case 'sqrt':
      case 'cbrt':
      case 'nroot':
      case 'ln':
      case 'log':
      case 'log2':
      case 'logb':
      case 'exp':
      case 'abs':
      case 'inv':
      case 'ceil':
      case 'floor':
      case 'round':
      case 'npr':
      case 'ncr':
      case 'gcd':
      case 'lcm':
      case 'pol':
      case 'polang':
      case 'recx':
      case 'recy':
      case 'dms':
      case 'ran':
      case 'ranint':
        return true;
      default:
        return false;
    }
  }

  static bool _isValueIdent(
    String name,
    Map<String, double> lowerVars,
    UserMathEnv env,
  ) {
    if (_isBuiltinConstant(name)) return true;
    if (lowerVars.containsKey(name)) return true;
    if (env.findConstant(name) != null) return true;
    return false;
  }
}

enum _TokenType { number, ident, op, lparen, rparen, comma }

class _Token {
  const _Token(this.type, this.raw, [this.numValue]);
  final _TokenType type;
  final String raw;
  final double? numValue;
}

class _Parser {
  _Parser(
    this.tokens, {
    required this.angleUnit,
    required this.ans,
    required this.preAns,
    required this.variables,
    required this.env,
    required this.depth,
    required this.constStack,
  });

  final List<_Token> tokens;
  final AngleUnit angleUnit;
  final double ans;
  final double preAns;
  final Map<String, double> variables;
  final UserMathEnv env;
  final int depth;
  final Set<String> constStack;
  int _pos = 0;

  bool get isAtEnd => _pos >= tokens.length;
  _Token peek() => tokens[_pos];
  _Token advance() => tokens[_pos++];

  double parseExpression() => _parseAddSub();

  double _parseAddSub() {
    var left = _parseMulDiv();
    while (!isAtEnd && (peek().raw == '+' || peek().raw == '-')) {
      final op = advance().raw;
      final right = _parseMulDiv();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double _parseMulDiv() {
    var left = _parseUnary();
    while (!isAtEnd &&
        (peek().raw == '*' || peek().raw == '/' || peek().raw == 'mod')) {
      final op = advance().raw;
      final right = _parseUnary();
      if (op == '*') {
        left *= right;
      } else if (op == '/') {
        if (right == 0) throw const CalcException('Cannot divide by zero');
        left /= right;
      } else {
        if (right == 0) throw const CalcException('Cannot modulo by zero');
        left %= right;
      }
    }
    return left;
  }

  double _parseUnary() {
    if (!isAtEnd && peek().raw == '-') {
      advance();
      return -_parseUnary();
    }
    if (!isAtEnd && peek().raw == '+') {
      advance();
      return _parseUnary();
    }
    return _parsePower();
  }

  double _parsePower() {
    final base = _parsePostfix();
    if (!isAtEnd && peek().raw == '^') {
      advance();
      final exp = _parseUnary(); // right-associative, supports 2^-3
      return math.pow(base, exp).toDouble();
    }
    return base;
  }

  double _parsePostfix() {
    var value = _parsePrimary();
    while (!isAtEnd && (peek().raw == '!' || peek().raw == '%')) {
      final op = advance().raw;
      if (op == '!') {
        value = _factorial(value);
      } else {
        value = value / 100.0;
      }
    }
    return value;
  }

  double _parsePrimary() {
    if (isAtEnd) {
      throw const CalcException('Incomplete expression');
    }
    final tok = advance();

    if (tok.type == _TokenType.number) {
      return tok.numValue!;
    }

    if (tok.type == _TokenType.lparen) {
      final val = parseExpression();
      if (isAtEnd || peek().type != _TokenType.rparen) {
        throw const CalcException('Missing closing parenthesis ")"');
      }
      advance();
      return val;
    }

    if (tok.type == _TokenType.ident) {
      final name = tok.raw;

      // 1. Local variable / function parameter takes highest precedence
      if (variables.containsKey(name)) {
        return variables[name]!;
      }

      // 2. Built-in constants
      if (name == 'pi') return math.pi;
      if (name == 'e') return math.e;
      if (name == 'ans') return ans;
      if (name == 'preans') return preAns;

      // 3. User-defined function call (checked before constant if followed by '(')
      final userFn = env.findFunction(name);
      if (userFn != null && !isAtEnd && peek().type == _TokenType.lparen) {
        final args = _parseArgList();
        if (args.length != userFn.params.length) {
          throw CalcException(
            '${userFn.name} expects ${userFn.params.length} arg(s), got ${args.length}',
          );
        }
        final bound = <String, double>{
          for (var k = 0; k < userFn.params.length; k++)
            userFn.params[k]: args[k],
        };
        return MathEvaluator._evalInternal(
          userFn.expression,
          angleUnit: angleUnit,
          ans: ans,
          preAns: preAns,
          variables: bound,
          env: env,
          depth: depth + 1,
          constStack: constStack,
        );
      }

      // 4. User-defined constant
      final userConst = env.findConstant(name);
      if (userConst != null) {
        final key = userConst.name.toLowerCase();
        if (constStack.contains(key)) {
          throw CalcException('Circular constant "${userConst.name}"');
        }
        return MathEvaluator._evalInternal(
          userConst.expression,
          angleUnit: angleUnit,
          ans: ans,
          preAns: preAns,
          variables: const {},
          env: env,
          depth: depth + 1,
          constStack: {...constStack, key},
        );
      }

      // 5. Built-in function (1-arg, 0-arg, or multi-arg)
      if (MathEvaluator._isBuiltinFunc(name)) {
        if (!isAtEnd && peek().type == _TokenType.lparen) {
          final args = _parseArgList();
          return _applyFunctionArgs(name, args);
        }
        if (name == 'ran') return MathEvaluator._rng.nextDouble();
        final arg = _parseUnary();
        return _applyFunction(name, arg);
      }

      if (userFn != null) {
        throw CalcException('Missing "(" for function ${userFn.signature}');
      }

      throw CalcException('Unknown symbol "$name"');
    }

    throw CalcException('Unexpected "${tok.raw}"');
  }

  List<double> _parseArgList() {
    advance(); // consume '('
    final args = <double>[];
    if (!isAtEnd && peek().type == _TokenType.rparen) {
      advance();
      return args;
    }
    args.add(parseExpression());
    while (!isAtEnd && peek().type == _TokenType.comma) {
      advance();
      args.add(parseExpression());
    }
    if (isAtEnd || peek().type != _TokenType.rparen) {
      throw const CalcException('Missing closing parenthesis ")"');
    }
    advance();
    return args;
  }

  double _applyFunctionArgs(String name, List<double> args) {
    switch (name) {
      case 'ran':
        return MathEvaluator._rng.nextDouble();
      case 'ranint':
        if (args.length != 2) throw const CalcException('ranint(a, b) needs 2 args');
        final lo = args[0].round();
        final hi = args[1].round();
        if (hi < lo) throw const CalcException('ranint: b must be ≥ a');
        return (lo + MathEvaluator._rng.nextInt(hi - lo + 1)).toDouble();
      case 'log':
        if (args.length == 1) return _applyFunction('log', args[0]);
        if (args.length == 2) {
          final x = args[0];
          final b = args[1];
          if (x <= 0 || b <= 0 || b == 1) {
            throw const CalcException('Domain error: log(x, base)');
          }
          return math.log(x) / math.log(b);
        }
        throw const CalcException('log expects 1 or 2 arguments');
      case 'logb':
        if (args.length != 2) throw const CalcException('logb(base, x) needs 2 args');
        final b = args[0];
        final x = args[1];
        if (x <= 0 || b <= 0 || b == 1) {
          throw const CalcException('Domain error: logb(base, x)');
        }
        return math.log(x) / math.log(b);
      case 'nroot':
        if (args.length != 2) throw const CalcException('nroot(n, x) needs 2 args');
        final n = args[0];
        final x = args[1];
        if (n == 0) throw const CalcException('Root order cannot be 0');
        if (x < 0) {
          if ((n - n.roundToDouble()).abs() < 1e-9 && n.round().isOdd) {
            return -math.pow(-x, 1.0 / n).toDouble();
          }
          throw const CalcException('Even root of negative number');
        }
        return math.pow(x, 1.0 / n).toDouble();
      case 'npr':
        if (args.length != 2) throw const CalcException('npr(n, r) needs 2 args');
        return _nPr(args[0], args[1]);
      case 'ncr':
        if (args.length != 2) throw const CalcException('ncr(n, r) needs 2 args');
        return _nCr(args[0], args[1]);
      case 'gcd':
        if (args.length != 2) throw const CalcException('gcd(a, b) needs 2 args');
        return _gcd(args[0].round().abs(), args[1].round().abs()).toDouble();
      case 'lcm':
        if (args.length != 2) throw const CalcException('lcm(a, b) needs 2 args');
        final a = args[0].round().abs();
        final b = args[1].round().abs();
        if (a == 0 || b == 0) return 0.0;
        return (a ~/ _gcd(a, b) * b).toDouble();
      case 'pol':
        if (args.length != 2) throw const CalcException('pol(x, y) needs 2 args');
        return math.sqrt(args[0] * args[0] + args[1] * args[1]);
      case 'polang':
        if (args.length != 2) throw const CalcException('polang(x, y) needs 2 args');
        return math.atan2(args[1], args[0]) * angleUnit.fromRad;
      case 'recx':
        if (args.length != 2) throw const CalcException('recx(r, θ) needs 2 args');
        return args[0] * math.cos(args[1] * angleUnit.toRad);
      case 'recy':
        if (args.length != 2) throw const CalcException('recy(r, θ) needs 2 args');
        return args[0] * math.sin(args[1] * angleUnit.toRad);
      case 'dms':
        if (args.length == 2) return args[0] + args[1] / 60.0;
        if (args.length == 3) {
          final sign = args[0] < 0 ? -1.0 : 1.0;
          return sign * (args[0].abs() + args[1].abs() / 60.0 + args[2].abs() / 3600.0);
        }
        throw const CalcException('dms(d, m, s) needs 2 or 3 args');
      default:
        if (args.length != 1) {
          throw CalcException('$name expects 1 argument');
        }
        return _applyFunction(name, args.first);
    }
  }

  double _applyFunction(String name, double x) {
    final toRad = angleUnit.toRad;
    final fromRad = angleUnit.fromRad;

    switch (name) {
      case 'sin':
        return math.sin(x * toRad);
      case 'cos':
        return math.cos(x * toRad);
      case 'tan':
        final r = x * toRad;
        if (math.cos(r).abs() < 1e-12) {
          throw const CalcException('Tangent undefined');
        }
        return math.tan(r);
      case 'cot':
        final r = x * toRad;
        if (math.sin(r).abs() < 1e-12) {
          throw const CalcException('Cotangent undefined');
        }
        return math.cos(r) / math.sin(r);
      case 'sec':
        final r = x * toRad;
        if (math.cos(r).abs() < 1e-12) {
          throw const CalcException('Secant undefined');
        }
        return 1.0 / math.cos(r);
      case 'csc':
        final r = x * toRad;
        if (math.sin(r).abs() < 1e-12) {
          throw const CalcException('Cosecant undefined');
        }
        return 1.0 / math.sin(r);
      case 'asin':
        if (x < -1 || x > 1) throw const CalcException('Domain error: asin');
        return math.asin(x) * fromRad;
      case 'acos':
        if (x < -1 || x > 1) throw const CalcException('Domain error: acos');
        return math.acos(x) * fromRad;
      case 'atan':
        return math.atan(x) * fromRad;
      case 'acot':
        return (math.pi * 0.5 - math.atan(x)) * fromRad;
      case 'sinh':
        return (math.exp(x) - math.exp(-x)) * 0.5;
      case 'cosh':
        return (math.exp(x) + math.exp(-x)) * 0.5;
      case 'tanh':
        final ep = math.exp(x);
        final em = math.exp(-x);
        return (ep - em) / (ep + em);
      case 'asinh':
        return math.log(x + math.sqrt(x * x + 1));
      case 'acosh':
        if (x < 1) throw const CalcException('Domain error: acosh');
        return math.log(x + math.sqrt(x * x - 1));
      case 'atanh':
        if (x <= -1 || x >= 1) throw const CalcException('Domain error: atanh');
        return 0.5 * math.log((1 + x) / (1 - x));
      case 'sqrt':
        if (x < 0) throw const CalcException('Negative square root');
        return math.sqrt(x);
      case 'cbrt':
        return x < 0
            ? -math.pow(-x, 1.0 / 3.0).toDouble()
            : math.pow(x, 1.0 / 3.0).toDouble();
      case 'ln':
        if (x <= 0) throw const CalcException('Domain error: ln');
        return math.log(x);
      case 'log':
        if (x <= 0) throw const CalcException('Domain error: log');
        return math.log(x) / math.ln10;
      case 'log2':
        if (x <= 0) throw const CalcException('Domain error: log2');
        return math.log(x) / math.ln2;
      case 'exp':
        return math.exp(x);
      case 'abs':
        return x.abs();
      case 'inv':
        if (x == 0) throw const CalcException('Cannot divide by zero');
        return 1.0 / x;
      case 'ceil':
        return x.ceilToDouble();
      case 'floor':
        return x.floorToDouble();
      case 'round':
        return x.roundToDouble();
      default:
        throw CalcException('Unknown function "$name"');
    }
  }

  double _factorial(double x) {
    if (x < 0 || x > 170 || (x - x.roundToDouble()).abs() > 1e-10) {
      throw const CalcException('Factorial requires integer 0–170');
    }
    final n = x.round();
    var res = 1.0;
    for (var i = 2; i <= n; i++) {
      res *= i;
    }
    return res;
  }

  double _nPr(double nVal, double rVal) {
    if (nVal < 0 ||
        rVal < 0 ||
        (nVal - nVal.roundToDouble()).abs() > 1e-9 ||
        (rVal - rVal.roundToDouble()).abs() > 1e-9) {
      throw const CalcException('nPr requires non-negative integers');
    }
    final n = nVal.round();
    final r = rVal.round();
    if (r > n) throw const CalcException('nPr requires n ≥ r');
    var res = 1.0;
    for (var i = n - r + 1; i <= n; i++) {
      res *= i;
    }
    return res;
  }

  double _nCr(double nVal, double rVal) {
    if (nVal < 0 ||
        rVal < 0 ||
        (nVal - nVal.roundToDouble()).abs() > 1e-9 ||
        (rVal - rVal.roundToDouble()).abs() > 1e-9) {
      throw const CalcException('nCr requires non-negative integers');
    }
    final n = nVal.round();
    var r = rVal.round();
    if (r > n) throw const CalcException('nCr requires n ≥ r');
    if (r > n - r) r = n - r;
    var res = 1.0;
    for (var i = 1; i <= r; i++) {
      res = res * (n - r + i) / i;
    }
    return res;
  }

  int _gcd(int a, int b) {
    while (b != 0) {
      final t = a % b;
      a = b;
      b = t;
    }
    return a;
  }
}
