import Foundation
import simd

extension World {
    // Tokyo_Big_Sight_Entrance_Hall_Inside.jpg, both long sides below the
    // catwalk. Use the same quarter bays as the folded sheets in entranceInterior.
    func addEntranceDetails() {
        let bays = Array(stride(from: Float(58.3), through: 138, by: 8.8))
        let limits: [Float] = [50] + bays + [141.9]
        for side: Float in [-1,1] {
            let columnZ: Float = -4.15 + side*11.65
            let seamZ = columnZ-side*1.225
            // Behind the diagonal truss the photograph shows narrow lights
            // in the dark glazing. Use a gasket, steel box and pressure cap
            // as the three parts of the built-up
            // section for each mullion, from the concrete sill to the soffit.
            func jamb(_ x: Float) {
                let sill = World.deck+5.35
                let z = columnZ+side*0.5
                let gasket = columnZ+side*0.553
                let cap = columnZ+side*0.455
                box(x-0.045,x+0.045,sill,13.60,gasket-0.017,gasket+0.017,.pierFrame,solid:false)
                box(x-0.032,x+0.032,sill,13.60,z-0.036,z+0.036,.steel,solid:false)
                box(x-0.024,x+0.024,sill,13.60,cap-0.009,cap+0.009,.shellMetal,solid:false)
            }
            jamb(141.9)
            for (left,right) in zip(limits,limits.dropFirst()) {
                let pitch = (right-left)/4
                for j in 0..<4 {
                    let x = left + Float(j)*pitch
                    let mid = x + pitch/2
                    jamb(x)
                    jamb(mid)
                    // Small return clips at the same joints below the
                    // concrete edge. These vertical steel stems also need
                    // a real footprint to render from the floor.
                    let clipZ = columnZ-side*0.78
                    box(x-0.0325,x+0.0325,9.68,9.85,clipZ-0.0325,clipZ+0.0325,.steel,solid:false)
                    let tipZ = columnZ-side*0.863
                    box(x-0.048,x+0.048,9.664,9.687,tipZ-0.118,tipZ+0.118,.bayTrim,solid:false)
                    // The white sleeve straddles the 84 mm gap between
                    // folded panels. The short ferrules expose a darker end.
                    func sleeve(_ a: Float, _ b: Float, _ diameter: Float, _ mat: Mat) {
                        let p = V3(x+a,10.24,seamZ), q = V3(x+b,10.24,seamZ)
                        beams.append(Beam(p0:p,p1:q,width:diameter,height:diameter,mat:mat))
                    }
                    sleeve(-0.173,0.173,0.144,.portalRod)
                    for end: Float in [-1,1] {
                        sleeve(end*0.171,end*0.188,0.119,.staySocket)
                    }

                    // Cast joints and dark circular sockets on the underside
                    // of the gallery beam, above the recessed outlet strip.
                    let a = columnZ-side*0.79, b = columnZ+side*0.33
                    box(x-0.009,x+0.009,9.792,9.802,min(a,b),max(a,b),.pierFrame,solid:false)
                    let z = columnZ-side*0.53
                    let p = V3(mid,9.805,z), q = V3(mid,9.744,z)
                    beams.append(Beam(p0:p,p1:q,width:0.112,height:0.112,mat:.portalLamp))
                    let rim = (0..<10).map { i -> P2 in
                        let angle = Float(i)*Float.pi/5
                        return P2(mid+0.046*cos(angle),z+0.046*sin(angle))
                    }
                    prism(rim,9.753,9.772,.dark,solid:false)
                }
            }
        }
        // The older photograph shows blue West Hall sleeves on the
        // columns further down the arcade. Keep the existing café and
        // service wraps untouched. Draw the white mark along the curve.
        for x: Float in [93.5,102.3] {
            func band(_ start: Float, _ end: Float, _ lo: Float, _ hi: Float,
                      _ radius: Float, _ mat: Mat) {
                let steps = max(1,Int(ceil((end-start)*9)))
                func point(_ index: Int, _ height: Float) -> V3 {
                    let a = start+(end-start)*Float(index)/Float(steps)
                    return V3(x+radius*cos(a),World.deck+height,7.5-radius*sin(a))
                }
                for i in 0..<steps {
                    bridgeFaces.append((point(i,hi),point(i,lo),point(i+1,lo),point(i+1,hi),mat))
                }
            }
            band(0,2*Float.pi,1.04,3.11,0.411,.mastBlue)
            band(0,2*Float.pi,0.99,1.04,0.411,.teal)
            // Brushed lower jackets and the slender rings above the floor.
            band(0,2*Float.pi,0.08,0.155,0.415,.bayTrim)
            band(0,2*Float.pi,0.155,0.18,0.414,.plazaChrome)
            band(0,2*Float.pi,0.18,0.985,0.41,.southCabinet)
            band(0,2*Float.pi,0.985,0.99,0.412,.steel)
            // 西 on both approaches and toward the open hall.
            for facing: Float in [0,Float.pi/2,.pi] {
                func ink(_ u: Float,_ v: Float,_ lo: Float,_ hi: Float) {
                    band(facing+u/0.416,facing+v/0.416,lo,hi,0.416,.ivory)
                }
                ink(-0.218,0.218,1.705,1.742)
                ink(-0.193,0.193,1.59,1.628)
                ink(-0.193,0.193,1.316,1.354)
                ink(-0.193,-0.155,1.354,1.59)
                ink(0.155,0.193,1.354,1.59)
                ink(-0.08,-0.042,1.628,1.705)
                ink(0.042,0.08,1.628,1.705)
                ink(-0.08,-0.042,1.46,1.59)
                ink(-0.122,-0.067,1.426,1.46)
                ink(0.042,0.08,1.5,1.59)
                ink(0.042,0.133,1.462,1.5)
                ink(-0.25,0.25,1.245,1.257)
            }
        }
        westArcadeLining()
        towerEscalatorGuide()
    }

