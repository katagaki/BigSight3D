import Foundation
import simd

// PLATEAU exteriors use indexed triangles in centimetres, already in the
// walkthrough's coordinate frame. The wall, roof and plant groups share vertices.
struct CityExterior: Decodable {
    let id: String
    let kind: String
    let ground: [[Int]]
    let cm: [Int]
    let faces: [[Int]]

    var valid: Bool {
        !cm.isEmpty && cm.count%3 == 0 && faces.count == 3 &&
        faces.allSatisfy { $0.count%3 == 0 && $0.allSatisfy { (0..<cm.count/3).contains($0) } } &&
        !ground.isEmpty && ground.allSatisfy { $0.count>=6 && $0.count%2 == 0 }
    }

    var footprints: [[P2]] {
        ground.map { ring in
            Poly.normalized(stride(from:0,to:ring.count,by:2).map {
                P2(Float(ring[$0]),Float(ring[$0+1]))/100
            })
        }
    }

    var vertices: [V3] {
        stride(from:0,to:cm.count,by:3).map {
            V3(Float(cm[$0]),Float(cm[$0+1]),Float(cm[$0+2]))/100
        }
    }

    var facade: Mat {
        switch kind {
        case "channelTower", "channelBase": return .channelTower
        case "twinOffice": return .twinOffice
        case "channelOffice": return .channelOffice
        case "frontier": return .frontierFacade
        case "tft": return .tftFacade
        case "residential": return .skylineBalcony
        default: return .cityGlass
        }
    }

    // Limit each reflected volume to its own tower above the shared podium.
    var reflectionVolumes: [PrismItem] {
        let v = vertices
        let upper = faces[0].map { v[$0] }.filter { $0.y>21 }
        let wings: [[V3]]
        if kind=="frontier" {
            wings = [upper.filter { $0.z < -268 },upper.filter { $0.z >= -268 }]
        } else if id.hasPrefix("bldg_7b6967b9") {
            wings = [upper.filter { $0.x < -263 },upper.filter { $0.x >= -263 }]
        } else {
            wings = [upper]
        }
        return wings.compactMap { wing in
            guard let top = wing.map({ $0.y }).max() else { return nil }
            let points = wing.filter { $0.y>top*0.55 }.map { P2($0.x,$0.z) }
            let lo = points.reduce(P2(repeating:Float.infinity),simd_min)
            let hi = points.reduce(P2(repeating:-Float.infinity),simd_max)
            return PrismItem(pts:Poly.rect(lo.x,hi.x,lo.y,hi.y),y0:0,y1:top,mat:.cityGlass)
        }
    }
}

extension World {
    // Outlines and tagged heights are from OpenStreetMap. Tower positions
    // on the podium and the studio frame follow img_slider2 and img_slider5.
    private func distantTower(_ tower:[String:Any]) {
        guard let kind = tower["t"] as? String, let flat = tower["p"] as? [NSNumber],
              let height = (tower["h"] as? NSNumber)?.floatValue, flat.count>=6 else { return }
        let outline = Poly.normalized(stride(from:0,to:flat.count-1,by:2).map { P2(flat[$0].floatValue,flat[$0+1].floatValue) })
        let lo = outline.reduce(outline[0],simd_min), hi = outline.reduce(outline[0],simd_max)
        switch kind {
        case "residential":
            prism(outline,0,height-6,.skylineTower)
            let mid = (lo+hi)/2
            prism(outline.map { mid+($0-mid)*0.62 },height-6,height,.skylineTower,solid:false)
        case "podium":
            prism(outline,0,height,.skylineTower)
            for x in [lo.x+20,hi.x-17] {
                let z = (lo.y+hi.y)/2
                prism(Poly.rect(x-15,x+15,z-15,z+15),height,103,.skylineBrick,solid:false)
                prism(Poly.rect(x-11,x+11,z-11,z+11),103,112,.skylineTower,solid:false)
                prism(Poly.rect(x-7,x+7,z-7,z+7),112,118.3,.skylineTower,solid:false)
            }
        case "studio":
            // Two slabs joined by bridges, with open bays between them.
            solids.append(Solid(pts:outline,y0:0,y1:height))
            prism(Poly.rect(lo.x,hi.x,lo.y,hi.y),0,24,.skylineTower,solid:false)
            prism(Poly.rect(lo.x,lo.x+54,lo.y+8,hi.y-8),24,98,.skylineTower,solid:false)
            prism(Poly.rect(hi.x-66,hi.x,lo.y+8,hi.y-8),24,108,.skylineTower,solid:false)
            for y:Float in [40,66,92] {
                prism(Poly.rect(lo.x+54,hi.x-66,lo.y+14,hi.y-14),y,y+9,.skylineTower,solid:false)
            }
            for x in stride(from:lo.x+72,to:hi.x-66,by:18) {
                prism(Poly.rect(x-2,x+2,lo.y+16,hi.y-16),24,92,.skylineTower,solid:false)
            }
        default:
            prism(outline,0,height-7,.skylineOffice)
            prism(Poly.rect(lo.x+(hi.x-lo.x)*0.42,hi.x-3,lo.y+4,hi.y-4),height-7,height,.skylineOffice,solid:false)
        }
    }

    // The stack beside the incineration plant is triangular in the GSI aerial
    // and twists as it rises, which leaves the diagonal crease seen from the
    // pier. The 140 m height is an estimate from img_slider5.
    private func wasteStack() {
        let base = [P2(-623.7,-721.8),P2(-608.4,-706.5),P2(-626.2,-700.5)]
        let head = [P2(-616.7,-717.1),P2(-603.5,-704),P2(-621,-699.7)]
        solids.append(Solid(pts:Poly.normalized(base),y0:0,y1:140))
        func at(_ p:P2,_ y:Float) -> V3 { V3(p.x,y,p.y) }
        for i in 0..<3 {
            let j = (i+1)%3
            bridgeFaces.append((at(base[i],0),at(base[j],0),at(head[i],140),at(head[i],140),.canopy))
            bridgeFaces.append((at(base[j],0),at(head[j],140),at(head[i],140),at(head[i],140),.canopy))
        }
        prism(Poly.normalized(head),139,140,.canopy,solid:false)
    }

