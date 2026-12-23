"""One invitation, one authenticated Iroh connection, one local game."""
import asyncio as aio
import base64, re, secrets
import iroh
class LobbyError(Exception): pass

ALPN = b'scarlet/host/1'
PREFIX = 'SDH-1-'
SUFFIX = '.relay.n0.iroh.link'


def invite(endpoint, guest):
    relay = endpoint.addr().relay_url()
    if not relay or not re.fullmatch(r'https://[a-z0-9-]{1,63}'+re.escape(SUFFIX)+r'\.?/', relay):
        raise LobbyError('No supported relay available. Please retry.')
    raw = endpoint.id().to_bytes() + guest.to_bytes() + relay.split('/')[2].split('.')[0].encode()
    return PREFIX + base64.urlsafe_b64encode(raw).decode().rstrip('=')

def parse(code):
    bad = LobbyError('Paste the complete SDH-1- invite from your friend.')
    if not re.fullmatch(r'SDH-1-[a-zA-Z0-9_-]{87,170}', code):
        raise bad
    try:
        raw = base64.urlsafe_b64decode(code[len(PREFIX):]+'===')
        if not re.fullmatch(rb'[a-z0-9-]{1,63}',raw[64:]):
            raise bad
        relay = 'https://' + raw[64:].decode() + SUFFIX + './'
        addr = iroh.EndpointAddr(iroh.EndpointId.from_bytes(raw[:32]),relay,[])
        return addr, raw[32:64]
    except Exception:
        raise bad from None

async def connect(ep, guest, addr):
    if addr:
        return await ep.connect(addr, ALPN)
    while True:
        incoming = await ep.accept_next()
        if not incoming:
            raise LobbyError('Room closed')
        try:
            async with aio.timeout(6):
                conn = await (await incoming.accept()).connect()
            if conn.remote_id().to_bytes() == guest.public().to_bytes():
                return conn
            conn.close(1,b'Private room')
        except (iroh.IrohError, TimeoutError):
            continue

async def handshake(conn, host, version):
    if host:
        stream = await conn.accept_bi()
        if await stream.recv().read_exact(len(version)) != version:
            await stream.send().write_all(b'\0'*4)
            await aio.sleep(.5)
            raise LobbyError('Version mismatch. Use the same beta on both PCs.')
        sid = secrets.randbelow(0xfffffffe)+1
        await stream.send().write_all(sid.to_bytes(4,'little'))
        if await stream.recv().read_exact(1) != b'Y':
            raise LobbyError('Join cancelled')
    else:
        stream = await conn.open_bi()
        await stream.send().write_all(version)
        sid = int.from_bytes(await stream.recv().read_exact(4),'little')
        if not sid:
            raise LobbyError('Version mismatch. Use the same beta on both PCs.')
        await stream.send().write_all(b'Y')
    return sid,stream
