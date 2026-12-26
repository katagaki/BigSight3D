import Foundation

// A queue at a table or outside its shutter.
private final class QueueLine {
    let id: String, seed: Int, seconds: Double, want: Int
    var slots: [Slot]
    var space: Int?
    // The point outside and the point inside the shutter.
    var gate: (out: Waypoint, inside: Waypoint)?
    var outer: [QueueLine] = []
    var outdoor: Booth?
    var side = 0
    var marker: (text: String, y: Double, width: Double)?
    var members: [Member] = []
    var due = 0.0, rest = 0.0

    init(id: String, slots: [Slot], seed: Int, seconds: Double, want: Int) {
        self.id = id
        self.slots = slots
        self.seed = seed
        self.seconds = seconds
        self.want = want
    }
}

private final class Member {
    let body: Body
    let seed: Int
    var phase: Double
    var walking = false
    var via: [Waypoint] = []
    init(_ body: Body, seed: Int, phase: Double) {
        self.body = body
        self.seed = seed
        self.phase = phase
    }
}

// Runs the whole event. Not thread safe: EventSession keeps every call on one queue.
final class Festival {
    static let red: UInt32 = 0x98373d, blue: UInt32 = 0x003a6d
    private struct Tile: Hashable { var x, z: Int }

    private struct Park {
        var flow: Flow
        var line: WaitingLine
        var label: String
        var gate: Concourse.Checkpoint
        var cones: [Part]
        var bars: [Part]
        var showsTail = false
    }
    private struct Distant { var people: [Pedestrian] = []; var elapsed = 0.0; var ready = false; let painter = Painter() }
    private struct Earlier {
        var live = false
        var people: [Pedestrian] = [], lines: [String: QueueLine] = [:], order: [QueueLine] = []
        var anchor = Waypoint(x: 0, z: 0)
    }

    let venue: EventVenue, signs: SignAtlas?
    let settings: EventSettings, counts: EventCounts
    let day: Int, entry: Double, site: String, origin: EventPlace
    private(set) var minute: Double
    private(set) var waiting = true
    var speed = 1.0
    let tables: TableGrid
    let grounds: Grounds
    private let roads = RoadTraffic()
    private var attendants: [Attendant] = []
    let plans: [FloorPlan]
    private let floors: [HallFloor]
    private let simulation: Visitors, flow: Concourse
    private var parks: [Park] = []
    private let participants, pressure, packing, example: Double
    private let winter: Bool

    private var selected: Booth?, side = 0, paid: Booth?, servedAt = 0.0
    private var tracked: Visitor?, tracking = false
    private var anchor: (x: Double, y: Double, z: Double, slot: Int)?
    private var rebuilt = 0.0, turn = 0
    private var past = Earlier()
    private var lines: [QueueLine] = [], moving: [Pedestrian] = [], distant: [Distant] = []
    private let positions = CellGrid<Body>()
    private var taken: [Tile: [Slot]] = [:]
    private var guests: [Body] = []
    private var last: (x: Double, z: Double)?, forward = (x: 0.0, z: 1.0)
    private(set) var fixed = Painter(), live = Painter()
    private(set) var generation = 0

    static func scenario(_ s: EventSettings, _ variation: Double) -> (Admission, participants: Double, surge: Double) {
        let participants = s.participants > 0 ? s.participants : s.season.baseline, surge = s.surge > 0 ? s.surge : variation
        return (Admission(ticket: s.ticket, arrival: s.arrival, gate: s.choosesGate ? s.gate : .west, season: s.season, participants: participants, surge: surge), participants, surge)
    }

    init(venue: EventVenue, settings: EventSettings, counts: EventCounts, variation: Double, signs: SignAtlas?) {
        self.venue = venue
        self.settings = settings
        self.counts = counts
        self.signs = signs
        let (s, participants, surge) = Self.scenario(settings, variation)
        day = settings.day
        entry = s.entry
        example = settings.example
        packing = settings.packing
        self.participants = participants
        pressure = s.pressure
        minute = settings.arrival
        winter = settings.season == .winter
        fixed.winter = winter
        live.winter = winter
        live.band = settings.day == 3 ? 0xf0b541 : settings.day == 2 ? 0x35c7b2 : 0xe85881
        plans = Hall.allCases.map { FloorPlan(day: settings.day, hall: $0) }
        for p in plans { p.lanes = crossings(p.booths, settings.packing > 1 ? 0.57 : 0.68) }
        let grounds = Grounds(day: settings.day)
        self.grounds = grounds
        let tables = TableGrid(plans.flatMap(\.booths), grounds: grounds)
        self.tables = tables
        floors = HallFloor.all(venue.areas)
        let flow = Concourse(venue.open, participants: participants, winter: winter, paths: venue.paths, grounds: grounds)
        self.flow = flow
        simulation = Visitors(plans: plans, areas: venue.areas, clear: { !tables.blocked($0, $1, 0) && venue.open($0, $1, 0) }, counts: counts, pressure: s.pressure,
                              winter: winter, limit: rounded(480 * participants / 130000), left: { flow.join($0.x, $0.z, $0.seed, $0.gear) })

        let late = settings.ticket == .pm || settings.arrival >= 720, early = settings.ticket == .early && !late
        let mine: Flow = s.east ? .lot : late ? .afternoon : early ? (settings.arrival < 480 ? .bands : .circles) : .promenade
        func add(_ name: Flow, _ label: String, _ make: (LineDay) -> WaitingLine) -> Park {
            let guest = name == mine ? Guest(ticket: late ? .pm : settings.ticket, arrival: settings.arrival) : nil
            let line = make(LineDay(open: venue.open, participants: participants, surge: surge, guest: guest))
            let (cones, bars) = Self.fixtures(line)
            return Park(flow: name, line: line, label: label, gate: flow.gates[name]!, cones: cones, bars: bars)
        }
        var parks = [add(.lot, "最後尾", Lot.line), add(.promenade, "最後尾", Promenade.morning), add(.afternoon, "午後入場 最後尾", Promenade.afternoon),
                     add(.bands, "早期入場受付 最後尾", Rooftop.bands)]
        parks += Rooftop.lines.map { l in add(l.name, l.title + " 最後尾") { Rooftop.line(l, $0) } }
        flow.tick(minute, 0, view: Waypoint(x: 0, z: 0))
        for p in parks { Self.advance(p, minute, 0) }
        self.parks = parks
        let own = parks.lazy.compactMap { $0.line.spot() }.first!
        site = mine == .bands ? "Entrance Plaza" : s.site
        origin = EventPlace(name: site, x: own.x, y: own.y + 0.1, z: own.z, yaw: atan2(-sin(own.angle), -cos(own.angle)), pitch: -0.08)
    }

    var time: String { "2026.12.\(28 + day) " + eventClock(minute) + String(format: ":%02d", Int(minute.truncatingRemainder(dividingBy: 1) * 60)) }

    private static func advance(_ p: Park, _ minute: Double, _ dt: Double) {
        p.line.tick(minute, dt, pass: { p.gate.enter($0.x, $0.z, $0.seed, $0.lane) != nil }, prime: p.gate.prime)
    }

