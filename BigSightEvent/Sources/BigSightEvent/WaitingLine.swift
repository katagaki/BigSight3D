import Foundation

let lineWidth = 8, sitting = 0.85, standing = 0.66
private let group = 13, abreast = 0.65, walk = 1.15, march = 1.25, react = 0.36, apart = 5.0, slack = 0.35

struct Corner {
    var x, z, r: Double
    init(_ x: Double, _ z: Double, _ r: Double = 0) { self.x = x; self.z = z; self.r = r }
}

// A position on a route with its direction, keeping the last segment to search from.
struct Cursor {
    var i = 0
    var along = 0.0, across = 0.0, u = 0.0, v = 0.0
}

typealias Openness = (Double, Double, Double) -> Bool

final class Track {
    // Position and distance before the wristband check, from the check backwards.
    let points: [(x: Double, z: Double, d: Double)]
    var length: Double { points[points.count - 1].d }
    private var skirts: [[Double]] = []

    init(_ corners: [Corner]) {
        var route: [(Double, Double)] = []
        for (i, c) in corners.enumerated() {
            if c.r == 0 { route.append((c.x, c.z)); continue }
            func to(_ o: Corner) -> (Double, Double) { let d = hypot2(o.x - c.x, o.z - c.z); return ((o.x - c.x) / d, (o.z - c.z) / d) }
            let u = to(corners[i - 1]), v = to(corners[i + 1])
            let bend = .pi - acos(u.0 * v.0 + u.1 * v.1), cut = c.r * tan(bend / 2), mid = hypot2(u.0 + v.0, u.1 + v.1), far = c.r / cos(bend / 2)
            let cx = c.x + (u.0 + v.0) / mid * far, cz = c.z + (u.1 + v.1) / mid * far
            let s = atan2(c.z + u.1 * cut - cz, c.x + u.0 * cut - cx), e = atan2(c.z + v.1 * cut - cz, c.x + v.0 * cut - cx)
            let sweep = atan2(sin(e - s), cos(e - s))
            for k in 0...12 { route.append((cx + c.r * cos(s + sweep * Double(k) / 12), cz + c.r * sin(s + sweep * Double(k) / 12))) }
        }
        let end = route[route.count - 1]
        var track = [(x: end.0, z: end.1, d: 0.0)]
        for (a, b) in route.dropLast().reversed() {
            let last = track[track.count - 1]
            track.append((a, b, last.d + hypot2(a - last.x, b - last.z)))
        }
        points = track
    }

    // Position a distance before the check, with an offset to the right of travel.
    func ahead(_ d: Double, _ o: Double, _ out: inout Cursor) {
        var i = min(points.count - 2, out.i)
        while i > 0 && points[i].d > d { i -= 1 }
        while i < points.count - 2 && points[i + 1].d < d { i += 1 }
        out.i = i
        let a = points[i], b = points[i + 1], n = b.d - a.d, t = (d - a.d) / n, x = (a.x - b.x) / n, y = (a.z - b.z) / n
        out.along = a.x + (b.x - a.x) * t + y * o
        out.across = a.z + (b.z - a.z) * t - x * o
        out.u = x
        out.v = y
    }

    // People step around lamp posts and planters, keeping the order they walk in.
    func skirt(_ open: Openness, _ level: (Double, Double) -> Double) {
        if !skirts.isEmpty { return }
        let reach = 40, elbow = 4, room = reach * 2 + 1, n = Int((length * 2).rounded(.up)) + 1
        func side(_ k: Int) -> Double { (Double(k) - Double(lineWidth - 1) / 2) * abreast }
        func offset(_ j: Int) -> Double { Double(j - reach) / 10 }
        var out = Cursor(), wide = [[Double]](repeating: [Double](repeating: 0, count: n), count: lineWidth)
        func free(_ d: Double, _ o: Double) -> Bool { ahead(d, o, &out); return open(out.along, out.across, level(out.along, out.across)) }
        for i in 0..<n {
            let d = Double(i) / 2
            if (0..<lineWidth).allSatisfy({ free(d, side($0)) }) { continue }
            let clear = (0..<room).map { free(d, offset($0)) }
            var best = [Double](repeating: 0, count: room), steps: [[Int]] = []
            for k in 0..<lineWidth {
                var from = [Int](), cost = [Double](), low = Double.infinity, at = -1
                for j in 0..<room {
                    if k == 0 { low = 0 } else if j >= elbow && best[j - elbow] < low { low = best[j - elbow]; at = j - elbow }
                    from.append(at)
                    let miss = offset(j) - side(k)
                    cost.append(clear[j] ? low + miss * miss : .infinity)
                }
                steps.append(from)
                best = cost
            }
            var j = best.indices.min { best[$0] < best[$1] }!
            if best[j] == .infinity { continue }
            for k in stride(from: lineWidth - 1, through: 0, by: -1) {
                let move = offset(j) - side(k)
                for near in max(0, i - 4)...min(n - 1, i + 4) where abs(move) > abs(wide[k][near]) { wide[k][near] = Double(Float(move)) }
                j = steps[k][j]
            }
        }
        skirts = wide.map { row in
            (0..<n).map { i in
                let near = row[max(0, i - 3)...min(n - 1, i + 3)]
                return Double(Float(near.reduce(0, +) / Double(near.count)))
            }
        }
    }

