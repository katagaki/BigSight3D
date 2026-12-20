#!/bin/sh
# Bakes BigSight/Shared into a streamable package: ./bake.sh [OUTPUT_DIR] [bake options]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$here/build/BigSight.bspack}
[ $# -gt 0 ] && shift
case "$out" in /*) ;; *) out=$PWD/$out ;; esac
cache=${BIGSIGHT_BAKE_CACHE:-${TMPDIR:-/tmp}/BigSightBakeCache}
mkdir -p "$cache/textures"
shared=$here/../BigSight/Shared
loader=$here/Loader/Sources/BigSightPack
set -- "$@" --source "$(git -C "$here" rev-parse --short HEAD 2>/dev/null || echo unknown)" --cache "$cache/textures"
stamp=$(cat "$shared"/*.swift "$here"/Bake/*.swift "$loader/Manifest.swift" "$loader/Navigation.swift" "$loader/Route.swift" | shasum | cut -d' ' -f1)
if [ ! -x "$cache/bake" ] || [ "$(cat "$cache/stamp" 2>/dev/null)" != "$stamp" ]; then
    echo "Compiling the baker…"
    swiftc -O -j 4 -suppress-warnings "$shared"/*.swift "$here"/Bake/*.swift \
        "$loader/Manifest.swift" "$loader/Navigation.swift" "$loader/Route.swift" -o "$cache/bake"
    echo "$stamp" > "$cache/stamp"
fi
"$cache/bake" "$shared/Resources/context.json" "$out" "$@"
du -sh "$out"
