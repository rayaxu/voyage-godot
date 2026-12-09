"""Build genuine North Sea and Atlantic exploration routes for Ernst QA."""
import json

from math import ceil

from fame16_plan import HERE, DATA, read_json, sea_path, turns
from nagasaki_plan import sea_chart

REGISTRY = {harbor["id"]: tuple(harbor["berth"]) for harbor in read_json(DATA / "md_harbors.json")}
ROUTES = {
    "atlas-expedition": (33, 27, 0, 57, 60, 61, 66, 70, 149, 70, 150, 69, 72, 74, 151, 74,
                         72, 81, 153, 81, 82, 83, 86, 156, 86, 95, 159, 95, 86, 83, 82, 81, 72, 70, 66, 61, 60, 57, 0, 27, 33),
    "royal-america": (57, 56, 42, 45, 172, 45, 56, 178, 56, 177, 56, 182, 56, 52, 53, 185, 53, 52, 56, 42, 45, 54, 43, 47,
                      50, 55, 44, 173, 44, 56, 57, 0, 27, 33),
    "royal-asia": (33, 27, 0, 57, 60, 61, 66, 70, 72, 81, 82, 83, 86, 93, 202, 93,
                   84, 211, 84, 214, 95, 94, 160, 94, 95, 86, 83, 82, 81, 72,
                   70, 66, 61, 60, 57, 0, 27, 33),
    "royal-more": (33, 27, 0, 57, 60, 64, 141, 64, 140, 64, 65, 61, 66, 147, 66, 70,
                   72, 81, 82, 83, 86, 93, 205, 93, 84, 207, 208, 209, 84, 224, 84, 95, 94, 164, 94, 95,
                   86, 83, 82, 81, 72, 70, 66, 61, 60, 57, 0, 27, 33),
    "academy-americas": (57, 53, 186, 53, 52, 56, 180, 181, 56, 44, 220, 44, 221, 44, 222, 44, 56,
                         53, 188, 189, 190, 46, 192, 46, 194, 195, 199, 201, 46,
                         227, 225, 84, 94, 219, 94, 161, 94, 95, 86, 83, 82, 81, 72, 70, 66, 61, 60, 57, 0, 27, 33),
    "academy-north": (33, 40, 218, 40, 37, 30, 217, 30, 27, 33),
    "seek-zipang": (57, 60, 61, 66, 70, 72, 81, 82, 83, 86, 95),
    "to-nagasaki": (95, 94, 99),
    "to-chang-an": (99, 97),
    "academy-survey": (
        33, 27, 0, 57, 53, (2020, 980), (2130, 980), (50, 980), (220, 980), (450, 980), 66,
        (465, 1048), (675, 1048), (900, 1048), (1130, 1048), (1420, 1048), (1650, 1048), 46,
        (1630, 938), (1150, 938), (870, 938), (670, 938), (490, 938), 66,
        (430, 866), (600, 866), (800, 866), (1000, 866), (1250, 866), (1560, 866), 46,
        (1740, 746), (1460, 742), (1300, 666), (1100, 666), (1500, 590), (1660, 552), 46,
        53, 52, 56, 57, 0, 27, 33,
    ),
    "atlas-pier": (33, 27, 0, 57),
    "first-chart": (33, 41, 36, 37, 40, 37, 33),
    "paula-expedition": (33, 29, 130, 30, 27, 0, 57, 60, 64, 65, 61, 65, 60, 57, 26, 1, 6, 3, 7, 8, 9, 27, 33),
}


def main():
    chart = sea_chart()
    villages = {row["id"]: row for row in read_json(DATA / "adventure_villages.json")}
    passages = {}
    for key, route in ROUTES.items():
        position = REGISTRY[route[0]]
        legs = []
        sailors = {"royal-asia": 11, "royal-more": 11, "academy-americas": 4,
                   "academy-north": 3, "academy-survey": 3}.get(key, 20)
        departure_crew = sailors
        length, hospitality, departure = 0, 0, 0
        for stop in route[1:]:
            if isinstance(stop, tuple):
                x, y = stop
                goals = [stop] if chart.water[chart.index(x, y)] else chart.approaches(x, y)
            elif stop in REGISTRY:
                goals = [REGISTRY[stop]]
            else:
                item = villages[stop]
                goals = chart.approaches(item["x"], item["y"])
            path = sea_path(chart, position, goals)
            position = path[-1]
            length += len(path) - 1
            if not isinstance(stop, tuple) and stop not in REGISTRY:
                hospitality += max(0, (item["importance"] - 42) // 5 + 1) * 2
                if item["kind"] in (1, 5):
                    sailors -= sailors * 29 // 100
            legs.append({"id": -1 if isinstance(stop, tuple) else stop, "points": turns(path)})
            if stop in REGISTRY:
                rations = ceil((ceil(length / 31) + 1) * (departure_crew + 1) / 10)
                if rations * 2 + hospitality > 80:
                    print(f"Supply warning: {key} to {stop}, {length} tiles, {hospitality} hospitality barrels")
                legs[departure]["water_goal"] = min(40, 80 - rations - hospitality - 2)
                departure_crew = sailors
                length, hospitality, departure = 0, 0, len(legs)
            print(key, stop, position, len(path) - 1)
        passages[key] = legs
    (HERE / "ernst_run_helm.json").write_text(json.dumps(passages) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
