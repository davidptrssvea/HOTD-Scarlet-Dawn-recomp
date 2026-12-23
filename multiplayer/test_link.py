import asyncio as a
import os
from pathlib import Path
import tempfile
import time
import unittest
from PIL import Image
import io
from game import W,H,MAX_FRAME,decode,encode
from link import client_loop,host_loop,valid_input,GUN,FRAME,LobbyError,session
from transport import parse
from prepare import prepare,rel,exe

class Screen:
    def __init__(self):
        self.code=a.Queue()
        self.stopped=False
    def invitation(self,code):self.code.put_nowait(code)
    def connected(self):raise AssertionError('mismatched version accepted')
    def stats(self,*args):pass
    def p1(self,g):return 0
    def p2(self):return 0

class Wire:
    def __init__(self):self.queue=a.Queue()
    def recv(self):return self
    def send(self):return self
    async def read_exact(self,n):
        data=await self.queue.get()
        assert len(data)==n
        return data
    async def write_all(self,data):pass

class FakeGame:
    def __init__(self):
        self.proc=self
        self.last_frame=time.monotonic()
        self.last=0
    def read(self,i):return 1
    def poll(self):return None
    def capture(self):return None
    def publish(self,p1,p2):self.last=p2

class Protocol(unittest.IsolatedAsyncioTestCase):
    def test_bad_invites(self):
        for code in ('','H4-3-'+'a'*120,'SDH-1-'+'a'*5000,'SDH-1-https://example.com','SDH-1-'+'A'*96):
            with self.assertRaises(LobbyError):parse(code)
    def test_only_controls(self):
        for word in (0,1,16,31,2**29-1):self.assertTrue(valid_input(word))
        for word in (2,4,8,-1,2**29,0xffffffff):self.assertFalse(valid_input(word))
    def test_frames(self):
        for order,expected in [(1,(255,0,0)),(0,(0,0,255))]:
            frame=encode(b'\xff\0\0\0'*6400,80,80,order)
            result=decode(frame)
            self.assertEqual(result.size,(W,H))
            self.assertLess(sum(abs(x-y) for x,y in zip(result.getpixel((90,107)),expected)),6)
        for data in (b'',b'0'*(MAX_FRAME+1),b'Not a frame'):
            with self.assertRaises((ValueError,OSError)):decode(data)
        buf=io.BytesIO()
        Image.new('RGB',(16,16)).save(buf,'JPEG')
        with self.assertRaises(ValueError):decode(buf.getvalue())
    def test_wrong_game(self):
        with tempfile.TemporaryDirectory() as d:
            base=Path(d)
            source=base/'Game'/rel
            source.mkdir(parents=True)
            (source/exe).write_bytes(b'wrong')
            with self.assertRaises(RuntimeError):prepare(base,base/'temp')
            self.assertFalse((base/'temp').exists())
    async def test_timeout(self):
        game,wire=FakeGame(),Wire()
        task=a.create_task(host_loop(game,wire,Screen()))
        try:
            for word,delay,expected in [(3,.06,3),(None,.44,0),(3,.08,1),(1,.06,1),(3,.06,3)]:
                if word is not None:await wire.queue.put(GUN.pack(0,word))
                await a.sleep(delay)
                self.assertEqual(game.last,expected)
        finally:
            task.cancel()
            await a.gather(task,return_exceptions=True)
    async def test_bad_control(self):
        for seen,word in [(1,0),(0,0xffffffff)]:
            wire=Wire()
            await wire.queue.put(GUN.pack(seen,word))
            with self.assertRaises(LobbyError):await host_loop(FakeGame(),wire,Screen())
    async def test_bad_frame(self):
        for seq,size in [(2,21),(1,0),(1,MAX_FRAME+1)]:
            wire=Wire()
            await wire.queue.put(FRAME.pack(seq,size))
            with self.assertRaises(LobbyError):await client_loop(wire,Screen())
    async def test_delayed_duplex(self):
        # Ordered delivery with 60 ms delay each way and a temporary P2 stall.
        class Delayed(Wire):
            blocked=False
            async def write_all(self,data):
                if not self.blocked:
                    a.get_running_loop().call_later(.060,self.peer.queue.put_nowait,data)
            async def read_exact(self,n):
                if not getattr(self,'buf',b''):
                    self.buf=await self.queue.get()
                data,self.buf=self.buf[:n],self.buf[n:]
                assert len(data)==n
                return data
        left,right=Delayed(),Delayed()
        left.peer,right.peer=right,left
        class Shared(FakeGame,Screen):
            state=3
            received=0
            outstanding={}
            def capture(self):
                return bytes([self.received%256,90,120,0])*1024,32,32,True
            def sent(self,n,data):
                self.outstanding[n]=data
                assert len(self.outstanding)<=3
            def display(self,n,pic,data):
                assert n==self.received+1 and data==self.outstanding.pop(n)
                self.received=n
            def p2(self):return self.state
        game=Shared()
        host=a.create_task(host_loop(game,left,game))
        guest=a.create_task(client_loop(right,game))
        async def until(predicate):
            async with a.timeout(5):
                while not predicate():
                    for task in (host,guest):
                        if task.done():task.result()
                    await a.sleep(.01)
        try:
            await until(lambda:game.received>=12 and game.last==3)
            right.blocked=True
            await until(lambda:game.last==0)
            right.blocked=False
            await until(lambda:game.last==1)
            game.state=1
            await a.sleep(.3)
            game.state=3
            await until(lambda:game.last==3 and game.received>=28)
        finally:
            host.cancel()
            guest.cancel()
            await a.gather(host,guest,return_exceptions=True)

    async def test_mismatch_and_cancel(self):
        for cancel in (True,False):
            ui=Screen()
            host=a.create_task(session(ui,FakeGame()))
            token=await a.wait_for(ui.code.get(),35)
            if cancel:
                host.cancel()
                with self.assertRaises(a.CancelledError):await host
            else:
                results=await a.gather(host,session(Screen(),code=token,version=b'x'*len(__import__('link').VERSION)),return_exceptions=True)
                for r in results:
                    self.assertIsInstance(r,LobbyError)
                    self.assertIn('Version mismatch',str(r))

if __name__=='__main__':unittest.main()
