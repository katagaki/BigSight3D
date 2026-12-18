import Foundation
import simd

extension World {
    // West Atrium, photo 40. The two cabinet groups sit under the final
    // side balconies, beyond the rear piers. The traced wall returns at
    // z=133.38 and 136.03 bound the clear lobby between the groups.
    static let westSphereCentre = V3(36.6,0.914,135.65)
    static let westSphereRadius:Float = 0.905
    static let westCabinet = P2(30,107.3)

    func addAtriumDetails() {
        addWestRefinements()
        // Seat each shutter against the transverse wall at z 133.24.
        // These short jambs stay in place when the shutters are raised.
        for x in WestPassage.returns {
            let t = WestPassage.halfDepth
            box(x-t,x+t,0,WestPassage.returnHead,WestPassage.returnZ+WestPassage.returnHalf,133.25,.pierFrame)
        }
        // Photo 40, far West 1 corner and the crossing under the sign.
        func circle(_ centre:P2,_ radius:Float) -> [P2] {
            (0..<40).map { i in
                let a = Float(i)*Float.pi/20
                return centre+P2(cos(a),sin(a))*radius
            }
        }
        let ball = Self.westSphereCentre, r = Self.westSphereRadius
        let foot = P2(ball.x,ball.z)
        prism(circle(foot,0.365),0.035,0.086,.steel,solid:false)
        prism(circle(foot,0.314),0.086,0.11,.dark,solid:false)
        solids.append(Solid(pts:circle(foot,r),y0:0,y1:ball.y+r))

        let c = Self.westCabinet
        func band(_ radius:Float,_ lo:Float,_ hi:Float,_ mat:Mat) {
            prism(circle(c,radius),lo,hi,mat,solid:false)
        }
        solids.append(Solid(pts:circle(c,0.36),y0:0,y1:1.58))
        band(0.33,0.03,0.11,.dark)
        band(0.36,0.11,0.15,.pierFrame)
        band(0.35,0.15,1.02,.shellMetal)
        band(0.356,1.02,1.043,.steel)
        band(0.316,1.043,1.205,.pierFrame)
        band(0.358,1.205,1.53,.shellMetal)
        band(0.362,1.53,1.555,.steel)
        // Face the control recess toward the inlay.
        func panel(_ distance:Float,_ depth:Float,_ half:Float,_ y:Float,_ top:Float,_ mat:Mat) {
            box(c.x-distance-depth,c.x-distance,y,top,c.y-half,c.y+half,mat,solid:false)
        }
        panel(0.293,0.029,0.125,1.059,1.197,.dark)
        panel(0.322,0.013,0.083,1.095,1.165,.red)
        panel(0.34,0.031,0.055,1.286,1.397,.pierFrame)
        panel(0.371,0.012,0.036,1.309,1.376,.red)
        panel(0.346,0.01,0.068,0.64,0.82,.ivory)
        for i in 0..<4 {
            let y = 0.67+0.032*Float(i)
            panel(0.356,0.004,0.045,y,y+0.009,.pierFrame)
        }

        for side:Float in [1,-1] {
            let wall:Float = side>0 ? 42.74 : -26.96
            let yaw:Float = side>0 ? -.pi/2 : .pi/2
            func part(_ a:Float,_ b:Float,_ bottom:Float,_ top:Float,
                      _ start:Float,_ end:Float,_ mat:Mat,solid:Bool=false) {
                let x0 = wall-side*a, x1 = wall-side*b
                box(min(x0,x1),max(x0,x1),bottom,top,start,end,mat,solid:solid)
            }

            // Line the narrow return above the first machine. Leave both
            // the side entrance and the 1.18 m break in the balcony open.
            part(-0.15,0.025,0.06,4.41,132.60,133.38,.wallPanel,solid:true)
            part(-0.15,0.05,4.41,4.8,132.60,133.38,.pierFrame)
            for (a,b):(Float,Float) in [(124.95,133.70),(134.88,141)] {
                part(0.08,0.23,4.59,4.80,a,b,.shellMetal)
                part(0.23,0.29,4.61,4.74,a,b,.light)
                part(0.08,0.33,4.55,4.61,a,b,.pierFrame)
                part(0.08,0.33,4.74,4.80,a,b,.pierFrame)
            }
            part(0.025,0.20,2.88,3.68,132.67,133.31,.ivory)
            part(0.0,0.03,0.04,0.16,136.03,141.0,.steel)
            // The narrow case is followed by a close pair. Shelf imagery
            // uses the same unbranded drinks as the entrance-side cases.
            for (index,z) in [Float(132.78),136.73,137.99].enumerated() {
                let face:Float = index==0 ? 0.81 : 0.76
                func front(_ a:Float,_ b:Float,_ y:Float,_ h:Float,_ m:Mat,_ depth:Float=0.025) {
                    part(face,face+depth,y,y+h,z+a,z+b,m)
                }
                part(0.05,face,0.06,1.91,z-0.60,z+0.60,.whiteAuto,solid:true)
                part(0.04,face+0.012,1.91,1.943,z-0.60,z+0.60,.steel)
                front(-0.56,0.56,0.065,0.094,.dark)
                front(-0.558,0.558,0.944,0.883,.darkGlass)
                shelfInserts.append((V3(wall-side*(face+0.034),1.385,z),index,yaw))
                front(-0.494,0.28,0.254,0.264,.dark)
                part(face+0.025,face+0.038,0.33,0.495,z-0.46,z+0.247,.steel)
                front(0.321,0.524,0.43,0.414,.steel)
                part(face+0.025,face+0.039,0.699,0.793,z+0.338,z+0.506,.darkGlass)
                part(face+0.025,face+0.043,0.57,0.598,z+0.36,z+0.472,.dark)
                front(-0.485,0.194,0.773,0.056,index==0 ? .khaki : .teal)
                for k in 0..<6 {
                    let y = 0.183+Float(k)*0.034
                    part(0.164,face-0.13,y,y+0.012,z-0.611,z-0.60,.louvre)
                }
            }

            // Stainless three-stream sorting stations. The West 2 group
            // turns onto the rear wall, as seen below the long escalator.
            func bin(_ a:Float,_ b:Float,_ y:Float,_ top:Float,_ left:Float,_ right:Float,_ m:Mat,solid:Bool=false) {
                if side>0 {
                    part(a,b,y,top,139.52+left,139.52+right,m,solid:solid)
                } else {
                    box(-25.30+left,-25.30+right,y,top,141.06-b,141.06-a,m,solid:solid)
                }
            }
            bin(0.03,0.57,0.06,1.03,-0.714,0.714,.steel,solid:true)
            bin(0.04,0.58,1.03,1.063,-0.72,0.72,.shellMetal)
            for i in -1...1 {
                let c = Float(i)*0.466
                bin(0.57,0.581,0.18,0.80,c-0.195,c+0.195,.pierFrame)
                bin(0.581,0.588,0.29,0.68,c-0.13,c+0.13,.westLining)
                bin(0.185,0.435,1.063,1.072,c-0.146,c+0.146,.dark)
                bin(0.57,0.596,0.857,0.912,c-0.143,c+0.143,i<0 ? .stationBlue : i==0 ? .teal : .khaki)
            }
        }
    }
}

