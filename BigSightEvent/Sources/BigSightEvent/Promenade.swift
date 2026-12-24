import Foundation

private let deckHeight = 5.6

// The lines that wait on Symbol Promenade Park, the Entrance Plaza and Yume-no-Ohashi.
enum Promenade {
    private static let f = deckHeight
    private static let foot = Corner(0.8, -255)
    // Tsudoi Bridge rises from the promenade and falls again to the west.
    private static func arch(_ x: Double) -> Double { 11 - 1.525e-4 * (x + 832) * (x + 832) }
    private static func yume(_ x: Double) -> Double {
        x < -1160 ? 0 : x < -1004 ? arch(-1004) * (x + 1160) / 156 : x < -618 ? arch(x) : x < -558 ? arch(-618) * (-558 - x) / 60 : 0
    }
    private static func rise(_ x: Double) -> Double {
        x > -284 ? 0 : x < -546 ? yume(x) : x < -482 ? 5.1 * (x + 546) / 64 : x < -380 ? 5.1 : 5.1 * (-284 - x) / 96
    }
    static func ground(_ x: Double, _ z: Double) -> Double { z < -346 ? rise(x) : 0 }
    // Nobody waits on the roads that cross the promenade.
    private static func onRoad(_ x: Double) -> Bool { x > -566 && x < -543 || x > -284 && x < -255 || x > -128 && x < -105 }

    private static let street = Corner(-262, -290), north = Corner(-262, -423, 8), aisle = -404.4, top = -413.5, low = -353.0
    // People from the promenade move up into the western part of the plaza as it empties.
    private static let inside = [Corner(-35.3, low, 4), Corner(-25, low, 4), Corner(-25, top, 4), Corner(-15, top, 4), Corner(-15, -346, 5), Corner(0.8, -346, 8), foot]
    private static let south = [Corner(-377, -349.9, 6), Corner(-41.5, -349.9, 5), Corner(-41.5, top, 3), Corner(-35.3, top, 3)] + inside
    private static let lawn = [street, Corner(-262, aisle, 5), Corner(-338, aisle, 5)]

    private struct Area {
        var x: Double?
        var from: Double?, to: Double?
        var spread = 1.0
        var head = -36.0, tail = -416.0
        var stand: Double?, release: Double?
        var path: [Corner]
    }

    // The plaza fills from the west, then beside the canopy, and in the centre last. Once the early line has
    // gone the two western columns move up to the stairs. Read from fixed-camera footage of C108.
    private static let plaza: [Area] = {
        let columns: [(x: Double, from: Double, to: Double, spread: Double, front: (Double, Double)?)] = [
            (-41.5, 385, 408, 1, (4.5, -343)), (-35.7, 400, 424, 1, (-2.9, -349)), (-25, 416, 440, 1.5, nil), (-15, 432, 455, 1.5, nil),
            (-5.9, 478, 500, 1.12, nil), (0, 495, 517, 1.12, nil), (5.9, 512, 535, 1.12, nil), (15, 438, 458, 1.5, nil), (24.7, 448, 470, 1.5, nil)
        ]
        return columns.map { c in
            var path = [street, north, Corner(c.x, -423, 5)]
            if let front = c.front { path += [Corner(c.x, front.1, 5), Corner(front.0, front.1, 5), Corner(front.0, -273, 6), Corner(0.8, -263, 6)] }
            else if abs(c.x) < 7 { path += [Corner(c.x, -346, 6), Corner(0.8, -322, 8)] }
            else { path += [Corner(c.x, -346, 6), Corner(0.8, -346, 8)] }
            return Area(x: c.x, from: c.from, to: c.to, spread: c.spread, head: -354, tail: -417, stand: c.front != nil ? 522 : 615, path: path + [foot])
        }
    }()
    private static let areas: [Area] = {
        let walks = [
            Area(tail: -368, path: lawn + [Corner(-338, -391, 5), Corner(-377, -391, 5)] + south),
            Area(tail: -334, path: [street, Corner(-262, aisle, 5), Corner(-341, aisle, 5), Corner(-341, -423, 5), Corner(-35.3, -423, 5)] + inside),
            Area(tail: -252, path: [street, Corner(-262, -429.8, 5), Corner(-35.3, -429.8, 5)] + inside)
        ].map { a in var a = a; a.head = -47; return a }
        let decks = [-388.6, -382.2].map { z in
            Area(head: -376, tail: -480, path: lawn + [Corner(-338, -390.8, 3), Corner(-379, -390.8, 4), Corner(-391, -395.2, 4), Corner(-488, -395.2, 3),
                                                      Corner(-488, z, 3), Corner(-377, z, 3), Corner(-377, -349.9, 4)] + south.dropFirst())
        }
        return plaza + (walks + decks).map { a in var a = a; a.release = 663; return a }
    }()
    private static let filling: [(Double, Double)] = [(0, 500), (0.45, 548), (0.75, 590), (1, 632)]

