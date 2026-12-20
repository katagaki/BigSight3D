import argparse
import math
from pathlib import Path
from statistics import median

from PIL import Image

parser = argparse.ArgumentParser(description="Compare five transverse paving bands on the Rinkai bus walk.")
parser.add_argument("photo", type=Path)
parser.add_argument("native", type=Path)
parser.add_argument("web", type=Path)
parser.add_argument("browser_log", type=Path)
args = parser.parse_args()
source = Image.open(args.photo).convert("RGB")
if source.size != (569,416):
    parser.error("Use the original 569 x 416 image of the bus aisle.")
poses = [line.split()[-3:] for line in args.browser_log.read_text().splitlines()
         if line.startswith("Rotary paving camera ")]
if len(poses) != 1:
    parser.error("Expected a single bus walk camera in the browser log.")
x,y,z = map(float, poses[0])
if abs(x-44) > .24 or abs(z+498.37) > .24 or abs(y-1.58) > .001:
    parser.error("Browser did not reach the paving view.")

f = 208/math.tan(math.radians(49.2/2))
tilt = math.tan(.048)


def profile(image, height, offset):
    result = {}
    for row in range(331,416):
        distance = 1.6*(f+tilt*(row-208))/(row-208-f*tilt)+offset
        v = .5+f/416*(height+tilt*distance)/(distance-height*tilt)
        line = round(image.height*v)
        if not 0 <= line < image.height:
            parser.error("Paving falls outside the camera view.")
        strip = image.crop((round(image.width/2+.08*image.height),line,
                            round(image.width/2+.19*image.height),line+1))
        result[row] = median(b-r for r,g,b in strip.getdata())
    return result


def centres(values, min_contrast=20):
    result = []
    for low, high in [(331,345),(354,373),(374,390),(391,404),(405,415)]:
        rows = range(low,high+1)
        base = min(max(values[r] for r in rows[:3]),max(values[r] for r in rows[-3:]))
        contrast = base-min(values[r] for r in rows)
        if contrast < min_contrast or base < 20:
            parser.error(f"Missing blue and grey paving at row {low}.")
        ink = [r for r in rows if values[r] < base-contrast/2]
        if ink[-1]-ink[0]+1 != len(ink) or len(ink)>6 or min(values[r] for r in rows)<-40:
            parser.error(f"Obscured or merged paving band at row {low}.")
        result.append((ink[0]+ink[-1])/2)
    return result


reference = centres(profile(source,1.6,0), min_contrast=10)
print("Photo centres",reference)
for name, path, height, offset in [("Native", args.native, 1.6, 0), ("Browser", args.web, y-.101, -498.37-z)]:
    actual = centres(profile(Image.open(path).convert("RGB"),height,offset))
    shift = max(abs(a-b) for a,b in zip(actual,reference))
    print(f"{name} centres {actual}, maximum shift {shift:.1f} px at 416 px height")
    if shift > 2:
        parser.error(f"{name} paving differs by more than 2 px.")
