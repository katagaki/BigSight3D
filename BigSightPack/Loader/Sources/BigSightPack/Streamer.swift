import Foundation
import Metal
import simd

struct PackChunk {
    var material: Int
    var vertexOffset: Int
    var indexOffset: Int
    var indexCount: Int
    var lo: SIMD3<Float>
    var hi: SIMD3<Float>
}

struct PackGroup {
    var mesh: Int
    var matrixOffset: Int
    var count: Int
    var lo: SIMD3<Float>
    var hi: SIMD3<Float>
}

final class PackBuffer {
    static let magic: UInt32 = 0x4C54_5342
    let buffer: MTLBuffer
    let chunks: [PackChunk]
    let groups: [PackGroup]

    // Decompresses the payload straight into GPU-visible memory.
    init(url: URL, device: MTLDevice) throws {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw PackError.missing(url.lastPathComponent) }
        guard data.count >= 24 else { throw PackError.corrupt(url.lastPathComponent) }
        var chunks: [PackChunk] = [], groups: [PackGroup] = []
        var made: MTLBuffer?
        try data.withUnsafeBytes { raw in
            func u(_ offset: Int) -> Int { Int(raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self)) }
            func v(_ offset: Int) -> SIMD3<Float> {
                SIMD3(raw.loadUnaligned(fromByteOffset: offset, as: Float.self),
                      raw.loadUnaligned(fromByteOffset: offset + 4, as: Float.self),
                      raw.loadUnaligned(fromByteOffset: offset + 8, as: Float.self))
            }
            let version = u(4)
            guard u(0) == Int(PackBuffer.magic), version == 1 || version == 2 else { throw PackError.unsupported(url.lastPathComponent) }
            let chunkCount = u(8), groupCount = u(12), size = u(16)
            let start = 24 + chunkCount * 44 + groupCount * 36
            guard data.count >= start else { throw PackError.corrupt(url.lastPathComponent) }
            var vertexCounts: [Int] = []
            vertexCounts.reserveCapacity(chunkCount)
            for i in 0..<chunkCount {
                let o = 24 + i * 44
                vertexCounts.append(u(o + 8))
                chunks.append(PackChunk(material: u(o), vertexOffset: u(o + 4), indexOffset: u(o + 12), indexCount: u(o + 16),
                                        lo: v(o + 20), hi: v(o + 32)))
            }
            for i in 0..<groupCount {
                let o = 24 + chunkCount * 44 + i * 36
                groups.append(PackGroup(mesh: u(o), matrixOffset: u(o + 4), count: u(o + 8), lo: v(o + 12), hi: v(o + 24)))
            }
            guard let buffer = device.makeBuffer(length: max(size, 16), options: .storageModeShared) else {
                throw PackError.unsupported("buffer allocation")
            }
            if version == 1 {
                guard PackCodec.decompress(UnsafeRawBufferPointer(rebasing: raw[start...]), into: buffer.contents(), count: size) else {
                    throw PackError.corrupt(url.lastPathComponent)
                }
            } else {
                guard data.count >= start + 4 else { throw PackError.corrupt(url.lastPathComponent) }
                let packedSize = u(start)
                var packed = Data(count: packedSize)
                let ok = packed.withUnsafeMutableBytes { dst in
                    PackCodec.decompress(UnsafeRawBufferPointer(rebasing: raw[(start + 4)...]), into: dst.baseAddress!, count: packedSize)
                }
                guard ok else { throw PackError.corrupt(url.lastPathComponent) }
                let dst = buffer.contents()
                try packed.withUnsafeBytes { p in
                    var off = 0
                    func readU8() -> UInt8 { let val = p[off]; off += 1; return val }
                    func readF32() -> Float { let val = p.loadUnaligned(fromByteOffset: off, as: Float.self); off += 4; return val }
                    for i in 0..<chunkCount {
                        let c = chunks[i], vc = vertexCounts[i], ic = c.indexCount
                        let flags = readU8()
                        let vBase = dst.advanced(by: c.vertexOffset)
                        if (flags & 1) != 0 {
                            let sx = (c.hi.x - c.lo.x) / 65535.0
                            let sy = (c.hi.y - c.lo.y) / 65535.0
                            let sz = (c.hi.z - c.lo.z) / 65535.0
                            let xOff = off, yOff = xOff + vc * 2, zOff = yOff + vc * 2
                            off = zOff + vc * 2
                            var px: UInt16 = 0, py: UInt16 = 0, pz: UInt16 = 0
                            for k in 0..<vc {
                                px = px &+ p.loadUnaligned(fromByteOffset: xOff + k * 2, as: UInt16.self)
                                py = py &+ p.loadUnaligned(fromByteOffset: yOff + k * 2, as: UInt16.self)
                                pz = pz &+ p.loadUnaligned(fromByteOffset: zOff + k * 2, as: UInt16.self)
                                let vo = vBase.advanced(by: k * 24)
                                vo.storeBytes(of: c.lo.x + Float(px) * sx, toByteOffset: 0, as: Float.self)
                                vo.storeBytes(of: c.lo.y + Float(py) * sy, toByteOffset: 4, as: Float.self)
                                vo.storeBytes(of: c.lo.z + Float(pz) * sz, toByteOffset: 8, as: Float.self)
                            }
                        } else {
                            let xOff = off, yOff = xOff + vc * 4, zOff = yOff + vc * 4
                            off = zOff + vc * 4
                            for k in 0..<vc {
                                let vo = vBase.advanced(by: k * 24)
                                vo.storeBytes(of: p.loadUnaligned(fromByteOffset: xOff + k * 4, as: Float.self), toByteOffset: 0, as: Float.self)
                                vo.storeBytes(of: p.loadUnaligned(fromByteOffset: yOff + k * 4, as: Float.self), toByteOffset: 4, as: Float.self)
                                vo.storeBytes(of: p.loadUnaligned(fromByteOffset: zOff + k * 4, as: Float.self), toByteOffset: 8, as: Float.self)
                            }
                        }
                        let nxOff = off, nyOff = nxOff + vc, nzOff = nyOff + vc
                        off = nzOff + vc
                        for k in 0..<vc {
                            let vo = vBase.advanced(by: k * 24)
                            vo.storeBytes(of: p[nxOff + k], toByteOffset: 12, as: UInt8.self)
                            vo.storeBytes(of: p[nyOff + k], toByteOffset: 13, as: UInt8.self)
                            vo.storeBytes(of: p[nzOff + k], toByteOffset: 14, as: UInt8.self)
                            vo.storeBytes(of: UInt8(0), toByteOffset: 15, as: UInt8.self)
                        }
                        if (flags & 2) != 0 {
                            let u0 = readF32(), v0 = readF32(), su = readF32() / 65535.0, sv = readF32() / 65535.0
                            let uOff = off, vOff = uOff + vc * 2
                            off = vOff + vc * 2
                            var pu: UInt16 = 0, pv: UInt16 = 0
                            for k in 0..<vc {
                                pu = pu &+ p.loadUnaligned(fromByteOffset: uOff + k * 2, as: UInt16.self)
                                pv = pv &+ p.loadUnaligned(fromByteOffset: vOff + k * 2, as: UInt16.self)
                                let vo = vBase.advanced(by: k * 24)
                                vo.storeBytes(of: u0 + Float(pu) * su, toByteOffset: 16, as: Float.self)
                                vo.storeBytes(of: v0 + Float(pv) * sv, toByteOffset: 20, as: Float.self)
                            }
                        } else {
                            let uOff = off, vOff = uOff + vc * 4
                            off = vOff + vc * 4
                            for k in 0..<vc {
                                let vo = vBase.advanced(by: k * 24)
                                vo.storeBytes(of: p.loadUnaligned(fromByteOffset: uOff + k * 4, as: Float.self), toByteOffset: 16, as: Float.self)
                                vo.storeBytes(of: p.loadUnaligned(fromByteOffset: vOff + k * 4, as: Float.self), toByteOffset: 20, as: Float.self)
                            }
                        }
                        let iBase = dst.advanced(by: c.indexOffset)
                        var pi: UInt16 = 0
                        for k in 0..<ic {
                            pi = pi &+ p.loadUnaligned(fromByteOffset: off + k * 2, as: UInt16.self)
                            iBase.storeBytes(of: pi, toByteOffset: k * 2, as: UInt16.self)
                        }
                        off += ic * 2
                    }
                    let matBytes = packedSize - off
                    if matBytes > 0, let first = groups.first {
                        guard first.matrixOffset + matBytes <= size else { throw PackError.corrupt(url.lastPathComponent) }
                        memcpy(dst.advanced(by: first.matrixOffset), p.baseAddress!.advanced(by: off), matBytes)
                    }
                }
            }
            made = buffer
        }
        buffer = made!
        self.chunks = chunks
        self.groups = groups
    }
}

