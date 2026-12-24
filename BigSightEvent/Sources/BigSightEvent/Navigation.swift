import Foundation

// Visitor doorways: centre, outward direction, clear width, distance walked beyond the door.
struct Door {
    var x, z, u, v, width, out: Double

    static let all: [Door] = {
        let east: [Door] = [(266.6, 12), (285.4, 19), (359.2, 19), (378.2, 19), (452.5, 19), (471.5, 12)].map { Door(x: $0.0, z: 21.4, u: 0, v: -1, width: 6, out: $0.1) }
        let east7 = [Door(x: 607.2, z: -15.5, u: 0, v: 1, width: 4.5, out: 22), Door(x: 595.6, z: -15.5, u: 0, v: 1, width: 9, out: 22), Door(x: 581.4, z: -15.5, u: 0, v: 1, width: 9, out: 22)]
        let west: [Door] = [(85.3, 9.0), (129, 16)].flatMap { [Door(x: 48.6, z: $0.0, u: -1, v: 0, width: 6, out: $0.1), Door(x: -32, z: $0.0, u: 1, v: 0, width: 6, out: $0.1)] }
        let passage: [Door] = [153, 162, 175.8, 184.5].flatMap { [Door(x: 11.6, z: $0, u: -1, v: 0, width: 4, out: 2.6), Door(x: 5, z: $0, u: 1, v: 0, width: 4, out: 2.6)] }
        let south: [Door] = [(-75.8, 8.0, 2.0), (-67.5, 3.5, 2), (-56.6, 4.5, 24), (-23.3, 4.4, 23)].map { Door(x: $0.0, z: 255, u: 0, v: -1, width: $0.1, out: $0.2) }
        return east + east7 + west + passage + south
    }()
}

struct Waypoint {
    var x, z: Double
    var y = 0.0
    var bridge = false
}

class PathSearch {
    // Returns true once finished, leaving the result in `path`.
    var path: [Waypoint]?
    func step() -> Bool { true }
    func finish() -> [Waypoint]? { while !step() {}; return path }
}

final class Navigator {
    private static let step = 1024, size = 1024 * 576, directions = [1, -1, 1024, -1024]
    private final class Scratch {
        var seen = [UInt32](repeating: 0, count: Navigator.size), cost = [UInt32](repeating: 0, count: Navigator.size)
        var parent = [Int32](repeating: 0, count: Navigator.size)
        var generation: UInt32 = 0
    }

    private let floors: [HallFloor]
    private let links: [[Double]]
    private let clear: (Double, Double) -> Bool
    private var edges = [UInt8](repeating: 0, count: Navigator.size), valid = [UInt8](repeating: 0, count: Navigator.size)
    // A visitor's search runs over several ticks, so searches answered at once use their own arrays.
    private let paced = Scratch(), prompt = Scratch()
    private var steps: [UInt16] = [], entrance: [UInt8] = []

    init(_ areas: [EventArea], clear: @escaping (Double, Double) -> Bool) {
        floors = HallFloor.all(areas)
        let names: Set = ["East Galleria", "Link Space", "West 1–2 Shared Passage", "South Passage", "Atrium"]
        links = areas.filter { $0.floor == "1F" && names.contains($0.name) }.map(\.outline)
        self.clear = clear
    }

    private func key(_ x: Int, _ z: Int) -> Int { (z + 150) * Self.step + x + 128 }
    private func point(_ id: Int) -> Waypoint { Waypoint(x: Double(id % Self.step - 128), z: Double(id / Self.step - 150)) }

    func free(_ x: Double, _ z: Double) -> Bool {
        (floors.contains { $0.inside(x, z) } || links.contains { contains($0, x, z) } || (z >= 229 && z <= 255 && x >= -54 && x <= 2)) && clear(x, z)
    }

    private func open(_ id: Int) -> Bool {
        if id < 0 || id >= Self.size { return false }
        if valid[id] == 0 {
            let p = point(id)
            valid[id] = free(p.x, p.z) ? 1 : 2
        }
        return valid[id] == 1
    }

    func segment(_ a: Waypoint, _ b: Waypoint) -> Bool {
        let n = Int((hypot2(b.x - a.x, b.z - a.z) * 4).rounded(.up))
        if n < 1 { return true }
        for i in 1...n {
            let t = Double(i)
            if !free(a.x + (b.x - a.x) * t / Double(n), a.z + (b.z - a.z) * t / Double(n)) { return false }
        }
        return true
    }

