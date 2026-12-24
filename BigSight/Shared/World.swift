import Foundation
import simd

enum Mat: Int, CaseIterable {
    case entryGlass, portalLamp, portalDrum, portalThreshold, portalStripe, portalInlay, mastBlue, guideway, stayCable, staySocket, parkPane, parkCladding, stationPavers, forecourtStone, walkBrick, warningStuds, yaguraLamp, yaguraStep, yaguraGrip, yaguraTile, parkPavers, parkSand, pierBlocks, pierPile, pierTimber, rescueOrange, rescueWhite
    case galleryDuct, galleryPendant, gallerySteel, galleryWeb, gallerySoffit, galleryWindow, hallFascia, seatPlate, entranceShade, platformTile, stationBlue, stationGlazing, terminalRoad, cafeOak, cafePlaster, guideBase, guideShell, auditoriumWall, auditoriumBlue, velour, stageMaple, acoustic, acousticGlow, fabricLight
    case whiteAuto, lotAsphalt, lotStripe, annexFloor, annexChannel, annexOutlet, annexMetal, annexGrate, safetyYellow, columnShade
    case deskOak, southBlocks
    case walkwayCeiling, walkwayPanel, walkwayStone, walkwayLanding
    case yardPanel, yardRibs, yardAsphalt
    case southConcrete, southPit, southLamp, southHalo
    case southCabinet, southOfficeTile, southLining, southFascia, southCover, southTimber, southStone, southReveal, southShutter, southCove, southGlow, southSlot, solar, southBeam, southDuct, meetingCarpet, clearPane, westMeetingFloor, westMeetingWall
    case galleryMarble, galleryDecal, galleryGuide, galleryDining, galleryScreen, galleryStone, streetLanding, galleryLanding, galleryAisle, galleryStripe
    case linkBand, linkFloor, linkLiner, linkFrame, bridgePier, bridgeTile, bridgePanel, galleriaShade, diningTile, bridgeMetal, portalTile, water, ground, asphalt, paving, deck, grass, path
    case eastAlcove, eastLining, eastDisplay, eastEndPanel, eastReveal, eastExitLight, eastSoffit, eastReturn, eastLampHalo, eastDaylight, officeFloor, officeWall, eastConcrete, eastPit, eastSteel, eastBand, eastGlow, eastLamp
    case hallFloor, lobbyFloor, atriumGlass, westCover, westDeck, westLining, westCheek, atriumScreen, westClerestory, atriumHalo, atriumGrate, westRoofSheet, westChord, westHeader, westCapMetal, roofResin, roofTimber, westLamp, westDuct
    case thermalGlass, crownGreen, concrete, wallPanel, glass, roof, slab, cityGlass, cityConcrete
    case harborOak, harborBrick, harborMaple, harborTile
    case curryAsh, curryTile, currySauce, curryCrumb, sampleGlass, arcadeGlass, sampleChina
    case crossingBrick, palmBark, palmShade, palmSun, clippedHedge, gardenLawn, portalPost, portalRod, approachGlass, soffitSheet, towerIncline, escalatorPane, shellMetal, steel, pierFrame, pierWeb, pierPane, towerBay, bayReflector, towerBrace, towerCurtain, bayTrim, cedar, plazaLeaf, plazaField, plazaTile, plazaInlay, plazaChrome, plazaScreen, plazaMitre, towerSkin, titanium, darkGlass, red, dark, light, rail, stair, step, truss, shutter, wood, carpet, seat, ceiling, partition, pit, hallWall, hallBase, checker, atriumFloor, darkCeiling, brick, canopy, pink, triPaving, chevron, louvre, slatWood, teal, khaki, deckCeiling, hallStone, northStone, northGlass, concourseStone, concourseRoof, shopStock, shopVent, cafeWrap, serviceWrap, ivory, terrazzo, pastelCarpet, roomCarpet, taupeCarpet, relief, triCeiling
    case westLookoutPane, westPassageGlass, westTerracePane, westTerraceSlope, westSash, westEave, westSkylight, westSoffit, westNozzle
    case foyerCarpet, foyerWine, loungeFrost, diningFloor, diningChair, diningCeiling, diningLinen
    case southFluting
    case suiteBlue, suiteSoffit, suiteVault, suitePlaster, galleryLobbyGlass
    case bridgeScreen, nationalFlag, whiteFlag, eastLiner, eastClerestory, eastRoofHalo, dividerSteel, dividerHousing, dividerBand
    case leafLitter, reliefLog, speakerOak, loungeWeave, roomYellow, roomDado, roomCream, roomUmber, roomOlive, foyerGold, foyerStone
    case twinOffice, skylineTower, skylineBrick, skylineOffice
    case yaguraFabric, stationFascia, planterSlat, planterSoil, southPlanting, southRoofSkin, garageRoof
    case southSeat, southWainscot
    case sixthWall, sixthRaft, sixthWeave, sixthBlue, sixthDrape, sixthBrace, sixthDesk, sixthPane
    case receptionPrint, receptionGlass
    case blackLeather, creamLeather, boardVeneer, executiveRail
    case pierRiser, meetingChrome, meetingLining, meetingArt
    case channelTower, channelOffice, frontierFacade, tftFacade, skylineBalcony, eastFold, eastOuterGlass, eventPanel, eventStone
    case westSphere
    case rinkaiConcourse, rinkaiThreshold, rinkaiTile, rinkaiWall, gateLED, rinkaiGate, rinkaiIC, rinkaiTap
    case rinkaiGlassBlocks, rinkaiFanlight, rinkaiFascia, rinkaiSoffit, rinkaiReveal
    case rinkaiFareNotice, rinkaiWindow, rinkaiEndWindow, rinkaiDoorWindow, rinkaiDoorPair, rinkaiBand
    case rinkaiGuides, rinkaiQueue1, rinkaiQueue2, rinkaiWomen, rinkaiSlats, rinkaiCove, rinkaiVent, rinkaiStuds, rinkaiAccent, rinkaiWave, rinkaiStripe, rinkaiBlue, rinkaiShell, rinkaiShopGlass, rinkaiGlazing, rinkaiFarGlass, rinkaiStrap, rinkaiJamb, rinkaiPriorityGrip, rinkaiUpholstery, rinkaiPrioritySeat, rinkaiCabWindow
    case rinkaiBarrier, rinkaiStopPlate, rinkaiSill, rinkaiCabinetBase, rinkaiLetter, rinkaiMullion, rinkaiArchRed, rinkaiSoffitTrim
    case rinkaiPaidFloor, rinkaiPaidGuides, rinkaiPaidStuds, stationApron
    case u11Floor, u11Ceiling, u11Pink, u11Blue, u11Glass, u11Studs, u11Bench, u11Stone, u11CabGlass, u11Skylight, u11Enamel, u11Rib, u11Sash, u11Screen, u11ShadePane, u11Pavers, u11StreetGlass, u11BinInterior, u11BinLid, u11BenchCap, u11GateSteel, u11GateBlack, u11Soffit, u11Crate, u11StoreGlass, u11Locker, u11Pier, u11Underside, u11Cladding, u11Portal, u11Bridge, u11Road, u11Step, u11ExitGlass, u11Siding, u11Reflector, u11Gutter, u11Accessible, u11Travertine, u11RestroomFloor
    case tftPanel, tftPlaster, tftOfficeGlass, tftCanopyGlass, tftGranite, tftStone, tftEggcrate, tftPaleBlue, tftYellow, tftWaterThread, promenadeBrick, promenadeStone, promenadeGreen, yumePaver, yumePost, yumeRail
    case tftAcoustic, tftChecker, tftMaple, tftMapleFloor, tftCherry, tftMast, tftUplight, tftBlack, tftHallCarpet, tftFoyerCarpet
    case tftGreyCarpet, tftBlueCarpet, tftWovenCarpet, tftDesk, tftChair, tftCeiling, tftFrosted, tftTeal, tftMarble, tftPlaza, tftOfficeCarpet
}