final class PackTextureCache {
    private struct Entry {
        var texture: MTLTexture
        var bytes: Int
        var users: Int
    }
    private let pack: Pack
    private let device: MTLDevice
    private let skippedLevels: Int
    private var entries: [Int: Entry] = [:]
    private let lock = NSLock()
    private(set) var bytes = 0

    init(pack: Pack, device: MTLDevice, skippedLevels: Int) {
        self.pack = pack
        self.device = device
        self.skippedLevels = skippedLevels
    }

    func texture(_ index: Int) -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }
        return entries[index]?.texture
    }

    // Loading holds the lock, which also keeps simultaneous texture uploads to one.
    func retain(_ indices: [Int]) throws {
        lock.lock()
        defer { lock.unlock() }
        for index in indices {
            if entries[index] != nil {
                entries[index]!.users += 1
                continue
            }
            let (texture, size) = try load(pack.manifest.textures[index])
            entries[index] = Entry(texture: texture, bytes: size, users: 1)
            bytes += size
        }
    }

    func release(_ indices: [Int]) {
        lock.lock()
        defer { lock.unlock() }
        for index in indices {
            guard var entry = entries[index] else { continue }
            entry.users -= 1
            if entry.users <= 0 {
                bytes -= entry.bytes
                entries[index] = nil
            } else {
                entries[index] = entry
            }
        }
    }

    func estimate(_ index: Int) -> Int {
        let t = pack.manifest.textures[index]
        return skippedLevels > 0 && max(t.width, t.height) > 256 ? t.bytes >> (2 * skippedLevels) : t.bytes
    }

    private func load(_ info: PackTexture) throws -> (MTLTexture, Int) {
        let url = pack.url.appendingPathComponent(info.file)
        guard let fileData = try? Data(contentsOf: url, options: .mappedIfSafe), fileData.count > 8 else { throw PackError.missing(info.file) }
        let data: Data
        if fileData.withUnsafeBytes({ $0.loadUnaligned(fromByteOffset: 0, as: UInt32.self) }) == 0x5A58_544B {
            let uncompressed = Int(fileData.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) })
            var inflated = Data(count: uncompressed)
            let ok = fileData.withUnsafeBytes { src in
                inflated.withUnsafeMutableBytes { dst in
                    PackCodec.decompress(UnsafeRawBufferPointer(rebasing: src[8...]), into: dst.baseAddress!, count: uncompressed)
                }
            }
            guard ok else { throw PackError.corrupt(info.file) }
            data = inflated
        } else {
            data = fileData
        }
        guard data.count > 64 else { throw PackError.corrupt(info.file) }
        return try data.withUnsafeBytes { raw in
            func u(_ offset: Int) -> Int { Int(raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self)) }
            guard u(12) == 0x04030201 else { throw PackError.corrupt(info.file) }
            let block: Int
            let format: MTLPixelFormat
            switch u(28) {
            case 0x93D0: (block, format) = (4, .astc_4x4_srgb)
            case 0x93D7: (block, format) = (8, .astc_8x8_srgb)
            default: throw PackError.unsupported("texture format in " + info.file)
            }
            let width = u(36), height = u(40), levels = max(1, u(56))
            let skip = max(width, height) > 256 ? min(skippedLevels, levels - 1) : 0
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, width >> skip),
                                                                      height: max(1, height >> skip), mipmapped: levels - skip > 1)
            descriptor.mipmapLevelCount = levels - skip
            descriptor.usage = .shaderRead
            descriptor.storageMode = .shared
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw PackError.unsupported("texture allocation") }
            var offset = 64 + u(60)
            var total = 0
            for level in 0..<levels {
                let size = u(offset)
                offset += 4
                guard offset + size <= raw.count else { throw PackError.corrupt(info.file) }
                if level >= skip {
                    let w = max(1, width >> level), h = max(1, height >> level)
                    let across = (w + block - 1) / block, down = (h + block - 1) / block
                    texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: level - skip, slice: 0,
                                    withBytes: raw.baseAddress! + offset, bytesPerRow: across * 16, bytesPerImage: across * down * 16)
                    total += size
                }
                offset += (size + 3) & ~3
            }
            return (texture, total)
        }
    }
}

