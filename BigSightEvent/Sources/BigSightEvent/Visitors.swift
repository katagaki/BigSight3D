import Foundation

class Mover {
    var x, y, z, angle: Double
    let seed: Int
    var gear: Gear
    var phase: Double
    var moving = false
    var gone = false
    var look: Look?

    init(x: Double, y: Double, z: Double, angle: Double, seed: Int, gear: Gear, phase: Double) {
        self.x = x
        self.y = y
        self.z = z
        self.angle = angle
        self.seed = seed
        self.gear = gear
        self.phase = phase
    }
}

final class Visitor: Mover {
    enum State { case choosing, walking, queued, entering, leaving }
    struct Target { var booth: Booth; var side: Int; var id: Int; var capacity: Int }

    var home: Booth
    var turn = 0
    var visits = 0
    var load: Double
    var path: [Waypoint]?
    var at = 0
    var state = State.choosing
    var target: Target?
    var rank = 0
    var delay = 0.0

    init(_ p: Waypoint, seed: Int, angle: Double, home: Booth, load: Double, winter: Bool) {
        self.home = home
        self.load = load
        super.init(x: p.x, y: 0, z: p.z, angle: angle, seed: seed, gear: Gear(seed, winter: winter, load: load), phase: 0)
    }

    var point: Waypoint { Waypoint(x: x, z: z) }
}

// Independent visitors who choose circles, walk to them, wait and carry on.
final class Visitors {
    final class Queue {
        let id: Int
        var members: [Visitor] = []
        let shut: Double
        var ahead: Int
        var next: Double
        let seconds: Double
        let booth: Booth
        let side: Int

        init(id: Int, booth: Booth, side: Int, info: Demand, minute: Double) {
            self.id = id
            self.booth = booth
            self.side = side
            shut = min(info.sold, info.pack)
            ahead = info.count
            seconds = info.seconds
            next = minute + info.seconds / 60
        }
    }
    struct Stats { var served = 0, transfers = 0, crossings = 0, joins = 0, missed = 0 }

    let nav: Navigator
    private(set) var people: [Visitor] = []
    private(set) var stats = Stats()
    private var queues: [Int: Queue] = [:], order: [Queue] = []
    private let booths: [Booth]
    private let counts: EventCounts, pressure: Double, winter: Bool, limit: Double
    private let left: (Visitor) -> Void
    private var pending: [Visitor] = [], pendingHead = 0
    private var task: PathSearch?, working: Visitor?
    private var clock = -1.0, born = 0, present = 0
    private let cells = CellGrid<Visitor>()

    init(plans: [FloorPlan], areas: [EventArea], clear: @escaping (Double, Double) -> Bool, counts: EventCounts, pressure: Double,
         winter: Bool, limit: Int = 480, left: @escaping (Visitor) -> Void = { _ in }) {
        nav = Navigator(areas, clear: clear)
        booths = plans.flatMap { $0.booths.filter(\.occupied) }
        let floors = HallFloor.all(areas)
        for b in booths { b.zone = floors.firstIndex { $0.encloses(b.x, b.z) } ?? -1 }
        self.counts = counts
        self.pressure = pressure
        self.winter = winter
        self.limit = Double(limit)
        self.left = left
    }

    func queue(_ id: Int?) -> Queue? { id.flatMap { queues[$0] } }

    private func spot(_ b: Booth, _ side: Int, _ rank: Int) -> Waypoint {
        let s = (side != 0 ? 1 : -1) * (0.44 + 0.76 * Double(rank))
        return Waypoint(x: b.x + b.dx - b.dz * s, z: b.z + b.dz + b.dx * s)
    }

    private func enqueue(_ p: Visitor) {
        p.state = .choosing
        p.path = nil
        pending.append(p)
    }

    private func spawn(_ number: Int, walkIn: Bool) {
        let target = people.count + number
        for j in 0..<number * 4 where people.count < target {
            let seed = 800000 + born
            let b = booths[whole(noise(seed + j * 791) * Double(booths.count))], p = spot(b, seed % 2, 0)
            if !nav.free(p.x, p.z) { continue }
            let person = Visitor(p, seed: seed, angle: atan2(-b.dx, -b.dz), home: b, load: walkIn ? 0 : haul(clock), winter: winter)
            if walkIn {
                guard let path = nav.exit(p, seed, entering: true) else { continue }
                person.path = path.reversed() + [p]
                (person.x, person.z) = (person.path![0].x, person.path![0].z)
                person.at = 1
                person.state = .entering
            } else { enqueue(person) }
            people.append(person)
            born += 1
            present += 1
        }
    }

