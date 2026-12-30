import unittest
from src.zsh.calc import evaluate


class CalculationTests(unittest.TestCase):
    def test_arithmetic(self):
        for source, answer in [('2**16',65536), ('  ((12 + 3) * 7 - 5) / 4  ',25.0),
                               ('2**3**2',512), ('-2**2',-4), ('-7//2',-4),
                               ('1_000 % 17',14), ('.5 * -2',-1), ('2**-3',0.125)]:
            with self.subTest(source=source):
                self.assertEqual(evaluate(source), answer)

    def test_rejects_non_arithmetic(self):
        for source in ('print(1)', 'x+1', 'True+1', '1,2', '1 < 3', '1;2',
                       '2**999999999', '1/0', '1+' * 2000):
            with self.subTest(source=source), self.assertRaises((ValueError, SyntaxError, ArithmeticError)):
                evaluate(source)
