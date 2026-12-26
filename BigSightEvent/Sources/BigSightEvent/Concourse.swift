import Foundation

enum Flow: Int, CaseIterable { case east, west, across, home, lot, promenade, afternoon, circles, westCorporate, southCorporate, bands, outdoors }

final class Walker: Mover {
    unowned(unsafe) var lane: Concourse.Lane
    var s: Double
    let speed0: Double
    var speed: Double
    var lateral: Double
    var aim: Double
    var held = 0.0
    var squeeze = 0.0
    var u = 0.0, v = 0.0
    var slope = false
    var leader: Walker?
    var fork = 0.0

    init(_ lane: Concourse.Lane, _ s: Double, _ seed: Int, _ lateral: Double, _ gear: Gear) {
        self.lane = lane
        self.s = s
        self.lateral = lateral
        speed0 = noise(seed + 3)
        speed = 1.05 + 0.4 * speed0
        aim = noise(seed + 5)
        super.init(x: 0, y: 0, z: 0, angle: 0, seed: seed, gear: gear, phase: Double(seed))
        moving = true
    }
}

// People on routed paths between the station, the plaza and the halls.
final class Concourse {
    struct Step {
        var x, z, y: Double
        var slope: Bool
        var wide: Double
        var climb = false
        var u = 0.0, v = 0.0, lo = 0.0, hi = 0.0
    }
    final class Lane {
        let rate: Double
        let flow: Flow
        let path: [Step]
        let trail: Trail?
        var due = 0.0
        init(rate: Double, flow: Flow, path: [Step], trail: Trail? = nil) {
            self.trail = trail
            self.rate = rate
            self.flow = flow
            self.path = path
        }
    }

