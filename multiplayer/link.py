"""The host sends the game camera. Only P2 commands and frame receipts come back."""
import asyncio as a
import struct
from sound import optional_audio
import time
from game import W,H,MAX_FRAME,decode,encode
from transport import iroh,ALPN,connect,handshake,invite,parse,LobbyError

VERSION=b'SD-host-v1.0.28-beta.2'
FRAME=struct.Struct('<II')
GUN=struct.Struct('<II')
def valid_input(word):
    return 0<=word<1<<29 and (word&1 or (word&~16)==0)
class End(Exception):pass

async def race(*jobs):
    tasks=[a.create_task(job) for job in jobs]
    try:
        done,_=await a.wait(tasks,return_when=a.FIRST_COMPLETED)
        for t in done:t.result()
    finally:
        for t in tasks:t.cancel()
        await a.gather(*tasks,return_exceptions=True)

async def host_loop(game,stream,ui):
    seq=ack=word=0
    last=time.monotonic()
    send,recv=stream.send(),stream.recv()
    async def buttons():
        nonlocal word,last,ack
        while True:
            seen,state=GUN.unpack(await a.wait_for(recv.read_exact(GUN.size),12))
            if not (ack<=seen<=seq and valid_input(state)):raise LobbyError('Invalid P2 controls')
            ack,word,last=seen,state,time.monotonic()
    async def inputs():
        nonlocal word
        suppress=0
        while True:
            if game.proc.poll() is not None:raise End('Game closed')
            if time.monotonic()-last>.35:
                suppress|=word&30
                remote=0
            else:
                suppress&=word
                remote=word&~suppress
            if not game.read(5):
                remote&=~14
            game.publish(ui.p1(game),remote)
            await a.sleep(.005)
    async def pictures():
        nonlocal seq
        while True:
            if time.monotonic()-game.last_frame>90:raise LobbyError('No game image. Restore the host game window or check the GPU.')
            if seq-ack>=3:
                await a.sleep(.006)
                continue
            raw=game.capture()
            if raw is None:
                await a.sleep(.004)
                continue
            jpg=await a.to_thread(encode,*raw)
            seq+=1
            ui.sent(seq,jpg)
            await a.wait_for(send.write_all(FRAME.pack(seq,len(jpg))+jpg),10)
    await race(inputs(),buttons(),pictures())

async def client_loop(stream,ui):
    seq=0
    send,recv=stream.send(),stream.recv()
    async def frames():
        nonlocal seq
        while True:
            n,size=FRAME.unpack(await a.wait_for(recv.read_exact(FRAME.size),100 if seq==0 else 35))
            if n!=seq+1 or not 1<=size<=MAX_FRAME:raise LobbyError('Invalid game frame')
            data=await a.wait_for(recv.read_exact(size),10)
            pic=await a.to_thread(decode,data)
            ui.display(n,pic,data)
            seq=n
    async def controls():
        while True:
            state=ui.p2() if seq else 0
            await a.wait_for(send.write_all(GUN.pack(seq,state)),5)
            await a.sleep(.014)
    await race(frames(),controls())

async def session(ui,game=None,code='',version=VERSION):
    host=game is not None
    builder=iroh.EndpointBuilder()
    builder.apply_minimal()
    builder.relay_mode(iroh.RelayMode.default_mode())
    builder.alpns([ALPN])
    if host:
        guest=iroh.SecretKey.generate()
        addr=None
    else:
        guest=None
        addr,key=parse(code)
        builder.secret_key(key)
    ep=await a.wait_for(builder.bind(),15)
    try:
        await a.wait_for(ep.online(),25)
        if host:ui.invitation(invite(ep,guest))
        conn=await a.wait_for(connect(ep,guest,addr),600 if host else 40)
        try:
            _,stream=await a.wait_for(handshake(conn,host,version),15)
            ui.connected()
            if host and callable(game):game=game()
            async def stats():
                while True:
                    route=next(('Relay' if p.is_relay else 'Direct' for p in conn.paths() if p.is_selected),'Connecting')
                    ui.stats(route,conn.rtt())
                    await a.sleep(1)
            await race(stats(),optional_audio(conn,game,ui),host_loop(game,stream,ui) if host else client_loop(stream,ui))
        finally:conn.close(0,b'End')
    finally:await a.wait_for(ep.close(),8)
