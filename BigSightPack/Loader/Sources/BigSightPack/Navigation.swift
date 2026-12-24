import Compression
import Foundation
import simd

public enum PackCodec {
    // Raw DEFLATE, which browsers decode, instead of LZFSE.
    nonisolated(unsafe) public static var deflate = false
    public static func compress(_ data: Data) -> Data {
        guard !data.isEmpty else { return Data() }
        var out = Data(count: data.count + data.count / 8 + 4096)
        let capacity = out.count
        let written = out.withUnsafeMutableBytes { target in
            data.withUnsafeBytes { source in
                compression_encode_buffer(target.bindMemory(to: UInt8.self).baseAddress!, capacity,
                                          source.bindMemory(to: UInt8.self).baseAddress!, data.count,
                                          nil, deflate ? COMPRESSION_ZLIB : COMPRESSION_LZFSE)
            }
        }
        precondition(written > 0, "Encoding failed")
        out.count = written
        return out
    }

    public static func decompress(_ source: UnsafeRawBufferPointer, into target: UnsafeMutableRawPointer, count: Int) -> Bool {
        guard count > 0 else { return true }
        let written = compression_decode_buffer(target.assumingMemoryBound(to: UInt8.self), count,
                                                source.bindMemory(to: UInt8.self).baseAddress!, source.count,
                                                nil, deflate ? COMPRESSION_ZLIB : COMPRESSION_LZFSE)
        return written == count
    }
}

public struct PackSolid {
    public static let stride = 52
    public var y0: Float
    public var y1: Float
    public var soffitDepth: Float
    public var conveyor: Float
    public var rampA: SIMD2<Float>
    public var rampB: SIMD2<Float>
    public var rampYA: Float
    public var rampYB: Float
    public var isRamp: Bool
    public var circular: Bool
    public var hollow: Bool
    public var oneWay: Bool
    public var first: Int
    public var count: Int
    public var lo = SIMD2<Float>(0, 0)
    public var hi = SIMD2<Float>(0, 0)

    public init(y0: Float, y1: Float, soffitDepth: Float, conveyor: Float, rampA: SIMD2<Float>, rampB: SIMD2<Float>,
                rampYA: Float, rampYB: Float, isRamp: Bool, circular: Bool, hollow: Bool, oneWay: Bool,
                first: Int, count: Int) {
        self.y0 = y0
        self.y1 = y1
        self.soffitDepth = soffitDepth
        self.conveyor = conveyor
        self.rampA = rampA
        self.rampB = rampB
        self.rampYA = rampYA
        self.rampYB = rampYB
        self.isRamp = isRamp
        self.circular = circular
        self.hollow = hollow
        self.oneWay = oneWay
        self.first = first
        self.count = count
    }

    @inline(__always) func top(at q: SIMD2<Float>) -> Float {
        guard isRamp else { return y1 }
        let d = rampB - rampA
        let t = min(max(simd_dot(q - rampA, d) / simd_length_squared(d), 0), 1)
        return rampYA + (rampYB - rampYA) * t
    }

    @inline(__always) func inBounds(_ q: SIMD2<Float>, margin: Float) -> Bool {
        q.x + margin > lo.x && q.x - margin < hi.x && q.y + margin > lo.y && q.y - margin < hi.y
    }
}

public struct PackInput {
    public var forward: Float = 0
    public var strafe: Float = 0
    public var vertical: Float = 0
    public var turn: Float = 0
    public var look: Float = 0
    public var run = false
    public var jump = false
    public init() {}
}

public struct PackWalker {
    public static let radius: Float = 0.35
    public static let height: Float = 1.7
    public static let eye: Float = 1.58
    public static let stepHeight: Float = 0.5

    public var position = SIMD3<Float>(0, 0, 0)
    public var yaw: Float = 0
    public var pitch: Float = 0
    public var vy: Float = 0
    public var flying = false
    public var onGround = true

    public init() {}

    public var eyePosition: SIMD3<Float> { position + SIMD3(0, PackWalker.eye, 0) }
    public var forward: SIMD3<Float> { SIMD3(-sin(yaw), 0, -cos(yaw)) }
    public var right: SIMD3<Float> { SIMD3(cos(yaw), 0, -sin(yaw)) }

