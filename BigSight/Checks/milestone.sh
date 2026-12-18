#!/bin/sh
# Run from a stable checkout. Each phase queues independently.
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../Verification
log=$(mktemp ../Verification/.keyboard.XXXXXX)
trap 'rm -f "$log"' EXIT
Checks/keyboard.sh > "$log" || {
    cat "$log"
    exit 1
}
cat "$log"
mv "$log" ../Verification/keyboard.log
Checks/run.sh
Checks/release.sh "$@"
