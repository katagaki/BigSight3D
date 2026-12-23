import AppKit
import Metal
import SceneKit

struct Pose: Codable {
    let x,y,z,yaw,pitch,fov: Float
    let closed: Bool
    var near: Double?
}
// OUT POSES --worker accepts one JSON Request per line, until EOF or quit.
// The caller starts a fresh process whenever the binary or context changes.
struct Request: Decodable {
    let views: [String]
    var out: String?
    var poses: String?
}
struct Report: Encodable {
    let views: [String]
    var errors: [String] = []
    var timings: [String:Double] = [:]
    var status: Int32 = 0
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    print("Usage: preview OUT POSES [--worker | VIEW ...]")
    exit(2)
}
let worker = args.count == 4 && args[3] == "--worker"
func now() -> Double { ProcessInfo.processInfo.systemUptime }
let begin = now()
var report = Report(views:[])
func finish(_ prefix:String, since start:Double) throws {
    report.status = report.errors.isEmpty ? 0 : 1
    report.timings["total_s"] = now()-start
    let data = try JSONEncoder().encode(report)
    print(prefix,String(decoding:data,as:UTF8.self))
    fflush(stdout)
}
func check(_ ok:Bool,_ name:String) {
    if !ok { report.errors.append(name) }
    if !worker { print(ok ? "PASS" : "FAIL",name) }
}

let context:Data
do {
    context = try Data(contentsOf:URL(fileURLWithPath:"Shared/Resources/context.json"))
} catch {
    report.errors.append(String(describing:error))
    try finish(worker ? "PREVIEW_READY" : "Preview timings",since:begin)
    exit(report.status)
}
let loaded = now()
let world = World(contextData:context)
let built = now()
report.timings["context_s"] = loaded-begin
report.timings["world_s"] = built-loaded
func cross(_ start:V3,_ end:V3,_ label:String) {
    var player = Player()
    player.pos = start
    player.yaw = atan2(start.x-end.x,start.z-end.z)
    var keys = MoveInput()
    keys.forward = 1
    for _ in 0..<300 {
        player.step(keys,dt:1/60.0,world:world)
        if simd_distance(player.pos,end)<0.2 { break }
    }
    check(simd_distance(player.pos,end)<0.2,label)
}
func targetedChecks() {
    let start = now()
    let deck = World.deck
    cross(V3(26,0,108.27),V3(32,0,108.27),"West 1 marker")
    cross(V3(-11,0,107.3),V3(-16,0,107.3),"West 2 marker")
    cross(V3(101,deck,-13),V3(101,deck,-17),"Entrance guide bypass")
    cross(V3(-5,0,279),V3(-23,0,279),"South 1 truck opening")
    cross(V3(-5,World.upper,349.9),V3(-23,World.upper,349.9),"South 4 truck opening")
    check(world.beams.filter { $0.mat == .eastSteel && $0.width==0.248 }.count==240,"East roof diamonds")
    check(world.beams.filter { $0.mat == .canopy && $0.width==0.387 }.count==288,"P3 shelves")
    check(world.prisms.filter { $0.mat == .rail && abs($0.y0-deck-0.107)<0.001 && abs($0.y1-deck-1.018)<0.001 }.count==world.galleryScreens.count*2,"East glass supports")
    check(world.bridgeFaces.filter { $0.4 == .towerSkin && $0.0.z < -42 && $0.0.y>=45.37 }.count==8,"Tower cap")
    check(world.airOutlets.filter { $0.radius==0.284 && $0.center.y==11.44 }.count==228,"West registers")
    check(world.beams.filter { abs($0.p0.y-33.318)<0.001 && $0.mat == .pierFrame }.count==7,"Tower grille")
    check(world.prisms.filter { $0.mat == .pierFrame && abs($0.y0-11.928)<0.001 && abs($0.y1-12.326)<0.001 }.count==144,"East register trim")
    let trays = world.prisms.filter { $0.mat == .ceiling && abs($0.y1-4.8)<0.001 }
    for (i,bay) in (EastGalleriaGrid.south+EastGalleriaGrid.north).enumerated() {
        for hand:Float in [-1,1] {
            let x = (bay.0+bay.1)/2+hand*9
            for (z,h) in [(i<3 ? Float(14.7) : -22, Float(3.4)), (i<3 ? 18 : -25, 3.9)] {
                let q = P2(391+(x-391)*EastGalleriaGrid.scale,z)
                check(trays.contains { abs($0.y0-h)<0.001 && Poly.contains($0.pts,q) },
                      "East lobby "+String(i+1)+" ceiling "+String(h)+" at "+String(q.x))
            }
        }
    }
    check(world.prisms.filter { $0.mat == .shellMetal && $0.y0 == 52.6 && $0.y1 == 57.09 }.count == 4,
          "Tower projecting roof supports")
    for x in WestPassage.returns {
        check(!world.setWestShutters(closed:true,player:V3(x,0,WestPassage.returnZ)), "Occupied side shutter")
    }
    report.timings["checks_s"] = now()-start
}
targetedChecks()
if !worker { print("Targeted checks seconds",now()-begin) }
if args.count == 3 || (worker && !report.errors.isEmpty) {
    try finish(worker ? "PREVIEW_READY" : "Preview timings",since:begin)
    exit(report.status)
}

let sceneStart = now()
let scene = SceneBuilder.makeScene(world:world)
let sceneBuilt = now()
let cam = SceneBuilder.makeCamera()
scene.rootNode.addChildNode(cam)
let renderer = SCNRenderer(device:MTLCreateSystemDefaultDevice(),options:nil)
renderer.scene = scene
renderer.pointOfView = cam
let ready = now()
report.timings["scene_s"] = sceneBuilt-sceneStart
report.timings["renderer_s"] = ready-sceneBuilt