    func beside(_ d: Double, _ o: Double) -> Double {
        let i = max(0, min(skirts[0].count - 1, rounded(d * 2)))
        let k = clamp(o / abreast + Double(lineWidth - 1) / 2, 0, Double(lineWidth) - 1.001), f = whole(k), t = k - Double(f)
        return o + skirts[f][i] * (1 - t) + skirts[f + 1][i] * t
    }
}

final class Column {
    let k: Int
    var ticket: Ticket
    var track: Track!
    // How far each row is from the check before and after it closes up.
    var seats: [Double]
    var stands: [Double]
    var from: Double
    var to: Double
    var stand: Double?
    var release: Double
    var fences: [(side: Double, full: Bool)] = []
    var name: String?
    var begin = 0.0
    var follows = false
    var spread = 1.0
    var bend: Lot.Bend?

    var rows: [Row] = []
    var live = false
    var before = 0
    var rise = 0.0
    var depth: Int { seats.count }

    init(k: Int, ticket: Ticket, track: Track? = nil, seats: [Double], stands: [Double], from: Double, to: Double, stand: Double? = nil, release: Double) {
        self.k = k
        self.ticket = ticket
        self.track = track
        self.seats = seats
        self.stands = stands
        self.from = from
        self.to = to
        self.stand = stand
        self.release = release
    }

    func copy(rows n: Int, from: Double, to: Double, stand: Double?, release: Double) -> Column {
        let c = Column(k: k, ticket: ticket, track: track, seats: Array(seats.prefix(n)), stands: Array(stands.prefix(n)), from: from, to: to, stand: stand, release: release)
        c.spread = spread
        return c
    }
}

final class Row {
    unowned(unsafe) let column: Column
    let r: Int
    var v = 0.0
    var s: Double?
    var d: Double
    var since = 0.0
    var people: [Waiter] = []
    init(_ column: Column, _ r: Int, _ s: Double?, _ d: Double) {
        self.column = column
        self.r = r
        self.s = s
        self.d = d
    }
}

final class Waiter {
    unowned(unsafe) let row: Row
    let lane: Int
    let seed: Int
    var phase: Double
    var walking = false
    let lag, shift, glance: Double
    let rests: Bool
    let settle: Double
    var gone = false
    var i = 0
    var x = 0.0, y = 0.0, z = 0.0, angle = 0.0
    var look: Look?
    var gear: Gear?

    init(row: Row, lane: Int, seed: Int, lag: Double, shift: Double, rests: Bool) {
        self.row = row
        self.lane = lane
        self.seed = seed
        self.lag = lag
        self.shift = shift
        self.rests = rests
        phase = Double(seed)
        glance = (noise(seed + 2) - 0.5) * 0.7
        settle = noise(seed + 17)
    }
}

struct Mark { var x, z, angle, y: Double }
struct Steward { var x, y, z: Double; var seed: Int; var angle: Double }
struct Guest { var ticket: Ticket; var arrival: Double }

struct LineRules {
    var seed: Int
    var columns: [Column]
    var rates: [Ticket: Double]
    var push: Double
    var opens: [Ticket: Double]
    var serving: Double
    var seated: Double
    var post: Double
    var wide = lineWidth
    var staffed = 590.0
    var place: (Double, Double) -> (Double, Double) = { ($0, $1) }
    var heading: (Double, Double) -> Double = { atan2($0, $1) }
    var level: (Double, Double) -> Double = { _, _ in 0 }
    var near: (Double, Double) -> Bool
    var pose: (Column, Double, Double, inout Cursor) -> Void
    var come: (Column, Double, Double, inout Cursor) -> Void
    var coming: (Column, Int) -> Double
}

