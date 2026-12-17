"""Rebuild Barcelona tavern from verified local MD captures, ROM map and SAT."""
import json,struct,sys
from pathlib import Path
from PIL import Image
import opening_compare as oc
import extract_md_rooms as md
import extract_md_actors as actors

def rebuild(root):
    run=root/'request233'
    rom=oc.DEFAULT_ROM.read_bytes()
    base=oc.ROOT/'voyage-catalog'
    def read(d,k):
        return json.loads((d/(k+'.json')).read_text('utf8'))
    def write(file,data):
        file.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n',encoding='utf8',
                        newline='\r\n' if b'\r\n' in file.read_bytes() else '\n')
    rooms=read(base/'data','md_rooms')
    tag = "barcelona_tavern"
    cast = [(54,"bartender","barcelona_host"),(55,"server","barcelona_server"),(56,"patron","sailor")]
    for idx,slot,d,k,goal in [(16,1,run,"beforeReqTavern",(8,7))]:
        t=read(d,k+'_room')
        addr=struct.unpack_from('>I',rom,md.ROOM_MAP_TABLE+4*idx)[0]
        layout=bytes(md.decode(rom,addr))
        assert layout.hex()==t['layout'] and t['checked']>40000
        a=read(d,'md_'+k)
        assert a['building']==slot and a['port']==3
        im=Image.open(d/(k+'_plane.png'))
        left,top,right,bottom=im.getbbox()
        assert left==top==8
        floor=md.walkable_floor(layout,False)
        x,y=a['camera_and_player'][2:]
        assert t['actors']['53'][:2]==[x*16,y*16-8]
        path=[(x,z) for z in range(y,goal[1]-1,-1)]
        path.extend((u,7) for u in range(x-1,7,-1))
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
            source=dict(port_id=3,port='barcelona',door_slot=slot,stage_slot=slot,rom_map_index=idx,
                rom_map_address=f'0x{addr:06X}',viewport_crop_px=[left,top,right,bottom],
                capture_frame=a['frame'],matched_unobscured_room_pixels=t['checked']))
        rooms['rooms'][tag]=room
        im.crop(im.getbbox()).save(base/('art/rooms/'+tag+'.png'))
    end=read(run,'nagAsk11_room')
    assert end['layout']==t['layout'] and end['actors']['53'][:2]==[176,168]
    assert read(run,'md_nagAsk11')['camera_and_player'][2:]==[11,11]
    assert (x,y)==(11,12) and path[1]==(11,11)
    cat=read(base/'data','actor_sprites')
    sheets,entries=actors.assemble(rom)
    frame=md.VDPFrame((run/'nagAsk11.state').read_bytes())
    for sat,role,name in cast:
        tile=0x518+24*(sat-54)
        ptr=actors.NPC_SOURCES[name].pointer
        block=actors.decode(rom,struct.unpack_from('>I',rom,ptr)[0])
        pose=bytearray(frame.vram[tile*32:tile*32+actors.ACTOR_BYTES])
        pose[::2],pose[1::2]=pose[1::2],pose[::2]
        assert pose==block
        if name!='sailor':
            sheets[name].save(base/('art/actors/'+name+'_sheet.png'))
            cat['actors'][name]=entries[name]
    write(base/'data/md_rooms.json',rooms)
    write(base/'data/actor_sprites.json',cat)

if __name__=='__main__':
    rebuild(Path(sys.argv[1]))
