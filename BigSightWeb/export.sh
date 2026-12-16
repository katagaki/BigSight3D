#!/bin/sh
set -eu
mkdir -p raw public/data
sed 's/private var /var /' snapshot/Mesh.swift > raw/Mesh.swift
sed '/let surface = material(for: mat)/a\
            mesh(b,surface,String(describing:mat))
' snapshot/SceneBuilder.swift >raw/SceneBuilder.swift
swiftc -O -whole-module-optimization snapshot/Context.swift snapshot/Geometry.swift snapshot/Layout.swift snapshot/PlanWalls.swift snapshot/Player.swift snapshot/World.swift raw/*.swift main.swift -o raw/export
raw/export
