import json
from pathlib import Path
import sys
import zipfile

from lxml import etree
import shapely as sh

from ariake import points

tiles = (3641, 3642, 3643, 3644, 3651, 3652, 3653, 3654, 3655, 3662, 3663, 3664, 3665,
         3672, 3673, 3674, 3675, 3683, 3684, 3685, 3693, 3694)


def polygons(data, layer, tag, surface):
    for tile in tiles:
        name = f"udx/{layer}/5339{tile}_{layer}_6697_op.gml"
        if name not in data.namelist():
            continue
        with data.open(name) as stream:
            for _, obj in etree.iterparse(stream, tag="{*}" + tag, events=["end"], huge_tree=True):
                for ring in obj.findall(".//{*}" + surface + "//{*}exterior"):
                    if ring.find(".//{*}posList") is not None:
                        p = sh.Polygon(points(ring)[:, :2]).buffer(0)
                        for part in sh.get_parts(p):
                            if part.area >= 12:
                                yield obj, part
                obj.clear()


def flat(q):
    return [v for x, z in q.exterior.coords[:-1] for v in (round(x, 1), round(z, 1))]


def district(data, context):
    known = {b["id"] for b in context["plateau"]["buildings"]}
    north = sh.box(-665, -1498, 1499, -649)
    aomi = sh.box(-1499, -1480, -901, -111)
    east = sh.box(850, -509, 1495, -335)
    west = sh.box(-934, 8, -461, 1135)
    south = sh.box(174, 220, 488, 728)
    coast = sh.Polygon([(174, 220), (489, 220), (488, 399), (390, 729), (174, 729)])
    zone = sh.union_all([north, east, west, aomi, south.intersection(coast)])
    blocked = [sh.Polygon(list(zip(f["p"][::2], f["p"][1::2]))).buffer(0)
               for f in context["features"] if f["k"] == "building"]
    blocked += [sh.Polygon([(x / 100, z / 100) for x, z in zip(g[::2], g[1::2])]).buffer(0) for b in context["plateau"]["buildings"] for g in b["ground"]]
    blocked += [sh.Polygon(list(zip(b["p"][::2], b["p"][1::2]))).buffer(0) for b in context["skyline"]["buildings"]]
    blocked += [sh.box(-1157, -318, -970, -175), sh.box(-551, 552, -462, 876), sh.box(-540, -9, -448, 108),
                sh.box(993, -339, 1216, -185)]
    existing = sh.union_all(blocked)
    sh.prepare(existing)
    sh.prepare(zone)
    buildings = []
    for obj, outline in polygons(data, "bldg", "Building", "lod0RoofEdge"):
        key = obj.get("{http://www.opengis.net/gml}id")
        height = float(obj.findtext("{*}measuredHeight") or 0)
        if key in known or height < 3 or outline.area < 105 or not zone.covers(outline):
            continue
        if existing.intersects(outline) and existing.intersection(outline).area > 0.04 * outline.area:
            continue
        q = outline.simplify(0.68)
        category = obj.findtext("{*}usage")
        style = 2 if category in ("411", "412") else 1 if category in ("401", "402", "422") else 0
        buildings.append([round(height, 1), style, *flat(q)])
    road_zone = sh.union_all([zone, sh.box(179, -664, 1480, -548), sh.box(665, -548, 1455, -506),
                              sh.box(-940, 30, -453, 1135), sh.box(747, -552, 845, -354)])
    sh.prepare(road_zone)
    roads = []
    for _, outline in polygons(data, "tran", "Road", "lod1MultiSurface"):
        if not road_zone.intersects(outline):
            continue
        for q in sh.get_parts(outline.intersection(road_zone)):
            if q.geom_type == "Polygon" and q.area > 21:
                roads.append(flat(q.simplify(0.45)))
    return dict(buildings=buildings, roads=roads)


def main(archive, context):
    path = Path(context)
    marker = ',\n"district":'
    prefix = path.read_text().strip()
    prefix = prefix.split(marker)[0] if marker in prefix else prefix[:-1]
    with zipfile.ZipFile(archive) as data:
        result = district(data, json.loads(prefix + "}"))
    path.write_text(prefix + marker + json.dumps(result, separators=(",", ":")) + "}\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
