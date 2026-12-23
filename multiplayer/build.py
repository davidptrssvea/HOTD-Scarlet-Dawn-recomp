import subprocess
from pathlib import Path
import os
os.chdir(Path(__file__).parent)
opus=Path('build/opus')
commit='22244de5a79bd1d6d623c32e72bf1954b56235be'
def run(*cmd):subprocess.run(cmd,check=True)
if not opus.exists():
    run('git','clone','--quiet','--depth','1','--branch','v1.6.1','https://github.com/xiph/opus.git',opus)
if subprocess.check_output(['git','-C',opus,'rev-parse','HEAD'],text=True).strip()!=commit:
    raise RuntimeError('Expected upstream Opus v1.6.1')
run('cmake','-G','Ninja','-S',opus,'-B','build/opus-out','-DCMAKE_BUILD_TYPE=Release',
    '-DOPUS_BUILD_SHARED_LIBRARY=OFF','-DOPUS_BUILD_TESTING=OFF','-DOPUS_BUILD_PROGRAMS=OFF')
run('cmake','--build','build/opus-out','-j','4')
run('g++','-std=c++17','-O2','-Wall','-shared','-static','-Ibuild/opus/include','audio.cpp',
    'build/opus-out/libopus.a','-o','ScarletAudio.dll','-lmmdevapi','-lole32','-luuid','-lwinmm')
src=Path('../scarlet-lightgun.c').read_text()
def swap(old,new):
    global src
    if src.count(old)!=1: raise RuntimeError(old)
    src=src.replace(old,new)
swap('static void resetGun(struct Gun *gun)', '#include "pair.h"\nstatic void resetGun(struct Gun *gun)')
swap('    if (wp == VK_ESCAPE &&', '''    if (pairEnabled && (pointerMessage(msg) || msg==WM_MOUSEMOVE ||
        ((msg==WM_KEYDOWN || msg==WM_KEYUP) && (wp==VK_RETURN || wp=='1' || wp=='2' || wp==VK_ESCAPE))))
        return 0;
    if (wp == VK_ESCAPE &&''')
swap('    if (!jpacMode && (gamepadMode ?', '    if (!pairEnabled && !jpacMode && (gamepadMode ?')
swap('        readEnvironment();','''        readEnvironment();
        openPair();
        if (pairEnabled) {
            rawMode=gamepadMode=jpacMode=false;
            gunMode=reloadEnabled=true;
            switchWeaponOnReload=false;
        }''')
swap('    if (!rawMode && !gamepadMode && !jpacMode && foreground)', '    if (!pairEnabled && !rawMode && !gamepadMode && !jpacMode && foreground)')
swap('    if (gamepadMode) {\n        if (foreground) updateGamepads', '''    if (pairEnabled) pollPair();
    if (gamepadMode) {
        if (foreground) updateGamepads''')
swap('(!p || rawMode) && appData','(!p || rawMode || pairEnabled) && appData')
swap('    ((GameCall)(imageBase+methods[player][kind]))(controller);','''    ((GameCall)(imageBase+methods[player][kind]))(controller);
    if(pair && (kind==START_DOWN || kind==FIRE_DOWN || kind==SELECT_DOWN))
        InterlockedIncrement(&pair[(kind==START_DOWN?10:kind==FIRE_DOWN?12:14)+player]);''')
swap('static void updateReticles(void *controller)', '#include "video.h"\nstatic void updateReticles(void *controller)')
swap('    updateCrtLayout();\n    if (pauseWindow', '    if(pairEnabled)setupVideo();\n    updateCrtLayout();\n    if (pauseWindow')
Path('sd-online.c').write_text(src)
subprocess.run(['gcc','-std=c11','-O2','-Wall','-shared','-static-libgcc','-I..','sd-online.c','-o','ScarletLightgun.dll','-lcomctl32','-lgdi32','-luser32','-lxinput9_1_0','-ld3d11','-ldxguid'],check=True)
