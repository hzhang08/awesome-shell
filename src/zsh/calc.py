"""Isolated arithmetic for Awesome Shell. No names, calls, or eval."""
import ast
import operator
import sys

OPS = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
       ast.Div: operator.truediv, ast.FloorDiv: operator.floordiv,
       ast.Mod: operator.mod, ast.Pow: operator.pow}
LIMIT = 14000


def calculate(node):
    if isinstance(node, ast.Constant) and type(node.value) in (int, float):
        return node.value
    if isinstance(node, ast.UnaryOp) and isinstance(node.op, (ast.UAdd, ast.USub)):
        x = calculate(node.operand)
        return -x if isinstance(node.op, ast.USub) else +x
    if isinstance(node, ast.BinOp) and type(node.op) in OPS:
        a, b = calculate(node.left), calculate(node.right)
        if isinstance(node.op, ast.Pow) and type(a) is int and type(b) is int:
            if abs(a) > 1 and (abs(a).bit_length()-1)*b > LIMIT:
                raise ValueError('整数结果过大')
        result = OPS[type(node.op)](a, b)
        if type(result) is int and result.bit_length() > LIMIT:
            raise ValueError('整数结果过大')
        return result
    raise ValueError('仅支持数字算术')


def evaluate(source):
    if len(source) > 2048:
        raise ValueError('表达式过长')
    return calculate(ast.parse(source.strip(), mode='eval').body)


if __name__ == '__main__':
    try:
        print(evaluate(sys.argv[1]))
    except (ArithmeticError, SyntaxError, ValueError, RecursionError) as error:
        sys.exit(f'{type(error).__name__}: {error}')
