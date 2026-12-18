#!/usr/bin/env python3
"""East 1 arcade check. Run from the repo root with Pillow installed.

python3 header_compare.py --photo east.jpg --before BEFORE --current CURRENT

The 632 x 447 reference is fixed. Fit one integer shift using East 4 and
East 2 signs in the BEFORE image only. Both renders use this same shift.
No louvre fit or local search is used in MAE, contrast or coverage.
The extension over the lobby glass is scored separately under "extension".
"""
import argparse
import json
import math
from pathlib import Path
from statistics import mean, median

from crossing_compare import load, anchors

# Physical projection of the proposed East 1 span is approximately x479..590.
# Keep away from both ends, signs at 239/351, shop board and handrails.
# Exclude the union of model and photo pier locations, independently of tone.
WINDOWS = [(483,489), (509,522), (546,578)]  # half open
# Beyond the right-hand pier. Exclude the last six columns at the crop edge.
EXTENSION = [(602,626)]
BANDS = {'header': (-13,-7), 'louvre': (-2,3), 'soffit': (9,15)}
XS = [x for a,b in WINDOWS for x in range(a,b)]

def centre(x):
    # Near-black photo trough through (483,192), (545,182), (576,176).
    return round(192.5 - 0.177*(x-483))

def translation(photo, before):
    p,b = anchors(photo),anchors(before)
    step = tuple(round(mean(p[k][i]-b[k][i] for k in p)) for i in range(2))
    if max(map(abs,step)) > 10:
        raise ValueError('Unexpected sign displacement')
    return step

def measure(image, shift, photo, xs=XS):
    dx,dy = shift
    if min(xs)-dx < 0 or max(xs)-dx >= image.width:
        raise ValueError('Sign alignment moves sampling window outside the render')
    def samples(im, x, start, stop, u=0,v=0):
        return [im.getpixel((x-u,centre(x)+t-v)) for t in range(start,stop)]
    results = {}
    levels = {}
    for name,(a,b) in BANDS.items():
        levels[name] = [median(samples(image,x,a,b,dx,dy)) for x in xs]
        values = [v for x in xs for v in samples(image,x,a,b,dx,dy)]
        target = [v for x in xs for v in samples(photo,x,a,b)]
        results[name] = dict(n=len(values), median=median(values),
                             mae=round(mean(abs(i-j) for i,j in zip(values,target)),3))
    contrast = [h-l for h,l in zip(levels['header'],levels['louvre'])]
    # A visible louvre must be both dark and clearly separated from the header.
    seen = [c>=30 and l<=65 for c,l in zip(contrast,levels['louvre'])]
    results['contrast'] = median(contrast)
    results['visible_columns'] = sum(seen)
    results['visible_pct'] = round(100*mean(seen),2)
    # Diagnostic only. An adjacent dark area can also win this search.
    profile = {t:median(samples(image,x,t,t+1,dx,dy)[0] for x in xs) for t in range(-6,9)}
    results['darkest_row_offset_px'] = min(profile,key=lambda t:(profile[t],abs(t)))
    return results

def compare(photo, before, current):
    shift = translation(photo,before)
    current_anchors = anchors(current)
    if any(math.dist(pt, current_anchors[key])>2 for key,pt in anchors(before).items()):
        raise ValueError('Sign anchors moved by more than 2 pixels. Verify same camera.')

    def region(windows):
        xs = [x for a,b in windows for x in range(a,b)]
        result = dict(windows=windows,n_columns=len(xs),
                      photo=measure(photo,(0,0),photo,xs),before=measure(before,shift,photo,xs),
                      current=measure(current,shift,photo,xs))
        result['mae_delta_current_minus_before'] = {
            k:round(result['current'][k]['mae']-result['before'][k]['mae'],3) for k in BANDS}
        return result

    return dict(shift_px=shift,bands=BANDS,**region(WINDOWS),extension=region(EXTENSION))

def main():
    ap = argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    for option in ['photo','before','current']:
        ap.add_argument('--'+option,type=Path,required=True)
    args = ap.parse_args()
    try:
        photo,before,current = load(args.photo,True),load(args.before),load(args.current)
        report = compare(photo,before,current)
        print(json.dumps(report,indent=2))
    except (OSError, ValueError) as e:
        ap.error(str(e))
if __name__=='__main__':
    main()
