"""Compare the nine rear clerestory bays in photo 40 and two render directories.

Use the calibrated hall-atrium-photo40 pose. Bright ridges are a visibility
proxy. Glazing reflections, lamp glare and camera pose affect the fit, which
cannot determine structural dimensions. Requires Pillow.
"""
import argparse
from pathlib import Path
from statistics import mean, median

from PIL import Image, ImageDraw, ImageFont

from atrium_edges import SIZE, srgb

CAMERA = 'hall-atrium-photo40.png'
# Ten lower nodes read from the original 7360 x 4912 photograph after
# resizing to the calibrated view. Each bay has one peak at the midpoint.
LEFT, HALF_BAY = 353.2, 27.26
TOP, BOTTOM = 245.5, 274.5
ROWS = range(250, 271)
MIN_CONTRAST = 15


def centre(index, y):
    fraction = (y - TOP) / (BOTTOM - TOP)
    return LEFT + HALF_BAY * (index + (fraction if index % 2 else 1 - fraction))


def measure(pixels, index):
    """Median along the diagonal suppresses crossing mullions and lamps."""
    def luma(y, dx):
        x = centre(index, y) + dx
        i = int(x)
        return pixels[i, y] + (pixels[i + 1, y] - pixels[i, y]) * (x - i)

    profile = {dx: median(luma(y, dx) for y in ROWS) for dx in range(-10, 11)}
    # Require a brighter centre than BOTH shoulders. Reject single edges
    # and peaks that fall outside the local search rather than snapping
    # a missing member onto the nearest post.
    def contrast(dx):
        ridge = (profile[dx - 1] + 2 * profile[dx] + profile[dx + 1]) / 4
        return ridge - max(median(profile[dx + sign * k] for k in (4, 5, 6))
                           for sign in (-1, 1))

    scores = {dx: contrast(dx) for dx in range(-4, 5)}
    best = max(scores, key=lambda dx: (scores[dx], -abs(dx)))
    offset = best if abs(best) < 4 and scores[best] >= MIN_CONTRAST else None
    return offset, scores[0]


def compare(frames, output):
    sheet = Image.new('RGB', (1584, 844), '#101822')
    draw = ImageDraw.Draw(sheet)

    def label(x, y, text, size=17, color='#D5E3F2', anchor='lt'):
        try:
            font = ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial.ttf', size)
        except OSError:
            try:
                font = ImageFont.truetype('DejaVuSans.ttf', size)
            except OSError:
                font = ImageFont.load_default()
        draw.text((x, y), text, fill=color, font=font, anchor=anchor)

    label(24, 20, 'West Atrium   /   Rear clerestory', 29, 'white')
    label(24, 63, 'Nine bays from left to right in photo 40. Each bay shows the horizontal offset of its two diagonal ridges from the photo in pixels.')
    for i, (name, frame) in enumerate(frames):
        if frame.size != SIZE:
            raise ValueError(f'{name} must be a 1200x800 {CAMERA} render')
        pixels = frame.convert('L').load()
        results = [measure(pixels, j) for j in range(18)]
        if i == 0:
            reference = results
        shifts = [a - b if a is not None and b is not None else None
                  for (a, _), (b, _) in zip(results, reference)]
        errors = [abs(dx) for dx in shifts if dx is not None]
        pairs = sum(None not in shifts[k:k+2] for k in range(0, 18, 2))
        visible = sum(dx is not None for dx, _ in results)
        fixed = mean(score for _, score in results)
        contrast_error = mean(abs(a - b) for (_, a), (_, b) in zip(results, reference))
        alignment = f'{mean(errors):.2f} px' if errors else 'unresolved'
        summary = (f'{visible}/18 bright ridges     {pairs}/9 matched pairs     '
                   f'Offset MAE {alignment} ({len(errors)} matches)     '
                   f'Fixed contrast {fixed:.1f}     Contrast MAE {contrast_error:.1f}')
        print(name, summary)
        top = 101 + 218 * i
        label(24, top, name, 21, 'white')
        label(222, top + 2, summary)
        crop = frame.crop((343, 235, 855, 285))
        sheet.paste(crop.resize((1536, 150), Image.Resampling.LANCZOS), (24, top + 29))
        for bay in range(9):
            j = 2 * bay
            x = 24 + round((LEFT + (j + 1) * HALF_BAY + 0.5 - 343) * 3)
            values = ['--' if v is None else f'{v:+d}' for v in shifts[j:j+2]]
            row = f'{bay+1}     {values[0]} / {values[1]}'
            label(x, top + 186, row, 16, '#FFCF87' if '--' in values else '#99E3CD', 'mt')
            print(f'  bay {row}    fixed contrast {results[j][1]:.1f} / {results[j+1][1]:.1f}')
    label(24, 772, 'Crops at 3x. A dash marks a weak or unmatched ridge. Offset MAE uses only matched ridges and should be read with the match count.')
    label(24, 804, 'Fixed contrast uses all 18 photo traces at rows 250-270, without shifting. A bright ridge must exceed both shoulders by at least 15 luma levels.')
    sheet.save(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('photo', type=Path)
    parser.add_argument('before', type=Path)
    parser.add_argument('current', type=Path)
    parser.add_argument('--sheet', type=Path, required=True)
    args = parser.parse_args()
    try:
        photo = srgb(args.photo)
        if abs(photo.width / photo.height - 1.5) > 0.01:
            raise ValueError('Expected the uncropped 3:2 West Atrium photo 40')
        compare([('Photo 40', photo.resize(SIZE, Image.Resampling.LANCZOS)),
                 ('Before', srgb(args.before / CAMERA)),
                 ('Current', srgb(args.current / CAMERA))], args.sheet)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == '__main__':
    main()
