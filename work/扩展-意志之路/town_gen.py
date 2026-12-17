"""Build original MD-style streets for the sixteen overseas company ports."""
from collections import deque
from functools import lru_cache
from pathlib import Path
import base64
import json
import zlib

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2] / "voyage-catalog"
DATA = ROOT / "data"
SIZE = 32
SLOTS = (0, 1, 2, 3, 4, 6)
WATER, SAND, GRASS = 0x4b, 0x10, 0x16

# Each town has an individually placed waterfront, public buildings, cottages and square.
# Coast height is sampled at x=0, 5, 10, 15, 20, 25, 31.
# Building positions are the approach cells in the order of SLOTS.
PLANS = {
    130: ("port_94", (19, 21, 24, 27, 27, 24, 22), ((8,17),(20,18),(22,24),(12,23),(3,10),(16,10)), ((25,10),(4,20),(20,6)), (15,19), (16,2)),
    131: ("sakai",   (23, 24, 26, 28, 27, 23, 18), ((12,15),(19,20),(4,21),(17,24),(24,13),(8,8)), ((19,9),(25,7),(8,24)), (13,19), (14,4)),
    132: ("nagasaki",(18, 22, 24, 26, 27, 26, 24), ((9,11),(15,20),(23,23),(9,22),(24,12),(17,11)), ((5,15),(4,9),(28,20)), (13,15), (20,2)),
    133: ("port_84", (22, 25, 27, 26, 24, 22, 22), ((13,15),(22,17),(6,23),(14,23),(5,13),(19,9)), ((6,7),(26,11),(25,20)), (14,18), (11,3)),
    134: ("port_88", (29, 28, 24, 21, 22, 24, 27), ((12,14),(19,15),(20,21),(6,23),(6,13),(25,11)), ((14,8),(3,8),(27,17)), (12,18), (8,2)),
    135: ("port_94", (19, 23, 26, 27, 26, 23, 19), ((8,13),(20,13),(23,20),(12,24),(5,20),(14,9)), ((24,8),(3,9),(16,18)), (13,15), (17,4)),
    136: ("port_94", (22, 24, 25, 26, 27, 27, 26), ((17,16),(6,19),(24,23),(16,24),(23,10),(10,10)), ((3,12),(16,7),(27,16)), (15,19), (24,3)),
    137: ("port_94", (27, 27, 22, 20, 22, 26, 27), ((22,16),(10,15),(5,23),(24,23),(4,10),(14,9)), ((20,9),(14,19),(2,17)), (18,17), (26,3)),
    138: ("sakai",   (20, 22, 26, 25, 27, 26, 23), ((19,17),(10,16),(25,23),(13,23),(5,21),(22,10)), ((6,10),(13,9),(28,12)), (15,18), (16,4)),
    139: ("nagasaki",(26, 26, 25, 23, 21, 24, 26), ((7,16),(15,12),(7,24),(21,20),(24,14),(8,9)), ((15,21),(24,8),(3,8)), (13,16), (10,3)),
    140: ("port_94", (21, 22, 24, 28, 29, 28, 25), ((15,17),(7,13),(20,24),(11,23),(24,15),(19,10)), ((4,19),(27,8),(26,22)), (13,18), (17,3)),
    141: ("port_30", (28, 27, 25, 23, 22, 24, 27), ((14,14),(23,12),(6,23),(10,20),(22,19),(9,10)), ((5,15),(19,8),(27,20)), (15,18), (12,4)),
    142: ("bordeaux",(20, 22, 24, 25, 25, 26, 27), ((11,15),(18,15),(23,21),(15,22),(6,18),(18,8)), ((4,12),(17,26),(25,14)), (12,18), (19,3)),
    143: ("port_85", (19, 22, 26, 25, 23, 25, 28), ((15,14),(8,17),(24,21),(19,21),(24,12),(12,8)), ((5,11),(10,23),(27,16)), (15,17), (24,2)),
    144: ("port_69", (24, 24, 25, 27, 26, 24, 21), ((18,15),(22,19),(7,20),(11,23),(18,24),(8,10)), ((25,11),(4,14),(14,10)), (13,17), (15,4)),
    145: ("port_25", (22, 24, 24, 26, 25, 22, 21), ((19,14),(13,20),(24,20),(8,21),(22,8),(9,10)), ((5,16),(16,8),(27,13)), (16,17), (11,3)),
}

