"""Rebuild Basra rooms from verified local MD captures, ROM map and SAT."""
import json,struct,sys
from pathlib import Path
from PIL import Image,ImageChops
import opening_compare as oc
import extract_md_rooms as md
import extract_md_actors as actors

def rebuild(root):
    run=root/'basra146'
    rom=oc.DEFAULT_ROM.read_bytes()
    base=oc.ROOT/'voyage-catalog'
    tav=root/'basra145'
    def read(d,k):
        return json.loads((d/(k+'.json')).read_text('utf8'))
    def write(file,data):
        file.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n',encoding='utf8',
                        newline='\r\n' if b'\r\n' in file.read_bytes() else '\n')
    rooms=read(base/'data','md_rooms')
    pier=Image.open(run/'jpBasraOffice_plane.png')
    assert ImageChops.difference(pier.crop(pier.getbbox()).convert('RGB'),
        Image.open(base/'art/rooms/ceuta_pier.png').convert('RGB')).getbbox() is None
    for idx,slot,tag,d,k,goal,cast in [
      (54,1,'basra_tavern',tav,'safaReenter',(5,6),[(54,'bartender','basra_host'),(56,'patron','basra_patron')]),
      (53,4,'basra_inn',run,'safaInnNext',(8,9),[(54,'innkeeper','gulf_innkeeper'),(55,'lodger','basra_lodger')])]:
        t=read(d,k+'_room')
        addr=struct.unpack_from('>I',rom,md.ROOM_MAP_TABLE+4*idx)[0]
        layout=bytes(md.decode(rom,addr))
        assert layout.hex()==t['layout'] and t['checked']>40000
        a=read(d,'md_'+k)
        assert a['building']==slot and a['port']==76
        im=Image.open(d/(k+'_plane.png'))
        left,top,right,bottom=im.getbbox()
        assert left==top==8
        floor=md.walkable_floor(layout,False)
        x,y=a['camera_and_player'][2:]
        assert t['actors']['53'][:2]==[x*16,y*16-8]
        path=[(x,z) for z in range(y,goal[1]-1,-1)]
        if x!=goal[0]:path.append(goal)
        assert all(p in floor for p in path)
        npcs=[]
        for sat,role,sprite in cast:
            px,py=t['actors'][str(sat)][:2]
            npcs.append(dict(id=role,cell=[px//16,py//16],face='down',sat_index=sat,
                            sprite_top_left_px=[px-left,py-top],sprite_id=sprite))
        xs,ys=zip(*floor)
        rows=[''.join('.' if (i,j) in floor else '#' for i in range((right+15)//16)) for j in range((bottom+15)//16)]
        room=dict(texture='res://art/rooms/'+tag+'.png',width_px=right-left,height_px=bottom-top,tile_size=16,
            grid_origin_px=[-left,-top],door_cell=[x,y],entry_walk_path=path,interact_face='up',npc_spots=npcs,
            walkable_bounds=dict(min_cell=[min(xs),min(ys)],max_cell=[max(xs),max(ys)],rows=rows,source='native_walkable_tile_flags'),
            source=dict(port_id=76,port='basra',door_slot=slot,stage_slot=slot,rom_map_index=idx,
                rom_map_address=f'0x{addr:06X}',viewport_crop_px=[left,top,right,bottom],
                capture_frame=a['frame'],matched_unobscured_room_pixels=t['checked']))
        rooms['rooms'][tag]=room
        im.crop(im.getbbox()).save(base/('art/rooms/'+tag+'.png'))
    cat=read(base/'data','actor_sprites')
    sheets,entries=actors.assemble(rom)
    v=md.VDPFrame((run/'jpSafa7.state').read_bytes())
    for sat,name,frame in [(54,'basra_host',4),(56,'basra_patron',5),(59,'safa',0)]:
        ptr=actors.NPC_SOURCES[name].pointer
        block=actors.decode(rom,struct.unpack_from('>I',rom,ptr)[0])
        offset=(v.sprites()[sat].attributes&2047)*32
        pose=bytearray(v.vram[offset:offset+128])
        pose[::2],pose[1::2]=pose[1::2],pose[::2]
        assert block[128*frame:128*(frame+1)]==pose
        sheets[name].save(base/('art/actors/'+name+'_sheet.png'))
        cat['actors'][name]=entries[name]
    for run_id,k,tile,name in [
          ("pier161","istDesk",0x518,"istanbul_officer"),
          ("inn160","safaInnNext",0x518,"gulf_innkeeper"),
          ("inn160","safaInnNext",0x530,"basra_lodger"),
          ("ist160","jpAliInn2",0x518,"gulf_innkeeper"),
          ("ist160","jpAliInn2",0x530,"istanbul_lodger"),
          ("ist160","jpSalim3",0x530,"istanbul_server"),
          ("ist160","jpSalim3",0x560,"salim"),
          ("ist160","jpAliInn2",0x560,"ali")]:
        frame=md.VDPFrame((root/run_id/(k+'.state')).read_bytes())
        pose=bytearray(frame.vram[tile*32:tile*32+actors.ACTOR_BYTES])
        pose[::2],pose[1::2]=pose[1::2],pose[::2]
        ptr=actors.CAPTAIN_POINTER if name=='ali' else actors.NPC_SOURCES[name].pointer
        block=actors.decode(rom,struct.unpack_from('>I',rom,ptr)[0])
        start=actors.CAPTAIN_ROM_ORDER.index(name)*actors.ACTOR_BYTES if name=='ali' else 0
        assert block[start:start+len(pose)]==pose
        if name not in ('ali','salim'):
            sheets[name].save(base/('art/actors/'+name+'_sheet.png'))
            cat['actors'][name]=entries[name]
    for tag,k in [('basra_tavern','jpSalim5'),('basra_inn','jpAliInn10'),('ceuta_pier','istDesk')]:
        plane=Image.open(root/('pier161' if k=='istDesk' else 'ist160')/(k+'_plane.png'))
        assert ImageChops.difference(plane.crop(plane.getbbox()).convert('RGB'),
            Image.open(base/('art/rooms/'+tag+'.png')).convert('RGB')).getbbox() is None
    for name,obj in [('md_rooms',rooms),('actor_sprites',cat)]:
        p=base/'data'/(name+'.json')
        old=p.read_text('utf8')
        s=json.dumps(obj,ensure_ascii=False,indent=2)+'\n'
        if len(s)-len(old)>18000 or len(s)<len(old)-100:raise ValueError(name)
        write(p,obj)

if __name__=='__main__':
    rebuild(Path(sys.argv[1]))
