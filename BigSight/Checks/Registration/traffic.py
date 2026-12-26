import json
from pathlib import Path
import sys

from shapely.geometry import LineString

features = json.loads(Path(sys.argv[1]).read_text())["features"]


def road(index):
    points = features[index]["p"]
    return list(zip(points[::2], points[1::2]))


def lane(points, offset, speed, spacing, kind):
    curve = LineString(points).offset_curve(offset, join_style="mitre")
    coords = [[round(x, 2), round(z, 2)] for x, z in curve.coords]
    return dict(speed=speed, spacing=spacing, type=kind, points=coords)


city = (road(142)[:-1] + [(254.1, -166.2), (249.6, -164.6), (245.4, -161.4), (244, -157)]
        + road(62)[1:-1] + [(226, -172), (227, -176), (229.4, -179.6), (233.4, -181.6), (236, -182.6)]
        + road(611) + road(612)[1:] + road(268)[1:])
city[78:79] = [(142.5, 258), (142.83, 239), (142.84, 230), (141.9, 200)]
express = road(1) + road(605)[1:]
routes = [lane(city, -1.63, 9.7, 70, "local")]
for path, speed, spacing in [(express, 16.8, 91), (express[::-1], 17.6, 104)]:
    routes += [lane(path, -1.95, speed + 2.23, spacing + 15, "fast"), lane(path, -5.52, speed, spacing, "fast")]
lines = ["  " + json.dumps(r, separators=(",", ":")) for r in routes]
Path(sys.argv[2]).write_text("[\n" + ",\n".join(lines) + "\n]\n")
