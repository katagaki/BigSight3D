"""Incremental local preview. Full milestone checks remain in run.sh and keyboard.sh."""
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse, fcntl, hashlib, json, os, subprocess, sys, time
from preview_worker import Worker, scene_key
from preview_manifest import publish, reusable_views, validate_views
from schedule import heavy_phase, nested_job

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("views", nargs="*")
parser.add_argument("--catalog", type=Path, help="Replace the default seed and milestone cameras")
parser.add_argument("--affected", action="store_true", help="Select smoke views by changed source file")
parser.add_argument("--watch", action="store_true")
parser.add_argument("--batch", action="store_true", help="Read one JSON array of cameras per stdin line")
parser.add_argument("--cold", action="store_true", help="Disable scene reuse for parity tests")
parser.add_argument("--cache", type=Path, default=Path.home()/"Library/Caches/BigSightPreview"/hashlib.sha256(str(ROOT).encode()).hexdigest()[:12])
parser.add_argument("--reuse-frames", action="store_true",
                    help="One-shot only: check geometry and render only missing or changed frames")
args = parser.parse_args()
if args.reuse_frames and (args.cold or args.batch or args.watch):
    parser.error("--reuse-frames requires a one-shot preview without --cold")
if args.batch and (args.watch or args.affected or args.views):
    parser.error("--batch takes camera names from stdin only")
worker = Worker() if (args.batch or args.watch) and not args.cold else None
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
    "EntranceDetails.swift": "tower-elevation tower-diamond tower-grille tower-recess tower-lamps tower-escalator-span hall-folds tower-pier-board tower-glass-piers",
    "AtriumDetails.swift": "hall-atrium-photo40 hall-west-side-light west-bays-room west-registers",
    "SouthDetails.swift": "garage-photo garage-deck pier-parking hall-park-shades hall-park-inside quay-path quay-fence south-four-ducts quay-kick-plates garage-quay-eye south-step-approach south-step-return",
    "ArcadeGlass.swift": "east-truss east-registers east-lobby-step galleria-shop-arcade galleria-roof-covered galleria-rail galleria-window galleria-crossing-fit galleria-crossing-trusses east-one-louvre galleria-inlays",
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

if args.views:
    unknown = set(args.views)-set(poses())
    if unknown:
        parser.error("Missing cameras in "+str(catalogs())+": "+", ".join(sorted(unknown)))

def sources():
    return sorted(Path("Shared").glob("*.swift"))+[Path("Checks/Preview/main.swift")]

context_file = Path("Shared/Resources/context.json")


def stamp():
    return [(str(p),hashlib.sha256(p.read_bytes()).hexdigest())
            for p in sources()+[context_file]+catalogs()]


def snapshot():
    # Hash the bytes actually staged. A save and revert between two live
    # stamps could otherwise label a transient copy with the original hash.
    root = cache/"snapshot"
    while True:
        files = sources()
        captured = []
        scene = hashlib.sha256()
        for src in files+[context_file]:
            dst = root/src
            data = src.read_bytes()
            checksum = hashlib.sha256(data)
            captured.append((str(src),checksum.hexdigest()))
            # Match benchmark_preview.scene_hash without rereading the tree.
            scene.update(str(src).encode() + b"\0")
            scene.update(checksum.digest())
            if not dst.exists() or dst.read_bytes() != data:
                dst.parent.mkdir(parents=True,exist_ok=True)
                tmp = dst.with_suffix(".tmp")
                tmp.write_bytes(data)
                tmp.replace(dst)
            del data
        # Decode only a stable capture so a partial in-place catalog save
        # that finishes before validation can be retried without a parse.
        catalogs_read = []
        for path in catalogs():
            raw = path.read_bytes()
            captured.append((str(path),hashlib.sha256(raw).hexdigest()))
            catalogs_read.append(raw)
        if captured == stamp():
            cameras = {}
            for raw in catalogs_read:
                cameras.update(json.loads(raw))
            return root,files,cameras,captured,scene.hexdigest()

