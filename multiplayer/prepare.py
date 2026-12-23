"""Build the isolated test tree from a previously installed local export."""
from pathlib import Path
import hashlib,shutil,sys
root=Path(sys.executable).parent if getattr(sys,'frozen',False) else Path(__file__).resolve().parent
exe='Hodzero-Win64-Shipping-ScarletLightgun.exe'
rel=Path('Hodzero/Binaries/Win64')
def verify(source):
    game=source.resolve()/'Game'
    build=game/rel/exe
    expected='46AE8D959FC62CD59859DB210D385847F41A19A2753078C8A748D47BF4737A2D'
    if hashlib.sha256(build.read_bytes()).hexdigest().upper()!=expected:
        raise RuntimeError('Expected the supported local ScarletLightgun export')
    if not (game/'Hodzero/Content/Paks/Hodzero-WindowsNoEditor.pak').is_file():
        raise ValueError('Missing Export game data. Select the installed ScarletDawn-PC folder.')
    return game

def prepare(source,dest):
    game=verify(source)
    build=game/rel/exe
    if dest.exists() or game in dest.resolve().parents:
        raise ValueError('Use a new empty lab location outside the game')
    dest.mkdir(parents=True)
    (dest/rel).mkdir(parents=True)
    shutil.copyfile(build,dest/rel/exe)
    for folder in ('Engine/Binaries','Hodzero/Content'):
        shutil.copytree(game/folder,dest/folder,ignore=shutil.ignore_patterns('*.previous','*.bak'))
    shutil.copyfile(root/'ScarletLightgun.dll',dest/rel/'ScarletLightgun.dll')
if __name__=='__main__':
    prepare(Path(sys.argv[1]), Path(sys.argv[2]))
