"""Incremental local preview. Full milestone checks remain in run.sh and keyboard.sh."""
from pathlib import Path
import argparse, fcntl, hashlib, json, os, subprocess, time

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("views", nargs="*")
parser.add_argument("--catalog", type=Path, help="Replace the default seed and milestone cameras")
parser.add_argument("--affected", action="store_true", help="Select smoke views by changed source file")
parser.add_argument("--watch", action="store_true")
parser.add_argument("--cache", type=Path, default=Path.home()/"Library/Caches/BigSightPreview"/hashlib.sha256(str(ROOT).encode()).hexdigest()[:12])
args = parser.parse_args()
cache = args.cache.resolve()
frames = cache/"views"
frames.mkdir(parents=True, exist_ok=True)
lock = (cache/"lock").open("w")
fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
seed = Path("Checks/Preview/seed.json")
milestone = ROOT.parent/"Verification/cameras.json"
if args.catalog and not args.catalog.is_file():
    parser.error("Missing catalog "+str(args.catalog))

def catalogs():
    if args.catalog:
        return [args.catalog]
    return [seed,milestone] if milestone.is_file() else [seed]

def poses():
    cameras = {}
    for path in catalogs():
        cameras.update(json.loads(path.read_text()))
    return cameras
if args.affected and args.views:
    parser.error("Choose either --affected or explicit cameras")
groups = {
    "EntranceDetails.swift": "tower-elevation tower-diamond tower-grille tower-recess tower-lamps tower-escalator-span hall-folds",
    "AtriumDetails.swift": "hall-atrium-photo40 hall-west-side-light west-bays-room west-registers",
    "SouthDetails.swift": "garage-photo garage-deck pier-parking hall-park-shades hall-park-inside quay-path quay-fence south-four-ducts",
    "ArcadeGlass.swift": "east-truss east-registers east-lobby-step galleria-shop-arcade galleria-roof-covered galleria-rail galleria-window galleria-crossing-fit",
}
def select_views(changes, available):
    if not args.affected:
        return args.views
    names = {Path(path).name for path in changes}
    areas = names if names and names <= groups.keys() else groups.keys()
    selected = sorted({view for key in areas for view in groups[key].split() if view in available})
    if not selected:
        parser.error("Catalog has no matching smoke views")
    return selected

unknown = set(args.views)-set(poses())
if unknown:
    parser.error("Missing cameras in "+str(catalogs())+": "+", ".join(sorted(unknown)))

def sources():
    return sorted(Path("Shared").glob("*.swift"))+[Path("Checks/Preview/main.swift")]

def stamp():
    return [(str(p),p.stat().st_mtime_ns) for p in sources()+catalogs()+[Path("Shared/Resources/context.json")]]

def snapshot():
    # Multiple editors may save during a compile. Copy only changed bytes
    # into a stable tree so Swift can still reuse unaffected object files.
    root = cache/"snapshot"
    while True:
        before = stamp()
        files = sources()
        for src in files+[Path("Shared/Resources/context.json")]:
            dst = root/src
            data = src.read_bytes()
            if not dst.exists() or dst.read_bytes() != data:
                dst.parent.mkdir(parents=True,exist_ok=True)
                tmp = dst.with_suffix(".tmp")
                tmp.write_bytes(data)
                tmp.replace(dst)
        cameras = poses()
        if before == stamp():
            return root,files,cameras,before

def run(views, start, root, files, cameras):
    mapping = {"":{"swift-dependencies":str(cache/"master.swiftdeps")}}
    for p in files:
        mapping[str(p)] = {kind:str(cache/(p.stem+suffix)) for kind,suffix in
                            [("object",".o"),("swift-dependencies",".swiftdeps"),("dependencies",".d")]}
    output_map = cache/"outputs.json"
    data = json.dumps(mapping,indent=2)
    if not output_map.exists() or output_map.read_text()!=data:
        output_map.write_text(data)
    binary = cache/"preview"
    existing = {p:p.stat().st_mtime_ns for p in cache.glob("*.o")}
    subprocess.run(["swiftc","-incremental","-j","4","-module-name","BigSightPreview",
                    "-output-file-map",output_map,*files,"-o",binary],check=True,cwd=root)
    compiled = time.monotonic()
    changed = sorted(p.stem for p in cache.glob("*.o") if p.stat().st_mtime_ns!=existing.get(p))
    catalog = cache/"poses.json"
    catalog.write_text(json.dumps(cameras))
    result = subprocess.run([binary,frames,catalog,*views],cwd=root)
    end = time.monotonic()
    report = dict(build_s=round(compiled-start,2),checks_and_render_s=round(end-compiled,2),
                  total_s=round(end-start,2),rebuilt=changed,views=views,status=result.returncode)
    with (cache/"timings.jsonl").open("a") as log:
        print(json.dumps(report),file=log)
    print(frames,report,flush=True)
    return result.returncode

history = cache/"affected.json"
last = None
previous = json.loads(history.read_text()) if args.affected and history.exists() else {}
while True:
    current = stamp()
    if current != last:
        last = current
        try:
            start = time.monotonic()
            root,files,cameras,last = snapshot()
            now = dict(last)
            changes = {key for key in now.keys() | previous.keys() if now.get(key) != previous.get(key)}
            views = select_views(changes, cameras)
            if set(views)-set(cameras):
                parser.error("Camera removed during snapshot")
            status = run(views, start, root, files, cameras)
            if args.affected and status == 0:
                tmp = history.with_suffix(".tmp")
                tmp.write_text(json.dumps(now))
                tmp.replace(history)
                previous = now
        except subprocess.CalledProcessError as exc:
            status = exc.returncode
        if not args.watch:
            raise SystemExit(status)
    time.sleep(1)
