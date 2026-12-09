"""Plan a playable westbound expedition with supply stops and chart wrapping."""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "uw2-translation-qa"))
from adventure_route_paths import Chart, DATA, Image, MOVES, heappop, heappush, read_json, turns

ITINERARY = (
    30, 217, 44, 168, 173, 44, 42, 172, 42, 178, 177, 180, 181, 182, 52,
    186, 185, 53, 188, 189, 53, 52, 42, 222, 44, 0, 27,
)
CHECKPOINT = HERE / "pursuit-d540b866-badd-4897-927f-71293ee5a20b" / "joao-auto-0.json"


def sea_path(chart, start, goals):
    """Find a four-direction route on the horizontally wrapping sea chart."""
    width, height = chart.width, chart.height
    x_goal, y_goal = goals[0]
    margin = max(abs(x - x_goal) + abs(y - y_goal) for x, y in goals)
    source = chart.index(*start)
    targets = {chart.index(*cell) for cell in goals}
    frontier = [(0, 0, source)]
    distance = {source: 0}
    parent = {source: None}
    while frontier:
        _, cost, spot = heappop(frontier)
        if cost != distance[spot]:
            continue
        if spot in targets:
            path = []
            while spot is not None:
                y, x = divmod(spot, width)
                path.append((x, y))
                spot = parent[spot]
            return path[::-1]
        y, x = divmod(spot, width)
        for dx, dy in MOVES:
            next_x, next_y = (x + dx) % width, y + dy
            if not 0 <= next_y < height:
                continue
            neighbor = chart.index(next_x, next_y)
            if not chart.water[neighbor] or distance.get(neighbor, float("inf")) <= cost + 1:
                continue
            distance[neighbor] = cost + 1
            parent[neighbor] = spot
            longitude = abs(next_x - x_goal)
            remaining = max(0, min(longitude, width - longitude) + abs(next_y - y_goal) - margin)
            heappush(frontier, (cost + 1 + remaining, cost + 1, neighbor))
    raise ValueError(f"No route from {start} to {goals}")


def main():
    import json
    ports = read_json(DATA / "adventure_ports.json")
    villages = read_json(DATA / "adventure_villages.json")
    sites = {record["id"]: record for record in ports + villages}
    anchors = {int(port): tuple(cell) for port, cell in
               read_json(HERE.parent / "uw2-translation-qa" / "ocean-anchors.json").items()}
    anchors.update({0: (118, 358), 27: (170, 312)})
    with Image.open(DATA / "world_sea_tiles.png") as image:
        chart = Chart(image)
        tiles = image.getchannel("R").tobytes()
        for y in range(chart.height - 1):
            upper, lower = y * chart.width, (y + 1) * chart.width
            chart.water[lower - 1] = max(
                tiles[upper], tiles[lower - 1], tiles[lower], tiles[lower + chart.width - 1]
            ) < 128
    snapshot = read_json(CHECKPOINT)["game"]
    discovered_before = set(snapshot["discovered_ports"]["sightings"])
    discovered = set(discovered_before)
    position = anchors[0]
    report_fame = 0
    since_port = 0
    legs = []
    for stop in ITINERARY:
        site = sites[stop]
        dock = stop in anchors
        goals = [anchors[stop]] if dock else chart.approaches(site["x"], site["y"])
        path = sea_path(chart, position, goals)
        position = path[-1]
        since_port += len(path) - 1
        for site_id, candidate in sites.items():
            if site_id in discovered or candidate["known"] or candidate["locked"]:
                continue
            if any(abs(candidate["x"] - x) <= 2 and abs(candidate["y"] - y) <= 2 for x, y in path):
                discovered.add(site_id)
        if not dock:
            report_fame += 1500 if site["importance"] == 100 else site["importance"] * 8
        operation = "dock" if dock else "search"
        print(f"{operation} {stop:3} {position!s:12} {len(path)-1:4} tiles, {since_port:4} since dock")
        if dock:
            since_port = 0
        legs.append({"op": operation, "id": stop, "points": turns(path)})
    sighting_fame = sum(sites[site_id]["fame"] for site_id in discovered - discovered_before)
    total = 8220 + report_fame + sighting_fame
    print(f"Projected finale: 8220 + {report_fame} + {sighting_fame} = {total}")
    assert total >= 16000
    (HERE / "fame16_helm.json").write_text(
        "[\n" + ",\n".join("  " + json.dumps(leg) for leg in legs) + "\n]\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()


