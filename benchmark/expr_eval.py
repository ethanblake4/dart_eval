from support.comparison import run_comparison


class Expr:
    def eval(self, env: dict[str, float]) -> float:
        raise NotImplementedError


class NumExpr(Expr):
    def __init__(self, value: float) -> None:
        self.value = value

    def eval(self, env: dict[str, float]) -> float:
        return self.value


class VarExpr(Expr):
    def __init__(self, name: str) -> None:
        self.name = name

    def eval(self, env: dict[str, float]) -> float:
        return env.get(self.name, 0.0)


class NegExpr(Expr):
    def __init__(self, inner: Expr) -> None:
        self.inner = inner

    def eval(self, env: dict[str, float]) -> float:
        return -self.inner.eval(env)


class BinExpr(Expr):
    def __init__(self, op: int, left: Expr, right: Expr) -> None:
        self.op = op
        self.left = left
        self.right = right

    def eval(self, env: dict[str, float]) -> float:
        a = self.left.eval(env)
        b = self.right.eval(env)
        op = self.op
        if op == 0:
            return a + b
        if op == 1:
            return a - b
        if op == 2:
            return a * b
        if op == 3:
            return 0.0 if b == 0.0 else a / b
        if op == 4:
            return 1.0 if a < b else 0.0
        return 1.0 if a > b else 0.0


class CondExpr(Expr):
    def __init__(self, cond: Expr, then_expr: Expr, else_expr: Expr) -> None:
        self.cond = cond
        self.then_expr = then_expr
        self.else_expr = else_expr

    def eval(self, env: dict[str, float]) -> float:
        return (self.then_expr.eval(env)
                if self.cond.eval(env) != 0.0
                else self.else_expr.eval(env))


class Parser:
    def __init__(self, src: str) -> None:
        self.src = src
        self.pos = 0

    def skip_ws(self) -> None:
        src = self.src
        n = len(src)
        while self.pos < n and ord(src[self.pos]) == 32:
            self.pos += 1

    def parse(self) -> Expr:
        return self.parse_cond()

    def parse_cond(self) -> Expr:
        c = self.parse_compare()
        self.skip_ws()
        if self.pos < len(self.src) and ord(self.src[self.pos]) == 63:
            self.pos += 1
            t = self.parse_cond()
            self.skip_ws()
            if self.pos < len(self.src) and ord(self.src[self.pos]) == 58:
                self.pos += 1
            f = self.parse_cond()
            return CondExpr(c, t, f)
        return c

    def parse_compare(self) -> Expr:
        left = self.parse_add()
        while True:
            self.skip_ws()
            if self.pos >= len(self.src):
                break
            ch = ord(self.src[self.pos])
            if ch == 60 or ch == 62:
                self.pos += 1
                left = BinExpr(4 if ch == 60 else 5, left, self.parse_add())
            else:
                break
        return left

    def parse_add(self) -> Expr:
        left = self.parse_mul()
        while True:
            self.skip_ws()
            if self.pos >= len(self.src):
                break
            ch = ord(self.src[self.pos])
            if ch == 43 or ch == 45:
                self.pos += 1
                left = BinExpr(0 if ch == 43 else 1, left, self.parse_mul())
            else:
                break
        return left

    def parse_mul(self) -> Expr:
        left = self.parse_unary()
        while True:
            self.skip_ws()
            if self.pos >= len(self.src):
                break
            ch = ord(self.src[self.pos])
            if ch == 42 or ch == 47:
                self.pos += 1
                left = BinExpr(2 if ch == 42 else 3, left, self.parse_unary())
            else:
                break
        return left

    def parse_unary(self) -> Expr:
        self.skip_ws()
        if self.pos < len(self.src) and ord(self.src[self.pos]) == 45:
            self.pos += 1
            return NegExpr(self.parse_unary())
        return self.parse_primary()

    def parse_primary(self) -> Expr:
        self.skip_ws()
        ch = ord(self.src[self.pos])
        if ch == 40:
            self.pos += 1
            e = self.parse_cond()
            self.skip_ws()
            if self.pos < len(self.src) and ord(self.src[self.pos]) == 41:
                self.pos += 1
            return e
        if 48 <= ch <= 57:
            start = self.pos
            while self.pos < len(self.src):
                c = ord(self.src[self.pos])
                if (48 <= c <= 57) or c == 46:
                    self.pos += 1
                else:
                    break
            return NumExpr(float(self.src[start:self.pos]))
        start = self.pos
        while self.pos < len(self.src):
            c = ord(self.src[self.pos])
            if (97 <= c <= 122) or (48 <= c <= 57) or c == 95:
                self.pos += 1
            else:
                break
        return VarExpr(self.src[start:self.pos])


def main(rounds: int) -> int:
    formulas = [
        'price * qty * (1.0 - discount) + shipping',
        'score > threshold ? (score - threshold) * weight + bonus : score * 0.5',
        '(a + b) * (c - d) / (e + 1.0) + -bias',
        'temp > 30.0 ? temp * 1.8 + 32.0 : (temp < 0.0 ? -temp * 2.0 : temp + 10.0)',
        'base + rate * hours + (hours > 40.0 ? (hours - 40.0) * rate * 0.5 : 0.0)',
    ]
    asts = [Parser(f).parse() for f in formulas]
    env = {
        'price': 19.5, 'qty': 4.0, 'discount': 0.15, 'shipping': 6.0,
        'score': 82.0, 'threshold': 70.0, 'weight': 1.25, 'bonus': 5.0,
        'a': 12.0, 'b': 8.0, 'c': 15.0, 'd': 3.0, 'e': 5.0, 'bias': 2.5,
        'temp': 22.0, 'base': 100.0, 'rate': 25.0, 'hours': 45.0,
    }

    checksum = 0
    for r in range(rounds):
        if (r & 31) == 0:
            asts[r % len(asts)] = Parser(formulas[r % len(formulas)]).parse()
        env['qty'] = (r % 9 + 1) * 1.0
        env['score'] = 50.0 + (r % 50)
        env['temp'] = (r % 60) - 15.0
        env['hours'] = 30.0 + (r % 25)
        acc = 0.0
        for ast in asts:
            acc += ast.eval(env)
        checksum += int(acc * 100.0)
    return checksum


if __name__ == '__main__':
    run_comparison(
        'expr_eval', main, unit='round',
        iterations=6000, warmup_iterations=100,
    )
