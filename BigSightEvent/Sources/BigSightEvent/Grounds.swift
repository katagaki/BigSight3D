import Foundation

struct Attendant {
    var x, y, z, angle: Double
    var seed: Int
    var gear: Gear
    var counter: Counter? = nil
    var visible = true, walking = false, phase = 0.0

    mutating func advance(_ minute: Double, _ speed: Double, _ winter: Bool) {
        guard let q = counter else { return }
        let clock = minute * 60 + q.offset, cycle = whole(clock / q.period)
        let t = (clock - Double(cycle) * q.period) / min(speed, q.period / 2.85)
        visible = q.row >= 0 || t < 2.53
        if !visible { return }
        let id = q.key + cycle + q.row
        if seed != id {
            seed = id
            gear = Gear(seed, winter: winter, load: haul(minute))
        }
        let a: Double, b: Double
        if q.row < 0 {
            (a, b) = Counter.exitOffset(t, q.side)
            angle = q.yaw + q.side * (.pi - min(1, t / 0.32) * .pi / 2 - .pi / 2 * clamp((t - 0.6) / 0.48, 0, 1))
            phase = t * 7.8
            walking = true
        } else {
            let f = clamp((t - 0.51 - 0.092 * Double(q.row)) / 0.88, 0, 1), ease = f * f * (3 - 2 * f)
            a = 0
            b = Counter.spacing * (Double(1 + q.row) - ease)
            phase = ease * 2 * .pi
            walking = f > 0 && f < 1
            angle = q.yaw + .pi
        }
        x = q.x + a * q.cosine + b * q.sine
        z = q.z - a * q.sine + b * q.cosine
    }
}

struct Counter {
    static let spacing = 0.81
    let row, key: Int
    let x, z, sine, cosine, yaw, side, period, offset: Double

    static func exitOffset(_ t: Double, _ side: Double) -> (Double, Double) {
        (side * min(1, t * 1.12), max(0, t - 0.72) * 0.97)
    }
}

final class Grounds {
    enum Kind: String, Decodable { case booth, van, tent, desk, work, wc }
    struct Site: Decodable {
        let kind: Kind
        let label: String
        let x, y, z, width, depth, angle, start: Double
        var end: Double
        let days: Int
    }
    private struct Plan: Decodable {
        let categories: [String: [Int]]
        let booths: [[Double]]
        let sites: [Site]
        let photos: [[Double]]
    }
    struct Plot {
        let site: Site
        let id: Int
        let yaw, sine, cosine: Double

        init(_ site: Site, _ id: Int) {
            self.site = site
            self.id = id
            yaw = site.angle * .pi / 180
            sine = sin(yaw)
            cosine = cos(yaw)
        }

        func world(_ u: Double, _ v: Double) -> (Double, Double) {
            (site.x + u * cosine + v * sine, site.z - u * sine + v * cosine)
        }
    }

    private static let plan: Plan = {
        let url = Bundle.module.url(forResource: "grounds", withExtension: "json")!
        return try! JSONDecoder().decode(Plan.self, from: Data(contentsOf: url))
    }()
    private static let categories = Dictionary(uniqueKeysWithValues: plan.categories.flatMap { name, ids in
        ids.map { ($0, name) }
    })
    private static let paints: [UInt32] = [0x204f9e, 0xad3766, 0x087c79, 0xe5752c, 0x6344a1, 0x2577ba, 0x3f8041, 0xb54137]
    private static let pastels: [UInt32] = [0xc1e5ff, 0xffbace, 0xa2ebdb, 0xffda8d, 0xe4d0ff, 0xb8e6fa, 0xdeeb9d, 0xffcc9e]
    let day: Int
    let close, photoClose: Double
    let plots: [Plot]
    private let cells: [Int: [Int]]

