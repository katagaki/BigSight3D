"""Run with python3 -B -m unittest discover -s BigSight/Checks/Registration."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

import shadow_compare as shadow


class ShadowCompareTests(unittest.TestCase):
    def test_sample_footprint_and_inclusive_range(self):
        image = Image.new('L', (20, 20), 0)
        image.paste(70, (7, 8, 14, 13))
        self.assertEqual(shadow.profile(image, 10, 9, 11), {9: 60, 10: 70, 11: 60})
        self.assertEqual(shadow.profile(image, 11, 10, 10), {10: 56})

    def test_first_descending_crossing(self):
        # Ignore a rising edge, then interpolate the first of two falls.
        strip = {10: 140, 11: 160, 12: 140, 13: 180, 14: 130}
        self.assertEqual(shadow.contour(strip), 11.25)
        self.assertEqual(shadow.contour({7: 155, 8: 155, 9: 154}), 8)

    def test_no_crossing(self):
        for values in [(130, 140), (170, 160), (130, 180), (155, 155)]:
            with self.subTest(values=values):
                self.assertIsNone(shadow.contour(dict(enumerate(values))))

    def test_wrong_photo_aspect_or_render_size(self):
        valid = Image.new('RGB', shadow.SIZE)
        wrong = Image.new('RGB', (1280, 800))
        for index in range(3):
            images = [valid, valid, valid]
            images[index] = wrong
            with self.subTest(index=index), patch.object(shadow, 'srgb', side_effect=images):
                with self.assertRaisesRegex(ValueError, '3:2' if index == 0 else '1200 x 800'):
                    shadow.compare(Path('photo'), Path('before'), Path('after'))

    def test_cli_signed_shift_absolute_error_and_partial_coverage(self):
        def frame(first, second):
            image = Image.new('L', shadow.SIZE, 210)
            for y, crossing in [(610, first), (618, second)]:
                if crossing is not None:
                    # Linear ramps retain the exact crossing after averaging.
                    for x in range(1000, 1090):
                        image.paste(155 + crossing - x, (x, y-2, x+1, y+3))
            return image

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            photo, before, after = root/'photo.png', root/'before', root/'after'
            before.mkdir()
            after.mkdir()
            frame(1030, 1050).save(photo)
            frame(1039, 1047).save(before/shadow.FRAME)
            frame(1030, None).save(after/shadow.FRAME)
            report = subprocess.check_output(
                [sys.executable, '-B', shadow.__file__, photo, before, after], text=True)
        self.assertIn('dx +9.00 px', report)
        self.assertIn('dx -3.00 px', report)
        self.assertRegex(report, r'before\s+sample luma MAE 6\.00\s+contour MAE 6\.00 px')
        self.assertIn('crossing not crossed', report)
        self.assertIn('contour MAE incomplete', report)


if __name__ == '__main__':
    unittest.main()