// Match both open intervals around toggleCoverage() in Checks/main.swift.
// Pose.closed records West shutters only, independent of the fabric roof.
let openRoof: Set<String> = ["galleria-stone-open","gallery-east2-open",
                             "galleria-roof-open","galleria-pendant","galleria-roof-web"]
let shades = scene.rootNode.childNode(withName:"Galleria roof shades",recursively:false) as? GalleriaShades
let baselineClosed = world.westShuttersClosed
let baselineCamera = cam.simdTransform
let baselineFOV = cam.camera?.fieldOfView ?? 60
let baselineNear = cam.camera?.zNear ?? 0.2
func setShutters(_ closed:Bool) {
    guard closed != world.westShuttersClosed else { return }
    check(world.setWestShutters(closed:closed,player:V3(8.3,0,160)), "Set West shutters")
    SceneBuilder.syncWestShutters(world,root:scene.rootNode)
}
func syncDoors() {
    SceneBuilder.syncEntranceDoors(root:scene.rootNode,eye:cam.simdPosition)
    SceneBuilder.syncEastGates(world,root:scene.rootNode,eye:cam.simdPosition)
}
func resetScene() {
    if let shades, shades.isHidden { shades.toggleCoverage() }
    setShutters(baselineClosed)
    cam.simdTransform = baselineCamera
    cam.camera?.fieldOfView = baselineFOV
    cam.camera?.zNear = baselineNear
    syncDoors()
}
func render(_ request:Request) throws {
    guard !request.views.isEmpty else { return }
    let start = now()
    let out = URL(fileURLWithPath:request.out ?? args[1])
    let catalog = URL(fileURLWithPath:request.poses ?? args[2])
    let poses = try JSONDecoder().decode([String:Pose].self,from:Data(contentsOf:catalog))
    report.timings["catalog_s"] = now()-start
    defer { resetScene() }
    for name in request.views {
        guard let pose = poses[name], !name.contains("/") else {
            check(false,"Unknown camera "+name)
            continue
        }
        try autoreleasepool {
            let sync = now()
            let lift = ["yagura-call","yagura-through"].contains(name) ? world.elevators.first { $0.yagura } : nil
            let saved = lift.map { ($0.y,$0.at,$0.moving) }
            if let lift {
                lift.y = World.deck
                lift.at = 1
                lift.moving = false
                SceneBuilder.syncElevators(world,root:scene.rootNode)
            }
            defer {
                if let lift, let saved {
                    (lift.y,lift.at,lift.moving) = saved
                    SceneBuilder.syncElevators(world,root:scene.rootNode)
                }
            }
            setShutters(pose.closed)
            if let shades {
                if shades.isHidden != openRoof.contains(name) { shades.toggleCoverage() }
            } else if openRoof.contains(name) {
                check(false,"Missing Galleria roof shades")
                return
            }
            cam.simdPosition = V3(pose.x,pose.y,pose.z)
            cam.simdEulerAngles = V3(pose.pitch,pose.yaw,0)
            cam.camera?.fieldOfView = CGFloat(pose.fov)
            cam.camera?.zNear = pose.near ?? baselineNear
            syncDoors()
            let size = CGSize(width:name=="hall-atrium-photo40" ? 1200 : 1280,height:800)
            let snapshot = now()
            report.timings["sync_s",default:0] += snapshot-sync
            let frame = renderer.snapshot(atTime:0,with:size,antialiasingMode:.multisampling4X)
            let inspect = now()
            report.timings["snapshot_s",default:0] += inspect-snapshot
            guard let tiff = frame.tiffRepresentation, let bitmap = NSBitmapImageRep(data:tiff) else {
                check(false,"Read frame "+name)
                return
            }
            var pink = 0, lo:CGFloat = 1, hi:CGFloat = 0
            for y in stride(from:0,to:bitmap.pixelsHigh,by:16) {
                for x in stride(from:0,to:bitmap.pixelsWide,by:16) {
                    if let c = bitmap.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) {
                        if c.redComponent>0.93 && c.blueComponent>0.93 && c.greenComponent<0.08 { pink += 1 }
                        lo = min(lo,c.greenComponent)
                        hi = max(hi,c.greenComponent)
                    }
                }
            }
            check(pink==0 && hi-lo>0.04,"Frame "+name)
            let png = now()
            report.timings["inspect_s",default:0] += png-inspect
            guard let data = bitmap.representation(using:.png,properties:[:]) else {
                check(false,"Encode frame "+name)
                return
            }
            try data.write(to:out.appendingPathComponent(name+".png"),options:.atomic)
            report.timings["png_s",default:0] += now()-png
        }
    }
}

if worker {
    try finish("PREVIEW_READY",since:begin)
    while let line = readLine(), line != "quit" {
        try autoreleasepool {
            let start = now()
            report = Report(views:[])
            do {
                let request = try JSONDecoder().decode(Request.self,from:Data(line.utf8))
                report = Report(views:request.views)
                targetedChecks()
                try render(request)
            } catch {
                report.errors.append(String(describing:error))
            }
            try finish("PREVIEW_RESULT",since:start)
        }
    }
} else {
    print("Scene ready seconds",ready-begin)
    let views = Array(args.dropFirst(3))
    report = Report(views:views,errors:report.errors,timings:report.timings)
    try render(Request(views:views))
    print("Selected frames seconds",now()-ready)
    try finish("Preview timings",since:begin)
    exit(report.status)
}
