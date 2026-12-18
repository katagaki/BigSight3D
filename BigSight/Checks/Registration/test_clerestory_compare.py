"""Synthetic rear truss profiles at the calibrated photo 40 resolution."""
import unittest

from PIL import Image

from clerestory_compare import measure


class ClerestoryTests(unittest.TestCase):
    def frame(self, shift=0, contrast=120, radius=1, edge=False):
        image = Image.new('L', (1200, 800), 50)
        pixels = image.load()
        for bay in range(9):
            apex = 380.46 + 54.52 * bay
            for y in range(250, 271):
                span = 27.26 * (y - 245.5) / 29
                for side in (-1, 1):
                    x = round(apex + side * span) + shift
                    end = x + 14 if edge else x + radius + 1
                    for column in range(x - radius, end):
                        pixels[column, y] = 50 + contrast
        return image.load()

    def test_signed_offsets_in_both_directions_across_all_bays(self):
        for shift in range(-3, 4):
            with self.subTest(shift=shift):
                pixels = self.frame(shift=shift)
                self.assertEqual([measure(pixels, i)[0] for i in range(18)], [shift] * 18)

    def test_contrast_stays_on_photo_trace_when_peak_moves(self):
        centred = self.frame(radius=2)
        self.assertEqual(measure(centred, 0), (0, 120))
        offset, contrast = measure(self.frame(shift=3), 0)
        self.assertEqual(offset, 3)
        self.assertLess(contrast, 10)

    def test_threshold_is_inclusive(self):
        self.assertEqual(measure(self.frame(contrast=14, radius=2), 0), (None, 14))
        self.assertEqual(measure(self.frame(contrast=15, radius=2), 0), (0, 15))

    def test_flat_image_and_single_edge_do_not_match(self):
        flat = Image.new('L', (1200, 800), 128).load()
        self.assertEqual([measure(flat, i) for i in range(18)], [(None, 0)] * 18)
        self.assertIsNone(measure(self.frame(edge=True), 0)[0])

    def test_search_boundary_is_unresolved(self):
        for shift in (-4, 4):
            pixels = self.frame(shift=shift)
            self.assertTrue(all(measure(pixels, i)[0] is None for i in range(18)))
