import Foundation
import simd

typealias V3 = SIMD3<Float>
typealias P2 = SIMD2<Float>

enum Poly {
    static func rect(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float) -> [P2] {
        [P2(min(x0, x1), min(z0, z1)), P2(max(x0, x1), min(z0, z1)),
         P2(max(x0, x1), max(z0, z1)), P2(min(x0, x1), max(z0, z1))]
    }

    static func area(_ p: [P2]) -> Float {
        var a: Float = 0
        for i in p.indices {
            let q = p[(i + 1) % p.count]
            a += p[i].x * q.y - q.x * p[i].y
        }
        return a / 2
    }

    static func normalized(_ p: [P2]) -> [P2] {
        var pts = p
        if let first = pts.first, let last = pts.last, pts.count > 3, simd_distance(first, last) < 0.01 {
            pts.removeLast()
        }
        return area(pts) < 0 ? pts.reversed() : pts
    }

    static func contains(_ p: [P2], _ q: P2) -> Bool {
        var inside = false
        var j = p.count - 1
        for i in p.indices {
            if (p[i].y > q.y) != (p[j].y > q.y),
               q.x < (p[j].x - p[i].x) * (q.y - p[i].y) / (p[j].y - p[i].y) + p[i].x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func closest(onSegment a: P2, _ b: P2, to q: P2) -> P2 {
        let d = b - a
        let l = simd_length_squared(d)
        guard l > 1e-9 else { return a }
        return a + d * min(max(simd_dot(q - a, d) / l, 0), 1)
    }

    static func edgeDistance(_ p: [P2], _ q: P2) -> Float {
        var best = Float.greatestFiniteMagnitude
        for i in p.indices {
            best = min(best, simd_distance(closest(onSegment: p[i], p[(i + 1) % p.count], to: q), q))
        }
        return best
    }

    static func triangulate(_ p: [P2]) -> [Int] {
        var idx = Array(p.indices)
        var out: [Int] = []
        func cross(_ a: P2, _ b: P2, _ c: P2) -> Float { (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) }
        var guardCount = 0
        while idx.count > 3 && guardCount < 10000 {
            guardCount += 1
            var clipped = false
            for i in idx.indices {
                let ia = idx[(i + idx.count - 1) % idx.count], ib = idx[i], ic = idx[(i + 1) % idx.count]
                let a = p[ia], b = p[ib], c = p[ic]
                let turn = cross(a, b, c)
                if turn < -1e-6 { continue }
                if turn <= 1e-6 {
                    idx.remove(at: i)
                    clipped = true
                    break
                }
                var ear = true
                for k in idx where k != ia && k != ib && k != ic {
                    let q = p[k]
                    if cross(a, b, q) > 1e-6 && cross(b, c, q) > 1e-6 && cross(c, a, q) > 1e-6 {
                        ear = false
                        break
                    }
                }
                if ear {
                    out += [ia, ib, ic]
                    idx.remove(at: i)
                    clipped = true
                    break
                }
            }
            if !clipped { break }
        }
        if idx.count == 3 { out += idx }
        return out
    }
}
