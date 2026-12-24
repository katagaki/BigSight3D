import Foundation
@testable import BigSightEvent

// The exported venue the web viewer uses.
let venue: EventVenue = {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../BigSightWeb/public/data/world.bin").standardized
    let unzip = Process(), pipe = Pipe()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
    unzip.arguments = ["-c"]
    unzip.standardInput = try! FileHandle(forReadingFrom: file)
    unzip.standardOutput = pipe
    try! unzip.run()
    let world = try! JSONSerialization.jsonObject(with: pipe.fileHandleForReading.readDataToEndOfFile()) as! [String: Any]
    func numbers(_ v: Any) -> [Double] { (v as! [Any]).map { ($0 as! NSNumber).doubleValue } }
    let areas = (world["areas"] as! [[Any]]).map { EventArea(name: $0[0] as! String, floor: $0[1] as! String, outline: numbers($0[2])) }
    let stops = (world["stops"] as! [[Any]]).map { s -> EventStop in
        let v = numbers(Array(s[1...4]))
        return EventStop(name: s[0] as! String, x: v[0], y: v[1], z: v[2], yaw: v[3])
    }
    let solids = (world["solids"] as! [[Any]]).map { s -> EventSolid in
        let v = numbers(Array(s[0...2])), r = numbers(s[3]).map(Float.init), p = numbers(s[4]).map(Float.init)
        return EventSolid(outline: stride(from: 0, to: p.count, by: 2).map { SIMD2(p[$0], p[$0 + 1]) }, y0: Float(v[0]), y1: Float(v[1]), soffit: v[2] == 0 ? nil : Float(v[2]),
                          ramp: r.isEmpty ? nil : (SIMD2(r[0], r[1]), SIMD2(r[2], r[3]), r[4], r[5]))
    }
    return EventVenue(areas: areas, stops: stops, solids: solids)
}()
