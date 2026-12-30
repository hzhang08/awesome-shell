# Keep startup dependencies out of the user's namespace.
exec(compile(open(__import__('os').path.join(__import__('os').path.dirname(
    __import__('os').environ['PYTHONSTARTUP']), 'bridge.py'), 'rb').read(),
    '<Awesome Shell>', 'exec'), {'namespace': globals()})
