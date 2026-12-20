import Foundation
import simd

struct PackedVertex: Hashable {
    var x: Float, y: Float, z: Float
    var nx: Int8, ny: Int8, nz: Int8, reserved: Int8
    var u: Float, v: Float

    init(_ p: V3, _ n: V3, _ uv: P2) {
        x = p.x
        y = p.y
        z = p.z
        nx = Int8(max(-127, min(127, (n.x * 127).rounded())))
        ny = Int8(max(-127, min(127, (n.y * 127).rounded())))
        nz = Int8(max(-127, min(127, (n.z * 127).rounded())))
        reserved = 0
        u = uv.x
        v = uv.y
    }
}

struct Bounds {
    var lo = V3(repeating: .infinity)
    var hi = V3(repeating: -.infinity)
    mutating func add(_ p: V3) {
        lo = simd_min(lo, p)
        hi = simd_max(hi, p)
    }
    mutating func add(_ other: Bounds) {
        lo = simd_min(lo, other.lo)
        hi = simd_max(hi, other.hi)
    }
    var box: PackBox { PackBox(min: [lo.x, lo.y, lo.z], max: [hi.x, hi.y, hi.z]) }
    var floats: [Float] { [lo.x, lo.y, lo.z, hi.x, hi.y, hi.z] }
}

// One file of chunks and instance groups with a compressed quantized SoA payload (v2).
final class TileWriter {
    static let magic: UInt32 = 0x4C54_5342
    private var chunkTable = Data()
    private var groupTable = Data()
    private var chunkPayloads: [([PackedVertex], [UInt16], Bounds)] = []
    private var vertexBytes = 0
    private var indexBytes = 0
    private var matrixData = Data()
    private var pendingGroups: [(Int, Int, Int, Bounds)] = []
    private(set) var chunkCount = 0
    private(set) var triangles = 0
    private(set) var materials = Set<Int>()
    private(set) var bounds = Bounds()

    private func put<T>(_ value: T, to data: inout Data) {
        withUnsafeBytes(of: value) { data.append(contentsOf: $0) }
    }

    private func emit(_ material: Int, _ vertices: [PackedVertex], _ indices: [UInt16]) {
        var b = Bounds()
        for v in vertices { b.add(V3(v.x, v.y, v.z)) }
        for value in [UInt32(material), UInt32(vertexBytes), UInt32(vertices.count),
                      UInt32(indexBytes), UInt32(indices.count)] { put(value, to: &chunkTable) }
        for value in b.floats { put(value, to: &chunkTable) }
        vertexBytes += vertices.count * MemoryLayout<PackedVertex>.stride
        indexBytes += (indices.count * 2 + 3) & ~3
        chunkPayloads.append((vertices, indices, b))
        chunkCount += 1
        triangles += indices.count / 3
        materials.insert(material)
        bounds.add(b)
    }

    // Splits at 65535 vertices so every chunk can use 16-bit indices.
    @discardableResult
    func add(material: Int, vertices: [PackedVertex], indices: [UInt32], countBounds: Bool = true) -> Int {
        let before = chunkCount
        let saved = bounds
        if vertices.count <= 65535 {
            emit(material, vertices, indices.map { UInt16($0) })
        } else {
            var remap: [UInt32: UInt16] = [:]
            var part: [PackedVertex] = [], list: [UInt16] = []
            for i in stride(from: 0, to: indices.count - 2, by: 3) {
                let tri = [indices[i], indices[i + 1], indices[i + 2]]
                if part.count + tri.filter({ remap[$0] == nil }).count > 65535 {
                    emit(material, part, list)
                    remap.removeAll(keepingCapacity: true)
                    part.removeAll(keepingCapacity: true)
                    list.removeAll(keepingCapacity: true)
                }
                for index in tri {
                    if let known = remap[index] {
                        list.append(known)
                    } else {
                        remap[index] = UInt16(part.count)
                        list.append(UInt16(part.count))
                        part.append(vertices[Int(index)])
                    }
                }
            }
            if !list.isEmpty { emit(material, part, list) }
        }
        if !countBounds { bounds = saved }
        return chunkCount - before
    }

    func addGroup(mesh: Int, matrices: [simd_float4x4], bounds b: Bounds, triangles count: Int) {
        pendingGroups.append((mesh, matrixData.count, matrices.count, b))
        for m in matrices {
            for column in [m.columns.0, m.columns.1, m.columns.2, m.columns.3] {
                for value in [column.x, column.y, column.z, column.w] { put(value, to: &matrixData) }
            }
        }
        bounds.add(b)
        triangles += count
    }

