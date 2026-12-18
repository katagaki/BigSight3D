"""Entrance truss comparison. Requires Pillow. Output is PNG on stdout.
Example: python3 truss_compare.py Verification --old "$BASELINE" --photo "$TOWER" > comparison.png
Photo 08: https://www.bigsight.jp/organizer/download/img/img-index-08.jpg
Registration from Checks/README.md, Conference Tower Elevation.
"""
import argparse
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

def font(size):
    for name in ("/System/Library/Fonts/Supplemental/Arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()

def crop(path, bounds, size, photo=False):
    with Image.open(path) as source:
        expected = (3888, 2592) if photo else (1280, 800)
        if source.size != expected:
            raise ValueError(f"{path} should be {expected}, got {source.size}")
        if photo:
            def x(v): return 1944 + (v-640)*3.5
            def y(v): return 652 + (v-98)*3.5
            a,b,c,d = bounds
            bounds = x(a),y(b),x(c),y(d)
        return source.convert("RGB").resize(size, Image.Resampling.LANCZOS, box=bounds)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("latest", type=Path, help="Folder with tower-elevation and tower-escalator-span PNGs")
    parser.add_argument("--old", type=Path, required=True)
    parser.add_argument("--photo", type=Path, required=True)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    # Cached previews can contain a fresh elevation and an older side view.
    # Detect unchanged geometry in the two local patches despite sky noise.
    for name,box in (("tower-elevation.png",(223,442,314,461)),
                     ("tower-escalator-span.png",(260,392,430,418))):
        with Image.open(args.old/name) as a, Image.open(args.latest/name) as b:
            delta = ImageChops.difference(a.crop(box).convert("L"),b.crop(box).convert("L"))
            if ImageStat.Stat(delta).mean[0] < 1:
                parser.error(f"{name} truss patch unchanged from baseline. Check the selected preview.")
    canvas = Image.new("RGB",(1296,958),"#131d28")
    pen = ImageDraw.Draw(canvas)
    gold = "#ffc45c"
    def title(x,y,s,color="#f4f7fc",size=18):
        pen.text((x,y),s,fill=color,font=font(size))
    title(20,12,"Entrance Hall truss     /     Station elevation",size=23)
    title(660,12,"Glazed escalator     /     Side view",size=23)
    title(20,48,"Ticks mark the photo chord at y 448 and nodes near x 174, 249 and 324.",gold,16)
    title(660,48,"Check where the inclined glazing hides the horizontal chord.",gold,16)
    for j,(label,path) in enumerate((("Venue photo 08",args.photo),
                ("Previous",args.old/"tower-elevation.png"),("Latest",args.latest/"tower-elevation.png"))):
        t = 97 + 282*j
        title(20,t-26,label)
        canvas.paste(crop(path,(86,392,394,514),(616,244),j==0),(20,t))
        for node in (174,249,324):
            x = 20+2*(node-86)
            pen.line((x,t-4,x,t+7),gold,2)
            pen.line((x,t+237,x,t+248),gold,2)
        for x in (14,627):
            pen.line((x,t+112,x+15,t+112),gold,2)
    for j,(label,folder) in enumerate((("Previous",args.old),("Latest",args.latest))):
        t = 97+423*j
        title(660,t-26,label)
        canvas.paste(crop(folder/"tower-escalator-span.png",(236,192,1006,672),(616,384)),(660,t))
    title(20,919,"World camera unchanged. Photo alignment uses the tower roof lip and span. Perspective differs between the photo and model.","#a8bed5",16)
    canvas.save(args.out or sys.stdout.buffer,format="PNG")
if __name__ == "__main__":
    main()
