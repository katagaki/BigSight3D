import argparse
import gzip
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps, ImageStat

parser = argparse.ArgumentParser(description="Check R03 artwork against the two September 2022 nameplate photographs.")
parser.add_argument("data", type=Path)
parser.add_argument("photos", type=Path, nargs=2)
parser.add_argument("--views", type=Path, nargs=2, metavar=("NATIVE","WEB"),
                    help="Track 1 rinkai-b1-sign frames at platform distance")
args = parser.parse_args()
with gzip.open(args.data / "world.bin") as f:
    signs = json.load(f)["signs"]


def overlap(a, b):
    shared = ImageChops.multiply(a, b).histogram()[255]
    return 2*shared/max(1, a.histogram()[255]+b.histogram()[255])


def illumination(photo, artwork, track):
    def median(image, x, y, radius):
        return ImageStat.Stat(image.crop((x-radius, y-radius, x+radius, y+radius))).median[:3]

    difference = ImageChops.difference(photo.convert("RGB"), artwork.convert("RGB"))
    for name, box, limit in [
        ("full face", (0,0,2200,500), 5.1),
        ("upper left", (0,0,500,145), 4.5),
        ("divider", (0,330,2200,346), 11),
        ("lower band", (0,346,2200,500), 6),
        ("chevrons", (1300,379,1940,477), 8),
    ]:
        error = sum(ImageStat.Stat(difference.crop(box)).mean)/3
        print(f"Track {track+1} {name} mean absolute RGB error {error:.2f}/255")
        if error > limit:
            parser.error(f"Track {track+1} {name} differs from the photograph.")

    field = [(x, y, 10) for x in (1700, 1830, 1950, 2070, 2160) for y in (65, 114)]
    white = [(x, y, 10) for x in (20, 290, 670, 1400) for y in (14, 80, 317)]
    strip = [(x, y, 10) for x in (230, 520, 760, 938, 1250, 1980) for y in (365, 420, 480)]
    starts = [(1326, 428), (1530, 426), (1736, 426)] if track else [(1340, 430), (1540, 430), (1738, 428)]
    arrows = [(start+37*i+48, y, 4) for start, y in starts for i in range(4)]
    for name, samples in [("paper", white), ("destination", field), ("band", strip), ("arrows", arrows)]:
        errors = [abs(a-b) for point in samples
                  for a, b in zip(median(photo, *point), median(artwork, *point))]
        mean = sum(errors)/len(errors)
        print(f"Track {track+1} {name} mean absolute RGB error {mean:.2f}/255, peak {max(errors)}")
        if mean > 5 or max(errors) > 16:
            parser.error(f"Track {track+1} {name} illumination differs from the photograph.")


def ink_overlap(photo, artwork, track):
    for name, left, top, right, bottom, threshold in [
        ("kana", 892, 47, 1328, 97, 197),
        ("kanji", 800, 102, 1436, 231, 181),
        ("roman", 897, 252, 1343, 334, 194),
    ]:
        shift = 35 if track else 0
        box = (left-shift, top, right-shift, bottom)
        source = ImageOps.grayscale(photo.crop(box)).point(lambda v: 255 if v < threshold else 0)
        model = ImageOps.grayscale(artwork.crop(box)).point(lambda v: 255 if v < 184 else 0)
        score = overlap(source, model)
        print(f"Track {track+1} {name} ink Dice {score:.3f}")
        if score < .98:
            parser.error(f"Track {track+1} {name} strokes no longer match the reference.")
        if name == "kana":
            for j, letter in enumerate("こくさいてんじじょう"):
                x = 5 + 43*j
                region = (x, 0, x+43, bottom-top)
                match = overlap(source.crop(region), model.crop(region))
                print(f"  {j+1} {letter} {match:.3f}")
                if match < .96:
                    parser.error(f"Track {track+1} kana {j+1} ({letter}) missing or displaced.")


