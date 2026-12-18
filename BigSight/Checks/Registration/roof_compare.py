#!/usr/bin/env python3
"""Run from the repository root. Requires Pillow.

python3 BigSight/Checks/Registration/roof_compare.py Verification --photo east.jpg --before previous --output roof.png

Use crossing_compare's 632 x 447 crop and conventional two-sign registration.
No roof features enter the fit. All metric samples are native aligned pixels.
"""
import argparse
from pathlib import Path
from statistics import median, mean
from crossing_compare import anchors, measure, load, SIZE, CROP
from PIL import Image, ImageDraw, ImageFont

X, Y = 312, 227
RADII = range(120,186)
SLOPES = range(120,64,-1)
BG, FG, DIM, BLUE = '#12212d','#f2f5f7','#b6c5d2','#8adec9'

def read(path, photo, reference):
    shift=measure(photo,reference,load(path))['translation']
    source=path/'galleria-crossing-trusses.png' if path.is_dir() else path
    with Image.open(source) as src:
        frame=src.convert('RGB').crop(CROP).resize(SIZE,Image.Resampling.LANCZOS)
    aligned=Image.new('RGB',SIZE,BG)
    aligned.paste(frame,shift)
    return aligned,shift

def trace(im,sign):
    gray=im.convert('L')
    return {
        slope: [gray.getpixel((X + sign*r, round(Y - slope/100*r))) for r in RADII]
        for slope in SLOPES
    }

def stats(lines,reference):
    def band(a,b):
        values=[v for s in range(a,b+1) for v in lines[s]]
        errors=[abs(v-w) for s in range(a,b+1) for v,w in zip(lines[s],reference[s])]
        return mean(errors), 100*sum(v>=210 for v in values)/len(values)
    gap,bright=band(94,112)
    fascia,_=band(74,92)
    return gap,bright,fascia,median(lines[106])

def font(size,bold=False):
    for name in ['/System/Library/Fonts/Supplemental/Arial'+(' Bold' if bold else '')+'.ttf',
                 'DejaVuSans'+('-Bold' if bold else '')+'.ttf']:
        try: return ImageFont.truetype(name,size)
        except OSError: pass
    return ImageFont.load_default()

def main():
    ap=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('trial',type=Path,help='Trial views folder or crossing PNG')
    ap.add_argument('--photo',type=Path,required=True)
    ap.add_argument('--before',type=Path,required=True)
    ap.add_argument('--output',type=Path,required=True)
    args=ap.parse_args()
    inputs = [args.photo] + [
        path / "galleria-crossing-trusses.png" if path.is_dir() else path
        for path in (args.before, args.trial)
    ]
    if args.output.resolve() in {p.resolve() for p in inputs}:
        ap.error("Output must be distinct from the source images")
    try:
        photo=load(args.photo,True)
        ref=anchors(photo)
        with Image.open(args.photo) as im:
            sources=[(im.convert('RGB'),(0,0)),read(args.before,photo,ref),read(args.trial,photo,ref)]
    except (ValueError,OSError) as e:
        ap.error(str(e))
    sheet=Image.new('RGB',(1536,1348),BG)
    pen=ImageDraw.Draw(sheet)
    def text(x,y,msg,size=17,color=FG,bold=False):
        pen.text((x,y),msg,font=font(size,bold),fill=color)
    text(38,20,'East Galleria    /    Skylight and window head',32,bold=True)
    text(38,68,'Crops follow the hall signs. Below each crop, the same 66 pixels across each ray are straightened into rows. The green marks bound the skylight.',18,DIM)
    labels=['Venue photo','Previous','Current']
    for i,(_,shift) in enumerate(sources):
        x=43+492*i
        text(x,109,labels[i],24,bold=True)
        text(x+255,116,'native photo' if i==0 else f'shift  {shift[0]:+d}, {shift[1]:+d} px',17,DIM)
    for idx,(side,sgn) in enumerate([('NORTH',-1),('SOUTH',1)]):
        top=151+546*idx
        target=trace(sources[0][0],sgn)
        print(side,'      skylight MAE   bright %   fascia MAE   median at 1.06')
        for i,(im,_) in enumerate(sources):
            x=43+492*i
            u=X-252 if sgn<0 else X+102
            crop=im.crop((u,12,u+150,117)).resize((450,315),Image.Resampling.LANCZOS)
            sheet.paste(crop,(x,top))
            label_x=x+360 if sgn<0 else x
            pen.rectangle((label_x,top,label_x+90,top+28),fill=BG)
            text(label_x+8,top+4,side,16,BLUE,True)
            for r in [120,185]:
                for slope in [.94,1.12]:
                    a=x+round(3*(X+sgn*r-u))+1
                    b=top+round(3*(Y-r*slope-12))+1
                    pen.ellipse((a-4,b-4,a+4,b+4),fill=BLUE,outline=BG,width=2)
            lines=trace(im,sgn)
            strip=Image.new('L',(len(RADII),len(SLOPES)))
            strip.putdata([v for s in SLOPES for v in lines[s][::sgn]])
            row=top+329
            sheet.paste(strip.resize((396,112),Image.Resampling.NEAREST),(x,row))
            for s in [112,94,74]:
                y=row+2*(120-s)
                color=BLUE if s!=74 else DIM
                pen.line((x+396,y,x+406,y),fill=color,width=2)
                text(x+412,y-8,f'{s/100:.2f}',15,color)
            gap,bright,fascia,lum=stats(lines,target)
            print(f'{labels[i]:12} {gap:10.2f} {bright:10.2f} {fascia:12.2f} {lum:11.1f}')
            text(x,top+455,f'Skylight MAE   {gap:.1f}      Bright pixels   {bright:.1f}%',19,BLUE,True)
            text(x,top+485,f'Fascia MAE   {fascia:.1f}       Median at 1.06   {lum:g}',18)
    text(43,1247,'Each ray follows y = 227 − slope × |x − 312|, for offsets 120 to 185 px. The four dots show the corners of the measured skylight band.',17,DIM)
    text(43,1278,'Mean absolute error uses 8-bit luminance. Bright pixels reach 210 or higher. Skylight slopes cover 0.94–1.12 and fascia slopes cover 0.74–0.92.',17,DIM)
    text(43,1309,'Source    Tokyo Big Sight, img-east-05.jpg     /     Camera    galleria-crossing-trusses, 54.5°',16,DIM)
    sheet.save(args.output)
    print(args.output)
if __name__=='__main__':
    main()
