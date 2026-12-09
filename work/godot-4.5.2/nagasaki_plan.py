"""Build replayable Godot sailing legs to earn the Nagasaki chapter gate."""
from math import ceil
import json

from fame16_plan import DATA, HERE, Chart, Image, read_json, sea_path, turns
from massawa_plan import PIERS as WESTERN_PIERS

SOURCE = (
    HERE / "massawa-bee96fde-243b-4a89-8954-a73f925ebf6a" / "slots" / "joao-manual-0.json"
)
PIERS = {
    **WESTERN_PIERS,
    **{int(port): tuple(cell) for port, cell in
       read_json(HERE.parent / "uw2-translation-qa" / "ocean-anchors.json").items()},
    **{port["id"]: tuple(port["berth"]) for port in read_json(DATA / "md_harbors.json")},
}
EXPEDITION = (
    74, 151, 74, 72, 81, 82, 83, 86, 205, 207, 208, 209, 86, 211, 224, 94,
    214, 95, 159, 96, 97, 164, 97, 160, 161, 94, 225, 227, 53, 52, 42, 44,
    30, 27,
)
CAPE = (57, 60, 61, 66, 70, 67, 72)
EAST = (72, 81, 82, 83, 86, 95, 94, 99)
PASSAGES = {
    "lisbon-nagasaki": (0, *CAPE[:-1], *EAST),
    "bordeaux-nagasaki": (27, *CAPE[:-1], *EAST),
    "aksum-nagasaki": (74, *EAST),
    "quanzhou-nagasaki": (94, 99),
    "nagasaki-lisbon": (*reversed(EAST[1:]), *reversed(CAPE), 0),
    "bordeaux-lisbon": (27, 0),
}


def sea_chart():
    with Image.open(DATA / "world_sea_tiles.png") as image:
        chart = Chart(image)
        tiles = image.getchannel("R").tobytes()
    for y in range(chart.height - 1):
        upper, lower = y * chart.width, (y + 1) * chart.width
        chart.water[lower - 1] = max(
            tiles[upper], tiles[lower - 1], tiles[lower], tiles[lower + chart.width - 1]
        ) < 128
    return chart


def expedition(chart, sites, before):
    position = PIERS[EXPEDITION[0]]
    observed = set(before["discovered_ports"]["sightings"])
    found_before = observed.copy()
    report_fame = 0
    water_distance = 0
    food_hospitality = 0
    legs = []
    group_start = 0
    for stop in EXPEDITION[1:]:
        site = sites[stop]
        dock = stop < 130
        goals = [PIERS[stop]] if dock else chart.approaches(site["x"], site["y"])
        path = sea_path(chart, position, goals)
        position = path[-1]
        water_distance += len(path) - 1
        for site_id, candidate in sites.items():
            if site_id in observed or candidate["known"] or candidate["locked"]:
                continue
            if any(abs(candidate["x"] - x) <= 2 and abs(candidate["y"] - y) <= 2 for x, y in path):
                observed.add(site_id)
        if not dock:
            importance = site["importance"]
            report_fame += 1500 if importance == 100 else 8 * importance
            food_hospitality += max(0, (importance - 42) // 5 + 1) * 2
        print(f"{stop:3} {position!s:12} {len(path)-1:4} tiles; underway {water_distance:4}, meals {food_hospitality}")
        legs.append({"id": stop, "points": turns(path)})
        if dock:
            ration = ceil((ceil(water_distance / (48 * 0.654)) + 1) * 0.4)
            required_water = ration + 2
            required_food = ration + food_hospitality + 2
            assert required_water + required_food <= 80, (stop, required_water, required_food)
            legs[group_start]["water_goal"] = max(required_water, min(40, 80 - required_food))
            group_start = len(legs)
            water_distance = 0
            food_hospitality = 0
    sighting_fame = sum(sites[site_id]["fame"] for site_id in observed - found_before)
    total = 22005 + report_fame + sighting_fame
    print(f"Projected Bordeaux fame: 22005 + {report_fame} + {sighting_fame} = {total}")
    assert total >= 30000
    return legs


def main():
    chart = sea_chart()
    sites = {site["id"]: site for name in ("adventure_ports.json", "adventure_villages.json")
             for site in read_json(DATA / name)}
    all_legs = {"fame-expedition": expedition(chart, sites, read_json(SOURCE)["game"])}
    for name, ports in PASSAGES.items():
        all_legs[name] = [
            {"id": destination, "points": turns(sea_path(chart, PIERS[source], [PIERS[destination]]))}
            for source, destination in zip(ports, ports[1:])
        ]
    (HERE / "nagasaki_helm.json").write_text(
        json.dumps(all_legs, separators=(",", ":")) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()