final class WaitingLine {
    private struct Group { var c: Column; var g: Int; var at: Double; var enter: Double }

    let rules: LineRules
    let cohorts: [Column]
    let rows: Int
    private let open: Openness
    private let tickets: [Ticket]
    private var sizes: [Ticket: Int] = [:]
    private let own: Column?
    private var seat = 0
    private let groups: [Group]
    private(set) var count = 0
    private var next = 0, last: Row?, tail: Double?, quota = 0.0, clock = -1.0

    init(_ rules: LineRules, open: @escaping Openness, guest: Guest?) {
        self.rules = rules
        self.open = open
        cohorts = rules.columns
        var sizes: [Ticket: Int] = [:], tickets: [Ticket] = []
        for c in cohorts {
            c.before = sizes[c.ticket] ?? 0
            if sizes[c.ticket] == nil { tickets.append(c.ticket) }
            sizes[c.ticket] = c.before + c.depth
            let entry = rules.opens[c.ticket]! + Double(c.before) * Double(rules.wide) * 0.96 / rules.rates[c.ticket]! / 60
            c.rise = c.stand ?? max(625, entry - 30)
        }
        self.sizes = sizes
        self.tickets = tickets
        rows = tickets.reduce(0) { $0 + sizes[$1]! }
        own = guest.flatMap { g in
            let mine = rules.columns.filter { $0.ticket == g.ticket }
            return mine.dropFirst().reduce(mine.first) { a, b in g.arrival >= b.from && b.from >= a!.from ? b : a }
        }
        if let own, let guest {
            seat = max(6, min(own.depth - 3, whole(Double(own.depth) * (guest.arrival - own.from) / (own.to - own.from))))
        }
        let coming = rules.coming
        groups = cohorts.flatMap { c in
            (0..<(c.depth + group - 1) / group).map { g in
                let at = c.from + (c.to - c.from) * min(1, Double((g + 1) * group) / Double(c.depth))
                return Group(c: c, g: g, at: at, enter: at - (c.follows ? 0.5 : coming(c, g * group) / walk / 60))
            }
        }.sorted { $0.enter < $1.enter }
    }

    private func side(_ lane: Int) -> Double { (Double(lane) - Double(rules.wide - 1) / 2) * abreast }

    private func pose(_ m: Waiter, _ row: Row, _ loose: Double) {
        let c = row.column, o = side(m.lane) + m.shift * (1 + loose)
        var out = Cursor(i: m.i)
        if let s = row.s { rules.come(c, s - m.lag * (1 + 3 * loose), o, &out) } else { rules.pose(c, row.d + m.lag * (1 + loose), o, &out) }
        m.i = out.i
        (m.x, m.z) = rules.place(out.along, out.across)
        m.y = rules.level(m.x, m.z)
        m.angle = rules.heading(out.u, out.v) + (m.walking ? 0 : m.glance)
    }

    func mark(_ c: Column, _ d: Double, _ o: Double) -> Mark {
        var out = Cursor()
        rules.pose(c, d, o, &out)
        let (x, z) = rules.place(out.along, out.across)
        return Mark(x: x, z: z, angle: rules.heading(out.u, out.v), y: rules.level(x, z))
    }

    @discardableResult private func add(_ c: Column, _ r: Int, _ s: Double?, _ d: Double?) -> Row {
        let row = Row(c, r, s, d ?? c.seats[r])
        for lane in 0..<rules.wide {
            let id = rules.seed + c.k * 1000 + r * rules.wide + lane
            if noise(id + 7) < 0.04 || c === own && (r == seat || r == seat + 1) && (lane == rules.wide / 2 - 1 || lane == rules.wide / 2) { continue }
            let lag = 0.2 * noise(id + 31), shift = 0.12 * (noise(id) - 0.5), p = mark(c, row.d + lag, side(lane) + shift)
            if !open(p.x, p.z, p.y) { continue }
            let m = Waiter(row: row, lane: lane, seed: id, lag: lag, shift: shift, rests: noise(id + 13) < rules.seated)
            pose(m, row, 0)
            row.people.append(m)
        }
        count += row.people.count
        c.rows.append(row)
        return row
    }

    private func drop(_ row: Row) {
        row.column.rows.removeAll { $0 === row }
        for m in row.people { m.gone = true }
        count -= row.people.count
        row.people = []
    }

    private func step(_ row: Row, _ go: Double, _ loose: Double) {
        for m in row.people {
            m.walking = go > 0.002
            m.phase += go * 7
            pose(m, row, loose)
        }
    }

