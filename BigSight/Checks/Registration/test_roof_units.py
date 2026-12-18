"""Run with python3 -B -m unittest discover -s BigSight/Checks/Registration."""
from pathlib import Path
import unittest
from unittest.mock import patch

from PIL import Image

import roof_units as roof


def scene(rise):
    image = Image.new('RGB',(1280,800),(90,145,195))
    for x in range(130,375):
        edge = round(roof.line(roof.LIP,x+0.5)-rise)
        image.paste((175,176,177),(x,edge,x+1,500))
    return image


class RoofUnitsTests(unittest.TestCase):
    def test_native_intervals_and_hidden_caps(self):
        image = scene(0)
        for z,interval in [(250,(156,161)), (286,(193,201)), (322,(247,259)), (358,(330,349))]:
            row = roof.measure(image,z)
            self.assertEqual(row['interval'],interval)
            self.assertEqual(row['rise'],0)

    def test_measured_rise_independent_of_projected_height(self):
        image = scene(8)
        for z in roof.FRONTS:
            self.assertAlmostEqual(roof.measure(image,z)['rise'],8,delta=0.5)

    def test_cloud_or_missing_roof_rejected(self):
        for color in [(205,205,205),(75,140,200)]:
            with self.assertRaisesRegex(ValueError,'Insufficient'):
                roof.measure(Image.new('RGB',(1280,800),color),250)

    def test_pale_sky_above_real_edge_abstains(self):
        image = scene(12)
        # A visible coping cannot establish clear sky in the search window.
        image.paste((135,170,197),(156,375,162,400))
        with self.assertRaisesRegex(ValueError,'Insufficient'):
            roof.measure(image,250)

    def test_sparse_cloud_pixels_do_not_reveal_hidden_units(self):
        image = scene(0)
        for z in roof.FRONTS:
            start,end = roof.measure(image,z)['interval']
            for x in range(start,end+1,3):
                lip = round(roof.line(roof.LIP,x+0.5))
                image.putpixel((x,lip-16),(230,232,235))
            self.assertEqual(roof.measure(image,z)['rise'],0)

    def test_bright_cloud_band_above_hidden_unit_abstains(self):
        image = scene(0)
        for x in range(156,162):
            y = round(roof.line(roof.LIP,x+0.5))-16
            image.paste((220,220,220),(x,y,x+1,y+2))
        with self.assertRaisesRegex(ValueError,'Detached'):
            roof.measure(image,250)

    def test_photo_registration_and_coping(self):
        image = Image.new('RGB',(1280,960))
        for x in range(33,43):
            image.putpixel((x,80+round(502-0.425*x)),(230,230,230))
        with patch.object(roof,'srgb',return_value=image):
            row = roof.measure(roof.load(Path('photo'),True),250,True)
            self.assertEqual(row['interval'],(33,42))
            self.assertAlmostEqual(row['rise'],12,delta=0.3)
            with self.assertRaisesRegex(ValueError,'expected'):
                roof.load(Path('render'))

    def test_insufficient_shared_columns(self):
        image = scene(10)
        image.paste((255,255,255),(156,360,158,440))
        with self.assertRaisesRegex(ValueError,'Insufficient'):
            roof.measure(image,250)


if __name__=='__main__':
    unittest.main()