    // Left side of Tokyo_Big_Sight_Entrance_Hall_Inside.jpg. A dark
    // upright and raked leaflet stands flank the lower escalator. Keep
    // the display inside the column line and east of the rising flight.
    private func towerEscalatorGuide() {
        let d = World.deck
        func piece(_ x: Float,_ y: Float,_ z: Float,_ width: Float,
                   _ height: Float,_ depth: Float,_ mat: Mat) {
            box(x-width/2,x+width/2,d+y,d+y+height,z-depth/2,z+depth/2,mat,solid:false)
        }
        let post: Float = 99.64, rack: Float = 98.48
        // Match the existing 6F–8F overhead route label. The arrow faces
        // the visitor in the hall and points to the right of the upright.
        piece(post,0.07,-16.58,0.83,0.086,0.48,.steel)
        box(post-0.37,post+0.37,d+0.156,d+2.92,-16.692,-16.468,.dark)
        for side: Float in [-1,1] {
            piece(post+0.37*side,0.156,-16.58,0.022,2.766,0.234,.bayTrim)
        }
        piece(post,2.92,-16.58,0.762,0.024,0.235,.steel)
        sign("↗",post,d+2.56,-16.46,yaw:0,width:0.61,height:0.61)
        sign("6F–8F",post,d+2.036,-16.46,yaw:0,width:0.695,height:0.32)
        sign("会 議 棟",post,d+1.69,-16.46,yaw:0,width:0.66,height:0.207)
        sign("Conference Tower",post,d+1.506,-16.46,yaw:0,width:0.68,height:0.117)

        // Two A-frames, four stepped pockets on each. The upper trays sit
        // farther back, leaving the coloured covers visible from the aisle.
        solids.append(Solid(pts:Poly.rect(rack-0.677,rack+0.677,-16.91,-16.19),
                            y0:d+0.07,y1:d+1.59))
        piece(rack+0.4,0.079,-16.55,3.85,0.004,1.47,.columnShade)
        let covers: [Mat] = [.teal,.safetyYellow,.mastBlue,.red,.crownGreen]
        for stand in 0..<2 {
            let x = rack+Float(stand)*0.68-0.34
            for side: Float in [-1,1] {
                let rail = x+side*0.312
                piece(rail,0.073,-16.55,0.052,0.05,0.72,.bayTrim)
                for foot: Float in [-16.88,-16.23] {
                    beams.append(Beam(p0:V3(rail,d+0.12,foot),p1:V3(rail,d+1.58,-16.79),
                                      width:0.028,height:0.028,mat:.portalRod))
                }
            }
            piece(x,1.433,-16.79,0.627,0.155,0.039,.steel)
            sign("館内マップ  Floor Map",x,d+1.51,-16.764,yaw:0,width:0.596,height:0.112)
            for row in 0..<4 {
                let bottom: Float = 0.32+Float(row)*0.274
                let z: Float = -16.315-Float(row)*0.105
                piece(x,bottom,z,0.636,0.024,0.207,.steel)
                for slot in 0..<3 {
                    let px = x+Float(slot-1)*0.195
                    piece(px,bottom+0.024,z,0.184,0.244,0.068,.ivory)
                    let ink = covers[(row*2+slot+stand)%covers.count]
                    piece(px,bottom+0.043,z+0.036,0.172,0.143,0.004,ink)
                    piece(px,bottom+0.218,z+0.036,0.139,0.019,0.004,.dark)
                }
                piece(x,bottom+0.024,z+0.087,0.636,0.072,0.014,.clearPane)
                piece(x,bottom+0.096,z+0.087,0.636,0.012,0.014,.steel)
            }
        }
    }

