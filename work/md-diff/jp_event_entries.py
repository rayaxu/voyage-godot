"""Controlled entries for the JP interpreter. Supply the private probe folder as argv[1]."""
from pathlib import Path
import sys,json,struct,zlib,bisect
base=Path(sys.argv[1])
sys.path.insert(0,str(base.resolve()))
from play import Player,rom_for
from ration_rom_probe import ProvisionProbe
from joao_identity_probe import enter,set_clock
from joao_massawa_probe import story,write_story
from ali_economy_research import reg
p=Player(rom_for('jp'))
q=ProvisionProbe(p)
rom=p.rom.raw[:2097152]
assert zlib.crc32(rom)==0xe040f0da
tables=struct.unpack_from(">21I",rom,0x116ef4)
def observe(name,length=40):
    period=48 if "--ernst" in sys.argv else 72
    prev=None
    messages=[]
    initial=story(q)
    cash=lambda:(q.word(0x678).value<<16)+q.word(0x67a).value
    history=[[0,cash()]]
    for frame in range(length*period):
        lead = 500 if any(flag in sys.argv for flag in ("--early","--lisbon","--manor","--reward","--otto","--joint")) else 0
        if frame:p.run(1,*(('md_c',) if frame>=lead and 4<=(frame-lead)%period<8 else ()))
        if cash()!=history[-1][1]:history.append([frame,cash()])
        pc=q.word(0x8fb0).value*65536+q.word(0x8fb2).value
        if pc==prev:continue
        previous_pc=prev
        prev=pc
        # Some short messages finish in the same frame as the following C7.
        # Require the observed transition from that C8 itself, not just its bytes.
        if (previous_pc==pc-4 and tables[1]<=pc-4<tables[7] and
                rom[pc-4]==0xc8 and rom[pc-1]==0xc7):
            pc-=1
        if not tables[1]<=pc-3<tables[7] or rom[pc-3]!=0xc8: continue
        ix=bisect.bisect_right(tables[:7],pc-3)-1
        msg=int.from_bytes(rom[pc-2:pc],"big")
        if tables[ix+7]+2*msg>=tables[ix+8]: continue
        offset=tables[14+ix]+struct.unpack_from("<H",rom,tables[ix+7]+msg*2)[0]
        messages.append([name,"entry",frame,*story(q)[:2],ix-1,pc-3,msg,offset])
    for obj in messages:f.write(json.dumps(obj)+'\n')
    f.flush()
    with Path(sys.argv[2]).with_suffix(".phases").open("a",encoding="utf8") as phases:phases.write(json.dumps([name,initial,story(q),len(messages)]+([history] if "--joint" in sys.argv or "--reward" in sys.argv or "--otto" in sys.argv else []))+"\n")
    print(name,initial,story(q),len(messages),flush=True)

def visit(name,path,port,slot,phase=None,fame=None,cash=None,quote=None):
    p.restore(base/(path+'.state'))
    if phase:write_story(q,phase)
    if name.startswith("ernst"):
        q.word(0x652).value=fame
        q.word(0x8cc8).value=q.word(0x8cca).value=0
    elif fame!=None:q.word(0x660).value=fame
    if cash!=None:
        q.word(0x678).value=cash>>16
        q.word(0x67a).value=cash&65535
    if quote:reg(q,0x15).value=quote
    if "--ernst" in sys.argv:
        q.word(0x8cca).value=seed
        q.word(0xa950).value=0
        q.word(0xa952).value=seed
        set_clock(q,seed)
    else:set_clock(q,24)
    enter(q,port,slot)
    observe(name,21 if "--ernst" in sys.argv else (38 if "--manor" in sys.argv else 68))
