import argparse
import gzip
import json
from itertools import groupby
from pathlib import Path

from PIL import Image, ImageChops

from rinkai_photo import rectify

parser = argparse.ArgumentParser(description="Check paid-side lane signs against the March 2022 gate view.")
parser.add_argument("data", type=Path)
parser.add_argument("photo", type=Path)
parser.add_argument("--views", nargs=2, type=Path, metavar=("NATIVE", "WEB"))
parser.add_argument("--paving", nargs=2, type=Path, metavar=("NATIVE", "WEB"))
parser.add_argument("--flaps", nargs=2, type=Path, metavar=("NATIVE_DIR", "WEB_DIR"))
parser.add_argument("--office", nargs=2, type=Path, metavar=("NATIVE", "WEB"))
args = parser.parse_args()
photo = Image.open(args.photo).convert("RGB")
if photo.size != (5472, 3648):
    parser.error("Use the original 5472 × 3648 gate photo.")
with gzip.open(args.data/"world.bin") as stream:
    world = json.load(stream)
signs = world["signs"]
boards = sorted((s for s in signs if abs(s["matrix"][14]+540.43) < .001 and s["matrix"][13] > 2),
                key=lambda s: s["matrix"][12])
if len(boards) != 13:
    parser.error("Expected 13 paid-side panels.")
faces = {}
for lane, board in enumerate(boards, 1):
    x, y = board["matrix"][12:14]
    width, height = board["size"]
    expected_x = 93.6+.9*(lane-1)+(.3 if lane > 4 else .15 if lane == 4 else 0)
    if abs(x-expected_x) > .001 or abs(width-(1.128 if lane == 4 else .828)) > .001 or board["matrix"][10] >= 0:
        parser.error(f"Misaligned panel at lane {lane}")
    if abs(y+height/2-2.57) > .02 or abs(y-height/2-2.38) > .02:
        parser.error(f"Lane {lane} outside the estimated hanging height range")
    kind = ("closed" if lane in (1, 13) else "wide" if lane == 4 else
            "IC" if lane in (5, 6, 8, 9, 12) else "ticket")
    if faces.setdefault(kind, board["image"]) != board["image"]:
        parser.error(f"Inconsistent {kind} panel at lane {lane}")
if len(set(faces.values())) != 4:
    parser.error("Missing panel variant")


def landmarks(face, kind, reference):
    if kind == "closed":
        signal = ImageChops.subtract(face.getchannel("R"), face.getchannel("G"))
        yield "disc", signal.point(lambda v: 255 if v > 85 else 0).getbbox()
        return
    gray = face.convert("L")
    levels = {"ticket": (155, 155), "IC": (198, 196), "wide": (168, 168)}
    for i, (start, end) in enumerate([(4 if kind == "wide" else 20, 88), (88, 150 if kind == "wide" else 133)]):
        threshold = levels[kind][i] if reference else 220
        patch = gray.crop((65, start, 652, end))
        bounds = patch.point(lambda v: 255 if v > threshold else 0).getbbox()
        if not bounds:
            parser.error(f"Missing {kind} row {i+1}")
        l, t, r, b = bounds
        yield ("Japanese", "English")[i], (65+l, start+t, 65+r, start+b)


for kind, corners in [
    ("ticket", [(1391,1184),(1852,1238),(1852,1329),(1391,1278)]),
    ("IC", [(962,1138),(1371,1184),(1371,1275),(962,1234)]),
    ("closed", [(510,1085),(962,1138),(962,1225),(509,1177)]),
    ("wide", [(3936,1484),(4097,1504),(4097,1542),(3936,1527)]),
]:
    reference = rectify(photo, corners, 720, 160)
    model = Image.open(args.data/faces[kind]).convert("RGB")
    if model.size != reference.size:
        parser.error(f"Expected a 720 × 160 panel for {kind}")
    targets = dict(landmarks(reference, kind, True))
    for name, box in landmarks(model, kind, False):
        target = targets[name]
        if not box or not target:
            parser.error(f"Missing {kind} {name}")
        error = max(abs(box[i]+box[i+2]-target[i]-target[i+2])/(2*span)
                    for i, span in enumerate(model.size))
        print(f"{kind} {name} photo {target} model {box} centre offset {error:.2%}")
        if error > .02:
            parser.error(f"{kind} {name} displaced by over 2%")

for path in args.views or []:
    view = Image.open(path).convert("RGB")
    if view.size == (1280, 800):
        x, y, pitch = 370, 367, 270
    elif view.size == (900, 600):
        x, y, pitch = 335, 289, 144
    else:
        parser.error(f"Unexpected lane view size {view.size}")
    for i, name in enumerate(["closed", "IC", "ticket"]):
        cx = x+i*pitch
        dx, dy = round(.34*pitch), round(.075*pitch)
        patch = view.crop((cx-dx, y-dy, cx+dx, y+dy))
        red, green, blue = patch.split()
        gray = patch.convert("L")
        if i == 0:
            signal = ImageChops.subtract(red, green)
            bounds = signal.point(lambda v: 255 if v > 80 else 0).getbbox()
            if not bounds or abs((bounds[0]+bounds[2])/2-dx) > .03*pitch or gray.getpixel((dx, dy)) < 160:
                parser.error(f"Missing no-entry symbol in {path}")
        else:
            backing = ImageChops.subtract(blue, red) if i == 1 else ImageChops.invert(gray)
            if sum(backing.histogram()[40 if i == 1 else 170:]) < dx*dy:
                parser.error(f"Missing {name} background in {path}")
            for row in [gray.crop((0, 0, 2*dx, dy)), gray.crop((0, dy, 2*dx, 2*dy))]:
                if sum(row.histogram()[180:]) < dx*dy*.04:
                    parser.error(f"Missing {name} text in {path}")
    print(f"{path.parent.name} lanes 13, 12 and 11 visible in order")