    private static func fixtures(_ line: WaitingLine) -> ([Part], [Part]) {
        let p = Painter()
        for c in line.cohorts {
            for (side, full) in c.fences {
                let at = stride(from: 0, to: c.seats.count, by: full ? 4 : 8).map { c.seats[$0] - 0.8 }
                for (i, d) in at.enumerated() {
                    let m = line.mark(c, d, side)
                    p.cones.append(p.part(m.x, m.y, m.z, 1, 1, 1, 0xe0321f))
                    p.box(m.x, m.y + 0.025, m.z, 0.38, 0.05, 0.38, 0xe0321f, m.angle)
                    guard full, i + 1 < at.count, at[i + 1] - d < 5 else { continue }
                    let long = at[i + 1] - d
                    for j in 0..<9 {
                        let b = line.mark(c, d + long * (Double(j) + 0.5) / 9, side)
                        p.box(b.x, b.y + 0.66, b.z, 0.035, 0.035, long / 9, j % 2 != 0 ? 0x1b1b1b : 0xf0b323, b.angle)
                    }
                }
            }
        }
        return (p.cones, p.hard)
    }

    // MARK: Signs

    private func plate(_ p: Painter, _ text: String, _ x: Double, _ y: Double, _ z: Double, _ width: Double, _ color: UInt32 = 0x135a4b, _ yaw: Double = 10) {
        guard let slice = signs?.slice(text) else { return }
        p.signs.append(Sign(x: Float(x), y: Float(y), z: Float(z), width: Float(width), color: color, slice: UInt32(slice), yaw: Float(yaw)))
    }

    // MARK: Space

    private func blocked(_ x: Double, _ z: Double) -> Bool { tables.blocked(x, z, 0, minute) }
    private func open(_ x: Double, _ z: Double) -> Bool { !blocked(x, z) && !venue.solid(x, z, 0) }
    private func indoors(_ x: Double, _ z: Double) -> Bool { floors.contains { $0.inside(x, z) } }
    private func file(_ b: Body) { positions.insert(CellGrid<Body>.key(b.x, b.z), b) }
    private func unfile(_ b: Body) { positions.remove(CellGrid<Body>.key(b.x, b.z), b) }
    private func distance(_ x: Double, _ z: Double) -> Double { anchor.map { hypot2(x - $0.x, z - $0.z) } ?? .infinity }

    private func overlaps(_ a: Double, _ c: Double, _ gear: Gear, _ angle: Double, walking: Bool = false, from: Body? = nil) -> Bool {
        let gap = walking ? -0.095 : packing > 1 ? -0.035 : 0.055
        return positions.around(a, c, 1.2) { o in
            let dx = o.x - a, dz = o.z - c, d2 = dx * dx + dz * dz
            if d2 > 1.44 { return false }
            if let from, d2 > (o.x - from.x) * (o.x - from.x) + (o.z - from.z) * (o.z - from.z) { return false }
            if d2 < 0.16 { return true }
            let d = d2.squareRoot(), u = dx / d, v = dz / d
            return d < gear.reach(angle, u, v) + o.gear.reach(o.angle, -u, -v) + gap
        }
    }

    // How tightly people stand around the player.
    func crowding(_ x: Double, _ y: Double, _ z: Double) -> Double {
        if y < -1 { return 0 }
        var sum = 0.0
        for p in attendants where p.visible && abs(p.y - y) < 1 && abs(p.x - x) < 1.7 {
            sum += max(0, 1 - hypot2(p.x - x, p.z - z) / 1.6)
        }
        if y > 1 { return sum + flow.crowding(x, z, y) }
        _ = positions.around(x, z, 1.6) { o in
            let h = hypot2(o.x - x, o.z - z), d = h == 0 ? 0.001 : h
            sum += max(0, 1 - d / (1.35 + o.gear.reach(o.angle, (x - o.x) / d, (z - o.z) / d)))
            return false
        }
        return sum
    }

    // MARK: Table queues

    private func occupied(_ x: Double, _ z: Double) -> Bool {
        let i = whole(x), j = whole(z)
        for a in i - 1...i + 1 {
            for b in j - 1...j + 1 where taken[Tile(x: a, z: b)]?.contains(where: { ($0.x - x) * ($0.x - x) + ($0.z - z) * ($0.z - z) < 0.4 }) ?? false { return true }
        }
        return false
    }

    private func add(_ l: QueueLine) {
        lines.append(l)
        for s in l.slots { taken[Tile(x: whole(s.x), z: whole(s.z)), default: []].append(s) }
    }

    private func line(_ b: Booth, _ count: Int, _ seconds: Double, _ index: Int) -> Int {
        let sign: Double = index != 0 ? 1 : -1, dx = b.dx, dz = b.dz, seed = b.seed, label = b.label(index)
        let held = past.live ? ([label] + (0..<4).map { label + "\($0)" }).reduce(0) { $0 + (past.lines[$1]?.members.count ?? 0) } : 0
        let size = max(count, held), split = b.wall && size >= 18
        let besideX = b.x - dz * 1.8 * sign, besideZ = b.z + dx * 1.8 * sign
        let corner = b.end && !tables.at(besideX, besideZ).contains { hypot2($0.x - besideX, $0.z - besideZ) < 0.4 }
        let turn: Double = seed % 2 != 0 ? 1 : -1
        var distance = 0.44, slots: [Slot] = []
        func extend(_ limit: Int) {
            while slots.count < limit {
                let i = slots.count, offset = 0.92 + 0.16 * noise(seed + i), bent = corner && distance > 2.1
                let f = bent ? offset + turn * (distance - 2.1) : offset, along = (bent ? 2.1 + 0.16 * noise(seed + i) : distance) * sign
                let a = b.x + dx * f - dz * along, c = b.z + dz * f + dx * along
                if !open(a, c) || occupied(a, c) { break }
                slots.append(Slot(x: a, z: c, angle: i == 0 ? atan2(-dx, -dz) : bent ? atan2(-turn * dx, -turn * dz) : atan2(dz * sign, -dx * sign)))
                distance += 0.68 + 0.16 * noise(seed - i)
            }
        }
        extend(split ? 6 : size)
        let outside = split ? overflow(b, size - slots.count, floors) { open($0, $1) && venue.onGround($0, $1) && !occupied($0, $1) } : nil
        if split && outside == nil { extend(size) }
        if slots.isEmpty { return 0 }
        let inner = QueueLine(id: label, slots: slots, seed: seed, seconds: seconds, want: count)
        inner.space = b.ids[index]
        inner.marker = outside != nil ? ("列途中", 2.08, 0.95) : slots.count >= 4 ? ("最後尾", 2.08, 0.89) : nil
        add(inner)
        guard let (rows, g) = outside else { return slots.count }
        let gate = (out: Waypoint(x: g.x - dx * 1.3, z: g.z - dz * 1.3), inside: Waypoint(x: g.x + dx * 1.6, z: g.z + dz * 1.6))
        inner.gate = gate
        let tail = rows[rows.count - 1].count - 1
        for j in 0..<4 {
            let lane = rows.compactMap { j < $0.count ? $0[j] : nil }
            if lane.isEmpty { continue }
            let l = QueueLine(id: label + "\(j)", slots: lane, seed: seed + j * 137, seconds: seconds * 4, want: Int((Double(count - slots.count - j) / 4).rounded(.up)))
            l.gate = gate
            l.outdoor = b
            l.side = index
            if j == tail && lane.count == rows.count { l.marker = (label + " 最後尾", 2.35, 2.1) }
            inner.outer.append(l)
            add(l)
        }
        return slots.count
    }

