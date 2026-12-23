import tempfile
import unittest
from pathlib import Path

from PIL import Image

from tower_gallery import SIZE, VIEWS, aligned, measure


def scene(view, dx=0, dy=0, count=6):
    image = Image.new('L', SIZE, 40)
    x0, x1, base, slope = view.deck
    for x in range(x0, x1):
        image.putpixel((x, round(base+slope*(x-x0))+dy), 120)
    (ax, ay), (bx, by) = view.lamps
    for i in range(count):
        x, y = round(ax+(bx-ax)*i/5)+dx, round(ay+(by-ay)*i/5)+dy
        image.paste(200, (x-2, y-2, x+3, y+3))
    return image


class TowerGalleryTests(unittest.TestCase):
    def test_offsets_follow_the_image(self):
        for view in VIEWS.values():
            still, moved = measure(scene(view), view), measure(scene(view, 2, -3), view)
            self.assertEqual(moved.deck-still.deck, -3)
            self.assertAlmostEqual(moved.lamp_x-still.lamp_x, 2)
            self.assertAlmostEqual(moved.lamp_y-still.lamp_y, -3)
            self.assertEqual((still.lamp_luma, still.soffit_luma), (200, 40))

    def test_reject_missing_lamp(self):
        for view in VIEWS.values():
            with self.assertRaisesRegex(ValueError, 'lamp 6'):
                measure(scene(view, count=5), view)

    def test_reject_flat_or_distant_deck(self):
        view = VIEWS['08']
        for image in (Image.new('L', SIZE, 60), scene(view, dy=12)):
            with self.assertRaisesRegex(ValueError, 'deck'):
                measure(image, view)

    def test_reject_wrong_sizes(self):
        with self.assertRaisesRegex(ValueError, 'frame'):
            measure(Image.new('RGB', (110, 94)), VIEWS['08'])
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/'crop.png'
            Image.new('RGB', (1280, 800)).save(path)
            with self.assertRaisesRegex(ValueError, 'uncropped'):
                aligned(path, VIEWS['08'])


if __name__ == '__main__':
    unittest.main()
