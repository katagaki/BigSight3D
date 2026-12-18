"""Regression coverage for the East Galleria skylight and fascia ranking."""
import io
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from PIL import Image, ImageDraw

from rank_views import east_regions, east_samples, estimate_shift, main, regions
from roof_compare import RADII, X, Y


class RoofRankingTests(unittest.TestCase):
    def test_small_centred_match_without_runner(self):
        for size in (30, 35, 36):
            with self.subTest(size=size):
                image = Image.new("L", (size,size), 0)
                ImageDraw.Draw(image).rectangle((10,10,20,20), fill=200)
                fit = estimate_shift(image,image)
                self.assertEqual(fit["reason"], "small patch" if size < 36 else "matched")
                self.assertEqual((fit["dx"],fit["dy"]), (0,0))

    def test_strip_orientation_and_bounds(self):
        image = Image.new("L", (632,447), 0)
        for side,sign in (("North",-1), ("South",1)):
            for band,high in (("skylight",112), ("fascia",92)):
                label = f"{side} {band}"
                with self.subTest(label=label):
                    sample = image.copy()
                    for r,s,value in ((120,high,95), (185,high-18,173)):
                        sample.putpixel((X+sign*r,round(Y-s/100*r)),value)
                    strip = east_samples(sample)[label]
                    self.assertEqual(strip.size, (66,19))
                    self.assertEqual(strip.getpixel((0 if sign>0 else 65,0)),95)
                    self.assertEqual(strip.getpixel((65 if sign>0 else 0,18)),173)

    def test_isolated_skylight_regression_uses_frozen_sign_shift(self):
        photo = Image.new("L",(632,447),0)
        for s in range(94,113):
            for r in RADII:
                photo.putpixel((X-r,round(Y-s/100*r)),180)
        previous = Image.new("L",photo.size,0)
        previous.paste(photo,(-1,-2))
        current = Image.new("L",photo.size,0)
        args = SimpleNamespace(east="photo", views="views", before=Path("old"), rank_by="regression")
        fit = dict(translation=(1,2), residual_px={"East 4": 2, "East 2": 3})
        with patch("crossing_compare.load",side_effect=[photo,current,previous]), \
             patch("crossing_compare.anchors",return_value={}), \
             patch("crossing_compare.measure",return_value=fit) as measure, \
             patch.object(Path,"is_file",return_value=True):
            rows = {r["region"]:r for r,*_ in east_regions(args)}
        self.assertIs(measure.call_args.args[-1],previous)
        self.assertEqual(len(rows),20)
        skylight = rows.pop("North skylight")
        self.assertEqual(skylight["previous_aligned_error"],0)
        self.assertGreater(skylight["previous"],0)
        self.assertEqual(skylight["aligned_change"],180)
        self.assertTrue(all(row["aligned_change"]==0 for row in rows.values()))


class ReportTests(unittest.TestCase):
    def test_decode_once_per_path_and_run(self):
        args = SimpleNamespace(west="west",tower="tower",garage="garage")
        def fake_srgb(path):
            size = (1280,960) if path=="garage" else (1200,800) if "west" in str(path) or "atrium" in str(path) else (1280,800)
            return Image.new("RGB",size)
        with patch("rank_views.srgb",side_effect=fake_srgb) as decode, \
             patch("rank_views.registered",return_value=Image.new("RGB",(110,167))) as register:
            for run in (1,2):
                for view,_,photo,crop in regions(args):
                    for directory in ("before","current"):
                        self.assertEqual(crop(Path(directory)/view).size,photo.size)
                self.assertEqual(decode.call_count,6*run)
                self.assertEqual(register.call_count,3*run)

    def test_dual_output_preserves_regression_ties_and_stdout(self):
        # All regression changes tie, but the first row has smaller raw error.
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            current = root/"views"
            current.mkdir()
            (current/"test.png").touch()
            primary,secondary = root/"raw",root/"regression"
            photo = Image.new("L",(24,10))
            inputs = [("test",str(n),photo,lambda path, v=n: Image.new("L",photo.size,v))
                      for n in (10,40)]
            argv = ["rank_views","--views",str(current),"--before",str(current),
                    "--out",str(primary),"--also-regressions",str(secondary)]
            with patch("sys.argv",argv), patch("rank_views.regions",return_value=inputs), \
                 patch("sys.stdout",new_callable=io.StringIO) as stdout:
                main()
            def labels(directory):
                data = (directory/"photo-ranking.json").read_text()
                self.assertTrue((directory/"photo-review.png").is_file())
                return [entry["region"] for entry in json.loads(data)]
            self.assertEqual(labels(primary),["40","10"])
            self.assertEqual(labels(secondary),["10","40"])
            self.assertEqual(stdout.getvalue(),(primary/"photo-ranking.json").read_text())

    def test_dual_report_requires_separate_directory_and_baseline(self):
        base = ["rank_views","--views","views","--out","out","--also-regressions"]
        for extra,message in [(["second"],"requires --before"),
                              (["out/.","--before","views"],"different directory")]:
            with patch("sys.argv",base+extra), patch("sys.stderr",new_callable=io.StringIO) as stderr:
                with self.assertRaises(SystemExit):
                    main()
                self.assertIn(message,stderr.getvalue())
        args = SimpleNamespace(east="photo",views="views",before=Path("old"),
                               rank_by="raw",also_regressions=Path("second"))
        with patch("crossing_compare.load",return_value=None), patch.object(Path,"is_file",return_value=False):
            with self.assertRaisesRegex(ValueError,"Missing East baseline"):
                list(east_regions(args))


if __name__ == "__main__":
    unittest.main()
