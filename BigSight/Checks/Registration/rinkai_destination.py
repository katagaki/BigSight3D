import argparse
import gzip
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

from rinkai_photo import rectify

parser = argparse.ArgumentParser(description="Compare the 70-000 side display with the Shin-kiba photograph.")
parser.add_argument("data", type=Path)
parser.add_argument("photo", type=Path)
parser.add_argument("--views", nargs=2, type=Path, metavar=("NATIVE", "WEB"))
args = parser.parse_args()
photo = Image.open(args.photo).convert("RGB")
if photo.size != (4524, 2545):
    parser.error("Use the original 4524 × 2545 side display photograph.")
photo = rectify(photo, [(17, 616), (4513, 632), (4513, 1871), (6, 1855)], 800, 228)
with gzip.open(args.data / "world.bin") as f:
    signs = json.load(f)["signs"]
panels = [s for s in signs if abs(s["matrix"][14]+550.45) < 0.5
          and abs(s["size"][0]-.63) < .001 and abs(s["size"][1]-.18) < .001]
if len(panels) != 10 or len({s["image"] for s in panels}) != 1:
    parser.error("Expected one shared face on ten cars.")
for car, panel in enumerate(sorted(panels, key=lambda s: s["matrix"][12])):
    x, y = panel["matrix"][12:14]
    if abs(x-(.6+20*car)) > .001 or abs(y-(-5.93+.005*(x-86.8))) > .001:
        parser.error(f"Display displaced from car at x={.6+20*car:.1f}")
model = Image.open(args.data / panels[0]["image"]).convert("RGB")
if model.size != photo.size:
    parser.error("Destination artwork must retain its 800 × 228 resolution.")


def emitters(image):
    pixels = image.load()
    active = set()
    for row in range(32):
        top = 32+5*row
        for col in range(128):
            left = 84+round(632*col/128)
            right = 84+round(632*(col+1)/128)
            strength = 0
            for y in range(top, top+5):
                for x in range(left, right):
                    r, g, b = pixels[x, y]
                    strength += r if row < 25 else g-b
            if strength > (148 if row < 25 else 24)*5*(right-left):
                active.add((col, row))
    return active


expected, actual = emitters(photo), emitters(model)
if len(expected) != 746 or sum(row < 25 for _, row in expected) != 606:
    parser.error("Reference must resolve 606 red and 140 green LEDs.")
if expected != actual:
    parser.error(f"Destination has {len(expected-actual)} missing and {len(actual-expected)} extra LEDs.")
print("PASS 128 × 32 LED states including both scripts and the unlit divider")


def edges(image, left, right, english):
    r, g, b = image.crop((left, 0, right, image.height)).split()
    signal = ImageChops.subtract(g, b) if english else ImageChops.subtract(r, g)
    if english:
        signal = ImageChops.darker(signal, ImageChops.subtract(g, r).point(lambda x: 10*x))
    else:
        signal = ImageChops.darker(signal, r.point(lambda x: 255 if x > 150 else 0))
    bounds = signal.point(lambda x: 255 if x > 36 else 0).getbbox()
    if not bounds:
        parser.error("Missing English LEDs" if english else "Missing Japanese LEDs")
    return bounds[0]+left, bounds[1], bounds[2]+left, bounds[3]


worst = 0
for label, left, right in [("新", 120, 310), ("木", 310, 490), ("場", 490, 670), ("For Shin-kiba", 80, 720)]:
    ref, actual = [edges(im, left, right, label == "For Shin-kiba") for im in (photo, model)]
    error = max(abs(a-b)/span for a, b, span in zip(ref, actual, photo.size*2))
    print(f"{label} photo {ref} model {actual} maximum edge displacement {error:.2%}")
    worst = max(worst, error)
if worst > .02:
    parser.error("LED bounds differ by more than 2% of face width or height.")

for path in args.views or []:
    view = Image.open(path).convert("RGB")
    w, h = view.size
    red, green = [], []
    for y in range(int(.44*h), int(.59*h)):
        for x in range(int(.42*w), int(.58*w)):
            r, g, b = view.getpixel((x, y))
            if r > 95 and r > g+36:
                red.append((x, y))
            if g > 70 and g > b+30 and g > r+3:
                green.append((x, y))
    for row, width in [(red, .08), (green, .06)]:
        if not row or max(row)[0]-min(row)[0] < width*w:
            parser.error(f"Missing or clipped destination in {path}")
    if max(y for x, y in red) >= min(y for x, y in green):
        parser.error(f"Destination rows overlap in {path}")
    print(f"{path.parent.name} separate red and green rows, {len(red)} and {len(green)} pixels")
    face_width, centre_y = {(1280, 800): (252, 401), (900, 600): (148, 317)}[view.size]
    radius = round(.08*face_width)
    left = w//2-face_width
    stripe = view.crop((left-radius, centre_y-radius//2, left+radius, centre_y))
    if ImageChops.subtract(stripe.getchannel("B"), stripe.getchannel("R")).getextrema()[0] < 40:
        parser.error(f"Broken blue stripe left of the display in {path}")
    blue = view.getchannel("B")
    cx = w//2+face_width
    centres = []
    for dy in (-.085, .103):
        cy = round(centre_y+dy*face_width)
        lens = blue.crop((cx-radius, cy-radius, cx+radius, cy+radius))
        mask = lens.point(lambda v: 255 if v < 90 else 0)
        if not mask.getpixel((radius, radius)):
            parser.error(f"Missing indicator in {path}")
        ImageDraw.floodfill(mask, (radius, radius), 128)
        bounds = mask.point(lambda v: 255 if v == 128 else 0).getbbox()
        l, t, r, b = bounds
        if not all(.07 <= span/face_width <= .13 for span in (r-l,b-t)):
            parser.error(f"Incorrect indicator size {bounds} in {path}")
        centres.append((cx-radius+(l+r)/2,cy-radius+(t+b)/2))
    print(f"{path.parent.name} lamp centres {centres}")
