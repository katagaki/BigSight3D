import Foundation

enum Hall: String, CaseIterable {
    case east = "E123", east7 = "E7", west = "W12", south = "S12"
    var isEast: Bool { self == .east || self == .east7 }

    // Approximate aisle visitors and facing tables on both sides, excluding sellers.
    var samples: [(Double, Double)] {
        switch self {
        case .east: [(14, 10), (27, 10)]
        case .east7: [(12, 6)]
        case .south: [(7, 5)]
        case .west: []
        }
    }
}

private func ratio(_ rows: [(Double, Double)]) -> Double { rows.reduce(0) { $0 + $1.0 } / rows.reduce(0) { $0 + $1.1 } }
private let pooled = ratio([Hall.east, .east7, .south].flatMap(\.samples))
private let busy = ratio([Hall.east.samples[1]]) / ratio(Hall.east.samples)
// Hall occupancy relative to the photographed busy period.
private let day: [(Double, Double)] = [(630, 0), (660, 0.18), (690, 0.45), (720, 0.9), (735, 1), (755, 0.94), (780, 1), (810, 0.96), (840, 0.8), (870, 0.6), (900, 0.38), (930, 0.18), (960, 0)]

func activity(_ minute: Double) -> Double { curve(day, minute) }
func activityScale(_ minute: Double, _ attendance: Double) -> Double { activity(minute) * attendance / 130000 }
func density(_ hall: Hall, _ minute: Double, _ attendance: Double) -> Double {
    (hall.samples.isEmpty ? pooled : ratio(hall.samples)) * busy * activityScale(minute, attendance)
}

func visitorTarget(_ b: Booth, _ minute: Double, _ attendance: Double) -> Double {
    let patch = 1 + 0.32 * sin(b.x * 0.24 + b.z * 0.12) + 0.22 * sin(b.z * 0.32 - b.x * 0.09)
    return density(b.hall, minute, attendance) * patch
}

struct Aisle {
    var x, z, dx, dz: Double
    var floor: HallFloor?
}

func crossings(_ booths: [Booth], _ spacing: Double = 0.68) -> [Aisle] {
    var order: [String] = [], rows: [String: [(u: Double, v: Double, x: Bool)]] = [:], lanes: [Aisle] = []
    for b in booths {
        let u = b.dx != 0 ? b.x : b.z, v = b.dx != 0 ? b.z : b.x
        let id = (b.dx != 0 ? "x" : "z") + String(format: "%.2f", u)
        if rows[id] == nil { order.append(id) }
        rows[id, default: []].append((u, v, b.dx != 0))
    }
    for id in order {
        let row = rows[id]!.sorted { $0.v < $1.v }
        for i in 1..<max(1, row.count) {
            let (u, v, alongX) = row[i], gap = v - row[i - 1].v
            if gap < 3.5 || gap > 24 { continue }
            var j = 0.0
            while j < gap - 2.35 {
                let along = v - 1.35 - j
                for k in -3...3 {
                    let across = u + Double(k) * spacing
                    lanes.append(Aisle(x: alongX ? across : along, z: alongX ? along : across, dx: alongX ? 0 : 1, dz: alongX ? 1 : 0))
                }
                j += spacing
            }
        }
    }
    return lanes
}

func pace(_ speed: Double, _ nearby: Double) -> Double {
    if nearby <= 0 { return speed }
    let free = speed + (min(1.65, speed) - speed) * min(1, nearby * 2)
    return max(0.35, free / (1 + 0.31 * nearby))
}

final class HallFloor {
    let name: String
    let p: [Double]
    let rooms: [[Double]]
    let left, right, top, bottom: Double

    init(name: String, p: [Double], rooms: [[Double]]) {
        self.name = name
        self.p = p
        self.rooms = rooms
        let xs = stride(from: 0, to: p.count, by: 2).map { p[$0] }, zs = stride(from: 1, to: p.count, by: 2).map { p[$0] }
        (left, right, top, bottom) = (xs.min()!, xs.max()!, zs.min()!, zs.max()!)
    }

    @inline(__always) func bounds(_ x: Double, _ z: Double) -> Bool { x >= left && x <= right && z >= top && z <= bottom }
    func encloses(_ x: Double, _ z: Double) -> Bool { bounds(x, z) && contains(p, x, z) }
    func inside(_ x: Double, _ z: Double) -> Bool { encloses(x, z) && !rooms.contains { contains($0, x, z) } }

    private static let halls: Set = ["East 1", "East 2", "East 3", "East 7", "West 1", "West 2", "South 1", "South 2"]
    private static let kinds = ["Room", "Office", "Lift", "Stairs", "Restroom", "Loading"]

    static func all(_ areas: [EventArea]) -> [HallFloor] {
        let ground = areas.filter { $0.floor == "1F" }
        return ground.filter { halls.contains($0.name) }.map { a in
            HallFloor(name: a.name, p: a.outline, rooms: ground.filter { r in
                r.name.hasPrefix(a.name + " ") && kinds.contains { r.name.contains($0) }
            }.map(\.outline))
        }
    }
}

func openAisles(_ floors: [HallFloor], _ booths: [Booth], _ cx: Double, _ cz: Double, _ spacing: Double) -> [Aisle] {
    var cells = Set<Int>(), lanes: [Aisle] = []
    func key(_ i: Int, _ j: Int) -> Int { i * 10000 + j }
    func range(_ lo: Double, _ hi: Double) -> StrideThrough<Int> {
        stride(from: Int((lo / spacing).rounded(.up)), through: Int((hi / spacing).rounded(.down)), by: 1)
    }
    func square(_ v: Double) -> Double { v * v }
    for b in booths {
        for i in range(b.x - 2.45, b.x + 2.45) {
            for j in range(b.z - 2.45, b.z + 2.45)
            where square(b.x - Double(i) * spacing) + square(b.z - Double(j) * spacing) < 2.45 * 2.45 { cells.insert(key(i, j)) }
        }
    }
    for f in floors {
        if cx + 68 < f.left || cx - 68 > f.right || cz + 68 < f.top || cz - 68 > f.bottom { continue }
        let p = f.p
        for i in range(max(cx - 68, f.left), min(cx + 68, f.right)) {
            for j in range(max(cz - 68, f.top), min(cz + 68, f.bottom)) {
                let x = Double(i) * spacing, z = Double(j) * spacing
                if cells.contains(key(i, j)) || square(x - cx) + square(z - cz) > 68 * 68 || !f.inside(x, z) { continue }
                var dx = 0.0, dz = 1.0, best = Double.infinity
                var l = p.count - 2
                for k in stride(from: 0, to: p.count, by: 2) {
                    let a = p[k], b = p[k + 1], u = p[l] - a, v = p[l + 1] - b, length = hypot2(u, v)
                    l = k
                    if length == 0 { continue }
                    let t = clamp(((x - a) * u + (z - b) * v) / (length * length), 0, 1)
                    let dist = square(x - a - t * u) + square(z - b - t * v)
                    if dist < best { best = dist; dx = v / length; dz = -u / length }
                }
                lanes.append(Aisle(x: x, z: z, dx: dx, dz: dz, floor: f))
            }
        }
    }
    return lanes
}