    func loadContext(_ data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = root["features"] as? [[String: Any]] else { return }
        if let plateau = root["plateau"] as? [String:Any], let entries = plateau["buildings"] as? [Any],
           let bytes = try? JSONSerialization.data(withJSONObject:entries),
           let city = try? JSONDecoder().decode([CityExterior].self,from:bytes) {
            cityExteriors = city.filter { $0.valid }
            for building in cityExteriors where building.kind != "tft" {
                let top = building.vertices.map { $0.y }.max() ?? 0
                for footprint in building.footprints {
                    solids.append(Solid(pts:footprint,y0:0,y1:top))
                }
            }
        }
        if let skyline = root["skyline"] as? [String:Any], let towers = skyline["buildings"] as? [[String:Any]] {
            for tower in towers { distantTower(tower) }
            wasteStack()
        }
        // Match the basemap outlines by interior points. Several buildings
        // have both a parent polygon and separate wings in the basemap.
        var replacements: [P2] = []
        for shell in cityExteriors {
            switch String(shell.id.prefix(13)) {
            case "bldg_68d0f946": replacements.append(P2(-595,-221))
            case "bldg_4d5738e4": replacements.append(P2(-305,-273))
            case "bldg_7b6967b9": replacements += [P2(-310,-510),P2(-266,-510),P2(-223,-510)]
            case "bldg_8cb7519e": replacements += [P2(-224,-456),P2(-195,-457),P2(-184,-443)]
            case "bldg_ec2d0546": replacements.append(P2(-315,-447))
            case "bldg_b09ba112": replacements.append(P2(-385,-442))
            default: break
            }
        }
        let bridge = areas.first { $0.name == "Connecting Bridge" }?.pts
        var railLength: Float = 0
        var hasDepot = false
        for (index, f) in features.enumerated() {
            guard let kind = f["k"] as? String, let flat = f["p"] as? [NSNumber] else { continue }
            var pts: [P2] = []
            for i in stride(from: 0, to: flat.count - 1, by: 2) {
                pts.append(P2(flat[i].floatValue, flat[i + 1].floatValue))
            }
            let y = (f["y"] as? NSNumber)?.floatValue ?? 0
            let w = (f["w"] as? NSNumber)?.floatValue ?? 3
            // Replaced by the port operator’s three-level terminal plans.
            if kind == "building", Poly.contains(pts,P2(-130,-67.5)) { continue }
            // The city basemap places this quay about 8 m offshore.
            // Its loop and paths are superseded by the venue and park plans.
            if kind == "building", Poly.contains(pts,P2(-123.5,127)) { continue }
            if kind == "grass", Poly.contains(pts,P2(-144,230)) { continue }
            if kind == "road", y==0, pts.allSatisfy({ $0.x < -118 && $0.x > -141 && $0.y>55 && $0.y<104 }) { continue }
            if kind == "path", pts.contains(where: { $0.x < -140 && $0.y>0 && $0.y<405 }) {
                // Keep both station-side legs of the path north of the park.
                for leg in pts.split(whereSeparator: { $0.y>0 }) where leg.count>1 {
                    ribbons.append(Ribbon(line:Array(leg),width:w,y:0.07,thickness:0,mat:.path))
                }
                continue
            }
            if ParkPlan.holds(pts) {
                let lo = pts.reduce(pts[0],simd_min), hi = pts.reduce(pts[0],simd_max), size = hi-lo
                switch kind {
                case "building":
                    if size.x*size.y>60 { parkToilet(Poly.normalized(pts),0) }
                    else if lo.x > -300 { prism(pts,0,lo.y < -400 ? 2 : 0.45,lo.y < -400 ? .concrete : .southStone) }
                    continue
                case "grass":
                    if lo.x > -370 && hi.x < -280 { continue }
                    if lo.x > -260 && pts.count<6 { parkBed(pts,tree:lo.y < -412 || lo.y > -358) }
                    else { overlay(pts,.grass,y:0.07,t:0.05) }
                    continue
                case "path":
                    if hi.x < -278 { continue }
                    if lo.x > -101 { ribbons.append(Ribbon(line:pts,width:1.8,y:0.126,thickness:0,mat:.walkBrick)); continue }
                default: break
                }
            }
            switch kind {
            case "building":
                if Poly.contains(pts,P2(-486,-364)) { parkToilet(Poly.normalized(pts),ParkPlan.level-0.5); continue }
                let h = (f["h"] as? NSNumber)?.floatValue ?? 14
                guard h > y, pts.count >= 3 else { continue }
                if replacements.contains(where: { Poly.contains(pts,$0) }) { continue }
                if Poly.contains(Poly.normalized(pts), P2(100, -560)) { continue }
                // The separate office rectangle is replaced with the recessed
                // eight-storey wing built on the common base.
                if pts.count==4 && Poly.contains(pts,P2(178,-319)) { continue }
                if pts.count==16 && Poly.contains(pts,P2(177,-321)) {
                    ariakePark(pts,hotel:false)
                    continue
                }
                if pts.count==12 && Poly.contains(pts,P2(107,-309)) {
                    ariakePark(pts,hotel:true)
                    continue
                }
                if Poly.contains(pts,P2(-60,512)) || Poly.contains(pts,P2(-38,478)) { continue }
                // Low park pavilion beside the rotary. Retain the surveyed footprint.
                if Poly.contains(pts,P2(28,-474)) {
                    prism(pts,0,3.05,.wallPanel)
                    prism(pts,3.05,3.48,.stationGlazing,solid:false)
                    prism(pts,3.48,3.74,.canopy,solid:false)
                    continue
                }
                if Poly.contains(pts,P2(410,280)) || Poly.contains(pts,P2(370,390)) ||
                   Poly.contains(pts,P2(252,220)) || Poly.contains(pts,P2(253,317)) { continue }
                if Poly.contains(pts,P2(52,514)) {
                    prism(pts,y,7.78,.wallPanel)
                    continue
                }
                prism(pts, y, h, index % 3 == 0 ? .cityConcrete : .cityGlass)
            case "road":
                if y > 0, pts.allSatisfy({ $0.x > 100 && $0.x < 130 && $0.y > 30 && $0.y < 200 }) { continue }
                if y > 0 {
                    ribbons.append(Ribbon(line: pts, width: w, y: y, thickness: 1.2, mat: .concrete))
                } else {
                    ribbons.append(Ribbon(line: pts, width: w, y: 0.05, thickness: 0, mat: .asphalt))
                }
            case "path":
                ribbons.append(Ribbon(line: pts, width: w, y: 0.07, thickness: 0, mat: .path))
            case "paved":
                overlay(pts, .path, y: 0.03, t: 0.03)
            case "rail":
                if pts.count>1 && pts.allSatisfy({ $0.x > -95 && $0.x < 154 && $0.y>=116 && $0.y<561 }) {
                    hasDepot = true
                    let approach = pts.contains { $0.y<120 } ||
                        (pts.allSatisfy { $0.x<18 } && pts.contains { $0.y<300 })
                    depotTrack(pts,approach:approach)
                    // Keep the registration of unrelated main-line spans.
                    for (a,b) in zip(pts,pts.dropFirst()) { railLength += simd_distance(a,b) }
                    continue
                }
                ribbons.append(Ribbon(line: pts, width: w, y: y - 1, thickness: 1.4, mat: .concrete))
                for i in 0..<(pts.count - 1) {
                    let l = simd_distance(pts[i], pts[i + 1])
                    if Int((railLength + l) / 35) > Int(railLength / 35) {
                        let c = (pts[i] + pts[i + 1]) / 2
                        func pier(_ q:P2) {
                            if q.x > -212 && q.x < -122 && abs(q.y+175)<8 { return }
                            box(q.x-0.9,q.x+0.9,0,y-2.4,q.y-0.9,q.y+0.9,.concrete)
                        }
                        // A midpoint on the Yurikamome curve falls inside the
                        // enclosed bridge. Span it between clear track vertices.
                        if let bridge, Poly.contains(bridge,c) {
                            func clear(_ p:P2) -> Bool {
                                !Poly.contains(bridge,p) && Poly.edgeDistance(bridge,p)>1.4
                            }
                            if let before = pts[...i].last(where:clear) { pier(before) }
                            if let after = pts[(i+1)...].first(where:clear) { pier(after) }
                        } else {
                            pier(c)
                        }
                    }
                    railLength += l
                }
            case "platform":
                guard !Poly.contains(Poly.normalized(pts), P2(-180, -175)) else { continue }
                if Poly.contains(Poly.normalized(pts), P2(100, -545)) { continue }
                prism(pts, y - 0.4, y + 0.3, .concrete, solid: false)
            case "grass", "forest":
                guard pts.count >= 3 else { continue }
                overlay(pts, .grass, y: 0, t: 0.03)
                if kind == "forest" { scatterTrees(in: Poly.normalized(pts), spacing: 9) }
            default:
                break
            }
        }
        if hasDepot { depotBuildings() }
        addChannelSkybridge()
        addChannelShore()
        addYumeBridge()
        stationStreets()
        stationRotary()
        westPromenadeWorks()
        preventionPark()
        if let district = root["district"] as? [String: Any] { addDistrict(district) }
    }