    private func enter(_ g: Group, _ minute: Double, late: Double = 0, jumped: Bool = false) {
        let c = g.c, chase = c.follows && !jumped
        let start = chase ? max(last.map { $0.d + 1.2 } ?? 0, (tail ?? 0) + 40) : 0
        for r in g.g * group..<max(g.g * group, min(c.depth, (g.g + 1) * group)) {
            let behind = Double(r - g.g * group), s = late * walk * 60 - behind * 0.95
            let settled = c.follows || s >= rules.coming(c, r)
            let row = add(c, r, settled ? nil : s, chase ? start + behind * 1.1 : c.follows ? min(c.seats[r], c.track.length) : nil)
            if settled { row.since = g.at } else { last = row }
            if chase { row.v = march }
            if c.follows { last = row }
        }
    }

    private func arrive(_ minute: Double, _ dt: Double) {
        while next < groups.count && groups[next].enter <= minute {
            let g = groups[next], stale = minute - g.enter > 20
            if !stale, let s = last?.s, s < 12 { break }
            enter(g, minute, late: stale ? 60 : 0)
            next += 1
        }
        for c in cohorts {
            for row in c.rows {
                guard let s = row.s else { continue }
                let end = rules.coming(c, row.r), go = min(walk * dt, end - s)
                if s + go >= end - 0.001 {
                    row.s = nil
                    row.since = minute
                    step(row, 0, 0)
                } else {
                    row.s = s + go
                    step(row, go, min(1, (end - s - go) / 12))
                }
            }
        }
    }

    private func released(_ ticket: Ticket, _ minute: Double) -> Int {
        whole(max(0, minute - rules.opens[ticket]!) * 60 * rules.rates[ticket]! / Double(rules.wide) / 0.96)
    }

    private func depart(_ minute: Double, _ dt: Double, _ pass: (Waiter) -> Bool) {
        // The check pauses now and then, which sends waves of stopping back through the line.
        let first = cohorts.first { !$0.rows.isEmpty }
        let on = first.map { minute >= rules.opens[$0.ticket]! && (minute * 60).truncatingRemainder(dividingBy: 90) < rules.serving } ?? false
        quota = on ? min(6, quota + dt * rules.rates[first!.ticket]! * rules.push) : 0
        var front: Double?, chasing = false
        tail = nil
        for c in cohorts {
            let ready = minute >= c.rise + 2.5, lead = c.rows.first
            var live = false, emptied = false
            for row in c.rows {
                emptied = emptied || row.people.isEmpty
                if row.s != nil { live = true; continue }
                if ready {
                    let floor = minute >= c.release ? 0 : c.stands[row.r]
                    let ahead = front.map { minute < c.release && !c.follows ? -1 : $0 + standing + (row.r > 0 && lead !== row ? 0 : apart) } ?? -1
                    let stop = max(floor != 0 ? floor : on ? -1 : 0, ahead)
                    // People who have stopped set off again only once a gap has opened.
                    let v = row.v == 0 && stop != floor && row.d - stop < slack ? 0 : clamp((row.d - stop) / react, 0, march)
                    let go = min(v * dt, max(0, row.d - max(0, stop)))
                    if go > 0.001 || row.v != 0 {
                        row.d -= go
                        row.v = go > 0.001 ? v : 0
                        live = true
                        step(row, go > 0.001 ? go : 0, row.v / march)
                    }
                    if row.d < 0.06 {
                        var through = false
                        for m in row.people where quota >= 1 && pass(m) {
                            m.gone = true
                            quota -= 1
                            count -= 1
                            through = true
                        }
                        if through { row.people.removeAll(where: \.gone) }
                        emptied = emptied || row.people.isEmpty
                    }
                }
                if let front { chasing = chasing || row.d - front > 8 }
                front = row.d
                if !chasing { tail = front }
            }
            if emptied { c.rows.removeAll { $0.people.isEmpty } }
            c.live = live || minute >= c.release && c.rows.contains { $0.d < c.stands[0] - 1 }
        }
    }

    // Faster clock speeds outrun the check, so shorten the line from the back.
    private func trim(_ minute: Double) {
        for ticket in tickets where minute >= rules.opens[ticket]! {
            let mine = cohorts.filter { $0.ticket == ticket }, held = mine.reduce(0) { $0 + $1.rows.count }
            var over = min(6, held - sizes[ticket]! + released(ticket, minute) - 240)
            for c in mine.reversed() {
                while over > 0, let row = c.rows.last { drop(row); over -= 1 }
            }
        }
    }

