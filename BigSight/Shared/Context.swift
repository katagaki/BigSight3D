import Foundation
import simd

extension World {
    func loadContext(_ data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = root["features"] as? [[String: Any]] else { return }
        let bridge = areas.first { $0.name == "Connecting Bridge" }?.pts
        var railLength: Float = 0
        for (index, f) in features.enumerated() {
            guard let kind = f["k"] as? String, let flat = f["p"] as? [NSNumber] else { continue }
            var pts: [P2] = []
            for i in stride(from: 0, to: flat.count - 1, by: 2) {
                pts.append(P2(flat[i].floatValue, flat[i + 1].floatValue))
            }
            let y = (f["y"] as? NSNumber)?.floatValue ?? 0
            let w = (f["w"] as? NSNumber)?.floatValue ?? 3
            // Replaced by the port operator’s three-level terminal plans.
            if kind == "building", Poly.contains(pts,P2(-130,-67.5)) { continue }
            // The city basemap places this quay about 8 m offshore.
            // Its loop and paths are superseded by the venue and park plans.
            if kind == "building", Poly.contains(pts,P2(-123.5,127)) { continue }
            if kind == "grass", Poly.contains(pts,P2(-144,230)) { continue }
            if kind == "road", y==0, pts.allSatisfy({ $0.x < -118 && $0.x > -141 && $0.y>55 && $0.y<104 }) { continue }
            if kind == "path", pts.contains(where: { $0.x < -140 && $0.y>0 && $0.y<405 }) {
                // Keep both station-side legs of the path north of the park.
                for leg in pts.split(whereSeparator: { $0.y>0 }) where leg.count>1 {
                    ribbons.append(Ribbon(line:Array(leg),width:w,y:0.07,thickness:0,mat:.path))
                }
                continue
            }
            switch kind {
            case "building":
                let h = (f["h"] as? NSNumber)?.floatValue ?? 14
                guard h > y, pts.count >= 3 else { continue }
                if Poly.contains(Poly.normalized(pts), P2(100, -560)) { continue }
                prism(pts, y, h, index % 3 == 0 ? .cityConcrete : .cityGlass)
            case "road":
                if y > 0, pts.allSatisfy({ $0.x > 100 && $0.x < 130 && $0.y > 30 && $0.y < 200 }) { continue }
                if y > 0 {
                    ribbons.append(Ribbon(line: pts, width: w, y: y, thickness: 1.2, mat: .concrete))
                } else {
                    ribbons.append(Ribbon(line: pts, width: w, y: 0.05, thickness: 0, mat: .asphalt))
                }
            case "path":
                ribbons.append(Ribbon(line: pts, width: w, y: 0.07, thickness: 0, mat: .path))
            case "paved":
                overlay(pts, .path, y: 0.03, t: 0.03)
            case "rail":
                ribbons.append(Ribbon(line: pts, width: w, y: y - 1, thickness: 1.4, mat: .concrete))
                for i in 0..<(pts.count - 1) {
                    let l = simd_distance(pts[i], pts[i + 1])
                    if Int((railLength + l) / 35) > Int(railLength / 35) {
                        let c = (pts[i] + pts[i + 1]) / 2
                        func pier(_ q:P2) {
                            box(q.x-0.9,q.x+0.9,0,y-2.4,q.y-0.9,q.y+0.9,.concrete)
                        }
                        // A midpoint on the Yurikamome curve falls inside the
                        // enclosed bridge. Span it between clear track vertices.
                        if let bridge, Poly.contains(bridge,c) {
                            func clear(_ p:P2) -> Bool {
                                !Poly.contains(bridge,p) && Poly.edgeDistance(bridge,p)>1.4
                            }
                            if let before = pts[...i].last(where:clear) { pier(before) }
                            if let after = pts[(i+1)...].first(where:clear) { pier(after) }
                        } else {
                            pier(c)
                        }
                    }
                    railLength += l
                }
            case "platform":
                guard !Poly.contains(Poly.normalized(pts), P2(-180, -175)) else { continue }
                if Poly.contains(Poly.normalized(pts), P2(100, -545)) { continue }
                prism(pts, y - 0.4, y + 0.3, .concrete, solid: false)
            case "grass", "forest":
                guard pts.count >= 3 else { continue }
                overlay(pts, .grass, y: 0, t: 0.03)
                if kind == "forest" { scatterTrees(in: Poly.normalized(pts), spacing: 9) }
            default:
                break
            }
        }
    }

    func scatterTrees(in pts: [P2], spacing: Float) {
        let lo = pts.reduce(pts[0]) { simd_min($0, $1) }, hi = pts.reduce(pts[0]) { simd_max($0, $1) }
        var x = lo.x + spacing / 2
        var row = 0
        while x < hi.x {
            var z = lo.y + spacing / 2 + (row % 2 == 0 ? 0 : spacing / 2)
            while z < hi.y {
                let q = P2(x, z)
                if Poly.contains(pts, q) && Poly.edgeDistance(pts, q) > 2 { trees.append(q) }
                z += spacing
            }
            x += spacing
            row += 1
        }
    }
}
