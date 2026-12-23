"""Host-only controller and video mailbox. There is exactly one game per session."""
import io
import mmap
import os
import secrets
import struct
import subprocess
import time
from pathlib import Path
from PIL import Image
from prepare import exe, rel

W,H=960,540
MAX_FRAME=256*1024
WORD=struct.Struct("<I")
INPUTS=struct.Struct("<II")
VIDEO=struct.Struct("<IIIIi")
def encode(raw,w,h,rgb):
    picture=Image.frombytes("RGB",(w,h),raw,"raw","RGBX" if rgb else "BGRX")
    if picture.size!=(W,H):
        picture=picture.resize((W,H),Image.Resampling.BILINEAR)
    for quality in (73,50,32):
        buf=io.BytesIO()
        picture.save(buf,"JPEG",quality=quality,subsampling=2)
        if buf.tell()<=MAX_FRAME:
            return buf.getvalue()
    raise ValueError("Frame too large")

def decode(data):
    if not 0<len(data)<=MAX_FRAME: raise ValueError("Invalid frame size")
    with Image.open(io.BytesIO(data),formats=["JPEG"]) as pic:
        if pic.size!=(W,H) or pic.mode!="RGB":raise ValueError("Invalid game frame")
        return pic.copy()

class Game:
    def __init__(self,game,profile,muted=False):
        profile=Path(profile).resolve()
        cfg=profile/"Saved/Config/WindowsNoEditor"
        cfg.mkdir(parents=True,exist_ok=True)
        (cfg/"Game.ini").write_text("[/Script/Hodzero.AppGameInstance]\nDebugWithoutAMDaemon=true\nDebugAMCredit=true\nDebugAMCreditFreePlay=true\nDevelopSetting_PlayerGunDevice=1\n")
        (cfg/"Engine.ini").write_text("[SystemSettings]\nt.MaxFPS=60\nr.VSync=0\nr.Streaming.PoolSize=640\nr.MotionBlurQuality=0\nr.PostProcessAAQuality=2\n")
        (cfg/"GameUserSettings.ini").write_text("[/Script/Engine.GameUserSettings]\nFullscreenMode=2\nLastConfirmedFullscreenMode=2\nbUseVSync=False\nFrameRateLimit=60.000000\nversion=5\n")
        name="Local\\ScarletPair-"+secrets.token_hex(16)
        frames="Local\\ScarletView-"+secrets.token_hex(16)
        self.m=mmap.mmap(-1,64,tagname=name)
        self.video=mmap.mmap(-1,64+1920*1080*4,tagname=frames)
        self.frame=0
        self.last_frame=time.monotonic()
        self.log=profile/'game.log'
        env={k:v for k,v in os.environ.items() if not k.startswith('SCARLET_')}
        env.update(SCARLET_PAIR=name,SCARLET_VIDEO=frames,SCARLET_GUN_RELOAD='1',SCARLET_RETICLE_STYLE='RingDot',SCARLET_GUN_MODE='Sinden',SCARLET_CREDIT_MODE='FreePlay',SCARLET_SETTINGS_ROOT=str(profile))
        args=[str(game/rel/exe),'-launch=pc','-NotInstalled','-unattended','-nosplash','-windowed','-ResX=1280','-ResY=720','-NoSteam','-UserDir='+str(profile),'-abslog='+str(self.log)]
        if muted:args+=['-nosound','-NoFocusPause']
        # Do not let a frozen Python runtime change DLL lookup for the game.
        if getattr(__import__('sys'),'frozen',False):
            import ctypes
            ctypes.windll.kernel32.SetDllDirectoryW(None)
        self.proc=subprocess.Popen(args,env=env,cwd=game)
    def read(self,index):
        return WORD.unpack_from(self.m,index*4)[0]
    def publish(self,p1,p2):
        if self.read(3)!=self.frame:return False
        INPUTS.pack_into(self.m,4,p1,p2)
        self.frame=(self.frame+1)&0xffffffff
        WORD.pack_into(self.m,0,self.frame)
        return True
    def capture(self):
        ready,w,h,rgb,status=VIDEO.unpack_from(self.video)
        if status<0:raise RuntimeError(f'No supported Direct3D game image ({status}). Use the default 1280x720 window on a hardware GPU.')
        if ready!=1:return None
        if not (0<w<=1920 and 0<h<=1080):raise RuntimeError('Unsupported window size')
        data=self.video[64:64+4*w*h]
        WORD.pack_into(self.video,0,0)
        self.last_frame=time.monotonic()
        return data,w,h,rgb
    def close(self):
        WORD.pack_into(self.m,32,1)
        if self.proc.poll() is None:
            try:self.proc.wait(10)
            except subprocess.TimeoutExpired:self.proc.terminate();self.proc.wait(10)
        self.m.close()
        self.video.close()
