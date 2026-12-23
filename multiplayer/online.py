"""Scarlet Dawn Online - Windows shared game preview."""
import asyncio as a
import sys
from pathlib import Path
import queue
import shutil
import tempfile
import threading
import tkinter as tk
from tkinter import filedialog
from PIL import ImageTk
from prepare import prepare,root,verify
from game import Game,W,H
from link import session,End
from transport import parse,LobbyError,iroh

BG='#10141d'
PANEL='#1f2938'
INK='#edf2fb'
MUTED='#b4c3db'
RED='#d53349'

class Room:
    def __init__(self):
        self.events=queue.SimpleQueue()
        self.frame=None
        self.word=0
        self.stop=threading.Event()
        self.game=None
        self.sent_count=0
        self.volume=70
        self.played=0
        self.share_audio=True
        self.received=0
    def sound(self,value):self.events.put(("audio",value))
    def p1(self,g):return g.read(4)
    def p2(self):return self.word
    def sent(self,n,data):self.sent_count=n
    def display(self,n,pic,data):
        self.frame=pic
        self.received=n
    def invitation(self,token):self.events.put(('invite',token))
    def connected(self):self.events.put(('connected','Starting the shared game…'))
    def stats(self,route,rtt):self.events.put(('stats',f'{route}    {rtt} ms'))
    async def connect(self,game,code):
        task=a.create_task(session(self,game,code))
        try:
            while not task.done():
                if self.stop.is_set():return
                await a.sleep(.08)
            task.result()
        finally:
            task.cancel()
            await a.gather(task,return_exceptions=True)
    def start_game(self,folder,profile):
        self.game=Game(folder,profile)
        return self.game
    def run(self,source,code):
        message='Session ended.'
        try:
            verify(source)
            if self.stop.is_set():return
            if code:
                parse(code)
                a.run(self.connect(None,code))
            else:
                if shutil.disk_usage(tempfile.gettempdir()).free<16*1024**3:
                    raise ValueError('The host needs at least 16 GiB free on the Windows temporary drive.')
                with tempfile.TemporaryDirectory(prefix='Scarlet-Coop-') as tmp:
                    folder=Path(tmp)/'Game'
                    self.events.put(('status','Preparing temporary game files. This can take a few minutes…'))
                    prepare(source,folder)
                    if self.stop.is_set():return
                    self.events.put(('status','Opening a private room…'))
                    try:
                        a.run(self.connect(lambda:self.start_game(folder,Path(tmp)/'Profile'),''))
                    finally:
                        if self.game:
                            self.game.close()
                            self.game=None
        except End:
            message='Game closed.'
        except FileNotFoundError:
            message='Missing files. Select the installed ScarletDawn-PC folder and check your extracted preview.'
        except TimeoutError:
            message='Connection timed out. Restore the game window or create a fresh invite.'
        except (LobbyError,ValueError,RuntimeError) as e:
            message=str(e)[:165]
        except OSError as e:
            message=f'Local file or network error. {e.strerror or "Check available space and folder access."}'
        except iroh.IrohError:
            message='Connection ended. Check your network and create a fresh invite.'
        except Exception as e:
            message=f'Session ended ({type(e).__name__}). Check both versions and try a fresh invite.'
        finally:
            self.frame=None
            self.events.put(('done',message))

