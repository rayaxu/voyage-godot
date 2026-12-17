"""Fresh JP boots. Record real pad input, VM observations and hashes, never write RAM."""
from jp_frame_trace import RomPlayer,DEFAULT_ROM,ROM_CRC32,rb,rw
from pathlib import Path
from contextlib import closing
from hashlib import sha256
from collections import deque
import json,sys,zlib,struct,bisect

HEROES=['joao','catalina','otto','ernst','pietro','ali']
ROOT=Path(__file__).resolve().parents[2]
class Pad:
    def __init__(self,p,raw,hero,folder):
        self.p=p
        self.raw=raw
        self.tables=struct.unpack_from(">21I",raw,0x116ef4)
        self.prev=None
        self.hero=hero
        self.folder=folder
        self.events=[]
        self.inputs=[]
        self.steps=[]
        self.frame=0

    def position(self):
        return (rw(self.p,30)+rw(self.p,34),rw(self.p,32)+rw(self.p,36))

    def facts(self):
        p=self.p
        return dict(frame=self.frame,port=rb(p,23),xy=self.position(),inside=rw(p,0x8d7a),
                    phase=[rb(p,62),rb(p,63),rb(p,64)],cash=(rw(p,0x678)<<16)+rw(p,0x67a))

    def run(self,count,*buttons):
        p=self.p
        self.inputs.append([self.frame,count,*buttons])
        for _ in range(count):
            p.run(1,*buttons)
            self.frame+=1
            pc=(rw(p,0x8fb0)<<16)+rw(p,0x8fb2)
            if self.prev==pc:continue
            old,self.prev=self.prev,pc
            r=self.raw
            t=self.tables
            if old==pc-4 and t[1]<=pc-4<t[7] and r[pc-4]==0xc8 and r[pc-1]==0xc7:pc-=1
            i=pc-3
            if not t[1]<=i<t[7] or r[i]!=0xc8:continue
            ix=bisect.bisect_right(t[:7],i)-1
            msg=int.from_bytes(r[i+1:i+3],'big')
            if t[ix+7]+2*msg>=t[ix+8]:continue
            off=t[ix+14]+struct.unpack_from('<H',r,t[ix+7]+2*msg)[0]
            self.events.append([self.hero,"boot",self.frame,rb(p,62),rb(p,63),ix-1,i,msg,off])

    def mark(self,label):
        snap=self.p.checkpoint()
        row=dict(self.facts(),label=label,messages=len(self.events),sha256=sha256(snap).hexdigest())
        self.steps.append(row)
        (self.folder/'last.state').write_bytes(snap)
        (self.folder/'input.json').write_text(json.dumps(self.inputs),encoding='utf8')
        (self.folder/'checks.json').write_text(json.dumps(self.steps,indent=1),encoding='utf8')
        (self.folder/'jp.jsonl').write_text(''.join(json.dumps(z)+'\n' for z in self.events),encoding='utf8')
        print(self.hero,label,row['frame'],row['phase'],row['xy'],row['port'],row['messages'],flush=True)

    def confirm(self,n,pause=180):
        for _ in range(n):
            self.run(4,'md_c')
            self.run(pause+75)

    def boot(self):
        ix=HEROES.index(self.hero)
        self.run(2750)
        for button in ['start','md_c']+['down']*(ix//3)+['right']*(ix%3)+['md_c','md_c','right','md_c','md_c','md_c']:
            self.run(4,button)
            self.run(160)
        self.mark('name')

    def walk(self,target,streets):
        for _ in range(110):
            here=self.position()
            if here==target:return
            q=deque([(here,None)])
            seen={here}
            while q:
                (x,y),first=q.popleft()
                if (x,y)==target:break
                for key,dx,dy in [('up',0,-1),('down',0,1),('left',-1,0),('right',1,0)]:
                    cell=(x+dx,y+dy)
                    if cell not in seen and 0<=cell[0]<len(streets[0]) and 0<=cell[1]<len(streets) and streets[cell[1]][cell[0]]==".":
                        q.append((cell,first or key));seen.add(cell)
            else:raise ValueError((here,target))
            self.run(8,first);self.run(25)
        raise RuntimeError((self.position(),target))

    def resume(self,base):
        if base.name!=self.hero:raise ValueError('wrong hero')
        self.steps=json.loads((base/'checks.json').read_text())
        self.inputs=json.loads((base/'input.json').read_text())
        self.events=[json.loads(s) for s in (base/'jp.jsonl').read_text().splitlines()]
        snap=(base/'last.state').read_bytes()
        assert sha256(snap).hexdigest()==self.steps[-1]['sha256']
        self.p.run(2)
        self.p.rewind(snap)
        self.frame=self.steps[-1]['frame']
        self.prev=rw(self.p,0x8fb0)*65536+rw(self.p,0x8fb2)
        assert all(self.steps[-1][k]==v for k,v in self.facts().items() if k!='xy')
        assert tuple(self.steps[-1]['xy'])==self.position()

    def door(self,slot):
        port=self.facts()['port']
        tag={0:'lisbon',2:'istanbul',1:'seville'}.get(port,'port_%02d'%port)
        assert not rw(self.p,0x8d7a)
        data=ROOT/'voyage-catalog/data'
        def get(name):return json.loads((data/(tag+'_'+name+'.json')).read_text('utf-8-sig'))
        # Cartridge exterior door table, not the port UI's shortcut list.
        if not 0<=slot<12 or not 0<=port<100:raise ValueError((slot,port))
        x,y=struct.unpack_from('BB',self.raw,0x90f4c+24*port+2*slot)
        if x==255 or y==255:raise ValueError(("missing facility",port,slot))
        target=(x,y+1)
        self.walk(target,get('streets'))
        self.run(8,'up');self.run(190)
        assert rw(self.p,0x8d7a), (target,self.position())

    def drive(self,commands):
        for command in commands:
            key,_,count=command.partition(':')
            if key=='door':self.door(int(count))
            elif key=='talk':self.confirm(int(count),60)
            elif key=='wait':self.run(int(count))
            elif key=='mark':self.mark(count)
            else:self.run(int(count),*key.split('+'))
        self.mark('stop')

    def seville(self):
        streets=json.loads((ROOT/'voyage-catalog/data/seville_streets.json').read_text('utf-8-sig'))
        self.confirm(16)
        self.mark('street')
        for point,label,n in [((27,5),'command',25),((6,19),'tavern',38),((27,5),'return',28),((6,19),'sailors',24),((13,23),'berth',18)]:
            self.walk(point,streets);self.run(8,'up');self.run(180)
            if label=='command':
                self.confirm(2);self.run(95,'up');self.run(200)
            if label=='berth':
                for reps in [4,5]:
                    self.confirm(reps,200);self.run(95,'up');self.run(120)
            self.confirm(n,200 if label=='berth' else 180)
            self.mark(label)
        self.run(80,'up');self.run(180);self.confirm(3,275)
        self.mark("sea")
        self.run(500)
        for _ in range(36):
            if self.facts()['phase']==[1,0,0]:break
            self.confirm(1,185)
        self.mark("briefing")
        self.confirm(2,280);self.run(1400);self.confirm(1,280)
        self.mark("lisbon")
        assert self.facts()['port']==0 and self.facts()['phase']==[1,0,0]

def record(hero,folder,base=None,commands=None):
    folder.mkdir(parents=True,exist_ok=False)
    raw=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw)==ROM_CRC32==0xe040f0da
    with closing(RomPlayer(DEFAULT_ROM,raw)) as p:
        q=Pad(p,raw,hero,folder)
        if base:
            q.resume(base)
            q.drive(commands)
        elif hero=='catalina':
            q.boot()
            q.seville()
        else:
            q.boot()
            if hero=='otto':
                q.run(8,'left');q.run(12);q.run(24,'up')
            q.confirm(42,105)
            q.mark("first-stop")
        p.capture=True;p.run(1);p.capture=False
        p.screen.save(folder/'last.png')

if __name__=='__main__':
    record(sys.argv[1],Path(sys.argv[2]),Path(sys.argv[3]) if len(sys.argv)>3 else None,sys.argv[4:])