enum SidePortal {
    static let line:Float = 34.15, center:Float = 15.9, half:Float = 1.29
    static func opening(eye:V3,center z:Float) -> Float {
        guard eye.y>World.deck-0.1 && eye.y<World.deck+3.8 else { return 0 }
        let t = max(0,min(1,(4-abs(eye.x-line))/2.45,(2.65-abs(eye.z-z))/1.3))
        return t*t*(3-2*t)
    }
}

// Four paired openings, with the central pier separating the two banks.
enum EntranceDoor {
    static let centers:[Float] = [-5.75,-2.6,2.6,5.75]
    static let line:Float = 32, halfWidth:Float = 1.51, leaf:Float = 1.435

    static func opening(eye:V3, center:Float) -> Float {
        guard eye.y>World.deck-0.1 && eye.y<World.deck+3.8 else { return 0 }
        // Hold the full sweep clear, including a player approaching from inside.
        let along = (5-abs(eye.x-line))/2.85
        let across = (2.7-abs(eye.z-center))/1.18
        let t = min(1,max(0,min(along,across)))
        return t*t*(3-2*t)
    }
}

struct Door {
    var center: Float
    var width: Float
    var height: Float
    var truck: Bool
    init(_ center: Float, _ width: Float, _ height: Float, truck: Bool = false) {
        self.center = center
        self.width = width
        self.height = height
        self.truck = truck
    }
}

struct Solid {
    var pts: [P2]
    var y0: Float
    var y1: Float
    var lo: P2
    var hi: P2
    var rampA = P2(0, 0)
    var rampB = P2(0, 0)
    var rampYA: Float = 0
    var rampYB: Float = 0
    var isRamp = false
    var circular = false
    var hollow = false
    var soffitDepth: Float = 1.1
    var conveyor: Float = 0
    var oneWay = false

    init(pts: [P2], y0: Float, y1: Float) {
        self.pts = pts
        self.y0 = y0
        self.y1 = y1
        lo = pts.reduce(pts[0]) { simd_min($0, $1) }
        hi = pts.reduce(pts[0]) { simd_max($0, $1) }
    }

    func top(at q: P2) -> Float {
        guard isRamp else { return y1 }
        let d = rampB - rampA
        let t = min(max(simd_dot(q - rampA, d) / simd_length_squared(d), 0), 1)
        return rampYA + (rampYB - rampYA) * t
    }

    func inBounds(_ q: P2, margin: Float) -> Bool {
        q.x + margin > lo.x && q.x - margin < hi.x && q.y + margin > lo.y && q.y - margin < hi.y
    }
}

struct PrismItem {
    var onRinkaiGrade = false
    var pts: [P2]
    var y0: Float
    var y1: Float
    var mat: Mat
}

struct AuditoriumBooth {
    var origin: V3
    let tangent: P2
}

struct AuditoriumSeat {
    var origin: V3
    let rear: P2
    let movable: Bool
    let startsBank: Bool
    let row: Int
    let number: Int
    static func address(row:Int,number:Int) -> String {
        String(UnicodeScalar(65+row)!)+String(number)
    }
}

struct Beam {
    var p0: V3
    var p1: V3
    var width: Float
    var height: Float
    var mat: Mat
}

// South 1F inland row, registered to the divider at 322 m. The
// column strips take half a stall each. Six runs have a wider return.
enum SouthYard {
    static let posts:[Float] = (0...19).map { 322+(Float($0)-10.5)*8.825 }
    static let returns:Set<Int> = [2,4,6,10,12,14]
    static let transition = posts[11]
    static let pitch:Float = 2.52
    static let lane:Float = -3.18

    static func stalls(_ i:Int) -> [Float] {
        let first = posts[i]+0.635+pitch/2
        return returns.contains(i) ? [first] : [first,first+pitch,first+2*pitch]
    }
}

enum SouthGarage {
    static let bounds = Poly.rect(-92,-5,397,429)
    static let lifts:[Float] = [-90.25,-87.05]
    static let connections = [1,4]
    static let planters:Float = 413.4
    static let moduleGap:ClosedRange<Float> = 422.5...423.9
    static let portalX:Float = -91.79, portalZ:Float = 404, leaf:Float = 1.25
    static func opening(eye:V3,level:Float) -> Float {
        guard eye.y>level-0.1 && eye.y<level+2.6 else { return 0 }
        let t = max(0,min(1,(3.6-abs(eye.x-portalX))/2.25,(2.55-abs(eye.z-portalZ))/1.2))
        return t*t*(3-2*t)
    }
    static let labels = ["1F","2F","3F","4F","5F","6F","7F","RF"]
    static let heights:[Float] = [0, World.deck] + (1...6).map { World.deck + Float($0)*((World.upper-World.deck)/3) }
    static func label(_ y:Float) -> String {
        let i = heights.indices.min { abs(heights[$0]-y) < abs(heights[$1]-y) }!
        return labels[i]
    }
}

final class Elevator {
    var center: P2
    let doorOffset: P2
    var reverseUpperDoor = false
    var door: P2 { center + doorOffset }
    func landingDoor(_ i:Int) -> P2 { reverseUpperDoor && i>0 ? center-doorOffset : door }
    var cabinYaw: Float { atan2(-doorOffset.y,doorOffset.x) }
    let stops: [Float]
    let car: Int
    let barriers: [Int]
    var y: Float
    var at = 0
    var moving = false
    var dwell: Float = 0
    var needsExit = false
    var through = false
    var dir = 1
    var shipTerminal = false
    var southHall:Int?
    var southArrival = false
    var westArrival = false
    var rinkai = false
    static let rinkaiDoorWidth:Float = 1.18
    static let yaguraGroundWidth:Float = 0.9
    var yagura = false
    var u11 = false
    var compactDoors: Bool { parkingCar || shipTerminal || southArrival || westArrival || rinkai || yagura || u11 || southHall != nil }
    var parkingCar = false
    var bankNumber: Int?
    var half: Float = 4.5

    init(center: P2, doorOffset: P2, stops: [Float], car: Int, barriers: [Int]) {
        self.center = center
        self.doorOffset = doorOffset
        self.stops = stops
        self.car = car
        self.barriers = barriers
        y = stops[0]
    }

    func containsRider(_ player:Player) -> Bool {
        let delta = P2(player.pos.x,player.pos.z)-center
        let forward = simd_normalize(doorOffset)
        return !player.flying && abs(simd_dot(delta,forward))<half*0.8 &&
            abs(simd_dot(delta,P2(-forward.y,forward.x)))<half*0.8
            && abs(player.pos.y-y)<0.6
    }

    func barrierOpen(_ index: Int) -> Bool { !moving && at == index }
}

struct BridgePier {
    let center: P2
    let half: Float
    let top: Float
    let lintel: Float = 2.62
    var segments: [(Float,Float)] { [(-half,-3.16),(-1.74,1.74),(3.16,half)] }
    func radius(_ h:Float) -> Float { 0.46+0.26*h/top }
    func spread(_ h:Float) -> Float { 0.62*h/lintel }
}

// Three smaller triangles in the corners of the approach. The fourth
// corner is occupied by the entrance to Reception Hall.
struct PlazaSkylight {
    let corner: P2
    let direction: P2
    static let all = [
        PlazaSkylight(corner:P2(-36.5,-107.25),direction:P2(1,1)),
        PlazaSkylight(corner:P2(37.7,-107.25),direction:P2(-1,1)),
        PlazaSkylight(corner:P2(-36.5,-33.15),direction:P2(1,-1))
    ]
    static let bays = 5
    static let pitch:Float = 1.17
    func plan(_ i:Int,_ j:Int)->P2 {
        corner + direction*P2(Float(i),Float(j))*Self.pitch
    }
    var cut:[Float] {
        let end = plan(Self.bays,Self.bays)
        return [min(corner.x,end.x),max(corner.x,end.x),min(corner.y,end.y),max(corner.y,end.y)]
    }
    func vertex(_ i:Int,_ j:Int)->V3 {
        let p = plan(i,j)
        let h = World.deck+0.94+Float(Self.bays-i-j)*0.16
        return V3(p.x,h,p.y)
    }
}