    // The two map outlines overlap. The larger describes a shared podium,
    // while only the narrow, bent strip rises to guest-room height.
    private func ariakePark(_ footprint:[P2],hotel:Bool) {
        func strip(_ a:P2,_ b:P2,_ low:Float,_ high:Float,_ mat:Mat,_ depth:Float) {
            let v = simd_normalize(b-a)
            // Podium and office are wound oppositely to the hotel.
            let n = P2(-v.y,v.x)*(hotel ? depth : -depth)
            func point(_ q:P2,_ y:Float)->V3 { V3(q.x+n.x,y,q.y+n.y) }
            let (l,r) = hotel ? (a,b) : (b,a)
            bridgeFaces.append((point(l,low),point(r,low),point(r,high),point(l,high),mat))
        }
        func rail(_ a:P2,_ b:P2,_ y:Float,_ width:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(a.x,y,a.y),p1:V3(b.x,y,b.y),width:width,height:h,mat:mat))
        }
        func glazing(_ a:P2,_ b:P2,_ y:Float,_ h:Float,_ pitch:Float,_ mat:Mat) {
            let count = max(1,Int((simd_distance(a,b)/pitch).rounded()))
            let step = (b-a)/Float(count)
            strip(a,b,y,y+h,mat,0.08)
            for i in 0..<count {
                let q = a+step*Float(i)
                strip(q,q+simd_normalize(step)*0.095,y,y+h,.truss,0.14)
            }
        }
        if !hotel {
            prism(footprint,0,14.9,.parkCladding)
            prism(footprint,14.9,15.45,.wallPanel,solid:false)
            // Glazed retail corner and its two-storey entrance.
            for i in 1...11 {
                let a = footprint[i], b = footprint[i+1]
                for j in 0..<3 {
                    let y = Float(j)*4.65
                    glazing(a,b,y+0.24,4.28,1.48,.parkPane)
                    rail(a,b,y+4.59,0.45,0.22,.truss)
                }
                rail(a,b,14.65,0.62,0.53,.canopy)
                if i==5 || i==7 { rail(a,b,4.42,3.6,0.31,.canopy) }
            }
            for i in 12...15 {
                let a = footprint[i], b = footprint[(i+1)%footprint.count]
                glazing(a,b,1,3.6,2,.parkPane)
                strip(a,b,6.1,7.3,.bayTrim,0.07)
                strip(a,b,10.5,11.7,.bayTrim,0.07)
            }
            let office = [P2(161.7,-297.4),P2(161.7,-312),P2(165.5,-312),P2(165.5,-323),
                          P2(161.6,-323),P2(161.6,-337.3),P2(201.6,-337.1),P2(201.6,-323),
                          P2(197.7,-323),P2(197.7,-312),P2(201.6,-312),P2(201.6,-297.2)]
            prism(office,15.45,35.1,.cityGlass,solid:false)
            for (a,b) in zip(office,office.dropFirst()+[office[0]]) {
                for floor in 0..<5 {
                    let y = 15.45+Float(floor)*3.93
                    glazing(a,b,y+0.3,2.38,1.8,.parkPane)
                    rail(a,b,y+3.28,0.35,1.18,.steel)
                }
            }
            box(172,185,35.1,38.7,-328,-312,.wallPanel,solid:false)
            return
        }
        // Follow both surveyed faces, preserving the offset core on the south.
        prism(footprint,15.45,70.9,.parkCladding,solid:false)
        prism(footprint,70.9,73.8,.parkPane,solid:false)
        prism(footprint,73.8,75,.parkCladding,solid:false)
        for i in footprint.indices {
            let a = footprint[i], b = footprint[(i+1)%footprint.count]
            let count = max(1,Int((simd_distance(a,b)/3.13).rounded()))
            let step = (b-a)/Float(count)
            for row in 0..<17 {
                let y = 16.35+Float(row)*3.2
                rail(a,b,y,0.47,0.32,.canopy)
                strip(a,b,y+0.19,y+0.34,.bayTrim,0.042)
                if [0,5,8,10].contains(i) { continue }
                for j in 0..<count {
                    let q = a+step*Float(j)
                    let mat:Mat = (j*7+row*3+i)%13==0 ? .darkGlass : .parkPane
                    strip(q+step*0.27,q+step*0.73,y+0.8,y+2.42,mat,0.064)
                    strip(q+step*0.25,q+step*0.75,y+0.68,y+0.8,.truss,0.11)
                }
            }
            rail(a,b,70.84,0.64,0.38,.canopy)
            glazing(a,b,71.15,2.51,1.38,.parkPane)
            rail(a,b,74.87,0.69,0.32,.canopy)
        }
        box(89,110,75,89.5,-317,-298,.wallPanel,solid:false)
        box(88.8,110.2,89.18,89.5,-317.2,-297.8,.canopy,solid:false)
        for i in 0..<2 {
            let z:Float = i==0 ? -317.1 : -297.9
            rail(P2(89,z),P2(110,z),86.1,0.35,1.9,.bayTrim)
        }
        // Open circular screen over the curved end of the roof.
        for i in 0..<28 {
            func at(_ j:Int)->P2 {
                let t = Float(j)*Float.pi/14
                return P2(67+5.85*cos(t),-304.2+5.85*sin(t))
            }
            let a = at(i)
            rail(a,at(i+1),79.3,0.36,0.38,.bayTrim)
            beams.append(Beam(p0:V3(a.x,75,a.y),p1:V3(a.x,79.3,a.y),width:0.18,height:0.18,mat:.bayTrim))
        }
    }

    // The two approaches turn south from the West Halls and descend to
    // the storage yard. Both halves of a split line use the same datum.
    private func depotTrack(_ path:[P2], approach:Bool) {
        func level(_ p:P2) -> Float {
            guard approach, p.y<297 else { return 0.46 }
            let remaining = max(0,297-p.y+max(0,p.x-17))
            return 0.46+11.54*min(1,remaining/314.4)
        }
        // Add a vertex where each long final span reaches yard level.
        var line = [path[0]]
        for (a,b) in zip(path,path.dropFirst()) {
            if approach && min(a.y,b.y)<297 && max(a.y,b.y)>297 && max(a.x,b.x)<18 {
                line.append(a+(b-a)*((297-a.y)/(b.y-a.y)))
            }
            line.append(b)
        }
        var nextPier:Float = 10
        for (a,b) in zip(line,line.dropFirst()) {
            let length = simd_distance(a,b)
            guard length>0.01 else { continue }
            let d = (b-a)/length, n = P2(-d.y,d.x)
            let h = level(a), k = level(b)
            func member(_ offset:Float,_ base:Float,_ width:Float,_ depth:Float,_ mat:Mat) {
                let p = a+n*offset-d*0.034, q = b+n*offset+d*0.034
                beams.append(Beam(p0:V3(p.x,h+base,p.y),p1:V3(q.x,k+base,q.y),
                                  width:width,height:depth,mat:mat))
            }
            member(0,-0.44,3.28,0.44,.concrete)
            member(0,0,2.78,0.026,.lotAsphalt)
            member(0,0.026,0.107,0.012,.lotStripe)
            for s:Float in [-1,1] {
                member(s*0.79,0.026,0.38,0.038,.southFascia)
                member(s*1.49,0,0.18,0.39,.steel)
                member(s*1.49,0.39,0.23,0.048,.wallPanel)
            }
            if !approach || max(h,k)<0.5 { continue }
            member(0,-1.17,2.46,0.73,.bridgePier)
            for s:Float in [-1,1] {
                member(s*1.74,-0.41,0.34,1.44,.wallPanel)
                member(s*1.74,1.03,0.37,0.073,.steel)
            }
            // Distribute piers by distance along the polyline. A single
            // source segment can span several structural bays.
            while nextPier<length {
                let c = a+d*nextPier
                let cap = h+(k-h)*nextPier/length-1.17
                if cap>0.63 {
                    box(c.x-0.76,c.x+0.76,0,cap-0.41,c.y-0.76,c.y+0.76,.bridgePier)
                    box(c.x-1.32,c.x+1.32,cap-0.45,cap+0.09,c.y-1.32,c.y+1.32,.concrete)
                }
                nextPier += 22
            }
            nextPier -= length
        }
    }

    // Southern sightlines from the loading deck and parking roof. Dimensions
    // between tracks are taken from the context centrelines. The parked
    // consists and cladding approximate the aerial and depot tour views.
    private func depotBuildings() {
        func part(_ l:Float,_ r:Float,_ y:Float,_ h:Float,_ a:Float,_ b:Float,_ mat:Mat) {
            box(l,r,y,h,a,b,mat,solid:false)
        }
        overlay(Poly.rect(27,128,256,413),.lotAsphalt,y:0.04,t:0.023)
        for (l,r,a,b) in [(Float(42),Float(58),Float(273),Float(400)),(28,57,410,416),(90,121,255,286)] {
            overlay(Poly.rect(l,r,a,b),.gardenLawn,y:0.066,t:0.018)
        }
        // The double shed encloses the five western track ends. The long
        // elevation faces South Parking across the service buildings.
        for (a,b,end) in [(Float(499.4),Float(526.9),Float(-20)),(526.9,554,4.3)] {
            box(-93,end,0,9.55,a,b,.yardRibs)
            let ridge = (a+b)/2
            for s:Float in [-1,1] {
                beams.append(Beam(p0:V3(-46.5+end/2,10.38,ridge),p1:V3(-46.5+end/2,9.56,ridge+s*14.05),
                                  width:94+end,height:0.27,mat:.roof))
                part(-93.4,end+0.5,9.43,9.86,ridge+s*13.8-0.13,ridge+s*13.8+0.13,.steel)
            }
            part(-93.4,end+0.4,10.46,10.86,ridge-0.41,ridge+0.41,.wallPanel)
            for z in stride(from:a+4,through:b-2,by:5.54) {
                part(end,end+0.11,0.18,5.21,z-1.96,z+1.96,.shutter)
                part(end,end+0.22,5.21,5.52,z-2.13,z+2.13,.steel)
            }
            for x in stride(from:Float(-92),to:end-5.6,by:6.1) {
                part(x,x+5.6,6.72,8.26,a-0.1,a,.darkGlass)
                part(x-0.2,x,0,9.6,a-0.16,a,.wallPanel)
            }
        }
        // The depot office frontage is split into two volumes in the
        // aerial. Wrap a horizontal window strip around each floor.
        for (l,r,h) in [(Float(-71.3),Float(-37.2),Float(12.4)),(-36.8,-4.2,15.7)] {
            box(l,r,0,h,462.6,488.2,.wallPanel)
            for level in stride(from:Float(1.1),to:h-1,by:3.3) {
                for z:Float in [462.48,488.22] {
                    part(l+0.5,r-0.5,level,level+1.56,z,z+0.1,.darkGlass)
                    part(l+0.4,r-0.4,level-0.12,level,z-0.09,z+0.23,.steel)
                    for x in stride(from:l+1.3,to:r-0.7,by:2.15) {
                        part(x,x+0.094,level,level+1.56,z-0.02,z+0.12,.wallPanel)
                    }
                }
            }
            part(l-0.26,r+0.26,h,h+0.28,462.31,488.52,.roof)
            for x in stride(from:l+4,to:r-3,by:6.75) {
                part(x-1.4,x+1.4,h+0.28,h+1.56,480,483,.wallPanel)
                part(x-1.27,x+1.27,h+1.56,h+1.61,480.12,482.88,.southSlot)
            }
        }
        part(-4.2,49,6.08,6.46,467,469.4,.steel)
        part(-4.2,49,6.46,7.03,467,469.4,.wallPanel)
        part(-4.2,49,7.03,8.64,467.1,469.3,.darkGlass)
        part(-4.2,49,8.64,8.96,466.86,469.54,.roof)
        for x:Float in [1.8,20,36,48] {
            box(x-0.29,x+0.29,0,6.08,467.4,469,.concrete)
        }
        box(46.6,49.1,0,8.64,469.4,470.2,.wallPanel)
        // The small diagonal shed follows the two spurs inside the loop.
        let direction = simd_normalize(P2(27.3,22.8))
        let normal = P2(-direction.y,direction.x)
        let axis = P2(38.6,502.5)
        func shed(_ t:Float,_ s:Float,_ h:Float) -> V3 {
            let q = axis+direction*t+normal*s
            return V3(q.x,h,q.y)
        }
        for s:Float in [-1,1] {
            beams.append(Beam(p0:shed(17.8,0,8.53),p1:shed(17.8,s*8.64,7.74),
                              width:36.34,height:0.27,mat:.roof))
            beams.append(Beam(p0:shed(0,s*8.32,4.31),p1:shed(35.6,s*8.32,4.31),
                              width:0.14,height:1.63,mat:.darkGlass))
            for offset:Float in [-3.9,3.9] {
                let t:Float = s<0 ? -0.12 : 35.74
                beams.append(Beam(p0:shed(t,offset-2.05,0.16),p1:shed(t,offset+2.05,0.16),
                                  width:0.24,height:4.95,mat:.shutter))
            }
        }
        for x:Float in [51,57,123] {
            for z in stride(from:Float(289),through:395,by:31) {
                part(x-0.12,x+0.12,0,9.3,z-0.12,z+0.12,.steel)
                part(x-1.04,x+1.04,9.18,9.41,z-0.24,z+0.24,.wallPanel)
                part(x-0.94,x+0.94,9.11,9.18,z-0.19,z+0.19,.light)
            }
        }
        for x in stride(from:Float(-80),through:104,by:9.7) { trees.append(P2(x,564)) }
        for x in stride(from:Float(91.7),through:118,by:7.6) { trees.append(P2(x,277)) }
        // A short hall across the heads of the western pair and two
        // service walks parallel to the standing cars.
        box(26.2,44.1,0,6.6,263.7,270.1,.wallPanel)
        part(25.8,44.5,6.6,7.03,263.3,270.55,.roof)
        for x:Float in [33.7,38,42.15] {
            part(x-0.64,x+0.64,1.02,1.25,274,342,.concrete)
            for z in stride(from:Float(275),to:342,by:5.45) {
                part(x-0.21,x+0.21,0,1.02,z-0.16,z+0.16,.steel)
            }
        }
        // Enclosed transverse walkway and its narrow column pairs.
        part(11.25,120.4,6.06,6.58,365.5,368.12,.stationBlue)
        part(11.25,120.4,6.58,7.28,365.58,368.04,.wallPanel)
        part(11.25,120.4,7.28,8.86,365.61,368.01,.darkGlass)
        part(11.16,120.55,8.86,9.13,365.33,368.29,.roof)
        for x in stride(from:Float(11.32),through:120.35,by:2.06) {
            part(x,x+0.082,7.27,8.86,365.53,368.09,.steel)
        }
        for x:Float in [11.82,29.54,49.33,67.17,90.7,119.9] {
            for z:Float in [365.82,367.8] {
                box(x-0.21,x+0.21,0,6.06,z-0.21,z+0.21,.wallPanel)
            }
        }
        for x:Float in [11.9,48.75,119.2] {
            box(x-0.9,x+0.9,0,8.83,368,373.8,.wallPanel)
            part(x-1,x+1,8.83,9.07,368,373.92,.roof)
            part(x-0.7,x+0.7,0.28,7.89,373.8,373.88,.darkGlass)
        }
        for (x,z) in [(Float(35.85),Float(281)),(40,281),(35.75,343),(64.94,329),(69.53,319),(74.25,321)] {
            for i in 0..<6 {
                let a = z+Float(i)*8.56, b = a+8.29
                part(x-1.04,x+1.04,0.49,1.24,a+0.47,b-0.47,.dark)
                box(x-1.23,x+1.23,1.22,3.92,a,b,.whiteAuto)
                part(x-1.24,x+1.24,1.81,3.62,a+0.075,b-0.075,.stationBlue)
                part(x-1.25,x+1.25,1.98,3.47,a+0.19,b-0.19,.darkGlass)
                for t:Float in [a+0.56,b-1.97] {
                    part(x-1.26,x+1.26,1.29,3.79,t,t+1.41,.steel)
                    part(x-1.27,x+1.27,2.02,3.44,t+0.1,t+1.31,.darkGlass)
                    part(x-1.28,x+1.28,1.31,3.71,t+0.67,t+0.73,.steel)
                }
                part(x-1.09,x+1.09,3.92,4.06,a+0.08,b-0.08,.wallPanel)
                part(x-0.77,x+0.77,4.06,4.22,a+2.6,b-2.6,.steel)
                if i<5 { part(x-0.96,x+0.96,1.4,3.7,b,b+0.27,.dark) }
                if i==0 || i==5 {
                    let e = i==0 ? a-0.1 : b
                    part(x-1.12,x+1.12,1.64,3.72,e,e+0.1,.darkGlass)
                    part(x-1.13,x+1.13,1.58,1.81,e-0.01,e+0.11,.stationBlue)
                    for s:Float in [-0.84,0.84] {
                        part(x+s-0.089,x+s+0.089,1.83,1.94,e-0.02,e+0.12,.red)
                    }
                }
            }
        }
        // Ground-level guideways along the edge of the South outer drive.
        for x:Float in [6.54,10.58] {
            box(x-0.045,x+0.045,0,1.15,297,390,.concrete)
        }
        for z in stride(from:Float(257),through:518,by:10.5) {
            trees.append(P2(132.5,z))
        }
    }

    func scatterTrees(in pts: [P2], spacing: Float) {
        let lo = pts.reduce(pts[0]) { simd_min($0, $1) }, hi = pts.reduce(pts[0]) { simd_max($0, $1) }
        var x = lo.x + spacing / 2
        var row = 0
        while x < hi.x {
            var z = lo.y + spacing / 2 + (row % 2 == 0 ? 0 : spacing / 2)
            while z < hi.y {
                let q = P2(x, z)
                if Poly.contains(pts, q) && Poly.edgeDistance(pts, q) > 2 { trees.append(q) }
                z += spacing
            }
            x += spacing
            row += 1
        }
    }
}

