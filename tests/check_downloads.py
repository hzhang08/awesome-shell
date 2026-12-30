"""Use a local synthetic file. No remote downloads or private history."""
import os
from pathlib import Path
import subprocess
import tempfile
import time

with tempfile.TemporaryDirectory() as folder:
    base=Path(folder)
    (base/'Scripts').mkdir()
    sample=base/'demo.mp4'
    sample.write_bytes(b'local test data'*100)
    os.utime(sample,(100,100))
    first=base/'first'
    second=base/'第二个 (demo)'
    outside=base/'other'
    env=dict(os.environ, AWESOME_SCRIPTS=str(base/'Scripts'),AWESOME_DIR=folder,
             AWESOME_BIN=str(Path('src/bin').resolve()),AWESOME_NONCE='test',
             FOLDER_HOOK=str(Path('src/zsh/folders.zsh').resolve()), ZDOTDIR=folder)
    def run(target, *extra, inside=True, source=sample):
        args=['--ignore-config','--no-update','--enable-file-urls','-P',str(target),*extra,source.as_uri()]
        command=['zsh','-fic','source "$FOLDER_HOOK"; yt-dlp "$@"','demo',*args] if inside else ['yt-dlp',*args]
        return subprocess.run(command,env=env,cwd=base,capture_output=True)
    def stored():
        return subprocess.check_output(['src/scripts/folders'],env=env,text=True).splitlines()
    assert run(outside,inside=False).returncode==0 and not stored()
    assert run(first).returncode==0 and stored()==[str(first.resolve())]
    time.sleep(.05)
    assert run(second,'-o','%(title)s 中文.%(ext)s').returncode==0
    ranking=[str(second.resolve()),str(first.resolve())]
    assert stored()==ranking
    assert run(first).returncode==0 and stored()==ranking
    assert run(base/'dry','--simulate').returncode==0 and stored()==ranking
    assert run(base/'bad',source=base/'missing.mp4').returncode!=0 and stored()==ranking
    assert not list(base.glob('download.*'))
    print('download attribution checks passed')
