"""Controller-only comparison. Both clients start with empty save data."""
from pathlib import Path
from contextlib import closing
import ctypes as ct
import json, sys, os, zlib, subprocess, hashlib, argparse, time
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0,str(HERE.parent/'asset-audit'))
from extract_md_rooms import RomPlayer, DEFAULT_ROM, ROM_CRC32, INSIDE, CLOCK, BUILDING
from play import BUTTONS

KEYS = {'j':'md_c','k':'md_b','start':'start', **{x:x for x in ['up','down','left','right']}}
def commands(path,hold):
    rows=[]
    labels=set()
    for line in path.read_text(encoding='utf8').splitlines():
        if not line.strip() or line.startswith('#'): continue
        label,entry,wait,*frames = line.split()
        if len(frames)>1 or (frames and not 1<=int(frames[0])<=3600): raise ValueError(line)
        side,_,key=entry.rpartition(':')
        if side not in ('md','gd','') or not label.isidentifier() or label in labels:
            raise ValueError(line)
        if not ((side=='md' and key in ('up+left','up+right','down+left','down+right')) or key in KEYS or key in ('right+j','left+j','up+j','down+j') or key=='-' or (key=='enter' and side=='gd')) or not 0<=int(wait)<=4000:
            raise ValueError(line)
        labels.add(label)
        rows.append(dict(id=label,md=key if side!='gd' else '-',gd=key if side!='md' else '-',
                         hold=(int(frames[0]) if frames else hold) if key!='-' else 0,wait=int(wait)))
    return rows

def play_md(rows,out,follow=None):
    raw=DEFAULT_ROM.read_bytes()
    if zlib.crc32(raw)!=ROM_CRC32 or len(raw)!=2097152: raise ValueError('Expected clean MD JP ROM')
    with closing(RomPlayer(DEFAULT_ROM,raw)) as p:
        def word(addr): return ct.c_uint16.from_address(p.ram+addr).value
        def byte(addr): return ct.c_uint8.from_address(p.ram+(addr^1)).value
        def flagship_slot():
            # The player (captain 0) can move to another of the ten ship records.
            # Empty records have an FF hull. Before receiving a ship keep slot 0.
            return next((i for i in range(10) if byte(0x1800+10*i)!=0xff
                         and byte(0x3F4D+30*i)==0),0)
        def action(n,key):
            if n and key.endswith('+j'):
                if n<=4: raise ValueError('Direction plus confirm needs a four frame lead')
                direction=KEYS[key.split('+')[0]]
                p.run(4,direction)
                p.run(n-4,direction,KEYS['j'])
            elif n: p.run(n,*(() if key=='-' else [KEYS[part] for part in key.split('+')]))
        def inputs():
            yield from rows
            if follow is None: return
            while True:
                (out/'ready').write_text(str(len(rows)))
                for i in range(7200):
                    if (out/'stop').exists(): return
                    if (out/'append').exists(): break
                    time.sleep(.25)
                else: return
                new=commands(follow,6)
                if new[:len(rows)]!=rows: raise ValueError("Already played instructions must not change")
                tail=new[len(rows):]
                rows.extend(tail)
                (out/'actions.json').write_text(json.dumps(rows,indent=1),encoding='utf8')
                # On Windows a status reader may hold the old marker briefly.
                for marker in ('ready', 'append'):
                    for attempt in range(51):
                        try:
                            (out/marker).unlink()
                            break
                        except PermissionError:
                            if attempt == 50: raise
                            time.sleep(.02)
                yield from tail
        for row in inputs():
            if row['wait']<1: raise ValueError('Allow at least one frame for release')
            action(row['hold'],row['md'])
            if byte(0x17)==255 and os.environ.get('TRACE_VOYAGE'):
                with (out/'navigation.tsv').open('a') as log:
                    for step in range(row['wait']-1):
                        p.run(1)
                        print(row['id'],p.frames,word(0x17D2),word(0x17D4),ct.c_uint8.from_address(p.ram+CLOCK).value,word(0x3F34+30*flagship_slot()),sep='\t',file=log)
            else:
                p.run(row['wait']-1)
            p.screen=None
            p.capture=True
            p.run(1)
            p.capture=False
            if p.screen is None: raise RuntimeError('Missing frame '+row['id'])
            p.screen.save(out/('md_'+row['id']+'.png'))
            if row['id'] in os.environ.get('READ_ROOM_PLANES','').split(','):
                from extract_md_rooms import VDPFrame, checked_background
                frame=VDPFrame(p.checkpoint())
                image,checked=checked_background(frame,p.screen.convert('RGB'))
                image.save(out/(row['id']+'_plane.png'))
                actors={i:[spr.x,spr.y,spr.width,spr.height] for i,spr in frame.sprites().items()}
                (out/(row['id']+'_room.json')).write_text(json.dumps(dict(checked=checked,actors=actors,layout=p.room_layout().hex())),encoding='utf8')
            if row['id'] in os.environ.get('READ_SAILORS','').split(','):
                # Observe the current MD work RAM, decoded in 68000 byte order.
                capture=bytearray(ct.string_at(p.ram,65536))
                capture[::2],capture[1::2]=capture[1::2],capture[::2]
                (out/(row["id"]+"_md.dat")).write_bytes(capture)
            if row['id'] in os.environ.get('MD_BACKUP','').split(','):
                # Unmodified full core image, only for local branch rehearsals.
                # No playback in this program consumes such an image.
                data=p.checkpoint()
                (out/(row['id']+'.state')).write_bytes(data)
                (out/(row['id']+'.sha256')).write_text(hashlib.sha256(data).hexdigest())
            # CLOCK is a host-order offset, unlike the literal MD addresses below.
            slot=flagship_slot()
            ship_offset, cargo_offset = 10*slot, 30*slot
            state=dict(frame=p.frames,port=byte(0x17),tick=ct.c_uint8.from_address(p.ram+CLOCK).value,inside=word(INSIDE),
                       building=word(BUILDING),camera_and_player=p.camera_and_player(),ship=[word(0x17D2),word(0x17D4)],
                       cash=(word(0x678)<<16)+word(0x67A),crew=word(0x17FE+ship_offset),adventure=word(0x628),flagship=[byte(i+ship_offset) for i in range(0x1800,0x1804)],
                       water=word(0x3F32+cargo_offset),food=word(0x3F34+cargo_offset),
                       hold_raw=[byte(i+cargo_offset) for i in range(0x3F3C,0x3F50)])
            if state['port'] != 255:
                state['sailors']={str(i):dict(level=byte(0x692+32*i),xp=word(0x694+32*i),
                    abilities=[byte(0x68a+32*i+j) for j in range(4)],post=byte(0x69c+32*i)) for i in [0,69,70,71]}
            (out/('md_'+row['id']+'.json')).write_text(json.dumps(state),encoding='utf8')

