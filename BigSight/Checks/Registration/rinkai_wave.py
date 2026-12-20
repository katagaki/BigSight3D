import argparse
import gzip
import json
import struct
from pathlib import Path

parser = argparse.ArgumentParser(description="Check the track 2 wall against landmarks in the March 2022 island view.")
parser.add_argument("data", type=Path)
args = parser.parse_args()
with gzip.open(args.data/"world.bin") as src:
    world = json.load(src)

triangles = []
joints = set()
for key in world["tiles"]:
    if key.rstrip("~") != "2_-9":
        continue
    with gzip.open(args.data/(key+".bin")) as tile:
        while header := tile.read(12):
            material, count, size = struct.unpack("<3I",header)
            verts = tile.read(count*32)
            indices = tile.read(size*4)
            name = world["mats"][material]["name"]
            if name not in ("rinkaiWave","dark"):
                continue
            points = list(struct.iter_unpack("<3f20x",verts))
            if name == "dark":
                for x,y,z in points:
                    if abs(z+554.095)<.005 and abs(y+8-(x-86.8)*.005-3.94)<.005:
                        joints.add(round(x-180.6,3))
            else:
                for ids in struct.iter_unpack("<3I",indices):
                    tri = [(x-180.6,y+8-(x-86.8)*.005) for x,y,z in (points[i] for i in ids) if abs(z+554.095)<.001]
                    if len(tri)==3:
                        triangles.append(tri)

# Coordinates refer to the 1960 x 625 crop at (3512, 1280), scaled to 1100 px wide.
def project(x, height):
    u = 498.17+45.208*x/(1-.03819*x)
    return u,288-.008*(u-500)+(1.4-height)*96/(1-.03819*x)


def section(u, feature):
    x = (u-498.17)/(45.208+.03819*(u-498.17))
    heights = []
    for tri in triangles:
        if (min(y for _,y in tri)<-1) != (feature=="lower"):
            continue
        for (a,h),(b,k) in zip(tri,tri[1:]+tri[:1]):
            if min(a,b)<=x<max(a,b):
                heights.append(h+(x-a)*(k-h)/(b-a))
    if not heights:
        parser.error(f"No {feature} at photo column {u}")
    height = min(heights) if feature=="curve" else max(heights)
    return project(x,height)[1]


seams = [35,65,97,132,171,214,260,312,369,662,770,895,1045]
edges = sorted(x for x in joints if -17<x<9)
if len(edges) != 2*len(seams):
    parser.error("Expected thirteen vertical panel joints around the car 10 sign.")
worst = 0
for left,right,u in zip(edges[::2],edges[1::2],seams):
    if abs(right-left-.018)>.001:
        parser.error("Incorrect shadow gap between wall panels.")
    worst = max(worst,abs(project((left+right)/2,0)[0]-u))
print(f"Maximum joint displacement {worst:.2f} px")
if worst>3:
    parser.error("Wall joints moved relative to the photographed sign.")
for feature,marks in [
    ("curve",[(48,311),(82,285),(131,271),(164,275),(198,291),(227,312),(410,319),
              (577,292),(616,276),(661,260),(715,251),(770,247),(830,250),(895,258),(958,276),(1025,299),(1090,320)]),
    ("upper",[(90,245),(149,249),(189,257),(234,270),(280,301),(330,314),(390,286)]),
    ("lower",[(610,324),(708,288),(844,306)])]:
    errors = []
    for u,v in marks:
        projected = section(u,feature)
        errors.append(abs(projected-v))
        print(f"{feature} at {u} photo {v} render {projected:.1f} px")
    print(f"Maximum {feature} displacement {max(errors):.2f} px")
    if max(errors)>5:
        parser.error(f"Wall {feature} differs from the March 2022 view by over 5 px.")
