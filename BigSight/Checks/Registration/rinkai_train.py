import argparse
import gzip
import json
import struct
from pathlib import Path
from statistics import mean, median

from PIL import Image


def openings(photo):
    def brightness(x):
        return mean(photo.getpixel((x, y)) for y in range(163, 195))

    for car in range(10):
        for bay in range(3):
            x = round(144.2 + 1199.3 * car + 302 + 296.3 * bay)

            def edge(direction):
                for delta in range(69, 46, -1):
                    u = x + direction * delta
                    if brightness(u) < 150:
                        return u
                raise ValueError(f"Missing window edge near {x}")

            def rim(y):
                return mean(photo.getpixel((u, y)) for u in range(x - 40, x + 41))

            left, right = edge(-1), edge(1)
            top = max(range(149, 154), key=rim)
            bottom = max(range(209, 214), key=rim)
            yield (left + right) / 2, right - left + 1, bottom - top, bottom


parser = argparse.ArgumentParser(description="Compare the windows, stripes and rooftop equipment in the Z3 side profile with native geometry.")
parser.add_argument("photograph")
parser.add_argument("checks")
parser.add_argument("--data", type=Path, help="Also verify the graded web train mesh")
parser.add_argument("--views", type=Path, nargs=2, metavar=("NATIVE","WEB"),
                    help="Preview directories with car 5 sash and sash-opposite frames")
args = parser.parse_args()
color = Image.open(args.photograph).convert("RGB")
image = color.convert("L")
if image.size != (12283, 360):
    parser.error("Use the original 12283 × 360 Z3 formation photograph.")
with open(args.checks) as log:
    lines = log.readlines()
    panes = [tuple(map(float, line.split()[2:])) for line in lines if line.startswith("Z3 pane ")]
    bands = [tuple(map(float, line.split()[2:])) for line in lines if line.startswith("Z3 bands ")]
if len(panes) != 30 or len(bands) != 10 or any(len(pane) != 4 for pane in panes):
    parser.error("Supply one native run with 30 Z3 panes and 10 pairs of bands.")
scale = 1199.3 / 20
errors = []
for i, (measured, model) in enumerate(zip(openings(image), reversed(panes))):
    pixel, w, h, bottom = measured
    center, width, height, sill = model
    sill_error = abs(sill * scale / (330 - bottom) - 1)
    residual = abs(190.6 - (pixel - 144.2) / scale - center)
    dw, dh = abs(width * scale / w - 1), abs(height * scale / h - 1)
    print(f"Car {10-i//3:2} bay {3-i%3}   centre {1000*residual:4.1f} mm   width {dw:.2%}   height {dh:.2%}   sill {sill_error:.2%}")
    errors.append((residual, dw, dh, sill_error))
offset, horizontal, vertical, sill = map(max, zip(*errors))
print(f"Maximum centre error {offset*1000:.1f} mm, width {horizontal:.2%}, height {vertical:.2%}, sill {sill:.2%}")


sashes = sorted(tuple(map(float, line.split()[2:])) for line in lines if line.startswith("Z3 sash "))
if len(sashes) != 20:
    parser.error("Expected two sliding sections per car.")
