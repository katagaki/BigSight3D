"""Run with python3 -B -m unittest discover -s BigSight/Checks/Registration."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import unittest
from unittest.mock import patch

from PIL import Image

import wedge_compare as wedge


def caps(photo=False):
    image = Image.new('L', (1280, 960 if photo else 800), 30)
    # First dark pixel on each straight edge. Photo rows include the
    # 80-pixel border removed during registration.
    bands = [(454, 495, 520), (515, 552, 500)] if photo else [(349, 392, 500), (408, 453, 480)]
    for start, stop, x in bands:
        image.paste(210, (0, start, x, stop))
    return image


class WedgeCompareTests(unittest.TestCase):
    def test_masks_keep_clear_of_bevel_and_rails(self):
        for photo, frames in [
            (True, [('upper', 520, 385, 410, 5), ('lower', 500, 448, 469, 12)]),
            (False, [('upper', 500, 360, 385, 5), ('lower', 480, 424, 445, 12)]),
        ]:
            image = caps(photo).crop((0, 80, 1280, 880)) if photo else caps()
            for tier, x, top, bottom, width in frames:
                with self.subTest(photo=photo, tier=tier):
                    samples, (hits, rows) = wedge.mask(image, tier, photo)
                    self.assertEqual(hits, rows)
                    self.assertEqual(len(samples), width*(bottom-top))
                    self.assertEqual(set(samples), {(u, y) for y in range(top, bottom)
                                                    for u in range(x+2, x+2+width)})

    def test_pixels_follow_inclined_cap(self):
        image = Image.new('L', (1280, 800), 30)
        for y in range(349, 392):
            image.paste(210, (0, y, 500+370-y, y+1))
        samples, _ = wedge.mask(image, 'upper')
        self.assertEqual(samples[0], (512, 360))
        self.assertEqual(samples[-1], (492, 384))

    def test_after_uses_before_mask_even_without_a_detectable_edge(self):
        after = Image.new('L', (1280, 800), 40)
        after.paste(60, (502, 360, 507, 385))
        after.paste(20, (482, 424, 494, 445))
        output = StringIO()
        with patch.object(wedge, 'srgb', side_effect=[caps(True), caps(), after]), redirect_stdout(output):
            wedge.compare(Path('photo'), Path('before'), Path('after'))
        changes = [line.split() for line in output.getvalue().splitlines() if line.startswith('after')]
        self.assertEqual(changes, [['after', '60.00', '0.00', '+30.00', '+0.00'],
                                   ['after', '20.00', '0.00', '-10.00', '+0.00']])

    def test_retraced_after_follows_new_rake_alongside_fixed_mask(self):
        after = Image.new('L', (1280, 800), 40)
        for start, stop, x in [(349, 392, 532), (408, 453, 516)]:
            for y in range(start, stop):
                after.paste(210, (0, y, x-(y-start)//2, y+1))
        output = StringIO()
        with patch.object(wedge, 'srgb', side_effect=[caps(True), caps(), after]), redirect_stdout(output):
            wedge.compare(Path('photo'), Path('before'), Path('after'), retrace_after=True)
        changes = [line.split() for line in output.getvalue().splitlines()
                   if line.startswith(('after', 'retraced'))]
        self.assertEqual(changes, [['after', '210.00', '0.00', '+180.00', '+0.00'],
                                   ['retraced', '40.00', '0.00', '+10.00', '+0.00']]*2)
        self.assertIn('After cap inliers 43/43', output.getvalue())
        self.assertIn('After cap inliers 45/45', output.getvalue())

    def test_population_contrast(self):
        image = Image.new('L', (3, 1), 0)
        image.putpixel((2, 0), 80)
        self.assertEqual(wedge.measure(image, [(0, 0), (2, 0)]), (40, 40))

    def test_wrong_photo_or_render_dimensions(self):
        for index in range(3):
            images = [caps(True), caps(), caps()]
            images[index] = Image.new('L', (1280, 800 if index == 0 else 960))
            with self.subTest(index=index), patch.object(wedge, 'srgb', side_effect=images):
                with self.assertRaisesRegex(ValueError, '1280 x 960' if index == 0 else '1280 x 800'):
                    wedge.compare(Path('photo'), Path('before'), Path('after'))


if __name__ == '__main__':
    unittest.main()
