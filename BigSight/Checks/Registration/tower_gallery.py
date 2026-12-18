"""Compare the projected station gallery in the venue 08 photo and tower-elevation.

Requires Pillow. Uses tower_compare's fixed roof registration without fitting
the gallery. Windows are local to the existing elevation camera. If changing
that camera or moving features beyond the windows, inspect and recalibrate
the anchors. Row differences combine camera perspective and geometry and
cannot establish a real-world height correction.
"""
import argparse
from pathlib import Path
from statistics import mean
from typing import NamedTuple

from tower_compare import registered


RECT = (585, 190, 110, 94)
# Expected cap, foot and lamp rows and the approximate lamp pitch.
PHOTO = (240, 251, 272, 15)
RENDER = (203, 212, 252, 14)


class Gallery(NamedTuple):
    cap: int
    foot: int
    lamps: float
    gap: float
    luma222: float


def measure(image, anchors):
    x0, y0, w, h = RECT
    if image.size != (w, h):
        raise ValueError('Expected registered gallery crop')
    pixels = image.convert('L').load()
    cap, foot, lamps, pitch = anchors

    def row(y, left=604, right=676):
        return mean(pixels[x-x0, y-y0] for x in range(left, right))

    def peak(expected):
        rows = range(expected-4, expected+5)
        best = max(rows, key=row)
        if best in (rows[0], rows[-1]) or row(best)-max(row(rows[0]), row(rows[-1])) < 8:
            raise ValueError(f'No clear apron edge near y={expected}')
        return best

    def lamp_centre(j):
        # Average each reflector over its own six-column strip. A centre
        # of light avoids choosing one of the two bright rim highlights.
        x = int(640 + (j-2.5)*pitch)
        rows = range(lamps-5, lamps+6)
        profile = [row(y, x-3, x+3) for y in rows]
        floor = max(profile[0], profile[-1])
        if max(profile)-floor < 15:
            raise ValueError(f'No distinct lamp at x={x}')
        weights = [max(0, v-floor) for v in profile]
        return sum(y*v for y, v in zip(rows, weights))/sum(weights)

    top = peak(cap)
    bottom = peak(foot)
    centre = mean(lamp_centre(j) for j in range(6))
    return Gallery(top, bottom, centre, centre-top, row(222))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--photo', type=Path, required=True)
    parser.add_argument('--views', type=Path, nargs='+', required=True)
    args = parser.parse_args()
    ref = measure(registered(args.photo, True, RECT), PHOTO)
    print('Cap and foot peak rows, mean lamp row, lamp minus cap in pixels, mean luma at y=222.')
    print('Positive row offsets point down. Luma uses x=604 through 675 in both images.')
    print('                Cap    Foot   Lamps     Gap Luma222')

    def show(name, values):
        print(f'{name:11}'+''.join(f'{v:8.2f}' for v in values))

    show('Photo', ref)
    for path in args.views:
        render = path/'tower-elevation.png' if path.is_dir() else path
        model = measure(registered(render, False, RECT), RENDER)
        print(render)
        show('Render', model)
        show('Difference', [a-b for a, b in zip(model, ref)])


if __name__ == '__main__':
    main()
