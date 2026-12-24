import Foundation

public enum Ticket: String, CaseIterable, Sendable { case early, am, pm }
public enum Gate: String, CaseIterable, Sendable { case east, west }
public enum Season: String, CaseIterable, Sendable {
    case winter, summer
    public var baseline: Double { self == .summer ? 130000 : 150000 }
}

// Minutes since midnight.
public struct Admission: Sendable {
    public var site: String
    public var east: Bool
    public var open: Double
    public var pressure: Double
    public var entry: Double
    public var wait: Double
    public var move: Double
    public var extrapolated: Bool
    public var samples: Int

    // Queue arrival, entry, final movement start and that day's attendance.
    private typealias Row = (Double, Double, Double?, Double?)
    private static let c106 = (130000.0, 120000.0)
    private static let history: [Season: [String: [Row]]] = [
        .winter: [
            "earlyeast": [(440, 630, 605, nil), (530, 640, nil, nil)],
            "earlywest": [(453, 640, nil, nil), (510, 630, nil, nil)],
            "ameast": [(450, 690, nil, nil), (480, 698, 668, nil), (494, 694, 670, nil), (545, 710, 690, nil)],
            "amwest": [(490, 680, 650, nil), (600, 700, nil, nil)],
            "pmwest": [(540, 750, nil, nil), (605, 780, nil, nil), (690, 785, nil, nil), (720, 785, nil, nil),
                       (733, 820, nil, nil), (740, 800, nil, nil), (750, 810, nil, nil), (780, 840, nil, nil)]
        ],
        .summer: [
            "earlyeast": [(570, 640, 625, c106.0)],
            "earlywest": [(473, 636, nil, nil)],
            "ameast": [(530, 701, 685, c106.1)],
            "amwest": [(660, 720, nil, c106.0)],
            "pmwest": [(550, 750, nil, nil), (620, 750, nil, nil), (667, 755, nil, nil), (680, 760, nil, c106.0), (705, 765, nil, nil)]
        ]
    ]

    // Pool adjacent reversals so arriving later can't give an earlier entry.
    private static func fit(_ rows: [(Double, Double)]) -> [(Double, Double)] {
        var groups: [(sum: Double, n: Int)] = []
        for (_, entry) in rows {
            var sum = entry, n = 1
            while let last = groups.last, last.sum / Double(last.n) > sum / Double(n) {
                sum += last.sum
                n += last.n
                groups.removeLast()
            }
            groups.append((sum, n))
        }
        let times = groups.flatMap { Array(repeating: $0.sum / Double($0.n), count: $0.n) }
        return zip(rows, times).map { ($0.0, $1) }
    }

    public init(ticket: Ticket, arrival: Double, gate: Gate, season: Season = .winter, participants: Double? = nil, surge: Double = 1) {
        let typical = season.baseline, participants = participants ?? typical
        let east = gate == .east && arrival < 720 && ticket != .pm
        let early = ticket == .early, pm = ticket == .pm
        let open: Double = early ? 630 : pm ? 750 : 660
        let rows = Self.history[season]![ticket.rawValue + (east ? "east" : "west")]!
        let pressure = participants / typical * surge
        var points = Self.fit(rows.map { ($0.0, open + ($0.1 - open) * typical / ($0.3 ?? typical)) })
        let first = points[0].0, last = points[points.count - 1].0
        let start = open - (early || pm ? 150 : 270)
        if first > start { points.insert((start, open), at: 0) }
        if last < open {
            let projected = points[points.count - 1].1 + (early ? 0.08 : pm ? 0.4 : 0.24) * (open - last)
            points.append((open, east ? min(720, projected) : projected))
        }
        let delay = (curve(points, arrival) - open) * pressure
        let entry = max(arrival + 3, min(east ? 720 : 960, open + Double(rounded(delay))))
        let movement = rows.compactMap { r in r.2.map { (r.0, (r.1 - $0) * participants / (r.3 ?? typical) * surge) } }
        let duration = movement.isEmpty ? entry - open : curve(movement, arrival)
        site = east ? "East Outdoor Parking" : early && arrival < 720 ? "Rooftop Exhibition Area" : "Symbol Promenade Park"
        self.east = east
        self.open = open
        self.pressure = pressure
        self.entry = entry
        wait = entry - arrival
        move = max(arrival, min(entry - 3, entry - Double(rounded(duration))))
        extrapolated = arrival < first || arrival > last
        samples = rows.count
    }
}
