import AppKit
import SceneKit
import simd

setvbuf(stdout, nil, _IOLBF, 0)
var arguments = Array(CommandLine.arguments.dropFirst())
func option(_ name: String, _ fallback: String) -> String {
    guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return fallback }
    let value = arguments[i + 1]
    arguments.removeSubrange(i...(i + 1))
    return value
}
let midFeature = Float(option("--mid-feature", "10")) ?? 10
let fineShare = Float(option("--fine-share", "0")) ?? 0
let sharpLoss = Double(option("--sharp-loss", "2")) ?? 2
let shadowTexel = Float(option("--shadow-texel", "0.3")) ?? 0.3
let surfaceLimit = Int(option("--surface-texture", "4096")) ?? 4096
let signLimit = Int(option("--sign-texture", "512")) ?? 512
let source = option("--source", "unknown")
let cacheDir = option("--cache", "")
let maxJobs = max(1, Int(option("--jobs", "\(max(1, ProcessInfo.processInfo.activeProcessorCount / 2))")) ?? 1)
let web = arguments.contains("--web")
arguments.removeAll { $0 == "--web" }
PackCodec.deflate = web
guard arguments.count == 2 else {
    print("Usage: bake CONTEXT_JSON OUTPUT_DIR [--surface-texture 4096] [--sign-texture 512] [--shadow-texel 0.3] [--mid-feature 10] [--sharp-loss 2] [--web] [--source REVISION]")
    exit(2)
}
let started = Date()
func log(_ text: String) { print(String(format: "[%5.1fs] ", Date().timeIntervalSince(started)) + text) }

let output = URL(fileURLWithPath: arguments[1])
let files = FileManager.default
try? files.removeItem(at: output)
for folder in ["tiles", "textures"] + (web ? ["textures-bc"] : []) {
    try files.createDirectory(at: output.appendingPathComponent(folder), withIntermediateDirectories: true)
}

_ = NSApplication.shared
let world = World(contextData: try Data(contentsOf: URL(fileURLWithPath: arguments[0])))
let scene = SceneBuilder.makeScene(world: world, instanceEvergreens: true)
log("Built the scene")

let textures = TextureStore(surfaceLimit: surfaceLimit, signLimit: signLimit)
textures.sharpLoss = sharpLoss
textures.aligned = web
textures.maxJobs = maxJobs
if !cacheDir.isEmpty { textures.cacheDirectory = URL(fileURLWithPath: cacheDir) }
let extractor = Extractor(world: world, scene: scene, textures: textures)
extractor.run()
log("Extracted \(extractor.statics.values.reduce(0) { $0 + $1.triangles }) static triangles, "
    + "\(extractor.prototypes.count) shared meshes, \(extractor.movables.count) movable groups")

var sunDirection: [Float] = [0.5, 0.56, 0.66], sunColor: [Float] = [1, 0.95, 0.88]
var shadowFloor: Float = 0.25, sunIntensity: Float = 1000, shadowDistance: Float = 420

scene.rootNode.enumerateHierarchy { node, _ in
    guard let light = node.light, light.type == .directional else { return }
    let front = node.simdWorldFront
    sunDirection = [-front.x, -front.y, -front.z]
    sunColor = rgb(light.color)
    sunIntensity = Float(light.intensity)
    shadowDistance = Float(light.maximumShadowDistance)
    if let shade = (light.shadowColor as? NSColor)?.usingColorSpace(.sRGB) { shadowFloor = 1 - Float(shade.alphaComponent) }
}

let sunVector = simd_normalize(V3(sunDirection[0], sunDirection[1], sunDirection[2]))
func casts(_ id: Int) -> Bool { extractor.materials[id].shadow != false }
var casters = extractor.statics.filter { casts($0.key) }.sorted { $0.key < $1.key }.map(\.value)
for prototype in extractor.prototypes {
    for (material, mesh) in prototype.meshes.sorted(by: { $0.key < $1.key }) where casts(material) {
        var placed = RawMesh()
        for instance in prototype.instances { placed.append(mesh, transform: instance) }
        casters.append(placed)
    }
}
let walkable = world.areas.flatMap(\.pts)
let walkLo = walkable.reduce(P2(repeating: .infinity)) { simd_min($0, $1) } - P2(40, 40)
let walkHi = walkable.reduce(P2(repeating: -.infinity)) { simd_max($0, $1) } + P2(40, 40)
let shadow = shadowTexel > 0 ? ShadowMap.bake(meshes: casters, sun: sunVector, texel: shadowTexel,
                                              region: (V3(walkLo.x, -12, walkLo.y), V3(walkHi.x, 62, walkHi.y)),
                                              to: output.appendingPathComponent("shadow.bin")) : nil
