#!/bin/bash
set -euo pipefail
archive=${1:?absolute model archive path required}
output=${2:?absolute output zip path required}
cd BigSightWeb
# Eliminate stale tiles and prevent a missing export passing against the snapshot.
rm -rf public/data
rm -f public/context.json
tar -xf "$archive" -C public
test -s public/data/world.bin
cmp public/context.json ../BigSight/Shared/Resources/context.json
npm ci
npm run build
(cd public && zip -q -0 -r "$output" .)
