#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
out=../Verification
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -f "$work/check"; rmdir "$work"' EXIT
python3 Checks/schedule.py --phase regression-build -- swiftc -O -whole-module-optimization Shared/*.swift Checks/main.swift -o "$work/check"
python3 Checks/schedule.py --phase routes-render -- sh -ec '
    log=$(mktemp "$2/.routes.XXXXXX")
    status=0
    "$1" "$2" Shared/Resources/context.json render > "$log" || status=$?
    cat "$log"
    mv "$log" "$2/routes.log"
    exit "$status"
' regression "$work/check" "$out"
