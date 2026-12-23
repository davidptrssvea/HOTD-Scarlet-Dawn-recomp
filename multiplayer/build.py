import subprocess
from pathlib import Path
import os
os.chdir(Path(__file__).parent)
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
