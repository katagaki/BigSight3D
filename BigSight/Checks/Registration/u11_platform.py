import argparse
from itertools import groupby
from statistics import median

from PIL import Image, ImageChops, ImageStat


parser = argparse.ArgumentParser(description="Compare U11 platform edges with the 1200 × 900 photograph.")
parser.add_argument("render")
parser.add_argument("--reference", help="Optional 1200 × 900 platform photograph for brightness measurements")
args = parser.parse_args()
image = Image.open(args.render).convert("RGB")
if image.size != (1280, 800):
    raise ValueError("Expected a 1280 × 800 u11-photo render")
image = image.resize((1200, 900), box=(640 - 1600 / 3, 0, 640 + 1600 / 3, 800))


def edges(rows, lo, hi, match, continuous=False, vertical=False):
    limits = []
    for y in rows:
        xs = [x for x in range(lo, hi) if match(*image.getpixel((y, x) if vertical else (x, y)))]
        if match is pier and vertical:
            # A narrow metal seam crosses each column jacket.
            xs = sorted(xs + [x+1 for x, y2 in zip(xs, xs[1:]) if y2 == x+2])
        if continuous:
            runs = groupby(enumerate(xs), key=lambda item: item[1] - item[0])
            xs = max(([x for _, x in run] for _, run in runs), key=len, default=[])
        if len(xs) >= (hi - lo) * 0.25:
            limits.append((xs[0], xs[-1]))
    if len(limits) < len(rows) * 0.5:
        raise ValueError(f"Missing landmark in {lo}..{hi} at scan line {rows.start}")
    return [round(median(v)) for v in zip(*limits)]


def white(r, g, b):
    return min(r, g, b) > 200 and max(r, g, b) - min(r, g, b) < 6


def sign_edges(columns):
    # The white margins span the sign, unlike the lamps and skylights above it.
    rows = [y for y in range(277, 370)
            if sum(white(*image.getpixel((x, y))) for x in columns) >= 0.75 * len(columns)]
    if not rows or rows[-1] - rows[0] < 23:
        raise ValueError(f"Missing sign at column {columns.start}")
    return [rows[0], rows[-1]]


def glass(r, g, b):
    return g > 90 and (g - r) > 0.18 * g and abs(g - b) < 0.08 * g


def pier(r, g, b):
    return 125 < r < 185 and -2 <= r - b < 32 and abs(g - r) < 12


def compare(axis, dimension, measurements):
    errors = []
    for name, expected, actual in measurements:
        delta = [x - ref for x, ref in zip(actual, expected)]
        errors.extend(map(abs, delta))
        print(f"{name:14} {axis} photo {expected}  model {actual}  error {delta} px")
    print(f"{axis} median {median(errors):g} px, maximum {max(errors)} px")
    if max(errors) > dimension * 0.02:
        raise SystemExit(f"A landmark moved more than 2% of the {dimension} px {axis} dimension")


compare("horizontal", image.width, [
    ("Platform 2", (292, 424), edges(range(307, 341), 248, 452, white)),
    ("Platform 1", (742, 873), edges(range(307, 341), 709, 919, white)),
    ("Glass guard", (445, 722), edges(range(500, 552), 390, 765, glass)),
    ("Left pier", (144, 191), edges(range(391, 543), 65, 212, pier, True)),
    ("Right pier", (969, 1015), edges(range(391, 543), 935, 1076, pier, True)),
])
compare("vertical", image.height, [
    ("Platform 2", (301, 342), sign_edges(range(300, 414))),
    ("Platform 1", (301, 342), sign_edges(range(750, 861))),
    ("Glass guard", (485, 568), edges(range(490, 545), 448, 598, glass, True, True)),
    ("Left pier", (330, 615), edges(range(151, 180), 290, 670, pier, True, True)),
    ("Right pier", (330, 616), edges(range(980, 1009), 290, 670, pier, True, True)),
])

def indicator(lo, hi, minimum):
    rows = []
    for y in range(394, 421):
        xs = [x for x in range(lo, hi) if sum(image.getpixel((x, y))) < 279]
        if len(xs) >= minimum:
            rows.append(((xs[0] + xs[-1]) / 2, y))
    if len(rows) < 5:
        raise ValueError(f"Missing platform indicator in columns {lo}..{hi}")
    return tuple(round(median(v)) for v in zip(*rows))