    // Right edge of Tokyo_Big_Sight_Entrance_Hall_Inside.jpg, behind
    // the blue wraps. Four warm panel courses, a shadowed ceiling joint
    // and two red fittings in the lower courses. Module sizes are estimates.
    private func westArcadeLining() {
        let d = World.deck
        // Keep the existing solid wall between the visitor centre and shop.
        // Stop just inside the end partitions and face the hall at smaller z.
        func trim(_ x0: Float, _ x1: Float, _ low: Float, _ high: Float,
                  _ front: Float, _ back: Float, _ mat: Mat) {
            box(x0,x1,d+low,d+high,front,back,mat,solid:false)
        }
        let start: Float = 82.095, end: Float = 100.905
        trim(start,end,0.071,3.56,12.981,13,.bayTrim)
        trim(start,end,0.082,0.206,12.96,12.981,.steel)
        trim(start,end,3.456,3.476,12.917,12.981,.steel)
        let pitch = (end-start)/12
        for i in 0..<12 {
            let a = start+Float(i)*pitch+0.008
            let b = a+pitch-0.016
            for j in 0..<4 {
                let bottom: Float = 0.22+Float(j)*0.807
                trim(a,b,bottom,bottom+0.792,12.94,12.981,.southCabinet)
            }
        }
        // A flush cabinet interrupts the two lowest rows. Carry the
        // panel joint across its pair of leaves and recess the plinth.
        let cx = start+7.5*pitch
        let half = pitch/2-0.022
        trim(cx-half,cx+half,0.226,1.81,12.93,12.94,.bayTrim)
        for side: Float in [-1,1] {
            let a = cx+side*0.008, b = cx+side*(half-0.014)
            for bottom: Float in [0.24,1.027] {
                trim(min(a,b),max(a,b),bottom,bottom+0.77,12.918,12.93,.southCabinet)
            }
            let x = cx+side*0.197
            let p = V3(x,d+1.164,12.923), q = V3(x,d+1.164,12.899)
            beams.append(Beam(p0:p,p1:q,width:0.153,height:0.153,mat:.staySocket))
            trim(x-0.046,x+0.046,1.118,1.21,12.883,12.899,.red)
            let handle = cx+side*0.066
            trim(handle-0.011,handle+0.011,0.812,0.967,12.895,12.918,.steel)
        }
        // Small recessed lamps between the last strip-light row and the
        // wall. The narrow dark annulus remains visible from the aisle.
        for i in 0..<6 {
            let x = start+Float(2*i+1)*pitch
            func disc(_ radius: Float, _ low: Float, _ high: Float, _ mat: Mat) {
                let ring = (0..<16).map { j -> P2 in
                    let angle = Float(j)*Float.pi/8
                    return P2(x+radius*cos(angle),12.425+radius*sin(angle))
                }
                prism(ring,d+low,d+high,mat,solid:false)
            }
            disc(0.133,3.538,3.56,.bayTrim)
            disc(0.093,3.53,3.538,.southGlow)
        }
    }
}

