"""Check South Gallery shade spacing and contrast with the garage-photo camera.

Requires Pillow. Coordinates are manually traced on photo-south-parking.jpg
after a centre crop and on render 303. Use the same camera and geometry for
material comparisons. Re-trace if the viewpoint or blade positions change.
Local trim offsets include perspective and modelling errors. They do not
uniquely identify a camera error or imply a world-space correction.
"""
import argparse
from pathlib import Path
from statistics import mean, median

from compare_views import srgb


# x, then (upper head, upper lip, lower lip, white trim below ribbon)
# for the photo and the 303 reference render. Stay clear of expansion joints.
SECTIONS = [
    (150, (481, 515, 546, 554), (461, 490, 514, 518)),
    (220, (464, 496, 531, 540), (434, 471, 503, 508)),
    (295, (440, 475, 515, 525), (405, 451, 491, 499)),
    (345, (426, 461, 504, 515), (385, 437, 483, 492)),
    (420, (401, 440, 488, 499), (357, 418, 473, 482)),
    (462, (388, 429, 478, 491), (342, 407, 466, 477)),
]


def load(path, size):
    image = srgb(path)
    if image.size != size:
        raise ValueError(f"{path} must be {size[0]}x{size[1]}, got {image.width}x{image.height}")
    return image.convert("L")


def section(image, x, marks):
    # Median across a 7 px swath suppresses fine ribbing and isolated joints.
    head, upper, lower, trim = marks
    profile = {y: median(image.getpixel((i, y)) for i in range(x-3, x+4))
               for y in range(head, trim+5)}

    def contrast(top, bottom):
        # Sample the shaded head and sunlit foot away from the edges.
        def band(start, end):
            return median(profile[top+i] for i in range(round(start*(bottom-top)),
                                                       round(end*(bottom-top))))
        return band(.69, .86) - band(.23, .37)

    return contrast(head, upper), contrast(upper, lower)


def compare(photo, before, current):
    images = [load(photo, (1280, 960)).crop((0, 80, 1280, 880)),
              load(before, (1280, 800)), load(current, (1280, 800))]
    print("Fixed landmark offsets in px (303 minus photo, negative is higher)")
    print("   x   trim   upper lip   lower lip   upper minus trim   lower minus trim")
    offsets = []
    contrasts = []
    for x, ref, render in SECTIONS:
        _, upper, lower, trim = [b-a for a, b in zip(ref, render)]
        row = (trim, upper, lower, upper-trim, lower-trim)
        offsets.append(row)
        print(f"{x:4d}" + "".join(f"{v:{w}d}" for v, w in zip(row, (7, 12, 12, 19, 19))))
        contrasts.append([section(im, x, ref if i == 0 else render) for i, im in enumerate(images)])
    print("mean" + "".join(f"{mean(v):{w}.1f}" for v, w in zip(zip(*offsets), (7, 12, 12, 19, 19))))
    print("Mean absolute residual after trim alignment (upper, lower) in px",
          *(f"{mean(map(abs, col)):.1f}" for col in list(zip(*offsets))[3:]))
    print("Local contrast (sunlit minus shaded sRGB luma, 0–255 scale)")
    print("Blade    photo   before   current   before MAE   current MAE")
    for index, name in enumerate(("Upper", "Lower")):
        samples = [[pair[index] for pair in row] for row in contrasts]
        cols = list(zip(*samples))
        errors = [mean(abs(v-r) for v, r in zip(col, cols[0])) for col in cols[1:]]
        print(f"{name:6s} {mean(cols[0]):7.1f} {mean(cols[1]):8.1f} {mean(cols[2]):9.1f}"
              f" {errors[0]:12.1f} {errors[1]:13.1f}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ("photo", "before", "current"):
        parser.add_argument(key, type=Path)
    args = parser.parse_args()
    try:
        compare(args.photo, args.before, args.current)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