extension World {
    private func stationStreets() {
        func stripe(_ a: P2, _ b: P2, _ w: Float = 0.16, _ y: Float = 0.082, _ m: Mat = .lotStripe) {
            ribbons.append(Ribbon(line:[a,b],width:w,y:y,thickness:0,mat:m))
        }
        func lanes(_ a: P2, _ b: P2, _ width: Float, _ count: Int) {
            let d = simd_normalize(b-a), side = P2(d.y,-d.x)
            let n = Int(simd_distance(a,b)/10)
            for i in 0...count {
                let offset = side*(width*(Float(i)/Float(count)-0.5))
                if i==0 || i==count { stripe(a+offset,b+offset); continue }
                for j in 0..<n {
                    let p = a+offset+d*(Float(j)*10+2)
                    stripe(p,p+d*4)
                }
            }
            for end in [a,b] {
                stripe(end-side*width*0.5,end+side*width*0.5,0.4)
            }
        }
        func crossing(_ a: P2, _ b: P2, _ width: Float) {
            let d = simd_normalize(b-a), v = P2(d.y,-d.x)*width*0.5
            let n = Int(simd_distance(a,b))
            for i in 0..<n {
                let p = a+d*(Float(i)+0.5)
                stripe(p-v,p+v,0.48,0.096)
            }
            for p in [a-d*0.8,b+d*0.8] {
                stripe(p-v,p+v,0.5,0.105,.warningStuds)
            }
        }
        func post(_ x: Float, _ z: Float, _ dx: Float, _ dz: Float, signal: Bool = false) {
            let top: Float = signal ? 5.85 : 8.8
            box(x-0.11,x+0.11,0,top,z-0.11,z+0.11,.steel)
            box(x-0.19,x+0.19,0,0.46,z-0.19,z+0.19,.concrete,solid:false)
            let tip = V3(x+dx*2.25,top,z+dz*2.25)
            beams.append(Beam(p0:V3(x,top-0.35,z),p1:tip,width:0.095,height:0.12,mat:.steel))
            if signal {
                let w = abs(dx)*0.48+0.12, d = abs(dz)*0.48+0.12
                box(tip.x-w,tip.x+w,top-0.52,top,tip.z-d,tip.z+d,.dark,solid:false)
                for (i,m) in [Mat.teal,.khaki,.red].enumerated() {
                    let a = tip.x+dx*Float(i-1)*0.37, b = tip.z+dz*Float(i-1)*0.37
                    box(a-0.14,a+0.14,top-0.39,top-0.13,b-0.14,b+0.14,m,solid:false)
                }
                box(x-0.21,x+0.21,2.12,2.84,z-0.21,z+0.21,.dark,solid:false)
                box(x-0.225,x+0.225,2.47,2.55,z-0.225,z+0.225,.rescueWhite,solid:false)
            } else {
                box(tip.x-0.42,tip.x+0.42,top-0.21,top+0.05,tip.z-0.42,tip.z+0.42,.steel,solid:false)
                box(tip.x-0.33,tip.x+0.33,top-0.245,top-0.21,tip.z-0.33,tip.z+0.33,.light,solid:false)
            }
        }
        let express = [P2(-398,-582.7),P2(-92,-580.1),P2(-9,-579.5),P2(63,-586.3),P2(260,-586.1),
                       P2(476,-580.2),P2(698,-578.4),P2(987,-578.6),P2(1160,-579.1),P2(1253,-575.4),P2(1301,-570.7)]
        for (a,b) in zip(express,express.dropFirst()) {
            let axis = simd_normalize(b-a), side = P2(axis.y,-axis.x)
            for sign: Float in [-1,1] {
                stripe(a+sign*7.42*side,b+sign*7.42*side,0.24)
                for i in 0..<Int(simd_distance(a,b)/15) {
                    let q = a+axis*(Float(i)*15+3)+sign*3.74*side
                    stripe(q,q+5*axis,0.21)
                }
            }
            stripe(a,b,0.27)
            let n = Int(simd_distance(a,b)/42)
            for i in 0..<n {
                let c = a+(b-a)*(Float(i)+0.5)/Float(n)
                post(c.x,c.y+8.9,0,-1)
            }
        }
        for (a,b) in [(P2(677.8,-334),P2(695.9,-393)),(P2(696.3,-394),P2(711.4,-465.5)),
                      (P2(698.3,-341),P2(718,-406.8)),(P2(718.3,-407.8),P2(731.7,-462.4))] {
            lanes(a,b,9.7,3)
        }
        stripe(P2(884,-510),P2(932,-521),0.22)
        lanes(P2(939,-531.6),P2(1232,-529.7),15.4,4)
        for i in 0..<32 {
            let x = 896+Float(i)*11.9
            evergreens.append((V3(x,0,-515+sin(x)),2.7,5.1+cos(x)))
            if i%3==0 { post(x,-518,0,-1) }
        }
        for x: Float in [-270.4,-112] {
            lanes(P2(x,-445),P2(x,-433),9.8,2)
            lanes(P2(x,-419),P2(x,-397),9.8,2)
            lanes(P2(x,-375),P2(x,-359),9.8,2)
            for z: Float in [-424,-386,-353.4] {
                crossing(P2(x-5.6,z),P2(x+5.6,z),z == -386 ? 8 : 5.6)
            }
            post(x-6.1,-392,1,0,signal:true)
            post(x+6.1,-379,-1,0,signal:true)
        }
        for i in 0..<2 {
            let x = 225.5+16.5*Float(i)
            lanes(P2(x,-501),P2(x,-444.7),13.6,3)
            lanes(P2(x,-401),P2(x+0.3,-319),13.6,3)
            lanes(P2(x+0.3,-303),P2(x+0.8,-204),13.6,3)
        }
        for z: Float in [-439.4,-407,-198.3] {
            crossing(P2(218,z),P2(251,z),5)
            post(216,z-4.1,1,0,signal:true)
            post(253,z+4.1,-1,0,signal:true)
        }
        crossing(P2(207.6,-429),P2(207.6,-417),5.2)
        crossing(P2(258.5,-188),P2(258.5,-160),5.8)
        crossing(P2(618,-185),P2(618,-161),5.6)
        for x: Float in [254.4,613.5,622.5] {
            post(x,-188,0,1,signal:true)
            post(x,-158,0,-1,signal:true)
        }
        lanes(P2(264,-182.4),P2(610,-179.4),10,2)
        for (a,b) in [(Float(264),Float(341)),(353,476),(488,610)] {
            lanes(P2(a,-166.2),P2(b,-166.2),10,2)
        }
        stripe(P2(258,-191.5),P2(618,-190.7),6.2,0.073,.walkBrick)
        stripe(P2(261,-191.5),P2(615,-190.7),0.32,0.087,.warningStuds)
        stripe(P2(202,-523),P2(210,-429),5.5,0.064,.walkBrick)
        stripe(P2(208,-417),P2(210,-199),6.2,0.064,.walkBrick)
        for i in 0..<11 {
            let x = Float(i)*33.2+271
            post(x,-187.2+Float(i)*0.2,0,1)
            if abs(x-347)>8 && abs(x-482)>8 { post(x,-159.1,0,-1) }
            for j in 0..<3 {
                let u = x+Float(j)*9
                evergreens.append((V3(u,0,-196.2),2.6+sin(u)*0.28,4.7+cos(u)*0.65))
            }
        }
        for z: Float in [-493,-456,-393,-362,-326,-293,-265,-236,-215] {
            post(216.2,z,1,0)
            if abs(z+362)>8 { post(252.6,z,-1,0) }
            for dz: Float in [0,9,17] {
                let v = z+dz
                if abs(v+423)<22 || abs(v+312)<6 || v > -207 { continue }
                evergreens.append((V3(204.4,0,v),2.52,5.4+sin(v)*0.72))
            }
        }
        for (z0,z1) in [(Float(-490),Float(-446)),(-399,-369),(-353,-320),(-301,-211)] {
            box(233.28,234.54,0.05,0.27,z0,z1,.concrete,solid:false)
            box(233.38,234.44,0.27,0.83,z0+0.6,z1-0.6,.clippedHedge,solid:false)
        }
        for (a,b) in [(P2(650,-199),P2(679,-318)),(P2(681,-332),P2(718,-479)),(P2(742,-479),P2(707,-337))] {
            stripe(a,b,4.2,0.078,.walkBrick)
            for i in 0..<9 {
                let q = a+(b-a)*(Float(i)+0.2)/9
                let offset: Float = a.x > 730 ? 3.6 : -3.6
                evergreens.append((V3(q.x+offset,0,q.y),3.24,6.9+cos(q.y)*0.7))
                if i%3==0 { post(q.x-offset*0.45,q.y,-offset,0) }
            }
        }
        for x: Float in [294,407,535] {
            for d: Float in [-1.25,1.25] { box(x+d-0.06,x+d+0.06,0,2.55,-194.25,-194.13,.steel) }
            box(x-1.51,x+1.51,1.38,2.59,-194.22,-194.11,.mastBlue,solid:false)
            sign("東京ビッグサイト 東展示棟 →",x,1.99,-194.08,yaw:0,width:2.93,height:0.51)
        }
    }

