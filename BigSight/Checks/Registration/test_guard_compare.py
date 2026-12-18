"""Regression checks for the fixed photo 40 escalator sampling windows."""
from contextlib import redirect_stderr
from io import StringIO
from math import sqrt
import unittest
from unittest.mock import patch

from PIL import Image

import guard_compare as guard


class GuardProjectionTests(unittest.TestCase):
    def test_reference_column_and_exclusive_skirt(self):
        # At u=1000 the far handrail, near handrail and skirt project to
        # y=409.18, 451.25 and 470.44 respectively in the calibrated view.
        self.assertEqual(list(guard.strip(1000, 1001)),
                         [(1000, y) for y in range(409, 470)])
        self.assertEqual(list(guard.strip(1000, 1001, near=True)),
                         [(1000, y) for y in range(454, 469)])

    def test_fixed_sample_counts(self):
        counts = [len(list(guard.strip(a, b))) for a, b in guard.SPANS]
        self.assertEqual(counts, [4038, 5712, 6953])
        self.assertEqual(len(list(guard.strip(990, 1110, near=True))), 1800)

    def test_wrong_render_size_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'After expected'):
            guard.compare([('Before', Image.new('RGB', guard.SIZE)),
                           ('After', Image.new('RGB', (1280, 800)))])

    def test_wrong_photo_aspect_is_rejected_before_loading_renders(self):
        errors = StringIO()
        with patch('sys.argv', ['guard_compare.py', 'photo', 'before', 'after']), \
                patch.object(guard, 'srgb', return_value=Image.new('RGB', (40, 30))) as read, \
                redirect_stderr(errors), self.assertRaises(SystemExit) as result:
            guard.main()
        self.assertEqual(result.exception.code, 2)
        self.assertIn('3:2', errors.getvalue())
        read.assert_called_once()


class GuardContrastTests(unittest.TestCase):
    def test_population_deviation_percentiles_and_strict_thresholds(self):
        image = Image.new('RGB', (10, 1))
        image.putdata([(v, v, v) for v in [191, 60, 190, 59] + [125]*6])
        y, sd, p10, p90, dark, bright, *_ = guard.measure(image, [(i, 0) for i in range(10)])
        self.assertAlmostEqual(y, 125)
        self.assertAlmostEqual(sd, sqrt(2*(65**2 + 66**2)/10))
        self.assertAlmostEqual(p10, 60)
        self.assertAlmostEqual(p90, 191)
        self.assertEqual((dark, bright), (10, 10))

    def test_encoded_color_weights_and_sample_selection(self):
        image = Image.new('RGB', (3, 2), 'white')
        image.putpixel((2, 1), (40, 80, 160))
        y, sd, _, _, _, _, r, g, b = guard.measure(image, [(2, 1)])
        self.assertAlmostEqual(y, 77.16)
        self.assertEqual(sd, 0)
        self.assertEqual((r, g, b), (40, 80, 160))


if __name__ == '__main__':
    unittest.main()
