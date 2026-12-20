import argparse
import gzip
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

from rinkai_photo import rectify

parser = argparse.ArgumentParser(description="Compare the paid-side signs with the March 2022 gate photograph.")
parser.add_argument("data", type=Path)
parser.add_argument("photo", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--native", type=Path, help="1280 x 800 rinkai-exits frame with the light box")
parser.add_argument("--directory", nargs=2, type=Path, metavar=("NATIVE", "WEB"),
                    help="Matched rinkai-directory frames from the gate approach")
parser.add_argument("--side-exits", nargs=2, type=Path, metavar=("A", "C"),
                    help="Browser views from the two tactile junctions")
parser.add_argument("--lighting", type=Path, nargs=2, metavar=("NATIVE", "WEB"),
                    help="Folders with rinkai-exits and rinkai-lanes frames")
args = parser.parse_args()
source = Image.open(args.photo)
if source.size != (5472, 3648):
    parser.error("Use the original 5472 x 3648 gate photograph.")
with gzip.open(args.data / "world.bin") as file:
    world = json.load(file)
    signs = world["signs"]


def column_pitch(image, low, high):
    strip = image.convert("L").resize((image.width, 1), Image.Resampling.BOX)
    levels = list(strip.getdata())
    def error(step):
        return sum(abs(a-b) for a, b in zip(levels, levels[step:])) / (len(levels)-step)
    pitch = min(range(low, high+1), key=error)
    if error(pitch) >= 0.9*min(error(low), error(high)):
        parser.error("No distinct glass-block pitch")
    return pitch


wall = rectify(source, [(3022,1560),(3526,1588),(3526,2074),(3022,2080)], 840, 600)
photo_pitch = column_pitch(wall.crop((0,10,840,230)), 34, 46)
blocks = next(m for m in world["mats"] if m["name"] == "rinkaiGlassBlocks")
texture = Image.open(args.data / blocks["image"])
pitch = column_pitch(texture, 26, 38)
if texture.size != (736,640) or pitch != 32:
    parser.error("Expected a full resolution 23 by 20 glass-block texture")
model_pitch = pitch * wall.width / (texture.width - 2*pitch)
print(f"Exit B C-side glass pitch in rectified pixels, photo {photo_pitch}, model {model_pitch:.1f}")
if abs(model_pitch/photo_pitch-1) > 0.025:
    parser.error("Glass spacing differs by more than one rectified pixel")


def panel(x, y, z, width, height, pixels):
    matches = [s for s in signs if all(abs(a-b) < .001 for a, b in zip(
        s["matrix"][12:15]+s["size"], [x, y, z, width, height])) and s["matrix"][10] < -.999]
    if len(matches) != 1:
        parser.error("Expected one paid-side sign at " + str((x, y, z)))
    image = Image.open(args.data / matches[0]["image"])
    if image.size != pixels:
        parser.error("Sign artwork downsampled")
    return image.convert("RGB")


def centre(image, box, limit):
    ink = image.crop(box).convert("L").point(lambda v: 255 if v < limit else 0).getbbox()
    if not ink:
        parser.error("Missing lettering in " + str(box))
    left, top, right, bottom = ink
    return box[0]+(left+right)/2, box[1]+(top+bottom)/2


def compare_yellow(label, expected, actual):
    errors = [abs(a-b) for x,y in zip(expected, actual) for a,b in zip(x,y)]
    mean = sum(errors)/len(errors)
    print(f"{label} yellow mean absolute RGB error {mean:.2f}/255, peak {max(errors)}")
    if mean > 5 or max(errors) > 14:
        parser.error(f"Unexpected fascia lighting on {label}")


def sample(image, x, y, radius):
    return ImageStat.Stat(image.crop((x-radius,y-2,x+radius+1,y+3)).convert("RGB")).median


def lighting(index, name, reference, model):
    columns = [50+i*100 for i in range(14)]
    if index:
        columns = [x for x in columns if not 560 < x < 825]
    row = 8 if index == 0 else 35
    expected = [sample(reference,x,row,18) for x in columns]
    compare_yellow(name, expected, [sample(model,x,row,18) for x in columns])
    if not args.lighting:
        return
    for folder, label, size, exit_box, gate_box in [
        (args.lighting[0], "Native", (1280,800), (34,1073,336), (553,40,139)),
        (args.lighting[1], "Web", (900,600), (78,717,265), (430,123,76)),
    ]:
        view = "exits" if index == 0 else "lanes"
        frame = Image.open(folder/f"rinkai-{view}.png")
        if frame.size != size:
            parser.error(f"Expected {size} for {label} {view}")
        if index == 0:
            left,right,y = exit_box
            included = [(x,color) for x,color in zip(columns,expected) if not 580 < x < 810]
            targets = [color for x,color in included]
            samples = [sample(frame,round(left+(right-left)*x/1400),y,5) for x,color in included]
        else:
            left,y,height = gate_box
            targets = expected[:3]
            samples = [sample(frame,left+round(x*height/72),y,10) for x in columns[:3]]
        compare_yellow(f"{label} {name}", targets, samples)


sheet = Image.new("RGB", (1424, 424), "#141a23")
draw = ImageDraw.Draw(sheet)
def compare_ink(index, corners, artwork):
    regions = [
        [("left arrow", (8,48,104,163), 142), ("A", (252,42,337,166), 145),
         ("B", (1075,42,1160,166), 137), ("C", (3290,42,3381,166), 190),
         ("right arrow", (3381,42,3494,166), 185)],
        [("改札", (1640,30,1895,176), 103), ("Ticket Gate", (1900,28,2245,115), 114)],
    ]
    photo = rectify(source, corners, *artwork.size).convert("L")
    for label, box, limit in regions[index]:
        reference = photo.crop(box).filter(ImageFilter.GaussianBlur(.85))
        a, b = [image.point(lambda p: 255 if p < limit else 0)
                for image in (reference, artwork.crop(box).convert("L"))]
        overlap = ImageChops.multiply(a, b).histogram()[255]
        dice = 2*overlap / max(1, a.histogram()[255]+b.histogram()[255])
        print(f"{label} ink Dice {dice:.2%}")
        if dice < .98:
            parser.error(f"{label} shape differs from the registered photograph")


worst = 0
for index, (name, corners, artwork, boxes) in enumerate([
    ("Exit strip", [(1120,1240),(3012,1435),(3010,1506),(1118,1340)],
     panel(100.05, 4.21, -533.304, 9.1, .455, (3500,175)),
     [("left arrow",(2,10,43,66)), ("A",(99,10,137,66)), ("B",(430,10,461,66)),
      ("C",(1316,10,1352,66)), ("right arrow",(1352,10,1395,66))]),
    ("Gate", [(1503,609),(4364,1198),(4362,1327),(1497,841)],
     panel(99.15, 3.615, -540.546, 9.93, .51, (3972,204)),
     [("Japanese",(565,4,669,68)), ("English",(669,4,800,40)), ("translations",(669,41,817,68))]),
]):
    height = round(1400*artwork.height/artwork.width)
    reference = rectify(source, corners, 1400, height)
    model = artwork.resize(reference.size)
    compare_ink(index, corners, artwork)
    lighting(index, name, reference, model)
    for j, (label, face) in enumerate([("Photo, March 2022", reference), ("Exported artwork", model)]):
        top = 210*index+102*j
        draw.text((12,top+7), name+"   /   "+label, fill="white")
        sheet.paste(face, (12,top+25))
    for label, box in boxes:
        expected = centre(reference, box, 157 if index == 0 else 122)
        actual = centre(model, box, 128)
        dx, dy = [abs(a-b)/size for a, b, size in zip(expected, actual, reference.size)]
        print(f"{label} photo {expected} model {actual} centre shift x {dx:.2%}, y {dy:.2%}")
        worst = max(worst, dx, dy)
if args.native:
    frame = Image.open(args.native)
    if frame.size != (1280, 800):
        parser.error("Use the 1280 x 800 rinkai-exits camera.")
    combined = Image.new("RGB", (1424, 736), "#141a23")
    combined.paste(sheet)
    ImageDraw.Draw(combined).text((12, 434), "Native view   /   Exit B", fill="white")
    combined.paste(frame.crop((80, 248, 1200, 464)).resize((1400, 270)), (12, 454))
    sheet = combined
if args.directory:
    # March gate photograph rectified from (1150,1407), (2952,1547), (2948,1771), (1145,1715).
    reference_seams = (121, 251, 380, 670, 804, 935)
    cameras = [
        ("Mac", (1280, 800), [(154,332),(1127,332),(1145,446),(132,446)]),
        ("Web", (900, 600), [(94,247),(773,247),(788,326),(78,326)]),
    ]
    for path, (label, size, corners) in zip(args.directory, cameras):
        frame = Image.open(path)
        if frame.size != size:
            parser.error(f"Expected {size} {label} directory view")
        bank = rectify(frame.convert("RGB"), corners, 1060, 126)
        for x in reference_seams:
            posts = []
            for u in range(x-36, x+37):
                column = ImageStat.Stat(bank.crop((u, 12, u+1, 109)))
                if 65 < column.mean[0] < 170 and max(column.stddev) < 18 and max(column.mean)-min(column.mean) < 30:
                    posts.append(u)
            if len(posts) < 3 or posts[-1]-posts[0] > 14:
                parser.error(f"Expected one frame divider near {x} on {label}")
            actual = (posts[0]+posts[-1])/2
            offset = abs(actual-x)/bank.width
            print(f"{label} divider photo {x} render {actual} offset across directory {offset:.2%}")
            worst = max(worst, offset)
if args.side_exits:
    for letter, path in zip("AC", args.side_exits):
        frame = Image.open(path).convert("RGB").resize((300, 200))
        face = frame.crop((80, 60, 220, 144))
        rows = [y for y in range(face.height)
                if sum(r > 190 and g > 155 and b < 120
                       for r, g, b in (face.getpixel((x, y)) for x in range(face.width))) > 70]
        if len(rows) < 18:
            parser.error(f"Exit {letter} sign clipped from junction ({len(rows)} yellow rows)")
        print(f"Exit {letter} visible panel rows {len(rows)}")
sheet.save(args.output)
print(f"Maximum centre shift relative to panel width or height {worst:.2%}")
raise SystemExit(worst > .02)