extension World {
    // Station photograph img-index-08.jpg. The projecting glass caps return
    // around the pier corners. Every third band carries a deeper landing.
    // towerPier() is translated by 0.8 m before these details are added.
    func addTowerPierDetails() {
        addPlazaRefinements()
        let d = World.deck
        for sx: Float in [-1,1] {
            for sz: Float in [-1,1] {
                let centre = P2(0.8+sx*23.5,sz*23.5)
                if sz < 0 {
                    stationPierFittings(centre)
                }
                for u: Float in [-1,1] {
                    for v: Float in [-1,1] {
                        // The two perpendicular caps both end at 7.70 m.
                        // Fill only the exposed square, keeping the existing
                        // horizontal surfaces free of coincident triangles.
                        func corner(_ inside: Float,_ outside: Float,
                                    _ low: Float,_ high: Float,_ mat: Mat) {
                            let a = centre+P2(u,v)*inside
                            let b = centre+P2(u,v)*outside
                            box(min(a.x,b.x),max(a.x,b.x),low,high,
                                min(a.y,b.y),max(a.y,b.y),mat,solid:false)
                        }
                        // Narrow black seal between the two orthogonal panes.
                        // Its inner edges meet the last mullion on each face.
                        corner(7.666,7.735,d,TowerPierGrid.top-0.55,.pierFrame)
                        // The continuous coping closes row 22.
                        for row in 0..<22 {
                            let y = d+Float(row)*TowerPierGrid.pitch
                            corner(7.70,7.85,y-0.046,y+0.039,.shellMetal)
                            if row%3 == 2 {
                                // Stop beyond the ends of the two projecting
                                // brackets, each of which extends to 7.72 m.
                                corner(7.72,7.99,y-0.16,y-0.06,.pierFrame)
                                corner(7.72,7.87,y-0.06,y-0.046,.steel)
                            }
                        }
                    }
                }

                // The darker underside behind the projecting aluminium edge
                // is visible from the walkway between the two station piers.
                // Clip the low return at the east-facing lift vestibule.
                for normal in [P2(-1,0),P2(1,0),P2(0,-1),P2(0,1)] {
                    let along = P2(abs(normal.y),abs(normal.x))
                    for row in stride(from:2,through:20,by:3) {
                        let y = d+Float(row)*TowerPierGrid.pitch
                        for j in -3..<3 {
                            let left = Float(j)*2.55+0.07
                            let right = Float(j+1)*2.55-0.07
                            let door = -1.1*sz
                            if normal.x == 1 && row == 2 && left < door+1.9 && right > door-1.9 { continue }
                            let a = centre+along*left+normal*7.70
                            let b = centre+along*right+normal*7.94
                            box(min(a.x,b.x),max(a.x,b.x),y-0.19,y-0.16,
                                min(a.y,b.y),max(a.y,b.y),.westDuct,solid:false)
                        }
                        // Model the small fasteners only on the three nearest
                        // levels. Leave the station-side sign face untouched.
                        if row > 8 { continue }
                        for j in -3...3 {
                            let offset = Float(j)*2.55
                            if row == 5 && j == 0 && normal.y == -1 && sz < 0 && sx > 0 { continue }
                            if normal.x == 1 && row == 2 && abs(offset+1.1*sz)<2.06 { continue }
                            let p = centre+along*offset
                            let a = p+normal*8.045, b = p+normal*8.078
                            beams.append(Beam(p0:V3(a.x,y-0.078,a.y),p1:V3(b.x,y-0.078,b.y),
                                              width:0.072,height:0.072,mat:.staySocket))
                        }
                    }
                }
            }
        }
    }

    // Photos 08 and 10 show the same three tilted fittings above row
    // eight on both station piers, including the one with the tenant board.
    private func stationPierFittings(_ centre: P2) {
        // Four pale slots on dark mounts behind the glass. In photo 10
        // the interval is about 110 px against 180 px between the primary
        // uprights (5.10 m). Seat them on the existing lower guardrail.
        let fifth = World.deck + 5*TowerPierGrid.pitch
        for offset: Float in [-4.65,-1.55,1.55,4.65] {
            let x = centre.x+offset
            box(x-0.16,x+0.16,fifth+0.41,fifth+0.60,
                centre.y-7.32,centre.y-7.18,.dark,solid:false)
            box(x-0.104,x+0.104,fifth+0.465,fifth+0.535,
                centre.y-7.33,centre.y-7.32,.shellMetal,solid:false)
        }
        if centre.x > 0 {
            // The two dark clips over the front board in 08 and 10
            // are a third of a panel width apart, below the pale slots.
            for offset: Float in [-0.81,0.81] {
                let x = centre.x+offset
                box(x-0.06,x+0.06,fifth,fifth+0.10,
                    centre.y-8.05,centre.y-7.88,.steel,solid:false)
                box(x-0.16,x+0.16,fifth+0.10,fifth+0.23,
                    centre.y-8.19,centre.y-7.91,.pierFrame,solid:false)
            }
        }

        let y = World.deck + 8*TowerPierGrid.pitch
        for offset: Float in [-1.63,0,1.63] {
            let x = centre.x+offset
            func plate(_ start: Float, _ end: Float, _ low: Float,
                       _ width: Float, _ thickness: Float, _ mat: Mat) {
                func point(_ t: Float) -> V3 {
                    V3(x,y+low+0.13*t,centre.y-7.99-0.35*t)
                }
                beams.append(Beam(p0:point(start),p1:point(end),
                                  width:width,height:thickness,mat:mat))
            }
            box(x-0.34,x+0.34,y+0.02,y+0.09,centre.y-8.26,centre.y-7.78,.pierFrame,solid:false)
            for side: Float in [-1,1] {
                let u = x+side*0.365
                box(u-0.026,u+0.026,y+0.03,y+0.29,centre.y-8.25,centre.y-8.13,.steel,solid:false)
            }
            plate(0,1,0.10,0.69,0.14,.dark)
            plate(0,1,0.092,0.59,0.009,.bayTrim)
            // Two pale panes separated by a narrow crosspiece in photo 10.
            // Follow the tilted underside without adding a light source.
            plate(0.09,0.45,0.084,0.535,0.008,.shellMetal)
            plate(0.55,0.91,0.084,0.535,0.008,.shellMetal)
        }
    }
}