sash_error = 0
for i, (bay, left, right, post, height) in enumerate(reversed(sashes)):
    side = 1-2*(i%2)
    center = round(144.2 + 1199.3*(i//2) + 302 + 592.6*(i%2))
    def luminance(u, y):
        return image.getpixel((center+u*side, y))
    def darkness(y):
        return mean(luminance(u, row) for u in range(-47,9) for row in (y,y+1))
    row = min(range(174,193),key=darkness)
    def on_bar(u):
        return luminance(u,row)+luminance(u,row+1) < 220
    if sum(map(on_bar,range(-54,-18)))<32 or sum(map(on_bar,range(28,53)))>10:
        parser.error(f"Ambiguous crossbar in car {10-i//2}, section {i%2+1}.")
    endpoints = sorted((bay-edge)*scale*side for edge in (left,right))
    if abs(endpoints[0]+59)>2 or abs(endpoints[1]-(bay-post)*scale*side)>.1 or not 13<endpoints[1]<20:
        parser.error(f"Reversed or misplaced sliding section at {bay:.2f} m.")
    sash_error = max(sash_error,abs(330-height*scale-(row+.5)))
print(f"20 crossbars match the photographed side, maximum vertical displacement {sash_error:.2f} px")
if sash_error > 1.2:
    parser.error("Sliding crossbar displaced by over 2% of the 60 px window height.")


if args.views:
    for folder, size in zip(args.views, [(1280,800),(900,600)]):
        for i, suffix in enumerate(["","-opposite"]):
            frame = Image.open(folder/f"rinkai-b1-sash{suffix}.png").convert("L")
            if frame.size != size:
                parser.error("Unexpected sliding window view resolution.")
            w,h = size
            scan = frame.crop((0,round(.4*h),w,round(.55*h))).resize((w,1),Image.Resampling.BOX)
            runs = []
            for x in range(round(.09*w),round(.91*w)):
                if scan.getpixel((x,0)) < 65:
                    if runs and runs[-1][1]==x:
                        runs[-1][1] += 1
                    else:
                        runs.append([x,x+1])
            bars = [(a+b)/2 for a,b in runs if b-a>=7]
            if len(bars)!=3:
                parser.error(f"Expected two rims and one divider in {folder}/rinkai-b1-sash{suffix}.png.")
            fraction = (bars[1]-bars[0])/(bars[2]-bars[0])
            shift = abs(fraction-(.5+(.26 if i==0 else -.29)/2.04))
            print(f"{folder.name} car 5 bay {1+2*i} divider position {fraction:.2%}, shift {shift:.2%} of opening")
            if shift>.02:
                parser.error("Rendered sliding window divider shifted or reversed.")


def small_panes(kind):
    cab = kind == "rinkaiCabWindow"
    for i in range(10):
        start = 144.2+i*1199.3
        if cab:
            centers = {0: [193], 9: [12088]}.get(i, [])
            reach = 11
        elif kind == "rinkaiEndWindow":
            centers = [round(start+dx) for dx in (46, 1153) if 200 < start+dx < 12000]
            reach = 26
        else:
            centers = [round(start+154+j*296.3+k) for j in range(4) for k in (-20, 20)]
            reach = 16
        for x in centers:
            def edge(side):
                rows = range(162, 169) if cab else range(158, 161)
                for delta in range(reach, 0, -1):
                    u = x+side*delta
                    if mean(image.getpixel((u, y)) for y in rows) < (175 if cab else 150):
                        return u
                raise ValueError(f"No {kind} edge at {x}")

            def rim(y):
                return mean(image.getpixel((u, y)) for u in range(x-6, x+7))

            left, right = edge(-1), edge(1)
            top = next(k for k in range(159 if cab else 151, 166) if rim(k) < 150)
            bottom = next(k for k in range(200, 206) if rim(k) > 180) if cab else min(range(208, 213), key=rim)+1
            yield 190.6-((left+right)/2-144.2)/scale, right-left+1, bottom-top, 330-bottom


glazing_errors = []
for kind, count in [("rinkaiDoorWindow", 80), ("rinkaiEndWindow", 18), ("rinkaiCabWindow", 2)]:
    models = sorted((tuple(map(float, line.split()[3:])) for line in lines
                     if line.startswith("Z3 glazing "+kind+" ")), reverse=True)
    samples = list(small_panes(kind))
    if len(models) != count or len(samples) != count:
        parser.error(f"Expected {count} {kind} measurements.")
    shift = max(abs(model[0]-photo[0]) for model, photo in zip(models, samples))
    typical = [median(values) for values in zip(*samples)]
    errors = [max(abs(model[j]*scale/typical[j]-1) for model in models) for j in (1, 2, 3)]
    spread = max(abs(model[j]*scale-photo[j]) for model, photo in zip(models, samples) for j in (1, 2, 3))
    print(f"{count} {kind} maximum centre shift {1000*shift:.1f} mm, maximum dimension difference {spread:.2f} px")
    print(f"Against median opening width {errors[0]:.2%}, height {errors[1]:.2%}, sill {errors[2]:.2%}")
    glazing_errors.append(shift > .05 or max(errors) > .02 or spread > 3)


def band_center(x, rows):
    def contrast(y):
        samples = (color.getpixel((x + u, y)) for u in range(-50, 51))
        return mean(b - r for r, _, b in samples)
    stripe = [y for y in rows if contrast(y) > 70]
    if len(stripe) < 4:
        raise ValueError(f"Missing blue stripe at {x}")
    return (stripe[0] + stripe[-1]) / 2


band_errors = []
for i, (lower, upper) in enumerate(reversed(bands)):
    x = round(144.2 + i * 1199.3 + 302)
    low = band_center(x, range(225, 243))
    high = band_center(x, range(132, 147))
    dl = abs(lower * scale / (330 - low) - 1)
    du = abs(upper * scale / (330 - high) - 1)
    print(f"Car {10-i:2}   lower blue centre {dl:.2%}   upper blue centre {du:.2%}")
    band_errors.extend([dl, du])
print(f"Maximum blue band centre height error {max(band_errors):.2%}")


profiles = [tuple(map(float, line.split()[2:])) for line in lines if line.startswith("Z3 profile ")]
coolers = [tuple(map(float, line.split()[2:])) for line in lines if line.startswith("Z3 cooler ")]
shoes = sorted(tuple(map(float, line.split()[2:])) for line in lines if line.startswith("Z3 shoe "))
if len(profiles) != 10 or len(coolers) != 10 or len(shoes) != 6:
    parser.error("Expected ten roofs, ten cooling units and three pairs of collector shoes.")


if args.data:
    with gzip.open(args.data / "world.bin") as file:
        world = json.load(file)
    labels = [s for s in world["signs"] if -551 < s["matrix"][14] < -549 and
              abs(s["size"][0]-.36) < .001 and abs(s["size"][1]-.1) < .001]
    if len(labels) != 4 or len({s["image"] for s in labels}) != 1:
        parser.error("Expected four matching mild air conditioning labels on car 9.")
    ink = Image.open(args.data / labels[0]["image"]).convert("L")
    for i in range(4):
        if ink.crop((i*108+10, 10, i*108+98, 110)).getextrema()[1] < 230:
            parser.error("Missing white character on the car 9 stripe.")
    for i, label in enumerate(sorted(labels, key=lambda s: -s["matrix"][12])):
        x = round(144.2+1199.3+155.3+296.3*i)
        letters = [u for u in range(x-16, x+17) if color.getpixel((u, 139))[0] > 112]
        if len(letters) < 5:
            parser.error(f"Missing photographed label at {x}.")
        center = (min(letters)+max(letters)+1)/2
        projected = 144.2+(190.6-label["matrix"][12])*scale
        error = abs(projected-center)
        print(f"Car 9 door {4-i} label centre error {error:.2f} px")
        if error > 1.5 or abs(label["size"][0]*scale-(max(letters)-min(letters)+1)) > 3:
            parser.error("Car 9 label does not match the photographed stripe.")
    sash_corners = {"dark": set(), "steel": set()}
    heights = {"rail": 3.59, "dark": 4.655, "truss": 4.0}
    edges = {name: set() for name in heights}
    cab_vertices = {name: set() for name in ("rinkaiBand","rinkaiStripe","rail","steel","truss")}
    levels = {("steel", 0): 168, ("rinkaiTile", 1.1): 42, ("rinkaiBarrier", 2.46): 164,
              ("rinkaiBarrier", 2.34): 320}
    samples = {(name, level, side): set() for name, level in levels for side in (False, True)}
    for key in world["tiles"]:
        if not key.rstrip("~").endswith("_-9"):
            continue
        with gzip.open(args.data / (key+".bin")) as tile:
            while record := tile.read(12):
                index, count, size = struct.unpack("<3I", record)
                vertices = tile.read(count*32)
                tile.read(size*4)
                name = world["mats"][index]["name"]
                if name in ("steel", "rinkaiTile", "rinkaiBarrier"):
                    for x, y, z, _, ny, *_ in struct.iter_unpack("<8f", vertices):
                        if -12 < x < 194 and -555 < z < -536 and ny > .95:
                            level = round(y+9.1-(x-86.8)*.005, 3)
                            key = name, level, z > -545.25
                            if key in samples:
                                samples[key].add((round(x, 3), round(z, 3)))
                if name in sash_corners:
                    for x,y,z,*_ in struct.iter_unpack("<8f",vertices):
                        if -554<z<-549 and -6<x<187:
                            h = y+9.1-(x-86.8)*.005
                            if 2.36<h<2.49:
                                sash_corners[name].add((round(x,3), round(h,4)))
                if name in cab_vertices:
                    for x,y,z,*_ in struct.iter_unpack("<8f",vertices):
                        if -554<z<-548 and (-10<x<9 or 172<x<192):
                            cab_vertices[name].add((x,y+9.1-(x-86.8)*.005))
                if name not in heights:
                    continue
                for x, y, z, *_ in struct.iter_unpack("<8f", vertices):
                    height = y+9.1-(x-86.8)*.005
                    if -553 < z < -549.8 and -10 < x < 192 and abs(height-heights[name]) < .001:
                        edges[name].add(round(x, 3))
    for name, corners in sash_corners.items():
        for bay,left,right,_,height in sashes:
            for x in (left,right):
                for h in (height-.0225,height+.0225):
                    if (round(x,3),round(h,4)) not in corners:
                        parser.error(f"Missing {name} sash corner at {x:.2f} m, {h:.3f} m above rail.")
    print("Web near and far sliding sections match all 20 native crossbars.")
    for (name, level, side), points in samples.items():
        if len(points) != levels[name, level]:
            parser.error(f"Track {1 if side else 2} has {len(points)} {name} corners at {level} m above rail.")
    print("Web rail heads, 1.10 m platform finish, 1.36 m cabinets and 1.24 m leaves match on both tracks.")
    for car, direction, center, photo in [(1,-1,.6,color.transpose(Image.Transpose.FLIP_LEFT_RIGHT)),(10,1,180.6,color)]:
        origin = 144.2 if car==10 else color.width-1-144.2-200*scale
        def reach(name, height):
            values = [(x-center)*direction for x,h in cab_vertices[name]
                      if abs(h-height)<.001 and 6.5 < (x-center)*direction < 10.5]
            if not values:
                parser.error(f"Missing car {car} {name} vertices at {height} m")
            return max(values)

        for name, bottom, top, rows in [("rinkaiBand",3.14,3.24,(139,142)),
                                        ("rinkaiBand",1.54,1.74,(228,234,237)),
                                        ("rinkaiStripe",1.77,1.845,(222,224))]:
            low = reach(name,bottom)
            high = reach(name,top)
            residuals = []
            for row in rows:
                start = next(x for x in range(160,246) if photo.getpixel((x,row))[2]-photo.getpixel((x,row))[0]>60)
                fraction = ((330-row)/scale-bottom)/(top-bottom)
                projected = origin+scale*(10-low-(high-low)*fraction)
                residuals.append(abs(projected-start))
            print(f"Car {car} {name} at {bottom} m, maximum taper offset {max(residuals):.2f} px")
            if max(residuals)>2 or high>=low:
                parser.error(f"Car {car} stripe end differs from the cab photograph.")
        if abs(reach("rail",3.33)-9.73)>.001 or abs(reach("rail",3.59)-10.42)>.001:
            parser.error(f"Car {car} roof does not follow the curved end.")
        gray = photo.convert("L")
        offsets, fitting_heights = [], []
        for x, material in [(176,"truss"),(217,"steel"),(325,"truss"),(1146,"truss"),(1206,"truss")]:
            columns = range(x-7,x+8)
            top = next(y for y in range(87,115) if min(gray.getpixel((u,y)) for u in columns)<150)
            pixels = [u for u in columns if gray.getpixel((u,top+4))<150]
            target = (min(pixels)+max(pixels))/2
            points = [(origin+scale*(10-direction*(u-center)),h) for u,h in cab_vertices[material]]
            nearby = [(u,h) for u,h in points if abs(u-target)<8 and 3.65<h<4.1]
            if not nearby:
                parser.error(f"Car {car} roof fitting missing at {x} px")
            peak = max(h for u,h in nearby)
            tip = [u for u,h in nearby if abs(h-peak)<.001]
            offsets.append(abs((min(tip)+max(tip))/2-target))
            fitting_heights.append(abs(peak*scale/(330-top)-1))
        print(f"Car {car} roof fittings, maximum centre offset {max(offsets):.2f} px, height error {max(fitting_heights):.2%}")
        if max(offsets)>2 or max(fitting_heights)>.02:
            parser.error(f"Car {car} roof fittings differ from the profile.")
    expected = {
        "rail": [-9.82, 191.02] + [10.6+20*i+d for i in range(9) for d in (-.23, .23)],
        "dark": [x+d for x, _ in shoes for d in (-.022, .022)],
        "truss": [x+d*w/2 for x, w, *_ in coolers for d in (-1, 1)],
    }
    for name, xs in expected.items():
        if edges[name] != {round(x, 3) for x in xs}:
            parser.error(f"Web {name} edges do not match the train profile.")
    print("Web mesh matches ten roof crowns, ten cooling units and six contact strips on grade.")


def span(origin, columns, rows, limit):
    pixels = [origin+j for j in columns if min(image.getpixel((origin+j, k)) for k in rows) < limit]
    if not pixels:
        parser.error(f"No equipment found near column {origin+columns.start}.")
    center = (pixels[0]+pixels[-1])/2
    return 190.6-(center-144.2)/scale, (pixels[-1]-pixels[0]+1)/scale


positions, sizes = [], []
for i, (center, width, height, vent, grille) in enumerate(reversed(coolers)):
    x = round(144.2+i*1199.3)
    def level(row):
        return mean(image.getpixel((x+j, row)) for j in range(310, 400))

    edge = max(range(127, 132), key=level)
    crown = next(k for k in range(111, 117) if level(k) < 215)
    eaves, peak = profiles[9-i]
    sizes.extend([abs(eaves*scale/(330-edge)-1), abs(peak*scale/(330-crown)-1)])
    print(f"Car {10-i:2} eaves {sizes[-2]:.2%}, crown {sizes[-1]:.2%}")
    cx, cw = span(x, range(420, 750), range(92, 106), 194)
    vx, vw = span(x, range(620, 735) if i == 0 else range(450, 580), range(92, 101), 125)
    top = next(k for k in range(85, 95) if mean(image.getpixel((x+j, k)) for j in range(530, 660)) < 234)
    positions.extend([abs(cx-center), abs(vx-vent)])
    sizes.extend([abs(width/cw-1), abs(grille/vw-1), abs(height*scale/(330-top)-1)])
    print(f"Car {10-i:2} cooler {positions[-2]*1000:.1f} mm, grille {positions[-1]*1000:.1f} mm, "
          f"widths {sizes[-3]:.2%} and {sizes[-2]:.2%}, top {sizes[-1]:.2%}")
    if i in (1, 4, 7):
        shoe_x, _ = span(x, range(940, 1050), range(53, 60), 125)
        wire = max(k for k in range(44, 55) if level(k) < 150)
        a, b = shoes.pop(), shoes.pop()
        positions.append(abs((a[0]+b[0])/2-shoe_x))
        sizes.extend(abs(shoe[1]*scale/(330-wire)-1) for shoe in (a, b))
        print(f"Car {10-i:2} collector {positions[-1]*1000:.1f} mm, contact height {max(sizes[-2:]):.2%}")
print(f"Maximum rooftop centre error {max(positions)*1000:.1f} mm, width or height error {max(sizes):.2%}")
raise SystemExit(any(glazing_errors) or max(offset, *positions) > 0.03 or max(horizontal, vertical, sill, *band_errors, *sizes) > 0.02)
