#!/bin/sh
# Bakes BigSight/Shared into a streamable package: ./bake.sh [OUTPUT_DIR] [bake options]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$here/build/BigSight.bspack}
[ $# -gt 0 ] && shift
case "$out" in /*) ;; *) out=$PWD/$out ;; esac
cache=${BIGSIGHT_BAKE_CACHE:-${TMPDIR:-/tmp}/BigSightBakeCache}
build=$cache/build-$(printf %s "$here" | shasum | cut -c1-12)
mkdir -p "$cache/textures" "$build"
shared=$here/../BigSight/Shared
loader=$here/Loader/Sources/BigSightPack
set -- "$@" --source "$(git -C "$here" rev-parse --short HEAD 2>/dev/null || echo unknown)" --cache "$cache/textures"
stamp=$({ swiftc --version 2>/dev/null; cat "$here/bake.sh" "$shared"/*.swift "$here"/Bake/*.swift "$loader/Manifest.swift" "$loader/Navigation.swift" "$loader/Route.swift"; } | shasum | cut -d' ' -f1)
if [ ! -x "$build/bake" ] || [ "$(cat "$build/stamp" 2>/dev/null)" != "$stamp" ]; then
    echo "Compiling the baker…"
    rm -f "$build/stamp"
    python3 - "$build" "$shared"/*.swift "$here"/Bake/*.swift "$loader/Manifest.swift" "$loader/Navigation.swift" "$loader/Route.swift" <<'EOS'
import json, sys
from pathlib import Path
build = Path(sys.argv[1])
outputs = {"": {"swift-dependencies": str(build/"master.swiftdeps")}}
for source in sys.argv[2:]:
    stem = build/Path(source).stem
    outputs[source] = {"object": f"{stem}.o", "swift-dependencies": f"{stem}.swiftdeps", "dependencies": f"{stem}.d"}
(build/"outputs.json").write_text(json.dumps(outputs))
EOS
    swiftc -O -incremental -j 4 -suppress-warnings -output-file-map "$build/outputs.json" \
        "$shared"/*.swift "$here"/Bake/*.swift \
        "$loader/Manifest.swift" "$loader/Navigation.swift" "$loader/Route.swift" -o "$build/bake"
    echo "$stamp" > "$build/stamp"
fi
"$build/bake" "$shared/Resources/context.json" "$out" "$@"
du -sh "$out"
