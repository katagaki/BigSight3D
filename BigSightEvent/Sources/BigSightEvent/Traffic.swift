import Foundation

final class Body {
    var x, z: Double
    var gear: Gear
    var angle: Double
    init(_ x: Double, _ z: Double, _ gear: Gear, _ angle: Double) {
        self.x = x
        self.z = z
        self.gear = gear
        self.angle = angle
    }
    var point: Waypoint { Waypoint(x: x, z: z) }
}

// Where somebody was first placed, so they can be found again after a refresh.
struct SpawnKey: Hashable { var id, x, z: Int }

// Somebody walking an aisle, standing at a table, or in a queue.
final class Pedestrian {
    let body: Body
    var seed: Int
    var inside: HallFloor?
    var anyFloor = true
    var leader: Pedestrian?
    var heading, angle, phase, speed, wait: Double
    var patience = 0.0
    var passing: Double
    var nextStop: Double
    var stops = 0
    var walking = false

    var path: [Waypoint]?
    var at = 0
    var via: [Waypoint] = []
    var route: [Waypoint]?
    var spawn: SpawnKey?
    var home = Waypoint(x: 0, z: 0)
    var hidden = false
    var leaving = false
    var careful = false
    var gone = false
    var delay = 0.0
    var stuck = 0.0
    var tries = 0

    init(_ body: Body, dx: Double, dz: Double, seed: Int, walking: Bool, inside: HallFloor? = nil, anyFloor: Bool = true, leader: Pedestrian? = nil) {
        self.body = body
        self.seed = seed
        self.inside = inside
        self.anyFloor = anyFloor
        self.leader = leader
        let dir: Double = noise(seed + 43) < 0.5 ? 1 : -1
        heading = leader?.heading ?? atan2(-dz * dir, dx * dir)
        angle = walking ? heading : body.angle
        phase = Double(seed)
        speed = leader?.speed ?? (0.77 + 0.59 * noise(seed + 16))
        wait = walking ? 0 : 1 + noise(seed + 34) * 7
        passing = noise(seed + 72) < 0.5 ? -1 : 1
        nextStop = 5 + noise(seed + 31) * 16
    }

    func advance(_ dt: Double, anchor: Waypoint, table: (Double, Double) -> Booth?, clear: (Pedestrian, Double, Double, Double) -> Bool) {
        let x = body.x, z = body.z
        walking = false
        wait -= dt
        if wait > 0 || dt == 0 { return }
        var heading = self.heading, speed = self.speed
        if let leader {
            let a = leader.body.x, c = leader.body.z, d = hypot2(a - x, c - z)
            if d > 4 { self.leader = nil } else {
                if !leader.walking && d < 1.1 && leader.wait > 0 { return }
                heading = d > 1.6 ? atan2(a - x, c - z) : leader.heading
                self.heading = heading
                if d > 1.4 { speed *= 1.2 }
            }
        }
        if hypot2(x - anchor.x, z - anchor.z) > 66 {
            heading = atan2(anchor.x - x, anchor.z - z)
            self.heading = heading
        }
        nextStop -= dt
        if nextStop <= 0 {
            stops += 1
            nextStop = 6 + noise(seed + stops) * 18
            if let b = table(x, z) {
                angle = atan2(b.x - x, b.z - z)
                wait = 1.2 + noise(seed - stops) * 5
                return
            }
        }
        let step = min(0.34, dt * speed / (1 + body.gear.padding))
        for turn in [0, 0.62, -0.62, 1.25, -1.25] {
            let yaw = heading + turn * passing, d = turn != 0 ? step * 0.8 : step
            let a = x + sin(yaw) * d, c = z + cos(yaw) * d
            if !clear(self, a, c, yaw) { continue }
            if turn < 0 { passing *= -1 }
            if abs(turn) > 1 && patience > 0.24 { self.heading = yaw }
            angle += turned(angle, yaw) * min(1, 6 * dt)
            phase += d * 7.5
            body.x = a
            body.z = c
            body.angle = angle
            walking = true
            patience = 0
            return
        }
        patience += dt
        if patience > 0.4 {
            self.heading += passing * .pi / 2
            patience = 0
            wait = 0.12 + noise(seed + whole(phase)) * 0.45
        }
    }
}

struct Slot { var x, z, angle: Double }

// The part of a wall circle's line that waits outside its shutter, four abreast.
func overflow(_ b: Booth, _ count: Int, _ floors: [HallFloor], _ free: (Double, Double) -> Bool) -> (rows: [[Slot]], gate: Waypoint)? {
    let dx = b.dx, dz = b.dz
    guard count >= 6, let hall = floors.first(where: { $0.encloses(b.x, b.z) }) else { return nil }
    func inside(_ a: Double, _ c: Double) -> Bool { floors.contains { $0.encloses(a, c) } }
    var best: [[Slot]] = [], gate = Waypoint(x: 0, z: 0)
    for k in 0...72 {
        let shift = Double((k + 1) / 2) * (k % 2 != 0 ? 1 : -1) * 0.8
        let u = b.x - dz * shift, v = b.z + dx * shift
        if !hall.encloses(u, v) { continue }
        var d = 0.0
        while d <= 19 && hall.encloses(u - dx * d, v - dz * d) { d += 0.25 }
        if d > 19 { continue }
        let a = u - dx * d, c = v - dz * d
        if inside(a - dx, c - dz) || stride(from: -3, through: 3, by: 0.25).contains(where: { !free(a - dx * $0, c - dz * $0) }) { continue }
        for sign in [1.0, -1] {
            var rows: [[Slot]] = []
            for i in 0..<60 where rows.count * 4 < count {
                let width = min(4, count - rows.count * 4)
                var row: [Slot] = []
                for j in 0..<width {
                    let depth = 2.1 + Double(j) * 0.69, along = sign * Double(i) * 0.76
                    let px = a - dx * depth - dz * along, pz = c - dz * depth + dx * along
                    if inside(px, pz) || !free(px, pz) { break }
                    row.append(Slot(x: px, z: pz, angle: atan2(dz * sign, -dx * sign)))
                }
                if row.count != width { break }
                rows.append(row)
            }
            if rows.count > best.count { best = rows; gate = Waypoint(x: a, z: c) }
            if best.count * 4 >= count { return (best, gate) }
        }
    }
    return best.count >= 2 ? (best, gate) : nil
}
