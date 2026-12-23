import Foundation
import simd

extension World {
    // South upper halls, venue photo img-index-36.jpg. The walkways cross
    // above the paired lamp banks. Their extent and the speaker positions
    // are estimated from the existing 2.5 by 3 metre truss modules.
    func addSouthDetails() {
        let u = World.upper
        southInnerJambs()
        southTwoEndWall()
        for bay in southBays {
            func span(_ a:V3,_ b:V3,_ width:Float,_ height:Float,_ material:Mat) {
                beams.append(Beam(p0:a,p1:b,width:width,height:height,mat:material))
            }

            // Crossing maintenance runs. Split the grating into single
            // panels and leave both guardrails open across the junction.
            span(bay.point(-0.45,0,u+13.44),bay.point(0.45,0,u+13.44),0.9,0.045,.atriumGrate)
            for alongZ in [false,true] {
                let pitch:Float = alongZ ? 3 : 2.5
                for sign:Float in [-1,1] {
                    func p(_ d:Float,_ offset:Float,_ h:Float) -> V3 {
                        alongZ ? bay.point(offset,d*sign,u+h) : bay.point(d*sign,offset,u+h)
                    }
                    let count = alongZ ? 10 : 12
                    let end = Float(count)*pitch
                    for i in 0..<count {
                        let start = max(0.45,Float(i)*pitch)
                        span(p(start,0,13.44),p(Float(i+1)*pitch,0,13.44),0.9,0.045,.atriumGrate)
                    }
                    for h:Float in [13.94,14.48] {
                        span(p(end,-0.45,h),p(end,0.45,h),0.045,0.045,.southDuct)
                    }
                    for side:Float in [-0.45,0.45] {
                        if alongZ {
                            span(p(0.45,side,13.44),p(0.45,side,14.48),0.05,0.05,.southDuct)
                        }
                        span(p(0.45,side,13.4),p(end,side,13.4),0.065,0.16,.steel)
                        for i in 1...count {
                            let t = Float(i)*pitch
                            span(p(t,side,13.18),p(t,side,14.48),0.05,0.05,.southDuct)
                        }
                        for h:Float in [13.94,14.48] {
                            span(p(0.45,side,h),p(end,side,h),0.045,0.045,.southDuct)
                        }
                    }
                }
            }

            // Dark underside and silver joint plates at the nodes of the
            // diagonal bottom chord. Stay above the 13 m clear plane.
            for sx:Float in [-1,1] {
                for sz:Float in [-1,1] {
                    southRoofDuctPair(bay,sx,sz)
                    func onGirder(_ d:Float,_ h:Float) -> V3 {
                        bay.point(sx*d,sz*(bay.half-d),u+h)
                    }
                    span(onGirder(3,13.015),onGirder(30,13.015),0.355,0.087,.dark)
                    for i in 2...9 {
                        let d = Float(i)*3
                        span(onGirder(d-0.32,13.102),onGirder(d+0.32,13.102),0.378,0.39,.steel)
                    }

                    // Paired wire drops from the high chord, with a mounting
                    // yoke over the black cabinet between the lower chords.
                    let dx = sx*11.25, dz = sz*13.5
                    let x = bay.cx+dx, z = bay.cz+dz
                    let top = bay.chordHeight(dx,dz)
                    for offset:Float in [-0.26,0.26] {
                        span(V3(x+offset,u+13.63,z),V3(x+offset,top,z),0.024,0.024,.southDuct)
                        box(x+offset-0.025,x+offset+0.025,u+13.25,u+13.65,z-0.05,z+0.05,.dark,solid:false)
                    }
                    box(x-0.29,x+0.29,u+13.6,u+13.66,z-0.08,z+0.08,.dark,solid:false)
                    box(x-0.24,x+0.24,u+13.07,u+13.51,z-0.22,z+0.22,.dark,solid:false)
                    box(x-0.21,x+0.21,u+13.045,u+13.075,z-0.19,z+0.19,.louvre,solid:false)
                }
            }
        }
    }