    private func addDistrict(_ district: [String: Any]) {
        func outline(_ row: [NSNumber], from i: Int) -> [P2] {
            stride(from:i,to:row.count-1,by:2).map { P2(row[$0].floatValue,row[$0+1].floatValue) }
        }
        for entry in district["buildings"] as? [[NSNumber]] ?? [] where entry.count >= 8 {
            let h = entry[0].floatValue, style = entry[1].intValue, ring = outline(entry,from:2)
            let mat: Mat = style == 2 ? .skylineBalcony : style == 1 ? .cityGlass : .cityConcrete
            prism(ring,0,h,mat)
            let lo = ring.reduce(ring[0],simd_min), hi = ring.reduce(ring[0],simd_max)
            if h < 9 || min(hi.x-lo.x,hi.y-lo.y) < 16 { continue }
            prism(ring,h,h+0.34,.southRoofSkin,solid:false)
            let middle = (lo+hi)*0.5
            if Poly.contains(ring,middle) && Poly.edgeDistance(ring,middle)>5.8 {
                box(middle.x-4.5,middle.x+4.5,h+0.34,h+2.55,middle.y-2.7,middle.y+2.7,.wallPanel,solid:false)
                box(middle.x-4.62,middle.x+4.62,h+2.55,h+2.81,middle.y-2.82,middle.y+2.82,.steel,solid:false)
            }
        }
        for road in district["roads"] as? [[NSNumber]] ?? [] where road.count >= 6 {
            overlay(outline(road,from:0),.asphalt,y:0.015,t:0.027)
        }
    }

    private func preventionCentre() {
        let footprint = [P2(300,-512),P2(306,-512),P2(306,-499),P2(327,-499),P2(327,-482),
                         P2(398,-482),P2(398,-544),P2(300,-544)]
        prism(footprint,0,13.6,.wallPanel)
        prism(footprint,13.6,14.09,.concrete,solid:false)
        for (x,end,z) in [(Float(327),Float(398),Float(-482)),(306,327,-499)] {
            box(x,end,0.34,4.92,z,z+0.18,.stationGlazing,solid:false)
            box(x,end,6.12,9.09,z,z+0.16,.darkGlass,solid:false)
            box(x-0.25,end+0.25,5,5.48,z-0.15,z+3.9,.canopy,solid:false)
            for u in stride(from:x+0.7,to:end,by:3.5) {
                box(u-0.11,u+0.11,0,10.3,z+0.16,z+0.38,.steel,solid:false)
            }
            for u in stride(from:x+1.3,to:end,by:8.4) {
                box(u-0.15,u+0.15,0,5,z+3.3,z+3.6,.concrete)
            }
        }
        box(328,397,14.09,14.37,-539,-486,.gardenLawn,solid:false)
        box(329,397,14.37,14.42,-494,-492,.path,solid:false)
        box(308,324,14.09,16.73,-539,-518,.wallPanel,solid:false)
        box(324,345,0.02,0.065,-479,-445,.promenadeStone,solid:false)
        box(303,326.95,0,5,-498,-482,.parkPane)
        box(303,327,5,5.48,-499,-478.15,.canopy,solid:false)
        box(316.6,346.3,5.48,7.29,-482.1,-479.1,.wallPanel,solid:false)
        for u: Float in [305.2,311.9,318.6,325.3] {
            box(u-0.13,u+0.13,0,5.08,-478.96,-478.7,.concrete)
        }
        for i in 0..<10 {
            let u = 317.3+Float(i)*2.91
            box(u-0.075,u+0.075,0,4.94,-482.06,-481.57,.dark,solid:false)
            box(u,u+2.86,2.94,3.1,-481.87,-481.57,.dark,solid:false)
            box(u,u+2.86,1.33,1.52,-481.57,-481.55,.rescueWhite,solid:false)
        }
        box(327,337.1,0,3.32,-482,-479.34,.parkPane)
        box(326.91,337.19,3.32,3.55,-482,-479.17,.dark,solid:false)
        for i in 0...6 {
            let x = 327+Float(i)*1.68
            box(x-0.046,x+0.046,0,3.32,-479.4,-479.24,.steel,solid:false)
        }
        box(327,337.1,1.16,1.31,-479.32,-479.28,.rescueWhite,solid:false)
        for u: Float in [324.1,336.7,339.81] {
            box(u-0.52,u+0.52,0.08,0.45,-476.32,-475.28,.concrete)
            box(u-0.43,u+0.43,0.45,0.88,-476.23,-475.37,.clippedHedge,solid:false)
        }
        box(319.6,344.4,5.54,7.23,-479.15,-478.97,.mastBlue,solid:false)
        sign("そなエリア東京",332,6.4,-478.94,yaw:0,width:13.62,height:1.46)
        for i in 0..<6 {
            let x = 318.5+Float(i)*5.1
            box(x-0.58,x+0.58,4.95,5.03,-480.9,-480.08,.light,solid:false)
        }
        func mast(_ radius: Float, _ base: Float, _ top: Float, _ material: Mat) {
            let ring = (0..<18).map { i -> P2 in
                let a = Float(i)*Float.pi/9
                return P2(313+radius*cos(a),-495+radius*sin(a))
            }
            prism(ring,base,top,material,solid:base == 0)
        }
        mast(2.52,0,28,.rescueWhite)
        mast(2.06,28,70.4,.rescueWhite)
        for h: Float in [43,52,58,63.2,68.7] {
            mast(3.72,h,h+0.29,.steel)
            mast(3.72,h+1.13,h+1.23,.concrete)
            for i in 0..<12 {
                let a = Float(i)*Float.pi/6
                let u = 313+cos(a)*3.6, v = -495+sin(a)*3.6
                box(u-0.05,u+0.05,h+0.25,h+1.22,v-0.05,v+0.05,.canopy,solid:false)
                if i%3==1 { box(u-0.32,u+0.32,h+0.28,h+2.62,v-0.32,v+0.32,.wallPanel,solid:false) }
            }
        }
        mast(0.19,70.4,74,.steel)
        mast(0.24,73.84,74.14,.rescueOrange)
        for i in 0..<12 {
            let x = 349+Float(i)*7.25
            evergreens.append((V3(x,0,-464+sin(x)),2.92+sin(x)*0.5,6.58+cos(x)))
        }
        for z: Float in [-512,-530] {
            box(336,386,14.38,14.49,z-1.3,z+1.3,.path,solid:false)
            for i in 0..<9 {
                let x = 338.2+Float(i)*5.6
                box(x-1.22,x+1.22,14.37,14.88,z-4,z-1.91,.concrete,solid:false)
                evergreens.append((V3(x,14.83,z-3),1.86,2.89+cos(x)*0.71))
            }
        }
        box(359,361.8,14.38,14.5,-537,-493,.path,solid:false)
        for z: Float in [-539,-486] {
            for i in 0...23 {
                let x = 328+Float(i)*3
                box(x-0.046,x+0.046,14.1,15.47,z-0.046,z+0.046,.steel,solid:false)
            }
            box(328,397,15.39,15.49,z-0.061,z+0.061,.steel,solid:false)
        }
    }