    private static let f = 5.6
    private static let plaza: [Pin] = [[0.8, -200, f], [0.8, -105, f], [3, -27, f], [13.5, -14.4, f, 2], [38, -14.4, f], [46, -9.5, f], [62, -8, f], [78, -10, f]]
    // People leaving use the doors south of the tower and walk back outside the bridge handrail.
    private static let station: [Pin] = [[78, -10, f], [62, 0.5, f], [40, 2.4, f], [31, 2.4, f], [24, 4, f], [13.5, 9.8, f], [-1, 11, f], [-11.5, 6, f], [-12.5, -8, f], [-13, -27, f], [-17.5, -52, f], [-17.5, -88, f], [-7.6, -112, f], [-7.6, -200, f]]
    private static let bridge: [Pin] = [[78, -10, f], [103, -12.5, f], [107, -18, f], [109, -30, f], [118, -46, f], [165.8, -59.3, f], [172.5, -61.5, f], [179.3, -61.5, f], [243.8, -16.5, f], [247, -9, f], [256, -3.8, f]]
    private static let hub: [Pin] = [[61, 23, f], [50, 36.5, f], [41.5, 47, f], [33, 66, f]]
    // Escalators follow the venue model: down to each East hall, then up from its other doorway.
    private static let eastDown: [[Pin]] = [
        [[299, -3.8, f], [299, 3.5, f], [302, 3.5, f], [313.1, 3.5, 0], [314.3, 3.5, 0], [314.3, -0.8, 0], [305, -0.8, 0], [285.4, 5.3, 0], [285.4, 24.5, 0]],
        [[391.6, -3.8, f], [391.6, 3.5, f], [394.7, 3.5, f], [405.6, 3.5, 0], [406.8, 3.5, 0], [406.8, -0.8, 0], [397.5, -0.8, 0], [379, 4.5, 0], [378.2, 6.8, 0], [378.2, 24.5, 0]],
        [[485.7, -3.8, f], [485.7, 3.5, f], [488.8, 3.5, f], [499.7, 3.5, 0], [501, 3.5, 0], [501, -0.8, 0], [492, -0.8, 0], [471.8, 4.5, 0], [470.3, 6.8, 0], [471.5, 24.5, 0]]
    ]
    private static let eastUp: [[Pin]] = [
        [[266.6, 24.5, 0], [266.6, 14, 0], [285.4, 10.5, 0], [285.8, 4.5, 0], [307.5, -0.8, 0], [315, -0.8, 0], [327.8, 3.5, 0], [329, 3.5, 0], [342.6, 3.5, f], [345.6, 3.5, f], [345.6, -3.8, f]],
        [[359.2, 24.5, 0], [359.2, 5.3, 0], [361, 3.8, 0], [401, -0.8, 0], [408, -0.8, 0], [420, 3.5, 0], [421.5, 3.5, 0], [435.2, 3.5, f], [438.2, 3.5, f], [438.2, -3.8, f]],
        [[452.5, 24.5, 0], [452.5, 4.5, 0], [495.8, -0.8, 0], [501.8, -0.8, 0], [510, 3.5, 0], [511.4, 3.5, 0], [525.1, 3.5, f], [528.5, 2, f], [528.5, -3.8, f]]
    ]
    private static let westDown: [[Pin]] = [
        [[31.3, 72.4, f, 0.8], [31, 74.4, f, 0.5], [29.7, 76.3, f], [22.4, 83.6, 0], [21, 85, 0, 0.35], [20.8, 87, 0, 1], [22.5, 90, 0], [34.5, 90, 0], [40.5, 85.4, 0], [51.8, 85.4, 0]],
        [[30.6, 72.2, f, 0.7], [29.4, 74.1, f, 0.35], [28.5, 75.1, f], [21.2, 82.4, 0], [19.8, 83.8, 0, 0.35], [18, 87, 0], [-16.5, 89.3, 0], [-25.5, 85.4, 0], [-35, 85.4, 0]]
    ]
    private static let westUp: [[Pin]] = [
        [[51.8, 85.4, 0], [40.5, 85.4, 0], [34, 92, 0], [19, 92, 0], [17, 85, 0], [20, 81.2, 0], [27.3, 73.9, f], [28.9, 72.5, f, 0.4], [30.4, 70.8, f, 0.8]],
        [[-35, 85.4, 0], [-25.5, 85.4, 0], [-17, 92, 0], [12, 92, 0], [17, 85, 0], [20, 81.2, 0], [27.3, 73.9, f], [28.9, 72.5, f, 0.4], [30.4, 70.8, f, 0.8]]
    ]
    private static let south: [Pin] = [[34.8, 75.4, f], [31, 79.3, 2.8], [29.8, 80.5, 2.8], [26, 84.2, 0], [20, 92, 0], [8.3, 100, 0], [8.3, 197, 0], [8.3, 209, 0], [-23.3, 228, 0], [-23.3, 258, 0]]
    private static let north: [Pin] = [[-56.6, 258, 0], [-56.6, 228, 0], [-30, 211, 0], [2, 209, 0], [8.3, 209, 0], [8.3, 197, 0], [8.3, 142, 0], [10.7, 139.4, 0], [12.4, 139.4, 0], [16.6, 139.4, 2.8], [18.4, 139.4, 2.8], [23, 139.4, f], [25, 141.6, f], [43, 141.6, f], [45.3, 136, f], [46, 75, f], [42, 72.5, f], [38, 69.5, f], [32, 68, f]]