    var residentBytes: Int { vertexBytes + indexBytes + matrixData.count }

    func write(to url: URL) -> Int {
        var header = Data()
        for value in [TileWriter.magic, 2, UInt32(chunkCount), UInt32(pendingGroups.count), UInt32(residentBytes),
                      UInt32(vertexBytes)] { put(value, to: &header) }
        // Index and matrix offsets are stored relative to the whole GPU payload.
        var table = chunkTable
        table.withUnsafeMutableBytes { raw in
            for i in 0..<chunkCount {
                let offset = i * 44 + 12
                let value = raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self) + UInt32(vertexBytes)
                raw.storeBytes(of: value, toByteOffset: offset, as: UInt32.self)
            }
        }
        for (mesh, offset, count, b) in pendingGroups {
            for value in [UInt32(mesh), UInt32(vertexBytes + indexBytes + offset), UInt32(count)] {
                put(value, to: &groupTable)
            }
            for value in b.floats { put(value, to: &groupTable) }
        }
        var packed = Data()
        for (vertices, indices, b) in chunkPayloads {
            let span = b.hi - b.lo
            let quantPos = max(span.x, max(span.y, span.z)) <= 64.0
            var u0 = Float.infinity, u1 = -Float.infinity, v0 = Float.infinity, v1 = -Float.infinity
            for v in vertices {
                u0 = min(u0, v.u); u1 = max(u1, v.u)
                v0 = min(v0, v.v); v1 = max(v1, v.v)
            }
            let uSpan = u1 - u0, vSpan = v1 - v0
            let quantUV = u0.isFinite && u1.isFinite && v0.isFinite && v1.isFinite && uSpan <= 4096 && vSpan <= 4096
            let flags: UInt8 = (quantPos ? 1 : 0) | (quantUV ? 2 : 0)
            packed.append(flags)
            if quantPos {
                let sx = span.x > 0 ? 65535.0 / span.x : 0
                let sy = span.y > 0 ? 65535.0 / span.y : 0
                let sz = span.z > 0 ? 65535.0 / span.z : 0
                var px: UInt16 = 0, py: UInt16 = 0, pz: UInt16 = 0
                var dx = [UInt16](), dy = [UInt16](), dz = [UInt16]()
                dx.reserveCapacity(vertices.count); dy.reserveCapacity(vertices.count); dz.reserveCapacity(vertices.count)
                for v in vertices {
                    let qx = UInt16(max(0, min(65535, Int(((v.x - b.lo.x) * sx).rounded()))))
                    let qy = UInt16(max(0, min(65535, Int(((v.y - b.lo.y) * sy).rounded()))))
                    let qz = UInt16(max(0, min(65535, Int(((v.z - b.lo.z) * sz).rounded()))))
                    dx.append(qx &- px); px = qx
                    dy.append(qy &- py); py = qy
                    dz.append(qz &- pz); pz = qz
                }
                dx.withUnsafeBytes { packed.append(contentsOf: $0) }
                dy.withUnsafeBytes { packed.append(contentsOf: $0) }
                dz.withUnsafeBytes { packed.append(contentsOf: $0) }
            } else {
                var xs = [Float](), ys = [Float](), zs = [Float]()
                xs.reserveCapacity(vertices.count); ys.reserveCapacity(vertices.count); zs.reserveCapacity(vertices.count)
                for v in vertices { xs.append(v.x); ys.append(v.y); zs.append(v.z) }
                xs.withUnsafeBytes { packed.append(contentsOf: $0) }
                ys.withUnsafeBytes { packed.append(contentsOf: $0) }
                zs.withUnsafeBytes { packed.append(contentsOf: $0) }
            }
            var nxs = [Int8](), nys = [Int8](), nzs = [Int8]()
            nxs.reserveCapacity(vertices.count); nys.reserveCapacity(vertices.count); nzs.reserveCapacity(vertices.count)
            for v in vertices { nxs.append(v.nx); nys.append(v.ny); nzs.append(v.nz) }
            nxs.withUnsafeBytes { packed.append(contentsOf: $0) }
            nys.withUnsafeBytes { packed.append(contentsOf: $0) }
            nzs.withUnsafeBytes { packed.append(contentsOf: $0) }
            if quantUV {
                for value in [u0, v0, uSpan, vSpan] { put(value, to: &packed) }
                let su = uSpan > 0 ? 65535.0 / uSpan : 0
                let sv = vSpan > 0 ? 65535.0 / vSpan : 0
                var pu: UInt16 = 0, pv: UInt16 = 0
                var du = [UInt16](), dv = [UInt16]()
                du.reserveCapacity(vertices.count); dv.reserveCapacity(vertices.count)
                for v in vertices {
                    let qu = UInt16(max(0, min(65535, Int(((v.u - u0) * su).rounded()))))
                    let qv = UInt16(max(0, min(65535, Int(((v.v - v0) * sv).rounded()))))
                    du.append(qu &- pu); pu = qu
                    dv.append(qv &- pv); pv = qv
                }
                du.withUnsafeBytes { packed.append(contentsOf: $0) }
                dv.withUnsafeBytes { packed.append(contentsOf: $0) }
            } else {
                var us = [Float](), vs = [Float]()
                us.reserveCapacity(vertices.count); vs.reserveCapacity(vertices.count)
                for v in vertices { us.append(v.u); vs.append(v.v) }
                us.withUnsafeBytes { packed.append(contentsOf: $0) }
                vs.withUnsafeBytes { packed.append(contentsOf: $0) }
            }
            var pi: UInt16 = 0
            var di = [UInt16]()
            di.reserveCapacity(indices.count)
            for idx in indices { di.append(idx &- pi); pi = idx }
            di.withUnsafeBytes { packed.append(contentsOf: $0) }
        }
        packed.append(matrixData)
        var packedLen = Data()
        put(UInt32(packed.count), to: &packedLen)
        let file = header + table + groupTable + packedLen + PackCodec.compress(packed)
        try! file.write(to: url)
        return file.count
    }
}

