#!/bin/bash
set -euo pipefail
output=${1:?absolute output zip path required}
cd BigSightWeb
test -s public/data/world.bin
npm ci
npm run build
(cd public && zip -q -0 -r "$output" .)
