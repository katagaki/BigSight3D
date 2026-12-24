import Foundation

final class Booth {
    let hall: Hall
    var x, z: Double
    let dx, dz: Double
    let block: String
    let number: Int
    let seed: Int
    let ids: [Int?]
    let wall: Bool
    var end = false
    var packed = false
    var zone = -1

    init(hall: Hall, x: Double, z: Double, dx: Double, dz: Double, block: String, number: Int, seed: Int, ids: [Int?]) {
        self.hall = hall
        self.x = x
        self.z = z
        self.dx = dx
        self.dz = dz
        self.block = block
        self.number = number
        self.seed = seed
        self.ids = ids
        wall = "アAめあa".contains(block)
    }

    var occupied: Bool { (ids[0] ?? 0) != 0 }
    func label(_ side: Int) -> String { block + String(format: "%02d", number) + (side == 0 ? "a" : "b") }
}

struct EventData {
    struct Table { var u, v: Double; var block: String; var number: Int; var face: Double }
    struct Mark { var u, v: Double; var label: String }
    var maps: [String: (tables: [Table], marks: [Mark])] = [:]
    var spaces: [String: [[Int?]]] = [:]
    var known = Set<Int>()

    static let shared = EventData()

    private init() {
        func json(_ name: String) -> [String: Any] {
            let url = Bundle.module.url(forResource: name, withExtension: "json")!
            return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        }
        for (key, value) in json("c109") {
            let map = value as! [String: [[Any]]]
            maps[key] = (map["tables"]!.map { Table(u: ($0[0] as! NSNumber).doubleValue, v: ($0[1] as! NSNumber).doubleValue, block: $0[2] as! String,
                                                    number: ($0[3] as! NSNumber).intValue, face: ($0[4] as! NSNumber).doubleValue) },
                         map["marks"]!.map { Mark(u: ($0[0] as! NSNumber).doubleValue, v: ($0[1] as! NSNumber).doubleValue, label: $0[2] as! String) })
        }
        for (key, value) in json("spaces") {
            spaces[key] = (value as! [[Any]]).map { $0.map { ($0 as? NSNumber)?.intValue } }
            for row in spaces[key]! { known.formUnion(row.compactMap { $0 }) }
        }
    }
}

final class FloorPlan {
    let hall: Hall
    var booths: [Booth]
    let marks: [(x: Double, z: Double, label: String)]
    var lanes: [Aisle] = []

    private static let width = 1.8
    // Partitions and pillars crossing a table row: along x, row position, start, end.
    private static func obstacles(_ hall: Hall) -> [(alongX: Bool, across: Double, lo: Double, hi: Double)] {
        switch hall {
        case .east: [(262.33, 262.54), (316.27, 316.48), (402.83, 403.21), (419.09, 419.3), (447.62, 447.83), (495.37, 495.75)].map { (true, 106.72, $0.0, $0.1) }
        case .east7: []
        case .west: [73.68, -57.08].flatMap { x in [85.3, 107.3, 151.3].map { (false, x, $0 - 0.62, $0 + 0.62) } }
        case .south: [(true, 258.58, -19.02, -18.82)]
        }
    }

    private static func pack(_ run: [Booth], _ axis: ReferenceWritableKeyPath<Booth, Double>, _ walls: [(alongX: Bool, across: Double, lo: Double, hi: Double)]) {
        func middle(_ list: ArraySlice<Booth>) -> Double { (list.first![keyPath: axis] + list.last![keyPath: axis]) / 2 }
        func place(_ list: ArraySlice<Booth>, _ at: Double) {
            for (i, b) in list.enumerated() { b[keyPath: axis] = at + (Double(i) - Double(list.count - 1) / 2) * width }
        }
        let centre = middle(run[...])
        place(run[...], centre)
        let half = Double(run.count) * width / 2
        guard let wall = walls.first(where: { centre - half < $0.hi && centre + half > $0.lo }) else { return }
        let back = centre + half - wall.lo, ahead = wall.hi - centre + half
        if min(back, ahead) < 2 { place(run[...], back < ahead ? centre - back : centre + ahead); return }
        let split = run.filter { $0[keyPath: axis] < (wall.lo + wall.hi) / 2 }.count
        let before = run[..<split], after = run[split...]
        if !before.isEmpty { place(before, min(middle(before), wall.lo - Double(before.count) * width / 2)) }
        if !after.isEmpty { place(after, max(middle(after), wall.hi + Double(after.count) * width / 2)) }
    }

