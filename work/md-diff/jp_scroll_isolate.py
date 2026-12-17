"""Clock attribution only. Use a private temporary cartridge for counterfactuals.
No positions, measured timestamps or PC samples are sent to the game."""
from jp_frame_trace import *
from tempfile import NamedTemporaryFile

def traces(state, patch):
    raw=bytearray(DEFAULT_ROM.read_bytes())
    assert zlib.crc32(raw)==0xe040f0da
    if patch=="no-path":
        # Take the failed-path exit before allocating the scratch grid ($3D19C).
        assert raw[0x3d23c:0x3d240]==bytes.fromhex("6100fe40")
        raw[0x3d23c:0x3d240]=bytes.fromhex("6000029a")
    elif patch=="no-tick":
        # Skip only NPC dispatch, not the player's movement call.
        raw[0x27c94:0x27c96]=bytes.fromhex("4e75")
    rows=[]
    logs=[]
    with NamedTemporaryFile(suffix=".md",delete_on_close=False) as f:
        f.write(raw)
        f.close()
        with closing(RomPlayer(Path(f.name),bytes(raw))) as p:
            p.run(2)
            for i,keys in enumerate(('up','up+right','right','down+right','down','down+left','left','up+left')):
                p.restore(state)
                route=[get(p)+[rw(p,0xaa10)]]
                for j in range(1,361):
                    p.run(1,*keys.split('+'))
                    route.append(get(p))
                    if 0x3d0c8<=route[-1][11]<=0x3d106:
                        logs.append([i,j,rw(p,0x7080),rb(p,0xa95b),rw(p,0x478),rw(p,0x47a)])
                rows.append(route)
    return rows,logs

if __name__=='__main__':
    for mode in ['stock','no-path','no-tick']:
        rows,logs=traces(Path(sys.argv[1]),mode)
        path=Path(sys.argv[2])/('timing-'+mode+'.json')
        path.write_text(json.dumps(rows),encoding='utf8')
        path.with_suffix('.npc.json').write_text(json.dumps(logs),encoding='utf8')
        print(mode,len(logs),flush=True)