    private func fill(_ minute: Double, _ prime: (Double, Double, Bool) -> Void) {
        count = 0
        next = 0
        last = nil
        quota = 0
        for c in cohorts { c.rows = []; c.live = false }
        while next < groups.count && groups[next].enter <= minute {
            enter(groups[next], minute, late: minute - groups[next].enter, jumped: true)
            next += 1
        }
        var front: Double?
        for ticket in tickets {
            let open = rules.opens[ticket]!
            var gone = released(ticket, minute)
            if gone > 0 { prime(rules.rates[ticket]!, minute - open, gone < sizes[ticket]!) }
            for c in cohorts where c.ticket == ticket {
                let skipped = min(gone, c.rows.count)
                gone -= skipped
                for row in c.rows.prefix(skipped) { count -= row.people.count; for m in row.people { m.gone = true } }
                c.rows.removeFirst(skipped)
                for (i, row) in c.rows.enumerated() {
                    if row.s != nil || minute < c.rise + 2.5 { continue }
                    let home = c.stands[row.r], moved = minute < c.release ? home : max(0, home - (minute - c.release) * 60 * march)
                    let behind = front.map { $0 + (minute < open ? standing : 0.92) + (i == 0 ? apart : 0) } ?? 0
                    row.d = min(home, max(moved, behind))
                    front = row.d
                    step(row, 0, 0)
                }
            }
        }
    }

    func tick(_ minute: Double, _ dt: Double, pass: (Waiter) -> Bool = { _ in true }, prime: (Double, Double, Bool) -> Void = { _, _, _ in }) {
        if clock < 0 || minute < clock || minute - clock > 3 { fill(minute, prime) }
        clock = minute
        arrive(minute, dt)
        depart(minute, dt, pass)
        trim(minute)
    }

    @inline(__always) func resting(_ m: Waiter, _ minute: Double) -> Bool {
        m.rests && m.row.s == nil && minute - m.row.since > 2 && minute < m.row.column.rise + 2.5 * m.settle
    }

    func each(_ body: (Waiter) -> Void) {
        for c in cohorts { for row in c.rows { row.people.forEach(body) } }
    }

    func spot() -> Mark? {
        guard let own else { return nil }
        if let row = own.rows.first(where: { $0.r == seat }), row.s == nil { return mark(own, row.d, 0) }
        if own.follows, let last { return mark(own, last.d + 1.5, 0) }
        for c in cohorts.reversed() where c.ticket == own.ticket && c.from <= own.from {
            guard let back = c.rows.last(where: { $0.s == nil && !$0.people.isEmpty }) else { continue }
            let p = mark(c, back.d + 1.05, 0)
            if open(p.x, p.z, p.y) { return p }
        }
        return mark(own, own.seats[seat], 0)
    }

    // Where the person holding the tail sign stands.
    func rear() -> Mark? {
        for c in cohorts.sorted(by: { $0.from > $1.from }) {
            if let row = c.rows.last(where: { $0.s == nil }) { return mark(c, (c.follows ? tail ?? row.d : row.d) + 1, 0) }
        }
        return nil
    }

    // Staff stand either side of the route and walk ahead of each block.
    func staff(_ minute: Double) -> [Steward] {
        var list: [Steward] = []
        if let back = rear(), open(back.x, back.z, back.y) { list.append(Steward(x: back.x, y: back.y, z: back.z, seed: rules.seed + 282000, angle: back.angle)) }
        if minute < rules.staffed || !cohorts.contains(where: { !$0.rows.isEmpty }) { return list }
        func at(_ c: Column, _ d: Double, _ o: Double, _ id: Int, _ turn: Double = 0) {
            let p = mark(c, d, o)
            if open(p.x, p.z, p.y) { list.append(Steward(x: p.x, y: p.y, z: p.z, seed: id, angle: p.angle + turn)) }
        }
        let end = cohorts[cohorts.count - 1], beside = side(rules.wide - 1) + 1.8
        for (i, d) in stride(from: 6, to: max(6, rules.post), by: 15).enumerated() {
            at(end, d, i % 2 != 0 ? beside : -beside, rules.seed + 280000 + i, i % 2 != 0 ? -.pi / 2 : .pi / 2)
        }
        for c in cohorts {
            if let row = c.rows.first, row.r == 0, row.s == nil, minute >= c.rise {
                at(c, max(-0.5, row.d - 1.7), Double(c.k % 3 - 1) * 0.8, rules.seed + 281000 + c.k)
            }
        }
        return list
    }
}
