"""Compare the two South shade end caps in the fixed garage-photo camera.

python3 shade_compare.py photo-south-parking.jpg BEFORE/views CURRENT/views
Requires Pillow. Pass a views folder or garage-photo.png for each render.
The photo and render have different manually selected vertical search bands.
The measured angle is relative to screen vertical, positive rising right.
The additional South link diagnostic uses a single vertical shift derived
from the first render. No rescaling is performed. Absolute offsets include
perspective differences and do not determine a world-space displacement.
"""
import argparse
from itertools import combinations
from math import atan, degrees
from pathlib import Path
from statistics import mean, median

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageStat

from compare_views import srgb


# Approximate head and foot traced on the centre 1280 x 800 photo crop.
# Use the coordinates for reporting only, never to select an edge in x.
TRACED = {"upper": ((526, 365), (510, 417)), "lower": ((510, 420), (496, 472))}
# Stay clear of the blade junction and the trim below it. Same x search
# for all images, with no assumption about the sign of the rake.
PHOTO_ROWS = {"upper": (374, 415), "lower": (435, 472)}
RENDER_ROWS = {"upper": (349, 392), "lower": (408, 453)}


def fit(image, rows):
    pixels = image.load()
    points = []
    for y in range(*rows):
        # Maximum three-pixel luminance drop from pale cap to dark glass.
        def drop(x):
            return sum(pixels[x-1-i, y] - pixels[x+i, y] for i in range(3)) / 3

        strength, x = max((drop(x), x) for x in range(460, 545))
        if strength >= 45:
            points.append((y, x))
    # Reject isolated glazing bars and specular highlights. Require a
    # majority of all search rows, not just those passing the threshold.
    def slopes(samples):
        for (a, x), (b, z) in combinations(samples, 2):
            if b-a >= 10:
                yield (x-z)/(b-a)

    def support(slope):
        center = median(x+slope*y for y, x in points)
        return [(y, x) for y, x in points if abs(x+slope*y-center) <= 2]

    candidates = sorted(set(slopes(points)))
    inliers = max((support(s) for s in candidates), key=len, default=[])
    count = rows[1]-rows[0]
    if len(inliers) <= count/2:
        raise ValueError(f"No reliable shade edge across rows {rows}")
    slope = median(slopes(inliers))
    intercept = median(x+slope*y for y, x in inliers)
    center_y = (sum(rows)-1)/2
    return degrees(atan(slope)), intercept-slope*center_y, len(inliers), count


BANDS = [("Upper sun",-15,-5), ("Contact",2,6), ("Near",6,11),
         ("Mid",11,17), ("Far",17,21), ("Lower sun",30,39)]
SPANS = ((261,342),(410,485))


def seam_profile(image, photo, trace=None):
    """Find the upper blade foot independently of its brightness."""
    pixels = image.filter(ImageFilter.GaussianBlur(1)).load()
    # Search around the traced diagonal, avoiding the central support.
    samples = []
    if trace is None:
        trace = {}
    for x in range(255,491):
        center = round((416 if photo else 392) + (510-x)*0.28)
        strength, y = max((pixels[x,j-2]-pixels[x,j+2],j)
                          for j in range(center-12,center+13))
        trace[x] = y
        if strength >= 35 and abs(y-center)<12 and any(a<=x<b for a,b in SPANS):
            samples.append((x,y,[mean(pixels[x,y+k] for k in range(a,b))
                                 for _,a,b in BANDS]))
    if len(samples)<100:
        raise ValueError("Insufficient contrast along the South shade seam")
    return {x:y for x,y,_ in samples}, [mean(values) for values in zip(*(s[2] for s in samples))]


def link_errors(reference, candidate, shift):
    """Compare exactly the same photo pixels before and after registration."""
    def patch(image, dy):
        return image.crop((250,298-dy,538,536-dy)).filter(ImageFilter.GaussianBlur(2))
    target = patch(reference,0)
    return tuple(ImageStat.Stat(ImageChops.difference(target,patch(candidate,dy))).mean[0]
                 for dy in (0,shift))


def measure(path, photo=False, profiles=None):
    if path.is_dir() and not photo:
        path = path / "garage-photo.png"
    rgb = srgb(path)
    image = rgb.convert("L")
    size = (1280, 960) if photo else (1280, 800)
    if image.size != size:
        raise ValueError(f"{path} expected {size}, got {image.size}")
    if photo:
        image = image.crop((0, 80, 1280, 880))
    if profiles is not None:
        trace = {}
        edges, levels = seam_profile(image,photo,trace)
        profiles.append((edges,levels,image,trace,rgb.crop((0,80,1280,880)) if photo else rgb))
    rows = PHOTO_ROWS if photo else RENDER_ROWS
    return {name: fit(image, band) for name, band in rows.items()}


COLORS = ("#fcbe62", "#90a5bd", "#65e1c6")
LABELS = ("Venue photo", "Before", "Current")


