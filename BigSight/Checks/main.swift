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
func walk(_ name: String, from start0: V3?, _ waypoints0: [(Float, Float)], wait: Float = 0, liftDirection: Int = 0, barrier: Bool = false, expectY: Float, area: String, worldSpace: Bool = false, tolerance: Float = 0.6) {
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
    for frame in 0..<Int(wait * 60) {
        world.updateElevators(dt: 1.0 / 60, player: p, direction: frame == 0 ? liftDirection : 0)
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
verify(["Center Promenade","Tsudoi Bridge"].allSatisfy { n in world.teleports.contains { $0.name==n } },"Promenade stops are listed")
walk("Center Promenade beside TFT",from:V3(-126,0,-352),[(-255,-350)],expectY:0,area:"Center Promenade",worldSpace:true)
walk("Center Promenade to Tsudoi Bridge",from:V3(-281,0,-351.5),[(-376,-351.5),(-377,-385),(-420,-386)],expectY:ParkPlan.level,area:"Tsudoi Bridge",worldSpace:true)
walk("Tsudoi Bridge west walk",from:V3(-547,0,-389.5),[(-478,-389.5)],expectY:ParkPlan.level,area:"Tsudoi Bridge",worldSpace:true)
walk("Tsudoi Bridge to Yume-no-Ohashi",from:V3(-547,0,-385),[(-600,-385),(-733,-385),(-863,-385),(-1000,-385)],expectY:YumePlan.height(-1000),area:"Yume-no-Ohashi",worldSpace:true)
walk("Yume-no-Ohashi terrace",from:V3(-863,YumePlan.height(-863),-385),[(-863,-411)],expectY:YumePlan.height(-863),area:"Yume-no-Ohashi",worldSpace:true)
walk("Riverside walk under Yume-no-Ohashi",from:V3(-650,0,-425),[(-650,-365)],expectY:0,area:"Yume-no-Ohashi",worldSpace:true)
verify(YumePlan.stations.allSatisfy { YumePlan.reach($0)>=YumePlan.half } && abs(2*YumePlan.reach(YumePlan.circles[0])-60)<0.01,"Yume-no-Ohashi is 40 m wide and 60 m across the terraces")
verify(world.parkTrees.allSatisfy { abs($0.base.y-ParkPlan.height($0.base.x))<0.95 || $0.base.y>=ParkPlan.level },"Promenade trees stand on the slope")
walk("TFT grand stair",from:V3(-199,0,-213),[(-199,-236)],expectY:World.deck,area:"TFT East Atrium",worldSpace:true)
walk("TFT station walkway to court",from:V3(-123.4,World.deck,-202),[(-123.4,-219),(-176,-219),(-178.5,-235.8),(-194.3,-235.8),(-194.3,-271)],expectY:World.deck,area:"TFT East Atrium",worldSpace:true)
walk("TFT North stair to court",from:V3(-192.9,0,-347),[(-192.9,-333.8),(-194.75,-332.6),(-194.75,-290)],expectY:World.deck,area:"TFT East Atrium",worldSpace:true)
walk("TFT East porch to atrium",from:V3(-119,0,-275.4),[(-133,-275.4),(-140.6,-277.9),(-170,-277.9)],expectY:World.deck,area:"TFT East Atrium",worldSpace:true)
walk("TFT East to west across bridge",from:V3(-212,World.deck,-278),[(-287,-278)],expectY:World.deck,area:"TFT West Foyer",worldSpace:true)
walk("TFT link deck",from:V3(-245,World.deck,-219.7),[(-283,-219.7)],expectY:World.deck,area:"TFT West Foyer",worldSpace:true)
let townHalls:[(Int,[(Float,Float)])] = [
    (1000,[(-297,-278),(-301,-272),(-301.4,-262),(-301.4,-244)]),
    (300,[(-307.3,-278),(-307.3,-272.8),(-311,-272.8),(-319,-279)]),
    (500,[(-297,-278),(-300.6,-285),(-299.6,-301.9),(-306,-301.9),(-318,-309)])
]
for (n,route) in townHalls {
    walk("TFT hall "+String(n),from:V3(-285,World.deck,-278),route,expectY:World.deck,area:"TFT Hall "+String(n),worldSpace:true)
}
walk("TFT 3F escalator",from:V3(-184.5,World.deck,-270.5),[(-170,-270.5),(-161,-270.4)],expectY:TFTPlan.third,area:"TFT East 3F",worldSpace:true)
walk("TFT east lift 1F to 2F",from:V3(-163.65,0,-293),[(-163.65,-290.1)],wait:2.6,expectY:World.deck,area:"TFT",worldSpace:true)
walk("TFT east lift 2F to 9F",from:nil,[(-163.65,-290.1)],wait:12,expectY:TFTPlan.ninth,area:"TFT",worldSpace:true)
walk("TFT 3F west corridor",from:V3(-228.7,TFTPlan.third,-316),[(-228.7,-240)],expectY:TFTPlan.third,area:"TFT East 3F",worldSpace:true)
walk("TFT 3F east corridor",from:V3(-160.6,TFTPlan.third,-316),[(-160.6,-240)],expectY:TFTPlan.third,area:"TFT East 3F",worldSpace:true)
walk("TFT Hall 1000 south foyer door",from:V3(-294.8,World.deck,-240),[(-294.8,-226)],expectY:World.deck,area:"TFT West Foyer",worldSpace:true)
walk("TFT organiser room",from:V3(-299,World.deck,-260.5),[(-295.5,-260.6)],expectY:World.deck,area:"TFT West Foyer",worldSpace:true)
walk("TFT 9F reception",from:V3(-190,TFTPlan.ninth,-312.6),[(-219,-312.2),(-231.4,-311),(-231.4,-278),(-238,-278)],expectY:TFTPlan.ninth,area:"TFT East 9F",worldSpace:true)
for room in TFTPlan.rooms where room.style != 5 {
    guard let door = room.doors.first else { continue }
    let along = door.0=="n" || door.0=="s", s:Float = door.0=="s" || door.0=="e" ? 1 : -1
    let p = along ? P2(TFTPlan.ninth(door.1,0).x,door.0=="n" ? room.lo.y : room.hi.y) : P2(door.0=="w" ? room.lo.x : room.hi.x,TFTPlan.ninth(0,door.1).y)
    let out = along ? P2(0,s) : P2(s,0), a = p+out*0.9, b = p-out*0.9
    walk("TFT room "+room.name,from:V3(a.x,TFTPlan.ninth,a.y),[(b.x,b.y)],expectY:TFTPlan.ninth,area:"TFT East 9F",worldSpace:true)
}
func checkRinkaiDimensions() {
    let parts = world.prisms.filter { $0.y0 < -4 && $0.pts.count == 4 && $0.pts[0].y < -537 && $0.pts[0].y > -554 }
    let island = parts.filter { $0.mat == .rinkaiTile }.sorted { $0.pts[0].x < $1.pts[0].x }
    let heights = (0...205).map { i -> Float in
        let x = Float(i)-11.9
        return world.ground(P2(x,-548.95),y:-8.4935+Float(i)*0.005)
    }
    verify(island.allSatisfy { $0.onRinkaiGrade } && heights.indices.allSatisfy { i in
        abs(heights[i]-(-8.4935+Float(i)*0.005))<0.001
    }, "Rinkai platform rises 1025 mm toward Shin-kiba at 5 per mille")
    let access = world.solids.filter { $0.isRamp && $0.lo.y < -540 && $0.y0 < -7 && $0.y1==0 }
    verify(access.count==6 && access.allSatisfy { ramp in
        let low = ramp.rampYA < ramp.rampYB ? ramp.rampA : ramp.rampB
        return abs(ramp.top(at:low)-(-8.4935+(low.x+11.9)*0.005))<0.001
    }, "Rinkai stair and escalator feet meet the graded island")
    let length = island.reduce(Float(0)) { $0+$1.pts[1].x-$1.pts[0].x }
    verify(abs(length-205)<0.001 && zip(island,island.dropFirst()).allSatisfy { a,b in
        simd_distance(a.pts[1],b.pts[0])<0.001 && simd_distance(a.pts[2],b.pts[3])<0.001
    }, "Rinkai continuous island length 205 m")
    let widths:[(Float,Float)] = [(-10.5,7.67),(-5.4,7.97),(4.6,8.56),(14.7,8.88),(24.7,9.20),(34.8,9.63),
        (44.8,9.84),(54.9,10.05),(64.9,10.11),(75,10.27),(85,10.27),(95.1,10.27),(105.1,10.27),
        (115.2,10),(125.3,9.79),(135.3,9.52),(145.4,9.20),(155.4,8.88),(165.5,8.66),(175.5,8.24),
        (185.6,7.81),(190.6,7.70)]
    for (x,reference) in widths {
        guard let p = island.first(where:{ x >= $0.pts[0].x && x <= $0.pts[1].x })?.pts else {
            verify(false,"Missing platform section")
            continue
        }
        let fraction = (x-p[0].x)/(p[1].x-p[0].x)
        let width = (p[3].y-p[0].y)*(1-fraction)+(p[2].y-p[1].y)*fraction
        verify(abs(width/reference-1)<=0.02,"Rinkai scanned width at "+String(x)+" m, modeled "+String(width)+" m")
    }
    for material:Mat in [.rinkaiFascia,.rinkaiSoffit,.rinkaiReveal,.rinkaiFanlight] {
        let row = world.bridgeFaces.filter { $0.4 == material }
        var continuous = row.count==32
        for i in row.indices.dropFirst() {
            let a = row[i-1], b = row[i]
            if material == .rinkaiFanlight {
                if a.1 != b.0 || a.2 != b.3 { continuous = false }
            } else if a.2 != b.1 || a.3 != b.0 { continuous = false }
        }
        verify(continuous,"Rinkai continuous arch "+String(describing:material))
    }
    let louvres = world.beams.filter { $0.mat == .rinkaiSoffitTrim && $0.p0.z > -530.25 && $0.p0.z < -530.23 && $0.height==0.015 }
    let braces = world.beams.filter { $0.mat == .darkGlass && $0.p0.z == -533 && $0.p1.z == -533 && $0.p0.y>=5.28 }
    verify(louvres.count==96 && Set(louvres.map { $0.p0.x }).count==32 && braces.count==8,
           "Rinkai 32 round vents and eight members behind fanlight")
    let spokes = world.beams.filter { $0.mat == .rinkaiMullion && abs($0.p0.z+531.36)<0.001 }
    let primary = spokes.filter { $0.width > 0.12 }
    let secondary = spokes.filter { $0.width < 0.12 }
    let bars = braces.filter { $0.p0.y == $0.p1.y }
    verify(primary.count==7 && secondary.count==8 && bars.count==4 &&
           primary.allSatisfy { simd_distance($0.p0,$0.p1)>3.8 } &&
           secondary.allSatisfy { simd_distance($0.p0,$0.p1)<2.2 },
           "Rinkai seven full spokes and eight outer dividers in front of four horizontal braces")
    let roofFrame = world.beams.filter { $0.mat == .rinkaiMullion && $0.p0.z == RinkaiPlan.front && $0.p1.z == RinkaiPlan.front }
    let anchors = bars.flatMap { [$0.p0,$0.p1] } + braces.filter { $0.p0.y != $0.p1.y }.map { $0.p1 }
    verify(roofFrame.count == 32 && anchors.count == 12 && anchors.allSatisfy { p in
        roofFrame.contains { member in
            let direction = member.p1-member.p0
            let fraction = simd_clamp(simd_dot(p-member.p0,direction)/simd_length_squared(direction),0,1)
            return simd_distance(p,member.p0+fraction*direction)<0.02
        }
    },"Rinkai fanlight braces meet the inner rib within 20 mm")
    let piers = world.prisms.filter { $0.pts.count==24 && $0.mat == .canopy && $0.y0 == -8 && $0.pts[0].y < -540 }
    let endBays = Array(0...6)+Array(34...40)
    let middleBays = Array(stride(from:11,through:29,by:2))
    verify(piers.count==34 && (endBays+middleBays).allSatisfy { i in
        let x = Float(i)*5-9.4
        let row = piers.filter { abs(($0.pts[0].x+$0.pts[12].x)/2-x)<0.001 }
        if endBays.contains(i) { return row.count==1 }
        let spacing:Float = i==11 || i==29 ? 4.93 : 5.6
        return row.count==2 && abs(abs(row[1].pts[0].y-row[0].pts[0].y)-spacing)<0.001
    },"Rinkai platform supports on 5 m and 10 m grids")
    let seams = world.prisms.filter { $0.onRinkaiGrade && $0.mat == .dark && $0.pts.count==24 && abs($0.y1-$0.y0-0.007)<0.001 }
    verify(seams.count==piers.count*5 && piers.allSatisfy { pier in
        let center = (pier.pts[0]+pier.pts[12])/2
        let row = seams.filter { simd_distance(($0.pts[0]+$0.pts[12])/2,center)<0.001 }
        return row.count==5 && row.enumerated().allSatisfy { i,seam in
            abs(seam.y0-pier.y0-0.29-Float(i)*0.68)<0.001 && seam.y1<pier.y1
        }
    },"Rinkai five horizontal joints on every platform column")
    let notices = world.prisms.filter { $0.mat == .rinkaiFareNotice }
    verify(notices.count==2 && [Float(170.6),175.6].allSatisfy { x in
        guard let pier = piers.first(where:{ abs(($0.pts[0].x+$0.pts[12].x)/2-x)<0.001 }) else { return false }
        let center = (pier.pts[0]+pier.pts[12])/2
        let normal = x<173 ? P2(1,0) : P2(0,-1)
        return notices.contains { panel in
            panel.onRinkaiGrade && panel.pts.count==17 && abs(panel.y0-pier.y0-0.96)<0.001 &&
            abs(panel.y1-panel.y0-0.9)<0.001 && simd_distance(panel.pts[8],center+normal*0.363)<0.001 &&
            panel.pts.allSatisfy { abs(simd_distance($0,center)-0.363)<0.001 }
        }
    },"Rinkai two curved fare notices clear the column joints")
    let rails = parts.filter { $0.mat == .steel && abs($0.y1+9.1)<0.001 && abs($0.pts[3].y-$0.pts[0].y-0.074)<0.001 }
    verify(island.count==41 && island.allSatisfy { slab in
        let x = (slab.pts[0].x+slab.pts[1].x)/2
        let y = world.ground(P2(x,-548.95),y:slab.y1+World.rinkaiRise(x))
        let heads = rails.filter { $0.pts[0].x<x && x<$0.pts[1].x }
        return abs(y-slab.y1-World.rinkaiRise(x))<0.001 && heads.count==4 &&
            heads.allSatisfy { abs(slab.y1-$0.y1-1.1)<0.001 }
    },"Rinkai walking surface and visible finish 1100 mm above all four rails")
    verify(!island.isEmpty && island.allSatisfy { slab in
        let x = (slab.pts[0].x+slab.pts[1].x)/2
        let row = rails.filter { $0.pts[0].x<x && x<$0.pts[1].x }.sorted { $0.pts[0].y<$1.pts[0].y }
        return row.count==4 && [0,2].allSatisfy { i in
            abs(row[i+1].pts[0].y-row[i].pts[3].y-1.067)<0.001 && abs(row[i+1].pts[1].y-row[i].pts[2].y-1.067)<0.001
        }
    }, "Rinkai gauge 1067 mm between rail heads on both tracks")
    let cars = parts.filter { $0.mat == .rinkaiShell && abs($0.y1-$0.y0-2.33)<0.001 && $0.pts[1].x-$0.pts[0].x > 19 }
        .sorted { $0.pts[0].x < $1.pts[0].x }
    verify(cars.count == 10 && cars.allSatisfy { abs($0.pts[3].y-$0.pts[0].y-2.8) < 0.001 }, "Rinkai ten 2800 mm car bodies")
    let roofPanels = world.bridgeFaces.filter { $0.4 == .rail && $0.0.z < -549 && $0.0.y < -4 }
    let ac = parts.filter { $0.mat == .truss && abs($0.pts[1].x-$0.pts[0].x-3.34)<0.001 && abs($0.y1+5.1)<0.001 }
    verify(roofPanels.count==160 && ac.count==10 && cars.allSatisfy { car in
        let roof = roofPanels.filter { $0.0.x>=car.pts[0].x-0.001 && $0.2.x<=car.pts[1].x+0.001 }
        guard let crown = roof.map({ $0.0.y-World.rinkaiRise($0.0.x) }).max() else { return false }
        print("Z3 profile",car.y1+9.1,crown+9.1)
        return roof.count==16 && abs(crown+9.1-3.59)<0.001 && abs(car.y1+9.1-3.33)<0.001
    },"Rinkai 3.59 m roof crown, 3.33 m eaves and 4.00 m HVAC above rail")
    let cabBands = world.bridgeFaces.filter { $0.4 == .rinkaiBand && $0.0.z < -549 }
    verify(cabBands.count==4 && [Float(0.6),180.6].allSatisfy { center in
        let side:Float = center<1 ? -1 : 1
        let nose = center+side*10.42
        let edge = roofPanels.map { side<0 ? $0.0 : $0.3 }.filter { abs($0.x-nose)<1 }
        let bands = cabBands.filter { abs($0.0.x-nose)<2 }
        let ends = bands.map { max(($0.0.x-center)*side,($0.1.x-center)*side) }.sorted()
        return edge.count==16 && edge.contains { abs($0.x-nose)<0.001 } &&
            edge.contains { abs($0.x-center-side*9.73)<0.001 } && ends.count==2 &&
            abs(ends[0]-8.935)<0.001 && abs(ends[1]-9.39)<0.001
    }, "Rinkai rounded cab ends and angled blue bands on both driving cars")
    let slots = parts.filter { $0.mat == .dark && abs($0.y0+5.276)<0.001 && abs($0.y1-$0.y0-0.139)<0.001 }
    var banks = 0
    for unit in ac.sorted(by:{ $0.pts[0].x < $1.pts[0].x }) {
        let lo = unit.pts[0].x, hi = unit.pts[1].x
        let group = slots.filter { $0.pts[0].x>lo && $0.pts[1].x<hi && $0.pts[0].y>unit.pts[0].y+1 }
        guard group.count==8, let l = group.first, let r = group.last else { continue }
        print("Z3 cooler",(lo+hi)/2,hi-lo,unit.y1+9.1,(l.pts[0].x+r.pts[1].x)/2,r.pts[1].x-l.pts[0].x)
        banks += 1
    }
    verify(banks==10 && slots.count==160,"Rinkai paired banks of eight upper vents per cooler")
    let wires = parts.filter { $0.mat == .truss && abs($0.y0+4.445)<0.001 && $0.pts[0].y < -550 }
    let shoes = parts.filter { $0.mat == .dark && abs($0.y1+4.445)<0.001 && abs($0.pts[3].y-$0.pts[0].y-1.6)<0.001 }
    verify(wires.count==41 && shoes.count==6 && shoes.allSatisfy { shoe in
        wires.contains { wire in
            let x = (shoe.pts[0].x+shoe.pts[1].x)/2
            return wire.pts[0].x<=x && wire.pts[1].x>=x && wire.y0==shoe.y1 &&
                wire.pts.allSatisfy { $0.y>shoe.pts[0].y && $0.y<shoe.pts[3].y }
        }
    },"Rinkai both shoes on all three pantographs touch the graded wire")
    for shoe in shoes { print("Z3 shoe",(shoe.pts[0].x+shoe.pts[1].x)/2,shoe.y1+9.1) }
    let offsets:[Float] = [0.7268,0.4803,0.2886,0.1524,0.0674,0.0219,0.0036,0]
    verify(island.count==41 && offsets.indices.allSatisfy { i in
        let point = island[2*i].pts[0]
        return abs(point.x-(-11.9+Float(i)*10))<0.001 && abs(point.y+550.35-offsets[i])<0.001
    },"Rinkai track 2 transitions and 1800 m curve at Ōsaki end")
    verify(cars.count==10 && cars.allSatisfy { car in
        let p = car.pts
        for sample in 0...20 {
            let t = Float(sample)/20
            let x = p[0].x+(p[1].x-p[0].x)*t
            let face = p[3].y+(p[2].y-p[3].y)*t
            guard let slab = island.first(where:{ $0.pts[0].x<=x && x<=$0.pts[1].x })?.pts else { return false }
            let edge = slab[0].y+(slab[1].y-slab[0].y)*(x-slab[0].x)/(slab[1].x-slab[0].x)
            if abs(edge-face-0.16)>0.02 { return false }
        }
        return true
    },"Rinkai rigid car bodies clear platform throughout curve")
    let joints = zip(cars,cars.dropFirst()).map { ($0.pts[1].x+$1.pts[0].x)/2 }
    if let first = cars.first, let last = cars.last {
        let ends = [first.pts[0].x] + joints + [last.pts[1].x]
        verify(cars.count == 10 && cars.indices.allSatisfy { i in
            abs(ends[i+1]-ends[i]-(i==0 || i==9 ? 20.42 : 20)) < 0.001
        }, "Rinkai 20.42 m driving cars and 20 m intermediate cars including couplers")
    }
    let caps = parts.filter { $0.mat == .rinkaiBarrier && abs($0.y1+6.64)<0.001 && abs($0.pts[3].y-$0.pts[0].y-0.276)<0.001 }
    for side:Float in [-1,1] {
        let row = caps.filter { ($0.pts[0].y+545.25)*side>0 }.sorted { $0.pts[0].x < $1.pts[0].x }
        verify(row.count==41 && row.allSatisfy { cap in
            let x = (cap.pts[0].x+cap.pts[1].x)/2
            return island.contains { tile in
                tile.pts[0].x<=x && x<=tile.pts[1].x && abs(cap.y1-tile.y1-1.36)<0.001
            }
        },"Rinkai screen cabinets 1360 mm above the platform finish "+String(side))
        let plates = parts.filter { $0.mat == .rinkaiStopPlate && ($0.pts[0].y+545.25)*side>0 }
        let notices = world.signs.filter { $0.text == "R03 stop button" && ($0.pos.z+545.25)*side>0 }
        verify(plates.count==10 && notices.count==10 && (0..<10).allSatisfy { car in
            let center = Float(car)*20+0.6, x = center-side*0.62
            guard let lid = row.first(where:{ abs(($0.pts[0].x+$0.pts[1].x)/2-center)<0.001 }),
                  let plate = plates.first(where:{ abs(($0.pts[0].x+$0.pts[1].x)/2-x)<0.001 }),
                  let notice = notices.first(where:{ abs($0.pos.x-x)<0.001 }) else { return false }
            return abs(plate.y0-lid.y1)<0.001 && abs(plate.pts[1].x-plate.pts[0].x-notice.width)<0.001 &&
                abs(notice.pos.y-World.rinkaiRise(x)-lid.y1+0.045)<0.001 && notice.height==0.09 &&
                abs((plate.pts[0].y+plate.pts[2].y)/2-notice.pos.z-side*0.141)<0.001
        }, "Rinkai flush emergency stop plates and matching front labels "+String(side))
        let gaps = zip(row,row.dropFirst()).map { $1.pts[0].x-$0.pts[1].x }
        verify(row.count==41 && gaps.filter { abs($0-2.8)<0.001 }.count==38 &&
               gaps.filter { abs($0-4.13)<0.001 }.count==2,"Rinkai 1360 mm platform barriers with 2800 and 4130 mm openings "+String(side))
    }
    let lockers = world.prisms.filter { item in
        guard item.mat == .wallPanel, item.pts.count==4 else { return false }
        let point = item.pts[0]
        return (104...136).contains(point.x) && (-541 ... -533).contains(point.y) &&
               abs(item.pts[1].x-point.x-0.352)<0.001
    }
    for (height,count) in [(Float(0.325),113),(0.516,51),(0.872,31)] {
        verify(lockers.filter { abs($0.y1-$0.y0-height)<0.001 }.count==count,"Rinkai locker doors "+String(height))
    }
    let doorways = parts.filter { $0.mat == .rinkaiJamb && abs($0.y1-$0.y0-1.93) < 0.001 && $0.pts[0].y < -549 }
    let doorCenters = doorways.map { ($0.pts[0].x+$0.pts[1].x)/2 }.sorted()
    let leaves = parts.filter { $0.mat == .rinkaiDoorPair }
    let lights = parts.filter { $0.mat == .rinkaiDoorWindow }
    verify(leaves.count==40 && doorCenters.allSatisfy { x in
        guard let panel = leaves.first(where:{ abs(($0.pts[0].x+$0.pts[1].x)/2-x)<0.001 }) else { return false }
        let glass = lights.filter { abs(($0.pts[0].x+$0.pts[1].x)/2-x)<0.5 }
        return glass.count==2 && glass.allSatisfy { pane in
            let dx = abs((pane.pts[0].x+pane.pts[1].x)/2-x)
            return abs(dx-0.33)<0.001 && abs(pane.y0-panel.y0-0.845)<0.001 && abs(panel.y1-pane.y1-0.07)<0.001
        }
    },"Rinkai 40 passenger door pairs aligned with raised window rims")
    let photographed:[Float] = [298,594,892,1187,1497,1794,2090,2387,2697,2995,3290,3587,3896,4191,4488,4786,
        5096,5392,5688,5984,6294,6592,6888,7184,7495,7791,8087,8384,8694,8990,9287,9583,
        9893,10188,10486,10782,11093,11391,11686,11982]
    let errors = zip(doorCenters,photographed.reversed()).map { abs($0-(190.6-($1-144.2)/59.965)) }
    verify(errors.count==40 && errors.allSatisfy { $0<0.05 }, "Rinkai photo door centers within 50 mm")
    if let maximum = errors.max() {
        print("Door center errors in mm, mean",1000*errors.reduce(0,+)/Float(errors.count),"max",maximum*1000)
    }
    let windowPixels:[Float] = [446.5,743,1039,1646,1942,2238.5,2846,3142,3438,4044,4340.5,4637,
        5244,5540,5836.5,6443.5,6740,7036,7643,7939,8235,8842.5,9139,9435,10041.5,10337.5,10634,11241,11537.5,11834]
    let windows = parts.filter { $0.mat == .rinkaiWindow }.sorted { $0.pts[0].x < $1.pts[0].x }
    for pane in windows {
        let a = pane.pts[0].x, b = pane.pts[1].x
        print("Z3 pane",(a+b)/2,b-a,pane.y1-pane.y0,pane.y0+9.1)
    }
    let stripes = parts.filter { $0.mat == .rinkaiBand && $0.pts[1].x-$0.pts[0].x>18 }
    for car in cars {
        let bands = stripes.filter { $0.pts[0].x >= car.pts[0].x-0.001 && $0.pts[1].x <= car.pts[1].x+0.001 }
        if bands.count==2 {
            let heights = bands.map { ($0.y0+$0.y1)/2+9.1 }.sorted()
            print("Z3 bands",heights[0],heights[1])
        }
    }
    let residuals = zip(windows,windowPixels.reversed()).map { pane,pixel in
        abs((pane.pts[0].x+pane.pts[1].x)/2-(190.6-(pixel-144.2)/59.965))
    }
    verify(windows.count==30 && residuals.allSatisfy { $0<0.03 },"Rinkai Z3 window centres within 30 mm")
    if let maxError = residuals.max() {
        print("Window centre errors in mm, mean",1000*residuals.reduce(0,+)/Float(residuals.count),"max",1000*maxError)
    }
    let cooling = world.signs.filter { $0.text=="弱冷房車" }.sorted { $0.pos.x < $1.pos.x }
    verify(cooling.count==4 && cooling.enumerated().allSatisfy { i,mark in
        let x = 153.19+Float(i)*4.94
        return abs(mark.pos.x-x)<0.001 && abs(mark.pos.y-World.rinkaiRise(x)+5.91)<0.001 &&
            abs(mark.pos.z+550.485)<0.001 && cos(mark.yaw)>0.999 &&
            abs(mark.width-0.36)<0.001 && abs((mark.height ?? 0)-0.10)<0.001
    },"Rinkai car 9 mild air conditioning labels over all four doors")
    let emblems = world.signs.filter { $0.text.hasPrefix("R03 TWR") }.sorted { $0.pos.x < $1.pos.x }
    let emblemOffsets:[Float] = [3.51,-3.60,-3.59,-3.57,-3.59,-3.57,-3.60,-3.61,-3.59,-3.59]
    verify(emblems.count==10 && emblems.enumerated().allSatisfy { i,mark in
        let x = 0.6+Float(i)*20+emblemOffsets[i]
        return abs(mark.pos.x-x)<0.03 && abs(mark.pos.y-World.rinkaiRise(x)+6.41)<0.001 &&
            mark.text.hasSuffix("りんかい線")==[1,2,3,5,6,7,8].contains(i)
    },"Rinkai platform-side operator markings and lettering variants")
    let plates = world.signs.filter { $0.text.hasPrefix("R03 car ") }.sorted { $0.pos.x < $1.pos.x }
    let freeSpaces = world.signs.filter { $0.text == "R03 free space" }
    verify(plates.map(\.text)==(1...10).map { "R03 car "+String($0) } && freeSpaces.count==2 &&
           [0,9].allSatisfy { i in freeSpaces.contains { abs($0.pos.x-plates[i].pos.x)<0.1 } },
           "Rinkai ten car numbers and free-space markings on the cab cars")
    verify(freeSpaces.count==2 && freeSpaces.allSatisfy { plate in
        doorCenters.allSatisfy { abs($0-plate.pos.x) > 0.705+plate.width/2+0.025 }
    },"Rinkai wheelchair and stroller signs clear door frames")
    verify(world.beams.filter { $0.mat == .rinkaiPriorityGrip }.count==108 &&
           parts.filter { $0.mat == .rinkaiPrioritySeat }.count==68,
           "Rinkai priority grips and two unobstructed wheelchair spaces")
    let handles = world.beams.filter { $0.mat == .rinkaiStrap }
    verify(handles.count==420 && windows.allSatisfy { pane in
        let x = (pane.pts[0].x+pane.pts[1].x)/2
        let z = (pane.pts[2].y+pane.pts[3].y)/2-1.439
        let row = handles.filter { abs($0.p0.x-x)<1.4 }
        return row.count==14 && row.filter { $0.p0.z>z }.count==7 && row.allSatisfy {
            abs(abs($0.p0.z-z)-0.73)<0.04 && abs($0.p0.y-$0.p1.y-0.23)<0.001 &&
            abs($0.p1.y-World.rinkaiRise($0.p1.x)-pane.y0-0.89)<0.001
        }
    },"Rinkai near and far strap rows follow each car axis and platform grade")
    let sashes = parts.filter { $0.mat == .dark && abs($0.y0+6.7)<0.08 && abs($0.y1-$0.y0-0.045)<0.001 && abs($0.pts[1].x-$0.pts[0].x-1.255)<0.02 }
    let sashPosts = parts.filter { $0.mat == .dark && abs($0.y0+7.095)<0.001 && abs($0.pts[1].x-$0.pts[0].x-0.064)<0.001 }
    verify(sashes.count==20 && sashPosts.count==20 && windows.enumerated().allSatisfy { i,pane in
        let x = (pane.pts[0].x+pane.pts[1].x)/2
        let bars = sashes.filter { abs(($0.pts[0].x+$0.pts[1].x)/2-x)<1 }
        let posts = sashPosts.filter { abs($0.pts[0].x-x)<1 }
        if i%3==1 { return bars.isEmpty && posts.isEmpty }
        guard posts.count==1, let post = posts.first else { return false }
        let divider = (post.pts[0].x+post.pts[1].x)/2
        guard bars.count==1, let bar = bars.first else { return false }
        let left = bar.pts[0].x, right = bar.pts[1].x
        let height = (bar.y0+bar.y1)/2+9.1
        print("Z3 sash",x,left,right,divider,height)
        let a = pane.pts[3], b = pane.pts[2]
        let slope = (b.y-a.y)/(b.x-a.x)
        return abs((i%3==0 ? right : left)-divider)<0.001 && (divider-x)*(x-(left+right)/2)>0 &&
            abs(height-(i%3==0 ? 2.46 : 2.39))<0.001 && bar.pts.suffix(2).allSatisfy { q in
            let depth = q.y-(a.y+(q.x-a.x)*slope)
            return depth>0 && depth<0.03
        }
    },"Rinkai mirrored sliding sashes and fixed centre windows")
    for (mat,width,height,count) in [(Mat.rinkaiWindow,Float(2.04),Float(1),30),(.rinkaiDoorWindow,0.385,0.965,80),
                                    (.rinkaiEndWindow,0.7,0.975,18),(.rinkaiCabWindow,0.342,0.7,2)] {
        let panes = parts.filter { $0.mat==mat && abs($0.pts[1].x-$0.pts[0].x-width)<0.001 }
        for pane in panes where mat != .rinkaiWindow {
            let a = pane.pts[0].x, b = pane.pts[1].x
            print("Z3 glazing",mat,(a+b)/2,b-a,pane.y1-pane.y0,pane.y0+9.1)
        }
        verify(panes.count==count && panes.allSatisfy { abs($0.y1-$0.y0-height)<0.001 },
               "Rinkai Z3 glazing "+String(describing:mat)+" width "+String(width))
    }
    let crossings = parts.filter { $0.mat == .rinkaiStuds && abs($0.pts[1].x-$0.pts[0].x-0.3)<0.001 }
    verify(crossings.count==4 && crossings.allSatisfy { path in
        [path.pts[0],path.pts[3]].allSatisfy { end in
            parts.contains { ($0.mat == .rinkaiStuds || $0.mat == .rinkaiGuides) && $0.y0<path.y0 && Poly.contains($0.pts,end) }
        }
    },"Rinkai four access paths join both tactile strips")
    let cove = parts.filter { $0.mat == .rinkaiCove }
    let ceilings = cove + parts.filter { $0.mat == .rinkaiSlats && $0.onRinkaiGrade }
    let spots = world.prisms.filter { $0.pts.count==16 && $0.mat == .light && $0.onRinkaiGrade }
    let rims = world.prisms.filter { $0.onRinkaiGrade && $0.pts.count==16 && $0.mat == .dark && abs($0.y1-$0.y0-0.007)<0.001 }
    verify(rims.count==spots.count && rims.allSatisfy { rim in
        let centre = (rim.pts[0]+rim.pts[8])/2
        return spots.contains { simd_distance(($0.pts[0]+$0.pts[8])/2,centre)<0.001 && $0.y1==rim.y1 } &&
            ceilings.contains { ceiling in rim.pts.allSatisfy { Poly.contains(ceiling.pts,$0) } && abs(ceiling.y0-rim.y1)<0.001 }
    },"Rinkai lamp rims seated against ceiling panels")
    verify(spots.contains { $0.pts[0].x > 178 } && spots.contains { $0.pts[0].x < 177 } && spots.allSatisfy { spot in
        let center = (spot.pts[0]+spot.pts[8])/2
        return ceilings.contains { ceiling in
            let expected:Mat = center.x<177.6 ? .rinkaiCove : .rinkaiSlats
            return ceiling.mat == expected && abs(ceiling.y0-spot.y1)<0.001 &&
                spot.pts.allSatisfy { Poly.contains(ceiling.pts,$0) }
        }
    },"Rinkai recessed lamps meet ceiling outside stair and lift openings")
    let grilles = parts.filter { $0.mat == .steel && $0.onRinkaiGrade && abs($0.y0+4.179)<0.001 }
    verify(!grilles.isEmpty && grilles.allSatisfy { grille in
        cove.contains { ceiling in grille.pts.allSatisfy { Poly.contains(ceiling.pts,$0) } }
    },"Rinkai centre lamp grilles stay inside the cove")
    let vents = parts.filter { $0.mat == .steel && $0.onRinkaiGrade && abs($0.y0+4.36)<0.001 && abs($0.y1+4.35)<0.001 }
    verify(vents.count==82 && !piers.isEmpty && (vents+grilles).allSatisfy { panel in
        let a = panel.pts[0], b = panel.pts[2]
        return piers.allSatisfy { pier in
            let center = (pier.pts[0]+pier.pts[12])/2
            let closest = P2(max(a.x,min(b.x,center.x)),max(a.y,min(b.y,center.y)))
            return simd_distance(center,closest)>0.355
        }
    },"Rinkai ceiling vents and grilles clear platform columns")
    let strips = parts.filter { $0.mat == .light && $0.onRinkaiGrade && abs($0.y0+4.381)<0.001 }
    let housings = parts.filter { $0.mat == .dark && $0.pts.allSatisfy { abs($0.x-178.1)<0.11 } && abs($0.y1-$0.y0-0.72)<0.001 }
    verify(strips.count==82 && housings.count==2 && strips.allSatisfy { strip in
        housings.allSatisfy { $0.y1+0.05<strip.y0 }
    },"Rinkai light strips clear split departure housings")
    for side:Float in [-1,1] {
        let run = strips.filter { ($0.pts[0].y+545.25)*side>0 }.sorted { $0.pts[0].x<$1.pts[0].x }
        let continuous = zip(run,run.dropFirst()).allSatisfy { a,b in
            simd_distance(a.pts[1],b.pts[0])<0.001 && simd_distance(a.pts[2],b.pts[3])<0.001
        }
        verify(run.count==41 && continuous && abs(run[0].pts[0].x+11.9)<0.001 &&
            abs(run[40].pts[1].x-193.1)<0.001 && run.allSatisfy { piece in
                abs(piece.pts[3].y-piece.pts[0].y-0.236)<0.001
            },"Rinkai uninterrupted 205 m platform lighting "+String(side))
    }
    let frames = parts.filter { $0.mat == .truss && $0.onRinkaiGrade && abs($0.y0+4.372)<0.001 }
    let blades = parts.filter { $0.mat == .rinkaiVent }
    verify(blades.count==82 && frames.count==82 && frames.allSatisfy { frame in
        let z0 = frame.pts.map(\.y).min()!, z1 = frame.pts.map(\.y).max()!
        return z0 > -550.355 && z1 < -540.145 && piers.allSatisfy { pier in
            let c = (pier.pts[0]+pier.pts[12])/2
            let closest = P2(max(frame.pts[0].x,min(frame.pts[1].x,c.x)),max(z0,min(z1,c.y)))
            return simd_distance(c,closest)>0.355
        } && vents.allSatisfy { vent in
            vent.pts[1].x < frame.pts[0].x || vent.pts[0].x > frame.pts[1].x ||
                vent.pts.allSatisfy { $0.y<z0 } || vent.pts.allSatisfy { $0.y>z1 }
        }
    },"Rinkai light frames clear vents, columns and both ceiling edges")
    for side:Float in [-1,1] {
        let leaves = parts.filter { $0.mat == .rinkaiBarrier && abs($0.y0+7.014)<0.001 && ($0.pts[0].y+545.25)*side>0 }
        let sorted = leaves.sorted { $0.pts[0].x < $1.pts[0].x }
        verify(doorCenters.count == 40 && leaves.count == 80 && doorCenters.indices.allSatisfy { i in
            let a = sorted[2*i].pts, b = sorted[2*i+1].pts
            let joint = (a[1].x+b[0].x)/2
            let delta:Float = i==0 ? 1.41 : (i==39 ? -1.41 : 0)
            return abs(joint-doorCenters[i]-delta)<0.002 && a[0].x<doorCenters[i]-1.4+0.001 &&
                b[1].x>doorCenters[i]+1.4-0.001
        }, "Rinkai 38 centred and two offset double sliding openings clear the train doors "+String(side))
        let frames = parts.filter {
            $0.mat == .dark && abs($0.y0+7.654)<0.001 && abs($0.y1+7.014)<0.001 && ($0.pts[0].y+545.25)*side>0
        }.sorted { $0.pts[0].x < $1.pts[0].x }
        let spans = stride(from:0,to:frames.count-1,by:2).map { frames[$0+1].pts[1].x-frames[$0].pts[0].x }
        verify(frames.count==160 && spans.filter { abs($0-0.80)<0.001 }.count==78 &&
            spans.filter { abs($0-0.39)<0.001 }.count==2, "Rinkai 80 screen windows with inset end panes "+String(side))
    }
}
checkRinkaiDimensions()
let rinkaiOccluders = world.prisms.filter { item in
    guard let a = item.pts.first else { return false }
    return item.y1 > -7.1 && item.y0 < -3.9 && a.y < -536 && a.y > -555
}
func rinkaiBoardVisible(_ board:Sign, from eye:V3, obstacles:[PrismItem] = rinkaiOccluders, pane:PrismItem? = nil) -> Bool {
    let candidates = obstacles.filter { item in
        item.pts.contains { $0.x > min(eye.x,board.pos.x)-3 } && item.pts.contains { $0.x < max(eye.x,board.pos.x)+3 }
    }
    for dx in [-0.49,-0.25,0,0.25,0.49] as [Float] {
        for dy in [-0.49,0,0.49] as [Float] {
            let lateral = V3(cos(board.yaw),0,-sin(board.yaw))
            let target = board.pos + lateral*(board.width*dx) + V3(0,(board.height ?? 0)*dy,0)
            let observer = pane == nil ? eye : eye - V3(dx*1.31,dx*1.31*0.005,0)
            let steps = Int(ceil(simd_distance(observer,target)/0.025))
            for i in 0..<steps {
                let v = observer+(target-observer)*(Float(i)/Float(steps))
                if candidates.contains(where:{ item in
                    let local = v.y-(item.onRinkaiGrade ? World.rinkaiRise(v.x) : 0)
                    if let pane, item.mat == .rinkaiWindow || (item.mat == .rinkaiShell && item.y1-item.y0>2) {
                        if v.x>pane.pts[0].x+0.04 && v.x<pane.pts[1].x-0.04 && local>pane.y0+0.04 && local<pane.y1-0.04 {
                            return false
                        }
                    }
                    return local >= item.y0 && local <= item.y1 && Poly.contains(item.pts,P2(v.x,v.z))
                }) {
                    print("Obstructed",board.text,board.pos,"at",v)
                    return false
                }
            }
        }
    }
    return true
}
let officeSigns = world.signs.filter { $0.text=="R03 office" || $0.text=="ごあんない 入口" }
let officeWalls = world.prisms.filter { $0.mat != .clearPane && $0.y1>1 && $0.y0<2 && $0.pts.contains { $0.x>89 && $0.x<93 && $0.y < -539 && $0.y > -545 } }
verify(officeSigns.count==2 && officeSigns.allSatisfy {
    cos($0.yaw) < -0.99 && rinkaiBoardVisible($0,from:V3(91.15,1.58,-544.3),obstacles:officeWalls)
},"Rinkai information office entrance and operator mark visible through glazing")
let rinkaiSigns = world.signs.filter { $0.pos.z < -536 && $0.pos.y < -3 }
let gateGuides = rinkaiSigns.filter { $0.text == "↑ 改札  Ticket Gate" }
let upArrows = rinkaiSigns.filter { $0.text == "R03 escalator up" }
verify(gateGuides.count==4 && upArrows.count==2 && !rinkaiSigns.contains { $0.text=="↑ 出口  Exit" },
       "Rinkai four gate guides and two up escalator arrows")
for (approach,landing) in [(Float(16),Float(23.1)),(46,53.1),(135,128.1),(165,158.1)] {
    let direction:Float = approach<landing ? -1 : 1
    let stairs = landing<30 || landing>150
    let panels = (gateGuides+upArrows).filter { abs($0.pos.x-landing)<3.3 }
    let clear = panels.allSatisfy { panel in
        let z:Float = stairs ? -545.13 : -545.25
        return sin(panel.yaw)*direction>0.99 && panel.height==0.5 && [-1,0,1].allSatisfy { side in
            let eye = V3(approach,-6.42+World.rinkaiRise(approach),z+Float(side)*1.45)
            return rinkaiBoardVisible(panel,from:eye)
        }
    }
    verify(panels.count==(stairs ? 2 : 1) && clear,"Rinkai gate directions clear at "+String(landing))
}
let destinations = rinkaiSigns.filter { $0.text == "新木場" }.sorted { $0.pos.x < $1.pos.x }
verify(destinations.count == 10 && destinations.enumerated().allSatisfy { i, panel in
    let eye = V3(panel.pos.x,-6.42+World.rinkaiRise(panel.pos.x),panel.pos.z+1.65)
    return abs(panel.pos.x-0.6-20*Float(i)) < 0.001 && cos(panel.yaw) > 0.99 &&
        abs(panel.width-0.63) < 0.001 && abs((panel.height ?? 0)-0.18) < 0.001 &&
        abs(panel.pos.y-World.rinkaiRise(panel.pos.x)+5.93) < 0.001 && rinkaiBoardVisible(panel,from:eye)
}, "Rinkai all ten Shin-kiba destination displays visible above the platform doors")
let lensRims = world.bridgeFaces.compactMap { face -> V3? in
    guard face.4 == .darkGlass && face.0.z < -549 && face.0.y < -5 else { return nil }
    let v = face.0
    return V3(v.x,v.y-World.rinkaiRise(v.x),v.z)
}
verify(destinations.count == 10 && destinations.allSatisfy { panel in
    let x = panel.pos.x+0.635
    let z = panel.pos.z-0.006-0.635*tan(panel.yaw)
    return [Float(-5.995),-5.877].allSatisfy { y in
        let center = V3(x,y,z)
        return lensRims.filter { abs(simd_distance($0,center)-0.026)<0.001 }.count == 16
    }
}, "Rinkai paired round lamps to the right of each side display")
for side:Float in [-1,1] {
    let boards = rinkaiSigns.filter { $0.text.hasPrefix("R03  ") && ($0.pos.z+545.25)*side > 0 }
    let next = side>0 ? "R02 → R04" : "R04 → R02"
    let track = side>0 ? "1  大井町" : "2  新木場"
    let facing = rinkaiSigns.filter { $0.text.hasPrefix(track) && ($0.pos.z+545.25)*side>0 }
    verify(boards.count==10 && Set(boards.map { $0.pos.x }).count==10 && boards.allSatisfy { board in
        cos(board.yaw)*side < -0.99 && abs(board.pos.z+545.25-side*8.79)<0.001 &&
        board.text.hasSuffix(next) && abs(board.width-2.6)<0.001 && abs(board.width/(board.height ?? 1)-4.4)<0.001
    }, "Rinkai R03 and adjacent stations "+next)
    let surrounds = rinkaiSigns.filter {
        ($0.text=="Rinkai sparks" || $0.text=="Rinkai arcs") && ($0.pos.z+545.25)*side>0
    }
    verify(surrounds.count==10 && surrounds.filter { $0.text=="Rinkai arcs" }.count==5 &&
        surrounds.allSatisfy { panel in
            cos(panel.yaw)*side < -0.99 && abs(panel.width-2.8)<0.001 &&
            abs((panel.height ?? 0)-5)<0.001 && boards.contains {
                abs($0.pos.x-panel.pos.x)<0.001 && abs((panel.pos.z-$0.pos.z)*side-0.032)<0.001 &&
                abs($0.pos.y-panel.pos.y)<0.001
            }
        }, "Rinkai wall surrounds and R03 light box clearance "+String(side))
    let bothRows = boards.flatMap { board -> [Sign] in
        var names = board, arrows = board
        let height = board.height ?? 0
        names.height = height*0.67
        names.pos.y += height*0.165
        arrows.height = height*0.33
        arrows.pos.y -= height*0.335
        return [names,arrows]
    }
    let visible = bothRows.filter { board in
        let d = board.pos.x-90.6
        if side<0 {
            guard let pane = rinkaiOccluders.first(where:{ $0.mat == .rinkaiWindow &&
                abs(($0.pts[0].x+$0.pts[1].x)/2-board.pos.x)<0.001 }) else { return false }
            let z = (pane.pts[2].y+pane.pts[3].y)/2 + 1.12
            return rinkaiBoardVisible(board,from:V3(board.pos.x,-6.42+World.rinkaiRise(board.pos.x),z),pane:pane)
        }
        let z:Float = -541.45-0.00026*d*d
        return rinkaiBoardVisible(board,from:V3(board.pos.x,-6.42+World.rinkaiRise(board.pos.x),z))
    }
    let departures = facing.flatMap { face -> [Sign] in
        var rows = face, footer = face
        let height = face.height ?? 0
        rows.height = height*0.76
        rows.pos.y += height*0.12
        footer.height = height*0.24
        footer.pos.y -= height*0.38
        return [rows,footer]
    }
    let readable = departures.filter { board in
        let x = board.pos.x+3.6*sin(board.yaw)
        let eye = V3(x,-6.42+World.rinkaiRise(x),board.pos.z-side*0.48)
        return rinkaiBoardVisible(board,from:eye)
    }
    verify(departures.count==24 && readable.count==24,"Rinkai departure boards clear in both directions "+track)
    verify(facing.allSatisfy { departure in
        boards.allSatisfy { name in
            abs(name.pos.x-departure.pos.x)>name.width/2+0.3 || abs(name.pos.z-departure.pos.z)>departure.width/2+0.3
        }
    },"Rinkai departure casings separated from R03 panels "+track)
    verify(visible.count==20 && bothRows.count==20,"Rinkai sightlines for both rows "+track)
    verify(facing.filter { $0.yaw>0 }.count==6 && facing.filter { $0.yaw<0 }.count==6,"Rinkai platform directions "+track)
    let safety = rinkaiSigns.filter { ($0.pos.z+545.25)*side>0 }
    verify(safety.filter { $0.text=="R03 finger guard" }.count==164 &&
        safety.filter { $0.text=="R03 stop button" }.count==10,"Rinkai door cautions and stop button decals "+track)
    for car in 1...10 {
        let labels = rinkaiSigns.filter { $0.text.hasPrefix(String(car)+" - ") && ($0.pos.z+545.25)*side>0 }
        verify(labels.count==8 && (1...4).allSatisfy { door in
            let pair = labels.filter { $0.text == "\(car) - \(door)" }
            guard let warning = pair.first(where:{ $0.height==0.55 }),
                  let info = pair.first(where:{ ($0.height ?? 0)<0.55 }) else { return false }
            let x = -9.4+20*Float(car-1)+2.59+4.94*Float(door-1)
            let offset:Float = car==1 && door==1 ? 0.65 : (car==10 && door==4 ? -0.65 : 0)
            let spacing:Float = offset==0 ? 3.28 : 4.61
            return abs((info.pos.x-warning.pos.x)*side-spacing)<0.001 &&
                abs((info.pos.x+warning.pos.x)/2-x-offset)<0.001 && pair.allSatisfy {
                    $0.width==0.316 && abs($0.pos.y-World.rinkaiRise($0.pos.x)+($0.height ?? 0)/2+6.896)<0.001
                }
        },"Rinkai boarding positions "+track+" car "+String(car))
    }
}
do {
    let roofNames = world.signs.filter { $0.text == "国際展示場駅  Kokusai-tenjijo Station" }
    verify(roofNames.count == 1 && roofNames.allSatisfy {
        $0.pos.y-($0.height ?? 0)/2 > 5.28 && $0.pos.x < 90 && $0.pos.z > RinkaiPlan.front
    },"Rinkai name above the west canopy")
    let exits = world.signs.filter { $0.text.hasPrefix("出口 A・B・C") }
    let lamps = world.signs.filter { $0.text == "R03 emergency exit" }
    verify(exits.count == 1 && lamps.count == 1 && exits[0].yaw == lamps[0].yaw &&
           abs(exits[0].pos.x-lamps[0].pos.x) < 0.08 && exits[0].pos.z > lamps[0].pos.z &&
           abs(exits[0].pos.y-lamps[0].pos.y) < 0.05,"Rinkai exit lamp faces the gates inside the centre strip")
    let directories = world.signs.filter { $0.text.hasPrefix("Ariake Garden ") && $0.pos.z < -514 }.sorted { $0.pos.x > $1.pos.x }
    let lockerNotice = world.signs.filter { $0.text == "R03 coin locker notice" }
    let post = RinkaiPlan.exitB.center
    verify(directories.map { $0.text } == ["Ariake Garden Map","Ariake Garden Shops"] && lockerNotice.count == 1 &&
        abs(lockerNotice[0].pos.x-post) < 0.01 && lockerNotice[0].width < 0.36 &&
        cos(lockerNotice[0].yaw) < -0.999 && directories.allSatisfy {
            abs(abs($0.pos.x-post)-2.28) < 0.01 && cos($0.yaw) < -0.999 &&
            $0.pos.y-($0.height ?? 0)/2 > 2.7 && $0.pos.y+($0.height ?? 0)/2 < 3.8 &&
            $0.pos.z > lockerNotice[0].pos.z && $0.width < 4.25
        }, "Rinkai Exit B directory and shops flank the central locker notice")
    let leaves = world.prisms.filter { item in
        item.mat == .clearPane && abs(item.y0-0.08)<0.001 && abs(item.y1-2.63)<0.001 &&
        abs(item.pts[0].x-post)<5.1 && abs(item.pts[2].y-RinkaiPlan.front)<0.001
    }.sorted { $0.pts[0].x < $1.pts[0].x }
    verify(leaves.count==8 && (0..<4).allSatisfy { i in
        let a = leaves[i*2].pts[2].x, b = leaves[i*2+1].pts[0].x
        return b-a>2 && abs((a+b)/2-post-(Float(i)-1.5)*2.55)<0.06
    }, "Rinkai Exit B eight open leaves with four clear passages")
    let glassWalls = world.prisms.filter { $0.mat == .rinkaiGlassBlocks }.sorted { $0.pts[0].x < $1.pts[0].x }
    verify(glassWalls.count == 2 && glassWalls[0].pts[2].x < post-5.1 && glassWalls[1].pts[0].x > post+5.1 &&
        glassWalls.enumerated().allSatisfy { index, wall in
            let columns:Float = index == 0 ? 21 : 23
            return abs(wall.pts[2].x-wall.pts[0].x-columns*0.2) < 0.001 && abs(wall.y1-wall.y0-4) < 0.001
        }, "Rinkai Exit B glass walls flank the doors with 21 and 23 columns")
    verify(RinkaiPlan.flaps.count==4 && RinkaiPlan.flaps.allSatisfy { lane,side in
        let c = RinkaiPlan.flapCenter(lane,side)
        let eye = V3(c.x,1.58,c.z)
        return RinkaiPlan.flapOpening(eye,c)==1 && RinkaiPlan.flapOpening(eye+V3(0,0,0.78*side),c)>0.999 &&
            RinkaiPlan.flapOpening(eye+V3(0.9,0,0),c)==0 && RinkaiPlan.flapOpening(eye+V3(0,0,2),c)==0 &&
            RinkaiPlan.flapOpening(eye-V3(0,8,0),c)==0
    },"Rinkai directional flaps retract only in the approaching lane")
    let shells = world.prisms.filter { $0.mat == .rinkaiGate }
    let readers = world.prisms.filter { $0.mat == .rinkaiTap }
    let boards = world.signs.filter { $0.text == "改札  Ticket Gate" }
    verify(shells.count==14 && readers.count==22 && boards.count==2 && boards.contains { $0.yaw == .pi && $0.pos.z < -540.4 },
           "Rinkai 14 gate housings, 22 active readers and paid-side exit fascia")
    for side:Float in [-1,1] {
        let signs = world.signs.filter { abs($0.pos.z+540.4)<1.1 && ($0.pos.z+540.4)*side>0 }
        verify((1...13).allSatisfy { lane in
            let x = RinkaiPlan.posts[side>0 ? lane : lane-1]-side*0.079
            let mid = (RinkaiPlan.posts[lane-1]+RinkaiPlan.posts[lane])/2
            let ic = [5,6,8,9,12].contains(lane)
            let closed = side<0 && (lane==1 || lane==13)
            let title = closed ? "R03 closed lane" : ic ? "ICカード専用" : lane==4 ? "幅の広い改札" : "裏が黒いきっぷ・定期券"
            let active = side>0 ? lane != 11 : ![1,12,13].contains(lane)
            let tap = readers.contains { ring in
                let center = (ring.pts[0]+ring.pts[12])/2
                return abs(center.x-x)<0.001 && abs(center.y+540.4-side*0.66)<0.001
            }
            return tap==active && signs.contains { $0.text == String(lane) && abs($0.pos.x-x)<0.001 } &&
                signs.contains { $0.text==title && abs($0.pos.x-mid)<0.001 && cos($0.yaw)*side>0.99 &&
                    $0.height==0.186 && abs($0.pos.y-2.475)<0.001 } &&
                signs.contains { $0.text=="IC 専用" && abs($0.pos.x-x)<0.001 } == ic &&
                signs.contains { $0.text=="R03 IC lamp" && abs($0.pos.x-x)<0.001 } == (ic && active) &&
                signs.contains { $0.text=="進入禁止" && abs($0.pos.x-x)<0.001 } != active
        },"Rinkai reader, lane number and suspended panel alignment "+String(side))
    }
}
do {
    let paths = world.prisms.filter { ($0.mat == .rinkaiGuides || $0.mat == .rinkaiStuds) && $0.y0>0 }
    let targets:[[P2]] = [
        [P2(88.1,-545.25),P2(88.95,-545.25),P2(88.95,-544.5),P2(96.45,-544.5),P2(96.45,-535.7),P2(99.3,-535.7),P2(99.3,-527.2)],
        [P2(66.5,-525.3),P2(66.5,-535.7),P2(124.6,-535.7),P2(124.6,-527.3)],
        [P2(90.52,-535.7),P2(90.52,-538.1)],
        [P2(91.45,-535.7),P2(91.45,-534.3)],
        [P2(44.1,-547.07),P2(45.8,-547.07),P2(45.8,-551.5),P2(70.6,-551.5),P2(70.6,-542.05),P2(88.95,-542.05),P2(88.95,-544.5),P2(110.6,-544.5),P2(110.6,-542.05),P2(136.6,-542.05),P2(136.6,-547.07),P2(138.1,-547.07)],
        [P2(69.1,-545.25),P2(70.6,-545.25)],
        [P2(112.1,-545.25),P2(110.6,-545.25),P2(110.6,-542.05)],
        [P2(44.1,-545.25),P2(45.8,-545.25),P2(45.8,-547.07)],
        [P2(136.6,-545.25),P2(138.1,-545.25)]
    ]
    for (i,route) in targets.enumerated() {
        verify(zip(route,route.dropFirst()).allSatisfy { a,b in
            let count = Int(ceil(simd_distance(a,b)/0.03))
            return (0..<count).allSatisfy { j in
                let q = a+(b-a)*((Float(j)+0.5)/Float(count))
                return paths.contains { Poly.contains($0.pts,q) }
            }
        },"Rinkai 1F tactile connection "+String(i+1))
    }
    let paidCrossing = paths.filter { $0.mat == .rinkaiGuides && Poly.contains($0.pts,P2(99.3,-544.5)) }
    verify(paidCrossing.count==1 && !paths.contains { Poly.contains($0.pts,P2(99.3,-542.05)) } &&
        ([88.95,96.45,110.6] as [Float]).allSatisfy { x in
            paths.contains { $0.mat == .rinkaiStuds && Poly.contains($0.pts,P2(x,-544.5)) }
        },"Rinkai paid-side transverse tactile strip and three junctions")
    let clocks = world.signs.filter { $0.text == "R03 clock" }
    let islandClocks = clocks.filter { $0.pos.y < 0 }
    for side:Float in [-1,1] {
        let clear = islandClocks.filter { clock in
            let x = clock.pos.x+3.6*sin(clock.yaw)
            let eye = V3(x,-6.42+World.rinkaiRise(x),clock.pos.z-(clock.pos.x>170 ? 0.65 : 0)+side*1.85)
            return rinkaiBoardVisible(clock,from:eye)
        }
        verify(islandClocks.count==12 && clear.count==12,"Rinkai clock faces from track "+(side>0 ? "1" : "2"))
    }
    let eastFaces = islandClocks.filter { $0.pos.x > 170 }
    for side:Float in [-1,1] {
        let visible = eastFaces.allSatisfy { clock in
            let x = clock.pos.x+3*sin(clock.yaw)
            let centre = clock.pos.z-0.65
            let inner = V3(x,-6.42+World.rinkaiRise(x),centre+side*1.85)
            let lane = V3(x,inner.y,centre+side*2.10)
            let panels = rinkaiSigns.filter { $0.pos.x==clock.pos.x && $0.yaw==clock.yaw }
            let near = panels.filter { $0.text=="R03 clock" || ($0.pos.z-centre)*side>0 }
            return panels.count==3 && near.count==2 && near.allSatisfy { rinkaiBoardVisible($0,from:inner) }
                && panels.allSatisfy { rinkaiBoardVisible($0,from:lane) }
        }
        verify(eastFaces.count==2 && visible,"Rinkai east console both directions from track "+(side>0 ? "1" : "2"))
    }
    let approaches = eastFaces.allSatisfy { clock in
        let x:Float = clock.pos.x>178.1 ? 181.22 : 175.25
        let panels = rinkaiSigns.filter { $0.pos.x==clock.pos.x && $0.yaw==clock.yaw }
        return panels.count==3 && [-544.17,-548.37].allSatisfy { (z:Float) in
            let eye = V3(x,-6.42+World.rinkaiRise(x),z)
            return panels.allSatisfy { rinkaiBoardVisible($0,from:eye) }
        }
    }
    verify(eastFaces.count==2 && approaches,"Rinkai split displays clear from all four preview positions")
    let longView = rinkaiSigns.filter { abs($0.pos.x-178.22)<0.0005 && abs($0.pos.y+4.3429)<0.001 }
    verify(longView.count==3 && longView.allSatisfy { rinkaiBoardVisible($0,from:V3(185.4,-5.927,-545.72)) },
           "Rinkai both split displays and clock clear from the ceiling comparison view")
    let flanges = rinkaiOccluders.filter { item in
        item.mat == .steel && item.pts.count==16 && abs(item.y1+4.35)<0.001 &&
            item.pts.allSatisfy { abs($0.x-178.1)<0.08 }
    }
    let centers = flanges.map { $0.pts[0].y }.sorted()
    let expected:[Float] = [-549.78,-547.875,-545.57,-543.015]
    verify(centers.count==4 && zip(centers,expected).allSatisfy { abs($0-$1)<0.003 },
           "Rinkai split display ceiling flanges and spacing")
    let cases = rinkaiOccluders.filter { item in
        item.mat == .dark && abs(item.y1-item.y0-0.72)<0.001 && item.pts.allSatisfy { abs($0.x-178.1)<0.11 }
    }
    let spans = cases.map { $0.pts.map(\.y) }.compactMap { points -> ClosedRange<Float>? in
        guard let lo = points.min(), let hi = points.max() else { return nil }
        return lo...hi
    }.sorted { $0.lowerBound < $1.lowerBound }
    verify(spans.count==2 && abs(spans[1].lowerBound-spans[0].upperBound-1.53)<0.001 &&
           abs(spans[1].upperBound-spans[1].lowerBound-3.33)<0.001 &&
           abs(spans[0].upperBound-spans[0].lowerBound-2.68)<0.001,"Rinkai east split housings and clear gap")
    verify(clocks.count==13 && clocks.allSatisfy { clock in
        let split = clock.pos.x>170
        let panels = world.signs.filter { panel in
            (panel.text.hasPrefix("1  大井町") || panel.text.hasPrefix("2  新木場")) &&
            panel.yaw==clock.yaw && panel.pos.x==clock.pos.x
        }
        let offsets:[Float] = split ? [-3.20,1.66] : [-1.67,1.67]
        return panels.count==2 && offsets.allSatisfy { offset in
            panels.contains { abs($0.pos.z-clock.pos.z-offset)<0.001 && $0.pos.y==clock.pos.y }
        }
    },"Rinkai departure panels and clock on each joined or split face")
}
for (i,x) in ([93.6,94.5,95.4,96.45,97.5,98.4,99.3,100.2,101.1,102,102.9,103.8,104.7] as [Float]).enumerated() {
    let entry = i != 10
    let start:Float = entry ? -537.9 : -542.05
    let end:Float = entry ? -542.05 : -537.9
    walk("Rinkai gate "+String(i+1),from:V3(x,0,start),[(x,end)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.08)
}
walk("Rinkai gates -> car 4 escalator",from:V3(99.3,0,-528),[(99.3,-542.05),(70.6,-542.05),(70.6,-544.6),(51.4,-544.6),(51.4,-542.3)],expectY:-8.177,area:"Rinkai Line Platform",tolerance:0.23)
walk("Rinkai platform -> car 9 stairs -> gates",from:nil,[(51.4,-541.48),(90,-541.12),(130,-541.78),(160,-542.48),(160,-545.13),(136.6,-545.13),(136.6,-542.05),(99.3,-542.05),(99.3,-535.7)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.23)
walk("Rinkai gates -> car 7 escalator",from:nil,[(99.3,-542.05),(110.6,-542.05),(110.6,-545.92),(130,-545.92),(130,-542.3)],expectY:-7.784,area:"Rinkai Line Platform",tolerance:0.23)
walk("Rinkai platform -> car 2 stairs -> gates",from:nil,[(130,-541.78),(90,-541.12),(51.4,-541.48),(21,-542.3),(21,-545.13),(45.8,-545.13),(45.8,-551.5),(70.6,-551.5),(70.6,-542.05),(99.3,-542.05)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.23)
for (bottom,top) in [(Float(21),Float(45.8)),(160,136.6)] {
    walk("Rinkai end escalator "+String(bottom),from:V3(bottom,-8+World.rinkaiRise(bottom),-547.07),[(top,-547.07)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.2)
}
for side:Float in [-1,1] {
    let paving = world.prisms.filter { part in
        guard (part.mat == .rinkaiStuds || part.mat == .rinkaiGuides) && abs(part.y0+7.997)<0.001 && part.pts.count==4 else { return false }
        return (part.pts[0].y+545.25)*side>0
    }.sorted { $0.pts[0].x < $1.pts[0].x }
    let queues = world.prisms.filter { $0.mat == (side>0 ? .rinkaiQueue1 : .rinkaiQueue2) }
    let warnings = paving.filter { $0.mat == .rinkaiStuds }
    for (surface,pad,count,depth) in [(Mat.rinkaiSill,Mat.rinkaiStuds,40,Float(0.41)),(.rinkaiCabinetBase,.rinkaiGuides,41,0.35)] {
        let strips = world.prisms.filter { $0.mat == surface && ($0.pts[0].y+545.25)*side>0 }
        let tiles = paving.filter { $0.mat == pad }
        let inner = side>0 ? 0 : 3
        let outer = 3-inner
        verify(strips.count==count && tiles.count==count && tiles.allSatisfy { tile in
            strips.contains { strip in
                strip.onRinkaiGrade && abs(strip.y1+7.985)<0.001 &&
                    simd_distance(strip.pts[inner],tile.pts[outer])<0.001 &&
                    simd_distance(strip.pts[inner==0 ? 1 : 2],tile.pts[outer==0 ? 1 : 2])<0.001 &&
                    abs(strip.pts[3].y-strip.pts[0].y-depth)<0.001
            }
        },"Rinkai \(surface) meets all \(count) tactile sections on side \(side)")
    }
    verify(paving.count==81 && warnings.count==40 && queues.count==40 && paving.enumerated().allSatisfy { i,tile in
        let a = tile.pts[0], b = tile.pts[1]
        let width:Float = i%2==0 ? 0.3 : 0.6
        let inner = side>0 ? 0 : 3
        let previous = i==0 ? P2(-11.9,tile.pts[inner].y) : paving[i-1].pts[side>0 ? 1 : 2]
        guard simd_distance(tile.pts[inner],previous)<0.001 && abs(tile.pts[3].y-a.y-width)<0.001 else { return false }
        if i%2==0 { return tile.mat == .rinkaiGuides }
        return tile.mat == .rinkaiStuds && queues.contains { abs($0.pts[0].x+$0.pts[1].x-a.x-b.x)<0.001 }
    } && abs(paving.last!.pts[1].x-193.1)<0.001,"Rinkai continuous guides and 40 paired boarding queues "+String(side))
    let decals = world.prisms.filter { $0.mat == .rinkaiWomen && ($0.pts[0].y+545.25)*side>0 }
    verify(decals.count==4 && decals.allSatisfy { decal in
        decal.pts[0].x>170.6 && queues.contains { queue in decal.pts.allSatisfy { Poly.contains(queue.pts,$0) } }
    },"Rinkai car 10 floor labels "+String(side))
    func strip(_ x:Float)->Float {
        guard let p = paving.first(where: { $0.pts[0].x<=x && x<=$0.pts[1].x })?.pts else {
            verify(false,"Missing tactile paving at "+String(x))
            return -545.25
        }
        let t = (x-p[0].x)/(p[1].x-p[0].x)
        return (p[0].y+p[3].y)/2+t*(p[1].y-p[0].y)
    }
    let edge = strip(80)
    let path:[(Float,Float)] = stride(from:Float(-6),through:189,by:5).map { ($0,strip($0)) }+[(192.2,strip(192.2))]
    walk("Rinkai tactile strip "+String(side),from:V3(-11,-8.489,strip(-11)),path,expectY:-7.473,area:"Rinkai Line Platform",tolerance:0.18)
    walk("Rinkai screen barrier "+String(side),from:V3(80,-8,edge),[(80,edge+side*2)],barrier:true,expectY:-8,area:"Rinkai Line Platform")
}
for (exit,x) in [("A",Float(124.6)),("C",66.5)] {
    walk("Rinkai exit "+exit+" -> tickets",from:V3(x,0,-524),[(x,-535.7),(90.52,-535.7),(90.52,-538.1)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.24)
}
for (i,x) in ([96.225,98.775,101.325,103.875] as [Float]).enumerated() {
    walk("Rinkai Exit B bay "+String(i+1)+" round trip",from:V3(x,0,-535.7),
         [(x,-530.5),(x,-535.7)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.24)
}
walk("Rinkai Exit B fourth bay beside lockers",from:V3(104.5,0,-535.7),
     [(104.5,-530.5),(104.5,-535.7)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.12)
let tactileMaps = world.signs.filter { $0.text=="国際展示場駅  触知案内図" }
verify(tactileMaps.count==1 && tactileMaps.allSatisfy {
    abs(RinkaiPlan.wideGate-$0.pos.x-5)<0.01 && cos($0.yaw)<(-0.999) && $0.pitch<0 &&
    $0.pos.z < RinkaiPlan.front-0.4 && $0.pos.y>1 && $0.pos.y<1.3
},"Rinkai tactile map faces the branch five metres from the wide gate")
walk("Rinkai wide gate to tactile map",from:V3(96.45,0,-542.05),
     [(96.45,-535.7),(91.45,-535.7),(91.45,-534.3)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.19)
walk("Rinkai map to multifunction ticket machine",from:nil,
     [(91.45,-535.7),(90.52,-535.7),(90.52,-538.1)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.19)
walk("Rinkai map pedestal",from:V3(91.45,0,-534.3),[(91.45,-533.46)],barrier:true,expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.18)
let divider = RinkaiPlan.exitB.center
walk("Rinkai Exit B centre mullion",from:V3(divider,0,-535.7),[(divider,-530.5)],
     barrier:true,expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.24)
let liftPlates = world.signs.filter { $0.text.hasPrefix("R03 lift ") }
let liftFront = world.prisms.filter { $0.pts.contains { $0.x>88 && $0.x<95 && abs($0.y+545.25)<4 } }
for level:Float in [-8,0] {
    let plates = liftPlates.filter { $0.text==(level==0 ? "R03 lift 1F" : "R03 lift B1") }
    let eye = V3(level==0 ? 94.8 : 91.5,level+Player.eye,-545.25)
    verify(plates.count==1 && plates.allSatisfy { plate in
        plate.pos.z-plate.width/2 > -545.25+Elevator.rinkaiDoorWidth/2 && sin(plate.yaw)>0.99 &&
            rinkaiBoardVisible(plate,from:eye,obstacles:liftFront)
    },"Rinkai vertical lift directory clear of the opening at "+String(level))
}
let stationLifts = world.elevators.filter { $0.rinkai }
verify(stationLifts.count==1 && stationLifts.allSatisfy { lift in
    lift.stops.count==2 && lift.stops.indices.allSatisfy { index in
        let gate = world.solids[lift.barriers[index]]
        let jambs = liftFront.filter { p in
            p.mat == .steel && abs(p.y0-lift.stops[index])<0.001 && abs(p.y1-p.y0-2.67)<0.001
        }
        return abs(gate.hi.y-gate.lo.y-1.18)<0.001 && jambs.count==2 && jambs.allSatisfy { p in
            let gap = p.pts.map { abs($0.y-lift.center.y) }.min() ?? 0
            return abs(gap-0.59)<0.001 && gap>Player.radius+0.17
        }
    }
}, "Rinkai 1.18 m lift opening matches both landing barriers")
let exitBoards = world.signs.filter { $0.text.hasPrefix("C  有明コロシアム") || $0.text=="← A  新交通ゆりかもめ方面" }
let concourseObstacles = world.prisms.filter { item in
    guard let a = item.pts.first else { return false }
    return item.y1>1.57 && item.y0<4 && a.y > -541 && a.y < -532
}
verify(exitBoards.count==2 && exitBoards.allSatisfy { board in
    let eye = V3(board.pos.x,Player.eye,-535.7)
    return rinkaiBoardVisible(board,from:eye,obstacles:concourseObstacles)
},"Rinkai side exit directions clear of shop ceilings and lockers")
for (letter,door) in RinkaiPlan.exits where letter != "B" {
    let labels = world.signs.filter { $0.text=="出口 "+letter+"  Exit "+letter || $0.text=="入口 "+letter+"  Entrance "+letter }
    verify(labels.count==2 && labels.allSatisfy { board in
        let side:Float = board.text.hasPrefix("出口") ? -1 : 1
        let eye = V3(door.center,Player.eye,RinkaiPlan.front+side*2.7)
        return cos(board.yaw)*side>0.99 && rinkaiBoardVisible(board,from:eye,obstacles:concourseObstacles)
    },"Rinkai exit "+letter+" sign visible from the tactile junction and street")
}
let concourseSigns = world.signs.filter { $0.pos.y>0 && (-541 ... -536).contains($0.pos.z) }
let shopOrder = ["生蕎麦  いろり庵きらく","きっぷうりば  Tickets","改札  Ticket Gate","DOUTOR COFFEE","DOUTOR COFFEE"]
let frontages = concourseSigns.filter { shopOrder.contains($0.text) && cos($0.yaw)>0 }
verify(frontages.sorted { $0.pos.x<$1.pos.x }.map(\.text)==shopOrder,"Rinkai Exit C to A storefront and ticket order")
verify(concourseSigns.filter { $0.text=="食券" && $0.pos.x>78 && $0.pos.x<80 }.count==2,"Rinkai two soba order terminals")
let ticketRow:[(Float,Float)] = [85.48,86.74,88,89.26,90.52].map { ($0,-538.05) }
walk("Rinkai C via soba counter to all ticket machines",from:V3(66.5,0,-535.7),
     [(76.1,-535.7),(79.24,-535.7),(85.48,-535.7)]+ticketRow,expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.16)
walk("Rinkai tickets via cafe and lockers to A",from:nil,
     [(90.52,-535.7),(110.2,-535.7),(117.4,-535.7),(124.6,-535.7)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.16)
for x:Float in [76.1,78.84,79.64,110.2,117.4] {
    walk("Rinkai closed shopfront "+String(x),from:V3(x,0,-535.7),[(x,-538)],barrier:true,expectY:0,area:"Kokusai-Tenjijo Station")
}
let rinkaiApproach: [(Float,Float)] = [
    (99.3,-542.05),(99.3,-535.7),(99.3,-527.06),(70.5,-526.9),(66.7,-525.1),
    (53.7,-525.1),(44.8,-516.8),(34.2,-517.1),
    (34.2,-398),(34.2,-373),(34.4,-342.1),(18.75,-325.3),(18.75,-282.2),(9.85,-273),
    (9.85,-267.2),(3,-262),(3,-251),(3,-230),(0,-120)
]
walk("Rinkai lift up",from:V3(95,-8,-543.3),[(89.25,-543.3),(89.25,-545.08),(87.7,-545.08),(86.9,-545.25)],wait:8,expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.2)
walk("Rinkai lift -> gate",from:nil,[(88.95,-545.25),(88.95,-544.5),(96.45,-544.5),(96.45,-535.7),(99.3,-535.7)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.23)
let stepFreePath = Array(rinkaiApproach.dropFirst(2).dropLast(4)) + [(Float(9.85),Float(-237.5))]
let liftJambs = world.prisms.filter { item in
    item.mat == .bayTrim && item.y0<0.3 && item.y1>2 && item.pts.contains { abs($0.y+236.066)<0.001 }
}
verify(liftJambs.count==2 && liftJambs.allSatisfy { item in
    let closest = item.pts.map { abs($0.x-9.85) }.min() ?? 0
    return abs(closest-0.45)<0.001 && closest>Player.radius
},"Yagura ground-floor opening and walking clearance")
walk("Rinkai gates -> Yagura lift",from:nil,stepFreePath,expectY:0,area:"Yagura Lift Walk",tolerance:0.2)
walk("Rinkai step-free ascent",from:nil,[(9.85,-234.5)],wait:4,expectY:World.deck,area:"Yagura Lift",tolerance:0.08)
walk("Rinkai lift -> Big Sight deck",from:nil,[(9.85,-227),(9.85,-217),(0,-217),(0,-120)],expectY:World.deck,area:"Yagura",tolerance:0.2)
walk("Rinkai deck -> lift",from:nil,[(0,-217),(9.85,-217),(9.85,-227),(9.85,-234.5)],wait:4,expectY:0,area:"Yagura Lift",tolerance:0.08)
walk("Rinkai step-free return via fare adjustment",from:nil,Array(stepFreePath.reversed())+[(99.3,-535.7),(96.45,-535.7),(96.45,-544.5),(88.95,-544.5),(88.95,-542.05)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.2)
walk("Rinkai lift down",from:nil,[(89.25,-545.42),(87.7,-545.42),(86.9,-545.25)],wait:4,expectY:-8,area:"Rinkai Line Platform",tolerance:0.2)
walk("Rinkai lift -> platform",from:nil,[(89.25,-545.25),(89.25,-543.3),(95,-543.3)],expectY:-8,area:"Rinkai Line Platform",tolerance:0.2)
walk("Rinkai paid tactile link between escalator landings",from:V3(70.6,0,-545.25),
     [(70.6,-542.05),(88.95,-542.05),(88.95,-544.5),(110.6,-544.5),(110.6,-545.25)],
     expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.2)
walk("Rinkai locker banks",from:V3(99.3,0,-535.7),[(108.02,-535.7),(108.02,-534.7),(108.02,-535.7),(117.4,-535.7),(117.4,-534.7),(117.4,-535.7),(131,-535.7),(131,-538.4)],expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.2)
func checkPromenadeCover() {
    let banners = world.signs.filter { $0.text=="ようこそ  有明ガーデン" || $0.text=="Ariake Garden Promenade" }
    verify(banners.count==2 && banners.allSatisfy {
        $0.yaw == Float.pi && abs($0.pos.y-($0.height ?? 0)/2-2.68)<0.001 && (-374 ... -362).contains($0.pos.z)
    },"Promenade welcome and directory face arriving pedestrians above the walkway")
    let grove = world.trees.filter { abs($0.x)<=31 && (-428 ... -348).contains($0.y) }
    let centers = Dictionary(grouping:grove,by:{ $0.y }).mapValues { $0.count }
    verify(centers == [-418:6,-408:6,-398:3,-378:3,-368:6,-358:6] && grove.allSatisfy { point in
        abs(point.x)>=10 && point.x<30 && world.prisms.contains { p in
            p.mat == .clippedHedge && abs(p.y1-0.58)<0.001 && Poly.contains(p.pts,point)
        }
    },"Promenade 30 planted beds and clear central crossing")
    let front = world.bridgeFaces.filter { f in
        f.4 == .canopy && abs(f.0.z+373)<0.001 && abs(f.0.y-2.68)<0.001
    }
    let crest = front.map { $0.1.y }.max() ?? 0
    verify(front.count==8 && abs(crest-3.84)<0.001,"Promenade welcome arch and lower chord")
    verify(world.signs.filter { $0.text=="Promenade mesh" }.count==12,"Promenade mesh along six bays on both sides")
    verify(!world.signs.contains { $0.text=="↑ 東京ビッグサイト  Tokyo Big Sight" || $0.text=="↑ 国際展示場駅  Kokusai-Tenjijo" },
           "Open sightlines through the rotary and square")
    let panels = world.bridgeFaces.filter { $0.4 == .canopy && $0.0.y > 3 && $0.0.z < -266 }.map { f in
        let pts = [f.0,f.1,f.2,f.3].map { P2($0.x,$0.z) }
        return (pts,pts.reduce(pts[0],simd_min),pts.reduce(pts[0],simd_max))
    }
    let path = rinkaiApproach[2...14].map { P2($0.0,$0.1) }
    for offset:Float in [-1.2,0,1.2] {
        var gaps = 0
        for (a,b) in zip(path,path.dropFirst()) {
            let v = simd_normalize(b-a)
            let n = P2(-v.y,v.x)*offset
            for t in stride(from:Float(0),to:simd_distance(a,b),by:0.25) {
                let q = a+v*t+n
                let sheltered = panels.contains { pts,lo,hi in
                    guard q.x >= lo.x-0.002, q.x <= hi.x+0.002, q.y >= lo.y-0.002, q.y <= hi.y+0.002 else { return false }
                    return Poly.contains(pts,q) || Poly.edgeDistance(pts,q)<0.002
                }
                if !sheltered {
                    if gaps==0 { print("First shelter gap",q) }
                    gaps += 1
                }
            }
        }
        verify(gaps==0,"Rinkai Exit B to Yagura shelter offset "+String(offset)+" gaps "+String(gaps))
    }
}
checkPromenadeCover()
let rinkaiSquareRoute:[(Float,Float)] = Array(rinkaiApproach.prefix(7)) + [
    (44,-516.9),(44,-424.2),(5,-424.2),(5,-385),(3,-327),(3,-262),(3,-251),(3,-230),(0,-120)
]
for z:Float in [-501.9,-480.3,-458.7] {
    walk("Rinkai bus boarding "+String(z),from:V3(34.2,0,z),[(49.68,z),(34.2,z)],expectY:0,area:"Symbol Promenade",worldSpace:true,tolerance:0.24)
}
let busRoofPanels = world.bridgeFaces.filter { f in
    f.4 == .canopy && (48.9 ... 52.8).contains(f.0.x) && (-513 ... -447).contains(f.0.z) && f.0.y>3.4
}
verify(busRoofPanels.count==384 && busRoofPanels.allSatisfy { f in
    [f.0,f.1,f.2,f.3].allSatisfy { $0.y>3.4 && $0.y<3.8 }
},"Rinkai twelve curved bus shelter bays")
let boardingGuide = world.prisms.filter { $0.mat == .safetyYellow && abs($0.y0-0.105)<0.001 && $0.pts.count==4 }
verify(boardingGuide.contains { Poly.contains($0.pts,P2(48,-501.8)) && Poly.contains($0.pts,P2(48,-458.8)) },
       "Rinkai continuous bus stop guide strip")
let busPosts = world.signs.filter { $0.text=="R03 bus stop" }
verify(busPosts.count==6 && busPosts.filter { $0.yaw == Float.pi }.count==3,"Rinkai three double-sided bus posts")
let rotaryTrees = world.trees.filter { abs($0.x-39.8)<0.01 && $0.y < -445 && $0.y > -515 }
verify(rotaryTrees.count==9 && rotaryTrees.allSatisfy { t in [-501.9,-480.3,-458.7].allSatisfy { abs(t.y-$0)>1.7 } },"Rinkai planted strip beside the open aisle")
walk("Rinkai curb guide both ways",from:V3(48,0,-501.9),[(48,-480.3),(48,-458.7),(48,-501.9)],expectY:0,area:"-",worldSpace:true,tolerance:0.24)
walk("Rinkai gates via open square to deck",from:V3(99.3,0,-542.05),Array(rinkaiSquareRoute.dropFirst()),expectY:World.deck,area:"Yagura",worldSpace:true,tolerance:0.24)
walk("Big Sight via open square to gates",from:nil,Array(rinkaiSquareRoute.dropLast().reversed()),expectY:0,area:"Kokusai-Tenjijo Station",worldSpace:true,tolerance:0.24)
walk("Rinkai station -> Big Sight deck",from:V3(99.3,0,-542.05),Array(rinkaiApproach.dropFirst()),expectY:World.deck,area:"Yagura",tolerance:0.24)
walk("Big Sight deck -> Rinkai station",from:nil,Array(rinkaiApproach.dropLast().reversed()),expectY:0,area:"Kokusai-Tenjijo Station",tolerance:0.24)
for side:Float in [-1,1] {
    walk("South truck ramp parapet "+String(side), from:V3(-49.2,u/2,440.8),
         [(-49.2,440.8+side*5)],barrier:true,expectY:u/2,area:"-")
}
// Open ends connect the narrow path back to the south apron.
for z:Float in [408,422,439,446] {
    let path = P2(-122,z)
    verify(world.resolve(path,y:0)==path && world.resolve(P2(-123.7,z),y:0)==nil &&
           world.resolve(P2(-120.55,z),y:0)==nil,"P3 fence and retaining wall flank path "+String(z))
}
for z:Float in [405.8,448.2] {
    let end = P2(-123.7,z)
    verify(world.resolve(end,y:0)==end,"P3 fence end remains accessible "+String(z))
}
do {
    let plates = world.prisms.filter { piece in
        piece.y0 == 0 && piece.y1 == 0.36 && piece.pts.allSatisfy {
            abs($0.x+123.7)<0.12 && $0.y>=407 && $0.y<=447
        }
    }
    let yellowBays = plates.indices.filter { plates[$0].mat == .safetyYellow }
    verify(plates.count == 33 && yellowBays == [7,10,13,16,19,22,25,28,31] &&
           plates.filter { $0.mat == .red }.count == 24,"Quay red lead-in and nine yellow marker bays")
}
walk("P3 quay path",from:V3(-122,0,406),[(-122,448)],expectY:0,area:"-",worldSpace:true)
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
let garageTop = SouthGarage.heights[7]
let parkedX:Float = -85.1+18.5*2.83
walk("P3 occupied roof bay",from:V3(parkedX,garageTop,405),[(parkedX,400.54)],barrier:true,expectY:garageTop,area:"South Parking",worldSpace:true)
let emptyX = parkedX-2.83
walk("P3 neighbouring empty roof bay",from:V3(emptyX,garageTop,405),[(emptyX,400.54)],expectY:garageTop,area:"South Parking",worldSpace:true)
for i in 1...7 {
    let floorY = SouthGarage.heights[i]
    let cars = world.garageCars.filter { $0.floor==floorY }
    verify(!cars.isEmpty && cars.allSatisfy { world.resolve($0.center,y:floorY)==nil },
           "P3 parked cars block walking on "+SouthGarage.labels[i])
    let markings = world.ribbons.filter { line in
        line.mat == .lotStripe && abs(line.y-floorY-0.064)<0.002 &&
        line.line.count==2 && abs(line.line[0].x-line.line[1].x)<0.001 &&
        line.line[1].y-line.line[0].y>5
    }
    verify(cars.allSatisfy { c in
        let bounds = c.footprint(-2.27,-1.03,4.54,2.06)
        let row = markings.filter { $0.line[0].y<c.center.y && $0.line[1].y>c.center.y }
        let xs = row.map { $0.line[0].x }
        guard let left = xs.filter({$0<c.center.x}).max(),
              let right = xs.filter({$0>c.center.x}).min(),
              let stripe = row.first(where:{$0.line[0].x==left}) else { return false }
        let pitch:Float = c.forward.y>0 ? 2.83 : 2.79
        return abs(right-left-pitch)<0.002 && bounds.allSatisfy { p in
            p.x>left+0.05 && p.x<right-0.05 && p.y>stripe.line[0].y && p.y<stripe.line[1].y
        }
    },"P3 cars clear the aisles on "+SouthGarage.labels[i])
}
let roofCars = world.garageCars.filter { $0.floor == garageTop }
verify(roofCars.count==12 && roofCars.filter { $0.forward.y>0 }.count==10,"P3 roof occupancy follows hall and middle rows")
verify(world.garageCars.allSatisfy { $0.floor>0 },"P3 accessible bays remain open")
walk("P3 entrance to accessible bays",from:V3(-2,0,405),[(-80,405),(-76.35,401)],expectY:0,area:"South Parking",worldSpace:true)
for i in 0..<8 {
    let x:Float = -76.35+Float(i/2)*8.61+Float(i%2)*3.52
    walk("P3 accessible space \(i) to lifts",from:V3(x,0,401),[(x,405),(-88.65,405),(-88.65,402)],expectY:0,area:"South Parking",worldSpace:true)
}
for (j,x) in SouthGarage.lifts.enumerated() {
    let y:Float = j==0 ? World.deck : World.upper
    walk("P3 enter car \(j)",from:V3(x,0,402.5),[(x,398.8)],wait:j==0 ? 2.4 : 13.4,expectY:y,area:"South Parking",worldSpace:true,tolerance:0.1)
    walk("P3 lift \(j) to South Halls",from:nil,[(x,404),(-94,404),(-94,393),(-94,385)],expectY:y,area:j==0 ? "South Concourse" : "South Gallery",worldSpace:true,tolerance:0.12)
}
walk("car park 5F -> South 4F gallery", from: V3(-80, World.upper, 404), [(-94,404),(-94,393),(-94,385)], expectY: World.upper, area: "South Gallery")
walk("car park 2F -> South 2F", from: V3(-80, World.deck, 404), [(-96, 404), (-96.7, 393), (-96.05, 390.8), (-94, 389.6), (-94, 385)], expectY: World.deck, area: "South Concourse 2F")
for side:Float in [-1,1] {
    let lane = Float(-175.15)+side*2.38
    let seats = world.beams.filter { $0.mat == .u11Bench && ($0.p0.z+175.15)*side>0 }
    verify(seats.count==3 && seats.allSatisfy { $0.p1.y>$0.p0.y && abs($0.p0.z+175.15)<0.2 },
           "U11 three inclined seat backs on side \(side)")
    let shells = world.bridgeFaces.filter { $0.4 == .u11Bench && ($0.0.z+175.15)*side>0 }
    verify(shells.count == 18 && shells.allSatisfy { f in
        simd_cross(f.1-f.0,f.2-f.0).y > 0
    } && seats.allSatisfy { seat in
        shells.contains { f in simd_distance((f.0+f.3)/2,seat.p0)<0.001 }
    },"U11 curved seat surfaces meet the three backs on side \(side)")
    let pans = shells.filter { simd_distance($0.0,$0.1)>0.2 }
    verify(pans.count == 3 && pans.allSatisfy { f in
        let mesh = MeshBuilder()
        mesh.punchedSeat(f.0,f.1,f.2,f.3)
        return mesh.geometry().element(at:0).primitiveCount == 14*(31*16+4)
    },"U11 fourteen rows of staggered openings in each seat pan on side \(side)")
    let caps = world.bridgeFaces.filter { $0.4 == .u11BenchCap && ($0.0.z+175.15)*side>0 }
    verify(caps.count == 48 && caps.filter { abs($0.0.x-$0.2.x)<0.001 }.count == 24,
           "U11 closed metal backrest caps on side \(side)")
    let liners = world.bridgeFaces.filter { f in
        f.4 == .u11BinInterior && (f.0.z+175.15)*side>0 && abs(f.0.y-f.2.y)<0.001 && abs(f.0.x-f.2.x)>0.4
    }
    verify(liners.count==3 && liners.allSatisfy { $0.0.y>13.66 && $0.0.y<13.67 },
           "U11 bin liners above the cabinet tops on side \(side)")
    let cutouts = world.bridgeFaces.filter { f in
        f.4 == .u11BinInterior && (f.0.z+175.15)*side>0 && f.0.y-f.3.y>0.1
    }
    for (name,count) in [("U11 cans",48),("U11 paper",24),("U11 waste",24)] {
        let labels = world.signs.filter { $0.text==name && ($0.pos.z+175.15)*side>0 }
        verify(labels.count == 1 && labels.allSatisfy { label in
            cutouts.filter { abs($0.0.x-label.pos.x)<0.2 }.count == count &&
            world.signs.contains { $0.text==name+" ja" && $0.yaw==label.yaw && abs($0.pos.x-label.pos.x)<0.001 }
        },"\(name) recessed openings and bilingual labels on side \(side)")
    }
    if side > 0 {
        let hangers = world.prisms.filter { item in
            item.mat == .steel && item.y1 > 17 && item.y0 < 16.75 &&
            item.pts.allSatisfy { (-204.8 ... -149.4).contains($0.x) && abs($0.y+175.15)<1.2 }
        }
        verify(hangers.count == 10 && hangers.allSatisfy { item in
            let r = item.pts.reduce(Float(0)) { $0+$1.y+175.15 } / Float(item.pts.count)
            return abs(item.y1-(17.32-0.019*r*r))<0.001
        },"U11 stair, lamp and lift hangers terminate at the roof soffit")
    }
    let glazing = world.beams.filter { $0.mat == .u11Skylight && ($0.p0.z+175.15)*side>0 }
    let apertures = Dictionary(grouping:glazing,by:{ $0.p1.x })
    let centers = apertures.keys.sorted()
    verify(centers.count == 11 && zip(centers,centers.dropFirst()).allSatisfy { abs($1-$0-4.4)<0.001 } &&
           apertures.values.allSatisfy { pair in
               pair.count==2 && pair[0].p1==pair[1].p1 && abs(pair[0].p0.z-pair[1].p0.z)==2 &&
               pair.allSatisfy { abs($0.width-1.84)<0.001 && $0.p1.y>$0.p0.y }
           },"U11 eleven separate skylights on side \(side)")
    let braces = world.beams.filter {
        $0.mat == .portalRod && abs($0.p0.y-15.48)<0.001 && abs(($0.p0.z+175.15)*side-3.08)<0.001
    }
    verify(glazing.allSatisfy { pane in
        [-0.5,0.5].allSatisfy { (offset:Float) in
            let corner = pane.p0+V3(offset*pane.width,-0.37,0)
            return braces.contains { abs($0.p0.x-pane.p0.x)<0.001 && simd_distance($0.p1,corner)<0.001 }
        }
    },"U11 column braces meet all skylight corner sockets on side \(side)")
    walk("U11 full boarding aisle",from:V3(-203.8,13,lane),[(-150.3,lane)],expectY:13,area:"Platform",worldSpace:true)
    walk("U11 screen wall",from:V3(-186.3,13,lane),[(-186.3,lane+side*2.5)],barrier:true,expectY:13,area:"Platform",worldSpace:true)
    verify(!world.prisms.contains { item in
        item.mat == .rail && abs(item.y1-14.12)<0.005 &&
        item.pts.contains { abs($0.y+175.15-side*4.46)<0.2 } && abs(Poly.area(item.pts))>3
    },"No extra deck rail along platform screens \(side)")
    let track = side > 0 ? "2" : "1"
    let displays = world.signs.filter { $0.text.hasPrefix("U11 departures ") && ($0.pos.z+175.15)*side>0 }
    let clocks = world.signs.filter { $0.text=="U11 clock" && ($0.pos.z+175.15)*side>0 }
    verify(displays.count == 2 && clocks.count == 2 && displays.allSatisfy { display in
        let facing = sin(display.yaw)
        let end = facing*side>0 ? "left" : "right"
        return display.text == "U11 departures "+track+" "+end && display.pos.y > 15.3 &&
            abs(display.pos.x+176.5)<0.15 && clocks.contains { clock in
                abs(clock.pos.x-display.pos.x)<0.04 && clock.yaw == display.yaw &&
                (display.pos.z-clock.pos.z)*side>(display.width+clock.width)/2
            }
    } && sin(displays[0].yaw)*sin(displays[1].yaw) < -0.99,
    "U11 track "+track+" displays and clocks face both approaches")
    let markers = world.signs.filter { $0.text=="U11 emergency "+track }
    verify(markers.count==3 && markers.allSatisfy { ($0.pos.z+175.15)*side>2.8 && abs($0.pos.x+174.2)<0.25 },
           "U11 emergency marker on track "+track)
    let pads = world.prisms.filter { p in
        p.mat == .u11Studs && abs(p.y1-13.08)<0.001 && abs(Poly.area(p.pts)-1.58*0.48)<0.01 &&
        p.pts.allSatisfy { abs($0.y+175.15-side*3.11)<0.25 } &&
        p.pts.contains { abs($0.y+175.15-side*2.72)<=0.15 }
    }
    verify(pads.count == 12,"U11 two boarding positions per car on side \(side)")
    let doors = pads.map { pad in pad.pts.reduce(Float(0)) { $0+$1.x }/4 }.sorted(by:>)
    if doors.count == 12 {
        if side > 0 {
            let runningStrips = world.prisms.filter { strip in
                strip.mat == .asphalt && abs(strip.y1-12.21)<0.001 && strip.pts.allSatisfy { $0.y > -175.15 }
            }
            verify(world.u11Wheels.count == 24 && doors.allSatisfy { door in
                let wheels = world.u11Wheels.filter { abs($0.x-door)<0.001 }
                return wheels.count == 2 && wheels.allSatisfy { wheel in
                    runningStrips.contains { strip in
                        abs(strip.y1+0.31-wheel.y)<0.001 && Poly.contains(strip.pts,P2(wheel.x,wheel.z))
                    }
                }
            },"U11 every axle meets both running strips at a boarding position")
        }
        let kickPlates = world.prisms.filter { item in
            item.mat == .u11Sash && abs(item.y1-13.674)<0.001 &&
            item.pts.allSatisfy { abs(($0.y+175.15)*side-4.46)<0.06 }
        }
        verify(kickPlates.count == 24 && kickPlates.allSatisfy { item in
            item.pts.allSatisfy { point in doors.allSatisfy { abs($0-point.x)>0.81 } }
        },"U11 fixed screen panels clear every boarding opening on side \(side)")
        let labels = world.signs.filter {
            $0.text.hasPrefix("U11 door ") && ($0.pos.z+175.15)*side>0
        }.sorted { $0.pos.x>$1.pos.x }
        let aligned = zip(labels,doors).enumerated().allSatisfy { index,pair in
            let (label,door) = pair
            return label.text == "U11 door "+String(index/2+1)+" "+String(index%2+1) &&
                abs(label.pos.x-door)<0.65 && abs((label.pos.z+175.15)*side-4.41)<0.03 &&
                cos(label.yaw)*side < -0.99
        }
        verify(labels.count == 12 && aligned,"U11 car and door sequence from the Toyosu end on side \(side)")
        let warnings = world.signs.filter { $0.text == "U11 door-warning" && ($0.pos.z+175.15)*side>0 }
        verify(warnings.count == 12 && labels.allSatisfy { label in
            warnings.contains { warning in
                guard let height = warning.height, let labelHeight = label.height else { return false }
                let fits = warning.pos.y+height/2 < label.pos.y-labelHeight/2
                return fits && abs(warning.pos.x-label.pos.x)<0.001 && warning.yaw==label.yaw
            }
        },"U11 warning below each door number on side \(side)")
        let boards = world.signs.filter { $0.text.hasPrefix("U11 next ") && ($0.pos.z+175.15)*side>0 }
        let stop = side>0 ? "U11 next U10" : "U11 next U12"
        verify(boards.count == 6 && boards.allSatisfy { $0.text == stop && cos($0.yaw)*side < -0.99 },
               "U11 next station on side \(side)")
        let access = world.solids.filter { $0.isRamp && abs($0.rampYB-13)<0.01 && abs($0.rampB.y+175.15)<0.01 }
        for (index,name) in [(4,"escalator"),(6,"lift"),(8,"stair")] {
            let near: (Float) -> Bool = { abs($0-(index == 4 ? 1.69 : 0)-doors[index])<2.2 }
            let match = index == 6 ? world.elevators.contains { near($0.door.x) && abs($0.door.y+175.15)<0.01 } :
                access.contains { near($0.rampB.x) && ($0.conveyor != 0) == (index == 4) }
            verify(match,"U11 \(name) by car \(index/2+1) door 1 on side \(side)")
        }
    }
    for end:Float in [-209.8,-143.4] {
        let rails = world.ribbons.filter { strip in
            guard strip.mat == .asphalt, abs(strip.y-12.21)<0.001, let first = strip.line.first else { return false }
            return abs(first.x-end)<0.01 && (first.y+175.15)*side>0
        }
        let far:Float = end < -200 ? -291.45 : -39.9
        let track:Float = end < -200 ? -174.7+side*2.1 : -175.45+side*2.25
        let ordered = rails.sorted { $0.line[0].y<$1.line[0].y }
        let joined = ordered.count == 2 && ordered.enumerated().allSatisfy { i,strip in
            let offset:Float = i==0 ? -0.85 : 0.85
            let start = P2(end,-175.15+side*5.9+offset)
            guard let last = strip.line.last else { return false }
            return simd_distance(strip.line[0],start)<0.01 && simd_distance(last,P2(far,track+offset))<0.01 &&
                zip(strip.line,strip.line.dropFirst()).allSatisfy { abs($0.y-$1.y)<0.4 && abs($0.x-$1.x)<3.5 }
        }
        verify(joined,"U11 paired running strips at end \(end) on side \(side)")
    }
    let strips = world.prisms.filter { p in
        p.mat == .light && abs(p.y1-(d+3.54))<0.002 &&
        p.pts.allSatisfy { $0.x > -175.2 && $0.x < -161.4 && (2.98...3.14).contains(($0.y+175.15)*side) }
    }
    verify(strips.count == (side<0 ? 2 : 4) && strips.allSatisfy { lamp in
        world.prisms.contains { ceiling in
            ceiling.mat == .u11Ceiling && abs(ceiling.y0-lamp.y1)<0.002 &&
            lamp.pts.allSatisfy { Poly.contains(ceiling.pts,$0) }
        }
    },"U11 fixtures meet the concourse ceiling on side \(side)")
}
verify(world.elevators.contains { lift in
    lift.u11 && lift.compactDoors && lift.stops == [d,13] && lift.barriers.count==2 && lift.barriers.allSatisfy { index in
        let barrier = world.solids[index]
        return simd_distance(barrier.hi-barrier.lo,P2(0.24,1.56))<0.001
    }
},"U11 lift barrier fits the opening")
for (name,side) in [("U11 enter",Float(1)),("U11 closed",Float(-1))] {
    let indicators = world.signs.filter { $0.text==name }
    verify(indicators.count==2 && indicators.allSatisfy {
        ($0.pos.z+175.15)*side*($0.pos.y>13 ? -1 : 1)>1.25
    },"U11 landing markers "+name)
}
verify(world.signs.contains { sign in
    sign.text=="U11 gate" && simd_distance(P2(sign.pos.x,sign.pos.z),P2(-136.8,-175.5))<0.25
},"U11 gate header aligns with the mapped ticket barrier")
walk("U11 deck to extended concourse",from:V3(-123.5,d,-175),
     [(-128.5,-175),(-140,-175),(-148.6,-175)],expectY:d,area:"Station",worldSpace:true)
walk("U11 street to terminal deck",from:V3(-42.84,0.24,-114.92),
     [(-42.84,-117.8),(-46.1,-117.8)],wait:6,expectY:d,area:"Terminal Lift",worldSpace:true,tolerance:0.22)
walk("U11 step-free deck to wide gate",from:nil,
     [(-42.84,-117.8),(-42.84,-100),(-46.8,-99.5),(-97.6,-152.5),(-123.5,-152.5),(-123.5,-175),
      (-127.85,-175),(-129.5,-171.69),(-138.7,-171.69)],expectY:d,area:"Station",worldSpace:true,tolerance:0.25)
walk("U11 wide gate to island by lift",from:nil,
     [(-139.5,-172.65),(-170,-172.65),(-170,-175.15),(-178.9,-175.15)],wait:8,expectY:13,area:"Platform",worldSpace:true)
walk("U11 return lift to wide gate",from:nil,[(-174,-175.15),(-178.9,-175.15)],wait:6,expectY:d,area:"Station",worldSpace:true)
walk("U11 step-free return to street",from:nil,
     [(-170,-175.15),(-170,-172.65),(-139.5,-172.65),(-138.7,-171.69),(-129.5,-171.69),(-127.85,-175),
      (-123.5,-175),(-123.5,-152.5),(-97.6,-152.5),(-46.8,-99.5),(-42.84,-100),(-42.84,-117.8),(-46.1,-117.8)],
     wait:6,expectY:0.24,area:"Terminal Lift",worldSpace:true,tolerance:0.22)
walk("U11 1B to Ariake Frontier",from:V3(-128,d,-175),
     [(-123.5,-175),(-123.5,-197.4),(-85.2,-197.4),(-85.2,-205.5)],expectY:d,area:"Ariake Frontier Link",worldSpace:true)
walk("U11 Frontier entrance limit",from:nil,[(-85.2,-209)],barrier:true,expectY:d,area:"Ariake Frontier Link",worldSpace:true)
walk("U11 Frontier return to tactile map",from:nil,
     [(-85.2,-197.4),(-123.5,-197.4),(-123.5,-173.5),(-121.05,-173.5)],expectY:d,area:"Station Walkway",worldSpace:true,tolerance:0.23)
walk("U11 tactile map barrier",from:nil,[(-119,-173.5)],barrier:true,expectY:d,area:"Station Walkway",worldSpace:true)
walk("platform->gates->plaza->entrance hall", from: V3(-201.8, 13, -177.7),
     [(-169.5, -177.7), (-168.6, -175.9), (-153, -175.9), (-149, -175.9), (-146, -175.1), (-123.5, -175), (-123.5, -154),
      (-110, -152.6), (-97.6, -152.5), (-46.8, -99.5), (-25, -80), (-21, -70.2), (0.6, -70.2), (0.6, -53), (0, -50), (0, -30), (21, -14), (33, -9.15), (43, -9.15), (56, -4), (100, -4)], expectY: d, area: "Entrance Hall")
walk("concourse->stairs->platform", from: V3(-130.5,d,-175), [(-133.5,-175.1),(-138.5,-175.1),(-146,-172.4),(-172,-172.1),
     (-181.6,-172.1),(-181.6,-175.15),(-191.4,-175.15),(-191.4,-177.6)],expectY:13,area:"Platform")
for (exit,z,side) in [("2A",Float(-153.5),Float(1)),("1A",-196.7,-1)] {
    let panels = world.bridgeFaces.filter { f in
        f.4 == .u11Rib && abs(f.0.z-z-side*0.93)<2.17 && f.0.x >= -145 && f.0.x <= -126.48
    }
    verify(panels.count == 60 && panels.allSatisfy { f in
        simd_cross(f.1-f.0,f.2-f.0).y > 0
    },exit+" six opaque vaulted roof bays")
    let panes = world.stationVault.filter { abs($0.0.z-z-side*0.93)<2.17 }
    verify(panes.count == 10 && panes.allSatisfy { f in
        abs(f.0.z-f.2.z)<0.001
    },exit+" glazing confined to the side walls")
    let motor = z+side*2.1
    walk(exit+" street approach",from:V3(-152,0,z),[(-144.5,z),(-143.76,z)],expectY:0,area:"Station Exit "+exit,worldSpace:true,tolerance:0.12)
    walk(exit+" stairs up",from:V3(-145,0,z),[(-123.5,z),(-123.5,-175)],expectY:d,area:"Station Walkway",worldSpace:true)
    walk(exit+" stairs down",from:nil,[(-123.5,z),(-145,z)],expectY:0,area:"-",worldSpace:true)
    walk(exit+" ride from street",from:V3(-142.8,0,motor),[(-141.2,motor)],wait:19,expectY:d,area:"Station Exit "+exit,worldSpace:true,tolerance:0.1)
    walk(exit+" escalator exit to gates",from:nil,[(-123.5,motor),(-123.5,-175),(-129,-175)],expectY:d,area:"Station",worldSpace:true)
    for (x,h) in [(Float(-133.44),d-1.92),(-138.88,d-3.84)] {
        verify([-0.6,0,0.6].allSatisfy { abs(world.ground(P2(x+$0,z),y:h)-h)<0.01 },exit+" flat landing at x=\(x)")
        walk(exit+" landing divider",from:V3(x,h,z),[(x,motor)],barrier:true,expectY:h,area:"Station Exit "+exit,worldSpace:true)
    }
}
walk("U11 1A past the waterfront map and lamp",from:V3(-156,0,-194.35),
     [(-150.91,-194.35),(-145,-194.35),(-140,-194.35)],expectY:0,area:"-",worldSpace:true)
walk("U11 1A map to stair handrails",from:V3(-150.91,0,-194.35),
     [(-146.9,-194.35),(-146.9,-196.28),(-143.76,-196.28)],expectY:0,area:"Station Exit 1A",worldSpace:true,tolerance:0.12)
walk("U11 1A map to escalator",from:V3(-150.91,0,-194.35),
     [(-146.9,-194.35),(-146.9,-198.8),(-143.88,-198.8)],expectY:0,area:"Station Exit 1A",worldSpace:true,tolerance:0.12)
for side:Float in [-1,1] {
    let marks = world.signs.filter { abs($0.pos.x+136.8-side*1.11)<0.05 && abs($0.pos.y-d-0.684)<0.01 }
    verify(marks.filter { $0.text=="U11 IC" }.count==2 &&
           marks.filter { $0.text=="U11 entry arrow" }.count==2 &&
           marks.filter { $0.text=="U11 no entry" }.count==4,
           "U11 ticket slots, IC legends and closed lane indicators on side \(side)")
    for (lane,z) in [Float(-178.525),-177.36,-176.285,-175.13,-174.03,-172.935,-171.635].enumerated() {
        walk("U11 gate lane \(lane+1) from side \(side)",from:V3(-136.8+side*2.35,d,z),
             [(-136.8-side*2.35,z)],barrier:[0,1,2,4].contains(lane),expectY:d,area:"Station",worldSpace:true)
    }
}
verify(world.u11Wheels.count == 24 && world.u11Wheels.allSatisfy { wheel in
    let tread = P2(wheel.x,wheel.z)
    return world.prisms.contains {
        $0.mat == .asphalt && abs($0.y1-wheel.y+0.31)<0.002 && Poly.contains($0.pts,tread)
    }
},"U11 all six cars rest on the two running strips")
walk("U11 locker payment panel approach",from:V3(-161.76,d,-171.5),[(-161.76,-167.3)],
     expectY:d,area:"Station",worldSpace:true,tolerance:0.08)
walk("U11 lockers stop passage through cabinet",from:V3(-161.76,d,-167.3),[(-161.76,-166.1)],
     barrier:true,expectY:d,area:"Station",worldSpace:true,tolerance:0.08)
walk("U11 clear aisle beside shop trolley",from:V3(-138.25,d,-178.525),[(-140.32,-178.525)],
     expectY:d,area:"Station",worldSpace:true,tolerance:0.08)
walk("U11 trolley stops passage into crates",from:V3(-138.94,d,-178.31),[(-138.94,-179.42)],
     barrier:true,expectY:d,area:"Station",worldSpace:true,tolerance:0.08)
walk("U11 shop approach",from:V3(-128.5,d,-175.15),[(-130.7,-175.15),(-130.7,-179.02)],expectY:d,area:"Station")
walk("U11 shared entry back wall",from:V3(-172.35,d,-177.7),[(-172.35,-179.6)],barrier:true,expectY:d,area:"Station")
walk("U11 ticket machines",from:V3(-125,d,-175),[(-128.5,-175),(-129.5,-170),(-132.5,-170)],expectY:d,area:"Station")
walk("U11 north passage to men's entrance",from:V3(-143,d,-175.15),[(-146,-177.8),(-150,-177.8),(-150,-181.6),(-154,-181.2),(-158.6,-180.7)],expectY:d,area:"Station Men's Restroom",worldSpace:true)
walk("U11 men's sight screen",from:V3(-150,d,-180.2),[(-152,-180.2)],barrier:true,expectY:d,area:"Station Men's Restroom",worldSpace:true)
for (number,x,z,facing) in [("1",Float(-166.4),Float(-167.7),Float(1)),("2",-167.5,-174.6,-1)] {
    walk("U11 accessible toilet \(number) door",from:V3(x+facing*1.6,d,z),[(x-facing*0.5,z)],barrier:true,expectY:d,area:"Station",worldSpace:true)
    verify(world.signs.contains { $0.text=="U11 wheelchair \(number)" && abs($0.pos.x-x)<0.1 && sin($0.yaw)*facing > 0.99 },"U11 accessible toilet \(number) faces the aisle")
}
walk("U11 women's entrance",from:V3(-150,d,-177.8),[(-163.6,-177.8),(-163.6,-181.1),(-165.4,-181.1),(-168,-180.8)],expectY:d,area:"Station Women's Restroom",worldSpace:true)
walk("U11 women's east basins",from:V3(-163.6,d,-181.1),[(-161.4,-181.1)],expectY:d,area:"Station Women's Restroom",worldSpace:true)
for (mark,x,z) in [("U11 men",Float(-151.02),Float(-179.25)),("U11 women",-164.62,-179.25),("U11 all",-171.33,-176.35),("U11 all 1",-172.35,-178.77)] {
    verify(world.signs.contains { $0.text==mark && abs($0.pos.x-x)<0.1 && abs($0.pos.z-z)<0.1 && cos($0.yaw)>0.99 },mark+" sign lies flat toward the concourse")
}
walk("U11 shared entrance",from:V3(-163.6,d,-177.8),[(-168.6,-177.8),(-168.6,-175.4),(-172.35,-175.4),(-172.35,-177.7)],expectY:d,area:"Station")
walk("U11 return from north passage",from:V3(-168,d,-177.8),[(-148,-177.8),(-146,-175.15),(-139,-175.15),(-128.5,-175.15)],expectY:d,area:"Station")
walk("station steps to ground", from: V3(-123.5, d, -160), [(-125, -153.5), (-152, -153.5)], expectY: 0, area: "-")
walk("rail holds on plaza edge", from: V3(22, d, -90), [(60, -90)], barrier: true, expectY: d, area: "Entrance Approach")
walk("yagura bridge to ground", from: V3(-25, d, -100), [(3, -112), (3, -262)], expectY: 0, area: "Yagura Forecourt")
walk("plaza->elevator up", from: V3(42, d, -25.8), [(30.6, -25.8)], wait: 7.6, expectY: 35.15, area: "6F")
walk("leave car->6F east corridor", from: nil, [(38.5, -25.8), (38.5, -18.5), (30.6, -17.55), (29, -13)], expectY: 35.15, area: "6F")
walk("escalator 6F->7F", from: nil, [(31, -18.2), (34.2, -17.8), (34.2, -14.5)], wait: 50, expectY: 43.55, area: "7F")
walk("7F->conference hall", from: nil, [(34.2, 8.6), (30, 8.6), (30, -3.4), (24.2, -3.4)], expectY: 43.55, area: "International")
walk("7F->elevator->8F", from: nil, [(29.2, -3.4), (29.2, -0.4), (27.7, 8.6), (38, 10), (38, 17.5), (30.6, 17.5)], wait: 5, expectY: 52.6, area: "8F")
// Leave car 4 and go around the south core to 801's west entrance.
walk("8F room 801", from: nil, [(30.1,20.9),(30.1,28.66),(-6.2,28.66),(-6.2,26.04),(-3.24,26.04)], expectY:52.6, area:"801", worldSpace:true, tolerance:0.1)
walk("called elevator arrives", from: V3(38, 35.15, 19), [], wait: 12, expectY: 35.15, area: "6F")
if let index = world.teleports.firstIndex(where: { $0.name == "Information Counter" }) {
    print("Information startArea",index+1)
}
for (name,x,z,end) in [("Visitor & Business Center",Float(75),Float(6.9),Float(17.6)),
                       ("LAWSON Entrance",109.5,4.5,18.7),("PRONTO",131.5,4,18.6),("Service Corner",73.4,-10.7,-23.5)] {
    walk(name+" enter",from:V3(x,d,z),[(x,end)],expectY:d,area:name,worldSpace:true,tolerance:0.12)
    walk(name+" return",from:nil,[(x,z)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
}
walk("LAWSON glazing",from:V3(103,d,10),[(103,14)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("LAWSON middle aisle",from:V3(109.5,d,16.5),[(103,16.5)],expectY:d,area:"LAWSON",worldSpace:true)
walk("PRONTO order counter",from:V3(122,d,4),[(122,12)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Copy stations",from:V3(75,d,16.5),[(70.5,16.5),(70.5,19)],expectY:d,area:"Visitor",worldSpace:true)
walk("Service Corner carts",from:V3(69,d,-12),[(69,-16)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Business center to West exit",from:V3(75,d,11),[(62.7,11),(62.7,21)],expectY:d,area:"Entrance Hall",worldSpace:true)
let terminalView = world.teleports.first { $0.name=="Information Terminal" }!
walk("Information terminal to counter",from:terminalView.pos,[(60,-11.8),(61.85,-12.2),(63,-14.6)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.1)
let counterPanels = world.prisms.filter { $0.mat == .guideShell && abs($0.y0-d-0.59)<0.001 }
verify(counterPanels.count==48 && counterPanels.allSatisfy { panel in
    let radii = panel.pts.map { simd_distance($0,P2(60,-14.65)) }
    return radii.count==4 && radii.allSatisfy { abs($0-1.54)<0.001 || abs($0-1.94)<0.001 }
},"Hollow information counter has a continuous 400 mm visitor ledge")
for theta:Float in [0.52,0.94,1.57,2.20,2.62] {
    let q = P2(60,-14.65)+P2(cos(theta),sin(theta))*1.82
    verify(world.resolve(q,y:d)==nil,"Information desk arc blocks crossing at "+String(theta))
}
walk("Information counter front",from:V3(60,d,-6.5),[(60,-14)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
verify(abs(rider.pos.x-60)<0.03 && abs(rider.pos.z+12.36)<0.03,"Head-on information desk approach stops at centre")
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
}
for side:Float in [-1,1] {
    let head = V3(32,23.65,side*12.92)
    let fan = world.beams.filter { $0.mat == .portalRod && simd_distance($0.p0,head)<0.01 && $0.p1.x==41.5 }
    verify(fan.count==4 && (0...3).allSatisfy { i in
        let foot = EntranceRoof.frames[1].point(side,Float(i)/3)
        return fan.contains { simd_distance($0.p1,foot)<0.01 }
    },"Entrance roof stays meet rear rafter at eave, two joints and ridge \(side)")
}
if let i = world.teleports.firstIndex(where:{$0.name=="Entrance Hall Gable"}) {
    print("Gable startArea",i+1)
    walk("Gable view to left entrance bay",from:world.teleports[i].pos,[(15,-6),(34,-5.75)],expectY:d,area:"Entrance Hall",worldSpace:true)
}
for s:Float in [-1,1] {
    let lane = s*14.38
    walk("Side entrance from plaza \(s)",from:V3(17,d,lane),[(31.9,lane),(33.5,s*15.42),(38,s*15.9),(44,s*15),(44,s*10),(52,s*7)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
    walk("Side entrance exit \(s)",from:nil,[(44,s*10),(44,s*15),(38,s*15.9),(33.5,s*15.42),(31.9,lane),(20,lane)],expectY:d,area:"Entrance Plaza",worldSpace:true,tolerance:0.12)
    walk("Side entrance from lifts \(s)",from:V3(33.12,d,s*22.4),[(33.12,s*15.9),(39,s*15.9),(51,s*14.5)],expectY:d,area:"Entrance Hall",worldSpace:true,tolerance:0.12)
    walk("Side entrance fixed glass \(s)",from:V3(32.9,d,s*17.95),[(36,s*17.95)],barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true)
}
let canopyView = world.teleports.first { $0.name=="Entrance Canopy Sign" }!
// Compare the projected spans from the same plaza viewpoint. Perspective
// foreshortens the board because it hangs behind the leading roof edge.
func canopySpan(_ panel:PrismItem)->Float {
    let x = panel.pts.map { $0.x }.min()!
    let z = panel.pts.map { $0.y }
    let v = (panel.y0+panel.y1)/2-canopyView.pos.y-Player.eye
    let depth = (x-canopyView.pos.x)*cos(canopyView.pitch)+v*sin(canopyView.pitch)
    return (z.max()!-z.min()!)/depth
}
if let board = world.prisms.first(where: { $0.mat == .portalPost && Poly.contains($0.pts,P2(18,0)) }),
   let roofLip = world.prisms.first(where: { $0.mat == .roof && Poly.contains($0.pts,P2(16.4,0)) && abs($0.y1-d-6.91)<0.002 }) {
    let fraction = canopySpan(board)/canopySpan(roofLip)
    verify(fraction>0.47 && fraction<0.56,"Entrance board apparent fraction of roof width \(fraction)")
} else { verify(false,"Entrance canopy board and leading edge") }
let signMounts = world.prisms.filter { p in
    p.mat == .shellMetal && abs(p.y0-d-5.54)<0.002 && abs(p.y1-d-5.91)<0.002 &&
    p.pts.allSatisfy { $0.x>17.94 && $0.x<18.09 }
}
verify(signMounts.count==4 && signMounts.allSatisfy { p in
    let center = (p.pts[0]+p.pts[2])/2
    return world.prisms.contains { $0.mat == .portalPost && abs($0.y1-p.y0)<0.002 && Poly.contains($0.pts,center) }
        && world.prisms.contains { $0.mat == .shellMetal && abs($0.y0-p.y1)<0.002 && Poly.contains($0.pts,center) }
},"Four entrance sign straps join the board to the overhead carrier")
for side:Float in [-1,1] {
    walk("Canopy sightline to entrance \(side)",from:canopyView.pos,[(16,side*5.75),(34,side*5.75)],expectY:d,area:"Entrance Hall",worldSpace:true)
}
let bearingView = world.teleports.first { $0.name=="Canopy Bearings" }!
walk("Canopy bearings to entrance",from:bearingView.pos,[(20,-5.75),(34,-5.75)],expectY:d,area:"Entrance Hall",worldSpace:true)
let canopyFans = world.beams.filter {
    $0.mat == .portalRod && abs($0.p0.y-d-3.98)<0.001 && abs($0.p1.y-d-6.14)<0.001 &&
    (21...27.5).contains($0.p0.x) && abs($0.p0.z)<3
}
let canopySeats = world.prisms.filter {
    $0.mat == .shellMetal && abs($0.y0-d-6.004)<0.001 && abs($0.y1-d-6.175)<0.001
}
let canopyCaps = world.prisms.filter {
    $0.mat == .pierFrame && abs($0.y0-d-3.86)<0.001 && abs($0.y1-d-4.08)<0.001
}
verify(canopySeats.count==13 && canopyFans.count==28 && canopyFans.allSatisfy { rod in
    canopySeats.contains { Poly.contains($0.pts,P2(rod.p1.x,rod.p1.z)) }
},"All canopy braces terminate on roof bearing plates")
verify(canopyCaps.count==4 && canopyCaps.allSatisfy { cap in
    let fan = canopyFans.filter { Poly.contains(cap.pts,P2($0.p0.x,$0.p0.z)) }
    return fan.count==7 && fan.filter { $0.width==0.094 }.count==2
},"Four raised canopy bearings each carry five braces and two ties")
let pavingView = world.teleports.first { $0.name=="Entrance Paving" }!
walk("Entrance paving to outside door",from:pavingView.pos,[(19,-5.75),(34,-5.75)],expectY:d,area:"Entrance Hall",worldSpace:true)
let portalStripes = world.prisms.filter { $0.mat == .portalStripe }
verify(portalStripes.count==12 && portalStripes.allSatisfy { p in
    let zs = p.pts.map { abs($0.y) }
    return abs(zs.max()!-zs.min()!-0.4)<0.001 &&
        p.pts.allSatisfy { abs($0.x-31.6)<0.001 || abs($0.x-21-1.06*abs($0.y))<0.001 }
},"Entrance stone bands span the diagonal to the doors on a 400 mm grid")
let entranceInlays = world.prisms.filter { $0.mat == .portalInlay }
verify(entranceInlays.count==12 && entranceInlays.allSatisfy { p in
    p.pts.allSatisfy { $0.x>=21+1.06*abs($0.y)-0.001 && $0.x<=31.6 }
},"Entrance threshold inlays follow both diagonal returns")
let portalLights = world.beams.filter { $0.mat == .portalLamp && abs($0.p0.y-d-3.35)<0.001 }
verify(portalLights.count==8 && canopyCaps.count==4 && canopyCaps.allSatisfy { cap in
    let centre = cap.pts.reduce(P2.zero,+)/Float(cap.pts.count)
    let pair = portalLights.filter { simd_distance(P2($0.p0.x,$0.p0.z),centre)<0.5 }
    return pair.count==2 && simd_distance(pair[0].p0,pair[1].p0)>0.47
},"Paired lamps on four entrance columns")
let liftButtons = world.beams.filter { $0.mat == .dark && abs($0.p0.z+236.38)<0.001 }
verify(liftButtons.count==3 && liftButtons.allSatisfy { abs($0.p0.x-8.99)<0.001 } &&
       abs((liftButtons.map(\.p0.y).max() ?? 0)-(liftButtons.map(\.p0.y).min() ?? 0))>0.2 &&
       world.beams.filter { $0.mat == .yaguraLamp }.count==2,"Yagura call plate and paired lights")
let hallDrops = world.gables.filter { $0.mat == .entranceShade }
verify(hallDrops.reduce(0) { $0+$1.shadePanels } == 44 && hallDrops.allSatisfy { $0.ridge < 20 && $0.eave > 14 },"Entrance Hall shade tracks below glazing")
let hallSleeves = world.beams.filter { $0.mat == .portalRod && $0.width==0.144 && $0.p0.y==10.24 }
let hallSockets = world.beams.filter { $0.mat == .portalLamp && $0.width==0.112 && $0.p0.y==9.805 }
verify(hallSleeves.count==88 && hallSockets.count==88,"Entrance folded panel sleeves and soffit sockets")
for side:Float in [-1,1] {
    let face:Float = side>0 ? 41.92 : -26.14
    let inserts = world.shelfInserts.filter { abs($0.center.x-face)<0.05 && abs($0.yaw+side*Float.pi/2)<0.001 }
    verify(inserts.count==3 && inserts.allSatisfy { $0.center.z<132.79 || $0.center.z>136.72 },
           "West Atrium vending bank clear of side lobby "+String(side))
}
let hallTies = world.beams.filter { $0.mat == .portalRod && $0.width==0.046 && abs($0.p0.y-13.52)<0.001 && $0.p1.z-$0.p0.z>23 }
verify(hallTies.count==hallDrops.count && hallDrops.allSatisfy { g in
    hallTies.contains { tie in abs(tie.p0.x-(g.x0+g.x1)/2)<0.002 && abs(tie.p0.z+15.8)<0.001 && abs(tie.p1.z-7.5)<0.001 }
},"Entrance Hall ties span the side trusses in every bay")
let shadeWalk = world.teleports.first { $0.name=="Entrance Hall Shades" }!
walk("Entrance Hall beneath fabric and ties",from:shadeWalk.pos,[(84,-4.15),(108,-4.15)],expectY:d,area:"Entrance Hall",worldSpace:true)
for g in hallDrops {
    let fabric = MeshBuilder()
    fabric.shades(g,panels:g.shadePanels)
    let src = fabric.geometry().sources(for:.vertex)[0]
    var seated = true, free = true, samples = 0
    src.data.withUnsafeBytes { bytes in
        for i in 0..<src.vectorCount {
            let offset = src.dataOffset+i*src.dataStride
            func read(_ j:Int) -> Float { bytes.loadUnaligned(fromByteOffset:offset+j*4,as:Float.self) }
            let v = 1-abs(read(2)+4.15)/9.35
            let drop = g.eave+(g.ridge-g.eave)*v-read(1)
            let phase = abs(v*5-round(v*5))
            if phase<0.03 { seated = seated && abs(drop)<0.006 }
            if phase>0.499 {
                samples += 1
                free = free && drop>0.05 && drop<0.225
            }
        }
    }
    verify(seated && free && samples>0,"Entrance Hall fabric meets tracks and sags between them at "+String(g.x0))
}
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
walk("6F arrival->room 601 corridor", from: nil, [(41, -23.55), (38, -24.3), (38, -18.5), (30.6, -17.55), (24.8, -19.65), (19, -19.65)], expectY: 35.15, area: "6F")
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
for title in ["Starbucks","C&C Dining","Hibiya Matsumotoro","Cafeteria Mermaid","Daikichi",
              "Tokyo Bay Kitchen","Royal Cafeteria","Tsukiji Shokudo Genchan","FamilyMart","Le Parc",
              "LAWSON","PRONTO","Tully’s Coffee"] {
    let lower = title.lowercased()
    let sign = world.signs.contains { $0.text.lowercased().contains(lower) }
    let area = world.areas.contains { $0.name.lowercased().hasPrefix(lower) }
    let destination = world.teleports.contains { $0.name.lowercased().hasPrefix(lower) }
    verify(sign && area && destination,"Shop name across signs, areas and Go menu: "+title)
}
for title in ["DOUTOR COFFEE","いろり庵きらく","Al Porto","7-Eleven"] {
    verify(world.signs.contains { $0.text.contains(title) },"Shop sign "+title)
}
let streetVenues:[(String,Float,Float,Int)] = [("Cafeteria Mermaid",42.55,10,120),("Starbucks",21.6,15,150),("Daikichi",34,15,102),("Hibiya Matsumotoro",61,15,154)]
for (name,t,w,count) in streetVenues {
    let side:Float = w > 12 ? 1 : -1
    let run:Float = name == "Starbucks" || name == "Daikichi" ? 20 : 6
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
let foldedEdges = world.bridgeFaces.filter { $0.4 == .hallFascia }
verify(foldedEdges.count == 2*11*4*7,"Seven faces on each folded entrance hall panel")
for side:Float in [-1,1] {
    let folds = foldedEdges.filter { a,b,c,e,_ in
        abs((a.y<c.y ? a.z : c.z) - (-4.15+side*(11.65-1.225)))<0.002 && abs(c.y-a.y)>0.33 &&
        abs(a.x-c.x)>0.95 && min(a.y,c.y)>10.2
    }
    verify(folds.count==44,"Continuous upper folds along hall side \(side)")
    let row = world.prisms.filter { item in
        item.mat == .light && abs(item.y0-16.53)<0.001 &&
        abs(item.pts[0].y-(-4.15+side*4.08))<0.17
    }
    let centers = row.map { item in item.pts.reduce(P2.zero,+)/Float(item.pts.count) }
    let ends:[Float] = [50]+(0...9).map { 58.3+Float($0)*8.8 }+[141.9]
    var matched = 0
    for (a,b) in zip(ends,ends.dropFirst()) {
        for t:Float in [0.25,0.75] {
            for offset:Float in [-0.32,0.32] {
                let x = a+(b-a)*t+offset
                if centers.contains(where:{ abs($0.x-x)<0.002 }) { matched += 1 }
            }
        }
    }
    verify(matched==44,"Reflected lamps align with regular and end spans \(side)")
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
let northBeamPosts = world.beams.filter { b in
    b.mat == .steel && b.width==0.112 && b.height==0.85 && abs(b.p0.y-d-0.21)<0.002 &&
    b.p0.x>109 && b.p0.x<130 && b.p0.z < -50 && b.p0.z > -70
}
verify(northBeamPosts.count==21,"North stair opening has 21 glazing posts")
let northCouplers = world.beams.filter { b in
    b.mat == .portalRod && b.width==0.098 && abs(b.p0.y-11.23)<0.002 && abs(simd_distance(b.p0,b.p1)-0.74)<0.002
}
verify(northCouplers.count==4,"North roof tie midpoint sleeves")
let northLights = world.prisms.filter { $0.mat == .light && $0.pts.count==16 && $0.y1-$0.y0<0.012 }
for (height,count) in [(Float(5.962),24),(5.905,20),(3.604,24),(4.51,13),(5.22,13)] {
    let matches = northLights.filter { light in
        let center = (light.pts[0]+light.pts[8])/2-P2(109,-55)
        let t = (center.x-center.y)/sqrt(2), w = (center.x+center.y)/sqrt(2)
        return t>1.99 && t<56.01 && w>6 && w<36 && abs(light.y0-d-0.06-height)<0.006
    }
    verify(matches.count==count,"North reflection row \(height) matches \(count) lamp faces")
}
walk("North landing behind drums",from:streetPos(6,9.27,d),[streetXY(20,9.27)],expectY:d,area:"North Concourse",worldSpace:true,tolerance:0.08)
walk("North stair glass return",from:streetPos(21,7,d),[streetXY(17,7)],barrier:true,expectY:d,area:"North Concourse",worldSpace:true,tolerance:0.08)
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
func landingPoint(_ a:Float,_ b:Float) -> (Float,Float) {
    (-70.5-(a+b)*0.7071,229.5+(a-b)*0.7071)
}
let southLanding = "South Escalator Hall"
for lane:Float in [4.035,5.365] {
    for offset:Float in [0.02,0.45,0.88,1.25] {
        let (x,z) = landingPoint(14.5+offset,lane)
        let p = P2(x,z)
        verify(world.solids.contains { abs($0.y1-u)<0.001 && !$0.isRamp && $0.inBounds(p,margin:0) && Poly.contains($0.pts,p) },
               "South 4F comb landing "+String(lane)+" at "+String(offset))
    }
}
for (b,outer) in [(Float(1.6),Float(-1)),(7.7,10)] {
    let (x,z) = landingPoint(15.32,b)
    walk("South landing side "+String(b),from:V3(x,u,z),[landingPoint(8,b),landingPoint(2.25,b)],expectY:u,area:southLanding,worldSpace:true,tolerance:0.105)
    walk("South end glass "+String(b),from:nil,[landingPoint(0.27,b)],barrier:true,expectY:u,area:southLanding,worldSpace:true)
    let (a,c) = landingPoint(7,b)
    walk("South outer glass "+String(b),from:V3(a,u,c),[landingPoint(7,outer)],barrier:true,expectY:u,area:southLanding,worldSpace:true)
    walk("South well glass "+String(b),from:V3(a,u,c),[landingPoint(7,4.7)],barrier:true,expectY:u,area:southLanding,worldSpace:true)
}
walk("South 4F gallery to 2F landing",from:V3(-94,u,240),[(-87,240),landingPoint(16.3,5.365),landingPoint(13.65,5.365)],wait:42,expectY:d,area:southLanding,worldSpace:true,tolerance:0.14)
walk("South 2F transfer to 1F landing",from:nil,[landingPoint(-0.67,5.365),landingPoint(-0.67,0.935),landingPoint(2,0.935)],wait:32,expectY:0,area:southLanding,worldSpace:true,tolerance:0.14)
walk("S atrium->lobby->South 1", from: V3(-86, 0, 239.5), [(-82.2, 240.8), (-82.2, 244.8), (-75, 247), (-64.5, 243.7), (-60.5, 243.7), (-57.5, 250), (-57.5, 262)], expectY: 0, area: "South 1")
walk("S 2F deck->South 1", from: V3(-84, d, 222), [(-96, 218), (-96, 240), (-94.5, 313), (-86.45, 313), (-86.45, 306.3), (-86.45, 293)], expectY: 0, area: "South 1")
walk("S 2F deck->South 2", from: V3(-94.5, d, 330), [(-94.5, 383.6), (-86.45, 383.6), (-86.45, 376.9), (-86.45, 363.6)], expectY: 0, area: "South 2")
for x:Float in [-77,-69,-60,-40,-24] {
    let pt = P2(x,252.73)
    let finish = world.prisms.filter { ($0.mat == .lobbyFloor || $0.mat == .hallFloor) && abs($0.y1-u-0.06)<0.001 && Poly.contains($0.pts,pt) }
    verify(finish.count==1 && finish.first?.mat == .hallFloor,"South 3 continuous floor at "+String(x))
}
// South 3 panorama 2 shows four separate tables and four chairs at each.
// Validate positions as well as counts to catch doubled or stacked models.
let roomTwoParts = world.prisms.filter { p in
    guard let q = p.pts.first else { return false }
    return q.x > -70.46 && q.x < -64.76 && q.y > 246.8 && q.y < 251.34
}
let roomTwoTables = roomTwoParts.filter { $0.mat == .ivory && abs($0.y1-u-0.82)<0.002 }
let roomTwoSeats = roomTwoParts.filter { $0.mat == .auditoriumBlue && abs($0.y1-u-0.54)<0.002 }
verify(roomTwoTables.count == 4 && roomTwoSeats.count == 16,"South 3 Room 2 furniture count")
for table in roomTwoTables {
    let center = table.pts.reduce(P2.zero,+)/Float(table.pts.count)
    for s:Float in [-1,1] {
        let seats = roomTwoSeats.filter { p in
            let delta = p.pts.reduce(P2.zero,+)/Float(p.pts.count)-center
            return abs(delta.x*s-0.50)<0.04 && abs(delta.y)<0.58
        }
        verify(seats.count == 2,"South 3 Room 2 paired seats at "+String(describing:center)+" side "+String(s))
    }
}
walk("South 3 Room 2 central aisle from east door",from:V3(-65.82,u,253),[(-65.82,250.68),(-67.61,250.68),(-67.61,247.32)],expectY:u,area:"South 3 Meeting Room 2",worldSpace:true,tolerance:0.075)
let southThreeDoors:[[Float]] = [[-78.35,-71.87],[-69.32,-65.82],[-41.45],[-36.52],[-31.63],[-26.12],[-21.12]]
let southThreeAreas:[Float] = [39,25,27,27,35,27,27]
for (i,doors) in southThreeDoors.enumerated() {
    let room = "South 3 Meeting Room "+String(i+1)
    let clear = world.areas.first { $0.name == room }.map { abs(Poly.area($0.pts)) }
    verify(abs((clear ?? 0)-southThreeAreas[i])<0.01,room+" clear area excluding piers")
    let line:Float = i<2 ? 250.69 : 249.75
    for x in doors {
        walk(room+" enter "+String(x),from:V3(x,u,258.3),[(x,line)],expectY:u,area:room,worldSpace:true,tolerance:0.085)
        if doors.count==1 {
            walk(room+" rear wall",from:nil,[(x,245.33)],expectY:u,area:room,worldSpace:true,tolerance:0.1)
        }
        let exitX = doors.count==1 ? x : (x==doors[0] ? doors[1] : doors[0])
        walk(room+" leave "+String(exitX),from:nil,[(exitX,line),(exitX,258.3)],expectY:u,area:"South 3",worldSpace:true,tolerance:0.085)
    }
}
walk("South gallery to Room 2",from:V3(-94,u,277.2),[(-69.32,277.2),(-69.32,250.7),(-67.61,250.7),(-67.61,247.45)],expectY:u,area:"South 3 Meeting Room 2",worldSpace:true,tolerance:0.08)
walk("South Room 2 to Room 3",from:nil,[(-67.61,250.72),(-65.82,250.72),(-65.82,257.4),(-41.45,257.4),(-41.45,247.1)],expectY:u,area:"South 3 Meeting Room 3",worldSpace:true,tolerance:0.08)
walk("S 4F South 3 front", from: V3(-50, u, 270), [(-57, 253), (-57, 249.5)], expectY: u, area: "South 3 Loading Passage")
let yard4 = "South Truck Yard 4F"
walk("West road to South 3-C",from:V3(-57.15,u,209),[(-57.15,234),(-57.15,250)],expectY:u,area:"South 3 Loading Passage",worldSpace:true,tolerance:0.1)
walk("South 3-C into exhibition",from:nil,[(-57.15,266)],expectY:u,area:"South 3",worldSpace:true)
walk("South 3-C return across deck",from:nil,[(-57.15,234),(-4.3,234),(-4.3,209)],expectY:u,area:"West 4F Truck Road",worldSpace:true,tolerance:0.1)
walk("West apron onto South truck road",from:nil,[(-4.3,279.5)],expectY:u,area:yard4,worldSpace:true)
walk("South 1-C exterior to lobby",from:V3(-57.5,0,219),[(-57.5,246)],expectY:0,area:"South 1 Loading Passage",worldSpace:true)
walk("South 1-C inner to exhibition",from:nil,[(-57.5,265)],expectY:0,area:"South 1",worldSpace:true)
walk("South 1-C return",from:nil,[(-57.5,232)],expectY:0,area:"South 1 Loading Passage",worldSpace:true)
for x:Float in [-49,-11] {
    walk("Truck road light well "+String(x),from:V3(x,u,222),[(-30,222)],barrier:true,expectY:u,area:yard4,worldSpace:true)
}
let southGates:[(String,Float,Float,Float)] = [
    ("1-A",279,10.3,0),("2-A",349,10.3,0),("3-A",279.5,7.2,u),("3-B",294,7.2,u),
    ("4-A",349.9,7.2,u),("4-B",364.3,6.8,u)
]
for (id,z,width,y) in southGates {
    let name = "South "+id
    let panel = world.signs.first { $0.text=="南 "+String(id.prefix(1)) && $0.pos.x > -30 }
    verify(abs((panel?.pos.z ?? z)-z) >= width/2+3,name+" numbered pier clears opening")
    for side:Float in [-1,1] {
        let point = P2(-20.01,z+side*(width/2+0.18))
        verify(world.prisms.contains { $0.mat == .red && abs($0.y0-y-0.09)<0.001 && Poly.contains($0.pts,point) },name+" bollard "+String(side))
    }
    let h:Float = y==0 ? 4.1 : 4.6
    verify(world.prisms.contains { p in
        guard p.mat == .shutter, abs(p.y0-y-h)<0.001 else { return false }
        let zs = p.pts.map { $0.y }
        return abs(p.pts[0].x+8.5)<0.4 && abs(zs.min()!-z+width/2)<0.001 && abs(zs.max()!-z-width/2)<0.001
    },name+" clear opening")
    for sign:Float in [-1,1] {
        let lane = z+sign*(width/2-0.53)
        walk(name+" outside to inside "+String(sign),from:V3(-5,y,lane),[(-23,lane)],expectY:y,area:"South "+String(id.prefix(1)),worldSpace:true,tolerance:0.095)
        walk(name+" inside to yard "+String(sign),from:nil,[(-5,lane)],expectY:y,area:"South Truck Yard",worldSpace:true,tolerance:0.095)
    }
}
// Check visible geometry as well as collision. Non-solid cladding must
// stay outside the gates across the full rated width and headroom.
let roadSkin = world.prisms.filter { ($0.mat == .yardPanel || $0.mat == .yardRibs) && $0.pts[0].x > -20 }
verify(roadSkin.filter { $0.mat == .yardPanel }.count == 8,"South road cladding between openings")
for (id,z,width,y) in southGates {
    let h:Float = y==0 ? 4.1 : 4.6
    let blocked = roadSkin.contains { p in
        p.y1>y && p.y0<y+h && p.pts.contains { $0.y>z-width/2 } && p.pts.contains { $0.y<z+width/2 }
    }
    verify(!blocked,"South "+id+" full clearance past facade")
    let plates = world.signs.filter { $0.text=="南"+id && $0.pos.x > -8.1 }
    verify(plates.count==(y==0 ? 2 : 1) && plates.allSatisfy { $0.pos.y < y+(y==0 ? 4.1 : 7.2) },
           "South "+id+" visible exterior identification")
}
let inlandColumns = world.prisms.filter { p in
    p.mat == .wallPanel && p.y0==0 && abs(p.y1-u+0.8)<0.001 &&
    p.pts.allSatisfy { $0.x>0.47 && $0.x<1.39 && $0.y>228 && $0.y<398 }
}
verify(inlandColumns.count==20,"Inland parking row and end columns")
for i in 0..<18 {
    let start:Float = 229.3375+Float(i)*8.825
    let count = [2,4,6,10,12,14].contains(i) ? 1 : 3
    for j in 0..<count {
        let z = start+1.895+2.52*Float(j)
        walk("Inland parking \(i) stall \(j)",from:V3(-4.1,0,z),[(0.49,z)],expectY:0,area:"South Truck Yard",worldSpace:true,tolerance:0.09)
    }
}
walk("Inland S2 screen",from:V3(0.51,0,348.5),[(3,348.5)],barrier:true,expectY:0,area:"South Truck Yard",worldSpace:true)
walk("Inland S1 exit return",from:V3(-1.1,0,288),[(-1.1,292)],barrier:true,expectY:0,area:"South Truck Yard",worldSpace:true)
walk("South outer drive length",from:V3(4.75,0,231),[(4.75,295),(4.75,362),(4.75,390)],expectY:0,area:"South Outer Drive",worldSpace:true)
walk("Outer drive S2 screen outside",from:V3(4.75,0,355),[(-5,355)],barrier:true,expectY:0,area:"South Truck Yard",worldSpace:true)
walk("Outer drive to S2 forecourt",from:V3(4.75,0,390),[(4.75,358.8),(-5,358.8),(-5,349),(-26,349)],expectY:0,area:"South 2",worldSpace:true,tolerance:0.09)
if let outlook = world.teleports.first(where: { $0.name == "South 4F Rail Outlook" }) {
    walk("Rail outlook to South truck deck",from:outlook.pos,[(-2,327.8),(-2,305)],expectY:u,area:yard4,worldSpace:true)
} else { verify(false,"Missing South rail outlook") }
let guideways = world.beams.filter { $0.mat == .concrete && abs($0.width-3.28)<0.001 && $0.p0.z>115 && $0.p0.x<155 }
verify(guideways.contains { min($0.p0.y,$0.p1.y)<0.03 && max($0.p0.y,$0.p1.y)>0.1 } &&
       guideways.contains { max($0.p0.y,$0.p1.y)>11.5 } &&
       guideways.filter { abs($0.p0.y-0.02)<0.001 && abs($0.p1.y-0.02)<0.001 }.count>30,
       "Ariake depot descent meets ground-level sidings")
verify(!world.ribbons.contains { r in r.mat == .concrete && r.y>8 && r.line.contains { $0.x>30 && $0.x<100 && $0.y>310 && $0.y<380 } },
       "No suspended ribbons over depot")
verify(world.prisms.filter { $0.mat == .whiteAuto && $0.y0==1.22 && $0.y1==3.92 && $0.pts[0].y>280 && $0.pts[0].y<400 }.count==36,
       "Ariake depot six parked trains")
verify(world.beams.filter { $0.mat == .roof && $0.width>70 && $0.p0.z>498 && $0.p0.x<0 && $0.p0.y==10.38 }.count==4,
       "Ariake depot twin maintenance roofs")
walk("South road exposed to screened parking",from:V3(-3.2,0,262),[(-3.2,321),(-3.2,389)],expectY:0,area:"South Truck Yard",worldSpace:true)
walk("South road at upper exit panels",from:V3(-2,u,256),[(-2,321),(-2,389)],expectY:u,area:yard4,worldSpace:true)
walk("Truck road well cross guard",from:V3(-33,u,228),[(-33,223)],barrier:true,expectY:u,area:yard4,worldSpace:true)
for (x,z,width,y,h) in [(Float(-57.5),Float(229),Float(6.9),Float(0),Float(4.1)),(-57.5,251.61,7,0,4.1),(-57.15,247.42,8.3,u,4.6)] {
    verify(world.prisms.contains { p in
        guard p.mat == .shutter, abs(p.y0-y-h)<0.001 else { return false }
        let xs = p.pts.map { $0.x }
        return abs(p.pts[0].y-z)<0.15 && abs(xs.min()!-x+width/2)<0.001 && abs(xs.max()!-x-width/2)<0.001
    },"South C opening at "+String(z))
}

for (i,z) in [Float(257.54),327.93].enumerated() {
    let name = "South \(i+1) Organizer"
    if let index = world.teleports.firstIndex(where:{$0.name==name+" Office"}) {
        print(name+" startArea",index+1)
        walk(name+" menu to rack",from:world.teleports[index].pos,[(-87.04,z+6.74)],expectY:0,area:name,worldSpace:true,tolerance:0.08)
        walk(name+" cabinet barrier",from:nil,[(-87.04,z+7.83)],barrier:true,expectY:0,area:name,worldSpace:true)
    } else { verify(false,name+" menu destination") }
    walk(name+" hall entry",from:V3(-76,0,z+0.7),[(-85.12,z+0.7),(-85.12,z+1.23),(-87.04,z+1.23),(-87.04,z+4.12)],expectY:0,area:name,worldSpace:true,tolerance:0.08)
    walk(name+" sink",from:nil,[(-87.04,z+5.92),(-88.01,z+5.92),(-88.01,z+6.72)],expectY:0,area:name,worldSpace:true,tolerance:0.08)
    walk(name+" return to hall",from:nil,[(-88.01,z+5.92),(-87.04,z+5.92),(-87.04,z+1.23),(-85.12,z+1.23),(-85.12,z+0.7),(-76,z+0.7)],expectY:0,area:"South \(i+1)",worldSpace:true,tolerance:0.08)
    walk(name+" shelf barrier",from:V3(-87.04,0,z+3.53),[(-88.88,z+3.53)],barrier:true,expectY:0,area:name,worldSpace:true)
}
walk("S1 west stairs 1F->2F", from: V3(-70, 0, 290), [(-86.45, 292.5), (-86.45, 307), (-84, 312)], expectY: d, area: "South Hall 2F Rooms")
walk("S1 west esc up", from: V3(-70, 0, 290), [(-81, 293), (-81, 296)], wait: 20, expectY: d, area: "South Hall 2F Rooms")
walk("S1 west esc down", from: V3(-83, d, 312), [(-84, 308), (-84, 303)], wait: 20, expectY: 0, area: "South 1")
walk("S2 west stairs 1F->2F", from: V3(-70, 0, 360.6), [(-86.45, 363.1), (-86.45, 377.6), (-84, 382)], expectY: d, area: "South Hall 2F Rooms")
for number in ["1","2"] {
    verify(world.signs.filter { $0.text=="South hanging "+number }.count==2,"South hall marker "+number+" both faces")
}
verify(world.signs.filter { $0.text=="South outbound distances" }.count==1,"South directions to other wings")
walk("South directions from P3",from:V3(-95.45,d,390.1),[(-95,246),(-97.05,246),(-97.05,235)],expectY:d,area:"South West Deck 2F",worldSpace:true)
for (i,end) in [Float(297.5),368.1].enumerated() {
    let name = "South gallery \(i+1)"
    let start = end-17.55
    walk(name+" up",from:V3(-98.795,d,start-3),[(-98.795,start+2)],wait:23,expectY:u,area:"South Gallery",worldSpace:true)
    walk(name+" landing",from:nil,[(-98.795,end+2.5),(-100.125,end+2.5)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.1)
    walk(name+" down",from:nil,[(-100.125,end-2)],wait:23,expectY:d,area:"South Concourse 2F",worldSpace:true)
    walk(name+" return to concourse",from:nil,[(-100.125,start-2.5),(-94.5,start-2.5)],expectY:d,area:"South Concourse 2F",worldSpace:true)
    let door = 307.4+Float(i)*70.6
    walk(name+" to exhibition floor",from:nil,[(-94.5,door),(-86.45,door),(-86.45,door-15.5)],expectY:0,area:"South \(i+1)",worldSpace:true)
}
if let stop = world.teleports.firstIndex(where:{$0.name=="South Information"}) {
    print("South desk startArea",stop+1)
    walk("South desk to site map",from:world.teleports[stop].pos,[(-93,222.6),(-89,222.6),(-89,223.24)],expectY:d,area:"South",worldSpace:true,tolerance:0.09)
    walk("South desk second map",from:nil,[(-89,225.19)],expectY:d,area:"South",worldSpace:true,tolerance:0.09)
    walk("South map stand solid",from:nil,[(-87.62,225.19)],barrier:true,expectY:d,area:"South",worldSpace:true,tolerance:0.09)
    walk("South directory back to concourse",from:V3(-89,d,225.19),[(-89,222.6),(-94,222.6),(-94,238.3),(-95,244)],expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.13)
} else { verify(false,"South information viewpoint exists") }
if let view = world.teleports.firstIndex(where:{$0.name=="South Concourse 2F"}) {
    print("South windows startArea",view+1)
}
for hall in 1...2 {
    let front:Float = hall==1 ? 249 : 394
    let aisle = front-2.08
    let corridor = "South \(hall) Meeting Corridor"
    if hall==1 {
        walk(corridor+" from landing",from:V3(-70,d,241),[(-70,aisle),(-43,aisle)],expectY:d,area:corridor,worldSpace:true,tolerance:0.11)
    } else {
        walk(corridor+" from concourse",from:V3(-94,d,383),[(-82,383),(-82,aisle),(-71,aisle)],expectY:d,area:corridor,worldSpace:true,tolerance:0.11)
    }
    let centers:[Float] = hall==1 ? [-35.64,-20] : [-65.6,-57.4,-41.6,-33.4]
    for (i,x) in centers.enumerated() {
        let name = "South \(hall) Meeting Room \(i+3)"
        let first = x+(hall==1 ? (i==0 ? -6.44 : -2.99) : -3.14)
        let second = x+(hall==1 ? (i==0 ? 2.87 : 6.37) : 3.14)
        let far = front+(hall==1 ? 4.22 : 1.97)
        guard let spot = world.teleports.firstIndex(where:{$0.name==name}) else {
            verify(false,name+" destination")
            continue
        }
        print(name+" startArea",spot+1)
        walk(name+" menu",from:world.teleports[spot].pos,[(x,far)],expectY:d,area:name,worldSpace:true,tolerance:0.1)
        walk(name+" rear wall",from:nil,[(x,far+2)],barrier:true,expectY:d,area:name,worldSpace:true)
        walk(name+" enter",from:V3(hall==1 ? -43 : -71,d,aisle),[(first,aisle),(first,far),(second,far)],expectY:d,area:name,worldSpace:true,tolerance:0.1)
        walk(name+" exit",from:nil,[(second,aisle)],expectY:d,area:corridor,worldSpace:true,tolerance:0.1)
        if hall==1 {
            let footprint = world.area(at:V3(x,d,far))?.pts ?? []
            verify(abs(Poly.area(footprint)-(i==0 ? 72 : 80))<0.02,name+" stepped area")
            for c in [x-2.84,x+2.84] {
                walk(name+" sill "+String(c),from:V3(c,d,front+2),[(c,255)],barrier:true,expectY:d,area:name,worldSpace:true,tolerance:0.08)
                verify(world.prisms.contains { p in
                    p.mat == .canopy && abs(p.y0-d-1.01)<0.001 && Poly.contains(p.pts,P2(c,254.85))
                },name+" ledge "+String(c))
            }
        }
    }
}
walk("South A+B door clearance",from:V3(-46,d,246.92),[(-18,246.92)],expectY:d,area:"South 1 Meeting Corridor",worldSpace:true,tolerance:0.11)
verify(world.signs.contains { $0.text=="南1ホール  South Hall 1" && $0.pos.y+($0.height ?? 6)/2 < d-0.8 },"South Hall 1 header below restroom slab")
let wcWomen = "South 2F Women's Restroom", wcMen = "South 2F Men's Restroom"
for (title,door,c) in [(wcWomen,Float(-48.78),Float(-49.255)),(wcMen,-74.42,-73.99)] {
    walk(title+" from escalator",from:V3(-70,d,241),[(-70,247.51),(door,247.51),(door,251.19),(c,251.19),(c,253.19)],expectY:d,area:title,worldSpace:true,tolerance:0.08)
    walk(title+" return",from:nil,[(c,251.19),(door,251.19),(door,247.52)],expectY:d,area:"South 1 Meeting Corridor",worldSpace:true,tolerance:0.08)
}
walk("South women's aisle",from:V3(-48.78,d,251.32),[(-50.98,251.32),(-51.52,251.88),(-59.45,251.88)],expectY:d,area:wcWomen,worldSpace:true,tolerance:0.08)
walk("South women's cubicle door",from:nil,[(-59.45,253.7)],barrier:true,expectY:d,area:wcWomen,worldSpace:true)
walk("South women's counter",from:V3(-51,d,251.32),[(-51,249.14)],barrier:true,expectY:d,area:wcWomen,worldSpace:true)
walk("South men's island circuit",from:V3(-74.42,d,251.12),[(-72.2,251.12),(-64.36,251.12),(-64.36,253.24),(-72.19,253.24),(-72.19,251.12)],expectY:d,area:wcMen,worldSpace:true,tolerance:0.08)
walk("South men's island barrier",from:V3(-69.6,d,251.12),[(-69.6,253.24)],barrier:true,expectY:d,area:wcMen,worldSpace:true)
walk("South men's cubicle row",from:V3(-64.21,d,251.95),[(-60.94,251.95)],expectY:d,area:wcMen,worldSpace:true,tolerance:0.08)
walk("South washroom divider",from:nil,[(-59,251.95)],barrier:true,expectY:d,area:wcMen,worldSpace:true)
let suite = "South Conference Room "
verify(world.prisms.filter { $0.mat == .suiteVault }.count==8,"South A+B eight light wells")
for (letter,metres) in [("A",Float(170)),("B",220)] {
    let title = suite+letter
    if let shape = world.areas.first(where:{$0.name==title}) {
        verify(abs(abs(Poly.area(shape.pts))-metres)<0.01,title+" published area")
    } else { verify(false,title+" footprint") }
    if let spot = world.teleports.firstIndex(where:{$0.name==title}) {
        print(title+" startArea",spot+1)
        walk(title+" open partition",from:world.teleports[spot].pos,[(letter=="A" ? -43 : -22,238)],expectY:d,area:suite+(letter=="A" ? "B" : "A"),worldSpace:true,tolerance:0.1)
    } else { verify(false,title+" destination") }
}
for x:Float in [-42.64,-33.62,-28.72,-20.98] {
    let title = suite+(x < -31 ? "B" : "A")
    walk(title+" door "+String(x),from:V3(-70,d,241),[(-70,247.52),(x,247.52),(x,232)],expectY:d,area:title,worldSpace:true,tolerance:0.1)
    walk(title+" back wall",from:nil,[(x,230)],barrier:true,expectY:d,area:title,worldSpace:true,tolerance:0.06)
    let wallZ:Float = x > -24.94 ? 230.13 : 230.93
    verify(abs(rider.pos.z-wallZ-Player.radius)<0.16,title+" rear clearance "+String(x))
    walk(title+" return",from:nil,[(x,247.52)],expectY:d,area:"South 1 Meeting Corridor",worldSpace:true,tolerance:0.11)
}
walk("South A rear recess",from:V3(-22,d,233),[(-22,230.66)],expectY:d,area:suite+"A",worldSpace:true,tolerance:0.05)
walk("South A return wall",from:nil,[(-26,230.66)],barrier:true,expectY:d,area:suite+"A",worldSpace:true)
for z:Float in [231.65,238,245.21] {
    verify(!world.divideSouthSuite(true,player:V3(SouthSuite.split,d,z)) && !world.southSuiteDivided,"South A+B occupied track "+String(z))
}
verify(world.divideSouthSuite(true,player:V3(SouthSuite.split,0,238)) && world.southSuiteDivided,"South A+B close above 1F")
for z:Float in [231.65,238,245.21] {
    walk("South A divider "+String(z),from:V3(-28,d,z),[(-35,z)],barrier:true,expectY:d,area:suite+"A",worldSpace:true)
    walk("South B divider "+String(z),from:V3(-35,d,z),[(-28,z)],barrier:true,expectY:d,area:suite+"B",worldSpace:true)
}
walk("South divided via corridor",from:V3(-28.72,d,238),[(-28.72,246.92),(-33.62,246.92),(-33.62,238)],expectY:d,area:suite+"B",worldSpace:true,tolerance:0.08)
verify(world.divideSouthSuite(false,player:rider.pos) && !world.southSuiteDivided,"South A+B retract")
walk("South A+B rejoined",from:nil,[(-24,238)],expectY:d,area:suite+"A",worldSpace:true,tolerance:0.1)
// Decorative panels do not block the player, but would obscure the
// view between the two entrances and the recesses on the far wall.
for x:Float in [-35.64,-20] {
    let obstructions = world.prisms.filter { p in
        guard (p.mat == .wallPanel || p.mat == .southFascia),
              p.y0 < d+2.55, p.y1 > d+1.2 else { return false }
        return p.pts.contains { $0.y > 249.1 && $0.y < 254.96 }
            && p.pts.contains { $0.x < x+6.9 } && p.pts.contains { $0.x > x-6.9 }
    }
    verify(obstructions.isEmpty,"South 1 hall lining clear of room at "+String(x))
}
for (idx,mid) in [Float(277.93),348.32].enumerated() {
    for number in 1...2 {
        let title = "South \(idx+1) Meeting Room \(number)"
        let side:Float = number==1 ? -1 : 1
        let z = mid+side*0.95
        guard let view = world.teleports.firstIndex(where:{$0.name==title}) else {
            verify(false,title+" destination")
            continue
        }
        print(title+" startArea",view+1)
        walk(title+" aisle",from:world.teleports[view].pos,[(-82.88,z)],expectY:d,area:title,worldSpace:true,tolerance:0.08)
        walk(title+" screen",from:nil,[(-81.68,z)],barrier:true,expectY:d,area:title,worldSpace:true)
        walk(title+" entry",from:V3(-95,d,z),[(-89.27,z),(-83.03,z)],expectY:d,area:title,worldSpace:true,tolerance:0.08)
        walk(title+" exit",from:nil,[(-89.27,z),(-95,z)],expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.08)
        walk(title+" partition",from:V3(-85.7,d,z),[(-85.7,mid-side)],barrier:true,expectY:d,area:title,worldSpace:true)
        walk(title+" desk",from:V3(-86.01,d,z),[(-86.01,mid+side*3.35)],barrier:true,expectY:d,area:title,worldSpace:true)
    }
}
let southHeads = world.beams.filter { $0.mat == .southReveal }
verify(southHeads.count==46 && southHeads.allSatisfy {
    $0.p0.y > d+2.6 && $0.p1.y > $0.p0.y && $0.p1.x < -101
},"South splayed window heads above clear aisle")
verify(world.prisms.filter { $0.mat == .southShutter && $0.y0<u && $0.pts.allSatisfy { $0.x < -91.8 } }.count==4,"South four ribbed service shutters")
for z:Float in [310,380.6] {
    let fittings = world.prisms.filter { p in
        p.mat == .light && abs(p.y0-d-2.596)<0.001 && p.pts.allSatisfy { abs($0.x+91.4)<0.3 && abs($0.y-z)<3.2 }
    }
    verify(fittings.count==6,"South entrance recessed fittings at "+String(z))
    walk("South entrance side shutter "+String(z),from:V3(-89.7,d,z+3),[(-89.7,z+5)],
         barrier:true,expectY:d,area:"South Hall 2F Rooms",worldSpace:true,tolerance:0.08)
    walk("South entrance through lintel "+String(z),from:V3(-95,d,z),[(-86,z)],
         expectY:d,area:"South Hall 2F Rooms",worldSpace:true,tolerance:0.12)
    walk("South entrance reverse "+String(z),from:nil,[(-95,z)],
         expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.12)
}
for (x,z) in [(Float(-98),Float(393)),(-98,400),(-95.9,404)] {
    let point = P2(x,z)
    let overhead = world.prisms.filter { $0.y0>d+2 && $0.y0<u+4.8 && Poly.contains($0.pts,point) }
    verify(overhead.contains { $0.mat == .southCove && $0.y0>u+4 } &&
           !overhead.contains { $0.y0<u+3.9 },"P3 tall gallery enclosed over well at "+String(z))
    walk("P3 guard at "+String(z),from:V3(-93.8,u,z),[(-99,z)],barrier:true,expectY:u,area:"P3 Connection",worldSpace:true,tolerance:0.1)
}
walk("P3 below widened well",from:V3(-94,d,404),[(-99,404),(-99,400),(-96,400),(-96,385)],
     expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.1)
walk("P3 end glass",from:V3(-97,d,404),[(-97,409)],barrier:true,expectY:d,area:"P3 Connection",worldSpace:true)
let windowSeats = world.prisms.filter { $0.mat == .southSeat }
verify(windowSeats.count == 9 && windowSeats.allSatisfy { $0.pts.count == 21 && abs($0.y1-d-0.47)<0.001 },
       "South window seats have nine rounded rims at 47 cm")
for center:Float in [258.7,329.1,394.6] {
    walk("South window seats aisle "+String(center),from:V3(-97,d,center-3.9),[(-97,center+3.7)],
         expectY:d,area:center>391 ? "P3 Connection" : "South Concourse 2F",worldSpace:true,tolerance:0.12)
    for z in [center-2.7,center,center+2.7] {
        walk("South window seat top "+String(z),from:V3(-97,d,z),[(-99.4,z)],
             expectY:d+0.47,area:center>391 ? "P3 Connection" : "South Concourse 2F",worldSpace:true,tolerance:0.08)
        walk("South window seat exit "+String(z),from:nil,[(-97,z)],wait:0.35,
             expectY:d,area:center>391 ? "P3 Connection" : "South Concourse 2F",worldSpace:true,tolerance:0.08)
    }
}
walk("South first window bays",from:V3(-95.2,d,248),[(-100.55,248),(-100.55,253),(-95.2,253)],expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.11)
let upperTimber = world.prisms.filter { $0.mat == .southBlocks && $0.y0>u }
verify(Set(upperTimber.map { $0.y0 }).count==5 && upperTimber.count>1000,"South 3 and 4 five courses of timber")
verify(world.prisms.filter { $0.mat == .southShutter && $0.y0>u+2.85 }.count==2,"South two raised entrance shutters")
let relief = world.prisms.filter { $0.mat == .southBlocks && $0.y0<u }
verify(relief.count>6500 && Set(relief.map { $0.y0 }).count==10,"South timber relief in ten staggered courses")
for shutter:Float in [286.1,317.5,356.5,388.1] {
    verify(!relief.contains { block in block.pts.contains { abs($0.y-shutter)<2.3 } },
           "South timber clear of shutter at \(shutter)")
}
verify(world.signs.filter { $0.text=="South site directory" || $0.text=="South level directory" }.count==2,"South reception paired map boards")
walk("South information counter",from:V3(-96,d,225),[(-89,225)],barrier:true,expectY:d,area:"South Information",worldSpace:true)
walk("South deck approach",from:V3(-96,d,218),[(-95,240)],expectY:d,area:"South West Deck 2F",worldSpace:true)
walk("South continuous 2F concourse",from:nil,[(-95,387)],expectY:d,area:"South Concourse 2F",worldSpace:true)
for (i,end) in [Float(297.5),368.1].enumerated() {
    let t = Float(i)*70.6
    let hall = "South "+String(i+3)
    walk(hall+" from 2F",from:V3(-98.795,d,end-21),[(-98.795,end-15.55)],wait:23,expectY:u,area:"South Gallery",worldSpace:true)
    walk(hall+" from upper landing",from:nil,[(-98.795,end+4),(-94,end+4),(-94,274+t),(-72,274+t)],expectY:u,area:hall,worldSpace:true)
    walk(hall+" return through shutter",from:nil,[(-72,279+t),(-94,279+t)],expectY:u,area:"South Gallery",worldSpace:true)
    walk(hall+" side door to hall",from:V3(-94,u,267+t),[(-88.55,267+t),(-86.8,267.4+t),(-79,267.4+t)],expectY:u,area:hall,worldSpace:true,tolerance:0.07)
    walk(hall+" side door to gallery",from:nil,[(-86.8,267.4+t),(-88.55,267+t),(-94,267+t)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.07)
    walk(hall+" hall to office",from:V3(-79,u,267.4+t),[(-86.8,267.4+t),(-88.55,267+t),(-88.55,264.35+t),(-87.7,264.35+t),(-87.7,263+t),(-88.55,261.35+t),(-88.55,260+t)],expectY:u,area:hall+" Organizer",worldSpace:true,tolerance:0.12)
    walk(hall+" side passage wall",from:V3(-86.3,u,266.2+t),[(-83.7,266.2+t)],barrier:true,expectY:u,area:hall,worldSpace:true)
    walk(hall+" organizer office",from:V3(-94,u,279+t),[(-94,267+t),(-88.55,267+t),(-88.55,264.35+t),(-87.7,264.35+t),(-87.7,263+t),(-88.55,261.35+t),(-88.55,260+t)],expectY:u,area:hall+" Organizer",worldSpace:true,tolerance:0.12)
    walk(hall+" office exit",from:nil,[(-88.55,261.35+t),(-87.7,263+t),(-87.7,264.35+t),(-88.55,264.35+t),(-88.55,267+t),(-94,267+t)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.12)
}
if let view = world.teleports.firstIndex(where:{$0.name=="South Gallery 4F"}) {
    print("South upper startArea",view+1)
}
for z:Float in [269,304,339.5,374.7] {
    walk("South 4F cross bridge \(z)",from:V3(-94,u,z),[(-101,z)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.1)
    walk("South 4F return bridge \(z)",from:nil,[(-94,z)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.1)
}
for z:Float in [253,285,320,355,385] {
    walk("South gallery glazed well \(z)",from:V3(-94,u,z),[(-99,z)],barrier:true,expectY:u,area:"South Gallery",worldSpace:true)
}
walk("South 4F gallery through route",from:V3(-94,u,240),[(-94,387)],expectY:u,area:"South Gallery",worldSpace:true)
walk("S gallery void rail", from: V3(-94, u, 320), [(-99, 320)], barrier: true, expectY: u, area: "South Gallery")
// Follow the aisle to the hall mouth before turning. A diagonal from
// the well railing now leads into the recessed South 3 lift lobby.
walk("S gallery->South 4", from: nil, [(-94, 277.2), (-84, 277.2), (-94, 277.2), (-94, 347.8), (-70, 347.8)], expectY: u, area: "South 4")
walk("S 1F east truck door 2-A", from: V3(-3, 0, 349), [(-30, 349)], expectY: 0, area: "South 2")
walk("S 1F west truck door 1-B", from: V3(-96, 0, 279), [(-70, 279)], expectY: 0, area: "South 1")
walk("T station deck to stair landing", from: V3(-125, d, -175.15), [(-130.5, -175.15), (-139.5, -175.15), (-146, -172.4), (-172, -172.1), (-181.6, -172.1), (-181.6, -175.15), (-191.4, -175.15)], expectY: 13, area: "Platform")
walk("T station closed lane", from: V3(-133.5,d,-176.27), [(-139.5,-176.27)], barrier:true, expectY:d, area:"Station")
walk("T station gate cabinet", from: V3(-133.5, d, -175.71), [(-139.5, -175.71)], barrier: true, expectY: d, area: "Station")
walk("T station screen door", from: V3(-168.7, 13, -177.52), [(-168.7, -180)], barrier: true, expectY: 13, area: "Platform")
walk("T station up", from: V3(-130.5, d, -175), [(-133.5, -175.1), (-138.5, -175.1), (-149, -175.9), (-169, -175.9), (-172, -177.7)], expectY: 13, area: "Platform")
walk("T station divider", from: V3(-149.4, d, -175.15), [(-152.4, -175.15)], barrier: true, expectY: d, area: "Station")
walk("T station up from centre", from: V3(-148.4, d, -175.15), [(-149.7,-174.48),(-169,-174.48),(-171,-175.15)], expectY: 13, area: "Platform")
walk("T stairs down", from: V3(-191.6, 13, -175.15), [(-181.6, -175.15), (-181.6, -172.1), (-172, -172.1)], expectY: d, area: "Station")
walk("W fire stair E1 1F->4F", from: V3(52.65, 0, 68.50), [(52.65, 68.50), (52.65, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.02, 65.90), (52.02, 62.80), (53.28, 62.80), (53.28, 66.00), (52.65, 66.00), (52.65, 68.50)], expectY: u, area: "West 3")
walk("W fire stair E2 1F->4F", from: V3(52.65, 0, 103.20), [(52.65, 103.20), (52.65, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.02, 105.80), (52.02, 108.90), (53.28, 108.90), (53.28, 105.70), (52.65, 105.70), (52.65, 103.20)], expectY: u, area: "West 3")
walk("W fire stair W1 1F->4F", from: V3(-36.35, 0, 103.20), [(-36.35, 103.20), (-36.35, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.98, 105.80), (-36.98, 108.90), (-35.72, 108.90), (-35.72, 105.70), (-36.35, 105.70), (-36.35, 103.20)], expectY: u, area: "Rooftop")
walk("W fire stair W2 1F->4F", from: V3(-34.75, 0, 68.50), [(-34.75, 68.50), (-34.75, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-35.38, 65.90), (-35.38, 62.80), (-34.12, 62.80), (-34.12, 66.00), (-34.75, 66.00), (-34.75, 68.50)], expectY: u, area: "Rooftop")
walk("T station lift up", from: V3(-129.5, d, -171.69), [(-138.7, -171.69), (-139.5, -172.65), (-170, -172.65), (-170, -175.15), (-178.9, -175.15)], wait: 8, expectY: 13, area: "Platform")
walk("T station lift exit onto platform", from:nil,[(-173.5,-175.15)],expectY:13,area:"Platform")
walk("T station lift down", from:nil,[(-178.9,-175.15)],wait:5,expectY:d,area:"Station")
walk("T station lift exit into concourse", from:nil,[(-173.5,-175.15)],expectY:d,area:"Station")
walk("T esc down from stairs side", from: V3(-171.5, 13, -175.15), [(-168.6, -175.9), (-149.2, -175.9)], expectY: d, area: "Station")
walk("T esc down up-lane", from: V3(-171.5, 13, -175.15), [(-168.6, -174.4), (-149.2, -174.4)], expectY: d, area: "Station")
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
walk("Le Parc approach from East 6",from:V3(480.75,d,-3.8),[(482.25,3.5),(482.25,10.5),(506.45,10.16)],expectY:d,area:"Galleria")
walk("Le Parc escalator up",from:nil,[(508.24,9.08)],wait:20,expectY:10.5,area:"Le Parc")
walk("Le Parc entrance to counter",from:nil,[(520,2.65),(527.55,2.6),(527,-16)],expectY:10.5,area:"Le Parc")
walk("Le Parc return to balcony",from:nil,[(527,3.12),(519.5,2.7)],expectY:10.5,area:"Le Parc")
walk("Le Parc board down lane",from:nil,[(519.4,3.68),(518.08,4.33)],expectY:10.5,area:"Le Parc")
walk("Le Parc escalator down",from:nil,[],wait:20,expectY:d,area:"Galleria")
walk("Le Parc rail",from:V3(520,10.5,-3.8),[(516,-3.8)],barrier:true,expectY:10.5,area:"Le Parc")
walk("Le Parc underpass",from:V3(496,d,-3.8),[(537,-3.8)],expectY:d,area:"Galleria")
let diningSeats = world.prisms.filter { $0.mat == .canopy && abs($0.y0-10.98)<0.001 && $0.pts.allSatisfy { $0.x > 527 && $0.x < 542 && $0.y > -21 && $0.y < 13.4 } }
if diningSeats.count != 170 { failures += 1 }
print(diningSeats.count == 170 ? "PASS" : "FAIL","Le Parc seats",diningSeats.count)
walk("E walkway S", from: V3(320, d, -1.4), [], wait: 20, expectY: d, area: "Galleria 2F")
walk("E walkway N", from: V3(330, d, -6.25), [], wait: 20, expectY: d, area: "Galleria 2F")
walk("E well stairs", from: V3(348, d, -3.75), [(348, 3.55), (330, 3.55), (330, -1)], expectY: 0, area: "Galleria")
walk("E well esc", from: V3(303, d, -3.75), [(305, 2.8), (320, 2.8)], expectY: 0, area: "Galleria")
walk("E N well esc", from: V3(348, d, -3.75), [(350, -11.9), (365, -11.9)], expectY: 0, area: "Galleria")
for (hall,cx) in [Float(281.75),369.75,458.5,325.75,413.75,501.25].enumerated() {
    for x in [cx-9,cx+9] {
        let z: Float = hall < 3 ? 10 : -18
        for (depth,height) in [(hall < 3 ? Float(14.7) : -22, Float(3.4)), (hall < 3 ? 18 : -25, 3.9)] {
            let q = P2(tw(x,depth),depth)
            let found = world.prisms.contains { p in
                p.mat == .ceiling && abs(p.y0-height)<0.001 && abs(p.y1-4.8)<0.001 && Poly.contains(p.pts,q)
            }
            verify(found,"East lobby ceiling at "+String(describing:q)+" height "+String(height))
        }
        walk("East lobby paired doors",from:V3(x,0,z),[(x,hall < 3 ? 29 : -37)],expectY:0,area:"East \(hall+1)")
        walk("East \(hall+1) return to Galleria",from:nil,[(x,z)],expectY:0,area:"Galleria",tolerance:0.12)
    }
}
do {
    let tiles = world.prisms.filter { $0.mat == .gallerySoffit }
    let lamps = world.prisms.filter { $0.mat == .fabricLight && abs($0.y0-9.228)<0.001 }
    let runs:[(Float,Float,Float)] = [(294.95,306.5,8.2),(306.5,345,8.2),(394.5,433,8.2),
        (273,286.5,-15.3),(351.5,388,-15.3),(439.5,477.5,-15.3)]
    for (a,b,z) in runs {
        let side:Float = z>0 ? 1 : -1
        let n = Int(((b-a)/2.195).rounded())
        let panels = tiles.filter { p in
            p.pts.allSatisfy { $0.x >= tw(a,0) && $0.x <= tw(b,0) && ($0.y-z)*side > 0.9 }
        }
        verify(panels.count == n*2 && panels.allSatisfy { p in
            let q = p.pts.reduce(P2.zero,+)/4
            return abs(p.y0-d-3.66)<0.001 && lamps.contains { Poly.contains($0.pts,q) }
        },"Galleria soffit panels and recessed lights at "+String(a))
    }
    let returnX = tw(293,8)
    verify(world.prisms.contains { p in
        p.mat == .shopVent && abs(p.y0-8.90)<0.001 && abs(p.y1-9.24)<0.001 &&
        Poly.contains(p.pts,P2(returnX,8)) && !Poly.contains(p.pts,P2(returnX,8.4)) &&
        !Poly.contains(p.pts,P2(returnX,7.8))
    },"East 1 grille returns in front of the lobby glass")
    // The lower fold follows the short return and both parts of the
    // crossing. Its bright edge stays behind the round column noses.
    for x:Float in [293,297,302] {
        let u = tw(x,8)
        let hem = P2(u,7.845)
        verify(world.prisms.contains { p in
            p.mat == .canopy && abs(p.y0-8.56)<0.001 && abs(p.y1-8.615)<0.001 &&
            Poly.contains(p.pts,hem) && !Poly.contains(p.pts,P2(u,7.79)) &&
            !Poly.contains(p.pts,P2(u,7.90))
        },"East 1 pale grille sill at "+String(x))
        verify(world.prisms.contains { p in
            p.mat == .gallerySteel && abs(p.y0-8.56)<0.001 && abs(p.y1-8.90)<0.001 &&
            Poly.contains(p.pts,P2(u,8)) && !Poly.contains(p.pts,hem) &&
            Poly.contains(p.pts,P2(u,8.4)) == (x>295)
        },"East 1 folded return below the vent at "+String(x))
        verify(!world.solids.contains {
            $0.y0<d+2.4 && $0.y1>d+0.15 && Poly.contains($0.pts,hem)
        },"East 1 clearance below the grille sill at "+String(x))
    }
    // Both the open well and the bridge have a louvre overhead.
    for x:Float in [297,302] {
        let q = P2(tw(x,8.91),8.91)
        verify(world.prisms.contains {
            $0.mat == .dark && abs($0.y0-8.85)<0.001 && Poly.contains($0.pts,q)
        },"East 1 louvre at "+String(x))
        verify(world.prisms.contains { p in
            p.mat == .shopVent && abs(p.y0-8.90)<0.001 && abs(p.y1-9.24)<0.001 &&
            Poly.contains(p.pts,P2(q.x,8.0)) && !Poly.contains(p.pts,P2(q.x,7.8))
        },"East 1 recessed grille below the header at "+String(x))
        verify(!world.solids.contains {
            $0.y0 < d+2.4 && $0.y1 > d+0.15 && Poly.contains($0.pts,q)
        },"East 1 clearance below the louvre at "+String(x))
        let deck = world.solids.contains { abs($0.y1-d)<0.001 && Poly.contains($0.pts,q) }
        verify(deck == (x>300),"East 1 well and crossing floor at "+String(x))
    }
    walk("Arcade to Royal Cafeteria",from:V3(382,d,-16.86),[(368.7,-16.86),(368.7,-23.8)],
         expectY:d,area:"Royal Cafeteria")
}
let galleryStores:[(Float,Float,String,Int)] = [(324.8,13.4,"Tokyo Bay Kitchen",151),(412.7,13.4,"Tsukiji Shokudo Genchan",196),
    (282.84,-21,"FamilyMart",0),(368.7,-21,"Royal Cafeteria",150),(456.65,-21,"C&C Dining",132)]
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
    if name == "C&C Dining" {
        let tops = world.prisms.filter {
            $0.mat == .curryAsh && abs($0.pts[0].x-tw(x,z))<13.2 && ($0.pts[0].y-z)*s > 0 && ($0.pts[0].y-z)*s < 7.6
        }
        let window = tops.filter { $0.pts[0].y > z-2 }
        let middle = tops.filter { $0.pts[0].y < z-2 && $0.pts[0].y > z-5 }
        verify(window.count==12 && middle.count==6 && tops.count==24,"Curry window, shared and rear tables")
        let counts = [1.035,3.79,6.54].map { v in
            seats.filter { abs($0.pts[0].y-z+Float(v))<0.98 }.count
        }
        verify(counts == [48,48,36],"Curry seating split across three rows")
        let lamps = world.prisms.filter {
            $0.mat == .light && abs($0.y0-d-2.466)<0.001 && abs($0.pts[0].y-z+3.79)<0.23 && abs($0.pts[0].x-tw(x,z))<13
        }
        verify(lamps.count==6,"Six lit planters above Curry shared tables")
        for s:Float in [-1,1] {
            let center = P2(tw(x+s*5.069,z),z-6.18)
            verify(world.solids.contains { $0.y0>d && $0.y1<d+0.5 && Poly.contains($0.pts,center) },
                   "Curry freestanding planter collision "+String(s))
        }
    }
    if name == "Tokyo Bay Kitchen" {
        verify(seats.filter { $0.mat == .harborOak }.count==56,"Dark window chairs in Tokyo Bay Kitchen")
        verify(seats.filter { $0.mat == .ivory }.count==95,"Cream seats in Tokyo Bay Kitchen")
        let stools = seats.filter { item in
            item.mat == .harborOak && item.pts[0].x>tw(x+7.08,z) && item.pts[0].y<z+1.2
        }
        verify(stools.count==8,"Eight single-sided window counter seats")
        let labels = world.signs.filter { abs($0.pos.z-18.825)<0.003 && abs($0.pos.x-tw(x,z))<5 && abs($0.pos.y-d-2.365)<0.002 }
        verify(labels.count==5 && Set(labels.map { $0.text }).count==5,"Tokyo Bay Kitchen serving sections")
    }
    for offset:Float in [2.415,5.165] {
        let aisle = z+s*offset
        walk(name+" dining aisle",from:V3(x-11,d,aisle),[(x+11,aisle)],expectY:d,area:name,tolerance:0.15)
    }
}
if let i = world.teleports.firstIndex(where:{$0.name=="Tokyo Bay Kitchen Pickup"}) {
    print("Tokyo Bay Kitchen Pickup startArea",i+1)
    walk("Tokyo Bay Kitchen Pickup to serving line",from:world.teleports[i].pos,[(tw(324.8,18.4),18.4)],expectY:d,area:"Tokyo Bay Kitchen",worldSpace:true,tolerance:0.15)
    walk("Harbor serving counter barrier",from:nil,[(324.8,20.21)],barrier:true,expectY:d,area:"Tokyo Bay Kitchen")
} else { verify(false,"Tokyo Bay Kitchen Pickup destination") }
if let i = world.teleports.firstIndex(where:{$0.name=="C&C Window Aisle"}) {
    print("C&C Window Aisle startArea",i+1)
    walk("Curry window aisle to arcade",from:world.teleports[i].pos,[(tw(456.65,-23.415),-23.415),(tw(456.65,-19),-19)],expectY:d,area:"Galleria",worldSpace:true,tolerance:0.16)
} else { verify(false,"C&C Window Aisle destination") }
if let i = world.teleports.firstIndex(where:{$0.name=="C&C Display"}) {
    print("C&C Display startArea",i+1)
    let c = world.teleports[i].pos
    verify(world.solids.contains { $0.y1>d+0.5 && Poly.contains($0.pts,P2(c.x,-20.24)) },
           "Curry display plinth blocks walking through glass")
    let cards = world.signs.filter { $0.text.hasPrefix("¥") && abs($0.pos.x-c.x)<1.1 && abs($0.pos.z+20.013)<0.01 }
    verify(cards.count==15,"Curry display has one label per meal")
    for (j,count) in [4,4,7].enumerated() {
        let h = d+0.628+Float(j)*0.43
        verify(cards.filter { abs($0.pos.y-h)<0.01 }.count==count,"Curry display tier "+String(j+1))
    }
} else { verify(false,"C&C Display destination") }
walk("Curry display to dining room",from:V3(459.27,d,-17.94),[(456.65,-17.94),(456.65,-23.5)],expectY:d,area:"C&C Dining")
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
for north in [true,false] {
    let name = north ? "N" : "S"
    let signs = world.signs.filter { $0.text.hasPrefix("Concourse poster "+name) }
    verify(signs.count == (north ? 9 : 6) && signs.filter { $0.width==1.456 }.count == (north ? 2 : 3),
           name+" wall poster inventory")
    for s in signs {
        let wallDistance = north ? (s.pos.x+s.pos.z-54)/sqrt(2) : (103.5-s.pos.x-s.pos.z)/sqrt(2)
        let direction:Float = north ? 1 : -1
        verify((s.width==0.728 || s.width==1.456) && s.height==1.03 &&
               abs(s.pos.y-d-1.86)<0.001 && abs(wallDistance-(north ? 0.267 : 0.197))<0.001 &&
               sin(s.yaw)*direction>0.706 && cos(s.yaw)*direction>0.706,s.text+" faces aisle at frame depth")
    }
}
walk("North poster aisle",from:streetPos(22,2.65,d),[streetXY(48,2.65)],expectY:d,area:"North Concourse",worldSpace:true,tolerance:0.12)
walk("North poster bench",from:streetPos(35,3,d),[streetXY(35,0.65)],barrier:true,expectY:d,area:"North Concourse",worldSpace:true)
walk("South poster aisle",from:V3(73,d,24),[(59,38)],expectY:d,area:"South Concourse",worldSpace:true,tolerance:0.12)
walk("South poster wall",from:V3(66,d,31),[(70,35)],barrier:true,expectY:d,area:"South Concourse",worldSpace:true)
let westRises = world.westApproachPanels.filter { $0.3 == .northGlass && abs($0.1.y-$0.0.y-3.2)<0.002 }
verify(westRises.count==5 && world.westApproachPanels.count==17,"West approach five roof steps and two inner panes")
verify(world.airOutlets.filter { abs($0.center.y-9.21)<0.001 && $0.facing.x < -0.7 && $0.facing.y < -0.7 }.count==30,
       "West approach paired registers")
let westDrums = world.prisms.filter { $0.mat == .concrete && $0.pts.count==36 && abs($0.y1-9.48)<0.001 && $0.y0==d }
verify(westDrums.count==6,"West approach six round columns")
for (index,label) in ["West 3·4 split","West 3·4 turn","West 1·2 straight"].enumerated() {
    let z = Float(31.325)+Float(index)*12
    let post = P2(93.15-z,z)
    verify(world.signs.contains { s in
        guard s.text==label else { return false }
        let edge = P2(s.pos.x,s.pos.z)-P2(cos(s.yaw),-sin(s.yaw))*(s.width/2)
        let gap = simd_dot(post-edge,P2(repeating:1/sqrt(2)))-0.525
        print(label,"face gap in metres",gap)
        return gap>0.045 && gap<0.13 && abs(s.pos.y-8.9)<0.002
    },label+" face starts clear of column")
}
if let i = world.teleports.firstIndex(where:{$0.name=="South Concourse · West Halls"}) {
    print("West approach startArea",i+1)
    walk("West approach under all signs",from:world.teleports[i].pos,[(32,56)],expectY:d,area:"South Concourse",worldSpace:true,tolerance:0.1)
    walk("West approach glazing aisle",from:V3(24,d,57),[(56,25)],expectY:d,area:"South Concourse",worldSpace:true,tolerance:0.1)
} else { verify(false,"West approach Go destination") }
let westSignBeams = world.beams.filter { b in
    b.mat == .steel && abs(b.p0.y-8.61)<0.001 && abs(b.width-0.18)<0.001 && abs(b.height-0.58)<0.001
}
let signsAligned = westSignBeams.count == 3 && westSignBeams.allSatisfy { b in
    let run = b.p1-b.p0
    return abs(run.x-run.z)<0.01 && abs(simd_length(run)-9.68)<0.02
}
if !signsAligned { failures += 1 }
print(signsAligned ? "PASS" : "FAIL","South Concourse overhead signs span aisle",westSignBeams.count)
walk("Entrance Hall to South Concourse",from:V3(62.7,d,11),[(62.7,23),(48,38)],expectY:d,area:"South Concourse",worldSpace:true)
walk("South Concourse to West 1",from:nil,[(28,58),(30,66),(31.38,74.57),(20.91,85.04),(21,88),(32,88),(39,85.3),(60,85.3)],expectY:0,area:"West 1",worldSpace:true,tolerance:0.12)
// E_W_all sheets 1 and 2 show three separate paths at the West 3–4 turn.
func westRiseXY(_ lane:Int,_ along:Float,_ top:Bool = false) -> (Float,Float) {
    let offset = Float(lane)*1.66
    return ((top ? 42.3 : 55.6)+(offset-along)/sqrt(2),
            (top ? 57.3 : 44)+(offset+along)/sqrt(2))
}
let directFlights = world.solids.filter { s in
    s.conveyor>0 && s.oneWay && s.y0==d && s.y1==u &&
    min(simd_distance(s.rampA,P2(55.6,44)),simd_distance(s.rampB,P2(55.6,44)))<2
}
verify(directFlights.count==3 && directFlights.filter{$0.rampYA==d}.count==2,"West direct bank has two ascending lanes and one descending")
for lane in -1...1 {
    let q = westRiseXY(lane,9)
    let v = world.conveyorVelocity(at:P2(q.0,q.1),y:d+4.498)
    verify(v != nil && (v?.y ?? 0)*(lane<0 ? -1 : 1)>0.52,"West direct conveyor direction \(lane)")
    let start = westRiseXY(lane,-1)
    let neighbor = westRiseXY(lane==1 ? 0 : lane+1,-1)
    walk("West direct handrail \(lane)",from:V3(start.0,d,start.1),[neighbor],barrier:true,expectY:d,area:"South Concourse",worldSpace:true,tolerance:0.08)
}
if let stop = world.teleports.firstIndex(where:{$0.name=="West 3·4 Escalators"}) {
    print("West direct startArea",stop+1)
    walk("West direct centre ascent",from:world.teleports[stop].pos,[westRiseXY(0,0.65)],wait:31,expectY:u,area:"West",worldSpace:true,tolerance:0.1)
    walk("West direct centre exit",from:nil,[westRiseXY(0,2.75,true),(38.5,64)],expectY:u,area:"West",worldSpace:true,tolerance:0.1)
} else { verify(false,"West direct bank destination") }
let westOuterStart = westRiseXY(1,-3)
walk("South Concourse direct ride to 4F",from:V3(westOuterStart.0,d,westOuterStart.1),[westRiseXY(1,0.65)],wait:31,expectY:u,area:"West",worldSpace:true,tolerance:0.1)
walk("South Concourse landing to West 3",from:nil,[westRiseXY(1,2.62,true),(38.8,62.14),(37,76),(37,86.5),(60,86.5)],expectY:u,area:"West 3",worldSpace:true)
walk("West 3 to South Concourse down",from:nil,[(37,86.5),(37,74),(38.5,61.1),westRiseXY(-1,2.8,true),westRiseXY(-1,-0.65,true)],wait:31,expectY:d,area:"South Concourse",worldSpace:true,tolerance:0.1)
walk("South Concourse to Entrance Hall",from:nil,[westRiseXY(-1,-2.7),(53,35),(62.7,24),(62.7,11)],expectY:d,area:"Entrance Hall",worldSpace:true)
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
verify(Set(world.westTubeEnds).count == 4 && world.westTubeEnds.allSatisfy { end in
    world.beams.contains { $0.mat == .portalRod && $0.width == 0.314 && ($0.p0 == end || $0.p1 == end) }
}, "West long truss has four rounded chord ends")
let landingWeb = world.beams.filter { b in
    b.mat == .portalRod && b.width == 0.106 && b.p0.z > 125.44 && b.p1.z < 127.71 &&
    abs(b.p1.y-b.p0.y)>1.36 && abs(b.p0.x+10.5)<3
}
verify(landingWeb.count == 12,"West long landing has six braces per side")
do {
    let outer = world.beams.filter { b in
        b.mat == .portalRod && abs(b.p0.x+8.21)<0.002 && abs(b.p1.x+8.21)<0.002 &&
        b.p0.z>100.2 && b.p1.z<125.46
    }
    let uprights = outer.filter { $0.width == 0.144 && abs($0.p0.z-$0.p1.z)<0.001 }
    let diagonals = outer.filter { $0.width == 0.137 && $0.p0.y>$0.p1.y }
    verify(uprights.count==16 && diagonals.count==15,"West open truss repeats one diagonal in each bay")
    verify(outer.contains { b in
        guard b.width == 0.284 else { return false }
        let axis = simd_normalize(b.p1-b.p0)
        let contact = b.p0.z-b.p0.y*axis.z/axis.y
        return b.p0.y+0.142*axis.z < 0 && abs(contact-100.572)<0.002
    }, "West lower chord rim buried below granite at the first post")
    verify(world.westTubeEnds.contains { abs($0.x+8.21)<0.002 && abs($0.z-101.05)<0.002 },
           "West outer cap at first upright")
}
walk("West long low frame blocks crossing",from:V3(-6,0,101),[(-8.2,101)],barrier:true,expectY:0,area:"Atrium",tolerance:0.1)
verify(rider.pos.x < -7.5 && rider.pos.x > -8.1,"West long frame stops the walker at the revised outer tube")
do {
    let mesh = MeshBuilder()
    mesh.beam(V3(2,3,4),V3(2,3,4),width:0.1,height:0.2)
    verify(mesh.isEmpty,"Zero length beam skipped")
    mesh.beam(V3(2,3,4),V3(2,1,4),width:0.1,height:0.2)
    if mesh.isEmpty { verify(false,"Vertical beam missing") }
    else {
        let g = mesh.geometry()
        let bounds = g.boundingBox
        verify(g.elements.first?.primitiveCount==12 && abs(bounds.min.x-1.95)<0.001 &&
               abs(bounds.max.z-4.1)<0.001 && bounds.min.y==1 && bounds.max.y==3,"Vertical beam closed section")
    }
}
let entrancePosts = world.prisms.filter { p in
    guard p.mat == .steel && abs(p.y0-d-5.35)<0.001 && abs(p.y1-13.6)<0.001 else { return false }
    let mid = (p.pts[0]+p.pts[2])*0.5
    return abs(mid.y+16.3)<0.001 || abs(mid.y-8.0)<0.001
}
verify(entrancePosts.count==178,"Entrance upper mullions "+String(entrancePosts.count))
let galleryClamps = world.prisms.filter { $0.mat == .rail && abs($0.y0-d-0.107)<0.001 && abs($0.y1-d-1.018)<0.001 }
verify(galleryClamps.count==2*world.galleryScreens.count,"East screen stanchions "+String(galleryClamps.count))
let crownFolds = world.bridgeFaces.filter { face in
    face.4 == .towerSkin && face.0.y>=45.37 && face.0.z < -42 && abs(face.0.x-0.8)<5
}
verify(crownFolds.count==8,"Tower station apex cheeks and cap "+String(crownFolds.count))
do {
    let sleeves = world.beams.filter { $0.mat == .staySocket && $0.width==0.156 && $0.p0.x>230 }
    let ducts = world.beams.filter { $0.mat == .galleryDuct }
    verify(sleeves.count == ducts.count+2 && sleeves.allSatisfy { $0.p0.y>9.8 && $0.p1.y<10.1 },
           "Galleria duct end and joint sleeves "+String(sleeves.count))
    func gratings(_ y:Float,_ near:Float) -> Int {
        world.prisms.filter { $0.mat == .steel && abs($0.y0-y+0.18)<0.001 && abs($0.y1-y+0.14)<0.001 &&
            abs(($0.pts.map { $0.y }.max()!)+near)<0.01 }.count
    }
    verify(gratings(36,28.65) == 56 && gratings(44.35,31.43) == 24,"Station gallery decks follow the plan depths")
    let jambs = world.prisms.filter { $0.mat == .steel && $0.y0==0 && $0.pts.allSatisfy { $0.y>429.01 && $0.y<429.15 } }
    verify(jambs.count == 30,"P3 seaward intermediate posts "+String(jambs.count))
    for y in SouthGarage.heights {
        verify(world.resolve(P2(-91.91,425),y:y)==nil,"P3 open screen protects western edge at "+String(y))
    }
}
do {
    let soffits = world.prisms.filter { $0.mat == .titanium && abs($0.y0-51.80)<0.001 && abs($0.y1-52.37)<0.001 }
    verify(soffits.count == 4 && soffits.allSatisfy { slab in
        slab.pts.allSatisfy { abs($0.x-0.8)<46.5 && abs($0.y)<46.5 }
    },"8F terrace soffit stays behind the four inclined faces "+String(soffits.count))
    let runs = world.prisms.filter { $0.mat == .galleryAisle }
    let folds = world.beams.filter { b in
        b.height == 0.005 && b.width>1 && b.p0.y>World.deck+0.21 && b.p0.y<World.deck+0.28 &&
        abs(abs(b.p0.z+3.825)-1.69)<0.04
    }
    verify(folds.filter { $0.mat == .dark }.count == 2*runs.count &&
           folds.filter { $0.mat == .bridgeMetal }.count == 4*runs.count,
           "Aisle-facing metal folds and reveals on both belts")
    let seals = world.prisms.filter { $0.mat == .dark && $0.y0 == World.deck+0.277 && $0.y1 == World.deck+0.291 }
    verify(!runs.isEmpty && seals.count == 8*runs.count,"East moving walk seals on both glass faces "+String(seals.count))
    let inset = world.prisms.filter { $0.mat == .pierFrame && $0.y0 == World.deck+0.076 && $0.pts.count == 24 }
    verify(inset.count == 1 && inset[0].pts.allSatisfy { abs(simd_distance($0,P2(282,-3.825))-0.1)<0.001 },
           "Galleria 200 mm inset within first aisle")
    let trays = world.prisms.filter { $0.mat == .canopy && $0.y1<4.8 && $0.pts[0].x == -103.31 && $0.pts[1].x == -103.07 }
    verify(trays.count == 54 && trays.allSatisfy { $0.pts.allSatisfy { p in p.y>291 && p.y<389 } },
           "South pier planted trays inside parking screens "+String(trays.count))
}
let p3Shelves = world.beams.filter { $0.mat == .canopy && $0.width==0.387 && $0.height==0.11 }
verify(p3Shelves.count==13*27 && p3Shelves.allSatisfy { b in
    min(b.p0.z,b.p1.z)>=411.6 && max(b.p0.z,b.p1.z)<431
},"South P3 shelves clear of ramp "+String(p3Shelves.count))
verify(world.beams.filter { ($0.mat == .clippedHedge || $0.mat == .southPlanting) && $0.width==0.287 }.count==37*27,"South P3 planted rows")
let markerJets = world.airOutlets.filter { abs($0.center.y-4.99)<0.001 && $0.radius==0.295 }
verify(markerJets.count==6 && markerJets.filter { abs($0.facing.y)>0.25 }.count==4,"West folded outlet faces")
verify(world.beams.filter { $0.mat == .westDuct && abs($0.p1.y-2.75)<0.001 && $0.width==0.104 }.count==4,"West four suspended tips above walking height")
// Registered image coordinates, measured at 1200 x 800 in photo 40.
let jetPixels = [P2(64,475),P2(88,473),P2(103,471)]
let nearJets = markerJets.filter { $0.center.x>8 }.sorted { $0.center.z<$1.center.z }
verify(nearJets.count==3,"West 1 outlet count")
for (jet,target) in zip(nearJets,jetPixels) {
    let v = jet.center-V3(8,7.268,86.66)
    let pitch:Float = 0.041715
    let scale:Float = 476.106/(v.z*cos(pitch)+v.y*sin(pitch))
    let uv = P2(600-v.x*scale,400+(v.z*sin(pitch)-v.y*cos(pitch))*scale)
    verify(abs(uv.y-target.y)<3 && abs(uv.x-target.x)<11,"West 1 photo 40 jet "+String(describing:uv))
}
for z:Float in [-7.387,-0.213] {
    let caps = world.prisms.filter { p in
        guard p.mat == .bridgeMetal && abs(p.y0-d+0.169)<0.001 && abs(p.y1-d-0.029)<0.001 else { return false }
        return abs((p.pts[0].y+p.pts[2].y)/2-z)<0.001
    }
    verify(caps.count==5,"East folded fascia sections "+String(caps.count)+" at "+String(z))
}
verify(world.prisms.filter { $0.mat == .southCove && abs($0.y0-6.56)<0.001 && abs($0.pts[0].y-390.56)<0.04 }.count==8,"South 2 corridor panes")
for x:Float in [98.48,99.64] {
    walk("Tower guide barrier "+String(x),from:V3(x,d,-13),[(x,-18)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
}
walk("Tower guide bypass",from:V3(101,d,-13),[(101,-17)],expectY:d,area:"Entrance Hall",worldSpace:true)
walk("West 1 under sign",from:V3(26,0,108.27),[(32,108.27)],expectY:0,area:"Atrium",worldSpace:true)
walk("West 2 under sign",from:V3(-11,0,107.3),[(-16,107.3)],expectY:0,area:"Atrium",worldSpace:true)
let eastTrays = world.prisms.filter { $0.mat == .planterSoil && abs($0.y1-d-1.093)<0.001 && abs($0.pts[0].y-7.32)<0.1 }
let eastBrackets = world.galleryScreens.filter { $0.0.x>tw(306.5,7.48) && $0.0.x<tw(345,7.48) && abs($0.0.y-7.48)<0.025 }
verify(!eastTrays.isEmpty && eastTrays.count==eastBrackets.count,"East 4 one planter per screen")
verify(world.prisms.filter { $0.mat == .southCabinet && abs($0.pts.map{$0.y}.min()!-12.94)<0.001 }.count==48,"Entrance arcade panel courses")
walk("Entrance arcade frontage",from:V3(83,d,10),[(100,10),(93.85,10)],expectY:d,area:"Entrance Hall",worldSpace:true)
walk("Entrance arcade wall",from:nil,[(93.85,14)],barrier:true,expectY:d,area:"Entrance Hall",worldSpace:true)
walk("West long clear beneath span",from:V3(-6,0,108),[(-12.65,108)],expectY:0,area:"Atrium",tolerance:0.12)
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
if let i = world.teleports.firstIndex(where:{$0.name=="West 4 Gallery Sign"}) {
    print("West gallery sign startArea",i+1)
    walk("West 4 sign approach",from:world.teleports[i].pos,[(10.8,139.15),(5,139.15)],expectY:u,area:"West 4F Gallery",worldSpace:true)
} else { verify(false,"West 4 gallery sign viewpoint") }
walk("West 3 beneath marker",from:V3(41.15,u,104),[(41.15,110)],expectY:u,area:"West 4F Gallery",worldSpace:true)
walk("West 4F sheltered gallery", from: V3(38, u, 100), [(38, 135), (-12, 135)], expectY: u, area: "West 4F Gallery")
if let i = world.teleports.firstIndex(where:{$0.name=="West 1F Services"}) {
    print("West services startArea",i+1)
    func service(_ label:String,_ path:[(Float,Float)],_ area:String,_ start:V3? = nil) {
        walk("West services "+label,from:start,path,expectY:0,area:area,worldSpace:true,tolerance:0.09)
    }
    service("corridor",[(24.15,72),(24.15,69)],"West Service Corridor",world.teleports[i].pos)
    service("nursery",[(24.15,65.89),(20,65.89),(19.8,67.2)],"West Nursery")
    service("changing 2",[(19.8,65.89),(24.15,65.89),(24.15,63.36),(22.23,63.36),(22.23,62.11),(20,62.11)],"West 2 Dressing Room")
    service("kitchen",[(22.23,62.11),(22.23,63.36),(24.15,63.36),(24.15,59.46),(22.84,59.46)],"West Kitchenette")
    service("first aid",[(24.15,59.46),(24.15,58.84),(26.18,58.84),(26.18,57.4)],"West First Aid")
    service("changing 1",[(26.18,58.84),(24.15,58.84),(24.15,55.86),(22.1,55.86),(22.1,55.33),(20,55.33)],"West 1 Dressing Room")
    service("outer doors",[(22.1,55.33),(22.1,55.86),(24.15,55.86),(24.15,52.3),(10,52.3),(10,68.2)],"West Vestibule")
    service("back to atrium",[(10,73),(8,80)],"Atrium")
    service("other door",[(5.94,73),(5.94,65),(10,65),(10,68.2)],"West Vestibule",V3(5.94,0,77))
    service("men",[(26.52,69.1),(27.2,69.1),(27.2,64)],"West Men's Restroom",V3(26.52,0,72))
    service("women",[(32.36,69.1),(31.6,69.1),(31.6,64)],"West Women's Restroom",V3(32.36,0,72))
    for x:Float in [-17.31,-13.93,-10.55] {
        service("West 2 pair \(x)",[(x,77.9)],"Atrium",V3(x,0,71))
    }
    service("West 1 pair",[(42.99,67.5),(41,73.5)],"Atrium",V3(42.99,0,61))
    walk("West services fixed panel",from:V3(7.96,0,73),[(7.96,66)],barrier:true,expectY:0,area:"Atrium",worldSpace:true)
} else { verify(false,"West services destination") }
if let stop = world.teleports.firstIndex(where:{$0.name=="West Lift"}),
   let lift = world.elevators.first(where:{$0.westArrival}) {
    print("West lift startArea",stop+1)
    verify(lift.stops == [0,d,u],"West lift 1F 2F 4F")
    for x:Float in [42.56,43.5,44.44] {
        for z:Float in [75.6,76.54,77.48] {
            verify(!world.prisms.contains { $0.y1>0.07 && $0.y0<u+2.8 && Poly.contains($0.pts,P2(x,z)) },"West lift shaft clear \(x) \(z)")
        }
    }
    walk("West lift call at gallery",from:world.teleports[stop].pos,[(43.5,73.5)],wait:3,expectY:u,area:"West 4F",worldSpace:true,tolerance:0.12)
    walk("West lift to concourse",from:nil,[(43.5,76.54)],wait:3,expectY:d,area:"West Lift",worldSpace:true,tolerance:0.1)
    walk("West lift 2F exit",from:nil,[(43.5,73.5),(41,73.5),(38,69)],expectY:d,area:"Atrium Arrival",worldSpace:true,tolerance:0.1)
    walk("West lift to atrium",from:nil,[(41,73.5),(43.5,73.5),(43.5,76.54)],wait:2.4,expectY:0,area:"West Lift",worldSpace:true,tolerance:0.1)
    walk("West lift 1F exit",from:nil,[(43.5,73.5),(38,73.5)],expectY:0,area:"Atrium",worldSpace:true,tolerance:0.1)
    walk("West lift through to 4F",from:nil,[(43.5,73.5),(43.5,76.54)],wait:7.5,expectY:u,area:"West Lift",worldSpace:true,tolerance:0.1)
    walk("West lift to West 3",from:nil,[(43.5,73.5),(41,73.5),(40,79),(37,86.5),(60,86.5)],expectY:u,area:"West 3",worldSpace:true,tolerance:0.1)
} else { verify(false,"West lift and Go destination") }
walk("West 4F indoor arrival", from: V3(37, u, 98), [(37, 74)], expectY: u, area: "West 4F Gallery")
walk("West 4F diagonal exit",from:nil,[(34,72.5),(28.73,74.73),(20.73,82.73),(5,78)],expectY:u,area:"Rooftop",worldSpace:true)
walk("West 4F terrace return",from:nil,[(20.73,82.73),(28.73,74.73),(34,72.5),(37,74)],expectY:u,area:"West 4F Gallery",worldSpace:true)
walk("West 4F fixed pane",from:V3(30,u,80),[(26,84)],barrier:true,expectY:u,area:"West 4F Gallery",worldSpace:true)
walk("West terrace setback",from:V3(5,u,78),[(5,69)],barrier:true,expectY:u,area:"Rooftop",worldSpace:true)
if let slot = world.teleports.firstIndex(where:{$0.name=="West 4 Organizer Office"}) {
    print("West office startArea",slot+1)
    verify(world.area(at:world.teleports[slot].pos)?.name=="West 4 Organizer Office","West office shortcut")
} else { verify(false,"West office destination") }
for (hall,t,room) in [(3,Float(92.5),"Organizer Office"),(3,120.9,"Meeting Room 1"),(4,-7.1,"Meeting Room 1"),(4,22.5,"Organizer Office")] {
    let start = hall == 3 ? V3(51,u,t) : V3(t,u,149)
    let end = hall == 3 ? (Float(45.3),t) : (t,Float(143.5))
    let name = "West \(hall) " + room
    let office = room=="Organizer Office"
    let size:Float = office ? (hall==3 ? 38 : 37) : 40
    let plan = world.areas.first { $0.name==name }
    verify(abs((plan.map { abs(Poly.area($0.pts)) } ?? 0)-size)<0.01,name+" 4F clear area")
    walk(name+" entry",from:start,[end],expectY:u,area:name,tolerance:0.18)
    func point(_ s:Float,_ d:Float)->(Float,Float) {
        hall==3 ? (43.34+d,s) : (s,141.57+d)
    }
    let turn:Float = office ? (hall==3 ? 93.14 : 22.2) : t
    let far:Float = hall==3 ? (office ? 100.22 : 113.36) : (office ? 15.15 : 0.24)
    let route = [point(turn,1.98),point(turn,0.54),point(far,0.54)]
    walk(name+" board aisle",from:nil,route,expectY:u,area:name,tolerance:0.08)
    walk(name+" return",from:nil,Array(route.reversed())+[end,(start.x,start.z)],expectY:u,area:"West \(hall)",tolerance:0.08)
}
for hall in 1...4 {
    for suffix in (hall<=2 ? ["Organizer Office 1","Organizer Office 2","Meeting Room 1"] : ["Organizer Office","Meeting Room 1"]) {
        let title = "West \(hall) "+suffix
        guard let room = world.areas.first(where:{$0.name==title}) else { verify(false,title+" missing");continue }
        let base:Float = hall<=2 ? 0 : u
        let items = world.prisms.filter { p in
            p.y0>=base && p.y1<=base+2.5 && (p.mat == .seat || p.mat == .shellMetal || p.mat == .officeFloor) &&
            Poly.contains(room.pts,p.pts.reduce(P2.zero,+)/Float(p.pts.count))
        }
        let office = suffix.hasPrefix("Organizer")
        verify(items.filter { $0.mat == .seat && abs($0.y1-base-0.54)<0.01 }.count == (office ? 8 : 16),title+" seats")
        verify(items.contains { $0.mat == .officeFloor },title+" gray floor")
        if office { verify(items.filter { $0.mat == .shellMetal && abs($0.y1-base-1.99)<0.01 }.count==6,title+" locker bank") }
    }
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
if let index = world.teleports.firstIndex(where:{$0.name=="West 1 Kitchenette 5"}) {
    print("West pantry startArea",index+1)
    walk("West pantry shortcut",from:world.teleports[index].pos,[(48.91,143.66),(48.91,142.36)],expectY:d,area:"West 1 Kitchenette 5",worldSpace:true,tolerance:0.08)
} else { verify(false,"West pantry destination") }
for hall in [1,2] {
    func x(_ v:Float)->Float { hall==1 ? v : 16.6-v }
    let title = "West \(hall) Kitchenette \(hall==1 ? 5 : 4)"
    let entry = (x(48.91),Float(143.68)), turn = (x(48.91),Float(145.31))
    let gallery = (x(46.85),Float(143.68))
    walk("West pantry \(hall) from meeting room 5",from:V3(x(49.5),d,139.85),[(x(46.85),139.85),gallery,entry,(x(48.91),142.36)],expectY:d,area:title,worldSpace:true,tolerance:0.08)
    walk("West pantry \(hall) counter",from:nil,[(x(48.91),141.22)],barrier:true,expectY:d,area:title,worldSpace:true,tolerance:0.08)
    for men in [true,false] {
        let door = x(men ? 51.67 : 53.23)
        let room = "West \(hall) " + (men ? "Men's Restroom" : "Women's Restroom")
        walk(room+" from kitchen",from:nil,[entry,turn,(door,145.31),(door,142.36)],expectY:d,area:room,worldSpace:true,tolerance:0.08)
        walk(room+" basin",from:nil,[(door,141.22)],barrier:true,expectY:d,area:room,worldSpace:true,tolerance:0.08)
        walk(room+" return",from:nil,[(door,145.31),turn,entry,(x(48.91),142.36)],expectY:d,area:title,worldSpace:true,tolerance:0.08)
    }
    walk("West pantry \(hall) to room 6",from:nil,[entry,gallery,(x(46.85),146.1)],expectY:d,area:"West \(hall) Meeting Room 6",worldSpace:true,tolerance:0.08)
}
if let slot = world.teleports.firstIndex(where:{$0.name=="West 1 Meeting Room 2"}) {
    print("West meeting startArea",slot+1)
}
for hall in [1,2] {
    func x(_ a:Float)->Float { hall==1 ? a : 16.6-a }
    for (room,size):(Int,Float) in [(2,81),(3,43),(4,43),(5,45),(6,85),(7,53)] {
        let name = "West \(hall) Meeting Room \(room)"
        guard let plan = world.areas.first(where:{$0.name==name}) else {
            verify(false,name+" missing"); continue
        }
        verify(abs(abs(Poly.area(plan.pts))-size)<0.01,name+" clear floor area")
        let furnished = room==2 || room==6
        let seats = world.prisms.filter { p in
            p.mat == .seat && abs(p.y1-d-0.54)<0.001 && Poly.contains(plan.pts,p.pts[0])
        }
        verify(seats.count == (furnished ? 24 : 0),name+" chair layout")
        let windows = world.prisms.filter { p in
            p.mat == .clearPane && abs(p.y1-d-3.19)<0.001 &&
            Poly.contains(plan.pts,p.pts[0]-(room<6 ? P2(hall==1 ? 0.18 : -0.18,0) : P2(0,0.18)))
        }
        verify(windows.count == (furnished ? 3 : 2),name+" tall glazing")
    }
    walk("West meeting \(hall) long aisle",from:V3(x(46),d,113.55),[(x(52.26),113.55),(x(52.26),122.25),(x(46),122.25)],expectY:d,area:"West \(hall) Gallery",worldSpace:true,tolerance:0.08)
    walk("West meeting \(hall) rear aisle",from:V3(x(37.3),d,142),[(x(37.3),148.76),(x(46.85),148.76),(x(46.85),142)],expectY:d,area:"West \(hall) Gallery",worldSpace:true,tolerance:0.08)
    walk("West meeting \(hall) open room",from:V3(x(46),d,124.55),[(x(52),124.55),(x(52),126.1),(x(55),126.1)],expectY:d,area:"West \(hall) Meeting Room 3",worldSpace:true,tolerance:0.08)
}
walk("West 1 hall glazing",from:V3(53.7,d,114),[(57,114)],barrier:true,expectY:d,area:"West 1 Meeting Room 2")
if let i = world.teleports.firstIndex(where:{$0.name=="West 2 Entrance Stair"}) {
    print("West corner startArea",i+1)
    let foot:(Float,Float) = (-24.72,76.64), bend:(Float,Float) = (-27.3,74.06)
    let landing:(Float,Float) = (-27.96,73.4), turn:(Float,Float) = (-28.84,73.6)
    walk("West corner first flight",from:world.teleports[i].pos,[(-23.94,77.42),foot,bend,landing],expectY:2.4,area:"Atrium",worldSpace:true,tolerance:0.085)
    walk("West corner gallery",from:nil,[turn,(-28.84,80.6)],expectY:d,area:"West 2 Gallery",worldSpace:true,tolerance:0.085)
    walk("West corner to meeting room",from:nil,[(-28.4,113.55),(-32.9,113.55)],expectY:d,area:"West 2 Meeting Room 2",worldSpace:true,tolerance:0.1)
    walk("West corner descent",from:nil,[(-28.4,113.55),(-28.84,81),turn,landing,bend,foot,(-23.5,77.86),(-22.3,80.55)],expectY:0,area:"Atrium",worldSpace:true,tolerance:0.085)
    for z:Float in [85.3,98,108] {
        walk("West corner balcony \(z)",from:V3(-28.5,d,z),[(-25.8,z)],expectY:d,area:"West 2 Gallery",worldSpace:true,tolerance:0.1)
        walk("West corner glass \(z)",from:nil,[(-23,z)],barrier:true,expectY:d,area:"West 2 Gallery",worldSpace:true,tolerance:0.1)
    }
    walk("West corner below gallery",from:V3(-25.25,0,80.5),[(-25.25,85.3),(-50,85.3)],expectY:0,area:"West 2",worldSpace:true,tolerance:0.1)
    walk("West corner landing rail",from:V3(-28.84,2.4,73.6),[(-28.84,71)],barrier:true,expectY:2.4,area:"Atrium",worldSpace:true,tolerance:0.1)
} else { verify(false,"West corner stair destination") }
if let i = world.teleports.firstIndex(where:{$0.name=="West 1 Gallery"}) {
    print("West bays startArea",i+1)
    walk("West bays shortcut to room 2",from:world.teleports[i].pos,[(46.38,113.55),(49.5,113.55)],expectY:d,area:"West 1 Meeting Room 2",worldSpace:true,tolerance:0.1)
    walk("West bays back to lift",from:nil,[(46.38,113.55),(46.38,73.55),(43.5,73.55)],expectY:d,area:"West Lift Lobby",worldSpace:true,tolerance:0.1)
    walk("West bays lobby to room 7",from:nil,[(46.38,73.55),(46.38,80),(45,142),(35,142),(35,146)],expectY:d,area:"West 1 Meeting Room 7",worldSpace:true,tolerance:0.1)
} else { verify(false,"West bays shortcut") }
for hall in [1,2] {
    let edge:Float = hall==1 ? 43 : -27
    let s:Float = hall==1 ? -1 : 1
    let name = "West \(hall) Gallery"
    for z:Float in [85.3,98,108,117,129,136] {
        let depth:Float = z==108 ? 1.82 : 2.5
        let goal = edge+s*(depth-0.74)
        walk("West bays \(hall) walk \(z)",from:V3(edge-s*1.4,d,z),[(goal,z)],expectY:d,area:name,worldSpace:true,tolerance:0.09)
        let rail = edge+s*depth
        verify(world.solids.contains { $0.y0==d && $0.y1>d+1 && Poly.contains($0.pts,P2(rail,z)) },"West bays \(hall) glass face \(z)")
    }
    for z:Float in [80.56,90.7,104.25,111.65,124.37,134.3] {
        let q = P2(edge+s*1.3,z)
        verify(!world.prisms.contains { $0.y1==d && Poly.contains($0.pts,q) },"West bays \(hall) open air \(z)")
        verify(world.solids.contains { $0.y0==d && $0.y1>d+1 && Poly.contains($0.pts,P2(edge,z)) },"West bays \(hall) gap guard \(z)")
    }
    walk("West bays \(hall) stop before gap",from:V3(edge-s*1.3,d,124.37),[(edge+s*1.8,124.37)],barrier:true,expectY:d,area:name,worldSpace:true,tolerance:0.1)
    walk("West bays \(hall) stop at end",from:V3(edge+s*1.3,d,122.8),[(edge+s*1.3,125.7)],barrier:true,expectY:d,area:name,worldSpace:true,tolerance:0.1)
}
walk("West 2 turn to end suite",from:V3(-25.9,d,115),[(-28.4,115),(-28.4,142),(-18.4,142),(-18.4,146)],expectY:d,area:"West 2 Meeting Room 7")
walk("Atrium stairs to West 1 suite",from:V3(11,0,131),[(11,139.35),(24,139.35),(24,142),(45,142),(45,113.55),(49.5,113.55)],expectY:d,area:"West 1 Meeting Room 2",tolerance:0.16)
let fifth = World.westFifth
for (hall,x,z,x0,x1) in [(3,Float(50.15),Float(105.2),Float(49.60),Float(50.70)),(4,8,147.6,7.37,8.63)] {
    let approach:V3 = hall == 3 ? V3(40,u,103.9) : V3(8,u,138)
    let landing = z+0.5, turn = z+3.7
    let ascent:[(Float,Float)] = [(x0,landing),(x0,turn),(x1,turn),(x1,landing)]
    let path:[(Float,Float)] = [(x,z-1.3),(x,landing)]+ascent+ascent+[(x,z-1.3)]
    walk("West \(hall) gallery to 5F",from:approach,path,expectY:fifth,area:"West 5F",tolerance:0.15)
    walk("West \(hall) 5F return",from:nil,Array(path.reversed())+[(approach.x,approach.z)],expectY:u,area:"West 4F",tolerance:0.15)
}
if let slot = world.teleports.firstIndex(where:{$0.name=="West 4 Meeting Room 3"}) {
    print("West fifth room startArea",slot+1)
}
for (hall,no,size,door,second,center,pier):(Int,Int,Float,Float,Float?,Float,Float?) in [
    (3,2,88,92.25,101.65,96.95,101.7),(3,3,81,113.75,122.15,117.95,122.8),
    (3,4,89,124.65,133.85,129.25,134.5),(3,0,48,141.75,nil,139.1,nil),
    (4,5,88,-7.15,2.35,-2.4,-0.3),(4,4,85,13.55,22.75,18.15,22.8),
    (4,3,87,25.25,34.55,29.9,34.5),(4,2,58,42.35,nil,39.75,nil)] {
    let name = no == 0 ? "West Dressing Room" : "West \(hall) Meeting Room \(no)"
    guard let room = world.areas.first(where:{$0.name==name && $0.level==Area.fifth}) else {
        verify(false,name+" missing"); continue
    }
    func spot(_ t:Float,_ d:Float)->(Float,Float) { hall==3 ? (48.6+d,t) : (t,147+d) }
    func position(_ t:Float,_ d:Float)->V3 {
        let p = spot(t,d)
        return V3(p.0,fifth,p.1)
    }
    verify(abs(abs(Poly.area(room.pts))-size)<0.01,name+" net area")
    if let t = pier {
        let p = spot(t,hall==3 ? 7.1 : 5.7)
        verify(!Poly.contains(room.pts,P2(p.0,p.1)),name+" excludes column")
        walk(name+" column stop",from:position(t,4),[spot(t,7.17)],barrier:true,expectY:fifth,area:name,worldSpace:true,tolerance:0.07)
    }
    if no==0 { continue }
    let depth = room.pts.map { hall==3 ? $0.x-48.6 : $0.y-147 }.max()!
    walk(name+" window aisle",from:position(door,-1.1),[spot(door,3.4),spot(center,3.4),spot(center,depth-0.64)],expectY:fifth,area:name,worldSpace:true,tolerance:0.08)
    walk(name+" glass boundary",from:nil,[spot(center,9.1)],barrier:true,expectY:fifth,area:name,worldSpace:true,tolerance:0.08)
    let exit = second ?? door
    walk(name+" through room",from:nil,[spot(center,3.4),spot(exit,3.4),spot(exit,-1.1)],expectY:fifth,area:"West 5F",worldSpace:true,tolerance:0.09)
    let clear = world.prisms.filter { $0.mat == .seat && $0.y0>fifth && Poly.contains(room.pts,$0.pts[0]) }
    verify(clear.isEmpty,name+" open floor")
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
for x in WestPassage.entries {
    for offset:Float in [-2,0,2] {
        let c = x+offset
        verify(!world.setWestShutters(closed:true,player:V3(c,0,WestPassage.entryZ)) && !world.westShuttersClosed,
               "Atrium shutter protects occupied lane \(c)")
        let hall = x>0 ? "West 1" : "West 2"
        walk("Atrium entrance to \(hall) lane \(c)",from:V3(c,0,135),[(c,150)],expectY:0,area:hall,worldSpace:true)
        walk("Atrium entrance return \(c)",from:nil,[(c,135)],expectY:0,area:"Atrium",worldSpace:true)
    }
}
for x in WestPassage.returns {
    verify(world.resolve(P2(x,132.92),y:0) == nil && world.resolve(P2(x,131.95),y:0) == P2(x,131.95),
           "West side jamb leaves the open crossing clear "+String(x))
    for offset:Float in [-3,0,3] {
        let p = V3(x,0,WestPassage.returnZ+offset)
        verify(!world.setWestShutters(closed:true,player:p),"West side shutter protects occupied lane \(p)")
    }
}
verify(world.setWestShutters(closed:true,player:V3(8.3,0,160)), "West shutters close from shared passage")
for x in WestPassage.returns {
    for dir:Float in [-1,1] {
        var visitor = Player()
        visitor.pos = V3(x+dir*1.6,0,WestPassage.returnZ)
        visitor.yaw = dir*Float.pi/2
        var input = MoveInput()
        input.forward = 1
        input.run = true
        for _ in 0..<20 { visitor.step(input,dt:0.05,world:world) }
        let gap = (visitor.pos.x-x)*dir
        verify(gap>=Player.radius+WestPassage.halfDepth && gap<0.61,"West side shutter \(x) direction \(dir)")
    }
}
for x in WestPassage.entries {
    for offset:Float in [-2,2] {
        for dir:Float in [-1,1] {
            var visitor = Player()
            visitor.pos = V3(x+offset,0,WestPassage.entryZ+dir*1.6)
            visitor.yaw = dir>0 ? 0 : .pi
            var move = MoveInput()
            move.forward = 1
            move.run = true
            for _ in 0..<20 { visitor.step(move,dt:0.05,world:world) }
            let gap = (visitor.pos.z-WestPassage.entryZ)*dir
            verify(gap>=Player.radius+WestPassage.halfDepth && gap<0.61,"Atrium closed shutter \(x+offset) direction \(dir)")
        }
    }
}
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
for (fixture,centre,radius) in [("sphere",P2(36.6,135.65),Float(0.905)),("cabinet",P2(30,107.3),0.36)] {
    verify(world.resolve(centre,y:0)==nil,"West 1 "+fixture+" centre blocks walking")
    for side:Float in [-1,1] {
        let outer = centre+P2(side*(radius+Player.radius+0.15),0)
        verify(world.resolve(outer,y:0)==outer,"West 1 "+fixture+" clear flank "+String(side))
    }
}
let westBoards = world.signs.filter { $0.text=="Atrium West Halls" }
verify(westBoards.count==2 && westBoards.allSatisfy { face in
    let side:Float = face.pos.x>8 ? 1 : -1
    let half = face.width/2
    let innerZ = face.pos.z+side*sin(face.yaw)*half*(-1)
    let outerZ = face.pos.z+side*sin(face.yaw)*half
    return innerZ<128.82 && outerZ>129.2 && abs(face.pos.x-8)+abs(cos(face.yaw))*half<1.95
}, "West folded signs approach the central seam and clear both piers")
let westCovers = world.prisms.filter { $0.mat == .atriumScreen }
verify(westCovers.count==1 && westCovers.allSatisfy { cover in
    let x = cover.pts.map { $0.x }
    let ratio = (x.max()!-x.min()!)/(cover.y1-cover.y0)
    return abs(ratio-1.79)<0.02 && cover.pts.allSatisfy { $0.y<128.45 }
}, "West display glass proportions and forward clearance")
verify(world.airOutlets.filter { $0.center.y==5.98 && $0.center.z==128.99 && $0.radius==0.254 }.count==4,
       "West display four air outlets beneath ticker")
for x:Float in [7.25,8.75] {
    walk("West display aisle \(x)",from:V3(x,0,124),[(x,133)],expectY:0,area:"Atrium",worldSpace:true)
    walk("West display return \(x)",from:nil,[(x,124)],expectY:0,area:"Atrium",worldSpace:true)
}
// A round post can deflect the walker around its edge. Check every
// frame against the inscribed radius of the ten-sided steel sleeve.
for side:Float in [-1,1] {
    var visitor = Player()
    visitor.pos = V3(8,0,129.3+side*2)
    visitor.yaw = side>0 ? 0 : .pi
    var move = MoveInput()
    move.forward = 1
    var nearest:Float = 2
    for _ in 0..<100 {
        visitor.step(move,dt:1.0/60,world:world)
        let delta = P2(visitor.pos.x-8,visitor.pos.z-129.3)
        nearest = min(nearest,simd_length(delta))
    }
    let limit = Player.radius+0.28*cos(Float.pi/10)
    verify(nearest >= limit-0.002 && nearest<limit+0.04 && world.resolve(P2(8,129.3),y:0)==nil,
           "West display sleeve clearance \(side) nearest \(nearest)")
}
verify(world.signs.filter { $0.text.hasPrefix("West stair blade ") && $0.height == 4.17 }.count == 4,
       "Two folded West directories with four full-height faces")
verify(world.signs.filter { $0.text == "Atrium exit arrow" }.count == 2,"West display has two exit markers")
walk("W atrium->south passage", from: V3(8, 0, 130), [(8, 150), (8, 215)], expectY: 0, area: "South Passage")
walk("W atrium stairs->2F gallery", from:V3(11,0,131),[(11,139.35),(24,139.35),(24,142),(45,142),(45,80),(46.38,79),(46.38,73.5),(41.7,73.5)],expectY:d,area:"Atrium Arrival",tolerance:0.16)
walk("West 2 flight up",from:V3(5,0,132),[(5,139.35),(-8,139.35),(-8,142),(-18.4,142),(-18.4,146)],expectY:d,area:"West 2 Meeting Room 7",tolerance:0.16)
walk("West 2 flight down",from:nil,[(-18.4,142),(-8,142),(-8,139.35),(5,139.35),(5,132)],expectY:0,area:"Atrium",tolerance:0.16)
walk("West 1 flight down",from:V3(33,d,139.7),[(33,142),(24,142),(24,139.35),(11,139.35),(11,132)],expectY:0,area:"Atrium",tolerance:0.16)
if let i = world.teleports.firstIndex(where:{$0.name=="West Atrium Overlook"}) {
    print("West overlook startArea",i+1)
    walk("West overlook across both flights",from:world.teleports[i].pos,[(33,142),(-14,142),(-14,139.5)],expectY:d,area:"Atrium Arrival",worldSpace:true,tolerance:0.12)
} else { verify(false,"West overlook destination") }
for side:Float in [-1,1] {
    for offset:Float in [22,30] {
        let x = 8+side*offset
        walk("West overlook bay \(x)",from:V3(x,d,142),[(x,139.38)],expectY:d,area:"Atrium Arrival",worldSpace:true,tolerance:0.1)
        walk("West overlook edge \(x)",from:nil,[(x,137)],barrier:true,expectY:d,area:"Atrium Arrival",worldSpace:true,tolerance:0.1)
    }
    for (a,b):(Float,Float) in [(17,18.15),(26.75,27.95)] {
        let x = 8+side*(a+b)/2
        verify(!world.prisms.contains { $0.y1==d && Poly.contains($0.pts,P2(x,139.8)) },"West overlook open notch \(x)")
        for q in [P2(x,141),P2(8+side*a,139.8),P2(8+side*b,139.8)] {
            verify(world.solids.contains { $0.y0==d && $0.y1>d+1 && Poly.contains($0.pts,q) },"West overlook notch glass \(q)")
        }
    }
}
for x:Float in [-19.35,-9.575,8,25.575,35.35] {
    let z:Float = x==8 ? 140.55 : 141
    let guards = world.solids.filter { s in
        s.y0==d && s.y1>d+1 && [z,z+0.08].contains { Poly.contains(s.pts,P2(x,$0)) }
    }
    verify(guards.count==1,"West overlook single rear guard \(x)")
}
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

// Compare the broad phase to the original scan without moving any lifts.
// One full traversal per point suffices: both smaller margins are subsets.
func checkCollisionGrid(_ world: World) {
    let anchors: [P2] = [
        P2(0,0),P2(-24,-24),P2(32,-8),P2(96,-16),
        P2(104,-544),P2(-8,-248),P2(0,-72),P2(-88,96),
        P2(-88,240),P2(-8,400),P2(128,-32),P2(184,-80),
        P2(264,-96),P2(376,0),P2(472,96),P2(544,-128)
    ]
    var probes: [P2] = []
    for p in anchors {
        for dx: Float in [-0.001,0,0.001] {
            for dz: Float in [-0.001,0,0.001] { probes.append(p+P2(dx,dz)) }
        }
    }
    for e in world.elevators.prefix(8) {
        probes.append(e.center)
        probes.append(e.landingDoor(e.stops.count-1))
    }
    for s in world.solids.lazy.filter({ $0.conveyor>0 }).prefix(12) {
        probes.append((s.rampA+s.rampB)*0.5)
        probes.append(s.rampA)
    }
    let remaining = 200-probes.count
    for i in 0..<remaining {
        let t = world.teleports[i*world.teleports.count/remaining]
        probes.append(P2(t.pos.x,t.pos.z))
    }
    let solids = world.solids
    var total = 0
    for q in probes {
        let ids = world.candidates(at:q)
        total += ids.count
        guard ids.allSatisfy({ solids.indices.contains($0) }),
              zip(ids,ids.dropFirst()).allSatisfy({ $0.0 < $0.1 }) else {
            verify(false,"Collision grid invalid or unordered IDs at "+String(describing:q))
            return
        }
        let full = solids.indices.filter { solids[$0].inBounds(q,margin:Player.radius) }
        for margin: Float in [Player.radius,0.12,0] {
            let expected = full.filter { solids[$0].inBounds(q,margin:margin) }
            let actual = ids.filter { solids[$0].inBounds(q,margin:margin) }
            if expected != actual {
                print("Expected",expected,"found",actual)
                verify(false,"Collision grid mismatch at "+String(describing:q)+" margin "+String(margin))
                return
            }
        }
    }
    print("Collision candidates per probe",Double(total)/Double(probes.count),"of",solids.count)
    verify(probes.count==200 && total < probes.count*solids.count,
           "Collision grid matches full scan in order at 200 positions and three margins")
}
checkCollisionGrid(world)
verify(world.prisms.filter { $0.mat == .shellMetal && $0.y0 == 52.6 && $0.y1 == 57.09 }.count == 4,
       "Tower four projecting roof supports")
let linkPanes = world.bridgeFaces.filter { f in
    (f.4 == .thermalGlass || f.4 == .darkGlass) && f.0.x < -102 && abs(f.1.z-407.22)<0.01
}
verify(linkPanes.count==5,"South link end panes and ribbons "+String(linkPanes.count))
let shadeEnds = world.bridgeFaces.filter { f in
    f.4 == .thermalGlass && abs(f.0.z-407.06)<0.01 && abs(f.1.x+103.31)<0.01
}
verify(shadeEnds.count==2 && shadeEnds.allSatisfy { f in
    abs(f.2.y-f.0.y-3.8)<0.01 && f.3.x > f.0.x
},"Both inclined South shade ends continue the reflective curtain wall")
let westYardBraces = world.beams.filter { $0.mat == .wallPanel && abs($0.p0.z-214.2)<0.01 && abs($0.p1.z-214.2)<0.01 && $0.p1.y > $0.p0.y }
verify(westYardBraces.count==20 && westYardBraces.allSatisfy { $0.p0.y>6 && $0.p1.y<u },"West apron truss clears 1F loading doors")
for x:Float in [30.4,75] {
    walk("West truss to loading door \(x)",from:V3(x,0,218),[(x,191)],expectY:0,area:"West 1",worldSpace:true,tolerance:0.12)
}
walk("West 4 stair recess clearance",from:V3(15,u,202.7),[(69,202.7)],expectY:u,area:"West 4F Truck Road",worldSpace:true,tolerance:0.12)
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
do {
    let studs = world.beams.filter { $0.mat == .galleryDecal }
    let leads = world.prisms.filter { $0.mat == .galleryGuide && $0.y0<d+0.08 }
    verify(leads.count==1 && Poly.contains(leads[0].pts,P2(tw(370,0),-3.16)),
           "East 2 orange line aligned on bridge approach")
    verify(studs.count==40 && studs.allSatisfy { abs($0.p0.y-d-0.788)<0.001 },
           "Galleria circular glass transfers on both sides of all twenty landings")
    let bands = world.prisms.filter { $0.mat == .galleryMarble && $0.y1 < d+0.075 }
    let inserts = world.prisms.filter { $0.mat == .galleryStripe }
    let diamonds = inserts.filter { abs($0.y1-d-0.073)<0.0005 }
    let markings = inserts.filter { abs($0.y1-d-0.078)<0.0005 }
    for (a,b):(Float,Float) in [(277,300),(306.5,345),(351.5,388),(394.5,433),(439.5,477.5)] {
        let l = tw(a,0)-1.53, r = tw(b,0)+1.53
        let squares = b <= 345
        let offsets:[Float] = squares ? [-1.313,-0.945,0.945,1.313] : [-1.07,1.07]
        let count = Int(((r-l)/(squares ? 0.60 : 0.68)).rounded())
        let run = markings.filter { $0.pts[0].x > l && $0.pts[0].x < r }
        for z in offsets {
            let row = run.filter { abs(($0.pts.reduce(P2.zero,+)/4).y+3.825-z)<0.002 }
            let area:Float = squares ? 0.008464 : 0.03024
            if squares {
                verify(row.allSatisfy { tile in
                    let p = tile.pts
                    return p.count == 4 && p.indices.allSatisfy { i in
                        abs(simd_distance(p[i],p[(i+1)%4])-0.092)<0.0002
                    }
                }, "Galleria 92 mm square edges at run "+String(a)+" offset "+String(z))
            }
            verify(row.count == count && row.allSatisfy { abs(Poly.area($0.pts)-area)<0.001 },
                   "Galleria inlays at run "+String(a)+" offset "+String(z))
        }
        if squares {
            let joints = world.prisms.filter { p in
                p.mat == .galleryMarble && abs(p.y1-d-0.078)<0.0005 && p.pts[0].x > l && p.pts[0].x < r
            }
            verify(joints.count == (count-1)/6,"Pale transverse joints on Galleria run "+String(a))
        }
    }
    for x:Float in [303.25,348.25,391.25,436.25,480.75] {
        let center = P2(tw(x,0),-3.825)
        verify(diamonds.contains { Poly.contains($0.pts,center) && abs(Poly.area($0.pts)-0.6962)<0.001 } &&
               bands.filter { abs($0.pts[0].x-center.x)<4 }.count==4,
               "Galleria diamond and four stone bands at \(x)")
        for dx:Float in [-0.85,0.85] {
            walk("Crossing inside handrail tips",from:V3(x+dx,d,-7.12),[(x+dx,-0.53)],expectY:d,area:"Galleria 2F",tolerance:0.1)
        }
    }
    for (a,b):(Float,Float) in [(277,300),(306.5,345),(351.5,388),(394.5,433),(439.5,477.5)] {
        for z:Float in [-1.4,-6.25] {
            let start = z > -4 ? a : b, dir:Float = z > -4 ? 1 : -1
            walk("Galleria board across plate",from:V3(start-dir*2.32,d,z),[(start+dir*1.4,z)],expectY:d,area:"Galleria 2F",tolerance:0.12)
        }
    }
    if let index = world.teleports.firstIndex(where:{$0.name=="East 2 Moving Walks"}) {
        print("East 2 walks startArea",index+1)
        walk("Crossing view to East 2",from:world.teleports[index].pos,[(tw(376,0),-3.825)],expectY:d,area:"Galleria 2F",worldSpace:true)
    }
}
for (i,axis) in (EastGalleriaGrid.south+EastGalleriaGrid.north).enumerated() {
    let x = (axis.0+axis.1)/2
    walk("East \(i+1) inlaid aisle to lobby",from:V3(x,0,-3.75),[(x,i<3 ? 10 : -17)],expectY:0,area:"East Galleria")
}
for (i,axis) in (EastGalleriaGrid.south+EastGalleriaGrid.north).enumerated() {
    let cx = (axis.0+axis.1)/2
    let lip:Float = i<3 ? 8.6 : -15.7
    let side:Float = i<3 ? 1 : -1
    for hand:Float in [-1,1] {
        let x = cx+hand*7.3
        let name = "East \(i+1) balcony \(hand)"
        walk(name+" approach",from:V3(x,d,lip+side*4.1),[(x,lip+side*0.86)],expectY:d,area:"Galleria",tolerance:0.08)
        var forward = MoveInput()
        forward.forward = 1
        for _ in 0..<90 { rider.step(forward,dt:1.0/60,world:world) }
        let gap = (rider.pos.z-lip)*side
        verify(gap > -0.15 && gap < 0.45 && abs(rider.pos.y-d)<0.01,name+" pane stops movement")
        let px = tw(x,lip)
        verify(!world.galleryScreens.contains { abs($0.0.x-px)<2 && abs($0.0.y-lip)<0.2 },
               name+" glass clear of railing brackets")
    }
}
let aprons = world.prisms.filter { $0.mat == .galleryLanding }
verify(aprons.count == 20 && aprons.allSatisfy { $0.y1 > d+0.075 }, "Galleria landing plates above crosswalk inlays")
do {
    let rims = world.prisms.filter { $0.mat == .bridgeMetal && abs($0.y1-d-0.079)<0.0001 && abs($0.y0-d-0.075)<0.0001 }
    let ends = rims.filter { part in
        let zs = part.pts.map { $0.y }
        return abs(zs.max()!-zs.min()!-1.954)<0.001
    }
    verify(ends.count == 20 && aprons.allSatisfy { plate in
        let x = plate.pts.map { $0.x }.reduce(0,+)/4
        let z = plate.pts.map { $0.y }.reduce(0,+)/4
        return ends.filter { end in
            let center = end.pts.reduce(P2.zero,+)/4
            return abs(abs(center.x-x)-1.381)<0.002 && abs(center.y-z)<0.001
        }.count == 1
    },"Each moving walk entrance has a centred metal rim beyond the stone reveal")
}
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
do {
    let windows = world.prisms.filter { $0.mat == .galleryWindow }
    let returns = world.prisms.filter { p in
        p.mat == .glass && abs(p.y0-19.92)<0.002 && abs(p.y1-20)<0.002
    }
    for point in [P2(248,-8),P2(256,-23),P2(268,-26)] {
        let sample = P2(tw(point.x,point.y),point.y)
        verify(returns.contains { Poly.contains($0.pts,sample) },
               "Galleria roof covers bridge landing at \(point)")
    }
    verify(!returns.contains { Poly.contains($0.pts,P2(tw(251,-23),-23)) },
           "Galleria roof return stops at the angled bridge wall")
    verify(windows.count==2 && windows.allSatisfy { abs($0.y0-10.51)<0.01 && abs($0.y1-19.96)<0.01 },
           "Galleria clerestories above both shop rows")
    for z:Float in [8.2,-15.3] {
        let first:Float = z>0 ? 249.5 : 273
        let last:Float = z>0 ? 508 : 518.5
        let ducts = world.beams.filter { $0.mat == .galleryDuct && abs($0.p0.z-z)<1 }
        verify(ducts.count>110 && abs(ducts[0].p0.x-tw(first,0))<0.003 &&
               abs(ducts[ducts.count-1].p1.x-tw(last,0))<0.003 &&
               zip(ducts,ducts.dropFirst()).allSatisfy { simd_distance($0.p1,$1.p0)<0.002 },
               "Galleria continuous duct run at \(z)")
        let posts = world.beams.filter { $0.mat == .portalRod && abs($0.p0.z-z)<1.2 &&
            abs($0.p0.y-10.66)<0.002 && abs($0.p1.y-11.79)<0.002 }
        verify(posts.count==ducts.count+1 && zip(posts,ducts).allSatisfy { abs($0.p0.x-$1.p0.x)<0.002 },
               "Galleria maintenance rail posts follow duct bands at \(z)")
        let braces = world.beams.filter { $0.mat == .portalRod && abs($0.p0.z-z)<0.002 &&
            abs($0.width-0.354)<0.001 && abs($0.p0.y-10.63)<0.002 }
        verify(braces.count>=52 && braces.count.isMultiple(of:2) && stride(from:0,to:braces.count,by:2).allSatisfy {
            simd_distance(braces[$0].p1,braces[$0+1].p1)<0.002 &&
            abs(braces[$0+1].p0.x-braces[$0].p0.x-8.78*1.0516)<0.002
        },"Galleria paired tubular braces share heads at \(z)")
        let supports = world.beams.filter { b in
            b.mat == .portalRod && abs(b.p0.z-z)<0.002 && abs(b.width-0.205)<0.001
        }
        let bearing:Float = 26 - 6 * abs(z+3.8)/17.2 - 0.64
        verify(supports.count == (z>0 ? 31 : 29) && supports.allSatisfy { b in
            abs(b.p0.y-17.46)<0.002 && abs(b.p1.y-bearing)<0.002 &&
            abs(b.p0.x-b.p1.x)<0.002 && abs(b.p1.z-z)<0.002
        },"Galleria posts rise from column tops to the pitched lower flange at \(z)")
        let saddles = world.prisms.filter { p in
            p.mat == .gallerySteel && abs(p.y1-18.72)<0.002 && abs(p.pts[0].y-z)<0.22
        }
        verify(saddles.count == 6 && saddles.allSatisfy { p in
            supports.contains { Poly.contains(p.pts,P2($0.p0.x,z)) }
        },"Galleria transfer saddles under the six lattice girders at \(z)")
        verify(braces.allSatisfy { abs($0.p1.y-16.96)<0.002 },
               "Galleria diagonal heads terminate inside the lowered fascia at \(z)")
    }
    let chords = world.beams.filter { $0.mat == .portalRod && abs($0.width-0.176)<0.001 &&
        abs($0.p0.z+21)<0.002 && abs($0.p1.z-13.4)<0.002 }
    verify(chords.count==24 && chords.allSatisfy {
        max($0.p0.y,$0.p1.y)+$0.width/2 < 20
    },"Six Galleria girders with four full-width chords each below both eaves")
    // These stations flank the crossing between the East 4 and East 2
    // markers. Apply the East scale only to the axis, not the section.
    for axis:Float in [344.93992,354.17297] {
        for offset:Float in [-0.62,0.62] {
            let x = axis+offset
            let pair = chords.filter { abs($0.p0.x-x)<0.002 && abs($0.p1.x-x)<0.002 }
            let web = world.beams.filter { $0.mat == .portalRod && abs($0.width-0.128)<0.001 &&
                abs($0.p0.x-x)<0.002 && abs($0.p1.x-x)<0.002 }
            func seated(_ p:V3) -> Bool {
                pair.contains { abs($0.p0.y-p.y)<0.002 && abs($0.p1.y-p.y)<0.002 }
            }
            verify(pair.count==2 && web.count==24 &&
                   web.allSatisfy { seated($0.p0) && seated($0.p1) } &&
                   zip(web,web.dropFirst()).allSatisfy { simd_distance($0.p1,$1.p0)<0.002 },
                   "Galleria crossing lattice seated and continuous at x=\(x)")
        }
    }
    verify(hangers.allSatisfy { rod in
        world.prisms.contains { p in
            p.mat == .steel && abs(p.y0-18.72)<0.002 && p.y1>=rod.p1.y &&
            Poly.contains(p.pts,P2(rod.p1.x,rod.p1.z)) && Poly.area(p.pts)>0.18
        }
    },"Galleria guide supported on transverse bars")
}
do {
    let webs = world.beams.filter { $0.mat == .galleryWeb }
    let lamps = world.beams.filter { $0.mat == .galleryPendant }
    verify(lamps.count == 128 && webs.allSatisfy { web in
        let bracket = web.p1+(web.p0-web.p1)*0.288-V3(0,0.025,0)
        return lamps.filter { simd_distance($0.p0,bracket)<0.002 &&
            simd_distance($0.p1,bracket-V3(0,0.83,0))<0.002 }.count == 1
    },"Two pendant rows fastened to all 64 Galleria rafter pairs")
    let ties = world.beams.filter { $0.mat == .portalRod && $0.p0.x>240 &&
        $0.p0.y>23 && abs($0.width-0.048)<0.0001 }
    verify(ties.count==256 && ties.allSatisfy { tie in
        (0...20).allSatisfy { i in
            let point = tie.p0+(tie.p1-tie.p0)*(Float(i)/20)
            let roof = 26-6*abs(point.z+3.8)/17.2
            return roof-point.y-tie.width/2 > 0.47+0.265+0.08
        }
    },"Galleria roof ties clear the deepest fabric sag by at least 80 mm")
    let glazingBars = world.beams.filter { $0.mat == .gallerySteel && abs($0.width-0.053)<0.001 }
    verify(glazingBars.count==256 && glazingBars.allSatisfy { bar in
        abs(bar.p0.y-19.918)<0.001 && abs(bar.p1.y-25.918)<0.001 &&
        abs(bar.p1.z+3.8)<0.002 && abs(bar.p0.x-bar.p1.x)<0.002
    },"Galleria glass subdivisions follow both pitches above the shades")
    let stations = Set(webs.map { $0.p0.x })
    verify(stations.count == 64 && webs.count == 128 && webs.allSatisfy { b in
        abs(b.p0.x-b.p1.x)<0.002 && abs(abs(b.p0.z+3.8)-17.2)<0.002 &&
        abs(b.p1.z+3.8)<0.002 && abs(b.p1.y-b.p0.y-6)<0.002
    },"Galleria perforated rafters reach both eaves from the ridge")
}
let eastShades = world.gables.filter { $0.mat == .galleriaShade }
verify(!eastShades.isEmpty && eastShades.allSatisfy { $0.x0 > tw(273,0) && $0.x1 < tw(518.5,0) }, "Galleria entrance and Le Parc clear glazing")
verify(zip(eastShades,eastShades.dropFirst()).allSatisfy { abs($0.x1-$1.x0)<0.01 }, "Continuous Galleria shade bays")
do {
    var minGap:Float = .infinity, maxHem:Float = 0, deepest:Float = 0
    for g in eastShades {
        let mesh = MeshBuilder()
        mesh.shades(g,panels:g.shadePanels)
        let src = mesh.geometry().sources(for:.vertex)[0]
        let half = (g.z1-g.z0)/2
        src.data.withUnsafeBytes { bytes in
            for i in 0..<src.vectorCount {
                let offset = src.dataOffset+i*src.dataStride
                func read(_ j:Int)->Float { bytes.loadUnaligned(fromByteOffset:offset+j*4,as:Float.self) }
                let v = 1-abs(read(2)-(g.z0+half))/half
                let gap = abs(v*5-round(v*5))*half/5
                minGap = min(minGap,gap)
                if gap<0.25 { maxHem = max(maxHem,gap) }
                deepest = max(deepest,g.eave+(g.ridge-g.eave)*v-read(1))
            }
        }
    }
    verify(minGap>0.081 && minGap<0.083 && maxHem>0.14 && maxHem<0.164,
           "Galleria hems curve clear of the 136 mm rails")
    verify(deepest>0.259 && deepest<0.266,"Galleria fabric sag stays above roof ties")
}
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
        let y:Float = east ? 7.42 : upper ? 20.88 : 7.95
        let target = V3(face.pos.x+sin(face.yaw)*0.032,y,face.pos.z+cos(face.yaw)*0.032)
        let matches = inserts.filter { simd_distance($0.pos,target)<0.001 && abs($0.yaw-face.yaw)<0.001 }
        verify(face.width == 2.4 && matches.count == 1 && matches[0].width == 1.84 &&
               matches[0].height == (upper ? 0.64 : 1.84),"Media aperture "+face.text+" yaw "+String(face.yaw))
        if upper && !east {
            let rear = face.text.hasSuffix("4")
            let behind = rear ? face.pos.z>138 : face.pos.x>40
            let half = (face.height ?? 0)*0.5
            verify(behind && half>1.5 && face.pos.y-half>u+Player.height && face.pos.y+half<23.81 && abs(face.pos.y+half-23.36)<0.01,
                   "Gallery marker clear below soffit and behind V supports "+face.text)
        }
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
if let i = world.teleports.firstIndex(where:{$0.name == "West Atrium Exit"}) {
    print("Atrium exit startArea",i+1)
    for x:Float in [5.94,10] {
        walk("Atrium exit through vestibule at x=\(x)",from:world.teleports[i].pos,
             [(8,80),(x,76),(x,68.2)],expectY:0,area:"West Vestibule",worldSpace:true)
    }
} else { verify(false,"West Atrium Exit destination") }
if let i = world.teleports.firstIndex(where:{$0.name == "West Gallery Approach"}) {
    print("West gallery approach startArea",i+1)
    walk("West gallery to drink bank",from:world.teleports[i].pos,
         [(0,89),(8,89),(8,79),(17,79),(17,72.5)],expectY:0,area:"Atrium",worldSpace:true,tolerance:0.14)
    walk("West gallery bank to services",from:nil,[(24.15,72.5),(24.15,69)],expectY:0,area:"West Service Corridor",worldSpace:true,tolerance:0.12)
    walk("West drink bank blocks approach",from:V3(17,0,73),[(17,70.6)],barrier:true,expectY:0,area:"Atrium",worldSpace:true,tolerance:0.12)
} else { verify(false,"West Gallery Approach destination") }
let galleryMenus = world.signs.filter { $0.text == "Atrium arrival directory" }
verify(galleryMenus.count==3 && galleryMenus.contains { $0.yaw < -0.7 } && galleryMenus.contains { $0.yaw > 0.7 },
       "Three arrival directories facing the central and diagonal approaches")
verify(world.shelfInserts.filter { $0.yaw == 0 && abs($0.center.z-71.184)<0.002 }.count == 5,
       "Five illuminated shelves facing West Atrium")
let westWraps = world.signs.filter { $0.text == "Atrium column West" }
verify(westWraps.map { $0.pos.x }.sorted() == [5.5,10.5] && westWraps.allSatisfy { abs($0.pos.z-85.3)<0.01 },
       "West wraps aligned with the two arrival columns")
verify(world.signs.contains { $0.text == "Atrium arrival directory" && $0.pos.y>3.8 },
       "Arrival board above the exit route")
verify(world.westStairPanels.count == 10, "West stair walls each have two faces and three exposed returns")
for side:Float in [-1,1] {
    let face = world.westStairPanels.first { pane in
        let (a,b,c,d) = pane
        return (a.x-8)*side > 0 && [a,b,c,d].allSatisfy { abs($0.z-137.90)<0.001 }
    }
    if let (a,b,c,d) = face {
        let points = side > 0 ? [a,b,c,d] : [d,c,b,a]
        let rake = points[2]-points[1], end = points[3]-points[2]
        verify(simd_cross(b-a,c-a).z < 0 && abs(simd_dot(rake,end)) < 0.001 &&
               points[2].y > 4.7 && points[3].y == 0, "West stair angled panel and square end \(side)")
    } else { verify(false,"West stair front panel \(side)") }
}
let rearJets = world.airOutlets.filter { abs($0.center.y-9.48)<0.001 && abs($0.center.z-140.61)<0.001 }
verify(rearJets.count == 34 && (-8...8).allSatisfy { bay in
    let x = Float(bay)*4+8
    return rearJets.filter { abs(abs($0.center.x-x)-0.67)<0.001 && $0.facing.y == -1 }.count == 2
}, "West rear gallery has two jets in each ceiling bay")
let rearTies = world.beams.filter { $0.mat == .pierFrame && $0.width==0.038 && $0.p0.z==138.47 }
verify(rearTies.count==10 && rearTies.allSatisfy {
    let offset = abs($0.p1.x-8)
    return offset>18.15 && offset<26.75 && $0.p0.y>WestPassage.head && $0.p1.y>4.8
}, "West entry tie plates finish at the projecting balcony")
let rearSeams = world.prisms.filter { $0.mat == .steel && $0.y0==12.412 && $0.y1==12.43 }
verify(rearSeams.count==34 && rearSeams.allSatisfy { seam in
    seam.pts.allSatisfy { abs($0.x-4*round($0.x/4))>1.25 }
}, "West rear soffit paired seams clear of downlights")
let rearRegisters = world.airOutlets.filter { abs($0.center.y-13.77)<0.001 && abs($0.center.z-127.605)<0.01 && $0.facing.y < -0.99 }
verify(rearRegisters.count == 7 && rearRegisters.filter { $0.radius > 0.4 }.count == 4,
       "West upper gallery has four broad grilles and three small jets")
for rear in [true,false] {
    let upperJets = world.airOutlets.filter { jet in
        abs(jet.center.y-23.36)<0.001 && (rear ? jet.facing.y : jet.facing.x) < -0.99
    }
    verify(upperJets.count==36 && upperJets.allSatisfy { jet in
        let offset = rear ? jet.center.x-8 : jet.center.z-107.3
        return abs(offset)>2.2 && abs(jet.radius-0.175)<0.001
    },"West high gallery outlets clear the folded sign rear="+String(rear))
}
let highGallery = world.prisms.filter { $0.mat == .ceiling && abs($0.y0-23.81)<0.001 }
for q in [P2(8,136),P2(36,107.3)] {
    verify(highGallery.contains { Poly.contains($0.pts,q) } && !world.prisms.contains {
        $0.mat == .ceiling && abs($0.y0-20.41)<0.001 && Poly.contains($0.pts,q)
    },"West gallery clear to upper ceiling "+String(describing:q))
}
let lowerJoints = world.atriumJoints.filter { $0.y == 23 }
let rearTieNodes = world.westGalleryNodes.filter { abs($0.z-128.85)<0.01 }
let rearWeb = world.beams.filter { beam in
    beam.mat == .portalRod && abs(beam.p0.y-20.17)<0.01 && beam.p1.y == 23 &&
    abs(beam.p0.z-128.85)<0.01 && abs(beam.p1.z-128.85)<0.01
}
verify(rearTieNodes.count == 10 && rearWeb.count == 18 &&
       rearWeb.allSatisfy { beam in rearTieNodes.contains { simd_distance($0,beam.p0)<0.001 } },
       "Nine triangular bays span the three rear West gallery supports")
do {
    let corner = V3(-14,20.17,128.85)
    let joints = world.westGalleryNodes
    let rods = world.beams.filter { $0.mat == .portalRod && $0.p0.x < -11 && $0.p0.y >= 15 }
    func linked(_ a:V3,_ b:V3) -> Bool {
        rods.contains { simd_distance($0.p0,a)<0.001 && simd_distance($0.p1,b)<0.001 }
    }
    let side = joints.filter { abs($0.x+14.3)<0.001 && abs($0.y-20.32)<0.001 }
    verify(joints.count==25 && Set(joints).count==25 && side.count==9 &&
           rearTieNodes.contains { simd_distance($0,corner)<0.001 },
           "West terrace and rear trusses share one corner ball")
    // 245 mm radius balls clear the inner edges of the glazing caps.
    verify(side.allSatisfy { $0.x-0.245 > -14.635 && $0.z+0.245 < 129 },
           "West terrace joints clear the curtain wall and rear fascia")
    let pitch:Float = 44/9
    var previous = corner
    for j in 1...9 {
        let z = 129.3-Float(j)*pitch
        let node = V3(-14.3,20.32,z)
        let peak = V3(-14.3,23,z+pitch/2)
        let seat = V3(j == 5 ? -14 : -13.55,23,peak.z)
        verify(side.contains { simd_distance($0,node)<0.001 } && linked(previous,node) &&
               linked(previous,peak) && linked(node,peak) && linked(peak,seat),
               "West terrace tie, web and roof seat in bay "+String(j))
        previous = node
    }
    let braces = rods.filter { abs($0.p1.x+11.75)<0.001 && abs($0.p1.y-20.2)<0.001 }
    verify(braces.count==3 && braces.allSatisfy { beam in
        beam.p0.y-beam.width/2 >= u+2.2 && joints.contains { simd_distance($0,beam.p1)<0.001 }
    },"West terrace inward braces leave 2.2 m above the narrow gallery walk")
}
let upperJoints = world.atriumJoints.filter { $0.y == 25.6 }
verify(Set(world.atriumJoints).count == 289 && lowerJoints.count == 145 && upperJoints.count == 144,
       "Atrium roof has two interleaved grids of distinct connectors")
let pressureCaps = world.prisms.filter {
    $0.mat == .shellMetal && abs($0.y0-25.89)<0.001 &&
    (abs($0.y1-25.985)<0.001 || abs($0.y1-25.971)<0.001)
}
let roofCrossCaps = pressureCaps.filter { $0.y1>25.98 }
let roofLongCaps = pressureCaps.filter { $0.y1<25.98 }
verify(roofCrossCaps.count==16 && roofLongCaps.count==48 &&
       world.prisms.filter { $0.mat == .westSkylight && $0.pts.allSatisfy { (85...130).contains($0.y) } }.count==1,
       "West Atrium rectangular skylight panels in three strips per girder bay")
func roofIntercepts(_ strips:[PrismItem],_ sign:Float) -> [Float] {
    strips.map { p in
        let mid = (p.pts[0]+p.pts[2])/2-P2(8,107.3)
        return mid.x-sign*mid.y
    }.sorted()
}
for (bars,direction) in [(roofCrossCaps,Float(-1)),(roofLongCaps,Float(1))] {
    let offsets = roofIntercepts(bars,direction)
    let spacing = 88/Float(bars.count)
    var aligned = true
    for (i,d) in offsets.enumerated() {
        let expected:Float = (Float(i)+0.5)*spacing-44
        if abs(d-expected)>0.001 { aligned = false }
    }
    for bar in bars {
        let axis:P2 = bar.pts[2]-bar.pts[1]
        if abs(axis.x-direction*axis.y)>0.001 { aligned = false }
        for p in bar.pts {
            if abs(p.x-8)>22.001 || abs(p.y-107.3)>22.001 { aligned = false }
        }
    }
    verify(aligned,"West glazing bars follow the diagonal trusses within the roof perimeter "+String(direction))
    verify(upperJoints.allSatisfy { joint in
        let d = joint.x-8-direction*(joint.z-107.3)
        return offsets.contains { abs($0-d)<0.001 }
    },"West roof caps meet above every upper joint "+String(direction))
}
let atriumLights = world.prisms.filter { p in
    p.mat == .light && abs(p.y0-22.87)<0.001 && p.pts.allSatisfy { $0.x > -14 && $0.x < 30 && $0.y > 85 && $0.y < 130 }
}
verify(atriumLights.count == 256,"Atrium roof has paired fixtures on all 128 lower diagonal spans")
let atriumDecks = world.beams.filter { $0.mat == .atriumGrate && abs($0.p0.y-23.28)<0.001 }
verify(atriumDecks.count==128 && atriumDecks.allSatisfy { beam in
    abs(beam.width-0.79)<0.001 && lowerJoints.contains(beam.p0-V3(0,0.28,0)) &&
    lowerJoints.contains(beam.p1-V3(0,0.28,0))
},"West Atrium service decks follow lower nodes")
let fixturePoints = atriumLights.map { ($0.pts[0]+$0.pts[2])/2 }
verify(atriumDecks.allSatisfy { deck in
    let mid = (deck.p0+deck.p1)/2
    return fixturePoints.filter { abs(simd_distance($0,P2(mid.x,mid.z))-0.66)<0.001 }.count == 2
},"West roof projects a pair of lights beyond each grating")
let jointSleeves = world.beams.filter {
    $0.mat == .portalRod && $0.p0.y>=22.99 && $0.p1.y<=25.61 &&
    abs(simd_distance($0.p0,$0.p1)-0.15)<0.001 && (abs($0.width-0.213)<0.001 || abs($0.width-0.168)<0.001)
}
verify(jointSleeves.count == 2*(16*16*2+17*16*2),"West roof sleeves at both ends of diagonal and sloping members")
let atriumGirders = world.beams.filter { $0.mat == .truss && abs($0.p0.y-25.21)<0.001 && $0.width==0.36 }
verify(atriumGirders.count==128 && atriumGirders.allSatisfy {
    $0.p0.x<$0.p1.x && $0.p0.z>$0.p1.z && $0.p0.y+$0.height<25.75
},"West Atrium upper girders cross beneath glazing bars")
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
for x:Float in [-12.34,-8.21] {
    let web = world.beams.filter { b in
        b.mat == .portalRod && abs(b.p0.x-x)<0.001 && abs(b.p1.x-x)<0.001 &&
        (abs(b.width-0.137)<0.001 || abs(b.width-0.106)<0.001) &&
        b.p0.z>100.30 && b.p1.z<127.71
    }.sorted { $0.p0.z < $1.p0.z }
    // Inclined braces repeat in one direction, joined through uprights.
    // The last brace and the landing meet at the bottom of the comb post.
    let posts = world.beams.filter { b in
        b.mat == .portalRod && abs(b.width-0.144)<0.001 && abs(b.p0.x-x)<0.001 &&
        abs(b.p1.x-x)<0.001 && b.p0.z>101.04 && b.p1.z<125.46
    }.sorted { $0.p0.z < $1.p0.z }
    let joined = web.count==21 && posts.count==16 && (0..<15).allSatisfy { i in
        simd_distance(web[i].p0,posts[i].p1)<0.001 &&
        simd_distance(web[i].p1,posts[i+1].p0)<0.001
    } && (14..<20).allSatisfy { i in
        simd_distance(web[i].p1,web[i+1].p0)<0.001
    }
    verify(joined && abs(web[0].p0.z-101.05)<0.001 &&
           abs(web[14].p1.z-125.45)<0.001 && abs(web[20].p1.z-127.7)<0.001,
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
for group in 0..<4 {
    let start = 84+Float(group)*11.25
    for offset:Float in [3.30,7.10] {
        let z = start+offset
        verify(abs(world.ground(P2(-15.82,z),y:u)-u-0.478)<0.005,"Terrace window seat surface "+String(z))
    }
    let gap = start+9.38
    walk("West terrace bench gap "+String(group),from:V3(-17.5,u,gap),[(-15.45,gap)],expectY:u,area:"Rooftop",worldSpace:true,tolerance:0.08)
}
walk("West window bench aisle",from:V3(-16.88,u,85),[(-16.88,127),(-16.88,85)],expectY:u,area:"Rooftop",worldSpace:true,tolerance:0.1)
walk("Atrium eaves fixed return glass",from:V3(8,u,80),[(8,86)],barrier:true,expectY:u,area:"Rooftop",worldSpace:true)
let discs = world.prisms.filter { $0.pts.count == 40 && abs($0.y0-u-8.68)<0.001 }
verify(discs.count == 4 && world.roofLantern.count == 4 && Set(world.roofLantern.map { $0.2 }).count == 1,
       "Four perimeter discs and a four-sided central roof lantern")
if let stop = world.teleports.firstIndex(where:{$0.name=="Rooftop Pavilion"}) {
    print("Pavilion startArea",stop+1)
    walk("Pavilion approach from show floor",from:world.teleports[stop].pos,[(-43,111.46),(-39.64,111.46)],expectY:u,area:"Rooftop",worldSpace:true,tolerance:0.08)
}
for side:Float in [-1,1] {
    let name = side<0 ? "Rooftop Women's Restroom" : "Rooftop Men's Restroom"
    let turn = 111.46+side*1.08, aisle = 111.46+side*0.78, stall = 111.46+side*0.54
    walk(name+" screened turn",from:V3(-43,u,111.46),[(-39.64,111.46),(-39.64,turn),(-38.59,turn),(-38.59,aisle),(-37.65,aisle)],expectY:u,area:name,worldSpace:true,tolerance:0.06)
    walk(name+" vanity",from:nil,[(-37.65,111.46+side*1.8)],barrier:true,expectY:u,area:name,worldSpace:true,tolerance:0.08)
    walk(name+" open stall",from:V3(-37.65,u,aisle),[(-36.1,aisle),(-36.1,stall),(-34.93,stall)],expectY:u,area:name,worldSpace:true,tolerance:0.05)
    walk(name+" return",from:nil,[(-36.1,stall),(-36.1,aisle),(-38.59,aisle),(-38.59,turn),(-39.64,turn),(-39.64,111.46),(-43,111.46)],expectY:u,area:"Rooftop Exhibition Area",worldSpace:true,tolerance:0.06)
    walk(name+" divider",from:V3(-37.65,u,aisle),[(-37.65,111.46-side)],barrier:true,expectY:u,area:name,worldSpace:true,tolerance:0.07)
}
walk("Pavilion entrance screen",from:V3(-43,u,111.46),[(-37,111.46)],barrier:true,expectY:u,area:"Rooftop",worldSpace:true,tolerance:0.08)
walk("Pavilion circuit from W1",from:V3(-36.35,u,104),[(-42,104),(-42,114),(-32,114),(-32,104),(-36.35,104)],expectY:u,area:"Rooftop",worldSpace:true,tolerance:0.08)
for (men,expected) in [(false,2),(true,1)] {
    let pieces = world.prisms.filter { p in
        p.mat == .ivory && p.pts.count == 20 && p.pts.allSatisfy {
            $0.x > -39 && $0.x < -33.84 && $0.y > 109.54 && $0.y < 113.38 && ($0.y > 111.46) == men
        }
    }
    func count(_ h:Float) -> Int { pieces.filter { abs($0.y1-u-h)<0.001 }.count }
    verify(count(0.478)==expected && count(0.51)==(men ? 2 : 0) && count(0.893)==2,
           men ? "Pavilion men's fixture schedule" : "Pavilion women's fixture schedule")
}
verify(!world.solids.contains { s in
    s.y0<u+2.72 && s.y1>u+0.52 && s.lo.x < -39.18 && s.hi.x > -40.1 && s.lo.y < 113.3 && s.hi.y > 109.62
},"Pavilion frame clears both screened turns")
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
for bay in world.westBays {
    let crown = bay.skin(0,0), ridge = bay.skin(0.5,0.5)
    let sides = [bay.skin(1,0),bay.skin(-1,0),bay.skin(0,1),bay.skin(0,-1)]
    verify(sides.allSatisfy { abs($0.y-35.85)<0.01 } && abs(crown.y-37.9)<0.01 &&
           ridge.y>bay.skin(0.6,0.4).y && ridge.y>bay.skin(0.4,0.6).y,
           "West four-way roof ridge at \(bay.x), \(bay.z)")
}
for a in world.westBays {
    for b in world.westBays where abs(a.z-b.z)<0.01 && b.x>a.x && b.x-a.x<45 {
        let gap = b.skin(-1,1).x-a.skin(1,-1).x
        verify(abs(gap-1.1)<0.01,"West 4 separate roof tips at \(a.x)")
    }
}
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
// The directions viewpoint shares the prefix with numbered hall entrances.
let southHallStops = world.teleports.filter { dest in
    dest.name.hasPrefix("South Hall ") && Int(dest.name.dropFirst("South Hall ".count)) != nil
}
for (i, dest) in southHallStops.enumerated() {
    var visitor = Player()
    visitor.apply(dest)
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<120 { visitor.step(input, dt: 1.0 / 60, world: world) }
    verify(simd_distance(dest.pos, visitor.pos) > 3 && world.area(at: visitor.pos)?.name == "South \(i + 1)",
           "Go menu arrival and walk inside South \(i + 1)")
}
verify(southHallStops.count == 4, "All South arrivals available")
// Inspect the rendered stone and grip strips separately from the
// continuous collision ramp. Exercise both directions of plan tracing.
func checkStairFaces(_ name:String,_ foot:P2,_ head:P2) {
    let axis = simd_normalize(head-foot)
    let pitch = simd_distance(foot,head)/35
    let stone = world.prisms.filter { $0.mat == .stair }
    let trims = world.prisms.filter { $0.mat == .dark && $0.y0 >= 0 && $0.y1 < d+0.01 }
    var levels = 0, edges = 0
    for i in 0..<35 {
        let front = foot+axis*(pitch*(Float(i)+0.5))
        let top = Float(i+1)*d/35
        if stone.contains(where:{ abs($0.y1-top)<0.001 && Poly.contains($0.pts,front+axis*0.085) }) { levels += 1 }
        if trims.contains(where:{ abs($0.y1-top-0.004)<0.001 && $0.y0>top-0.04 &&
            Poly.contains($0.pts,front+axis*0.025) && !Poly.contains($0.pts,front+axis*0.065) }) { edges += 1 }
    }
    verify(levels==35,name+" uniform rises to landing")
    verify(edges==35,name+" narrow nosings leave riser faces visible")
}
checkStairFaces("South 1",P2(-86.45,293.3),P2(-86.45,303.5))
checkStairFaces("South 2",P2(-86.45,363.9),P2(-86.45,374.1))
let streetFoot = streetXY(18.6,7.5), streetHead = streetXY(7,7.5)
checkStairFaces("Restaurant Street",P2(streetFoot.0,streetFoot.1),P2(streetHead.0,streetHead.1))
if let i = world.teleports.firstIndex(where:{$0.name=="South 1 Stair Approach"}) {
    print("South stair approach startArea",i+1)
    walk("South stair approach to balcony",from:world.teleports[i].pos,[(-86.45,292.5),(-86.45,305)],expectY:d,area:"South Hall 2F Rooms",worldSpace:true,tolerance:0.1)
}
for t:Float in [0,70.6] {
    let stair = world.solids.filter {
        $0.isRamp && $0.conveyor==0 && abs($0.rampA.x+86.45)<0.01 && abs($0.rampA.y-293.3-t)<0.01
    }
    verify(stair.count==1 && abs(stair[0].hi.x-stair[0].lo.x-3)<0.01 &&
           abs(stair[0].rampB.y-303.5-t)<0.01,"South stair width and staggered landing at "+String(t))
    for x:Float in [-87.42,-85.48] {
        walk("South stair edge ascent",from:V3(x,0,292+t),[(x,305+t)],expectY:d,area:"South Hall 2F Rooms",worldSpace:true,tolerance:0.08)
        walk("South stair edge descent",from:nil,[(x,292+t)],expectY:0,area:t==0 ? "South 1" : "South 2",worldSpace:true,tolerance:0.08)
    }
    walk("South balcony up \(t)",from:V3(-81,0,292+t),[(-81,307+t)],expectY:d,area:"South Hall 2F Rooms",worldSpace:true)
    walk("South balcony down \(t)",from:V3(-84,d,307+t),[(-84,292+t)],expectY:0,area:t==0 ? "South 1" : "South 2",worldSpace:true)
}
if let stop = world.teleports.firstIndex(where:{$0.name=="South 1 Balcony Approach"}) {
    print("South balcony startArea",stop+1)
    walk("South 1 viewpoint to balcony",from:world.teleports[stop].pos,
         [(-70,292),(-81,292),(-81,307)],expectY:d,area:"South Hall 2F Rooms",worldSpace:true)
} else { verify(false,"South balcony destination") }
for t:Float in [0,70.6] {
    let panels = world.prisms.filter { p in
        [.ceiling,.southFascia,.wallPanel,.hallBase].contains(p.mat) &&
        p.y1>3 && p.y0<d+2.2 && p.pts.contains { $0.y>293+t } && p.pts.contains { $0.y<316+t }
    }
    for x:Float in [-84.4,-84,-83.6,-81.4,-81,-80.6] {
        let clear = (0...18).allSatisfy { i in
            let z = 295+t+Float(i)*0.5
            let y = (z-294.4-t)*d/10.4
            return !panels.contains { $0.y1>y+0.10 && $0.y0<y+2.15 && Poly.contains($0.pts,P2(x,z)) }
        }
        verify(clear,"South escalator clear of ceiling and wall finishes \(x), offset \(t)")
    }
    let clearView = !panels.contains { p in
        p.y0<d+Player.eye && p.y1>d+Player.eye && Poly.contains(p.pts,P2(-79.85,310+t))
    }
    verify(clearView,"South balcony sightline at \(310+t)")
}
for number in 1...4 {
    let signs = world.signs.filter { $0.text=="南 \(number)" }
    verify(signs.count==2 && signs.allSatisfy { sign in
        let back = P2(sign.pos.x-sin(sign.yaw)*0.17,sign.pos.z)
        return world.prisms.contains { p in
            p.mat == .southFluting && p.y0 < sign.pos.y-2 && p.y1 > sign.pos.y+2 && Poly.contains(p.pts,back)
        }
    },"South \(number) paired signs on full-height ribbed panels")
}
for n in 1...2 {
    let hall = "South \(n)", name = hall+" Lift"
    let z:Float = n==1 ? 305.48 : 376.08
    if let stop = world.teleports.firstIndex(where:{$0.name==name}) { print(name,"startArea",stop+1) }
    walk(name+" lobby",from:V3(-76,0,z),[(-83.65,z)],expectY:0,area:hall,worldSpace:true,tolerance:0.09)
    walk(name+" up",from:nil,[(-89.95,z)],wait:2.6,expectY:d,area:name,worldSpace:true,tolerance:0.09)
    walk(name+" balcony",from:nil,[(-84,z),(-84,z+2),(-79.46,z+2)],expectY:d,area:"South Hall 2F Rooms",worldSpace:true,tolerance:0.09)
    walk(name+" to concourse",from:nil,[(-80,z+4.52),(-94,z+4.52)],expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.1)
    walk(name+" down",from:nil,[(-84,z+2),(-84,z),(-89.95,z)],wait:2.6,expectY:0,area:name,worldSpace:true,tolerance:0.09)
    walk(name+" hall exit",from:nil,[(-76,z)],expectY:0,area:hall,worldSpace:true,tolerance:0.09)
    guard let car = world.elevators.first(where:{$0.southHall==n}) else {
        verify(false,name+" installed")
        continue
    }
    verify(car.stops==[0,d] && car.barrierOpen(0) && !car.barrierOpen(1),name+" two landings and closed upstairs door")
    for x:Float in [-90.7,-89.95,-89.2] {
        let blocked = world.prisms.contains { p in
            p.y1>0.01 && p.y0<d+2.6 && Poly.contains(p.pts,P2(x,z))
        }
        verify(!blocked,name+" clear shaft at "+String(x))
    }
    walk(name+" call from concourse",from:V3(-94,d,z+4.52),[(-85.4,z+4.52),(-85.4,z)],wait:1.5,expectY:d,area:"South Hall 2F Rooms",worldSpace:true,tolerance:0.1)
    verify(car.barrierOpen(1) && !car.barrierOpen(0),name+" opened upstairs only")
    walk(name+" concourse to hall",from:nil,[(-89.95,z)],wait:2.6,expectY:0,area:name,worldSpace:true,tolerance:0.1)
    walk(name+" clear of stairs",from:nil,[(-76,z)],expectY:0,area:hall,worldSpace:true,tolerance:0.1)

}
for n in 3...4 {
    let hall = "South \(n)", name = hall+" Lift"
    let z:Float = n==3 ? 291.48 : 362.08
    let entry:Float = n==3 ? 277.2 : 347.8
    guard let stop = world.teleports.firstIndex(where:{$0.name==name}) else { verify(false,name); continue }
    print(name,"startArea",stop+1)
    guard let car = world.elevators.first(where:{$0.southHall==n}) else { verify(false,name+" installed"); continue }
    walk(name+" call to gallery",from:V3(-94,u,z),[(-92.7,z)],wait:2,expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.09)
    verify(car.stops==[d,u] && car.barrierOpen(1) && !car.barrierOpen(0),name+" called to 4F")
    walk(name+" recall to 2F",from:world.teleports[stop].pos,[(-92.7,z)],wait:2,expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.09)
    verify(car.barrierOpen(0) && !car.barrierOpen(1),name+" open on 2F only")
    for x:Float in [-89.85,-89.05,-88.25] {
        let blocked = world.prisms.contains { p in
            p.y1>d+0.01 && p.y0<u+2.6 && Poly.contains(p.pts,P2(x,z))
        }
        verify(!blocked,name+" clear shaft at "+String(x))
    }
    let lower = z+14
    walk(name+" from lower hall",from:V3(-76,0,lower),[(-89.95,lower)],wait:2.6,expectY:d,area:"South \(n-2) Lift",worldSpace:true,tolerance:0.09)
    walk(name+" transfer on 2F",from:nil,[(-85.4,lower),(-85.4,lower+4.52),(-94,lower+4.52),(-94,z)],expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.1)
    walk(name+" up",from:nil,[(-89.05,z)],wait:3,expectY:u,area:name,worldSpace:true,tolerance:0.09)
    verify(car.barrierOpen(1) && !car.barrierOpen(0),name+" open on 4F only")
    walk(name+" gallery into hall",from:nil,[(-94,z),(-94,entry),(-70,entry)],expectY:u,area:hall,worldSpace:true,tolerance:0.1)
    walk(name+" back down",from:nil,[(-94,entry),(-94,z),(-89.05,z)],wait:3,expectY:d,area:name,worldSpace:true,tolerance:0.09)
    walk(name+" concourse",from:nil,[(-94,z)],expectY:d,area:"South Concourse 2F",worldSpace:true,tolerance:0.09)
}
if let stop = world.teleports.firstIndex(where:{$0.name=="West–South Rooftop Link"}) {
    print("West–South Rooftop Link startArea",stop+1)
    let link = "West–South Rooftop Link"
    walk("West rooftop onto link",from:V3(-69.3,u,183),[(-69.3,218)],expectY:u,area:link,worldSpace:true,tolerance:0.1)
    walk("Link through sliding doors",from:nil,[(-65.1,223.8),(-65.1,226.1),(-68.1,228.8),(-71,229),(-71,239.7)],expectY:u,area:"South Escalator Hall",worldSpace:true,tolerance:0.1)
    walk("Link to South 3",from:nil,[(-94,239.7),(-94,277.2),(-71,277.2)],expectY:u,area:"South 3",worldSpace:true,tolerance:0.13)
    walk("South 3 to West roof",from:nil,[(-94,277.2),(-94,240),(-71,240),(-71,229),(-68.1,228.8),(-65.1,226.1),(-65.1,223.8),(-69.3,190)],expectY:u,area:"Rooftop Exhibition",worldSpace:true,tolerance:0.12)
    for x:Float in [-76,-61] {
        walk("Rooftop link guard "+String(x),from:V3(-69,u,209),[(x,209)],barrier:true,expectY:u,area:link,worldSpace:true)
    }
} else { verify(false,"West–South Rooftop Link menu") }
verify(world.southRooflight.count==4 && Set(world.southRooflight.map { $0.2 }).count==1,
       "South arrival four panes meet at common apex")
verify(!world.prisms.contains { $0.y1>29.7 && $0.y0<31 && Poly.contains($0.pts,P2(-80.5,229.5)) },
       "South arrival roof cut through below pyramid")
if let stop = world.teleports.firstIndex(where:{$0.name=="FOOD SQUARE"}) {
    print("FOOD SQUARE startArea",stop+1)
    func point(_ t:Float,_ n:Float) -> (Float,Float) {
        (-62.9-(t+n)/sqrt(2),228.5+(n-t)/sqrt(2))
    }
    let room = "FOOD SQUARE"
    walk("FOOD SQUARE from entrance hall",from:V3(-71,u,239),[(-71,229),point(4,3.78),point(8,3.78)],expectY:u,area:room,worldSpace:true,tolerance:0.1)
    walk("FOOD SQUARE noodle counter",from:nil,[point(9.85,4.6)],expectY:u,area:room,worldSpace:true,tolerance:0.09)
    walk("FOOD SQUARE counter guard",from:nil,[point(9.85,6.5)],barrier:true,expectY:u,area:room,worldSpace:true)
    walk("FOOD SQUARE burgers and window aisle",from:nil,[point(14.75,4.54),point(14.75,3.25),point(21.68,3.25),point(21.68,18.83)],expectY:u,area:room,worldSpace:true,tolerance:0.1)
    walk("FOOD SQUARE return to gallery",from:nil,[point(21.68,3.25),point(6.45,3.25),point(4,3.78),(-71,229),(-71,240),(-94,240)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.1)
    let seats = world.prisms.filter { $0.mat == .seat && abs($0.y1-u-0.53)<0.001 && $0.pts.allSatisfy { $0.x < -65 && $0.y>210 && $0.y<230 } }
    verify(seats.count==116,"FOOD SQUARE 116 seats, found "+String(seats.count))
} else { verify(false,"FOOD SQUARE menu") }
if let stop = world.teleports.firstIndex(where:{$0.name=="Terrace Lift"}) {
    print("Terrace Lift startArea",stop+1)
    let y = World.southLanding, terrace = "South Roof Terrace"
    walk("Plaza lift to roof terrace",from:world.teleports[stop].pos,[(-99.5,31.2)],wait:3,expectY:y,area:terrace,worldSpace:true,tolerance:0.09)
    walk("Terrace full promenade",from:nil,[(-105.2,31.2),(-105.2,203),(-104.3,212)],expectY:y,area:terrace,worldSpace:true,tolerance:0.1)
    walk("Terrace to South arrival",from:nil,[(-100,217),(-93,219),(-88.3,225),(-86.7,226.3)],expectY:y,area:"South Lift Landing",worldSpace:true,tolerance:0.1)
    walk("South arrival to terrace",from:nil,[(-88.3,225),(-93,219),(-100,217),(-104.3,212),(-104.3,31.2),(-99.5,31.2)],wait:3,expectY:d,area:"Connecting Corridor",worldSpace:true,tolerance:0.09)
    walk("Terrace lift to plaza",from:nil,[(-103.6,31.2),(-103.6,22)],expectY:d,area:"Waterfront Terrace",worldSpace:true,tolerance:0.1)
    walk("Terrace bay guard",from:V3(-105,y,100),[(-109,100)],barrier:true,expectY:y,area:terrace,worldSpace:true)
} else { verify(false,"Terrace Lift menu") }
if let stop = world.teleports.firstIndex(where:{$0.name=="South Arrival Lifts"}) {
    print("South Arrival Lifts startArea",stop+1)
    func point(_ a:Float,_ b:Float = 10.65) -> (Float,Float) {
        (-70.5-(a+b)*0.7071,229.5+(a-b)*0.7071)
    }
    let landing = "South Lift Landing", hall = "South Escalator Hall"
    walk("South near lift 2F to 3F",from:world.teleports[stop].pos,[point(4.65)],wait:3,expectY:World.southLanding,area:landing,worldSpace:true,tolerance:0.09)
    walk("South change cars on 3F",from:nil,[point(2.3),point(2.3,13.52),point(11.9,13.52),point(12.6,12.5),point(12.6)],expectY:World.southLanding,area:landing,worldSpace:true,tolerance:0.1)
    walk("South far lift 3F to 4F",from:nil,[point(10.25)],wait:3,liftDirection:1,expectY:u,area:hall,worldSpace:true,tolerance:0.09)
    walk("South far lift to gallery",from:nil,[point(13),point(13,7.7),point(15.4,7.7),(-86,240),(-94,240)],expectY:u,area:"South Gallery",worldSpace:true,tolerance:0.1)
    walk("South gallery to lift return",from:nil,[(-86,240),point(15.4,7.7),point(13,7.7),point(13),point(10.25)],wait:3,expectY:World.southLanding,area:landing,worldSpace:true,tolerance:0.1)
    walk("South 3F to 2F",from:nil,[],wait:4,expectY:d,area:hall,worldSpace:true)
    walk("South arrival exit toward concourse",from:nil,[point(13),point(14.45),(-88,238.3),(-94,238.3)],expectY:d,area:"South West Deck",worldSpace:true,tolerance:0.1)
    let (x,z) = point(7.2,13.5)
    walk("South 3F glass at well",from:V3(x,World.southLanding,z),[point(7.2,10.7)],barrier:true,expectY:World.southLanding,area:landing,worldSpace:true)
} else { verify(false,"South Arrival Lifts menu") }
if let stop = world.teleports.firstIndex(where:{$0.name=="South Rest Area"}) {
    print("South Rest Area startArea",stop+1)
    let rest = "South Rest Area", machines = "South Vending Corner", y = World.southLanding
    func point(_ t:Float,_ n:Float) -> (Float,Float) {
        (-62.9-(t+n)/sqrt(2),228.5+(n-t)/sqrt(2))
    }
    walk("South lifts into lounge",from:V3(-86.7,y,226.3),[point(18.72,12),point(18.72,4.33)],expectY:y,area:rest,worldSpace:true,tolerance:0.1)
    walk("South lounge to bento counter",from:world.teleports[stop].pos,[point(9,4.33)],expectY:y,area:rest,worldSpace:true,tolerance:0.09)
    walk("South bento case barrier",from:nil,[point(9,6.54)],barrier:true,expectY:y,area:rest,worldSpace:true)
    walk("South lounge to drinks",from:nil,[point(9,4.33),point(0.48,4.33),(-64,229.5),(-63.35,233.8),(-63.35,241.6)],expectY:y,area:machines,worldSpace:true,tolerance:0.09)
    walk("South drinks machine face",from:nil,[(-63.35,240.8),(-65,240.8)],barrier:true,expectY:y,area:machines,worldSpace:true,tolerance:0.09)
    walk("South drinks to terrace",from:nil,[(-63.35,240.8),(-63.35,229.5),point(0.48,4.33),point(18.72,4.33),point(18.72,11.7),(-88.3,225),(-93,219),(-100,217),(-104.3,208)],expectY:y,area:"South Roof Terrace",worldSpace:true,tolerance:0.1)
    let chairs = world.prisms.filter { $0.mat == .taupeCarpet && abs($0.y1-y-0.516)<0.001 }
    verify(chairs.count==60,"South lounge chair count "+String(chairs.count))
} else { verify(false,"South Rest Area menu") }
if let stop = world.teleports.firstIndex(where:{$0.name=="South Roof Trusses"}) {
    print("South truss startArea",stop+1)
    walk("South 4 under header to South 3",from:world.teleports[stop].pos,
         [(-65,322),(-65,309)],expectY:u,area:"South 3",worldSpace:true,tolerance:0.12)
} else { verify(false,"South truss destination") }
verify(world.southBays.map { $0.cz } == [286,358] && world.southBays.allSatisfy { $0.half == 36 },
       "South 72 m centre spacing across the partition at 322")
let pierCapCorners = world.prisms.filter { p in
    p.mat == .shellMetal && abs(p.y1-p.y0-0.085)<0.001 &&
    abs(Poly.area(p.pts)-0.0225)<0.0005 && abs(p.pts[0].x)<33 && abs(p.pts[0].y)<33
}
verify(pierCapCorners.count==352,"Tower glazing caps close 22 rows at 16 corners")
for bay in world.southBays {
    let runs = world.beams.filter { b in
        b.mat == .atriumGrate && b.width == 0.9 && abs(b.p0.y-u-13.44)<0.001 &&
        abs((b.p0.z+b.p1.z)*0.5-bay.cz)<36
    }
    let speakers = world.prisms.filter { p in
        p.mat == .louvre && abs(p.y0-u-13.045)<0.001 && abs(p.pts[0].y-bay.cz)<36
    }
    let supply = world.beams.filter { b in
        b.mat == .rail && b.width==0.86 && b.height==0.62 && abs(b.p0.z-bay.cz)<36 && abs(b.p1.z-bay.cz)<36
    }
    verify(supply.count==28 && supply.allSatisfy { b in
        [b.p0,b.p1].allSatisfy { p in
            let distance = abs(p.x-bay.cx)+abs(p.z-bay.cz)
            let roof = bay.lip+(bay.peak-bay.lip)*(1-distance/bay.half)
            return p.y>=u+13.50 && p.y+b.height<roof
        }
    },"South duct runs below roof "+String(bay.cz)+" sections "+String(supply.count))
    verify(runs.count==45 && speakers.count==4,"South maintenance walks and suspended speakers "+String(bay.cz))
}
for bay in world.southBays {
    let label = bay.cz < 322 ? "South 3" : "South 4"
    let members = world.beams.filter { beam in
        beam.mat == .truss && beam.p0.y >= u+13 && abs(beam.p0.x-bay.cx)<=bay.half &&
            abs((beam.p0.z+beam.p1.z)/2-bay.cz)<bay.half
    }
    let chords = members.filter { $0.width == 0.32 }
    let webs = members.filter { $0.width == 0.165 }
    func onStep(_ p:V3) -> Bool {
        abs(abs(p.x-bay.cx)+abs(p.z-bay.cz)-bay.half)<0.002
    }
    verify(chords.count==4 && chords.allSatisfy {
        onStep($0.p0) && onStep($0.p1) && abs(simd_distance($0.p0,$0.p1)-sqrt(2)*bay.half)<0.002
    },label+" girders span the four roof step edges")
    verify(webs.count==96 && webs.allSatisfy {
        onStep($0.p0) && onStep($0.p1) && $0.p0.y-$0.height/2>=u+13 && $0.p1.y+$0.height/2<bay.eave
    },label+" triangular webs below roof and above clear height")
    let z:Float = bay.cz<322 ? 319 : 325
    let landings = world.prisms.filter { $0.mat == .southCover && $0.y0==u+13.15 && Poly.contains($0.pts,P2(bay.cx,z)) }
    verify(landings.count==1,label+" service platform above column bearing")
}
for base in [Float(0),u] {
    let lower = base == 0
    let perimeter = world.solids.filter {
        $0.y0 == base && $0.y1 == base+4.4 && abs($0.hi.x-$0.lo.x-1.3)<0.001 &&
        abs($0.hi.y-$0.lo.y-1.3)<0.001
    }
    for z:Float in [265,271,301,307,337,343,373,379] {
        for x:Float in [-82.5,-16.5] {
            verify(perimeter.contains { simd_distance(($0.hi+$0.lo)/2,P2(x,z))<0.001 },
                   "South perimeter support at "+String(describing:V3(x,base,z)))
        }
    }
    let supports = world.solids.filter {
        $0.y0 == base && $0.y1 == base+(lower ? 12 : 13) &&
        $0.lo.x > -52 && $0.hi.x < -47 && $0.lo.y>253 && $0.hi.y<391
    }
    verify(supports.count == (lower ? 4 : 2),"South centreline support count, level "+String(base))
    for z:Float in [286,319,325,358] {
        let center = P2(-49.5,z)
        let expected = lower || abs(z-322)<=3
        let post = supports.first { Poly.contains($0.pts,center) }
        verify(expected ? post?.pts.allSatisfy { abs(simd_distance($0,center)-0.76)<0.001 } == true : post == nil,
               "South support grid at "+String(z)+", level "+String(base))
    }
    for (index,z) in [Float(286),358].enumerated() {
        let name = "South "+String(index+(lower ? 1 : 3))
        if lower {
            // Resolve can slide around a round shaft. Check the closest
            // point through the entire motion, including oblique contacts.
            for offset:Float in [-0.68,0,0.68] {
                var visitor = Player(), input = MoveInput()
                visitor.pos = V3(-53,base,z+offset)
                visitor.yaw = -.pi/2
                input.forward = 1
                var closest = Float.infinity
                for _ in 0..<84 {
                    visitor.step(input,dt:1.0/60,world:world)
                    closest = min(closest,simd_distance(P2(visitor.pos.x,visitor.pos.z),P2(-49.5,z)))
                }
                let minimum = Player.radius + 0.76*cos(Float.pi/48)
                verify(closest >= minimum-0.002 && closest < 1.13,name+" shaft clearance "+String(offset)+" closest "+String(closest))
            }
            let braces = world.beams.filter { $0.mat == .southBeam && $0.p0 == V3(-49.5,12,z) }
            verify(braces.count == 4 && braces.allSatisfy { abs(abs($0.p1.z-z)-6)<0.001 && abs(abs($0.p1.x+49.5)-61/12)<0.001 },name+" diagonal bearing connections")
            for side:Float in [-1,1] {
                let pass = z+side*1.32
                walk(name+" around shaft "+String(side),from:V3(-53,base,pass),[(-46,pass)],expectY:base,area:name,worldSpace:true,tolerance:0.08)
            }
        } else {
            walk(name+" open centre crossing",from:V3(-53,base,z),[(-46,z)],expectY:base,area:name,worldSpace:true,tolerance:0.08)
        }
    }
    walk("South open divider near west edge", from: V3(-74, base, 315), [(-74, 330)], expectY: base, area: base == 0 ? "South 2" : "South 4")
}
for y:Float in [0,u] {
    for (i,z) in [Float(266.2),336.7].enumerated() {
        let n = i+1+(y == 0 ? 0 : 2)
        let hall = "South "+String(n)
        walk(hall+" perimeter aisle",from:V3(-77.5,y,z-3),[(-77.5,z+9)],expectY:y,area:hall,worldSpace:true)
        walk(hall+" opposite aisle",from:V3(-21.5,y,z-3),[(-21.5,z+9)],expectY:y,area:hall,worldSpace:true)
        let center:Float = i == 0 ? 286 : 358
        let covers = world.prisms.filter {
            $0.mat == .southPit && abs($0.y0-y-0.062)<0.001 && abs(($0.pts[0].y+$0.pts[2].y)/2-center)<36
        }
        func covered(_ x:Float,_ delta:Float) -> Bool {
            covers.contains { Poly.contains($0.pts,P2(x,center+delta)) }
        }
        let lamps = world.prisms.filter {
            $0.mat == .southLamp && abs($0.y0-(y == 0 ? 12.23 : 28.01))<0.001 && abs($0.pts[0].y-center)<36
        }
        verify(lamps.count == (y == 0 ? 288 : 150),hall+" downlight layout")
        if y == 0 {
            verify(covers.count==15,hall+" eleven runs split around the centre pier, one angled return and two cross trenches")
            for k in -5...5 {
                let dz = Float(k)*6
                verify(covered(-49.5,dz)==(k != 0) && covered(-50.4,dz) && covered(-48.6,dz) && covered(-21,dz) && covered(-78,dz-(k==2 ? 0.85 : 0)),hall+" trench "+String(k))
            }
            verify(covered(-66,2) && covered(-33,2) && !covered(-65.315,2) && !covered(-33.685,2) && !covered(-77,2),hall+" secondary trenches")
        } else {
            for k in -5...5 {
                let dz = Float(k)*6
                let row = covers.filter { abs(($0.pts[0].y+$0.pts[2].y)/2-center-dz)<0.01 }
                let paired = !k.isMultiple(of:2)
                let doubles = row.filter { abs($0.pts[2].x-$0.pts[0].x)>1.5 }
                verify(row.count == (k==0 ? 2 : paired ? 23 : 21) && doubles.count == (paired ? 9 : 0),
                       hall+" lid groups "+String(k))
                verify(covered(-67.5,dz) && covered(-31.5,dz) && covered(-49.5,dz)==(k != 0) && !covered(-47.95,dz),hall+" interrupted run "+String(k))
            }
        }
        let caps = world.southDrainCaps.filter { abs($0.y-y-0.067)<0.001 && abs($0.z-center)<36 }
        verify(caps.count == (y == 0 ? 50 : 44) && caps.allSatisfy { cap in
            [P2(0.125,0),P2(-0.125,0),P2(0,0.125),P2(0,-0.125)].allSatisfy {
                covered(cap.x+$0.x,cap.z-center+$0.y)
            }
        },hall+" drain connections seated on plates")
        for row in -2...2 {
            let count = caps.filter { abs($0.z-center-Float(row)*12)<1 }.count
            verify(count == (y == 0 ? 10 : row == 0 ? 0 : 11),hall+" drain row "+String(row))
        }
        walk(hall+" floor service crossing",from:V3(-60,y,center-11),[(-60,center+11),(-72,center+11)],expectY:y,area:hall,worldSpace:true)
    }
}
for (i,cx) in [Float(-69.86),-59.35,-39.65,-29.14].enumerated() {
    let room = "South 4 Meeting Room "+String(i+1)
    let outer = i == 0 || i == 3
    let offset:Float = outer ? 3.34 : 4
    let clear = world.areas.first { $0.name == room }.map { abs(Poly.area($0.pts)) }
    verify(abs((clear ?? 0)-(outer ? 24 : 25))<0.01,room+" clear area")
    if outer {
        let pieces = world.prisms.filter { p in
            guard let v = p.pts.first else { return false }
            return abs(v.x-cx)<4.5 && v.y>394.12 && v.y<396.88
        }
        let tables = pieces.filter { $0.mat == .ivory && abs($0.y1-u-0.82)<0.002 }
        let chairs = pieces.filter { $0.mat == .auditoriumBlue && abs($0.y1-u-0.54)<0.002 }
        verify(tables.count == 4 && chairs.count == 16,room+" four groups around the pier")
    }
    let approach = i<2 ? Float(-59) : -40
    walk(room+" aisle",from:V3(approach,u,387),[(approach,393)],expectY:u,area:"South 4 Meeting Rooms",worldSpace:true,tolerance:0.1)
    let line:Float = outer ? 394.66 : 395.21
    walk(room+" between doors",from:nil,[(cx-offset,393),(cx-offset,line),(cx+offset,line)],expectY:u,area:room,worldSpace:true,tolerance:0.05)
    walk(room+" back to aisle",from:nil,[(cx+offset,393)],expectY:u,area:"South 4 Meeting Rooms",worldSpace:true,tolerance:0.09)
    for door in [cx-offset,cx+offset] {
        // In the outer rooms the second table sits behind the door.
        // Turn into the gap between tables and reach the far chairs.
        let aisle = outer ? cx+(door<cx ? -2.42 : 2.42) : door
        walk(room+" entry "+String(door),from:nil,[(door,393),(door,line),(aisle,line),(aisle,395.85)],expectY:u,area:room,worldSpace:true,tolerance:0.045)
        walk(room+" exit "+String(door),from:nil,[(aisle,line),(door,line),(door,393)],expectY:u,area:"South 4 Meeting Rooms",worldSpace:true,tolerance:0.045)
    }
}
let south5 = World.southFifth
for west in [true,false] {
    let side = west ? "gallery" : "truck deck"
    let start:Float = west ? -91.5 : -8.5
    let dir:Float = west ? 1 : -1
    func x(_ distance:Float) -> Float { start+dir*distance }
    let outside: [(Float,Float)] = west ? [(-94,390.28),(-94,395.45)] : [(-4.4,395.45)]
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
do {
    let shades = world.beams.filter {
        $0.mat == .canopy && $0.p0.x < -103 && $0.p0.z>229 && $0.p0.z<407 && $0.width>15
    }
    verify(shades.count==12,"South waterfront two rows of six shade panels")
    let rake:Float = 0.90
    // Check actual overlapping trim heights, not just the blade axes.
    func shadeTrim(_ bottom:Float,_ top:Float) -> [PrismItem] {
        world.prisms.filter { p in
            p.mat == .canopy && abs(p.y0-bottom)<0.001 && abs(p.y1-top)<0.001 &&
            p.pts[0].x < -104 && p.pts[0].x > -105 && p.pts[0].y>=229
        }.sorted { $0.pts[0].y < $1.pts[0].y }
    }
    let heads = shadeTrim(13.92,14.09), lips = shadeTrim(13.94,14.26)
    verify(heads.count==6 && lips.count==6,"South paired shade trims at all six bays")
    for (head,lip) in zip(heads,lips) {
        let gap = lip.pts.map(\.x).min()! - head.pts.map(\.x).max()!
        verify(abs(head.pts[0].y-lip.pts[0].y)<0.001 && abs(gap-0.010)<0.0001,
               "South shade stagger leaves 10 mm between trims at "+String(head.pts[0].y))
    }
    let reveals = world.bridgeFaces.filter { f in
        f.4 == .steel && abs(f.0.y-13.04)<0.001 && abs(f.3.y-13.97)<0.001 && f.0.x < -104
    }
    verify(reveals.count==6,"South lower shade has a separate head at each expansion joint")
    let ribs = world.prisms.filter { p in
        p.mat == .wallPanel && p.y0>13.04 && p.y1<13.97 && p.pts[0].x < -104 && p.pts[0].y>=229
    }
    for (low,end,_,high,_) in reveals {
        let offsetOK = [low,high].allSatisfy { point in
            let bladeX:Float = -105.31 + rake*(point.y-10.16)/3.8
            return abs(bladeX-point.x-0.05337)<0.0001
        }
        verify(offsetOK,"South shade steel reveal standoff at "+String(low.z))
        let tips = ribs.filter { p in
            abs(p.pts[0].y-low.z)<0.002 && abs((p.pts.map(\.y).max() ?? 0)-end.z)<0.002
        }
        let clear = tips.allSatisfy { p in
            let t = (p.y1-low.y)/(high.y-low.y)
            let face = low.x+(high.x-low.x)*t
            return p.pts.allSatisfy { $0.x-face>0.003 }
        }
        verify(tips.count==4 && clear,"South steel shade head clears four rib tips at "+String(low.z))
    }
    for (tier,x) in [Float(-105.31),-104.32].enumerated() {
        let row = shades.filter { abs($0.p0.x-x)<0.001 }.sorted { $0.p0.z < $1.p0.z }
        let y = 10.16+Float(tier)*3.99
        var start:Float = 229
        for (i,blade) in row.enumerated() {
            let edge:Float = i==5 ? 407 : 252.5+Float(i)*34.5
            let stop = i==5 ? edge : edge-0.43
            let z = (start+stop)/2
            verify(simd_distance(blade.p0,V3(x,y,z))<0.002 &&
                   simd_distance(blade.p1,V3(x+rake,y+3.8,z))<0.002 &&
                   abs(blade.width-(stop-start))<0.002,"South shade rake and paired joints")
            // The canopy beam closes vertically at p0. A flush steel return
            // would place two different finishes on that same plane.
            let returns = world.prisms.filter { p in
                guard p.mat == .steel, abs(p.y0-y)<0.001, abs(p.y1-(y+0.12))<0.001,
                      p.pts.count==4, abs(p.pts[0].x-x)<0.1 else { return false }
                let span = p.pts.map(\.y)
                return abs(span.min()!-start)<0.001 && abs(span.max()!-stop)<0.001
            }
            let inset = returns.count==1 && returns.allSatisfy { p in
                let face = p.pts.map(\.x).min()!
                return abs((face-blade.p0.x)-0.010)<0.0001
            }
            verify(inset,"South shade steel return recessed 10 mm at tier \(tier+1), bay \(i+1)")
            start = edge
        }
        verify(row.count==6,"South shade row reaches the glazed end")
        verify(world.beams.contains { b in
            b.mat == .canopy && simd_distance(b.p0,V3(x,y,407.12))<0.002 &&
            simd_distance(b.p1,V3(x+rake,y+3.8,407.12))<0.002
        },"South shade end cap follows sheet without extending the gallery")
    }
    let recessed = world.prisms.filter { p in
        (p.mat == .pierFrame || p.mat == .dark) && abs(p.y1-9.12)<0.001 &&
        p.pts[0].x > -102 && p.pts[0].x < -101.7 && p.pts[0].y>=243 && p.pts[0].y<391
    }
    let mullionsOK = (9...100).allSatisfy { i in
        let z:Float = 229+Float(i)*(178.0/110)
        let cap = recessed.contains { p in
            p.mat == .pierFrame && abs(p.y0-5.98)<0.001 &&
            abs((p.pts.map(\.y).min() ?? 0)-(z-0.027))<0.0001 && abs(p.pts[0].x+101.82)<0.0001 &&
            abs((p.pts.map(\.x).max() ?? 0)+101.795)<0.0001
        }
        let backing = recessed.contains { p in
            p.mat == .dark && abs(p.pts[0].y-(z-0.04))<0.0001 && abs(p.pts[0].x+101.799)<0.0001
        }
        return cap && backing
    }
    verify(mullionsOK,"South waterfront recessed 2F mullions have 25 mm caps and inset backing")
}
walk("Park to South waterfront overlook",from:V3(-135,0,213),[(-135,211)],expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("South gallery waterfront glazing",from:V3(-100,u,269),[(-105,269)],barrier:true,expectY:u,area:"South Gallery",worldSpace:true)
walk("South concourse waterfront glazing",from:V3(-100,d,269),[(-105,269)],barrier:true,expectY:d,area:"South Concourse 2F",worldSpace:true)
if let index = world.teleports.firstIndex(where:{$0.name == "South Solar Roofs"}) {
    print("Solar startArea",index+1)
    var pilot = Player()
    pilot.apply(world.teleports[index])
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<60 { pilot.step(input,dt:1.0/60,world:world) }
    verify(pilot.flying && pilot.pos.y>40 && pilot.pos.z<400,"South solar fly-in clears roof")
} else { verify(false,"South Solar Roofs destination") }
for bay in world.southBays {
    let solar = MeshBuilder(), trim = MeshBuilder()
    MeshBuilder.southRoof(bay) { $0 == .solar ? solar : trim }
    let mesh = solar.geometry()
    let label = "South solar "+String(bay.cz)
    verify(mesh.elements.first?.primitiveCount == 66 && mesh.sources(for:.vertex).first?.vectorCount == 150,label+" 42 banks including two five-sided returns")
    let bounds = mesh.boundingBox
    verify(Float(bounds.min.y)>bay.eave+0.1 && Float(bounds.min.x)<(-84.9) && Float(bounds.max.x)>(-14.1),label+" clears both service-room roofs")
    if let source = mesh.sources(for:.normal).first {
        var flat = 0, pitched = 0
        source.data.withUnsafeBytes { data in
            for i in 0..<source.vectorCount {
                let offset = source.dataOffset+i*source.dataStride+source.bytesPerComponent
                let y = source.bytesPerComponent == 4 ? Double(data.loadUnaligned(fromByteOffset:offset,as:Float.self)) : data.loadUnaligned(fromByteOffset:offset,as:Double.self)
                if y>0.99999 { flat += 1 }
                else if y>0.99 { pitched += 1 }
            }
        }
        verify(flat == 90 && pitched == 60,label+" upward facing corner and diamond arrays")
    } else { verify(false,label+" face normals") }
    if let source = mesh.sources(for:.vertex).first {
        var inner = 0, outer = 0
        var crownClearance = Float.infinity, diagonalClearance = Float.infinity
        source.data.withUnsafeBytes { data in
            for i in 0..<source.vectorCount {
                func read(_ axis:Int) -> Float {
                    let offset = source.dataOffset+i*source.dataStride+axis*source.bytesPerComponent
                    if source.bytesPerComponent == 4 { return data.loadUnaligned(fromByteOffset:offset,as:Float.self) }
                    return Float(data.loadUnaligned(fromByteOffset:offset,as:Double.self))
                }
                let x = abs(read(0)-bay.cx), z = abs(read(2)-bay.cz)
                if read(1)>bay.lip {
                    crownClearance = min(crownClearance,x,z)
                } else if abs(read(2)-322)<bay.half {
                    inner += 1
                } else {
                    outer += 1
                    diagonalClearance = min(diagonalClearance,abs(x-z)/sqrt(2))
                }
            }
        }
        verify(inner==38 && outer==52,label+" paired fields face the hall divider")
        verify(abs(crownClearance-1.14)<0.02 && abs(diagonalClearance-0.49)<0.01,
               label+" crown and diagonal access clearances")
    } else { verify(false,label+" vertex positions") }
    verify(world.prisms.contains { $0.mat == .southPlanting && abs($0.y1-27.14)<0.001 && Poly.contains($0.pts,P2(-99,bay.cz)) },label+" planted gallery canopy")
}
do {
    func covers(_ x:Float,_ z:Float,_ y:Float,_ mat:Mat) -> Bool {
        world.prisms.contains { $0.mat == mat && $0.y0<y && $0.y1>y && Poly.contains($0.pts,P2(x,z)) }
    }
    verify(covers(-99,404,23,.canopy) && !covers(-99,404,26.8,.canopy),
           "South gallery steps down to the P3 clerestory")
    verify(covers(-98.03,394,28,.thermalGlass) && covers(-98.10,394,30.2,.canopy),
           "South terminal enclosure glazing and cap")
    let plant = world.prisms.filter { p in
        p.y0 >= 27 && p.pts.count == 4 && p.pts[0].x >= -103 && p.pts[0].x < -85 &&
        p.pts[0].y >= 229 && p.pts[0].y < 391
    }
    func hasBox(_ mat:Mat,_ x0:Float,_ x1:Float,_ y0:Float,_ y1:Float,_ z0:Float,_ z1:Float) -> Bool {
        let corners = Poly.rect(x0,x1,z0,z1)
        return plant.contains { p in
            p.mat == mat && abs(p.y0-y0)<0.001 && abs(p.y1-y1)<0.001 &&
            zip(p.pts,corners).allSatisfy { simd_distance($0.0,$0.1)<0.001 }
        }
    }
    for z:Float in [250,286,322,358] {
        let label = "South roof enclosure at z "+String(z)
        verify(hasBox(.wallPanel,-97,-85.6,27,35.06,z-3.2,z+3.2) &&
               hasBox(.canopy,-97.18,-85.5,35.06,35.30,z-3.32,z+3.32),label+" full return and cap")
        verify(hasBox(.thermalGlass,-97.06,-97,27.38,34.98,z-2.3,z+2.3),label+" west glazing")
        let frame = plant.filter { p in
            p.mat == .canopy && p.pts[0].x > -97.18 && p.pts[0].x < -97.06 &&
            abs(p.pts[0].y-z)<2.5 && p.y1 < 35.06
        }
        let posts = frame.filter { $0.y1-$0.y0 > 7.5 }
        let rails = frame.filter { $0.pts[2].y-$0.pts[0].y > 4.59 }
        verify(posts.count==5 && rails.count==6 && frame.count==11,label+" five posts and six rails")
        verify(covers(-99,z,27.07,.southPlanting) && !plant.contains {
            $0.y1>27.3 && Poly.contains($0.pts,P2(-99,z))
        },label+" exposed planting along the park edge")
    }
    verify(plant.contains { p in
        p.mat == .steel && abs(p.y1-30)<0.001 && Poly.contains(p.pts,P2(-85.5,340))
    },"South west roof flashing rises above the service strip")
    verify(world.southFanCenters.count==32 && world.southFanCenters.allSatisfy { c in
        !plant.contains { p in
            p.y1>c.y+0.001 && p.pts[0].x<c.x+0.53 && p.pts[2].x>c.x-0.53 &&
            p.pts[0].y<c.z+0.53 && p.pts[2].y>c.z-0.53
        }
    },"South enclosure returns leave all four fan banks unobstructed")
}
let fanCaps = world.prisms.filter { $0.mat == .steel && abs($0.y1-29.29)<0.002 && $0.pts.count == 4 }
for i in 0..<4 {
    let z0 = 253.2+36*Float(i)
    let fans = world.southFanCenters.filter { $0.z>z0 && $0.z<z0+29.6 }
    verify(fans.count==8 && fans.allSatisfy { c in
        c.x-0.53 > -94.8 && c.x+0.53 < -93.47 && c.z-0.53>z0 && c.z+0.53<z0+29.6 &&
        fanCaps.contains { cap in
            abs(cap.y1-c.y)<0.001 && Poly.contains(cap.pts,P2(c.x-0.53,c.z-0.53)) &&
            Poly.contains(cap.pts,P2(c.x+0.53,c.z+0.53))
        }
    },"South roof fan bank "+String(i+1)+" seated above screen and clear of flashing")
}
verify(world.southBays.count == 2 && world.southBays.allSatisfy { abs($0.peak - u - 18.35) < 0.001 }, "South twin roof peaks")
for (i, z) in [Float(279.5), 294, 349.9, 364.3].enumerated() {
    walk("South upper loading bay \(i + 1)", from: V3(-4, u, z), [(-30, z)], expectY: u, area: i < 2 ? "South 3" : "South 4")
}
walk("South 1 to 2", from: V3(-46, 0, 310), [(-46, 335)], expectY: 0, area: "South 2")
walk("South 3 to 4", from: V3(-46, u, 310), [(-46, 335)], expectY: u, area: "South 4")
let westHallStops = (1...4).compactMap { number in
    world.teleports.first { $0.name == "West Hall \(number)" }
}
verify(westHallStops.count == 4, "All four West Hall destinations")
if let view = world.teleports.first(where:{$0.name=="West Hall Roofs"}) {
    var pilot = Player()
    pilot.apply(view)
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<60 { pilot.step(input,dt:1.0/60,world:world) }
    verify(pilot.flying && pilot.pos.y>38 && pilot.pos.z<view.pos.z && pilot.pos.x>view.pos.x,
           "West roof flyover advances toward the bays above the crown")
} else { verify(false,"West Hall Roofs destination") }
for (i, dest) in westHallStops.enumerated() {
    var visitor = Player()
    visitor.apply(dest)
    var input = MoveInput()
    input.forward = 1
    for _ in 0..<120 { visitor.step(input, dt: 1.0 / 60, world: world) }
    verify(simd_distance(dest.pos, visitor.pos) > 3 && world.area(at: visitor.pos)?.name == "West \(i + 1)",
           "Go menu arrival and walk inside West \(i + 1)")
}
let plateView = world.teleports.first { $0.name=="West 4 Service Plates" }!
walk("West 4 across four service lids",from:plateView.pos,[(30.3,167),(30.3,157)],expectY:u,area:"West 4",worldSpace:true)
walk("West 2 across service trench",from:V3(-45,0,98),[(-46.7,96.3),(-48,95)],expectY:0,area:"West 2",worldSpace:true)
let roofFrameView = world.teleports.first { $0.name=="West 4 Roof Frame" }!
let roofHubs = world.prisms.filter { $0.mat == .westChord }
let roofHeaders = world.beams.filter { $0.mat == .westHeader && abs($0.width-0.37)<0.001 }
for bay in world.westBays {
    func insideBay(_ x:Float,_ z:Float)->Bool { abs(x-bay.x)<22 && abs(z-bay.z)<22 }
    let hubs = roofHubs.filter { insideBay($0.pts[0].x,$0.pts[0].y) }
    let headers = roofHeaders.filter { insideBay($0.p0.x,$0.p0.z) }
    verify(hubs.count==49 && hubs.allSatisfy { $0.pts.count==12 && abs($0.y0-u-12.896)<0.001 },
           "West lower chord bosses "+String(bay.x)+" "+String(bay.z))
    verify(headers.count==6 && headers.allSatisfy { abs(simd_distance($0.p0,$0.p1)-16.11)<0.001 && $0.p0.y>u+13.5 },
           "West roof service branches "+String(bay.x)+" "+String(bay.z))
}
walk("West 4 underneath centre walk",from:roofFrameView.pos,[(30.3,173.3),(19,173.3)],expectY:u,area:"West 4",worldSpace:true)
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
verify(world.terminalCrowns.count==4 && world.terminalCrowns.allSatisfy { c in
    world.solids.contains { s in s.y1>6 && s.y0<0.4 && Poly.contains(s.pts,P2(c.x,c.z)) }
},"Waterfront evergreen bases block entry")
walk("Waterfront planted curb",from:V3(-105,0,-35),[(-99,-35)],barrier:true,expectY:0,area:"Waterfront Walk",worldSpace:true)
walk("Waterfront past curb posts",from:V3(-105,0,-52),[(-105,-33.25)],expectY:0,area:"Waterfront Walk",worldSpace:true,tolerance:0.1)
verify(world.palms.count==6 && world.palms.allSatisfy { p in
    world.solids.contains { s in abs(s.y1-p.y)<0.01 && Poly.contains(s.pts,P2(p.x,p.z)) }
},"Palm crowns align with six solid trunks")
for crown in world.palms {
    let bark = MeshBuilder(), fans = MeshBuilder()
    MeshBuilder.fanPalm(at:crown) { $0 == .palmBark ? bark : fans }
    let source = fans.geometry().sources(for:.vertex)[0]
    var lo = V3(repeating:Float.infinity), hi = -lo
    var finite = true
    source.data.withUnsafeBytes { bytes in
        for i in 0..<source.vectorCount {
            let offset = source.dataOffset+i*source.dataStride
            func read(_ j:Int)->Float { bytes.loadUnaligned(fromByteOffset:offset+j*4,as:Float.self) }
            let p = V3(read(0),read(1),read(2))
            finite = finite && p.x.isFinite && p.y.isFinite && p.z.isFinite
            lo = simd_min(lo,p)
            hi = simd_max(hi,p)
        }
    }
    verify(finite && lo.y > World.deck+Player.height && lo.y < crown.y-1.8 &&
           hi.y > crown.y+1.5 && hi.x-lo.x > 3.2 && hi.z-lo.z > 3.2,
           "Waterfront fan span and pedestrian clearance at "+String(crown.z))
}
for z:Float in [-72.85,-67.55,-53.65,-40.2] {
    verify(world.solids.contains { $0.y0==0 && $0.y1>=4.12 && Poly.contains($0.pts,P2(-91.9,z)) },
           "Outer terminal girder supported at "+String(z))
    let center = P2(-91.9,z)
    let mesh = MeshBuilder()
    guard let post = world.prisms.first(where: {
        $0.mat == .bridgePier && $0.y0 == 0 && $0.pts.count == 10 && Poly.contains($0.pts,center)
    }), mesh.roundSupport(post) else {
        verify(false,"Missing circular waterfront pier at "+String(z))
        continue
    }
    let geometry = mesh.geometry()
    let vertices = geometry.sources(for:.vertex)[0], normals = geometry.sources(for:.normal)[0]
    func readVector(_ source:SCNGeometrySource,_ i:Int) -> V3 {
        source.data.withUnsafeBytes { bytes in
            let offset = source.dataOffset + i*source.dataStride
            func value(_ j:Int) -> Float { bytes.loadUnaligned(fromByteOffset:offset+4*j,as:Float.self) }
            return V3(value(0),value(1),value(2))
        }
    }
    var sides = 0, accurate = true
    for i in 0..<vertices.vectorCount {
        let n = readVector(normals,i), v = readVector(vertices,i)
        if n.y > 0.99 { continue }
        sides += 1
        let delta = P2(v.x,v.z)-center
        accurate = accurate && simd_distance(delta,P2(n.x,n.z)*0.625)<0.001 && abs(n.y)<0.001
    }
    verify(accurate && sides == 160,"Waterfront pier radius and radial normals at "+String(z))
}
walk("Park toilet facade",from:V3(-130,0,115.6),[(-124,115.6)],barrier:true,expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Quay from turnaround to park",from:V3(-137,0,79),[(-137,108)],expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Pier Park full length",from:nil,[(-137,402)],expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Pier Park return to quay",from:nil,[(-137,88)],expectY:0,area:"Quayside Walk",worldSpace:true)
for z:Float in [14,94,115,222,285,390] {
    walk("Pier rail at \(z)",from:V3(-137,0,z),[(-142,z)],barrier:true,expectY:0,area:z<104 ? "Quayside Walk" : "Ariake West Pier Park",worldSpace:true)
}
walk("Pier timber steps up",from:V3(-135,0,225.8),[(-130.6,225.8)],expectY:0.38,area:"Ariake West Pier Park",worldSpace:true,tolerance:0.07)
walk("Pier steps back to promenade",from:nil,[(-135,225.8)],expectY:0,area:"Ariake West Pier Park",worldSpace:true,tolerance:0.07)
walk("Pier planter boundary",from:V3(-133,0,213),[(-127,213)],barrier:true,expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Pier square crosswalk",from:V3(-136,0,239),[(-107,239)],expectY:0,area:"South Pier Road",worldSpace:true)
let pierPosts = world.prisms.filter { $0.mat == .pierPile && $0.y1>1.1 }
verify(pierPosts.count==4 && zip(pierPosts,pierPosts.dropFirst()).allSatisfy { $0.y1<$1.y1 },
       "Pier square four graduated piles")
let cornerPanes = world.prisms.filter { p in
    p.mat == .pierPane && p.y0>=9 && p.pts.allSatisfy { abs($0.y-210.9)<0.1 }
}
let cornerBands = Dictionary(grouping:cornerPanes,by:{$0.y0})
let cornerHeights = cornerBands.keys.sorted().compactMap { base -> Float? in
    guard let panes = cornerBands[base], let top = panes.first?.y1,
          panes.count == (base == 9 ? 2 : 1), panes.allSatisfy({$0.y1 == top}) else { return nil }
    return top-base
}
verify(cornerHeights.count==5 && zip(cornerHeights,cornerHeights.dropFirst()).allSatisfy { $0 > $1 },
       "South corner five narrowing window bands")
let terraceJambs = (cornerBands[9] ?? []).flatMap { $0.pts.map { $0.x } }
verify([-107.8,-106.1,-102.5,-90.7].allSatisfy { x in terraceJambs.contains { abs($0-Float(x))<0.002 } }
       && cornerBands[9]?.allSatisfy { !Poly.contains($0.pts,P2(-104.3,210.9)) } == true,
       "South lowest window band flanks 3.6 m terrace doorway")
walk("Park diagonal from facilities",from:V3(-121.45,0,125),[(-131.6,208),(-134.6,218)],expectY:0,area:"Ariake West Pier Park",worldSpace:true,tolerance:0.16)
walk("Park diagonal to shelter",from:V3(-121.9,0,254),[(-127.8,370),(-127.5,396)],expectY:0,area:"Ariake West Pier Park",worldSpace:true,tolerance:0.16)
do {
    let crowns = world.evergreens.filter { $0.base.x < -104 && $0.base.z>104 }
    let paths = [(P2(-121.45,125),P2(-131.6,208)),(P2(-121.9,254),P2(-127.8,370)),(P2(-133.4,104),P2(-133.4,402)),
                 (P2(-106.95,234),P2(-106.95,398)),(P2(-136,239),P2(-107,239))]
    let clear = crowns.allSatisfy { tree in
        paths.allSatisfy { a,b in
            let q = P2(tree.base.x,tree.base.z), axis = b-a
            let t = max(0,min(1,simd_dot(q-a,axis)/simd_length_squared(axis)))
            return simd_distance(q,a+axis*t)>tree.spread*1.08+0.45
        }
    }
    verify(crowns.count>120 && clear,"Pier evergreens stay clear of the paths "+String(crowns.count))
    let signs = world.signs.filter { $0.pos.x < -104 && $0.pos.z>104 && $0.pos.z<450 }
    verify(!signs.isEmpty && signs.allSatisfy { sign in
        let q = P2(sign.pos.x,sign.pos.z), face = P2(sin(sign.yaw),cos(sign.yaw))
        return crowns.allSatisfy { tree in
            let v = P2(tree.base.x,tree.base.z)-q, ahead = simd_dot(v,face)
            return ahead<0 || ahead>6 || abs(simd_dot(v,P2(-face.y,face.x)))>tree.spread
        }
    },"Pier evergreens leave signs in view "+String(signs.count))
}
walk("Shelter seating",from:V3(-127.5,0,384),[(-132,384)],barrier:true,expectY:0,area:"Ariake West Pier Park",worldSpace:true)
walk("Park square to South pier road",from:V3(-137,0,239),[(-106.95,239),(-106.95,389)],expectY:0,area:"South Pier Road",worldSpace:true)
walk("Pier last enclosure blocks crossing",from:nil,[(-94.5,389)],barrier:true,expectY:0,area:"South Pier Road",worldSpace:true)
walk("Pier road around P3 end of row",from:V3(-106.95,0,389),[(-106.95,398.1),(-94.5,398.1),(-94.5,234)],expectY:0,area:"South Pier Road",worldSpace:true)
for (i,c) in [Float(251.4),286.7,322,357.3,392.6].enumerated() {
    let screenZ = c-28.99
    walk("Pier screen from park \(i)",from:V3(-106,0,screenZ),[(-100,screenZ)],barrier:true,expectY:0,area:"South Pier Road",worldSpace:true)
    walk("Pier screen from bay \(i)",from:V3(-100,0,screenZ),[(-106,screenZ)],barrier:true,expectY:0,area:"South Pier Road",worldSpace:true)
    walk("Pier recess \(i)",from:V3(-94,0,c),[(-99.2,c)],expectY:0,area:"South Pier Road",worldSpace:true,tolerance:0.09)
    walk("Pier recess \(i) back",from:nil,[(-101,c)],barrier:true,expectY:0,area:"South Pier Road",worldSpace:true)
    for j in 0..<9 {
        let z = c-28.99+Float(j/3)*8.825+Float(j%3)*2.52
        walk("Covered parking group \(i) stall \(j)",from:V3(-94,0,z),[(-101.1,z)],expectY:0,area:"South Pier Road",worldSpace:true,tolerance:0.12)
    }
}
for z:Float in [279,349] {
    for offset:Float in [-4.62,-4,0,4,4.62] {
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
    verify(labels.count == 3 && labels.contains { $0.yaw == 0 } &&
           labels.filter { abs($0.yaw-direction * .pi/2)<0.001 }.count == 2 &&
           labels.contains { abs($0.pos.z-107.5)<0.01 },"West \(hall) corner and stair lookout signs")
    for z:Float in [68.2,79.6,91.3,102.6,112.2,123.5,135.1,145.1] {
        walk("West \(hall) square pier at \(z)",from:V3(hx(58),0,z),[(hx(55.4),z)],barrier:true,expectY:0,area:"West \(hall)",worldSpace:true,tolerance:0.1)
    }
    let gate:Float = hall == 1 ? 31 : -14.7
    for delta:Float in [-5.9,5.9,17.2] {
        let c = gate+direction*delta
        walk("West \(hall) rear pier at \(c)",from:V3(c,0,155),[(c,151.74)],barrier:true,expectY:0,area:"West \(hall)",worldSpace:true,tolerance:0.1)
    }
    walk("West \(hall) through gallery supports",from:V3(gate,0,150),[(gate,158)],expectY:0,area:"West \(hall)",worldSpace:true)
    walk("West \(hall) stair enclosure",from:V3(hx(59),0,107),[(hx(55),107)],barrier:true,expectY:0,area:"West \(hall)",worldSpace:true,tolerance:0.12)
    let reveal = P2(hx(55.37),110.84)
    verify(world.solids.contains { $0.y0==0 && $0.top(at:reveal)>3 && Poly.contains($0.pts,reveal) },
           "West \(hall) gallery jamb reaches the inner wall")
    walk("West \(hall) recess between stair jambs",from:V3(hx(59),0,109.9),[(hx(55.5),109.9)],expectY:0,area:"West \(hall)",worldSpace:true,tolerance:0.12)
    let strips = world.prisms.filter { $0.mat == .westDuct && abs($0.y0-5.03)<0.001 && ($0.pts[0].x>0)==(hall==1) }
    verify(strips.count==2,"West \(hall) shadow lines along both gallery sills")
    for board in labels {
        let normal = P2(sin(board.yaw),cos(board.yaw))
        let along = P2(normal.y,-normal.x)
        let start = P2(board.pos.x,board.pos.z)
        let covers = world.prisms.filter { $0.y1>8.74 && $0.y0<11.74 }
        let clear = !covers.contains { wall in
            for offset:Float in [-2.6,-1.3,0,1.3,2.6] {
                let sample = start + along*offset
                for depth:Float in [0.02,0.2,0.45,0.75] {
                    if Poly.contains(wall.pts,sample+normal*depth) { return true }
                }
            }
            return false
        }
        verify(clear,"West \(hall) exit sign clears the gallery and stair walls at \(start)")
    }
    let panes = world.prisms.filter { $0.mat == .westLookoutPane && ($0.pts[0].x>0) == (hall==1) }
    verify(panes.count==24 && panes.filter { $0.y0<5 }.count==12,"West \(hall) lookout panes and side returns")
    for z:Float in [85.3,129.3,173] {
        walk("West \(hall) side entrance \(z)",from:V3(hx(100.6),0,z),[(hx(91),z)],expectY:0,area:"West \(hall)",worldSpace:true)
    }
    for x:Float in [30.4,75] {
        walk("West \(hall) end entrance \(x)",from:V3(hx(x),0,199),[(hx(x),185)],expectY:0,area:"West \(hall)",worldSpace:true)
    }
}
if let corner = world.teleports.first(where: { $0.name=="West 2 Exit Corner" }) {
    walk("West 2 around exit corner",from:corner.pos,[(-42,158),(-42,149)],expectY:0,area:"West 2",worldSpace:true)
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
let westStraps = world.beams.filter { $0.mat == .westDuct && $0.width == 0.23 }
verify(westStraps.count == 76 && westVents.filter { $0.p0.y < u }.allSatisfy { vent in
    let axis = simd_normalize(vent.p1-vent.p0)
    return westStraps.contains { strap in
        simd_distance(strap.p1,vent.p0+axis*0.087)<0.002 &&
        abs(simd_dot(strap.p1-strap.p0,axis))<0.002 && strap.p0.y>7.4
    }
}, "West 1 and 2 outlet straps follow the slope from the sill to each collar")
if let view = world.teleports.first(where: { $0.name=="West 1 Loading Wall" }) {
    walk("West 1 loading wall to door A",from:view.pos,[(85,85.3)],expectY:0,area:"West 1",worldSpace:true)
}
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
let shelterPath:[(Float,Float)] = [(66.7,-525.1),(53.7,-525.1),(44.8,-516.8),(34.2,-517.1),(34.2,-470),(34.2,-420),(34.2,-380),(34.4,-342.1),(18.75,-325.3),(18.75,-282.2),(9.85,-273),(9.85,-266)]
walk("Promenade under cover to lift",from:V3(70,0,-525.8),shelterPath,expectY:0,area:"Yagura Forecourt",worldSpace:true)
walk("Promenade under cover to rotary",from:nil,Array(shelterPath.reversed()),expectY:0,area:"-",worldSpace:true)
walk("Promenade plaza crossing",from:V3(0,0,-391),[(39,-391)],expectY:0,area:"Symbol Promenade",worldSpace:true)
walk("Promenade original approach",from:V3(50,0,-520),[(36,-517),(35.5,-470),(35.5,-420),(35.5,-380),(35.5,-345),(20,-326),(20,-283),(9.5,-272)],expectY:0,area:"Yagura Forecourt",worldSpace:true)
walk("Yagura lift approach",from:V3(9.85,0,-269),[(9.85,-237.5)],expectY:0,area:"Yagura Lift Walk",worldSpace:true)
walk("Yagura lift up to deck",from:nil,[(9.85,-234.5)],wait:4,expectY:d,area:"Yagura Lift",worldSpace:true,tolerance:0.08)
walk("Yagura lift bridge exit",from:nil,[(9.85,-227)],expectY:d,area:"Yagura Bridge Approach",worldSpace:true)
walk("Yagura lift down",from:nil,[(9.85,-234.5)],wait:4,expectY:0,area:"Yagura Lift",worldSpace:true,tolerance:0.08)
walk("Yagura lift forecourt return",from:nil,[(9.85,-270)],expectY:0,area:"Yagura Forecourt",worldSpace:true)
walk("Yagura covered escalator up",from:V3(-7.235,0,-250),[(-7.235,-245)],wait:18,expectY:d,area:"Yagura Escalator",worldSpace:true)
walk("Yagura escalator to bridge",from:nil,[(-7.235,-228)],expectY:d,area:"Yagura Bridge Approach",worldSpace:true)
walk("Yagura escalator down",from:V3(-8.565,d,-230),[(-8.565,-236)],wait:18,expectY:0,area:"Yagura Escalator",worldSpace:true)
let yaguraLanding = world.teleports.first { $0.name=="Yagura Stair Landing" }!
walk("Yagura first landing to bridge",from:yaguraLanding.pos,[(5.7,-230)],expectY:d,area:"Yagura Bridge Approach",worldSpace:true)
let stairGrips = world.prisms.filter { $0.mat == .yaguraGrip }
verify(stairGrips.count==36 && stairGrips.enumerated().allSatisfy { i,item in
    abs(item.y1-0.004-Float(i+1)*d/36)<0.001
},"Yagura 36 nosings on three flights")
let stairTubes = world.beams.filter { $0.mat == .portalRod && $0.width==0.056 &&
    $0.p0.z >= -251.01 && $0.p1.z <= -232.99 && $0.p1.z > $0.p0.z }
for side:Float in [-1,1] {
    for rise:Float in [0.74,1.055] {
        let rail = stairTubes.filter { abs($0.p0.x-1-side*6.6)<0.002 &&
            abs($0.p0.y-rise-round(($0.p0.y-rise)*3/d)*d/3)<0.002 }
        verify(rail.count==5 && abs(rail[0].p0.z+251)<0.002 && abs(rail[4].p1.y-d-rise)<0.002 &&
               zip(rail,rail.dropFirst()).allSatisfy { simd_distance($0.p1,$1.p0)<0.002 },
               "Continuous Yagura handrail "+String(side)+" at "+String(rise))
    }
}
let shaftGlass = world.prisms.filter { $0.mat == .clearPane && abs($0.y1-d-4)<0.001 &&
    $0.pts.allSatisfy { $0.x>8 && $0.x<12 && $0.y > -237 && $0.y < -232 } }
verify(shaftGlass.count==4 && shaftGlass.filter { abs($0.y0-3.69)<0.001 }.count==3,
       "Yagura lift glazed sides, front and bridge transom")
for sx:Float in [-3,3] {
    walk("Yagura tiled stair up \(sx)",from:V3(sx,0,-258),[(sx,-230)],expectY:d,area:"Yagura Bridge Approach",worldSpace:true)
    walk("Yagura tiled stair down \(sx)",from:nil,[(sx,-258)],expectY:0,area:"Yagura Forecourt",worldSpace:true)
}
for sample in [P2(-23,-149),P2(-22.8,-134),P2(-22.4,-110)] {
    let paving = world.prisms.filter { $0.mat == .paving && $0.y1 > 0.05 && $0.y1 < 0.1 }
    verify(!paving.contains { Poly.contains($0.pts,sample) } && paving.contains { Poly.contains($0.pts,sample+P2(3,0)) } && paving.contains { Poly.contains($0.pts,sample-P2(3,0)) },"Yagura pavement clears access road at "+String(sample.y))
}
walk("Yagura side street to pier",from:V3(-16,0,-120),[(-16,-157.35),(-1.85,-157.35),(-1.85,-148)],expectY:0,area:"Underpass",worldSpace:true,tolerance:0.14)
walk("Yagura planting cross path",from:V3(-16,0,-142.5),[(9,-142.5)],expectY:0,area:"Underpass",worldSpace:true,tolerance:0.15)
walk("Yagura low hedge",from:V3(-7.2,0,-157.35),[(-7.2,-152.8)],barrier:true,expectY:0,area:"Underpass",worldSpace:true)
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
let shelterFaces = world.bridgeFaces.filter { $0.4 == .yaguraFabric }
verify(shelterFaces.count==28*12*8,"Yagura fabric covers all 28 bays")
for i in 0..<28 {
    let z = Float(i)*4-229
    let section = shelterFaces.filter { abs($0.0.z-z)<0.001 }
    let peak = section.first { abs($0.0.x+7.9)<0.002 }
    let edge = section.first { abs($0.0.x+10.175)<0.002 }
    verify(abs((peak?.0.y ?? 0)-d-3.985)<0.003 && abs((edge?.0.y ?? 0)-d-3.365)<0.003,
           "Yagura transverse crown and gutter at "+String(z))
}
let skirts = world.bridgeFaces.filter { face in
    face.4 == .canopy && abs(face.0.y-d-0.066)<0.002 && abs(face.1.y-d-0.264)<0.002
}
verify(skirts.count==58*24,"Flared shoes at both edges of the bridge shelter")
let shelterStart = world.teleports.first { $0.name=="Yagura Shelter" }!
walk("Yagura shelter from outside",from:shelterStart.pos,[(-7.9,-141),(-7.9,-121)],expectY:d,area:"Yagura Bridge Approach",worldSpace:true)
let windScreens = world.bridgeFaces.filter { $0.4 == .bridgeScreen }
verify(windScreens.count == 56 && windScreens.allSatisfy { face in
    abs(face.0.x+10.13)<0.001 && abs(face.0.y-d-1.98)<0.001 && abs(face.3.z-face.0.z-1.92)<0.001
}, "Yagura twin outboard screens in all 28 vaults")
for side:Float in [-1,1] {
    let braces = world.beams.filter { $0.mat == .steel && abs($0.p0.x-0.6-side*10.931)<0.001 && abs($0.p1.y-d-1.205)<0.001 }
    verify(braces.count == 184,"Yagura continuous exterior diagonals on side \(side)")
}
walk("Yagura crossing between posts",from:V3(-7.9,d,-195),[(-7.9,-193),(-4.5,-193)],expectY:d,area:"Yagura Bridge",tolerance:0.12)
walk("Yagura outside rail",from:V3(9,d,-175),[(13,-175)],barrier:true,expectY:d,area:"Yagura Bridge")
verify(world.bridgePlanters.count == 24 && world.bridgePlanters.allSatisfy { p in
    abs(abs(p.x-0.6)-5.45)<0.01 && abs(p.y-d-0.594)<0.001
}, "Yagura planting beds on inner side of raised tile strips")
verify(world.beams.filter { $0.mat == .portalRod && $0.width==0.094 && abs($0.p1.z-$0.p0.z-115)<0.01 }.count==2,
       "Yagura two continuous round parapet rails")
verify(world.prisms.filter { $0.mat == .bridgeTile && $0.pts.count==19 }.count==4,"Yagura four rounded cable islands")
for side:Float in [-1,1] {
    for end:Float in [-1,1] {
        let x = 0.6+side*5.76, z = -175+end*33.24
        let approach = z+end*1.65
        walk("Yagura metal end housing "+String(x)+" "+String(z),from:V3(x,d,approach),[(x,z)],
             barrier:true,expectY:d,area:"Yagura Bridge Approach",worldSpace:true,tolerance:0.08)
        walk("Yagura clear around end "+String(x)+" "+String(z),from:V3(x,d,approach),
             [(x-side*1.4,approach),(x-side*1.4,z-end*1.7)],expectY:d,area:"Yagura Bridge Approach",worldSpace:true,tolerance:0.08)
    }
}
let stays = world.beams.filter { $0.mat == .stayCable }
verify(stays.count==12 && stays.allSatisfy { max($0.p0.z,$0.p1.z) < -180.1 || min($0.p0.z,$0.p1.z) > -170.7 },
       "Yagura stays clear both edges of elevated railway")
for side:Float in [-1,1] {
    let x = 0.6+5.76*side
    for direction:Float in [-1,1] {
        let z = -175+8.45*direction
        let fan = stays.filter { abs($0.p0.x-x)<0.01 && ($0.p1.z+175)*direction>0 }
        verify(fan.count==3 && fan.allSatisfy { ($0.p0.z-$0.p1.z)*direction>12 },"Three outward stays at \(x), \(z)")
        walk("Yagura mast footing \(x), \(z)",from:V3(x-side*1.55,d,z),[(x,z)],barrier:true,expectY:d,area:"Yagura Bridge",worldSpace:true,tolerance:0.05)
        let low = -175+26*direction
        walk("Yagura stay barrier \(x), \(low)",from:V3(x+side*0.88,d,low),[(x-side*0.23,low)],barrier:true,expectY:d,area:"Yagura Bridge",worldSpace:true,tolerance:0.05)
        verify((rider.pos.x-x)*side >= Player.radius+0.035,"Stop before the cable at \(x), \(low)")
    }
}
walk("Yagura crossing below plaza stays",from:V3(8.7,d,-159),[(4,-159)],expectY:d,area:"Yagura Bridge",worldSpace:true)
walk("Yagura centre across span",from:V3(0.6,d,-222),[(0.6,-149)],expectY:d,area:"Yagura Bridge")
walk("Station approach through glazed canopy", from: V3(0.8,d,-131), [(0.8,-98)], expectY:d, area:"Entrance Approach")
for x:Float in [-2.55,4.15] {
    for s:Float in [-1,1] {
        walk("Approach shoe collision \(x) \(s)",from:V3(x,d,-111.5+s*5),[(x,-111.5)],barrier:true,expectY:d,area:"Entrance Approach",worldSpace:true,tolerance:0.08)
    }
}
walk("Approach under glass",from:V3(-7.5,d,-111.5),[(8.8,-111.5)],expectY:d,area:"Entrance Approach",worldSpace:true,tolerance:0.08)
walk("Approach former footing clear",from:V3(7.05,d,-116),[(7.05,-105)],expectY:d,area:"Entrance Approach",worldSpace:true,tolerance:0.08)
let approachPanes = world.prisms.filter { $0.mat == .approachGlass }
verify(approachPanes.count==32 && approachPanes.allSatisfy {
    abs($0.y0-d-6.67)<0.002 && abs(Poly.area($0.pts)-6.405)<0.01
},"Plaza canopy two rows of sixteen glass panels")
let trestles = world.beams.filter {
    $0.mat == .portalRod && abs($0.width-0.102)<0.001 && abs($0.p0.y-d-0.48)<0.002 &&
        abs($0.p1.y-d-6.46)<0.002 && abs($0.p0.z+111.5)<3
}
for x:Float in [-2.55,4.15] {
    for z:Float in [-114.03,-108.97] {
        let chords = trestles.filter { abs($0.p0.x-x)<0.15 && abs($0.p0.z-z)<0.15 }
        verify(chords.count==3 && chords.allSatisfy { abs($0.p1.x-x)>0.74 || abs($0.p1.z-z)>1.1 },
               "Plaza canopy three splayed tubes at \(x), \(z)")
    }
}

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
let towerBeds = world.prisms.filter { $0.mat == .clippedHedge && abs($0.y0-52.85)<0.001 }
for side:Float in [-1,1] {
    let rows = towerBeds.filter { ($0.pts[0].x-0.8)*side>0 }
    var contained = true
    for row in rows {
        for v in row.pts {
            let x = abs(v.x-0.8)
            if v.y < -43.6 || v.y > -32.2 || x-v.y < 49.9 || x>37.5 { contained = false }
        }
    }
    verify(rows.count == 9 && contained,"Tower station garden clear of dining bay and guards "+String(side))
}
if let t = world.teleports.firstIndex(where:{$0.name=="Tower Garden View"}) {
    print("Tower garden startArea",t+1)
    verify(world.teleports[t].fly,"Tower garden flight")
} else { verify(false,"Tower garden menu") }
let collectors = world.towerFaces.filter { $0.4 == .thermalGlass }
verify(collectors.count == 76,"Tower solar thermal panel count")
for side:Float in [-1,1] {
    for row in 0..<7 {
        let z = -15.45 + Float(row)*3.5
        let panels = collectors.filter { ($0.0.x-0.8)*side>0 && abs(($0.0.z+$0.1.z)/2-z)<0.01 }
        var valid = panels.count == (row==4 || row==5 ? 4 : 6)
        for (a,b,c,d,_) in panels {
            if abs(a.y-b.y-0.96)>0.001 || simd_cross(b-a,c-a).y<=0 { valid = false }
            for vertex in [a,b,c,d] {
                let distance:Float = abs(vertex.x-0.8)+abs(vertex.z)
                if distance<=21 || vertex.y<=60.31 || abs(vertex.z)>=17.27 { valid = false }
            }
        }
        verify(valid,"Tower tilted collector row "+String(row)+" side "+String(side))
    }
}
if let t = world.teleports.firstIndex(where:{$0.name=="Tower Solar Collectors"}) {
    print("Tower thermal startArea",t+1)
    verify(world.teleports[t].fly,"Tower solar collector flight")
} else { verify(false,"Tower solar collector menu") }
let terraceWings = world.crownSheets.filter { $0.0.y < 57 }
verify(terraceWings.count == 16 && terraceWings.allSatisfy { a,b,c in
    a.y < c.y && simd_cross(b-a,c-a).y > 0 && abs(c.y-a.y-1.75)<0.01
},"Twin raised wings and low central gutter at each tower corner")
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
let coreCorners = world.prisms.filter { $0.mat == .shellMetal && $0.y0 == 57.47 && $0.y1 == 65.62 && $0.pts.count == 12 }
let coreFlutes = world.prisms.filter { $0.mat == .pierFrame && $0.y1 == 65.62 && $0.y0 >= 62.02 }
for sx:Float in [-1,1] {
    for sz:Float in [-1,1] {
        let centre = P2(0.8+22.4*sx,22.4*sz)
        let corners = coreCorners.filter { simd_distance($0.pts[0],centre)<8 }
        let ribs = coreFlutes.filter { simd_distance($0.pts[0],centre)<8 }
        verify(corners.count==4 && corners.allSatisfy { corner in
            abs(Poly.area(corner.pts)-0.341)<0.004 && corner.pts.allSatisfy { simd_distance($0,centre)>6.4 }
        },"Rounded lift housing returns "+String(describing:centre))
        verify(ribs.count==34 && ribs.filter { abs($0.y0-62.02)<0.001 }.count==2,
               "Paired Y panels on lift housing "+String(describing:centre))
    }
}
let crownPosts = world.prisms.filter { $0.mat == .shellMetal && $0.y0 == 52.63 && $0.y1 == 57.2 }
let crownGrilles = world.prisms.filter { $0.mat == .shellMetal && $0.y0 == 59.98 && $0.y1 == 61.43 }
let crownFascia = world.beams.filter { $0.mat == .shellMetal && $0.width == 0.43 && abs($0.p0.y-57.41)<0.01 }
for axis in [0,1] {
    for side:Float in [-1,1] {
        let origin = P2(0.8,0)
        func faceDistance(_ item:PrismItem) -> Float { (item.pts[0]-origin)[axis]*side }
        let posts = crownPosts.filter { abs(faceDistance($0)-40.1)<0.2 }
        let dividers = crownGrilles.filter { abs(faceDistance($0)-26.6)<0.1 }
        let lips = crownFascia.filter { abs(($0.p0-V3(0.8,0,0))[axis*2]*side-46.72)<0.01 }
        verify(posts.count==3 && dividers.count==31 && lips.count==2,
               "Conference roof posts, grille bays and eaves \(axis) \(side)")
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
        return abs(delta.x-delta.y*22.55/46.4)<0.002 && abs(b.p0.y-y+1.64)<0.002 &&
            abs(b.p1.z-b.p0.z)<0.002 && abs(delta.y+delta.x*22.55/46.4-5.04)<0.002
    },"Escalator mullions square to glazing "+String(side))
    let rails = world.beams.filter { b in
        b.mat == .shellMetal && abs(b.p0.z+20.9-side*1.77)<0.002 &&
        abs(b.p0.x-43.5)<0.001 && abs(b.p1.x-84.7)<0.001
    }
    verify(rails.count==5 && rails.allSatisfy { b in
        abs(b.p0.y-b.p1.y-41.2*22.55/46.4)<0.002
    },"Four rows of inclined glazing "+String(side))
}
do {
    let head = world.prisms.filter { p in
        p.pts.allSatisfy { $0.x >= 34.89 && $0.x <= 44.15 && abs($0.y+20.9) < 2.3 }
    }
    let underside = head.filter { $0.mat == .shellMetal && abs($0.y0-30.38)<0.001 }
    verify(underside.count == 15,"Five by three landing soffit panels")
    let grate = head.filter { $0.mat == .steel && abs($0.y0-28.27)<0.001 }
    verify(grate.count == 34,"Tower service cradle grating spans both frames")
    for side:Float in [-1,1] {
        let lattice = world.beams.filter { b in
            b.mat == .pierFrame && abs(b.p0.z+20.9-side*2.04)<0.001 &&
            abs(b.p0.x-43.5)<0.001 && abs(b.p1.x-44.07)<0.001
        }
        verify(lattice.count == 12 && lattice.allSatisfy { abs($0.p1.y-$0.p0.y-0.9)<0.001 },
               "Tower service frame diagonals "+String(side))
    }
}
// A non-colliding sheet can still block the view along a walkable aisle.
// Trace at eye height through the actual facade triangles on all four sides.
do {
    let skin = MeshBuilder()
    for f in world.frusta where f.outerOnly {
        skin.frustum(cx:f.cx,cz:f.cz,y0:f.y0,half0:f.half0,y1:f.y1,half1:f.half1,outerOnly:true)
    }
    // Test the indexed mesh directly. SceneKit hit tests can return no
    // intersections for an offscreen node, even on the positive control.
    let mesh = skin.geometry()
    let src = mesh.sources(for:.vertex)[0], element = mesh.elements[0]
    let vertices = src.data.withUnsafeBytes { bytes in
        (0..<src.vectorCount).map { i -> V3 in
            let offset = src.dataOffset+i*src.dataStride
            func read(_ j:Int) -> Float { bytes.loadUnaligned(fromByteOffset:offset+j*4,as:Float.self) }
            return V3(read(0),read(1),read(2))
        }
    }
    let indices: [Int] = element.data.withUnsafeBytes { raw in
        element.bytesPerIndex == 2 ? raw.bindMemory(to: UInt16.self).map(Int.init)
                                   : raw.bindMemory(to: Int32.self).map(Int.init)
    }
    func crossesCladding(_ origin:V3,_ direction:V3) -> Bool {
        for i in stride(from:0,to:indices.count,by:3) {
            let a = vertices[Int(indices[i])]
            let ab = vertices[Int(indices[i+1])]-a, ac = vertices[Int(indices[i+2])]-a
            let p = simd_cross(direction,ac), det = simd_dot(ab,p)
            if abs(det)<0.00001 { continue }
            let delta = origin-a, q = simd_cross(delta,ab)
            let u = simd_dot(delta,p)/det, v = simd_dot(direction,q)/det
            let t = simd_dot(ac,q)/det
            if u>=0 && v>=0 && u+v<=1 && t>=0 && t<=1 { return true }
        }
        return false
    }
    for s:Float in [-1,1] {
        for across in [false,true] {
            func blocked(_ depth:Float) -> Bool {
                let mid = V3(0.8+(across ? 0 : s*depth),45.13,across ? s*depth : 0)
                let ray = across ? V3(20,0,0) : V3(0,0,20)
                return crossesCladding(mid-ray/2,ray)
            }
            // A ray across the centre at the back of the recess
            // should clear the glazing, then hit the ridge above it.
            let eye = V3(0.8+(across ? 0.03 : s*32),47.18,across ? s*32 : 0.03)
            verify(!crossesCladding(eye,V3(0,3.3,0)) && crossesCladding(eye,V3(0,3.6,0)),
                   "Upper window clearance and ridge \(s) \(across)")
            verify(!blocked(29) && !blocked(31) && blocked(31.6) && blocked(41.5),
                   "7F cladding clears gallery and returns outside glazing \(s) \(across)")
        }
    }
}
for sign:Float in [-1,1] {
    let panes = world.prisms.filter { $0.mat == .sixthPane && $0.pts[0].y*sign>0 }
    let edges = panes.map { p -> (Float,Float) in
        let xs = p.pts.map { $0.x }
        return (xs.min()!,xs.max()!)
    }.sorted { $0.0<$1.0 }
    verify(edges.count==3 && abs(edges[0].0+13.9)<0.001 && abs(edges[2].1-15.5)<0.001 &&
           abs(edges[0].1-edges[1].0)<0.001 && abs(edges[1].1-edges[2].0)<0.001,
           "6F continuous inner window "+String(sign))
}
// At seated and standing eye height, keep the station vista open
// between the inner glazing and the outer curtain wall.
for x:Float in [-2.15,3.75] {
    let blocked = world.prisms.filter { item in
        guard item.y0<36.9 && item.y1>36.42 && item.mat != .clearPane && item.mat != .towerBay else { return false }
        let xs = item.pts.map { $0.x }
        return xs.min()!<x && xs.max()!>x && item.pts.allSatisfy { $0.y < -27.95 && $0.y > -28.52 }
    }
    verify(blocked.isEmpty,"6F open station sightline at "+String(x))
}
let towerGlass = world.prisms.filter { $0.mat == .towerBay }
let bayPanels = towerGlass.filter { $0.y0 < 43.55 }
let lobbyWindows = towerGlass.filter { $0.y0 >= 43.55 }
verify(lobbyWindows.count == 2 && lobbyWindows.allSatisfy {
    abs($0.y0-43.55)<0.01 && abs($0.y1-47.38)<0.01
}, "Both Conference Tower 7F lobby windows")
verify(bayPanels.count == 4 && bayPanels.allSatisfy { abs($0.y0-35.16)<0.01 && abs($0.y1-40.12)<0.01 },
       "All four Conference Tower glazing heights")
for axis in [0,1] {
    for side:Float in [-1,1] {
        let origin = P2(0.8,0)
        let target = side*28.58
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
    return abs(max(p.x,p.y)-28.27)<0.01 && max(p.x,p.y)+beam.width/2 < 28.53
},"Lower V braces fit behind the glass")
// Measure the final placement relative to the window and recessed shelf.
let bayLamps = world.prisms.filter { $0.mat == .shellMetal && $0.y0>43 && $0.y1<43.5 && $0.pts.count==24 && $0.pts.allSatisfy { $0.y < -29 && $0.y > -30.2 } }
let lampCentres = bayLamps.map { $0.pts.reduce(P2.zero,+)/24 }.sorted { $0.x < $1.x }
verify(lampCentres.count==6 && lampCentres.enumerated().allSatisfy { i,c in
    abs(c.x-(0.8+(Float(i)-2.5)*1.558))<0.005 && abs(c.y+29.6)<0.005
},"Six round fittings centred beneath the station bay")
let reflectors = world.beams.filter { $0.mat == .bayReflector }
verify(reflectors.count==6 && lampCentres.allSatisfy { c in
    reflectors.filter { reflector in
        let seat = V3(c.x,43.31,c.y)
        return simd_distance(reflector.p0,seat)<0.002 &&
            simd_distance(reflector.p1,seat+V3(0,-0.25,-0.16))<0.002 &&
            reflector.width<0.54 && reflector.height<0.25
    }.count==1
},"All six recessed reflectors seat under the coffer rings and face the station")
verify(!world.prisms.contains { p in
    p.mat != .pierFrame && p.mat != .rail && p.y0 > 44.4 && p.y1 < 45.4 && p.pts.count == 4 &&
    p.pts.allSatisfy { abs($0.x-0.8)<5 && $0.y < -31.5 && $0.y > -33 }
},"Station gallery keeps an open guard in front of the sill")
let coffers = world.prisms.filter { $0.mat == .dark && abs($0.y0-43.39)<0.002 }
verify(coffers.count==6 && lampCentres.allSatisfy { c in coffers.filter { Poly.contains($0.pts,c) }.count==1 },
       "One coffer per downlight")
do {
    // Face 0 projects towards negative Z. buildTower translates the
    // station bay by +0.8 m in X before the separate divider trims.
    let bay = world.prisms.filter { p in
        p.y0 >= 42.5 && p.y1 <= 44.22 && p.pts.count == 4 &&
        p.pts.allSatisfy { abs($0.x-0.8)<6.2 && $0.y < -29 && $0.y > -32.7 }
    }
    func layer(_ mat:Mat, _ low:Float, _ high:Float, _ back:Float, _ front:Float) -> [PrismItem] {
        bay.filter { p in
            guard p.mat == mat && abs(p.y0-low)<0.001 && abs(p.y1-high)<0.001 else { return false }
            let depths = p.pts.map { -$0.y }
            return abs(depths.min()!-back)<0.001 && abs(depths.max()!-front)<0.001
        }
    }
    let skirt = layer(.bayTrim,42.95,44.21,31.89,31.92)
    let upper = layer(.pierFrame,43.35,44.21,31.66,31.89)
    let lower = layer(.bayTrim,42.95,43.35,31.66,31.89)
    // The inclined returns are 5.99 m from the axis at the skirt lip.
    let returns:Float = (50.63-42.95)*6.17/7.91
    verify([skirt,upper,lower].allSatisfy { parts in
        guard parts.count == 1 else { return false }
        let xs = parts[0].pts.map { $0.x-0.8 }
        return xs.min()! < -returns && xs.max()! > returns
    }, "Station skirt meets both cladding returns")
    let joints = layer(.dark,42.95,44.19,31.91,31.97).map { $0.pts.reduce(P2.zero,+).x/4 }.sorted()
    let ribs = layer(.bayTrim,42.97,43.43,29.08,31.64).map { $0.pts.reduce(P2.zero,+).x/4 }.sorted()
    verify(joints.count==7 && ribs.count==7 && lampCentres.count==6 &&
           zip(joints,ribs).allSatisfy { abs($0-$1)<0.001 } &&
           lampCentres.enumerated().allSatisfy { i,c in
               abs(c.x-(joints[i]+joints[i+1])/2)<0.002
           }, "Station skirt joints align with seven coffer dividers around six lamps")
    // The lamps must clear the lip along both registered sightlines.
    for (name,eye) in [("08",V3(0.56,8.115,-117.665)),("10",V3(-34.676,7.957,-113.93))] {
        verify(reflectors.allSatisfy { lamp in
            let t = (-31.92-eye.z)/(lamp.p1.z-eye.z)
            return eye.y+(lamp.p1.y+lamp.width/2-eye.y)*t < 42.95
        },"Station lamps show below the skirt in photo "+name)
    }
}
let drapes = world.prisms.filter { $0.mat == .towerCurtain }
for side:Float in [-1,1] {
    let folds = drapes.filter { $0.pts.allSatisfy { ($0.x-0.8)*side>5.64 } }
    verify(folds.count==16 && folds.allSatisfy { fold in
        let z = fold.pts.map { $0.y }
        return z.min()! > -28.52 && z.max()! < -28.15 && z.max()!-z.min()! > 0.17
    },"Gathered station curtain behind glazing on side "+String(side))
}
verify(drapes.count==32,"Central V clear of curtains")
let transom = world.beams.filter { $0.mat == .pierFrame && abs($0.p0.y-50.44)<0.01 }
let towerOrigin = P2(0.8,0)
for axis in 0...1 {
    for side:Float in [-1,1] {
        let name = "Tower face "+String(axis)+" / "+String(side)
        let sill = world.prisms.filter { p in
            p.mat == .pierFrame && abs(p.y1-44.21)<0.002 && abs(p.y0-43.35)<0.002 &&
            p.pts.allSatisfy { ($0-towerOrigin)[axis]*side > 31.6 }
        }
        verify(sill.count==1 && sill[0].pts.allSatisfy {
            let lateral = abs(($0-towerOrigin)[1-axis])
            return lateral > 4.674 && lateral < 6.16
        },name+" upper sill supports deck inside sloping trim")
        let diagonals = world.beams.filter { b in
            b.mat == .steel && abs(b.p1.y-45.55)<0.005 &&
            abs((P2(b.p1.x,b.p1.z)-towerOrigin)[axis]-side*31.67)<0.005
        }
        let tips = diagonals.map { (P2($0.p1.x,$0.p1.z)-towerOrigin)[1-axis] }.sorted()
        verify(tips.count==2 && zip(tips,[-3.562,3.562]).allSatisfy { abs($0-$1)<0.01 },
               name+" nested frame below pointed head")
        let bars = world.prisms.filter { p in
            p.mat == .pierFrame && p.y0>45 && p.y1<49 && p.pts.allSatisfy {
                abs(($0-towerOrigin)[axis]*side-31.77)<0.06
            }
        }.sorted { $0.y0 < $1.y0 }
        let spans = bars.map { p -> Float in
            let u = p.pts.map { $0[1-axis] }
            return u.max()!-u.min()!
        }
        verify(spans.count==3 && spans[0]>spans[1] && spans[1]>spans[2],
               name+" three tapering glazing bars")
        let pair = transom.filter { beam in
            let start = P2(beam.p0.x,beam.p0.z)-towerOrigin
            return abs(start[axis]-side*31.8)<0.01 && abs(start[1-axis])<0.01
        }
        let ends = pair.map { (P2($0.p1.x,$0.p1.z)-towerOrigin)[1-axis] }.sorted()
        verify(pair.count==2 && abs(ends[0]+3.816)<0.01 && abs(ends[1]-3.816)<0.01 &&
               pair.allSatisfy { abs($0.p1.y-45.55)<0.01 },name+" pointed window head")
        for (h,depth,span):(Float,Float,Float) in [(36,29.73,19.88),(44.35,32.62,9.348)] {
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
let soffitRails = world.beams.filter { $0.mat == .shellMetal && abs($0.p0.y-33.426)<0.001 }
verify(soffitRails.count==8 && soffitRails.allSatisfy { b in
    let a = abs(P2(b.p0.x,b.p0.z)-towerOrigin)
    let end = abs(P2(b.p1.x,b.p1.z)-towerOrigin)
    return abs(max(a.x,a.y)-5.96)<0.002 && abs(min(a.x,a.y)-0.079)<0.002 &&
           abs(max(end.x,end.y)-29.1)<0.002 && abs(simd_distance(b.p0,b.p1)-23.14)<0.002
},"Paired soffit lips start beyond the four diamond tips")
for (height,mat) in [(Float(33.318),Mat.pierFrame),(33.404,.dark)] {
    let bars = world.beams.filter { $0.mat==mat && abs($0.p0.y-height)<0.001 && abs(simd_distance($0.p0,$0.p1)-5.82)<0.001 }
    verify(bars.count==7,"Tower six grille openings at "+String(height))
}
verify(world.airOutlets.filter { $0.radius==0.284 && $0.center.y==11.44 }.count==228,"West loading wall grouped registers")
let capsEast = world.prisms.filter { $0.mat == .pierFrame && abs($0.y0-11.928)<0.001 && abs($0.y1-12.326)<0.001 }
verify(capsEast.count==144 && world.eastBanks.allSatisfy { bank in
    let face = bank.point(bank.a,11.77).z+bank.facing*0.0265
    return capsEast.filter { p in
        let mid = (p.pts[0]+p.pts[2])*0.5
        return mid.x>bank.a && mid.x<bank.b && abs(mid.y-face)<0.002
    }.count==6
},"East paired jet fascia "+String(capsEast.count))
let soffitEdges = world.beams.filter { $0.mat == .pierFrame && abs($0.p0.y-33.445)<0.001 }
verify(soffitEdges.count==8 && soffitEdges.allSatisfy {
    abs(simd_distance($0.p0,$0.p1)-17.65)<0.002
},"Eight channels between the tower returns and ceiling sheets")
let ceilingView = world.teleports.first { $0.name=="Tower Ceiling Panels" }!
walk("Tower panels back along plaza",from:ceilingView.pos,[(0.8,-41)],expectY:d,area:"Entrance Plaza",worldSpace:true)
// Work directly in registered site coordinates. The four east-facing
// vestibules have unequal depths because the shafts sit off centre.
for sx:Float in [-1,1] {
    for sz:Float in [-1,1] {
        let x = 0.8+23.5*sx, z = 22.4*sz
        let label = "Tower pier \(Int(sx)),\(Int(sz))"
        let center = P2(x,23.5*sz)
        let pipes = world.prisms.filter { p in
            p.mat == .pierRiser && simd_distance(p.pts[0],center)<10
        }
        for normal in [P2(0,-1),P2(1,0),P2(0,1),P2(-1,0)] {
            let foot = normal.x == 1 ? d+3.56 : d
            let row = pipes.filter { p in
                let offset = p.pts.reduce(P2.zero,+)/Float(p.pts.count)-center
                return abs(simd_dot(offset,normal)-6.85)<0.002
            }
            let positions = row.map { p in
                simd_dot(p.pts.reduce(P2.zero,+)/Float(p.pts.count)-center,P2(normal.y,normal.x))
            }.sorted()
            let expected:[Float] = [-6.4,-5.86,-5.32,5.32,5.86,6.4]
            verify(row.count==6 && zip(positions,expected).allSatisfy { abs($0-$1)<0.002 } &&
                   row.allSatisfy { abs($0.y0-foot)<0.002 && abs($0.y1-TowerPierGrid.top)<0.002 },
                   label+" risers flank braces and clear lift lobby "+String(describing:normal))
        }
        let braces = world.beams.filter { b in
            let start = abs(P2(b.p0.x,b.p0.z)-center)
            let end = abs(P2(b.p1.x,b.p1.z)-center)
            return b.mat == .pierWeb && abs(b.width-0.265)<0.001 &&
                max(start.x,start.y)<7.1 && max(end.x,end.y)<7.1 && b.p0.y > d && b.p1.y < 27.3
        }
        verify(braces.count == 16,label+" two continuous diagonals per half on all four faces")
        verify(braces.count == 16 && braces.allSatisfy { b in
            let delta = b.p1-b.p0
            let projected = b.height*simd_length(P2(delta.x,delta.z))/simd_length(delta)
            return abs(projected-0.86)<0.002
        },label+" painted web width normal to the diagonal")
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
let tenantBoards = world.signs.filter { $0.text == "7-Eleven pier" }
let tenantY = d+4*TowerPierGrid.pitch
verify(tenantBoards.count == 2 && tenantBoards.allSatisfy { $0.width == 4.87 && $0.height == 1.82 } &&
       tenantBoards.contains { simd_distance($0.pos,V3(24.3,tenantY,-31.58)) < 0.005 && abs($0.yaw-Float.pi) < 0.001 } &&
       tenantBoards.contains { simd_distance($0.pos,V3(16.22,tenantY,-23.5)) < 0.005 && abs($0.yaw+Float.pi/2) < 0.001 },
       "Station and inward tenant boards share the fourth rail on the same pier")
do {
    let fifth = d+5*TowerPierGrid.pitch
    let parts = world.prisms.filter { p in
        p.y0 >= fifth && p.y1 < fifth+0.61 && p.pts.count == 4 &&
        abs(p.pts[0].y+31)<0.8 && abs(p.pts[0].x)<30
    }
    func positions(_ mat:Mat,_ low:Float,_ high:Float,_ z:Float) -> [Float] {
        parts.compactMap { p -> Float? in
            guard p.mat == mat && abs(p.y0-fifth-low)<0.002 && abs(p.y1-fifth-high)<0.002 else { return nil }
            let mid = p.pts.reduce(P2.zero,+)/4
            return abs(mid.y-z)<0.002 ? mid.x : nil
        }.sorted()
    }
    let slots = positions(.shellMetal,0.465,0.535,-30.825)
    let mounts = positions(.dark,0.41,0.60,-30.75)
    let expected:[Float] = [-27.35,-24.25,-21.15,-18.05,19.65,22.75,25.85,28.95]
    verify(slots.count == 8 && mounts.count == 8 && expected.indices.allSatisfy { i in
        abs(slots[i]-expected[i])<0.005 && abs(mounts[i]-slots[i])<0.002
    },"Four inset slots aligned with their fifth-rail mounts on each station pier")
    let clips = positions(.pierFrame,0.10,0.23,-31.55)
    verify(clips.count == 2 && abs(clips[0]-23.49)<0.005 && abs(clips[1]-25.11)<0.005,
           "Two clips above the station-facing tenant board")
}
for centre:Float in [-22.7,24.3] {
    let row = d+8*TowerPierGrid.pitch
    let fittings = world.beams.filter { b in
        b.mat == .dark && abs(b.width-0.69)<0.001 && abs(b.p0.z+31.49)<0.005 &&
        abs(b.p0.y-row-0.10)<0.005 && abs(b.p0.x-centre)<2
    }
    verify(fittings.count == 3 && fittings.allSatisfy { $0.p1.y > $0.p0.y && $0.p1.z < $0.p0.z },
           "Three inclined fittings above station-side eighth rail "+String(centre))
    let panes = world.beams.filter { $0.mat == .shellMetal && $0.width == 0.535 && abs($0.p0.x-centre)<2 }
    verify(fittings.allSatisfy { unit in
        panes.filter { abs($0.p0.x-unit.p0.x)<0.001 && $0.p0.z<unit.p0.z && $0.p1.z>unit.p1.z }.count == 2
    },"Paired lens covers on each station fixture "+String(centre))
}
let parkVolumes = world.prisms.filter { Poly.contains($0.pts,P2(100,-310)) && $0.y1>10 }
verify(parkVolumes.contains { $0.y1==89.5 } && parkVolumes.contains { $0.y1==70.9 && $0.mat == .parkCladding && SceneBuilder.SkylineBlock($0) != nil },"Ariake Park hotel core and curved guest wing")
verify(world.prisms.filter { Poly.contains($0.pts,P2(178,-319)) }.map(\.y1).max()==38.7,"Ariake Park office roof")
verify(world.prisms.filter { Poly.contains($0.pts,P2(80,-334)) }.map(\.y1).max()==15.45,"Ariake Park forecourt podium clears hotel windows")
walk("Ariake Park access to promenade",from:V3(69,0,-352),[(34.2,-352),(20,-333)],expectY:0,area:"Symbol Promenade",worldSpace:true)
let cityShells = world.cityExteriors
verify(cityShells.count==26 && Set(cityShells.map { $0.id }).count==26,"26 distinct PLATEAU exteriors")
let cityFaces = cityShells.flatMap { $0.faces }.reduce(0) { $0+$1.count/3 }
verify(cityFaces==17811 && cityShells.allSatisfy { $0.valid },"LOD2 walls, roofs and rooftop plant")
let cityFootprints = cityShells.filter { $0.kind != "tft" }.flatMap { $0.footprints }
verify(cityFootprints.count==40 && cityFootprints.allSatisfy { outline in
    world.solids.contains { $0.y0==0 && $0.y1>19 && $0.pts == outline }
},"Closed PLATEAU ground footprints block entry outside TFT")
let cityVolumes = cityShells.flatMap { $0.reflectionVolumes }
verify(cityVolumes.compactMap(SceneBuilder.SkylineBlock.init).count==27,"Station and distant pier reflection volumes")
if let pair = cityShells.first(where: { $0.kind=="frontier" }) {
    let heights = pair.reflectionVolumes.map { $0.y1 }.sorted()
    verify(heights.count==2 && abs(heights[0]-81.10)<0.4 && abs(heights[1]-115.98)<0.4,
           "Ariake Frontier two stepped wall heights "+String(describing:heights))
    verify(pair.footprints.contains { Poly.contains($0,P2(-70,-224)) && Poly.contains($0,P2(-71,-311)) },
           "Frontier wings face Symbol Promenade")
}
let channelPair = cityShells.filter { $0.kind=="channelTower" }
let channelHeights = channelPair.flatMap { $0.reflectionVolumes }.map { $0.y1 }.sorted()
verify(channelHeights.count==2 && abs(channelHeights[0]-102.97)<0.02 && abs(channelHeights[1]-106.37)<0.02,
       "Channel tower separate wall crowns "+String(describing:channelHeights))
let channelBase = cityShells.first { $0.kind=="channelBase" }
verify(channelBase?.footprints.count==8 && channelBase?.vertices.map({$0.y}).max()==19.92,
       "Eight low podium footprints beneath the two towers")
// Only wall faces define the two shafts. A rooftop installation spans
// both wings, and must survive the import separately from the walls.
let highWings = channelPair.map { building -> [Float] in
    let vertices = building.vertices
    return building.faces[0].map { vertices[$0] }.filter { $0.y>65 }.map { $0.z }
}
let bridgeRoof = channelPair.flatMap { building -> [V3] in
    let vertices = building.vertices
    return building.faces[2].map { vertices[$0] }.filter { $0.z > -295 && $0.z < -279 }
}
verify(bridgeRoof.count==192 && bridgeRoof.allSatisfy { $0.y>=100.36 && $0.y<=102 },
       "Channel bridge rooftop metal spans the two shafts")
verify(highWings.count==2 && highWings.contains { ($0.max() ?? 0) < -295 } &&
       highWings.contains { ($0.min() ?? -400) > -279 },"Distinct channel tower shafts below the bridge")
let enclosedSpan = world.prisms.filter {
    $0.mat == .channelTower && Poly.contains($0.pts,P2(-596,-287))
}
verify(enclosedSpan.contains { abs($0.y1-96.58)<0.02 && $0.y0>=75 && $0.y0<=85 },
       "Enclosed high bridge meets underside of the roof cap")
let pierStakes = world.beams.filter {
    $0.mat == .pierTimber && $0.p0.x > -132.6 && $0.p0.x < -123 &&
    $0.p0.z>124 && $0.p0.z<368 && $0.p0.y<1.7 && $0.p1.y>1.6
}
verify(pierStakes.count>=9 && pierStakes.count%3==0,
       "Tripods on the planted banks "+String(pierStakes.count))
let quayCaps = world.prisms.filter { $0.mat == .rescueWhite && $0.y0==0.64 && $0.y1==0.77 && $0.pts.allSatisfy { $0.x < -145 } }
let channelGirders = world.beams.filter { $0.mat == .guideway && $0.p0.y==3.16 && $0.width==0.62 && $0.height==1.64 }
verify(quayCaps.count==3 && channelGirders.count==4,"Three quay edges and twin channel road decks")
let skylineMats: Set<Mat> = [.skylineTower,.skylineBrick,.skylineOffice]
let skylineTowers = world.prisms.filter { skylineMats.contains($0.mat) }
let skylineCrowns = [(P2(-1042,-738.5),118.3),(P2(-985,-738.5),118.3)] as [(P2,Float)]
verify(skylineCrowns.allSatisfy { at, top in
    skylineTowers.filter { Poly.contains($0.pts,at) }.map(\.y1).max()==top
},"Paired brick towers at the ends of their mapped podium")
let skylineSolids = world.solids.filter { solid in
    solid.y0==0 && solid.y1>=22 && solid.pts.allSatisfy { $0.x < -400 } &&
        skylineTowers.contains { $0.y0==0 && $0.y1>=22 && Poly.contains(solid.pts,($0.pts.reduce(P2(0,0),+))/Float($0.pts.count)) }
}
verify(skylineSolids.count==9,"Nine mapped Daiba outlines stay closed "+String(skylineSolids.count))
let wasteStackFaces = world.bridgeFaces.filter { $0.4 == .canopy && max($0.0.y,$0.2.y)==140 }
verify(wasteStackFaces.count==6 && wasteStackFaces.allSatisfy {
    $0.0.x < -600 && $0.0.x > -630 && $0.0.z < -698 && $0.0.z > -723
},"Twisted incineration stack stands on its aerial footprint")
verify(!cityFootprints.contains { outline in
    skylineTowers.contains { Poly.contains(outline,($0.pts.reduce(P2(0,0),+))/Float($0.pts.count)) }
},"Distant towers stay outside the PLATEAU footprints")
let cityTowers = world.prisms.filter { ($0.mat == .cityGlass || $0.mat == .cityConcrete || $0.mat == .parkCladding) && $0.y1>21 }
for anchor in [P2(-595,-221),P2(-305,-273),P2(-310,-510),P2(-223,-510),P2(-224,-456),P2(-184,-443)] {
    verify(!cityTowers.contains { Poly.contains($0.pts,anchor) },"No old city extrusion at "+String(describing:anchor))
}
let skylineBlocks = cityTowers.compactMap(SceneBuilder.SkylineBlock.init)
verify(skylineBlocks.count==cityTowers.count && skylineBlocks.count+cityVolumes.count>=31,
       "Tall city buildings included in pier reflections")
verify(zip(cityTowers,skylineBlocks).allSatisfy { tower, block in
    let u = block.axis, v = P2(-u.y,u.x)
    return abs(simd_length(u)-1)<0.001 && block.roof==tower.y1 && block.base==tower.y0 &&
        tower.pts.allSatisfy { point in
            let delta = point-block.center
            return abs(simd_dot(delta,u))<=block.halfSize.x+0.001 &&
                   abs(simd_dot(delta,v))<=block.halfSize.y+0.001
        }
},"Reflected skyline bounds contain mapped footprint and match elevations")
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
let plazaCaps = world.beams.filter { $0.mat == .plazaChrome && abs($0.width-0.105)<0.001 }
let plazaSupports = world.beams.filter { $0.mat == .plazaChrome && abs($0.width-0.075)<0.001 }
verify(plazaCaps.count==12 && world.plazaScreens.allSatisfy { screen in
    let rise = V3(0,0.058,0)
    return plazaCaps.contains { simd_distance($0.p0,screen.3+rise)<0.001 && simd_distance($0.p1,screen.2+rise)<0.001 }
},"Rounded caps follow all twelve well edges")
let cornerPairs = plazaSupports.filter { b in
    abs(simd_length(P2(b.p1.x-b.p0.x,b.p1.z-b.p0.z))-0.53)<0.002
}
verify(cornerPairs.count==16,"Two extra shafts at each acute well corner")
for edge in world.plazaScreens where simd_distance(edge.3,edge.0)>1.4 {
    let tip = P2(edge.3.x,edge.3.z)
    let out = simd_normalize(tip-P2(edge.0.x,edge.0.z))
    let feet = cornerPairs.map { P2($0.p0.x,$0.p0.z) }.filter { simd_distance($0,tip+out*0.72)<0.13 }
    verify(feet.count==2 && abs(simd_distance(feet[0],feet[1])-0.244)<0.002,
           "Matched struts beyond corner tile at "+String(describing:tip))
    let start = tip+out*2
    walk("Acute well corner "+String(describing:tip),from:V3(start.x,d,start.y),[(tip.x,tip.y)],
         barrier:true,expectY:d,area:"Entrance Approach",worldSpace:true,tolerance:0.08)
}
let plazaCovers = world.bridgeFaces.filter { $0.4 == .plazaMitre }
verify(plazaCovers.count==24 && plazaCovers.allSatisfy { cover in
    plazaCovers.contains { other in
        simd_distance(cover.0,other.0)<0.001 && simd_distance(cover.3,other.3)<0.001 &&
        simd_distance(cover.1,other.1)>0.1
    }
},"Both halves of all twelve folded light well corners meet")
let rimSockets = world.beams.filter { $0.mat == .plazaChrome && abs($0.width-0.09)<0.001 &&
    abs($0.p0.y-d-0.968)<0.001 }
verify(rimSockets.count==plazaSupports.count && rimSockets.allSatisfy { socket in
    world.plazaScreens.contains { edge in
        let normal = simd_normalize(simd_cross(edge.1-edge.0,edge.3-edge.0))
        let onPlane = simd_dot(socket.p0-edge.0,normal)*simd_dot(socket.p1-edge.0,normal)<0
        let along = simd_dot(socket.p0-edge.3,simd_normalize(edge.2-edge.3))
        return onPlane && along>0 && along<simd_distance(edge.3,edge.2)
    }
},"Every light well support socket crosses its inclined screen")
let wellTies = world.beams.filter { $0.mat == .plazaChrome && abs($0.width-0.024)<0.0001 && abs($0.p0.y-d-0.22)<0.001 }
for edge in world.plazaScreens {
    let normal = simd_normalize(simd_cross(edge.1-edge.0,edge.3-edge.0))
    let along = simd_normalize(edge.2-edge.3)
    let span = simd_distance(edge.2,edge.3)
    let matches = wellTies.filter { tie in
        let station = simd_dot((tie.p0+tie.p1)*0.5-edge.3,along)
        return station>0 && station<span && abs(tie.p1.y-d-1.24)<0.001 &&
            abs(abs(simd_dot(tie.p0-edge.0,normal))-0.05025)<0.001 &&
            abs(abs(simd_dot(tie.p1-edge.0,normal))-0.05025)<0.001
    }
    verify(matches.count==Int((span/1.34).rounded()),"Light well diagonal ties behind each panel at "+String(describing:edge.0))
}
let plazaWide = world.teleports.first { $0.name=="Plaza Wide Angle" }!
let stationLens = world.teleports.first { $0.name=="Tower Station View" }!
verify(plazaWide.fieldOfView==84 && !plazaWide.fly && world.teleports.filter { $0.fieldOfView > 60 }.count==1,
       "Only the plaza comparison uses the wide lens")
print("Station bay startArea",world.teleports.firstIndex { $0.name=="Tower Station Glass" }!+1)
let glassLens = world.teleports.first { $0.name=="Tower Station Glass" }!
let axisLens = world.teleports.first { $0.name=="Tower Plaza Axis" }!
verify(stationLens.fieldOfView==36 && !stationLens.fly && glassLens.fieldOfView==15 && !glassLens.fly &&
       axisLens.fieldOfView==47 && !axisLens.fly && world.teleports.filter { $0.fieldOfView < 60 }.count==3,
       "Only the station overview, plaza axis and glazing detail use narrow lenses")
walk("Station view to plaza canopy",from:stationLens.pos,[(0.8,-150),(0.8,-124)],expectY:d,area:"Yagura Bridge Approach",worldSpace:true)
walk("Wide plaza view through the central lane",from:plazaWide.pos,[(0.8,-70.2),(0.8,-41)],expectY:d,area:"Entrance Plaza",worldSpace:true)
let wellView = world.teleports.first { $0.name=="Plaza Light Wells" }!
walk("Light wells to central cross aisle",from:wellView.pos,[(0.8,-85),(0.8,-70.2)],expectY:d,area:"Entrance Approach",worldSpace:true)
for cap in plazaCaps {
    let axis = simd_normalize(cap.p1-cap.p0)
    let length = simd_distance(cap.p1,cap.p0)
    let shafts = plazaSupports.filter { post in
        let t = simd_dot(post.p0-cap.p0,axis)
        let separation = simd_length(P2(post.p0.x,post.p0.z)-P2(cap.p0.x,cap.p0.z)-P2(axis.x,axis.z)*t)
        return t>0 && t<length && abs(separation-0.35)<0.004
    }
    verify(shafts.count==2*Int((length/1.72).rounded()) && shafts.allSatisfy { post in
        let delta = post.p1-post.p0
        return abs(delta.y-0.958)<0.001 && abs(simd_length(P2(delta.x,delta.z))-0.289)<0.001
    },"Paired sloping supports along plaza rim at \(cap.p0)")
}
for z:Float in [-111.5,-70.2] {
    verify(world.prisms.filter { $0.mat == .plazaInlay && abs($0.y1-d-0.04)<0.001 &&
        Poly.contains($0.pts,P2(0.8,z)) && abs(Poly.area($0.pts)-34.81)<0.01 }.count==1,
           "Plaza inset square at \(z)")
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
let planterWood = world.prisms.filter { $0.mat == .planterSlat }
let soilBeds = world.prisms.filter { $0.mat == .planterSoil }
for i in 0..<7 {
    let z = -69+Float(i)*4.45
    let boards = planterWood.filter { abs($0.pts[0].y-z)<1.2 }
    let seats = boards.filter { abs($0.y1-d-0.45)<0.001 }
    verify(boards.count==62 && seats.count==6 && soilBeds.contains { abs($0.pts[0].y-z)<0.9 } &&
           world.plazaTrees.contains { simd_distance($0,V3(47.6,d+1.05,z))<0.001 },
           "Plaza planter "+String(i+1)+" has a tree, soil, wraparound boards and six seat slats")
}
walk("Plaza between benches",from:V3(44,d,-66.775),[(48.8,-66.775)],expectY:d,area:"Entrance Approach",worldSpace:true)
walk("Plaza behind seats",from:V3(48.8,d,-72),[(48.8,-68),(49.45,-67),(49.45,-43),(48.7,-42)],expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Display base",from:V3(36,d,-48),[(36,-38)],barrier:true,expectY:d,area:"Entrance Plaza",worldSpace:true)
walk("Around display to plaza",from:V3(27,d,-60),[(27,-46),(29,-46),(29,-36),(36,-36)],expectY:d,area:"Entrance Plaza",worldSpace:true)
let southStop = world.teleports.first { $0.name == "South Halls Walkway" }!
print("South walkway startArea",world.teleports.firstIndex { $0.name=="South Halls Walkway" }!+1)
let southAprons = world.prisms.filter { $0.mat == .walkwayLanding }
verify(southAprons.count==12 && southAprons.allSatisfy { abs($0.y1-d-0.067)<0.001 },
       "South six lanes have flush ribbed plates at both ends")
let blades = world.beams.filter { $0.mat == .steel && abs($0.p0.x+102.785)<0.001 && abs($0.p1.x+102.405)<0.001 }
verify(blades.count==1560 && blades.allSatisfy { $0.p0.y>d+2.94 },"South recessed ceiling blades clear head height")
for start:Float in [66.3,110.3,154.3] {
    for lane:Float in [-1,1] {
        for side:Float in [-1,1] {
            let p = P2(-102.6+lane*0.665+side*0.49,start+10)
            verify(world.prisms.contains { $0.mat == .safetyYellow && $0.y0>d+0.068 && Poly.contains($0.pts,p) },
                   "South yellow edge above moving surface at \(p)")
        }
    }
}
walk("South full window aisle toward reception",from:V3(-105.6,d,42),[(-105.6,207)],expectY:d,area:"Connecting Corridor",worldSpace:true)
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
let plazaBackstays = world.beams.filter { b in
    b.mat == .steel && b.p0.y == 26.1 && b.p1.y == 14.4 && b.p0.x == b.p1.x &&
    b.p0.x >= 39 && b.p0.x <= 94 && b.p0.z-b.width/2 > -19.15 && b.p1.z+b.width/2 < -15.8
}
verify(plazaBackstays.count == 7,"Six plaza bays clear the Reception roof and escalator opening")
// Registered station elevation, 1280 x 800. Check nodes as well as the
// clearance so moving the chord in front of the escalator cannot pass.
do {
    let nodes = plazaBackstays.sorted { $0.p0.x < $1.p0.x }
    let view = world.teleports.first { $0.name=="Conference Tower Elevation" }!
    let focal:Float = 400/tan(Float.pi/6)
    var aligned = nodes.count==7
    for (beam,target) in zip(nodes,[Float(324),249,174]) {
        let p = beam.p0-view.pos-V3(0,Player.eye,0)
        let depth = cos(view.pitch)*p.z + sin(view.pitch)*p.y
        let px = 640-focal*p.x/depth
        let py = 400-focal*(cos(view.pitch)*p.y-sin(view.pitch)*p.z)/depth
        aligned = aligned && abs(px-target)<4 && abs(py-448)<4
    }
    verify(aligned,"Entrance truss nodes align with station photo")
}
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
if let roofView = world.teleports.first(where:{$0.name=="Event Plaza Roof"}) {
    let target = V3(-66.315,22.81,0)-roofView.pos-V3(0,Player.eye,0)
    let dir = V3(-sin(roofView.yaw)*cos(roofView.pitch),sin(roofView.pitch),-cos(roofView.yaw)*cos(roofView.pitch))
    verify(roofView.fly && simd_dot(dir,simd_normalize(target))>0.9999,"Event Plaza Roof looks at ridge")
} else { verify(false,"Event Plaza Roof shortcut") }
let towerPanels = world.bridgeFaces.filter { $0.4 == .eventPanel }
for (center,rim,count) in [(P2(-92.65,-21.1),Float(17.76),316),(P2(-92.65,21.1),17.76,228),(P2(-49,-21.34),17.42,188)] {
    let panels = towerPanels.filter { simd_distance(P2($0.0.x,$0.0.z),center)<5 }
    verify(panels.count==count && panels.allSatisfy { face in
        face.2.y<=rim-0.064 && face.2.y>face.0.y && simd_distance(face.0,face.1)>0.33
    },"Event Plaza panel grid "+String(describing:center)+" panels "+String(panels.count))
    let lips = world.prisms.filter { p in
        p.mat == .canopy && abs(p.y1-rim)<0.001 && simd_distance(p.pts[0],center)<5
    }
    let well = world.prisms.filter { p in
        p.y1>rim-1.19 && p.y0<rim+0.01 && Poly.contains(p.pts,center)
    }
    verify(lips.count==4 && well.contains { $0.mat == .dark && abs($0.y1-(rim-1.14))<0.002 } &&
        well.allSatisfy { $0.y1<=rim-0.6 },"Event Plaza open coping and recessed hatch "+String(describing:center))
}
walk("West service housing from aisle",from:V3(-91,d,13),[(-91,20)],barrier:true,expectY:d,area:"Event Plaza",worldSpace:true)
let eventColumns = world.solids.filter { s in
    let c = (s.lo+s.hi)/2
    return abs(abs(c.y)-11.7)<0.01 && c.x < -32 && c.x > -89 && abs(s.y0-d)<0.01 &&
        abs(s.y1-(c.x < -46 ? 18.06 : d+5.5))<0.01
}
verify(eventColumns.count == 14,"Event Plaza five raised and two low column pairs")
let eventPaving = world.prisms.filter { $0.mat == .eventStone }
for q in [P2(-54,0),P2(-91,0),P2(-103,0),P2(-103,13),P2(-103,26.8)] {
    verify(eventPaving.contains { abs($0.y1-d-0.024)<0.001 && Poly.contains($0.pts,q) } &&
           !world.prisms.contains { $0.mat == .triPaving && Poly.contains($0.pts,q) },
           "Outdoor stone up to waterfront doors "+String(describing:q))
}
verify(world.prisms.contains { $0.mat == .triPaving && Poly.contains($0.pts,P2(-103,28)) },
       "Indoor pattern beyond terrace doors")
if let index = world.teleports.firstIndex(where:{$0.name=="Waterfront Terrace"}) {
    print("Waterfront Terrace startArea",index+1)
    walk("Terrace photo point to waterfront",from:world.teleports[index].pos,[(-92,0),(-103,0)],expectY:d,area:"Waterfront Terrace",worldSpace:true)
}
for side:Float in [-1,1] {
    let sheets = world.beams.filter { b in
        b.mat == .clearPane && abs(b.p1.z-12.95*side)<0.01 && abs(b.p0.x+66.315)<0.01
    }
    verify(sheets.count==1 && sheets.allSatisfy {
        abs($0.width-39.53)<0.01 && abs($0.p1.y-18.78)<0.01 && abs($0.p0.y-22.81)<0.01
    },"Event Plaza glazed extent and 4.03 m rise "+String(side))
    let steel = world.beams.filter { $0.mat == .steel && abs($0.p0.y-26.65)<0.01 && abs($0.p0.z-18.36*side)<0.01 }
    for i in 0..<4 {
        let apex = V3(-80.415+Float(i)*9.4,26.65,18.36*side)
        let web = world.beams.filter { $0.mat == .steel && simd_distance($0.p1,apex)<0.01 }
        let ties = steel.filter { simd_distance($0.p0,apex)<0.01 }
        var attached = true
        for x in [apex.x-4.7,apex.x+4.7] {
            let foot = V3(x,18.78,12.95*side)
            let top = V3(x,22.81,0)
            if !web.contains(where:{ simd_distance($0.p0,foot)<0.01 }) ||
               !ties.contains(where:{ simd_distance($0.p1,top)<0.01 }) { attached = false }
        }
        verify(attached,"Event Plaza eave and ridge web "+String(describing:apex))
    }
    let rails = steel.filter { abs($0.p1.y-26.65)<0.01 }
    let length = rails.reduce(Float.zero) { $0+abs($1.p1.x-$1.p0.x) }
    verify(rails.count==5 && abs(length-37.6)<0.01,"Continuous Event Plaza high chord "+String(side))
    for x:Float in [-85.115,-47.515] {
        let tip = V3(x,26.65,side*18.36)
        let ends = steel.filter { simd_distance($0.p0,tip)<0.01 }
        verify(ends.contains { simd_distance($0.p1,V3(x,18.78,side*12.95))<0.01 } &&
               ends.contains { simd_distance($0.p1,V3(x,22.81,0))<0.01 },
               "Event Plaza gable end braces "+String(describing:tip))
    }
}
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
walk("North plaza to store entrance",from:eventNorth.pos,[(-57,-32),(-76.3,-32),(-76.3,-14.5),(-64.8,-14.5),(-64.8,-20)],expectY:d,area:"7-Eleven",worldSpace:true,tolerance:0.12)
let cafeSeats = world.prisms.filter { part in
    guard part.mat == .velour, let a = part.pts.first,
          (-88 ... -51).contains(a.x), (12...25).contains(a.y) else { return false }
    return abs(part.y0-d-0.43)<0.001 || abs(part.y0-d-0.68)<0.001
}
verify(cafeSeats.count == 101,"Event Plaza café seats including counter \(cafeSeats.count)")
for x:Float in [-83.8,-74.4,-65] {
    walk("Coffee entrance \(x)",from:V3(x,d,6),[(x,20.24)],expectY:d,area:"Tully’s Coffee",worldSpace:true,tolerance:0.15)
    walk("Coffee return \(x)",from:nil,[(x,6)],expectY:d,area:"Event Plaza",worldSpace:true)
}
walk("Café service from shop",from:V3(-64.8,d,-18.5),[(-64.8,-10),(-65,15),(-65,21.42)],expectY:d,area:"Tully’s Coffee",worldSpace:true,tolerance:0.13)
walk("Café counter collision",from:nil,[(-65,23)],barrier:true,expectY:d,area:"Tully’s Coffee",worldSpace:true)
walk("Café cross aisle",from:V3(-65,d,20.24),[(-83.8,20.24),(-83.8,24)],expectY:d,area:"Tully’s Coffee",worldSpace:true,tolerance:0.11)
walk("Café seating collision",from:V3(-74.4,d,18.75),[(-72.05,18.75)],barrier:true,expectY:d,area:"Tully’s Coffee",worldSpace:true)
walk("Café covered aisle",from:V3(-53,d,14.52),[(-87.9,14.52)],expectY:d,area:"Event Plaza",worldSpace:true,tolerance:0.12)
walk("Event Plaza to South corridor",from:eventStop.pos,[(-93,0),(-102,0),(-103.6,13),(-103.6,41)],expectY:d,area:"Connecting Corridor",worldSpace:true)
let cornerPlants = world.terracePlants.filter { $0.x < -98.4 }
verify(cornerPlants.count == 15 && cornerPlants.allSatisfy {
    (-105.62 ... -98.4).contains($0.x) && abs($0.z+11.96)<0.02 && abs($0.y-d-0.77)<0.02
}, "Terrace return planter stays within curb")
let returnPlants = world.terracePlants.filter { $0.y > d+0.72 && $0.x >= -98.4 }
verify(returnPlants.count == 24 && returnPlants.allSatisfy { p in
    (abs(p.x+98.25)<0.01 && (-17.27 ... -11.5).contains(p.z)) ||
    (abs(p.z+16.84)<0.01 && (-98.25 ... -95.64).contains(p.x))
}, "Waterfront return follows both legs of parapet")
let stairPlants = world.terracePlants.filter { $0.y <= d+0.72 }
verify(!stairPlants.isEmpty && stairPlants.allSatisfy { p in
    p.x < -91.5 && p.x > -98 && abs(p.z) > 6.9 && abs(p.z) < 17.65
}, "Terrace greenery clear of central opening")
verify(world.terraceRoof.count == 22,"Terrace canopy panels")
let terrace = world.areas.first { $0.name == "Waterfront Terrace" }!
verify(!world.trees.contains { Poly.contains(terrace.pts,$0) },"No street trees through waterfront terrace")
for z:Float in [-11.42,-5.8,3.2,12.2,21.2] {
    verify(world.solids.contains { s in
        s.pts.count==4 && s.y0==0 && s.y1>=d-1.25 && Poly.contains(s.pts,P2(-98,z))
    },"Waterfront square support at "+String(z))
}
walk("Waterfront planted corner",from:V3(-102,d,-8),[(-102,-13)],barrier:true,expectY:d,area:"Waterfront Terrace",worldSpace:true)
walk("Waterfront clear terrace edge",from:V3(-104,d,-9),[(-104,21)],expectY:d,area:"Waterfront Terrace",worldSpace:true)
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
    (($0.mat == .canopy || $0.mat == .truss) && $0.y0 > d+3.2 && $0.y0 < d+3.45) ||
    ([.u11Ceiling,.u11Cladding,.light].contains($0.mat) && $0.pts[0].x < -126 && $0.y0 > d+3.5 && $0.y0 < d+4.6)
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
walk("Shop entrance from plaza",from:V3(-55.4,d,-8),[(-55.4,-23.8)],expectY:d,area:"7-Eleven",worldSpace:true)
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
walk("6F clock aisle",from:V3(21.04,35.15,-14),[(21.04,13.5)],expectY:35.15,area:"East Lobby",worldSpace:true,tolerance:0.13)
walk("6F map to landing",from:V3(16.33,35.15,0),[(16.33,-14.02),(26.77,-14.02),(26.77,-11.37)],wait:51,expectY:43.55,area:"7F",worldSpace:true,tolerance:0.12)
walk("7F descending lane to 6F",from:V3(25.435,43.55,12.24),[(25.435,10.02)],wait:51,expectY:35.15,area:"6F",worldSpace:true,tolerance:0.12)
walk("6F glass by truss",from:V3(21.04,35.15,-6),[(25.44,-6)],barrier:true,expectY:35.15,area:"East Lobby",worldSpace:true,tolerance:0.13)
walk("6F curved screen",from:V3(-24.12,35.15,0),[(-20,0)],barrier:true,expectY:35.15,area:"6F Lobby",worldSpace:true,tolerance:0.13)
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
        p.mat == .sixthBlue && abs(p.y0-35.603)<0.001 && p.pts.count==8 &&
            Poly.contains(room.pts,p.pts.reduce(.zero,+)/8)
    }.count
    let desks6 = world.prisms.filter { p in
        p.mat == .sixthDesk && abs(p.y1-35.85)<0.001 && p.pts.count==4 &&
            abs(Poly.area(p.pts)-1.08)<0.003 && Poly.contains(room.pts,p.pts.reduce(.zero,+)/4)
    }
    let counts6 = [0,0,6,12,42,20,0,36,0,24]
    verify(desks6.count==counts6[n-601],"6F desk count and dimensions "+String(n))
    if (605...608).contains(n) {
        let quadrants = world.prisms.filter { $0.mat == .sixthRaft && Poly.contains(room.pts,$0.pts[0]) }
        verify(quadrants.count==4 && quadrants.allSatisfy { abs($0.y0-38.85)<0.001 },
               "6F four suspended quadrants "+String(n))
    } else {
        let braces = world.beams.filter { b in
            let v = (b.p0+b.p1)/2
            return b.mat == .sixthBrace && Poly.contains(room.pts,P2(v.x,v.z))
        }
        verify(braces.count == (n>=609 ? 2 : 1),"6F window diagonals "+String(n))
    }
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
for s:Float in [-1,1] {
    walk("7F lobby ramp \(s)",from:V3(-1.38,43.55,s*19.43),
         [(4,s*19.43),(10.55,s*19.43)],expectY:44.51,area:"Lobby",worldSpace:true,tolerance:0.13)
    walk("7F lobby stair descent \(s)",from:nil,[(14.13,s*21.65),(11.9,s*24.56)],
         expectY:43.55,area:"Lobby",worldSpace:true,tolerance:0.13)
    walk("7F lobby stair ascent \(s)",from:nil,[(14.25,s*22.19),(14.25,s*19.31)],
         expectY:44.51,area:"Lobby",worldSpace:true,tolerance:0.13)
    walk("7F lobby return \(s)",from:nil,[(14.25,s*15.11),(13.2,s*12.3)],
         expectY:43.55,area:"International Conference",worldSpace:true,tolerance:0.13)
    walk("7F lobby glass rail \(s)",from:V3(4.11,44.07,s*19.43),[(4.11,s*22)],
         barrier:true,expectY:44.07,area:"Lobby",worldSpace:true,tolerance:0.13)
    walk("7F lobby sofa \(s)",from:V3(2,43.55,s*24.5),[(2,s*28.57)],
         barrier:true,expectY:43.55,area:"Lobby",worldSpace:true,tolerance:0.13)
}
// Use the tower-local plan points directly, including
// intermediate turns behind the privacy screens.
func serviceWalk(_ name:String,_ points:[P2],_ destination:String,blocked:Bool=false) {
    let start = points[0]
    walk("7F service "+name,from:V3(start.x+0.8,43.55,start.y),
         points.dropFirst().map { ($0.x+0.8,$0.y) },barrier:blocked,
         expectY:43.55,area:destination,worldSpace:true,tolerance:0.075)
}
for s:Float in [-1,1] {
    let entry = [P2(15.67,s*27.88),P2(15.67,s*29.52)]
    serviceWalk("office side men \(s)",entry+[P2(7.37,s*29.52),P2(7.37,s*33)],"Men's Washroom")
    serviceWalk("office side women \(s)",entry+[P2(15.67,s*34.58),P2(12.61,s*34.58)],"Women's Washroom")
    serviceWalk("smoking \(s)",[P2(-6.27,s*27),P2(-6.27,s*30.24)],"Smoking Room")
    let z:Float = s<0 ? 20.73 : 22.4
    serviceWalk("washroom by lifts \(s)",[P2(36,z),P2(33.55,z),P2(33.55,21.55+s*3.53),
        P2(32.24,21.55+s*3.53),P2(32.24,21.55+s*2)],"Lift Hall")
    let entryZ:Float = s<0 ? -10.6 : -6.93
    let inner:Float = s<0 ? -11.07 : -6.48
    serviceWalk("speaker side \(s)",[P2(-28.05,entryZ),P2(-29.7,entryZ),P2(-30.1,inner),
        P2(-34.46,inner),P2(-34.46,-8.72+s*1.48)],"Speakers'")
}
serviceWalk("lockers",[P2(-12.72,-26.82),P2(-12.72,-30.18),P2(-11.5,-30.18)],"Coin Lockers")
serviceWalk("pantry",[P2(-28.05,8.81),P2(-29.43,8.81),P2(-29.43,7.28),P2(-30.18,7.28)],"Pantry")
serviceWalk("lift screen",[P2(36,20.73),P2(31.87,20.73)],"Lift Hall",blocked:true)
serviceWalk("cloakroom counter",[P2(32.38,-9),P2(32.38,-18.2)],"Gallery",blocked:true)
serviceWalk("relief shelf",[P2(35,-11),P2(37.4,-11)],"Gallery",blocked:true)
serviceWalk("gallery seating",[P2(29.7,2.4),P2(28,2.4)],"Gallery",blocked:true)
serviceWalk("gallery window return",[P2(35,-8),P2(35,-5)],"Gallery",blocked:true)
serviceWalk("cloakroom gallery",[P2(28.63,-22.5),P2(28.63,-15.88),P2(33,-15.88),P2(33,-7),P2(29,-7),P2(29,7),P2(33,7),P2(33,15.8),
    P2(35.76,15.8),P2(35.76,20.73),P2(33.61,20.73)],"Lift Hall")
serviceWalk("cloakroom to lift bank",[P2(32.38,-16),P2(28.56,-16),P2(28.56,-23.1)],"7F")
let cloakGlass = world.prisms.filter { $0.mat == .clearPane && $0.y0>43.6 && $0.y0<43.7 && $0.pts.allSatisfy { $0.x>28 && $0.x<28.2 } }
verify(cloakGlass.count==1 && (Poly.area(cloakGlass[0].pts)-0.09*26.25)<0.01,"Cloakroom gallery glazing overlooks the escalator well")
verify(world.towerFaces.filter { $0.4 == .reliefLog && $0.0.x>37 && $0.0.x<38.3 }.count==68,"Log relief hangs on the solid east wall")
verify(world.prisms.filter { $0.mat == .foyerWine && $0.y0>43.9 && $0.y0<44 && $0.pts.allSatisfy { $0.x>28.3 && $0.x<29.3 && abs($0.y)<11 } }.count==18,"Nine gallery sofas face away from the well")
let raking = world.beams.filter { $0.mat == .steel && abs($0.p0.x-28.37)<0.01 && $0.width==0.33 && $0.height==0.58 }
verify(raking.count==4 && raking.allSatisfy { abs(abs($0.p0.z-$0.p1.z)-2.45)<0.06 },"Four raking columns in front of the gallery glazing")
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
func corridor8(_ title:String,_ path:[P2],_ area:String) {
    let first = path[0]
    walk("8F "+title,from:V3(first.x+0.8,52.6,first.y),path.dropFirst().map { ($0.x+0.8,$0.y) },expectY:52.6,area:area,worldSpace:true,tolerance:0.085)
}
corridor8("lifts to room 801",[P2(29.3,20.9),P2(29.3,28.66),P2(-7,28.66),P2(-7,26.04),P2(-4.04,26.04)],"801")
corridor8("north basin corridor",[P2(15.1,-29.28),P2(15.1,-19.16),P2(9.32,-19.16),P2(9.32,-22.59),P2(6.81,-22.59)],"North Men's Washroom 8F")
corridor8("north far door",[P2(9.32,-19.16),P2(9.32,-25.02),P2(6.81,-25.02)],"North Women's Washroom 8F")
corridor8("south near door",[P2(13.67,28.72),P2(13.67,24.05),P2(10.93,24.05),P2(10.93,22.59),P2(8.31,22.59)],"South Men's Washroom 8F")
corridor8("south far door",[P2(13.67,24.05),P2(10.93,24.05),P2(10.93,25.02),P2(8.31,25.02)],"South Women's Washroom 8F")
corridor8("east gallery between lifts",[P2(29.2,20.9),P2(29.2,-25.4),P2(29.2,-29.31),P2(11,-29.31)],"Al Porto")
corridor8("803 to 804 around west core",[P2(-7.95,31.52),P2(-7.95,28.55),P2(-28.77,28.55),P2(-28.77,-1.82),P2(-32.8,-1.82)],"804")
walk("8F 801 east wall",from:V3(4.85,52.6,26.04),[(7.2,26.04)],barrier:true,expectY:52.6,area:"801",worldSpace:true)

let skyDiningSeats = world.prisms.filter { p in
    (p.mat == .diningChair || p.mat == .dark) && abs(p.y0-53.09)<0.001 &&
        abs(p.y1-53.19)<0.001 && p.pts[0].y < -27.48
}
verify(skyDiningSeats.count == 72 && skyDiningSeats.filter { $0.pts[0].x < -10.82 }.count == 8,
       "8F Al Porto seats 72 including eight in private room")
walk("8F Al Porto entrance",from:V3(29.8,52.6,-25.4),[(29.8,-29.3),(17.4,-29.3),(11.1,-29.3),(11.1,-31.71),(0.8,-31.71)],expectY:52.6,area:"Al Porto",worldSpace:true,tolerance:0.1)
walk("8F Al Porto windows",from:nil,[(0.8,-38.6)],expectY:52.6,area:"Al Porto",worldSpace:true,tolerance:0.1)
walk("8F Al Porto private room",from:nil,[(0.8,-31.71),(-10.24,-31.71),(-10.24,-29.66),(-11.8,-29.66)],expectY:52.6,area:"Private Room",worldSpace:true,tolerance:0.08)

eighthWalk("801 north door", [P2(-4.45, 19), P2(-4.45, 21.5)], "801")
eighthWalk("801 west door", [P2(-7, 26.04), P2(-4.04, 26.04)], "801")
for x: Float in [-3.45, 3.45] {
    eighthWalk("802 double doors", [P2(x, 28.4), P2(x, 30.96)], "802")
}
eighthWalk("803 boardroom", [P2(6.9, 28.49), P2(-8.32, 28.49), P2(-7.95, 31.52)], "803")
eighthWalk("804 from west lifts", [P2(-29, 22), P2(-29, -2.23), P2(-32.8, -1.82)], "804")
eighthWalk("805 reception vestibule", [P2(-29, 22), P2(-29, 6.6), P2(-35.62, 6.6), P2(-35.2, 4.38), P2(-31.38, 4.8), P2(-31.38, 2.27)], "805")
corridor8("door approach to classroom front aisle",[P2(5.85,28.22),P2(3.45,28.22),P2(3.45,30.97),P2(4.26,30.97),P2(4.26,37.7)],"802")
corridor8("805 cabinet aisle",[P2(-31.55,7.36),P2(-35.2,7.36),P2(-35.2,4.79),P2(-31.23,4.79),P2(-31.23,1.02)],"805")
corridor8("805 return through frosted doors",[P2(-31.23,1.02),P2(-31.23,4.79),P2(-35.2,4.79),P2(-35.2,7.36)],"805 Vestibule")
let casters803 = world.prisms.filter { $0.mat == .blackLeather && abs($0.y1-52.749)<0.002 }
verify(casters803.count==50,"803 five casters for each of ten swivel chairs")
let arms804 = world.prisms.filter { $0.mat == .creamLeather && abs($0.y1-53.31)<0.002 }
verify(arms804.count==20,"804 ten armchairs with upholstered sides")
let loungeSeats805 = world.prisms.filter { $0.mat == .blackLeather && abs($0.y1-53.094)<0.002 }
verify(loungeSeats805.count==12,"805 two sofas and six individual seats")
let tables805 = world.prisms.filter { p in
    p.mat == .receptionGlass && p.pts[0].x < -30 && p.pts[0].x > -39 &&
    p.pts[0].y>0 && p.pts[0].y<5.5 && abs(p.y1-53.076)<0.002
}
verify(tables805.count==3,"805 separate glass tables")
let sixthFrames = world.beams.filter { $0.mat == .meetingChrome && $0.p0.y>35 && $0.p0.y<40 }
verify(sixthFrames.count == 724*12 + 140*4,"6F tubular rails on 724 chairs and 140 desks")
let meetingFrames = world.beams.filter { $0.mat == .meetingChrome && $0.p0.y>52 }
verify(meetingFrames.count == 90*12 + 30*4,"8F tubular chair frames and folding desk legs")
let meetingLeaves = world.prisms.filter { p in
    p.mat == .officeWall && abs(p.y0-52.705)<0.002 && abs(p.y1-54.895)<0.002
}
verify(meetingLeaves.count == 10,"Five paired open meeting room doors")
for n in 801...805 {
    let room = world.areas.first { $0.level == 5 && $0.name.hasSuffix(String(n)) }!
    let count = world.prisms.filter { p in
        p.mat == .canopy && abs(p.y1 - 53.3) < 0.001 && abs(Poly.area(p.pts) - 0.81) < 0.005 &&
            Poly.contains(room.pts, p.pts.reduce(.zero, +) / 4)
    }.count
    if n <= 802 { verify(count == (n == 801 ? 12 : 18), "8F tables in room \(n)") }
    if n<=802 {
        let pads = world.prisms.filter { p in
            p.mat == .seat && abs(p.y1-53.109)<0.002 && p.pts.count==8 &&
                Poly.contains(room.pts,p.pts.reduce(.zero,+)/8)
        }
        verify(pads.count == (n==801 ? 36 : 54),"8F stacking chair seats in "+String(n))
    }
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
let boothCenters = [V3(0.9,43.55,-18),V3(19.3,43.55,0),V3(0.9,43.55,18)]
verify(world.auditoriumBooths.count == 3 && boothCenters.allSatisfy { target in
    world.auditoriumBooths.contains { booth in
        let direction = P2(-booth.tangent.y,booth.tangent.x)
        let toCenter = P2(0.8-target.x,-target.z)
        return simd_distance(booth.origin,target)<0.01 && simd_dot(direction,toCenter)>17.9
    }
},"Three glazed galleries face the auditorium")
let boothBaffles = world.beams.filter { $0.mat == .bayTrim && abs($0.width-1.624)<0.001 }
verify(boothBaffles.count==33 && boothBaffles.allSatisfy { $0.p0.y>52.3 && $0.p1.y<53.85 && $0.p1.y>$0.p0.y },
       "Auditorium ceiling reflectors clear booth heads and stay below ceiling")
for angle in [P2(1,0),simd_normalize(P2(1,1))] {
    let seat = AuditoriumSeat(origin:.zero,rear:angle,movable:false,startsBank:true,row:0,number:27)
    let chairMesh = MeshBuilder()
    MeshBuilder.auditoriumSeat(seat) { _ in chairMesh }
    let bounds = chairMesh.geometry().boundingBox
    let reach:Float = angle.y==0 ? 0.333 : 0.4
    verify(abs(Float(bounds.max.y)-1.115)<0.01 && abs(Float(bounds.min.y))<0.001 &&
           Float(bounds.min.z) >= -reach && Float(bounds.max.z) <= reach &&
           Float(bounds.min.x) >= -reach && Float(bounds.max.x) <= reach,
           "Auditorium seat mesh fits the row at orientation \(angle)")
}
verify(chairs.filter { $0.startsBank }.count == 104, "Three banks per main row and 32 diagonal banks")
let addresses = Set(chairs.map { AuditoriumSeat.address(row:$0.row,number:$0.number) })
verify(addresses.count==1000 && chairs.allSatisfy { (0..<24).contains($0.row) && (1...53).contains($0.number) },
       "One unique chart address per seat")
let chartFlanks = [4,5,6,8,10,11,11,11,11,11,11,11,11,11,11,11,11,11,11,10,9,7,5,4]
for (i,letter) in "ABCDEFGHIJKLMNOPQRSTUVWX".enumerated() {
    let flank = chartFlanks[i]
    let line = chairs.filter { $0.row==i }
    let straight = line.filter { $0.rear.y==0 }.sorted { $0.origin.z>$1.origin.z }
    let sides = line.filter { $0.rear.y != 0 }
    let first = i<7 ? 3 : 1
    let expected = "ABCDEFGHIJLMNPQS".contains(letter) ? Array(first...10)+Array(44...(54-first)) : []
    verify(straight.map(\.number)==Array((22-flank)...(32+flank)) && sides.map(\.number).sorted()==expected &&
           sides.allSatisfy { ($0.number<11) == ($0.origin.z>0) },
           "Seating chart direction and ranges in row \(letter)")
}
verify(Set(chairs.filter(\.movable).map { AuditoriumSeat.address(row:$0.row,number:$0.number) }) ==
       Set(["H11","H12","H13","H14","H40","H41","H42","H43"]), "Movable seats on outer edges of H")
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
auditoriumWalk("Auditorium cross aisle", V3(-2.23, 43.55, -10), [(-2.23, 10)], 43.55)
auditoriumWalk("Auditorium rear stairs", V3(17.62, 43.55, 3.8), [(13, 3.8)], 44.67)
for side:Float in [-1,1] {
    auditoriumWalk("Aisle between straight and angled banks \(side)",V3(-2.23,43.55,side*11.6),[(9,side*11.6)],43.55)
}
auditoriumWalk("Conference opposite stage steps", V3(-11.52, 43.55, -9.48), [(-13.3, -7.7), (-14, 0)], 44.3)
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
walk("East 7 freight wall approach",from:V3(625,0,-100),[(638,-90),(654,-75)],expectY:0,area:"East 7",worldSpace:true)
let angledWalks = world.beams.filter { $0.p0.x>680 && $0.p0.z < -110 && $0.p1.z > -20 && $0.p1.z < -10 && $0.width>1 }
verify(angledWalks.contains { $0.mat == .eastSteel && $0.p0.y>9 } &&
       !angledWalks.contains { $0.mat == .annexMetal }, "East 7 high walk above exposed freight wall")
walk("East 7 across service junction",from:V3(595,0,-51.4),[(593,-57.8)],expectY:0,area:"East 7",worldSpace:true)
walk("East 8 across service junction",from:V3(581.5,0,44.2),[(579.5,37.8)],expectY:0,area:"East 8",worldSpace:true)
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
    let runs = world.prisms.filter { $0.mat == .annexChannel && Poly.contains(plan, $0.pts.reduce(.zero, +) / 4) }
    let outlets = world.prisms.filter { $0.mat == .annexOutlet && Poly.contains(plan,$0.pts.reduce(.zero,+)/4) }
    verify(outlets.count > (i==0 ? 400 : 80) && outlets.allSatisfy { outlet in
        let c = outlet.pts.reduce(.zero,+)/4
        return outlet.pts.allSatisfy { Poly.contains(plan,$0) } &&
            !runs.contains { Poly.contains($0.pts,c) } &&
            runs.contains { Poly.contains($0.pts,c-P2(0,0.399)) }
    },hall+" flush inserts beside channel covers")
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
        let pierZ = line+normal*(loading ? 0.14 : 3.52)
        verify(world.signs.contains { $0.text=="East arcade exit" && abs($0.pos.x-middle)<0.002 &&
            abs($0.pos.z-pierZ-normal*0.095)<0.002 && abs($0.pos.y-9.78)<0.001 },label+" pier exit pictogram")
        let service = world.signs.first { $0.text=="Services 東\(n)" && abs($0.pos.z-pierZ-normal*2.07)<0.002 }
        if let service, let height = service.height {
            let braces = world.beams.filter { b in
                b.mat == .eastSteel && abs(abs(b.p0.x-middle)-1.82)<0.05 &&
                abs((b.p0.z+b.p1.z)/2-pierZ-normal*1.02)<0.003 && abs(b.p1.y-b.p0.y-height/2)<0.002
            }
            verify(braces.count==8,label+" two crossed tiers on both ends of service panel")
            let railY = service.pos.y+height/2+0.91
            verify(world.beams.contains { $0.mat == .portalRod && abs($0.p0.y-railY)<0.002 &&
                abs($0.p0.z-pierZ-normal*1.94)<0.002 && abs($0.p0.x-middle+1.82)<0.002 &&
                abs($0.p1.x-middle-1.82)<0.002 },label+" maintenance rail above service panel")
        } else { verify(false,label+" projecting service panel present") }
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
print("Lantern startArea",world.teleports.firstIndex(where:{$0.name=="East 1 Lantern"})!+1)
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
    let diagonalBays = world.beams.filter { b in
        b.mat == .eastSteel && b.width == 0.248 && abs(b.p0.x-center.x)<43 && abs(b.p0.z-center.y)<43
    }
    verify(diagonalBays.count==40 && diagonalBays.allSatisfy { b in
        [b.p0,b.p1].allSatisfy { v in
            let x = abs(v.x-center.x), z = abs(v.z-center.y)
            let r = max(x,z)/42
            let y:Float = 16.825+2.05*(1-r*r)
            return abs(x+z-42)<0.001 && abs(v.y-y)<0.001
        }
    },"East diagonal truss grid "+String(i+1))

    let skin = MeshBuilder()
    let outer = MeshBuilder()
    skin.eastRoof(roof,lining:false,daylight:outer)
    let glassMesh = outer.geometry()
    let bounds = glassMesh.boundingBox
    let inset = [center.x-Float(bounds.min.x),Float(bounds.max.x)-center.x,center.y-Float(bounds.min.z),Float(bounds.max.z)-center.y]
    verify(glassMesh.element(at:0).primitiveCount==160 && inset.allSatisfy { abs($0-22.5)<0.001 },
           "East outer glass spans 80 panes "+String(i+1))
    let paneSource = glassMesh.sources(for:.vertex)[0]
    var recessed = 0
    paneSource.data.withUnsafeBytes { bytes in
        for j in stride(from:0,to:paneSource.vectorCount,by:4) {
            let k = paneSource.dataOffset+j*paneSource.dataStride
            func component(_ offset:Int) -> Float { bytes.loadUnaligned(fromByteOffset:k+offset,as:Float.self) }
            let x = abs(component(0)-center.x), z = abs(component(8)-center.y)
            if abs(max(x,z)-22.434)<0.001 && abs(component(4)-29.02)<0.001 { recessed += 1 }
        }
    }
    verify(recessed==80,"East outer glass recessed 66 mm "+String(i+1))
    let source = skin.geometry().sources(for:.vertex)[0]
    var vertices = [V3]()
    source.data.withUnsafeBytes { bytes in
        for j in 0..<source.vectorCount {
            let offset = source.dataOffset+j*source.dataStride
            func f(_ k:Int)->Float { bytes.loadUnaligned(fromByteOffset:offset+4*k,as:Float.self) }
            vertices.append(V3(f(0)-center.x,f(1),f(2)-center.y))
        }
    }
    // Absolute heights from the city's RoofSurface vertices, in hall order.
    let datum:Float = i<3 ? 6.58 : 6.62
    let peak = ([42.76,42.87,42.96,41.85,42.05,42.75] as [Float])[i]-datum
    let cap = ([39.32,39.43,39.52,39.32,39.52,40.21] as [Float])[i]-datum
    let reach = ([23.05,23.04,23.09,22.95,23.06,23.11] as [Float])[i]
    let ribs = world.beams.filter { beam in
        guard beam.mat == .eastSteel && abs(beam.p1.y-peak)<0.002 && abs(beam.p0.y-cap)<0.002 else { return false }
        let base = P2(beam.p0.x,beam.p0.z)-center
        return abs(simd_length(base)-reach)<0.002 && simd_distance(P2(beam.p1.x,beam.p1.z),center)<0.002
    }
    verify(ribs.count==4,"East crown seams meet PLATEAU apex "+String(i+1))
    let profile = [V3(45,22.45,45),V3(45,22.45,0),V3(45,25.8,0),
                   V3(22.5,24.75,22.5),V3(22.5,28.1,22.5),V3(22.5,31.16,22.5),
                   V3(22.5,31.16,0),V3(22.5,cap-0.14,0),V3(reach,cap-0.14,0),V3(reach,cap,0),V3(0,peak,0)]
    var folded = true
    for var v in profile {
        for _ in 0..<4 {
            if !vertices.contains(where:{ simd_distance(v,$0)<0.002 }) { folded = false }
            v = V3(v.z,v.y,-v.x)
        }
    }
    verify(folded,"East stepped roof profile "+String(i+1))
    // Sample internal truss webs as well as endpoints near the two steps.
    // Exclude the exposed perimeter flashings and ridge caps.
    var hits = 0, samples = 0
    for b in world.beams where b.mat == .eastSteel && b.p0.y>19 && b.width<0.18 {
        let q = P2(b.p0.x,b.p0.z)-center
        if max(abs(q.x),abs(q.y))>42.1 { continue }
        for j in 0...8 {
            let v = b.p0+(b.p1-b.p0)*(Float(j)/8)
            let x = abs(v.x-center.x), z = abs(v.z-center.y)
            let r = max(x,z), d = x+z
            let lower:Float = 22.45+(45-r)*2.3/22.5+(d<=45 ? 3.35 : 0)
            let limit:Float = r>22.5 ? lower : (d>22.5 ? 31.16 : cap+(peak-cap)*(1-d/22.5))
            if v.y+b.height/2>limit-0.25 { hits += 1 }
            samples += 1
        }
    }
    verify(samples>20000 && hits==0,"East steel inside folded roof "+String(i+1)+" protrusions "+String(hits))
    let liner = MeshBuilder(), windows = MeshBuilder()
    liner.eastRoof(roof,lining:true,daylight:windows)
    let panes = windows.geometry()
    verify(panes.element(at:0).primitiveCount==160 && abs(panes.boundingBox.min.y-29.02)<0.002 &&
        abs(panes.boundingBox.max.y-30.68)<0.002,"East \(i+1) lantern has 80 panes spanning the daylight band")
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
    let housing = world.beams.filter { $0.mat == .dividerHousing && abs($0.p0.x-x)<1 && abs($0.p0.z-z)<0.01 && $0.width>79 }
    verify(housing.count == 2 && housing.allSatisfy { abs($0.p0.y-12.44)<0.001 && abs(abs($0.p1.x-x)-3.035)<0.002 },label+" track section")
    for side:Float in [-1,1] {
        let fascia = world.prisms.filter { $0.mat == .dividerBand && Poly.contains($0.pts,P2(x+side*3.05,z)) }
        verify(fascia.count==2 && abs(fascia[0].y0-16.34)<0.001 &&
               abs(fascia[0].y1-fascia[1].y0)<0.001 && abs(fascia[1].y1-18.14)<0.001 &&
               fascia.allSatisfy { abs(Poly.area($0.pts))>2.4 },
               label+" paired fascia courses span the track on side "+String(side))
        verify(world.prisms.contains { $0.mat == .dividerSteel && $0.y0<=12.437 && $0.y1>14.6 &&
            Poly.contains($0.pts,P2(x+side*1.6,z)) },label+" head tie infill "+String(side))
    }
    let lips = world.prisms.filter { $0.mat == .dividerSteel && abs($0.y0-EastPartition.height)<0.001 &&
        $0.pts.allSatisfy { abs($0.x-x)<0.81 && abs($0.y-z)<42 } }
    verify(lips.count==4 && [-0.47,0,0.47].allSatisfy { dx in
        !lips.contains { Poly.contains($0.pts,P2(x+Float(dx),z)) }
    },label+" three recessed panel tracks clear the opening")
    let diagonals = world.beams.filter { $0.mat == .dividerSteel && abs($0.p1.x-x)<0.001 && abs($0.p1.z-z)<0.001 }
    verify(diagonals.count == 6,label+" six diagonal members")
    for (outside,inside) in [(Float(0.22),Float(4.18)),(8.16,4.18),(8.16,12.18)] {
        let pair = diagonals.filter { abs($0.p0.y-outside)<0.001 && abs($0.p1.y-inside)<0.001 }
        verify(pair.count == 2 && pair[0].p0.x<x && pair[1].p0.x>x,label+" paired braces at "+String(inside)+" from "+String(outside))
    }
    verify(world.prisms.contains { $0.mat == .dividerSteel && $0.y0 == 0 && $0.y1 == EastPartition.height && Poly.contains($0.pts,P2(x,z)) },label+" full-height central upright")
    for dz:Float in [-36,-4,4,36] {
        walk(label+" opening \(dz)",from:V3(x-6,0,z+dz),[(x+6,z+dz)],expectY:0,area:"East \(i+2)",worldSpace:true,tolerance:0.1)
    }
    walk(label+" centre brace collision",from:V3(x,0,z-3),[(x,z+3)],barrier:true,expectY:0,area:"East",worldSpace:true)
    for side:Float in [-1,1] {
        walk(label+" post \(side)",from:V3(x+side*2.36,0,z-3),[(x+side*2.36,z+3)],barrier:true,expectY:0,area:"East",worldSpace:true)
        walk(label+" post reverse \(side)",from:V3(x+side*2.36,0,z+3),[(x+side*2.36,z-3)],barrier:true,expectY:0,area:"East",worldSpace:true)
        let centre = P2(x+side*2.36,z)
        for direction in [P2(0,1),P2(0,-1),P2(side,0),P2(side*0.6,0.8)] {
            let contact = world.resolve(centre+direction*0.68,y:0)
            let expected = centre+direction*(0.42+Player.radius)
            verify(contact.map { simd_distance($0,expected)<0.003 } ?? false,label+" round column contact \(side) \(direction)")
        }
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
    let rear = world.signs.filter { $0.text == "Services 東\(i+1)" && abs($0.pos.z-(back-s*2.21))<0.01 &&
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
for (i,count) in [34,32,32,22,33,21].enumerated() {
    let roof = world.eastRoofs[i]
    let edge:Float = i<3 ? 141.3 : -148.3
    // East 4–6 spaces follow the cross roads, not the roof partitions.
    let roads:[Float] = [260,347,482,551]
    let lo = i<3 ? roof.x0 : roads[i-3], hi = i<3 ? roof.x1 : roads[i-2]
    let dividers = world.ribbons.filter { r in
        guard r.mat == .lotStripe, r.line.count==2, abs(r.line[1].y-edge)<0.01,
              abs(r.line[1].x-r.line[0].x)<0.001, abs(abs(r.line[1].y-r.line[0].y)-5.1)<0.01 else { return false }
        return r.line[0].x>lo && r.line[0].x<hi
    }
    verify(dividers.count-[2,2,4,3,4,2][i]==count,"East \(i+1) apron \(count) marked bays")
}
for gate in world.freightGates where gate.opening == .eastA || gate.opening == .eastB {
    let c = gate.center
    let p = gate.point(0,-7)
    verify(world.prisms.contains { $0.mat == .paving && abs($0.y1-0.093)<0.001 && Poly.contains($0.pts,p) },gate.name+" aligned approach")
    walk(gate.name+" apron to shutter",from:V3(c.x,0,gate.point(0,-20).y),[(c.x,gate.point(0,-0.8).y)],expectY:0,area:"-",worldSpace:true,tolerance:0.1)
}
for x:Float in [347.1,482] {
    verify(!world.ribbons.contains { r in
        r.mat == .lotStripe && r.line.count == 2 && abs(r.line[0].x-x)<4 &&
        abs(r.line[0].y+143.2)<0.01 && abs(r.line[1].y+148.3)<0.01
    },"Clear parking break at \(x)")
    walk("East service lane at \(x)",from:V3(x,0,-136),[(x,-158)],expectY:0,area:"-",worldSpace:true)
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
// Isolate skylight from direct sun. Centre the crop on one bench so
// the two feet and the open aisle can be sampled on either side.
let furniture = world.plazaFurniture.flatMap { world.prisms[$0] }
let benchMask = SceneBuilder.deckShade([],bounds:CGRect(x:45,y:-72,width:6,height:6),
                                      height:CGFloat(d),scale:16,furniture:furniture)
if let cg = benchMask.cgImage(forProposedRect: nil, context: nil, hints: nil) {
    let pixels = NSBitmapImageRep(cgImage: cg)
    func transmission(_ x:CGFloat,_ dz:CGFloat) -> CGFloat {
        pixels.colorAt(x:Int((x-45)*16),y:Int((3+dz)*16))?.greenComponent ?? -1
    }
    let foot = transmission(46.64,0.74)
    let middle = transmission(46.64,0)
    let aisle = transmission(46.64,2.2)
    print("Plaza sky transmission",foot,middle,aisle)
    verify(foot>0 && foot+0.07<middle && middle+0.10<aisle && aisle>0.85,
           "Plaza steel foot shades more than seat and leaves the aisle bright")
    verify(transmission(45.1,0)>0.96,"Plaza shade falls away across the approach")
} else { verify(false,"Missing plaza contact mask") }
let scene = SceneBuilder.makeScene(world: world)
if let guardNode = scene.rootNode.childNode(withName:"West long escalator glass",recursively:false),
   let mesh = guardNode.geometry, let pane = mesh.firstMaterial {
    // Four rails with two skins, three quads and two 24-triangle end fans per skin.
    let guardTriangles = 4 * 2 * (3 * 2 + 2 * 24)
    verify(mesh.elements.first?.primitiveCount == guardTriangles && !guardNode.castsShadow &&
           pane.isDoubleSided && !pane.writesToDepthBuffer && pane.blendMode == .alpha,
           "Both West long flights have clear double skin guards through the landings")
} else { verify(false,"Missing West long escalator glazing") }
if let panels = scene.rootNode.childNode(withName:"Galleria moving walk glass",recursively:false) {
    verify((panels.geometry?.elements.first?.primitiveCount ?? 0)>0 && !panels.castsShadow &&
           panels.geometry?.firstMaterial?.writesToDepthBuffer == false,
           "Moving walk glazing has transparent, shadow-free faces")
    for (z,order) in [(Float(-3.825),11),(Float(-12),9),(Float(6),9),(Float(-3.825),11)] {
        SceneBuilder.syncEastGates(world,root:scene.rootNode,eye:V3(320,World.deck+1.6,z))
        verify(panels.renderingOrder == order,"Walk glazing order at z=\(z)")
    }
} else { verify(false,"Missing moving walk glass") }
let guardMesh = scene.rootNode.childNode(withName:"Deck balustrades",recursively:true)?.geometry
let guardRuns = (guardMesh?.elements.first?.primitiveCount ?? 0)/2
print("Glazed deck runs",guardRuns)
verify(guardRuns>0 && guardMesh?.firstMaterial?.isDoubleSided == true,
       "Generated deck guards use paired glass and rail geometry")
// Compare the emitted front triangles to the 2.741 m² projected land
// area calculated from the simplified Natural Earth rings.
if let relief = scene.rootNode.childNode(withName:"6F world map relief",recursively:true)?.geometry,
   let src = relief.sources(for:.vertex).first {
    var faceArea:Float = 0
    src.data.withUnsafeBytes { bytes in
        func vertex(_ i:Int) -> V3 {
            let offset = src.dataOffset+i*src.dataStride
            func read(_ j:Int) -> Float { bytes.loadUnaligned(fromByteOffset:offset+j*4,as:Float.self) }
            return V3(read(0),read(1),read(2))
        }
        let el = relief.elements[0]
        let indices: [Int] = el.data.withUnsafeBytes { raw in
            el.bytesPerIndex == 2 ? raw.bindMemory(to: UInt16.self).map(Int.init)
                                  : raw.bindMemory(to: Int32.self).map(Int.init)
        }
        for i in stride(from:0,to:indices.count,by:3) {
            let a = vertex(Int(indices[i])), b = vertex(Int(indices[i+1])), c = vertex(Int(indices[i+2]))
            if min(a.y,b.y,c.y)>0.04 { faceArea += simd_length(simd_cross(b-a,c-a))/2 }
        }
    }
    verify(abs(faceArea-2.7412)<0.035,"6F world clock relief land area \(faceArea)")
} else { verify(false,"6F clock wall map geometry") }
if let node = scene.rootNode.childNode(withName:"Entrance canopy lettering",recursively:false),
   let text = node.geometry as? SCNText {
    let (a,b) = node.boundingBox
    let span = node.simdScale*V3(Float(b.x-a.x),Float(b.y-a.y),Float(b.z-a.z))
    verify(simd_distance(span,V3(8.46,0.57,0.088))<0.003 &&
           simd_distance(node.simdPosition,V3(17.919,d+5.08,0))<0.002 &&
           node.simdWorldFront.x>0.99 && (text.string as? NSAttributedString)?.string=="TOKYO BIG SIGHT",
           "Raised entrance letters fit the suspended board and face the plaza")
} else { verify(false,"Entrance canopy lettering geometry") }
if let node = scene.rootNode.childNode(withName:"Station fascia lettering",recursively:false),
   let text = node.geometry as? SCNText {
    let (a,b) = node.boundingBox
    let span = node.simdScale*V3(Float(b.x-a.x),Float(b.y-a.y),Float(b.z-a.z))
    verify(simd_distance(span,V3(19.947,1.09,0.14))<0.003 &&
           simd_distance(node.simdPosition,V3(0.8,34.61,-29.19))<0.002 &&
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
if let stop = world.teleports.firstIndex(where:{$0.name=="Plaza Side Entrance"}) { print("Side entrance startArea",stop+1) }
if let bank = scene.rootNode.childNode(withName:"P3 sliders",recursively:false) {
    verify(bank.childNodes.count==2,"P3 has two automatic connections")
    for (j,level) in [World.deck,World.upper].enumerated() {
        for dx:Float in [-5,-2.5,-1,1,2.5,5] {
            let eye = V3(SouthGarage.portalX+dx,level+Player.eye,404)
            SceneBuilder.syncEntranceDoors(root:scene.rootNode,eye:eye)
            for (i,frame) in bank.childNodes.enumerated() {
                let leaves = frame.childNodes
                let gap = leaves[1].simdPosition.z-leaves[0].simdPosition.z-1.25
                let closed = i != j || abs(dx)>4
                let valid = closed ? abs(gap)<0.001 : (abs(dx)<2 ? abs(gap-2.5)<0.001 : gap>0.1 && gap<2.4)
                verify(valid,"P3 slider at "+String(frame.simdPosition.y)+" from "+String(level)+" offset "+String(dx))
            }
        }
        verify(world.resolve(P2(-91.93,405.8),y:level)==nil && world.resolve(P2(-91.93,402.2),y:level)==nil,
               "P3 fixed sidelights guard both sides at "+String(level))
        walk("P3 reverse connection "+String(level),from:V3(-93.96,level,404),[(-88,404)],expectY:level,area:"South Parking",worldSpace:true)
    }
} else { verify(false,"Missing P3 sliders") }
if let sliders = scene.rootNode.childNode(withName:"Side entrance sliders",recursively:false) {
    verify(sliders.childNodes.count==2,"Both side entrances installed")
    for bay in sliders.childNodes {
        for dx:Float in [-5,-1,1,5] {
            let eye = V3(SidePortal.line+dx,d+Player.eye,bay.simdPosition.z)
            SceneBuilder.syncEntranceDoors(root:scene.rootNode,eye:eye)
            var valid = true
            for frame in sliders.childNodes {
                let offset = SidePortal.half * (bay === frame && abs(dx)<2 ? 1.5 : 0.5)
                let leaves = frame.childNodes
                if leaves.count != 2 || abs(leaves[0].simdPosition.z+offset)>0.001 ||
                    abs(leaves[1].simdPosition.z-offset)>0.001 { valid = false }
            }
            verify(valid,"Independent side sliders at z \(eye.z) approach \(dx)")
        }
    }
} else { verify(false,"Side sliders missing") }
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
   let mask = surface.multiply.contents as? NSImage,
   let cg = mask.cgImage(forProposedRect: nil, context: nil, hints: nil) {
    let rep = NSBitmapImageRep(cgImage: cg)
    let uv = surface.multiply.contentsTransform
    func deckValue(_ x:CGFloat,_ z:CGFloat) -> CGFloat {
        let col = Int((x*uv.m11+uv.m41)*CGFloat(rep.pixelsWide))
        let row = Int((z*uv.m22+uv.m42)*CGFloat(rep.pixelsHigh))
        return rep.colorAt(x:col,y:row)?.usingColorSpace(.sRGB)?.redComponent ?? -1
    }
    // The upper east stay casts a thin diagonal through the central lane.
    // Test the projected cable midpoint and both adjacent patches of paving.
    if let cable = stays.first(where: { $0.p0.x>0 && abs($0.p0.z+144)<0.01 }),
       let sun = scene.rootNode.childNodes.first(where: { $0.light?.type == .directional }) {
        let mid = (cable.p0+cable.p1)*0.5
        let ray = sun.simdWorldFront
        let shadow = mid+ray*((d-mid.y)/ray.y)
        let x = CGFloat(shadow.x), z = CGFloat(shadow.z)
        let darkest = [-0.0625,0,0.0625].map { deckValue(x+CGFloat($0),z) }.min() ?? 1
        verify((0.4...0.85).contains(darkest),"Yagura projected upper stay")
        verify(deckValue(x-0.37,z)>0.93 && deckValue(x+0.37,z)>0.93,"Yagura sun either side of upper stay")
    } else { verify(false,"Yagura upper stay and sun present") }
    let shadedFeet = plazaSupports.filter { b in
        let u = CGFloat(b.p0.x), v = CGFloat(b.p0.z)
        let dx = CGFloat(b.p0.x-b.p1.x)*2.4, dz = CGFloat(b.p0.z-b.p1.z)*2.4
        return deckValue(u,v)+0.08 < deckValue(u+dx,v+dz)
    }
    verify(!plazaSupports.isEmpty && shadedFeet.count*10>plazaSupports.count*8,
           "Plaza supports grounded in the deck shade map")
    verify(deckValue(8.9,-152)>0.93,"Yagura open outer lane in daylight")
    verify((0.4...0.85).contains(deckValue(-9,-152)),"Yagura canopy shade registered on deck")
    verify((0.4...0.85).contains(deckValue(0,-5)),"Tower shade registered below conference floor")
} else { verify(false,"Approach shadow map available") }
if let street = scene.rootNode.childNodes.compactMap({ $0.geometry?.firstMaterial }).first(where: {
    $0.multiply.contents is NSImage && abs($0.multiply.contentsTransform.m11-1/SceneBuilder.streetBounds.width)<0.00001
}), let mask = street.multiply.contents as? NSImage,
    let cg = mask.cgImage(forProposedRect: nil, context: nil, hints: nil) {
    let rep = NSBitmapImageRep(cgImage: cg)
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
var frontReflectionX:Double?
var cabinetReflectionX:Double?
// Save the actual world-space camera after all legacy plan transforms.
var previewCameras = [String:[String:Any]]()
func shot(_ name: String, _ pos: V3, yaw: Float, pitch: Float = 0, worldSpace: Bool = false) {
    cam.simdPosition = worldSpace ? pos : V3(tw(pos.x, pos.z), pos.y, zw(pos.x, pos.z))
    SceneBuilder.syncEntranceDoors(root:scene.rootNode,eye:cam.simdPosition)
    SceneBuilder.syncEastGates(world,root:scene.rootNode,eye:cam.simdPosition)
    cam.simdEulerAngles = V3(pitch, yaw, 0)
    let point = cam.simdPosition
    previewCameras[name] = ["x":point.x,"y":point.y,"z":point.z,"yaw":yaw,"pitch":pitch,
                            "fov":cam.camera!.fieldOfView,"closed":world.westShuttersClosed]
    if cam.camera!.zNear > 1 { previewCameras[name]!["near"] = cam.camera!.zNear }
    let image = renderer.snapshot(atTime: 0, with: CGSize(width: name=="hall-atrium-photo40" ? 1200 : 1280, height: 800), antialiasingMode: .multisampling4X)
    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    if name=="hall-atrium-photo40" {
        // Compare the same two stretches of interlocking bands as in the
        // 1200 x 800 reference. Percentiles tolerate slight edge offsets.
        for (label,start,end) in [("West 1",95,320),("West 2",880,1030)] {
            var tones:[CGFloat] = []
            for y in stride(from:560,to:640,by:2) {
                for x in stride(from:start,to:end,by:2) {
                    if let c = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) {
                        tones.append(255*(0.299*c.redComponent+0.587*c.greenComponent+0.114*c.blueComponent))
                    }
                }
            }
            tones.sort()
            if tones.isEmpty { verify(false,label+" inlay samples missing"); continue }
            let dark = tones[tones.count/5], pale = tones[tones.count*4/5]
            print("Atrium stone percentiles",label,dark,pale)
            verify(dark>25 && dark<105 && pale>180 && pale-dark>100,label+" basalt contrast under skylight")
        }
        // Mean sRGB luma across the patterned apron in photo 40 is
        // about 109 below the flight and 140 on the opposite side.
        // Compare encoded PNG samples. AppKit's TIFF colour conversion
        // can change the midtones relative to the saved sRGB file.
        let encoded = rep.representation(using:.png,properties:[:])!
        let png = NSBitmapImageRep(data:encoded)!
        func patchLuma(_ columns:Range<Int>,_ rows:Range<Int>) -> CGFloat {
            guard png.bitsPerSample==8, png.samplesPerPixel>=3 else { return -1 }
            var pixel = [Int](repeating:0,count:png.samplesPerPixel)
            var total:CGFloat = 0
            for y in rows {
                for x in columns {
                    png.getPixel(&pixel,atX:x,y:y)
                    total += 0.299*CGFloat(pixel[0])+0.587*CGFloat(pixel[1])+0.114*CGFloat(pixel[2])
                }
            }
            return total/CGFloat(columns.count*rows.count)
        }
        // Two clear stretches of the same wall in West photo 40, above
        // the guard and below the light strip. The cove must not stop
        // halfway across the room frontage (formerly at world x=44).
        let endWall = patchLuma(289..<301,415..<424)
        let adjacent = patchLuma(305..<317,415..<424)
        print("West 1 rear cove luma", endWall, adjacent)
        verify(endWall>30 && endWall<100 && abs(endWall-adjacent)<30,
               "West 1 cove continues to the room corner")
        let shaded = patchLuma(1000..<1050,545..<610), openSide = patchLuma(150..<200,545..<610)
        print("Atrium apron luma",shaded,openSide)
        verify(shaded>75 && shaded<140 && openSide-shaded>10,
               "West long flight shades the granite beside the inlay")
        // Independent landmark outside the pier and paving fit.
        var blueCount = 0, blueSum = P2.zero
        for y in 457...499 {
            for x in 293...351 {
                guard let c = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                if c.blueComponent>c.redComponent+0.063 && c.blueComponent>c.greenComponent+0.046 {
                    blueCount += 1
                    blueSum += P2(Float(x),Float(y))
                }
            }
        }
        let centre = blueSum/Float(max(1,blueCount))
        print("West photo 40 cobalt pixels",blueCount,centre)
        verify(blueCount>85 && simd_distance(centre,P2(322,478))<12,"West sphere near photo 40 image position")
    }
    if name=="south-hall-1" || name=="galleria-shop-arcade" {
        let timber = name=="south-hall-1"
        let label = timber ? "South lower timber" : "Galleria storefront glass"
        let key = timber ? "timberLight" : "arcadeReflection"
        if let material = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name==label}) {
            material.setValue(NSNumber(value:Float(0)),forKey:key)
            let off = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            material.setValue(NSNumber(value:Float(1)),forKey:key)
            let base = NSBitmapImageRep(data:off.tiffRepresentation!)!
            var changed = 0, highlights = 0
            for y in stride(from:timber ? 0 : 270,to:timber ? 420 : 720,by:3) {
                for x in stride(from:timber ? 0 : 680,to:1280,by:3) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.redComponent ?? 0
                    let b = base.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.redComponent ?? 0
                    if abs(a-b)>0.012 { changed += 1 }
                    if a-b>0.09 { highlights += 1 }
                }
            }
            if !timber {
                material.setValue(NSNumber(value:Float(0)),forKey:"arcadeFixtures")
                let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
                material.setValue(NSNumber(value:Float(1)),forKey:"arcadeFixtures")
                let sheet = NSBitmapImageRep(data:plain.tiffRepresentation!)!
                var fixtures = 0
                for y in stride(from:270,to:720,by:2) {
                    for x in stride(from:680,to:1280,by:2) {
                        let a = sheet.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.redComponent ?? 0
                        let b = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.redComponent ?? 0
                        if abs(a-b)>0.01 { fixtures += 1 }
                    }
                }
                print("Galleria fixture reflection samples",fixtures)
                verify(fixtures>40,"Galleria rail and lighting reflections visible from the arcade")
            }
            print("Interior light samples",name,changed,highlights)
            verify(changed>500 && (!timber || highlights>120),label+" visible from public route")
        } else { verify(false,label+" material missing") }
    }
    if name=="pier-aerial" || name=="pier-water" {
        let aerial = name=="pier-aerial"
        let xs = aerial ? 1050..<1190 : 140..<450
        let ys = aerial ? 627..<725 : 305..<350
        var colour:CGFloat = 0, change:CGFloat = 0
        for j in ys {
            for i in xs {
                let a = rep.colorAt(x:i,y:j)?.usingColorSpace(.sRGB)
                let b = rep.colorAt(x:i+3,y:j)?.usingColorSpace(.sRGB)
                colour += (a?.blueComponent ?? 0) - (a?.redComponent ?? 0)
                change += abs((a?.greenComponent ?? 0) - (b?.greenComponent ?? 0))
            }
        }
        let count = CGFloat(xs.count*ys.count)
        print("Channel blue excess and ripple contrast",name,colour/count,change/count)
        verify(colour/count>0.09 && change/count>0.002 && change/count<0.12,
               "Blue channel with visible wave bands "+name)
    }
    if ["conference-602-window","conference-609-window"].contains(name) {
        let glass = scene.rootNode.childNodes.compactMap { $0.geometry?.firstMaterial }
            .first { $0.name=="6F room glazing" }
        verify(glass != nil,"6F room glass "+name)
        if let glass {
            glass.setValue(NSNumber(value:Float(0)),forKey:"roomExposure")
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            glass.setValue(NSNumber(value:Float(1)),forKey:"roomExposure")
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var lit = 0, clipped = 0
            for y in stride(from:80,to:600,by:4) {
                for x in stride(from:120,to:1160,by:4) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if a-b>0.06 { lit += 1; if a>0.99 { clipped += 1 } }
                }
            }
            verify(lit>400 && clipped*4<lit,"6F window daylight "+name+" samples "+String(lit)+" clipped "+String(clipped))
        }
    }
    if ["room603","room607","room610"].contains(name) {
        let carpet = scene.rootNode.childNodes.compactMap { $0.geometry?.firstMaterial }
            .first { $0.name=="6F woven carpet" }
        verify(carpet?.multiply.contents is NSImage,"6F carpet shadow map "+name)
        if let material = carpet {
            let mask = material.multiply.contents
            material.multiply.contents = NSColor.white
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            material.multiply.contents = mask
            let original = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var darker = 0
            for y in stride(from:400,to:800,by:5) {
                for x in stride(from:0,to:1280,by:5) {
                    let before = original.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let after = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if before-after > 0.025 { darker += 1 }
                }
            }
            verify(darker>120,"6F furniture shadow samples "+name+" "+String(darker))
        }
    }
    if name=="tower-reflection" || name=="tower-reflection-side" {
        if let glass = scene.rootNode.childNodes.compactMap({ $0.geometry?.firstMaterial }).first(where: { $0.name=="Tower bay glass" }) {
            glass.setValue(NSNumber(value:Float(0)),forKey:"stationReflection")
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            glass.setValue(NSNumber(value:Float(1)),forKey:"stationReflection")
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var samples = 0, sumX = 0
            for y in stride(from:200,to:580,by:4) {
                for x in stride(from:80,to:1200,by:4) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.blueComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.blueComponent ?? 0
                    if a-b>0.045 { samples += 1; sumX += x }
                }
            }
            let center = Double(sumX)/Double(max(1,samples))
            print(name,"sky reflection samples and centre",samples,center)
            verify(samples>1000 && samples<11000,"Sky confined to a visible window in "+name)
            if name=="tower-reflection" {
                frontReflectionX = center
                verify(abs(center-640)<18,"Station reflection centred over letters")
            } else {
                verify(abs((frontReflectionX ?? center)-center)>8,"Reflection moves across station glazing")
            }
        } else { verify(false,"Tower bay material available") }
    }
    if name=="yagura-fabric" {
        if let fabric = scene.rootNode.childNodes.compactMap({ $0.geometry?.firstMaterial }).first(where: { $0.name=="Yagura roof membrane" }) {
            fabric.setValue(NSNumber(value:Float(0)),forKey:"transmitted")
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            fabric.setValue(NSNumber(value:Float(1)),forKey:"transmitted")
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var changed = 0
            for y in stride(from:10,to:600,by:6) {
                for x in stride(from:10,to:1270,by:6) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if a-b>0.05 { changed += 1 }
                }
            }
            print("Yagura transmitted daylight",changed)
            verify(changed>500,"Daylight visible through the shelter")
        } else { verify(false,"Bridge fabric available") }
    }
    if name=="tower-station-view" {
        func skyPatch(_ y:Int) -> V3 {
            var sum = V3.zero
            for j in y-8...y+8 {
                for i in 120...136 {
                    if let c = rep.colorAt(x:i,y:j)?.usingColorSpace(.sRGB) {
                        sum += V3(Float(c.redComponent),Float(c.greenComponent),Float(c.blueComponent))
                    }
                }
            }
            return sum/289
        }
        let high = skyPatch(40), low = skyPatch(240)
        print("Station sky RGB",high,low)
        verify(high.z-high.x>0.37 && low.z-low.x>0.36 && low.y>high.y+0.045,
               "Station sky retains blue depth above the lighter horizon")
    }
    if name=="west-upper-plates" || name=="west2-trench" {
        let plates = scene.rootNode.childNodes.compactMap { $0.geometry?.firstMaterial }.filter { $0.name=="West service plates" }
        for plate in plates { plate.setValue(NSNumber(value:Float(0)),forKey:"westFinish") }
        let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
        for plate in plates { plate.setValue(NSNumber(value:Float(1)),forKey:"westFinish") }
        let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
        var bright = 0, dark = 0
        for y in stride(from:60,to:790,by:4) {
            for x in stride(from:20,to:1260,by:4) {
                let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                if a-b>0.012 { bright += 1 }
                if b-a>0.01 { dark += 1 }
            }
        }
        print(name,"lid finish",bright,dark)
        verify(bright>100 && dark>100,"West plate inserts and darker margins in "+name)
    }
    if name=="west-upper-frame" || name=="west-upper-branches" {
        let label = "West upper roof lining"
        if let lining = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name==label}) {
            lining.setValue(NSNumber(value:Float(0)),forKey:"westBounce")
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            lining.setValue(NSNumber(value:Float(1)),forKey:"westBounce")
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var changed = 0
            for y in stride(from:45,to:470,by:5) {
                for x in stride(from:100,to:1180,by:5) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if a-b>0.02 { changed += 1 }
                }
            }
            print(name,"lining light",changed)
            verify(changed>500,"Upper West roof light reaches lining in "+name)
        } else { verify(false,label+" missing") }
    }
    if name=="plaza-tile-grid" {
        // Fixed overhead view. Test both borders and the next pair of
        // repeats on the surrounding pavement across three courses.
        let scale = 400/tan(Float.pi/6)/4.6
        func sampleTile(_ offset:Float,_ row:Float) -> CGFloat {
            let x = Int(640-offset*scale), y = Int(400-row*scale)
            return rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
        }
        for col:Float in [-4.125,-3.075,-1.575,1.575,3.075,4.125] {
            var contrast:CGFloat = 0
            for row:Float in [-1.2,0,1.2] {
                contrast += sampleTile(col,row+0.075)-sampleTile(col,row+0.525)
            }
            print("Paving stagger",col,contrast)
            verify(contrast>0.12,"Paving squares fall between lane diamonds at "+String(col))
        }
    }
    if name=="plaza-light-wells" || name=="plaza-paving" {
        let screen = name=="plaza-light-wells"
        let label = screen ? "Plaza punched stainless steel" : "Plaza centre tiles"
        let key = screen ? "rimReflection" : "plazaBounce"
        if let material = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name==label}) {
            material.setValue(NSNumber(value:Float(0)),forKey:key)
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            material.setValue(NSNumber(value:Float(1)),forKey:key)
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var changed = 0
            for y in stride(from:220,to:790,by:4) {
                for x in stride(from:60,to:1220,by:4) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if a-b>0.015 { changed += 1 }
                }
            }
            print(name,"reflected light",changed)
            verify(changed>350,"Reflected light visible on "+label)
        } else { verify(false,label+" missing") }
    }
    if name == "tower-elevation" {
        if let skin = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="Tower pressed aluminium"}) {
            skin.setValue(NSNumber(value:Float(0)),forKey:"facetRelief")
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            skin.setValue(NSNumber(value:Float(1)),forKey:"facetRelief")
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            // The photo has visible relief immediately above both piers.
            // Exclude the underlying sheet seams by subtracting a second
            // render from the same camera with only the relief disabled.
            for x in [367,914] {
                var delta:CGFloat = 0, total:CGFloat = 0, warmth:CGFloat = 0
                for i in (x-29)..<(x+29) {
                    for j in 332..<372 {
                        let pixel = rep.colorAt(x:i,y:j)?.usingColorSpace(.sRGB)
                        let a = pixel?.greenComponent ?? 0
                        if let pixel { warmth += pixel.redComponent - pixel.blueComponent }
                        let b = ref.colorAt(x:i,y:j)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                        delta += a-b
                        total += abs(a-b)
                    }
                }
                print("Tower lower red minus blue",x,warmth/2320)
                verify(abs(warmth/2320-0.024)<0.04,
                       "Tower lower panels retain neutral daylight at "+String(x))
                print("Tower lower facets",x,total/2320,delta/2320)
                verify(total/2320>0.018 && total/2320<0.095 && abs(delta/2320)<0.018,
                       "Tower embossing visible at plaza scale without shifting mean exposure at "+String(x))
            }
        } else { verify(false,"Missing tower skin in plaza view") }
    }
    if name=="tower-sheets" || name=="tower-sheets-side" {
        if let skin = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="Tower pressed aluminium"}) {
            skin.setValue(NSNumber(value:Float(0)),forKey:"facetRelief")
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            skin.setValue(NSNumber(value:Float(1)),forKey:"facetRelief")
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var lit = 0, shaded = 0
            for y in stride(from:185,to:545,by:4) {
                for x in stride(from:550,to:1170,by:4) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if a-b>0.012 { lit += 1 }
                    if b-a>0.012 { shaded += 1 }
                }
            }
            print(name,"pressed faces",lit,shaded)
            verify(min(lit,shaded)>400,"Pressed triangles catch and lose light in "+name)
        } else { verify(false,"Tower cladding material") }
    }
    // Compare the same pane with and without exterior reflections.
    // Hold lighting, glass, framing and camera position fixed.
    if name=="hall-portal-threshold" {
        let surfaces = scene.rootNode.childNodes.compactMap { $0.geometry?.firstMaterial }
        for label in ["Entrance paving","Canopy column jackets"] {
            // The field, threshold, stripes and clay inserts are separate
            // materials. Disable all four together for the control image.
            let group = surfaces.filter { $0.name==label }
            let lighting = group.map { $0.shaderModifiers }
            guard group.count == (label=="Entrance paving" ? 4 : 1),
                  lighting.allSatisfy({ $0 != nil }) else {
                verify(false,label+" lighting missing")
                continue
            }
            for surface in group { surface.shaderModifiers = nil }
            let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            for (surface,shader) in zip(group,lighting) { surface.shaderModifiers = shader }
            let ref = NSBitmapImageRep(data:plain.tiffRepresentation!)!
            var brighter = 0
            for y in stride(from:220,to:780,by:5) {
                for x in stride(from:40,to:1240,by:5) {
                    guard let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                          let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    if a.redComponent-b.redComponent>0.035 { brighter += 1 }
                }
            }
            verify(brighter > (label=="Entrance paving" ? 3000 : 180),label+" brightened samples "+String(brighter))
        }
    }
    if name=="hall-entry-glass" || name=="hall-entry-inside" {
        if let pane = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="Entrance curtain wall"}),
           let shader = pane.shaderModifiers {
            pane.shaderModifiers = nil
            let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            pane.shaderModifiers = shader
            let ref = NSBitmapImageRep(data:plain.tiffRepresentation!)!
            var changed = 0
            for y in stride(from:80,to:720,by:5) {
                for x in stride(from:80,to:1200,by:5) {
                    guard let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                          let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    if abs(a.redComponent-b.redComponent)+abs(a.blueComponent-b.blueComponent)>0.06 { changed += 1 }
                }
            }
            verify(name=="hall-entry-glass" ? changed>800 : changed<80,
                   name+" exterior-only reflection samples changed "+String(changed))
        } else { verify(false,"Entrance curtain wall shader") }
    }
    // Compare a pane to the same view with only its glass removed.
    // Keep mullions and railings in both frames. Test the area above
    // the sill for transmitted detail and a visible tint.
    if name.hasPrefix("gallery-balcony-") || name == "tower-escalator-window" {
        let pane = name == "tower-escalator-window" ? "Tower escalator glazing" : "East balcony glazing"
        if let glass = scene.rootNode.childNodes.first(where:{ $0.geometry?.firstMaterial?.name == pane }) {
            glass.isHidden = true
            let clear = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            glass.isHidden = false
            let reference = NSBitmapImageRep(data:clear.tiffRepresentation!)!
            var samples = 0, tinted = 0, retained = 0
            for y in stride(from:40,to:490,by:6) {
                for x in stride(from:130,to:1150,by:6) {
                    guard let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                          let b = reference.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    let delta = abs(a.redComponent-b.redComponent)+abs(a.greenComponent-b.greenComponent)+abs(a.blueComponent-b.blueComponent)
                    samples += 1
                    if delta > 0.035 { tinted += 1 }
                    if delta < 0.55 { retained += 1 }
                }
            }
            verify(samples>10000 && tinted>samples/2 && retained*10>samples*9,
                   name+" retains the view with visible tint")
        } else { verify(false,name+" has glazing") }
    }
    // Project the virtual lamp images through the fixed 60 degree camera.
    // Compare each highlight with stone on either side of the same row.
    if name == "gallery-star" {
        func red(_ x:Int,_ y:Int) -> CGFloat {
            var sum:CGFloat = 0
            for i in -8...8 {
                for j in -8...8 {
                    sum += rep.colorAt(x:x+i,y:y+j)?.usingColorSpace(.sRGB)?.redComponent ?? 0
                }
            }
            return sum/289
        }
        let pale = min(red(435,356),red(845,356))
        let dark = max(red(640,356),red(264,356),red(1016,356))
        verify(pale>dark+0.25 && red(640,610)<pale-0.25,
               "East 2 green diamond surrounds pale stone and dark centre")
    }
    if name == "gallery-east2" {
        // Sample the tread through the left inner balustrade. Excessive
        // reflection makes the dark rubber as bright as the centre lane.
        func band(_ x:Int) -> CGFloat {
            var sum:CGFloat = 0
            for u in x..<(x+21) {
                for v in 440...455 {
                    sum += rep.colorAt(x:u,y:v)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                }
            }
            return sum/(21*16)
        }
        let belt = band(327), stone = band(630)
        print("East 2 belt and aisle",belt,stone)
        verify(belt>0.19 && belt<0.55 && stone>belt+0.095,
               "Moving belt remains distinct from stone through the East 2 glass")
    }
    if name == "galleria-stone" || name == "galleria-stone-open" {
        // The long beam crosses the lane centre between two sunlit panes.
        func patch(_ x:Int,_ y:Int) -> CGFloat {
            var sum:CGFloat = 0
            for u in (x-4)...(x+4) {
                for v in (y-4)...(y+4) {
                    sum += rep.colorAt(x:u,y:v)?.usingColorSpace(.sRGB)?.redComponent ?? 0
                }
            }
            return sum/81
        }
        let dark = patch(610,640)
        // The diagonal eave tie passes through x=520 at this row.
        let left = patch(450,640), tie = patch(520,640)
        let right = patch(790,640)
        print(name,"stone patches",left,tie,dark,right)
        if name == "galleria-stone-open" {
            verify(tie>0.25 && left>tie+0.11,"Eave tie projects onto the Galleria stone")
            verify(dark>0.25 && min(left,right)>dark+0.11,
                   "Galleria frame shade separates sunlit stone on both sides")
        } else {
            let samples = [left,tie,dark,right]
            let mean = samples.reduce(0,+)/4
            verify(samples.max()!-samples.min()!<0.09 && abs(mean-0.71)<0.095,
                   "Fabric diffuses the roof grid over pale Galleria paving")
        }
    }
    if name=="east-cover" {
        if let steel = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="East access plates"}),
           let tread = steel.diffuse.contents as? NSImage {
            steel.diffuse.contents = NSColor(white:0.598,alpha:1)
            let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            steel.diffuse.contents = tread
            let ref = NSBitmapImageRep(data:plain.tiffRepresentation!)!
            func variation(_ x:Int,_ y:Int) -> CGFloat {
                var mean:CGFloat = 0, square:CGFloat = 0
                for j in -24...24 {
                    for i in -24...24 {
                        let a = rep.colorAt(x:x+i,y:y+j)!.usingColorSpace(.sRGB)!.greenComponent
                        let b = ref.colorAt(x:x+i,y:y+j)!.usingColorSpace(.sRGB)!.greenComponent
                        mean += a-b
                        square += (a-b)*(a-b)
                    }
                }
                return sqrt(max(0,square/2401-pow(mean/2401,2)))
            }
            let near = variation(533,580), cross = variation(533,337), slab = variation(204,580)
            print("East tread variation along, across and off channel",near,cross,slab)
            verify(near>0.012 && cross>0.005 && slab<0.002,"East tread visible on both steel runs only")
        } else { verify(false,"East tread image") }
    }
    if name == "east-slab-one" || name == "east-slab-four" {
        let surfaces = scene.rootNode.childNodes.compactMap { $0.geometry?.firstMaterial }.filter {
            $0.name == "East access plates" || $0.name == "East sealed slab"
        }
        verify(surfaces.count == 2,name+" both floor materials present")
        for surface in surfaces {
            surface.setValue(NSNumber(value:Float(0)),forKey:"eastPolish")
            let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            surface.setValue(NSNumber(value:Float(1)),forKey:"eastPolish")
            let ref = NSBitmapImageRep(data:plain.tiffRepresentation!)!
            var changed = 0
            for y in stride(from:350,to:750,by:4) {
                for x in stride(from:60,to:1220,by:4) {
                    guard let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                          let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    if abs(a.redComponent-b.redComponent)>0.018 { changed += 1 }
                }
            }
            let plate = surface.name == "East access plates"
            print(name,surface.name ?? "",changed)
            verify(changed > (plate ? 100 : 600),name+" reflected light visible on "+(surface.name ?? ""))
        }
    }
    if name.hasPrefix("east-glass-") {
        let city = name=="east-glass-skyline", halls = name=="east-glass-neighbour"
        let component = city ? "cityReflection" : halls ? "hallReflection" : "roofReflection"
        let pane = scene.rootNode.childNodes.compactMap { $0.geometry?.firstMaterial }
            .first { $0.name=="East outer lantern glass" }
        verify(pane != nil,"East exterior material "+name)
        if let pane {
            pane.setValue(NSNumber(value:Float(0)),forKey:component)
            let dark = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            pane.setValue(NSNumber(value:Float(1)),forKey:component)
            let ref = NSBitmapImageRep(data:dark.tiffRepresentation!)!
            var reflected = 0, clipped = 0
            for y in stride(from:30,to:770,by:5) {
                for x in stride(from:40,to:1240,by:5) {
                    guard let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                          let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    if abs(a.greenComponent-b.greenComponent)>0.035 {
                        reflected += 1
                        if a.greenComponent>0.95 { clipped += 1 }
                    }
                }
            }
            verify(reflected>250 && clipped*10<reflected,"East reflected light "+name+" samples "+String(reflected)+" clipped "+String(clipped))
        }
    }
    if name == "east-lantern-one" || name == "east-lantern-four" {
        if let liner = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="East roof lining"}) {
            liner.setValue(NSNumber(value:Float(0)),forKey:"linerDaylight")
            let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            liner.setValue(NSNumber(value:Float(1)),forKey:"linerDaylight")
            let ref = NSBitmapImageRep(data:plain.tiffRepresentation!)!
            var lit = 0, below = 0
            for y in stride(from:10,to:790,by:4) {
                for x in stride(from:40,to:1240,by:4) {
                    guard let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                          let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    if a.blueComponent-b.blueComponent>0.04 {
                        if y<500 { lit += 1 }
                        if y>680 { below += 1 }
                    }
                }
            }
            print(name,"liner and lower samples",lit,below)
            verify(lit>500 && below<15,name+" daylight reaches the roof lining without spilling onto the slab")
        } else { verify(false,"East roof lining material") }
        if let steel = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="East lantern steel"}) {
            steel.setValue(NSNumber(value:Float(0)),forKey:"eastBounce")
            let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            steel.setValue(NSNumber(value:Float(1)),forKey:"eastBounce")
            let ref = NSBitmapImageRep(data:plain.tiffRepresentation!)!
            var lit = 0, below = 0
            for y in stride(from:10,to:790,by:4) {
                for x in stride(from:40,to:1240,by:4) {
                    guard let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                          let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB) else { continue }
                    if a.blueComponent-b.blueComponent>0.04 {
                        if y<500 { lit += 1 }
                        if y>680 { below += 1 }
                    }
                }
            }
            print(name,"truss and lower samples",lit,below)
            verify(lit>500 && below<15,name+" light reaches trusses and preserves the lower walls")
        } else { verify(false,"East lantern material") }
    }
    let deskView = name.hasPrefix("hall-desk-stone")
    if deskView || name == "hall-stone-guide" || name == "hall-stone-columns" {
        let reflectionKey = deskView ? "deskReflection" : "hallReflection"
        if let stone = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="Entrance Hall polished stone"}) {
            stone.setValue(NSNumber(value:Float(0)),forKey:reflectionKey)
            let plain = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            stone.setValue(NSNumber(value:Float(1)),forKey:reflectionKey)
            let ref = NSBitmapImageRep(data:plain.tiffRepresentation!)!
            var changed = 0
            for y in stride(from:420,to:795,by:5) {
                for x in stride(from:100,to:1180,by:5) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if abs(a-b)>0.022 { changed += 1 }
                }
            }
            print(name,"reflection samples",changed)
            verify(changed > (deskView ? 100 : 650),"Hall reflections affect the visible floor in "+name)
        } else { verify(false,"Entrance Hall stone material available") }
    }
    if name == "hall-polish" || name == "hall-polish-end" {
        let pairs:[Float] = name == "hall-polish" ? [82.5,86.9,91.3,95.7] : [140.8]
        let focal = 400/tan(Float.pi/6)
        let drop = pos.y+16.53-2*(World.deck+0.07)
        var visible = 0
        for pair in pairs {
            for offset:Float in [-0.32,0.32] {
                let run = pair+offset-pos.x
                let depth = run*cos(pitch)-drop*sin(pitch)
                let row = Int((400+focal*(drop*cos(pitch)+run*sin(pitch))/depth).rounded())
                for side:Float in [-1,1] {
                    let col = Int((640+side*focal*4.08/depth).rounded())
                    guard (16..<1264).contains(col), (0..<800).contains(row) else { continue }
                    func sample(_ x:Int) -> CGFloat {
                        rep.colorAt(x:x,y:row)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    }
                    if sample(col) > (sample(col-16)+sample(col+16))/2+0.049 { visible += 1 }
                }
            }
        }
        verify(visible>=pairs.count*3,"Paired pendant reflections on "+name)
    }
    if name.hasPrefix("pier-reflection-") {
        if let glass = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="Pier glazing"}) {
            glass.setValue(NSNumber(value:Float(0)),forKey:"nearReflection")
            let flat = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            glass.setValue(NSNumber(value:Float(1)),forKey:"nearReflection")
            let ref = NSBitmapImageRep(data:flat.tiffRepresentation!)!
            var changed = 0, sum = 0
            for y in stride(from:260,to:440,by:2) {
                for x in stride(from:320,to:810,by:2) {
                    let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    let b = ref.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.greenComponent ?? 0
                    if a-b>0.035 { changed += 1; sum += x }
                }
            }
            let center = Double(sum)/Double(max(1,changed))
            print(name,"display reflection samples and centre",changed,center)
            verify(changed>250,"Plaza housing reflected in "+name)
            if name=="pier-reflection-front" { cabinetReflectionX = center }
            else { verify((cabinetReflectionX ?? center)-center>20,"Display reflection shifts left on sidestep") }
        } else { verify(false,"Missing pier reflection material") }
    }
    if name.hasPrefix("tower-skyline") {
        if let geo = scene.rootNode.childNodes.compactMap({ $0.geometry }).first(where: {
            $0.firstMaterial?.name == "Pier glazing"
        }) {
            let original = geo.materials
            geo.materials = [SceneBuilder.pierGlazing([],frontage:SceneBuilder.frontageBounds(world))]
            let clear = renderer.snapshot(atTime:0,with:CGSize(width:1280,height:800),antialiasingMode:.multisampling4X)
            geo.materials = original
            let reference = NSBitmapImageRep(data:clear.tiffRepresentation!)!
            var changed = 0
            for y in stride(from:220,to:525,by:3) {
                for x in stride(from:540,to:780,by:3) {
                    if let a = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                       let b = reference.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                       b.greenComponent-a.greenComponent>0.009 { changed += 1 }
                }
            }
            print(name,"skyline samples",changed)
            verify(changed>50,"Mapped towers visible in "+name)
        } else { verify(false,"Pier glass available for reflection comparison") }
    }
    if name == "pier-parking" || name == "tower-ceiling-panels" || name == "rooftop-plaza-axis" || name == "tower-point" || name == "tower-elevation" || name == "plaza-drive-island" || name == "tower-braces" || name == "east-cover" {
        // Fixed camera patches on the tower, atrium glazing and East service runs.
        // Mean sRGB brightness, not physical luminance. Allow for different GPUs.
        func brightness(_ x:Int,_ y:Int, radius:Int = 24) -> CGFloat {
            var sum:CGFloat = 0
            for j in -radius...radius {
                for i in -radius...radius {
                    guard let c = rep.colorAt(x:x+i,y:y+j)?.usingColorSpace(.sRGB) else { continue }
                    sum += 0.2126*c.redComponent+0.7152*c.greenComponent+0.0722*c.blueComponent
                }
            }
            return sum/CGFloat((radius*2+1)*(radius*2+1))
        }
        if name == "pier-parking" {
            // White stall lines must remain brighter than the shaded asphalt.
            var visible = 0
            for x in stride(from:920,through:1160,by:40) {
                if (610...775).contains(where: { brightness(x,$0,radius:0)>0.59 }) { visible += 1 }
            }
            verify(visible>=6,"South service lane parking lines legible under gallery")
        } else if name == "plaza-drive-island" {
            // A uniform gradient has no horizontal variation here. Keep
            // samples above the canopy and clear of the sloping tower.
            var span:CGFloat = 0
            for y in stride(from:18,through:128,by:10) {
                let row = stride(from:654,through:1260,by:12).map { brightness($0,y,radius:3) }
                span = max(span,row.max()! - row.min()!)
            }
            let crown = brightness(696,515,radius:23)
            let skirt = brightness(696,590,radius:18)
            print("Driveway sky range, evergreen crown and skirt",span,crown,skirt)
            verify(span>0.035 && span<0.39,"Visible cirrus above the waterfront")
            verify(crown>skirt+0.015 && skirt>0.025,"Evergreen shade deepens beneath the crown")
            let upper = brightness(366,117,radius:18)
            let middle = brightness(426,174,radius:18)
            let lower = brightness(406,280,radius:18)
            print("Tower bay metal brightness",upper,middle,lower)
            verify(abs(upper-0.316)<0.13 && abs(middle-0.340)<0.13 && abs(lower-0.314)<0.13,
                   "Waterfront aluminium stays within the shaded photo range")
        } else if name == "tower-ceiling-panels" {
            let field = brightness(640,320,radius:62)
            let cheek = brightness(230,400,radius:30)
            print("Tower overhead sheet and inward return brightness",field,cheek)
            verify(field>0.46 && field<0.73 && cheek>0.32 && cheek<0.79,
                   "Tower underside catches plaza light on panels and inclined returns")
        } else if name == "rooftop-plaza-axis" {
            let raked = brightness(600,355), vertical = brightness(600,451)
            print("West Atrium inclined and upright glass",raked,vertical)
            verify(raked>0.08 && raked<0.38 && vertical-raked>0.16 && vertical<0.85,
                   "West Atrium window bands remain distinct across plaza")
        } else if name == "east-cover" {
            // Paired samples either side of the East 1 utility junction.
            let slab = brightness(204,580), lid = brightness(533,580)
            let cross = brightness(533,337)
            print("East slab and two steel plate brightness samples",slab,lid,cross)
            verify(slab>0.59 && slab<0.92 && slab-max(lid,cross)>0.06 && min(lid,cross)>0.35,
                   "Both service runs distinguishable from pale slab")
        } else if name == "tower-point" {
            let left = brightness(610,290), right = brightness(670,290)
            let sheet = min(brightness(420,290),brightness(860,290))
            verify(min(left,right)>0.05 && max(left,right)<sheet*0.53,
                   "Both sides of the recessed ridge sit in shade")
        } else if name == "tower-braces" {
            let glazing = brightness(622,307)
            let web = brightness(612,258,radius:3), recess = brightness(576,258,radius:3)
            print("Pier web and recess",web,recess)
            verify(web-recess>0.085,"Painted pier diagonal visible through station glazing")
            print("Tower centre pier glass brightness",glazing)
            verify(glazing>0.19 && glazing<0.33,"Recessed tower glazing stays shaded")
        } else {
            let tip = brightness(365,155), base = brightness(422,355), opening = brightness(640,250)
            let opposite = brightness(915,155)
            print("Tower upper, lower and recess brightness",tip,base,opening)
            print("Tower opposite sheet brightness",opposite)
            // Registered 49 px patches from the official station view.
            // Allow for exposure and GPU variation while bounding asymmetry.
            for x in [495,785] {
                let cap = brightness(x,443,radius:8)
                let skySlot = brightness(x,520,radius:8)
                print("Pier inward return",x,cap,skySlot)
                verify(cap<0.43 && skySlot>cap+0.045,"Tower soffit shades the upper return at "+String(x))
            }
            let otherBase = brightness(858,355)
            let underside = brightness(640,389,radius:12)
            let grille = brightness(640,426,radius:5)
            let farArm = brightness(640,455,radius:6)
            print("Tower axis grille and far arm",grille,farArm)
            verify(grille<0.21 && farArm>0.31 && farArm-grille>0.15,
                   "Recessed centre grille stands out against the far ceiling")
            print("Tower opposite base and near soffit",otherBase,underside)
            verify(abs(tip-0.67)<0.085 && abs(opposite-0.65)<0.085 && abs(tip-opposite)<0.085,
                   "Both tower faces catch diffuse plaza light")
            verify(abs(base-0.43)<0.08 && abs(otherBase-0.42)<0.08 && abs(base-otherBase)<0.065,
                   "Both lower tower faces retain their shaded gradient")
            verify(abs(underside-0.225)<0.086 && min(base,otherBase)-underside>0.09,
                   "Station approach sees shadow under the near arm")
            verify(tip>0.54 && tip<0.86 && tip-base>0.08 && base-opening>0.06,"Cladding daylight gradient and shaded opening")
        }
    }
    let southHallView = name.hasPrefix("garage-") || name.hasPrefix("south-solar-") || name.hasPrefix("south-meeting-") || name.hasPrefix("south-three-") || name.hasPrefix("ariake-yard-") || name.hasPrefix("pier-gate-") || name.hasPrefix("south-yard-") || name.hasPrefix("south-hall-") || name.hasPrefix("south-grid-") || name.hasPrefix("south-pits-")
    if southHallView || name.hasPrefix("west-cap-") || name.hasPrefix("conference-") || name.hasPrefix("west-staff") || name.hasPrefix("west5-") || name.hasPrefix("west2-room") || name.hasPrefix("west-bays") || name.hasPrefix("west-corner") || name.hasPrefix("west-services") || name.hasPrefix("west-lift") || ["west-bank","west-combs","west-head","west-midrise","west-rise"].contains(name) || name.hasPrefix("west-approach") || name=="west-folds" || name=="west-inlays" || name.hasPrefix("east-") || name.hasPrefix("garden-") || name.hasPrefix("court-") || name.hasPrefix("street-") || name.hasPrefix("eastway-") || name.hasPrefix("north-") || name.hasPrefix("gallery-") || name == "galleria" || name.hasPrefix("galleria-") || name.hasPrefix("hall-") || name == "entrance-hall" || name.hasPrefix("plaza-") || name.hasPrefix("tower-") || name.hasPrefix("rooftop-") || name.hasPrefix("west-hall-") || name.hasPrefix("west-upper-") || name == "west-combined" || name == "west2-lookout" {
        // Metal substitutes magenta on material compilation failure.
        if name=="hall-south-wc-stalls" {
            // The green cap of the old 1F portrait sign crossed the aisle.
            var green = 0
            for y in stride(from:445,to:620,by:2) {
                for x in stride(from:480,to:720,by:2) {
                    if let c = rep.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),
                       c.greenComponent > c.redComponent+0.12 && c.greenComponent > c.blueComponent+0.07 { green += 1 }
                }
            }
            verify(green==0,"South 2F aisle clear of green 1F marker")
        }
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
shot("office722", V3(18.7, 45.13, 33.3), yaw: -0.45, pitch: -0.12, worldSpace: true)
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
shot("conference-8f-hall",V3(19.78,54.18,28.7),yaw:1.56,pitch:0.016,worldSpace:true)
shot("conference-8f-west",V3(-27.97,54.18,11.14),yaw:0.08,pitch:0,worldSpace:true)
shot("conference-8f-services",V3(16.92,54.18,24.94),yaw:1.39,pitch:0.03,worldSpace:true)
shot("conference-8f-basin",V3(10.5,54.18,-22.58),yaw:1.29,pitch:-0.07,worldSpace:true)

shot("conference-dining",V3(7.83,54.18,-31.55),yaw:0.75,pitch:-0.045,worldSpace:true)
shot("conference-dining-terrace",V3(2.26,54.32,-35.02),yaw:-0.97,pitch:-0.12,worldSpace:true)
shot("tower-garden-view",V3(11.9,56.82,-42.2),yaw:-1.93,pitch:-0.34,worldSpace:true)
shot("conference-dining-window",V3(0.8,54.18,-35.84),yaw:-0.91,pitch:-0.17,worldSpace:true)
shot("conference-dining-entry",V3(17.4,54.18,-29.08),yaw:1.49,pitch:0.052,worldSpace:true)
shot("conference-dining-private",V3(-11.8,54.18,-29.66),yaw:1.71,pitch:-0.15,worldSpace:true)

shot("conference-clock",V3(22.85,36.73,-0.11),yaw:.pi/2,pitch:0.045,worldSpace:true)
shot("conference-clock-detail",V3(19.86,36.73,0),yaw:.pi/2,pitch:0.09,worldSpace:true)
shot("conference-escalator-base",V3(21.03,36.73,-12.4),yaw:-2.62,pitch:0.04,worldSpace:true)
shot("conference-escalator-up",V3(26.77,36.73,-14.56),yaw:3.03,pitch:0.29,worldSpace:true)
shot("conference-lounge-arc",V3(-25.05,36.73,-7.42),yaw:-2.76,pitch:0.032,worldSpace:true)
shot("conference-lounge-seats",V3(-22.42,36.73,4.82),yaw:0.61,pitch:-0.13,worldSpace:true)
shot("lobby6", V3(-16.8,36.73,9.55),yaw:-0.19,pitch:-0.08)
shot("support6", V3(36.86,36.73,13.74),yaw:0,pitch:0.15)
shot("office621", V3(40.25,36.73,12.6),yaw:3.03,pitch:-0.13)
shot("office623", V3(-22.37,36.73,25.55),yaw:2.66,pitch:-0.13)
for (name,file) in [("605 Ceiling","605-ceiling"),("610 Window Bay","610-window"),("607 Theatre","607-theatre"),
                    ("602 Station Window","602-window"),("609 Bay Window","609-window")] {
    let dest = world.teleports.first { $0.name==name }!
    shot("conference-"+file,dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("room601", V3(21.6, 36.73, -24.1), yaw: 1.1, pitch: -0.14)
shot("room602", V3(9.15, 36.73, -24.4), yaw: -1, pitch: -0.14)
shot("room603", V3(7.3, 36.73, -24.4), yaw: 1, pitch: -0.14)
shot("room604", V3(-5.1, 36.73, -24.4), yaw: -1, pitch: -0.14)
shot("room606", V3(-4.4, 36.73, -15.7), yaw: -2.34, pitch: -0.15)
shot("room607", V3(20.1, 36.73, -1.99), yaw: 2.04, pitch: -0.15)
shot("room608", V3(-4.35, 36.73, 8.8), yaw: -0.9, pitch: -0.15)
shot("room610", V3(-5.2, 36.73, 17.4), yaw: -2, pitch: -0.1)
for dest in world.teleports where dest.name=="8F Classroom" || dest.name=="8F Meeting Doors" {
    let name = dest.name=="8F Classroom" ? "classroom" : "doors"
    shot("conference-8f-"+name,dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("room801", V3(3.42, 54.18, 17.55), yaw: -2.1, pitch: -0.17)
shot("room802", V3(3.72, 54.18, 27.64), yaw: -2.17, pitch: -0.1)
for (name,file) in [("805 Anteroom","805-anteroom"),("805 Window View","805-window"),("804 Boardroom","804-boardroom")] {
    let dest = world.teleports.first { $0.name==name }!
    shot("conference-"+file,dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("room803", V3(2.2, 54.18, 27.13), yaw: 2.72, pitch: -0.22)
shot("room804", V3(-22.9, 54.18, -5.22), yaw: 1.36, pitch: -0.14)
shot("room805", V3(-22.9, 54.18, -1.13), yaw: .pi / 2, pitch: -0.15)
shot("conference-bolsters",V3(-10.33,45.14,-1.55),yaw:-1.97,pitch:-0.45,worldSpace:true)
shot("conference-pan",V3(-9.7,44.86,1.47),yaw:-1.07,pitch:-0.61,worldSpace:true)
shot("conference-cloak-well",V3(31.45,44.96,-6.55),yaw:-0.71,pitch:0.42,worldSpace:true)
shot("conference-cloak-seating",V3(31.45,44.96,-6.55),yaw:1.42,pitch:0.02,worldSpace:true)
shot("conference-cloak-counter",V3(31.45,44.96,-6.55),yaw:-0.29,pitch:0.04,worldSpace:true)
shot("conference-cloak-corridor",V3(31.45,44.96,-6.55),yaw:2.93,pitch:0.05,worldSpace:true)
shot("conference-cloak-return",V3(31.45,44.96,-6.55),yaw:-1.9,pitch:0.1,worldSpace:true)
shot("conference-cloak-relief",V3(31.45,44.96,-6.55),yaw:-1.13,pitch:0.09,worldSpace:true)
shot("conference-service-east",V3(38.01,45.13,21.46),yaw:1.59,pitch:0,worldSpace:true)
shot("conference-service-lockers",V3(-11.86,45.13,-27.43),yaw:-0.32,pitch:-0.15,worldSpace:true)
shot("conference-service-screen",V3(15.98,45.13,29.72),yaw:1.59,pitch:-0.05,worldSpace:true)
shot("conference-service-basins",V3(13.92,45.13,-35.72),yaw:2.54,pitch:-0.12,worldSpace:true)
shot("conference-service-pantry",V3(-28.63,45.13,8.43),yaw:0.46,pitch:-0.16,worldSpace:true)
shot("conference-foyer-north",V3(-9.9,45.13,-23.7),yaw:-1.4,pitch:0.012,worldSpace:true)
shot("conference-foyer-south",V3(9.16,45.13,23.08),yaw:1.86,pitch:0.015,worldSpace:true)
shot("conference-foyer-ramp",V3(-4.55,45.13,20.34),yaw:-1.67,pitch:0.06,worldSpace:true)
shot("conference-foyer-stair",V3(10.45,45.13,-26.48),yaw:-2.51,pitch:0.01,worldSpace:true)
shot("conference-foyer-window",V3(0.8,45.13,21.17),yaw:.pi,pitch:0.035,worldSpace:true)
shot("conference-foyer-return",V3(13.9,46.09,-19.4),yaw:-3.04,pitch:-0.2,worldSpace:true)
shot("conference-address",V3(0.19,45.01,0),yaw:.pi/2,pitch:-0.68,worldSpace:true)
shot("conference-plates",V3(-1.51,45,1.25),yaw:1.87,pitch:-0.31,worldSpace:true)
shot("conference-diagonal",V3(5.3,52.52,13.67),yaw:.pi/2,pitch:-1.35,worldSpace:true)
shot("conference-plan",V3(0.8,52.39,0),yaw:.pi/2,pitch: -.pi/2,worldSpace:true)
shot("conference-glazing",V3(1,48.7,7.2),yaw:0.04,pitch:0.082,worldSpace:true)
shot("conference-gallery",V3(-10.92,45.88,4.1),yaw:-1.14,pitch:0.07,worldSpace:true)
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
let freightWallView = world.teleports.first { $0.name=="East 7 Freight Wall" }!
shot("east-7-freight-wall",freightWallView.pos+V3(0,Player.eye,0),yaw:freightWallView.yaw,pitch:freightWallView.pitch,worldSpace:true)
let crossingView = world.teleports.first { $0.name=="East 7 Utility Crossing" }!
shot("east-7-crossing",crossingView.pos+V3(0,Player.eye,0),yaw:crossingView.yaw,pitch:crossingView.pitch,worldSpace:true)
shot("east-8-crossing",V3(581.5,Player.eye,44.2),yaw:0.31,pitch:-0.49,worldSpace:true)
shot("east-7-wide", V3(588, Player.eye, -28), yaw: -0.65, pitch: 0.14)
for (i, dest) in southHallStops.enumerated() {
    shot("south-hall-\(i + 1)", dest.pos + V3(0, Player.eye, 0), yaw: dest.yaw, pitch: dest.pitch)
}
shot("south-yard-inland1",V3(-6.32,1.58,279),yaw:-1.57,pitch:-0.22,worldSpace:true)
shot("south-yard-inland2",V3(-6.32,1.58,348.5),yaw:-1.57,pitch:-0.22,worldSpace:true)
shot("south-yard-exit",V3(-4.66,1.58,282.2),yaw:-2.64,pitch:0.035,worldSpace:true)
shot("south-yard-columns",V3(-3.95,1.58,263.4),yaw:-2.83,pitch:-0.06,worldSpace:true)
shot("south-yard-stencil",V3(-4.6,1.58,346),yaw:-1.57,pitch:-0.57,worldSpace:true)
shot("south-yard-line",V3(-4.68,1.58,362.1),yaw:-0.25,pitch:-0.09,worldSpace:true)
shot("ariake-yard-overview",V3(-24,151,329),yaw:-1.98,pitch:-0.95,worldSpace:true)
shot("ariake-yard-west",V3(77,31,334),yaw:0.05,pitch:-0.19,worldSpace:true)
shot("ariake-yard-road",V3(4.78,1.58,305),yaw:3.07,pitch:0.03,worldSpace:true)
shot("ariake-yard-south",V3(1.46,16.58,327.8),yaw:-1.99,pitch:-0.13,worldSpace:true)
shot("ariake-yard-p3",V3(-6,World.upper+14,426),yaw:-2.34,pitch:-0.18,worldSpace:true)
shot("ariake-yard-siding",V3(48,7.2,358),yaw:-0.63,pitch:-0.17,worldSpace:true)
shot("ariake-yard-curve",V3(35,22,278),yaw:-0.29,pitch:-0.44,worldSpace:true)
shot("ariake-yard-roofs",V3(29,109,618),yaw:0.26,pitch:-0.75,worldSpace:true)
shot("south-yard-drive",V3(4.78,1.58,305),yaw:3.07,pitch:-0.04,worldSpace:true)
shot("south-yard-screen",V3(-6,1.58,349),yaw:-1.57,pitch:0.03,worldSpace:true)
shot("south-yard-cove",V3(-4,1.58,344),yaw:2.73,pitch:0.06,worldSpace:true)
shot("south-yard-high",V3(0.54,u+1.58,340),yaw:2.35,pitch:0.52,worldSpace:true)
shot("south-yard-span",V3(-3,1.58,267),yaw:3.04,pitch:0.34,worldSpace:true)
shot("south-yard-jamb",V3(-1.9,1.58,351.5),yaw:1.91,pitch:0.075,worldSpace:true)
shot("south-yard-1",V3(0.96,1.58,279),yaw:1.57,pitch:0.09,worldSpace:true)
shot("south-yard-2",V3(-2.4,1.58,336),yaw:2.82,pitch:0.12,worldSpace:true)
shot("south-yard-3",V3(1.04,u+1.58,286.75),yaw:1.57,pitch:0.17,worldSpace:true)
shot("south-yard-4",V3(-2,u+1.58,341),yaw:2.83,pitch:0.14,worldSpace:true)
shot("south-yard-end1",V3(-57.6,1.58,219),yaw:.pi,pitch:0.1,worldSpace:true)
shot("south-yard-end3",V3(-57,u+1.58,232),yaw:.pi,pitch:0.08,worldSpace:true)
shot("south-yard-hall3",V3(-57,u+1.58,262),yaw:0,pitch:0.075,worldSpace:true)
shot("south-yard-turn",V3(-36,u+1.58,233),yaw:-1.69,pitch:0.03,worldSpace:true)
shot("south-yard-return",V3(-16,u+1.58,279.5),yaw:-1.56,pitch:0.05,worldSpace:true)
shot("south-yard-side",V3(-2,1.58,274),yaw:2.05,pitch:0.17,worldSpace:true)
shot("south-grid-one-sign",V3(-57,Player.eye,278),yaw:1.96,pitch:0.21,worldSpace:true)
shot("south-grid-four-sign",V3(-59,u+Player.eye,349),yaw:1.91,pitch:0.21,worldSpace:true)
shot("south-grid-balcony",V3(-81,d+Player.eye,306.6),yaw:-0.98,pitch:-0.19,worldSpace:true)
shot("south-grid-ascent",V3(-81,4.5+Player.eye,302.75),yaw:3.14,pitch:0.05,worldSpace:true)
shot("south-grid-concourse-car",V3(-94.55,d+Player.eye,291.48),yaw:-1.5708,pitch:0.16,worldSpace:true)
shot("south-grid-gallery-car",V3(-94.55,u+Player.eye,362.08),yaw:-1.5708,pitch:0.16,worldSpace:true)
shot("south-grid-car-approach",V3(-95,d+Player.eye,296.6),yaw:-0.57,pitch:0.1,worldSpace:true)
shot("south-grid-lift",V3(-83.65,Player.eye,305.48),yaw:1.5708,pitch:0,worldSpace:true)
shot("south-grid-stairs",V3(-85.5,Player.eye,291.3),yaw:3.08,pitch:0.31,worldSpace:true)
shot("south-grid-landing",V3(-86.6,d+Player.eye,378.6),yaw:0.03,pitch:-0.31,worldSpace:true)
shot("south-grid-lobby",V3(-76,Player.eye,305.48),yaw:1.5708,pitch:0.08,worldSpace:true)
shot("south-grid-lift-upper",V3(-83.6,d+Player.eye,376.08),yaw:1.5708,pitch:0,worldSpace:true)
shot("south-grid-lift-turn",V3(-90.6,d+Player.eye,310.2),yaw:-0.85,pitch:0,worldSpace:true)
shot("south-grid-arrival",V3(-78.207,d+Player.eye,222.146),yaw:2.3562,pitch:0.08,worldSpace:true)
shot("south-grid-transfer",V3(-81.68,World.southLanding+Player.eye,221.58),yaw:2.3562,pitch:0.02,worldSpace:true)
shot("south-grid-arrival-top",V3(-87.75,u+Player.eye,231.68),yaw:-0.7854,pitch:0.07,worldSpace:true)
shot("south-grid-terrace",V3(-105.2,World.southLanding+Player.eye,41),yaw:3.14159,pitch:0,worldSpace:true)
shot("south-grid-terrace-end",V3(-104.3,World.southLanding+Player.eye,203),yaw:3.14159,pitch:0.07,worldSpace:true)
shot("south-grid-terrace-return",V3(-105,World.southLanding+Player.eye,175),yaw:0,pitch:0,worldSpace:true)
shot("south-grid-terrace-lift",V3(-105,World.southLanding+Player.eye,31.2),yaw:-1.5708,pitch:0.05,worldSpace:true)
shot("south-grid-crossing",V3(-66.08,u+Player.eye,197),yaw:3.14159,pitch:0.08,worldSpace:true)
shot("south-grid-bay-entry",V3(-67.81,u+Player.eye,228.93),yaw:0.7854,pitch:0.08,worldSpace:true)
shot("south-grid-bay-kitchen",V3(-69.81,u+Player.eye,226.29),yaw:1.16,pitch:-0.04,worldSpace:true)
shot("south-grid-bay-window",V3(-91.24,u+Player.eye,226.18),yaw:-0.79,pitch:-0.08,worldSpace:true)
shot("south-grid-bay-order",V3(-71.96,u+Player.eye,223.42),yaw:2.3562,pitch:0.1,worldSpace:true)
shot("south-grid-crossing-doors",V3(-65,u+Player.eye,220),yaw:2.95,pitch:0.1,worldSpace:true)
shot("south-grid-crossing-out",V3(-69,u+Player.eye,228.8),yaw:-0.88,pitch:0.1,worldSpace:true)
shot("south-grid-rooflight",V3(-72,u+Player.eye,239),yaw:0.73,pitch:0.82,worldSpace:true)
shot("south-grid-crossing-air",V3(-80,63,182),yaw:-2.98,pitch:-0.88,worldSpace:true)
shot("south-grid-rest",V3(-79.2,World.southLanding+Player.eye,218.32),yaw:-2.46,pitch:-0.07,worldSpace:true)
shot("south-grid-bento",V3(-70.1,World.southLanding+Player.eye,223.94),yaw:2.46,pitch:-0.035,worldSpace:true)
shot("south-grid-drinks",V3(-63.35,World.southLanding+Player.eye,233.8),yaw:2.69,pitch:-0.13,worldSpace:true)
shot("south-grid-benches",V3(-75.7,World.southLanding+Player.eye,241),yaw:-0.96,pitch:-0.12,worldSpace:true)
shot("south-grid-span",V3(-65,u+Player.eye,345),yaw:-0.59,pitch:0.46,worldSpace:true)
shot("south-grid-bearing",V3(-54,u+Player.eye,333),yaw:-0.5,pitch:0.86,worldSpace:true)
shot("south-grid-return",V3(-32,u+Player.eye,261),yaw:2.76,pitch:0.13,worldSpace:true)
shot("south-timber-light",V3(-53.5,Player.eye,277),yaw:2.76,pitch:0.82,worldSpace:true)
shot("south-centre-lower",V3(-32,Player.eye,261),yaw:2.76,pitch:0.13,worldSpace:true)
shot("south-centre-upper",V3(-32,u+Player.eye,261),yaw:2.76,pitch:0.13,worldSpace:true)
shot("south-bearing",V3(-45,Player.eye,284),yaw:2.23,pitch:0.85,worldSpace:true)
shot("south-column-foot",V3(-51.85,Player.eye,354.5),yaw:-2.25,pitch:-0.44,worldSpace:true)
shot("south-pits-drain",V3(-64.34,0.82,286.89),yaw:0.08,pitch:-0.71,worldSpace:true)
shot("south-pits-drain-upper",V3(-53.13,u+1.2,275.6),yaw:0.04,pitch:-0.62,worldSpace:true)
shot("south-pits-lower",V3(-62.9,1.58,289.27),yaw:0.84,pitch:-0.67,worldSpace:true)
shot("south-pits-upper",V3(-54.3,u+1.58,283.62),yaw:0.46,pitch:-0.76,worldSpace:true)
shot("south-pits-row",V3(-76,u+1.58,295.2),yaw:-1.42,pitch:-0.22,worldSpace:true)
shot("south-grid-lower",V3(-60,1.58,279.7),yaw:-2.39,pitch:0.33,worldSpace:true)
shot("south-grid-services",V3(-55,u+8.5,347),yaw:-2.6,pitch:0.62,worldSpace:true)
shot("south-grid-upper",V3(-58,u+1.58,347),yaw:-2.51,pitch:0.4,worldSpace:true)
shot("south-pits-overview",V3(-49.5,u+11.8,290),yaw:0,pitch:-1.43,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="South Hall 3"}) {
    print("South 3 startArea",i+1)
}
shot("south-five-corridor",V3(-80.62,south5+Player.eye,391.8),yaw:-1.93,pitch:0.025,worldSpace:true)
shot("south-meeting-clock",V3(-69.86,u+Player.eye,395.82),yaw:0,pitch:0.32,worldSpace:true)
shot("south-meeting-phone",V3(-76.94,south5+Player.eye,395.89),yaw:0.24,pitch:-0.16,worldSpace:true)
shot("south-meeting-air",V3(-78.63,south5+Player.eye,394.52),yaw:-1.74,pitch:0.46,worldSpace:true)
shot("south-meeting-5",V3(-74.35,south5+Player.eye,396.18),yaw:1.12,pitch:-0.095,worldSpace:true)
shot("south-meeting-6",V3(-67.98,south5+Player.eye,395.85),yaw:1.31,pitch:-0.08,worldSpace:true)
shot("south-five-stairs",V3(-90.91,u+Player.eye,395.35),yaw:-1.34,pitch:0.2,worldSpace:true)
shot("south-four-rooms",V3(-57.7,u+Player.eye,387.2),yaw:2.94,pitch:0.045,worldSpace:true)
shot("south-meeting-1",V3(-73.2,u+Player.eye,394.69),yaw:-1.93,pitch:-0.165,worldSpace:true)
shot("south-meeting-3",V3(-35.65,u+Player.eye,395.68),yaw:1.56,pitch:-0.15,worldSpace:true)
shot("south-frame",V3(-48,u+Player.eye,281),yaw:2.72,pitch:0.79,worldSpace:true)
shot("south-grid",V3(-48,Player.eye,281),yaw:2.72,pitch:0.79,worldSpace:true)
if let roof = world.teleports.first(where:{$0.name == "South Solar Roofs"}) {
    shot("south-solar-flight",roof.pos+V3(0,Player.eye,0),yaw:roof.yaw,pitch:roof.pitch,worldSpace:true)
}
shot("south-solar-plan",V3(-49.5,162,322),yaw:.pi/2,pitch:-1.5707,worldSpace:true)
shot("south-solar-edge",V3(-103,41,391),yaw:-0.49,pitch:-0.34,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="South Solar Roofs"}) {
    print("Solar roofs startArea",i+1)
}
if let plant = world.teleports.first(where:{$0.name=="South Roof Plant"}) {
    verify(plant.fly && plant.pos.y>30,"South plant viewpoint clears gallery roof")
    shot("south-solar-plant",plant.pos+V3(0,Player.eye,0),yaw:plant.yaw,pitch:plant.pitch,worldSpace:true)
}
shot("south-solar-fan",V3(-95.8,31.1,386.4),yaw:-0.97,pitch:-0.69,worldSpace:true)
shot("south-solar-seams",V3(-71,42,362),yaw:-1.4,pitch:-0.57,worldSpace:true)
shot("south-roofs", V3(32, 140, 454), yaw: 0.55, pitch: -0.65)
for (i, dest) in westHallStops.enumerated() {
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
    let entrance = world.teleports.firstIndex(where:{$0.name=="West Atrium Shutters"})
    func rearView(_ state:String) {
        guard let i = entrance else { verify(false,"Atrium shutter viewpoint");return }
        let v = world.teleports[i]
        print("West atrium shutter startArea",i+1)
        shot("hall-atrium-shutter-"+state,v.pos+V3(0,Player.eye,0),yaw:v.yaw,pitch:v.pitch,worldSpace:true)
    }
    rearView("open")
    shot("west-hall-open",t.pos+V3(0,Player.eye,0),yaw:t.yaw,pitch:t.pitch,worldSpace:true)
    world.setWestShutters(closed:true,player:t.pos)
    SceneBuilder.syncWestShutters(world,root:scene.rootNode)
    rearView("closed")
    shot("hall-atrium-hood",V3(28.2,Player.eye,130.2),yaw:-2.94,pitch:0.2,worldSpace:true)
    shot("hall-atrium-shutter-pair",V3(8,8.6,85.9),yaw:.pi,pitch:0)
    if let lens = cam.camera {
        let previous = lens.fieldOfView
        lens.fieldOfView = 75
        shot("hall-atrium-reference",V3(8,8.15,85.9),yaw:.pi,pitch:0.015,worldSpace:true)
        lens.fieldOfView = 80.07
        shot("hall-atrium-photo40",V3(8,7.268,86.66),yaw:.pi,pitch:0.041715,worldSpace:true)
        lens.fieldOfView = previous
    }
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
shot("rooftop-screen",V3(-45,u+Player.eye,111.46),yaw:-1.57,pitch:0.05,worldSpace:true)
shot("rooftop-women",V3(-38.66,u+Player.eye,110.81),yaw:-1.28,pitch:-0.17,worldSpace:true)
shot("rooftop-men",V3(-38.66,u+Player.eye,112.09),yaw:-1.91,pitch:-0.18,worldSpace:true)
shot("rooftop-basins",V3(-36.51,u+Player.eye,111.98),yaw:2.36,pitch:-0.32,worldSpace:true)
shot("rooftop-lantern",V3(-44,u+10,101),yaw:-2.42,pitch:-0.41,worldSpace:true)
shot("rooftop-frame",V3(-69,u+Player.eye,98),yaw:2.23,pitch:0.24,worldSpace:true)
shot("rooftop-gallery-inside",V3(-18,u+Player.eye,138),yaw:1.69,pitch:0.74,worldSpace:true)
shot("rooftop-gallery",V3(-47,u+Player.eye,128),yaw:-2.06,pitch:0.24)
shot("rooftop-eaves-corner",V3(-25,u+Player.eye,75),yaw:-2.31,pitch:0.39,worldSpace:true)
shot("rooftop-eaves-high",V3(-25,32,89),yaw:-2.2,pitch:-0.48,worldSpace:true)
shot("rooftop-benches",V3(-18,u+Player.eye,84),yaw:-2.78,pitch:-0.12,worldSpace:true)
shot("rooftop-glass-return",V3(4,u+Player.eye,76),yaw:.pi,pitch:0.205,worldSpace:true)
shot("hall-atrium-terrace",V3(8,Player.eye,107),yaw:0.58,pitch:0.65,worldSpace:true)
shot("rooftop-glass",V3(-33,u+Player.eye,93),yaw:-2.04,pitch:0.26)
shot("rooftop-overview",V3(-124,119,89),yaw:-1.80,pitch:-0.91,worldSpace:true)
shot("west-combined",V3(89,u+Player.eye,188),yaw:0.80,pitch:0.21)
shot("west-upper-plates",plateView.pos+V3(0,Player.eye,0),yaw:plateView.yaw,pitch:plateView.pitch,worldSpace:true)
shot("west2-trench",V3(-45,Player.eye,98),yaw:0.785,pitch:-0.68,worldSpace:true)
shot("west-upper-branches",roofFrameView.pos+V3(0,Player.eye,0),yaw:roofFrameView.yaw,pitch:roofFrameView.pitch,worldSpace:true)
shot("west-upper-along",V3(44,u+Player.eye,173.3),yaw:.pi/2,pitch:0.28,worldSpace:true)
shot("west-upper-frame",V3(75,u+Player.eye,119),yaw:2.8,pitch:0.87)
shot("west-upper-outlets",V3(29,u+Player.eye,186),yaw:-2.42,pitch:0.58,worldSpace:true)
shot("west-upper-aisle",V3(-23,u+Player.eye,187),yaw:-1.03,pitch:0.25,worldSpace:true)
shot("west-upper-mitre",V3(83,u+Player.eye,180),yaw:-2.36,pitch:0.44,worldSpace:true)
shot("west-upper-wall",V3(29,u+Player.eye,167),yaw:-2.74,pitch:0.19)
if let v = world.teleports.first(where: { $0.name=="West 2 Exit Corner" }) {
    shot("west2-exit-corner",v.pos+V3(0,Player.eye,0),yaw:v.yaw,pitch:v.pitch,worldSpace:true)
}
if let view = world.teleports.first(where:{$0.name=="West 2 Gallery Front"}) {
    shot("west2-gallery-front",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("west1-gallery-piers",V3(59,Player.eye,107),yaw:2.75,pitch:0.09,worldSpace:true)
shot("west2-gallery-piers",V3(-27,Player.eye,164),yaw:-0.51,pitch:0.18,worldSpace:true)
shot("west2-lookout",V3(-63,Player.eye,185),yaw:-0.72,pitch:0.17)
shot("west1-lookout",V3(71,Player.eye,169),yaw:0.81,pitch:0.29)
if let view = world.teleports.first(where: { $0.name=="West 1 Loading Wall" }) {
    shot("west1-loading-wall",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("west1-shutter",V3(81,Player.eye,123),yaw:-1.86,pitch:0.24)
shot("west2-steel",V3(-46,Player.eye,87),yaw:2.88,pitch:0.76)
shot("west-staff-lockers",V3(44.03,u+Player.eye,93.14),yaw:-2.5,pitch:-0.1,worldSpace:true)
shot("west-staff-office",V3(15.03,u+Player.eye,143.66),yaw:-1.35,pitch:-0.08,worldSpace:true)
shot("west-staff-meeting",V3(-7.17,u+Player.eye,144.87),yaw:-1.24,pitch:-0.12,worldSpace:true)
shot("west-staff-return",V3(-5.38,Player.eye,142.24),yaw:-2.16,pitch:-0.1,worldSpace:true)
shot("west4-office",V3(22.48,u+Player.eye,144.3),yaw:1.25,pitch:-0.15)
shot("west3-meeting",V3(45.8,u+Player.eye,121),yaw:0.18,pitch:-0.14)
shot("west2-room-clock",V3(52.26,d+Player.eye,121.87),yaw:-0.14,pitch:0.01,worldSpace:true)
shot("west2-room-open",V3(49.11,d+Player.eye,124.54),yaw:-1.24,pitch:-0.02,worldSpace:true)
shot("west2-room-return",V3(-30.25,d+Player.eye,145.61),yaw:-2.76,pitch:-0.08,worldSpace:true)
shot("west2-room-blinds",V3(-33.35,d+Player.eye,132.66),yaw:1.91,pitch:0.03,worldSpace:true)
shot("west2-room",V3(49.25,d+Player.eye,113.65),yaw:-2.56,pitch:-0.12,worldSpace:true)
shot("west2-gallery",V3(-28.2,d+Player.eye,142.7),yaw:0.55,pitch:-0.04,worldSpace:true)
shot("west2-hall",V3(72,Player.eye,119),yaw:2.04,pitch:0.28,worldSpace:true)
shot("west5-side",V3(50.08,fifth+Player.eye,113.75),yaw:-2.36,pitch:0,worldSpace:true)
shot("west5-clock",V3(52.2,fifth+Player.eye,122.03),yaw:0.12,pitch:0,worldSpace:true)
shot("west5-open",V3(29.85,fifth+Player.eye,148.1),yaw:3.14,pitch:0.02,worldSpace:true)
shot("west5-hall",V3(28,u+Player.eye,170),yaw:-0.2,pitch:0.36,worldSpace:true)
shot("west5-room",V3(25.4,fifth+Player.eye,148.4),yaw:-2.03,pitch:-0.13,worldSpace:true)
shot("west5-corridor",V3(47.45,fifth+Player.eye,114),yaw:.pi,pitch:-0.04,worldSpace:true)
shot("west5-stairs",V3(8,u+Player.eye,144),yaw:.pi,pitch:0.16,worldSpace:true)
if let view = world.teleports.first(where:{$0.name=="West Hall Roofs"}) {
    shot("west-cap-flight",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("west-cap-plan",V3(30.3,159,129.3),yaw:0,pitch:-1.5707,worldSpace:true)
shot("west-cap-edge",V3(12,39,204),yaw:-0.35,pitch:-0.26,worldSpace:true)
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
shot("hall-media-west3",V3(33,u+Player.eye,105),yaw:-1.86,pitch:0.26,worldSpace:true)
if let view = world.teleports.first(where:{$0.name=="West 4 Gallery Sign"}) {
    shot("hall-media-west4",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("hall-media-east1",V3(269,d+Player.eye,-4),yaw:-2.58,pitch:-0.03,worldSpace:true)
if let posters = scene.rootNode.childNode(withName:SceneBuilder.eastPosters,recursively:false) {
    verify(posters.isHidden && posters.childNodes.count==12 && posters.childNodes.allSatisfy { $0.simdPosition.x>240 },
           "All twelve Galleria poster slots start empty and exclude West")
    posters.isHidden = false
    shot("hall-media-east1-event",V3(269,d+Player.eye,-4),yaw:-2.58,pitch:-0.03,worldSpace:true)
    posters.isHidden = true
} else { verify(false,"Missing Galleria event poster group") }
for n in 1...6 {
    let faces = scene.rootNode.childNodes.filter { $0.name == "East marker \(n)" }
    verify(faces.count == 2 && faces.allSatisfy { face in
        guard let badge = face.childNode(withName:"East badge",recursively:false),
              let digit = face.childNode(withName:"Upper hall \(n)",recursively:false),
              let text = digit.geometry as? SCNText else { return false }
        let (a,b) = digit.boundingBox
        let half = Float(b.x-a.x)*digit.simdScale.x/2
        return text.string as? String == String(n) && digit.simdPosition.x+half<1.2 &&
            digit.simdPosition.x-half>badge.simdPosition.x+0.37 &&
            abs(Float(b.y-a.y)*digit.simdScale.y-1.12)<0.001
    },"Raised East \(n) numerals clear both badges and cabinet edges")
}
shot("west-marker",V3(15,1.58,101),yaw:-1.97,pitch:0.42)
shot("west-display",V3(8,1.58,116),yaw:.pi,pitch:0.36)
shot("west-reverse",V3(8,10,125),yaw:0,pitch:0.02)
shot("coffee-bucks",streetPos(21.6,10.45,Player.eye),yaw: -3 * .pi/4,pitch:0.13)
if let cabinet = world.teleports.first(where:{$0.name=="C&C Display"}) {
    shot("curry-display",cabinet.pos+V3(0,Player.eye,0),yaw:cabinet.yaw,pitch:cabinet.pitch,worldSpace:true)
    shot("curry-samples",cabinet.pos+V3(0,1.43,-1.26),yaw:0,pitch:-0.13,worldSpace:true)
    shot("curry-approach",V3(453.6,d+Player.eye,-16.91),yaw:-0.94,pitch:0.025)
}
shot("curry-and-curry",V3(456.65,d+Player.eye,-16.9),yaw:0,pitch:0.12)
if let aisle = world.teleports.first(where:{$0.name=="C&C Window Aisle"}) {
    shot("curry-window-aisle",aisle.pos+V3(0,Player.eye,0),yaw:aisle.yaw,pitch:aisle.pitch,worldSpace:true)
}
shot("curry-shared",V3(464.1,d+Player.eye,-23.415),yaw:0.845,pitch:-0.097)
shot("curry-order",V3(456.65,d+Player.eye,-22.2),yaw:0,pitch:0.04)
shot("curry-pendants",V3(462.2,d+Player.eye,-26.165),yaw:-1.053,pitch:0.045)
shot("curry-window-tables",V3(460.2,d+Player.eye,-23.415),yaw:-2.18,pitch:-0.33)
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
shot("north-posters",streetPos(24,4.8,d+Player.eye),yaw:-0.27,pitch:0.016,worldSpace:true)
shot("north-cases",streetPos(34,4.4,d+Player.eye),yaw:.pi/4,pitch:0.02,worldSpace:true)
shot("south-posters",V3(73,d+Player.eye,24),yaw:2.98,pitch:0.025,worldSpace:true)
shot("south-cases",V3(69.2,d+Player.eye,27.8),yaw:-.pi*0.75,pitch:0.03,worldSpace:true)
shot("north-aisle",streetPos(5.225,13.925,d+Player.eye),yaw:-.pi/4,pitch:0.065,worldSpace:true)
shot("north-polish",streetPos(10,15,d+Player.eye),yaw:-0.97,pitch:-0.28,worldSpace:true)
shot("north-cross",streetPos(19,11.8,d+Player.eye),yaw:-1.84,pitch:-0.09,worldSpace:true)
shot("north-stays",streetPos(7,13.8,d+Player.eye),yaw:-1.19,pitch:0.46,worldSpace:true)
shot("north-guard",streetPos(21,11.5,d+Player.eye),yaw:1.69,pitch:-0.25,worldSpace:true)
shot("north-concourse",V3(125.5,d+1.58,-44.5),yaw: -.pi/4,pitch:0.075,worldSpace:true)
shot("north-fold",V3(135,d+1.58,-56),yaw: -0.93,pitch:0.28,worldSpace:true)
shot("north-turn",V3(149,d+1.58,-71),yaw: -1.54,pitch:0.065,worldSpace:true)
shot("north-return",V3(154,d+1.58,-75),yaw: 3 * .pi/4,pitch:0.08,worldSpace:true)
shot("west-approach",V3(65.6,d+1.58,22.4),yaw: 3 * .pi/4,pitch:0.04,worldSpace:true)
shot("west-folds",V3(59,d+1.58,29),yaw: 3 * .pi/4,pitch:0.41,worldSpace:true)
shot("west-inlays",V3(55,d+1.58,34),yaw:2.05,pitch:-0.28,worldSpace:true)
shot("west-diagonal",V3(53,d+1.58,34),yaw: 3 * .pi/4,pitch:0.075,worldSpace:true)
shot("west-bays-overlook",V3(33,d+Player.eye,139.76),yaw:1.07,pitch:-0.16,worldSpace:true)
shot("west-bays-return",V3(-22,d+Player.eye,139.44),yaw:-1.34,pitch:-0.18,worldSpace:true)
shot("west-bays-stairs",V3(13,Player.eye,121),yaw:-2.54,pitch:0.25,worldSpace:true)
shot("west-services-pantry2",V3(-28.95,d+Player.eye,143.66),yaw:1.48,pitch:0.03,worldSpace:true)
shot("west-services-pantry",V3(45.55,d+Player.eye,143.66),yaw:-1.48,pitch:0.03,worldSpace:true)
shot("west-services-sink",V3(48.92,d+Player.eye,144.02),yaw:0,pitch:-0.09,worldSpace:true)
shot("west-services-return",V3(-32.12,d+Player.eye,145.58),yaw:1.22,pitch:0.04,worldSpace:true)
shot("west-services-basin",V3(-36.68,d+Player.eye,144.12),yaw:0.26,pitch:-0.13,worldSpace:true)
shot("west-bays",V3(46.38,d+Player.eye,75.45),yaw:2.95,pitch:0.04,worldSpace:true)
shot("west-bays-lift",V3(46.5,d+Player.eye,81.4),yaw:0.37,pitch:-0.06,worldSpace:true)
shot("west-bays-glass",V3(41.43,d+Player.eye,88.95),yaw:2.12,pitch:-0.16,worldSpace:true)
shot("west-bays-room",V3(44.55,d+Player.eye,110.2),yaw:-3.05,pitch:-0.05,worldSpace:true)
shot("west-bays-ends",V3(-25.67,d+Player.eye,136.55),yaw:-0.38,pitch:-0.19,worldSpace:true)
shot("west-bays-floor",V3(33.8,Player.eye,92),yaw:-2.72,pitch:0.27,worldSpace:true)
shot("west-corner",V3(-22.3,Player.eye,80.55),yaw:0.62,pitch:0.18,worldSpace:true)
shot("west-corner-turn",V3(-28.81,2.4+Player.eye,73.46),yaw:-3.08,pitch:0.39,worldSpace:true)
shot("west-corner-return",V3(-28.6,d+Player.eye,82.4),yaw:-0.14,pitch:-0.32,worldSpace:true)
shot("west-corner-gallery",V3(-28.4,d+Player.eye,83.3),yaw:-2.88,pitch:-0.05,worldSpace:true)
shot("west-corner-overlook",V3(-25.63,d+Player.eye,86.4),yaw:-2.25,pitch:-0.18,worldSpace:true)
shot("west-corner-side",V3(-18.2,Player.eye,87),yaw:0.75,pitch:0.22,worldSpace:true)
shot("west-services",V3(23.15,Player.eye,75.28),yaw:-0.27,pitch:0.08,worldSpace:true)
shot("west-services-corridor",V3(24.15,Player.eye,69.9),yaw:0,pitch:0,worldSpace:true)
shot("west-services-nursery",V3(20,Player.eye,66.01),yaw:2.12,pitch:-0.16,worldSpace:true)
shot("west-services-changing",V3(20.28,Player.eye,61.37),yaw:1.96,pitch:-0.12,worldSpace:true)
shot("west-services-doors",V3(9,Player.eye,78),yaw:0.13,pitch:0.07,worldSpace:true)
shot("west-services-west2",V3(-9,Player.eye,81.8),yaw:0.53,pitch:0.12,worldSpace:true)
shot("west-lift",V3(40.8,u+Player.eye,70.4),yaw:-2.63,pitch:0.06,worldSpace:true)
shot("west-lift-lobby",V3(41.13,d+Player.eye,71.99),yaw:-2.54,pitch:0.02,worldSpace:true)
shot("west-lift-ground",V3(43.5,Player.eye,71.64),yaw:.pi,pitch:0,worldSpace:true)
shot("west-lift-gallery",V3(38.5,u+Player.eye,62.8),yaw:-3.02,pitch:0.22,worldSpace:true)
shot("west-bank",V3(63.7,d+Player.eye,35.9),yaw:3 * .pi/4,pitch:0.16,worldSpace:true)
shot("west-combs",V3(58.6,d+Player.eye,41),yaw:3 * .pi/4,pitch:-0.16,worldSpace:true)
shot("west-head",V3(38.4,u+Player.eye,61.2),yaw:-.pi/4,pitch:-0.18,worldSpace:true)
shot("west-midrise",V3(48.95,11.88,50.65),yaw:3 * .pi/4,pitch:0.36,worldSpace:true)
shot("west-rise",V3(53.4,d+1.58,35.6),yaw: -2.92,pitch:0.26,worldSpace:true)
shot("west-rise-top",V3(38,u+1.58,63.7),yaw: -0.65,pitch:-0.18,worldSpace:true)
shot("west-window",V3(27,d+1.58,57),yaw: -0.78,pitch:0.07,worldSpace:true)
shot("west-atrium", V3(8, 1.58, 88), yaw: .pi, pitch: 0.17)
shot("hall-atrium-stairs",V3(8,1.58,132),yaw:-2.17,pitch:0.24)
shot("hall-atrium-descent",V3(24,7.18,139.35),yaw:1.57,pitch:-0.5)
shot("hall-gallery-approach",V3(0,1.58,95),yaw:-0.45,pitch:0.09,worldSpace:true)
shot("hall-gallery-cabinets",V3(15,1.58,76),yaw:-0.38,pitch:-0.095,worldSpace:true)
shot("hall-gallery-soffit",V3(8,1.58,84),yaw:0,pitch:0.49,worldSpace:true)
shot("hall-gallery-glazing",V3(3,1.58,92),yaw:0.63,pitch:0.09,worldSpace:true)
shot("hall-atrium-exit",V3(8,1.58,99.3),yaw:0,pitch:0.015,worldSpace:true)
shot("hall-atrium-directory",V3(8,1.58,91.5),yaw:0,pitch:0.25,worldSpace:true)
shot("hall-atrium-flights",V3(8,1.58,121),yaw:.pi,pitch:0.15)
shot("hall-arrival-head",V3(32,d+1.58,70.5),yaw:2.58,pitch:-0.26)
shot("hall-arrival-foot",V3(16,1.58,90),yaw:-0.78,pitch:0.24)
shot("hall-arrival-rest",V3(30.56,4.38,79.69),yaw:2.36,pitch:-0.22)
shot("hall-escalator-guide",V3(97,d+Player.eye,-11.45),yaw:-0.323,pitch:-0.035,worldSpace:true)
shot("south-two-end",V3(-49.5,1.58,365),yaw:.pi,pitch:0.14,worldSpace:true)
if let lens = cam.camera {
    let previous = lens.fieldOfView
    lens.fieldOfView = 54.726
    shot("garage-photo",V3(-129.793,4.633,450.340),yaw:-0.725724,pitch:0.188222,worldSpace:true)
    // Hold the lens and aim fixed to isolate eye height and lateral offset.
    shot("garage-quay-eye",V3(-138,1.62,450.340),yaw:-0.725724,pitch:0.188222,worldSpace:true)
    lens.fieldOfView = previous
}
shot("east-one-louvre",V3(tw(302,0),d+1.6,3.8),yaw:2.64,pitch:0.28,worldSpace:true)
shot("quay-kick-plates",V3(-128,1.62,430),yaw:-1.32,pitch:-0.13,worldSpace:true)
shot("garage-planted-return",V3(-119,3.1,454),yaw:-0.86,pitch:0.26,worldSpace:true)
shot("hall-west-side-light",V3(33,Player.eye,115),yaw:-2.19,pitch:0.19,worldSpace:true)
shot("hall-west-side-upper",V3(44,d+Player.eye,115),yaw:-2.86,pitch:0.04,worldSpace:true)
shot("south-four-ducts",V3(-48,u+1.58,358),yaw:-0.785,pitch:0.62,worldSpace:true)
shot("hall-west-hood",V3(24,Player.eye,104.2),yaw:-2.04,pitch:0.39,worldSpace:true)
shot("hall-west-hood-two",V3(-8,Player.eye,110),yaw:1.15,pitch:0.4,worldSpace:true)
shot("hall-west-hood-wide",V3(15,Player.eye,101),yaw:-1.97,pitch:0.42,worldSpace:true)
shot("hall-arcade-panels",V3(93.8,d+Player.eye,2.15),yaw:-2.92,pitch:0.008,worldSpace:true)
shot("south-jambs",V3(-28,u+1.58,347.2),yaw:-1.75,pitch:0.1,worldSpace:true)
shot("galleria-planters",V3(317,d+Player.eye,9.25),yaw:-1.05,pitch:-0.26)
shot("hall-atrium-rack",V3(25,7.7,100),yaw:-2.24,pitch:0.55)
shot("hall-atrium-stringer",V3(-2,1.58,94),yaw:2.55,pitch:0.46)
if let i = world.teleports.firstIndex(where:{$0.name=="West Atrium Skylight"}) {
    let view = world.teleports[i]
    print("West skylight startArea",i+1)
    shot("west-cap-skylight",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
if let i = world.teleports.firstIndex(where:{$0.name=="West Roof Grating"}) {
    let view = world.teleports[i]
    print("West grating startArea",i+1)
    verify(view.fly,"West grating inspection uses flight")
    shot("west-cap-walkway",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
} else { verify(false,"West roof grating view") }
let grateMesh = scene.rootNode.childNodes.compactMap { $0.geometry }.first { $0.firstMaterial?.name == "West open grating" }
// Both buildings share the batched material. Check the panels by level
// before comparing their combined 49 rectangular bars per span.
let southGrateCount = world.beams.filter { $0.mat == .atriumGrate && abs($0.p0.y-u-13.44)<0.001 }.count
verify(atriumDecks.count==128 && southGrateCount==90 &&
       grateMesh?.elements.first?.primitiveCount == (128+90)*49*12,
       "West and South open grating has 17 bearing bars and 32 ties per span")
shot("hall-atrium-sleeves",V3(8,20.2,108.5),yaw:0.11,pitch:1.12,worldSpace:true)
shot("hall-atrium-inset",V3(8,Player.eye,107.3-5.8*sqrt(Float(2))),yaw:.pi,pitch: -1.5707,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="West Atrium Display"}) {
    let view = world.teleports[i]
    print("West display startArea",i+1)
    shot("hall-atrium-display",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
    shot("hall-atrium-speakers",V3(8,Player.eye,122.7),yaw:.pi,pitch:0.51,worldSpace:true)
    shot("hall-atrium-panel",V3(8,8.15,116.5),yaw:.pi,pitch:0.09,worldSpace:true)
    shot("hall-atrium-display-side",V3(13,Player.eye,120),yaw:2.65,pitch:0.43,worldSpace:true)
}
if let i = world.teleports.firstIndex(where:{$0.name=="West Rear Gallery"}) {
    let view = world.teleports[i]
    print("West rear gallery startArea",i+1)
    shot("hall-atrium-rear",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("hall-atrium-cove",V3(-3.0,7.18,129.2),yaw:2.96,pitch:0.16,worldSpace:true)
shot("hall-atrium-caps",V3(8,38,80),yaw:.pi,pitch:-0.55)
shot("hall-atrium-purlins",V3(8,17.8,103),yaw:2.36,pitch:1.03)
shot("hall-atrium-roof", V3(8,1.58,107.3), yaw: .pi, pitch: 1.57)
if let i = world.teleports.firstIndex(where:{$0.name=="West Atrium Inlay"}) {
    let view = world.teleports[i]
    print("West inlay startArea",i+1)
    verify(view.fly,"West inlay elevated viewpoint")
    shot("west-cap-inlay",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
if let granite = scene.rootNode.childNodes.compactMap({$0.geometry?.firstMaterial}).first(where:{$0.name=="Atrium granite"}),
   let image = granite.diffuse.contents as? NSImage, let data = image.tiffRepresentation,
   let map = NSBitmapImageRep(data:data) {
    func green(_ x:CGFloat,_ z:CGFloat) -> CGFloat {
        let scale = CGFloat(map.pixelsWide)*0.58/96
        return map.colorAt(x:map.pixelsWide/2+Int(x*scale),y:map.pixelsHigh/2+Int(z*scale))?.usingColorSpace(.sRGB)?.greenComponent ?? -1
    }
    verify(green(0,0)>=0 && green(0,0)<0.3 && green(4,0)>0.72 && green(7,0)>0.34 && green(7,0)<0.6,
           "West inlay basalt centre, limestone square and green points")
    verify(green(12.5,12.5)<0.3 && green(17.5,12.5)>0.34 && green(32.5,7.5)>0.72,
           "West paving accents follow only the diagonals")
    // Sample the same cell on either side of the 37-slab diagonal.
    for x:CGFloat in [-1,1] {
        for z:CGFloat in [-1,1] {
            let inner = green(x*23,z*13), outer = green(x*24,z*14)
            verify(inner>0.34 && inner<0.60 && outer>0.80,
                   "West inlay stone to limestone at 37 slabs \(x), \(z)")
        }
    }
    for side:CGFloat in [-1,1] {
        verify(green(side*48,45)>0.22 && green(side*48,45)<0.42 && green(side*48,47)>0.58,
               "West balcony cross bands and sand field "+String(describing:side))
    }
    for side:CGFloat in [-1,1] {
        verify(green(side*36,20)<0.3 && green(20,side*36)<0.3 &&
               green(side*36,22)>0.58 && green(22,side*36)>0.58,
               "West granite bands reach the central frame "+String(describing:side))
    }
    for z:CGFloat in [20,29,38,47] {
        verify(green(9,z)<0.3 && green(6,z)>0.72 && green(z,-9)<0.3 && green(z,-6)>0.72,
               "West interlocking inlay at slab "+String(describing:z))
    }
} else { verify(false,"West inlay texture available") }
shot("hall-atrium-inlay", V3(8,21,107.3), yaw: .pi, pitch: -1.57)
shot("hall-atrium-stone", V3(15,1.58,100.3), yaw: 0.8, pitch: -1.08)
shot("west-mosaic", V3(8, 11, 86), yaw: .pi, pitch: -0.46)
shot("west-balcony", V3(19, d + 1.58, 76), yaw: 2.36, pitch: 0.07)
shot("west-glass", V3(8, 1.58, 107.3), yaw: .pi, pitch: 1.34)
shot("west-landing",V3(-9.695,14.97,122.5),yaw:.pi,pitch:0.17)
let treadNodes = scene.rootNode.childNodes.filter { $0.name == "Moving treads" }
let ramps = world.solids.filter { $0.conveyor>0 }
let beltCount = ramps.reduce(0) { $0+($1.oneWay ? 1 : 2) }
verify(treadNodes.count == beltCount && beltCount>0,"Moving tread mesh on all \(beltCount) lanes")
if let material = treadNodes.first?.geometry?.firstMaterial {
    verify(treadNodes.allSatisfy { $0.geometry?.firstMaterial === material },"All belts share one simulation clock")
    var aligned = 0
    for node in treadNodes {
        let p = node.simdPosition
        let dir = -node.simdWorldFront
        let motion = P2(dir.x,dir.z)*World.beltSpeed
        let q = P2(p.x,p.z)+motion*0.1
        if let v = world.conveyorVelocity(at:q,y:p.y), simd_distance(v,motion)<0.001 { aligned += 1 }
    }
    verify(aligned == beltCount,"Tread direction matches rider on \(aligned) of \(beltCount) lanes")
    let pitch = SceneBuilder.treadPitch
    let halfCycle = SceneBuilder.advanceTreads(0,dt:pitch/(2*World.beltSpeed))
    let fullCycle = SceneBuilder.advanceTreads(halfCycle,dt:pitch/(2*World.beltSpeed))
    verify(abs(halfCycle-pitch/2)<0.0001 && abs(fullCycle)<0.0001,"Tread clock wraps at one pitch")
    func captureBelt(_ name:String,_ phase:Float) -> [CGFloat] {
        material.setValue(NSNumber(value:phase),forKey:"beltTravel")
        shot(name,V3(-9.695,1.58,97.28),yaw:.pi,pitch:-0.52,worldSpace:true)
        let frame = NSBitmapImageRep(data:try! Data(contentsOf:URL(fileURLWithPath:"\(out)/\(name).png")))!
        var result:[CGFloat] = []
        for y in stride(from:200,to:600,by:4) {
            for x in stride(from:515,to:765,by:5) {
                result.append(frame.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.redComponent ?? 0)
            }
        }
        return result
    }
    let start = captureBelt("hall-treads-start",0)
    let mid = captureBelt("hall-treads-half",halfCycle)
    let end = captureBelt("hall-treads-cycle",fullCycle)
    let moving = zip(start,mid).filter { abs($0-$1)>0.05 }.count
    let mismatch = zip(start,end).filter { abs($0-$1)>0.05 }.count
    print("Tread rendered pixel changes",moving,"cycle differences",mismatch)
    verify(moving>100 && mismatch<50,"Treads move under a fixed camera and repeat at one pitch")
}
if let rail = scene.rootNode.childNode(withName:"Moving handrails",recursively:false)?.geometry,
   let rubber = rail.firstMaterial {
    // Isolate the handrail clock. The adjacent treads and camera stay fixed.
    let interval = SceneBuilder.handrailRepeat
    let dt = 0.25/World.beltSpeed
    let delta = SceneBuilder.advanceHandrails(0,dt:dt)
    verify(abs(delta-SceneBuilder.advanceTreads(0,dt:dt))<0.0001,"Handrail and tread horizontal speeds agree")
    let wrapped = SceneBuilder.advanceHandrails(delta,dt:(interval-delta)/World.beltSpeed)
    verify(abs(wrapped)<0.0001,"Rubber loop repeats without clock drift")
    func grip(_ name:String,_ phase:Float) -> [CGFloat] {
        rubber.setValue(NSNumber(value:phase),forKey:"handrailTravel")
        shot(name,V3(-102.6,d+1.56,65.08),yaw:.pi,pitch:-0.78,worldSpace:true)
        let data = try! Data(contentsOf:URL(fileURLWithPath:"\(out)/\(name).png"))
        let frame = NSBitmapImageRep(data:data)!
        var result:[CGFloat] = []
        for y in stride(from:80,to:740,by:3) {
            for x in stride(from:460,to:820,by:3) {
                result.append(frame.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.redComponent ?? 0)
            }
        }
        return result
    }
    let a = grip("hall-rails-start",0)
    let b = grip("hall-rails-advance",delta)
    let c = grip("hall-rails-repeat",wrapped)
    let changes = zip(a,b).filter { abs($0-$1)>0.025 }.count
    let drift = zip(a,c).filter { abs($0-$1)>0.025 }.count
    print("Handrail rendered pixel changes",changes,"cycle differences",drift)
    verify(changes>60 && drift<30,"Opposing handrails animate independently of the treads and repeat")
} else { verify(false,"Moving handrails present") }
shot("hall-rails-west",V3(-8.25,1.17,95.55),yaw:2.45,pitch:-0.29,worldSpace:true)
shot("hall-rails-south",V3(-102.6,d+1.58,62),yaw:.pi,pitch:-0.22,worldSpace:true)
shot("hall-long-foot",V3(-9.695,1.58,92),yaw:.pi,pitch:0.28)
if let footData = try? Data(contentsOf:URL(fileURLWithPath:out+"/hall-long-foot.png")),
   let footView = NSBitmapImageRep(data:footData) {
    // Above the point where only the risers can be seen, each moving
    // nose should still be distinct from the recessed vertical metal.
    let rows = (510..<610).compactMap { footView.colorAt(x:640,y:$0)?.usingColorSpace(.sRGB)?.redComponent }
    let edges = zip(rows,rows.dropFirst()).filter { abs($0-$1)>0.045 }.count
    verify(rows.count==100 && edges>=6,"West escalator step edges remain distinct from below")
} else { verify(false,"Missing West long foot view") }
shot("hall-long-landing",V3(-11.305,u+1.58,131),yaw:0,pitch:-0.33)
shot("hall-long-shadow",V3(-5,Player.eye,96),yaw:2.59,pitch:-0.26)
shot("hall-pier-polish",V3(8,Player.eye,116),yaw:3.02,pitch:-0.15)
shot("hall-long-truss",V3(-2,Player.eye,96),yaw:2.54,pitch:0.38)
shot("hall-long-head-frame",V3(-2,12.6,122),yaw:2.04,pitch:0.24)
shot("hall-long-side",V3(3,1.58,105),yaw:2.01,pitch:0.38)
shot("hall-gallery-rail",V3(13,u+Player.eye,130),yaw:0.57,pitch:-0.35)
shot("hall-gallery-window",V3(13,u+Player.eye,85.55),yaw:1.57,pitch:0.12)
shot("hall-gallery-wall",V3(11.7,16.58,130.4),yaw:2.82,pitch:0.31)
shot("hall-gallery-return",V3(31.2,16.58,111),yaw:-1.26,pitch:0.31)
shot("hall-gallery-core",V3(0,u+Player.eye,132),yaw:-2.97,pitch:0.12)
shot("west-gallery", V3(38, u + 1.58, 100), yaw: -3.14, pitch: 0.08)
shot("portal-under",V3(15,d+Player.eye,0),yaw:-.pi/2,pitch:0.41,worldSpace:true)
shot("portal-frame",V3(17.7,d+Player.eye,-6),yaw:-2.25,pitch:0.38,worldSpace:true)
shot("hall-portal-lettering",V3(10,d+Player.eye,-4.4),yaw:-1.96,pitch:0.29,worldSpace:true)
shot("hall-canopy-bearings",bearingView.pos+V3(0,Player.eye,0),yaw:bearingView.yaw,pitch:bearingView.pitch,worldSpace:true)
shot("hall-portal-paving",pavingView.pos+V3(0,Player.eye,0),yaw:pavingView.yaw,pitch:pavingView.pitch,worldSpace:true)
shot("hall-portal-threshold",V3(16,d+Player.eye,-6),yaw:-2.04,pitch:-0.1,worldSpace:true)
shot("hall-portal-fascia",V3(22,d+Player.eye,5),yaw:-1.57,pitch:0.21,worldSpace:true)
shot("hall-portal-east",V3(22,d+Player.eye,-5),yaw:-1.57,pitch:0.21,worldSpace:true)
shot("hall-side-front",V3(26,d+Player.eye,-13.72),yaw:-1.43,pitch:0.13,worldSpace:true)
shot("hall-side-open",V3(32.9,d+Player.eye,15.9),yaw:-1.57,pitch:0,worldSpace:true)
shot("hall-side-return",V3(42,d+Player.eye,-15.9),yaw:1.57,pitch:0.04,worldSpace:true)
shot("hall-entry-gable",V3(2.1,d+Player.eye,-10.7),yaw:-1.905,pitch:0.263,worldSpace:true)
shot("hall-entry-glass",V3(20,d+Player.eye,-11.1),yaw:-1.69,pitch:0.29,worldSpace:true)
shot("hall-entry-mast",V3(19,17,-15),yaw:-2.15,pitch:0.1,worldSpace:true)
shot("hall-entry-inside",V3(39,d+Player.eye,-10),yaw:1.7,pitch:0.33,worldSpace:true)
shot("portal-angle",V3(9.6,d+Player.eye,-9.8),yaw:-2.1,pitch:0.15,worldSpace:true)
shot("hall-canopy-sign",canopyView.pos+V3(0,Player.eye,0),yaw:canopyView.yaw,pitch:canopyView.pitch,worldSpace:true)
shot("hall-canopy-hangers",V3(15.4,d+2.2,-2.2),yaw:-1.9,pitch:0.81,worldSpace:true)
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
shot("hall-ariake-station",V3(39,Player.eye,-492),yaw:3.36,pitch:0.16,worldSpace:true)
shot("hall-ariake-square",V3(4,Player.eye,-399),yaw:3.92,pitch:0.34,worldSpace:true)
shot("hall-ariake-return",V3(12,World.deck+Player.eye,-198),yaw:-0.64,pitch:0.23,worldSpace:true)
shot("hall-promenade-rotary",V3(44,Player.eye,-503),yaw:.pi,pitch:0.055,worldSpace:true)
shot("hall-promenade-vault",V3(34.2,Player.eye,-413),yaw:.pi,pitch:0.055,worldSpace:true)
shot("hall-promenade-square",V3(0,Player.eye,-399),yaw:.pi,pitch:0.046,worldSpace:true)
shot("hall-yagura-masts",V3(0.6,d+Player.eye,-207),yaw:.pi,pitch:0.084,worldSpace:true)
shot("hall-yagura-sockets",V3(4,d+Player.eye,-191),yaw:3.52,pitch:0.39,worldSpace:true)
shot("hall-yagura-railway",V3(0.6,d+Player.eye,-148),yaw:0,pitch:0.081,worldSpace:true)
shot("hall-yagura-front",V3(1,Player.eye,-297),yaw:.pi,pitch:0.073,worldSpace:true)
shot("yagura-stair-landing",yaguraLanding.pos+V3(0,Player.eye,0),yaw:yaguraLanding.yaw,pitch:yaguraLanding.pitch,worldSpace:true)
shot("yagura-stair-tile",V3(6.6,Player.eye,-251.3),yaw:3.06,pitch:-0.18,worldSpace:true)
shot("yagura-shaft",V3(6.2,d+Player.eye,-235.75),yaw:-1.35,pitch:0.24,worldSpace:true)
shot("hall-yagura-steps",V3(3,Player.eye,-259),yaw:.pi,pitch:0.21,worldSpace:true)
let liftWalk = world.teleports.first { $0.name=="Yagura Lift Walk" }!
shot("yagura-lift-walk",liftWalk.pos+V3(0,Player.eye,0),yaw:liftWalk.yaw,pitch:liftWalk.pitch,worldSpace:true)
if let index = world.elevators.firstIndex(where:{$0.yagura}),
   let cabin = scene.rootNode.childNode(withName:"elevator-\(index)",recursively:false) {
    let car = world.elevators[index]
    let saved = (car.y,car.at,car.moving)
    car.y = d
    car.at = 1
    car.moving = false
    SceneBuilder.syncElevators(world,root:scene.rootNode)
    let doors = (0...1).compactMap { scene.rootNode.childNode(withName:"elevator-\(index)-door-\($0)",recursively:false) }
    verify(doors.count==2 && !doors[0].isHidden && doors[1].isHidden &&
           doors.allSatisfy { $0.childNodes.filter { ($0.geometry?.firstMaterial?.transparency ?? 1)<1 }.count == 2 },
           "Yagura windowed lower doors closed and upper exit open")
    // A navigable exit can still be hidden behind a decorative cabin wall.
    let passage = cabin.childNodes.allSatisfy { node in
        guard let box = node.geometry as? SCNBox else { return true }
        // Project the box onto the cabin's lateral axis. The original
        // rail has its long axis rotated into the direction of travel.
        let lateral = abs(sin(node.eulerAngles.y))*box.width + abs(cos(node.eulerAngles.y))*box.length
        return abs(node.position.z)-lateral/2 >= 1.95 ||
            node.position.y-box.height/2 >= 2.12 || node.position.y+box.height/2 < 0.03
    }
    verify(passage,"Yagura clear sightline through cabin at both ends")
    shot("yagura-call",V3(9.85,Player.eye,-239.7),yaw:.pi,pitch:-0.13,worldSpace:true)
    shot("yagura-through",V3(9.85,d+Player.eye,-235.35),yaw:.pi,pitch:-0.13,worldSpace:true)
    (car.y,car.at,car.moving) = saved
    SceneBuilder.syncElevators(world,root:scene.rootNode)
} else { verify(false,"Yagura lift scene") }
shot("hall-yagura-lift",V3(9.85,Player.eye,-244),yaw:.pi,pitch:0.005,worldSpace:true)
shot("hall-yagura-deck",V3(5,d+Player.eye,-223),yaw:-0.29,pitch:0.02,worldSpace:true)
shot("hall-yagura-escalator",V3(-7.235,Player.eye,-252),yaw:.pi,pitch:0.34,worldSpace:true)
shot("yagura-canopy",V3(-7.84,d+Player.eye,-160),yaw:2.58,pitch:0.16,worldSpace:true)
shot("yagura-exterior",V3(-32,8,-156),yaw:-1.22,pitch:-0.13,worldSpace:true)
shot("yagura-flags",V3(10,d+Player.eye,-162),yaw:-2.62,pitch:0.43,worldSpace:true)
shot("yagura-roadside",V3(-17.7,Player.eye,-157.35),yaw:-2.13,pitch:0.035,worldSpace:true)
shot("yagura-junction",V3(-28,5.6,-168),yaw:-2.37,pitch:-0.19,worldSpace:true)
shot("yagura-road",V3(-29,2.35,-172),yaw:-2.22,pitch:0.025,worldSpace:true)
shot("yagura-pier",V3(-14,Player.eye,-159),yaw:-2.07,pitch:0.045,worldSpace:true)
shot("yagura-grade",V3(9,Player.eye,-202.4),yaw:1.47,pitch:0.115,worldSpace:true)
shot("bridge-shadow",V3(0.6,d+23,-180),yaw:.pi,pitch:-1.49,worldSpace:true)
shot("plaza-shelter",V3(-44,d+Player.eye,-108),yaw:.pi,pitch:0.09,worldSpace:true)
shot("plaza-platform",V3(-154,13+Player.eye,-175.15),yaw:.pi/2,pitch:0.14,worldSpace:true)
shot("plaza-stair-down",V3(-189,14.1,-175.15),yaw: .pi/2,pitch: -0.41,worldSpace:true)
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
shot("plaza-paving",V3(0.8,d+Player.eye,-88.72),yaw:.pi,pitch:-0.126,worldSpace:true)
shot("plaza-inlay",V3(0.8,d+Player.eye,-75.45),yaw:.pi,pitch:-0.36,worldSpace:true)
shot("plaza-light-wells",wellView.pos+V3(0,Player.eye,0),yaw:wellView.yaw,pitch:wellView.pitch,worldSpace:true)
shot("plaza-inner-ties",V3(4.34,d+Player.eye,-81),yaw:-1.58,pitch:-0.184,worldSpace:true)
if let lens = cam.camera {
    let original = lens.fieldOfView
    lens.fieldOfView = 82.68
    shot("plaza-raised",V3(0.6,d+2.45,-93.5),yaw:.pi,pitch:0.348,worldSpace:true)
    lens.fieldOfView = plazaWide.fieldOfView
    shot("plaza-wide",plazaWide.pos+V3(0,Player.eye,0),yaw:plazaWide.yaw,pitch:plazaWide.pitch,worldSpace:true)
    lens.fieldOfView = original
}
shot("plaza-tile-grid",V3(0.8,d+4.6,-90.6),yaw:.pi,pitch:-1.57,worldSpace:true)
shot("plaza-walkway",V3(0.8,d+Player.eye,-90.1),yaw:.pi,pitch:0.227,worldSpace:true)
let cornerStart = world.teleports.first { $0.name=="Plaza Corner Supports" }!
shot("plaza-corner-posts",cornerStart.pos+V3(0,Player.eye,0),yaw:cornerStart.yaw,pitch:cornerStart.pitch,worldSpace:true)
shot("plaza-corner-sockets",V3(6.7,d+Player.eye,-86.38),yaw:2.17,pitch:-0.41,worldSpace:true)
shot("plaza-posts",V3(2.53,d+Player.eye,-87.82),yaw:-2.39,pitch:-0.32,worldSpace:true)
shot("plaza-screen",V3(3.4,d+1.58,-89),yaw:-2.55,pitch:-0.14,worldSpace:true)
shot("plaza-daylight",V3(1.6,1.82,-75.5),yaw:-1.48,pitch:0.52,worldSpace:true)
shot("plaza-crossing",V3(-20,d+1.58,-70.2),yaw:-1.57,pitch:-0.04,worldSpace:true)
shot("plaza-shadow",V3(0.8,d+27,-95),yaw:.pi,pitch:-1.51,worldSpace:true)
shot("bridge-stays",V3(8.2,d+Player.eye,-145),yaw:-2.86,pitch:-0.23,worldSpace:true)
shot("yagura-cable-ends",V3(8.6,d+Player.eye,-146),yaw:2.78,pitch:-0.19,worldSpace:true)
shot("yagura-flowers",V3(7.56,d+1.22,-141.1),yaw:0.52,pitch:-0.24,worldSpace:true)
shot("yagura-handrail",V3(10.17,d+Player.eye,-144),yaw:-2.69,pitch:-0.26,worldSpace:true)
shot("yagura-tower-walk",V3(0.8,d+Player.eye,-145.7),yaw:.pi,pitch:0.17,worldSpace:true)
shot("yagura-lane",V3(8.9,d+Player.eye,-149),yaw:.pi,pitch:0.085)
shot("yagura-fabric",V3(-7.9,d+Player.eye,-138),yaw:.pi,pitch:0.64,worldSpace:true)
shot("yagura-screen",V3(-8.8,d+Player.eye,-137),yaw:1.36,pitch:0.45,worldSpace:true)
shot("yagura-flare",V3(-6.9,d+Player.eye,-136.2),yaw:-2.6,pitch:-0.77,worldSpace:true)
shot("yagura-shelter",V3(-7.9,d+Player.eye,-201),yaw:.pi,pitch:0.17)
shot("yagura-span",V3(34,14,-137),yaw:0.74,pitch:-0.12)
shot("tower-crown-thermal",V3(23.15,62.56,12.15),yaw:0,pitch:-0.22,worldSpace:true)
shot("tower-crown-thermal-back",V3(-22.4,62.5,-16.98),yaw:3.1,pitch:-0.31,worldSpace:true)
if let roof = world.teleports.first(where:{$0.name=="Event Plaza Roof"}) {
    shot("plaza-event-frame",roof.pos+V3(0,Player.eye,0),yaw:roof.yaw,pitch:roof.pitch,worldSpace:true)
}
if let stop = world.teleports.first(where:{$0.name=="Event Plaza Towers"}) {
    shot("plaza-event-towers",stop.pos+V3(0,Player.eye,0),yaw:stop.yaw,pitch:stop.pitch,worldSpace:true)
}
shot("plaza-housing-well",V3(-98.5,23.7,-27.5),yaw:-2.4,pitch:-0.66,worldSpace:true)
shot("plaza-housing-south",V3(-102,21,9),yaw:-2.5,pitch:-0.46,worldSpace:true)
shot("plaza-housing-stair",V3(-60,20,-32),yaw:-2.35,pitch:-0.42,worldSpace:true)
shot("plaza-event-plan",V3(-66.315,76,0),yaw:0,pitch: -.pi/2,worldSpace:true)
shot("plaza-event-gable",V3(-100,16,0),yaw: -.pi/2,pitch:0.19,worldSpace:true)
shot("plaza-event-aisle",V3(-39,Player.eye+World.deck,0),yaw:.pi/2,pitch:0.39,worldSpace:true)
shot("tower-crown-plan",V3(0.8,159,0),yaw:0,pitch: -.pi/2,worldSpace:true)
shot("tower-crown-oblique",V3(91,86,-103),yaw:2.422,pitch:-0.24,worldSpace:true)
shot("tower-crown-wings",V3(55,55,-55),yaw:2.36,pitch:-0.04,worldSpace:true)
let housingView = world.teleports.first { $0.name=="Tower Lift Housings" }!
shot("tower-lift-housing",housingView.pos+V3(0,Player.eye,0),yaw:housingView.yaw,pitch:housingView.pitch,worldSpace:true)
if let lens = cam.camera {
    let saved = lens.fieldOfView
    lens.fieldOfView = 21
    shot("tower-lift-elevation",V3(0.8,59,-140),yaw:.pi,pitch:0.012,worldSpace:true)
    lens.fieldOfView = saved
}
shot("tower-crown-detail",V3(0.8,57,-67),yaw:.pi,pitch:0.055,worldSpace:true)
shot("tower-crown-bay",V3(0.8,58,-83),yaw:.pi,pitch:-0.025,worldSpace:true)
for (label,count) in [("S1",25),("S2",17)] {
    let paint = scene.rootNode.childNodes.filter { $0.name == "South yard "+label }
    verify(paint.count==count && paint.allSatisfy {
        $0.simdPosition.y>0.06 && $0.simdPosition.y<0.09 &&
        ($0.simdPosition.z<322)==(label=="S1") && abs($0.simdPosition.x+2.64)<0.01
    },"Inland parking stencil "+label)
}
let laneInk = scene.rootNode.childNodes.filter { $0.name?.hasPrefix("Terminal marking ") == true }
for (z,label) in [(Float(-47.53),"バスターミナル↑"),(-45.49,"地下駐車場↑"),(-42.84,"止まれ")] {
    let line = laneInk.filter { abs($0.simdPosition.z-z)<0.01 }.sorted { $0.simdPosition.x<$1.simdPosition.x }
    let letters = line.map { String(($0.name ?? "").dropFirst("Terminal marking ".count)) }.joined()
    verify(letters==label && line.allSatisfy { $0.simdPosition.x > -103.1 && $0.simdPosition.x < -96.35 },
           "Waterfront driveway lane "+label)
}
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
shot("plaza-pier-foot",V3(-95.6,Player.eye,-43.4),yaw:-2.26,pitch:-0.12,worldSpace:true)
shot("plaza-street-grain",V3(-107,Player.eye,-41),yaw:0.54,pitch:-0.31,worldSpace:true)
shot("plaza-exit",V3(-92,Player.eye,-43.2),yaw:1.57,pitch:-0.15,worldSpace:true)
shot("plaza-overlook",overlook.pos+V3(0,Player.eye,0),yaw:overlook.yaw,pitch:overlook.pitch,worldSpace:true)
shot("plaza-shuttle",V3(-89,Player.eye,-52),yaw:-0.89,pitch:0.03,worldSpace:true)
shot("plaza-palms",V3(-121,Player.eye,-81),yaw:-2.19,pitch:0.205,worldSpace:true)
shot("plaza-palm-fans",V3(-109,11.7,-57),yaw:-2.1,pitch:0,worldSpace:true)
shot("plaza-palm-bark",V3(-104.3,Player.eye,-54.2),yaw:-2.1,pitch:0.18,worldSpace:true)
shot("plaza-drive",V3(-115,6,-65),yaw:-2.12,pitch:0.11,worldSpace:true)
shot("plaza-drive-paint",V3(-108.6,8.4,-45),yaw: -.pi/2,pitch:-0.78,worldSpace:true)
shot("plaza-drive-path",V3(-105,Player.eye,-49.4),yaw: -.pi+0.17,pitch:0.09,worldSpace:true)
if let place = world.teleports.first(where:{$0.name=="Waterfront Driveway"}) {
    shot("plaza-drive-island",place.pos+V3(0,Player.eye,0),yaw:place.yaw,pitch:place.pitch,worldSpace:true)
}
shot("plaza-garden",V3(-52,81,-116),yaw:0,pitch:-1.37,worldSpace:true)
shot("plaza-garden-path",V3(-72,Player.eye,-130.32),yaw:-1.53,pitch:0.055,worldSpace:true)
shot("plaza-garden-deck",V3(-93,7.18,-155),yaw:-2.27,pitch:0.04,worldSpace:true)
if let lens = cam.camera, let station = world.teleports.first(where: { $0.name=="Tower Station View" }) {
    let original = lens.fieldOfView
    lens.fieldOfView = axisLens.fieldOfView
    shot("tower-axis",axisLens.pos+V3(0,Player.eye,0),yaw:axisLens.yaw,pitch:axisLens.pitch,worldSpace:true)
    lens.fieldOfView = station.fieldOfView
    shot("tower-station-view",station.pos+V3(0,Player.eye,0),yaw:station.yaw,pitch:station.pitch,worldSpace:true)
    lens.fieldOfView = original
}
shot("tower-approach", V3(0.8, d + 1.58, -163), yaw: .pi, pitch: 0.14)
shot("tower-ceiling-panels",ceilingView.pos+V3(0,Player.eye,0),yaw:ceilingView.yaw,pitch:ceilingView.pitch,worldSpace:true)
shot("tower-ceiling-joints",V3(-2.4,27.5,-19),yaw:0,pitch:1.29,worldSpace:true)
shot("tower-soffit",V3(0.8,d+1.58,-41),yaw:.pi,pitch:0.78,worldSpace:true)
shot("tower-grille",V3(10,d+Player.eye,-17),yaw:2.645,pitch:0.918,worldSpace:true)
shot("east-registers",V3(278.5,Player.eye,66),yaw:.pi,pitch:0.19,worldSpace:true)
shot("west-registers",V3(82,Player.eye,127),yaw:-1.69,pitch:0.48,worldSpace:true)
shot("tower-diamond",V3(0.8,d+1.58,0),yaw:.pi,pitch:1.57,worldSpace:true)
shot("tower-reflector-detail",V3(0.8,38.6,-43.2),yaw:.pi,pitch:0.54,worldSpace:true)
shot("tower-lamps",V3(0.8,d+1.58,-69),yaw:.pi,pitch:0.74,worldSpace:true)
shot("plaza-canopy-front",V3(0.8,d+Player.eye,-128),yaw:.pi,pitch:0.205,worldSpace:true)
shot("plaza-canopy-leg",V3(0.8,d+Player.eye,-116.48),yaw:2.78,pitch:0.34,worldSpace:true)
shot("plaza-canopy-soffit",V3(-6.4,d+Player.eye,-111.48),yaw:-1.57,pitch:0.67,worldSpace:true)
shot("tower-canopy", V3(0.8,d+1.58,-112),yaw:.pi,pitch:0.24)
shot("tower-front", V3(0.8,d+1.58,-126),yaw:.pi,pitch:0.21)
if let lens = cam.camera {
    let original = lens.fieldOfView
    lens.fieldOfView = 39
    shot("tower-waterfront",V3(-80,26,0),yaw: -.pi/2,pitch:0.37,worldSpace:true)
    shot("tower-escalator-face",V3(80,26,0),yaw: .pi/2,pitch:0.37,worldSpace:true)
    shot("tower-west-halls",V3(0.8,26,80),yaw:0,pitch:0.37,worldSpace:true)
    lens.fieldOfView = 42
    shot("tower-bridge-sightline",V3(0.8,d+Player.eye,-151),yaw:.pi,pitch:0.14,worldSpace:true)
    lens.fieldOfView = 14.32
    shot("tower-recess",V3(0.8,d+1.58,-139),yaw:.pi,pitch:0.34,worldSpace:true)
    lens.fieldOfView = glassLens.fieldOfView
    shot("tower-reflection",glassLens.pos+V3(0,Player.eye,0),yaw:glassLens.yaw,pitch:glassLens.pitch,worldSpace:true)
    shot("tower-reflection-side",V3(12,d+Player.eye,-100),yaw:2.966,pitch:0.446,worldSpace:true)
    lens.fieldOfView = 36
    shot("tower-letters",V3(8,34,-42),yaw:2.45,pitch:0.04,worldSpace:true)
    lens.fieldOfView = 25
    shot("tower-fold",V3(0.8,d+1.58,-86),yaw:.pi,pitch:0.589,worldSpace:true)
    lens.fieldOfView = 26
    shot("tower-pier-board",V3(18.6,d+1.58,-52),yaw:-2.87,pitch:0.29,worldSpace:true)
    shot("tower-pier-fittings",V3(-17,d+1.58,-52),yaw:2.87,pitch:0.29,worldSpace:true)
    lens.fieldOfView = 29
    shot("tower-braces",V3(17,d+1.58,-75),yaw:-2.98,pitch:0.205,worldSpace:true)
    lens.fieldOfView = original
}
if let i = world.teleports.firstIndex(where:{$0.name=="Tower Cross Bracing"}) {
    let view = world.teleports[i]
    print("Tower cross bracing startArea",i+1)
    verify(world.resolve(P2(view.pos.x,view.pos.z),y:d) != nil,"Clear pier inspection point")
    shot("tower-cross-bracing",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
let reflectionStart = world.teleports.first { $0.name=="Pier Reflections" }!
let pierEye = reflectionStart.pos+V3(0,Player.eye,0)
shot("pier-reflection-front",pierEye,yaw:reflectionStart.yaw,pitch:reflectionStart.pitch,worldSpace:true)
shot("pier-reflection-side",pierEye-V3(5,0,0),yaw:reflectionStart.yaw,pitch:reflectionStart.pitch,worldSpace:true)
for (name,file) in [("Ariake Frontier View","ariake-frontier"),("Ariake Skyline","ariake-skyline")] {
    let dest = world.teleports.first { $0.name==name }!
    shot(file,dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("tft-east",V3(-176,7.18,-277.6),yaw:1.5,pitch:0.45,worldSpace:true)
shot("tft-west",V3(-287,7.18,-304),yaw:0.25,pitch:0.12,worldSpace:true)
shot("tft-bridge",V3(-257,7.18,-278),yaw:1.57,pitch:0,worldSpace:true)
shot("tft-hall",V3(-292,7.18,-242.3),yaw:1.57,pitch:0.1,worldSpace:true)
shot("tft-3",V3(-235,12.63,-262),yaw:1.9,pitch:-0.05,worldSpace:true)
shot("tft-9",V3(-193,36.88,-308),yaw:2.6,pitch:0,worldSpace:true)
shot("tft-walk",V3(-194.75,1.7,-190),yaw:0,pitch:0.3,worldSpace:true)
shot("tft-hall-300",V3(-312,7.18,-279.4),yaw:1.57,pitch:0.15,worldSpace:true)
shot("tft-hall-500",V3(-327,7.18,-309.9),yaw:-1.57,pitch:0.15,worldSpace:true)
shot("tft-lobby",V3(-286,7.18,-278),yaw:1.57,pitch:0.05,worldSpace:true)
shot("tft-9-lobby",V3(-190,36.88,-312.6),yaw:0.3,pitch:0,worldSpace:true)
shot("tft-9b",V3(-234,36.88,-303.5),yaw:1.57,pitch:0,worldSpace:true)
shot("tft-9c",V3(-234,36.88,-251),yaw:1.57,pitch:0,worldSpace:true)
shot("tft-aerial",V3(-194,60,-120),yaw:0,pitch:-0.3,worldSpace:true)
shot("tft-street",V3(-126,8,-190),yaw:0.6,pitch:0.15,worldSpace:true)
let rinkaiFOV = cam.camera!.fieldOfView
cam.camera!.fieldOfView = 51.28
shot("rinkai-fanlight",V3(99.3,1.58,-505),yaw:0,pitch:0.25,worldSpace:true)
shot("rinkai-facade",V3(98.4,1.58,-494),yaw:0,pitch:0.156,worldSpace:true)
shot("rinkai-lanes",V3(103.8,1.58,-543.05),yaw:.pi,pitch:0.29,worldSpace:true)
shot("rinkai-bank",V3(106,1.58,-545),yaw:2.48,pitch:0.08,worldSpace:true)
shot("rinkai-tactile",V3(91.45,1.58,-534.46),yaw:3.14159,pitch:-0.51,worldSpace:true)
shot("rinkai-branch",V3(94,1.58,-535.7),yaw:1.58,pitch:-0.285,worldSpace:true)
shot("rinkai-tickets",V3(92,1.58,-534),yaw:0.64,pitch:0.01,worldSpace:true)
shot("rinkai-exit-a",V3(118,1.58,-536),yaw:-2,pitch:0.04,worldSpace:true)
shot("rinkai-exit-c",V3(78,1.58,-535.7),yaw:1.77,pitch:0.04,worldSpace:true)
cam.camera!.fieldOfView = 57
shot("rinkai-lift-board",V3(94.8,1.58,-545.25),yaw:1.570796,pitch:0.26,worldSpace:true)
shot("rinkai-directory",V3(100.05,1.58,-539.14),yaw:.pi,pitch:0.26,worldSpace:true)
shot("rinkai-exits",V3(99.3,1.58,-539.14),yaw:3.14159,pitch:0.36,worldSpace:true)
shot("rinkai-flaps",V3(104.25,1.58,-543.75),yaw:.pi,pitch:-0.33,worldSpace:true)
shot("rinkai-flaps-open",V3(104.7,1.58,-541.82),yaw:.pi,pitch:-0.83,worldSpace:true)
shot("rinkai-paid-guide",V3(96.45,1.58,-546.3),yaw:.pi,pitch:-0.49,worldSpace:true)
shot("rinkai-guide",V3(96.45,1.58,-536.46),yaw:0,pitch:-0.56,worldSpace:true)
cam.camera!.fieldOfView = rinkaiFOV
shot("rinkai-gate",V3(99.3,1.58,-535),yaw:0,pitch:0.14,worldSpace:true)
shot("rinkai-reverse",V3(99,1.58,-542),yaw:.pi,pitch:-0.04,worldSpace:true)
shot("rinkai-turn",V3(55,1.58,-525),yaw:2.35,worldSpace:true)
cam.camera!.fieldOfView = 74
shot("rinkai-b1-shinkiba-board",V3(180.25,-5.95275,-548.82),yaw:.pi/2,pitch:0.56,worldSpace:true)
shot("rinkai-b1-departure-two",V3(181.22,-5.9479,-548.37),yaw:1.9,pitch:0.42,worldSpace:true)
shot("rinkai-b1-departure-two-reverse",V3(175.25,-5.97775,-548.37),yaw:-1.9,pitch:0.42,worldSpace:true)
shot("rinkai-b1-departure-stairs",V3(69.85,-6.50475,-545.25),yaw:-1.57,pitch:0.32,worldSpace:true)
shot("rinkai-b1-departure-reverse",V3(175.25,-5.97775,-544.17),yaw:-1.26,pitch:0.42,worldSpace:true)
shot("rinkai-b1-departure",V3(181.22,-5.9479,-544.17),yaw:1.26,pitch:0.42,worldSpace:true)
cam.camera!.fieldOfView = rinkaiFOV
shot("rinkai-b1-boarding",V3(99.23,-6.35785,-548.28),yaw:0,pitch:-1.055,worldSpace:true)
shot("rinkai-b1-queue1",V3(178.13,-5.96335,-546.52),yaw:3.14159,pitch:-0.49,worldSpace:true)
shot("rinkai-b1-queue2",V3(178.13,-5.96335,-546),yaw:0,pitch:-0.49,worldSpace:true)
shot("rinkai-b1-operator",V3(117.01,-6.26895,-548.99),yaw:0,pitch:0.02,worldSpace:true)
shot("rinkai-b1-barrier",V3(98.13,-6.36335,-547.42),yaw:0,pitch:-0.24,worldSpace:true)
shot("rinkai-b1-access-notice",V3(171.55,-5.99625,-549.02),yaw:0,pitch:-0.61,worldSpace:true)
shot("rinkai-b1-warning",V3(99.797,-6.355015,-549.02),yaw:0,pitch:-0.61,worldSpace:true)
shot("rinkai-b1-stop",V3(161.22,-6.0479,-549.42),yaw:0,pitch:-0.358,worldSpace:true)
shot("rinkai-b1-cabinet",V3(160.6,-6.051,-547.66),yaw:0,pitch:-0.35,worldSpace:true)
shot("rinkai-b1-wide",V3(187.36,-5.9172,-546.85),yaw:0,pitch:-0.25,worldSpace:true)
shot("rinkai-b1-screen",V3(76.81,-6.46995,-542.7),yaw:3.14159,pitch:-0.43,worldSpace:true)
shot("rinkai-b1-strip",V3(185.4,-5.927,-545.72),yaw:1.48,pitch:0.32,worldSpace:true)
shot("rinkai-b1-cove",V3(99,-6.359,-545.85),yaw:1.57,pitch:0.41,worldSpace:true)
shot("rinkai-b1",V3(109,-6.309,-544.55),yaw:1.57,pitch:0,worldSpace:true)
shot("rinkai-b1-reverse",V3(92.6,-6.391,-546.25),yaw:-1.57,worldSpace:true)
shot("rinkai-b1-gate-2",V3(16,-6.774,-545.13),yaw:-1.570796,pitch:0.21,worldSpace:true)
shot("rinkai-b1-gate-4",V3(46,-6.624,-545.25),yaw:-1.570796,pitch:0.21,worldSpace:true)
shot("rinkai-b1-gate-7",V3(135,-6.179,-545.25),yaw:1.570796,pitch:0.21,worldSpace:true)
shot("rinkai-b1-gate-9",V3(165,-6.029,-545.13),yaw:1.570796,pitch:0.21,worldSpace:true)
shot("rinkai-b1-osaki",V3(-5,-6.879,-544.4),yaw:-1.57,worldSpace:true)
shot("rinkai-b1-shinkiba",V3(181.4,-5.947,-548.65),yaw:2.04,worldSpace:true)
shot("rinkai-b1-collector",V3(94,-6.384,-549.64),yaw:0,pitch:0.59,worldSpace:true)
shot("rinkai-b1-destination",V3(80.6,-6.451,-548.8),yaw:0,pitch:0.29,worldSpace:true)
shot("rinkai-b1-train",V3(82,-6.444,-546.4),yaw:0.55,worldSpace:true)
shot("rinkai-b1-sparks",V3(76.06,-6.4737,-544.23),yaw:3.61159,pitch:0.035,worldSpace:true)
shot("rinkai-b1-arcs",V3(56.81,-6.56995,-542.7),yaw:3.61159,pitch:0.035,worldSpace:true)
shot("rinkai-b1-sign",V3(80,-6.454,-541.45),yaw:3.14159,pitch:-0.036,worldSpace:true)
shot("rinkai-b1-lift",V3(91.5,-6.3965,-545.25),yaw:1.57,worldSpace:true)
shot("rinkai-office",V3(91.15,1.58,-544.3),yaw:3.14159,pitch:-0.076,worldSpace:true)
shot("rinkai-fare",V3(89.92,1.58,-544.3),yaw:3.14159,pitch:0.024,worldSpace:true)
shot("rinkai-lockers",V3(116.2,1.58,-535.81),yaw:-2.55,pitch:-0.1,worldSpace:true)
shot("rinkai-b1-r03",V3(80.6,-6.451,-549.35),yaw:0,pitch:-0.038,worldSpace:true)
shot("rinkai-b1-r03-left",V3(81.24,-6.4478,-549.35),yaw:0.136,pitch:-0.038,worldSpace:true)
shot("rinkai-b1-r03-right",V3(79.96,-6.4542,-549.35),yaw:-0.136,pitch:-0.038,worldSpace:true)
shot("rinkai-forecourt",V3(94,1.58,-526.94),yaw:1.57,pitch:-0.12,worldSpace:true)
shot("rinkai-square",V3(19,1.58,-401),yaw:2.58,pitch:-0.21,worldSpace:true)
shot("rinkai-bus",V3(44,1.58,-510),yaw:3.14159,pitch:-0.115,worldSpace:true)
let rotaryFOV = cam.camera!.fieldOfView
cam.camera!.fieldOfView = 49.2
shot("rinkai-paving",V3(44,1.701,-498.37),yaw:.pi,pitch:0.048,worldSpace:true)
cam.camera!.fieldOfView = rotaryFOV
shot("rinkai-bus-stop",V3(48,1.58,-504),yaw:-2.5,pitch:-0.12,worldSpace:true)
shot("rinkai-welcome",V3(34.2,1.58,-382),yaw:3.14159,pitch:0.11,worldSpace:true)
shot("rinkai-welcome-return",V3(34.24,1.58,-367),yaw:0,pitch:0.12,worldSpace:true)
shot("rinkai-pavilion",V3(39,1.58,-403.5),yaw:2.68,pitch:0.135,worldSpace:true)
shot("rinkai-walk-return",V3(44,1.58,-455),yaw:0,pitch:-0.075,worldSpace:true)
shot("rinkai-open",V3(3,1.58,-329),yaw:3.14159,pitch:0.015,worldSpace:true)
shot("rinkai-b1-sash-opposite",V3(85.54,-6.4194,-548.92),yaw:0,pitch:0.012,worldSpace:true)
shot("rinkai-b1-sash",V3(75.66,-6.4687,-548.92),yaw:0,pitch:0.012,worldSpace:true)
shot("rinkai-b1-offset",V3(76.31,-6.46545,-548.92),yaw:0,pitch:0.012,worldSpace:true)
shot("rinkai-b1-doors",V3(78.13,-6.45635,-547.37),yaw:0,pitch:-0.035,worldSpace:true)
shot("rinkai-b1-notice",V3(172.08,-5.9866,-546.1125),yaw:1.57,pitch:-0.14,worldSpace:true)
shot("rinkai-b1-notice-side",V3(175.6,-5.969,-547.7),yaw:3.14159,pitch:-0.14,worldSpace:true)
shot("rinkai-b1-access",V3(172.08,-5.9866,-547.64),yaw:0,pitch:0.04,worldSpace:true)
shot("rinkai-b1-cooling",V3(163.07,-6.03165,-548.92),yaw:0,pitch:0.31,worldSpace:true)
shot("rinkai-b1-crew",V3(189.51,-5.89945,-547.64),yaw:0,pitch:0.045,worldSpace:true)
shot("rinkai-soba",V3(73.5,1.58,-533.73),yaw:-0.71,pitch:0.04,worldSpace:true)
shot("rinkai-coffee",V3(108.7,1.58,-534.29),yaw:-0.93,pitch:0.12,worldSpace:true)
shot("rinkai-pass-machine",V3(90.52,1.58,-536.48),yaw:0,pitch:-0.17,worldSpace:true)
shot("rinkai-machine",V3(88,1.58,-536.48),yaw:0,pitch:-0.17,worldSpace:true)
shot("rinkai-soba-order",V3(79.24,1.58,-534.1),yaw:0.21,pitch:0.01,worldSpace:true)
shot("rinkai-entry",V3(99,1.58,-517),yaw:0,pitch:0.18,worldSpace:true)
shot("tft-food",V3(-194.75,7.18,-300),yaw:3.14,pitch:0.05,worldSpace:true)
shot("ariake-tft",V3(-194,7.18,-181),yaw:0,pitch:0.32,worldSpace:true)
shot("tower-skyline",V3(10,d+1.58,-60),yaw:-2.68,pitch:0.29,worldSpace:true)
shot("tower-skyline-side",V3(13,d+1.58,-60),yaw:-2.76,pitch:0.29,worldSpace:true)
shot("tower-brace-return",V3(-16,d+Player.eye,-67),yaw:2.96,pitch:0.221,worldSpace:true)
shot("tower-glass-piers",pierView.pos+V3(0,Player.eye,0),yaw:pierView.yaw,pitch:pierView.pitch,worldSpace:true)
shot("tower-vestibule",V3(35.5,d+Player.eye,-22.4),yaw:1.57,pitch:0.02,worldSpace:true)
shot("pier-corner-returns",V3(35,d+Player.eye,-35),yaw:2.37,pitch:0.58,worldSpace:true)
shot("tower-pier",V3(40,d+1.58,-32),yaw:2.41,pitch:0.35,worldSpace:true)
shot("tower-east-light",V3(13.8,d+Player.eye,-100),yaw:2.94,pitch:0.297,worldSpace:true)
shot("tower-west-light",V3(-12.2,d+Player.eye,-100),yaw:-2.94,pitch:0.297,worldSpace:true)
let elevationView = world.teleports.first { $0.name=="Conference Tower Elevation" }!
// Bundle-adjusted cameras of official photographs 08 and 10. Clip the
// Yagura fabric in front of both, which was not there when they were taken.
do {
    let lens = cam.camera!
    let fov = lens.fieldOfView, near = lens.zNear
    lens.zNear = 60
    lens.fieldOfView = 41.35
    shot("tower-photo-08",V3(0.56,8.115,-117.665),yaw:.pi+0.001,pitch:0.3696,worldSpace:true)
    lens.fieldOfView = 40.31
    shot("tower-photo-10",V3(-34.676,7.957,-113.93),yaw:.pi+0.3675,pitch:0.3263,worldSpace:true)
    lens.fieldOfView = fov
    lens.zNear = near
}
shot("tower-elevation",elevationView.pos+V3(0,Player.eye,0),yaw:elevationView.yaw,pitch:elevationView.pitch,worldSpace:true)
shot("tower-point",V3(0.8,40,-61),yaw:.pi,pitch:0.278,worldSpace:true)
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
let benchStart = world.teleports.first { $0.name=="Plaza Tree Benches" }!
shot("plaza-benches",benchStart.pos+V3(0,Player.eye,0),yaw:benchStart.yaw,pitch:benchStart.pitch,worldSpace:true)
shot("plaza-bench-feet",V3(45.45,d+0.64,-70.02),yaw:-1.98,pitch:-0.21,worldSpace:true)
shot("plaza-bench-joinery",V3(45.5,d+Player.eye,-70.6),yaw:-2.26,pitch:-0.56,worldSpace:true)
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
shot("hall-south-side-entry",V3(-95.73,u+1.57,268.18),yaw:-1.28,pitch:0.03,worldSpace:true)
shot("hall-south-office-turn",V3(-85.69,u+1.57,267.45),yaw:0.94,pitch:-0.04,worldSpace:true)
shot("hall-south-side-exit",V3(-80.4,u+1.57,338.66),yaw:1.39,pitch:0.04,worldSpace:true)
shot("hall-south-shutter",V3(-90.47,u+1.57,274.34),yaw:-2.16,pitch:0.19,worldSpace:true)
shot("south-four-entry",V3(-95.55,u+Player.eye,340),yaw:-2.54,pitch:0.09,worldSpace:true)
shot("hall-south-bridge",V3(-94.35,u+1.56,307.2),yaw:0.73,pitch:-0.08,worldSpace:true)
shot("hall-south-apron",V3(-99.45,u+1.56,302.7),yaw:0,pitch:-0.36,worldSpace:true)
shot("hall-south-bank",V3(-95.4,d+1.55,275.3),yaw:2.56,pitch:0.085,worldSpace:true)
shot("hall-south-return",V3(-95.2,u+1.56,375.1),yaw:0.92,pitch:-0.07,worldSpace:true)
shot("south-upper-landing",V3(-99,u+Player.eye,304),yaw:-1.05,pitch:0,worldSpace:true)
shot("south-office-counter",V3(-88.34,u+Player.eye,260.5),yaw:3.04,pitch:-0.12,worldSpace:true)
shot("south-three-tables",V3(-67.61,u+1.58,250.69),yaw:0,pitch:-0.25,worldSpace:true)
shot("south-three-pier",V3(-67.61,u+1.58,248.64),yaw:1.56,pitch:0.12,worldSpace:true)
shot("south-three-ceiling",V3(-41.45,u+1.58,249.73),yaw:0,pitch:0.42,worldSpace:true)
shot("south-three-pair",V3(-74.4,u+1.58,257.5),yaw:-0.55,pitch:0.035,worldSpace:true)
shot("south-three-row",V3(-39.3,u+1.58,257.8),yaw:-0.6,pitch:0.03,worldSpace:true)
shot("south-three-1",V3(-78.34,u+1.58,250.76),yaw:-0.98,pitch:-0.08,worldSpace:true)
shot("south-three-2",V3(-69.68,u+1.58,250.73),yaw:-0.85,pitch:-0.21,worldSpace:true)
shot("south-three-2-return",V3(-67.57,u+1.58,247.22),yaw:3.12,pitch:-0.18,worldSpace:true)
shot("south-three-3",V3(-42.94,u+1.58,245.17),yaw:-2.76,pitch:-0.04,worldSpace:true)
shot("south-three-5",V3(-31.63,u+1.58,250.11),yaw:0,pitch:-0.06,worldSpace:true)
shot("south-three-7",V3(-21.12,u+1.58,252.94),yaw:0,pitch:0.06,worldSpace:true)
shot("hall-south-landing1",V3(-86.4,1.58,240.75),yaw:-0.8,pitch:0.24,worldSpace:true)
shot("hall-south-landing2",V3(-72.1,d+1.58,227.86),yaw:2.26,pitch:0.37,worldSpace:true)
shot("hall-south-landing4",V3(-85.62,16.58,238.95),yaw:-0.88,pitch:-0.28,worldSpace:true)
shot("hall-south-landing-wall",V3(-87.4,d+1.58,238.31),yaw:-1.82,pitch:0.17,worldSpace:true)
shot("hall-south-landing-glass",V3(-84.31,d+1.58,225.06),yaw:-1.04,pitch:0.4,worldSpace:true)
shot("hall-south-landing-exterior",V3(-46,22.58,205),yaw:2.19,pitch:-0.21,worldSpace:true)
shot("hall-south-landing-side",V3(-85.11,u+1.58,234.15),yaw:-0.91,pitch:-0.19,worldSpace:true)
shot("hall-south-landing-top",V3(-81.45,u+1.58,241.19),yaw:-0.63,pitch:-0.19,worldSpace:true)
shot("hall-south-wc-below",V3(-57.5,1.59,247.1),yaw:.pi,pitch:0.31,worldSpace:true)
shot("hall-south-wc-sign",V3(-72.1,d+1.58,246.71),yaw:2.36,pitch:0.084,worldSpace:true)
shot("hall-south-wc-vanity",V3(-64.36,d+1.59,251.1),yaw:1.26,pitch:-0.14,worldSpace:true)
shot("hall-south-wc-stalls",V3(-51.69,d+1.59,251.84),yaw:1.56,pitch:-0.065,worldSpace:true)
shot("hall-south-wc-island",V3(-72.13,d+1.59,253.24),yaw:-1.46,pitch:-0.13,worldSpace:true)
shot("hall-south-wc-wide",V3(-48.94,d+1.58,251.17),yaw:2.98,pitch:-0.115,worldSpace:true)
shot("hall-south-ab-wide",V3(-20.91,d+1.58,243.74),yaw:1.23,pitch:0.085,worldSpace:true)
shot("hall-south-ab-return",V3(-44.14,d+1.58,243.94),yaw:-1.22,pitch:0.105,worldSpace:true)
shot("hall-south-ab-recess",V3(-29,d+1.58,234.4),yaw:-0.97,pitch:-0.05,worldSpace:true)
world.divideSouthSuite(true,player:.zero)
SceneBuilder.syncSouthSuite(world,root:scene.rootNode)
verify(scene.rootNode.childNode(withName:SouthSuite.nodeName,recursively:false)?.isHidden == false,"South suite divider visible")
shot("hall-south-ab-divided",V3(-20.91,d+1.58,243.74),yaw:1.23,pitch:0.085,worldSpace:true)
world.divideSouthSuite(false,player:.zero)
SceneBuilder.syncSouthSuite(world,root:scene.rootNode)
verify(scene.rootNode.childNode(withName:SouthSuite.nodeName,recursively:false)?.isHidden == true,"South suite divider parked")
shot("hall-south-ab-light",V3(-30.6,d+1.58,237.6),yaw:0.84,pitch:0.83,worldSpace:true)
shot("hall-south-ab-entry",V3(-33.72,d+1.58,248.64),yaw:-0.04,pitch:0.19,worldSpace:true)
shot("hall-south-one-gallery",V3(-40.1,d+1.58,246.63),yaw:-2.95,pitch:0.01,worldSpace:true)
shot("hall-south-one-counter",V3(-36.7,d+1.58,251.24),yaw:2.69,pitch:-0.06,worldSpace:true)
shot("hall-south-one-recess",V3(-20,d+1.58,249.76),yaw:.pi,pitch:-0.04,worldSpace:true)
shot("hall-south-one-four",V3(-14.25,d+1.58,253.6),yaw:1.17,pitch:-0.09,worldSpace:true)
shot("hall-south-two-gallery",V3(-67.65,d+1.58,391.66),yaw:2.79,pitch:0.01,worldSpace:true)
shot("hall-south-two-five",V3(-44.74,d+1.58,396.055),yaw:-1.2,pitch:-0.06,worldSpace:true)
shot("hall-south-paired-doors",V3(-95.3,d+1.58,277.93),yaw:-1.57,pitch:0.035,worldSpace:true)
shot("hall-south-meeting-one",V3(-89.35,d+1.58,276.86),yaw:-1.05,pitch:-0.105,worldSpace:true)
shot("hall-south-meeting-two",V3(-82.82,d+1.58,349.37),yaw:1.99,pitch:-0.09,worldSpace:true)
shot("hall-south-meeting-clock",V3(-83.22,d+1.58,275.9),yaw:2.11,pitch:0.025,worldSpace:true)
shot("hall-south-meeting-aisle",V3(-95.3,d+1.58,345.11),yaw:-2.34,pitch:0.065,worldSpace:true)
shot("hall-south-one-office",V3(-87.04,Player.eye,258.85),yaw:-2.81,pitch:-0.08,worldSpace:true)
shot("hall-south-two-office",V3(-87.03,Player.eye,334.63),yaw:0.09,pitch:-0.13,worldSpace:true)
shot("hall-south-sink",V3(-86.92,Player.eye,261.49),yaw:2.66,pitch:-0.11,worldSpace:true)
shot("hall-south-lockers",V3(-87.03,Player.eye,331.86),yaw:0.22,pitch:-0.06,worldSpace:true)
shot("hall-south-door",V3(-80.4,Player.eye,257.6),yaw:1.74,pitch:0.02,worldSpace:true)
shot("south-office",V3(-89.24,u+Player.eye,261.92),yaw:-0.93,pitch:-0.16,worldSpace:true)
shot("hall-south-maps",V3(-90.05,d+1.4,224.19),yaw: -.pi/2,pitch:-0.04,worldSpace:true)
shot("hall-south-desk",V3(-95.2,d+1.58,223.3),yaw:-2.36,pitch:0.035,worldSpace:true)
shot("hall-south-turn",V3(-95.55,d+1.58,224.8),yaw:-2.93,pitch:0.055,worldSpace:true)
shot("hall-south-wood",V3(-97.65,d+1.58,305.1),yaw:-2.28,pitch:0.19,worldSpace:true)
shot("hall-south-relief",V3(-93.3,d+2.4,310.6),yaw:-2.29,pitch:0.55,worldSpace:true)
shot("south-reception",V3(-97.2,d+Player.eye,222.6),yaw:-2.2,pitch:0.02,worldSpace:true)
shot("hall-south-daylight",V3(-96.9,d+1.55,302.3),yaw:-3.03,pitch:0.16,worldSpace:true)
shot("hall-south-glazing",V3(-97.2,d+1.55,252),yaw:2.21,pitch:0.18,worldSpace:true)
shot("hall-south-fold",V3(-96.9,d+1.55,304.3),yaw:-2.74,pitch:0.68,worldSpace:true)
shot("south-grid-window-seats",V3(-96.72,d+Player.eye,253.28),yaw:2.61,pitch:-0.18,worldSpace:true)
shot("south-grid-seat-foot",V3(-97.3,d+0.72,328.06),yaw:2.04,pitch:-0.17,worldSpace:true)
shot("south-grid-entrance-light",V3(-95.25,d+Player.eye,308.6),yaw:-1.85,pitch:0.04,worldSpace:true)
shot("south-grid-entrance-two",V3(-96.9,d+Player.eye,372.9),yaw:-2.72,pitch:0.12,worldSpace:true)
shot("south-grid-wall-joints",V3(-95.1,d+Player.eye,301.0),yaw:-2.2,pitch:0.01,worldSpace:true)
shot("south-grid-hall-marker",V3(-95.45,d+Player.eye,390.1),yaw:-0.22,pitch:0.245,worldSpace:true)
shot("south-grid-directions",V3(-97.05,d+Player.eye,246),yaw:0,pitch:0.18,worldSpace:true)
shot("south-concourse",V3(-95.2,d+Player.eye,248),yaw:.pi,pitch:0.105,worldSpace:true)
shot("south-one-door",V3(-97,d+Player.eye,318),yaw:-0.73,pitch:0.14,worldSpace:true)
shot("south-gallery-ride",V3(-98.795,d+Player.eye,274.5),yaw:.pi,pitch:0.27,worldSpace:true)
shot("hall-south-plate",V3(-102.6,d+Player.eye,62.55),yaw:.pi,pitch:-0.43,worldSpace:true)
shot("hall-south-duct",V3(-103.75,d+Player.eye,59.4),yaw:.pi,pitch:0.49,worldSpace:true)
shot("hall-south-wall",V3(-105.3,d+Player.eye,61.5),yaw:-2.27,pitch:-0.035,worldSpace:true)
shot("hall-south-reverse",V3(-103.265,d+Player.eye,104.2),yaw:0,pitch:-0.25,worldSpace:true)
shot("south-corridor",southStop.pos+V3(0,Player.eye,0),yaw:southStop.yaw,pitch:southStop.pitch,worldSpace:true)
shot("south-belt",V3(-101.935,d+Player.eye,99),yaw:.pi,pitch:-0.19,worldSpace:true)
shot("south-return",V3(-105.6,d+Player.eye,197),yaw:0,pitch:0.02,worldSpace:true)
shot("terrace-approach",V3(-70,d+Player.eye,0),yaw:.pi/2,pitch:0.12,worldSpace:true)
if let camera = world.teleports.first(where:{$0.name=="Waterfront Terrace"}) {
    shot("terrace-reference",camera.pos+V3(0,Player.eye,0),yaw:camera.yaw,pitch:camera.pitch,worldSpace:true)
}
shot("terrace-threshold",V3(-103.6,d+Player.eye,23),yaw:.pi,pitch:-0.26,worldSpace:true)
shot("terrace-turn",V3(-103.6,d+Player.eye,-2.2),yaw:.pi,pitch:0.11,worldSpace:true)
shot("terrace-doors",V3(-103.6,d+Player.eye,19.8),yaw:.pi,pitch:0.05,worldSpace:true)
shot("terrace-overhead",V3(-124,36,-25),yaw:-2.47,pitch:-0.68,worldSpace:true)
shot("terrace-street",V3(-115,Player.eye,-25),yaw:-2.62,pitch:0.22,worldSpace:true)
shot("terrace-corner",V3(-116,7.3,-29),yaw:-2.51,pitch:0.01,worldSpace:true)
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
let sheetView = world.teleports.first { $0.name=="Tower Pressed Panels" }!
shot("tower-sheets",sheetView.pos,yaw:sheetView.yaw,pitch:sheetView.pitch,worldSpace:true)
shot("tower-sheets-side",V3(21,39,-63),yaw:-2.57,pitch:0.29,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="Tower Service Frame"}) {
    let view = world.teleports[i]
    print("Tower service frame startArea",i+1)
    shot("tower-service-frame",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("tower-escalator-bracket",V3(48,20,-32),yaw:2.72,pitch:0.78,worldSpace:true)
shot("tower-eaves",V3(16,29,-74),yaw:.pi,pitch:0.45,worldSpace:true)
shot("tower-corner",V3(71,27,-83),yaw:2.44,pitch:0.15,worldSpace:true)
shot("tower-plaza", V3(0.8, d + 1.58, -102), yaw: .pi, pitch: 0.27)
shot("tower-arrival",V3(40.5,35.15-2.2*22.55/46.4+Player.eye,-20.17),yaw:.pi/2,pitch:0.22,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="Tower Inclined Glazing"}) {
    let view = world.teleports[i]
    print("Tower glazing startArea",i+1)
    verify(view.fly,"Tower glazing flight")
    shot("tower-escalator-glazing",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("tower-escalator-head",V3(51,32,-40),yaw:2.68,pitch:0.08,worldSpace:true)
shot("tower-escalator-span",V3(61,20,-60),yaw:.pi,pitch:0.13,worldSpace:true)
shot("tower-escalator-ride",V3(64,35.15-25.7*22.55/46.4+Player.eye,-20.17),yaw:.pi/2,pitch:0.41,worldSpace:true)
shot("tower-escalator-down",V3(80,12.6+4.7*22.55/46.4+Player.eye,-21.63),yaw:-.pi/2,pitch:-0.42,worldSpace:true)
shot("tower-escalator-transfer",V3(86.6,12.6+Player.eye,-20.17),yaw:.pi/2,pitch:0.23,worldSpace:true)
shot("east-divider",V3(318,Player.eye,33),yaw:-2.95,pitch:0.25,worldSpace:true)
for name in ["East 1 Floor Finish","East 1 Service Bays","East 1 Divider Frame"] {
    verify(world.teleports.filter { $0.name == name }.count == 1,name+" unique viewpoint")
}
if let view = world.teleports.first(where:{$0.name=="East 1 Floor Finish"}) {
    verify(world.area(at:view.pos)?.name=="East 1" && world.resolve(P2(view.pos.x,view.pos.z),y:0) != nil,"East 1 floor finish inspection point clear")
    shot("east-slab-one",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("east-slab-four",V3(342.4,Player.eye,-82),yaw:0.16,pitch:-0.135,worldSpace:true)
if let view = world.teleports.first(where:{$0.name=="East 1 Lantern"}) {
    verify(world.area(at:view.pos)?.name=="East 1" && world.resolve(P2(view.pos.x,view.pos.z),y:0) != nil,"East 1 lantern inspection point clear")
    shot("east-lantern-one",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("east-lantern-four",V3(294,Player.eye,-104),yaw:-2.68,pitch:0.37,worldSpace:true)
shot("east-truss",V3(276,Player.eye,60),yaw:-1.7,pitch:1.17,worldSpace:true)
if let view = world.teleports.first(where:{$0.name=="East 1–2 Partition"}) {
    for closed in [false,true] {
        world.setPartition(0,closed:closed,player:view.pos)
        SceneBuilder.syncEastPartitions(world,root:scene.rootNode)
        shot(closed ? "east-divider-closed" : "east-divider-open",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
        if let frame = world.teleports.first(where:{$0.name=="East 1 Divider Frame"}) {
            verify(world.resolve(P2(frame.pos.x,frame.pos.z),y:0) != nil,"Divider frame viewpoint clear, closed "+String(closed))
            shot(closed ? "east-frame-closed" : "east-frame-open",frame.pos+V3(0,Player.eye,0),yaw:frame.yaw,pitch:frame.pitch,worldSpace:true)
        }
    }
    world.setPartition(0,closed:false,player:view.pos)
    SceneBuilder.syncEastPartitions(world,root:scene.rootNode)
}
if let view = world.teleports.first(where: { $0.name=="East 4 Linked Halls" }) {
    verify(world.area(at:view.pos)?.name=="East 4" && world.resolve(P2(view.pos.x,view.pos.z),y:0) != nil,"East 4 linked hall viewpoint clear")
    shot("east-linked-four",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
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
if let v = world.teleports.first(where:{$0.name=="East 1 Sign Frame"}) {
    verify(world.area(at:v.pos)?.name=="East 1" && world.resolve(P2(v.pos.x,v.pos.z),y:0) != nil,"Sign frame viewpoint clear")
    shot("east-sign-frame",v.pos+V3(0,Player.eye,0),yaw:v.yaw,pitch:v.pitch,worldSpace:true)
}
shot("east-sign-loading",V3(314,Player.eye,-105),yaw:-1.19,pitch:0.39,worldSpace:true)
shot("east-hall-panel",V3(282,Player.eye,37),yaw:0.02,pitch:0.43)
shot("east-suspended-north",V3(331,d+Player.eye,-6.2),yaw:0.68,pitch:0.04)
shot("east-lobby-step",V3(290.75,Player.eye,13.93),yaw:.pi,pitch:0.43)
shot("east-lobby-return",V3(290.75,Player.eye,18.5),yaw:0,pitch:0.48)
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
shot("east-truck-south",V3(325,48,170),yaw:0.65,pitch:-0.69,worldSpace:true)
shot("east-truck-north",V3(400,35,-174),yaw:-2.6,pitch:-0.66,worldSpace:true)
shot("east-truck-stalls",V3(354,Player.eye,131),yaw:-2.45,pitch:-0.17,worldSpace:true)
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
for (label,file) in [("East 1 Roof Folds","east-fold-one"),("East 4 Roof Folds","east-fold-four")] {
    let view = world.teleports.first { $0.name==label }!
    shot(file,view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
for (i,roof) in world.eastRoofs.enumerated() {
    let eye = V3((roof.x0+roof.x1)/2,32.05,(roof.z0+roof.z1)/2+29)
    shot("east-crown-"+String(i+1),eye,yaw:0,pitch:0.10,worldSpace:true)
    if i==3 {
        let middle = V3((roof.x0+roof.x1)/2,29.24,(roof.z0+roof.z1)/2)
        shot("east-glass-skyline",middle+V3(0,0,-27.5),yaw:.pi,pitch:0.12,worldSpace:true)
        shot("east-glass-neighbour",middle+V3(27.5,0,0),yaw:.pi/2,pitch:0.08,worldSpace:true)
    }
    if i==0 || i==3 {
        shot("east-glass-"+String(i+1),eye+V3(-12,-1.24,0),yaw:-0.64,pitch:-0.115,worldSpace:true)
    }
}
shot("east-fold-plan",V3(278.5,124,62.71),yaw:0,pitch:-1.570796,worldSpace:true)
shot("east-roofs", V3(200, 148, 231), yaw: -0.8, pitch: -0.49)
for dest in world.teleports where ["Visitor & Business Center","LAWSON Entrance","PRONTO","Service Corner"].contains(dest.name) {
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
if let view = world.teleports.first(where:{$0.name=="West Loading Elevation"}) {
    shot("hall-yard-elevation",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("hall-yard-truss",V3(45,Player.eye,225),yaw:-0.48,pitch:0.46,worldSpace:true)
shot("hall-yard-risers",V3(36,World.upper+Player.eye,212),yaw:-0.85,pitch:0.32,worldSpace:true)
shot("hall-yard-end",V3(82,Player.eye,210),yaw:0.59,pitch:0.14,worldSpace:true)
shot("garage-access",V3(-62,Player.eye,406.1),yaw:1.31,pitch:-0.05,worldSpace:true)
let p3Entry = world.teleports.first { $0.name=="P3 Hall Doors" }!
shot("garage-doors",p3Entry.pos+V3(0,Player.eye,0),yaw:p3Entry.yaw,pitch:p3Entry.pitch,worldSpace:true)
shot("garage-gallery",V3(-95.5,d+Player.eye,384.9),yaw:3.12,pitch:0.24,worldSpace:true)
shot("garage-well",V3(-93.52,u+Player.eye,396.6),yaw:2.68,pitch:-0.23,worldSpace:true)
shot("garage-gallery-turn",V3(-94.2,d+Player.eye,403.8),yaw:0.34,pitch:0.16,worldSpace:true)
shot("garage-doors-open",V3(-90.6,d+Player.eye,404),yaw:1.57,pitch:-0.11,worldSpace:true)
shot("garage-doors-return",V3(-94.46,u+Player.eye,404),yaw:-1.57,pitch:-0.09,worldSpace:true)
shot("garage-directory",V3(-88.65,u+Player.eye,402.62),yaw:0,pitch:-0.08,worldSpace:true)
shot("garage-lobby",V3(-87.8,d+Player.eye,405.4),yaw:0.32,pitch:0.03,worldSpace:true)
shot("garage-deck",V3(-80,u+Player.eye,405),yaw:-1.63,pitch:0.01,worldSpace:true)
let garageView = world.teleports.first { $0.name=="P3 Roof Aisle" }!
shot("garage-aisle",garageView.pos+V3(0,Player.eye,0),yaw:garageView.yaw,pitch:garageView.pitch,worldSpace:true)
shot("garage-hall-row",V3(-42,garageTop+7,411),yaw:0,pitch:-0.51,worldSpace:true)
shot("garage-roof",V3(-83,SouthGarage.heights[7]+Player.eye,408),yaw:-1.74,pitch:-0.05,worldSpace:true)
shot("garage-overhead",V3(-47,91,444),yaw:0,pitch:-1.22,worldSpace:true)
shot("garage-ramp",V3(-65,d+Player.eye,422),yaw:-1.57,pitch:0.075,worldSpace:true)
if let view = world.teleports.first(where:{$0.name=="Pier Fishing Walk"}) {
    shot("pier-fishing-walk",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
} else { verify(false,"Pier Fishing Walk destination") }
verify(world.signs.filter { $0.text=="Pier caution" }.count==6,"Six fishing walk warning plates")
do {
    // Fitted to ten PLATEAU wall edges in the operator's img_slider5.
    let lens = cam.camera!
    let fov = lens.fieldOfView
    lens.fieldOfView = 40.7
    shot("pier-photo-skyline",V3(-156.6,2.4,369.1),yaw:0.388,pitch:0.02,worldSpace:true)
    lens.fieldOfView = fov
}
shot("channel-quay",V3(-290,48,103),yaw:0.94,pitch:-0.245,worldSpace:true)
shot("pier-bank",V3(-134.7,Player.eye,331),yaw:-0.39,pitch:-0.16,worldSpace:true)
shot("channel-bridge",V3(-489,69,-281),yaw:1.6,pitch:0.085,worldSpace:true)
shot("channel-towers",V3(-341,23,29),yaw:0.68,pitch:0.086,worldSpace:true)
shot("channel-office-wings",V3(-202,53,-154),yaw:0.24,pitch:0.018,worldSpace:true)
shot("pier-water",V3(-137,Player.eye,295),yaw:1.19,pitch:-0.16,worldSpace:true)
shot("pier-north",V3(-133,Player.eye,109),yaw:-2.42,pitch:0.02,worldSpace:true)
if let v = world.teleports.first(where:{$0.name=="South Waterfront"}) {
    shot("hall-park-south",v.pos+V3(0,Player.eye,0),yaw:v.yaw,pitch:v.pitch,worldSpace:true)
}
shot("hall-park-shades",V3(-121,12,241),yaw:-2.04,pitch:0.19,worldSpace:true)
shot("hall-park-outer",V3(-184,21,312),yaw:-1.54,pitch:-0.09,worldSpace:true)
shot("hall-park-inside",V3(-100,World.upper+1.58,269),yaw:1.6,pitch:0.19,worldSpace:true)
shot("hall-park-steps",V3(-136,Player.eye,218),yaw:-2.36,pitch:-0.062,worldSpace:true)
shot("hall-park-corner",V3(-127,9.5,201),yaw:-2.18,pitch:0.35,worldSpace:true)
shot("hall-park-terrace",V3(-154,31,224),yaw:-1.57,pitch:-0.87,worldSpace:true)
shot("hall-park-piles",V3(-126.5,Player.eye,235),yaw:0.53,pitch:0.025,worldSpace:true)
shot("pier-square",V3(-135.8,Player.eye,213),yaw:-2.8,pitch:0.018,worldSpace:true)
shot("pier-shelter",V3(-136.5,Player.eye,370),yaw:-2.56,pitch:0.04,worldSpace:true)
shot("pier-rail",V3(-134.8,Player.eye,323),yaw:0.36,pitch:-0.07,worldSpace:true)
shot("pier-aerial",V3(-200,97,161),yaw:-2.41,pitch:-0.62,worldSpace:true)
shot("pier-gate-1",V3(-101.2,1.58,279),yaw:-1.57,pitch:0.075,worldSpace:true)
shot("pier-gate-2",V3(-99,1.58,344),yaw:-1.96,pitch:0.10,worldSpace:true)
shot("pier-gate-through",V3(-87,1.58,349),yaw:-1.57,pitch:0.1,worldSpace:true)
shot("pier-gate-return",V3(-74,1.58,279),yaw:1.57,pitch:0.1,worldSpace:true)
shot("pier-gate-bays",V3(-93.7,1.58,357),yaw:1.28,pitch:0.0,worldSpace:true)
shot("pier-gate-frame",V3(-95,1.58,270),yaw:-2.97,pitch:0.09,worldSpace:true)
shot("pier-gate-outside",V3(-107.4,1.58,303),yaw:-2.83,pitch:0.08,worldSpace:true)
shot("pier-gate-row",V3(-96,1.58,262),yaw:0.98,pitch:-0.02,worldSpace:true)
shot("pier-gate-end",V3(-106.4,1.58,400),yaw:-0.81,pitch:0.04,worldSpace:true)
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
shot("hall-terminal",terminalView.pos+V3(0,Player.eye,0),yaw:terminalView.yaw,pitch:terminalView.pitch,worldSpace:true)
shot("hall-counter",V3(59.92,d+Player.eye,-9.25),yaw:0,pitch:0.025,worldSpace:true)
shot("hall-counter-worktop",V3(61.34,d+1.82,-12.22),yaw:0.48,pitch:-0.365,worldSpace:true)
shot("hall-leaflets",V3(57.5,d+1.58,-11.45),yaw:0,pitch:-0.31,worldSpace:true)
shot("hall-welcome",V3(55.4,d+1.58,-9.5),yaw:-0.66,pitch:0.015,worldSpace:true)
shot("hall-desk-stone",V3(60,d+1.58,-6.5),yaw:0,pitch:-0.26,worldSpace:true)
shot("hall-desk-stone-side",V3(55.8,d+1.58,-8.2),yaw:-0.58,pitch:-0.29,worldSpace:true)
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
shot("hall-column-sleeves",V3(83.1,d+1.58,-4.15),yaw:-2.18,pitch:0.055,worldSpace:true)
shot("hall-atrium-cobalt",V3(32.6,Player.eye,130.5),yaw:-2.48,pitch:-0.11,worldSpace:true)
shot("hall-atrium-round-cabinet",V3(26.2,Player.eye,105),yaw:-2.08,pitch:-0.18,worldSpace:true)
shot("hall-atrium-machines-one",V3(35.5,Player.eye,130),yaw:-2.32,pitch:-0.035,worldSpace:true)
shot("hall-atrium-machines-two",V3(-19.5,Player.eye,130),yaw:2.32,pitch:-0.035,worldSpace:true)
shot("hall-folds",V3(64.4,d+1.58,-10.6),yaw:-0.82,pitch:0.61,worldSpace:true)
shot("hall-folds-west",V3(101.7,d+1.58,2.6),yaw:-2.28,pitch:0.6,worldSpace:true)
if let i = world.teleports.firstIndex(where:{$0.name=="Entrance Hall Stone"}) {
    let view = world.teleports[i]
    print("Entrance Hall stone startArea",i+1)
    verify(world.resolve(P2(view.pos.x,view.pos.z),y:d) != nil,"Entrance Hall stone viewpoint clear")
    shot("hall-stone-guide",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("hall-stone-columns",V3(85,d+Player.eye,-4.15),yaw:-2.29,pitch:-0.2,worldSpace:true)
shot("hall-polish",V3(66.2,d+1.58,-4.15),yaw:-.pi/2,pitch:-0.21,worldSpace:true)
shot("hall-polish-end",V3(125,d+1.58,-4.15),yaw:-.pi/2,pitch:-0.18,worldSpace:true)
shot("hall-shades",shadeWalk.pos+V3(0,Player.eye,0),yaw:shadeWalk.yaw,pitch:shadeWalk.pitch,worldSpace:true)
shot("hall-shade-hems",V3(86.9,14.28,-4.15),yaw:-1.27,pitch:0.66,worldSpace:true)
shot("hall-truss",V3(78,d+1.58,-3),yaw:-0.85,pitch:0.51,worldSpace:true)
shot("entrance-hall", V3(53, d + 1.58, -4.15), yaw: -.pi / 2, pitch: 0.09)
shot("parc-approach",V3(488,d+Player.eye,-3.8),yaw:-1.57,pitch:0.14)
shot("parc-dining",V3(527,10.5+Player.eye,3.5),yaw:0,pitch:0.07)
shot("parc-entry",V3(500,d+Player.eye,9.7),yaw:-1.24,pitch:0.27)
shot("gallery-east2",V3(393,d+Player.eye,-3.825),yaw:.pi/2,pitch:-0.17)
shot("gallery-newel",V3(390.94,d+1.12,-3.62),yaw:2.23,pitch:-0.38)
shot("gallery-apron",V3(391,d+1.58,-1.4),yaw:.pi/2,pitch:-0.65)
shot("gallery-diamond",V3(388.55,d+1.58,-3.825),yaw:-.pi/2,pitch:-0.56)
shot("gallery-east2-axis",V3(369.75,Player.eye,-0.55),yaw:.pi,pitch:0.19)
shot("gallery-east4-axis",V3(325.75,Player.eye,-6.95),yaw:0,pitch:0.19)
shot("gallery-star",V3(369.75,Player.eye,-0.65),yaw:0,pitch:-0.52)
shot("gallery-under",V3(364,Player.eye,-1.35),yaw:-1.27,pitch:0.49)
shot("gallery-aisles",V3(374.6,Player.eye,3.6),yaw:1.66,pitch:-0.09)
shot("gallery-east2-path",V3(369.75,Player.eye,-8.65),yaw:.pi,pitch:-0.19)
shot("gallery-balcony-out",V3(377,d+Player.eye,11.65),yaw:0.1,pitch:-0.17)
shot("gallery-balcony-north",V3(333,d+Player.eye,-18.65),yaw:.pi-0.1,pitch:-0.17)
shot("tower-escalator-window",V3(64,35.15-25.7*22.55/46.4+Player.eye,-21.63),yaw:0.16,pitch:-0.11,worldSpace:true)
shot("gallery-lobby-two",V3(369.75,Player.eye,-3.65),yaw:.pi,pitch:0.21)
shot("gallery-lobby-four",V3(325.75,Player.eye,-3.95),yaw:0,pitch:0.21)
shot("gallery-lobby-vents",V3(376.8,Player.eye,3.95),yaw:-2.97,pitch:0.53)
shot("gallery-lobby-edge",V3(377,d+Player.eye,10.4),yaw:0.98,pitch:-0.21)
shot("gallery-lobby-doors",V3(368,Player.eye,8.25),yaw:2.84,pitch:0.08)
shot("gallery-landing",V3(346.55,d+Player.eye,-3.8),yaw: -.pi/2,pitch:-0.145)
shot("gallery-rail",V3(357,d+Player.eye,-16.9),yaw:-2.29,pitch:-0.3)
shot("gallery-fascia",V3(353,Player.eye,-9),yaw:-2.18,pitch:0.48)
shot("gal2-cross",V3(343,d+Player.eye,-3.8),yaw:-1.73,pitch:0.08)
for (i,name) in ["Tokyo Bay Kitchen","Royal Cafeteria","Tsukiji Shokudo Genchan","C&C Dining","FamilyMart Galleria"].enumerated() {
    let dest = world.teleports.first { $0.name == name }!
    shot("gallery-food-"+String(i),dest.pos+V3(0,Player.eye,0),yaw:dest.yaw,pitch:dest.pitch,worldSpace:true)
}
shot("gallery-counter",V3(324.8,d+Player.eye,13.1),yaw:.pi,pitch:-0.04)
if let h = world.teleports.first(where:{$0.name=="Tokyo Bay Kitchen Pickup"}) {
    let previous = cam.camera?.fieldOfView
    cam.camera?.fieldOfView = h.fieldOfView
    shot("harbor-pickup",h.pos+V3(0,Player.eye,0),yaw:h.yaw,pitch:h.pitch,worldSpace:true)
    if let previous { cam.camera?.fieldOfView = previous }
}
shot("harbor-window-bar",V3(331.95,d+Player.eye,15.51),yaw:-1.15,pitch:-0.25)
shot("harbor-counter-side",V3(328.74,d+Player.eye,18.48),yaw:1.973,pitch:0.115)
shot("harbor-aisle",V3(314.11,d+Player.eye,15.82),yaw:-1.69,pitch:-0.086)
shot("harbor-seats",V3(333.5,d+Player.eye,15.86),yaw:1.99,pitch:-0.39)
shot("gal2-shop",V3(363,d+Player.eye,-16.7),yaw:-0.8)
shot("gal2-lobby",V3(360.75,Player.eye,2),yaw:.pi,pitch:0.05)
shot("gal2-well",V3(348.25,d+Player.eye,1),yaw:-1.56,pitch:-0.36)
shot("galleria-frame",V3(285,d+1.58,-3.8),yaw:.pi/2,pitch:0.78)
// Approximate img-east-05.jpg from the first run of square inlays.
// Centre-crop the 1280 x 800 result to 632:447 for comparison.
if let lens = cam.camera {
    let previous = lens.fieldOfView
    lens.fieldOfView = 54.5
    shot("galleria-crossing-trusses",V3(270.90,6.80,-3.825),yaw: -.pi/2-0.009,pitch:0.006,worldSpace:true)
    lens.fieldOfView = previous
}
if let i = world.teleports.firstIndex(where:{$0.name=="Galleria Shop Arcade"}) {
    let view = world.teleports[i]
    print("Galleria shop arcade startArea",i+1)
    shot("galleria-shop-arcade",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("galleria-south-arcade",V3(316,d+Player.eye,9.7),yaw:-1.29,pitch:0.11)
shot("galleria-window",V3(363,d+1.58,-9),yaw:-0.85,pitch:0.555)
shot("galleria-rail",V3(326,d+1.58,3.45),yaw:-2.27,pitch:0.52)
if let i = world.teleports.firstIndex(where:{$0.name=="Galleria Stone Aisle"}) {
    let view = world.teleports[i]
    print("Galleria stone aisle startArea",i+1)
    shot("galleria-inlays",view.pos+V3(0,Player.eye,0),yaw:view.yaw,pitch:view.pitch,worldSpace:true)
}
shot("galleria-stone",V3(317,d+1.58,-3.8),yaw:-.pi/2,pitch:-0.35)
if let i = world.teleports.firstIndex(where:{$0.name=="Galleria Roof Trusses"}),
   let shades = scene.rootNode.childNode(withName:"Galleria roof shades",recursively:false) as? GalleriaShades {
    let view = world.teleports[i]
    let eye = view.pos+V3(0,Player.eye,0)
    print("Galleria roof startArea",i+1)
    shot("galleria-roof-covered",eye,yaw:view.yaw,pitch:view.pitch,worldSpace:true)
    shades.toggleCoverage()
    shot("galleria-stone-open",V3(317,d+1.58,-3.8),yaw:-.pi/2,pitch:-0.35)
    shot("gallery-east2-open",V3(393,d+Player.eye,-3.825),yaw:.pi/2,pitch:-0.17)
    shot("galleria-roof-open",eye,yaw:view.yaw,pitch:view.pitch,worldSpace:true)
    func roofSample() -> NSBitmapImageRep {
        let image = renderer.snapshot(atTime:0,with:CGSize(width:320,height:200),antialiasingMode:.none)
        return NSBitmapImageRep(data:image.tiffRepresentation!)!
    }
    let openRoof = roofSample()
    shades.toggleCoverage()
    let coveredRoof = roofSample()
    var changed = 0
    for y in 0..<110 {
        for x in 80..<240 {
            let open = openRoof.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.blueComponent ?? 0
            let covered = coveredRoof.colorAt(x:x,y:y)?.usingColorSpace(.sRGB)?.blueComponent ?? 0
            if abs(open-covered)>0.08 { changed += 1 }
        }
    }
    print("Galleria roof changed pixels",changed)
    verify(changed>2500,"Galleria shades visibly change the overhead view")
    shades.toggleCoverage()
    shot("galleria-pendant",V3(393,21.75,1.154),yaw:.pi/2,pitch:0.36)
    shot("galleria-roof-web",V3(393,20,-3.8),yaw:.pi/2,pitch:0.62)
    shades.toggleCoverage()
    verify(!shades.isHidden && shades.surfaces.count==6,"Galleria shade and aisle appearance restored")
    shot("galleria-stone-restored",V3(317,d+1.58,-3.8),yaw:-.pi/2,pitch:-0.35)
} else { verify(false,"Galleria roof control available") }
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
if failures==0 {
    let data = try JSONSerialization.data(withJSONObject:previewCameras,options:[.sortedKeys])
    try data.write(to:URL(fileURLWithPath:out).appendingPathComponent("cameras.json"),options:.atomic)
}
exit(failures == 0 ? 0 : 1)
