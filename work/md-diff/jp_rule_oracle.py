"""Offline MD JP subroutine oracle. Only a private RAM/ROM copy is used.
The reset vector dispatches to a test loop, never boot the game from that copy.
A temporary image exists only while the libretro core loads it by filename.
"""
from contextlib import closing
from pathlib import Path
import ctypes as c
import struct, zlib, json, random, sys
from opening_compare import RomPlayer, DEFAULT_ROM

def u32(n):
    return struct.pack('>I',n)

def word(m,k,n):
    struct.pack_into('>H',m,k,n)

def read(m,k):
    return struct.unpack_from('>H',m,k)[0]

def put(m,k,n):
    m[k:k+4]=u32(n)

def swapped(m):
    s=bytearray(len(m))
    s[::2],s[1::2]=m[1::2],m[::2]
    return s

def runner(patches=None):
    original=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(original)==0xe040f0da and len(original)==2097152
    image=bytearray(original)
    # RESET with interrupts masked. Poll the request word and run the RAM stub.
    put(image,0,0xfffe00)
    put(image,4,0x200)
    loop=bytes.fromhex('4a79 00ffe000 67f8 4eb9 00ffe010 4279 00ffe000 60ea')
    image[0x200:0x200+len(loop)]=loop
    # The sound driver waits for VBlank, unavailable in this isolated loop.
    # Bypass only the audio output function, after the storm has been decided.
    image[0x85c6:0x85c8]=bytes.fromhex("4e75")
    # Headless bargain: no dialogue windows, accept one scripted bid, then
    # cancel a repeat prompt. Record the merchant counter and checkout price.
    for address,stub in {
        **(patches or {}),
        # Execute the checkout arithmetic on either side without reopening the menu.
        0x3dfa0:"4e75",0x3f198:"4e75",0x3e4a8:"4e75",
        # Compass drawing only. $D5D6 writes its speed number to $FFA934.
        0xd4da:"4e75",0xd5a4:"4e75",
        # Palette, renderer and notification calls, leaving the storm RNG intact.
        0x876a:"4e75",0x887c:"4e75",0x8752:"4e75",0xcd76:"4e75",0xcdb8:"4e75",
        # Ship order: record quoted price, skip UI, run hull and delivery time.
        0x493da:"33c0 00ffe00c 4ef9 0004943c",0x4946c:"508f 4ef9 000494d8",0x49514:"4e75",
        # Return directly before repair UI and after the arrival XP loop.
        0x49a9c:"7000 4e75",0x49ab2:"4e75",
        0x52d64:"4cee 3c1c ffdc 4e5e 4e75",
        0xd60:"4e75",0x860c:"4e75",0xd87e:"203c 000000ff 4e75",0x121fc:"4e75",
        0x69d6:"4e75",0x7188:"4e75",0xb30c:"4e75",
        # Exploration threshold: the two targets return false/true.
        0x54a72:"7000 4e75",0x54a7a:"7001 4e75",
        0xd20e:"4e75", 0x93ec:"4e75", 0xe4d6:"4e75", 0xd842:"4e75",
        0x7eb6:"2039 00ffe008 42b9 00ffe008 4e75",
        0x71c2:"0c6f 000c 0006 6608 33ef 000a 00ffe00c 4e75",
        0x3e156:"33ef 000a 00ffe00e 4e75",
    }.items():
        blob=bytes.fromhex(stub)
        image[address:address+len(blob)]=blob
    from tempfile import NamedTemporaryFile
    with NamedTemporaryFile(suffix='.md',delete_on_close=False) as stream:
        stream.write(image)
        stream.close()
        return RomPlayer(Path(stream.name),bytes(image))

def call(p,m,calls):
    code=b''
    for address,args in calls:
        for n in reversed(args):
            code+=bytes.fromhex('2f3c')+u32(n)
        if address==0x3f03e:
            code+=bytes.fromhex("7400 2639 00ffe100 247c 00ff3f32")
        if address==0x3e3bc:
            code+=bytes.fromhex("7400 7a00 1a39 00ffe106 2c39 00ffe100 3e39 00ffe104 267c 00ff3f32 287c 00ff8cb8 2a7c 0000756c")
        if address==0x493ae:
            code+=bytes.fromhex("2679 00ffe100 1639 00ffe104 287c 00ff5100")
        if address==0x49a38: code+=bytes.fromhex("7000")  # D0 = ship 0
        if address==0x54a30: code+=bytes.fromhex("267c 00ff5000")  # A3 = site
        code+=bytes.fromhex('4eb9')+u32(address)
        if args:
            code+=bytes.fromhex('4fef')+struct.pack('>H',4*len(args))
    code+=bytes.fromhex('23c0 00ffe004 4e75')
    m[0xe010:0xe010+len(code)]=code
    word(m,0xe000,1)
    c.memmove(p.ram,bytes(swapped(m)),65536)
    for _ in range(200):
        p.run(1)
        if not c.c_uint16.from_address(p.ram+0xe000).value:
            return swapped(c.string_at(p.ram,65536))
    raise RuntimeError('MD routine did not return: '+str(calls))

