import unittest
from PIL import Image, ImageDraw
from west_eave import SIZE, measure, profile


class EaveTests(unittest.TestCase):
    def test_uniform(self):
        self.assertEqual(measure(Image.new('RGB',SIZE,'white')),[[0]*25]*6)

    def test_reverse_and_perpendicular_sampling(self):
        img = Image.new('L',(60,60),220)
        a,b = (10,50),(50,10)
        ImageDraw.Draw(img).line((a,b),70,5)
        self.assertEqual(profile(img,a,b),[150]*25)
        self.assertEqual(profile(img,b,a),[150]*25)

    def test_wrong_pose_size(self):
        with self.assertRaises(ValueError):
            measure(Image.new('RGB',(1280,800)))