def adjacent_ink(photo, artwork, track):
    for side, bounds in enumerate(((22, 538), (1660 if track == 0 else 1900, 2176))):
        x, end = bounds
        name = "Tokyo Teleport" if side != track else "Shinonome"
        if side:
            source = photo.getchannel("R")
            red = artwork.getchannel("R")
            # Sample the unprinted row above the destination to account for the backlight gradient.
            background = red.crop((0, 120, red.width, 121)).resize(red.size)
            contrast = ImageChops.subtract(red, background)
            midpoint = ImageChops.invert(background).point(lambda v: v//2)
            model = ImageChops.subtract(contrast, midpoint).point(lambda v: 255 if v else 0)
            thresholds = (176, 185, 168) if track == 0 else (130, 145, 130)
        else:
            gray = ImageOps.grayscale(photo.crop((0, 0, 560, 342)))
            light = gray.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(6))
            source = ImageChops.subtract(light, gray)
            model = ImageOps.grayscale(artwork).point(lambda v: 255 if v < 193 else 0)
            thresholds = (30, 37, 32) if track == 0 else (27, 39, 30)
        source = source.filter(ImageFilter.GaussianBlur(.9))
        for (label, y, bottom), threshold in zip([("kana",148,190), ("kanji",190,272), ("roman",274,330)], thresholds):
            region = (x, y, end, bottom)
            reference = source.crop(region).point(lambda v: 255 if v > threshold else 0)
            score = overlap(reference, model.crop(region))
            print(f"Track {track+1} {name} {label} ink Dice {score:.3f}")
            if score < .98:
                parser.error(f"Track {track+1} {name} {label} differs from the photograph.")
        if name == "Tokyo Teleport":
            stem = 2124 if track == 0 else 478
            glyph = model.crop((stem-12, 190, stem+43, 270))
            if not glyph.getpixel((12,12)):
                parser.error("Missing final ト in 東京テレポート.")
            ImageDraw.floodfill(glyph, (12,12), 128)
            if glyph.getpixel((12,62)) != 128 or glyph.getpixel((45,39)) != 128:
                parser.error("Broken final ト in 東京テレポート.")

    centres = [(84,426,30,"02"),(1120,426,48,"03"),(2118,426,29,"04")] if track == 0 else [
        (70,425,29,"04"),(1080,425,48,"03"),(2124,424,30,"02")]
    for (x,y,r,number), threshold in zip(centres, (130,161,125) if track == 0 else (108,158,131)):
        box = (x-r,y-r,x+r,y+r)
        mask = Image.new("L",(2*r,2*r))
        ImageDraw.Draw(mask).ellipse((0,0,2*r-1,2*r-1),fill=255)
        ref = ImageOps.grayscale(photo.crop(box)).filter(ImageFilter.GaussianBlur(.9)).point(lambda v: 255 if v > threshold else 0)
        panel = ImageOps.grayscale(artwork.crop(box)).point(lambda v: 255 if v > 145 else 0)
        score = overlap(ImageChops.multiply(ref,mask),ImageChops.multiply(panel,mask))
        print(f"Track {track+1} R{number} ink Dice {score:.3f}")
        if score < .98:
            parser.error(f"Track {track+1} R{number} badge lettering differs from the photograph.")


def landmarks(image, track):
    gray = ImageOps.grayscale(image)
    left = ImageChops.subtract(gray.filter(ImageFilter.GaussianBlur(4)), gray)
    right = image.getchannel("R")
    for name, top, bottom in [("kana", 74, 94), ("kanji", 94, 136), ("roman", 136, 166)]:
        for side, channel, x, end, threshold in [("left", left, 12, 300, 24), ("right", right, 828, 1090, 177)]:
            crop = channel.crop((x, top, end, bottom))
            box = crop.point(lambda v: 255 if v > threshold else 0).getbbox()
            if not box:
                raise ValueError(f"Missing {side} {name}")
            l, t, r, b = box
            yield f"{side} {name}", (x+l, top+t, x+r, top+b)

    for y in (19, 84, 148):
        row = right.crop((708, y-2, 866, y+3)).resize((158, 1))
        levels = [row.getpixel((x, 0)) for x in (8, 60 if track == 0 else 90, 116 if track == 0 else 150)]
        edges = []
        for high, low in zip(levels, levels[1:]):
            if high-low < 12:
                raise ValueError("Missing colour transition")
            edges.append(708+next(x for x in range(8, 151) if row.getpixel((x, 0)) < (high+low)/2))
        yield f"curve y={y}", (edges[0], y, edges[1], y)

    for label, region, threshold, light in [
        ("kana", (405, 12, 690, 54), 188, False),
        ("kanji", (370, 50, 726, 119), 175, False),
        ("roman", (409, 120, 689, 168), 178, False),
        ("left badge", (6, 178, 82, 241), 128, True),
        ("centre badge", (491, 172, 607, 250), 153, True),
        ("right badge", (1018, 178, 1099, 241), 129, True),
        ("arrow 1", (665, 180, 774, 244), 155, True),
        ("arrow 2", (780, 180, 874, 244), 155, True),
        ("arrow 3", (880, 180, 974, 244), 155, True),
    ]:
        crop = gray.crop(region).filter(ImageFilter.MedianFilter(3)) if label.startswith("arrow") else gray.crop(region)
        box = crop.point(lambda x: 255 if (x > threshold) == light else 0).getbbox()
        if not box:
            raise ValueError("Missing " + label)
        l, t, r, b = box
        yield label, (region[0] + l, region[1] + t, region[0] + r, region[1] + b)


