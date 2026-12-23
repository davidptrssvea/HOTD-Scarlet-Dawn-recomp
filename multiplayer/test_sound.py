"""Digital tests. No audible output, microphone capture or endpoint volume changes."""
import asyncio as a
from array import array
import math
import os
import queue
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import sound

def tone():
    return array('h',(round(9000*math.sin(2*math.pi*f*i/48000))
                      for i in range(960) for f in (500,1300))).tobytes()

def amplitude(samples,hz):
    return abs(sum(v*complex(math.cos(i*hz*math.tau/48000),
                             math.sin(i*hz*math.tau/48000))
                   for i,v in enumerate(samples)))*2/len(samples)

class Pipe:
    def __init__(self):
        self.q=a.Queue()
    def send_datagram(self,d):
        self.q.put_nowait(d)
    async def read_datagram(self):
        return await self.q.get()

def room():
    return SimpleNamespace(volume=0,played=0,share_audio=True,messages=[],
                           sound=lambda _:None)

class Tests(unittest.IsolatedAsyncioTestCase):
    def test_isolated_capture(self):
        # This process has no render streams. Allow +/-1 LSB for Windows dither.
        q=queue.Queue(4)
        stop=threading.Event()
        t=threading.Thread(target=sound.capture,args=(os.getpid(),stop,q))
        t.start()
        try:
            raw=q.get(timeout=6)
            self.assertEqual(len(raw),sound.BLOCK)
            self.assertLessEqual(max(map(abs,array('h',raw))),1)
        finally:
            stop.set()
            t.join(6)
            self.assertFalse(t.is_alive())

    def test_stereo_and_loss(self):
        lib=sound.native()
        enc=lib.encoder_open()
        dec=lib.decoder_open()
        try:
            for n in range(1,21):
                data=sound.packet(enc,n,tone())
                seq,payload=sound.unpack(data)
                self.assertEqual(n,seq)
                self.assertLessEqual(len(data),906)
                pcm=sound.decode(dec,b'' if n==6 else payload)
                self.assertEqual(len(pcm),3840)
            samples=array('h',pcm)
            for channel,expected,other in ((0,500,1300),(1,1300,500)):
                main=amplitude(samples[channel::2],expected)
                leak=amplitude(samples[channel::2],other)
                print('channel',channel,'tone',round(main),'other',round(leak))
                self.assertGreater(main,5500)
                self.assertLess(leak,main*.08)
            with self.assertRaises(ValueError):sound.decode(dec,b'x'*901)
            with self.assertRaises(ValueError):sound.decode(dec,b'\xff')
            with self.assertRaises(ValueError):sound.packet(enc,2,b'')
        finally:
            lib.encoder_close(enc)
            lib.decoder_close(dec)

    def test_bounds(self):
        for d in (b'',b'S0',b'xx12345',sound.HEADER.pack(sound.TAG,0)+b'x',
                  sound.HEADER.pack(sound.TAG,1)+bytes(901)):
            self.assertIsNone(sound.unpack(d))
        q=queue.Queue(4)
        for i in range(1000):sound.push(q,i)
        self.assertEqual(list(q.queue),[996,997,998,999])

    def test_jitter_and_guest_volume(self):
        # No physical device opened. Drop duplicates, fill one gap and skip a long stall.
        lib=sound.native()
        q=queue.Queue()
        enc=lib.encoder_open()
        try:
            for n in (1,1,3,2,40,41):
                q.put(sound.unpack(sound.packet(enc,n,tone())))
        finally:lib.encoder_close(enc)
        stop=threading.Event()
        guest=room()
        levels=[]
        def record(device,pcm,volume):
            levels.append(volume)
            guest.volume=75 if len(levels)<3 else 0
            if len(levels)==5:stop.set()
            return 1
        with patch.object(lib,'output_open',return_value=1),patch.object(lib,'output_write',record),\
                patch.object(lib,'output_close') as close:
            timer=threading.Timer(2,stop.set)
            timer.start()
            try:sound.output(stop,q,guest)
            finally:timer.cancel()
            close.assert_called_once()
        self.assertEqual(levels,[0,75,75,0,0])
        self.assertEqual(guest.played,4)

    async def test_missing_output(self):
        ui=room()
        ui.sound=ui.messages.append
        pipe=Pipe()
        lib=sound.native()
        with patch.object(lib,'output_open',return_value=None):
            task=a.create_task(sound.run_audio(pipe,None,ui))
            try:
                for n in range(1,15):
                    pipe.send_datagram(sound.HEADER.pack(sound.TAG,n)+b'x')
                    await a.sleep(.02)
                    if task.done():break
                await a.wait_for(task,3)
                self.assertEqual(ui.played,0)
                self.assertIn('video only',ui.messages[-1])
            finally:
                task.cancel()
                await a.gather(task,return_exceptions=True)

    async def test_no_capture_fallback(self):
        game=SimpleNamespace(proc=SimpleNamespace(pid=os.getpid(),poll=lambda:None))
        for enabled in (False,True):
            ui=room()
            ui.share_audio=enabled
            link=Pipe()
            with patch('sound.capture',side_effect=OSError('no hardware')) as cap:
                await a.wait_for(sound.run_audio(link,game,ui),3)
                self.assertEqual(cap.call_count,int(enabled))
                self.assertEqual(link.q.get_nowait(),sound.OFF)
                self.assertTrue(link.q.empty())

    async def test_iroh_stereo(self):
        from link import session
        from test_link import Screen,FakeGame
        class Peer(Screen):
            volume=0
            played=0
            share_audio=True
            def connected(self):pass
            def sound(self,s):self.status=s
        host,guest=Peer(),Peer()
        game=FakeGame()
        game.pid=os.getpid()
        pcm=tone()
        result=[]
        def synthetic(pid,stop,q):
            while not stop.wait(.02):sound.push(q,pcm)
        def record(device,data,volume):
            result.append(data)
            return 1
        lib=sound.native()
        with patch('sound.capture',synthetic),patch.object(lib,'output_open',return_value=1),\
                patch.object(lib,'output_write',record),patch.object(lib,'output_close'):
            tasks=[a.create_task(session(host,game))]
            try:
                code=await a.wait_for(host.code.get(),35)
                tasks.append(a.create_task(session(guest,code=code)))
                async with a.timeout(45):
                    while guest.played<50:
                        for task in tasks:
                            if task.done():task.result()
                        await a.sleep(.02)
                channels=array('h',result[-1])
                self.assertGreater(amplitude(channels[::2],500),5500)
                self.assertGreater(amplitude(channels[1::2],1300),5500)
            finally:
                for t in tasks:t.cancel()
                await a.gather(*tasks,return_exceptions=True)

    async def test_digital_roundtrip(self):
        # Inject independent tones before encoding. Replace hardware output with memory.
        ui=room()
        game=SimpleNamespace(proc=SimpleNamespace(pid=os.getpid(),poll=lambda:None))
        link=Pipe()
        samples=[]
        original=sound.native()
        def fake_capture(pid,stop,q):
            data=tone()
            while not stop.wait(.02):sound.push(q,data)
        def record(device,pcm,volume):
            samples.append((pcm,volume))
            return 1
        with patch('sound.capture',fake_capture),patch.object(original,'output_open',return_value=1),\
                patch.object(original,'output_write',record),patch.object(original,'output_close'):
            tasks=[a.create_task(sound.run_audio(link,g,ui)) for g in (game,None)]
            try:
                async with a.timeout(4):
                    while ui.played<15:await a.sleep(.02)
                self.assertTrue(all(v==0 for _,v in samples))
                pcm=array('h',samples[-1][0])
                self.assertGreater(amplitude(pcm[0::2],500),5500)
                self.assertGreater(amplitude(pcm[1::2],1300),5500)
            finally:
                for t in tasks:t.cancel()
                await a.gather(*tasks,return_exceptions=True)

if __name__=='__main__':unittest.main()
