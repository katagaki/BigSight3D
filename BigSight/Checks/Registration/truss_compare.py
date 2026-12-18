"""Measure the exposed upper chords of the West long escalator in photo 40.

Always use the calibrated hall-atrium-photo40 pose. Spacing between the two
peaks and their absolute positions are independent diagnostics. Perspective
and lighting affect both. A good fit does not establish a surveyed dimension.
"""
import argparse
from pathlib import Path
from statistics import mean, median

from PIL import Image, ImageDraw, ImageFont

from atrium_edges import SIZE, srgb

STATIONS = [(920,408),(988,464),(1080,539),(1120,572)]


def peaks(pixels,x,base):
    # Median along the observed incline suppresses isolated cross ties and
    # reflections. Use the same centreline and search ranges for all frames.
    def level(y):
        return median(pixels[x+a,y+round(0.82*a)] for a in range(-6,7))
    curve = {y:(level(y-1)+2*level(y)+level(y+1))/4 for y in range(base-9,base+49)}
    hits = [y for y in range(base-6,base+46)
            if curve[y]>=168 and curve[y]>=curve[y-1] and curve[y]>curve[y+1]]
    choices = []
    for a in hits:
        if a>base+12:
            continue
        for b in hits:
            if b-a < 7 or b-a > (x-600)*0.078:
                continue
            valley = min(curve[t] for t in range(a,b+1))
            if min(curve[a],curve[b])-valley >= 8:
                choices.append((curve[a]+curve[b],a,b))
    if not choices:
        raise ValueError(f'Unresolved pair at x={x}. Candidate peaks {hits}')
    _,a,b = max(choices)
    return a,b


def compare(frames,output):
    canvas = Image.new('RGB',(1392,958),'#101822')
    draw = ImageDraw.Draw(canvas)
    def label(x,y,value,pt=16,color='#D9E6F4',bold=False,anchor='lt'):
        try:
            name = 'Arial Bold.ttf' if bold else 'Arial.ttf'
            font = ImageFont.truetype('/System/Library/Fonts/Supplemental/'+name,pt)
        except OSError:
            font = ImageFont.truetype('DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf',pt)
        draw.text((x,y),value,fill=color,font=font,anchor=anchor)


    label(24,21,'West Atrium   /   Escalator frame',30,'white',True)
    label(24,67,'Vertical distance between the two bright upper chords at four fixed columns in the 1200 × 800 view. The lower cap is enlarged below.',18)
    label(24,619,'Lower cap and foot   /   2×',19,'white',True)
    label(24,914,'Each point is a brightness peak after a 13-column median along the incline. Perspective, lighting and camera pose affect the apparent gap.',16)
    colors = ['#F8C865','#84E6FF','#FF9A95','#94EDB3']
    for i,(title,rgb) in enumerate(frames):
        if rgb.size!=SIZE:
            raise ValueError(f'{title} expected {SIZE}, got {rgb.size}')
        pix = rgb.convert('L').load()
        pairs = [peaks(pix,x,y) for x,y in STATIONS]
        gaps = [b-a for a,b in pairs]
        if i==0:
            true_gaps = gaps
            reference_pairs = pairs
        error = mean(abs(a-b) for a,b in zip(gaps,true_gaps))
        print(title,'peak y pairs',pairs,'vertical gaps',gaps,'gap MAE',round(error,2))
        position = mean(abs(y-ref) for pair,target in zip(pairs,reference_pairs)
                        for y,ref in zip(pair,target))
        print(title, 'absolute peak position MAE',round(position,2),'px')
        left = 24+454*i
        label(left,110,title,22,'white',True)
        if i:
            label(left+434,113,f'Gap error {error:.2f} px    Position error {position:.2f} px',15,'#B2C4DD',True,'rt')
        canvas.paste(rgb.crop((760,294,1200,704)),(left,144))
        canvas.paste(rgb.crop((980,568,1200,690)).resize((440,244),Image.Resampling.LANCZOS),(left,654))
        for k,((x,_),(a,b),color) in enumerate(zip(STATIONS,pairs,colors)):
            px = left+x-760
            for y in [a,b]:
                py=144+y-294
                draw.ellipse((px-3,py-3,px+3,py+3),fill=color,outline='#101822')
            center=left+55+k*110
            label(center,565,f'x {x}',14,color,True,'mt')
            label(center,584,f'{b-a} px',17,'white',True,'mt')
    canvas.save(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('photo',type=Path)
    parser.add_argument('before',type=Path)
    parser.add_argument('current',type=Path)
    parser.add_argument('--sheet',type=Path,required=True)
    args = parser.parse_args()
    ref = srgb(args.photo)
    if abs(ref.width/ref.height/1.5-1)>0.01:
        parser.error('Expected the original 3:2 photo 40')
    camera = 'hall-atrium-photo40.png'
    frames = [('Photo 40',ref.resize(SIZE,Image.Resampling.LANCZOS)),
              ('Before',srgb(args.before/camera)),
              ('Current',srgb(args.current/camera))]
    try:
        compare(frames,args.sheet)
    except ValueError as exc:
        parser.error(str(exc))


if __name__ == '__main__':
    main()
