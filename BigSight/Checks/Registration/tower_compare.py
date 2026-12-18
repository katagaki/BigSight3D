"""Fixed-camera comparison of Conference Tower station-side cap, with Pillow.

The matched image is https://www.bigsight.jp/organizer/download/img/img-index-08.jpg.
Use the roof span and roof lip in Checks/README.md, with the local apex centre
at photo x=1935 (9 photo px left of the full-frame centre). Do not optimise
the crop separately per render. Results apply only to this detail and view.
"""
import argparse
import json
from pathlib import Path
from statistics import mean, median
from PIL import Image, ImageDraw, ImageFont

X, Y, W, H = 592, 110, 96, 80


def registered(path, photo=False, rect=(X,Y,W,H)):
    x0,y0,width,height = rect
    with Image.open(path) as image:
        expected = (3888, 2592) if photo else (1280, 800)
        if image.size != expected:
            raise ValueError(f"{path}: expected {expected}, got {image.size}")
        image = image.convert("RGB")
        if photo:
            x = 1935 + (x0-640)*3.5
            y = 652 + (y0-98)*3.5
            return image.resize((width,height), Image.Resampling.BOX, box=(x,y,x+width*3.5,y+height*3.5))
        return image.crop((x0,y0,x0+width,y0+height))


def measure(image):
    pixels = image.convert("L").load()
    def raw(x, y):
        return pixels[x-X, y-Y]
    light = median(raw(x,y) for x in range(620,660) if abs(x-639.5)>10 for y in range(123,131))
    dark = median(raw(x,y) for x in range(636,644) for y in range(145,157))
    if light-dark < 35:
        raise ValueError("No contrast between upper metal and reveal. Check tower-elevation camera.")
    def value(x, y):
        return min(1.0,max(0.0,(raw(x,y)-dark)/(light-dark)))
    def centre(y):
        return mean(value(x,y) for x in (639,640))
    def start(length):
        return next((y for y in range(120,158) if all(centre(y+k)<0.30 for k in range(length))), None)
    # Find the first two adjacent bright pixels beyond either edge. Skip
    # isolated sheet joints. Axis x=640 lies between columns 639 and 640.
    def radius(y, side):
        def sample(r):
            return value(640+r if side>0 else 639-r,y)
        return next((r for r in range(47) if min(sample(r),sample(r+1))>0.5), None)
    edges = [radius(y,s) for y in range(143,178) for s in (-1,1)]
    metrics = dict(first_dark_y=start(1), sustained_dark_y=start(6),
                   insert_brightness=round(mean(centre(y) for y in range(135,138)),3))
    if None in edges or None in metrics.values():
        raise ValueError("Could not find the tower opening. Check camera and image.")
    patch = [value(x,y) for x in range(623,657) for y in range(120,157)]
    return metrics, edges, patch


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--photo", type=Path, required=True)
    p.add_argument("--before", type=Path, default=Path("Verification/tower-elevation.png"))
    p.add_argument("--current", type=Path, required=True)
    p.add_argument("--sheet", type=Path, help="Optional side-by-side PNG")
    args = p.parse_args()
    images = [registered(args.photo,True),registered(args.before),registered(args.current)]
    reference, edges, patch = measure(images[0])
    result = {"photo": reference}
    for label,image in zip(("before","current"),images[1:]):
        m, widths, samples = measure(image)
        for key in ("first_dark_y","sustained_dark_y"):
            m[key+"_error_px"] = m[key]-reference[key]
        m["edge_mae_px"] = round(mean(abs(a-b) for a,b in zip(edges,widths)),3)
        m["cap_normalized_mae"] = round(mean(abs(a-b) for a,b in zip(patch,samples)),4)
        result[label] = m
    print(json.dumps(result, indent=2))
    if args.sheet:
        sheet = Image.new("RGB",(W*15,H*5+74),"#121923")
        draw = ImageDraw.Draw(sheet)
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc",18)
        for i, (label,m) in enumerate(result.items()):
            x = i*W*5
            sheet.paste(images[i].resize((W*5,H*5),Image.Resampling.NEAREST),(x,40))
            draw.text((x+14,10),["Venue photograph","Before","Current"][i],font=font,fill="white")
            text = f"First dark row {m['first_dark_y']}    Continuous shadow {m['sustained_dark_y']}"
            draw.text((x+14,H*5+46),text,font=font,fill="#c9d6e6")
            for y in (reference["first_dark_y"],reference["sustained_dark_y"]):
                row = 40+(y-Y)*5+2
                for a in (x+4,x+W*5-34):
                    draw.line((a,row,a+29,row),fill="#4ef6db",width=2)
        sheet.save(args.sheet,format="PNG")


if __name__ == "__main__":
    main()
