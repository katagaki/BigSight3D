import argparse
import gzip
import json
import struct
from pathlib import Path

from PIL import Image, ImageChops

parser = argparse.ArgumentParser(description="Verify the exported R03 carriage window openings.")
parser.add_argument("data", type=Path)
parser.add_argument("--views", type=Path, nargs=2, metavar=("NATIVE", "WEB"))
args = parser.parse_args()
with gzip.open(args.data / "world.bin") as file:
    world = json.load(file)
materials = world["mats"]
glass = next(m for m in materials if m["name"] == "rinkaiFarGlass")
if not 0 < glass["alpha"] < .5:
    parser.error("The far-side windows must transmit the track wall.")

for name, pixels in [("rinkaiDoorPair", [(134, 150), (398, 150)]),
                     ("rinkaiDoorWindow", [(153, 108), (153, 425)]), ("rinkaiWindow", [(306, 60)]),
                     ("rinkaiEndWindow", [(108, 205)]), ("rinkaiCabWindow", [(68, 140)])]:
    material = next(m for m in materials if m["name"] == name)
    with Image.open(args.data / material["image"]) as image:
        for pixel in pixels:
            alpha = image.convert("RGBA").getpixel(pixel)[3]
            clear = alpha == 0 if name == "rinkaiDoorPair" else 0 < alpha < 150
            if not clear:
                parser.error(f"{name} blocks the view at {pixel}")


