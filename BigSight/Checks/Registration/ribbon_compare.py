"""Compare South Gallery glass in photo-south-parking.jpg and garage-photo renders.

Supply two views directories or two render files. Requires Pillow. The fixed
centre lines follow the blue portions of each ribbon in the photo and the
320 camera separately. They include mullions, excluding the recessed heads
and sill. Recheck the lines if the camera or blade geometry changes.
"""
import argparse
from pathlib import Path
from statistics import mean, median
from typing import NamedTuple

from garage_tones import load


CAMERA = 'garage-photo.png'
SIZE = (1280, 800)
# The setback at z=391 projects to x=393. Skip the transition columns.
SPANS = ((170, 255), (255, 325), (325, 390), (395, 485))


class Sample(NamedTuple):
    rgb: tuple
    change: float
    dark: float


def centre(x, band, photo):
    """Row in the centre 800 rows of the photograph or in the render."""
    if band == '2F':
        return round(520 + .178*(455-x) if photo else 511 + .068*(455-x))
    if band == '4F':
        return round(383 + .335*(450-x) if photo else 350 + .389*(450-x))
    raise ValueError(f'Unknown ribbon {band}')


def measure(image, band, left, right, photo=False):
    if image.size != SIZE:
        raise ValueError(f'Expected a 1280x800 crop, got {image.size}')
    if not 0 <= left < right - 1 < SIZE[0]:
        raise ValueError('Expected at least two adjacent columns inside the frame')
    pixels = image.load()
    # The upper ribbon narrows to about 6 pixels at the far end.
    radius = 3 if band == '2F' else 1
    columns = []
    for x in range(left, right):
        y = centre(x, band, photo)
        rows = [pixels[x, j] for j in range(y-radius, y+radius+1)]
        columns.append(tuple(map(median, zip(*rows))))
    luma = [(299*r + 587*g + 114*b)/1000 for r, g, b in columns]
    return Sample(tuple(map(mean, zip(*columns))),
                  mean(abs(a-b) for a, b in zip(luma, luma[1:])),
                  100*mean(v < 80 for v in luma))


def compare(photo, before, current):
    def render(path):
        return load(path / CAMERA if path.is_dir() else path, 'Render', SIZE)

    frames = [load(photo, 'Photo', (1280, 960)).crop((0, 80, 1280, 880)),
              render(before), render(current)]
    print('South Gallery ribbons    Photo / Before / Current    sRGB 0-255')
    print('Change is mean absolute luma difference between adjacent columns. Dark is percent below 80.')
    print('Band   Columns     Mean RGB                                         Change               Dark %')
    for band in ('2F', '4F'):
        samples = []
        for left, right in SPANS:
            row = [measure(frame, band, left, right, photo=i == 0)
                   for i, frame in enumerate(frames)]
            samples.append(row)
            colors = ' / '.join(' '.join(f'{channel:3.0f}' for channel in s.rgb) for s in row)
            change = '/'.join(f'{s.change:5.2f}' for s in row) if band == '2F' else ''
            dark = '/'.join(f'{s.dark:5.1f}' for s in row) if band == '2F' else ''
            print(f'{band}     {left}-{right-1}     {colors}      {change}    {dark}'.rstrip())
        for i, name in ((1, 'Before'), (2, 'Current')):
            error = mean(abs(a-b) for row in samples for a, b in zip(row[0].rgb, row[i].rgb))
            message = f'{band} {name} mean absolute error across spans    RGB {error:.2f}'
            if band == '2F':
                error = mean(abs(row[0].change - row[i].change) for row in samples)
                message += f'    Adjacent luma change {error:.2f}'
            print(message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('photo', 'before', 'current'):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    try:
        compare(args.photo, args.before, args.current)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == '__main__':
    main()
