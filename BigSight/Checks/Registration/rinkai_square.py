import argparse
import gzip
import json
from math import asinh, cos, pi, radians, sin, tan
from pathlib import Path

from PIL import Image, ImageDraw

parser = argparse.ArgumentParser(description="Compare promenade planter occupancy with GSI level 18 aerial tiles.")
parser.add_argument("data", type=Path)
parser.add_argument("tiles", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()


def pixel(x, z):
    a = radians(33.7)
    x, z = x+143.3, z+275.3
    lon = 139.79106585+(cos(a)*x+sin(a)*z)/90580
    lat = 35.63112976+(sin(a)*x-cos(a)*z)/110950
    return (lon/360+.5)*2**26-232864*256, (1-asinh(tan(radians(lat)))/pi)*2**25-103269*256


tiles = Image.new("RGB",(512,512))
for i in range(2):
    for j in range(2):
        tile = Image.open(args.tiles / f"{232864+i}-{103269+j}.jpg")
        if tile.size != (256,256):
            parser.error("Expected 256 pixel GSI tiles.")
        tiles.paste(tile,(256*i,256*j))
a,b = pixel(-40,-540)
c,d = pixel(-39.75,-540)
e,f = pixel(-40,-539.75)
grid = tiles.transform((320,400),Image.Transform.AFFINE,
                       (c-a,e-a,a+432*(e-a),d-b,f-b,b+432*(f-b)),Image.Resampling.BICUBIC)
gray = grid.convert("L")
sheet = grid.resize((640,800),Image.Resampling.BICUBIC)
draw = ImageDraw.Draw(sheet)
with gzip.open(args.data/"world.bin") as file:
    groups = json.load(file)["station"]["trees"]
trees = [(m[12],m[14]) for group in groups for m in group if abs(m[12])<=31 and -428<=m[14]<=-348]
mismatch = []
for z in range(-428,-347,10):
    for x in range(-30,31,10):
        u,v = (x+42)*4,(z+434)*4
        # The patch includes the crown and its shadow, displaced from the trunk.
        patch = gray.crop((u-13,v-12,u+13,v+12))
        occupied = sum(patch.histogram()[:145]) > .15*patch.width*patch.height
        models = [(tx,tz) for tx,tz in trees if abs(tx-x)<5 and abs(tz-z)<5]
        if len(models)!=int(occupied):
            mismatch.append((x,z))
        if occupied or models:
            color = "#ff5636" if (x,z) in mismatch else "#45ffdc"
            draw.rectangle((2*u-26,2*v-24,2*u+26,2*v+24),outline=color,width=2)
            for tx,tz in models:
                i,j = (tx+40)*8,(tz+432)*8
                draw.ellipse((i-4,j-4,i+4,j+4),fill=color)
sheet.save(args.output)
print(f"Promenade square, {len(trees)} modeled trees, {len(mismatch)} mismatched cells out of 63")
if mismatch:
    parser.error(f"Check planting at {mismatch}")