    // Two folded silver trunks climb inboard from the diagonal girder
    // in the South 4 photograph (img-index-36). Repeat at the equivalent
    // truss bays. The upper run fits between the chords and the roof skin.
    private func southRoofDuctPair(_ bay:SouthBay,_ sx:Float,_ sz:Float) {
        let mid = bay.half/2
        func point(_ offset:Float,_ inset:Float,_ h:Float) -> V3 {
            let x = sx*(mid+offset-inset)
            let z = sz*(mid-offset-inset)
            return bay.point(x,z,World.upper+h)
        }
        func trunk(_ a:V3,_ b:V3) {
            beams.append(Beam(p0:a,p1:b,width:0.86,height:0.62,mat:.rail))
            // Sheet-metal joint straps follow the pitch of each segment.
            let delta = b-a
            let count = max(1,Int((simd_length(delta)/0.9).rounded()))
            let half = delta*(0.024/simd_length(delta))
            for i in 0..<count {
                let p = a+delta*((Float(i)+0.5)/Float(count))-V3(0,0.018,0)
                beams.append(Beam(p0:p-half,p1:p+half,width:0.90,height:0.656,mat:.pierFrame))
            }
        }
        for side:Float in [-1.5,1.5] {
            let foot = point(side,0,13.51)
            let elbow = point(side,0.54,13.68)
            let shoulder = point(side,1.49,14.83)
            let end = point(side,4.8,15.33)
            trunk(foot,elbow)
            trunk(elbow,shoulder)
            trunk(shoulder,end)
            beams.append(Beam(p0:point(side-0.4,0,13.43),p1:point(side+0.4,0,13.43),
                              width:0.34,height:0.093,mat:.steel))
        }
        trunk(point(-1.80,5.10,15.33),point(1.80,5.10,15.33))
    }

    // Looking from South 1 toward South 2 in venue photo 34. The end pier
    // interrupts both horizontal bands. The small illuminated panes align
    // with the meeting corridor behind it. Projected sizes are estimates.
    private func southTwoEndWall() {
        let cx:Float = -49.5
        func face(_ x:Float,_ w:Float,_ bottom:Float,_ top:Float,
                  _ front:Float,_ back:Float,_ m:Mat) {
            box(cx+x-w/2,cx+x+w/2,bottom,top,front,back,m,solid:false)
        }
        face(0,4.16,0.04,11.96,390.54,390.76,.southFluting)
        face(0,0.84,8.66,9.44,390.42,390.55,.steel)
        face(0,0.72,8.72,9.39,390.39,390.43,.louvre)
        // Flush double maintenance hatch with a shadow gap at the frame.
        face(0,1.74,0.06,2.17,390.48,390.55,.dark)
        for s:Float in [-1,1] {
            face(s*0.418,0.816,0.08,2.13,390.45,390.49,.wallPanel)
            face(s*0.087,0.028,0.98,1.19,390.388,390.46,.rail)
            face(s*2.68,1.22,0.04,11.96,390.31,390.76,.wallPanel)
            face(s*2.065,0.049,0.06,11.96,390.30,390.55,.steel)
            face(s*16.82,27.06,5.92,5.99,390.62,390.72,.steel)
            for offset:Float in [8.0,12.5,21.5,26.0] {
                let x = s*offset
                face(x,2.04,6.51,7.54,390.58,390.73,.steel)
                face(x,1.95,6.56,7.49,390.56,390.59,.southCove)
                face(x,2.08,6.48,6.55,390.49,390.7,.rail)
            }
        }
        face(-1.57,0.3,0.43,0.67,390.45,390.55,.steel)
        face(-1.57,0.19,0.53,0.61,390.433,390.46,.southGlow)
    }

