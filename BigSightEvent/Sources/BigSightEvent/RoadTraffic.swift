import Foundation

final class RoadTraffic {
    private struct Route: Decodable {
        let points: [[Double]]
        let type: String
        let speed, spacing: Double
    }

    final class Car {
        enum Kind { case truck, van, taxi, car }
        let kind: Kind
        let span: Double
        let color: UInt32
        var s, speed: Double
        var x = 0.0, z = 0.0, angle = 0.0, u = 0.0, v = 0.0
        var braking = false

        init(seed: Int, speed: Double, distance: Double, local: Bool) {
            let paint: [UInt32] = [0xf2f0ea, 0x273448, 0x384b62, 0xf4f5f5, 0xa8b0b9, 0x3b4048, 0x941f23, 0x1f232a, 0xc4c9d0, 0x29565b]
            let p = noise(seed)
            kind = p < 0.11 ? .truck : p < 0.34 ? .van : local && p < 0.49 ? .taxi : .car
            span = kind == .truck ? 7.6 : kind == .van ? 4.94 : 4.46
            color = kind == .taxi ? 0x181d23 : kind == .van && noise(seed + 4) < 0.7 ? 0xe8edef : Palette.pick(paint, noise(seed + 1))
            self.speed = speed
            s = distance
        }
    }

    struct Lane {
        let local: Bool
        let length, speed: Double
        let signals: [Double]
        let cars: [Car]
        let nodes: [(x: Double, z: Double, s: Double)]

        func point(_ s: Double) -> (x: Double, z: Double) {
            var lo = 0, hi = nodes.count - 1
            while hi - lo > 1 {
                let k = (lo + hi) / 2
                if nodes[k].s < s { lo = k } else { hi = k }
            }
            let a = nodes[lo], b = nodes[hi], t = (s - a.s) / (b.s - a.s)
            return (a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t)
        }

        func pose(_ car: Car) {
            (car.x, car.z) = point(car.s)
            let a = point(car.s - 1.7), b = point(car.s + 1.7)
            car.angle = atan2(b.x - a.x, b.z - a.z)
            car.u = sin(car.angle)
            car.v = cos(car.angle)
        }
    }

    let lanes: [Lane]
    private var clock = 0.0
    private(set) var walk = false, green = false

    init() {
        let url = Bundle.module.url(forResource: "traffic", withExtension: "json")!
        let routes = try! JSONDecoder().decode([Route].self, from: Data(contentsOf: url))
        lanes = routes.enumerated().map { i, r in
            let local = r.type == "local"
            var nodes: [(x: Double, z: Double, s: Double)] = [], length = 0.0, signals: [Double] = []
            for point in r.points {
                let x = point[0], z = point[1]
                if let a = nodes.last {
                    length += hypot2(x - a.x, z - a.z)
                    if local, (a.x < 618) != (x < 618), a.z > -200, z > -200 {
                        signals.append(a.s + (length - a.s) * (618 - a.x) / (x - a.x))
                    }
                }
                nodes.append((x, z, length))
            }
            let count = whole(length / r.spacing)
            var cars: [Car] = []
            for j in 0..<count {
                let seed = i * 1000 + j + 3542
                var s = (Double(j) + 0.18 + 0.64 * noise(seed + 2)) * length / Double(count)
                for stop in signals where abs(s - stop) < 11 { s = stop - 12 }
                cars.append(Car(seed: seed, speed: r.speed, distance: s, local: local))
            }
            let lane = Lane(local: local, length: length, speed: r.speed, signals: signals, cars: cars, nodes: nodes)
            cars.forEach(lane.pose)
            return lane
        }
    }

    func approaching(_ p: Walker) -> Bool {
        abs(p.x - 618) < 17 && abs(p.z + 191) < 8 && abs(p.y) < 1
    }

    func waiting(_ p: Walker) -> Bool {
        !walk && abs(p.y) < 1 && abs(p.x - 618) < 4 && p.z > -189.1 && p.z <= -187 && p.v > 0.3
    }

    func tick(_ dt: Double, x: Double, y: Double, z: Double, walkers: [Walker]) {
        clock = (clock + dt).truncatingRemainder(dividingBy: 64)
        func crossing(_ x: Double, _ y: Double, _ z: Double) -> Bool {
            abs(y) < 1 && abs(x - 618) < 5 && z > -187 && z < -160
        }
        let occupied = crossing(x, y, z) || walkers.contains { crossing($0.x, $0.y, $0.z) }
        let clearing = lanes[0].cars.contains { abs($0.x - 618) < 5 + $0.span / 2 && $0.z > -186 && $0.z < -159 }
        green = clock < 20 && !occupied
        walk = clock >= 23 && clock < 34 && !clearing
        for lane in lanes {
            for (i, car) in lane.cars.enumerated() {
                let lead = lane.cars[(i + 1) % lane.cars.count]
                var limit = lane.speed
                if lane.local {
                    if car.z > 631 { limit = min(limit, 4.25 + max(0, 655 - car.z) * 0.23) }
                    if car.x < 273 && car.x > 195 && car.z < -108 { limit = min(limit, 5.6) }
                }
                var gap = (lead.s - car.s + lane.length).truncatingRemainder(dividingBy: lane.length) - (car.span + lead.span) / 2 - 2.25
                if !green {
                    for s in lane.signals {
                        let d = s - car.s
                        if d > 5 + car.span / 2 { gap = min(gap, d - 5.2 - car.span / 2) }
                    }
                }
                if y > -1 && y < 2.4 {
                    let dx = x - car.x, dz = z - car.z, ahead = car.u * dx + car.v * dz
                    if ahead > 0 && abs(car.v * dx - car.u * dz) < 1.85 {
                        gap = min(gap, ahead - car.span / 2 - 1.7)
                    }
                }
                limit = min(limit, sqrt(6 * max(0, gap)))
                car.braking = limit < car.speed - 0.2 || limit < 1
                car.speed = min(limit, car.speed + dt * 1.85)
                car.s = (car.s + min(car.speed * dt, max(0, gap))).truncatingRemainder(dividingBy: lane.length)
                lane.pose(car)
            }
        }
    }