    private func furnish(_ b: Booth) -> Int {
        let p = fixed, dx = b.dx, dz = b.dz, seed = b.seed, focus = b === selected
        func part(_ f: Double, _ s: Double, _ y: Double, _ w: Double, _ h: Double, _ d: Double, _ color: UInt32) {
            p.box(b.x + dx * f - dz * s, y, b.z + dz * f + dx * s, dx != 0 ? d : w, h, dx != 0 ? w : d, color)
        }
        let shops = [0, 1].map { i -> (sold: Bool, packed: Bool) in
            if focus && side == i && example > 0 { return (false, false) }
            let c = closing(b, i, counts)
            return (minute >= c.sold, minute >= c.pack)
        }
        let near = distance(b.x, b.z), yaw = atan2(dx, dz)
        b.packed = shops.allSatisfy(\.packed)
        part(0, 0, 0.675, 1.8, 0.05, 0.45, 0xe0c9a6)
        if !b.packed {
            part(0.215, 0, 0.416, 1.78, 0.57, 0.04, Palette.covers[seed % 5])
            if near < 19 {
                part(0, 0, 0.707, 1.78, 0.016, 0.45, Palette.covers[seed % 5])
                part(0.239, 0, 0.205, 1.78, 0.031, 0.012, 0xf2ede9)
                part(-0.24, 0, 0.158, 0.49, 0.31, 0.37, 0xb68a61)
                part(-0.24, 0, 0.315, 0.082, 0.009, 0.37, 0xe3c59a)
            }
        }
        for side in [-1.0, 1] {
            let (sold, packed) = shops[side > 0 ? 1 : 0]
            part(0, 0.73 * side, 0.325, 0.055, 0.65, 0.39, 0x66666a)
            if packed { part(0, 0.44 * side, 0.73, 0.43, 0.06, 0.43, 0x466487) }
            else if !venue.solid(b.x - dx * 0.8 - dz * 0.44 * side, b.z - dz * 0.8 + dx * 0.44 * side, 0) {
                part(-0.72, 0.44 * side, 0.44, 0.43, 0.06, 0.43, 0x466487)
                part(-0.93, 0.44 * side, 0.68, 0.43, 0.39, 0.055, 0x466487)
                for leg in [-1.0, 1] { part(-0.72, 0.44 * side + 0.18 * leg, 0.22, 0.03, 0.44, 0.36, 0x636769) }
            }
            if packed { continue }
            let u = side * 0.44
            if near < 14 || focus {
                part(0.217, u, 0.794, 0.31, 0.145, 0.026, 0xfffbef)
                let price = ["¥500", "¥700", "¥800", "¥1000"][(seed + (side > 0 ? 1 : 0)) % 4]
                plate(p, sold ? "完売" : price, b.x + dx * 0.234 - dz * u, 0.797, b.z + dz * 0.234 + dx * u, 0.3, sold ? Self.red : 0x28384d, yaw)
            }
            for i in 0..<(sold ? 1 : 2) {
                let a = side * (0.26 + Double(i) * 0.34), h = sold ? 0.016 : 0.043 + 0.134 * noise(seed + Int(side) + i * 7)
                let color = Palette.covers[(seed + i + (side > 0 ? 2 : 4)) % 5]
                part(-0.015, a, 0.72 + h / 2, 0.23, h, 0.31, near < 20 ? 0xf5eddb : color)
                if near >= 20 { continue }
                part(-0.015, a, 0.725 + h, 0.236, 0.009, 0.315, color)
                part(-0.015, a + 0.109, 0.72 + h / 2, 0.019, h, 0.314, color)
                let art = whole(noise(seed * 41 + Int(side) * 17 + i) * 24)
                p.printArt(art, b.x - dx * 0.015 - dz * a, 0.732 + h, b.z - dz * 0.015 + dx * a, 0.227, yaw, flat: true)
            }
        }
        if (seed % 3 == 0 || focus) && !b.packed {
            let u = focus ? (side == 0 ? 0.62 : -0.62) : 0
            part(-0.157, u, 1.05, 0.43, 0.68, 0.041, Palette.covers[(seed + 1) % 5])
            if near < 21 {
                part(-0.132, u, 1.083, 0.38, 0.55, 0.012, 0xfff4e8)
                let art = whole(noise(seed * 41 + (focus && side == 1 ? 17 : -17)) * 24)
                p.printArt(art, b.x - dx * 0.118 - dz * u, 1.084, b.z - dz * 0.118 + dx * u, 0.365, yaw)
                plate(p, "新刊", b.x - dx * 0.116 - dz * u, 1.344, b.z - dz * 0.116 + dx * u, 0.225, 0x98373d, yaw)
            }
        }
        if minute >= 450 && b.occupied {
            for sign in [-1, 1] {
                let s = Double(sign), a = b.x - dx * 0.7 - dz * 0.44 * s, c = b.z - dz * 0.7 + dx * 0.44 * s, id = seed * 3 + sign
                if !shops[sign > 0 ? 1 : 0].packed && (noise(id) < 0.85 || focus) && !venue.solid(a, c, 0) {
                    p.person(a, 0, c, atan2(dx, dz), id, 0, .sit, detail: near < 12, time: 0, gear: Gear(id, winter: winter))
                }
            }
        }
        if (focus || seed % 11 == 0) && !b.packed {
            let u = focus ? (side == 0 ? 0.63 : -0.63) : 0.59
            part(-0.142, u, 1.174, 0.021, 0.94, 0.021, 0x535869)
            let label = b.block + " " + String(format: "%02d", b.number) + (focus ? (side == 0 ? "a" : "b") : "")
            plate(p, label, b.x - dx * 0.12 - dz * u, 1.65, b.z - dz * 0.12 + dx * u, 0.52, focus ? 0x0f62fe : 0x272b39, yaw)
        }
        if minute < 630 || minute >= 960 || !b.occupied { return 0 }
        var queued = 0
        for index in [0, 1] {
            let chosen = focus && side == index
            let d = demand(b, minute, example: chosen ? example : 0, side: index, counts: counts, pressure: pressure)
            if d.count > 0 && (chosen || d.interest != nil || b.wall || d.count > 1) { queued += line(b, d.count, d.seconds, index) }
        }
        return queued
    }

    private func staff(_ l: QueueLine) {
        let earlier = past.live ? past.lines[l.id] : nil
        let known = past.live && hypot2(l.slots[0].x - past.anchor.x, l.slots[0].z - past.anchor.z) < 66
        if let earlier { l.members = earlier.members }
        else if !known {
            l.members = l.slots.enumerated().map { i, s in
                Member(Body(s.x, s.z, Gear(l.seed + i, winter: winter, load: haul(minute)), s.angle), seed: l.seed + i, phase: 0)
            }
        }
        l.due = earlier?.due ?? minute + l.seconds / 60 * noise(l.seed + 3)
        for m in l.members { file(m.body) }
    }

    private func settle(_ l: QueueLine) {
        while l.members.count > l.slots.count {
            let m = l.members.removeLast()
            if let gate = l.gate, let lane = l.outer.min(by: { $0.members.count < $1.members.count }), lane.members.count < lane.slots.count {
                m.via = walk(m.body.point, gate.inside) + [gate.out]
                lane.members.append(m)
            } else { release(m, l) }
        }
    }

