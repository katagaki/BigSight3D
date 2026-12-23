"""Add the Daiba skyline outlines to the Mac context. See Checks/README.md."""
import json
from pathlib import Path
import sys

import numpy as np

from ariake import angle, east, north, project

# OpenStreetMap way, finish and roof height where the way has no tag.
TOWERS = {
    149120161: ("residential", None), 149120168: ("residential", None),
    149126721: ("residential", None), 149126751: ("residential", None),
    149124414: ("office", None), 149124428: ("office", None), 149124415: ("office", None),
    171300259: ("podium", 22), 287770734: ("studio", None),
}


def local(nodes):
    y, x = project.transform([n["lat"] for n in nodes], [n["lon"] for n in nodes])
    x, y = np.array(x) - east, np.array(y) - north
    c, s = np.cos(angle), np.sin(angle)
    return np.stack([c*x + s*y - 143.3, s*x - c*y - 275.3], axis=1)


def main(export, context):
    ways = {e["id"]: e for e in json.loads(Path(export).read_text())["elements"] if e["type"] == "way"}
    buildings = []
    for key, (kind, height) in TOWERS.items():
        way = ways[key]
        outline = np.rint(local(way["geometry"])[:-1]*10)/10
        buildings.append(dict(id=key, t=kind, h=height or float(way["tags"]["height"]),
                              p=outline.flatten().tolist()))
    path = Path(context)
    before, marker, after = path.read_text().partition(',\n"plateau":')
    assert marker, "Run ariake.py first"
    before = before.split(',\n"skyline":')[0]
    payload = dict(source="OpenStreetMap contributors, ODbL", buildings=buildings)
    path.write_text(before + ',\n"skyline":' + json.dumps(payload, separators=(",", ":")) + marker + after)


if __name__ == "__main__":
    main(*sys.argv[1:])
