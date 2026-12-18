"""Append station-side LOD2 exteriors to the Mac context. See Checks/README.md."""
import json
import math
from pathlib import Path
import sys
import zipfile

from lxml import etree
import numpy as np
from pyproj import Transformer
import shapely as sh

# EPSG:6677 returns northing then easting. Rotate onto the East Hall axes,
# then set the centre of the Conference Tower's four roof quadrants to (0.8,0).
project = Transformer.from_crs(6668, 6677)
north, east = project.transform(35.63112976004524, 139.79106584867122)
angle = math.radians(33.7)
c, s = math.cos(angle), math.sin(angle)


def points(ring):
    p = np.fromstring(ring.findtext(".//{*}posList"), sep=" ").reshape(-1, 3)
    y, x = project.transform(p[:, 0], p[:, 1])
    x -= east
    y -= north
    return np.stack([c*x+s*y-143.3, s*x-c*y-275.3, p[:, 2]], axis=1)


def triangles(polygon, equipment):
    # Triangulate in the dominant plane so walls and roof openings survive.
    outside = points(polygon.find("{*}exterior"))
    normal = np.cross(outside[:-1], outside[1:]).sum(axis=0)
    if np.linalg.norm(normal) < (4 if equipment else 0.005):
        return
    axis = abs(normal).argmax()
    dims = [i for i in range(3) if i != axis]
    origin = outside[0]
    holes = [points(r)[:, dims] for r in polygon.findall("{*}interior")]
    face = sh.Polygon(outside[:, dims], holes)
    if not face.is_valid:
        face = face.buffer(0)
    for tri in sh.constrained_delaunay_triangles(face).geoms:
        v = np.zeros((3, 3))
        v[:, dims] = np.array(tri.exterior.coords)[:3]
        v[:, axis] = origin[axis] - (v[:, dims]-origin[dims]) @ normal[dims]/normal[axis]
        if np.dot(np.cross(v[1]-v[0], v[2]-v[0]), normal) < 0:
            v = v[::-1]
        yield v


# West channel, TFT west wing and the stepped skyline behind the station.
# The two hotel towers and low connecting structure are separate solids.
CHANNEL = {
    "de5fab78": "channelTower", "a34157f2": "channelTower",
    "68d0f946": "channelBase", "4d5738e4": "tft",
    "7b6967b9": "twinOffice", "8cb7519e": "twinOffice",
    "ec2d0546": "channelOffice", "b09ba112": "channelOffice",
    "d014b4f6": "channelOffice", "863ad918": "channelOffice",
    "7c297bab": "channelOffice",
}


def extract(building):
    key = building.get("{http://www.opengis.net/gml}id")
    outline = sh.Polygon(points(building.find(".//{*}lod0RoofEdge"))[:, :2]).buffer(0)
    height = float(building.findtext("{*}measuredHeight") or 0)
    if key[5:13] in CHANNEL:
        kind = CHANNEL[key[5:13]]
    elif key.startswith("bldg_f51440fd"):
        kind = "frontier"
    elif key.startswith("bldg_a8336343"):
        kind = "tft"
    elif (-1450 < outline.bounds[1] < -620 and outline.area > 1300
          and abs(outline.centroid.x) < 900 and height > 40):
        kind = "residential" if int(building.findtext("{*}storeysAboveGround")) >= 25 else "office"
    else:
        return
    ground = [points(g) for g in building.findall(".//{*}GroundSurface//{*}exterior")]
    base = np.vstack(ground)[:, 2].min()
    vertices = {}
    groups = [[], [], []]
    for group, tag in enumerate(["WallSurface", "RoofSurface", "BuildingInstallation"]):
        for polygon in building.findall(".//{*}"+tag+"//{*}Polygon"):
            for tri in triangles(polygon, group == 2):
                tri[:, 2] -= base
                coords = np.rint(tri[:, [0, 2, 1]]*100).astype(int).tolist()
                ids = [vertices.setdefault(tuple(v), len(vertices)) for v in coords]
                if len(set(ids)) == 3:
                    groups[group].extend(ids)
    footprints = []
    for g in ground:
        poly = sh.Polygon(g[:, :2]).simplify(0.15)
        footprints.append(np.rint(np.array(poly.exterior.coords)[:-1]*100).astype(int).flatten().tolist())
    return dict(id=key, kind=kind, ground=footprints, cm=[a for v in vertices for a in v], faces=groups)


def main(archive, context):
    path = Path(context)
    original = path.read_text().rstrip()
    buildings = []
    with zipfile.ZipFile(archive) as data:
        for tile in (3652, 3653, 3662, 3663):
            with data.open(f"udx/bldg/5339{tile}_bldg_6697_op.gml") as f:
                for _, obj in etree.iterparse(f, tag="{*}Building", events=["end"], huge_tree=True):
                    if obj.find(".//{*}lod0RoofEdge") is not None:
                        result = extract(obj)
                        if result:
                            buildings.append(result)
                    obj.clear()
    assert len(buildings) == 15 + len(CHANNEL)
    source = "MLIT Project PLATEAU, Koto-ku 2023, pref CityGML v2, modified and triangulated. https://www.geospatial.jp/ckan/dataset/plateau-13108-koto-ku-2023"
    marker = ',\n"plateau":'
    base = original.split(marker)[0] if marker in original else original[:-1]
    assert "plateau" not in json.loads(base+"}")
    payload = dict(source=source, buildings=buildings)
    path.write_text(base+marker+json.dumps(payload, separators=(",", ":"))+"}\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
