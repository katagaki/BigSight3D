import argparse
import gzip
import json
import struct
from pathlib import Path
from statistics import median

from PIL import Image, ImageChops, ImageDraw


def profile(image, center, span, baseline):
    def edge(x):
        for y in range(150, baseline):
            red, _, blue = image.getpixel((x, y))
            if blue - red < 50:
                return y
        raise ValueError(f"No roof edge at x={x}")

    for i in range(-4, 5):
        x = round(center + i * span / 10)
        crown = median(edge(j) for j in range(x - 2, x + 3))
        yield (baseline - crown) / span


parser = argparse.ArgumentParser(description="Compare the visible central roof profile at the rinkai-facade pose.")
parser.add_argument("photograph")
parser.add_argument("render")
parser.add_argument("--data", type=Path, help="Check the raised station lettering in the web export.")
args = parser.parse_args()
photo = Image.open(args.photograph).convert("RGB")
frame = Image.open(args.render).convert("RGB")
if photo.size != (2699, 1800) or frame.size != (1280, 800):
    parser.error("Use the original January 2025 photograph and the 1280 × 800 render.")
reference = profile(photo.resize((1250, 834)), 678, 477, 424)
model = profile(frame, 684, 460, 445)
errors = []
for i, (target, actual) in enumerate(zip(reference, model), -4):
    error = abs(actual / target - 1)
    errors.append(error)
    print(f"{i/10:+.1f} span   photo {target:.4f}   render {actual:.4f}   relative error {error:.2%}")
mean = sum(errors) / len(errors)
print(f"Mean absolute percentage error {mean:.2%}, maximum {max(errors):.2%}")


def name_bounds(image, region, center, baseline, span):
    mask = image.crop(region).convert("L").point(lambda v: 255 if v < 95 else 0)
    bounds = mask.getbbox()
    if not bounds:
        parser.error("Missing rooftop station name")
    return [(v + region[i % 2] - (center, baseline)[i % 2])/span for i, v in enumerate(bounds)]


ratio = photo.width / 1250
reference = name_bounds(photo, (354, 800, 680, 869), 678*ratio, 424*ratio, 477*ratio)
rendered = name_bounds(frame, (190, 391, 350, 427), 684, 445, 460)
offsets = [abs(a-b) for a,b in zip(reference, rendered)]
for side, delta in zip(["left", "top", "right", "bottom"], offsets):
    print(f"Station name {side} edge displacement relative to arch span {delta:.2%}")


def canopy(image, center, baseline, span):
    scale = span/720
    frame = image.convert("L").transform(
        (1000, 400), Image.Transform.AFFINE,
        (scale, 0, center-500*scale, 0, scale, baseline-155*scale), Image.Resampling.BICUBIC)
    rows = [median(frame.crop((355, y, 620, y+1)).getdata()) for y in range(240)]
    crown = next(y for y in range(126, 185) if rows[y] > 160)
    edge = next(y for y in range(crown+1, 240) if rows[y] <= 160)
    yield "crown", crown
    yield "eave", edge
    for i, x in enumerate([106, 411, 706], 1):
        bright = [u for u in range(x-20, x+21)
                  if median(frame.crop((u, 225, u+1, 345)).getdata()) > 175]
        if not bright:
            parser.error(f"Cannot locate canopy post {i}")
        yield f"post {i}", median(bright)


source = canopy(photo, 678*ratio, 424*ratio, 477*ratio)
model = canopy(frame, 684, 445, 460)
for (label, a), (_, b) in zip(source, model):
    offset = abs(a-b)/720
    offsets.append(offset)
    print(f"Canopy {label}   photo {a}   render {b}   offset relative to arch span {offset:.2%}")


def arch_bands(image, center, baseline, span):
    scale = span/500
    face = image.transform((500, 240), Image.Transform.AFFINE,
                           (scale, 0, center-250*scale, 0, scale, baseline-235*scale), Image.Resampling.BICUBIC)
    samples = [list(face.crop((210, y, 290, y+1)).getdata()) for y in range(240)]
    brightness = [median(g for r, g, b in row) for row in samples]
    warmth = [median(r-b for r, g, b in row) for row in samples]
    red = [median(r-g for r, g, b in row[26:54]) for row in samples]
    for label, start, end, values, threshold in [
        ("Fascia lower edge", 28, 60, brightness, 95),
        ("Soffit inner edge", 61, 86, warmth, 12),
        ("Fanlight top", 87, 126, warmth, -4),
        ("Red arc", 188, 235, [-v for v in red], -30),
    ]:
        y = next((i for i in range(start, end) if values[i] < threshold), None)
        if y is None or y == start:
            parser.error("Cannot locate "+label)
        yield label, y


