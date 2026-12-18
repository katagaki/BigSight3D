"""Rank registered photo patches by blurred luma error (Pillow only).

--before fixes a single local translation for both renders. Positive dx/dy
moves the render right/down towards the reference. Only common pixels enter
the aligned and overlap scores. Raw scores always cover the complete patch.
Confidence is a conservative matching heuristic, not a probability. Translation
can mix camera, geometry and material errors. Review the raw change as well.
--also-regressions OUT writes a second ranking from the same measurements.
When preview manifests are present, each requested frame must be current
and unchanged during scoring. Milestone folders need no manifest. Camera
poses from manifests or cameras.json must match when available on both sides.
The South link seam_relative field measures a separate vertical registration
along the shade seam. It never contributes to sorting or generic alignment.
"""
import argparse
from functools import lru_cache
import json
from pathlib import Path
import sys
from statistics import median
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat
from compare_views import WEST, srgb
from tower_compare import X, Y, W, H, registered

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from preview_manifest import MANIFEST, digest, validate_views

CAMERAS = {'west': 'hall-atrium-photo40', 'tower': 'tower-elevation',
           'garage': 'garage-photo', 'east': 'galleria-crossing-trusses'}


def frame_metadata(folder, cameras):
    token = validate_views(folder, cameras)
    if token is not None:
        # Bind the pose records to the same publication as the checked PNGs.
        data = json.loads((folder / MANIFEST).read_text())
        try:
            frames = {name: data['frames'][name] for name in cameras}
            if digest([data['scene'], frames]) != token:
                raise ValueError(f'Preview changed while reading camera poses in {folder}')
            return token, {name: frame['pose'] for name, frame in frames.items()}
        except (KeyError, TypeError) as exc:
            raise ValueError(f'Invalid preview camera records in {folder}') from exc
    catalog = folder / 'cameras.json'
    if not catalog.is_file():
        return None, {}
    poses = json.loads(catalog.read_text())
    if not isinstance(poses, dict):
        raise ValueError(f'Invalid camera catalog {catalog}')
    selected = {}
    for name in cameras:
        if name not in poses and not (folder / (name+'.png')).exists():
            continue  # A non-regression ranking can omit a baseline frame.
        if not isinstance(poses.get(name), dict):
            raise ValueError(f'Missing or invalid camera pose for {name} in {catalog}')
        selected[name] = digest(poses[name])
    return None, selected


def preview_tokens(args):
    cameras = [name for key, name in CAMERAS.items() if getattr(args, key)]
    metadata = {folder: frame_metadata(folder, cameras)
                for folder in (args.views, args.before) if folder is not None}
    if args.before:
        current, previous = metadata[args.views][1], metadata[args.before][1]
        for name in cameras:
            if name in current and name in previous and current[name] != previous[name]:
                raise ValueError(f'Camera pose mismatch for {name} between {args.before} and {args.views}')
    return metadata


def render_patch(image, path, rect, size):
    if image.size != size:
        raise ValueError(f"{path}: expected {size}, got {image.size}")
    return image.crop(rect)


def regions(args, decode=None):
    if decode is None:
        decode = lru_cache(maxsize=3)(srgb)
    if args.west:
        name = CAMERAS['west']
        photo = srgb(args.west).resize((1200,800), Image.Resampling.LANCZOS)
        for label, rect in WEST.items():
            yield name, label, photo.crop(rect), lambda path, roi=rect: render_patch(decode(path),path,roi,(1200,800))
    if args.tower:
        # The three crops share a single photo-to-pixel transform. Register
        # their union once, then cut each patch on integer pixel boundaries.
        boxes = [('apex',(X,Y,W,H)), ('Station recess',(585,140,110,137)),
                 ('Station apron',(591,204,98,23))]
        left = min(x for _,(x,y,w,h) in boxes)
        top = min(y for _,(x,y,w,h) in boxes)
        union = (left,top,max(x+w for _,(x,y,w,h) in boxes)-left,
                 max(y+h for _,(x,y,w,h) in boxes)-top)
        photo = registered(args.tower,True,union)
        @lru_cache(maxsize=2)
        def tower(path):
            return registered(path,rect=union)
        for label,(x,y,w,h) in boxes:
            rect = (x-left,y-top,x+w-left,y+h-top)
            yield CAMERAS['tower'], label, photo.crop(rect), lambda path, roi=rect: tower(path).crop(roi)
    if args.garage:
        photo = decode(args.garage)
        if photo.size != (1280,960):
            raise ValueError('Expected 1280 by 960 parking reference')
        # The quay camera looks up at the return. The two floor ledges
        # have different offsets relative to the centre crop used for P3.
        # Use the same fixed landmarks across revisions. Keep the ledges
        # outside the samples so their highlights cannot mask glass changes.
        for label, ref, rect in [
            ('South 4F glazing', (527,467,615,535), (526,358,614,426)),
            ('South 2F glazing', (528,590,615,609), (527,491,614,510)),
        ]:
            yield CAMERAS['garage'], label, photo.crop(ref), lambda path, roi=rect: render_patch(decode(path),path,roi,(1280,800))
        photo = photo.crop((0,80,1280,880))
        for label, rect in [('P3 corner',(710,175,1020,560)),('P3 return',(945,377,1220,571)),
                            ('P3 west opening',(759,350,872,470)),('Gallery underside',(504,569,635,608)),
                            ('P3 glass',(528,342,625,468)),('South link',(250,298,538,536))]:
            yield CAMERAS['garage'], label, photo.crop(rect), lambda path, roi=rect: render_patch(decode(path),path,roi,(1280,800))