    private static let columns: [(area: Area, column: Column)] = areas.enumerated().map { k, a in
        let track = Track(a.path), length = track.length
        var seats: [Double] = [], out = Cursor(), d = 0.0
        while d < length {
            track.ahead(d, 0, &out)
            let x = out.along, z = out.across
            let waits = a.x.map { abs(x - $0) < 0.1 && z < a.head && z > a.tail } ?? (out.u > 0.99 && x < a.head && x > a.tail && !onRoad(x))
            if waits && (seats.isEmpty || d >= seats[seats.count - 1] + 0.8) { seats.append(d) }
            d += 0.1
        }
        let first = a.stand == 522 ? 15 : seats[0]
        let c = Column(k: k, ticket: .am, track: track, seats: seats, stands: seats.indices.map { first + Double($0) * standing }, from: 0, to: 0, release: 0)
        c.spread = a.spread
        return (a, c)
    }
    private static let total = columns.reduce(0) { $0 + $1.column.depth }, packed = columns.prefix(plaza.count).reduce(0) { $0 + $1.column.depth }

    // Up either side of the stairs handrail and over the bridge, then along the west deck to the corporate booths on 4F.
    static let steps: [(Double, Double)] = [(-251, 0), (-246.2, 1.87), (-244.3, 1.87), (-239.6, 3.73), (-237.7, 3.73), (-233, deckHeight)]
    static let climbs: [[Pin]] = [(-1.0, -2.6, -5.5, -1.3), (2.6, 4.4, 7.4, 2.3)].map { a, x, b, c in
        [[a, -255, 0, 1.5]] + steps.map { [x, $0.0, $0.1, 2.2] } + [[x, -150, f, 2.2], [b, -122, f, 2], [b, -104, f, 2], [c, -90, f, 1.4], [c, -52, f, 1.4]]
    }
    static let deck: [Pin] = [[-1.3, -27, f, 1.4], [-10, -13, f, 2], [-24.8, -0.8, f, 3], [-102, 0, f], [-105.8, 71, f], [-105.8, 192, f], [-103.5, 212, f], [-90, 219.8, f], [-75.5, 221.5, f], [-74.5, 226.9, f, 1.4], [-84.1, 236.4, 15, 1.4], [-86, 239, 15], [-86, 243, 15]]

    // One long line in blocks. Blocks that form after it starts moving catch up with its tail.
    static func procession(track: Track, ticket: Ticket, people: Double, filling: [(Double, Double)], release: Double, head: Double = 0, lead: Double = 70,
                           clear: (Double) -> Bool = { _ in true }) -> [Column] {
        let rows = rounded(people / Double(lineWidth) / 0.96), block = 88
        var out = Cursor(), list: [Column] = [], d = head
        for (k, r) in stride(from: 0, to: rows, by: block).enumerated() {
            let depth = min(block, rows - r), from = curve(filling, Double(r) / Double(rows)), to = curve(filling, Double(r + depth) / Double(rows))
            var seats: [Double] = []
            while seats.count < depth {
                track.ahead(d, 0, &out)
                let good = clear(out.along)
                if good { seats.append(d) }
                d += good ? sitting : 0.1
            }
            d += 3
            let c = Column(k: k, ticket: ticket, track: track, seats: seats, stands: seats.indices.map { seats[0] + Double($0) * standing }, from: from, to: to,
                           stand: release - 3, release: release)
            c.begin = seats[seats.count - 1] + lead
            c.follows = to > release
            list.append(c)
        }
        return list
    }

