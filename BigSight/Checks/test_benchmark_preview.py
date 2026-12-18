"""Run the benchmark CLI against a tiny scripted preview process, without Swift."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from PIL import Image


# Exercise the actual stdin/stdout protocol and separate cache/output directories.
PREVIEW = """
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--batch", action="store_true", required=True)
parser.add_argument("--cold", action="store_true")
parser.add_argument("--catalog", type=Path, required=True)
parser.add_argument("--cache", type=Path, required=True)
args = parser.parse_args()
case = Path("case").read_text()
assert args.catalog.resolve() != Path("poses.json").resolve()
assert args.catalog.read_bytes() == Path("poses.json").read_bytes()
args.cache.mkdir(exist_ok=True)
for i,line in enumerate(sys.stdin):
    names = json.loads(line)
    with Path("calls").open("a") as log:
        print(json.dumps([args.cold, names]), file=log)
    for name in names:
        value = 1 if args.cold else 2
        if name == "galleria-roof-open" and case != "static-roof":
            value = 3
        if name == "hall-atrium-shutter-closed" and case != "static-west":
            value = 3
        shutil.copyfile(str(value)+".png",args.cache/(name+".png"))
    scene = hashlib.sha256()
    for src in ("Shared/World.swift", "Checks/Preview/main.swift", "Shared/Resources/context.json"):
        scene.update(src.encode() + bytes(1))
        scene.update(hashlib.sha256(Path(src).read_bytes()).digest())
    report = dict(status=0, views=names, published=names, total_s=0.1,
                  scene_sha256=scene.hexdigest(),
                  catalog_sha256=hashlib.sha256(args.catalog.read_bytes()).hexdigest(),
                  directory=str(args.cache), scene_reused=i>0)
    if args.cold:
        if case == "failed":
            report["status"] = 1
        if case == "partial":
            report["published"] = names[:-1]
        if case == "warm":
            report["scene_reused"] = True
    elif i == 2:
        if case in ("scene_sha256", "catalog_sha256"):
            report[case] = "0"*64
        if case == "restart":
            report["scene_reused"] = False
        if case in ("poses.json", "Shared/World.swift", "Shared/Resources/context.json"):
            with Path(case).open("a") as f:
                f.write(" ")
    print("PREVIEW_BATCH",json.dumps(report),flush=True)
if args.cold and case == "bad-exit":
    sys.exit(3)
"""


class BenchmarkPreviewTests(unittest.TestCase):
    views = ["tower", "garage"]
    switch = ["galleria-roof-covered", "galleria-roof-open",
              "hall-atrium-shutter-open", "hall-atrium-shutter-closed"]

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        (self.root/"Checks/Preview").mkdir(parents=True)
        (self.root/"Shared/Resources").mkdir(parents=True)
        (self.root/"Shared/Resources/context.json").write_text("{}")
        (self.root/"Shared/World.swift").write_text("// fixture")
        (self.root/"Checks/Preview/main.swift").write_text("// fixture")
        shutil.copy(Path(__file__).with_name("benchmark_preview.py"), self.root/"Checks")
        (self.root/"Checks/preview.py").write_text(PREVIEW)
        # Put an unrelated closed camera first to catch accidental fallback.
        self.poses = {name: dict(x=0,y=1,z=0,yaw=0,pitch=0,fov=60,closed=name.endswith("closed"))
                      for name in ["unrelated-closed"] + self.views + self.switch}
        for i in (1,2,3):
            Image.new("RGB",(4,4),(i*3,0,0)).save(self.root/f"{i}.png")

    def benchmark(self, case="normal", error=None):
        (self.root/"poses.json").write_text(json.dumps(self.poses))
        (self.root/"case").write_text(case)
        calls = self.root/"calls"
        calls.write_text("")
        run = subprocess.run([sys.executable, "Checks/benchmark_preview.py", "--paired",
                              "--cache", "render-cache", "poses.json", "out", *self.views],
                             cwd=self.root, text=True, capture_output=True, timeout=20)
        self.calls = [json.loads(line) for line in calls.read_text().splitlines()]
        if error is not None:
            self.assertNotEqual(run.returncode,0)
            self.assertIn(error,run.stderr)
            return
        self.assertEqual(run.returncode,0,run.stderr)
        return json.loads((self.root/"out/preview-bench.json").read_text())

    def test_paired_cold_order_and_pixel_comparisons(self):
        results = self.benchmark()
        self.assertEqual(list(results),["cold","initial","repeat","switch","restored"])
        self.assertEqual(self.calls,[[True,self.views],[False,self.views],[False,self.views],
                                     [False,self.switch],[False,self.views]])
        digest = hashlib.sha256((self.root/"poses.json").read_bytes()).hexdigest()
        self.assertEqual({v["catalog_sha256"] for v in results.values()},{digest})
        self.assertEqual(len({v["scene_sha256"] for v in results.values()}),1)
        for label in ("initial","repeat","restored"):
            for view in self.views:
                self.assertEqual(results[label]["baseline_difference"][view],dict(mae=1,peak=3))
                self.assertEqual(results[label]["difference"][view]["peak"],3 if label=="initial" else 0)
        for name in self.switch[1::2]:
            self.assertEqual(results["switch"]["state_difference"][name]["peak"],3)

    def test_cold_failure_stops_before_warm_run(self):
        for case,error in [("failed","'status': 1"),("partial","'published': ['tower']"),
                           ("warm","Unexpected scene reuse during cold"),("bad-exit","Preview process failed")]:
            with self.subTest(case=case):
                self.benchmark(case,error)
                self.assertEqual(self.calls,[[True,self.views]])

    def test_switch_detects_worker_restart_and_unchanged_frames(self):
        for case,error in [("restart","Unexpected scene reuse during switch"),
                           ("static-roof","No visible change between galleria-roof-covered"),
                           ("static-west","No visible change between hall-atrium-shutter-open")]:
            with self.subTest(case=case):
                self.benchmark(case,error)
                self.assertEqual(self.calls[-1],[False,self.switch])

    def test_missing_stress_cameras_fails_before_startup(self):
        self.poses = {name:self.poses[name] for name in self.views}
        self.benchmark(error="switch request")
        self.assertEqual(self.calls,[])

    def test_rejects_staged_mismatch_even_when_live_inputs_match(self):
        for key in ("scene_sha256", "catalog_sha256"):
            with self.subTest(key=key):
                self.benchmark(key, "Preview snapshot differs from benchmark inputs during switch")
                self.assertEqual(self.calls[-1], [False, self.switch])

    def test_rejects_changing_inputs_during_switch(self):
        for path in ("poses.json","Shared/World.swift","Shared/Resources/context.json"):
            with self.subTest(path=path):
                self.benchmark(path,"Catalog or scene inputs changed")
                self.assertEqual(self.calls[-1],[False,self.switch])


if __name__ == "__main__":
    unittest.main()