enum WestLongTruss {
    static let axis:Float = -10.5
    // Estimated from the paired white tubes in the West 40 photograph.
    static let inner:Float = 1.68
    static let outer:Float = inner+0.61
    static let foot:Float = 97.95
    static let firstPost:Float = 3.10
    static let underside:Float = -1.43
    static let contact = foot-underside*(27.5/15)
}

extension World {
    // The long incline has a wider truss on the open atrium side.
    // Keep the two belts and their curved moving rails on their plan axes.
    func westLongFrame(axis:Float,foot:Float,head:Float,gallery:Float,height:Float) {
        let left = axis-1.84, right = axis+WestLongTruss.outer
        let slope = height/(head-foot)
        let bottom = WestLongTruss.underside, top:Float = -0.06
        func point(_ x:Float,_ z:Float,_ offset:Float) -> V3 {
            V3(x,min(z-foot,head-foot)*slope+offset,z)
        }
        func tube(_ a:V3,_ b:V3,_ size:Float,_ mat:Mat = .portalRod) {
            beams.append(Beam(p0:a,p1:b,width:size,height:size,mat:mat))
        }
        let start = foot+WestLongTruss.firstPost
        let pitch = (head-start)/15
        for side:Float in [-1,1] {
            let inner = axis+side*WestLongTruss.inner
            let outer = side>0 ? right : left
            let width = abs(outer-inner)+0.29
            let mid = (inner+outer)/2
            // The low portion of the outriggers blocks a crossing. The
            // passage below the upper flight remains open at full height.
            let toe = WestLongTruss.contact
            rampSolid(P2(mid,toe),P2(mid,head),width:width,y0:(toe-foot)*slope+0.18,
                      y1:height+0.18,hollow:true,conveyor:0,soffit:1.77)
            tube(point(inner,foot,top),point(inner,head,top),0.268)
            tube(point(inner,foot,0.74),point(inner,head,0.74),0.052,.meetingChrome)
            for i in 0...30 {
                let z = foot+(head-foot)*Float(i)/30
                tube(point(inner,z,top),point(inner,z,0.74),0.036,.meetingChrome)
            }
            // Rounded ends project past the triangular web at the upper comb.
            let first = point(outer,start,top)
            let last = point(outer,head,top)+V3(0,slope*1.47,1.47)
            tube(first,last,0.314)
            westTubeEnds += [first,last]
            // Bury the full open rim, including its high edge. Collision
            // and the contact shadow still start at the centreline crossing.
            let embed = 0.142 / (slope * sqrt(1+slope*slope)) + 0.02
            tube(point(outer,toe-embed,bottom),point(outer,head,bottom),0.284)
            for i in 0...15 {
                let z = start+Float(i)*pitch
                let lo = point(outer,z,bottom), hi = point(outer,z,top)
                tube(hi,point(inner,z,top),0.112)
                tube(lo,hi,0.144)
                if i<15 {
                    // Repeated short diagonals rise toward the lower comb.
                    tube(hi,point(outer,z+pitch,bottom),0.137)
                }
            }
            // Short folded lattice under the level approach to the gallery.
            for offset in [top,bottom] {
                tube(point(outer,head,offset),point(outer,gallery,offset),0.26)
            }
            for i in 0..<6 {
                let z = head+Float(i)*(gallery-head)/6
                let even = i.isMultiple(of:2)
                tube(point(outer,z,even ? bottom : top),
                     point(outer,z+(gallery-head)/6,even ? top : bottom),0.106)
            }
            tube(point(outer,gallery,bottom),point(outer,gallery,top),0.22)
            tube(point(outer,gallery,top),point(inner,gallery,top),0.16)
        }
        for i in 0...15 {
            let z = start+Float(i)*pitch
            tube(point(left,z,bottom),point(right,z,bottom),0.121)
        }
        tube(point(left,gallery,bottom),point(right,gallery,bottom),0.17)
        // A recessed solid soffit closes the landing above the gallery.
        box(left,right,height+bottom,height+bottom+0.08,head,gallery,.ivory,solid:false)
    }
}