struct Frustum {
    var cx: Float, cz: Float, y0: Float, half0: Float, y1: Float, half1: Float
    var mat: Mat
    var outerOnly = false
}

// Five independent roof fields over West 3 and 4. Heights above site grade.
// The edge diamonds and their upstands are traced from the GSI aerial view.
struct WestBay {
    let x: Float, z: Float
    static let half: Float = 22
    static let eave = World.upper + 14.8
    static let lip = eave + 1.15
    static let peak = World.upper + 18.3
    static let outerHalf:Float = 21.45
    // Exterior profile estimated from the apparent rise above the atrium
    // and the 44 m pitch. The sheet lining below stays at 18 m clear.
    func skin(_ a:Float,_ b:Float)->V3 {
        let r = Self.outerHalf/2
        let rise = 1.55*(1-max(abs(a),abs(b)))
        return point((a-b)*r,(a+b)*r,World.upper+21.35+rise-0.5*(a*a+b*b))
    }
    static let centres = [WestBay(x: 74.3, z: 85.3), WestBay(x: 74.3, z: 129.3),
                          WestBay(x: 74.3, z: 173.3), WestBay(x: 30.3, z: 173.3), WestBay(x: -13.7, z: 173.3)]
    func point(_ dx: Float, _ dz: Float, _ height: Float) -> V3 { V3(x + dx, height, z + dz) }
}

// South 3 and 4 each have a diamond of sloping PV arrays surrounded by
// triangular corner fields. Mesh and truss generators share this section.
struct SouthBay {
    let cz: Float
    var dividerDirection: Float = 1
    let cx: Float = -49.5
    // Twelve intervals between successive roof centres on the A1 plans.
    static let pitch: Float = 6
    static let radius = 6 * pitch
    let half = SouthBay.radius
    let eave = World.upper + 14.8
    let lip = World.upper + 15.8
    let peak = World.upper + 18.35
    func point(_ x: Float, _ z: Float, _ y: Float) -> V3 { V3(cx + x, y, cz + z) }
    func chordHeight(_ x: Float, _ z: Float) -> Float {
        let f = 1 - (abs(x) + abs(z)) / half
        // Keep every diagonal below the step at the edge of the raised diamond.
        return eave - 0.64 + max(0, (peak - lip) * f)
    }
}

// Sections A–A, B–B and C–C. The marked heights are clearances below
// services. The steel deck and weather skin sit above those levels.
enum AnnexSection: CaseIterable {
    case seven, eight, link

    var wallTop: Float { self == .seven ? 13 : 12 }
    var stations: [P2] {
        switch self {
        case .seven:
            return [P2(573,11.65),P2(585,12),P2(597,12.4),P2(609,12.7),P2(625,13.2),
                    P2(633,13.4),P2(641,13.2),P2(657,12.7),P2(669,12.4),P2(681,12),P2(693,11.65)]
        case .eight:
            return [P2(533,10.35),P2(548,10.5),P2(556,11.1),P2(584,12),P2(595,12.4),P2(621,13.15)]
        case .link:
            return [P2(565,11.52),P2(583.5,12.03),P2(604,12.48),P2(609,12.795),P2(635,13.6)]
        }
    }
    func clearance(_ x: Float) -> Float {
        let points = stations
        for (p,q) in zip(points,points.dropFirst()) where x <= q.x {
            return p.y + (q.y-p.y)*(x-p.x)/(q.x-p.x)
        }
        return points.last!.y
    }
    func deck(_ x: Float) -> Float {
        switch self {
        case .seven: return 15.24 - abs(x-633)*0.03
        case .eight, .link: return 14.45 + (x-603)*0.03
        }
    }
}

// Metres from the East 7 / Link junction. u points across the service
// road towards the quay, v follows the long diagonal wall towards East 8.
enum EastLot {
    static let origin = P2(634.65575,-15.5)
    static let out = simd_normalize(P2(1,0.6165))
    static let along = P2(-out.y,out.x)
    static func point(_ u:Float,_ v:Float) -> P2 { origin + out*u + along*v }
    static func local(_ p:P2) -> P2 { P2(simd_dot(p-origin,out),simd_dot(p-origin,along)) }
    static func strip(_ u:Float,_ v:Float,_ w:Float,_ h:Float) -> [P2] {
        [point(u,v),point(u+w,v),point(u+w,v+h),point(u,v+h)]
    }
    static func shore(_ v:Float) -> Float { 149.4 - max(0,v-34)*0.59 }
    static let name = "East Outdoor Parking"
}

struct ParkedVehicle {
    let center: P2
    let forward: P2
    let floor: Float
    let seed: Int

    func point(_ x:Float, _ z:Float) -> P2 {
        center + forward*x + P2(-forward.y,forward.x)*z
    }

    func footprint(_ x:Float,_ z:Float,_ length:Float,_ width:Float) -> [P2] {
        [point(x,z),point(x+length,z),point(x+length,z+width),point(x,z+width)]
    }
}

struct ParkingBay {
    let u:Float, v:Float
    let facing:Float
    let car:Int?
    var center:P2 { EastLot.point(u,v) }
}

struct EastDoorPair {
    static let half:Float = 1.08
    static let head:Float = 2.32
    let center:P2
    let inward:Float
    var yaw:Float { inward*Float.pi/2 }

    func angle(at eye:V3) -> Float {
        // Include the full outward sweep before a visitor reaches either leaf.
        let dx = (eye.x-center.x)*inward
        let dz = max(0,abs(eye.z-center.y)-Self.half)
        let distance = simd_length(V3(max(0,max(dx,-dx-Self.half)),dz,max(0,eye.y-Self.head)))
        let t = min(1,max(0,(4-distance)/2.6))
        return t*t*(3-2*t)*Float.pi/2
    }
}

struct FreightGate {
    enum Opening {
        case eastA, eastB, eastEnd, annex
        var height: Float {
            switch self {
            case .eastA: return 4.9
            case .eastB: return 5.8
            case .eastEnd: return 8
            case .annex: return 5.9
            }
        }
        var clearWidth: Float {
            switch self {
            case .eastEnd: return 9.2
            case .annex: return 7.4
            case .eastA, .eastB: return 7.2
            }
        }
        var width: Float { self == .eastEnd ? 10 : (self == .annex ? 8 : clearWidth) }
    }
    var opening: Opening = .annex
    let name: String
    let center: P2
    let inward: P2
    var tangent: P2 { P2(inward.y,-inward.x) }
    var yaw: Float { atan2(inward.x,inward.y) }
    func point(_ x: Float,_ depth: Float) -> P2 { center + tangent*x + inward*depth }

    // The virtual shutter follows distance from the opening, so even a
    // running visitor or a teleport cannot outrun a timed animation.
    func lift(at eye: V3) -> Float {
        let delta = P2(eye.x,eye.z)-center
        let side = max(0,abs(simd_dot(delta,tangent))-opening.clearWidth/2)
        let distance = simd_length(V3(side,simd_dot(delta,inward),max(0,eye.y-opening.height)))
        let t = max(0,min(1,(16-distance)/12))
        // Approaching a pedestrian door should leave its neighbour down.
        let across = opening == .eastEnd ? max(0,min(1,(2.0-side)/1.5)) : 1
        return opening.height*t*t*(3-2*t)*across*across*(3-2*across)
    }
}

struct AnnexRoof {
    let section: AnnexSection
    let outline: [P2]
    // Split the two pitched faces exactly at grid D.
    var faces: [[P2]] {
        guard section == .seven else { return [outline] }
        return [Float(-1),1].map { side in
            var face: [P2] = []
            for i in outline.indices {
                let a = outline[i], b = outline[(i+1)%outline.count]
                if (a.x-633)*side >= 0 { face.append(a) }
                if (a.x-633)*(b.x-633)<0 {
                    face.append(a+(b-a)*((633-a.x)/(b.x-a.x)))
                }
            }
            return face
        }
    }
}

