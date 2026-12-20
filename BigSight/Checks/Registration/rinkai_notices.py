import argparse
import gzip
import json
from pathlib import Path

from PIL import Image, ImageChops

parser = argparse.ArgumentParser(description="Compare platform-door labels with the car 6 photograph.")
parser.add_argument("data", type=Path)
parser.add_argument("photo", type=Path)
parser.add_argument("--views", nargs=2, type=Path, metavar=("NATIVE", "WEB"))
args = parser.parse_args()
source = Image.open(args.photo).convert("RGB")
if source.size != (1200, 800):
    parser.error("Use the original car 6 photograph.")
header = source.crop((1057, 395, 1151, 449)).resize((632, 360), Image.Resampling.BICUBIC)


def landmarks(image):
    gray = image.convert("L")
    for name, region in [
        ("car", (18, 24, 166, 201)), ("door", (260, 35, 368, 201)),
        ("English", (15, 203, 505, 269)), ("train strip", (10, 274, 502, 317)),
    ]:
        bounds = gray.crop(region).point(lambda v: 255 if v < 155 else 0).getbbox()
        if not bounds:
            parser.error(f"Missing {name}")
        yield name, tuple(a+b for a, b in zip(bounds, region[:2]*2))


with gzip.open(args.data/"world.bin") as stream:
    labels = [s for s in json.load(stream)["signs"]
              if abs(s["size"][0]-.316) < .001 and -551 < s["matrix"][14] < -537]
reference = dict(landmarks(header))
digits = {}
for track in (1, 2):
    row = sorted((s for s in labels if (s["matrix"][14] < -545.25) == (track == 2)),
                 key=lambda s: s["matrix"][12])
    if len(row) != 80:
        parser.error(f"Expected 80 labels on track {track}")
    for i, label in enumerate(row):
        car, door = i//8+1, i//2 % 4+1
        info = i % 2 == (track == 1)
        image = Image.open(args.data/label["image"]).convert("RGB")
        if image.size != (632, round(label["size"][1]*2000)):
            parser.error(f"Unexpected notice size {image.size}")
        digit = image.crop((262, 57, 373, 192)).convert("L").point(lambda v: 255 if v < 128 else 0)
        if not digit.getbbox() or digits.setdefault(door, digit.tobytes()) != digit.tobytes():
            parser.error(f"Inconsistent door number at track {track} car {car} door {door}")
        strip = image.crop((0, 312, 500, 344))
        red = ImageChops.subtract(strip.getchannel("R"), strip.getchannel("G"))
        pointer = red.point(lambda v: 255 if v > 70 else 0).getbbox()
        expected = 52+46*(car-1 if track == 2 else 10-car)
        if not pointer or abs((pointer[0]+pointer[2])/2-expected) > 2:
            parser.error(f"Track {track} car {car} door {door} marker misplaced")
        tip = red.crop(pointer)
        top = sum(tip.crop((0, 0, tip.width, 5)).histogram()[70:])
        base = sum(tip.crop((0, tip.height-5, tip.width, tip.height)).histogram()[70:])
        if base < 2*top:
            parser.error(f"Expected upward triangle for car {car}")
        if info:
            icons = image.crop((0, image.height-176, 394, image.height))
            blue = ImageChops.subtract(icons.getchannel("B"), icons.getchannel("R"))
            for x in (0, 212):
                count = sum(blue.crop((x, 0, x+182, 176)).histogram()[45:])
                if (count > 20000) != ((car, door) in [(1, 4), (10, 1)]):
                    parser.error(f"Track {track} car {car} door {door} accessibility symbols")
        elif track == 2 and (car, door) == (6, 2):
            for name, actual in landmarks(image):
                target = reference[name]
                error = max(abs(a-b)/size for a, b, size in zip(actual, target, header.size*2))
                print(f"{name} photo {target} model {actual} maximum edge offset {error:.2%}")
                if error > .02:
                    parser.error(f"{name} displacement over 2%")
    print(f"Track {track} passed 80 car markers and 40 information panels")

if len(set(digits.values())) != 4:
    parser.error("Expected four distinct door numbers")

for path in args.views or []:
    view = Image.open(path).convert("RGB")
    if view.size == (1280, 800):
        pair = [(564, 503, 600, 530), (616, 503, 655, 530)]
    elif view.size == (900, 600):
        pair = [(365, 421, 396, 440), (405, 421, 437, 440)]
    else:
        parser.error(f"Unexpected view size {view.size}")
    for region in pair:
        patch = view.crop(region)
        navy = ImageChops.subtract(patch.getchannel("B"), patch.getchannel("R"))
        area = patch.width*patch.height
        if sum(navy.histogram()[35:]) < .45*area or sum(patch.convert("L").histogram()[160:]) < .03*area:
            parser.error(f"Missing accessibility icon in {path} at {region}")
    print(f"{path.parent.name} both accessibility icons visible")