final class ResidentTile {
    let index: Int
    let data: PackBuffer
    let lo: SIMD3<Float>
    let hi: SIMD3<Float>
    init(index: Int, data: PackBuffer, lo: SIMD3<Float>, hi: SIMD3<Float>) {
        self.index = index
        self.data = data
        self.lo = lo
        self.hi = hi
    }
}

public struct PackStreamStatistics: Sendable {
    public var residentTiles = 0
    public var tileBytes = 0
    public var textureBytes = 0
    public var baseBytes = 0
    public var pendingLoads = 0
    public var loads = 0
    public var evictions = 0
    public var failures = 0
    public var budget = 0
    public var memoryWarnings = 0
    public var residentBytes: Int { tileBytes + textureBytes + baseBytes }
}

// Keeps the tiles around the viewer resident within a byte budget. Use from the main thread.
public final class PackStreamer {
    public let pack: Pack
    public var configuration: PackConfiguration
    public private(set) var statistics = PackStreamStatistics()
    private let device: MTLDevice
    let textures: PackTextureCache
    private(set) var resident: [Int: ResidentTile] = [:]
    private var loading = Set<Int>()
    private var waiting: [Int] = []
    private let queue = DispatchQueue(label: "BigSightPack.load", qos: .userInitiated, attributes: .concurrent)
    private var pressure: Float = 1
    private var generation = 0
    private let bounds: [(SIMD3<Float>, SIMD3<Float>)]
    private let pinned: Set<Int>
    public var onFailure: ((String) -> Void)?

