"""Tests for signed translation and directional image statistics."""
import unittest

from PIL import Image, ImageDraw

from crossing_compare import aisle_profile, skylight_profile


class CrossingProfileTests(unittest.TestCase):
    def test_girder_shadow_direction(self):
        floor = Image.new("L", (40, 20), 180)
        ImageDraw.Draw(floor).rectangle((0, 0, 39, 9), fill=160)
        self.assertEqual(aisle_profile(floor), {"row_sd": 10, "column_sd": 0})
        self.assertEqual(aisle_profile(floor.transpose(Image.Transpose.TRANSPOSE)),
                         {"row_sd": 0, "column_sd": 10})

    def test_alignment_preserves_sides_and_brightness_threshold(self):
        image = Image.new("L", (632, 447))
        for i in range(120, 186):
            y = round(227 - i*1.06) - 2
            image.putpixel((312-i+3, y), 210)
            image.putpixel((312+i+3, y), 209)
        profile = skylight_profile(image, -3, 2)
        self.assertEqual(profile["glazing"]["north"]["bright"], 66)
        self.assertEqual(profile["glazing"]["south"]["bright"], 0)
        self.assertEqual(profile["glazing"]["south"]["median"], 209)
        self.assertEqual(profile["fascia"]["north"]["bright"], 0)
        self.assertEqual(profile["fabric"]["north"]["bright"], 0)