def sheet(out,rows,side):
    page=Image.new('RGB',(4*226,147*((len(rows)+3)//4)),'#151515')
    draw=ImageDraw.Draw(page)
    for i,r in enumerate(rows):
        img=Image.open(out/(side+'_'+r['id']+'.png'))
        img.thumbnail((224,126))
        x,y=(i%4)*226,(i//4)*147
        page.paste(img,(x+(224-img.width)//2,y))
        draw.text((x+5,y+126),r['id']+' '+r[side],fill='white')
    page.save(out/(side+'.png'))
def play_gd(rows,out,native=False):
    exe=os.environ.get('GODOT_EXE',str(ROOT.parent/'tools'/'Godot_v4.5.2-stable_win64_console.exe'))
    env=dict(os.environ,APPDATA=str(out),LOCALAPPDATA=str(out))
    si=subprocess.STARTUPINFO()
    si.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    si.wShowWindow=subprocess.SW_HIDE
    cmd=[exe,'--path',ROOT/'voyage-catalog','--minimized','--disable-render-loop',
         '--fixed-fps','60','--audio-driver','Dummy','--log-file',out/'engine.log',
         '--script',HERE/'opening_pad.gd','--',out]
    if os.environ.get('PAD_VERBOSE')=='1': cmd.insert(1,'--verbose')
    if native:
        # The native window still receives real engine events. Draw only at
        # checkpoints so a minimized swap chain can't stall a long run.
        cmd.append('native')
    with (out/'gd.log').open('w',encoding='utf8') as log:
        child=subprocess.run(cmd,env=env,stdout=log,stderr=subprocess.STDOUT,startupinfo=si,
           creationflags=subprocess.CREATE_NO_WINDOW|subprocess.BELOW_NORMAL_PRIORITY_CLASS,timeout=14400 if os.getenv("VOYAGE_STEP")=="1" else 1200)
    text=(out/'gd.log').read_text(encoding='utf8',errors='replace')
    if child.returncode or 'ERROR:' in text or not (out/('gd_'+rows[-1]['id']+'.json')).exists():
        raise RuntimeError(text[-1500:])
if __name__=='__main__':
    arg=argparse.ArgumentParser()
    arg.add_argument('out',type=Path)
    arg.add_argument('--hold',type=int,choices=range(1,20),default=6)
    arg.add_argument('--only',choices=['md','gd','both'],default='both')
    arg.add_argument('--route',type=Path,default=HERE/'opening_pad.txt')
    arg.add_argument('--native',action='store_true',help='observe normal scene with Input.parse_input_event, no GPU capture')
    arg.add_argument('--pad-only',action='store_true',help='omit every keyboard recovery step')
    arg.add_argument('--continue-auto',type=Path,help='byte-identical archived gameplay autosaves, loaded through title menu')
    arg.add_argument('--follow',action='store_true',help='MD only, consume appended controller instructions without restarting')
    opts=arg.parse_args()
    if opts.follow and (opts.only!='md' or opts.hold!=6): arg.error('follow needs --only md --hold 6')
    rows=commands(opts.route,opts.hold)
    if opts.pad_only:
        for row in rows:
            if row['gd']=='enter': row['gd']='-'
    out=opts.out.resolve()
    out.mkdir(parents=True,exist_ok=False)
    if opts.continue_auto:
        import shutil
        if opts.only!='gd' or not opts.pad_only:arg.error('continuation must be an independent controller-only Godot run')
        history=opts.continue_auto.resolve()
        if history.parent.name!='history' or not (history.parent.parent/('gd_'+history.name+'.json')).is_file():
            arg.error('missing original gameplay observation')
        target=out/'Godot'/'app_userdata'/'大航海时代 II'
        target.mkdir(parents=True)
        hashes={}
        for file in history.glob('joao-auto-[01].json'):
            dest=target/file.name
            shutil.copyfile(file,dest)
            if dest.read_bytes()!=file.read_bytes():raise IOError('copy mismatch')
            hashes[file.name]=hashlib.sha256(dest.read_bytes()).hexdigest()
        if not hashes:arg.error('no archived autosave')
        (out/'continuation.json').write_text(json.dumps(dict(parent=str(history),hashes=hashes)),encoding='utf8')
    (out/'actions.json').write_text(json.dumps(rows,indent=1),encoding='utf8')
    (out/'run.json').write_text(json.dumps(dict(hold=opts.hold,pad_only=opts.pad_only,native=opts.native,continuation=bool(opts.continue_auto),
        passage=opts.only=="gd" and os.environ.get("VOYAGE_PASSAGE")=="1",
        waypoints=opts.only=="gd" and os.environ.get("VOYAGE_WAYPOINTS")=="1",
        rom_crc32=f'{ROM_CRC32:08X}',route=opts.route.name, source={f.name:hashlib.sha256(f.read_bytes()).hexdigest()
        for f in (HERE/'opening_pad.gd',HERE/'opening_compare.py',opts.route,ROOT/'voyage-catalog'/'voyage_gamepad.gd',
                  ROOT/'voyage-catalog'/'opening_view.gd',ROOT/'voyage-catalog'/'md_interface.gd',
                  ROOT/'voyage-catalog'/'joao_opening.gd',ROOT/'voyage-catalog'/'lisbon_sea.gd',
                  ROOT/'voyage-catalog'/'port_ui/scripts/port_ui.gd',ROOT/'voyage-catalog'/'rpg_stage/rpg_stage.gd',
                  ROOT/'voyage-catalog'/'shore_exploration.gd',ROOT/'voyage-catalog'/'md_market_counter.gd',ROOT/'voyage-catalog'/'voyage_experience.gd',
                  ROOT/'voyage-catalog'/'data/md_rooms.json',ROOT/'voyage-catalog'/'data/md_harbors.json',
                  ROOT/'voyage-catalog'/'data/joao_story_map.json')}),indent=1))
    if opts.only!='gd':
        play_md(rows,out,opts.route if opts.follow else None)
        if opts.follow:
            info=json.loads((out/'run.json').read_text())
            info['source'][opts.route.name]=hashlib.sha256(opts.route.read_bytes()).hexdigest()
            (out/'run.json').write_text(json.dumps(info,indent=1))
        sheet(out,rows,'md')
    if opts.only!='md':
        play_gd(rows,out,opts.native)
        if os.getenv("VOYAGE_STEP")=="1":
            rows=json.loads((out/'actions.json').read_text())
            info=json.loads((out/'run.json').read_text())
            info['step']=True
            info['source'][opts.route.name]=hashlib.sha256(opts.route.read_bytes()).hexdigest()
            (out/'run.json').write_text(json.dumps(info,indent=1))
            if not all((out/f"gd_{r['id']}.json").is_file() for r in rows):raise RuntimeError('Missing checkpoint')
        if not opts.native: sheet(out,rows,'gd')
