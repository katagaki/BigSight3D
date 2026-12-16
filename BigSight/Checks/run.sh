#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
out=../Verification
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -f "$work/check"; rmdir "$work"' EXIT
swiftc -O -whole-module-optimization Shared/*.swift Checks/main.swift -o "$work/check"
status=0
"$work/check" "$out" Shared/Resources/context.json render > "$out/routes.log" || status=$?
cat "$out/routes.log"
exit "$status"
