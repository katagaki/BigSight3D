import argparse
import gzip
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

from rinkai_photo import rectify

parser = argparse.ArgumentParser(description="Compare Rinkai machine headers with EV20 and EM20 photographs.")
parser.add_argument("data", type=Path)
parser.add_argument("ev20", type=Path)
parser.add_argument("em20", type=Path)
parser.add_argument("--views", nargs=2, type=Path, metavar=("NATIVE", "WEB"))
args = parser.parse_args()
with gzip.open(args.data/"world.bin") as stream:
    signs = json.load(stream)["signs"]


def panels(y, width, height):
    items = sorted((s for s in signs if abs(s["matrix"][13]-y) < .001 and
                    abs(s["matrix"][14]+538.83) < .02 and 85 < s["matrix"][12] < 91),
                   key=lambda s: s["matrix"][12])
    if len(items) != 5 or len({s["image"] for s in items[:4]}) != 1 or items[4]["image"] == items[0]["image"]:
        parser.error(f"Expected four EV20 faces and one EM20 at {y} m")
    for i, item in enumerate(items):
        x = 88+(i-2)*1.26+(.045 if y < 1.5 else 0)
        if abs(x-item["matrix"][12]) > .001 or item["matrix"][10] <= 0 or any(
                abs(a-b) > .001 for a, b in zip(item["size"], (width, height))):
            parser.error(f"Misplaced panel at machine {i+1}")
    return [Image.open(args.data/items[i]["image"]).convert("RGB") for i in (0, 4)]


def landmarks(image):
    gray = image.convert("L")
    signal = ImageChops.subtract(gray, gray.filter(ImageFilter.GaussianBlur(12)))
    for label, region in [
        ("TWR", (15,12,194,87)), ("Japanese", (270,10,879,125)),
        ("English", (274,126,742,236)), ("IC", (761,135,890,232)),
        ("divider", (277,231,711,269)), ("lower text", (274,270,565,427)),
    ]:
        box = signal.crop(region).point(lambda v: 255 if v > 20 else 0).getbbox()
        if not box:
            parser.error(f"Missing {label}")
        yield label, tuple(v+offset for v, offset in zip(box, region[:2]*2))


ev, em = panels(1.882, .99, .484)
screens = panels(1.243, .68, .544)
for name, path, size, corners, model in [
    ("EV20", args.ev20, (500,857), [(32,29),(469,29),(451,235),(54,234)], ev),
    ("EM20", args.em20, (500,898), [(29,30),(480,29),(459,245),(47,245)], em),
]:
    photo = Image.open(path).convert("RGB")
    if photo.size != size or model.size != (900,440):
        parser.error(f"Unexpected {name} image size")
    reference = dict(landmarks(rectify(photo, corners, *model.size)))
    for label, actual in landmarks(model):
        target = reference[label]
        error = max(abs(a-b)/axis for a, b, axis in zip(actual, target, model.size*2))
        print(f"{name} {label} photo {target} model {actual} edge offset {error:.2%}")
        if error > .02:
            parser.error(f"{name} {label} displaced over 2%")


def edges(image, limits):
    gray = image.convert("L")
    result = []
    for first, last, top, bottom in limits:
        strip = gray.crop((first, 0, last, 640)).resize((1,640), Image.Resampling.BOX)
        def change(y):
            return strip.getpixel((0,y+3))-strip.getpixel((0,y-4))
        a = min(range(top-23,top+24),key=change)
        b = max(range(bottom-23,min(637,bottom+24)),key=change)
        result.append((a,b,change(a),change(b)))
    return result


for model, path, corners, limits in [
    (screens[0], args.ev20, [(123,277),(404,279),(406,501),(120,500)],
     [(405,764,188,281),(337,600,300,393),(341,762,408,503),(637,775,524,615)]),
    (screens[1], args.em20, [(120,290),(410,290),(411,524),(114,523)],
     [(170,431,176,336),(495,735,176,336),(170,431,365,524),(495,735,365,524)]),
]:
    photo = rectify(Image.open(path).convert("RGB"), corners, 800, 640)
    for reference, actual in zip(edges(photo, limits), edges(model, limits)):
        if any(top > -25 or bottom < 25 for _, _, top, bottom in (reference, actual)):
            parser.error(f"Missing button boundary in {path.name}")
        delta = abs(sum(reference[:2])-sum(actual[:2]))/1280
        print(f"{path.name} button edges {reference[:2]} model {actual[:2]} vertical centre offset {delta:.2%}")
        if delta > .02:
            parser.error("Button centre displaced over 2% of screen height")

gaps = []
for i in range(7):
    x, y = 154+158*(i%4), 187+112*(i//4)
    button = screens[0].crop((x, y, x+151, y+94))
    blue = ImageChops.subtract(button.getchannel("B"), button.getchannel("R"))
    badge = blue.crop((0, 0, 40, 43)).point(lambda v: 255 if v > 60 else 0).getbbox()
    letters = button.convert("L").crop((40, 30, 151, 62)).point(lambda v: 255 if v > 200 else 0).getbbox()
    if not badge or not letters or badge[2]-badge[0] < 20 or letters[2]-letters[0] < 35:
        parser.error(f"Missing badge or destination at button {i+1}")
    gaps.append(30+letters[1]-badge[3])
if min(gaps) < 3:
    parser.error(f"Insufficient badge clearance in the EV20 grid {gaps}")
print(f"EV20 badge to destination gaps in pixels {gaps}")

for directory in args.views or []:
    for name in ("machine", "pass-machine"):
        image = Image.open(directory/f"rinkai-{name}.png").convert("RGB")
        if image.size == (1280,800):
            header, display = (505,119,775,259), (595,346,661,427)
        elif image.size == (900,600):
            header, display = (380,118,520,204), (418,260,465,314)
        else:
            parser.error(f"Unexpected view size {image.size}")
        gray = image.crop(header).convert("L")
        for y in (0, gray.height//2):
            row = gray.crop((0,y,gray.width,y+gray.height//2))
            if sum(row.histogram()[175:]) < 100 or sum(row.histogram()[:105]) < 1000:
                parser.error(f"Missing header lettering in {directory}/{name}")
        panel = image.crop(display)
        pink = ImageChops.subtract(panel.getchannel("R"), panel.getchannel("G"))
        if (sum(pink.histogram()[75:]) > 100) != (name == "pass-machine"):
            parser.error(f"Wrong ticket screen in {directory}/{name}")
    print(f"{directory.name} both machine headers and distinct screens visible")
