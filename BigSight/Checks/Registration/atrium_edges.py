"""Compare the West Atrium floor in photo 40 and two hall-atrium-photo40 renders.

Requires Pillow. Use the original 80.07 degree vertical field of view and pose
for both renders. The inferred slab coordinates assume the same camera for
the photograph and serve as estimates only.
"""
import argparse
from math import cos, radians, sin, tan
from pathlib import Path
from statistics import mean, median

from PIL import Image, ImageChops, ImageFilter, ImageStat

from compare_views import srgb


SIZE = (1200, 800)
# Clear portions of the two corner diagonals. Skip the horizontal limestone
# joint at y=712 and the dark basalt squares crossing y=740 through 778.
ROWS = ((684, 701), (728, 735), (782, 795))
FOCAL = 400 / tan(radians(80.07 / 2))
PITCH = 0.041715


def slabs(x, y):
    """Intersect the pixel centre ray with the granite at y=0.06 metres."""
    u = (600 - x - 0.5) / FOCAL
    v = (400 - y - 0.5) / FOCAL
    t = (0.06 - 7.268) / (sin(PITCH) + v * cos(PITCH))
    dx = t * u
    dz = 86.66 + t * (cos(PITCH) - v * sin(PITCH)) - 107.3
    return (abs(dx) + abs(dz)) / 0.58


def edge(pixels, y, direction):
    """Find the strongest inward drop between two four-pixel shoulders."""
    def drop(x):
        return sum(pixels[x - direction * k, y] - pixels[x + direction * k, y]
                   for k in range(2, 6)) / 4

    columns = range(44, 150) if direction == 1 else range(1050, 1156)
    x = max(columns, key=drop)
    return x, drop(x), slabs(x, y)


def compare(photo, before, current):
    reference = srgb(photo)
    if abs(reference.width / reference.height - 1.5) > 0.01:
        raise ValueError("Expected the uncropped 3:2 West Atrium photo 40")
    frames = [reference.resize(SIZE, Image.Resampling.LANCZOS)]
    for path in (before, current):
        frame = srgb(path)
        if frame.size != SIZE:
            raise ValueError(f"{path} must be a 1200x800 hall-atrium-photo40 render")
        frames.append(frame)
    gray = [frame.convert("L") for frame in frames]
    smooth = [frame.filter(ImageFilter.GaussianBlur(1.2)) for frame in gray]
    blurred = [frame.filter(ImageFilter.GaussianBlur(2)) for frame in gray]
    print("Triples show photo/before/current. Errors compare before/current with the photo.")
    print("Rows are inclusive. Slabs estimate |dx| + |dz| from the inlay centre.")
    for side, direction, crop in (("West 1", 1, (60, 645, 150, 800)),
                                   ("West 2", -1, (1050, 645, 1140, 800))):
        regions = [frame.crop(crop) for frame in blurred]
        errors = [ImageStat.Stat(ImageChops.difference(regions[0], region)).mean[0]
                  for region in regions[1:]]
        print(f"{side} corner blurred luma MAE {errors[0]:.2f}/{errors[1]:.2f}")
        for start, end in ROWS:
            samples = [[edge(frame.load(), y, direction) for y in range(start, end + 1)]
                       for frame in smooth]
            medians = [tuple(map(median, zip(*rows))) for rows in samples]
            columns = list(zip(*medians))
            x, drop, radius = ["/".join(f"{v:.2f}" for v in col) for col in columns]
            offsets = [mean(abs(a[0] - b[0]) for a, b in zip(samples[0], rows))
                       for rows in samples[1:]]
            weak = " (weak transition)" if min(columns[1]) < 30 else ""
            print(f"  y={start}-{end} median x {x}  luma drop {drop}  slabs {radius}  "
                  f"edge MAE {offsets[0]:.2f}/{offsets[1]:.2f} px{weak}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    parser.add_argument("before", type=Path)
    parser.add_argument("current", type=Path)
    args = parser.parse_args()
    try:
        compare(args.photo, args.before, args.current)
    except (OSError, ValueError) as error:
        parser.error(str(error))