    private func parkEntrancePlaza() {
        let centre = P2(332,-438)
        func circle(_ radius: Float) -> [P2] {
            (0..<40).map { i in
                let a = Float(i)*Float.pi/20
                return centre + P2(cos(a),sin(a))*radius
            }
        }
        overlay(Poly.rect(310,353,-452,-425),.parkPavers,y:0.08,t:0.013)
        overlay(circle(11.9),.concrete,y:0.093,t:0.008)
        overlay(circle(11.4),.parkSand,y:0.101,t:0.008)
        overlay(circle(7.4),.bridgeMetal,y:0.109,t:0.006)
        overlay(circle(7.19),.promenadeStone,y:0.115,t:0.006)
        for i in 0..<18 {
            let a = Float(i)*Float.pi/9, d = P2(cos(a),sin(a))
            let p = centre + d*5.33
            ribbons.append(Ribbon(line:[centre+d*1.9,centre+d*7],width:0.047,y:0.125,thickness:0,mat:.steel))
            box(p.x-0.18,p.x+0.18,0.12,0.144,p.y-0.18,p.y+0.18,.annexGrate,solid:false)
        }
        overlay(Poly.rect(330,334,-440,-436),.annexGrate,y:0.12,t:0.009)
        for z: Float in [-450,-427] {
            for x: Float in [276,289,302,359,372,385,398,411,424,437,450,463] {
                box(x-3.76,x+3.76,0.04,0.22,z-2.04,z+2.04,.concrete,solid:false)
                box(x-3.65,x+3.65,0.22,0.37,z-1.94,z+1.94,.southPlanting,solid:false)
                evergreens.append((V3(x,0.3,z),4.06+cos(x)*0.46,8.7+sin(x)))
            }
        }
        for x: Float in [301,361,387,413,439] {
            for z: Float in [-444,-430] {
                box(x-1.33,x+1.33,0.4,0.5,z-0.29,z+0.29,.planterSlat)
                for u: Float in [-1.12,1.12] { box(x+u-0.06,x+u+0.06,0,0.41,z-0.22,z+0.22,.steel,solid:false) }
                box(x+3.21,x+3.34,0,4.2,z-0.065,z+0.065,.steel)
                box(x+3.06,x+3.49,4.18,4.38,z-0.215,z+0.215,.light,solid:false)
                box(x+2.95,x+3.6,4.38,4.49,z-0.325,z+0.325,.steel,solid:false)
            }
        }
        for x: Float in [283,370] {
            let z: Float = -413.1
            box(x-0.66,x+31.5,0.04,0.11,z-2.1,z+2.1,.parkPavers,solid:false)
            for i in 0...8 {
                let u = x+Float(i)*3.86
                for s: Float in [-1,1] {
                    let v = z+s*1.68
                    box(u-0.1,u+0.1,0,2.71,v-0.1,v+0.1,.canopy)
                    beams.append(Beam(p0:V3(u,2.71,v),p1:V3(u,3.61,z),width:0.13,height:0.16,mat:.steel))
                }
                if i == 8 { continue }
                box(u+0.8,u+3.18,0.41,0.53,z-0.33,z+0.33,.planterSlat)
                for dx: Float in [0.95,2.96] { box(u+dx-0.08,u+dx+0.08,0,0.42,z-0.25,z+0.25,.steel,solid:false) }
            }
            for i in -6...6 {
                let v = z+Float(i)*0.29, h = 3.68-abs(v-z)*0.54
                box(x-0.29,x+31.16,h-0.08,h+0.05,v-0.095,v+0.095,.cedar,solid:false)
            }
        }
        for x: Float in [320.6,343.4] {
            box(x-1.3,x+1.3,0,0.49,-474,-453,.concrete)
            box(x-1.16,x+1.16,0.49,0.72,-473.84,-453.16,.clippedHedge,solid:false)
            for i in 0..<6 {
                evergreens.append((V3(x,0.63,-455-Float(i)*3.18),1.12,1.33+sin(x+Float(i))*0.23))
            }
        }
        box(331.82,332.18,0.084,0.103,-478,-452,.warningStuds,solid:false)
        for x: Float in [325,339] {
            box(x-1,x+1,0.11,2.8,-467.14,-466.97,.mastBlue)
            box(x-1,x+1,0.64,1.97,-466.97,-466.93,.canopy,solid:false)
            sign("そなエリア東京",x,2.38,-466.92,yaw:0,width:1.82,height:0.37)
            sign("防災体験学習施設",x,1.45,-466.89,yaw:0,width:1.79,height:0.28)
        }
    }

    private func helicopterApron() {
        let pad = P2(590,-435)
        func circle(_ radius: Float) -> [P2] {
            (0..<48).map { i in
                let t = Float(i)*Float.pi/24
                return pad+P2(cos(t),sin(t))*radius
            }
        }
        let edge = [P2(516,-494),P2(516,-524),P2(521,-533),P2(532,-537),P2(639,-537),P2(661,-528),
                    P2(678,-511),P2(682,-490),P2(682,-424),P2(675,-416),P2(648,-416),P2(640,-423),
                    P2(640,-486),P2(635,-490),P2(605,-490),P2(603,-456),P2(577,-456),P2(575,-490),P2(522,-490)]
        overlay(edge,.lotAsphalt,y:0.053,t:0.029)
        for (a,b) in zip(edge,edge.dropFirst()+[edge[0]]) {
            let d = simd_normalize(b-a), offset = P2(-d.y,d.x)*2.16
            ribbons.append(Ribbon(line:[a+offset,b+offset],width:0.32,y:0.091,thickness:0,mat:.rescueWhite))
        }
        overlay(circle(25.8),.lotAsphalt,y:0.055,t:0.032)
        overlay(circle(19.8),.rescueWhite,y:0.087,t:0.006)
        overlay(circle(19.3),.lotAsphalt,y:0.093,t:0.006)
        for x: Float in [584.7,593.3] {
            overlay(Poly.rect(x,x+2,-443,-427),.rescueWhite,y:0.1,t:0.005)
        }
        overlay(Poly.rect(586.7,593.3,-436,-434),.rescueWhite,y:0.1,t:0.005)
        let bars = [(0,0,1,0),(1,0,1,1),(1,1,1,2),(0,2,1,2),(0,1,0,2),(0,0,0,1),(0,1,1,1)]
        let bays = [P2(535,-515),P2(572,-515),P2(608,-515),P2(643,-515),P2(661,-491),P2(661,-465),P2(661,-438)]
        for (i,mark) in [6,91,79,102,109,125,7].enumerated() {
            for (k,b) in bars.enumerated() where mark & (1 << k) != 0 {
                func point(_ x: Int, _ z: Int) -> P2 { bays[i]+P2(Float(x)*2.3-1.15,Float(z)*2.4-2.4) }
                ribbons.append(Ribbon(line:[point(b.0,b.1),point(b.2,b.3)],width:0.51,y:0.093,thickness:0,mat:.rescueWhite))
            }
        }
        for i in 0..<12 {
            let t = Float(i)*Float.pi/6, p = pad+P2(cos(t),sin(t))*23
            box(p.x-0.18,p.x+0.18,0.087,0.19,p.y-0.18,p.y+0.18,.safetyYellow,solid:false)
        }
        for i in 0..<18 {
            let x = 489+Float(i)*11
            evergreens.append((V3(x,0,-546.5+cos(x)),3.47,6.1+sin(x)))
        }
    }

    private func parkTerraces() {
        let a = P2(456.5,-204), b = P2(534,-338)
        let d = simd_normalize(b-a), side = P2(-d.y,d.x)
        func ribbon(_ offset: Float, _ width: Float, _ mat: Mat, _ y: Float) {
            ribbons.append(Ribbon(line:[a+side*offset,b+side*offset],width:width,y:y,thickness:0,mat:mat))
        }
        ribbon(0,48,.parkPavers,0.069)
        ribbon(0,6.4,.promenadeBrick,0.087)
        for s: Float in [-1,1] {
            ribbon(9.3*s,0.78,.promenadeStone,0.081)
            ribbon(22.6*s,1.36,.promenadeStone,0.082)
        }
        for i in 0..<5 {
            let start = Float(i)*31.6+1.22
            let p = a+d*start
            ribbons.append(Ribbon(line:[p-side*25,p+side*25],width:3.7,y:0.091,thickness:0,mat:.concrete))
            for s: Float in [-1,1] {
                let q = p+side*(24.68*s)
                overlay([q+d*3,q+d*26,q+d*26+side*s*1.35,q+d*3+side*s*1.35],.clippedHedge,y:0.1,t:0.48)
            }
        }
        for z: Float in [-376,-261] {
            let start: Float = z == -376 ? 529 : 546
            for i in 0..<9 {
                let x = start+Float(i)*6.2
                evergreens.append((V3(x,0,z+sin(x)*2),2.7+cos(x),5.5+cos(x)))
            }
        }
        for x: Float in [416,425,434,443] {
            for z: Float in [-505,-497,-489] {
                let d: Float = 1.75
                if x == 443 && z != -489 { continue }
                for dx in [-d,d] {
                    for dz in [-d,d] {
                        box(x+dx-0.04,x+dx+0.04,0,2.38,z+dz-0.04,z+dz+0.04,.steel)
                        beams.append(Beam(p0:V3(x+dx,2.38,z+dz),p1:V3(x,3.57,z),width:0.09,height:0.09,mat:.steel))
                    }
                }
                box(x-1.91,x+1.91,2.18,2.39,z-1.91,z+1.91,.canopy,solid:false)
                frusta.append(Frustum(cx:x,cz:z,y0:2.39,half0:1.91,y1:3.57,half1:0.07,mat:.rescueWhite))
                box(x-1.25,x+1.25,0.73,0.81,z-0.46,z+0.46,.planterSlat)
                for dx: Float in [-1.02,1.02] { box(x+dx-0.035,x+dx+0.035,0,0.73,z-0.42,z+0.42,.steel,solid:false) }
                for dz: Float in [-1,1] { box(x-1.25,x+1.25,0.44,0.52,z+dz-0.19,z+dz+0.19,.planterSlat) }
            }
        }
    }

