#!/bin/sh
set -eu
mkdir -p raw public/data
stamp=$(cat snapshot/*.swift main.swift | shasum | cut -d' ' -f1)
if [ ! -x raw/export ] || [ "$(cat raw/stamp 2>/dev/null || true)" != "$stamp" ]; then
    sed 's/private var /var /' snapshot/Mesh.swift > raw/Mesh.swift
    # Fail before exporting if the shared material loop has moved.
    awk '/^            geometry.materials = \[surface\]/ {
        print
        print "            mesh(b,surface,String(describing:mat))"
        count++
        next
    }
    {print}
    END {if (count != 1) exit 1}' snapshot/SceneBuilder.swift >raw/SceneBuilder.swift
    set -- raw/Mesh.swift raw/SceneBuilder.swift main.swift
    for source in snapshot/*.swift; do
        case "$source" in snapshot/Mesh.swift|snapshot/SceneBuilder.swift) continue;; esac
        set -- "$@" "$source"
    done
    swiftc -O -j 4 -suppress-warnings "$@" -o raw/export
    echo "$stamp" > raw/stamp
fi
raw/export
cp snapshot/Resources/context.json public/context.json
