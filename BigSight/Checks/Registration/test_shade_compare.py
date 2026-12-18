"""Run with python3 -B -m unittest discover -s BigSight/Checks/Registration."""
from math import atan, degrees
from pathlib import Path
import unittest
from unittest.mock import patch

from PIL import Image, ImageDraw

from shade_compare import PHOTO_ROWS, RENDER_ROWS, fit, measure, seam_profile, link_errors


class SeamTests(unittest.TestCase):
    def test_link_uses_frozen_vertical_offset(self):
        def frame(y):
            im = Image.new("L",(640,600),50)
            ImageDraw.Draw(im).rectangle((260,y,480,y+30),fill=220)
            return im
        raw,aligned = link_errors(frame(410),frame(386),24)
        self.assertGreater(raw,10)
        self.assertEqual(aligned,0)
        self.assertGreater(link_errors(frame(410),frame(380),24)[1],0)

    def test_detects_shift_without_changing_relative_luma(self):
        def sample(offset, photo):
            im = Image.new("L", (600,600), 210)
            draw = ImageDraw.Draw(im)
            for x in range(600):
                y = round(392+(510-x)*0.28)+offset
                draw.line((x,y,x,599),fill=60)
            return seam_profile(im,photo)
        ref,levels = sample(27, True)
        current,other = sample(0, False)
        self.assertEqual({ref[x]-current[x] for x in ref}, {27})
        self.assertEqual(levels,other)
        self.assertGreater(levels[0]-levels[1],140)

    def test_no_edge(self):
        with self.assertRaisesRegex(ValueError,"contrast"):
            seam_profile(Image.new("L",(600,600),120),False)


def draw_cap(image, rows, center, slope, offset=0, reflections=False):
    """Draw a light cap to the left of a dark pane. Center is the first dark pixel."""
    draw = ImageDraw.Draw(image)
    middle = (sum(rows)-1)/2
    for y in range(*rows):
        x = round(center + slope*(middle-y))
        line = y+offset
        draw.line((455, line, x-1, line), fill=125)
        if reflections and y % 6 == 0:
            # A stronger edge on isolated rows should lose to the cap.
            draw.line((531, line, 535, line), fill=245)


class ShadeCompareTests(unittest.TestCase):
    def test_rake_and_midpoint_with_reflections(self):
        for rows in RENDER_ROWS.values():
            for slope in (-0.15, 0, 0.23):
                with self.subTest(rows=rows, slope=slope):
                    image = Image.new("L", (1280, 800))
                    draw_cap(image, rows, 491, slope, reflections=True)
                    angle, x, votes, total = fit(image, rows)
                    self.assertAlmostEqual(angle, degrees(atan(slope)), delta=1)
                    self.assertAlmostEqual(x, 491, delta=1)
                    self.assertEqual(total, len(range(*rows)))
                    self.assertEqual(votes, sum(y % 6 != 0 for y in range(*rows)))

    def test_blank_and_insufficient_coverage(self):
        rows = RENDER_ROWS["upper"]
        for visible in (0, (rows[1]-rows[0])//2):
            with self.subTest(visible=visible):
                image = Image.new("L", (1280, 800))
                draw_cap(image, (rows[0], rows[0]+visible), 505, 0)
                with self.assertRaisesRegex(ValueError, "No reliable shade edge"):
                    fit(image, rows)

    def test_photo_center_crop_and_render_keep_blades_separate(self):
        for photo, bands, offset in [(True, PHOTO_ROWS, 80), (False, RENDER_ROWS, 0)]:
            with self.subTest(photo=photo):
                image = Image.new("L", (1280, 800+2*offset))
                draw_cap(image, bands["upper"], 520, 0.3, offset)
                draw_cap(image, bands["lower"], 475, -0.2, offset)
                with patch("shade_compare.srgb", return_value=image):
                    values = measure(Path("synthetic.png"), photo=photo)
                self.assertAlmostEqual(values["upper"][1], 520, delta=1)
                self.assertAlmostEqual(values["lower"][1], 475, delta=1)
                self.assertGreater(values["upper"][0], 0)
                self.assertLess(values["lower"][0], 0)

    def test_reject_mismatched_camera_sizes(self):
        for photo, height in [(True, 800), (False, 960)]:
            image = Image.new("L", (1280, height))
            with self.subTest(photo=photo), patch("shade_compare.srgb", return_value=image):
                with self.assertRaisesRegex(ValueError, "expected .*1280"):
                    measure(Path("synthetic.png"), photo=photo)


if __name__ == "__main__":
    unittest.main()