    private func walk(_ from: Waypoint, _ to: Waypoint) -> [Waypoint] {
        simulation.nav.segment(from, to) ? [to] : simulation.nav.path(from, to) ?? [to]
    }

    // A person who leaves a queue walks on through the hall, or away from the building when it was outside.
    private func release(_ head: Member, _ l: QueueLine) {
        let outdoors = l.outdoor != nil
        let m = Pedestrian(head.body, dx: 1, dz: 0, seed: head.seed, walking: true, anyFloor: !outdoors)
        m.angle = head.body.angle
        m.phase = head.phase
        m.leaving = outdoors || noise(Double(head.seed) + minute) < 0.3
        if outdoors {
            let angle = l.slots[0].angle
            m.path = [Waypoint(x: head.body.x - 30 * sin(angle), z: head.body.z - 30 * cos(angle))]
        }
        moving.append(m)
    }

    private func recruit(_ l: QueueLine) {
        let slot = l.slots[l.members.count]
        if let gate = l.gate, let lane = l.outer.filter({ !$0.members.isEmpty && $0.members[0].via.isEmpty }).max(by: { $0.members.count < $1.members.count }) {
            let m = lane.members.removeFirst()
            m.via = [gate.out, gate.inside] + walk(gate.inside, Waypoint(x: slot.x, z: slot.z))
            l.members.append(m)
            return
        }
        let outdoors = l.outdoor != nil, source = outdoors ? l.gate!.inside : Waypoint(x: slot.x, z: slot.z)
        var closest = outdoors ? 100.0 : 49, best: (list: Int, at: Int)?
        for list in -1..<distant.count {
            for (i, m) in (list < 0 ? moving : distant[list].people).enumerated() {
                if m.path != nil || m.leaving || m.hidden { continue }
                let a = m.body.x - source.x, c = m.body.z - source.z, d = a * a + c * c
                if d < closest && simulation.nav.segment(m.body.point, source) { closest = d; best = (list, i) }
            }
        }
        if best == nil && !outdoors { return }
        let member: Member
        var route: [Waypoint] = []
        if let best {
            let m = best.list < 0 ? moving.remove(at: best.at) : distant[best.list].people.remove(at: best.at)
            member = Member(m.body, seed: m.seed, phase: m.phase)
        } else {
            let seed = l.seed + whole(minute * 60)
            route = simulation.nav.exit(source, seed, entering: true)?.reversed() ?? []
            while route.count > 1 && distance(route[1].x, route[1].z) > 68 { route.removeFirst() }
            let start = route.isEmpty ? source : route.removeFirst()
            member = Member(Body(start.x, start.z, Gear(seed, winter: winter, load: haul(minute)), slot.angle), seed: seed, phase: 0)
            file(member.body)
        }
        if outdoors, let gate = l.gate {
            // Out through the shutter, round the front of the line and along its open side to the tail.
            let out = gate.out, d = hypot2(out.x - gate.inside.x, out.z - gate.inside.z), u = (out.x - gate.inside.x) / d, v = (out.z - gate.inside.z) / d
            let x = out.x + 1.3 * sin(slot.angle), z = out.z + 1.3 * cos(slot.angle), depth = (slot.x - out.x) * u + (slot.z - out.z) * v
            let round = [Waypoint(x: x, z: z), Waypoint(x: x + u * 4.2, z: z + v * 4.2), Waypoint(x: slot.x + u * (4.2 - depth), z: slot.z + v * (4.2 - depth))]
            member.via = route + [gate.inside, out] + round.filter { venue.open($0.x, $0.z, 0) }
        }
        l.members.append(member)
    }

    private func turnTo(_ b: Body, _ angle: Double, _ dt: Double) { b.angle += turned(b.angle, angle) * min(1, 7 * dt) }

    private func work(_ l: QueueLine, _ dt: Double) {
        let queue = simulation.queue(l.space), want = minute >= 960 ? 0 : min(l.slots.count, queue?.ahead ?? l.want)
        if minute >= 960 || queue != nil && l.members.count > want {
            while l.members.count > want { release(l.members.removeFirst(), l) }
        } else if l.outdoor == nil && minute >= l.due {
            if !l.members.isEmpty { release(l.members.removeFirst(), l) }
            l.due = minute + l.seconds / 60
        }
        l.rest -= dt
        if queue == nil && l.members.count < want && l.rest <= 0 { recruit(l); l.rest = 1.2 / min(4, speed) }
        for (i, m) in l.members.enumerated() {
            let slot = l.slots[min(i, l.slots.count - 1)], b = m.body, to = m.via.first ?? Waypoint(x: slot.x, z: slot.z)
            let dx = to.x - b.x, dz = to.z - b.z, d = hypot2(dx, dz)
            if !m.via.isEmpty && d < 0.25 { m.via.removeFirst(); continue }
            m.walking = d > 0.04
            if !m.walking { turnTo(b, slot.angle, dt); continue }
            let step = min(d, dt * 1.15)
            unfile(b)
            b.x += dx / d * step
            b.z += dz / d * step
            m.phase += step * 7.5
            file(b)
            turnTo(b, d > 0.5 ? atan2(dx, dz) : slot.angle, dt)
        }
    }

    // MARK: Aisles

    // Someone arriving along the concourse takes the place of the next person due through that door.
    private func arrive(_ p: Walker) {
        if p.y > 0.1 || distance(p.x, p.z) > 66 { return }
        for list in [moving] + distant.map(\.people) {
            for m in list where m.hidden {
                let goal = m.body.point, route = m.route ?? simulation.nav.exit(goal, m.seed, entering: true) ?? []
                m.route = route
                guard route.count > 1 else { continue }
                let door = route[route.count - 2]
                if hypot2(door.x - p.x, door.z - p.z) > 7 { continue }
                m.path = route.dropLast(2).reversed() + [goal]
                m.hidden = false
                m.at = 0
                m.delay = 0
                m.seed = p.seed
                m.angle = p.angle
                (m.body.x, m.body.z, m.body.gear, m.body.angle) = (p.x, p.z, p.gear, p.angle)
                file(m.body)
                return
            }
        }
    }