# Offsets from the door's approach to its roof and shadow rectangle.
# A few source signs sit on a wall beside the door, as in the native towns.
HOUSE_BOUNDS = {
    "port_94": {slot:(-2,4,4) for slot in SLOTS},
    "port_97": {0:(-3,5,4)},
    "sakai": {0:(-2,4,4), 1:(-1,3,4), 2:(-1,5,4), 3:(-1,3,4), 4:(-2,4,4), 6:(-2,4,4), 8:(-2,4,4)},
    "nagasaki": {0:(-2,4,4), 1:(-1,3,4), 2:(-2,4,4), 3:(-1,3,4), 4:(-2,4,4), 6:(-1,3,4), 9:(-1,3,4)},
    "port_84": {0:(-1,5,3), 1:(-2,4,3), 2:(-2,4,3), 3:(-2,4,3), 4:(-2,4,3), 6:(-2,4,3)},
    "port_88": {slot:(-2,4,3) for slot in SLOTS} | {11:(-1,5,3)},
    "port_85": {slot:(-1,3,4) for slot in SLOTS} | {0:(-3,5,5)},
    "port_30": {0:(-1,3,4), 1:(-1,3,4), 2:(-2,4,4), 3:(-1,3,4), 4:(-1,3,4), 6:(-1,3,4)},
    "bordeaux": {slot:(-1,3,4) for slot in SLOTS} | {4:(-2,4,4), 8:(-2,3,4)},
    "port_69": {0:(-2,4,3), 1:(-1,3,3), 2:(-2,4,3), 3:(-1,3,3), 4:(-2,4,3), 6:(-2,4,3), 11:(-1,3,3)},
    "port_25": {0:(-1,4,4), 1:(-1,3,4), 2:(-2,4,4), 3:(-1,3,4), 4:(-1,3,4), 6:(-1,4,4)},
}


# Several markets and halls use a wider facade from the same regional tileset.
LARGE_HALLS = {130: 2, 135: 0, 136: 6, 137: 4, 140: 0}
COTTAGE_VARIANTS = {
    "sakai": (8,1,4), "nagasaki": (9,4,1), "port_84": (0,1,4),
    "port_88": (11,4,1), "port_30": (2,1,6), "bordeaux": (8,1,6),
    "port_85": (1,6,4), "port_69": (11,4,1), "port_25": (6,1,4),
}
DOCK_HALF_WIDTH = {130:4, 131:3, 132:2, 133:1, 134:2, 135:4, 136:3, 137:2,
                   138:2, 139:2, 140:5, 141:4, 142:4, 143:4, 144:1, 145:3}
CANALS = {136:(0,0,3,11), 137:(18,0,20,10), 142:(29,0,31,16)}
SIGNS = {0:0x08, 1:0x03, 2:0x0c, 3:0x01, 4:0x02, 6:0x09}


@lru_cache
def read(name):
    return json.loads((DATA / (name + ".json")).read_text(encoding="utf-8"))


def write(name, value):
    (DATA / (name + ".json")).write_text(json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n",
                                        encoding="utf-8")


def neighbors(cell):
    x, y = cell
    return ((x + 1, y), (x, y + 1), (x - 1, y), (x, y - 1))


def path(start, goals, walkable):
    todo = deque([start])
    previous = {start: None}
    while todo:
        pos = todo.popleft()
        if pos in goals:
            result = []
            while pos is not None:
                result.append(pos)
                pos = previous[pos]
            return result
        for step in neighbors(pos):
            if step in walkable and step not in previous:
                previous[step] = pos
                todo.append(step)
    raise ValueError(f"Unreachable from {start} to {goals}")


def ground_height(points):
    marks = (0, 5, 10, 15, 20, 25, 31)
    return [round(a + (b-a)*(x-l)/(r-l)) for l,r,a,b in zip(marks, marks[1:], points, points[1:])
            for x in range(l, r)] + [points[-1]]


@lru_cache
def regional_atlas(source):
    data = read("md_town_palettes")
    style = data["towns"][source]
    packed = data["index_atlases"][str(style["tileset"])]
    indices = zlib.decompress(base64.b64decode(packed))
    colors = bytes.fromhex(data["families"][str(style["palette_family"])]["periods"]["day"]["rgb"])
    pixels = b"".join(colors[(i or style["backdrop_index"])*3: (i or style["backdrop_index"])*3+3]
                      for i in indices)
    return Image.frombytes("RGB", (256, 256), pixels)


