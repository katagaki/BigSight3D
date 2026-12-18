"""Compare decoded RGB pixels at full resolution. Requires Pillow.

python3 preview_parity.py BASELINE CURRENT [tower-elevation garage-photo.png ...]

Without view names, compare every PNG in BASELINE. Extra CURRENT files are
ignored. RGB values are 0–255, with no resizing, ICC conversion or alpha
comparison. A changed pixel counts once if any channel differs. MAE is
weighted by pixel count across views. Print JSON to stdout. Exit 2 for bad
inputs and optionally 1 for differences with --require-identical.
"""
import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops


def measure(before, after):
    with Image.open(before) as a, Image.open(after) as b:
        if a.size != b.size:
            raise ValueError(f"Size mismatch: {before} {a.size}, {after} {b.size}")
        diff = ImageChops.difference(a.convert("RGB"), b.convert("RGB"))
    pixels = diff.width * diff.height
    maxima = [hi for _,hi in diff.getextrema()]
    changed = error = 0
    if any(maxima):
        red, green, blue = diff.split()
        peak = ImageChops.lighter(red, ImageChops.lighter(green, blue))
        changed = pixels - peak.histogram()[0]
        error = sum((i % 256) * count for i, count in enumerate(diff.histogram()))
    return dict(size=list(diff.size), pixels=pixels, max_rgb=maxima,
                changed_pixels=changed, rgb_mae=error/(3*pixels)), error


def compare(baseline, current, views):
    for directory in (baseline, current):
        if not directory.is_dir():
            raise ValueError(f"Expected a directory: {directory}")
    names = {}
    for view in views:
        if not view or Path(view).name != view or view in (".", ".."):
            raise ValueError(f"Expected a view name, got {view!r}")
        names[view if view.lower().endswith(".png") else view+".png"] = None
    if not names:
        names = sorted(p.name for p in baseline.iterdir() if p.is_file() and p.suffix.lower()==".png")
    if not names:
        raise ValueError(f"No baseline PNGs in {baseline}")
    missing = [str(d/name) for name in names for d in (baseline,current) if not (d/name).is_file()]
    if missing:
        raise ValueError("Missing views: " + ", ".join(missing))

    results = {}
    total_error = 0
    for name in names:
        results[name], error = measure(baseline/name, current/name)
        total_error += error
    pixels = sum(row["pixels"] for row in results.values())
    summary = dict(views=len(results), changed_views=sum(bool(row["changed_pixels"]) for row in results.values()),
                   pixels=pixels, changed_pixels=sum(row["changed_pixels"] for row in results.values()),
                   max_rgb=list(map(max, zip(*(row["max_rgb"] for row in results.values())))),
                   rgb_mae=total_error/(3*pixels))
    return dict(baseline=str(baseline), current=str(current), summary=summary, views=results)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("current", type=Path)
    parser.add_argument("views", nargs="*")
    parser.add_argument("--require-identical", action="store_true")
    args = parser.parse_args()
    try:
        report = compare(args.baseline, args.current, args.views)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(report, indent=2))
    return int(args.require_identical and report["summary"]["changed_pixels"] > 0)


if __name__ == "__main__":
    raise SystemExit(main())