    // Blocks sit wider apart than they walk.
    static func pose(_ c: Column, _ d: Double, _ o: Double, _ out: inout Cursor) {
        let widen = c.spread == 1 ? 1 : 1 + (c.spread - 1) * clamp(min((d - c.seats[0] + 9) / 7, (c.seats[c.seats.count - 1] + 9 - d) / 7), 0, 1)
        c.track.ahead(d, c.track.beside(d, o) * widen, &out)
    }
    static func come(_ c: Column, _ s: Double, _ o: Double, _ out: inout Cursor) { pose(c, c.begin - s, o, &out) }
    static func coming(_ c: Column, _ r: Int) -> Double { c.begin - c.seats[r] }

    private static let pace = 5.6
    static func cleared(_ participants: Double, _ surge: Double = 1) -> Double {
        656 + Double(total) * clamp(participants / 150000, 0.3, 1) * Double(lineWidth) * 0.96 * surge / pace / 60
    }

    static func morning(_ day: LineDay) -> WaitingLine {
        var left = rounded(Double(total) * clamp(day.participants / 150000, 0.3, 1)), list: [Column] = []
        let rest = Double(max(1, left - packed))
        for (a, c) in columns {
            let n = min(left, c.depth)
            if n == 0 { break }
            let done = rest - Double(left)
            left -= n
            let copy = c.copy(rows: n, from: a.from ?? curve(filling, done / rest), to: a.to ?? curve(filling, (done + Double(n)) / rest),
                              stand: a.stand ?? 615, release: a.release ?? 620)
            copy.begin = c.track.length
            copy.fences = c.spread > 1.2 ? [] : [(2.7, false), (-2.7, false)]
            c.track.skirt(day.open, ground)
            list.append(copy)
        }
        return WaitingLine(LineRules(seed: 1700000, columns: list, rates: [.am: pace / day.surge], push: 1.12, opens: [.am: 656], serving: 83, seated: 0.35, post: 150,
                                     level: ground, near: { hypot2($0 + 190, $1 + 330) < 400 }, pose: pose, come: come, coming: coming), open: day.open, guest: day.guest)
    }

    // The afternoon line folds back and forth over Yume-no-Ohashi clear of its lamps and planters, then through
    // the plaza once the morning line has gone.
    private static let route: Track = {
        let west = -1027.0, east = -571.0
        let folds = [Corner(east, -367.5), Corner(west, -367.5, 2), Corner(west, -378.7, 3.1), Corner(east, -378.7, 3.1), Corner(east, -385, 3.1),
                     Corner(west, -385, 3.1), Corner(west, -391.3, 3.1), Corner(east, -391.3, 3.1)]
        let turns = [-41.5, -35.3, -5.6, 0.8, 15, 24.7].enumerated().flatMap { i, x in
            i % 2 != 0 ? [Corner(x, top, 3.1), Corner(x, i < 5 ? low : -345, i < 5 ? 4 : 5)] : [Corner(x, i != 0 ? low : -349.9, i != 0 ? 4 : 5), Corner(x, top, 3.1)]
        }
        return Track(folds + [Corner(-377, -388.6, 4), Corner(-377, -349.9, 6)] + turns + [Corner(0.8, -345, 7), foot])
    }()
    private static let queued: Double = { let end = route.points.last { $0.x > -484 && $0.z < -380 }!; return end.d + end.x + 484 }()
    // Fitted to reported waits. Smaller days had about half the line of C107.
    private static let joining: [(Double, Double)] = [(0, 540), (0.02, 560), (0.11, 605), (0.22, 660), (0.34, 690), (0.47, 720), (0.65, 750), (0.87, 780), (1, 815)]

    static func afternoon(_ day: LineDay) -> WaitingLine {
        let people = 31000 * clamp(1 - (150000 - day.participants) / 40000, 0.35, 1)
        let columns = procession(track: route, ticket: .pm, people: people, filling: joining, release: min(720, cleared(day.participants, day.surge) - 5),
                                 head: queued, clear: { !onRoad($0) })
        route.skirt(day.open, ground)
        return WaitingLine(LineRules(seed: 3000000, columns: columns, rates: [.pm: pace / day.surge], push: 1.12, opens: [.pm: 750], serving: 83, seated: 0.3, post: 150,
                                     staffed: 690, level: ground, near: { $0 < 170 && $0 > -1200 && abs($1 + 390) < 260 }, pose: pose, come: come, coming: coming),
                           open: day.open, guest: day.guest)
    }
}