extension World {
    // Official station elevation img-index-08.jpg, centred on the small
    // triangular metal closure at x≈1935. Registering the roof span gives
    // the first dark fold at y≈132 and the bottom of the cap at y≈139 in
    // tower-elevation. The structural apex behind it projects to row 123.
    func addTowerRefinements() {
        stationGalleryFinishes()
        let head: Float = 49.99
        let foot: Float = 49.43
        let shoulder: Float = 47.5
        func point(_ x: Float, _ y: Float, _ depth: Float = 0) -> V3 {
            let radius: Float = 31.2 + (y-27.3)*0.6245
            return V3(0.8+x,y,-radius-0.192-depth)
        }
        // Two folded edge strips meet on the centreline. The inset tapers
        // out at the second full course where the photo and model agree.
        func edge(_ y: Float) -> Float {
            let mouth = (50.63-y)*15.8/23.33
            let taper = max(0,(y-shoulder)/(head-shoulder))
            return max(0,mouth-((50.63-head)*15.8/23.33)*taper)
        }
        func face(_ a: V3,_ b: V3,_ c: V3,_ d: V3,_ mat: Mat) {
            if simd_cross(b-a,c-a).z > 0 {
                bridgeFaces.append((d,c,b,a,mat))
            } else {
                bridgeFaces.append((a,b,c,d,mat))
            }
        }
        let top = point(0,50.93)
        let left = point(-0.76,head), right = point(0.76,head)
        face(left,top,top,right,.towerSkin)
        let base = edge(foot)
        face(point(-base,foot),point(0,head),point(0,head),point(base,foot),.dark)
        // The small bright insert is recessed inside a darker triangular
        // joint. Close the bottom edge so it also reads from the plaza.
        let inset: Float = 0.072
        face(point(-base+inset,foot+0.03,0.014),point(0,head-0.16,0.014),
             point(0,head-0.16,0.014),point(base-inset,foot+0.03,0.014),.towerSkin)
        let a = point(-base,foot), b = point(base,foot)
        bridgeFaces.append((a,b,b+V3(0,0,0.21),a+V3(0,0,0.21),.bayTrim))
        for side: Float in [-1,1] {
            let levels: [Float] = [head,foot,47.98,shoulder]
            for (upper,lower) in zip(levels,levels.dropFirst()) {
                let x = side*edge(lower), topX = side*edge(upper)
                let p = point(x,lower), q = point(topX,upper)
                let w = side*0.76
                face(p,q,point(topX+w,upper),point(x+w,lower),.towerSkin)
                let lip = side*0.107
                face(point(x,lower,0.017),point(topX,upper,0.017),
                     point(topX+lip,upper,0.017),point(x+lip,lower,0.017),.bayTrim)
                let back = V3(0,0,0.22)
                if side>0 { face(p,p+back,q+back,q,.pierFrame) }
                else { face(q,q+back,p+back,p,.pierFrame) }
            }
        }
    }