// Registered in metres. The shoulder and coping elevations are dimensioned
// in section. The face above the shoulder stops below the coping recess.
struct EastBank {
    let a:Float, b:Float, wall:Float, facing:Float, loading:Bool
    var projection:Float { loading ? 3.1 : 3.185 }
    func point(_ x:Float,_ h:Float) -> V3 {
        let d = 0.74+projection*(h-8)/3.77
        return V3(x,h,wall+facing*d)
    }
    var normal:V3 { simd_normalize(V3(0,-projection,3.77*facing)) }
    // Six close pairs above twelve equally spaced discharge nozzles.
    func outlet(_ i:Int, upper:Bool) -> V3 {
        let pitch = (b-a)/12
        let base = upper ? Float(2*(i/2)+1) : Float(i)+0.5
        let dx:Float = upper ? (i.isMultiple(of:2) ? -0.54 : 0.54) : 0
        return point(a+base*pitch+dx,upper ? 10.63 : 9.03)
    }
}

struct EastRoof {
    // The two raised diamonds have vertical fascias. In section the lower
    // diamond follows the 1:10 fall of the underlying roof to the edge.
    static let eave:Float = 22.45
    static let rise:Float = 2.3
    static let lift:Float = 3.35
    static let shoulder:Float = 31.16
    // PLATEAU Koto 2023, tile 53393653. Subtract each building's
    // GroundSurface elevation from the upper diamond and apex vertices.
    // Keep the hall axes from the venue plans, independent of city offsets.
    let hall: Int
    private static let crowns: [(cap:Float, peak:Float, radius:Float)] = [
        (32.74,36.18,23.05), (32.85,36.29,23.04), (32.94,36.38,23.09),
        (32.70,35.23,22.95), (32.90,35.43,23.06), (33.59,36.13,23.11)
    ]
    var cap: Float { Self.crowns[hall-1].cap }
    var peak: Float { Self.crowns[hall-1].peak }
    var capRadius: Float { Self.crowns[hall-1].radius }

    static func lowerSheet(_ radius:Float) -> Float {
        eave + rise * (45-radius)/22.5
    }

    var x0: Float, x1: Float, z0: Float, z1: Float
}

// Entrance gable and the change of grid at the start of the main hall.
// Profiles run from plaza to hall. The first two are on the tower axis.
struct EntranceRoof {
    let x, left, right, peak:Float
    static let frames = [
        EntranceRoof(x:32,left:-13,right:13,peak:17.9),
        EntranceRoof(x:41.5,left:-13,right:13,peak:17.9),
        EntranceRoof(x:48,left:-13,right:7.5,peak:19.3),
        EntranceRoof(x:50,left:-15.8,right:7.5,peak:20)
    ]
    func point(_ side:Float,_ fraction:Float) -> V3 {
        let end = side<0 ? left : right
        return V3(x,14+(peak-14)*fraction,end+((left+right)/2-end)*fraction)
    }
}

struct Gable {
    var x0: Float, x1: Float, z0: Float, z1: Float, eave: Float, ridge: Float
    var alongX: Bool
    var mat: Mat
    var shadePanels: Int = 0
    var openStart = false
}

struct Ribbon {
    var line: [P2]
    var width: Float
    var y: Float
    var thickness: Float
    var mat: Mat
}

enum Zone { case tower, west, south, east, outdoor }

struct Area {
    var name: String
    var jp: String
    var level: Int
    var pts: [P2]
    var zone: Zone

    // Keep existing layer indices stable for the tower and West Halls.
    static let mezzanine = 6
    static let fifth = 7
    static let floorNames = ["1F", "2F", "4F", "6F", "7F", "8F", "3F", "5F"]
    var floorOverride: String?
    var underground = false
    var floorLabel: String { floorOverride ?? Area.floorNames[level] }
    var center: P2 {
        let lo = pts.reduce(pts[0]) { simd_min($0, $1) }, hi = pts.reduce(pts[0]) { simd_max($0, $1) }
        return (lo + hi) / 2
    }
    var span: P2 {
        let lo = pts.reduce(pts[0]) { simd_min($0, $1) }, hi = pts.reduce(pts[0]) { simd_max($0, $1) }
        return hi - lo
    }
}

struct Sign {
    var pitch: Float = 0
    var text: String
    var pos: V3
    var yaw: Float
    var width: Float
    var height: Float? = nil
}

struct Teleport {
    var name: String
    var pos: V3
    var yaw: Float
    var pitch: Float = 0
    var fly = false
    var fieldOfView: CGFloat = 60
}

struct EastPartition {
    static let height:Float = 12.44
    static let thickness:Float = 0.20
    static let endReturn:Float = 1.46
    let first:Int
    let x:Float
    let mid:Float
    let halfSpan:Float
    var name:String { "East \(first)–\(first+1)" }
    var halfClear:Float { halfSpan-Self.endReturn }
    func occupied(_ q:P2, y:Float) -> Bool {
        y < Self.height && y+Player.height>0 &&
        abs(q.x-x)<Self.thickness/2+Player.radius &&
        abs(q.y-mid)<halfClear+Player.radius
    }
}

enum WestPassage {
    static let entries:[Float] = [31,-14.7]
    static let entryHalf:Float = 4.08
    static let entryZ:Float = 143.78
    // Rear lateral openings through the 1F service strips, z 125.3 to 132.6.
    // Estimate a 0.65 m setback from each hall face from photo 40.
    static let returns:[Float] = [48.25,-31.65]
    static let returnZ:Float = 128.95
    static let returnHalf:Float = 3.65
    static let returnHead:Float = 4.35
    static let wide:[Float] = [153,162,175.7,184.5]
    static let walls:[Float] = [5,11.6]
    static let halfWidth:Float = 2.7
    static let head:Float = 3.12
    static let halfDepth:Float = 0.09

    static func occupied(_ q:P2, y:Float) -> Bool {
        guard y+Player.height>0 else { return false }
        if y < returnHead && abs(q.y-returnZ)<returnHalf+Player.radius &&
            returns.contains(where:{ abs(q.x-$0)<halfDepth+Player.radius }) { return true }
        guard y < head else { return false }
        if abs(q.y-entryZ)<halfDepth+Player.radius &&
            entries.contains(where:{ abs(q.x-$0)<entryHalf+Player.radius }) { return true }
        return walls.contains { abs(q.x-$0)<halfDepth+Player.radius } &&
               wide.contains { abs(q.y-$0)<halfWidth+Player.radius }
    }
}

// South A+B. The five-metre return on A's rear edge adds four
// square metres. Keep the room areas fixed when changing its dimensions.
enum SouthSuite {
    static let left:Float = -45.67, front:Float = 245.93, rear:Float = 230.93
    static let split:Float = left+220/15
    static let right:Float = split+(170-5*0.8)/15
    static let corner = right-5, recess = rear-0.8
    static let ceiling = World.deck+4.05
    static let halfThickness:Float = 0.056
    static let nodeName = "South A+B partition"

    static func occupied(_ q:P2, y:Float) -> Bool {
        y < ceiling && y+Player.height > World.deck &&
        abs(q.x-split) < halfThickness+Player.radius &&
        q.y > rear-Player.radius && q.y < front+Player.radius
    }
}

final class World {
    private(set) var southSuiteDivided = false

    @discardableResult
    func divideSouthSuite(_ divided:Bool, player:V3) -> Bool {
        if divided && SouthSuite.occupied(P2(player.x,player.z),y:player.y) { return false }
        southSuiteDivided = divided
        return true
    }

    var eastPartitions:[EastPartition] = []
    private(set) var closedEast:Set<Int> = []

    @discardableResult
    func setPartition(_ index:Int,closed:Bool,player:V3) -> Bool {
        guard eastPartitions.indices.contains(index) else { return false }
        if closed {
            guard !eastPartitions[index].occupied(P2(player.x,player.z),y:player.y) else { return false }
            closedEast.insert(index)
        } else {
            closedEast.remove(index)
        }
        return true
    }

    private var carHeights:[(Float,Float)] = []
    var lotsEmptied:Bool { !carHeights.isEmpty }

