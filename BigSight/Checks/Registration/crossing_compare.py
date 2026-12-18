#!/usr/bin/env python3
"""Measure the East 4 to East 2 crossing against the fixed venue photograph.

python3 crossing_compare.py --photo east.jpg --before fit.png --current views
Requires Pillow. Use https://www.bigsight.jp/organizer/facilities/img/img-east-05.jpg
and the 54.5 degree galleria-crossing-trusses camera. The photo is never scaled
or shifted. Only the render receives an integer translation fitted to both signs.
Local tone and row contrast are image measurements, not construction tolerances.
"""
import argparse
import json
import math
from pathlib import Path
from statistics import mean, median, pstdev

from PIL import Image, ImageChops, ImageStat

SIZE = (632, 447)
CROP = (74, 0, 1206, 800)
# Fixed boxes in native photo pixels. The first includes both girders.
REGIONS = {
    "crossing": (224, 139, 399, 172),
    "cloth above": (224, 94, 399, 134),
    "East 4": (223, 182, 253, 226),
    "East 2": (339, 199, 367, 226),
    "stone aisle": (272, 279, 347, 436),
    # The north suite fronts appear on the left looking down the aisle.
    # Keep the already recessed south shop separate from its neighbours.
    "north wall": (5, 182, 150, 222),
    "south wall": (561, 182, 628, 221),
    "north beam": (6, 159, 115, 178),
    "south beam": (543, 160, 626, 177),
    "south shop": (480, 189, 538, 220),
}


def load(path, photo=False):
    if not photo and path.is_dir():
        path = path / "galleria-crossing-trusses.png"
    with Image.open(path) as source:
        expected = SIZE if photo else (1280, 800)
        if source.size != expected:
            raise ValueError(f"{path} expected {expected}, got {source.size}")
        if photo:
            return source.convert("L")
        return source.convert("RGB").crop(CROP).resize(SIZE, Image.Resampling.LANCZOS).convert("L")


def sign_top(image, name, left, right, low, high, min_width):
    # Find the uninterrupted dark sign body below the painted number but
    # above the handrail. Ignore isolated dark posts beside the sign.
    start = left
    runs = []
    for x in range(left, right):
        if median(image.getpixel((x, y)) for y in range(220, 224)) >= 60:
            start = x + 1
        elif x - start + 1 >= min_width:
            runs.append((x - start + 1, start, x))
    if not runs:
        raise ValueError(f"Cannot locate {name}. Check the crossing camera and crop.")
    _, a, b = max(runs)
    x = (a + b) // 2
    # Use the strongest downward step over the five centre pixels. Its
    # location is less sensitive to exposure than a fixed brightness cutoff.
    profile = {y: median(image.getpixel((i, y)) for i in range(x-2, x+3))
               for y in range(low-2, high+2)}
    edges = {y: (profile[y-2] + profile[y-1] - profile[y] - profile[y+1]) / 2
             for y in range(low, high+1)}
    top = max(edges, key=edges.get)
    if edges[top] < 20:
        raise ValueError(f"Weak {name} top edge. Check the input view.")
    return ((a + b) / 2, top)


def anchors(image):
    return {"East 4": sign_top(image, "East 4", 227, 250, 186, 201, 10),
            "East 2": sign_top(image, "East 2", 344, 364, 203, 215, 5)}


def aisle_profile(region):
    """Separate repeating cross-aisle shadows from longitudinal reflection bands."""
    def spread(image):
        rows = [ImageStat.Stat(image.crop((0, y, image.width, y+1))).mean[0]
                for y in range(image.height)]
        return round(pstdev(rows), 3)
    return {"row_sd": spread(region), "column_sd": spread(region.transpose(Image.Transpose.TRANSPOSE))}


def skylight_profile(image, dx=0, dy=0):
    """Sample parallel roof features along rays from the photo vanishing point.

    Use the same sign alignment for every ray. Bright samples are a proxy
    for exposed glazing, including glare on any intervening steel.
    """
    result = {}
    for label, slope in (("fascia", 0.80), ("glazing", 1.06), ("fabric", 1.22)):
        result[label] = {}
        for side, sign in (("north", -1), ("south", 1)):
            values = [image.getpixel((312 + sign*i - dx, round(227 - slope*i) - dy))
                      for i in range(120, 186) if round(227 - slope*i) >= 10]
            result[label][side] = {"median": median(values), "bright": sum(x >= 210 for x in values),
                                   "samples": len(values)}
    return result