source = arch_bands(photo, 678*ratio, 424*ratio, 477*ratio)
model = arch_bands(frame, 684, 445, 460)
for (label, a), (_, b) in zip(source, model):
    offset = abs(a-b)/500
    offsets.append(offset)
    print(f"{label}   photo {a}   render {b}   offset relative to arch span {offset:.2%}")


def fanlight_braces(image, center, baseline, span):
    scale = span/600
    face = image.transform((600, 300), Image.Transform.AFFINE,
                           (scale, 0, center-span/2, 0, scale, baseline-span/2), Image.Resampling.BICUBIC)
    gray = face.convert("L")
    # The left panes show all four braces without the centre post or the red arc.
    rows = [median(gray.crop((169, y, 226, y+1)).getdata()) for y in range(300)]

    def contrast(y):
        return (rows[y-5]+rows[y+5])/2 - sum(rows[y-1:y+2])/3

    for start, end in [(195, 213), (214, 231), (237, 255), (265, 286)]:
        y = max(range(start, end), key=contrast)
        if contrast(y) < 4:
            parser.error(f"Missing horizontal brace near y={y}.")
        yield y


source = fanlight_braces(photo, 678*ratio, 424*ratio, 477*ratio)
model = fanlight_braces(frame, 684, 445, 460)
for i, (a, b) in enumerate(zip(source, model), 1):
    offset = abs(a-b)/600
    offsets.append(offset)
    print(f"Brace {i}   photo {a}   render {b}   offset relative to arch span {offset:.2%}")


def check_letters(data):
    with gzip.open(data / "world.bin") as f:
        world = json.load(f)
    sign, = [s for s in world["signs"] if abs(s["size"][0]-8.24) < .001
             and abs(s["matrix"][14]+532.74) < .01]
    center, height, plane = sign["matrix"][12:15]
    index = next((i for i, m in enumerate(world["mats"]) if m["name"] == "rinkaiLetter"), None)
    if index is None:
        parser.error("Missing station lettering material.")
    shadow = Image.open(data / sign["image"]).convert("L").point(lambda v: 255 if v < 175 else 0)
    face = Image.new("L", (shadow.width*3, shadow.height*3))
    draw = ImageDraw.Draw(face)
    scale = shadow.width/sign["size"][0]
    sides = 0
    tile_name = f"{int(center//64)}_{int(plane//64)}.bin"
    with gzip.open(data / tile_name) as tile:
        while header := tile.read(12):
            material, count, size = struct.unpack("<3I", header)
            vertices = tile.read(count*32)
            triangles = tile.read(size*4)
            if material != index:
                continue
            points = list(struct.iter_unpack("<3f20x", vertices))
            for indices in struct.iter_unpack("<3I", triangles):
                corners = [points[i] for i in indices]
                depths = {round(z-plane, 3) for x, y, z in corners}
                if depths == {0, .08}:
                    sides += 1
                elif depths == {.08}:
                    draw.polygon([(3*(shadow.width/2+64+scale*(x-center)), 3*(shadow.height/2+20+scale*(height-y)))
                                  for x, y, z in corners], fill=255)
                else:
                    parser.error("Unexpected depth on the entrance letters.")
    if sides == 0:
        parser.error("Missing raised lettering in the full-distance station tile.")
    face = face.resize(shadow.size, Image.Resampling.BOX).point(lambda v: 255 if v >= 128 else 0)
    for name, region in [("train", (450, 0, 940, 496)), ("Japanese", (940, 0, 2800, 244)),
                         ("English", (940, 244, 2800, 496))]:
        ink, relief = shadow.crop(region), face.crop(region)
        shared = ImageChops.multiply(ink, relief).histogram()[255]
        overlap = 2*shared/max(1, ink.histogram()[255]+relief.histogram()[255])
        print(f"Raised {name} overlap with offset shadow {overlap:.2%}")
        if overlap < .98:
            parser.error(f"Missing or displaced {name} relief.")


if args.data:
    check_letters(args.data)

raise SystemExit(max(errors + offsets) > 0.02)