    // Returns false when the person carries on walking the aisles instead.
    private func commute(_ m: Pedestrian, _ dt: Double) -> Bool {
        let b = m.body, nav = simulation.nav
        m.walking = false
        if m.hidden {
            m.delay -= dt
            if m.delay > 0 { return true }
            let goal = b.point
            m.hidden = false
            m.delay = 0
            if let route = nav.exit(goal, m.seed, entering: true) {
                var path: [Waypoint] = route.reversed() + [goal]
                while path.count > 2 && distance(path[1].x, path[1].z) > 68 { path.removeFirst() }
                (b.x, b.z) = (path[0].x, path[0].z)
                m.path = path
                m.at = 1
            }
            file(b)
            if m.path == nil { return true }
        }
        if m.path == nil {
            m.delay -= dt
            if m.delay > 0 { return false }
            m.path = nav.exit(b.point, m.seed)
            m.at = 0
            m.delay = 0
            if m.path == nil { m.delay = 2; return false }
        }
        let path = m.path!, to = path[m.at], dx = to.x - b.x, dz = to.z - b.z, d = hypot2(dx, dz)
        let last = m.at == path.count - 1, next = last ? nil : path[m.at + 1]
        if d < (last && m.leaving ? 0.6 : m.careful ? 0.12 : 0.3) || next.map({ !m.careful && d < 1.8 && nav.segment(b.point, $0) }) ?? false {
            if !last { m.at += 1 }
            else if m.leaving { m.gone = true; flow.join(b.x, b.z, m.seed, b.gear) }
            else {
                m.path = nil
                m.delay = 0
                m.wait = 0
                m.heading = b.angle
            }
            return true
        }
        let heading = atan2(dx, dz), step = min(d, dt * m.speed * 1.1 / (1 + b.gear.padding)), squeeze = m.delay > 0.5
        for turn in [0, 0.6, -0.6, 1.2, -1.2] {
            let yaw = heading + turn * m.passing, far = step * (squeeze ? 0.7 : turn != 0 ? 0.8 : 1), a = b.x + sin(yaw) * far, c = b.z + cos(yaw) * far
            if !open(a, c) || !squeeze && overlaps(a, c, b.gear, yaw, walking: true, from: b) { continue }
            unfile(b)
            b.x = a
            b.z = c
            file(b)
            turnTo(b, yaw, dt)
            m.angle = b.angle
            m.phase += far * 7.5
            m.walking = true
            m.delay = turn != 0 || squeeze ? m.delay + dt * 0.25 : max(0, m.delay - dt)
            break
        }
        if !m.walking { m.delay += dt }
        m.stuck = m.walking ? 0 : m.stuck + dt
        if m.stuck < 3 { return true }
        m.stuck = 0
        m.delay = 0
        m.careful = true
        m.tries += 1
        let inside = indoors(b.x, b.z)
        if m.leaving && (m.tries > 8 || last && !inside) { m.gone = true }
        else if m.leaving && inside { m.path = nil; m.delay = 1.5 }
        else if inside { m.path = nil; m.wait = 0 }
        else { m.at = min(m.at + 1, path.count - 1) }
        return true
    }

    private func populate(_ near: [Booth], _ queued: Int) {
        let (ax, ay, az) = (anchor!.x, anchor!.y, anchor!.z), earlier = past, spread = 300 / speed - 2
        lines.forEach(staff)
        lines.forEach(settle)
        if earlier.live {
            let kept = Set(lines.map(\.id))
            for l in earlier.order where !kept.contains(l.id) {
                for m in l.members where distance(m.body.x, m.body.z) <= 66 {
                    file(m.body)
                    release(m, l)
                }
            }
        }
        let tables = near.filter(\.occupied), targets = tables.map { visitorTarget($0, minute, participants) * packing * ($0.packed ? 0.4 : 1) }
        let total = targets.reduce(0, +), scale = total > 0 ? max(0, 1 - Double(queued) / total) : 0
        let lanes = total > 0 ? plans.flatMap { $0.lanes.filter { hypot2($0.x - ax, $0.z - az) < 68 } } : []
        let outer = total > 0 ? openAisles(floors, near, ax, az, packing > 1 ? 0.69 : 0.83) : []
        turn = 0
        distant = (0..<5).map { _ in Distant() }
        for d in distant { d.painter.winter = winter }
        var kept: [SpawnKey: Pedestrian] = [:], order: [Pedestrian] = [], claimed = Set<ObjectIdentifier>(), departing: [Pedestrian] = [], everyone: [Pedestrian] = []
        func within(_ p: Waypoint) -> Bool { hypot2(p.x - ax, p.z - az) < 68 }
        for m in earlier.live ? earlier.people : [] where within(m.body.point) {
            if !m.hidden { file(m.body) }
            if m.leaving || m.spawn == nil { departing.append(m) } else { kept[m.spawn!] = m; order.append(m) }
        }
        var leader: Pedestrian?
        func assign(_ m: Pedestrian) {
            if hypot2(m.body.x - ax, m.body.z - az) < 22 { moving.append(m) } else { distant[turn % 5].people.append(m); turn += 1 }
            claimed.insert(ObjectIdentifier(m))
            everyone.append(m)
        }
        func key(_ id: Int, _ a: Double, _ c: Double) -> SpawnKey { SpawnKey(id: id, x: rounded(a * 100), z: rounded(c * 100)) }
        func place(_ a: Double, _ c: Double, _ dx: Double, _ dz: Double, _ id: Int, _ walk: Bool, _ inside: HallFloor?) -> Bool {
            let spawn = key(id, a, c)
            if let m = kept[spawn] { assign(m); return true }
            let gear = Gear(id, winter: winter, load: haul(minute)), dir: Double = noise(id + 43) < 0.5 ? 1 : -1
            let angle = walk ? atan2(-dz * dir, dx * dir) : atan2(-dx, -dz)
            if !open(a, c) || overlaps(a, c, gear, angle, walking: packing > 1) || !simulation.nav.reachable(Waypoint(x: a, z: c)) { return false }
            if hypot2(a - ax, c - az) < 0.49 && abs(ay) < 1 { return false }
            let arriving = earlier.live && hypot2(a - earlier.anchor.x, c - earlier.anchor.z) < 66
            let ahead = walk && !arriving ? leader.flatMap { hypot2($0.body.x - a, $0.body.z - c) < 1.65 && noise(id + 87) < 0.35 ? $0 : nil } : nil
            let m = Pedestrian(Body(a, c, gear, angle), dx: dx, dz: dz, seed: id, walking: walk, inside: inside, leader: ahead)
            m.spawn = spawn
            m.home = Waypoint(x: a, z: c)
            if arriving {
                m.hidden = true
                m.delay = noise(id + 59) * spread
            } else {
                file(m.body)
                if walk { leader = ahead != nil ? nil : m }
            }
            assign(m)
            return true
        }

        var cumulative = 0.0, placed = 0
        for (i, b) in tables.enumerated() {
            cumulative += targets[i] * scale
            let goal = rounded(cumulative)
            if placed >= goal { continue }
            var options: [(Double, Double, Int, Bool)] = [], known: [(Double, Double, Int, Bool)] = []
            for k in 0..<32 {
                let id = b.seed * 31 + k, walk = k % 2 == 0
                let front = walk ? 1.34 + noise(id) * 0.99 : 0.76 + noise(id) * 0.42, side = (noise(id + 17) - 0.5) * 1.88
                let a = b.x + b.dx * front - b.dz * side, c = b.z + b.dz * front + b.dx * side
                if kept[key(id, a, c)] != nil { known.append((a, c, id, walk)) } else { options.append((a, c, id, walk)) }
            }
            for (a, c, id, walk) in known.reversed() + options {
                if placed >= goal { break }
                if place(a, c, b.dx, b.dz, id, walk, nil) { placed += 1 }
            }
        }
        let busy = activityScale(minute, participants)
        for l in lanes + outer {
            let id = rounded(l.x * 100) * 100000 + rounded(l.z * 100)
            let fill = l.floor != nil ? 0.62 + 0.21 * sin(l.x * 0.25 - l.z * 0.31) : 0.84 + 0.17 * sin(l.x * 0.42 + l.z * 0.16)
            if noise(id) > busy * fill { continue }
            let a = l.x + 0.17 * (noise(id + 1) - 0.5), c = l.z + 0.17 * (noise(id + 2) - 0.5)
            if l.floor?.inside(a, c) ?? true { _ = place(a, c, l.dx, l.dz, id, true, l.floor) }
        }
        for m in order where !claimed.contains(ObjectIdentifier(m)) && !m.hidden {
            if within(m.home) { departing.append(m) } else { unfile(m.body) }
        }
        for m in departing {
            if !m.leaving {
                m.leaving = true
                m.delay = 0
                if let path = m.path, !indoors(m.body.x, m.body.z) { m.path = path.prefix(m.at).reversed(); m.at = 0 }
                if m.path?.isEmpty ?? true || indoors(m.body.x, m.body.z) { m.path = nil; m.delay = noise(m.seed + 59) * spread }
            }
            assign(m)
        }
        for m in everyone { if let l = m.leader, !claimed.contains(ObjectIdentifier(l)) { m.leader = nil } }
    }