    // Venue photos 34 and 36 show the hall-side red posts and ribbed
    // shutter reveals. Keep the leaves raised for access to the truck road.
    // Offsets are estimated from photo 36 against the 4.6 m opening.
    private func southInnerJambs() {
        let u = World.upper
        // Centre, half-width, floor and the side of the numbered pier.
        let gates:[(Float,Float,Float,Float)] = [
            (279,5.15,0,1), (349,5.15,0,1),
            (279.5,3.6,u,1), (294,3.6,u,-1),
            (349.9,3.6,u,1), (364.3,3.4,u,-1)
        ]
        for (z,half,y,pier) in gates {
            let h:Float = y == 0 ? 4.1 : 4.6
            // Bottom rail, seal and recessed spots above the clear opening.
            box(-19.70,-18.96,y+h+0.025,y+h+0.19,z-half,z+half,.steel,solid:false)
            box(-19.65,-19.56,y+h+0.008,y+h+0.026,z-half,z+half,.dark,solid:false)
            for i in 0..<4 {
                let p = z + (Float(i)-1.5)*half/2
                box(-19.44,-19.25,y+h+0.004,y+h+0.026,p-0.096,p+0.096,.light,solid:false)
            }
            for side:Float in [-1,1] {
                let edge = z+half*side
                func panel(_ x:Float,_ back:Float,_ bottom:Float,_ top:Float,
                           _ start:Float,_ end:Float,_ mat:Mat) {
                    let a = edge+side*start, b = edge+side*end
                    box(x,back,y+bottom,y+top,min(a,b),max(a,b),mat,solid:false)
                }
                // Narrow channels turn onto the face of each projecting
                // pier. Put the recessed equipment box on the wider jamb.
                panel(-19.74,-18.96,0.06,h+0.19,0.004,0.048,.steel)
                panel(-19.765,-19.74,0.06,h+0.19,0.012,0.037,.dark)
                if side != pier {
                    panel(-19.70,-18.97,0.06,h+0.19,0.048,0.85,.southFluting)
                    panel(-19.73,-19.7,0.06,h+0.19,0.81,0.858,.steel)
                    panel(-19.735,-19.70,0.14,1.78,0.14,0.72,.dark)
                    panel(-19.755,-19.735,0.17,1.75,0.17,0.69,.ivory)
                    panel(-19.77,-19.755,0.86,0.88,0.17,0.69,.steel)
                    panel(-19.79,-19.755,0.93,1.08,0.58,0.615,.rail)
                    panel(-19.80,-19.755,1.42,1.54,0.36,0.48,.red)
                    panel(-19.77,-19.755,1.26,1.31,0.31,0.53,.dark)
                }
                let cx:Float = -20.01, cz = edge+side*0.18
                func post(_ r:Float,_ a:Float,_ b:Float,_ m:Mat) {
                    let ring:[P2] = (0..<12).map { i in
                        let angle = Float(i)*Float.pi/6
                        return P2(cx+r*cos(angle),cz+r*sin(angle))
                    }
                    prism(ring,y+a,y+b,m,solid:a==0.09)
                }
                post(0.115,0.035,0.09,.steel)
                post(0.074,0.09,0.94,.red)
                post(0.079,0.94,0.975,.red)
            }
        }
    }
}

