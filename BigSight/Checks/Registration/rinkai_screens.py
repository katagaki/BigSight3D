import argparse
import gzip
import json
from pathlib import Path
from statistics import mean, median

from PIL import Image, ImageChops, ImageStat

from rinkai_photo import rectify

parser = argparse.ArgumentParser(description="Compare the track 2 car 6 screen doors with the frontal station photo.")
parser.add_argument("photo", type=Path)
parser.add_argument("native", type=Path)
parser.add_argument("web", type=Path)
parser.add_argument("--data", type=Path)
args = parser.parse_args()


def finishes(view):
    for name, box in [
        ("upper stripe", (240,74,410,80)),
        ("upper steel", (588,143,624,161)),
        ("lower steel", (588,284,624,302)),
        ("upper leaf", (284,333,333,365)),
        ("lower leaf", (314,597,382,624)),
    ]:
        yield name, ImageStat.Stat(view.crop(box)).median


def check_stickers(world, data):
    warnings = [s for s in world["signs"] if -551<s["matrix"][14]<-539 and s["matrix"][13]<0
                and all(abs(v-.1)<.001 for v in s["size"])]
    if len(warnings)!=328 or len({s["image"] for s in warnings})!=1:
        parser.error("Expected 328 matching door warnings")
    image = Image.open(data/warnings[0]["image"]).convert("L")
    if image.size!=(180,180):
        parser.error("Unexpected finger warning artwork size")
    dark = image.point(lambda v: 255 if v<100 else 0)
    for label,box,minimum in [
        ("door edge",(82,57,87,102),210),
        ("fingers",(88,73,100,98),180),
        ("palm",(101,77,118,96),245),
        ("pinch",(64,61,79,99),80),
    ]:
        if dark.crop(box).histogram()[255]<minimum:
            parser.error(f"Missing {label} in the finger warning")
    print("PASS finger and door artwork on 328 warnings")


def check_mark(data):
    with gzip.open(data/"world.bin") as stream:
        world = json.load(stream)
    check_stickers(world, data)
    variants = []
    for width, height, cars in [(.42, .21, {1, 5, 10}), (.61, .25, {2, 3, 4, 6, 7, 8, 9})]:
        marks = [s for s in world["signs"] if s.get("blend") and -551 < s["matrix"][14] < -550
                 and abs(s["size"][0]-width) < .001 and abs(s["size"][1]-height) < .001]
        positions = {1+round((s["matrix"][12]-.6)/20) for s in marks}
        if positions != cars or len(marks) != len(cars) or len({s["image"] for s in marks}) != 1:
            parser.error("Expected consistent operator markings with smooth edges on all ten cars.")
        variants.append(Image.open(data/marks[0]["image"]).getchannel("A"))

    def normalize(channel, threshold, size):
        ink = channel.point(lambda v: 255 if v > threshold else 0)
        if not ink.getbbox():
            parser.error("Missing operator mark.")
        scaled = ink.crop(ink.getbbox()).resize(size, Image.Resampling.BILINEAR)
        return scaled.point(lambda v: 255 if v > 127 else 0)

    photo = Image.open(args.photo).crop((220,200,398,285))
    blue = ImageChops.subtract(photo.getchannel("B"), photo.getchannel("R"))
    symbol = blue.crop((0,0,118,59))
    symbol.paste(0,(54,56,118,59))
    for label, reference, model, size in [
        ("TWR", symbol, variants[0], (333,139)),
        ("TWR and line name", blue, variants[1], (498,207)),
    ]:
        a = normalize(reference, 50, size)
        b = normalize(model, 127, size)
        overlap = ImageChops.darker(a, b).histogram()[255]
        dice = 2*overlap/(a.histogram()[255]+b.histogram()[255])
        print(f"{label} ink Dice {dice:.3f}")
        if dice < .89:
            parser.error(f"{label} silhouette differs from the car 6 reference.")