def contrast(region):
    # Horizontal chords change the row average across the span. Roof ribs
    # alone largely cancel. Compare spread as well as the darkest row.
    levels = [ImageStat.Stat(region.crop((0, y, region.width, y+1))).mean[0]
              for y in range(region.height)]
    return {"row_sd": round(pstdev(levels), 3),
            "darkest_y": REGIONS["crossing"][1] + levels.index(min(levels))}


def measure(photo, reference, render):
    marks = anchors(render)
    offsets = [(reference[k][0]-x, reference[k][1]-y) for k, (x, y) in marks.items()]
    dx, dy = (round(mean(axis)) for axis in zip(*offsets))
    if max(abs(dx), abs(dy)) > 10:
        raise ValueError("Sign displacement exceeds 10 px. Check the input camera.")
    residuals = {k: round(math.hypot(x-dx, y-dy), 2)
                 for k, (x, y) in zip(marks, offsets)}
    result = {"signs": marks, "translation": (dx, dy), "residual_px": residuals, "regions": {}}
    result["skylight"] = skylight_profile(render, dx, dy)
    for name, box in REGIONS.items():
        l, t, r, b = box
        if l-dx < 0 or r-dx > render.width or t-dy < 0 or b-dy > render.height:
            raise ValueError(f"Aligned {name} falls outside the render. Check the camera.")
        target = photo.crop(box)
        fixed = render.crop(box)
        aligned = render.crop((l-dx, t-dy, r-dx, b-dy))
        def mae(image):
            return round(ImageStat.Stat(ImageChops.difference(target, image)).mean[0], 3)
        result["regions"][name] = {
            "fixed_mae": mae(fixed), "aligned_mae": mae(aligned),
            "fixed_median": ImageStat.Stat(fixed).median[0],
            "median": ImageStat.Stat(aligned).median[0],
        }
        if name == "crossing":
            result.update(contrast(aligned))
        if name == "stone aisle":
            result["aisle_profile"] = aisle_profile(aligned)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--photo", type=Path, required=True)
    parser.add_argument("--current", type=Path, required=True, help="PNG or views folder")
    parser.add_argument("--before", type=Path, help="Earlier PNG or views folder using the same camera")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    try:
        photo = load(args.photo, photo=True)
        reference = anchors(photo)
        report = {"photo": {"signs": reference, **contrast(photo.crop(REGIONS["crossing"])),
                            "aisle_profile": aisle_profile(photo.crop(REGIONS["stone aisle"])),
                            "skylight": skylight_profile(photo),
                            "medians": {k: ImageStat.Stat(photo.crop(v)).median[0] for k, v in REGIONS.items()}},
                  "render_crop": CROP, "regions": REGIONS}
        for label in ("before", "current"):
            path = getattr(args, label)
            if path:
                report[label] = measure(photo, reference, load(path))
    except (OSError, ValueError) as error:
        parser.error(str(error))
    if args.json:
        print(json.dumps(report, indent=2))
        return
    print("Fixed 632 x 447 venue photo. Mean absolute error (MAE) in 8-bit Pillow L.")
    print("Row SD is the spread of crossing-row means, not a structural accuracy score.")
    for label in ("photo", "before", "current"):
        if label not in report:
            continue
        values = report[label]
        print(label, "stone aisle brightness variation", values["aisle_profile"])
        print(f"\n{label}  {values['signs']}  row SD {values['row_sd']}  darkest row {values['darkest_y']}")
        if label != "photo":
            print(f"Render shift {values['translation']} px  residual distances {values['residual_px']} px")
            print("Region          fixed MAE   aligned MAE   photo/fixed/aligned medians")
            for name, region in values["regions"].items():
                print(f"{name:14} {region['fixed_mae']:9.3f} {region['aligned_mae']:13.3f}"
                      f"   {report['photo']['medians'][name]:3d}/{region['fixed_median']:3d}/{region['median']:3d}")


if __name__ == "__main__":
    main()