extension World {
    // photo-south-parking.jpg, looking across the truck ramp at the
    // P3 corner. Six planted storeys sit below the unplanted roof screen.
    // Reuse the ten 8.7 m pier bays. The depth changes along the long face,
    // bracket spacing and planter sections are estimates from the photograph.
    func addSouthRefinements() {
        addSouthLinkDetail()
        southPierFrontage()
        let levels = SouthGarage.heights
        // Follow the exposed end beyond the stair bay at z 407, then wrap
        // the corner. The photograph breaks the west face into two modules
        // and carries the second one past the corner without a post.
        struct Run { let a:P2, b:P2, u:P2, v:P2, courses:Int }
        let face:Float = -92.76, corner:Float = 429.76
        var runs = [
            Run(a:P2(face,SouthGarage.planters),b:P2(face,SouthGarage.moduleGap.lowerBound),
                u:P2(-92,SouthGarage.planters),v:P2(-92,SouthGarage.moduleGap.lowerBound),courses:4),
            Run(a:P2(face,SouthGarage.moduleGap.upperBound),b:P2(face,corner),
                u:P2(-92,SouthGarage.moduleGap.upperBound),v:P2(-92,429),courses:2),
            Run(a:P2(face,corner),b:P2(-90.42,corner),u:P2(-92,429),v:P2(-90.42,429),courses:1)]
        let depths:[Float] = [0.76,0.76,0.76,0.76,0.76,1.41,1.41,0.74,0.74,1.15,0.76]
        for i in 0..<10 {
            let x0 = i==0 ? -90.12 : -92+Float(i)*8.7+0.15, x1 = -92+Float(i+1)*8.7-0.15
            runs.append(Run(a:P2(x0,429+depths[i]),b:P2(x1,429+depths[i+1]),u:P2(x0,429),v:P2(x1,429),courses:3))
        }
        func member(_ p:P2,_ q:P2,_ h:Float,_ w:Float,_ t:Float,_ m:Mat) {
            beams.append(Beam(p0:V3(p.x,h,p.y),p1:V3(q.x,h,q.y),width:w,height:t,mat:m))
        }
        let foot = levels[1]-0.76, cap = levels[7]+1.84
        for (n,run) in runs.enumerated() {
            let a = run.a, b = run.b
            let dir = simd_normalize(b-a), normal = P2(-dir.y,dir.x)
            // A thin roof lip overhangs the louvred crown.
            member(a-dir*(n==0 ? 0 : 0.7)-normal*0.05,b+dir*(n==1 ? 0.55 : 0.7)-normal*0.05,cap,1.2,0.17,.canopy)
            for j in 0..<9 {
                member(a,b,levels[7]+0.67+Float(j)*0.125,0.15,0.05,.steel)
            }
            let columns = max(1,Int((simd_distance(a,b)/2.2).rounded()))
            for k in 0...columns {
                let t = Float(k)/Float(columns)
                if n==2 && k==0 { continue }
                let p = a+(b-a)*t-normal*0.25, q = run.u+(run.v-run.u)*t
                box(p.x-0.04,p.x+0.04,foot,cap,p.y-0.04,p.y+0.04,.pierFrame,solid:false)
                for y in levels.dropFirst() { member(q,p,y-0.38,0.09,0.14,.steel) }
            }
            for floor in 1...7 {
                let y = levels[floor]
                for row in 0..<(floor==7 ? 3 : 4) {
                    let h = y-0.54+Float(row)*0.487
                    let turn:Float = 0.19
                    let start = a-dir*(n==2 ? turn : 0), end = b+dir*(n==1 ? turn : 0)
                    member(start,end,h,0.387,0.11,.canopy)
                    member(a-normal*0.098,b-normal*0.098,h+0.105,0.19,0.056,.dark)
                    for j in 0..<run.courses {
                        let delta = (b-a)/Float(run.courses)
                        let p = a+delta*Float(j)
                        let k = (n*7+floor*5+row*3+j*2)%11
                        let height = 0.109+Float(k)*0.015
                        let offset = normal*(0.017+Float(k)*0.008)
                        member(p+dir*0.036+offset,p+delta-dir*0.036+offset,h+0.11,
                               0.287,height,k<5 ? .clippedHedge : .southPlanting)
                    }
                }
            }
        }
        // Pale fins mark each step between modules on the long face.
        for i in 0..<10 {
            let x = i==0 ? Float(-90.27) : -92+Float(i)*8.7
            box(x-0.1,x+0.1,foot,cap-0.09,429.1,429+depths[i]+0.1,.wallPanel,solid:false)
        }
        // Planters return below the ledge on either side of the entrance.
        for (z0,z1,rows) in [(Float(413.5),Float(418.6),4),(427.3,429.76,7)] {
            for row in 0..<rows {
                let h = 0.62+Float(row)*0.52
                member(P2(face,z0),P2(face,z1),h,0.36,0.1,.canopy)
                member(P2(face-0.03,z0+0.04),P2(face-0.03,z1-0.04),h+0.12,0.25,0.15,.southPlanting)
            }
        }
        box(-92.2,-92,3.05,foot,407.3,429,.wallPanel,solid:false)
    }