class App:
    def __init__(self,window):
        self.win=window
        window.title('Scarlet Dawn   /   Online Co-op    •    Preview 02')
        window.configure(bg=BG)
        window.resizable(False,False)
        self.room=None
        self.token=''
        self.closing=False
        self.guest=None
        self.status=tk.StringVar(value='Choose the folder containing Play Scarlet Dawn.exe on each PC.')
        self.route=tk.StringVar()
        self.path=tk.StringVar()
        for d in [root,root.parent,root.parent/'ScarletDawn-PC',root.parent/'HOTDSD-PC']:
            if (d/'Game/Hodzero/Binaries/Win64/Hodzero-Win64-Shipping-ScarletLightgun.exe').is_file():
                self.path.set(str(d));break
        box=tk.Frame(window,bg=BG,padx=28,pady=22);box.pack()
        def label(text='',size=10,color=MUTED,**kwargs):
            item=tk.Label(box,text=text,fg=color,bg=BG,font=('Segoe UI',size),anchor='w',justify='left',**kwargs)
            item.pack(fill='x',pady=3)
            return item
        label('HOUSE OF THE DEAD     /     ONLINE CO-OP     •     PREVIEW 02',10,'#ff7384')
        label('Scarlet Dawn',23,INK)
        label('One shared game   •   Two players   •   Windows x64')
        row=tk.Frame(box,bg=BG);row.pack(fill='x',pady=(15,10))
        self.entry=tk.Entry(row,width=47,textvariable=self.path,bg=PANEL,fg=INK,insertbackground=INK,relief='flat',font=('Segoe UI',10))
        self.entry.pack(side='left',fill='both',expand=True,padx=(0,8))
        def button(parent,title,func,color=PANEL):
            x=tk.Button(parent,text=title,command=func,fg=INK,bg=color,activebackground='#40516c',activeforeground='white',relief='flat',font=('Segoe UI',10,'bold'),padx=16,pady=8,cursor='hand2')
            x.pack(side='left',fill='x',expand=True,padx=3)
            return x
        self.browse=button(row,'Browse',self.choose)
        label('P1 shares the game image and optional game audio. P2 sends gun controls.\nShare invitations privately. A direct connection can reveal your IP address to your friend.')
        self.share=tk.BooleanVar(value=True)
        self.volume=tk.IntVar(value=70)
        audio=tk.Frame(box,bg=BG)
        audio.pack(fill='x',pady=6)
        self.sound_label=tk.StringVar()
        self.toggle=tk.Checkbutton(audio,text='Host shares game audio',variable=self.share,
            bg=BG,fg=INK,activebackground=BG,activeforeground=INK,selectcolor=PANEL,font=('Segoe UI',10))
        self.toggle.pack(side='left')
        tk.Label(audio,text='P2 volume',bg=BG,fg=MUTED,font=('Segoe UI',10)).pack(side='left',padx=(20,6))
        tk.Scale(audio,orient='horizontal',from_=0,to=100,variable=self.volume,command=self.change_volume,
            bg=BG,fg=INK,troughcolor=PANEL,highlightthickness=0,length=165).pack(side='right')
        label(textvariable=self.sound_label,color='#77deb9')
        bar=tk.Frame(box,bg=BG);bar.pack(fill='x',pady=(12,7))
        self.host=button(bar,'Host & share game',lambda:self.start(False),RED)
        self.copy=button(bar,'Copy invite',self.copy_code)
        self.join=button(bar,'Paste & join',lambda:self.start(True))
        self.end=button(bar,'End session',self.stop)
        label(textvariable=self.status,wraplength=552,height=2,color=INK)
        label(textvariable=self.route,color='#77deb9')
        label('Enter   Start      •      Left   Fire      •      Right   Weapon      •      Middle   Reload',9)
        self.buttons(False)
        window.protocol('WM_DELETE_WINDOW',self.close)
        window.after(12,self.poll)
    def change_volume(self,value):
        if self.room:self.room.volume=int(float(value))
    def buttons(self,running):
        for item in (self.host,self.join,self.browse,self.entry,self.toggle):
            item.configure(state='disabled' if running else 'normal')
        self.end.configure(state='normal' if running else 'disabled')
        self.copy.configure(state='normal' if self.token else 'disabled')
    def choose(self):
        path=filedialog.askdirectory(parent=self.win,title='Select the installed Scarlet Dawn folder')
        if path:self.path.set(path)
    def copy_code(self):
        if self.token:
            self.win.clipboard_clear()
            self.win.clipboard_append(self.token)
            self.status.set('Invite copied. Send it privately. It can remain in your clipboard history.')
    def start(self,join):
        if self.room:return
        code=''
        try:
            if not self.path.get().strip():raise ValueError('Choose an installed Scarlet Dawn folder first.')
            source=Path(self.path.get().strip().strip('"')).resolve()
            if join:
                code=self.win.clipboard_get().strip()
                parse(code)
        except (tk.TclError,LobbyError,OSError,ValueError):
            self.status.set('Select the game folder and copy the full SDH-1- invitation before joining.')
            return
        self.status.set('Checking the local Export installation…')
        self.room=Room()
        self.room.volume=self.volume.get()
        self.room.share_audio=self.share.get()
        self.sound_label.set('')
        self.joining=join
        self.buttons(True)
        threading.Thread(target=self.room.run,args=(source,code),daemon=False).start()
    def show_guest(self):
        top=tk.Toplevel(self.win)
        self.guest=top
        top.title('P2    /    Scarlet Dawn    •    Enter to start    •    F11 fullscreen')
        top.configure(bg='black')
        scale=min(1,(top.winfo_screenwidth()-40)/W,(top.winfo_screenheight()-100)/H)
        top.geometry(f'{int(W*scale)}x{int(H*scale)}')
        top.protocol('WM_DELETE_WINDOW',self.stop)
        self.canvas=tk.Canvas(top,bg='black',bd=0,highlightthickness=0,cursor='crosshair')
        self.canvas.pack(fill='both',expand=True)
        self.item=self.canvas.create_image(0,0,anchor='nw')
        self.bounds=(0,0,1,1)
        self.held=0
        self.pos=0
        self.shown=0
        def pointer(e,down=None):
            if not self.room:return
            x,y,w,h=self.bounds
            inside=x<=e.x<x+w and y<=e.y<y+h
            self.pos=(1|((e.x-x)*4096//w)<<5|((e.y-y)*4096//h)<<17) if inside else 0
            if not inside:self.held&=16
            elif down is not None:
                bit={1:2,2:8,3:4}.get(e.num,0)
                if down:self.held|=bit
                else:self.held&=~bit
            self.room.word=self.pos|self.held
        def clear(e):
            self.pos=self.held=0
            if self.room:self.room.word=0
        def enter(down):
            if down:self.held|=16
            else:self.held&=~16
            if self.room:self.room.word=self.pos|self.held
        self.canvas.bind('<Motion>',pointer)
        self.canvas.bind('<Configure>',lambda e:setattr(self,'shown',0))
        self.canvas.bind('<ButtonPress>',lambda e:pointer(e,True))
        self.canvas.bind('<ButtonRelease>',lambda e:pointer(e,False))
        self.canvas.bind('<Leave>',clear)
        top.bind('<FocusOut>',clear)
        top.bind('<KeyPress-Return>',lambda e:enter(True))
        top.bind('<KeyRelease-Return>',lambda e:enter(False))
        top.bind('<F11>',lambda e:top.attributes('-fullscreen',not top.attributes('-fullscreen')))
        top.bind('<Escape>',lambda e:top.attributes('-fullscreen',False))
        self.canvas.focus_set()
    def draw(self):
        if not self.guest or self.room.frame is None or self.shown==self.room.received:return
        self.shown=self.room.received
        pic=self.room.frame
        if pic is None:return
        cw,ch=self.canvas.winfo_width(),self.canvas.winfo_height()
        s=min(cw/W,ch/H)
        w,h=max(1,int(s*W)),max(1,int(s*H))
        x,y=(cw-w)//2,(ch-h)//2
        self.bounds=x,y,w,h
        self.photo=ImageTk.PhotoImage(pic if pic.size==(w,h) else pic.resize((w,h),2))
        self.canvas.coords(self.item,x,y)
        self.canvas.itemconfigure(self.item,image=self.photo)
    def stop(self):
        if self.room:
            if self.guest:self.guest.withdraw()
            self.room.word=0
            self.room.stop.set()
            self.status.set('Stopping and cleaning up temporary game files…')
            self.token=''
            self.buttons(True)
    def close(self):
        if not self.room:self.win.destroy()
        else:self.closing=True;self.stop()
    def poll(self):
        while self.room and not self.room.events.empty():
            kind,value=self.room.events.get_nowait()
            if kind=='done':
                self.room=None
                self.token=''
                if self.guest:self.guest.destroy();self.guest=None
                self.route.set('')
                self.sound_label.set('')
                self.status.set(value)
                self.buttons(False)
                if self.closing:self.win.destroy();return
                break
            if self.room.stop.is_set():continue
            if kind=='invite':
                self.token=value;self.buttons(True)
                self.status.set('Room ready for 10 minutes. Copy the invitation and send it to P2.')
            if kind=='connected':
                self.token='';self.buttons(True)
                self.status.set('Connected. Starting the game…')
                if self.joining:self.show_guest()
            if kind=='stats':
                self.route.set(value)
                if self.room.sent_count:self.status.set('Sharing Scarlet Dawn with P2. End session stops the game.')
                if self.room.received:self.status.set('Receiving game video. Click in the game and press Enter to play.')
            if kind=='audio':self.sound_label.set(value)
            if kind=='status':self.status.set(value)
        if self.room and not self.room.stop.is_set():self.draw()
        self.win.after(12,self.poll)

def main():
    if len(sys.argv)==3 and sys.argv[1]=='--test-pair':
        # Developer test. Refuse to run on the interactive desktop.
        sys.modules['online']=sys.modules[__name__]
        from test_shared import check_desktop, exercise
        check_desktop()
        logs=Path(tempfile.mkdtemp(prefix='Scarlet-Pair-QA-'))
        with (logs/'test.txt').open('x',encoding='utf-8',buffering=1) as output:
            sys.stdout=sys.stderr=output
            try:
                exercise(Path(sys.argv[2]),logs/'game.log')
            except Exception:
                import traceback
                traceback.print_exc()
                return 1
        return 0
    win=tk.Tk()
    App(win)
    win.mainloop()
    return 0

if __name__=='__main__':
    sys.exit(main())
