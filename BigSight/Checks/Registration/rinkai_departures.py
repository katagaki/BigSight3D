import argparse
import gzip
import json
import struct
from math import cos, radians, sin
from pathlib import Path
from statistics import median

from PIL import Image, ImageChops, ImageDraw, ImageStat

from rinkai_photo import projection, rectify

parser = argparse.ArgumentParser(description="Compare R03 departure consoles with the gate and platform photographs.")
parser.add_argument("data", type=Path)
parser.add_argument("gate", type=Path)
parser.add_argument("platform", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--split", type=Path, help="Original car 10 photo for the English display")
parser.add_argument("--views", type=Path, nargs=2, metavar=("NATIVE","WEB"),
                    help="Native and browser rinkai-b1-departure frames")
parser.add_argument("--reverse-views", type=Path, nargs=2, metavar=("NATIVE","WEB"),
                    help="Native and browser rinkai-b1-departure-reverse frames")
parser.add_argument("--shin-kiba", type=Path, nargs=2, metavar=("NATIVE","WEB"),
                    help="Native and browser rinkai-b1-departure-two-reverse frames")
parser.add_argument("--shin-kiba-front", type=Path, nargs=2, metavar=("NATIVE","WEB"),
                    help="Native and browser rinkai-b1-departure-two frames")
args = parser.parse_args()
if args.reverse_views and not args.split:
    parser.error("--reverse-views needs the --split platform photograph.")
if (args.shin_kiba or args.shin_kiba_front) and not args.split:
    parser.error("Track 2 comparisons need the --split platform photograph.")
with gzip.open(args.data / "world.bin") as f:
    world = json.load(f)
signs = world["signs"]


def straighten(path, corners, scale):
    image = Image.open(path)
    if image.size != (3648, 2736):
        parser.error("Use the original 3648 x 2736 photographs.")
    return rectify(image, corners, 6*scale, round(.82*scale))


def lift_directories():
    lift, = [l for l in world["lifts"] if abs(l["center"][0]-86.8) < .001 and abs(l["center"][1]+545.25) < .001]
    photo = Image.open(args.gate).convert("RGB")
    blue = [x for x in range(1170,1490) if photo.getpixel((x,2150))[2]-photo.getpixel((x,2150))[0] > 18]
    width = (max(blue)-min(blue)+1)/3120
    offset = (1935-(min(blue)+max(blue))/2)/3120
    if lift["stops"] != [-8,0] or len(lift["doors"]) != 2:
        parser.error("Expected B1 and 1F lift landings.")
    widths = []
    for y in range(1910,2090,10):
        row = [x for x in range(1540,2290) if photo.getpixel((x,y))[2]-photo.getpixel((x,y))[0]>22]
        if not row:
            parser.error("Missing blue lift header in the gate photograph.")
        widths.append(max(row)-min(row)+1)
    opening = 6*median(widths)/3120
    if len(lift["barriers"]) != 2:
        parser.error("Expected a landing barrier on both floors.")
    for floor, doors, barrier in zip(lift["stops"],lift["doors"],lift["barriers"]):
        left = min(part["matrix"][14]-part["size"][2]/2 for part in doors)
        right = max(part["matrix"][14]+part["size"][2]/2 for part in doors)
        edges = world["solids"][barrier][4][1::2]
        error = abs((right-left)/opening-1)
        print(f"Lift at {floor} m, photographed opening {opening:.3f} m, modeled {right-left:.3f} m, width error {error:.2%}")
        if error>.02 or max(abs(left-min(edges)),abs(right-max(edges)))>.001:
            parser.error("Landing doors differ from the photographed opening or collision barrier.")
        panes = [part for part in doors if 0 < part.get("alpha",1) < 1]
        if len(panes) != 2 or any(abs(part["size"][1]-1.17) > .001 for part in panes):
            parser.error("Expected a pair of glazed landing doors.")
        if any(abs(part["size"][2]-.26)>.001 or abs(abs(part["matrix"][14]-lift["center"][1])-.295)>.001 for part in panes):
            parser.error("Landing glazing is off centre or the wrong width.")
        plate, = [s for s in signs if abs(s["matrix"][12]-88.246) < .001 and abs(s["matrix"][13]-floor-1.405) < .001]
        face = Image.open(args.data / plate["image"]).convert("RGB")
        if face.size != (380,1430) or plate["matrix"][8] < .999 or abs(plate["size"][1]-1.43) > .001:
            parser.error("Incorrect lift directory aspect or orientation.")
        for x,y in [(155,104),(225,60),(125,200),(255,200),(154,168),(190,168),(226,168)]:
            if min(face.getpixel((x,y))) < 230:
                parser.error("Missing lift arrows, frame or figures.")
        r,g,b = face.getpixel((190,356))
        if min(g,b)-r < 75 or min(face.getpixel((190,400))) < 230:
            parser.error("Missing turquoise arc above the directory.")
        active = 866 if floor == 0 else 960
        if face.getpixel((26,active))[0] >= face.getpixel((26,1826-active))[0]:
            parser.error("Wrong floor highlighted on the lift directory.")
        if floor == 0:
            notices = [s for s in signs if abs(s["matrix"][12]-88.226)<.001 and abs(s["matrix"][14]+546.355)<.001]
            if len(notices)!=1 or notices[0]["matrix"][8]<.999:
                parser.error("Missing priority notice above the 1F call panel.")
            notice = notices[0]
            if max(abs(notice["size"][0]*520-172),abs(notice["size"][1]*520-250))>6:
                parser.error("Lift notice dimensions differ from the gate photograph.")
            gray = Image.open(args.data / notice["image"]).convert("L")
            for x in [36,110,184,258]:
                if gray.crop((x,30,x+34,460)).getextrema()[0]>100:
                    parser.error("Missing vertical text on the priority notice.")
            errors = (abs(plate["size"][0]/6-width),abs((plate["matrix"][14]-lift["center"][1])/6-offset))
            print("Gate lift directory width and centre offset errors (pp of console span)", *(round(100*e,3) for e in errors))
            if max(errors) > .02:
                parser.error("Lift directory differs by over 2% of console span.")


lift_directories()


gate_corners = [(375,1246),(3495,1271),(3499,1663),(370,1660)]


def check_gate_mount():
    crop = rectify(Image.open(args.gate), gate_corners, 900, 123, above=300).convert("L")

    def tone(left, top, width, height):
        return ImageStat.Stat(crop.crop((left,top,left+width,top+height))).mean[0]

    clock, = [s["matrix"] for s in signs if abs(s["matrix"][12]-88.43)<.001 and abs(s["size"][0]-.72)<.001]
    parts = {name: set() for name in ("steel","darkGlass","wallPanel","dark")}
    for key in world["tiles"]:
        if key.rstrip("~") != "1_-9":
            continue
        with gzip.open(args.data / (key+".bin")) as tile:
            while record := tile.read(12):
                index, count, size = struct.unpack("<3I", record)
                vertices = tile.read(count*32)
                tile.read(size*4)
                name = world["mats"][index]["name"]
                if name not in parts:
                    continue
                for x,y,z,*_ in struct.iter_unpack("<8f", vertices):
                    if 88.2 < x < 89.3 and 3.74 < y < 5.17 and abs(z-clock[14]) < 3.13:
                        parts[name].add((x,y,z))
    errors = []

    def compare(label, points, u, v):
        if not points:
            parser.error(f"Missing gate {label}")
        _,y,z = zip(*points)
        px = 450-150*((max(z)+min(z))/2-clock[14])
        py = 300-150*((max(y)+min(y))/2-clock[13]-.41)
        error = max(abs(u-px),abs(v-py))
        print(f"Gate {label} photo {u},{v} projected {px:.1f},{py:.1f} px")
        errors.append(error)

    for u,v in [(215,269),(439,273),(663,272)]:
        _,u,v = min((tone(x-3,y-3,7,7),x,y) for y in range(v-9,v+10) for x in range(u-9,u+10))
        compare("lens", [p for p in parts["darkGlass"] if abs(450-150*(p[2]-clock[14])-u)<75],u,v)
    feet = [p for p in parts["steel"] if abs(p[1]-3.75)<.001]
    compare("left foot",[p for p in feet if p[2]>clock[14]],135,300)
    compare("right foot",[p for p in feet if p[2]<clock[14]],727,300)
    crown = [p for p in parts["steel"] if 4.22<p[1]<4.36 and 1.4<abs(p[2]-clock[14]-.11)<1.56]
    compare("support rail",crown,434,219)
    for side in [-1,1]:
        for step in range(1,12):
            angle = radians(7.5*step)
            radii = []
            for x,y,z in parts["steel"]:
                dy = y-3.87
                dz = side*(z-clock[14]-.11)-1.55
                if abs(dy*sin(angle)-dz*cos(angle))<.001 and 0<dy<.5 and 0<dz<.5:
                    radii.append(((x-88.31)**2+(dy*cos(angle)+dz*sin(angle)-.42)**2)**.5)
            if len(radii)!=16 or max(abs(r-.046) for r in radii)>.001:
                parser.error("Uneven cross-section on the 1F console support")
    compare("hood vent",[p for p in parts["dark"] if p[1]>5],433,107)
    nose = [p for p in parts["steel"] if p[0]>88.74 and abs(p[1]-5.03)<.001]
    if len(nose)<24:
        parser.error("Expected rounded canopy corners above the 1F display")
    for u in [139,332,527,722]:
        u = min(range(u-8,u+9), key=lambda x: tone(x-1,120,3,50))
        joint = [p for p in parts["wallPanel"] if abs(p[1]-4.55)<.001 and abs(450-150*(p[2]-clock[14])-u)<30]
        compare("upper joint",joint,u,180)
    print(f"Maximum gate mount displacement relative to board span {max(errors)/900:.2%}")
    if max(errors)>18:
        parser.error("Gate mount differs from the 1F photograph by over 2% of board width")


check_gate_mount()


def console(x, z, scale):
    result = Image.new("RGB", (6*scale, round(.82*scale)), "#13161b")
    parts = [s for s in signs if abs(s["matrix"][12]-x) < .001 and abs(s["matrix"][14]-z) < 2
             and "image" in s and abs(s["matrix"][8]-1) < .001]
    if len(parts) != 3:
        parser.error("Expected two panels and a clock facing the camera.")
    clocks = [part for part in parts if abs(part["size"][0]-.72) < .001]
    if len(clocks) != 1:
        parser.error("Missing centre clock.")
    _, y, z = clocks[0]["matrix"][12:15]
    for part in parts:
        width, height = [round(v*scale) for v in part["size"]]
        face = Image.open(args.data / part["image"]).resize((width, height))
        result.paste(face, (round(result.width/2-(part["matrix"][14]-z)*scale-width/2),
                            round(result.height/2-(part["matrix"][13]-y)*scale-height/2)))
    return result


def stroke_overlap(a, b):
    return 2*ImageChops.multiply(a,b).histogram()[255]/max(1,a.histogram()[255]+b.histogram()[255])


def shin_kiba_overlap(label, reference, model, threshold=138):
    a = reference.convert("L").point(lambda v: 255 if v > 196 else 0)
    b = model.convert("L").point(lambda v: 255 if v > threshold else 0)
    score = stroke_overlap(a,b)
    print(f"{label} Shin-kiba illuminated strokes Dice {score:.3f}")
    return score


def check_strokes(row, origin, pitch, columns):
    pixels = row.convert("L")
    dx,dy = row.width/columns,row.height/20
    def lit(character, x, y):
        u = int((origin+pitch*character+x+.5)*dx)
        return pixels.getpixel((u,int((y+1.5)*dy))) > 128
    for i, x in [(0,5), (1,9), (2,12)]:
        runs = [lit(i,x,y) for y in range(18)]
        if i == 0 and (not runs[2] or runs[5] or not runs[7]):
            parser.error("Merged upper strokes in 新.")
        if i == 1 and not all(runs):
            parser.error("Missing centre stroke in 木.")
        if i == 2 and (not all(runs[y] for y in (1,3,5,8)) or any(runs[y] for y in (2,4,7))):
            parser.error("Merged horizontal strokes in 場.")


panels = [s for s in signs if "image" in s and -550 < s["matrix"][14] < -540
          and abs(s["size"][0]-2.6) < .001 and any(abs(s["size"][1]-h) < .001 for h in (.68, .78))]
if len(panels) != 26 or len({s["image"] for s in panels}) != 10:
    parser.error("Expected ten panel variants across thirteen console faces.")
clocks = [s["matrix"] for s in signs if "image" in s and -550 < s["matrix"][14] < -540
          and any(all(abs(v-h) < .001 for v in s["size"]) for h in (.62, .72))]
expected = [(88.43, 1)] + [(x+.12*side, side) for x in (3.1, 49, 73.3, 100.6, 131.95, 178.1) for side in (-1, 1)]
if len(clocks) != len(expected):
    parser.error("Expected thirteen clock faces.")
for x, side in expected:
    matching = [m for m in clocks if abs(m[12]-x) < .001 and abs(m[8]-side) < .001]
    if len(matching) != 1:
        parser.error(f"Missing, reversed or duplicated clock at x={x:.2f}.")
    clock, = matching
    for track, offset in enumerate((1.66, -3.20) if x > 170 else (1.67, -1.67), 1):
        count = sum(abs(m[12]-x) < .001 and abs(m[8]-side) < .001 and abs(m[13]-clock[13]) < .001
                    and abs(m[14]-clock[14]-offset) < .001 for m in (p["matrix"] for p in panels))
        if count != 1:
            parser.error(f"Expected one track {track} panel at x={x:.2f}, found {count}.")
print("PASS One panel per track and one clock on all thirteen departure faces")
platform_rows = {}
english = []
shinkiba = []
split_face = None
for panel in panels:
    matrix = panel["matrix"]
    split = matrix[12] > 170 and matrix[13] < 0
    if abs(panel["size"][1]-(.68 if split else .78)) > .001:
        parser.error("Incorrect panel height for departure case.")
    offsets = (-3.20, 1.66) if split else (-1.67, 1.67)
    matching = [m for m in clocks if abs(m[12]-matrix[12]) < .001 and abs(m[13]-matrix[13]) < .001
                and abs(m[8]-matrix[8]) < .001 and any(abs(matrix[14]-m[14]-d) < .001 for d in offsets)]
    if len(matching) != 1:
        parser.error("Missing or duplicated clock beside a departure panel.")
    offset = matrix[14]-matching[0][14]
    left = matrix[8]*offset > 0
    with Image.open(args.data / panel["image"]) as face:
        if split and offset < 0:
            if face.size != (2080, 544):
                parser.error("Missing the short Shin-kiba display beside car 10.")
            if (face.crop((0, 12, 106, 150)).convert("L").getextrema()[1] > 200) != left:
                parser.error("Track 2 numeral is on the wrong end of the split display.")
            start = 79 if left else 153
            rows = face.crop((start, 155, start+1848, 487)).convert("RGB")
            rule = [x for x in range(200,1880) if face.getpixel((x,130))[2]-face.getpixel((x,130))[1]>40]
            origin = 202 if left else 1170
            if rule != list(range(origin,origin+708)):
                parser.error("Track 2 rule must span only the bilingual heading.")
            for y in (1,113,225):
                line = [rows.getpixel((x,y))[1] for x in range(1848)]
                if any(line[x]>=line[x-2]*.91 for x in ((21*i-1)//4 for i in range(1,352))):
                    parser.error("Missing LED grid on the split Shin-kiba display.")
            if shinkiba and ImageChops.difference(rows, shinkiba[0]).getbbox():
                parser.error("Split Shin-kiba rows differ between faces.")
            for y in (0,112):
                check_strokes(rows.crop((0,y,1848,y+108)),37,28,352)
                if rows.crop((0,y,179,y+108)).convert("L").getextrema()[1] > 32:
                    parser.error("Unexpected service badge on the split Shin-kiba display.")
            if not left:
                split_face = face.convert("RGB")
            shinkiba.append(rows)
            continue
        if split and offset > 0:
            if face.size != (2080, 544):
                parser.error("Missing full-resolution English display.")
            if (face.crop((0, 123, 80, 176)).convert("L").getextrema()[1] > 200) != left:
                parser.error("English track number is on the wrong end.")
            x = 112 if left else 116
            rows = face.crop((x, 160, x+1848, 500)).convert("RGB")
            if english and ImageChops.difference(rows, english[0]).getbbox():
                parser.error("English service rows differ between faces.")
            for top in (0, 114):
                blue = [rows.getpixel((col, top+1))[2] for col in range(210)]
                gaps = [i for i in range(1, 210) if blue[i] < 220 <= blue[i-1]]
                if len(gaps) != 40 or any(b-a not in (5, 6) for a, b in zip(gaps, gaps[1:])):
                    parser.error("Expected 40 illuminated columns across the service badge.")
            english.append(rows)
            continue
        if face.size != (1800, 540):
            parser.error("Departure artwork downsampled during export.")
        if (face.crop((0, 20, 60, 170)).convert("L").getextrema()[1] > 200) != left:
            parser.error("Track number on the wrong end of the console.")
        gates = matrix[13] > 0
        start = (100 if left else 68) if gates else (86 if left else 80)
        track = 1 if offset > 0 else 2
        stripe = face.convert("RGB").crop((0, 150, face.width, 151))
        runs = []
        for x in range(150 if left else 0, face.width if left else 1659):
            r, g, b = stripe.getpixel((x, 0))
            colour = "blue" if b-g > 40 else "green" if g-r > 60 else None
            if colour and (not runs or runs[-1][0] != colour or runs[-1][2] != x):
                runs.append([colour, x, x])
            if colour:
                runs[-1][2] = x+1
        pattern = ["blue", "green", "blue", "green"] if track == 1 else ["blue"]
        if [run[0] for run in runs] != pattern:
            parser.error(f"Unexpected colour sequence under track {track} heading.")
        width = runs[-1][2]-runs[0][1]
        if track == 2 and abs(width-612) > 12:
            parser.error("Shin-kiba rule must span only the bilingual heading.")
        for row in range(3):
            top = (179 if gates else 181)+108*row
            top = next((y for y in range(top, top+5) if face.getpixel((start+1618, y))[0] < 18), None)
            if top is None:
                parser.error(f"Missing display strip on track {track} row {row+1}")
            line = [face.getpixel((start+i, top+1))[1] for i in range(1620)]
            boundaries = [(9*i-1)//2 for i in range(1, 360)]
            if any(line[x] >= line[x-2]*.91 for x in boundaries):
                parser.error(f"Missing LED grid on track {track} row {row+1}")
            if track == 2 and row < 2:
                check_strokes(face.crop((start,top,start+1620,top+102)),86 if gates else 45,30,360)
                x = start+(180 if gates else 0)
                if face.crop((x, top, x+180, top+102)).convert("L").getextrema()[1] > 32:
                    parser.error("Unexpected service badge beside Shin-kiba.")
            if not gates:
                key = track, row
                strip = face.crop((start, top, start+1620, top+102)).convert("RGB")
                if key in platform_rows and (top != platform_rows[key][0] or ImageChops.difference(strip, platform_rows[key][1]).getbbox()):
                    parser.error(f"Track {track} row {row+1} differs between faces.")
                platform_rows[key] = top, strip
        gap = (94, 20, 104, 178) if left else (1697, 20, 1706, 178)
        strip = face.crop(gap)
        if any(max(pixel[:3])-min(pixel[:3]) > 50 for pixel in strip.getdata()):
            parser.error("Coloured rule inside track numeral clearance.")


if len(shinkiba) != 2 or split_face is None:
    parser.error("Expected two Shin-kiba faces beside car 10.")
if len(english) != 2:
    parser.error("Expected two English faces beside car 10.")

def heading_rules(label, photo, model):
    def transitions(image):
        stripe = image.crop((0, 113, 3000, 124)).resize((3000, 1), Image.Resampling.BOX)
        blue = [b-g for r, g, b in stripe.getdata()]
        for x in (140, 380, 770, 1000, 2410):
            def contrast(u):
                return abs(sum(blue[u-16:u])-sum(blue[u:u+16]))
            edge = max(range(x-35, x+36), key=contrast)
            if contrast(edge) < 32:
                parser.error(f"Missing colour transition near {x} on {label} console.")
            yield edge

    expected = list(transitions(photo))
    actual = list(transitions(model))
    error = max(abs(x-y) for x, y in zip(expected, actual))/1300
    print(f"{label} heading colour transitions {expected} model {actual} maximum error {error:.2%}")
    if error > .02:
        parser.error("Heading stripe moved by over 2% of the panel width.")


detail = Image.new("RGB", (1424, 806), "#13161b")
labels = ImageDraw.Draw(detail)
out = Image.new("RGB", (1224, 800), "#13161b")
draw = ImageDraw.Draw(out)
for i, (label, path, corners, position) in enumerate([
    ("Gate", args.gate, gate_corners, (88.43,-545.25)),
    ("Platform", args.platform, [(566,1512),(3150,1508),(3174,1820),(539,1880)], (73.42,-545.26)),
]):
    for j, title in enumerate(["SDM48-2, 2022", "Model"]):
        face, closeup = [console(*position, scale) if j else straighten(path, corners, scale) for scale in (200, 500)]
        if j == 0:
            reference = closeup
        else:
            heading_rules(label, reference, closeup)
        top = 400*i+196*j
        draw.text((12, top+6), label+"   /   "+title, fill="white")
        out.paste(face, (12, top+25))
        x, y = 12+706*i, 10+400*j
        left = 1950 if i == 0 else 1830
        labels.text((x, y), label+"   /   "+title, fill="white")
        crop = closeup.crop((left, 125, left+340, 300))
        enlarged = crop.resize((680,350))
        detail.paste(enlarged, (x, y+23))
        if j == 0:
            photographed = enlarged
        else:
            for row in range(2):
                area = (0,175*row,680,175*(row+1))
                if shin_kiba_overlap(f"{label} row {row+1}",photographed.crop(area),enlarged.crop(area)) < .80:
                    parser.error(f"{label} destination strokes differ from the September photograph.")
detail.save(args.output.with_name(args.output.stem+"-shinkiba.png"))
out.save(args.output)


def center(image, box, minimum):
    x, y, _, _ = box
    crop = image.crop(box)
    if minimum is None:
        # Reject the coloured stripe under each white heading.
        red, green, blue = crop.split()
        gray = ImageChops.darker(red, ImageChops.darker(green, blue))
        minimum = ImageStat.Stat(gray).median[0]+30
    else:
        gray = crop.convert("L")
    ink = gray.point(lambda v: 255 if v >= minimum else 0).getbbox()
    if not ink:
        parser.error("Missing text in " + str(box))
    left, top, right, bottom = ink
    return x+(left+right)/2, y+(top+bottom)/2


def clock_digits(face):
    lit = {(x, y) for y in range(93, 255) for x in range(1117, 1282)
           if (x-1196)**2+(y-175)**2 <= 69**2 and face.getpixel((x, y))[0] > 120}
    digits = []
    while lit:
        group = [lit.pop()]
        for x, y in group:
            for point in ((x+1, y), (x-1, y), (x, y+1), (x, y-1)):
                if point in lit:
                    lit.remove(point)
                    group.append(point)
        if len(group) < 48:
            continue
        xs, ys = zip(*group)
        if 14 <= max(ys)-min(ys)+1 <= 20 and 6 <= max(xs)-min(xs)+1 <= 19:
            digits.append((min(xs), min(ys), max(xs)+1, max(ys)+1))
    if len(digits) != 15:
        parser.error(f"Expected 15 separate clock digits, found {len(digits)}")
    return digits


def clock_radii(face, pivot, center, hour, minute):
    def lit(origin, angle, radius, offset=0):
        a = radians(angle)
        x = int(origin[0]+radius*sin(a)+offset*cos(a))
        y = int(origin[1]-radius*cos(a)+offset*sin(a))
        red, green, blue = face.getpixel((x,y))[:3]
        return green-blue > 56 and red > 94

    def hand(angle):
        return next((r for r in range(10,81) if not all(lit(pivot,angle,r,t) for t in (-1.5,0,1.5))),81)

    ticks = [max((r for r in range(68,82) if any(lit(center,angle,r,t) for t in range(-2,3))),default=0)
             for angle in range(0,360,6)]
    if not all(ticks):
        parser.error("Missing clock graduation.")
    return hand(hour), hand(minute), sum(ticks)/len(ticks)


def compare_clock(source, case):
    reference = clock_radii(source, (1198.5,173.5), (1197,175), -165, 166)
    rendered = clock_radii(case, (1196.5,175.5), (1196.5,175.5), -148, 24)
    for label, value, measured in zip(("hour hand", "minute hand", "mean tick radius"), rendered, reference):
        print(f"Clock {label} photo {measured:.2f} px model {value:.2f} px")
        if abs(value-measured) > .02*180:
            parser.error(f"Clock {label} differs by more than 2% of the dial width.")
    actual = clock_digits(case)
    worst = 0
    for box in sorted(clock_digits(source)):
        def distance(candidate):
            return max(abs(a-b) for a, b in zip(box, candidate))
        match = min(actual, key=distance)
        actual.remove(match)
        worst = max(worst, distance(match))
        print(f"Clock digit photo {box} model {match}")
    print(f"Maximum digit edge displacement {worst} px across 180 px dial ({worst/180:.2%})")
    if worst/180 > .02:
        parser.error("Clock numeral displacement exceeds 2% of dial width.")


destination_error = 0
for i, area in enumerate(["gate", "platform"]):
    x = 12+706*i
    photo, model = [detail.crop((x, y, x+680, y+350)) for y in (33, 433)]
    for row in range(2):
        for index, glyph in enumerate("新木場"):
            left, top = 96+index*194, 30+row*154
            box = (left, top, left+184, top+152)
            ref = center(photo, box, 200)
            actual = center(model, box, 200)
            dx, dy = [abs(a-b)/2 for a, b in zip(ref, actual)]
            print(f"{area} {glyph} row {row+1} shift {dx:.2f} x {dy:.2f} px at 500 px/m")
            destination_error = max(destination_error, dx/260, dy/145)
print(f"Maximum glyph centre shift across 260 × 145 px destination {destination_error:.2%}")
if destination_error > .02:
    parser.error("Shin-kiba lettering shifted.")

worst = 0
for i, area in enumerate(["gate", "platform"]):
    y = i*400+25
    reference, model = [out.crop((12, top, 1212, top+164)) for top in [y, y+196]]
    regions = [
        ("track 1 numeral", (0, 10, 31, 61), None),
        ("track 2 numeral", (1166, 13, 1198, 61), None),
        ("left Japanese heading", (48, 8, 304, 46), None),
        ("left English heading", (305, 12, 528, 46), None),
        ("right Japanese heading", (952, 12, 1063, 46), None),
        ("right English heading", (1065, 12, 1146, 46), None),
        ("right ticker", (693, 118, 1170, 158), 200),
        ("track 1 via", (323, 86, 510, 117), 200),
        ("ticker", (22, 118, 514, 158), 200),
    ]
    for row, top in enumerate((54, 86)):
        for name, left, right in [("track 1 time", 255 if i == 0 else 198, 318 if i == 0 else 271),
                                  ("track 2 destination", 780 if i == 0 else 735, 920 if i == 0 else 875),
                                  ("track 2 time", 922 if i == 0 else 876, 1008 if i == 0 else 950)]:
            regions.append((name+" row "+str(row+1), (left, top, right, top+31), 200))
    for label, box, minimum in regions:
        source = center(reference, box, minimum)
        rendered = center(model, box, minimum)
        dx, dy = [abs(a-b)/length for a, b, length in zip(source, rendered, [1200, 164])]
        print(f"{area} {label} centre shift x {dx:.2%}, y {dy:.2%}")
        worst = max(worst, dx, dy)
print(f"Maximum centre shift relative to console width or height {worst:.2%}")
def check_gate_guides(photo):
    guides = [s for s in signs if abs(s["size"][0]-1.9)<.001 and abs(s["size"][1]-.5)<.001
              and s["matrix"][13]<-4 and -547<s["matrix"][14]<-544]
    if len(guides)!=4 or len({s["image"] for s in guides})!=1:
        parser.error("Expected a matching ticket gate sign at each B1 landing.")
    artwork = Image.open(args.data / guides[0]["image"]).convert("L")
    source = photo.crop((2307,1558,2532,1617)).convert("L")
    if artwork.size!=(900,236):
        parser.error("Unexpected gate guide resolution.")
    model = artwork.resize(source.size, Image.Resampling.LANCZOS)
    for label, box, threshold in [("arrow",(50,8,98,52),195), ("改札",(98,6,170,34),210),
                                  ("Ticket Gate",(98,35,170,55),232)]:
        ref = source.crop(box).point(lambda v: 255 if v<threshold else 0).getbbox()
        actual = model.crop(box).point(lambda v: 255 if v<150 else 0).getbbox()
        if not ref or not actual:
            parser.error(f"Missing stair guide {label}")
        drift = max(abs(a-b)/span for a,b,span in zip(ref,actual,source.size*2))
        print(f"Stair guide {label} photo {ref} model {actual} maximum edge shift {drift:.2%}")
        if drift>.02:
            parser.error(f"Stair guide {label} moved by over 2% of the yellow face.")


def check_kawagoe(label, word, reference):
    ink = word.convert("L").point(lambda v: 255 if v>118 else 0)
    score = stroke_overlap(reference,ink)
    print(f"{label} Kawagoe vs March photograph Dice {score:.3f}")
    if score < .78:
        parser.error(f"{label} Kawagoe differs from the photographed destination.")


def check_rendered_rows(art, views, reference=None):
    template = art.crop((0,0,914,222)).resize((457,111)).convert("L")
    for label, path, size, corners in [
        ("Native", views[0], (1280,800), [(238,292),(454,325),(447,365),(222,336)]),
        ("Web", views[1], (900,600), [(89,125),(290,163),(284,201),(79,166)]),
    ]:
        frame = Image.open(path)
        if frame.size != size:
            parser.error(f"Unexpected {label} departure view dimensions")
        rows = rectify(frame, corners, 457, 111).convert("L")
        if reference is not None:
            left, top = (105,57) if label=="Native" else (110,55)
            word = rows.crop((left,top,left+reference.width,top+reference.height))
            check_kawagoe(label,word,reference)
        for row, destination, time in [(0,"Ōmiya","7:13"), (57,"Kawagoe","7:21")]:
            for text, left, right in [(destination,107,286),(time,342,455)]:
                box = (left,row,right,row+54)
                actual = rows.crop(box).point(lambda v: 255 if v > 118 else 0)
                expected = template.crop(box).point(lambda v: 255 if v > 140 else 0)
                # Allow up to two screen pixels of registration uncertainty in the oblique view.
                total = max(1,actual.histogram()[255]+expected.histogram()[255])
                dice = max(2*ImageChops.multiply(actual, expected.crop((dx,dy,dx+expected.width,dy+expected.height))).histogram()[255]/total
                           for dx in range(-4,5) for dy in range(-4,5))
                print(f"{label} projected {text} strokes Dice {dice:.3f}")
                if dice < .78:
                    parser.error(f"{label} panel {text} is obscured or differs from the exported lettering.")


def check_english_rows(source, case):
    def lit(image, row, left, right):
        top = 88+57*row
        return image.crop((left,top,right,top+54)).convert("L").point(lambda v: 255 if v >= 186 else 0)

    for row, name in enumerate(("Ōmiya", "Kawagoe")):
        destination = lit(case, row, 177, 365)
        projection = destination.getprojection()[0]
        count = sum(value and not previous for value, previous in zip(projection, [0]+projection))
        top = 88+57*row
        gap = case.crop((174,top,177,top+54)).getchannel("R")
        if gap.getextrema()[1] >= 186 or count != len(name):
            parser.error(f"{name} touches its badge or has merged or missing letters.")
        time = lit(case, row, 403, 550)
        projection = time.getprojection()[0]
        starts = [x for x, value in enumerate(projection) if value and (not x or not projection[x-1])]
        if len(starts) != 4:
            parser.error("Expected three digits and a colon on the morning display.")
        colon = time.crop((starts[1],0,starts[2],54))
        if not 14 <= sum(colon.getprojection()[1]) <= 18:
            parser.error("Unexpected LED colon on the English display.")

    photo = lit(source, 0, 177, 365)
    model = lit(case, 1, 177, 365)
    a, b = photo.getbbox(), model.getbbox()
    if not a or not b:
        parser.error("Missing Kawagoe destination.")
    ref = source.crop((177,88,362,142)).convert("L").point(lambda v: 255 if v > 220 else 0)
    ink = case.crop((177,145,362,199)).convert("L").point(lambda v: 255 if v > 165 else 0)
    overlap = stroke_overlap(ref,ink)
    print(f"Kawagoe illuminated strokes Dice {overlap:.3f}")
    if overlap < .84:
        parser.error("Kawagoe LED strokes have shifted or thinned.")
    error = max(abs(a[i]-b[i]) for i in (0,2))/(a[2]-a[0])
    print(f"Kawagoe left and right edge displacement relative to photographed word width {error:.2%}")
    if error > .02:
        parser.error("Kawagoe lettering shifted.")
    for i, letter in enumerate("Kawagoe"):
        box = (26*i+2,0,26*i+24,54)
        score = stroke_overlap(ref.crop(box),ink.crop(box))
        print(f"Kawagoe glyph {i+1} ({letter}) Dice {score:.3f}")
        if score < .81:
            parser.error(f"Kawagoe glyph {i+1} ({letter}) differs from the March photograph.")
        a, b = photo.crop(box).getbbox(), model.crop(box).getbbox()
        if not a or not b or abs(a[1]-b[1]) > 3 or abs(a[3]-b[3]) > 3:
            parser.error(f"Kawagoe glyph {i+1} ({letter}) differs by more than one LED row.")
    return ref


def compare_split_shinkiba(photo, face):
    reference = rectify(photo, [(4777,631),(5448,660),(5416,1135),(4745,1118)], 400, 272)
    model = face.resize((1040,272)).crop((0,0,400,272))
    pair = Image.new("RGB", (400,552), "#141a23")
    pair.paste(reference)
    pair.paste(model, (0,280))
    pair.save(args.output.with_name(args.output.stem+"-split-shinkiba.png"))
    for row, y in enumerate([75,132], 1):
        for glyph, x in zip("新木場", [167,240,313]):
            def bounds(image, threshold, scale):
                area = tuple(v*scale for v in (x,y,x+65,y+57))
                ink = image.crop(area).convert("L").point(lambda v: 255 if v>threshold else 0)
                box = ink.getbbox()
                if not box or box[0]==0 or box[2]==65*scale:
                    parser.error("Missing or merged character on the split Shin-kiba panel.")
                return tuple(v/scale for v in box)
            area = (x,y,x+65,y+57)
            if shin_kiba_overlap(f"Split row {row} {glyph}",reference.crop(area),model.crop(area)) < .88:
                parser.error(f"Split destination {glyph} differs from the March photograph.")
            a,b = bounds(reference,196,1),bounds(face,138,2)
            dx = abs(a[0]+a[2]-b[0]-b[2])/2
            dy = abs(a[1]+a[3]-b[1]-b[3])/2
            print(f"Split Shin-kiba row {row} {glyph} centre shift {dx:.1f} x {dy:.1f} px")
            if dx > .02*73 or dy > .02*56:
                parser.error("Shin-kiba character displaced by over 2% of the photographed pitch.")

    for views, side, native, web in [
        (args.shin_kiba, "reverse", [(199,250),(312,269),(301,316),(180,295)],
         [(114,166),(202,181),(194,218),(105,205)]),
        (args.shin_kiba_front, "front", [(729,340),(810,326),(816,368),(731,379)],
         [(503,216),(573,204.5),(578,240.5),(505,250)]),
    ]:
        if not views:
            continue
        for label, path, size, corners in [
            (f"Native {side}",views[0],(1280,800),native),
            (f"Web {side}",views[1],(900,600),web),
        ]:
            frame = Image.open(path)
            if frame.size != size:
                parser.error(f"Unexpected {label} Track 2 view dimensions")
            projected = rectify(frame,corners,198,112)
            destination = reference.crop((173,76,371,188))
            for row in range(2):
                area = (0,56*row,198,56*(row+1))
                score = shin_kiba_overlap(f"{label} row {row+1}",destination.crop(area),projected.crop(area),125)
                if score < .80:
                    parser.error(f"{label} Track 2 destination is displaced or obscured.")


def check_lights(photo, corners, edges):
    matrix = projection(corners, 3.33, .72)
    a,b,c,d,e,f,g,h = matrix

    def on_case(x,y):
        aa,bb,dd,ee = a-x*g,b-x*h,d-y*g,e-y*h
        det = aa*ee-bb*dd
        return ((x-c)*ee-(y-f)*bb)/det, ((y-f)*aa-(x-c)*dd)/det

    for side, (left,right,top,bottom) in enumerate([(290,1120,4,481), (3550,4640,1160,1411)]):
        samples = [[],[]]
        for row in range(top,bottom,10):
            bright = [x for x in range(left,right) if min(photo.getpixel((x,row)))>220]
            if not bright:
                parser.error("Missing ceiling light in car 10 photograph")
            for edge, x in zip(samples, [min(bright),max(bright)]):
                edge.append(on_case(x,row))
        offsets = []
        for edge in samples:
            u = sum(x for x,y in edge)/len(edge)
            v = sum(y for x,y in edge)/len(edge)
            slope = sum((y-v)*(x-u) for x,y in edge)/sum((y-v)**2 for x,y in edge)
            offsets.append(3.65-u-slope*(-.059-v))
        model = sorted(z for z in edges if (z>0)==(side==0))
        if len(model)!=2:
            parser.error("Missing light strip edges at car 10")
        shift = abs(sum(model)-sum(offsets))/2
        width = abs(offsets[1]-offsets[0])
        print(f"Track {side+1} strip centre offset {shift:.3f} m, projected width {width:.3f} m, mesh {model[1]-model[0]:.3f} m")
        if side == 0 and (shift > .02 or abs(model[1]-model[0]-width) > .02*width):
            parser.error("Track 1 ceiling light differs from the photographed edge")
        if side == 1 and (model[0] < -4.1 or model[1] > -3.65 or abs(model[1]-model[0]-.236)>.001):
            parser.error("Light strip displaced from the split display reference")


def check_mounts(photo, clock):
    corners = [(937,503),(3474,580),(3474,1112),(951,1072)]
    edges = set()
    crop = rectify(photo, corners, 1332, 288, above=68, below=58)
    top = crop.convert("L")
    flanges = set()
    rail = set()
    for key in world["tiles"]:
        if key.rstrip("~") != "2_-9":
            continue
        with gzip.open(args.data / (key+".bin")) as tile:
            while record := tile.read(12):
                index, count, size = struct.unpack("<3I", record)
                vertices = tile.read(count*32)
                tile.read(size*4)
                name = world["mats"][index]["name"]
                if name == "light":
                    for x,y,z,*_ in struct.iter_unpack("<8f", vertices):
                        if abs(x-178.1)<.001 and abs(y-clock[13]-.419)<.001:
                            edges.add(round(z-clock[14]+.65,4))
                if name not in ("steel", "dark"):
                    continue
                for x,y,z,*_ in struct.iter_unpack("<8f", vertices):
                    if abs(x-178.1) > .1 or not -546 < z < -542.6:
                        continue
                    level = y-clock[13]-(x-clock[12])*.005
                    u = 1200-(z-clock[14])*400
                    if name == "steel" and abs(level-.435)<.001:
                        flanges.add(round(u,1))
                    if name == "dark" and abs(level+.416)<.001:
                        rail.add(round(u,1))
    check_lights(photo, corners, edges)
    if len(rail) != 2 or len(flanges) != 18:
        parser.error(f"Unexpected split console mounts {sorted(flanges)} or lower rail ends {sorted(rail)}")
    offsets = []
    for x in [158,1180]:
        stem = [u for u in range(x-28,x+28) if top.getpixel((u,52)) < 38]
        flange = [u for u in flanges if abs(u-x)<50]
        if not stem or len(flange) != 9:
            parser.error("Missing console stem or flange")
        offsets.append(abs(min(stem)+max(stem)+1-min(flange)-max(flange))/2)
    channel = [u for u in range(1332) if top.getpixel((u,373)) < 55]
    if not channel:
        parser.error("Missing console rail in photograph")
    offsets.extend([abs(min(channel)-min(rail)),abs(max(channel)+1-max(rail))])
    print("Split ceiling mount centres and rail ends, horizontal offsets in pixels", [round(v,1) for v in offsets])
    if max(offsets) > 1332*.02:
        parser.error("Split console mounting displaced by more than 2% of the case width")
    grilles = [s for s in signs if abs(s["size"][0]-2.265)<.001 and abs(s["size"][1]-.026)<.001]
    if len(grilles)!=4 or len({s["image"] for s in grilles})!=1:
        parser.error("Expected one matching grille on each split display face")
    pixels = Image.open(args.data/grilles[0]["image"]).convert("L")
    scan = list(pixels.crop((0,10,pixels.width,11)).getdata())
    if sum(a >= 18 > b for a,b in zip(scan,scan[1:])) != 146:
        parser.error("Missing slots in upper ventilation strip")


english_reference = None

if args.split:
    image = Image.open(args.split)
    if image.size != (5472, 3648):
        parser.error("Use the original 5472 x 3648 car 10 photograph.")
    check_gate_guides(image)
    source = rectify(image, [(937,503),(3474,580),(3474,1112),(951,1072)], 1332, 288)
    case = Image.new("RGB", source.size, "#13161b")
    clock = next(m for m in clocks if m[12] > 170 and m[8] > 0)
    for part in signs:
        x, y, z = part["matrix"][12:15]
        if abs(x-clock[12]) > .001 or abs(y-clock[13]) > .001 or z < clock[14]-.001:
            continue
        width, height = [round(v*400) for v in part["size"]]
        face = Image.open(args.data / part["image"]).resize((width, height))
        case.paste(face, (round(1200-(z-clock[14])*400-width/2), round(144-height/2)))
    pair = Image.new("RGB", (1332, 584), "#13161b")
    pair.paste(source)
    pair.paste(case, (0, 296))
    pair.save(args.output.with_name(args.output.stem+"-split.png"))
    english_reference = check_english_rows(source, case)
    compare_clock(source, case)
    check_mounts(image, clock)
    compare_split_shinkiba(image, split_face)
    error = 0
    for label, box, minimum in [
        ("numeral", (5, 8, 64, 101), 215),
        ("Japanese heading", (108, 11, 615, 66), 155),
        ("English heading", (616, 23, 1063, 66), 120),
        ("first service", (66, 84, 385, 145), 210),
        ("second service", (66, 145, 385, 202), 210),
        ("first time", (400, 84, 563, 145), 210),
        ("second time", (400, 145, 563, 202), 210),
        ("clock dial", (1120, 90, 1285, 259), 110),
    ]:
        # Include the cyan service badge even when its lettering is dark.
        def measure(face):
            channel = face.getchannel("B") if label.endswith("service") else face
            return center(channel, box, minimum)
        a, b = measure(source), measure(case)
        dx, dy = [abs(u-v)/length for u, v, length in zip(a, b, case.size)]
        print(f"Split {label} centre shift x {dx:.2%}, y {dy:.2%}")
        error = max(error, dx, dy)
    print(f"Maximum split centre shift relative to case width or height {error:.2%}")
    if error > .02:
        parser.error("English panel layout shifted.")
if args.views:
    check_rendered_rows(english[0], args.views, english_reference)
if args.reverse_views:
    for label, path, size, corners in [
        ("Native reverse",args.reverse_views[0],(1280,800),[(671.5,342.5),(748,330.5),(749,352.5),(671.5,363)]),
        ("Web reverse",args.reverse_views[1],(900,600),[(483,236),(544,225.5),(545,243.5),(483,253.5)]),
    ]:
        frame = Image.open(path)
        if frame.size != size:
            parser.error(f"Unexpected {label} departure view dimensions")
        check_kawagoe(label,rectify(frame,corners,*english_reference.size),english_reference)
raise SystemExit(worst > .01)
