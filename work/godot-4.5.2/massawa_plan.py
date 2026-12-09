"""Plot water-only routes used by the staged Massawa playthrough."""
import json

from fame16_plan import DATA, HERE, Chart, Image, sea_path, turns

PIERS = {
    0: (118, 358),
    2: (354, 344),
    5: (242, 370),
    18: (356, 416),
    27: (170, 312),
    57: (72, 402),
    60: (74, 546),
    61: (254, 702),
    66: (390, 762),
    67: (418, 664),
    70: (422, 734),
    72: (458, 542),
    74: (428, 528),
    76: (472, 426),
    -1: (469, 544),
    -2: (470, 544),
}
PASSAGES = {
    "bordeaux-madeira": (27, 57),
    "madeira-lisbon": (57, 0),
    "lisbon-istanbul": (0, 5, 18, 2),
    "istanbul-madeira-direct": (2, 57),
    "istanbul-lisbon": (2, 18, 5, 0),
    "lisbon-malindi": (0, 57, 60, 61, 66, 70, 67),
    "lisbon-aden": (0, 57, 60, 61, 66, 70, 67, 72),
    "madeira-aden": (57, 60, 61, 66, 70, 67, 72),
    "aden-basra": (72, 76),
    "malindi-massawa": (67, 74),
    "basra-aden": (76, 72),
    "aden-massawa": (72, 74),
    "massawa-fleet": (74, -1),
    "fleet-massawa": (-2, 74),
    "massawa-aden": (74, 72),
    "aden-lisbon": (72, 67, 70, 66, 61, 60, 57, 0),
}


def main():
    with Image.open(DATA / "world_sea_tiles.png") as image:
        chart = Chart(image)
    passages = {}
    for name, ports in PASSAGES.items():
        legs = []
        for source, destination in zip(ports, ports[1:]):
            path = sea_path(chart, PIERS[source], [PIERS[destination]])
            legs.append({"id": destination, "points": turns(path)})
            print(f"{name} {source:2} to {destination:2}: {len(path) - 1:3} tiles")
        passages[name] = legs
    passages["lisbon-madeira-long"] = [{"id": 57, "points": [(72, 358), (72, 302), (72, 402)]}]
    result = json.dumps(passages, separators=(",", ":"))
    (HERE / "massawa_helm.json").write_text(result + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()