def initial():
    m=bytearray(65536)
    put(m,0x8ffc,0xff17d2)
    put(m,0x8ae0,0xff0680)
    put(m,0xa460,0xc515e)
    put(m,0x8bcc,0xc54e2)
    m[0x1777:0x1795]=bytes([255])*30
    return m

def ship(m,i,s):
    a,b,f,o=0x17fe+10*i,0x3f32+30*i,0x450e+12*i,0x680+32*i
    word(m,a,s["crew"])
    m[a+4:a+9]=bytes([s.get("rudder",90),s.get("propulsion",75),s.get("guns",0),i,16+s.get("gun",0)])
    for j,k in enumerate(["water","food","ammo","material"]):
        word(m,b+2*j,s.get(k,0))
    m[b+9]=s.get("navigation_watch",50)
    m[b+22:b+27]=bytes([1,255,255,255,255])
    word(m,b+12,s.get("boxes",0))
    m[b+27:b+30]=bytes([i,s.get("morale",100),s.get("figure",0)])
    m[o+10]=s.get("leader",75)
    m[o+11]=s.get("navigation_skill",75)
    m[o+18]=s.get("navigation_level",1)
    m[f+4]=s.get("model",5)
    m[f+5]=0 if s.get("oared",False) else 16

def market(region,special,base,rate,permit):
    m=initial()
    put(m,0x8cb8,0xff5000)
    put(m,0x8ea4,region)
    put(m,0xa538,0xff5100)
    m[0x500e:0x5018]=bytes([rate-50])*10
    word(m,0x5018,base)
    m[0x501a]=special
    if permit: m[0x17b3]=35
    return m