    @discardableResult
    func emptyLots(_ empty:Bool,player:V3) -> Bool {
        guard empty != lotsEmptied else { return true }
        if empty {
            carHeights = parkedCars.map { (solids[$0].y0,solids[$0].y1) }
            for i in parkedCars { solids[i].y0 = -60; solids[i].y1 = -59 }
        } else {
            let q = P2(player.x,player.z)
            for (i,h) in zip(parkedCars,carHeights) where player.y < h.1 && player.y+Player.height > h.0 {
                guard !solids[i].inBounds(q,margin:Player.radius) else { return false }
            }
            for (i,h) in zip(parkedCars,carHeights) { (solids[i].y0,solids[i].y1) = h }
            carHeights = []
        }
        return true
    }

    private(set) var westShuttersClosed = false

    @discardableResult
    func setWestShutters(closed:Bool, player:V3) -> Bool {
        if closed && WestPassage.occupied(P2(player.x,player.z),y:player.y) { return false }
        westShuttersClosed = closed
        return true
    }

    var terminalBuses: [P2] = []
    static let deck: Float = 5.6
    static let upper: Float = 15
    static let southLanding = (deck+upper)/2
    static let southFifth: Float = upper+5.2
    static let westFifth: Float = 21.6

    var prisms: [PrismItem] = []
    var cityExteriors: [CityExterior] = []
    var receptionChairs: [P2] = []
    var auditoriumBooths: [AuditoriumBooth] = []
    var auditoriumSeats: [AuditoriumSeat] = []
    var beams: [Beam] = []
    var elevators: [Elevator] = []
    var frusta: [Frustum] = []
    var plazaGlass: [(V3,V3,V3)] = []
    var plazaScreens: [(V3,V3,V3,V3)] = []
    var gables: [Gable] = []
    var westStairPanels: [(V3,V3,V3,V3)] = []
    var atriumJoints:[V3] = []
    var westTubeEnds:[V3] = []
    var westGalleryNodes:[V3] = []
    var airOutlets: [(center: V3, facing: P2, radius: Float)] = []
    var southFanCenters: [V3] = []
    var southBays: [SouthBay] = []
    var southDrainCaps: [V3] = []
    var westBays: [WestBay] = []
    var garageCars: [ParkedVehicle] = []
    var parkingBays: [ParkingBay] = []
    var parkedCars: [Int] = []
    var eastDoorPairs:[EastDoorPair] = []
    var freightGates: [FreightGate] = []
    var annexRoofs: [AnnexRoof] = []
    var eastBanks:[EastBank] = []
    var eastRoofs: [EastRoof] = []
    // Already registered in world metres like the bridge planter instances.
    var shelfInserts: [(center:V3, variant:Int, yaw:Float)] = []
    var yardEnds: [(x:Float, z:Float, side:Float, normal:Float)] = []
    var ribbons: [Ribbon] = []
    var solids: [Solid] = []
    // Index only the fixed plan bounds. Heights (including elevators)
    // are read from the live solids, and indices retain construction order.
    private var collisionGrid: [SIMD2<Int>:[Int]] = [:]
    private var indexedCount = -1
    func collisionCell(_ q:P2) -> SIMD2<Int> {
        SIMD2(Int((q.x/8).rounded(.down)),Int((q.y/8).rounded(.down)))
    }
    private func makeCollisionGrid() -> [SIMD2<Int>:[Int]] {
        var grid: [SIMD2<Int>:[Int]] = [:]
        let pad = P2(repeating:Player.radius+0.01)
        for (i,s) in solids.enumerated() {
            let a = collisionCell(s.lo-pad), b = collisionCell(s.hi+pad)
            for x in a.x...b.x {
                for z in a.y...b.y { grid[SIMD2(x,z),default:[]].append(i) }
            }
        }
        return grid
    }
    func candidates(at q:P2) -> [Int] {
        if indexedCount != solids.count { return Array(solids.indices) }
        return collisionGrid[collisionCell(q)] ?? []
    }
    var railedDecks: [(pts: [P2], y: Float)] = []
    var areas: [Area] = []
    var namedRamps: [(surface: Solid, area: Area)] = []
    var signs: [Sign] = []
    var teleports: [Teleport] = []
    var galleryScreens: [(P2,P2,P2)] = []
    var u11Wheels: [V3] = []
    var u11CabFaces: [(V3,V3,V3,V3,Mat)] = []
    var bridgeFaces: [(V3,V3,V3,V3,Mat)] = []
    var eventSkylights: [(V3,V3,V3)] = []
    var westApproachPanels: [(V3,V3,V3,Mat)] = []
    var northPanels: [(V3,V3,V3,Mat)] = []
    var terraceRoof: [(V3,V3,V3,V3)] = []
    var bridgePiers: [BridgePier] = []
    var bridgePlanters: [V3] = []
    var rooftopPlants: [V3] = []
    var towerFaces: [(V3,V3,V3,V3,Mat)] = []
    var crownSheets: [(V3,V3,V3)] = []
    var stationVault: [(V3,V3,V3,V3)] = []
    var southRooflight: [(V3,V3,V3)] = []
    var roofLantern: [(V3,V3,V3)] = []
    var roofFolds: [(V3,V3,V3)] = []
    var westGalleryGlass: [(V3,V3,V3,V3)] = []
    var westGallerySheets: [(V3,V3,V3,V3)] = []
    var westGalleryLights: [(V3,V3,V3,V3)] = []
    var westEaveGlass: [(V3,V3,V3,V3)] = []
    var westEaveCaps: [(V3,V3,V3,V3)] = []
    var westEaveEnds: [(V3,V3,V3)] = []
    var rooftopPanes: [(V3,V3,V3,V3)] = []
    var terracePlants: [V3] = []
    var gardenTrees: [P2] = []
    var parkTrees: [(base:V3,scale:Float,round:Bool)] = []
    var palms: [V3] = []
    var terminalCrowns: [V3] = []
    var hedges: [(P2,P2,Float)] = []
    // Prism ranges grouped by contiguous surfaces for reflected silhouettes.
    var reflectedFrontage: [Range<Int>] = []
    var plazaFurniture: [Range<Int>] = []
    var plazaTrees: [V3] = []
    var evergreens: [(base:V3,spread:Float,height:Float)] = []
    var trees: [P2] = []
    // Reserve removed planting slots so later trees retain their scale and rotation.
    var treeSeedOffset: (from: Int, count: Int)?

    init(contextData: Data?) {
        buildLayout()
        if let contextData { loadContext(contextData) }
        buildRailings()
        addGalleriaPlanters()
        addGalleriaFasciaCaps()
        addEastRefinements()
        collisionGrid = makeCollisionGrid()
        indexedCount = solids.count
    }


    static func level(forHeight y: Float) -> Int {
        if y < 4 { return 0 }
        if y < 11 { return 1 }
        if y < 31 { return 2 }
        if y < 41 { return 3 }
        return y < 49 ? 4 : 5
    }

    func prism(_ pts: [P2], _ y0: Float, _ y1: Float, _ mat: Mat, solid: Bool = true, rail: Bool = false) {
        let p = Poly.normalized(pts)
        guard p.count >= 3 else { return }
        prisms.append(PrismItem(pts: p, y0: y0, y1: y1, mat: mat))
        if solid { solids.append(Solid(pts: p, y0: y0, y1: y1)) }
        if rail { railedDecks.append((p, y1)) }
    }

    func box(_ x0: Float, _ x1: Float, _ y0: Float, _ y1: Float, _ z0: Float, _ z1: Float,
             _ mat: Mat, solid: Bool = true) {
        prism(Poly.rect(x0, x1, z0, z1), y0, y1, mat, solid: solid)
    }

    func floor(_ pts: [P2], y: Float, _ mat: Mat, thickness: Float = 0.8, rail: Bool = true) {
        prism(pts, y - thickness, y, mat, rail: rail)
    }

    func overlay(_ pts: [P2], _ mat: Mat, y: Float = 0, t: Float = 0.06) {
        prism(pts, y, y + t, mat, solid: false)
    }

