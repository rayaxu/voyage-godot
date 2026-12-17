"""Decode all JP MD resupply harbors. No runtime RAM writes or map overrides."""
import json,struct,zlib
import opening_compare as oc
import extract_md_rooms as md

def extract():
    rom = md.DEFAULT_ROM.read_bytes()
    assert zlib.crc32(rom) == md.ROM_CRC32
    data = oc.ROOT / 'voyage-catalog/data'
    atlas = json.loads((data / 'md_town_palettes.json').read_text('utf8'))['towns']
    # $02BA7A maps ports to layouts. $02BAB2 and $02BC0C index by layout.
    ports = list(rom[0x91994+100:0x91994+130])
    assert set(ports) == set(range(5))
    maps = []
    for n in range(100,105):
        tileset, family = rom[0x91924+n], rom[0x9198e+n]
        donor = next(k for k,v in atlas.items() if (v['tileset'],v['palette_family']) == (tileset,family))
        ptr = struct.unpack_from('>I',rom,0x142ff4+n*4)[0]
        layout = bytes(md.decode(rom,ptr))
        assert len(layout) == 1024
        door, = [i for i,t in enumerate(layout) if 0x89 <= t <= 0x8b]
        step = [door%32,door//32+1]
        addr = struct.unpack_from('>I',rom,0x933b4+4*tileset)[0]
        roofs = set()
        for (tile,) in struct.iter_unpack('>H',rom[addr:addr+1024]):
            if tile == 0xffff: break
            roofs.add(0x50+tile)
        rows = [layout[i:i+32] for i in range(0,1024,32)]
        streets = [''.join('.' if y and (15 <= t <= 66 or t in roofs or t >= 0x8c or t in (135,136)) else '#' for t in row) for y,row in enumerate(rows)]
        assert streets[step[1]][step[0]] == '.'
        maps.append(dict(atlas=donor,approach=step,tiles=[x.hex() for x in rows],streets=streets))
    # Port office slot 3. $02CAAA..$02CB10 reuse the exterior layout's tileset.
    pier_maps = []
    for port in range(130):
        layout = port if port < 100 else 100 + ports[port-100]
        region = rom[0x91924+layout]
        base, = struct.unpack_from('>H',rom,0x93016+2*region)
        offset, = struct.unpack_from('>H',rom,0x93028+2*3)
        pier_maps.append(base+offset)
    assert [pier_maps[k] for k in (0,1,51,102,76,117,118,119)] == [0,14,28,40,52,66,66,66]
    target = data/'supply_quays.json'
    target.write_text(json.dumps(dict(ports=ports,maps=maps,pier_maps=pier_maps), indent=2)+'\n', encoding='utf8', newline='\n')
    print([(m['atlas'],m['approach']) for m in maps])
if __name__ == '__main__':
    extract()
