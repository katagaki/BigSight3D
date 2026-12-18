"""Synthetic checks of South ribbon colour and mullion sampling."""
import unittest

from PIL import Image

from ribbon_compare import SIZE, centre, measure


class RibbonTests(unittest.TestCase):
    def test_independent_photo_and_render_rows(self):
        for band, x, photo, render in [('2F', 175, 570, 530), ('2F', 455, 520, 511),
                                       ('4F', 220, 460, 439), ('4F', 450, 383, 350)]:
            self.assertEqual(centre(x, band, True), photo)
            self.assertEqual(centre(x, band, False), render)

    def test_adjacent_change_and_strict_dark_threshold(self):
        image = Image.new('RGB', SIZE)
        for x, grey in enumerate((80, 20, 120, 120), 455):
            for y in range(508, 515):
                image.putpixel((x, y), (grey,)*3)
        result = measure(image, '2F', 455, 459)
        self.assertEqual(result.rgb, (85,)*3)
        self.assertAlmostEqual(result.change, 160/3)
        self.assertEqual(result.dark, 25)

    def test_median_skips_glare_and_neighbouring_trim(self):
        image = Image.new('RGB', SIZE, 'white')
        for band, y, radius in [('2F', 520, 3), ('4F', 381, 1)]:
            for x in (455, 456):
                for j in range(y-radius, y+radius+1):
                    image.putpixel((x, j), (40, 100, 180))
                image.putpixel((x, y), (255, 255, 255))
            result = measure(image, band, 455, 457, photo=True)
            self.assertEqual(result.rgb, (40, 100, 180))
            self.assertEqual(result.change, 0)
            self.assertEqual(result.dark, 0)

    def test_wrong_dimensions_and_single_column_rejected(self):
        with self.assertRaisesRegex(ValueError, '1280x800'):
            measure(Image.new('RGB', (1280, 960)), '2F', 180, 190)
        with self.assertRaisesRegex(ValueError, 'adjacent'):
            measure(Image.new('RGB', SIZE), '4F', 390, 391)


if __name__ == '__main__':
    unittest.main()
