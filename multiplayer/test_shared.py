"""Integration test. Run on a dedicated QA desktop with -nosound and an installed export."""
import sys
import time
import tkinter as tk
from pathlib import Path
import ctypes
from ctypes import wintypes
import hashlib
from unittest.mock import patch
import online
from game import Game

def check_desktop():
    user=ctypes.windll.user32
    user.GetThreadDesktop.restype=wintypes.HANDLE
    handle=user.GetThreadDesktop(ctypes.windll.kernel32.GetCurrentThreadId())
    text=ctypes.create_unicode_buffer(256)
    if not user.GetUserObjectInformationW(wintypes.HANDLE(handle),2,text,ctypes.sizeof(text),None) or not text.value.startswith('HOTDSD-QA-'):
        raise RuntimeError('Run in the dedicated test desktop only')

def exercise(source,report):
    check_desktop()
    start=time.monotonic()
    def now():return time.monotonic()-start
    ad=stage=None
    cache={}
    checked=0
    opened=[]
    issues=[]
    presses=False
    def quiet(folder,profile):
        game=Game(folder,profile,muted=True)
        opened.append(game)
        return game
    class MeasuredRoom(online.Room):
        def p1(self,game):
            if ad is None:return 0
            t=now()-ad
            buttons=1
            if 1<t<1.38:buttons|=16
            shooting=not stage or now()-stage<55
            if shooting and t>6 and t%0.47<.27:buttons|=2
            if t>7 and t%8<.19:buttons|=4
            if t>8 and t%5<.19:buttons|=8
            return buttons|((1450+int(t*750)%1000)<<5)|((1800+int(t*500)%700)<<17)
        def sent(self,n,data):
            cache[n]=hashlib.sha256(data).digest()
            super().sent(n,data)
        def display(self,n,pic,data):
            nonlocal checked
            assert hashlib.sha256(data).digest()==cache.pop(n)
            assert n==checked+1 and pic.size==(960,540)
            checked+=1
            super().display(n,pic,data)
    def failed(*args):issues.append(args[1])
    with patch.object(online,'Room',MeasuredRoom),patch.object(online,'Game',quiet):
        w=tk.Tk()
        w.report_callback_exception=failed
        p1=online.App(w)
        p2=online.App(tk.Toplevel(w))
        for app in (p1,p2):
            app.path.set(str(source))
            app.volume.set(0)
        secret=[]
        p1.win.clipboard_clear=secret.clear
        p1.win.clipboard_append=secret.append
        p2.win.clipboard_get=lambda:secret[0]
        last=next_info=0
        events=set()
        held={}
        started=False
        log=''
        try:
            p1.host.invoke()
            while now()<380:
                w.update()
                if issues:raise issues[0]
                if not p1.room:raise RuntimeError('host: '+p1.status.get())
                if not started and p1.token:
                    p1.copy.invoke()
                    p2.join.invoke()
                    started=True
                if started and not p2.room:raise RuntimeError('guest: '+p2.status.get())
                if opened:
                    game=opened[0]
                    if game.log.exists() and now()-last>.25:
                        log=game.log.read_text(errors='replace')
                        last=now()
                        if not ad and 'PL_Advertise.PL_Advertise up for play' in log:ad=now()
                        if not stage and 'PL_Stage0.PL_Stage0 up for play' in log:stage=now()
                    if p2.guest and p2.shown and ad:
                        t=now()-ad
                        canvas=p2.canvas
                        x=canvas.winfo_width()//2+int(t*140)%190-95
                        y=canvas.winfo_height()//2+int(t*45)%80-40
                        canvas.event_generate('<Motion>',x=x,y=y)
                        if t>3 and 'start' not in events:
                            canvas.focus_force()
                            canvas.event_generate('<KeyPress-Return>')
                            events.add('start')
                        if t>3.5 and 'up' not in events:
                            canvas.event_generate('<KeyRelease-Return>')
                            events.add('up')
                        for key,down in [(1,t>6 and t%0.42<.23 and (not stage or now()-stage<55)),
                                         (3,t>8 and t%9<.2),(2,t>9 and t%6<.19)]:
                            if held.get(key,False)!=down:
                                canvas.event_generate('<Button%s-%d>'%('Press' if down else 'Release',key),x=x,y=y)
                                held[key]=down
                    if stage and now()-stage>99 and 'AddDamageLogCount' in log:break
                    if stage and now()-stage>148:break
                if now()>=next_info:
                    print('elapsed',round(now()),'verified',checked,'Stage 0',bool(stage),'damage',log.count('AddDamageLogCount'),'events',
                        [opened[0].read(i) for i in range(10,16)] if opened else [],p1.status.get(),p2.room.played if p2.room else 0,p2.sound_label.get(),flush=True)
                    next_info=now()+15
                time.sleep(.007)
            assert len(opened)==1 and ad and stage and checked>550
            assert p2.photo.width()>400 and p2.shown>400
            assert p2.room.volume==0
            print('Muted audio blocks accepted by output',p2.room.played,flush=True)
            assert p2.room.played>1000, (p1.sound_label.get(),p2.sound_label.get())
            assert len(cache)<=3
            assert 'AddDamageLogCount' in log and 'P2 GameTime' in log
            assert 'SL_Stage0A_ENEMY' in log or 'SL_Stage0B_ENEMY' in log
            assert not any(t in log for t in ['Fatal error','Unhandled Exception','Critical error'])
            assert min(opened[0].read(i) for i in range(10,16))>0
            print('PASS: one game, two UIs,',checked,'verified JPEG frames, damage markers',log.count('AddDamageLogCount'))
        finally:
            report.write_text(log,encoding='utf-8')
            p2.stop()
            until=now()+45
            while now()<until and (p1.room or p2.room):
                w.update()
                time.sleep(.025)
                if now()>until-20 and p1.room:p1.stop()
            p1.stop()
            w.destroy()
        assert opened[0].proc.returncode==0
        assert p1.room is None and p2.room is None
        print('PASS: guest disconnected, game and launchers shut down.')

if __name__=='__main__':exercise(Path(sys.argv[1]),Path('host-test.log'))