    // GSI seamlessphoto 18/232867–232868/103275–103276 shows two parallel
    // boundaries beyond the end of the park. Follow the quay axis rather
    // than the sightline in photo-south-parking.jpg. The open ends, mesh
    // pitch and sloping parapet heights are estimates from that photograph.
    private func southPierFrontage() {
        let fence:Float = -123.7, start:Float = 407, end:Float = 447
        overlay(Poly.rect(-139.2,fence,405,451),.parkPavers,y:0.086,t:0.012)
        solids.append(Solid(pts:Poly.rect(fence-0.11,fence+0.11,start,end),y0:0,y1:2.05))
        // In photo-south-parking.jpg the first yellow bay follows the
        // solid red lead-in. Nine yellow plates alternate with pairs
        // of red ones. The total pitch and clipped end are estimated.
        // The red web sits back under a dark folded lip. Section depths
        // and tie heights are estimates within the existing fence width.
        let bays = 33
        func post(_ i:Int) -> Float { start+(end-start)*Float(i)/Float(bays) }
        func marker(_ i:Int) -> Bool { i >= 7 && (i-7)%3 == 0 }
        for i in 0..<bays {
            let z = post(i)
            let yellow = marker(i)
            let halfWidth:Float = yellow ? 0.109 : 0.080
            box(fence-halfWidth,fence+halfWidth,0,0.36,z,post(i+1)-0.008,
                yellow ? .safetyYellow : .red,solid:false)
        }
        box(fence-0.098,fence+0.098,0.36,0.405,start,end,.pierFrame,solid:false)
        for h:Float in [0.405,1.99] {
            box(fence-0.056,fence+0.019,h,h+0.045,start,end,.steel,solid:false)
        }
        // A second rail just below the head and two thinner tension
        // wires run across the mesh behind the exposed post straps.
        for h:Float in [0.94,1.36,1.88] {
            let r:Float = h>1.8 ? 0.014 : 0.008
            box(fence-r,fence+r,h-r,h+r,start,end,.steel,solid:false)
        }
        for i in 0...bays {
            let z = post(i)
            box(fence-0.065,fence+0.032,0.405,2.05,z-0.036,z+0.036,.steel,solid:false)
            // Only the recessed red sections can take a face strap.
            let offset:Float = i==bays || marker(i) ? -0.052 : 0.052
            let s = z+offset
            box(fence-0.106,fence-0.078,0.135,0.36,s-0.029,s+0.029,.pierFrame,solid:false)
            box(fence-0.11,fence-0.052,0.285,0.51,s-0.031,s+0.031,.steel,solid:false)
            box(fence-0.11,fence+0.039,1.91,2.045,z-0.046,z+0.046,.pierFrame,solid:false)
        }
        // Clip the diagonal strands only at the outer frame. The centre
        // of each panel is open, so the masonry and rail remain visible.
        for direction:Float in [-1,1] {
            for i in -12..<320 {
                let z = start+Float(i)*0.125
                let low = max(start,z), high = min(end,z+1.56)
                func wire(_ s:Float) -> V3 {
                    V3(fence+direction*0.003,1.21+direction*(s-z-0.78),s)
                }
                beams.append(Beam(p0:wire(low),p1:wire(high),width:0.006,height:0.006,mat:.rail))
            }
        }

        // Three courses facing the apron, tapering to a low foot at
        // the landward end. The rail follows the slope above the cap.
        let wallX:Float = -120.55
        func cap(_ z:Float) -> Float { 1.23-0.042*max(0,z-422) }
        for i in 0..<40 {
            let z = start+Float(i)
            let h = cap(z+1)
            box(wallX-0.24,wallX+0.24,0,h,z,z+1,.concrete,solid:false)
            for course in 0..<3 {
                let base = Float(course)*0.39
                if base+0.075 >= h { break }
                let offset:Float = course==1 ? 0.5 : 0
                let a = z+offset
                let b = min(end,a+0.985)
                let top = min(base+0.374,cap(b)-0.015)
                box(wallX-0.285,wallX-0.237,base,top,a,b,.parkPavers,solid:false)
            }
            func rail(_ lift:Float,_ width:Float,_ height:Float,_ material:Mat) {
                let a = V3(wallX,cap(z)+lift,z)
                let b = V3(wallX,cap(z+1)+lift,z+1)
                beams.append(Beam(p0:a,p1:b,width:width,height:height,mat:material))
            }
            rail(-0.05,0.59,0.11,.concrete)
            rail(0.36,0.045,0.046,.canopy)
            rail(0.80,0.066,0.06,.canopy)
            box(wallX-0.032,wallX+0.032,cap(z),cap(z)+0.84,z-0.032,z+0.032,.canopy,solid:false)
        }
        box(wallX-0.032,wallX+0.032,cap(end),cap(end)+0.84,end-0.032,end+0.032,.canopy,solid:false)
        solids.append(Solid(pts:Poly.rect(wallX-0.24,wallX+0.24,start,end),y0:0,y1:2.09))

        // Continue the existing planted verge up to the turn. Leave the
        // full truck lane z=437.2…444.4 and the gallery crossing unobstructed.
        let p = P2(-108.6,430.09), q = P2(-108.6,434.7)
        box(-109.43,-107.77,0,0.19,p.y-0.03,q.y+0.06,.concrete)
        wall(p,q,0.19,0.89,.clippedHedge,t:1.46)
        hedges.append((p,q,0.89))
    }
}