    public mutating func apply(_ spawn: PackSpawn) {
        position = SIMD3(spawn.position[0], spawn.position[1], spawn.position[2])
        yaw = spawn.yaw
        pitch = spawn.pitch
        flying = spawn.fly
        vy = 0
        onGround = !spawn.fly
    }

    public mutating func step(_ input: PackInput, dt: Float, navigation nav: PackNavigation, pace: ((Float) -> Float)? = nil) {
        yaw += input.turn * 1.8 * dt
        pitch = min(max(pitch + input.look * 1.2 * dt, -1.5), 1.5)
        if flying {
            let speed: Float = input.run ? 150 : 45
            let look = SIMD3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
            position += (look * input.forward + right * input.strafe + SIMD3(0, 1, 0) * input.vertical) * speed * dt
            position.y = max(position.y, 0.5)
            return
        }
        let usual: Float = input.run ? 16 : 5.5
        let speed = pace?(usual) ?? usual
        var move = forward * input.forward + right * input.strafe
        let length = simd_length(move)
        if length > 1 { move /= length }
        move *= speed * dt
        let steps = max(1, Int(ceil(simd_length(move) / 0.15)))
        let delta = SIMD2(move.x, move.z) / Float(steps)
        for _ in 0..<steps {
            let target = SIMD2(position.x, position.z) + delta
            if let resolved = nav.resolve(target, y: position.y) {
                position.x = resolved.x
                position.z = resolved.y
            }
            if onGround {
                let g = nav.ground(SIMD2(position.x, position.z), y: position.y)
                if g > position.y { position.y = g }
            }
        }
        if onGround, let v = nav.conveyorVelocity(at: SIMD2(position.x, position.z), y: position.y),
           let moved = nav.resolve(SIMD2(position.x, position.z) + v * dt, y: position.y) {
            position.x = moved.x
            position.z = moved.y
        }
        if input.jump && onGround {
            vy = 7
            onGround = false
        }
        let ground = nav.ground(SIMD2(position.x, position.z), y: position.y)
        if onGround && position.y - ground < 0.6 {
            position.y = ground
            vy = 0
        } else {
            vy -= 25 * dt
            position.y += vy * dt
            if position.y <= ground {
                position.y = ground
                vy = 0
                onGround = true
            } else {
                onGround = false
            }
        }
    }
}

public final class PackLiftState {
    public let info: PackLift
    public let center: SIMD2<Float>
    public let doorOffset: SIMD2<Float>
    public internal(set) var y: Float
    public internal(set) var at = 0
    public internal(set) var moving = false
    var dwell: Float = 0
    var needsExit = false
    var through = false
    var dir = 1

    init(_ info: PackLift) {
        self.info = info
        center = SIMD2(info.center[0], info.center[1])
        doorOffset = SIMD2(info.doorOffset[0], info.doorOffset[1])
        y = info.stops[0]
    }

    public func barrierOpen(_ index: Int) -> Bool { !moving && at == index }

    public func contains(_ position: SIMD3<Float>, flying: Bool = false) -> Bool {
        let delta = SIMD2(position.x, position.z) - center
        let forward = simd_normalize(doorOffset)
        return !flying && abs(simd_dot(delta, forward)) < info.half * 0.8
            && abs(simd_dot(delta, SIMD2(-forward.y, forward.x))) < info.half * 0.8
            && abs(position.y - y) < 0.6
    }
}

public final class PackNavigation {
    public static let magic: UInt32 = 0x564E_5342
    public private(set) var solids: [PackSolid]
    public let points: [SIMD2<Float>]
    public let lifts: [PackLiftState]
    private var grid: [SIMD2<Int32>: [Int32]] = [:]
    private let cell: Float
    private var liftOfCar: [Int: Int] = [:]
    private var barrierSet: Set<Int> = []
    // Route planning treats every lift as waiting with its doors open.
    var planning = false

