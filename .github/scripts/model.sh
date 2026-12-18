#!/bin/bash
# Export from the same revision as the Mac app without changing tracked assets.
set -euo pipefail
out=${1:?absolute output archive path required}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -R BigSight/Shared "$work/snapshot"
cp BigSightWeb/{export.sh,main.swift,pack.mjs} "$work/"
cd "$work"
sh export.sh
node pack.mjs
tar -cf "$out" -C public context.json data
