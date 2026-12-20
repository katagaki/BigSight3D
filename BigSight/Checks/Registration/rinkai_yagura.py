import argparse
import gzip
import json
from itertools import groupby
from pathlib import Path
from statistics import median

from PIL import Image

from rinkai_photo import rectify

parser = argparse.ArgumentParser(description="Compare the Yagura lower lift entrance with the June 2022 approach.")
parser.add_argument("data", type=Path)
parser.add_argument("photo", type=Path)
parser.add_argument("views", nargs=2, type=Path)
args = parser.parse_args()
photo = Image.open(args.photo).convert("RGB")
if photo.size != (573,371):
    parser.error("Use the original 573 × 371 lift photo.")
face = rectify(photo, [(215,88),(299,92),(297,313),(218,320)], 900, 2017)


def tint(x,y):
    red, green, _ = face.getpixel((x,y))
    return red-green


with gzip.open(args.data/"world.bin") as stream:
    world = json.load(stream)
lift, = [l for l in world["lifts"] if abs(l["center"][0]-9.85)<.001 and abs(l["center"][1]+234.5)<.001]
if len(lift["doors"]) != 2 or abs(lift["stops"][1]-5.6)>.001:
    parser.error("Expected the Yagura through lift.")
for index, width in enumerate([.9, 1.56]):
    feet = sorted((part for part in lift["doors"][index] if part["matrix"][13]-lift["stops"][index]<.4),
                  key=lambda part:part["matrix"][12])
    if len(feet)!=2 or any(abs(part["size"][2]-width/2)>.001 or
                           abs(part["matrix"][12]-lift["center"][0]-side*width/4)>.001
                           for side, part in zip([-1,1], feet)):
        parser.error(f"Incorrect Yagura door span at landing {index}")
panes = sorted((p for p in lift["doors"][0] if 0<p["alpha"]<1), key=lambda p:-p["matrix"][12])
if len(panes)!=2:
    parser.error("Expected two lower landing panes.")
for cx, pane in zip([235,640], panes):
    cols = [x for x in range(cx-160,cx+160) if median(tint(x,y) for y in range(470,1400,12))<3]
    rows = [y for y in range(215,1670) if median(tint(x,y) for x in range(cx-78,cx+78,3))<3]
    ref = min(cols), min(rows), max(cols)+1, max(rows)+1
    x, y, z = pane["matrix"][12:15]
    _, h, w = pane["size"]
    if abs(z+236)>.001 or abs(pane["matrix"][8])<.999:
        parser.error("Lower panes must face the covered walk.")
    u, v = 450+(lift["center"][0]-x)*1000, (2.13-y)*1000
    model = tuple(round(n) for n in (u-w*500,v-h*500,u+w*500,v+h*500))
    shift = max(abs(a-b)/size for a,b,size in zip(ref,model,[900,2017,900,2017]))
    print(f"Pane edges in rectified door photo {ref}, model {model}, maximum displacement {shift:.2%}")
    if shift>.02:
        parser.error("Yagura glazing outside 2% of the corresponding opening axis.")

for path in args.views:
    view = Image.open(path).convert("RGB")
    width, height = view.size
    def glass(x):
        red, green, blue = view.getpixel((x, round(.46*height)))
        return blue-red > 6 and green > red and blue<150
    strips = [len(list(group)) for matched,group in groupby(range(round(.45*width),round(.55*width)),glass) if matched]
    if len([n for n in strips if .017*width < n < .04*width])!=2:
        parser.error(f"Expected two separate visible windows in {path}")
    print(f"{path.parent.name} both closed landing windows visible")