    // People per second at 130,000 participants.
    private static let flows: [Flow: [(Double, Double)]] = [
        .east: [(630, 0), (640, 0.12), (720, 0.2), (748, 0.3), (752, 0), (842, 0), (850, 0.45), (900, 0.15), (945, 0)],
        .west: [(842, 0), (850, 0.4), (900, 0.12), (945, 0)],
        .across: [(660, 0), (690, 0.3), (730, 0.9), (780, 1), (840, 0.85), (900, 0.45), (940, 0.1), (955, 0)],
        .home: [(680, 0), (720, 0.08), (780, 0.25), (840, 0.6), (900, 1), (960, 1)]
    ]
    // The two sides of the stairs keep to their own doors: the west side turns for the West halls, the east side can carry on to the East halls.
    private static let outer: [Pin] = [[-0.8, -34, f, 1.4], [-1.2, -25, f, 1.4], [12, -10, f, 1.3], [26, -5.6, f, 1], [33, -5.6, f, 0.8], [46, -5, f, 1.4], [60.2, 5, f, 1.3], [61.5, 23, f, 1.5], [50, 36.5, f, 1.4], [41.5, 47, f, 1.4], [33.5, 65, f, 1.6]]
    private static let inner: [Pin] = [[2.6, -34, f, 1.4], [3.4, -25, f, 1.4], [14, -14.3, f, 1.2], [31, -14.3, f, 0.8], [34.5, -15.6, f, 0.7], [39.5, -15.2, f, 1], [45, -12, f, 1.4]]
    private static let inward: [Pin] = inner + [[60, -6, f, 1.4], [63.8, 5, f, 1.3], [65.5, 23, f, 1.5], [60, 31, f, 1.4], [53, 37.5, f, 1.3], [46.7, 44.5, f, 1.3], [46.3, 52, f, 1.3], [37.5, 66, f, 1.6]]

    private static let routes: [(Double, Flow, [Pin])] = {
        let east: [Pin] = [[78, -10, f]], away = [Pin](hub.reversed()), direct = [Pin](bridge.reversed().dropLast())
        let eastward = eastDown.map { inner + [[62, -8, f, 1.4]] + bridge + $0 }
        var list: [(Double, Flow, [Pin])] = eastDown.map { (0.5, .east, plaza + bridge.dropFirst() + $0) }
        list += eastUp.map { (0.5, .home, $0 + direct + station) }
        list += westDown.map { (0.45, .west, plaza + hub + $0) }
        list += westUp.map { (0.35, .home, $0 + away + station) }
        list.append((0.5, .west, plaza + hub + south))
        list.append((0.45, .home, north + [[58, 23, f]] + station))
        list += [0, 1].map { (0.3, .across, westUp[$0] + away + bridge + eastDown[$0 * 2]) }
        list.append((0.3, .across, eastUp[0] + direct + east + hub + westDown[1]))
        list.append((0.3, .across, eastUp[1] + direct + east + hub + south))
        list += Lot.marches.map { (0, .lot, $0) }
        list += [Promenade.deck, outer + westDown[1]].map { (0, .promenade, Promenade.climbs[0] + $0) }
        list += (westDown + [south]).map { (0, .promenade, Promenade.climbs[1] + inward + $0) }
        list += ([Promenade.deck] + westDown.map { outer + $0 }).map { (0, .afternoon, Promenade.climbs[0] + $0) }
        list += ([inward + south] + eastward).map { (0, .afternoon, Promenade.climbs[1] + $0) }
        list += Rooftop.descents.flatMap { path in (westDown + [south]).map { (0, .circles, path + $0) } }
        list += Rooftop.shutters.map { (0, .westCorporate, $0) }
        list.append((0, .southCorporate, Rooftop.crossing))
        list.append((0, .bands, Rooftop.cafe))
        return list
    }()