corners = [
    (574, 1144, 574, 1726, 3115, 1706, 3115, 1143),
    (448, 993, 448, 1610, 3222, 1671, 3222, 1029),
]
worst = 0
for i, photo in enumerate(args.photos):
    source = Image.open(photo)
    if source.size != (3648, 2736):
        parser.error("Expected the two original 3648 × 2736 images in track order.")
    target = source.transform((1100, 250), Image.Transform.QUAD, corners[i], Image.Resampling.BICUBIC)
    width = 2.6
    panels = [s for s in signs if s["matrix"][13] < -3 and s["matrix"][14] < -536 and (s["matrix"][14] > -545.25) == (i==0)
              and abs(s["size"][0] - width) < .001 and abs(s["size"][1] - width / 4.4) < .001]
    if len(panels) != 10 or len({s["image"] for s in panels}) != 1:
        parser.error(f"Track {i+1} needs ten matching R03 panels.")
    side = 1 if i==0 else -1
    surrounds = [s for s in signs if abs(s["matrix"][14]+545.25-side*8.822) < .003 and
                 abs(s["matrix"][13]+6.6-(s["matrix"][12]-86.8)*.005) < .003 and s["size"][1] > 4]
    if len(surrounds) != 10 or len({s["image"] for s in surrounds}) != 2:
        parser.error(f"Expected two wall designs across ten track {i+1} surrounds.")
    reference_ratio = (3115-574)/(3212-462) if i==0 else (3222-448)/(3324-343)
    for panel in panels:
        x, y, z = panel["matrix"][12:15]
        matches = [s for s in surrounds if abs(s["matrix"][12]-x) < .001 and abs(s["matrix"][13]-y) < .001
                   and abs((s["matrix"][14]-z)*side-.032) < .001]
        if len(matches) != 1:
            parser.error("Missing or duplicate wall surround.")
        ratio = panel["size"][0]/matches[0]["size"][0]
        if abs(ratio/reference_ratio-1) > .005:
            parser.error(f"Track {i+1} face to surround ratio differs by over 0.5%.")
    print(f"Track {i+1} face to surround width ratio, photo {reference_ratio:.3f}, model {ratio:.3f}")
    model = Image.open(args.data / panels[0]["image"])
    if model.size != (2200, 500):
        parser.error("Nameplate downsampled during export.")
    full = source.transform(model.size, Image.Transform.QUAD, corners[i], Image.Resampling.BICUBIC)
    if i == 0 and args.views:
        for label, path, size, box, limit in [
            ("Native", args.views[0], (1280,800), (460,359,820,441), 5.1),
            ("Web", args.views[1], (900,600), (336,273,567,326), 6.5),
        ]:
            frame = Image.open(path)
            if frame.size != size:
                parser.error(f"Unexpected {label} Track 1 view dimensions.")
            panel = frame.crop(box).convert("RGB")
            reference = full.resize(panel.size, Image.Resampling.LANCZOS)
            diff = ImageChops.difference(reference, panel)
            error = sum(ImageStat.Stat(diff).mean)/3
            print(f"{label} Track 1 projected mean absolute RGB error {error:.2f}/255")
            if error > limit:
                parser.error(f"{label} Track 1 panel differs from the photograph.")
    illumination(full, model, i)
    ink_overlap(full, model, i)
    adjacent_ink(full, model, i)
    for (label, expected), (_, measured) in zip(landmarks(target, i), landmarks(model.resize(target.size), i)):
        errors = [abs(u-v)/size for u, v, size in zip(expected, measured, [1100, 250, 1100, 250])]
        print(f"Track {i+1} {label:12} photo {expected} model {measured} max edge displacement {max(errors):.2%}")
        worst = max(worst, *errors)
print(f"Maximum edge displacement as a fraction of panel width or height {worst:.2%}")
raise SystemExit(worst > .01)
