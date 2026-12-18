"""Run with python3 -B -m unittest discover -s BigSight/Checks/Registration."""
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch
import json
import random
import unittest

from PIL import Image, ImageDraw

from rank_views import east_regions, estimate_shift, evaluate, main, regions, score, seam_relative
from preview_manifest import publish


class RankingManifestTests(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.views, self.before = self.root/'views', self.root/'before'
        self.out = self.root/'report'
        self.photo = self.root/'photo.png'
        Image.new('RGB', (1280,960)).save(self.photo)
        for folder in (self.views, self.before):
            folder.mkdir()
            Image.new('RGB', (1280,800)).save(folder/'garage-photo.png')

    def publish_frame(self, folder, name='garage-photo', scene='1', x=0):
        with TemporaryDirectory(dir=self.root) as temp:
            stage = Path(temp)
            Image.new('RGB', (1280,800)).save(stage/(name+'.png'))
            publish(folder, stage, [name], scene*64, {name: {'x': x}})

    def rank(self):
        argv = ['rank_views.py', '--garage', str(self.photo), '--views', str(self.views),
                '--before', str(self.before), '--out', str(self.out)]
        with patch('sys.argv', argv), redirect_stdout(StringIO()):
            main()

    def test_milestone_and_requested_preview_subset(self):
        self.publish_frame(self.views)
        self.rank()
        self.assertTrue((self.out/'photo-ranking.json').is_file())

    def test_matching_preview_and_milestone_pose_ignore_unrequested_cameras(self):
        self.publish_frame(self.views)
        (self.before/'cameras.json').write_text(json.dumps({
            'garage-photo': {'x': 0}, 'tower-elevation': {'x': 99}}))
        self.rank()
        self.assertTrue((self.out/'photo-ranking.json').is_file())

    def test_pose_drift_rejected_for_milestones_mixed_and_previews(self):
        for folder, x in [(self.before, 0), (self.views, 1)]:
            (folder/'cameras.json').write_text(json.dumps({'garage-photo': {'x': x}}))
        for kind in ('milestones', 'mixed', 'previews'):
            if kind == 'mixed':
                self.publish_frame(self.views, x=1)
                (self.views/'cameras.json').unlink()
            elif kind == 'previews':
                self.publish_frame(self.before, x=0)
                (self.before/'cameras.json').unlink()
            errors = StringIO()
            with self.subTest(kind=kind), redirect_stderr(errors), self.assertRaises(SystemExit):
                self.rank()
            self.assertIn('Camera pose mismatch for garage-photo', errors.getvalue())
            self.assertFalse(self.out.exists())

    def test_milestone_pose_change_during_scoring(self):
        path = self.before/'cameras.json'
        path.write_text('{"garage-photo":{"x":0}}')
        def change_baseline(*args):
            path.write_text('{"garage-photo":{"x":1}}')
            return [object()]
        errors = StringIO()
        with patch('rank_views.collect_results', side_effect=change_baseline), redirect_stderr(errors):
            with self.assertRaises(SystemExit):
                self.rank()
        self.assertIn('Preview changed during scoring', errors.getvalue())
        self.assertFalse(self.out.exists())

    def test_unlisted_png_rejected_on_either_side_before_scoring(self):
        for folder in (self.views, self.before):
            with self.subTest(folder=folder), patch('rank_views.collect_results') as score_frames:
                self.publish_frame(folder, 'tower-elevation')
                self.assertTrue((folder/'garage-photo.png').exists())
                errors = StringIO()
                with redirect_stderr(errors), self.assertRaises(SystemExit) as exc:
                    self.rank()
                self.assertEqual(exc.exception.code, 2)
                self.assertIn(f'Stale or missing preview camera garage-photo in {folder}', errors.getvalue())
                score_frames.assert_not_called()
                self.assertFalse(self.out.exists())
                self.publish_frame(folder)

    def test_republishing_during_ranking_blocks_output(self):
        self.publish_frame(self.before)
        def change_baseline(*args):
            self.publish_frame(self.before, scene='2')
            return [object()]
        errors = StringIO()
        with patch('rank_views.collect_results', side_effect=change_baseline), redirect_stderr(errors):
            with self.assertRaises(SystemExit):
                self.rank()
        self.assertIn('Preview changed during scoring', errors.getvalue())
        self.assertFalse(self.out.exists())


def pattern(seed=1):
    rng = random.Random(seed)
    image = Image.new('L', (164, 146), 48)
    draw = ImageDraw.Draw(image)
    for _ in range(70):
        x, y = rng.randrange(15, 135), rng.randrange(15, 115)
        draw.rectangle((x, y, x+rng.randrange(5, 14), y+rng.randrange(5, 14)), rng.randrange(70, 210))
    return image


def move(image, x, y):
    shifted = Image.new('L', image.size, 48)
    shifted.paste(image, (x, y))
    return shifted


class SeamRelativeTests(unittest.TestCase):
    def seam(self, offset):
        image = Image.new('L', (1280,800), 20)
        draw = ImageDraw.Draw(image)
        for x in range(1280):
            y = round(392+(510-x)*0.28)+offset
            draw.line((x,0,x,y),fill=230)
        return image

    def test_only_baseline_sets_full_crop_shift(self):
        photo, old, new = self.seam(24), self.seam(0), self.seam(5)
        fixed = seam_relative(photo,new,old)
        self.assertEqual((fixed['dx'],fixed['dy'],fixed['previous']), (0,24,0))
        self.assertGreater(fixed['change'], 0)
        self.assertEqual(fixed['change'], fixed['error'])
        self.assertEqual(seam_relative(photo,new)['dy'],19)

    def test_each_span_requires_support_and_agreement(self):
        photo = {x:416 for x in range(261,485)}
        for start,shift,reason in [(440,24,'weak seam support'),(410,27,'seam spans disagree')]:
            render = {x:392 for x in range(261,342)}
            render.update({x:416-shift for x in range(start,485)})
            with self.subTest(reason=reason), patch('shade_compare.seam_profile',
                                                   side_effect=[(photo,[]),(render,[])]):
                result = seam_relative(None,None)
                self.assertEqual(result['reason'],reason)
                self.assertNotIn('error',result)


class RankingTests(unittest.TestCase):
    def test_south_glazing_uses_independent_floor_offsets(self):
        photo = Image.new('L', (1280,960))
        render = Image.new('L', (1280,800))
        for ref, current, value in [((527,467),(526,358),90), ((528,590),(527,491),170)]:
            photo.putpixel(ref,value)
            render.putpixel(current,value)
        args = SimpleNamespace(west=None, tower=None, garage='photo')
        with patch('rank_views.srgb', side_effect={'photo':photo,'render':render}.__getitem__):
            samples = {label:(ref,crop) for _,label,ref,crop in regions(args)}
            for label,size,value in [('South 4F glazing',(88,68),90), ('South 2F glazing',(87,19),170)]:
                ref,crop = samples[label]
                self.assertEqual(ref.size,size)
                self.assertEqual(ref.getpixel((0,0)),value)
                self.assertEqual(crop('render'),ref)

    def test_shift_direction_with_brightness_offset(self):
        photo = pattern()
        image = move(photo, 7, -5).point(lambda n: n+24)
        row, _ = evaluate(photo, image)
        fit = row['alignment']
        self.assertEqual((fit['dx'], fit['dy']), (-7, 5))
        self.assertGreater(fit['confidence'], 0.5)
        self.assertAlmostEqual(row['aligned_error'], 24, delta=0.1)
        self.assertGreater(row['overlap_error'], row['aligned_error'])
        self.assertEqual(row['mean_absolute_luma_error'], score(photo, image)[0])

    def test_freeze_baseline_alignment(self):
        photo = pattern()
        previous = move(photo, -5, 3)
        image = move(photo, 2, 3)
        row, _ = evaluate(photo, image, previous)
        self.assertEqual(row['alignment']['source'], 'previous')
        self.assertEqual(row['alignment']['dx'], 5)
        self.assertLess(row['previous_aligned_error'], 0.1)
        self.assertGreater(row['aligned_change'], 10)
        self.assertLess(row['change'], 0)  # Raw error improved despite new displacement.

    def test_identity_and_no_change(self):
        photo = pattern()
        row, _ = evaluate(photo, photo, photo)
        self.assertEqual(row['alignment']['reason'], 'matched')
        self.assertEqual(row['overlap_fraction'], 1)
        self.assertEqual(row['aligned_change'], 0)
        self.assertEqual(row['change'], 0)

    def test_reject_uncertain_or_clipped_shift(self):
        photo = pattern()
        stripes = Image.new('L', photo.size, 0)
        for i in range(0, stripes.width, 12):
            ImageDraw.Draw(stripes).rectangle((i,0,i+4,145),fill=220)
        for ref, image in [(photo, Image.new('L', photo.size, 99)), (photo, pattern(98)),
                           (stripes, move(stripes, 5, 0)), (photo, move(photo, 27, 0)),
                           (photo.crop((0,0,40,20)), photo.crop((3,0,43,20)))]:
            with self.subTest(size=ref.size):
                row, _ = evaluate(ref, image)
                self.assertEqual(row['alignment']['confidence'], 0)
                self.assertEqual(row['mean_absolute_luma_error'], row['aligned_error'])
                self.assertEqual(row['overlap_fraction'], 1)

    def test_east_alignment_is_fixed_across_edits(self):
        photo = Image.new("L", (632,447), 10)
        ImageDraw.Draw(photo).rectangle((223,192,251,199), 200)
        baseline = move(photo,0,-2)
        args = SimpleNamespace(east="photo", views="views", before=Path("old"), rank_by="regression")
        fit = dict(translation=(0,2), residual_px={"East 4": 4, "East 2": 3})
        with patch("crossing_compare.load",side_effect=[photo,photo,baseline]), \
             patch("crossing_compare.anchors",return_value={}), \
             patch("crossing_compare.measure",return_value=fit) as measure, \
             patch.object(Path,"is_file",return_value=True):
            rows = {r["region"]:r for r,*_ in east_regions(args)}
        self.assertIs(measure.call_args.args[-1],baseline)
        self.assertEqual(len(rows),20)
        self.assertEqual(rows["East 4"]["previous_aligned_error"],0)
        self.assertGreater(rows["East 4"]["aligned_change"],0)
        self.assertEqual(rows["Walkway glass 1"]["alignment"]["dy"],2)

    def test_mismatched_dimensions(self):
        with self.assertRaises(ValueError):
            estimate_shift(pattern(), Image.new('L',(30,50)))


if __name__ == '__main__':
    unittest.main()
