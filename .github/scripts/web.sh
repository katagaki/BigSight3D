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
npx --no-install wrangler deploy --dry-run
if [[ ${RUNNER_OS:-} == Linux ]]; then
  npx --no-install playwright install --with-deps chromium
else
  npx --no-install playwright install chromium
fi
python3 -m http.server 8787 --bind 127.0.0.1 --directory public > /dev/null 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
curl --retry 10 --retry-connrefused --retry-delay 1 -fsS http://127.0.0.1:8787/ -o /dev/null
kill -0 "$server"
npm test
node layout-test.mjs
node touch-test.mjs
(cd public && zip -q -0 -r "$output" .)