    private func near(_ p: Waypoint, where good: (Int, Waypoint) -> Bool) -> Int? {
        let x = rounded(p.x), z = rounded(p.z)
        var best = Double.infinity, result: Int?
        for i in x - 1...x + 1 {
            for j in z - 1...z + 1 {
                let a = Double(i) - p.x, b = Double(j) - p.z, d = a * a + b * b, id = key(i, j)
                if d < best && good(id, Waypoint(x: Double(i), z: Double(j))) { best = d; result = id }
            }
        }
        return result
    }

    private func nearest(_ p: Waypoint) -> Int? { near(p) { open($0) && segment(p, $1) } }

    private func neighbors(_ id: Int) -> UInt8 {
        if edges[id] == 0 {
            var mask: UInt8 = 16
            let p = point(id)
            for i in 0..<4 {
                let next = id + Self.directions[i]
                if open(next) && segment(p, point(next)) { mask |= 1 << i }
            }
            edges[id] = mask
        }
        return edges[id]
    }

    private final class Route: PathSearch {
        struct Item { var id: Int; var g: UInt32; var rank: Double }
        let nav: Navigator, scratch: Scratch, start: Waypoint, end: Waypoint
        var goal = 0, tag: UInt32 = 0, queue: [Item] = [], expanded = 0, begun = false

        init(_ nav: Navigator, _ scratch: Scratch, _ start: Waypoint, _ end: Waypoint) {
            self.nav = nav
            self.scratch = scratch
            self.start = start
            self.end = end
        }

        func push(_ id: Int, _ g: UInt32, _ prev: Int) {
            scratch.seen[id] = tag
            scratch.cost[id] = g
            scratch.parent[id] = Int32(prev)
            let p = nav.point(id)
            let item = Item(id: id, g: g, rank: Double(g) + 1.15 * (abs(p.x - end.x) + abs(p.z - end.z)))
            var i = queue.count
            queue.append(item)
            while i > 0 && queue[(i - 1) >> 1].rank > item.rank {
                queue[i] = queue[(i - 1) >> 1]
                i = (i - 1) >> 1
            }
            queue[i] = item
        }

        override func step() -> Bool {
            if !begun {
                begun = true
                guard nav.free(start.x, start.z), nav.free(end.x, end.z), let from = nav.nearest(start), let to = nav.nearest(end) else { return true }
                goal = to
                scratch.generation += 1
                tag = scratch.generation
                push(from, 0, -1)
            }
            while !queue.isEmpty && expanded < 14000 {
                let top = queue[0], last = queue.removeLast()
                if !queue.isEmpty {
                    var i = 0
                    while 2 * i + 1 < queue.count {
                        var k = 2 * i + 1
                        if k + 1 < queue.count && queue[k + 1].rank < queue[k].rank { k += 1 }
                        if queue[k].rank >= last.rank { break }
                        queue[i] = queue[k]
                        i = k
                    }
                    queue[i] = last
                }
                if top.g != scratch.cost[top.id] { continue }
                if top.id == goal {
                    var result = [end], k = top.id
                    while k != -1 { result.append(nav.point(k)); k = Int(scratch.parent[k]) }
                    path = result.reversed()
                    return true
                }
                let mask = nav.neighbors(top.id)
                for i in 0..<4 where mask & (1 << i) != 0 {
                    let next = top.id + Navigator.directions[i]
                    if scratch.seen[next] != tag || scratch.cost[next] > top.g + 1 { push(next, top.g + 1, top.id) }
                }
                expanded += 1
                if expanded % 64 == 0 { return false }
            }
            return true
        }
    }

    private final class Journey: PathSearch {
        let nav: Navigator, start: Waypoint, end: Waypoint, bridge: [Waypoint]
        var phase = 0, search: PathSearch, first: [Waypoint] = []

        init(_ nav: Navigator, _ start: Waypoint, _ end: Waypoint, fromEast: Bool) {
            self.nav = nav
            self.start = start
            self.end = end
            bridge = Navigator.bridgePath(fromEast)
            search = nav.route(start, bridge[0])
        }

        override func step() -> Bool {
            while true {
                if !search.step() { return false }
                let far = bridge[bridge.count - 1]
                switch phase {
                case 0:
                    guard let found = search.path else { return true }
                    first = found
                    search = nav.route(far, end)
                case 1:
                    if let last = search.path { path = first + bridge.dropFirst() + last; return true }
                    search = nav.route(end, far)
                default:
                    if let last = search.path { path = first + bridge.dropFirst() + last.reversed() }
                    return true
                }
                phase += 1
            }
        }
    }