def check_door_decals():
    pane = next(m for m in materials if m["name"] == "rinkaiDoorWindow")
    image = Image.open(args.data / pane["image"]).convert("RGBA")
    width, height = image.size
    if width < 300 or height < 750:
        parser.error("Passenger door warning reduced below legible resolution.")
    mask = image.getchannel("A").point(lambda v: 255 if v > 200 else 0)
    bounds = mask.crop((12,100,width-12,height-100)).getbbox()
    if not bounds:
        parser.error("Missing door warning.")
    a, b, c, d = bounds
    sticker = image.crop((a+12,b+100,c+12,d+100))
    glass_top = next(y for y in range(height) if image.getpixel((width//2,y))[3] < 150)
    drop = (b+d)/2 + 100 - glass_top
    measured = ((c-a)*.385/width, (d-b)*.965/height, drop*.965/height)
    photo = (54, 44, 227.75-137)
    errors = [abs(size/.66-pixels/175) for size, pixels in zip(measured, photo)]
    if max(errors) > .02 or abs((a+c)/2+12-width/2)>1:
        parser.error("Door warning displaced from the car 6 window.")
    left, top = sticker.width//2, sticker.height//2
    for x in (0, left):
        half = sticker.crop((x,top,x+left,top+top//2))
        if sum(r>g+65 and r>b+65 for r, g, b, _ in half.getdata()) < 90:
            parser.error("Missing inward arrow on door warning.")
    red, green, _, _ = sticker.split()
    figure = ImageChops.subtract(green, red).point(lambda v: 255 if v > 35 else 0).getbbox()
    if not figure or figure[2]-figure[0] < 56 or figure[3]-figure[1] < 66:
        parser.error("Missing running figure on door warning.")
    print(f"PASS door warning width, height and drop from glass top within {max(errors):.2%} of window centre spacing")


check_door_decals()


def faces():
    for key in world["tiles"]:
        if not key.rstrip("~").endswith("_-9"):
            continue
        with gzip.open(args.data / (key+".bin")) as tile:
            while header := tile.read(12):
                index, count, size = struct.unpack("<3I", header)
                vertices = tile.read(count*32)
                triangles = tile.read(size*4)
                name = materials[index]["name"]
                if name not in ("rinkaiWindow", "rinkaiEndWindow", "rinkaiDoorWindow", "rinkaiCabWindow",
                                "rinkaiShell", "rinkaiJamb", "rinkaiFarGlass", "wallPanel", "darkGlass"):
                    continue
                points = list(struct.iter_unpack("<3f20x", vertices))
                for a, b, c in struct.iter_unpack("<3I", triangles):
                    yield name, (points[a], points[b], points[c])


def hit(x, y, triangle):
    (a, b, c), (d, e, f), (g, h, i) = triangle
    determinant = (e-h)*(a-g)+(g-d)*(b-h)
    if abs(determinant) < 1e-8:
        return None
    u = ((e-h)*(x-g)+(g-d)*(y-h))/determinant
    v = ((h-b)*(x-g)+(a-g)*(y-h))/determinant
    if min(u, v, 1-u-v) < -1e-5:
        return None
    return u*c+v*f+(1-u-v)*i


windows = {}
rims = {}
panels = []
for material, triangle in faces():
    if material in ("rinkaiWindow", "rinkaiEndWindow", "rinkaiDoorWindow", "rinkaiCabWindow"):
        windows[triangle[0]] = material
        rims.setdefault(triangle[0], set()).update(triangle[1:])
    else:
        panels.append((material, triangle))


def check_jambs():
    panes = sorted(point for point, name in windows.items() if name == "rinkaiDoorWindow")
    frames = [triangle for material, triangle in panels if material == "rinkaiJamb"]
    if len(panes) != 80:
        parser.error("Expected 40 pairs of passenger windows.")
    for left, right in zip(panes[::2], panes[1::2]):
        x = (left[0]+right[0])/2
        z = (left[2]+right[2])/2
        slope = (right[2]-left[2])/(right[0]-left[0])
        vertices = {(u,v,w) for tri in frames for u, v, w in tri if abs(u-x)<.71}
        depths = {round(w-z-(u-x)*slope,3) for u, v, w in vertices}
        if not depths or len(depths)<4 or max(depths)<.01 or min(depths)>-.09:
            parser.error(f"Missing raised jamb or recessed return at {x:.3f}")
    print("PASS 40 profiled passenger door surrounds")


check_jambs()

for material, count in [("rinkaiWindow", 30), ("rinkaiEndWindow", 18), ("rinkaiDoorWindow", 80), ("rinkaiCabWindow", 2)]:
    panes = [point for point, name in windows.items() if name == material]
    if len(panes) != count:
        parser.error(f"Expected {count} {material} panes, found {len(panes)}")
    width, height = {"rinkaiWindow": (2.04, 1), "rinkaiEndWindow": (.7, .975),
                     "rinkaiDoorWindow": (.385, .965), "rinkaiCabWindow": (.342, .7)}[material]
    for x, y, z in panes:
        rim = rims[x, y, z]
        extent = max(abs(u-x) for u, _, _ in rim), max(abs(v-y-.005*(u-x)) for u, v, _ in rim)
        if abs(2*extent[0]-width) > .001 or abs(2*extent[1]-height) > .001:
            parser.error(f"Unexpected {material} dimensions at {x:.3f}")
        y += -0.19 if material == "rinkaiEndWindow" else 0.29
        hits = [(name, z-depth) for name, tri in panels if (depth := hit(x, y, tri)) is not None]
        path = [(name, depth) for name, depth in hits if 0 <= depth <= 2.91]
        if not path or any(name != "rinkaiFarGlass" for name, _ in path):
            parser.error(f"Blocked window at x={x:.3f} with layers {path}")
        name, distance = min(path, key=lambda pair: pair[1])
        if name != "rinkaiFarGlass" or not 2.7 < distance < 2.81:
            parser.error(f"Unexpected {name} at depth {distance:.3f} behind {material} x={x:.3f}")
    print(f"PASS {count} {material} sightlines through the shell to the opposite glazing")


def check_view(path):
    image = Image.open(path).convert("RGB")
    w, h = image.size

    def coverage(bounds, condition):
        x1, y1, x2, y2 = bounds
        crop = image.crop((round(w/2+x1*h), round(y1*h), round(w/2+x2*h), round(y2*h)))
        return sum(condition(r, g, b) for r, g, b in crop.getdata())/(crop.width*crop.height)

    paper = coverage((-.11, .455, .018, .515), lambda r, g, b: r>142 and g>145)
    band = coverage((-.11, .525, .12, .55), lambda r, g, b: b-r>26 and r<100)
    arrows = coverage((.045, .525, .174, .55), lambda r, g, b: g-r>40 and g>115)
    mural = coverage((-.11, .57, .11, .588), lambda r, g, b: r>g+10)
    if paper<.5 or band<.6 or arrows<.08 or mural<.5:
        parser.error(f"Wall panel obscured in {path} ({paper:.2f}, {band:.2f}, {arrows:.2f}, {mural:.2f})")
    print(f"PASS {path.parent.name} {path.stem} nameplate, route band, chevrons and red surround through both panes")


for folder in args.views or []:
    for view in ("r03", "r03-left", "r03-right"):
        check_view(folder / f"rinkai-b1-{view}.png")