def vectors(p):
    rng=random.Random(0x520f4)
    pick=rng.choice
    results={"speed":[],"weather":[],"rations":[]}
    for i in range(1600):
        m=initial()
        ships=[]
        for j in range([1,1,2,3,10][i%5]):
            model=(i//64+j)%25
            s=dict(model=model,crew=rng.randint(1,35),water=rng.randrange(160),food=rng.randrange(160),
                   ammo=rng.randrange(5),material=rng.randrange(4),boxes=rng.randrange(15),
                   guns=rng.randrange(12),gun=rng.randint(1,6),oared=model>=18,
                   rudder=rng.randint(50,100),propulsion=rng.randint(40,100),
                   navigation_watch=pick([25,50,75,100]),navigation_level=rng.randrange(1,50),
                   navigation_skill=rng.randint(40,100))
            ships.append(s)
            ship(m,j,s)
        args=[i%8,rng.randrange(8),i//8%8,rng.randrange(8),rng.randrange(6)]
        b=call(p,m,[(0x266a0,[]),(0x520f4,args)])
        results["speed"].append([args,ships,[read(b,0x3f3c+j*30) for j in range(len(ships))],read(b,0xe006)])
    for i in range(1800):
        m=initial()
        warm=i//450%2
        put(m,0xa460,0xc515e if warm else 0xc5320)
        x,y=(i%30)*72+rng.randrange(72),(i%450//30)*72+rng.randrange(72)
        seed=rng.randrange(2**32)
        luck=90 if i<900 else 10
        figure=4 if i<900 else 0
        word(m,0x17d2,x)
        word(m,0x17d4,y)
        m[0x17]=255
        ship(m,0,dict(crew=20,figure=figure))
        m[0x691]=luck
        put(m,0xa950,seed)
        b=call(p,m,[(0x26ce4,[])])
        results["weather"].append([[x,y,4 if warm else 10,seed,luck,figure],
            [b[0x1a]&63,b[0x1b]&63,b[0x1c]&15,int.from_bytes(b[0xa950:0xa954],"big")]])
    for i in range(1200):
        m=initial()
        camped=i%2==1
        word(m,0x46e,0x800 if camped else 0)
        rates=dict(water=rng.randrange(1,11)*10,food=rng.randrange(1,11)*10)
        m[0x1775]=rates['water']
        m[0x1776]=rates['food']
        ships=[]
        for j in range([1,2,3,10][i//2%4]):
            s=dict(crew=pick([1,3,5,10,15,20,25,35,60,100,160,210]),morale=pick([100,86,50,30,21,20,19,10,0]),
                   food=pick([0,0,1,5,10,35,100,400]),water=pick([0,0,1,5,10,35,100,400]),leader=rng.randrange(30,100))
            ships.append(s)
            ship(m,j,s)
        b=call(p,m,[(0x307ec,[]),(0x308a6,[])])
        results["rations"].append([ships,rates,camped,[[read(b,0x17fe+10*j),b[0x3f4e+30*j],
                    read(b,0x3f34+30*j),read(b,0x3f32+30*j)] for j in range(len(ships))]])
    # Port base prices (including specialties), before UI availability gates.
    raw=DEFAULT_ROM.read_bytes()
    results.update(prices=[],bids=[])
    for port in range(100):
        town=0xd7244+port*0x26
        region=0xd96a2+128*raw[town+33]
        special=raw[town+26]
        base=read(raw,town+24)
        for good in range(46):
            rate=rng.randint(50,150)
            m=market(region,special,base,rate,False)
            b=call(p,m,[(0x3ecb6,[good])])
            results["prices"].append([port,good,False,False,rate,read(b,0xe006)])
        for slot in range(10):
            good=raw[region+110+slot] if slot<9 else special
            if good==255: continue
            for exempt in (False,True):
                rate=rng.randint(50,139 if good==special else 150)
                m=market(region,special,base,rate,exempt)
                b=call(p,m,[(0x3deda,[slot])])
                price=read(b,0xe006)
                results["prices"].append([port,good,True,exempt,rate,price])
    for price in [5,10,15,20,35,45,60,90,200,521,1200,1750]:
        for rank in range(10):
            for local in (True,False):
                for skills in [0,1,2]:
                    for bid in sorted(set([1,max(1,price//2),price-3,price-1,price])):
                        m=market(0xd96a2,16,price,100,True)
                        m[0x631]=rank
                        m[0x69f]=0 if local else 1
                        m[0x69e]=skills&1
                        m[0x1777]=1
                        m[0x6bc]=4
                        m[0x6be]=skills&2
                        put(m,0xe008,bid)
                        b=call(p,m,[(0x3e4bc,[9])])
                        results["bids"].append([price,bid,rank,local,skills,read(b,0xe00c),read(b,0xe00e)])
    results.update(repairs=[],investment=[],training=[],duels=[],discovery=[])
    for i in range(500):
        k=i%25
        rudder,prop=raw[0xda2b6+12*k+2:0xda2b6+12*k+4]
        hd,rd,pd=(0,0,0) if i<25 else (rng.randrange(26),rng.randint(0,rudder),rng.randint(0,prop))
        m=initial()
        ship(m,0,dict(crew=20,model=k,rudder=rudder-rd,propulsion=prop-pd))
        m[0x1800:0x1802]=bytes([27-hd,27])
        b=call(p,m,[(0x49a38,[])])
        results["repairs"].append([hd,rd,pd,read(b,0xe006)])
    for i in range(1400):
        nation=i%7
        commerce=rng.randint(50,1000)
        amount=rng.randint(1,50000)
        cuts=[0]+sorted(rng.choices(range(101),k=5))+[100]
        shares=[b-a for a,b in zip(cuts,cuts[1:])]
        if i%5==0: shares=[0,0,100,0,0,0]
        if i%5==1: shares=[0]*6
        m=initial()
        put(m,0x8cb8,0xff5000)
        word(m,0x5000,commerce)
        m[0x69f]=nation
        m[0x5008:0x500e]=bytes(shares)
        b=call(p,m,[(0x3f1c6,[amount])])
        results["investment"].append([commerce,nation,amount,shares,list(b[0x5008:0x500e])])
    for i in range(500):
        days=rng.randint(1,200)
        seed=rng.getrandbits(32)
        m=initial()
        put(m,0xa950,seed)
        m[0x1774]=days
        roster=[]
        for idx in range(6):
            off=0x680+idx*32
            level=rng.choice([1,4,18,99,100,rng.randint(1,100)])
            xp=rng.randrange(30*min(18,level)**2) if i<450 else rng.randrange(65536)
            stats=[rng.randint(45,100) for _ in range(4)]
            roster.append([level,xp,stats])
            m[off+18]=level
            word(m,off+20,xp)
            m[off+10:off+14]=bytes(stats)
            if idx:
                m[0x1777+idx-1]=idx
                m[off+28]=idx
        b=call(p,m,[(0x52bfa,[])])
        after=[[b[o+18],read(b,o+20),list(b[o+10:o+14])] for o in range(0x680,0x740,32)]
        results['training'].append([days,seed,roster,after,int.from_bytes(b[0xa950:0xa954],'big')])
    for i in range(1260):
        m=initial()
        put(m,0x7124,0xff0680)
        put(m,0x8ff4,0xff06a0)
        seed=rng.getrandbits(32)
        put(m,0xa950,seed)
        atk=[rng.randint(20,100),rng.randint(1,100),i%7,rng.randint(0,80)]
        defense=[rng.randint(20,100),rng.randint(1,100),rng.randint(0,80)]
        m[0x68f],m[0x693],m[0xa52a]=atk[:3]
        m[0x6af],m[0x6b3]=defense[:2]
        word(m,0xa52c,atk[3])
        word(m,0xa536,defense[2])
        m[0xa4c0]=i%3
        m[0x8bd3]=i//3%3
        av,dv=rng.randrange(9),rng.randrange(9)
        word(m,0xa9de,av)
        word(m,0xa910,dv)
        b=call(p,m,[(0x241cc,[])])
        results['duels'].append([seed,atk,defense,[i%3,av],[i//3%3,dv],read(b,0xe006),int.from_bytes(b[0xa950:0xa954],"big")])
    for i in range(1000):
        m=initial()
        luck,intuition,hospitality=rng.randrange(101),rng.randrange(101),rng.randrange(512)
        importance=(luck*3//20+intuition*7//20+hospitality+(i%5-2))%256
        m[0x691],m[0x68d],m[0xa919],m[0x5005]=luck,intuition,hospitality&255,importance
        b=call(p,m,[(0x54a30,[])])
        results['discovery'].append([luck,intuition,hospitality,importance,read(b,0xe006)])
    results.update(orders=[],hazards=[])
    for k in range(25):
        for grade in ([6] if k==22 else range(5)):
            for industry in [50,499,500,699,700,899,900,1000]:
                m=initial()
                put(m,0x8cb8,0xff5000)
                word(m,0x5004,industry)
                put(m,0xe100,0xda2b6+12*k)
                m[0xe104]=grade
                b=call(p,m,[(0x493ae,[])])
                results["orders"].append([k,grade,industry,10*read(b,0xe00c),b[0x5102],b[0x5023]])
    for i in range(1800):
        m=initial()
        kind=i%3+1
        flags=[0x40,0x80,0,0,0,0][i//3%6]
        sector=0 if i%7==0 else [163,229,33][kind-1]
        x,y=sector%30*72,sector//30*72
        word(m,0x17d2,x)
        word(m,0x17d4,y)
        m[0x17]=255
        m[0x1a]=11
        m[0x1c]=kind|flags
        seed=rng.getrandbits(32)
        put(m,0xa950,seed)
        level,skill=rng.randint(1,100),rng.randint(30,100)
        strong=i%2==0
        camp=i%11==0
        if camp: word(m,0x46e,0x800)
        ship(m,0,dict(crew=20,model=5,navigation_level=level,navigation_skill=skill))
        if strong: m[0x4513]|=64
        m[0x1800:0x1802]=bytes([90,90])
        m[0x691]=40
        b=call(p,m,[(0x26ce4,[])])
        results["hazards"].append([[kind,flags,x,y,seed,level,skill,strong,camp],
             [b[0x1a]&63,b[0x1b]&63,b[0x1c]&15,int.from_bytes(b[0xa950:0xa954],"big"),90-b[0x1800]]])
    # Hold the ship and wind fixed; only the quantity of freight changes.
    for boxes in (0,6,16,40,76,80):
        m=initial()
        s=dict(crew=20,model=5,boxes=boxes,water=0,food=0,ammo=0,material=0,guns=0,gun=0,
               navigation_watch=50,navigation_level=1,navigation_skill=75)
        ship(m,0,s)
        args=[0,1,3,0,0]
        b=call(p,m,[(0x266a0,[]),(0x520f4,args)])
        results['speed'].append([args,[s],[read(b,0x3f3c)],read(b,0xe006)])
    results['dial']=[]
    for movement in range(61):
        for state in (0,0x800,0x1000):
            m=initial()
            m[0x17]=255
            word(m,0x7436,1)
            word(m,0x46e,state)
            m[0xa48c]=movement
            word(m,0xa934,0xffff)
            b=call(p,m,[(0xd5d6,[])])
            results['dial'].append([movement,state,read(b,0xa934)])
    # Extra samples inside the fog belt (the uniform grid seldom sees fog).
    for seed in range(600):
        m=initial()
        word(m,0x17d2,216)
        word(m,0x17d4,72)
        m[0x17]=255
        ship(m,0,dict(crew=20))
        m[0x691]=20
        put(m,0xa950,seed)
        b=call(p,m,[(0x26ce4,[])])
        results["weather"].append([[216,72,4,seed,20,0],
            [b[0x1a]&63,b[0x1b]&63,b[0x1c]&15,int.from_bytes(b[0xa950:0xa954],"big")]])
    results["checkout"]=[]
    for port in range(100):
        town=0xd7244+port*0x26
        region=0xd96a2+128*raw[town+33]
        special=raw[town+26]
        base=read(raw,town+24)
        for buy in (True,False):
            for slot in range(10):
                good=(raw[region+110+slot] if slot<9 else special) if buy else rng.randrange(46)
                if good==255: continue
                quantity=rng.randint(1,50)
                commerce=1000 if buy else rng.randint(50,1000)
                rate=rng.randint(50,139 if buy and good==special else 150)
                cash=5000000 if buy or slot%3 else 599999990
                m=market(region,special,base,rate,False)
                word(m,0x5000,commerce)
                put(m,0x678,cash)
                m[0x3f48]=good
                word(m,0x3f3e,0 if buy else quantity)
                put(m,0xe100,quantity)
                if buy:
                    unit=read(call(p,m,[(0x3deda,[slot])]),0xe006)
                    word(m,0xe104,unit)
                    m[0xe106]=good
                b=call(p,m,[(0x3e3bc if buy else 0x3f03e,[])])
                results["checkout"].append([[port,good,buy,commerce,rate,cash,quantity],
                    [int.from_bytes(b[0x678:0x67c],"big"),read(b,0x3f3e),list(b[0x500e:0x5018])]])
    results.update(months=[],battle_growth=[])
    for i in range(12):
        m=initial()
        seed=rng.getrandbits(32)
        put(m,0xa950,seed)
        rows=[]
        for j in range(100):
            off=0x4d2e+38*j
            values=[rng.randint(1,1000),rng.randint(0,50000),rng.randint(1,1000),rng.randint(0,50000)]
            if j<5: values=[995,[0,299,300,301,50000][j],1000,50000]
            for k,val in enumerate(values): word(m,off+2*k,val)
            rates=[rng.randint(0,100) for _ in range(10)] if j else [0,1,48,49,50,51,52,53,99,100]
            m[off+14:off+24]=bytes(rates)
            rows.append([values,rates])
        b=call(p,m,[(0x2eb64,[])])
        after=[[[read(b,o+2*k) for k in range(4)],list(b[o+14:o+24])] for o in range(0x4d2e,0x4d2e+3800,38)]
        results['months'].append([seed,rows,after,int.from_bytes(b[0xa950:0xa954],"big")])
    for i in range(800):
        m=initial()
        seed=rng.getrandbits(32)
        put(m,0xa950,seed)
        level=rng.choice([1,2,7,10,18,99,100,rng.randint(1,100)])
        xp=rng.randrange(30*min(18,level)**2)
        stats=[rng.randint(60,100) for _ in range(6)]
        events=[rng.choice([20,20*rng.randint(1,100)]) for k in range(1+i%9)]
        m[0x68a:0x690]=bytes(stats)
        m[0x693]=level
        word(m,0x696,xp)
        b=call(p,m,[(0x1ef46,[0xff0680,n]) for n in events])
        results["battle_growth"].append([[level,xp,stats,events,seed],
            [b[0x693],read(b,0x696),list(b[0x68a:0x690]),int.from_bytes(b[0xa950:0xa954],"big")]])
    return results

if __name__=='__main__':
    with closing(runner()) as core:
        core.run(2)
        data=vectors(core)
    Path(sys.argv[1]).write_text(json.dumps(data,separators=(',',':')),encoding='utf8')
    print({k:len(v) for k,v in data.items()},flush=True)
