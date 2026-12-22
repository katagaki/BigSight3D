import AppKit
import SceneKit
import SpriteKit

// Test AppKit dispatch and the real camera update without global input events.
_ = NSApplication.shared
let index = World.shared.teleports.firstIndex { $0.name == "West 5F Meeting Rooms" }!
UserDefaults.standard.register(defaults: ["startArea":index+1])
let view = GameView(frame:NSRect(x:0,y:0,width:960,height:600))
view.isPlaying = false
view.delegate = nil
let camera = view.pointOfView!
var time: TimeInterval = 0
func tick() {
    time += 1.0/60
    view.renderer(view,updateAtTime:time)
}
tick()
let start = camera.simdPosition
precondition(abs(start.y-World.westFifth-Player.eye)<0.01)
for (key,code,expected) in [("w",UInt16(13),V3(0,0,1)),("s",1,V3(0,0,-1)),("a",0,V3(1,0,0)),("d",2,V3(-1,0,0))] {
    func event(_ type:NSEvent.EventType) -> NSEvent {
        NSEvent.keyEvent(with:type,location:.zero,modifierFlags:[],timestamp:time,windowNumber:0,
                         context:nil,characters:key,charactersIgnoringModifiers:key,isARepeat:false,keyCode:code)!
    }
    let from = camera.simdPosition
    view.keyDown(with:event(.keyDown))
    for _ in 0..<5 { tick() }
    let moved = camera.simdPosition
    view.keyUp(with:event(.keyUp))
    tick()
    precondition(simd_distance(moved-from,expected*(5.5*5/60))<0.005, "Unexpected motion on \(key)")
    precondition(simd_distance(camera.simdPosition,moved)<0.001, "Continued moving after \(key) release")
    print("PASS",key,"press and release",moved-from)
}
precondition(simd_distance(start,camera.simdPosition)<0.005)

// Use the same menu command and camera as the live app. The Reception
// Entrance view faces car 2. Q must override its usual upward trip on 2F.
let entrance = NSMenuItem()
entrance.tag = World.shared.teleports.firstIndex { $0.name == "Reception Entrance" }!
view.teleportFromMenu(entrance)
tick()
func press(_ key:String,_ code:UInt16,_ frames:Int) {
    func event(_ type:NSEvent.EventType) -> NSEvent {
        NSEvent.keyEvent(with:type,location:.zero,modifierFlags:[],timestamp:time,windowNumber:0,
                         context:nil,characters:key,charactersIgnoringModifiers:key,isARepeat:false,keyCode:code)!
    }
    view.keyDown(with:event(.keyDown))
    for _ in 0..<frames { tick() }
    view.keyUp(with:event(.keyUp))
    tick()
}
press("w",13,128)
precondition(abs(camera.simdPosition.x-23.2)<0.3 && abs(camera.simdPosition.z+22.4)<0.3)
for (key,code,y) in [("e",UInt16(14),World.deck),("q",12,Float(0))] {
    press(key,code,3)
    for _ in 0..<72 { tick() }
    precondition(abs(camera.simdPosition.y-y-Player.eye)<0.05,"Lift did not respond to "+key)
    print("PASS car 2",key,camera.simdPosition)
}

let parking = NSMenuItem()
parking.tag = World.shared.teleports.firstIndex { $0.name == "P3 Lift Lobby" }!
view.teleportFromMenu(parking)
for _ in 0..<80 { tick() }
press("w",13,48)
precondition(abs(camera.simdPosition.z-398.8)<0.15)
for (key,code,stops) in [("e",UInt16(14),Array(2...7)),("q",12,Array((0...6).reversed()))] {
    for i in stops {
        press(key,code,3)
        for _ in 0..<70 { tick() }
        precondition(abs(camera.simdPosition.y-SouthGarage.heights[i]-Player.eye)<0.05,"P3 missed "+SouthGarage.labels[i])
        print("PASS P3",key,SouthGarage.labels[i])
    }
}

let linkMenu = NSMenuItem()
linkMenu.tag = World.shared.teleports.firstIndex { $0.name == "West–South Rooftop Link" }!
view.teleportFromMenu(linkMenu)
tick()
press("w",13,342)
precondition(abs(camera.simdPosition.z-228.35)<0.2 && abs(camera.simdPosition.y-World.upper-Player.eye)<0.06)
print("PASS West rooftop across South threshold")
press("s",1,342)
precondition(abs(camera.simdPosition.z-197)<0.2 && abs(camera.simdPosition.y-World.upper-Player.eye)<0.06)
print("PASS South threshold back to rooftop")

let restMenu = NSMenuItem()
restMenu.tag = World.shared.teleports.firstIndex { $0.name == "South Rest Area" }!
view.teleportFromMenu(restMenu)
tick()
let restStart = camera.simdPosition
press("w",13,30)
precondition(abs(simd_distance(restStart,camera.simdPosition)-2.75)<0.08)
press("s",1,30)
precondition(simd_distance(restStart,camera.simdPosition)<0.08)
print("PASS South Rest Area aisle and back")

