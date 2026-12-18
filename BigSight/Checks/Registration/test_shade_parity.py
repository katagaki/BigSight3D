import unittest

from PIL import Image

from shade_parity import SIZE, SHADES, TRIM, mask, measure, project


class ShadeParityTests(unittest.TestCase):
    def test_projection(self):
        # The lower shade expansion joint and the old peak trim discrepancy.
        for view, point, expected in [
            (SHADES, (-105.31, 10.16, 252.07), (745, 604)),
            (TRIM, (-85.575, 29.98, 385.34), (1186.5, 657.5))
        ]:
            for value, target in zip(project(view, *point), expected):
                self.assertAlmostEqual(value, target, delta=1)
        with self.assertRaises(ValueError):
            project(TRIM, -103, 41, 400)

    def test_masks(self):
        shades = mask(SHADES)
        self.assertTrue(shades.getpixel((490, 616)))
        self.assertFalse(shades.getpixel((751, 601)))  # expansion joint
        self.assertFalse(shades.getpixel((490, 400)))  # upper tier
        trim = mask(TRIM)
        self.assertTrue(trim.getpixel((1186, 657)))
        self.assertFalse(trim.getpixel((100, 320)))  # trees
        self.assertFalse(trim.getpixel((1186, 627)))  # solar bank

    def test_pixel_metrics(self):
        a = Image.new('RGB', SIZE)
        b = a.copy()
        region = Image.new('L', SIZE)
        for x, v in enumerate((0, 25, 26, 50, 51, 255)):
            b.putpixel((x, 0), (0, v, 0))
            if x < 5:
                region.putpixel((x, 0), 255)
        self.assertEqual(measure(a, b, region), (5, 4, 3, 1, 152/15, 51))
        self.assertEqual(measure(a, a, region), (5, 0, 0, 0, 0, 0))

    def test_reject_invalid_inputs(self):
        a = Image.new('RGB', SIZE)
        empty = Image.new('L', SIZE)
        with self.assertRaises(ValueError):
            measure(a, a, empty)
        with self.assertRaises(ValueError):
            measure(a, Image.new('RGB', (1, 1)), mask(TRIM))


if __name__ == '__main__':
    unittest.main()
