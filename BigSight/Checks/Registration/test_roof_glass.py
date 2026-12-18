import unittest

from PIL import Image

from roof_glass import POINTS, SIZE, compare, sample


class RoofGlassTests(unittest.TestCase):
    def test_separate_reference_and_render_positions(self):
        photo = Image.new('RGB', SIZE)
        render = photo.copy()
        for i, (_, (reference, model)) in enumerate(POINTS.items()):
            for image, points, value in ((photo, reference, 10+i), (render, model, 40+i)):
                for x, y in points:
                    image.paste((value, 60, 120), (x-1, y-1, x+2, y+2))
        self.assertEqual(list(compare(photo, render)), [
            ('Terminal', (10, 60, 120), (40, 60, 120), 10),
            ('Next', (11, 60, 120), (41, 60, 120), 10),
        ])

    def test_ignore_single_glint_and_outlier_pane(self):
        render = Image.new('RGB', SIZE, (40, 80, 130))
        points = POINTS['Terminal'][1]
        for x, y in points:
            render.putpixel((x, y), (255, 255, 255))
        x, y = points[0]
        render.paste((255, 255, 255), (x-1, y-1, x+2, y+2))
        self.assertEqual(sample(render, points), (40, 80, 130))

    def test_reject_uncropped_and_clipped_samples(self):
        with self.assertRaises(ValueError):
            sample(Image.new('RGB', (1280, 960)), POINTS['Next'][0])
        with self.assertRaises(ValueError):
            sample(Image.new('RGB', SIZE), [(1279, 320)])


if __name__ == '__main__':
    unittest.main()
