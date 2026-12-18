"""Rank local photographic differences. High values warrant inspection, not automatic edits."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat
from compare_views import WEST, srgb
from tower_compare import registered

def regions(args):
    if args.west:
        name = 'hall-atrium-photo40'
        photo = srgb(args.west).resize((1200,800), Image.Resampling.LANCZOS)
        for label, rect in WEST.items():
            yield name, label, photo.crop(rect), lambda path, roi=rect: srgb(path).crop(roi)
    if args.tower:
        yield 'tower-elevation', 'apex', registered(args.tower, True), registered
        for label, box in [('Station recess',(585,140,110,137)),('Station apron',(591,204,98,23))]:
            yield 'tower-elevation', label, registered(args.tower, True, box), lambda path, roi=box: registered(path,rect=roi)
    if args.garage:
        photo = srgb(args.garage)
        if photo.size != (1280,960):
            raise ValueError('Expected 1280 by 960 parking reference')
        for label, rect in [('P3 corner',(710,175,1020,560)),('P3 return',(945,377,1220,571)),
                            ('P3 west opening',(759,350,872,470)),('Gallery underside',(504,569,635,608)),
                            ('P3 glass',(528,342,625,468)),('South link',(250,298,538,536))]:
            yield 'garage-photo', label, photo.crop((0,80,1280,880)).crop(rect), lambda path, roi=rect: srgb(path).crop(roi)

def score(photo, render):
    if photo.size != render.size:
        raise ValueError('Mismatched registered dimensions')
    gray = [im.convert('L').filter(ImageFilter.GaussianBlur(2)) for im in (photo,render)]
    diff = ImageChops.difference(*gray)
    return round(ImageStat.Stat(diff).mean[0],2), diff

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ['tower','west','garage','before','views','out']:
        parser.add_argument('--'+key, type=Path, required=key in ('views','out'))
    args = parser.parse_args()
    results = []
    for name,label,photo,crop in regions(args):
        filename = name+'.png'
        image = crop(args.views/filename)
        error, diff = score(photo,image)
        row = dict(view=name,region=label,mean_absolute_luma_error=error)
        if args.before and (args.before/filename).exists():
            old,_ = score(photo,crop(args.before/filename))
            row.update(previous=old,change=round(error-old,2))
        results.append((row,photo,image,diff))
    if not results:
        parser.error('Supply a reference using --tower, --west or --garage')
    results.sort(key=lambda item:item[0]['mean_absolute_luma_error'],reverse=True)
    sheet = Image.new('RGB',(1050,34+182*len(results)),'#12181e')
    draw = ImageDraw.Draw(sheet)
    draw.text((10,9),'Reference                                                 Render                                                     Absolute difference')
    for index,(row,*images) in enumerate(results):
        y = 34+182*index
        draw.text((10,y),f"{index+1}. {row['view']} / {row['region']}    Mean error {row['mean_absolute_luma_error']}    Change {row.get('change','n/a')}")
        for column,image in enumerate(images):
            ratio = min(332/image.width,148/image.height)
            small = image.resize((round(image.width*ratio),round(image.height*ratio)),Image.Resampling.LANCZOS)
            sheet.paste(small,(column*350+(350-small.width)//2,y+22))
    args.out.mkdir(parents=True,exist_ok=True)
    sheet.save(args.out/'photo-review.png')
    text = json.dumps([result[0] for result in results],indent=2)
    (args.out/'photo-ranking.json').write_text(text+'\n')
    print(text)

if __name__=='__main__':
    main()