    // MARK: Rebuilding around the player

    private static let entrances = [("Entrance Plaza", "西南 受付"), ("East Outdoor Parking", "東 受付"), ("Symbol Promenade Park", "西南 待機列"), ("Rooftop Exhibition Area", "西南 早期入場"),
                                    ("West Atrium", "西１・２"), ("East Galleria Crosswalk", "東１〜３"), ("South Concourse", "南１・２")]

    private func rebuild(_ x: Double, _ y: Double, _ z: Double) {
        var earlier = Earlier(people: moving + distant.flatMap(\.people), order: lines)
        for l in lines { earlier.lines[l.id] = l }
        if let anchor {
            earlier.anchor = Waypoint(x: anchor.x, z: anchor.z)
            earlier.live = minute - rebuilt < 6 && hypot2(anchor.x - x, anchor.z - z) < 20
        }
        rebuilt = minute
        past = earlier
        positions.removeAll()
        taken = [:]
        guests = []
        lines = []
        moving = []
        distant = []
        fixed = Painter()
        fixed.winter = winter
        signs?.begin()
        generation += 1
        anchor = (x, y, z, whole(minute / 5))
        let near = plans.flatMap { $0.booths.filter { hypot2(x - $0.x, z - $0.z) < 68 } }
        fixed.shade = 0
        var queued = 0
        if let selected, near.contains(where: { $0 === selected }) { queued += furnish(selected) }
        for b in near where b !== selected { queued += furnish(b) }
        attendants = grounds.prepare(fixed, x: x, z: z, minute: minute, participants: participants, open: { a, c, y in
            self.venue.open(a, c, y) && !self.tables.blocked(a, c, y, self.minute) && !self.flow.reserved(a, c, y)
        }, roofed: venue.roofed) { text, a, h, c, width, color, yaw in
            self.plate(self.fixed, text, a, h, c, width, color, yaw)
        }
        populate(near, queued)
        past = Earlier()
        for p in plans {
            for m in p.marks where hypot2(m.x - x, m.z - z) <= 65 {
                fixed.box(m.x, 1.32, m.z, 0.036, 2.64, 0.036, 0x555555)
                plate(fixed, m.label, m.x, 2.65, m.z, 1.65)
            }
        }
        fixed.shade = 255
        for (name, label) in Self.entrances {
            guard let s = venue.stops.first(where: { $0.name == name }), hypot2(s.x - x, s.z - z) <= 55 else { continue }
            let u = s.x - 7 * sin(s.yaw) + 3.6, v = s.z - 7 * cos(s.yaw)
            fixed.box(u, s.y + 1.25, v, 0.06, 2.5, 0.06, 0x444444)
            var text = label
            if minute >= 720 {
                if name == "East Outdoor Parking" { text = "東７・８ ←" }
                if name == "Rooftop Exhibition Area" { text = minute < grounds.photoClose ? "コスプレエリア" : "西４ 南３・４" }
            }
            plate(fixed, text, u, s.y + 2.65, v, 2.25, Self.blue)
        }
        for i in parks.indices {
            let p = parks[i]
            parks[i].showsTail = p.line.rules.near(x, z)
            if !parks[i].showsTail { continue }
            fixed.cones += p.cones
            fixed.hard += p.bars
            for c in p.line.cohorts {
                guard let name = c.name else { continue }
                let m = p.line.mark(c, c.seats[0] - 1.6, 3.2)
                if hypot2(m.x - x, m.z - z) < 60 { plate(fixed, name, m.x, m.y + 1.55, m.z, 0.9, 0x8a6d1c) }
            }
        }
        if !waiting && selected == nil && minute < entry + 15 {
            plate(fixed, "入場開始", origin.x - sin(origin.yaw) * 6, origin.y + 3, origin.z - cos(origin.yaw) * 6, 3.4, Self.blue)
        }
    }

    // MARK: Each step

    // Advances the event by the time since the last step and draws what the player can see. `zoom` is 1 for a normal lens.
    func step(_ elapsed: Double, x: Double, y: Double, z: Double, zoom: Double, time: Double) {
        let dt = min(0.16, elapsed)
        guests.forEach(unfile)
        guests = []
        func traffic(_ a: Double, _ c: Double, _ gear: Gear, _ angle: Double) -> Bool { hypot2(a - x, c - z) < 20 && overlaps(a, c, gear, angle) }
        if !waiting { simulation.tick(minute, min(0.35, elapsed), traffic: traffic) }
        roads.tick(dt, x: x, y: y, z: z, walkers: flow.people)
        flow.tick(minute, dt, view: Waypoint(x: x, z: z), traffic: traffic, others: simulation.people.filter { $0.y > 0.01 }, arrive: arrive, roads: roads)
        for p in parks { Self.advance(p, minute, dt) }
        minute = min(waiting ? entry : grounds.close, minute + elapsed * speed / 60)
        if waiting && minute >= entry { waiting = false; anchor = nil }
        if anchor.map({ hypot2($0.x - x, $0.z - z) > 7 || abs($0.y - y) > 2 || $0.slot != whole(minute / 5) }) ?? true { rebuild(x, y, z) }
        if let last {
            let travel = hypot2(x - last.x, z - last.z)
            if travel > 0.001 && travel < 1 { forward = ((x - last.x) / travel, (z - last.z) / travel) }
        }
        last = (x, z)
        draw(dt, x, y, z, zoom, time)
    }