    @discardableResult
    func rampSolid(_ a: P2, _ b: P2, width: Float, y0: Float, y1: Float, hollow: Bool, conveyor: Float, soffit: Float = 1.1) -> Solid {
        let d = simd_normalize(b - a)
        let n = P2(-d.y, d.x) * (width / 2)
        var s = Solid(pts: Poly.normalized([a + n, b + n, b - n, a - n]), y0: min(y0, y1), y1: max(y0, y1))
        s.isRamp = true
        s.rampA = a
        s.rampB = b
        s.rampYA = y0
        s.rampYB = y1
        s.hollow = hollow
        s.soffitDepth = soffit
        s.conveyor = conveyor
        solids.append(s)
        return s
    }

    private func strip(_ a: P2, _ d: P2, _ s0: Float, _ s1: Float, _ off0: Float, _ off1: Float) -> [P2] {
        let n = P2(-d.y, d.x)
        return [a + d * s0 + n * off0, a + d * s1 + n * off0, a + d * s1 + n * off1, a + d * s0 + n * off1]
    }

    func ramp(from a: P2, to b: P2, width: Float, y0: Float, y1: Float, mat: Mat = .concrete) {
        rampSolid(a, b, width: width, y0: y0, y1: y1, hollow: true, conveyor: 0)
        beams.append(Beam(p0: V3(a.x, y0 - 0.15, a.y), p1: V3(b.x, y1 - 0.15, b.y), width: width, height: 0.3, mat: mat))
    }

    func stairs(from a: P2, to b: P2, width: Float, y0: Float, y1: Float, hollow: Bool = false, soffit: Float = 1.1, nosingDepth: Float = 0.028, finish: Mat = .stair, standardRails: Bool = true) {
        rampSolid(a, b, width: width, y0: y0, y1: y1, hollow: hollow, conveyor: 0, soffit: soffit)
        let run = simd_distance(a, b)
        let d = (b - a) / run
        let n = P2(-d.y, d.x)
        let count = max(1, Int((abs(y1 - y0) / 0.16).rounded()))
        // Build uphill even when the plan traces the flight downhill.
        // Centre each full riser on the corresponding half-rise of the
        // walking ramp. Both ends then meet the landing at its true level.
        let low = y0 < y1 ? a : b
        let uphill = y0 < y1 ? d : -d
        let tread = run / Float(count)
        let base = min(y0, y1), rise = abs(y1-y0)/Float(count)
        let returnDepth = min(nosingDepth, rise*0.25)
        let grip = min(Float(0.048),tread*0.4)
        func band(_ start:Float,_ end:Float) -> [P2] {
            strip(low,uphill,start,end,-width/2,width/2)
        }
        // Bridge the half tread at the foot, including over open wells.
        prism(band(0,tread/2),base-(hollow ? 0.3 : 0.04),base,finish,solid:false)
        for i in 0..<count {
            let front = tread*(Float(i)+0.5)
            let back = min(run,front+tread)
            let top = base+rise*Float(i+1)
            prism(band(front,back),hollow ? top-0.3 : base,top,finish,solid:false)
            prism(band(front-0.004,front+grip),top-returnDepth,top+0.004,finish == .yaguraStep ? .yaguraGrip : (finish == .u11Step ? .u11GateBlack : .dark),solid:false)
        }
        guard standardRails else { return }
        let lanes = max(1, Int((width / 7.5).rounded(.up)))
        for k in 0...lanes {
            let off = -width / 2 + 0.12 + (width - 0.24) * Float(k) / Float(lanes)
            let p = a + n * off, q = b + n * off
            beams.append(Beam(p0: V3(p.x, y0 + 0.95, p.y), p1: V3(q.x, y1 + 0.95, q.y), width: 0.07, height: 0.07,
                              mat: .rail))
            let posts = max(1, Int(run / 2.4))
            for j in 0...posts {
                let t = Float(j) / Float(posts)
                let c = p + (q - p) * t
                let y = y0 + (y1 - y0) * t
                box(c.x - 0.03, c.x + 0.03, y - 0.1, y + 0.95, c.y - 0.03, c.y + 0.03, .rail, solid: false)
            }
        }
    }

    static let beltSpeed:Float = 0.75

    func escalator(from a: P2, to b: P2, y0: Float, y1: Float, lanes: Int = 2, openFrame: Bool = false, soffit: Float = 1.1) {
        let laneWidth: Float = 1.05, gap: Float = 0.28
        let width = laneWidth * Float(lanes) + gap * Float(lanes + 1)
        rampSolid(a, b, width: width, y0: y0, y1: y1, hollow: true, conveyor: World.beltSpeed, soffit: soffit)
        solids[solids.count - 1].oneWay = lanes == 1
        let run = simd_distance(a, b)
        let d = (b - a) / run
        let n = P2(-d.y, d.x)
        func v(_ p: P2, _ y: Float) -> V3 { V3(p.x, y, p.y) }
        // A separate open truss carries the long West flight below its pan.
        let depth:Float = openFrame ? 0.43 : 1.05
        beams.append(Beam(p0: v(a, y0 - depth), p1: v(b, y1 - depth), width: width, height: depth-0.1, mat: .truss))

        for lane in 0..<lanes {
            let off = -width / 2 + gap + Float(lane) * (laneWidth + gap)
            for (origin, y, dir) in [(a, y0, Float(-1)), (b, y1, Float(1))] {
                prism(strip(origin, d, min(0, dir * 1.3), max(0, dir * 1.3), off, off + laneWidth), y, y + 0.03,
                      .steel, solid: false)
            }
        }
        for k in 0...lanes {
            let off = -width / 2 + gap / 2 + Float(k) * (laneWidth + gap)
            let p = a + n * off, q = b + n * off
            let ends: [(P2, Float, P2, Float)] = [(p - d * 1.3, y0, p, y0), (p, y0, q, y1), (q, y1, q + d * 1.3, y1)]
            for (s, sy, e, ey) in ends {
                beams.append(Beam(p0: v(s, sy), p1: v(e, ey), width: gap - 0.04, height: 0.16, mat: .steel))
            }
        }
    }

    func conveyorVelocity(at q: P2, y: Float) -> P2? {
        for i in candidates(at:q) {
            let s = solids[i]
            guard s.conveyor > 0 && s.inBounds(q, margin: 0) && Poly.contains(s.pts, q) else { continue }
            guard abs(s.top(at: q) - y) < 0.2 else { continue }
            let d = simd_normalize(s.rampB - s.rampA)
            let lateral = simd_dot(q - s.rampA, P2(-d.y, d.x))
            return d * (s.oneWay || lateral < 0 ? s.conveyor : -s.conveyor)
        }
        return nil
    }

    func snapshot() -> [Int] {
        [prisms.count, beams.count, frusta.count, gables.count, solids.count, railedDecks.count, areas.count, signs.count,
         elevators.count, eastRoofs.count, ribbons.count, trees.count, auditoriumSeats.count, crownSheets.count, auditoriumBooths.count,towerFaces.count]
    }

    func translate(since m: [Int], by t: P2) {
        let v = V3(t.x, 0, t.y)
        for i in m[15]..<towerFaces.count {
            let (a,b,c,d,mat) = towerFaces[i]
            towerFaces[i] = (a+v,b+v,c+v,d+v,mat)
        }
        for i in m[14]..<auditoriumBooths.count { auditoriumBooths[i].origin += v }
        for i in m[13]..<crownSheets.count {
            let (a,b,c) = crownSheets[i]
            crownSheets[i] = (a+v,b+v,c+v)
        }
        for i in m[12]..<auditoriumSeats.count { auditoriumSeats[i].origin += v }
        for i in m[0]..<prisms.count { prisms[i].pts = prisms[i].pts.map { $0 + t } }
        for i in m[1]..<beams.count {
            beams[i].p0 += v
            beams[i].p1 += v
        }
        for i in m[2]..<frusta.count {
            frusta[i].cx += t.x
            frusta[i].cz += t.y
        }
        for i in m[3]..<gables.count {
            gables[i].x0 += t.x
            gables[i].x1 += t.x
            gables[i].z0 += t.y
            gables[i].z1 += t.y
        }
        for i in m[4]..<solids.count {
            solids[i].pts = solids[i].pts.map { $0 + t }
            solids[i].lo += t
            solids[i].hi += t
            solids[i].rampA += t
            solids[i].rampB += t
        }
        for i in m[5]..<railedDecks.count { railedDecks[i].pts = railedDecks[i].pts.map { $0 + t } }
        for i in m[6]..<areas.count { areas[i].pts = areas[i].pts.map { $0 + t } }
        for i in m[7]..<signs.count { signs[i].pos += v }
        for i in m[9]..<eastRoofs.count {
            eastRoofs[i].x0 += t.x
            eastRoofs[i].x1 += t.x
            eastRoofs[i].z0 += t.y
            eastRoofs[i].z1 += t.y
        }
        for i in m[10]..<ribbons.count { ribbons[i].line = ribbons[i].line.map { $0 + t } }
        for i in m[11]..<trees.count { trees[i] += t }
        for e in elevators[m[8]...] {
            e.center += t
        }
    }

