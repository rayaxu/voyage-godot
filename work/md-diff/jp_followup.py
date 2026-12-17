"""Run against a temporary copy of the same JP dump as jp_rule_oracle.py."""
from jp_rule_oracle import initial, word, read, put, call, ship, runner
from contextlib import closing
from pathlib import Path
import random, json, sys
# Enter the payment code with a selected record, skipping only selection and message display.
# $21F7A: replace victory message with register setup, branch into native
# code at $21F96 (withdrawal) / $21F98 (victory). Stub the diplomatic class
# input at $20ED2, keep the multipliers, stat reads and fame cap untouched.
PATCHES={0x4c3d6:"33c3 00ff5220 4cdf 3c0c 4e75",
         0x21f7a:"48e7 303c 4bf9 00ff8ae0 7400 7603 4a39 00ff5200 6600 0006 6000 0004",0x20ed2:"7000 1039 00ff5201 4e75",0x22050:"4cdf 3c0c 4e75",
         0x4c43c:"48e7 303c 45f9 00ff5c1e 4ef9 0004c45c",0x4c4b0:"4fef ffe0 6000 005a",
         0x22424:"4cdf 3c1c 4e75"} # return after awards, before post-battle dialogue

def combat(m,side,ships):
    start=0x7458+14*side
    addr=0x7600+0x200*side
    put(m,start,0xff0000+addr)
    put(m,start+8,0xff17d2+0x200*side)
    for i,s in enumerate(ships):
        x,y,face,mode,momentum,ammo,reach,threat,crew,hull,cap,level,skill,rudder,speed=s
        ix=side*10+i
        a=addr+i*32
        o=0x680+ix*32
        b=0x1800+ix*10
        put(m,a,0xff0000+o)
        put(m,a+4,0xff0000+b)
        word(m,a+8,x+32*y)
        if i+1<len(ships):put(m,a+14,0xff0000+a+32)
        m[a+18:a+22]=bytes([face,momentum,mode,side*16+i])
        word(m,a+22,ammo)
        m[a+24:a+31]=bytes([0]+[threat]*4+[reach,threat])
        m[o+11],m[o+18]=skill,level
        word(m,b,crew)
        m[b+2:b+8]=bytes([hull,100,rudder,speed,12,ix])
        word(m,0x450e+ix*12+8,cap)
        m[0xd930+x+32*y]=0x20+ix
def arena(own,foes,index,wind,force):
    m=initial()
    combat(m,0,foes)
    combat(m,1,own)
    put(m,0x7420,0xff7466)
    put(m,0xa9c4,0xff7800+32*index)
    m[0xa875]=force
    for i,n in enumerate((1,2,3,4,3,2)):m[0xa928+(wind+i)%6]=n
    return m