    private func preventionPark() {
        preventionCentre()
        parkEntrancePlaza()
        helicopterApron()
        parkTerraces()
        let track = [P2(286,-277),P2(294,-232),P2(334,-211),P2(450,-211),P2(534,-218),P2(593,-237),
                     P2(628,-303),P2(652,-384),P2(628,-372),P2(609,-372),P2(551,-363),P2(505,-386),P2(469,-432),P2(468,-458),P2(454,-475),P2(407,-475)]
        ribbons.append(Ribbon(line:track,width:4,y:0.075,thickness:0,mat:.parkSand))
        for (a,b) in zip(track,track.dropFirst()) {
            let n = Int(simd_distance(a,b)/8.6)
            let side = simd_normalize(P2(a.y-b.y,b.x-a.x))
            for j in 0..<n {
                let q = a+(b-a)*(Float(j)+0.5)/Float(n)+side*(5.4+cos(Float(j)))
                let r = q+side*4.7+(b-a)/Float(n)*0.5
                if q.x>475 && q.y < -369 { continue }
                if q.x>412 && q.x<447 && q.y < -468 { continue }
                evergreens.append((V3(q.x,0,q.y),3.1+sin(q.x)*0.3,5.8+cos(q.y)*0.9))
                if j%3 != 1 { evergreens.append((V3(r.x,0,r.y),3.9+cos(r.y)*0.5,7.1+sin(r.x))) }
            }
        }
        for x: Float in [322,374,436,492] {
            overlay(Poly.rect(x-4,x+4,-217,-212),.path,y:0.04,t:0.025)
            for dx: Float in [-1.3,1.3] {
                box(x+dx-1,x+dx+1,0.45,0.55,-215.4,-214.85,.planterSlat)
                box(x+dx-1,x+dx+1,0.55,0.94,-215.45,-215.36,.planterSlat,solid:false)
                for u: Float in [-0.74,0.74] {
                    box(x+dx+u-0.06,x+dx+u+0.06,0.06,0.45,-215.38,-214.87,.dark,solid:false)
                }
            }
        }
        overlay(Poly.rect(277,651,-886,-658),.walkBrick,y:0.008,t:0.016)
        for x: Float in [293,402,556] {
            let w: Float = x==402 ? 98 : 60
            box(x-6,x+w+7,0,8.1,-685,-670,.cityConcrete)
            box(x-6.4,x+w+7.4,8.1,8.7,-685.4,-669.6,.canopy,solid:false)
            box(x,x+w,3.3,3.74,-670,-666,.steel,solid:false)
            for i in 0..<Int(w/5) {
                let u = x+Float(i)*5
                box(u,u+0.25,0,3.3,-666.8,-666.5,.canopy)
            }
        }
        ribbons.append(Ribbon(line:[P2(274,-752),P2(654,-752)],width:13,y:0.034,thickness:0,mat:.asphalt))
        ribbons.append(Ribbon(line:[P2(274,-752),P2(654,-752)],width:0.24,y:0.044,thickness:0,mat:.lotStripe))
        for i in 0..<16 {
            let u = 278+Float(i)*22
            for v: Float in [-662,-762] {
                evergreens.append((V3(u,0,v),4+sin(u)*0.3,7.3+cos(u)))
                evergreens.append((V3(u+11,0,v),3.6+cos(u)*0.3,6.9+sin(u)))
            }
        }
        for (x,z) in [(Float(462),Float(-335)),(541,-266),(459,-454),(620,-367),(393,-421.5)] {
            overlay(Poly.rect(x-6,x+6,z-3,z+3),.walkBrick,y:0.08,t:0.012)
            for u: Float in [-5.2,0,5.2] {
                for v: Float in [-1.9,1.9] {
                    box(x+u-0.1,x+u+0.1,0,2.86,z+v-0.1,z+v+0.1,.steel)
                }
            }
            box(x-6,x+6,2.84,3.03,z-2.75,z+2.75,.canopy,solid:false)
            for u: Float in [-2.6,2.6] {
                box(x+u-1.76,x+u+1.76,0.39,0.58,z-0.31,z+0.31,.planterSlat)
                for a: Float in [-1.42,1.42] {
                    box(x+u+a-0.07,x+u+a+0.07,0.09,0.39,z-0.25,z+0.25,.dark,solid:false)
                }
            }
        }
        let connectors = [[P2(446,-298),P2(462,-335),P2(504,-383),P2(505,-492)],
                          [P2(427,-420),P2(459,-454),P2(502,-454),P2(530,-452),P2(555,-442)],
                          [P2(434,-295),P2(523,-271),P2(541,-266),P2(593,-237)],
                          [P2(392,-426),P2(432,-422),P2(480,-403),P2(508,-373),P2(620,-367),P2(645,-367)]]
        for line in connectors {
            ribbons.append(Ribbon(line:line,width:3.4,y:0.079,thickness:0,mat:.path))
            for (a,b) in zip(line,line.dropFirst()) {
                let n = Int(simd_distance(a,b)/19)
                for i in 0..<n {
                    let q = a+(b-a)*(Float(i)+0.5)/Float(n)+simd_normalize(P2(a.y-b.y,b.x-a.x))*2.38
                    box(q.x-0.07,q.x+0.07,0,3.1,q.y-0.07,q.y+0.07,.yumePost)
                    box(q.x-0.23,q.x+0.23,3.1,3.37,q.y-0.23,q.y+0.23,.light,solid:false)
                    box(q.x-0.26,q.x+0.26,3.37,3.52,q.y-0.26,q.y+0.26,.yumePost,solid:false)
                }
            }
        }
        for z: Float in [-536,-445,-404,-270,-241] {
            let x: Float = z < -507 ? 278 : 264
            for d: Float in [-1,1] { box(x-0.06,x+0.06,0,2.3,z+d-0.06,z+d+0.06,.steel) }
            box(x-0.06,x+0.06,0.73,2.3,z-1.1,z+1.1,.teal,solid:false)
            sign("東京臨海広域防災公園",x-0.08,1.54,z,yaw:-.pi/2,width:2.06,height:0.48)
        }
    }
}

extension World {
    private func westPromenadeWorks() {
        let yard: [P2] = [P2(-101,-436),P2(-40,-436),P2(-38,-551),P2(-160,-551),P2(-160,-493),
                          P2(-143,-493),P2(-131,-490),P2(-119,-483),P2(-110,-473),P2(-104,-460)]
        let opening = [P2(-85,-436),P2(-76,-436)]
        let boundary = [yard[0]] + opening + Array(yard.dropFirst()) + [yard[0]]
        func part(_ x0:Float,_ x1:Float,_ y0:Float,_ y1:Float,_ z0:Float,_ z1:Float,_ mat:Mat) {
            box(x0,x1,y0,y1,z0,z1,mat,solid:false)
        }
        func bar(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:mat))
        }
        overlay(yard,.parkSand,y:0.078,t:0.018)
        overlay(Poly.rect(-104,-38,-435.95,-417.3),.promenadeBrick,y:0.075,t:0.012)
        for x in stride(from:Float(-101),through:-40,by:8) {
            part(x,x+0.17,0.087,0.097,-435.9,-417.3,.parkPavers)
        }
        for z:Float in [-434,-426,-418] {
            part(-104,-38,0.087,0.095,z,z+0.17,.parkPavers)
        }
        for (i,a) in boundary.dropLast().enumerated() {
            let b = boundary[i+1], delta = b-a
            let side = simd_normalize(P2(-delta.y,delta.x))*0.082
            let fence = [a+side,b+side,b-side,a-side]
            if i==1 {
                solids.append(Solid(pts:Poly.normalized(fence),y0:0,y1:2.31))
                continue
            }
            prism(fence,0,2.94,.wallPanel)
            prism(fence,2.94,2.99,.steel,solid:false)
            let n = max(1,Int((simd_length(delta)/2.75).rounded()))
            for j in 0..<n {
                let p = a+delta*(Float(j)/Float(n))
                part(p.x-0.084,p.x+0.084,0.06,2.98,p.y-0.092,p.y+0.092,.canopy)
                if j%2==0 {
                    let end = p-side*18
                    bar(V3(p.x,2.28,p.y),V3(end.x,0.13,end.y),0.059,0.059,.steel)
                }
            }
        }
        for i in 0..<12 {
            let x = -85+0.75*Float(i)
            for y:Float in [0.22,1.22] {
                bar(V3(x,y,-435.95),V3(x+0.75,y+1,-435.95),0.062,0.064,.steel)
                bar(V3(x+0.75,y,-436.02),V3(x,y+1,-436.02),0.062,0.064,.steel)
            }
            if i%3==0 {
                part(x-0.066,x+0.066,0.12,2.3,-436.08,-435.92,.steel)
                part(x-0.105,x+0.105,0.09,0.29,-436.14,-435.86,.dark)
            }
        }
        for x:Float in [-85,-76] {
            part(x-0.084,x+0.084,0,4.96,-436.11,-435.89,.dark)
            part(x-0.13,x+0.13,0.07,1.09,-436.2,-435.8,.safetyYellow)
        }
        bar(V3(-85,4.84,-436),V3(-80.5,4.59,-436),0.046,0.046,.dark)
        bar(V3(-80.5,4.59,-436),V3(-76,4.84,-436),0.046,0.046,.dark)
        for x: Float in [-83.6,-80.5,-77.4] {
            let y = 4.59+abs(x+80.5)*0.055
            part(x-0.18,x+0.18,y-0.28,y,-436.05,-435.95,.safetyYellow)
        }
        sign("工事中  立入禁止",-87.25,1.66,-435.89,yaw:0,width:3.12,height:0.65)
        sign("国際展示場駅 →",-60.8,1.69,-435.89,yaw:0,width:4.21,height:0.84)
        for x:Float in [-95,-69,-53,-44] {
            part(x-1.44,x+1.44,0.08,0.44,-435.39,-434.09,.concrete)
            part(x-1.35,x+1.35,0.44,1.04,-435.3,-434.18,.clippedHedge)
        }
        for i in 0..<11 {
            let z = -540+Float(i)*8.7
            evergreens.append((V3(-22,0,z),3.1+sin(z)*0.35,6.7+cos(z)))
            if i==6 { continue }
            box(-31.3,-29.9,0.07,0.35,z-2.4,z+2.4,.concrete)
            part(-31.22,-29.98,0.35,0.85,z-2.32,z+2.32,.clippedHedge)
        }
        overlay(Poly.rect(-86,-75,-513,-436.23),.lotAsphalt,y:0.097,t:0.016)
        overlay(Poly.rect(-156,-86,-513,-503),.lotAsphalt,y:0.097,t:0.016)
        for z:Float in [-477,-500] {
            for i in 0...7 {
                let x = -73+Float(i)*3.5
                part(x-1.55,x+1.55,0.18,0.95,z-0.13,z+0.13,.rescueOrange)
                part(x-1.73,x-1.39,0.09,1.12,z-0.36,z+0.36,.concrete)
            }
        }
        for i in 0..<6 {
            let x = -151+Float(i)*10
            for level in 0...1 {
                let y = 0.14+Float(level)*2.96
                part(x,x+9.88,y,y+2.79,-548,-542,.wallPanel)
                part(x-0.07,x+9.95,y+2.79,y+2.96,-548.08,-541.83,.mastBlue)
                for dx:Float in [0.72,3.56,6.4] {
                    part(x+dx,x+dx+2.32,y+0.97,y+2.23,-542,-541.92,.parkPane)
                    part(x+dx+1.14,x+dx+1.19,y+0.97,y+2.23,-541.92,-541.87,.steel)
                }
            }
        }
        for i in 0..<5 {
            let x = -113+Float(i)*13
            for j in 0..<4 {
                let z = -537+Float(j)*3.5
                part(x,x+10.4,0.1,0.86,z,z+2.96,j%3==0 ? .dark : .steel)
                for offset:Float in [1.15,8.34] {
                    part(x+offset,x+offset+0.26,0.86,0.93,z,z+2.96,.wood)
                }
            }
        }
        for (x,z,y) in [(Float(-60),Float(-454),Float(2.9)),(-56,-465,2.1),(-68,-490,3.1),(-128,-525,2.5),(-143,-533,1.7)] {
            func point(_ k:Int,_ inner:Bool) -> V3 {
                let a = Float(k%11)*2*Float.pi/11
                let r:Float = (inner ? 1.83 : 5.7)+sin(3*a+x)*0.62
                return V3(x+r*1.33*cos(a),inner ? y : 0.1,z+r*sin(a))
            }
            for k in 0..<11 {
                let p = point(k,true), q = point(k+1,true)
                bridgeFaces.append((point(k,false),p,q,point(k+1,false),.planterSoil))
            }
            let crown = (0..<11).map { i -> P2 in
                let q = point(i,true)
                return P2(q.x,q.z)
            }
            overlay(crown,.planterSoil,y:y-0.07,t:0.07)
        }
        for (x,z) in [(Float(-76),Float(-452)),(-92,-469),(-61,-513),(-140,-514)] {
            for dx:Float in [-1,1] {
                part(x+dx-0.32,x+dx+0.32,0.1,0.89,z-2.17,z+2.17,.dark)
                part(x+dx-0.35,x+dx+0.35,0.36,0.67,z-1.84,z+1.84,.steel)
            }
            part(x-1.41,x+1.41,0.9,1.78,z-2.17,z+0.88,.teal)
            part(x-1.38,x+1.38,1.77,2.39,z-2.17,z-0.6,.teal)
            part(x-1.36,x-0.16,1.78,3.23,z-0.52,z+1.09,.darkGlass)
            part(x-1.47,x-0.09,3.23,3.39,z-0.61,z+1.17,.canopy)
            bar(V3(x+0.48,1.56,z+0.08),V3(x+0.48,4.43,z+2.62),0.49,0.56,.teal)
            bar(V3(x+0.48,4.43,z+2.62),V3(x+0.48,4.82,z+5.47),0.44,0.49,.teal)
            bar(V3(x+0.48,5.1,z+5.37),V3(x+0.48,0.69,z+6.15),0.39,0.43,.teal)
            bar(V3(x+0.48,1.47,z+0.85),V3(x+0.48,4.14,z+3.34),0.13,0.13,.steel)
            part(x-0.32,x+1.27,0.1,0.94,z+5.79,z+6.72,.dark)
            part(x-0.32,x+1.27,0.1,0.28,z+5.21,z+5.79,.steel)
        }
    }
}