    static func lay(_ points: [Pin], margin: Double = 0, _ open: Openness) -> [Step] {
        var line: [Step] = []
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i], n = max(1, rounded(hypot2(b.x - a.x, b.z - a.z)))
            for k in 0..<n {
                func mix(_ p: Double, _ q: Double) -> Double { p + (q - p) * Double(k) / Double(n) }
                line.append(Step(x: mix(a.x, b.x), z: mix(a.z, b.z), y: mix(a.y, b.y), slope: a.y != b.y && a.wide == 0, wide: a.wide))
            }
        }
        let end = points[points.count - 1]
        line.append(Step(x: end.x, z: end.z, y: end.y, slope: false, wide: margin == 0 ? 0 : end.wide))
        var path = line
        for i in path.indices {
            let p = line[i]
            if i < 3 || i > line.count - 4 || line[i - 3...i + 3].contains(where: \.slope) {
                path[i].climb = p.wide > 0 && i + 1 < line.count && p.y != line[i + 1].y
                continue
            }
            let near = line[i - 3...i + 3], a = near.reduce(0) { $0 + $1.x } / 7, c = near.reduce(0) { $0 + $1.z } / 7
            if open(a, c, p.y) { path[i].x = a; path[i].z = c }
        }
        for i in path.indices {
            let a = path[max(0, i - 1)], b = path[min(path.count - 1, i + 1)], h = hypot2(b.x - a.x, b.z - a.z), d = h == 0 ? 1 : h
            path[i].u = (b.x - a.x) / d
            path[i].v = (b.z - a.z) / d
            let p = path[i]
            func side(_ sign: Double) -> (Double, Double) {
                func at(_ w: Double) -> Bool { open(p.x + sign * p.v * w, p.z - sign * p.u * w, p.y) }
                var from = 0.0
                while from < 1.5 && !at(from) { from += 0.25 }
                var to = from
                while to < 4 && at(to + 0.25) { to += 0.25 }
                return (from, to)
            }
            let (start, left) = side(1), (skip, right) = side(-1)
            path[i].lo = start != 0 ? start + 0.1 : p.slope ? -min(0.42, right) : p.wide > 0 ? -min(p.wide, right) : left < 1.4 ? -(skip != 0 ? 0 : min(0.35, right)) : 0.35
            path[i].hi = p.slope ? min(0.42, left) : p.wide > 0 ? min(p.wide, left) : left
        }
        return path.indices.map { i in
            let near = path[max(0, i - 1)...min(path.count - 1, i + 1)]
            var p = path[i]
            p.lo = near.map { $0.lo < 0 ? min(0, $0.lo + margin) : $0.lo }.max()!
            p.hi = near.map { max(0, $0.hi - margin) }.min()!
            return p
        }
    }

    let lanes: [Lane]
    private(set) var people: [Walker] = []
    private(set) var gates: [Flow: Checkpoint] = [:]
    private let winter: Bool
    private let close: Double
    private var born = 0, clock = -1.0, late = 0.0
    private let cells = CellGrid<Mover>()
    private var passage: [Int: [Step]] = [:]

    private static func sector(_ x: Double, _ z: Double) -> Int {
        whole(x / 5) * 10000 + whole(z / 5)
    }

    func reserved(_ x: Double, _ z: Double, _ y: Double) -> Bool {
        let cell = Self.sector(x, z)
        for i in -1...1 {
            for j in -1...1 {
                guard let steps = passage[cell + i * 10000 + j] else { continue }
                for p in steps where abs(p.y - y) < 1 {
                    let dx = x - p.x, dz = z - p.z, off = dx * p.v - dz * p.u
                    if abs(dx * p.u + dz * p.v) < 0.87 && off >= p.lo - 0.58 && off <= p.hi + 0.58 { return true }
                }
            }
        }
        return false
    }

    init(_ ground: @escaping Openness, participants: Double = 130000, winter: Bool = true, paths: [[Step]]? = nil, grounds: Grounds? = nil) {
        self.winter = winter
        close = grounds?.close ?? 960
        let paths = paths ?? Self.paths(ground, grounds: grounds)
        var built = zip(Self.routes, paths).map { Lane(rate: $0.0 * participants / 130000, flow: $0.1, path: $1) }
        if grounds != nil {
            for (trail, path) in zip(Trail.all, paths.dropFirst(Self.routes.count)) {
                built.append(Lane(rate: trail.rate * participants / 130000, flow: .outdoors, path: path, trail: trail))
            }
        }
        lanes = built
        for lane in built where lane.trail != nil {
            for p in lane.path { passage[Self.sector(p.x, p.z), default: []].append(p) }
        }
        func pick(_ v: Double, _ list: [Double]) -> Int { list.firstIndex { v < $0 }! }
        // Six files turn into East 3 and spread over East 1-3. Two carry on to East 7.
        gates[.lot] = Checkpoint(self, .lot, 60, [(0, 6), (6, 8)]) { k, seed in k > 5 ? 3 : noise(seed + 21) < 0.45 ? 0 : noise(seed + 22) < 0.55 ? 1 : 2 }
        // Four files climb each side of the stairs, then head for the corporate booths, West 1-2 or the South halls.
        gates[.promenade] = Checkpoint(self, .promenade, 224, [(0, 4), (4, 8)]) { k, seed in k < 4 ? (noise(seed + 21) > 0.8 ? 1 : 0) : 2 + pick(noise(seed + 21), [0.4, 0.6, 1]) }
        // In the afternoon the West side is the only way in, so many carry on over the bridge to the East halls.
        gates[.afternoon] = Checkpoint(self, .afternoon, 224, [(0, 4), (4, 8)]) { k, seed in k > 3 ? 3 + pick(noise(seed + 21), [0.25, 0.5, 0.75, 1]) : pick(noise(seed + 21), [0.38, 0.69, 1]) }
        gates[.circles] = Checkpoint(self, .circles, 62, [(0, 2), (2, 4), (4, 6)], wide: 4) { k, seed in k / 2 * 3 + pick(noise(seed + 21), [0.35, 0.65, 1]) }
        gates[.westCorporate] = Checkpoint(self, .westCorporate, 99, [(0, 2), (2, 4)], wide: 4) { k, _ in k / 2 }
        gates[.southCorporate] = Checkpoint(self, .southCorporate, 99, [(0, 4)], wide: 4) { _, _ in 0 }
        gates[.bands] = Checkpoint(self, .bands, 99, [(0, 4)]) { _, _ in 0 }
    }

    // The venue floor data has a half-metre seam across the North Concourse.
    static func paths(_ ground: Openness, grounds: Grounds? = nil) -> [[Step]] {
        func open(_ x: Double, _ z: Double, _ y: Double) -> Bool {
            if grounds?.blocked(x, z, y, 810) == true { return false }
            return y == f && x > 162 && x < 179 && abs(x + z - 107.5) < 0.8 || ground(x, z, y)
        }
        var result = routes.map { lay($0.2, open) }
        if grounds != nil { result += Trail.all.map { lay($0.points, margin: 0.17, open) } }
        return result
    }

    private func file(_ p: Mover) { cells.insert(CellGrid<Mover>.key(p.x, p.z), p) }

    private func pose(_ p: Walker) {
        let path = p.lane.path, i = min(path.count - 2, whole(p.s)), t = min(1, p.s - Double(i)), a = path[i], b = path[i + 1]
        func mix(_ p: Double, _ q: Double) -> Double { p + (q - p) * t }
        let u = mix(a.u, b.u), v = mix(a.v, b.v), h = hypot2(u, v), d = h == 0 ? 1 : h, lo = mix(a.lo, b.lo), off = lo + (max(lo, mix(a.hi, b.hi)) - lo) * p.lateral
        p.x = mix(a.x, b.x) + v / d * off
        p.z = mix(a.z, b.z) - u / d * off
        p.y = mix(a.y, b.y)
        p.u = u / d
        p.v = v / d
        p.slope = a.slope
    }

    fileprivate func add(_ lane: Lane, _ s: Double, seed: Int? = nil, lateral: Double? = nil, gear: Gear? = nil) -> Walker? {
        let seed = seed ?? 900000 + born
        let p = Walker(lane, s, seed, lateral ?? noise(seed + 5), gear ?? Gear(seed, winter: winter, load: lane.flow == .home || lane.flow == .across || lane.trail?.pulse == false ? haul(clock) : 0))
        pose(p)
        p.angle = atan2(p.u, p.v)
        born += 1
        if cells.around(p.x, p.z, 1, where: { abs($0.y - p.y) < 1 && hypot2($0.x - p.x, $0.z - p.z) < 0.5 }) { return nil }
        people.append(p)
        file(p)
        return p
    }

    private func rate(_ lane: Lane, _ minute: Double) -> Double {
        if let trail = lane.trail {
            if minute >= close && !trail.departing { return 0 }
            let phase = (minute + Double(lane.path.count) * 0.006) * Double.pi * 0.4
            let pulse = trail.pulse ? 0.48 + 1.65 * max(0, sin(phase)) : 1
            return lane.rate * curve(trail.profile, minute) * pulse * (minute >= close ? exp(-late / 72) : 1)
        }
        guard minute >= 630, let flow = Self.flows[lane.flow] else { return 0 }
        return lane.rate * curve(flow, minute) * (minute >= 960 ? exp(-((minute - 960) * 60 + late) / 90) : 1)
    }

    private func fill(_ minute: Double) {
        cells.removeAll()
        people.removeAll()
        for g in gates.values { g.files = [:] }
        late = 0
        for lane in lanes {
            lane.due = 0
            if minute >= close && lane.trail?.departing != true && lane.flow != .home { continue }
            if lane.trail == nil && (minute < 630 || lane.rate == 0) { continue }
            var s = noise(born + lane.path.count) * 4
            while s < Double(lane.path.count - 1) {
                // Nobody can have walked further than the time since doors opened allows.
                let r = rate(lane, minute - s / 72)
                if r < 0.02 { s += 5; continue }
                let gap = 1.2 / r * (0.4 + 1.2 * noise(born + 77))
                s += add(lane, s) != nil ? gap : 0.4
            }
        }
    }

    func tick(_ minute: Double, _ dt: Double, view: Waypoint, traffic: (Double, Double, Gear, Double) -> Bool = { _, _, _, _ in false },
              others: [Visitor] = [], arrive: (Walker) -> Void = { _ in }, roads: RoadTraffic? = nil) {
        if clock < 0 || abs(minute - clock) > 2 { clock = minute; fill(minute) }
        clock = minute
        if minute >= close { late += dt }
        cells.removeAll()
        people.forEach(file)
        others.forEach(file)
        for lane in lanes {
            lane.due += dt * rate(lane, minute)
            while lane.due >= 1 { lane.due -= 1; _ = add(lane, 0) }
        }
        for p in people {
            let path = p.lane.path, near = hypot2(p.x - view.x, p.z - view.z) < 72
            var step = dt * (p.slope ? 0.55 : p.speed)
            p.moving = true
            if let leader = p.leader, leader.gone || leader.lane !== p.lane && leader.s > p.fork { p.leader = nil }
            if roads?.waiting(p) == true {
                p.moving = false
            } else if let leader = p.leader {
                step = max(0, min(step, leader.s - p.s - 0.8))
                p.moving = step > 0.001
            } else if near || roads?.approaching(p) == true {
                p.squeeze -= dt
                if p.squeeze <= 0 {
                    let blocked = cells.around(p.x, p.z, 1) { q in
                        if q === p || abs(q.y - p.y) >= 1 { return false }
                        let dx = q.x - p.x, dz = q.z - p.z, d = hypot2(dx, dz)
                        return d < 0.56 && dx * p.u + dz * p.v > 0.35 * d
                    }
                    if blocked || p.y < 0.1 && traffic(p.x + p.u * 0.2, p.z + p.v * 0.2, p.gear, p.angle) {
                        p.moving = false
                        p.held += dt
                        if p.held > 0.35 { p.aim = noise(p.seed + whole(p.s * 3) + whole(p.held * 2)) }
                        if p.held > 2.5 && roads?.approaching(p) != true { p.squeeze = 0.8; p.held = 0 }
                    } else { p.held = max(0, p.held - dt) }
                }
            }
            if p.moving { p.s += path[whole(p.s)].climb ? step * 0.78 : step }
            if !p.slope { p.lateral += clamp(p.aim - p.lateral, -0.35 * dt, 0.35 * dt) }
            if p.s >= Double(path.count - 1) {
                p.gone = true
                if p.lane.trail == nil { arrive(p) }
                continue
            }
            pose(p)
            p.angle += turned(p.angle, atan2(p.u, p.v)) * min(1, 6 * dt)
            if p.slope { p.moving = false } else if p.moving { p.phase += step * 7 }
        }
        people.removeAll(where: \.gone)
    }

    // Past the wristband check the rows loosen into files, each person following the one ahead.
    final class Checkpoint {
        unowned let flow: Concourse
        let fork: Double, groups: [(Int, Int)], wide: Int, pick: (Int, Int) -> Int, routed: [Lane], total: Int
        fileprivate var files: [Int: Walker] = [:]

        init(_ flow: Concourse, _ name: Flow, _ fork: Double, _ groups: [(Int, Int)], wide: Int = 8, pick: @escaping (Int, Int) -> Int) {
            self.flow = flow
            self.fork = fork
            self.groups = groups
            self.wide = wide
            self.pick = pick
            routed = flow.lanes.filter { $0.flow == name }
            total = groups[groups.count - 1].1
        }

        private func spot(_ k: Int) -> Double {
            let (a, b) = groups.first { k < $0.1 }!
            return (Double(k - a) + 0.5) / Double(b - a)
        }

        private func settle(_ p: Walker, _ k: Int) {
            p.leader = files[k]
            files[k] = p
            p.fork = fork
            p.aim = spot(k) + 0.05 * (noise(p.seed + 8) - 0.5)
            p.speed = 1.28 + 0.15 * p.speed0
        }

        func prime(_ rate: Double, _ minutes: Double, _ more: Bool) {
            if !more { return }
            files = [:]
            var i = 0, s = min(Double(routed.map(\.path.count).max()! - 3), minutes * 76)
            while s > 2 {
                let k = i * (total > 4 ? 3 : 1) % total, seed = 900000 + flow.born, lane = routed[pick(k, seed)]
                if s > Double(lane.path.count - 3) { flow.born += 1 }
                else if let p = flow.add(lane, s, seed: seed, lateral: spot(k)) { settle(p, k) }
                i += 1
                s -= 1.3 / rate
            }
        }

        @discardableResult func enter(_ x: Double, _ z: Double, _ seed: Int, _ side: Int) -> Walker? {
            let (start, end) = groups.first { (Double(side) + 0.5) * Double(total) / Double(wide) < Double($0.1) }!
            let p = routed[pick(start, seed)].path[1], lateral = ((x - p.x) * p.v - (z - p.z) * p.u - p.lo) / (p.hi - p.lo)
            var best = -1, closest = Double.infinity
            for k in start..<end {
                let last = files[k], d = abs(spot(k) - lateral)
                if d < closest && !(last.map { !$0.gone && $0.s < 1.8 } ?? false) { closest = d; best = k }
            }
            guard best >= 0, let m = flow.merge(routed[pick(best, seed)], 1, x, z, seed, nil, shift: false) else { return nil }
            settle(m, best)
            return m
        }
    }

    // Someone who has just walked out of a hall carries on towards the station.
    @discardableResult func join(_ x: Double, _ z: Double, _ seed: Int, _ gear: Gear?) -> Walker? {
        var best = 5.0, at: (Lane, Int)?
        for lane in lanes where lane.flow == .home {
            for s in 2..<min(130, lane.path.count) {
                let p = lane.path[s], d = p.y < 0.1 ? hypot2(p.x - x, p.z - z) : 9
                if d < best { best = d; at = (lane, s) }
            }
        }
        return at.flatMap { merge($0.0, $0.1, x, z, seed, gear) }
    }

    private func merge(_ lane: Lane, _ s: Int, _ x: Double, _ z: Double, _ seed: Int, _ gear: Gear?, shift: Bool = true) -> Walker? {
        let p = lane.path[s], off = (x - p.x) * p.v - (z - p.z) * p.u, lateral = clamp((off - p.lo) / max(0.1, p.hi - p.lo), 0, 1)
        for step in shift ? [0, 0.6, -0.6, 1.2] : [0] {
            if let p = add(lane, Double(s) + step, seed: seed, lateral: lateral, gear: gear) { return p }
        }
        return nil
    }

    func crowding(_ x: Double, _ z: Double, _ y: Double) -> Double {
        var sum = 0.0
        _ = cells.around(x, z, 1) { p in
            if abs(p.y - y) >= 1 { return false }
            let h = hypot2(p.x - x, p.z - z), d = h == 0 ? 0.001 : h
            sum += max(0, 1 - d / (1.35 + p.gear.reach(p.angle, (x - p.x) / d, (z - p.z) / d)))
            return false
        }
        return sum
    }
}