    func scaleX(since m: [Int], about c: Float, by k: Float) {
        func f(_ x: Float) -> Float { c + (x - c) * k }
        func g(_ p: P2) -> P2 { P2(f(p.x), p.y) }
        for i in m[0]..<prisms.count { prisms[i].pts = prisms[i].pts.map(g) }
        for i in m[1]..<beams.count {
            beams[i].p0.x = f(beams[i].p0.x)
            beams[i].p1.x = f(beams[i].p1.x)
        }
        for i in m[2]..<frusta.count { frusta[i].cx = f(frusta[i].cx) }
        for i in m[3]..<gables.count {
            gables[i].x0 = f(gables[i].x0)
            gables[i].x1 = f(gables[i].x1)
        }
        for i in m[4]..<solids.count {
            solids[i].pts = solids[i].pts.map(g)
            solids[i].lo = g(solids[i].lo)
            solids[i].hi = g(solids[i].hi)
            solids[i].rampA = g(solids[i].rampA)
            solids[i].rampB = g(solids[i].rampB)
        }
        for i in m[5]..<railedDecks.count { railedDecks[i].pts = railedDecks[i].pts.map(g) }
        for i in m[6]..<areas.count { areas[i].pts = areas[i].pts.map(g) }
        for i in m[7]..<signs.count { signs[i].pos.x = f(signs[i].pos.x) }
        for i in m[9]..<eastRoofs.count {
            eastRoofs[i].x0 = f(eastRoofs[i].x0)
            eastRoofs[i].x1 = f(eastRoofs[i].x1)
        }
        for i in m[10]..<ribbons.count { ribbons[i].line = ribbons[i].line.map(g) }
        for i in m[11]..<trees.count { trees[i] = g(trees[i]) }
        for e in elevators[m[8]...] {
            e.center = g(e.center)
        }
    }

    func addElevator(center: P2, doorX: Float, stops: [Float], half: Float = 4.5) {
        addElevator(center:center,door:P2(doorX,center.y),stops:stops,half:half)
    }

    func addElevator(center: P2, door: P2, stops: [Float], half: Float, reverseUpperDoor:Bool = false, barrierWidth:Float? = nil) {
        let offset = door-center
        let forward = simd_normalize(offset)
        let lateral = P2(-forward.y,forward.x)
        func rectangle(_ c:P2,_ depth:Float,_ width:Float) -> [P2] {
            let a = forward*depth, b = lateral*width
            return Poly.normalized([c-a-b,c+a-b,c+a+b,c-a+b])
        }
        solids.append(Solid(pts:rectangle(center,half,half),y0:stops[0]-0.25,y1:stops[0]+0.02))
        let car = solids.count-1
        var barriers: [Int] = []
        for i in stops.indices {
            let landing = reverseUpperDoor && i>0 ? center-offset : door
            solids.append(Solid(pts:rectangle(landing,0.12,barrierWidth.map { $0/2 } ?? min(1.7,half)),y0:-60,y1:-59))
            barriers.append(solids.count-1)
        }
        let e = Elevator(center:center,doorOffset:offset,stops:stops,car:car,barriers:barriers)
        e.reverseUpperDoor = reverseUpperDoor
        e.half = half
        elevators.append(e)
        syncElevator(e)
    }

    private func syncElevator(_ e: Elevator) {
        solids[e.car].y0 = e.y - 0.25
        solids[e.car].y1 = e.y + 0.02
        for (i, index) in e.barriers.enumerated() {
            let open = e.barrierOpen(i)
            solids[index].y0 = open ? -60 : e.stops[i]
            solids[index].y1 = open ? -59 : e.stops[i] + (e.compactDoors ? 2.13 : 3)
        }
    }

    func updateElevators(dt: Float, player: Player, direction: Int = 0) {
        let q = P2(player.pos.x, player.pos.z)
        for e in elevators {
            let inside = e.containsRider(player)
            if e.moving {
                let target = e.stops[e.at]
                let step = 6 * dt
                if abs(target - e.y) <= step {
                    e.y = target
                    e.moving = false
                    e.dwell = 0
                    e.needsExit = inside && (e.at == 0 || e.at == e.stops.count - 1 || (e.bankNumber != nil && e.stops[e.at] == World.deck))
                    e.through = inside
                } else {
                    e.y += target > e.y ? step : -step
                }
            } else {
                if !inside {
                    e.needsExit = false
                    e.through = false
                }
                e.dwell = inside && !e.needsExit ? e.dwell + dt : 0
                var next: Int?
                if inside, e.bankNumber != nil || e.compactDoors, direction != 0, e.stops.indices.contains(e.at+direction) {
                    next = e.at+direction
                } else if e.dwell > (e.through ? 3 : 1) {
                    // With no input, the first car in each bank returns to
                    // the foyer from 2F. Other cars ascend to the meeting rooms.
                    if let n = e.bankNumber, e.stops[e.at] == World.deck && !e.through { e.dir = n==1 || n==4 ? -1 : 1 }
                    if !e.stops.indices.contains(e.at + e.dir) { e.dir = -e.dir }
                    next = e.at + e.dir
                } else if !player.flying && !inside && simd_distance(q, e.center) < e.half + 3.5,
                          let i = e.stops.firstIndex(where: { abs(player.pos.y - $0) < 1 }), i != e.at {
                    next = i
                }
                if let next {
                    e.dir = next > e.at ? 1 : -1
                    e.at = next
                    e.moving = true
                }
            }
            syncElevator(e)
        }
    }

    func wall(_ a: P2, _ b: P2, _ y0: Float, _ y1: Float, _ mat: Mat, doors: [Door] = [], t: Float = 0.5) {
        let length = simd_distance(a, b)
        guard length > 0.01 else { return }
        let d = (b - a) / length
        let n = P2(-d.y, d.x) * (t / 2)
        func piece(_ s0: Float, _ s1: Float, _ h0: Float, _ h1: Float) {
            guard s1 - s0 > 0.01, h1 - h0 > 0.01 else { return }
            let p = a + d * s0, q = a + d * s1
            let split = y0 + 4
            if mat == .hallWall || mat == .khaki, h0 < split - 0.01 {
                prism([p + n, q + n, q - n, p - n], h0, min(h1, split), .hallBase)
                if h1 > split { prism([p + n, q + n, q - n, p - n], split, h1, mat) }
            } else {
                prism([p + n, q + n, q - n, p - n], h0, h1, mat)
            }
        }
        var cursor: Float = 0
        for door in doors.sorted(by: { $0.center < $1.center }) {
            let s0 = max(door.center - door.width / 2, 0), s1 = min(door.center + door.width / 2, length)
            piece(cursor, s0, y0, y1)
            piece(s0, s1, y0 + door.height, y1)
            if door.truck {
                // Park the shutter above the clear opening on both faces.
                let p = a + d * s0, q = a + d * s1
                let top = min(y1,y0+door.height+0.27)
                if top > y0+door.height {
                    prism([p+n*1.06,q+n*1.06,q-n*1.06,p-n*1.06],y0+door.height,top,.shutter,solid:false)
                }
            } else if door.width >= 12 && mat != .partition {
                let p = a + d * s0, q = a + d * s1
                prism([p + n * 0.4, q + n * 0.4, q - n * 0.4, p - n * 0.4], y0 + door.height - 1.6, y0 + door.height,
                      .shutter, solid: false)
            }
            cursor = s1
        }
        piece(cursor, length, y0, y1)
    }

