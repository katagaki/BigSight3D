"""Report cold vs initial pixel differences in South benchmark directories.

Pass one or more directories containing cold/ and initial/ preview images.
Requires Pillow. The fixed poses are from Checks/main.swift. Recheck them
after camera changes. The masks include one pixel of antialiasing tolerance
and describe projected regions, not visibility or exact material IDs.
"""
import argparse
from math import cos, sin, tan, radians
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

SIZE = (1280, 800)
FOCAL = SIZE[1]/2 / tan(radians(30))
SHADES = 'hall-park-shades'
TRIM = 'south-solar-edge'
POSES = {
    SHADES: (-121, 12, 241, -2.04, .19),
    TRIM: (-103, 41, 391, -.49, -.34),
}


def project(view, x, y, z):
    cx, cy, cz, yaw, pitch = POSES[view]
    x, y, z = x-cx, y-cy, z-cz
    right = x*cos(yaw) - z*sin(yaw)
    forward = -x*sin(yaw) - z*cos(yaw)
    up = y*cos(pitch) - forward*sin(pitch)
    depth = forward*cos(pitch) + y*sin(pitch)
    if depth <= 0:
        raise ValueError('Point behind camera')
    return SIZE[0]/2 + FOCAL*right/depth, SIZE[1]/2 - FOCAL*up/depth


def mask(view):
    # Keep the original overlap planes fixed across geometry revisions.
    region = Image.new('L', SIZE)
    draw = ImageDraw.Draw(region)
    if view == SHADES:
        # SouthParkShade lower steel return. Only the first two spans
        # enter this frame, with a 430 mm expansion joint between them.
        spans = [(229, 252.07), (252.5, 286.57)]
        ends = [(-105.31, 10.16), (-105.31, 10.28)]
    elif view == TRIM:
        # southRoofServices deck between successive equipment rooms.
        # 130 mm of the west cap overlapped the roof skin at eave + 0.18.
        spans = [(250 + 36*i + 3.2, 250 + 36*(i+1) - 3.2) for i in range(4)]
        ends = [(-85.63, 29.98), (-85.50, 29.98)]
    else:
        raise ValueError(f'Unsupported view {view}')
    for a, b in spans:
        corners = [project(view, x, y, z) for z, edge in ((a, ends), (b, ends[::-1]))
                   for x, y in edge]
        draw.polygon(corners, fill=255)
    if not region.getbbox():
        raise ValueError(f'{view} region outside frame')
    return region.filter(ImageFilter.MaxFilter(3))


def measure(a, b, region):
    if any(im.size != SIZE for im in (a, b, region)):
        raise ValueError('Expected 1280x800 images and mask')
    diff = ImageChops.difference(a.convert('RGB'), b.convert('RGB'))
    r, g, blue = diff.split()
    peak = ImageChops.lighter(ImageChops.lighter(r, g), blue)
    hist = peak.histogram(region)
    count = sum(hist)
    if not count:
        raise ValueError('Empty measurement region')
    return (count, count-hist[0], sum(hist[26:]), sum(hist[51:]),
            sum(ImageStat.Stat(diff, region).mean)/3, max(i for i, n in enumerate(hist) if n))


def report(directory, other='cold'):
    for view in POSES:
        with Image.open(directory/other/f'{view}.png') as a, \
             Image.open(directory/'initial'/f'{view}.png') as b:
            pixels, changed, gt25, gt50, mae, peak = measure(a, b, mask(view))
            print(f'{directory} {view:17} {pixels:7} {changed:7} {gt25:6} {gt50:6} {mae:10.6f} {peak:4}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directories', type=Path, nargs='+')
    parser.add_argument('--other', choices=('cold', 'repeat', 'restored'), default='cold')
    args = parser.parse_args()
    print(f'{args.other} vs initial. Thresholds count pixels by maximum absolute RGB channel difference.')
    print('Directory View               Pixels Changed    >25    >50    RGB MAE Peak')
    for directory in args.directories:
        report(directory, args.other)


if __name__ == '__main__':
    main()
