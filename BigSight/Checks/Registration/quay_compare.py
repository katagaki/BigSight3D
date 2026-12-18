"""Measure South quay kick plates in the fixed garage-photo framing.

python3 quay_compare.py photo-south-parking.jpg BEFORE/views CURRENT/views
python3 quay_compare.py photo-south-parking.jpg CURRENT/views --quay-eye CURRENT/views

Requires Pillow. Input is a 1280x960 photo and 1280x800 render(s), or
directories containing garage-photo.png. No scaling or camera adjustments.
Optional --quay-eye accepts garage-quay-eye.png or its directory. This
lower viewpoint is reported separately, with the same photo reference.
"""
import argparse
import io
from pathlib import Path
from math import atan, degrees, sqrt
from statistics import median
from PIL import Image, ImageCms


def runs(columns):
    # Bridge isolated antialiasing holes, discard tiny colour speckles.
    groups = []
    for x in columns:
        if not groups or x > groups[-1][1] + 1:
            groups.append([x, x+1])
        else:
            groups[-1][1] = x+1
    return [(a,b) for a,b in groups if b-a>=4]


def pitch_ratios(plates):
    """Pitch divided by visible plate width under perspective projection."""
    for (a,b),(c,d) in zip(plates,plates[1:]):
        if not a < b < c < d:
            raise ValueError("Expected distinct, ordered yellow plates")
        # Cross-ratio of collinear edges equals p²/(p²-w²) for
        # consecutive identical yellow panels of width w, pitch p.
        ratio = (c-a)*(d-b)/((c-b)*(d-a))
        yield sqrt(ratio/(ratio-1))


def measure(path, photo, quay_eye=False):
    if path.is_dir():
        path /= 'garage-quay-eye.png' if quay_eye else 'garage-photo.png'
    with Image.open(path) as raw:
        profile = raw.info.get('icc_profile')
        image = raw.convert('RGB')
        if profile:
            image = ImageCms.profileToProfile(image, io.BytesIO(profile), ImageCms.createProfile('sRGB'))
    size = (1280,960 if photo else 800)
    if image.size != size:
        raise ValueError(f'{path} expected {size}, got {image.size}')
    if photo:
        image = image.crop((0,80,1280,880))
    pixels = image.load()
    red_or_yellow, yellow, midline = [], [], {}
    for x in range(image.width):
        # Search along each apparent base line, across the full width.
        # For the lower eye (-138,1.62,450.34) use the projected ends
        # only to locate the band. All slopes come from detected pixels.
        if quay_eye:
            middle = 575+(x-299)*(644-575)/(1209-299)
        else:
            middle = 680+0.067*x if photo else 586+0.60*x
        count = 0
        warm = []
        for y in range(round(middle)-24, min(round(middle)+25,image.height)):
            r,g,b = pixels[x,y]
            if r>110 and .54*r<g<.84*r and g-b>45:
                count += 1
                warm.append(y)
            elif r>65 and r>1.7*g and r>1.6*b:
                warm.append(y)
        if count>=3:
            yellow.append(x)
        if len(warm)>=3:
            red_or_yellow.append(x)
            midline[x] = median(warm)
    plates = runs(yellow)
    curb = runs(red_or_yellow)
    if len(plates)<2:
        raise ValueError(f'{path} insufficient plates to measure spacing')
    centers = [(a+b-1)/2 for a,b in plates]
    pitches = [b-a for a,b in zip(centers,centers[1:])]
    # Measure yellow fraction between neighbouring centres, excluding
    # the incomplete cycles beyond the first and last plate centres.
    fractions = [((b-a)+(d-c))/2/p for ((a,b),(c,d)),p in zip(zip(plates,plates[1:]),pitches)]
    left, right = curb[0][0], curb[-1][1]
    # Robust centreline slope over well-separated column pairs. Use
    # only supported spans to avoid isolated pixels beyond the curb.
    columns = [x for a,b in curb for x in range(a,b,3) if x in midline]
    slope = median((midline[b]-midline[a])/(b-a) for a in columns for b in columns
                   if b-a>(right-left)/3)
    print(path)
    print(f'  red/yellow span x={left}…{right-1}, {right-left}px ({(right-left)/12.8:.1f}% frame)')
    print(f'  curb centreline descends {degrees(atan(slope)):.1f}° to the right')
    print(f'  {len(plates)} yellow runs [x0,x1) {plates}')
    print(f'  pitches (px) {pitches}, median {median(pitches):.1f}')
    print(f'  median yellow fraction per cycle {median(fractions):.1%}')
    # Vegetation obscures two markers beyond x=600 in the reference.
    # In the high camera the fence is clipped by the frame.
    if photo or quay_eye:
        visible = [(a,b) for a,b in plates if not photo or b <= 600]
        ratios = list(pitch_ratios(visible))
        if ratios:
            print(f'  pitch / visible width {median(ratios):.3f} across {len(ratios)} adjacent pairs')
    return right-left, median(fractions)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('photo',type=Path)
    parser.add_argument('renders',nargs='*',type=Path)
    parser.add_argument('--quay-eye',nargs='+',type=Path,default=[],metavar='VIEW',
                        help='additional lower-eye render(s) or views directories')
    args = parser.parse_args()
    if not (args.renders or args.quay_eye):
        parser.error('provide a fixed render or --quay-eye VIEW')
    print('Fixed-frame projections only. Clipping and viewpoint affect count, span and pitch.')
    print('Fractions measure visible colour. Straps, shadows and vegetation may split plates.')
    span, fraction = measure(args.photo,True)
    for quay_eye, paths in [(False,args.renders),(True,args.quay_eye)]:
        if quay_eye and paths:
            print('Lower quay eye at 1.62 m. Same lens and aim, different viewpoint.')
        for path in paths:
            width, yellow = measure(path,False,quay_eye)
            print(f'  vs photo: span {width-span:+}px, yellow fraction {(yellow-fraction)*100:+.1f} pp')
