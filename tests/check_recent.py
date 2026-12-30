"""Exercise the built CLI using synthetic file names. Never print scan results."""
from pathlib import Path
from tempfile import TemporaryDirectory
from datetime import datetime
import os
import plistlib
import subprocess
import time

binary = Path('build/Awesome Shell.app/Contents/Resources/recent-tool').resolve()


def run(*args, cwd=None):
    return subprocess.run([binary,*args], check=True, stdout=subprocess.PIPE, cwd=cwd).stdout


with TemporaryDirectory() as folder:
    base=Path(folder).resolve()
    sub=base/'sub'
    sub.mkdir()
    old=sub/'early'
    old.touch()
    time.sleep(.05)
    newest=sub/'测试 file'
    newest.touch()
    os.utime(newest,(100,100))
    assert run('--scan',base,'1').decode().strip()==str(newest)
    time.sleep(.05)
    old.write_text('updated')
    assert run('--scan',base,'1').decode().strip()==str(old)
    time.sleep(.05)
    subprocess.run(['/usr/bin/xattr','-wx','com.apple.metadata:kMDItemDownloadedDate',
                    plistlib.dumps([datetime.utcnow()],fmt=plistlib.FMT_BINARY).hex(),newest],check=True)
    assert '下载' in run('--scan',base,'1','--time').decode()
    (base/'alias').symlink_to(sub,target_is_directory=True)
    assert run('--scan',base,'-0').split(b'\0')==[bytes(newest),bytes(old),b'']
    # Simulate a file that is too new to have reached Spotlight yet.
    assert bytes(newest) in run('-0','100',cwd=sub).split(b'\0')
    assert subprocess.run([binary,'--scan',base/'missing'],stderr=subprocess.DEVNULL).returncode==2
print('recent fixture checks passed')

with TemporaryDirectory() as folder:
    base=Path(folder).resolve()
    nested=base/'nested'
    nested.mkdir()
    first=base/'old.PDf'
    second=nested/'new.pdf'
    sgf=base/'example.sGf'
    for item in (first,second,sgf,base/'later.pdf.bak',base/'last.txt'):
        item.touch()
        time.sleep(.05)
    assert run('pdf','--scan',base).decode().strip()==str(second)
    assert run('1','.SGF','--scan',base).decode().strip()==str(sgf)
    assert run('-n','2','.pDf','--scan',base,'-0')==bytes(second)+b'\0'+bytes(first)+b'\0'
    assert run('--scan',base,'--limit','2','pdf','--time').decode().count('  /')==2
    assert run('png','--scan',base)==b''
    from uuid import uuid4
    ext='as'+uuid4().hex
    local=base/('immediate.'+ext.upper())
    local.touch()
    assert run(ext,cwd=base).decode().strip()==str(local)
print('extension scan and direct checks passed')
