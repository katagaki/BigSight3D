#!/usr/bin/env python3
"""Measure the square floor inlays in East Galleria at three fixed photo rows.

python3 -B inlay_compare.py --photo img-east-05.jpg --views Verification

Requires Pillow. The photo remains fixed. The two hall signs align the render
as in crossing_compare. Physical sizes are estimates assuming the registered
model camera and flat aisle, with no lens correction or survey calibration.
"""
import argparse
from math import cos, pi, radians, sin, tan
from pathlib import Path
from statistics import mean, median

from crossing_compare import CROP, SIZE, anchors, load, measure

ROWS = (355, 380, 414)
# galleria-crossing-trusses camera and top of the .galleryStripe inlays.
HEIGHT = 6.80 - (5.60 + 0.078)
PITCH, YAW = 0.006, -pi/2-0.009
FOCAL = (CROP[3]-CROP[1])/2 / tan(radians(54.5)/2)


def lateral(x, y, shift):
    """Lateral displacement in mm from a ray through an aligned pixel centre."""
    dx, dy = shift
    u = ((x+0.5-dx)/SIZE[0]-0.5)*(CROP[2]-CROP[0])/FOCAL
    v = (0.5-(y+0.5-dy)/SIZE[1])*(CROP[3]-CROP[1])/FOCAL
    down = -cos(PITCH)*v-sin(PITCH)
    across = -sin(YAW)*u+cos(YAW)*(sin(PITCH)*v-cos(PITCH))
    return 1000*HEIGHT*across/down


def samples(image, y, shift):
    # A three-line median suppresses isolated grain. Find dark runs before
    # windowing so a continuous skirt shadow cannot masquerade as a square.
    start = None
    hits = [[] for _ in range(4)]
    for x in range(image.width+1):
        if x < image.width and median(image.getpixel((x, j)) for j in (y-1, y, y+1)) < 143:
            if start is None:
                start = x
            continue
        if start is None:
            continue
        centre, width = (start+x-1)/2, x-start
        start = None
        lateral_mm = lateral(centre, y, shift)
        width_mm = lateral(centre+width/2, y, shift)-lateral(centre-width/2, y, shift)
        if not 50 <= width_mm <= 150:
            continue
        # Broad search windows include both the original and adjusted rows.
        if 730 <= abs(lateral_mm) <= 1070:
            index = 1 if lateral_mm < 0 else 2
        elif 1190 <= abs(lateral_mm) <= 1420:
            index = 0 if lateral_mm < 0 else 3
        else:
            continue
        hits[index].append((centre, width, lateral_mm, width_mm))
    if any(len(h)>1 for h in hits) or not hits[1] or not hits[2] or not (hits[0] or hits[3]):
        raise ValueError(f"Ambiguous or missing inlays at y={y}, counts {[len(h) for h in hits]}")
    return [h[0] if h else None for h in hits]


def dimensions(row):
    inner = (row[2][2]-row[1][2])/2
    # The left outer square touches the skirt shadow at y=414 in East 05.
    # Measure the visible outer offsets from the centre of the inner pair.
    axis = (row[1][2]+row[2][2])/2
    outer = median(abs(s[2]-axis) for s in (row[0], row[3]) if s)
    width = median(s[3] for s in row if s)
    return inner, outer, width


def compare_marks(reference, projected):
    """Compare the same visible marks even when a render loses a square."""
    pairs = []
    for key, mark in reference.items():
        if not projected.get(key):
            raise ValueError(f"Missing render inlay at {key}")
        pairs.append((mark, projected[key]))
    return tuple(mean(abs(a[i]-b[i]) for a,b in pairs) for i in (0,1))


def report(photo, views):
    ref = load(photo, photo=True)
    current = load(views)
    fit = measure(ref, anchors(ref), current)
    if max(fit["residual_px"].values()) > 5:
        raise ValueError("East signs disagree. Check the camera and crop.")
    shift = tuple(fit["translation"])
    dx, dy = shift
    aligned = current.crop((-dx, -dy, current.width-dx, current.height-dy))
    print(f"Render shift {shift} px. Each cell gives centre x / width in px. A dash marks an obscured square.")
    print("  y  Source   N outer    N inner    S inner    S outer      Inner   Outer   Width (mm)")
    results = {"Photo": [], "Render": []}
    marks = {"Photo": {}, "Render": {}}
    for y in ROWS:
        for name, image in (("Photo", ref), ("Render", aligned)):
            row = samples(image, y, shift)
            marks[name].update({(y,i):cell for i,cell in enumerate(row) if cell})
            dims = dimensions(row)
            results[name].append(dims)
            cells = [f"{s[0]:5.1f}/{s[1]:2d}" if s else "    -   " for s in row]
            print(f"{y}  {name:7}  "+"   ".join(cells)+"   "+" ".join(f"{n:7.1f}" for n in dims))
    centre,width = compare_marks(marks["Photo"],marks["Render"])
    print(f'{len(marks["Photo"])} visible marks, horizontal centre MAE {centre:.2f} px, width MAE {width:.2f} px')
    print("Three-row median estimates using the registered 54.5 degree camera, 1.122 m above the inlays.")
    for name, label in (("Render", "Measured render"), ("Photo", "Suggested from photo")):
        inside, outside, width = map(median, zip(*results[name]))
        print(f"{label}   inner offset {inside:.0f} mm   outer offset {outside:.0f} mm   square width {width:.0f} mm")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--photo", type=Path, required=True)
    parser.add_argument("--views", type=Path, required=True, help="Views directory or galleria-crossing-trusses.png")
    args = parser.parse_args()
    try:
        report(args.photo, args.views)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
