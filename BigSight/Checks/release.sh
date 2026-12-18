#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
derived=${1:-"$HOME/Library/Developer/Xcode/DerivedData/BigSight-local"}
python3 Checks/schedule.py --phase release -- sh -ec '
    xcodebuild -project BigSight.xcodeproj -scheme BigSight -configuration Release \
        -derivedDataPath "$1" build
    codesign --verify --deep --strict "$1/Build/Products/Release/Big Sight.app"
' release "$derived"
