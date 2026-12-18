"""East 1 grille sill in the fixed East 05 crossing view. Requires Pillow.

python3 east_sill.py east.jpg BEFORE_VIEWS AFTER_VIEWS [--sheet OUT.png] [--json]

Sample the same photo-traced line in both renders. Derive only the global
translation from the baseline signs. The near pier interrupts the middle of
the render, so keep the two flanking spans separate. Luma in 8-bit Pillow L.
"""
import argparse
import json
from pathlib import Path
from statistics import mean, median

from PIL import Image, ImageDraw

from crossing_compare import SIZE, anchors, load, measure

SPANS = ((555,574), (602,625))  # End exclusive
OFFSETS = range(-13,7)


def sill_y(x):
    # Photo trace passes through (555,190) and (625,180) to within 1 px.
    return round(228.1-0.155*(x-312))


def sample(image, span, shift=(0,0)):
    if image.size != SIZE or image.mode != 'L':
        raise ValueError('Expected a registered 632 x 447 luma image')
    dx,dy = shift
    a,b = span
    if a-dx<0 or b-dx>image.width or sill_y(b-1)-dy+min(OFFSETS)<0 or sill_y(a)-dy+max(OFFSETS)>=image.height:
        raise ValueError('Sill sample outside the render')
    return {k:[image.getpixel((x-dx,sill_y(x)-dy+k)) for x in range(a,b)]
            for k in OFFSETS}


def metrics(rows, target):
    # The photo edge is about two pixels thick. Include the dark grille
    # above and soffit below to distinguish a thin highlight from broad fill.
    profile = {k:median(values) for k,values in rows.items()}
    def mae(offsets):
        return round(mean(abs(a-b) for k in offsets for a,b in zip(rows[k],target[k])),2)
    contrast = mean(profile[k] for k in (-1,0))-mean(profile[k] for k in (-3,-2,2,3))
    return dict(sill=profile[0], contrast=round(contrast,2),
                slot=median(profile[k] for k in (-12,-11,-10)),
                sill_mae=mae((-1,0)), strip_mae=mae(OFFSETS),
                median_profile=list(profile.values()))


def compare(photo, before, after):
    reference = anchors(photo)
    fit = measure(photo,reference,before)
    shift = fit['translation']
    if max(fit['residual_px'].values())>5:
        raise ValueError('East signs disagree on the baseline alignment')
    if anchors(after)!=fit['signs']:
        raise ValueError('East signs moved between renders. Check the camera.')
    report = dict(translation=shift, residual_px=fit['residual_px'],
                  offsets=list(OFFSETS), spans=[])
    for span in SPANS:
        ref = sample(photo,span)
        report['spans'].append(dict(x=span, photo=metrics(ref,ref),
                                   before=metrics(sample(before,span,shift),ref),
                                   after=metrics(sample(after,span,shift),ref)))
    return report


def sheet(frames, report, path):
    canvas = Image.new('RGB',(1110,3*245+32),'#121a26')
    draw = ImageDraw.Draw(canvas)
    draw.text((12,8),'East 1    |    Fixed crossing view at 6x    |    Straightened spans at 8x    |    Orange ticks mark the photo sill')
    for j,(label,frame) in enumerate(zip(('Photo','Before','After'),frames)):
        dx,dy = (0,0) if not j else report['translation']
        y = 33+245*j
        draw.text((12,y),label)
        crop = frame.crop((518-dx,159-dy,632-dx,195-dy))
        canvas.paste(crop.resize((684,216),Image.Resampling.NEAREST),(12,y+21))
        for i,span in enumerate(SPANS):
            a,b = span
            u = 711+185*i
            draw.text((u,y),f'x {a} to {b-1}')
            values = sample(frame,span,(dx,dy))
            patch = Image.new('L',(b-a,len(OFFSETS)))
            patch.putdata([v for row in values.values() for v in row])
            width = 8*(b-a)
            canvas.paste(patch.resize((width,8*len(OFFSETS)),Image.Resampling.NEAREST),(u,y+21))
            h = y+21-8*min(OFFSETS)+4
            for x in (u-6,u+width):
                draw.line((x,h,x+5,h),'#ffad46',width=2)
            for x in (a-1,b):
                col = 12+(x-518)*6
                row = y+21+(sill_y(x)-159)*6+3
                draw.line((col,row,col+5,row),'#ffad46',width=2)
            data = report['spans'][i][label.lower()]
            draw.text((u,y+193),f"Sill {data['sill']}   Contrast {data['contrast']:+.1f}")
    canvas.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('photo','before','after'):
        parser.add_argument(name,type=Path)
    parser.add_argument('--sheet',type=Path)
    parser.add_argument('--json',action='store_true')
    args = parser.parse_args()
    try:
        frames = [load(args.photo,photo=True),load(args.before),load(args.after)]
        report = compare(*frames)
        if args.sheet:
            sheet(frames,report,args.sheet)
    except (OSError,ValueError) as exc:
        parser.error(str(exc))
    if args.json:
        print(json.dumps(report,indent=2))
        return
    print('East 1 sill | baseline sign shift',report['translation'],'px | 8-bit luma')
    print('Sill = median at trace. Contrast = two-row sill minus flanks. Slot = grille above.')
    print('Span      Frame       Sill  Contrast    Slot   Sill MAE   Strip MAE')
    for row in report['spans']:
        a,b = row['x']
        for label in ('photo','before','after'):
            data = row[label]
            print(f"{a}-{b-1}   {label:7} {data['sill']:8.1f} {data['contrast']:+9.2f}"
                  f" {data['slot']:7.1f} {data['sill_mae']:10.2f} {data['strip_mae']:11.2f}")


if __name__=='__main__':
    main()
