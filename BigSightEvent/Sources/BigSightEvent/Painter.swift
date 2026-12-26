import Foundation

// One box, cylinder or limb. Matches Part in Shaders.swift.
struct Part {
    var x, y, z, yaw: Float
    var w, h, d, pitch: Float
    var color: UInt32
}

// One distant person drawn as a single mesh. Matches Figure in Shaders.swift.
struct Figure {
    var x, y, z, yaw: Float
    var width, height: Float
    var top, face, hair, legs: UInt32
}

struct Sign {
    var x, y, z, width: Float
    var color: UInt32
    var slice: UInt32
    var yaw: Float = 10
}

struct Look {
    var width, height: Float
    var top, face, hair, legs: UInt32
    var backpack: Bool

    init(_ seed: Int, winter: Bool) {
        func r(_ k: Int) -> Double { noise(seed * 37 + k) }
        let gear = Gear(seed, winter: winter, load: 0)
        width = Float(gear.width)
        height = Float(0.88 + 0.2 * r(7))
        top = Palette.pick(winter ? Palette.coats : Palette.shirts, r(1))
        face = Palette.pick(Palette.skins, r(3))
        hair = Palette.pick(Palette.hair, r(4))
        legs = Palette.pick(winter ? Palette.legs : Palette.light, r(2))
        backpack = gear.backpack > 0
    }

    static func steward(_ seed: Int, winter: Bool) -> Look {
        var look = Look(seed, winter: winter)
        look.top = 0xf2c230
        look.hair = 0xf08cae
        look.backpack = false
        return look
    }
}

enum Palette {
    static let coats: [UInt32] = [0x15161a, 0x1a1b20, 0x1c1d22, 0x202126, 0x17191f, 0x24252a, 0x1c232c, 0x263449, 0x2b303b, 0x33353a, 0x3a3c34, 0x454153, 0x4a4037, 0x6f5c48, 0x8d8d8c, 0xb79e81, 0xdacfc0, 0x7b393d, 0x31616a]
    static let scarves: [UInt32] = [0x974344, 0xbd8948, 0x345876, 0x667365, 0xd2bfb0, 0x44434a]
    static let hair: [UInt32] = [0x231c20, 0x362725, 0x46322c, 0x19191e, 0x60433c, 0x282328]
    static let skins: [UInt32] = [0xeac1a1, 0xc99070, 0xdba887, 0xf0cdb1, 0x996950]
    static let legs: [UInt32] = [0x1b1c21, 0x252631, 0x22242b, 0x344359, 0x2d3a4d, 0x4d4542, 0x303036]
    static let shirts: [UInt32] = [0xf1efea, 0xe9e6dc, 0x26282e, 0x1c1f26, 0x8fa9bd, 0xb9c7b0, 0xd8b9a6, 0x3f5872, 0xc9c9cc, 0x7d3c42, 0xe3cf9b, 0x5b6b63]
    static let light: [UInt32] = [0x3b4a63, 0x9a8f7c, 0x2b2d34, 0x6d7580]
    static let bags: [UInt32] = [0xe4d7be, 0x76465e, 0xd1e5ee, 0xe2bd82, 0x466489, 0xf1efdf]
    static let covers: [UInt32] = [0xfeaecc, 0x5fcace, 0x747ecc, 0xf79a62, 0xede1c5]
    static func pick(_ list: [UInt32], _ r: Double) -> UInt32 { list[Int(r * Double(list.count))] }
}

final class Painter {
    enum Pose { case stand, walk, sit, ground }
    enum Batch { case soft, hard, far, shadows }

    var soft: [Part] = [], hard: [Part] = [], far: [Part] = [], shadows: [Part] = [], cones: [Part] = []
    // Standing, sitting on the ground, and the same two again for the furthest people.
    var figures: [[Figure]] = [[], [], [], []]
    var signs: [Sign] = []
    var winter = true
    var band: UInt32 = 0xe85881
    // Share of daylight reaching the next parts, from 0 under a roof to 255 outdoors.
    var shade: UInt32 = 255

    func reset() {
        soft.removeAll(keepingCapacity: true)
        hard.removeAll(keepingCapacity: true)
        far.removeAll(keepingCapacity: true)
        shadows.removeAll(keepingCapacity: true)
        cones.removeAll(keepingCapacity: true)
        for i in figures.indices { figures[i].removeAll(keepingCapacity: true) }
        signs.removeAll(keepingCapacity: true)
    }

