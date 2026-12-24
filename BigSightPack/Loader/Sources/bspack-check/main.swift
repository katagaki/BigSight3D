import AppKit
import BigSightPack
import Metal
import simd

// Validates a package. --render draws spawn points, or cameras from a Checks/Preview pose file.
setvbuf(stdout, nil, _IOLBF, 0)
var arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else {
    print("Usage: bspack-check PACK [--budget MB] [--poses POSES_JSON] [--render OUT_DIR NAME ...]")
    exit(2)
}
var failures = 0
func check(_ ok: Bool, _ name: String) {
    print(ok ? "PASS" : "FAIL", name)
    if !ok { failures += 1 }
}
var budget = 416
if let i = arguments.firstIndex(of: "--budget"), i + 1 < arguments.count {
    budget = Int(arguments[i + 1]) ?? budget
    arguments.removeSubrange(i...(i + 1))
}
struct Pose: Decodable {
    let x, y, z, yaw, pitch, fov: Float
    let closed: Bool?
}
var poses: [String: Pose] = [:]
if let i = arguments.firstIndex(of: "--poses"), i + 1 < arguments.count {
    poses = try JSONDecoder().decode([String: Pose].self, from: Data(contentsOf: URL(fileURLWithPath: arguments[i + 1])))
    arguments.removeSubrange(i...(i + 1))
}
let root = URL(fileURLWithPath: arguments[0])
let pack = try Pack(url: root)
let manifest = pack.manifest
let files = FileManager.default
func size(_ path: String) -> Int? {
    (try? files.attributesOfItem(atPath: root.appendingPathComponent(path).path))?[.size] as? Int
}

let roomy = PackConfiguration.fitted(toAvailable: 1200 << 20), tight = PackConfiguration.fitted(toAvailable: 1199 << 20)
check(roomy.radiusScale == 8 && roomy.memoryBudget == 640 << 20 && tight.radiusScale == 1 && tight.memoryBudget == PackConfiguration().memoryBudget,
      "Whole-site profile is chosen from 1.2 GB available and streaming below it")
check(manifest.tiles.reduce(0) { $0 + $1.residentBytes } + (manifest.statistics["textureBytes"] ?? 0) + (manifest.statistics["residentBaseBytes"] ?? 0) <= roomy.memoryBudget,
      "The whole package fits the whole-site budget")
check(manifest.tiles.allSatisfy { size($0.file) == $0.fileBytes }, "Every tile file is present with its recorded size")
let usedTextures = Set(manifest.tiles.flatMap(\.textures) + manifest.shared.textures + manifest.movableFile.textures)
check(usedTextures.allSatisfy { size(manifest.textures[$0].file) != nil }, "Every referenced texture is present")
check(manifest.tiles.allSatisfy { t in t.materials.allSatisfy { manifest.materials.indices.contains($0) } },
      "Tile material references resolve")
for name in ["TFT", "Kokusai-Tenjijo Station", "Site and connecting routes"] {
    let index = manifest.locations.firstIndex { $0.name == name }
    check(index != nil && manifest.tiles.contains { $0.location == index }, "Location has geometry: " + name)
}
for (index, location) in manifest.locations.enumerated() {
    for floor in location.floors.indices {
        let has = manifest.tiles.contains { $0.location == index && $0.floor == floor }
        if !has { print("NOTE no dedicated tiles for \(location.name) \(location.floors[floor].label)") }
    }
}

let navigation = try pack.makeNavigation()
var grounded = 0
for spawn in manifest.spawnPoints where !spawn.fly {
    let p = SIMD3(spawn.position[0], spawn.position[1], spawn.position[2])
    if abs(navigation.ground(SIMD2(p.x, p.z), y: p.y + 0.3) - p.y) < 1.5 { grounded += 1 }
}
let walking = manifest.spawnPoints.filter { !$0.fly }.count
check(grounded * 100 >= walking * 97, "Spawn points stand on walkable ground (\(grounded)/\(walking))")

// Every walkable spawn must have near geometry underfoot in the package.
var covered = 0
for spawn in manifest.spawnPoints where !spawn.fly {
    let p = spawn.position
    let has = manifest.tiles.contains { t in
        t.layer == nil && p[0] >= t.bounds.min[0] - 2 && p[0] <= t.bounds.max[0] + 2
            && p[2] >= t.bounds.min[2] - 2 && p[2] <= t.bounds.max[2] + 2 && p[1] >= t.bounds.min[1] - 3 && p[1] <= t.bounds.max[1] + 3
    }
    if has { covered += 1 } else { print("NOTE no tile under", spawn.name) }
}
check(covered == walking, "Every walking spawn point has floor geometry (\(covered)/\(walking))")

