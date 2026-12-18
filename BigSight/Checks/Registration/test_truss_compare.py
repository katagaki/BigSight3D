"""Synthetic profiles for the West photo 40 comparison."""
import unittest
from PIL import Image
from truss_compare import peaks


class ChordTests(unittest.TestCase):
    def profile(self,rows):
        im = Image.new('L',(1200,800),55)
        for x in range(-6,7):
            for y in rows:
                for offset,value in [(-1,192),(0,245),(1,192)]:
                    im.putpixel((920+x,y+round(0.82*x)+offset),value)
        return im

    def test_preserves_location_as_well_as_separation(self):
        for pair in [(407,416),(417,437),(417,426)]:
            im = self.profile(pair)
            im.putpixel((920,424),255)
            self.assertEqual(peaks(im.load(),920,408),pair)

    def test_rejects_missing_blended_and_unrelated_peaks(self):
        for rows in [[],[408],[408,412],[408,450]]:
            with self.assertRaises(ValueError):
                peaks(self.profile(rows).load(),920,408)