extension World {
    // Upper nodes sit on odd multiples of the step in both diagonal
    // coordinates. Three narrow lights span one bay between the girders.
    func westRoofBars(centre:P2,step:Float,cap:Float) {
        let radius = step*8
        for cross in [false,true] {
            let count = cross ? 16 : 48
            let sign:Float = cross ? -1 : 1
            let normal = P2(1,-sign)*Float(0.70710678)
            for index in 0..<count {
                let intercept = (Float(index)+0.5)*4*radius/Float(count)-2*radius
                let x0 = max(-radius,intercept-radius)
                let x1 = min(radius,intercept+radius)
                let a = centre+P2(x0,sign*(x0-intercept))
                let b = centre+P2(x1,sign*(x1-intercept))
                let heavy = cross || index%3==1
                let half:Float = heavy ? 0.054 : 0.036
                func strip(_ r:Float,_ low:Float,_ high:Float,_ mat:Mat) {
                    // Recess the diagonal ends into the square perimeter trim.
                    let d = normal*r
                    let inset = P2(1,sign)*(0.707107*r)
                    let start = a+inset, end = b-inset
                    prism([start-d,start+d,end+d,end-d],cap+low,cap+high,mat,solid:false)
                }
                strip(half,heavy ? 0.10 : 0.145,0.235,.steel)
                strip(half+0.012,0.225,0.24,.pierFrame)
                strip(half,0.29,cross ? 0.385 : 0.371,.shellMetal)
            }
        }
        for side:Float in [-1,1] {
            let offset = side*(radius-0.055)
            box(centre.x-radius,centre.x+radius,cap+0.11,cap+0.39,
                centre.y+offset-0.055,centre.y+offset+0.055,.steel,solid:false)
            box(centre.x+offset-0.055,centre.x+offset+0.055,cap+0.11,cap+0.39,
                centre.y-radius,centre.y+radius, .steel,solid:false)
        }
    }
}

