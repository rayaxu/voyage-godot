"""Generate navigable high-latitude survey legs with supply-port stops."""
import json
import sys
from pathlib import Path
from ernst_run_plan import HERE, REGISTRY, sea_chart, sea_path, turns

# Supply harbors give Ernst a place to replenish on each side of a polar passage.
stops = (33, 100, 129, 127, 123, 121, 120, 117, 114, 109, 105, 101, 100,
         129, (2020, 100), (1830, 110), 123, (1580, 60), 120, (1370, 70), 117,
         (1200, 60), 109, 110, 112, 118, 119, 116, 115, 111, 107, 104, 102,
         (100, 1020), (2090, 1020), 128, 125, 124, 126, 122, 118, 116,
         (1110, 980), (900, 1000), 111, 102, 60, 57, 0, 27, 33)
chart = sea_chart()
position = REGISTRY[stops[0]]
legs = []
known = set()
coast_only = sys.argv[1:] == ["--coast-only"]
supplement = len(sys.argv) == 3 and sys.argv[1] == "--supplement"
use_chart = supplement or (len(sys.argv) == 2 and not coast_only)
if use_chart:
    cells = bytes.fromhex(json.loads(Path(sys.argv[-1]).read_bytes())["game"]["chart"]["cells"])
    known = {(x,y) for x in range(90) for y in range(45) if cells[12*y+x//8] & (128 >> (x%8))}

def footprint(path):
    centers = {(x//24, y//24) for x,y in path}
    return {((x+dx)%90,y+dy) for x,y in centers for dx in (-1,0,1)
            for dy in (-1,0,1) if 0 <= y+dy < 45}

def supplemental_detour(origin):
    # Survey a strip with a safe return to the same supply port. Rank potential
    # strips before running the more expensive water-only path search.
    targets = []
    for dx in range(-768, 769, 96):
        for dy in range(-768, 769, 96):
            if abs(dx) + abs(dy) > 864:
                continue
            target = ((origin[0] + dx) % chart.width, origin[1] + dy)
            if not 0 <= target[1] < chart.height or not chart.water[chart.index(*target)]:
                continue
            line = [((origin[0] + dx*i//64) % chart.width, origin[1] + dy*i//64) for i in range(65)]
            gain = len(footprint(line) - known)
            if gain >= 12:
                targets.append((gain, target))
    for _, target in sorted(targets, reverse=True):
        dx = (target[0] - origin[0] + chart.width//2) % chart.width - chart.width//2
        dy = target[1] - origin[1]
        horizontal = [(1 if dx > 0 else -1, 0)] * abs(dx)
        vertical = [(0, 1 if dy > 0 else -1)] * abs(dy)
        for steps in (horizontal + vertical, vertical + horizontal):
            x, y = origin
            outward = [origin]
            for sx, sy in steps:
                x, y = (x + sx) % chart.width, y + sy
                if not chart.water[chart.index(x, y)]: break
                outward.append((x, y))
            new = footprint(outward) - known
            if len(new) >= 10:
                return outward, new
    return [], set()

initial_count = len(known)
for stop in (() if coast_only else stops[1:]):
    if isinstance(stop, int):
        targets = [REGISTRY[stop]]
    else:
        x, y = stop
        if not chart.water[chart.index(x, y)]:
            continue
        targets = [stop]
    path = sea_path(chart, position, targets)
    legs.append({"id": stop if isinstance(stop, int) else -1, "points": turns(path)})
    if use_chart:
        known.update(footprint(path))
    position = path[-1]
    if not use_chart or not isinstance(stop, int) or stop < 100:
        continue
    if supplement:
        for _ in range(4):
            if len(known) - initial_count >= 320: break
            outward, new = supplemental_detour(position)
            if not new: break
            known.update(new)
            legs.extend([{"id": -1, "points": turns(outward)}, {"id": stop, "points": turns(outward[::-1])}])
        continue
    # Pick short round trips into uncharted water around supply harbors.
    for _ in range(2):
        candidates = []
        for dx,dy in ((200,0),(-200,0),(0,200),(0,-200),(144,144),(144,-144),(-144,144),(-144,-144)):
            target = ((position[0]+dx)%chart.width, position[1]+dy)
            if not 0 <= target[1] < chart.height or not chart.water[chart.index(*target)]: continue
            if (target[0]//24,target[1]//24) in known: continue
            outward = sea_path(chart,position,[target])
            new = footprint(outward) - known
            if len(outward) <= 390 and len(new) >= 12: candidates.append((len(new),outward,new))
        if not candidates: break
        _, outward, new = max(candidates,key=lambda candidate:candidate[0])
        known.update(new)
        legs.extend([{"id":-1,"points":turns(outward)},{"id":stop,"points":turns(outward[::-1])}])
if not coast_only:
    filename = "ernst_ocean_supplement.json" if supplement else "ernst_ocean_survey.json"
    (HERE / filename).write_text(json.dumps(legs, separators=(",", ":")), encoding="utf8")
if supplement:
    print("Planned new chart sectors:", len(known) - initial_count)
    sys.exit(0)
# Include the northeast African coast, missed by the Cape-to-India route.
legs = []
position = REGISTRY[33]
for stop in (27,0,57,60,61,66,69,66,61,60,57,0,27,33):
    path = sea_path(chart, position, [REGISTRY[stop]])
    legs.append({"id":stop,"points":turns(path)})
    position = path[-1]
(HERE / "ernst_coast_survey.json").write_text(json.dumps(legs, separators=(",", ":")), encoding="utf8")