    private func draw(_ dt: Double, _ x: Double, _ y: Double, _ z: Double, _ zoom: Double, _ time: Double) {
        let p = live
        p.reset()
        roads.draw(p, x: x, y: y, z: z)
        func shade(_ a: Double, _ h: Double, _ c: Double) { p.shade = venue.roofed(a, h, c) ? 0 : 255 }
        func visitor(_ a0: Double, _ c0: Double, _ angle: Double, _ id: Int, _ phase: Double, _ pose: Painter.Pose, _ h: Double, _ gear: Gear) {
            if let b = selected, abs(y) < 1, abs(h) < 1, hypot2(x - b.x, z - b.z) < 1.85 {
                let f = (a0 - b.x) * b.dx + (c0 - b.z) * b.dz
                let u = (c0 - b.z) * b.dx - (a0 - b.x) * b.dz - (side == 0 ? -0.44 : 0.44)
                if f > 0.18 && f < 1.79 && abs(u) < 0.51 { return }
            }
            var a = a0, c = c0
            let dist = hypot2(a - x, c - z), room = dist < 1 ? 0.22 + gear.reach(angle, (x - a) / (dist == 0 ? 1 : dist), (z - c) / (dist == 0 ? 1 : dist)) : 0.46
            if abs(y - h) < 1 && dist < room {
                let along = (a - x) * forward.x + (c - z) * forward.z, side: Double = (a - x) * forward.z - (c - z) * forward.x < 0 ? -1 : 1
                let offset = max(0, room * room - along * along).squareRoot() * side
                for shift in [offset, -offset] {
                    let px = x + forward.x * along + forward.z * shift, pz = z + forward.z * along - forward.x * shift
                    if !tables.blocked(px, pz, h, minute) && !venue.solid(px, pz, h) { a = px; c = pz; break }
                }
            }
            shade(a, h, c)
            p.person(a, h, c, angle, id, phase, pose, detail: hypot2(a - x, c - z) < 12 * zoom, time: time, gear: gear)
        }
        // Further than this, people are drawn with fewer faces.
        let furthest = 70 * zoom
        for i in attendants.indices {
            attendants[i].advance(minute, speed, p.winter)
            let a = attendants[i]
            guard a.visible else { continue }
            let angle = a.angle + 0.08 * sin(time * 0.76 + Double(a.seed))
            visitor(a.x, a.z, angle, a.seed, a.phase, a.walking ? .walk : .stand, a.y, a.gear)
        }
        for park in parks where park.line.rules.near(x, z) {
            let line = park.line, name = park.flow
            line.each { m in
                let d = hypot2(m.x - x, m.z - z), rest = line.resting(m, minute)
                if d < 16 {
                    let gear = m.gear ?? Gear(m.seed, winter: winter, load: 0)
                    m.gear = gear
                    visitor(m.x, m.z, m.angle, m.seed, m.phase, m.walking ? .walk : rest ? .ground : .stand, m.y, gear)
                } else if m.walking && d < 55 {
                    let gear = m.gear ?? Gear(m.seed, winter: winter, load: 0)
                    m.gear = gear
                    shade(m.x, m.y, m.z)
                    p.person(m.x, m.y, m.z, m.angle, m.seed, m.phase, .walk, detail: false, time: time, gear: gear)
                } else {
                    let look = m.look ?? Look(m.seed, winter: winter)
                    m.look = look
                    shade(m.x, m.y, m.z)
                    p.figure(m.x, m.y, m.z, m.angle, look, ground: rest, furthest: d > furthest)
                }
            }
            for s in line.staff(minute) {
                let d = hypot2(s.x - x, s.z - z)
                if d < 16 { visitor(s.x, s.z, s.angle, s.seed, 0, .stand, s.y, .steward(s.seed, winter: winter)) }
                else {
                    shade(s.x, s.y, s.z)
                    p.figure(s.x, s.y, s.z, s.angle, .steward(s.seed, winter: winter), ground: false, furthest: d > furthest)
                }
            }
            for w in flow.people where w.lane.flow == name && !w.gone {
                let d = hypot2(w.x - x, w.z - z)
                if d <= 68 { continue }
                let look = w.look ?? Look(w.seed, winter: winter)
                w.look = look
                shade(w.x, w.y, w.z)
                p.figure(w.x, w.y, w.z, w.angle, look, ground: false, furthest: d > furthest)
            }
            if park.showsTail, let end = line.rear(), hypot2(end.x - x, end.z - z) < 120 {
                plate(p, park.label, end.x, end.y + 2.35, end.z, park.label.count > 3 ? 2.1 : 0.95, Self.red)
            }
        }
        for v in simulation.people where hypot2(v.x - x, v.z - z) <= 68 {
            if v.y > 0.01 {
                shade(v.x, v.y, v.z)
                p.person(v.x, v.y, v.z, v.angle, v.seed, v.phase, v.moving ? .walk : .stand, detail: hypot2(v.x - x, v.z - z) < 12, time: time, gear: v.gear)
                continue
            }
            let b = Body(v.x, v.z, v.gear, v.angle)
            file(b)
            guests.append(b)
            visitor(v.x, v.z, v.angle, v.seed, v.phase, v.moving ? .walk : .stand, 0, v.gear)
        }
        for w in flow.people where !w.gone {
            let range = hypot2(w.x - x, w.z - z)
            if range > 68 {
                if range < 315 && w.lane.trail != nil {
                    let look = w.look ?? Look(w.seed, winter: winter)
                    w.look = look
                    shade(w.x, w.y, w.z)
                    p.figure(w.x, w.y, w.z, w.angle, look, ground: false, furthest: range > furthest)
                }
                continue
            }
            if w.y < 0.1 {
                let b = Body(w.x, w.z, w.gear, w.angle)
                file(b)
                guests.append(b)
            }
            visitor(w.x, w.z, w.angle, w.seed, w.phase, w.moving ? .walk : .stand, w.y, w.gear)
        }
        for l in lines {
            work(l, dt)
            for m in l.members { visitor(m.body.x, m.body.z, m.body.angle, m.seed, m.phase, m.walking ? .walk : .stand, 0, m.body.gear) }
            guard let marker = l.marker else { continue }
            let guest = simulation.queue(l.space)?.members.last, tail = l.members.last?.body
            if let at = guest.map({ ($0.x, $0.z) }) ?? tail.map({ ($0.x, $0.z) }) {
                plate(p, marker.text, at.0, marker.y - 0.02 + 0.02 * sin(time), at.1, marker.width, Self.red)
            }
        }
        if tracking, let v = tracked, !v.gone, hypot2(v.x - x, v.z - z) < 68 { plate(p, "V\(v.seed - 799999)", v.x, v.y + 2.2, v.z, 0.82, 0x006c67) }

        let around = Waypoint(x: anchor!.x, z: anchor!.z)
        func clear(_ m: Pedestrian, _ a: Double, _ c: Double, _ yaw: Double) -> Bool {
            if abs(y) < 1 && hypot2(a - x, c - z) < 0.49 { return false }
            if blocked(a, c) || overlaps(a, c, m.body.gear, yaw, walking: true, from: m.body) { return false }
            return (m.inside?.inside(a, c) ?? (!m.anyFloor || indoors(a, c))) && !venue.solid(a, c, 0)
        }
        func table(_ a: Double, _ c: Double) -> Booth? { tables.at(a, c).first { hypot2($0.x - a, $0.z - c) < 1.55 && $0.occupied } }
        func advance(_ m: Pedestrian, _ delta: Double) {
            if m.path != nil || m.leaving || m.hidden, commute(m, delta) { return }
            unfile(m.body)
            m.advance(delta, anchor: around, table: table, clear: clear)
            file(m.body)
        }
        for m in moving {
            advance(m, dt)
            if m.hidden || m.gone { continue }
            visitor(m.body.x, m.body.z, m.angle, m.seed, m.phase, m.walking ? .walk : .stand, 0, m.body.gear)
        }
        func gone(_ m: Pedestrian) -> Bool { if m.gone { unfile(m.body) }; return m.gone }
        moving.removeAll(where: gone)
        turn = (turn + 1) % 5
        for i in distant.indices {
            distant[i].elapsed += dt
            if !distant[i].ready || i == turn {
                let elapsed = distant[i].elapsed, batch = distant[i].painter
                batch.reset()
                for m in distant[i].people {
                    advance(m, elapsed)
                    if m.hidden || m.gone { continue }
                    batch.shade = indoors(m.body.x, m.body.z) ? 0 : 255
                    // Bags and legs cannot be made out from here, so one mesh is enough.
                    if hypot2(m.body.x - x, m.body.z - z) > 32 * zoom {
                        batch.figure(m.body.x, 0, m.body.z, m.angle, Look(m.seed, winter: winter), ground: false, furthest: false)
                        continue
                    }
                    batch.person(m.body.x, 0, m.body.z, m.angle, m.seed, m.phase, m.walking ? .walk : .stand, detail: false, time: time, gear: m.body.gear)
                }
                distant[i].people.removeAll(where: gone)
                distant[i].elapsed = 0
                distant[i].ready = true
            }
            p.far += distant[i].painter.far
            p.figures[0] += distant[i].painter.figures[0]
        }
    }