let diningMenu = NSMenuItem()
diningMenu.tag = World.shared.teleports.firstIndex { $0.name == "FOOD SQUARE" }!
view.teleportFromMenu(diningMenu)
tick()
let diningStart = camera.simdPosition
press("w",13,30)
precondition(abs(simd_distance(diningStart,camera.simdPosition)-2.75)<0.08)
press("s",1,30)
precondition(simd_distance(diningStart,camera.simdPosition)<0.08)
print("PASS FOOD SQUARE entrance to counter aisle and back")

let terraceMenu = NSMenuItem()
terraceMenu.tag = World.shared.teleports.firstIndex { $0.name == "Terrace Lift" }!
view.teleportFromMenu(terraceMenu)
tick()
press("w",13,48)
for (key,code,y) in [("e",UInt16(14),World.southLanding),("q",12,World.deck)] {
    press(key,code,3)
    for _ in 0..<60 { tick() }
    precondition(abs(camera.simdPosition.y-y-Player.eye)<0.06,"Terrace lift missed stop")
    print("PASS Terrace lift",key,y)
}
terraceMenu.tag = World.shared.teleports.firstIndex { $0.name == "South Roof Terrace" }!
view.teleportFromMenu(terraceMenu)
tick()
press("w",13,180)
precondition(abs(camera.simdPosition.z-57.5)<0.15 && abs(camera.simdPosition.y-World.southLanding-Player.eye)<0.06)
print("PASS Terrace menu and promenade")

let arrivalLiftMenu = NSMenuItem()
arrivalLiftMenu.tag = World.shared.teleports.firstIndex { $0.name == "South Arrival Lifts" }!
view.teleportFromMenu(arrivalLiftMenu)
tick()
press("w",13,48)
for (key,code,y) in [("e",UInt16(14),World.southLanding),("e",14,World.upper),("q",12,World.southLanding),("q",12,World.deck)] {
    press(key,code,3)
    for _ in 0..<60 { tick() }
    precondition(abs(camera.simdPosition.y-y-Player.eye)<0.06,"South arrival missed stop")
    print("PASS South arrival",key,y)
}

for number in 1...4 {
    let upper = number>2
    let steps = upper ? 60 : 69
    let startX:Float = upper ? -94.55 : -83.65
    let cabinX:Float = upper ? -89.05 : -89.95
    let low:Float = upper ? World.deck : 0
    let high:Float = upper ? World.upper : World.deck
    let item = NSMenuItem()
    let name = "South \(number) Lift"
    item.tag = World.shared.teleports.firstIndex { $0.name == name }!
    view.teleportFromMenu(item)
    tick()
    press("w",13,steps)
    precondition(abs(camera.simdPosition.x-cabinX)<0.15,name+" threshold")
    for (key,code,y) in [("e",UInt16(14),high),("q",12,low)] {
        press(key,code,3)
        for _ in 0..<(upper ? 100 : 62) { tick() }
        precondition(abs(camera.simdPosition.y-y-Player.eye)<0.06,name+" missed stop")
        print("PASS",name,key,y)
    }
    press("s",1,steps)
    precondition(abs(camera.simdPosition.x-startX)<0.15,name+" exit")
    print("PASS",name,"exit")
}

let ship = NSMenuItem()
ship.tag = World.shared.teleports.firstIndex { $0.name == "Ariake Lift" }!
view.teleportFromMenu(ship)
for _ in 0..<90 { tick() }
press("w",13,48)
precondition(abs(camera.simdPosition.x+138.5)<0.17,"Ariake lift threshold")
for (key,code,index) in [("q",UInt16(12),1),("q",12,0),("e",14,1),("e",14,2)] {
    press(key,code,3)
    for _ in 0..<42 { tick() }
    precondition(abs(camera.simdPosition.y-Float(index)*World.deck/2-Player.eye)<0.06,"Ariake missed stop")
    print("PASS Ariake",key,index+1)
}

