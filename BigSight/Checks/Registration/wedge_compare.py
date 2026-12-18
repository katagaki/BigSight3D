"""Compare the glass immediately behind the South shade end caps.

python3 wedge_compare.py photo-south-parking.jpg BEFORE_VIEWS AFTER_VIEWS [--retrace-after]

Requires Pillow. Each views directory must contain the fixed garage-photo
camera. Fit each cap once in the photo and once in the before render. Use
exactly the same pixels in both renders so a new reflection cannot move
the comparison. For a change in rake, --retrace-after also measures the
same offsets from the newly fitted after edge. Mean luma and contrast do
not measure geometric accuracy.
"""
import argparse
from math import radians, tan
from pathlib import Path
from statistics import mean, pstdev

from compare_views import srgb
from shade_compare import PHOTO_ROWS, RENDER_ROWS, fit


# Stay below the narrow tips and above the horizontal rails. The first
# two pixels at the fitted edge can include the silver bevel. The lower
# wedge extends farther from the curtain wall and has a wider clear area.
# Rows refer to the 1280 x 800 centre crop and exclude the final bound.
BANDS = {
    'upper': (range(385, 410), range(360, 385), range(2, 7)),
    'lower': (range(448, 469), range(424, 445), range(2, 14)),
}


def mask(image, tier, photo=False):
    rows = (PHOTO_ROWS if photo else RENDER_ROWS)[tier]
    angle, x, inliers, total = fit(image, rows)
    middle = (sum(rows)-1)/2
    slope = tan(radians(angle))
    reference, render, offsets = BANDS[tier]
    samples = []
    for y in reference if photo else render:
        edge = round(x - slope*(y-middle))
        samples.extend((edge+dx, y) for dx in offsets)
    return samples, (inliers, total)


def measure(image, samples):
    values = [image.getpixel(point) for point in samples]
    return mean(values), pstdev(values)


def compare(photo, before, after, *, retrace_after=False):
    reference = srgb(photo).convert('L')
    if reference.size != (1280, 960):
        raise ValueError(f'{photo} must be the original 1280 x 960 parking photo')
    reference = reference.crop((0, 80, 1280, 880))
    images = [reference]
    for folder in (before, after):
        path = folder/'garage-photo.png'
        image = srgb(path).convert('L')
        if image.size != reference.size:
            raise ValueError(f'{path} must be 1280 x 800')
        images.append(image)

    print('South link wedge glazing   sRGB luma 0-255   population SD')
    print('Both renders use the before mask. Signed differences are relative to the photo.')
    if retrace_after:
        print('The retraced row additionally samples the after render along its own edge.')
    for tier in BANDS:
        ref, (rp, np) = mask(reference, tier, photo=True)
        fixed, (rb, nb) = mask(images[1], tier)
        print(f'\n{tier}   {len(ref)} pixels   cap inliers photo {rp}/{np}   before {rb}/{nb}')
        print('Frame       Mean      SD    dMean     dSD')
        target, contrast = measure(reference, ref)
        print(f'photo    {target:7.2f} {contrast:7.2f}')
        frames = [('before', images[1], fixed), ('after', images[2], fixed)]
        if retrace_after:
            traced, (hits, rows) = mask(images[2], tier)
            frames.append(('retraced', images[2], traced))
        for label, image, samples in frames:
            value, spread = measure(image, samples)
            print(f'{label:8} {value:7.2f} {spread:7.2f} {value-target:+8.2f} {spread-contrast:+7.2f}')
        if retrace_after:
            print(f'After cap inliers {hits}/{rows}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('photo', type=Path)
    parser.add_argument('before_views', type=Path)
    parser.add_argument('after_views', type=Path)
    parser.add_argument('--retrace-after', action='store_true',
                        help='Also sample the after render along its own fitted caps')
    args = parser.parse_args()
    compare(args.photo, args.before_views, args.after_views, retrace_after=args.retrace_after)
