"""Read-only East moving-walk glass comparison. From the repository root run
python3 BigSight/Checks/Registration/lane_compare.py --photo "$PHOTO" "$BEFORE" "$AFTER"
Uses crossing_compare's camera crop and East 4 / East 2 sign registration.
Each sample is a 24 by 10 px swath at photo resolution. The median includes
objects seen through glass and measures composite luma, not transmittance.
"""
import argparse
from pathlib import Path
from statistics import mean
from PIL import ImageChops, ImageStat

from crossing_compare import anchors, load, measure

CENTRES = [(30,283), (90,273), (150,258), (482,257), (545,272), (598,285)]


def sections(im, dx=0, dy=0):
    return [im.crop((x-12-dx,y-5-dy,x+12-dx,y+5-dy)) for x,y in CENTRES]


def levels(parts):
    return [ImageStat.Stat(p).median[0] for p in parts]


def report(photo_path, views):
    photo = load(photo_path, photo=True)
    signs = anchors(photo)
    reference = sections(photo)
    target = levels(reference)
    print("Photo patch medians (left 3, right 3)", target)
    for folder in views:
        image = load(folder)
        result = measure(photo, signs, image)
        shift = result['translation']
        samples = sections(image, *shift)
        values = levels(samples)
        errors = [v-t for v,t in zip(values,target)]
        pixel_mae = mean(ImageStat.Stat(ImageChops.difference(s,t)).mean[0]
                         for s,t in zip(samples,reference))
        print(folder, "shift", shift, "medians", values)
        print(f"  Median bias L {mean(errors[:3]):+.1f} R {mean(errors[3:]):+.1f}  "
              f"MAE of patch medians {mean(map(abs, errors)):.2f}  pixel MAE {pixel_mae:.2f}")
        print("  Stone aisle median (control)", result["regions"]["stone aisle"]["median"])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('views', nargs='+', type=Path)
    parser.add_argument('--photo', type=Path, required=True)
    args = parser.parse_args()
    try:
        report(args.photo, args.views)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
