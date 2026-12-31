/// Pure-Dart recursive-descent scientific expression evaluator.
/// Supports DEG/RAD trig, inverse & hyperbolic functions, logs, roots, powers,
/// factorials, constants (π, e, Ans), percent, and implicit multiplication.
library;

import 'dart:math' as math;

class CalcException implements Exception {
  const CalcException(this.message);
  final String message;

  @override
  String toString() => message;
}

class MathEvaluator {
  const MathEvaluator._();

  static double evaluate(
    String expression, {
    bool useDegrees = true,
    double ans = 0.0,
  }) {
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

    final tokens = _tokenize(cleaned);
    final parser = _Parser(tokens, useDegrees: useDegrees, ans: ans);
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

  static List<_Token> _tokenize(String s) {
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

      // Identifier (function, constant, or mod operator)
      if (_isAlpha(ch)) {
        final start = i;
        while (i < s.length && _isAlpha(s[i])) {
          i++;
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
        default:
          throw CalcException('Invalid character "$ch"');
      }
      i++;
    }

    // Insert implicit multiplication tokens (e.g. 2pi, 2(3+4), )2, )(, 2sin(30)).
    final out = <_Token>[];
    for (var k = 0; k < raw.length; k++) {
      final cur = raw[k];
      if (out.isNotEmpty) {
        final prev = out.last;
        final prevEndsValue = prev.type == _TokenType.number ||
            prev.type == _TokenType.rparen ||
            prev.raw == '!' ||
            prev.raw == '%' ||
            (prev.type == _TokenType.ident && _isConstant(prev.raw));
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

  static bool _isConstant(String name) =>
      name == 'pi' || name == 'e' || name == 'ans';
}

enum _TokenType { number, ident, op, lparen, rparen }

class _Token {
  const _Token(this.type, this.raw, [this.numValue]);
  final _TokenType type;
  final String raw;
  final double? numValue;
}

class _Parser {
  _Parser(this.tokens, {required this.useDegrees, required this.ans});

  final List<_Token> tokens;
  final bool useDegrees;
  final double ans;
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
      if (name == 'pi') return math.pi;
      if (name == 'e') return math.e;
      if (name == 'ans') return ans;

      // Function call: allow sin(30) or sin30
      final double arg;
      if (!isAtEnd && peek().type == _TokenType.lparen) {
        advance();
        arg = parseExpression();
        if (isAtEnd || peek().type != _TokenType.rparen) {
          throw const CalcException('Missing closing parenthesis ")"');
        }
        advance();
      } else {
        arg = _parseUnary();
      }
      return _applyFunction(name, arg);
    }

    throw CalcException('Unexpected "${tok.raw}"');
  }

  double _applyFunction(String name, double x) {
    final toRad = useDegrees ? math.pi / 180.0 : 1.0;
    final fromRad = useDegrees ? 180.0 / math.pi : 1.0;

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
      case 'asin':
        if (x < -1 || x > 1) throw const CalcException('Domain error: asin');
        return math.asin(x) * fromRad;
      case 'acos':
        if (x < -1 || x > 1) throw const CalcException('Domain error: acos');
        return math.acos(x) * fromRad;
      case 'atan':
        return math.atan(x) * fromRad;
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
      case 'exp':
        return math.exp(x);
      case 'abs':
        return x.abs();
      case 'inv':
        if (x == 0) throw const CalcException('Cannot divide by zero');
        return 1.0 / x;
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
}
