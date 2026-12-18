"""The skylight bands must stay separate from the window head below."""
import unittest

from PIL import Image

from crossing_compare import SIZE
from roof_compare import RADII, SLOPES, stats, trace


class RoofComparisonTests(unittest.TestCase):
    def test_mirrored_side_and_luma_cutoff(self):
        scene = Image.new("L", SIZE, 209)
        scene.paste(210, (0, 0, 312, SIZE[1]))
        north = trace(scene, -1)
        south = trace(scene, 1)
        self.assertEqual(stats(north, south), (1, 100, 1, 210))
        self.assertEqual(stats(south, south), (0, 0, 0, 209))

    def test_fascia_excluded_from_skylight(self):
        reference = {s: [0] * len(RADII) for s in SLOPES}
        trial = {s: [70 if 74 <= s <= 92 else 0] * len(RADII) for s in SLOPES}
        self.assertEqual(stats(trial, reference), (0, 0, 70, 0))