    func draw(_ p: Painter, x: Double, y: Double, z: Double) {
        if y < -2 { return }
        p.shade = 255
        if hypot2(x - 618, z + 173) < 210 {
            let amber = clock >= 20 && clock < 23
            let lights: [UInt32] = [green ? 0x34ffb2 : 0x193938, amber ? 0xffbb13 : 0x412f18, green || amber ? 0x451d1a : 0xff2416]
            for a in [613.5, 622.5] {
                for d in [-1.0, 1.0] {
                    let c = d > 0 ? -188.0 : -158.0
                    for (i, color) in lights.enumerated() {
                        p.box(a, 5.59, c + d * (2.25 + 0.37 * Double(i - 1)), 0.295, 0.292, 0.292, color)
                    }
                    p.box(a, 2.68, c + 0.222 * d, 0.26, 0.24, 0.026, walk ? 0x412120 : 0xff3524)
                    p.box(a, 2.306, c + 0.222 * d, 0.26, 0.24, 0.026, walk ? 0x33ffb0 : 0x103533)
                }
            }
        }
        for lane in lanes {
            for car in lane.cars {
                let distance = hypot2(car.x - x, car.z - z)
                if distance < 470 { Self.vehicle(p, car, distance) }
            }
        }
    }

    private static func vehicle(_ p: Painter, _ car: Car, _ distance: Double) {
        let truck = car.kind == .truck, van = car.kind == .van, taxi = car.kind == .taxi
        let d = car.span / 2, w = truck ? 2.21 : van ? 1.85 : 1.79
        let h = truck ? 2.66 : van ? 2.05 : 1.49, base = truck ? 1.28 : van ? 1.12 : 0.94
        let cab = truck ? d - 1.1 : van ? 0 : -0.14, window = truck ? 1.95 : van ? 4.46 : 2.94
        let tire: UInt32 = 0x191f23
        func part(_ a: Double, _ b: Double, _ c: Double, _ l: Double, _ m: Double, _ n: Double, _ color: UInt32) {
            p.box(car.x + car.v * a + car.u * c, b, car.z - car.u * a + car.v * c, l, m, n, color, car.angle)
        }
        part(0, 0.097, 0, w + 0.1, 0.022, car.span + 0.08, 0x313337)
        part(0, (base + 0.27) / 2, 0, w, base - 0.27, car.span, car.color)
        part(0, (base + h - 0.11) / 2, cab, w - 0.09, h - 0.11 - base, window, 0x31485b)
        part(0, h - 0.055, cab, w - 0.13, 0.11, window, car.color)
        if taxi { part(0, h + 0.091, 0, 0.43, 0.18, 0.22, 0xf9d52e) }
        if truck { part(0, 2.27, -1.05, 2.28, 2.43, 5.49, 0xe2e4df) }
        if distance > 155 { part(0, 0.17, 0, w - 0.13, 0.28, car.span - 0.63, tire); return }
        for side in [-1.0, 1.0] {
            if taxi { part(side * w / 2, 0.817, 0, 0.02, 0.064, 3.85, 0xd0ad5e) }
            part(side * (w / 2 - 0.048), base + (h - base) / 2, cab, 0.086, h - base, 0.14, car.color)
            part(side * w * 0.355, base - 0.14, d + 0.014, w * 0.2, 0.17, 0.041, 0xfff0c7)
            part(side * w * 0.355, 0.73, -d - 0.019, w * 0.2, 0.18, 0.046, car.braking ? 0xff3826 : 0x9d2825)
            for end in [-1.0, 1.0] {
                let u = side * w / 2, r = truck ? 0.81 : 0.664, k = truck ? (end > 0 ? 2.71 : -2.23) : end * d * 0.63
                func wheel(_ a: Double, _ l: Double, _ b: Double, _ color: UInt32) {
                    let x = car.x + car.v * a + car.u * k, z = car.z - car.u * a + car.v * k
                    p.soft.append(p.part(x, 0.051 + r / 2, z, l, b, l, color, car.angle + .pi / 2, .pi / 2))
                }
                wheel(u * 0.933, r, 0.245, tire)
                if distance < 65 { wheel(u + side * 0.057, r * 0.59, 0.036, 0xdbdedf) }
            }
        }
        if distance < 75 {
            part(0, 0.56, d + 0.025, 0.94, 0.2, 0.051, tire)
            part(0, 0.58, -d - 0.026, 0.38, 0.19, 0.064, 0xf2f1dc)
            if truck {
                part(0, 2.24, -d - 0.012, 0.058, 2.28, 0.04, 0x7e898d)
                part(0, 1.12, -d - 0.022, 2.13, 0.16, 0.05, 0xd6b435)
            }
        }
    }
}
