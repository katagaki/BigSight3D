import Foundation
import simd

extension PackNavigation {
    private struct Node: Hashable {
        var x: Int32
        var z: Int32
        var level: Int32
    }

    private struct Heap {
        var items: [(Float, Int32)] = []
        mutating func push(_ item: (Float, Int32)) {
            items.append(item)
            var i = items.count - 1
            while i > 0 {
                let parent = (i - 1) / 2
                if items[parent].0 <= items[i].0 { break }
                items.swapAt(parent, i)
                i = parent
            }
        }
        mutating func pop() -> (Float, Int32)? {
            guard let top = items.first else { return nil }
            let last = items.removeLast()
            if !items.isEmpty {
                items[0] = last
                var i = 0
                while true {
                    let l = 2 * i + 1, r = l + 1
                    var m = i
                    if l < items.count && items[l].0 < items[m].0 { m = l }
                    if r < items.count && items[r].0 < items[m].0 { m = r }
                    if m == i { break }
                    items.swapAt(m, i)
                    i = m
                }
            }
            return top
        }
    }

    // Walkable polyline between two standing positions, using stairs, escalators and lifts.
    // A lift ride appears as two consecutive points with the same plan position.
    public func route(from start: SIMD3<Float>, to goal: SIMD3<Float>, spacing: Float = 0.25,
                      limit: Int = 4_000_000) -> [SIMD3<Float>]? {
        planning = true
        defer { planning = false }
        func snap(_ p: SIMD3<Float>) -> SIMD3<Float>? {
            let base = SIMD2((p.x / spacing).rounded() * spacing, (p.z / spacing).rounded() * spacing)
            for ring in 0...6 {
                for dx in -ring...ring {
                    for dz in -ring...ring where max(abs(dx), abs(dz)) == ring {
                        let q = base + SIMD2(Float(dx), Float(dz)) * spacing
                        let g = ground(q, y: p.y + 0.3)
                        guard g > -500, abs(g - p.y) < 1.2, let r = resolve(q, y: g), simd_distance(r, q) < 0.02 else { continue }
                        return SIMD3(q.x, g, q.y)
                    }
                }
            }
            return nil
        }
        guard let a = snap(start), let b = snap(goal) else { return nil }
        func node(_ p: SIMD3<Float>) -> Node {
            Node(x: Int32((p.x / spacing).rounded()), z: Int32((p.z / spacing).rounded()), level: Int32(p.y.rounded()))
        }
        func estimate(_ p: SIMD3<Float>) -> Float {
            simd_length(SIMD3(p.x - b.x, (p.y - b.y) * 0.6, p.z - b.z)) * 2
        }
        var positions: [SIMD3<Float>] = [a]
        var cost: [Float] = [0]
        var parent: [Int32] = [-1]
        var closed: [Bool] = [false]
        var ids: [Node: Int32] = [node(a): 0]
        var open = Heap()
        open.push((estimate(a), 0))
        let target = node(b)
        var found: Int32 = -1
        func visit(_ p: SIMD3<Float>, from current: Int32, cost g: Float) {
            let n = node(p)
            if let id = ids[n] {
                guard !closed[Int(id)], g < cost[Int(id)] else { return }
                cost[Int(id)] = g
                parent[Int(id)] = current
                positions[Int(id)] = p
                open.push((g + estimate(p), id))
            } else {
                let id = Int32(positions.count)
                ids[n] = id
                positions.append(p)
                cost.append(g)
                parent.append(current)
                closed.append(false)
                open.push((g + estimate(p), id))
            }
        }
        while let (_, current) = open.pop() {
            let c = Int(current)
            if closed[c] { continue }
            closed[c] = true
            let p = positions[c]
            if node(p) == target {
                found = current
                break
            }
            if positions.count > limit { break }
            for dx in -1...1 {
                for dz in -1...1 where dx != 0 || dz != 0 {
                    let q = SIMD2(p.x + Float(dx) * spacing, p.z + Float(dz) * spacing)
                    guard let r = resolve(q, y: p.y), simd_distance(r, q) < 0.02 else { continue }
                    // Stay well inside the walker's step limits so a follower slightly off the lattice still passes.
                    let g = ground(q, y: p.y)
                    guard g > p.y - 0.35, g < p.y + 0.3, let s = resolve(q, y: g), simd_distance(s, q) < 0.02 else { continue }
                    visit(SIMD3(q.x, g, q.y), from: current, cost: cost[c] + spacing * (dx != 0 && dz != 0 ? 1.4142 : 1))
                }
            }
            for lift in lifts where abs(p.x - lift.center.x) < lift.info.half * 0.6 && abs(p.z - lift.center.y) < lift.info.half * 0.6 {
                guard lift.info.stops.contains(where: { abs($0 + 0.02 - p.y) < 0.3 }) else { continue }
                for stop in lift.info.stops where abs(stop + 0.02 - p.y) > 0.3 {
                    visit(SIMD3(p.x, stop + 0.02, p.z), from: current, cost: cost[c] + 12 + abs(stop - p.y))
                }
            }
        }
        guard found >= 0 else { return nil }
        var path: [SIMD3<Float>] = []
        var cursor = found
        while cursor >= 0 {
            path.append(positions[Int(cursor)])
            cursor = parent[Int(cursor)]
        }
        path.reverse()
        var simple: [SIMD3<Float>] = []
        for (i, p) in path.enumerated() {
            if i > 0 && i < path.count - 1, let last = simple.last {
                let next = path[i + 1]
                let u = simd_normalize(p - last), v = simd_normalize(next - p)
                let ride = abs(next.y - p.y) > 1 || abs(p.y - last.y) > 1
                if !ride && simd_dot(u, v) > 0.9999 && simd_distance(last, p) < 12 { continue }
            }
            simple.append(p)
        }
        return simple
    }
}

