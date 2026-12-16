import AppKit
import SceneKit
import Metal

let out = CommandLine.arguments[1]
let world = World(contextData: try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
print("prisms", world.prisms.count, "solids", world.solids.count, "trees", world.trees.count)

var failures = 0
var rider = Player()
func tw(_ x: Float, _ z: Float) -> Float {
    if x >= -41.2 && x < 47.9 && z >= -52.6 && z <= 45.8 { return x - 7.4 }
    if x >= 230 && x <= 558.5 && z >= -130 && z <= 130 { return 391 + (x - 391) * 1.0516 }
    if x >= -99.5 && x <= -83.5 && z >= -30 && z <= 211.5 { return x - 10 }
    return x
}
func zw(_ x: Float, _ z: Float) -> Float {
    if x >= -41.2 && x < 47.9 && z >= -52.6 && z <= 45.8 { return z + 3.4 }
    if x >= 47.9 && x <= 104 && z >= -23.6 && z <= -23.5 { return z + 3.4 }
    return z
}
func walk(_ name: String, from start0: V3?, _ waypoints0: [(Float, Float)], wait: Float = 0, barrier: Bool = false, expectY: Float, area: String, worldSpace: Bool = false, tolerance: Float = 0.6) {
    let start = worldSpace ? start0 : start0.map { V3(tw($0.x, $0.z), $0.y, zw($0.x, $0.z)) }
    let waypoints = worldSpace ? waypoints0 : waypoints0.map { (tw($0.0, $0.1), zw($0.0, $0.1)) }
    var p = rider
    if let start { p = Player(); p.pos = start }
    var ok = true
    for w in waypoints {
        var n = 0
        while simd_distance(P2(p.pos.x, p.pos.z), P2(w.0, w.1)) > tolerance {
            p.yaw = atan2(-(w.0 - p.pos.x), -(w.1 - p.pos.z))
            var input = MoveInput()
            input.forward = 1
            world.updateElevators(dt: 1.0 / 60, player: p)
            p.step(input, dt: 1.0 / 60, world: world)
            n += 1
            if n > 60 * 90 { ok = false; break }
        }
        if !ok { if !barrier { print("   stuck heading to", w, "at", p.pos) }; break }
    }
    for _ in 0..<Int(wait * 60) {
        world.updateElevators(dt: 1.0 / 60, player: p)
        p.step(MoveInput(), dt: 1.0 / 60, world: world)
    }
    rider = p
    let a = world.area(at: p.pos)?.name ?? "-"
    ok = (ok != barrier) && abs(p.pos.y - expectY) < 0.2 && a.contains(area)
    if !ok { failures += 1 }
    print(ok ? "PASS" : "FAIL", name, p.pos, a)
}
if CommandLine.arguments.count > 4, CommandLine.arguments[3] == "probe" {
    let c = CommandLine.arguments[4].split(separator: ",").map { Float($0)! }
    for s in world.solids where s.inBounds(P2(c[0], c[1]), margin: 0.1) && Poly.contains(s.pts, P2(c[0], c[1])) {
        print(s.y0, s.top(at: P2(c[0], c[1])), s.pts.count, s.lo, s.hi, s.isRamp, s.hollow)
    }
    exit(0)
}
private let d = World.deck, u = World.upper
walk("Rinkai gates -> escalator -> platform", from: V3(99.3, 0, -528), [(99.3, -536), (99.35, -542), (95, -543), (91.5, -545.25), (72, -545.25), (71, -543.2)], expectY: -8, area: "Rinkai Line Platform")
walk("Rinkai platform -> end stairs -> concourse", from: V3(160, -8, -543.2), [(155.5, -545.25), (136.5, -545.25), (135.5, -542.5), (99.35, -542), (99.3, -530)], expectY: 0, area: "-")
walk("Rinkai lift up", from: V3(106, -8, -543.3), [(103, -545.25), (100.4, -545.25)], wait: 8, expectY: 0, area: "Kokusai-Tenjijo Station")
walk("Rinkai station -> Big Sight deck", from: V3(99.3, 0, -530), [(99.5, -522), (50, -520), (36, -517), (35.5, -345), (20, -326), (20, -283), (9.5, -272), (3, -262), (3, -230), (0, -120)], expectY: World.deck, area: "Yagura")
walk("South truck ramp 4F -> ground", from: V3(-3, World.upper, 390), [(-0.7, 398), (-0.7, 440.8), (-97, 440.8)], expectY: 0, area: "-")
// The 4F sheet shows a transverse landing before the apron. Start on
// the same ground approach, then take the middle of the two-lane slope.
walk("West truck ramp -> 4F road",from:V3(123,0,30),[(127.45,39),(127.45,184.7),(112,184.7),(112,150)],expectY:World.upper,area:"West 4F Truck Road",tolerance:0.12)
walk("West 4F apron to ground ramp",from:nil,[(112,184.7),(127.45,184.7),(127.45,39),(121.5,18)],expectY:0,area:"Covered Drive",worldSpace:true,tolerance:0.12)
walk("West 4F lengthwise apron to corner",from:V3(111,World.upper,65),[(111,209),(24,209)],expectY:World.upper,area:"West 4F Truck Road",worldSpace:true)
walk("West ramp parapet",from:V3(127.45,7.5,111.35),[(134,111.35)],barrier:true,expectY:7.5,area:"West Truck Ramp",worldSpace:true)
walk("Below the middle of the West ramp",from:V3(127.45,0,111.35),[(126,111.35)],expectY:0,area:"West 1 Loading Yard",worldSpace:true)
for (index,z) in [Float(85.3),129.3,173].enumerated() {
    for level in [0,1] {
        let h:Float = level==0 ? 0 : World.upper
        let hall = level==0 ? "West 1" : (index==2 ? "West 4" : "West 3")
        let yard = level==0 ? "West 1 Loading Yard" : "West 4F Truck Road"
        for off:Float in [-3,0,3] {
            walk("Apron to \(hall) via \(z+off)",from:V3(112,h,z+off),[(90,z+off)],expectY:h,area:hall,worldSpace:true,tolerance:0.12)
            walk("Return to \(yard) via \(z+off)",from:nil,[(112,z+off)],expectY:h,area:yard,worldSpace:true,tolerance:0.12)
        }
    }
}
for (x,h) in [(Float(75),Float(0)),(30.4,0),(75,u),(30.6,u),(-13.7,u)] {
    for off:Float in [-3,0,3] {
        walk("West end door at \(x+off) height \(h)",from:V3(x+off,h,210),[(x+off,191)],expectY:h,area:h==0 ? "West 1" : "West 4",worldSpace:true,tolerance:0.12)
        walk("West end return at \(x+off) height \(h)",from:nil,[(x+off,210)],expectY:h,area:h==0 ? "West 1 Loading Yard" : "West 4F Truck Road",worldSpace:true,tolerance:0.12)
    }
}
walk("West 1 yard around the corner",from:V3(111,0,185),[(111,208),(30.4,208)],expectY:0,area:"West 1 Loading Yard",worldSpace:true)
for z:Float in [72.3,81.56,93.33,113.81,125.59,193.16] {
    let stop:Float = z>90 && z<190 ? 129.8 : 122.4
    walk("West yard stall access \(z)",from:V3(112,0,z),[(stop,z)],expectY:0,area:"West 1 Loading Yard",worldSpace:true,tolerance:0.1)
}
for dest in world.teleports where ["West 1 Loading Yard","West Truck Ramp"].contains(dest.name) {
    if let i = world.teleports.firstIndex(where:{$0.name==dest.name}) { print(dest.name,"startArea",i+1) }
}

// Both split stair cores and the two vehicle lanes serve every P3 deck.
for x:Float in [-89,-8] {
    for i in 1...7 {
        walk("P3 stair \(x) up to \(i)",from:V3(x-0.83,SouthGarage.heights[i-1],411),
             [(x-0.83,418.25),(x+0.83,418.25),(x+0.83,411)],expectY:SouthGarage.heights[i],area:"South Parking",worldSpace:true,tolerance:0.1)
        walk("P3 stair \(x) down from \(i)",from:nil,
             [(x+0.83,418.25),(x-0.83,418.25),(x-0.83,411)],expectY:SouthGarage.heights[i-1],area:"South Parking",worldSpace:true,tolerance:0.1)
    }
}
for i in 1...7 {
    let y = SouthGarage.heights[i]
    walk("P3 ramp up to \(i)",from:V3(-63,SouthGarage.heights[i-1],422),[(-22,422)],expectY:y,area:"South Parking",worldSpace:true)
    walk("P3 ramp down from \(i)",from:V3(-22,y,426),[(-63,426)],expectY:SouthGarage.heights[i-1],area:"South Parking",worldSpace:true)
    walk("P3 circulation \(i)",from:V3(-22,y,424),[(-15,421),(-13,415),(-16,409),(-22,407),(-74,407),(-81,410),(-83,416),(-80,422),(-74,424),(-62,424)],expectY:y,area:"South Parking",worldSpace:true)
}
walk("P3 entrance to accessible bays",from:V3(-2,0,405),[(-80,405),(-76.35,401)],expectY:0,area:"South Parking",worldSpace:true)
for i in 0..<8 {
    let x:Float = -76.35+Float(i/2)*8.61+Float(i%2)*3.52
    walk("P3 accessible space \(i) to lifts",from:V3(x,0,401),[(x,405),(-88.65,405),(-88.65,402)],expectY:0,area:"South Parking",worldSpace:true)
}
for (j,x) in SouthGarage.lifts.enumerated() {
    let y:Float = j==0 ? World.deck : World.upper
    walk("P3 enter car \(j)",from:V3(x,0,402.5),[(x,398.8)],wait:j==0 ? 2.4 : 13.4,expectY:y,area:"South Parking",worldSpace:true,tolerance:0.1)
    walk("P3 lift \(j) to South Halls",from:nil,[(x,404),(-96.7,404),(-96.7,393),(-96.05,390.8),(-94,389.6),(-94,385)],expectY:y,area:j==0 ? "South Concourse" : "South Gallery",worldSpace:true,tolerance:0.12)
}
walk("car park 5F -> South 4F gallery", from: V3(-80, World.upper, 404), [(-96, 404), (-96.7, 393), (-96.05, 390.8), (-94, 389.6), (-94, 385)], expectY: World.upper, area: "South Gallery")
walk("car park 2F -> South 2F", from: V3(-80, World.deck, 404), [(-96, 404), (-96.7, 393), (-96.05, 390.8), (-94, 389.6), (-94, 385)], expectY: World.deck, area: "South Concourse 2F")
for side:Float in [-1,1] {
    let lane = Float(-175.15)+side*2.38
    walk("U11 full boarding aisle",from:V3(-206,13,lane),[(-152.5,lane)],expectY:13,area:"Platform",worldSpace:true)
    walk("U11 screen wall",from:V3(-186.3,13,lane),[(-186.3,lane+side*2.5)],barrier:true,expectY:13,area:"Platform",worldSpace:true)
    verify(!world.prisms.contains { item in
        item.mat == .rail && abs(item.y1-14.12)<0.005 &&
        item.pts.contains { abs($0.y+175.15-side*3.75)<0.2 } && abs(Poly.area(item.pts))>3
    },"No extra deck rail along platform screens \(side)")
    let pads = world.prisms.filter { p in
        p.mat == .safetyYellow && abs(p.y1-13.08)<0.001 && abs(Poly.area(p.pts)-0.85)<0.01 &&
        p.pts.allSatisfy { abs($0.y+175.15-side*3.2)<0.27 }
    }
    verify(pads.count == 12,"U11 two boarding positions per car on side \(side)")
}
walk("platform->gates->plaza->entrance hall", from: V3(-204, 13, -177.7),
     [(-177, -177.7), (-176, -175.9), (-161, -175.9), (-158, -175.1), (-153, -175.1), (-123.5, -175), (-123.5, -154),
      (-110, -152.6), (-97.6, -152.5), (-46.8, -99.5), (-25, -80), (-21, -70.2), (0.6, -70.2), (0.6, -53), (0, -50), (0, -30), (21, -14), (33, -9.15), (43, -9.15), (56, -4), (100, -4)], expectY: d, area: "Entrance Hall")
walk("concourse->stairs->platform", from: V3(-150, d, -175), [(-153, -175.1), (-158, -175.1), (-170, -182), (-179, -182), (-179, -175.15), (-198.3, -175.15), (-198.3, -177.6)],
     expectY: 13, area: "Platform")
for (exit,z,side) in [("2A",Float(-153.5),Float(1)),("1A",-196.7,-1)] {
    let motor = z+side*2.1
    walk(exit+" stairs up",from:V3(-145,0,z),[(-123.5,z),(-123.5,-175)],expectY:d,area:"Station Walkway",worldSpace:true)
    walk(exit+" stairs down",from:nil,[(-123.5,z),(-145,z)],expectY:0,area:"-",worldSpace:true)
    walk(exit+" ride from street",from:V3(-142.8,0,motor),[(-141.2,motor)],wait:19,expectY:d,area:"Station Exit "+exit,worldSpace:true,tolerance:0.1)
    walk(exit+" escalator exit to gates",from:nil,[(-123.5,motor),(-123.5,-175),(-150,-175)],expectY:d,area:"Station",worldSpace:true)
    for (x,h) in [(Float(-133.44),d-1.92),(-138.88,d-3.84)] {
        verify([-0.6,0,0.6].allSatisfy { abs(world.ground(P2(x+$0,z),y:h)-h)<0.01 },exit+" flat landing at x=\(x)")
        walk(exit+" landing divider",from:V3(x,h,z),[(x,motor)],barrier:true,expectY:h,area:"Station Exit "+exit,worldSpace:true)
    }
}
walk("station steps to ground", from: V3(-123.5, d, -160), [(-125, -153.5), (-152, -153.5)], expectY: 0, area: "-")
walk("rail holds on plaza edge", from: V3(22, d, -90), [(60, -90)], barrier: true, expectY: d, area: "Entrance Approach")
walk("yagura bridge to ground", from: V3(-25, d, -100), [(3, -112), (3, -262)], expectY: 0, area: "-")
walk("plaza->elevator up", from: V3(42, d, -25.8), [(30.6, -25.8)], wait: 7.6, expectY: 35.15, area: "6F")
walk("leave car->6F east corridor", from: nil, [(38.5, -25.8), (38.5, -18.5), (33, -15), (29, -13)], expectY: 35.15, area: "6F")
walk("escalator 6F->7F", from: nil, [(31, -18.2), (34.2, -17.8), (34.2, -14.5)], wait: 50, expectY: 43.55, area: "7F")
walk("7F->conference hall", from: nil, [(34.2, 8.6), (30, 8.6), (30, -3.4), (24.2, -3.4)], expectY: 43.55, area: "International")
walk("7F->elevator->8F", from: nil, [(29.2, -3.4), (29.2, -0.4), (27.7, 8.6), (38, 10), (38, 17.5), (30.6, 17.5)], wait: 5, expectY: 52.6, area: "8F")
walk("8F room 801", from: nil, [(37.5, 17.5), (37.5, 13), (27.5, 13), (24.7, 13.4), (23.2, 16.2), (14.9, 16.2), (14.9, 22.64), (12.2, 22.64)], expectY: 52.6, area: "801")
walk("called elevator arrives", from: V3(38, 35.15, 19), [], wait: 12, expectY: 35.15, area: "6F")
if let index = world.teleports.firstIndex(where: { $0.name == "Information Counter" }) {
    print("Information startArea",index+1)
}
for (name,x,z,end) in [("Visitor & Business Center",Float(75),Float(6.9),Float(17.6)),
                       ("Day Shop Entrance",109.5,4.5,18.7),("BREW",131.5,4,18.6),("Service Corner",73.4,-10.7,-23.5)] {
    walk(name+" enter",from:V3(x,d,z),[(x,end)],expectY:d,area:name,worldSpace:true,tolerance:0.12)
    walk(name+" return",from:nil,[(x,z)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
}
walk("Day Shop glazing",from:V3(103,d,10),[(103,14)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Day Shop middle aisle",from:V3(109.5,d,16.5),[(103,16.5)],expectY:d,area:"Day Shop",worldSpace:true)
walk("BREW order counter",from:V3(122,d,4),[(122,12)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Copy stations",from:V3(75,d,16.5),[(70.5,16.5),(70.5,19)],expectY:d,area:"Visitor",worldSpace:true)
walk("Service Corner carts",from:V3(69,d,-12),[(69,-16)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Business center to West exit",from:V3(75,d,11),[(62.7,11),(62.7,21)],expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Information counter front",from:V3(60,d,-6.5),[(60,-14)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
for x: Float in [57.13,57.82] {
    walk("Information stand collision \(x)",from:V3(x,d,-11.5),[(x,-14.2)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.1)
}
walk("Plaza past map rack to desk",from:V3(54,d,-12.1),[(57.13,-12.1),(60,-12.1),(63,-12.1)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.1)
walk("Information to foyer landing",from:V3(60,d,-11.9),[(63,-11.9),(63,-17.6)],expectY:d,area:"Entrance Hall",worldSpace:true)
let directoryFaces = world.signs.filter { $0.text == "館内案内  Hall Guide" }
verify(directoryFaces.count == 2 && directoryFaces.allSatisfy {
    $0.width == 2.295 && $0.height == 1.765 && abs($0.pos.y-d-1.42)<0.001
},"Hall directory visible panel dimensions")
verify(world.prisms.contains { p in
    p.mat == .shellMetal && abs(p.y1-d-2.63)<0.001 &&
    p.pts.contains { abs($0.x-76.335)<0.001 && abs($0.y-1.9)<0.001 } &&
    p.pts.contains { abs($0.y-3.1)<0.001 }
},"Hall directory curved header and overall height")
// A curved plinth can deflect a walker around its ends. Measure
// contact during the approach instead of testing eventual arrival.
for side:Float in [-1,1] {
    var walker = Player()
    walker.pos = V3(75.9+side*3,d,1.9)
    var input = MoveInput()
    input.strafe = -side
    let base = world.prisms.first { item in
        item.mat == .shellMetal && abs(item.y1-d-0.52)<0.001 &&
        Poly.contains(item.pts,P2(75.9,1.9))
    }
    var clearance:Float = 10
    var reachedFace = false
    for _ in 0..<60 {
        walker.step(input,dt:1.0/60,world:world)
        let point = P2(walker.pos.x,walker.pos.z)
        if let base {
            let gap = Poly.contains(base.pts,point) ? 0 : Poly.edgeDistance(base.pts,point)
            clearance = min(clearance,gap)
            if gap < Player.radius+0.01 && abs(point.y-1.9)<0.15 &&
               (point.x-75.9)*side > 0.75 { reachedFace = true }
        }
    }
    verify(reachedFace && clearance >= Player.radius-0.002,"Hall directory curved base contact \(side)")
}
walk("Hall directory west aisle",from:V3(72,d,3.8),[(80,3.8)],expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Hall directory east aisle",from:V3(80,d,0),[(72,0)],expectY:d,area:"Entrance Hall",worldSpace:true)
let roofEnd = EntranceRoof.frames.last!
let mainRoof = world.gables.first { $0.openStart && $0.alongX && $0.mat == .glass }
verify(mainRoof.map { g in
    let seam = roofEnd.point(1,1)
    return g.x0==roofEnd.x && g.z0==roofEnd.left && g.z1==roofEnd.right &&
        abs((g.z0+g.z1)/2-seam.z)<0.001 && g.ridge==seam.y && g.eave==roofEnd.point(1,0).y
} == true,"Entrance roof matches both eaves and ridge of open hall")
verify(!world.prisms.contains { p in
    p.mat == .roof && p.y0<=14 && p.y1>=14 && Poly.contains(p.pts,P2(49,-4.15))
},"Entrance hall unobstructed skylight at former flat strip")
for side:Float in [-1,1] {
    verify(world.resolve(P2(41.5,side*8.4),y:d)==nil,"Rear entrance support \(side)")
    let post = P2(32,side*8.4)
    verify(world.solids.filter { $0.y0<=d && $0.y1>10 && $0.pts.count>8 && Poly.contains($0.pts,post) }.count==1,
           "One round column per entrance door return \(side)")
    walk("Vestibule beside rear support \(side)",from:V3(34,d,side*10.1),[(45,side*10.1)],
         expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.14)
    verify(world.beams.filter { b in
        b.mat == .portalRod && simd_distance(b.p0,V3(32,19.62,side*12.92))<0.01 && b.p1.x==41.5
    }.count==3,"Three roof stays from entrance mast \(side)")
}
let hallDrops = world.gables.filter { $0.mat == .entranceShade }
verify(hallDrops.reduce(0) { $0+$1.shadePanels } == 44 && hallDrops.allSatisfy { $0.ridge < 20 && $0.eave > 14 },"Entrance Hall shade tracks below glazing")
if let i = world.teleports.firstIndex(where:{$0.name=="Entrance Hall Junction"}) {
    print("Junction startArea",i+1)
    walk("Hall junction to East aisle",from:world.teleports[i].pos,[(115.5,-18.4),(124.3,-18.4),(124.3,-30.4),(130,-49),(155,-70)],expectY:d,area:"North Concourse",worldSpace:true,tolerance:0.13)
    walk("Hall junction return behind island",from:nil,[(130,-49),(124.3,-31),(124.3,-25.7),(106.7,-25.7),(106.7,-12)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.13)
} else { verify(false,"Junction Go destination") }
for x:Float in [112.35,118.65] {
    walk("Cross locker aisle \(x)",from:V3(x,d,-19),[(x,-25)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.1)
}
for z:Float in [-19,-25] {
    walk("Locker face \(z)",from:V3(115.5,d,z),[(115.5,-22.18)],barrier:true,expectY:d,area:"Entrance Hall")
}
walk("Diagonal locker collision",from:V3(130,d,-27.52),[(132.87,-24.65)],barrier:true,expectY:d,area:"Entrance Hall")
walk("Hall junction outer aisle",from:V3(136.65,d,-12),[(136.65,-28.5)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
walk("Outer aisle to North Concourse",from:nil,[(136.65,-30.1),(134,-33),(134,-35)],expectY:d,area:"North Concourse",worldSpace:true,tolerance:0.12)
walk("Hall junction column line",from:V3(111.1,d,-24.5),[(111.1,-29.6)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="Hall End Terrace"}) {
    print("Terrace startArea",i+1)
    walk("End terrace to cafe aisle",from:world.teleports[i].pos,[(144.1,10.25),(134,10.25)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.08)
    walk("Cafe aisle along end terrace",from:nil,[(144.1,10.25),(144.1,-18.55)],expectY:d,area:"Hall End Terrace",worldSpace:true,tolerance:0.08)
    walk("Terrace into hall junction",from:nil,[(136.6,-18.55),(136.6,-10)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.08)
    walk("Junction through side door",from:nil,[(136.6,-18.55),(144.1,-18.55)],expectY:d,area:"Hall End Terrace",worldSpace:true,tolerance:0.08)
} else { verify(false,"Terrace Go destination") }
walk("Terrace parapet",from:V3(144,d,0),[(148,0)],barrier:true,expectY:d,area:"Hall End Terrace",worldSpace:true)
walk("End glazed wall",from:V3(138,d,0),[(144,0)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Hall end glazing aisle",from:V3(140,d,-14),[(140,6.2)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.08)
walk("Terrace closed stair enclosure",from:V3(139.5,d,12),[(139.5,17)],barrier:true,expectY:d,area:"Hall End Terrace",worldSpace:true)
walk("Central hall clear through former desk",from:V3(54,d,-4),[(130,-4)],expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Entrance Hall->tower escalator->3F landing", from: V3(104, d, -10), [(103, -23.55), (99, -23.55)], wait: 40, expectY: 12.6, area: "-")
walk("3F landing->escalator->6F", from: nil, [(84, -23.55)], wait: 100, expectY: 35.15, area: "-")
walk("6F arrival->room 601 corridor", from: nil, [(41, -23.55), (38, -24.3), (38, -18.5), (33, -15), (24.8, -19.65), (19, -19.65)], expectY: 35.15, area: "6F")
walk("6F corridor into 601", from: nil, [(15.36, -19.9), (15.7, -24.55)], expectY: 35.15, area: "Room 601")
walk("6F->escalator down->3F landing", from: V3(38, 35.15, -24.3), [(44, -25.05), (47.5, -25.05)], wait: 100, expectY: 12.6, area: "-")
walk("3F landing->escalator down->Entrance Hall", from: nil, [(88.6, -21.65)], wait: 40, expectY: d, area: "Entrance Hall")
walk("Entrance Hall->foyer escalator->Reception Hall", from: V3(64, d, -12), [(63, -17.6), (59.5, -17.6)], wait: 20, expectY: 0, area: "Foyer")
walk("foyer->Reception Hall", from: nil, [(55, -23), (74.9, -24), (74.35,-29), (76.55,-28.6), (76,-59.5)], expectY: 0, area: "Reception Hall")
walk("Reception Hall to stage", from: nil, [(63.55,-59),(64.1,-63),(76,-63)], expectY: 0.8, area: "Reception Hall")
walk("Reception stage to right aisle", from: nil, [(88.45,-63),(87.9,-58.5),(83.15,-59),(83.7,-29)], expectY: 0, area: "Reception Hall")
walk("Reception backstage loop", from: V3(60.43,0,-58), [(60.43,-69),(92.1,-68.4),(91.57,-58)], expectY: 0, area: "Reception Hall")
for z: Float in [-48.05,-38.05] {
    walk("Reception cross aisle", from: V3(60,0,z), [(92,z)], expectY: 0, area: "Reception Hall")
}
walk("Reception chair collision", from: V3(72,0,-28), [(72,-35)], barrier:true, expectY: 0, area:"Reception Hall")
let chairRows = Dictionary(grouping:world.receptionChairs,by:{$0.y})
let theaterOK = chairRows.count == 25 && chairRows.values.allSatisfy { Set($0).count == 44 } && world.receptionChairs.count == 1100
if !theaterOK { failures += 1 }
print(theaterOK ? "PASS" : "FAIL", "Reception theater 25 × 44")
walk("foyer->room 101->reception entrance", from: V3(79.9, 0, -10), [(79.9, -1.8), (79.9, -10), (55, -12), (44, -12)], expectY: 0, area: "Reception Entrance")
walk("foyer escalator up", from: V3(49.3, 0, -19), [(52, -19)], wait: 20, expectY: d, area: "Entrance Hall")
walk("L corridor west end stairs", from: V3(-4, d, 209), [(-50, 206), (-62, 209), (-74, 206), (-93, 206)], expectY: 0, area: "-")
func streetXY(_ t:Float,_ w:Float) -> (Float,Float) {
    (109+(t+w)/sqrt(2),-55+(w-t)/sqrt(2))
}
func streetPos(_ t:Float,_ w:Float,_ y:Float = 0) -> V3 {
    let pos = streetXY(t,w)
    return V3(pos.0,y,pos.1)
}
walk("R garden->restaurant street->out",from:V3(104,0,-48),[(112,-48),streetXY(2,12.5),streetXY(56,12.5),streetXY(60,11.5),streetXY(67,4.5)],expectY:0,area:"-",tolerance:0.14)
// Match the visitor labels across physical signs, the HUD and Go menu.
for title in ["Coffee Bucks","Curry & Curry","Garden Bistro","Seaside Cafeteria","Udon & Rice",
              "Harbor Kitchen","Gallery Café","Market Diner","Pocket Mart","Dim Sum Terrace",
              "Day Shop","BREW","Plaza Coffee"] {
    let lower = title.lowercased()
    let sign = world.signs.contains { $0.text.lowercased().contains(lower) }
    let area = world.areas.contains { $0.name.lowercased().hasPrefix(lower) }
    let destination = world.teleports.contains { $0.name.lowercased().hasPrefix(lower) }
    verify(sign && area && destination,"Shop name across signs, areas and Go menu: "+title)
}
for title in ["Station Coffee","Station Soba","Sky Dining","OPEN MART"] {
    verify(world.signs.contains { $0.text.contains(title) },"Shop sign "+title)
}
let streetVenues:[(String,Float,Float,Int)] = [("Seaside Cafeteria",42.55,10,120),("Coffee Bucks",21.6,15,150),("Udon & Rice",34,15,102),("Garden Bistro",61,15,154)]
for (name,t,w,count) in streetVenues {
    let side:Float = w > 12 ? 1 : -1
    let run:Float = name == "Coffee Bucks" || name == "Udon & Rice" ? 20 : 6
    walk(name+" serving aisle",from:streetPos(t,12.5),[streetXY(t,w+side*run)],expectY:0,area:name,tolerance:0.15)
    walk(name+" exit",from:nil,[streetXY(t,12.5)],expectY:0,area:"Restaurant Street",tolerance:0.15)
    let room = world.areas.first { $0.name == name }!
    let seats = world.prisms.filter { abs($0.y0-0.454)<0.0001 && abs($0.y1-0.518)<0.0001 && Poly.contains(room.pts,$0.pts[0]) }
    verify(seats.count == count,name+" chair count "+String(seats.count))
}
walk("R restaurant stairs up",from:streetPos(25,12.5),[streetXY(25,7.5),streetXY(4,7.5)],expectY:d,area:"North Concourse",tolerance:0.15)
walk("North Concourse from Restaurant Street",from:nil,[streetXY(4,14),streetXY(23,14),(155,-70)],expectY:d,area:"North Concourse",worldSpace:true)
walk("North Concourse to bridge",from:nil,[(172,-64),(182,-60)],expectY:d,area:"Connecting Bridge",worldSpace:true)
walk("Return from bridge via North Concourse",from:nil,[(172,-64),(155,-70),(130,-49),(121.4,-40.2),(107,-20),(100,-4)],expectY:d,area:"Entrance Hall",worldSpace:true)
walk("North Concourse down to restaurants",from:streetPos(4,14,d),[streetXY(4,7.5),streetXY(25,7.5),streetXY(25,12.5)],expectY:0,area:"Restaurant Street",tolerance:0.15)
walk("Restaurant escalator down",from:streetPos(4,3.955,d),[streetXY(8,3.955)],wait:19,expectY:0,area:"Restaurant Street",tolerance:0.1)
walk("Restaurant lower landing",from:nil,[streetXY(21,3.955),streetXY(21,12.5)],expectY:0,area:"Restaurant Street")
walk("Restaurant escalator up",from:streetPos(21,5.285),[streetXY(18,5.285)],wait:19,expectY:d,area:"North Concourse",tolerance:0.1)
walk("Restaurant upper landing",from:nil,[streetXY(4,5.285),streetXY(4,12)],expectY:d,area:"North Concourse")
walk("Restaurant lift call",from:streetPos(4,1.7,d),[],wait:2,expectY:d,area:"North Concourse")
walk("Restaurant lift down",from:nil,[streetXY(7.7,1.7)],wait:3,expectY:0,area:"Restaurant Street",tolerance:0.1)
walk("Restaurant lift exit toward shops",from:nil,[streetXY(21,1.7),streetXY(21,12.5)],expectY:0,area:"Restaurant Street",tolerance:0.1)
walk("Restaurant lift up",from:nil,[streetXY(21,1.7),streetXY(7.7,1.7)],wait:3,expectY:d,area:"North Concourse",tolerance:0.1)
walk("Restaurant lift exit into concourse",from:nil,[streetXY(4,1.7),streetXY(4,12)],expectY:d,area:"North Concourse",tolerance:0.1)
if let i = world.teleports.firstIndex(where:{$0.name=="Restaurant Street Access"}) {
    print("Restaurant startArea",i+1)
    walk("Restaurant Go view to upper landing",from:world.teleports[i].pos,[streetXY(4,3.955)],expectY:d,area:"North Concourse",worldSpace:true)
}
let glassFilms = world.signs.filter { $0.text.hasPrefix("Hall film ") }
verify(glassFilms.count==4,"Four glass films")
for side:Float in [-1,1] {
    let prefix = side>0 ? "Hall film E-" : "Hall film W-"
    let x = 125-side*4.278, z = -4.15+side*4.278
    for face:Float in [-1,1] {
        let code = prefix+(face>0 ? "3" : "4")
        verify(glassFilms.contains { s in
            s.text==code && s.width==5.991 && s.height==2.86 &&
            simd_distance(s.pos,V3(x-face*0.156,d+4.54,z-face*0.156))<0.003 &&
            sin(s.yaw)*face < -0.7 && cos(s.yaw)*face < -0.7
        },code+" size and orientation")
        walk(code+" glass barrier",from:V3(x-face*2,d,z-face*2),[(x,z)],barrier:true,
             expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.08)
    }
}
if let i = world.teleports.firstIndex(where:{$0.name=="Hall Glass Guides"}) {
    print("Glass startArea",i+1)
    walk("Between glass guides",from:world.teleports[i].pos,[(137,-4.15),(125,-4.15),(108,-4.15)],
         expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
}
walk("Across glass guides",from:V3(117,d,-12.15),[(133,3.85)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
let hallBanners = world.signs.filter { $0.text.hasPrefix("Hall banner ") }
verify(hallBanners.count==6 && !hallBanners.contains { $0.text.hasSuffix("W-1") },"Hall banner inventory excludes W-1 artwork")
for (code,w,h) in [("E-1",Float(7.6),Float(4.2)),("E-2",8.03,4.37),("W-2",8.03,4.37),
                   ("N-1",8,1.7),("N-2",8,1.7),("N-3",8,1.7)] {
    guard let s = hallBanners.first(where:{$0.text=="Hall banner "+code}) else {
        verify(false,"Missing banner "+code)
        continue
    }
    verify(s.width==w && s.height==h && s.pos.y-h/2>d+3.2,code+" artwork size and walkway clearance")
    let normal = V3(sin(s.yaw),0,cos(s.yaw))
    let right = V3(normal.z,0,-normal.x)
    let center = s.pos-normal*0.023
    for side:Float in [-1,1] {
        let foot = center+right*(side*(w/2+0.094))-V3(0,h/2+0.094,0)
        verify(world.beams.contains { b in
            b.mat == .portalRod && simd_distance(b.p0,foot)<0.002 && abs(b.p1.y-b.p0.y-h-0.188)<0.002
        },code+" vertical support \(side)")
    }
    if code.hasPrefix("N-") {
        verify(normal.x < -0.68 && normal.z < -0.68,code+" faces the concourse")
    }
}
if let i = world.teleports.firstIndex(where:{$0.name=="Entrance Hall Truss"}) {
    print("Truss startArea",i+1)
    walk("Hall truss to East turn",from:world.teleports[i].pos,[(98,-4),(106,-4)],
         expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
}
walk("Concourse under all window banners",from:streetPos(3,33.8,d),[streetXY(32,33.8)],
     expectY:d,area:"North Concourse",worldSpace:true,tolerance:0.12)
walk("North locker approach",from:streetPos(6,31,d),[streetXY(6,35.8)],expectY:d,area:"North Concourse",tolerance:0.12)
walk("North locker collision",from:nil,[streetXY(6,37.6)],barrier:true,expectY:d,area:"North Concourse",tolerance:0.1)
for door:Float in [12,20,28] {
    walk("Exterior door out \(door)",from:streetPos(door,35,d),[streetXY(door,41)],expectY:d,area:"North Exterior Stair",tolerance:0.08)
    walk("Exterior door in \(door)",from:nil,[streetXY(door,35)],expectY:d,area:"North Concourse",tolerance:0.08)
}
let outsidePath = [streetXY(28,40.3),streetXY(37,40.3),streetXY(37,44.4),streetXY(30,44.4),streetXY(30,48),streetXY(16,48)]
walk("Exterior stair down",from:streetPos(28,35,d),outsidePath,expectY:0,area:"North Exterior Stair",tolerance:0.08)
let driveTurn:[(Float,Float)] = [(148,-26),(148,-3),(147.6,5.1),(132,5.1),(121.5,5.1)]
walk("Exterior stair foot into covered drive",from:nil,driveTurn,expectY:0,area:"Covered Drive",worldSpace:true,tolerance:0.14)
walk("Covered drive return to stair foot",from:nil,Array(driveTurn.reversed())+[streetXY(16,48)],expectY:0,area:"North Exterior Stair",worldSpace:true,tolerance:0.14)
walk("Exterior stair up",from:nil,Array(outsidePath.reversed())+[streetXY(28,35)],expectY:d,area:"North Concourse",tolerance:0.08)
if let i = world.teleports.firstIndex(where:{$0.name=="Covered Drive"}) {
    print("Drive startArea",i+1)
    walk("Drive via outer split to West 1",from:world.teleports[i].pos,[(121.5,5.1),(121.5,25.6),(108,31),(108,85.3),(89,85.3)],expectY:0,area:"West 1",worldSpace:true,tolerance:0.11)
    walk("West 1 into yard",from:nil,[(108,85.3),(108,129.3)],expectY:0,area:"West 1 Loading Yard",worldSpace:true)
    walk("West 1 second loading door",from:nil,[(89,129.3)],expectY:0,area:"West 1",worldSpace:true)
    walk("Return through inner split",from:nil,[(108,129.3),(108,31),(114.1,25.9),(114.1,5.1),(147.6,5.1)],expectY:0,area:"Covered Drive",worldSpace:true,tolerance:0.12)
} else { verify(false,"Drive Go destination") }
walk("Drive island support",from:V3(117.95,0,10),[(117.95,16)],barrier:true,expectY:0.158,area:"Covered Drive",worldSpace:true)
walk("Drive recessed frontage",from:V3(129,0,4),[(129,-5)],barrier:true,expectY:0.158,area:"Covered Drive",worldSpace:true)
walk("Exterior flight divider",from:streetPos(33.65,40.3,4.9),[streetXY(33.65,44.4)],barrier:true,expectY:4.9,area:"North Exterior Stair")
walk("Exterior parapet",from:streetPos(20,43,d),[streetXY(20,47)],barrier:true,expectY:d,area:"North Exterior Stair")
walk("North Concourse glazing",from:streetPos(18.2,35,d),[streetXY(18.2,40)],barrier:true,expectY:d,area:"North Concourse",worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="North Concourse"}) {
    print("North startArea",i+1)
    walk("North Go view along colonnade to bridge",from:world.teleports[i].pos,
         [streetXY(45,13.4),streetXY(46,31),(172,-64),(182,-60)],expectY:d,area:"Connecting Bridge",worldSpace:true)
} else { verify(false,"North Concourse Go destination") }
walk("North window bench aisle",from:streetPos(4,35,d),[streetXY(36,35)],expectY:d,area:"North Concourse",worldSpace:true)
let northRibs = world.beams.filter { $0.mat == .wallPanel && abs($0.width-0.39)<0.001 &&
    abs($0.p0.y-11.32)<0.001 && abs($0.p1.y-13.73)<0.001 }
verify(northRibs.count==4 && northRibs.allSatisfy { simd_length($0.p1-$0.p0)>21 },"Four projecting North Concourse fold ribs")
let northGlass = world.northPanels.filter { $0.3 == .northGlass }
let northFold = northGlass.count == 8 && northGlass.allSatisfy { abs($0.1.y-$0.0.y-2.41)<0.01 }
if !northFold { failures += 1 }
print(northFold ? "PASS" : "FAIL","North Concourse high windows",northGlass.count)
walk("S truck yard->South 1 (1F)", from: V3(-5.5, 0, 262), [(-5, 279), (-30, 279)], expectY: 0, area: "South 1")
walk("S truck yard->South 2 (1F)", from: V3(-5.5, 0, 330), [(-5, 349), (-30, 349)], expectY: 0, area: "South 2")
walk("S escalator hall 1F->4F", from: V3(-78.25, 0, 219), [(-78.25, 224), (-86, 236), (-80.82, 237.56), (-79.41, 236.15)], wait: 30, expectY: d, area: "South Escalator Hall")
walk("S escalator hall mid->4F->South 3", from: nil, [(-70.78, 227.52), (-72.48, 225.82), (-74.39, 227.73), (-75.45, 228.79)], wait: 45, expectY: u, area: "South Escalator Hall")
walk("L corridor->deck->atrium 2F->4F", from: V3(-85, d, 218), [(-74, 221), (-69.2, 226.2), (-70.92, 227.66), (-72.62, 225.96), (-74.39, 227.73), (-75.45, 228.79)], wait: 45, expectY: u, area: "South Escalator Hall")
walk("S escalator hall->gallery->South 3", from: nil, [(-84, 240), (-94, 240), (-94, 277.2), (-70, 277.2)], expectY: u, area: "South 3")
walk("S atrium->lobby->South 1", from: V3(-86, 0, 239.5), [(-82.2, 240.8), (-82.2, 244.8), (-75, 247), (-64.5, 243.7), (-60.5, 243.7), (-57.5, 250), (-57.5, 262)], expectY: 0, area: "South 1")
walk("S 2F deck->South 1", from: V3(-84, d, 222), [(-96, 218), (-96, 240), (-94.5, 313), (-84.9, 313), (-84.9, 306.3), (-84.9, 293)], expectY: 0, area: "South 1")
walk("S 2F deck->South 2", from: V3(-94.5, d, 330), [(-94.5, 383.6), (-84.9, 383.6), (-84.9, 376.9), (-84.9, 363.6)], expectY: 0, area: "South 2")
walk("S 4F South 3 front", from: V3(-50, u, 270), [(-57, 253), (-57, 249.5)], expectY: u, area: "-")
walk("S1 west stairs 1F->2F", from: V3(-70, 0, 290), [(-84.9, 292.5), (-84.9, 307), (-84, 312)], expectY: d, area: "South Hall 2F Rooms")
walk("S1 west esc up", from: V3(-70, 0, 290), [(-79.75, 293), (-79.75, 296)], wait: 20, expectY: d, area: "South Hall 2F Rooms")
walk("S1 west esc down", from: V3(-83, d, 312), [(-82.3, 308), (-82.3, 303)], wait: 20, expectY: 0, area: "South 1")
walk("S2 west stairs 1F->2F", from: V3(-70, 0, 360.6), [(-84.9, 363.1), (-84.9, 377.6), (-84, 382)], expectY: d, area: "South Hall 2F Rooms")
for (i,end) in [Float(299.5),370].enumerated() {
    let name = "South gallery \(i+1)"
    let start = end-15.8
    walk(name+" up",from:V3(-98.235,d,start-3),[(-98.235,start+2)],wait:23,expectY:u,area:"South Gallery",worldSpace:true)
    walk(name+" landing",from:nil,[(-98.235,end+2.5),(-99.565,end+2.5)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.1)
    walk(name+" down",from:nil,[(-99.565,end-2)],wait:23,expectY:d,area:"South Concourse 2F",worldSpace:true)
    walk(name+" return to concourse",from:nil,[(-99.565,start-2.5),(-94.5,start-2.5)],expectY:d,area:"South Concourse 2F",worldSpace:true)
    let door = 307+Float(i)*70.6
    walk(name+" to exhibition floor",from:nil,[(-94.5,door),(-84.9,door),(-84.9,door-14)],expectY:0,area:"South \(i+1)",worldSpace:true)
}
walk("South information counter",from:V3(-96,d,225),[(-89,225)],barrier:true,expectY:d,area:"South Information",worldSpace:true)
walk("South deck approach",from:V3(-96,d,218),[(-95,240)],expectY:d,area:"South West Deck 2F",worldSpace:true)
walk("South continuous 2F concourse",from:nil,[(-95,387)],expectY:d,area:"South Concourse 2F",worldSpace:true)
for (i,end) in [Float(299.5),370].enumerated() {
    let t = Float(i)*70.6
    let hall = "South "+String(i+3)
    walk(hall+" from 2F",from:V3(-98.235,d,end-19),[(-98.235,end-13.8)],wait:23,expectY:u,area:"South Gallery",worldSpace:true)
    walk(hall+" from upper landing",from:nil,[(-98.235,end+4),(-94,end+4),(-94,274+t),(-72,274+t)],expectY:u,area:hall,worldSpace:true)
    walk(hall+" return through shutter",from:nil,[(-72,279+t),(-94,279+t)],expectY:u,area:"South Gallery",worldSpace:true)
    walk(hall+" organizer office",from:nil,[(-94,267+t),(-88.55,267+t),(-88.55,264.35+t),(-87.7,264.35+t),(-87.7,263+t),(-88.55,261.35+t),(-88.55,260+t)],expectY:u,area:hall+" Organizer",worldSpace:true,tolerance:0.12)
    walk(hall+" office exit",from:nil,[(-88.55,261.35+t),(-87.7,263+t),(-87.7,264.35+t),(-88.55,264.35+t),(-88.55,267+t),(-94,267+t)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.12)
}
walk("South 4F gallery through route",from:V3(-94,u,240),[(-94,387)],expectY:u,area:"South Gallery",worldSpace:true)
walk("S gallery void rail", from: V3(-94, u, 320), [(-99, 320)], barrier: true, expectY: u, area: "South Gallery")
walk("S gallery->South 4", from: nil, [(-84, 277.2), (-94, 277.2), (-94, 347.8), (-70, 347.8)], expectY: u, area: "South 4")
walk("S 1F east truck door 2-A", from: V3(-3, 0, 349), [(-30, 349)], expectY: 0, area: "South 2")
walk("S 1F west truck door 1-B", from: V3(-96, 0, 279), [(-70, 279)], expectY: 0, area: "South 1")
walk("T station up", from: V3(-150, d, -175), [(-153, -175.1), (-158, -175.1), (-162, -175.9), (-177, -175.9), (-180, -177.7)], expectY: 13, area: "Platform")
walk("T station up centre", from: V3(-159, d, -175.15), [(-177, -175.15)], expectY: 13, area: "Platform")
walk("T stairs down", from: V3(-199, 13, -175.15), [(-183, -175.15), (-180, -175.15), (-180, -181)], expectY: d, area: "Station")
walk("W fire stair E1 1F->4F", from: V3(52.65, 0, 68.50), [(52.65, 68.50), (52.65, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.65, 66.00), (52.65, 68.50)], expectY: u, area: "West 3")
walk("W fire stair E2 1F->4F", from: V3(52.65, 0, 103.20), [(52.65, 103.20), (52.65, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.65, 105.70), (52.65, 103.20)], expectY: u, area: "West 3")
walk("W fire stair W1 1F->4F", from: V3(-36.35, 0, 103.20), [(-36.35, 103.20), (-36.35, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.35, 105.70), (-36.35, 103.20)], expectY: u, area: "Rooftop")
walk("W fire stair W2 1F->4F", from: V3(-34.75, 0, 68.50), [(-34.75, 68.50), (-34.75, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-34.75, 66.00), (-34.75, 68.50)], expectY: u, area: "Rooftop")
walk("T station lift up", from: V3(-198.5, d, -175.15), [(-201.8, -175.15)], wait: 8, expectY: 13, area: "Platform")
walk("T esc down from stairs side", from: V3(-180, 13, -175.15), [(-160, -175.9)], expectY: d, area: "Station")
walk("T esc down up-lane", from: V3(-180, 13, -175.15), [(-160, -174.4)], expectY: d, area: "Station")
walk("T east platform around escalator", from: V3(-156, 13, -175.15), [(-158, -177.6), (-177, -177.6), (-178, -175.15)], expectY: 13, area: "Platform")
walk("hall->arm->bridge->galleria 2F", from: V3(100, d, -4), [(106.5, -20), (120, -32), (155, -70), (172, -64), (250, -17), (268, -3.75), (290, -3.75)], expectY: d, area: "Galleria")
walk("E west esc->East 1", from: V3(258, d, -3.75), [(261, 1.2), (275, 1.2), (277, 6), (272.75, 12), (272.75, 30)], expectY: 0, area: "East 1")
walk("E 1F->crossing->East 7", from: V3(340, 0, -1), [(538, -1), (564.5, 0), (575, -3), (583.5, -8), (583.5, -30)], expectY: 0, area: "East 7")
walk("W side deck: plaza->South atrium 2F", from: V3(-70, d, 0), [(-87.5, 0), (-92.5, 6), (-92.5, 20), (-95.3, 56), (-95.3, 196), (-93.6, 205), (-103.6, 213), (-100, 222), (-95, 238.3), (-86, 238.3), (-79, 242), (-72, 233), (-71.3, 228.6)], expectY: d, area: "South Escalator Hall")
walk("W side deck stair", from: V3(-92.5, d, 60), [(-89, 46.2), (-85.2, 46.2), (-85.2, 33)], expectY: 0, area: "-")
walk("E7->west rooms", from: V3(590, 0, -91.1), [(570.5, -91.1)], expectY: 0, area: "-")
walk("E7->organizer office", from: V3(590, 0, -23.6), [(571.5, -23.6)], expectY: 0, area: "-")
walk("E8->SE rooms", from: V3(594, 0, 11.7), [(604.8, 11.7)], expectY: 0, area: "-")
walk("S 2F deck->mid door", from: V3(-96, d, 330), [(-96, 337.5), (-89.5, 337.5)], expectY: d, area: "South Hall 2F Rooms")
walk("link->East 8", from: V3(575, 0, 0), [(594, 3), (594, 30)], expectY: 0, area: "East 8")
walk("E8->meeting room 2", from: V3(594, 0, 30), [(562.5, 60), (562.5, 72)], expectY: 0, area: "East 8 Meeting Rooms")
walk("E7 truck 7-C", from: V3(590, 0, -70.3), [(568, -70.3)], expectY: 0, area: "-")
walk("link east exit", from: V3(590, 0, -2), [(612, -2.3), (630, -2.3)], expectY: 0, area: "-")
if let i = world.teleports.firstIndex(where:{$0.name=="East Galleria Guide"}) {
    print("Guide startArea",i+1)
    walk("Galleria guide to moving walks",from:world.teleports[i].pos,[(tw(280,0),-3.8)],expectY:d,area:"Galleria 2F",worldSpace:true)
}
walk("Galleria guide return to bridge",from:V3(280,d,-3.8),[(256.5,-3.8),(250,-17)],expectY:d,area:"Connecting Bridge")
walk("E spine", from: V3(280, d, -3.8), [(530, -3.8)], expectY: d, area: "Galleria 2F")
for (a,b): (Float,Float) in [(277,300),(306.5,345),(351.5,388),(394.5,433),(439.5,477.5)] {
    for z: Float in [-1.4,-6.25] {
        let x = (a+b)/2
        walk("Galleria belt ride",from:V3(x,d,z),[],wait:8,expectY:d,area:"Galleria 2F")
        let ok = abs(rider.pos.x-tw(x,z)-(z > -4 ? 6 : -6)) < 0.1
        if !ok { failures += 1 }
        print(ok ? "PASS" : "FAIL","Galleria travel direction and speed",rider.pos)
        walk("Galleria belt handrail",from:V3(x,d,-3.8),[(x,z)],barrier:true,expectY:d,area:"Galleria 2F")
    }
}
for x: Float in [303.25,348.25,391.25,436.25,480.75] {
    walk("Galleria crossing clear",from:V3(x,d,-10),[(x,3.8)],expectY:d,area:"Galleria 2F")
}
walk("Dim Sum Terrace approach from East 6",from:V3(480.75,d,-3.8),[(482.25,3.5),(482.25,10.5),(506.45,10.16)],expectY:d,area:"Galleria")
walk("Dim Sum Terrace escalator up",from:nil,[(508.24,9.08)],wait:20,expectY:10.5,area:"Dim Sum Terrace")
walk("Dim Sum Terrace entrance to counter",from:nil,[(520,2.65),(527.55,2.6),(527,-16)],expectY:10.5,area:"Dim Sum Terrace")
walk("Dim Sum Terrace return to balcony",from:nil,[(527,3.12),(519.5,2.7)],expectY:10.5,area:"Dim Sum Terrace")
walk("Dim Sum Terrace board down lane",from:nil,[(519.4,3.68),(518.08,4.33)],expectY:10.5,area:"Dim Sum Terrace")
walk("Dim Sum Terrace escalator down",from:nil,[],wait:20,expectY:d,area:"Galleria")
walk("Dim Sum Terrace rail",from:V3(520,10.5,-3.8),[(516,-3.8)],barrier:true,expectY:10.5,area:"Dim Sum Terrace")
walk("Dim Sum Terrace underpass",from:V3(496,d,-3.8),[(537,-3.8)],expectY:d,area:"Galleria")
let diningSeats = world.prisms.filter { $0.mat == .canopy && abs($0.y0-10.98)<0.001 && $0.pts.allSatisfy { $0.x > 527 && $0.x < 542 && $0.y > -21 && $0.y < 13.4 } }
if diningSeats.count != 170 { failures += 1 }
print(diningSeats.count == 170 ? "PASS" : "FAIL","Dim Sum Terrace seats",diningSeats.count)
walk("E walkway S", from: V3(320, d, -1.4), [], wait: 20, expectY: d, area: "Galleria 2F")
walk("E walkway N", from: V3(330, d, -6.25), [], wait: 20, expectY: d, area: "Galleria 2F")
walk("E well stairs", from: V3(348, d, -3.75), [(348, 3.55), (330, 3.55), (330, -1)], expectY: 0, area: "Galleria")
walk("E well esc", from: V3(303, d, -3.75), [(305, 2.8), (320, 2.8)], expectY: 0, area: "Galleria")
walk("E N well esc", from: V3(348, d, -3.75), [(350, -11.9), (365, -11.9)], expectY: 0, area: "Galleria")
for (hall,cx) in [Float(281.75),369.75,458.5,325.75,413.75,501.25].enumerated() {
    for x in [cx-9,cx+9] {
        let z: Float = hall < 3 ? 10 : -18
        walk("East lobby paired doors",from:V3(x,0,z),[(x,hall < 3 ? 29 : -37)],expectY:0,area:"East \(hall+1)")
        walk("East \(hall+1) return to Galleria",from:nil,[(x,z)],expectY:0,area:"Galleria",tolerance:0.12)
    }
}
let galleryStores:[(Float,Float,String,Int)] = [(324.8,13.4,"Harbor Kitchen",151),(412.7,13.4,"Market Diner",196),
    (282.84,-21,"Pocket Mart",0),(368.7,-21,"GALLERY CAFÉ",150),(456.65,-21,"Curry & Curry",132)]
for (x,z,name,capacity) in galleryStores {
    let s: Float = z > 0 ? 1 : -1
    walk(name+" entry",from:V3(x,d,z-s*1.35),[(x,z+s*3.7)],expectY:d,area:name)
    walk(name+" exit",from:nil,[(x,z-s*1.35)],expectY:d,area:"Galleria")
    if capacity == 0 { continue }
    let seats = world.prisms.filter { item in
        guard abs(item.y0-d-0.445)<0.001 && abs(item.y1-d-0.507)<0.001 else { return false }
        let pt = item.pts[0]
        return abs(pt.x-tw(x,z))<13.2 && (pt.y-z)*s > 0 && (pt.y-z)*s < 7.6
    }
    verify(seats.count == capacity,name+" chairs "+String(seats.count))
    for offset:Float in [2.415,5.165] {
        let aisle = z+s*offset
        walk(name+" dining aisle",from:V3(x-11,d,aisle),[(x+11,aisle)],expectY:d,area:name,tolerance:0.15)
    }
}
walk("E lobby->East 5", from: V3(413.75, 0, -2), [(404.75, -10), (404.75, -40)], expectY: 0, area: "East 5")
walk("E lobby->East 3", from: V3(458.5, 0, -1), [(467.5, 10), (467.5, 40)], expectY: 0, area: "East 3")
walk("E west N esc", from: V3(268, d, -10.3), [(277, -10.3), (291, -10.3)], expectY: 0, area: "Galleria")
walk("E west N stairs up", from: V3(300, 0, -17.05), [(285, -17.05), (280, -18)], expectY: d, area: "Galleria 2F")
walk("E terrace stairs", from: V3(525, d, -3.75), [(540, -3.75), (551.5, -25), (553.5, -30), (557.3, -43), (558, -46)], expectY: 0, area: "-")
walk("E hall tunnel 1-A", from: V3(283, 0, 60), [(273, 100), (273, 120)], expectY: 0, area: "-")
walk("E hall tunnel 1-B", from: V3(283, 0, 60), [(288.7, 100), (288.7, 120)], expectY: 0, area: "-")
walk("E hall tunnel 5-A", from: V3(413, 0, -60), [(421.6, -100), (421.6, -127)], expectY: 0, area: "-")
walk("E hall tunnel 6-B", from: V3(500, 0, -60), [(493.8, -100), (493.8, -127)], expectY: 0, area: "-")
walk("E end door 1-D", from: V3(260, 0, 41), [(236, 41)], expectY: 0, area: "-")
walk("E end door 6-C", from: V3(520, 0, -92.5), [(546, -92.5)], expectY: 0, area: "-")
walk("C plaza esc down", from: V3(10.8, d, 6), [(10.8, 0.5)], wait: 22, expectY: 0, area: "Tower Arrival Hall")
walk("C plaza esc up", from: V3(5.6, 0, -14), [(5.6, -8)], wait: 22, expectY: d, area: "Entrance Plaza")
let bridgeAxis = simd_normalize(P2(68.33,46.5))
func bridgePoint(_ along: Float, _ across: Float) -> V3 {
    let q = P2(176.5,-64) + bridgeAxis*along + P2(-bridgeAxis.y,bridgeAxis.x)*across
    return V3(q.x,d,q.y)
}
for side: Float in [-1,1] {
    let s: Float = side > 0 ? 10 : 72
    let start = bridgePoint(s,side*8.48)
    walk("Connecting Bridge ride",from:start,[],wait:30,expectY:d,area:"Bridge",worldSpace:true)
    let expected = bridgePoint(s+side*22.5,side*8.48)
    let distanceOK = simd_distance(expected,rider.pos) < 0.15
    if !distanceOK { failures += 1 }
    print(distanceOK ? "PASS" : "FAIL","Bridge belt, 22.5 m in 30 seconds",rider.pos,expected)
    let stop = bridgePoint(side > 0 ? 79 : 4,side*8.48)
    walk("Connecting Bridge dismount",from:nil,[(stop.x,stop.z)],expectY:d,area:"Bridge",worldSpace:true)
    let outside = bridgePoint(40,side*7)
    walk("Connecting Bridge handrail",from:bridgePoint(40,side*8.48),[(outside.x,outside.z)],barrier:true,expectY:d,area:"Bridge",worldSpace:true)
}
if let i = world.teleports.firstIndex(where:{$0.name=="Connecting Bridge"}) { print("Bridge startArea",i+1) }
let bridgePanes = world.bridgeFaces.filter { $0.4 == .clearPane && simd_distance($0.0,$0.1)>75 }
verify(bridgePanes.count==2 && bridgePanes.allSatisfy { a,b,c,e,_ in
    let inward = P2(e.x-a.x,e.z-a.z)
    let center = P2(176.5-a.x,-64-a.z)
    return abs(a.y-d-0.91)<0.001 && abs(e.y-10)<0.001 &&
           abs(simd_length(inward)-0.92)<0.001 && simd_dot(inward,center)>8 &&
           simd_length((e-a)-(c-b))<0.001
},"Bridge glazing slopes inward from both sills")
let railSupports = world.prisms.filter { item in
    item.mat == .concrete && item.y0 == 0 && abs(item.y1-10.6)<0.01 &&
    item.pts.contains { simd_distance($0,P2(210.3,-41))<21 }
}
let railOffsets = railSupports.map { item in
    simd_dot((item.pts[0]+item.pts[2])/2-P2(176.5,-64),P2(-bridgeAxis.y,bridgeAxis.x))
}
verify(railOffsets.count==2 && railOffsets.min()! < -12 && railOffsets.max()! > 12,"Rail piers outside both bridge walls")
walk("Bridge past rail crossing",from:bridgePoint(36,6.75),[(bridgePoint(44,6.75).x,bridgePoint(44,6.75).z)],expectY:d,area:"Bridge",worldSpace:true)
let bridgeFrames = world.beams.filter { $0.mat == .linkFrame }
verify(bridgeFrames.count==80 && bridgeFrames.allSatisfy { abs($0.p1.y-$0.p0.y-3.7)<0.001 },"Bridge double steel diagonals")
for side:Float in [-1,1] {
    let edge = bridgePoint(4,side*11)
    walk("Bridge sill barrier",from:bridgePoint(4,side*8.48),[(edge.x,edge.z)],barrier:true,expectY:d,area:"Bridge",worldSpace:true,tolerance:0.1)
    let onBelt = bridgePoint(9,side*8.48)
    walk("Bridge belt boarding clearance",from:bridgePoint(4,side*8.48),[(onBelt.x,onBelt.z)],expectY:d,area:"Bridge",worldSpace:true)
}
let westSignBeams = world.beams.filter { b in
    b.mat == .steel && abs(b.p0.y-8.61)<0.001 && abs(b.width-0.18)<0.001 && abs(b.height-0.58)<0.001
}
let signsAligned = westSignBeams.count == 3 && westSignBeams.allSatisfy { b in
    let run = b.p1-b.p0
    return abs(run.x-run.z)<0.01 && abs(simd_length(run)-10.96)<0.02
}
if !signsAligned { failures += 1 }
print(signsAligned ? "PASS" : "FAIL","South Concourse overhead signs span aisle",westSignBeams.count)
walk("Entrance Hall to South Concourse",from:V3(62.7,d,11),[(62.7,23),(48,38)],expectY:d,area:"South Concourse",worldSpace:true)
walk("South Concourse to West 1",from:nil,[(28,58),(30,66),(31.38,74.57),(20.91,85.04),(21,88),(32,88),(39,85.3),(60,85.3)],expectY:0,area:"West 1",worldSpace:true,tolerance:0.12)
walk("South Concourse direct ride to 4F",from:V3(58,d,42.94),[(55.3,45.64)],wait:31,expectY:u,area:"West",worldSpace:true,tolerance:0.1)
walk("South Concourse landing to West 3",from:nil,[(38.8,62.14),(37,76),(37,86.5),(60,86.5)],expectY:u,area:"West 3",worldSpace:true)
walk("West 3 to South Concourse down",from:nil,[(37,86.5),(37,74),(38.5,61.1),(41,58),(43,56.06)],wait:31,expectY:d,area:"South Concourse",worldSpace:true,tolerance:0.14)
walk("South Concourse to Entrance Hall",from:nil,[(57,41),(53,35),(62.7,24),(62.7,11)],expectY:d,area:"Entrance Hall",worldSpace:true)
walk("South Concourse window",from:V3(46,d,40),[(34,40)],barrier:true,expectY:d,area:"South Concourse",worldSpace:true)
walk("W plaza->atrium 2F->esc down", from: V3(0, d, 0), [(20, 40), (20, 56), (30, 66), (30.2,73.4),(19.74,83.86),(20,95)],expectY:0,area:"Atrium",tolerance:0.12)
walk("W atrium->4F->West 3", from: V3(8, 0, 80), [(-9.695, 93), (-9.695, 128), (-10.5, 130), (20, 135), (40, 130), (46, 129), (60, 129)], expectY: u, area: "West 3")
walk("W 4F->West 4", from: V3(20, u, 138), [(31, 138), (31, 165)], expectY: u, area: "West 4")
walk("W 4F->rooftop west", from: V3(0, u, 137), [(-17,139),(-22,141.81),(-27,136.81),(-60,137),(-60,180)],expectY:u,area:"Rooftop",tolerance:0.11)
if let stop = world.teleports.firstIndex(where:{$0.name=="West 4 Rooftop Doors"}) {
    print("Doors startArea",stop+1)
}
for (hall,mid,axis) in [(3,P2(24.05,78.05),P2(-1,-1)),(4,P2(-25.513,139.713),P2(-1,1))] {
    let out = P2(-1,-axis.y)
    let label = "Rooftop door West \(hall)"
    verify(world.resolve(mid,y:u)==nil,label+" centre post")
    for hinge:Float in [-1.93,-0.07,0.07,1.93] {
        let leaf = mid+simd_normalize(axis)*hinge+simd_normalize(out)*0.51
        // The adjacent leaf may push the player clear before resolve
        // reaches this leaf. Check occupancy and the resulting displacement.
        let occupied = world.solids.contains {
            $0.y0<u+0.2 && $0.y1>u+2 && $0.inBounds(leaf,margin:0) && Poly.contains($0.pts,leaf)
        }
        let displaced = world.resolve(leaf,y:u).map { simd_distance($0,leaf)>=Player.radius-0.02 } ?? true
        verify(occupied && displaced,label+" open leaf at \(hinge)")
    }
    for lane:Float in [-0.70,0.70] {
        let point = mid+axis*lane
        let inside = point-out*2, outside = point+out*2
        walk(label+" exit \(lane)",from:V3(inside.x,u,inside.y),[(outside.x,outside.y)],
             expectY:u,area:"Rooftop",tolerance:0.08)
        walk(label+" return \(lane)",from:V3(outside.x,u,outside.y),[(inside.x,inside.y)],
             expectY:u,area:"West 4F Gallery",tolerance:0.08)
    }
    // Steering at a point beyond a narrow jamb can slide around it.
    // Check clearance along the entire approach, even when that happens.
    for side:Float in [-1,1] {
        var walker = Player(), input = MoveInput()
        let start = mid+out*(side*2), goal = mid-out*(side*2)
        walker.pos = V3(start.x,u,start.y)
        input.forward = 1
        var nearest:Float = 10, lateral:Float = 0
        for _ in 0..<180 {
            let delta = P2(walker.pos.x,walker.pos.z)-goal
            walker.yaw = atan2(delta.x,delta.y)
            walker.step(input,dt:1.0/60,world:world)
            let offset = P2(walker.pos.x,walker.pos.z)-mid
            nearest = min(nearest,simd_length(offset))
            lateral = max(lateral,abs(simd_dot(offset,simd_normalize(axis))))
        }
        verify(nearest>Player.radius && nearest<0.65,label+" approach \(side) clearance \(nearest) lateral \(lateral)")
    }
}
walk("W long esc down", from: V3(-10.5, u, 131), [(-11.305, 128), (-11.305, 92), (-11.305, 88)], expectY: 0, area: "Atrium")
if let stop = world.teleports.firstIndex(where:{$0.name=="West Long Escalator"}) {
    print("West long startArea",stop+1)
    walk("West long continuous ride up",from:world.teleports[stop].pos,[(-9.695,98.5)],wait:38,expectY:u,area:"West",tolerance:0.08)
    walk("West long transfer on 4F",from:nil,[(-9.695,129),(-11.305,129)],expectY:u,area:"West",tolerance:0.1)
    walk("West long continuous ride down",from:nil,[(-11.305,125)],wait:38,expectY:0,area:"Atrium",tolerance:0.08)
    walk("West long exit at 1F",from:nil,[(-11.305,94),(0,94)],expectY:0,area:"Atrium",tolerance:0.1)
}
walk("West long centre barrier",from:V3(-9.695,0,97),[(-11.305,97)],barrier:true,expectY:0,area:"Atrium",tolerance:0.1)
walk("West atrium clear centre east-west", from: V3(-6, 0, 100), [(26, 100), (26, 115), (-6, 115)], expectY: 0, area: "Atrium")
walk("West atrium clear centre north-south", from: V3(16.3, 0, 88), [(16.3, 126)], expectY: 0, area: "Atrium")
if let i = world.teleports.firstIndex(where:{$0.name=="West 4F Gallery"}) {
    print("Gallery startArea",i+1)
}
for (x,z,tx,tz) in [(Float(33),Float(100),Float(26),Float(100)),(15,134,15,125),
                    (-13.65,115,-10,115),(2,85.5,2,90)] {
    walk("West gallery glass guard at \(x), \(z)",from:V3(x,u,z),[(tx,tz)],barrier:true,expectY:u,area:"West 4F Gallery")
}
walk("Gallery narrow walk to escalator",from:V3(-13.25,u,88),[(-13.25,124),(-13.25,131)],expectY:u,area:"West 4F Gallery",tolerance:0.13)
walk("Gallery glass to terrace closed",from:V3(2,u,85.6),[(2,81)],barrier:true,expectY:u,area:"West 4F Gallery")
walk("West 4F sheltered gallery", from: V3(38, u, 100), [(38, 135), (-12, 135)], expectY: u, area: "West 4F Gallery")
walk("West 4F indoor arrival", from: V3(37, u, 98), [(37, 74)], expectY: u, area: "West 4F Gallery")
walk("West 4F diagonal exit",from:nil,[(28.73,74.73),(20.73,82.73),(5,78)],expectY:u,area:"Rooftop",worldSpace:true)
walk("West 4F terrace return",from:nil,[(20.73,82.73),(28.73,74.73),(37,74)],expectY:u,area:"West 4F Gallery",worldSpace:true)
walk("West 4F fixed pane",from:V3(30,u,80),[(26,84)],barrier:true,expectY:u,area:"West 4F Gallery",worldSpace:true)
walk("West terrace setback",from:V3(5,u,78),[(5,69)],barrier:true,expectY:u,area:"Rooftop",worldSpace:true)
for (hall,t,room) in [(3,Float(92.5),"Organizer Office"),(3,120.9,"Meeting Room 1"),(4,-7.1,"Meeting Room 1"),(4,22.5,"Organizer Office")] {
    let start = hall == 3 ? V3(51,u,t) : V3(t,u,149)
    let end = hall == 3 ? (Float(45.3),t) : (t,Float(143.5))
    let name = "West \(hall) " + room
    walk(name+" entry",from:start,[end],expectY:u,area:name,tolerance:0.18)
    walk(name+" return",from:nil,[(start.x,start.z)],expectY:u,area:"West \(hall)",tolerance:0.18)
}
for hall in [1,2] {
    func x(_ a:Float)->Float { hall == 1 ? a : 16.6-a }
    let doors:[(Int,Float)] = [(2,113.55),(2,122.25),(3,124.55),(4,133.95),(5,136.25),(5,139.85),(6,37.3),(6,46.85),(7,35)]
    for (number,t) in doors {
        let title = "West \(hall) Meeting Room \(number)"
        let outside = number < 6 ? V3(x(45),d,t) : V3(x(t),d,142.5)
        let inside = number < 6 ? (x(49.5),t) : (x(t),Float(146))
        walk("\(title) door \(t)",from:outside,[inside],expectY:d,area:title,tolerance:0.16)
        walk("\(title) return \(t)",from:nil,[(outside.x,outside.z)],expectY:d,area:"West \(hall) Gallery",tolerance:0.16)
    }
}
walk("West 1 hall glazing",from:V3(53.7,d,114),[(57,114)],barrier:true,expectY:d,area:"West 1 Meeting Room 2")
walk("West 2 turn to end suite",from:V3(-25.9,d,115),[(-25.9,139.7),(-18.4,139.7),(-18.4,146)],expectY:d,area:"West 2 Meeting Room 7")
walk("Atrium stairs to West 1 suite",from:V3(11,0,131),[(11,139.35),(24,139.35),(27,139.7),(45,139.7),(45,113.55),(49.5,113.55)],expectY:d,area:"West 1 Meeting Room 2",tolerance:0.16)
let fifth = World.westFifth
for (hall,x,z,x0,x1) in [(3,Float(50.15),Float(105.2),Float(49.60),Float(50.70)),(4,8,147.6,7.37,8.63)] {
    let approach:V3 = hall == 3 ? V3(40,u,103.9) : V3(8,u,138)
    let landing = z+0.5, turn = z+3.7
    let ascent:[(Float,Float)] = [(x0,landing),(x0,turn),(x1,turn),(x1,landing)]
    let path:[(Float,Float)] = [(x,z-1.3),(x,landing)]+ascent+ascent+[(x,z-1.3)]
    walk("West \(hall) gallery to 5F",from:approach,path,expectY:fifth,area:"West 5F",tolerance:0.15)
    walk("West \(hall) 5F return",from:nil,Array(path.reversed())+[(approach.x,approach.z)],expectY:u,area:"West 4F",tolerance:0.15)
}
walk("West 5F connecting corridor",from:V3(47.45,fifth,92),[(47.45,145.9),(-7,145.9)],expectY:fifth,area:"West 5F")
for (hall,no,t) in [(3,2,Float(92.25)),(3,3,113.75),(3,4,124.65),(4,2,42.35),(4,3,25.25),(4,4,13.55),(4,5,-7.15),(3,0,141.75),(4,-1,47.25)] {
    let title = no > 0 ? "West \(hall) Meeting Room \(no)" : (no == 0 ? "West Dressing Room" : "West Kitchenette")
    let start = hall == 3 ? V3(47.45,fifth,t) : V3(t,fifth,145.9)
    let end = hall == 3 ? (Float(50.2),t) : (t,Float(148.6))
    walk(title+" from corridor",from:start,[end],expectY:fifth,area:title)
    walk(title+" exit",from:nil,[(start.x,start.z)],expectY:fifth,area:"West 5F")
}
for hall in 1...2 {
    for (room,z,size):(String,Float,Float) in [("Meeting Room 1",121.33,40),("Organizer Office 1",91.52,38),("Organizer Office 2",0,36)] {
        let name = "West \(hall) "+room
        let side:Float = hall == 1 ? 1 : -1
        let x:Float = hall == 1 ? 22.1 : -5.5
        let start = z == 0 ? V3(x,0,152) : V3(8+side*44,0,z)
        let inside = z == 0 ? V3(x,0,143.4) : V3(8+side*37.55,0,z)
        let area = world.areas.first { $0.name == name }
        verify(abs((area.map { abs(Poly.area($0.pts)) } ?? 0)-size)<0.01,name+" floor area")
        walk(name+" in",from:start,[(inside.x,inside.z)],expectY:0,area:name)
        walk(name+" out",from:nil,[(start.x,start.z)],expectY:0,area:"West \(hall)")
    }
}
walk("W atrium->West 1", from: V3(8, 0, 80), [(8, 88), (33, 88), (39, 85.3), (60, 85.3)], expectY: 0, area: "West 1")
walk("W atrium->West 2", from: V3(8, 0, 80), [(8, 83), (-18, 83), (-22, 85.3), (-50, 85.3)], expectY: 0, area: "West 2")
if let stop = world.teleports.firstIndex(where: { $0.name == "West 1–2 Shared Passage" }) {
    print("Shared passage destination",stop+1)
    verify(world.area(at:world.teleports[stop].pos)?.name == world.teleports[stop].name,"Shared passage Go and HUD labels match")
    walk("Shared passage to yard",from:world.teleports[stop].pos,[(8.3,202)],expectY:0,area:"South Passage")
    walk("Yard back to atrium",from:nil,[(8.3,145),(8,131)],expectY:0,area:"Atrium")
} else { verify(false,"Shared passage destination") }
for x in WestPassage.walls {
    for z in WestPassage.wide {
        verify(!world.setWestShutters(closed:true,player:V3(x,0,z)) && !world.westShuttersClosed,
               "West shutter keeps occupied crossing clear at \(x), \(z)")
    }
}
verify(world.setWestShutters(closed:true,player:V3(8.3,0,160)), "West shutters close from shared passage")
for z in WestPassage.wide {
    for x in WestPassage.walls {
        for dir:Float in [-1,1] {
            var visitor = Player()
            visitor.pos = V3(x+dir*1.6,0,z)
            visitor.yaw = dir*Float.pi/2
            var move = MoveInput()
            move.forward = 1
            move.run = true
            for _ in 0..<20 { visitor.step(move,dt:0.05,world:world) }
            let gap = (visitor.pos.x-x)*dir
            verify(gap>=Player.radius+WestPassage.halfDepth && gap<0.61,"West closed shutter \(x), \(z), \(dir)")
        }
    }
}
for z:Float in [166.7,170.65,195] {
    walk("West pedestrian route with shutters closed \(z)",from:V3(15,0,z),[(1,z)],expectY:0,area:"West 2")
    walk("West pedestrian return with shutters closed \(z)",from:nil,[(15,z)],expectY:0,area:"West 1")
}
verify(world.setWestShutters(closed:false,player:rider.pos),"Reopen wide West crossings")
for z:Float in [153,162,166.7,170.65,175.7,184.5,195] {
    walk("West 1 to 2 at \(z)",from:V3(15,0,z),[(1, z)],expectY:0,area:"West 2")
    walk("West 2 to 1 at \(z)",from:nil,[(15,z)],expectY:0,area:"West 1")
}
for z:Float in [157.5,168.7,180,190] {
    for x:Float in [2,14] {
        walk("Shared passage divider \(x) \(z)",from:V3(8.3,0,z),[(x,z)],barrier:true,expectY:0,area:"West 1–2 Shared Passage")
    }
}
walk("W atrium->south passage", from: V3(8, 0, 130), [(8, 150), (8, 215)], expectY: 0, area: "South Passage")
walk("W atrium stairs->2F gallery", from:V3(11,0,131),[(11,139.35),(24,139.35),(41.7,139.7),(41.7,80)],expectY:d,area:"Atrium Arrival",tolerance:0.16)
walk("West 2 flight up",from:V3(5,0,132),[(5,139.35),(-8,139.35),(-18.4,139.7),(-18.4,146)],expectY:d,area:"West 2 Meeting Room 7",tolerance:0.16)
walk("West 2 flight down",from:nil,[(-18.4,139.7),(-8,139.35),(5,139.35),(5,132)],expectY:0,area:"Atrium",tolerance:0.16)
walk("West 1 flight down",from:V3(35,d,139.7),[(24,139.35),(11,139.35),(11,132)],expectY:0,area:"Atrium",tolerance:0.16)
walk("West gallery return above passage",from:V3(-8,d,139.35),[(-8,141.8),(24,141.8),(24,139.35)],expectY:d,area:"Atrium Arrival",tolerance:0.16)
for side:Float in [-1,1] {
    let inner = 8+side*3
    walk("West stair level rest \(side)",from:V3(inner,0,139.35),[(8+side*9,139.35),(8+side*10,139.35)],expectY:d/2,area:"Atrium",tolerance:0.1)
    walk("West stair upper landing \(side)",from:nil,[(8+side*16,139.35)],expectY:d,area:"Atrium Arrival",tolerance:0.1)
}
for side:Float in [-1,1] {
    let x = 8+side*9.5
    walk("West stair rest guard \(side)",from:V3(x,d/2,139.35),[(x,137)],barrier:true,expectY:d/2,area:"Atrium")
    let upperX = 8+side*12.7
    walk("West stair upper guard \(side)",from:V3(upperX,d*0.75,139.35),[(upperX,137)],barrier:true,expectY:d*0.75,area:"Atrium")
}
if let stop = world.teleports.firstIndex(where:{$0.name=="West Atrium Stairs"}) {
    print("Stairs startArea",stop+1)
    walk("West stairs shortcut to right gallery",from:world.teleports[stop].pos,[(5,135),(5,139.35),(-8,139.35)],expectY:d,area:"Atrium Arrival",tolerance:0.15)
}
walk("W 2F stairs down",from:V3(30,d,66),[(36.21,74.04),(24.9,85.35),(20,90)],expectY:0,area:"Atrium",tolerance:0.13)
walk("West arrival stair rest",from:V3(24.9,0,85.35),[(30.56,79.69)],expectY:d/2,area:"Atrium",tolerance:0.1)
walk("West arrival stair up",from:nil,[(36.21,74.04),(36,68)],expectY:d,area:"Atrium Arrival",tolerance:0.1)
walk("West arrival inside lane down",from:V3(31.38,d,74.57),[(29.33,76.62)],wait:15,expectY:0,area:"Atrium",tolerance:0.08)
walk("West arrival middle lane down",from:V3(30.2,d,73.4),[(28.15,75.45)],wait:15,expectY:0,area:"Atrium",tolerance:0.08)
walk("West arrival outside lane up",from:V3(18.56,0,82.69),[(20.4,80.85)],wait:15,expectY:d,area:"Atrium Arrival",tolerance:0.08)
walk("West arrival exit to concourse",from:nil,[(29.03,72.23),(29,66)],expectY:d,area:"Atrium Arrival",tolerance:0.12)
if let stop = world.teleports.firstIndex(where:{$0.name=="West Atrium Arrival"}) {
    print("West arrival startArea",stop+1)
    walk("West arrival shortcut",from:world.teleports[stop].pos,[(30.2,73.4),(19.74,83.86),(19,90)],expectY:0,area:"Atrium",tolerance:0.12)
}
walk("S passage->South 1", from: V3(8, 0, 190), [(8, 210), (-5.5, 220), (-5.5, 240), (-5, 279), (-25, 279)], expectY: 0, area: "South 1")
// Independent measurements in final world coordinates, after all transforms.
func verify(_ valid: Bool, _ label: String) {
    if !valid { failures += 1 }
    print(valid ? "PASS" : "FAIL", label)
}
for (i,y) in SouthGarage.heights.enumerated() {
    let lines = world.ribbons.filter { $0.mat == .lotStripe && abs($0.y-y-0.064)<0.002 && $0.line.count==2 }
    func dividers(_ a:Float,_ b:Float) -> Int {
        lines.filter { abs($0.line[0].y-a)<0.01 && abs($0.line[1].y-b)<0.01 }.count
    }
    if i==0 {
        verify(dividers(397.8,403.9)==16 && dividers(411,417)==6,"P3 eight accessible spaces and two pairs of regular bays")
    } else {
        let ends = lines.filter { abs(abs($0.line[0].x-$0.line[1].x)-5.65)<0.01 }
        verify(dividers(397.74,403.2)==(i==7 ? 28 : 29) && dividers(410.55,416.4)==24 &&
               ends.count==(i==7 ? 0 : 6),"P3 marked bays on "+SouthGarage.labels[i])
    }
    verify(world.area(at:V3(-40,y,406))?.floorLabel == ["1F","2F","3F","4F","5F","6F","7F","RF"][i],"P3 local floor label \(i)")
}
verify(world.elevators.filter { $0.parkingCar && $0.stops.count==8 }.count==2,"P3 two eight-stop lifts")
let streetAprons = world.prisms.filter { $0.mat == .streetLanding }
for y in [Float(0),d] {
    let plates = streetAprons.filter { abs($0.y1-y-0.085)<0.001 }
    verify(plates.count==2 && plates.allSatisfy { plate in
        let edge = simd_normalize(plate.pts[1]-plate.pts[0])
        return abs(abs(edge.x)-0.707107)<0.001 && abs(abs(edge.y)-0.707107)<0.001
    },"Restaurant Street paired diagonal landing plates at "+String(y))
}
let aprons = world.prisms.filter { $0.mat == .galleryLanding }
verify(aprons.count == 20 && aprons.allSatisfy { $0.y1 > d+0.075 }, "Galleria landing plates above crosswalk inlays")
verify(world.galleryScreens.count > 60, "Galleria outer rail perforated supports")
for edge:Float in [-7.38,-0.22] {
    let panels = world.beams.filter {
        $0.mat == .canopy && abs($0.p0.z-edge)<0.001 && abs($0.p0.y-(d-0.92))<0.001
    }.sorted { $0.p0.x < $1.p0.x }
    let gaps = zip(panels,panels.dropFirst()).map { a,b in
        (b.p0.x-a.p0.x)-(a.width+b.width)/2
    }
    verify(gaps.count > 90 && gaps.filter { $0 > 6 }.count == 4 &&
           gaps.allSatisfy { (0.015...0.022).contains($0) || (6.8...6.9).contains($0) },
           "Galleria soffit joints and crossing breaks at z=\(edge)")
}
let gate = world.signs.filter { abs($0.pos.x-tw(268.18,0))<0.21 && abs($0.pos.y-d-4.3)<0.001 }
let panels = gate.filter { $0.yaw<0 }.sorted { $0.pos.z<$1.pos.z }
verify(gate.count==6 && panels.map(\.text)==["東 6・5・4","東京ビッグサイト  Tokyo Big Sight","東 3・2・1"] &&
       abs(panels[2].pos.z-panels[0].pos.z+2.85-9.4)<0.001,"East guide cases span 9.4 m in hall order")
let hangers = world.beams.filter { $0.mat == .portalRod && abs($0.p0.x-tw(268.18,0))<0.01 && abs($0.p1.y-18.8)<0.001 }
verify(hangers.count==4 && hangers.allSatisfy { abs($0.p0.y-d-5.3)<0.001 },"East guide suspension at lattice girder")
let eastShades = world.gables.filter { $0.mat == .galleriaShade }
verify(!eastShades.isEmpty && eastShades.allSatisfy { $0.x0 > tw(273,0) && $0.x1 < tw(518.5,0) }, "Galleria entrance and Dim Sum Terrace clear glazing")
verify(zip(eastShades,eastShades.dropFirst()).allSatisfy { abs($0.x1-$1.x0)<0.01 }, "Continuous Galleria shade bays")
for number in 1...4 {
    let faces = world.signs.filter { $0.text.hasPrefix("Atrium West ") && $0.text.hasSuffix(String(number)) }
    verify(faces.count == 2 && abs(faces[0].yaw-faces[1].yaw)>0.8 && faces.allSatisfy { ($0.pos.y > u) == (number>2) }, "West \(number) angled markers on correct level")
}
do {
    let frames = world.signs.filter { $0.text.hasPrefix("Galleria 東") ||
        ($0.text.hasPrefix("Atrium West ") && $0.text != "Atrium West Halls") }
    let inserts = world.signs.filter { $0.text.hasPrefix("Hall event ") }
    verify(frames.count == 20 && inserts.count == frames.count,"Ten two-sided media cores")
    for face in frames {
        let east = face.text.hasPrefix("Galleria")
        let upper = face.pos.y > u
        let y:Float = east ? 7.42 : upper ? 18.68 : 7.95
        let target = V3(face.pos.x+sin(face.yaw)*0.032,y,face.pos.z+cos(face.yaw)*0.032)
        let matches = inserts.filter { simd_distance($0.pos,target)<0.001 && abs($0.yaw-face.yaw)<0.001 }
        verify(face.width == 2.4 && matches.count == 1 && matches[0].width == 1.84 &&
               matches[0].height == (upper ? 0.64 : 1.84),"Media aperture "+face.text+" yaw "+String(face.yaw))
        if east {
            let edge = face.pos.z + (face.pos.z > 0 ? 1 : -1)*abs(sin(face.yaw))*face.width/2
            verify(face.pos.z > 0 ? edge < 6.74 : edge > -13.84,"Media core clear of duct "+face.text)
        }
    }
}
if let i = world.teleports.firstIndex(where:{$0.name == "West Atrium Signs"}) {
    print("West markers startArea",i+1)
    walk("West markers to atrium aisle",from:world.teleports[i].pos,[(26,101),(26,115)],expectY:0,area:"Atrium",worldSpace:true)
}
if let i = world.teleports.firstIndex(where:{$0.name == "West Atrium"}) { print("Atrium startArea",i+1) }
let lowerJoints = world.atriumJoints.filter { $0.y == 23 }
let upperJoints = world.atriumJoints.filter { $0.y == 25.6 }
verify(Set(world.atriumJoints).count == 289 && lowerJoints.count == 145 && upperJoints.count == 144,
       "Atrium roof has two interleaved grids of distinct connectors")
let pressureCaps = world.prisms.filter {
    $0.mat == .shellMetal && abs($0.y0-25.89)<0.001 &&
    (abs($0.y1-25.985)<0.001 || abs($0.y1-25.971)<0.001)
}
verify(pressureCaps.count==66 && world.prisms.filter { $0.mat == .westSkylight }.count==1,
       "West Atrium 33 pressure caps in each direction over the skylight")
let atriumLights = world.prisms.filter { p in
    p.mat == .light && abs(p.y0-22.87)<0.001 && p.pts.allSatisfy { $0.x > -14 && $0.x < 30 && $0.y > 85 && $0.y < 130 }
}
verify(atriumLights.count == 256,"Atrium roof has paired fixtures on all 128 lower diagonal spans")
let atriumColumns = world.prisms.filter { p in
    p.mat == .wallPanel && p.y0 == 0 && p.pts.count == 36 && abs(p.y1-(u-0.65))<0.001 &&
    p.pts.allSatisfy { $0.x > -15 && $0.x < 31 && $0.y > 84 && $0.y < 131 }
}
verify(atriumColumns.count == 12,"West Atrium has twelve round gallery supports")
let rackLamps = world.beams.filter { b in
    b.mat == .westDuct && abs(b.width-0.31)<0.001 && b.p0.y>10.4 && b.p0.y<12.4 &&
    b.p0.x > -15 && b.p0.x < 31 && b.p0.z > 83 && b.p0.z < 131
}
verify(rackLamps.count == 48 && Set(rackLamps.map { P2($0.p0.x,$0.p0.z) }).count == 16,
       "West Atrium three spotlights in each of sixteen column racks")
for x:Float in [-12.16,-8.84] {
    let web = world.beams.filter { b in
        b.mat == .portalRod && abs(b.width-0.142)<0.001 && abs(b.p0.x-x)<0.001 && abs(b.p1.x-x)<0.001
    }
    verify(web.count == 20 && web.contains { abs($0.p1.z-127.7)<0.001 },
           "West Atrium tubular web continues to the gallery at x=\(x)")
}
verify(world.rooftopPanes.count == 25,"West 3 arrival panes")
verify(world.westEaveGlass.count==64 && world.westEaveCaps.count==64 && world.westEaveEnds.count==2,
       "Atrium eaves have two 32-bay faces and a mitred corner")
for (i,pair) in zip(world.westEaveGlass,world.westEaveCaps).enumerated() {
    let (glass,cap) = pair
    let pitch:Float = i<32 ? 45.0/32 : 44.8/32
    let joined = i%32==0 || world.westEaveGlass[i-1].2==glass.3
    verify(joined && abs(simd_distance(glass.0,glass.1)-pitch)<0.001 &&
           glass.3==cap.0 && glass.2==cap.1 && abs(cap.2.y-25.9)<0.001 &&
           abs(glass.0.y-u-5.44)<0.001,"Atrium sill to skylight bay \(i)")
}
if let stop = world.teleports.firstIndex(where:{$0.name=="West Atrium Roof"}) {
    print("Eaves startArea",stop+1)
    walk("Atrium eaves across terrace",from:world.teleports[stop].pos,[(-18,93),(-18,122)],expectY:u,area:"Rooftop",worldSpace:true)
    walk("Atrium eaves fixed west glass",from:nil,[(-12,122)],barrier:true,expectY:u,area:"Rooftop",worldSpace:true)
}
walk("Atrium eaves fixed return glass",from:V3(8,u,80),[(8,86)],barrier:true,expectY:u,area:"Rooftop",worldSpace:true)
let discs = world.prisms.filter { $0.pts.count == 40 && abs($0.y0-u-8.68)<0.001 }
verify(discs.count == 4 && world.roofLantern.count == 4 && Set(world.roofLantern.map { $0.2 }).count == 1,
       "Four perimeter discs and a four-sided central roof lantern")
if let stop = world.teleports.firstIndex(where:{$0.name=="Rooftop Pavilion"}) {
    print("Pavilion startArea",stop+1)
    walk("Pavilion approach from show floor",from:world.teleports[stop].pos,[(-43,109.79),(-39.81,109.79)],expectY:u,area:"Rooftop",tolerance:0.08)
}
for z:Float in [108.22,111.32] {
    walk("Pavilion screened turn \(z)",from:V3(-43,u,109.79),[(-39.81,109.79),(-39.81,z),(-38.33,z)],expectY:u,area:"Rooftop",tolerance:0.07)
    walk("Pavilion return \(z)",from:nil,[(-39.81,z),(-39.81,109.79),(-43,109.79)],expectY:u,area:"Rooftop",tolerance:0.07)
}
walk("Pavilion entrance screen",from:V3(-43,u,109.79),[(-37,109.79)],barrier:true,expectY:u,area:"Rooftop",tolerance:0.08)
walk("Pavilion circuit from W1",from:V3(-36.35,u,104),[(-42,104),(-42,114),(-32,114),(-32,104),(-36.35,104)],expectY:u,area:"Rooftop",tolerance:0.08)
let shafts = world.prisms.filter { $0.pts.count==16 && abs($0.y0-u-4.23)<0.001 && abs($0.y1-u-7.51)<0.001 }
verify(shafts.count==20,"Four shafts on each of the five rooftop pavilions")
let strips = world.prisms.filter { $0.mat == .roofTimber && abs($0.y1-u-0.6)<0.001 }
verify(strips.count==3 && strips.allSatisfy { $0.pts.allSatisfy { $0.x >= -83.04 && $0.x <= -80.95 } },
       "Rooftop timber strips inset between seating bays")
if let stop = world.teleports.firstIndex(where:{$0.name=="Rooftop Promenade"}) {
    print("Promenade startArea",stop+1)
    walk("Promenade arrival to first reflector",from:world.teleports[stop].pos,[(-82,102.5)],expectY:u+0.6,area:"Rooftop",worldSpace:true)
}
for (start,end):(Float,Float) in [(70,102.5),(112,144.5),(158,184.5)] {
    walk("Full timber strip at \(start)",from:V3(-82,u+0.6,start),[(-82,end),(-82,start)],expectY:u+0.6,area:"Rooftop",worldSpace:true)
}
for z:Float in [65.2,106.8,150.7,193.4] {
    walk("Roof cabinet front at \(z)",from:V3(-74,u,z),[(-79,z)],barrier:true,expectY:u,area:"Rooftop",worldSpace:true)
}
if let stop = world.teleports.firstIndex(where:{$0.name=="West 4 Terrace View"}) {
    print("West terrace startArea",stop+1)
    walk("West terrace viewpoint to gallery",from:world.teleports[stop].pos,[(-42,128),(-42,134.1),(-33,134.1),(-27,136.81),(-22,141.81)],expectY:u,area:"West 4F Gallery",worldSpace:true,tolerance:0.1)
}
verify(world.westGalleryGlass.count==28 && world.westGalleryGlass.allSatisfy {
    $0.2.y>$0.3.y && abs($0.0.y-u-5.57)<0.001
},"West terrace 28 rising upper panes")
verify(world.westGallerySheets.count==56 && world.westGalleryLights.count==28 &&
       world.westGallerySheets.filter { abs($0.2.z-146.72)<0.001 }.count==28,
       "West terrace gallery roof returns to West 4 behind continuous daylight strip")
for (i,light) in world.westGalleryLights.enumerated() {
    let sheets = world.westGallerySheets
    verify(sheets[2*i].3==light.0 && sheets[2*i].2==light.1 &&
           sheets[2*i+1].0==light.3 && sheets[2*i+1].1==light.2,
           "West terrace sealed skylight bay \(i)")
}
let westRoomCaps = world.prisms.filter { p in
    (abs(p.y0-u-4.4)<0.001 || abs(p.y0-u-4.6)<0.001) &&
    p.pts.contains { abs($0.x+30)<0.001 && $0.y>145 && $0.y<=147 }
}
verify(westRoomCaps.count==2 && westRoomCaps.allSatisfy { p in
    p.pts.allSatisfy { $0.x+$0.y>114.9 }
},"West terrace room roof and soffit stay inside the glass")
let roofArrival = world.teleports.first { $0.name == "Rooftop Exhibition Area" }!
walk("Rooftop arrival to vehicle apron",from:roofArrival.pos,[(-58,190),(-58,202),(-32,202)],expectY:u,area:"West 4F Truck Road",worldSpace:true)
walk("West truck road across apron to rooftop",from:V3(-55,u,211),[(-55,193)],expectY:u,area:"Rooftop",worldSpace:true)
for z:Float in [86,130,172] {
    walk("Rooftop promenade at \(z)",from:V3(-68,u,z),[(-82,z),(-82,z+8)],expectY:u+0.6,area:"Rooftop",worldSpace:true)
    walk("Rooftop edge at \(z)",from:V3(-82,u+0.6,z),[(-87,z)],barrier:true,expectY:u+0.6,area:"Rooftop",worldSpace:true)
}
walk("Rooftop inner aisle",from:V3(-25,u,73),[(-25,126),(-40,126)],expectY:u,area:"Rooftop",worldSpace:true)
verify(world.westBays.count == 5, "West 3 and 4 roof count")
// Project the nearest tips over the atrium from the plaza camera. Normalize
// by the projected distance between the two tips to avoid a FOV dependency.
let westPair = world.westBays.filter { $0.z > 170 && $0.x < 50 }
let plazaEye = World.deck + Player.eye
for bay in westPair {
    let tip = bay.skin(-1,-1)
    let rise = (tip.y-plazaEye)/(tip.z+100) - (25.9-plazaEye)/184
    let ratio = rise*(tip.z+100)/44
    verify(ratio > 0.045 && ratio < 0.095,"West 4 raised roof visible over atrium at x=\(bay.x)")
}
verify(abs(WestBay.peak-0.3-u-18)<0.001,"West hall inner roof retains 18 m apex")
for (i, dest) in world.teleports.filter({ $0.name.hasPrefix("South Hall ") }).enumerated() {
    var visitor = Player()
    visitor.apply(dest)
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<120 { visitor.step(input, dt: 1.0 / 60, world: world) }
    verify(simd_distance(dest.pos, visitor.pos) > 3 && world.area(at: visitor.pos)?.name == "South \(i + 1)",
           "Go menu arrival and walk inside South \(i + 1)")
}
verify(world.teleports.filter { $0.name.hasPrefix("South Hall ") }.count == 4, "All South arrivals available")
for base in [Float(0), u] {
    for z: Float in [319.1, 324.9] {
        let point = P2(-50, z)
        verify(world.solids.contains { $0.pts.count == 10 && $0.y0 == base && $0.y1 == base + (base == 0 ? 12 : 13)
            && $0.inBounds(point, margin: 0) && Poly.contains($0.pts, point) }, "South round support at \(z), level \(base)")
    }
    walk("South open divider near west edge", from: V3(-74, base, 315), [(-74, 330)], expectY: base, area: base == 0 ? "South 2" : "South 4")
}
for y:Float in [0,u] {
    for (i,z) in [Float(266.2),336.7].enumerated() {
        let n = i+1+(y == 0 ? 0 : 2)
        let hall = "South "+String(n)
        walk(hall+" perimeter aisle",from:V3(-77.5,y,z-3),[(-77.5,z+9)],expectY:y,area:hall,worldSpace:true)
        walk(hall+" opposite aisle",from:V3(-21.5,y,z-3),[(-21.5,z+9)],expectY:y,area:hall,worldSpace:true)
        let covers = world.prisms.filter { $0.mat == .southCover && abs($0.y0-y-0.062)<0.001 && (($0.pts[0].y < 322) == (i == 0)) }
        verify(covers.count == (y == 0 ? 13 : 12),hall+" main and secondary floor channels")
    }
}
for (i,cx) in [Float(-69.86),-59.35,-39.65,-29.14].enumerated() {
    let room = "South 4 Meeting Room "+String(i+1)
    let outer = i == 0 || i == 3
    let offset:Float = outer ? 3.34 : 4
    let clear = world.areas.first { $0.name == room }.map { abs(Poly.area($0.pts)) }
    verify(abs((clear ?? 0)-(outer ? 24 : 25))<0.01,room+" clear area")
    let approach = i<2 ? Float(-59) : -40
    walk(room+" aisle",from:V3(approach,u,387),[(approach,393)],expectY:u,area:"South 4 Meeting Rooms",worldSpace:true,tolerance:0.1)
    let line:Float = outer ? 394.66 : 395.21
    walk(room+" between doors",from:nil,[(cx-offset,393),(cx-offset,line),(cx+offset,line)],expectY:u,area:room,worldSpace:true,tolerance:0.05)
    walk(room+" back to aisle",from:nil,[(cx+offset,393)],expectY:u,area:"South 4 Meeting Rooms",worldSpace:true,tolerance:0.09)
    for door in [cx-offset,cx+offset] {
        walk(room+" entry "+String(door),from:nil,[(door,393),(door,395.85)],expectY:u,area:room,worldSpace:true,tolerance:0.09)
        walk(room+" exit "+String(door),from:nil,[(door,393)],expectY:u,area:"South 4 Meeting Rooms",worldSpace:true,tolerance:0.09)
    }
}
let south5 = World.southFifth
for west in [true,false] {
    let side = west ? "gallery" : "truck deck"
    let start:Float = west ? -91.5 : -8.5
    let dir:Float = west ? 1 : -1
    func x(_ distance:Float) -> Float { start+dir*distance }
    let outside: [(Float,Float)] = west ? [(-94,390.28),(-96.4,390.28),(-96.4,395.45)] : [(-4.4,395.45)]
    let path:[(Float,Float)] = outside + [(x(1),395.45),(x(8.5),395.45),(x(8.5),393.95),
                                        (x(1),393.95),(x(1),392.18),(x(11.45),392.18)]
    let from = west ? V3(-94,u,386) : V3(-4.4,u,386)
    walk("South 5F from "+side,from:from,path,expectY:south5,area:"South 5F Corridor",worldSpace:true,tolerance:0.1)
    walk("South 5F back to "+side,from:nil,Array(path.reversed())+[(from.x,from.z)],expectY:u,area:west ? "South Gallery" : "South Truck Yard 4F",worldSpace:true,tolerance:0.1)
}
walk("South 5F full aisle",from:V3(-80.6,south5,392.46),[(-19.4,392.46)],expectY:south5,area:"South 5F Corridor",worldSpace:true,tolerance:0.08)
for (i,x) in [Float(-78.67),-72.51,-66.19,-59.38].enumerated() {
    let name = "South 4 Meeting Room "+String(i+5)
    let plan = world.areas.first { $0.name == name && $0.floorLabel == "5F" }
    verify(abs((plan.map { abs(Poly.area($0.pts)) } ?? 0)-(i==0 ? 21 : 19))<0.01,name+" 5F clear area")
    walk(name+" entry",from:V3(-80.48,south5,392.46),[(x,392.46),(x,394.96),(x+3.8,394.96)],expectY:south5,area:name,worldSpace:true,tolerance:0.1)
    walk(name+" exit",from:nil,[(x,394.96),(x,392.46)],expectY:south5,area:"South 5F Corridor",worldSpace:true,tolerance:0.1)
}
verify(world.southBays.count == 2 && world.southBays.allSatisfy { abs($0.peak - u - 18.35) < 0.001 }, "South twin roof peaks")
for (i, z) in [Float(279.5), 294, 349.9, 364.3].enumerated() {
    walk("South upper loading bay \(i + 1)", from: V3(-4, u, z), [(-30, z)], expectY: u, area: i < 2 ? "South 3" : "South 4")
}
walk("South 1 to 2", from: V3(-46, 0, 310), [(-46, 335)], expectY: 0, area: "South 2")
walk("South 3 to 4", from: V3(-46, u, 310), [(-46, 335)], expectY: u, area: "South 4")
for (i, dest) in world.teleports.filter({ $0.name.hasPrefix("West Hall ") }).enumerated() {
    var visitor = Player()
    visitor.apply(dest)
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<120 { visitor.step(input, dt: 1.0 / 60, world: world) }
    verify(simd_distance(dest.pos, visitor.pos) > 3 && world.area(at: visitor.pos)?.name == "West \(i + 1)",
           "Go menu arrival and walk inside West \(i + 1)")
}
let upperLamps = world.prisms.filter { $0.mat == .westLamp && $0.y0>u }
verify(upperLamps.filter { abs($0.y0-u-13.05)<0.001 }.count == 320,"West upper five arrays of 16 four-lamp clusters")
verify(upperLamps.filter { abs($0.y0-u-12.92)<0.001 }.count == 20,"West upper girder lights")
for x:Float in [58,91] {
    walk("West open divider at \(x)",from:V3(x,u,142),[(x,159)],expectY:u,area:"West 4")
}
for z:Float in [129.3,173] {
    walk("West upper eastern freight door \(z)",from:V3(105,u,z),[(87,z)],expectY:u,area:z<150 ? "West 3":"West 4")
}
for x:Float in [-13.7,75] {
    walk("West 4 freight door \(x)",from:V3(x,u,202),[(x,182)],expectY:u,area:"West 4")
}
walk("West 3 through movable divider to 4", from: V3(70, u, 74), [(70, 174), (-27, 174)], expectY: u, area: "West 4")
walk("West 1 loading A into hall", from: V3(101, 0, 85.3), [(90, 85.3)], expectY: 0, area: "West 1")
for (i,centre) in [Float(85.3),129.3,173,-58.4,-13.8].enumerated() {
    let end = i>=3
    let clear:Float = end ? 6 : 4.1
    for off:Float in [-3,0,3] {
        let a = end ? V3(centre+off,0,208) : V3(-93.5,0,centre+off)
        let b = end ? (centre+off,Float(191)) : (Float(-75),centre+off)
        walk("West 2 loading entry \(i) offset \(off)",from:a,[b],expectY:0,area:"West 2",worldSpace:true,tolerance:0.1)
        walk("West 2 loading return \(i) offset \(off)",from:nil,[(a.x,a.z)],expectY:0,area:a.x > -12 ? "South Passage" : "West 2 Loading Yard",worldSpace:true,tolerance:0.1)
        let point = end ? P2(a.x,196.5) : P2(-82,a.z)
        let panels = world.prisms.filter { $0.mat == .shutter && Poly.contains($0.pts,point) }
        verify(panels.contains { abs($0.y0-clear)<0.001 } && panels.allSatisfy { $0.y0>=clear },"West 2 shutter clearance \(i) offset \(off)")
    }
}
walk("West 2 along yard to end",from:V3(-93.4,0,56),[(-93.4,198),(-91,205),(-84.4,208.2),(-14,208.2)],expectY:0,area:"West 2 Loading Yard",worldSpace:true)
for z:Float in [88,155,217,240,287,370] {
    let offshore = P2(-142,z)
    verify(!world.prisms.contains { $0.y1>0 && Poly.contains($0.pts,offshore) } &&
           !world.ribbons.contains { $0.line.contains { $0.x < -140 && $0.x > -150 && abs($0.y-z)<4 } },
           "No imported pavement or lawn beyond quay at \(z)")
}
if let i = world.teleports.firstIndex(where:{$0.name=="Palm Walk"}) { print("Palm Walk startArea",i+1) }
walk("Garden transverse path",from:V3(-105,0,-129),[(-34,-131.84)],expectY:0,area:"Station Garden",worldSpace:true,tolerance:0.14)
walk("Garden path to waterfront",from:nil,[(-105,-129)],expectY:0,area:"Waterfront Walk",worldSpace:true,tolerance:0.14)
walk("Garden diagonal path",from:V3(-65.6,0,-154),[(-81.6,-124),(-89,-122),(-96,-115),(-99,-110),(-105,-113)],expectY:0,area:"Waterfront Walk",worldSpace:true,tolerance:0.14)
walk("Waterfront sidewalk past palms",from:nil,[(-105,-35)],expectY:0,area:"Waterfront Walk",worldSpace:true)
walk("Waterfront sidewalk return",from:nil,[(-105,-141)],expectY:0,area:"Waterfront Walk",worldSpace:true)
walk("Palm Walk along road",from:V3(-121,0,-102),[(-121,-55)],expectY:0,area:"Palm Walk",worldSpace:true)
walk("Waterfront driveway to terminal",from:V3(-112,0,-45),[(-83,-45)],expectY:0,area:"Central Terminal",worldSpace:true)
verify(world.palms.count==6 && world.palms.allSatisfy { p in
    world.solids.contains { s in abs(s.y1-p.y)<0.01 && Poly.contains(s.pts,P2(p.x,p.z)) }
},"Palm crowns align with six solid trunks")
for z:Float in [-72.85,-67.55,-53.65,-40.2] {
    verify(world.solids.contains { $0.y0==0 && $0.y1>=4.12 && Poly.contains($0.pts,P2(-91.9,z)) },
           "Outer terminal girder supported at "+String(z))
}
walk("Park toilet facade",from:V3(-130,0,115.6),[(-124,115.6)],barrier:true,expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Quay from turnaround to park",from:V3(-137,0,79),[(-137,108)],expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Pier Park full length",from:nil,[(-137,402)],expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Pier Park return to quay",from:nil,[(-137,88)],expectY:0,area:"Quayside Walk",worldSpace:true)
for z:Float in [14,94,115,222,285,390] {
    walk("Pier rail at \(z)",from:V3(-137,0,z),[(-142,z)],barrier:true,expectY:0,area:z<104 ? "Quayside Walk" : "Ariake West Pier Park",worldSpace:true)
}
walk("Park diagonal from facilities",from:V3(-121.45,0,125),[(-131.6,208),(-134.6,218)],expectY:0,area:"Ariake West Pier Park",worldSpace:true,tolerance:0.16)
walk("Park diagonal to shelter",from:V3(-121.9,0,254),[(-127.8,370),(-127.5,396)],expectY:0,area:"Ariake West Pier Park",worldSpace:true,tolerance:0.16)
walk("Shelter seating",from:V3(-127.5,0,384),[(-132,384)],barrier:true,expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Park square to South pier road",from:V3(-137,0,239),[(-106.95,239),(-106.95,389)],expectY:0,area:"South Pier Road",worldSpace:true)
walk("Pier road around parking row",from:nil,[(-94.5,389),(-94.5,234)],expectY:0,area:"South Pier Road",worldSpace:true)
for i in 0..<17 {
    let z = 234+Float(i)*9+4.5
    walk("Covered parking bay \(i)",from:V3(-94,0,z),[(-101.1,z)],expectY:0,area:"South Pier Road",worldSpace:true,tolerance:0.12)
}
for z:Float in [279,349] {
    for offset:Float in [-4,0,4] {
        walk("Pier road into hall \(z+offset)",from:V3(-96.6,0,z+offset),[(-77,z+offset)],expectY:0,area:z<300 ? "South 1" : "South 2",worldSpace:true,tolerance:0.14)
        walk("Return to pier road \(z+offset)",from:nil,[(-96.6,z+offset)],expectY:0,area:"South Pier Road",worldSpace:true,tolerance:0.14)
    }
}
walk("Waterfront approach around planting",from:V3(-123,0,25),[(-123,65),(-130,82),(-129,93),(-120,99),(-110,96),(-107,87),(-113,71),(-114,35)],expectY:0,area:"Waterfront Approach",worldSpace:true)
walk("Waterfront approach into loop",from:nil,[(-110,74),(-107,87)],expectY:0,area:"Waterfront Turnaround",worldSpace:true)
for radius:Float in [9.4,13.8,15.5] {
    let loop = (1...48).map { i -> (Float,Float) in
        let angle = Float(i)*Float.pi/24
        return (-118.6+radius*cos(angle),87.3+radius*sin(angle))
    }
    walk("Waterfront full circuit at radius \(radius)",from:V3(-118.6+radius,0,87.3),loop,expectY:0,area:"Waterfront Turnaround",worldSpace:true,tolerance:0.12)
}
walk("West 2 loading A into hall", from: V3(-13.8, 0, 200), [(-13.8, 186)], expectY: 0, area: "West 2")
walk("West 3 loading B into hall", from: V3(105, u, 85.3), [(87, 85.3)], expectY: u, area: "West 3")
walk("West 4 loading C into hall", from: V3(30.6, u, 202), [(30.6, 182)], expectY: u, area: "West 4")
for side: Float in [-1, 1] {
    let covers = world.prisms.filter { p in
        p.mat == .westCover && p.y1 < 0.1 && p.pts.allSatisfy { ($0.x - 8.3) * side > 0 }
    }
    let main = covers.filter { p in
        let xs = p.pts.map { $0.x }
        return xs.max()! - xs.min()! > 30
    }
    verify(main.count == 33 && covers.count - main.count == 4, "West lower hall 33 main and four branch service trenches")
}
for hall in 1...2 {
    let direction:Float = hall == 1 ? 1 : -1
    func hx(_ a:Float) -> Float { hall == 1 ? a : 16.6-a }
    let labels = world.signs.filter { $0.text == "West Hall \(hall) corner" }
    verify(labels.count == 2 && labels.contains { $0.yaw == 0 } &&
           labels.contains { abs($0.yaw-direction * .pi/2)<0.001 },"West \(hall) perpendicular lookout signs")
    for z:Float in [85.3,129.3,173] {
        walk("West \(hall) side entrance \(z)",from:V3(hx(100.6),0,z),[(hx(91),z)],expectY:0,area:"West \(hall)",worldSpace:true)
    }
    for x:Float in [30.4,75] {
        walk("West \(hall) end entrance \(x)",from:V3(hx(x),0,199),[(hx(x),185)],expectY:0,area:"West \(hall)",worldSpace:true)
    }
}
let westLinings = world.bridgeFaces.filter { face in
    face.4 == .westSoffit && simd_distance(face.0,face.1)>30
}
verify(westLinings.count == 6 && westLinings.allSatisfy { face in
    let normal = simd_normalize(simd_cross(face.1-face.0,face.2-face.0))
    return normal.y < -0.4 && normal.y > -0.55 && face.2.y-face.1.y>4
}, "West loading linings incline into the halls on six runs")
for target in [V3(96.96,u+6.6,194.86),V3(94.08,u+11.8,191.98)] {
    let matches = westLinings.filter { face in
        [face.0,face.1,face.2,face.3].contains { simd_distance($0,target)<0.002 }
    }
    verify(matches.count==2,"West upper lining shares corner at \(target.y)")
}
let westVents = world.beams.filter { $0.mat == .westNozzle }
verify(westVents.filter { $0.p0.y<u }.count==76 && westVents.filter { $0.p0.y>u }.count==42,
       "West outlets follow clear intervals between loading piers")
verify(westVents.allSatisfy { vent in
    let dir = simd_normalize(vent.p1-vent.p0)
    let minY:Float = vent.p0.y>u ? u+4.7 : 6
    return vent.p1.y-vent.width/2>minY && westLinings.contains { face in
        let normal = simd_normalize(simd_cross(face.1-face.0,face.2-face.0))
        return simd_dot(dir,normal)>0.999 && abs(simd_dot(vent.p0-face.0,normal)+0.04)<0.002
    }
},"West outlets seat normal to the lining and clear truck heads")
if let index = world.teleports.firstIndex(where: { $0.name=="West Loading Aisle" }) {
    print("Loading aisle startArea",index+1)
    walk("West 4 loading aisle across all bays",from:world.teleports[index].pos,[(86,187)],expectY:u,area:"West 4",worldSpace:true)
}
let westDoors = world.prisms.filter { p in
    p.mat == .shutter && p.pts.allSatisfy { $0.x > -83 && $0.x < 99 && $0.y > 59 && $0.y < 197 }
}
for (top, count) in [(Float(6), 7), (4.1, 3), (u + 4.7, 6)] {
    let group = westDoors.filter { abs($0.y0 - top) < 0.001 }
    let correct = group.allSatisfy { p in
        let xs = p.pts.map { $0.x }, zs = p.pts.map { $0.y }
        let width = max(xs.max()! - xs.min()!, zs.max()! - zs.min()!)
        return abs(width - 7.4) < 0.001 && abs(p.y1 - p.y0 - 0.27) < 0.001
    }
    verify(group.count == count && correct, "West loading doors width and full clearance at head elevation \(top)")
}
verify(world.bridgePiers.count == 4,"Yagura four lines of support")
walk("Underpass destination to first opening",from:V3(-10,0,-157.4),[(-1.85,-157.4),(-1.85,-148.5)],expectY:0,area:"Underpass",worldSpace:true,tolerance:0.1)
for pier in world.bridgePiers {
    let z = pier.center.y
    verify(pier.radius(0)<pier.radius(pier.top) && pier.spread(pier.lintel)>0.5,"Yagura flared pier at "+String(z))
    for s:Float in [-1,1] {
        let x = pier.center.x+s*2.45
        walk("Yagura pier opening "+String(x)+" at "+String(z),from:V3(x,0,z-3),[(x,z+3)],
             expectY:0,area:"Underpass",worldSpace:true,tolerance:0.09)
    }
    walk("Yagura centre web "+String(z),from:V3(0.6,0,z-3),[(0.6,z+3)],barrier:true,expectY:0,area:"Underpass",worldSpace:true)
}
for z:Float in [-202.4,-183.4,-166.5] {
    walk("Yagura grade crossing "+String(z),from:V3(-10,0,z),[(11, z)],expectY:0,area:"Underpass",worldSpace:true)
}
walk("Yagura west pavement",from:V3(-8.8,0,-232),[(-9.2,-216)],expectY:0,area:"Underpass",worldSpace:true)
let bridgeSpan = world.prisms.filter { piece in
    piece.mat == .deck && abs(piece.y1-d)<0.001 &&
    piece.pts.contains(P2(-10.4,-203)) && piece.pts.contains(P2(11.6,-147))
}
verify(bridgeSpan.count == 1 && abs(Poly.area(bridgeSpan[0].pts)-56*22)<0.01,"Yagura Bridge deck 56 x 22 m")
walk("Yagura sheltered lane",from:V3(-7.9,d,-231),[(-7.9,-119),(-7.9,-115)],expectY:d,area:"Entrance Approach")
walk("Yagura return under arches",from:nil,[(-7.9,-231)],expectY:d,area:"Yagura Bridge Approach")
walk("Yagura outside lane",from:V3(9,d,-229),[(9,-124)],expectY:d,area:"Yagura Bridge Approach")
// A round post allows sliding around it. Check capsule clearance through
// the full approach instead of requiring an unreachable point beyond it.
for x:Float in [-9.63,-6.17] {
    var closest:Float = 10
    for i in 0...28 {
        let z = -231+Float(i)*4
        var visitor = Player()
        visitor.pos = V3(-7.9,d,z)
        var input = MoveInput()
        input.strafe = x < -7.9 ? -1 : 1
        for _ in 0..<32 {
            visitor.step(input,dt:1.0/60,world:world)
            closest = min(closest,simd_distance(P2(visitor.pos.x,visitor.pos.z),P2(x,z)))
        }
    }
    verify(closest >= Player.radius+0.08 && closest < 0.5,"Yagura canopy post clearance at x=\(x)")
}
walk("Yagura crossing between posts",from:V3(-7.9,d,-195),[(-7.9,-193),(-4.5,-193)],expectY:d,area:"Yagura Bridge",tolerance:0.12)
walk("Yagura outside rail",from:V3(9,d,-175),[(13,-175)],barrier:true,expectY:d,area:"Yagura Bridge")
verify(world.bridgePlanters.count == 12 && world.bridgePlanters.allSatisfy { p in
    abs(abs(p.x-0.6)-5.45)<0.01 && abs(p.y-d-0.594)<0.001
}, "Yagura planting beds on inner side of raised tile strips")
let stays = world.beams.filter { $0.mat == .dark && $0.width < 0.08 && abs($0.p0.x-0.6) < 6 &&
    $0.p0.z > -205 && $0.p0.z < -120 && $0.p1.y > 13 }
verify(stays.count == 12 && stays.allSatisfy { min($0.p0.z,$0.p1.z) > -171 }, "Yagura stays clear elevated railway")
walk("Yagura centre across span",from:V3(0.6,d,-222),[(0.6,-149)],expectY:d,area:"Yagura Bridge")
walk("Station approach through glazed canopy", from: V3(0.8,d,-131), [(0.8,-98)], expectY:d, area:"Entrance Approach")
walk("Canopy footing collision", from: V3(7.05,d,-115), [(7.05,-107)], barrier:true, expectY:d, area:"Entrance Approach")
for (bay,z) in EntranceDoor.centers.enumerated() {
    walk("Main entrance inward bay \(bay+1)",from:V3(29,d,z),[(52,z)],expectY:d,area:"Entrance Hall",worldSpace:true)
    walk("Main entrance outward bay \(bay+1)",from:nil,[(29,z)],expectY:d,area:"Entrance Plaza",worldSpace:true)
    verify(!world.prisms.contains { p in p.y0 < d+1.6 && p.y1 > d+1.6 && Poly.contains(p.pts,P2(32,z)) },
           "Door clear of centre mullion \(bay+1)")
}
walk("Portal central pier",from:V3(29,d,0),[(34,0)],barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true)
for side:Float in [-1,1] {
    walk("Portal return glazing \(side)",from:V3(37,d,side*10),[(37,side*16)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
}
// A round support can deflect a walker around it. Check the entire
// path against its inscribed radius, including grazing approaches.
for post in [P2(21.65,0),P2(26.85,0),P2(24.25,-2.6),P2(24.25,2.6)] {
    verify(world.resolve(post,y:d) == nil,"Entrance post centre blocked \(post)")
    for offset:Float in [-0.72,0,0.72] {
        var visitor = Player()
        visitor.pos = V3(post.x-2,d,post.y+offset)
        visitor.yaw = -.pi/2
        var input = MoveInput()
        input.forward = 1
        var closest = Float.infinity
        for _ in 0..<84 {
            visitor.step(input,dt:1.0/60,world:world)
            closest = min(closest,simd_distance(P2(visitor.pos.x,visitor.pos.z),post))
        }
        let minimum = Player.radius+0.61*cos(Float.pi/24)
        verify(closest >= minimum-0.002 && closest < 0.98,"Post clearance \(post) offset \(offset) closest \(closest)")
    }
}
for side:Float in [-1,1] {
    let lane = side*1.3
    walk("Between entrance posts",from:V3(11,d,0),[(20,lane),(28,lane),(30,side*2.6),(53,side*2.6)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
    let outer = side*5.75
    walk("Beyond entrance posts",from:V3(11,d,outer),[(53,outer)],expectY:d,area:"Entrance Hall",worldSpace:true)
}
let crownFaces = world.crownSheets.filter { $0.0.y > 57 }
verify(world.crownSheets.count-crownFaces.count == 12,"One three-sided cover per tower corner")
verify(crownFaces.count == 8,"Two facets per projecting conference roof")
for axis in [0,2] {
    for sign:Float in [-1,1] {
        let center = V3(0.8,0,0)
        let pair = crownFaces.filter { abs(($0.0-center)[axis]-sign*46.72)<0.01 }
        verify(pair.count == 2 && pair.allSatisfy { a,b,c in
            abs((a-center)[2-axis])<0.01 && simd_cross(b-a,c-a).y>0
        },"Conference gable center and outward face \(axis) \(sign)")
    }
}
verify(world.prisms.filter { $0.mat == .crownGreen && abs(Poly.area($0.pts)-408.04)<0.05 }.count == 1,"Central rooftop marking")
// The fascia repeats every half sheet around the four roof edges.
let caps = world.prisms.filter { $0.mat == .shellMetal && abs($0.y0-52.36)<0.002 && abs($0.y1-52.65)<0.002 }
for axis in [0,1] {
    for side:Float in [-1,1] {
        let points = caps.map { $0.pts.reduce(P2.zero,+)/4-P2(0.8,0) }
        let run = points.filter { abs($0[axis]-47.212*side)<0.01 }.map { $0[1-axis] }.sorted()
        verify(run.count==40 && run.enumerated().allSatisfy { i,u in
            abs(u+47-(Float(i)+0.5)*2.35)<0.01
        },"Tower fascia panel alignment axis "+String(axis)+" side "+String(side))
    }
}
for side:Float in [-1,1] {
    let bars = world.beams.filter { b in
        b.mat == .shellMetal && abs(b.p0.z+20.9-side*1.74)<0.002 &&
        b.p0.x>43.5 && b.p1.x<84.7 && b.p1.y>b.p0.y
    }
    verify(bars.count==17 && bars.allSatisfy { b in
        let delta = b.p1-b.p0
        let y = 35.15-(b.p0.x-38.3)*22.55/46.4
        return abs(delta.x-delta.y*22.55/46.4)<0.002 && abs(b.p0.y-y)<0.002 &&
            abs(b.p1.z-b.p0.z)<0.002 && abs(delta.y+delta.x*22.55/46.4-3.4)<0.002
    },"Escalator mullions square to glazing "+String(side))
    let rails = world.beams.filter { b in
        b.mat == .shellMetal && abs(b.p0.z+20.9-side*1.77)<0.002 &&
        abs(b.p0.x-43.5)<0.001 && abs(b.p1.x-84.7)<0.001
    }
    verify(rails.count==5 && rails.allSatisfy { b in
        abs(b.p0.y-b.p1.y-41.2*22.55/46.4)<0.002
    },"Four rows of inclined glazing "+String(side))
}
let bayPanels = world.prisms.filter { $0.mat == .towerBay }
verify(bayPanels.count == 4 && bayPanels.allSatisfy { abs($0.y0-35.16)<0.01 && abs($0.y1-40.12)<0.01 },
       "All four Conference Tower glazing heights")
for axis in [0,1] {
    for side:Float in [-1,1] {
        let origin = P2(0.8,0)
        let target = side*34.08
        let aligned = bayPanels.filter { pane in
            let c = pane.pts.reduce(P2.zero,+)/Float(pane.pts.count)-origin
            return abs(c[axis]-target)<0.01 && abs(c[1-axis])<0.01
        }
        verify(aligned.count == 1,"Tower window axis "+String(axis)+" side "+String(side))
    }
}
let lowerBraces = world.beams.filter { ($0.mat == .truss || $0.mat == .towerBrace) && abs($0.p0.y-35.32)<0.01 && abs($0.p1.y-39.54)<0.01 }
verify(lowerBraces.count == 8 && lowerBraces.allSatisfy { beam in
    let p = abs(P2(beam.p0.x-0.8,beam.p0.z))
    return abs(max(p.x,p.y)-33.56)<0.01 && max(p.x,p.y)+beam.width/2 < 34.03
},"Lower V braces fit behind the glass")
// Measure the final placement relative to the window and recessed shelf.
let bayLamps = world.prisms.filter { $0.mat == .shellMetal && $0.y0>40 && $0.y1<43 && $0.pts.count==24 && $0.pts.allSatisfy { $0.y < -35 && $0.y > -40 } }
let lampCentres = bayLamps.map { $0.pts.reduce(P2.zero,+)/24 }.sorted { $0.x < $1.x }
verify(lampCentres.count==6 && lampCentres.enumerated().allSatisfy { i,c in
    abs(c.x-(0.8+(Float(i)-2.5)*1.42))<0.005 && abs(c.y+37.68)<0.005
},"Six round fittings centred beneath the station bay")
let coffers = world.prisms.filter { $0.mat == .dark && abs($0.y0-41.91)<0.002 }
verify(coffers.count==6 && lampCentres.allSatisfy { c in coffers.filter { Poly.contains($0.pts,c) }.count==1 },
       "One coffer per downlight")
let drapes = world.prisms.filter { $0.mat == .towerCurtain }
verify(drapes.count==1 && drapes[0].pts.allSatisfy { $0.y > -33.33 && $0.y < -29.3 },
       "Curtains sit behind the station V and outside the conference room")
let transom = world.beams.filter { $0.mat == .pierFrame && abs($0.p0.y-46.35)<0.01 }
let towerOrigin = P2(0.8,0)
for axis in 0...1 {
    for side:Float in [-1,1] {
        let name = "Tower face "+String(axis)+" / "+String(side)
        let sill = world.prisms.filter { p in
            p.mat == .pierFrame && abs(p.y1-43.53)<0.002 &&
            p.pts.allSatisfy { ($0-towerOrigin)[axis]*side > 37.8 }
        }
        verify(sill.count==1 && sill[0].pts.allSatisfy {
            let lateral = abs(($0-towerOrigin)[1-axis])
            return lateral > 4.44 && lateral < (50.61-43.53)*15.8/23.31
        },name+" upper sill supports deck inside sloping trim")
        let diagonals = world.beams.filter { b in
            b.mat == .pierFrame && abs(b.p1.y-43.61)<0.005 &&
            abs((P2(b.p1.x,b.p1.z)-towerOrigin)[axis]-side*41.17)<0.005
        }
        let tips = diagonals.map { (P2($0.p1.x,$0.p1.z)-towerOrigin)[1-axis] }.sorted()
        verify(tips.count==4 && zip(tips,[-3.73,-2.26,2.26,3.73]).allSatisfy { abs($0-$1)<0.01 },
               name+" nested frame below pointed head")
        let pair = transom.filter { beam in
            let start = P2(beam.p0.x,beam.p0.z)-towerOrigin
            return abs(start[axis]-side*41.3)<0.01 && abs(start[1-axis])<0.01
        }
        let ends = pair.map { (P2($0.p1.x,$0.p1.z)-towerOrigin)[1-axis] }.sorted()
        verify(pair.count==2 && abs(ends[0]+5.7)<0.01 && abs(ends[1]-5.7)<0.01 &&
               pair.allSatisfy { abs($0.p1.y-43.47)<0.01 },name+" pointed window head")
        for (h,depth,span):(Float,Float,Float) in [(35.53,35.23,19.88),(43.63,42.12,8.88)] {
            let decks = world.prisms.filter { p in
                guard p.mat == .pierFrame && abs(p.y1-h)<0.01 && abs(p.y0-h+0.14)<0.01 else { return false }
                let pts = p.pts.map { $0-towerOrigin }
                let widths = pts.map { $0[1-axis] }
                return abs(pts.map { $0[axis]*side }.max()!-depth)<0.01 &&
                       abs(widths.max()!-widths.min()!-span)<0.01
            }
            verify(decks.count==1,name+" maintenance platform "+String(h))
        }
        var q = towerOrigin
        q[axis] += 43.7*side
        verify(world.solids.contains { $0.y0==52.6 && $0.y1>53.6 && Poly.contains($0.pts,q) },
               name+" setback terrace guard")
    }
}
verify(world.prisms.filter { $0.mat == .soffitSheet }.count == 8,"Four mirrored fields around the soffit diamond")
// Work directly in registered site coordinates. The four east-facing
// vestibules have unequal depths because the shafts sit off centre.
for sx:Float in [-1,1] {
    for sz:Float in [-1,1] {
        let x = 0.8+23.5*sx, z = 22.4*sz
        let label = "Tower pier \(Int(sx)),\(Int(sz))"
        let center = P2(x,23.5*sz)
        let braces = world.beams.filter { b in
            let start = abs(P2(b.p0.x,b.p0.z)-center)
            let end = abs(P2(b.p1.x,b.p1.z)-center)
            return b.mat == .shellMetal && abs(b.width-0.265)<0.001 &&
                max(start.x,start.y)<7.1 && max(end.x,end.y)<7.1 && b.p0.y > d && b.p1.y < 27.3
        }
        verify(braces.count == 16,label+" two continuous diagonals per half on all four faces")
        for row in [5,17] {
            let height = d+Float(row)*21.15/22
            let crossings = braces.filter { b in
                let t = (height-b.height/2-b.p0.y)/(b.p1.y-b.p0.y)
                let point = b.p0+(b.p1-b.p0)*t
                let delta = abs(P2(point.x,point.z)-center)
                return (0...1).contains(t) && min(delta.x,delta.y)<0.01 && abs(max(delta.x,delta.y)-6.82)<0.15
            }
            verify(crossings.count == 8,label+" crosses at rail "+String(row))
        }
        let entryWeb = braces.filter { $0.p0.x > x+6.5 && $0.p1.x > x+6.5 }
        verify(entryWeb.count == 4 && entryWeb.allSatisfy { $0.p0.y > d+3.56 },label+" braces clear entrance soffit")
        let lid = world.prisms.filter { $0.mat == .ceiling && abs($0.y0-d-3.44)<0.002 }
        let coreEdge = 0.8+22.4*sx+5
        verify((1...19).allSatisfy { i in
            let pt = P2(coreEdge+(x+7.63-coreEdge)*Float(i)/20,z)
            return lid.contains { Poly.contains($0.pts,pt) }
        },label+" continuous ceiling at lift entrance")
        let glazingBars = world.prisms.filter { p in
            guard p.mat == .shellMetal && abs(p.y1-p.y0-0.085)<0.002 && p.pts.count == 4 else { return false }
            let c = p.pts.reduce(P2.zero,+)/4-center
            return abs(c.x)<0.01 && abs(c.y-7.735*sz)<0.01
        }
        let heights = glazingBars.map { $0.y0+0.046 }.sorted()
        verify(heights.count == 23 && heights.enumerated().allSatisfy { i,h in
            abs(h-(d+21.15*Float(i)/22))<0.005
        },label+" 22 glazed rows under the cap")
        walk(label+" glass",from:V3(x,d,34*sz),[(x,29*sz)],barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true)
        walk(label+" vestibule",from:V3(x+9.5,d,z),[(x+6.95,z)],expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.08)
        walk(label+" exit",from:nil,[(x+9.5,z)],expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.08)
    }
}
let pierFittings = world.beams.filter { b in
    b.mat == .dark && abs(b.width-0.69)<0.001 && abs(b.p0.z+31.49)<0.005 &&
    abs(b.p0.y-d-8*TowerPierGrid.pitch-0.10)<0.005 && abs(b.p0.x+22.7)<2
}
verify(pierFittings.count == 3 && pierFittings.allSatisfy { $0.p1.y > $0.p0.y && $0.p1.z < $0.p0.z },
       "Three inclined fittings above station-side eighth rail")
let pierView = world.teleports.first { $0.name == "Tower Glass Piers" }!
if let i = world.teleports.firstIndex(where: { $0.name == pierView.name }) { print("Glass piers startArea",i+1) }
walk("Tower glass piers to central aisle",from:pierView.pos,[(0.8,-25)],expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Station canopy through middle of plaza",from:V3(0.8,d,-131),[(0.8,-45)],expectY:d,area:"Entrance Plaza",worldSpace:true)
verify(world.plazaGlass.count == 3*(25+2),"Three plaza skylights with five rows and two glazed returns each")
for light in PlazaSkylight.all {
    let center = light.plan(1,1)
    let area = center.y < -49 ? "Entrance Approach" : "Entrance Plaza"
    let label = "Plaza skylight at \(light.corner)"
    verify(!world.prisms.contains { p in
        p.y1 > d-0.8 && p.y0 <= d && Poly.contains(p.pts,center)
    },label+" clear through slab")
    for start in [light.plan(-2,1),light.plan(1,-2),light.plan(6,1)] {
        walk(label+" curb from \(start)",from:V3(start.x,d,start.y),[(center.x,center.y)],
             barrier:true,expectY:d,area:area,worldSpace:true)
    }
    // At Event Plaza the tower pier starts 1.99 m beyond the corner.
    // Follow the clear strip between the glass pier and the curb.
    let a = light.plan(-2,7), b = light.plan(-2,-1), c = light.plan(7,-1)
    walk(label+" perimeter",from:V3(a.x,d,a.y),[(b.x,b.y),(c.x,c.y)],expectY:d,area:area,worldSpace:true,tolerance:0.12)
    walk(label+" return",from:nil,[(b.x,b.y),(a.x,a.y)],expectY:d,area:area,worldSpace:true,tolerance:0.12)
}
if let i = world.teleports.firstIndex(where:{$0.name == "Plaza Crossing"}) {
    print("Crossing startArea",i+1)
    walk("Crossing to tower",from:world.teleports[i].pos,[(0.8,-20)],expectY:d,area:"Entrance Plaza",worldSpace:true)
}
let plazaFaces = world.signs.filter { $0.text=="Plaza site plan" || $0.text=="Plaza directions" }
verify(plazaFaces.count==2 && plazaFaces.allSatisfy {
    abs($0.pos.x-0.8)<0.001 && abs($0.pos.z+8.31)<0.001 && $0.width==3.09 && cos($0.yaw) < -0.99
},"Plaza directory on centreline facing station")
walk("Station aisle to directory",from:V3(0.8,d,-25),[(0.8,-10)],expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Directory plinth",from:nil,[(0.8,-7.77)],barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.09)
for side:Float in [-1,1] {
    let x = 0.61+side*8.65
    walk("Directory around escalator opening \(side)",from:V3(0.8,d,-13),[(x,-9),(x,7)],
         expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.14)
}
for side:Float in [-1,1] {
    for end:Float in [-1,1] {
        let x:Float = 0.61+side*5.5
        let z:Float = end*2
        verify(world.ground(P2(x,z+end),y:d)==d && world.ground(P2(x,z-end),y:d)<1,
               "Terminal diamond cut \(side) \(end)")
        walk("Terminal diagonal guard \(side) \(end)",from:V3(x+side,d,z+end),[(x-side,z-end)],
             barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.12)
    }
}
walk("Terminal between escalators",from:V3(0.61,0,-12),[(0.61,12)],expectY:0,area:"Tower Arrival Hall",worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name == "Tower Arrival Hall"}) { print("Arrival startArea",i+1) }
walk("Directory arrow to main entrance",from:V3(0.8,d,-12),[(8,-12),(17,-9),(28,-5.75),(53,-5.75)],
     expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.13)
walk("Outer event board base",from:V3(-24,d,-60),[(-24,-55)],barrier:true,expectY:d,area:"Entrance Approach",worldSpace:true)
let outdoorBoards = world.signs.filter { $0.pitch < -0.5 && abs($0.pos.z+31.835)<0.01 }
verify(outdoorBoards.count == 4 && outdoorBoards.allSatisfy { $0.width == 3.6 && $0.height == 2.1 },
       "Four full-size tilted outdoor event panels")
for board in outdoorBoards {
    let x = board.pos.x
    walk(board.text+" base",from:V3(x,d,-36),[(x,-31)],barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true)
}
for x:Float in [-2.4,3.6] {
    walk("Plaza screen clearance \(x)",from:V3(x,d,-91),[(x,-25)],expectY:d,area:"Entrance Plaza",worldSpace:true)
}
verify(world.plazaScreens.count == 12,"Three sloping panels around each terminal well")
for side:Float in [-1,1] {
    walk("Plaza cross aisle \(side)",from:V3(0.6+side*21,d,-70.2),[(0.6-side*21,-70.2)],expectY:d,area:"Entrance Approach",worldSpace:true)
    for end:Float in [-1,1] {
        let x = 0.6+side*8.1, z = -70.2+end*6.6
        let label = "Terminal well \(side) \(end)"
        verify(!world.prisms.contains { p in
            p.y1 >= d-0.8 && p.y0 <= d && Poly.contains(p.pts,P2(x,z))
        },label+" open through plaza slab")
        walk(label+" inner guard",from:V3(0.6,d,z),[(x,z)],barrier:true,expectY:d,area:"Entrance Approach",worldSpace:true)
        walk(label+" cross aisle guard",from:V3(x,d,-70.2),[(x,z)],barrier:true,expectY:d,area:"Entrance Approach",worldSpace:true)
        walk(label+" diagonal guard",from:V3(0.6+side*15,d,-70.2+end*13),[(x,z)],barrier:true,expectY:d,area:"Entrance Approach",worldSpace:true)
    }
}
walk("Plaza along tree benches",from:V3(44,d,-75),[(44,-35)],expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Plaza planter backrest",from:V3(44,d,-69),[(49,-69)],barrier:true,expectY:d+0.45,area:"Entrance Approach",worldSpace:true)
walk("Plaza behind seats",from:V3(48.8,d,-72),[(48.8,-68),(49.45,-67),(49.45,-43),(48.7,-42)],expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Display base",from:V3(36,d,-48),[(36,-38)],barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Around display to plaza",from:V3(27,d,-60),[(27,-46),(29,-46),(29,-36),(36,-36)],expectY:d,area:"Entrance Plaza",worldSpace:true)
let southStop = world.teleports.first { $0.name == "South Halls Walkway" }!
verify(!world.prisms.contains { p in
    p.mat == .rail && abs(p.y0-d-1.05)<0.01 && Poly.contains(p.pts,P2(-107.72,100))
},"South corridor window clear above sill")
walk("South window barrier",from:V3(-105.6,d,100),[(-109,100)],barrier:true,expectY:d,area:"Connecting Corridor",worldSpace:true)
walk("South corridor window aisle return",from:V3(-105.6,d,207),[(-105.6,48),(-103.6,40)],expectY:d,area:"Connecting Corridor",worldSpace:true)
for start:Float in [66.3,110.3,154.3] {
    for dir:Float in [-1,1] {
        let x = -102.6+dir*0.665, z = start+17.5
        walk("South moving walk ride",from:V3(x,d,z),[],wait:8,expectY:d,area:"Connecting Corridor",worldSpace:true)
        verify(abs(rider.pos.z-z-dir*6)<0.1,"South moving walk direction and distance at \(z) dir \(dir)")
        walk("South moving walk entry and exit",from:V3(x,d,z-dir*21),[(x,z+dir*21)],expectY:d,area:"Connecting Corridor",worldSpace:true)
    }
    walk("South moving walk glass guard",from:V3(-105,d,start+12),[(-103,start+12)],barrier:true,expectY:d,area:"Connecting Corridor",worldSpace:true)
}
// Decorative steel is outside the collision grid. Sample the rendered
// beams at head height relative to the moving treads, including braces
// running obliquely through the opening. The skirt rails follow the grade.
let intrudingSteel = world.beams.filter { beam in
    guard beam.mat == .steel else { return false }
    let lo = simd_min(beam.p0,beam.p1), hi = simd_max(beam.p0,beam.p1)
    guard hi.x > 78.2, lo.x < 92.6, lo.y < 18, hi.y+beam.height > 13.7,
          hi.z+beam.width/2 > -22.65, lo.z-beam.width/2 < -19.15 else { return false }
    let count = max(1,Int(ceil(simd_distance(beam.p0,beam.p1)/0.05)))
    for i in 0...count {
        let p = beam.p0+(beam.p1-beam.p0)*(Float(i)/Float(count))
        guard p.x >= 78.2, p.x <= 92.6, abs(p.z+20.9) < 1.75+beam.width/2 else { continue }
        let grade:Float = 12.6+max(0,84.7-p.x)*22.55/46.4-max(0,p.x-87.9)*7/12.1
        if p.y < grade+2.1 && p.y+beam.height > grade+1.05 { return true }
    }
    return false
}
verify(intrudingSteel.isEmpty,"Entrance truss clears both upper escalator lanes")
// Sample both lanes at the roof penetration, glazed run and metal head.
for x:Float in [39.8,43.5,60,81,84.5] {
    let y:Float = 35.15-(x-38.3)*22.55/46.4
    for side:Float in [-1,1] {
        let lane = P2(x,-20.9+side*0.67)
        let edge = P2(x,-20.9+side*1.74)
        verify(world.resolve(lane,y:y) == lane,"Escalator lane clearance at \(lane)")
        verify(world.resolve(edge,y:y) == nil,"Escalator enclosure blocks side exit at \(edge)")
    }
}
walk("Beneath glazed escalator span",from:V3(62,d,-24),[(62,-17)],expectY:d,area:"Entrance Hall",worldSpace:true)
let numbered = world.elevators.filter { $0.bankNumber != nil }
verify(numbered.compactMap(\.bankNumber).sorted() == Array(1...8),"All eight conference cars")
for e in numbered where e.bankNumber! >= 6 {
    let n = e.bankNumber!, x = e.center.x, z = e.center.y
    let side:Float = n == 6 ? -1 : 1
    let aisle = side*21
    verify(abs(e.door.x-x)<0.01 && abs(e.door.y-z+side*1.4)<0.01,"EV \(n) faces its cross lobby")
    walk("EV \(n) pier entrance",from:V3(-13,d,side*22.4),[(-18,side*22.4),(-18,aisle),(x,aisle)],expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.13)
    walk("EV \(n) deck to 6F",from:nil,[(x,z)],wait:7.5,expectY:35.15,area:"6F",worldSpace:true,tolerance:0.13)
    walk("EV \(n) to west corridor",from:nil,[(x,aisle),(-27.25,aisle)],expectY:35.15,area:"6F",worldSpace:true,tolerance:0.13)
    for (label,height) in [("7F",Float(43.55)),("8F",Float(52.6))] {
        walk("EV \(n) ride to \(label)",from:nil,[(x,aisle),(x,z)],wait:3.2,expectY:height,area:label,worldSpace:true,tolerance:0.13)
        walk("EV \(n) \(label) corridor exit",from:nil,[(x,aisle),(-27.25,aisle)],expectY:height,area:label,worldSpace:true,tolerance:0.13)
    }
}
let bank = numbered.filter { $0.bankNumber! <= 5 }
verify(bank.compactMap(\.bankNumber) == [1,2,3,4,5],"Five numbered foyer cars")
for e in bank {
    let z = e.center.y
    let n = e.bankNumber!
    walk("EV \(n) from terminal to reception lobby",from:V3(35.5,0.24,-37),[(35.5,-24),(35.5,z),(29,z)],expectY:0,area:"Reception Entrance",worldSpace:true,tolerance:0.14)
    walk("EV \(n) from 1F to deck",from:nil,[(23.2,z)],wait:4,expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.14)
    walk("EV \(n) leave through glazed pier",from:nil,[(29,z),(29,22.4*(z<0 ? -1 : 1)),(34,22.4*(z<0 ? -1 : 1))],expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.14)
    if n==1 || n==4 {
        walk("EV \(n) return to foyer",from:nil,[(29,22.4*(z<0 ? -1 : 1)),(29,z),(23.2,z)],wait:4,expectY:0,area:"Reception Entrance",worldSpace:true,tolerance:0.14)
        walk("EV \(n) lobby to Reception Hall foyer",from:nil,[(35.5,z),(35.5,-12),(52,-12)],expectY:0,area:"Reception Foyer",worldSpace:true,tolerance:0.14)
    }
}
verify(world.terminalBuses.count == 2,"Airport and shuttle bus wheel sets")
walk("Stand 6 shuttle body",from:V3(-84,0,-60.7),[(-78,-60.7)],barrier:true,expectY:0,area:"Central Terminal",worldSpace:true)
walk("Stand 6 to driveway",from:V3(-82,0,-70),[(-82,-46.8),(-105,-46.8)],expectY:0,area:"Waterfront Walk",worldSpace:true)
walk("Terminal exit lane",from:V3(-82,0,-43.2),[(-105,-43.2)],expectY:0,area:"Waterfront Walk",worldSpace:true)
let terminal = world.teleports.first { $0.name == "Central Terminal" }!
verify(world.area(at:terminal.pos)?.name == terminal.name,"Central Terminal destination and map agree")
walk("Tower down escalator to terminal",from:V3(3.74,d,7),[(3.74,4.7),(3.74,-9),(0.6,-12),(0.6,-40)],expectY:0.24,area:terminal.name,worldSpace:true)
walk("Terminal stands 2 and 1",from:terminal.pos,[(0.6,-59.5),(-1.14,-59.5),(0.6,-63.5),(0.6,-90.1),(-1.1,-90.1)],expectY:0.24,area:terminal.name,worldSpace:true)
walk("Terminal crossing to stands 5 and 6",from:terminal.pos,[(0.6,-38.5),(-46.1,-38.5),(-46.1,-56.3),(-60,-56.3),(-74.6,-56.3),(-74.6,-60.7)],expectY:0.24,area:terminal.name,worldSpace:true)
walk("Terminal island to stands 8, 3 and 4",from:nil,[(-74.6,-97.2),(-45,-97.2),(-45,-92.6),(-45,-81.9)],expectY:0.24,area:terminal.name,worldSpace:true)
walk("Terminal outer crossing",from:nil,[(-46.1,-98.5),(-46.1,-114.92)],expectY:0.24,area:terminal.name,worldSpace:true)
walk("Crossing to terminal lift",from:nil,[(-42.84,-114.92),(-42.84,-117.8),(-46.1,-117.8)],wait:5,expectY:d,area:"Terminal Lift",worldSpace:true,tolerance:0.22)
verify(world.resolve(P2(-44.6,-117.8),y:0.24) == nil,"Terminal lower lift door closed while car upstairs")
walk("Terminal lift to entrance approach",from:nil,[(-42.84,-117.8),(-42.84,-108)],expectY:d,area:"Entrance Approach",worldSpace:true,tolerance:0.22)
walk("Entrance approach down to terminal",from:nil,[(-42.84,-117.8),(-46.1,-117.8)],wait:5,expectY:0.24,area:"Terminal Lift",worldSpace:true,tolerance:0.22)
verify(world.resolve(P2(-44.6,-117.8),y:d) == nil,"Terminal upper lift door closed while car downstairs")
walk("Lift to stand 3 via crossing",from:nil,[(-42.84,-117.8),(-42.84,-114.92),(-46.1,-114.92),(-46.1,-92.6)],expectY:0.24,area:terminal.name,worldSpace:true,tolerance:0.22)
walk("Stand 3 to stair landing",from:nil,[(-50,-92.6),(-50,-84.55),(-62.95,-84.55)],expectY:2.76,area:terminal.name,worldSpace:true,tolerance:0.18)
walk("Landing to Event Plaza",from:nil,[(-62.95,-82.45),(-56.98,-76.48),(-56.98,-71)],expectY:d,area:"Event Plaza",worldSpace:true,tolerance:0.18)
walk("Event Plaza down to terminal island",from:nil,[(-56.98,-76.48),(-62.95,-82.45),(-62.95,-84.55),(-51,-84.55)],expectY:0.24,area:terminal.name,worldSpace:true,tolerance:0.18)
walk("Terminal bus collision",from:V3(-1,0.24,-61.5),[(-6,-61.5)],barrier:true,expectY:0.24,area:terminal.name,worldSpace:true)
let lobby = world.teleports.first { $0.name == "Tower Arrival Hall" }!
verify(world.area(at:lobby.pos)?.name == lobby.name,"Tower arrival destination matches 1F map")
walk("Terminal to tower arrival hall",from:terminal.pos,[(0.6,-23),(0.6,-10.1)],expectY:0,area:lobby.name,worldSpace:true)
walk("Terminal to plaza escalator",from:nil,[(-2.52,-10.1),(-2.52,-5)],wait:22,expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Along curved office frontage and back to tower",from:lobby.pos,[(-11.3,-26),(-11.3,22),(0.6,22)],expectY:0,area:lobby.name,worldSpace:true)
walk("Office facade collision",from:V3(-11,0,0),[(-21,0)],barrier:true,expectY:0,area:"-",worldSpace:true)
walk("Covered office passage to terminal crossing",from:V3(-83,0,-21),[(-32,-21),(-32,-16.95),(-29.22,-16.95),(-29.22,-33),(-46.1,-38.5)],expectY:0.24,area:terminal.name,worldSpace:true,tolerance:0.23)
for z:Float in [-40.2,-53.65,-67.55,-72.85,-86.6,-100.1] {
    verify(world.resolve(P2(3.24,z),y:0.24) == nil,"Terminal grid support at \(z)")
}
let ariake = world.teleports.first { $0.name == "Ariake Terminal" }!
if let i = world.teleports.firstIndex(where:{$0.name==ariake.name}) { print("Ariake startArea",i+1) }
verify(world.area(at:ariake.pos)?.floorLabel=="3F","Ariake local 3F level")
for z:Float in [-69,-67.5,-66] {
    walk("Water bus bridge outbound "+String(z),from:V3(-89,d,z),[(-132,z)],expectY:d,area:"Ariake Terminal",worldSpace:true)
    walk("Water bus bridge return "+String(z),from:nil,[(-90,z)],expectY:d,area:"Event Plaza",worldSpace:true)
}
walk("Ariake lift to lounge",from:ariake.pos,[(-133,-71.5),(-138.5,-71.5)],wait:2,expectY:d/2,area:"Ariake Lounge",worldSpace:true,tolerance:0.12)
walk("Lounge to outside deck",from:nil,[(-133,-71.5),(-133,-83),(-144,-83)],expectY:d/2,area:"Ariake Lounge",worldSpace:true,tolerance:0.13)
walk("Lounge return to quay",from:nil,[(-133,-83),(-133,-71.5),(-138.5,-71.5)],wait:2,expectY:0,area:"Ariake Quay",worldSpace:true,tolerance:0.13)
walk("Quay to pontoon",from:V3(-138.5,0,-71.5),[(-136.3,-71.5),(-136.3,-68),(-139,-68),(-139,-41.5),(-199,-41.5)],expectY:0,area:"Ariake Pier",worldSpace:true,tolerance:0.13)
walk("Pontoon edge",from:nil,[(-199,-47)],barrier:true,expectY:0,area:"Ariake Pier",worldSpace:true)
walk("Pontoon to north steps",from:V3(-199,0,-41.5),[(-142,-41.5),(-142,-107),(-147.42,-107),(-147.42,-96.7)],expectY:d/2,area:"Ariake Lounge",worldSpace:true,tolerance:0.14)
walk("Ariake roof deck stairs",from:nil,[(-147.42,-84.83),(-132,-84.83),(-132,-67.5)],expectY:d,area:"Ariake Terminal",worldSpace:true,tolerance:0.14)
walk("Ariake stairs return",from:ariake.pos,[(-132,-84.83),(-147.42,-84.83),(-147.42,-107)],expectY:0,area:"Ariake Quay",worldSpace:true,tolerance:0.14)
if let index = world.teleports.firstIndex(where:{$0.name == "Garden Directory"}) {
    print("Media tower startArea",index+1)
    walk("Media tower viewpoint to cross path",from:world.teleports[index].pos,[(-94,-129.44),(-86,-129.76)],
         expectY:0,area:"Station Garden",worldSpace:true,tolerance:0.18)
}
do {
    let center = P2(-86,-113)
    let panels = world.signs.filter { $0.text.hasPrefix("Media bay ") }
    let whole = world.signs.filter { $0.text == "Media exhibition" }
    verify(whole.count == 2 && whole.allSatisfy { $0.width == 8.65 && $0.height == 5.1 },"Media tower full sheets")
    verify(panels.count == 6 && panels.allSatisfy { $0.width == 4.25 && $0.height == 1.55 } &&
           Set(panels.map { Int(($0.pos.y*100).rounded()) }).count == 3,"Media tower two columns of three sheets")
    let pads = world.prisms.filter { p in
        p.mat == .bridgePier && abs(p.y0-0.14)<0.001 && abs(p.y1-0.87)<0.001 &&
        simd_distance(p.pts.reduce(P2.zero,+)/4,center)<4
    }
    verify(pads.count == 4,"Four tapered media tower supports")
    let posts = world.beams.filter { b in
        b.mat == .portalRod && abs(b.p0.y-1.77)<0.001 && abs(b.p1.y-10.96)<0.001 &&
        simd_distance(P2(b.p0.x,b.p0.z),center)<7
    }
    verify(posts.count == 48 && posts.allSatisfy { abs($0.p1.y-$0.p0.y+$0.width-9.25)<0.001 },
           "Media tower 9.25 m frame above footings")
}
walk("Garden directory base",from:V3(-86,0,-123),[(-86,-113)],barrier:true,expectY:0,area:"Station Garden",worldSpace:true)
verify(world.ground(P2(-70,-47),y:d)<1,"Event Plaza opens onto terminal lane")
for (side,x,z) in [("north",-70,-55),("south",-70,-39),("east",-61,-47),("west",-79,-47)] {
    walk("Court rail "+side,from:V3(Float(x),d,Float(z)),[(-70,-47)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true)
}
walk("Plaza court circuit",from:V3(-80,d,-57),[(-60,-57),(-60,-37),(-80,-37),(-80,-57)],expectY:d,area:"Event Plaza",worldSpace:true)
walk("Lane under court",from:V3(-82,0,-47),[(-56,-47)],expectY:0,area:"Central Terminal",worldSpace:true)
walk("Bridge to station aisle",from:V3(-113,d,-67.5),[(-44,-67.5)],expectY:d,area:"Entrance Approach",worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="Event Plaza Court"}) { print("Court startArea",i+1) }
let overlook = world.teleports.first { $0.name == "Terminal Overlook" }!
if let i = world.teleports.firstIndex(where:{$0.name == overlook.name}) { print("Overlook startArea",i+1) }
walk("Overlook to shutter apron",from:overlook.pos,[(-92,-28),(-79,-28)],expectY:d,area:"Event Plaza",worldSpace:true)
walk("Overlook glass rail",from:overlook.pos,[(-99,-62)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true)
for x:Float in [-86.62,-81.33] {
    walk("Service shutter "+String(x),from:V3(x,d,-29),[(x,-23)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true)
}
verify(world.resolve(P2(-92,-21),y:0)==nil && world.resolve(P2(-92,-21),y:d)==nil,"Waterfront core enclosed on both floors")
let eventStop = world.teleports.first { $0.name == "Event Plaza" }!
verify(world.area(at:eventStop.pos)?.name == eventStop.name,"Event Plaza destination and map agree")
let eventColumns = world.solids.filter { s in
    let c = (s.lo+s.hi)/2
    return abs(abs(c.y)-11.7)<0.01 && c.x < -32 && c.x > -89 && abs(s.y1-15)<0.01 && abs(s.y0-d)<0.01
}
verify(eventColumns.count == 14,"Event Plaza seven column pairs")
let inclinedWeb = world.beams.filter { b in
    let a = simd_min(b.p0,b.p1), c = simd_max(b.p0,b.p1)
    return b.mat == .steel && a.x > -89 && c.x < -50 && abs(c.x-a.x-4.7)<0.01 &&
        abs(a.z+17.6)<0.01 && abs(c.z+11.7)<0.01 && abs(a.y-15)<0.01 && abs(c.y-20.45)<0.01
}
verify(inclinedWeb.count == 8,"Four inclined truss bays above the north eave")
verify(world.eventSkylights.count == 16 && world.eventSkylights.allSatisfy { a,b,c in
    min(a.y,b.y)>d+4.65 && c.y>max(a.y,b.y) && c.z < -18 && c.z > -25
}, "Four pyramidal rooflights on the service roof")
walk("Under the dining board",from:V3(-44,d,-37),[(-44,-14.5),(-59,-14.5)],expectY:d,area:"Event Plaza",worldSpace:true,tolerance:0.14)
walk("Event Plaza stair enclosure",from:V3(-49,d,-30),[(-49,-19)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true)
walk("Apron in front of service bays",from:V3(-86,d,-29),[(-49,-29)],expectY:d,area:"Event Plaza",worldSpace:true)
walk("Under glass hood",from:V3(-55,d,-30),[(-55,-26.05)],expectY:d,area:"Event Plaza",worldSpace:true,tolerance:0.1)
walk("Hood post",from:V3(-56.95,d,-29),[(-56.95,-26.2)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true,tolerance:0.09)
let eventNorth = world.teleports.first { $0.name == "Event Plaza North" }!
if let i = world.teleports.firstIndex(where:{$0.name==eventNorth.name}) { print("Plaza north startArea",i+1) }
walk("North plaza to store entrance",from:eventNorth.pos,[(-57,-32),(-76.3,-32),(-76.3,-14.5),(-64.8,-14.5),(-64.8,-20)],expectY:d,area:"Open Mart",worldSpace:true,tolerance:0.12)
let cafeSeats = world.prisms.filter { part in
    guard part.mat == .velour, let a = part.pts.first,
          (-88 ... -51).contains(a.x), (12...25).contains(a.y) else { return false }
    return abs(part.y0-d-0.43)<0.001 || abs(part.y0-d-0.68)<0.001
}
verify(cafeSeats.count == 101,"Event Plaza café seats including counter \(cafeSeats.count)")
for x:Float in [-83.8,-74.4,-65] {
    walk("Coffee entrance \(x)",from:V3(x,d,6),[(x,20.24)],expectY:d,area:"Plaza Coffee",worldSpace:true,tolerance:0.15)
    walk("Coffee return \(x)",from:nil,[(x,6)],expectY:d,area:"Event Plaza",worldSpace:true)
}
walk("Café service from shop",from:V3(-64.8,d,-18.5),[(-64.8,-10),(-65,15),(-65,21.42)],expectY:d,area:"Plaza Coffee",worldSpace:true,tolerance:0.13)
walk("Café counter collision",from:nil,[(-65,23)],barrier:true,expectY:d,area:"Plaza Coffee",worldSpace:true)
walk("Café cross aisle",from:V3(-65,d,20.24),[(-83.8,20.24),(-83.8,24)],expectY:d,area:"Plaza Coffee",worldSpace:true,tolerance:0.11)
walk("Café seating collision",from:V3(-74.4,d,18.75),[(-72.05,18.75)],barrier:true,expectY:d,area:"Plaza Coffee",worldSpace:true)
walk("Café covered aisle",from:V3(-53,d,14.52),[(-87.9,14.52)],expectY:d,area:"Event Plaza",worldSpace:true,tolerance:0.12)
walk("Event Plaza to South corridor",from:eventStop.pos,[(-93,0),(-102,0),(-103.6,13),(-103.6,41)],expectY:d,area:"Connecting Corridor",worldSpace:true)
let cornerPlants = world.terracePlants.filter { $0.x < -98 }
verify(cornerPlants.count == 15 && cornerPlants.allSatisfy {
    (-105.62 ... -98.4).contains($0.x) && abs($0.z+11.96)<0.02 && abs($0.y-d-0.77)<0.02
}, "Terrace return planter stays within curb")
let stairPlants = world.terracePlants.filter { $0.x >= -98 }
verify(!stairPlants.isEmpty && stairPlants.allSatisfy { p in
    p.x < -91.5 && p.x > -98 && abs(p.z) > 6.9 && abs(p.z) < 17.65
}, "Terrace greenery clear of central opening")
verify(world.terraceRoof.count == 22,"Terrace canopy panels")
let terrace = world.areas.first { $0.name == "Waterfront Terrace" }!
verify(Poly.contains(terrace.pts,P2(-110.9,13.5)) && !Poly.contains(terrace.pts,P2(-107,-12)),"Tapered waterfront edge")
walk("Terrace across landing",from:V3(-84,d,0),[(-105,0)],expectY:d,area:"Waterfront Terrace",worldSpace:true)
walk("Terrace sloping railing",from:nil,[(-112,0)],barrier:true,expectY:d,area:"Waterfront Terrace",worldSpace:true)
for s:Float in [-1,1] {
    walk("Terrace planting \(s)",from:V3(-93,d,0),[(-93,9*s)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true)
    walk("Terrace center opening \(s)",from:V3(-89.5,d,5.3*s),[(-101,5.3*s)],expectY:d,area:"Waterfront Terrace",worldSpace:true,tolerance:0.15)
    let x = -103.6+s*1.7
    walk("Terrace paired doors \(s)",from:V3(x,d,22),[(x,37)],expectY:d,area:"Connecting Corridor",worldSpace:true)
    walk("Terrace return \(s)",from:nil,[(x,18)],expectY:d,area:"Waterfront Terrace",worldSpace:true)
}
// The old -68 m line crosses the rear wall of the shop on the 2F plan.
walk("Event Plaza shop rear",from:V3(-68,d,-40),[(-68,-20)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true)
// Sample the walking line every 25 cm including the turns outside the gates.
let stationRoofs = world.prisms.filter {
    ($0.mat == .canopy || $0.mat == .truss) && $0.y0 > d+3.2 && $0.y0 < d+3.45
}
verify((0...204).allSatisfy { i in
    let p = P2(-95+Float(i)*0.25,-67.5)
    return stationRoofs.contains { Poly.contains($0.pts,p) || Poly.edgeDistance($0.pts,p)<0.01 }
}, "Covered water bus link meets station aisle")
let stationLine = [P2(-146,-175),P2(-123.5,-175),P2(-123.5,-152.5),P2(-97.6,-152.5),
                   P2(-46.8,-99.5),P2(-44,-99.5),P2(-44,-31)]
for (a,b) in zip(stationLine,stationLine.dropFirst()) {
    let steps = Int(ceil(simd_distance(a,b)*4))
    let covered = (0...steps).allSatisfy { i in
        let p = a+(b-a)*(Float(i)/Float(steps))
        return stationRoofs.contains { Poly.contains($0.pts,p) }
    }
    verify(covered,"Station canopy coverage from \(a) to \(b)")
}
walk("Station canopy to plaza",from:V3(-145,d,-175),[(-123.5,-175),(-123.5,-152.5),(-97.6,-152.5),(-46.8,-99.5),(-44,-99.5),(-44,-40)],expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.15)
walk("Canopy return to bridge",from:V3(-44,d,-84),[(-44,-114.5),(-7.9,-114.5),(-7.9,-135)],expectY:d,area:"Bridge Approach",worldSpace:true,tolerance:0.15)
walk("Station shelter to waterfront",from:V3(-44,d,-105),[(-44,0),(-91,0)],expectY:d,area:"Event Plaza",worldSpace:true)
walk("Shop entrance from plaza",from:V3(-55.4,d,-8),[(-55.4,-23.8)],expectY:d,area:"Open Mart",worldSpace:true)
walk("Shop return through other door",from:nil,[(-55.4,-23.93),(-64.8,-23.93),(-64.8,-8)],expectY:d,area:"Event Plaza",worldSpace:true,tolerance:0.13)
walk("Event Plaza canopy",from:V3(-76.3,d,-38.8),[(-76.3,15)],expectY:d,area:"Event Plaza",worldSpace:true)
let plaza = world.teleports[2].pos
walk("Go menu plaza to skylight perimeter", from: plaza, [(plaza.x, -90), (20.5, -90), (20.5, -53), (23.4, -48)], expectY: d, area: "Entrance Plaza")
for n in 101...104 {
    let room = world.areas.first { $0.name == "Conference Room \(n)" }!
    let seats = world.prisms.filter { p in
        p.mat == .seat && abs(p.y0 - 0.414) < 0.001 && Poly.contains(room.pts,p.pts.reduce(.zero,+)/4)
    }
    let target = [120,100,18,24][n-101]
    verify(seats.count == target, "1F room \(n) seating \(seats.count) of \(target)")
    let size: Float = [16.4*9.6,16.4*9.6,7*4.7,8.7*5.5][n-101]
    verify(abs(Poly.area(room.pts)-size) < 0.02, "1F room \(n) plan dimensions")
}
for side: Float in [-1,1] {
    let room = side < 0 ? "102" : "101"
    let front = 78+side*1.9, back = 78+side*14.75
    walk("foyer to front of \(room)", from: V3(front,0,-9), [(front,1.2)], expectY:0,area:room)
    walk("rear door of \(room) to screen", from: V3(back,0,-9), [(back,-3.34),(front,-3.94),(front,0.4)], expectY:0,area:room)
}
walk("101 through pantry to 102", from: V3(79.38,0,1), [(79.38,6.73),(76.13,6.23),(76.62,2)], expectY:0,area:"102")
walk("1F foyer to cloakroom", from: V3(50.64,0,-8), [(50.64,-1.44)], expectY:0,area:"1F Cloakroom")
walk("foyer via vestibule into 103", from: V3(49,0,-8), [(49,2.42),(51.32,2),(51.45,0.42),(54.7,0.85)], expectY:0,area:"103")
walk("foyer via vestibule into 104", from: V3(49,0,-8), [(49,2.42),(51.96,2),(51.39,5.95)], expectY:0,area:"104")
func lobbyWalk(_ name: String, _ path: [P2], _ destination: String) {
    let route = path.map { $0 + P2(8.2,-3.4) }
    walk(name, from: V3(route[0].x,35.15,route[0].y), route.dropFirst().map { ($0.x,$0.y) },
         expectY: 35.15, area: destination)
}
lobbyWalk("6F lobby window aisle", [P2(-25,16),P2(-25,-13.8)], "6F Lobby")
lobbyWalk("6F lobby inner aisle", [P2(-18.96,-15.5),P2(-18.96,13.8)], "6F Lobby")
lobbyWalk("6F lobby to 610", [P2(-24,0),P2(-24,16.54),P2(-5.6,16.54),P2(-6,20.78)], "610")
lobbyWalk("6F lift approach to counter", [P2(29.33,22.4),P2(29.33,15.3)], "Conference Support Center")
lobbyWalk("6F support counter side gate", [P2(27.43,16),P2(27.43,13.23)], "Conference Support Center")
lobbyWalk("6F organizer 621", [P2(29.18,16.14),P2(32.56,16.14),P2(32.18,25.3)], "Organizer Office 621")
lobbyWalk("6F lobby to organizer 623", [P2(-25,10),P2(-25,16.45),P2(-29.17,16.45),P2(-29,29.5),P2(-31.74,29.03)], "Organizer Office 623")
for side: Float in [-1,1] {
    lobbyWalk("6F service corridor", [P2(-16.6,16.31*side),P2(-16.6,side*1.65)], "6F Restrooms")
}
func sixthWalk(_ n: Int, _ start: P2, _ end: P2) {
    walk("6F doorway \(n)", from: V3(start.x + 8.2, 35.15, start.y - 3.4),
         [(end.x + 8.2, end.y - 3.4)], expectY: 35.15, area: "Room \(n)")
}
for (n, x) in [(601,Float(7.5)), (602,4.28), (603,-4.28), (604,-7.5), (609,6), (610,-6)] {
    let side: Float = n >= 609 ? 1 : -1
    if [603, 604, 610].contains(n) {
        // Follow the aisle across the chair backs, then turn toward the screen.
        let front: Float = n == 603 ? -1.41 : -12.7
        let z = side * 20.27
        walk("6F doorway and teaching area \(n)", from: V3(x + 8.2, 35.15, side * 16.5 - 3.4),
             [(x + 8.2, z - 3.4 + side * 0.54), (front + 8.2, z - 3.4), (front + 8.2, side * 24 - 3.4)],
             expectY: 35.15, area: "Room \(n)")
    } else {
        sixthWalk(n, P2(x, side * 16.5), P2(x, side * 21.15))
    }
}
for (n, x, z) in [(601,Float(7.1),Float(-23.7)), (602,3.86,-23.7), (609,6.36,23.7)] {
    let s: Float = z > 0 ? 1 : -1
    let screen: Float = n == 602 ? 1.2 : 13
    walk("6F theatre aisle to screen \(n)", from: V3(x + 8.2, 35.15, s * 16.5 - 3.4),
         [(x + 8.2, z - 3.4 + s * 0.55), (screen + 8.2, z - 3.4)], expectY: 35.15, area: "Room \(n)")
}
for n in 605...608 {
    let side: Float = n < 607 ? -1 : 1
    for dx: Float in [1.38, 12.14] {
        let x = n % 2 == 1 ? dx : -dx
        sixthWalk(n, P2(x, side * 16.5), P2(x, side * 12.06))
    }
}
for n in 601...610 {
    let room = world.areas.first { $0.level == 3 && $0.name.hasSuffix(String(n)) }!
    let seatCount = world.prisms.filter { p in
        p.mat == .seat && abs(p.y0 - 35.55) < 0.001 && Poly.contains(room.pts, p.pts.reduce(.zero, +) / 4)
    }.count
    let target = [40,20,18,36,126,60,144,108,100,72][n - 601]
    verify(seatCount == target, "6F room \(n) seats \(seatCount) of \(target)")
    let size: Float = [8.34*7.9,5.82*7.9,5.82*7.9,8.34*7.9,13.55*13.28,13.55*13.28,13.55*13.28,13.55*13.28,14.35*7.9,14.35*7.9][n-601]
    verify(abs(Poly.area(room.pts) - size) < 0.02, "6F room \(n) clear dimensions")
}
func seventhWalk(_ label: String, _ points: [P2], _ destination: String) {
    let translated = points.map { $0 + P2(8.2, -3.4) }
    walk(label, from: V3(translated[0].x, 43.55, translated[0].y),
         translated.dropFirst().map { ($0.x, $0.y) }, expectY: 43.55, area: destination)
}
for n in 1...12 {
    let center = (n <= 6 ? Float(27.3) : -13.05) - Float((n - 1) % 6) * 2.85
    let z = center + (n % 2 == 1 ? -0.72 : 0.72)
    seventhWalk("7F speaker entry \(n)", [P2(-28.05, z), P2(-29.56, z), P2(-30.72, center)], "Speaker Room 7-\(n)")
}
for side: Float in [-1, 1] {
    seventhWalk("7F speaker corridor", [P2(-28.05, 0), P2(-28.05, 29.3 * side)], "7F")
    let number = side < 0 ? 721 : 722
    seventhWalk("7F office \(number)", [P2(20.42, side * 28.16), P2(20.42, side * 30.67)], "Organizer Office \(number)")
}
seventhWalk("7F cloakroom gate", [P2(36, -18.48), P2(33.8, -18.48), P2(30.62, -18.48), P2(30.62, -21)], "Cloakroom")
seventhWalk("7F to 701", [P2(36.53, -27.6), P2(36.53, -31.2)], "Conference Room 701")
seventhWalk("7F to 702", [P2(23, -28.16), P2(23, -31.2)], "Conference Room 702")
seventhWalk("7F to 703 front", [P2(23, 28.16), P2(23, 31.2)], "Conference Room 703")
seventhWalk("7F to 703 rear", [P2(36.86, 27.6), P2(36.86, 31.2)], "Conference Room 703")
for a in world.areas where a.level == 4 {
    if a.name.hasPrefix("Speaker Room") || a.name.hasPrefix("Organizer Office") {
        let expected: Float = a.name.hasPrefix("Speaker") ? 2.85 * 8.8 : 3.85 * 5.35
        verify(abs(Poly.area(a.pts) - expected) < 0.005, "\(a.name) plan dimensions")
    }
    if ["Conference Room 701", "Conference Room 702", "Conference Room 703"].contains(a.name) {
        let tops = world.prisms.filter { p in
            p.mat == .canopy && abs(p.y1 - 44.25) < 0.001 && abs(Poly.area(p.pts) - 0.81) < 0.005 &&
                Poly.contains(a.pts, p.pts.reduce(.zero, +) / 4)
        }
        verify(tops.count == (a.name.hasSuffix("703") ? 33 : 15), "\(a.name) classroom tables")
    }
}
seventhWalk("703 full seating aisle", [P2(36.82, 31.93), P2(23.82, 31.93)], "Conference Room 703")
seventhWalk("Lift lobby past cloakroom into 701", [P2(28.6, -22.4), P2(28.6, -28.22), P2(36.53, -28.22), P2(36.53, -31.2)], "Conference Room 701")
func eighthWalk(_ name: String, _ path: [P2], _ room: String) {
    let route = path.map { $0 + P2(8.2, -3.4) }
    walk(name, from: V3(route[0].x, 52.6, route[0].y), route.dropFirst().map { ($0.x, $0.y) }, expectY: 52.6, area: room)
}
eighthWalk("801 north door", [P2(-4.45, 19), P2(-4.45, 21.5)], "801")
eighthWalk("801 west door", [P2(-7, 26.04), P2(-4.04, 26.04)], "801")
for x: Float in [-3.45, 3.45] {
    eighthWalk("802 double doors", [P2(x, 28.4), P2(x, 30.96)], "802")
}
eighthWalk("803 boardroom", [P2(6.9, 28.49), P2(-8.32, 28.49), P2(-7.95, 31.52)], "803")
eighthWalk("804 from west lifts", [P2(-29, 22), P2(-29, -2.23), P2(-32.8, -1.82)], "804")
eighthWalk("805 reception vestibule", [P2(-29, 22), P2(-29, 6.6), P2(-35.62, 6.6), P2(-35.2, 4.38), P2(-31.38, 4.8), P2(-31.38, 2.27)], "805")
for n in 801...805 {
    let room = world.areas.first { $0.level == 5 && $0.name.hasSuffix(String(n)) }!
    let count = world.prisms.filter { p in
        p.mat == .canopy && abs(p.y1 - 53.3) < 0.001 && abs(Poly.area(p.pts) - 0.81) < 0.005 &&
            Poly.contains(room.pts, p.pts.reduce(.zero, +) / 4)
    }.count
    if n <= 802 { verify(count == (n == 801 ? 12 : 18), "8F tables in room \(n)") }
    let target: Float = [75, 100, 35, 55, 52.8][n - 801]
    verify(abs(Poly.area(room.pts) / target - 1) < 0.1, "8F room \(n) footprint")
    if n == 803 || n == 804 {
        let chairs = world.prisms.filter { p in
            abs(p.y1 - 53.12) < 0.001 && abs(Poly.area(p.pts) - 0.3721) < 0.005 &&
                Poly.contains(room.pts, p.pts.reduce(.zero, +) / 4)
        }
        verify(chairs.count == 10, "8F room \(n) fixed chairs")
    }
}
eighthWalk("802 rear aisle", [P2(-4.48, 31.04), P2(-4.48, 38.56)], "802")
eighthWalk("805 service entry", [P2(-29, 6.88), P2(-31.83, 6.88), P2(-31.37, 9.62)], "805 Vestibule")
let auditorium = world.teleports.first { $0.name == "International Conference Room 7F" }!
var conferenceVisitor = Player()
conferenceVisitor.apply(auditorium)
var forwardToStage = MoveInput()
forwardToStage.forward = 1
for _ in 0..<360 { conferenceVisitor.step(forwardToStage, dt: 1.0 / 60, world: world) }
verify(conferenceVisitor.pos.x < 0 && abs(conferenceVisitor.pos.z - 3.8) < 0.1 &&
       world.area(at: conferenceVisitor.pos)?.name == "International Conference Room", "Go to 7F and walk down aisle with W")
let chairs = world.auditoriumSeats
verify(chairs.count == 1000 && chairs.filter(\.movable).count == 8, "Conference room 992 fixed and eight movable chairs")
verify(chairs.filter { $0.rear.y == 0 }.count == 708, "Conference room centre and flanks A–X")
let separated = chairs.indices.allSatisfy { i in
    chairs[(i+1)...].allSatisfy { simd_distance_squared(chairs[i].origin, $0.origin) >= 0.52 * 0.52 }
}
verify(separated && chairs.allSatisfy { world.area(at: $0.origin)?.name == "International Conference Room" },
       "All seat centres separated and inside auditorium")
for side: Float in [-1, 1] {
    let a = V3(16.9, 43.55, side * 16.4)
    walk("Conference diagonal entrance \(side)", from: a + V3(8.2, 0, -3.4),
         [(21.1, side * 12.4 - 3.4)], expectY: 43.55, area: "International")
}
let stage = world.prisms.first { $0.mat == .stageMaple && $0.pts.count == 6 }!
let stageX = stage.pts.map(\.x), stageZ = stage.pts.map(\.y)
verify(abs(stageX.max()! - stageX.min()! - 6.8) < 0.001 && abs(stageZ.max()! - stageZ.min()! - 20.5) < 0.001,
       "Conference stage 20.5 by 6.8 m")
func auditoriumWalk(_ label: String, _ start: V3, _ path: [(Float, Float)], _ height: Float) {
    // Original test coordinates precede the tower's site registration.
    walk(label, from: start + V3(8.2, 0, -3.4), path.map { ($0.0 + 8.2, $0.1 - 3.4) },
         wait: 0.5, expectY: height, area: "International")
}
for z: Float in [-3.8, 3.8] {
    auditoriumWalk("Auditorium rear to front \(z)", V3(14.4, 44.83, z), [(-9.7, z)], 43.55)
    auditoriumWalk("Auditorium front to rear \(z)", V3(-9.7, 43.55, z), [(14.5, z)], 44.83)
}
auditoriumWalk("Auditorium cross aisle", V3(-1.26, 43.55, -10), [(-1.26, 10)], 43.55)
auditoriumWalk("Auditorium rear stairs", V3(17.62, 43.55, 3.8), [(13, 3.8)], 44.67)
auditoriumWalk("Conference stage steps", V3(-11.52, 43.55, 9.48), [(-13.3, 7.7), (-14, 0)], 44.3)
if let lot = world.areas.first(where: { $0.name == EastLot.name }) {
    let bays = world.parkingBays
    verify(bays.count > 1850 && bays.count <= 1932,"East outdoor marked spaces \(bays.count)")
    verify(bays.allSatisfy { bay in
        EastLot.strip(bay.u-2.5,bay.v-1.25,5,2.5).allSatisfy { Poly.contains(lot.pts,$0) }
    },"All East spaces fit inside the quay and access lanes")
    let parked = bays.filter { $0.car != nil }
    verify(!parked.isEmpty && parked.allSatisfy { world.resolve($0.center,y:0) == nil },"East lot parked vehicle collisions \(parked.count)")
    func lotWalk(_ name:String,_ start:P2,_ end:P2,barrier:Bool = false) {
        let a = EastLot.point(start.x,start.y), b = EastLot.point(end.x,end.y)
        walk("East parking "+name,from:V3(a.x,0,a.y),[(b.x,b.y)],barrier:barrier,expectY:0,area:EastLot.name,worldSpace:true,tolerance:0.16)
    }
    lotWalk("from service road to quay",P2(6,-2),P2(146,-2))
    lotWalk("inland aisle",P2(34,-329),P2(34,126))
    lotWalk("quay side aisle",P2(136,-187),P2(136,35))
    lotWalk("north cross aisle",P2(28,-195),P2(141,-195))
    lotWalk("south cross aisle",P2(30,25),P2(142,25))
    let entry = EastLot.point(34,-2)
    let path = [EastLot.point(4.6,-2),EastLot.point(4.6,15.5),EastLot.point(-4,15.5)]
    walk("East parking crossing to Link Space",from:V3(entry.x,0,entry.y),path.map { ($0.x,$0.y) },expectY:0,area:"Link Space",worldSpace:true,tolerance:0.15)
    lotWalk("quay rail",P2(145,-2),P2(151,-2),barrier:true)
} else { verify(false,"East outdoor parking map outline") }
let annexStops = world.teleports.filter { ["East Hall 7", "East Hall 8"].contains($0.name) }
verify(annexStops.count == 2, "East annex Go destinations")
for (i, dest) in annexStops.enumerated() {
    let hall = "East \(7 + i)"
    var visitor = Player()
    visitor.apply(dest)
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<120 { visitor.step(input, dt: 1.0 / 60, world: world) }
    verify(simd_distance(dest.pos, visitor.pos) > 3 && world.area(at: visitor.pos)?.name == hall, "Go and walk in \(hall)")
    let plan = world.areas.first { $0.name == hall }!.pts
    let floorArea = abs(Poly.area(plan))
    let target: Float = i == 0 ? 11680 : 3080
    verify(abs(floorArea / target - 1) < 0.02, "\(hall) approximate footprint \(floorArea) m²")
    let runs = world.prisms.filter { $0.mat == .annexGrate && Poly.contains(plan, $0.pts.reduce(.zero, +) / 4) }
    let axial = runs.filter { ($0.pts.map(\.x).max()! - $0.pts.map(\.x).min()!) < 1 }
    verify(runs.count == (i == 0 ? 27 : 13) && axial.count == (i == 0 ? 8 : 4)
           && runs.allSatisfy { p in p.pts.allSatisfy { Poly.contains(plan, $0) } }, "\(hall) utility runs within footprint")
}
verify(world.annexRoofs.count == 3,"East annex three roof shells")
for roof in world.annexRoofs {
    let section = roof.section
    let label = "East annex \(section)"
    let total = roof.faces.reduce(Float(0)) { $0 + Poly.area($1) }
    verify(abs(total-Poly.area(roof.outline))<0.02 && roof.faces.count == (section == .seven ? 2 : 1), label+" roof coverage")
    let samples: [P2]
    switch section {
    case .seven:
        samples = [P2(585,12),P2(597,12.4),P2(609,12.7),P2(625,13.2),P2(641,13.2),P2(657,12.7),P2(669,12.4),P2(681,12)]
        verify(roof.faces.allSatisfy { face in face.filter { abs($0.x-633)<0.001 }.count == 2 } &&
            section.deck(633)>section.deck(603) && section.deck(633)>section.deck(663),label+" continuous ridge at D")
    case .eight: samples = [P2(548,10.5),P2(556,11.1),P2(584,12),P2(595,12.4)]
    case .link: samples = [P2(583.5,12.03),P2(604,12.48),P2(609,12.795)]
    }
    let rails = world.beams.filter { $0.mat == .eastSteel && abs($0.width-0.04)<0.001 && Poly.contains(roof.outline,P2($0.p0.x,$0.p0.z)) }
    for sample in samples {
        verify(rails.contains { abs($0.p0.x-sample.x)<0.001 && abs($0.p0.y-sample.y-0.2)<0.001 },label+" rail at \(sample)")
    }
    let lamps = world.prisms.filter { p in
        p.mat == .eastLamp && Poly.contains(roof.outline,(p.pts[0]+p.pts[2])/2)
    }
    let heights = lamps.map(\.y0)
    verify(lamps.count > 60 && lamps.count%2 == 0 && heights.max()!-heights.min()! > 0.8 &&
        lamps.allSatisfy { p in p.pts.allSatisfy { Poly.contains(roof.outline,$0) && p.y1<section.deck($0.x)-1.2 } },
        label+" suspended lamp pairs \(lamps.count/2)")
}
for x: Float in [603, 633, 663] {
    let zs: [Float] = x == 663 ? [-111.5, -87.5] : [-111.5, -87.5, -63.5, -39.5]
    verify(zs.allSatisfy { z in world.solids.contains { s in
        s.y0 == 0 && abs(s.y1-(13.74-abs(x-633)*0.03))<0.001 && s.inBounds(P2(x, z), margin: 0) && Poly.contains(s.pts, P2(x, z))
    } }, "East 7 structural grid at x=\(x)")
}
let annexGates = world.freightGates.filter { $0.opening == .annex }
verify(Set(annexGates.map(\.name)) == ["東7-A","東7-B","東7-C","東7-D","東8-A","東8-B"], "Six annex freight gates")
for gate in annexGates {
    let hall = gate.name.hasPrefix("東7") ? "East 7" : "East 8"
    func blocked(_ x: Float,_ y:Float) -> Bool {
        let p = gate.point(x,0)
        return world.solids.contains { $0.y0<y && $0.y1>y && $0.inBounds(p,margin:0) && Poly.contains($0.pts,p) }
    }
    verify(!blocked(0,5.89) && blocked(0,5.91) && [-1,1].allSatisfy { (side: Float) in
        !blocked(side*3.68,1) && blocked(side*3.72,1)
    },gate.name+" measured 7.4 m clear by 5.9 m")
    for x:Float in [-3.2,0,3.2] {
        let a = gate.point(x,-3.6), b = gate.point(x,3.6)
        walk(gate.name+" enter at \(x)",from:V3(a.x,0,a.y),[(b.x,b.y)],expectY:0,area:hall,worldSpace:true,tolerance:0.1)
        walk(gate.name+" leave at \(x)",from:nil,[(a.x,a.y)],expectY:0,area:"-",worldSpace:true,tolerance:0.1)
    }
}
if let start = world.teleports.first(where: { $0.name == "East 8 Loading Entrance B" }) {
    var visitor = Player()
    visitor.apply(start)
    var input = MoveInput()
    input.forward = 1
    input.run = true
    for _ in 0..<90 { visitor.step(input,dt:1.0/60,world:world) }
    verify(simd_distance(visitor.pos,start.pos)>23 && world.area(at:visitor.pos) == nil,"East 8 Go and run through B")
} else { verify(false,"East 8 gate Go destination") }
walk("East 7 freight A", from: V3(648, 0, -147), [(648, -120)], expectY: 0, area: "East 7")
walk("East 7 freight B", from: V3(618, 0, -147), [(618, -120)], expectY: 0, area: "East 7")
walk("East 7 freight D", from: V3(679.5, 0, -69.2), [(662.5, -79.8)], expectY: 0, area: "East 7")
walk("East 8 freight A", from: V3(527, 0, 50.5), [(559, 56)], expectY: 0, area: "East 8")
walk("East 8 freight B", from: V3(600.4, 0, 57.2), [(584, 47)], expectY: 0, area: "East 8")
walk("East 7 via Link to East 8", from: V3(595, 0, -49), [(595, 45)], expectY: 0, area: "East 8")
verify(world.teleports.contains { $0.name == "East 1 Organizer Office" && world.area(at:$0.pos)?.name == $0.name },
       "East 1 office starting view")
for name in ["East 1 Meeting Room 2","East 6 Dressing Room"] {
    let arrival = world.teleports.first { $0.name == name }!
    let q = P2(arrival.pos.x,arrival.pos.z)
    verify(world.area(at:arrival.pos)?.name == name && world.resolve(q,y:d) == q,
           name+" clear arrival")
    var guest = Player()
    guest.apply(arrival)
    var keys = MoveInput()
    keys.forward = 1
    for _ in 0..<10 { guest.step(keys,dt:1.0/60,world:world) }
    verify(simd_distance(guest.pos,arrival.pos)>0.85 && world.area(at:guest.pos)?.name == name,
           name+" forward from Go menu")
}
// Walk from the exhibition floor through a paired lobby door to both
// intermediate turns and the 2F promenade. Reverse with the same player.
for (i,cx) in [Float(281.75),369.75,457.75,323.75,411.75,499.6].enumerated() {
    let name = "East \(i+1)", stair = name+" Stairs"
    let side:Float = i < 3 ? 1 : -1
    let front:Float = i < 3 ? 13.4 : -21
    let lobby:Float = [290.75,378.75,467.5,316.75,404.75,492.25][i]
    func z(_ v:Float) -> Float { front+side*v }
    let entry = cx-side*0.7, exit = cx+side*0.7
    let near = z(2.62), far = z(6.79)
    walk(name+" floor to stair",from:V3(lobby,0,z(12)),[(lobby,z(1.19)),(cx,z(1.19)),(cx,near),(entry,near)],
         expectY:0,area:stair,tolerance:0.08)
    for turn in 0..<2 {
        walk(stair+" up far \(turn)",from:nil,[(entry,far),(exit,far)],expectY:d*(Float(turn)+0.5)/2,area:stair,tolerance:0.08)
        walk(stair+" up near \(turn)",from:nil,[(exit,near),(turn == 0 ? entry : cx,near)],expectY:d*Float(turn+1)/2,area:stair,tolerance:0.08)
    }
    walk(stair+" to corridor",from:nil,[(cx,z(-0.95))],expectY:d,area:"East Galleria 2F",tolerance:0.08)
    for turn in 0..<2 {
        walk(stair+" down far \(turn)",from:nil,[(turn == 0 ? cx : exit,near),(exit,near),(exit,far),(entry,far)],
             expectY:d*(1.5-Float(turn))/2,area:stair,tolerance:0.08)
        walk(stair+" down near \(turn)",from:nil,[(entry,near),(turn == 0 ? exit : cx,near)],
             expectY:d*Float(1-turn)/2,area:stair,tolerance:0.08)
    }
    walk(stair+" to floor",from:nil,[(cx,z(1.19)),(lobby,z(1.19)),(lobby,z(12))],expectY:0,area:name,tolerance:0.08)
}
// Independent 2F schedule in room-number order, dressing room last.
// Start on the central promenade and use the actual connecting bridge.
let suites: [(Float,[(Int,Float,Float)])] = [
    (303.25,[(2,263.2,66),(3,271.8,63),(4,289.8,63),(0,298.35,62)]),
    (348.25,[(2,351.3,63),(3,359.8,63),(4,377.7,63),(0,386.3,62)]),
    (436.25,[(1,439.25,63),(2,447.7,63),(3,465.7,63),(4,474.3,62),(0,483.05,66)]),
    (303.25,[(1,307.1,62),(2,315.7,63),(3,333.75,63),(4,342.2,63),(0,298.35,38)]),
    (391.25,[(2,403.7,63),(3,421.7,63),(4,430.1,63),(0,395.1,62)]),
    (480.75,[(2,491.6,63),(3,509.75,63),(4,518.55,68),(0,483.1,62)])
]
for (i,suite) in suites.enumerated() {
    let s:Float = i < 3 ? 1 : -1
    // Keep clear of the columns flanking the wells.
    let bridge = suite.0+(i == 2 ? 1.38 : -1.38), front:Float = i < 3 ? 13.4 : -21
    let aisle = front-s*0.95, inside = front+s*1.16
    for (number,center,sqm) in suite.1 {
        let name = "East \(i+1) " + (number == 0 ? "Dressing Room" : "Meeting Room \(number)")
        let room = world.areas.first { $0.level == 1 && $0.name == name }
        verify(abs(abs(Poly.area(room?.pts ?? []))-sqm)<0.02,"\(name) 2F m²")
        let door = center+s*(number.isMultiple(of:2) ? 2.85 : -2.85)
        walk("Galleria to "+name,from:V3(bridge,d,-3.75),[(bridge,aisle),(door,aisle),(door,inside),(center,inside),(center,front+s*3)],
             expectY:d,area:name,tolerance:0.1)
        walk(name+" back to crossing",from:nil,[(center,inside),(door,inside),(door,aisle),(bridge,aisle),(bridge,-3.75)],
             expectY:d,area:"Galleria 2F",tolerance:0.1)
    }
}
for n in 1...6 {
    let roof = world.eastRoofs[n-1]
    let s:Float = n<=3 ? 1 : -1
    for loading in [false,true] {
        let label = "East \(n) "+(loading ? "yard" : "entrance")
        let normal = loading ? -s : s
        let line = (roof.z0+roof.z1)/2-normal*41.312
        let banks = world.eastBanks.filter { $0.loading == loading && abs($0.wall-line)<0.002 && $0.a>roof.x0 && $0.b<roof.x1 }.sorted { $0.a<$1.a }
        verify(banks.count==2 && banks.allSatisfy { bank in
            let projection:Float = loading ? 3.1 : 3.185
            let p = bank.point(bank.a,8), q = bank.point(bank.a,11.77)
            return abs(q.z-p.z-normal*projection)<0.002 && bank.normal.y<0 && bank.normal.z*normal>0 && abs(simd_dot(q-p,bank.normal))<0.001
        },label+" two sloped outlet banks")
        guard banks.count==2 else { continue }
        let middle = (banks[0].b+banks[1].a)/2
        if !loading {
            for side:Float in [-1,1] {
                let markerX = middle+side*(12.52*1.0516+0.58)
                let markerZ = line+normal*3.45
                verify(world.signs.contains { $0.text=="East arcade exit" && abs($0.pos.x-markerX)<0.01 &&
                    abs($0.pos.z-markerZ)<0.01 && abs($0.pos.y-4.52)<0.01 },label+" arcade marker \(side)")
                verify(world.resolve(P2(markerX,line+normal*2.75),y:0)==nil,label+" arcade pier \(side)")
                let doorX = middle+side*9*1.0516
                for dx:Float in [-3,3] {
                    let x = doorX+dx
                    walk(label+" jamb \(side) \(dx)",from:V3(x,0,line+normal*5),[(x,line-normal*1.1)],expectY:0,
                         area:"Galleria",worldSpace:true,tolerance:0.12)
                }
                let aisle = markerX+side*4
                walk(label+" recess \(side)",from:V3(aisle,0,line+normal*5),[(aisle,line+normal*1.1)],
                     expectY:0,area:"East \(n)",worldSpace:true,tolerance:0.12)
            }
        }
        let title = (loading ? "Yard 東" : "Exit 東")+String(n)
        let marker = world.signs.first { $0.text == title }
        verify(marker.map { abs($0.pos.x-middle)<0.002 && abs($0.pos.y-12.32)<0.002 && abs(($0.height ?? 0)-3.94)<0.002 && abs($0.pos.z-line)<4 } == true,label+" overhead hall ID")
        for (index,bank) in banks.enumerated() {
            var valid = true
            for j in 0..<12 {
                let p = bank.outlet(j,upper:false), q = bank.outlet(j,upper:true)
                if min(p.x,q.x)<bank.a+0.4 || max(p.x,q.x)>bank.b-0.4 || q.y<=p.y { valid = false }
                if j%2==1 && abs(q.x-bank.outlet(j-1,upper:true).x-1.08)>0.001 { valid = false }
            }
            verify(valid,label+" outlet spacing bank \(index+1)")
        }
        let z = line+normal*6.2
        walk(label+" cross both banks",from:V3(roof.x0+6,0,z),[(roof.x1-6,z)],expectY:0,area:"East \(n)",worldSpace:true,tolerance:0.1)
    }
    let panel = world.signs.first { $0.text == "Services 東\(n)" && abs($0.pos.z)<40 }
    let low:Float = [3.575,3.595,3.600,3.607,3.597,3.618][n-1]
    let high:Float = [7.475,7.495,7.505,7.501,7.483,7.508][n-1]
    verify(panel.map { abs($0.pos.y-(low+high)/2)<0.001 && abs(($0.height ?? 0)-(high-low))<0.001 } == true,
           "East \(n) hall sign elevation")
    let signs = world.signs.filter { $0.text == "Galleria 東\(n)" }
    verify(signs.count == 2 && signs[0].yaw*signs[1].yaw < 0 && signs.allSatisfy { ($0.pos.z>0) == (n<=3) && abs($0.pos.y-($0.height ?? 0)/2-3)<0.001 },
           "East \(n) suspended marker pair")
}
let officeSizes: [Float] = [228,227,203,125,227,228]
let officeEdges: [Float] = [300,388,477.5,306.5,394.5,484]
let innerDoors: [Float] = [290.75,378.75,467.5,316.75,404.75,492.25]
for i in officeEdges.indices {
    let n = i+1, name = "East \(n) Organizer Office"
    let s:Float = n <= 3 ? 1 : -1
    let hall:Float = n <= 3 ? 21.4 : -28.9
    let door = hall-s*(n == 4 ? 5.85 : 6.15)
    func x(_ u: Float) -> Float { officeEdges[i]+s*u/1.0516 }
    let area = world.areas.first { $0.name == name }
    verify(abs(abs(Poly.area(area?.pts ?? []))-officeSizes[i]) < 0.02,"\(name) m²")
    let lobby = innerDoors[i]
    walk("East \(n) hall to office",from:V3(lobby,0,hall+s*5),[(lobby,door),(x(2),door)],expectY:0,area:name,tolerance:0.09)
    let room = "East \(n) Meeting Room 1"
    let space = world.areas.first { $0.name == room && $0.level == 0 }
    if n == 3 || n == 4 {
        verify(space == nil,"East \(n) no 1F meeting room")
    } else {
        verify(abs(abs(Poly.area(space?.pts ?? []))-69) < 0.02,"\(room) m²")
        let turn = hall-s*9.15
        walk("Office to \(room)",from:nil,[(x(20.7),door),(x(20.7),turn),(x(26),turn)],expectY:0,area:room,tolerance:0.09)
        walk("\(room) to office",from:nil,[(x(20.7),turn),(x(20.7),door),(x(2),door)],expectY:0,area:name,tolerance:0.09)
    }
    walk("East \(n) office to hall",from:nil,[(lobby,door),(lobby,hall+s*5)],expectY:0,area:"East \(n)",tolerance:0.09)
}
verify(world.eastRoofs.count == 6, "six original East roofs")
for (i, roof) in world.eastRoofs.enumerated() {
    var visitor = Player()
    visitor.apply(world.teleports[14 + i])
    let origin = visitor.pos
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<120 { visitor.step(input, dt: 1.0 / 60, world: world) }
    verify(simd_distance(origin, visitor.pos) > 3 && world.area(at: visitor.pos)?.name == "East \(i + 1)",
           "Go menu opens into walkable East \(i + 1)")
    let span = roof.x1 - roof.x0, depth = roof.z1 - roof.z0
    verify(abs(span - 90) < 0.001 && abs(depth - 90) < 0.001, "East \(i + 1) structural axes 90 x 90 m")
    let center = P2((roof.x0+roof.x1)/2,(roof.z0+roof.z1)/2)
    let chords = world.beams.filter { $0.mat == .eastSteel && abs($0.p0.z-center.y)<0.01 &&
        abs($0.p0.x-center.x)<0.01 && abs($0.p1.x-center.x-4.2)<0.01 }
    let levels = chords.map { $0.p0.y }.sorted()
    let target:[Float] = [18.875,21.755,21.94,24.79,27.01,29.51,31.454,34.234]
    verify(levels.count == 8 && zip(levels,target).allSatisfy { abs($0-$1)<0.01 },"East \(i+1) four truss tiers at crown")
    var runs:[Float] = [], crosses:[Float] = [], returns:[Float] = []
    var lamps = 0, roundLamps = 0
    for p in world.prisms where p.mat == .eastPit || p.mat == .eastLamp {
        let q = p.pts.reduce(P2.zero,+)/Float(p.pts.count)-center
        guard abs(q.y)<45 else { continue }
        if p.mat == .eastLamp {
            if abs(q.x)<45 {
                lamps += 1
                if p.pts.count >= 12 && p.pts.allSatisfy({ abs(simd_distance($0,center+q)-0.284)<0.001 }) { roundLamps += 1 }
            }
        } else if abs(q.x)<45 {
            if p.y0 < 0.07 { runs.append(q.x) } else { crosses.append(q.y) }
        } else if (i%3 == 0 && abs(q.x+47)<0.02) || (i%3 == 2 && abs(q.x-47)<0.02) {
            returns.append(q.y)
        }
    }
    let expected:[Float] = [-41,-36,-30,-24,-18,-12,-6,0,6,12,18,24,30,36,41]
    verify(runs.count == expected.count && zip(runs.sorted(),expected).allSatisfy { abs($0-$1)<0.002 },
           "East \(i+1) alternating main and secondary runs")
    verify(crosses.count == 4 && zip(crosses.sorted(),[Float(-27),-9,9,27]).allSatisfy { abs($0-$1)<0.002 },
           "East \(i+1) transverse channels at 18 m")
    verify(roundLamps == 324,"East \(i+1) circular lamp lenses after registration")
    verify(lamps == 324,"East \(i+1) four lamps per cluster")
    if i%3 != 1 {
        verify(returns.count == 2 && returns.min()!<0 && returns.max()!>0,"East \(i+1) split outer channel")
        let side:Float = i%3 == 0 ? -1 : 1
        let name = "East \(i+1)"
        let row:Float = i<3 ? 1 : -1
        let panels = world.prisms.filter { p in
            p.mat == .eastDisplay && abs(p.pts[0].x-(center.x+side*41.275))<0.1 && abs(p.pts[0].y-center.y)<2.1
        }
        let bottom:Float = [3.575,0,3.6,3.588,0,3.612][i]
        let top:Float = [7.475,0,7.5,7.491,0,7.512][i]
        let cases = world.prisms.filter { p in
            p.mat == .dark && abs(p.y0-bottom)<0.001 && abs(p.y1-top)<0.001 &&
            abs(p.pts[0].x-(center.x+side*41.5))<0.4 && abs(p.pts[0].y-center.y)<2.1
        }
        verify(panels.count==4 && cases.count==1,name+" display and casing elevations")
        func clearance(_ offset:Float,_ v:Float) -> Float {
            let q = P2(center.x+side*offset,center.y+row*v)
            var height:Float = 30
            for p in world.solids where p.y1>0.3 && p.y0<height && p.inBounds(q,margin:0) && Poly.contains(p.pts,q) {
                height = p.y0
            }
            return height
        }
        let apronX = center.x+side*51.6
        let insetX = center.x+side*48.84
        let leaves = world.prisms.filter { p in
            p.mat == .steel && abs(p.y0-0.11)<0.001 && abs(p.y1-2.44)<0.001 &&
            abs(p.pts[0].x-(center.x+side*48.1))<0.06 && abs(p.pts[0].y-center.y)<3.2
        }
        verify(leaves.count==10,name+" exterior service leaves")
        for index in -2...2 {
            let at = center.y+Float(index)*1.36
            verify(leaves.filter { abs(($0.pts[0].y+$0.pts[2].y)/2-at)<0.46 }.count==2,
                   name+" recessed pair \(index)")
        }
        verify(clearance(48.05,0)==0 && abs(clearance(48.84,0)-2.55)<0.002 &&
               abs(clearance(48.84,4.38)-2.55)<0.002 && clearance(48.84,4.53)==0,
               name+" display core setback and return")
        walk(name+" apron to recess",from:V3(apronX,0,center.y-7),
             [(apronX,center.y-3.7),(insetX,center.y-3.7),(insetX,center.y+3.7)],
             expectY:0,area:"-",worldSpace:true,tolerance:0.09)
        walk(name+" back across paired covers",from:nil,[(apronX,center.y+3.7),(apronX,center.y+7)],
             expectY:0,area:"-",worldSpace:true,tolerance:0.09)
        walk(name+" closed exterior leaves",from:V3(apronX,0,center.y),[(center.x+side*46,center.y)],
             barrier:true,expectY:0,area:"-",worldSpace:true,tolerance:0.09)
        walk(name+" display pier collision",from:V3(center.x+side*39,0,center.y),[(center.x+side*44,center.y)],barrier:true,expectY:0,area:name,worldSpace:true)
        for dir:Float in [-1,1] {
            verify(abs(clearance(48.8,dir*3.16)-2.55)<0.002 &&
                   abs(clearance(48.8,dir*4.44)-2.55)<0.002 && clearance(48.8,dir*4.48)==0 &&
                   clearance(47.95,dir*3.75)==0,name+" recessed door return \(dir)")
            let offset = dir*22.5, z = center.y+row*offset
            let label = name+(dir>0 ? " C" : " D")
            let x = center.x+side*47
            let yard = center.x+side*51
            let id = "東\(i+1)-"+(dir>0 ? "C" : "D")
            guard let gate = world.freightGates.first(where:{$0.name==id}) else {
                verify(false,label+" missing end shutter")
                continue
            }
            verify(gate.opening == .eastEnd && gate.opening.height==8 && gate.opening.clearWidth==9.2 &&
                   abs(gate.center.x-(center.x+side*49.205))<0.002 && abs(gate.center.y-z)<0.002 &&
                   gate.inward==P2(-side,0),label+" end shutter axis")
            let cheeks = world.prisms.filter { p in
                p.mat == .eastReveal && abs(p.pts[0].y-z)<5.1 && abs(p.pts[0].x-x)<6 &&
                abs(p.y0-4.7)<0.001 && abs(p.y1-7.9)<0.001
            }
            verify(cheeks.count==2 && cheeks.contains { $0.pts[0].y<z } && cheeks.contains { $0.pts[0].y>z },
                   label+" two high bay linings")
            for v:Float in [14.85,30.15] {
                let doorZ = center.y+row*dir*v
                let tag = label+" personnel \(v)"
                let eye = V3(center.x+side*49.535,Player.eye,doorZ)
                verify(world.eastDoorPairs.contains {
                    abs($0.center.x-eye.x)<0.002 && abs($0.center.y-eye.z)<0.002 && $0.inward == -side
                } && gate.lift(at:eye)==0,tag+" independent door")
                verify(world.signs.contains {
                    $0.text=="East arcade exit" && abs($0.pos.x-(center.x+side*48.77))<0.003 &&
                    abs($0.pos.z-doorZ)<0.003 && abs($0.pos.y-2.76)<0.002 && sin($0.yaw)*side < -0.99
                },tag+" inward exit pictogram")
                for delta:Float in [-0.56,0,0.56] {
                    let crossing = doorZ+delta
                    walk(tag+" exit \(delta)",from:V3(x,0,crossing),[(yard,crossing)],expectY:0,area:"-",worldSpace:true,tolerance:0.09)
                    walk(tag+" entry \(delta)",from:nil,[(x,crossing)],expectY:0,area:name,worldSpace:true,tolerance:0.09)
                }
                // Sample the interior of each 180 mm layer, away from their shared face.
                for depth:Float in [49.235,49.415] {
                    verify(abs(clearance(depth,dir*v)-2.32)<0.001 && clearance(depth,dir*v+1.12)==0 &&
                           clearance(depth,dir*v-1.12)==0,tag+" head and jambs at \(depth)")
                }
            }
            verify(abs(clearance(46,offset)-7.9)<0.001 && abs(clearance(46,dir*10)-4.7)<0.001 &&
                   abs(clearance(46,dir*34)-4.7)<0.001,label+" stepped soffit")
            for edge:Float in [-1,1] {
                verify(clearance(49,offset+edge*4.59)>7.8 && clearance(49,offset+edge*4.61)==0,label+" shutter guide \(edge)")
            }
            walk(label+" end recess",from:V3(center.x+side*37,0,z),[(x,z)],expectY:0,area:name,worldSpace:true,tolerance:0.12)
            walk(label+" freight threshold",from:nil,[(yard,z)],expectY:0,area:"-",worldSpace:true,tolerance:0.12)
            let outer = center.y+row*dir*34, inner = center.y+row*dir*10
            walk(label+" return via both low bays",from:nil,[(yard,z+4),(x,z+4),(x,outer),(x,inner),(center.x+side*38,inner)],
                 expectY:0,area:name,worldSpace:true,tolerance:0.1)
        }
    }

}
verify(world.eastPartitions.map(\.first)==[1,2,4,5] && world.closedEast.isEmpty,"East partition defaults")
for (i,p) in world.eastPartitions.enumerated() {
    verify(abs(p.x-world.eastRoofs[p.first-1].x1)<0.001,p.name+" partition axis")
    for dz:Float in [-36,36] {
        verify(!world.setPartition(i,closed:true,player:V3(p.x,0,p.mid+dz)) && world.closedEast.isEmpty,
               p.name+" occupied opening stays clear")
    }
    verify(world.setPartition(i,closed:true,player:.zero) && world.closedEast == [i],p.name+" independent closure")
    for dz:Float in [-36,-4,4,36] {
        for dir:Float in [-1,1] {
            var visitor = Player()
            visitor.pos = V3(p.x+dir*1.6,0,p.mid+dz)
            visitor.yaw = dir*Float.pi/2
            var move = MoveInput()
            move.forward = 1
            move.run = true
            for _ in 0..<20 { visitor.step(move,dt:0.05,world:world) }
            let gap = (visitor.pos.x-p.x)*dir
            verify(gap>=Player.radius+EastPartition.thickness/2 && gap<0.62,p.name+" closed from \(dir) at \(dz)")
        }
    }
    verify(world.setPartition(i,closed:false,player:.zero) && world.closedEast.isEmpty,p.name+" reopened")
}
// All four retracted walls retain a central braced pier and a track.
for i in [0,1,3,4] {
    let roof = world.eastRoofs[i]
    let x = roof.x1, z = (roof.z0+roof.z1)/2
    let label = "East \(i+1)–\(i+2)"
    verify(roof.x1 == world.eastRoofs[i+1].x0,label+" common structural axis")
    let housing = world.beams.filter { $0.mat == .wallPanel && abs($0.p0.x-x)<1 && abs($0.p0.z-z)<0.01 && $0.width>79 }
    verify(housing.count == 2 && housing.allSatisfy { abs($0.p0.y-12.44)<0.001 && abs(abs($0.p1.x-x)-3.035)<0.002 },label+" track section")
    for dz:Float in [-36,-4,4,36] {
        walk(label+" opening \(dz)",from:V3(x-6,0,z+dz),[(x+6,z+dz)],expectY:0,area:"East \(i+2)",worldSpace:true,tolerance:0.1)
    }
    walk(label+" centre brace collision",from:V3(x,0,z-3),[(x,z+3)],barrier:true,expectY:0,area:"East",worldSpace:true)
    for side:Float in [-1,1] {
        walk(label+" post \(side)",from:V3(x+side*2.36,0,z-3),[(x+side*2.36,z+3)],barrier:true,expectY:0,area:"East",worldSpace:true)
    }
}
walk("East 1 through both dividers to East 3", from: V3(280,0,63),[(290,57),(370,57),(447,57),(457,63)],expectY:0,area:"East 3")
walk("East 6 through both dividers to East 4", from: V3(501,0,-70),[(491,-76),(413,-76),(337,-76),(327,-70)],expectY:0,area:"East 4")
let freightPairs:[(Float,Float)] = [(273,288.7),(361.2,377),(449.2,465),(333.6,317.8),(421.6,405.8),(509.8,493.8)]
verify(world.freightGates.count==26,"East 1–8 freight shutter count")
for (i,pair) in freightPairs.enumerated() {
    let hall = "East \(i+1)"
    let s:Float = i<3 ? 1 : -1
    let back:Float = i<3 ? 104.024 : -111.524
    let far:Float = i<3 ? 115 : -122
    for (label,x,height) in [("A",pair.0,Float(4.9)),("B",pair.1,Float(5.8))] {
        let id = "東\(i+1)-"+label
        guard let gate = world.freightGates.first(where:{$0.name==id}) else {
            verify(false,id+" gate missing")
            continue
        }
        verify(abs(gate.center.x-tw(x,far))<0.001 && gate.center.y==far && gate.inward==P2(0,-s) &&
               gate.opening.height==height && gate.opening.clearWidth==7.2,id+" shutter registration")
        for offset:Float in [-3,3] {
            let a = gate.point(offset,-3.6), b = gate.point(offset,3.6)
            walk(id+" enter at \(offset)",from:V3(a.x,0,a.y),[(b.x,b.y)],expectY:0,area:hall,worldSpace:true,tolerance:0.1)
            walk(id+" leave at \(offset)",from:nil,[(a.x,a.y)],expectY:0,area:"-",worldSpace:true,tolerance:0.1)
        }
    }
    // Approach each screen via the outside passage, turn behind it and
    // walk the basin aisle, accessible room and cubicle row in both directions.
    let wcEdge = tw(pair.1,back)+s*4.4
    for women in [true,false] {
        let room = hall+(women ? " Women’s Restroom" : " Men’s Restroom")
        func at(_ u:Float,_ d:Float) -> (Float,Float) {
            (wcEdge+s*(women ? u : 22.18-u),back+s*d)
        }
        let start = at(1.25,-2)
        let way = [at(1.25,9.14),at(3.68,9.14),at(3.68,6.97),at(5.41,6.97)]
        walk(room+" accessible room",from:V3(start.0,0,start.1),way+[at(5.41,8.82)],
             expectY:0,area:room,worldSpace:true,tolerance:0.08)
        walk(room+" cubicle aisle",from:nil,[at(5.41,6.97),at(9.26,6.97)],
             expectY:0,area:room,worldSpace:true,tolerance:0.08)
        walk(room+" return to floor",from:nil,Array(way.reversed())+[start],
             expectY:0,area:hall,worldSpace:true,tolerance:0.08)
        let screen = at(3.68,4.61)
        verify(world.resolve(P2(screen.0,screen.1),y:0)==nil,room+" entrance screen collision")
    }
    let teaEdge = tw(pair.0,back)-s*4.4
    let x = teaEdge-s*1.22, y = back+s*8.91
    walk(hall+" hot water room",from:V3(x,0,back-s*2),[(x,y),(teaEdge-s*5.18,y)],
         expectY:0,area:hall+" Hot Water Room",worldSpace:true,tolerance:0.08)
    walk(hall+" hot water room return",from:nil,[(x,y),(x,back-s*2)],
         expectY:0,area:hall,worldSpace:true,tolerance:0.08)
    let aisle = back+s*4.03
    let floorZ = back-s*6, apron = far+s*5
    let mid = (pair.0+pair.1)/2
    walk(hall+" yard to A",from:V3(pair.0,0,apron),[(pair.0,aisle)],expectY:0,area:hall,tolerance:0.1)
    walk(hall+" vending aisle",from:nil,[(mid,aisle),(pair.1,aisle),(pair.1,floorZ)],expectY:0,area:hall,tolerance:0.1)
    walk(hall+" B to yard",from:nil,[(pair.1,apron)],expectY:0,area:"-",tolerance:0.1)
    walk(hall+" yard to B and lockers",from:nil,[(pair.1,aisle),(mid,aisle),(pair.0,aisle),(pair.0,floorZ)],expectY:0,area:hall,tolerance:0.1)
    walk(hall+" A to yard",from:nil,[(pair.0,apron)],expectY:0,area:"-",tolerance:0.1)
    let low:Float = [3.575,3.595,3.6,3.604,3.59,3.609][i]
    let high:Float = [7.475,7.495,7.505,7.507,7.475,7.501][i]
    let rear = world.signs.filter { $0.text == "Services 東\(i+1)" && abs($0.pos.z-(back-s*1.18))<0.01 &&
        abs($0.pos.y-(low+high)/2)<0.001 && abs(($0.height ?? 0)-(high-low))<0.001 }
    verify(rear.count == 1 && abs(rear[0].pos.x-tw(mid,back))<0.01,hall+" loading panel")
}
for z:Float in [279,349] {
    let doors = world.prisms.filter { p in
        guard p.mat == .shutter,abs(p.y0-4.1)<0.001 else { return false }
        let zs = p.pts.map { $0.y }
        return abs(zs.max()!-z-5.15)<0.001 && abs(zs.min()!-z+5.15)<0.001
    }
    verify(doors.count==2,"South loading doors 10.3 m wide with 4.1 m clear at \(z)")
}
// Inspect the final scaled geometry, including all six pairs of loading shutters.
let shutters = world.prisms.filter { p in
    p.mat == .shutter && p.pts.allSatisfy { $0.x > 230 && $0.x < 555 && (abs($0.y - 115) < 0.28 || abs($0.y + 122) < 0.28) }
}
for height: Float in [4.9, 5.8] {
    let matches = shutters.filter { abs($0.y0 - height) < 0.001 }
    let ok = matches.count == 6 && matches.allSatisfy { p in
        let xs = p.pts.map { $0.x }
        return abs(xs.max()! - xs.min()! - 7.2) < 0.001
    }
    print(ok ? "PASS" : "FAIL", "six East shutters 7.2 m wide at height", height)
    if !ok { failures += 1 }
}
if CommandLine.arguments.count == 3 { exit(failures == 0 ? 0 : 1) }
let scene = SceneBuilder.makeScene(world: world)
if let node = scene.rootNode.childNode(withName:"Station fascia lettering",recursively:false),
   let text = node.geometry as? SCNText {
    let (a,b) = node.boundingBox
    let span = node.simdScale*V3(Float(b.x-a.x),Float(b.y-a.y),Float(b.z-a.z))
    verify(simd_distance(span,V3(19.947,1.09,0.14))<0.003 &&
           simd_distance(node.simdPosition,V3(0.8,34.38,-34.69))<0.002 &&
           node.simdWorldFront.z>0.99 && (text.string as? NSAttributedString)?.string=="TOKYO BIG SIGHT",
           "Raised lettering fits station fascia facing plaza")
} else { verify(false,"Station fascia lettering geometry") }

if let bank = scene.rootNode.childNode(withName:"Plaza LED",recursively:false) {
    verify(bank.childNodes.count==2 && bank.childNodes.allSatisfy { child in
        guard let face = child.geometry as? SCNPlane else { return false }
        return face.width==7.5 && face.height==4 && child.simdWorldFront.z>0.99 &&
            simd_distance(child.simdWorldPosition,V3(36,d+4.9,-41.105))<0.002
    },"Plaza LED active area, orientation and cabinet setback")
    for (time,title) in [(0.0,"Design Market"),(14.99,"Design Market"),(15,"Garden Show"),(30,"Design Market")] {
        SceneBuilder.syncPlazaDisplay(bank,elapsed:time)
        verify(bank.childNodes.filter { !$0.isHidden }.compactMap { $0.name } == [title],"Plaza LED at \(time) seconds")
    }
} else { verify(false,"Plaza LED") }
SceneBuilder.syncElevators(world,root:scene.rootNode)
if let stop = world.teleports.firstIndex(where:{$0.name=="Main Entrance Doors"}) {
    print("Door pairs startArea",stop+1)
}
if let stop = world.teleports.firstIndex(where:{$0.name=="Main Entrance"}) { print("Canopy startArea",stop+1) }
if let bank = scene.rootNode.childNode(withName:"entrance-pivots",recursively:false) {
    verify(bank.childNodes.count==4,"Main entrance four paired bays")
    for (index,bay) in bank.childNodes.enumerated() {
        let center = EntranceDoor.centers[index]
        verify(bay.childNodes.count==2 && abs(bay.simdPosition.z-center)<0.001,"Main entrance pivots \(index+1)")
        for direction:Float in [-1,1] {
            var valid = true
            for step in 0...40 {
                let distance = Float(step-20)*0.3
                let eye = V3(32+direction*distance,d+Player.eye,center)
                SceneBuilder.syncEntranceDoors(root:scene.rootNode,eye:eye)
                for pivot in bay.childNodes {
                    let leaf = pivot.childNodes[0]
                    let tip = leaf.simdConvertPosition(V3(0,1,EntranceDoor.leaf/2),to:nil)
                    if abs(distance)<=2 && (abs(tip.z-center)<1.4 || tip.x<33.4) { valid = false }
                    if abs(distance)>=5 && (abs(tip.z-center)>0.01 || abs(tip.x-32)>0.01) { valid = false }
                    if abs(distance)==3 && !(32.9...33.4).contains(tip.x) { valid = false }
                }
                for other in bank.childNodes where other !== bay {
                    if abs(other.childNodes[0].simdOrientation.imag.y)>0.001 { valid = false }
                }
            }
            verify(valid,"Main entrance swing clearance bay \(index+1) direction \(direction)")
        }
    }
} else { verify(false,"Main entrance paired geometry") }
if let bank = scene.rootNode.childNode(withName:"East personnel doors",recursively:false) {
    verify(bank.childNodes.count==16 && world.eastDoorPairs.count==16,"16 East personnel door pairs")
    for (i,door) in world.eastDoorPairs.enumerated() {
        let node = bank.childNodes[i]
        var valid = node.childNodes.count==2
        for d:Float in [-6,-3.78,-1,0,1,2.7,6] {
            SceneBuilder.syncEastGates(world,root:scene.rootNode,eye:V3(door.center.x+door.inward*d,Player.eye,door.center.y))
            for (j,leaf) in node.childNodes.enumerated() {
                let tip = leaf.simdConvertPosition(V3((j==0 ? 1 : -1)*EastDoorPair.half,1,0),to:nil)
                let reach = (door.center.x-tip.x)*door.inward
                let expected:Float = abs(d)>5 ? 0 : abs(d)<=1 ? 1.08 : 1.08/sqrt(2)
                if abs(reach-expected)>0.004 { valid = false }
            }
        }
        verify(valid,"East door pair \(i+1) swings outward from both approaches")
    }
} else { verify(false,"East personnel door bank") }
for gate in world.freightGates {
    guard let node = scene.rootNode.childNode(withName:gate.name,recursively:false), node.childNodes.count==2 else {
        verify(false,gate.name+" shutter geometry")
        continue
    }
    for side: Float in [-1,1] {
        var ok = true
        for step in 0...40 {
            let p = gate.point(0,side*Float(step)*0.5)
            SceneBuilder.syncEastGates(world,root:scene.rootNode,eye:V3(p.x,Player.eye,p.y))
            let height = gate.opening.height
            if abs(node.simdPosition.y-height)>0.001 || abs(node.simdScale.x-gate.opening.clearWidth)>0.001 { ok = false }
            if step<=8 && !node.isHidden { ok = false }
            if !node.isHidden && abs(node.childNodes[1].simdPosition.y+node.childNodes[0].simdScale.y-0.0575)>0.001 { ok = false }
            if step>=32 && (node.isHidden || abs(node.childNodes[0].simdScale.y-height)>0.001) { ok = false }
            if step==20 && (node.isHidden || abs(node.childNodes[0].simdScale.y-height/2)>0.001) { ok = false }
        }
        verify(ok,gate.name+" shutter from side \(side)")
    }
}
// The deck UVs are raw world (x,z). Sample the same transform and top-left
// texture origin as the renderer, once in full sun and once below the vault.
if let surface = scene.rootNode.childNodes.compactMap({ $0.geometry?.firstMaterial }).first(where: { $0.multiply.contents is NSImage && abs($0.multiply.contentsTransform.m11-1/SceneBuilder.entranceBounds.width)<0.00001 }),
   let mask = surface.multiply.contents as? NSImage, let rep = mask.representations.first as? NSBitmapImageRep {
    let uv = surface.multiply.contentsTransform
    func deckValue(_ x:CGFloat,_ z:CGFloat) -> CGFloat {
        let col = Int((x*uv.m11+uv.m41)*CGFloat(rep.pixelsWide))
        let row = Int((z*uv.m22+uv.m42)*CGFloat(rep.pixelsHigh))
        return rep.colorAt(x:col,y:row)?.usingColorSpace(.sRGB)?.redComponent ?? -1
    }
    // The upper east stay casts a thin diagonal through the central lane.
    // Test the projected cable midpoint and both adjacent patches of paving.
    if let cable = stays.first(where: { $0.p0.x>0 && abs($0.p0.z+134)<0.01 }),
       let sun = scene.rootNode.childNodes.first(where: { $0.light?.type == .directional }) {
        let mid = (cable.p0+cable.p1)*0.5
        let ray = sun.simdWorldFront
        let shadow = mid+ray*((d-mid.y)/ray.y)
        let x = CGFloat(shadow.x), z = CGFloat(shadow.z)
        let darkest = [-0.0625,0,0.0625].map { deckValue(x+CGFloat($0),z) }.min() ?? 1
        verify((0.4...0.85).contains(darkest),"Yagura projected upper stay")
        verify(deckValue(x-0.37,z)>0.93 && deckValue(x+0.37,z)>0.93,"Yagura sun either side of upper stay")
    } else { verify(false,"Yagura upper stay and sun present") }
    verify(deckValue(8.9,-152)>0.93,"Yagura open outer lane in daylight")
    verify((0.4...0.85).contains(deckValue(-9,-152)),"Yagura canopy shade registered on deck")
    verify((0.4...0.85).contains(deckValue(0,-5)),"Tower shade registered below conference floor")
} else { verify(false,"Approach shadow map available") }
if let street = scene.rootNode.childNodes.compactMap({ $0.geometry?.firstMaterial }).first(where: {
    $0.multiply.contents is NSImage && abs($0.multiply.contentsTransform.m11-1/SceneBuilder.streetBounds.width)<0.00001
}), let mask = street.multiply.contents as? NSImage, let rep = mask.representations.first as? NSBitmapImageRep {
    let uv = street.multiply.contentsTransform
    func roadValue(_ x:CGFloat,_ z:CGFloat) -> CGFloat {
        let col = Int((x*uv.m11+uv.m41)*CGFloat(rep.pixelsWide))
        let row = Int((z*uv.m22+uv.m42)*CGFloat(rep.pixelsHigh))
        return rep.colorAt(x:col,y:row)?.usingColorSpace(.sRGB)?.redComponent ?? -1
    }
    verify((0.4...0.85).contains(roadValue(-84,-45)),"Event Plaza deck shade over driveway")
    verify((0.4...0.85).contains(roadValue(0,-166.5)) && roadValue(24,-166.5)>0.93,"Bridge shade at road level")
} else { verify(false,"Street shadow map available") }
let cam = SceneBuilder.makeCamera()
scene.rootNode.addChildNode(cam)
let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
renderer.scene = scene
renderer.pointOfView = cam
func shot(_ name: String, _ pos: V3, yaw: Float, pitch: Float = 0, worldSpace: Bool = false) {
    cam.simdPosition = worldSpace ? pos : V3(tw(pos.x, pos.z), pos.y, zw(pos.x, pos.z))
    SceneBuilder.syncEntranceDoors(root:scene.rootNode,eye:cam.simdPosition)
    SceneBuilder.syncEastGates(world,root:scene.rootNode,eye:cam.simdPosition)
    cam.simdEulerAngles = V3(pitch, yaw, 0)
    let image = renderer.snapshot(atTime: 0, with: CGSize(width: 1280, height: 800), antialiasingMode: .multisampling4X)
    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    if name == "tower-elevation" || name == "tower-braces" || name == "east-cover" {
        // Fixed camera patches on one pyramid and inside the opening.
        // Mean sRGB brightness, not physical luminance. Allow for different GPUs.
        func brightness(_ x:Int,_ y:Int) -> CGFloat {
            var sum:CGFloat = 0
            for j in -24...24 {
                for i in -24...24 {
                    guard let c = rep.colorAt(x:x+i,y:y+j)?.usingColorSpace(.sRGB) else { continue }
                    sum += 0.2126*c.redComponent+0.7152*c.greenComponent+0.0722*c.blueComponent
                }
            }
            return sum/2401
        }
        if name == "east-cover" {
            // Paired samples either side of the East 1 utility junction.
            let slab = brightness(204,580), lid = brightness(533,580)
            let cross = brightness(533,337)
            print("East slab and two steel plate brightness samples",slab,lid,cross)
            verify(slab>0.59 && slab<0.92 && slab-max(lid,cross)>0.06 && min(lid,cross)>0.35,
                   "Both service runs distinguishable from pale slab")
        } else if name == "tower-braces" {
            let glazing = brightness(622,307)
            print("Tower centre pier glass brightness",glazing)
            verify(glazing>0.19 && glazing<0.40,"Recessed tower glazing stays shaded")
        } else {
            let tip = brightness(365,155), base = brightness(422,355), opening = brightness(640,250)
            print("Tower upper, lower and recess brightness",tip,base,opening)
            verify(tip>0.54 && tip<0.86 && tip-base>0.08 && base-opening>0.06,"Cladding daylight gradient and shaded opening")
        }
    }
    if name.hasPrefix("east-") || name.hasPrefix("garden-") || name.hasPrefix("court-") || name.hasPrefix("street-") || name.hasPrefix("eastway-") || name.hasPrefix("north-") || name.hasPrefix("galleria-") || name.hasPrefix("hall-") || name == "entrance-hall" || name.hasPrefix("plaza-") || name.hasPrefix("tower-") || name.hasPrefix("rooftop-") || name.hasPrefix("west-hall-") || name.hasPrefix("west-upper-") || name == "west-combined" || name == "west2-lookout" {
        // Metal substitutes magenta on material compilation failure.
        var missing = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 16) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 16) {
                if let c = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                   c.redComponent > 0.7 && c.greenComponent < 0.13 && c.blueComponent > 0.7 { missing += 1 }
            }
        }
        verify(missing == 0,"Materials rendered in "+name)
    }
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
for (name, image) in [("Conference Room 703", "room703"), ("Speaker Room 7-5", "speaker-5"), ("Cloakroom 7F", "cloak7")] {
    let dest = world.teleports.first { $0.name == name }!
    shot(image, dest.pos + V3(7.4, Player.eye, -3.4), yaw: dest.yaw, pitch: dest.pitch)
}
shot("room701", V3(38.9, 45.13, -39.95), yaw: -2.01, pitch: 0.04)
shot("office721", V3(28.56, 45.13, -32.96), yaw: 0.5, pitch: -0.1)
shot("speaker-1", V3(-21.26, 45.13, 23.9), yaw: .pi / 2, pitch: -0.1)
shot("speaker-10", V3(-21.26, 45.13, -25), yaw: .pi / 2, pitch: -0.1)
for dest in world.teleports where ["Conference Room 605","Conference Room 609"].contains(dest.name) {
    shot("room" + dest.name.suffix(3), dest.pos + V3(7.4, Player.eye, -3.4), yaw: dest.yaw, pitch: dest.pitch)
}
shot("reception-rear",V3(76,Player.eye,-28.5),yaw:0,pitch:0.12)
shot("reception-stage",V3(76,Player.eye+0.8,-63.7),yaw:.pi,pitch:0.08)
shot("reception-side",V3(60.5,Player.eye,-59),yaw:-2.48,pitch:0.14)
shot("room101",V3(80,Player.eye,-2.96),yaw:-1.97,pitch:-0.12)
shot("room102",V3(62.3,Player.eye,-3.86),yaw:-1.94,pitch:-0.09)
shot("room103",V3(53,Player.eye,0.79),yaw:-2,pitch:-0.21)
shot("room104",V3(51.16,Player.eye,5.48),yaw:-2.08,pitch:-0.15)
shot("foyer1",V3(51.5,Player.eye,-9.4),yaw:-1.56,pitch:0.02)
shot("cloak1",V3(54,Player.eye,-9),yaw:-2.92,pitch:0.05)
shot("lobby6", V3(-16.8,36.73,9.55),yaw:-0.19,pitch:-0.08)
shot("support6", V3(36.86,36.73,13.74),yaw:0,pitch:0.15)
shot("office621", V3(40.25,36.73,12.6),yaw:3.03,pitch:-0.13)
shot("office623", V3(-22.37,36.73,25.55),yaw:2.66,pitch:-0.13)
shot("room601", V3(21.6, 36.73, -24.1), yaw: 1.1, pitch: -0.14)
shot("room602", V3(9.15, 36.73, -24.4), yaw: -1, pitch: -0.14)
shot("room603", V3(7.3, 36.73, -24.4), yaw: 1, pitch: -0.14)
shot("room604", V3(-5.1, 36.73, -24.4), yaw: -1, pitch: -0.14)
shot("room606", V3(-4.4, 36.73, -15.7), yaw: -2.34, pitch: -0.15)
shot("room607", V3(20.1, 36.73, -1.99), yaw: 2.04, pitch: -0.15)
shot("room608", V3(-4.35, 36.73, 8.8), yaw: -0.9, pitch: -0.15)
shot("room610", V3(-5.2, 36.73, 17.4), yaw: -2, pitch: -0.1)
shot("room801", V3(3.42, 54.18, 17.55), yaw: -2.1, pitch: -0.17)
shot("room802", V3(3.72, 54.18, 27.64), yaw: -2.17, pitch: -0.1)
shot("room803", V3(2.2, 54.18, 27.13), yaw: 2.72, pitch: -0.22)
shot("room804", V3(-22.9, 54.18, -5.22), yaw: 1.36, pitch: -0.14)
shot("room805", V3(-22.9, 54.18, -1.13), yaw: .pi / 2, pitch: -0.15)
shot("conference-rear", V3(auditorium.pos.x + 7.4, auditorium.pos.y + Player.eye, auditorium.pos.z - 3.4),
     yaw: auditorium.yaw, pitch: auditorium.pitch)
shot("conference-stage", V3(-4.8, 44.3 + Player.eye, -3.4), yaw: -.pi / 2, pitch: 0.12)
shot("conference-centre", V3(25.65, 49.4, -3.4), yaw: .pi / 2, pitch: -0.12)
shot("conference-side", V3(6.94, 43.55 + Player.eye, -7.5), yaw: 1.84, pitch: 0.08)
for (i, dest) in annexStops.enumerated() {
    shot("east-\(i + 7)", dest.pos + V3(0, Player.eye, 0), yaw: dest.yaw, pitch: dest.pitch)
}
shot("east-link", V3(570, Player.eye, -3.5), yaw: -.pi / 2, pitch: 0.13)
func lotShot(_ name:String,_ u:Float,_ v:Float,_ y:Float,_ yaw:Float,_ pitch:Float) {
    let p = EastLot.point(u,v)
    shot("east-lot-"+name,V3(p.x,y,p.y),yaw:yaw,pitch:pitch,worldSpace:true)
}
lotShot("overview",73,224,182,-0.55,-0.65)
lotShot("link",7,15.5,Player.eye,1.02,0.18)
lotShot("pier",143,-61,Player.eye,-1.04,-0.06)
lotShot("aisle",34,-3,Player.eye,-0.55,0)
lotShot("gate",34,-2,Player.eye,1.02,0.06)
lotShot("water",139,-9,Player.eye,-2.125,-0.08)
lotShot("cars",51,19,Player.eye,0.26,-0.07)
lotShot("service",11,78,Player.eye,-0.55,0.035)
shot("east-7-gates",V3(636,Player.eye,-104),yaw:0.12,pitch:0.11,worldSpace:true)
shot("east-7-c",V3(591,Player.eye,-73),yaw:1.56,pitch:0.16,worldSpace:true)
for gate in world.freightGates where gate.name == "東8-B" {
    for (state,distance) in [("closed",Float(18)),("lifting",10),("open",-3.8)] {
        let p = gate.point(0,distance)
        shot("east-8-"+state,V3(p.x,Player.eye,p.y),yaw:gate.yaw+(distance<0 ? .pi : 0),pitch:0.16,worldSpace:true)
    }
}
shot("east-7-ridge", V3(634,Player.eye,-122), yaw:3.14, pitch:0.49,worldSpace:true)
shot("east-8-slope", V3(581,Player.eye,60), yaw:0.32, pitch:0.25,worldSpace:true)
shot("annex-roofs", V3(598,72,150), yaw:-0.12, pitch:-0.47,worldSpace:true)
shot("east-7-wide", V3(588, Player.eye, -28), yaw: -0.65, pitch: 0.14)
for (i, dest) in world.teleports.filter({ $0.name.hasPrefix("South Hall ") }).enumerated() {
    shot("south-hall-\(i + 1)", dest.pos + V3(0, Player.eye, 0), yaw: dest.yaw, pitch: dest.pitch)
}
shot("south-five-corridor",V3(-80.62,south5+Player.eye,391.8),yaw:-1.93,pitch:0.025,worldSpace:true)
shot("south-meeting-5",V3(-74.35,south5+Player.eye,396.18),yaw:1.12,pitch:-0.095,worldSpace:true)
shot("south-meeting-6",V3(-67.98,south5+Player.eye,395.85),yaw:1.31,pitch:-0.08,worldSpace:true)
shot("south-five-stairs",V3(-90.91,u+Player.eye,395.35),yaw:-1.34,pitch:0.2,worldSpace:true)
shot("south-four-rooms",V3(-57.7,u+Player.eye,387.2),yaw:2.94,pitch:0.045,worldSpace:true)
shot("south-meeting-1",V3(-73.2,u+Player.eye,395.2),yaw:-1.69,pitch:-0.16,worldSpace:true)
shot("south-meeting-3",V3(-35.65,u+Player.eye,395.68),yaw:1.56,pitch:-0.15,worldSpace:true)
shot("south-frame",V3(-48,u+Player.eye,281),yaw:2.72,pitch:0.79,worldSpace:true)
shot("south-grid",V3(-48,Player.eye,281),yaw:2.72,pitch:0.79,worldSpace:true)
shot("south-roofs", V3(32, 140, 454), yaw: 0.55, pitch: -0.65)
for (i, dest) in world.teleports.filter({ $0.name.hasPrefix("West Hall ") }).enumerated() {
    shot("west-hall-\(i + 1)", dest.pos + V3(0, Player.eye, 0), yaw: dest.yaw, pitch: dest.pitch)
}
shot("rooftop-west3-in",V3(29,u+Player.eye,73),yaw:2.356,pitch:0.1,worldSpace:true)
shot("rooftop-west3-out",V3(19,u+Player.eye,83),yaw:-0.785,pitch:0.1,worldSpace:true)
shot("rooftop-west4-in",V3(-21.7,u+Player.eye,143.53),yaw:0.785,pitch:0.11,worldSpace:true)
shot("rooftop-west4-out",V3(-29.3,u+Player.eye,135.9),yaw:-2.356,pitch:0.11,worldSpace:true)
shot("rooftop-landing",V3(40,u+Player.eye,66),yaw:2.22,pitch:0.12,worldSpace:true)
shot("rooftop-return",V3(9,u+Player.eye,80),yaw:-1.25,pitch:0.17,worldSpace:true)
if let lens = cam.camera {
    let previous = lens.fieldOfView
    lens.fieldOfView = 10
    shot("rooftop-plaza-axis",V3(0.8,d+Player.eye,-100),yaw:.pi,pitch:0.074,worldSpace:true)
    lens.fieldOfView = previous
}
shot("rooftop-floor",roofArrival.pos+V3(0,Player.eye,0),yaw:roofArrival.yaw,pitch:roofArrival.pitch)
shot("rooftop-promenade",V3(-82,u+0.6+Player.eye,86),yaw:-2.73,pitch:0.06,worldSpace:true)
if let i = world.teleports.firstIndex(where: { $0.name == "West 2 Shutters" }) {
    print("West shutters startArea",i+1)
    let t = world.teleports[i]
    shot("west-hall-open",t.pos+V3(0,Player.eye,0),yaw:t.yaw,pitch:t.pitch,worldSpace:true)
    world.setWestShutters(closed:true,player:t.pos)
    SceneBuilder.syncWestShutters(world,root:scene.rootNode)
    shot("west-hall-closed",t.pos+V3(0,Player.eye,0),yaw:t.yaw,pitch:t.pitch,worldSpace:true)
    shot("west-hall-reverse",V3(33,Player.eye,161),yaw:1.95,pitch:0.18,worldSpace:true)
    shot("west-hall-glass",V3(-4,Player.eye,165),yaw:-1.78,pitch:0.46,worldSpace:true)
    world.setWestShutters(closed:false,player:t.pos)
    SceneBuilder.syncWestShutters(world,root:scene.rootNode)
} else { verify(false,"West 2 shutters destination") }
shot("west-hall-passage",V3(8.3,Player.eye,148.7),yaw:3.02,pitch:0.025)
shot("west-hall-crossing",V3(7.6,Player.eye,173.9),yaw:-1.96,pitch:0.09)
shot("west-hall-yard",V3(8,Player.eye,211),yaw:0,pitch:0.15)
shot("west-office-1f",V3(45.7,Player.eye,91.15),yaw:3.0,pitch:-0.12)
shot("west-end-office",V3(-2.1,Player.eye,151.8),yaw:0.32,pitch:0.085)
shot("rooftop-reflector",V3(-62,u+Player.eye,96),yaw:2.12,pitch:0.16,worldSpace:true)
shot("rooftop-pavilion",V3(-47,u+Player.eye,99),yaw:-2.356,pitch:0.18,worldSpace:true)
shot("rooftop-screen",V3(-45,u+Player.eye,109.79),yaw:-1.57,pitch:0.05,worldSpace:true)
shot("rooftop-lantern",V3(-44,u+10,101),yaw:-2.42,pitch:-0.41,worldSpace:true)
shot("rooftop-frame",V3(-69,u+Player.eye,98),yaw:2.23,pitch:0.24,worldSpace:true)
shot("rooftop-gallery-inside",V3(-18,u+Player.eye,138),yaw:1.69,pitch:0.74,worldSpace:true)
shot("rooftop-gallery",V3(-47,u+Player.eye,128),yaw:-2.06,pitch:0.24)
shot("rooftop-eaves-corner",V3(-25,u+Player.eye,75),yaw:-2.31,pitch:0.39,worldSpace:true)
shot("rooftop-eaves-high",V3(-25,32,89),yaw:-2.2,pitch:-0.48,worldSpace:true)
shot("rooftop-glass",V3(-33,u+Player.eye,93),yaw:-2.04,pitch:0.26)
shot("rooftop-overview",V3(-124,119,89),yaw:-1.80,pitch:-0.91,worldSpace:true)
shot("west-combined",V3(89,u+Player.eye,188),yaw:0.80,pitch:0.21)
shot("west-upper-frame",V3(75,u+Player.eye,119),yaw:2.8,pitch:0.87)
shot("west-upper-outlets",V3(29,u+Player.eye,186),yaw:-2.42,pitch:0.58,worldSpace:true)
shot("west-upper-aisle",V3(-23,u+Player.eye,187),yaw:-1.03,pitch:0.25,worldSpace:true)
shot("west-upper-mitre",V3(83,u+Player.eye,180),yaw:-2.36,pitch:0.44,worldSpace:true)
shot("west-upper-wall",V3(29,u+Player.eye,167),yaw:-2.74,pitch:0.19)
shot("west2-lookout",V3(-63,Player.eye,185),yaw:-0.72,pitch:0.17)
shot("west1-lookout",V3(71,Player.eye,169),yaw:0.81,pitch:0.29)
shot("west1-shutter",V3(81,Player.eye,123),yaw:-1.86,pitch:0.24)
shot("west2-steel",V3(-46,Player.eye,87),yaw:2.88,pitch:0.76)
shot("west4-office",V3(22.48,u+Player.eye,144.3),yaw:1.25,pitch:-0.15)
shot("west3-meeting",V3(45.8,u+Player.eye,121),yaw:0.18,pitch:-0.14)
shot("west2-room",V3(49.25,d+Player.eye,113.65),yaw:-2.56,pitch:-0.12,worldSpace:true)
shot("west2-gallery",V3(-28.2,d+Player.eye,142.7),yaw:0.55,pitch:-0.04,worldSpace:true)
shot("west2-hall",V3(72,Player.eye,119),yaw:2.04,pitch:0.28,worldSpace:true)
shot("west5-room",V3(25.4,fifth+Player.eye,148.4),yaw:-2.03,pitch:-0.13,worldSpace:true)
shot("west5-corridor",V3(47.45,fifth+Player.eye,114),yaw:.pi,pitch:-0.04,worldSpace:true)
shot("west5-stairs",V3(8,u+Player.eye,144),yaw:.pi,pitch:0.16,worldSpace:true)
shot("rooftop-west-cap",V3(-52,37,121),yaw:-2.43,pitch:-0.105,worldSpace:true)
shot("west-roofs", V3(185, 139, 243), yaw: 0.91, pitch: -0.65)
shot("west-landing-pair",V3(15,Player.eye,124),yaw:-3,pitch:0.18)
// Approximate the elevated wide-angle venue photograph. Restore the
// normal player projection for the rest of the regression views.
if let lens = cam.camera {
    let original = lens.fieldOfView
    lens.fieldOfView = 77
    shot("west-photo",V3(8,8.6,85.9),yaw:.pi,pitch:0)
    lens.fieldOfView = original
}
shot("west-wide", V3(8, 4.6, 91), yaw: .pi, pitch: 0.1)
shot("hall-media-west3",V3(21,u+Player.eye,102),yaw:-2.14,pitch:0.35,worldSpace:true)
shot("hall-media-west4",V3(13,u+Player.eye,120),yaw:2.62,pitch:0.34,worldSpace:true)
shot("hall-media-east1",V3(269,d+Player.eye,-4),yaw:-2.58,pitch:-0.03,worldSpace:true)
shot("west-marker",V3(15,1.58,101),yaw:-1.97,pitch:0.42)
shot("west-display",V3(8,1.58,116),yaw:.pi,pitch:0.36)
shot("west-reverse",V3(8,10,125),yaw:0,pitch:0.02)
shot("coffee-bucks",streetPos(21.6,10.45,Player.eye),yaw: -3 * .pi/4,pitch:0.13)
shot("curry-and-curry",V3(456.65,d+Player.eye,-16.9),yaw:0,pitch:0.12)
shot("street-arch",streetPos(61,10.7,Player.eye),yaw: -3 * .pi/4,pitch:0.094)
shot("street-glazing",streetPos(61,20,Player.eye),yaw: -1.75,pitch:-0.09)
shot("street-aisle",streetPos(24,12.5,Player.eye),yaw: -.pi/4)
shot("north-outside",streetPos(18,43,d+Player.eye),yaw:-0.51,pitch:-0.08,worldSpace:true)
shot("north-flights",streetPos(25,59,21),yaw:0.64,pitch:-0.82,worldSpace:true)
shot("north-doors",streetPos(23,31,d+Player.eye),yaw:-2.72,pitch:-0.07,worldSpace:true)
shot("north-lockers",streetPos(6,31,d+Player.eye),yaw: -3 * .pi/4,pitch:-0.09,worldSpace:true)
shot("street-lift",streetPos(14,1.7,Player.eye),yaw:3 * .pi/4,pitch:0.045)
if let landing = world.teleports.first(where:{$0.name=="Restaurant Street Access"}) {
    shot("street-transfer",landing.pos+V3(0,Player.eye,0),yaw:landing.yaw,pitch:landing.pitch,worldSpace:true)
}
shot("street-stairs",streetPos(26,6,Player.eye),yaw:3 * .pi/4,pitch:0.24)
shot("street-down",streetPos(1.5,5.95,d+Player.eye),yaw: -.pi/4,pitch:-0.32)
for (i,venue) in streetVenues.enumerated() {
    let (_,t,w,_) = venue
    let yaw:Float = w > 12 ? -3 * .pi/4 : .pi/4
    shot("street-front-\(i)",streetPos(t-4,12.5,Player.eye),yaw:yaw+(w > 12 ? 0.94 : -0.94),pitch:0.14)
    shot("street-room-\(i)",streetPos(t,w+(w > 12 ? 1 : -1),Player.eye),yaw:yaw,pitch:-0.1)
}
shot("north-roof",V3(178,42,-43),yaw:0.96,pitch:-0.67,worldSpace:true)
shot("north-aisle",V3(124.485,d+Player.eye,-51.535),yaw:-0.87,pitch:0.055,worldSpace:true)
shot("north-concourse",V3(125.5,d+1.58,-44.5),yaw: -.pi/4,pitch:0.075,worldSpace:true)
shot("north-fold",V3(135,d+1.58,-56),yaw: -0.93,pitch:0.28,worldSpace:true)
shot("north-turn",V3(149,d+1.58,-71),yaw: -1.54,pitch:0.065,worldSpace:true)
shot("north-return",V3(154,d+1.58,-75),yaw: 3 * .pi/4,pitch:0.08,worldSpace:true)
shot("west-approach",V3(62.4,d+1.58,23.4),yaw: 3 * .pi/4,pitch:0.04,worldSpace:true)
shot("west-diagonal",V3(53,d+1.58,34),yaw: 3 * .pi/4,pitch:0.075,worldSpace:true)
shot("west-rise",V3(55.5,d+1.58,37),yaw: 2.73,pitch:0.26,worldSpace:true)
shot("west-rise-top",V3(38,u+1.58,63.7),yaw: -0.65,pitch:-0.18,worldSpace:true)
shot("west-window",V3(27,d+1.58,57),yaw: -0.78,pitch:0.07,worldSpace:true)
shot("west-atrium", V3(8, 1.58, 88), yaw: .pi, pitch: 0.17)
shot("hall-atrium-stairs",V3(8,1.58,132),yaw:-2.17,pitch:0.24)
shot("hall-atrium-descent",V3(24,7.18,139.35),yaw:1.57,pitch:-0.5)
shot("hall-atrium-flights",V3(8,1.58,121),yaw:.pi,pitch:0.15)
shot("hall-arrival-head",V3(32,d+1.58,70.5),yaw:2.58,pitch:-0.26)
shot("hall-arrival-foot",V3(16,1.58,90),yaw:-0.78,pitch:0.24)
shot("hall-arrival-rest",V3(30.56,4.38,79.69),yaw:2.36,pitch:-0.22)
shot("hall-atrium-rack",V3(25,7.7,100),yaw:-2.24,pitch:0.55)
shot("hall-atrium-stringer",V3(-2,1.58,94),yaw:2.55,pitch:0.46)
shot("hall-atrium-roof", V3(8,1.58,107.3), yaw: .pi, pitch: 1.57)
shot("hall-atrium-inlay", V3(8,21,107.3), yaw: .pi, pitch: -1.57)
shot("hall-atrium-stone", V3(15,1.58,100.3), yaw: 0.8, pitch: -1.08)
shot("west-mosaic", V3(8, 11, 86), yaw: .pi, pitch: -0.46)
shot("west-balcony", V3(19, d + 1.58, 76), yaw: 2.36, pitch: 0.07)
shot("west-glass", V3(8, 1.58, 107.3), yaw: .pi, pitch: 1.34)
shot("west-landing",V3(-9.695,14.97,122.5),yaw:.pi,pitch:0.17)
shot("hall-long-foot",V3(-9.695,1.58,92),yaw:.pi,pitch:0.28)
shot("hall-long-landing",V3(-11.305,u+1.58,131),yaw:0,pitch:-0.33)
shot("hall-long-side",V3(3,1.58,105),yaw:2.01,pitch:0.38)
shot("hall-gallery-rail",V3(13,u+Player.eye,130),yaw:0.57,pitch:-0.35)
shot("hall-gallery-window",V3(13,u+Player.eye,85.55),yaw:1.57,pitch:0.12)
shot("hall-gallery-core",V3(0,u+Player.eye,132),yaw:-2.97,pitch:0.12)
shot("west-gallery", V3(38, u + 1.58, 100), yaw: -3.14, pitch: 0.08)
shot("portal-under",V3(15,d+Player.eye,0),yaw:-.pi/2,pitch:0.41,worldSpace:true)
shot("portal-frame",V3(17.7,d+Player.eye,-6),yaw:-2.25,pitch:0.38,worldSpace:true)
shot("portal-angle",V3(9.6,d+Player.eye,-9.8),yaw:-2.1,pitch:0.15,worldSpace:true)
shot("portal-front",V3(9.4,d+Player.eye,0),yaw:-.pi/2,pitch:0.19,worldSpace:true)
shot("portal-closed",V3(26.4,d+Player.eye,-5.75),yaw:-.pi/2,pitch:0.12,worldSpace:true)
shot("portal-opening",V3(28.6,d+Player.eye,-5.75),yaw:-.pi/2,pitch:0.04,worldSpace:true)
shot("portal-open",V3(30.45,d+Player.eye,-5.75),yaw:-.pi/2,pitch:0,worldSpace:true)
shot("portal-return",V3(35.1,d+Player.eye,-5.75),yaw:.pi/2,pitch:0,worldSpace:true)
shot("portal-doors",V3(26.4,d+Player.eye,-9.8),yaw:-2.42,pitch:0.09,worldSpace:true)
shot("portal-ridge",V3(36.8,d+Player.eye,0),yaw:-.pi/2,pitch:0.74,worldSpace:true)
shot("portal-glazing",V3(48.4,d+Player.eye,-5),yaw:1.91,pitch:0.38,worldSpace:true)
shot("portal-stays",V3(16.5,18.3,-12.9),yaw:-2.1,pitch:-0.05,worldSpace:true)
shot("portal-seam",V3(46,29,-1.5),yaw:0,pitch: -.pi/2,worldSpace:true)
shot("portal-vestibule",V3(46,d+Player.eye,3),yaw:1.39,pitch:0.23,worldSpace:true)
shot("portal-plan",V3(20,33,0),yaw:0,pitch: -.pi/2,worldSpace:true)
shot("yagura-road",V3(-29,2.35,-172),yaw:-2.22,pitch:0.025,worldSpace:true)
shot("yagura-pier",V3(-14,Player.eye,-159),yaw:-2.07,pitch:0.045,worldSpace:true)
shot("yagura-grade",V3(9,Player.eye,-202.4),yaw:1.47,pitch:0.115,worldSpace:true)
shot("bridge-shadow",V3(0.6,d+23,-180),yaw:.pi,pitch:-1.49,worldSpace:true)
shot("plaza-shelter",V3(-44,d+Player.eye,-108),yaw:.pi,pitch:0.09,worldSpace:true)
shot("plaza-platform",V3(-154,13+Player.eye,-175.15),yaw:.pi/2,pitch:0.14,worldSpace:true)
shot("plaza-platform-gates",V3(-178.8,13+Player.eye,-175.16),yaw:-0.52,pitch:0.02,worldSpace:true)
shot("plaza-platform-end",V3(-136,16.3,-175.15),yaw:.pi/2,pitch:-0.07,worldSpace:true)
shot("plaza-2a",V3(-124.35,d+Player.eye,-152.64),yaw:.pi/2,pitch:-0.19,worldSpace:true)
shot("plaza-1a",V3(-146.5,Player.eye,-197.5),yaw:-.pi/2,pitch:0.23,worldSpace:true)
shot("plaza-2a-side",V3(-142,5,-138.8),yaw:-0.43,pitch:0.01,worldSpace:true)
shot("plaza-station",V3(-123.5,d+Player.eye,-171),yaw:.pi,pitch:0.05,worldSpace:true)
shot("plaza-station-return",V3(-41,d+Player.eye,-93.5),yaw:0.76,pitch:0.07,worldSpace:true)
shot("plaza-corner",V3(-26,d+Player.eye,-110),yaw:2.1,pitch:-0.12,worldSpace:true)
shot("plaza-corner-under",V3(-34,1.8,-101),yaw:0.15,pitch:0.83,worldSpace:true)
shot("plaza-corner-event",V3(-43,d+Player.eye,-42),yaw:-2.21,pitch:-0.09,worldSpace:true)
shot("plaza-corner-plan",V3(0.6,d+89,-70.2),yaw:.pi,pitch:-1.569,worldSpace:true)
shot("plaza-boards",V3(1.6,d+Player.eye,-42),yaw:-2.54,pitch:0.02,worldSpace:true)
shot("plaza-approach",V3(0.8,d+Player.eye,-92),yaw:.pi,pitch:0.075,worldSpace:true)
shot("plaza-wells",V3(0.6,d+43,-70.2),yaw:.pi,pitch:-1.56,worldSpace:true)
shot("plaza-screen",V3(3.4,d+1.58,-89),yaw:-2.55,pitch:-0.14,worldSpace:true)
shot("plaza-daylight",V3(1.6,1.82,-75.5),yaw:-1.48,pitch:0.52,worldSpace:true)
shot("plaza-crossing",V3(-20,d+1.58,-70.2),yaw:-1.57,pitch:-0.04,worldSpace:true)
shot("plaza-shadow",V3(0.8,d+27,-95),yaw:.pi,pitch:-1.51,worldSpace:true)
shot("bridge-stays",V3(8.2,d+Player.eye,-145),yaw:-2.86,pitch:-0.23,worldSpace:true)
shot("yagura-lane",V3(8.9,d+Player.eye,-149),yaw:.pi,pitch:0.085)
shot("yagura-shelter",V3(-7.9,d+Player.eye,-201),yaw:.pi,pitch:0.17)
shot("yagura-span",V3(34,14,-137),yaw:0.74,pitch:-0.12)
shot("tower-crown-plan",V3(0.8,159,0),yaw:0,pitch: -.pi/2,worldSpace:true)
shot("tower-crown-oblique",V3(91,86,-103),yaw:2.422,pitch:-0.24,worldSpace:true)
shot("tower-crown-bay",V3(0.8,58,-83),yaw:.pi,pitch:-0.025,worldSpace:true)
verify(scene.rootNode.childNodes.filter { $0.name?.hasPrefix("Terminal marking ") == true }.count == 5,"Driveway road paint")
shot("plaza-ariake-water",V3(-216,4,-94),yaw:-1.98,pitch:0.12,worldSpace:true)
shot("plaza-ariake-deck",V3(-132,7.18,-67.5),yaw:-1.57,pitch:0.05,worldSpace:true)
shot("plaza-ariake-bridge",V3(-91,7.18,-67.5),yaw:1.57,pitch:0.02,worldSpace:true)
shot("plaza-ariake-street",V3(-107,1.58,-44),yaw:1.07,pitch:0.11,worldSpace:true)
shot("plaza-ariake-air",V3(-179,73,-79),yaw:-1.77,pitch:-0.96,worldSpace:true)
shot("plaza-ariake-lounge",V3(-134,4.38,-84),yaw:0.98,pitch:0,worldSpace:true)
shot("plaza-ariake-pier",V3(-186,1.58,-41.5),yaw:-1.57,pitch:0.07,worldSpace:true)
shot("plaza-ariake-lift",V3(-131,7.18,-71.5),yaw:1.57,pitch:0,worldSpace:true)
shot("plaza-court",V3(-53,d+1.58,-56),yaw:2.08,pitch:0.13,worldSpace:true)
shot("court-below",V3(-79,1.58,-47),yaw:-1.57,pitch:0.31,worldSpace:true)
if let view = world.teleports.first(where: { $0.name == "Garden Directory" }) {
    shot("garden-directory",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("garden-media-deck",V3(-86,d+Player.eye,-135),yaw:.pi,pitch:-0.1,worldSpace:true)
shot("garden-media-edge",V3(-103,Player.eye,-114.8),yaw:-1.68,pitch:0.2,worldSpace:true)
shot("garden-media-base",V3(-95,Player.eye,-118),yaw:-2.15,pitch:0.05,worldSpace:true)
shot("court-bridge",V3(-99,d+1.58,-67.5),yaw:-1.57,worldSpace:true)
shot("plaza-frontage",V3(-116,6.4,-49),yaw:-2.038,pitch:0.16,worldSpace:true)
shot("plaza-service-roof",V3(-93,24,-57),yaw:-2.48,pitch:-0.30,worldSpace:true)
shot("plaza-service-bays",V3(-70,d+Player.eye,-35),yaw:-2.82,pitch:0.12,worldSpace:true)
shot("plaza-service-approach",eventNorth.pos+V3(0,Player.eye,0),yaw:eventNorth.yaw,pitch:eventNorth.pitch,worldSpace:true)
shot("plaza-lanes",V3(-107,Player.eye,-45),yaw:-1.57,pitch:0.08,worldSpace:true)
shot("plaza-exit",V3(-92,Player.eye,-43.2),yaw:1.57,pitch:-0.15,worldSpace:true)
shot("plaza-overlook",overlook.pos+V3(0,Player.eye,0),yaw:overlook.yaw,pitch:overlook.pitch,worldSpace:true)
shot("plaza-shuttle",V3(-89,Player.eye,-52),yaw:-0.89,pitch:0.03,worldSpace:true)
shot("plaza-palms",V3(-121,Player.eye,-81),yaw:-2.19,pitch:0.205,worldSpace:true)
shot("plaza-drive",V3(-124,6,-82),yaw:-2.18,pitch:0.11,worldSpace:true)
shot("plaza-garden",V3(-52,81,-116),yaw:0,pitch:-1.37,worldSpace:true)
shot("plaza-garden-path",V3(-72,Player.eye,-130.32),yaw:-1.53,pitch:0.055,worldSpace:true)
shot("plaza-garden-deck",V3(-93,7.18,-155),yaw:-2.27,pitch:0.04,worldSpace:true)
shot("tower-approach", V3(0.8, d + 1.58, -163), yaw: .pi, pitch: 0.14)
shot("tower-soffit",V3(0.8,d+1.58,-41),yaw:.pi,pitch:0.78,worldSpace:true)
shot("tower-diamond",V3(0.8,d+1.58,0),yaw:.pi,pitch:1.57,worldSpace:true)
shot("tower-lamps",V3(0.8,d+1.58,-69),yaw:.pi,pitch:0.74,worldSpace:true)
shot("tower-canopy", V3(0.8,d+1.58,-112),yaw:.pi,pitch:0.24)
shot("tower-front", V3(0.8,d+1.58,-126),yaw:.pi,pitch:0.21)
if let lens = cam.camera {
    let original = lens.fieldOfView
    lens.fieldOfView = 39
    shot("tower-waterfront",V3(-80,26,0),yaw: -.pi/2,pitch:0.37,worldSpace:true)
    shot("tower-escalator-face",V3(80,26,0),yaw: .pi/2,pitch:0.37,worldSpace:true)
    shot("tower-west-halls",V3(0.8,26,80),yaw:0,pitch:0.37,worldSpace:true)
    lens.fieldOfView = 14.32
    shot("tower-recess",V3(0.8,d+1.58,-139),yaw:.pi,pitch:0.34,worldSpace:true)
    lens.fieldOfView = 15
    shot("tower-reflection",V3(0.8,d+Player.eye,-100),yaw:.pi,pitch:0.446,worldSpace:true)
    shot("tower-reflection-side",V3(12,d+Player.eye,-100),yaw:2.966,pitch:0.446,worldSpace:true)
    lens.fieldOfView = 36
    shot("tower-letters",V3(8,34,-42),yaw:2.45,pitch:0.04,worldSpace:true)
    lens.fieldOfView = 25
    shot("tower-fold",V3(0.8,d+1.58,-86),yaw:.pi,pitch:0.589,worldSpace:true)
    lens.fieldOfView = 26
    shot("tower-pier-fittings",V3(-17,d+1.58,-52),yaw:2.87,pitch:0.29,worldSpace:true)
    lens.fieldOfView = 29
    shot("tower-braces",V3(17,d+1.58,-75),yaw:-2.98,pitch:0.205,worldSpace:true)
    lens.fieldOfView = original
}
shot("tower-brace-return",V3(-16,d+Player.eye,-67),yaw:2.96,pitch:0.221,worldSpace:true)
shot("tower-glass-piers",pierView.pos+V3(0,Player.eye,0),yaw:pierView.yaw,pitch:pierView.pitch,worldSpace:true)
shot("tower-vestibule",V3(35.5,d+Player.eye,-22.4),yaw:1.57,pitch:0.02,worldSpace:true)
shot("tower-pier",V3(40,d+1.58,-32),yaw:2.41,pitch:0.35,worldSpace:true)
shot("tower-elevation",V3(0.8,d+Player.eye,-100),yaw:.pi,pitch:0.297,worldSpace:true)
shot("tower-bay",V3(0.8,30,-62),yaw:.pi,pitch:0.33,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="Plaza Directory"}) {
    let view = world.teleports[i]
    print("Directory startArea",i+1)
    shot("plaza-directory",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("plaza-directory-map",V3(0.8,d+Player.eye,-10.65),yaw:.pi,pitch:-0.04,worldSpace:true)
shot("plaza-directory-rail",V3(6.9,d+Player.eye,-10.7),yaw:2.18,pitch:0.12,worldSpace:true)
shot("plaza-directory-aisle",V3(0.8,d+Player.eye,-35),yaw:.pi,pitch:0.055,worldSpace:true)
shot("tower-axis",V3(0.8,d+1.58,-77),yaw:.pi,pitch:0.36,worldSpace:true)
shot("plaza-seating",V3(41,d+1.58,-76),yaw:-2.77,pitch:0.075,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="Plaza LED Display"}) {
    print("LED startArea",i+1)
    let t = world.teleports[i]
    shot("plaza-led",t.pos+V3(0,Player.eye,0),yaw:t.yaw,pitch:t.pitch,worldSpace:true)
}
if let bank = scene.rootNode.childNode(withName:"Plaza LED",recursively:false) {
    SceneBuilder.syncPlazaDisplay(bank,elapsed:15)
    shot("plaza-led-garden",V3(36,d+Player.eye,-52),yaw:.pi,pitch:0.28,worldSpace:true)
    shot("plaza-led-frame",V3(42,d+Player.eye,-44),yaw:2.06,pitch:0.05,worldSpace:true)
    SceneBuilder.syncPlazaDisplay(bank,elapsed:30)
}
shot("plaza-display",V3(27,d+1.58,-60),yaw:-2.76,pitch:0.16,worldSpace:true)
shot("south-upper",V3(-95.35,u+Player.eye,285.5),yaw:-0.54,pitch:0.075,worldSpace:true)
shot("south-four-entry",V3(-95.55,u+Player.eye,340),yaw:-2.54,pitch:0.09,worldSpace:true)
shot("south-upper-landing",V3(-99,u+Player.eye,304),yaw:-1.05,pitch:0,worldSpace:true)
shot("south-office-counter",V3(-88.34,u+Player.eye,260.5),yaw:3.04,pitch:-0.12,worldSpace:true)
shot("south-office",V3(-89.24,u+Player.eye,261.92),yaw:-0.93,pitch:-0.16,worldSpace:true)
shot("south-reception",V3(-97.2,d+Player.eye,222.6),yaw:-2.2,pitch:0.02,worldSpace:true)
shot("south-concourse",V3(-95.2,d+Player.eye,248),yaw:.pi,pitch:0.105,worldSpace:true)
shot("south-one-door",V3(-97,d+Player.eye,318),yaw:-0.73,pitch:0.14,worldSpace:true)
shot("south-gallery-ride",V3(-98.235,d+Player.eye,278),yaw:.pi,pitch:0.27,worldSpace:true)
shot("south-corridor",southStop.pos+V3(0,Player.eye,0),yaw:southStop.yaw,pitch:southStop.pitch,worldSpace:true)
shot("south-belt",V3(-101.935,d+Player.eye,99),yaw:.pi,pitch:-0.19,worldSpace:true)
shot("south-return",V3(-105.6,d+Player.eye,197),yaw:0,pitch:0.02,worldSpace:true)
shot("terrace-approach",V3(-70,d+Player.eye,0),yaw:.pi/2,pitch:0.12,worldSpace:true)
shot("terrace-turn",V3(-103.6,d+Player.eye,-2.2),yaw:.pi,pitch:0.11,worldSpace:true)
shot("terrace-doors",V3(-103.6,d+Player.eye,19.8),yaw:.pi,pitch:0.05,worldSpace:true)
shot("terrace-overhead",V3(-124,36,-25),yaw:-2.47,pitch:-0.68,worldSpace:true)
shot("reception-entry",V3(35.5,1.82,-36),yaw:.pi,pitch:0.045,worldSpace:true)
shot("reception-bank",V3(34.9,1.58,-23.15),yaw:1.64,pitch:0.05,worldSpace:true)
shot("reception-pair",V3(33.1,1.58,20),yaw:1.84,pitch:0.06,worldSpace:true)
shot("conference-ev6",V3(-23.2,35.15+Player.eye,-18.2),yaw:0,pitch:0.02,worldSpace:true)
shot("conference-ev78",V3(-23.1,43.55+Player.eye,18.1),yaw:.pi,pitch:0.02,worldSpace:true)
shot("reception-cabin",V3(24.05,d+Player.eye,-22.4),yaw:1.45,pitch:-0.04,worldSpace:true)
shot("reception-deck-lift",V3(30.9,d+Player.eye,-22.4),yaw:.pi/2,pitch:0.04,worldSpace:true)
shot("reception-spine",V3(35.5,Player.eye,-24),yaw:.pi,pitch:0.02,worldSpace:true)
shot("transfer-stairs",V3(-50.4,1.82,-80.8),yaw:1.16,pitch:0.15,worldSpace:true)
shot("transfer-landing",V3(-63.4,4.34,-83.38),yaw:-2.35,pitch:0.18,worldSpace:true)
shot("transfer-plaza",V3(-56.6,d+Player.eye,-72.8),yaw:0.16,pitch:-0.5,worldSpace:true)
shot("transfer-lift",V3(-40.2,1.82,-115.7),yaw:1.24,pitch:0.13,worldSpace:true)
shot("transfer-lift-deck",V3(-41.47,d+Player.eye,-115.6),yaw:1.01,pitch:0.02,worldSpace:true)
shot("terminal-well",V3(0.61,24,0),yaw:0,pitch: -.pi/2,worldSpace:true)
shot("terminal-landing",V3(0.61,d+Player.eye,12),yaw:0,pitch:-0.26,worldSpace:true)
shot("terminal-combs",V3(0.61,Player.eye,-14),yaw:.pi,pitch:0.24,worldSpace:true)
shot("terminal-ascent",V3(-2.52,4.85,0),yaw:.pi,pitch:0.33,worldSpace:true)
shot("arrival",V3(0.6,1.65,-27.6),yaw:.pi,pitch:0.05,worldSpace:true)
shot("arrival-return",V3(0.6,1.65,-7.8),yaw:0,pitch:0.04,worldSpace:true)
shot("arrival-curve",V3(-10.58,1.65,-14.4),yaw:2.69,pitch:0.03,worldSpace:true)
shot("arrival-passage",V3(-33.4,1.65,-23.5),yaw:1.77,pitch:0.04,worldSpace:true)
shot("terminal-main",V3(0.6,1.83,-43.5),yaw:0,pitch:0.035,worldSpace:true)
shot("terminal-bus",V3(0.73,1.83,-57.1),yaw:0.94,pitch:0.07,worldSpace:true)
shot("terminal-cross",V3(-46.1,1.83,-38.5),yaw:0,pitch:0.045,worldSpace:true)
shot("terminal-island",V3(-48,1.83,-95.5),yaw:2.35,pitch:0.03,worldSpace:true)
shot("terminal-map",V3(-68,41,-120.5),yaw:3.06,pitch:-0.88,worldSpace:true)
shot("event-aisle",V3(-39,d+1.58,0),yaw:.pi/2,pitch:0.16,worldSpace:true)
shot("event-store",V3(-47,d+1.58,-6),yaw:0.87,pitch:0.06,worldSpace:true)
shot("cafe-front",V3(-74.4,d+Player.eye,6),yaw:.pi,pitch:0.09,worldSpace:true)
shot("cafe-bar",V3(-65,d+Player.eye,18.35),yaw:.pi,pitch:0.02,worldSpace:true)
shot("cafe-aisle",V3(-65,d+Player.eye,20.28),yaw:.pi/2,pitch:-0.08,worldSpace:true)
shot("event-canopy",V3(-63,d+1.58,-50),yaw:2.92,pitch:0.22,worldSpace:true)
shot("tower-sheets",V3(36,39,-63),yaw:.pi,pitch:0.29,worldSpace:true)
shot("tower-escalator-bracket",V3(48,20,-32),yaw:2.72,pitch:0.78,worldSpace:true)
shot("tower-eaves",V3(16,29,-74),yaw:.pi,pitch:0.45,worldSpace:true)
shot("tower-corner",V3(71,27,-83),yaw:2.44,pitch:0.15,worldSpace:true)
shot("tower-plaza", V3(0.8, d + 1.58, -102), yaw: .pi, pitch: 0.27)
shot("tower-arrival",V3(40.5,35.15-2.2*22.55/46.4+Player.eye,-20.17),yaw:.pi/2,pitch:0.22,worldSpace:true)
shot("tower-escalator-head",V3(51,32,-40),yaw:2.68,pitch:0.08,worldSpace:true)
shot("tower-escalator-span",V3(61,20,-60),yaw:.pi,pitch:0.13,worldSpace:true)
shot("tower-escalator-ride",V3(64,35.15-25.7*22.55/46.4+Player.eye,-20.17),yaw:.pi/2,pitch:0.41,worldSpace:true)
shot("tower-escalator-down",V3(80,12.6+4.7*22.55/46.4+Player.eye,-21.63),yaw:-.pi/2,pitch:-0.42,worldSpace:true)
shot("tower-escalator-transfer",V3(86.6,12.6+Player.eye,-20.17),yaw:.pi/2,pitch:0.23,worldSpace:true)
shot("east-divider",V3(318,Player.eye,33),yaw:-2.95,pitch:0.25,worldSpace:true)
shot("east-truss",V3(276,Player.eye,60),yaw:-1.7,pitch:1.17,worldSpace:true)
if let view = world.teleports.first(where:{$0.name=="East 1–2 Partition"}) {
    for closed in [false,true] {
        world.setPartition(0,closed:closed,player:view.pos)
        SceneBuilder.syncEastPartitions(world,root:scene.rootNode)
        shot(closed ? "east-divider-closed" : "east-divider-open",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
    }
    world.setPartition(0,closed:false,player:view.pos)
    SceneBuilder.syncEastPartitions(world,root:scene.rootNode)
}
shot("east-linked",V3(304,Player.eye,-94),yaw:-1.94,pitch:0.22,worldSpace:true)
shot("east-rig",V3(287.5,13.1,71.712),yaw:0,pitch:1.31,worldSpace:true)
shot("east-floor",V3(280.7,Player.eye,85),yaw:0.24,pitch:-0.42,worldSpace:true)
shot("east-cover",V3(278.86,Player.eye,74.1),yaw:0.12,pitch:-0.65,worldSpace:true)
if let office = world.teleports.first(where: { $0.name == "East 1 Organizer Office" }) {
    shot("east-office",office.pos+V3(0,Player.eye,0),yaw:office.yaw,pitch:office.pitch,worldSpace:true)
}
shot("east-four-office",V3(304.8,1.58,-23.05),yaw:1.53,pitch:-0.085)
shot("east-meeting",V3(372.8,1.58,-19.75),yaw:1.67,pitch:-0.12)
for (name,file) in [("East 1 Meeting Room 2","east-suite"),("East 6 Dressing Room","east-lockers")] {
    let arrival = world.teleports.first { $0.name == name }!
    shot(file,arrival.pos+V3(0,Player.eye,0),yaw:arrival.yaw,pitch:arrival.pitch,worldSpace:true)
}
shot("east-cleared",V3(270,d+Player.eye,15),yaw:-2.72,pitch:-0.09)
shot("east-small-dressing",V3(295.6,d+Player.eye,-22),yaw:-1.13,pitch:-0.11)
shot("east-suite-gallery",V3(302,d+Player.eye,10),yaw:1.94,pitch:0.05)
shot("east-suspended",V3(275.4,Player.eye,-0.4),yaw:-2.44,pitch:0.44)
shot("east-hall-panel",V3(282,Player.eye,37),yaw:0.02,pitch:0.43)
shot("east-suspended-north",V3(331,d+Player.eye,-6.2),yaw:0.68,pitch:0.04)
shot("east-core-entry",V3(286.8,Player.eye,14.64),yaw:1.73,pitch:0.02)
shot("east-core-flight",V3(281.05,Player.eye,16.04),yaw:.pi,pitch:0.03)
shot("east-core-turn",V3(323.1,d*0.75+Player.eye,-27.8),yaw:.pi,pitch:-0.4)
shot("east-core-exit",V3(410.4,d+Player.eye,-17.3),yaw:-0.29,pitch:0.06)
shot("east-office-door",V3(296,1.58,16.25),yaw:-1.39,pitch:0.045)
shot("east-pits",V3(279,1.58,83),yaw:0.06,pitch:-0.16,worldSpace:true)
if let index = world.teleports.firstIndex(where:{$0.name=="East 1 Loading Yard"}) {
    print("East yard startArea",index+1)
}
if let i = world.teleports.firstIndex(where: { $0.name=="East 1 Service Bays" }) {
    let dest = world.teleports[i]
    print("Service bays startArea",i+1)
    shot("east-service-bays",dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("east-service-north",V3(298,Player.eye,-94),yaw:0,pitch:0.15,worldSpace:true)
shot("east-service-entry",V3(291.2,Player.eye,101),yaw:.pi,pitch:0.12,worldSpace:true)
shot("east-service-aisle",V3(298.4,Player.eye,111),yaw:.pi/2,worldSpace:true)
shot("east-service-basins",V3(293.4,Player.eye,111.4),yaw:1.84,pitch:-0.19,worldSpace:true)
shot("east-service-water",V3(tw(273,115)-8.65,Player.eye,112.72),yaw:2.63,pitch:-0.35,worldSpace:true)
shot("east-yard-pair",V3(tw(280.85,115),Player.eye,136),yaw:0,pitch:0.19,worldSpace:true)
for (name,z) in [("closed",Float(132)),("lifting",125),("open",118)] {
    shot("east-yard-"+name,V3(tw(288.7,115),Player.eye,z),yaw:0,pitch:0.2,worldSpace:true)
}
shot("east-yard-four",V3(325.7,Player.eye,-91),yaw:0,pitch:0.19)
shot("east-yard",V3(290,Player.eye,129),yaw:0.46,pitch:0.34)
shot("east-bank",V3(406,Player.eye,-67),yaw:0.27,pitch:0.18,worldSpace:true)
shot("east-bank-detail",V3(307,Player.eye,37),yaw:0.36,pitch:0.51,worldSpace:true)
shot("east-arcade",V3(297,Player.eye,39),yaw:-0.07,pitch:0.12,worldSpace:true)
shot("east-arcade-near",V3(290,Player.eye,30),yaw:0.32,pitch:0.16,worldSpace:true)
shot("east-arcade-four",V3(332,Player.eye,-44),yaw:2.74,pitch:0.14,worldSpace:true)
shot("east-bank-entrance",V3(282,Player.eye,52),yaw:0.045,pitch:0.23,worldSpace:true)
shot("east-freight",V3(280.85,Player.eye,84),yaw:.pi,pitch:0.22)
shot("east-drinks",V3(280.85,Player.eye,107.56),yaw:.pi,pitch:-0.24)
shot("east-vending",V3(285,Player.eye,108.05),yaw:1.93,pitch:-0.16)
shot("east-locker-passage",V3(321,Player.eye,-115.55),yaw:-1.88,pitch:-0.16)
if let i = world.teleports.firstIndex(where:{$0.name=="East 1 End Wall"}) { print("End wall startArea",i+1) }
for (key,x) in [("closed",Float(234)),("swing",231.7),("open",230)] {
    shot("east-door-"+key,V3(x,Player.eye,47.862),yaw:.pi/2,pitch:-0.09,worldSpace:true)
}
shot("east-door-return",V3(226.5,Player.eye,47.862),yaw:-.pi/2,pitch:-0.09,worldSpace:true)
for (key,x) in [("closed",Float(247)),("lifting",239.295),("open",233)] {
    shot("east-end-d-"+key,V3(x,Player.eye,40.212),yaw:.pi/2,pitch:0.22,worldSpace:true)
}
if let lens = cam.camera {
    let saved = lens.fieldOfView
    lens.fieldOfView = 35
    shot("east-end-photo",V3(286,1.1,43),yaw:1.96,pitch:0.12,worldSpace:true)
    lens.fieldOfView = saved
}
if let i = world.teleports.firstIndex(where:{$0.name=="East 1 Exterior Recess"}) { print("Recess startArea",i+1) }
shot("east-recess",V3(222,Player.eye,59.5),yaw:-1.98,pitch:0.035,worldSpace:true)
shot("east-recess-detail",V3(227,Player.eye,63.7),yaw:-1.13,pitch:-0.26,worldSpace:true)
shot("east-recess-three",V3(516,Player.eye,62.712),yaw:.pi/2,pitch:0.02,worldSpace:true)
shot("east-recess-four",V3(268,Player.eye,-70.212),yaw: -.pi/2,pitch:-0.15,worldSpace:true)
shot("east-recess-six",V3(557,3.6,-74.8),yaw:2.3,pitch:-0.46,worldSpace:true)
shot("east-end-wide",V3(261,Player.eye,52),yaw:1.94,pitch:0.21,worldSpace:true)
shot("east-end-six",V3(520,Player.eye,-83),yaw:-2.04,pitch:0.18,worldSpace:true)
shot("east-end-three",V3(493,Player.eye,91),yaw:-1.0,pitch:0.24,worldSpace:true)
shot("east-end-four",V3(281,Player.eye,-46),yaw:1.15,pitch:0.11,worldSpace:true)
shot("east-end-out-three",V3(519,Player.eye,74),yaw:2.25,pitch:0.22,worldSpace:true)
shot("east-end-out-four",V3(261,Player.eye,-81),yaw:-1.05,pitch:0.26,worldSpace:true)
shot("east-end-out-six",V3(564,Player.eye,-56),yaw:1.02,pitch:0.22,worldSpace:true)
shot("east-end-out",V3(218,Player.eye,50),yaw:-0.91,pitch:0.26,worldSpace:true)
shot("east-end",V3(248,1.58,52),yaw:1.05,pitch:0.17,worldSpace:true)
shot("east-detail", V3(371, 1.58, 42), yaw: 0.2, pitch: 0.28)
shot("east-2", V3(365, 1.58, 89), yaw: 0.1, pitch: 0.21)
shot("east-1", V3(265, 1.58, 38), yaw: -2.45, pitch: 0.22)
shot("east-roofs", V3(200, 148, 231), yaw: -0.8, pitch: -0.49)
for dest in world.teleports where ["Visitor & Business Center","Day Shop Entrance","BREW","Service Corner"].contains(dest.name) {
    shot("shop-"+String(dest.name.prefix(4)).trimmingCharacters(in:.whitespaces),dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("shop-arcade",V3(93,d+1.58,4.4),yaw:-2.02,pitch:0.065,worldSpace:true)
shot("shop-shelves",V3(109.5,d+1.58,14.1),yaw:2.33,pitch:-0.08,worldSpace:true)
shot("hall-directory",V3(71.8,d+Player.eye,0.9),yaw:-1.82,pitch:-0.06,worldSpace:true)
shot("hall-directory-return",V3(80,d+Player.eye,2.6),yaw:1.4,pitch:-0.07,worldSpace:true)
shot("hall-junction",V3(112.8,d+Player.eye,-12.4),yaw:-0.44,pitch:0.035,worldSpace:true)
shot("hall-island",V3(122,d+Player.eye,-26.6),yaw:2.05,pitch:-0.015,worldSpace:true)
shot("hall-diagonal",V3(125,d+Player.eye,-31.2),yaw:-2.36,pitch:-0.03,worldSpace:true)
shot("hall-terrace",V3(144.1,d+Player.eye,-18.3),yaw:-3.01,pitch:0.055,worldSpace:true)
shot("hall-return",V3(132.7,d+Player.eye,9.6),yaw:-1.52,pitch:0,worldSpace:true)
shot("hall-end-view",V3(169.2,14,-9.7),yaw:1.78,pitch:-0.174,worldSpace:true)
shot("hall-drive",V3(147.6,Player.eye,5.1),yaw:1.64,pitch:0.02,worldSpace:true)
shot("hall-median",V3(114.4,Player.eye,25.6),yaw:-0.31,pitch:0.03,worldSpace:true)
shot("hall-drive-turn",V3(152,Player.eye,-30),yaw:2.87,pitch:0.015,worldSpace:true)
shot("hall-yard-end",V3(82,Player.eye,210),yaw:0.59,pitch:0.14,worldSpace:true)
shot("garage-access",V3(-62,Player.eye,406.1),yaw:1.31,pitch:-0.05,worldSpace:true)
shot("garage-lobby",V3(-87.8,d+Player.eye,405.4),yaw:0.32,pitch:0.03,worldSpace:true)
shot("garage-deck",V3(-80,u+Player.eye,405),yaw:-1.63,pitch:0.01,worldSpace:true)
shot("garage-roof",V3(-83,SouthGarage.heights[7]+Player.eye,408),yaw:-1.74,pitch:-0.05,worldSpace:true)
shot("garage-overhead",V3(-47,91,444),yaw:0,pitch:-1.22,worldSpace:true)
shot("garage-ramp",V3(-65,d+Player.eye,422),yaw:-1.57,pitch:0.075,worldSpace:true)
shot("pier-water",V3(-137,Player.eye,295),yaw:1.19,pitch:-0.16,worldSpace:true)
shot("pier-north",V3(-133,Player.eye,109),yaw:-2.42,pitch:0.02,worldSpace:true)
shot("pier-square",V3(-135.8,Player.eye,213),yaw:-2.8,pitch:0.018,worldSpace:true)
shot("pier-shelter",V3(-136.5,Player.eye,370),yaw:-2.56,pitch:0.04,worldSpace:true)
shot("pier-rail",V3(-134.8,Player.eye,323),yaw:0.36,pitch:-0.07,worldSpace:true)
shot("pier-aerial",V3(-200,97,161),yaw:-2.41,pitch:-0.62,worldSpace:true)
shot("pier-parking",V3(-93.5,Player.eye,269),yaw:2.82,pitch:0.04,worldSpace:true)
shot("pier-lane",V3(-106.95,Player.eye,268),yaw:3.07,pitch:0.04,worldSpace:true)
shot("west2-entry",V3(-94.6,Player.eye,82.4),yaw:-1.79,pitch:0.11,worldSpace:true)
shot("west2-lane",V3(-93,Player.eye,108),yaw:3.08,pitch:0.04,worldSpace:true)
shot("west2-corner",V3(-84,Player.eye,209),yaw:-1.18,pitch:0.1,worldSpace:true)
shot("west2-loop",V3(-118.6,Player.eye,64),yaw:3.14,pitch:0.04,worldSpace:true)
shot("west2-shore",V3(-155,49,66),yaw:-2.06,pitch:-0.74,worldSpace:true)
shot("hall-yard-entry",V3(112.2,Player.eye,74.5),yaw:2.35,pitch:0.12,worldSpace:true)
shot("hall-yard-stalls",V3(112,Player.eye,83),yaw:-2.59,pitch:0.05,worldSpace:true)
shot("hall-yard-turn",V3(139,World.upper+14,167),yaw:2.12,pitch:-0.54,worldSpace:true)
shot("hall-yard-ramp",V3(127.45,Player.eye,39.5),yaw:3.14,pitch:0.13,worldSpace:true)
shot("hall-yard-apron",V3(113,World.upper+Player.eye,181),yaw:0.39,pitch:0.06,worldSpace:true)
shot("hall-yard",V3(110,Player.eye,62),yaw:2.98,pitch:0.01,worldSpace:true)
shot("hall-gable",V3(118,d+Player.eye,-4.15),yaw:-.pi/2,pitch:0.225,worldSpace:true)
shot("hall-leaflets",V3(57.5,d+1.58,-11.45),yaw:0,pitch:-0.31,worldSpace:true)
shot("hall-welcome",V3(55.4,d+1.58,-9.5),yaw:-0.66,pitch:0.015,worldSpace:true)
shot("hall-guide",V3(60,d+1.58,-6.5),yaw:0,pitch:0.04,worldSpace:true)
shot("hall-aisle",V3(76,d+1.58,-7),yaw:-.pi/2,pitch:0.065,worldSpace:true)
shot("glass-guides",V3(108,d+Player.eye,-4.15),yaw:-.pi/2,pitch:0.145,worldSpace:true)
shot("glass-reverse",V3(139,d+Player.eye,-4.15),yaw:.pi/2,pitch:0.17,worldSpace:true)
shot("glass-events",V3(116,d+Player.eye,-4.6),yaw:-.pi*0.75,pitch:0.18,worldSpace:true)
shot("hall-banner-east",V3(88.15,d+Player.eye,-3.65),yaw:-0.72,pitch:0.29,worldSpace:true)
shot("hall-banner-west",V3(90,d+Player.eye,-4.15),yaw:2.38,pitch:0.305,worldSpace:true)
shot("hall-banner-exit",V3(59,d+Player.eye,-1.1),yaw:.pi/2,pitch:0.22,worldSpace:true)
shot("north-banner-run",streetPos(0,22,d+Player.eye),yaw:-1.59,pitch:0.144,worldSpace:true)
shot("north-banner-detail",streetPos(14,27,d+Player.eye),yaw:-2.11,pitch:0.215,worldSpace:true)
shot("hall-truss",V3(78,d+1.58,-3),yaw:-0.85,pitch:0.51,worldSpace:true)
shot("entrance-hall", V3(53, d + 1.58, -4.15), yaw: -.pi / 2, pitch: 0.09)
shot("parc-approach",V3(488,d+Player.eye,-3.8),yaw:-1.57,pitch:0.14)
shot("parc-dining",V3(527,10.5+Player.eye,3.5),yaw:0,pitch:0.07)
shot("parc-entry",V3(500,d+Player.eye,9.7),yaw:-1.24,pitch:0.27)
shot("gallery-landing",V3(346.55,d+Player.eye,-3.8),yaw: -.pi/2,pitch:-0.145)
shot("gallery-rail",V3(357,d+Player.eye,-16.9),yaw:-2.29,pitch:-0.3)
shot("gallery-fascia",V3(353,Player.eye,-9),yaw:-2.18,pitch:0.48)
shot("gal2-cross",V3(343,d+Player.eye,-3.8),yaw:-1.73,pitch:0.08)
for (i,name) in ["Harbor Kitchen","Gallery Café","Market Diner","Curry & Curry","Pocket Mart Galleria"].enumerated() {
    let dest = world.teleports.first { $0.name == name }!
    shot("gallery-food-"+String(i),dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("gallery-counter",V3(324.8,d+Player.eye,13.1),yaw:.pi,pitch:-0.04)
shot("gal2-shop",V3(363,d+Player.eye,-16.7),yaw:-0.8)
shot("gal2-lobby",V3(360.75,Player.eye,2),yaw:.pi,pitch:0.05)
shot("gal2-well",V3(348.25,d+Player.eye,1),yaw:-1.56,pitch:-0.36)
shot("roof-daylight",V3(360,d+Player.eye,-3.8),yaw:-1.57,pitch:0.52)
shot("roof-lobby",V3(295,d+Player.eye,-3.8),yaw:1.57,pitch:0.25)
shot("galleria-gate",V3(256.5,d+Player.eye,-3.8),yaw:-.pi/2,pitch:0.21)
shot("galleria-return",V3(280,d+Player.eye,-3.8),yaw:.pi/2,pitch:0.21)
shot("galleria", V3(279, d + 1.58, -3.8), yaw: -.pi / 2, pitch: 0.06)
shot("east-bridge",bridgePoint(17,0)+V3(0,Player.eye,0),yaw:-2.168)
shot("eastway-crossing",bridgePoint(33,8.48)+V3(0,Player.eye,0),yaw:-1.68,worldSpace:true)
shot("eastway-center",bridgePoint(10,0)+V3(0,Player.eye,0),yaw:-2.168,worldSpace:true)
shot("eastway-window",bridgePoint(15,8.48)+V3(0,Player.eye,0),yaw:-2.168,pitch:0.025,worldSpace:true)
shot("eastway-belt",bridgePoint(22,8.48)+V3(0,Player.eye,0),yaw:-1.85,pitch:-0.1)
shot("eastway-return",bridgePoint(72,-8.48)+V3(0,Player.eye,0),yaw:1.23,pitch:-0.06,worldSpace:true)
shot("eastway-entry",bridgePoint(-5,0)+V3(0,Player.eye,0),yaw:-2.168)
exit(failures == 0 ? 0 : 1)
