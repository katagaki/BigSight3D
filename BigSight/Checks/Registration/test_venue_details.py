import unittest

from inlay_compare import compare_marks
from quay_compare import pitch_ratios


class VenueDetailTests(unittest.TestCase):
    def test_projective_pitch(self):
        def project(z):
            return (13*z+11)/(0.07*z+1)
        for pitch in (3,4):
            spans = [(project(x),project(x+1)) for x in range(0,24,pitch)]
            values = list(pitch_ratios(spans))
            self.assertEqual(len(values),len(spans)-1)
            for value in values:
                self.assertAlmostEqual(value,pitch)

    def test_overlapping_markers(self):
        with self.assertRaises(ValueError):
            list(pitch_ratios([(1,4),(3,6)]))

    def test_ignore_only_photo_occlusions(self):
        reference = {(355,1):(111,13),(380,3):(348,12)}
        projected = {(355,1):(112,11),(380,3):(346,12),(414,0):(72,16)}
        self.assertEqual(compare_marks(reference, projected),(1.5,1))
        del projected[355,1]
        with self.assertRaises(ValueError):
            compare_marks(reference, projected)