    // MARK: The event panel

    private func placed(_ t: EventTable) -> Booth? {
        plans.first { $0.hall == t.floor.hall }!.booths.first { $0.occupied && $0.block == t.block && $0.number == t.number }
    }

    var watchable: Bool { !waiting && minute < 960 && !simulation.people.isEmpty }

    private var choices: [Visitor] {
        let (x, z) = anchor.map { ($0.x, $0.z) } ?? (0, 0)
        return simulation.people.filter { $0.target != nil && ($0.state == .walking || $0.state == .queued) }
            .map { ($0, hypot2($0.x - x, $0.z - z)) }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    private func crossing(_ list: [Visitor]) -> Visitor? { list.first { $0.y > 0 } ?? list.first { $0.home.hall.isEast != $0.target!.booth.hall.isEast } }

    func visitorReport() -> EventReport.Visitor? {
        if !watchable { return nil }
        let list = choices, stats = simulation.stats
        if tracked?.gone ?? false { tracked = nil }
        tracked = tracked ?? list.first
        var text = "\(stats.transfers) hall changes · \(stats.crossings) bridge trips · \(stats.served) visits completed" + (stats.missed > 0 ? " · \(stats.missed) missed a sell-out" : "")
        guard let v = tracked, let target = v.target else { return nil }
        let state: String
        switch v.state {
        case .queued: state = "In line · \(v.rank) ahead"
        case .walking: state = v.y > 0 ? "Via bridge" : "Walking"
        case .leaving: state = "Heading out"
        default: state = "Choosing next circle"
        }
        let b = target.booth, bags = [v.gear.left, v.gear.right].compactMap { $0 }
        text += "\nVisitor \(v.seed - 799999) · \(b.zone >= 0 ? floors[b.zone].name : b.hall.rawValue) \(b.label(target.side)) · \(state)"
        text += "\n\(bags.count) shopping \(bags.count == 1 ? "bag" : "bags")" + (bags.contains(where: \.wide) ? " · Wide" : "") + (v.gear.backpack > 0 ? " · Backpack" : "")
        return .init(summary: text, canAdvance: list.count > 1, crossing: crossing(list) != nil)
    }

    func nextVisitor() {
        let list = choices
        if list.isEmpty { return }
        tracked = list[((tracked.flatMap { t in list.firstIndex { $0 === t } } ?? -1) + 1) % list.count]
        tracking = false
    }

    func locateVisitor(crossing: Bool) -> EventPlace? {
        if crossing { tracked = self.crossing(choices) }
        guard let v = tracked else { return nil }
        let a = v.x - 2 * sin(v.angle), c = v.z - 2 * cos(v.angle), level = v.y == 0 || v.y == 5.6
        let free = level && venue.open(a, c, v.y) && !tables.blocked(a, c, v.y)
        tracking = true
        anchor = nil
        return EventPlace(name: "Visitor \(v.seed - 799999)", x: free ? a : v.x, y: v.y, z: free ? c : v.z, yaw: v.angle + .pi, pitch: -0.2)
    }

    func served(_ t: EventTable) -> (served: Double?, here: Bool) {
        guard let b = placed(t), b === selected, side == t.side, !waiting else { return (nil, false) }
        return (paid === b ? servedAt : nil, true)
    }

    private func outside(_ t: EventTable) -> [QueueLine] {
        guard minute < 960, !waiting, let b = placed(t), b === selected, side == t.side else { return [] }
        return lines.filter { $0.outdoor === b && $0.side == t.side }
    }
    func outdoorTail(_ t: EventTable) -> Int { outside(t).reduce(0) { $0 + $1.slots.count } }

    func viewTail(_ t: EventTable) -> EventPlace? {
        guard let tail = outside(t).first(where: { $0.marker != nil })?.slots.last, let b = placed(t) else { return nil }
        let dx = sin(tail.angle), dz = cos(tail.angle)
        for offset in [0.0, 2, -2, 3, -3] {
            let a = tail.x - 3 * dx + dz * offset, c = tail.z - 3 * dz - dx * offset
            if blocked(a, c) || !venue.open(a, c, 0) { continue }
            return EventPlace(name: b.label(t.side) + " · Outdoor Queue", x: a, y: 0, z: c, yaw: atan2(a - tail.x, c - tail.z), pitch: -0.05)
        }
        return nil
    }

    // Goes to a table, or waits in its line when the player is already there.
    func visit(_ t: EventTable, at time: Double, here: Bool, waits: Double, last: Double) -> EventPlace? {
        guard let b = placed(t) else { return nil }
        side = t.side
        selected = b
        waiting = false
        minute = time
        paid = nil
        anchor = nil
        if here {
            minute = min(last, time + waits)
            paid = time + waits > last ? nil : b
            servedAt = minute
            return nil
        }
        let target = side == 0 ? -0.44 : 0.44
        var a = b.x + b.dx * 1.33, c = b.z + b.dz * 1.33
        for offset in [target, 0, -target, 1.35, -1.35, 2, -2] {
            let u = b.x + b.dx * 1.33 - b.dz * offset, v = b.z + b.dz * 1.33 + b.dx * offset
            if open(u, v) { a = u; c = v; break }
        }
        return EventPlace(name: t.floor.name + " · " + b.block + " " + String(format: "%02d", b.number) + (side == 0 ? "a" : "b"), x: a, y: 0, z: c, yaw: atan2(a - b.x + b.dz * target, c - b.z - b.dx * target), pitch: -0.38)
    }
}

// Tables in four-metre cells, which people and the player cannot walk through.
public final class TableGrid: @unchecked Sendable {
    private struct Key: Hashable { var x, z: Int }
    private var cells: [Key: [Booth]] = [:]

    private let grounds: Grounds?

    init(_ booths: [Booth], grounds: Grounds? = nil) {
        self.grounds = grounds
        for b in booths {
            for a in [-2.0, 2] { for c in [-2.0, 2] { cells[Key(x: whole((b.x + a) / 4), z: whole((b.z + c) / 4)), default: []].append(b) } }
        }
    }

    func at(_ x: Double, _ z: Double) -> [Booth] { cells[Key(x: whole(x / 4), z: whole(z / 4))] ?? [] }

    public func blocked(_ x: Double, _ z: Double, _ y: Double, _ minute: Double = 810) -> Bool {
        if grounds?.blocked(x, z, y, minute) == true { return true }
        if y > 1 || y < -1 { return false }
        return cells[Key(x: whole(x / 4), z: whole(z / 4))]?.contains { b in
            let a = x - b.x, c = z - b.z, f = a * b.dx + c * b.dz
            return f > -1.32 && f < 0.68 && abs(a * b.dz - c * b.dx) < 1.14
        } ?? false
    }
}
