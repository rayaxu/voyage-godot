"""Read an enemy turn without writing RAM, changing code or advancing via debug hooks."""
from jp_frame_trace import DEFAULT_ROM, ROM_CRC32, RomPlayer, rb, rw
import sys, json, zlib
from contextlib import closing
from pathlib import Path

def read_ship(p, addr, index):
    rec = rw(p,addr+6)
    officer = rw(p,addr+2)
    def stat(n):return rb(p,officer+n)
    def field(n):return rb(p,addr+n)
    def ship(n):return rb(p,rec+n)
    kind = ["", "cannon", "demi_cannon", "cannon_pedro", "culverin", "demi_culverin", "saker"][ship(8)&7]
    cell = rw(p,addr+8)
    return dict(id="slot%d"%index, cell=[cell%32,cell//32], crew=rw(p,rec), crew_max=rw(p,0x450e+ship(7)*12+8),
                hull=ship(2),hull_max=ship(3),guns=ship(6),gun_kind=kind,ammo=rw(p,addr+22),
                tactics=dict(face=field(18),momentum=field(19),mode=field(20),level=stat(18),skill=stat(11),
                             combat=stat(19),leadership=stat(10),sword=stat(15),gunner=int(bool(stat(30)&4)),
                             rudder=ship(4),speed=ship(5),troops=field(31),stock=ship(3)),
                ratings=[field(24+i) for i in range(5)],contact=field(30))

def sample(p, state, followup, delay):
    p.restore(state)
    if delay: p.run(delay)
    for key in (("down","md_c") if followup else ("down",)*3):
        p.run(4,key)
        p.run(75)
    vessels=[0xd430]+[0xd570+32*i for i in range(7)]
    snap=lambda:[read_ship(p,a,n) for n,a in enumerate(vessels)]
    seen=[]
    for f in range(1200):
        prev=rw(p,0xa950)*65536+rw(p,0xa952)
        p.run(1,*(["md_c"] if f%(164 if followup else 184)<4 else []))
        cur=rw(p,0xa9c6)
        if cur==vessels[0] and seen:
            assert seen==vessels[1:]
            return dict(start=initial, end=snap(), wind=wind, force=force, seed=seed, timing=[first,f],end_seed=prev)
        if cur==vessels[0] or cur in seen: continue
        if not seen:
            assert f>0
            initial=snap()
            first=f
            wind=[rb(p,0xa928+i) for i in range(6)].index(1)
            force=rb(p,0xa875)
            seed=prev
        seen.append(cur)
    raise RuntimeError("No complete enemy turn")

if __name__=="__main__":
    raw=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw)==ROM_CRC32==0xe040f0da
    with closing(RomPlayer(DEFAULT_ROM,raw)) as core:
        core.run(2)
        data=[sample(core,Path(sys.argv[1])/name,second,d)
              for second,name in enumerate(("battle_close_2.state","adjacent_r_1.state"))
              for d in (0,19,60,93,7,26,43,72,107,121,155,189)]
    Path(sys.argv[2]).write_text(json.dumps(data),encoding="utf8")
