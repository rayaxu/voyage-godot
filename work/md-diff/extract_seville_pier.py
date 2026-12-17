"""Read the captured JP Seville port-office planes and verify the corresponding ROM map."""
from pathlib import Path
from PIL import Image
import json,struct,sys
import opening_compare
import extract_md_rooms as md

def extract(run):
    current=json.loads((run/'sevPier_room.json').read_text())
    walking=json.loads((run/'sevWalk_room.json').read_text())
    raw=md.DEFAULT_ROM.read_bytes()
    addr=struct.unpack_from('>I',raw,md.ROOM_MAP_TABLE+14*4)[0]
    layout=bytes(md.decode(raw,addr))
    assert layout.hex()==current['layout']==walking['layout']
    assert current['actors']['53'][:2]==[80,168] and walking['actors']['53'][:2]==[80,120]
    assert current['actors']['54'][:2]==[80,96]
    image=Image.open(run/'sevPier_plane.png')
    assert image.getbbox()==(24,24,216,200) and current['checked']>32000
    floor=md.walkable_floor(layout,False)
    assert all((5,y) in floor for y in range(8,12))
    rows=[''.join('.' if (x,y) in floor else '#' for x in range(1,14)) for y in range(1,13)]
    xs,ys=zip(*floor)
    assert min(xs)>0 and max(xs)<=13 and min(ys)>0 and max(ys)<=12
    room=dict(texture='res://art/rooms/seville_pier.png',width_px=192,height_px=176,tile_size=16,
        grid_origin_px=[-8,-8],door_cell=[4,10],entry_walk_path=[[4,y] for y in range(10,6,-1)],
        interact_face='up',npc_spots=[dict(id='port_officer',cell=[4,5],face='down',sat_index=54,
            sprite_top_left_px=[56,72],sprite_id='townsfolk')],
        walkable_bounds=dict(min_cell=[min(xs)-1,min(ys)-1],max_cell=[max(xs)-1,max(ys)-1],
            rows=rows,source='native_walkable_tile_flags'),
        source=dict(port_id=1,port='seville',door_slot=3,stage_slot=3,rom_map_index=14,
            rom_map_address=f'0x{addr:06X}',viewport_crop_px=[24,24,216,200],
            capture_frame=json.loads((run/'md_sevPier.json').read_text())['frame'],
            matched_unobscured_room_pixels=current['checked']))
    root=opening_compare.ROOT/'voyage-catalog'
    path=root/'data/md_rooms.json'
    text=path.read_text(encoding='utf8')
    original=json.loads(text)
    if 'seville_pier' not in original['rooms']:
        block=json.dumps(room,ensure_ascii=False,indent=2).replace('\n','\n    ')
        updated=text.replace('    "bank": {','    "seville_pier": '+block+',\n    "bank": {',1)
        original['rooms']['seville_pier']=room
        assert json.loads(updated)==original
        path.write_text(updated,encoding='utf8',newline='\r\n' if b'\r\n' in path.read_bytes() else '\n')
    else:
        assert original['rooms']['seville_pier']==room
    image.crop(image.getbbox()).save(root/'art/rooms/seville_pier.png')
    print(room['source'])
if __name__=='__main__':extract(Path(sys.argv[1]))