struct LocationRule {
    var id: String
    var name: String
    var floors: [(String, Float)]
    var contains: (P2) -> Bool

    var packFloors: [PackFloor] {
        floors.indices.map { i in
            PackFloor(label: floors[i].0, minY: i == 0 ? -1000 : floors[i].1,
                      maxY: i + 1 < floors.count ? floors[i + 1].1 : 1000)
        }
    }

    func floor(_ y: Float) -> Int {
        var index = 0
        for i in floors.indices where y >= floors[i].1 { index = i }
        return index
    }
}

struct TileKey: Hashable {
    var layer: Int
    var tier: Int
    var location: Int
    var floor: Int
    var x: Int
    var z: Int
}

struct VertexSlot: Hashable {
    var key: TileKey
    var material: Int
    var vertex: PackedVertex
}

final class TileBuilder {
    var chunks: [Int: ([PackedVertex], [UInt32])] = [:]
    var instances: [Int: [simd_float4x4]] = [:]
}

final class Tiler {
    let tiers: [PackTier]
    let rules: [LocationRule]
    private var raster: [UInt8] = []
    private let origin: P2
    private let columns: Int
    private let rows: Int
    private let pitch: Float = 2
    var fineShare: Float = 0
    private var welded: [VertexSlot: UInt32] = [:]
    var tiles: [TileKey: TileBuilder] = [:]
    var tierTriangles = [0, 0, 0]

    init(tiers: [PackTier], rules: [LocationRule], lo: P2, hi: P2) {
        self.tiers = tiers
        self.rules = rules
        origin = lo
        columns = Int(((hi.x - lo.x) / pitch).rounded(.up)) + 1
        rows = Int(((hi.y - lo.y) / pitch).rounded(.up)) + 1
        raster = [UInt8](repeating: 0, count: columns * rows)
        let fallback = rules.count - 1
        DispatchQueue.concurrentPerform(iterations: rows) { r in
            for c in 0..<columns {
                let q = origin + P2(Float(c) + 0.5, Float(r) + 0.5) * pitch
                let id = UInt8(rules.firstIndex { $0.contains(q) } ?? fallback)
                raster.withUnsafeMutableBufferPointer { $0[r * columns + c] = id }
            }
        }
    }

    func location(_ q: P2) -> Int {
        let c = min(columns - 1, max(0, Int((q.x - origin.x) / pitch)))
        let r = min(rows - 1, max(0, Int((q.y - origin.y) / pitch)))
        return Int(raster[r * columns + c])
    }

    func key(tier: Int, centre: V3, layer: Int) -> TileKey {
        let loc = location(P2(centre.x, centre.z))
        let cell = tiers[tier].cell
        return TileKey(layer: layer, tier: tier, location: loc, floor: tier == 0 ? -1 : rules[loc].floor(centre.y),
                       x: Int((centre.x / cell).rounded(.down)), z: Int((centre.z / cell).rounded(.down)))
    }

    func tier(forSize size: Float) -> Int {
        size >= tiers[0].minimumFeature ? 0 : (size >= tiers[1].minimumFeature ? 1 : 2)
    }

