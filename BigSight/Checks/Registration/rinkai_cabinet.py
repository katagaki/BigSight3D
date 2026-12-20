import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

from rinkai_photo import rectify

parser = argparse.ArgumentParser(description="Check the car 9 screen-door cabinet against the track 2 photograph.")
parser.add_argument("photo", type=Path)
parser.add_argument("native", type=Path)
parser.add_argument("web", type=Path)
args = parser.parse_args()


def landmarks(path, size, corners):
    image = Image.open(path).convert("RGB")
    if image.size != size:
        parser.error(f"Expected {size} for {path}.")
    face = rectify(image, corners, 1070, 680)
    red, green, blue = face.split()
    warm = ImageChops.subtract(red, green)
    yellow = ImageChops.subtract(green, blue)
    cool = ImageChops.subtract(blue, red)
    cyan = ImageChops.subtract(green, red)
    for name, channel, region, threshold in [
        ("striped patch", warm, (635, 0, 1040, 49), 65),
        ("yellow panel", yellow, (725, 0, 1000, 47), 62),
        ("blue stripe", cool, (80, 31, 620, 113), 40),
        ("door 2 arc", cyan, (140, 108, 225, 238), 34),
        ("door 3 arc", cyan, (975, 108, 1055, 227), 34),
    ]:
        area = channel.crop(region).filter(ImageFilter.MedianFilter(3))
        box = area.point(lambda v: 255 if v > threshold else 0).getbbox()
        if not box:
            parser.error(f"Missing {name} in {path}.")
        l, t, r, b = box
        if name == "blue stripe":
            yield name, (region[1]+t, region[1]+b), (680,680)
        else:
            yield name, (region[0]+l, region[1]+t, region[0]+r, region[1]+b), (1070,680,1070,680)


photo = {name: box for name, box, _ in landmarks(
    args.photo, (1200,800), [(258,122),(920,144),(888,723),(274,540)]
)}
worst = 0
for label, path, size, corners in [
    ("Native", args.native, (1280,800), [(313,220),(968,216),(912,571),(368,573)]),
    ("Web", args.web, (900,600), [(214,182),(680,180),(639,430),(256,432)]),
]:
    for name, actual, axes in landmarks(path, size, corners):
        expected = photo[name]
        error = max(abs(x-y)/axis for x, y, axis in zip(actual, expected, axes))
        print(f"{label} {name} photo {expected} render {actual} offset {error:.2%}")
        worst = max(worst, error)
if worst > .02:
    parser.error("Landmark displaced by over 2% of the cabinet width or height.")
