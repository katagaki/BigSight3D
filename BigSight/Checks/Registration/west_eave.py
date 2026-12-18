"""Photo 40 right eave. Measure the same six web lines in each 1200x800 view.

The manually traced endpoints come from the photograph. A darker rod over
the bright glass gives positive contrast. Other framing can cross a sample.
This comparison measures local appearance, not member size or position in metres.
"""
import argparse
from math import hypot
from pathlib import Path
from statistics import mean, median

from PIL import Image, ImageDraw
from clerestory_compare import CAMERA, SIZE, srgb

NODES = [(1170,87),(1104,69),(1050,152),(1006,136),(973,202),(940,180),(917,233)]
CROP = (850, 0, 1200, 270)


def profile(image, start, end):
    x,y = start
    dx,dy = end[0]-x,end[1]-y
    length = hypot(dx,dy)
    # Exclude ball joints and sample shoulders normal to the web.
    def luma(t, offset):
        return image.getpixel((round(x+t*dx-offset*dy/length),
                               round(y+t*dy+offset*dx/length)))
    def contrast(t):
        rod = mean(luma(t,s) for s in (-1,0,1))
        sides = mean(luma(t,s) for s in (-7,-6,6,7))
        return sides-rod
    return [contrast(j/40) for j in range(8,33)]


def measure(image):
    if image.size != SIZE:
        raise ValueError('Expected hall-atrium-photo40 at 1200x800')
    grey = image.convert('L')
    return [profile(grey,a,b) for a,b in zip(NODES,NODES[1:])]


def compare(images, output):
    sheet = Image.new('RGB',(1122,350),'#101923')
    draw = ImageDraw.Draw(sheet)
    results = []
    for i,(title,im) in enumerate(images):
        values = measure(im)
        results.append(values)
        left = 18+370*i
        draw.text((left,16),title,fill='white')
        sheet.paste(im.crop(CROP),(left,44))
        for j,(x,y) in enumerate(NODES):
            u = left+x-CROP[0]
            draw.ellipse((u-5,y+39,u+5,y+49), outline='#ffa443')
        print(title, 'median flank minus centre',*[round(median(v),1) for v in values])
    draw.text((18,324),'Orange rings mark the same seven photo joints in every view.',fill='#f4bc78')
    for name,rows in zip(('Before','Current'),results[1:]):
        error = mean(abs(a-b) for ref,row in zip(results[0],rows) for a,b in zip(ref,row))
        print(name,'contrast MAE across six fixed diagonals',round(error,2))
    sheet.save(output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('photo','before','current'):
        parser.add_argument(key,type=Path)
    parser.add_argument('--sheet',type=Path,required=True)
    args = parser.parse_args()
    photo = srgb(args.photo)
    if abs(photo.width/photo.height-1.5)>0.01:
        parser.error('Use the uncropped West Atrium photo 40')
    compare([('Photo 40',photo.resize(SIZE,Image.Resampling.LANCZOS)),
             ('Before',srgb(args.before/CAMERA)),('Current',srgb(args.current/CAMERA))],args.sheet)