if let shadow { log("Baked a \(shadow.width) x \(shadow.height) sun shadow map") }

let tiers = [
    PackTier(name: "far", cell: 256, minimumFeature: 24, loadRadius: 1400, unloadRadius: 1600),
    PackTier(name: "mid", cell: 64, minimumFeature: midFeature, loadRadius: 1200, unloadRadius: 1380),
    PackTier(name: "near", cell: 32, minimumFeature: 0, loadRadius: 205, unloadRadius: 219)
]

func zone(_ zone: Zone) -> (P2) -> Bool {
    let outlines = world.areas.filter { $0.zone == zone }.map { area -> ([P2], P2, P2) in
        (area.pts, area.pts.reduce(area.pts[0]) { simd_min($0, $1) }, area.pts.reduce(area.pts[0]) { simd_max($0, $1) })
    }
    return { q in
        outlines.contains { q.x >= $0.1.x && q.x <= $0.2.x && q.y >= $0.1.y && q.y <= $0.2.y && Poly.contains($0.0, q) }
    }
}
let stationAreas = world.areas.filter { $0.name == "Kokusai-Tenjijo Station" || $0.name == "Rinkai Line Platform" }
let stationLo = stationAreas.flatMap(\.pts).reduce(P2(repeating: .infinity)) { simd_min($0, $1) } - P2(12, 12)
let stationHi = stationAreas.flatMap(\.pts).reduce(P2(repeating: -.infinity)) { simd_max($0, $1) } + P2(12, 12)
let deck = World.deck, upper = World.upper
let rules = [
    LocationRule(id: "station", name: "Kokusai-Tenjijo Station", floors: [("B1", -1000), ("1F", -1.5)]) { q in
        q.x >= stationLo.x && q.x <= stationHi.x && q.y >= stationLo.y && q.y <= stationHi.y
    },
    LocationRule(id: "tft", name: "TFT", floors: [("1F", -1000), ("2F", deck - 1), ("3F", 10.2), ("9F", 31.8)]) { q in
        q.x >= -340 && q.x <= -134 && q.y >= -340 && q.y <= -214
    },
    LocationRule(id: "tower", name: "Conference Tower",
                 floors: [("1F", -1000), ("2F", deck - 1), ("6F", 34.15), ("7F", 42.55), ("8F", 51.6), ("RF", 57.5)],
                 contains: zone(.tower)),
    LocationRule(id: "west", name: "West Halls",
                 floors: [("1F", -1000), ("2F", deck - 1), ("4F", upper - 1), ("5F", World.westFifth - 1)], contains: zone(.west)),
    LocationRule(id: "south", name: "South Halls",
                 floors: [("1F", -1000), ("2F", deck - 1), ("3F", World.southLanding - 1), ("4F", upper - 1),
                          ("5F", World.southFifth - 1)], contains: zone(.south)),
    LocationRule(id: "east", name: "East Halls", floors: [("1F", -1000), ("2F", deck - 1), ("3F", 10)], contains: zone(.east)),
    LocationRule(id: "site", name: "Site and connecting routes", floors: [("1F", -1000), ("2F", deck - 1), ("3F", 10)]) { _ in true }
]

