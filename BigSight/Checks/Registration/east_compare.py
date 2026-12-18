"""Read-only East 1 loading-wall comparison. Run from the workspace root with Pillow.
Photo is the lower frame of official-east-photos.png, venue img-index-20.jpg.
Use a camera-specific crop for each view. No perspective or exposure normalization.
"""
from pathlib import Path
import argparse
from PIL import Image, ImageStat

# Boxes are half-open. Compare matching architectural surfaces instead of
# subtracting pixels taken from two different eye positions. Left/right patches
# omit the signs, doors and corner walls. Resampling softens the render to the
# pixel scale of the photographed register bank before measuring contrast.
PHOTO = {
    "roof": [(135,10,968,227),(298,227,784,308)],
    "upper liner": [(300,329,513,348),(574,329,773,348)],
    "cap": [(300,349,513,353),(574,349,773,353)],
    "registers": [(300,354,513,377),(574,354,773,377)],
    "toe": [(300,377,513,381),(574,377,773,381)],
    "service bays": [(309,400,445,423),(632,400,763,423)],
    "slab": [(310,553,454,624),(643,553,787,624)],
}
REGISTERS = {
    "roof": [(22,6,1258,252)],
    "upper liner": [(20,267,615,313),(786,267,1260,313)],
    "cap": [(20,317,615,328),(786,317,1260,328)],
    "registers": [(20,333,615,413),(786,333,1260,413)],
    "toe": [(20,414,615,418),(786,414,1260,418)],
    "service bays": [(155,485,445,552),(952,485,1207,552)],
    "slab": [(339,619,548,704),(853,619,1062,704)],
}
FREIGHT = {
    "roof": [(20,4,1260,60)],
    "upper liner": [(30,79,488,118),(792,79,1250,118)],
    "cap": [(30,123,488,141),(792,123,1250,141)],
    "registers": [(30,158,488,326),(792,158,1250,326)],
    "toe": [(30,327,488,337),(792,327,1250,337)],
    "service bays": [(10,475,162,584),(1120,475,1275,584)],
    "slab": [(480,652,786,723)],
}

def quantile(hist, fraction):
    limit = sum(hist)*fraction
    total = 0
    for index,count in enumerate(hist):
        total += count
        if total >= limit:
            return index

def measure(image, boxes, scale):
    hist = [0]*256
    red,blue,count = 0,0,0
    for box in boxes:
        patch = image.crop(box)
        if scale > 1:
            patch = patch.resize(tuple(max(1, round(n/scale)) for n in patch.size), Image.Resampling.BOX)
        rgb = ImageStat.Stat(patch)
        red += rgb.sum[0]
        blue += rgb.sum[2]
        count += rgb.count[0]
        hist = [a+b for a,b in zip(hist,patch.convert("L").histogram())]
    return tuple(quantile(hist,q) for q in (.1,.5,.9)) + ((red-blue)/count,)

def compare(ref, path, regions, scale):
    image = Image.open(path).convert("RGB")
    if image.size != (1280,800):
        raise ValueError(f"{path} needs 1280x800 camera framing")
    print(f"\n{path}\narea           photo P10/50/90    render P10/50/90   delta50   mean R-B photo/render")
    results = {}
    for name,boxes in regions.items():
        a = ref[name]
        b = results[name] = measure(image,boxes,scale)
        print(f"{name:14} {a[0]:3}/{a[1]:3}/{a[2]:3}        {b[0]:3}/{b[1]:3}/{b[2]:3}         {b[1]-a[1]:+4}      {a[3]:+5.1f}/{b[3]:+5.1f}")
    for label,names in [("wall",["upper liner","cap","registers","toe","service bays"]),("all",regions)]:
        err = sum(abs(results[k][1]-ref[k][1]) for k in names)/len(names)
        print(f"{label} unweighted mean absolute median error {err:.1f}/255")
    for label,stats in [("photo",ref),("render",results)]:
        print(f"{label} roof/slab median {stats['roof'][1]/max(1,stats['slab'][1]):.3f}, register-to-cap difference {stats['registers'][1]-stats['cap'][1]:+d}")

if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--photo",type=Path,default=Path("official-east-photos.png"))
    ap.add_argument("--registers",type=Path,default=Path("Verification/east-registers.png"))
    ap.add_argument("--freight",type=Path,default=Path("Verification/east-freight.png"))
    args = ap.parse_args()
    sheet = Image.open(args.photo).convert("RGB")
    if sheet.size != (1100,1376):
        raise ValueError("Expected the two-frame official East photo sheet")
    photo = sheet.crop((0,692,1100,1376))
    reference = {k:measure(photo,v,1) for k,v in PHOTO.items()}
    print("8-bit sRGB luma (Pillow L), positive delta = render brighter; R-B positive = warmer.")
    print("Different camera distances, lighting and sign designs. Tone comparison only.")
    compare(reference,args.registers,REGISTERS,2.9)
    if args.freight.exists():
        print("Earlier closer camera, roof limited to the perimeter strip.")
        compare(reference,args.freight,FREIGHT,5.6)
