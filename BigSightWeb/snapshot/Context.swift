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