    init(day: Int) {
        self.day = day
        close = day == 3 ? 960 : 1020
        photoClose = day == 3 ? 960 : 990
        var plots: [Plot] = []
        for v in Self.plan.booths {
            let site = Site(kind: .booth, label: String(Int(v[0])), x: v[1], y: 15, z: v[2], width: v[3], depth: v[4], angle: v[5] * 90, start: 630, end: close, days: 3)
            plots.append(Plot(site, Int(v[0])))
        }
        for (i, var s) in Self.plan.sites.enumerated() where day <= s.days {
            s.end = min(close, s.end)
            plots.append(Plot(s, 4000 + i))
        }
        var cells: [Int: [Int]] = [:]
        for (i, p) in plots.enumerated() {
            let s = p.site
            let w = 0.31 + (abs(p.cosine) * s.width + abs(p.sine) * s.depth) / 2
            let d = 0.31 + (abs(p.cosine) * s.depth + abs(p.sine) * s.width) / 2
            for a in whole((s.x - w) / 8)...whole((s.x + w) / 8) {
                for b in whole((s.z - d) / 8)...whole((s.z + d) / 8) {
                    cells[a * 10000 + b, default: []].append(i)
                }
            }
        }
        self.plots = plots
        self.cells = cells
    }

    func present(_ s: Site, _ minute: Double) -> Bool {
        switch s.kind {
        case .booth, .work, .desk: return true
        default: return minute >= s.start - 30 && (s.end == close || minute < s.end + 15)
        }
    }

    func blocked(_ x: Double, _ z: Double, _ y: Double, _ minute: Double) -> Bool {
        guard let list = cells[whole(x / 8) * 10000 + whole(z / 8)] else { return false }
        for i in list {
            let p = plots[i], s = p.site
            if abs(s.y - y) > 1 || !present(s, minute) { continue }
            let a = x - s.x, b = z - s.z
            if abs(a * p.cosine - b * p.sine) < s.width / 2 + 0.3 && abs(a * p.sine + b * p.cosine) < s.depth / 2 + 0.3 { return true }
        }
        return false
    }

    typealias Label = (String, Double, Double, Double, Double, UInt32, Double) -> Void

