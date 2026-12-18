"""Build a self-contained four-view slider from the fixed photo comparisons."""
import argparse
import base64
import io
import json
from pathlib import Path

from PIL import Image
from compare_views import srgb
from crossing_compare import CROP, SIZE
from tower_compare import registered


def jpeg(image):
    data = io.BytesIO()
    image.convert("RGB").save(data,"JPEG",quality=94,subsampling=0)
    return "data:image/jpeg;base64,"+base64.b64encode(data.getvalue()).decode("ascii")


def views(args):
    def pair(label, caption, photo, render):
        if photo.size != render.size:
            raise ValueError(f"{label} registration mismatch {photo.size} {render.size}")
        return [label,caption,jpeg(photo),jpeg(render)]

    roi = 90,0,1100,650
    yield pair("Conference Tower","Aligned at the roof lip. Compare the opening above the lettering and the two glass piers.",
               registered(args.tower,True,roi),
               registered(args.views/"tower-elevation.png",False,roi))
    yield pair("East Galleria","Look along the moving walks, then compare the louvres below the ducts. The signs retain a small perspective offset.",
               srgb(args.east),srgb(args.views/"galleria-crossing-trusses.png").crop(CROP).resize(SIZE,Image.Resampling.LANCZOS))
    yield pair("West Atrium","Follow the stone inlay from the foreground to the escalator landing.",
               srgb(args.west).resize((1200,800),Image.Resampling.LANCZOS),srgb(args.views/"hall-atrium-photo40.png"))
    yield pair("South Gallery","The camera is fitted to the building. The foreground fence and landscaping still differ in position and scale.",
               srgb(args.garage).crop((0,80,1280,880)),srgb(args.views/"garage-photo.png"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ["tower","east","west","garage","views","out"]:
        parser.add_argument("--"+name,required=True,type=Path)
    args = parser.parse_args()
    template = Path(__file__).with_name("compare_walkthrough.html").read_text()
    args.out.write_text(template.replace("/*PAIRS*/[]",json.dumps(list(views(args)))))


if __name__ == "__main__":
    main()
