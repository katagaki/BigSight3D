import Foundation

struct Bag {
    var size: Double
    var span: Double
    var wide: Bool
}

struct Gear {
    enum Role { case visitor, staff, costume, camera }
    var role: Role = .visitor
    var width: Double
    var padding: Double
    var backpack: Double
    var left: Bag?
    var right: Bag?
    var radius: Double
    var vest: UInt32?
    var cap: UInt32?

    init(_ seed: Int, winter: Bool, load: Double = 1) {
        func r(_ k: Int) -> Double { noise(seed * 37 + k) }
        func shopping(_ k: Int) -> Bag {
            let size = 0.72 + 0.62 * r(k), wide = r(k + 1) < 0.34
            return Bag(size: size, span: wide ? 1.7 + 0.42 * r(k + 2) : size, wide: wide)
        }
        padding = winter ? 0.045 + 0.075 * r(23) : 0
        width = (0.84 + 0.3 * r(8)) * (1 + padding)
        backpack = r(12) < 0.72 ? 0.72 + 0.58 * r(24) : 0
        right = r(17) < 0.48 * load ? shopping(25) : nil
        left = r(28) < (right != nil ? 0.36 : 0.17) * load ? shopping(29) : nil
        radius = 0.25 * width + 0.12 * padding
    }

    static func steward(_ seed: Int, winter: Bool) -> Gear {
        var g = Gear(seed, winter: winter, load: 0)
        g.backpack = 0
        g.role = .staff
        g.vest = 0xf2c230
        g.cap = 0xf08cae
        return g
    }

    func reach(_ angle: Double, _ dx: Double, _ dz: Double) -> Double {
        let s = sin(angle), c = cos(angle)
        let side = c * dx - s * dz, front = s * dx + c * dz
        let bag = side > 0 ? right : left
        var carried = 0.0
        if let bag {
            let edge = (0.3 + 0.078 * bag.size) * width
            carried = edge * abs(side) + 0.17 * bag.span * abs(front)
        }
        return max(radius, carried, backpack > 0 ? -front * (0.215 + 0.12 * backpack) : 0)
    }
}

// How laden shoppers are: nobody carries purchases before the halls open.
func haul(_ minute: Double) -> Double { clamp((minute - 645) / 135, 0, 1) }