extension World {
    // The upper band is visible through the V supports in photo 40.
    // Run it around the two inner faces, above the fourth-floor cores.
    func westUpperGalleryWalls() {
        for rear in [true,false] {
            let origin = rear ? P2(8,140.65) : P2(42.5,107.3)
            let along = rear ? P2(1,0) : P2(0,1)
            let front = rear ? P2(0,-1) : P2(-1,0)
            func band(_ a:Float,_ b:Float,_ low:Float,_ high:Float,
                      _ depth:Float,_ thickness:Float,_ mat:Mat) {
                let p = origin+along*a+front*depth
                let q = origin+along*b+front*(depth+thickness)
                box(min(p.x,q.x),max(p.x,q.x),low,high,min(p.y,q.y),max(p.y,q.y),mat,solid:false)
            }
            let start:Float = rear ? -22.9 : -23.3
            let end:Float = rear ? 34.5 : 33.35
            band(start,end,19.32,24.2,-0.09,0.13,.wallPanel)
            band(start,end,19.32,19.48,0.04,0.12,.steel)
            band(start,end,23.02,23.81,0.04,0.12,.westLining)
            band(start,end,22.98,23.04,0.05,0.15,.pierFrame)
            for i in -8...11 {
                let centre = Float(i)*2.698
                if abs(i)>1 {
                    band(centre-0.18,centre+0.18,20.39,22.78,0.045,0.045,.dark)
                    for s:Float in [-1,1] {
                        let edge = centre+s*0.19
                        band(edge-0.012,edge+0.012,20.32,23.0,0.05,0.06,.steel)
                    }
                    for row in 0..<20 {
                        let y = 20.42+Float(row)*0.117
                        band(centre-0.17,centre+0.17,y,y+0.014,0.09,0.019,.westLining)
                    }
                }
                for offset:Float in [-0.675,0.675] where abs(centre+offset)>2.2 {
                    let p = origin+along*(centre+offset)+front*0.17
                    airOutlets.append((V3(p.x,23.36,p.y),front,0.175))
                }
            }
        }
    }
}