extension World {
    private func curbWheel(_ x:Float,_ z:Float,_ side:Float,_ radius:Float) {
        let centre = V3(x,0.065+radius,z)
        let axle = V3(side*0.18,0,0)
        func rim(_ i:Int) -> V3 {
            let a = Float(i%14)*Float.pi/7
            return V3(0,cos(a),sin(a))*radius
        }
        for i in 0..<14 {
            let a = rim(side>0 ? i : i+1), b = rim(side>0 ? i+1 : i)
            let p = centre+a, q = centre+b
            bridgeFaces.append((p-axle,q-axle,q,p,.dark))
            bridgeFaces.append((p,q,centre+b*0.54,centre+a*0.54,.dark))
            bridgeFaces.append((centre+a*0.54,centre+b*0.54,centre+b*0.02,centre+a*0.02,.truss))
        }
    }

    func layoverBus(_ x:Float,_ z:Float,_ board:String,_ paint:Mat) {
        func part(_ a:Float,_ b:Float,_ lo:Float,_ hi:Float,_ c:Float,_ d:Float,_ m:Mat) {
            box(a,b,lo,hi,c,d,m,solid:false)
        }
        box(x-1.23,x+1.23,0.33,1.18,z,z+10.5,.whiteAuto)
        part(x-1.239,x+1.239,0.64,0.89,z-0.017,z+10.52,paint)
        part(x-1.24,x+1.24,0.93,1.06,z-0.018,z+10.53,.rescueOrange)
        part(x-1.21,x+1.21,1.18,2.72,z,z+10.5,.darkGlass)
        part(x-1.23,x+1.23,2.72,3,z,z+10.5,paint)
        part(x-1.04,x+1.04,3,3.24,z+3.1,z+7.8,.wallPanel)
        for i in 0..<4 {
            let a = z+3.52+Float(i)
            part(x-0.76,x+0.76,3.24,3.26,a,a+0.63,.annexGrate)
        }
        part(x-1.06,x+1.06,2.34,2.73,z-0.038,z,.dark)
        sign(board,x,2.54,z-0.057,yaw:.pi,width:1.96,height:0.34)
        for side:Float in [-1,1] {
            let a = x+side*1.21
            for t:Float in [0.16,1.65,3.2,4.7,6.2,7.65,9.26,10.42] {
                part(a-0.033,a+0.033,1.16,2.73,z+t-0.059,z+t+0.059,.dark)
            }
            for t:Float in [2.29,8.03] { curbWheel(x+side*1.275,z+t,side,0.47) }
            let beam = x+side*0.94
            part(beam-0.16,beam+0.16,0.45,0.61,z-0.051,z,.light)
            part(beam-0.11,beam+0.11,0.55,1.14,z+10.52,z+10.57,.red)
            let mirror = x+side*1.46
            part(mirror-0.084,mirror+0.084,1.91,2.36,z-0.21,z-0.05,.dark)
            beams.append(Beam(p0:V3(mirror,2.36,z-0.12),p1:V3(a,2.65,z+0.15),width:0.048,height:0.048,mat:.steel))
        }
        for t:Float in [0.28,4.76] {
            part(x-1.262,x-1.207,0.36,2.58,z+t,z+t+1.29,.dark)
            for v:Float in [0.066,0.697] {
                part(x-1.275,x-1.255,0.5,2.48,z+t+v,z+t+v+0.54,.parkPane)
            }
        }
        sign(board,x-1.27,2.28,z+3.2,yaw:-.pi/2,width:1.98,height:0.35)
        part(x-1.09,x+1.09,1.18,2.6,z+10.5,z+10.57,.darkGlass)
        part(x-0.27,x+0.27,0.46,0.72,z+10.5,z+10.58,.teal)
    }

    private func stationRotary() {
        func part(_ a:Float,_ b:Float,_ lo:Float,_ hi:Float,_ c:Float,_ d:Float,_ m:Mat) {
            box(a,b,lo,hi,c,d,m,solid:false)
        }
        layoverBus(53.17,-502.48,"門19  東京ビッグサイト",.crownGreen)
        layoverBus(53.26,-480.91,"門19  門前仲町",.crownGreen)
        layoverBus(72.71,-486.74,"回送",.teal)
        for x:Float in [62,80.2,94.2] {
            part(x-0.97,x+0.97,0.053,0.19,-505.5,-447.6,.concrete)
            part(x-0.83,x+0.83,0.19,0.21,-504.78,-448.16,.parkPavers)
            for z:Float in [-504.6,-448.6] {
                part(x-0.19,x+0.19,0.2,0.92,z-0.13,z+0.13,.rescueOrange)
                part(x-0.2,x+0.2,0.68,0.77,z-0.15,z+0.15,.rescueWhite)
            }
        }
        for x:Float in [57.1,75.2,85,101.9,112.6,132.7] {
            for j in 0..<8 {
                let z = -504+Float(j)*7
                part(x-0.065,x+0.065,0.067,0.076,z,z+3.12,.lotStripe)
            }
        }
        for z:Float in [-505.62,-484.02,-462.42] {
            part(51.42,51.68,0.055,0.19,z,z+16.02,.concrete)
            part(55.55,55.71,0.065,0.08,z,z+16.02,.lotStripe)
            for d:Float in [0,16.02] {
                part(51.71,55.71,0.065,0.081,z+d,z+d+0.16,.lotStripe)
            }
        }
        for j in 0..<4 {
            let x:Float = 137.15
            let z = -474.2-Float(j)*5.87
            let m:Mat = j==2 ? .whiteAuto : .dark
            box(x-0.87,x+0.87,0.29,0.98,z-2.32,z+2.32,m)
            part(x-0.79,x+0.79,0.98,1.61,z-2.12,z+1.22,.darkGlass)
            part(x-0.83,x+0.83,1.61,1.72,z-2.21,z+1.25,m)
            part(x-0.26,x+0.26,1.72,1.89,z+0.2,z+0.5,.light)
            for side:Float in [-1,1] {
                for t:Float in [-1.58,1.51] { curbWheel(x+side*0.913,z+t,side,0.32) }
                let a = x+side*0.784
                for t:Float in [-2.08,-1.37,0.07,1.18] {
                    part(a-0.033,a+0.033,0.95,1.62,z+t-0.043,z+t+0.043,m)
                }
                part(a-0.14,a+0.14,0.54,0.72,z+2.32,z+2.36,.light)
                part(a-0.103,a+0.103,0.58,0.96,z-2.361,z-2.32,.red)
                let stripe = x+side*0.88
                part(stripe-0.01,stripe+0.01,0.82,0.91,z-2.1,z+2.11,.truss)
            }
        }
        for z:Float in [-489,-483,-477,-471] {
            box(140.55,140.72,0,2.86,z-0.087,z+0.087,.steel)
        }
        part(139.88,143.6,2.86,3.04,-489.98,-470.13,.canopy)
        part(140.82,142.9,2.8,2.86,-489.71,-470.46,.parkPane)
        sign("タクシーのりば",141.85,2.55,-489.14,yaw:.pi,width:2.5,height:0.46)
        for x:Float in [140.67,143.04] {
            part(x-0.055,x+0.055,2.49,2.88,-489.12,-489.02,.steel)
        }
        for x:Float in [119,136,152,169,185] {
            for z:Float in [-408,-380] {
                evergreens.append((V3(x+sin(z),0,z),2.62+sin(x)*0.34,5.29+cos(x)))
            }
        }
    }
}