    func route(_ start: Waypoint, _ end: Waypoint) -> PathSearch { Route(self, paced, start, end) }
    func journey(_ start: Waypoint, _ end: Waypoint, fromEast: Bool) -> PathSearch { Journey(self, start, end, fromEast: fromEast) }
    func path(_ start: Waypoint, _ end: Waypoint) -> [Waypoint]? { Route(self, prompt, start, end).finish() }

    static func bridgePath(_ fromEast: Bool) -> [Waypoint] {
        let f = 5.6
        let east: [(Double, Double, Double)] = [(269, 1.95, 0), (267.332, 1.95, 0), (256.395, 1.95, f), (255, 2, f), (237, -20, f), (174, -62, f), (170, -62, f), (169, -62, f), (118, -46, f), (101, -26, f), (93, -23, f), (78, -13, f), (77, 10, f), (59, 15, f), (58, 23, f), (32, 68, f)]
        let west: [(Double, Double, Double)] = fromEast ? [(31, 75, f), (29.681, 76.27, f), (22.362, 83.589, 0), (21, 85, 0)] : [(27.333, 73.923, f), (20.014, 81.241, 0), (17, 85, 0)]
        let path = (east + west).map { Waypoint(x: $0.0, z: $0.1, y: $0.2, bridge: true) }
        return fromEast ? path : path.reversed()
    }

    private func flood() {
        steps = Array(repeating: 0, count: Self.size)
        entrance = Array(repeating: 0, count: Self.size)
        var queue: [Int] = []
        for (i, d) in Door.all.enumerated() {
            for s in stride(from: -d.width / 2, through: d.width / 2, by: 1) {
                let id = key(rounded(d.x - d.u * 1.6 + d.v * s), rounded(d.z - d.v * 1.6 + d.u * s))
                if !open(id) || steps[id] != 0 { continue }
                steps[id] = 1
                entrance[id] = UInt8(i)
                queue.append(id)
            }
        }
        while !queue.isEmpty {
            var next: [Int] = []
            for id in queue {
                let mask = neighbors(id)
                for i in 0..<4 where mask & (1 << i) != 0 {
                    let to = id + Self.directions[i], p = point(to)
                    if steps[to] != 0 || !floors.contains(where: { $0.encloses(p.x, p.z) }) { continue }
                    steps[to] = steps[id] + 1
                    entrance[to] = entrance[id]
                    next.append(to)
                }
            }
            queue = next
        }
    }

    private func doorstep(_ p: Waypoint) -> Int? {
        if steps.isEmpty { flood() }
        if let direct = nearest(p), steps[direct] != 0 { return direct }
        return near(p) { id, _ in id >= 0 && id < Self.size && steps[id] != 0 }
    }

    func reachable(_ p: Waypoint) -> Bool { doorstep(p) != nil }

    func exit(_ p: Waypoint, _ seed: Int, entering: Bool = false) -> [Waypoint]? {
        guard var id = doorstep(p) else { return nil }
        var path: [Waypoint] = [], last: Int?
        while steps[id] > 1 {
            let mask = neighbors(id)
            let choices = (0..<4).filter { mask & (1 << $0) != 0 && steps[id + Self.directions[$0]] == steps[id] - 1 }.map { Self.directions[$0] }
            let way: Int
            if let last, choices.contains(last), noise(seed + id) > 0.12 { way = last } else { way = choices[whole(noise(seed - id) * Double(choices.count))] }
            if way != last { path.append(point(id)) }
            last = way
            id += way
        }
        let d = Door.all[Int(entrance[id])], q = point(id), near = (q.z - d.z) * d.u - (q.x - d.x) * d.v
        func at(_ t: Double, _ s: Double) -> Waypoint { Waypoint(x: d.x + d.u * t - d.v * s, z: d.z + d.v * t + d.u * s) }
        var s = noise(seed + 5) * (d.width / 2 - 0.6) * (entering ? 1 : -1)
        if !segment(path.last ?? p, at(-1.6, s)) { path.append(q) }
        for i in 0..<4 where !segment(path.last ?? p, at(-1.6, s)) { s = i < 3 ? (s + near) / 2 : near }
        path.append(at(-1.6, s))
        path.append(at(d.out, s))
        return path
    }
}
