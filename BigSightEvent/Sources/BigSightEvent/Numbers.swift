import Foundation

func noise(_ i: Double) -> Double {
    let v = sin(i * 73.47 + 4.135) * 43758.545
    return v - v.rounded(.down)
}

@inline(__always) func noise(_ i: Int) -> Double { noise(Double(i)) }

@inline(__always) func rounded(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }
@inline(__always) func whole(_ v: Double) -> Int { Int(v.rounded(.down)) }
@inline(__always) func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, v)) }
@inline(__always) func hypot2(_ a: Double, _ b: Double) -> Double { (a * a + b * b).squareRoot() }
@inline(__always) func turned(_ from: Double, _ to: Double) -> Double { let d = to - from; return atan2(sin(d), cos(d)) }

func curve(_ points: [(Double, Double)], _ t: Double) -> Double {
    if t <= points[0].0 { return points[0].1 }
    for i in 1..<points.count where t <= points[i].0 {
        let (x, y) = points[i], (u, v) = points[i - 1]
        return v + (y - v) * (t - u) / (x - u)
    }
    return points[points.count - 1].1
}

func contains(_ p: [Double], _ x: Double, _ z: Double) -> Bool {
    var inside = false
    var j = p.count - 2
    for i in stride(from: 0, to: p.count, by: 2) {
        let a = p[i], b = p[i + 1], c = p[j], d = p[j + 1]
        if (b > z) != (d > z) && x < a + (c - a) * (z - b) / (d - b) { inside.toggle() }
        j = i
    }
    return inside
}

// A hashed grid of one-metre cells.
final class CellGrid<Item: AnyObject> {
    private let mask = 8191
    private var heads = [Int32](repeating: -1, count: 8192)
    private var entries = ContiguousArray<(item: Unmanaged<Item>, key: Int, next: Int32)>()
    private var owners = ContiguousArray<Item?>()
    private var spare: Int32 = -1

    static func key(_ x: Double, _ z: Double) -> Int { whole(x) * 10000 + whole(z) }
    @inline(__always) private func slot(_ key: Int) -> Int { (key &* 40503 ^ key >> 7) & mask }

    var isEmpty: Bool { !heads.contains { $0 >= 0 } }

    func removeAll() {
        entries.removeAll(keepingCapacity: true)
        owners.removeAll(keepingCapacity: true)
        for i in heads.indices { heads[i] = -1 }
        spare = -1
    }

    func insert(_ key: Int, _ item: Item) {
        let s = slot(key), entry = (item: Unmanaged.passUnretained(item), key: key, next: heads[s])
        if spare >= 0 {
            let at = spare
            spare = entries[Int(at)].next
            entries[Int(at)] = entry
            owners[Int(at)] = item
            heads[s] = at
        } else {
            entries.append(entry)
            owners.append(item)
            heads[s] = Int32(entries.count - 1)
        }
    }

    func remove(_ key: Int, _ item: Item) {
        let s = slot(key), target = Unmanaged.passUnretained(item).toOpaque()
        var at = heads[s], before: Int32 = -1
        while at >= 0 {
            let e = entries[Int(at)]
            if e.key == key && e.item.toOpaque() == target {
                if before < 0 { heads[s] = e.next } else { entries[Int(before)].next = e.next }
                entries[Int(at)].next = spare
                entries[Int(at)].key = .min
                owners[Int(at)] = nil
                spare = at
                return
            }
            before = at
            at = e.next
        }
    }

    @inline(__always) func first(_ key: Int, where test: (Item) -> Bool) -> Bool {
        var at = heads[slot(key)]
        while at >= 0 {
            let e = entries[Int(at)]
            if e.key == key && e.item._withUnsafeGuaranteedRef({ test($0) }) { return true }
            at = e.next
        }
        return false
    }

    @inline(__always) func around(_ x: Double, _ z: Double, _ reach: Double, where test: (Item) -> Bool) -> Bool {
        for i in whole(x - reach)...whole(x + reach) {
            for j in whole(z - reach)...whole(z + reach) where first(i * 10000 + j, where: test) { return true }
        }
        return false
    }
}