    public static func encode(solids: [PackSolid], points: [SIMD2<Float>]) -> Data {
        var payload = Data(capacity: solids.count * PackSolid.stride + points.count * 8)
        func put<T>(_ value: T) { withUnsafeBytes(of: value) { payload.append(contentsOf: $0) } }
        for s in solids {
            for value in [s.y0, s.y1, s.soffitDepth, s.conveyor, s.rampA.x, s.rampA.y, s.rampB.x, s.rampB.y,
                          s.rampYA, s.rampYB] { put(value) }
            put(UInt32((s.isRamp ? 1 : 0) | (s.circular ? 2 : 0) | (s.hollow ? 4 : 0) | (s.oneWay ? 8 : 0)))
            put(UInt32(s.first))
            put(UInt32(s.count))
        }
        for p in points {
            put(p.x)
            put(p.y)
        }
        var out = Data()
        for value in [magic, 1, UInt32(solids.count), UInt32(points.count), UInt32(payload.count)] {
            withUnsafeBytes(of: value) { out.append(contentsOf: $0) }
        }
        out.append(PackCodec.compress(payload))
        return out
    }

    public convenience init(file: URL, info: PackNavigationInfo) throws {
        try self.init(data: try Data(contentsOf: file, options: .mappedIfSafe), info: info)
    }

