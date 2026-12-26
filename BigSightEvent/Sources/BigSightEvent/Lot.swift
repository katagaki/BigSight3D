import Foundation

struct LineDay {
    var open: Openness
    var participants = 130000.0
    var surge = 1.0
    var guest: Guest?
}

// The East line waits in columns on the outdoor parking lot.
enum Lot {
    // Where a column turns into the route along the seawall.
    struct Bend { var centre, join, edge, angle, r, head, lead: Double; var depth: Int }

    // Metres along the lot (towards East 8) and across it (towards the sea).
    private static let ox = 685.6, oz = -3.0, p = -0.52, q = 0.854
    static func place(_ along: Double, _ across: Double) -> (Double, Double) { (ox + p * along + q * across, oz + q * along - p * across) }
    private static func from(_ x: Double, _ z: Double, _ r: Double = 0) -> Corner {
        Corner(p * (x - ox) + q * (z - oz), q * (x - ox) - p * (z - oz), r)
    }
    private static let zone = 8, early = 8
    private static func centre(_ k: Int) -> Double { 121 - Double(k) * 6.4 - Double(k / zone) * 2 }

    // Out along the seawall, round the south end of East 8, then up the road between the old and new halls.
    private static let corners = [Corner(-330, 90), Corner(48, 90, 12), Corner(147, 30, 10), from(556, 92, 10), from(529, 86, 10), from(526.5, 62)]
    private static let trunk = Track(corners)
    // Each column walks towards the sea and turns into the route, which bends with the seawall further south.
    private static let tail = -3.0, shore = 90.0, bend = 48.0, slope = (90.0 - 30) / (147 - 48)

    private static func join(_ a: Double) -> Bend {
        let south = a > bend - 8, angle = south ? .pi / 2 + atan(slope) : .pi / 2, r: Double = south ? 5 : 7, cut = r * tan(angle / 2)
        let meet = south ? shore - (a - bend) * slope : shore, u = sin(angle), v = cos(angle)
        let x = a + u * cut, y = meet + v * cut, points = trunk.points
        let near = points.indices.min { hypot2(points[$0].x - x, points[$0].z - y) < hypot2(points[$1].x - x, points[$1].z - y) }!
        let along = [near - 1, near].filter { $0 >= 0 && $0 + 1 < points.count }.map { j -> (Double, Double) in
            let a = points[j], b = points[j + 1], n = b.d - a.d
            let t = clamp(((x - a.x) * (b.x - a.x) + (y - a.z) * (b.z - a.z)) / n / n, 0, 1)
            return (hypot2(a.x + (b.x - a.x) * t - x, a.z + (b.z - a.z) * t - y), a.d + n * t)
        }.min { $0.0 < $1.0 }!
        let edge = meet - cut, head = edge - (south ? 5 : 7)
        return Bend(centre: a, join: along.1, edge: edge, angle: angle, r: r, head: head, lead: edge - head + r * angle, depth: whole((head - tail) / sitting))
    }

    // Past the check most people turn into East 3 through its side shutters. The rest carry on to the link with East 7.
    private static let shutter: [Pin] = [[525.8, 63.2, 0, 1.95], [525.4, 56, 0, 2], [522.5, 48.5, 0, 2.1], [516, 43.5, 0, 2.2], [508, 41.8, 0, 2.2], [498, 41.4, 0, 2.1], [495.6, 38, 0, 2], [495.2, 33, 0, 2], [492, 28.2, 0, 2], [471.5, 27.6, 0, 2]]
    private static let link: [Pin] = [[528.4, 63.2, 0, 0.65], [529.4, 54, 0, 0.8], [534, 37, 0, 1], [545, 25.6, 0, 1], [550.2, 21.6, 0, 0.6], [550.6, 16.5, 0, 0.8], [551.4, 9.5, 0, 0.8], [553.4, 3, 0, 1], [563, -2.2, 0, 1.6], [575, -5, 0, 1.6], [584.2, -18.7, 0, 1], [597.7, -27.7, 0]]
    static let marches: [[Pin]] = [shutter, shutter + [[378, 27.6, 0, 2]], shutter + [[378, 27.6, 0, 2], [285.5, 27.6, 0, 2]], link]