check(manifest.navigation.routes.contains { $0.name == "Station to venue" }, "Package holds a station-to-venue route")
for route in manifest.navigation.routes {
    let nav = try pack.makeNavigation()
    var follower = PackRouteFollower(route: route)
    var walker = PackWalker()
    walker.position = follower.points[0]
    var time: Float = 0
    let floors = Set(follower.points.map { ($0.y / 2).rounded() }).count
    while !follower.finished && time < 1500 {
        follower.advance(&walker, dt: 1.0 / 30, navigation: nav)
        time += 1.0 / 30
    }
    let end = follower.points[follower.points.count - 1]
    check(follower.finished && simd_distance(walker.position, end) < 1.2,
          "Walk \(route.name): \(Int(route.length)) m in \(Int(time)) s across \(floors) height bands")
    if !follower.finished {
        print("  stopped at \(walker.position) heading to point \(follower.next) \(follower.points[follower.next]) after \(follower.points[follower.next - 1])")
    }
}

// Planned on the spot, as an app would for "take me to the entrance".
let planner = try pack.makeNavigation()
if let a = pack.spawn(named: "Rinkai Line"), let b = pack.spawn(named: "West 4F Gallery") {
    let path = planner.route(from: SIMD3(a.position[0], a.position[1], a.position[2]),
                             to: SIMD3(b.position[0], b.position[1], b.position[2]))
    check(path != nil, "Run-time route from the station to West 4F (\(path?.count ?? 0) points)")
}

guard let device = MTLCreateSystemDefaultDevice() else {
    print("NOTE no Metal device, skipping streaming checks")
    exit(failures == 0 ? 0 : 1)
}
var configuration = PackConfiguration()
configuration.memoryBudget = budget << 20
configuration.sampleCount = 4
let session = try PackSession(pack: pack, device: device, configuration: configuration, colorFormat: .bgra8Unorm_srgb)
let shaderFailures = session.renderer.prepareShaders()
for failure in shaderFailures {
    let lines = failure.error.components(separatedBy: "\n").filter { $0.contains("error:") }
    print("  shader \(failure.index): " + lines.prefix(2).joined(separator: " | "))
}
check(shaderFailures.isEmpty, "All \(manifest.shaders?.count ?? 0) surface shaders compile")
func mb(_ bytes: Int) -> String { String(format: "%.0f MB", Double(bytes) / 1048576) }

// Repeated jumps between distant areas must return to the same resident set.
let stops = ["TFT East Atrium", "East Galleria", "Rinkai Line", "West 4F Gallery", "South Concourse", "Entrance Hall"]
var peaks: [Int] = []
var firstPass: [String: Int] = [:]
var stable = true
for pass in 0..<4 {
    for name in stops {
        guard let spawn = pack.spawn(named: name) else {
            check(false, "Spawn exists: " + name)
            continue
        }
        session.teleport(to: spawn)
        try session.streamer.loadAll(eye: session.walker.eyePosition)
        let s = session.streamer.statistics
        peaks.append(s.residentBytes)
        if pass == 0 { print("  \(name): \(s.residentTiles) tiles, \(mb(s.tileBytes)) geometry, \(mb(s.textureBytes)) textures") }
        // The first round starts cold. Later rounds arrive with the previous stop's hysteresis ring.
        if pass <= 1 {
            firstPass[name] = s.residentBytes
        } else if firstPass[name] != s.residentBytes {
            stable = false
            print("  \(name) pass \(pass): \(s.residentTiles) tiles, \(s.tileBytes) + \(s.textureBytes) vs \(firstPass[name]!)")
        }
        if !session.isReady { check(false, "Tiles resident around " + name) }
    }
}
check(stable, "Resident bytes repeat exactly over repeated rounds of jumps")
check(peaks.max()! <= configuration.memoryBudget, "Resident assets stay within the \(budget) MB budget (peak \(mb(peaks.max()!)))")
session.streamer.purge()
check(session.streamer.statistics.tileBytes == 0 && session.streamer.statistics.textureBytes
        == usedBase(), "Purge releases every streamed tile and texture")