var siteBounds = Bounds()
for mesh in extractor.statics.values {
    let b = mesh.bounds
    siteBounds.add(b.0)
    siteBounds.add(b.1)
}
let tiler = Tiler(tiers: tiers, rules: rules, lo: P2(siteBounds.lo.x, siteBounds.lo.z), hi: P2(siteBounds.hi.x, siteBounds.hi.z))
tiler.fineShare = fineShare
for (material, mesh) in extractor.statics.sorted(by: { $0.key < $1.key }) { tiler.add(material: material, mesh: mesh, whole: extractor.lettering.contains(material) || extractor.foliage.contains(material)) }
extractor.statics.removeAll()
for (index, layer) in extractor.layerOrder.enumerated() {
    for (material, mesh) in extractor.layers[layer]!.sorted(by: { $0.key < $1.key }) {
        tiler.add(material: material, mesh: mesh, layer: index)
    }
}
for (id, prototype) in extractor.prototypes.enumerated() { tiler.add(prototype: id, prototype) }
log("Sorted triangles into \(tiler.tiles.count) tiles, far \(tiler.tierTriangles[0]) mid \(tiler.tierTriangles[1]) near \(tiler.tierTriangles[2])")

var usedTextures = Set<Int>()
let skyTexture = (scene.background.contents as? NSImage).flatMap { textures.add($0, repeats: true, limit: 2048, block: 4).0 }
if let skyTexture { usedTextures.insert(skyTexture) }
let probeTexture = (scene.lightingEnvironment.contents as? NSImage).flatMap { textures.add($0, repeats: true, limit: 256, block: 4).0 }
if let probeTexture { usedTextures.insert(probeTexture) }
func textureList(_ materials: Set<Int>) -> [Int] {
    let list = Set(materials.flatMap { [extractor.materials[$0].texture, extractor.materials[$0].multiply, extractor.materials[$0].multiplyHidden].compactMap { $0 } })
    usedTextures.formUnion(list)
    return list.sorted()
}

// Shared meshes stay resident, and tiles place them with per-instance matrices.
let sharedWriter = TileWriter()
var sharedMeshes: [PackSharedMesh] = []
for prototype in extractor.prototypes {
    let first = sharedWriter.chunkCount
    var triangles = 0
    for (material, mesh) in prototype.meshes.sorted(by: { $0.key < $1.key }) {
        let vertices = mesh.positions.indices.map { PackedVertex(mesh.positions[$0], mesh.normals[$0], mesh.uvs[$0]) }
        sharedWriter.add(material: material, vertices: vertices, indices: mesh.indices)
        triangles += mesh.triangles
    }
    sharedMeshes.append(PackSharedMesh(chunks: PackChunkRange(first: first, count: sharedWriter.chunkCount - first),
                                       bounds: Bounds(lo: prototype.lo, hi: prototype.hi).box, triangles: triangles,
                                       instances: prototype.instances.count))
}
let sharedBytes = sharedWriter.write(to: output.appendingPathComponent("shared.bstile"))
let shared = PackResident(file: "shared.bstile", fileBytes: sharedBytes, residentBytes: sharedWriter.residentBytes,
                          textures: textureList(sharedWriter.materials))

let movableWriter = TileWriter()
var movables: [PackMovable] = []
func floats(_ m: simd_float4x4) -> [Float] {
    [m.columns.0, m.columns.1, m.columns.2, m.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }
}
for group in extractor.movables {
    var parts: [PackPart] = []
    for part in group.parts {
        let first = movableWriter.chunkCount
        for (material, mesh) in part.meshes.sorted(by: { $0.key < $1.key }) {
            let vertices = mesh.positions.indices.map { PackedVertex(mesh.positions[$0], mesh.normals[$0], mesh.uvs[$0]) }
            movableWriter.add(material: material, vertices: vertices, indices: mesh.indices)
        }
        parts.append(PackPart(chunks: PackChunkRange(first: first, count: movableWriter.chunkCount - first),
                              closed: floats(part.closed), open: part.open.map(floats)))
    }
    movables.append(PackMovable(name: group.name, kind: group.kind, lift: group.lift, stop: group.stop,
                                trigger: group.trigger.map { [$0.x, $0.y, $0.z] }, openWithin: group.openWithin,
                                closedBeyond: group.closedBeyond, parts: parts,
                                bounds: group.bounds.map { Bounds(lo: $0.0, hi: $0.1).box }, period: group.period))
}
let movableBytes = movableWriter.write(to: output.appendingPathComponent("movables.bstile"))
let movableFile = PackResident(file: "movables.bstile", fileBytes: movableBytes, residentBytes: movableWriter.residentBytes,
                               textures: textureList(movableWriter.materials))

