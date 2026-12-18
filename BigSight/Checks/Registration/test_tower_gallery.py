import unittest

from PIL import Image

from tower_gallery import PHOTO, RECT, RENDER, measure


def scene(anchors, shift=0, count=6):
    x0, y0, w, h = RECT
    image = Image.new('L', (w, h), 30)
    cap, foot, lamps, pitch = anchors
    for y in (cap, foot):
        y += shift-y0
        image.paste(80, (0, y, w, y+1))
    for j in range(count):
        x = int(640+(j-2.5)*pitch)-x0
        for d in (-1, 1):
            y = lamps+shift-y0+d
            image.paste(100, (x-2, y, x+2, y+1))
    return image


class TowerGalleryTests(unittest.TestCase):
    def test_registration_preserves_displacement_and_spacing(self):
        for anchors, delta in [(PHOTO, -2), (RENDER, 2)]:
            gallery = measure(scene(anchors, delta), anchors)
            cap, foot, lamps, _ = anchors
            self.assertEqual(gallery.cap, cap+delta)
            self.assertEqual(gallery.foot, foot+delta)
            self.assertAlmostEqual(gallery.lamps, lamps+delta)
            self.assertAlmostEqual(gallery.gap, lamps-cap)
            self.assertEqual(gallery.luma222, 30)

    def test_reject_missing_lamp(self):
        with self.assertRaisesRegex(ValueError, 'lamp'):
            measure(scene(RENDER, count=5), RENDER)

    def test_reject_flat_or_clipped_apron(self):
        for image in (Image.new('L', RECT[2:], 60), scene(RENDER, shift=4)):
            with self.assertRaisesRegex(ValueError, 'apron'):
                measure(image, RENDER)

    def test_reject_wrong_size(self):
        with self.assertRaisesRegex(ValueError, 'crop'):
            measure(Image.new('RGB', (1280, 800)), RENDER)


if __name__ == '__main__':
    unittest.main()
