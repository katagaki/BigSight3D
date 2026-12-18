"""Compare a complete render directory with a previous milestone at thumbnail scale."""
from pathlib import Path
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from PIL import Image, ImageChops, ImageStat

def thumb(path):
    with Image.open(path) as image:
        image.thumbnail((160,100))
        return image.convert("RGB")

def compare(pair):
    before, after = pair
    new = thumb(after)
    if new.convert("L").getextrema()[0] == new.convert("L").getextrema()[1]:
        raise ValueError("Uniform image "+str(after))
    if not before.exists():
        return dict(view=after.stem,added=True)
    old = thumb(before)
    if new.size != old.size:
        raise ValueError("Aspect ratio changed for "+str(after))
    delta = ImageChops.difference(old,new)
    return dict(view=after.stem,mean_rgb_change=round(sum(ImageStat.Stat(delta).mean)/3,4))

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("before", type=Path)
    ap.add_argument("after", type=Path)
    ap.add_argument("report", type=Path)
    args = ap.parse_args()
    old = {p.name for p in args.before.glob("*.png")}
    new = {p.name for p in args.after.glob("*.png")}
    if not old or not new:
        ap.error("Both directories must contain renders")
    with ThreadPoolExecutor(max_workers=3) as pool:
        rows = list(pool.map(compare, ((args.before/n,args.after/n) for n in sorted(new))))
    rows.sort(key=lambda r:r.get("mean_rgb_change",256),reverse=True)
    missing = sorted(old-new)
    args.report.write_text(json.dumps(dict(missing=missing,views=rows),indent=2)+"\n")
    print(len(rows),"views,",sum(r.get("mean_rgb_change",0)>0 for r in rows),"changed,",len(new-old),"new")
    for row in rows[:10]:
        print(row)
    if missing:
        raise SystemExit("Missing views "+str(missing))

if __name__ == "__main__":
    main()
