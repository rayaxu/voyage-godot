"""Generate the retail Japanese MD adventure route used by the pursuit regression."""

import json
from heapq import heappop, heappush
from math import inf
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
WORKSPACE = HERE.parents[1]
DATA = WORKSPACE / "voyage-catalog" / "data"
FIXTURE = HERE.parent / "godot-4.5.2" / "pursuit_helm.json"

# Go around the Cape to India and Java. A negative port ID denotes a sighting.
ITINERARY = (
    57, 60, 61, 147, 66, 149, 150, 70, 67, 72, 153, 81, 82, 83, 86,
    202, -91, 86, 156, 86, 83, 82, 81, 72, 67, 70, 66, 61, 60, 57, 0, 27,
)
ANCHORS = {0: (118, 358), 27: (170, 312), 57: (72, 402), 60: (74, 546)}
OPENING_SIGHTINGS = {57, 58, 60, 62, 63, 64, 65, 75, 130, 133, 134, 135, 140, 141}
OPENING_FAME = 3050
MOVES = ((1, 0), (0, 1), (-1, 0), (0, -1))


class Chart:
    def __init__(self, image):
        self.width, self.height = image.size
        tiles = image.getchannel("R").tobytes()
        self.water = bytearray(len(tiles))
        for y in range(self.height - 1):
            for x in range(self.width - 1):
                spot = self.index(x, y)
                south = spot + self.width
                # The original checks the four tiles occupied by the ship.
                self.water[spot] = max(tiles[spot], tiles[spot + 1], tiles[south], tiles[south + 1]) < 128

    def index(self, x, y):
        return y * self.width + x

    def approaches(self, x, y):
        cells = [
            (a, b)
            for a in range(max(0, x - 2), min(x + 3, self.width))
            for b in range(max(0, y - 2), min(y + 3, self.height))
            if self.water[self.index(a, b)]
        ]
        return sorted(cells, key=lambda cell: (max(abs(cell[0] - x), abs(cell[1] - y)), cell))

    def path(self, start, goals):
        target_x, target_y = goals[0]
        source = self.index(*start)
        targets = {self.index(*cell) for cell in goals}
        assert self.water[source] and all(self.water[target] for target in targets)
        frontier = [(0, 0, source)]
        visited = {source: (0, None)}
        while frontier:
            _, cost, spot = heappop(frontier)
            if cost != visited[spot][0]:
                continue
            if spot in targets:
                path = []
                while spot is not None:
                    y, x = divmod(spot, self.width)
                    path.append((x, y))
                    spot = visited[spot][1]
                return path[::-1]
            y, x = divmod(spot, self.width)
            for dx, dy in MOVES:
                next_x, next_y = x + dx, y + dy
                if not (0 <= next_x < self.width and 0 <= next_y < self.height):
                    continue
                neighbor = self.index(next_x, next_y)
                if not self.water[neighbor] or cost + 1 >= visited.get(neighbor, (inf,))[0]:
                    continue
                visited[neighbor] = (cost + 1, spot)
                distance = abs(next_x - target_x) + abs(next_y - target_y)
                heappush(frontier, (cost + 1 + distance, cost + 1, neighbor))
        raise ValueError(f"No sailing path from {start} to {goals}")


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def turns(path):
    return [
        here
        for previous, here, following in zip(path, path[1:], path[2:])
        if (previous[0] == here[0]) != (here[0] == following[0])
    ] + [path[-1]]


def main():
    ports = {site["id"]: site for site in read_json(DATA / "adventure_ports.json")}
    villages = {site["id"]: site for site in read_json(DATA / "adventure_villages.json")}
    sites = ports | villages
    anchors = ANCHORS | {
        int(port): tuple(position)
        for port, position in read_json(HERE / "ocean-anchors.json").items()
    }
    with Image.open(DATA / "world_sea_tiles.png") as image:
        chart = Chart(image)
    current = anchors[0]
    sailed = 0
    found = set(OPENING_SIGHTINGS)
    report_fame = 0
    legs = []
    for stop in ITINERARY:
        site = sites[abs(stop)]
        if stop in anchors:
            operation = "dock"
            goals = [anchors[stop]]
        else:
            operation = "sight" if stop < 0 else "search"
            goals = chart.approaches(site["x"], site["y"])
            assert goals and not site["locked"], stop
        path = chart.path(current, goals)
        current = path[-1]
        sailed += len(path) - 1
        for candidate in sites.values():
            if candidate["id"] in found or candidate["known"] or candidate["locked"]:
                continue
            if any(abs(candidate["x"] - x) <= 2 and abs(candidate["y"] - y) <= 2 for x, y in path):
                found.add(candidate["id"])
        if operation == "search":
            importance = site["importance"]
            report_fame += 1500 if importance == 100 else 8 * importance
        print(f'{operation:6} {site["id"]:3} {current} | {sailed:3} tiles since departure')
        if operation == "dock":
            assert sailed <= 440, stop
            sailed = 0
        legs.append(dict(op=operation, id=site["id"], points=turns(path), end=current))

    sighting_fame = sum(sites[site_id]["fame"] for site_id in found - OPENING_SIGHTINGS)
    total = OPENING_FAME + sighting_fame + report_fame
    assert total >= 8000, total
    print(f"Projected adventure fame at Bordeaux: {OPENING_FAME} + {sighting_fame} + {report_fame} = {total}")
    FIXTURE.write_text("[\n" + ",\n".join("  " + json.dumps(leg) for leg in legs) + "\n]\n", encoding="utf-8")


if __name__ == "__main__":
    main()
