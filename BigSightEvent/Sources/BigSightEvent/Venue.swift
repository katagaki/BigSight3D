import Foundation
import simd

public struct EventArea: Sendable {
    public var name: String
    public var floor: String
    public var outline: [Double]
    public init(name: String, floor: String, outline: [Double]) {
        self.name = name
        self.floor = floor
        self.outline = outline
    }
}

public struct EventStop: Sendable {
    public var name: String
    public var x, y, z, yaw: Double
    public init(name: String, x: Double, y: Double, z: Double, yaw: Double) {
        self.name = name
        self.x = x
        self.y = y
        self.z = z
        self.yaw = yaw
    }
}

public struct EventSolid: Sendable {
    public var outline: [SIMD2<Float>]
    public var y0, y1: Float
    // Clear height below a hollow solid's top, or nil when it reaches down to y0.
    public var soffit: Float?
    public var ramp: (a: SIMD2<Float>, b: SIMD2<Float>, ya: Float, yb: Float)?
    public init(outline: [SIMD2<Float>], y0: Float, y1: Float, soffit: Float? = nil, ramp: (a: SIMD2<Float>, b: SIMD2<Float>, ya: Float, yb: Float)? = nil) {
        self.outline = outline
        self.y0 = y0
        self.y1 = y1
        self.soffit = soffit
        self.ramp = ramp
    }
}

// The venue as the crowd sees it: floors to stand on, walls to walk around, and no parked cars.
public final class EventVenue: @unchecked Sendable {
    let areas: [EventArea]
    let stops: [EventStop]
    // Cars standing on the parking lots, which are empty during the event.
    public let cars: Set<Int>

    private struct Block {
        var first: Int32, count: Int32
        var lo, hi: SIMD2<Double>
        var y0, y1, depth: Double
        var a, d: SIMD2<Double>
        var ya, rise: Double
        func top(_ q: SIMD2<Double>) -> Double { d == .zero ? y1 : ya + rise * min(max(simd_dot(q - a, d), 0), 1) }
    }
    private static let cell = 4.0, west = -1500.0, north = -640.0, columns = 600, rows = 280
    private var blocks: [Block] = [], points: [SIMD2<Double>] = []
    private var starts: [Int32] = [], ids: [Int32] = []
    private var indoors: [[UInt8]] = []
    // Walking routes never change, so only the first event works them out. Used on the event queue alone.
    private(set) lazy var paths = Concourse.paths(open, grounds: Grounds(day: 1))

    public init(areas: [EventArea], stops: [EventStop], solids: [EventSolid]) {
        self.areas = areas
        self.stops = stops
        let lots = areas.filter { $0.name.hasSuffix("Parking") }
        var cars = Set<Int>(), cells = [[Int32]](repeating: [], count: Self.columns * Self.rows)
        for (i, s) in solids.enumerated() {
            if s.outline.count == 4 && abs(s.y1 - s.y0 - 1.37) < 0.03 {
                let c = (s.outline[0] + s.outline[2]) / 2
                if lots.contains(where: { contains($0.outline, Double(c.x), Double(c.y)) }) { cars.insert(i); continue }
            }
            let outline = s.outline.map { SIMD2(Double($0.x), Double($0.y)) }
            let lo = outline.reduce(outline[0], simd_min), hi = outline.reduce(outline[0], simd_max)
            var b = Block(first: Int32(points.count), count: Int32(outline.count), lo: lo, hi: hi, y0: Double(s.y0), y1: Double(s.y1),
                          depth: Double(s.soffit ?? 0), a: .zero, d: .zero, ya: 0, rise: 0)
            if let r = s.ramp {
                let d = SIMD2(Double(r.b.x - r.a.x), Double(r.b.y - r.a.y))
                b.a = SIMD2(Double(r.a.x), Double(r.a.y))
                b.d = d / simd_length_squared(d)
                b.ya = Double(r.ya)
                b.rise = Double(r.yb - r.ya)
            }
            points += outline
            let id = Int32(blocks.count)
            blocks.append(b)
            let x0 = max(0, whole((lo.x - 0.4 - Self.west) / Self.cell)), x1 = min(Self.columns - 1, whole((hi.x + 0.4 - Self.west) / Self.cell))
            let z0 = max(0, whole((lo.y - 0.4 - Self.north) / Self.cell)), z1 = min(Self.rows - 1, whole((hi.y + 0.4 - Self.north) / Self.cell))
            if x0 > x1 || z0 > z1 { continue }
            for z in z0...z1 { for x in x0...x1 { cells[z * Self.columns + x].append(id) } }
        }
        self.cars = cars
        starts = [0]
        for c in cells { ids += c; starts.append(Int32(ids.count)) }
        indoors = Self.roofs(areas)
    }

