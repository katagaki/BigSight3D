"""Sample the west lights on the two nearest South roof enclosures.

Use the full photo-south-parking.jpg and one or more garage-photo renders
or view directories. Requires Pillow. The sample positions follow individual
panes in each image separately. Check them again if the camera, roof boxes
or foreground parapet change. This measures colour, not alignment.
"""
import argparse
from pathlib import Path
from statistics import median, mean

from garage_tones import load


SIZE = (1280, 800)
# Four upper lights per box in the centre 800 rows of the photograph.
# The render points project the four bay centres in southRoofServices
# onto the 54.726 degree garage-photo camera. The second enclosure uses
# the new west plane at x=-97.06, so requires build 323 or equivalent.
POINTS = {
    'Terminal': (
        ((494, 276), (502, 273), (510, 270), (518, 266)),
        ((471, 257), (478, 254), (484, 250), (491, 247))),
    'Next': (
        ((301, 362), (306, 360), (311, 358), (316, 356)),
        ((334, 304), (337, 302), (341, 300), (345, 298))),
}


def sample(image, points):
    """Median of per-pane 3x3 medians, weighting all four lights equally."""
    if image.size != SIZE:
        raise ValueError('Expected 1280x800 image')
    panes = []
    for x, y in points:
        if not 1 <= x < SIZE[0]-1 or not 1 <= y < SIZE[1]-1:
            raise ValueError('Sample crosses image boundary')
        patch = image.crop((x-1, y-1, x+2, y+2))
        panes.append(tuple(map(median, zip(*patch.getdata()))))
    return tuple(map(median, zip(*panes)))


def compare(photo, render):
    for name, (reference, model) in POINTS.items():
        a = sample(photo, reference)
        b = sample(render, model)
        yield name, a, b, mean(abs(u-v) for u, v in zip(a, b))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--photo', type=Path, required=True)
    parser.add_argument('--views', type=Path, nargs='+', required=True)
    args = parser.parse_args()
    photo = load(args.photo, 'Photo', (1280, 960)).crop((0, 80, 1280, 880))
    for path in args.views:
        image = load(path/'garage-photo.png' if path.is_dir() else path, 'Render', SIZE)
        print(path)
        print('Box          Photo sRGB          Render sRGB        RGB MAE')
        for name, a, b, error in compare(photo, image):
            values = '    '.join(' '.join(f'{v:5.1f}' for v in rgb) for rgb in (a, b))
            print(f'{name:10} {values} {error:7.2f}')


if __name__ == '__main__':
    main()
