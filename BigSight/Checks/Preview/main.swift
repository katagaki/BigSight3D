import AppKit
import Metal
import SceneKit

struct Pose: Codable {
    let x,y,z,yaw,pitch,fov: Float
    let closed: Bool
}
let args = CommandLine.arguments
let out = URL(fileURLWithPath:args[1])
let poses = try JSONDecoder().decode([String:Pose].self,from:Data(contentsOf:URL(fileURLWithPath:args[2])))
let begin = ProcessInfo.processInfo.systemUptime
let world = World(contextData:try Data(contentsOf:URL(fileURLWithPath:"Shared/Resources/context.json")))
var errors = 0
func check(_ ok: Bool, _ name: String) {
    if !ok { errors += 1 }
    print(ok ? "PASS" : "FAIL",name)
}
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
print("Targeted checks seconds",ProcessInfo.processInfo.systemUptime-begin)
if args.count==3 { exit(errors==0 ? 0 : 1) }
let scene = SceneBuilder.makeScene(world:world)
let cam = SceneBuilder.makeCamera()
scene.rootNode.addChildNode(cam)
let renderer = SCNRenderer(device:MTLCreateSystemDefaultDevice(),options:nil)
renderer.scene = scene
renderer.pointOfView = cam
let ready = ProcessInfo.processInfo.systemUptime
print("Scene ready seconds",ready-begin)
for name in args.dropFirst(3) {
    guard let pose = poses[name] else { check(false,"Unknown camera "+name); continue }
    try autoreleasepool {
        if pose.closed != world.westShuttersClosed {
            _ = world.setWestShutters(closed:pose.closed,player:V3(8.3,0,160))
            SceneBuilder.syncWestShutters(world,root:scene.rootNode)
        }
        cam.simdPosition = V3(pose.x,pose.y,pose.z)
        cam.simdEulerAngles = V3(pose.pitch,pose.yaw,0)
        cam.camera?.fieldOfView = CGFloat(pose.fov)
        SceneBuilder.syncEntranceDoors(root:scene.rootNode,eye:cam.simdPosition)
        SceneBuilder.syncEastGates(world,root:scene.rootNode,eye:cam.simdPosition)
        let size = CGSize(width:name=="hall-atrium-photo40" ? 1200 : 1280,height:800)
        let frame = renderer.snapshot(atTime:0,with:size,antialiasingMode:.multisampling4X)
        let bitmap = NSBitmapImageRep(data:frame.tiffRepresentation!)!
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
        try bitmap.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(name+".png"),options:.atomic)
    }
}
print("Selected frames seconds",ProcessInfo.processInfo.systemUptime-ready)
exit(errors==0 ? 0 : 1)
