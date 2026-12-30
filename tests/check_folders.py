import os
from pathlib import Path
import subprocess
import tempfile

with tempfile.TemporaryDirectory() as temp:
    base = Path(temp).resolve()
    root = base/'scope'
    folders = [root/f'目录 {i}' for i in range(7)]
    other = base/'scope-other'
    for item in folders + [other]:
        item.mkdir(parents=True)
    scripts = base/'Scripts'
    scripts.mkdir()
    env = dict(os.environ, AWESOME_SCRIPTS=str(scripts), AWESOME_BIN=str(Path('src/bin').resolve()))
    def run(*args):
        return subprocess.check_output(['src/scripts/folders',*map(str,args)],env=env,text=True).splitlines()
    def write(target):
        subprocess.run(['zsh','-fc', '''source src/zsh/folders.zsh
_aw_begin_dirs 'touch "$DEST/file"'
touch "$DEST/file"
_aw_finish_dirs'''],env=dict(env,DEST=str(target)),check=True)
    for item in folders+[other]:
        write(item)
    assert run()==list(map(str,[other]+folders[::-1][:4]))
    assert run(10,root)==list(map(str,folders[::-1]))
    (folders[0]/'external').touch()
    assert run(1,root)==[str(folders[-1])]
    write(folders[0])
    assert run(1,root)==[str(folders[0])]
    assert len(run(10,root))==7
    run('--clear')
    assert not run()
    print('folders tests passed')