    func part(_ x: Double, _ y: Double, _ z: Double, _ w: Double, _ h: Double, _ d: Double, _ color: UInt32, _ yaw: Double = 0, _ pitch: Double = 0) -> Part {
        Part(x: Float(x), y: Float(y), z: Float(z), yaw: Float(yaw), w: Float(w), h: Float(h), d: Float(d), pitch: Float(pitch), color: color | shade << 24)
    }

    @inline(__always) private func add(_ batch: Batch, _ part: Part) {
        switch batch {
        case .soft: soft.append(part)
        case .hard: hard.append(part)
        case .far: far.append(part)
        case .shadows: shadows.append(part)
        }
    }

    func box(_ x: Double, _ y: Double, _ z: Double, _ w: Double, _ h: Double, _ d: Double, _ color: UInt32, _ yaw: Double = 0) {
        hard.append(part(x, y, z, w, h, d, color, yaw))
    }

    func printArt(_ id: Int, _ x: Double, _ y: Double, _ z: Double, _ width: Double, _ yaw: Double, flat: Bool = false) {
        signs.append(Sign(x: Float(x), y: Float(y), z: Float(z), width: Float(width), color: 0xffffff,
                          slice: UInt32((flat ? 288 : 256) + id), yaw: Float(yaw)))
    }

    func figure(_ x: Double, _ y: Double, _ z: Double, _ angle: Double, _ look: Look, ground: Bool, furthest: Bool) {
        let marks: UInt32 = (look.backpack ? 255 : 0) << 24
        figures[(ground ? 1 : 0) + (furthest ? 2 : 0)].append(
            Figure(x: Float(x), y: Float(y), z: Float(z), yaw: Float(angle), width: look.width, height: ground ? 1 : look.height,
                   top: look.top | shade << 24, face: look.face, hair: look.hair | marks, legs: look.legs))
    }