// Steers a walker along a route, including waiting for and riding lifts.
public struct PackRouteFollower {
    public let points: [SIMD3<Float>]
    public private(set) var next = 1
    public private(set) var liftDirection = 0
    public var finished: Bool { next >= points.count }
    public var run = false

    public init(points: [SIMD3<Float>]) {
        self.points = points
    }

    public init(route: PackRoute) {
        points = stride(from: 0, to: route.points.count - 2, by: 3).map {
            SIMD3(route.points[$0], route.points[$0 + 1], route.points[$0 + 2])
        }
    }

    public mutating func advance(_ walker: inout PackWalker, dt: Float, navigation: PackNavigation) {
        liftDirection = 0
        guard !finished else {
            navigation.updateLifts(dt: dt, walker: walker)
            return
        }
        let target = points[next]
        let previous = points[next - 1]
        var input = PackInput()
        input.run = run
        let ride = abs(target.y - previous.y) > 1 && simd_distance(SIMD2(target.x, target.z), SIMD2(previous.x, previous.z)) < 0.01
        if ride {
            if abs(walker.position.y - target.y) < 0.15,
               let lift = navigation.lift(containing: walker.position), !navigation.lifts[lift].moving {
                next += 1
            } else {
                liftDirection = target.y > walker.position.y ? 1 : -1
            }
        } else {
            let delta = SIMD2(target.x - walker.position.x, target.z - walker.position.z)
            let distance = simd_length(delta)
            if distance < 0.06 {
                next += 1
            } else {
                let yaw = atan2(-delta.x, -delta.y)
                var turn = yaw - walker.yaw
                while turn > .pi { turn -= 2 * .pi }
                while turn < -.pi { turn += 2 * .pi }
                walker.yaw += max(-6 * dt, min(6 * dt, turn))
                // Move along the route direction even while the view is still turning.
                // Slow for the last step so the walker lands on the waypoint.
                let heading = simd_normalize(delta) * min(1, distance / ((run ? 16 : 5.5) * dt))
                input.forward = simd_dot(heading, SIMD2(walker.forward.x, walker.forward.z))
                input.strafe = simd_dot(heading, SIMD2(walker.right.x, walker.right.z))
            }
        }
        navigation.updateLifts(dt: dt, walker: walker, direction: liftDirection)
        walker.step(input, dt: dt, navigation: navigation)
    }
}