let ordered = tiler.tiles.sorted { a, b in
    (a.key.layer, a.key.location, a.key.floor, a.key.tier, a.key.x, a.key.z)
        < (b.key.layer, b.key.location, b.key.floor, b.key.tier, b.key.x, b.key.z)
}
var packTilesBuf = [PackTile?](repeating: nil, count: ordered.count)
var locationBounds = [Bounds](repeating: Bounds(), count: rules.count)
let tileLock = NSLock()
let tileSem = DispatchSemaphore(value: maxJobs)
let tileGroup = DispatchGroup()
let tileQueue = DispatchQueue.global(qos: .userInitiated)
for (idx, (key, builder)) in ordered.enumerated() {
    tileSem.wait()
    tileGroup.enter()
    tileQueue.async {
        defer {
            tileSem.signal()
            tileGroup.leave()
        }
        autoreleasepool {
            let writer = TileWriter()
            for (material, chunk) in builder.chunks.sorted(by: { $0.key < $1.key }) {
                writer.add(material: material, vertices: chunk.0, indices: chunk.1)
            }
            var materials = writer.materials
            for (id, matrices) in builder.instances.sorted(by: { $0.key < $1.key }) {
                let prototype = extractor.prototypes[id]
                var b = Bounds()
                for m in matrices {
                    for i in 0..<8 {
                        let corner = V3(i & 1 == 0 ? prototype.lo.x : prototype.hi.x, i & 2 == 0 ? prototype.lo.y : prototype.hi.y,
                                        i & 4 == 0 ? prototype.lo.z : prototype.hi.z)
                        let p = m * SIMD4(corner.x, corner.y, corner.z, 1)
                        b.add(V3(p.x, p.y, p.z))
                    }
                }
                writer.addGroup(mesh: id, matrices: matrices, bounds: b, triangles: sharedMeshes[id].triangles * matrices.count)
                materials.formUnion(prototype.meshes.keys)
            }
            let rule = rules[key.location]
            let floor = key.floor >= 0 ? rule.floors[key.floor].0 : "all"
            let layer = key.layer >= 0 ? extractor.layerOrder[key.layer] : nil
            let prefix = key.layer >= 0 ? "layer\(key.layer)-" : ""
            let name = "\(prefix)\(rule.id)-\(floor)-\(tiers[key.tier].name)-\(key.x)_\(key.z)"
            let file = "tiles/\(name).bstile"
            let bytes = writer.write(to: output.appendingPathComponent(file))
            tileLock.lock()
            locationBounds[key.location].add(writer.bounds)
            let texList = textureList(materials)
            packTilesBuf[idx] = PackTile(id: name, file: file, tier: key.tier, location: key.location,
                                         floor: key.floor >= 0 ? key.floor : nil, layer: layer, bounds: writer.bounds.box,
                                         triangles: writer.triangles, fileBytes: bytes, residentBytes: writer.residentBytes,
                                         materials: materials.sorted(), textures: texList,
                                         meshes: builder.instances.keys.sorted())
            tileLock.unlock()
        }
    }
}
tileGroup.wait()
let packTiles = packTilesBuf.map { $0! }
tiler.tiles.removeAll()
log("Wrote \(packTiles.count) tiles")

let packTextures = textures.write(to: output, used: usedTextures)
log("Encoded \(usedTextures.count) ASTC textures")