    private func leave(_ p: Visitor) {
        if p.state == .leaving || p.y > 0 { return }
        present -= 1
        if let path = nav.exit(p.point, p.seed) {
            p.path = path
            p.at = 0
            p.state = .leaving
        } else { p.gone = true }
    }

    private func close() {
        if task != nil, let working { task = nil; enqueue(working) }
        pending.removeAll()
        pendingHead = 0
        order.removeAll()
        queues.removeAll()
        people.forEach(leave)
    }

    private func choose(_ p: Visitor, _ minute: Double) -> PathSearch? {
        let seed = p.seed + 10007 * p.turn
        p.turn += 1
        let travel = noise(seed + 1) < 0.29, east = p.home.hall.isEast, cross = minute < 925 && noise(seed + 2) < 0.07
        var best: (b: Booth, side: Int, id: Int, info: Demand)?, score = -Double.infinity
        for k in 0..<32 {
            let r = seed * 41 + k, b = booths[whole(noise(r) * Double(booths.count))]
            if b === p.home || (b.hall.isEast != east) != cross { continue }
            let side = noise(r + 501) < 0.5 ? 0 : 1
            guard let id = b.ids[side], id != 0 else { continue }
            let info = demand(b, minute, side: side, counts: counts, pressure: pressure)
            if info.shut { continue }
            let far = travel && b.zone != p.home.zone
            let members = Double(queues[id]?.members.count ?? 0)
            var value = noise(r + 711) * 1.8 + log1p(info.peak) * 0.3 + (far ? 3 : 0)
            value -= hypot2(b.x - p.x, b.z - p.z) / (travel || cross ? 150 : 40)
            value -= (info.minutes + members) * (0.025 + 0.07 * noise(p.seed))
            if value > score { score = value; best = (b, side, id, info) }
        }
        guard let best else { return nil }
        let rank = min(17, best.info.count + (queues[best.id]?.members.count ?? 0))
        for i in stride(from: rank, through: 0, by: -1) {
            let end = spot(best.b, best.side, i)
            if !nav.free(end.x, end.z) || !nav.segment(end, spot(best.b, best.side, 0)) { continue }
            p.target = .init(booth: best.b, side: best.side, id: best.id, capacity: i)
            return cross ? nav.journey(p.point, end, fromEast: east) : nav.route(p.point, end)
        }
        return nil
    }

    private func plan(_ minute: Double, _ budget: Int) {
        for _ in 0..<budget where task != nil || pendingHead < pending.count {
            if task == nil {
                let p = pending[pendingHead]
                pendingHead += 1
                if pendingHead > 512 { pending.removeFirst(pendingHead); pendingHead = 0 }
                working = p
                task = choose(p, minute)
                if task == nil { enqueue(p); continue }
            }
            guard let search = task, let p = working, search.step() else { continue }
            task = nil
            guard let path = search.path else { enqueue(p); continue }
            p.path = path
            p.at = 0
            p.state = .walking
        }
    }

    private func join(_ p: Visitor, _ minute: Double) {
        guard let target = p.target else { return }
        let b = target.booth, info = demand(b, minute, side: target.side, counts: counts, pressure: pressure)
        if info.shut { p.home = b; enqueue(p); return }
        let q = queues[target.id] ?? {
            let q = Queue(id: target.id, booth: b, side: target.side, info: info, minute: minute)
            queues[target.id] = q
            order.append(q)
            return q
        }()
        q.members.append(p)
        if b.zone != p.home.zone { stats.transfers += 1 }
        if b.hall.isEast != p.home.hall.isEast { stats.crossings += 1 }
        stats.joins += 1
        p.rank = q.ahead + q.members.count - 1
        p.state = .queued
        p.home = b
        p.path = nil
    }

    @discardableResult private func advance(_ p: Visitor, _ to: Waypoint, _ step: Double) -> Double {
        let dx = to.x - p.x, dz = to.z - p.z, dy = to.y - p.y, d = (dx * dx + dz * dz + dy * dy).squareRoot()
        if d < 0.001 { return 0 }
        p.angle = atan2(dx, dz)
        let move = min(step, d)
        p.y += dy * move / d
        p.x += dx * move / d
        p.z += dz * move / d
        p.phase += move * 7
        p.moving = true
        return move
    }