    private static func leaving(_ c: Column, _ d: Double, _ o: Double, _ out: inout Cursor) {
        let b = c.bend!, e = d - b.join, arc = b.r * b.angle
        if e <= 0 { trunk.ahead(d, o, &out); return }
        if e > arc {
            (out.along, out.across, out.u, out.v) = (b.centre + o, b.edge - e + arc, 0, 1)
            return
        }
        let t = (arc - e) / b.r
        (out.along, out.across, out.u, out.v) = (b.centre + b.r - (b.r - o) * cos(t), b.edge + (b.r - o) * sin(t), sin(t), cos(t))
    }

    private static let start = -345.0, aisle = -19.0, swing = 6.0
    private static func coming(_ c: Column, _ row: Int) -> Double {
        c.bend!.centre - swing - start + swing * .pi / 2 + c.bend!.head - Double(row) * sitting - aisle - swing
    }
    private static func arriving(_ c: Column, _ s: Double, _ o: Double, _ out: inout Cursor) {
        let centre = c.bend!.centre, straight = centre - swing - start, arc = swing * .pi / 2
        if s <= straight {
            (out.along, out.across, out.u, out.v) = (start + s, aisle - o, 1, 0)
        } else if s >= straight + arc {
            (out.along, out.across, out.u, out.v) = (centre + o, aisle + swing + s - straight - arc, 0, 1)
        } else {
            let t = (s - straight) / swing
            (out.along, out.across, out.u, out.v) = (centre - swing + (swing + o) * sin(t), aisle + swing - (swing + o) * cos(t), cos(t), sin(t))
        }
    }

    // Minute each column is filled, as columns completed so far.
    private static let first: [(Double, Double)] = [(0, 450), (2, 485), (3, 502), (4, 518), (5, 532), (8, 605)]
    private static let second: [(Double, Double)] = [(0, 365), (11, 405), (21, 450), (27, 490), (36, 545), (48, 645)]

    static func line(_ day: LineDay) -> WaitingLine {
        let morning = max(zone, min(48, rounded(48 * day.participants / 150000)))
        let columns = (0..<early + morning).map { k -> Column in
            let isEarly = k < early, i = isEarly ? k : k - early, line = join(centre(k)), base = line.join + line.lead
            func filled(_ n: Int) -> Double { isEarly ? curve(first, Double(n)) : curve(second, Double(n * 48) / Double(morning)) }
            func spaced(_ gap: Double) -> [Double] { (0..<line.depth).map { base + Double($0) * gap } }
            let c = Column(k: k, ticket: isEarly ? .early : .am, seats: spaced(sitting), stands: spaced(standing), from: filled(i), to: filled(i + 1),
                           stand: isEarly ? 600 : nil, release: isEarly ? (k < 4 ? 605 : 627) : 640)
            c.bend = line
            c.fences = [(3.2, k % zone == 0)] + (k % zone == zone - 1 || k == early + morning - 1 ? [(-3.2, true)] : [])
            c.name = "\(k / zone + 1)の\(k % zone + 1) 列"
            return c
        }
        // People per second past the wristband check.
        let rate = 7.7 / day.surge
        return WaitingLine(LineRules(seed: 700000, columns: columns, rates: [.early: rate, .am: rate], push: 1.49, opens: [.early: 630, .am: 660],
                                     serving: 83, seated: 0.88, post: columns[columns.count - 1].bend!.join, place: place,
                                     heading: { atan2(p * $0 + q * $1, q * $0 - p * $1) }, near: { hypot2($0 - 735, $1 + 70) < 300 },
                                     pose: leaving, come: arriving, coming: coming), open: day.open, guest: day.guest)
    }
}

// A corner of a walking route: x, z, height and an optional half-width that also marks it as open floor.
struct Pin: ExpressibleByArrayLiteral {
    var x, z, y, wide: Double
    init(arrayLiteral v: Double...) { self.init(v) }
    init(_ v: [Double]) { (x, z, y, wide) = (v[0], v[1], v[2], v.count > 3 ? v[3] : 0) }
}
