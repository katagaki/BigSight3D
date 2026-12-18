"""Compare pre-aligned photo and render pairs at the render aspect ratio.

Requires Pillow. Named regions use pixels at the calibrated render resolution.
The output reports blurred luminance differences, not geometric accuracy scores.
"""
import argparse
import io
from pathlib import Path
from PIL import Image, ImageCms, ImageChops, ImageDraw, ImageFilter, ImageOps, ImageStat

WEST = {
    "roof": (100, 0, 1100, 245),
    "gallery": (370, 270, 830, 325),
    "West 1 HVAC": (30, 432, 160, 532),
    "side wall": (51, 492, 102, 517),
    "entry bay": (170, 457, 235, 483),
    "side upper": (180, 410, 274, 432),
    "rear upper": (383, 413, 512, 431),
    "sign": (578, 270, 622, 325),
    "apron": (1000, 545, 1050, 610),
    "inlay": (220, 530, 940, 790),
}


def srgb(path):
    with Image.open(path) as image:
        profile = image.info.get("icc_profile")
        image = ImageOps.exif_transpose(image).convert("RGB")
        if profile:
            return ImageCms.profileToProfile(image, io.BytesIO(profile), ImageCms.createProfile("sRGB"))
        return image


def compare(photo, renders, output, west):
    images = [srgb(path) for path in [photo, *renders]]
    w, h = images[1].size
    if west and (w, h) != (1200, 800):
        raise ValueError("Use the calibrated 1200 x 800 hall-atrium-photo40 render")
    if any(image.size != (w, h) for image in images[1:]):
        raise ValueError("Render cameras and resolutions must match")
    if abs(images[0].width / images[0].height * h / w - 1) > 0.01:
        raise ValueError("Crop the reference to the registered camera first")
    images[0] = images[0].resize((w, h), Image.Resampling.LANCZOS)
    regions = WEST if west else {"frame": (0, 0, w, h)}
    rows = []
    for name, bounds in regions.items():
        strips = [image.crop(bounds) for image in images]
        blurred = [im.convert("L").filter(ImageFilter.GaussianBlur(2)) for im in strips]
        for path, sample in zip(renders, blurred[1:]):
            diff = ImageChops.difference(sample, blurred[0])
            print(f"{name:10} {path}  luma {ImageStat.Stat(sample).mean[0]:.1f}  "
                  f"reference {ImageStat.Stat(blurred[0]).mean[0]:.1f}  "
                  f"mean absolute error {ImageStat.Stat(diff).mean[0]:.1f}")
        if west and name not in ("gallery", "roof", "West 1 HVAC"):
            continue
        width = min(720, w)
        rows.append([im.resize((width, round(im.height*width/im.width)), Image.Resampling.LANCZOS)
                     for im in strips])
    canvas = Image.new("RGB", (width*len(images), 32+sum(row[0].height+5 for row in rows)), "#14171b")
    draw = ImageDraw.Draw(canvas)
    labels = ["Reference"] + (["Before", "After"] if len(renders)==2 else ["Render"])
    for col, label in enumerate(labels):
        draw.text((width*col+8, 8), label)
    y = 32
    for row in rows:
        for col, image in enumerate(row):
            canvas.paste(image, (col*width, y))
        y += row[0].height+5
    canvas.save(output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    parser.add_argument("render", type=Path)
    parser.add_argument("--before", type=Path)
    parser.add_argument("--west", action="store_true")
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    compare(args.photo, ([args.before] if args.before else [])+[args.render], args.out, args.west)