    // Whether daylight is kept out, on the ground floor, the second floor and above.
    private static func roofs(_ areas: [EventArea]) -> [[UInt8]] {
        let outside = ["Plaza", "Park", "Promenade", "Approach", "Walk", "Yard", "Road", "Deck", "Terrace", "Rooftop", "Yagura", "Tsudoi", "Ohashi", "Forecourt",
                       "Pier", "Quay", "Exterior", "Drive", "Garden", "Turnaround", "Ramp", "Link"]
        var levels = [[UInt8]](repeating: [UInt8](repeating: 0, count: columns * rows * 4), count: 3)
        for a in areas {
            guard let level = ["1F": 0, "2F": 1, "4F": 2][a.floor], a.name == "Link Space" || !outside.contains(where: a.name.contains) else { continue }
            let xs = stride(from: 0, to: a.outline.count, by: 2).map { a.outline[$0] }, zs = stride(from: 1, to: a.outline.count, by: 2).map { a.outline[$0] }
            for z in max(0, whole((zs.min()! - north) / 2))...min(rows * 2 - 1, max(0, whole((zs.max()! - north) / 2))) {
                for x in max(0, whole((xs.min()! - west) / 2))...min(columns * 2 - 1, max(0, whole((xs.max()! - west) / 2)))
                where contains(a.outline, west + Double(x) * 2 + 1, north + Double(z) * 2 + 1) { levels[level][z * columns * 2 + x] = 1 }
            }
        }
        return levels
    }

    func roofed(_ x: Double, _ y: Double, _ z: Double) -> Bool {
        let i = whole((x - Self.west) / 2), j = whole((z - Self.north) / 2)
        guard i >= 0, j >= 0, i < Self.columns * 2, j < Self.rows * 2 else { return false }
        return indoors[y < 3 ? 0 : y < 11 ? 1 : 2][j * Self.columns * 2 + i] != 0
    }

    private func touches(_ b: Block, _ q: SIMD2<Double>, _ r: Double) -> Bool {
        if q.x + r < b.lo.x || q.x - r > b.hi.x || q.y + r < b.lo.y || q.y - r > b.hi.y { return false }
        return points.withUnsafeBufferPointer { points in
            var inside = false
            let first = Int(b.first), count = Int(b.count)
            var u = points[first + count - 1]
            for i in 0..<count {
                let p = points[first + i], d = p - u
                if (u.y > q.y) != (p.y > q.y) && q.x < u.x + d.x * (q.y - u.y) / d.y { inside.toggle() }
                let l = simd_length_squared(d), t = l == 0 ? 0 : min(max(simd_dot(q - u, d) / l, 0), 1)
                if simd_length_squared(q - u - d * t) < r * r { return true }
                u = p
            }
            return inside
        }
    }

    @inline(__always) private func each(_ q: SIMD2<Double>, _ body: (Block) -> Bool) {
        let x = whole((q.x - Self.west) / Self.cell), z = whole((q.y - Self.north) / Self.cell)
        guard x >= 0, z >= 0, x < Self.columns, z < Self.rows else { return }
        let at = z * Self.columns + x
        for i in Int(starts[at])..<Int(starts[at + 1]) where body(blocks[Int(ids[i])]) { return }
    }

    func solid(_ x: Double, _ z: Double, _ y: Double) -> Bool {
        let q = SIMD2(x, z)
        var hit = false
        each(q) { b in
            let top = b.top(q)
            hit = top > y + 0.5 && (b.depth != 0 ? top - b.depth : b.y0) < y + 1.7 && touches(b, q, 0.34)
            return hit
        }
        return hit
    }

    func onGround(_ x: Double, _ z: Double, _ y: Double = 0) -> Bool {
        let q = SIMD2(x, z)
        var best = -1000.0
        each(q) { b in
            let top = b.top(q)
            if top > best && top <= y + 0.51 && touches(b, q, 0.12) { best = top }
            return false
        }
        return abs(best - y) < 0.25
    }

    func open(_ x: Double, _ z: Double, _ y: Double) -> Bool { !solid(x, z, y) && onGround(x, z, y) }
}