    // Feature size is the diagonal of each welded connected piece, so a roof of small
    // panels stays visible at range while furniture and fittings load only nearby.
    private func featureTiers(_ mesh: RawMesh, whole: Bool) -> [UInt8] {
        let count = mesh.positions.count
        var order = [UInt64](repeating: 0, count: count)
        for i in 0..<count {
            let p = mesh.positions[i]
            func q(_ v: Float) -> UInt64 { UInt64(max(0, min(2_097_151, Int((v * 500).rounded()) + 1_048_576))) }
            order[i] = q(p.x) << 42 | q(p.y) << 21 | q(p.z)
        }
        var sorted = Array(0..<UInt32(count))
        sorted.sort { order[Int($0)] < order[Int($1)] }
        var weld = [UInt32](repeating: 0, count: count)
        var groups: UInt32 = 0
        for (i, v) in sorted.enumerated() {
            if i > 0 && order[Int(v)] != order[Int(sorted[i - 1])] { groups += 1 }
            weld[Int(v)] = groups
        }
        var parent = Array(0...groups)
        func find(_ a: UInt32) -> UInt32 {
            var root = a
            while parent[Int(root)] != root { root = parent[Int(root)] }
            var cursor = a
            while parent[Int(cursor)] != root {
                let next = parent[Int(cursor)]
                parent[Int(cursor)] = root
                cursor = next
            }
            return root
        }
        for i in stride(from: 0, to: mesh.indices.count - 2, by: 3) {
            let a = find(weld[Int(mesh.indices[i])])
            let b = find(weld[Int(mesh.indices[i + 1])])
            let c = find(weld[Int(mesh.indices[i + 2])])
            let m = min(a, b, c)
            parent[Int(a)] = m
            parent[Int(b)] = m
            parent[Int(c)] = m
        }
        var boxes = [Bounds](repeating: Bounds(), count: Int(groups) + 1)
        for i in 0..<count { boxes[Int(find(weld[i]))].add(mesh.positions[i]) }
        var result = [UInt8](repeating: 0, count: mesh.indices.count / 3)
        // Small pieces that touch, such as the panels of a clad wall, count as one sparse assembly.
        let small = tiers[1].minimumFeature
        var pieces = [UInt32](repeating: 0, count: Int(groups) + 1)
        for t in 0..<result.count { pieces[Int(find(weld[Int(mesh.indices[t * 3])]))] += 1 }
        var assembly = Array(0...groups)
        func top(_ a: UInt32) -> UInt32 {
            var root = a
            while assembly[Int(root)] != root { root = assembly[Int(root)] }
            assembly[Int(a)] = root
            return root
        }
        var cells: [SIMD3<Int32>: [UInt32]] = [:]
        for g in 0...groups where pieces[Int(g)] > 0 && simd_length(boxes[Int(g)].hi - boxes[Int(g)].lo) < small {
            let lo = boxes[Int(g)].lo - 0.03, hi = boxes[Int(g)].hi + 0.03
            func cell(_ v: V3) -> SIMD3<Int32> { SIMD3(Int32((v.x / 2).rounded(.down)), Int32((v.y / 2).rounded(.down)), Int32((v.z / 2).rounded(.down))) }
            let a = cell(lo), b = cell(hi)
            for x in a.x...b.x {
                for y in a.y...b.y {
                    for z in a.z...b.z {
                        let key = SIMD3(x, y, z)
                        var list = cells[key] ?? []
                        cells[key] = nil
                        if list.count > 300 {
                            assembly[Int(top(g))] = top(list[0])
                        } else {
                            for other in list {
                                let o = boxes[Int(other)]
                                if lo.x <= o.hi.x && hi.x >= o.lo.x && lo.y <= o.hi.y && hi.y >= o.lo.y && lo.z <= o.hi.z && hi.z >= o.lo.z {
                                    assembly[Int(top(g))] = top(other)
                                }
                            }
                        }
                        list.append(g)
                        cells[key] = list
                    }
                }
            }
        }
        var joined = [Bounds](repeating: Bounds(), count: Int(groups) + 1)
        var joinedPieces = [UInt32](repeating: 0, count: Int(groups) + 1)
        for g in 0...groups where pieces[Int(g)] > 0 {
            let root = Int(top(g))
            joined[root].add(boxes[Int(g)])
            joinedPieces[root] += pieces[Int(g)]
        }
        func assembled(_ g: UInt32) -> Bool {
            let root = Int(top(g))
            let e = joined[root].hi - joined[root].lo
            guard simd_length(e) >= small else { return false }
            let sorted = [e.x, e.y, e.z].sorted()
            return Float(joinedPieces[root]) <= 16 * sorted[2] * max(sorted[1], 0.5)
        }
        var fineArea = [Float](repeating: 0, count: Int(groups) + 1)
        var wholeArea = [Float](repeating: 0, count: Int(groups) + 1)
        for t in 0..<result.count {
            let a = mesh.positions[Int(mesh.indices[t * 3])]
            let b = mesh.positions[Int(mesh.indices[t * 3 + 1])]
            let c = mesh.positions[Int(mesh.indices[t * 3 + 2])]
            let area = simd_length(simd_cross(b - a, c - a)) / 2
            let group = Int(find(weld[Int(mesh.indices[t * 3])]))
            wholeArea[group] += area
            if area < 0.0015 { fineArea[group] += area }
        }
        for t in 0..<result.count {
            let a = mesh.positions[Int(mesh.indices[t * 3])]
            let b = mesh.positions[Int(mesh.indices[t * 3 + 1])]
            let c = mesh.positions[Int(mesh.indices[t * 3 + 2])]
            let group = find(weld[Int(mesh.indices[t * 3])])
            let box = boxes[Int(group)]
            let whole = whole || assembled(group)
            var level = tier(forSize: whole ? max(small, simd_length(box.hi - box.lo)) : simd_length(box.hi - box.lo))
            // Fine triangles inside a large connected lattice still wait for a closer view.
            let area = simd_length(simd_cross(b - a, c - a)) / 2
            if level == 0 && area < 0.08 { level = 1 }
            if level == 1 && area < 0.0015 && !whole {
                // A piece made mostly of fine triangles would vanish, so it stays unless it is under a pixel wide.
                let fine = fineArea[Int(group)] > fineShare * wholeArea[Int(group)]
                if !fine || simd_length(box.hi - box.lo) < (fineShare > 0 ? 0.06 : 0) { level = 2 }
            }
            result[t] = UInt8(level)
        }
        return result
    }