    private func serve(_ q: Queue, _ minute: Double, _ dt: Double, _ wanted: Int) -> Bool {
        if minute >= q.shut {
            stats.missed += q.members.count
            q.members.forEach(enqueue)
            return false
        }
        while q.next <= minute && !q.members.isEmpty {
            if q.ahead > 0 { q.ahead -= 1 } else {
                let head = q.members[0], front = spot(q.booth, q.side, 0)
                if hypot2(head.x - front.x, head.z - front.z) > 0.15 { q.next = minute; break }
                let p = q.members.removeFirst()
                p.visits += 1
                stats.served += 1
                p.load = min(1, p.load + 0.3)
                p.gear = Gear(p.seed, winter: winter, load: p.load)
                if present > wanted { leave(p) } else { enqueue(p) }
            }
            q.next += q.seconds / 60
        }
        if q.members.isEmpty { return false }
        for (i, p) in q.members.enumerated() {
            p.rank = q.ahead + i
            let dest = spot(q.booth, q.side, min(p.rank, p.target!.capacity))
            if hypot2(dest.x - p.x, dest.z - p.z) > 0.01 && nav.segment(p.point, dest) { advance(p, dest, dt * 1.15) }
            else { p.angle = atan2(-q.booth.dx, -q.booth.dz) }
        }
        return true
    }

    func tick(_ minute: Double, _ dt: Double, budget: Int = 16, traffic: (Double, Double, Gear, Double) -> Bool = { _, _, _, _ in false }) {
        let jumped = clock < 0 ? minute > 635 : minute - clock > 2
        clock = minute
        if minute < 630 { return }
        if jumped && minute >= 960 {
            people.removeAll()
            pending.removeAll()
            pendingHead = 0
            present = 0
            queues.removeAll()
            order.removeAll()
            task = nil
            return
        }
        let wanted = rounded(limit * activity(minute))
        if minute >= 960 { close() } else if present < wanted { spawn(jumped ? wanted - present : 1, walkIn: !jumped) }
        for p in people { p.moving = false }
        order.removeAll { q in
            if serve(q, minute, dt, wanted) { return false }
            queues[q.id] = nil
            return true
        }
        if minute < 960 { plan(minute, budget) }
        cells.removeAll()
        for p in people { cells.insert(whole(p.x / 2) * 10000 + whole(p.z / 2), p) }

        func obstructed(_ p: Visitor, _ x: Double, _ z: Double, _ angle: Double) -> Bool {
            if p.y < 0.4 && traffic(x, z, p.gear, angle) { return true }
            return cells.around(x / 2, z / 2, 0.6) { other in
                if other === p || abs(other.y - p.y) > 1 { return false }
                let dx = other.x - x, dz = other.z - z, h = hypot2(dx, dz), d = h == 0 ? 0.001 : h
                if d > 1.2 || d > hypot2(other.x - p.x, other.z - p.z) { return false }
                return d < p.gear.reach(angle, dx / d, dz / d) + other.gear.reach(other.angle, -dx / d, -dz / d)
            }
        }
        for p in people {
            guard let path = p.path else { continue }
            var remaining = dt * (0.93 + 0.52 * noise(p.seed)) / (1 + p.gear.padding + ((p.gear.left?.size ?? 0) + (p.gear.right?.size ?? 0)) * 0.06)
            while remaining > 0 && p.at < path.count {
                let dest = path[p.at], angle = atan2(dest.x - p.x, dest.z - p.z), u = sin(angle), v = cos(angle)
                if obstructed(p, p.x + u * remaining, p.z + v * remaining, angle) {
                    p.delay += dt
                    let side: Double = p.seed % 2 != 0 ? 1 : -1
                    var diverted = false
                    if !dest.bridge && p.y == 0 && p.delay < 1 {
                        for sign in [side, -side] {
                            let next = Waypoint(x: p.x + remaining * (u * 0.5 + v * sign * 0.8), z: p.z + remaining * (v * 0.5 - u * sign * 0.8))
                            if !obstructed(p, next.x, next.z, angle) && nav.segment(p.point, next) && nav.segment(next, dest) {
                                advance(p, next, remaining)
                                diverted = true
                                break
                            }
                        }
                    }
                    if diverted || p.delay < 0.45 { break }
                    remaining *= 0.45
                } else { p.delay = 0 }
                remaining -= advance(p, dest, remaining)
                if hypot2(p.x - dest.x, p.z - dest.z) < 0.001 { p.y = dest.y; p.at += 1 } else { break }
            }
            if p.at < path.count { continue }
            if p.state == .leaving { p.gone = true; left(p) }
            else if minute >= 960 { leave(p) }
            else if p.state == .entering { enqueue(p) }
            else { join(p, minute) }
        }
        people.removeAll(where: \.gone)
    }
}