def tile_rect(tile):
    x, y = tile % 16 * 16, tile // 16 * 16
    return x, y, x+16, y+16


def coastal_map(key, source, points, dock):
    heights = ground_height(points)
    dock_x, extension = dock
    half_width = DOCK_HALF_WIDTH[key]
    start, end = dock_x-half_width, dock_x+half_width
    dock_top = heights[dock_x] - 1
    for x in range(start, end+1):
        heights[x] = dock_top + 1
    grid = [[WATER] * SIZE for _ in range(SIZE)]
    walkable = set()
    for x, height in enumerate(heights):
        left, right = heights[max(0, x-1)], heights[min(SIZE-1, x+1)]
        for y in range(height):
            beach = 2 + (x//4 + key) % 3
            tile = GRASS if y < height-beach else 0x13 if source == "port_85" else SAND
            if y == height-1:
                tile = 0x33 if left < height else 0x30 if right < height else 0x37
            grid[y][x] = tile
            if y > 0:
                walkable.add((x,y))
    for y in range(dock_top, min(31, dock_top+extension+1)):
        for x in range(start,end+1):
            tile = 0x39 if x == start else 0x3b if x == end else 0x38
            grid[y][x] = tile
            walkable.add((x,y))
    bottom = min(31, dock_top+extension+1)
    for x in range(start,end+1):
        grid[bottom][x] = 0x4a
    return grid, walkable


def block_house(grid, floor, source, slot, approach, sign_slot=None, residence=False, reserved=()):
    door = read(source + "_doors")[str(slot)]
    native = [bytes.fromhex(row) for row in read(source + "_tiles")]
    minimum, maximum, height = HOUSE_BOUNDS[source][slot]
    x0,y0 = approach
    placed = set()
    art = {}
    for dy in range(-height,0):
        for dx in range(minimum, maximum):
            sx, sy = door[0]+dx, door[1]+dy
            if not 0 <= sx < SIZE or not 0 <= sy < SIZE:
                continue
            tile = native[sy][sx]
            if 0x10 <= tile < 0x50:
                # Terrain from the source map is left behind. Keep the house shadow.
                if tile not in (0x11,0x12,0x17,0x18):
                    continue
            elif tile < 0x10:
                if residence:
                    neighbors = (native[sy][nx] for nx in (sx-1,sx+1) if 0 <= nx < SIZE)
                    tile = next((other for other in neighbors if other >= 0x50), native[sy-1][sx])
                elif tile == 0:
                    continue
                elif sign_slot is not None:
                    tile = SIGNS[sign_slot]
            x,y = x0+dx,y0+dy
            if 0x10 <= tile < 0x50 and (x,y) not in floor:
                continue
            if not (0 <= x < SIZE and 1 <= y < SIZE and (x,y) in floor) or (x,y) in reserved:
                if residence:
                    return False
                raise ValueError(f"{source} building {slot} at {approach} overlaps coast or another building at {(x,y)}")
            art[x,y] = tile
            if tile < 0x10 or tile >= 0x50 or (x,y) == (x0,y0-1):
                placed.add((x,y))
    for (x,y),tile in art.items():
        grid[y][x] = tile
    floor.difference_update(placed)
    if not residence:
        # The door sits on the north edge of its approach cell in the live town UI.
        floor.discard((x0,y0-1))
    return True


def decorate(grid, floor, source, key, roads):
    # Irregular groves leave the roads and their immediate shoulders open.
    groves = ((3+key%6,4+(key*3)%8,4,3), (21+(key*7)%8,5+key%8,3,4))
    native = regional_atlas(source)
    foliage = [tile for tile in (0x19,0x28,0x29,0x2a,0x2e,0x2f)
               if len(native.crop(tile_rect(tile)).getcolors()) > 2]
    protected = roads | {step for cell in roads for step in neighbors(cell)}
    for x,y in floor-protected:
        if grid[y][x] != GRASS:
            continue
        if any((x-cx)**2/rx**2+(y-cy)**2/ry**2 < 1 for cx,cy,rx,ry in groves):
            grid[y][x] = foliage[0] if (x+y)%3 else foliage[(x*y+key)%len(foliage)]
            floor.remove((x,y))
    for x,y in roads:
        if grid[y][x] in (0x38,0x39,0x3b,0x30,0x33,0x37):
            continue
        grid[y][x] = 0x1c if source not in ("port_84","port_88","port_69") else SAND


def add_canal(grid, floor, bounds):
    west,north,east,south = bounds
    for y in range(north,south+1):
        for x in range(west,east+1):
            if y > 0:
                assert (x,y) in floor, (x,y)
            if y == south:
                grid[y][x] = 0x3a
            elif x == west and x > 0:
                grid[y][x] = 0x3b
            elif x == east and x < SIZE-1:
                grid[y][x] = 0x39
            else:
                grid[y][x] = WATER
                floor.discard((x,y))


def build(key, plan):
    source, points, approaches, houses, square, dock = plan
    grid, floor = coastal_map(key,source,points,dock)
    for slot, xy in zip(SLOTS, approaches):
        if slot == LARGE_HALLS.get(key):
            block_house(grid,floor,"port_97",0,xy,sign_slot=slot)
        else:
            block_house(grid,floor,source,slot,xy)
    if key in CANALS:
        add_canal(grid,floor,CANALS[key])
    harbor_road = (dock[0], ground_height(points)[dock[0]] - 1)
    reserved = (*approaches, square, harbor_road)
    for index, (x,y) in enumerate(houses):
        slot = COTTAGE_VARIANTS.get(source,(1,4,1))[index]
        candidates = ((x,y), (x,y+2), (x+2,y), (x-2,y), (x,y-2), (x+3,y), (x-3,y))
        for cell in candidates:
            if block_house(grid,floor,source,slot,cell,residence=True,reserved=reserved):
                break
    roads = {square}
    for approach in approaches:
        assert approach in floor, (key, approach)
        roads.update(path(approach,roads,floor))
    roads.update(path(harbor_road,roads,floor))
    for y in range(square[1]-1,square[1]+2):
        for x in range(square[0]-2,square[0]+3):
            if (x,y) in floor:
                roads.add((x,y))
    decorate(grid,floor,source,key,roads)
    # Keep scenery pockets out of the collision map if a neighborhood has no exit.
    reached = {approaches[3]}
    todo = deque(reached)
    while todo:
        for step in neighbors(todo.popleft()):
            if step in floor and step not in reached:
                reached.add(step)
                todo.append(step)
    assert all(door in reached for door in approaches), key
    assert reached >= roads and len(reached) >= 420, (key,len(reached),roads-reached)
    assert not any(grid[y][x] == WATER for x,y in reached)
    name = f"port_{key}"
    streets = ["".join("." if (x,y) in reached else "#" for x in range(SIZE)) for y in range(SIZE)]
    write(name + "_tiles", [bytes(row).hex() for row in grid])
    write(name + "_streets", streets)
    write(name + "_doors", dict(zip(SLOTS,approaches)))
    atlas = regional_atlas(source)
    atlas.save(ROOT / "art" / "towns" / (name + ".png"))
    preview = Image.new("RGB", (512,512))
    for y,row in enumerate(grid):
        for x,tile in enumerate(row):
            preview.paste(atlas.crop(tile_rect(tile)), (x*16,y*16))
    draw = ImageDraw.Draw(preview)
    for slot,(x,y) in zip(SLOTS,approaches):
        draw.text((x*16+3,y*16+1), str(slot), fill="white", stroke_width=2, stroke_fill="black")

    for slot in SLOTS:
        room = ROOT / "art" / source / f"room_{slot:02d}.png"
        assert room.is_file(), room
    npc_anchors = (approaches[3], approaches[0], approaches[-1])
    return {"atlas": source, "npc_anchors": npc_anchors}, preview.resize((256,256),Image.Resampling.NEAREST)


def main():
    styles = {}
    sheet = Image.new("RGB",(1024,1104))
    draw = ImageDraw.Draw(sheet)
    for i,(key, plan) in enumerate(PLANS.items()):
        styles[f"port_{key}"], image = build(key,plan)
        x,y = i%4*256,i//4*276
        sheet.paste(image,(x,y+20))
        draw.text((x+4,y+4),f"{key}")
    write("guild_town_styles",styles)
    sheet.save(Path(__file__).parent / "guild_town_preview.png")


if __name__ == "__main__":
    main()