// Navigation stays whole so floor and lift connections never wait for a tile.
var points: [P2] = []
var solids = world.solids.map { s -> PackSolid in
    let first = points.count
    points += s.pts
    return PackSolid(y0: s.y0, y1: s.y1, soffitDepth: s.soffitDepth, conveyor: s.conveyor, rampA: s.rampA, rampB: s.rampB,
                     rampYA: s.rampYA, rampYB: s.rampYB, isRamp: s.isRamp, circular: s.circular, hollow: s.hollow,
                     oneWay: s.oneWay, first: first, count: s.pts.count)
}
// Operable walls are parked below the site until their layer is shown.
var layerBarriers: [String: [PackBarrier]] = [:]
func barrier(_ layer: String, x: Float, halfX: Float, z: Float, halfZ: Float, minY: Float, maxY: Float) {
    guard extractor.layerOrder.contains(layer) else { return }
    layerBarriers[layer, default: []].append(PackBarrier(solid: solids.count, minY: minY, maxY: maxY))
    solids.append(PackSolid(y0: -60, y1: -59, soffitDepth: 0, conveyor: 0, rampA: .zero, rampB: .zero, rampYA: 0, rampYB: 0,
                            isRamp: false, circular: false, hollow: false, oneWay: false, first: points.count, count: 4))
    points += [P2(x - halfX, z - halfZ), P2(x + halfX, z - halfZ), P2(x + halfX, z + halfZ), P2(x - halfX, z + halfZ)]
}
for p in world.eastPartitions {
    barrier(p.name + " partition", x: p.x, halfX: EastPartition.thickness / 2, z: p.mid, halfZ: p.halfClear,
            minY: 0, maxY: EastPartition.height)
}
let shutters = "West passage shutters"
for x in WestPassage.returns {
    barrier(shutters, x: x, halfX: WestPassage.halfDepth, z: WestPassage.returnZ, halfZ: WestPassage.returnHalf,
            minY: 0, maxY: WestPassage.returnHead)
}
for x in WestPassage.entries {
    barrier(shutters, x: x, halfX: WestPassage.entryHalf, z: WestPassage.entryZ, halfZ: WestPassage.halfDepth,
            minY: 0, maxY: WestPassage.head)
}
for x in WestPassage.walls {
    for z in WestPassage.wide {
        barrier(shutters, x: x, halfX: WestPassage.halfDepth, z: z, halfZ: WestPassage.halfWidth, minY: 0, maxY: WestPassage.head)
    }
}
barrier(SouthSuite.nodeName, x: SouthSuite.split, halfX: SouthSuite.halfThickness, z: (SouthSuite.rear + SouthSuite.front) / 2,
        halfZ: (SouthSuite.front - SouthSuite.rear) / 2, minY: World.deck, maxY: SouthSuite.ceiling)
if extractor.layerOrder.contains(ParkedCars.nodeName) {
    layerBarriers[ParkedCars.nodeName] = world.parkedCars.map { PackBarrier(solid: $0, minY: world.solids[$0].y0, maxY: world.solids[$0].y1) }
}
let navigationData = PackNavigation.encode(solids: solids, points: points)
try navigationData.write(to: output.appendingPathComponent("navigation.bin"))
let lifts = world.elevators.map { e in
    PackLift(center: [e.center.x, e.center.y], doorOffset: [e.doorOffset.x, e.doorOffset.y],
             reverseUpperDoor: e.reverseUpperDoor, stops: e.stops, half: e.half, car: e.car, barriers: e.barriers,
             doorHeight: e.compactDoors ? 2.13 : 3, selectable: e.bankNumber != nil || e.compactDoors, bank: e.bankNumber)
}
var connections: [PackConnection] = []
for (i, s) in world.solids.enumerated() where s.isRamp {
    let flat = abs(s.rampYA - s.rampYB) < 0.01
    if flat && s.conveyor == 0 { continue }
    let width = simd_distance(s.pts[0], s.pts[s.pts.count - 1])
    connections.append(PackConnection(kind: s.conveyor > 0 ? (flat ? .movingWalk : .escalator) : .incline,
                                      from: [s.rampA.x, s.rampYA, s.rampA.y], to: [s.rampB.x, s.rampYB, s.rampB.y],
                                      width: width, solid: i, lift: nil, oneWay: s.oneWay))
}
for (i, e) in world.elevators.enumerated() {
    connections.append(PackConnection(kind: .lift, from: [e.center.x, e.stops[0], e.center.y],
                                      to: [e.center.x, e.stops[e.stops.count - 1], e.center.y], width: e.half * 2,
                                      solid: nil, lift: i, oneWay: false))
}

