import json
from pathlib import Path
import sys

import shapely as sh


def pairs(row, scale=1):
    return [(x / scale, z / scale) for x, z in zip(row[::2], row[1::2])]


def flat(points):
    return [round(v) for pair in points for v in pair]


def rings(polys, minimum):
    outlines = []
    for p in polys:
        for q in sh.get_parts(sh.set_precision(p.simplify(2.5), 1)):
            if q.geom_type == "Polygon" and q.area >= minimum:
                outlines.append(flat(q.normalize().exterior.coords[:-1]))
    return sorted(outlines)


def city(context):
    bounds = sh.box(-1550, -721, 1100, 300)
    district = context["district"]
    lots = [sh.Polygon(pairs(row[2:])) for row in district["buildings"]]
    lots.extend(sh.Polygon(pairs(ring, 100)) for b in context["plateau"]["buildings"]
                if b["kind"] != "tft" for ring in b["ground"])
    lots.extend(sh.Polygon(pairs(b["p"])) for b in context["skyline"]["buildings"])
    lots = [q for q in lots if q.intersects(bounds)]
    occupied = sh.union_all(lots + [sh.box(-1170, -330, -972, -164), sh.box(-160, -558, -37, -424),
                                    sh.box(260, -540, 640, -193), sh.box(40, -575, 156, -530)])
    coverage = sh.union_all([sh.box(-1550, -721, 1100, -160), sh.box(-1550, -160, -275, 300)])
    for f in context["features"]:
        if f["k"] == "building":
            q = sh.Polygon(pairs(f["p"])).buffer(0)
            if q.area > 500 and coverage.contains(q.centroid) and not occupied.contains(q.centroid):
                lots.append(q)
    streets = [sh.Polygon(pairs(row)) for row in district["roads"]]
    streets = [q for q in streets if q.intersects(bounds) and q.area > 1500]
    rail = []
    for f in context["features"]:
        if f["k"] not in ("road", "rail") or f["w"] < (4 if f["k"] == "rail" else 8):
            continue
        line = sh.LineString(pairs(f["p"])).intersection(coverage)
        for leg in sh.get_parts(line):
            if leg.length < 28:
                continue
            if f["k"] == "rail":
                rail.append(flat(leg.simplify(2.5).coords))
            else:
                streets.append(leg.buffer(f["w"] / 2, cap_style="flat", join_style="mitre"))
    return dict(blocks=rings(sh.get_parts(sh.union_all(lots)), 390),
                asphalt=rings(streets, 320), rail=rail)


def main(context, guide):
    path = Path(guide)
    source = path.read_text()
    plan = json.loads(source)
    key = '"city": '
    if "city" in plan:
        start = source.index(key) + len(key)
        _, end = json.JSONDecoder().raw_decode(source, start)
        prefix, suffix = source[:start], source[end:]
    else:
        prefix, suffix = source.rstrip()[:-1].rstrip() + ',\n  ' + key, '\n}\n'
    data = city(json.loads(Path(context).read_text()))
    water = sh.union_all([sh.Polygon(pairs(p)) for p in plan["water"]])
    for row in data["blocks"] + plan["buildings"] + plan["yards"]:
        if sh.Polygon(pairs(row)).intersection(water).area > 0:
            raise ValueError(f"Footprint crosses the shoreline: {row}")
    sections = ['    "' + key + '": [\n      ' + ',\n      '.join(
        json.dumps(row, separators=(",", ":")) for row in rows) + '\n    ]' for key, rows in data.items()]
    path.write_text(prefix + "{\n" + ",\n".join(sections) + "\n  }" + suffix)


if __name__ == "__main__":
    main(*sys.argv[1:])
