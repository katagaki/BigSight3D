import argparse
import gzip
import json
import struct
from pathlib import Path

from PIL import Image

parser = argparse.ArgumentParser(description="Check the R03 boarding strips against the numbered platform doors.")
parser.add_argument("data", type=Path)
parser.add_argument("photo", type=Path, help="Original 1200 by 800 car 6 photograph")
parser.add_argument("--island", type=Path, help="March 2022 platform photograph for the car 10 paving")
args = parser.parse_args()
with gzip.open(args.data / "world.bin") as file:
    world = json.load(file)


def headers():
    for key in world["tiles"]:
        if not key.rstrip("~").endswith("_-9"):
            continue
        with gzip.open(args.data / (key+".bin")) as tile:
            while record := tile.read(12):
                index, count, size = struct.unpack("<3I", record)
                vertices = tile.read(count*32)
                indices = tile.read(size*4)
                name = world["mats"][index]["name"]
                if name not in ("rinkaiQueue1", "rinkaiQueue2"):
                    continue
                points = list(struct.iter_unpack("<8f", vertices))
                for a, b, c in struct.iter_unpack("<3I", indices):
                    left, lower, right = points[a], points[b], points[c]
                    if left[7] >= .5 or lower[6] != 0:
                        continue
                    yield name, left, lower, right


def label_edges(image):
    gray = image.convert("L")
    for name, channel, bounds, threshold, light in [
        ("TWR", gray, (10,6,132,40), 163, True),
        ("number field", image.getchannel("R"), (135,11,350,37), 190, True),
        ("Japanese", gray, (169,12,250,40), 179, False),
        ("English", gray, (251,19,311,40), 184, False),
    ]:
        box = channel.crop(bounds).point(lambda v: 255 if (v>threshold)==light else 0).getbbox()
        if not box:
            parser.error(f"Missing {name} in car 6 strip.")
        yield name, (bounds[0]+box[0], bounds[0]+box[2])


source = Image.open(args.photo)
if source.size != (1200,800):
    parser.error("Expected the original car 6 photograph.")
reference = source.transform((420,48), Image.Transform.QUAD,
                             (773,783,777,796,1159.375,797.75,1150.125,783.875), Image.Resampling.BICUBIC)