    func add(material: Int, mesh: RawMesh, layer: Int = -1, whole: Bool = false) {
        welded.removeAll(keepingCapacity: true)
        let levels = featureTiers(mesh, whole: whole)
        var remaps: [TileKey: [UInt32: UInt32]] = [:]
        for t in 0..<levels.count {
            let ids = [mesh.indices[t * 3], mesh.indices[t * 3 + 1], mesh.indices[t * 3 + 2]]
            let centre = (mesh.positions[Int(ids[0])] + mesh.positions[Int(ids[1])] + mesh.positions[Int(ids[2])]) / 3
            let k = key(tier: Int(levels[t]), centre: centre, layer: layer)
            tierTriangles[Int(levels[t])] += 1
            let tile = tiles[k] ?? {
                let created = TileBuilder()
                tiles[k] = created
                return created
            }()
            var chunk = tile.chunks[material] ?? ([], [])
            tile.chunks[material] = nil
            var remap = remaps[k] ?? [:]
            remaps[k] = nil
            for id in ids {
                if let known = remap[id] {
                    chunk.1.append(known)
                } else {
                    let vertex = PackedVertex(mesh.positions[Int(id)], mesh.normals[Int(id)], mesh.uvs[Int(id)])
                    let slot = VertexSlot(key: k, material: material, vertex: vertex)
                    let index = welded[slot] ?? UInt32(chunk.0.count)
                    if index == chunk.0.count {
                        welded[slot] = index
                        chunk.0.append(vertex)
                    }
                    remap[id] = index
                    chunk.1.append(index)
                }
            }
            remaps[k] = remap
            tile.chunks[material] = chunk
        }
    }

    func add(prototype id: Int, _ prototype: Prototype) {
        for m in prototype.instances {
            var b = Bounds()
            for i in 0..<8 {
                let corner = V3(i & 1 == 0 ? prototype.lo.x : prototype.hi.x, i & 2 == 0 ? prototype.lo.y : prototype.hi.y,
                                i & 4 == 0 ? prototype.lo.z : prototype.hi.z)
                let p = m * SIMD4(corner.x, corner.y, corner.z, 1)
                b.add(V3(p.x, p.y, p.z))
            }
            // Instances are cheap to keep, so props such as trees stay visible at mid range.
            let level = 1
            let k = key(tier: level, centre: (b.lo + b.hi) / 2, layer: -1)
            let tile = tiles[k] ?? {
                let created = TileBuilder()
                tiles[k] = created
                return created
            }()
            tile.instances[id, default: []].append(m)
        }
    }
}