    public init(pack: Pack, device: MTLDevice, configuration: PackConfiguration, baseBytes: Int, pinned: [Int]) throws {
        self.pack = pack
        self.device = device
        self.configuration = configuration
        textures = PackTextureCache(pack: pack, device: device, skippedLevels: configuration.skippedTextureLevels)
        bounds = pack.manifest.tiles.map {
            (SIMD3($0.bounds.min[0], $0.bounds.min[1], $0.bounds.min[2]), SIMD3($0.bounds.max[0], $0.bounds.max[1], $0.bounds.max[2]))
        }
        self.pinned = Set(pinned)
        statistics.baseBytes = baseBytes
        try textures.retain(pinned)
    }

    private func distance(_ index: Int, _ eye: SIMD3<Float>, tier: Int) -> Float {
        let (lo, hi) = bounds[index]
        let d = simd_max(simd_max(lo - eye, eye - hi), SIMD3(repeating: 0))
        return tier == 0 ? simd_length(d) : simd_length(SIMD3(d.x, d.y * configuration.verticalWeight, d.z))
    }

    private func plan(_ eye: SIMD3<Float>) -> (load: [Int], evict: [Int]) {
        let manifest = pack.manifest
        var wanted: [(Float, Int)] = []
        var kept: [(Float, Int)] = []
        for (i, tile) in manifest.tiles.enumerated() {
            if let layer = tile.layer, !configuration.enabledLayers.contains(layer) { continue }
            let tier = manifest.tiers[tile.tier]
            let scale = tile.tier == 0 ? 1 : configuration.radiusScale
            let d = distance(i, eye, tier: tile.tier)
            if d < tier.loadRadius * scale {
                wanted.append((tile.tier == 0 ? d / tier.loadRadius - 1 : d / (tier.loadRadius * scale), i))
            } else if resident[i] != nil, d < tier.unloadRadius * scale {
                kept.append((d / (tier.loadRadius * scale), i))
            }
        }
        wanted.sort { $0.0 < $1.0 }
        kept.sort { $0.0 < $1.0 }
        let budget = Int(Float(configuration.memoryBudget) * pressure) - statistics.baseBytes
        statistics.budget = budget + statistics.baseBytes
        var used = pinned.reduce(0) { $0 + textures.estimate($1) }
        var counted = pinned
        var keep = Set<Int>()
        var load: [Int] = []
        for (_, i) in wanted + kept {
            let tile = manifest.tiles[i]
            var cost = tile.residentBytes
            for t in tile.textures where !counted.contains(t) { cost += textures.estimate(t) }
            // Always admit the far tier so the site never disappears.
            if used + cost > budget && tile.tier != 0 { break }
            used += cost
            counted.formUnion(tile.textures)
            keep.insert(i)
            if resident[i] == nil && !loading.contains(i) { load.append(i) }
        }
        return (load, resident.keys.filter { !keep.contains($0) })
    }