    init(day: Int, hall: Hall) {
        self.hall = hall
        let variant = hall == .west && day == 2 ? 2 : hall.isEast && day == 3 ? 3 : 1
        let map = EventData.shared.maps["\(variant)\(hall.rawValue)"]!, spaces = EventData.shared.spaces["\(day)\(hall.rawValue)"]!
        func project(_ u: Double, _ v: Double) -> (Double, Double) {
            switch hall {
            case .east: (499.78 - u * 2.256, 111.08 - v * 2.0384)
            case .east7: (572.86 + u * 1.8816, -135.39 + v * 1.8216)
            case .west: (96.11 - u * 1.9503, 195 - v * 2)
            case .south: (-82.5 + v * 2.06, 257.5 + u * 2.16)
            }
        }
        func sign(_ v: Double) -> Double { v > 0 ? 1 : v < 0 ? -1 : 0 }
        booths = map.tables.enumerated().map { i, t in
            let (mapX, floorZ) = project(t.u, t.v)
            let x = hall == .east7 && t.block == "A" && t.number < 19 ? mapX - 1.2 : mapX
            let z = hall == .east && t.face == 2 && t.number != 32 ? floorZ - 1.3 : floorZ
            let (a, b) = project(t.u + (abs(t.face) == 1 ? t.face : 0), t.v + (abs(t.face) == 2 ? t.face / 2 : 0))
            return Booth(hall: hall, x: x, z: z, dx: sign(a - mapX), dz: sign(b - floorZ), block: t.block, number: t.number,
                         seed: (i * 7919 + day * 371 + t.number * 97) % 1009, ids: spaces[i])
        }
        var order: [Int] = [], rows: [Int: [Booth]] = [:]
        for b in booths {
            let id = rounded((b.dx != 0 ? b.x : b.z) * 10) * 2 + (b.dx != 0 ? 1 : 0)
            if rows[id] == nil { order.append(id) }
            rows[id, default: []].append(b)
        }
        for id in order {
            let list0 = rows[id]!, alongZ = list0[0].dx != 0
            let across = alongZ ? list0[0].x : list0[0].z
            let axis: ReferenceWritableKeyPath<Booth, Double> = alongZ ? \.z : \.x
            let walls = Self.obstacles(hall).filter { $0.alongX != alongZ && abs($0.across - across) < 0.3 }
            let list = list0.sorted { $0[keyPath: axis] < $1[keyPath: axis] }
            var start = 0
            while start < list.count {
                var end = start + 1
                while end < list.count && list[end][keyPath: axis] - list[end - 1][keyPath: axis] <= 2.5 { end += 1 }
                let run = Array(list[start..<end])
                if run.count > 3 { run[0].end = true; run[run.count - 1].end = true }
                Self.pack(run, axis, walls)
                start = end
            }
        }
        marks = map.marks.map { let (x, z) = project($0.u, $0.v); return (x, z, $0.label) }
    }
}

public struct EventCounts: Sendable {
    public struct Invalid: LocalizedError {
        let message: String
        public var errorDescription: String? { message }
    }
    var counts: [Int: Int] = [:]
    public var count: Int { counts.count }
    public init() {}

    public init(csv: String) throws {
        let rows = csv.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isNewline)
        guard rows.first?.trimmingCharacters(in: .whitespaces).lowercased() == "wcid,count" else {
            throw Invalid(message: "Expected wcid,count as the first row.")
        }
        for row in rows.dropFirst() {
            let cells = row.split(separator: ",", omittingEmptySubsequences: false)
            guard cells.count == 2, cells.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
                  let id = Int(cells[0]), let n = Int(cells[1]), EventData.shared.known.contains(id), counts[id] == nil else {
                throw Invalid(message: "Use unique C109 IDs and nonnegative integer counts.")
            }
            counts[id] = n
        }
        if counts.isEmpty { throw Invalid(message: "The file contains no counts.") }
    }
}

struct Demand {
    var count = 0
    var minutes = 0.0
    var seconds: Double
    var interest: Int?
    var peak = 0.0
    var sold = Double.infinity
    var pack = Double.infinity
    var shut = false
}

// Queue length through the day. Early entrants go to the walls first and reach the rows later.
private let wallLine: [(Double, Double)] = [(630, 0.3), (650, 0.8), (675, 1), (750, 0.95), (810, 0.65), (870, 0.35), (930, 0.12), (960, 0)]
private let rowLine: [(Double, Double)] = [(640, 0), (660, 0.12), (690, 0.45), (720, 1), (800, 1), (840, 0.7), (870, 0.45), (930, 0.12), (960, 0)]

private func chance(_ id: Int, _ k: Int) -> Double { noise(id % 100003 + k * 1013) }

func popularity(_ b: Booth, _ side: Int, _ counts: EventCounts) -> Double {
    let id = b.ids[side]
    if let interest = id.flatMap({ counts.counts[$0] }) { return min(400, Double(interest) * 0.025) }
    // People ahead at the busiest point: scale, tail exponent, cap.
    let (scale, tail, cap) = b.wall ? (4.0, 1.15, 400.0) : b.end ? (1.1, 0.8, 40.0) : (0.25, 0.8, 25.0)
    return min(cap, scale * pow(1 - chance(id ?? b.seed, 1), -tail))
}

func closing(_ b: Booth, _ side: Int, _ counts: EventCounts) -> (sold: Double, pack: Double) {
    let id = b.ids[side] ?? b.seed
    func r(_ k: Int) -> Double { chance(id, k) }
    let hot = popularity(b, side, counts) >= 25
    let sold = r(2) < (hot ? 0.7 : 0.35) ? Double(rounded((hot ? 700 : 735) + (hot ? 160 : 215) * r(3))) : .infinity
    let early = r(4) < 0.6 ? 840 + 118 * pow(r(5), 0.67) : .infinity
    let pack = sold < .infinity ? max(sold + 20, min(early, 900 + 50 * r(5))) : early
    return (sold, pack < .infinity ? Double(rounded(pack)) : pack)
}

func demand(_ b: Booth, _ minute: Double, example: Double = 0, side: Int, counts: EventCounts, pressure: Double) -> Demand {
    let id = b.ids[side], seed = id ?? b.seed, seconds = Double(22 + seed % 34)
    if example > 0 { return Demand(count: max(0, whole(example * 60 / seconds) - 1), minutes: example, seconds: seconds) }
    let interest = id.flatMap { counts.counts[$0] }
    let peak = popularity(b, side, counts), (sold, pack) = closing(b, side, counts)
    var d = Demand(seconds: seconds, interest: interest, peak: peak, sold: sold, pack: pack)
    if minute >= min(sold, pack) { d.shut = true; return d }
    let load = curve(b.wall ? wallLine : rowLine, minute) * min(1, (sold - minute) / 25)
    d.count = rounded(peak * pressure * load * (0.8 + 0.2 * cos(minute / 11 + Double(seed))))
    d.minutes = (Double(d.count + 1) * seconds / 60).rounded(.up)
    return d
}
