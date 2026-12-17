"""Decode a verified VDP plane and native walk map from an unmodified JP run."""
from pathlib import Path
from PIL import Image
import json,struct,sys
import opening_compare
import extract_md_rooms as md

def extract(run,port,name,entry,clerk,map_id,slot=3,*,clerk_run=None,reach=2):
    def read(id,ext):
        source = clerk_run if clerk_run and id in (clerk,'md_'+clerk) else run
        return json.loads((source/(id+ext)).read_text())
    current=read(entry,'_room.json')
    settled=read(clerk,'_room.json')
    raw=md.DEFAULT_ROM.read_bytes()
    addr=struct.unpack_from('>I',raw,md.ROOM_MAP_TABLE+map_id*4)[0]
    layout=bytes(md.decode(raw,addr))
    assert layout.hex()==current['layout']==settled['layout']
    a=read('md_'+entry,'.json');b=read('md_'+clerk,'.json')
    assert a['port']==b['port']==port and a['building']==b['building']==slot
    image=Image.open(run/(entry+'_plane.png'))
    left,top,right,bottom=image.getbbox()
    assert current['checked']>20000
    ox,oy=left//16,top//16
    width,height=(right+15)//16-ox,(bottom+15)//16-oy
    floor=md.walkable_floor(layout,False)
    x,y=a['camera_and_player'][2:];u,w=b['camera_and_player'][2:]
    assert current['actors']['53'][:2]==[x*16,y*16-8] and settled['actors']['53'][:2]==[u*16,w*16-8]
    if map_id==29:
        assert (x,y)==(u,w)==(3,9)
        x,y=3,11
        path=[(x,z) for z in range(y,w-1,-1)]
    elif map_id==30:
        assert (x,y)==(6,12)
        u,w=4,7
        path=[(6,z) for z in range(y,6,-1)]+[(5,7),(4,7)]
    elif map_id==111:
        path=[(x,z) for z in range(y,8,-1)]+[(i,8) for i in range(x,u,-1)]+[(u,z) for z in range(8,w-1,-1)]
    elif map_id in (103,108):
        # Nagasaki market. Walk left along the threshold, then north.
        path=[(i,y) for i in range(x,u,-1)]+[(u,z) for z in range(y,w-1,-1)]
    else:
        path=[(x,z) for z in range(y,w-1,-1)]
        if x!=u:
            assert abs(x-u)==1
            path.append((u,w))
    assert all(cell in floor for cell in path)
    px,py=current['actors']['54'][:2]
    assert reach in (1,2) and px==u*16 and py==(w-reach)*16
    rows=[''.join('.' if (i,j) in floor else '#' for i in range(ox,ox+width)) for j in range(oy,oy+height)]
    xs,ys=zip(*floor)
    assert min(xs)>=ox and max(xs)<ox+width and min(ys)>=oy and max(ys)<oy+height
    room=dict(texture='res://art/rooms/'+name+'.png',width_px=right-left,height_px=bottom-top,tile_size=16,
        grid_origin_px=[ox*16-left,oy*16-top],door_cell=[x-ox,y-oy],entry_walk_path=[[i-ox,z-oy] for i,z in path],
        interact_face='up',npc_spots=[dict(id={3:'port_officer',2:'shipwright',0:'trader',4:'innkeeper',1:'bartender'}[slot],cell=[px//16-ox,py//16-oy],face='down',sat_index=54,
            sprite_top_left_px=[px-left,py-top],sprite_id='nagasaki_clerk' if map_id in (102,108) else ('proprietor' if slot==2 else 'townsfolk'))],
        walkable_bounds=dict(min_cell=[min(xs)-ox,min(ys)-oy],max_cell=[max(xs)-ox,max(ys)-oy],
            rows=rows,source='native_walkable_tile_flags'),
        source=dict(port_id=port,port=name.rsplit('_',1)[0],door_slot=slot,stage_slot=slot,rom_map_index=map_id,
            rom_map_address=f'0x{addr:06X}',viewport_crop_px=[left,top,right,bottom],
            capture_frame=a['frame'],matched_unobscured_room_pixels=current['checked']))
    if map_id==111: room['npc_spots'][0]['sprite_id']='sakai_shipwright'
    if map_id in (29,30):
        inn=map_id==29
        room['npc_spots'][0]['sprite_id']='cayenne_innkeeper' if inn else 'cayenne_host'
        index=55 if inn else 56
        u,v=current['actors'][str(index)][:2]
        room['npc_spots'].append(dict(id='lodger' if inn else 'patron',cell=[u//16-ox,v//16-oy],face='down',sat_index=index,
            sprite_top_left_px=[u-left,v-top],sprite_id='cayenne_guest'))
    if map_id==103:
        room['npc_spots'][0]['sprite_id']='sakai_innkeeper'
        u,v=current['actors']['55'][:2]
        room['npc_spots'].append(dict(id='lodger',cell=[u//16-ox,v//16-oy],face='down',sat_index=55,
            sprite_top_left_px=[u-left,v-top],sprite_id='basra_patron'))
    store_room(room,image,name)


def store_room(room,image,name):
    root=opening_compare.ROOT/'voyage-catalog'
    path=root/'data/md_rooms.json'
    text=path.read_text(encoding='utf8')
    original=json.loads(text)
    if name not in original['rooms']:
        block=json.dumps(room,ensure_ascii=False,indent=2).replace('\n','\n    ')
        updated=text.replace('    "bank": {','    "'+name+'": '+block+',\n    "bank": {',1)
        original['rooms'][name]=room
        assert json.loads(updated)==original
        path.write_text(updated,encoding='utf8',newline='\r\n' if b'\r\n' in path.read_bytes() else '\n')
    else:
        assert original['rooms'][name]==room
    image.crop(image.getbbox()).save(root/('art/rooms/'+name+'.png'))
    print(room['source'])
def sakai(run):
    """JP manor has a public entry hall (112) and a private room (113)."""
    raw=md.DEFAULT_ROM.read_bytes()
    for key,map_id,slot,name,actor,sprite,index,route in [
        ('front',112,7,'sakai_entry','doorman','nagasaki_clerk',54,[(8,y) for y in range(9,-1,-1)]),
        ('room',113,12,'sakai_manor','enrico','enrico',55,[(8,y) for y in range(13,6,-1)]+[(7,7),(6,7)]),
    ]:
        vdp=json.loads((run/(key+'_room.json')).read_text())
        sample=json.loads((run/('md_'+key+'.json')).read_text())
        assert sample['port']==98 and sample['building']==slot
        addr=struct.unpack_from('>I',raw,md.ROOM_MAP_TABLE+map_id*4)[0]
        layout=bytes(md.decode(raw,addr))
        assert vdp['layout']==layout.hex() and vdp['checked']>20_000
        floor=md.walkable_floor(layout,False)
        assert all(point in floor for point in route)
        image=Image.open(run/(key+'_plane.png'))
        left,top,right,bottom=image.getbbox()
        ox,oy=left//16,top//16
        path=[[x-ox,y-oy] for x,y in route]
        px,py=vdp['actors'][str(index)][:2]
        xs,ys=zip(*floor)
        rows=[''.join('.' if (i,j) in floor else '#' for i in range(ox,(right+15)//16)) for j in range(oy,(bottom+15)//16)]
        room=dict(texture='res://art/rooms/'+name+'.png',width_px=right-left,height_px=bottom-top,tile_size=16,
            grid_origin_px=[ox*16-left,oy*16-top],door_cell=path[0],entry_walk_path=path,
            interact_face='left' if slot==12 else 'up',
            npc_spots=[dict(id=actor,cell=[px//16-ox,py//16-oy],face='right' if slot==12 else 'down',
                sat_index=index,sprite_top_left_px=[px-left,py-top],sprite_id=sprite)],
            walkable_bounds=dict(min_cell=[min(xs)-ox,min(ys)-oy],max_cell=[max(xs)-ox,max(ys)-oy],rows=rows,source='native_walkable_tile_flags'),
            source=dict(port_id=98,port='sakai',door_slot=7,stage_slot=slot,rom_map_index=map_id,
                rom_map_address=f'0x{addr:06X}',viewport_crop_px=[left,top,right,bottom],
                capture_frame=sample['frame'],matched_unobscured_room_pixels=vdp['checked']))
        store_room(room,image,name)


def quanzhou(run):
    extract(run,94,"quanzhou_pier","qz4","qzCounter",90)

def sunda(entry_run,desk_run):
    extract(entry_run,91,'sunda_shipyard','sundaYard','suFace',75,2,clerk_run=desk_run,reach=1)

if __name__=='__main__':
    extract(Path(sys.argv[1]),1,'seville_pier','sevPier','sevWalk',14)
    extract(Path(sys.argv[2]),26,'ceuta_pier','portCeuta','ceutaClerk',52)
    extract(Path(sys.argv[3]),57,'madeira_pier','madeiraPier','madeiraWalk',40)
    if len(sys.argv)>4: extract(Path(sys.argv[4]),59,'jorge_shipyard','jorgeYard','jorgeCounter',49,2)
    if len(sys.argv)>5: extract(Path(sys.argv[5]),59,'jorge_market','jorgeMarket','jorgeMerchant',46,0)
    if len(sys.argv)>5: extract(Path(sys.argv[5]),127,'cod_pier','codAsk','codFace',66)
    if len(sys.argv)>6: extract(Path(sys.argv[6]),44,'havana_pier','havOffice','havDesk',28)
    if len(sys.argv)>7: extract(Path(sys.argv[7]),43,'cartagena_shipyard','morningYard','morningClerk',37,2)