def score(photo, render):
    if photo.size != render.size:
        raise ValueError('Mismatched registered dimensions')
    gray = [im.convert('L').filter(ImageFilter.GaussianBlur(2)) for im in (photo,render)]
    diff = ImageChops.difference(*gray)
    return round(ImageStat.Stat(diff).mean[0],2), diff

def energy(image):
    return sum(n*(i-128)**2 for i,n in enumerate(image.histogram()))


def estimate_shift(photo, render):
    """Match signed high-pass detail over a fixed inner rectangle.

    Search at half resolution, then refine in whole pixels. Reject weak,
    ambiguous and truncated peaks, including stripes with no cross features.
    """
    if photo.size != render.size:
        raise ValueError("Mismatched registered dimensions")
    w,h = photo.size
    mx,my = min(32,w//6), min(32,h//6)
    def reject(reason, peak=0.0, gap=0.0):
        return dict(dx=0, dy=0, confidence=0.0, reason=reason,
                    correlation=round(peak,3), peak_margin=round(gap,3))
    # At least one axis must allow a competing coarse peak six pixels
    # from the origin. A centred match on a 30–35 px square cannot.
    if min(mx,my)<5 or max(mx,my)<6:
        return reject("small patch")

    def matcher(scale):
        def detail(im):
            gray = im.convert('L').resize((w//scale,h//scale),Image.Resampling.BOX)
            smooth = gray.filter(ImageFilter.GaussianBlur(1.6/scale))
            return ImageChops.subtract(smooth, gray.filter(ImageFilter.GaussianBlur(8/scale)),
                                       scale=2, offset=128)
        ref, src = map(detail, (photo,render))
        x,y = mx//scale,my//scale
        r,b = ref.width-x,ref.height-y
        ref = ref.crop((x,y,r,b))
        total = energy(ref)
        minimum = 4*ref.width*ref.height
        def correlation(dx,dy):
            patch = src.crop((x-dx,y-dy,r-dx,b-dy))
            value = energy(patch)
            if min(total,value)<minimum:
                return 0.0
            # Recover the dot product from the squared difference.
            d = ImageChops.difference(ref,patch)
            squared = sum(i*i*n for i,n in enumerate(d.histogram()))
            return (total+value-squared)/(2*(total*value)**0.5)
        return correlation

    coarse = matcher(2)
    candidates = [(coarse(i,j),2*i,2*j) for i in range(-(mx//2),mx//2+1)
                  for j in range(-(my//2),my//2+1)]
    peak,x,y = max(candidates)
    runner = max(v for v,i,j in candidates if max(abs(x-i),abs(y-j))>=6)
    gap = peak-runner
    if peak<0.38:
        return reject("weak detail", peak, gap)
    if gap<0.055:
        return reject("ambiguous", peak, gap)
    fine = matcher(1)
    best,dx,dy = max((fine(i,j),i,j) for i in range(x-2,x+3) for j in range(y-2,y+3)
                     if abs(i)<=mx and abs(j)<=my)
    if abs(dx)>=mx-1 or abs(dy)>=my-1:
        return reject("search limit", best, gap)
    if best<0.38 or ((dx or dy) and best-fine(0,0)<0.03):
        return reject("weak improvement", best, gap)
    return dict(dx=dx, dy=dy, confidence=round(min(best,gap/0.18),3),
                reason="matched", correlation=round(best,3), peak_margin=round(gap,3))


def evaluate(photo, image, previous=None):
    """Never fit the new render independently when comparing revisions."""
    fit = estimate_shift(photo, previous if previous is not None else image)
    fit["source"] = "previous" if previous is not None else "current"
    dx,dy = fit['dx'],fit['dy']
    w,h = photo.size
    roi = (max(0,dx),max(0,dy),min(w,w+dx),min(h,h+dy))
    src = tuple(v-shift for v,shift in zip(roi,(dx,dy,dx,dy)))
    def metrics(render):
        raw, diff = score(photo,render)
        if dx == dy == 0:
            return raw, raw, raw, diff
        gray = [im.convert('L').filter(ImageFilter.GaussianBlur(2)) for im in (photo,render)]
        aligned = ImageChops.difference(gray[0].crop(roi),gray[1].crop(src))
        overlap = round(ImageStat.Stat(diff.crop(roi)).mean[0],2)
        return raw, overlap, round(ImageStat.Stat(aligned).mean[0],2), diff
    raw,overlap,aligned,diff = metrics(image)
    row = dict(mean_absolute_luma_error=raw, overlap_error=overlap, aligned_error=aligned,
               alignment=fit, overlap_fraction=round((w-abs(dx))*(h-abs(dy))/(w*h),3))
    if previous is not None:
        old,base,prior,_ = metrics(previous)
        row.update(previous=old, change=round(raw-old,2), previous_overlap_error=base,
                   previous_aligned_error=prior, aligned_change=round(aligned-prior,2))
    return row,diff


def east_samples(image, dx=0, dy=0):
    """Keep the same reference coordinates for every crop and roof ray."""
    from crossing_compare import REGIONS
    from lane_compare import CENTRES
    from roof_compare import RADII, trace
    boxes = dict(REGIONS)
    for i,(x,y) in enumerate(CENTRES):
        boxes[f"Walkway glass {i+1}"] = (x-12,y-5,x+12,y+5)
    for label,(l,t,r,b) in boxes.items():
        if l-dx<0 or t-dy<0 or r-dx>image.width or b-dy>image.height:
            raise ValueError(f"East alignment outside image for {label}")
    aligned = image.crop((-dx,-dy,image.width-dx,image.height-dy))
    samples = {label: aligned.crop(rect) for label,rect in boxes.items()}
    # Straighten the same two slope bands as roof_compare on each side.
    # Keep left-to-right display order and apply the ranking blur after
    # sampling. The standalone roof report uses unblurred ray values.
    for side,sign in (("North",-1),("South",1)):
        lines = trace(aligned,sign)
        for band,lo,hi in (("skylight",94,112),("fascia",74,92)):
            strip = Image.new("L",(len(RADII),hi-lo+1))
            strip.putdata([v for s in range(hi,lo-1,-1) for v in lines[s][::sign]])
            samples[f"{side} {band}"] = strip
    return samples


def east_regions(args):
    """Use the same sign registration for the entire aisle, including glass and roof."""
    from crossing_compare import anchors, load, measure
    name = CAMERAS['east']
    reference = load(args.east, photo=True)
    current = load(args.views)
    path = args.before/(name+".png") if args.before else None
    previous = load(path) if path and path.is_file() else None
    if previous is None and (args.rank_by == "regression" or getattr(args,"also_regressions",None)):
        raise ValueError("Missing East baseline")
    fit = measure(reference, anchors(reference), previous if previous is not None else current)
    dx,dy = fit["translation"]
    residual = max(fit["residual_px"].values())
    if residual > 5:
        dx,dy = 0,0
    alignment = dict(dx=dx, dy=dy, source="previous" if previous is not None else "current",
                     reason="East signs" if residual <= 5 else "East signs disagree",
                     residual_px=fit["residual_px"], confidence="n/a")
    fixed = east_samples(current)
    shifted = east_samples(current,dx,dy)
    if previous is not None:
        baseline = east_samples(previous)
        prior_shifted = east_samples(previous,dx,dy)
    for label,photo in east_samples(reference).items():
        raw,diff = score(photo,fixed[label])
        aligned,_ = score(photo,shifted[label])
        row = dict(view=name,region=label,mean_absolute_luma_error=raw,
                   overlap_error=raw,aligned_error=aligned,alignment=alignment,overlap_fraction=1.0)
        if previous is not None:
            old,_ = score(photo,baseline[label])
            prior,_ = score(photo,prior_shifted[label])
            row.update(previous=old,previous_overlap_error=old,previous_aligned_error=prior,
                       change=round(raw-old,2),aligned_change=round(aligned-prior,2))
        yield row,photo,fixed[label],diff


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ['tower','west','garage','east','before','views','out']:
        parser.add_argument('--'+key, type=Path, required=key in ('views','out'))
    parser.add_argument('--rank-by', choices=('raw','aligned','regression'), default='raw',
                        help='Sort by full error, aligned error, or increase in aligned error')
    parser.add_argument('--also-regressions',type=Path,metavar='OUT',
                        help='Write the regression-sorted JSON and sheet to a separate directory')
    args = parser.parse_args()
    regressions = args.rank_by == 'regression' or args.also_regressions is not None
    if regressions and not args.before:
        parser.error('Regression ranking requires --before')
    if args.also_regressions and args.out.resolve()==args.also_regressions.resolve():
        parser.error('--also-regressions requires a different directory from --out')
    try:
        tokens = preview_tokens(args)
        results = collect_results(args, regressions)
        if preview_tokens(args) != tokens:
            parser.error('Preview changed during scoring. Run ranking again.')
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    if not results:
        parser.error('Supply a reference using --tower, --west, --east or --garage')
    print(write_report(results,args.out,args.rank_by))
    if args.also_regressions:
        write_report(results,args.also_regressions,'regression')


def seam_relative(reference, current, previous=None):
    """Freeze one vertical offset for the full South link patch, including its margins."""
    from shade_compare import SPANS, link_errors, seam_profile
    source = previous if previous is not None else current
    result = dict(source='previous' if previous is not None else 'current')
    try:
        photo = seam_profile(reference, True)[0]
        render = seam_profile(source, False)[0]
    except ValueError as exc:
        return dict(result, reason=str(exc))
    # Require at least 75% shared edge support on each side of the joint.
    offsets = [[photo[x]-render[x] for x in range(a,b) if x in photo and x in render]
               for a,b in SPANS]
    result['support'] = [len(span) for span in offsets]
    if any(4*len(span)<3*(b-a) for span,(a,b) in zip(offsets, SPANS)):
        return dict(result, reason='weak seam support')
    shifts = [median(span) for span in offsets]
    result['span_dy'] = shifts
    if max(shifts)-min(shifts)>2:
        return dict(result, reason='seam spans disagree')
    dy = round(median(d for span in offsets for d in span))
    error = round(link_errors(reference,current,dy)[1],2)
    result.update(reason='matched', dx=0, dy=dy, error=error)
    if previous is not None:
        old = round(link_errors(reference,previous,dy)[1],2)
        result.update(previous=old, change=round(error-old,2))
    return result


def collect_results(args, regressions):
    # Retain the full reference and two renders for seam-relative scoring.
    decode = lru_cache(maxsize=3)(srgb)
    results = []
    for name,label,photo,crop in regions(args, decode):
        filename = name+'.png'
        image = crop(args.views/filename)
        baseline = args.before/filename if args.before else None
        old = crop(baseline) if baseline and baseline.is_file() else None
        if old is None and regressions:
            raise ValueError(f'Missing baseline render {baseline}')
        row,diff = evaluate(photo,image,old)
        row.update(view=name,region=label)
        if label == 'South link':
            reference = decode(args.garage).crop((0,80,1280,880)).convert('L')
            current = decode(args.views/filename).convert('L')
            previous = decode(baseline).convert('L') if old is not None else None
            row['seam_relative'] = seam_relative(reference,current,previous)
        results.append((row,photo,image,diff))
    if args.east:
        results.extend(east_regions(args))
    return results


def write_report(results,out,rank_by):
    key = {'raw':'mean_absolute_luma_error','aligned':'aligned_error','regression':'aligned_change'}[rank_by]
    # Stable ties must retain original region order in both reports.
    results = sorted(results,key=lambda item:item[0][key],reverse=True)
    sheet = Image.new('RGB',(1050,34+182*len(results)),'#12181e')
    draw = ImageDraw.Draw(sheet)
    draw.text((10,9),'Reference                                                 Render                                                     Raw absolute difference')
    for index,(row,*images) in enumerate(results):
        y = 34+182*index
        fit = row['alignment']
        draw.text((10,y),f"{index+1}. {row['view']} / {row['region']}    "
                  f"Raw {row['mean_absolute_luma_error']} ({row.get('change','n/a')})    "
                  f"Aligned {row['aligned_error']} ({row.get('aligned_change','n/a')})    "
                  f"Shift ({fit['dx']}, {fit['dy']}) px    Confidence {fit['confidence']}   {fit['reason']}")
        for column,image in enumerate(images):
            ratio = min(332/image.width,148/image.height)
            small = image.resize((round(image.width*ratio),round(image.height*ratio)),Image.Resampling.LANCZOS)
            sheet.paste(small,(column*350+(350-small.width)//2,y+22))
    out.mkdir(parents=True,exist_ok=True)
    sheet.save(out/'photo-review.png')
    text = json.dumps([result[0] for result in results],indent=2)
    (out/'photo-ranking.json').write_text(text+'\n')
    return text

if __name__=='__main__':
    main()