let eastEvents = view.scene!.rootNode.childNode(withName:SceneBuilder.eastPosters,recursively:false)!
precondition(eastEvents.isHidden && eastEvents.childNodes.count == 12)
for hidden in [false,true] {
    precondition(NSApp.sendAction(#selector(GameView.toggleGalleriaPosters(_:)),to:view,from:nil))
    tick()
    precondition(eastEvents.isHidden == hidden)
    print("PASS Galleria poster menu action hidden",hidden)
}
let roofShades = view.scene!.rootNode.childNode(withName:"Galleria roof shades",recursively:false) as! GalleriaShades
for hidden in [true,false] {
    precondition(NSApp.sendAction(#selector(GameView.toggleGalleriaShades(_:)),to:view,from:nil))
    tick()
    let expected = hidden ? roofShades.exposed : roofShades.covered
    precondition(roofShades.isHidden == hidden && roofShades.geometry != nil && expected != nil)
    precondition(roofShades.surfaces.count == 6 && roofShades.surfaces.allSatisfy {
        ($0.multiply.contents as AnyObject) === SceneBuilder.expectedContents(for: expected)
    })
    print("PASS Galleria roof menu, fabric and floor shadow hidden",hidden)
}
// Exercise the same action as View > Toggle West 1–2 Shutters.
let west = NSMenuItem()
west.tag = World.shared.teleports.firstIndex { $0.name == "West 2 Shutters" }!
view.teleportFromMenu(west)
tick()
let curtain = view.scene!.rootNode.childNode(withName:"West passage shutters",recursively:false)!
precondition(curtain.isHidden && !World.shared.westShuttersClosed)
for closed in [true,false] {
    view.toggleWestShutters(nil)
    tick()
    precondition(curtain.isHidden != closed && World.shared.westShuttersClosed == closed)
    print("PASS West shutter menu and visible geometry closed",closed)
}
for closed in [true,false] {
    for (i,p) in World.shared.eastPartitions.enumerated() {
        let item = NSMenuItem()
        item.tag = i
        view.toggleEastPartition(item)
        tick()
        let panel = view.scene!.rootNode.childNode(withName:p.name+" partition",recursively:false)!
        precondition(panel.isHidden != closed && World.shared.closedEast.contains(i) == closed)
        precondition((view.overlaySKScene?.childNode(withName:"//"+p.name+" divider") != nil) == closed)
        print("PASS",p.name,"menu, panel and map closed",closed)
    }
}

let suite = NSMenuItem()
suite.tag = World.shared.teleports.firstIndex { $0.name == "South Conference Room A" }!
view.teleportFromMenu(suite)
tick()
let divider = view.scene!.rootNode.childNode(withName:SouthSuite.nodeName,recursively:false)!
// Use literal names here. SpriteKit path queries interpret special characters.
func suiteDivider(in parent:SKNode) -> SKShapeNode? {
    if parent.name == "South A+B divider" { return parent as? SKShapeNode }
    for node in parent.children {
        if let result = suiteDivider(in:node) { return result }
    }
    return nil
}
for divided in [true,false] {
    precondition(NSApp.sendAction(#selector(GameView.toggleSouthSuite(_:)),to:view,from:suite))
    tick()
    precondition(divider.isHidden != divided && World.shared.southSuiteDivided == divided)
    let line = suiteDivider(in:view.overlaySKScene!)
    precondition((line != nil) == divided, "Missing or stale suite line, divided \(divided)")
    if let line { precondition(line.path!.boundingBox.height > 3 && line.parent?.parent?.isHidden == false) }
    print("PASS South A+B action, panels and map divided",divided)
}

let thermalMenu = NSMenuItem()
thermalMenu.tag = World.shared.teleports.firstIndex { $0.name == "Tower Solar Collectors" }!
view.teleportFromMenu(thermalMenu)
tick()
let thermalStart = camera.simdPosition
press("w",13,5)
precondition(camera.simdPosition.z < thermalStart.z-3 && camera.simdPosition.y < thermalStart.y)
press("s",1,5)
precondition(simd_distance(camera.simdPosition,thermalStart)<0.01)
print("PASS Tower solar collectors flyover and return")

let roofMenu = NSMenuItem()
roofMenu.tag = World.shared.teleports.firstIndex { $0.name == "South Solar Roofs" }!
view.teleportFromMenu(roofMenu)
tick()
let arrival = camera.simdPosition
precondition(arrival.y > 50 && arrival.z > 391)
press("w",13,30)
let approach = camera.simdPosition
precondition(approach.y < arrival.y && approach.z < arrival.z-15 && approach.x > arrival.x)
press("s",1,30)
precondition(simd_distance(camera.simdPosition,arrival)<0.01)
print("PASS South Solar Roofs menu, forward flight and return")
press("e",14,12)
precondition(abs(camera.simdPosition.y-arrival.y-9)<0.01)
press("q",12,12)
precondition(simd_distance(camera.simdPosition,arrival)<0.01)
print("PASS South Solar Roofs climb and descent")

for (destination, height) in [("TFT Skybridge",World.deck),("TFT Hall 1000",World.deck),
                              ("TFT 9F Meetings",TFTPlan.ninth),("Rinkai Platform",-8+World.rinkaiRise(109))] {
    let menu = NSMenuItem()
    menu.tag = World.shared.teleports.firstIndex { $0.name == destination }!
    view.teleportFromMenu(menu)
    tick()
    let origin = camera.simdPosition
    precondition(abs(origin.y-height-Player.eye)<0.06,destination)
    press("w",13,14)
    precondition(simd_distance(origin,camera.simdPosition)>0.7,destination)
    press("s",1,14)
    precondition(simd_distance(origin,camera.simdPosition)<0.06,destination)
    print("PASS",destination,"menu and walking")
}