extension World {
    // West 1 and 2, photo 40. The two outside nozzles turn with the
    // folded sheet-metal plenum, supported by paired tapered hangers.
    func westSuspendedOutlets(x:Float,z:Float,dir:Float) {
        func p(_ w:Float,_ h:Float,_ depth:Float) -> V3 { V3(x+dir*depth,h,z+w) }
        func rod(_ a:V3,_ b:V3,_ size:Float,_ mat:Mat = .staySocket) {
            beams.append(Beam(p0:a,p1:b,width:size,height:size,mat:mat))
        }
        // Photo 40 places the centres along rows 475, 473 and 471.
        // Keep the risers inside the folded case and behind its front rails.
        let bottom:Float = 4.43, lid:Float = 5.55
        let outer:Float = 1.29, inner:Float = 0.43
        let shoulder:Float = -0.26, front:Float = -0.02, back:Float = -0.84
        let profile = [P2(-outer,shoulder),P2(-inner,front),P2(inner,front),P2(outer,shoulder)]
        let rim = profile+[P2(outer,back),P2(-outer,back)]
        let pts = rim.map { P2(x+dir*$0.y,z+$0.x) }
        prism(pts,bottom,lid,.westNozzle,solid:false)
        for i in 0..<3 {
            let a = profile[i], b = profile[i+1]
            let tangent = simd_normalize(b-a)
            let n = P2(dir*tangent.x,-tangent.y)
            let mid = (a+b)*0.5
            let center = p(mid.x,(bottom+lid)/2,mid.y)
            airOutlets.append((center+V3(n.x,0,n.y)*0.008,n,0.295))
        }
        for i in rim.indices {
            let a = rim[i], b = rim[(i+1)%rim.count]
            for h:Float in [bottom,lid,6.68] {
                rod(p(a.x,h,a.y),p(b.x,h,b.y),0.046)
            }
            rod(p(a.x,bottom,a.y),p(a.x,6.68,a.y),0.048)
        }
        for side:Float in [-1,1] {
            let edge = side*outer
            let riser = x-dir*0.42
            rod(V3(riser,lid,z+side*0.37),V3(riser,6.69,z+side*0.37),0.55,.westDuct)
            let head = p(edge,6.68,shoulder)
            rod(head,p(edge,12.40,shoulder),0.072)
            for h:Float in [6.76,9.47,12.26] {
                rod(p(edge,h,shoulder),p(side*2.11,h,0.60),0.064)
                rod(p(edge,h,shoulder),p(0,h,0),0.052)
            }
            rod(p(edge,lid,back),head,0.038)
            rod(p(side*inner,lid,front),head,0.042)
            for y:Float in [5.82,6.12,6.42] {
                rod(p(edge,y,back),p(edge,y,shoulder),0.034)
            }
            let pin = p(side*0.87,3.21,-0.23)
            for a in [P2(edge,shoulder),P2(edge,back),P2(side*inner,front),P2(side*inner,back)] {
                let foot = p(a.x,bottom,a.y)
                rod(foot,pin,0.046)
                rod(foot,foot+(pin-foot)*0.11,0.068)
            }
            rod(pin,pin-V3(0,0.32,0),0.065)
            rod(pin-V3(0,0.27,0),pin-V3(0,0.43,0),0.128,.portalRod)
            rod(pin-V3(0,0.42,0),pin-V3(0,0.46,0),0.104,.westDuct)
        }
    }
}

extension World {
    // Reversible trim for cardinal wall runs. Distances are local to the
    // bank so the East sloping fascia and West upright slot keep distinct profiles.
    func registerTrim(origin:P2, along:P2, normal:P2, start:Float, end:Float,
                      inner:Float, outer:Float, bottom:Float, top:Float, mat:Mat) {
        let p = origin+along*start+normal*inner
        let q = origin+along*end+normal*outer
        box(min(p.x,q.x),max(p.x,q.x),bottom,top,
            min(p.y,q.y),max(p.y,q.y),mat,solid:false)
    }

    // In the upper image of official-west-photos.png the long dark slot
    // carries groups of three round registers directly above the single
    // nozzles. On the right, the centres in a group are ~16 px apart vs
    // ~110 px between groups in a 950 px wide image. Repeat that proportion
    // on the existing lower-hall loading wall pitch, including the returns.
    func addWestRefinements() {
        func registerBand(_ origin:P2,_ along:P2,_ normal:P2,_ length:Float) {
            let count = Int((length/5.5).rounded())
            let pitch = length/Float(count)
            func trim(_ a:Float,_ b:Float,_ inner:Float,_ outer:Float,
                      _ bottom:Float,_ top:Float,_ material:Mat) {
                registerTrim(origin:origin,along:along,normal:normal,start:a,end:b,
                             inner:inner,outer:outer,bottom:bottom,top:top,mat:material)
            }
            // Vertical throat just proud of the inclined lining. Its two
            // projecting returns cast a narrow shadow over the rolled rims.
            trim(0,length,3.10,3.51,11.065,11.81,.pierFrame)
            for h:Float in [11.035,11.78] {
                trim(0,length,3.06,3.61,h,h+0.066,.westDuct)
            }
            for j in 0...count {
                let s = Float(j)*pitch
                trim(s-0.025,s+0.025,3.51,3.555,11.101,11.78,.steel)
                if j == count { break }
                for offset:Float in [-0.146,0,0.146] {
                    let p = origin+along*(s+pitch*(0.5+offset))+normal*3.514
                    airOutlets.append((V3(p.x,11.44,p.y),normal,0.284))
                }
            }
        }
        for s:Float in [-1,1] {
            registerBand(P2(8.3+s*90.3,65.9),P2(0,1),P2(-s,0),125.8)
            registerBand(P2(8.3+s*3,196.5),P2(s,0),P2(0,-1),82.1)
        }
    }
}
