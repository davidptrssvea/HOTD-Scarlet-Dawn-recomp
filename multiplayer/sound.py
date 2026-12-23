"""Game-only audio over independent Iroh datagrams. No default capture device."""
import asyncio as a
import ctypes as c
from functools import lru_cache
import queue
import struct
import threading
import time
from prepare import root

BLOCK=3840   # 20 ms of signed 16-bit stereo at 48 kHz
HEADER=struct.Struct('<2sI')
MAX=900
OFF=b'S0'
TAG=b'S2'

@lru_cache(maxsize=1)
def native():
    dll=c.CDLL(str(root/'ScarletAudio.dll'))
    ptr,i=c.c_void_p,c.c_int
    for name in ('encoder','decoder','output','source'):
        start=getattr(dll,name+'_open')
        start.argtypes=[c.c_uint,c.POINTER(ptr)] if name=='source' else []
        start.restype=i if name=='source' else ptr
        end=getattr(dll,name+'_close')
        end.argtypes=[ptr]
        end.restype=None
    dll.source_read.argtypes=[ptr,ptr,i]
    dll.encode_audio.argtypes=[ptr,ptr,ptr]
    dll.decode_audio.argtypes=[ptr,ptr,i,ptr]
    dll.output_write.argtypes=[ptr,ptr,i]
    return dll

def push(q,item):
    try:q.put_nowait(item)
    except queue.Full:
        try:q.get_nowait()
        except queue.Empty:pass
        q.put_nowait(item)

def capture(pid,stop,q):
    # All WASAPI calls, including COM teardown, belong to this thread.
    dll=native()
    source=c.c_void_p()
    hr=dll.source_open(pid,c.byref(source))
    if hr<0:raise OSError(f'Game audio unavailable ({hr&0xffffffff:08X})')
    try:
        pcm=bytearray()
        raw=c.create_string_buffer(48000)
        while not stop.is_set():
            n=dll.source_read(source,raw,len(raw))
            if n<0:raise OSError('Capture ended')
            if not n:
                stop.wait(.003)
                continue
            pcm.extend(raw[:n])
            while len(pcm)>=BLOCK:
                push(q,bytes(pcm[:BLOCK]))
                del pcm[:BLOCK]
    finally:dll.source_close(source)

def packet(enc,seq,pcm):
    if len(pcm)!=BLOCK:raise ValueError('Invalid PCM length')
    buf=c.create_string_buffer(MAX)
    n=native().encode_audio(enc,pcm,buf)
    if not 0<n<=MAX:raise OSError('Audio encoding failed')
    return HEADER.pack(TAG,seq)+buf[:n]

def unpack(data):
    if not HEADER.size<len(data)<=HEADER.size+MAX:return None
    tag,n=HEADER.unpack_from(data)
    if tag!=TAG or not n:return None
    return n,data[HEADER.size:]

def decode(dec,data):
    if len(data)>MAX:raise ValueError('Audio packet too long')
    buf=c.create_string_buffer(BLOCK)
    n=native().decode_audio(dec,data,len(data),buf)
    if n!=960:raise ValueError('Invalid Opus packet')
    return buf.raw

def output(stop,q,ui):
    dll=native()
    dec=dll.decoder_open()
    if not dec:raise OSError('Decoder unavailable')
    device=None
    try:
        device=dll.output_open()
        if not device:raise OSError('Output unavailable')
        seq=0
        while not stop.is_set():
            try:n,payload=q.get(timeout=.05)
            except queue.Empty:continue
            if n<=seq:continue
            # At startup and after a gap, prebuffer two packets to absorb jitter.
            if not seq or n>seq+3:
                stop.wait(.035)
            elif n>seq+1:
                for _ in range(n-seq-1):
                    lost=decode(dec,b'')
                    if dll.output_write(device,lost,ui.volume)<0:raise OSError('Playback ended')
            pcm=decode(dec,payload)
            seq=n
            written=dll.output_write(device,pcm,ui.volume)
            if written<0:raise OSError('Playback ended')
            if written:ui.played+=1
    finally:
        if device:dll.output_close(device)
        dll.decoder_close(dec)

async def run_audio(conn,game,ui):
    host=game is not None
    stop=threading.Event()
    q=queue.Queue(maxsize=4)
    worker=enc=None
    try:
        if host:
            if not ui.share_audio or game.proc.poll() is not None:
                conn.send_datagram(OFF)
                ui.sound('Game audio sharing off')
                return
            enc=native().encoder_open()
            if not enc:raise OSError('Encoder unavailable')
            worker=a.create_task(a.to_thread(capture,game.proc.pid,stop,q))
            seq=0
            while True:
                if worker.done():worker.result();return
                try:pcm=q.get_nowait()
                except queue.Empty:
                    await a.sleep(.004)
                    continue
                seq+=1
                conn.send_datagram(packet(enc,seq,pcm))
                if seq==1:ui.sound('Sharing game audio')
        else:
            last=0
            active=False
            ui.sound("Waiting for game audio...")
            while True:
                if worker and worker.done():worker.result();return
                try:data=await a.wait_for(conn.read_datagram(),2)
                except TimeoutError:
                    if active:ui.sound('Waiting for game audio…');active=False
                    continue
                if data==OFF:
                    ui.sound('Host audio off or unavailable')
                    return
                parsed=unpack(data)
                if not parsed or parsed[0]<=last:continue
                last=parsed[0]
                if not worker:worker=a.create_task(a.to_thread(output,stop,q,ui))
                push(q,parsed)
                if not active:ui.sound('Receiving stereo game audio');active=True
    except Exception:
        ui.sound('Game audio unavailable • video only' if host else 'Audio unavailable • video only')
        if host:
            try:conn.send_datagram(OFF)
            except Exception:pass
    finally:
        stop.set()
        if worker:await a.gather(worker,return_exceptions=True)
        if enc:native().encoder_close(enc)

async def optional_audio(conn,game,ui):
    # An audio device failure must not end the multiplayer session.
    await run_audio(conn,game,ui)
    await a.Future()