    private func make(_ index: Int) throws -> ResidentTile {
        let tile = pack.manifest.tiles[index]
        let data = try PackBuffer(url: pack.url.appendingPathComponent(tile.file), device: device)
        try textures.retain(tile.textures)
        return ResidentTile(index: index, data: data, lo: bounds[index].0, hi: bounds[index].1)
    }

    private func evict(_ index: Int) {
        guard resident.removeValue(forKey: index) != nil else { return }
        let tile = pack.manifest.tiles[index]
        textures.release(tile.textures)
        statistics.tileBytes -= tile.residentBytes
        statistics.evictions += 1
    }

    private func refresh() {
        statistics.residentTiles = resident.count
        statistics.textureBytes = textures.bytes
        statistics.pendingLoads = loading.count
    }

    public func update(eye: SIMD3<Float>) {
        let (load, evictions) = plan(eye)
        evictions.forEach(evict)
        waiting = load
        pump()
        refresh()
    }

    // Starts the nearest waiting tiles, at most maxConcurrentLoads at once.
    private func pump() {
        while loading.count < configuration.maxConcurrentLoads, !waiting.isEmpty {
            let index = waiting.removeFirst()
            guard resident[index] == nil, !loading.contains(index) else { continue }
            loading.insert(index)
            let generation = generation
            queue.async { [weak self] in
                guard let self else { return }
                let result = Result { try self.make(index) }
                DispatchQueue.main.async {
                    self.loading.remove(index)
                    switch result {
                    case .success(let tile):
                        // A purge while loading means this tile may no longer be wanted.
                        if generation == self.generation {
                            self.resident[index] = tile
                            self.statistics.tileBytes += self.pack.manifest.tiles[index].residentBytes
                            self.statistics.loads += 1
                        } else {
                            self.textures.release(self.pack.manifest.tiles[index].textures)
                        }
                    case .failure(let error):
                        self.statistics.failures += 1
                        self.onFailure?("\(self.pack.manifest.tiles[index].id): \(error)")
                    }
                    self.pump()
                    self.refresh()
                }
            }
        }
    }

    // Loads everything wanted at this position before returning. For tools and tests.
    public func loadAll(eye: SIMD3<Float>) throws {
        while true {
            let (load, evictions) = plan(eye)
            evictions.forEach(evict)
            if load.isEmpty { break }
            for index in load {
                resident[index] = try make(index)
                statistics.tileBytes += pack.manifest.tiles[index].residentBytes
                statistics.loads += 1
            }
        }
        refresh()
    }

    // True when every enabled tile within the radius of the eye is drawn.
    public func isReady(around eye: SIMD3<Float>, radius: Float = 24) -> Bool {
        for (i, tile) in pack.manifest.tiles.enumerated() where resident[i] == nil {
            if let layer = tile.layer, !configuration.enabledLayers.contains(layer) { continue }
            if distance(i, eye, tier: tile.tier) < min(radius, pack.manifest.tiers[tile.tier].loadRadius * 0.9) { return false }
        }
        return true
    }

    public func handleMemoryWarning(eye: SIMD3<Float>) {
        pressure = max(0.4, pressure * 0.7)
        statistics.memoryWarnings += 1
        update(eye: eye)
    }

    public func restoreBudget() {
        pressure = 1
    }

    public func purge() {
        generation += 1
        waiting.removeAll()
        Array(resident.keys).forEach(evict)
        refresh()
    }
}
