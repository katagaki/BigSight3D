"""South roof silhouettes in photo-south-parking.jpg and garage-photo renders.

python3 roof_units.py PHOTO BEFORE_VIEWS AFTER_VIEWS [--sheet OUT.png]
Requires Pillow. The two viewpoints differ. Compare visible rises in native
pixels, not absolute positions or surveyed heights. Excludes the lower P3 unit.
"""
import argparse
from math import ceil, radians, tan
from pathlib import Path
from statistics import median

from PIL import Image, ImageDraw

from compare_views import srgb
from garage_compare import project

# Front roof corners traced on the 1280 x 800 centre crop. Clouds behind
# the two far units make the render's blue sky detector unsuitable here.
FRONTS = {250: ((33, 476), (42, 472)), 286: ((92, 448), (105, 443)),
          322: ((173, 411), (192, 403)), 358: ((294, 356), (324, 343))}
POSE = (-129.793, 4.633, 450.340, -0.725724, 0.188222, 400/tan(radians(54.726/2)))


def pixel(x, y, z):
    u, v = project(POSE, (x, y, z))
    return u, v-80


def line(points, x):
    (a,b), (c,d) = points
    return b+(x-a)*(d-b)/(c-a)


LIP = (pixel(-102.92,27.56,229), pixel(-102.92,27.56,391))


def front(z):
    # Include 120 mm coping beyond the 6.4 m enclosure at either end.
    return tuple(pixel(-97.18,35.30,z+d) for d in (-3.32,3.32))


def sky_edge(image, x, lip):
    # Work from clear sky downwards, independently of the expected top.
    # Count pixel centres and allow one row of antialiasing along the lip.
    def sky(y):
        r, _, b = image.getpixel((x,y))
        return b-r > 65
    start = round(lip)-36
    if not all(sky(y) for y in range(start,start+5)):
        return None
    for y in range(start+5, round(lip)+3):
        if not sky(y):
            return lip if abs(lip-y)<=1 else y
    return None


def measure(image, z, photo=False):
    if image.size != (1280,800):
        raise ValueError('Expected centre crop or garage-photo at 1280 x 800')
    endpoints = FRONTS[z] if photo else front(z)
    xs = range(ceil(endpoints[0][0]), int(endpoints[1][0])+1)
    samples = []
    for x in xs:
        if photo:
            # Bright coping ridge, locally refined near its manually traced line.
            mid = round(502-0.425*x)
            lip = max(range(mid-2,mid+3), key=lambda y: sum(image.getpixel((x,y))))
            top = line(endpoints,x)
        else:
            lip = line(LIP,x+0.5)
            top = sky_edge(image,x,lip)
        if top is not None:
            samples.append((x,top,lip))
    if len(samples)*4 < len(xs)*3:
        raise ValueError(f'Insufficient clear sky or roof edge at z={z}')
    if not photo:
        # A thin bright cloud can mimic the coping across many columns.
        # Look for a return to clear sky below the candidate as a group.
        # Individual panes can be blue, but their frames break the band.
        for offset in range(2, 8):
            below = [(x, int(top)+offset) for x,top,lip in samples if top+offset < lip-1]
            if len(below)*2 > len(samples):
                colors = [image.getpixel(pos) for pos in below]
                if sum(b-r > 65 for r,_,b in colors)*5 >= len(colors)*4:
                    raise ValueError(f'Detached sky band at z={z}')
    return dict(interval=(xs.start,xs.stop-1), samples=samples,
                rise=median(max(0,lip-top) for _,top,lip in samples))


def load(path, photo=False):
    if path.is_dir() and not photo:
        path = path/'garage-photo.png'
    image = srgb(path)
    size = (1280,960) if photo else (1280,800)
    if image.size != size:
        raise ValueError(f'{path} expected {size}, got {image.size}')
    return image.crop((0,80,1280,880)) if photo else image


def sheet(frames, output):
    canvas = Image.new('RGB',(1080,232*len(frames)),'#111b24')
    draw = ImageDraw.Draw(canvas)
    for j,(label,image,rows) in enumerate(frames):
        y = j*232
        draw.text((10,y+5),label+'    |    Orange: silhouette    Cyan: lip    |    3x native pixels')
        for i,(z,row) in enumerate(rows.items()):
            x = 270*i+9
            u = round(sum(row['interval'])/2)-42
            v = round(median(lip for _,_,lip in row['samples']))-45
            patch = image.crop((u,v,u+84,v+60)).resize((252,180),Image.Resampling.NEAREST)
            canvas.paste(patch,(x,y+25))
            for index,color in [(2,'#00ddff'),(1,'#ff8800')]:
                points = [(x+3*(sample[0]-u)+1,y+25+round(3*(sample[index]-v)))
                          for sample in row['samples']]
                draw.line(points,color,width=2)
            draw.text((x,y+208),f"z {z} m     rise {row['rise']:.1f} px")
    canvas.save(output)


def compare(photo, before, after, output=None):
    frames = []
    for label,path in [('Photo',photo),('Before',before),('After',after)]:
        image = load(path,label=='Photo')
        frames.append((label,image,{z:measure(image,z,label=='Photo') for z in FRONTS}))
    print('South park upper units | inclusive native x intervals | median visible rise (px)')
    print('z (m)   photo x   render x    photo   before    after   projected')
    for z in FRONTS:
        ref,old,new = [rows[z] for _,_,rows in frames]
        ranges = ['%d-%d'%r['interval'] for r in (ref,new)]
        expected = median(line(LIP,x)-line(front(z),x) for x in range(old['interval'][0],old['interval'][1]+1))
        print(f"{z:4} {ranges[0]:>9} {ranges[1]:>10} {ref['rise']:8.1f} {old['rise']:8.1f} "
              f"{new['rise']:8.1f} {expected:10.1f}")
    if output:
        sheet(frames,output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('photo',type=Path)
    parser.add_argument('before',type=Path)
    parser.add_argument('after',type=Path)
    parser.add_argument('--sheet',type=Path)
    args = parser.parse_args()
    try:
        compare(args.photo,args.before,args.after,args.sheet)
    except (OSError,ValueError) as exc:
        parser.error(str(exc))
