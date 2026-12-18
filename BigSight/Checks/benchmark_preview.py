"""Benchmark cold and warm requests using the same cameras and scene inputs."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

from PIL import Image, ImageChops, ImageStat

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("catalog", type=Path)
parser.add_argument("out", type=Path)
baseline = parser.add_mutually_exclusive_group()
baseline.add_argument("--baseline", type=Path, help="Existing one-shot PNG directory")
baseline.add_argument("--paired", action="store_true", help="Run the same views first in a fresh --batch --cold process")
parser.add_argument("--cache", type=Path)
parser.add_argument("views", nargs="+")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
catalog = args.catalog.read_bytes()
catalog_hash = hashlib.sha256(catalog).hexdigest()
poses = json.loads(catalog)
unknown = set(args.views) - poses.keys()
if unknown:
    parser.error("Unknown cameras: " + ", ".join(sorted(unknown)))


def scene_hash():
    digest = hashlib.sha256()
    sources = sorted((root/"Shared").glob("*.swift"))
    for path in sources + [root/"Checks/Preview/main.swift", root/"Shared/Resources/context.json"]:
        digest.update(str(path.relative_to(root)).encode() + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


inputs = scene_hash()


def check_inputs():
    if args.catalog.read_bytes() != catalog or scene_hash() != inputs:
        raise RuntimeError("Catalog or scene inputs changed during benchmark")


# Prefer cameras that actually see the moving parts. Compare open and closed
# images only when their pose and lens match, excluding the shutter flag.
stress = []
pairs = []
roof = next((v for v in ("galleria-roof-open", "galleria-stone-open") if v in poses), None)
west = next((v for v in ("hall-atrium-shutter-closed", "west-hall-closed",
                         "hall-atrium-shutter-pair", "west-hall-reverse", "west-hall-glass")
             if v in poses and poses[v]["closed"]), None)
if not west:
    west = next((v for v,p in poses.items() if p["closed"]), None)
controls = {"galleria-roof-open":"galleria-roof-covered", "galleria-stone-open":"galleria-stone",
            "hall-atrium-shutter-closed":"hall-atrium-shutter-open", "west-hall-closed":"west-hall-open"}
for name in (roof, west):
    if name is None:
        continue
    control = controls.get(name)
    if (control in poses and not poses[control]["closed"]
            and all(poses[name][k] == poses[control][k] for k in ("x","y","z","yaw","pitch","fov"))):
        pairs.append((control,name))
        stress.append(control)
    stress.append(name)
if not stress:
    parser.error("Catalog needs an open roof or closed shutter camera for the switch request")
if not roof or not west:
    print("Partial switch coverage:", stress, file=sys.stderr)

args.out.mkdir(parents=True,exist_ok=True)
results = {}


def compare(old,new):
    with Image.open(old) as a, Image.open(new) as b:
        if a.size != b.size:
            raise ValueError("Resolution changed")
        diff = ImageChops.difference(a.convert("RGB"),b.convert("RGB"))
        return dict(mae=sum(ImageStat.Stat(diff).mean)/3,peak=max(v for _,v in diff.getextrema()))


def run(cmd,requests):
    with subprocess.Popen(cmd,text=True,stdin=subprocess.PIPE,stdout=subprocess.PIPE) as process:
        try:
            for label,views in requests:
                check_inputs()
                print(json.dumps(views),file=process.stdin,flush=True)
                for line in process.stdout:
                    if line.startswith("PREVIEW_BATCH "):
                        break
                else:
                    raise RuntimeError("No batch result")
                report = json.loads(line.split(" ",1)[1])
                check_inputs()
                if report["status"] or report["views"] != views or report["published"] != views:
                    raise RuntimeError(report)
                # Live inputs can change while queued and revert before
                # the response. Verify what preview actually compiled.
                if report.get("scene_sha256") != inputs or report.get("catalog_sha256") != catalog_hash:
                    raise RuntimeError(f"Preview snapshot differs from benchmark inputs during {label}")
                if report["scene_reused"] != (label in ("repeat","switch","restored")):
                    raise RuntimeError(f"Unexpected scene reuse during {label}: {report}")
                target = args.out/label
                target.mkdir(exist_ok=True)
                stats = {}
                result = dict(report=report,difference=stats,catalog_sha256=catalog_hash,scene_sha256=inputs)
                for name in views:
                    filename = name+".png"
                    path = target/filename
                    path.write_bytes((Path(report["directory"])/filename).read_bytes())
                    if label in ("cold","switch"):
                        continue
                    if label != "initial":
                        stats[name] = compare(args.out/"initial"/filename,path)
                    if args.paired or args.baseline:
                        ref = args.out/"cold" if args.paired else args.baseline
                        delta = compare(ref/filename,path)
                        result.setdefault("baseline_difference",{})[name] = delta
                        if label == "initial":
                            stats[name] = delta
                if label == "switch":
                    result["state_difference"] = {}
                    for control,name in pairs:
                        delta = compare(target/(control+".png"),target/(name+".png"))
                        result["state_difference"][name] = delta
                        if not delta["peak"]:
                            raise RuntimeError(f"No visible change between {control} and {name}")
                results[label] = result
                print(label,report["total_s"],report["scene_reused"],stats,flush=True)
                (args.out/"preview-bench.json").write_text(json.dumps(results,indent=2)+"\n")
        finally:
            process.stdin.close()
        if process.wait():
            raise RuntimeError("Preview process failed")


# Pass the identical catalog bytes to both processes, even across editor saves.
with TemporaryDirectory() as staging:
    frozen = Path(staging)/"poses.json"
    frozen.write_bytes(catalog)
    cmd = [sys.executable,root/"Checks/preview.py","--batch","--catalog",frozen.resolve()]
    if args.cache:
        cmd += ["--cache",args.cache.resolve()]
    if args.paired:
        run(cmd+["--cold"], [("cold",args.views)])
    run(cmd,[("initial",args.views),("repeat",args.views),("switch",stress),("restored",args.views)])