// Operable walls block only while shown, and never close on the walker.
var passable = 0, blocked = 0, refused = 0, barriers = 0
for layer in manifest.layers {
    session.setLayer(layer.name, shown: false)
    for barrier in layer.barriers ?? [] {
        barriers += 1
        let solid = session.navigation.solids[barrier.solid]
        let centre = (solid.lo + solid.hi) / 2
        session.walker.flying = false
        session.walker.position = SIMD3(centre.x, barrier.minY, centre.y)
        // Cars stand at an angle to the grid, so only their middle is certain to be filled.
        let probes = (layer.visible ? 3..<6 : 1..<8).map { solid.lo + (solid.hi - solid.lo) * (Float($0) / 8) }
        let open = probes.filter { session.navigation.resolve($0, y: barrier.minY) != nil }
        if !open.isEmpty { passable += 1 } else { print("  no opening behind \(layer.name) at \(centre)") }
        if !session.setLayer(layer.name, shown: true) { refused += 1 }
        session.walker.position = SIMD3(centre.x, barrier.minY + 500, centre.y)
        if session.setLayer(layer.name, shown: true), open.allSatisfy({ session.navigation.resolve($0, y: barrier.minY) == nil }) { blocked += 1 }
        session.setLayer(layer.name, shown: false)
    }
    session.walker.position.y += 500
    session.setLayer(layer.name, shown: layer.visible)
}
check(barriers > 0 && passable == barriers && blocked == barriers && refused == barriers,
      "Partitions, shutters and parked cars block only while shown (\(barriers) barriers, \(passable) open, \(blocked) closed, \(refused) refusals)")
check(manifest.movables.contains { $0.kind == .belt }, "Escalator and moving walk treads are present")

func usedBase() -> Int {
    Set(manifest.shared.textures + manifest.movableFile.textures + [manifest.environment.sky, manifest.environment.probe].compactMap { $0 }).reduce(0) { $0 + manifest.textures[$1].bytes }
}

if let i = arguments.firstIndex(of: "--render"), i + 1 < arguments.count {
    let out = URL(fileURLWithPath: arguments[i + 1])
    try files.createDirectory(at: out, withIntermediateDirectories: true)
    var width = 1280, height = 800
    func canvas() -> MTLTexture {
        let color = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
        color.usage = [.renderTarget, .shaderRead]
        return device.makeTexture(descriptor: color)!
    }
    var target = canvas()
    let queue = device.makeCommandQueue()!
    var suffix = ""
    var everyLayer = false
    for name in arguments[(i + 2)...] {
        if name == "--layers" {
            for layer in manifest.layers { session.setLayer(layer.name, shown: true) }
            everyLayer = true
            continue
        }
        if name.hasPrefix("--light=") {
            let v = name.dropFirst(8).split(separator: ",").compactMap { Float($0) }
            if v.count == 3 { session.renderer.lightOverride = SIMD3(v[0], v[1], v[2]) }
            suffix = "@" + name.dropFirst(8)
            continue
        }
        if name.hasPrefix("--size=") {
            let v = name.dropFirst(7).split(separator: "x").compactMap { Int($0) }
            if v.count == 2 {
                (width, height) = (v[0], v[1])
                target = canvas()
            }
            continue
        }
        if name == "--baked-shadows" || name == "--live-shadows" {
            session.renderer.liveShadows = name == "--live-shadows"
            suffix = name == "--live-shadows" ? "" : "@baked"
            continue
        }
        if name.hasPrefix("--hide=") {
            session.setLayer(String(name.dropFirst(7)), shown: false)
            suffix = "@hidden"
            continue
        }
        if name.hasPrefix("--time=") {
            session.renderer.time = Float(name.dropFirst(7)) ?? 0
            continue
        }
        if let pose = poses[name] {
            session.walker.flying = true
            if !everyLayer { session.setLayer("West passage shutters", shown: pose.closed == true) }
            session.walker.position = SIMD3(pose.x, pose.y - PackWalker.eye, pose.z)
            session.walker.yaw = pose.yaw
            session.walker.pitch = pose.pitch
            session.fieldOfView = pose.fov
        } else if let spawn = pack.spawn(named: name) {
            session.teleport(to: spawn)
        } else {
            check(false, "Spawn or pose exists: " + name)
            continue
        }
        try session.streamer.loadAll(eye: session.walker.eyePosition)
        session.update(dt: 0)
        if let pose = poses[name] { session.renderer.camera.position = SIMD3(pose.x, pose.y, pose.z) }
        let buffer = queue.makeCommandBuffer()!
        session.renderer.render(commandBuffer: buffer, target: target)
        buffer.commit()
        buffer.waitUntilCompleted()
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: provider,
                            decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let file = out.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-") + suffix + ".png")
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: file)
        let stats = session.renderer.statistics
        print("  rendered \(name): \(stats.drawCalls) draws, \(stats.triangles) triangles, shadow draws \(stats.nearShadowDraws) near and \(stats.farShadowDraws) far")
    }
}
print(failures == 0 ? "All package checks passed" : "\(failures) package checks failed")
exit(failures == 0 ? 0 : 1)