try:
 with Path(sys.argv[2]).open("w",encoding="utf8") as f:
    Path(sys.argv[2]).with_suffix(".phases").write_text("")
    if any(flag in sys.argv for flag in ("--early","--lisbon","--manor","--reward","--otto","--joint")):
        # Capture the first message too. Retain the door input and 500 idle
        # frames from enter(), but sample the VM during the entry animation.
        original_enter=enter
        def enter(probe,port,slot):
            run=p.run
            def door(count,*buttons):
                if count==500 and not buttons:
                    return
                return run(count,*buttons)
            p.run=door
            try:original_enter(probe,port,slot)
            finally:p.run=run
        if "--joint" in sys.argv:
            p.restore(base/'otto-research/opening.state')
            p.run(8,'left');p.run(12);p.run(24,'up')
            observe("otto-audience",96)
            p.restore(base/"otto-research/pier-with-ship.state")
            set_clock(q,24)
            enter(q,29,1)
            observe("otto-matthew",115)
            visit("ernst-door-94-3-0","ernst-evidence/ernst-town-94",94,3,(4,3,0),40000)
            visit("ali-door-5020000","ali-research/town-13",13,8,(5,2,3),None,5020000,502)
            visit("otto-27-1-5","otto-research/town-27",27,1,(5,1,0))
            visit("otto-1-3-1","otto-research/town-1",1,3,(1,0,0))
            visit("ernst-94-3-0","ernst-evidence/ernst-town-94",94,3,(4,3,0),40000)
            visit("pietro-42-1-10000-0-0","pietro-research/town-42",42,1,(1,0,0),0,10000)
            for amount in (3500,20000,99999999,5019999,5020000):
                funds=amount in [5019999,5020000]
                visit(f"ali-{amount}","ali-research/town-13",13,8,(5,2,3 if funds else 1),None,amount,502 if funds else None)
            for slot in [1,2,3,8]:
                for cash in (0,9999,10000,19999,20000):
                    visit(f"debt-{slot}-{cash}","ali-opening-qa/ali-return-town",2,slot,(1,0,0),None,cash)
            for key in ["inn-optional-0","inn-optional-5","inn-optional-6","inn-optional-7","pietro-offer-0"]+[f"pietro-offer-{i}" for i in range(17,21)]:
                p.restore(base/("ali-opening-qa/"+key+".state"))
                observe(key,44)
            sys.exit(0)
        if "--otto" in sys.argv:
            import ctypes
            for phase,port,slot,values in [
                ((2,0,0),29,1,[4999,5000]),
                ((2,1,0),27,3,[5000]),
                ((2,1,0),27,0,[5000]),
                ((3,0,0),29,1,[14999,15000]),
                ((3,0,0),27,3,[19999,20000]),
                ((4,0,0),27,3,[29999,30000]),
                ((4,1,0),29,5,[30000]),
                ((4,1,1),29,6,[30000])]:
                for fame in values:
                    for amount in ([9999,10000] if fame==15000 else [12000]):
                        p.restore(base/f"otto-research/town-{port}.state")
                        write_story(q,phase)
                        q.word(0x642).value=fame
                        q.word(0x644).value=45000
                        q.word(0x678).value=0
                        q.word(0x67a).value=amount
                        status=ctypes.c_uint8.from_address(q.ram+0x6de)
                        status.value=(status.value&0xf0)|3
                        set_clock(q,24)
                        enter(q,port,slot)
                        observe(f"otto-{phase[0]}-{phase[1]}-{port}-{slot}-{fame}-{amount}",73)
            for tick in [24,27,28,30,31,32,34]:
                p.restore(base/"otto-research/catalina-market.state")
                regs=ctypes.string_at(q.ram+0x48,4*32)
                phase=story(q)
                p.restore(base/"otto-research/town-27.state")
                ctypes.memmove(q.ram+0x48,regs,len(regs))
                write_story(q,phase)
                set_clock(q,tick)
                enter(q,27,1)
                observe(f"meeting-{tick}",65)
            sys.exit(0)
        if "--manor" in sys.argv:
            for stage in range(15):
                phase=(3,stage,int(stage>=7))
                visit(f"home-{stage}","massawa-evidence/post-catalina-town-0",0,7,phase)
            for stage in [7,8,9,10,11,12,13]:
                for slot in [1,3,7]:
                    visit(f"massawa-{stage}-{slot}","massawa-evidence/post-catalina-town-74",74,slot,(3,stage,1))
            sys.exit(0)
        if "--reward" in sys.argv:
            for start in (4500,99999500):
                p.restore(base/'massawa-evidence/post-catalina-town-0.state')
                write_story(q,(3,13,0))
                q.word(0x678).value=start>>16
                q.word(0x67a).value=start&65535
                set_clock(q,24)
                for visit_no in [1,2]:
                    enter(q,0,7)
                    observe(f"hidden-{start}-{visit_no}",18)
            for stage in [8,9,10,11,12,13,14]:
                visit(f"home-{stage}-plain","massawa-evidence/post-catalina-town-0",0,7,(3,stage,0))
            sys.exit(0)
        if "--lisbon" in sys.argv:
            for phase in [(3,5,0),(3,6,0),(3,7,0),(4,0,0),(4,1,0)]:
                source="massawa-evidence/post-catalina-town-0" if phase[0]==3 else "nagasaki-evidence/port-0-after-request"
                for slot in ([7] if phase[0]==3 else [1,5,7]):
                    visit(f"joao-home-{phase[0]}-{phase[1]}-{slot}",source,0,slot,phase)
            sys.exit(0)
        for port,slot,phase in [(93,3,(4,1,1)),(94,3,(4,1,1)),(94,3,(4,3,0)),(94,3,(4,3,1))] + [(port,3,(4,2,flag)) for port in (53,93,94,97,99) for flag in (0,1)]:
            visit(f"ernst-door-{port}-{phase[1]}-{phase[2]}",f"ernst-evidence/ernst-town-{port}",port,slot,phase,40000)
        for amount in [5019999,5020000]:
            visit(f"ali-door-{amount}","ali-research/town-13",13,8,(5,2,3),None,amount,502)
        sys.exit(0)
    if "--more" in sys.argv:
        for port,slot,phase in [(57,1,(2,6,64)),(76,1,(2,7,64)),(0,1,(2,7,64)),(76,1,(2,8,64)),(2,1,(2,9,64)),(2,4,(2,9,66)),
                                (57,3,(3,0,0)),(57,3,(3,1,0)),(74,1,(3,2,0)),(74,10,(3,3,0)),(74,7,(3,4,0)),(74,7,(3,5,0)),(0,7,(3,6,0))]:
            visit(f"joao-{port}-{slot}-{phase[0]}-{phase[1]}",f"massawa-evidence/post-catalina-town-{port}",port,slot,phase)
        from joao_nagasaki_probe import move_inside,ADVENTURE_FAME,PIRACY_FAME,FIXTURE
        for amount,piracy,slot in [(29999,0,1),(30000,0,0),(30000,0,3),(30000,30001,1),(30000,0,1)]:
            p.restore(FIXTURE)
            move_inside(q,8,11)
            p.run(45,"down")
            p.run(300)
            q.word(ADVENTURE_FAME).value=amount
            q.word(PIRACY_FAME).value=piracy
            set_clock(q,24)
            enter(q,74,slot)
            observe(f"joao-request-{amount}-{piracy}-{slot}",25)
        for port in (0,93,94,95,96):
            visit(f"joao-nagasaki-{port}",f"nagasaki-evidence/port-{port}-after-request",port,1,(4,0,0))
        for port,slot,phase in [(27,3,(2,1,0)),(27,0,(2,1,0)),(27,1,(5,1,0)),(1,1,(1,0,0)),(1,3,(1,0,0))]:
            visit(f"otto-{port}-{slot}-{phase[0]}",f"otto-research/town-{port}",port,slot,phase)
        for port,slot,phase in [(93,3,(4,1,1)),(94,3,(4,3,0)),(94,3,(4,3,1))]:
            visit(f"ernst-{port}-{slot}-{phase[2]}",f"ernst-evidence/ernst-town-{port}",port,slot,phase,40000)
        sys.exit(0)
    if "--ernst" in sys.argv:
        for seed in range(16,32):
            for chapter,fame in [(2,5000),(3,20000),(4,40000)]:
                visit(f"ernst-{chapter}-{seed}-{fame}","ernst-evidence/ernst-town-53",53,3,(chapter,0,0),fame)
        sys.exit(0)
    p.restore(base/'otto-research/opening.state')
    p.run(8,'left');p.run(12);p.run(24,'up');p.run(250)
    observe("otto-audience",65)
    for name,source,slot in [('yard','audience',2),('matthew','pier-with-ship',1)]:
        visit("otto-"+name,"otto-research/"+source,29,slot)
    visit("otto-home","otto-research/town-29",29,5,(5,4,0))
    for port,slot,phase,cash,fame in [(42,1,(1,0,0),9999,0),(42,1,(1,0,0),10000,0),(53,3,(3,0,0),10000,39999),(53,3,(3,0,0),10000,40000),(98,3,(3,1,0),10000,40000),(99,3,(3,1,1),10000,40000),(99,3,(3,1,0),10000,40000),(0,7,(3,3,0),10000,40000)]:
        visit(f"pietro-{port}-{slot}-{cash}-{fame}-{phase[2]}",f"pietro-research/town-{port}",port,slot,phase,fame,cash)
    for port,phase,fame,slot in [(53,(2,0,0),4999,3),(53,(2,0,0),5000,3),(53,(3,0,0),19999,3),(53,(3,0,0),20000,3),(53,(4,0,0),39999,3),(53,(4,0,0),40000,3),(94,(4,1,1),40000,3),(99,(4,2,0),40000,3),(99,(4,2,1),40000,1),(97,(4,4,0),40000,7)]:
        visit(f"ernst-{port}-{slot}-{fame}",f"ernst-evidence/ernst-town-{port}",port,slot,phase,fame)
    for amount in (3500,20000,99999999,5019999,5020000):
        funds=amount in [5019999,5020000]
        visit(f"ali-{amount}","ali-research/town-13",13,8,(5,2,3 if funds else 1),None,amount,502 if funds else None)
    visit("ali-return","ali-opening-qa/ali-return-town",2,1,(5,3,0),None,5020000,502)
finally:p.close()