let spawns = world.teleports.map { t in
    PackSpawn(name: t.name, position: [t.pos.x, t.pos.y, t.pos.z], yaw: t.yaw, pitch: t.pitch, fly: t.fly,
              fieldOfView: Float(t.fieldOfView),
              entrance: ["Entrance", "Station", "Exit", "Gate"].contains { t.name.contains($0) })
}
let levelRanges: [(Float, Float)] = [(-3, 4), (4, 11), (11, 31), (31, 41), (41, 49), (49, 57), (9.5, 19), (20, 25.4)]
let areas = world.areas.map { a -> PackArea in
    let range = a.underground ? (-60, -3) : levelRanges[a.level]
    return PackArea(name: a.name, localName: a.jp, floor: a.floorLabel, minY: range.0, maxY: range.1,
                    outline: a.pts.flatMap { [$0.x, $0.y] })
}

var navigationInfo = PackNavigationInfo(file: "navigation.bin", solids: solids.count, gridCell: 8,
                                        walker: ["radius": PackWalker.radius, "height": PackWalker.height,
                                                 "eye": PackWalker.eye, "stepHeight": PackWalker.stepHeight],
                                        lifts: lifts, connections: connections, routes: [])
let navigation = try PackNavigation(data: navigationData, info: navigationInfo)
func spawn(_ text: String) -> PackSpawn? { spawns.first { $0.name == text } ?? spawns.first { $0.name.contains(text) && !$0.fly } }
let wanted = [("Station to venue", "Rinkai Line", "Entrance Hall"), ("Yurikamome to venue", "Tokyo Big Sight Station", "Entrance Hall"),
              ("Venue to TFT", "Entrance Plaza", "TFT East Atrium"), ("Entrance to West 4F", "Entrance Hall", "West 4F Gallery"),
              ("Entrance to East Galleria", "Entrance Hall", "East Galleria"), ("Entrance to South Concourse", "Entrance Hall", "South Concourse")]
var routeLock = NSLock()
var routes = [PackRoute?](repeating: nil, count: wanted.count)
DispatchQueue.concurrentPerform(iterations: wanted.count) { i in
    let (name, from, to) = wanted[i]
    guard let a = spawn(from), let b = spawn(to),
          let planner = try? PackNavigation(data: navigationData, info: navigationInfo) else { return }
    let p = SIMD3(a.position[0], a.position[1], a.position[2]), q = SIMD3(b.position[0], b.position[1], b.position[2])
    guard let path = planner.route(from: p, to: q) else { return }
    var length: Float = 0
    for k in 1..<path.count { length += simd_distance(path[k - 1], path[k]) }
    routeLock.lock()
    routes[i] = PackRoute(name: name, from: a.name, to: b.name, length: length, points: path.flatMap { [$0.x, $0.y, $0.z] })
    routeLock.unlock()
}
for (i, route) in routes.enumerated() {
    log(route.map { "Route \($0.name): \(Int($0.length)) m, \($0.points.count / 3) points" } ?? "Route \(wanted[i].0): NOT FOUND")
}
navigationInfo.routes = routes.compactMap { $0 }
_ = navigation

func sample(_ contents: Any?, _ v: CGFloat) -> [Float] {
    guard let image = (contents as? NSImage)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [0.6, 0.75, 0.9] }
    let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(image, in: CGRect(x: -CGFloat(image.width) / 2, y: -CGFloat(image.height) * (1 - v),
                               width: CGFloat(image.width), height: CGFloat(image.height)))
    let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
    return [Float(p[0]) / 255, Float(p[1]) / 255, Float(p[2]) / 255]
}
func rgb(_ color: Any?) -> [Float] {
    guard let c = (color as? NSColor)?.usingColorSpace(.sRGB) else { return [1, 1, 1] }
    return [Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent)]
}
var environment = PackEnvironment(sunDirection: sunDirection, sunColor: sunColor,
                                  skyZenith: sample(scene.background.contents, 0.03),
                                  skyHorizon: sample(scene.background.contents, 0.47),
                                  fogColor: rgb(scene.fogColor), fogStart: Float(scene.fogStartDistance),
                                  fogEnd: Float(scene.fogEndDistance), sky: skyTexture, shadow: shadow)
