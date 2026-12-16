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
