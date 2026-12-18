#!/usr/bin/env python3
"""Compare East Galleria roof and shop lighting in two sets of saved views.

Requires Pillow. Use the unscaled 632 x 447 venue photograph from
https://www.bigsight.jp/organizer/facilities/img/img-east-05.jpg
and 1280 x 800 render folders, e.g.

python3 galleria_compare.py --photo east.jpg --current new/views --before old/views

The cameras differ. Compare regional tones, not pixel alignment. L > 210
is a proxy for visible skylight slits that also counts lamps and highlights.
The venue wall crop is a reference for recessed areas, not the same store.
"""
import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops

PHOTO = {
    'roof': (202, 2, 421, 94),
    'clerestory': (35, 88, 84, 120),
    'recess': (22, 209, 64, 239),
    'stone': (273, 279, 346, 437),
}
VIEWS = {
    'galleria-roof-covered': {'roof': (250, 8, 1002, 418)},
    'galleria-inlays': {
        'roof': (399, 0, 873, 217),
        'clerestory': (1098, 89, 1238, 224),
        'stone': (520, 520, 768, 766),
        'right return': (941, 380, 1010, 410),
        'left return': (44, 369, 171, 426),
        'right recess': (1028, 376, 1218, 418),
        'right window': (1090, 388, 1260, 414),
    },
    'galleria-shop-arcade': {
        'upper wall': (1060, 380, 1270, 479),
        'lower glass': (951, 512, 1240, 608),
        'opposite': (80, 352, 257, 469),
        'floor': (560, 634, 838, 797),
    },
    'galleria-south-arcade': {
        'side wall': (920, 448, 958, 501),
        'kitchen': (1136, 438, 1210, 481),
        'opposite': (34, 444, 350, 481),
        'roof': (100, 14, 301, 91),
    },
}
INTERIORS = ('gallery-food-0', 'curry-window-aisle', 'harbor-aisle')


def read(path, size=(1280, 800)):
    with Image.open(path) as image:
        if image.size != size:
            raise ValueError(f'{path} has size {image.size}, expected {size}')
        return image.convert('L')


def measure(image, box):
    counts = image.crop(box).histogram()
    total = sum(counts)
    # Upper middle value for an even number of samples.
    rank = total // 2
    for median, count in enumerate(counts):
        rank -= count
        if rank < 0:
            break
    return dict(box=box, median=median,
                mean=sum(i * n for i, n in enumerate(counts)) / total,
                over210_pct=100 * sum(counts[211:]) / total)


def compare(args):
    photo = read(args.photo, (632, 447))
    report = {'photo': {k: measure(photo, b) for k, b in PHOTO.items()},
              'before': {}, 'current': {}, 'interior_delta_gt15_pct': {}}
    for name, boxes in VIEWS.items():
        for key in ('before', 'current'):
            image = read(getattr(args, key) / (name + '.png'))
            report[key][name] = {k: measure(image, b) for k, b in boxes.items()}
    for name in INTERIORS:
        paths = [folder / (name + '.png') for folder in (args.before, args.current)]
        if all(path.is_file() for path in paths):
            a, b = map(read, paths)
            for key, image in [('before', a), ('current', b)]:
                report[key][name] = {'whole': measure(image, (0, 0, *image.size))}
            counts = ImageChops.difference(a, b).histogram()
            report['interior_delta_gt15_pct'][name] = 100 * sum(counts[16:]) / sum(counts)
    return report


def describe(stats):
    return f"{stats['median']:3d}  {stats['mean']:6.2f}  {stats['over210_pct']:6.2f}%"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for key in ('photo', 'current', 'before'):
        parser.add_argument('--' + key, required=True, type=Path)
    parser.add_argument('--json', action='store_true', help='Include crop coordinates and unrounded values')
    args = parser.parse_args()
    try:
        report = compare(args)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    if args.json:
        print(json.dumps(report, indent=2))
        return
    print('Pillow 8-bit L, median / mean / pixels above 210. Roof highlights approximate slit visibility.')
    print('Venue and rendered views have different perspectives.')
    for name, stats in report['photo'].items():
        print(f"Venue {name:16} {describe(stats)}")
    print(f"\n{'View':24} {'Region':15} {'Before':22} Current")
    for name, regions in report['before'].items():
        for label, values in regions.items():
            current = report['current'][name][label]
            print(f'{name:24} {label:15} {describe(values)}   {describe(current)}')
    for name in INTERIORS:
        pct = report['interior_delta_gt15_pct'].get(name)
        print(f'{name:24} ' + ('interior comparison unavailable' if pct is None else f'{pct:.3f}% of pixels changed by more than 15'))


if __name__ == '__main__':
    main()