for path in args.office or []:
    view = Image.open(path).convert("RGB")
    w, h = view.size
    for name, region, channel, other, threshold, minimum in [
        ("TWR", (.39, .4, .61, .575), 2, 1, 30, .002),
        ("entrance arrow", (.61, .47, .78, .60), 0, 2, 65, .0006),
    ]:
        box = tuple(round(u*v) for u, v in zip(region, (w, h, w, h)))
        bands = view.crop(box).split()
        ink = ImageChops.subtract(bands[channel], bands[other]).point(lambda v: 255 if v > threshold else 0)
        bounds = ink.getbbox()
        if not bounds or ink.histogram()[255] < minimum*w*h:
            parser.error(f"Missing office {name} in {path}")
        if name == "TWR" and abs((bounds[0]+bounds[2])/2+box[0]-w/2) > .02*w:
            parser.error(f"Off-centre office logo in {path}")
    print(f"{path.parent.name} information office logo and entrance arrow visible")

if args.paving:
    def runs(values, threshold, minimum):
        groups = groupby(values, lambda v: v < threshold)
        return sum(1 for dark, pixels in groups if dark and len(list(pixels)) >= minimum)

    patch = rectify(photo, [(3678,3522), (4720,3194), (5775,3494), (4727,3995)], 960, 520)
    ribs = [patch.getpixel((570,y))[2] for y in range(214,413)]
    dots = [patch.getpixel((x,round(245-(x-265)*.06)))[2] for x in range(253,467)]
    materials = {m["name"]: m for m in world["mats"]}
    for kind, expected in [("Guides", runs(ribs,160,4)), ("Studs", runs(dots,150,8))]:
        texture = Image.open(args.data/materials["rinkaiPaid"+kind]["image"]).convert("RGB")
        if texture.size != (300, 300):
            parser.error(f"Unexpected {kind} dimensions")
        line = [texture.getpixel((150, y))[1] for y in range(3, 296)]
        ridges = runs(line, 194, 10)
        if ridges != expected:
            parser.error(f"Expected {expected} raised rows on {kind}, got {ridges}")
        print(f"Paid side {kind} raised rows {ridges}")
    for path in args.paving:
        view = Image.open(path).convert("RGB")
        w, h = view.size
        red, _, blue = view.split()
        mask = ImageChops.subtract(red, blue).point(lambda v: 255 if v > 52 else 0)
        for u in (.30, .52, .70):
            x = round(w*u)
            stripe = mask.crop((x, round(h*.57), x+1, round(h*.78)))
            if sum(stripe.histogram()[1:]) < h*.045:
                parser.error(f"Missing transverse tactile paving in {path} at {x}")
        print(f"{path.parent.name} paid-side guide visible across the wide lane")

if args.flaps:
    flaps = world["station"]["flaps"]
    expected = [(93.6,-1), (102.9,1), (103.8,-1), (104.7,-1)]
    if len(flaps["pairs"]) != 4 or len(flaps["faces"]) != 2:
        parser.error("Expected four pairs of gate flaps with two printed faces.")
    for (x, y, z, side), (center, direction) in zip(flaps["pairs"], expected):
        if side != direction or abs(x-center) > .001 or abs(y-.62) > .001 or abs(z+540.4-.78*side) > .001:
            parser.error("Gate flaps do not match the directional indicators.")

    def disc(image):
        r, g, _ = image.convert("RGB").resize((280,220)).split()
        red = ImageChops.subtract(r,g).point(lambda v: 255 if v > 80 else 0)
        box = red.crop((40,22,240,178)).getbbox()
        if not box:
            parser.error("No red disc on flap.")
        l, t, r, b = box
        return l+40, t+22, r+40, b+22

    leaves = [[(320,2442.5),(527.5,2442.5),(527.5,2610),(320,2617.5)],
              [(565,2440),(755,2422.5),(755,2580),(565,2605)]]
    for i, corners in enumerate(leaves):
        ref = disc(rectify(photo, corners, 280, 220))
        model = disc(Image.open(args.data/flaps["faces"][i]["image"]))
        error = max(abs(a-b)/size for a,b,size in zip(ref,model,[280,220,280,220]))
        print(f"Lane 13 flap {i+1} disc edges photo {ref} model {model} maximum shift {error:.2%}")
        if error > .02:
            parser.error("No-entry disc misplaced on gate flap.")

    for index, directory in enumerate(args.flaps):
        states = ["flaps", "flaps-open"] + (["flaps-return"] if index else [])
        for state in states:
            view = Image.open(directory/("rinkai-"+state+".png")).convert("RGB")
            w,h = view.size
            r, g, b = view.split()
            blue = ImageChops.subtract(b,r).point(lambda v: 255 if v>70 else 0)
            red = ImageChops.subtract(r,b).point(lambda v: 255 if v>85 else 0)
            def area(mask, x0, x1):
                return mask.crop((round(w*x0),round(h*.46),round(w*x1),round(h*.60))).histogram()[255]/(w*h)
            if state == "flaps-open":
                if area(blue,.415,.585) > .0002 or min(area(blue,.31,.415),area(blue,.585,.69)) < .0007:
                    parser.error(f"Expected two folded leaves and a clear aisle in {directory}")
            elif area(blue,.29,.7) < .016 or area(red,.29,.7) < .0009:
                parser.error(f"Missing closed blue leaves or red discs in {directory}/{state}")
            print(f"{directory.name} {state} visible")