def cases(p):
    rng=random.Random(0x144f0)
    n=rng.randint
    out=dict(order=[],target=[],plan=[],result=[],bonus=[])
    for i in range(420):
        m=initial()
        ship(m,0,dict(crew=20))
        put(m,0x7804,0xff17fe)
        put(m,0x7800,0xff0680)
        seed=rng.getrandbits(32)
        put(m,0xa950,seed)
        courage,group,ammo,sail=n(0,100),n(0,119),n(0,1),n(0,1)
        m[0x68e]=courage
        m[0x69a]=group
        m[0x4513]=sail*16
        word(m,0x7816,ammo)
        b=call(p,m,[(0x1fd00,[0xff7800])])
        out['order'].append([[seed,courage,group,ammo,sail],[b[0xe007],int.from_bytes(b[0xa950:0xa954],'big')]])
    for i in range(720):
        cells=rng.sample([(x,y) for y in range(7,17) for x in range(7,17)],10)
        def unit(xy):
            return list(xy)+[n(0,5),rng.choice([0,1,2,3,4,5,6,7,8,18,19]),n(0,100),n(0,5),n(2,5),n(1,55),
                n(1,100),n(1,100),100,n(1,28),n(40,100),n(40,100),n(40,100)]
        own=[unit(cells[0])]
        foes=[unit(c) for c in cells[1:2+i%8]]
        m=arena(own,foes,0,1,4)
        lock=i%len(foes) if i%3==0 else -1
        if lock>=0:
            m[0x7814]|=128
            put(m,0x780a,0xff7600+32*lock)
        b=call(p,m,[(0x1f732,[])])
        result=read(b,0xe006)
        out['target'].append([[own[0],foes,lock],[result,(read(b,0x7036)-0x7600)//32 if result else -1]])
        if i<360:
            if i%2: own.append(unit(cells[9]))
            ix=len(own)-1
            wind,force=n(0,5),n(1,8)
            m=arena(own,foes,ix,wind,force)
            b=call(p,m,[(0x1433c,[]),(0x1431c,[]),(0x1ee40,[])])
            route=[x for x in b[0xa490:0xa49a] if x<6]
            out['plan'].append([[own,foes,ix,wind,force],[read(b,0xa95c),route]])
        if i<256:
            left=i%8
            right=i//8%8
            m=arena(own,foes,0,1,4)
            for k,mask in enumerate((left,right)):
                if mask&1:word(m,0x1800+k*100,0)
                if mask&2:m[0x1802+k*100]=0
                if mask&4:m[0x7614+k*0x200]|=64
            player=i//64%2
            put(m,0x8ffc,0xff17d2+0x200*player)
            m[0x75d2]=1 if i>=128 else 0
            b=call(p,m,[(0x14486,[])])
            out["result"].append([[left,right,player,i>=128],[b[0x75d2]]])
    for i in range(200):
        m=initial()
        seed=rng.getrandbits(32)
        put(m,0xa950,seed)
        outcome=1+i%7
        power=n(1,2000)
        m[0x75d2]=outcome
        for k in range(10):m[0x3f4d+30*k]=255
        roster=[]
        for k in range(1+i%5):
            ship(m,k,dict(crew=20))
            a=0x680+32*k
            level=n(1,6)
            m[a+19]=level
            m[a+10:a+16]=bytes([65]*6)
            roster.append(level)
        b=call(p,m,[(0x22322,[power,0])])
        out["bonus"].append([[seed,outcome,power,roster],[[[b[o+19],read(b,o+22),list(b[o+10:o+16])] for o in range(0x680,0x680+len(roster)*32,32)],int.from_bytes(b[0xa950:0xa954],'big')]])
    out["motion"]=[]
    state=[1020,512,0,0]
    for i in range(4096):
        m=initial()
        course=i%8 if i<2048 else (i//64)%8
        raw=(i//8)%61 if i<2048 else n(1,60)
        if i<2048:
            state=[rng.choice([0,1,2157,2158,2159,1000]) if i%5==0 else 1000,512,n(0,59),n(0,59)]
        x,y,fx,fy=state
        word(m,0x17d2,x);word(m,0x17d4,y)
        m[0x17ea:0x17ec]=bytes([fx,fy])
        m[0xa48c]=raw
        word(m,0x478,(x-20)&65535);word(m,0x47a,y-20)
        mask=0
        if i<2048 and i%3:
            for bit in range(16):
                if bit in (5,6,9,10) or n(0,3):continue
                mask|=1<<bit
                m[0x9004+72*(19+bit//4)+19+bit%4]=128
        b=call(p,m,[(0x5256a,[course,0xff5200,0xff5202,0xff5204])])
        after=[read(b,0x17d2),read(b,0x17d4),b[0x17ea],b[0x17eb]]
        out["motion"].append([state+[course,raw,mask],after+[read(b,0xe006)]])
        state=after
    out["report"]=[]
    for rate in range(4):
        for imp in range(101):
            for cash,fame in ((1000,0),(599999220,49990)):
                m=initial()
                put(m,0x8bc4,0xff5300)
                m[0x5308]=rate
                m[0x5c23]=imp
                put(m,0x678,cash)
                m[0x67f]=0
                word(m,0x628,fame)
                b=call(p,m,[(0x4c43c,[])])
                out["report"].append([[rate,imp,cash,fame],[int.from_bytes(b[0x678:0x67c],'big'),read(b,0x628),b[0x5c24]]])
    out['fire']=[]
    out['board']=[]
    for i in range(1600):
        mode=i%2
        seed=rng.getrandbits(32)
        gap=n(2,5) if mode else 1
        positions=[(10,10),(10,10+gap)]
        m=arena([unit(positions[0])],[unit(positions[1])],0,0,6)
        put(m,0xa950,seed)
        pair=[]
        for k in (1,0):
            a=0x7600+512*k
            b=0x1800+100*k
            o=0x680+320*k
            hands,hp,limit,helm,speed,guns,troops=n(1,450),n(1,95),100,n(10,100),n(10,100),n(2,150),n(10,90)
            lv,lead,sword,gunner,power=n(1,70),n(30,100),n(30,100),n(0,1),rng.choice([4,10,14,20])
            word(m,b,hands)
            m[b+2:b+7]=bytes([hp,limit,helm,speed,guns])
            m[o+19],m[o+10],m[o+15],m[o+30]=lv,lead,sword,gunner*4
            rating=(sword//2+sword*lv//100)*(3 if k else 2)//3
            m[a+24:a+32]=bytes([0,10*power,9*power,8*power,7*power,5,rating,troops])
            pair.append([hands,hp,limit,helm,speed,guns,troops,lv,lead,sword,gunner,power])
        b=call(p,m,[(0x1f0b8 if mode else 0x1f49e,[0xff7600])])
        out['fire' if mode else 'board'].append([[seed,gap,pair],[read(b,0x1864),read(b,0x1800),*b[0x1802:0x1806],int.from_bytes(b[0xa950:0xa954],'big')]])
    out['reputation']=[]
    for i in range(1400):
        m=initial()
        flag,retreat,cl,level=i//2%7,i%2,i//14%7,n(1,100)
        before=rng.choice([0,49990,n(0,50000)])
        m[0x67f]=0
        m[0x693]=level
        m[0x69f]=flag
        put(m,0x8ae0,0xff0680)
        m[0x5200]=retreat
        m[0x5201]=cl
        word(m,0x626,before)
        b=call(p,m,[(0x21f7a,[])])
        out['reputation'].append([[flag,retreat,cl,level,before],[read(b,0x626)]])
    out['voyage']=[]
    m=initial()
    ship(m,0,dict(crew=20,water=58,food=58))
    m[23]=255
    word(m,0x17d2,1000);word(m,0x17d4,512)
    for i in range(2048):
        x,y=read(m,0x17d2),read(m,0x17d4)
        word(m,0x478,x-20);word(m,0x47a,y-20)
        m[0x17ec]=i//32%8
        m[26]=n(0,63);m[27]=n(0,63)
        mask=0
        for bit in range(16):
            land=(i%7==0 and bit not in (5,6,9,10) and n(0,3)==0)
            if land:mask|=1<<bit
            m[0x9004+72*(19+bit//4)+19+bit%4]=128 if land else 0
        values=[m[0x17ec],m[26],m[27],mask]
        b=call(p,m,[(0x266a0,[]),(0x52750,[])])
        out['voyage'].append([values,[read(b,0x17d2),read(b,0x17d4),b[0x17ea],b[0x17eb],b[0xa48c]]])
        m=bytearray(b)
    out['coast']=[]
    for i in range(1000):
        x,y=n(0,31),n(0,30)
        cells=[(x,y)]+rng.sample([(a,b) for a in range(max(0,x-6),min(x+7,32))
                 for b in range(max(0,y-6),min(31,y+7)) if (a,b)!=(x,y)],23)
        own=[unit(c) for c in cells[0:1+i%9]]
        foes=[unit(c) for c in cells[9:10+i%10]]
        for u in own+foes:
            u[7]=n(5,100)
        index=i%len(own)
        own[0][8:10]=[100,100]
        if i%4==0:own[0][8]=20
        wind,force=n(0,5),n(1,8)
        m=arena(own,foes,index,wind,force)
        walls=[a+32*b for a,b in cells[19:]]
        for k in walls:m[0xd930+k]=128
        b=call(p,m,[(0x13b52,[])])
        if read(b,0xe006)==0:m[0x7814+index*32]|=8
        b=call(p,m,[(0x1433c,[]),(0x1431c,[]),(0x1ee40,[])])
        # At a clear edge $13EAE sets the escape bit and leaves the last
        # destination word stale. Never interpret it as a route to cell zero.
        if b[0x7814+index*32]&64:
            out['coast'].append([[own,foes,index,wind,force,walls],[-1,[],0]])
            continue
        dest=read(b,0xa95c)
        route=[x for x in b[0xa490:0xa49a] if x<6]
        active=int(bool(b[0xb900+dest]&128))
        out['coast'].append([[own,foes,index,wind,force,walls],[dest,route,active]])
    # JP $1FEE8 fills five cells per battery and a contact coefficient.
    # Player escorts take the player branch even if the lead flag is clear.
    out['battery']=[]
    for own in range(2):
        for lead in range(2):
            for kind in range(8):
                for sword,level in [(30,1),(55,13),(90,40),(99,99),(100,100)]:
                    m=arena([[10,10,0,0,0,20,5,30,20,90,100,1,70,50,50]],[],0,0,6)
                    put(m,0x8ffc,0xff19d2 if own else 0xff17d2)
                    m[0x186c]=kind
                    m[0x7c0+15],m[0x7c0+19]=sword,level
                    b=call(p,m,[(0x1fee8,[0xff7466,0xff7800,lead])])
                    out['battery'].append([[own,lead,kind,sword,level],list(b[0x7818:0x781f])])
    # Read the native ordered report list before the menu consumes it.
    out['pending']=[]
    scans=random.Random(0x4c380)
    for row in range(128):
        flags=[(i+row*98)&255 if row<3 else scans.randrange(256) for i in range(98)]
        m=initial()
        for i,flag in enumerate(flags+[128,128]):m[0x5c24+8*i]=flag
        b=call(p,m,[(0x4c380,[])])
        count=read(b,0x5220)
        assert 0<=count<=98
        out['pending'].append([flags,[130+read(b,0xd2a0+i*2) for i in range(count)]])
    out['assist']=[]
    for roles in ([3],[4],[5],[6],[3,5],[3,4,5,6]):
        for commander in (0,10):
            for factor in range(7):
                m=initial()
                put(m,0x7800,0xff0680+commander*32)
                team=[]
                for i,post in enumerate([0]+roles):
                    rec=0x680+32*(i if i else commander)
                    if i:m[0x1776+i]=i
                    m[rec+28]=post
                    data=[scans.randint(20,100),scans.randint(20,100),scans.randint(1,80),scans.randint(0,1)*4]
                    team.append([post]+data)
                    for val,offset in zip(data,[10,15,19,30]):m[rec+offset]=val
                answers=[]
                for addr,args in [(0x1d710,[0xff7800,0]),(0x1d710,[0xff7800,5]),(0x1d7a0,[0xff7800]),(0x1d81a,[0xff7800])]:
                    b=call(p,m,[(addr,args)])
                    answers.append(b[0xe007])
                out['assist'].append([[commander,team],answers])
    return out

def battle_loot():
    # Skip message and ship selection after the actual inventory/cash writes.
    patches={0x1c45c:'4e75',0x71c2:'4e75',0x1c470:'4e75',0x21322:'4e75'}
    samples=[]
    with closing(runner(patches)) as p:
        p.run(2)
        for treasury in [*range(256),256,999,10000,32768,65535]:
            for n in range(4):
                m=initial()
                side=0x7458+14*(n%2)
                put(m,side+8,0xff17d2)
                enemy=0x7458+14*(1-n%2)
                put(m,enemy,0xff7600)
                put(m,enemy+8,0xff1862)
                word(m,0x1862+0x24,treasury)
                m[0x1862+0x1d]=9 if n!=2 else 255
                m[0x7615]=128 if n==1 else 0
                m[0x17b3:0x17c7]=bytes([3]*20)
                if n!=3:m[0x17b3+14]=255
                put(m,0x678,12345)
                b=call(p,m,[(0x2189c,[])])
                gain=int.from_bytes(b[0x678:0x67c],"big")-12345
                samples.append([[treasury,n],[gain,b[0x17b3+14]]])
    return samples

def weather_cadence():
    # $2852A uses the carried clock FF0016 as well as the current tick D2.
    # Keep its actual branch. Skip UI, load D2, observe the call and return.
    patches={0x284e2:'6000 003a',0x28520:'1439 00ffa95b 4e71 4e71',
             0x26ce4:'5239 00ff5220 4e75',0x28546:'4cdf 3c04 4e75'}
    samples=[]
    with closing(runner(patches)) as p:
        p.run(2)
        for carried in [0,1,8,16,24,28,39,47]:
            for tick in range(48):
                m=initial()
                m[22]=carried
                m[0xa95b]=tick
                m[0x5220]=0
                b=call(p,m,[(0x284c6,[])])
                samples.append([[carried,tick],[b[0x5220]]])
    return samples

if __name__=="__main__":
    with closing(runner(PATCHES)) as core:
        core.run(2)
        data=cases(core)
    data["cadence"]=weather_cadence()
    data["loot"]=battle_loot()
    Path(sys.argv[1]).write_text(json.dumps(data,separators=(',',':')),encoding='utf8')
    print({k:len(v) for k,v in data.items()},flush=True)