def warning(lo, hi):
    marks = []
    for y in range(440, 530):
        for x in range(lo, hi):
            r, g, b = image.getpixel((x, y))
            if r > 85 and r-g > 22 and r-b > 20:
                marks.append((x, y))
    if len(marks) < 12:
        raise ValueError(f"Missing door warning in columns {lo}..{hi}")
    return tuple(round(median(v)) for v in zip(*marks))


indicators = [
    ("Track 2 decal", (55, 481), warning(0, 138)),
    ("Track 1 decal", (1100, 485), warning(1025, 1200)),
    ("Track 2 LED", (503, 411), indicator(479, 524, 22)),
    ("Track 1 LED", (669, 412), indicator(644, 692, 22)),
    ("Track 2 clock", (534, 411), indicator(522, 542, 9)),
    ("Track 1 clock", (638, 411), indicator(625, 646, 9)),
]
for name, (x, y), (a, b) in indicators:
    print(f"{name:14} photo {(x, y)}  model {(a, b)}  error {(a - x, b - y)} px")
    if abs(a - x) > 10 or abs(b - y) > 10:
        raise SystemExit(f"{name} centre moved more than 10 px")


if args.reference:
    photo = Image.open(args.reference).convert("L")
    if photo.size != image.size:
        raise ValueError("Expected the 1200 × 900 reference photograph")
    model = image.convert("L")
    for name, frame in [("photo", photo), ("model", model)]:
        profile = [median(frame.getpixel((x, y)) for y in range(13, 18)) for x in range(370, 794)]
        grooves = []
        for i in range(8, len(profile)-8):
            depth = min(profile[i-8], profile[i+8])-profile[i]
            if depth > 16 and profile[i] == min(profile[i-6:i+7]) and (not grooves or i-grooves[-1] > 12):
                grooves.append(i)
        pitch = [b-a for a, b in zip(grooves, grooves[1:])]
        spacing = f"{median(pitch):g} px" if pitch else "unresolved"
        print(f"Roof seams in {name}: {len(grooves)} visible, median spacing {spacing}")
    for name, box in [("Near train aisle", (0, 634, 310, 748)),
                      ("Far train aisle", (207, 562, 406, 608)),
                      ("Open aisle", (921, 624, 1200, 724))]:
        samples = []
        for frame in (photo, model):
            mask = frame.crop(box).point(lambda value: 255 if value > 172 else 0)
            count = mask.histogram()[255]
            if not count:
                samples.append("no direct light")
                continue
            points = [(x, y) for y in range(mask.height) for x in range(mask.width) if mask.getpixel((x, y))]
            x, y = [round(sum(values)/count+origin) for values, origin in zip(zip(*points), box)]
            samples.append(f"{count} bright pixels at ({x}, {y})")
        print(f"{name}: photo {samples[0]}, model {samples[1]}")
    for name, box in [("Bench and bins", (280, 600, 860, 900)),
                      ("Left pan", (400, 708, 475, 783)), ("Right pan", (705, 711, 765, 780))]:
        sample = ImageChops.difference(photo.crop(box), model.crop(box))
        print(f"{name:14} mean absolute luminance error {ImageStat.Stat(sample).mean[0]:.1f} / 255")
    for width, height in [(1200, 900), (120, 90), (24, 18)]:
        size = (width, height)
        frames = [frame.resize(size, Image.Resampling.BOX) for frame in (photo, model)]
        error = ImageStat.Stat(ImageChops.difference(*frames)).mean[0]
        print(f"Full-frame mean absolute luminance error at {width} × {height}: {error:.1f} / 255")
    offsets = []
    for name, box in [
        ("Roof", (475, 35, 690, 240)),
        ("Train side", (4, 388, 120, 577)),
        ("Open side", (1046, 388, 1199, 577)),
        ("Left aisle", (261, 615, 410, 737)),
        ("Pier", (151, 400, 178, 594)),
        ("Right aisle", (874, 623, 963, 825)),
    ]:
        target, value = [ImageStat.Stat(frame.crop(box)).median[0] for frame in (photo, model)]
        offsets.append(abs(value - target))
        print(f"{name:14} median brightness  photo {target}  model {value}")
    print(f"Mean absolute brightness difference {sum(offsets) / len(offsets):.1f} on a 0–255 scale")
