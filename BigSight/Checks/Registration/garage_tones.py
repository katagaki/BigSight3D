"""Compare a 1280x960 South Parking photo with two 1280x800 garage-photo renders.

Use the original garage-photo camera for both renders. The program checks
dimensions but cannot detect changes in camera pose. Requires Pillow.
"""
import argparse
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

from compare_views import srgb


# Coordinates refer to the centre 800 rows of the registered photograph.
# The first four rectangles match rank_views.py.
RECTANGLES = {
    "P3 corner": (710, 175, 1020, 560),
    "P3 return": (945, 377, 1220, 571),
    "P3 glass": (528, 342, 625, 468),
    "South link": (250, 298, 538, 536),
    "P3 west shelves": (707, 288, 878, 535),
    "P3 end shelves": (933, 347, 1065, 533),
    "P3 base": (702, 559, 988, 608),
    "Gallery underside": (504, 569, 635, 608),
    "P3 landings": (662, 295, 684, 530),
    "P3 module gap": (798, 250, 812, 530),
    "P3 upper bays": (822, 228, 870, 252),
    "P3 lower bays": (822, 445, 870, 468),
    "Link void": (516, 565, 622, 602),
    "All": (0, 0, 1280, 800),
}
POLYGONS = {
    "Gallery shades": [(116, 504), (495, 378), (495, 472), (116, 550)],
    "Gallery top glass": [(210, 453), (496, 354), (496, 370), (210, 464)],
    "Gallery low glass": [(178, 565), (489, 503), (489, 524), (178, 579)],
    "Gallery skirt": [(214, 597), (478, 559), (478, 601), (214, 615)],
}
# The rendered glazing is vertically offset from the photographed glazing.
# Sample each at its own location for colour only, keeping pixel errors fixed.
RENDER_GLASS = {
    "Gallery top glass": [(210, 439), (452, 341), (452, 346), (210, 441)],
    "Gallery low glass": [(180, 527), (477, 497), (477, 522), (180, 535)],
}


def load(path, label, size):
    image = srgb(path)
    if image.size != size:
        raise ValueError(f"{label} {path} must be {size[0]}x{size[1]}, "
                         f"got {image.width}x{image.height}")
    return image


def polygon_mask(size, points):
    mask = Image.new("L", size)
    ImageDraw.Draw(mask).polygon(points, fill=255)
    return mask


def metrics(image, mask):
    luma = image.convert("L")
    stats = ImageStat.Stat(luma, mask)
    rgb = ImageStat.Stat(image, mask).mean
    blurred = luma.filter(ImageFilter.GaussianBlur(2))
    detail = ImageStat.Stat(ImageChops.difference(luma, blurred), mask).mean[0]
    return (stats.mean[0], stats.stddev[0], detail, rgb[2] - rgb[0]), blurred


def compare(photo, before, current):
    images = [
        load(photo, "Photo", (1280, 960)).crop((0, 80, 1280, 880)),
        load(before, "Before", (1280, 800)),
        load(current, "Current", (1280, 800)),
    ]
    print("Triples show photo/before/current. MAE compares before/current to the photo.")
    print("Detail is mean absolute luma change after a 2 px Gaussian blur. "
          "MAE uses blurred luma. B-R is blue minus red.")
    print(f"{'Region':19} {'Mean':>19} {'SD':>19} {'Detail':>19} {'B-R':>19} {'MAE':>13}")
    for name, bounds in {**RECTANGLES, **POLYGONS}.items():
        mask = None
        if name in POLYGONS:
            mask = polygon_mask(images[0].size, bounds)
            bounds = mask.getbbox()
            mask = mask.crop(bounds)
        stats, blurred = zip(*(metrics(im.crop(bounds), mask) for im in images))
        errors = [ImageStat.Stat(ImageChops.difference(im, blurred[0]), mask).mean[0]
                  for im in blurred[1:]]
        columns = ["/".join(f"{v:.1f}" for v in values).rjust(19) for values in zip(*stats)]
        print(f"{name:19}", *columns, "/".join(f"{v:.2f}" for v in errors).rjust(13))

    print("Mean RGB on separately traced glass bands, in photo/before/current order")
    for name, model in RENDER_GLASS.items():
        colors = []
        for im, polygon in zip(images, (POLYGONS[name], model, model)):
            rgb = ImageStat.Stat(im, polygon_mask(im.size, polygon)).mean
            colors.append([round(value, 1) for value in rgb])
        print(name, *colors)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    parser.add_argument("before", type=Path)
    parser.add_argument("current", type=Path)
    args = parser.parse_args()
    try:
        compare(args.photo, args.before, args.current)
    except (OSError, ValueError) as error:
        parser.error(str(error))
