"""Package the onedir build only. No user installation or game data is used."""
import hashlib
from pathlib import Path
import sys
import zipfile

src = Path(__file__).resolve().parent
app = src/'dist/Scarlet Dawn Online'
out = src.parent/'dist'
out.mkdir(exist_ok=True)
target = out/'ScarletDawn-Online-v1.0.28-beta.2.zip'
base = Path(sys.prefix)/'Lib/site-packages'
files = {
    'Scarlet Dawn Online.exe': app/'Scarlet Dawn Online.exe',
    'ScarletLightgun.dll': src/'ScarletLightgun.dll',
    'ScarletAudio.dll': src/'ScarletAudio.dll',
    'licenses/Opus.txt': src/'build/opus/COPYING',
    'README.md': src/'README.md',
    'licenses/Python.txt': Path(sys.base_prefix)/'LICENSE.txt',
    'licenses/iroh-MIT.txt': base/'iroh-2.0.0.dist-info/licenses/LICENSE-MIT',
    'licenses/iroh-Apache.txt': base/'iroh-2.0.0.dist-info/licenses/LICENSE-APACHE',
    'licenses/Pillow.txt': base/'pillow-12.3.0.dist-info/licenses/LICENSE',
    'licenses/PyInstaller.txt': base/'pyinstaller-6.22.3.dist-info/licenses/COPYING.txt',
}
for path in (app/'_internal').rglob('*'):
    if path.is_file():
        name = path.relative_to(app).as_posix()
        if path.is_symlink() or path.suffix.lower() not in {
            '', '.dll','.enc','.eps','.gif','.msg','.pyd','.tcl','.terms','.tm','.zip'
        } or 'hodzero' in name.lower():
            raise ValueError(name)
        files[name] = path

if '_internal/iroh/iroh_ffi.dll' not in files:
    raise RuntimeError('Missing Iroh runtime')
prefix = 'ScarletDawn-Online/'
with zipfile.ZipFile(target,'w',zipfile.ZIP_DEFLATED,compresslevel=7) as archive:
    for name,path in sorted(files.items()):
        entry = zipfile.ZipInfo(prefix+name, date_time=(2020,1,1,0,0,0))
        archive.writestr(entry,path.read_bytes(),compress_type=zipfile.ZIP_DEFLATED)
with zipfile.ZipFile(target) as archive:
    if archive.namelist()!=[prefix+n for n in sorted(files)]:
        raise ValueError('Unexpected archive contents')
    for name,path in files.items():
        if archive.read(prefix+name)!=path.read_bytes():
            raise ValueError(name)
digest = hashlib.sha256(target.read_bytes()).hexdigest()
(out/'ScarletDawn-Online-v1.0.28-beta.2-SHA256.txt').write_text(f'{digest}  {target.name}\n',encoding='ascii')
print(target.name,len(files),'entries',target.stat().st_size,'bytes',digest)