def display_sample(profile):
    edges, levels, image, trace, rgb = profile
    pixels = image.filter(ImageFilter.GaussianBlur(1)).load()
    curve = {k:mean(pixels[x,y+k] for x,y in edges.items()) for k in range(-20,43)}
    strip = Image.new('RGB',(236,84))
    for x,y in trace.items():
        strip.paste(rgb.crop((x,y-35,x+1,y+49)),(x-255,0))
    return dict(strip=strip,profile=curve,bands=levels)


def font(size):
    for name in ("/System/Library/Fonts/Supplemental/Arial.ttf","DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name,size)
        except OSError:
            pass
    return ImageFont.load_default()


def sheet(data, output):
    image = Image.new("RGB",(1496,716),"#121a26")
    draw = ImageDraw.Draw(image)
    def text(x,y,s,color="#eef4ff",size=18,anchor="lt"):
        draw.text((x,y),s,fill=color,font=font(size),anchor=anchor)
    text(24,18,"South link   /   Shadow below the upper shade",size=28)
    text(24,58,"Aligned by the sharp drop at the foot of each blade. Colored bars mark the two measured spans. The central joint is excluded.",size=18)
    for i,row in enumerate(data):
        x = 24+488*i
        text(x,101,LABELS[i],COLORS[i],22)
        image.paste(row["strip"].resize((472,168),Image.Resampling.NEAREST),(x,138))
        for l,r in SPANS:
            draw.rectangle((x+2*(l-255),131,x+2*(r-255)-1,134),fill=COLORS[i])
        for u in (x-7,x+472):
            draw.rectangle((u,207,u+6,209),fill="#ffffff")
    text(24,330,"Mean luma by distance from the edge",size=21)
    def point(k,v):
        return (72+(k+20)*10,598-v*0.85)
    for val in (0,50,100,150,200,250):
        draw.line((point(-20,val),point(42,val)),fill="#394452")
        text(60,point(0,val)[1],str(val),"#adbed1",16,"rm")
    for k in range(-20,41,10):
        draw.line((point(k,250),point(k,0)),fill="#8599ac" if k==0 else "#273443")
        text(point(k,0)[0],614,str(k),"#adbed1",16,"mt")
    for row,color in zip(data,COLORS):
        draw.line([point(k,y) for k,y in row["profile"].items()],fill=color,width=3)
    text(76,642,"Vertical pixels from upper shade foot    /    positive downward",size=17)
    text(754,330,"Luma by band",size=21)
    for j,label in enumerate(LABELS):
        text(1148+150*j,374,label,COLORS[j],18,"rt")
    for i,(name,l,r) in enumerate(BANDS):
        y=411+i*37
        text(754,y,name)
        text(891,y,f"{l:+} to {r-1:+} px","#b6c7db",17)
        for j,row in enumerate(data):
            text(1148+150*j,y,f"{row['bands'][i]:.1f}",COLORS[j],19,"rt")
    text(24,681,"sRGB luma, 0–255   /   Gaussian blur radius 1 px for measurement only   /   156 columns sampled where edges are clear   /   Crops shown at 2×","#a9bdd1",17)
    image.save(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("photo", type=Path)
    parser.add_argument("renders", type=Path, nargs="+")
    parser.add_argument("--sheet",type=Path,help="Plot the reference, first render and final render")
    args = parser.parse_args()
    if args.sheet and len(args.renders)<2:
        parser.error("--sheet needs before and current renders")
    print("Manual photo traces, head to foot (px). No model projections used.")
    for name, (head, foot) in TRACED.items():
        print(f"{name:5} {head} -> {foot}")
    print("Detected edges. Angles in degrees, rising right positive.")
    print("x is fitted at each search band's midpoint, not a matched landmark.")
    print("blade    angle   x (px)   inliers   absolute angle error vs detected photo")
    try:
        profiles = []
        reference = measure(args.photo, photo=True, profiles=profiles)
        for path in [args.photo, *args.renders]:
            values = reference if path == args.photo else measure(path, profiles=profiles)
            print(path)
            for name, (angle, x, votes, total) in values.items():
                error = abs(angle-reference[name][0])
                print(f"{name:5} {angle:8.2f} {x:8.1f}    {votes:2}/{total:2}    {error:6.2f}")
        print("Shade seam. Median photo minus image y, then mean luma relative to each detected edge.")
        print("offset    -15…-6     +2…5    +6…10   +11…16   +17…20   +30…38 px")
        ref = profiles[0][0]
        for path,(edges,levels,*_) in zip([args.photo,*args.renders],profiles):
            shift = median(ref[x]-edges[x] for x in ref.keys() & edges.keys())
            print(f"{shift:6.1f}  "+''.join(f"{v:9.1f}" for v in levels)+f"  {path}")
        base = profiles[1][0]
        dy = round(median(ref[x]-base[x] for x in ref.keys() & base.keys()))
        print(f"South link mean absolute luma error, raw and with first render shift {dy:+} px")
        for path,(_,_,image,*_) in zip(args.renders,profiles[1:]):
            raw,aligned = link_errors(profiles[0][2],image,dy)
            print(f"{raw:6.2f} {aligned:6.2f}  {path}")
        if args.sheet:
            sheet([display_sample(profiles[i]) for i in (0,1,-1)],args.sheet)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