def run(views, start, root, files, cameras, wait, phase_fd):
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
    # Synchronous jobs must retain the lock if this controller exits early.
    # Never pass it to the resident worker, which outlives the request.
    child = nested_job(phase_fd)
    subprocess.run(["swiftc","-incremental","-j","4","-module-name","BigSightPreview",
                    "-output-file-map",output_map,*files,"-o",binary],check=True,cwd=root,**child)
    compiled = time.monotonic()
    changed = sorted(p.stem for p in cache.glob("*.o") if p.stat().st_mtime_ns!=existing.get(p))
    catalog = cache/"poses.json"
    catalog.write_text(json.dumps(cameras))
    reused, timings = False, {}
    with TemporaryDirectory(dir=cache, prefix="request-") as directory:
        staged = Path(directory)
        # Only reuse verified program identities. A missing executable
        # must never match a previously running scene or cached frames.
        key = scene_key(root,files,binary) if binary.is_file() else os.urandom(32)
        hits = reusable_views(frames,views,key.hex(),cameras) if args.reuse_frames else set()
        pending = [name for name in views if name not in hits]
        if worker is None or not views:
            result = subprocess.run([binary,staged,catalog,*pending],cwd=root,**child,
                                    stdout=subprocess.PIPE,text=True)
            status = result.returncode
            # Persist startup costs even for a single request. The benchmark
            # controller reads only PREVIEW_BATCH and discards ordinary logs.
            for line in (result.stdout or "").splitlines():
                print(line,flush=True)
                if line.startswith("Preview timings "):
                    profile = json.loads(line[len("Preview timings "):])
                    timings["cold"] = profile["timings"]
        else:
            status,reused,timings = worker.render(key,root,binary,staged,catalog,views)
        if not status:
            publish(frames,staged,pending,key.hex(),cameras)
            if hits and validate_views(frames,views) is None:
                raise RuntimeError("Lost preview manifest")
    end = time.monotonic()
    report = dict(wait_s=round(wait,2),scene_reused=reused,phases=timings,build_s=round(compiled-start,2),checks_and_render_s=round(end-compiled,2),
                  total_s=round(end-start,2),rebuilt=changed,views=views,status=status)
    report["cached_views"] = sorted(hits)
    return report

def respond(report):
    report["published"] = report["views"] if not report["status"] else []
    try:
        with (cache/"timings.jsonl").open("a") as log:
            print(json.dumps(report),file=log)
    except OSError as exc:
        print("Cannot record timings:",exc,file=sys.stderr)
    if args.batch:
        print("PREVIEW_BATCH",json.dumps(dict(report,directory=str(frames))),flush=True)
    else:
        print(frames,report,flush=True)

history = cache/"affected.json"
last = None
previous = json.loads(history.read_text()) if args.affected and history.exists() else {}
def requests():
    if args.batch:
        yield from sys.stdin
    else:
        while True:
            try:
                changed = stamp() != last
            except FileNotFoundError:
                if not args.watch:
                    raise
                # An editor can replace a source between glob and read.
                time.sleep(1)
                continue
            if changed:
                yield None
            if not args.watch:
                return
            time.sleep(1)

batch_status = 0
try:
    for requested in requests():
        queued = time.monotonic()
        views = []
        try:
            if args.batch:
                names = json.loads(requested)
                if not isinstance(names,list) or not all(isinstance(v,str) for v in names):
                    raise ValueError("Expected a JSON array of camera names")
                views = names
            # Acquire only for a real job. An idle worker never owns a
            # scheduling slot, even while waiting for another set of poses.
            with heavy_phase("preview") as phase_fd:
                start = time.monotonic()
                root,files,cameras,last,source_digest = snapshot()
                now = dict(last)
                changes = {key for key in now.keys() | previous.keys() if now.get(key) != previous.get(key)}
                if not args.batch:
                    views = select_views(changes, cameras)
                if any("/" in v or "\0" in v or v == "--worker" for v in views):
                    raise ValueError("Invalid camera name")
                unknown = set(views)-set(cameras)
                if unknown:
                    raise ValueError("Unknown cameras: "+", ".join(sorted(unknown)))
                report = run(views,start,root,files,cameras,start-queued,phase_fd)
                report["scene_sha256"] = source_digest
                if args.catalog:
                    report["catalog_sha256"] = now[str(args.catalog)]
                if args.affected and report["status"] == 0:
                    tmp = history.with_suffix(".tmp")
                    tmp.write_text(json.dumps(now))
                    tmp.replace(history)
                    previous = now
        except (subprocess.SubprocessError, OSError, RuntimeError, ValueError) as exc:
            status = exc.returncode if isinstance(exc, subprocess.CalledProcessError) else 1
            report = dict(views=views, status=status, error=str(exc),
                          total_s=round(time.monotonic()-queued,2), scene_reused=False)
        respond(report)
        if args.batch:
            batch_status = batch_status or report["status"]
        elif not args.watch:
            raise SystemExit(report["status"])
    if args.batch:
        raise SystemExit(batch_status)
finally:
    if worker:
        worker.close()
    lock.close()
