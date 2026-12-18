"""Checks for the two East 1 vent regions and their shared registration."""
import unittest
from unittest.mock import patch

from PIL import Image

import header_compare as header


def scene(dx, dy, extension):
    image = Image.new('L', (632, 447), 120)
    columns = header.XS + (list(range(602, 626)) if extension else [])
    for x in columns:
        for t in range(-2, 3):
            image.putpixel((x-dx, header.centre(x)+t-dy), 20)
    return image


class HeaderComparisonTests(unittest.TestCase):
    def test_extension_is_independent_and_uses_original_sign_shift(self):
        photo = scene(0, 0, True)
        before = scene(-3, 2, False)
        current = scene(-3, 2, True)
        # The current signs differ by one pixel, within tolerance. Refitting
        # them would displace the louvre in both measurement regions.
        points = {id(photo): (200, 200), id(before): (203, 198), id(current): (203, 199)}
        with patch.object(header, 'anchors', side_effect=lambda im: {'east': points[id(im)]}):
            report = header.compare(photo, before, current)
        self.assertEqual(report['shift_px'], (-3, 2))
        self.assertEqual(report['n_columns'], 51)
        self.assertEqual(report['before'], report['current'])
        self.assertEqual(report['current']['louvre']['mae'], 0)
        ext = report['extension']
        self.assertEqual(ext['n_columns'], 24)
        self.assertEqual(ext['before']['visible_columns'], 0)
        self.assertEqual(ext['current']['visible_columns'], 24)
        self.assertEqual(ext['mae_delta_current_minus_before']['louvre'], -100)

    def test_crop_edge_is_checked_after_alignment(self):
        image = scene(0, 0, True)
        with self.assertRaisesRegex(ValueError, 'outside the render'):
            header.measure(image, (-7, 0), image, range(602, 626))


if __name__ == '__main__':
    unittest.main()
