#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -f "$work/check" "$work/context.json"; rmdir "$work"' EXIT
cp Shared/Resources/context.json "$work/context.json"
python3 Checks/schedule.py --phase keyboard-build -- swiftc Shared/*.swift Mac/AppDelegate.swift Mac/GameView.swift Mac/HUD.swift Checks/Keyboard/main.swift -o "$work/check"
python3 Checks/schedule.py --phase keyboard -- "$work/check"
