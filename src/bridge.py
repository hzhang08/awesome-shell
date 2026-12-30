import ast
import builtins
import linecache
import os
import sys
import symtable
import traceback

# Only infer known names. Never try importing arbitrary identifiers.
modules = set("""
abc argparse asyncio base64 bisect calendar cmath collections concurrent contextlib
copy csv dataclasses datetime decimal enum fractions functools glob gzip hashlib
heapq hmac http inspect io itertools json logging math multiprocessing operator
os pathlib pickle pprint queue random re secrets shutil socket sqlite3 statistics
string struct subprocess sys tempfile textwrap threading time timeit traceback
typing unicodedata unittest urllib uuid warnings weakref xml zipfile
""".split())
imports = {name: 'import ' + name for name in modules}
imports.update(np='import numpy as np', pd='import pandas as pd',
               plt='import matplotlib.pyplot as plt', sns='import seaborn as sns',
               requests='import requests', numpy='import numpy', pandas='import pandas')
for module, names in {
    'collections': 'Counter defaultdict deque namedtuple OrderedDict ChainMap',
    'pathlib': 'Path PurePath', 'decimal': 'Decimal', 'fractions': 'Fraction',
    'itertools': 'chain combinations permutations product islice',
    'functools': 'reduce lru_cache partial wraps cached_property',
    'dataclasses': 'dataclass field', 'typing': 'Optional List Dict Tuple Any Union',
    'datetime': 'timedelta', 'enum': 'Enum IntEnum', 'contextlib': 'contextmanager',
    'concurrent.futures': 'ThreadPoolExecutor ProcessPoolExecutor',
}.items():
    for name in names.split():
        imports[name] = f'from {module} import {name}'


def missing(source, ns):
    root = symtable.symtable(source, '<editor>', 'exec')
    bound = set(ns) | set(vars(builtins))
    refs = set()

    def visit(scope):
        for symbol in scope.get_symbols():
            name = symbol.get_name()
            if symbol.is_global() and symbol.is_referenced():
                refs.add(name)
            if (scope is root or symbol.is_global()) and (
                    symbol.is_assigned() or symbol.is_imported() or symbol.is_namespace()):
                bound.add(name)
        for child in scope.get_children():
            visit(child)

    visit(root)
    return sorted(refs - bound)


def execute(source, ns, filename):
    linecache.cache[filename] = (len(source), None, source.splitlines(True), filename)
    try:
        tree = ast.parse(source, filename)
        # Interactive mode displays expression results, including inside loops.
        code = compile(ast.Interactive(body=tree.body), filename, 'single')
        names = missing(source, ns)
    except (SyntaxError, ValueError):
        print(source.replace('\n', '\n... '))
        raise
    for name in names:
        if name in imports:
            print(imports[name] + '\n>>> ', end='')
    starts = {min([node.lineno] + [d.lineno for d in getattr(node, 'decorator_list', [])])
              for node in tree.body}
    for i, line in enumerate(source.split('\n'), 1):
        prefix = '' if i == 1 else ('>>> ' if i in starts else '... ')
        print(prefix + line)
    for name in names:
        statement = imports.get(name)
        if not statement:
            print(f'[未自动导入] {name} 来源不确定，请按需显式导入')
            continue
        try:
            exec(statement, ns)
        except ImportError as error:
            print('[导入失败]', error)
    exec(code, ns)


def install(ns):
    previous = os.environ.get('AWESOME_PREVIOUS')
    if previous:
        try:
            with open(previous, 'rb') as f:
                exec(compile(f.read(), previous, 'exec'), ns)
        except Exception:
            traceback.print_exc()
    directory = os.environ['AWESOME_DIR']
    nonce = os.environ['AWESOME_NONCE']
    original = getattr(sys, 'ps1', '>>> ')

    class Prompt:
        def __str__(self):
            os.write(2, ('\033]777;' + nonce + ':' + str(os.getpid()) + '\007').encode())
            return str(original)

        def run(self, key):
            if len(key) != 32 or not key.isalnum():
                raise ValueError('Invalid submission')
            path = os.path.join(directory, key)
            with open(path, encoding='utf8') as f:
                source = f.read()
            os.unlink(path)
            os.write(2, ('\033]778;' + nonce + '\007').encode())
            history = sys.modules.get('readline')
            if history:
                n = history.get_current_history_length()
                if n and history.get_history_item(n) == f"__import__('sys').ps1.run('{key}')":
                    history.remove_history_item(n - 1)
            filename = '<editor-' + key[:8] + '>'
            try:
                execute(source, ns, filename)
            except Exception as error:
                tb = error.__traceback__
                while tb and tb.tb_frame.f_code.co_filename == '<Awesome Shell>':
                    tb = tb.tb_next
                sys.last_type, sys.last_value, sys.last_traceback = type(error), error, tb
                sys.last_exc = error
                sys.excepthook(type(error), error, tb)

    sys.ps1 = Prompt()


if 'namespace' in globals():
    install(namespace)
