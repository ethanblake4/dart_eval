import 'support/comparison.dart';

// Parse arithmetic/conditional expressions into a polymorphic AST and evaluate
// them over a batch of variable environments.
// dart compile exe benchmark/expr_eval.dart -o .dart_tool/expr_eval.exe
// .dart_tool/expr_eval.exe [rounds] [samples]
const _source = r'''
abstract class Expr {
  double eval(Map<String, double> env);
}

class NumExpr extends Expr {
  NumExpr(this.value);
  final double value;
  double eval(Map<String, double> env) => value;
}

class VarExpr extends Expr {
  VarExpr(this.name);
  final String name;
  double eval(Map<String, double> env) => env[name] ?? 0.0;
}

class NegExpr extends Expr {
  NegExpr(this.inner);
  final Expr inner;
  double eval(Map<String, double> env) => -inner.eval(env);
}

class BinExpr extends Expr {
  BinExpr(this.op, this.left, this.right);
  final int op; // 0:+ 1:- 2:* 3:/ 4:< 5:>
  final Expr left;
  final Expr right;

  double eval(Map<String, double> env) {
    final a = left.eval(env);
    final b = right.eval(env);
    if (op == 0) return a + b;
    if (op == 1) return a - b;
    if (op == 2) return a * b;
    if (op == 3) return b == 0.0 ? 0.0 : a / b;
    if (op == 4) return a < b ? 1.0 : 0.0;
    return a > b ? 1.0 : 0.0;
  }
}

class CondExpr extends Expr {
  CondExpr(this.cond, this.thenExpr, this.elseExpr);
  final Expr cond;
  final Expr thenExpr;
  final Expr elseExpr;

  double eval(Map<String, double> env) =>
      cond.eval(env) != 0.0 ? thenExpr.eval(env) : elseExpr.eval(env);
}

class Parser {
  Parser(this.src);
  final String src;
  int pos = 0;

  void skipWs() {
    while (pos < src.length && src.codeUnitAt(pos) == 32) {
      pos++;
    }
  }

  Expr parse() {
    final e = parseCond();
    return e;
  }

  Expr parseCond() {
    final c = parseCompare();
    skipWs();
    if (pos < src.length && src.codeUnitAt(pos) == 63) {
      pos++;
      final t = parseCond();
      skipWs();
      if (pos < src.length && src.codeUnitAt(pos) == 58) pos++;
      final f = parseCond();
      return CondExpr(c, t, f);
    }
    return c;
  }

  Expr parseCompare() {
    var left = parseAdd();
    while (true) {
      skipWs();
      if (pos >= src.length) break;
      final ch = src.codeUnitAt(pos);
      if (ch == 60 || ch == 62) {
        pos++;
        left = BinExpr(ch == 60 ? 4 : 5, left, parseAdd());
      } else {
        break;
      }
    }
    return left;
  }

  Expr parseAdd() {
    var left = parseMul();
    while (true) {
      skipWs();
      if (pos >= src.length) break;
      final ch = src.codeUnitAt(pos);
      if (ch == 43 || ch == 45) {
        pos++;
        left = BinExpr(ch == 43 ? 0 : 1, left, parseMul());
      } else {
        break;
      }
    }
    return left;
  }

  Expr parseMul() {
    var left = parseUnary();
    while (true) {
      skipWs();
      if (pos >= src.length) break;
      final ch = src.codeUnitAt(pos);
      if (ch == 42 || ch == 47) {
        pos++;
        left = BinExpr(ch == 42 ? 2 : 3, left, parseUnary());
      } else {
        break;
      }
    }
    return left;
  }

  Expr parseUnary() {
    skipWs();
    if (pos < src.length && src.codeUnitAt(pos) == 45) {
      pos++;
      return NegExpr(parseUnary());
    }
    return parsePrimary();
  }

  Expr parsePrimary() {
    skipWs();
    final ch = src.codeUnitAt(pos);
    if (ch == 40) {
      pos++;
      final e = parseCond();
      skipWs();
      if (pos < src.length && src.codeUnitAt(pos) == 41) pos++;
      return e;
    }
    if (ch >= 48 && ch <= 57) {
      final start = pos;
      while (pos < src.length) {
        final c = src.codeUnitAt(pos);
        if ((c >= 48 && c <= 57) || c == 46) {
          pos++;
        } else {
          break;
        }
      }
      return NumExpr(double.parse(src.substring(start, pos)));
    }
    final start = pos;
    while (pos < src.length) {
      final c = src.codeUnitAt(pos);
      if ((c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 95) {
        pos++;
      } else {
        break;
      }
    }
    return VarExpr(src.substring(start, pos));
  }
}

int main(int rounds) {
  final formulas = <String>[
    'price * qty * (1.0 - discount) + shipping',
    'score > threshold ? (score - threshold) * weight + bonus : score * 0.5',
    '(a + b) * (c - d) / (e + 1.0) + -bias',
    'temp > 30.0 ? temp * 1.8 + 32.0 : (temp < 0.0 ? -temp * 2.0 : temp + 10.0)',
    'base + rate * hours + (hours > 40.0 ? (hours - 40.0) * rate * 0.5 : 0.0)',
  ];
  final asts = <Expr>[];
  for (final f in formulas) {
    asts.add(Parser(f).parse());
  }
  final env = <String, double>{
    'price': 19.5, 'qty': 4.0, 'discount': 0.15, 'shipping': 6.0,
    'score': 82.0, 'threshold': 70.0, 'weight': 1.25, 'bonus': 5.0,
    'a': 12.0, 'b': 8.0, 'c': 15.0, 'd': 3.0, 'e': 5.0, 'bias': 2.5,
    'temp': 22.0, 'base': 100.0, 'rate': 25.0, 'hours': 45.0,
  };

  var checksum = 0;
  for (var r = 0; r < rounds; r++) {
    if ((r & 31) == 0) {
      asts[r % asts.length] = Parser(formulas[r % formulas.length]).parse();
    }
    env['qty'] = (r % 9 + 1) * 1.0;
    env['score'] = 50.0 + (r % 50);
    env['temp'] = (r % 60) - 15.0;
    env['hours'] = 30.0 + (r % 25);
    var acc = 0.0;
    for (final ast in asts) {
      acc += ast.eval(env);
    }
    checksum += (acc * 100.0).truncate();
  }
  return checksum;
}
''';

void main(List<String> args) => runComparison(
  args,
  name: 'expr_eval',
  source: _source,
  parameter: 'rounds',
  unit: 'round',
  iterations: 6000,
  warmupIterations: 100,
);