    func wallX(z: Float, _ x0: Float, _ x1: Float, _ y0: Float, _ y1: Float, _ mat: Mat,
               doors: [Door] = [], t: Float = 0.5) {
        wall(P2(x0, z), P2(x1, z), y0, y1, mat, doors: doors.map { Door($0.center - x0, $0.width, $0.height, truck: $0.truck) }, t: t)
    }

    func wallZ(x: Float, _ z0: Float, _ z1: Float, _ y0: Float, _ y1: Float, _ mat: Mat,
               doors: [Door] = [], t: Float = 0.5) {
        wall(P2(x, z0), P2(x, z1), y0, y1, mat, doors: doors.map { Door($0.center - z0, $0.width, $0.height, truck: $0.truck) }, t: t)
    }

    func area(_ name: String, _ jp: String, _ level: Int, _ pts: [P2], _ zone: Zone, label: Bool = true) {
        areas.append(Area(name: name, jp: jp, level: level, pts: Poly.normalized(pts), zone: zone))
    }

    func sign(_ text: String, _ x: Float, _ y: Float, _ z: Float, yaw: Float, width: Float = 8, height: Float? = nil) {
        signs.append(Sign(text: text, pos: V3(x, y, z), yaw: yaw, width: width, height: height))
    }

    func area(at p: V3) -> Area? {
        guard p.y < 57 else { return nil }
        let level = World.level(forHeight: p.y)
        let q = P2(p.x, p.z)
        if p.y > 1.4 && p.y < 4.2 && (-148.77 ... -123).contains(p.x) && (-106.5 ... -61).contains(p.z) {
            return Area(name:"Ariake Lounge",jp:"有明客船ターミナル 待合所",level:0,
                        pts:Poly.rect(-146,-123,-106.5,-61),zone:.outdoor,floorOverride:"2F")
        }
        if p.y >= 0 && p.y < SouthGarage.heights[7]+3 && Poly.contains(SouthGarage.bounds,q) {
            return Area(name:"South Parking",jp:"南棟立体駐車場",level:level,pts:SouthGarage.bounds,
                        zone:.south,floorOverride:SouthGarage.label(p.y))
        }
        // A ramp can cross several map layers above walkable ground.
        for (surface, area) in namedRamps where surface.inBounds(q, margin: 0)
            && abs(p.y - surface.top(at: q)) < 0.25 && Poly.contains(surface.pts, q) {
            var current = area
            current.level = level
            return current
        }
        if p.y >= min(World.westFifth,World.southFifth)-0.2 && p.y < 25.4,
           let floor = areas.first(where: { area in
               guard area.level == Area.fifth && Poly.contains(area.pts,q) else { return false }
               let base = area.zone == .south ? World.southFifth : World.westFifth
               return p.y >= base-0.2 && p.y < base+(area.zone == .south ? 3.1 : 3.8)
           }) {
            return floor
        }
        if p.y >= World.southLanding-0.05 && p.y < 19,
           let upper = areas.first(where: { $0.level == Area.mezzanine && ($0.zone == .south ? p.y < World.upper-1 : p.y >= 10.35) && Poly.contains($0.pts,q) }) {
            return upper
        }
        return areas.first { $0.level == level && $0.underground == (p.y < -3) && Poly.contains($0.pts, q) }
    }

    func glazedGuard(_ a:P2,_ b:P2,_ y:Float) {
        let length = simd_distance(a,b)
        let axis = (b-a)/length, normal = P2(-axis.y,axis.x)
        let count = max(1,Int((length/1.38).rounded()))
        let n = normal*0.05
        solids.append(Solid(pts:Poly.normalized([a+n,b+n,b-n,a-n]),y0:y,y1:y+1.12))
        func rail(_ point:P2,_ h:Float) -> V3 { V3(point.x,y+h,point.y) }
        beams.append(Beam(p0:rail(a,1.1),p1:rail(b,1.1),width:0.066,height:0.066,mat:.portalRod))
        beams.append(Beam(p0:rail(a,0.014),p1:rail(b,0.014),width:0.105,height:0.078,mat:.steel))
        for i in 0...count {
            let p = a+axis*(length*Float(i)/Float(count))
            let post = p+normal*0.042
            box(post.x-0.024,post.x+0.024,y+0.04,y+1.1,post.y-0.024,post.y+0.024,.pierFrame,solid:false)
            for h:Float in [0.22,0.92] {
                beams.append(Beam(p0:rail(p-axis*0.096,h),p1:rail(p+axis*0.096,h),
                                  width:0.068,height:0.043,mat:.rail))
            }
            if i<count {
                let start = p+axis*0.016, end = p+axis*(length/Float(count)-0.016)
                beams.append(Beam(p0:rail(start,0.092),p1:rail(end,0.092),width:0.022,height:0.974,mat:.clearPane))
            }
        }
    }

    func buildRailings() {
        // Freeze both inputs before generating any rails. A newly emitted
        // guard must never suppress another deck's rail. The runtime grid
        // is built separately once the remaining refinements are in place.
        let base = solids
        let grid = makeCollisionGrid()
        for deck in railedDecks {
            let p = deck.pts
            for i in p.indices {
                let a = p[i], b = p[(i + 1) % p.count]
                let length = simd_distance(a, b)
                guard length > 0.6 else { continue }
                let d = (b - a) / length
                let out = P2(d.y, -d.x)
                let count = max(1, Int(length / 0.5))
                var runStart: Float?
                func flush(_ end: Float) {
                    guard let start = runStart else { return }
                    runStart = nil
                    guard end - start > 0.4 else { return }
                    let s = a + d * start - out * 0.08, e = a + d * end - out * 0.08
                    let n = out * 0.05
                    // Use the generated edge breaks so handrails end at
                    // the long escalator instead of crossing its entrance.
                    let mid = (s+e)/2
                    if deck.y == World.upper && mid.x >= -12.6 && mid.x <= 28.6 &&
                        mid.y >= 86.7 && mid.y <= 127.9 {
                        glazedGuard(s,e,deck.y)
                        return
                    }
                    prism([s + n, e + n, e - n, s - n], deck.y, deck.y + 1.05, .glass)
                    prism([s + n * 1.6, e + n * 1.6, e - n * 1.6, s - n * 1.6], deck.y + 1.05, deck.y + 1.12, .rail,
                          solid: false)
                    // Attach the triangular brackets only to uninterrupted
                    // outer shop-gallery rails facing the two open wells.
                    if deck.y == World.deck && abs(d.x) > 0.99 &&
                        min(s.x,e.x) > 250 && max(s.x,e.x) < 531 &&
                        ((s.y > 7 && s.y < 12 && out.y < 0) ||
                         (s.y < -14 && s.y > -20 && out.y > 0)) {
                        let bays = Int((end-start)/3.1)
                        for j in 0..<bays {
                            let c = s+(e-s)*((Float(j)+0.5)/Float(bays))
                            galleryScreens.append((c,d,out))
                        }
                    }
                }
                for k in 0..<count {
                    let s0 = length * Float(k) / Float(count), s1 = length * Float(k + 1) / Float(count)
                    let q = a + d * ((s0 + s1) / 2) + out * 0.15
                    var open = false
                    for index in grid[collisionCell(q)] ?? [] {
                        let s = base[index]
                        guard s.inBounds(q, margin: 0) && Poly.contains(s.pts, q) else { continue }
                        let top = s.top(at: q)
                        if abs(top - deck.y) < 0.55 && !(s.y1 == deck.y && s.pts == p) { open = true; break }
                        if top > deck.y + 0.9 && s.y0 < deck.y + 0.9 { open = true; break }
                    }
                    if open {
                        flush(s0)
                    } else if runStart == nil {
                        runStart = s0
                    }
                }
                flush(length)
            }
        }
    }
}
