"""Measure West photo 40's floor shadow under the long escalator.

python3 shadow_compare.py PHOTO BEFORE_VIEWS AFTER_VIEWS

Requires Pillow. Both folders must contain the fixed hall-atrium-photo40
camera. Sample the ivory paving between the dark inlay and the truss.
The first descending luma crossing describes the apparent shadow in this
view. It also depends on stone colour, reflections and camera registration.
"""
import argparse
from pathlib import Path
from statistics import mean

from PIL import Image, ImageStat

from compare_views import srgb

FRAME = 'hall-atrium-photo40.png'
SIZE = (1200, 800)
LEVEL = 155
# Row, inclusive search bounds, and fixed sample centres. Use identical
# intervals in the photograph and both renders. Avoid the black inlay to
# the left of the lower strip and the bright steel tube on the right.
STRIPS = (
    (610, 1008, 1068, (1016, 1032, 1048, 1064)),
    (618, 1034, 1080, (1040, 1056, 1072, 1080)),
)


def profile(image, y, left, right):
    """Mean of a 7 by 5 neighbourhood around each integer pixel centre."""
    return {x: ImageStat.Stat(image.crop((x-3, y-2, x+4, y+3))).mean[0]
            for x in range(left, right+1)}


def contour(strip):
    """Linear interpolation between adjacent samples, no extrapolation."""
    for x in range(min(strip), max(strip)):
        a, b = strip[x], strip[x+1]
        if a >= LEVEL > b:
            return x + (a-LEVEL)/(a-b)
    return None


def compare(photo, before, after):
    ref = srgb(photo)
    if abs(ref.width/ref.height/(SIZE[0]/SIZE[1]) - 1) > 0.01:
        raise ValueError('Use the original 3:2 West atrium photo 40')
    images = [ref.resize(SIZE, Image.Resampling.LANCZOS).convert('L')]
    for folder in (before, after):
        image = srgb(folder/FRAME)
        if image.size != SIZE:
            raise ValueError(f'{folder/FRAME} must be 1200 x 800, got {image.size}')
        images.append(image.convert('L'))

    print(f'West 40   {FRAME}   1200 x 800   sRGB luma 0-255   7 x 5 mean')
    print(f'First descending crossing at {LEVEL}, positive dx is right of photo')
    errors = [[], []]
    offsets = [[], []]
    for y, left, right, samples in STRIPS:
        strips = [profile(image, y, left, right) for image in images]
        reference = contour(strips[0])
        print(f'y={y}   search x={left}..{right}   sample x={samples}')
        for i, (label, strip) in enumerate(zip(('photo', 'before', 'after'), strips)):
            x = contour(strip)
            position = 'not crossed' if x is None else f'{x:.2f} px'
            values = ' '.join(f'{strip[k]:6.1f}' for k in samples)
            print(f'  {label:6}  {values}   crossing {position}', end='')
            if i:
                diffs = [abs(strip[k]-strips[0][k]) for k in samples]
                errors[i-1].extend(diffs)
                print(f'   luma MAE {mean(diffs):.2f}', end='')
                if x is not None and reference is not None:
                    offsets[i-1].append(abs(x-reference))
                    print(f'   dx {x-reference:+.2f} px', end='')
            print()
    for label, diffs, shifts in zip(('before', 'after'), errors, offsets):
        dx = f'{mean(shifts):.2f} px' if len(shifts) == len(STRIPS) else 'incomplete'
        print(f'{label:6}   sample luma MAE {mean(diffs):.2f}   contour MAE {dx}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('photo', type=Path)
    parser.add_argument('before_views', type=Path)
    parser.add_argument('after_views', type=Path)
    args = parser.parse_args()
    compare(args.photo, args.before_views, args.after_views)
