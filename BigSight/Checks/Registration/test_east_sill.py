"""Run with python3 -B -m unittest discover -s BigSight/Checks/Registration."""
import unittest
from unittest.mock import patch

from PIL import Image

import east_sill as sill


def sample_frame(shift=(0,0), level=160):
    dx,dy = shift
    image = Image.new('L',sill.SIZE,60)
    for a,b in sill.SPANS:
        for x in range(a,b):
            y = sill.sill_y(x)
            for k in (-1,0):
                image.putpixel((x-dx,y+k-dy),level)
            for k in (-12,-11,-10):
                image.putpixel((x-dx,y+k-dy),20)
    return image


class EastSillTests(unittest.TestCase):
    def test_fixed_intervals_and_translation(self):
        image = sample_frame((1,2))
        self.assertEqual(sill.SPANS,((555,574),(602,625)))
        for span in sill.SPANS:
            rows = sill.sample(image,span,(1,2))
            self.assertEqual(rows[0],[160]*(span[1]-span[0]))
            self.assertEqual(rows[-2],[60]*(span[1]-span[0]))
            data = sill.metrics(rows,rows)
            self.assertEqual(data['contrast'],100)
            self.assertEqual(data['slot'],20)
            self.assertEqual(data['strip_mae'],0)

    def test_bright_wall_cannot_match_sill_contrast(self):
        span = sill.SPANS[0]
        reference = sill.sample(sample_frame(),span)
        flat = sill.sample(Image.new('L',sill.SIZE,160),span)
        data = sill.metrics(flat,reference)
        self.assertEqual(data['sill_mae'],0)
        self.assertEqual(data['contrast'],0)
        self.assertGreater(data['strip_mae'],0)

    def test_after_is_not_refitted_to_moved_sill(self):
        fit = dict(translation=(0,2),residual_px={'East 4':4},signs={})
        with patch.object(sill,'anchors',return_value={}), patch.object(sill,'measure',return_value=fit) as measure:
            report = sill.compare(sample_frame(),sample_frame((0,2)),sample_frame((0,4)))
        measure.assert_called_once()
        for span in report['spans']:
            self.assertEqual(span['before']['sill_mae'],0)
            self.assertEqual(span['after']['sill_mae'],100)

    def test_reject_sign_drift_or_disagreement(self):
        for peak,marks in [(5.1,{}),(2,{'East 2':(355,207)})]:
            fit = dict(translation=(0,2),residual_px={'East 2':peak},signs={})
            with patch.object(sill,'anchors',return_value=marks), patch.object(sill,'measure',return_value=fit):
                with self.assertRaisesRegex(ValueError,'East signs'):
                    sill.compare(None,None,None)

    def test_reject_unregistered_or_out_of_bounds_sample(self):
        for size,offset in [((1280,800),(0,0)), (sill.SIZE,(-9,0)), (sill.SIZE,(0,180))]:
            with self.assertRaises(ValueError):
                sill.sample(Image.new('L',size),sill.SPANS[1],offset)


if __name__=='__main__':
    unittest.main()
