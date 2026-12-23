"""Compare the station gallery in venue photos 08 and 10 with matching renders.

Requires Pillow. The camera poses come from one bundle adjustment of both
photographs on the eave corners, pier caps and pointed openings. None of the
gallery features measured here took part in that fit. Offsets are render minus
photo in the 1280 x 800 frame. At the gallery one pixel is about 80 mm.
"""
import argparse
from math import degrees
from pathlib import Path
from statistics import mean
from typing import NamedTuple

from PIL import Image, ImageOps


SIZE = (1280, 800)


class View(NamedTuple):
    roll: float
    deck: tuple    # x0, x1, row at x0, slope of the bright deck edge
    lamps: tuple   # first and last lamp centres
    crop: tuple


VIEWS = {
    '08': View(-0.0080, (590, 690, 365, 0), ((594, 390), (681, 389)), (480, 220, 800, 460)),
    '10': View(-0.0107, (546, 600, 339, -0.165), ((568, 361), (648, 348)), (460, 240, 780, 480)),
}


class Gallery(NamedTuple):
    deck: float
    lamp_x: float
    lamp_y: float
    lamp_luma: float
    soffit_luma: float


def aligned(path, view):
    image = ImageOps.exif_transpose(Image.open(path)).convert('RGB')
    if image.width*2 != image.height*3:
        raise ValueError(f'{path} must be the uncropped 3:2 original')
    height = round(SIZE[0]*image.height/image.width)
    image = image.resize((SIZE[0], height), Image.Resampling.LANCZOS)
    image = image.rotate(-degrees(view.roll), resample=Image.Resampling.BICUBIC)
    top = (height-SIZE[1])//2
    return image.crop((0, top, SIZE[0], top+SIZE[1]))


def measure(image, view):
    if image.size != SIZE:
        raise ValueError('Expected a 1280 x 800 frame')
    pixels = image.convert('L').load()
    x0, x1, base, slope = view.deck

    def edge(shift):
        return mean(pixels[x, round(base+slope*(x-x0))+shift] for x in range(x0, x1))

    rows = range(-9, 10)
    profile = [edge(s) for s in rows]
    best = max(range(len(profile)), key=profile.__getitem__)
    if best in (0, len(profile)-1) or profile[best]-min(profile) < 8:
        raise ValueError('No clear deck edge')

    (ax, ay), (bx, by) = view.lamps
    centres, bright, dark = [], [], []
    for i in range(6):
        cx, cy = ax+(bx-ax)*i/5, ay+(by-ay)*i/5
        window = [(x, y, pixels[x, y]) for x in range(round(cx)-7, round(cx)+8)
                  for y in range(round(cy)-6, round(cy)+7)]
        levels = sorted(v for _, _, v in window)
        floor, peak = levels[len(levels)//5], mean(levels[-8:])
        if peak-floor < 25:
            raise ValueError(f'No distinct lamp {i+1}')
        lit = [(x, y, v-(floor+peak)/2) for x, y, v in window if v > (floor+peak)/2]
        total = sum(v for _, _, v in lit)
        centres.append((sum(x*v for x, _, v in lit)/total, sum(y*v for _, y, v in lit)/total))
        bright.append(peak)
        dark.append(floor)
    return Gallery(rows[best]+base, mean(x for x, _ in centres), mean(y for _, y in centres),
                   mean(bright), mean(dark))


def sheet(photo, renders, view, path):
    x0, y0, x1, y1 = view.crop
    tiles = [photo]+[t for r in renders for t in (r, Image.blend(photo, r, 0.5))]
    out = Image.new('RGB', ((x1-x0)*2*len(tiles), (y1-y0)*2))
    for i, tile in enumerate(tiles):
        out.paste(tile.crop(view.crop).resize(((x1-x0)*2, (y1-y0)*2), Image.Resampling.LANCZOS),
                  ((x1-x0)*2*i, 0))
    out.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--photo08', type=Path, required=True)
    parser.add_argument('--photo10', type=Path, required=True)
    parser.add_argument('--views', type=Path, nargs='+', required=True)
    parser.add_argument('--out', type=Path, help='write photo, render and blend sheets here')
    args = parser.parse_args()
    print('View                 Deck  Lamp x  Lamp y  Lamp luma  Soffit luma')
    for name, source in (('08', args.photo08), ('10', args.photo10)):
        view = VIEWS[name]
        photo = aligned(source, view)
        ref = measure(photo, view)
        print(f'{name} photo      '+''.join(f'{v:9.2f}' for v in ref))
        renders = []
        for folder in args.views:
            render = Image.open(folder/f'tower-photo-{name}.png').convert('RGB')
            renders.append(render)
            try:
                delta = [a-b for a, b in zip(measure(render, view), ref)]
                print(f'{name} difference '+''.join(f'{v:+9.2f}' for v in delta))
            except ValueError as error:
                print(f'{name} {folder}: {error}')
        if args.out:
            args.out.mkdir(parents=True, exist_ok=True)
            sheet(photo, renders, view, args.out/f'tower-photo-{name}.png')


if __name__ == '__main__':
    main()