    func prepare(_ painter: Painter, x: Double, z: Double, minute: Double, participants: Double, open: Openness,
                 roofed: Openness, label: Label) -> [Attendant] {
        let load = clamp(participants / 130000, 0.3, 1.8)
        var people: [Attendant] = []
        typealias Spot = (x: Double, y: Double, z: Double, index: Int)
        var occupied: [Int: [Spot]] = [:]
        var lanes: [(line: [Int], plot: Plot, lane: Int)] = []
        func reserve(_ spot: Spot) {
            occupied[whole(spot.x) * 10000 + whole(spot.z), default: []].append(spot)
        }
        func available(_ a: Double, _ y: Double, _ b: Double, skip: Int? = nil) -> Bool {
            if blocked(a, b, y, minute) || !open(a, b, y) { return false }
            let key = whole(a) * 10000 + whole(b)
            for i in -1...1 {
                for j in -1...1 {
                    guard let at = occupied[key + i * 10000 + j] else { continue }
                    for spot in at where spot.index != skip && abs(spot.y - y) < 1 {
                        let dx = spot.x - a, dz = spot.z - b
                        if dx * dx + dz * dz < 0.4 { return false }
                    }
                }
            }
            return true
        }
        @discardableResult func guest(_ a: Double, _ y: Double, _ b: Double, _ yaw: Double, _ seed: Int, _ role: Gear.Role = .visitor,
                                      _ vest: UInt32? = nil, _ cap: UInt32? = nil) -> Bool {
            if role != .staff {
                if !available(a, y, b) { return false }
                reserve((a, y, b, people.count))
            }
            var gear = Gear(seed, winter: painter.winter, load: role == .visitor ? haul(minute) : 0)
            gear.role = role
            gear.vest = vest
            gear.cap = cap
            if role == .costume || role == .staff { gear.backpack = 0 }
            people.append(Attendant(x: a, y: y, z: b, angle: yaw, seed: seed, gear: gear))
            return true
        }
        for p in plots {
            let s = p.site, range = hypot2(x - s.x, z - s.z)
            if range > (s.kind == .booth ? 108 : 410) || !present(s, minute) { continue }
            let k = (s.kind == .booth ? p.id + (p.id / 10) * 3 + p.id / 100 : p.id) % 8, seed = 1500000 + p.id * 100
            let color = Self.paints[k], live = minute >= s.start && minute < s.end
            painter.shade = roofed(s.x, s.y, s.z) ? 0 : 255
            build(painter, p, minute, range, live, color, Self.pastels[k], label)
            if s.kind == .work || s.kind == .wc || minute < s.start - 25 || minute >= s.end + 10 || range > 82 { continue }
            let n = s.kind == .van ? 1 : min(4, max(1, whole(s.width / 2.45)))
            for j in 0..<n {
                let u = ((Double(j) + 0.5) / Double(n) - 0.5) * s.width * 0.76
                let (a, b) = p.world(u, s.depth / 2 - (s.kind == .van ? 0.53 : 0.97))
                guest(a, s.y + (s.kind == .van ? 0.41 : 0), b, p.yaw, seed + j, .staff, s.kind == .booth ? color : 0x276097, s.kind == .booth ? nil : 0xef9f99)
            }
            if !live { continue }
            let scale = s.kind == .booth ? clamp((minute - s.start + 10) / 32, 0.25, 1) * clamp((s.end - minute) / 62, 0.12, 1) : 1
            let size = s.kind == .van ? 4 + 5 * noise(seed) : s.kind == .booth ? 1.4 + 0.65 * s.width + 5 * noise(seed) : 4
            for lane in 0..<n {
                let center = s.kind == .van ? 0.52 : ((Double(lane) + 0.5) / Double(n) - 0.5) * s.width * 0.74
                let u = center + 0.16 * (noise(seed + lane) - 0.5)
                var line: [Int] = []
                for j in stride(from: lane, to: rounded(size * load * scale), by: n) {
                    let (a, b) = p.world(u, s.depth / 2 + 0.68 + Double(line.count) * Counter.spacing)
                    if !guest(a, s.y, b, p.yaw + .pi, seed + 10 + j) { break }
                    line.append(people.count - 1)
                }
                if line.count > 1 { lanes.append((line, p, lane)) }
            }
        }
        for (i, v) in Self.plan.photos.enumerated() {
            let a = v[0], y = v[1], b = v[2]
            if minute < v[4] || minute >= photoClose || hypot2(a - x, b - z) > 90 { continue }
            let yaw = v[3] * Double.pi / 180, seed = 2200000 + i * 97
            let n = min(6, max(1, rounded(v[5] * load)))
            typealias Camera = (Double, Double, Double, Int)
            var group: (x: Double, z: Double, cameras: [Camera])?
            let spots: [(Double, Double)] = [(0, 0), (1.6, 0), (-1.6, 0), (0, -2.2), (0, 2.2), (3.2, 0), (-3.2, 0), (2.4, -2.4), (-2.4, -2.4)]
            for (u, v) in spots {
                let x = a + u * cos(yaw) + v * sin(yaw), z = b - u * sin(yaw) + v * cos(yaw)
                if !available(x, y, z) { continue }
                var cameras: [Camera] = []
                for j in 0..<n {
                    let t = yaw + (Double(j) - Double(n - 1) / 2) * 0.32, d = 3.15 + noise(seed + j) * 1.2
                    let px = x + sin(t) * d, pz = z + cos(t) * d
                    if available(px, y, pz) { cameras.append((px, pz, t + .pi, seed + j + 1)) }
                }
                if cameras.count > (group?.cameras.count ?? 0) { group = (x, z, cameras) }
                if cameras.count == n { break }
            }
            guard let group else { continue }
            guest(group.x, y, group.z, yaw, seed, .costume, Self.paints[i % 8], Self.pastels[(i + 3) % 8])
            for (x, z, angle, id) in group.cameras { guest(x, y, z, angle, id, .camera) }
        }
        for (line, p, lane) in lanes {
            let first = people[line[0]], key = 8000000 + p.id * 16384 + lane * 4096
            let period = (p.site.kind == .van ? 29.0 : 17.0) + 13 * noise(key + 1), offset = noise(key + 2) * period
            let preferred: Double = noise(key) < 0.5 ? -1 : 1
            for side in [preferred, -preferred] {
                var path: [Spot] = []
                for j in 1...12 {
                    let (a, b) = Counter.exitOffset(Double(j) * 0.212, side)
                    let u = first.x + a * p.cosine + b * p.sine, v = first.z - a * p.sine + b * p.cosine
                    if !available(u, first.y, v, skip: line[0]) { break }
                    path.append((u, first.y, v, -1))
                }
                if path.count < 12 { continue }
                path.forEach(reserve)
                for (j, index) in line.enumerated() {
                    let row = j == line.count - 1 ? -1 : j
                    people[index].counter = Counter(row: row, key: key, x: first.x, z: first.z, sine: p.sine, cosine: p.cosine,
                                                    yaw: p.yaw, side: side, period: period, offset: offset)
                }
                break
            }
        }
        for i in people.indices { people[i].advance(minute, 1, painter.winter) }
        painter.shade = 255
        return people
    }