expected = dict(label_edges(reference))
strips = list(headers())
for name, side in [("rinkaiQueue1", 1), ("rinkaiQueue2", -1)]:
    material = next(m for m in world["mats"] if m["name"] == name)
    image = Image.open(args.data / material["image"]).convert("RGBA")
    if image.size != (1440,1280):
        parser.error(f"{name} number strips lost resolution.")
    numbers = set()
    for car in range(10):
        y = 10+car*68
        first = image.crop((40,y,520,y+48))
        second = image.crop((920,y,1400,y+48))
        if first.tobytes() != second.tobytes() or first.getchannel("A").getextrema()[0] < 250:
            parser.error(f"{name} car {car+1} requires two matching opaque headers.")
        if car == 5 and side < 0:
            for label, bounds in label_edges(second):
                offset = max(abs(a-b) for a, b in zip(expected[label], bounds))
                print(f"Track 2 car 6 {label} photo {expected[label]} model {bounds} offset {offset}/420 px")
                if offset > 420*.02:
                    parser.error(f"Car 6 {label} displaced by over 2% of the visible strip.")
        numbers.add(first.crop((160,8,205,38)).tobytes())
    if len(numbers) != 10:
        parser.error(f"{name} missing distinct number graphics.")
    panels = [s["matrix"][12] for s in world["signs"] if abs(s["size"][0]-.316)<.001
              and -554<s["matrix"][14]<-536 and (s["matrix"][14]+545.25)*side>0]
    panels.sort()
    row = sorted((a,b,c) for mat,a,b,c in strips if mat == name)
    if len(panels) != 80 or len(row) != 40:
        parser.error(f"{name} expected 80 panels and 40 pairs of floor labels.")
    for door, (a,b,c) in enumerate(row):
        x = (a[0]+c[0])/2
        l,r = panels[door*2:door*2+2]
        if abs(x-(l+r)/2) > .002 or abs((a[0]-c[0])*side-3.6) > .002 or abs((a[2]-b[2])*side-.12) > .002:
            parser.error(f"{name} misplaced or reversed strip at x={x:.3f}.")
        y = 10+68*(door//4)
        if a[6] != 0 or c[6] != 1 or abs(1280*a[7]-y)>.01 or abs(1280*c[7]-y-48)>.01:
            parser.error(f"{name} wrong artwork row at x={x:.3f}.")
    print(f"PASS {name} 80 boarding labels facing the correct way at 40 numbered doorways")


def island_floor():
    from PIL import ImageStat
    from rinkai_photo import projection

    image = Image.open(args.island).convert("RGB")
    if image.size != (5472,3648):
        parser.error("Use the full March 2022 platform photograph.")
    corners = [(630,47),(1218,26),(1413,120),(620,157)]
    a,b,c,d,e,f,g,h = projection([(x*5472/1580,2650+y*998/288) for x,y in corners],800,400)
    left,top = 500,2100
    scale = 1-g*left-h*top
    matrix = tuple(value/scale for value in (a,b,c-left*a-top*b,d,e,f-left*d-top*e,g,h))
    floor = image.transform((1500,2700),Image.Transform.PERSPECTIVE,matrix,Image.Resampling.BICUBIC)
    gray = floor.convert("L")

    def pier(bottom):
        return max(y for y in range(bottom-60,bottom+40)
                   if gray.crop((905,y,975,y+1)).getextrema()[0]<115)

    def light(x,y):
        return ImageStat.Stat(gray.crop((x-25,y-25,x+25,y+25))).mean[0]

    span = pier(2070)-pier(840)
    pitch = 5*100/span
    tile = next(m for m in world["mats"] if m["name"]=="rinkaiTile")
    sx,sz,tx,tz = tile["uv"]
    print(f"Column spacing {span/100:.2f} tiles, inferred pitch {pitch*1000:.1f} mm, model {1000/sx:.1f} mm")
    if max(abs(1/s/pitch-1) for s in (sx,sz))>.02:
        parser.error("Platform tile pitch differs from the 5 m column spacing by over 2%.")
    for x in (550,1350):
        for y in range(1350,2551,400):
            if min(light(x,y-100),light(x,y-200))-light(x,y)<9:
                parser.error(f"Expected darker paving at {x},{y}")

    base = set()
    accents = set()
    lanes = {"rinkaiQueue1": [], "rinkaiQueue2": []}
    labels = []
    for key in world["tiles"]:
        if not key.rstrip("~").endswith("_-9"):
            continue
        with gzip.open(args.data / (key+".bin")) as file:
            while record := file.read(12):
                material,count,size = struct.unpack("<3I",record)
                vertices = file.read(count*32)
                ids = file.read(size*4)
                name = world["mats"][material]["name"]
                if name=="dark" and key.startswith("2_"):
                    for x,y,z,*_ in struct.iter_unpack("<8f",vertices):
                        if 180<x<181.2 and -546.8<z<-545.9 and abs(y+8-(x-86.8)*.005)<.001:
                            base.add(round(x,4))
                if name not in ("rinkaiAccent","rinkaiQueue1","rinkaiQueue2","rinkaiWomen"):
                    continue
                points = list(struct.iter_unpack("<8f",vertices))
                for tri in struct.iter_unpack("<3I",ids):
                    p,q,r = (points[i] for i in tri)
                    if name=="rinkaiAccent":
                        if p[4]<.99:
                            continue
                        x = (min(p[0],q[0],r[0])+max(p[0],q[0],r[0]))/2
                        z = (min(p[2],q[2],r[2])+max(p[2],q[2],r[2]))/2
                        if abs((x*sx+tx)%1-.5)>.01 or abs((z*sz+tz)%1-.5)>.01:
                            parser.error("Accent straddles a grout line.")
                        accents.add((round(x,2),round(z,2)))
                    elif name=="rinkaiWomen":
                        labels.append(max(p[0],q[0],r[0])-min(p[0],q[0],r[0]))
                    elif p[7]>.5 and q[6]==0:
                        lanes[name].append(abs(p[2]-q[2]))
    if not base or abs(max(base)-min(base)-.73)>.002:
        parser.error("Missing car 10 column foot")
    expected = max(base)+(2150-pier(2070))*5/span
    for z in (-548,-544.8):
        row = sorted(x for x,v in accents if abs(v-z)<.01 and 174<x<186)
        if not row or min(abs(x-expected) for x in row)>.1:
            parser.error(f"Grey tile at {z} displaced by over 2% of the column spacing")
        if len(row)!=7 or any(abs((b-a)*sx-4)>.01 for a,b in zip(row,row[1:])):
            parser.error(f"Expected four-tile repeats near car 10 at {z}, got {row}")

    def extent(x,y,w,h,match):
        pixels = [(i,j) for i in range(x,x+w) for j in range(y,y+h) if match(*floor.getpixel((i,j)))]
        if not pixels:
            parser.error("Missing boarding paint in rectified photograph")
        xs,ys = zip(*pixels)
        return max(xs)-min(xs)+1,max(ys)-min(ys)+1

    length,_ = extent(200,2120,310,60,lambda r,g,b:g-r>20 and b-r>15)
    _,width = extent(375,2200,105,210,lambda r,g,b:r-g>35 and b-g>10)
    _,arrow = extent(270,2490,170,170,lambda r,g,b:r-b>55 and g-b>35)

    def compare(label, pixels, measured, count):
        if len(measured)!=count:
            parser.error(f"Expected {count} measurements for {label}")
        estimate = pixels*5/span
        error = max(abs(value/estimate-1) for value in measured)
        print(f"{label} inferred {estimate*1000:.1f} mm, model {measured[0]*1000:.1f} mm, max difference {error:.2%}")
        if error>.02:
            parser.error(f"{label} differs from the car 10 estimate by over 2%.")

    for name,depths in lanes.items():
        mat = next(m for m in world["mats"] if m["name"]==name)
        body = Image.open(args.data / mat["image"]).getchannel("A").crop((0,704,1440,1256))
        for start in (40,920):
            paint = body.crop((start,0,start+480,552)).getbbox()
            if not paint or paint[1]!=0:
                parser.error("Missing queue paint at the number strip")
            compare(name+(" left lane" if start==40 else " right lane"),length,[.12+depth*paint[3]/552 for depth in depths],40)
        box = body.crop((530,0,910,552)).getbbox()
        if not box:
            parser.error("Missing alighting arrow")
        compare(name+" yellow square",arrow,[(box[2]-box[0])*3.6/1440]+
                [depth*(box[3]-box[1])/552 for depth in depths],41)
    compare("Car 10 label width",width,labels,16)


if args.island:
    island_floor()
