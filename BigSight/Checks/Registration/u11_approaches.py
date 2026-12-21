import argparse
from itertools import groupby
from pathlib import Path
from statistics import median

from PIL import Image, ImageChops, ImageStat


parser = argparse.ArgumentParser(description="Compare U11 concourse and street landmarks with 4:3 photographs.")
parser.add_argument("views", type=Path)
parser.add_argument("--renewal", type=Path, help="Operator’s 708 × 531 gate photograph")
parser.add_argument("--street", type=Path, help="4:3 entrance 1A photograph")
args = parser.parse_args()


def frame(name):
    image = Image.open(args.views / f"u11-{name}.png").convert("RGB")
    if image.size != (1280, 800):
        raise ValueError("Expected a 1280 × 800 render")
    return image


def spans(hits, minimum):
    for _, run in groupby(enumerate(hits), key=lambda item: item[1] - item[0]):
        xs = [x for _, x in run]
        if len(xs) >= minimum:
            yield xs


def panel(image, rows, left, right, color, minimum=1):
    limits = []
    for y in rows:
        hits = [x for x in range(left, right) if color(*image.getpixel((x, y)))]
        hits = [x for run in spans(hits, minimum) for x in run]
        if len(hits) > (right - left) / 4:
            limits.append((hits[0], hits[-1]))
    if len(limits) < len(rows) / 2:
        raise ValueError("Missing sign")
    return [round(median(values)) for values in zip(*limits)]


def navy(r, g, b):
    return b - r > 26 and r < 65


def green(r, g, b):
    return g - r > 23 and g - b > 8


def tower_bands(image):
    counts = []
    for x in range(15, 177, 5):
        line = [image.getpixel((x, y)) for y in range(270)]
        counts.append(sum(line[y-1] < line[y] >= line[y+1] and
                          line[y] > max(line[y-2], line[y+2]) + 15 for y in range(6, 268)))
    return median(counts)


street = frame("street")
if args.street:
    original = Image.open(args.street).convert("L")
    if original.width * 3 != original.height * 4:
        raise ValueError("Expected a 4:3 entrance photograph")
    photo = original.resize((920, 690))
    model = street.convert("L").resize(photo.size, box=(640-1600/3, 0, 640+1600/3, 800))
    delta = ImageChops.difference(photo, model)
    reference_count, model_count = tower_bands(photo), tower_bands(model)
    print(f"Frontier   horizontal bands in sample, photo {reference_count}, model {model_count}")
    if abs(reference_count - model_count) > 2:
        raise SystemExit("Check the glazing behind entrance 1A")
    shifts = []
    for x in (5, 60, 120):
        for y in (16, 95, 180):
            sample = photo.crop((x, y, x+50, y+78))
            def error_at(offset):
                patch = model.crop((x, y-offset, x+50, y+78-offset))
                return ImageStat.Stat(ImageChops.difference(sample, patch)).mean[0]
            shifts.append(min(range(-9, 10), key=error_at))
    print(f"Frontier   best vertical offsets {shifts} px")
    for name, area in [("Frontier", (8, 8, 180, 268)), ("Roof", (50, 300, 345, 409)), ("Stairs", (85, 450, 322, 574)),
                       ("Sidewalk", (0, 618, 526, 690)), ("Directory", (575, 335, 695, 615)),
                       ("Bridge", (363, 316, 562, 447)), ("Windows", (676, 158, 920, 378)),
                       ("Underside", (658, 409, 914, 555)), ("Entrance", (0, 294, 710, 690)),
                       ("Street", (0, 0, 920, 690))]:
        print(f"{name:10} mean absolute luminance error {ImageStat.Stat(delta.crop(area)).mean[0]:.1f} / 255")

facade = frame("elevation")
gray = facade.convert("L")
post = [x for x in range(460, 550) if sum(gray.getpixel((x, y)) < 90 for y in range(367, 491)) >= 118]
if len(post) < 8:
    raise ValueError("Missing the signal pole in front of the station")
band = [x for x in range(760, 982) if sum(navy(*facade.getpixel((x, y))) for y in range(440, 500)) >= 5]
gate = frame("renewal")
rows = []
for y in range(482, 492):
    hits = []
    for x in range(120, 1055):
        r, g, b = gate.getpixel((x, y))
        if abs(r-b) > 27 and max(r, b)-g > 16:
            hits.append(x)
    hits = sorted(hits+[a+1 for a, b in zip(hits, hits[1:]) if b-a == 2])
    fronts = list(spans(hits, 13))
    if len(fronts) == 8:
        # The two ticket slots occupy the left half of their cabinets.
        rows.append([round(median(run) - (len(run)/2 if i in (2, 4) else 0))
                     for i, run in enumerate(fronts)])
if len(rows) < 5:
    raise ValueError("Expected eight colored gate fronts")
centers = [round(median(xs)) for xs in zip(*rows)]

if args.renewal:
    photo = Image.open(args.renewal).convert("L")
    if photo.size != (708, 531):
        raise ValueError("Expected the 708 × 531 gate photograph")
    model = gate.convert("L").resize(photo.size, box=(640-1600/3, 0, 640+1600/3, 800))
    delta = ImageChops.difference(photo, model)
    for name, top, bottom in [("Ceiling", 0, 150), ("Passage", 150, 260), ("Cabinets", 260, 350),
                              ("Floor", 350, 531), ("Gate hall", 0, 531)]:
        error = ImageStat.Stat(delta.crop((0, top, 708, bottom))).mean[0]
        print(f"{name:10} mean absolute luminance error {error:.1f} / 255")

errors = []
for name, width, marks, measured in [
    ("Gates", 708, [43, 137, 219, 283, 371, 441, 513, 609], centers),
    ("Gate sign", 708, [196, 526], panel(gate, range(241, 255), 270, 952, lambda r, g, b: max(r, g, b) < 40, 90)),
    ("1A sign", 720, [50, 268], panel(street, range(477, 498), 138, 561, navy)),
    ("Map flag", 1050, [695, 742], panel(street, range(438, 446), 800, 891, green)),
    ("Signal", 920, [350], [round(median(post))]),
    ("Facade", 720, [478, 564], [min(band), max(band)]),
]:
    expected = [round(640 + (x / width - 0.5) * 800 * 4 / 3) for x in marks]
    offsets = [a - b for a, b in zip(measured, expected)]
    print(f"{name:10} photo {expected} model {measured} error {offsets} px")
    errors.extend(map(abs, offsets))
if max(errors) > 800 * 4 / 3 * 0.02:
    raise SystemExit("Landmark outside 2% of the cropped frame width")


for name, limits, columns, bounds, color in [
    ("1A height", [412, 434], range(190, 498), (445, 522), navy),
    ("Map height", [372, 423], range(797, 879), (385, 510), green),
]:
    ys = [y for y in range(*bounds)
          if sum(color(*street.getpixel((x, y))) for x in columns) > 0.36 * len(columns)]
    if not ys:
        raise ValueError(f"Missing {name}")
    expected = [round(y * 800 / 690) for y in limits]
    measured = [ys[0], ys[-1]]
    offsets = [a - b for a, b in zip(measured, expected)]
    print(f"{name:10} photo {expected} model {measured} error {offsets} px")
    if max(map(abs, offsets)) > 800 * 0.02:
        raise SystemExit(f"{name} outside 2% of frame height")
print(f"Horizontal Median {median(errors):g} px, maximum {max(errors)} px")
