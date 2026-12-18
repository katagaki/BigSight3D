"""Compare the West long escalator in photo 40 and two fixed camera renders.

The inclined strips measure the combined appearance of steps, rails, glazing
and reflections. Their bounds are projections of the model, not detected
photo edges. Small differences in camera pose can affect these measurements.
"""
import argparse
from math import cos, radians, sin, tan
from pathlib import Path
from statistics import mean, pstdev

from PIL import Image

from atrium_edges import SIZE, srgb


CAMERA = 'hall-atrium-photo40.png'
SPANS = ((890, 970), (970, 1060), (1060, 1150))
# Checks/main.swift, hall-atrium-photo40. The camera looks toward +Z.
FOCAL = (SIZE[1] / 2) / tan(radians(80.07) / 2)
C, S = cos(0.041715), sin(0.041715)
SLOPE = 15 / 27.5


def projected_row(column, x, height):
    """Intersect a fixed image column with a line parallel to the incline."""
    depth = FOCAL * (8 - x) / (column - SIZE[0] / 2)
    # At z=97.95 the inclined guard is at its foot. Height is measured
    # vertically from the belt grade, as in MeshBuilder.handBelts.
    run = (depth - C * (97.95 - 86.66) - S * (height - 7.268)) / (C + S * SLOPE)
    up = (height + SLOPE * run - 7.268) * C - (97.95 + run - 86.66) * S
    return round(SIZE[1] / 2 - FOCAL * up / depth)


def strip(left, right, near=False):
    for u in range(left, right):
        if near:
            # Below the near handrail, through the glass toward the steps.
            rail = projected_row(u, -9.03, 0.995)
            top, bottom = rail + 3, rail + 18
        else:
            # From the far rubber handrail to the near steel skirt.
            top = projected_row(u, -11.97, 0.995)
            bottom = projected_row(u, -9.03, 0.16)
        if not 0 <= top < bottom <= SIZE[1]:
            raise ValueError(f'Invalid guard projection at column {u}')
        for v in range(top, bottom):
            yield u, v


def measure(image, points):
    pixels = image.load()
    rgb = [pixels[point] for point in points]
    levels = sorted(0.299*r + 0.587*g + 0.114*b for r,g,b in rgb)
    n = len(levels)
    return (mean(levels), pstdev(levels), levels[n//10], levels[9*n//10],
            100 * sum(y < 60 for y in levels) / n,
            100 * sum(y > 190 for y in levels) / n,
            *(mean(channel) for channel in zip(*rgb)))


def compare(frames):
    for name, image in frames:
        if image.size != SIZE:
            raise ValueError(f'{name} expected {SIZE}, got {image.size}')
    print('West long escalator, fixed 1200 × 800 photo 40 projection')
    print('BT.601 luma on encoded sRGB 0–255. SD is population standard deviation.')
    print('Dark and bright shares count Y < 60 and Y > 190 respectively.')
    regions = [(f'Both lanes x {a}–{b-1}', strip(a,b)) for a,b in SPANS]
    regions.append(('Near glass x 990–1109, 3–17 px below rail', strip(990,1110,near=True)))
    for title, coords in regions:
        points = list(coords)
        print(f'\n{title} ({len(points)} px)')
        print('Frame           Y      SD     P10     P90   Dark% Bright%       R       G       B')
        for name, image in frames:
            print(f'{name:9}' + ''.join(f'{v:8.2f}' for v in measure(image,points)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('photo',type=Path)
    parser.add_argument('before_views',type=Path)
    parser.add_argument('after_views',type=Path)
    args = parser.parse_args()
    try:
        photo = srgb(args.photo)
        if abs(photo.width / photo.height / 1.5 - 1) > 0.01:
            parser.error('Expected the original 3:2 photo 40')
        compare([('Photo 40',photo.resize(SIZE,Image.Resampling.LANCZOS)),
                 ('Before',srgb(args.before_views / CAMERA)),
                 ('After',srgb(args.after_views / CAMERA))])
    except (ValueError, OSError) as exc:
        parser.error(str(exc))


if __name__ == '__main__':
    main()