    // The 08 elevation shows the upper guard as a solid apron between
    // two bright edges. In 10 the projecting deck ends and the six lamp
    // recesses are visible from the side. All depths are estimates.
    private func stationGalleryFinishes() {
        func trim(_ a: Float, _ b: Float, _ low: Float, _ high: Float,
                  _ back: Float, _ front: Float, _ material: Mat) {
            box(0.8+a,0.8+b,low,high,-front,-back,material,solid:false)
        }
        // Fold the facing over the intermediate guard rail and around
        // the leading edge of the maintenance platform. Leave the joints
        // at the posts open and expose the metal cap along the bottom.
        for j in -3..<3 {
            let x = Float(j)*1.48
            trim(x+0.027,x+1.453,43.56,44.54,42.15,42.18,.bayTrim)
            trim(x+0.027,x+1.453,43.53,43.56,42.09,42.2,.shellMetal)
            trim(x+0.027,x+1.453,43.435,43.45,40.97,42.11,.bayTrim)
        }
        for j in -3...3 {
            let x = Float(j)*1.48
            trim(x-0.026,x+0.026,43.39,44.54,42.12,42.16,.dark)
        }
        // In 08 a bright edge runs above the letters. The oblique 10
        // shows the metal folding back under the lower gallery between
        // the dark brackets. Keep each bracket and the open guard clear.
        for j in -7..<7 {
            let x = Float(j)*1.42
            trim(x+0.056,x+1.364,35.35,35.46,35.23,35.26,.shellMetal)
            trim(x+0.056,x+1.364,35.33,35.35,34.73,35.26,.bayTrim)
        }
        // A narrow glazed light on the viewer's right of the centre
        // stile. The raised bead continues above the low inset hidden
        // behind the guard when viewed from the station.
        trim(-0.91,-0.84,44.94,46.06,41.29,41.365,.steel)
        trim(-0.84,-0.073,45.99,46.06,41.29,41.365,.steel)
        trim(-0.84,-0.073,44.94,45.99,41.25,41.30,.darkGlass)
        // Follow the two folded planes of Mesh.frustum. The panel
        // joints turn at the crease from the nose to each shoulder.
        let baseHalf: Float = 7.7+(34.35-27.3)*0.6245
        let width: Float = (23.5-baseHalf)*(52.6-43.18)/(52.6-34.35)
        let nose = V3(0.8,50.63,-45.8), ridge = V3(0.8,47.65,-40.42)
        for side: Float in [-1,1] {
            let shoulder = V3(0.8+side*width,43.18,-40.42)
            let lip = V3(shoulder.x,43.18,width-47)
            for t: Float in [0.33,0.66] {
                let drop = V3(-side*0.018,-0.022,0)
                let a = ridge+(nose-ridge)*t+drop
                let b = shoulder+(nose-shoulder)*t+drop
                let c = lip+(nose-lip)*t+drop
                for (start,end) in [(a,b),(b,c)] {
                    beams.append(Beam(p0:start,p1:end,width:0.039,height:0.039,mat:.portalLamp))
                }
            }
        }
        // Recess the lights between seven narrow divider returns.
        // Keep the reflector mouths and the aperture below each free.
        for j in -3...3 {
            let x = Float(j)*1.42
            trim(x-0.047,x+0.047,41.73,41.95,35.63,40.91,.bayTrim)
            trim(x-0.023,x+0.023,41.73,41.87,40.91,41.03,.pierFrame)
        }
    }
}

extension World {
    // img-index-08.jpg: uprights at x≈1857,1886,1915,1943,1972,2001,2029
    // and crossbars at y≈1801,1807,1813,1819,1825,1831,1837. The grille
    // spans two 2.85 m ceiling bays. img-index-10.jpg shows the solid
    // triangular returns on all four edges. Depth and finishes estimated.
    // Installed in registered site coordinates after the tower translation.
    func addPlazaRefinements() {
        let center = P2(0.8,0)
        func rail(_ a: P2,_ b: P2,_ y: Float,_ w: Float,_ h: Float,_ mat: Mat) {
            let s = a+center, t = b+center
            beams.append(Beam(p0:V3(s.x,y,s.y),p1:V3(t.x,y,t.y),width:w,height:h,mat:mat))
        }
        // The wide members are closest to the observer. Crossbars bear
        // on their backs. No shared lower faces at the 49 crossings.
        for k in -3...3 {
            let t = Float(k)*0.95
            rail(P2(t,-2.91),P2(t,2.91),33.318,0.112,0.086,.pierFrame)
            rail(P2(-2.91,t),P2(2.91,t),33.404,0.074,0.094,.dark)
        }
        for v in [P2(-1,0),P2(1,0),P2(0,-1),P2(0,1)] {
            let u = P2(-v.y,v.x)
            let heel = center+v*2.91
            // The two side triangles are noticeably darker than the
            // ones facing the station and the waterfront.
            let wing = [heel-u*2.84,center+v*5.94,heel+u*2.84]
            prism(wing,33.419,33.508,v.x == 0 ? .bayTrim : .dark,solid:false)
        }
    }
}