    func person(_ x: Double, _ y: Double, _ z: Double, _ angle: Double, _ seed: Int, _ phase: Double, _ pose: Pose, detail: Bool, time: Double, gear: Gear) {
        func r(_ k: Int) -> Double { noise(seed * 37 + k) }
        let winter = self.winter
        let coat = gear.vest ?? Palette.pick(winter ? Palette.coats : Palette.shirts, r(1)), trousers = Palette.pick(winter ? Palette.legs : Palette.light, r(2))
        let skin = Palette.pick(Palette.skins, r(3)), locks = (gear.role == .costume ? gear.cap : nil) ?? Palette.pick(Palette.hair, r(4)), accent = Palette.pick(Palette.scarves, r(5))
        let width = gear.width, padding = gear.padding, backpack = gear.backpack, left = gear.left, right = gear.right
        let ground = pose == .ground, seated = pose == .sit || ground, walking = pose == .walk
        let costume = gear.role == .costume, camera = gear.role == .camera, staff = gear.role == .staff
        let aim = camera ? 0.5 + 0.5 * tanh(4 * sin(time * 1.2 + Double(seed))) : 0
        let phone = gear.role == .visitor && !walking && (ground ? r(6) < 0.62 : !seated && r(6) < 0.38 && left == nil && right == nil)
        let height = seated ? 1 : 0.88 + 0.2 * r(7)
        let stride = walking ? sin(phase) * 0.235 : 0
        let s = sin(angle), c = cos(angle)

        func put(_ batch: Batch, _ a: Double, _ b: Double, _ e: Double, _ w: Double, _ h: Double, _ d: Double, _ tint: UInt32, _ pitch: Double = 0, _ turn: Double = 0) {
            let u = a * width
            add(batch, part(x + u * c + e * s, y + b * height, z - u * s + e * c, w * width, h * height, d, tint, angle + turn, pitch))
        }
        let body: Batch = .soft, solid: Batch = detail ? .hard : .far

        if !seated {
            for side in [-1.0, 1] {
                guard let bag = side > 0 ? right : left else { continue }
                let size = bag.size, span = bag.span, at = 0.075 - side * stride * 0.83, y = 0.69 - 0.16 * size
                put(solid, 0.30 * side, y, at, 0.156 * size, 0.32 * size, 0.34 * span, Palette.pick(Palette.bags, r(side > 0 ? 34 : 32)))
                if detail {
                    for h in [-1.0, 1] { put(.soft, 0.285 * side, 0.77, at + h * 0.053, 0.015, 0.20, 0.015, 0x776251, -h * 0.58) }
                    put(.hard, side * (0.302 + 0.078 * size), y, at, 0.008, 0.15 * size, 0.26 * span, accent)
                }
            }
        }
        if !detail {
            let level = ground ? -0.63 : seated ? -0.36 : 0
            put(.far, 0, 1.09 + level, 0, 0.49 + padding * 0.4, 0.71, 0.34 + padding, coat)
            put(.far, 0, 1.54 + level, 0.02, 0.22, 0.26, 0.23, skin)
            put(.far, 0, 1.62 + level, -0.01, 0.24, 0.18, 0.25, locks)
            if !seated {
                if backpack > 0 { put(.far, 0, 1.1, -0.22, 0.35 * backpack, 0.47 * backpack, 0.21 * backpack, 0x242833) }
                for h in [-1.0, 1] { put(.far, 0.1 * h, 0.43, h * stride, 0.164, 0.85, 0.19, trousers, -h * stride) }
            }
            if ground {
                put(.far, 0, 0.24, 0.27, 0.4, 0.44, 0.42, trousers)
                if backpack > 0 { put(.far, 0, 0.22, -0.31, 0.35 * backpack, 0.42 * backpack, 0.2 * backpack, 0x242833) }
            }
            return
        }
        let sway = walking ? 0.018 * abs(cos(phase)) : 0.008 * sin(time * 2 + Double(seed)), shorts = !winter && !costume && r(18) < 0.38
        if !seated || ground { put(.shadows, 0, 0.018, ground ? 0.12 : 0, 0.82, 1, 1, 0) }
        let hip = ground ? 0.2 : seated ? 0.53 : 0.89 + sway, shoulder = hip + 0.49, long = winter && !costume && r(9) < 0.36 && !seated
        put(body, 0, hip + 0.21 - (long ? 0.1 : 0), 0, 0.423, long ? 0.85 : 0.63, 0.325 + padding * 0.65, coat)
        if winter && !costume {
            put(body, 0, shoulder + 0.045, 0, 0.32, 0.16, 0.31, accent)
            if padding > 0.074 { for i in 0..<4 { put(body, 0, hip + 0.005 + Double(i) * 0.14, 0, 0.46, 0.18, 0.415, coat) } }
        }
        let head = shoulder + 0.2, tilt = phone ? (ground ? 0.42 : 0.27) : 0.02, turn = camera ? 0 : (r(10) - 0.5) * 0.78 + 0.12 * sin(time * 0.9 + Double(seed))
        let st = sin(tilt), ct = cos(tilt), sn = sin(turn), cs = cos(turn)
        func face(_ a: Double, _ b: Double, _ c: Double, _ w: Double, _ h: Double, _ d: Double, _ color: UInt32, _ pitch: Double = 0, _ batch: Batch = .soft) {
            let depth = b * st + c * ct
            put(batch, a * cs + depth * sn, head + b * ct - c * st, 0.035 + depth * cs - a * sn, w, h, d, color, tilt + pitch, turn)
        }
        face(0, 0, 0, 0.205, 0.268, 0.227, skin)
        face(0, 0.081, -0.031, 0.238, 0.178, 0.26, locks)
        let style = r(11)
        face(0, -0.005, -0.088, 0.218, style < 0.28 ? 0.36 : 0.2, 0.142, locks)
        if !costume && style < 0.28 {
            for s in [-1.0, 1] { face(s * 0.097, -0.046, -0.025, 0.058, 0.263, 0.142, locks, 0.08) }
        } else if !costume && style < 0.42 {
            face(0, 0.006, -0.156, 0.084, 0.072, 0.075, accent)
            face(0, -0.08, -0.188, 0.101, 0.237, 0.107, locks, 0.29 + 0.07 * cos(phase))
        } else if style > 0.58 {
            face(0.044, 0.069, 0.066, 0.146, 0.08, 0.089, locks, -0.12)
        }
        let glasses = !phone && r(14) < 0.45
        if glasses { face(0, 0.009, 0.116, 0.05, 0.01, 0.012, 0x383333, 0, .hard) }
        if !costume && r(16) < 0.42 {
            face(0, -0.046, 0.094, 0.182, 0.104, 0.075, 0xe5e4de, 0.13)
        } else {
            face(0, -0.025, 0.109, 0.029, 0.039, 0.026, skin)
            face(0, -0.063, 0.096, 0.046, 0.008, 0.014, 0x985f55)
        }
        func cuff(_ x: Double, _ y: Double, _ z: Double, _ dy: Double, _ dz: Double) {
            let pitch = atan2(dz, dy)
            put(.soft, x, y + 0.063 * cos(pitch), z + 0.063 * sin(pitch), 0.15 + padding * 0.35, 0.045, 0.169 + padding * 0.49, band, pitch)
        }
        let pack = backpack > 0 && !seated
        if backpack > 0 && ground { put(body, 0.02, 0.24 * backpack, -0.33, 0.35 * backpack, 0.47 * backpack, 0.21 * backpack, 0x242833, -0.12) }
        if pack { put(body, 0, hip + 0.21, -0.215 - padding * 0.3, 0.346 * backpack, 0.475 * backpack, 0.217 * backpack, 0x242833) }
        for side in [-1.0, 1] {
            let a = side * 0.102, step = side * stride, lift = walking ? max(0, -side * cos(phase)) * 0.095 : 0
            let foot = ground ? 0.46 : seated ? 0.39 : step + (r(side > 0 ? 14 : 12) - 0.5) * 0.09
            let knee = ground ? 0.25 : seated ? 0.39 : step * 0.5 + 0.035 + lift, mid = ground ? 0.47 : seated ? 0.49 : 0.46 + lift * 0.42
            put(body, a, (hip + mid) / 2, knee / 2, 0.174, hypot2(hip - mid, knee) + 0.115, 0.19, trousers, -atan2(knee, hip - mid))
            put(body, a, (mid + lift + 0.08) / 2, (knee + foot) / 2, 0.143, mid - lift + 0.015, 0.143, shorts ? skin : trousers, atan2(knee - foot, mid - lift - 0.08))
            put(body, a, 0.065 + lift, foot + 0.048, 0.145, 0.122, 0.274, 0x292930)
            let arm = side * ((side > 0 ? right : left) != nil && !seated ? 0.265 : 0.205), bend = phone || seated
            let elbow = bend ? 0.04 : -step * 0.38, hand = bend ? 0.29 : 0.075 - step * 0.83, handY = shoulder - (phone ? 0.16 : seated ? 0.27 : 0.53)
            if camera || staff && side == 1 || costume && side == (seed % 2 == 1 ? 1 : -1) {
                let wave = sin(time * 2 + Double(seed))
                let rise = costume ? 0.3 + 0.05 * wave : camera ? -0.23 + 0.395 * aim : -0.15 + 0.055 * wave
                let eh = costume ? 0.06 : camera ? -0.25 + 0.16 * aim : -0.25
                let ec = costume ? 0.15 : camera ? 0.17 + 0.095 * aim : 0.11
                let reach = camera ? 0.35 : costume ? 0.24 : 0.39
                put(body, arm, shoulder + eh / 2, ec / 2, 0.127, hypot2(eh, ec) + 0.1, 0.14, coat, -atan2(ec, -eh))
                put(body, camera ? side * 0.16 : arm, shoulder + (eh + rise) / 2, (ec + reach) / 2, 0.114, hypot2(rise - eh, reach - ec) + 0.07, 0.13, coat, -atan2(reach - ec, eh - rise))
                put(body, camera ? side * 0.108 : arm, shoulder + rise, reach, 0.09, 0.105, 0.093, skin)
                if !staff && side == 1 { cuff(camera ? 0.145 : arm, shoulder + rise, reach, eh - rise, ec - reach) }
            } else {
                put(body, arm, shoulder - 0.12, elbow / 2, 0.133 + padding * 0.35, 0.38, 0.157 + padding * 0.5, coat, -atan2(elbow, 0.26))
                put(body, phone ? side * 0.19 : arm, (shoulder - 0.27 + handY) / 2, (elbow + hand) / 2, 0.125 + padding * 0.32, 0.32, 0.14 + padding * 0.5, winter ? coat : skin, atan2(elbow - hand, shoulder - 0.27 - handY))
                put(body, phone ? side * 0.16 : arm, handY, hand, 0.088, 0.122, 0.09, skin)
                if !staff && side == 1 && pose != .sit { cuff(phone ? 0.19 : arm, handY, hand, shoulder - 0.27 - handY, elbow - hand) }
            }
            put(.hard, a, 0.024 + lift, foot + 0.05, 0.14, 0.033, 0.264, 0xb3aba1)
            if pack { put(body, side * 0.125, shoulder - 0.125, 0.105 + padding * 0.45, 0.051, 0.33, 0.06, 0x292d38, -0.12) }
            if glasses { face(side * 0.052, 0.008, 0.111, 0.073, 0.035, 0.016, 0x484244, 0, .hard) }
            else { face(side * 0.042, 0.009, 0.102, 0.016, 0.018, 0.015, 0x312831) }
        }
        if costume {
            let trim: UInt32 = seed % 3 == 0 ? 0xffca66 : 0xfff6e9
            put(body, 0, hip + 0.12, 0, 0.46, 0.08, 0.36, trim)
            put(.hard, 0, hip + 0.12, 0.185, 0.104, 0.112, 0.025, 0xb77b36)
            put(body, 0, hip + 0.39, 0.167, 0.23, 0.12, 0.075, trim)
            put(body, 0, hip + 0.404, 0.213, 0.068, 0.075, 0.032, locks)
            if seed % 2 == 1 {
                put(body, 0, hip - 0.03, 0, 0.56, 0.31, 0.44, coat)
                put(body, 0, hip - 0.138, 0, 0.596, 0.09, 0.46, trim)
                for side in [-1.0, 1] {
                    put(body, 0.129 * side, head + 0.02, -0.046, 0.12, 0.155, 0.133, locks)
                    put(body, 0.169 * side, head - 0.19, -0.118, 0.14, 0.46, 0.136, locks, 0.24)
                    put(body, 0.155 * side, head - 0.005, -0.086, 0.14, 0.053, 0.132, trim)
                }
            } else {
                put(.hard, 0, hip + 0.04, -0.25, 0.53, 0.93, 0.105, coat, 0.16)
                put(.hard, 0, hip - 0.397, -0.325, 0.55, 0.07, 0.118, trim, 0.16)
                for side in [-1.0, 1] { put(body, side * 0.19, shoulder - 0.035, 0, 0.19, 0.144, 0.334, trim) }
                put(body, 0, head + 0.139, 0, 0.303, 0.092, 0.324, coat)
                put(body, 0, head + 0.192, 0, 0.255, 0.114, 0.265, trim)
            }
        }
        if camera {
            let h = shoulder - 0.226 + 0.395 * aim
            put(.hard, 0, h, 0.326, 0.205, 0.148, 0.106, 0x161822)
            put(.hard, 0.023, h, 0.447, 0.116, 0.112, 0.205, 0x252b31)
            put(.hard, 0.023, h, 0.55, 0.097, 0.094, 0.025, 0x496173)
            put(.hard, -0.037, h + 0.09, 0.326, 0.092, 0.045, 0.091, 0x343945)
        }
        if staff {
            put(.hard, 0, hip + 0.16, 0.212, 0.115, 0.162, 0.012, 0xfeffff)
            put(.hard, 0, hip + 0.18, 0.22, 0.111, 0.041, 0.009, 0x3069a3)
            put(.hard, 0, hip + 0.34, 0.185, 0.018, 0.205, 0.015, 0x303954, -0.22)
        }
        if winter && !costume { put(.hard, 0, hip + 0.19, padding > 0.074 ? 0.21 : 0.17, 0.012, 0.45, 0.01, 0xaaa6a0) }
        if winter && gear.role == .visitor && r(15) < 0.32 {
            put(body, 0, head + 0.132, 0.009, 0.27, 0.193, 0.29, accent, tilt, turn)
            put(body, 0, head + 0.074, 0.009, 0.285, 0.09, 0.302, accent, tilt, turn)
        } else if !costume && (!winter && r(15) < 0.24 || gear.cap != nil) {
            put(body, 0, head + 0.125, 0.005, 0.262, 0.15, 0.28, gear.cap ?? accent, tilt, turn)
            put(body, 0.13 * sin(turn), head + 0.085, 0.17, 0.2, 0.025, 0.17, gear.cap ?? accent, 0.12, turn)
        }
        if pack {
            put(body, 0, hip + 0.14, -0.215 - padding * 0.3 - 0.09 * backpack, 0.286 * backpack, 0.232 * backpack, 0.085, 0x343946)
            put(.hard, 0.062, hip + 0.18, -0.258 - padding * 0.3 - 0.09 * backpack, 0.058, 0.032, 0.008, accent)
        }
        if phone { put(.hard, 0.128, shoulder - 0.112, 0.305, 0.09, 0.163, 0.018, 0x202029, -0.38) }
    }
}
