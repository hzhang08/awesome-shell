"""Keep only the most recent distinct directory paths in private app storage."""
import fcntl
import json
import os
from pathlib import Path
import sys
import tempfile


def downloaded_dirs(start_ns):
    for line in sys.stdin:
        try:
            path = Path(json.loads(line))
            if path.is_file() and path.stat().st_ctime_ns >= start_ns:
                yield str(path.resolve().parent)
        except (OSError, TypeError, ValueError):
            continue


def main(args):
    root = Path(os.environ['AWESOME_SCRIPTS']).parent
    file = root / 'folders.json'
    os.umask(0o077)
    downloaded = None
    if len(args)==2 and args[0]=='--download':
        downloaded = list(downloaded_dirs(int(args[1])))
        if not downloaded:
            return
        args = ['--record']
    with (root / 'folders.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        history = json.loads(file.read_text()) if file.exists() else []
        if args in (['--record'], ['--clear']):
            if args == ['--record']:
                new = downloaded or [os.path.realpath(line.rstrip('\n')) for line in sys.stdin]
                history = list(dict.fromkeys(reversed(new))) + [x for x in history if x not in new]
            else:
                history = []
            with tempfile.NamedTemporaryFile(mode='w', dir=root, delete=False) as tmp:
                json.dump(history[:500], tmp)
            os.replace(tmp.name, file)
            return
    count = int(args.pop(0)) if args and args[0].isdigit() else 5
    if len(args)>1 or not 1<=count<=500 or (args and args[0].startswith('-')):
        sys.exit('用法：folders [数量] [上级路径] 或 folders --clear')
    parent = os.path.realpath(os.path.expanduser(args[0])) if args else '/'
    for item in history:
        if os.path.commonpath([item,parent]) != parent or not os.path.isdir(item):
            continue
        print(''.join(c if c.isprintable() else '�' for c in item))
        count -= 1
        if not count:
            break


if __name__ == '__main__':
    main(sys.argv[1:])