// In the 1280 x 800 centre crop of photo-south-parking.jpg the end
// edges rise to the right (x 496 to 510 to 526). The former outward
// lean projected x 499 to 491 to 480. Reverse the rake within the
// same envelope, keeping the glazed return and end cap in place.
// Seams near x 173–197 and 365–398 fit z 321.5 and 390.5 on the
// 34.5 m service grid. The intermediate joints are estimates.
enum SouthParkShade {
    static let starts: [Float] = [229,252.5,287,321.5,356,390.5]
    static let feet: [Float] = [-105.31,-104.32]
    // Estimated from the two end caps and the last expansion joint.
    // Allow two 40 mm caps and 10 mm clear in the 990 mm stagger.
    static let lean: Float = 0.90
    static func stop(_ index:Int, end:Float = 407) -> Float {
        index+1 < starts.count ? starts[index+1]-0.43 : end
    }
}

extension World {
    // photo-south-parking.jpg, centre crop. A dark curtain-wall return
    // closes the end behind two silver solar shades. Exterior-only glazing
    // faces preserve the clear view out through the gallery and P3 links.
    func addSouthLinkDetail() {
        let end:Float = 407.22
        let left:Float = -103.31, right:Float = -92.14
        func part(_ x:Float,_ r:Float,_ h:Float,_ k:Float,_ a:Float,_ b:Float,_ m:Mat) {
            box(x,r,h,k,a,b,m,solid:false)
        }
        func pane(_ x:Float,_ r:Float,_ h:Float,_ k:Float,_ m:Mat) {
            bridgeFaces.append((V3(x,h,end),V3(r,h,end),V3(r,k,end),V3(x,k,end),m))
        }
        // In photo-south-parking.jpg the last light against P3 is about
        // half the width of the seven preceding ones. The heavy crossbars
        // align with the two shade heads around the corner. The finer lines
        // rising the other way are reflections, not additional transoms.
        pane(left,right,5.98,9.12,.thermalGlass)
        pane(left,right,9.42,20.42,.thermalGlass)
        pane(left,right,20.42,22.86,.thermalGlass)
        let bay = (right-left)/7.5
        // Dark backing behind the narrow silver pressure caps. The
        // recessed bars read nearly black against the reflected shelves
        // in photo-south-parking.jpg, especially just above the sill.
        for i in 0...7 {
            let x = left+Float(i)*bay
            part(x-0.062,x+0.062,5.93,21.18,end,end+0.065,.dark)
            part(x-0.034,x+0.034,5.93,20.4,end+0.065,end+0.126,.steel)
        }
        for y:Float in [8.22,13.97,17.99] {
            part(left,right,y-0.056,y+0.056,end,end+0.068,.dark)
            part(left,right,y-0.027,y+0.027,end+0.068,end+0.104,.steel)
        }
        // The silver return closes against the parking wall. Above the
        // projecting head only a narrow clerestory remains exposed.
        part(right-0.075,right+0.18,5.93,22.86,407.08,end+0.16,.shellMetal)
        part(left-0.055,right,21.17,22.86,end+0.012,end+0.15,.shellMetal)
        part(left-0.11,right,21.10,21.23,end,end+0.23,.canopy)
        for h:Float in [9.12,22.86] {
            part(left-0.24,right,h,h+0.22,406.97,end+0.24,.canopy)
            part(left-0.24,right,h-0.083,h,407.07,end+0.21,.pierFrame)
        }
        // The silver shelf below the narrow clerestory turns the corner
        // in photo-south-parking.jpg (x510…639, y409…453). The inset
        // dark lights follow the curtain-wall bays. Keep the return
        // inside the existing roof edge at z407.6. Depths estimated.
        let nose:Float = -104.62
        part(nose,left,20.40,20.62,229,end,.canopy)
        part(nose,right,20.40,20.62,end,407.60,.canopy)
        // The soffit matches the pale roof underside above it. Only
        // the recessed glazing carries the dark frame finish here.
        part(nose+0.055,left,20.32,20.40,229,end,.canopy)
        part(nose+0.055,right,20.32,20.40,end,407.55,.canopy)
        for i in 0...7 {
            let x = left+Float(i)*bay
            part(x-0.029,x+0.029,20.62,21.10,end+0.065,end+0.18,.steel)
        }
        // Park photo 18 and photo-south-parking.jpg show two distinct
        // ribbons of blue glass under deep, shaded heads. Leave the actual
        // pierPane windows exposed along the 2F and 4F gallery (E_S_all).
        // The two ribbons continue past the P3 connection to the end wall.
        func westFace(_ x:Float,_ h:Float,_ k:Float,_ start:Float,_ stop:Float,_ m:Mat) {
            bridgeFaces.append((V3(x,h,start),V3(x,h,stop),V3(x,k,stop),V3(x,k,start),m))
        }
        func strip(_ h:Float,_ split:Float,_ k:Float,_ start:Float) {
            westFace(left,split,k,start,end,.thermalGlass)
            westFace(left,h,split,391,end,.pierPane)
            for i in 0...110 {
                let z = 229+Float(i)*(178.0/110)
                if z<start { continue }
                // The 2F window line steps inward behind the projected sill.
                if h<10 && z<391 {
                    part(-101.82,-101.795,h,k,z-0.027,z+0.027,.pierFrame)
                } else {
                    part(left-0.043,left+0.04,h,k,z-0.027,z+0.027,.pierFrame)
                }
            }
        }
        strip(17.99,19.84,22.86,229)
        strip(5.98,8.22,9.12,243)
        part(left-0.025,-103.03,19.80,19.89,229,end,.dark)
        part(left-0.025,-101.79,8.19,8.25,243,end,.pierFrame)
        part(left,-101.79,5.95,8.22,390.94,391.02,.shellMetal)
        // Folded silver fascias return to the glazing on each side of
        // the narrow service lights. Lip and joint depths are estimates.
        part(-103.82,-101.74,5.43,5.98,243,407.18,.shellMetal)
        part(-103.86,-103.78,5.86,5.98,243,407.18,.pierFrame)
        part(-103.82,-103.25,5.34,5.43,243,407.18,.dark)
        // The sill turns from sunlit aluminium to a greyer return
        // above the driveway. The dark glazing bead runs around both
        // faces (photo x450 y615 and x574 y618).
        part(-103.82,right,5.43,5.98,407.18,end+0.24,.steel)
        part(-103.86,right,5.86,5.98,end+0.24,end+0.28,.pierFrame)
        part(-103.86,-103.78,5.86,5.98,407.18,end+0.24,.pierFrame)
        part(-103.82,right,5.34,5.43,407.18,end+0.24,.dark)
        part(-104.16,-103.60,9.12,9.42,229,407.15,.canopy)
        part(-104.16,-103.29,9.00,9.12,229,407.15,.pierFrame)
        part(-105.66,-105.58,22.78,23.18,228.4,407.6,.shellMetal)
        part(-105.69,-105.59,23.12,23.24,228.4,407.6,.canopy)
        part(-103.24,-102.84,23.52,23.68,229,391,.canopy)
        for i in 0...110 {
            let z = 229+Float(i)*(178.0/110)
            if z<391 { part(-102.91,-102.82,23.12,23.52,z-0.026,z+0.026,.steel) }
        }
        // Continue the dark head of the lower blade outside its ribs.
        // The reveal stops on both sides of every expansion joint.
        let lean = SouthParkShade.lean
        for (j,start) in SouthParkShade.starts.enumerated() {
            func shadow(_ h:Float) -> V3 {
                let x = SouthParkShade.feet[0]+lean*(h-10.16)/3.8
                // Five millimetres beyond the leading corner of each rib.
                return V3(x-(0.028+0.086*lean/3.8+0.005),h,start)
            }
            let low = shadow(13.04), high = shadow(13.97)
            let span = V3(0,0,SouthParkShade.stop(j)-start)
            bridgeFaces.append((low,low+span,high+span,high,.steel))
        }
        // The P3 shelves reflect in the recessed glass right up to the
        // blade caps in photo-south-parking.jpg. Keep the 160 mm setback.
        for (i,x) in SouthParkShade.feet.enumerated() {
            let y = 10.16+Float(i)*3.99
            let top = x+lean
            bridgeFaces.append((V3(x,y,407.06),V3(left,y,407.06),
                                V3(left,y+3.8,407.06),V3(top,y+3.8,407.06),.thermalGlass))
            beams.append(Beam(p0:V3(x,y,407.12),p1:V3(top,y+3.8,407.12),
                              width:0.13,height:0.17,mat:.canopy))
            for (j,start) in SouthParkShade.starts.enumerated() {
                let stop = SouthParkShade.stop(j,end:407.15)
                part(top-0.04,top+0.04,y+3.76,y+3.93,start,stop,.canopy)
            }
        }
    }
}