def landmarks(path, size, corners, label):
    source = Image.open(path)
    if source.size != size:
        parser.error(f"Expected {size} for {path}")
    image = rectify(source.convert("RGB"), corners, 840, 316)
    view = rectify(source.convert("RGB"), corners, 840, 316, above=316, below=158)
    yield from finishes(view)
    floor = view.convert("L")
    profile = [mean(floor.getpixel((x, y)) for y in range(678, 683)) for x in range(840)]
    seams = [min(range(x-26, x+27), key=profile.__getitem__) for x in range(90, 800, 94)]
    if any(median(profile[x-10:x+11])-profile[x] < 10 for x in seams):
        parser.error(f"Missing threshold joint in {path}")
    pitch = (seams[-1]-seams[0])/7
    print(f"{label} threshold joints {seams} mean pitch {pitch:.1f} px")
    for i, x in enumerate(seams):
        yield f"threshold joint {i+1}", (x,)
    blue = ImageChops.subtract(view.getchannel("B"), view.getchannel("R"))
    wordmark = blue.crop((86, 233, 213, 268)).point(lambda v: 255 if v > 40 else 0).getbbox()
    if not wordmark or wordmark[2]-wordmark[0] < 65:
        parser.error(f"Missing second line of TWR mark in {path}")
    for x in (296, 535):
        centres = []
        for first, last in [(40, 125), (455, 538)]:
            rows = [y for y in range(first,last) if mean(blue.getpixel((u,y)) for u in range(x-5,x+6)) > 42]
            if not rows:
                parser.error(f"Missing train band near column {x} in {path}")
            end = rows[-1]
            start = end
            while start-1 in rows:
                start -= 1
            if end-start < 15:
                parser.error(f"Incomplete train band near column {x} in {path}")
            centres.append((start+end)/2)
        visible = (316-centres[0])/(centres[1]-centres[0])
        print(f"{label} column {x} projected band separation above barrier {visible:.2%}")
        yield f"visible fraction {x}", (visible,)
    gray = image.convert("L")
    yellow = ImageChops.subtract(image.getchannel("R"), image.getchannel("B"))
    for x in [36, 376, 464, 804]:
        mark = yellow.crop((x-25, 11, x+25, 63)).point(lambda v: 255 if v > 65 else 0).getbbox()
        if not mark:
            parser.error(f"No caution label near column {x} in {path}")
        l, t, r, b = mark
        yield f"caution {x}", (x-25+(l+r)/2, 11+(t+b)/2)
    for name, x in [("left", 110), ("right", 432)]:
        frame = gray.crop((x, 60, x+300, 290)).point(lambda v: 255 if v < 95 else 0).getbbox()
        if not frame:
            parser.error(f"No {name} frame in {path}")
        l, t, r, b = frame
        yield name+" frame", (x+l, 60+t, x+r, 60+b)


reference = dict(landmarks(args.photo, (1200,800), [(187,352),(1016,354),(1012,660),(191,657)], "Photo"))
worst = 0
for label, path, size, corners in [
    ("Mac", args.native, (1280,800), [(272,325),(1008,321),(975,574),(305,577)]),
    ("Web", args.web, (900,600), [(179,256),(714,253),(690,435),(205,437)]),
]:
    for name, actual in landmarks(path, size, corners, label):
        target = reference[name]
        if len(actual)==3:
            error = mean(abs(x-y) for x,y in zip(target,actual))
            print(f"{label} {name} photo {target} render {actual} mean channel difference {error:.2f}/255")
            if error>15:
                parser.error(f"{label} {name} diverged from the car 6 finish")
            continue
        if name.startswith("visible fraction"):
            delta = abs(target[0]-actual[0])
            print(f"{label} {name} difference {100*delta:.2f} percentage points")
            if delta > .02:
                parser.error("Visible fraction differs by more than two percentage points.")
            continue
        error = max(abs(x-y)/axis for x, y, axis in zip(target, actual, [840,316,840,316]))
        worst = max(worst, error)
        print(f"{label} {name} photo {target} render {actual} offset {error:.2%}")
if worst > .02:
    parser.error("Landmark displaced by over 2% of door pair width or height.")

if args.data:
    check_mark(args.data)
