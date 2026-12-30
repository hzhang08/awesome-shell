import unittest
import contextlib
import io
from src.bridge import execute, missing


class BridgeTests(unittest.TestCase):
    def test_scopes(self):
        self.assertEqual(missing('def f(math): return math + len(os.getcwd())', {}), ['os'])
        self.assertEqual(missing('import math as m\nprint(m.pi, np, [pd for pd in []])', {'np':1}), [])
        self.assertEqual(missing('math=1\nprint(math)', {}), [])

    def test_same_namespace(self):
        ns = {'math': 3}
        with contextlib.redirect_stdout(io.StringIO()) as buf:
            execute('x=math+Counter("aaa")["a"]\nx', ns, '<a>')
        self.assertEqual(ns['x'], 6)
        self.assertEqual(buf.getvalue(), 'from collections import Counter\n>>> x=math+Counter("aaa")["a"]\n>>> x\n6\n')

    def test_unknown(self):
        with contextlib.redirect_stdout(io.StringIO()) as buf, self.assertRaises(NameError):
            execute('unknown_name()', {}, '<b>')
        self.assertIn('未自动导入', buf.getvalue())

    def test_invalid(self):
        ns = {}
        with contextlib.redirect_stdout(io.StringIO()) as buf, self.assertRaises(SyntaxError):
            execute('x=math.pi\nif :', ns, '<c>')
        self.assertFalse(ns)
        self.assertIn('... if :', buf.getvalue())