    private func build(_ painter: Painter, _ p: Plot, _ minute: Double, _ range: Double, _ live: Bool, _ color: UInt32, _ light: UInt32, _ plate: Label) {
        let s = p.site, w = s.width, d = s.depth, front = s.depth / 2
        let paper: UInt32 = 0xf6f3eb, ink: UInt32 = 0x222a38, frame: UInt32 = 0x707885
        let label = day == 3 && minute >= 810 && s.kind == .van && s.x == 400 ? "年越しそば" : s.label
        let far = range > 49
        func part(_ a: Double, _ b: Double, _ c: Double, _ width: Double, _ height: Double, _ depth: Double, _ tint: UInt32) {
            let (x, z) = p.world(a, c)
            painter.box(x, s.y + b, z, width, height, depth, tint, p.yaw)
        }
        func sign(_ text: String, _ a: Double, _ b: Double, _ c: Double, _ width: Double, _ tint: UInt32, _ turn: Double = 0) {
            if range >= 92 { return }
            let (x, z) = p.world(a, c)
            plate(text, x, s.y + b, z, width, tint, p.yaw + turn)
        }
        func poster(_ i: Int, _ a: Double, _ b: Double, _ c: Double, _ width: Double, _ turn: Double = 0) {
            let (x, z) = p.world(a, c)
            painter.printArt((p.id * 13 + i * 5) % 24, x, s.y + b, z, width, p.yaw + turn)
        }
        switch s.kind {
        case .work:
            for a in [-w * 0.44, 0, w * 0.44] { part(a, 0.55, 0, 0.09, 1.1, 0.43, frame) }
            for h in [0.38, 0.88] { part(0, h, 0, w, 0.18, 0.08, 0xf3ba2c) }
            for i in -5...5 { part(0.53 * Double(i), 0.88, 0.05, 0.22, 0.18, 0.02, ink) }
            part(0, 1.29, 0, 2.25, 0.78, 0.07, paper)
            sign(label, 0, 1.29, 0.043, 2.19, 0x963c31)
        case .wc:
            part(0, 1.12, 0, w, 2.24, d, 0x467c89)
            part(0, 2.32, 0, w + 0.12, 0.17, d + 0.1, paper)
            for i in -2...2 {
                let u = Double(i) * 1.2
                part(u, 1.11, front, 0.97, 2.09, 0.052, 0x71a6b5)
                part(u, 1.82, front + 0.03, 0.43, 0.24, 0.03, paper)
                if !far { part(u + 0.35, 1.04, front + 0.07, 0.05, 0.22, 0.075, ink) }
            }
            sign(label, 0, 2.62, front, 1.68, 0x1e6276)
            part(0, 2.56, front - 0.055, 1.73, 0.74, 0.08, paper)
        case .booth:
            let small = w < 2, tall = w >= 6 || d > 7
            let h = small ? 2.38 : tall ? 4.1 + 0.35 * Double(p.id % 3) : 3.16, lip = small ? 0.41 : 0.85
            part(0, 0.048, 0, w, 0.096, d, p.id % 2 == 1 ? 0x525562 : 0x393c4a)
            part(0, h * 0.46, -front + 0.12, w - 0.1, h * 0.92, 0.18, color)
            let topic = Self.categories[p.id] ?? "展示・物販", high = small ? 1.02 : 1.42
            let index = (p.id + (p.id / 10) * 3 + p.id / 100) % 8
            part(0, h - 0.11, 0, w, 0.22, d, ink)
            part(0, h - 0.234, 0, w - 0.25, 0.039, d - 0.32, light)
            part(0, h - 0.49, -front + 0.084, w - 0.15, 0.71, 0.172, color)
            if !far {
                sign(label, 0, h - 0.49, -front - 0.025, min(1.75, w * 0.8), color, .pi)
                let panels = min(5, max(1, rounded(w / 2.4)))
                for j in 0..<panels {
                    let u = w * ((Double(j) + 0.5) / Double(panels) - 0.5), b = w * 0.77 / Double(panels)
                    let k = (index + j + 1) % 8
                    part(u, high, -front + 0.014, b, high * 1.21, 0.042, Self.pastels[k])
                    poster(j, u, high, -front - 0.022, min(b * 0.92, high * 0.86), .pi)
                    if j == 0 && !small && range < 30 { sign(topic, u, high * 0.236, -front - 0.029, min(b * 0.85, 1.02), color, .pi) }
                }
            }
            if tall {
                let u = w * 0.5 - 0.64, base = h + 0.88
                part(u, base, -0.03, 1.21, 1.86, 0.24, color)
                part(u, h + 0.11, -0.03, 1.26, 0.22, 0.28, light)
                part(u, h + 1.76, -0.03, 1.25, 0.12, 0.28, light)
                sign(label, u, base + 0.24, 0.11, 1.17, color)
                sign(label, u, base + 0.24, -0.17, 1.17, color, .pi)
                sign("C109", u, base - 0.32, 0.11, 0.87, ink)
                sign("C109", u, base - 0.32, -0.17, 0.87, ink, .pi)
            }
            for t in [-1.0, 1] {
                part(t * (w * 0.5 - 0.08), h * 0.47, front - 0.18, 0.13, h * 0.94, 0.16, frame)
                part(t * (w * 0.5 - 0.075), h * 0.45, -d * 0.19, 0.15, h * 0.90, d * 0.62, p.id % 2 == 1 ? paper : light)
                part(t * (w * 0.5 - 0.078), h - 0.49, 0, 0.172, 0.68, d, color)
                if !far {
                    let slots = min(5, max(1, rounded(d / 2.25)))
                    for j in 0..<slots {
                        let v = d * ((Double(j) + 0.5) / Double(slots) * 0.59 - 0.49), side = w * 0.5
                        let k = (index + j + 2) % 8, b = d * 0.51 / Double(slots)
                        part(t * (side + 0.014), high, v, 0.028, high * 1.21, b, Self.pastels[k])
                        poster(j + 6, t * (side + 0.038), high, v, min(b * 0.91, high * 0.86), t * .pi / 2)
                        if j == 0 && !small && range < 30 { sign(topic, t * (side + 0.043), high * 0.236, v, min(b * 0.85, 1.02), color, t * .pi / 2) }
                    }
                    sign(label, t * (w * 0.5 + 0.043), h - 0.49, 0, min(1.76, d * 0.86), color, t * .pi / 2)
                }
            }
            part(0, h - lip / 2 - 0.065, front - 0.13, w - 0.025, lip, 0.27, color)
            part(0, h - lip - 0.095, front - 0.08, w, 0.06, 0.23, light)
            sign(label, 0, h - lip / 2 - 0.06, front + 0.018, min(w * 0.85, lip * 2.82), color)
            let span = w * (small ? 0.88 : 0.78)
            part(0, 0.53, front - 0.32, span, 0.88, 0.56, paper)
            part(0, 0.46, front - 0.027, span, 0.46, 0.036, color)
            part(0, 1, front - 0.32, span + 0.07, 0.09, 0.63, ink)
            if far { return }
            let n = min(7, max(1, whole(w / 1.4)))
            for i in 0..<n {
                let a = ((Double(i) + 0.5) / Double(n) - 0.5) * w * 0.86, k = (p.id + i) % 8, b = w * 0.72 / Double(n)
                part(a, 1.7, -front + 0.2, b, 2.12, 0.055, Self.pastels[k])
                poster(i + 3, a, 1.7, -front + 0.238, min(b * 0.91, 1.47))
                if !live { continue }
                part(a * 0.84, 1.12, front - 0.27, 0.28, 0.15, 0.3, Self.pastels[k])
                part(a * 0.84, 1.2, front - 0.27, 0.29, 0.022, 0.31, Self.paints[k])
                if !small {
                    part(a * 0.84 + 0.29, 1.24, front - 0.29, 0.21, 0.38, 0.08, light)
                    if range < 24 { poster(i + 3, a * 0.84 + 0.29, 1.26, front - 0.242, 0.205) }
                }
            }
            if tall {
                part(0, 2.26, -front + 0.38, w * 0.76, 1.9, 0.21, ink)
                part(0, 2.26, -front + 0.5, w * 0.73, 1.71, 0.04, light)
                part(0, 2.26, -front + 0.53, w * 0.65, 0.87, 0.025, color)
                sign(topic, 0, 2.26, -front + 0.55, 2.47, color)
            }
            if live {
                sign(topic, 0, 0.47, front + 0.015, min(span * 0.77, 1.12), color)
                if !small {
                    part(span * 0.39, 1.28, front - 0.48, 0.048, 0.5, 0.05, frame)
                    part(span * 0.39, 1.56, front - 0.48, 0.79, 0.58, 0.06, paper)
                    sign("お品書き", span * 0.39, 1.67, front - 0.437, 0.74, ink)
                    for j in 0..<3 { part(span * 0.39, 1.49 - 0.072 * Double(j), front - 0.444, 0.61, 0.029, 0.018, frame) }
                }
            }
            if !live { sign(minute < s.start ? "準備中" : "本日終了", 0, 0.49, front + 0.01, min(1.2, w * 0.7), ink) }
        case .van:
            func contact(_ a: Double, _ c: Double, _ width: Double, _ depth: Double) {
                let (x, z) = p.world(a, c)
                painter.shadows.append(painter.part(x, s.y + 0.045, z, width, 1, depth, 0, p.yaw))
            }
            contact(0, 0, w * 1.45, d * 1.85)
            part(0, 0.53, 0, w, 0.36, d, ink)
            part(0.65, 0.835, 0, w - 1.32, 0.61, d, paper)
            part(0.65, 2.425, 0, w - 1.32, 0.45, d, paper)
            part(0.65, 1.68, -front + 0.06, w - 1.32, 1.08, 0.12, paper)
            for t in [-1.0, 1] { part(0.65 + t * 1.77, 1.68, 0, 0.24, 1.08, d, paper) }
            part(-1.89, 1.28, 0, 1.28, 1.51, d - 0.1, color)
            part(-1.9, 1.78, 0, 1.31, 0.7, d - 0.06, 0x36495d)
            part(-1.89, 2.18, 0, 1.32, 0.14, d, paper)
            for a in [-1.72, 1.58] {
                for t in [-1.0, 1] {
                    contact(a, t * (front - 0.07), 1.04, 0.78)
                    func tire(_ v: Double, _ r: Double, _ b: Double, _ tint: UInt32) {
                        let (x, z) = p.world(a, t * v)
                        painter.far.append(painter.part(x, s.y + 0.37, z, r, b, r, tint, p.yaw, .pi / 2))
                    }
                    tire(front - 0.07, 0.74, 0.23, ink)
                    tire(front + 0.06, 0.4, 0.06, frame)
                    tire(front + 0.096, 0.19, 0.04, paper)
                }
            }
            part(0.66, 2.71, 0, 3.94, 0.18, d + 0.1, color)
            if !live { part(0.65, 1.71, front, 3.25, 1.12, 0.045, frame) }
            part(0.65, 1.11, front + 0.15, 3.58, 0.1, 0.46, color)
            if live {
                part(0.65, 2.31, front + 0.36, 3.6, 0.09, 0.82, paper)
                for j in -5...5 { part(0.65 + 0.32 * Double(j), 2.24, front + 0.76, 0.32, 0.14, 0.06, j % 2 != 0 ? paper : color) }
                for j in 0..<5 { part(1.08 + Double(j) * 0.23, 1.3, front + 0.15, 0.13, 0.29, 0.13, Self.pastels[(j + p.id) % 8]) }
            }
            part(0.65, 3.12, front - 0.1, 2.42, 0.86, 0.11, color)
            sign(label, 0.65, 3.12, front - 0.034, 2.38, color)
            part(-1.89, 1.24, front - 0.036, 1.18, 0.53, 0.04, color)
            part(-1.55, 1.42, front + 0.015, 0.2, 0.055, 0.06, frame)
            part(-1.99, 1.83, front - 0.014, 0.065, 0.68, 0.06, paper)
            for side in [-1.0, 1] {
                part(-2.52, 0.81, side * (front - 0.16), 0.18, 0.26, 0.34, 0xffdf93)
                part(2.55, 0.57, side * (front - 0.2), 0.04, 0.14, 0.28, 0xc5382a)
                if !far {
                    part(-2.36, 1.99, side * (front + 0.056), 0.06, 0.047, 0.23, ink)
                    part(-2.36, 1.87, side * (front + 0.16), 0.1, 0.31, 0.19, ink)
                    part(-2.30, 1.87, side * (front + 0.16), 0.025, 0.26, 0.15, frame)
                }
            }
            part(-2.5, 0.55, 0, 0.19, 0.19, d + 0.04, frame)
            if !far {
                part(-2.54, 1.07, 0, 0.055, 0.54, 1.25, ink)
                for j in 0..<4 { part(-2.57, 0.86 + Double(j) * 0.13, 0, 0.027, 0.035, 1.21, frame) }
                part(-2.61, 0.58, 0, 0.04, 0.19, 0.38, paper)
                part(-0.5, 2.91, -0.25, 0.84, 0.23, 1.16, paper)
                part(-0.5, 3.03, -0.25, 0.66, 0.025, 0.91, frame)
            }
            for edge in [-1.14, 2.43] { part(edge, 1.75, front, 0.076, 1.74, 0.06, frame) }
            if live {
                part(-0.61, 1.43, front + 0.11, 0.6, 0.54, 0.07, ink)
                for j in 0..<3 { part(-0.61, 1.55 - 0.11 * Double(j), front + 0.16, 0.4, 0.05, 0.02, paper) }
            }
        case .desk, .tent:
            let h = s.kind == .tent ? 2.65 : 2.32
            part(0, h, 0, w, 0.26, d, paper)
            part(0, h + 0.19, 0, w * 0.93, 0.13, d * 0.67, paper)
            part(0, h + 0.31, 0, w * 0.87, 0.12, d * 0.33, paper)
            part(0, h - 0.19, front - 0.07, w, 0.23, 0.15, color)
            for a in [-1.0, 1] { for b in [-1.0, 1] { part(a * (w * 0.5 - 0.1), h / 2, b * (front - 0.1), 0.065, h, 0.065, frame) } }
            part(0, 0.48, front - 0.43, w * 0.84, 0.94, 0.61, 0xdbdfe5)
            part(0, 0.98, front - 0.43, w * 0.86, 0.08, 0.66, color)
            sign(label, 0, h - 0.04, front + 0.048, 2.36, color)
            part(0, h - 0.04, front, 2.41, 0.84, 0.064, paper)
            if label == "宅配便" {
                for j in 0..<7 {
                    let c = Double(j % 3 - 1), v = 0.26 + Double(j / 3) * 0.51
                    part(c * 0.65, v, -0.92, 0.62, 0.5, 0.56, 0xc2905f)
                    part(c * 0.65, v, -0.635, 0.075, 0.51, 0.02, 0xe2bd8c)
                }
            }
        }
    }
}