    public init(data: Data, info: PackNavigationInfo) throws {
        guard data.count >= 20 else { throw PackError.corrupt("navigation header") }
        let header: [UInt32] = data.withUnsafeBytes { raw in
            (0..<5).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) }
        }
        guard header[0] == PackNavigation.magic, header[1] == 1 else { throw PackError.unsupported("navigation version") }
        let solidCount = Int(header[2]), pointCount = Int(header[3]), size = Int(header[4])
        guard size == solidCount * PackSolid.stride + pointCount * 8 else { throw PackError.corrupt("navigation size") }
        var payload = [UInt8](repeating: 0, count: size)
        let ok = data.withUnsafeBytes { raw in
            payload.withUnsafeMutableBytes { target in
                PackCodec.decompress(UnsafeRawBufferPointer(rebasing: raw[20...]), into: target.baseAddress!, count: size)
            }
        }
        guard ok else { throw PackError.corrupt("navigation payload") }
        var solids: [PackSolid] = []
        var points: [SIMD2<Float>] = []
        solids.reserveCapacity(solidCount)
        points.reserveCapacity(pointCount)
        payload.withUnsafeBytes { raw in
            func f(_ offset: Int) -> Float { raw.loadUnaligned(fromByteOffset: offset, as: Float.self) }
            func u(_ offset: Int) -> UInt32 { raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
            let base = solidCount * PackSolid.stride
            for i in 0..<pointCount { points.append(SIMD2(f(base + i * 8), f(base + i * 8 + 4))) }
            for i in 0..<solidCount {
                let o = i * PackSolid.stride
                let flags = u(o + 40)
                var s = PackSolid(y0: f(o), y1: f(o + 4), soffitDepth: f(o + 8), conveyor: f(o + 12),
                                  rampA: SIMD2(f(o + 16), f(o + 20)), rampB: SIMD2(f(o + 24), f(o + 28)),
                                  rampYA: f(o + 32), rampYB: f(o + 36), isRamp: flags & 1 != 0,
                                  circular: flags & 2 != 0, hollow: flags & 4 != 0, oneWay: flags & 8 != 0,
                                  first: Int(u(o + 44)), count: Int(u(o + 48)))
                var lo = points[s.first], hi = lo
                for k in s.first..<(s.first + s.count) {
                    lo = simd_min(lo, points[k])
                    hi = simd_max(hi, points[k])
                }
                s.lo = lo
                s.hi = hi
                solids.append(s)
            }
        }
        self.solids = solids
        self.points = points
        cell = info.gridCell
        lifts = info.lifts.map(PackLiftState.init)
        let pad = SIMD2<Float>(repeating: PackWalker.radius + 0.01)
        for (i, s) in solids.enumerated() {
            let a = key(s.lo - pad), b = key(s.hi + pad)
            for x in a.x...b.x {
                for z in a.y...b.y { grid[SIMD2(x, z), default: []].append(Int32(i)) }
            }
        }
        for (i, lift) in lifts.enumerated() {
            liftOfCar[lift.info.car] = i
            barrierSet.formUnion(lift.info.barriers)
            sync(lift)
        }
    }

    @inline(__always) private func key(_ q: SIMD2<Float>) -> SIMD2<Int32> {
        SIMD2(Int32((q.x / cell).rounded(.down)), Int32((q.y / cell).rounded(.down)))
    }

    @inline(__always) private func candidates(_ q: SIMD2<Float>) -> [Int32] { grid[key(q)] ?? [] }

    private func contains(_ s: PackSolid, _ q: SIMD2<Float>) -> Bool {
        var inside = false
        var j = s.first + s.count - 1
        for i in s.first..<(s.first + s.count) {
            let a = points[i], b = points[j]
            if (a.y > q.y) != (b.y > q.y), q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    @inline(__always) private func closest(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ q: SIMD2<Float>) -> SIMD2<Float> {
        let d = b - a
        let l = simd_length_squared(d)
        guard l > 1e-9 else { return a }
        return a + d * min(max(simd_dot(q - a, d) / l, 0), 1)
    }

    private func edgeDistance(_ s: PackSolid, _ q: SIMD2<Float>) -> Float {
        var best = Float.greatestFiniteMagnitude
        for i in 0..<s.count {
            let a = points[s.first + i], b = points[s.first + (i + 1) % s.count]
            best = min(best, simd_distance(closest(a, b, q), q))
        }
        return best
    }

    // Returns the vertical extent, or nil for a lift landing door that planning ignores.
    @inline(__always) private func extent(_ index: Int, _ s: PackSolid, _ q: SIMD2<Float>, _ y: Float) -> (low: Float, top: Float)? {
        if planning {
            if barrierSet.contains(index) { return nil }
            if let lift = liftOfCar[index] {
                let stop = lifts[lift].info.stops.min { abs($0 - y) < abs($1 - y) }!
                return (stop - 0.25, stop + 0.02)
            }
        }
        let top = s.top(at: q)
        return (s.hollow ? top - s.soffitDepth : s.y0, top)
    }

    public func ground(_ q: SIMD2<Float>, y: Float) -> Float {
        var best: Float = -1000
        for raw in candidates(q) {
            let i = Int(raw)
            let s = solids[i]
            guard s.inBounds(q, margin: 0.12), let e = extent(i, s, q, y) else { continue }
            guard e.top <= y + PackWalker.stepHeight + 0.01, e.top > best else { continue }
            if contains(s, q) || edgeDistance(s, q) < 0.12 { best = e.top }
        }
        return best
    }

    @inline(__always) private func blocks(_ i: Int, _ s: PackSolid, _ q: SIMD2<Float>, _ y: Float) -> Bool {
        guard let e = extent(i, s, q, y) else { return false }
        return e.low < y + PackWalker.height && e.top > y + PackWalker.stepHeight
    }

    public func resolve(_ target: SIMD2<Float>, y: Float) -> SIMD2<Float>? {
        let r = PackWalker.radius
        var q = target
        for _ in 0..<3 {
            var pushed = false
            var ids = candidates(q)
            var current = key(q)
            var cursor = 0
            while cursor < ids.count {
                let raw = ids[cursor]
                let index = Int(raw)
                cursor += 1
                let s = solids[index]
                guard s.inBounds(q, margin: r) else { continue }
                // A push can enter another cell. Resume after this solid in construction order.
                defer {
                    if key(q) != current {
                        current = key(q)
                        ids = candidates(q)
                        cursor = ids.firstIndex(where: { $0 > raw }) ?? ids.count
                    }
                }
                guard blocks(index, s, q, y) else { continue }
                if s.circular {
                    let centre = (s.lo + s.hi) * 0.5
                    let radius = (s.hi.x - s.lo.x) * 0.5
                    var delta = q - centre
                    if abs(delta.x) < 0.0002 { delta.x = 0 }
                    if abs(delta.y) < 0.0002 { delta.y = 0 }
                    let distance = simd_length(delta)
                    if distance <= radius { return nil }
                    if distance < radius + r {
                        q = centre + delta * ((radius + r + 0.001) / distance)
                        pushed = true
                    }
                    continue
                }
                if contains(s, q) { return nil }
                for i in 0..<s.count {
                    let c = closest(points[s.first + i], points[s.first + (i + 1) % s.count], q)
                    let d = simd_distance(c, q)
                    if d < r && d > 1e-5 {
                        q += (q - c) / d * (r - d + 0.001)
                        pushed = true
                    }
                }
            }
            if !pushed { return q }
        }
        for raw in candidates(q) {
            let i = Int(raw)
            let s = solids[i]
            guard s.inBounds(q, margin: r), blocks(i, s, q, y) else { continue }
            if contains(s, q) || edgeDistance(s, q) < r - 0.02 { return nil }
        }
        return q
    }

    public func occupies(_ barrier: PackBarrier, _ p: SIMD3<Float>) -> Bool {
        let s = solids[barrier.solid]
        return p.y < barrier.maxY && p.y + PackWalker.height > barrier.minY
            && s.inBounds(SIMD2(p.x, p.z), margin: PackWalker.radius)
    }

    public func set(_ barrier: PackBarrier, closed: Bool) {
        solids[barrier.solid].y0 = closed ? barrier.minY : -60
        solids[barrier.solid].y1 = closed ? barrier.maxY : -59
    }

    public func conveyorVelocity(at q: SIMD2<Float>, y: Float) -> SIMD2<Float>? {
        for raw in candidates(q) {
            let s = solids[Int(raw)]
            guard s.conveyor > 0 && s.inBounds(q, margin: 0) && contains(s, q) else { continue }
            guard abs(s.top(at: q) - y) < 0.2 else { continue }
            let d = simd_normalize(s.rampB - s.rampA)
            let lateral = simd_dot(q - s.rampA, SIMD2(-d.y, d.x))
            return d * (s.oneWay || lateral < 0 ? s.conveyor : -s.conveyor)
        }
        return nil
    }

    private func sync(_ lift: PackLiftState) {
        let info = lift.info
        solids[info.car].y0 = lift.y - 0.25
        solids[info.car].y1 = lift.y + 0.02
        for (i, index) in info.barriers.enumerated() {
            let open = lift.barrierOpen(i)
            solids[index].y0 = open ? -60 : info.stops[i]
            solids[index].y1 = open ? -59 : info.stops[i] + info.doorHeight
        }
    }

    // Call once per frame before stepping the walker. A non-zero direction selects the next stop while riding.
    public func updateLifts(dt: Float, walker: PackWalker, direction: Int = 0) {
        let q = SIMD2(walker.position.x, walker.position.z)
        for lift in lifts {
            let stops = lift.info.stops
            let inside = lift.contains(walker.position, flying: walker.flying)
            if lift.moving {
                let target = stops[lift.at]
                let step = 6 * dt
                if abs(target - lift.y) <= step {
                    lift.y = target
                    lift.moving = false
                    lift.dwell = 0
                    lift.needsExit = inside && (lift.at == 0 || lift.at == stops.count - 1
                                                || (lift.info.bank != nil && stops[lift.at] == 5.6))
                    lift.through = inside
                } else {
                    lift.y += target > lift.y ? step : -step
                }
            } else {
                if !inside {
                    lift.needsExit = false
                    lift.through = false
                }
                lift.dwell = inside && !lift.needsExit ? lift.dwell + dt : 0
                var next: Int?
                if inside, lift.info.selectable, direction != 0, stops.indices.contains(lift.at + direction) {
                    next = lift.at + direction
                } else if lift.dwell > (lift.through ? 3 : 1) {
                    if let n = lift.info.bank, stops[lift.at] == 5.6 && !lift.through { lift.dir = n == 1 || n == 4 ? -1 : 1 }
                    if !stops.indices.contains(lift.at + lift.dir) { lift.dir = -lift.dir }
                    next = lift.at + lift.dir
                } else if !walker.flying && !inside && simd_distance(q, lift.center) < lift.info.half + 3.5,
                          let i = stops.firstIndex(where: { abs(walker.position.y - $0) < 1 }), i != lift.at {
                    next = i
                }
                if let next {
                    lift.dir = next > lift.at ? 1 : -1
                    lift.at = next
                    lift.moving = true
                }
            }
            sync(lift)
        }
    }

    public func lift(containing position: SIMD3<Float>) -> Int? {
        lifts.firstIndex { lift in
            let delta = SIMD2(position.x, position.z) - lift.center
            return abs(delta.x) < lift.info.half && abs(delta.y) < lift.info.half
                && lift.info.stops.contains { abs($0 - position.y) < 0.6 }
        }
    }
}