environment.probe = probeTexture
// Strengths as the Mac camera exposes them: 1000 lumens is unit sunlight.
let lens = SceneBuilder.makeCamera().camera
environment.exposure = pow(2, Float(lens?.exposureOffset ?? 0))
environment.sunStrength = sunIntensity / 1000
environment.ambientStrength = Float(scene.lightingEnvironment.intensity)
environment.emissionStrength = 1
environment.bloom = [Float(lens?.bloomThreshold ?? 1), Float(lens?.bloomIntensity ?? 0)]
environment.shadowDistance = shadowDistance
environment.shadowFloor = shadowFloor

let locations = rules.enumerated().map { i, rule in
    PackLocation(id: rule.id, name: rule.name, floors: rule.packFloors, bounds: locationBounds[i].box)
}
let layers = extractor.layerOrder.map { PackLayer(name: $0, visible: extractor.shownLayers.contains($0), barriers: layerBarriers[$0]) }
let tileBytes = packTiles.reduce(0) { $0 + $1.fileBytes }
let textureBytes = usedTextures.reduce(0) { $0 + packTextures[$1].bytes }
func total(_ tier: Int?, _ value: (PackTile) -> Int) -> Int {
    packTiles.filter { $0.layer == nil && (tier == nil || $0.tier == tier) }.reduce(0) { $0 + value($1) }
}
var statistics: [String: Int] = [:]
statistics["triangles"] = total(nil) { $0.triangles }
statistics["farTriangles"] = total(0) { $0.triangles }
statistics["midTriangles"] = total(1) { $0.triangles }
statistics["nearTriangles"] = total(2) { $0.triangles }
statistics["tiles"] = packTiles.count
statistics["tileFileBytes"] = tileBytes
statistics["tileResidentBytes"] = total(nil) { $0.residentBytes }
statistics["farResidentBytes"] = total(0) { $0.residentBytes }
statistics["midResidentBytes"] = total(1) { $0.residentBytes }
statistics["nearResidentBytes"] = total(2) { $0.residentBytes }
statistics["materials"] = extractor.materials.count
statistics["textures"] = usedTextures.count
statistics["textureBytes"] = textureBytes
statistics["sharedMeshes"] = sharedMeshes.count
statistics["sharedInstances"] = sharedMeshes.reduce(0) { $0 + $1.instances }
statistics["residentBaseBytes"] = shared.residentBytes + movableFile.residentBytes
statistics["movables"] = movables.count
statistics["solids"] = solids.count
statistics["spawnPoints"] = spawns.count
for (name, count) in extractor.skipped { statistics["skipped " + name] = count }
let clockRows = [["America/Los_Angeles", "America/New_York", "Europe/London", "Europe/Paris", "Asia/Dubai"],
                 ["Asia/Kolkata", "Asia/Bangkok", "Asia/Singapore", "Asia/Tokyo", "Australia/Sydney"]]
let clocks = zip(extractor.clockMaterials.sorted { $0.0 < $1.0 }, clockRows).map {
    PackClock(material: $0.0.1, zones: $0.1, width: 1920, height: 120)
}
log("Found \(clocks.count) clock rows")
let losses = [
    "Lighting reimplements SceneKit's and differs from its frames by 1 to 3% on the reference views"
]
var manifest = PackManifest(generator: "BigSightPack bake 4", source: source, bounds: siteBounds.box, environment: environment,
                            tiers: tiers, locations: locations, materials: extractor.materials, textures: packTextures,
                            shared: shared, sharedMeshes: sharedMeshes, movableFile: movableFile, movables: movables,
                            layers: layers, tiles: packTiles, spawnPoints: spawns, areas: areas, navigation: navigationInfo,
                            statistics: statistics, losses: losses, clocks: clocks)
manifest.shaders = extractor.shaders
if web {
    manifest.compression = "deflate"
    manifest.fallbackTextures = "textures-bc"
}
log("Kept \(extractor.shaders.count) surface shaders")
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(manifest).write(to: output.appendingPathComponent("manifest.json"))
for (key, value) in statistics.sorted(by: { $0.key < $1.key }) { print("  \(key): \(value)") }
log("Wrote \(output.path)")
exit(routes.contains { $0 == nil } ? 1 : 0)
