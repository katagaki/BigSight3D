import Foundation
import simd

private func pts(_ c: Float...) -> [P2] {
    stride(from: 0, to: c.count - 1, by: 2).map { P2(c[$0], c[$0 + 1]) }
}

private func rect(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float) -> [P2] {
    Poly.rect(x0, x1, z0, z1)
}

// Centre lines of the six 1F entrance passages. Alternate sides along
// the spine. Floor registration and the lobby construction share axes.
enum EastGalleriaGrid {
    static let scale:Float = 1.0516
    static let south:[(Float,Float)] = [(263.5,300),(351.5,388),(439.5,477.5)]
    static let north:[(Float,Float)] = [(306.5,345),(394.5,433),(484,518.5)]
    static let axes:[Float] = (south+north).map { 391+(($0.0+$0.1)/2-391)*scale }.sorted()
    static let bay:Float = 8.78*scale
}

enum TowerPierGrid {
    static let top:Float = 27.3
    static let pitch = (top-0.55-World.deck)/22
}

extension World {
    private var north: Float { .pi }
    private var south: Float { 0 }
    private var east: Float { .pi / 2 }
    private var west: Float { -.pi / 2 }

    func buildLayout() {
        buildSite()
        buildDecks()
        ariakeTerminal()
        buildStation()
        buildRinkai()
        let mark = snapshot()
        buildTower()
        translate(since: mark, by: P2(0.8, 0))
        buildPlaza()
        buildConcourse()
        buildWest()
        buildSouth()
        buildLink()
        let east = snapshot()
        buildEast()
        scaleX(since: east, about: 391, by: eastScale)
        buildNewEast()
        buildEastLot()
        buildTeleports()
    }

    // Ariake terminal plans, registered to the quay and the covered bridge.
    // Terminal 3F is level with Event Plaza 2F. Intermediate rise is estimated.
    private func ariakeTerminal() {
        let d = World.deck, mid = d/2
        func beam(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:mat))
        }
        func vault(_ x0:Float,_ x1:Float,_ z:Float,_ span:Float,_ eave:Float,_ rise:Float,_ bays:Int) {
            func p(_ x:Float,_ j:Int) -> V3 {
                let t = Float(j)/16
                return V3(x,eave+4*rise*t*(1-t),z+span*(t-0.5))
            }
            for j in 0..<16 {
                let x = (x0+x1)/2
                beam(p(x,j),p(x,j+1),x1-x0,0.105,.canopy)
                for i in 0...bays {
                    let a = x0+(x1-x0)*Float(i)/Float(bays)
                    beam(p(a,j),p(a,j+1),0.105,0.24,.steel)
                }
            }
            for side:Float in [-1,1] {
                let edge = z+span*side/2
                box(x0,x1,eave-0.21,eave+0.07,edge-0.11,edge+0.11,.truss,solid:false)
            }
        }
        let bridge = rect(-123,-95,-70.5,-64.5)
        floor(bridge,y:d,.southStone,thickness:0.67)
        area("Water Bus Bridge","水上バス連絡橋",1,bridge,.outdoor,label:false)
        for z:Float in [-70.31,-64.69] {
            box(-123,-95,d-0.95,d-0.43,z-0.14,z+0.14,.bridgePier,solid:false)
            for i in 0...14 {
                let x = -122.8+Float(i)*1.965
                box(x-0.045,x+0.045,d,d+1.14,z-0.045,z+0.045,.rail)
                if i%2==0 {
                    columns(xs:[x],zs:[z],d,d+3.23,size:0.16,round:true,mat:.steel)
                    box(x-0.09,x+0.09,d+3.03,d+3.17,-70.35,-64.65,.steel,solid:false)
                    box(x-0.24,x+0.24,d+2.98,d+3.05,-68.35,-66.65,.light,solid:false)
                }
            }
        }
        vault(-123,-95,-67.5,6.24,d+3.24,0.5,14)
        for x:Float in [-122,-100] {
            columns(xs:[x],zs:[-69.6,-65.4],0,d-0.62,size:0.85,round:true,mat:.bridgePier)
            box(x-0.52,x+0.52,d-1.19,d-0.66,-70.38,-64.62,.truss,solid:false)
        }
        sign("水上バス  Water Bus  ↑",-95.16,d+2.66,-67.5,yaw:east,width:4.32,height:0.67)
        sign("東京ビッグサイト  Tokyo Big Sight  ↑",-122.92,d+2.66,-67.5,yaw:west,width:4.62,height:0.67)
        // Split the two upper slabs at the lift so its car can travel freely.
        let lift = P2(-138.5,-71.5)
        for y in [mid,d] {
            let westEdge:Float = y==mid ? -146 : -141
            for part in [rect(westEdge,-123,-96,-73),rect(-137,-123,-73,-70),
                         rect(westEdge,-123,-70,-61),rect(westEdge,-140,-73,-70)] {
                floor(part,y:y,.southStone,thickness:0.38)
            }
            // Curved north end overlooking the canal.
            var bow:[P2] = []
            for i in 0...24 {
                let t = Float(i)*Float.pi/24
                bow.append(P2(-133.5+10.5*cos(t),-96-10.5*sin(t)))
            }
            floor(bow,y:y,.southStone,thickness:0.38)
            if y==mid {
                for i in 0..<24 { wall(bow[i],bow[i+1],mid,d-0.38,.wallPanel,t:0.21) }
            }
        }
        for y:Float in [0,mid,d] {
            let top = y==d ? d+3.16 : y+mid
            // Suppress automatic perimeter rails at each lift landing.
            box(-137.24,-136.97,y-0.13,y+0.005,-72.42,-70.58,.steel)
            wallZ(x:-137,-73,-70,y,top,.steel,doors:[Door(-71.5,1.56,2.13)],t:0.13)
            sign("EV   "+String(Int((y/mid).rounded())+1)+"F",-136.91,y+2.28,-71.5,yaw:east,width:1.58,height:0.28)
            overlay(rect(-136.63,-136.09,-72.34,-70.66),.safetyYellow,y:y+0.019,t:0.013)
        }
        for z:Float in [-73,-70] { wallX(z:z,-140,-137,0,d+3.16,.wallPanel,t:0.14) }
        wallZ(x:-140,-73,-70,0,d+3.16,.wallPanel,t:0.14)
        box(-140.1,-136.9,d+3.16,d+3.35,-73.1,-69.9,.roof)
        addElevator(center:lift,doorX:-137,stops:[0,mid,d],half:1.5)
        elevators.last?.shipTerminal = true
        // Quay steps and the external flight along the roof deck.
        stairs(from:P2(-147.42,-105.4),to:P2(-147.42,-99.7),width:2.7,y0:0,y1:mid)
        floor(rect(-148.77,-146,-99.7,-92),y:mid,.southStone,thickness:0.36)
        stairs(from:P2(-147.42,-92),to:P2(-147.42,-86.3),width:2.7,y0:mid,y1:d,hollow:true,soffit:0.4)
        floor(rect(-148.77,-141,-86.3,-83.3),y:d,.southStone,thickness:0.36)
        for x:Float in [-148.7,-146.13] {
            for z:Float in [-98,-92.9,-85] {
                columns(xs:[x],zs:[z],0,z == -85 ? d-0.32 : mid-0.32,size:0.31,round:true,mat:.bridgePier)
            }
        }
        // Roof garden, rectangular skylights and the sheltered concourse.
        for x:Float in [-135.6,-131.1] {
            box(x-1.25,x+1.25,d,d+0.46,-99.2,-96.8,.concrete)
            box(x-1.13,x+1.13,d+0.46,d+0.54,-99.08,-96.92,.darkGlass,solid:false)
        }
        for z:Float in [-91,-80,-76] {
            box(-140.44,-138.34,d,d+0.46,z-1.96,z+1.96,.wallPanel)
            box(-140.34,-138.44,d+0.46,d+0.59,z-1.86,z+1.86,.grass,solid:false)
            plazaTrees.append(V3(-139.4,d+0.57,z))
            box(-138.28,-137.76,d+0.36,d+0.47,z-1.54,z+1.54,.cedar)
            for t:Float in [-1.2,1.2] { box(-138.24,-137.8,d,d+0.36,z+t-0.08,z+t+0.08,.steel) }
        }
        for z:Float in [-85,-67,-49] {
            vault(-135.7,-122.54,z,18,10.18,1.54,5)
            for x:Float in [-135.28,-123.15] {
                for j in 0..<12 {
                    let a = z-9+Float(j)*1.5
                    let t = (Float(j)+0.5)/12
                    let h = 10.14+6.16*t*(1-t)
                    box(x-0.045,x+0.045,9.04,h,a,a+1.5,.pierPane,solid:false)
                    box(x-0.08,x+0.08,8.99,h,a-0.038,a+0.038,.truss,solid:false)
                }
                box(x-0.1,x+0.1,8.93,9.1,z-9,z+9,.truss,solid:false)
            }
        }
        for z:Float in [-94,-88,-82,-76,-70.8,-64.2,-58,-52,-46,-40] {
            let xs:[Float] = z == -70.8 ? [-123.28] : [-135.2,-123.28]
            for x in xs {
                let t = (z+94).truncatingRemainder(dividingBy:18)/18
                columns(xs:[x],zs:[z],0,10.18+6.16*t*(1-t),size:0.32,mat:.bridgePier)
            }
        }
        box(-135.36,-122.96,0,9.06,-61,-40,.southFascia)
        for x:Float in [-135.43,-122.89] {
            for i in 0..<12 {
                let z = -60.56+Float(i)*1.69
                box(x-0.07,x+0.07,3.3,8.69,z,z+1.59,.darkGlass,solid:false)
                for h:Float in [4.6,5.92,7.26] { box(x-0.09,x+0.09,h,h+0.05,z,z+1.59,.rail,solid:false) }
            }
        }
        wallZ(x:-123,-96,-61,mid,d-0.38,.pierPane,t:0.12)
        wallZ(x:-141,-96,-61,mid,d-0.38,.clearPane,doors:[Door(-83,3,2.27),Door(-66,2.3,2.27)],t:0.12)
        wallX(z:-61,-141,-123,mid,d-0.38,.wallPanel,t:0.17)
        for z in stride(from:Float(-96),through:-62,by:2) {
            for x:Float in [-141,-123] { box(x-0.09,x+0.09,mid,d-0.36,z-0.04,z+0.04,.steel,solid:false) }
        }
        sign("有明客船ターミナル",-141.13,4.89,-92,yaw:west,width:7.35,height:0.82)
        sign("有明客船ターミナル  Ariake Passenger Ship Terminal",-122.82,4.66,-80,yaw:east,width:10.3,height:0.78)
        sign("水上バス  1F  ↓     待合所  2F",-135.1,d+2.84,-67.5,yaw:east,width:4.68,height:0.62)
        box(-135.33,-135.14,d+2.47,d+3.38,-70.1,-64.9,.steel,solid:false)
        // Quayside seating and the outdoor deck beyond the glazing.
        for z:Float in [-92,-78,-64] {
            box(-140.36,-139.63,mid+0.67,mid+0.76,z-2.48,z+2.48,.cedar)
            for i in 0..<4 {
                let a = z-1.86+1.24*Float(i)
                box(-139.37,-138.92,mid+0.4,mid+0.48,a-0.23,a+0.23,.dark)
                box(-138.96,-138.9,mid+0.4,mid+0.82,a-0.23,a+0.23,.dark)
                for side:Float in [-1,1] {
                    let b = a+side*0.19
                    box(-139.21,-139.14,mid,mid+0.42,b-0.03,b+0.03,.steel)
                    box(-140.07,-139.99,mid,mid+0.68,b-0.03,b+0.03,.steel)
                }
            }
        }
        for x:Float in [-137,-129] {
            for z:Float in [-90,-82,-76,-66] {
                box(x-0.17,x+0.17,d-0.44,d-0.38,z-0.92,z+0.92,.light,solid:false)
            }
        }
        for z:Float in [-94,-85,-76,-67,-61] {
            columns(xs:[-145,-141],zs:[z],0,mid-0.36,size:0.48,round:true,mat:.bridgePier)
        }
        // Pitched boarding shelters behind the floating pier, and the lower
        // vaults and ochre posts along the waterfront approach.
        for z:Float in [-57,-47,-37] {
            vault(-149.8,-135.4,z,10,3.52,0.93,5)
            for x:Float in [-149.08,-142.8,-135.88] {
                columns(xs:[x],zs:[z-4.71,z+4.71],0,3.62,size:0.43,round:true,mat:.khaki)
                columns(xs:[x],zs:[z-4.71,z+4.71],0,0.29,size:0.53,round:true,mat:.rail)
            }
            box(-149.53,-135.52,3.31,3.54,z-4.87,z-4.62,.truss,solid:false)
        }
        for i in 0..<24 {
            let z = -106+Float(i)*3.9
            box(-150.07,-149.86,0,1.07,z-0.04,z+0.04,.steel)
        }
        for z:Float in [-89,-82,-76,-61,-55,-33] {
            trees.append(P2(-122,z))
            box(-122.73,-121.48,0,0.29,z-1.35,z+1.35,.concrete)
            box(-122.67,-121.55,0.29,0.38,z-1.26,z+1.26,.grass,solid:false)
        }
        // Ground passage runs from the lift down the quay to the pontoon.
        box(-150,-136,-1.5,0,-109,-12,.bridgePier)
        overlay(rect(-149.9,-135.5,-109,-24),.southStone,y:0.01,t:0.02)
        box(-135.22,-123.02,0,mid-0.38,-94,-74,.wallPanel)
        for z:Float in [-93,-87,-81,-75] {
            box(-123.01,-122.95,0.63,2.2,z-0.86,z+0.86,.darkGlass,solid:false)
        }
        for z:Float in [-70,-62,-54,-46] {
            sign("桟橋  Pier  →",-135.6,1.62,z,yaw:west,width:2.05,height:0.41)
            box(-135.56,-135.39,0,2.17,z-1.07,z+1.07,.steel)
        }
        let pier = pts(-149,-43,-163,-43,-163,-46,-202,-46,-202,-37,-163,-37,-163,-40,-149,-40)
        floor(pier,y:0,.southStone,thickness:0.37,rail:false)
        for (a,b,w) in [(Float(-202),Float(-163),Float(8.4)),(-163,-149,3.2)] {
            vault(a,b,-41.5,w,3.08,0.64,Int((b-a)/3))
            for side:Float in [-1,1] {
                let z = -41.5+side*(w/2-0.22)
                for x in stride(from:a+0.47,to:b,by:4.72) {
                    columns(xs:[x],zs:[z],0,3.17,size:w>4 ? 0.21 : 0.16,round:true,mat:.truss)
                }
                wall(P2(a,z),P2(b,z),0,0.12,.dark,t:0.23)
                wall(P2(a,z),P2(b,z),0.12,1.03,.clearPane,t:0.06)
                box(a,b,1.02,1.09,z-0.053,z+0.053,.rail,solid:false)
            }
        }
        for x:Float in [-163,-157] {
            columns(xs:[x],zs:[-44.6,-38.4],-0.5,6.6,size:0.62,round:true,mat:.dark)
            box(x-0.24,x+0.24,6.2,6.57,-44.6,-38.4,.dark,solid:false)
        }
        for z:Float in [-44.6,-38.4] { box(-163,-157,6.2,6.57,z-0.19,z+0.19,.dark,solid:false) }
        for side:Float in [-1,1] {
            let z = -41.5+side*2.64
            box(-163.14,-162.88,0,1.07,z-1.39,z+1.39,.rail)
        }
        box(-202,-201.85,0,1.1,-45.7,-37.3,.rail)
        for z in [(Float(-109),Float(-43)),(-40,-12)] {
            box(-150.01,-149.91,0,1.05,z.0,z.1,.clearPane)
            box(-150.05,-149.87,1.04,1.12,z.0,z.1,.rail,solid:false)
        }
        area("Ariake Pier","有明桟橋",0,pier,.outdoor,label:false)
        area("Ariake Quay","有明客船ターミナル",0,rect(-150,-123,-109,-24),.outdoor,label:false)
        areas.append(Area(name:"Ariake Terminal",jp:"有明客船ターミナル",level:1,pts:pts(-141,-107,-123,-107,-123,-61,-141,-61,-141,-83.3,-148.77,-83.3,-148.77,-86.3,-141,-86.3),zone:.outdoor,floorOverride:"3F"))
    }

    // Media tower, guide_sign p. 1. The 9.25 m dimension excludes the
    // concrete supports. The offset and orientation follow the aerial view.
    private func gardenDirectory() {
        let center = P2(-86,-113)
        let u = simd_normalize(P2(1,1)), v = P2(-u.y,u.x)
        let ground:Float = 0.14, base:Float = 1.74, span:Float = 9.25
        let radius = span/2, top = base+span
        func square(_ origin:P2,_ w:Float) -> [P2] {
            [origin-u*w-v*w,origin+u*w-v*w,origin+u*w+v*w,origin-u*w+v*w]
        }
        func at(_ p:P2,_ y:Float) -> V3 { V3(p.x,y,p.y) }
        func rod(_ a:V3,_ b:V3,_ size:Float = 0.052) {
            beams.append(Beam(p0:a,p1:b,width:size,height:size,mat:.portalRod))
        }
        prism(square(center,5.63),0.09,ground,.parkPavers,solid:false)
        // Head clearance under the bottom chord is less than standing height.
        solids.append(Solid(pts:square(center,radius),y0:ground,y1:top))
        for side:Float in [-1,1] {
            let row = center+u*(side*2.60)
            for end:Float in [-1,1] {
                let c = row+v*(end*2.60)
                let foot = square(c,0.96), neck = square(c,0.78)
                prism(foot,ground,0.87,.bridgePier,solid:false)
                for i in 0..<4 {
                    let j = (i+1)%4
                    bridgeFaces.append((at(foot[i],0.87),at(neck[i],1.29),
                                        at(neck[j],1.29),at(foot[j],0.87),.bridgePier))
                }
                prism(neck,1.29,base,.bridgePier,solid:false)
                prism(square(c,0.72),base-0.02,base+0.06,.steel,solid:false)
            }
            for axis in [u,v] {
                let c = center+(axis == v ? u : v)*(side*2.6)
                beams.append(Beam(p0:at(c-axis*4.56,base),p1:at(c+axis*4.56,base),
                                  width:0.19,height:0.19,mat:.canopy))
            }
        }
        // The paired outer posts wrap both sides of each corner.
        // The inner frame shares a single vertical at each return.
        let step:Float = 1.8
        for normal in [-u,v,u,-v] {
            let faceAxis = V3(normal.x,0,normal.y)
            let right = P2(normal.y,-normal.x)
            func point(_ x:Float,_ y:Float,_ depth:Float = 0) -> V3 {
                at(center+normal*(4.5-depth)+right*x,base+0.125+y)
            }
            for i in 0...5 {
                let x = Float(i)*step-4.5, y = Float(i)*step
                for offset:Float in [-0.095,0.095] {
                    rod(point(x+offset,-0.095),point(x+offset,9.095),0.06)
                    rod(point(-4.595,y+offset),point(4.595,y+offset),0.06)
                }
                if i < 5 {
                    rod(point(x*0.85,0,0.675),point(x*0.85,9,0.675))
                }
                rod(point(-3.825,y,0.675),point(3.825,y,0.675))
                for j in 0..<5 {
                    let t = Float(j)*step-4.5
                    rod(point(t,y),point(t*0.85,y,0.675),0.043)
                    if i < 5 {
                        rod(point(t,y),point(t*0.85,y+step,0.675),0.042)
                        let mid = point(t+0.9,y+0.9,0.04)
                        for dx:Float in [0.1,1.7] {
                            for dy:Float in [0.1,1.7] {
                                rod(point(t+dx,y+dy),mid,0.041)
                            }
                        }
                        rod(mid-faceAxis*0.045,mid+faceAxis*0.045,0.14)
                    }
                }
            }
            func sheet(_ name:String,_ x:Float,_ y:Float,_ w:Float,_ h:Float) {
                let p = point(x,y,-0.14)
                // Fabric back and perimeter ties remain visible through the lattice.
                let a = point(x-w/2,y-h/2,-0.126), b = point(x+w/2,y-h/2,-0.126)
                let up = V3(0,h,0)
                bridgeFaces.append((a,b,b+up,a+up,.canopy))
                let ties = Int((w/0.85).rounded())
                for j in 0...ties {
                    let q = x-w/2+Float(j)*w/Float(ties)
                    for side:Float in [-1,1] {
                        let edge = y+side*h/2
                        rod(point(q,edge,-0.126),point(q,edge+side*0.1),0.016)
                    }
                }
                for side:Float in [-1,1] {
                    let edge = x+side*w/2
                    let post = abs(edge)<1 ? Float(0) : side*4.405
                    for j in 0...Int(h/0.75) {
                        let q = y-h/2+Float(j)*h/Float(Int(h/0.75))
                        rod(point(edge,q,-0.126),point(post,q),0.016)
                    }
                }
                sign(name,p.x,p.y,p.z,yaw:atan2(normal.x,normal.y),width:w,height:h)
            }
            if normal == -v {
                rod(point(0,3.6),point(0,9),0.06)
                for i in 0..<6 {
                    sheet("Media bay "+String(i),i < 3 ? -2.2 : 2.2,8.1-Float(i%3)*step,4.25,1.55)
                }
            } else if normal != u {
                sheet("Media exhibition",0,6.3,8.65,5.1)
            }
            if normal != u { sheet("Garden transit",0,2.7,8.65,1.55) }
        }
    }

    // F2 shows the square opening centred on the four F1 island supports.
    // The upper grid is open to the sky between the white lattice chords.
    private func eventCourt() {
        let d = World.deck, cx:Float = -70.025, cz:Float = -46.925
        func bar(_ a:V3,_ b:V3,_ size:Float,_ mat:Mat = .canopy) {
            beams.append(Beam(p0:a,p1:b,width:size,height:size,mat:mat))
        }
        for side:Float in [-1,1] {
            let x = cx+side*5.13, z = cz+side*5.13
            for i in -4...4 {
                let t = Float(i)*1.26
                box(x-0.043,x+0.043,d,d+1.14,cz+t-0.04,cz+t+0.04,.rail,solid:false)
                box(cx+t-0.04,cx+t+0.04,d,d+1.14,z-0.043,z+0.043,.rail,solid:false)
            }
            box(x-0.15,x+0.15,d-0.86,d+0.2,cz-5.27,cz+5.27,.wallPanel,solid:false)
            box(cx-5.26,cx+5.26,d-0.86,d+0.2,z-0.15,z+0.15,.wallPanel,solid:false)
            for s:Float in [-1,1] {
                let a = cx+6.775*side, b = cz+6.725*s
                columns(xs:[a],zs:[b],d,d+0.51,size:1.42,round:true,mat:.bridgePier)
                columns(xs:[a],zs:[b],d+0.51,d+3.91,size:0.75,round:true,mat:.canopy)
                columns(xs:[a],zs:[b],d+3.85,d+4.13,size:1.1,round:true,mat:.steel)
                for u:Float in [-1,1] {
                    bar(V3(a,d+2.94,b),V3(a+u*2.46,d+4.62,b),0.15)
                    bar(V3(a,d+2.94,b),V3(a,d+4.62,b+u*2.38),0.15)
                }
                if s<0 { bar(V3(a,d+4.57,cz-11.2),V3(a,d+4.57,cz+11.2),0.27) }
                if side<0 { bar(V3(cx-11.2,d+4.57,b),V3(cx+11.2,d+4.57,b),0.27) }
            }
        }
        // A double layer of square bays joined by four diagonals per node.
        func point(_ i:Int,_ j:Int,_ high:Bool) -> V3 {
            let t:Float = high ? 5 : 4.5
            return V3(cx+(Float(i)-t)*2.24,d+(high ? 6.26 : 4.82),cz+(Float(j)-t)*2.24)
        }
        for high in [false,true] {
            let n = high ? 10 : 9
            for i in 0...n {
                bar(point(i,0,high),point(i,n,high),0.087)
                bar(point(0,i,high),point(n,i,high),0.087)
                if high { continue }
                for j in 0...n {
                    for u in 0...1 {
                        for v in 0...1 {
                            bar(point(i,j,false),point(i+u,j+v,true),0.056)
                        }
                    }
                }
            }
        }
        // Timber bench rings around the tree pots along the covered route.
        for x:Float in [-87.5,-80.8,-74.1,-67.4,-60.7,-54] {
            let z:Float = -61.5
            columns(xs:[x],zs:[z],d,d+0.35,size:2.27,round:true,mat:.dark)
            columns(xs:[x],zs:[z],d+0.35,d+0.46,size:2.85,round:true,mat:.cedar)
            columns(xs:[x],zs:[z],d+0.46,d+1.35,size:1.36,round:true,mat:.wood)
            columns(xs:[x],zs:[z],d+1.35,d+1.38,size:1.27,round:true,mat:.grass)
            for i in 0..<24 {
                let a = Float(i)*Float.pi/12, n = P2(cos(a),sin(a))
                let p = P2(x,z)+n*0.68, q = P2(x,z)+n*1.38
                bar(V3(p.x,d+0.46,p.y),V3(q.x,d+0.46,q.y),0.014,.dark)
            }
            plazaTrees.append(V3(x,d+1.37,z))
        }
    }

    // The garden sits below the diagonal station approach, between the
    // railway and the terminal. Keep both cross paths open through the hedges.
    private func stationGarden() {
        let garden = pts(-103,-156.5,-31.6,-156.5,-31.6,-120,-47,-120,-54,-117,-79,-117,-86,-105,-103,-105)
        area("Station Garden","駅前緑地",0,garden,.outdoor,label:false)
        overlay(garden,.gardenLawn,y:0.084,t:0.02)
        func path(_ line:[P2], _ width:Float) {
            ribbons.append(Ribbon(line:line,width:width,y:0.119,thickness:0,mat:.parkPavers))
        }
        let cross = [P2(-105,-129),P2(-30,-132)]
        let diagonal = [P2(-64,-157),P2(-81.6,-124)]
        path(cross,3.15)
        path(diagonal,2.8)
        path([P2(-105,-132),P2(-90,-147),P2(-83,-153),P2(-76,-155),P2(-30,-155)],2.6)
        path([P2(-105,-148),P2(-105,-45),P2(-104,-32),P2(-106,-18)],3.3)
        let axis = simd_normalize(P2(1,1.04))
        for row in 0..<5 {
            let a = P2(-88+Float(row)*4.7,-152)
            let length = min((-119-a.y)/axis.y,(-34-a.x)/axis.x)
            var start:Float?
            func finish(_ t:Float) {
                guard let s = start else { return }
                start = nil
                if t-s < 1 { return }
                let p = a+axis*s, q = a+axis*t
                let h:Float = row.isMultiple(of:2) ? 1.32 : 0.86
                wall(p,q,0.1,h,.clippedHedge,t:1.46)
                hedges.append((p,q,h))
                if row.isMultiple(of:2) {
                    for u in stride(from:s+2.3,to:t-1.7,by:4.65) {
                        gardenTrees.append(a+axis*u)
                    }
                }
            }
            for j in 0...Int(length*5) {
                let t = Float(j)/5, p = a+axis*t
                let dx = abs(p.y+129+0.04*(p.x+105))
                let dz = abs(p.x+64+(p.y+157)*24/45)
                if dx<2.4 || dz<2.75 || simd_distance(p,P2(-37,-133.5))<4.3 {
                    finish(t)
                } else if start == nil { start = t }
            }
            finish(length)
        }
        for x:Float in [-79,-72,-59,-49,-40] { gardenTrees.append(P2(x,-151.7)) }
        path([P2(-81.6,-124),P2(-89,-122),P2(-96,-115),P2(-99,-110),P2(-105,-113)],2.8)
        // Lower hedge beds between the transverse walk and the directory.
        let bedsBySign = [(P2(-101,-126),P2(-95,-120)),(P2(-96,-126),P2(-92.5,-122.5)),
                          (P2(-101,-121),P2(-98,-118)),(P2(-94,-110),P2(-91,-107))]
        for (p,q) in bedsBySign {
            wall(p,q,0.1,0.93,.clippedHedge,t:1.46)
            hedges.append((p,q,0.93))
            gardenTrees.append(p+(q-p)*0.4)
        }
        area("Waterfront Walk","海側歩道",0,rect(-107,-103.4,-147,-33),.outdoor,label:false)
        area("Palm Walk","海側歩道",0,rect(-125,-117.6,-107,-50),.outdoor,label:false)
        path([P2(-121,-107),P2(-121,-52)],4.8)
        // Paired raking supports flare out to the underside of the station deck.
        for i in 0..<3 {
            let center = P2(-60-Float(i)*13,-112-Float(i)*13)
            let n = P2(-axis.y,axis.x)
            for side:Float in [-1,1] {
                let bottom = center+n*(side*0.46), top = center+n*(side*2.55)
                beams.append(Beam(p0:V3(bottom.x,0.32,bottom.y),p1:V3(top.x,4.45,top.y),
                                  width:1.4,height:0.4,mat:.bridgePier))
                let c = center+n*(side*0.86)
                solids.append(Solid(pts:rect(c.x-0.56,c.x+0.56,c.y-0.56,c.y+0.56),y0:0,y1:2))
            }
        }

        // The deck girders finish over round piers on the waterfront side.
        for z:Float in [-72.85,-67.55,-53.65,-40.2] {
            columns(xs:[-91.9],zs:[z],0,4.15,size:1.25,round:true,mat:.bridgePier)
            columns(xs:[-91.9],zs:[z],3.82,4.18,size:1.56,round:true,mat:.bridgePier)
        }
        box(-92.39,-91.41,4.14,4.8,-74.9,-25,.bridgePier,solid:false)
        overlay(rect(-106.5,-91,-49,-41),.terminalRoad,y:0.116,t:0.012)
        for z:Float in [-48.56,-41.44,-45] {
            let p = P2(-106.5,z), q = P2(-91,z)
            ribbons.append(Ribbon(line:[p,q],width:0.14,y:0.136,thickness:0,mat:.lotStripe))
        }
        // Flush brick crossing and footway lamps at the mouth of the driveway.
        overlay(rect(-106.6,-103.34,-49.23,-40.77),.crossingBrick,y:0.137,t:0.01)
        for x:Float in [-106.28,-118.96] {
            for z:Float in [-98,-74,-50,-32] where x > -110 || z < -52 {
                columns(xs:[x],zs:[z],0,0.43,size:0.23,round:true,mat:.steel)
                columns(xs:[x],zs:[z],0.4,3.58,size:0.105,round:true,mat:.steel)
                columns(xs:[x],zs:[z],3.55,3.64,size:0.39,round:true,mat:.dark)
                columns(xs:[x],zs:[z],3.64,3.91,size:0.32,round:true,mat:.ivory)
                columns(xs:[x],zs:[z],3.91,4.01,size:0.66,round:true,mat:.steel)
                columns(xs:[x],zs:[z],4.01,4.07,size:0.44,round:true,mat:.steel)
            }
        }
        for z:Float in [-51,-39] {
            columns(xs:[-105.92],zs:[z],0,1.16,size:0.2,round:true,mat:.steel)
            columns(xs:[-105.92],zs:[z],0.82,0.98,size:0.218,round:true,mat:.safetyYellow)
        }
        let beds:[(Float,Float)] = [(-102,-51),(-39,-20)]
        for (l,r) in beds {
            box(-103.23,-95.55,0.06,0.19,l,r,.concrete)
            overlay(rect(-103.1,-95.69,l+0.13,r-0.13),.gardenLawn,y:0.19,t:0.04)
            let p = P2(-96.62,l+0.72), q = P2(-96.62,r-0.72)
            wall(p,q,0.2,1.02,.clippedHedge,t:1.46)
            hedges.append((p,q,1.02))
        }
        for (i,z) in ([Float(-96),-81,-73,-53,-37,-24]).enumerated() {
            let x:Float = -102.18
            let height:Float = 11.8+0.74*sin(Float(i)*2.1)
            columns(xs:[x],zs:[z],0.21,height,size:0.46,round:true,mat:.palmBark)
            palms.append(V3(x,height,z))
        }
        for z:Float in [-100,-88,-76,-58,-34,-31,-27] { trees.append(P2(-98.7,z)) }
    }

    private func buildSite() {
        box(-4000, 4000, -3, -0.4, -4000, -553, .water)
        box(-4000, 4000, -3, -0.4, -537.5, 4000, .water)
        box(-4000, -10, -3, -0.4, -553, -537.5, .water)
        box(191, 4000, -3, -0.4, -553, -537.5, .water)
        prism(rect(-1500, 1500, -1500, -553), -4, 0, .ground)
        prism(rect(-1500, -10, -553, -537.5), -4, 0, .ground)
        prism(rect(191, 1500, -553, -537.5), -4, 0, .ground)
        prism(pts(-1500, -537.5, 1500, -537.5, 1500, -300, 951, -241, 744, 92, 552, 194, 521, 302, 394, 737,
                  -130, 977, -147, 961, -148, 586, -140, 450, -140, -12, -151, -110, -1500, -110), -4, 0, .ground)
        prism(pts(-947, -9, -946, 1002, -945, 1482, -932, 1499, -911, 1485, -886, 1440, -859, 1456, -850, 1471,
                  -756, 1410, -738, 1436, -717, 1423, -601, 1346, -549, 1310, -525, 1342, -446, 1307, -474, 1120,
                  -445, 1114, -472, 952, -446, 947, -452, 559, -448, -12), -4, 0, .ground)
        overlay(rect(-100, 62, -150, 62), .paving, y: 0.03, t: 0.03)
        overlay(rect(-140, -112, 0, 450), .paving, y: 0.03, t: 0.03)

        for (x, z, r) in [(Float(57), Float(-130.6), Float(2.5)), (82, -133.5, 1.9), (101.5, -133.8, 1.4),
                          (94.5, -119.8, 2.2), (126.3, -127.5, 2.7)] {
            let ring = (0..<14).map { i -> P2 in
                let a = Float(i) / 14 * 2 * .pi
                return P2(x + cos(a) * r, z + sin(a) * r)
            }
            prism(ring, 0, 0.45, .concrete)
            overlay(ring.map { P2(x, z) + ($0 - P2(x, z)) * 0.86 }, .water, y: 0.45, t: 0.03)
        }
        for (x, flag) in [(Float(14.5), Mat.canopy), (17.5, .canopy)] {
            columns(xs:[x],zs:[-150],0,World.deck+9,size:0.14,round:true,mat:.rail)
            columns(xs:[x],zs:[-150],0,0.5,size:0.52,round:true,mat:.concrete)
            box(x, x + 2.4, World.deck + 7.3, World.deck + 8.9, -150.02, -149.98, flag, solid: false)
        }
        box(15.3, 16.1, World.deck + 7.7, World.deck + 8.5, -150.05, -149.95, .red, solid: false)
        for x in stride(from: Float(-45), through: 45, by: 6) where x>15 {
            trees.append(P2(x, -124))
        }
        stationGarden()
        gardenDirectory()
        pierPark()
        for z in stride(from:Float(410),through:450,by:10) { trees.append(P2(-114,z)) }
        for z in stride(from: Float(-140), through: -122, by: 9) {
            trees.append(P2(62, z))
        }
    }

    // The 1F drawing locates the apertures. Sheet 2 shows diagonal
    // subdivisions within a five-module grid. The rise is estimated.
    private func plazaSkylight(_ light:PlazaSkylight) {
        let d = World.deck, n = PlazaSkylight.bays
        let a = light.corner, b = light.plan(n,0), c = light.plan(0,n)
        floor([b,light.plan(n,n),c],y:d,.plazaField,rail:false)
        // Mitre the three curb segments so the coping stays continuous
        // around both acute corners, including the reveal below the deck.
        let vertices = [a,b,c]
        let extend = 1+sqrt(Float(2))
        let offsets = [P2(-1,-1),P2(extend,-1),P2(-1,extend)].map { $0*light.direction }
        for i in vertices.indices {
            let j = (i+1)%3, p = vertices[i], q = vertices[j]
            func course(_ width:Float,_ low:Float,_ high:Float,_ mat:Mat) {
                let vp = offsets[i]*(width/2), vq = offsets[j]*(width/2)
                prism([p-vp,q-vq,q+vq,p+vp],d+low,d+high,mat)
            }
            course(0.44,-1.01,-0.91,.steel)
            course(0.38,-0.91,0.12,.bridgePier)
            course(0.29,0.12,0.81,.westLining)
            course(0.34,0.81,0.86,.dark)
            course(0.41,0.86,0.94,.shellMetal)
            let count = Int((simd_distance(p,q)/1.15).rounded())
            for k in 1..<count {
                let t = Float(k)/Float(count)
                let u = p+(q-p)*t
                wall(u-(q-p)*0.002,u+(q-p)*0.002,d+0.12,d+0.81,.pierFrame,t:0.31)
            }
        }
        func frame(_ p:V3,_ q:V3,_ width:Float) {
            let offset = V3(0,width*0.65,0)
            beams.append(Beam(p0:p-offset,p1:q-offset,width:width,height:width,mat:.shellMetal))
        }
        let top = light.vertex(0,0), toe = V3(a.x,d+0.94,a.y)
        for end in [light.vertex(n,0),light.vertex(0,n)] {
            plazaGlass.append((toe,top,end))
            frame(top,end,0.12)
            for i in 0..<n {
                let v = top+(end-top)*(Float(i)/Float(n))
                box(v.x-0.044,v.x+0.044,d+0.93,v.y,v.z-0.044,v.z+0.044,.steel,solid:false)
            }
        }
        for i in 0..<n {
            for j in 0..<(n-i) {
                let p = light.vertex(i,j), q = light.vertex(i+1,j), r = light.vertex(i,j+1)
                plazaGlass.append((p,q,r))
                if i+j+1 < n { plazaGlass.append((q,light.vertex(i+1,j+1),r)) }
                if j > 0 { frame(p,q,0.068) }
                if i > 0 { frame(p,r,0.068) }
                frame(q,r,i+j+1 == n ? 0.12 : 0.047)
            }
        }
        // The stair-side light beside Event Plaza has no planting on
        // the tower side. Keep the passage beside the lift unobstructed.
        if a.y < -100 {
            let normal = light.direction/sqrt(Float(2))
            for t:Float in [0.21,0.5,0.79] {
                let p = b+(c-b)*t+normal*1.52
                func pot(_ radius:Float,_ low:Float,_ high:Float,_ mat:Mat) {
                    let outline = (0..<12).map { k -> P2 in
                        let angle = Float(k)*Float.pi/6
                        return p+P2(cos(angle),sin(angle))*radius
                    }
                    prism(outline,d+low,d+high,mat)
                }
                pot(0.52,0,0.14,.dark)
                pot(0.62,0.14,0.65,.cedar)
                pot(0.65,0.65,0.72,.steel)
                pot(0.56,0.72,0.74,.dark)
                plazaTrees.append(V3(p.x,d+0.74,p.y))
            }
        }
    }

    // Facility guide, 1F and 2F plans. The four triangular wells surround
    // the cross aisle between the two inner rows of terminal columns.
    private func plazaCrossing(from apron:Float) {
        let d = World.deck, axis = P2(0.6,-70.2)
        let inner:Float = 5.05, cross:Float = 3.64, span:Float = 10.82
        let half = inner+span, depth = cross+span
        let left = axis.x-half, right = axis.x+half
        let front = axis.y-depth, rear = axis.y+depth
        // Leave the whole perimeter of the approach on automatic edge rails.
        // The opening edges have their own inclined parapets.
        let corners = PlazaSkylight.all.filter { $0.corner.y < front }
        slab(-46.5,49,apron,front,holes:corners.map { $0.cut },y:d,mat:.plazaField,rail:true)
        for light in corners { plazaSkylight(light) }
        floor(rect(-46.5,49,rear,-49),y:d,.plazaField)
        floor(rect(-46.5,left,front,rear),y:d,.plazaField)
        floor(rect(right,49,front,rear),y:d,.plazaField)
        floor(rect(left,right,axis.y-cross,axis.y+cross),y:d,.plazaField,rail:false)
        overlay(rect(-1.6,3.2,-117.9,-8.5),.plazaTile,y:d+0.005,t:0.025)
        for z:Float in [-111.5,-70.2] {
            overlay(rect(-2.15,3.75,z-2.95,z+2.95),.plazaInlay,y:d+0.031,t:0.009)
        }
        for sz:Float in [-1,1] {
            let za = axis.y+sz*cross, zb = axis.y+sz*depth
            floor(rect(axis.x-inner,axis.x+inner,min(za,zb),max(za,zb)),y:d,.plazaField,rail:false)
            for sx:Float in [-1,1] {
                func point(_ x:Float,_ z:Float)->P2 { axis+P2(sx*x,sz*z) }
                floor([point(half,cross),point(half,depth),point(inner,depth)],y:d,.plazaField,rail:false)
                // Expand all three edges by the same normal offset, including the diagonal.
                let flare:Float = 0.77
                let extra = flare*(1+sqrt(Float(2)))
                let base = [point(inner,cross),point(half,cross),point(inner,depth)]
                let rim = [point(inner-flare,cross-flare),point(half+extra,cross-flare),point(inner-flare,depth+extra)]
                func at(_ p:P2,_ y:Float)->V3 { V3(p.x,d+y,p.y) }
                for i in 0..<3 {
                    let j = (i+1)%3
                    let a = base[i], b = base[j], c = rim[i], e = rim[j]
                    let tangent = simd_normalize(e-c)
                    let out = simd_normalize((c+e)-(a+b)-tangent*simd_dot((c+e)-(a+b),tangent))
                    let len = simd_distance(c,e)
                    // Flush concrete reveal at bus level and a dark foot channel.
                    wall(a,b,d-0.92,d+0.1,.bridgePier,t:0.19)
                    wall(a,b,d+0.1,d+0.17,.pierFrame,t:0.21)
                    plazaScreens.append((at(a,0.12),at(b,0.12),at(e,1.32),at(c,1.32)))
                    // The rolled cap sits on a narrow dark gasket. Folded
                    // sections meet inside the round corner button.
                    wall(c,e,d+1.30,d+1.338,.bayTrim,t:0.16)
                    func tube(_ f:P2,_ h:Float,_ g:P2,_ top:Float,_ size:Float) {
                        beams.append(Beam(p0:at(f,h),p1:at(g,top),width:size,height:size,mat:.plazaChrome))
                    }
                    tube(c,1.378,e,1.378,0.105)
                    tube(c,1.292,e,1.292,0.043)
                    columns(xs:[c.x],zs:[c.y],d+1.31,d+1.434,size:0.126,round:true,mat:.plazaChrome)
                    // Tile curb beneath the overhang, mitred at the corners.
                    let curb0 = c+(c-a)*(0.08/flare), curb1 = e+(e-b)*(0.08/flare)
                    prism([a,b,curb1,curb0],d+0.006,d+0.124,.plazaField,solid:false)
                    // Folded edge plates cover the mitres on both slopes.
                    for (foot,head,dir) in [(a,c,tangent),(b,e,-tangent)] {
                        let p = foot+out*0.016, q = head+out*0.016
                        bridgeFaces.append((at(p,0.12),at(p+dir*0.105,0.12),
                                            at(q+dir*0.185,1.32),at(q,1.32),.pierFrame))
                    }
                    // Keep the player clear of the leaning panels over their
                    // full depth. No horizontal solid spans the light well.
                    solids.append(Solid(pts:Poly.normalized([a,b,e,c]),y0:d,y1:d+1.42))
                    let panels = Int((len/1.34).rounded())
                    for k in 0..<panels {
                        let t = Float(k)/Float(panels)
                        let p = a+(b-a)*t, q = c+(e-c)*t
                        beams.append(Beam(p0:at(p,0.09),p1:at(q,1.29),width:k == 0 ? 0.085 : 0.026,
                                          height:0.065,mat:k == 0 ? .pierFrame : .steel))
                    }
                    // Pairs lean back against the screen. Use a tube for
                    // each shaft and put the collision at its walking height.
                    let pairs = Int((len/1.72).rounded())
                    for k in 0..<pairs {
                        let mid = c+(e-c)*((Float(k)+0.5)/Float(pairs))
                        for side:Float in [-1,1] {
                            let foot = mid+tangent*side*0.122+out*0.22
                            let top = foot-out*0.289
                            tube(foot,0.047,top,1.005,0.075)
                            columns(xs:[top.x],zs:[top.y],d+1.003,d+1.033,size:0.078,round:true,mat:.plazaChrome)
                            tube(top,0.968,top-out*0.168,0.968,0.033)
                            tube(top-out*0.142,0.968,top-out*0.19,0.968,0.09)
                            columns(xs:[foot.x],zs:[foot.y],d,d+0.054,size:0.154,round:true,mat:.bayTrim)
                            let radius = P2(repeating:0.056)
                            let near = simd_min(foot,top)-radius, far = simd_max(foot,top)+radius
                            solids.append(Solid(pts:rect(near.x,far.x,near.y,far.y),y0:d+0.04,y1:d+1.035))
                        }
                        for h:Float in [0.19,0.973] {
                            let p = mid+out*(0.22-0.289*(h-0.047)/0.958)
                            tube(p-tangent*0.122,h,p+tangent*0.122,h,0.027)
                        }
                    }
                }
                // Triangulated subframe visible from both bus bays and deck.
                let joint = point(inner+span/4,cross+span/4)
                for end in [base[1],base[2],point(inner+span/3,cross),point(inner,cross+span/3)] {
                    beams.append(Beam(p0:at(joint,-0.54),p1:at(end,-0.54),width:0.17,height:0.33,mat:.steel))
                }
            }
        }
    }

    // Symbol Promenade Park, crossing 10-b. The 56 m bridge is flanked
    // by two elevated approaches within the existing station alignment.
    // Looking across the road, the operator photo shows flared wall piers
    // pierced at grade. Keep the path at z = -202.4 and both roads unobstructed.
    private func bridgeUnderside() {
        let soffit = World.deck-0.8
        let axis:Float = 0.6
        box(-10.4,11.6,soffit-0.04,soffit,-233,-118,.bridgePier,solid:false)
        for z:Float in [-218,-198.5,-151.5,-133] {
            // The north shelter runs along the west edge under the deck.
            let half:Float = z == -218 ? 5.45 : 8.5
            let pier = BridgePier(center:P2(axis,z),half:half,top:soffit-0.94)
            bridgePiers.append(pier)
            for segment in pier.segments {
                let (a,b) = segment
                // Match the flare at walking height with stepped collision.
                for i in 0..<5 {
                    let low = Float(i)*pier.top/5
                    let high = Float(i+1)*pier.top/5
                    let r = pier.radius(high)
                    let left = a == -half ? a-pier.spread(high) : a
                    let right = b == half ? b+pier.spread(high) : b
                    solids.append(Solid(pts:rect(axis+left,axis+right,z-r,z+r),y0:low,y1:high))
                }
            }
            box(axis-half-0.62,axis+half+0.62,pier.lintel,pier.top,z-0.72,z+0.72,.bridgePier)
            box(-9.71,10.91,pier.top,soffit-0.53,z-0.88,z+0.88,.bridgePier)
            for j in -3...3 {
                let x = axis+Float(j)*3.05
                box(x-0.38,x+0.38,soffit-0.53,soffit-0.44,z-0.42,z+0.42,.dark,solid:false)
            }
        }
        for side:Float in [-1,1] {
            let x = axis+side*11
            // Light fascia interrupted at the two expansion joints.
            for (a,b) in [(Float(-233),Float(-203.06)),(-202.94,-147.06),(-146.94,-118)] {
                box(x-0.065,x+0.065,soffit+0.11,World.deck+0.025,a,b,.bridgePier,solid:false)
                box(x-0.088,x+0.088,soffit+0.06,soffit+0.12,a,b,.steel,solid:false)
            }
        }
        for j in -3...3 {
            let x = axis+Float(j)*3.05
            box(x-0.18,x+0.18,soffit-0.42,soffit,-233,-118,.steel,solid:false)
            box(x-0.36,x+0.36,soffit-0.44,soffit-0.37,-233,-118,.bridgePier,solid:false)
        }
        for j in 0..<19 {
            let z = -230+Float(j)*6
            box(-9.24,10.44,soffit-0.31,soffit,z-0.1,z+0.1,.bridgePier,solid:false)
        }
        area("Yagura Bridge Underpass","やぐら橋 下部",0,rect(-10.4,11.6,-233,-118),.outdoor,label:false)
    }

    private func yaguraBridge() {
        let d = World.deck
        for (a,b) in [(Float(-233),Float(-203)),(-203,-147),(-147,-118)] {
            floor(rect(-10.4,11.6,a,b),y:d,.deck,rail:false)
            overlay(rect(-10.4,11.6,a,b),.bridgeTile,y:d,t:0.045)
        }
        for z:Float in [-203,-147] {
            box(-10.4,11.6,d+0.046,d+0.054,z-0.06,z+0.06,.steel,solid:false)
            box(-10.4,11.6,d-1.32,d-0.8,z-0.55,z+0.55,.concrete,solid:false)
        }
        for (a,b) in [(Float(-10.4),Float(-4)),(10,11.6)] {
            wallX(z:-232.91,a,b,d,d+1.1,.steel,t:0.12)
        }
        // Diagonal posts bolted over opaque infill. The raised edge curb
        // runs uninterrupted down to the foot of the terminal canopy.
        for side:Float in [-1,1] {
            let x = 0.6+side*10.84
            let curb = x-side*0.18
            box(curb-0.32,curb+0.32,d+0.045,d+0.18,-233,-118,.bridgeTile)
            box(x-0.04,x+0.04,d+0.18,d+1.12,-233,-118,.bridgePanel)
            box(x-0.06,x+0.06,d+1.19,d+1.27,-233,-118,.rail,solid:false)
            let post = x-side*0.094
            for i in 0..<92 {
                let a = -233+Float(i)*1.25
                let b = a+1.25, reverse = i.isMultiple(of:2)
                let p = V3(post,d+0.17,reverse ? a : b)
                let q = V3(post,d+1.2,a+0.625)
                beams.append(Beam(p0:p,p1:q,width:0.096,height:0.088,mat:.steel))
                for f:Float in [0.12,0.76,0.92] {
                    let v = p+(q-p)*f
                    box(post-0.065,post+0.065,v.y+0.02,v.y+0.064,v.z-0.023,v.z+0.023,.rail,solid:false)
                }
            }
            // The elevated railway crosses at z = -173.2. Keep both
            // fans on its plaza side, clear of the guideway and canopy.
            let line = 0.6+side*5.76
            box(line-0.53,line+0.53,d+0.045,d+0.18,-169.5,-132,.bridgeTile)
            box(line-0.55,line+0.55,d,d+1.05,-161.2,-159.2,.steel)
            beams.append(Beam(p0:V3(line,d+0.32,-161),p1:V3(line,d+10.6,-157.6),
                              width:0.68,height:1.65,mat:.teal))
            for i in 0..<3 {
                let anchor = -134-Float(i)*3.5
                let base = V3(line,d+0.18,anchor)
                let cap = V3(line,d+11.47-Float(i)*1.08,-157.58-Float(i)*0.33)
                beams.append(Beam(p0:base,p1:cap,width:0.074,height:0.078,mat:.dark))
                beams.append(Beam(p0:base,p1:base+(cap-base)*0.025,width:0.145,height:0.13,mat:.steel))
                let back = V3(line,d+0.18,-169+Float(i)*1.85)
                beams.append(Beam(p0:back,p1:cap,width:0.071,height:0.094,mat:.dark))
            }
            // The stay plane is too low to pass under near its ends.
            for (a,b) in [(Float(-169.5),Float(-164)),(-145,-133.8)] {
                solids.append(Solid(pts:rect(line-0.075,line+0.075,a,b),y0:d+0.18,y1:d+1.8))
            }
            for z:Float in [-168,-166.15,-140,-138.5,-136.5,-135] {
                let center = line-side*0.31
                // Low, ribbed planters sit between stay anchors. Keep the
                // outer tiled curb exposed and the soil recessed below the rim.
                box(center-0.21,center+0.21,d+0.18,d+0.58,z-0.65,z+0.65,.concrete)
                for row in 0..<6 {
                    let h = d+0.195+Float(row)*0.066
                    box(center-0.22,center+0.22,h,h+0.05,z-0.66,z+0.66,.wallPanel,solid:false)
                }
                for k:Float in [-1,1] {
                    let edge = center+k*0.197, end = z+k*0.636
                    box(edge-0.023,edge+0.023,d+0.58,d+0.63,z-0.66,z+0.66,.concrete,solid:false)
                    box(center-0.18,center+0.18,d+0.58,d+0.63,end-0.024,end+0.024,.concrete,solid:false)
                }
                box(center-0.174,center+0.174,d+0.58,d+0.594,z-0.612,z+0.612,.ground,solid:false)
                bridgePlanters.append(V3(center,d+0.594,z))
            }
        }
        // Shallow transverse barrel vaults, a continuous gutter at each
        // spring line, and a pair of flared posts shared by adjacent bays.
        let eave = d+3.29
        for i in 0...28 {
            let z = -231+Float(i)*4
            for x:Float in [-9.63,-6.17] {
                columns(xs:[x],zs:[z],d,eave,size:0.175,round:true,mat:.canopy)
                columns(xs:[x],zs:[z],d,d+0.4,size:0.36,round:true,mat:.truss)
                box(x-0.17,x+0.17,eave-0.21,eave,z-0.12,z+0.12,.steel,solid:false)
                for s:Float in [-1,1] {
                    beams.append(Beam(p0:V3(x,eave-0.6,z),p1:V3(x,eave-0.13,z+s*0.47),
                                      width:0.073,height:0.08,mat:.canopy))
                }
            }
            box(-10.2,-5.6,eave-0.14,eave+0.04,z-0.081,z+0.081,.truss,solid:false)
            if i == 28 { continue }
            func arch(_ j:Int,_ x:Float) -> V3 {
                let t = Float(j)/12
                return V3(x,eave+2.2*t*(1-t),z+t*4)
            }
            for j in 0..<12 {
                beams.append(Beam(p0:arch(j,-7.9),p1:arch(j+1,-7.9),width:4.55,height:0.074,mat:.canopy))
                for x:Float in [-10.15,-5.65] {
                    beams.append(Beam(p0:arch(j,x),p1:arch(j+1,x),width:0.095,height:0.12,mat:.steel))
                }
            }
            box(-8.47,-7.33,eave+0.44,eave+0.55,z+1.91,z+2.09,.light,solid:false)
        }
        for x:Float in [-10.16,-9.63,-6.17,-5.64] {
            box(x-0.055,x+0.055,eave-0.13,eave,-231,-119,.canopy,solid:false)
        }
    }

    // F1 and F2 show the two staggered flights on the boarding island.
    // Their common landing turns the path 135 degrees towards Event Plaza.
    private func terminalStair() {
        let d = World.deck, mid:Float = 2.76
        let lower = P2(-55,-84.55), turn = P2(-60.7,-84.55)
        let start = P2(-61.9,-81.4), finish = P2(-57,-76.5)
        let offset = P2(-1.12,1.12)
        let outside = P2(-68.78,-86.04)
        let near = P2(turn.x,-83.06), far = P2(turn.x,-86.04)
        let corner = [near,far,outside,start+offset,start-offset]
        let deckEdge = [finish+offset,finish-offset,P2(-53.26,-75),P2(-58.12,-75)]
        prism(corner,mid-0.37,mid,.concrete)
        prism(deckEdge,d-0.46,d,.plazaField)
        // Collision follows the incline on the solid outer parapet. The
        // open guard on the inside of the turn leaves the landing clear.
        func guardEdge(_ a:P2,_ b:P2,_ y:Float,_ h:Float) {
            let count = max(1,Int(ceil(simd_distance(a,b)/1.2)))
            for i in 0..<count {
                let t = Float(i)/Float(count), u = Float(i+1)/Float(count)
                let p = a+(b-a)*t, q = a+(b-a)*u
                let lo = y+(h-y)*t, hi = y+(h-y)*u
                wall(p,q,min(lo,hi)-0.3,max(lo,hi)+0.86,.clearPane,t:0.07)
                box(p.x-0.045,p.x+0.045,lo-0.31,lo+1.07,p.y-0.045,p.y+0.045,.rail,solid:false)
            }
            for delta:Float in [-0.16,0.09,1.04] {
                beams.append(Beam(p0:V3(a.x,y+delta,a.y),p1:V3(b.x,h+delta,b.y),
                                  width:0.13,height:delta < 0 ? 0.34 : 0.08,mat:delta < 0 ? .concrete : .steel))
            }
        }
        func flight(_ a:P2,_ b:P2,_ width:Float,_ y:Float,_ h:Float) {
            let dir = simd_normalize(b-a)
            let side = P2(-dir.y,dir.x)*(width/2)
            stairs(from:a,to:b,width:width,y0:y,y1:h,hollow:true,soffit:0.47)
            beams.append(Beam(p0:V3(a.x,y-0.29,a.y),p1:V3(b.x,h-0.29,b.y),width:width,height:0.28,mat:.concrete))
            for sign:Float in [-1,1] { guardEdge(a+side*sign,b+side*sign,y,h) }
        }
        flight(lower,turn,2.98,0.24,mid)
        flight(start,finish,simd_length(offset)*2,mid,d)
        guardEdge(far,outside,mid,mid)
        guardEdge(outside,start+offset,mid,mid)
        guardEdge(near,start-offset,mid,mid)
        guardEdge(deckEdge[0],deckEdge[3],d,d)
        guardEdge(deckEdge[1],deckEdge[2],d,d)
        // Supporting walls follow the triangular outer edges of the stairs.
        wall(P2(-69.02,-86.15),P2(-52.7,-86.15),0,mid,.bridgePier,t:0.2)
        wall(P2(-69.02,-86.15),P2(-63.14,-80.27),0,mid,.bridgePier,t:0.2)
        box(-63.8,-62.9,0,mid-0.32,-85.4,-84.5,.concrete)
        overlay(rect(-54.74,-54.16,-85.92,-83.18),.safetyYellow,y:0.247,t:0.012)
        overlay(rect(-58.08,-54.85,-74.66,-74.09),.safetyYellow,y:d+0.026,t:0.017)
        sign("2F  会議棟  ↑",-54.14,1.93,-86.03,yaw:south,width:2.48,height:0.43)
        area("Terminal Stairs","中央ターミナル階段",1,rect(-65,-53,-86.2,-75),.outdoor,label:false)
    }

    // At the far end of the outer crossing, the lift interrupts the
    // corner of the approach slab. Keep both doors on the apron side.
    private func terminalLift() {
        let d = World.deck
        let c = P2(-46.1,-117.8), r:Float = 1.5
        let door = c.x+r, back = c.x-r, z0 = c.y-r, z1 = c.y+r
        plazaCrossing(from:z1)
        floor(rect(door,49,-118,z1),y:d,.plazaField)
        floor(rect(door,-40.9,-120.1,-118),y:d,.plazaField)
        // The fixed sill also marks the opening for automatic deck rails.
        box(door-0.23,door+0.06,d-0.15,d+0.005,c.y-1.08,c.y+1.08,.steel)
        prism(rect(door,-40.9,-120.1,z1),0.09,0.24,.paving)
        for x in [back,door] {
            for z in [z0,z1] {
                box(x-0.15,x+0.15,0,d+3.68,z-0.15,z+0.15,.rail)
            }
        }
        wallZ(x:back,z0,z1,0,d+3.65,.pierPane,t:0.12)
        for z in [z0,z1] {
            wallX(z:z,back,door,0,d+3.65,.pierPane,t:0.11)
            for x in [c.x-0.47,c.x+0.47] {
                box(x-0.04,x+0.04,0,d+3.65,z-0.08,z+0.08,.steel,solid:false)
            }
        }
        for y:Float in [0.24,d] {
            wallZ(x:door,z0,z1,y,y==d ? d+3.66 : d,.steel,doors:[Door(c.y,1.86,2.49)],t:0.17)
            for h:Float in [0.1,1.28,2.61,3.49] {
                for z in [z0,z1] {
                    box(back,door,y+h-0.06,y+h+0.06,z-0.11,z+0.11,.rail,solid:false)
                }
            }
            let text = y==d ? "1F  中央ターミナル  ↓" : "2F  会議棟  ↑"
            sign(text,door+0.12,y+2.94,c.y,yaw:east,width:2.56,height:0.56)
            sign("エレベーター  Elevator",c.x,y+2.94,z1+0.16,yaw:south,width:2.72,height:0.56)
            box(door+0.09,door+0.14,y+0.91,y+1.31,c.y+1.06,c.y+1.26,.dark,solid:false)
            box(door+0.14,door+0.15,y+1.06,y+1.16,c.y+1.11,c.y+1.21,.light,solid:false)
            overlay(rect(door+0.3,door+0.87,c.y-1,c.y+1),.safetyYellow,y:y+0.025,t:0.018)
            ribbons.append(Ribbon(line:[P2(door+0.8,c.y),P2(-42.84,c.y),P2(-42.84,-114.92)],
                                  width:0.3,y:y+0.045,thickness:0,mat:.safetyYellow))
        }
        box(back-0.28,door+0.28,d+3.61,d+3.91,z0-0.28,z1+0.28,.steel,solid:false)
        addElevator(center:c,doorX:door,stops:[0.24,d],half:r)
        for level in [0,1] {
            area("Terminal Lift","中央ターミナル エレベーター",level,rect(back,door,z0,z1),.outdoor,label:false)
            area(level==0 ? "Central Terminal" : "Entrance Approach",level==0 ? "中央ターミナル" : "正面デッキ",
                 level,rect(door,-40.9,-120.1,-118),.outdoor,label:false)
        }
    }

    // Transverse glass canopy between Yagura Bridge and the plaza.
    // The two frames occupy about a quarter of the span between them
    // in the frontal photograph. Each has a front and a rear foot.
    private func approachCanopy() {
        let d = World.deck, cx:Float = 0.8, cz:Float = -111.5
        func p(_ x:Float,_ h:Float,_ z:Float) -> V3 { V3(cx+x,d+h,cz+z) }
        func rod(_ a:V3,_ b:V3,_ diameter:Float) {
            beams.append(Beam(p0:a,p1:b,width:diameter,height:diameter,mat:.portalRod))
        }
        func part(_ x:Float,_ z:Float,_ w:Float,_ depth:Float,_ a:Float,_ b:Float,_ mat:Mat) {
            box(cx+x-w/2,cx+x+w/2,d+a,d+b,cz+z-depth/2,cz+z+depth/2,mat,solid:false)
        }
        func disc(_ x:Float,_ z:Float,_ r:Float,_ a:Float,_ b:Float,_ mat:Mat) {
            let ring = (0..<24).map { i -> P2 in
                let t = Float(i)*Float.pi/12
                return P2(cx+x+r*cos(t),cz+z+r*sin(t))
            }
            prism(ring,d+a,d+b,mat,solid:false)
        }
        // The frosted soffit has a dark perimeter gasket and paired
        // round fixings either side of each transverse joint.
        for i in -8..<8 {
            let x = (Float(i)+0.5)*1.65
            for s:Float in [-1,1] {
                part(x,s*1.96,1.638,3.91,6.67,6.72,.approachGlass)
                for a:Float in [-0.72,0.72] {
                    disc(x+a,s*3.73,0.044,6.644,6.673,.bayTrim)
                    disc(x+a,s*3.73,0.028,6.635,6.645,.steel)
                }
            }
        }
        for i in -8...8 {
            let x = Float(i)*1.65
            part(x,0,0.042,7.84,6.72,6.84,.pierFrame)
            part(x,0,0.018,7.84,6.663,6.672,.bayTrim)
        }
        for s:Float in [-1,1] {
            part(0,s*3.945,26.54,0.075,6.6,6.85,.steel)
            part(0,s*3.9,26.46,0.042,6.578,6.616,.bayTrim)
            part(s*13.24,0,0.08,7.85,6.61,6.85,.steel)
            part(0,s*2.53,26.44,0.16,6.48,6.67,.pierFrame)
            part(0,s*2.53,26.44,0.23,6.46,6.49,.steel)
        }
        part(0,0,26.4,0.09,6.69,6.83,.pierFrame)
        for j in -8..<8 {
            let x = Float(j)*1.65
            let side:Float = j.isMultiple(of:2) ? 1 : -1
            rod(p(x,6.775,side*2.53),p(x+1.65,6.775,-side*2.53),0.065)
        }
        for x:Float in [-3.35,3.35] {
            for s:Float in [-1,1] {
                let z = s*2.53
                disc(x,z,0.5,0.04,0.086,.bayTrim)
                func shoe(_ i:Int,_ r:Float,_ h:Float) -> V3 {
                    let a = Float(i)*Float.pi/20
                    return p(x+r*cos(a),h,z+r*sin(a))
                }
                for i in 0..<40 {
                    bridgeFaces.append((shoe(i,0.45,0.086),shoe(i,0.195,0.486),
                                        shoe(i+1,0.195,0.486),shoe(i+1,0.45,0.086),.portalRod))
                }
                disc(x,z,0.2,0.486,0.52,.portalRod)
                for k in 0..<8 {
                    let a = Float(k)*Float.pi/4
                    disc(x+0.47*cos(a),z+0.47*sin(a),0.023,0.085,0.117,.bayTrim)
                }
                // Three chords fan from one shoe. The third chord leans
                // inwards to support the centre of the glass from below.
                func vertex(_ chord:Int,_ t:Float) -> V3 {
                    let radius = 0.105+0.644*t
                    let u = chord==2 ? 0 : (chord==0 ? -radius : radius)
                    let v = chord==2 ? -s*(0.138+0.98*t) : s*0.043
                    return p(x+u,0.48+5.98*t,z+v)
                }
                for j in 0..<3 {
                    let top = vertex(j,1)
                    rod(vertex(j,0),top,0.102)
                    rod(vertex(j,0),vertex(j,0.046),0.134)
                    rod(top,top+V3(0,0.21,0),0.145)
                    for k in 0..<5 {
                        let a = Float(k)/5, b = Float(k+1)/5
                        let o = (j+1)%3
                        rod(vertex(j,b),vertex(o,b),0.061)
                        let reverse = k.isMultiple(of:2)
                        rod(vertex(j,reverse ? a : b),vertex(o,reverse ? b : a),0.055)
                    }
                }
                // Tie rods and turnbuckles under the projecting glass edge.
                for side:Float in [-1,1] {
                    let low = vertex(side<0 ? 0 : 1,0.76)
                    let high = p(x+side*0.83,6.65,s*3.86)
                    rod(low,high,0.043)
                    rod(low,low+(high-low)*0.18,0.092)
                    rod(high,high+(low-high)*0.16,0.078)
                }
                part(x,z,0.54,0.37,6.16,6.45,.bayTrim)
                part(x,z,0.47,0.32,6.12,6.17,.dark)
                // Keep the open span walkable between the four shoes.
                solids.append(Solid(pts:rect(cx+x-0.43,cx+x+0.43,cz+z-0.43,cz+z+0.43),
                                    y0:d,y1:d+0.52))
                for j in 0..<3 {
                    let q = vertex(j,0.14)
                    solids.append(Solid(pts:rect(q.x-0.124,q.x+0.124,q.z-0.124,q.z+0.124),
                                        y0:d+0.48,y1:d+2.02))
                }
            }
            rod(p(x,6.45,-1.42),p(x,6.45,1.42),0.12)
        }
    }

    private func buildDecks() {
        let d = World.deck
        let eventLights = PlazaSkylight.all.filter { $0.corner.y >= -49 }
        slab(-46.5,-6.89,-49,49,holes:eventLights.map { $0.cut },y:d,mat:.plazaField,rail:true)
        for light in eventLights { plazaSkylight(light) }
        terminalWell()
        slab(8.11,49,-49,49,holes:[[18.2,28.2,-27.4,-17.4],[18.2,28.2,17.4,27.4]],
             y:d,mat:.plazaField,rail:true)
        slab(-95,-46.5,-75,27,holes:[[-75.075,-64.975,-51.975,-41.875]],y:d,mat:.plazaField,rail:true)
        floor(rect(-49, -46.5, -110, -85), y: d, .plazaField)
        terminalLift()
        terminalStair()
        floor(pts(-48, -96, -99, -148, -127, -149, -127, -156, -95, -156, -95, -154, -48, -104), y: d, .deck)
        stationExit(stairZ:-153.5,side:1)
        stationExit(stairZ:-196.7,side:-1)
        floor(rect(-127, -120, -213, -156), y: d, .deck)
        floor(rect(-260, -120, -221, -213), y: d, .deck)
        floor(pts(-5, 49, 49, 49, 49, 21.5, 82, 21.5, 82, 27, 53, 55, 43, 62, -30, 62),
              y: d, .deck)

        yaguraBridge()
        stairs(from: P2(3, -233), to: P2(3, -257), width: 14, y0: d, y1: 0)
        bridgeUnderside()

        approachCanopy()

        rooms(50, 58, -71, -26.5, PlanWalls.f1, top: 11.5)
        receptionFrontage()
        rooms(94, 100, -71, -26.5, PlanWalls.f1, top: 9)
        gables.append(Gable(x0: 50, x1: 94, z0: -71, z1: -26.5, eave: 14, ridge: 18.5, alongX: false, mat: .roof))
        stairs(from: P2(-260, -217), to: P2(-284, -217), width: 6, y0: d, y1: 0)
        stairs(from: P2(-71.5, 27), to: P2(-71.5, 51), width: 12, y0: d, y1: 0)

        for (x, z) in [(Float(-60), Float(-112)), (-73, -125), (-86, -138), (-110, -152), (-123, -185), (-160, -217),
                       (-200, -217), (-240, -217), (-71, -30), (60, 45), (30, 65)] {
            box(x - 0.5, x + 0.5, 0, d - 0.8, z - 0.5, z + 0.5, .concrete)
        }

        stationShelters()
        shelter([P2(9.6, -265.3), P2(-9.3, -265.4), P2(-8.6, -233.3), P2(-9.2, -215.8)], y: 0)
        box(-148.3, -144.3, d + 3.2, d + 3.4, -143.3, -139.5, .canopy, solid: false)
        for (x, z) in [(Float(-148), Float(-143)), (-144.6, -143), (-148, -139.8), (-144.6, -139.8)] {
            box(x - 0.1, x + 0.1, 0, d + 3.2, z - 0.1, z + 0.1, .truss, solid: false)
        }

        area("Station Walkway", "連絡デッキ", 1, pts(-48, -96, -99, -148, -127, -151, -127, -156, -95, -156, -48, -104),
             .outdoor, label: false)
        area("Station Walkway", "連絡デッキ", 1, rect(-146.6, -120, -213, -156), .outdoor, label: false)
        area("Yagura Bridge", "やぐら橋", 1, rect(-10.4, 11.6, -203, -147), .outdoor, label: false)
        area("Yagura Bridge Approach", "やぐら橋 北側", 1, rect(-10.4,11.6,-233,-203), .outdoor, label:false)
        area("Yagura Bridge Approach", "やぐら橋 南側", 1, rect(-10.4,11.6,-147,-118), .outdoor, label:false)
        area("Entrance Approach", "正面デッキ", 1, rect(-49, 49, -118, -49), .outdoor, label: false)
    }

    private func buildRinkai() {
        let px0: Float = -10, px1: Float = 191, pz0: Float = -553, pz1: Float = -537.5
        let cz: Float = -545.25, p: Float = -8, bed: Float = -9.1
        let hx0: Float = 61, hx1: Float = 142, hz0: Float = -569, hz1: Float = -533

        box(px0, px1, bed - 0.9, bed, pz0, pz1, .concrete)
        box(-9.4, 190.6, bed, p, -548.5, -542, .concrete)
        overlay(rect(-9.4, 190.6, -548.5, -542), .path, y: p, t: 0.03)
        for z in [Float(-548.0), -542.8] {
            box(-9.4, 190.6, p + 0.03, p + 0.05, z, z + 0.3, .canopy, solid: false)
        }
        wallX(z: pz0 - 0.25, px0, px1, bed, 0, .concrete)
        wallX(z: pz1 + 0.25, px0, px1, bed, 0, .concrete)
        wallZ(x: px0 - 0.25, pz0, pz1, bed, 0, .concrete)
        wallZ(x: px1 + 0.25, pz0, pz1, bed, 0, .concrete)
        for tz in [Float(-550.75), -539.75] {
            for off in [Float(-0.53), 0.53] {
                box(px0, px1, bed, bed + 0.15, tz + off - 0.04, tz + off + 0.04, .steel, solid: false)
            }
            for x in [px0 + 0.03, px1 - 0.13] {
                box(x, x + 0.1, bed, bed + 5, tz - 2.1, tz + 2.1, .dark, solid: false)
            }
        }
        for i in 0..<9 {
            let a = px0 + 8 + Float(i) * 20.6
            box(a, a + 20, bed + 0.9, bed + 1.15, -552.2, -549.3, .dark, solid: false)
            box(a, a + 20, bed + 1.1, bed + 4.7, -552.2, -549.3, .steel)
            box(a + 0.3, a + 19.7, bed + 3.9, bed + 4.25, -549.3, -549.26, .teal, solid: false)
            box(a + 0.3, a + 19.7, bed + 1.2, bed + 1.45, -549.3, -549.26, .teal, solid: false)
            for k in 0..<4 {
                let dx = a + 1.6 + Float(k) * 4.9
                box(dx, dx + 1.3, bed + 1.2, bed + 3.1, -549.3, -549.25, .rail, solid: false)
                box(dx + 0.15, dx + 1.15, bed + 2.1, bed + 2.95, -549.3, -549.23, .darkGlass, solid: false)
                if k < 3 { box(dx + 1.9, dx + 4.3, bed + 2.05, bed + 2.95, -549.3, -549.24, .darkGlass, solid: false) }
            }
        }

        let lift = P2(100, cz)
        let escalators: [(Float, Float)] = [(90, 74), (114, 130)]
        let flights: [(Float, Float)] = [(64, 48), (138, 154)]
        var holes: [[Float]] = [[lift.x - 1.3, lift.x + 1.3, cz - 1.3, cz + 1.3]]
        for (a, b) in escalators { holes.append([min(a, b) - 1.3, max(a, b), cz - 1.47, cz + 1.47]) }
        for (a, b) in flights { holes.append([min(a, b) - 0.3, max(a, b), cz - 1.5, cz + 1.5]) }
        slab(px0, px1, pz0, pz1, holes: holes, y: 0, top: .paving)
        for x in stride(from: Float(-4), through: 186, by: 6) {
            for z in [Float(-547.6), -542.9] {
                box(x - 1.2, x + 1.2, -0.9, -0.84, z - 0.12, z + 0.12, .light, solid: false)
            }
        }
        for x in [Float(-2), 10, 22, 34, 44, 69, 107, 134, 160, 170, 180] {
            columns(xs: [x], zs: [cz], p, -0.8, size: 1.0, round: true, mat: .canopy)
        }
        for (a, b) in escalators {
            escalator(from: P2(a, cz), to: P2(b, cz), y0: 0, y1: p)
            let end = b < a ? b - 1.3 : b + 1.3
            wallX(z: cz - 1.6, min(a, end), max(a, end), 0, 1.1, .glass, t: 0.08)
            wallX(z: cz + 1.6, min(a, end), max(a, end), 0, 1.1, .glass, t: 0.08)
            wallZ(x: end, cz - 1.6, cz + 1.6, 0, 1.1, .glass, t: 0.08)
        }
        for (a, b) in flights {
            stairs(from: P2(a, cz), to: P2(b, cz), width: 3, y0: 0, y1: p, hollow: true)
            let end = b < a ? b - 0.3 : b + 0.3
            wallX(z: cz - 1.65, min(a, end), max(a, end), 0, 1.1, .glass, t: 0.08)
            wallX(z: cz + 1.65, min(a, end), max(a, end), 0, 1.1, .glass, t: 0.08)
            wallZ(x: end, cz - 1.65, cz + 1.65, 0, 1.1, .glass, t: 0.08)
        }
        box(px0, px1, p + 3.7, p + 3.8, pz0, cz - 1.7, .ceiling, solid: false)
        box(px0, px1, p + 3.7, p + 3.8, cz + 1.7, pz1, .ceiling, solid: false)
        for (a, b) in [(px0, Float(47.7)), (64, 72.7), (90, 98.7), (101.3, 114), (131.3, 138), (154.3, px1)] {
            box(a, b, p + 3.7, p + 3.8, cz - 1.7, cz + 1.7, .ceiling, solid: false)
        }
        for z in [cz - 2.2, cz + 2.2] {
            box(px0, px1, p + 3.68, p + 3.7, z - 0.12, z + 0.12, .light, solid: false)
        }
        for (y, t) in [(p, Float(-0.8)), (Float(0), Float(2.8))] {
            wallZ(x: lift.x + 1.3, cz - 1.3, cz + 1.3, y, t, .steel, doors: [Door(cz, 1.6, 2.3)], t: 0.16)
            wallZ(x: lift.x - 1.3, cz - 1.3, cz + 1.3, y, t, .glass, t: 0.16)
            wallX(z: cz - 1.3, lift.x - 1.3, lift.x + 1.3, y, t, .glass, t: 0.16)
            wallX(z: cz + 1.3, lift.x - 1.3, lift.x + 1.3, y, t, .glass, t: 0.16)
        }
        box(lift.x - 1.3, lift.x + 1.3, 2.8, 3, cz - 1.3, cz + 1.3, .steel, solid: false)
        addElevator(center: lift, doorX: lift.x + 1.3, stops: [p, 0], half: 1.3)
        sign("エレベーター  Elevator", lift.x + 1.5, 2.6, cz, yaw: east, width: 2.2)
        sign("エレベーター  Elevator", lift.x + 1.5, p + 2.6, cz, yaw: east, width: 2.2)

        overlay(rect(hx0, hx1, hz0, hz1), .lobbyFloor, y: 0.03, t: 0.03)
        wallX(z: hz1, hx0, hx1, 0, 6, .glass, doors: [Door(66.5, 5, 3), Door(99.3, 9, 3), Door(132, 5, 3)])
        wallX(z: hz0, hx0, hx1, 0, 6, .wallPanel)
        wallZ(x: hx0, hz0, hz1, 0, 6, .wallPanel)
        wallZ(x: hx1, hz0, hz1, 0, 6, .wallPanel)
        box(41.3, hx0, 0, 6, hz0, -543.7, .wallPanel)
        box(hx1, 150.4, 0, 6, hz0, -543.9, .wallPanel)
        let vx0: Float = 86, vx1: Float = 116, segments = 12, rise: Float = 9
        var arc: [(Float, Float)] = []
        for i in 0...segments {
            let a = Float(i) / Float(segments) * .pi
            arc.append(((vx0 + vx1) / 2 - cos(a) * (vx1 - vx0) / 2, 6 + sin(a) * rise))
        }
        let vz = (hz0 + hz1) / 2 + 1.5, vlen = hz1 - hz0 + 3
        for i in 0..<segments {
            let (xa, ya) = arc[i], (xb, yb) = arc[i + 1]
            beams.append(Beam(p0: V3(xa, ya, vz), p1: V3(xb, yb, vz), width: vlen, height: 0.14, mat: .canopy))
            for z in stride(from: hz0 + 2, through: hz1, by: 8.5) {
                beams.append(Beam(p0: V3(xa, ya - 0.4, z), p1: V3(xb, yb - 0.4, z), width: 0.35, height: 0.45, mat: .truss))
            }
            let low = min(ya, yb)
            if low > 6.05 {
                for z in [hz0, hz1 + 2.9] {
                    box(min(xa, xb), max(xa, xb), 6, low, z - 0.06, z + 0.06, .glass, solid: false)
                }
            }
        }
        for k in 0..<Int(segments / 2) {
            let a = Float(k + 1) / Float(segments / 2 + 1) * .pi
            beams.append(Beam(p0: V3((vx0 + vx1) / 2, 6, hz1 + 3), p1: V3((vx0 + vx1) / 2 - cos(a) * 14.4, 6 + sin(a) * 8.6, hz1 + 3),
                              width: 0.16, height: 0.16, mat: .truss))
        }
        box(vx0, vx1, 5.7, 6, hz1, hz1 + 3, .canopy, solid: false)
        for (a, b, bays) in [(Float(41.3), vx0, 5), (vx1, Float(150.4), 4)] {
            let bay = (b - a) / Float(bays)
            for n in 0..<bays {
                let x = a + bay * Float(n)
                for (p0, p1) in [(V3(x, 6.6, vz - 1.5), V3(x + bay / 2, 9.6, vz - 1.5)), (V3(x + bay / 2, 9.6, vz - 1.5), V3(x + bay, 6.6, vz - 1.5))] {
                    beams.append(Beam(p0: p0, p1: p1, width: hz1 - hz0 + 1.5, height: 0.14, mat: .canopy))
                }
            }
            box(a, b, 6, 6.7, hz1 - 0.06, hz1 + 0.06, .glass, solid: false)
            box(a, b, 6, 6.7, hz0 - 0.06, hz0 + 0.06, .wallPanel, solid: false)
        }

        let gz: Float = -540.4
        for x in stride(from: Float(92.7), through: 106, by: 1.4) {
            box(x - 0.17, x + 0.17, 0, 1.0, gz - 0.9, gz + 0.9, .dark)
            box(x - 0.17, x + 0.17, 0.3, 0.9, gz + 0.9, gz + 0.95, .teal, solid: false)
        }
        wallX(z: gz, hx0, 92.5, 0, 1.2, .glass, t: 0.08)
        wallX(z: gz, 106.2, hx1, 0, 1.2, .glass, t: 0.08)
        box(84, 93, 0, 2.6, hz1 - 1.3, hz1 - 0.3, .wallPanel)
        box(84.5, 92.5, 1.0, 1.9, hz1 - 1.36, hz1 - 1.3, .darkGlass, solid: false)
        sign("きっぷうりば  Tickets", 88.5, 3.1, hz1 - 1.4, yaw: north, width: 5)
        box(109, 120, 0, 3.2, gz + 0.3, -536.6, .wallPanel)
        sign("駅前珈琲  Station Coffee", 114.5, 2.6, -536.5, yaw: south, width: 6)
        box(71, 82, 0, 3.2, gz + 0.3, -536.6, .wallPanel)
        sign("駅そば  Station Soba", 76.5, 2.6, -536.5, yaw: south, width: 5)
        box(124, 134, 0, 2.2, gz + 0.3, gz + 1.2, .steel)
        sign("コインロッカー  Lockers", 129, 2.6, gz + 1.3, yaw: south, width: 4)
        box(128, 141.8, 0, 3.2, -568.8, -560, .wallPanel)
        sign("お手洗い  Toilets", 135, 2.6, -559.9, yaw: south, width: 4)
        box(61.2, 74, 0, 3.2, -568.8, -560, .wallPanel)
        sign("駅事務室  Station Office", 67.5, 2.6, -559.9, yaw: south, width: 5)
        sign("ATM", 62.3, 2.4, gz + 0.5, yaw: south, width: 1.6)
        sign("出口 C  Exit C", 66.5, 3.5, hz1 - 0.3, yaw: north, width: 3)
        sign("出口 B  Exit B", 99.3, 4.4, hz1 - 0.3, yaw: north, width: 3)
        sign("出口 A  Exit A", 132, 3.5, hz1 - 0.3, yaw: north, width: 3)
        sign("国際展示場駅  Kokusai-Tenjijo Station", 68, 7.6, hz1 + 0.5, yaw: south, width: 16)
        sign("改札  Ticket Gates", 99.3, 3.6, gz + 1.2, yaw: south, width: 5)
        sign("のりば  Platforms  ↓", 99.3, 3.4, gz - 1.6, yaw: south, width: 4)
        sign("1  大崎・渋谷・新宿方面  for Ōsaki, Shibuya, Shinjuku", 116, p + 3.4, -542.6, yaw: north, width: 9)
        sign("2  新木場方面  for Shin-Kiba", 116, p + 3.4, -547.9, yaw: south, width: 6)
        sign("国際展示場  Kokusai-Tenjijo  R03", 60, p + 2.2, pz1 + 0.05, yaw: north, width: 8)
        sign("国際展示場  Kokusai-Tenjijo  R03", 120, p + 2.2, pz1 + 0.05, yaw: north, width: 8)
        sign("出口  Exit  ↑", 72, p + 3.2, cz, yaw: west, width: 3)
        sign("出口  Exit  ↑", 132, p + 3.2, cz, yaw: east, width: 3)
        sign("東京ビッグサイト  Tokyo Big Sight  ↑  徒歩7分", 99.3, 3.6, hz1 - 0.4, yaw: north, width: 8)

        overlay(rect(41, 150.4, hz1, -514), .paving, y: 0.04, t: 0.03)
        shelter([P2(66.5, hz1 + 0.4), P2(66.6, -525.5)], y: 0)
        shelter([P2(99.3, hz1 + 0.4), P2(99.5, -527)], y: 0, width: 8)
        shelter([P2(66.7, -525.8), P2(124.6, -526)], y: 0, width: 4)
        shelter([P2(132, hz1 + 0.4), P2(132, -527)], y: 0)
        for (x, z, yaw) in [(Float(38), Float(-512), north), (37.5, -430, north), (22, -330, north), (13.5, -272, north)] {
            box(x - 0.08, x + 0.08, 0, 3.2, z - 0.08, z + 0.08, .truss)
            sign("東京ビッグサイト  Tokyo Big Sight  ↑", x, 2.7, z - 0.1, yaw: yaw, width: 4)
        }

        area("Kokusai-Tenjijo Station", "りんかい線 国際展示場駅", 0, rect(hx0, hx1, hz0, hz1), .outdoor)
        area("Rinkai Line Platform", "りんかい線 のりば", 0, rect(px0, px1, pz0, pz1), .outdoor, label: false)
        areas[areas.count - 1].floorOverride = "B1"
        areas[areas.count - 1].underground = true
    }

    private func platformHall(_ x0:Float,_ x1:Float,_ cz:Float,_ p:Float) {
        let start = x0-5, end = x1+6, mid = (start+end)/2
        func beam(_ a:V3,_ b:V3,_ width:Float,_ h:Float,_ m:Mat) {
            beams.append(Beam(p0:a,p1:b,width:width,height:h,mat:m))
        }
        func height(_ r:Float) -> Float { p+5.98-0.031*r*r }
        func roof(_ x:Float,_ r:Float) -> V3 { V3(x,height(r),cz+r) }
        // Close the strip above the ticket hall beyond both end screens.
        // The caps are outside the public platform, below the roof trusses.
        for (a,b) in [(start,x0),(x1,end)] {
            box(a,b,p-0.81,p,cz-3.75,cz+3.75,.concrete,solid:false)
        }
        // Barrel roof with a pair of raised, glazed ridges. The rib
        // under each ridge remains continuous across the opening.
        for side:Float in [-1,1] {
            for j in 0..<20 {
                let r = Float(j)*0.5, a = roof(mid,side*r), b = roof(mid,side*(r+0.5))
                if j < 5 || j >= 9 {
                    beam(a,b,end-start,0.14,.canopy)
                    box(start,end,a.y-0.065,a.y,a.z-0.035,a.z+0.035,.truss,solid:false)
                }
            }
            let peak = roof(mid,side*3.5)+V3(0,0.94,0)
            for r:Float in [2.5,4.5] {
                beam(roof(mid,side*r),peak,end-start,0.045,.clearPane)
            }
            for r:Float in [2.5,3.5,4.5,10] {
                let pt = r == 3.5 ? peak : roof(mid,side*r)
                box(start,end,pt.y-0.12,pt.y+0.11,pt.z-0.075,pt.z+0.075,.truss,solid:false)
            }
            for i in 0...16 {
                let x = start+(end-start)*Float(i)/16
                for j in 0..<10 {
                    let r = Float(j)*side
                    let drop = V3(0,0.21,0)
                    beam(roof(x,r)-drop,roof(x,r+side)-drop,0.14,0.21,.truss)
                }
                for r:Float in [2.5,4.5] {
                    beam(roof(x,side*r),V3(x,peak.y,peak.z),0.09,0.09,.steel)
                }
                if i%2 != 0 { continue }
                let foot = V3(x,p+2.82,cz+side*3.28)
                columns(xs:[x],zs:[foot.z],p,foot.y,size:0.41,round:true,mat:.canopy)
                columns(xs:[x],zs:[foot.z],foot.y-0.19,foot.y+0.03,size:0.52,round:true,mat:.truss)
                let arms:[Float] = i == 0 ? [1.94] : (i == 16 ? [-1.94] : [-1.94,1.94])
                for dx in arms {
                    for r:Float in [2.5,4.5] {
                        beam(foot,roof(x+dx,side*r),0.14,0.14,.portalRod)
                    }
                }
                beam(V3(x,p-0.64,cz+side*8.48),roof(x,side*9.65),0.21,0.21,.portalRod)
            }
            let edge = cz+side*8.48
            box(start,end,p-1.13,p-0.57,edge-0.28,edge+0.28,.concrete,solid:false)
            let z = cz+side*3.75, inside = z-side*0.1
            // The screen sill projects beyond the slab. Include it in
            // deck adjacency so the generic rail stops at the doors.
            let sill = z+side*0.08
            box(x0,x1,p-0.15,p+0.065,sill-0.14,sill+0.14,.steel)
            wallX(z:z,x0,x1,p,p+2.32,.clearPane,t:0.075)
            box(x0,x1,p+2.32,p+2.73,z-0.1,z+0.1,.stationBlue,solid:false)
            box(x0,x1,p,p+0.19,z-0.08,z+0.08,.steel,solid:false)
            let line = z-side*0.96
            overlay(rect(x0,x1,line-0.15,line+0.15),.safetyYellow,y:p+0.065,t:0.015)
            // Two pairs of leaves on each car side, with fixed lights
            // between them and a wider tactile strip at each threshold.
            for car in 0..<6 {
                let c = -201.7+Float(car)*8.8
                for offset:Float in [-2.2,2.2] {
                    let x = c+offset
                    for dx:Float in [-2.2,-0.81,0,0.81] {
                        let w:Float = dx == 0 ? 0.028 : 0.053
                        box(x+dx-w,x+dx+w,p,p+2.32,z-0.076,z+0.076,.steel,solid:false)
                    }
                    box(x-0.81,x+0.81,p+2.15,p+2.31,z-0.085,z+0.085,.steel,solid:false)
                    let pad = z-side*0.55
                    overlay(rect(x-0.85,x+0.85,pad-0.25,pad+0.25),.safetyYellow,y:p+0.065,t:0.015)
                    box(x-0.82,x+0.82,p+1.04,p+1.085,z-0.075,z+0.075,.stationBlue,solid:false)
                }
                sign("U11   東京ビッグサイト   Tokyo Big Sight",c,p+2.52,inside-side*0.015,
                     yaw:side>0 ? north : south,width:3.25,height:0.34)
            }
            // Two continuous running surfaces outside the island.
            let road = z+side*1.84
            box(start,end,p-1.12,p-0.84,road-1.57,road+1.57,.concrete,solid:false)
            for shift:Float in [-0.85,0.85] {
                box(start,end,p-0.84,p-0.79,road+shift-0.24,road+shift+0.24,.asphalt,solid:false)
            }
            let lightZ = cz+side*2.28
            box(start,end,p+5.38,p+5.51,lightZ-0.09,lightZ+0.09,.truss,solid:false)
            box(start,end,p+5.34,p+5.38,lightZ-0.06,lightZ+0.06,.light,solid:false)
            for x:Float in [-195,-179,-159] {
                let z = cz+side*2.49
                box(x-0.05,x+0.05,p+2.66,p+3.21,z-1.03,z+1.03,.canopy,solid:false)
                for dz:Float in [-0.8,0.8] {
                    box(x-0.024,x+0.024,p+3.21,height(z+dz-cz),z+dz-0.024,z+dz+0.024,.steel,solid:false)
                }
                for dir:Float in [-1,1] {
                    let text = side > 0 ? "2  新橋方面  Shimbashi" : "1  豊洲方面  Toyosu"
                    sign(text,x+dir*0.061,p+2.935,z,yaw:dir>0 ? east : west,width:2.04,height:0.53)
                }
            }
        }
        for x in [x0,x1] {
            wallZ(x:x,cz-3.75,cz+3.75,p,p+2.55,.clearPane,t:0.1)
            for j in -3...3 {
                let z = cz+Float(j)*1.23
                box(x-0.06,x+0.06,p,p+2.66,z-0.045,z+0.045,.steel,solid:false)
            }
            box(x-0.09,x+0.09,p+2.55,p+2.72,cz-3.75,cz+3.75,.stationBlue,solid:false)
        }
    }

    private func buildStation() {
        let d = World.deck
        let p: Float = 13, eave: Float = 16.25
        let x0: Float = -211, x1: Float = -146.6, z0: Float = -183.2, z1: Float = -165.8
        let px0: Float = -207, px1: Float = -151.6, pz0: Float = -178.9, pz1: Float = -171.4
        let cz: Float = -175.15

        floor(rect(x0, x1, z0, z1), y: d, .slab, rail: false)
        overlay(rect(x0, x1, z0, z1), .lobbyFloor, y: d)
        columns(xs: [-205, -190, -175, -160, -150], zs: [-180.5, -169.8], 0, d - 0.8, size: 1.6)
        wallX(z: z0, x0, x1, d, p - 0.8, .glass)
        wallX(z: z1, x0, x1, d, p - 0.8, .glass)
        wallZ(x: x0, z0, z1, d, p - 0.8, .wallPanel)
        wallZ(x: x1, z0, z1, d, p - 0.8, .glass, doors: [Door(-175, 6, 3.2)])
        for z in [z0 - 0.4, z1 + 0.3] {
            box(x0 - 0.3, x1 + 0.3, d - 1.4, d + 1.3, z, z + 0.1, .wallPanel, solid: false)
            box(x0 - 0.3, x1 + 0.3, p - 0.8, p + 1.2, z, z + 0.1, .wallPanel, solid: false)
            box(x0, x1, p + 1.2, eave, z + 0.02, z + 0.08, .glass, solid: false)
        }
        floor(rect(x1, -127, -178, -172), y: d, .deck)

        for z in stride(from: Float(-178.6), through: -171.6, by: 1.4) {
            box(-157.2, -155.4, d, d + 1.0, z - 0.17, z + 0.17, .dark)
            box(-155.4, -155.3, d + 0.3, d + 0.9, z - 0.17, z + 0.17, .pink, solid: false)
        }
        box(-156.5, -156.1, d, d + 1.1, z0, -178.9, .glass)
        box(-160, -152.5, d, d + 3, -171.2, z1, .wallPanel)
        box(-160.1, -160, d + 1, d + 2.2, -170.4, -167, .darkGlass, solid: false)
        sign("ゆりかもめ  東京ビッグサイト駅  Tokyo Big Sight Station", -155.2, d + 4.4, -175.15, yaw: east, width: 5)
        sign("のりば  Platforms  ↑", -161.5, d + 3.4, cz, yaw: east, width: 4)
        sign("東京ビッグサイト駅  Tokyo Big Sight Station", x1 + 0.4, d + 4.6, -175, yaw: east, width: 11)
        sign("東京ビッグサイト駅  Tokyo Big Sight Station", -178, d + 0.2, z1 + 0.5, yaw: south, width: 16)
        sign("東京ビッグサイト駅  Tokyo Big Sight Station", -178, d + 0.2, z0 - 0.5, yaw: north, width: 16)
        for x in stride(from: Float(-200), through: -165, by: 7) {
            box(x - 0.4, x + 0.4, p - 0.88, p - 0.82, z0 + 1, z1 - 1, .light, solid: false)
        }

        escalator(from: P2(-163, cz), to: P2(-175.12, cz), y0: d, y1: p)
        stairs(from: P2(-183, cz), to: P2(-197, cz), width: 3, y0: d, y1: p)
        var slabs = [rect(px0, px1, pz0, cz - 1.5), rect(px0, px1, cz + 1.5, pz1)]
        slabs += [rect(px0, -203.1, cz - 1.5, cz + 1.5), rect(-200.5, -197, cz - 1.5, cz + 1.5), rect(-183, -175.12, cz - 1.5, cz + 1.5),
                  rect(-162, px1, cz - 1.5, cz + 1.5)]
        for piece in slabs {
            floor(piece, y: p, .slab)
            overlay(piece, .platformTile, y: p)
        }
        platformHall(px0,px1,cz,p)
        sign("出口  Exit  ↓", -176.5, p + 3.3, cz, yaw: west, width: 3)
        sign("出口  Exit  ↓", -198, p + 3.3, cz, yaw: west, width: 3)
        let lift = P2(-201.8, cz)
        for (y, t) in [(d, p), (p, p + 2.8)] {
            wallZ(x: lift.x + 1.3, cz - 1.3, cz + 1.3, y, t, .steel, doors: [Door(cz, 1.6, 2.3)], t: 0.16)
        }
        wallZ(x: lift.x - 1.3, cz - 1.3, cz + 1.3, d, p + 2.8, .glass, t: 0.16)
        wallX(z: cz - 1.3, lift.x - 1.3, lift.x + 1.3, d, p + 2.8, .glass, t: 0.16)
        wallX(z: cz + 1.3, lift.x - 1.3, lift.x + 1.3, d, p + 2.8, .glass, t: 0.16)
        box(lift.x - 1.3, lift.x + 1.3, p + 2.8, p + 3, cz - 1.3, cz + 1.3, .steel, solid: false)
        addElevator(center: lift, doorX: lift.x + 1.3, stops: [d, p], half: 1.3)
        sign("エレベーター  Elevator", -200.5, d + 2.6, cz, yaw: east, width: 2.2)
        sign("エレベーター  Elevator", -200.5, p + 2.3, cz, yaw: east, width: 2.2)
        box(x0 + 0.2, -204, d, d + 3, -171.2, z1, .wallPanel)
        sign("お手洗い  Toilets", -203.9, d + 2.5, -168.5, yaw: east, width: 2.6)
        box(-153, x1, d, d + 3, z0, -179.6, .wallPanel)
        box(-153, x1, d + 2.4, d + 3, -179.6, -179.5, .pink, solid: false)
        sign("Pocket Mart", -149.8, d + 2.7, -179.45, yaw: south, width: 4)
        sign("きっぷうりば  Tickets", -156.3, d + 3.4, -168.5, yaw: east, width: 3)
        sign("有明フロンティアビル  Ariake Frontier Building  →", -200, d + 2.6, -220.6, yaw: south, width: 6)

        for i in 0..<6 {
            let a = -205.95 + Float(i) * 8.8
            box(a, a + 8.5, 12.05, 15.3, -171, -168.6, .canopy, solid: false)
            for offset:Float in [2.05,6.45] {
                let x = a+offset
                box(x-0.8,x+0.8,p,p+2.12,-171.032,-170.99,.steel,solid:false)
                box(x-0.018,x+0.018,p,p+2.12,-171.048,-171.03,.dark,solid:false)
                for dx:Float in [-0.39,0.39] {
                    box(x+dx-0.27,x+dx+0.27,p+0.84,p+1.89,-171.058,-171.03,.darkGlass,solid:false)
                }
            }
            for (lo,hi) in [(Float(0.16),Float(1.13)),(2.96,5.54),(7.37,8.34)] {
                box(a+lo,a+hi,p+0.74,p+1.94,-171.04,-168.56,.darkGlass,solid:false)
            }
            box(a+0.04,a+8.46,p+0.48,p+0.63,-171.046,-171.01,.stationBlue,solid:false)
            box(a + 0.1, a + 8.4, 12.5, 12.75, -171.03, -168.57, .rail, solid: false)
        }

        area("Tokyo Big Sight Station", "東京ビッグサイト駅", 1, rect(x0, -127, z0, z1), .outdoor)
        area("Yurikamome Platform", "ゆりかもめ のりば", 2, rect(px0, px1, pz0, pz1), .outdoor, label: false)
        areas[areas.count - 1].floorOverride = "3F"
    }

    // The venue's seating chart labels rows A–X, with a cross aisle between G and H.
    private func conferenceSeating(_ y: Float) {
        let pitch: Float = 0.59
        func row(_ center: P2, _ count: Int, rear: P2, letter: Int, first: Int, rise: Float = 0, movable: Int = 0) {
            let across = P2(-rear.y, rear.x)
            let half = Float(count) * pitch / 2
            for i in 0..<count {
                let p = center + across * ((Float(i) + 0.5) * pitch - half)
                let loose = center.y < 0 ? i < movable : i >= count - movable
                auditoriumSeats.append(AuditoriumSeat(origin: V3(p.x, y + 0.08 + rise, p.y), rear: rear, movable: loose, startsBank: i == 0,
                                                       row:letter, number:first+count-1-i))
            }
            let a = center - across * half, b = center + across * half
            let footprint = [a - rear * 0.21, a + rear * 0.24, b + rear * 0.24, b - rear * 0.21]
            solids.append(Solid(pts: Poly.normalized(footprint), y0: y + rise, y1: y + rise + 1.18))
        }
        let flanks = [4, 5, 6, 8, 10, 11, 11] + Array(repeating: 11, count: 12) + [10, 9, 7, 5, 4]
        for (i, count) in flanks.enumerated() {
            let x: Float = i < 7 ? -9.35 + Float(i) : -1.12 + Float(i - 7)
            let rise = Float(max(i - 7, 0)) * 0.08
            let outer = 4.36 + pitch * Float(count)
            if rise > 0 {
                box(x - 0.5, x + 0.5, y, y + rise + 0.08, -outer - 0.04, outer + 0.04, .auditoriumBlue)
            }
            row(P2(x, 0), 11, rear: P2(1, 0), letter:i, first:22, rise: rise)
            for side: Float in [-1, 1] {
                row(P2(x, side * (outer + 4.36) / 2), count, rear: P2(1, 0), letter:i, first:side>0 ? 22-count : 33, rise: rise, movable: i == 7 ? 4 : 0)
            }
        }
        for side: Float in [-1, 1] {
            // Front and rear side blocks face diagonally toward the stage.
            let diagonal = simd_normalize(P2(1, side))
            for i in 0..<7 {
                row(P2(-11.28, side * 10.08) + diagonal * Float(i), 8, rear: diagonal, letter:i, first:side>0 ? 3 : 44)
            }
            // The diagonal sections skip K, O and R to align with the
            // adjacent straight rows on the seating chart.
            for (i,letter) in [7,8,9,11,12,13,15,16,18].enumerated() {
                row(P2(-4.12 + Float(i) * 1.4142, side * 14.35), 10, rear: diagonal,
                    letter:letter, first:side>0 ? 1 : 44)
            }
            stairs(from: P2(17.22, side * 3.8), to: P2(15.38, side * 3.8), width: 1.14, y0: y + 0.08, y1: y + 1.36)
        }
    }

    private func conferenceInterior(_ hall: [P2], _ y: Float) {
        overlay(hall, .auditoriumBlue, y: y + 0.06, t: 0.02)
        conferenceSeating(y)
        for (i, a) in hall.enumerated() {
            let b = hall[(i + 1) % hall.count]
            let d = simd_normalize(b - a), n = P2(-d.y, d.x)
            let inward = n * 0.32
            let corner = i % 2 == 0
            wall(a + inward, b + inward, y + 4.1, y + 10.4, corner ? .acousticGlow : .acoustic, t: 0.09)
            wall(a + n * 0.38, b + n * 0.38, y + 4.05, y + 4.14, .rail, t: 0.12)
            guard !corner && i != 7 else { continue }
            // Glazed control and interpretation booths above the audience.
            let middle = (a + b) / 2
            func strip(_ low: Float, _ high: Float, _ offset: Float, _ width: Float, _ mat: Mat) {
                let p = middle + n * offset
                wall(p - d * 6, p + d * 6, y + low, y + high, mat, t: width)
            }
            auditoriumBooths.append(AuditoriumBooth(origin:V3(middle.x,y,middle.y),tangent:d))
            strip(6.59,6.68,0.78,0.82,.wallPanel)
            strip(8.45,8.62,0.56,0.58,.wallPanel)
            // Angled reflectors and pairs of recessed lights over the booths.
            for k in -5...5 {
                let q = middle+d*(Float(k)*1.64)
                let back = q+n*0.37, front = q+n*2.78
                beams.append(Beam(p0:V3(back.x,y+8.85,back.y),p1:V3(front.x,y+10.18,front.y),
                                  width:1.624,height:0.11,mat:.bayTrim))
                for side:Float in [-1,1] {
                    let c = q+d*(side*0.19)
                    let a = c+n*0.95, b = c+n*1.12
                    beams.append(Beam(p0:V3(a.x,y+9.14,a.y),p1:V3(b.x,y+9.234,b.y),
                                      width:0.13,height:0.04,mat:.light))
                }
            }
        }

        // The dimensioned stage is 20.5 m across, 6.8 m deep with a 0.65 m recess.
        let stage = pts(-17.9, -7.1, -14.25, -10.25, -11.1, -7.1, -11.1, 7.1, -14.25, 10.25, -17.9, 7.1)
        prism(stage, y, y + 0.66, .dark)
        prism(stage, y + 0.66, y + 0.75, .stageMaple)
        for side: Float in [-1, 1] {
            let p = P2(-12.5, 8.5 * side)
            let normal = simd_normalize(P2(1, side))
            stairs(from: p + normal * 1.35, to: p - normal * 0.05, width: 1.55, y0: y + 0.08, y1: y + 0.75)
            box(-17.88, -17.27, y + 0.75, y + 5.8, side * 3.25, side * 3.82, .wallPanel)
            for k in 0..<9 {
                let z = side * (4 + Float(k) * 0.37)
                box(-17.85, -17.72, y + 0.75, y + 4.04, z - 0.175, z + 0.175, .velour, solid: false)
            }
        }
        box(-17.88, -17.27, y + 5.4, y + 5.8, -3.25, 3.25, .wallPanel)
        box(-17.87, -17.8, y + 0.75, y + 5.4, -3.25, 3.25, .velour)
        box(-17.79, -17.74, y + 1.9, y + 5.1, -3.06, 3.06, .fabricLight, solid: false)
        box(-26.55, -18.55, y, y + 8.25, -14, 14, .wallPanel)
        box(-11.15, -11.045, y + 0.63, y + 0.755, -7.1, 7.1, .stageMaple, solid: false)
        prism(hall, y + 10.3, y + 10.45, .ceiling, solid: false)
        func rod(_ p: V3, _ q: V3, _ size: Float, _ mat: Mat = .steel) {
            beams.append(Beam(p0: p, p1: q, width: size, height: size, mat: mat))
        }
        // Suspended steel lattice with triangular reflectors and downlights.
        for i in -5...4 {
            for j in -5...4 {
                if abs(Float(i) + 0.5) + abs(Float(j) + 0.5) > 7 { continue }
                let x = Float(i) * 3, z = Float(j) * 3
                let corners = rect(x, x + 3, z, z + 3)
                let center = P2(x + 1.5, z + 1.5)
                let hub = V3(center.x, y + 9.05, center.y)
                for k in 0..<4 {
                    let p = corners[k], q = corners[(k + 1) % 4]
                    let u = V3(p.x, y + 9.73, p.y), v = V3(q.x, y + 9.73, q.y)
                    rod(u, hub, 0.09)
                    if k < 2 { rod(u, v, 0.105) }
                    let triangle = [p, q, center].map { $0 * 0.94 + center * 0.06 }
                    let copper = (i + j) % 2 == 0 && k % 2 == 1
                    prism(triangle, y + 9.82, y + 9.87, copper ? .stageMaple : .fabricLight, solid: false)
                }
                box(center.x - 0.16, center.x + 0.16, y + 9, y + 9.27, center.y - 0.16, center.y + 0.16, .steel, solid: false)
                box(x + 0.27, x + 0.51, y + 9.76, y + 9.82, z + 1.38, z + 1.62, .light, solid: false)
            }
        }
        // Two staggered battens over the platform and a shorter diagonal
        // bar either side. Each can hangs in a U-shaped yoke.
        func batten(_ a:P2,_ b:P2,_ h:Float,_ count:Int) {
            let d = simd_normalize(b-a), n = P2(-d.y,d.x)
            func bar(_ p:P2,_ q:P2,_ r:Float,_ s:Float,_ w:Float,_ t:Float,_ m:Mat) {
                beams.append(Beam(p0:V3(p.x,y+r,p.y),p1:V3(q.x,y+s,q.y),width:w,height:t,mat:m))
            }
            bar(a,b,h,h,0.12,0.12,.dark)
            for c in [a,(a+b)/2,b] {
                box(c.x-0.027,c.x+0.027,y+h+0.12,y+10.3,c.y-0.027,c.y+0.027,.steel,solid:false)
            }
            for i in 0..<count {
                let c = a+(b-a)*((Float(i)+0.5)/Float(count))
                for side:Float in [-1,1] {
                    let pivot = c+d*(side*0.177)
                    bar(pivot-n*0.04,pivot+n*0.04,h-0.4,h-0.4,0.035,0.41,.steel)
                }
                bar(c-n*0.19,c+n*0.24,h-0.49,h-0.68,0.314,0.34,.dark)
                bar(c+n*0.12,c+n*0.29,h-0.65,h-0.73,0.26,0.25,.dark)
                bar(c+n*0.16,c+n*0.27,h-0.696,h-0.745,0.18,0.042,.fabricLight)
            }
        }
        batten(P2(-11.85,-6.2),P2(-11.85,6.2),8.91,18)
        batten(P2(-9.42,-6.45),P2(-9.42,6.45),7.93,18)
        batten(P2(-11.8,-8.88),P2(-8.65,-7.06),8.55,6)
        batten(P2(-8.65,7.06),P2(-11.8,8.88),8.55,6)
        box(-9.79,-9.31,y+8.05,y+9.32,-0.32,0.32,.dark,solid:false)
    }

    // The two 7F lobbies flank the auditorium. Work in metres from the
    // tower centre, mirroring depth at the two long walls of the hall.
    private func conferenceFoyers(_ y:Float) {
        for side:Float in [-1,1] {
            func p(_ x:Float,_ z:Float) -> P2 { P2(x,side*z) }
            func v(_ x:Float,_ h:Float,_ z:Float) -> V3 { V3(x,y+h,side*z) }
            func part(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ z:Float,_ end:Float,_ mat:Mat,_ solid:Bool=false) {
                box(a,b,y+low,y+high,z*side,end*side,mat,solid:solid)
            }
            func member(_ a:V3,_ b:V3,_ width:Float,_ h:Float,_ mat:Mat) {
                beams.append(Beam(p0:a,p1:b,width:width,height:h,mat:mat))
            }
            func face(_ a:V3,_ b:V3,_ c:V3,_ d:V3,_ mat:Mat) {
                towerFaces.append((a,b,c,d,mat))
                towerFaces.append((d,c,b,a,mat))
            }
            let outline = [p(-13.4,28.89),p(-13.4,24.35),p(-7.3,18.3),p(15.32,18.3),
                           p(16.96,24.7),p(16.96,28.89)]
            overlay(outline,.foyerCarpet,y:y+0.066,t:0.022)
            area(side<0 ? "7F Lobby North" : "7F Lobby South","国際会議場 ロビー",4,outline,.tower,label:false)
            prism(outline,y+4.08,y+4.26,.officeWall,solid:false)
            part(11.74,15.32,4.08,4.26,15.5,18.3,.officeWall)
            part(-2,10.64,0,4.08,18.22,18.37,.officeWall,true)
            for i in 1...6 {
                let h = Float(i)*0.61
                part(-2,10.64,h,h+0.014,18.368,18.382,.bayTrim)
            }
            sign("ロビー  Lobby",13.4,y+3.48,side*26.79,yaw:east,width:2.7,height:0.41)
            part(13.32,13.38,3.22,4.08,25.39,28.19,.bayTrim)
            // Reveal over the ramp, transverse fins, and paired light bands.
            part(-3.2,10.2,3.96,4.08,18.36,20.82,.bayTrim)
            for j in 0...13 {
                let x = Float(j)-3
                part(x-0.042,x+0.042,3.71,4.02,18.36,20.82,.wallPanel)
                part(x+0.4,x+0.55,3.942,3.966,19.9,20.05,.light)
            }
            for s:Float in [-1,1] {
                member(v(0,4.053,20.95),v(s*10,4.053,24.91),0.108,0.028,.light)
                member(v(s*10,4.053,24.91),v(s*8.05,4.053,28.8),0.108,0.028,.light)
                for i in 0...5 {
                    let x = (1+Float(i)*1.88)*s
                    for z:Float in [22.65,24.14,27.88] where z>24 || abs(x)<8.6 {
                        let ring = (0..<12).map { k -> P2 in
                            let a = Float(k)*Float.pi/6
                            return p(x,z)+P2(cos(a),sin(a))*0.093
                        }
                        prism(ring,y+4.055,y+4.083,.light,solid:false)
                    }
                }
            }
            part(-12.9,13.8,3.8,4.08,25.62,26.34,.steel)
            // V frames stand in front of the seating recess. Their solid
            // footprint covers the first 1.7 m of the incline.
            for s:Float in [-1,1] {
                for (a,b) in [(Float(5.63),Float(3.62)),(7.65,9.68)] {
                    let x = s*a, u = s*b
                    part(x-0.44,x+0.44,0,0.14,25.61,26.35,.steel,true)
                    let toe = x + (u-x)*0.215
                    solids.append(Solid(pts:rect(min(x,toe)-0.39,max(x,toe)+0.39,side*25.62,side*26.34),y0:y,y1:y+1.7))
                    let l = v(x-0.39,0.09,25.63), r = v(x+0.39,0.09,25.63)
                    let tl = v(u-0.39,3.83,25.63), tr = v(u+0.39,3.83,25.63)
                    let t = V3(0,0,side*0.7)
                    face(l,r,tr,tl,.towerBrace)
                    face(l+t,r+t,tr+t,tl+t,.towerBrace)
                    face(l,l+t,tl+t,tl,.steel)
                    face(r,r+t,tr+t,tr,.steel)
                    member(l+V3(0.05,0,-side*0.009),tl+V3(0.05,0,-side*0.009),0.016,0.055,.rail)
                }
                if s<0 {
                    wallX(z:side*28.88,-13.35,-3.28,y,y+4.08,.officeWall,
                          doors:[Door(-12.72,1.06,2.22),Door(-6.27,1.06,2.22)],t:0.15)
                } else {
                    part(3.28,13.35,0,4.08,28.81,28.96,.officeWall,true)
                }
                for j in 1...5 {
                    let h = Float(j)*0.62
                    if s<0 && h<2.22 {
                        part(-12.19,-6.8,h,h+0.014,28.795,28.815,.steel)
                        part(-5.74,-3.28,h,h+0.014,28.795,28.815,.steel)
                    } else {
                        part(s*3.28,s*13.35,h,h+0.014,28.795,28.815,.steel)
                    }
                }
                face(v(s*3.3,0,28.8),v(s*3.3,3.77,28.8),v(s*0.94,3.77,28.8),v(s*3.24,0,28.8),.officeWall)
                member(v(s*3.19,0,28.72),v(s*0.88,3.65,28.72),0.19,0.27,.steel)
                for x:Float in [1.34,5.87,8.55,11.23] {
                    if s<0 && x==5.87 { continue }
                    let c = s*x
                    part(c-1.24,c+1.24,0.19,0.38,27.58,28.41,.dark)
                    part(c-1.16,c+1.16,0.38,0.53,27.56,28.18,.foyerWine,true)
                    part(c-1.16,c+1.16,0.53,0.98,28.17,28.41,.foyerWine,true)
                    for edge:Float in [c-1.19,c+1.19] {
                        part(edge-0.062,edge+0.062,0.09,0.69,27.55,28.42,.dark,true)
                        part(edge-0.068,edge+0.068,0.69,0.74,27.54,28.43,.cedar)
                    }
                }
            }
            part(-3.3,3.3,0,3.83,28.84,28.95,.towerBay,true)
            part(-0.05,0.05,0,3.82,28.72,28.86,.steel)
            for h:Float in [0.97,2.18,3.44] {
                let w = 3.24-h*0.61
                part(-w,w,h,h+0.072,28.73,28.86,.steel)
            }
            part(-13.35,13.35,3.76,4.08,28.55,29,.steel)
            // Two ramp runs, a level rest, and a common landing at the
            // head of the diagonal flight. The rise is estimated from six risers.
            let top = y+0.96
            for (a,b,low,high) in [(Float(-2.35),Float(2.52),Float(0.085),Float(0.52)),
                                   (2.52,4.18,0.52,0.52),(4.18,9.05,0.52,0.96)] {
                rampSolid(p(a,19.43),p(b,19.43),width:2.14,y0:y+low,y1:y+high,hollow:false,conveyor:0)
                member(v(a,low-0.08,19.43),v(b,high-0.08,19.43),2.14,0.08,.foyerCarpet)
                face(v(a,0,20.49),v(b,0,20.49),v(b,high,20.49),v(a,low,20.49),.wallPanel)
                towerFaces.append((v(a,low,20.49),v(b,high,20.49),v(b,high+1.04,20.49),v(a,low+1.04,20.49),.clearPane))
                solids.append(Solid(pts:rect(a,b,side*20.47,side*20.51),y0:y,y1:y+high+1))
                for h:Float in [0.06,0.68,1.04] {
                    member(v(a,low+h,20.43),v(b,high+h,20.43),0.067,0.054,.rail)
                    if h>0.1 { member(v(a,low+h,18.58),v(b,high+h,18.58),0.066,0.052,.rail) }
                }
                for j in 0..<4 {
                    let t = Float(j)/4
                    let x = a+(b-a)*t, h = low+(high-low)*t
                    part(x-0.022,x+0.022,h,h+1.05,20.43,20.49,.steel)
                }
            }
            let landing = [p(9.05,18.36),p(15.16,18.36),p(15.16,24.16),p(11.5,20.5),p(9.05,20.5)]
            prism(landing,y,top,.foyerCarpet)
            stairs(from:p(12.13,23.53),to:p(13.33,22.33),width:5.17,y0:y+0.068,y1:top,nosingDepth:0.025)
            // The internal return meets the existing auditorium threshold.
            rampSolid(p(13.48,15.57),p(13.48,18.36),width:3.36,y0:y,y1:top,hollow:false,conveyor:0)
            member(v(13.48,-0.08,15.57),v(13.48,0.88,18.36),3.36,0.08,.foyerCarpet)
            part(9.05,11.8,0,4,18.24,18.45,.officeWall,true)
            part(15.16,15.33,0,4.08,16.94,24.18,.officeWall,true)
            part(11.8,12.23,0,3.39,18.31,18.58,.officeWall,true)
            part(14.65,15.16,0,3.39,18.31,18.58,.officeWall,true)
            for x:Float in [12.23,14.65] {
                part(x-0.044,x+0.044,0.96,3.4,18.15,18.62,.bayTrim,true)
                part(x-0.04,x+0.04,0.96,3.38,17.08,18.15,.wallPanel,true)
            }
            part(9.05,11.5,0,1.99,20.47,20.52,.officeWall,true)
            part(9.05,11.5,1.99,2.05,20.42,20.55,.rail)
            part(11.8,15.16,3.39,4.08,18.31,18.59,.officeWall)
            sign("国際会議場  International Conference Room",13.47,y+3.67,side*18.63,
                 yaw:side<0 ? north : south,width:3.24,height:0.31)
        }
    }

    // Register the long enclosed wings against the lift cores. Dimensions
    // are scaled off the 8F plan, without inferring uses for unlabelled rooms.
    private func eighthFloorPassages(_ y:Float) {
        func block(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ low:Float,_ high:Float,_ m:Mat,_ solid:Bool=false) {
            box(a,b,y+low,y+high,c,d,m,solid:solid)
        }
        func wing(_ a:Float,_ b:Float,_ length:Float) {
            block(a,b,-length,length,0,4.6,.officeWall,true)
            block(a-0.035,b+0.035,-length,length,0.06,0.21,.bayTrim)
            for i in -2...2 {
                let z = Float(i)*length*0.36
                block(b,b+0.53,z-0.9,z+0.9,0,4.6,.wallPanel,true)
                block(b,b+0.55,z-0.91,z+0.91,0.06,0.21,.bayTrim)
                block(b+0.53,b+0.57,z-0.11,z+0.11,1.64,2.13,.light)
            }
        }
        wing(-27.14,-18.46,15.42)
        wing(20.08,27.03,11.04)
        for s:Float in [-1,1] {
            wall(P2(20.08,s*11.04),P2(26.49,s*17.4),y,y+4.6,.wallPanel,t:0.16)
            wall(P2(31,s*5.63),P2(39.24,s*5.63),y,y+4.6,.officeWall,t:0.15)
            wallZ(x:31,min(s*5.63,s*14.68),max(s*5.63,s*14.68),y,y+4.6,.officeWall,t:0.15)
            // Short return at the inner end of each diagonal partition.
            block(26.47,27.57,s*11.03,s*12.31,0,4.6,.wallPanel,true)
            block(28.35,30.08,s*13.05,s*13.16,2.62,3.04,.dark)
            let text = s<0 ? "Sky Dining   •   EV 1–3" : "801–803   •   EV 4–5"
            sign(text,29.22,y+2.83,s*12.97,yaw:s<0 ? south : north,width:2.24,height:0.34)
            sign("804   •   805",-28.72,y+2.61,15.02*s,yaw:s<0 ? north : south,width:1.97,height:0.32)
            block(-29.69,-27.75,14.9*s,14.95*s,2.45,3.31,.bayTrim)
            let z = s*29.16
            if s<0 {
                block(-30.76,-18.98,z-1.66,z+1.66,3.31,3.45,.ceiling)
                block(14.44,30.76,z-1.66,z+1.66,3.31,3.45,.ceiling)
            } else {
                block(-30.76,30.76,z-1.66,z+1.66,3.31,3.45,.ceiling)
            }
            for k in -9...9 {
                let x = Float(k)*3.14
                if s<0 && x > -19 && x < 14 { continue }
                block(x-0.61,x+0.61,z-0.13,z+0.13,3.27,3.32,.light)
            }
        }
        for x:Float in [-28.72,29.22] {
            block(x-1.56,x+1.56,-16.98,16.98,3.31,3.45,.ceiling)
            for k in -5...5 {
                let z = Float(k)*3.02
                block(x-0.14,x+0.14,z-0.67,z+0.67,3.27,3.32,.light)
            }
        }
        // Finish the window returns above the terrace paving.
        for s:Float in [-1,1] {
            overlay([P2(14.7*s,31),P2(12.8*s,31),P2(12.8*s,32.74)],.carpet,y:y+0.071,t:0.013)
        }
        // Wall protection and paired entrance trim on the 804/805 passage.
        block(-27.19,-27.14,-15.36,11.76,0.87,0.98,.wood)
        block(-27.18,-27.14,-15.36,11.76,0.98,1.005,.steel)
        for z:Float in [-1.82,6.88] {
            block(-30.025,-29.967,z-0.88,z+0.88,2.35,2.47,.wood)
            for s:Float in [-1,1] {
                let edge = z+s*0.83
                block(-30.025,-29.966,edge-0.05,edge+0.05,0.08,2.35,.wood)
                let lamp = z+s*1.19
                block(-27.24,-27.14,lamp-0.13,lamp+0.13,1.57,2.12,.steel)
                block(-27.29,-27.24,lamp-0.096,lamp+0.096,1.62,2.07,.light)
            }
        }
        block(5.41,12.2,27.13,27.17,0.08,0.21,.bayTrim)
        block(5.41,12.2,27.13,27.17,0.88,0.96,.wood)
        for z:Float in [28.05,29.35] {
            block(14.05,14.09,z-0.013,z+0.013,2.71,3.32,.steel)
        }
        block(14.02,14.1,27.65,29.75,2.44,2.86,.dark)
        block(-8.35,-5.83,27.43,27.49,2.4,3.36,.bayTrim)
        sign("801–803  ↑",14.16,y+2.65,28.7,yaw:east,width:1.96,height:0.34)
        sign("← 804・805   /   801 ↑",-7.09,y+2.58,27.56,yaw:south,width:2.42,height:0.34)
        // Closed service doors in the projection beside room 804.
        wallZ(x:-30.1,-14.4,-5.5,y,y+4.6,.wallPanel,t:0.16)
        for (x,z) in [(Float(-30.0),Float(-7.09)),(-27.24,12.52)] {
            block(x-0.04,x+0.04,z-0.61,z+0.61,0.08,2.35,.bayTrim)
            block(x-0.052,x+0.052,z-0.54,z+0.54,0.1,2.29,.steel)
            block(x-0.14,x+0.14,z+0.24,z+0.44,1.04,1.09,.rail)
        }
    }

    // 7F and 8F in tower coordinates. Fittings inside the cubicles are illustrative.
    private func towerServices(_ y:Float, level:Int) {
        func span(_ x:Float,_ a:Float,_ b:Float,_ doors:[Float] = []) {
            for z in doors {
                for edge in [z-0.56,z+0.56] {
                    box(x-0.084,x+0.084,y+0.08,y+2.25,edge-0.025,edge+0.025,.steel,solid:false)
                }
                box(x-0.084,x+0.084,y+2.21,y+2.26,z-0.58,z+0.58,.steel,solid:false)
            }
            wallZ(x:x,min(a,b),max(a,b),y,y+3.02,.officeWall,
                  doors:doors.map { Door($0,1.12,2.21) },t:0.14)
        }
        func cross(_ z:Float,_ a:Float,_ b:Float,_ doors:[Float] = []) {
            for x in doors {
                for edge in [x-0.56,x+0.56] {
                    box(edge-0.025,edge+0.025,y+0.08,y+2.25,z-0.084,z+0.084,.steel,solid:false)
                }
                box(x-0.58,x+0.58,y+2.21,y+2.26,z-0.084,z+0.084,.steel,solid:false)
            }
            wallX(z:z,a,b,y,y+3.02,.officeWall,doors:doors.map { Door($0,1.12,2.21) },t:0.14)
        }
        func finish(_ a:Float,_ b:Float,_ c:Float,_ d:Float) {
            overlay(rect(a,b,c,d),.southOfficeTile,y:y+0.074,t:0.018)
            box(a,b,y+2.91,y+3.02,c,d,.ceiling,solid:false)
            let nx = Int(ceil((b-a)/3.1)), nz = Int(ceil(abs(d-c)/2.75))
            for i in 0..<nx {
                let x = a+(b-a)*(Float(i)+0.5)/Float(nx)
                for j in 0..<nz {
                    let z = c+(d-c)*(Float(j)+0.5)/Float(nz)
                    box(x-0.43,x+0.43,y+2.87,y+2.92,z-0.13,z+0.13,.light,solid:false)
                }
            }
        }
        func room(_ en:String,_ jp:String,_ a:Float,_ b:Float,_ c:Float,_ d:Float) {
            area(en+" 7F",jp,4,rect(a,b,c,d),.tower,label:false)
        }
        // A local frame supports both the end-wall and side-wall layouts.
        func fittings(_ origin:P2,_ inward:P2,_ count:Int,_ kind:String) {
            let along = P2(-inward.y,inward.x)
            func block(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ h:Float,_ top:Float,_ mat:Mat,_ solid:Bool=false) {
                let p = origin+along*a+inward*c, q = origin+along*b+inward*d
                box(p.x,q.x,y+h,y+top,p.y,q.y,mat,solid:solid)
            }
            let half = Float(count)*0.52
            if kind == "basin" {
                block(-half,half,0,0.48,0.1,0.85,.taupeCarpet,true)
                block(-half,half,0,0.55,0.85,0.92,.ivory)
                block(-half,half,0.02,0.064,1.04,2.12,.steel)
                block(-half,half,0.02,0.18,2.12,2.17,.light)
            }
            for j in 0..<count {
                let t = Float(j)*1.04-half+0.52
                switch kind {
                case "basin":
                    block(t-0.47,t+0.47,0.06,0.078,1.09,2.08,.darkGlass)
                    block(t-0.26,t+0.26,0.14,0.49,0.92,0.94,.canopy)
                    block(t-0.22,t+0.22,0.17,0.46,0.94,0.945,.steel)
                    block(t-0.023,t+0.023,0.09,0.13,0.92,1.09,.rail)
                    block(t-0.023,t+0.023,0.09,0.26,1.07,1.11,.rail)
                case "urinal":
                    block(t-0.22,t+0.22,0,0.19,0.15,1.16,.ivory,true)
                    block(t-0.22,t+0.22,0.19,0.39,0.31,0.56,.ivory,true)
                    block(t-0.075,t+0.075,0.19,0.205,1,1.08,.steel)
                    block(t-0.51,t-0.48,0,0.48,0.24,1.56,.partition,true)
                default:
                    for edge in [t-0.51,t+0.51] {
                        block(edge-0.01,edge+0.01,0,1.47,0.18,2.25,.partition,true)
                    }
                    block(t-0.48,t+0.48,1.43,1.47,0.2,2.22,.wallPanel,true)
                    block(t+0.32,t+0.4,1.47,1.5,1.04,1.17,.steel)
                    block(t+0.33,t+0.39,1.5,1.51,1.12,1.15,.teal)
                    block(t-0.19,t+0.19,0,0.62,0.1,0.52,.ivory,true)
                    block(t-0.18,t+0.18,0,0.16,0.5,0.89,.canopy)
                }
            }
        }
        if level == 8 {
            // Sheet 18. Both blocks face the eastern lifts. The north
            // entrance turns around the corner beside the restaurant.
            for s:Float in [-1,1] {
                let wing = s<0 ? "North" : "South"
                let x:Float = s<0 ? 3.65 : 5.3
                let edge = x+6.85
                let end:Float = s<0 ? 27.48 : 27.05
                let split:Float = s<0 ? 23.94 : 23.68
                finish(x,edge,s*20.25,s*end)
                if s<0 {
                    span(x,-end,-20.25)
                    cross(-20.25,x,edge,[x+5.67])
                    span(edge,-end,-20.25)
                    // Behind the north block is the enclosed support space.
                    box(-17.38,x-0.08,y,y+4.6,-27.37,-20.25,.officeWall)
                    box(-17.38,-10.1,y,y+4.6,-20.25,-18.58,.officeWall)
                } else {
                    cross(20.25,x,edge)
                    cross(end,x,edge)
                    span(edge,20.25,end,[24.05])
                    sign("お手洗  Restrooms",edge+0.09,y+2.48,24.05,yaw:east,width:2.14,height:0.32)
                    box(-17.36,-8.43,y,y+4.6,20.25,27.32,.officeWall)
                    box(-17.36,-9.75,y,y+4.6,18.36,20.25,.officeWall)
                }
                span(x+4.52,s*20.25,s*end,[s*22.59,s*25.02])
                cross(s*split,x,x+4.52)
                for women in [false,true] {
                    let a:Float = women ? split : 20.25
                    let b:Float = women ? end : split
                    let z = s*(a+b)/2
                    let label = women ? "Women's Washroom" : "Men's Washroom"
                    let jp = women ? "女性用トイレ" : "男性用トイレ"
                    area(wing+" "+label+" 8F",jp,5,rect(x,x+4.52,s*a,s*b),.tower,label:false)
                    let doorZ:Float = women ? 25.02 : 22.59
                    sign(women ? "女性  Women" : "男性  Men",x+4.61,y+2.49,s*doorZ,yaw:east,width:1.34,height:0.29)
                    fittings(P2(x+0.09,z),P2(1,0),women ? 3 : 2,"stall")
                    let wallZ = s*(women ? b-0.09 : a+0.09)
                    fittings(P2(x+3.13,wallZ),P2(0,women ? -s : s),2,"basin")
                    if !women { fittings(P2(x+2.64,s*(b-0.09)),P2(0,-s),2,"urinal") }
                }
                area(wing+" Washroom Hall 8F","トイレ前",5,rect(x+4.52,edge,s*20.25,s*end),.tower,label:false)
                // Riser above the suspended washroom ceiling.
                box(x,edge,y+3.02,y+4.6,s*20.25,s*end,.wallPanel)
            }
            sign("お手洗  Restrooms",9.32,y+2.48,-20.16,yaw:south,width:2.1,height:0.32)
            return
        }
        for s:Float in [-1,1] {
            let wing = s<0 ? "North" : "South"
            let yaw = s<0 ? south : north
            // Organizers' side. The two offset screens leave a common
            // approach along the inside face of the lobby wall.
            finish(6,17.35,s*28.9,s*37.54)
            span(6,s*31.08,s*37.54)
            cross(s*31.08,6,6.78)
            span(6.78,s*28.9,s*31.08,[s*29.85])
            cross(s*37.54,6,17.35)
            span(17.35,s*34.25,s*37.54)
            cross(s*28.9,13.35,17.35,[15.67])
            span(9.68,s*31.6,s*37.54)
            cross(s*31.6,7.96,11.39)
            span(7.96,s*30.11,s*31.6)
            span(11.39,s*30.28,s*32.85)
            cross(s*32.85,9.68,13.73)
            span(13.73,s*32.85,s*37.54,[s*34.58])
            cross(s*30.64,12.42,17.35,[15.67])
            span(13.87,s*30.64,s*33.73)
            cross(s*33.73,13.87,17.35,[15.67])
            room(wing+" Men's Washroom","男性用トイレ",6,9.68,s*31.6,s*37.54)
            room(wing+" Women's Washroom","女性用トイレ",9.68,13.73,s*32.85,s*37.54)
            room(wing+" Washroom Hall","トイレ前",6,17.35,s*28.9,s*37.54)
            sign("お手洗  Restrooms",15.52,y+2.53,s*28.79,yaw:yaw,width:2.3,height:0.37)
            sign("男性  Men",8.78,y+1.66,s*31.49,yaw:yaw,width:1.31,height:0.31)
            sign("女性  Women",15.67,y+2.5,s*30.54,yaw:yaw,width:1.62,height:0.31)
            fittings(P2(7.82,s*37.46),P2(0,-s),3,"stall")
            fittings(P2(6.08,s*33.78),P2(1,0),3,"urinal")
            fittings(P2(9.6,s*33.56),P2(-1,0),2,"basin")
            fittings(P2(11.72,s*37.46),P2(0,-s),3,"stall")
            fittings(P2(11.54,s*32.93),P2(0,s),3,"basin")

            // The plan marks a locker bank only on the 701 side.
            finish(-13.34,-5.68,s*28.9,s*31.78)
            span(-13.34,s*28.9,s*31.78)
            span(-9.52,s*28.9,s*31.78)
            span(-5.68,s*28.9,s*31.78)
            cross(s*31.78,-13.34,-5.68)
            room(wing+" Smoking Room","喫煙室",-9.52,-5.68,s*28.9,s*31.78)
            sign("喫煙室  Smoking Room",-7.6,y+2.53,s*28.73,yaw:yaw,width:2.62,height:0.34)
            box(-9.36,-5.86,y+0.85,y+0.94,s*31.27,s*31.68,.steel)
            for x:Float in [-8.72,-7.6,-6.48] {
                box(x-0.17,x+0.17,y+0.94,y+0.96,s*31.34,s*31.57,.dark,solid:false)
                box(x-0.41,x+0.41,y+1.72,y+2.28,s*31.6,s*31.69,.shopVent,solid:false)
            }
            if s<0 {
                room("Coin Lockers","コインロッカー",-13.34,-9.52,-31.78,-28.9)
                sign("コインロッカー  Lockers",-11.46,y+2.53,-28.73,yaw:south,width:2.8,height:0.34)
                box(-13.18,-9.68,y+0.1,y+2.28,-31.67,-31.03,.bayTrim)
                for i in 0..<8 {
                    let x = -13.16+Float(i)*0.435
                    for j in 0..<3 {
                        let h = 0.17+Float(j)*0.69
                        box(x,x+0.418,y+h,y+h+0.668,-31.04,-31,.wallPanel,solid:false)
                        box(x+0.32,x+0.398,y+h+0.21,y+h+0.41,-31,-30.96,.steel,solid:false)
                        box(x+0.035,x+0.18,y+h+0.52,y+h+0.61,-31,-30.99,.teal,solid:false)
                    }
                }
            }
        }
        // EV 4–5. Both openings face away from the lifts.
        box(27.5,38.3,y+3.31,y+3.45,16,27.4,.ceiling,solid:false)
        for x:Float in [28.65,36.6] {
            box(x-0.14,x+0.14,y+3.22,y+3.31,16.15,27.22,.light,solid:false)
        }
        finish(29.9,34.85,17.3,26)
        for z:Float in [17.3,21.55,26] { cross(z,29.9,34.85) }
        span(29.9,17.3,26)
        span(34.85,17.3,26,[20.73,22.4])
        for s:Float in [-1,1] {
            let z = 21.55+s*2.17
            let label = s<0 ? "Women" : "Men"
            let jp = s<0 ? "女性" : "男性"
            room("Lift Hall "+label+"'s Washroom",jp+"用トイレ",29.9,34.85,21.55,21.55+s*(s<0 ? 4.25 : 4.45))
            sign(jp+"  "+label,34.97,y+2.54,21.55+s*0.85,yaw:east,width:1.48,height:0.3)
            span(32.94,21.55,21.55+s*2.87)
            cross(21.55+s*1.49,34.02,34.85)
            fittings(P2(29.98,z),P2(1,0),3,s<0 ? "stall" : "urinal")
            fittings(P2(34.77,21.55+s*2.86),P2(-1,0),2,"basin")
        }
        // West corridor between the two groups of six speakers' rooms.
        finish(-37.5,-28.7,-11.625,-5.92)
        span(-37.5,-11.625,-5.92)
        span(-28.7,-11.625,-5.92,[-10.6,-6.93])
        cross(-5.92,-37.5,-28.7)
        cross(-8.72,-37.5,-31.08)
        span(-31.08,-10.51,-7.05)
        span(-33.55,-9.76,-7.6)
        for s:Float in [-1,1] {
            let z = -8.72+s*1.41
            let jp = s<0 ? "男性" : "女性"
            let label = s<0 ? "Men" : "Women"
            room("Speakers' "+label+"'s Washroom",jp+"用トイレ",-37.5,-28.7,-8.72,-8.72+s*2.8)
            sign(jp+"  "+label,-28.59,y+2.51,-8.72+s*1.84,yaw:east,width:1.52,height:0.3)
            fittings(P2(-37.42,z),P2(1,0),2,s<0 ? "urinal" : "stall")
            fittings(P2(-32.35,-8.72+s*0.08),P2(0,s),2,"basin")
        }
        finish(-37.5,-28.7,5.92,11.625)
        span(-37.5,5.92,11.625)
        span(-28.7,5.92,11.625,[8.81])
        cross(5.92,-37.5,-28.7)
        cross(8.05,-31.65,-28.7,[-29.43])
        span(-31.65,5.92,8.05)
        sign("給湯室  Pantry",-29.97,y+2.51,8.15,yaw:south,width:1.85,height:0.31)
        room("Speaker Pantry","給湯室",-31.65,-28.7,5.92,8.05)
        room("Speaker Service Hall","講演者控室前",-37.5,-28.7,5.92,11.625)
        sign("給湯室  Pantry",-28.59,y+2.52,8.81,yaw:east,width:1.72,height:0.3)
        // Stainless sink, backsplash and paired runs of cabinet doors.
        box(-31.54,-28.82,y+0.1,y+0.88,6,6.54,.bayTrim)
        box(-31.54,-28.82,y+0.88,y+0.94,6,6.59,.steel,solid:false)
        box(-31.54,-28.82,y+0.94,y+1.93,6,6.04,.southOfficeTile,solid:false)
        box(-31.54,-28.82,y+1.93,y+2.69,6,6.34,.bayTrim,solid:false)
        for j in 0..<5 {
            let x = -31.53+Float(j)*0.54
            for h:Float in [0.18,1.94] {
                let z:Float = h<1 ? 6.54 : 6.34
                box(x,x+0.524,y+h,y+h+0.69,z,z+0.025,.ivory,solid:false)
                let handle:Float = h<1 ? 0.57 : 0.09
                box(x+0.14,x+0.39,y+h+handle,y+h+handle+0.024,z+0.025,z+0.06,.rail,solid:false)
            }
        }
        box(-31.45,-29.02,y+1.89,y+1.93,6.24,6.3,.light,solid:false)
        box(-30.82,-30.04,y+0.94,y+0.954,6.15,6.53,.dark,solid:false)
        box(-30.46,-30.41,y+0.94,y+1.26,6.09,6.14,.rail,solid:false)
        box(-30.46,-30.41,y+1.22,y+1.26,6.14,6.36,.rail,solid:false)
        for z:Float in [5.92,11.625] {
            let d:Float = z<8 ? 1 : -1
            for x:Float in [-34.54,-31.65] {
                span(x,z,z+d*2.13)
                cross(z+d*2.13,x-2.89,x,[x-2.14])
                fittings(P2(x-0.69,z+d*0.08),P2(0,d),1,"basin")
                box(x-2.72,x-1.75,y+0.1,y+1.79,z+d*0.14,z+d*1.07,.wallPanel)
            }
        }
    }

    // 7F cloakroom panorama. The well fits below the continuous 8F slab.
    private func cloakroomGallery(_ y:Float) {
        func part(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ h:Float,_ top:Float,_ mat:Mat,_ solid:Bool=false) {
            box(a,b,y+h,y+top,c,d,mat,solid:solid)
        }
        func disc(_ x:Float,_ z:Float,_ h:Float,_ radius:Float,_ mat:Mat) {
            let ring = (0..<16).map { i -> P2 in
                let t = Float(i)*Float.pi/8
                return P2(x+radius*cos(t),z+radius*sin(t))
            }
            prism(ring,y+h-0.026,y+h+0.006,mat,solid:false)
        }
        func lamp(_ x:Float,_ z:Float,_ h:Float) {
            disc(x,z,h,0.155,.steel)
            disc(x,z,h-0.012,0.117,.light)
        }
        area("Cloakroom Gallery 7F","国際会議場 クローク前",4,rect(27.42,37.5,-17.3,17.3),.tower,label:false)
        part(27.4,37.56,-17.3,17.3,0.066,0.091,.foyerCarpet)
        part(27.4,28.08,-14.65,10.44,0.091,0.098,.taupeCarpet)
        for side:Float in [-1,1] {
            part(27.43,29.89,side*17.3,side*26.05,0.066,0.091,.foyerCarpet)
            part(34.86,37.54,side*17.3,side*26.05,0.066,0.091,.foyerCarpet)
        }
        // The low deck frames a raised, daylight-filled transverse bay.
        part(27.4,37.55,-15.6,-14.65,3.31,3.5,.officeWall)
        part(27.4,37.55,-6.38,16,3.31,3.5,.officeWall)
        part(35.06,37.55,-14.65,-6.38,3.31,3.5,.officeWall)
        part(27.4,35.06,-14.65,-6.38,6.97,7.13,.ceiling)
        for z:Float in [-14.65,-6.38] {
            let s:Float = z < -10 ? 1 : -1
            part(27.4,35.06,z-s*0.13,z,3.32,4.79,.towerBrace)
            part(27.4,35.06,z-s*0.13,z,4.79,6.74,.eastDaylight)
            part(27.4,35.06,z-s*0.13,z,6.74,7.02,.officeWall)
            for h:Float in [3.32,4.76,6.04,6.71] {
                part(27.4,35.06,z,z+s*0.078,h,h+0.064,.bayTrim)
            }
            for i in 0...8 {
                let x = 27.43+Float(i)*0.95
                part(x-0.036,x+0.036,z,z+s*0.114,4.78,6.78,.steel)
                part(x-0.082,x+0.082,z,z+s*0.14,6.57,6.74,.rail)
                if i%2==1 { lamp(x,z+s*0.92,6.97) }
            }
        }
        for x:Float in [27.4,35.06] {
            let s:Float = x<30 ? 1 : -1
            part(x,x-s*0.1,-14.65,-6.38,3.31,7.02,.towerBrace)
            for h:Float in [3.34,6.66] {
                part(x,x+s*0.13,-14.65,-6.38,h,h+0.077,.steel)
                part(x,x+s*0.083,-14.65,-6.38,h+0.08,h+0.14,.light)
            }
        }
        for x:Float in [28.66,32.21,36.28] {
            for j in 0...12 {
                let z = Float(j)*2.62-16.13
                if x>35.06 || z < -14.65 || z > -6.38 { lamp(x,z,3.31) }
            }
        }
        // The escalator enclosure turns into the relief wall at the well.
        part(27.22,27.4,-14.65,10.35,0,3.32,.officeWall,true)
        part(27.39,27.46,-14.65,10.35,0.09,0.19,.bayTrim)
        for i in 0..<8 {
            let z = -6.23+Float(i)*2.07
            part(27.4,27.41,z,z+0.018,0.2,3.31,.steel)
        }
        part(27.4,27.42,-6.28,10.34,1.53,1.546,.steel)
        part(27.41,27.46,-6.23,-5.44,0.24,3.27,.dark)
        for j in 0..<42 {
            let h = 0.25+Float(j)*0.072
            part(27.45,27.49,-6.22,-5.45,h,h+0.022,.rail)
        }
        // Faceted brown relief and projecting metal shelf above the skirting.
        func facet(_ a:V3,_ b:V3,_ c:V3,_ d:V3,_ mat:Mat) {
            towerFaces.append((a,b,c,d,mat))
            towerFaces.append((d,c,b,a,mat))
        }
        func leaf(_ z:Float,_ h:Float,_ w:Float,_ r:Float,_ tilt:Float,_ mat:Mat) {
            func point(_ u:Float,_ v:Float,_ depth:Float) -> V3 {
                V3(27.43+depth,y+h+v*r+u*tilt,z+u*w)
            }
            let a = point(-1,0,0.03), b = point(-0.56,0.97,0.11)
            let c = point(0.58,0.88,0.08), d = point(1,0,0.04)
            let e = point(0.48,-0.88,0.1), f = point(-0.65,-0.92,0.07)
            let m = point(-0.07,0.06,0.29)
            facet(a,b,c,m,mat)
            facet(c,d,e,m,.wood)
            facet(e,f,a,m,mat)
        }
        leaf(-13.48,2.06,0.7,0.78,0.38,.cedar)
        leaf(-12.21,1.41,1.06,1.12,0.29,.wood)
        leaf(-10.59,1.8,0.42,1.34,-0.42,.cedar)
        leaf(-8.93,1.68,1.24,1.16,0.35,.wood)
        leaf(-7.52,3.07,0.33,0.22,-0.14,.cedar)
        part(27.44,28.04,-12.68,-7.63,1.54,1.77,.steel,true)
        part(27.99,28.055,-12.68,-7.63,1.75,1.8,.rail)
        // The glazed partition follows the inside edge of the window recess.
        part(37.26,37.35,-2.7,2.7,0.1,3.31,.clearPane,true)
        for z:Float in [-2.66,-1.33,0,1.33,2.66] {
            part(37.22,37.41,z-0.04,z+0.04,0.1,3.31,.rail)
        }
        for s:Float in [-1,1] {
            part(37.46,37.54,s*2.7,s*17.31,0.09,3.31,.clearPane,true)
            for h:Float in [0.1,3.13] {
                part(37.36,37.58,s*2.7,s*17.31,h,h+0.16,.steel)
            }
            for j in 0...8 {
                let z = s*(2.73+1.817*Float(j))
                part(37.38,37.55,z-0.035,z+0.035,0.1,3.31,.rail)
            }
            for z:Float in [5.3,12.41] {
                let l = V3(37.22,y+0.11,s*z), t = V3(37.22,y+3.29,s*(z+2))
                let a = V3(0,0,s*0.68), b = V3(0.32,0,0)
                facet(l,l+a,t+a,t,.towerBrace)
                facet(l,l+b,t+b,t,.steel)
                facet(l+a,l+a+b,t+a+b,t+a,.steel)
            }
        }
        for j in -5...5 {
            let z = Float(j)*2.99
            part(36.3,37.09,z-1.29,z+1.29,0.25,0.41,.dark)
            part(36.25,36.89,z-1.24,z+1.24,0.41,0.55,.foyerWine,true)
            part(36.89,37.1,z-1.24,z+1.24,0.41,1.04,.foyerWine,true)
            for end in [z-1.27,z+1.27] {
                part(36.24,37.12,end-0.06,end+0.06,0.1,0.69,.bayTrim,true)
                part(36.23,37.13,end-0.07,end+0.07,0.69,0.74,.cedar)
            }
        }
        // Recessed counter under the service soffit with two solid returns.
        part(29.9,34.85,-17.7,-17.23,0.1,0.91,.towerBrace,true)
        part(29.9,34.85,-17.76,-17.09,0.91,1.015,.wood,true)
        part(29.9,34.85,-17.7,-17.21,2.19,3.31,.officeWall)
        for x:Float in [30.08,34.67] {
            part(x-0.18,x+0.18,-17.72,-17.18,0.1,3.31,.officeWall,true)
        }
        for j in 0..<3 {
            let x = 30.55+Float(j)*1.45
            part(x,x+0.014,-17.23,-17.21,0.11,0.9,.steel)
            lamp(x+0.36,-17.45,2.19)
        }
        part(30.27,34.48,-17.64,-17.61,1.016,2.19,.bayTrim)
        for i in 0..<31 {
            let h = 1.03+Float(i)*0.037
            part(30.28,34.47,-17.61,-17.595,h,h+0.007,.steel)
        }
        for z:Float in [-18.98,-18.03] {
            part(30.12,34.62,z-0.038,z+0.038,2.94,3.1,.light)
        }
        sign("クローク  Cloakroom",32.38,y+2.58,-17.17,yaw:south,width:2.25,height:0.32)
        for x:Float in [28.55,30.45,32.35,34.25,36.15] {
            let rim = (0..<20).map { j -> P2 in
                let a = Float(j)*Float.pi/10
                return P2(x+0.124*cos(a),y+3.06+0.124*sin(a))
            }
            for j in 0..<9 {
                func v(_ k:Int) -> V3 { V3(rim[k%20].x,rim[k%20].y,-17.12) }
                facet(v(j),v(j+1),v(18-j),v(19-j),.dark)
            }
        }
        part(27.42,37.54,-17.19,-17.13,2.88,3.32,.officeWall)
    }

    // The east 6F lobby faces the twin flights. Its window aisle is
    // separated from the landing by the open truss and a glass screen.
    private func sixthArrival(_ y:Float) {
        func part(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ h:Float,_ top:Float,_ mat:Mat,_ solid:Bool=false) {
            box(a,b,y+h,y+top,c,d,mat,solid:solid)
        }
        func beam(_ x:Float,_ z:Float,_ h:Float,_ u:Float,_ v:Float,_ top:Float,_ w:Float,_ depth:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(x,y+h,z),p1:V3(u,y+top,v),width:w,height:depth,mat:mat))
        }
        area("Conference Tower 6F East Lobby","会議棟 ロビー",3,[P2(13.81,-14.77),P2(27.72,-14.77),P2(27.72,11.9),
              P2(23.76,11.9),P2(23.76,14.66),P2(13.81,14.66)],.tower,label:false)
        part(13.81,23.76,-14.78,14.66,0.065,0.093,.foyerCarpet)
        part(23.76,27.68,-14.78,-13.31,0.065,0.093,.foyerCarpet)
        part(26.79,27.68,-13.31,11.88,0.065,0.093,.foyerCarpet)
        part(13.8,23.76,-14.78,14.66,4.09,4.23,.officeWall)
        part(13.8,14.26,-13.42,13.42,0.09,0.145,.taupeCarpet)
        part(13.79,13.9,-13.42,13.42,0.12,4.11,.officeWall,true)
        part(13.89,13.94,-9.36,9.36,0.81,3.11,.towerBrace)
        part(13.94,13.95,-9.36,9.36,0.81,3.11,.clearPane)
        for i in -6...6 {
            let z = Float(i)*1.44
            part(13.94,13.96,z-0.009,z+0.009,0.82,3.1,.rail)
        }
        for h:Float in [0.87,3.13] {
            part(13.91,14.145,-3.27,3.27,h-0.212,h+0.212,.dark)
        }
        sign("World clocks 6F",14.07,y+2,0,yaw:east,width:6.44,height:2.66)
        for side:Float in [-1,1] {
            let z = side*10.89
            part(13.9,13.95,z-0.91,z+0.91,0.13,2.41,.wallPanel)
            part(13.95,13.99,z-0.02,z+0.02,0.13,2.41,.steel)
            for s:Float in [-1,1] {
                part(13.99,14.05,z+s*0.09,z+s*0.13,0.88,1.2,.rail)
            }
            beam(13.96,side*0.12,4.063,17.32,side*3.36,4.063,0.12,0.03,.light)
            beam(17.32,side*3.36,4.063,13.96,side*6.77,4.063,0.12,0.03,.light)
            // The silver diagonal columns form two V pairs.
            for (base,cap) in [(Float(5.31),Float(7.43)),(10.98,8.86)] {
                let z0 = side*base, z1 = side*cap
                beam(17.57,z0,0.08,17.57,z1,3.6,0.68,0.91,.towerBrace)
                part(17.19,17.95,z0-0.34,z0+0.34,0.08,0.19,.steel)
                let mid = z0+(z1-z0)*0.22
                solids.append(Solid(pts:rect(17.21,17.93,min(mid,z0)-0.28,max(mid,z0)+0.28),y0:y,y1:y+1.72))
            }
        }
        part(17.2,17.93,-14.64,14.64,3.28,4.08,.towerBrace)
        part(17.17,17.96,-14.64,14.64,3.67,4.06,.bayTrim)
        for j in 0..<8 {
            let h = 3.69+Float(j)*0.048
            part(17.96,17.99,-14.64,14.64,h,h+0.013,.steel)
        }
        for j in -6...6 {
            let z = Float(j)*2.13
            for x:Float in [15.26,18.78,21.86] {
                let bulb = (0..<12).map { k -> P2 in
                    let a = Float(k)*Float.pi/6
                    return P2(x+0.12*cos(a),z+0.12*sin(a))
                }
                prism(bulb,y+4.056,y+4.095,.light,solid:false)
            }
        }
        for x:Float in [23.85,26.75] {
            part(x-0.02,x+0.02,-11.18,-11.14,3.63,4.94,.rail)
        }
        // Full-height screen facing the lobby. Keep the landing approach
        // open around the end post and the rail below the 7F slab.
        part(23.66,23.74,-11.92,10.46,0.08,4.08,.clearPane,true)
        for h:Float in [0.1,3.96] { part(23.57,23.79,-11.92,10.46,h,h+0.12,.steel) }
        for i in 0...10 {
            let z = -11.88+Float(i)*2.22
            part(23.56,23.8,z-0.046,z+0.046,0.08,4.09,.rail)
        }
        // The exposed diagonals follow the pitch of the moving tread belt.
        for x:Float in [23.89,26.71] {
            func chord(_ a:Float,_ b:Float,_ h:Float,_ k:Float,_ w:Float) {
                beam(x,a-12,8.4*a/22.5+h,x,b-12,8.4*b/22.5+k,w,0.1,.towerBrace)
            }
            chord(0,22.5,-1.04,-1.04,0.107)
            chord(0,22.5,-0.24,-0.24,0.103)
            for i in 0..<20 {
                let a = Float(i)*1.125
                chord(a,a+0.15,-1.03,-0.23,0.078)
                chord(a+0.15,a+1.125,-0.23,-1.03,0.071)
            }
        }
        beam(25.3,-12,-1.12,25.3,10.5,7.28,2.94,0.1,.wallPanel)
        for side:Float in [-1,1] {
            beam(27.58,side*6.9,0.08,27.58,side*4.25,3.97,0.44,0.41,.towerBrace)
            part(27.55,27.73,side*6.62,side*7.09,0.09,1.4,.steel,true)
        }
    }

    // Station-facing 8F bay. The side entrance and rear wall
    // follow the 8F plan. Seating groups are estimated from the dining photo.
    private func skyDining(_ y:Float) {
        func part(_ x:Float,_ z:Float,_ w:Float,_ d:Float,_ low:Float,_ high:Float,_ m:Mat,_ solid:Bool=false) {
            box(x-w/2,x+w/2,y+low,y+high,z-d/2,z+d/2,m,solid:solid)
        }
        func round(_ x:Float,_ z:Float,_ r:Float,_ low:Float,_ high:Float,_ m:Mat) {
            let points = (0..<16).map { i -> P2 in
                let a = Float(i)*Float.pi/8
                return P2(x+r*cos(a),z+r*sin(a))
            }
            prism(points,y+low,y+high,m,solid:false)
        }
        let bay = pts(-18.9,-27.48,-18.9,-31,-14.7,-31,-5.3,-39.7,
                      5.3,-39.7,14.7,-31,13.5,-31,13.5,-27.48)
        let privateRoom = rect(-18.9,-11.62,-31,-27.48)
        area("Sky Dining Private Room","空の食堂 個室",5,privateRoom,.tower,label:false)
        area("Sky Dining","空の食堂",5,bay,.tower)
        overlay(bay,.diningFloor,y:y+0.081,t:0.023)
        prism(bay,y+3.84,y+4.03,.diningCeiling,solid:false)
        wallX(z:-27.48,-18.9,13.5,y,y+4.6,.officeWall,t:0.15)
        wallZ(x:-18.9,-31,-27.48,y,y+4.6,.officeWall,t:0.16)
        wallZ(x:-11.62,-31,-27.48,y,y+3.84,.cedar,doors:[Door(-29.66,1.43,2.34)],t:0.14)
        for x:Float in [-10.28,-6.46,-0.25,5.88,10.71] {
            part(x,-27.68,0.64,0.32,0.1,3.84,.cedar,true)
            part(x,-27.87,0.36,0.08,1.45,2.04,.light)
        }
        part(-2.7,-27.58,31.98,0.09,0.1,0.24,.wood)
        // Entrance portal opens onto the passage serving lifts 1–3.
        wallZ(x:13.5,-31,-27.48,y,y+4.6,.cedar,doors:[Door(-29.31,1.88,2.63)],t:0.16)
        part(13.48,-29.3,1.9,3.35,3.01,3.81,.cedar)
        part(13.62,-29.27,0.08,2.6,2.67,3,.ivory)
        sign("空の食堂  Sky Dining",13.68,y+2.82,-29.27,yaw:east,width:2.46,height:0.29)
        for s:Float in [-1,1] {
            let z = -29.31+s*0.94
            part(13.51,z,0.23,0.065,0.11,2.65,.rail)
            part(13.05,z,0.93,0.04,0.14,2.57,.clearPane,true)
            for h:Float in [0.12,2.56] { part(13.05,z,0.96,0.065,h,h+0.05,.steel) }
            part(12.69,z-s*0.045,0.036,0.05,0.91,1.48,.rail)
            round(13.21,-29.31+s*0.61,0.074,2.983,3.018,.light)
        }
        part(13.52,-29.24,3.8,3.25,0.105,0.119,.dark)
        part(11.59,-28.13,1.11,0.54,0.11,1.06,.wood,true)
        part(11.59,-28.13,1.19,0.62,1.06,1.12,.dark)
        part(11.69,-28.13,0.34,0.23,1.12,1.135,.ivory)
        part(13.68,-27.94,0.14,0.68,0.14,1.28,.dark,true)
        sign("MENU",13.77,y+1.08,-27.94,yaw:east,width:0.52,height:0.17)
        // Three glazed faces, with a narrow sill and a continuous transom.
        func windows(_ a:P2,_ b:P2,_ n:Int) {
            let delta = (b-a)/Float(n)
            for h:Float in [0.14,2.71,3.72] {
                wall(a,b,y+h,y+h+0.093,.bayTrim,t:0.12)
            }
            for j in 0...n {
                let p = a+delta*Float(j)
                part(p.x,p.y,0.13,0.13,0.12,3.84,.steel,true)
                part(p.x,p.y,0.168,0.168,0.1,0.29,.bayTrim)
            }
        }
        windows(P2(-5.19,-39.38),P2(5.19,-39.38),9)
        for s:Float in [-1,1] {
            windows(P2(s*5.19,-39.38),P2(s*14.33,-30.91),10)
            for j in 0..<5 {
                let z = -38.35+Float(j)*1.92
                let x = (4.09+Float(j)*2.02)*s
                round(x,z,0.102,3.812,3.845,.light)
            }
        }
        for i in -5...5 {
            let x = Float(i)*2.22
            for j in 0...4 {
                let z = -28.95-Float(j)*2.17
                if abs(x)+abs(z)>43.15 { continue }
                round(x,z,0.136,3.804,3.842,.bayTrim)
                round(x,z,0.092,3.79,3.81,.light)
            }
        }
        for x:Float in [-17.5,-15.3,-13.1] { round(x,-29.19,0.13,3.81,3.85,.light) }
        for z:Float in [-31.28,-35.65] {
            part(0,z,z < -34 ? 15 : 21,0.077,3.809,3.848,.bayTrim)
        }
        // Low translucent dividers have individual frosted leaves.
        func screen(_ x:Float,_ z:Float,_ count:Int) {
            let width = Float(count)*0.52
            part(x,z,width,0.21,0.105,0.25,.dark,true)
            for i in 0..<count {
                let u = x-width/2+0.26+Float(i)*0.52
                let top:Float = i%2==0 ? 1.23 : 1.3
                part(u,z,0.516,0.046,0.25,top,.loungeFrost,true)
                for k in 0..<4 {
                    let h = Float(k)*0.014
                    part(u,z,0.5-0.077*Float(k),0.046,top+h,top+h+0.014,.loungeFrost)
                }
                for j in 0..<3 {
                    part(u-0.13+Float(j)*0.13,z,0.034,0.051,top-0.135,top-0.085,.steel)
                }
            }
        }
        for s:Float in [-1,1] { screen(s*4.12,-35.46,10) }
        screen(-6.4,-30.78,9)
        func table(_ x:Float,_ z:Float,_ pairs:Int,_ upholstery:Mat) {
            let w = Float(pairs)*0.74
            part(x,z,w*0.48,0.49,0.12,0.18,.bayTrim)
            part(x,z,0.136,0.136,0.18,0.82,.dark)
            part(x,z,w,0.91,0.72,0.83,.ivory,true)
            for s:Float in [-1,1] {
                part(x,z+s*0.45,w,0.022,0.51,0.811,.ivory)
                part(x,z+s*0.442,w,0.021,0.401,0.51,.diningLinen)
                part(x+s*w/2,z,0.02,0.901,0.401,0.51,.diningLinen)
                part(x+s*w/2,z,0.024,0.92,0.51,0.816,.ivory)
                for j in 0..<pairs {
                    let u = x-w/2+0.37+0.74*Float(j)
                    let seat = z+s*0.79
                    part(u,seat,0.51,0.48,0.49,0.59,upholstery,true)
                    part(u,seat+s*0.215,0.476,0.084,0.59,0.986,upholstery,true)
                    part(u,seat+s*0.215,0.437,0.084,0.986,1.015,upholstery)
                    part(u,seat+s*0.215,0.373,0.084,1.015,1.029,upholstery)
                    for leg:Float in [-1,1] {
                        part(u+leg*0.2,seat+s*0.17,0.037,0.042,0.11,0.5,.wood)
                        part(u+leg*0.2,seat-s*0.17,0.037,0.042,0.11,0.5,.wood)
                        if upholstery == .diningChair {
                            part(u+leg*0.23,seat,0.043,0.46,0.58,0.76,upholstery)
                        }
                        part(u+leg*0.183,z+s*0.25,0.016,0.196,0.833,0.845,.rail)
                    }
                    round(u,z+s*0.255,0.142,0.831,0.844,.canopy)
                    round(u,z+s*0.255,0.109,0.844,0.848,.ivory)
                    part(u,z+s*0.25,0.16,0.067,0.849,0.874,.ceiling)
                    let glass = u+s*0.212
                    round(glass,z+s*0.103,0.032,0.83,0.837,.rail)
                    part(glass,z+s*0.103,0.009,0.009,0.837,0.909,.rail)
                    round(glass,z+s*0.103,0.039,0.909,0.99,.clearPane)
                }
            }
        }
        // Framed panel and cove lighting at the private table.
        part(-18.78,-29.27,0.08,2.15,1.02,2.49,.wood)
        part(-18.72,-29.27,0.06,2.04,1.08,2.43,.ivory)
        for k in 0..<11 {
            let z = -30.09+Float(k)*0.163
            let h = 1.71+sin(Float(k)*0.76)*0.23
            part(-18.67,z,0.043,0.146,h-0.31,h+0.31,k%3==0 ? .diningChair : .diningLinen)
        }
        part(-18.65,-29.27,0.13,2.22,2.63,2.67,.light)
        table(-15.18,-29.28,4,.diningChair)
        for x:Float in [-9.4,-5.9,-2.4,1.1,4.6,8.1] { table(x,-29.22,2,.diningChair) }
        for s:Float in [-1,1] {
            for x:Float in [1.84,5.26,8.57] { table(s*x,-33.46,2,.diningChair) }
            for x:Float in [1.32,3.99] { table(s*x,-37.62,2,.dark) }
        }
    }

    private func towerMeetingRooms(_ y: Float, level: Int) {
        // Coordinates are local to the tower. Table lengths run along Z in classrooms.
        func item(_ x: Float, _ z: Float, _ w: Float, _ d: Float, _ low: Float, _ top: Float, _ mat: Mat, solid: Bool = false) {
            box(x - w / 2, x + w / 2, y + low, y + top, z - d / 2, z + d / 2, mat, solid: solid)
        }
        func desk(_ x: Float, _ z: Float, _ w: Float, _ d: Float, h: Float = 0.7) {
            item(x, z, w, d, h - 0.052, h, .canopy, solid: true)
            for sx: Float in [-1, 1] {
                for sz: Float in [-1, 1] {
                    item(x + sx * (w / 2 - 0.07), z + sz * (d / 2 - 0.07), 0.044, 0.044, 0.08, h - 0.05, .rail)
                }
            }
        }
        func chair(_ x: Float, _ z: Float, back: P2, lounge: Bool = false) {
            let w: Float = lounge ? 0.66 : 0.44, d: Float = lounge ? 0.72 : 0.48
            let along = back.x != 0
            let mat: Mat = lounge ? .velour : .seat
            item(x, z, along ? d : w, along ? w : d, 0.4, 0.47, mat)
            let offset = d / 2 - 0.016
            if lounge {
                item(x, z, 0.61, 0.63, 0.31, 0.46, .velour)
                item(x, z + back.y * 0.29, 0.64, 0.13, 0.47, 0.94, .velour)
            }
            item(x + back.x * offset, z + back.y * offset, along ? 0.065 : w, along ? w : 0.065, 0.46, 0.89, mat, solid: true)
            for side: Float in [-1, 1] {
                let p = P2(x, z) + P2(-back.y, back.x) * (side * (w / 2 - 0.036))
                for k: Float in [-0.16, 0.16] {
                    item(p.x + k * back.x, p.y + k * back.y, 0.025, 0.025, 0.08, lounge ? 0.6 : 0.41, .rail)
                }
                if lounge { item(p.x, p.y, 0.06, 0.59, 0.6, 0.65, .velour) }
            }
        }
        func rack(_ x: Float, _ z: Float, _ width: Float) { coatRack(x,z,width,y:y) }
        func finish(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ h: Float, _ mat: Mat) {
            overlay(rect(x0, x1, z0, z1), mat, y: y + 0.06, t: 0.02)
            box(x0, x1, y + h, y + h + 0.15, z0, z1, .ceiling, solid: false)
        }

        func sixthFloor() {
            // All positions are in tower metres. The operable partitions are closed.
            func table(_ x: Float, _ z: Float, _ back: P2) {
                let alongX = back.y != 0
                desk(x, z, alongX ? 1.8 : 0.6, alongX ? 0.6 : 1.8)
                let p = P2(x,z) + back * 0.55
                for s: Float in [-0.6, 0, 0.6] {
                    chair(p.x + s * back.y, p.y + s * back.x, back: back)
                }
                let fascia = P2(x,z) - back * 0.21
                item(fascia.x, fascia.y, alongX ? 1.66 : 0.035, alongX ? 0.035 : 1.66, 0.39, 0.65, .steel)
            }
            func fit(_ n: Int, _ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, front: Float, width: Float) {
                let outline = rect(x0, x1, z0, z1)
                let cx = (x0 + x1) / 2, cz = (z0 + z1) / 2
                let w = x1 - x0, d = z1 - z0
                let central = (605...608).contains(n)
                area("Conference Room \(n)", "会議室 \(n)", 3, outline, .tower)
                finish(x0,x1,z0,z1,4.2,.roomCarpet)
                item(cx, cz, w - 1.18, d - 1.24, 0.081, 0.088, central ? .roomCarpet : .taupeCarpet)
                let face = front < cx ? front + 0.12 : front - 0.12
                item(face, cz, 0.18, width + 0.32, 3.29, 3.45, .steel)
                item(face, cz, 0.04, width, 3.29 - width * 0.75, 3.29, .ceiling)
                item(face, cz, 0.07, width, 3.24 - width * 0.75, 3.29 - width * 0.75, .dark)
                if central {
                    item(cx, cz, w - 0.65, d - 0.65, 4.09, 4.12, .light)
                    // Four triangular ceiling panels around the centre track.
                    for i in outline.indices {
                        let p = outline[i], q = outline[(i+1) % 4], mid = P2(cx,cz)
                        let offset = ((p + q) / 2 - mid) * 0.065
                        let panel = [mid + offset, mid + (p - mid) * 0.92, mid + (q - mid) * 0.92]
                        prism(panel, y + 3.7, y + 3.87, .ceiling, solid: false)
                        for j in 1...5 {
                            let pos = mid + (p - mid) * (Float(j) * 0.158)
                            item(pos.x, pos.y, 0.13, 0.13, 3.66, 3.7, .light)
                        }
                    }
                    for i in -4...4 {
                        for s: Float in [-1,1] {
                            item(cx + Float(i) * 1.28, cz + s * 5.13, 0.1, 0.1, 3.66, 3.7, .light)
                        }
                    }
                } else {
                    let bands = Int((w / 2.85).rounded()), pitch = w / Float(bands)
                    for i in 0..<bands {
                        let x = x0 + (Float(i) + 0.5) * pitch
                        item(x, cz, pitch - 0.3, d - 0.8, 3.7, 4.12, .ceiling)
                        if i > 0 { item(x - pitch / 2, cz, 0.24, d - 0.8, 3.94, 3.97, .light) }
                        for j in -2...2 {
                            for s: Float in [-1,1] { item(x + s * 0.7, cz + Float(j) * 1.38, 0.12, 0.12, 3.67, 3.7, .light) }
                        }
                    }
                    let signZ: Float = cz > 0 ? 1 : -1
                    let window = signZ * 27.58
                    let panes = Int((w / 1.45).rounded())
                    for j in 0...panes {
                        item(x0 + Float(j) * w / Float(panes), window, 0.076, 0.11, 0.08, 4.2, .steel)
                    }
                    item(cx, window, w, 0.13, 2.56, 2.64, .steel)
                    for s: Float in [-1, 1] {
                        for j in 0..<5 {
                            item(cx + s * (w / 2 - 0.13 - 0.065 * Float(j)), window - signZ * 0.18,
                                 0.09, j % 2 == 0 ? 0.25 : 0.15, 0.1, 3.91, .taupeCarpet)
                        }
                    }
                    let run = min(3.92, w * 0.68)
                    let base = cx - (cx > 0 ? 1 : -1) * run / 2
                    let end = 2 * cx - base
                    beams.append(Beam(p0: V3(base, y + 0.08, window), p1: V3(end, y + 4.15, window),
                                      width: 0.63, height: 0.28, mat: .canopy))
                }
            }
            let limit: Float = 13.71, side: Float = 13.44
            for x in [-limit, 0, limit] {
                wallZ(x: x, -side, side, y, y + 4.6, .wallPanel, t: 0.16)
            }
            wallX(z: 0, -limit, limit, y, y + 4.6, .wallPanel, t: 0.16)
            for s: Float in [-1, 1] {
                let z = s * side
                let openings: [Float] = [-12.14, -1.38, 1.38, 12.14]
                wallX(z: z, -limit, limit, y, y + 4.6, .wallPanel,
                      doors: openings.map { Door($0, 1.72, 2.45) }, t: 0.16)
                let inner = s * 19.75
                let entries: [Float] = s < 0 ? [-7.5, -4.28, 4.28, 7.5] : [-6, 6]
                let bounds: [Float] = s < 0 ? [-14.48, -5.98, 0, 5.98, 14.48] : [-14.51, 0, 14.51]
                wallX(z: inner, bounds.first!, bounds.last!, y, y + 4.6, .wallPanel,
                      doors: entries.map { Door($0, 1.78, 2.45) }, t: 0.16)
                for x in bounds { wallZ(x: x, min(inner, 27.65*s), max(inner, 27.65*s), y, y + 4.6, .wallPanel, t: 0.16) }
                for x: Float in [-11.7, 11.7] { wallX(z: 27.65*s, x - 2.99, x + 2.99, y, y + 4.2, .clearPane, t: 0.08) }
                for i in entries.indices {
                    let n = (s < 0 ? 604 : 610) - i
                    let x0 = bounds[i] + 0.08, x1 = bounds[i+1] - 0.08
                    let innerRoom = n == 602 || n == 603
                    let front = (n == 601 || n == 603 || n == 609) ? x1 : x0
                    fit(n, x0,x1, min(inner, 27.65*s), max(inner, 27.65*s), front: front, width: innerRoom ? 3 : 3.6)
                    sign("会議室 \(n)", entries[i], y + 2.92, inner - s * 0.12, yaw: s < 0 ? south : north, width: 2.34)
                }
                for dx: Float in [-1,1] {
                    let n = (s < 0 ? 605 : 607) + (dx < 0 ? 1 : 0)
                    fit(n, min(0.08*dx,13.63*dx), max(0.08*dx,13.63*dx), min(0.08*s,13.36*s), max(0.08*s,13.36*s),
                        front: 13.63*dx, width: 3.1)
                    for x: Float in [1.38, 12.14] {
                        sign("会議室 \(n)", dx*x, y + 2.94, z + s * 0.12, yaw: s < 0 ? north : south, width: 2.16)
                    }
                }
            }
            // Individual layouts on sheets 7, 9 and 10 of the conference guide.
            for (n, rows) in [(601,4), (602,2), (609,10)] {
                let cz: Float = n == 609 ? 23.7 : -23.7
                let first: Float = n == 602 ? 3.59 : 10.93
                for row in 0..<rows {
                    let x = first + (n == 602 ? 1 : -1) * Float(row)
                    for s: Float in [-1, 1] {
                        for j in 0..<5 {
                            chair(x, cz + s * (0.63 + Float(j) * 0.57), back: P2(n == 602 ? 1 : -1, 0))
                        }
                    }
                }
            }
            for (n, rows) in [(603,2), (604,4), (610,8)] {
                let first: Float = n == 603 ? -3.24 : -10.95
                for i in 0..<rows {
                    for j in -1...1 {
                        table(first + Float(i) * (n == 603 ? -1.25 : 1.25),
                              (n == 610 ? 24.07 : -24.07) + Float(j) * 2.51, P2(n == 603 ? -1 : 1, 0))
                    }
                }
            }
            for i in 0..<7 {
                for j in -1...1 {
                    for a: Float in [-0.9,0.9] {
                        table(9.72 - Float(i) * 1.25, -6.72 + Float(j) * 4.38 + a, P2(-1,0))
                    }
                }
            }
            for s: Float in [-1,1] {
                for i in -2...2 {
                    let u = Float(i) * 1.8
                    table(-6.81 + u, -6.72 + s * 4.8, P2(0,s))
                    table(-6.81 + s * 4.8, -6.72 + u, P2(s,0))
                }
                for i in 0..<8 {
                    for j in 0..<9 {
                        chair(9.5 - Float(i), 6.72 + s * (0.78 + Float(j) * 0.6), back: P2(-1,0))
                    }
                }
                for i in -1...1 {
                    for j in -1...1 {
                        for a: Float in [-0.9,0.9] {
                            table(-6.81 + Float(i) * 4.04 + s * 0.3, 6.72 + Float(j) * 4.36 + a, P2(s,0))
                        }
                    }
                }
            }
        }
        func sixthLobby() {
            // Register the guide's p. 13 plan to the centre of rooms 605–608.
            func across(_ z: Float, _ a: Float, _ b: Float, door: Float? = nil) {
                wallX(z: z, a, b, y, y + 4.6, .wallPanel, doors: door.map { [Door($0, 1.12, 2.24)] } ?? [], t: 0.14)
            }
            func along(_ x: Float, _ a: Float, _ b: Float, door: Float? = nil) {
                wallZ(x: x, a, b, y, y + 4.6, .wallPanel, doors: door.map { [Door($0, 1.12, 2.24)] } ?? [], t: 0.14)
            }
            // The counter faces the passage to lifts 4 and 5.
            let support = rect(26.82, 30.45, 11.93, 17.25)
            area("Conference Support Center", "会議サポートセンター", 3, support, .tower)
            finish(26.82,32.65,11.93,14.45,3.18,.lobbyFloor)
            across(11.93, 26.82, 32.65)
            along(26.82,11.93,14.45)
            along(32.65,11.93,14.45)
            across(14.45,26.82,28.04,door: 27.43)
            across(14.45,30.45,32.65)
            item(29.23, 14.31, 2.36, 0.6, 0.09, 0.95, .steel, solid: true)
            item(29.23, 14.31, 2.36, 0.79, 0.95, 1, .canopy)
            item(29.23, 14.67, 2.34, 0.06, 0.97, 1.02, .rail)
            item(29.74, 14.31, 5.82, 0.4, 2.35, 4.6, .wallPanel)
            item(28.68, 14.54, 3.43, 0.08, 2.36, 3.41, .ceiling)
            sign("会議サポートセンター", 28.68, y + 2.91, 14.59, yaw: south, width: 3.31)
            for x: Float in [28.42,30.06,31.7] {
                item(x,13.62,0.16,0.16,3.14,3.18,.light)
            }
            for x: Float in [29.58,31.62] {
                item(x,12.07,0.99,0.11,0.08,2.17,.steel)
                item(x,12.13,0.89,0.04,0.08,2.11,.wallPanel)
                item(x - 0.32,12.21,0.17,0.12,1,1.04,.rail)
            }
            // Copier, document feeder, paper trays and counter workstation.
            item(28.58,14.28,0.73,0.57,1,1.31,.wallPanel)
            item(28.58,14.28,0.78,0.6,1.31,1.36,.dark)
            item(28.58,14.23,0.78,0.47,1.36,1.47,.canopy)
            item(28.58,14.27,0.53,0.32,1.47,1.5,.ceiling)
            for h: Float in [1.1,1.21] { item(28.58,14.57,0.49,0.025,h,h+0.023,.steel) }
            item(29.91,14.13,0.08,0.09,1,1.25,.dark)
            item(29.91,14.13,0.53,0.07,1.18,1.52,.dark)
            item(29.91,14.08,0.48,0.015,1.21,1.49,.cityGlass)

            // Narrow organizer offices open off the outer lift passages.
            for (number,a,b,z0,z1,entry) in [(621,Float(30.45),Float(32.65),Float(14.81),Float(26.9),Float(16.14)),
                                            (623,-32.82,-30.02,27.97,32.67,29.03)] {
                let right = number == 621
                along(a,z0,z1,door: right ? entry : nil)
                along(b,z0,z1,door: right ? nil : entry)
                across(z0,a,b)
                across(z1,a,b)
                finish(a,b,z0,z1,2.9,.taupeCarpet)
                area("Organizer Office \(number)", "主催者事務室 \(number)", 3, rect(a,b,z0,z1), .tower)
                sign("主催者事務室 \(number)", right ? a - 0.09 : b + 0.09, y + 2.54, entry, yaw: right ? west : east, width: 2.01)
                for i in 0..<(right ? 4 : 1) {
                    let z = z0 + 3.1 + 2.15 * Float(i)
                    desk(a+0.44,z,0.64,1.8)
                    for offset: Float in [-0.46,0.46] { chair(a+1.04,z+offset,back:P2(1,0)) }
                    item((a+b)/2,z,0.46,1.19,2.86,2.9,.light)
                }
                item((a+b)/2,z0+1,0.48,0.72,2.86,2.9,.light)
                item((a+b)/2,z1-0.26,b-a-0.22,0.42,0.08,1.17,.steel,solid:true)
                item((a+b)/2,z1-0.5,b-a-0.31,0.035,0.18,1.07,.canopy)
            }
            // Service rooms behind the lobby wall. Leave the lift approach open at each end.
            along(-18.1,-14.38,14.38)
            for s: Float in [-1,1] {
                across(s*14.38,-18.1,-13.71,door:-16.6)
                for i in 0..<3 {
                    let z = s * (3.8 + Float(i) * 3.5)
                    let a = z - 1.75, b = z + 1.75
                    along(-15.67,a,b,door:z)
                    across(z + s*1.75,-15.67,-13.71)
                    item(-14.25,z,0.62,0.46,0.08,0.46,.canopy,solid:true)
                }
                across(s*2.05,-15.67,-13.71)
                sign("化粧室  Toilets", -16.57,y+2.65,s*14.49,yaw:s>0 ? south : north,width:2.29)
                item(-17.8,s*7.4,0.46,7.8,0.08,0.92,.steel,solid:true)
                for j in 0..<5 {
                    let z = s * (4.4+Float(j)*1.48)
                    item(-17.74,z,0.51,0.71,0.92,0.97,.canopy)
                    item(-17.98,z,0.055,1.31,1.13,2.16,.cityGlass)
                }
            }
            finish(-18.1,-13.81,-14.38,14.38,3.1,.terrazzo)
            along(-15.67,-2.05,2.05)
            across(0,-18.1,-15.67)
            for s: Float in [-1,1] {
                let z = s * 7.19
                area("6F Restrooms", "化粧室", 3, rect(-18.1,-13.81,z-7.19,z+7.19), .tower, label:false)
                for i in 0..<3 {
                    let stall = s * (3.8 + Float(i)*3.5)
                    item(-14.08,stall,0.25,0.55,0.46,0.88,.wallPanel)
                    item(-14.47,stall,0.4,0.37,0.46,0.5,.ceiling)
                    item(-14.47,stall,0.27,0.23,0.5,0.51,.steel)
                }
                for j in 0..<5 {
                    let basin = s * (4.4+Float(j)*1.48)
                    item(-17.72,basin,0.33,0.49,0.97,0.98,.steel)
                    item(-17.88,basin,0.045,0.04,0.98,1.13,.rail)
                    item(-17.8,basin,0.17,0.04,1.1,1.13,.rail)
                }
            }
            for i in -4...4 { item(-16.63,Float(i)*3.1,0.33,1.03,3.06,3.1,.light) }

            // The lobby arc has a 20.4 m chord and a roughly 2.9 m sagitta.
            let lounge = rect(-27.66,-18.19,-14.4,14.4)
            area("Conference Tower 6F Lobby", "会議棟 ロビー", 3, lounge, .tower)
            finish(-27.66,-18.19,-14.4,14.4,4.21,.foyerCarpet)
            func arc(_ i: Int) -> P2 {
                let angle = Float(i - 20) * 0.0277
                return P2(-3.19 - 19.42 * cos(angle),19.42 * sin(angle))
            }
            for i in 0..<40 {
                let a = arc(i), b = arc(i+1)
                wall(a,b,y+0.08,y+0.32,.towerBrace,t:0.19)
                wall(a,b,y+0.32,y+1.93,.loungeFrost,t:0.058)
                wall(a,b,y+1.93,y+3.56,.clearPane,t:0.058)
                wall(a,b,y+3.56,y+4.2,.bayTrim,t:0.19)
                for j in 0..<9 {
                    let h = y+3.58+Float(j)*0.065
                    beams.append(Beam(p0:V3(a.x,h,a.y),p1:V3(b.x,h,b.y),width:0.21,height:0.018,mat:.steel))
                }
                if i%3==0 {
                    item(a.x,a.y,0.095,0.053,0.28,2.02,.rail)
                    item(a.x,a.y,0.03,0.03,2.02,3.58,.steel)
                }
            }
            // The lower half of the curved screen is frosted. Low benches
            // and two pedestal tables sit against the window opposite it.
            for s:Float in [-1,1] {
                for i in 0..<4 {
                    let z = s*(4.18+Float(i)*1.79)
                    item(-26.97,z,0.62,1.69,0.43,0.54,.dark,solid:true)
                    for dz:Float in [-0.62,0.62] {
                        item(-26.97,z+dz,0.56,0.06,0.09,0.43,.rail)
                        item(-26.97,z+dz,0.62,0.09,0.09,0.13,.steel)
                    }
                }
                let z = s*1.71
                item(-26.54,z,1.08,0.84,0.76,0.824,.wood,solid:true)
                item(-26.54,z,0.076,0.076,0.11,0.77,.rail)
                for angle:Float in [-1,1] {
                    beams.append(Beam(p0:V3(-26.95,y+0.1,z+angle*0.33),
                                      p1:V3(-26.13,y+0.1,z-angle*0.33),width:0.062,height:0.06,mat:.rail))
                    let seatZ = z+angle*0.7
                    item(-26.54,seatZ,0.48,0.49,0.49,0.54,.wood,solid:true)
                    item(-26.54,seatZ+angle*0.22,0.48,0.055,0.5,0.89,.wood,solid:true)
                    for x:Float in [-26.73,-26.35] {
                        for dz:Float in [-0.19,0.19] { item(x,seatZ+dz,0.026,0.026,0.09,0.49,.rail) }
                    }
                }
                beams.append(Beam(p0:V3(-27.23,y+0.09,s*3.28),p1:V3(-27.23,y+3.87,s*5.94),
                                  width:0.45,height:0.48,mat:.towerBrace))
            }
            for i in -5...5 {
                item(-27.63,Float(i)*1.7,0.12,0.083,0.08,4.2,.steel)
                let z = Float(i)*2.47
                item(-18.26,z,0.18,2.44,0.08,3.95,.wallPanel)
                item(-18.37,z,0.05,2.44,0.08,0.21,.steel)
                for x: Float in [-25.95,-23.54,-19.16] { item(x,z,0.16,0.16,4.17,4.21,.light) }
            }
            item(-27.63,0,0.12,17.4,2.97,3.05,.steel)
            for s: Float in [-1,1] {
                sign("会議室  Rooms  " + (s > 0 ? "607–610" : "601–606"), -23.25,y+3.27,s*13.87,yaw:s>0 ? north : south,width:3.16)
                sign("ロビー  Lobby", -23.25,y+3.27,s*14.01,yaw:s>0 ? south : north,width:3.16)
                item(-23.25,s*13.94,3.25,0.09,2.91,3.61,.dark)
                for x: Float in [-24.55,-21.95] { item(x,s*13.94,0.04,0.04,3.61,4.21,.steel) }
            }
        }
        if level == 6 {
            sixthFloor()
            sixthArrival(y)
            sixthLobby()
            return
        }
        // The basic 8F drawing is registered to the tower centre and the four lift cores.
        func topFloor() {
            func across(_ z: Float, _ a: Float, _ b: Float, _ doors: [Float] = []) {
                wallX(z: z, a, b, y, y + 4.6, .wallPanel, doors: doors.map { Door($0, 1.56, 2.35) }, t: 0.16)
            }
            func along(_ x: Float, _ a: Float, _ b: Float, _ doors: [Float] = []) {
                wallZ(x: x, a, b, y, y + 4.6, .wallPanel, doors: doors.map { Door($0, 1.56, 2.35) }, t: 0.16)
            }
            func soffit(_ x: Float, _ z: Float, _ width: Float, _ depth: Float, _ h: Float) {
                item(x, z, width, depth, h, h + 0.16, .ceiling)
                let nx = Int(width / 1.15), nz = Int(depth / 1.15)
                for i in 0..<nx {
                    let u = x + Float(i) * 1.15 - Float(nx - 1) * 0.575
                    for j in 0..<nz {
                        let v = z + Float(j) * 1.15 - Float(nz - 1) * 0.575
                        item(u, v, 0.105, 0.105, h - 0.026, h, .light)
                    }
                    if i % 3 == 1 { item(u + 0.37, z, 0.078, depth * 0.72, h - 0.02, h, .dark) }
                }
            }
            func room(_ n: Int, _ footprint: [P2], _ carpet: Mat) {
                let reception = n == 805
                area(reception ? "Reception Room 805" : "Conference Room \(n)",
                     reception ? "特別応接室 805" : "会議室 \(n)", 5, footprint, .tower)
                overlay(footprint, carpet, y: y + 0.06, t: 0.02)
            }
            func glazing(_ a: P2, _ b: P2, _ panes: Int, _ h: Float) {
                let step = (b - a) / Float(panes)
                wall(a, b, y, y + 0.38, .wallPanel, t: 0.32)
                wall(a, b, y + h - 0.85, y + h - 0.75, .steel, t: 0.34)
                for i in 0...panes {
                    let p = a + Float(i) * step
                    item(p.x, p.y, 0.16, 0.16, 0.35, h, .canopy)
                }
            }

            // 801 in hollow-square configuration, with a suspended central ceiling.
            across(20.25, -5.6, 5.3, [-4.45])
            across(27.05, -5.6, 5.3)
            along(-5.6, 20.25, 27.05, [26.04])
            along(5.3, 20.25, 27.05)
            room(801, rect(-5.6, 5.3, 20.25, 27.05), .roomCarpet)
            item(-0.15, 23.65, 10.9, 6.8, 4.5, 4.58, .ceiling)
            soffit(-0.15, 23.65, 10.1, 3.8, 3.7)
            for side: Float in [-1, 1] {
                item(-0.15, 23.65 + side * 3.09, 10.8, 0.41, 0.081, 0.09, .auditoriumBlue)
                let z = 23.65 + side * 1.575
                for i in 0..<4 {
                    let x = -2.85 + 1.8 * Float(i)
                    desk(x, z, 1.8, 0.45)
                    for k in -1...1 { chair(x + Float(k) * 0.6, z + side * 0.51, back: P2(0, side)) }
                }
                let x = -0.15 + side * 3.825
                for j: Float in [-0.9, 0.9] {
                    desk(x, 23.65 + j, 0.45, 1.8)
                    for k in -1...1 { chair(x + side * 0.51, 23.65 + j + Float(k) * 0.6, back: P2(side, 0)) }
                }
            }
            sign("会議室 801", -4.45, y + 2.77, 20.12, yaw: north, width: 2.1)
            sign("会議室 801", -5.73, y + 2.77, 26, yaw: west, width: 2)
            // Twin doors opposite 801 and a wall of windows overlooking the terrace.
            across(29.85, -9.45, 5.3, [-7.95, -3.45, 3.45])
            for x: Float in [-5.3, 5.3] { along(x, 29.85, 39.7) }
            room(802, rect(-5.3, 5.3, 29.85, 39.7), .meetingCarpet)
            glazing(P2(-5.3, 39.46), P2(5.3, 39.46), 10, 4.2)
            soffit(0, 34.77, 10.6, 9.85, 4.2)
            item(5.15, 34.75, 0.13, 4.88, 0.31, 3.48, .ceiling)
            for i in 0..<6 {
                let x = 2.61 - Float(i) * 1.12
                for j in -1...1 {
                    let z = 34.75 + Float(j) * 2.78
                    desk(x, z, 0.45, 1.8)
                    for k in -1...1 { chair(x - 0.51, z + Float(k) * 0.6, back: P2(-1, 0)) }
                }
            }
            sign("会議室 802", 0, y + 2.74, 29.73, yaw: north, width: 2.6)
            // The utility closet cuts across the narrow end of the 803 window bay.
            let diagonal = P2(-11.8, 33.68), corner = P2(-9.45, 31.33)
            let board = [P2(-9.45, 29.85), P2(-5.3, 29.85), P2(-5.3, 39.7), diagonal, corner]
            room(803, board, .meetingCarpet)
            along(-9.45, 29.85, 31.33)
            wall(corner, diagonal, y, y + 3.8, .wallPanel, t: 0.16)
            glazing(diagonal + P2(0.18, -0.18), P2(-5.3, 39.38), 8, 3.7)
            prism(board, y + 3.7, y + 3.85, .ceiling, solid: false)
            soffit(-7.48, 32.88, 3.85, 5.9, 3.69)
            sign("会議室 803", -7.95, y + 2.74, 29.73, yaw: north, width: 2.2)

            // Fixed furniture in the three executive rooms.
            func boardTable(_ x: Float, _ z: Float, _ transverse: Bool) {
                item(x, z, transverse ? 4.35 : 1.32, transverse ? 1.32 : 4.35, 0.73, 0.81, .wood, solid: true)
                for s: Float in [-1, 1] {
                    item(x + (transverse ? s * 1.52 : 0), z + (transverse ? 0 : s * 1.52),
                         transverse ? 0.15 : 1, transverse ? 1 : 0.15, 0.08, 0.73, .wood)
                    for i in -2...2 {
                        let u = Float(i) * 0.8
                        let a = x + (transverse ? u : s * 1.02), b = z + (transverse ? s * 1.02 : u)
                        let mat: Mat = transverse ? .khaki : .dark
                        item(a, b, 0.61, 0.61, 0.41, 0.52, mat)
                        item(a, b, 0.09, 0.09, 0.12, 0.41, .rail)
                        item(a, b, 0.57, 0.07, 0.09, 0.13, .steel)
                        item(a, b, 0.07, 0.57, 0.09, 0.13, .steel)
                        item(a + (transverse ? 0 : s * 0.28), b + (transverse ? s * 0.28 : 0),
                             transverse ? 0.61 : 0.11, transverse ? 0.11 : 0.61, 0.47, 1.02, mat, solid: true)
                    }
                }
            }
            boardTable(-7.53, 33.83, false)
            along(-30.1, -5.5, 5.5, [-1.82])
            across(-5.5, -39.7, -30.1)
            across(0, -39.7, -30.1)
            across(5.5, -39.7, -30.1, [-35.2])
            room(804, rect(-39.7, -30.1, -5.5, 0), .meetingCarpet)
            // Recessed approach and service partition are separate from the furnished lounge.
            let lobby = pts(-39.48, 5.5, -30.1, 5.5, -30.1, 12.9, -31.7, 12.9)
            area("805 Vestibule", "特別応接室 前室", 5, lobby, .tower, label: false)
            overlay(lobby, .meetingCarpet, y: y + 0.06, t: 0.02)
            prism(lobby, y + 3.7, y + 3.85, .ceiling, solid: false)
            along(-30.1, 5.5, 12.9, [6.88])
            across(12.9, -31.7, -30.1)
            across(8.25, -32.7, -30.1, [-31.37])
            wall(P2(-32.7, 8.25), P2(-34.67, 10.08), y, y + 3.7, .wallPanel, t: 0.16)
            across(10.63, -33.8, -30.1, [-31.37])
            item(-32.47, 9.46, 0.68, 0.68, 0.08, 0.91, .canopy, solid: true)
            for x: Float in [-35.2, -31.5] { item(x, 6.82, 0.19, 0.19, 3.66, 3.7, .light) }
            sign("805  特別応接室", -29.96, y + 2.73, 6.88, yaw: east, width: 2.5)
            room(805, rect(-39.7, -30.1, 0, 5.5), .roomCarpet)
            for s: Float in [-1, 1] {
                let z = s * 2.75
                glazing(P2(-39.46, z - 2.7), P2(-39.46, z + 2.7), 5, 4.5)
                soffit(-34.9, z, 9.6, 5.5, 4.5)
            }
            boardTable(-35.52, -2.92, true)
            // Framed panels on the reception and meeting room walls.
            for i in -1...1 {
                let x = -35.15 + Float(i) * 1.1
                item(x, -0.14, 1.06, 0.08, 1.37, 2.72, .dark)
                item(x, -0.19, 0.99, 0.03, 1.41, 2.68, .teal)
                item(x, -0.21, 0.99, 0.02, 1.72 + 0.24 * Float(i), 1.8 + 0.24 * Float(i), .khaki)
            }
            item(-35.25, 0.15, 1.97, 0.09, 1.37, 2.59, .rail)
            item(-35.25, 0.21, 1.87, 0.04, 1.42, 2.54, .cityGlass)
            item(-31.1, -4.8, 1.65, 0.82, 0.08, 1.13, .wood, solid: true)
            item(-31.1, -4.8, 1.72, 0.87, 1.13, 1.19, .khaki)
            sign("会議室 804", -29.95, y + 2.75, -1.82, yaw: east, width: 2.2)
            sign("特別応接室 805", -35.2, y + 2.74, 5.63, yaw: south, width: 3)
            for s: Float in [-1, 1] {
                let z = 2.27 + s * 1.43
                for (x, count) in [(Float(-37.48), 1), (-35.29, 3), (-33.1, 1)] {
                    let w = 0.78 * Float(count)
                    item(x, z, w, 0.88, 0.15, 0.38, .dark, solid: true)
                    item(x, z + s * 0.37, w, 0.2, 0.38, 0.94, .dark)
                    for k in 0..<count {
                        let u = x - w / 2 + 0.39 + Float(k) * 0.78
                        item(u, z, 0.76, 0.68, 0.38, 0.5, .dark)
                    }
                    for k: Float in [-1, 1] { item(x + k * (w / 2 + 0.08), z, 0.16, 0.88, 0.16, 0.76, .dark) }
                }
                let a = -35.29 + s * 1.03
                item(a, 2.27, 1.96, 0.82, 0.46, 0.51, .clearPane, solid: true)
                for dx: Float in [-0.91, 0.91] {
                    for dz: Float in [-0.36, 0.36] { item(a + dx, 2.27 + dz, 0.04, 0.04, 0.08, 0.46, .rail) }
                }
                for i in -2...2 {
                    let x = -35 + Float(i) * 1.76
                    item(x, 2.75 + s * 2.56, 0.28, 0.21, 2.88, 3.04, .steel)
                    item(x, 2.75 + s * 2.56, 0.27, 0.2, 3.04, 3.08, .light)
                }
            }
        }
        if level == 8 { topFloor(); return }

        // A 1.5 m corridor separates these rooms from the lift cores.
        for n in 1...12 {
            let z = (n <= 6 ? Float(27.3) : -13.05) - Float((n - 1) % 6) * 2.85
            let side: Float = n % 2 == 1 ? -1 : 1
            let entry = z + side * 0.72
            let a = z - 1.425, b = z + 1.425
            wallZ(x: -37.5, a, b, y, y + 3, .wallPanel, t: 0.12)
            wallZ(x: -28.7, a, b, y, y + 3, .wallPanel, doors: [Door(entry, 1.06, 2.15)], t: 0.12)
            wallX(z: a, -37.5, -28.7, y, y + 3, .wallPanel, t: 0.12)
            if n == 1 || n == 7 { wallX(z: b, -37.5, -28.7, y, y + 3, .wallPanel, t: 0.12) }
            finish(-37.5, -28.7, a, b, 2.85, n <= 8 ? .roomCarpet : .taupeCarpet)
            for x: Float in [-36.15, -33.65, -31.15, -29.45] { item(x, z, 0.65, 0.65, 2.815, 2.85, .light) }
            sign("講演者控室 7-\(n)", -28.6, y + 2.39, z, yaw: east, width: 1.66)
            area("Speaker Room 7-\(n)", "講演者控室 7-\(n)", 4, rect(-37.5, -28.7, a, b), .tower, label: false)
            // Recessed vanity, full length mirror and garment stand.
            let vanity = z + side * 1.12
            item(-30.55, vanity, 1.45, 0.55, 0.08, 0.84, .wood, solid: true)
            item(-30.55, vanity, 1.45, 0.55, 0.84, 0.9, .steel)
            item(-30.55, vanity, 0.55, 0.37, 0.9, 0.94, .canopy)
            item(-30.55, z + side * 1.34, 1.22, 0.04, 0.98, 2.02, .darkGlass)
            item(-30.55, z + side * 1.29, 1.28, 0.09, 2.03, 2.11, .light)
            item(-31.65, z - side * 1.34, 0.56, 0.03, 0.23, 2, .darkGlass)
            rack(-30.58, z - side * 1.1, 1.34)
            if n <= 4 {
                for dx: Float in [-0.9, 0.9] {
                    for dz: Float in [-0.225, 0.225] { desk(-34.25 + dx, z + dz, 1.8, 0.45) }
                }
                for i in 0..<6 {
                    for s: Float in [-1, 1] { chair(-35.75 + 0.6 * Float(i), z + s * 0.76, back: P2(0, s)) }
                }
            } else {
                let lounge = n <= 8
                for i in 0..<4 {
                    chair(-37.04, z + (Float(i) - 1.5) * 0.56, back: P2(-1, 0))
                    for s: Float in [-1, 1] { chair(-36.1 + Float(i) * 0.78, z + s * 0.87, back: P2(0, s), lounge: lounge) }
                }
                if lounge {
                    for dx: Float in [-1.2, 0, 1.2] { desk(-34.82 + dx, z, 1.18, 0.6, h: 0.4) }
                } else {
                    for dx: Float in [-0.75, 0.75] {
                        for dz: Float in [-0.265, 0.265] { desk(-34.82 + dx, z + dz, 1.5, 0.53) }
                    }
                }
                desk(-32.15, z + side * 0.69, 0.8, 1.2)
                chair(-32.8, z + side * 0.69, back: P2(-1, 0))
            }
        }

        for side: Float in [-1, 1] {
            let number = side < 0 ? 721 : 722
            let z = side * 31.575, a = z - 2.675, b = z + 2.675
            let entry: Float = 20.42
            for x: Float in [17.35, 21.2] { wallZ(x: x, a, b, y, y + 3, .wallPanel, t: 0.14) }
            wallX(z: side * 34.25, 17.35, 21.2, y, y + 3, .wallPanel, t: 0.14)
            wallX(z: side * 28.9, 17.35, 21.2, y, y + 3, .wallPanel, doors: [Door(entry, 1.05, 2.15)], t: 0.14)
            finish(17.35, 21.2, a, b, 2.9, .taupeCarpet)
            area("Organizer Office \(number)", "主催者事務室 \(number)", 4, rect(17.35, 21.2, a, b), .tower, label: false)
            sign("\(number)  主催者事務室", 19.3, y + 2.48, side * 28.78, yaw: side < 0 ? south : north, width: 2.2)
            for d: Float in [-1.3, 0, 1.3] { item(19.25, z + d, 1.3, 0.5, 2.84, 2.9, .light) }
            for d: Float in [-0.75, 0.75] { desk(19.27, z + d, 0.75, 1.5) }
            for s: Float in [-1, 1] {
                for i in 0..<4 { chair(19.27 + s * 0.69, z + (Float(i) - 1.5) * 0.73, back: P2(s, 0)) }
                for d: Float in [-0.3, 0.3] { chair(19.27 + s * 1.51, z + d, back: P2(s, 0)) }
            }
            item(18.34, side * 29.28, 1.6, 0.55, 0.08, 0.88, .steel, solid: true)
            item(18.34, side * 29.28, 1.6, 0.55, 0.88, 0.94, .canopy)
            item(18.2, side * 34.08, 1.3, 0.07, 0.88, 1.97, .canopy)
            item(17.73, side * 32.92, 0.54, 0.86, 0.08, 1.92, .steel, solid: true)
        }

        // The shared ceiling continues above the counter and the service corridors.
        for side: Float in [-1, 1] {
            // Stop at the lift lobby boundary so the lower corridor soffit
            // clears the higher landing lights and car-number panels.
            item(-33.725, side * 20.18, 12.65, 18.3, 3.07, 3.23, .ceiling)
            item(27.7, side * 30.55, 21, 6.2, 4.26, 4.38, .ceiling)
            for i in 0..<6 {
                let z = side * (12.95 + Float(i) * 2.85)
                item(-28.05, z, 0.49, 0.85, 3.02, 3.07, .light)
            }
        }
        item(33.1, -22.1, 11.2, 13, 3.31, 3.45, .ceiling)
        for x: Float in [28.65, 36.6] {
            item(x, -22.1, 0.28, 10.9, 3.22, 3.31, .light)
        }

        // Cloakroom storage is behind the public counter and its side gate.
        finish(29.9, 34.85, -26, -17.3, 3.15, .taupeCarpet)
        wallX(z: -26, 29.9, 34.85, y, y + 3.3, .wallPanel, t: 0.16)
        wallX(z: -19.66, 29.9, 34.85, y, y + 3.3, .wallPanel, doors: [Door(30.62, 1.12, 2.2)], t: 0.16)
        wallZ(x: 29.9, -26, -17.3, y, y + 3.3, .wallPanel, t: 0.16)
        wallZ(x: 34.85, -26, -17.3, y, y + 3.3, .wallPanel, doors: [Door(-18.48, 1.12, 2.2)], t: 0.16)
        cloakroomGallery(y)
        for x: Float in [31.5, 33.25] { chair(x, -18.44, back: P2(0, -1)) }
        for i in 0..<5 { rack(32, -24.5 + Float(i) * 0.68, 0.9) }
        for x: Float in [30.26, 34.5] {
            for i in 0..<4 {
                let z = -25.28 + Float(i) * 1.22
                for h: Float in [0.15, 0.7, 1.25, 1.8] { item(x, z, 0.46, 1.2, h, h + 0.05, .steel) }
                for dz: Float in [-0.58, 0.58] { item(x, z + dz, 0.45, 0.035, 0.08, 1.84, .steel, solid: true) }
            }
        }
        for z: Float in [-25, -22.6, -20.4, -18.4] { item(32.4, z, 1.5, 0.4, 3.1, 3.15, .light) }
        area("Cloakroom 7F", "クローク", 4, rect(29.9, 34.85, -26, -17.3), .tower, label: false)

        for number in 701...703 {
            let large = number == 703, facing: Float = number == 701 ? -1 : 1
            let x0: Float = number == 701 ? 29.93 : 21.45
            let x1 = x0 + (large ? 16.63 : 8.15)
            let z0: Float = large ? 28.9 : -37.54, z1: Float = large ? 37.53 : -28.9
            let cx = (x0 + x1) / 2, cz = (z0 + z1) / 2
            let front = facing > 0 ? x0 : x1
            let rowCount = large ? 11 : 5
            let entrances = large ? [x0 + 1.55, x1 - 1.22] : [front + facing * 1.55]
            for x in [x0, x1] { wallZ(x: x, z0, z1, y, y + 4.25, .wallPanel, t: 0.14) }
            wallX(z: large ? z1 : z0, x0, x1, y, y + 4.25, .wallPanel, t: 0.14)
            wallX(z: large ? z0 : z1, x0, x1, y, y + 4.25, .wallPanel,
                  doors: entrances.map { Door($0, 1.56, 2.25) }, t: 0.14)
            for x in entrances {
                sign("会議室 \(number)", x, y + 2.65, large ? z0 - 0.11 : z1 + 0.11, yaw: large ? north : south, width: 2.18)
            }
            area("Conference Room \(number)", "会議室 \(number)", 4, rect(x0, x1, z0, z1), .tower)
            finish(x0, x1, z0, z1, 4.2, .roomCarpet)
            for s: Float in [-1, 1] {
                item(cx, cz + s * 4.03, x1 - x0, 0.55, 0.081, 0.09, .auditoriumBlue)
                let hasDoors = large ? s < 0 : s > 0
                wallX(z: cz + s * 4.22, x0, x1, y + 0.1, y + 1.12, .concrete,
                      doors: hasDoors ? entrances.map { Door($0, 1.56, 2.25) } : [], t: 0.07)
            }
            let bands = large ? 6 : 3
            let pitch = (x1 - x0) / Float(bands)
            for i in 1..<bands {
                item(x0 + Float(i) * pitch, cz, 0.34, 8.15, 4.14, 4.2, .light)
            }
            for i in 0..<bands {
                let x = x0 + (Float(i) + 0.5) * pitch
                item(x, cz, pitch - 0.34, 8.16, 3.7, 4.19, .wallPanel)
                item(x, cz, pitch - 0.34, 8.16, 3.69, 3.71, .ceiling)
                for j in -3...3 {
                    for s: Float in [-1, 1] { item(x + s * 0.79, cz + Float(j) * 1.15, 0.13, 0.13, 3.67, 3.69, .light) }
                }
            }
            item(front + facing * 0.16, cz, 0.13, 3.74, 0.61, 3.45, .steel)
            item(front + facing * 0.24, cz, 0.045, 3.6, 0.68, 3.38, .ceiling)
            item(front + facing * 0.26, cz, 0.21, 3.88, 3.41, 3.56, .steel)
            item(front + facing * 0.5, cz - 2.96, 0.18, 1.35, 0.08, 1.25, .dark, solid: true)
            item(front + facing * 0.6, cz - 2.96, 0.05, 1.23, 1.25, 2.24, .canopy)
            item(front + facing * 0.64, cz - 2.96, 0.09, 1.3, 1.18, 1.25, .steel)
            desk(front + facing * 1.22, cz, 0.6, 1.8)
            for s: Float in [-1, 1] { chair(front + facing * 0.68, cz + s * 0.48, back: P2(-facing, 0)) }
            for i in 0..<rowCount {
                let x = front + facing * ((large ? 3.5 : 2.725) + Float(i) * 1.1)
                for j in -1...1 {
                    let z = cz + Float(j) * 2.57
                    desk(x, z, 0.45, 1.8)
                    for k in -1...1 {
                        chair(x + facing * 0.51, z + Float(k) * 0.6, back: P2(facing, 0))
                    }
                }
            }
        }
    }

    // Coordinates run across a bay and outward from the tower axis.
    // Order matches the station, waterfront, West Halls and escalator.
    private func conferenceBay(_ face:Int) {
        let station = face == 0
        let sign:Float = face < 2 ? -1 : 1
        func point(_ u:Float,_ y:Float,_ depth:Float) -> V3 {
            face.isMultiple(of:2) ? V3(u,y,sign*depth) : V3(sign*depth,y,u)
        }
        func panel(_ a:Float,_ b:Float,_ h:Float,_ top:Float,_ near:Float,_ far:Float,_ mat:Mat) {
            let l = point(a,h,near), r = point(b,top,far)
            box(min(l.x,r.x),max(l.x,r.x),h,top,min(l.z,r.z),max(l.z,r.z),mat,solid:false)
        }
        // The terrace guard is set behind the projecting metal edge.
        // Give its thin rails a continuous collision surface.
        let edge = point(-43.7,52.6,43.7), end = point(43.7,52.6,43.7)
        let normal = P2(edge.x+end.x,edge.z+end.z)*(0.05/87.4)
        let l = P2(edge.x,edge.z), r = P2(end.x,end.z)
        solids.append(Solid(pts:Poly.normalized([l-normal,r-normal,r+normal,l+normal]),y0:52.6,y1:53.72))
        for y:Float in [53.14,53.66] {
            panel(-43.7,43.7,y,y+0.06,43.66,43.74,.pierFrame)
        }
        for k in -19...19 {
            let t = Float(k)*2.3
            panel(t-0.038,t+0.038,52.6,53.66,43.66,43.74,.pierFrame)
        }
        func gallery(_ span:Float,_ y:Float,_ back:Float,_ front:Float,_ count:Int) {
            let pitch = 2*span/Float(count)
            panel(-span,span,y-0.14,y,back,front,.pierFrame)
            for i in 0...count {
                let x = -span+Float(i)*pitch
                panel(x-0.04,x+0.04,y-0.19,y+0.92,front-0.09,front,.pierFrame)
                panel(x-0.055,x+0.055,y-0.24,y-0.13,back,front+0.03,.dark)
                if i == count { continue }
                for j in 0..<4 {
                    let start = x+Float(j)*pitch/4
                    panel(start+0.015,start+pitch/4-0.015,y-0.18,y-0.14,back,front,.steel)
                }
            }
            for h:Float in [0.38,0.92] {
                panel(-span,span,y+h,y+h+0.05,front-0.1,front+0.03,.rail)
            }
        }
        for side:Float in [-1,1] {
            func jamb(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ near:Float,_ far:Float,_ mat:Mat) {
                panel(min(a*side,b*side),max(a*side,b*side),low,high,near,far,mat)
            }
            jamb(2.7,5.42,43.54,48.28,40.72,40.83,.pierFrame)
            if station {
                jamb(8.68,11.04,35.16,40.12,34.58,34.69,.pierFrame)
                jamb(7.43,8.69,35.16,40.12,32.93,33.01,.darkGlass)
                jamb(8.61,8.69,35.16,40.12,33.01,34.58,.bayTrim)
            } else {
                jamb(7.66,8.7,35.16,40.12,33.02,33.09,.darkGlass)
                jamb(8.61,8.7,35.16,40.12,34.08,34.83,.pierFrame)
                jamb(8.68,11.04,35.16,40.12,34.68,34.77,.darkGlass)
                for h:Float in [35.32,36.86,38.4,39.97] {
                    jamb(8.68,11.04,h,h+0.085,34.77,34.91,.pierFrame)
                }
            }
        }
        gallery(9.94,35.53,34.15,35.23,14)
        gallery(4.44,43.63,40.93,42.12,6)
        // Vertical joints and folded lip. Only the station fascia has lettering.
        for i in -7...7 {
            let x = Float(i)*1.51
            panel(x-0.016,x+0.016,33.45,35.3,34.68,34.73,.dark)
        }
        panel(-11.66,11.66,34.35,34.38,34.68,34.74,.bayTrim)
        panel(-11.66,11.66,33.25,33.44,34.56,34.9,.dark)
        panel(-11.66,11.66,33.14,33.25,34.52,34.96,.steel)
        panel(-11.66,11.66,33.56,33.63,34.54,34.91,.pierFrame)
        panel(-11.66,11.66,33.44,33.49,34.54,34.79,.steel)
        // Behind the lower V the curtains stop short of each return.
        if station { panel(-7.43,7.43,35.18,40.02,32.93,33.01,.towerCurtain) }
        panel(-8.68,8.68,39.99,42.02,33.94,34.11,.bayTrim)
        for j in -5...5 {
            let x = Float(j)*1.68
            panel(x-0.044,x+0.044,39.99,42.02,34.12,34.22,.pierFrame)
        }
        for h:Float in [40.21,41.76] {
            panel(-8.68,8.68,h,h+0.08,34.13,34.22,.pierFrame)
        }
        // The six station downlights sit in individual dark coffers between
        // transverse ribs. Two outer panels close against the cheeks.
        let underside:Float = 41.94
        for j in -4...3 {
            let x = (Float(j)+0.5)*1.42
            let front:Float = abs(x)>4.7 ? 40.24 : 40.94
            panel(x-0.711,x+0.711,underside,42.11,34.21,front,.bayTrim)
            panel(x-0.71,x-0.68,underside-0.04,underside,34.21,front,.dark)
            for depth:Float in [35.57,39.59] {
                panel(x-0.71,x+0.71,underside-0.035,underside,depth,depth+0.034,.dark)
            }
            guard station && j >= -3 && j < 3 else { continue }
            panel(x-0.61,x+0.61,41.91,41.94,35.61,39.59,.dark)
            func disc(_ r:Float,_ y:Float,_ mat:Mat) {
                let ring = (0..<24).map { k -> P2 in
                    let theta = Float(k)*Float.pi/12
                    return P2(x+r*cos(theta),-37.68+r*sin(theta))
                }
                prism(ring,y,y+0.032,mat,solid:false)
            }
            disc(0.27,41.88,.pierFrame)
            disc(0.236,41.85,.rail)
            disc(0.184,41.82,.shellMetal)
            disc(0.084,41.79,.darkGlass)
        }
        // Fit the sill to the clear width of the fold at its top edge.
        // The recess tapers inward by 15.8 m over its 23.31 m rise.
        let sillHalf:Float = (50.61-43.53)*15.8/23.31-0.06
        panel(-6.4,6.4,42.05,43.53,40.03,40.15,.bayTrim)
        panel(-sillHalf,sillHalf,42.05,42.95,37.9,40.96,.bayTrim)
        panel(-sillHalf,sillHalf,42.95,43.53,37.9,40.96,.pierFrame)
        panel(-sillHalf,sillHalf,42.9,42.96,37.9,41.11,.dark)
        for j in -3...3 {
            let x = Float(j)*1.34
            panel(x-0.025,x+0.025,42.05,43.51,40.95,41.01,.dark)
            panel(x-0.025,x+0.025,42.87,42.92,37.9,41.04,.pierFrame)
        }
        // Close the soffit behind the trim and outline the transom.
        panel(-6.44,6.44,41.97,42.08,34.21,40.15,.bayTrim)
        // The frame follows the triangular head behind the maintenance
        // rail. Three horizontal lights and a narrow inset panel on one
        // side of the centre stile are visible in the station elevation.
        beams.append(Beam(p0:point(0,47.55,40.42),p1:point(0,50.56,45.8),width:0.18,height:0.12,mat:.dark))
        for side:Float in [-1,1] {
            beams.append(Beam(p0:point(0,47.46,41.3),p1:point(side*4.66,43.47,41.3),width:0.23,height:0.22,mat:.pierFrame))
            beams.append(Beam(p0:point(0,47.12,41.17),p1:point(side*4.18,43.61,41.17),width:0.105,height:0.13,mat:.steel))
            for k in 1...2 {
                let u = side*Float(k)*1.36
                panel(u-0.048,u+0.048,43.57,47.12-abs(u)*0.84,41.19,41.29,.pierFrame)
            }
        }
        panel(-0.073,0.073,43.6,47.42,41.19,41.29,.pierFrame)
        for h:Float in [44.39,45.3,46.21] {
            let w = (47.13-h)*1.19
            panel(-w,w,h,h+0.084,41.22,41.32,.pierFrame)
        }
        if station {
            panel(-0.91,-0.84,43.64,44.94,41.29,41.36,.steel)
            panel(-0.91,0,44.87,44.94,41.29,41.36,.steel)
        }
        // The upper window sits behind the top rail in the deep recess.
        panel(-4.53,4.53,43.52,48.1,40.87,40.93,.dark)
        // Horizontal cap and continuous glazing beads above the six lamps.
        panel(-4.68,4.68,42.96,43.08,41.01,41.19,.steel)
        for j in -3...3 {
            let x = Float(j)*1.42
            panel(x-0.044,x+0.044,41.87,42.95,40.96,41.03,.pierFrame)
        }
    }

    // The recessed soffit is visible from the whole plaza. Its courses radiate
    // from the dark diamond at the intersection of the four conference wings.
    private func towerSoffit() {
        let corners = [P2(0,-6),P2(6,0),P2(0,6),P2(-6,0)]
        prism(corners,33.51,33.61,.darkGlass,solid:false)
        func seam(_ a: P2, _ b: P2, _ width: Float, _ mat: Mat) {
            beams.append(Beam(p0:V3(a.x,33.44,a.y),p1:V3(b.x,33.44,b.y),width:width,height:0.07,mat:mat))
        }
        for i in corners.indices {
            let a = corners[i], b = corners[(i+1)%4]
            let v = a / 6, u = b / 6
            let end = v*34.5, wing = end + u*11.45
            let inner = (u+v)*11.45
            prism([a,end,wing,inner,(a+b)*0.5],33.52,33.64,.soffitSheet,solid:false)
            seam(a,b,0.17,.pierFrame)
            seam(a,end,0.09,.dark)
            for j in 1...3 {
                let offset = u*(Float(j)*2.85)
                for side:Float in [-1,1] {
                    seam(v*max(6-Float(j)*2.85,Float(j)*2.85)+offset*side,end+offset*side,0.063,.dark)
                }
            }
            // Deep radial expansion joints where the four fields meet.
            let tie = (a+b)*0.5
            seam(tie,inner,0.28,.dark)
            for sign:Float in [-1,1] {
                let offset = (u-v)*0.17*sign
                seam(tie+offset,inner+offset,0.055,.pierFrame)
            }
            // The diamond has pointed extensions at each end.
            prism([v*5+u,v*9.2,v*5-u],33.41,33.5,.dark,solid:false)
            for side:Float in [-1,1] {
                let offset = u*side*11.39
                seam(inner+(side-1)*11.45*u,end+offset,0.14,.pierFrame)
            }
            // Fill the mirrored half of this cross arm up to the adjoining pyramid.
            prism([a,end,end-u*11.45,(v-u)*11.45,(a-b)*0.5],33.52,33.64,.soffitSheet,solid:false)
        }
        for j in -5...5 {
            let x = Float(j)*0.94, reach = 5.79-abs(x)
            seam(P2(x,-reach),P2(x,reach),0.064,.steel)
            seam(P2(-reach,x),P2(reach,x),0.04,.pierFrame)
        }
    }

    // The four glazed supports continue to the plaza. Structural rails sit
    // behind the outer panes, with a second grid supporting the glass.
    private func towerPier(_ sx:Float,_ sz:Float) {
        let d = World.deck, top:Float = TowerPierGrid.top
        let center = P2(23.5*sx,23.5*sz)
        // The 10 m lift core is offset 1.1 m from the curtain wall centre.
        // Close the four unequal strips up to the edge of the lobby soffit.
        let cx = 22.4*sx, cz = 22.4*sz
        let left = center.x-7.63, right = center.x+7.63
        box(left,right,d+3.44,d+3.56,center.y-7.63,cz-5,.ceiling,solid:false)
        box(left,right,d+3.44,d+3.56,cz+5,center.y+7.63,.ceiling,solid:false)
        box(left,cx-5,d+3.44,d+3.56,cz-5,cz+5,.ceiling,solid:false)
        box(cx+5,right,d+3.44,d+3.56,cz-5,cz+5,.ceiling,solid:false)
        let strip = (cx+5+right)/2
        for offset:Float in [-2.95,0,2.95] {
            box(strip-0.18,strip+0.18,d+3.398,d+3.44,cz+offset-0.7,cz+offset+0.7,.pierFrame,solid:false)
            box(strip-0.15,strip+0.15,d+3.39,d+3.4,cz+offset-0.66,cz+offset+0.66,.light,solid:false)
        }
        for normal in [P2(0,-1),P2(1,0),P2(0,1),P2(-1,0)] {
            let axis = P2(abs(normal.y),abs(normal.x))
            let entry = normal.x == 1
            let door = -1.1*sz
            func p(_ u:Float,_ depth:Float) -> P2 { center+axis*u+normal*depth }
            func block(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ r:Float,_ t:Float,_ mat:Mat) {
                let v = p(a,r), w = p(b,r+t)
                box(min(v.x,w.x),max(v.x,w.x),low,high,min(v.y,w.y),max(v.y,w.y),mat,solid:false)
            }
            let opening = entry ? [Door(7.7+door,3.8,3.25)] : []
            wall(p(-7.7,7.66),p(7.7,7.66),d,top,.pierPane,doors:opening,t:0.065)
            // The two short end zones bracket six three-light tiers. The
            // structural channels divide the face into three equal bays.
            let pitch = TowerPierGrid.pitch
            func level(_ row:Int) -> Float { d+Float(row)*pitch }
            let head = level(22)
            let sill = entry ? d+4.08 : level(2)
            block(-7.4,7.4,d+3.46,top,6.42,0.08,.dark)
            if !entry {
                block(-2.51,2.51,d,d+1.89,7.46,0.14,.dark)
                for j in -2...2 {
                    let u = Float(j)*0.96
                    block(u-0.014,u+0.014,d,d+1.89,7.6,0.022,.pierFrame)
                }
            }
            func rail(_ y:Float,_ height:Float,_ depth:Float,_ thickness:Float,_ material:Mat) {
                if entry && y < d+3.42 {
                    block(-7.7,door-1.9,y,y+height,depth,thickness,material)
                    block(door+1.9,7.7,y,y+height,depth,thickness,material)
                } else {
                    block(-7.7,7.7,y,y+height,depth,thickness,material)
                }
            }
            for row in 0...22 {
                let y = level(row)
                let landing = row%3 == 2
                rail(y-0.046,0.085,7.62,0.23,.shellMetal)
                if !landing { continue }
                rail(y-0.21,0.18,row==2 ? 7.4 : 6.51,row==2 ? 0.17 : 1.06,.westLining)
                rail(y-0.16,0.1,7.61,0.38,.pierFrame)
                for j in -3...3 {
                    let u = Float(j)*2.55
                    if entry && row==2 && abs(u-door)<2.06 { continue }
                    block(u-0.07,u+0.07,y-0.18,y+0.04,7.63,0.42,.steel)
                }
                if row==2 { continue }
                for h:Float in [0.48,0.94] {
                    block(-7.22,7.22,y+h,y+h+0.046,7.12,0.06,.pierFrame)
                }
                for j in -5...5 {
                    let u = Float(j)*1.275
                    block(u-0.026,u+0.026,y,y+0.98,7.12,0.06,.pierFrame)
                }
            }
            for j in -6...6 {
                let u = Float(j)*1.275
                let low = entry && abs(u-door)<1.95 ? d+3.42 : d
                let primary = abs(j)==2
                let w:Float = primary ? 0.086 : 0.026
                block(u-w,u+w,low,head,7.65,primary ? 0.38 : 0.106,primary ? .shellMetal : .pierFrame)
                if primary {
                    block(u-0.106,u+0.106,low,head,7.24,0.39,.steel)
                    block(u-0.034,u+0.034,low,head,8.03,0.026,.canopy)
                }
            }
            // Follow the diagonals through the central crossings and out
            // into both service bays. Offset the two webs in depth.
            for side:Float in [-1,1] {
                let plane = 6.82+side*0.14
                func brace(_ a:Float,_ y0:Float,_ b:Float,_ y1:Float) {
                    let start = p(a*side,plane), end = p(b*side,plane)
                    // Beam height is vertical, so compensate for the slope.
                    let height = 0.64*simd_length(P2(b-a,y1-y0))/abs(b-a)
                    beams.append(Beam(p0:V3(start.x,y0-height/2,start.y),p1:V3(end.x,y1-height/2,end.y),
                                      width:0.265,height:height,mat:.shellMetal))
                }
                let reach:Float = 4.65
                brace(-reach*(level(5)-sill)/(6*pitch),sill,reach,level(11))
                brace(reach,level(11),-reach*5/6,head)
                let knee = side*reach
                block(knee-0.34,knee+0.34,level(11)-0.52,level(11)+0.52,plane-0.15,0.3,.shellMetal)
                // Cylindrical services run behind each wing of the diamond.
                for j in 0..<3 {
                    let v = p(side*(5.32+Float(j)*0.54),6.85)
                    let r:Float = j == 0 ? 0.39 : 0.124
                    let pipe = (0..<12).map { i -> P2 in
                        let angle = Float(i)*Float.pi/6
                        return v+P2(cos(angle),sin(angle))*r
                    }
                    prism(pipe,sill,top,j == 0 ? .shellMetal : .steel,solid:false)
                }
                for row in stride(from:5,through:20,by:3) {
                    let h = level(row)
                    let mid = side*5.79
                    block(mid-0.92,mid+0.92,h+0.25,h+0.35,6.53,0.74,.pierFrame)
                }
            }
            for row in [5,17] {
                let h = level(row)
                block(-0.48,0.48,h-0.37,h+0.4,7.095,0.042,.shellMetal)
                for x:Float in [-0.36,0.36] {
                    for y:Float in [h-0.26,h+0.29] {
                        block(x-0.04,x+0.04,y-0.04,y+0.04,7.137,0.035,.pierFrame)
                    }
                }
            }
            block(-8,8,head-0.055,head+0.035,7.6,0.4,.dark)
            block(-8.07,8.07,head+0.035,top-0.14,7.6,0.47,.shellMetal)
            for j in -3...3 {
                let u = Float(j)*2.55
                block(u-0.017,u+0.017,head+0.035,top-0.14,8.07,0.013,.pierFrame)
            }
            // Three tilted fittings straddle the centre bay on the
            // station approach, just above the eighth rail.
            if normal.y == -1 && sz < 0 && sx < 0 {
                let y = level(8)
                for u:Float in [-1.63,0,1.63] {
                    block(u-0.34,u+0.34,y+0.02,y+0.09,7.78,0.48,.pierFrame)
                    for side:Float in [-1,1] {
                        let a = u+side*0.365
                        block(a-0.026,a+0.026,y+0.03,y+0.29,8.13,0.12,.steel)
                    }
                    func fitting(_ r:Float,_ h:Float,_ width:Float,_ thick:Float,_ mat:Mat) {
                        let a = p(u,r), b = p(u,r+0.35)
                        beams.append(Beam(p0:V3(a.x,y+h,a.y),p1:V3(b.x,y+h+0.13,b.y),
                                          width:width,height:thick,mat:mat))
                    }
                    fitting(7.99,0.10,0.69,0.14,.dark)
                    fitting(7.99,0.092,0.59,0.009,.bayTrim)
                }
            }
            // Small plaques face the station. The larger advertisement on
            // the left pier uses the fictional tenant from Event Plaza.
            if normal.y == -1 && sz < 0 {
                let u = -sx*5.12
                let v = p(u,7.98)
                block(u-1.24,u+1.24,level(2),level(3),7.79,0.17,.pierFrame)
                sign("←  会議棟  Elevator",v.x,level(2)+pitch/2,v.y,yaw:north,width:2.43,height:0.83)
                if sx>0 {
                    let board = p(0,8.08)
                    block(-2.46,2.46,level(3),level(5),7.86,0.2,.shellMetal)
                    sign("Open Mart pier",board.x,level(4),board.y,yaw:north,width:4.87,height:1.82)
                }
            }
            if entry {
                for side:Float in [-1,1] {
                    let u = door+side*1.98
                    block(u-0.08,u+0.08,d,d+3.25,7.48,0.42,.steel)
                }
                block(door-2.05,door+2.05,d+3.25,d+3.42,7.46,0.84,.steel)
                let v = p(door,8.10)
                sign("会議棟  Elevator",v.x,d+3.94,v.y,yaw:east,width:3.95)
            }

        }
    }

    // Plan sheet 17 (6F/7F) and C_8F. Work in local metres with the
    // car opening toward +X. Cars 6 and 7–8 face one another across the tower.
    private func towerBank(_ cx:Float,_ cz:Float,_ upper:[Float],_ top:Float) {
        let foyer = cx > 0
        let stops = foyer ? [Float(0)] + upper : upper
        let numbers = foyer ? (cz < 0 ? [1,2,3] : [4,5]) : (cz < 0 ? [6] : [7,8])
        let normal = foyer ? P2(1,0) : P2(0,cz < 0 ? 1 : -1)
        let tangent = P2(-normal.y,normal.x)
        func point(_ a:Float,_ b:Float) -> P2 { P2(cx,cz)+a*normal+b*tangent }
        func footprint(_ a:Float,_ b:Float,_ c:Float,_ d:Float) -> [P2] {
            [point(a,c),point(b,c),point(b,d),point(a,d)]
        }
        func block(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ c:Float,_ d:Float,_ mat:Mat,solid:Bool=true) {
            prism(footprint(a,b,c,d),low,high,mat,solid:solid)
        }
        let radius:Float = 1.4
        let x:Float = foyer ? 0 : -2.55
        let door = x+radius
        let centers:[Float] = foyer ? (cz < 0 ? [-3,0,3] : [-1.5,1.5]) : (cz < 0 ? [1.6] : [-3,0])
        let openings = centers.map { Door($0+5,1.66,2.45) }
        if !foyer {
            block(-5,5,0,World.deck-0.8,-5,5,.titanium)
            // Enclose the stair/service side while leaving the west corridor open.
            let edge:Float = cz < 0 ? -4.9 : 4.9
            block(door,5,World.deck+3.44,top,edge-0.1,edge+0.1,.wallPanel)
            block(4.85,5,World.deck,top,-5,5,.wallPanel)
        }
        block(-5,x-radius,0,top,-5,5,.titanium)
        block(x-radius,door,0,top,-5,centers[0]-radius,.wallPanel)
        block(x-radius,door,0,top,centers.last!+radius,5,.wallPanel)
        for a in centers.dropFirst() {
            block(x-radius,door,0,top,a-1.6,a-1.4,.steel)
        }
        for (number,cz) in zip(numbers,centers) {
            addElevator(center:point(x,cz),door:point(door,cz),stops:stops,half:radius)
            elevators.last!.bankNumber = number
        }
        for (i,h) in stops.enumerated() {
            let ceiling = i+1 < stops.count ? stops[i+1] : top
            wall(point(door,-5),point(door,5),h,ceiling,.wallPanel,doors:openings,t:0.16)
            if h>0 {
                // Fill only the vestibule in the 10 m core cutout.
                floor(footprint(door,5,-5,5),y:h,.slab,rail:false)
            }
            overlay(footprint(door,5,-5,5),.lobbyFloor,y:h+0.062,t:0.016)
            let soffit = h + (h==0 ? 4.47 : 3.44)
            block(door,5,soffit,soffit+0.12,-5,5,.ceiling,solid:false)
            for cz in centers {
                block(door+0.74,door+1.04,soffit-0.04,soffit,cz-0.97,cz+0.97,.light,solid:false)
            }
            for (number,cz) in zip(numbers,centers) {
                for s:Float in [-1,1] {
                    let edge = cz+s*0.92
                    block(door+0.08,door+0.18,h,h+2.59,edge-0.09,edge+0.09,.steel,solid:false)
                }
                block(door+0.08,door+0.19,h+2.45,h+2.62,cz-1.01,cz+1.01,.steel,solid:false)
                block(door-0.06,door+0.28,h+0.076,h+0.088,cz-0.83,cz+0.83,.rail,solid:false)
                block(door+0.09,door+0.15,h+0.91,h+1.42,cz+1.12,cz+1.34,.dark,solid:false)
                for y:Float in [1.07,1.26] {
                    block(door+0.15,door+0.16,h+y,h+y+0.072,cz+1.19,cz+1.27,.light,solid:false)
                }
                let title = "EV "+String(number)+"   "+Area.floorNames[World.level(forHeight:h)]
                let label = point(door+0.11,cz)
                sign(title,label.x,h+2.96,label.y,yaw:atan2(normal.x,normal.y),width:1.92,height:0.43)
                overlay(footprint(door+0.42,door+0.94,cz-0.79,cz+0.79),.safetyYellow,y:h+0.083,t:0.012)
            }
        }
        block(-5,5,top,top+0.3,-5,5,.titanium)
    }

    private func receptionApproach() {
        let top = World.deck-0.8
        // Align the grade-level entry with the two lift lobbies. The
        // broad opening joins the terminal sidewalk to the foyer carpet.
        overlay(rect(28.2,48,-27.4,27.4),.lobbyFloor,y:0.061,t:0.017)
        area("Reception Entrance","レセプションホール入口",0,rect(18.2,48,-27.4,27.4),.tower)
        wallX(z:-27.4,28.2,48,0,top,.clearPane,doors:[Door(35.5,6.4,3.18)],t:0.12)
        for x:Float in [28.3,30.25,32.23,38.77,40.6,42.45,44.3,46.15,47.94] {
            box(x-0.07,x+0.07,0,top,-27.52,-27.28,.rail)
        }
        box(28.2,48,3.17,3.29,-27.53,-27.27,.rail,solid:false)
        for a:Float in [28.3,38.77] {
            let b:Float = a<30 ? 32.23 : 48
            box(a,b,0,0.23,-27.52,-27.28,.steel,solid:false)
            box(a,b,1.18,1.24,-27.49,-27.31,.steel,solid:false)
        }
        box(31.94,39.06,3.21,4.32,-27.71,-27.17,.dark,solid:false)
        sign("レセプションホール  Reception Hall",35.5,3.77,-27.73,yaw:north,width:6.94,height:0.94)
        sign("中央ターミナル  Central Terminal",35.5,3.77,-27.15,yaw:south,width:6.94,height:0.94)
        for z:Float in [-22.4,22.4] {
            let v:Float = z < 0 ? -1 : 1
            let text = z < 0 ? "EV 1–3   エレベーター" : "EV 4–5   エレベーター"
            box(28.33,28.5,2.98,3.75,z-2.13,z+2.13,.dark,solid:false)
            for dz:Float in [-1.92,1.92] {
                box(28.39,28.45,3.75,top,z+dz-0.03,z+dz+0.03,.steel,solid:false)
            }
            sign(text,28.53,3.36,z,yaw:east,width:4.18,height:0.74)
            box(24.6,28.2,0,top,z+v*5-0.12,z+v*5+0.12,.wallPanel)
            box(24.6,28.2,0,top,z-v*5-0.12,z-v*5+0.12,.wallPanel)
            ribbons.append(Ribbon(line:[P2(26.3,z),P2(35.5,z)],width:0.31,y:0.098,thickness:0,mat:.safetyYellow))
        }
        // Circular column between the entrance and the open foyer.
        columns(xs:[34.02],zs:[-14.16],0,top,size:1.03,round:true,mat:.hallBase)
        columns(xs:[34.02],zs:[-14.16],0,0.29,size:1.08,round:true,mat:.rail)
        box(28.2,48,4.67,top,-27.22,27.4,.ceiling,solid:false)
        for z:Float in [-17.4,-8.7,0,8.7,17.4] {
            box(28.2,48,4.25,4.68,z-0.28,z+0.28,.hallBase,solid:false)
        }
        for x:Float in [32.1,40.75,46.4] {
            for j in -4...4 {
                let z = Float(j)*5.55
                box(x-0.21,x+0.21,4.51,top,z-1.13,z+1.13,.steel,solid:false)
                box(x-0.16,x+0.16,4.47,4.51,z-1.05,z+1.05,.light,solid:false)
            }
        }
        ribbons.append(Ribbon(line:[P2(35.5,-29.9),P2(35.5,22.4)],width:0.31,y:0.097,thickness:0,mat:.safetyYellow))
        ribbons.append(Ribbon(line:[P2(35.5,-29.9),P2(35.5,-38.5),P2(3,-38.5)],width:0.31,y:0.257,thickness:0,mat:.safetyYellow))
        for z:Float in [-22.4,-12,22.4] {
            overlay(rect(35.19,35.81,z-0.31,z+0.31),.safetyYellow,y:0.1,t:0.012)
        }
        ribbons.append(Ribbon(line:[P2(35.5,-12),P2(48,-12)],width:0.31,y:0.099,thickness:0,mat:.safetyYellow))
    }

    // The four roof points sit over the projecting 8F bays. The central
    // plant deck is recessed between the four 10 m lift overruns.
    private func towerCrown() {
        func member(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ m:Mat) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:m))
        }
        box(-31.6,31.6,57.2,57.46,-31.6,31.6,.roof,solid:false)
        box(-27.34,27.34,57.46,58.31,-27.34,27.34,.wallPanel,solid:false)
        box(-26.64,26.64,58.31,59.83,-26.64,26.64,.dark,solid:false)
        box(-26.9,26.9,59.83,60.04,-26.9,26.9,.pierFrame,solid:false)
        // Raised diagonal square and faded circular roof marking.
        let diamond = pts(0,-21,21,0,0,21,-21,0)
        prism(diamond,60.04,60.31,.asphalt,solid:false)
        box(-10.1,10.1,60.31,60.36,-10.1,10.1,.crownGreen,solid:false)
        func ringPoint(_ i:Int)->V3 {
            let a = Float(i)*Float.pi/32
            return V3(7.65*cos(a),60.36,7.65*sin(a))
        }
        for i in 0..<64 { member(ringPoint(i),ringPoint(i+1),0.39,0.025,.ivory) }
        for x:Float in [-1.65,1.65] {
            box(x-0.34,x+0.34,60.36,60.39,-2.55,2.55,.ivory,solid:false)
        }
        box(-1.65,1.65,60.36,60.39,-0.31,0.31,.ivory,solid:false)

        for face in 0..<4 {
            func p(_ a:Float,_ y:Float,_ r:Float)->V3 {
                switch face {
                case 0: return V3(a,y,-r)
                case 1: return V3(r,y,a)
                case 2: return V3(-a,y,r)
                default: return V3(-r,y,-a)
                }
            }
            func part(_ a:Float,_ b:Float,_ y:Float,_ h:Float,_ r:Float,_ t:Float,_ mat:Mat) {
                let l = p(a,y,r), q = p(b,h,t)
                box(min(l.x,q.x),max(l.x,q.x),y,h,min(l.z,q.z),max(l.z,q.z),mat,solid:false)
            }
            // The dark bank behind the projecting bay stands clear of the
            // silver parapet. Thirty grille modules span the two lift cores.
            part(-17.36,17.36,58.35,59.98,27.15,27.43,.wallPanel)
            for i in -15...15 {
                let x = Float(i)*1.08
                part(x-0.026,x+0.026,58.35,59.97,27.43,27.47,.steel)
                part(x-0.048,x+0.048,59.98,61.43,26.54,26.69,.shellMetal)
            }
            part(-16.21,16.21,60.04,60.98,25.83,26.53,.dark)
            for j in 0...3 {
                let y = 60.12+Float(j)*0.259
                part(-16.2,16.2,y,y+0.052,26.53,26.66,.pierFrame)
            }
            part(-16.32,16.32,61.4,61.48,26.5,26.73,.steel)
            // Centre post and two heavier jambs behind the cantilever.
            for x:Float in [-5.3,0,5.3] {
                part(x-0.19,x+0.19,52.63,57.2,39.94,40.24,.shellMetal)
                part(x-0.26,x+0.26,56.87,57.2,39.89,40.36,.steel)
            }
            member(p(0,57.09,40.1),p(0,57.09,46.53),0.36,0.36,.shellMetal)
            member(p(0,60.31,21),p(21,60.31,0),0.17,0.16,.canopy)
            let tip = p(0,57.72,46.72), peak = p(0,59.23,27.41)
            member(peak,tip,0.16,0.11,.shellMetal)
            let soffit = [p(-14.85,57.2,31),p(-5.45,57.2,39.95),p(5.45,57.2,39.95),p(14.85,57.2,31)]
            prism(soffit.map { P2($0.x,$0.z) },57.2,57.42,.ceiling,solid:false)
            for side:Float in [-1,1] {
                let corner = p(19.31*side,57.54,27.41)
                let a = side>0 ? corner : peak, b = side>0 ? peak : corner
                crownSheets.append((tip,b,a))
                // Layered fascia, recessed perimeter beam and soffit seams.
                let lip = V3(0,0.31,0)
                member(tip-lip,corner-lip,0.43,0.33,.shellMetal)
                member(tip-V3(0,0.48,0),corner-V3(0,0.48,0),0.33,0.17,.pierFrame)
                let inset = p(0,-0.65,-0.74)
                member(tip+inset,corner+inset,0.32,0.44,.steel)
                for j in 1...8 {
                    let r = Float(j)*0.79
                    member(p(0,57.4,46.72-r),p(side*r,57.4,46.72-r),0.06,0.12,.pierFrame)
                }
                for j in 1...8 {
                    let t = Float(j)/9
                    let seam = (corner-peak)*t
                    member(peak+seam,tip+(corner-tip)*t,0.055,0.052,.shellMetal)
                }
                // Panelled outer faces and opaque inner returns on the lift housings.
                let x = 22.4*side
                part(x-5.05,x+5.05,57.47,65.25,27.4,27.55,.wallPanel)
                part(x-5.05,x+5.05,59.9,65.25,17.27,17.41,.wallPanel)
                // Eleven main joints with closer divisions at the returns.
                for i in -5...5 {
                    let v = x+Float(i)*0.85
                    part(v-0.025,v+0.025,57.48,65.24,27.55,27.59,.steel)
                }
                for i in 0...7 {
                    let y = 57.77+Float(i)*0.95
                    part(x-5,x+5,y,y+0.041,27.55,27.6,.steel)
                }
                // The Y-shaped joint widens into vertical flutes above its fork.
                part(x-0.11,x+0.11,58.88,61.47,27.55,27.65,.pierFrame)
                for i in -7...7 {
                    let v = Float(i)*0.36
                    part(x+v-0.044,x+v+0.044,61.46+abs(v)*1.16,65.19,27.6,27.67,.pierFrame)
                }
                for k:Float in [-1,1] {
                    member(p(x,61.42,27.65),p(x+k*3.18,65.16,27.65),0.087,0.105,.pierFrame)
                    let edge = x+k*4.74
                    part(edge-0.048,edge+0.048,57.47,65.25,27.54,27.67,.pierFrame)
                }
                part(x-5.06,x+5.06,65.22,65.36,27.32,27.65,.shellMetal)
                // Splayed glazed returns around the projecting room.
                for j in 0...8 {
                    let t = Float(j)/8
                    let x = side*(5.3+9.4*t), r = 39.7-8.7*t
                    part(x-0.075,x+0.075,52.63,57.24,r+0.11,r+0.27,.pierFrame)
                }
                member(p(side*5.3,55.74,39.91),p(side*14.7,55.74,31.21),0.15,0.1,.steel)
            }
            // Butterfly cover on the terrace diagonal. The two outer edges
            // are higher than the central gutter, visible from the plaza.
            let inner = p(38,53.48,38), outer = p(40,53.48,40)
            member(inner,outer,0.19,0.14,.steel)
            for side:Float in [-1,1] {
                let wing = p(side*2.38,1.75,-side*2.38)
                let back = inner+wing, front = outer+wing
                if side<0 {
                    crownSheets.append((inner,outer,front))
                    crownSheets.append((inner,front,back))
                } else {
                    crownSheets.append((outer,inner,back))
                    crownSheets.append((outer,back,front))
                }
                member(back,front,0.16,0.17,.shellMetal)
                member(back-V3(0,2.59,0),front-V3(0,2.59,0),0.1,2.56,.pierPane)
                for end in [inner,outer] {
                    member(end,end+wing,0.17,0.16,.shellMetal)
                    member(end-V3(0,0.15,0),end+wing-V3(0,0.15,0),0.14,0.15,.pierFrame)
                    let q = end+wing*0.94
                    box(q.x-0.07,q.x+0.07,52.63,q.y,q.z-0.07,q.z+0.07,.steel,solid:false)
                }
            }
            // The side strips in the aerial are narrow, regularly spaced banks.
            if face == 1 || face == 3 {
                for k in -3...3 {
                    let v = Float(k)*3.4
                    let inner:Float = abs(k)<2 ? 21.2 : 18.2
                    part(v-1.47,v+1.47,60.04,60.2,inner,26.25,.steel)
                    part(v-1.33,v+1.33,60.2,60.25,inner+0.15,26.1,.pierFrame)
                    for j in -2...2 {
                        let a = v+Float(j)*0.52
                        part(a-0.04,a+0.04,60.25,60.31,inner+0.15,26.1,.shellMetal)
                    }
                }
            }
            for j in -4...4 {
                let a = Float(j)*1.06
                part(a-0.045,a+0.045,52.63,57.2,39.82,39.97,.pierFrame)
            }
            part(-5.3,5.3,55.74,55.84,39.82,39.99,.steel)
            part(-17.39,17.39,58.25,58.36,26.65,27.42,.steel)
            for j in -10...10 {
                let a = Float(j)*1.64
                member(p(a,58.32,27.22),p(a+0.54,59.83,26.7),0.1,0.11,.steel)
                member(p(a,58.32,27.22),p(a-0.54,59.83,26.7),0.1,0.11,.steel)
            }
            // Open wells screened by low upstands on top of the lift cores.
            part(17.55,27.25,65.25,65.29,17.55,27.25,.pierFrame)
            for a:Float in [17.5,27.3] {
                part(a-0.1,a+0.1,65.25,65.67,17.4,27.4,.wallPanel)
                part(17.4,27.4,65.25,65.67,a-0.1,a+0.1,.wallPanel)
            }
            for a:Float in [19.9,24.9] {
                for r:Float in [19.7,22.4,25.1] {
                    part(a-1.33,a+1.33,65.29,65.72,r-1,r+1,.shellMetal)
                    part(a-1.14,a+1.14,65.72,65.76,r-0.81,r+0.81,.louvre)
                }
            }
        }
    }

    private func buildTower() {
        towerSoffit()
        let d = World.deck
        let f6: Float = 35.15, f7: Float = 43.55, f8: Float = 52.6, roof: Float = 57.2
        let levels = [d, f6, f7, f8]
        let shaftTop: Float = 64.95
        var shafts: [[Float]] = []
        for sx in [Float(-1), 1] {
            for sz in [Float(-1), 1] {
                let cx = 22.4 * sx, cz = 22.4 * sz
                shafts.append([cx - 5, cx + 5, cz - 5, cz + 5])
                towerBank(cx,cz,levels,shaftTop)
                let px = 23.5 * sx, pz = 23.5 * sz
                let base: Float = 27.3
                func half(_ y: Float) -> Float { min(7.7 + (y - base) * 0.6245, 23.5) }
                towerPier(sx,sz)
                frusta.append(Frustum(cx: px, cz: pz, y0: base, half0: 7.7, y1: f6 - 0.8, half1: half(f6 - 0.8), mat: .towerSkin))
                frusta.append(Frustum(cx: px, cz: pz, y0: f6 - 0.8, half0: half(f6 - 0.8), y1: f8, half1: 23.5, mat: .towerSkin,
                                      outerOnly: true))
            }
        }
        // Projecting metal drip edges around the four sloping faces.
        for side: Float in [-1,1] {
            let v = side*47
            // Two short fascia panels per full sheet across each eave.
            // The recessed backing remains visible through the open joints.
            for xFace in [false,true] {
                func cap(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ offset:Float,_ depth:Float,_ mat:Mat) {
                    let c = v+side*offset
                    if xFace { box(c-depth/2,c+depth/2,low,high,a,b,mat,solid:false) }
                    else { box(a,b,low,high,c-depth/2,c+depth/2,mat,solid:false) }
                }
                cap(-47.18,47.18,52.32,52.68,-0.04,0.4,.pierFrame)
                for i in 0..<40 {
                    let a = Float(i-20)*2.35
                    cap(a+0.018,a+2.332,52.36,52.65,0.212,0.108,.shellMetal)
                }
                cap(-47.28,47.28,52.65,52.71,0.02,0.54,.steel)
                cap(-47.23,47.23,52.29,52.35,0.022,0.46,.rail)
            }
            for direction: Float in [-1,1] {
                let a = direction*15.8
                for xFace in [false,true] {
                    func rim(_ t:Float,_ y:Float,_ d:Float) -> V3 {
                        xFace ? V3(d,y,t) : V3(t,y,d)
                    }
                    beams.append(Beam(p0:rim(a,27.3,31.28*side),p1:rim(0,50.61,45.85*side),width:0.14,height:0.13,mat:.dark))
                }
            }
        }
        towerCrown()
        for i in 0..<4 {
            conferenceBay(i)
            func band(_ w: Float, _ h: Float, _ low: Float, _ high: Float, _ depth: Float, _ mat: Mat) {
                let side: Float = i < 2 ? -1 : 1
                let a = depth * side - h / 2, b = a + h
                if i % 2 == 0 { box(-w, w, low, high, a, b, mat, solid: false) }
                else { box(a, b, low, high, -w, w, mat, solid: false) }
            }
            band(11.9, 6.9, 33.65, 34.38, 31.2, .titanium)
            band(11.7, 0.25, 33.58, 35.17, 34.55, .steel)
            band(11.7, 0.32, 33.45, 33.59, 34.55, .dark)
            band(11.7, 0.32, 35.17, 35.29, 34.55, .rail)
            // A second skin in front of the recessed conference windows.
            // The wide V is visible through the grid of external mullions.
            let bayDepth:Float = 34.08
            band(8.68,0.1,35.16,40.12,bayDepth,.towerBay)
            // Closely spaced outer bars in front of the two side returns.
            // The waterfront photo shows fourteen divisions between jambs.
            let pitch:Float = i == 0 ? 1.68 : 1.51
            let limit = i == 0 ? 5 : 7
            for k in -limit...limit {
                let t = Float(k)*pitch
                let depth:Float = abs(t) > 8.68 ? 34.84 : bayDepth+0.095
                let v = i < 2 ? -depth : depth
                let x = i.isMultiple(of:2) ? t : v, z = i.isMultiple(of:2) ? v : t
                box(x-0.048,x+0.048,35.16,40.12,z-0.048,z+0.048,.pierFrame,solid:false)
            }
            for h:Float in [35.32,36.86,38.4,39.97] {
                band(8.68,0.14,h,h+0.085,bayDepth+0.1,.pierFrame)
            }
            for side: Float in [-1,1] {
                func point(_ u: Float, _ y: Float, _ depth: Float) -> V3 {
                    let v = i < 2 ? -depth : depth
                    return i.isMultiple(of:2) ? V3(u*side,y,v) : V3(v,y,u*side)
                }
                beams.append(Beam(p0:point(0.12,35.32,33.56),p1:point(4.54,39.54,33.56),width:0.46,height:i == 0 ? 0.89 : 0.74,mat:i == 0 ? .towerBrace : .truss))
            }
            band(11.3, 0.16, 35.15, 40.12, 29, i == 3 ? .darkGlass : .clearPane)
            band(10.6, 0.25, 38.75, 38.9, 29.28, .rail)
            band(8.3, 1.1, 39.78, 40.15, 30.1, .steel)
            band(5.5, 0.18, 43.55, 52.5, 37.8, .darkGlass)
            for k in 0...5 {
                let y = 43.54 + Float(k)*1.4
                band(max(0.7,5.4-Float(k)*0.88),0.19,y,y+0.09,38,.steel)
            }
            for k in -5...5 {
                let u = Float(k) * 1.85
                let v: Float = i < 2 ? -29.2 : 29.2
                let x = i % 2 == 0 ? u : v, z = i % 2 == 0 ? v : u
                box(x - 0.05, x + 0.05, 35.15, 40.15, z - 0.05, z + 0.05, .rail, solid: false)
            }
        }
        slab(-47, 47, -47, 47, holes: [[-31, 31, -31, 31]], y: f8, top: .paving, mat: .titanium, rail: false)
        let arrival: Float = -20.9
        func turn(_ p: P2, _ i: Int) -> P2 { i == 0 ? p : turn(P2(-p.y, p.x), i - 1) }
        func ring(_ y0: Float, _ y1: Float, _ outline: [P2], sides: [Int] = [0, 1, 2, 3], plain: Float? = nil) {
            for i in 0..<4 {
                var line = outline
                if !sides.contains(i), let plain { line = [P2(-plain, plain), P2(plain, plain)] }
                for j in 0..<line.count - 1 {
                    let a = turn(line[j], i), b = turn(line[j + 1], i)
                    var doors: [Door] = []
                    if y0 == f6, abs(a.x - 34.5) < 0.1, abs(b.x - 34.5) < 0.1, min(a.y, b.y) < arrival, max(a.y, b.y) > arrival {
                        doors = [Door(abs(arrival - a.y), 3.2, 3)]
                    }
                    let meetingWindow = y0 == f8 && ((i == 2 && abs(a.x)<=14.71 && abs(b.x)<=14.71) ||
                        (i == 0 && a.x < 5.3 && b.x > -14.7) ||
                        (i == 1 && abs(a.x + 39.7) < 0.01 && abs(b.x + 39.7) < 0.01))
                    let sixthWindow = y0 == f6 && ((abs(a.y) == 27.9 && a.y == b.y) || (a.x == -27.9 && b.x == a.x))
                    wall(a, b, y0, y1, meetingWindow || sixthWindow ? .clearPane : .glass, doors: doors)
                }
            }
        }
        ring(f6, f6 + 5, [P2(-34.5, 34.5), P2(-8.7, 34.5), P2(-8.7, 27.9), P2(8.7, 27.9), P2(8.7, 34.5), P2(34.5, 34.5)])
        ring(f7, f8, [P2(-40.6, 40.6), P2(-2.7, 40.6), P2(-2.7, 37.5), P2(2.7, 37.5), P2(2.7, 40.6), P2(40.6, 40.6)])
        ring(f8, roof, [P2(-31, 31), P2(-14.7, 31)])
        ring(f8, roof, [P2(-14.7, 31), P2(-5.3, 39.7), P2(5.3, 39.7), P2(14.7, 31), P2(31, 31)])
        for i in 0..<4 {
            let bay = [P2(-14.7, 31), P2(14.7, 31), P2(5.3, 39.7), P2(-5.3, 39.7)].map { turn($0, i) }
            floor(bay, y: f8, .slab, rail: false)
            overlay(bay, .carpet, y: f8)
        }

        let hall = pts(-18.3, -10, -10.3, -18, 10.5, -18, 18.5, -10, 18.5, 10, 10.5, 18, -10.3, 18, -18.3, 10)
        func notches(_ w: Float, _ a: Float, _ b: Float) -> [[Float]] { [[-w, w, a, b], [-w, w, -b, -a], [a, b, -w, w], [-b, -a, -w, w]] }
        slab(-34.5, 34.5, -34.5, 34.5, holes: shafts + notches(8.7, 27.9, 34.5), y: f6, top: .carpet)
        slab(-34.5, 34.5, -34.5, 34.5, holes: shafts + [[23.8, 26.8, -12, 4]] + notches(8.7, 27.9, 34.5), y: f6 + 5, top: .slab)
        slab(-40.6, 40.6, -40.6, 40.6, holes: shafts + [[23.8, 26.8, -12, 10.5]] + notches(2.7, 37.5, 40.6), y: f7, top: .carpet)
        slab(-31, 31, -31, 31, holes: shafts + [[-18.3, 18.5, -18, 18]], y: f8, top: .carpet)
        for corner in [pts(-18.3, -18, -10.3, -18, -18.3, -10), pts(18.5, -18, 10.5, -18, 18.5, -10),
                       pts(18.5, 18, 10.5, 18, 18.5, 10), pts(-18.3, 18, -10.3, 18, -18.3, 10)] {
            floor(corner, y: f8, .slab, rail: false)
            overlay(corner, .carpet, y: f8)
        }
        escalator(from: P2(25.3, -12), to: P2(25.3, 10.5), y0: f6, y1: f7, openFrame: true)
        wallZ(x: 23.8, -12, 10.5, f7, f7 + 1.1, .glass, t: 0.08)
        wallZ(x: 26.8, -12, 10.5, f7, f7 + 1.1, .glass, t: 0.08)
        wallX(z: -12, 23.8, 26.8, f7, f7 + 1.1, .glass, t: 0.08)

        let c6 = f6 + 4.6, c7 = f8 - 0.8
        func lights(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ y: Float) {
            for x in stride(from: x0 + 3, through: x1 - 3, by: 6.5) {
                let limit: Float = y == c6 && abs(x) < 9.2 ? 27.3 : 100
                box(x - 0.4, x + 0.4, y - 0.06, y - 0.02, max(z0 + 1.5, -limit), min(z1 - 1.5, limit), .light, solid: false)
            }
        }
        func door(_ c: Float, _ w: Float = 1.8) -> Door { Door(c, w, 2.6) }

        lights(-32, 32, -32, 32, c6)
        towerMeetingRooms(f6, level: 6)
        sign("7F  国際会議場  International Conference Room  ↑", 25.3, f6 + 3.47, -11.2, yaw: north, width: 3.27, height: 0.34)
        sign("2F  エントランスホール  Entrance Hall  ↓", 31.6, f6 + 3.5, arrival, yaw: west, width: 5)

        for (i, a) in hall.enumerated() {
            let b = hall[(i + 1) % hall.count]
            let doors: [Door] = i == 3 ? [door(10, 3.8)]
                : i == 2 || i == 4 ? [door(5.65, 4.6)]
                : i == 1 ? [door(7.1, 2.4)] : i == 5 ? [door(13.7, 2.4)] : []
            wall(a, b, f7, roof, .wallPanel, doors: doors)
            let d = simd_normalize(b - a), n = P2(-d.y, d.x)
            wall(a + n * 0.29, b + n * 0.29, f7, f7 + 10, .auditoriumWall, doors: doors, t: 0.06)
            for opening in doors {
                let p = a + d * opening.center + n * 0.37
                let jamb = d * (opening.width / 2)
                wall(p - jamb, p + jamb, f7 + 2.6, f7 + 2.72, .dark, t: 0.12)
                for q in [p - jamb, p + jamb] {
                    box(q.x - 0.055, q.x + 0.055, f7, f7 + 2.61, q.y - 0.055, q.y + 0.055, .dark)
                }
                wall(p - d * 0.27, p + d * 0.27, f7 + 2.9, f7 + 3.15, .light, t: 0.09)
            }
        }
        conferenceInterior(hall, f7)
        for (x0, x1, z0, z1) in [(Float(-37), Float(37), Float(-37), Float(-18)), (-37, 37, 18, 37), (18.5, 37, -18, 18),
                                 (-37, -28, -18, 18)] {
            lights(x0, x1, z0, z1, c7)
        }
        for (x0, x1, z0, z1) in [(Float(-32), Float(32), Float(-32), Float(-18)), (-32, 32, 18, 32), (18.5, 32, -18, 18),
                                 (-32, -18.3, -18, 18)] {
            lights(x0, x1, z0, z1, roof)
        }
        towerMeetingRooms(f7, level: 7)
        conferenceFoyers(f7)
        towerServices(f7, level:7)
        sign("国際会議場  International Conference Room", 18.9, f7 + 4, 0, yaw: east, width: 9)
        sign("講演者控室 7-1 – 7-12  Speakers' Rooms", -28.3, f7 + 3.4, 0, yaw: east, width: 7)
        sign("6F  会議室 601–610  ↓", 25.3, f7 + 3.4, 3.6, yaw: south, width: 4)

        towerMeetingRooms(f8, level: 8)
        skyDining(f8)
        towerServices(f8, level:8)
        eighthFloorPassages(f8)

        sign("会議棟  Conference Tower", 22.4, d + 5.5, -27.2, yaw: north, width: 8)
        sign("東展示棟・エントランスホール  East Halls / Entrance Hall  →", -22.4, d + 5.5, 17.6, yaw: north, width: 9)
        sign("西・南展示棟  West / South Halls  ↑", 22.4, d + 5.5, 17.6, yaw: north, width: 9)

        area("International Conference Room", "国際会議場", 4, hall, .tower)
        area("Conference Tower 6F", "会議棟", 3, rect(-32, 32, -32, 32), .tower)
        area("Conference Tower 7F", "会議棟", 4, rect(-37, 37, -37, 37), .tower)
        area("Conference Tower 8F", "会議棟", 5, rect(-32, 32, -32, 32), .tower)
    }

    private func rooms(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ data: [Float], y: Float = 0,
                       height: Float = 4.4, top: Float, mat: Mat = .wallPanel, open: [[Float]] = [],
                       shaft: [Float]? = nil, bare: Bool = false) {
        let r = rect(x0, x1, z0, z1)
        if top > y + height {
            if let h = shaft {
                for piece in [rect(x0, h[0], z0, z1), rect(h[1], x1, z0, z1), rect(h[0], h[1], z0, h[2]), rect(h[0], h[1], h[3], z1)] {
                    prism(piece, y + height, top, mat)
                }
            } else {
                prism(r, y + height, top, mat)
            }
        }
        if y > 0 && !bare { floor(r, y: y, .slab, rail: false) }
        if !bare { overlay(r, .lobbyFloor, y: y + 0.03, t: 0.03) }
        if !bare, top > y + height { overlay(r, .ceiling, y: y + height - 0.05, t: 0.04) }
        for i in stride(from: 0, to: data.count - 3, by: 4) {
            var quads = [[max(data[i], x0 - 0.6), min(data[i + 1], x1 + 0.6), max(data[i + 2], z0 - 0.6), min(data[i + 3], z1 + 0.6)]]
            for o in open {
                quads = quads.flatMap { q -> [[Float]] in
                    guard q[0] < o[1], q[1] > o[0], q[2] < o[3], q[3] > o[2] else { return [q] }
                    return [[q[0], min(q[1], o[0]), q[2], q[3]], [max(q[0], o[1]), q[1], q[2], q[3]],
                            [max(q[0], o[0]), min(q[1], o[1]), q[2], min(q[3], o[2])],
                            [max(q[0], o[0]), min(q[1], o[1]), max(q[2], o[3]), q[3]]]
                }
            }
            for q in quads {
                var (a, b, c, e) = (q[0], q[1], q[2], q[3])
                guard b > a, e > c else { continue }
                if b - a < 0.14 { (a, b) = ((a + b) / 2 - 0.07, (a + b) / 2 + 0.07) }
                if e - c < 0.14 { (c, e) = ((c + e) / 2 - 0.07, (c + e) / 2 + 0.07) }
                box(a, b, y, y + height, c, e, .wallPanel)
            }
        }
    }

    private func fireStair(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, top: Float, doorHigh: Bool,
                           base: Float = 0, flights: Int = 10) {
        let rise = (top-base) / Float(flights)
        let lane: Float = min(1.2,(x1-x0)/2-0.04)
        let near = doorHigh ? z1 : z0, far = doorHigh ? z0 : z1
        let s: Float = doorHigh ? -1 : 1
        let a = near + s, b = far - s
        for i in 0..<flights {
            let up = i % 2 == 0
            let x = up ? x0 + lane/2 + 0.02 : x1 - lane/2 - 0.02
            let y = base + Float(i) * rise
            stairs(from: P2(x, up ? a : b), to: P2(x, up ? b : a), width: lane, y0: y, y1: y + rise, hollow: true)
            let end = up ? far : near
            let z = [end, end + (up ? -s : s)].sorted()
            if i == flights - 1 {
                floor(rect(x0, x1, z[0], z[1]), y: top, .slab, thickness: 0.2, rail: false)
            } else {
                box(x0, x1, y + rise - 0.2, y + rise, z[0], z[1], .slab)
            }
        }
        for (y0, y1) in [(base, base > 0 ? top : base + 4.4), (top, top + 3)] {
            wallX(z: near, x0, x1, y0, y1, .wallPanel, doors: [Door((x0 + x1) / 2, 1.5, 2.2)], t: 0.16)
            wallX(z: far, x0, x1, y0, y1, .wallPanel, t: 0.16)
            wallZ(x: x0, min(z0, z1), max(z0, z1), y0, y1, .wallPanel, t: 0.16)
            wallZ(x: x1, min(z0, z1), max(z0, z1), y0, y1, .wallPanel, t: 0.16)
        }
        box(x0 - 0.2, x1 + 0.2, top + 3, top + 3.2, z0 - 0.2, z1 + 0.2, .roof, solid: false)
        guard base == 0 else { return }
        sign("非常階段  Stairs", (x0 + x1) / 2, base + 2.6, near + (doorHigh ? 0.2 : -0.2), yaw: doorHigh ? south : north, width: 1.6)
        sign("非常階段  Stairs", (x0 + x1) / 2, top + 2.6, near + (doorHigh ? 0.2 : -0.2), yaw: doorHigh ? south : north, width: 1.6)
    }

    private func slab(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, holes: [[Float]], y: Float, top: Mat? = nil,
                      mat: Mat = .slab, rail: Bool = false) {
        func cuts(_ a: Float, _ b: Float, _ i: Int) -> [Float] {
            var out: [Float] = []
            for v in ([a, b] + holes.flatMap { [$0[i], $0[i + 1]] }).sorted() where v >= a && v <= b {
                if out.last.map({ v - $0 > 0.01 }) ?? true { out.append(v) }
            }
            return out
        }
        let xs = cuts(x0, x1, 0), zs = cuts(z0, z1, 2)
        for i in 0..<zs.count - 1 {
            var start: Float?
            for j in 0..<xs.count - 1 {
                let cx = (xs[j] + xs[j + 1]) / 2, cz = (zs[i] + zs[i + 1]) / 2
                let open = holes.contains { cx > $0[0] && cx < $0[1] && cz > $0[2] && cz < $0[3] }
                if !open && start == nil { start = xs[j] }
                if let s = start, open || j == xs.count - 2 {
                    let piece = rect(s, open ? xs[j] : xs[j + 1], zs[i], zs[i + 1])
                    floor(piece, y: y, mat, rail: rail)
                    if let top { overlay(piece, top, y: y) }
                    start = nil
                }
            }
        }
    }

    // Media guide p. 20. The seating row runs beside the recessed roof band
    // on the plaza side of Reception Hall, ending beside the LED display.
    private func receptionFrontage() {
        let d = World.deck
        floor(rect(49,50,-71,-26.5),y:d,.plazaField)
        box(50,58,11.5,13.65,-71,-26.5,.louvre)
        box(49.36,58,13.65,14,-71,-26.5,.wallPanel,solid:false)
        box(49.32,50,13.54,13.65,-71,-26.5,.rail,solid:false)
        box(49.54,50,11.38,11.55,-71,-26.5,.steel,solid:false)
        box(49.83,50,d,d+0.35,-71,-26.5,.concrete)
        for i in 0..<10 {
            let z = -71+Float(i)*4.45
            box(49.72,50,11.52,13.62,z,z+0.12,.steel,solid:false)
            for sign: Float in [-1,1] {
                let a = V3(49.88,12.53-sign,z+0.09)
                let b = V3(49.88,12.53+sign,z+4.42)
                beams.append(Beam(p0:a,p1:b,width:0.14,height:0.15,mat:.steel))
            }
        }
        for i in 0..<7 {
            let z = -69+Float(i)*4.45
            let x: Float = 47.6
            // Slats wrap the raised tree well. Two steel feet support the seat.
            box(x-0.48,x+0.48,d,d+1.02,z-0.93,z+0.93,.dark)
            box(x-0.39,x+0.39,d+1.02,d+1.05,z-0.84,z+0.84,.wood,solid:false)
            for j in 0..<18 {
                let a = z-0.93+Float(j)*0.104
                box(x-0.52,x-0.48,d+0.41,d+1.07,a,a+0.094,.cedar,solid:false)
                box(x+0.48,x+0.52,d+0.41,d+1.07,a,a+0.094,.cedar,solid:false)
            }
            for side: Float in [-1,1] {
                let end = z+side*0.95
                box(x-0.52,x+0.52,d+0.42,d+1.07,end-0.02,end+0.02,.cedar,solid:false)
                let leg = z+side*0.74
                box(x-1.02,x-0.48,d,d+0.39,leg-0.055,leg+0.055,.dark,solid:false)
            }
            for j in 0..<6 {
                let a = x-1.07+Float(j)*0.092
                box(a,a+0.083,d+0.39,d+0.45,z-1.19,z+1.19,.cedar,solid:false)
            }
            solids.append(Solid(pts:rect(x-1.07,x-0.48,z-1.19,z+1.19),y0:d,y1:d+0.45))
            plazaTrees.append(V3(x,d+1.05,z))
        }
    }

    // Media Guide pp. 20–21. The active LED face measures 7500 by 4000 mm.
    // Use the unlit state seen in the plaza photo. Frame dimensions are photo fits.
    private func plazaDisplay() {
        let d = World.deck, x: Float = 36, z: Float = -41
        func panel(_ a: Float, _ b: Float, _ lo: Float, _ hi: Float, _ front: Float, _ back: Float, _ mat: Mat) {
            box(x+a,x+b,d+lo,d+hi,z+front,z+back,mat,solid:false)
        }
        box(x-5.15,x+5.15,d,d+0.19,z-0.24,z+1.85,.concrete)
        // The open lattice blocks walking across the full support footprint.
        solids.append(Solid(pts:rect(x-5,x+5,z,z+1.64),y0:d+0.19,y1:d+1.92))
        // Each face of the support has six upper and seven lower nodes.
        // Its diagonals turn at the middle chord instead of crossing it.
        func chord(_ a:Float,_ h:Float,_ v:Float,_ b:Float,_ k:Float,_ w:Float) {
            beams.append(Beam(p0:V3(x+a,d+h,z+v),p1:V3(x+b,d+k,z+w),
                              width:0.09,height:0.09,mat:.steel))
        }
        for depth:Float in [0.08,1.54] {
            for y:Float in [0.21,1.01,1.81] {
                panel(-5,5,y-0.055,y+0.055,depth-0.06,depth+0.06,.steel)
            }
            for i in 0...6 {
                let a = -5+Float(i)*10/6
                panel(a-0.075,a+0.075,0.94,1.08,depth-0.08,depth+0.08,.pierFrame)
                if i==6 { continue }
                let mid = a+5/6
                for edge:Float in [a,a+10/6] {
                    for y:Float in [0.21,1.81] { chord(edge,1.01,depth,mid,y,depth) }
                }
                panel(mid-0.09,mid+0.09,1.8,1.94,depth-0.08,depth+0.08,.eastSteel)
                if depth<1 {
                    chord(mid,1.81,0.08,mid,1.81,1.54)
                    chord(mid,0.21,0.08,mid,0.21,1.54)
                    chord(mid,0.21,0.08,mid,1.81,1.54)
                }
            }
        }
        panel(-6,6,1.9,7.9,0,1.7,.eastSteel)
        for i in 0..<7 {
            let a = -6+Float(i)*12/7
            for h: Float in [1.9,6.92] {
                panel(a+0.012,a+12/7-0.012,h,h+0.98,-0.25,0,.wallPanel)
            }
        }
        for side:Float in [-1,1] {
            func trim(_ a:Float,_ b:Float,_ lo:Float,_ hi:Float,_ front:Float,_ back:Float,_ mat:Mat) {
                panel(side*a,side*b,lo,hi,front,back,mat)
            }
            for i in 0..<4 {
                let h = 2.9+Float(i)
                trim(4.86,6,h,h+0.979,-0.25,0,.wallPanel)
                trim(3.78,4.21,h,h+0.979,-0.065,0,.steel)
                trim(4.23,4.86,h,h+0.979,-0.065,0,.steel)
            }
            trim(3.75,3.78,2.9,6.91,-0.125,0,.dark)
            trim(4.4,4.78,6.14,6.9,-0.35,-0.065,.steel)
            trim(4.435,4.745,6.18,6.86,-0.37,-0.35,.dark)
            for j in 0..<12 {
                let h = 6.2+Float(j)*0.054
                trim(4.44,4.74,h,h+0.012,-0.385,-0.37,.pierFrame)
            }
            trim(3.11,3.79,2.29,2.52,-0.27,-0.25,.steel)
            for j in 0..<6 {
                let h = 2.31+Float(j)*0.034
                trim(3.14,3.76,h,h+0.014,-0.28,-0.27,.eastSteel)
            }
            trim(4.73,4.83,7.9,8.18,0.11,0.25,.pierFrame)
            trim(4.66,4.9,8.13,8.25,-0.04,0.31,.steel)
            trim(4.69,4.87,8.14,8.24,-0.065,-0.04,.darkGlass)
        }
        panel(-3.75,3.75,2.9,6.9,-0.08,0,.dark)
        panel(-4.86,4.86,6.9,6.92,-0.26,0,.dark)
        panel(-4.86,4.86,2.88,2.9,-0.26,0,.dark)
        panel(-3.99,-2.87,7.18,7.63,-0.29,-0.25,.eastSteel)
        panel(-3.96,-2.90,7.21,7.6,-0.31,-0.29,.steel)
        panel(-3.88,-2.98,7.27,7.54,-0.32,-0.31,.darkGlass)
        panel(2.92,3.94,7.19,7.62,-0.28,-0.25,.ivory)
        sign("東京ビッグサイト",x,d+7.41,z-0.27,yaw:north,width:5.09)
        sign("Plaza LED",x,d+4.9,z-0.105,yaw:north,width:7.5,height:4)
    }

    // Triangular space frames over the entrance and the open Event Plaza.
    private func plazaTrusses() {
        func tube(_ a: V3, _ b: V3, _ size: Float = 0.17) {
            beams.append(Beam(p0:a,p1:b,width:size,height:size,mat:.steel))
        }
        // The entrance truss sits on the solid strip of roof beside the
        // escalator opening. Its rear chord must clear the -22.65 m curb.
        do {
            let left:Float = 48, right:Float = 94, front:Float = -27.15, base:Float = 14.4
            let count = 7
            let bay = (right-left)/Float(count)
            let peak = base+5.6
            for z in [front,front+4] {
                tube(V3(left,base,z),V3(right,base,z),0.26)
            }
            tube(V3(left,peak,front),V3(right,peak,front),0.22)
            for i in 0...count {
                let x = left+Float(i)*bay
                let top = V3(x,peak,front)
                tube(top,V3(x,base,front+4))
                tube(V3(x,base,front),V3(x,base,front+4))
                box(x-0.08,x+0.08,base,peak,front-0.08,front+0.08,.steel,solid:false)
                if i == count { continue }
                let foot = V3(x+bay/2,base,front)
                tube(top,foot)
                tube(foot,V3(x+bay,peak,front))
                tube(foot,V3(x,base,front+4),0.12)
                tube(foot,V3(x+bay,base,front+4),0.12)
            }
        }
        // Facility guide p. 2, registered to the four tower piers. The
        // central glazed span runs to the waterfront between two flat aisles.
        let d = World.deck, start: Float = -88.5, end: Float = -32.1
        let half: Float = 11.7, eave: Float = 15, ridge: Float = 20.6
        let pitch = (end-start)/6
        for side: Float in [-1,1] {
            let z = side*half
            let outer = side*25
            let mid = side*17.6
            box(start,end,d+4.25,d+4.65,min(z,outer),max(z,outer),.wallPanel,solid:false)
            box(start,end,d+4.65,d+5.64,min(z,z+side*0.25),max(z,z+side*0.25),.steel,solid:false)
            tube(V3(start,eave,z),V3(end,eave,z),0.44)
            tube(V3(start,d+5.5,mid),V3(end,d+5.5,mid),0.32)
            // Open gable ends. Each half is a thin sloped sheet.
            beams.append(Beam(p0:V3((start+end)/2,ridge,0),p1:V3((start+end)/2,eave,z),
                              width:end-start,height:0.09,mat:.clearPane))
            for j in 1...9 {
                let t = Float(j)/9, y = ridge+(eave-ridge)*t
                tube(V3(start,y,z*t),V3(end,y,z*t),0.105)
            }
            for i in 0...6 {
                let x = start+Float(i)*pitch
                columns(xs:[x],zs:[z],d,eave,size:0.84,round:true,mat:.steel)
                let supportTop = eave+(d+4.7-eave)*(abs(mid)-half)/(25-half)
                columns(xs:[x],zs:[mid],d,supportTop,size:0.57,mat:.wallPanel)
                // The inclined lattice follows the first four glazed bays.
                // Its lower nodes land on the eave, clear of the flat roof.
                if side < 0 && i < 4 {
                    let a = V3(x,eave,z), b = V3(x+pitch,eave,z)
                    let c = V3(x+pitch/2,20.45,mid)
                    tube(a,c,0.18)
                    tube(c,b,0.18)
                    tube(c,V3(x+pitch/2,ridge,0),0.16)
                    tube(V3(x,20.45,mid),V3(x+pitch,20.45,mid),0.21)
                    if i==0 || i==3 {
                        let endX = i==0 ? x : x+pitch
                        tube(V3(endX,eave,z),V3(endX,20.45,mid),0.19)
                        tube(V3(endX,20.45,mid),V3(endX,ridge,0),0.18)
                    }
                }
                tube(V3(x,eave,z),V3(x,ridge,0),0.4)
                tube(V3(x,eave-0.5,z),V3(x,ridge-0.5,0),0.16)
                tube(V3(x,eave,z),V3(x,d+4.7,side < 0 ? mid : outer),0.24)
                tube(V3(x,d+4.7,z),V3(x,d+4.7,outer),0.32)
                if i == 6 { continue }
                let foot = V3(x+pitch/2,d+5.55,z)
                tube(V3(x,eave,z),foot,0.32)
                tube(foot,V3(x+pitch,eave,z),0.32)
                for j in 1...3 {
                    let a = x+Float(j)*pitch/4
                    tube(V3(a,eave,z),V3(a,ridge,0),0.14)
                    box(a-0.09,a+0.09,d+3.97,d+4.25,min(z,outer),max(z,outer),.steel,solid:false)
                }
                for j in 0..<2 {
                    let a = x+Float(j)*pitch/2
                    box(a+0.97,a+3.72,d+3.91,d+4.24,min(z,mid)+2.78,min(z,mid)+3.08,.light,solid:false)
                }
            }
        }
        tube(V3(start,ridge,0),V3(end,ridge,0),0.33)
        for i in 0...6 {
            let x = start+Float(i)*pitch
            tube(V3(x,eave-0.52,-half),V3(x,eave-0.52,half),0.06)
            for z: Float in [-4,4] {
                box(x-0.16,x+0.16,eave-0.68,eave-0.41,z-0.16,z+0.16,.dark,solid:false)
            }
        }
    }

    // Conference Tower 2F plan. The three sets of leaves fall halfway
    // between supports. The service spaces occupy the two ends.
    private func eventCafe() {
        let d = World.deck
        let doors:[Float] = [-83.8,-74.4,-65]
        box(-60.3,-50.9,d,d+4.25,17.25,25,.wallPanel)
        box(-88.5,-86.95,d,d+4.25,18.75,25,.wallPanel)
        wallX(z:25,-87,-60.3,d,d+4.25,.wallPanel,t:0.2)
        wallZ(x:-88.4,17.25,18.75,d,d+4.25,.wallPanel,t:0.2)
        wallX(z:17.35,-88.5,-60.3,d,d+3.06,.clearPane,
              doors:doors.map { Door($0,1.86,2.6) },t:0.09)
        overlay(rect(-88.4,-60.3,17.36,24.91),.cafeOak,y:d+0.01,t:0.02)
        box(-88.4,-60.3,d+3.66,d+3.79,17.38,24.9,.darkCeiling,solid:false)
        box(-88.52,-60.28,d+3.03,d+4.22,16.88,17.68,.wood,solid:false)
        for y:Float in [3.05,4.15] {
            box(-88.52,-60.28,d+y,d+y+0.055,16.84,16.9,.stageMaple,solid:false)
        }
        for x in doors {
            sign("PLAZA COFFEE",x,d+3.62,16.85,yaw:north,width:6.2)
            box(x-1.1,x+1.1,d+2.59,d+2.79,17.09,17.43,.dark,solid:false)
            box(x-0.13,x+0.13,d+2.64,d+2.73,17.05,17.1,.steel,solid:false)
            overlay(rect(x-0.99,x+0.99,16.54,18.03),.dark,y:d+0.035,t:0.012)
            for s:Float in [-1,1] {
                for offset:Float in [1,2.24,3.48] {
                    let a = x+s*offset
                    box(a-0.05,a+0.05,d,d+3.06,17.21,17.49,.dark)
                }
                let a = x+s*2.83
                for y:Float in [0.04,2.6] {
                    box(a-1.85,a+1.85,d+y,d+y+0.1,17.22,17.48,.dark,solid:false)
                }
                box(a-1.85,a+1.85,d+1.13,d+1.18,17.26,17.29,.khaki,solid:false)
            }
        }
        // Timber dado with wall washers facing the covered seating.
        box(-86.95,-69.58,d,d+1.07,24.81,24.91,.southTimber,solid:false)
        box(-86.95,-69.58,d+1.07,d+1.14,24.76,24.91,.wood,solid:false)
        box(-86.95,-60.41,d+1.14,d+3.66,24.85,24.91,.cafePlaster,solid:false)
        box(-86.96,-86.91,d,d+3.66,18.75,24.9,.southTimber,solid:false)
        for x:Float in [-85.78,-81.45,-76.75,-72.05] {
            box(x-0.13,x+0.13,d+3.54,d+3.68,24.08,24.34,.fabricLight,solid:false)
        }
        for x:Float in [-68.5,-66.5,-64.5,-62.5] {
            box(x-0.76,x+0.76,d+3.58,d+3.68,22.25,22.4,.fabricLight,solid:false)
        }
        // Espresso bar, glazed pastry case and equipment on the back bar.
        box(-69.42,-61.44,d,d+0.97,22.03,22.85,.slatWood)
        box(-69.51,-61.36,d+0.97,d+1.05,21.96,22.92,.wood)
        box(-69.44,-60.42,d,d+0.94,24.05,24.91,.wood)
        box(-69.44,-60.42,d+0.94,d+1,24.01,24.91,.steel)
        for x:Float in [-68.3,-66.3,-64.3,-62.3] {
            box(x-0.97,x+0.97,d+2.06,d+3.12,24.64,24.88,.wood,solid:false)
            box(x-0.91,x+0.91,d+2.12,d+3.06,24.62,24.65,.dark,solid:false)
            for i in 0..<7 {
                let h = d+2.19+Float(i)*0.093
                box(x-0.77,x+0.12+Float(i%3)*0.18,h,h+0.02,24.6,24.63,.khaki,solid:false)
                box(x+0.57,x+0.78,h,h+0.02,24.6,24.63,.khaki,solid:false)
            }
        }
        for (i,title) in ["COFFEE","ESPRESSO","TEA","FOOD"].enumerated() {
            sign(title,-68.3+Float(i)*2,d+2.93,24.58,yaw:north,width:1.38,height:0.21)
        }
        for x:Float in [-67.6,-66.5,-63.5] {
            box(x-0.42,x+0.42,d+1,d+1.6,24.11,24.68,.steel)
            box(x-0.38,x+0.38,d+1.07,d+1.41,24.08,24.13,.dark)
            for s:Float in [-0.15,0.15] {
                columns(xs:[x+s],zs:[24.26],d+1.6,d+1.84,size:0.2,round:true,mat:.wood)
            }
        }
        box(-66.32,-65.63,d+1.05,d+1.42,22.21,22.6,.dark)
        box(-66.27,-65.68,d+1.12,d+1.37,22.18,22.22,.eastDisplay)
        box(-64.8,-62,d+1.05,d+1.79,22,22.76,.clearPane,solid:false)
        for h:Float in [1.07,1.31,1.55,1.79] {
            box(-64.82,-61.98,d+h,d+h+0.03,21.99,22.77,.rail,solid:false)
            if h<1.7 {
                for i in 0..<9 {
                    let x = -64.61+Float(i)*0.3
                    box(x-0.107,x+0.107,d+h+0.03,d+h+0.16,22.12,22.49,i%2==0 ? .stageMaple : .cedar,solid:false)
                }
            }
        }
        // Estimated seating. Keep the three door axes and cross aisle open.
        func seat(_ x:Float,_ z:Float,_ side:Float) {
            box(x-0.216,x+0.216,d+0.43,d+0.51,z-0.22,z+0.22,.velour)
            let back = x+side*0.2
            box(back-0.03,back+0.03,d+0.5,d+0.91,z-0.22,z+0.22,.wood,solid:false)
            for a:Float in [-0.17,0.17] {
                for b:Float in [-0.17,0.17] {
                    box(x+a-0.024,x+a+0.024,d,d+0.44,z+b-0.024,z+b+0.024,.wood,solid:false)
                }
            }
        }
        for x:Float in [-85.78,-81.45,-76.75,-72.05,-67.35,-62.65] {
            for z:Float in [13.32,15.72,18.75,21.74,24.02] {
                if (x > -69 && z>20) || (x == -76.75 && z<17) { continue }
                box(x-0.39,x+0.39,d+0.7,d+0.77,z-0.61,z+0.61,.cedar)
                box(x-0.28,x+0.28,d+0.04,d+0.08,z-0.4,z+0.4,.dark,solid:false)
                box(x-0.07,x+0.07,d+0.08,d+0.71,z-0.07,z+0.07,.dark,solid:false)
                for s:Float in [-1,1] {
                    for b:Float in [-0.32,0.32] { seat(x+s*0.63,z+b,s) }
                }
                if z>17 {
                    columns(xs:[x],zs:[z],d+2.36,d+3.67,size:0.026,mat:.dark)
                    columns(xs:[x],zs:[z],d+2.21,d+2.38,size:0.39,round:true,mat:.wood)
                    columns(xs:[x],zs:[z],d+2.17,d+2.22,size:0.34,round:true,mat:.southGlow)
                }
            }
        }
        box(-58.5,-53.3,d+0.97,d+1.04,16.68,17.24,.cedar)
        for j in 0..<5 {
            let x = -57.9+Float(j)
            columns(xs:[x],zs:[16.36],d,d+0.68,size:0.11,round:true,mat:.dark)
            columns(xs:[x],zs:[16.36],d+0.68,d+0.76,size:0.42,round:true,mat:.velour)
        }
        area("Plaza Coffee","プラザコーヒー",1,rect(-88.5,-60.3,17.35,25),.tower)
    }

    // Waterfront end of the service range. The two recessed doors face
    // the open plaza. Keep the passage through to the covered aisle clear.
    private func terminalFrontage() {
        let d = World.deck
        box(-95.68,-89.62,0,4.8,-24.55,-17.65,.wallPanel)
        box(-95.7,-89.6,d+4.25,14.45,-24.55,-17.65,.wallPanel)
        box(-95.79,-89.51,14.45,14.58,-24.64,-17.56,.canopy,solid:false)
        box(-95.76,-89.54,0,0.46,-24.59,-17.61,.dark,solid:false)
        for i in 1...10 {
            let y = Float(i)*1.32
            box(-95.73,-95.692,y,y+0.028,-24.56,-17.64,.steel,solid:false)
            box(-95.72,-89.58,y,y+0.028,-24.58,-24.542,.steel,solid:false)
        }
        for i in 0...5 {
            let x = -95.7+1.22*Float(i)
            box(x-0.02,x+0.02,0.45,14.45,-24.58,-24.54,.steel,solid:false)
            let z = -24.55+1.38*Float(i)
            box(-95.735,-95.67,0.45,14.45,z-0.02,z+0.02,.steel,solid:false)
        }
        box(-95.78,-95.72,1.18,2.49,-23.53,-21.45,.rail,solid:false)
        box(-95.8,-95.78,1.26,2.41,-23.45,-21.53,.darkGlass,solid:false)
        box(-89.6,-78.3,d+3.77,d+4.44,-25.68,-24.94,.wallPanel,solid:false)
        for x:Float in [-89.24,-84,-78.66] {
            box(x-0.36,x+0.36,d,d+3.8,-25.66,-24.95,.wallPanel)
            box(x-0.33,x+0.33,d,d+0.25,-25.69,-25.63,.steel,solid:false)
        }
        for x:Float in [-86.62,-81.33] {
            box(x-2.27,x+2.27,d,d+3.77,-25.16,-24.93,.dark)
            box(x-2.16,x+2.16,d+0.03,d+3.49,-25.18,-25.16,.shutter,solid:false)
            for y:Float in [0.18,1.1,2.04,2.98,3.5] {
                box(x-2.16,x+2.16,d+y,d+y+0.044,-25.204,-25.18,.rail,solid:false)
            }
            box(x-1.72,x+1.72,d+3.68,d+3.75,-25.54,-25.26,.light,solid:false)
        }
        // Brushed metal channel, shoes and paired glass clamps below the handrail.
        box(-95.18,-94.98,d-0.65,d-0.06,-75,-24.55,.truss,solid:false)
        box(-95.24,-94.98,d-0.13,d+0.035,-75,-24.55,.canopy,solid:false)
        for i in 0...32 {
            let z = -74.96+Float(i)*1.574
            if abs(z+67.5)<3.1 { continue }
            box(-95.17,-94.86,d-0.54,d+0.25,z-0.04,z+0.04,.steel,solid:false)
            for h:Float in [0.16,0.93] {
                box(-95.015,-94.82,d+h,d+h+0.078,z-0.109,z+0.109,.dark,solid:false)
            }
        }
        for (a,b) in [(Float(-75),Float(-70.5)),(-64.5,-24.55)] {
            box(-95.045,-94.971,d+0.16,d+0.21,a,b,.rail,solid:false)
        }
        // Return fascia and a narrow planted strip around the terrace corner.
        for (a,b) in [(P2(-98.9,-17.5),P2(-98.9,-12.65)),(P2(-98.9,-12.65),P2(-105.9,-12.65)),(P2(-105.9,-12.65),P2(-111.5,13.25))] {
            beams.append(Beam(p0:V3(a.x,d-0.36,a.y),p1:V3(b.x,d-0.36,b.y),width:0.14,height:0.76,mat:.canopy))
            beams.append(Beam(p0:V3(a.x,d-0.795,a.y),p1:V3(b.x,d-0.795,b.y),width:0.18,height:0.11,mat:.steel))
        }
        box(-105.62,-98.4,d,d+0.5,-12.46,-11.48,.southFascia)
        box(-105.55,-98.47,d+0.5,d+0.81,-12.4,-11.54,.clippedHedge,solid:false)
        for i in 0...14 { terracePlants.append(V3(-105.34+Float(i)*0.47,d+0.77,-11.96)) }
        // Lane signs hang from the deck edge above the paired stop lines.
        for (z,title) in [(Float(-46.8),"バス・タクシー  ↑"),(-43.2,"出口  EXIT")] {
            box(-94.69,-94.55,4.05,4.76,z-1.46,z+1.46,.dark,solid:false)
            sign(title,-94.71,4.41,z,yaw:west,width:2.86,height:0.6)
        }
        for x:Float in [-102.84,-96.92] {
            overlay(rect(x-0.17,x+0.17,-44.92,-41.45),.lotStripe,y:0.138,t:0.009)
        }
        for z:Float in [-50.15,-40] {
            box(-103.49,-103.18,0,2.47,z-0.44,z+0.44,.dark)
            box(-103.53,-103.14,0,0.18,z-0.5,z+0.5,.steel,solid:false)
            sign(z < -45 ? "入口" : "出口",-103.51,1.93,z,yaw:west,width:0.85,height:0.46)
            sign(z < -45 ? "IN" : "OUT",-103.51,1.46,z,yaw:west,width:0.85,height:0.38)
        }
    }

    // The flat service roof sits below the glazed eave. The stair head
    // projects above the station end, opposite the larger waterfront core.
    private func eventServiceRange() {
        let d = World.deck, roof = d+4.65
        func member(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ m:Mat) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:m))
        }
        box(-50.95,-47.05,d,14.52,-25,-17.68,.wallPanel)
        box(-51.04,-46.96,14.52,14.68,-25.09,-17.59,.canopy,solid:false)
        for j in 0...6 {
            let y = d+1.274*Float(j)
            box(-50.96,-47.04,y,y+0.03,-25.038,-25,.steel,solid:false)
            box(-47.05,-47.02,y,y+0.03,-25,-17.68,.steel,solid:false)
        }
        for i in 0...3 {
            let x = -50.95+1.3*Float(i)
            box(x-0.016,x+0.016,d,14.52,-25.04,-25,.steel,solid:false)
        }
        // Dark roof membrane, perimeter flashing and grouped pyramidal lights.
        box(-88.48,-51.05,roof,roof+0.045,-24.96,-11.97,.dark,solid:false)
        for z:Float in [-24.93,-12.06] {
            box(-88.5,-50.98,roof,roof+0.23,z-0.07,z+0.07,.steel,solid:false)
        }
        for x:Float in [-55.9,-65.3] {
            for z:Float in [-23.1,-20.1] {
                box(x-0.85,x+0.85,roof,roof+0.29,z-0.85,z+0.85,.steel,solid:false)
                let apex = V3(x,roof+1.02,z)
                let corners = [V3(x-0.8,roof+0.29,z-0.8),V3(x-0.8,roof+0.29,z+0.8),
                               V3(x+0.8,roof+0.29,z+0.8),V3(x+0.8,roof+0.29,z-0.8)]
                for i in corners.indices {
                    eventSkylights.append((corners[i],corners[(i+1)%4],apex))
                    member(corners[i],apex,0.066,0.065,.canopy)
                }
            }
        }
        for x:Float in [-70.6,-72.2,-82.5,-84.1] {
            box(x-0.62,x+0.62,roof,roof+0.22,-21,-19.52,.steel,solid:false)
            box(x-0.5,x+0.5,roof+0.22,roof+1.65,-20.9,-19.62,.wallPanel,solid:false)
            box(x-0.43,x+0.43,roof+0.31,roof+1.54,-20.94,-20.9,.louvre,solid:false)
            box(x-0.53,x+0.53,roof+1.65,roof+1.73,-20.93,-19.59,.canopy,solid:false)
        }
        // Three bays behind the store with a shallow hood over the glazed pair.
        for (i,x) in [Float(-55.05),-62.67,-70.29].enumerated() {
            box(x-3.34,x+3.34,d,d+3.52,-25.23,-25.09,.steel,solid:false)
            box(x-3.17,x+3.17,d+0.08,d+3.28,-25.26,-25.22,i==0 ? .darkGlass : .shellMetal,solid:false)
            if i>0 {
                box(x-3.17,x+3.17,d+0.08,d+3.28,-25.278,-25.26,.stationGlazing,solid:false)
            }
            for side:Float in [-1,1] {
                let edge = x+side*3.33
                box(edge-0.07,edge+0.07,d,d+3.65,-25.41,-25.23,.truss,solid:false)
            }
            for j in 0...6 {
                let a = x-3.15+1.05*Float(j)
                box(a-0.031,a+0.031,d+0.08,d+3.31,-25.32,-25.25,.canopy,solid:false)
            }
            for y:Float in [0.12,2.55,3.28] {
                box(x-3.18,x+3.18,d+y,d+y+0.065,-25.33,-25.24,.canopy,solid:false)
            }
            box(x-3.39,x+3.39,d+3.51,d+3.69,-25.42,-25.09,.truss,solid:false)
        }
        for i in 0...4 {
            let x = -56.95+Float(i)*0.95
            member(V3(x,d+3.28,-25.31),V3(x,d+2.84,-27.18),0.078,0.092,.canopy)
            if i<4 { member(V3(x+0.475,d+3.28,-25.31),V3(x+0.475,d+2.84,-27.18),0.904,0.04,.clearPane) }
        }
        box(-57.02,-53.08,d+2.77,d+2.91,-27.23,-27.11,.canopy,solid:false)
        for x:Float in [-56.95,-53.15] {
            columns(xs:[x],zs:[-27.16],d,d+2.87,size:0.108,mat:.steel)
        }
        for j in 0...3 {
            let y = d+3.94+Float(j)*0.15
            box(-74.3,-51,y,y+0.07,-25.35,-25.03,.truss,solid:false)
        }
        for x:Float in [-74.15,-51.26] {
            columns(xs:[x],zs:[-25.44],d,roof+0.18,size:0.16,round:true,mat:.steel)
            for y:Float in [0.24,1.85,3.59] {
                box(x-0.108,x+0.108,d+y,d+y+0.082,-25.54,-25,.truss,solid:false)
            }
        }
        box(-74.31,-51,d+3.78,d+3.86,-25.46,-25.11,.canopy,solid:false)
        box(-74.31,-51,d+4.53,d+4.61,-25.46,-25,.canopy,solid:false)
        // Two-tier direction board just above the awning, as seen from the station.
        box(-47,-38.5,d+3.72,d+6.13,-25.32,-25,.dark,solid:false)
        sign("Plaza dining",-42.75,d+4.92,-25.34,yaw:north,width:8.38,height:2.32)
        for x:Float in [-46.87,-38.63] {
            box(x-0.108,x+0.108,d,d+6.18,-25.36,-24.97,.steel)
        }
    }

    private func eventPlaza() {
        terminalFrontage()
        eventCourt()
        eventServiceRange()
        let d = World.deck
        // Offset paving bands follow the column rhythm under the glass roof.
        overlay(rect(-88.5,-32.1,-11.7,11.7),.paving,y:d+0.008,t:0.018)
        for i in 0...6 {
            let x = -88.5+Float(i)*9.4
            overlay(rect(x-0.44,x+0.44,-11.7,11.7),.concrete,y:d+0.03,t:0.012)
        }
        for z: Float in [-3.0,3.0] {
            overlay(rect(-88.5,-32.1,z-0.46,z+0.46),.concrete,y:d+0.03,t:0.012)
            for i in 0..<12 {
                let x = -86.15+Float(i)*4.7
                overlay(rect(x-0.46,x+0.46,z-0.46,z+0.46),.dark,y:d+0.045,t:0.01)
            }
        }
        // Waterfront service core and café on the West Hall side.
        box(-88.5,-78.3,d,d+4.25,-25,-17.25,.wallPanel)
        eventCafe()
        for side:Float in [-1,1] {
            let z = side*21.1
            box(-95.7,-89.6,d,d+4.25,z-3.45,z+3.45,.wallPanel)
            box(-95.7,-88.5,d+4.04,d+4.28,z-3.45,z+3.45,.roof,solid:false)
        }
        // Extend the station shelter to the covered aisle.
        box(-46.8,-41.2,d+3.4,d+3.69,-30,-24.85,.canopy,solid:false)
        for x:Float in [-46.5,-41.5] {
            columns(xs:[x],zs:[-25.3],d,d+4.28,size:0.32,mat:.canopy)
        }
        sign("南展示棟  South Halls  →",-44,d+2.9,-25.5,yaw:north,width:4.5)
        box(-46.27,-41.73,d+3.32,d+3.42,-25.52,-25.4,.steel,solid:false)
        // Event Plaza store. The two door positions follow the paired leaves
        // in the plan. Interior fixtures are representative.
        let doors = [Door(-64.8,1.95,2.55),Door(-55.4,1.95,2.55)]
        wallX(z:-17.35,-74.3,-51,d,d+4.25,.clearPane,doors:doors,t:0.1)
        wallX(z:-25,-74.3,-51,d,d+4.25,.wallPanel,t:0.22)
        for x: Float in [-74.3,-51] { wallZ(x:x,-25,-17.35,d,d+4.25,.wallPanel,t:0.22) }
        overlay(rect(-74.3,-51,-25,-17.35),.diningTile,y:d+0.01,t:0.02)
        for i in 0...15 {
            let x = -74.2+Float(i)*1.54
            if abs(x+64.8)<1 || abs(x+55.4)<1 { continue }
            box(x-0.037,x+0.037,d,d+3,-17.47,-17.24,.steel)
        }
        for door in doors {
            for sign:Float in [-1,1] {
                let x = door.center+sign*1.05
                box(x-0.06,x+0.06,d,d+2.62,-17.49,-17.21,.dark)
            }
            box(door.center-1.13,door.center+1.13,d+2.53,d+2.76,-17.52,-17.18,.dark,solid:false)
        }
        box(-74.4,-50.9,d+2.84,d+4.18,-17.57,-16.96,.wallPanel,solid:false)
        sign("OPEN MART",-62.65,d+3.47,-16.93,yaw:south,width:23.32)
        for z: Float in [-23.7,-21.3,-18.9] {
            box(-73.9,-51.4,d+3.89,d+4.23,z-0.16,z+0.16,.light,solid:false)
        }
        for x: Float in [-72.7,-70.5,-68.3,-62.6,-60.4,-58.2,-53.1] {
            box(x-0.42,x+0.42,d,d+1.36,-22.95,-19.34,.wallPanel)
            for i in 0..<4 {
                let h = d+0.22+Float(i)*0.33
                box(x-0.49,x+0.49,h,h+0.06,-23,-19.27,.steel,solid:false)
                for j in 0..<12 {
                    let z = -22.94+Float(j)*0.3
                    let colors:[Mat] = [.cedar,.red,.teal,.khaki,.pink,.wallPanel]
                    box(x-0.45,x+0.45,h+0.06,h+0.26,z,z+0.26,colors[(i+j)%6],solid:false)
                }
            }
        }
        area("Open Mart Event Plaza","オープンマート イベントプラザ店",1,rect(-74.3,-51,-25,-17.35),.tower)
    }

    // 1F facility guide. Registration uses the two pairs of tower shafts.
    // X increases leftwards on the printed plan. Z increases up the page.
    private func centralTerminal() {
        // Align the first supports with the 40.2 m offset from the tower
        // axis measured on the full sheet. Local terminal Z starts 4.5 m south.
        let origin = P2(0,-4.5)
        let start = snapshot()
        let d = World.deck, lip:Float = 0.24
        let footprint = rect(-90,43,-112,-36)
        overlay(footprint,.terminalRoad,y:0.088,t:0.012)
        func line(_ points:[P2],_ width:Float = 0.12,_ y:Float = 0.108,_ mat:Mat = .lotStripe) {
            ribbons.append(Ribbon(line:points,width:width,y:y,thickness:0,mat:mat))
        }
        func arc(_ x:Float,_ z:Float,_ r:Float,_ start:Float,_ end:Float) -> [P2] {
            (0...8).map { i in
                let a = (start+(end-start)*Float(i)/8)*Float.pi/180
                return P2(x+r*cos(a),z+r*sin(a))
            }
        }
        func island(_ outline:[P2]) {
            prism(outline,0.1,lip,.paving)
            line(outline+[outline[0]],0.21,lip+0.006,.concrete)
        }
        func pad(_ x0:Float,_ x1:Float,_ z0:Float,_ z1:Float,_ r:Float) {
            var p = arc(x1-r,z0+r,r,-90,0)
            p += arc(x1-r,z1-r,r,0,90)
            p += arc(x0+r,z1-r,r,90,180)
            p += arc(x0+r,z0+r,r,180,270)
            island(p)
        }
        // Flared central platform and separate rounded islands.
        var neck = arc(14.75,-47.15,10,90,180)
        neck += arc(2.1,-94.5,2.65,0,-90)
        neck += arc(-0.9,-94.5,2.65,-90,-180)
        neck += arc(-13.55,-47.15,10,0,90)
        island(neck)
        pad(-77.8,-42,-96.7,-48.25,2.35)
        pad(-31.1,-14.65,-50.6,-47.6,1.47)
        pad(-31.1,-14.65,-69.5,-61.9,1.7)
        pad(-31.1,-14.65,-83.6,-80.6,1.47)
        pad(15.65,18.65,-97.1,-61.4,1.49)
        pad(15.65,32.2,-50.6,-47.6,1.47)
        pad(29.2,32.2,-100.3,-50.59,1.47)
        pad(-89.8,42.9,-37.14,-25.4,0.9)
        pad(-79,31.8,-111.8,-108.1,1.8)
        for z:Float in [-37.15,-96.7] {
            for j in 0..<12 {
                let a = z-0.81-Float(j)*0.87
                overlay(rect(-47.77,-44.55,a-0.43,a),.lotStripe,y:0.103,t:0.009)
            }
        }
        for z:Float in [-38.3,-46.9,-98,-106.9] {
            line([P2(-84,z),P2(-49,z)])
            line([P2(-43,z),P2(-16,z)])
        }
        for x:Float in [-41,-32.6,-14,-4,5,19,28] {
            line([P2(x,-104),P2(x+3,-104)])
        }
        for x:Float in [-79,-69,-59,-49,-39,-29,-19,-9,1,11,21,31] {
            line([P2(x,-42.7),P2(x+3,-42.7)])
        }
        for x:Float in [-38.7,-7.2,12.1,25.5] {
            for z:Float in [-93,-77,-60] { line([P2(x,z),P2(x,z+4)]) }
        }
        line([P2(0.6,-25.4),P2(0.6,-93)],0.31,0.254,.safetyYellow)
        line([P2(-46.1,-94.8),P2(-46.1,-50)],0.31,0.254,.safetyYellow)
        line([P2(-46.1,-34),P2(3,-34)],0.31,0.255,.safetyYellow)
        for z:Float in [-37.7,-48,-96.9,-107.7] {
            let a:Float = z == -37.7 || z == -96.9 ? z+0.95 : z-0.95
            line([P2(-47.55,a),P2(-44.65,a)],0.49,0.255,.safetyYellow)
        }
        // Columns follow the islands, leaving the transfer lanes open.
        func post(_ x:Float,_ z:Float,_ size:Float = 1.22) {
            columns(xs:[x],zs:[z],0,d-0.8,size:size,round:true,mat:.bridgePier)
            columns(xs:[x],zs:[z],0,0.47,size:size+0.11,round:true,mat:.dark)
            columns(xs:[x],zs:[z],3.77,4.78,size:size+0.23,round:true,mat:.bridgePier)
            for h:Float in [0.7,0.91] {
                columns(xs:[x],zs:[z],h,h+0.07,size:size+0.045,round:true,mat:.safetyYellow)
            }
        }
        for z:Float in [-35.7,-49.15,-63.05,-68.35,-82.1,-95.6,-109.5] {
            for x:Float in [-2.08,3.24] { post(x,z) }
            if z != -68.35 {
                for x:Float in [-43.55,-29.64,-16.1,17.13,30.64] {
                    post(x,z)
                }
            } else {
                for x:Float in [-29.64,-16.1,17.13] { post(x,z) }
            }
        }
        for x:Float in [-43.55,-29.64,-16.1,0.6,17.13,30.64] {
            box(x-0.47,x+0.47,4.36,4.8,-113.5,-34,.bridgePier,solid:false)
        }
        for z:Float in [-35.7,-49.15,-63.05,-68.35,-82.1,-95.6,-109.5] {
            box(-46.5,47.9,4.12,4.69,z-0.44,z+0.44,.bridgePier,solid:false)
        }
        for x:Float in [-70,-56,-45.3,-36.6,-22.8,-9.2,0.6,10.1,23.9,38] {
            for j in 0..<13 {
                let z = -112.2+Float(j)*6.27
                if x < -46.5 && z < -69 { continue }
                if x == -70 && abs(z+origin.y+46.925)<6.1 { continue }
                if abs(x-0.6)<15 && abs(x-0.6)>5 && abs(z+65.7)<14 { continue }
                // Clear the concrete reveals and glazing above the bus lanes.
                if PlazaSkylight.all.contains(where: { light in
                    let local = (P2(x,z)+origin-light.corner)*light.direction
                    return local.x > -0.6 && local.y > -1.3 && local.x+local.y < 7.3
                }) { continue }
                box(x-0.19,x+0.19,4,4.12,z-1.03,z+1.03,.steel,solid:false)
                box(x-0.14,x+0.14,3.95,4.01,z-0.95,z+0.95,.light,solid:false)
            }
        }
        // Stop numbers follow the venue bus map. The timetable panels are
        // schematic so they don't advertise invented departure times.
        let stops:[(Int,Float,Float)] = [(1,-2.64,-85.6),(2,-2.64,-54.9),(3,-42.94,-88.1),
                                         (4,-42.94,-77.4),(5,-59.9,-49.5),(6,-76.62,-56.2),(8,-76.62,-92.7)]
        for (n,x,z) in stops {
            let outward:Float = n==5 ? 0 : (x < -70 || x > -10 ? -1 : 1)
            let face = P2(outward,n==5 ? 1 : 0)
            let normal = P2(face.y,-face.x)
            let c = P2(x,z)
            func part(_ w:Float,_ a:Float,_ b:Float,_ off:Float,_ depth:Float,_ mat:Mat) {
                let p = c+off*face, r = w*normal/2, t = depth*face/2
                prism([p-r-t,p+r-t,p+r+t,p-r+t],a,b,mat)
            }
            part(0.85,lip,0.34,0,0.62,.dark)
            part(0.17,0.34,2.93,0,0.17,.steel)
            part(0.74,0.81,2.02,0,0.19,.dark)
            part(0.91,2.05,2.95,0,0.22,.teal)
            for s:Float in [-1,1] {
                let p = c+face*(s*0.124)
                sign("Bus "+String(n),p.x,2.5,p.y,yaw:atan2(face.x*s,face.y*s),width:0.88,height:0.88)
                part(0.66,0.86,1.98,s*0.1,0.018,.whiteAuto)
                part(0.61,1.81,1.95,s*0.114,0.01,.teal)
                for j in 0..<13 {
                    let h = 0.93+Float(j)*0.064
                    part(j%3==0 ? 0.58 : 0.43,h,h+0.014,s*0.116,0.01,.steel)
                }
            }
            let q = c-face*1.44
            line([q-normal*0.68,q+normal*0.68],0.37,0.256,.safetyYellow)
        }
        for z:Float in [-75.4,-58.8] {
            for x:Float in [-2.32,3.39] {
                box(x-0.27,x+0.27,0.24,0.64,z-1.38,z+1.38,.bridgePier)
                box(x-0.32,x+0.32,0.64,0.73,z-1.48,z+1.48,.wood)
            }
        }
        for z:Float in [-46,-89] {
            for x:Float in [-1.43,2.63] { box(x-0.025,x+0.025,3.53,4.73,z-0.03,z+0.03,.steel,solid:false) }
            sign("中央ターミナル  Bus  1・2  ↑",0.6,3.18,z,yaw:south,width:4.56,height:0.74)
            sign("会議棟  Conference Tower  ↑",0.6,3.18,z-0.045,yaw:north,width:4.56,height:0.74)
        }
        sign("バスのりば  Bus  3・4・5・6・8  ↑",-46.1,3.35,-36.17,yaw:south,width:4.96,height:0.73)
        // The outer deck covers the southern half of the island.
        for x:Float in [-49.25,-63.25,-76.8] {
            for z:Float in [-35.7,-49.15,-63.05] { post(x,z) }
            if x == -63.25 { post(x,-68.35) }
            box(x-0.43,x+0.43,4.32,4.79,-70.5,-34,.bridgePier,solid:false)
        }
        for z:Float in [-35.7,-49.15,-63.05,-68.35] {
            box(-94.8,-46.5,4.12,4.69,z-0.44,z+0.44,.bridgePier,solid:false)
        }
        box(-49.35,-43.25,lip,4.12,-69.3,-62.65,.bridgePier)
        for x:Float in [-47.65,-46.27] {
            box(x,x+1.35,lip,2.6,-62.68,-62.59,.steel,solid:false)
            box(x+0.2,x+1.15,1.4,2.31,-62.59,-62.56,.darkGlass,solid:false)
        }
        // Representative low-floor buses at the airport stand and stand 6.
        func parkedBus(_ cx:Float,_ cz:Float,_ body:Mat,_ stripe:Mat,_ destination:String) {
            terminalBuses.append(P2(cx,cz)+origin)
            func bus(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ l:Float,_ r:Float,_ mat:Mat) {
                box(cx+a,cx+b,low,high,cz+l,cz+r,mat,solid:false)
            }
            solids.append(Solid(pts:rect(cx-1.23,cx+1.23,cz-5.3,cz+5.3),y0:0.1,y1:3.17))
            bus(-1.21,1.21,0.37,1.35,-5.3,5.3,body)
            bus(-1.22,1.22,0.39,0.68,-5.31,5.31,stripe)
            bus(-1.22,1.22,1.09,1.17,-5.31,5.31,stripe)
            bus(-1.205,1.205,1.35,2.91,-5.28,5.28,.darkGlass)
            bus(-1.2,1.2,2.91,3.07,-5.28,5.28,.whiteAuto)
            bus(-0.84,0.84,3.07,3.31,-3.2,0.98,.steel)
            for s:Float in [-1,1] {
                for z:Float in [-5.24,-3.86,-2.42,-0.99,0.45,1.87,3.28,3.98,5.24] {
                    bus(s*1.214-0.024,s*1.214+0.024,1.32,2.93,z-0.052,z+0.052,.dark)
                }
                bus(s*1.21-0.02,s*1.21+0.02,2.39,2.43,-5.25,5.25,.dark)
                bus(s*1.38-0.18,s*1.38+0.18,2.56,2.62,5.02,5.09,.dark)
                bus(s*1.51-0.087,s*1.51+0.087,2.15,2.58,5.01,5.12,.dark)
                bus(s*0.9-0.19,s*0.9+0.19,0.77,0.94,5.29,5.33,.light)
                bus(s*1.03-0.1,s*1.03+0.1,0.76,1.17,-5.33,-5.3,.red)
            }
            for z:Float in [-0.27,4.6] {
                bus(1.213,1.245,0.31,2.73,z-0.6,z+0.6,.dark)
                for a:Float in [-0.54,0.04] {
                    bus(1.245,1.254,0.54,2.61,z+a,z+a+0.5,.darkGlass)
                    bus(1.254,1.26,1.25,1.31,z+a,z+a+0.5,.rail)
                }
            }
            bus(-1.14,1.14,2.44,2.92,5.28,5.32,.dark)
            sign(destination,cx,2.68,cz+5.33,yaw:south,width:2.19,height:0.39)
            sign(destination,cx+1.25,2.66,cz+2.88,yaw:east,width:1.94,height:0.37)
        }
        parkedBus(-5.21,-59.45,.whiteAuto,.teal,"羽田空港  Haneda Airport")
        parkedBus(-79.56,-56.2,.red,.whiteAuto,"シャトル  Shuttle")
        translate(since:start,by:origin)
        area("Central Terminal","中央ターミナル",0,rect(-90,43,-118,-30),.outdoor)
    }

    // Guide 1F, registered to the terminal grid. The office under Event
    // Plaza is a closed envelope. Keep its perimeter passages at grade.
    private func towerArrival() {
        let top = World.deck-0.8
        let office = rect(-89.1,-17.65,-15.75,15.75)
        prism(office,0,top,.wallPanel)
        area("Tokyo Big Sight Office","株式会社東京ビッグサイト",0,office,.tower,label:false)
        // The bowed end projects into the passage between the two cores.
        func bow(_ i:Int) -> P2 {
            let f = Float(i-7)/7
            return P2(-14.67-0.76*f*f,8.91*f)
        }
        var end = [P2(-17.65,-8.91)]
        for i in 0...14 { end.append(bow(i)) }
        end.append(P2(-17.65,8.91))
        prism(end,0,top,.hallBase)
        for i in 0..<14 {
            let a = bow(i), b = bow(i+1)
            wall(a,b,0,0.36,.westLining,t:0.17)
            wall(a,b,0.36,3.59,.glass,t:0.09)
            for h:Float in [0.4,2.77,3.56] {
                wall(a,b,h,h+0.055,.rail,t:0.16)
            }
            box(a.x-0.06,a.x+0.1,0.36,3.62,a.y-0.035,a.y+0.035,.steel,solid:false)
        }
        for side:Float in [-1,1] {
            let z = side*15.75
            func fascia(_ x:Float,_ x1:Float,_ y:Float,_ h:Float,_ offset:Float,_ t:Float,_ mat:Mat) {
                let v = z+side*offset
                box(x,x1,y,y+h,v-t/2,v+t/2,mat,solid:false)
            }
            fascia(-89.1,-17.65,0,0.36,0.03,0.12,.westLining)
            fascia(-89.1,-17.65,3.57,0.21,0.09,0.22,.rail)
            for j in 0..<13 {
                let x = -69.7+Float(j)*3.18
                fascia(x,x+3.06,1,2.44,0.05,0.08,.glass)
                fascia(x+1.5,x+1.56,1,2.44,0.11,0.1,.steel)
                fascia(x,x+3.06,2.91,0.06,0.11,0.1,.steel)
                fascia(x,x+3.06,0.93,0.1,0.11,0.23,.rail)
            }
            // Outer edge of the covered circulation strip and the service doors.
            let v = side*26.8
            wall(P2(-93.7,v),P2(-32.8,v),0,top,.wallPanel,t:0.26)
            wall(P2(-89.1,z),P2(-93.7,side*20.35),0,top,.wallPanel,t:0.26)
            wall(P2(-93.7,side*20.35),P2(-93.7,v),0,top,.wallPanel,t:0.26)
            for x:Float in [-86.1,-85.14] {
                fascia(x,x+0.93,0.1,2.49,0.065,0.1,.steel)
                fascia(x+0.18,x+0.76,1.31,0.97,0.13,0.045,.darkGlass)
            }
            overlay(rect(-93.65,-8.85,min(z,v),max(z,v)),.lobbyFloor,y:0.078,t:0.025)
            for j in 0..<10 {
                let x = -34.4-Float(j)*6.2
                box(x-1.22,x+1.22,4.56,top,side*21.3-0.21,side*21.3+0.21,.steel,solid:false)
                box(x-1.16,x+1.16,4.51,4.57,side*21.3-0.16,side*21.3+0.16,.light,solid:false)
            }
            let shaft = rect(-28.15,-17.65,min(side*18.2,side*28.7),max(side*18.2,side*28.7))
            prism(shaft,0,top,.wallPanel)
            // Narrow through passage between the shaft and the return wall.
            wall(P2(-30.3,side*18.2),P2(-30.3,side*28.7),0,top,.hallBase,t:0.23)
            wall(P2(-32.8,v),P2(-30.3,side*28.7),0,top,.wallPanel,t:0.24)
            for x:Float in [-13.47,-4.08,5.31,14.7] {
                columns(xs:[x],zs:[side*23.5],0,top,size:1.04,round:true,mat:.hallBase)
            }
            for x:Float in [-13.47,-4.08,5.31] {
                columns(xs:[x],zs:[side*9.4],0,top,size:1.04,round:true,mat:.hallBase)
            }
        }
        columns(xs:[-13.47],zs:[0],0,top,size:1.04,round:true,mat:.hallBase)
        // First-floor escalator hall. Align the glazed screen with the
        // opposite partition already captured by the 1F vector walls.
        overlay(rect(-17.65,9.84,-29.9,29.9),.lobbyFloor,y:0.083,t:0.029)
        overlay(rect(-89.8,-17.65,-29.9,-26.96),.paving,y:0.11,t:0.03)
        for i in -7...6 {
            let z = Float(i)*2.82
            wallZ(x:-8.79,z,z+2.82,0,top,.clearPane,t:0.06)
            box(-8.9,-8.68,0,top,z-0.062,z+0.062,.rail,solid:false)
            for h:Float in [0.18,1.32,3.46] {
                box(-8.87,-8.71,h,h+0.08,z,z+2.82,.steel,solid:false)
            }
        }
        for x:Float in [-12.04,-6.64,7.86] {
            for j in -4...4 {
                let z = Float(j)*6.1
                box(x-0.21,x+0.21,4.52,top,z-1.34,z+1.34,.rail,solid:false)
                box(x-0.16,x+0.16,4.49,4.53,z-1.3,z+1.3,.light,solid:false)
            }
        }
        do {
            let z:Float = -19.4
            for x:Float in [-2.09,3.31] {
                box(x-0.04,x+0.04,3.6,top,z-0.05,z+0.05,.steel,solid:false)
            }
            box(-2.49,3.71,2.79,3.71,z-0.08,z+0.08,.dark,solid:false)
            sign("中央ターミナル  Central Terminal  ↑",0.61,3.25,z+0.095,yaw:south,width:6.12,height:0.86)
            sign("会議棟  Conference Tower  2F  ↑",0.61,3.25,z-0.095,yaw:north,width:6.12,height:0.86)
        }
        // Connect the terminal guidance strip to the two lower landings.
        func guide(_ path:[P2]) {
            ribbons.append(Ribbon(line:path,width:0.31,y:0.128,thickness:0,mat:.safetyYellow))
        }
        guide([P2(0.6,-29.9),P2(0.6,-10.1)])
        for x:Float in [-2.52,3.74] {
            guide([P2(0.6,-10.1),P2(x,-10.1),P2(x,-8.83)])
        }
        area("Tower Arrival Hall","会議棟入口",0,rect(-8.8,9.85,-29.9,29.9),.tower)
    }

    // Outdoor guide boards, locations 4–7 and 9. The 40 mm face leans back
    // over a braced 3.65 by 1.45 m base. Coordinates estimated from the plan.
    private func plazaEventBoards() {
        let d = World.deck
        let front = d+0.36, top = front+2.1*cos(Float.pi/6)
        let sites:[(Float,Float,String)] = [
            (11.8,-32.4,"Design Market"),(7.5,-32.4,"Bay Studio"),
            (-5,-32.4,"Travel Fair"),(-9.8,-32.4,"Garden Show"),(-24,-56,"Travel Fair")]
        for (x,z,name) in sites {
            solids.append(Solid(pts:rect(x-1.825,x+1.825,z,z+1.45),y0:d,y1:top))
            func bar(_ a:V3,_ b:V3,_ mat:Mat = .steel) {
                beams.append(Beam(p0:a,p1:b,width:0.046,height:0.045,mat:mat))
            }
            for dz:Float in [0.04,1.12,1.41] {
                for h:Float in [0.035,0.27] {
                    bar(V3(x-1.825,d+h,z+dz),V3(x+1.825,d+h,z+dz))
                }
            }
            for j in -2...2 {
                let u = x+Float(j)*0.85
                for v in [z+0.04,z+1.41] {
                    box(u-0.028,u+0.028,d,d+0.32,v-0.028,v+0.028,.rail,solid:false)
                }
                bar(V3(u,d+0.27,z),V3(u,d+0.27,z+1.45))
                bar(V3(u,front-0.06,z+0.085),V3(u,top,z+1.135),.rail)
                bar(V3(u,d+0.29,z+1.41),V3(u,top,z+1.135))
            }
            for side:Float in [-1,1] {
                bar(V3(x,d+0.28,z+1.4),V3(x+side*1.7,top,z+1.16))
            }
            let a = V3(x-1.8,front,z+0.04), b = V3(x+1.8,top,z+1.09)
            let c = V3(b.x,a.y,a.z), e = V3(a.x,b.y,b.z)
            let inset = V3(0,-0.02,0.03464)
            bridgeFaces.append((a+inset,c+inset,b+inset,e+inset,.ivory))
            for (u,v) in [(a,c),(c,b),(b,e),(e,a)] {
                bridgeFaces.append((u,v,v+inset,u+inset,.steel))
            }
            signs.append(Sign(pitch: -.pi/6,text:name,pos:(a+b)/2,yaw:north,width:3.6,height:2.1))
        }
    }

    // Facility plans 1F/2F. The two slots cut through the far edges
    // of a square rotated 45 degrees. Leave both upper combs open.
    private func terminalWell() {
        let d = World.deck, cx:Float = 0.61, r:Float = 7.5
        floor(rect(cx-r,cx+r,-49,-r),y:d,.plazaField)
        floor(rect(cx-r,cx+r,r,49),y:d,.plazaField)
        for side:Float in [-1,1] {
            func point(_ u:Float,_ z:Float) -> P2 { P2(cx+side*u,z) }
            let apex = point(0,-r), tip = point(r,0), rear = point(0,r)
            let inside = point(2.32,5.18), outside = point(3.94,3.56)
            let pocket = point(3.94,5.18)
            for piece in [[apex,tip,point(r,-r)], [tip,point(r,r),point(3.94,r),outside],
                          [pocket,point(3.94,r),rear,inside]] {
                floor(piece,y:d,.plazaField,rail:false)
            }
            for (a,b) in [(apex,tip),(tip,outside),(outside,pocket),(inside,rear)] {
                glazedGuard(a,b,d)
                beams.append(Beam(p0:V3(a.x,d-0.81,a.y),p1:V3(b.x,d-0.81,b.y),
                                  width:0.078,height:0.82,mat:.steel))
            }
            let foot = point(3.13,-7.25), head = point(3.13,5.18)
            let up = side < 0
            escalator(from:up ? foot : head,to:up ? head : foot,
                      y0:up ? 0.112 : d,y1:up ? d : 0.112,lanes:1)
            for end in [foot,head] {
                let upper = end.y>0
                let z = end.y+(upper ? 1.58 : -1.58)
                overlay(rect(end.x-0.72,end.x+0.72,z-0.26,z+0.26),.safetyYellow,
                        y:upper ? d+0.008 : 0.13,t:0.009)
            }
        }
    }

    // Station-facing directory at the rail above the Central Terminal.
    // Set the plinth clear of the near vertex.
    private func plazaDirectory() {
        let d = World.deck, x:Float = 0.8, z:Float = -8.1
        func panel(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ near:Float,_ far:Float,_ mat:Mat) {
            box(x+a,x+b,d+low,d+high,z+near,z+far,mat,solid:false)
        }
        box(x-1.68,x+1.68,d,d+0.18,z-0.38,z+0.38,.concrete)
        box(x-1.62,x+1.62,d+0.18,d+5.44,z-0.19,z+0.19,.pierFrame)
        panel(-1.66,1.66,5.44,5.5,-0.25,0.25,.steel)
        panel(-1.63,1.63,0.18,0.32,-0.23,0.23,.eastSteel)
        for edge:Float in [-1,1] {
            let u = edge*1.59
            panel(u-0.043,u+0.043,0.32,5.44,-0.235,0.225,.shellMetal)
            panel(u-0.062,u+0.062,0.12,0.38,-0.29,0.29,.eastSteel)
        }
        panel(-1.55,1.55,2.69,2.81,-0.265,0.22,.rail)
        panel(-1.55,1.55,2.81,2.85,-0.25,-0.19,.dark)
        for h:Float in [0.45,2.64,2.92,5.28] {
            panel(-1.54,1.54,h,h+0.045,0.19,0.24,.eastSteel)
        }
        sign("Plaza directions",x,d+4.12,z-0.21,yaw:north,width:3.09,height:2.54)
        sign("Plaza site plan",x,d+1.505,z-0.21,yaw:north,width:3.09,height:2.36)
    }

    private func buildPlaza() {
        plazaDirectory()
        plazaEventBoards()
        plazaDisplay()
        plazaTrusses()
        let d = World.deck
        eventPlaza()

        let mark = snapshot()
        rooms(13, 45, -30, 25, PlanWalls.f1, height: d - 0.8, top: d - 0.8,
              open:[[25.4,45.6,-30.6,-20.3],[25.4,45.6,13.5,25.6],[38,45.6,-20.3,13.5]])
        translate(since: mark, by: P2(-7.4, 3.4))

        area("Event Plaza", "イベントプラザ", 1,
             pts(-95,-75,-46.5,-75,-46.5,-25,-32.1,-25,-32.1,25,-46.5,25,-46.5,27,-95,27), .tower)
        westApproach()
        area("Entrance Plaza", "エントランスプラザ", 1,
             pts(-46.5,-49,49,-49,49,-13,32,-13,32,13,49,13,49,49,-46.5,49,-46.5,25,-32.1,25,-32.1,-25,-46.5,-25), .tower)
        area("West Approach", "西連絡デッキ", 1,
             pts(-5, 49, 49, 49, 49, 21.5, 82, 21.5, 82, 27, 53, 55, 43, 62, -30, 62),
             .tower, label: false)
        centralTerminal()
        towerArrival()
        receptionApproach()
    }

    // 2F wheelchair guide, entrance side of the escalators. Radii and
    // heights estimated from the venue's front view of the information desk.
    private func informationDesk() {
        let d = World.deck
        let cx: Float = 60, cz: Float = -14.65
        func bow(_ radius: Float, _ bottom: Float, _ top: Float, _ mat: Mat, solid: Bool = false) {
            var outline = [P2(cx-radius,cz-0.37),P2(cx+radius,cz-0.37)]
            for i in 0...32 {
                let a = Float(i) * .pi / 32
                outline.append(P2(cx + radius*cos(a), cz + radius*sin(a)))
            }
            prism(outline,d+bottom,d+top,mat,solid:solid)
        }
        bow(1.78,0.07,0.14,.dark)
        bow(1.82,0.14,0.57,.cafePlaster)
        bow(1.84,0.57,0.59,.bridgeMetal)
        bow(1.94,0.59,1.11,.ivory,solid:true)
        bow(1.96,1.11,1.15,.steel)
        bow(1.76,2.23,2.25,.fabricLight)
        bow(1.78,2.25,3.35,.ivory)
        bow(1.79,3.35,3.375,.shellMetal)
        sign("TOKYO BIG SIGHT  •  案内所",cx,d+0.85,cz+1.948,yaw:south,width:0.76,height:0.19)
        box(58.24,61.76,d+1.15,d+2.25,-15,-14.8,.partition,solid:false)
        for x: Float in [58.42,61.58] {
            columns(xs:[x],zs:[-14.15],d+1.15,d+2.26,size:0.07,round:true,mat:.steel)
        }
        for x: Float in [58.32,61.68] {
            box(x-0.075,x+0.075,d+1.15,d+2.25,-14.8,-14.3,.ivory,solid:false)
        }
        box(58.6,60.12,d+1.3,d+2.16,-14.8,-14.7,.dark,solid:false)
        sign("館内案内",59.36,d+1.73,-14.68,yaw:south,width:1.46,height:0.8)
        sign("案内所",cx,d+2.8,cz+1.795,yaw:south,width:0.82,height:1.07)
        // The two end posts sit behind the counter planters.
        func fixture(_ x:Float,_ y:Float,_ z:Float,_ w:Float,_ h:Float,_ depth:Float,_ mat:Mat,solid:Bool=false) {
            box(x-w/2,x+w/2,d+y,d+y+h,z-depth/2,z+depth/2,mat,solid:solid)
        }
        func rod(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:mat))
        }
        for side:Float in [-1,1] {
            let px = cx+side*1.49, pz:Float = -13.79
            fixture(px,1.15,pz,0.28,0.16,0.24,.ivory)
            fixture(px,1.30,pz,0.29,0.025,0.25,.shellMetal)
            fixture(px,1.325,pz,0.25,0.01,0.21,.wood)
            for i in 0..<13 {
                let angle = Float(i)*2.4
                let spread:Float = 0.06+Float(i%4)*0.034
                let delta = V3(cos(angle)*spread,0,sin(angle)*spread)
                let tip = V3(px,d+1.84-spread*1.8,pz)+delta
                rod(V3(px,d+1.33,pz)+delta*0.39,tip,0.009,0.009,.palmShade)
                for j in 0..<3 {
                    let root = tip-V3(0,Float(j)*0.082,0)
                    let reach = delta*(j==1 ? -0.7 : 0.65)
                    let mid = root+reach*0.65+V3(0,0.05,0)
                    let leaf:Mat = (i+j)%3==0 ? .palmShade : .palmSun
                    rod(root,mid,0.039,0.012,leaf)
                    rod(mid,root+reach+V3(0,0.018,0),0.025,0.01,leaf)
                }
            }
        }
        for x:Float in [58.98,59.26,60.74,61.02] {
            let z = cz + sqrt(1.69*1.69 - (cx-x)*(cx-x))
            fixture(x,1.15,z,0.26,0.025,0.17,.steel)
            rod(V3(x-0.11,d+1.175,z),V3(x+0.11,d+1.175,z),0.032,0.19,.ivory)
            fixture(x,1.31,z+0.018,0.218,0.048,0.006,x<cx ? .safetyYellow : .teal)
        }
        // Freestanding leaflet rack and information terminal on the plaza side.
        let rack:Float = 57.13, kiosk:Float = 57.82
        fixture(rack,0.07,-13.65,0.71,0.09,0.52,.steel)
        fixture(rack,0.16,-13.77,0.68,1.44,0.21,.shellMetal,solid:true)
        fixture(rack,1.6,-13.77,0.71,0.19,0.23,.dark)
        sign("館内マップ  Floor Map",rack,d+1.695,-13.648,yaw:south,width:0.68,height:0.145)
        let covers:[Mat] = [.teal,.eastDisplay,.safetyYellow,.red,.crownGreen]
        for row in 0..<7 {
            let y = 0.19+Float(row)*0.2, z = -13.49-Float(row)*0.021
            fixture(rack,y,z-0.062,0.69,0.016,0.25,.steel)
            for slot in 0..<4 {
                let x = rack+Float(slot)*0.163-0.2445
                fixture(x,y+0.016,z,0.152,0.182,0.062,.ivory)
                fixture(x,y+0.048,z+0.033,0.146,0.093,0.006,covers[(row*3+slot)%covers.count])
                fixture(x,y+0.152,z+0.033,0.12,0.014,0.006,.dark)
            }
            fixture(rack,y+0.041,z+0.052,0.7,0.018,0.015,.portalRod)
        }
        fixture(kiosk,0.07,-13.49,0.53,0.055,0.55,.steel)
        fixture(kiosk,0.125,-13.52,0.42,0.91,0.37,.ivory,solid:true)
        fixture(kiosk,0.67,-13.329,0.31,0.25,0.02,.teal)
        fixture(kiosk,1.035,-13.5,0.47,0.063,0.5,.shellMetal)
        fixture(kiosk,1.098,-13.64,0.42,0.75,0.085,.ivory)
        sign("案内所",kiosk,d+1.586,-13.59,yaw:south,width:0.39,height:0.51)
        fixture(kiosk,1.10,-13.416,0.32,0.037,0.215,.dark)
        fixture(kiosk,1.137,-13.416,0.27,0.004,0.168,.teal)
    }

    // Venue media guide, sheet 7, positions 12 and 13. Dimensions are
    // paper sizes. Model the metal reveal separately from the printed area.
    private func concourseCases(origin:P2, yaw:Float, length:Float, isNorth:Bool) {
        let d = World.deck, tangent = P2(cos(yaw),-sin(yaw))
        let inward = P2(sin(yaw),cos(yaw))
        func pt(_ t:Float,_ depth:Float) -> P2 { origin+tangent*t+inward*depth }
        func panel(_ a:Float,_ b:Float,_ y:Float,_ h:Float,_ rear:Float,_ face:Float,_ mat:Mat) {
            prism([pt(a,rear),pt(b,rear),pt(b,face),pt(a,face)],d+y,d+y+h,mat,solid:false)
        }
        // Continuous kick plate and narrow shadow joint under the cap.
        panel(0,length,0.07,0.84,0,0.026,.rail)
        panel(0,length,0.11,0.08,0.026,0.042,.steel)
        panel(0,length,0.91,0.038,0,0.079,.shellMetal)
        let bays = Int((length/1.2).rounded())
        for i in 0..<bays {
            let pitch = length/Float(bays), t = Float(i)*pitch
            panel(t+0.006,t+pitch-0.006,0.19,0.695,0.026,0.061,.concrete)
            panel(t+0.004,t+pitch-0.004,0.948,2.66,0,0.022,.wallPanel)
            panel(t,t+pitch,3.608,0.055,0,0.25,.rail)
            panel(t+0.04,t+pitch-0.04,3.596,0.012,0.08,0.22,.southGlow)
        }
        let widths:[Float] = isNorth
            ? [1.456,0.728,0.728,0.728,0.728,0.728,0.728,0.728,1.456]
            : [1.456,0.728,1.456,0.728,1.456,0.728]
        let pitch:Float = isNorth ? 2.18 : 2.46
        for (i,w) in widths.enumerated() {
            let t = length/2+(Float(i)-Float(widths.count-1)/2)*pitch
            let a = t-w/2, b = t+w/2
            panel(a-0.057,b+0.057,1.288,1.144,0.022,0.072,.dark)
            panel(a-0.049,b+0.049,1.296,1.128,0.072,0.096,.shellMetal)
            panel(a-0.024,b+0.024,1.321,1.078,0.096,0.101,.ivory)
            panel(a-0.015,b+0.015,1.238,0.042,0.023,0.035,.steel)
            let p = pt(t,0.107)
            sign("Concourse poster "+(isNorth ? "N" : "S")+String(i+1),
                 p.x,d+1.86,p.y,yaw:yaw,width:w,height:1.03)
        }
    }

    // South Concourse toward the West Halls. Along this diagonal, x+z is
    // constant. The 2F plan shows three glazed bays overlooking the plaza.
    private func westApproach() {
        let d = World.deck, u = World.upper
        let start: Float = 21.5, end: Float = 62
        func at(_ s:Float,_ z:Float) -> P2 { P2(s-z,z) }
        func band(_ a:Float,_ b:Float,_ z0:Float,_ z1:Float) -> [P2] {
            [at(a,z0),at(b,z0),at(b,z1),at(a,z1)]
        }
        func bar(_ p:P2,_ q:P2,_ y0:Float,_ y1:Float,_ w:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(p.x,y0,p.y),p1:V3(q.x,y1,q.y),width:w,height:h,mat:mat))
        }
        let plan = band(78.5,103.5,start,end)
        let boundary = [at(78.5,start),at(103.5,start),at(103.5,end),at(78.5,end),
                        at(78.5,53.5),at(72.5,47.5),at(78.5,47.5),
                        at(78.5,37.5),at(72.5,31.5),at(78.5,31.5)]
        area("South Concourse · West Halls","南コンコース",1,boundary,.tower)
        overlay(plan,.concourseStone,y:d+0.067,t:0.006)
        // Tilted soffit on the window side and low ceiling along the inner aisle.
        // South Concourse photo img-index-56. Between the six raked
        // beams, the liner rises in two triangles to a high transverse
        // edge. A glazed triangle closes the step to the next low edge.
        let first:Float = 31.75, pitch:Float = 6, span:Float = 7.75
        let low:Float = 9.46, high:Float = 12.66
        func v(_ p:P2,_ y:Float) -> V3 { V3(p.x,y,p.y) }
        // The irregular end bays die into the existing horizontal limits.
        let last = first+5*pitch
        prism([at(78.5,start),at(94,start),at(94,first),at(78.5,first-span)],low,low+0.31,.concourseRoof,solid:false)
        prism([at(78.5,last-span),at(94,last),at(94,end),at(78.5,end)],low,low+0.31,.concourseRoof,solid:false)
        for bay in 0..<5 {
            let z = first+Float(bay)*pitch
            let a = at(94,z), b = at(78.5,z-span)
            let c = at(94,z+pitch), e = at(78.5,z+pitch-span)
            westApproachPanels.append((v(a,low),v(b,high),v(e,high),.concourseRoof))
            westApproachPanels.append((v(a,low),v(e,high),v(c,high),.concourseRoof))
            westApproachPanels.append((v(c,low),v(e,high),v(c,high),.northGlass))
            // The escalator enclosure already contains full-height glazing.
            if bay==0 {
                westApproachPanels.append((v(a,low),v(c,low),v(c,high),.northGlass))
            } else if bay==1 {
                let p = at(94,40.4)
                let h = low+(high-low)*(40.4-z)/pitch
                westApproachPanels.append((v(a,low),v(p,low),v(p,h),.northGlass))
            }
            bar(c,e,high-0.09,high-0.09,0.22,0.17,.shellMetal)
            bar(a,c,low-0.06,high-0.06,0.15,0.12,.steel)
            bar(a,e,low-0.036,high-0.036,0.06,0.048,.rail)
            for i in 0..<12 {
                let t = Float(i)/12, p = c+(e-c)*t
                box(p.x-0.04,p.x+0.04,low+3.2*t,high,p.y-0.04,p.y+0.04,.shellMetal,solid:false)
            }
            for i in 1..<8 {
                let t = Float(i)/8, p = a+(c-a)*t
                if p.y<40.4 {
                    box(p.x-0.035,p.x+0.035,low,low+3.2*t,p.y-0.035,p.y+0.035,.rail,solid:false)
                }
            }
        }
        prism(band(94,103.5,start,40.4),9.46,9.77,.ceiling,solid:false)
        wall(at(103.5,start),at(103.5,40.4),d,9.7,.wallPanel,t:0.18)
        let lining = at(103.5,start)-P2(repeating:0.09/sqrt(2))
        concourseCases(origin:lining,yaw:-.pi*0.75,length:(40.4-start)*sqrt(2),isNorth:false)
        func glazing(_ a:P2,_ b:P2,_ gate:Bool = false) {
            let length = simd_distance(a,b)
            let n = max(1,Int(round(length/1.65)))
            let center = length*0.54
            wall(a,b,d,12.76,.clearPane,doors:gate ? [Door(center,5.6,3.25)] : [],t:0.09)
            for i in 0...n {
                let f = Float(i)/Float(n), p = a+(b-a)*f
                let low = gate && abs(f*length-center)<2.8 ? d+3.25 : d
                box(p.x-0.06,p.x+0.06,low,12.76,p.y-0.06,p.y+0.06,.steel,solid:false)
                for y:Float in [9.08,10.86] {
                    box(p.x-0.105,p.x+0.105,y,y+0.11,p.y-0.105,p.y+0.105,.rail,solid:false)
                }
            }
            for y:Float in [9.03,10.87,12.64] { bar(a,b,y,y,0.09,0.08,.steel) }
            let tangent = (b-a)/length
            let normal = P2(tangent.y,-tangent.x)
            let spans:[(Float,Float)] = gate ? [(Float.zero,center-2.8),(center+2.8,length)] : [(Float.zero,length)]
            for (x0,x1) in spans {
                bar(a+tangent*x0,a+tangent*x1,d+0.07,d+0.07,0.19,0.105,.shellMetal)
            }
            // Vertical fins and retaining plates on the inside of the glazing.
            for j in 1..<n {
                let t = length*Float(j)/Float(n)
                if gate && abs(t-center)<2.95 { continue }
                let q = a+tangent*t+normal*0.125
                func fin(_ width:Float,_ thickness:Float,_ y:Float,_ h:Float,_ mat:Mat) {
                    bar(q-tangent*(width/2),q+tangent*(width/2),y,y,thickness,h,mat)
                }
                fin(0.064,0.24,d+0.14,12.62-d,.shellMetal)
                fin(0.145,0.31,d+0.08,0.18,.steel)
                for k in 0..<14 {
                    let spot = q+normal*0.126+tangent*0.031
                    let y = d+0.46+Float(k)*0.475
                    bar(spot-tangent*0.028,spot+tangent*0.028,y,y,0.023,0.046,.ivory)
                }
            }
            if gate {
                let dir = (b-a)/length
                for side:Float in [-1,1] {
                    let p = a+dir*(center+side*2.8)
                    box(p.x-0.09,p.x+0.09,d,d+3.3,p.y-0.09,p.y+0.09,.steel)
                }
            }
        }
        for (z0,z1) in [(start,Float(31.5)),(37.5,47.5),(53.5,end)] {
            glazing(at(78.5,z0),at(78.5,z1),z1 == end)
            if z1 == end { continue }
            let a = at(78.5,z1), b = at(72.5,z1), c = at(78.5,z1+6)
            glazing(a,b)
            glazing(b,c)
            prism([a,b,c],12.66,12.93,.ceiling,solid:false)
            overlay([a,b,c],.concourseStone,y:d+0.067,t:0.006)
            box(b.x+0.25,a.x-0.52,d+0.43,d+0.52,z1+0.25,z1+0.78,.dark)
            for x in [b.x+0.51,a.x-0.8] {
                box(x-0.06,x+0.06,d,d+0.43,z1+0.25,z1+0.78,.steel)
            }
        }
        // Beams cross perpendicular to the walk. Keep both ends inside the footprint.
        for i in 0..<6 {
            let z = 31.75+Float(i)*6.0
            let a = at(94,z), b = at(78.5,z-7.75)
            bar(a,b,9.08,12.28,0.38,0.38,.wallPanel)
            let post = at(93.15,z-0.425)
            func drum(_ r:Float,_ y:Float,_ h:Float,_ mat:Mat,solid:Bool = false) {
                let pts = (0..<36).map { j -> P2 in
                    let angle = Float(j)*Float.pi/18
                    return post+P2(cos(angle),sin(angle))*r
                }
                prism(pts,y,y+h,mat,solid:solid)
            }
            drum(0.525,d,9.48-d,.concrete,solid:true)
            drum(0.532,d+0.075,0.084,.steel)
            for y:Float in [7.56,9.04] { drum(0.527,y,0.013,.rail) }
            overlay(rect(post.x-1.2,post.x+1.2,post.y-1.2,post.y+1.2),.columnShade,y:d+0.08,t:0.005)
            // Flanges on the exposed raking beam and recessed round lights.
            bar(a,b,9.02,12.22,0.45,0.065,.shellMetal)
            bar(a,b,9.41,12.61,0.46,0.055,.rail)
            for shift:Float in [1.38,4.38] {
                for f:Float in [0.25,0.53,0.81] {
                    let q = a+(b-a)*f+P2(-shift,shift)
                    if q.y > end-0.2 { continue }
                    let y = low+3.2*(i==5 ? f : max(f,shift/pitch))
                    func ring(_ r:Float,_ h:Float,_ depth:Float,_ mat:Mat) {
                        let pts = (0..<20).map { j -> P2 in
                            let angle = Float(j)*Float.pi/10
                            return q+P2(cos(angle),sin(angle))*r
                        }
                        prism(pts,y-h,y-h+depth,mat,solid:false)
                    }
                    ring(0.185,0.094,0.19,.shellMetal)
                    ring(0.152,0.1,0.006,.dark)
                    ring(0.135,0.105,0.005,.southGlow)
                }
            }
            // Slot below the liner with paired circular registers.
            if i<5 {
                let next = at(94,z+pitch)
                bar(a,next,9.01,9.01,0.49,0.38,.steel)
                for j in 0..<3 {
                    let t = (Float(j)+0.5)/3
                    for off:Float in [-0.2,0.2] {
                        let q = a+(next-a)*t+P2(-off,off)-P2(repeating:0.18)
                        airOutlets.append((v(q,9.21),P2(repeating:-1/sqrt(2)),0.159))
                    }
                }
            }
            if i < 4 {
                let corner = post+P2(0.39,-0.39)
                bar(corner-P2(repeating:0.24),corner+P2(repeating:0.24),d+0.08,d+0.08,0.1,2.71,.ivory)
                sign("West 3·4 pillar",corner.x+0.056,d+1.435,corner.y-0.056,
                     yaw:3 * .pi/4,width:0.67,height:2.71)
            }
            if i%2 == 0 {
                // Leave the column radius and a narrow fixing gap clear.
                let axis = simd_normalize(b-a)
                let left = a+axis*1.19, right = b-axis*0.09
                let c = (left+right)/2
                bar(left,right,8.61,8.61,0.18,0.58,.steel)
                bar(left,right,8.59,8.59,0.21,0.036,.dark)
                bar(left,right,9.17,9.17,0.21,0.045,.dark)
                for f:Float in [0.16,0.87] {
                    let q = a+(b-a)*f
                    box(q.x-0.024,q.x+0.024,9.18,9.26+3.2*f,q.y-0.024,q.y+0.024,.dark,solid:false)
                }
                sign(i == 4 ? "West 1·2 straight" : (i==2 ? "West 3·4 turn" : "West 3·4 split"),c.x+0.08,8.9,c.y-0.08,
                     yaw:.pi*0.75,width:simd_distance(left,right)-0.04,height:0.54)
                sign("東展示棟   East Halls     ↑     エントランスホール   Entrance Hall",
                     c.x-0.08,8.9,c.y+0.08,yaw: -.pi/4,width:8,height:0.52)
            }
        }
        bar(at(94,start),at(94,end),8.95,8.95,0.44,0.5,.wallPanel)
        bar(at(94,start),at(94,end),8.935,8.935,0.56,0.075,.ivory)
        // Direct 2F–4F escalator and tall landing enclosure. The last edge
        // of the landing abuts the existing West terrace at z=62.
        // E_W_all sheets 1 and 2 both show three parallel tread runs
        // under the vaulted ceiling. Keep each conveyor independent.
        let foot = P2(55.6,44), head = P2(42.3,57.3)
        let cross = P2(repeating:Float(1)/sqrt(2))
        for i in -1...1 {
            let offset = cross*(Float(i)*1.66)
            westMovingLane(head:head+offset,foot:foot+offset,height:u,up:i>=0,base:d)
        }
        let landing = [head-cross*2.56,head+cross*2.56,P2(41.5,62),P2(35,62)]
        floor(landing,y:u,.slab,rail:false)
        overlay(landing,.southStone,y:u)
        area("West 3·4 Landing","西3・4ホール連絡口",2,landing,.west,label:false)
        for (a,b) in [(landing[0],landing[3]),(landing[1],landing[2])] {
            wall(a,b,u,u+1.14,.clearPane,t:0.095)
            bar(a,b,u+1.14,u+1.14,0.12,0.08,.steel)
            bar(a,b,u+0.07,u+0.07,0.16,0.14,.shellMetal)
            bar(a,b,u-0.78,u-0.78,0.14,0.84,.wallPanel)
            let count = Int(ceil(simd_distance(a,b)/1.5))
            for j in 0...count {
                let p = a+(b-a)*(Float(j)/Float(count))
                box(p.x-0.042,p.x+0.042,u+0.16,u+1.14,p.y-0.042,p.y+0.042,.steel,solid:false)
                box(p.x-0.078,p.x+0.078,u+0.075,u+0.235,p.y-0.078,p.y+0.078,.rail,solid:false)
            }
        }
        // Hang both rods from the low ceiling before the stairwell at z=40.4.
        let center = foot+P2(5.2,-5.2)
        let left = center-cross*2.61, right = center+cross*2.61
        bar(left,right,8.55,8.55,0.16,0.65,.steel)
        for side:Float in [-1,1] {
            let p = center+cross*(side*2.13)
            box(p.x-0.025,p.x+0.025,9.2,9.48,p.y-0.025,p.y+0.025,.dark,solid:false)
        }
        sign("West 3·4 up",center.x+0.066,8.875,center.y-0.066,yaw:3 * .pi/4,width:5.18,height:0.61)
        let enclosure = band(94,103.5,40.4,end)
        prism(enclosure,19.22,19.52,.roof,solid:false)
        prism(enclosure,19.11,19.21,.ceiling,solid:false)
        wall(at(94,40.4),at(103.5,40.4),9.46,19.22,.clearPane,t:0.14)
        for s:Float in [94,103.5] {
            let low:Float = s == 94 ? 9.46 : d
            wall(at(s,40.4),at(s,end),low,19.22,.clearPane,t:0.12)
            for z in stride(from:Float(40.4),through:62.01,by:2.7) {
                let p = at(s,z)
                box(p.x-0.09,p.x+0.09,low,19.22,z-0.09,z+0.09,.pierFrame,solid:false)
            }
            for y:Float in [12.5,15,17.2] { bar(at(s,40.4),at(s,end),y,y,0.12,0.12,.steel) }
        }
        for z:Float in [42,46,50,54,58] {
            bar(at(94,z),at(103.5,z),18.77,18.77,0.19,0.34,.steel)
            bar(at(97,z),at(100.5,z),18.72,18.72,0.11,0.05,.light)
        }
        box(34.5,41.5,u+2.63,u+3.32,61.86,61.97,.steel,solid:false)
        sign("西 3・4    West Halls 3, 4  ↑",38.2,u+2.97,61.8,yaw:north,width:6.7,height:0.56)
        sign("↓  エントランスホール   Entrance Hall",38.2,u+2.97,62.02,yaw:south,width:6.7,height:0.56)
    }

    // Media guide p.7. The published face dimensions exclude the steelwork
    // and the cord lacing. All mounting heights are relative to site datum.
    // Media guide p.7, positions 5–8. Film applied directly to the glass.
    // The paired bases straddle the hall axis, parallel to the cross aisle.
    private func hallGlassGuides() {
        let d = World.deck+0.07, yaw:Float = -.pi*0.75
        let lateral = P2(cos(yaw),-sin(yaw)), front = P2(sin(yaw),cos(yaw))
        for side:Float in [-1,1] {
            let center = P2(125,-4.15)+lateral*(side*6.05)
            func part(_ x:Float,_ y:Float,_ w:Float,_ h:Float,_ depth:Float,_ mat:Mat, solid:Bool = false) {
                let p = center+lateral*x, a = lateral*(w/2), b = front*(depth/2)
                prism([p-a-b,p+a-b,p+a+b,p-a+b],d+y,d+y+h,mat,solid:solid)
            }
            part(0,0,6.27,0.17,0.64,.dark,solid:true)
            part(0,0.17,6.18,0.12,0.55,.steel)
            part(0,0.29,6.08,5.68,0.36,.northGlass,solid:true)
            part(0,5.97,6.17,0.085,0.46,.shellMetal)
            for i in -2...2 {
                part(Float(i)*1.52,0.27,0.052,5.72,0.41,.steel)
            }
            part(0,2.96,6.15,0.078,0.43,.steel)
            if side>0 {
                part(0,0.32,5.99,2.63,0.42,.dark)
                part(0,2.85,5.99,0.064,0.44,.light)
            }
            for face:Float in [-1,1] {
                let angle = face>0 ? yaw : yaw + .pi
                let code = (side>0 ? "E-" : "W-") + (face>0 ? "3" : "4")
                let p = center+front*(face*0.22)
                sign("Hall film "+code,p.x,d+4.47,p.y,yaw:angle,width:5.991,height:2.86)
                if side>0 {
                    sign("Hall listings",p.x,d+1.58,p.y,yaw:angle,width:5.84,height:2.38)
                }
            }
        }
    }

    private func hallMediaFrames() {
        func mount(_ name:String?,_ center:V3,_ yaw:Float,_ width:Float,_ height:Float,
                   _ top:Float,_ depth:Float) {
            let right = V3(cos(yaw),0,-sin(yaw)), normal = V3(sin(yaw),0,cos(yaw))
            func point(_ x:Float,_ y:Float,_ z:Float = 0) -> V3 {
                center+right*x+V3(0,y,0)+normal*z
            }
            func rod(_ a:V3,_ b:V3,_ thickness:Float,_ mat:Mat = .portalRod) {
                beams.append(Beam(p0:a,p1:b,width:thickness,height:thickness,mat:mat))
            }
            let w = width/2, h = height/2
            let outer = w+0.094, cap = h+0.094
            for side:Float in [-1,1] {
                rod(point(-outer,side*cap),point(outer,side*cap),0.058)
                rod(point(side*outer,-cap),point(side*outer,cap),0.058)
                let x = side*(outer-0.37)
                if depth>0 {
                    // Brackets land on the lower chord and upper edge.
                    rod(point(x,-cap),point(x,10.26-center.y,-depth),0.076)
                    rod(point(x,cap),point(x,14-center.y,-depth),0.076)
                } else if top==0 {
                    // Both exit frames hang from the 41.5 m lattice.
                    let z = abs(point(x,cap).z)
                    let chord = 17.9-0.82-z*0.3
                    rod(point(x,cap),point(x,chord-center.y,-0.62),0.061)
                } else {
                    rod(point(x,cap),point(x,top-center.y),0.046)
                }
                guard name != nil else { continue }
                // Alternating lacing between the hem and the tube frame.
                for i in 0..<24 {
                    let u = 2*w/24, a = -w+Float(i)*u
                    let eye = point(a+u/2,side*h)
                    rod(point(a,side*cap),eye,0.012,.ivory)
                    rod(eye,point(a+u,side*cap),0.012,.ivory)
                }
                let count = Int((height/0.33).rounded())
                for i in 0..<count {
                    let u = height/Float(count), a = -h+Float(i)*u
                    let eye = point(side*w,a+u/2)
                    rod(point(side*outer,a),eye,0.012,.ivory)
                    rod(eye,point(side*outer,a+u),0.012,.ivory)
                }
            }
            guard let name else { return }
            beams.append(Beam(p0:point(-w,-h),p1:point(w,-h),width:0.024,height:height,mat:.ivory))
            let face = point(0,0,0.023)
            sign("Hall banner "+name,face.x,face.y,face.z,yaw:yaw,width:width,height:height)
        }
        // Paired exit frames. W-1 is marked under adjustment on the sheet.
        mount("E-1",V3(42.12,12.03,-3.95),east,7.6,4.2,0,0)
        mount(nil,V3(42.12,12.03,3.95),east,7.6,4.2,0,0)
        mount("E-2",V3(97.9,11.69,-14.35),south,8.03,4.37,0,1.46)
        mount("W-2",V3(80.3,11.69,6.05),north,8.03,4.37,0,1.46)

        // Angle the three window signs with the actual curtain wall.
        let start = P2(137,-29.5), axis = simd_normalize(P2(26,-25.5))
        let outward = P2(-axis.y,axis.x)
        for i in 0..<3 {
            let p = start+axis*(5.24+Float(i)*9.12)-outward*0.57
            mount("N-"+String(i+1),V3(p.x,9.77,p.y),atan2(-outward.x,-outward.y),8,1.7,11.4,0)
        }
    }

    // Entrance Hall interior reference: Tokyo_Big_Sight_Entrance_Hall_Inside.jpg.
    // Fit the fabric panels, lighting and side trusses to the existing column grid.
    // Large mobile board, guide_sign.pdf pp. 6 and 8. Zone 1 on the
    // West Halls side keeps the centre of the Entrance Hall unobstructed.
    private func entranceDirectory() {
        let x:Float = 75.9, z:Float = 1.9, y = World.deck+0.07
        var rim:[P2] = []
        for side:Float in [-1,1] {
            for j in 0...16 {
                let t = side*(Float(j)/8-1)
                rim.append(P2(x+side*(0.435-0.135*t*t),z+1.2*t))
            }
        }
        prism(rim,y+0.12,y+0.45,.shellMetal)
        prism(rim,y+2.25,y+2.56,.shellMetal,solid:false)
        box(x-0.02,x+0.02,y+0.45,y+2.25,z-1.195,z+1.195,.steel)
        for side:Float in [-1,1] {
            let post = z+side*1.177
            box(x-0.064,x+0.064,y+0.45,y+2.25,post-0.023,post+0.023,.bridgeMetal)
            sign("館内案内  Hall Guide",x+side*0.025,y+1.35,z,
                 yaw:side<0 ? west : east,width:2.295,height:1.765)
            sign("TOKYO BIG SIGHT  •  2F",x+side*0.44,y+2.408,z,
                 yaw:side<0 ? west : east,width:0.86,height:0.122)
            for dz:Float in [-1,0,1] {
                let cx = x+side*0.244, cz = z+dz
                box(cx-0.026,cx+0.026,y+0.056,y+0.121,cz-0.053,cz+0.053,.steel,solid:false)
                beams.append(Beam(p0:V3(cx-0.033,y+0.054,cz),p1:V3(cx+0.033,y+0.054,cz),
                                  width:0.108,height:0.108,mat:.westDuct))
            }
        }
    }

    private func entranceInterior(_ bays: [Float], eave: Float) {
        let d = World.deck
        let axis: Float = -4.15
        func pendant(_ x: Float, _ z: Float, _ low: Float, _ high: Float, _ radius: Float, _ mat: Mat) {
            let rim = (0..<16).map { i -> P2 in
                let angle = Float(i) * .pi / 8
                return P2(x + radius*cos(angle),z + radius*sin(angle))
            }
            prism(rim,low,high,mat,solid:false)
        }
        func member(_ a: V3, _ b: V3, _ size: Float, _ mat: Mat = .steel) {
            beams.append(Beam(p0: a, p1: b, width: size, height: size, mat: mat))
        }
        let stations = [Float(50)] + bays + [141.9]
        for side: Float in [-1, 1] {
            let z = axis + side * 11.65
            let edge = z + side * 0.65
            // Continuous shade tracks, a ridge support and return hems.
            for i in 0...5 {
                let t = Float(i)/5
                let trackZ = axis+side*9.35*(1-t)
                let y = 14.93+4.81*t
                member(V3(50,y,trackZ),V3(141.9,y,trackZ),i==0 ? 0.095 : 0.055)
            }
            for i in 0..<4 {
                let pz = z-side*(0.47+Float(i)*0.47)
                let h = eave+abs(pz-z)*6/11.65
                member(V3(50,h-0.11,pz),V3(141.9,h-0.11,pz),0.086)
            }
            box(50, 141.9, d + 4.2, d + 5.35, z - 0.8, z + 0.8, .concrete, solid: false)
            box(50, 141.9, d + 5.35, eave, edge - 0.08, edge + 0.08, .darkGlass, solid: false)
            box(50, 141.9, eave - 0.4, eave, z - 0.75, z + 0.75, .wallPanel, solid: false)
            let face = z - side * 0.83
            // Recessed ventilation fascia above the side aisles.
            let grille = z + side*0.55
            box(50,141.9,d+3.61,d+4.21,grille-0.13,grille+0.13,.steel,solid:false)
            box(50,141.9,d+3.56,d+3.64,grille-0.2,grille+0.2,.ivory,solid:false)
            for bay in bays.dropLast() {
                // Dark recessed lintel with a folded lower lip and five ringed outlets.
                let inner = grille-side*0.148
                box(bay+0.46,bay+8.34,d+3.64,d+4.19,inner-0.016,inner+0.016,.bridgeMetal,solid:false)
                for h:Float in [3.65,4.17] {
                    box(bay+0.46,bay+8.34,d+h,d+h+0.026,inner-0.05,inner+0.05,.dark,solid:false)
                }
                for i in 0..<5 {
                    let vx = bay + 3.24 + Float(i)*0.58
                    let back = V3(vx,d+3.92,inner)
                    member(back,back-V3(0,0,side*0.06),0.338,.shopVent)
                }
            }
            for y: Float in [11.05,11.37,11.68] {
                member(V3(50,y,face),V3(141.9,y,face),0.05,.portalRod)
            }
            // Folded fascia ahead of the lower chord. Short return flanges
            // expose a dark joint and a round support at each rafter.
            func edgePoint(_ x:Float,_ height:Float,_ inset:Float) -> V3 {
                V3(x,height,z-side*inset)
            }
            func skin(_ a:V3,_ b:V3,_ c:V3,_ e:V3) {
                if side < 0 { bridgeFaces.append((a,b,c,e,.hallFascia)) }
                else { bridgeFaces.append((e,c,b,a,.hallFascia)) }
            }
            let fold:[P2] = [P2(9.89,0.79),P2(10.24,1.225),P2(10.92,1.09)]
            func foldedPanel(_ start:Float,_ end:Float) {
                for (lower,upper) in zip(fold,fold.dropFirst()) {
                    let a = edgePoint(start,lower.x,lower.y), b = edgePoint(end,lower.x,lower.y)
                    let c = edgePoint(end,upper.x,upper.y), e = edgePoint(start,upper.x,upper.y)
                    let back = V3(0,0,side*0.067)
                    skin(a,b,c,e)
                    skin(a,e,e+back,a+back)
                    skin(b,b+back,c+back,c)
                }
                skin(edgePoint(start,10.92,1.09),edgePoint(end,10.92,1.09),
                     edgePoint(end,10.92,0.72),edgePoint(start,10.92,0.72))
                member(edgePoint(start,10.24,1.225),edgePoint(end,10.24,1.225),0.035,.portalRod)
            }
            let recess = z-side*0.86
            box(50,141.9,9.89,10.9,recess-0.052,recess+0.052,.pierFrame,solid:false)
            let cap = z-side*0.78
            box(50,141.9,eave-0.42,eave,cap-0.055,cap+0.055,.hallFascia,solid:false)
            for h:Float in [11.16,12.36,13.52] {
                member(edgePoint(50,h,-0.52),edgePoint(141.9,h,-0.52),0.066,.steel)
            }
            for (a, b) in zip(stations, stations.dropFirst()) {
                for i in 0..<4 {
                    let x = a + (b - a) * Float(i) / 4
                    let y0 = d + 5.3, y1 = eave - 0.35
                    let up = i.isMultiple(of: 2)
                    member(V3(x, up ? y0 : y1, z), V3(x + (b - a) / 4, up ? y1 : y0, z), 0.27, .portalRod)
                    member(V3(x,10.9,face),V3(x,11.68,face),0.055,.portalRod)
                    let next = a+(b-a)*Float(i+1)/4
                    foldedPanel(x+0.042,next-0.042)
                    member(edgePoint(x,10.24,0.82),edgePoint(x,10.24,1.26),0.103,.portalRod)
                    member(edgePoint(x,9.85,0.78),edgePoint(x,9.68,0.78),0.065,.steel)
                    for glazingX in [x,(x+next)/2] {
                        member(edgePoint(glazingX,y0,-0.5),edgePoint(glazingX,eave,-0.5),0.064,.steel)
                    }
                    member(V3(x, eave - 0.32, z), V3(x, 19.62, axis), 0.09)
                }
                if b-a > 4 {
                    member(V3(a,10.9,z),V3(a,eave,z),0.42,.portalRod)
                }
                // Paired pendants hung from a single longitudinal rail per slope.
                let lampZ = axis + side * 4.08
                member(V3(a,17.27,lampZ),V3(b,17.27,lampZ),0.065,.dark)
                if b-a < 4 { continue }
                for fraction: Float in [0.25,0.75] {
                    let x = a + (b-a)*fraction
                    member(V3(x,17.96,lampZ),V3(x,16.84,lampZ),0.042,.portalRod)
                    member(V3(x-0.38,16.84,lampZ),V3(x+0.38,16.84,lampZ),0.055,.steel)
                    for lx in [x-0.32,x+0.32] {
                        pendant(lx,lampZ,16.68,16.86,0.115,.steel)
                        pendant(lx,lampZ,16.56,16.69,0.185,.portalRod)
                        pendant(lx,lampZ,16.53,16.56,0.16,.light)
                    }
                }
            }
        }
        for (a, b) in zip(stations, stations.dropFirst()) {
            gables.append(Gable(x0: a, x1: b, z0: axis - 9.35, z1: axis + 9.35, eave: 14.93, ridge: 19.74,
                                alongX: true, mat: .entranceShade, shadePanels: 4))
        }
        overlay(rect(48.15,141.85,-15.8,7.5),.hallStone,y:d+0.065,t:0.005)
        informationDesk()
        for x in bays {
            for side: Float in [-1, 1] {
                let z = axis + side * 9.8
                let title = side < 0 ? "会議棟" : "西展示棟"
                for dz: Float in [-0.37,0.37] {
                    member(V3(x,d+8.6,z+dz),V3(x,15.22-0.51*side*dz,z+dz),0.024,.portalRod)
                }
                box(x - 0.035, x + 0.035, d + 3.6, d + 8.6, z - 0.45, z + 0.45, .dark, solid: false)
                for facing: Float in [-1, 1] {
                    sign(title, x + facing * 0.045, d + 6.1, z, yaw: facing < 0 ? west : east, width: 0.91)
                }
            }
        }
        // The inner gable carries a full-width lattice in front of
        // the narrow curtain wall mullions. Tie the rafters to its ridge.
        let frame:Float = 141.22
        for i in -10...10 {
            let off = Float(i)*1.165, z = axis+off
            let cap = 20-abs(off)*6/11.65
            box(141.74,141.8,d,cap,z-0.036,z+0.036,.steel,solid:false)
        }
        for y:Float in [8.25,10.88,13.51,16.14,18.77] {
            let reach = min(11.65,(20-y)*11.65/6)
            member(V3(141.76,y,axis-reach),V3(141.76,y,axis+reach),0.066)
        }
        for side:Float in [-1,1] {
            let rim = axis+11.65*side
            member(V3(frame,eave,rim),V3(frame,19.91,axis),0.21,.portalRod)
            // Repeated diagonals across three bays of each roof slope.
            // The outer chords follow the roof and the lower diamond row
            // returns to the three round supports on the curtain wall.
            for i in 0..<3 {
                let a = axis+side*Float(i)*11.65/3
                let b = axis+side*Float(i+1)*11.65/3
                let h = 18.0-Float(i)*2
                member(V3(frame,h,a),V3(frame,h-2,b),0.18,.portalRod)
                member(V3(frame,h-4,a),V3(frame,h-2,b),0.19,.portalRod)
                if i>0 { member(V3(frame,9.45,a),V3(frame,h+1.91,a),0.21,.portalRod) }
                let low:Float = i%2==0 ? 9.45 : 11.45
                member(V3(frame,low,a),V3(frame,20.9-low,b),0.22,.portalRod)
                member(V3(frame,20.9-low,a),V3(frame,low,b),0.22,.portalRod)
            }
            member(V3(frame,9.45,rim),V3(frame,9.45,axis),0.21,.portalRod)
            for i in 1...4 {
                let z = axis+side*Float(i)*2.33
                member(V3(frame,9.45,z),V3(frame,19.91-Float(i)*1.18,z),0.11,.portalRod)
            }
        }
        member(V3(frame,9.45,axis),V3(frame,19.91,axis),0.18,.portalRod)
        hallMediaFrames()
        hallGlassGuides()
        entranceDirectory()
    }

    // The exhibition plan and the bridge use different x scales.
    private var eastScale: Float { EastGalleriaGrid.scale }
    private func eastX(_ x: Float) -> Float { 391 + (x - 391) * eastScale }

    private func entranceRoofFrame() {
        let frames = EntranceRoof.frames
        func rod(_ a:V3,_ b:V3,_ diameter:Float,_ mat:Mat = .portalRod) {
            beams.append(Beam(p0:a,p1:b,width:diameter,height:diameter,mat:mat))
        }
        for side:Float in [-1,1] {
            // Glazed front with diagonal ties and a raised perimeter channel.
            let first = frames[0]
            for i in 0..<3 {
                let high = first.point(side,Float(i)/3)
                let low = first.point(side,Float(i+1)/3)
                let joint = V3(32,high.y-2.05,low.z)
                rod(high,joint,0.113,.steel)
                rod(joint,low,0.069,.rail)
            }
            let toe = first.point(side,0)
            let apex = V3(32,18.12,0)
            rod(toe,apex,0.24,.shellMetal)
            rod(toe+V3(0,0.32,0),apex+V3(0,0.32,0),0.067,.rail)
            // Exterior stays above the two eaves.
            let head = V3(32,19.62,side*12.92)
            rod(toe,head,0.22)
            rod(head,apex,0.12)
            rod(head,V3(32,17.95,side*10.9),0.087)
            for j in 1...3 {
                rod(head,frames[1].point(side,Float(j)/3),0.105)
            }
            for (a,b) in zip(frames,frames.dropFirst()) {
                let n = Int(((b.x-a.x)/1.65).rounded())
                for j in 0..<n {
                    let t = Float(j)/Float(n)
                    func at(_ f:Float) -> V3 {
                        let p = a.point(side,f)
                        return p+(b.point(side,f)-p)*t
                    }
                    rod(at(0),at(1),0.105,.steel)
                    if j==0 {
                        // Open lattice under the glass. No partition across the ridge.
                        let offset = V3(0,0.82,0)
                        rod(at(0)-offset,at(1)-offset,0.145)
                        for k in 0..<8 {
                            let u = Float(k)/8, v = Float(k+1)/8
                            let low = at(u)-offset
                            rod(low,at(u),0.066)
                            rod(low,at(v),0.081)
                        }
                    }
                }
                for i in 0...8 where i<8 || side<0 {
                    let t = Float(i)/8
                    rod(a.point(side,t),b.point(side,t),i==0 || i==8 ? 0.22 : 0.074,.rail)
                }
                // Carry the paired light runs through to the first hall bay.
                let f:Float = 0.65
                let start = a.point(side,f), end = b.point(side,f)
                let drop = V3(0,0.84,0)
                rod(start-drop,end-drop,0.056,.dark)
                for t:Float in [0.25,0.75] where b.x-a.x>4 {
                    let p = start+(end-start)*t
                    let cross = p-V3(0,1.29,0)
                    rod(p,cross,0.043)
                    rod(cross-V3(0.39,0,0),cross+V3(0.39,0,0),0.053)
                    for dx:Float in [-0.31,0.31] {
                        let lamp = cross+V3(dx,0,0)
                        rod(lamp,lamp-V3(0,0.23,0),0.31)
                        box(lamp.x-0.11,lamp.x+0.11,lamp.y-0.26,lamp.y-0.224,lamp.z-0.11,lamp.z+0.11,.light,solid:false)
                    }
                }
            }
            // The rear support line lies 9.5 m behind the outer doors.
            let base = V3(41.5,12.9,side*8.4)
            columns(xs:[41.5],zs:[side*8.4],World.deck,base.y,size:0.65,round:true,mat:.steel)
            for k in 2...4 { rod(base,frames[1].point(side,Float(k)/8)-V3(0,0.82,0),0.14) }
        }
        // Side roofs infill the changing eave lines without closing the skylight.
        prism(pts(41.5,13,48,13,48,7.5),14,14.31,.roof,solid:false)
        prism(pts(48,-13,48,-15.8,50,-15.8),14,14.4,.roof,solid:false)
    }

    // Register the 2F entrance to the terminal diamond and the pier grid.
    private func entrancePortal() {
        let d = World.deck, axis:Float = 0
        func strut(_ a:V3,_ b:V3,_ r:Float,_ mat:Mat = .dark) {
            beams.append(Beam(p0:a,p1:b,width:r,height:r,mat:mat))
        }
        let line = EntranceDoor.line
        wallZ(x:line,-13,13,d,14,.clearPane,
              doors:EntranceDoor.centers.map { Door($0,2*EntranceDoor.halfWidth,2.94) },t:0.12)
        for z in EntranceDoor.centers {
            for side:Float in [-1,1] {
                let edge = z+side*EntranceDoor.halfWidth
                box(line-0.1,line+0.1,d,d+2.94,edge-0.045,edge+0.045,.shellMetal)
                for h:Float in [0.26,1.47,2.65] {
                    box(line-0.066,line+0.066,d+h,d+h+0.135,edge-0.065,edge+0.065,.pierFrame,solid:false)
                }
            }
            box(31.64,32.36,d+0.041,d+0.058,z-1.56,z+1.56,.shellMetal,solid:false)
            box(32.36,34.41,d+0.041,d+0.055,z-1.54,z+1.54,.annexGrate,solid:false)
            box(31.81,32.19,d+2.85,d+2.98,z-1.59,z+1.59,.shellMetal,solid:false)
        }
        box(31.49,32.16,d+2.95,d+4.58,-8.08,8.08,.wallPanel)
        sign("東展示棟  East Halls · 西展示棟  West Halls · 会議棟  Conference Tower",31.46,d+3.76,0,yaw:west,width:16.09,height:1.61)

        // Recessed glazed returns meet the existing hall at the first full bay.
        overlay(rect(32,48,-13,13),.terrazzo,y:d+0.005,t:0.032)
        entranceRoofFrame()
        columns(xs:[32],zs:[-8.4,0,8.4],d,14,size:0.92,round:true,mat:.steel)
        for i in -9...9 {
            let z = Float(i)*1.4
            let h = 17.9-abs(z)*3.9/13
            box(31.94,32.09,abs(i)<=5 ? d+4.58 : d,h,z-0.035,z+0.035,.rail,solid:false)
        }
        for h:Float in [10.22,12.13,13.92] {
            box(31.89,32.13,h,h+0.08,-13,13,.steel,solid:false)
        }
        for side:Float in [-1,1] {
            let edge = side*13
            wallX(z:edge,32,48,d,14,.clearPane,t:0.12)
            wallZ(x:48,min(edge,side*26),max(edge,side*21.5),d,14,.clearPane,t:0.14)
            for i in 0...10 {
                let x = 32+Float(i)*1.6
                box(x-0.042,x+0.042,d,14,edge-0.085,edge+0.085,.rail,solid:false)
            }
            for h:Float in [d+1.1,9.4,12.13,13.92] {
                box(32,48,h,h+0.09,edge-0.09,edge+0.09,.rail,solid:false)
                box(47.89,48.11,h,h+0.09,min(edge,side*26),max(edge,side*21.5),.rail,solid:false)
            }
        }
        // Four columns on the diagonals of the square ring. The front
        // and rear columns coincide when viewed from the central approach.
        let low = d+3.04, high = d+6.14
        let center = P2(24.25,axis)
        let posts = [P2(21.65,axis),P2(24.25,axis-2.6),P2(26.85,axis),P2(24.25,axis+2.6)]
        func lift(_ p:P2,_ y:Float) -> V3 { V3(p.x,y,p.y) }
        func tube(_ a:V3,_ b:V3,_ diameter:Float) {
            strut(a,b,diameter,.portalRod)
        }
        for i in posts.indices {
            let p = posts[i], q = posts[(i+1)%4]
            let radial = (p-center)/2.6
            func drum(_ r:Float,_ bottom:Float,_ top:Float,_ mat:Mat) {
                let outline = (0..<24).map { k -> P2 in
                    let a = Float(k)*Float.pi/12
                    return p+P2(cos(a),sin(a))*r
                }
                prism(outline,bottom,top,mat,solid:bottom==d)
            }
            drum(0.61,d,low,.portalPost)
            drum(0.625,d+0.04,d+0.16,.rail)
            drum(0.43,low,low+0.78,.portalPost)
            for s:Float in [-1,1] {
                let edge = p+P2(-radial.y,radial.x)*s*0.605
                box(edge.x-0.018,edge.x+0.018,d+0.16,low,edge.y-0.018,edge.y+0.018,.steel,solid:false)
            }
            for h:Float in [low+0.02,low+0.71] {
                drum(0.46,h,h+0.06,.pierFrame)
                beams.append(Beam(p0:lift(p,h),p1:lift(q,h),width:0.51,height:0.06,mat:.portalPost))
            }
            beams.append(Beam(p0:lift(p,low+0.08),p1:lift(q,low+0.08),width:0.34,height:0.63,mat:.portalPost))
            let root = lift(p,low+0.76)
            tube(root,lift(center,high),0.16)
            for side:Float in [-1,1] {
                let corner = center+P2(radial.x == 0 ? side*7.5 : radial.x*7.5,
                                       radial.y == 0 ? side*7.65 : radial.y*7.65)
                tube(root,lift(corner,high),0.2)
                tube(root,lift((center+corner)*0.5,high),0.145)
                let light = p+radial*0.36+P2(-radial.y,radial.x)*side*0.26
                box(light.x-0.09,light.x+0.09,low+0.26,low+0.42,light.y-0.09,light.y+0.09,.dark,solid:false)
            }
        }
        // The roof framing fans out from a central square to the edge beams.
        for side:Float in [-1,1] {
            let edge = axis+side*7.65
            for x:Float in [16.75,31.75] {
                strut(V3(x,high,edge),V3(24.25,high,axis),0.18,.eastSteel)
                strut(V3(x,high,edge),V3(24.25,high,edge),0.2,.eastSteel)
            }
            strut(V3(16.75,high,axis+side*5.4),V3(31.75,high,axis+side*5.4),0.16,.eastSteel)
        }
        for i in 0...9 {
            let x = 16.85 + Float(i)*1.64
            box(x-0.055,x+0.055,high,high+0.23,-7.7,7.7,.eastSteel,solid:false)
        }
        box(16.62,31.83,high+0.23,high+0.51,-7.74,7.74,.shellMetal,solid:false)
        box(16.49,31.83,high+0.51,high+0.64,-7.79,7.79,.rail,solid:false)
        box(16.38,31.83,high+0.64,high+0.77,-7.86,7.86,.roof,solid:false)
        for i in -3...3 {
            let z = axis+Float(i)*2.48
            box(16.35,16.66,high+0.23,high+0.78,z-0.018,z+0.018,.dark,solid:false)
        }
        // Open mast and tension rods above the projecting roof.
        let top = high+0.77
        for i in 1...3 {
            let h = Float(i)*0.89
            let r = 1.23*(1-h/3.69)
            for side:Float in [-1,1] {
                tube(V3(24.25-r,top+h,axis+side*r),V3(24.25+r,top+h,axis+side*r),0.09)
                tube(V3(24.25+side*r,top+h,axis-r),V3(24.25+side*r,top+h,axis+r),0.09)
            }
        }
        for side:Float in [-1,1] {
            let tip = V3(24.25,top+3.69,axis)
            let node = V3(26,top+3.04,axis+side*6.6)
            tube(tip,V3(24.25,top,axis+side*6.5),0.046)
            tube(node,V3(24.25,top,axis),0.12)
            for dir:Float in [-1,1] {
                tube(tip,V3(24.25+dir*1.23,top,axis+side*1.23),0.125)
                tube(node,V3(26+dir*2,top,axis+side*7.2),0.09)
            }
        }
        for i in -2...2 {
            let z = axis + Float(i)*2.25
            box(17.14,17.22,d+4.67,high+0.26,z-0.033,z+0.033,.rail,solid:false)
            box(16.56,17.01,high-0.25,high+0.2,z-0.16,z+0.16,.dark,solid:false)
            box(16.61,16.96,high-0.28,high-0.25,z-0.11,z+0.11,.fabricLight,solid:false)
        }
        box(17.12,17.28,d+4.34,d+5.66,axis-6.07,axis+6.07,.portalPost,solid:false)
        sign("TOKYO BIG SIGHT",17.08,d+4.99,axis,yaw:west,width:12.2)

        // Inlaid diagonal between the plaza squares and threshold bands.
        overlay(pts(8.45,-10,31.6,-10,21,0,31.6,10,8.45,10),.portalTile,y:d+0.014,t:0.016)
        overlay(pts(21,0,31.6,-10,31.6,10),.lobbyFloor,y:d+0.014,t:0.016)
        for i in -6...6 {
            let z = Float(i)*1.5
            let x = 21+abs(z)*1.06
            overlay(rect(x+0.19,31.58,z-0.22,z+0.22),.westLining,y:d+0.031,t:0.009)
        }
    }

    // Station along the connecting bridge, with lateral offsets measured from
    // the center of the public aisle. Both landings stay on their own site grids.
    private func connectingBridge() {
        let d = World.deck
        let left = P2(172,-55), right = P2(181,-73)
        let farLeft = P2(eastX(247),-8), farRight = P2(eastX(257),-27)
        let start = (left+right)*0.5, end = (farLeft+farRight)*0.5
        let length = simd_distance(start,end)
        let axis = (end-start)/length, normal = P2(-axis.y,axis.x)
        func point(_ s: Float, _ offset: Float) -> P2 { start + axis*s + normal*offset }
        func v(_ s: Float, _ offset: Float, _ h: Float) -> V3 {
            let p = point(s,offset)
            return V3(p.x,d+h,p.y)
        }
        func panel(_ a: Float, _ b: Float, _ x: Float, _ y: Float, _ bottom: Float, _ top: Float, _ mat: Mat) {
            prism([point(a,x),point(b,x),point(b,y),point(a,y)],d+bottom,d+top,mat,solid:false)
        }
        func obstruction(_ a: Float, _ b: Float, _ line: Float, _ radius: Float, _ height: Float) {
            let corners = [point(a,line-radius),point(a,line+radius),point(b,line+radius),point(b,line-radius)]
            solids.append(Solid(pts:Poly.normalized(corners),y0:d,y1:d+height))
        }
        let outline = [P2(163,-55),left,farLeft,farRight,right]
        floor(outline,y:d,.slab,rail:false)
        overlay(outline,.linkFloor,y:d,t:0.014)
        wall(outline[0],left,d,10,.glass)
        // The lower metal ceiling stops short of the two continuous skylights.
        prism([outline[0],left,point(2,9.84),point(2,-9.84),right],10,10.35,.roof,solid:false)
        prism([point(length-2,9.84),farLeft,farRight,point(length-2,-9.84)],10,10.35,.roof,solid:false)
        panel(2,length-2,-7.22,7.22,3.72,4.75,.linkLiner)
        let pitch = (length-4)/20
        for u:Float in [-6,-3,0,3,6] {
            panel(2,length-2,u-0.012,u+0.012,3.705,3.72,.dark)
        }
        for i in 0...20 {
            let s = 2 + Float(i)*pitch
            panel(s-0.067,s+0.067,-5.55,5.55,0.015,0.022,.teal)
            panel(s-0.018,s+0.018,-7.22,7.22,3.705,3.72,.dark)
            if i == 20 { continue }
            let mid = s+pitch*0.5
            panel(mid-0.009,mid+0.009,-7.22,7.22,3.711,3.72,.dark)
            for offset: Float in [-5,-2,2,5] {
                let p = point(s+pitch*0.4,offset)
                let ring = (0..<12).map { j -> P2 in
                    let a = Float(j)*Float.pi/6
                    return p + P2(cos(a),sin(a))*0.11
                }
                prism(ring,d+3.69,d+3.72,.ivory,solid:false)
            }
        }
        for side: Float in [-1,1] {
            let a = side > 0 ? left : right, b = side > 0 ? farLeft : farRight
            let lip = side*7.22
            // Both edges taper slightly in plan. Keep the low sill on the
            // existing outline and lean only the glazing over the walkway.
            let inset = normal*side
            let lean = inset*0.92, sill:Float = 0.91
            let glass = [a-lean,b-lean,point(length-2,lip),point(2,lip)]
            prism(glass,10,10.12,.northGlass,solid:false)
            panel(2,length-2,side*5.55,side*9.8,0.015,0.022,.linkBand)
            panel(2,length-2,side*7.09,lip,3.71,4.42,.rail)
            func at(_ q:P2,_ h:Float) -> V3 { V3(q.x,d+h,q.y) }
            func pane(_ p:V3,_ q:V3,_ r:V3,_ t:V3,_ mat:Mat) {
                bridgeFaces.append((p,q,r,t,mat))
            }
            pane(at(a,sill),at(b,sill),at(b-lean,4.4),at(a-lean,4.4),.clearPane)
            for end in [a,b] {
                pane(at(end,sill),at(end,4.4),at(end-lean,4.4),at(end,sill),.clearPane)
            }
            func ledge(_ l:P2,_ r:P2,_ u:Float,_ w:Float,_ lo:Float,_ hi:Float,_ mat:Mat) {
                prism([l-inset*u,r-inset*u,r-inset*w,l-inset*w],d+lo,d+hi,mat,solid:false)
            }
            ledge(a,b,0,0.54,0,sill,.wallPanel)
            ledge(a,b,0,0.58,sill-0.065,sill+0.012,.canopy)
            solids.append(Solid(pts:Poly.normalized([a,b,b-inset*0.58,a-inset*0.58]),y0:d,y1:10))
            wall(a-lean,b-lean,9.86,10.04,.truss,t:0.21)
            for i in 0...40 {
                let s = 2 + Float(i)*pitch*0.5
                let edge = a + (b-a)*(Float(i)/40)
                let inner = point(s,lip)
                let primary = i.isMultiple(of:2)
                let w:Float = primary ? 0.19 : 0.048
                let depth:Float = primary ? 0.34 : 0.11
                wall(inner,edge-lean-inset*depth,primary ? 9.4 : 9.88,10.04,.canopy,t:2*w)
                // The heavy window posts have a straight foot and an inclined upper section.
                let f = edge-inset*depth
                let l = axis*w
                let knee:Float = primary ? 1.34 : sill
                let top = f-lean
                let metal:Mat = primary ? .canopy : .linkFrame
                if primary {
                    ledge(edge-l,edge+l,0,depth,sill,knee,metal)
                    ledge(edge-l,edge+l,0,depth+0.005,knee-0.022,knee,.steel)
                }
                pane(at(f-l,knee),at(f+l,knee),at(top+l,4.4),at(top-l,4.4),metal)
                pane(at(edge+l,knee),at(edge-l,knee),at(edge-l-lean,4.4),at(edge+l-lean,4.4),metal)
                for x in [-l,l] {
                    pane(at(edge+x,knee),at(f+x,knee),at(top+x,4.4),at(edge+x-lean,4.4),metal)
                }
                if i<40 {
                    let next = a + (b-a)*(Float(i+1)/40)
                    let e0 = edge+axis*0.26, e1 = next-axis*0.26
                    ledge(e0,e1,0.18,0.45,sill+0.012,sill+0.018,.steel)
                    for k in 0..<6 {
                        let z = 0.19+Float(k)*0.043
                        ledge(e0,e1,z,z+0.023,sill+0.018,sill+0.024,.dark)
                    }
                    let seam = lean*0.72
                    wall(edge-seam,next-seam,9.0,9.085,.rail,t:0.105)
                }
                if primary {
                    panel(s-0.24,s+0.24,side*5.55,side*9.78,0.023,0.029,.ceiling)
                }
            }
            // V frames sit inside the glazing. Only the lower half of each
            // diagonal intersects the player's height.
            let line = side*6.04
            for i in 0..<20 {
                let s = 2 + Float(i)*pitch
                let foot = s + (i.isMultiple(of:2) ? 0 : pitch)
                let head = s + (i.isMultiple(of:2) ? pitch : 0)
                for shift: Float in [-0.235,0.235] {
                    let u = line + shift
                    beams.append(Beam(p0:v(foot,u,0),p1:v(head,u,3.7),width:0.454,height:0.56,mat:.linkFrame))
                }
                beams.append(Beam(p0:v(foot,line,0),p1:v(head,line,3.7),width:0.038,height:0.54,mat:.dark))
                obstruction(foot,foot+(head-foot)*0.49,line,0.46,1.86)
                if i.isMultiple(of:2) {
                    panel(foot-0.15,foot+0.15,line-0.49,line+0.49,0.025,0.09,.rail)
                }
            }

            panel(length-2.15,length-1.85,line-0.49,line+0.49,0.025,0.09,.rail)

            // A few potted trees sit on the teal bands, clear of the belt entries.
            for bay in [3,9,15] {
                let s = 2 + Float(bay)*pitch
                let p = point(s,line)
                func circle(_ radius: Float) -> [P2] {
                    (0..<12).map { i in
                        let angle = Float(i)*Float.pi/6
                        return p + P2(cos(angle),sin(angle))*radius
                    }
                }
                prism(circle(0.26),d,d+0.46,.dark)
                prism(circle(0.29),d+0.44,d+0.51,.westLining)
                prism(circle(0.034),d+0.51,d+1.83,.wood,solid:false)
                for j in 0..<12 {
                    let angle = Float(j)*2.4
                    let reach = 0.38 + 0.1*cos(Float(j)*2)
                    let h = d+0.87+Float(j)*0.092
                    let tip = p + P2(cos(angle),sin(angle))*reach
                    beams.append(Beam(p0:V3(p.x,h-0.17,p.y),p1:V3(tip.x,h+0.16,tip.y),width:0.025,height:0.024,mat:.wood))
                    for k: Float in [-1,0,1] {
                        let u = angle + k*1.1
                        let q = tip + P2(cos(u),sin(u))*0.21
                        beams.append(Beam(p0:V3(tip.x,h+0.16,tip.y),p1:V3(q.x,h+0.04,q.y),width:0.12,height:0.044,mat:.grass))
                    }
                }
            }
            let first = point(7,side*8.48), last = point(length-7,side*8.48)
            let from = side > 0 ? first : last, to = side > 0 ? last : first
            escalator(from:from,to:to,y0:d,y1:d,lanes:1)
            for delta: Float in [-0.665,0.665] {
                let u = side*8.48+delta
                obstruction(5.7,length-5.7,u,0.05,1.03)
                panel(5.7,length-5.7,u-0.065,u+0.065,0.88,0.925,.rail)
            }
            for j in -15...15 {
                let u = side*8.48+Float(j)*0.033
                panel(7,length-7,u-0.003,u+0.003,0.04,0.043,.bridgeMetal)
            }
            for s in [Float(7),length-7] {
                panel(s-0.06,s+0.06,side*8.48-0.52,side*8.48+0.52,0.045,0.052,.safetyYellow)
            }
        }
        for s in [length/6,length/2,length*5/6] {
            let p = point(s,0)
            box(p.x-0.7,p.x+0.7,0,d-0.8,p.y-0.7,p.y+0.7,.concrete)
        }
        for s in [Float(3),length-3] {
            let p = point(s,0)
            for offset: Float in [-1.74,1.74] {
                panel(s,s+0.06,offset-0.025,offset+0.025,3.54,3.72,.rail)
            }
            let yaw = atan2(-axis.x,-axis.y)
            sign("東展示棟  East Halls 1–8  ↑",p.x,d+3.08,p.y,yaw:yaw,width:4.8)
            sign("会議棟・西展示棟  Tower / West Halls  ↑",p.x+axis.x*0.09,d+3.08,p.y+axis.y*0.09,yaw:yaw + .pi,width:4.8)
        }
        area("Connecting Bridge","連絡ブリッジ",1,outline,.east,label:false)
    }

    // Conference 2F. The shop map fixes the side and sequence. Fit the
    // photographed openings to the structural bays and escalator clearances.
    private func entranceShops() {
        let d = World.deck
        func detail(_ x0: Float, _ x1: Float, _ y0: Float, _ y1: Float, _ z0: Float, _ z1: Float, _ mat: Mat) {
            box(x0,x1,d+y0,d+y1,z0,z1,mat,solid:false)
        }
        func shade(_ x: Float, _ z: Float, _ rx: Float, _ rz: Float) {
            detail(x-rx,x+rx,0.079,0.083,z-rz,z+rz,.columnShade)
        }
        for x in stride(from:Float(58.3),through:138,by:8.8) {
            for z:Float in [-15.8,7.5] { shade(x,z,1.26,1.26) }
        }
        detail(119.5,120.3,0.13,3.18,7.1,7.9,.cafeWrap)
        detail(75.5,76.3,0.62,3.22,-16.2,-15.4,.serviceWrap)
        func ceiling(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float) {
            detail(x0,x1,3.56,3.78,z0,z1,.ceiling)
            for x in stride(from:x0+1.25,to:x1,by:2.6) {
                for z in stride(from:z0+1,to:z1,by:2.15) {
                    detail(x-0.61,x+0.61,3.52,3.56,z-0.125,z+0.125,.southGlow)
                }
            }
        }
        func glass(_ a: Float, _ b: Float, _ z: Float) {
            box(a,b,d,d+2.56,z-0.025,z+0.025,.clearPane)
            let n = Int(ceil((b-a)/1.65))
            for i in 0...n {
                let x = a+(b-a)*Float(i)/Float(n)
                detail(x-0.032,x+0.032,0.07,2.56,z-0.06,z+0.06,.steel)
            }
            for y: Float in [0.07,2.48] { detail(a,b,y,y+0.08,z-0.06,z+0.06,.steel) }
        }
        // One collision hull per display. Split each tier into cartons of
        // varying height, with a narrow label rail on the shelf edge.
        func display(_ a: Float, _ b: Float, _ z: Float, _ tiers: Int, _ base: Mat) {
            let h = 0.29+Float(tiers)*0.31
            shade((a+b)/2,z,(b-a)*0.72,0.92)
            solids.append(Solid(pts:rect(a,b,z-0.3,z+0.3),y0:d,y1:d+h))
            detail(a,b,0.07,0.29,z-0.29,z+0.29,base)
            for x in [a,b] { detail(x-0.025,x+0.025,0.12,h,z-0.28,z+0.28,base) }
            let n = Int((b-a)/0.32)
            for j in 0..<tiers {
                let y = 0.29+Float(j)*0.31
                detail(a,b,y,y+0.033,z-0.315,z+0.315,base)
                for i in 0..<n {
                    let x = a+Float(i)*(b-a)/Float(n)
                    let top = y+0.195+Float((i*3+7*j)%5)*0.021
                    detail(x+0.015,x+(b-a)/Float(n)-0.015,y+0.033,top,z-0.24,z+0.24,.shopStock)
                }
            }
        }
        // Continuous soffit over the west-side arcade, stopping below the truss.
        ceiling(50,137.5,8.15,21.15)
        detail(68,137.5,3.78,8.39,13,21.15,.wallPanel)
        for x: Float in [68,82,101,118] {
            box(x-0.09,x+0.09,d,d+3.56,13,21.15,.ivory)
        }
        box(68,137.5,d,d+3.56,21,21.16,.ivory)
        box(82,101,d,d+3.56,13,21,.wallPanel)
        overlay(rect(50,137.5,7.5,13),.hallStone,y:d+0.065,t:0.005)

        // Visitor & Business Center. Open counter, copy stations and dispatch desk.
        area("Visitor & Business Center","ビジター＆ビジネスセンター",1,rect(68,82,13,21),.tower)
        overlay(rect(68,82,13,21),.cedar,y:d+0.07,t:0.005)
        glass(68,71,13)
        glass(79,82,13)
        detail(68,82,2.56,3.56,12.92,13.3,.ivory)
        sign("ビジター＆ビジネスセンター",75,d+2.99,12.9,yaw:north,width:7.6,height:0.68)
        display(77.2,80.4,15.35,4,.ivory)
        shade(75,18.95,4.55,1.31)
        box(72,78,d,d+1.06,18.55,19.4,.wood)
        detail(71.94,78.06,1.06,1.11,18.5,19.45,.dark)
        for x: Float in [73,75,77] {
            detail(x-0.22,x+0.22,1.11,1.45,19,19.12,.dark)
            detail(x-0.19,x+0.19,0.35,0.84,18.53,18.55,.ivory)
        }
        for i in 0..<4 {
            let z = 14.6+Float(i)*1.55
            box(68.45,69.32,d,d+1.07,z-0.41,z+0.41,.ivory)
            detail(68.43,69.35,1.07,1.17,z-0.42,z+0.42,.dark)
            detail(68.48,69.16,1.17,1.3,z-0.33,z+0.33,.wallPanel)
            for y: Float in [0.36,0.6,0.84] { detail(69.32,69.34,y,y+0.028,z-0.25,z+0.25,.steel) }
            sign("COPY  "+String(i+1),68.11,d+1.78,z,yaw:east,width:0.8,height:0.34)
        }

        // Day Shop. Open sliding doors with sidelights, checkouts and shelving.
        area("Day Shop Entrance","デイショップ エントランス店",1,rect(101,118,13,21),.tower)
        overlay(rect(101,118,13,21),.southStone,y:d+0.07,t:0.005)
        glass(101,108,13)
        glass(111,118,13)
        detail(101,118,2.55,3.56,12.94,13.18,.stageMaple)
        detail(101,118,2.56,3.24,12.74,12.94,.southGlow)
        sign("Day Shop",109.5,d+2.9,12.72,yaw:north,width:17,height:0.68)
        for z: Float in [15.3,17.68,20.43] {
            display(102,107.4,z,5,.ivory)
            display(111.6,116.95,z,5,.ivory)
        }
        shade(109.5,20.05,3.25,1.32)
        box(107.6,111.4,d,d+1.02,19.62,20.48,.ivory)
        detail(107.54,111.46,1.02,1.08,19.56,20.54,.steel)
        for x: Float in [108.5,110.5] {
            detail(x-0.19,x+0.19,1.08,1.42,19.84,20.13,.dark)
            detail(x-0.16,x+0.16,1.22,1.39,19.83,19.84,.teal)
        }
        for x: Float in [112.5,113.13,113.76] {
            box(x-0.29,x+0.29,d,d+1.08,12.24,12.88,.wallPanel)
            detail(x-0.2,x+0.2,0.84,1,12.23,12.24,.dark)
        }
        display(105.4,107.18,12.52,3,.steel)

        // BREW. Suspended dark header over the timber counter and an
        // open seating bay at the North Concourse end.
        area("BREW","ブリュー",1,rect(118,137.5,10.4,21),.tower)
        overlay(rect(118,137.5,13,21),.southStone,y:d+0.07,t:0.005)
        box(118,127,d,d+3.56,15.5,15.72,.brick)
        shade(122.35,11.05,6.85,1.47)
        box(118,126.7,d,d+1.12,10.52,11.54,.cafeOak)
        detail(117.96,126.76,1.12,1.18,10.45,11.61,.dark)
        detail(118,126.75,2.79,3.18,10.36,10.8,.dark)
        for x: Float in [118.2,121,123.8,126.55] {
            detail(x-0.02,x+0.02,3.18,3.56,10.57,10.61,.steel)
            detail(x-0.93,x+0.93,2.28,3.08,15.4,15.5,.dark)
            for j in 0..<6 {
                let y = 2.38+Float(j)*0.102
                detail(x-0.77,x+0.44,y,y+0.017,15.39,15.4,.ivory)
            }
        }
        sign("BREW",122.38,d+2.987,10.34,yaw:north,width:2.5,height:0.37)
        // Espresso machine, stacks of cups, syrups and the lit work surface.
        box(118.15,126.9,d,d+1.03,14.55,15.48,.cafeOak)
        detail(118.15,126.9,1.03,1.09,14.55,15.48,.steel)
        detail(118.15,126.9,2.13,2.17,15.18,15.42,.southGlow)
        for i in 0..<14 {
            let x = 121.4+Float(i)*0.145
            let top = d+1.36+Float(i%3)*0.055
            columns(xs:[x],zs:[14.84],d+1.09,top,size:0.11,round:true,mat:i%2==0 ? .teal : .wood)
            columns(xs:[x],zs:[14.84],top,top+0.08,size:0.052,round:true,mat:.steel)
        }
        for x: Float in [122.05,122.18,122.31,122.44] {
            columns(xs:[x],zs:[11.29],d+1.18,d+1.46,size:0.11,round:true,mat:.ivory)
        }
        for x: Float in [119.35,121.1,124.82] {
            detail(x-0.32,x+0.32,1.18,1.58,10.97,11.49,.steel)
            detail(x-0.27,x+0.27,1.26,1.48,10.94,10.97,.dark)
        }
        for x: Float in [128.3,132.95,135.82] {
            for z: Float in [14.3,17,19.65] {
                shade(x,z,1.8,1.07)
                columns(xs:[x],zs:[z],d,d+0.76,size:0.13,round:true,mat:.steel)
                columns(xs:[x],zs:[z],d+0.76,d+0.82,size:0.91,round:true,mat:.cafeOak)
                for side: Float in [-1,1] {
                    let sx = x+side*0.78
                    box(sx-0.23,sx+0.23,d+0.46,d+0.53,z-0.23,z+0.23,.wood)
                    let back = sx+side*0.22
                    detail(back-0.035,back+0.035,0.53,0.96,z-0.23,z+0.23,.wood)
                    for leg in [sx-0.18,sx+0.18] {
                        for edge in [z-0.18,z+0.18] { detail(leg-0.022,leg+0.022,0.07,0.46,edge-0.022,edge+0.022,.dark) }
                    }
                }
            }
        }

        // Service Corner on the escalator side, with projecting sales carts.
        area("Service Corner","サービスコーナー",1,rect(67,77.6,-25.6,-17.6),.tower)
        ceiling(67,77.6,-25.6,-16.45)
        overlay(rect(67,77.6,-25.6,-17.6),.roomCarpet,y:d+0.07,t:0.005)
        box(67,77.6,d,d+3.56,-25.7,-25.5,.ivory)
        for x: Float in [67,77.6] { box(x-0.07,x+0.07,d,d+3.56,-25.6,-17.6,.clearPane) }
        glass(67,72,-17.6)
        box(74.8,77.6,d,d+2.56,-17.7,-17.55,.wallPanel)
        detail(67,77.6,2.56,3.56,-17.7,-17.55,.ivory)
        sign("サービスコーナー",76.2,d+2.08,-17.52,yaw:south,width:2.48,height:0.55)
        for z: Float in [-24.97,-21.9] {
            display(67.55,72.18,z,5,.stageMaple)
            display(74.65,77.05,z,4,.stageMaple)
        }
        for x: Float in [69.2,71.1,75.65,77.55] {
            shade(x,-14.77,1.48,1.16)
            box(x-0.85,x+0.85,d+0.15,d+0.75,-15.15,-14.4,.red)
            detail(x-0.9,x+0.9,0.75,0.81,-15.2,-14.35,.ivory)
            for sx in [x-0.73,x+0.73] { detail(sx-0.05,sx+0.05,0.07,0.15,-15.1,-14.45,.dark) }
            for i in 0..<5 {
                let a = x-0.79+Float(i)*0.32
                let h = 0.97+0.05*Float((i+Int(x))%4)
                detail(a,a+0.298,0.81,h,-15.12,-14.42,.shopStock)
            }
        }
    }

    // North Concourse. Longitudinal t points from Restaurant Street to
    // the East bridge. The inside edge of the stair void stays unobstructed.
    private func northConcourse() {
        let d = World.deck
        let along = simd_normalize(P2(1,-1)), across = P2(-along.y,along.x)
        func point(_ t:Float,_ w:Float) -> P2 { P2(109,-55)+along*t+across*w }
        func v(_ t:Float,_ w:Float,_ y:Float) -> V3 {
            let p = point(t,w)
            return V3(p.x,y,p.y)
        }
        func strip(_ a:Float,_ b:Float,_ l:Float,_ r:Float) -> [P2] {
            [point(a,l),point(b,l),point(b,r),point(a,r)]
        }
        func beam(_ a:V3,_ b:V3,_ width:Float,_ height:Float,_ mat:Mat) {
            beams.append(Beam(p0:a,p1:b,width:width,height:height,mat:mat))
        }
        func light(_ t:Float,_ w:Float,_ y:Float) {
            let p = point(t,w)
            let rim = (0..<16).map { i -> P2 in
                let a = Float(i)*Float.pi/8
                return p+P2(cos(a),sin(a))*0.175
            }
            prism(rim,y-0.085,y-0.049,.steel,solid:false)
            prism(rim,y-0.096,y-0.085,.light,solid:false)
        }
        func mullion(_ p:P2,_ lo:Float,_ hi:Float,_ r:Float) {
            box(p.x-r,p.x+r,lo,hi,p.y-r,p.y+r,.steel,solid:false)
        }
        func bench(_ t:Float,_ w:Float) {
            prism(strip(t-1.95,t+1.95,w-0.29,w+0.29),d+0.45,d+0.54,.dark)
            for i in -2...2 {
                let x = t+Float(i)*0.77
                prism(strip(x-0.374,x+0.374,w-0.28,w+0.28),d+0.54,d+0.56,.rail,solid:false)
            }
            for a in [t-1.81,t+1.81] {
                prism(strip(a-0.14,a+0.14,w-0.28,w+0.28),d,d+0.45,.dark,solid:false)
            }
            for n in -2...2 {
                let p = point(t+Float(n)*0.75,w)
                overlay(rect(p.x-0.83,p.x+0.83,p.y-0.83,p.y+0.83),.columnShade,y:d+0.074,t:0.004)
            }
        }
        area("North Concourse","北コンコース",1,strip(2,56,-0.1,37.8),.tower)
        // Split each structural bay about a high corner. The stepped side
        // of the fold exposes a triangular clerestory above the window aisle.
        let inner:Float = 10.25, ridge:Float = 26.6, outer:Float = 38.25
        let pitch:Float = 13.5
        let low:Float = 11.55, high:Float = 13.96
        // Cut the original roof at the two end frames. Intersect each
        // frame with the existing outline in plan rather than projecting a
        // rectangular cap through the high windows.
        func edge(_ a:P2,_ b:P2,_ t:Float) -> P2 {
            let f = simd_dot(point(t,0)-a,along)/simd_dot(b-a,along)
            return a+(b-a)*f
        }
        let l0 = P2(109,-55), l1 = P2(149,-96), r0 = P2(137,-29.5), r1 = P2(183,-76)
        prism([P2(95,-26),P2(109,-41),l0,edge(l0,l1,2),edge(r0,r1,2),r0],14,14.4,.roof,solid:false)
        prism([edge(l0,l1,56),l1,P2(165,-95),r1,edge(r0,r1,56)],14,14.4,.roof,solid:false)
        // Close the short stretches of curtain wall under the two flat end caps.
        wall(l0,edge(l0,l1,2),9.62,14,.glass)
        wall(edge(l0,l1,56),l1,9.62,14,.glass)
        wall(r0,edge(r0,P2(163,-55),2),11.5,14,.glass)
        wall(edge(P2(163,-55),P2(181,-73),56),P2(181,-73),11.45,14,.glass)
        for t:Float in [2,56] {
            wall(point(t,-0.69),point(t,inner),9.57,14.15,.wallPanel,t:0.09)
            wall(point(t,inner),point(t,ridge),low,14.15,.northGlass,t:0.09)
            let a = v(t,ridge,10.04), b = v(t,outer,11.42)
            let c = v(t,outer,14.15), e = v(t,ridge,14.15)
            northPanels.append((a,b,c,.concourseRoof))
            northPanels.append((a,c,e,.concourseRoof))
        }
        for i in 0..<4 {
            let a = 2+Float(i)*pitch, b = a+pitch
            let left = v(a,inner,low), far = v(b,inner,low)
            let front = v(a,ridge,low), peak = v(b,ridge,high)
            let rear = v(b,ridge,low)
            northPanels.append((left,front,peak,.concourseRoof))
            northPanels.append((left,peak,far,.concourseRoof))
            northPanels.append((far,peak,rear,.northGlass))
            northPanels.append((front,peak,rear,.northGlass))
            // Box ribs project below the folded liner. Ties meet the low chord.
            let down = V3(0,0.23,0)
            beam(left-down,peak-down,0.39,0.31,.wallPanel)
            beam(left-down,front-down,0.34,0.27,.rail)
            beam(front-down,peak-down,0.31,0.32,.wallPanel)
            beam(far-down,peak-down,0.32,0.31,.wallPanel)
            beam(left,front,0.32,0.33,.steel)
            beam(v(a,inner,low-0.32),v(a,inner,low),0.11,0.11,.portalRod)
            beam(v(b,ridge,low-0.32),rear,0.11,0.11,.portalRod)
            beam(v(a,inner,low-0.32),v(b,ridge,low-0.32),0.052,0.052,.portalRod)
            // Recessed channels along the folded beam. Short sleeves and
            // clevises connect the diagonal tension rod to each end plate.
            beam(v(a,inner,low-0.05),v(a,ridge,low-0.05),0.38,0.045,.shellMetal)
            beam(v(a,inner,low-0.106),v(a,ridge,low-0.106),0.16,0.047,.steel)
            let startTie = v(a,inner,low-0.32), finishTie = v(b,ridge,low-0.32)
            let tie = simd_normalize(finishTie-startTie)
            for side:Float in [-1,1] {
                let anchor = side>0 ? startTie : finishTie
                beam(anchor,anchor+tie*(side*0.26),0.19,0.19,.portalRod)
                beam(anchor+tie*(side*0.26),anchor+tie*(side*0.81),0.086,0.086,.portalRod)
            }
            let mid = (startTie+finishTie)/2
            beam(mid-tie*0.37,mid+tie*0.37,0.098,0.098,.portalRod)
            for j in 1..<9 {
                let f = Float(j)/9
                let h = low+(high-low)*f
                mullion(point(a+pitch*f,ridge),low,h,0.039)
                mullion(point(b,inner+(ridge-inner)*f),low,h,0.039)
            }
            for j in 0..<6 {
                let f = (Float(j)+0.5)/6
                let w = inner+(ridge-inner)*f
                light(a+0.94,w,low+(high-low)*min(f,0.94/pitch))
                if j>0 { light(a+pitch*f,inner+0.75,low+(high-low)*min(f,0.75/(ridge-inner))) }
                light(a+pitch*f,7.4,9.36)
            }
            // The low aisle has a continuous vent band with paired round outlets.
            for j in 0..<3 {
                let t = a+2.25+Float(j)*4.5
                for x in [t-0.29,t+0.29] {
                    airOutlets.append((v(x,inner+0.07,9.71),across,0.17))
                }
            }
        }
        // The lower roof rises toward the curtain wall. Stop at the bridge
        // opening, where the existing bridge roof takes over.
        let e0 = v(2,ridge,10.04), e1 = v(56,ridge,10.04)
        let e2 = v(56,outer,11.42), e3 = v(2,outer,11.42)
        northPanels.append((e0,e1,e2,.concourseRoof))
        northPanels.append((e0,e2,e3,.concourseRoof))
        // Stepped fascia at the window aisle. The transparent section is
        // above this sill, between the low chord and the sloping roof.
        prism(strip(2,56,ridge-0.12,ridge+0.28),10.04,low,.wallPanel,solid:false)
        for y:Float in [10.24,10.68,11.12] {
            beam(v(2,ridge-0.13,y),v(56,ridge-0.13,y),0.045,0.035,.steel)
        }
        beam(v(2,ridge-0.21,10.04),v(56,ridge-0.21,10.04),0.38,0.16,.canopy)
        beam(v(2,ridge-0.16,low-0.16),v(56,ridge-0.16,low-0.16),0.45,0.17,.canopy)
        for y in [Float(10.02),low-0.16] {
            beam(v(2,ridge,y),v(56,ridge,y),0.34,0.22,.wallPanel)
        }
        for j in 0...36 {
            let t = 2+Float(j)*1.5
            beam(v(t,ridge-0.13,10.22),v(t,ridge-0.13,low-0.16),0.014,0.014,.portalRod)
            if j%3 == 0 {
                for w:Float in [28.5,34.5] { light(t,w,10.04+(w-ridge)*1.38/(outer-ridge)) }
            }
        }
        for t:Float in [2,15.5,29,42.5,56] {
            let p = point(t,inner)
            let drum = (0..<32).map { j -> P2 in
                let a = Float(j) * .pi / 16
                return p+P2(cos(a),sin(a))*0.57
            }
            prism(drum,d,d+0.14,.steel)
            prism(drum,d+0.14,9.45,.wallPanel)
            columns(xs:[p.x],zs:[p.y],9.45,low,size:0.48,round:true,mat:.wallPanel)
            overlay(rect(p.x-1.1,p.x+1.1,p.y-1.1,p.y+1.1),.columnShade,y:d+0.074,t:0.004)
            beam(v(t,ridge,9.88),v(t,outer,11.26),0.21,0.19,.wallPanel)
        }
        prism(strip(2,56,-0.7,inner),9.36,9.62,.ceiling,solid:false)
        prism(strip(2,56,inner-0.4,inner+0.05),9.48,9.95,.steel,solid:false)
        prism(strip(2,56,inner-0.3,inner),9.95,11.08,.wallPanel,solid:false)
        for j in 0..<27 {
            let t = 2+Float(j)*2
            let bottom = v(t,inner+0.008,9.95)
            beam(bottom,v(t,inner+0.008,11.08),0.016,0.016,.portalRod)
            beam(bottom,v(t+2,inner+0.008,11.08),0.018,0.018,.steel)
        }
        for y:Float in [9.42,9.93,11.05] {
            beam(v(2,inner+0.04,y),v(56,inner+0.04,y),0.16,0.047,.rail)
        }
        wall(point(2,inner),point(56,inner),11.08,low,.northGlass,t:0.08)
        for j in 0...27 { mullion(point(2+Float(j)*2,inner),11.08,low,0.04) }

        // Full-height glazing and seating facing the exhibition approach.
        let start = P2(137,-29.5), finish = P2(163,-55)
        // Three paired exits on the bridge side. Distances along this wall
        // use its own axis, which differs slightly from the structural grid.
        let exits:[Float] = [12,20,28]
        let wallAxis = simd_normalize(finish-start)
        wall(start,finish,d,11.5,.clearPane,doors:exits.map { Door($0-1.77,1.84,2.42) },t:0.085)
        for t in exits {
            let centre = start+wallAxis*(t-1.77)
            for side:Float in [-1,1] {
                let hinge = centre+wallAxis*(side*0.92)
                mullion(hinge,d,d+2.5,0.088)
                // Leaves held open on the aisle side, as drawn on sheet 2.
                let tip = hinge-across*0.88
                wall(hinge,tip,d,d+2.4,.clearPane,t:0.05)
                mullion(tip,d,d+2.4,0.054)
                for h:Float in [0.13,1.04,2.36] {
                    beam(V3(hinge.x,d+h,hinge.y),V3(tip.x,d+h,tip.y),0.075,0.08,.rail)
                }
            }
            let w = simd_dot(centre-l0,across)
            beam(v(t-1,w,d+2.46),v(t+1,w,d+2.46),0.15,0.095,.steel)
        }
        northOuterStair()

        for j in 0...24 {
            let p = start+(finish-start)*(Float(j)/24)
            if exits.contains(where:{ abs($0-1.77-simd_distance(p,start)) < 0.95 }) { continue }
            mullion(p,d,11.52,j%6 == 0 ? 0.095 : 0.045)
            if j%6 == 0 {
                let t = simd_dot(p-l0,along), w = simd_dot(p-l0,across)
                prism(strip(t-0.25,t+0.25,w-0.34,w+0.02),d,11.45,.wallPanel)
                prism(strip(t-0.28,t+0.28,w-0.38,w+0.03),d,d+0.39,.dark)
            }
        }
        for y:Float in [8.85,11.36] {
            beam(V3(start.x,y,start.y),V3(finish.x,y,finish.y),0.12,0.1,.steel)
        }
        // Window-side lockers beside the junction with the Entrance Hall.
        // Door leaves are a little wider than the 360 mm clear openings.
        hallLockers(point(2.54,36.87),along,14)
        for t:Float in [15.7,24,34] { bench(t,36.85) }
        for t:Float in [19,27,35,43,51] { bench(t,1.1) }
        // Recessed display cases and backlit wall along the restaurant side.
        prism(strip(14,54,-0.1,0.16),d,d+3.78,.wallPanel)
        concourseCases(origin:point(14,0.16),yaw:.pi/4,length:40,isNorth:true)

        // Direction boards face the incoming stream before the right turn.
        func board(_ t:Float,_ w:Float,_ width:Float,_ title:String,_ back:String) {
            let lo = w-width/2, hi = w+width/2
            beam(v(t,lo,8.54),v(t,hi,8.54),0.19,1.08,.dark)
            for off in [lo+0.61,hi-0.61] {
                let phase = (t-2).truncatingRemainder(dividingBy:pitch)/pitch
                let roof = off > ridge ? 10.04+(off-ridge)*1.38/(outer-ridge) : low+(high-low)*min(phase,(off-inner)/(ridge-inner))
                mullion(point(t,off),9.62,roof+0.03,0.023)
            }
            let a = point(t-0.12,w), b = point(t+0.12,w)
            sign(title,a.x,9.08,a.y,yaw: -.pi/4,width:width,height:1.07)
            sign(back,b.x,9.08,b.y,yaw:3 * .pi/4,width:width,height:1.07)
        }
        board(35.5,19,10.2,"東展示棟   East Halls 1–8   ↗","↖   レストラン街   Restaurant Street 1F")
        board(49,31.3,7.1,"東展示棟   East Halls   →","↑   会議棟・西展示棟   Tower / West Halls")
    }

    // Facility plans 1F / 2F. Two parallel upper flights return at the
    // bridge. The lower pair continues along the curved service frontage.
    private func northOuterStair() {
        let p = streetPoint, d = World.deck
        func slab(_ a:Float,_ b:Float,_ u:Float,_ w:Float,_ y:Float) {
            let poly = [p(a,u),p(b,u),p(b,w),p(a,w)]
            floor(poly,y:y,.slab,thickness:0.36,rail:false)
            overlay(poly,.concrete,y:y,t:0.027)
        }
        func guardWall(_ a:P2,_ b:P2,_ y:Float) {
            wall(a,b,y-0.36,y+1.04,.wallPanel,t:0.16)
            wall(a,b,y+1.04,y+1.11,.rail,t:0.2)
            wall(a,b,y+0.14,y+0.2,.steel,t:0.17)
        }
        for level in 0...1 {
            area("North Exterior Stair","北コンコース外階段",level,[p(9,38.2),p(39,38.2),p(39,50),p(9,50)],.tower,label:level==1)
        }
        // The standard stair builder adds visible handrails. Add solid
        // boundaries below them, leaving both ends free for turning.
        func edge(_ a:Float,_ b:Float,_ w:Float,_ h:Float) {
            let poly = [p(a,w-0.05),p(b,w-0.05),p(b,w+0.05),p(a,w+0.05)]
            solids.append(Solid(pts:Poly.normalized(poly),y0:0,y1:h+1))
        }
        for w:Float in [38.3,42.35,46.4] { edge(31.7,35.6,w,d) }
        for w:Float in [46.4,49.6] {
            edge(19,22,w,1.4)
            edge(23.6,26.6,w,2.8)
        }
        slab(9,31.7,37.72,46.4,d)
        guardWall(p(9,37.8),p(9,46.4),d)
        guardWall(p(9,46.4),p(31.7,46.4),d)
        stairs(from:p(31.7,40.3),to:p(35.6,40.3),width:4,y0:d,y1:4.2,nosingDepth:0.025)
        slab(35.6,38.4,38.3,46.4,4.2)
        stairs(from:p(35.6,44.4),to:p(31.7,44.4),width:4,y0:4.2,y1:2.8,nosingDepth:0.025)
        guardWall(p(35.6,38.3),p(38.4,38.3),4.2)
        guardWall(p(38.4,38.3),p(38.4,46.4),4.2)
        guardWall(p(35.6,46.4),p(38.4,46.4),4.2)
        guardWall(p(31.7,42.3),p(31.7,46.4),d)
        // Retain the lower return under the upper deck edge only where
        // headroom allows. Both horizontal landings are independent solids.
        slab(28.8,31.7,42.4,46.4,2.8)
        slab(26.6,31.7,46.4,49.6,2.8)
        guardWall(p(28.8,42.4),p(31.7,42.4),2.8)
        guardWall(p(28.8,42.4),p(28.8,46.4),2.8)
        guardWall(p(26.6,46.4),p(28.8,46.4),2.8)
        guardWall(p(26.6,49.6),p(31.7,49.6),2.8)
        guardWall(p(31.7,46.4),p(31.7,49.6),2.8)
        stairs(from:p(26.6,48),to:p(23.6,48),width:3.2,y0:2.8,y1:1.4,nosingDepth:0.025)
        slab(22,23.6,46.4,49.6,1.4)
        for w:Float in [46.4,49.6] { guardWall(p(22,w),p(23.6,w),1.4) }
        stairs(from:p(22,48),to:p(19,48),width:3.2,y0:1.4,y1:0,nosingDepth:0.025)
        slab(12,19,46.4,49.6,0)
        // Carry the return landings on the service block beneath.
        func base(_ a:Float,_ b:Float,_ u:Float,_ w:Float,_ top:Float) {
            prism([p(a,u),p(b,u),p(b,w),p(a,w)],0,top-0.36,.wallPanel)
        }
        base(35.6,38.4,38.3,46.4,4.2)
        base(28.8,31.7,42.4,46.4,2.8)
        base(26.6,31.7,46.4,49.6,2.8)
        base(22,23.6,46.4,49.6,1.4)
        base(28.65,31.65,38.19,42.1,d)
        // Enclose the service rooms against the restaurant backs.
        for (a,b) in [(p(14.7,42),p(14.7,46.3)),(p(14.7,46.3),p(28.75,46.3)),
                      (p(28.75,46.3),p(28.75,42.2)),(p(28.75,42.2),p(31.6,42.2)),
                      (p(31.6,42.2),p(31.6,38.1))] {
            wall(a,b,0,d-0.36,.wallPanel,t:0.16)
        }
    }

    // Locker modules with an aisle-facing payment panel. The tangent runs
    // left to right across each unit, with the case behind the doors.
    private func hallLockers(_ start:P2,_ tangent:P2,_ count:Int) {
        let d = World.deck, depthAxis = P2(-tangent.y,tangent.x)
        let width = Float(count)*0.4+0.37
        func point(_ x:Float,_ z:Float) -> P2 { start+tangent*x+depthAxis*z }
        func strip(_ a:Float,_ b:Float,_ u:Float,_ v:Float) -> [P2] {
            [point(a,u),point(b,u),point(b,v),point(a,v)]
        }
        let front:Float = 0
        func cabinet(_ a:Float,_ b:Float,_ z:Float,_ depth:Float,_ h:Float,_ height:Float,_ mat:Mat) {
            prism(strip(a,b,z,z+depth),d+h,d+h+height,mat,solid:false)
        }
        prism(strip(0,width,front,front+0.64),d,d+1.91,.steel)
        cabinet(0,width,front-0.04,0.69,1.91,0.055,.ivory)
        cabinet(0,width,front-0.015,0.04,0.073,0.115,.dark)
        for i in 0..<count {
            let t = Float(i)*0.40+(i<count/2 ? 0 : 0.37)
            let rows = i<count/3 ? 2 : (i<count*3/4 ? 3 : 5)
            let height:Float = 1.72/Float(rows)
            for j in 0..<rows {
                let base = 0.185+Float(j)*height
                let h = base+height*0.63
                cabinet(t+0.006,t+0.394,front-0.033,0.036,base,height-0.009,.ivory)
                cabinet(t+0.317,t+0.38,front-0.046,0.016,h-0.053,0.107,.dark)
                cabinet(t+0.331,t+0.367,front-0.052,0.008,h+0.016,0.022,.crownGreen)
                cabinet(t+0.333,t+0.364,front-0.082,0.034,h-0.036,0.04,.rail)
                cabinet(t+0.214,t+0.299,front-0.04,0.01,h+0.008,0.026,.steel)
            }
        }
        let kiosk = Float(count/2)*0.4
        cabinet(kiosk,kiosk+0.37,front-0.048,0.05,0.175,1.74,.dark)
        cabinet(kiosk+0.04,kiosk+0.33,front-0.065,0.019,1.21,0.25,.eastDisplay)
        cabinet(kiosk+0.06,kiosk+0.30,front-0.083,0.04,0.86,0.09,.rail)
        let label = point(kiosk+0.185,front-0.07)
        sign("コインロッカー  Lockers",label.x,d+1.77,label.y,yaw:atan2(-depthAxis.x,-depthAxis.y),width:0.35,height:0.08)
    }

    // The plan's two rows of square piers follow the round columns under
    // the gable. The last bay turns 45 degrees toward the East Halls.
    private func hallJunction() {
        let d = World.deck, soffit:Float = 9.38
        let xs:[Float] = [102.3,111.1,119.9,128.7]
        for z:Float in [-21.68,-28.75] {
            for x in xs where z > -28 || x > 103 {
                overlay(rect(x-1.23,x+1.23,z-1.23,z+1.23),.columnShade,y:d+0.074,t:0.004)
                box(x-0.45,x+0.45,d,d+0.2,z-0.45,z+0.45,.steel)
                box(x-0.414,x+0.414,d+0.2,soffit,z-0.414,z+0.414,.wallPanel)
                for y in [d+0.22,d+2.7,soffit-0.21] {
                    box(x-0.42,x+0.42,y,y+0.024,z-0.42,z+0.42,.rail,solid:false)
                }
            }
            box(101.15,137.1,soffit-0.18,soffit,z-0.5,z+0.5,.wallPanel,solid:false)
        }
        box(101.15,137.5,soffit,soffit+0.25,-29.5,-16.1,.ceiling,solid:false)
        for i in 0..<16 {
            let x = 101.15+Float(i)*2.2
            box(x,x+0.02,soffit-0.01,soffit,-29.5,-16.1,.steel,solid:false)
            for z:Float in [-27.1,-23.7,-18.85] {
                let cx = x+1.1
                columns(xs:[cx],zs:[z],soffit-0.041,soffit,size:0.29,round:true,mat:.rail)
                columns(xs:[cx],zs:[z],soffit-0.05,soffit-0.04,size:0.224,round:true,mat:.southGlow)
            }
        }
        for z:Float in [-28.2,-26,-23.8,-21.6,-19.4,-17.2] {
            box(101.15,136.35,soffit-0.012,soffit,z,z+0.02,.steel,solid:false)
        }
        func island(_ centre:P2,_ axis:P2,_ count:Int) {
            let half = Float(count)*0.2+0.185
            let corner = axis*half+P2(-axis.y,axis.x)*0.64
            hallLockers(centre-corner,axis,count)
            hallLockers(centre+corner,-axis,count)
        }
        island(P2(115.5,-22.18),P2(1,0),10)
        island(P2(132.87,-24.65),simd_normalize(P2(1,-1)),20)
        // Paired triangular wall returns and a recessed diagonal display.
        let corner = pts(130.7,-15.81,130.7,-20.14,134.98,-24.42,135.7,-24.42,135.7,-15.81)
        prism(corner,d,soffit,.wallPanel)
        prism(corner,d,d+0.18,.steel,solid:false)
        let a = P2(130.66,-20.18), b = P2(134.88,-24.4)
        wall(a,b,d+0.63,d+2.88,.steel,t:0.06)
        for j in 0..<4 {
            let v = a+(b-a)*Float(j)/4-P2(0.03,0.03)
            wall(v+P2(0.034,-0.034),v+P2(1.02,-1.02),d+0.7,d+2.81,.eastDisplay,t:0.04)
        }
        // End stair and shaft enclosure beyond the glazed hall line.
        box(137.5,144.9,0,14,-29.5,-23.6,.wallPanel)
        box(137.5,144.9,14,14.4,-29.5,-23.6,.roof,solid:false)
        box(137.44,137.5,d,d+0.18,-29.5,-23.6,.steel,solid:false)
        box(137.4,137.5,d,d+2.52,-26.88,-25.18,.rail)
        box(137.37,137.4,d+0.09,d+2.45,-26.8,-25.26,.wallPanel)
        box(137.34,137.37,d+0.94,d+1.12,-26.63,-26.48,.dark)
        // Wayfinding is visible above the islands from either aisle.
        func panel(_ x:Float,_ z:Float,_ width:Float,_ front:String,_ reverse:String) {
            let base = soffit-1.1
            box(x-width/2,x+width/2,base,base+0.73,z-0.085,z+0.085,.dark,solid:false)
            for post in [x-width/2+0.26,x+width/2-0.26] {
                box(post-0.021,post+0.021,base+0.73,soffit,z-0.021,z+0.021,.rail,solid:false)
            }
            sign(front,x,base+0.365,z+0.096,yaw:south,width:width,height:0.72)
            sign(reverse,x,base+0.365,z-0.096,yaw:north,width:width,height:0.72)
        }
        panel(115.5,-22.18,4.3,"コインロッカー  Lockers","コインロッカー  Lockers")
        panel(124.3,-27.1,7.1,"東展示棟  East Halls  ↗","↑  エントランスホール  Entrance Hall")
        panel(106.7,-27.1,6.92,"レストラン街  Restaurant Street  ↗","会議棟  Conference Tower  →")
    }

    // The end of the Entrance Hall is recessed between the two stair
    // enclosures. The 2F plan puts a return door at each end of the glass.
    private func hallEnd() {
        let d = World.deck, front:Float = 141.9, edge:Float = 146.85
        let axis:Float = -4.15
        let wing = pts(137.5,-23.6,144.6,-23.6,144.6,-22.85,edge,-22.85,
                       edge,14.55,144.6,14.55,144.6,15.3,137.5,15.3,
                       137.5,7.5,front,7.5,front,-15.8,137.5,-15.8)
        area("Hall End Terrace","ホール奥テラス",1,wing,.tower)
        area("Entrance Hall","エントランスホール",1,rect(140.5,front,-15.8,7.5),.tower,label:false)
        floor(rect(140.5,front,-15.8,7.5),y:d,.slab,rail:false)
        floor(rect(front,edge,-22.85,14.55),y:d,.slab,rail:false)
        for (lo,hi) in [(Float(-23.6),Float(-15.8)),(7.5,15.3)] {
            floor(rect(140.5,front,lo,hi),y:d,.slab,rail:false)
        }
        floor(rect(front,144.5,-23.6,-22.85),y:d,.slab,rail:false)
        floor(rect(front,144.5,14.55,15.3),y:d,.slab,rail:false)
        overlay(wing,.concrete,y:d+0.071,t:0.013)
        wallZ(x:front,-15.8,7.5,d,14,.clearPane,t:0.105)
        for z:Float in [-15.8,7.5] {
            wallX(z:z,137.5,front,d,14,.clearPane,t:0.105)
            for i in 0...4 {
                let x = 137.5+Float(i)*1.1
                box(x-0.046,x+0.046,d,14,z-0.08,z+0.08,.steel,solid:false)
            }
            for h:Float in [d+0.22,8.25,10.88,13.51] {
                box(137.5,front,h-0.04,h+0.04,z-0.085,z+0.085,.rail,solid:false)
            }
        }
        for i in -1...1 {
            let z = axis+Float(i)*7.77
            let top:Float = i==0 ? 19.86 : 15.92
            columns(xs:[front],zs:[z],d,d+0.24,size:1.02,round:true,mat:.rail)
            columns(xs:[front],zs:[z],d+0.24,9.48,size:i==0 ? 0.89 : 1.11,round:true,mat:.wallPanel)
            columns(xs:[front],zs:[z],9.48,top,size:0.46,round:true,mat:.steel)
        }
        // Side lights and open return doors. The central glass stays fixed.
        for (lo,hi,z) in [(Float(-23.6),Float(-15.8),Float(-18.55)),(7.5,15.3,10.25)] {
            wallZ(x:137.5,lo,hi,d,14,.clearPane,doors:[Door(z,1.45,2.45)],t:0.105)
            for v in [lo,z-0.76,z+0.76,hi,(hi+z+0.76)/2] {
                box(137.42,137.58,d,14,v-0.046,v+0.046,.steel,solid:false)
            }
            for h:Float in [d+2.5,9.35,11.55,13.65] {
                box(137.41,137.59,h-0.055,h+0.055,lo,hi,.steel,solid:false)
            }
            let hinge = z+0.72
            wallX(z:hinge,137.5,138.89,d,d+2.42,.clearPane,t:0.065)
            for h:Float in [d+0.15,d+1.03,d+2.38] {
                box(137.5,138.9,h-0.045,h+0.045,hinge-0.06,hinge+0.06,.rail,solid:false)
            }
            box(138.84,138.93,d,d+2.42,hinge-0.05,hinge+0.05,.steel,solid:false)
            box(137.38,137.62,d+2.53,d+2.7,z-0.31,z+0.31,.crownGreen,solid:false)
        }
        // A matching second core fills the space behind the cafe.
        box(137.5,144.9,0,14,15.3,21.5,.wallPanel)
        box(137.5,144.9,14,14.4,15.3,21.5,.roof,solid:false)
        for z:Float in [-23.6,15.3] {
            let side:Float = z<0 ? 1 : -1
            let f = z+side*0.045
            box(138.89,140.32,d,d+2.42,f-0.04,f+0.04,.steel,solid:false)
            box(138.98,140.23,d+0.09,d+2.34,f-0.054,f+0.054,.wallPanel,solid:false)
            box(139.16,139.34,d+0.97,d+1.04,f-0.09,f+0.09,.rail,solid:false)
            wall(P2(144.5,z),P2(144.5,z+side*0.75),d-0.6,d+1.12,.wallPanel,t:0.14)
            wallX(z:z+side*0.75,144.5,edge,d-0.6,d+1.12,.wallPanel,t:0.14)
        }
        // Continuous sill, capped parapet and expansion joints.
        wallZ(x:edge,-22.85,14.55,d-0.8,d+1.07,.wallPanel,t:0.18)
        wallZ(x:edge,-22.85,14.55,d+1.07,d+1.16,.rail,t:0.22)
        for i in 0...17 {
            let z = -22.85+Float(i)*2.2
            box(edge-0.104,edge+0.104,d-0.78,d+1.07,z-0.011,z+0.011,.steel,solid:false)
            if i>0 && i<17 {
                box(front+0.08,edge-0.09,d+0.084,d+0.087,z-0.009,z+0.009,.steel,solid:false)
            }
        }
        box(edge-0.42,edge-0.24,d+0.084,d+0.09,-22.83,14.53,.steel,solid:false)
        // Exposed edge beams and two bearing lines beneath the overhang.
        for z:Float in [-15.8,-4.15,11.25] {
            box(140.5,edge,d-1.08,d-0.8,z-0.25,z+0.25,.concrete,solid:false)
            columns(xs:[144.6],zs:[z],0,d-1.08,size:0.84,round:true,mat:.concrete)
        }
    }

    // 1F plan under the Entrance Hall. Rounded curb lines on this sheet
    // were captured as walls in the generic room data. Model this bay
    // separately so the lane can turn under the hall and pass the island.
    private func hallServiceDrive() {
        let d = World.deck
        floor(rect(103.07,140.5,-4.5,21.5),y:d,.slab,thickness:1.2,rail:false)
        box(103,103.26,0,4.4,-4.5,21.5,.wallPanel)
        box(103.2,140.5,0,4.4,-4.51,-3.3,.wallPanel)
        box(140.5,145.13,0,4.8,-23.65,-3.32,.wallPanel)
        box(103.1,109.6,0,4.4,10.7,21.5,.wallPanel)
        let south = pts(126.35,21.36,126.35,13.33,129.98,13.33,129.98,12.23,
                        133.72,12.23,133.72,13.33,136.05,13.33,136.05,15.08,
                        137.55,15.08,137.55,21.36)
        prism(south,0,4.4,.wallPanel)
        // The lower face of the southern enclosure steps back from the drive.
        box(137.5,143.1,0,4.8,15.08,15.31,.wallPanel)
        box(143.1,144.9,0,4.8,14.4,15.31,.concrete)
        func arc(_ x:Float,_ z:Float,_ r:Float,_ start:Float,_ end:Float) -> [P2] {
            (0...10).map { i in
                let a = (start+(end-start)*Float(i)/10)*Float.pi/180
                return P2(x+r*cos(a),z+r*sin(a))
            }
        }
        func trace(_ line:[P2],_ width:Float,_ y:Float,_ mat:Mat) {
            ribbons.append(Ribbon(line:line,width:width,y:y,thickness:0,mat:mat))
        }
        func island(_ poly:[P2]) {
            prism(poly,0.035,0.158,.paving)
            trace(poly+[poly[0]],0.185,0.16,.concrete)
        }
        // Paving follows the diagonal entry at the foot of the exterior
        // stair, both curved returns and the approach under the West road.
        var lane = [P2(103.1,55),P2(103.1,24)]
        lane += arc(105.3,24,2.2,180,270).dropFirst()
        lane += arc(109.3,19.6,2.2,90,0)
        lane += arc(114.05,1.15,2.55,180,270)
        lane += arc(142.6,-3.95,2.55,90,0)
        lane += [P2(145.15,-30),P2(152.3,-37.15),P2(159.3,-30.15),P2(151,-21.85)]
        lane += arc(145.15,6.05,5.85,0,90)
        lane += arc(127.04,14.1,2.2,-90,-180)
        lane += arc(126.84,20.75,2,180,90)
        lane += [P2(145,22.75),P2(150,24.35),P2(147.4,32.35),P2(131.2,31.9),
                 P2(132.4,43.4),P2(132.4,55)]
        overlay(lane,.terminalRoad,y:0.032,t:0.014)
        overlay(rect(98.62,132.4,55,196.5),.terminalRoad,y:0.032,t:0.014)
        var inner = arc(114.05,1.15,2.55,180,270)
        inner += arc(142.6,-3.95,2.55,90,0)
        inner += [P2(145.15,-23.6),P2(144.96,-23.6),P2(144.96,-3.29),
                  P2(103.23,-3.29),P2(103.23,10.65),P2(109.6,10.65),P2(109.6,19.6),P2(111.5,19.6)]
        island(inner)
        var outer = arc(127.04,14.1,2.2,-90,-180)
        outer += arc(126.84,20.75,2,180,90)
        outer += [P2(145,22.75),P2(145,14.38),P2(143,14.38),P2(143,14.95),P2(136.1,14.95),
                  P2(136.1,13.27),P2(133.77,13.27),P2(133.77,12.14),P2(129.94,12.14),
                  P2(129.94,13.27),P2(126.4,13.27)]
        island(outer)
        var median = arc(117.95,13.78,0.98,180,360)
        median += arc(117.95,20.98,0.98,0,180)
        island(median)
        for (x,z) in [(Float(117.95),Float(13.94)),(117.95,20.77),(109.48,7.96),(142.61,13.86)] {
            box(x-0.44,x+0.44,0,4.42,z-0.44,z+0.44,.concrete)
            box(x-0.46,x+0.46,0,0.47,z-0.46,z+0.46,.dark,solid:false)
            for y:Float in [0.72,1.07] {
                box(x-0.455,x+0.455,y,y+0.13,z-0.455,z+0.455,.safetyYellow,solid:false)
            }
        }
        // The outer road flares at the end of the deck and rejoins the
        // straight approach by the West Hall ramp.
        var bend = [P2(154.9,-25.75),P2(151,-21.85)]
        bend += arc(145.15,6.05,5.85,0,90)
        bend += [P2(145.15,22.75),P2(150,24.35),P2(159,5),P2(173,-16),P2(166,-22),P2(158,-23)]
        island(bend)
        trace([P2(145.15,-29.9)]+arc(142.6,-3.95,2.55,0,90)+arc(114.05,1.15,2.55,270,180)+[P2(111.5,19.6)],0.12,0.166,.lotStripe)
        trace([P2(151,-21.8)]+arc(145.15,6.05,5.85,0,90)+[P2(127,11.9)],0.12,0.166,.lotStripe)
        for z in stride(from:Float(27),to:195,by:5.5) {
            trace([P2(111.05,z),P2(111.05,z+2.45)],0.12,0.052,.lotStripe)
        }
        // Slab ribs, ceiling-mounted strips and shallow service doors.
        for x:Float in [109.48,117.95,126.35,134.9] {
            box(x-0.41,x+0.41,4.07,4.4,-3.28,21.4,.concrete,solid:false)
            for z:Float in [1.5,8.8,17.3] {
                box(x-1.7,x-1.43,4.25,4.4,z-0.98,z+0.98,.rail,solid:false)
                box(x-1.67,x-1.46,4.22,4.25,z-0.93,z+0.93,.southGlow,solid:false)
            }
        }
        for z:Float in [0.4,9.55] {
            box(103.22,140.5,4.17,4.4,z-0.08,z+0.08,.steel,solid:false)
        }
        for x:Float in [108,116.8,125.6,134.4] {
            box(x-0.065,x+0.065,0.14,4.4,-3.3,-3.16,.steel,solid:false)
            for i in 0..<12 {
                let y = 2.49+Float(i)*0.086
                box(x+1.3,x+5.54,y,y+0.055,-3.3,-3.225,.dark,solid:false)
            }
        }
        for x:Float in [140.93,142.16] {
            box(x-0.61,x+0.61,0.15,2.7,-3.32,-3.24,.steel,solid:false)
            box(x-0.56,x+0.56,0.23,2.63,-3.24,-3.2,.ivory,solid:false)
            let h:Float = x<141 ? 141.41 : 141.68
            box(h-0.03,h+0.03,1,1.44,-3.2,-3.12,.rail,solid:false)
        }
        area("Covered Drive","会議棟下車路",0,rect(103.26,151,-3.3,22.75),.tower)
        area("West 1 Loading Yard","西1ホール搬入ヤード",0,rect(98.61,132.4,55,196.5),.west,label:false)
    }

    private func buildConcourse() {
        let d = World.deck
        let top: Float = 14
        let shape = pts(48, -26, 95, -26, 109, -41, 109, -55, 149, -96, 165, -95, 183, -76, 137, -29.5,
                        140.5, -29.5, 140.5, 21.5, 48, 21.5, 48,13,32,13,32,-13,48,-13)
        for r in [(Float(48), Float(61), Float(10.5)), (61, 95, 8), (95, 103.07, -4.5)] {
            rooms(r.0, r.1, r.2, 21.5, PlanWalls.f1, top: d)
            overlay(rect(r.0, r.1, r.2, 21.5), .terrazzo, y: d)
        }
        slab(48, 95, -26, -4.5, holes: [[50.5, 60.9, -19.8, -16.8]], y: d, top: .terrazzo)
        slab(61, 95, -4.5, 8, holes: [], y: d, top: .terrazzo)
        slab(48,61,-4.5,10.5,holes:[],y:d,top:.terrazzo)
        buildReception()
        buildRestaurants()

        wall(P2(48, -26), P2(95, -26), d, top, .glass)
        wall(P2(95, -26), P2(109, -41), d, top, .glass)
        wall(P2(109, -41), P2(109, -55), d, top, .glass)
        wall(P2(109, -55), P2(149, -96), d, 9.62, .glass)
        wall(P2(149, -96), P2(165, -95), d, top, .glass)
        wall(P2(165, -95), P2(183, -76), d, top, .glass)
        wall(P2(183,-76),P2(181,-73),d,top,.glass)
        wall(P2(181,-73),P2(163,-55),10,11.45,.glass)
        northConcourse()
        wall(P2(137, -29.5), P2(140.5, -29.5), d, top, .glass)
        hallEnd()
        wall(P2(140.5, 21.5), P2(48, 21.5), d, top, .glass, doors: [Door(77.8, 10, 3.5)])
        entrancePortal()

        gables.append(Gable(x0: 50, x1: 141.9, z0: -15.8, z1: 7.5, eave: top, ridge: 20, alongX: true, mat: .glass, openStart:true))
        box(48, 140.5, top, top + 0.4, -29.5, -25.95, .roof, solid: false)
        box(48, 137.5, top, top + 0.4, -19.15, -15.8, .roof, solid: false)
        box(48, 78.2, top, top + 0.4, -22.65, -19.15, .roof, solid: false)
        box(92.6, 137.5, top, top + 0.4, -22.65, -19.15, .roof, solid: false)
        box(48, 137.5, top, top + 0.4, -25.95, -22.65, .roof, solid: false)
        box(48, 137.5, top, top + 0.4, 7.5, 21.5, .roof, solid: false)
        let bays = Array(stride(from: Float(58.3), through: 138, by: 8.8))
        entranceInterior(bays, eave: top)
        columns(xs: bays, zs: [-15.8, 7.5], d, top, size: 0.8, round: true)
        entranceShops()
        hallJunction()
        hallServiceDrive()

        connectingBridge()

        sign("TOKYO BIG SIGHT", 0.8, 34.38, -34.69, yaw: north, width: 21.8)
        sign("西展示棟  West Halls 1–4  ↑", 62.7, d + 4.4, 21.1, yaw: north, width: 8)
        sign("レストラン街  Restaurant Street 1F", 138.8, 3.2, -29.9, yaw: north, width: 12)

        area("Entrance Hall", "エントランスホール", 1, shape, .tower)
    }

    private func coatRack(_ x: Float, _ z: Float, _ width: Float, y: Float) {
        for sx: Float in [-1, 1] {
            box(x + sx * width/2 - 0.018,x + sx * width/2 + 0.018,y+0.08,y+1.8,z-0.02,z+0.02,.steel,solid:false)
            box(x + sx * width/2 - 0.025,x + sx * width/2 + 0.025,y+0.08,y+0.12,z-0.22,z+0.22,.steel,solid:false)
        }
        box(x-width/2,x+width/2,y+1.76,y+1.8,z-0.018,z+0.018,.rail,solid:false)
        for i in -2...2 {
            let cx = x + Float(i) * 0.12
            box(cx-0.009,cx+0.009,y+1.52,y+1.55,z-0.2,z+0.2,.wood,solid:false)
            for side: Float in [-1, 1] {
                beams.append(Beam(p0: V3(cx, y + 1.72, z), p1: V3(cx, y + 1.53, z + side * 0.2),
                                  width: 0.02, height: 0.025, mat: .wood))
            }
        }
    }

    private func foyerRooms() {
        func part(_ x: Float, _ z: Float, _ w: Float, _ d: Float, _ a: Float, _ b: Float, _ m: Mat, solid: Bool = false) {
            box(x - w/2, x + w/2, a, b, z - d/2, z + d/2, m, solid: solid)
        }
        func room(_ n: Int, _ a: Float, _ b: Float, _ lo: Float, _ hi: Float) {
            let outline = rect(a,b,lo,hi)
            area("Conference Room \(n)", "会議室 \(n)", 0, outline, .tower)
            overlay(outline, n < 103 ? .taupeCarpet : .roomCarpet, y: 0.06, t: 0.02)
            overlay(outline, .ceiling, y: n < 103 ? 4.2 : 2.5, t: 0.12)
        }
        // Lightweight folding tables with tubular legs. The normal points toward the seated side.
        func table(_ x: Float, _ z: Float, _ normal: P2, seats: Int = 3) {
            let length: Float = seats == 2 ? 1.5 : 1.8
            let axis = P2(-normal.y,normal.x)
            let center = P2(x,z)
            part(x,z,normal.x == 0 ? length : 0.6,normal.x == 0 ? 0.6 : length,0.65,0.7,.canopy,solid:true)
            for a: Float in [-1,1] {
                let leg = center + a * (length/2 - 0.09) * axis
                for b: Float in [-0.23,0.23] {
                    let p = leg + b * normal
                    part(p.x,p.y,0.034,0.034,0.08,0.65,.rail)
                }
            }
            for i in 0..<seats {
                let offset = (Float(i) - Float(seats-1)/2) * length / Float(seats)
                let p = center + offset * axis + 0.55 * normal
                let back = p + 0.25 * normal
                let w: Float = normal.x == 0 ? 0.425 : 0.51
                let d: Float = normal.x == 0 ? 0.51 : 0.425
                part(p.x,p.y,w,d,0.414,0.47,.seat)
                part(back.x,back.y,normal.x == 0 ? w : 0.055,normal.x == 0 ? 0.055 : d,0.49,0.74,.auditoriumBlue,solid:true)
                // Round the chair shoulders with short sloped strips and a continuous metal rim.
                func shoulder(_ j: Int) -> V3 {
                    let angle = Float(j) * .pi / 8
                    let q = back + axis * (0.2125 * cos(angle))
                    return V3(q.x,0.738 + 0.123 * sin(angle),q.y)
                }
                for j in 0..<8 {
                    let a = shoulder(j), b = shoulder(j+1)
                    beams.append(Beam(p0:a - V3(0,0.13,0),p1:b - V3(0,0.13,0),width:0.056,height:0.13,mat:.auditoriumBlue))
                    beams.append(Beam(p0:a,p1:b,width:0.025,height:0.013,mat:.rail))
                }
                for side: Float in [-0.2,0.2] {
                    let leg = p + side * axis
                    for b: Float in [-0.23,0.23] {
                        let q = leg + b * normal, r = leg - b * 0.51 * normal
                        beams.append(Beam(p0:V3(q.x,0.08,q.y),p1:V3(r.x,0.43,r.y),width:0.022,height:0.026,mat:.rail))
                    }
                    let rail = back + side * axis
                    part(rail.x,rail.y,0.022,0.022,0.41,0.749,.rail)
                }
            }
        }

        // C_layout_101-102, individual classrooms, 1.25 m row spacing.
        let entries: [Float] = [63.25,76.1,79.9,92.75]
        wallX(z: -4.5,61,95,0,4.8,.wallPanel,doors:entries.map { Door($0,1.76,2.42) },t:0.2)
        wallX(z: 5.3,61,95,0,4.8,.wallPanel,doors:[Door(76.62,1.1,2.15),Door(79.38,1.1,2.15)],t:0.2)
        for x: Float in [61.4,78,94.6] { wallZ(x:x,-4.5,5.3,0,4.8,.wallPanel,t:0.2) }
        for side: Float in [-1,1] {
            let n = side < 0 ? 102 : 101
            let cx = 78 + side * 8.3
            room(n,cx-8.2,cx+8.2,-4.4,5.2)
            for x in [cx-6.42,cx+6.42] {
                sign("会議室 \(n)",x,2.94,-4.63,yaw:north,width:2.44)
                for s: Float in [-1,1] { part(x+s*0.91,-4.51,0.075,0.27,0.08,2.43,.steel) }
            }
            part(78 + side*0.22,0.4,0.17,3.86,3.41,3.54,.steel)
            part(78 + side*0.23,0.4,0.045,3.6,0.71,3.41,.ceiling)
            part(78 + side*0.23,0.4,0.065,3.62,0.67,0.71,.dark)
            part(cx,0.4,16.32,7.9,3.7,3.88,.ceiling)
            for s: Float in [-1,1] {
                part(cx,0.4+s*4.08,16.27,0.27,4.02,4.08,.light)
                for i in -4...4 {
                    let x = cx + Float(i) * 1.18
                    part(x,0.4+s*4.76,0.12,0.06,0.22,3.25,.steel)
                    part(x,0.4+s*4.71,0.065,0.04,0.24,3.23,.dark)
                }
            }
            for i in -6...6 {
                for j in -3...3 { part(cx + Float(i)*1.15,0.4+Float(j)*1.07,0.105,0.105,3.67,3.7,.light) }
            }
            for i in 0..<10 {
                let x = 78 + side * (4.17 + Float(i)*1.25)
                let groups = n == 101 ? 4 : 5
                let pitch: Float = n == 101 ? 2.33 : 1.805
                for j in 0..<groups {
                    let z = 0.74 + (Float(j) - Float(groups-1)/2)*pitch
                    table(x,z,P2(side,0),seats:n == 101 ? 3 : 2)
                }
            }
        }
        // The pantry connects the rear doors behind the partition.
        overlay(rect(61.4,94.6,5.41,8),.lobbyFloor)
        wallX(z:7.9,61.4,94.6,0,4.8,.wallPanel,t:0.16)
        for x: Float in [61.4,94.6] { wallZ(x:x,5.3,7.9,0,4.8,.wallPanel,t:0.16) }
        for x: Float in [70.1,85.9] { wallZ(x:x,5.3,7.9,0,4.8,.wallPanel,doors:[Door(6.6,1.1,2.15)],t:0.16) }
        part(78,7.43,12.1,0.68,0.06,0.91,.steel,solid:true)
        part(78,7.43,12.16,0.72,0.91,0.96,.canopy)
        area("Reception Pantry","パントリー",0,rect(70.1,85.9,5.4,7.9),.tower,label:false)

        // 103 and 104 have a common side entrance beside the cloakroom.
        room(103,52.4,59.4,0,4.7)
        room(104,50,58.7,4.8,10.3)
        wallX(z:-0.08,50,59.5,0,4.4,.wallPanel,t:0.16)
        wallX(z:4.75,50,59.5,0,2.6,.wallPanel,doors:[Door(51.39,1.16,2.14)],t:0.1)
        wallX(z:10.38,50,59.5,0,4.4,.wallPanel,doors:[Door(57.66,1.14,2.14)],t:0.16)
        wallZ(x:49.92,0,10.38,0,4.4,.wallPanel,doors:[Door(1.99,1.74,2.23)],t:0.16)
        wallZ(x:52.32,0,4.7,0,2.6,.wallPanel,doors:[Door(0.85,1.18,2.2)],t:0.16)
        wallZ(x:59.48,0,10.38,0,4.4,.wallPanel,t:0.16)
        wallZ(x:58.78,4.8,10.38,0,2.6,.wallPanel,t:0.16)
        sign("会議室 103・104",49.81,2.7,2,yaw:west,width:2.7)
        sign("103",52.21,2.34,0.85,yaw:west,width:0.75)
        sign("104",51.38,2.31,4.66,yaw:north,width:0.75)
        for side: Float in [-1,1] {
            for i in -1...1 {
                table(55.93+Float(i)*1.8,2.55+side*0.3,P2(0,side))
                table(54.35+Float(i)*1.8,7.58+side*1.18,P2(0,side))
            }
            table(54.35+side*3,7.58,P2(side,0))
        }
        for x: Float in [53.55,55.85,58.15] {
            for z: Float in [1.14,3.55,6.16,8.96] { part(x,z,1.18,0.39,2.46,2.5,.light) }
        }
        overlay(rect(48,61,-4.5,10.5),.lobbyFloor,y:0.025,t:0.03)
        area("1F Cloakroom","クローク",0,rect(50,61,-5.8,0),.tower)
        wallZ(x:50,-4.5,0,0,4.4,.wallPanel,t:0.16)
        wallZ(x:61,-4.5,0,0,4.4,.wallPanel,t:0.16)
        part(56.17,-4.24,9.66,0.48,0.06,0.98,.wood,solid:true)
        part(56.17,-4.24,9.66,0.63,0.98,1.04,.canopy)
        part(55.5,-4.24,11,0.5,2.38,4.8,.wallPanel)
        sign("クローク  Cloakroom",55.55,2.91,-4.52,yaw:north,width:4.35)
        for x: Float in [52.45,55.65,58.85] {
            for z: Float in [-1.05,-2.72] { coatRack(x,z,2.51,y:0) }
            part(x,-2.2,1.24,0.42,3.09,3.17,.light)
        }
        part(55.5,-2.25,11,4.5,3.17,3.24,.ceiling)
    }

    private func receptionHall() {
        // Conference guide, Reception Hall sheet 2. The divider is retracted.
        let center: Float = 76, back: Float = -26.5, front: Float = -66.5
        let left: Float = 58.68, right: Float = 93.32
        let hall = rect(left,right,front,back)
        area("Reception Hall", "レセプションホール", 0, hall, .tower)
        overlay(hall,.pastelCarpet,y:0.06,t:0.02)
        box(left,right,12.2,12.5,front,back,.ceiling,solid:false)
        let entrances: [Float] = [72.5,74.35,77.65,79.5]
        wallX(z:back,left,right,0,14,.slatWood,doors:entrances.map { Door($0,1.67,3.05) },t:0.28)
        for x in entrances {
            box(x-0.87,x+0.87,3.06,3.24,back-0.24,back+0.24,.dark)
            box(x-0.3,x+0.3,3.25,3.41,back-0.19,back-0.14,.light,solid:false)
        }
        box(62.2,89.8,4.55,7.57,-26.78,-26.65,.darkGlass,solid:false)
        for i in -12...12 {
            let x = center + Float(i)*1.1
            box(x-0.04,x+0.04,4.55,7.57,-26.82,-26.77,.rail,solid:false)
        }
        // The raised deck comprises three independently sized sections.
        for (a,b) in [(Float(62.25),Float(72.25)),(72.25,79.75),(79.75,89.75)] {
            box(a,b,0,0.75,-66.2,-60.8,.wood)
            box(a,b,0.75,0.8,-66.2,-60.8,.stageMaple)
            box(a,a+0.02,0.8,0.805,-66.2,-60.8,.steel,solid:false)
        }
        let wings: [Float] = [60.43,91.57]
        wallX(z:front,left,right,0,14,.wallPanel,doors:wings.map { Door($0,2.76,2.9) },t:0.28)
        box(62.05,89.95,0.8,12.2,-66.35,-66.28,.wallPanel,solid:false)
        for i in 1...9 {
            let h = 0.8 + Float(i)*1.12
            box(62.05,89.95,h,h+0.028,-66.27,-66.25,.steel,solid:false)
        }
        box(75.48,76.52,0,10.47,-27.09,-26.64,.wallPanel)
        for x in [Float(64.1),87.9] {
            stairs(from:P2(x,-59.3),to:P2(x,-60.81),width:1.8,y0:0,y1:0.8)
        }

        // The rear gallery wraps behind the stage and connects both wings.
        let gallery = pts(left,front,right,front,right,-70.1,79,-71.88,79,-70.42,73,-70.42,73,-71.88,left,-70.1)
        overlay(gallery,.lobbyFloor,y:0.06,t:0.02)
        prism(gallery,4.4,4.62,.ceiling,solid:false)
        for i in 1..<gallery.count {
            wall(gallery[i],gallery[(i+1)%gallery.count],0,4.4,.clearPane,t:0.15)
        }
        area("Reception Hall Backstage","レセプションホール 舞台裏",0,gallery,.tower,label:false)
        for side: Float in [-1,1] {
            for i in 0..<5 {
                let x = center + side * (3.6 + Float(i)*3.28)
                let z = -69.93 + Float(i)*0.19
                columns(xs:[x],zs:[z],0,4.4,size:0.49,round:true)
                box(x-0.42,x+0.42,4.34,4.4,-68.4,-68.05,.light,solid:false)
            }
            let x = center + side*17.32
            wallZ(x:x,front,back,0,14,.slatWood,t:0.23)
            // Recessed side door panels and faceted acoustic lining above the dado.
            for z: Float in [-60.6,-48.6,-36.5,-28.7] {
                let face = x - side*0.16
                box(face-0.055,face+0.055,0.08,2.86,z-1.17,z+1.17,.dark,solid:false)
                box(face-0.066,face+0.066,0.08,2.82,z-0.024,z+0.024,.steel,solid:false)
                for s: Float in [-1,1] {
                    let u = z + s*0.53
                    box(face-0.09,face+0.09,1.06,1.11,u-0.42,u+0.42,.rail,solid:false)
                }
            }
            for i in 0..<8 {
                let z = -64 + Float(i)*5
                beams.append(Beam(p0:V3(x-side*0.14,4.04,z),p1:V3(x-side*2.6,8.76,z),width:4.985,height:0.18,mat:.relief))
                let u = x-side*2.6
                box(u-0.12,u+0.12,8.8,12.2,z-2.5,z+2.5,.ceiling,solid:false)
                let vent = x-side*0.19
                box(vent-0.06,vent+0.06,3.32,3.96,z-0.43,z+0.43,.dark,solid:false)
            }
            // Transverse lighting bridges and the central partition track.
            for j in 0..<8 {
                let z = -63.95 + Float(j)*5
                let a = center + side*0.71, b = center + side*14.75
                box(min(a,b),max(a,b),11.49,12.2,z-0.63,z+0.63,.wallPanel,solid:false)
                for i in 0..<30 {
                    let u = center + side*(1.02 + Float(i)*0.46)
                    let low: Float = 11.06 + 0.14*cos(Float(i)*2.4)
                    box(u-0.17,u+0.17,low,11.5,z-0.48,z+0.48,.fabricLight,solid:false)
                    for dz: Float in [-0.32,0,0.32] {
                        box(u-0.06,u+0.06,low-0.09,low,z+dz-0.06,z+dz+0.06,.light,solid:false)
                    }
                    if j < 7 && i.isMultiple(of:2) {
                        box(u-0.13,u+0.13,11.46,12.2,z+0.72,z+0.97,.dark,solid:false)
                        box(u-0.095,u+0.095,11.44,11.46,z+0.76,z+0.93,.fabricLight,solid:false)
                    }
                    if i == 8 || i == 21 {
                        box(u-0.59,u+0.59,12.11,12.2,z+1.45,z+3.59,.steel,solid:false)
                    }
                    if i < 10 {
                        let v = center + side*(1.39 + Float(i)*1.36)
                        box(v-0.085,v+0.085,12.15,12.2,z+1.67,z+1.84,.light,solid:false)
                    }
                }
            }
        }
        box(75.32,76.68,10.46,12.2,front,back,.steel,solid:false)
        box(75.93,76.07,10.41,10.47,front,back,.dark,solid:false)

        // Four blocks of eleven removable chairs. Rows 9 and 18 end at cross aisles.
        for row in 0..<25 {
            let z = -57.05 + Float(row + row/9)
            for offset: Float in [-11.55,-3.85,3.85,11.55] {
                let x = center + offset
                for i in -5...5 { receptionChairs.append(P2(x + Float(i)*0.6,z)) }
                solids.append(Solid(pts:rect(x-3.225,x+3.225,z-0.275,z+0.275),y0:0,y1:0.96))
            }
        }
    }

    // The long escalator rises through the entrance roof into a projecting
    // metal head. Coordinates here are after registration of the tower.
    private func towerEscalatorShell(_ z:Float, _ low:Float, _ high:Float, _ foot:Float) {
        let crest:Float = 38.3, head:Float = 43.5
        let pitch = (high-low)/(foot-crest)
        func grade(_ x:Float) -> Float { high-(x-crest)*pitch }
        func run(_ a:Float,_ b:Float,_ off:Float,_ dy:Float,_ width:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(a,grade(a)+dy,z+off),p1:V3(b,grade(b)+dy,z+off),width:width,height:h,mat:mat))
        }
        // The walls follow the treads. Keep the hollow space below the
        // inclined span clear for people crossing the entrance hall.
        for side:Float in [-1,1] {
            let edge = z+side*1.74
            rampSolid(P2(crest,edge),P2(foot,edge),width:0.10,y0:high+3.47,y1:low+3.47,hollow:true,conveyor:0,soffit:4.52)
            run(head,foot,1.74*side,0.04,0.055,3.39,.escalatorPane)
            run(head,foot,1.74*side,-1.14,0.16,1.18,.shellMetal)
            run(head,foot,1.83*side,-0.32,0.14,0.28,.pierFrame)
            for row in 0...4 {
                let y = Float(row)*0.84
                run(head,foot,1.77*side,y,0.135,row==0 || row==4 ? 0.086 : 0.046,.shellMetal)
            }
            run(head,foot,1.79*side,-1.14,0.19,0.092,.pierFrame)
            // Short folded panels beneath the glazing follow the incline.
            for i in 1..<54 {
                let x = head+(foot-head)*Float(i)/54
                let a = x-0.39*pitch/(1+pitch*pitch)
                let b = x+0.39*pitch/(1+pitch*pitch)
                beams.append(Beam(p0:V3(a,grade(a)-1.12,z+side*1.824),
                                  p1:V3(b,grade(b)-0.34,z+side*1.824),width:0.018,height:0.037,mat:.pierFrame))
                box(a-0.014,a+0.014,grade(a)-1.2,grade(a)-1.17,z-1.8,z+1.8,.pierFrame,solid:false)
            }
            // Inset lamp strip above each rail.
            run(head,foot,1.27*side,3.36,0.085,0.055,.light)
            box(35.24,head,30.57,39.08,edge-0.075,edge+0.075,.wallPanel,solid:false)
            box(35.24,crest,high,high+3.4,edge-0.075,edge+0.075,.wallPanel)
            let skin = z+side*1.84
            for i in 0..<5 {
                let a = 34.9+Float(i)*1.72
                for j in 0..<7 {
                    let y = 30.58+Float(j)*1.21
                    box(a+0.016,a+1.704,y+0.016,y+1.194,skin-0.05,skin+0.05,.shellMetal,solid:false)
                }
            }
            // End jambs, exposed framework and triangular underside brackets.
            box(head-0.1,head+0.11,30.54,39.17,skin-0.11,skin+0.11,.pierFrame,solid:false)
            let out = z+side*1.99
            for i in 0..<8 {
                let y = 30.7+Float(i)*1.04
                box(head-0.08,head+0.61,y,y+0.07,out-0.05,out+0.05,.steel,solid:false)
                beams.append(Beam(p0:V3(head,y,out),p1:V3(head+0.57,y+1.04,out),width:0.055,height:0.07,mat:.steel))
            }
            box(head+0.54,head+0.61,30.68,39.11,out-0.045,out+0.045,.rail,solid:false)
            beams.append(Beam(p0:V3(head-2,30.52,out),p1:V3(head+0.6,29.35,out),width:0.14,height:0.16,mat:.steel))
            box(head+0.48,head+0.61,29.35,30.7,out-0.06,out+0.06,.steel,solid:false)
            for j in 1...3 {
                let t = Float(j)/4
                let x = head-2+2.6*t
                box(x-0.038,x+0.038,30.52-1.17*t,30.68,out-0.045,out+0.045,.pierFrame,solid:false)
            }
        }
        // Tie the projecting service frame back into the bottom of the head.
        for side:Float in [-1,1] {
            let outer = z+side*1.99
            box(head-2.09,head+0.61,30.48,30.61,outer-0.09,outer+0.09,.pierFrame,solid:false)
            for j in 0...4 {
                let x = head-2+Float(j)*0.65
                let centre = z+side*1.84
                box(x-0.05,x+0.05,30.4,30.56,centre-0.24,centre+0.24,.steel,solid:false)
            }
        }
        for i in 1..<5 {
            let x = 34.9+Float(i)*1.72
            box(x-0.016,x+0.016,30.414,30.445,z-1.92,z+1.92,.pierFrame,solid:false)
        }
        box(head+0.45,head+0.64,29.32,29.49,z-2.08,z+2.08,.pierFrame,solid:false)
        for i in 0...6 {
            let h = 29.52+Float(i)*0.16
            box(head+0.51,head+0.6,h,h+0.047,z-1.99,z+1.99,.steel,solid:false)
        }
        run(head,foot,0,3.42,3.78,0.21,.shellMetal)
        run(head,foot,0,-1.18,3.6,0.13,.shellMetal)
        let bays = 18
        for i in 0...bays {
            let x = head+(foot-head)*Float(i)/Float(bays), y = grade(x)
            for side:Float in [-1,1] {
                let edge = z+side*1.74
                if i==0 || i==bays {
                    box(x-0.045,x+0.045,y-1.14,y+3.51,edge-0.105,edge+0.105,.pierFrame,solid:false)
                } else {
                    // The window bars meet the sill and cap at right angles.
                    let a = x-3.4*pitch/(1+pitch*pitch)
                    beams.append(Beam(p0:V3(a,grade(a),edge),p1:V3(x,y+3.4,edge),
                                      width:0.174,height:0.145,mat:.shellMetal))
                }
            }
            box(x-0.055,x+0.055,y+3.27,y+3.45,z-1.78,z+1.78,.pierFrame,solid:false)
            box(x-0.04,x+0.04,y-1.24,y-1.16,z-1.8,z+1.8,.steel,solid:false)
        }
        box(34.9,head,30.44,30.59,z-1.92,z+1.92,.shellMetal,solid:false)
        box(35.24,head,38.55,39.1,z-1.9,z+1.9,.shellMetal,solid:false)
        box(head-0.06,head+0.09,grade(head)+3.41,39.1,z-1.88,z+1.88,.shellMetal,solid:false)
        box(head-0.06,head+0.09,30.54,grade(head)-1.05,z-1.88,z+1.88,.shellMetal,solid:false)
        for x:Float in [36.1,38.25,40.4,42.55] {
            box(x-0.14,x+0.14,38.49,38.55,z-1.3,z+1.3,.light,solid:false)
        }
        // Raised roof over the short level transfer between the two flights.
        box(foot,92.6,low+3.42,low+3.63,z-1.89,z+1.89,.shellMetal,solid:false)
        for side:Float in [-1,1] {
            let edge = z+side*1.74
            box(foot,92.6,14,low+3.42,edge-0.09,edge+0.09,.shellMetal,solid:false)
        }
        box(92.5,92.6,14,low+3.42,z-1.81,z+1.81,.shellMetal,solid:false)
    }

    private func buildReception() {
        let d = World.deck
        let c = d - 0.8
        overlay(rect(48, 95, -26, -4.5), .carpet, y: 0.061, t: 0.02)
        overlay(rect(61, 95, -4.5, 8), .carpet)
        wallZ(x: 48, -26, -4.5, 0, c, .glass, doors: [Door(-12, 6, 3.2)])
        wallX(z: -26, 48, 61, 0, c, .wallPanel)
        foyerRooms()
        // Shallow bowed wall between the foyer and the east service core.
        func foyerArc(_ index: Int) -> P2 {
            let u = Float(index - 12) / 12
            return P2(94.6 - 0.85*u*u,-14.3 + 7.35*u)
        }
        for i in 0..<24 {
            let a = foyerArc(i), b = foyerArc(i+1)
            wall(a,b,0,c,.slatWood,t:0.18)
            wall(a,b,0.08,0.24,.steel,t:0.22)
            wall(a,b,c-0.31,c-0.26,.light,t:0.22)
        }
        columns(xs: [69.55,78,86.45], zs: [-21.45,-15.8], 0, c, size: 0.82)
        for x in stride(from: Float(52), through: 92, by: 8) {
            box(x - 0.4, x + 0.4, c - 0.06, c - 0.02, -24, -6, .light, solid: false)
        }
        escalator(from: P2(50.5, -18.3), to: P2(60.9, -18.3), y0: 0, y1: d)
        wallX(z: -19.8, 50.5, 60.9, d, d + 1.1, .glass, t: 0.08)
        wallX(z: -16.8, 50.5, 60.9, d, d + 1.1, .glass, t: 0.08)
        wallZ(x: 50.5, -19.8, -16.8, d, d + 1.1, .glass, t: 0.08)

        receptionHall()
        sign("レセプションホール  Reception Hall", 76, 4.2, -26.1, yaw: south, width: 10)
        sign("ホワイエ  Foyer", 71.5, 3.76, -4.9, yaw: north, width: 5)
        sign("2F  エントランスホール  Entrance Hall  ↑", 49.6, 3.4, -18.3, yaw: north, width: 4)
        sign("レセプションホール  Reception Hall", 47.6, 4.2, -12, yaw: west, width: 8)
        sign("1F  レセプションホール  Reception Hall  ↓", 62.4, d + 3.2, -18.3, yaw: east, width: 5)

        let tz: Float = -20.9
        let t3: Float = 12.6, t6: Float = 35.15, ex: Float = 100, lx: Float = 84.7
        escalator(from: P2(ex, tz), to: P2(87.9, tz), y0: d, y1: t3)
        floor(rect(lx, 87.9, tz - 1.75, tz + 1.75), y: t3, .slab)
        escalator(from: P2(lx, tz), to: P2(38.3, tz), y0: t3, y1: t6)
        floor(rect(32.8, 38.3, tz - 1.75, tz + 1.75), y: t6, .slab, rail: false)
        towerEscalatorShell(tz,t3,t6,lx)
        sign("会議棟 6F–8F  Conference Tower  ↑", ex + 1.6, d + 3.4, tz, yaw: east, width: 6)

        area("Reception Foyer", "ホワイエ", 0, rect(48, 95, -26, -4.5), .tower)
    }

    // Work in metres along the diagonal facade (t) and inward (w).
    // The same axes locate the stair opening on both venue plans.
    private func streetPoint(_ t:Float,_ w:Float) -> P2 {
        P2(109,-55)+P2(t+w,w-t)*0.70710678
    }

    private func buildRestaurants() {
        let d = World.deck, c = d-0.8
        let p = streetPoint
        func strip(_ a:Float,_ b:Float,_ l:Float,_ r:Float) -> [P2] {
            [p(a,l),p(b,l),p(b,r),p(a,r)]
        }
        // Facility plan sheets 1 and 2. A through lift, paired escalators
        // and a stair occupy separate strips along the diagonal wall.
        let perimeter = [P2(95,-4.5),P2(140.5,-4.5),P2(140.5,-29.5),P2(137,-29.5),
                         P2(183,-76),P2(165,-95),P2(149,-96),p(18.6,-18.6/81),p(18.6,8.8),
                         p(6.45,8.8),p(6.45,-6.45/81),P2(109,-55),P2(109,-41),P2(95,-26)]
        for deck in [perimeter,[p(6.45,-6.45/81),p(18.6,-18.6/81),p(18.6,0.45),p(6.45,0.45)],
                     strip(8.95,18.6,0.45,3.1),strip(6.45,8.95,2.95,3.1),strip(6.45,7,3.1,8.8)] {
            floor(deck,y:d,.slab,rail:false)
            overlay(deck,.northStone,y:d)
        }
        stairs(from:p(7,7.5),to:p(18.6,7.5),width:2.6,y0:d,y1:0)
        escalator(from:p(7,4.62),to:p(18.6,4.62),y0:d,y1:0)
        for upper in [true,false] {
            let dir:Float = upper ? -1 : 1
            let end:Float = upper ? 7 : 18.6
            let y:Float = upper ? d : 0
            let tip = end+dir*1.3
            for w:Float in [3.29,4.62,5.95] {
                prism(strip(tip,tip+dir*0.4,w-0.1,w+0.1),y+0.08,y+0.22,.rail,solid:false)
            }
            for w:Float in [3.955,5.285] {
                prism(strip(end,tip+dir*0.55,w-0.54,w+0.54),y+0.03,y+0.085,.streetLanding,solid:false)
                prism(strip(end,end+dir*0.085,w-0.52,w+0.52),y+0.085,y+0.092,.safetyYellow,solid:false)
                for j in 1...3 {
                    let x = end+dir*Float(j)*0.46
                    prism(strip(x,x+0.015,w-0.52,w+0.52),y+0.085,y+0.089,.dark,solid:false)
                }
            }
        }
        for w:Float in [3.1,8.8] {
            wall(p(7,w),p(18.6,w),d,d+1.08,.clearPane,t:0.085)
            wall(p(7,w),p(18.6,w),d+1.08,d+1.15,.rail,t:0.1)
            wall(p(7,w),p(18.6,w),0,c,.wallPanel,t:0.11)
        }
        // Three-sided glazed return around the upper opening. Divide the
        // longer runs into eight lights and share the two corner posts.
        func guardRun(_ a:P2,_ b:P2,_ bays:Int,includeEnds:Bool) {
            let axis = simd_normalize(b-a), normal = P2(-axis.y,axis.x)
            func beam(_ u:P2,_ v:P2,_ h:Float,_ w:Float,_ rise:Float,_ mat:Mat) {
                beams.append(Beam(p0:V3(u.x,d+h,u.y),p1:V3(v.x,d+h,v.y),width:w,height:rise,mat:mat))
            }
            beam(a,b,0.07,0.152,0.145,.shellMetal)
            beam(a,b,0.215,0.116,0.022,.dark)
            beam(a,b,1.054,0.122,0.026,.dark)
            beam(a,b,1.147,0.093,0.03,.shellMetal)
            for i in 0...bays where includeEnds || (i>0 && i<bays) {
                let c = a+(b-a)*(Float(i)/Float(bays))
                beam(c-axis*0.028,c+axis*0.028,0.21,0.112,0.85,.steel)
                beam(c-axis*0.06,c+axis*0.06,0.075,0.178,0.195,.shellMetal)
                for h:Float in [0.32,0.88] {
                    beam(c-normal*0.074,c+normal*0.074,h,0.066,0.058,.rail)
                }
            }
        }
        for w:Float in [3.1,8.8] { guardRun(p(7,w),p(18.6,w),8,includeEnds:true) }
        guardRun(p(18.6,3.1),p(18.6,8.8),4,includeEnds:false)
        // Keep walkers off the centre handrail and out of the stair stringer.
        for w:Float in [4.62,6.12] {
            solids.append(Solid(pts:Poly.normalized(strip(5.75,19.85,w-0.085,w+0.085)),y0:0,y1:d+1.03))
        }
        wall(p(18.6,3.1),p(18.6,8.8),d,d+1.1,.clearPane,t:0.08)
        wall(p(18.6,3.1),p(18.6,8.8),d+1.1,d+1.16,.rail,t:0.1)
        wall(p(7,3.1),p(7,8.8),0,c,.wallPanel,t:0.12)
        for w:Float in [0.45,2.95] {
            wall(p(6.45,w),p(8.95,w),0,9.36,.wallPanel,t:0.13)
        }
        for upper in [false,true] {
            let t:Float = upper ? 6.45 : 8.95, y:Float = upper ? d : 0
            let back:Float = upper ? 8.95 : 6.45
            let top:Float = upper ? 9.36 : d
            wall(p(back,0.45),p(back,2.95),y,top,.wallPanel,t:0.14)
            wall(p(t,0.45),p(t,2.95),y,top,.steel,doors:[Door(1.25,1.6,2.48)],t:0.14)
            let dir:Float = upper ? -1 : 1
            let face = p(t+dir*0.14,1.7)
            sign(upper ? "1F  レストラン街 ↓" : "2F  北コンコース ↑",face.x,y+3.18,face.y,
                 yaw:upper ? -.pi/4 : 3 * .pi/4,width:2.24,height:0.4)
            let call = t+dir*0.105
            prism(strip(call-0.04,call+0.04,2.6,2.76),y+0.93,y+1.29,.dark,solid:false)
            prism(strip(call-0.052,call+0.052,2.63,2.73),y+1.06,y+1.16,.light,solid:false)
            prism(strip(t,t+dir*0.91,0.88,2.52),y+0.07,y+0.082,.safetyYellow,solid:false)
        }
        addElevator(center:p(7.7,1.7),door:p(8.95,1.7),stops:[0,d],half:1.25,reverseUpperDoor:true)
        for w:Float in [3.35,8.48] {
            let hanger = p(5.5,w)
            box(hanger.x-0.02,hanger.x+0.02,d+3.29,9.36,hanger.y-0.02,hanger.y+0.02,.steel,solid:false)
        }
        for w:Float in [3.35,8.48] {
            let bracket = p(20.3,w)
            box(bracket.x-0.02,bracket.x+0.02,3.96,c,bracket.y-0.02,bracket.y+0.02,.rail,solid:false)
        }
        let lowSign = p(20.3,5.95), highSign = p(5.5,5.95)
        sign("2F   北コンコース   North Concourse  ↑",lowSign.x,3.65,lowSign.y,yaw:3 * .pi/4,width:5.7,height:0.66)
        sign("レストラン街   Restaurant Street 1F   ↓",highSign.x,d+3,highSign.y,yaw: -.pi/4,width:5.7,height:0.66)

        // Perimeter of the lower lobby and the passage between the four shops.
        let street = [P2(109,-41),P2(109,-55),p(56.5,0),p(71.5,15),p(14.7,15),p(14.7,22),p(-4,22)]
        overlay(street,.galleryStone,y:0.03,t:0.036)
        wallZ(x:109,-55,-41,0,c,.clearPane,doors:[Door(-48,4,3)])
        wall(p(0,0),p(28.6,0),0,c,.clearPane,t:0.14)
        prism([p(56.5,0),p(71.5,15),p(56.5,15)],c-0.065,c+0.22,.roof,solid:false)
        wall(p(56.5,0),p(71.5,15),0,c,.clearPane,doors:[Door(10.6,3.6,3.1)],t:0.15)
        wall(p(-4,22),p(14.7,22),0,c,.wallPanel)
        wall(P2(109,-41),p(-4,22),0,c,.wallPanel)
        wall(p(14.7,15),p(14.7,22),0,c,.wallPanel)
        wall(p(39.5,15),p(50,15),0,c,.wallPanel)
        // Close the remaining back-of-house edges below the concourse.
        let service = [P2(109,-41),P2(95,-26),P2(95,-4.5),P2(140.5,-4.5),P2(140.5,-29.5),p(14.7,38),p(14.7,22),p(-4,22)]
        prism(service,0,c,.wallPanel)
        prism(strip(39.5,50,15,28.3),0,c,.wallPanel)
        for t in stride(from:Float(1),through:27,by:4.4) {
            wall(p(t,0),p(t+0.13,0),0,c,.steel,t:0.22)
        }
        for t in stride(from:Float(1),through:60,by:3.5) {
            prism(strip(t,t+0.76,11.92,12.68),c-0.12,c-0.03,.fabricLight,solid:false)
            for w:Float in [10.55,14.45] {
                prism(strip(t,t+3.45,w,w+0.12),0.066,0.071,.teal,solid:false)
            }
        }
        for t:Float in [7,53] {
            for dir:Float in [-1,1] {
                let r = p(t+0.06*dir,12.5)
                sign("レストラン街   Restaurant Street",r.x,3.58,r.y,yaw:dir > 0 ? 3 * .pi/4 : -.pi/4,width:4.51,height:0.62)
            }
            for w:Float in [10.6,14.4] {
                let r = p(t,w)
                box(r.x-0.025,r.x+0.025,3.86,c,r.y-0.025,r.y+0.025,.rail,solid:false)
            }
        }
        sign("レストラン街  Restaurant Street",108.6,3.6,-48,yaw:west,width:7)
        streetDining("Seaside Cafeteria","海辺の食堂",42.55,10,-1,27.9,10,120,.teal)
        streetDining("Coffee Bucks","コーヒーバックス",21.6,15,1,13.8,27,150,.wood)
        streetDining("Udon & Rice","うどんとおむすび",34,15,1,11,23.1,102,.cedar)
        streetDining("Garden Bistro","ガーデンビストロ",61,15,1,22,13.3,154,.brick)
        area("Restaurant Street","レストラン街",0,street,.tower)
    }

    private func streetDining(_ name:String,_ jp:String,_ t:Float,_ front:Float,_ side:Float,
                              _ width:Float,_ depth:Float,_ capacity:Int,_ trim:Mat) {
        let c = World.deck-0.8, half = width/2
        let long = depth > width
        let coffee = name == "Coffee Bucks", red = name == "Garden Bistro"
        func p(_ u:Float,_ v:Float) -> P2 { streetPoint(t+u,front+side*v) }
        func patch(_ l:Float,_ r:Float,_ a:Float,_ b:Float) -> [P2] {
            [p(l,a),p(r,a),p(r,b),p(l,b)]
        }
        func part(_ u:Float,_ v:Float,_ w:Float,_ length:Float,_ y:Float,_ h:Float,_ m:Mat,_ solid:Bool = false) {
            prism(patch(u-w/2,u+w/2,v-length/2,v+length/2),y,y+h,m,solid:solid)
        }
        func rod(_ x:Float,_ z:Float,_ y:Float,_ x1:Float,_ z1:Float,_ y1:Float,_ w:Float,_ mat:Mat) {
            let a = p(x,z), b = p(x1,z1)
            beams.append(Beam(p0:V3(a.x,y,a.y),p1:V3(b.x,y1,b.y),width:w,height:w,mat:mat))
        }
        func plant(_ u:Float,_ v:Float) {
            let q = p(u,v)
            let ring = (0..<16).map { i -> P2 in
                let a = Float(i) * .pi/8
                return q+P2(cos(a),sin(a))*0.25
            }
            prism(ring,0.08,0.49,.ivory)
            part(u,v,0.04,0.04,0.49,1.12,.wood)
            for j in 0..<26 {
                let a = Float(j)*2.4, h = 0.69+Float(j)*0.036
                let r = 0.31+0.065*cos(a*4.7)
                let x = u+r*cos(a), z = v+r*sin(a)
                rod(u,v,h,x,z,h+0.21,0.058,.grass)
                rod(x,z,h+0.21,x+0.14*cos(a),z+0.14*sin(a),h+0.05,0.104,j%2 == 0 ? .grass : .plazaLeaf)
            }
        }
        let room = patch(-half,half,0,depth)
        area(name,jp,0,room,.tower,label:false)
        overlay(room,coffee ? .cafeOak : red ? .cafePlaster : .terrazzo,y:0.069,t:0.009)
        // Portions of the lower dining wings extend past the 2F terrace.
        prism(room,c-0.11,c,.ceiling,solid:false)
        prism(room,c,c+0.22,.roof,solid:false)
        wall(p(-half,0),p(half,0),0,c,.clearPane,doors:[Door(half,3,2.94)],t:0.11)
        wall(p(-half,depth),p(half,depth),0,c,long ? .slatWood : .clearPane,t:0.16)
        for hand:Float in [-1,1] {
            wall(p(half*hand,0),p(half*hand,depth),0,c,red && hand > 0 ? .clearPane : .wallPanel,t:0.13)
            for j in 0..<5 {
                let x = hand*(1.57+(half-1.57)*Float(j)/5)
                part(x,0,0.1,0.21,0,3,red ? .steel : trim)
            }
            part(hand*(half+1.5)/2,0,half-1.5,0.19,0,0.38,trim)
            part(hand*(half+1.5)/2,0,half-1.5,0.17,2.44,0.07,trim)
        }
        if !long {
            for j in 1..<10 { part(width*Float(j)/10-half,depth,0.12,0.23,0,c,.steel) }
        }
        part(0,0,width,0.34,2.96,c-2.96,coffee ? .dark : red ? .ivory : trim)
        let yaw:Float = side > 0 ? -3 * .pi/4 : .pi/4
        let board = p(0,-0.19)
        if red {
            // Cream piers, low red arch, flanking sconces and valance boards.
            for hand:Float in [-1,1] {
                part(hand*1.86,-0.06,0.7,0.65,0,3.78,.ivory,true)
                part(hand*1.86,-0.07,0.81,0.74,0,0.38,.cafePlaster)
                part(hand*1.86,-0.47,0.1,0.18,2.04,0.28,.dark)
                part(hand*1.86,-0.53,0.26,0.23,2.3,0.16,.fabricLight)
                let sideBoard = p(hand*5.36,-0.23)
                sign("CAFETERIA RESTAURANT",sideBoard.x,3.35,sideBoard.y,yaw:yaw,width:5.75,height:0.76)
                plant(hand*2.48,0.55)
                plant(hand*9.86,12.42)
            }
            for j in 0..<48 {
                let x = (Float(j)-23.5)/16
                let h = 0.22+0.68*(1-x*x/2.25)
                part(x,-0.26,0.063,0.2,2.88,h,.brick)
                part(x,-0.27,0.063,0.24,2.88+h,0.048,.dark)
            }
            let arch = p(0,-0.398)
            sign("Garden Bistro",arch.x,3.24,arch.y,yaw:yaw,width:2.38,height:0.48)
            part(0,-0.76,2.57,1.21,0.068,0.018,.grass)
            for j in -3...3 {
                part(Float(j)*3.12,depth/2,0.14,depth,0.079,0.004,.wood)
            }
            for j in 0...4 { part(0,0.12+Float(j)*3.13,width,0.12,0.084,0.004,.wood) }
            for k in 1...9 {
                let u = width*Float(k)/10-half
                for s:Float in [-1,1] {
                    rod(u+s*0.28,depth-0.29,4.4,u+s*0.07,depth-0.29,1.36,0.19,.ivory)
                    rod(u+s*0.07,depth-0.29,1.36,u+s*0.17,depth-0.29,0.24,0.18,.ivory)
                }
            }
        } else {
            sign(coffee ? "COFFEE BUCKS" : jp+"   "+name,board.x,3.61,board.y,yaw:yaw,width:coffee ? 6 : 10,height:0.94)
        }
        if long {
            for h:Float in [-1,1] {
                part(half*h-h*0.11,depth/2,0.08,depth,0.08,1.16,.slatWood)
                for k in 0...4 {
                    let v = 3.4+Float(k)*4.3
                    part(h*(half-0.15),v,0.08,2.14,1.53,1.48,.dark)
                    part(h*(half-0.2),v,0.024,2.02,1.58,1.38,.ivory)
                    part(h*(half-0.22),v,0.02,1.84,1.67,1.2,coffee ? .teal : .brick)
                    part(h*2.06,v,0.032,0.032,2.57,2.13,.dark)
                    part(h*2.06,v,0.48,0.48,2.42,0.17,coffee ? .dark : .cedar)
                    part(h*2.06,v,0.39,0.39,2.38,0.04,.fabricLight)
                }
                if coffee { plant(h*(half-0.8),0.69) }
            }
        }
        let kitchen = long ? depth - (coffee ? 3.4 : 2.6) : depth-2.52
        let counter:Float = long ? width-3 : 7
        part(0,kitchen+1,counter,2,0,1.02,trim,true)
        part(0,kitchen+1,counter+0.08,2.14,1.02,0.09,.ivory)
        part(0,kitchen+1,counter,2,2.43,1.33,.slatWood)
        part(0,kitchen+0.12,counter-0.25,0.21,2.34,0.09,.fabricLight)
        for h:Float in [-1,1] {
            part(h*(counter/2-0.08),kitchen+1,0.16,2,1.11,1.32,.steel)
            part(h*counter/4,kitchen+1.4,counter*0.4,0.52,1.11,0.78,.steel)
            part(h*counter/4,kitchen+0.43,0.39,0.28,1.11,0.32,.dark)
            let q = p(h*counter/4,kitchen-0.04)
            sign(h < 0 ? "ご注文   Order" : "お渡し口   Pick up",q.x,2.99,q.y,yaw:yaw,width:2.54,height:0.39)
        }
        for u in stride(from:-half+1.2,to:half,by:3) {
            for v in stride(from:Float(1.4),to:depth,by:3.2) {
                part(u,v,0.37,0.37,c-0.18,0.07,.fabricLight)
            }
        }
        // Keep the sightline from each door to the counter open. Place
        // the long banks parallel to the windows in the two wide rooms.
        func pair(_ u:Float,_ v:Float,_ span:Float,_ along:Bool) {
            let wood:Mat = coffee ? .wood : .stageMaple
            part(u,v,along ? 0.71 : span,along ? span : 0.71,0.76,0.06,wood,true)
            part(u,v,0.096,0.096,0.08,0.68,.rail)
            part(u,v,0.42,0.42,0.08,0.035,.dark)
            for hand:Float in [-1,1] {
                let x:Float = along ? hand : 0, z:Float = along ? 0 : hand
                let a = u+x*0.57, b = v+z*0.57
                part(a,b,0.43,0.43,0.454,0.064,red ? .steel : coffee ? .wood : .seat,true)
                if red {
                    let back = b+z*0.19
                    for k in -3...3 {
                        let u0 = a+Float(k)*0.066
                        let y = 0.96-0.018*Float(k*k)
                        part(u0,back,0.018,0.018,0.518,y-0.518,.steel)
                        if k < 3 {
                            rod(u0,back,y,u0+0.066,back,0.96-0.018*Float((k+1)*(k+1)),0.026,.steel)
                        }
                    }
                } else {
                    part(a+x*0.19,b+z*0.19,along ? 0.05 : 0.43,along ? 0.43 : 0.05,0.518,0.37,trim)
                }
                for i:Float in [-0.17,0.17] {
                    for j:Float in [-0.17,0.17] { part(a+i,b+j,0.035,0.035,0.08,0.374,.rail) }
                }
            }
        }
        for hand:Float in [-1,1] {
            if long {
                for bank in 0..<2 {
                    let u = hand*(bank == 0 ? 2.06 : half-1.05)
                    let count = capacity/8+(hand < 0 && bank == 0 ? 0 : 1)
                    let pitch = (kitchen-3)/Float(count)
                    for i in 0..<count {
                        pair(u,1.55+(Float(i)+0.5)*pitch,min(0.78,pitch-0.1),true)
                    }
                }
            } else {
                let rows = red ? 4 : 3
                for row in 0..<rows {
                    let last = row == rows-1
                    let count = last && red ? (hand > 0 ? 8 : 9) : 10
                    let start:Float = last ? 4.15 : 1.65
                    let pitch = (half-start-0.44)/Float(count)
                    for j in 0..<count {
                        pair(hand*(start+(Float(j)+0.5)*pitch),1.55+Float(row)*3.13,min(0.84,pitch-0.035),false)
                    }
                }
            }
        }
    }


    // Media cores A/B/C, sign guide pp. 7–9. Work in face-local metres
    // so the east wing registration cannot stretch the case or skew its normal.
    private func mediaFace(_ name:String, campaign:String, center:P2, yaw:Float,
                           base:Float, top:Float, insertY:Float, short:Bool, xScale:Float = 1) {
        let n = P2(sin(yaw),cos(yaw)), t = P2(n.y,-n.x)
        func p(_ dx:Float,_ depth:Float) -> P2 {
            let q = t*dx+n*depth
            return center+P2(q.x/xScale,q.y)
        }
        func strip(_ l:Float,_ r:Float,_ y0:Float,_ y1:Float,_ back:Float,_ face:Float,_ mat:Mat) {
            prism([p(l,back),p(r,back),p(r,face),p(l,face)],y0,y1,mat,solid:false)
        }
        strip(-1.2,1.2,base,top,-0.089,0.012,.dark)
        let paint = p(0,0.017)
        sign(name,paint.x,(top+base)/2,paint.y,yaw:yaw,width:2.4,height:top-base)
        let half:Float = short ? 0.32 : 0.92
        let lo = insertY-half, hi = insertY+half
        strip(-0.966,0.966,lo-0.046,hi+0.046,0.012,0.043,.steel)
        for s:Float in [-1,1] {
            let x = s*0.939, y = insertY+s*(half+0.019)
            strip(x-0.019,x+0.019,lo,hi,0.043,0.083,.dark)
            strip(-0.958,0.958,y-0.019,y+0.019,0.043,0.083,.dark)
        }
        let sheet = p(0,0.049)
        sign("Hall event "+campaign,sheet.x,insertY,sheet.y,yaw:yaw,width:1.84,height:2*half)
    }

    private func westMarker(_ number:Int, center:P2, yaw:Float, base:Float, top:Float) {
        let n = P2(sin(yaw),cos(yaw)), t = P2(n.y,-n.x)
        let depth:Float = 1.24, run = sqrt(Float(2.4*2.4)-depth*depth)
        let upper = number > 2
        let mountLine = center+n*(upper ? 1.45 : 0.78)
        let anchor = center+n*(upper ? 0.45 : 0)
        box(anchor.x-0.07,anchor.x+0.07,base,top,anchor.y-0.07,anchor.y+0.07,.dark,solid:false)
        for side:Float in [-1,1] {
            let nose = mountLine+n*depth+t*(0.065*side), end = mountLine+t*((run+0.065)*side)
            let a = nose-n*0.18, b = end-n*0.18
            let angle = yaw+side*atan2(depth,run)
            mediaFace("Atrium West \(side < 0 ? "L" : "R")\(number)",
                      campaign:upper ? "Garden Show" : "Travel Fair",center:(nose+end)/2,yaw:angle,
                      base:base,top:top,insertY:base+(upper ? 0.64 : 1.27),short:upper)
            // The nose is open between the two faces. Cross ties and braces
            // connect both mounting rails back to the centre support.
            for q in [a,b] {
                box(q.x-0.035,q.x+0.035,base,top,q.y-0.035,q.y+0.035,.dark,solid:false)
            }
            let count = upper ? 5 : 6
            for i in 0...count {
                let y = base+0.08+(top-base-0.24)*Float(i)/Float(count)
                let c = anchor
                for q in [a,b] {
                    beams.append(Beam(p0:V3(c.x,y,c.y),p1:V3(q.x,y,q.y),width:0.078,height:0.08,mat:.dark))
                    let mount = q+n*0.18
                    beams.append(Beam(p0:V3(q.x,y,q.y),p1:V3(mount.x,y,mount.y),width:0.06,height:0.06,mat:.dark))
                }
            }
        }
    }

    private func westMarkerFrames() {
        for (number,x,dir) in [(1,Float(30),Float(-1)), (2,-14,1)] {
            let z:Float = 107.3
            westMarker(number,center:P2(x,z),yaw:dir < 0 ? west : east,base:6.68,top:12.42)
            for dz:Float in [-0.37,0.37] {
                columns(xs:[x],zs:[z+dz],4.65,6.69,size:0.55,round:true,mat:.steel)
            }
            // Back frame and the suspended air distribution box.
            for dz:Float in [-1.66,0,1.66] {
                box(x-0.09,x+0.09,4.02,12.45,z+dz-0.07,z+dz+0.07,.steel,solid:false)
                beams.append(Beam(p0:V3(x,6.67,z+dz),p1:V3(x+dir*0.23,4.56,z+dz/2),
                                  width:0.08,height:0.11,mat:.steel))
            }
            box(x-0.47,x+0.47,3.65,4.65,z-1.2,z+1.2,.steel,solid:false)
            for j in -1...1 {
                airOutlets.append((V3(x+dir*0.485,4.15,z+Float(j)*0.76),P2(dir,0),0.314))
            }
            for s:Float in [-1,1] {
                beams.append(Beam(p0:V3(x,3.65,z+s*1.12),p1:V3(x,2.66,z+s*0.18),
                                  width:0.05,height:0.08,mat:.rail))
            }
        }
        columns(xs:[30],zs:[107.3],World.upper,23,size:0.32,round:true,mat:.canopy)
        columns(xs:[8],zs:[129.3],World.upper,23,size:0.32,round:true,mat:.canopy)
        westMarker(3,center:P2(30.45,107.3),yaw:west,base:18.04,top:22.84)
        westMarker(4,center:P2(8,129.75),yaw:north,base:18.04,top:22.84)

    }

    // Twin outriggers on the corner piers, single outward-facing racks
    // beside each hall marker and on the centre pair at either end.
    private func atriumSconce(_ x:Float,_ z:Float,_ axis:P2,_ radius:Float) {
        let origin = V3(x,0,z)
        let out = V3(axis.x,0,axis.y), across = V3(-axis.y,0,axis.x)
        func p(_ d:Float,_ w:Float,_ y:Float) -> V3 {
            origin + out*(radius+d) + across*w + V3(0,y,0)
        }
        func rod(_ a:V3,_ b:V3,_ d:Float) {
            beams.append(Beam(p0:a,p1:b,width:d,height:d,mat:.portalRod))
        }
        for s:Float in [-1,1] {
            rod(p(0.51,s*0.32,10.39),p(0.51,s*0.32,12.41),0.038)
            rod(p(0,s*0.32,10.39),p(0,s*0.32,12.41),0.046)
        }
        for k in 0...6 {
            let y = 10.39 + Float(k)*0.326
            for s:Float in [-1,1] {
                rod(p(-0.16,s*0.32,y),p(0.51,s*0.32,y),0.042)
            }
            rod(p(0.51,-0.32,y),p(0.51,0.32,y),0.042)
            if k.isMultiple(of:2) && k<6 {
                let mid = y+0.32
                for s:Float in [-1,1] {
                    rod(p(0,s*0.32,y),p(0.51,s*0.32,y+0.65),0.032)
                }
                let a = p(0.11,0,mid+0.075), b = p(0.345,0,mid-0.045)
                beams.append(Beam(p0:a,p1:b,width:0.31,height:0.31,mat:.westDuct))
                let c = p(0.385,0,mid-0.066)
                beams.append(Beam(p0:b,p1:c,width:0.26,height:0.26,mat:.portalRod))
                let ring = (0..<16).map { i -> P2 in
                    let angle = Float(i)*Float.pi/8
                    return P2(c.x+0.114*cos(angle),c.z+0.114*sin(angle))
                }
                prism(ring,c.y-0.102,c.y+0.102,.light,solid:false)
            }
        }
    }

    // Continuous recessed diffusers and cove below the 4F slab. Keep the
    // fixture housings above head height, independent of the balcony rail.
    private func westGalleryTrim() {
        for wall in 0..<3 {
            func strip(_ a:Float,_ b:Float,_ lo:Float,_ hi:Float,_ offset:Float,_ depth:Float,_ mat:Mat) {
                switch wall {
                case 0: box(a,b,lo,hi,141-offset-depth,141-offset,mat,solid:false)
                case 1:
                    if a<75.21 { box(43-offset-depth,43-offset,lo,hi,a,min(b,75.21),mat,solid:false) }
                    if b>77.91 { box(43-offset-depth,43-offset,lo,hi,max(a,77.91),b,mat,solid:false) }
                default: box(-27+offset,-27+offset+depth,lo,hi,a,b,mat,solid:false)
                }
            }
            let start:Float = wall == 0 ? -26.8 : (wall==2 ? 79.6 : 77.91)
            let end:Float = wall == 0 ? 42.8 : 140.6
            strip(start,end,10.82,12.4,0.14,0.18,.dark)
            for row in 0..<8 {
                let y = 10.91+Float(row)*0.19
                strip(start,end,y,y+0.035,0.32,0.085,.westLining)
            }
            strip(start,end,10.66,10.81,0.12,0.55,.steel)
            strip(start,end,10.62,10.67,0.25,0.27,.light)
            for t in stride(from:start+1.5,to:end,by:3) {
                strip(t-0.045,t+0.045,10.81,12.4,0.4,0.08,.steel)
                if wall != 0 || (t > -10 && t < 26) { continue }
                strip(t-0.13,t+0.13,4.72,4.8,1.1,0.26,.light)
                strip(t-0.035,t+0.035,5.63,6.7,2.36,0.07,.rail)
            }
            if wall == 0 {
                for (a,b) in [(Float(-26.8),Float(-9)),(25,42.8)] {
                    strip(a,b,4.82,4.92,2.5,0.08,.steel)
                    strip(a,b,5.52,5.61,2.5,0.08,.truss)
                }
            }
        }
    }

    // Coordinates run from the upper comb to the lower one regardless of
    // travel direction. Each glass balustrade has a separate collision rail.
    private func westMovingLane(head:P2,foot:P2,height d:Float,up:Bool,openFrame:Bool = false,base:Float = 0) {
        let length = simd_distance(head,foot)
        let axis = (foot-head)/length
        let normal = P2(-axis.y,axis.x)
        func point(_ t:Float,_ offset:Float) -> P2 { head+axis*t+normal*offset }
        func span(_ t:Float,_ y:Float,_ end:Float,_ h:Float,_ offset:Float,
                  _ width:Float,_ height:Float,_ material:Mat) {
            let a = point(t,offset), b = point(end,offset)
            beams.append(Beam(p0:V3(a.x,y,a.y),p1:V3(b.x,h,b.y),width:width,height:height,mat:material))
        }
        escalator(from:up ? foot : head,to:up ? head : foot,y0:up ? base : d,y1:up ? d : base,lanes:1,openFrame:openFrame)
        // Expose the comb plates above the 60 mm stone finish. The
        // inset chevrons follow the actual direction of the conveyor.
        for (comb,y,away) in [(Float(0),d,Float(-1)),(length,base,Float(1))] {
            span(comb,y+0.076,comb+away*1.72,y+0.076,0,1.13,0.018,.steel)
            for k in -10...10 {
                span(comb,y+0.094,comb+away*1.32,y+0.094,Float(k)*0.049,0.012,0.004,.dark)
            }
            span(comb,y+0.099,comb+away*0.067,y+0.099,0,1.04,0.005,.safetyYellow)
            let mark = comb+away*1.97, travel:Float = up ? -1 : 1
            let color:Mat = travel == away ? .red : .teal
            span(mark-0.24,y+0.076,mark+0.24,y+0.076,0,0.68,0.006,color)
            for dir:Float in [-1,1] {
                let a = point(mark-travel*0.114,dir*0.19)
                let b = point(mark+travel*0.114,0)
                beams.append(Beam(p0:V3(a.x,y+0.083,a.y),p1:V3(b.x,y+0.083,b.y),
                                  width:0.075,height:0.004,mat:.canopy))
            }
        }
        for sign:Float in [-1,1] {
            let line = sign*0.665
            rampSolid(point(0,line),point(length,line),width:0.075,y0:d+1,y1:base+1,
                      hollow:true,conveyor:0,soffit:1.2)
            span(0,d+0.17,length,base+0.17,line,0.086,0.035,.light)
            if !openFrame { span(0,d-0.96,length,base-0.96,sign*0.798,0.042,0.91,.shellMetal) }
            for (t,e,y) in [(Float(-1.68),Float(0),d),(length,length+1.68,base)] {
                rampSolid(point(t,line),point(e,line),width:0.075,y0:y+1,y1:y+1,
                          hollow:true,conveyor:0,soffit:1.1)
            }
        }
    }

    // The two angled gallery faces flank the central projection. Register
    // their cladding, returns and light fittings to the walkable slab edge.
    private func westGalleryFinish(_ deck:[P2]) {
        let d = World.deck
        for i in 10...18 {
            let a = deck[i], b = deck[i+1]
            let axis = simd_normalize(b-a), normal = P2(axis.y,-axis.x)
            func strip(_ off:Float,_ y:Float,_ w:Float,_ h:Float,_ mat:Mat) {
                let p = a+normal*off, q = b+normal*off
                beams.append(Beam(p0:V3(p.x,y,p.y),p1:V3(q.x,y,q.y),width:w,height:h,mat:mat))
            }
            strip(0.055,d-1.38,0.14,1.53,.wallPanel)
            strip(0.066,d-1.41,0.16,0.045,.steel)
            strip(0.088,d+0.12,0.17,0.058,.pierFrame)
            let n = max(1,Int(round(simd_distance(a,b)/1.45)))
            for k in 0..<n {
                let p = a+(b-a)*(Float(k)/Float(n))+normal*0.126
                box(p.x-0.009,p.x+0.009,d-1.36,d+0.12,p.y-0.009,p.y+0.009,.steel,solid:false)
            }
            if i == 10 || i == 18 {
                let p = (i == 10 ? b-axis*3.6 : a+axis*3.6)+normal*0.17
                sign("Atrium arrival directory",p.x,d-0.65,p.y,yaw:atan2(normal.x,normal.y),width:5.84,height:1.28)
            }
        }
        // Warm stepped ceiling light on the axis of the two entry doors.
        func disk(_ x:Float,_ z:Float,_ radius:Float,_ y:Float,_ h:Float,_ mat:Mat) {
            let steps = radius>1 ? 56 : 16
            let ring = (0..<steps).map { i -> P2 in
                let a = 2*Float.pi*Float(i)/Float(steps)
                return P2(x+radius*cos(a),z+radius*sin(a))
            }
            prism(ring,y,y+h,mat,solid:false)
        }
        disk(8,80,2.12,4.69,0.12,.wallPanel)
        disk(8,80,1.94,4.65,0.05,.steel)
        disk(8,80,1.86,4.625,0.035,.light)
        disk(8,80,1.38,4.59,0.04,.ivory)
        for i in 0..<8 {
            let angle = Float(i)*Float.pi/4
            disk(8+cos(angle)*1.02,80+sin(angle)*1.02,0.095,4.575,0.024,.light)
        }
        for z:Float in [72,75.6,79.2,82.8] {
            for x in stride(from:Float(-19),through:21,by:3) {
                // Stay inside the diagonal returns and outside the light well.
                if z>min(max(x+82.9,75.5),98.1-x)-0.7 || (x < -6 && z>75) { continue }
                if simd_distance(P2(x,z),P2(8,80))<2.3 { continue }
                disk(x,z,0.147,4.759,0.045,.steel)
                disk(x,z,0.104,4.746,0.017,.light)
            }
        }

        // Five illuminated drink cabinets against the nursery's blank wall.
        for j in 0..<5 {
            let x = 14.59+Float(j)*1.25
            func part(_ dx:Float,_ w:Float,_ y:Float,_ h:Float,_ z:Float,_ t:Float,_ mat:Mat) {
                box(x+dx-w/2,x+dx+w/2,y,y+h,z,z+t,mat,solid:false)
            }
            box(x-0.605,x+0.605,0,1.92,70.5,71.15,.westLining)
            part(0,1.17,0.065,0.094,71.15,0.02,.dark)
            part(0,1.11,0.95,0.87,71.15,0.026,.darkGlass)
            shelfInserts.append((V3(x,1.385,71.184),j%4,0))
            part(0,0.91,0.22,0.24,71.15,0.034,.dark)
            part(0,0.82,0.28,0.16,71.184,0.008,.steel)
            part(0.39,0.22,0.535,0.36,71.15,0.041,.steel)
            part(0.39,0.16,0.76,0.088,71.191,0.015,.darkGlass)
            part(0.39,0.085,0.64,0.036,71.191,0.015,.dark)
            part(-0.19,0.47,0.745,0.062,71.15,0.018,.teal)
        }
    }

    // E_W_all sheet 1. Measure along and across the diagonal from the
    // stair head. The escalator combs are set farther into the atrium.
    private func westArrivalLink() {
        let d = World.deck
        func point(_ along:Float,_ across:Float) -> P2 {
            P2(34.8,75.45)+P2(-along-across,along-across)*0.70710678
        }
        func span(_ t:Float,_ y:Float,_ end:Float,_ h:Float,_ offset:Float,
                  _ width:Float,_ height:Float,_ material:Mat) {
            let a = point(t,offset), b = point(end,offset)
            beams.append(Beam(p0:V3(a.x,y,a.y),p1:V3(b.x,h,b.y),width:width,height:height,mat:material))
        }
        let deck = [P2(43,62),P2(43,71.5),P2(40.5,71.5),P2(40.5,75.8),
                    point(-5.25,-1.3),point(0,-1.3),point(0,1.3),
                    point(4.2,1.3),point(4.2,7.15),point(3.3,7.15),point(3.3,8.6),
                    P2(13.7,84.4),P2(9.25,84.4),P2(9.25,85.9),P2(8.45,86.4),
                    P2(6.65,86.4),P2(5.85,85.9),P2(5.85,84.4),P2(1.5,84.4),
                    P2(-6.5,76.4),P2(-22,75.5),P2(-30,67),P2(-30,62)]
        floor(deck,y:d,.slab)
        overlay(deck,.lobbyFloor,y:d)

        westGalleryFinish(deck)

        // Two straight runs and a full-width landing in the same axis.
        stairs(from:point(0,0),to:point(5.4,0),width:2.6,y0:d,y1:d/2)
        let rest = [point(5.4,-1.3),point(5.4,1.3),point(7.1,1.3),point(7.1,-1.3)]
        prism(rest,0,d/2,.stair)
        stairs(from:point(7.1,0),to:point(12.4,0),width:2.6,y0:d/2,y1:0)
        for side:Float in [-1,1] {
            let edge = 1.18*side
            span(5.4,d/2+0.95,7.1,d/2+0.95,edge,0.07,0.07,.rail)
            for (a,y,b,h) in [(Float(0),d,Float(5.4),d/2),(5.4,d/2,7.1,d/2),(7.1,d/2,12.4,0)] {
                span(a,y-0.19,b,h-0.19,edge,0.26,0.31,.canopy)
                span(a,y+0.12,b,h+0.12,edge,0.032,0.81,.glass)
                rampSolid(point(a,edge),point(b,edge),width:0.07,y0:y+1,y1:h+1,hollow:true,conveyor:0,soffit:1.2)
            }
        }

        // Separate moving surfaces keep the centre track unidirectional.
        // Assume two descending lanes nearest the stairs and one ascending.
        for lane in 0..<3 {
            let center = 3.04+Float(lane)*1.66
            let head = point(4.2,center), foot = point(14.55,center)
            let up = lane == 2
            westMovingLane(head:head,foot:foot,height:d,up:up)
        }
        // Narrow spine separating the stairwell and moving flights.
        span(4.2,0,16.25,0,1.77,0.86,1.05,.wallPanel)
        span(4.2,d-1,14.55,-1,1.77,0.86,2.05,.wallPanel)
        span(4.2,d+1.05,14.55,1.05,1.77,0.88,0.06,.steel)
        rampSolid(point(4.2,1.77),point(16.25,1.77),width:0.86,y0:1.05,y1:1.05,hollow:false,conveyor:0)
        rampSolid(point(4.2,1.77),point(14.55,1.77),width:0.86,y0:d+1.05,y1:1.05,hollow:true,conveyor:0,soffit:2.05)
        columns(xs:[21.5],zs:[76.7],0,12.43,size:1.08,round:true,mat:.wallPanel)
    }

    // Four leaves shown on each diagonal wall in E_W_all and E_W_rooftop_d.
    // Model them swung 90 degrees toward the terrace. The centre pair
    // shares a jamb and separates two independent walkable passages.
    private func westTerraceDoors(_ center:P2,_ axis:P2,_ outward:P2) {
        let u = World.upper
        func p(_ x:Float,_ z:Float) -> P2 { center+axis*x+outward*z }
        func section(_ x0:Float,_ x1:Float,_ z0:Float,_ z1:Float,
                     _ y:Float,_ top:Float,_ mat:Mat,_ solid:Bool = false) {
            prism([p(x0,z0),p(x1,z0),p(x1,z1),p(x0,z1)],u+y,u+top,mat,solid:solid)
        }
        section(-2.06,2.06,-0.12,0.12,2.53,2.69,.pierFrame)
        section(-2,2,-0.04,0.04,2.69,3.18,.clearPane)
        section(-2.07,2.07,-0.13,0.13,3.16,3.25,.steel)
        section(-2,2,-1.28,0.05,0.061,0.073,.annexGrate)
        section(-2,2,0.05,0.27,0.04,0.072,.rail)
        section(-2.14,2.14,1.1,1.33,0.026,0.041,.annexGrate)
        for x:Float in [-2,0,2] {
            section(x-0.065,x+0.065,-0.09,0.09,0,3.18,.pierFrame,true)
        }
        for x:Float in [-1.93,-0.07,0.07,1.93] {
            section(x-0.024,x+0.024,0.06,0.965,0.09,2.5,.clearPane,true)
            for z:Float in [0.095,0.93] {
                section(x-0.042,x+0.042,z-0.035,z+0.035,0.09,2.5,.steel)
            }
            for y:Float in [0.09,2.42] {
                section(x-0.04,x+0.04,0.06,0.965,y,y+0.08,.shellMetal)
            }
            section(x-0.03,x+0.03,0.13,0.895,0.17,0.33,.pierFrame)
            section(x-0.03,x+0.03,0.13,0.895,1.36,1.41,.canopy)
            let grip = p(x+(abs(x)>1 ? -1 : 1)*(x>0 ? 0.112 : -0.112),0.78)
            for y:Float in [0.81,1.25] {
                let hinge = p(x,0.78)
                beams.append(Beam(p0:V3(hinge.x,u+y,hinge.y),p1:V3(grip.x,u+y,grip.y),
                                  width:0.03,height:0.03,mat:.portalRod))
            }
            beams.append(Beam(p0:V3(grip.x,u+0.79,grip.y),p1:V3(grip.x,u+1.27,grip.y),
                              width:0.035,height:0.035,mat:.portalRod))
        }
        for side:Float in [-1,1] {
            let q = p(0,side*0.23)
            let text = side>0 ? "西3・4ホール  West Halls" : "屋上展示場  Rooftop"
            sign(text,q.x,u+3.74,q.y,yaw:atan2(outward.x*side,outward.y*side),width:3.76,height:0.55)
            section(side-0.58,side+0.58,-0.14,-0.095,2.55,2.61,.light)
        }
    }

    // E_W_all sheet 1. The passage runs through the whole service block.
    // Plan registration uses the 44 m atrium grid and the West lift.
    private func westAtriumRooms() {
        let cap:Float = 4.8, front:Float = 70.35, back:Float = 53.95
        func trim(_ l:Float,_ r:Float,_ y:Float,_ h:Float,_ a:Float,_ b:Float,_ mat:Mat) {
            box(l,r,y,h,a,b,mat,solid:false)
        }
        func interior(_ name:String,_ jp:String,_ l:Float,_ r:Float,_ a:Float,_ b:Float,_ mat:Mat) {
            let patch = rect(l,r,a,b)
            area(name,jp,0,patch,.west,label:false)
            overlay(patch,mat,y:0.061,t:0.014)
            prism(patch,2.94,3.08,.ceiling,solid:false)
            for x in stride(from:l+1.5,to:r-0.6,by:3) {
                for z in stride(from:a+1.24,to:b-0.47,by:2.35) {
                    trim(x-0.54,x+0.54,2.909,2.946,z-0.14,z+0.14,.light)
                }
            }
        }
        let passage = rect(23.3,25,back,front)
        area("West Service Corridor","西展示棟 1階通路",0,passage,.west,label:false)
        overlay(passage,.southStone,y:0.06,t:0.014)
        trim(23.3,25,2.92,3.09,back,front,.ceiling)
        for i in 0..<7 {
            let z = 55.08+Float(i)*2.35
            trim(24.01,24.29,2.89,2.93,z-0.48,z+0.48,.light)
        }
        let rooms:[(Float,String)] = [(55.9,"西1 更衣室"),(59.46,"給湯室"),(63.36,"西2 更衣室"),(65.86,"託児室")]
        wallZ(x:23.3,back,front,0,cap,.officeWall,doors:rooms.map{Door($0.0,1.14,2.16)},t:0.14)
        wallZ(x:25,back,front,0,cap,.officeWall,doors:[Door(58.84,1.14,2.16)],t:0.14)
        for (z,title) in rooms+[(58.84,"救護室")] {
            let left = title != "救護室"
            let x:Float = left ? 23.3 : 25
            for side:Float in [-1,1] {
                let edge = z+side*0.607
                trim(x-0.106,x+0.106,0.07,2.23,edge-0.038,edge+0.038,.shellMetal)
            }
            trim(x-0.11,x+0.11,2.16,2.25,z-0.65,z+0.65,.shellMetal)
            sign(title,x+(left ? 0.12 : -0.12),2.5,z,yaw:left ? east : west,width:1.26,height:0.27)
            // Open leaf parked against the return.
            if title != "給湯室" {
                let tip = x+(left ? -1.09 : 1.09)
                let hinge = z+(z==65.86 ? -0.55 : 0.55)
                box(min(x,tip),max(x,tip),0.08,2.13,hinge-0.022,hinge+0.022,.cafeOak)
                trim(tip-0.025,tip+0.025,0.92,0.97,hinge-0.096,hinge+0.096,.steel)
            }
        }
        for z in [front,back] {
            wallX(z:z,13.7,25,0,cap,.wallPanel,doors:[Door(24.15,1.55,2.38)],t:0.18)
            for x:Float in [23.36,24.94] {
                trim(x-0.055,x+0.055,0.07,2.45,z-0.14,z+0.14,.steel)
                trim(x-0.034,x+0.034,0.09,2.34,z-0.75,z,.clearPane)
            }
            trim(23.24,25.06,2.38,2.47,z-0.14,z+0.14,.steel)
        }
        wallZ(x:13.7,back,front,0,cap,.wallPanel,t:0.18)
        wallX(z:65.1,13.7,23.3,0,3.05,.officeWall,t:0.16)
        wallX(z:59.5,13.7,21.5,0,3.05,.officeWall,t:0.16)
        wallZ(x:21.5,57.95,61,0,3.05,.officeWall,t:0.14)
        for z:Float in [57.95,61] { wallX(z:z,21.5,23.3,0,3.05,.officeWall,t:0.14) }
        interior("West Kitchenette 1–2","西1・2 給湯室",21.5,23.3,57.95,61,.diningTile)
        trim(22.2,22.64,2.9,2.95,59,59.9,.light)
        box(21.59,22.16,0,0.91,58.1,60.8,.ivory)
        trim(21.58,22.2,0.91,0.96,58.08,60.82,.steel)
        trim(21.65,22.12,0.96,0.968,59.12,59.83,.dark)
        trim(21.69,21.74,0.97,1.25,59.44,59.49,.steel)
        trim(21.69,21.96,1.21,1.25,59.44,59.49,.steel)
        // Keep the recessed kitchenette outside both changing rooms.
        for i in 0..<2 {
            let a:Float = i==0 ? back : 59.5, b:Float = i==0 ? 59.5 : 65.1
            let label = "West "+String(i+1)+" Dressing Room"
            let jp = "西"+String(i+1)+" 更衣室"
            interior(label,jp,13.7,21.5,a,b,.roomCarpet)
            let extensionArea = rect(21.5,23.3,i==0 ? back : 61,i==0 ? 57.95 : b)
            area(label,jp,0,extensionArea,.west,label:false)
            overlay(extensionArea,.roomCarpet,y:0.061,t:0.014)
            prism(extensionArea,2.94,3.08,.ceiling,solid:false)
            columns(xs:[21.18],zs:[i==0 ? 56.54 : 63.15],0,3,size:0.94,mat:.wallPanel)
            // Full-height cupboards, mirrors and two low benches.
            let row = a+0.34
            box(13.82,14.39,0,2.08,row,row+4.8,.steel)
            for j in 0..<10 {
                let z = row+Float(j)*0.48
                trim(14.39,14.42,0.18,2.05,z+0.009,z+0.47,.ivory)
                trim(14.42,14.46,1.04,1.2,z+0.35,z+0.38,.dark)
                for h:Float in [1.81,1.855,1.9] { trim(14.42,14.43,h,h+0.012,z+0.14,z+0.33,.steel) }
            }
            for x:Float in [16.1,18.8] {
                box(x,x+0.47,0.43,0.51,a+1.56,a+3.96,.cafeOak)
                for z in [a+1.69,a+3.75] { box(x+0.05,x+0.42,0,0.43,z,z+0.07,.steel) }
            }
            box(15,20.5,0,0.8,b-0.62,b-0.1,.ivory)
            trim(14.98,20.52,0.8,0.86,b-0.65,b-0.09,.cafeOak)
            for x:Float in [16,17.75,19.5] {
                trim(x-0.78,x+0.78,0.96,2.04,b-0.15,b-0.09,.cityGlass)
                trim(x-0.73,x+0.73,2.09,2.15,b-0.21,b-0.09,.light)
            }
        }
        interior("West Nursery","西 託児室",13.7,23.3,65.1,front,.pastelCarpet)
        wallZ(x:20.71,66.55,front,0,3,.officeWall,t:0.12)
        wallX(z:66.55,20.71,23.3,0,3,.officeWall,t:0.12)
        box(14.06,14.56,0,0.81,65.6,69.86,.cafeOak)
        for i in 0..<7 {
            let z = 65.62+Float(i)*0.6
            trim(14.56,14.59,0.17,0.7,z,z+0.54,i.isMultiple(of:2) ? .ivory : .teal)
        }
        for x:Float in [16,18.6] {
            box(x-0.58,x+0.58,0.08,0.41,68.1,69.07,.stageMaple)
            for z:Float in [67.42,69.36] { box(x-0.24,x+0.24,0,0.28,z,z+0.43,.teal) }
        }
        interior("West First Aid","西 救護室",25,27.6,back,60.28,.diningTile)
        wallZ(x:27.6,back,60.28,0,cap,.wallPanel,t:0.16)
        wallX(z:back,25,27.6,0,cap,.wallPanel,t:0.16)
        box(26.4,27.38,0.08,0.53,54.52,56.7,.steel)
        trim(26.38,27.4,0.53,0.68,54.51,56.71,.ivory)
        trim(26.47,27.3,0.68,0.81,54.62,55.01,.fabricLight)
        box(26.91,27.49,0,0.85,57.6,59.9,.ivory)
        trim(26.89,27.51,0.85,0.9,57.56,59.94,.steel)
        // The two washrooms have separate entrances on the atrium face.
        wallX(z:60.28,25,33.8,0,cap,.wallPanel,t:0.16)
        wallX(z:front,25,33.8,0,cap,.wallPanel,doors:[Door(26.52,1.22,2.3),Door(32.36,1.22,2.3)],t:0.18)
        for x:Float in [29.4,33.8] { wallZ(x:x,60.28,front,0,cap,.wallPanel,t:0.14) }
        for i in 0..<2 {
            let l:Float = i==0 ? 25 : 29.4
            let door:Float = i==0 ? 26.52 : 32.36
            interior(i==0 ? "West Men's Restroom" : "West Women's Restroom",i==0 ? "西 男子トイレ" : "西 女子トイレ",l,l+4.4,60.28,front,.diningTile)
            wallX(z:68.12,l,l+4.4,0,2.96,.officeWall,doors:[Door(l+2.2,1.5,2.3)],t:0.12)
            let x = l+(i==0 ? 0.46 : 3.94)
            box(x-0.31,x+0.31,0,0.84,62.2,67.63,.ivory)
            for z:Float in [62.8,64.1,65.4,66.7] {
                trim(x-0.23,x+0.23,0.84,0.89,z-0.31,z+0.31,.steel)
                trim(x-0.18,x+0.18,0.89,0.9,z-0.24,z+0.24,.dark)
            }
            let boundary = l+(i==0 ? 2.95 : 1.45)
            for z:Float in [60.4,61.8,63.2,64.6,66,67.4] {
                let end = l+(i==0 ? 4.32 : 0.08)
                box(min(boundary,end),max(boundary,end),0.09,2.04,z,z+0.055,.partition)
                if z<67 { box(boundary-0.03,boundary+0.03,0.12,2.02,z+0.06,z+1.39,.officeWall) }
            }
            trim(door-0.73,door+0.73,2.3,2.77,70.217,70.27,i==0 ? .stationBlue : .red)
            sign(i==0 ? "男子  Men" : "女子  Women",door,2.54,70.47,yaw:south,width:1.36,height:0.34)
        }
        sign("救護室   First Aid     託児室   Nursery",24.15,2.78,70.48,yaw:south,width:3.14,height:0.44)
        sign("西1・2   更衣室   Dressing Rooms",24.15,2.75,53.83,yaw:north,width:3.38,height:0.43)
        for x:Float in [15.5,18.5,21.5,24.15,27.2,30.1,32.9] {
            trim(x-1.05,x+1.05,4.73,4.81,71.15,71.37,.light)
        }
    }

    // Sheet 1 places discrete projecting bays on the two atrium sides.
    // Follow each exposed return with the guard, edge trim and soffit.
    private func westBalconyRail(_ p:P2,_ q:P2) {
        glazedGuard(p,q,World.deck)
        for (h,w,mat):(Float,Float,Mat) in [(4.87,0.1,.steel),(5.54,0.14,.truss)] {
            beams.append(Beam(p0:V3(p.x,h,p.y),p1:V3(q.x,h,q.y),width:w,height:0.11,mat:mat))
        }
    }

    private func westSideBalconies(_ hall:Int) {
        let d = World.deck
        let edge:Float = hall==1 ? 43 : -27
        let direction:Float = hall==1 ? -1 : 1
        func deck(_ a:Float,_ b:Float,_ start:Float,_ end:Float) {
            let slab = rect(min(a,b),max(a,b),start,end)
            floor(slab,y:d,.slab,rail:false)
            overlay(slab,.lobbyFloor,y:d)
            area("West \(hall) Gallery","西\(hall) 通路",1,slab,.west,label:false)
        }
        // The existing meeting-room corridor takes over at z = 112.4.
        let start:Float = hall==1 ? 77.91 : 79.6
        deck(edge,hall==1 ? 48 : -29.74,start,112.4)
        if hall==1 {
            // Pass the lift on the hall side. The lift has only one door.
            deck(44.87,48,71.5,start)
            for z in stride(from:Float(73),to:112,by:3.25) {
                box(46.19,46.54,8.92,9.01,z-0.61,z+0.61,.light,solid:false)
            }
            // Paired doors to the unlabelled rooms and recessed service
            // lobby on the hall side of the 2F plan. Shown closed.
            for z:Float in [82.32,97.96,101.36,105.84,109.36] {
                box(47.82,48.02,d,d+2.38,z-0.94,z+0.94,.shellMetal)
                for s:Float in [-1,1] {
                    let c = z+s*0.445
                    box(47.803,47.821,d+0.09,d+2.31,c-0.438,c+0.438,.officeWall,solid:false)
                    box(47.79,47.81,d+0.09,d+0.24,c-0.436,c+0.436,.steel,solid:false)
                    box(47.79,47.81,d+1.32,d+2.08,c-0.09,c+0.09,.darkGlass,solid:false)
                    let handle = z+s*0.128
                    box(47.712,47.746,d+0.85,d+1.3,handle-0.019,handle+0.019,.portalRod,solid:false)
                    for h:Float in [0.88,1.27] {
                        box(47.735,47.81,d+h,d+h+0.027,handle-0.018,handle+0.018,.steel,solid:false)
                    }
                }
            }
            for z:Float in [79.35,104.32] {
                box(44.31,47.64,7.98,8.49,z-0.04,z+0.04,.dark,solid:false)
                for x:Float in [44.48,47.47] {
                    box(x-0.018,x+0.018,8.49,9,z-0.02,z+0.02,.steel,solid:false)
                }
                sign("西1 商談室  Meeting Rooms  ↑",45.975,8.235,z-0.06,yaw:north,width:3.24,height:0.46)
                sign("EV   連絡通路  Concourse  ↑",45.975,8.235,z+0.06,yaw:south,width:3.24,height:0.46)
            }
        } else {
            westBalconyRail(P2(-27.94,start),P2(edge,start))
        }
        var last = start
        for (a,b):(Float,Float) in [(81.3,90.1),(91.3,103.5),(105,110.9),
                                    (112.4,123.8),(124.95,133.7),(134.88,141)] {
            let reach:Float = a==105 ? 1.82 : 2.5
            let x = edge+direction*reach
            deck(edge,x,a,b)
            westBalconyRail(P2(edge,last),P2(edge,a))
            westBalconyRail(P2(edge,a),P2(x,a))
            // The last bay joins the stair landing at the far end.
            westBalconyRail(P2(x,a),P2(x,min(b,138.5)))
            if b<141 { westBalconyRail(P2(x,b),P2(edge,b)) }
            for z in stride(from:a+1.1,to:b-0.2,by:2.8) {
                let c = (x+edge)/2
                box(c-0.15,c+0.15,4.72,4.8,z-0.16,z+0.16,.light,solid:false)
            }
            for z in [a,b] where z<141 {
                box(edge-0.09,edge+0.09,d,9.02,z-0.08,z+0.08,.wallPanel,solid:false)
            }
            last = b
        }
    }

    // West plan, sheet 1. Register the splayed 1F flight and the 2F
    // wall flight to the same five-sided landing beside the glazed return.
    private func westTwoEntranceStair() {
        let d = World.deck, rest:Float = 2.4
        let foot = P2(-24.72,76.64), bend = P2(-27.3,74.06)
        let turn = P2(-28.84,74.7), head = P2(-28.84,79.6)
        func line(_ a:P2,_ b:P2,_ y:Float,_ h:Float,_ width:Float,_ height:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(a.x,y,a.y),p1:V3(b.x,h,b.y),width:width,height:height,mat:mat))
        }
        func flight(_ a:P2,_ b:P2,_ y:Float,_ h:Float) {
            stairs(from:a,to:b,width:1.8,y0:y,y1:h,nosingDepth:0.034)
            let axis = simd_normalize(b-a)
            for s:Float in [-1,1] {
                let v = P2(-axis.y,axis.x)*(s*0.84)
                let p = a+v, q = b+v
                rampSolid(p,q,width:0.08,y0:y+0.98,y1:h+0.98,hollow:true,conveyor:0,soffit:1.24)
                line(p,q,y-0.05,h-0.05,0.14,0.31,.shellMetal)
                line(p,q,y+0.08,h+0.08,0.045,0.8,.clearPane)
                line(p,q,y+0.67,h+0.67,0.053,0.045,.steel)
                for i in 0...5 {
                    let t = Float(i)/5, r = p+(q-p)*t, level = y+(h-y)*t
                    box(r.x-0.026,r.x+0.026,level,level+0.96,r.y-0.026,r.y+0.026,.pierFrame,solid:false)
                }
            }
        }
        flight(foot,bend,0,rest)
        flight(turn,head,rest,d)
        let corner = [P2(-26.66,73.42),P2(-27.94,74.7),P2(-29.74,74.7),
                      P2(-29.74,73.02),P2(-28,72.08)]
        prism(corner,0,rest,.stair)
        overlay(corner,.lobbyFloor,y:rest,t:0.012)
        for i in 2...4 {
            let a = corner[i], b = corner[(i+1)%5]
            wall(a,b,rest,rest+0.94,.clearPane,t:0.08)
            line(a,b,rest+0.95,rest+0.95,0.08,0.07,.rail)
            line(a,b,rest,rest,0.15,0.14,.steel)
            box(a.x-0.04,a.x+0.04,rest,rest+0.97,a.y-0.04,a.y+0.04,.pierFrame,solid:false)
        }
        for z in stride(from:Float(74),through:111,by:3.35) {
            box(-29.06,-28.7,8.91,9.01,z-0.64,z+0.64,.light,solid:false)
        }
        // The stair turns just inside the diagonal line of glazing.
        // Pairs of small posts follow the wall instead of the stair slope.
        for i in 0..<3 {
            let t = Float(i)*1.91
            // The inner row bears on the deck soffit. The outer row
            // stands in the open well and continues to the high ceiling.
            for (p,h) in [(P2(-23.74-t,73.13-t),Float(4.8)),
                          (P2(-24.62-t,74.42-t),i==2 ? Float(8.97) : Float(12.43))] {
                columns(xs:[p.x],zs:[p.y],0,h,size:0.38,round:true,mat:.wallPanel)
                columns(xs:[p.x],zs:[p.y],h-0.16,h,size:0.45,round:true,mat:.shellMetal)
                columns(xs:[p.x],zs:[p.y],0,0.21,size:0.42,round:true,mat:.steel)
            }
        }
        sign("西2 商談室   2F  ↑",-28.84,7.92,80.95,yaw:north,width:2.32,height:0.36)
        sign("アトリウム  1F  ↓",-28.84,7.92,81.05,yaw:south,width:2.32,height:0.36)
        for x:Float in [-29.64,-28.04] {
            box(x-0.017,x+0.017,8.09,9.01,80.98,81.02,.steel,solid:false)
        }
        box(-30,-27.68,7.73,8.11,80.97,81.03,.dark,solid:false)
    }

    // Double line of doors beside the nursery, then three pairs on the
    // offset West 2 side. Keep the clear passages between the open leaves.
    private func westAtriumEntrance() {
        let top:Float = 4.8
        func row(_ a:Float,_ b:Float,_ z:Float,_ centres:[Float],_ w:Float) {
            wallX(z:z,a,b,0,top,.clearPane,doors:centres.map{Door($0,w,2.42)},t:0.08)
            for h:Float in [2.42,3.6,4.7] {
                box(a,b,h,h+0.085,z-0.106,z+0.106,.steel,solid:false)
            }
            for x in centres {
                box(x-0.034,x+0.034,2.45,top,z-0.055,z+0.055,.steel,solid:false)
                for s:Float in [-1,1] {
                    let post = x+s*(w/2+0.035)
                    box(post-0.049,post+0.049,0,top,z-0.115,z+0.115,.pierFrame)
                    let leaf = x+s*(w/2-0.06)
                    let end = z+w/2-0.1
                    box(leaf-0.026,leaf+0.026,0.1,2.37,z,end,.clearPane)
                    for h:Float in [0.11,1.14,2.29] {
                        box(leaf-0.04,leaf+0.04,h,h+0.078,z,end,.shellMetal,solid:false)
                    }
                    box(leaf-0.042,leaf+0.042,0.09,2.36,end-0.064,end,.steel,solid:false)
                    let grip = leaf-s*0.1
                    box(grip-0.018,grip+0.018,0.83,1.38,end-0.19,end-0.15,.portalRod,solid:false)
                    for h:Float in [0.85,1.34] {
                        box(min(grip,leaf),max(grip,leaf),h,h+0.03,end-0.19,end-0.15,.steel,solid:false)
                    }
                }
            }
        }
        func glass(_ a:P2,_ b:P2,_ n:Int) {
            wall(a,b,0,top,.clearPane,t:0.1)
            for i in 0...n {
                let p = a+(b-a)*(Float(i)/Float(n))
                box(p.x-0.064,p.x+0.064,0,top,p.y-0.064,p.y+0.064,.steel,solid:false)
            }
            for h:Float in [0.08,1.14,2.42,3.6,4.69] {
                beams.append(Beam(p0:V3(a.x,h,a.y),p1:V3(b.x,h,b.y),width:0.13,height:0.088,mat:.steel))
            }
        }
        let vestibule = rect(4.77,11.16,66.84,69.64)
        area("West Vestibule","西展示棟 風除室",0,vestibule,.west,label:false)
        overlay(vestibule,.darkCeiling,y:0.062,t:0.01)
        for z:Float in [66.84,69.64] { row(4.77,11.16,z,[5.94,10],1.92) }
        for x:Float in [4.77,11.16] { glass(P2(x,66.84),P2(x,69.64),2) }
        glass(P2(11.16,69.64),P2(13.7,69.64),2)
        glass(P2(4.77,69.64),P2(4.22,69.64),1)
        glass(P2(4.22,69.64),P2(2.15,67.57),2)
        glass(P2(2.15,67.57),P2(-4.33,74.02),7)
        glass(P2(-4.33,74.02),P2(-8.9,74.02),4)
        row(-18.95,-8.9,74.02,[-17.31,-13.93,-10.55],2.99)
        glass(P2(-18.95,74.02),P2(-21.48,74.02),2)
        glass(P2(-21.48,74.02),P2(-28.45,67.05),7)
        glass(P2(-28.45,67.05),P2(-29.74,68.34),2)
        glass(P2(33.8,70.35),P2(35.35,70.35),1)
        glass(P2(35.35,70.35),P2(41.47,64.23),6)
        row(41.47,47.55,64.23,[42.99,46.03],2.57)
        for x:Float in [3.55,12.34] { columns(xs:[x],zs:[67.62],0,top,size:0.91,round:true,mat:.wallPanel) }
        for x:Float in [-22.72,-5.15,3.55,12.34] {
            columns(xs:[x],zs:[76.44],0,x < -20 ? 12.43 : top,size:1.02,round:true,mat:.wallPanel)
        }
        for x:Float in [5.94,10] {
            box(x-0.55,x+0.55,4.69,4.81,68.1,68.38,.light,solid:false)
        }
        sign("西展示棟   West Halls",7.96,2.88,66.71,yaw:north,width:3.9,height:0.49)
        sign("出口   Exit",7.96,2.88,69.78,yaw:south,width:2.2,height:0.45)
        sign("出口   Exit",-13.93,2.88,74.16,yaw:south,width:2.2,height:0.45)
    }

    // E_W_all, sheets 1 and 2. Register the three EV symbols to the
    // 4F core in PlanWalls.f4. All three doors face the escalator end.
    private func westArrivalLift() {
        let d = World.deck, u = World.upper
        let stops:[Float] = [0,d,u]
        let center = P2(43.5,76.54)
        addElevator(center:center,door:P2(center.x,75.4),stops:stops,half:1.14)
        elevators.last?.westArrival = true
        let cap:Float = 19.61
        box(42.13,42.36,0,cap,75.21,77.91,.wallPanel)
        box(44.64,44.87,0,cap,75.21,77.91,.wallPanel)
        box(42.36,44.64,0,cap,77.68,77.91,.wallPanel)
        box(42.13,44.87,cap,cap+0.17,75.21,77.91,.shellMetal)
        box(42.36,42.72,0,cap,75.21,75.4,.wallPanel)
        box(44.28,44.64,0,cap,75.21,75.4,.wallPanel)
        for (index,y) in stops.enumerated() {
            let top = index==2 ? cap : stops[index+1]
            box(42.72,44.28,y+2.13,top,75.21,75.4,.pierFrame)
            area("West Lift","西展示棟 エレベーター",index,rect(42.13,44.87,75.21,77.91),.west,label:false)
            // Recessed stainless jambs and two sill tracks.
            for side:Float in [-1,1] {
                let x = center.x+side*0.837
                box(x-0.057,x+0.057,y,y+2.24,75.158,75.405,.shellMetal,solid:false)
                let post = center.x+side*1.32
                box(post-0.066,post+0.066,y,top,75.156,77.96,.steel,solid:false)
                for z:Float in [75.21,77.91] {
                    columns(xs:[post],zs:[z],y,top,size:0.17,round:true,mat:.pierFrame)
                }
            }
            box(42.606,44.394,y+2.13,y+2.24,75.158,75.406,.shellMetal,solid:false)
            box(42.72,44.28,y+0.061,y+0.072,75.15,75.41,.steel,solid:false)
            for z:Float in [75.23,75.32] {
                box(42.72,44.28,y+0.072,y+0.076,z,z+0.012,.dark,solid:false)
            }
            box(42.59,44.41,y+2.26,y+2.63,75.145,75.214,.dark,solid:false)
            sign("EV   "+Area.floorNames[index]+"    エレベーター",43.5,y+2.445,75.126,yaw:north,width:1.74,height:0.32)
            box(42.278,42.482,y+0.82,y+1.35,75.17,75.211,.steel,solid:false)
            for h:Float in [0.98,1.18] where (h>1 ? index<2 : index>0) {
                box(42.32,42.44,y+h-0.06,y+h+0.06,75.155,75.17,.dark,solid:false)
                box(42.345,42.415,y+h-0.035,y+h+0.035,75.148,75.155,.light,solid:false)
            }
            // Warning tiles, separated from the moving sill.
            for i in 0..<5 {
                let x = 42.75+Float(i)*0.3
                box(x,x+0.296,y+0.061,y+0.067,74.47,74.77,.safetyYellow,solid:false)
            }
        }
        // Extend the balcony into the recess between the lift and Hall 1.
        let lobby = rect(43,44.87,71.5,75.21)
        floor(lobby,y:d,.slab,rail:false)
        overlay(lobby,.lobbyFloor,y:d)
        area("West Lift Lobby","西展示棟 EVホール",1,lobby,.west,label:false)
        area("West Lift Lobby","西展示棟 EVホール",0,lobby,.west,label:false)
        box(44.87,45.02,0,4.4,71.5,75.21,.wallPanel)
        box(43,44.87,4.4,d-0.8,71.5,75.21,.ceiling)
        box(43,44.87,12.43,14.2,71.5,75.21,.ceiling)
        for y:Float in [4.39,12.42] {
            box(43.24,44.43,y-0.05,y,73.3,73.52,.light,solid:false)
        }
    }

    // The 4F plan turns twice between the atrium glazing and the escalator.
    // Keep the direct route to West 3 indoors, with the doors facing the deck.
    private func westArrivalGallery() {
        let u = World.upper
        let a = P2(30,84), b = P2(21.5,75.5), c = P2(35,62)
        let site = [a,b,c,P2(48.6,62),P2(48.6,84)]
        area("West 4F Gallery","西展示棟 4階",2,site,.west,label:false)
        // Continue the finish up to the shaft on all four sides.
        for part in [[a,b,c,P2(42.13,62),P2(42.13,84)],rect(42.13,44.87,62,75.21),
                     rect(44.87,48.6,62,84),rect(42.13,44.87,77.91,84)] {
            overlay(part,.southStone,y:u+0.034,t:0.025)
        }
        func point(_ p:P2,_ y:Float)->V3 { V3(p.x,y,p.y) }
        func beam(_ p:V3,_ q:V3,_ w:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:p,p1:q,width:w,height:h,mat:mat))
        }
        func height(_ p:P2)->Float { 20.8+(84-p.y)*0.28 }
        func top(_ p:P2)->V3 { point(p,height(p)) }
        // Taper the roof back to the flat soffit over the 4F gallery.
        for i in 1...3 { roofFolds.append((top(a),top(site[i]),top(site[i+1]))) }
        for i in 0...22 {
            let z = 62+Float(i)
            let x = z<75.5 ? 97-z : z-54
            let l = top(P2(x,z)), r = top(P2(48.6,z))
            beam(l,r,0.06,0.075,.shellMetal)
            if i%4 == 1 {
                let down = V3(0,0.42,0)
                beam(l-down,r-down,0.27,0.42,.wallPanel)
                beam(l-down+V3(2,-0.05,0),r-down-V3(2,-0.05,0),0.11,0.06,.light)
            }
        }
        // Recessed doors under continuous fanlights. The long face above
        // the escalator stays glazed all the way to the rising roof.
        func facade(_ start:P2,_ end:P2,_ count:Int,_ entrance:Bool) {
            let v = end-start
            let len = simd_length(v)
            let center = len*0.7
            let w:Float = 4
            let doors = entrance ? [Door(center,w,3.18)] : []
            wall(start,end,u,20.35,.clearPane,doors:doors,t:0.1)
            let n = P2(v.y,-v.x)/len
            for i in 0...count {
                let t = Float(i)/Float(count), p = start+v*t
                let low = entrance && abs(t*len-center)<w/2 ? u+3.18 : u
                let q = p+n*0.072
                box(q.x-0.064,q.x+0.064,low,height(p),q.y-0.064,q.y+0.064,.pierFrame,solid:false)
                if i == count { break }
                let next = start+v*(Float(i+1)/Float(count))
                rooftopPanes.append((point(p,20.35),point(next,20.35),top(next),top(p)))
                beam(top(p),top(next),0.54,0.21,.steel)
                for h:Float in [21.9,23.5,25.1] where height(p)>h && height(next)>h {
                    beam(point(p,h),point(next,h),0.09,0.09,.steel)
                }
            }
            for h:Float in [18.18,20.31] {
                beam(point(start,h),point(end,h),0.18,0.13,.steel)
            }
            let lip = n*0.68
            beam(top(start)+V3(lip.x,-0.07,lip.y),top(end)+V3(lip.x,-0.07,lip.y),1.13,0.24,.wallPanel)
            if entrance { westTerraceDoors(start+v*0.7,v/len,n) }
        }
        facade(a,b,10,true)
        facade(b,c,15,false)
        wallX(z:62,35,48.6,u,26.96,.wallPanel,doors:[Door(38.25,6.5,4.1)],t:0.16)
        // The paired diagonal rows continue from the stair opening
        // towards the lift. Two more posts flank the terrace return.
        for p in [P2(39.36,74),P2(42.39,71),P2(45.42,68),P2(39.47,68.1),
                  P2(42.5,65.05),P2(33.46,74.38),P2(30.3,83.35),P2(27.4,80.43)] {
            let h = height(p)
            columns(xs:[p.x],zs:[p.y],u,h-0.1,size:0.58,round:true,mat:.wallPanel)
            columns(xs:[p.x],zs:[p.y],u,u+0.19,size:0.64,round:true,mat:.steel)
            columns(xs:[p.x],zs:[p.y],h-0.27,h+0.1,size:0.72,round:true,mat:.shellMetal)
        }
        for x:Float in [35.36,46.5] {
            columns(xs:[x],zs:[63.14],u,26.61,size:0.58,round:true,mat:.canopy)
        }
        // The deck edge retreats behind the lower glazed arrival lobby.
        let outline = [P2(-30,62),P2(-30,64),P2(-20.5,73.5),P2(21.5,73.5),b]
        for (p,q) in zip(outline,outline.dropFirst()) {
            wall(p,q,u-0.8,u+1.16,.wallPanel,t:0.23)
            beam(point(p,u+1.16),point(q,u+1.16),0.34,0.09,.steel)
            beam(point(p,u-0.9),point(q,u-0.9),0.38,0.12,.pierFrame)
        }
        // Continue the curtain wall around the stair return, aligned
        // with the diagonal edge of the terrace above the 2F entrance.
        let start = P2(-27,67), end = P2(-20.5,73.5)
        westAtriumGlazing(start,end,World.deck,12.44,7)
        for y:Float in [8.85,10.61] {
            beam(point(start,y),point(end,y),0.18,0.1,.steel)
        }
        wall(start,end,12.44,14.2,.pierFrame,t:0.18)
        // Glazed 2F entrance underneath the setback, with the route from
        // the plaza kept clear at the junction with the South Concourse.
        let d = World.deck
        for (l,r,z):(Float,Float,Float) in [(-20.5,0.5,73.5),(0.5,21.5,73.5)] {
            let x = (l+r)*0.5
            wallX(z:z,l,r,d,12.46,.clearPane,doors:[Door(x,5.25,3.2)],t:0.1)
            for i in 0...16 {
                let t = l+Float(i)*1.3125
                box(t-0.06,t+0.06,abs(t-x)<2.6 ? d+3.2 : d,12.45,z-0.12,z+0.12,.steel,solid:false)
            }
            for h:Float in [8.8,10.56,12.3] { box(l,r,h,h+0.1,z-0.1,z+0.1,.steel,solid:false) }
            box(l,r,12.54,14.2,z-0.09,z+0.09,.pierFrame,solid:false)
        }
    }

    // The exposed sides face the terrace. The other two faces start at
    // the gallery roof and form a clerestory over the hall entrances.
    private func westAtriumGlazing(_ a:P2,_ b:P2,_ low:Float,_ high:Float,_ bays:Int,_ mat:Mat = .clearPane) {
        let length = simd_distance(a,b)
        let axis = (b-a)/length
        let normal = P2(-axis.y,axis.x)
        func run(_ y:Float,_ width:Float,_ height:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(a.x,y,a.y),p1:V3(b.x,y,b.y),width:width,height:height,mat:mat))
        }
        wall(a,b,low,high,mat,t:0.08)
        run(low,0.21,0.16,.steel)
        run(high-0.23,0.24,0.23,.canopy)
        for i in 0...bays {
            let p = a+axis*(length*Float(i)/Float(bays))
            let half:Float = i.isMultiple(of:4) ? 0.072 : 0.038
            let q = axis*half, r = normal*0.098
            prism([p-q-r,p+q-r,p+q+r,p-q+r],low,high,.shellMetal,solid:false)
            if i.isMultiple(of:4) {
                let center = p+normal*0.12
                box(center.x-0.045,center.x+0.045,low,high,center.y-0.045,center.y+0.045,.canopy,solid:false)
            }
        }
        let bars:[Float] = mat == .westSash ? [15.23,17.94] : [16.06,18.23,20.61,23.0]
        for y in bars where y>low && y<high {
            run(y,0.146,0.07,.steel)
        }
    }

    // The four repeated wall segments are the 13.49 m service cores in
    // PlanWalls.f4. Keep the stair and hall door recesses between them clear.
    private func westGalleryGrilles() {
        let u = World.upper
        for (start,tangent) in [(P2(-9.24,140.61),P2(1,0)),(P2(11.14,140.61),P2(1,0)),
                                (P2(42.38,88.99),P2(0,1)),(P2(42.38,109.36),P2(0,1))] {
            let inward = P2(-tangent.y,-tangent.x)
            func trim(_ a:Float,_ b:Float,_ y:Float,_ h:Float,_ depth:Float,_ width:Float,_ mat:Mat) {
                let p = start+inward*depth+tangent*a, q = start+inward*depth+tangent*b
                beams.append(Beam(p0:V3(p.x,u+y,p.y),p1:V3(q.x,u+y,q.y),width:width,height:h,mat:mat))
            }
            trim(0,13.49,0.025,0.14,0.016,0.045,.steel)
            trim(0,13.49,4.21,0.12,0.027,0.065,.westLining)
            for i in 0..<5 {
                let x = (Float(i)+0.5)*(13.49/5)
                trim(x-0.18,x+0.18,0.38,3.65,0.019,0.055,.dark)
                for sign:Float in [-1,1] {
                    let edge = x+sign*0.185
                    trim(edge-0.018,edge+0.018,0.35,3.71,0.045,0.056,.rail)
                }
                for j in 0..<31 {
                    trim(x-0.17,x+0.17,0.42+Float(j)*0.117,0.018,0.059,0.041,.westLining)
                }
            }
        }
    }

    private func westAtrium() {
        let u = World.upper
        let bottom: Float = 23, cap: Float = 25.6
        let cx: Float = 8, cz: Float = 107.3
        func member(_ a: V3, _ b: V3, _ size: Float, _ mat: Mat = .canopy) {
            beams.append(Beam(p0: a, p1: b, width: size, height: size, mat: mat))
        }
        // Smooth cylindrical supports with formwork joints at the lift lines.
        func pier(_ x:Float,_ z:Float,_ diameter:Float) {
            let r = diameter/2
            let circle = (0..<36).map { i -> P2 in
                let a = Float(i)*Float.pi/18
                return P2(x+r*cos(a),z+r*sin(a))
            }
            prism(circle,0,u-0.65,.wallPanel)
            for y:Float in [0.06,2.85,5.7,8.55,11.4] {
                let ring = circle.map { $0+($0-P2(x,z))*0.009 }
                prism(ring,y,y+0.022,.steel,solid:false)
            }
        }
        for s: Float in [-1, 1] {
            for z:Float in [85.3,104.8,109.8,129.3] { pier(cx+s*22,z,1.26) }
            for x:Float in [5.5,10.5] { pier(x,cz+s*22,1.1) }
        }
        // Facing the 1F exit from the central granite diamond.
        for x:Float in [5.5,10.5] {
            sign("Atrium column West",x,1.98,85.3,yaw:south,width:1.29,height:1.92)
            box(x-0.04,x+0.04,4.74,5.18,85.74,86.44,.steel,solid:false)
        }
        box(5.02,10.98,3.83,5.16,86.42,86.55,.shellMetal,solid:false)
        sign("Atrium arrival directory",8,4.495,86.57,yaw:south,width:5.91,height:1.3)
        box(5.14,10.86,3.806,3.832,86.45,86.52,.light,solid:false)
        // Gallery edge, recessed lighting, spotlights and perimeter V supports.
        for side in 0..<4 {
            func at(_ a: Float, _ y: Float, _ r: Float) -> V3 {
                switch side {
                case 0: return V3(cx + a, y, cz - r)
                case 1: return V3(cx + r, y, cz + a)
                case 2: return V3(cx - a, y, cz + r)
                default: return V3(cx - r, y, cz - a)
                }
            }
            func strip(_ r: Float, _ y: Float, _ w: Float, _ h: Float, _ mat: Mat, _ half: Float = 20.5) {
                beams.append(Beam(p0: at(-half, y, r), p1: at(half, y, r), width: w, height: h, mat: mat))
            }
            if side == 2 {
                box(-8.3, 28.5, 12.5, 14.96, 127.63, 129.5, .wallPanel, solid: false)
            } else { strip(21.26, 12.5, 1.86, 2.46, .wallPanel) }
            let end:Float = side == 2 ? 16.3 : 20.5
            beams.append(Beam(p0:at(-20.5,12.86,20.29),p1:at(end,12.86,20.29),width:0.12,height:0.1,mat:.dark))
            if side != 2 { strip(20.3, 14.92, 0.18, 0.08, .steel) }
            for k in -4...4 where side != 2 || k < 4 {
                let a = Float(k) * 4.5
                let normal = at(0,0,0)-at(0,0,1)
                let face = at(a,13.77,20.305)
                let radius:Float = (side == 2 && abs(k) <= 2) ? 0.255 : 0.176
                airOutlets.append((face,P2(normal.x,normal.z),radius))
            }
            // Paired V supports on a shared shoe, with the outer braces
            // kept inside the curtain wall and clear of the walking lane.
            let radius:Float = side == 2 || side == 1 ? 21.49 : 22
            for k in -1...1 {
                let a = Float(k)*14.67
                let foot = at(a,u,radius+0.2)
                box(foot.x-0.46,foot.x+0.46,u,u+0.18,foot.z-0.46,foot.z+0.46,.pierFrame)
                box(foot.x-0.39,foot.x+0.39,u+0.18,u+0.55,foot.z-0.39,foot.z+0.39,.steel)
                for sign:Float in [-1,1] {
                    let base = a+sign*0.12
                    let tip = a+sign*6.1
                    let near = at(base,u+0.35,radius), far = at(base,u+0.35,radius+0.4)
                    let end = at(tip,bottom,21.55)
                    member(near,end,0.45,.portalRod)
                    member(far,end,0.24,.portalRod)
                    member(near,near+(end-near)*0.043,0.48,.portalRod)
                    for offset:Float in [-0.34,0.74] {
                        let bolt = at(a+sign*0.365,u+0.18,radius+offset*0.64+0.08)
                        member(bolt,bolt+V3(0,0.09,0),0.061,.portalRod)
                    }
                }
            }
            for j in 0...16 {
                let a = Float(j-8)*2.75
                let y = j.isMultiple(of:2) ? bottom : cap
                member(at(a,y,21.55),at(a,y,22),0.16,.portalRod)
            }
            member(at(-22,bottom,21.55),at(22,bottom,21.55),0.4,.portalRod)
            member(at(-22,cap,21.55),at(22,cap,21.55),0.32,.portalRod)
            for k in 0..<12 {
                let a = -22 + Float(k) * (44 / 12)
                let high = k.isMultiple(of: 2)
                member(at(a, high ? bottom : cap, 21.55), at(a + 44 / 12, high ? cap : bottom, 21.55), 0.19,.portalRod)
            }
        }
        // A continuous ceiling above the perimeter aisles, with an opening
        // for the escalator landing in the west fascia.
        for p in [rect(-27, -12.5, 62, 141), rect(28.4,42.13,62,141),
                  rect(42.13,43,62,75.21), rect(42.13,43,77.91,141),
                  rect(-12.5, 28.4, 62, 86.9), rect(-12.5, 28.4, 127.7, 141)] {
            prism(p, 12.43, 12.5, .ceiling, solid: false)
        }
        for x in stride(from: Float(-24), through: 41, by: 4) {
            for z in stride(from: Float(65), through: 140, by: 4) where x < -13 || x > 29 || z < 86 || z > 128 {
                let disk = (0..<16).map { i -> P2 in
                    let angle = Float(i)*Float.pi/8
                    return P2(cos(angle),sin(angle))
                }
                prism(disk.map { P2(x,z)+$0*0.157 },12.399,12.431,.steel,solid:false)
                prism(disk.map { P2(x,z)+$0*0.115 },12.388,12.4,.light,solid:false)
            }
        }
        westMarkerFrames()
        westGalleryTrim()
        for s:Float in [-1,1] {
            for x:Float in [-14,30] {
                for z:Float in [85.3,129.3] { atriumSconce(x,z,P2(0,s),0.63) }
                atriumSconce(x,cz+s*2.5,P2(0,s),0.63)
            }
            for z:Float in [85.3,129.3] { atriumSconce(cx+s*2.5,z,P2(s,0),0.55) }
        }
        // West Halls identification above the public display. Keep the
        // passage axis open between the two screen supports.
        for side:Float in [-1,1] {
            let x = 8+side*1.55
            columns(xs:[x],zs:[129.3],0,6.11,size:0.32,round:true,mat:.steel)
            columns(xs:[x],zs:[129.3],0,0.4,size:0.65,round:true,mat:.concrete)
            box(x-0.17,x+0.17,3.58,5.4,129.02,129.19,.dark,solid:false)
            let board = 8+side*0.925
            box(board-0.89,board+0.89,9.54,12.37,128.98,129.54,.canopy,solid:false)
            sign("Atrium West Halls",board,10.95,128.95,yaw:north,width:1.76)
        }
        box(6.07,9.93,6.1,9.43,128.74,129.75,.dark,solid:false)
        box(6.13,9.87,6.65,9.36,128.69,128.74,.darkGlass,solid:false)
        box(6.08,9.92,6.13,6.63,128.67,128.74,.light,solid:false)
        box(6.65,9.35,5.31,6.1,129,129.6,.steel,solid:false)
        for dx:Float in [-0.99,-0.33,0.33,0.99] {
            airOutlets.append((V3(8+dx,5.7,128.99),P2(0,-1),0.28))
        }
        westGalleryGrilles()
        // High grille rows above the service cores.
        for j in -6...6 {
            let delta = Float(j)*2.85
            let x = 8+delta, z = 107.3+delta
            for offset:Float in [-0.44,0.44] {
                airOutlets.append((V3(x+offset,u+4.95,140.49),P2(0,-1),0.18))
                airOutlets.append((V3(42.49,u+4.95,z+offset),P2(-1,0),0.18))
            }
        }
        // The 1F and 4F comb lines are on opposite sides of the column
        // centreline at z=107.3. The upper deck starts at the last tread.
        let foot:Float = 97.95, head:Float = 125.45, gallery:Float = 127.7
        let axis:Float = -10.5
        for side:Float in [-1,1] {
            let x = axis+side*0.805
            westMovingLane(head:P2(x,head),foot:P2(x,foot),height:u,up:side>0,openFrame:true)
        }
        floor(rect(-12.5,-8.3,head,gallery),y:u,.concrete,thickness:0.24)
        overlay(rect(-12.5,-8.3,head,gallery),.southStone,y:u)
        // Keep the return truss tied to the short landing as the two
        // inclined chords rise from beside the lower comb.
        func frame(_ x:Float,_ index:Int,_ offset:Float) -> V3 {
            let t = Float(min(index,18))/18
            let z = foot+(head-foot)*t+(gallery-head)*Float(max(index-18,0))/2
            return V3(x,u*t+offset,z)
        }
        for side:Float in [-1,1] {
            let x = axis+side*1.66
            for y:Float in [-1.21,-0.05] {
                member(frame(x,0,y),frame(x,18,y),0.215,.portalRod)
                member(frame(x,18,y),frame(x,20,y),0.215,.portalRod)
            }
            for i in 0..<20 {
                let even = i.isMultiple(of:2)
                member(frame(x,i,even ? -1.21 : -0.05),frame(x,i+1,even ? -0.05 : -1.21),0.142,.portalRod)
            }
            for i in 0...18 {
                member(frame(x,i,0),frame(x,i,0.76),0.043,.portalRod)
            }
            for y:Float in [0.15,0.76] { member(frame(x,0,y),frame(x,18,y),0.058,.portalRod) }
        }
        for i in stride(from:2,through:20,by:2) {
            member(frame(axis-1.66,i,-1.21),frame(axis+1.66,i,-1.21),0.139,.portalRod)
        }

        // Paired diagonal grids meet at round connector nodes. The lower
        // chords carry the lamp tracks, the upper chords the glazed roof.
        let step:Float = 44/16
        func node(_ i:Int,_ j:Int) -> V3 {
            V3(cx-22+Float(i)*step,(i+j).isMultiple(of:2) ? bottom : cap,cz-22+Float(j)*step)
        }
        func tube(_ a:V3,_ b:V3,_ diameter:Float) {
            member(a,b,diameter,.portalRod)
        }
        for i in 0...16 {
            for j in 0...16 {
                let a = node(i,j)
                atriumJoints.append(a)
                for k in [-1,1] where i<16 && (0...16).contains(j+k) {
                    let b = node(i+1,j+k)
                    tube(a,b,0.155)
                    if a.y == bottom && k == 1 {
                        // Paired edge channels, suspended cable tray and
                        // transverse brackets with a lamp between each pair.
                        let normal = V3(0.707107,0,-0.707107)
                        for side:Float in [-1,1] {
                            let offset = normal*(side*0.33)+V3(0,0.27,0)
                            member(a+offset,b+offset,0.075,.steel)
                            tube(a+offset+V3(0,0.42,0),b+offset+V3(0,0.42,0),0.033)
                            for t:Float in [0,0.5] {
                                let p = a+(b-a)*t
                                tube(p,p+offset,0.044)
                                tube(p+offset,p+offset+V3(0,0.42,0),0.033)
                            }
                            let lamp = (a+b)/2+normal*(side*0.27)
                            box(lamp.x-0.21,lamp.x+0.21,bottom-0.11,bottom+0.19,lamp.z-0.21,lamp.z+0.21,.steel,solid:false)
                            box(lamp.x-0.184,lamp.x+0.184,bottom-0.13,bottom-0.109,lamp.z-0.184,lamp.z+0.184,.light,solid:false)
                        }
                        for k in 0..<12 {
                            let p = a+(b-a)*(Float(k)/12)+V3(0,0.29,0)
                            member(p-normal*0.34,p+normal*0.34,0.039,.truss)
                        }
                    }
                }
                if i<16 { tube(a,node(i+1,j),0.11) }
                if j<16 { tube(a,node(i,j+1),0.11) }
            }
        }
        // Glazing bars over the truss chords and a translucent daylight layer.
        for k in 0...32 {
            let delta = Float(k) * step / 2
            member(V3(-14 + delta, cap + 0.15, 85.3), V3(-14 + delta, cap + 0.15, 129.3), 0.075, .steel)
            member(V3(-14, cap + 0.15, 85.3 + delta), V3(30, cap + 0.15, 85.3 + delta), 0.075, .steel)
            // Pressure caps directly above the 1.375 m interior grid.
            let half:Float = k.isMultiple(of:4) ? 0.053 : 0.031
            let x = -14+delta, z = 85.3+delta
            box(x-half,x+half,cap+0.29,cap+0.385,85.3,129.3,.shellMetal,solid:false)
            box(-14,30,cap+0.29,cap+0.371,z-half,z+half,.shellMetal,solid:false)
        }
        box(-14,30,cap+0.23,cap+0.3,85.3,129.3,.westSkylight,solid:false)
        // Two sides face the roof terrace. The other two continue above the
        // enclosed fourth-floor galleries leading to West 3 and 4.
        westAtriumGlazing(P2(-14.8,129),P2(-14.8,84),u,u+5.44,32,.westSash)
        westAtriumGlazing(P2(-14.8,84),P2(30,84),u,u+5.44,32,.westSash)
        // The paired exits sit between the fourth and fifth columns.
        let start = P2(-14.8,129), end = P2(-31,145.2)
        let diagonal = simd_normalize(end-start)
        let outside = P2(diagonal.x,-diagonal.y)
        let doorOffset:Float = 15.15
        wall(start,end,u,u+5.57,.clearPane,doors:[Door(doorOffset,4,3.18)],t:0.1)
        westTerraceDoors(start+diagonal*doorOffset,diagonal,outside)
        for i in 0..<6 {
            let along = doorOffset+(Float(i)-3.5)*3.56
            for depth:Float in [0.48,2.24] {
                let p = start+diagonal*along-outside*depth
                let t = (-14.9-p.x)/16.2
                let top = u+westGalleryRise(t)-0.16
                columns(xs:[p.x],zs:[p.y],u,top,size:0.58,round:true,mat:.wallPanel)
                columns(xs:[p.x],zs:[p.y],top-0.17,top+0.15,size:0.73,round:true,mat:.shellMetal)
                columns(xs:[p.x],zs:[p.y],u,u+0.18,size:0.64,round:true,mat:.steel)
            }
        }
        // Carry the arrival paving around the inner rim up to the
        // recessed room floors. Leave the terrace finish outside the glass.
        for piece in [rect(-14.8,28.4,84,86.9),rect(-14.8,-12.5,86.9,127.7),
                      rect(28.4,42.5,84,127.7),pts(-14.8,127.7,42.5,127.7,42.5,140.5,
                      -26.3,140.5,-14.8,129)] {
            overlay(piece,.southStone,y:u+0.034,t:0.025)
        }
        westArrivalGallery()
        let galleryRoofs = [rect(-14.9,48.6,129,145.2),
                            rect(30, 48.6, 84, 129)]
        for p in galleryRoofs {
            prism(p, u + 5.5, u + 5.8, .roof, solid: false)
            prism(p, u + 5.41, u + 5.49, .ceiling, solid: false)
        }
        box(42.5, 48.6, u + 4.6, u + 5.41, 84, 147, .wallPanel, solid: false)

        for z in [Float(86.5), 128.9] {
            sign("西3", 42.32, u + 3.55, z, yaw: west, width: 5)
        }
        for x in [Float(-13.5), 30.8] {
            sign("西4", x, u + 3.55, 140.32, yaw: north, width: 5)
        }
        for x in [Float(33), 37, 41] {
            for z in stride(from: Float(86), through: 128, by: 4) {
                box(x - 0.15, x + 0.15, u + 5.36, u + 5.42, z - 0.15, z + 0.15, .light, solid: false)
            }
        }
        for z in [Float(132), 136, 140] {
            for x in stride(from: Float(-11), through: 42, by: 4) {
                box(x - 0.15, x + 0.15, u + 5.36, u + 5.42, z - 0.15, z + 0.15, .light, solid: false)
            }
        }
        box(-14.8, -14, cap + 0.22, cap + 0.3, 84, 129.3, .glass, solid: false)
        box(-14, 30, cap + 0.22, cap + 0.3, 84, 85.3, .glass, solid: false)
        westAtriumGlazing(P2(30,84),P2(30,129.3),u+5.8,cap+0.3,32)
        westAtriumGlazing(P2(30,129.3),P2(-14.8,129.3),u+5.8,cap+0.3,32)
    }

    private static let westSidePiers:[Float] = [78.7,90.6,101.7,112,122.8,134.5,145.9,155.6,166.9,178.6,190]
    private static let westEndPiers:[Float] = [-34,-23.3,-11.8,-0.3,11.2,22.8,34.5,46,57.7,69.3,81,92.4]

    // Wall runs in local coordinates. Tangent goes down the hall, normal
    // points into the clear floor. Keep the access bays open below the soffit.
    private func westElevation(_ origin: P2, _ tangent: P2, _ normal: P2, _ length: Float,
                               level: Float, hall: Int, loading: Bool) {
        func at(_ s: Float, _ d: Float) -> P2 { origin + tangent * s + normal * d }
        func block(_ a: Float, _ b: Float, _ front: Float, _ back: Float,
                   _ y: Float, _ top: Float, _ mat: Mat) {
            let p = at(a, front), q = at(b, back)
            box(min(p.x, q.x), max(p.x, q.x), level + y, level + top,
                min(p.y, q.y), max(p.y, q.y), mat, solid: false)
        }
        let n = Int((length / 5.5).rounded()), step = length / Float(n)
        if loading {
            let sill: Float = level > 0 ? 6.6 : 7.45
            block(0, length, 0.26, 0.98, sill, 11.6, .wallPanel)
            do {
                // Continuous low service fascia. Return the jambs around each
                // truck opening, leaving the entire 7.4 m span unobstructed.
                let side = tangent.y == 1
                let centers:[Float]
                if hall >= 3 {
                    centers = side ? [22,66,109.7] : [22,66.3,110.7]
                } else {
                    centers = side ? [19.4,63.4,107.1] : [19.1,63.7]
                }
                let head:Float = hall >= 3 ? 4.7 : (side && hall == 2 ? 4.1 : 6)
                var start:Float = 0
                for center in centers {
                    let left = center-3.7, right = center+3.7
                    block(start,left,0.25,0.48,0.02,sill,.hallBase)
                    block(left,right,0.25,0.48,head,sill,.hallBase)
                    block(left,right,0.48,0.64,head,head+0.24,.truss)
                    for t in [left-0.18,right+0.18] {
                        block(t-0.18,t+0.18,0.25,0.72,0.02,sill,.wallPanel)
                        block(t-0.1,t+0.1,0.72,0.77,0.06,1.3,.steel)
                    }
                    block(left,right,0.1,0.17,head-1.6,head-1.49,.steel)
                    start = right
                }
                block(start,length,0.25,0.48,0.02,sill,.hallBase)
            }
            // Folded lining over the loading aisle. Both upper runs
            // meet at the 98.6 / 196.5 corner along a common mitre.
            let upper = hall >= 3
            let foot:Float = upper ? 1.64 : 1.16
            let lip:Float = upper ? 4.52 : 3.4
            let crown:Float = upper ? 11.8 : 11.58
            let slope = (lip-foot)/(crown-sill)
            let corner = simd_dot(P2(98.6,196.5)-origin,tangent)
            let end = upper ? corner-lip : length
            func point(_ t:Float,_ depth:Float,_ y:Float) -> V3 {
                let v = at(t,depth)
                return V3(v.x,level+y,v.y)
            }
            func lining(_ t:Float,_ y:Float) -> V3 {
                let r = foot+slope*(y-sill)
                return point(t+(upper ? (lip-r)*t/end : 0),r,y)
            }
            func sheet(_ a:V3,_ b:V3,_ c:V3,_ d:V3) {
                let facing = V3(normal.x,0,normal.y)
                if simd_dot(simd_cross(b-a,c-a),facing)>0 {
                    bridgeFaces.append((a,b,c,d,.westSoffit))
                } else {
                    bridgeFaces.append((b,a,d,c,.westSoffit))
                }
            }
            sheet(lining(0,sill),lining(end,sill),lining(end,crown),lining(0,crown))
            for t in [Float(0),end] {
                if upper && t==end { continue }
                bridgeFaces.append((point(t,0.97,sill),lining(t,sill),lining(t,crown),
                                    point(t,0.97,crown),.westSoffit))
            }
            block(0,end,0.97,lip,crown,upper ? 13 : 12,.wallPanel)
            block(0,end,lip-0.1,lip+0.05,crown,crown+0.16,.pierFrame)
            block(0,length,0.26,foot+0.06,sill-0.12,sill,.truss)
            // Fit outlets between the actual pier centres. The two
            // projecting service cores take the place of a nozzle pair.
            var stations:[Float] = []
            if upper {
                let posts = hall == 3 ? [origin.y]+Self.westSidePiers : Self.westEndPiers
                for (a,b) in zip(posts,posts.dropFirst()) {
                    for fraction:Float in [0.25,0.75] {
                        let station = a+(b-a)*fraction
                        if hall == 4 && (abs(station-8.3)<2.6 || abs(station-52.3)<2.6) { continue }
                        stations.append(station-simd_dot(origin,tangent))
                    }
                }
            } else {
                stations = (0..<n).map { (Float($0)+0.5)*step }
            }
            let direction = simd_normalize(V3(normal.x,-slope,normal.y))
            let height = sill+(crown-sill)*0.49
            for a in stations {
                let root = point(a,foot+(height-sill)*slope,height)
                let outlet = root+direction*1.16
                beams.append(Beam(p0:root-direction*0.04,p1:outlet,width:0.56,height:0.56,mat:.westNozzle))
                let mid = foot*0.64
                block(a-0.68,a+0.68,mid-0.15,mid+0.15,sill-0.16,sill-0.12,.eastGlow)
            }
        } else {
            block(0, length, 0.27, 1.2, 4.52, 4.88, .concrete)
            if hall >= 3 {
                block(0,length,0.28,0.59,4.88,5.8,.wallPanel)
                block(0,length,0.28,0.59,10.6,13,.wallPanel)
                // Cap the 5F meeting-room ribbon without covering its glazing.
                let start:Float = hall == 3 ? 27.7 : 27.3
                // Fixed opaque panels over the gallery doors continue the
                // same sill and head lines as the clear meeting-room windows.
                let first:Float = hall == 3 ? 5.5 : 0
                block(first,start,0.6,8.1,5.8,10.61,.wallPanel)
                block(first,start,8.1,8.26,7.29,9.62,.steel)
                for k in 0..<10 {
                    let step = (start-first)/10
                    let t = first + Float(k)*step
                    block(t+0.07,t+step-0.07,8.26,8.32,7.44,9.47,.wallPanel)
                }
                block(first,length,0.6,8.23,10.61,13,.wallPanel)
                block(first,length,8.23,8.39,10.63,11.47,.steel)
                block(first,length,8.13,8.41,5.62,5.86,.wallPanel)
                for t in stride(from:first+1.4,to:length,by:2.8) {
                    block(t-0.29,t+0.29,5.1,5.68,5.72,5.8,.eastGlow)
                }
                for station:Float in [22.0,66.0] {
                    let marker = at(station,8.54)
                    block(station-2.81,station+2.81,8.38,8.5,10.15,12.91,.steel)
                    sign("West Hall \(hall) corner",marker.x,level+11.53,marker.y,
                         yaw:atan2(normal.x,normal.y),width:5.5,height:2.60)
                }
                return
            }
            let end: Float = tangent.y == 1 ? 49.1 : 17.5
            block(0, end, 0.28, 0.59, 4.88, 11.9, .wallPanel)
            block(0, end, 0.59, 0.74, 8.08, 9.52, .hallWall)
            block(0, end, 0.59, 0.74, 5.1, 5.28, .steel)
            for i in 0..<n {
                let a = step * Float(i)
                if a+step > end+0.3 { break }
                block(a + 0.1, a + step - 0.1, 0.6, 0.67, 5.32, 7.99, .cityGlass)
                for k in 0..<3 {
                    let t = a + Float(k) * step / 3
                    block(t, t + 0.09, 0.66, 0.77, 5.29, 8.1, .truss)
                }
                block(a, a + 0.18, 0.6, 0.81, 5.29, 8.12, .steel)
                block(a + 2, a + 3, 0.6, 0.75, 4.46, 4.52, .light)
            }
        }
    }

    private func westHallWalls() {
        let u = World.upper
        for i in 0...1 {
            let s: Float = i == 0 ? 1 : -1
            let edge: Float = i == 0 ? 48.6 : -32
            let outer: Float = i == 0 ? 98.6 : -82
            westElevation(P2(edge, 63.3), P2(0, 1), P2(s, 0), 82.4, level: 0, hall: i + 1, loading: false)
            westElevation(P2(8.3 + s * 3, 147.3), P2(s, 0), P2(0, 1), 35.4, level: 0, hall: i + 1, loading: false)
            westElevation(P2(outer, 65.9), P2(0, 1), P2(-s, 0), 125.8, level: 0, hall: i + 1, loading: true)
            westElevation(P2(8.3 + s * 3, 196.5), P2(s, 0), P2(0, -1), 82.1, level: 0, hall: i + 1, loading: true)
            // West 2 interior photograph. Two equal returns frame a projecting
            // lookout at the inside corner, above the solid service core.
            let corner = P2(i == 0 ? 55.4 : -38.8,154.3)
            for side in [true,false] {
                let along = side ? P2(0,-1) : P2(-s,0)
                let out = side ? P2(s,0) : P2(0,1)
                func part(_ a:Float,_ b:Float,_ lo:Float,_ hi:Float,_ back:Float,_ front:Float,_ mat:Mat) {
                    let p = corner + along*a + out*back
                    let q = corner + along*b + out*front
                    box(min(p.x,q.x),max(p.x,q.x),lo,hi,min(p.y,q.y),max(p.y,q.y),mat,solid:false)
                }
                part(0,8.45,4.8,12,side ? -0.25 : -2.32,0.02,.hallBase)
                part(0,0.25,0,12,0.02,0.09,.wallPanel)
                part(1.45,6.95,4.55,8.02,0.02,0.36,.steel)
                part(1.58,6.82,4.69,7.88,0.36,0.39,.cityGlass)
                for t:Float in [1.55,3.32,5.08,6.85] {
                    part(t-0.055,t+0.055,4.6,7.96,0.39,0.46,.truss)
                }
                part(1.48,6.92,6.56,6.67,0.39,0.46,.truss)
                part(1.4,7,8.52,11.28,0.02,0.21,.steel)
                let center = corner + along*4.2 + out*0.23
                sign("West Hall \(i+1) corner",center.x,9.9,center.y,
                     yaw:side ? (i == 0 ? east : west) : south,width:5.38,height:2.56)
            }
        }
        westElevation(P2(48.6, 63.3), P2(0, 1), P2(1, 0), 83.2, level: u, hall: 3, loading: false)
        westElevation(P2(-35.7, 147), P2(1, 0), P2(0, 1), 84.3, level: u, hall: 4, loading: false)
        westElevation(P2(98.6, 63.3), P2(0, 1), P2(-1, 0), 132, level: u, hall: 3, loading: true)
        westElevation(P2(-35.7, 196.5), P2(1, 0), P2(0, -1), 132, level: u, hall: 4, loading: true)
    }

    private func westUpperDetails() {
        let u = World.upper
        // Cross girders at the ends of the 44 m bays. Five recessed lights
        // under each span and a narrow, backlit maintenance walk on top.
        for (across,axis): (Bool,Float) in [(true,107.3),(true,151.3),(false,52.3),(false,8.3)] {
            let start:Float = across ? 52.3 : 151.3
            func part(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ y:Float,_ top:Float,_ mat:Mat) {
                if across { box(a,b,u+y,u+top,axis+c,axis+d,mat,solid:false) }
                else { box(axis+c,axis+d,u+y,u+top,a,b,mat,solid:false) }
            }
            part(start,start+44,-0.92,0.92,13,14.48,.wallPanel)
            for side:Float in [-1,1] {
                let offset = side*1.34
                part(start,start+44,offset-0.41,offset+0.41,13.7,13.78,.steel)
                part(start,start+44,offset-0.07,offset+0.07,14.33,14.43,.eastDaylight)
                for i in 0..<16 {
                    let t = start+Float(i)*2.75
                    part(t,t+0.06,offset-0.035,offset+0.035,13.78,14.4,.truss)
                }
            }
            for i in 0..<5 {
                let t = start+4.4+Float(i)*8.8
                part(t-0.39,t+0.39,-0.39,0.39,12.96,13,.steel)
                part(t-0.27,t+0.27,-0.27,0.27,12.92,12.96,.westLamp)
            }
        }
        // Ladder trays follow the bay perimeter just above the lowest
        // chord. The intermittent brackets tie them to the upper frame.
        for bay in westBays {
            for side:Float in [-1,1] {
                for alongX in [true,false] {
                    func rack(_ p:Float,_ q:Float,_ y:Float)->V3 {
                        let offset = side*(19.86+q)
                        return bay.point(alongX ? p : offset,alongX ? offset : p,u+y)
                    }
                    func rail(_ a:V3,_ b:V3,_ width:Float,_ height:Float,_ mat:Mat) {
                        beams.append(Beam(p0:a,p1:b,width:width,height:height,mat:mat))
                    }
                    for edge:Float in [-0.52,0.52] {
                        rail(rack(-19.86,edge,13.35),rack(19.86,edge,13.35),0.09,0.18,.dark)
                        rail(rack(-19.86,edge,14.03),rack(19.86,edge,14.03),0.065,0.065,.truss)
                    }
                    for k in 0..<64 {
                        let a = (Float(k)-31.5)*39.72/64
                        rail(rack(a,-0.52,13.35),rack(a,0.52,13.35),0.07,0.08,.dark)
                        if k%4 == 0 {
                            rail(rack(a,0.52,13.36),rack(a+1.24,0.52,14.41),0.075,0.075,.steel)
                            rail(rack(a+1.24,0.52,14.41),rack(a+2.48,0.52,13.36),0.075,0.075,.steel)
                        }
                    }
                    rail(rack(-19.86,0,14.27),rack(19.86,0,14.27),0.23,0.13,.eastDaylight)
                }
            }
        }
        // Windowed corner around the junction of the movable partition
        // and the two meeting-room fronts.
        box(48.6,55.4,u+5.8,u+13,147,154.3,.hallBase,solid:false)
        box(55.4,55.58,u+5.95,u+9.7,147.14,149.64,.steel,solid:false)
        box(55.58,55.63,u+6.08,u+9.57,147.27,149.51,.cityGlass,solid:false)
        box(55.63,55.69,u+8.08,u+8.18,147.23,149.55,.truss,solid:false)
        box(49.22,54.78,u+5.95,u+9.7,154.3,154.58,.steel,solid:false)
        box(49.35,54.65,u+6.08,u+9.57,154.58,154.61,.cityGlass,solid:false)
        for x:Float in [51.1,52.9] {
            box(x-0.05,x+0.05,u+6,u+9.62,154.61,154.66,.truss,solid:false)
        }
        box(49.29,54.71,u+8.08,u+8.18,154.61,154.66,.truss,solid:false)
        for x:Float in [8.3,52.3] {
            // Clad the projecting service piers on the truck-road side.
            box(x-2.1,x+2.1,u,u+13,190.98,196.25,.hallBase)
            for side:Float in [-1,1] {
                box(x+side*1.9-0.09,x+side*1.9+0.09,u,u+13,190.86,190.98,.steel,solid:false)
            }
            sign("West Hall 4 corner",x,u+6.2,190.94,yaw:north,width:3.12,height:1.52)
        }
    }

    private func westUpperBays() {
        let u = World.upper, eave = WestBay.eave
        // Flat roof returns from the structural grid to the exterior walls.
        for p in [rect(48.6, 98.6, 59.5, 63.3), rect(48.6, 52.3, 63.3, 151.3),
                  rect(96.3, 98.6, 63.3, 195.3), rect(-38, -35.7, 147, 195.3),
                  rect(-35.7, 48.6, 147, 151.3), rect(-38, 98.6, 195.3, 196.5)] {
            prism(p, eave - 0.3, eave, .roof, solid: false)
        }
        func web(_ a: V3, _ b: V3, _ w: Float, _ mat: Mat = .truss) {
            beams.append(Beam(p0: a, p1: b, width: w, height: w, mat: mat))
        }
        for bay in westBays {
            // Square lower chord net. Each cell connects to a higher central node.
            func lower(_ i: Int, _ j: Int) -> V3 {
                bay.point(Float(i - 4) * 5.5, Float(j - 4) * 5.5, u + 13)
            }
            func apex(_ i: Int, _ j: Int) -> V3 {
                let x = Float(i) * 5.5 - 19.25, z = Float(j) * 5.5 - 19.25
                let rise = max(0, 1 - (abs(x) + abs(z)) / 22) * 3.35
                return bay.point(x, z, eave - 0.64 + rise)
            }
            for i in 0..<8 {
                for j in 0..<8 {
                    let a = lower(i, j), b = apex(i, j)
                    web(a, lower(i + 1, j), 0.13)
                    web(a, lower(i, j + 1), 0.13)
                    if i < 7 { web(b, apex(i + 1, j), 0.13, .steel) }
                    if j < 7 { web(b, apex(i, j + 1), 0.13, .steel) }
                    for dx in 0...1 {
                        for dz in 0...1 { web(b, lower(i + dx, j + dz), 0.09) }
                    }
                    if i % 2 == 1 && j % 2 == 1 {
                        for dx: Float in [-0.65, 0.65] {
                            for dz: Float in [-0.65, 0.65] {
                                let v = a + V3(dx, 0.29, dz)
                                web(a, v, 0.08, .steel)
                                box(v.x-0.33,v.x+0.33,v.y-0.19,v.y+0.04,v.z-0.33,v.z+0.33,.steel,solid:false)
                                box(v.x-0.26,v.x+0.26,v.y-0.24,v.y-0.19,v.z-0.26,v.z+0.26,.westLamp,solid:false)
                            }
                        }
                    }
                }
            }
            for s: Float in [-1, 1] {
                for t: Float in [-1, 1] {
                    web(bay.point(22 * s, 0, WestBay.lip), bay.point(0, 22 * t, WestBay.lip), 0.22, .wallPanel)
                }
                web(bay.point(22 * s, 0, WestBay.lip), bay.point(0, 0, WestBay.peak), 0.14, .wallPanel)
                web(bay.point(0, 22 * s, WestBay.lip), bay.point(0, 0, WestBay.peak), 0.14, .wallPanel)
            }
        }
        // Close the outer chords and carry the beams through to the piers.
        for bay in westBays {
            for side: Float in [-1, 1] {
                let x = bay.x + 22 * side, z = bay.z + 22 * side
                box(x - 0.14, x + 0.14, u + 13, u + 13.32, bay.z - 22, bay.z + 22, .truss, solid: false)
                box(bay.x - 22, bay.x + 22, u + 13, u + 13.32, z - 0.14, z + 0.14, .truss, solid: false)
            }
        }
        for x: Float in [52.3, 96.3] {
            box(x - 0.32, x + 0.32, u + 13, eave, 59.5, 151.3, .wallPanel, solid: false)
        }
        for z: Float in [151.3, 195.3] {
            box(-38, 98.6, u + 13, eave, z - 0.32, z + 0.32, .wallPanel, solid: false)
        }
        for x: Float in [8.3, 52.3] {
            box(x - 0.76, x + 0.76, u + 13, eave, 147, 196.5, .wallPanel, solid: false)
        }
        westUpperDetails()
        // The upper floor is epoxy with individual service covers.
        for i in 0..<9 {
            let z = 63.3 + Float(i) * 10.9
            for x in stride(from: Float(59), through: 93, by: 3) {
                box(x - 0.8, x + 0.8, u + 0.065, u + 0.075, z - 0.46, z + 0.46, .westCover, solid: false)
            }
        }
        for i in 0..<13 {
            let x = -35.7 + Float(i) * 11
            for z in stride(from: Float(155), through: 191, by: 3) {
                box(x - 0.46, x + 0.46, u + 0.065, u + 0.075, z - 0.8, z + 0.8, .westCover, solid: false)
            }
        }
        for offset: Float in [-11, 11] {
            for i in 0..<8 {
                let z = 68.8 + Float(i) * 11
                box(73.9 + offset, 74.7 + offset, u + 0.065, u + 0.075, z - 0.65, z + 0.65, .westCover, solid: false)
            }
            for i in 0..<12 {
                let x = -30.2 + Float(i) * 11
                box(x - 0.65, x + 0.65, u + 0.065, u + 0.075, 172.9 + offset, 173.7 + offset, .westCover, solid: false)
            }
        }
    }

    private func westLowerBay(mirrored: Bool) {
        func x(_ v: Float) -> Float { mirrored ? 16.6 - v : v }
        func span(_ a: Float, _ b: Float, _ low: Float, _ high: Float, _ z0: Float, _ z1: Float, _ mat: Mat) {
            box(min(x(a), x(b)), max(x(a), x(b)), low, high, z0, z1, mat, solid: false)
        }
        // Two arms of each L share the same pitch. Keep all 33 transverse
        // runs independent of the four longitudinal service trenches.
        for i in 0...24 {
            let z = 63.3 + Float(i) * 5.5
            span(56.8, 96.6, 0.065, 0.08, z - 0.31, z + 0.31, .westCover)
        }
        for i in 0..<8 {
            let z = 155.5 + Float(i) * 5.5
            span(11, 56.8, 0.065, 0.08, z - 0.31, z + 0.31, .westCover)
        }
        for a: Float in [19.3, 41.3, 63.3, 85.3] {
            span(a - 0.45, a + 0.45, 0.081, 0.085, a < 50 ? 149 : 62, 196, .westCover)
        }
        // 12 m clear to the beam soffits. Secondary steel and lights sit above.
        for i in 0...15 {
            let a = 13.8 + Float(i) * 5.5, z0: Float = a < 48.6 ? 147 : 59.5
            span(a - 0.19, a + 0.19, 12, 12.44, z0, 196.5, .wallPanel)
            span(a - 0.31, a + 0.31, 13.84, 14, z0, 196.5, .truss)
            // Open longitudinal webs preserve sightlines to the service rails.
            for j in 0..<24 {
                let z = 63.3 + Float(j)*5.5
                if z < z0 { continue }
                let peak = V3(x(a),13.87,z+2.75)
                for t:Float in [z,z+5.5] {
                    beams.append(Beam(p0:V3(x(a),12.38,t),p1:peak,width:0.16,height:0.17,mat:.truss))
                }
            }
            if a > 94 { continue }
            for j in 0..<24 {
                let z = 66.05 + Float(j) * 5.5
                if z < z0 { continue }
                span(a + 2.68, a + 2.82, 12.58, 12.73, z - 2.75, z + 2.75, .truss)
                span(a + 2.22, a + 2.35, 12.86, 12.98, z - 2.75, z + 2.75, .steel)
                span(a + 3.15, a + 3.28, 12.86, 12.98, z - 2.75, z + 2.75, .steel)
                span(a+2.44,a+3.06,12.31,12.58,z-0.31,z+0.31,.steel)
                span(a+2.52,a+2.98,12.26,12.31,z-0.23,z+0.23,.westLamp)
                // Cross-bracing visible through the open web above the light rails.
                let end = z-2.75
                let peak = V3(x(a+2.75),13.87,end)
                for t:Float in [a,a+5.5] {
                    beams.append(Beam(p0:V3(x(t),12.38,end),p1:peak,width:0.13,height:0.14,mat:.steel))
                }
                for k in 0..<5 {
                    let r = z-2.2+Float(k)*1.1
                    span(a+2.22,a+3.28,12.96,13.03,r-0.04,r+0.04,.truss)
                }
            }
        }
        for j in 0...24 {
            let z = 63.3 + Float(j) * 5.5
            let a: Float = z < 147 ? 48.6 : 10.5
            span(a, 98.6, 12, 12.42, z - 0.17, z + 0.17, .wallPanel)
            span(a, 98.6, 13.79, 13.94, z - 0.15, z + 0.15, .steel)
        }
        span(48.6, 98.6, 14.12, 14.19, 59.5, 196.5, .darkCeiling)
        span(10.5, 48.6, 14.12, 14.19, 147, 196.5, .darkCeiling)
        for z: Float in [85.3, 107.3, 129.3, 151.3, 173.3] {
            span(73.45, 75.15, 12, 12.4, z - 0.85, z + 0.85, .steel)
        }
    }

    // E_W_all sheet 1. The stair flights sit in a notch in the balcony.
    // Preserve the opening at the centre for the South Passage.
    // Two rear projections per wing on the West 2F plan. Set out from
    // the stair centre, with circulation behind the notches at z >= 141.
    private func westRearBalconies() {
        let d = World.deck
        for side:Float in [-1,1] {
            func x(_ offset:Float) -> Float { 8+side*offset }
            func rail(_ a:Float,_ z:Float,_ b:Float,_ end:Float) {
                westBalconyRail(P2(x(a),z),P2(x(b),end))
            }
            rail(15,138.15,17,138.15)
            rail(17,138.15,17,141)
            var last:Float = 17
            for (a,b):(Float,Float) in [(18.15,26.75),(27.95,32.5)] {
                let slab = rect(min(x(a),x(b)),max(x(a),x(b)),138.5,141)
                floor(slab,y:d,.slab,rail:false)
                overlay(slab,.lobbyFloor,y:d)
                rail(last,141,a,141)
                rail(a,141,a,138.5)
                rail(a,138.5,b,138.5)
                if b<32.5 { rail(b,138.5,b,141) }
                for offset in stride(from:a+1.35,to:b,by:2.9) {
                    let c = x(offset)
                    box(c-0.16,c+0.16,4.72,4.8,139.6,139.9,.light,solid:false)
                }
                last = b
            }
        }
    }

    private func westAtriumLanding() {
        let d = World.deck
        let returnDeck = pts(-12.2,141,-9,141,-9,140.55,25,140.55,25,141,28.8,141,28.8,143.1,-12.2,143.1)
        // The outer notches already have folded glass guards. Keep only
        // the back of the stairwell guarded here, leaving both ends open.
        floor(returnDeck,y:d,.slab,rail:false)
        glazedGuard(P2(-7,140.55),P2(23,140.55),d)
        overlay(returnDeck,.lobbyFloor,y:d)
        area("Atrium Arrival","アトリウム",1,returnDeck,.west,label:false)
        box(-12.2,28.8,4,4.8,141,143.1,.wallPanel,solid:false)
        box(-12.2,28.8,d+3.54,World.upper-0.8,141,147.3,.wallPanel)
        box(-12.2,28.8,d,d+3.54,143.1,147.3,.wallPanel)
        box(-12.2,28.8,d+3.4,d+3.54,141,143.1,.ceiling,solid:false)
        for x in stride(from:Float(-11),through:28,by:3) {
            box(x-0.6,x+0.6,d+3.34,d+3.4,141.9,142.22,.light,solid:false)
        }
        for side:Float in [-1,1] {
            // Both arrows point away from the centreline. Register the stair
            // breaks to the 1F and 2F sheets, including the horizontal rest.
            func xAt(_ offset:Float) -> Float { 8+side*offset }
            let bottom = xAt(4.4), rest = xAt(8.65), restart = xAt(10.4), top = xAt(15)
            let mid = d/2
            stairs(from:P2(bottom,139.35),to:P2(rest,139.35),width:2.4,y0:0,y1:mid)
            box(min(rest,restart),max(rest,restart),0,mid,138.15,140.55,.stair)
            stairs(from:P2(restart,139.35),to:P2(top,139.35),width:2.4,y0:mid,y1:d)
            let cap = xAt(17)
            let landing = rect(min(top,cap),max(top,cap),138.15,140.55)
            floor(landing,y:d,.slab,rail:false)
            overlay(landing,.lobbyFloor,y:d)

            func run(_ a:Float,_ ya:Float,_ b:Float,_ yb:Float,_ z:Float,
                     _ width:Float,_ height:Float,_ mat:Mat) {
                beams.append(Beam(p0:V3(a,ya,z),p1:V3(b,yb,z),width:width,height:height,mat:mat))
            }
            // The opaque cheek folds back to the floor below the upper
            // flight. Its sloped end leaves the upper handrail exposed.
            let toe = xAt(12.45)
            for (a,ya,b,yb) in [(bottom,Float(0),rest,mid),(rest,mid,toe,Float(0))] {
                for i in 0..<24 {
                    let x0 = a+(b-a)*Float(i)/24, x1 = a+(b-a)*Float(i+1)/24
                    let h = ya+(yb-ya)*Float(i)/24
                    box(min(x0,x1),max(x0,x1),0,h+0.31,137.93,138.11,.canopy,solid:false)
                }
                run(a,ya+0.13,b,yb+0.13,138.02,0.24,0.86,.canopy)
                run(a,ya+0.99,b,yb+0.99,138.02,0.25,0.045,.steel)
            }
            for z:Float in [138.27,140.43] {
                run(rest,mid+0.95,restart,mid+0.95,z,0.07,0.07,.rail)
                run(restart,mid+0.1,top,d+0.1,z,0.032,0.84,.glass)
                run(rest,mid+0.1,restart,mid+0.1,z,0.032,0.84,.glass)
            }
            // The rail tops follow each run, including the flat rest. Keep
            // the full landing width available at the open ends of the stairs.
            for z:Float in [138.27,140.43] {
                rampSolid(P2(bottom,z),P2(rest,z),width:0.07,y0:1,y1:mid+1,hollow:true,conveyor:0,soffit:1.1)
                rampSolid(P2(restart,z),P2(top,z),width:0.07,y0:mid+1,y1:d+1,hollow:true,conveyor:0,soffit:1.1)
                solids.append(Solid(pts:rect(min(rest,restart),max(rest,restart),z-0.035,z+0.035),
                                    y0:mid,y1:mid+1))
                run(restart,mid-0.24,top,d-0.24,z,0.27,0.32,.canopy)
            }
            rampSolid(P2(rest,138.02),P2(toe,138.02),width:0.24,y0:mid+1,y1:1,hollow:false,conveyor:0)
            let x = 8+side*15.4
            // Folded directory blades flank the passage below the outer landings.
            let a = P2(x,136.3), b = P2(x+side*1.05,137.35), c = P2(x-side*1.05,137.35)
            prism(Poly.normalized([a,b,c]),0,4.22,.dark)
            for face in [b,c] {
                let n = simd_normalize(P2(face.x-x,-1.05))
                let center = (a+face)/2+n*0.02
                sign("西\(side > 0 ? 1 : 2)",center.x,3.22,center.y,yaw:atan2(n.x,n.y),width:1.46)
            }
        }
    }

    // Facility guide, 1F overall drawing. Register the cross aisles between
    // the inside corner (147) and the yard wall (196.5). Shutters shown open.
    private func westSharedPassage() {
        let u = World.upper
        let bays = WestPassage.wide
        let singles:[Float] = [166.7,170.65,195]
        let openings = bays.map { Door($0,2*WestPassage.halfWidth,WestPassage.head+0.23) } + singles.map { Door($0,1.34,2.35) }
        overlay(rect(5,11.6,147,198),.lobbyFloor)
        box(5,11.6,4,u,147,198,.wallPanel)
        box(5,11.6,3.93,4,141,198,.ceiling,solid:false)
        for side:Float in [-1,1] {
            let x = 8.3+side*3.3
            let hall = side > 0 ? 1 : 2
            wallZ(x:x,147,196.5,0,u,.hallWall,doors:openings,t:0.42)
            wallZ(x:x,196.5,198,0,u,.wallPanel,t:0.42)
            func trim(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ start:Float,_ end:Float,_ mat:Mat) {
                let p = x+side*a, q = x+side*b
                box(min(p,q),max(p,q),low,high,start,end,mat,solid:false)
            }
            // The high glass on the shared passage reflects the lamp
            // grid in each hall. Four rows step around the paired piers.
            trim(0.21,0.33,4,5.14,147,196.5,.hallBase)
            trim(0.21,0.47,5.06,5.19,147,196.5,.steel)
            trim(0.21,0.38,11.87,12.04,147,196.5,.westLining)
            for (a,b,count) in [(Float(148),Float(167.96),8),(169.44,195.46,10)] {
                trim(0.23,0.295,5.19,11.87,a,b,.westPassageGlass)
                for j in 0...count {
                    let z = a+Float(j)*(b-a)/Float(count)
                    trim(0.295,0.44,5.18,11.87,z-0.048,z+0.048,.pierFrame)
                    trim(0.44,0.45,5.18,11.87,z-0.02,z+0.02,.shellMetal)
                }
                for j in 0...4 {
                    let y = 5.21+Float(j)*1.65
                    trim(0.295,0.4,y-0.036,y+0.036,a,b,.pierFrame)
                }
            }
            for (a,b) in [(Float(147),Float(148)),(167.96,169.44),(195.46,196.5)] {
                trim(0.22,0.48,4,12,a,b,.wallPanel)
            }
            var cursor:Float = 147
            for door in openings.sorted(by: { $0.center < $1.center }) {
                let z = door.center, h = door.height, wide = door.width > 2
                let a = z-door.width/2, b = z+door.width/2
                trim(-0.24,-0.21,0.06,3.92,cursor,a,.wallPanel)
                trim(-0.27,-0.24,0.06,0.24,cursor,a,.rail)
                trim(-0.25,-0.21,h,3.92,a,b,.wallPanel)
                for t in [a,b] {
                    trim(-0.29,0.29,0.06,h,t-0.06,t+0.06,.steel)
                    trim(-0.31,-0.29,0.07,h,t-0.022,t+0.022,.dark)
                }
                trim(-0.3,0.3,h-0.035,h+0.08,a,b,.rail)
                trim(-0.3,0.3,0.06,0.075,a,b,.steel)
                if wide {
                    trim(0.21,0.54,h,h+0.57,a-0.12,b+0.12,.hallBase)
                    trim(0.24,0.53,h-0.055,h,a,b,.westLining)
                    for edge in [a-0.09,b+0.09] {
                        trim(0.21,0.42,0.07,h,edge-0.085,edge+0.085,.hallBase)
                        trim(0.42,0.44,0.07,0.37,edge-0.08,edge+0.08,.steel)
                    }
                    trim(-0.1,0.1,h-0.23,h,a,b,.shutter)
                    trim(-0.14,0.14,h-0.26,h-0.21,a,b,.rail)
                    sign("西\(hall)ホール  West Hall \(hall)",x-side*0.32,3.64,z,yaw:side>0 ? west : east,width:2.55,height:0.43)
                } else {
                    // Narrow door leaves parked against the hall side.
                    trim(0.21,1.43,0.08,2.32,a,a+0.065,.wallPanel)
                    trim(1.14,1.34,1.02,1.08,a-0.05,a+0.12,.steel)
                }
                cursor = b
            }
            let pier = x-side*0.14
            columns(xs:[pier],zs:[168.7],0,u,size:1.15,round:true,mat:.wallPanel)
            for offset:Float in [1.13,1.31] {
                let line = 8.3+side*offset
                box(line-0.025,line+0.025,0.061,0.069,141,198,.steel,solid:false)
            }
            for j in 0..<19 {
                let z = 142.5+3*Float(j), t = 8.3+side*1.67
                box(t-0.21,t+0.21,3.86,3.94,z-0.78,z+0.78,.rail,solid:false)
                box(t-0.16,t+0.16,3.84,3.86,z-0.72,z+0.72,.light,solid:false)
                if side > 0 { box(5.25,11.34,3.914,3.93,z+1.47,z+1.5,.steel,solid:false) }
            }
        }
        // Yard-side recess framed by the existing paired columns at z=201.7.
        box(4.35,12.25,4.02,4.32,198,205.1,.canopy,solid:false)
        box(4.35,12.25,3.94,4.36,205.1,205.24,.steel,solid:false)
        for x:Float in [5.05,11.55] {
            box(x-0.1,x+0.1,3.77,4.02,198,205.1,.rail,solid:false)
            for z:Float in [199.45,201.55,203.65] {
                box(x-0.22,x+0.22,3.72,3.78,z-0.52,z+0.52,.light,solid:false)
            }
        }
        for (a,b) in [(Float(4.4),Float(5.91)),(10.69,12.2)] {
            box(a,b,0,4,198.19,198.36,.westLining)
            box(a,b,0.08,0.29,198.36,198.43,.rail,solid:false)
            for j in 0..<12 {
                let y = 2.66+Float(j)*0.09
                box(a,b,y,y+0.035,198.36,198.46,.steel,solid:false)
            }
        }
        sign("西展示棟  West Halls",8.3,2.99,205.27,yaw:south,width:3.62,height:0.6)
        box(6.44,10.16,2.65,3.4,205.11,205.25,.rail,solid:false)
        for z:Float in [141,198] {
            let mid:Float = z == 141 ? 8 : 8.3
            let span:Float = z == 141 ? 2.5 : 3.3
            let dir:Float = z == 141 ? 1 : -1
            // Paired glazed sidelights and transoms with the central doors open.
            for side:Float in [-1,1] {
                let a = mid+side*1.57, b = mid+side*span
                box(min(a,b),max(a,b),0,2.55,z-0.05,z+0.05,.glass)
                for (t,base):(Float,Float) in [(a,0),(b,0),(mid+side*0.79,2.55)] {
                    box(t-0.05,t+0.05,base,3.93,z-0.09,z+0.09,.steel)
                }
                for y:Float in [0.08,1.03,1.13] {
                    box(min(a,b),max(a,b),y,y+0.06,z-0.075,z+0.075,.steel,solid:false)
                }
            }
            box(mid-span,mid+span,2.55,3.93,z-0.035,z+0.035,.glass)
            box(mid-span,mid+span,2.49,2.66,z-0.12,z+0.12,.rail)
            box(mid-span,mid+span,0.06,0.08,z-0.48,z+0.48,.annexGrate,solid:false)
            sign(z == 141 ? "アトリウム  Atrium" : "屋外  Outside",mid,3.14,z+dir*0.16,yaw:dir>0 ? south : north,width:2.84,height:0.49)
            sign("西1・2  West Halls",mid,3.14,z-dir*0.16,yaw:dir>0 ? north : south,width:3.05,height:0.49)
        }
    }

    private func buildWest() {
        let d = World.deck, u = World.upper
        let c = u - 0.8
        let top = WestBay.eave
        let xo: Float = 98.6, xi: Float = 48.6, zN: Float = 196.5, zS: Float = 59.5, zi: Float = 147
        func m(_ x: Float) -> Float { 16.6 - x }
        let atrium = rect(-27, 43, 62, 141)
        let fireStairs: [[Float]] = [[51.4, 53.9, 62.3, 66.5], [51.4, 53.9, 105.2, 109.4], [-37.6, -35.1, 105.2, 109.4],
                                     [-36, -33.5, 62.3, 66.5]]
        for (i, s) in fireStairs.enumerated() { fireStair(s[0], s[1], s[2], s[3], top: u, doorHigh: i == 0 || i == 3) }
        let w1 = pts(xi, zS, xo, zS, xo, zN, 11.6, zN, 11.6, zi, xi, zi)
        let w2 = pts(m(xi), zS, m(xo), zS, m(xo), zN, 5, zN, 5, zi, m(xi), zi)
        overlay(atrium, .atriumFloor)
        overlay(rect(5.5, 10.5, 141, 147), .lobbyFloor)
        overlay(rect(-12, 10.5, 198, 229), .paving)
        overlay(w1, .westDeck)
        overlay(w2, .westDeck)

        let strips: [(Float, Float)] = [(43, 48.9), (-32.3, -27)]
        let cores: [(Float, Float)] = [(49.6, 56.5), (-40, -33)]
        for i in 0..<2 {
            let (a, b) = strips[i]
            // Leave the atrium lift lobby and shaft clear through the 1F soffit.
            let cut:[[Float]] = i==0 ? [[42,44.87,71.5,77.91]] : []
            rooms(a, b, 62, zi + 0.3, PlanWalls.f1, top: 4.4,
                  open: cut + [[a - 0.7,b + 0.7,89.7,100.2], [a - 0.7,b + 0.7,112.4,122.9],
                         [a - 0.7, b + 0.7, 125.3, 132.6], [a - 0.7, b + 0.7, 81.8, 88.8]])
            if i==0 {
                for patch in [rect(43,44.87,62,71.5),rect(44.87,b,62,zi+0.3),rect(43,44.87,77.91,zi+0.3)] {
                    prism(patch,4.4,d-0.8,.wallPanel)
                    overlay(patch,.ceiling,y:4.35,t:0.04)
                }
            } else {
                // Stop both the ceiling and its backing at the stair well.
                for patch in [rect(a,-29.74,62,zi+0.3),rect(-29.74,b,62,70),rect(-29.74,b,79.6,zi+0.3)] {
                    prism(patch,4.4,d-0.8,.wallPanel)
                    overlay(patch,.ceiling,y:4.35,t:0.04)
                }
                box(-29.93,-29.74,0,4.8,68.34,79.6,.wallPanel)
            }
            let (p, q) = cores[i]
            for (z0, z1, s) in [(Float(103.3), Float(110.3), fireStairs[i + 1]), (zS, 66.9, fireStairs[i * 3])] {
                rooms(p, q, z0, z1, PlanWalls.f1, top: c, open: [[s[0] - 0.3, s[1] + 0.3, s[2] - 2.2, s[3] + 2.2]], shaft: s)
            }
        }
        rooms(-27, 5.5, 141, zi + 0.3, PlanWalls.f1, top: d-0.8, open: [[-18.9, -10.5, 141.3, 148], [-7.1, 2.4, 141.25, 148]])
        rooms(10.5, 43, 141, zi + 0.3, PlanWalls.f1, top: d-0.8, open: [[26.8, 35.2, 141.3, 148], [14.2, 23.7, 141.25, 148]])
        box(5.5, 10.5, 4, d-0.8, 141, zi, .wallPanel)
        box(46.7, 55.4, 0, d-0.8, 145.7, 154.3, .hallBase)
        box(m(55.4), m(46.7), 0, d-0.8, 145.7, 154.3, .hallBase)
        for (z0, z1) in [(zS, Float(65.9)), (191.7, zN)] {
            box(93.4, xo, 0, c, z0, z1, .hallBase)
            box(m(xo), m(93.4), 0, c, z0, z1, .hallBase)
        }

        func trucks(_ at: [Float], _ h: Float) -> [Door] { at.map { Door($0, 7.4, h, truck: true) } }
        let bays: [Float] = [85.3, 129.3, 173]
        wallX(z: zS, xi, xo, 0, u, .hallWall)
        wallZ(x: xo, zS, zN, 0, u, .hallWall, doors: trucks(bays, 6))
        wallX(z: zN, 11.6, xo, 0, u, .hallWall, doors: trucks([75, 30.4], 6))
        wallX(z: zS, m(xo), m(xi), 0, u, .hallWall)
        wallZ(x: m(xo), zS, zN, 0, u, .hallWall, doors: trucks(bays, 4.1))
        wallX(z: zN, m(xo), 5, 0, u, .hallWall, doors: trucks([m(75), m(30.4)], 6))
        westSharedPassage()

        let sideBlocks: [(Float, Float)] = [(67.3, 79.2), (90.4, 123.2), (134.2, 167), (178.2, 190.5)]
        for (z0, z1) in sideBlocks {
            box(xo, 103, 0, top, z0, z1, .hallBase)
            box(m(103), m(xo), 0, u, z0, z1, .hallBase)
        }
        for (x0, x1) in [(Float(80.2), Float(92.2)), (36, 68.8), (10.5, 24.4)] {
            box(x0, x1, 0, top, zN, 200.9, .hallBase)
            box(m(x1), m(x0), 0, m(x0) < -38 ? u : top, zN, 200.9, .hallBase)
        }
        floor(rect(-38, xo, zN, 203), y: u, .slab, rail: false)
        area("West 4F Truck Road","西展示棟 4F 車路",2,rect(-38,xo,zN,203),.west,label:false)
        box(m(xo), -38, 6.8, 7.1, zN, zN + 8, .canopy, solid: false)

        columns(xs: [92.2, 80.2, 68.8, 57.4, 47.9, 36, 24.4, 12.2], zs: [201.7], 0, c, size: 1.2, round: true)
        columns(xs: [m(92.2), m(80.2), m(68.8), m(57.4)], zs: [201.7], 0, 6.8, size: 1.2, round: true)
        columns(xs: [m(47.9), m(36), m(24.4), m(12.2)], zs: [201.7], 0, c, size: 1.2, round: true)
        shelter([P2(8, 205), P2(8, 217), P2(-5.5, 217), P2(-5.5, 229)], y: 0, width: 5)

        westLowerBay(mirrored: false)
        westLowerBay(mirrored: true)
        columns(xs: [74.3, m(74.3)], zs: [85.3, 107.3, 129.3, 151.3, 173.3], 0, c, size: 1.2, round: true, mat: .wallPanel)
        columns(xs: [52.3, 30.3, m(52.3), m(30.3)], zs: [173.3], 0, c, size: 1.2, round: true, mat: .wallPanel)
        // wall() already renders the partly lowered shutter. Keep the walkable opening clear.
        func loadingSign(_ name: String, x: Float, z: Float, height: Float, yaw: Float) {
            sign(name, x + sin(yaw) * 0.42, height + 0.77, z + cos(yaw) * 0.42, yaw: yaw, width: 3.4, height: 0.71)
        }
        for (i, z) in bays.enumerated() {
            loadingSign("西1-\(["A", "B", "C"][i])", x: xo - 0.1, z: z, height: 6, yaw: west)
            loadingSign("西2-\(["E", "D", "C"][i])", x: m(xo) + 0.1, z: z, height: 4.1, yaw: east)
        }
        loadingSign("西1-D", x: 75, z: zN - 0.1, height: 6, yaw: north)
        loadingSign("西1-E", x: 30.4, z: zN - 0.1, height: 6, yaw: north)
        loadingSign("西2-A", x: m(30.4), z: zN - 0.1, height: 6, yaw: north)
        loadingSign("西2-B", x: m(75), z: zN - 0.1, height: 6, yaw: north)

        westAtriumRooms()
        westAtriumEntrance()
        westTwoEntranceStair()
        westSideBalconies(1)
        westSideBalconies(2)
        westArrivalLift()
        westAtrium()

        westArrivalLink()
        let liftApproach = rect(40.5,43,71.5,75.21)
        floor(liftApproach,y:d,.slab)
        overlay(liftApproach,.lobbyFloor,y:d)
        westRearBalconies()
        westAtriumLanding()

        let wr = m(xo)
        slab(wr,-30,62,zi,holes:[fireStairs[2],fireStairs[3]],y:u,mat:.deck,rail:true)
        let roofDeck = [rect(-30,-12.5,73.5,zi),pts(-30,64,-20.5,73.5,-30,73.5),
                        rect(28.4,xi,84,zi),rect(-12.5,28.4,73.5,86.9),
                        rect(28.4,42.13,73.5,84),rect(42.13,44.87,73.5,75.21),
                        rect(44.87,xi,73.5,84),rect(42.13,44.87,77.91,84),pts(23.5,73.5,35,62,xi,62,xi,73.5),
                        rect(-12.5,28.4,127.7,zi),rect(wr,-38,zi,zN)]
        for piece in roofDeck { floor(piece, y: u, .concrete) }
        slab(xi, xo, zS, 150.5, holes: [fireStairs[0], fireStairs[1]], y: u)
        let w4 = pts(-38, zi, xi, zi, xi, 150.5, xo, 150.5, xo, zN, -38, zN)
        floor(rect(-38, xi, zi, zN), y: u, .slab, rail: false)
        floor(rect(xi, xo, 150.5, zN), y: u, .slab, rail: false)
        overlay(rect(xi, xo, zS, 150.5), .westDeck, y: u)
        overlay(w4, .westDeck, y: u)

        wallX(z: zS, xi, xo, u, top, .hallWall)
        wallZ(x: xo, zS, zN, u, top, .hallWall, doors: trucks(bays, 4.7))
        wallX(z: zN, -38, xo, u, top, .hallWall, doors: trucks([75, 30.6, -13.7], 4.7))
        wallZ(x: -38, zi, zN, u, top, .hallWall)
        wallX(z: zi, -38, xi, u, 20.8, .hallWall, doors: [Door(-13.5, 8, 3.2), Door(30.8, 8, 3.2),Door(8,2.6,2.7),Door(-7.1,1.7,2.4),Door(22.5,1.7,2.4)])
        wallX(z: zi,-38,-8.4,20.8,top,.hallWall)
        wallX(z: zi,-8.4,xi,25.6,top,.hallWall)
        wallZ(x: xi, zS, zi, u, 20.8, .hallWall, doors: [Door(86.5, 10, 3.2), Door(128.9, 7.2, 3.2),Door(103.9,2.1,2.7),Door(92.5,1.7,2.4),Door(120.9,1.7,2.4)])
        wallZ(x: xi,zS,91,20.8,top,.hallWall)
        wallZ(x: xi,91,zi,25.6,top,.hallWall)
        // Combined exhibition layout, movable partition stowed at its ends.
        box(55.4,94.6,u+13,u+13.18,150.29,150.71,.steel,solid:false)
        for i in 0..<9 {
            let shift = Float(i)*0.13
            for x in [55.48+shift,94.51-shift] {
                box(x-0.05,x+0.05,u,u+13,149.78,151.22,.partition)
            }
        }
        box(49, 55.4, u, top, 146.5, 154.3, .hallBase)
        for (i, z) in bays.enumerated() {
            sign("西\(["3-B", "3-A", "4-A"][i])", xo - 0.4, u + 5.8, z, yaw: west, width: 4)
        }
        for (i, x) in [Float(75), 30.6, -13.7].enumerated() {
            sign("西4-\(["B", "C", "D"][i])", x, u + 5.8, zN - 0.4, yaw: north, width: 4)
        }
        westBays = WestBay.centres
        westUpperBays()
        westHallWalls()
        columns(xs: [94.6], zs: Self.westSidePiers, u, top)
        columns(xs: [55.7], zs: [134.5, 122.8, 101.7, 90.6, 78.7], u, top)
        let grid = Self.westEndPiers
        columns(xs: grid, zs: [192], u, top)
        columns(xs: grid.filter { $0 < 47 }, zs: [152.7], u, top)
        columns(xs: [8.3, 52.3], zs: [152.7, 192], u, top, size: 1.25)
        columns(xs: [81, 69.3], zs: [64.4], u, top)
        for z in [Float(85.3), 129] {
            sign("西1  West 1", 40.38, 4.97, z, yaw: west, width: 5)
            sign("西2  West 2", -24.38, 4.97, z, yaw: east, width: 5)
        }
        sign("西1  West 1", 31, 4.97, 138.38, yaw: north, width: 5)
        sign("西2  West 2", -14.7, 4.97, 138.38, yaw: north, width: 5)
        sign("南展示棟  South Halls", 8, 4.53, 138.06, yaw: north, width: 2.54)
        sign("アトリウム  Atrium  ↓", 8, d + 5.6, 61.6, yaw: north, width: 10)
        sign("4F  西3・西4・屋上展示場  ↑", -10.5, 6.4, 96, yaw: north, width: 6)
        for z in [Float(86.5), 128.9] { sign("西3  West 3", xi - 0.3, u + 4.2, z, yaw: west, width: 4) }
        for x in [Float(-13.5), 30.8] { sign("西4  West 4", x, u + 4.2, zi - 0.3, yaw: north) }
        westWaterfrontYard()
        buildRooftop()
        westHallOffices()
        westSecondFloor()
        westFifthFloor()

        area("West 3", "西3", 2, rect(xi, xo, zS, 150.5), .west)
        area("West 4", "西4", 2, w4, .west)
        area("West 4F Gallery", "西展示棟 4階", 2,
             pts(-14.8, 84, xi, 84, xi, zi, -31, zi, -31, 145.2, -14.8, 129), .west, label: false)
        area("Rooftop Exhibition Area", "屋上展示場", 2, pts(wr,62,-30,62,-30,64,-20.5,73.5,21.5,73.5,21.5,75.5,30,84,-14.8,84,-14.8,129,-31,145.2,-31,zi,wr,zi), .west)
        area("Rooftop Exhibition Area", "屋上展示場", 2, rect(wr, -38, zi, zN), .west, label: false)
        area("Atrium Arrival", "アトリウム", 1, rect(-30, 43, 62, 141), .west, label: false)
        area("West 1", "西1", 0, w1, .west)
        area("West 2", "西2", 0, w2, .west)
        area("West 1–2 Shared Passage","西1・2ホール間 共用通路",0,
             pts(5.5,141,10.5,141,10.5,147,11.6,147,11.6,198,5,198,5,147,5.5,147),.west,label:false)
        area("South Passage", "南連絡通路", 0, rect(-12, 11.6, 198, 229), .south, label: false)
        area("Atrium", "アトリウム", 0, rect(m(xi), xi, 62, 141), .west)
    }

    private func meetingTable(_ cx: Float, _ z0: Float, _ z1: Float, y: Float = 0) {
        box(cx - 0.45, cx + 0.45, y + 0.68, y + 0.74, z0, z1, .wood)
        for z in [z0 + 0.3, z1 - 0.3] { box(cx - 0.05, cx + 0.05, y, y + 0.68, z - 0.05, z + 0.05, .steel, solid: false) }
        for z in stride(from: z0 + 0.5, through: z1 - 0.5, by: 0.8) {
            for side in [Float(-1), 1] {
                let x = cx + side * 0.8
                box(x - 0.22, x + 0.22, y + 0.4, y + 0.46, z - 0.22, z + 0.22, .seat, solid: false)
                box(x + side * 0.18, x + side * 0.22, y + 0.46, y + 0.85, z - 0.22, z + 0.22, .seat, solid: false)
            }
        }
    }

    // Align the 1F rooms to the service-strip openings and use the published
    // areas for their clear spans. The end offices face the cross aisle.
    private func westHallOffices() {
        for hall in 1...4 {
            let ground = hall <= 2
            let u:Float = ground ? 0 : World.upper
            let eastWing = hall == 3
            for number in 0...(ground ? 2 : 1) {
                let office = number != 0, end = number == 2
                let a,b,door:Float
                if end {
                    a = hall == 1 ? 14.45 : -6.85
                    b = a+9
                    door = hall == 1 ? b-1.35 : a+1.35
                } else if ground {
                    a = office ? 90.2 : 112.65
                    b = a+(office ? 9.5 : 10)
                    door = office ? a+1.32 : b-1.32
                } else {
                    a = eastWing ? (office ? 91.54 : 112.53) : (office ? 14.3 : -8.41)
                    b = eastWing ? (office ? 101.04 : 122.16) : (office ? 23.8 : 1.09)
                    door = eastWing ? (office ? 92.5 : 120.9) : (office ? 22.5 : -7.1)
                }
                func p(_ along:Float,_ depth:Float)->P2 {
                    if end { return P2(along,141.61+depth) }
                    if ground { return P2(hall == 1 ? 43.53+depth : -27.53-depth,along) }
                    return eastWing ? P2(43.34+depth,along) : P2(along,141.57+depth)
                }
                func footprint(_ a:Float,_ b:Float,_ d:Float,_ e:Float)->[P2] {
                    let lo = p(a,d), hi = p(b,e)
                    return rect(min(lo.x,hi.x),max(lo.x,hi.x),lo.y,hi.y)
                }
                func part(_ a:Float,_ b:Float,_ d:Float,_ e:Float,_ y:Float,_ top:Float,_ mat:Mat,solid:Bool=false) {
                    prism(footprint(a,b,d,e),u+y,u+top,mat,solid:solid)
                }
                let suffix = ground ? " \(number)" : ""
                let name = "West \(hall) " + (office ? "Organizer Office"+suffix : "Meeting Room 1")
                let jp = "西\(hall) " + (office ? "主催者事務室"+suffix : "商談室（1）")
                // E_W1_d through E_W4_d give net areas. Run the end
                // partitions outside the measured rectangles on both floors.
                let size:Float = office ? (end ? 36 : (hall==4 ? 37 : 38)) : 40
                let depth = size/(b-a)
                let faceDepth:Float = ground ? (end ? 5.98 : 5.55) : (eastWing ? 5.55 : 5.75)
                let site = footprint(a,b,0,depth)
                area(name,jp,ground ? 0 : 2,site,.west,label:false)
                overlay(site,.officeFloor,y:u+0.065,t:0.014)
                part(a,b,-0.18,0,0,3.15,.officeWall,solid:true)
                part(a-0.14,a,-0.18,faceDepth,0,4.4,.officeWall,solid:true)
                part(b,b+0.14,-0.18,faceDepth,0,4.4,.officeWall,solid:true)
                part(a,b,0,faceDepth,3.15,4.4,.wallPanel,solid:true)
                for (l,r) in [(a,door-0.85),(door+0.85,b)] {
                    part(l,r,depth,faceDepth,0,3.15,.officeWall,solid:true)
                    part(l,r,depth-0.025,depth,0.08,0.18,.steel)
                    part(l,r,depth-0.02,depth,0.92,0.945,.ivory)
                }
                part(door-0.85,door+0.85,depth,faceDepth,2.36,3.15,.officeWall,solid:true)
                part(a,b,0,depth,3.12,3.15,.ceiling)
                part(a,b,0,0.025,0.08,0.18,.steel)
                part(a,b,0,0.018,0.92,0.945,.ivory)
                for j in 0..<4 {
                    let t = a+(Float(j)+0.5)*(b-a)/4
                    for v in [Float(0.86),depth-0.86] {
                        part(t-0.63,t+0.63,v-0.17,v+0.17,3.08,3.12,.steel)
                        part(t-0.61,t+0.61,v-0.15,v+0.15,3.07,3.08,.light)
                    }
                    if j==0 || j==3 {
                        for s:Float in [-1,1] {
                            let c = depth/2+s*0.16
                            part(t-0.59,t+0.59,c-0.028,c+0.028,3.1,3.12,.shopVent)
                        }
                    }
                    part(t-0.065,t+0.065,0,0.02,0.24,0.34,.dark)
                }
                for s:Float in [-1,1] {
                    let jamb = door+s*0.845
                    part(jamb-0.035,jamb+0.035,depth-0.04,faceDepth,0.06,2.38,.steel)
                }
                part(door-0.89,door+0.89,depth-0.04,faceDepth,2.32,2.4,.steel)
                let face = p(door,faceDepth+0.04)
                let facing = ground && !end ? (hall == 1 ? east : west) : (eastWing ? east : south)
                sign(jp,face.x,u+2.87,face.y,yaw:facing,width:2.8)
                let dir:Float = door < (a+b)/2 ? 1 : -1
                let mid = (a+b)/2
                let dial = p(mid,0.036)
                sign("West room clock",dial.x,u+2.77,dial.y,yaw:facing,width:0.325,height:0.325)
                // The West 3 panorama has a bare wall below the clock.
                if office || hall != 3 {
                    part(mid-2.52,mid+2.52,0.02,0.067,1.02,2.43,.steel)
                    part(mid-2.49,mid+2.49,0.067,0.08,1.05,2.4,.canopy)
                    part(mid-2.52,mid+2.52,0.06,0.157,1,1.045,.portalRod)
                }
                // Furniture positions are measured from the door end.
                func t(_ distance:Float)->Float { dir>0 ? a+distance : b-distance }
                if office {
                    // Six lockers and an open shelving unit face the board.
                    for j in 0..<6 {
                        let c = t(3.25+Float(j)*0.39)
                        part(c-0.195,c+0.195,depth-0.49,depth,0.08,2.02,.steel,solid:true)
                        part(c-0.187,c+0.187,depth-0.51,depth-0.49,0.15,1.99,.shellMetal)
                        part(c-0.135,c-0.091,depth-0.54,depth-0.51,0.92,1.08,.dark)
                        for h:Float in [1.77,1.81,1.85] {
                            part(c-0.11,c+0.11,depth-0.517,depth-0.51,h,h+0.009,.steel)
                        }
                    }
                    let rack = t(6.7)
                    for c in [rack-0.93,rack,rack+0.93] {
                        part(c-0.025,c+0.025,depth-0.43,depth,0.08,2.06,.ivory,solid:true)
                    }
                    for j in 0...5 {
                        let h = 0.16+Float(j)*0.37
                        part(rack-0.95,rack+0.95,depth-0.43,depth,h,h+0.048,.ivory,solid:true)
                    }
                    let desk = t(0.43)
                    part(desk-0.38,desk+0.38,0.24,1.69,0.08,0.81,.officeWall,solid:true)
                    part(desk-0.4,desk+0.4,0.21,1.72,0.81,0.86,.ivory)
                    for h:Float in [0.34,0.56,0.76] {
                        let edge = desk+dir*0.39
                        part(edge-0.016,edge+0.016,0.38,0.78,h,h+0.03,.steel)
                    }
                }
                // Two four-seat groups in the organizer offices and four
                // in Meeting Room 1. Keep both long sides walkable.
                let centers:[Float] = office ? [3.35,6.58] : [2.74,4.62,6.5,8.38]
                for offset in centers {
                    let c = t(offset), v = depth/2-(office ? 0.14 : 0)
                    part(c-0.87,c+0.87,v-0.396,v+0.396,0.765,0.81,.ivory,solid:true)
                    for s:Float in [-1,1] {
                        let leg = c+s*0.72
                        part(leg-0.03,leg+0.03,v-0.032,v+0.032,0.1,0.77,.portalRod)
                        part(leg-0.03,leg+0.03,v-0.37,v+0.37,0.08,0.12,.portalRod)
                        let seat = v+s*0.63, back = seat+s*0.21
                        for k:Float in [-1,1] {
                            let x = c+k*0.416
                            part(x-0.22,x+0.22,seat-0.21,seat+0.21,0.48,0.54,.seat,solid:true)
                            part(x-0.218,x+0.218,back-0.032,back+0.032,0.63,0.91,.seat)
                            for f:Float in [-1,1] {
                                let foot = x+f*0.184
                                for z in [back,seat-s*0.17] {
                                    part(foot-0.014,foot+0.014,z-0.014,z+0.014,0.08,z==back ? 0.8 : 0.48,.steel)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // E_W_all, sheet 1. Register the mirrored wings against the 44 m
    // column grid. The gallery turns the corner between rooms 5 and 6.
    // West 2F, between Meeting Rooms 5 and 6. The gallery turns round
    // the tea counter before the two washroom entrances on the return.
    private func westGalleryServices(_ hall:Int) {
        let y = World.deck
        let number = hall==1 ? 5 : 4
        func x(_ a:Float)->Float { hall==1 ? a : 16.6-a }
        func site(_ a:Float,_ b:Float,_ z:Float,_ end:Float)->[P2] {
            rect(min(x(a),x(b)),max(x(a),x(b)),z,end)
        }
        func part(_ a:Float,_ b:Float,_ z:Float,_ end:Float,_ low:Float,_ high:Float,_ mat:Mat,_ solid:Bool=false) {
            prism(site(a,b,z,end),y+low,y+high,mat,solid:solid)
        }
        let deck = site(48,55.35,141,146.15)
        floor(deck,y:y,.slab,rail:false)
        overlay(deck,.diningTile,y:y)
        prism(deck,y+3.4,y+3.54,.ceiling,solid:false)
        part(48,55.35,146.15,152,-0.8,3.54,.hallBase,true)
        part(55.19,55.35,141,146.15,0,3.4,.wallPanel,true)
        part(47.92,48.08,141,142.95,0,3.4,.wallPanel,true)
        part(49.8,49.96,141,144.5,0,3.4,.wallPanel,true)
        part(52.38,52.52,141,144.5,0,3.4,.wallPanel,true)
        area("West \(hall) Kitchenette \(number)","西\(hall) 給湯室（\(number)）",1,site(48,49.8,141,142.95),.west,label:false)
        for p in [site(48,49.8,142.95,144.5),site(48,55.19,144.5,146.15)] {
            area("West \(hall) Gallery","西\(hall) 通路",1,p,.west,label:false)
        }
        for z:Float in [142.25,145.23] {
            part(48.75,49.09,z-0.53,z+0.53,3.33,3.4,.light)
        }
        part(50.15,51.38,145.09,145.42,3.33,3.4,.light)
        part(52.85,54.08,145.09,145.42,3.33,3.4,.light)
        let face = hall==1 ? west : east
        let arrow = hall==1 ? "→" : "←"
        part(47.92,48.08,142.95,144.5,2.43,3.4,.wallPanel,true)
        sign("トイレ  Toilets  ↑",x(47.88),2.72+y,143.71,yaw:face,width:1.46,height:0.36)
        sign("\(arrow)  トイレ  Toilets",x(49.76),2.41+y,143.71,yaw:face,width:1.32,height:0.31)
        part(48,49.8,142.87,142.99,2.36,3.4,.wallPanel,true)
        sign("給湯室（\(number)）  Kitchenette",x(48.9),y+2.61,143.03,yaw:south,width:1.73,height:0.34)
        // Basin with inset bowl, raised mixer, tiled splashback and mirror
        // or overhead cupboard. Fixture sizes are illustrative.
        func sink(_ c:Float,_ width:Float,_ tea:Bool) {
            let a = c-width/2, b = c+width/2
            part(a,b,141.1,141.61,0.08,0.86,.ivory,true)
            part(a,b,141.1,141.55,0,0.08,.dark)
            part(a,b,141.1,141.17,0.86,1.31,.wallPanel)
            part(a,b,141.1,141.25,0.86,0.92,.steel)
            part(a,b,141.56,141.66,0.86,0.92,.steel)
            part(a,c-0.28,141.25,141.56,0.86,0.92,.steel)
            part(c+0.28,b,141.25,141.56,0.86,0.92,.steel)
            part(c-0.28,c+0.28,141.25,141.56,0.86,0.865,.dark)
            part(c-0.023,c+0.023,141.18,141.23,0.92,1.17,.portalRod)
            part(c-0.023,c+0.023,141.2,141.42,1.13,1.17,.portalRod)
            part(c-0.01,c+0.01,141.61,141.62,0.08,0.86,.steel)
            for dx:Float in [-0.07,0.07] {
                part(c+dx-0.014,c+dx+0.014,141.62,141.66,0.55,0.77,.steel)
            }
            if tea {
                part(a,b,141.1,141.45,1.62,2.33,.stageMaple)
                part(c-0.01,c+0.01,141.45,141.46,1.62,2.33,.steel)
                part(a+0.06,b-0.06,141.3,141.39,1.59,1.62,.light)
            } else {
                part(a,b,141.1,141.17,1.31,2.22,.steel)
                part(a+0.04,b-0.04,141.17,141.18,1.35,2.18,.darkGlass)
            }
        }
        sink(48.94,1.65,true)
        for men in [true,false] {
            let a:Float = men ? 49.88 : 52.45, b:Float = men ? 52.45 : 55.27
            let door = men ? b-0.78 : a+0.78
            let title = men ? "Men's Restroom" : "Women's Restroom"
            let jp = men ? "男子トイレ" : "女子トイレ"
            area("West \(hall) \(title)","西\(hall) \(jp)",1,site(a,b,141,144.5),.west,label:false)
            wallX(z:144.5,min(x(a),x(b)),max(x(a),x(b)),y,y+3.4,.wallPanel,
                  doors:[Door(x(door),1.16,2.27)],t:0.15)
            part(door-0.65,door+0.65,144.58,144.62,2.37,2.79,men ? .stationBlue : .red)
            sign(men ? "男子  Men" : "女子  Women",x(door),y+2.58,144.65,yaw:south,width:1.23,height:0.34)
            part(door-0.19,door+0.19,142.34,143.54,3.33,3.4,.light)
            sink(door,1.06,false)
            let l = men ? a+0.1 : a+1.48, r = men ? b-1.46 : b-0.1
            part(l,r,141.09,142.93,0.11,2.1,.partition,true)
            part(l,r,142.93,142.97,0.14,2.05,.officeWall)
            part(l+0.09,l+0.18,142.97,143.01,0.97,1.08,.steel)
            part(l,r,142.88,143,2.05,2.13,.steel)
        }
    }

    private func westSecondFloor() {
        let y = World.deck
        for hall in [1,2] {
            func x(_ a: Float) -> Float { hall == 1 ? a : 16.6-a }
            func site(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> [P2] {
                rect(min(x(a),x(b)), max(x(a),x(b)), c, d)
            }
            let edge: Float = hall == 1 ? 43 : 43.6
            // Preserve the solid spandrels outside the occupied storey.
            for patch in [site(edge,48.9,112.4,147.3),site(28.8,edge,141,147.3)] {
                prism(patch,y+3.54,World.upper-0.8,.wallPanel)
            }
            if hall==1 {
                box(43,48.9,y-0.8,World.upper-0.8,62,71.5,.wallPanel)
                box(48,48.9,y-0.8,World.upper-0.8,71.5,112.4,.wallPanel)
                for patch in [site(44.87,48,71.5,77.91),site(43,48,77.91,112.4)] {
                    prism(patch,9,World.upper-0.8,.wallPanel)
                    prism(patch,8.97,9,.ceiling,solid:false)
                }
            } else {
                box(-32.3,-29.74,y-0.8,World.upper-0.8,62,112.4,.wallPanel)
                box(-29.74,-27,y-0.8,9,62,70,.wallPanel)
                box(-29.74,-27,9,World.upper-0.8,62,112.4,.wallPanel)
                box(-29.74,-27,8.97,9,70,112.4,.ceiling,solid:false)
            }
            // Return the hall fascia above the glazed bays and carry the
            // identification panels clear of the window heads.
            for face in [site(48.9,55.83,112.4,147.3),site(28.8,55.83,147.3,152.08)] {
                prism(face,y+3.54,12,.hallWall,solid:false)
            }
            for fascia in [site(55.83,56.01,112.4,141),site(28.8,48,152.08,152.26)] {
                prism(fascia,y+3.48,y+3.63,.steel,solid:false)
                prism(fascia,11.78,12,.truss,solid:false)
            }
            prism(site(edge-0.13,edge+0.13,112.4,141),y+3.4,12.4,.wallPanel,solid:false)
            prism(site(28.8,edge,140.88,141.12),y+3.4,12.4,.wallPanel,solid:false)
            westGalleryServices(hall)
            for deck in [site(edge,48,112.4,141),site(28.8,48,141,144.5)] {
                floor(deck,y:y,.slab,rail:false)
                overlay(deck,.lobbyFloor,y:y)
                prism(deck,y+3.4,y+3.52,.ceiling,solid:false)
                area("West \(hall) Gallery","西\(hall) 通路",1,deck,.west,label:false)
            }
            // Enclose the junction beyond the doors and finish the perimeter
            // of the balcony where the new gallery meets the old one.
            wallX(z:112.4,min(x(edge),x(48)),max(x(edge),x(48)),y,y+3.5,.wallPanel,
                  doors:[Door(hall==2 ? -28.4 : 45.5,hall==2 ? 2.36 : 4.6,3.35)],t:0.16)
            wallZ(x:x(28.8),143.1,144.5,y,y+3.5,.wallPanel,t:0.16)
            for z in stride(from:Float(113.5),through:142,by:3) {
                prism(site(46.2,46.55,z-0.65,z+0.65),y+3.34,y+3.4,.light,solid:false)
            }
            for a in stride(from:Float(30),to:45,by:3) {
                prism(site(a-0.65,a+0.65,142.65,143),y+3.34,y+3.4,.light,solid:false)
            }

            // E_W1_d and E_W2_d tabulate net areas. Solve a common clear
            // depth for each bank after reserving the 140 mm partitions.
            var sideStart:Float = 112.4, endStart:Float = 28.8
            let spans: [(Int,Float,[Float])] = [
                (2,81,[113.55,122.25]),(3,43,[124.55]),(4,43,[133.95]),
                (5,45,[136.25,139.85]),(7,53,[35]),(6,85,[37.3,46.85])]
            for (number,size,doors) in spans {
                let side = number < 6
                let depth:Float = side ? 212/27.9 : 138/18.78
                let a = side ? sideStart : endStart
                let lo = a+0.14, hi = lo+size/depth
                let b = hi+((number==5 || number==6) ? 0.14 : 0)
                if side { sideStart = b } else { endStart = b }
                func footprint(_ lo:Float,_ hi:Float,_ front:Float,_ rear:Float) -> [P2] {
                    side ? site(48+front,48+rear,lo,hi) : site(lo,hi,144.5+front,144.5+rear)
                }
                func part(_ lo:Float,_ hi:Float,_ front:Float,_ rear:Float,
                          _ low:Float,_ high:Float,_ mat:Mat,solid:Bool=false) {
                    prism(footprint(lo,hi,front,rear),y+low,y+high,mat,solid:solid)
                }
                let rear = depth+0.08
                let end = rear+0.15
                let room = footprint(a,b,0,end)
                let clear = footprint(lo,hi,0.08,rear)
                floor(room,y:y,.slab,rail:false)
                overlay(room,.westMeetingFloor,y:y)
                prism(room,y+3.4,y+3.54,.ceiling,solid:false)
                area("West \(hall) Meeting Room \(number)","西\(hall) 商談室（\(number)）",1,clear,.west,label:false)
                if side {
                    wallZ(x:x(48),a,b,y,y+3.4,.officeWall,doors:doors.map{Door($0,1.42,2.25)},t:0.16)
                } else {
                    wallX(z:144.5,min(x(a),x(b)),max(x(a),x(b)),y,y+3.4,.officeWall,
                          doors:doors.map{Door(x($0),1.42,2.25)},t:0.16)
                }
                for door in doors {
                    for s:Float in [-1,1] {
                        let t = door+0.746*s
                        part(t-0.036,t+0.036,-0.13,0.13,0,2.33,.steel)
                    }
                    part(door-0.78,door+0.78,-0.13,0.13,2.25,2.33,.steel)
                    sign("西\(hall)  商談室（\(number)）",side ? x(47.84) : x(door),y+2.59,
                         side ? door : 144.34,yaw:side ? (hall == 1 ? west : east) : north,width:1.9)
                }
                part(a,lo,0,end,0,3.4,.officeWall,solid:true)
                if hi<b { part(hi,b,0,end,0,3.4,.officeWall,solid:true) }
                let mid = (lo+hi)/2
                // Tall individual lights with Venetian blinds in the official
                // panoramas. Keep a continuous sill and a closed head.
                let large = number==2 || number==6
                let offsets:[Float] = large ? [-3.55,0,3.55] : [-1.31,1.31]
                var cursor = lo
                for offset in offsets {
                    let t = mid+offset
                    part(cursor,t-0.39,rear,end,0,3.4,.officeWall,solid:true)
                    part(t-0.39,t+0.39,rear,end,0,0.15,.steel,solid:true)
                    part(t-0.39,t+0.39,rear,end,3.19,3.4,.officeWall,solid:true)
                    part(t-0.39,t+0.39,rear+0.09,rear+0.12,0.15,3.19,.clearPane,solid:true)
                    for s:Float in [-1,1] {
                        let v = t+s*0.364
                        part(v-0.026,v+0.026,rear-0.01,end,0.15,3.19,.steel,solid:true)
                    }
                    for i in 0..<54 {
                        let h = 0.19+Float(i)*0.055
                        part(t-0.34,t+0.34,rear+0.018,rear+0.065,h,h+0.044,.shellMetal)
                    }
                    part(t-0.34,t+0.34,rear,rear+0.09,3.1,3.19,.steel)
                    cursor = t+0.39
                }
                part(cursor,hi,rear,end,0,3.4,.officeWall,solid:true)
                // Clock on the end wall, cable outlets and recessed light banks.
                let center = rear/2
                sign("West room clock",side ? x(48+center) : x(lo+0.012),y+2.82,
                     side ? lo+0.012 : 144.5+center,yaw:side ? south : (hall==1 ? east : west),width:0.36,height:0.36)
                for t in [lo,hi-0.025] {
                    part(t,t+0.025,0.09,rear,0.06,0.15,.steel)
                    part(t,t+0.025,0.09,rear,0.92,0.946,.ivory)
                    for v:Float in [1.38,center,rear-1.38] {
                        part(t,t+0.025,v-0.05,v+0.05,0.22,0.34,.dark)
                    }
                }
                let count = large ? 5 : 3
                for i in 0..<count {
                    let t = lo+(hi-lo)*(Float(i)+0.5)/Float(count)
                    for v:Float in [1.36,center,rear-1.36] {
                        part(t-0.21,t+0.21,v-0.72,v+0.72,3.36,3.4,.steel)
                        part(t-0.19,t+0.19,v-0.7,v+0.7,3.35,3.36,.light)
                    }
                }
                for v in [center-1.22,center+1.22] {
                    for t in (large ? [mid-2.2,mid+2.2] : [mid]) {
                        for s:Float in [-1,1] {
                            let c = v+s*0.19
                            part(t-0.71,t+0.71,c-0.035,c+0.035,3.38,3.4,.shopVent)
                        }
                    }
                }
                // Rooms 3 and 4 are shown clear. The other unphotographed
                // rooms use the corresponding footprint's movable setup.
                if large {
                    for t in [mid-1.12,mid+1.12] {
                        part(t-0.88,t+0.88,0.21,0.33,0.19,1.68,.shellMetal,solid:true)
                        for s:Float in [-1,1] {
                            let k = t+s*0.81
                            part(k-0.035,k+0.035,0.14,0.56,0.12,0.2,.steel)
                            part(k-0.035,k+0.035,0.44,0.54,0.06,0.12,.dark)
                        }
                    }
                    for t in [mid-3.3,mid,mid+3.3] {
                        for v:Float in [2.73,5.82] {
                            part(t-0.88,t+0.88,v-0.41,v+0.41,0.76,0.81,.ivory,solid:true)
                            for s:Float in [-1,1] {
                                let leg = t+s*0.71
                                part(leg-0.03,leg+0.03,v-0.038,v+0.038,0.1,0.76,.portalRod)
                                part(leg-0.035,leg+0.035,v-0.37,v+0.37,0.07,0.11,.portalRod)
                                let seat = v+s*0.67, back = seat+s*0.22
                                for k:Float in [-1,1] {
                                    let c = t+k*0.41
                                    part(c-0.219,c+0.219,seat-0.21,seat+0.21,0.48,0.54,.seat,solid:true)
                                    part(c-0.22,c+0.22,back-0.03,back+0.03,0.65,0.91,.seat)
                                    for f:Float in [-1,1] {
                                        let foot = c+f*0.184
                                        for z in [back,seat-s*0.17] {
                                            part(foot-0.013,foot+0.013,z-0.013,z+0.013,0.06,z==back ? 0.81 : 0.48,.steel)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // E_W_all, sheet 2. The inner wall of each hall lines up with the
    // meeting room doors. The hall-side windows sit above the 4F floor.
    private func westFifthFloor() {
        let u = World.upper, y = World.westFifth, cap = y+3.75
        let eastCore: [Float] = [48.98,51.32,105.2,109.4]
        let southCore: [Float] = [6.75,9.25,147.6,151.8]
        for c in [eastCore,southCore] {
            fireStair(c[0],c[1],c[2],c[3],top:y,doorHigh:false,base:u,flights:4)
        }
        let outer:Float = 8.18
        let sideFace = 48.6+outer, endFace = 147+outer
        slab(46.35,sideFace,91,147,holes:[eastCore],y:y,top:.lobbyFloor)
        slab(-8.4,48.6,147,endFace,holes:[southCore],y:y,top:.lobbyFloor)
        floor(rect(-8.4,46.35,144.75,147),y:y,.slab,rail:false)
        overlay(rect(-8.4,46.35,144.75,147),.lobbyFloor,y:y)
        let outline = pts(-8.4,144.75,46.35,144.75,46.35,91,sideFace,91,sideFace,147,48.6,147,48.6,endFace,-8.4,endFace)
        prism(outline,cap,cap+0.26,.roof,solid:false)
        prism(outline,cap-0.08,cap,.ceiling,solid:false)
        wallZ(x:46.35,91,144.75,y,cap,.wallPanel,t:0.17)
        wallX(z:144.75,-8.4,46.35,y,cap,.wallPanel,t:0.17)
        wallX(z:91,46.35,sideFace,y,cap,.westMeetingWall,t:0.18)
        wallZ(x:-8.4,144.75,endFace,y,cap,.westMeetingWall,t:0.18)
        wallX(z:147,48.6,sideFace,y,cap,.wallPanel,t:0.17)
        wallZ(x:48.6,147,endFace,y,cap,.wallPanel,t:0.17)
        for x in stride(from:Float(-7),to:48,by:3) {
            box(x-0.67,x+0.67,cap-0.13,cap-0.08,145.7,146,.light,solid:false)
        }
        for z in stride(from:Float(92),to:145,by:3) {
            box(47.3,47.6,cap-0.13,cap-0.08,z-0.67,z+0.67,.light,solid:false)
        }
        for (x,z) in [(Float(50.15),Float(105.2)),(8,147.6)] {
            if x < 10 {
                sign("5F  商談室  Meeting Rooms",x,u+3.13,146.68,yaw:north,width:2.6)
            } else {
                sign("5F  商談室  Meeting Rooms",48.26,u+3.13,103.9,yaw:west,width:2.6)
            }
            sign("4F  展示ホール  Halls",x,y+2.85,z-0.23,yaw:north,width:2.3)
        }
        // Local depth runs toward the exhibition floor for both wings.
        for hall in [3,4] {
            let eastWing = hall == 3
            let start:Float = eastWing ? 91 : -8.4, end:Float = eastWing ? 147 : 48.6
            let facing = eastWing ? west : north
            func point(_ a:Float,_ depth:Float)->P2 {
                eastWing ? P2(48.6+depth,a) : P2(a,147+depth)
            }
            func footprint(_ a:Float,_ b:Float,_ d:Float,_ e:Float)->[P2] {
                let p = point(a,d), q = point(b,e)
                return rect(p.x,q.x,p.y,q.y)
            }
            func block(_ a:Float,_ b:Float,_ d:Float,_ e:Float,_ low:Float,_ high:Float,_ mat:Mat,solid:Bool=false) {
                prism(footprint(a,b,d,e),y+low,y+high,mat,solid:solid)
            }
            // Close the hall side behind the stair landings and service core.
            if eastWing {
                block(102.9,112.5,outer-0.18,outer,0,3.75,.wallPanel,solid:true)
                block(143.1,end,outer-0.18,outer,0,3.75,.wallPanel,solid:true)
            } else {
                block(3.6,12.3,outer-0.18,outer,0,3.75,.wallPanel,solid:true)
            }
            let rooms:[(Int,Float,Float,Float)] = eastWing
                ? [(2,91,102.9,88),(3,112.5,123.4,81),(4,123.4,135.1,89),(0,135.1,143.1,48)]
                : [(5,-8.4,3.6,88),(4,12.3,24,85),(3,24,35.8,87),(2,35.8,43.7,58),(-1,43.7,48.6,0)]
            var dividers = Set<Float>()
            for (number,a,b,size) in rooms {
                let title = number > 0 ? "West \(hall) Meeting Room \(number)" : (number == 0 ? "West Dressing Room" : "West Kitchenette")
                let jp = number > 0 ? "西\(hall) 商談室（\(number)）" : (number == 0 ? "西3・4 更衣室" : "西3・4 給湯室")
                // Net room areas from E_W3_d and E_W4_d. Wrap the actual
                // column faces, including the lining, before solving depth.
                let l = a+0.09, r = b-0.09
                let pierFace:Float = eastWing ? 6.63 : 5.23
                let piers = eastWing ? [Float(101.7),122.8,134.5] : Self.westEndPiers
                let pier = piers.first { $0>l && $0<r }
                let occupied:Float = pier == nil ? 0 : 0.94
                let rear = size>0 ? 0.09+(size-occupied*(pierFace-0.09))/(r-l-occupied) : 6.52
                var site = [point(l,0.09),point(r,0.09),point(r,rear)]
                if let t = pier {
                    site += [point(t+0.47,rear),point(t+0.47,pierFace),
                             point(t-0.47,pierFace),point(t-0.47,rear)]
                    block(t-0.47,t+0.47,pierFace,rear,0,3.75,.westMeetingWall,solid:true)
                }
                site.append(point(l,rear))
                area(title,jp,Area.fifth,site,.west,label:false)
                overlay(footprint(a,b,0,rear),number > 0 ? .westMeetingFloor : .terrazzo,y:y+0.062,t:0.012)
                let mid = (l+r)/2
                let slots:[Float] = number<=0 ? [] : (size>60 ? [-3.24,0,3.24] : [-1.65,1.65])
                var cursor = l
                for offset in slots {
                    let c = mid+offset
                    block(cursor,c-0.4,rear,outer,0,3.75,.westMeetingWall,solid:true)
                    block(c-0.4,c+0.4,rear,outer,0,0.12,.steel,solid:true)
                    block(c-0.4,c+0.4,rear,outer,3.23,3.75,.westMeetingWall,solid:true)
                    for s:Float in [-1,1] {
                        let v = c+s*0.37
                        block(v-0.03,v+0.03,rear-0.012,outer,0.12,3.23,.steel,solid:true)
                    }
                    block(c-0.34,c+0.34,rear+0.06,rear+0.09,0.12,3.23,.clearPane,solid:true)
                    // High-set blind on West 4, lowered in the West 3 panorama.
                    for i in 0..<(eastWing ? 54 : 6) {
                        let h = 3.15-Float(i)*0.055
                        block(c-0.34,c+0.34,rear+0.01,rear+0.05,h,h+0.042,.shellMetal)
                    }
                    cursor = c+0.4
                }
                block(cursor,r,rear,outer,0,3.75,.westMeetingWall,solid:true)
                for v in [a,b] where dividers.insert(v).inserted && v != start && v != end {
                    block(v-0.09,v+0.09,0,outer,0,3.75,.westMeetingWall,solid:true)
                }
                let doors:[Float] = number > 0 && b-a > 9 ? [a+1.25,b-1.25] : [b-1.35]
                let openings = doors.map { Door($0,1.45,2.3) }
                if eastWing { wallZ(x:48.6,a,b,y,cap,.westMeetingWall,doors:openings,t:0.18) }
                else { wallX(z:147,a,b,y,cap,.westMeetingWall,doors:openings,t:0.18) }
                for door in doors {
                    for s:Float in [-1,1] {
                        let v = door+s*0.76
                        block(v-0.04,v+0.04,-0.14,0.14,0,2.37,.steel)
                    }
                    block(door-0.8,door+0.8,-0.14,0.14,2.3,2.38,.steel)
                    let p = point(door,-0.15)
                    sign(jp,p.x,y+2.64,p.y,yaw:facing,width:1.55)
                }
                if number > 0 {
                    // Leave the main floor available for event-specific setups.
                    let center = rear/2
                    let dial = point(l+0.015,center)
                    sign("West room clock",dial.x,y+2.84,dial.y,yaw:eastWing ? south : east,width:0.36,height:0.36)
                    for t in [l,r-0.026] {
                        block(t,t+0.026,0.09,rear,0.074,0.16,.steel)
                        block(t,t+0.026,0.09,rear,0.94,0.962,.ivory)
                        for v:Float in [1.3,center,rear-1.3] {
                            block(t,t+0.026,v-0.06,v+0.06,0.22,0.34,.dark)
                        }
                    }
                    let banks = size>60 ? 5 : 3
                    for i in 0..<banks {
                        let t = l+(r-l)*(Float(i)+0.5)/Float(banks)
                        for v:Float in [1.38,center,rear-1.38] {
                            block(t-0.22,t+0.22,v-0.74,v+0.74,3.615,3.67,.steel)
                            block(t-0.2,t+0.2,v-0.71,v+0.71,3.61,3.615,.light)
                        }
                    }
                    for t in [mid-1.85,mid+1.85] {
                        for v in [center-1.23,center+1.23] {
                            for s:Float in [-1,1] {
                                let d = v+s*0.18
                                block(t-0.69,t+0.69,d-0.03,d+0.03,3.65,3.67,.shopVent)
                            }
                        }
                        let p = point(t,center)
                        let cover = (0..<16).map { i -> P2 in
                            let angle = Float(i)*Float.pi/8
                            return p+P2(cos(angle),sin(angle))*0.095
                        }
                        prism(cover,y+0.074,y+0.08,.steel,solid:false)
                    }
                    for i in 0..<2 {
                        let t = l+2.38+Float(i)*0.42
                        block(t-0.19,t+0.19,0.14,0.51,0.08,0.65,.ivory,solid:true)
                        block(t-0.2,t+0.2,0.13,0.52,0.65,0.69,.steel)
                        block(t-0.14,t+0.14,0.21,0.44,0.69,0.7,.dark)
                    }
                } else {
                    for t in stride(from:a+1.5,to:b-0.4,by:2.8) {
                        for v:Float in [1.6,4.7] { block(t-0.66,t+0.66,v,v+0.31,3.59,3.69,.light) }
                    }
                    let counterEnd = (pier ?? b)-0.62
                    block(a+0.2,counterEnd,rear-0.85,rear-0.07,0.06,0.9,.wood,solid:true)
                    block(a+0.16,counterEnd+0.04,rear-0.92,rear-0.05,0.9,0.98,.steel)
                    if number == 0 {
                        block(a+0.2,b-0.2,rear-0.14,rear-0.02,1.05,2.2,.cityGlass)
                        block(a+1,b-1,3.42,3.98,0.07,0.49,.stageMaple,solid:true)
                    } else {
                        block(a+0.46,a+1.32,5.7,6.28,0.98,1.02,.rail)
                    }
                }
            }
        }
        area("West 5F Corridor","西展示棟 5階",Area.fifth,outline,.west)
    }

    private func buildRooftop() {
        let u = World.upper
        rooms(42.5, 47.9, 78, 146.2, PlanWalls.f4, y: u, top: u + 4.4,
              open: [[42,44.87,75.21,77.91],[43.2,49.5,91.4,101.18],[43.2,49.5,112.39,122.3],[41,49.5,102.8,105.05], [47.3, 49.5, 81.5, 91.5], [47.3, 49.5, 125.3, 132.5]])
        rooms(-30, 42.5, 140.5, 146.2, PlanWalls.f4, y: u, top: u + 4.4,
              open: [[-8.55,1.23,141.43,148],[14.16,23.94,141.43,148],[6.35,9.65,139,148],[26.6, 35, 140, 148], [-17.7, -9.3, 140, 148]])
        box(42.5, 48.6, u + 4.4, u + 4.6, 78, 147, .roof, solid: false)
        // The curtain wall follows x+z=114.2. Set both layers back
        // together so the corner does not project through the glazing.
        func roomCap(_ back:Float) -> [P2] {
            pts(-25.35,140.5,42.5,140.5,42.5,back,-30,back,-30,145.15)
        }
        prism(roomCap(147),u+4.4,u+4.6,.roof,solid:false)
        prism(roomCap(146.2),u+4.6,u+5.41,.wallPanel,solid:false)
        // E_W_rooftop_d sheet 1, registered to the four outer stair cores.
        // The outside edge steps out at three viewing bays and at the truck road.
        let bays:[(Float,Float)] = [(69,103.5),(111,145.5),(157,185.5)]
        for (a,b) in bays {
            floor(rect(-85.1,-82,a,b),y:u,.slab,rail:false)
            box(-85.1,-84.97,u+0.59,u+1.72,a,b,.glass)
            for end in [a,b] {
                box(-85.1,-82,u,u+1.72,end-0.06,end+0.06,.glass)
            }
            area("Rooftop Exhibition Area","屋上展示場",2,rect(-85.1,-82,a,b),.west,label:false)
        }
        let apron = pts(-74.8,196.5,-74.8,199.7,-63,199.7,-63,203,-38,203,-38,196.5)
        floor(apron,y:u,.slab)
        area("Rooftop Exhibition Area","屋上展示場",2,apron,.west,label:false)
        overlay(apron,.roofResin,y:u,t:0.025)
        // Leave the two 1F stair cutouts open through the finish.
        for patch in [rect(-77.4,-38,62,196.5),rect(-38,-30,66.9,105.2),rect(-30,-14.8,73.5,105.2),
                      pts(-30,64,-20.5,73.5,-30,73.5),
                      rect(-38,-14.8,109.4,129),rect(-35.1,-14.8,105.2,109.4),
                      rect(-14.8,21.5,73.5,84),pts(21.5,75.5,30,84,21.5,84),rect(-33.5,-30,62,66.9),
                      pts(-38,129,-14.8,129,-31,145.2,-38,145.2),rect(-38,-31,145.2,147)] {
            overlay(patch,.roofResin,y:u,t:0.025)
        }
        // Narrow perimeter drain, then a timber promenade outside the show floor.
        for (a,b) in bays {
            // Four broad risers between the perimeter drain and timber deck.
            for k in 0..<4 {
                let t = -77.48-Float(k)*0.43
                let y = u+0.15*Float(k+1)
                box(t-0.43,t,u,y,a,b,.concrete)
                box(t-0.045,t,u+0.15*Float(k),y-0.01,a,b,.steel,solid:false)
            }
            box(-85.1,-83.03,u,u+0.6,a,b,.roofResin)
            box(-83.03,-80.96,u,u+0.6,a,b,.roofTimber)
            box(-80.96,-79.2,u,u+0.6,a,b,.roofResin)
            for edge:Float in [-83.03,-80.96] {
                box(edge-0.025,edge+0.025,u+0.6,u+0.609,a,b,.shellMetal,solid:false)
            }
            box(-77.44,-77.17,u+0.04,u+0.055,a,b,.annexGrate,solid:false)
            for i in 0..<4 {
                let z = a+(Float(i)+0.5)*(b-a)/4
                roofSeat(-84.03,z,planted:i%2==0,rise:0.6)
                roofSeat(-80.19,z,planted:i%2==1,rise:0.6)
                // Alternating dark and pale low blocks along the drain.
                for offset:Float in [-0.83,0.83] {
                    let t = z+offset
                    box(-77.11,-76.68,u,u+0.36,t-0.21,t+0.21,offset<0 ? .dark : .wallPanel)
                }
            }
            for z in stride(from:a+0.25,to:b,by:1.5) {
                box(-84.98,-84.9,u+0.6,u+1.77,z-0.04,z+0.04,.steel,solid:false)
            }
            for h:Float in [0.18,0.48,0.78,1.12] {
                box(-84.99,-84.91,u+h+0.6,u+h+0.645,a,b,.truss,solid:false)
            }
        }
        for z:Float in [75.4,84.5,93.5,102.6,117.8,135.6,144.6] {
            let x:Float = -37.6
            prism([P2(x,z-0.9),P2(x+0.9,z),P2(x,z+0.9),P2(x-0.9,z)],u,u+0.51,.concrete)
            box(x-0.375,x+0.375,u+0.51,u+0.64,z-0.375,z+0.375,.wallPanel,solid:false)
        }
        for z:Float in [80,89,98,122.1,131] { roofSeat(-37.6,z,planted:true) }
        // Outer pavilions retain the service volumes under the raised discs.
        for z:Float in [65.2,106.8,150.7,193.4] {
            roofReflector(-79.7,z)
        }
        roofStairPavilion()
        roofGlazing()
    }

    private func roofSeat(_ x:Float,_ z:Float,planted:Bool,rise:Float = 0) {
        let u = World.upper+rise
        if planted {
            box(x-0.66,x+0.66,u,u+0.54,z-2.25,z+2.25,.wallPanel)
            box(x-0.59,x+0.59,u+0.54,u+0.66,z-2.18,z+2.18,.grass,solid:false)
            for t:Float in [-1.46,0,1.46] {
                for dx:Float in [-0.33,0.33] { rooftopPlants.append(V3(x+dx,u+0.65,z+t)) }
            }
            for dx:Float in [-0.82,0.82] {
                box(x+dx-0.16,x+dx+0.16,u+0.38,u+0.45,z-2.24,z+2.24,.concrete,solid:false)
            }
        } else {
            for dz:Float in [-1.2,1.2] {
                box(x-0.29,x+0.29,u,u+0.4,z+dz-0.11,z+dz+0.11,.steel)
            }
            box(x-0.32,x+0.32,u+0.34,u+0.39,z-1.68,z+1.68,.dark)
            for i in -2...2 {
                let t = x+Float(i)*0.14
                box(t-0.063,t+0.063,u+0.39,u+0.46,z-1.69,z+1.69,.wood,solid:false)
            }
        }
    }

    // West rooftop photograph, perimeter pavilions. The four column heads
    // sit halfway along the edges of a folded diamond beneath the reflector.
    private func roofReflector(_ x:Float,_ z:Float) {
        let u = World.upper
        // Utility doors face both the exhibition floor and the steps.
        box(x+0.65,x+1.85,u,u+2.37,z-2.22,z+2.22,.hallBase)
        box(x+0.63,x+1.95,u+2.37,u+2.43,z-2.22,z+2.22,.shellMetal,solid:false)
        for i in 0..<4 {
            let t = z-1.32+Float(i)*0.88
            box(x+1.85,x+1.91,u+0.1,u+2.34,t-0.43,t+0.43,.canopy,solid:false)
            let latch = t+(i%2 == 0 ? 0.35 : -0.35)
            box(x+1.91,x+1.96,u+1.12,u+1.24,latch-0.03,latch+0.03,.steel,solid:false)
            for y:Float in [0.25,1.16,2.11] {
                let hinge = t+(i%2 == 0 ? -0.4 : 0.4)
                box(x+1.91,x+1.94,u+y,u+y+0.11,hinge-0.018,hinge+0.018,.shellMetal,solid:false)
            }
        }
        for side:Float in [-1,1] {
            let t = z+side*2.13
            box(x-2.14,x+1.81,u,u+2.37,t-0.38,t+0.38,.wallPanel)
            box(x-2.15,x+1.83,u+2.37,u+2.44,t-0.4,t+0.4,.steel,solid:false)
            let face = t+side*0.42
            box(x+0.49,x+1.55,u+0.12,u+2.33,face-0.04,face+0.04,.canopy,solid:false)
            box(x+0.58,x+0.64,u+1.12,u+1.24,face-0.07,face+0.07,.steel,solid:false)
            for h:Float in [0.42,2.01] {
                box(x+1.49,x+1.54,u+h,u+h+0.13,face-0.063,face+0.063,.shellMetal,solid:false)
            }
        }
        roofPavilionFrame(x,z,dx:2.15,dz:2.34,reflector:true)
    }

    private func roofPavilionFrame(_ x:Float,_ z:Float,dx:Float,dz:Float,reflector:Bool) {
        let u = World.upper
        func at(_ dx:Float,_ h:Float,_ dz:Float) -> V3 { V3(x+dx,u+h,z+dz) }
        func rod(_ a:V3,_ b:V3,_ w:Float,_ h:Float) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:.shellMetal))
        }
        func drum(_ a:Float,_ b:Float,_ r:Float,_ low:Float,_ high:Float,_ mat:Mat,_ count:Int = 16) {
            let ring = (0..<count).map { i -> P2 in
                let angle = Float(i)*2*Float.pi/Float(count)
                return P2(a+r*cos(angle),b+r*sin(angle))
            }
            prism(ring,u+low,u+high,mat,solid:false)
        }
        let tips = [at(2*dx,7.18,0),at(0,8.5,2*dz),at(-2*dx,7.18,0),at(0,8.5,-2*dz)]
        let hub = at(0,8.18,0)
        for i in tips.indices {
            let tip = tips[i], next = tips[(i+1)%4]
            let head = (tip+next)*0.5
            let a = head.x, b = head.z
            // Two square stages with projecting copings, then a tubular shaft.
            for (r,base,top):(Float,Float,Float) in [(0.56,0,3.14),(0.43,3.2,4.17)] {
                box(a-r,a+r,u+base,u+top,b-r,b+r,.wallPanel)
                let lip = r+0.045
                box(a-lip,a+lip,u+top,u+top+0.06,b-lip,b+lip,.canopy,solid:false)
            }
            drum(a,b,0.212,4.23,7.51,.portalRod)
            for y:Float in [6.76,7.08,7.4] {
                drum(a,b,0.244,y,y+0.06,.shellMetal)
            }
            drum(a,b,0.13,7.51,7.87,.steel)
            rod(tip,next,0.095,0.15)
            rod(tip,hub,0.108,0.16)
            let brace = tip+(next-tip)*0.28
            rod(brace,hub,0.065,0.09)
            if reflector { rod(head,at((a-x)*0.94,8.53,(b-z)*0.94),0.071,0.071) }
            if a>x {
                // Pairs of small fixtures fixed to the show-floor side.
                for offset:Float in [-0.23,0.23] {
                    let h = u+7.78, t = b+offset
                    box(a,a+0.37,h-0.12,h+0.12,t-0.135,t+0.135,.steel,solid:false)
                    box(a+0.37,a+0.39,h-0.09,h+0.09,t-0.107,t+0.107,.light,solid:false)
                }
            }
        }
        guard reflector else { return }
        drum(x,z,0.09,8.15,8.53,.steel)
        drum(x,z,2.98,8.49,8.54,.canopy,40)
        drum(x,z,3.1,8.54,8.68,.shellMetal,40)
        drum(x,z,3.02,8.68,8.72,.wallPanel,40)
    }

    // The rooftop drawing shows a common terrace opening and a T-shaped
    // screen. Keep the W1 stair landing in the front part of the enclosure.
    private func roofStairPavilion() {
        let u = World.upper
        let x:Float = -37, z:Float = 109
        roofPavilionFrame(x,z,dx:2.34,dz:3.35,reflector:false)
        // Flank the existing stair. The split return behind it preserves a
        // full walking lane on each side of the entrance screen.
        box(-40.48,-37.68,u,u+3.58,105.12,107.56,.wallPanel)
        box(-35.02,-33.65,u,u+3.58,105.12,109.48,.wallPanel)
        box(-37.68,-35.02,u+3.2,u+3.58,105.12,109.48,.wallPanel,solid:false)
        box(-37.68,-35.02,u+3,u+3.2,105.08,105.12,.shellMetal,solid:false)
        box(-40.48,-33.65,u,u+3.58,111.97,112.83,.wallPanel)
        box(-34.85,-33.65,u,u+3.58,109.48,111.97,.wallPanel)
        wallZ(x:-40.35,107.56,111.97,u,u+3.58,.wallPanel,doors:[Door(109.79,2.04,2.32)],t:0.26)
        wallZ(x:-39.12,108.91,110.67,u,u+2.94,.wallPanel,t:0.15)
        wallX(z:109.79,-39.12,-34.85,u,u+3.58,.wallPanel,t:0.16)
        box(-40.23,-34.84,u+3.04,u+3.58,109.47,111.97,.ceiling,solid:false)
        box(-40.23,-37.68,u+3.04,u+3.58,107.56,109.47,.ceiling,solid:false)
        for h:Float in [108.2,111.34] {
            box(-40.03,-37.9,u+3,u+3.04,h-0.08,h+0.08,.light,solid:false)
        }
        for t:Float in [108.77,110.81] {
            box(-40.53,-40.13,u,u+2.34,t-0.046,t+0.046,.steel,solid:false)
        }
        box(-40.54,-40.12,u+2.31,u+2.38,108.72,110.86,.shellMetal,solid:false)
        sign("化粧室  Toilets",-40.54,u+2.82,109.79,yaw:west,width:2.15,height:0.38)
        sign("← 女性   Women",-39.22,u+1.74,109.79,yaw:west,width:1.48,height:0.27)
        sign("男性   Men →",-39.22,u+1.38,109.79,yaw:west,width:1.48,height:0.27)
        // Pale panel joints and recessed maintenance leaves on the front.
        for t:Float in [-40.48,-39.34,-38.2,-37.68,-35.02,-33.65] {
            box(t-0.014,t+0.014,u,u+3.58,105.086,105.12,.steel,solid:false)
        }
        for h:Float in [1.08,2.24,3.25] {
            for (a,b):(Float,Float) in [(-40.48,-37.68),(-35.02,-33.65)] {
                box(a,b,u+h,u+h+0.023,105.085,105.12,.steel,solid:false)
            }
            box(-40.51,-40.48,u+h,u+h+0.023,105.12,107.56,.steel,solid:false)
        }
        for t:Float in [-38.25,-34.02] {
            box(t-0.4,t+0.4,u+0.04,u+2.22,105.046,105.11,.steel,solid:false)
            box(t-0.37,t+0.37,u+0.09,u+2.19,105.027,105.046,.canopy,solid:false)
            box(t-0.31,t-0.275,u+0.93,u+1.15,104.97,105.027,.shellMetal,solid:false)
        }
        box(-40.54,-33.59,u+3.58,u+3.69,105.04,112.91,.shellMetal,solid:false)
        // The inner frame carries a glazed pyramidal lantern and a centre
        // tie in place of the circular reflector above the perimeter bays.
        let apex = V3(x,u+4.71,z)
        func rib(_ a:V3,_ b:V3,_ w:Float) {
            beams.append(Beam(p0:a,p1:b,width:w,height:w,mat:.shellMetal))
        }
        let ring = [V3(-1.57,0,-1.57),V3(1.57,0,-1.57),V3(1.57,0,1.57),V3(-1.57,0,1.57)]
        for i in ring.indices {
            let base = V3(x,u+3.72,z)
            let a = base+ring[i], b = base+ring[(i+1)%4]
            roofLantern.append((a,b,apex))
            rib(a,b,0.11)
            rib(a,apex,0.075)
            rib((a+b)*0.5,apex,0.043)
        }
        rib(apex,V3(x,u+8.18,z),0.067)
    }

    private func westGalleryRise(_ t:Float) -> Float { 9.2+5.4*t }

    // Diagonal double-height gallery overlooking the exhibition terrace.
    // The rooftop photo shows two lights above each lower glazing bay.
    private func westFourGalleryRoof() {
        let u = World.upper
        func member(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ mat:Mat = .portalRod) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:mat))
        }
        func front(_ t:Float,_ y:Float) -> V3 { V3(-14.9-16.2*t,u+y,128.9+16.2*t) }
        func head(_ t:Float) -> V3 { front(t,westGalleryRise(t)) }
        func rear(_ p:V3) -> V3 { V3(p.x,p.y,146.72) }
        let drop = V3(0,0.19,0)
        let lip = V3(-0.48,0,-0.48)
        // Keep the daylight strip continuous as the roof narrows.
        func roofPoint(_ p:V3,_ d:Float) -> V3 {
            p+V3(0,0,min(146.72-p.z,10)*d)
        }
        for i in 0...28 {
            let t = Float(i)/28, a = head(t)
            let low:Float = abs(t*16.2*sqrt(2.0)-15.15)<2.1 ? 3.24 : 0.04
            if i%2 == 0 { member(front(t,low),front(t,5.57),0.12,0.12) }
            member(front(t,5.57),a,0.068,0.077)
            let start = roofPoint(a,0.34), end = roofPoint(a,0.46)
            member(start,end,0.065,0.105,.shellMetal)
            member(a+lip,start,0.045,0.088,.shellMetal)
            member(end,rear(a),0.045,0.088,.shellMetal)
            if i%4 == 0 {
                member(a-drop,rear(a)-drop,0.2,0.38,.wallPanel)
                if start.z-a.z>2.2 {
                    member(a-drop*2+V3(0,0,0.42),start-drop*2,0.14,0.05,.light)
                }
            }
            if i == 28 { break }
            let next = Float(i+1)/28, b = head(next)
            westGalleryGlass.append((front(t,5.57),front(next,5.57),b,a))
            for h:Float in [3.24,5.57,7.88,10.19,12.5] where westGalleryRise(next)>h {
                let begin = max(t,(h-9.2)/5.4)
                member(front(begin,h),front(next,h),0.11,h==5.57 ? 0.25 : 0.074)
            }
            member(a+lip-drop,b+lip-drop,0.28,0.46,.canopy)
            member(a+lip,b+lip,0.34,0.085,.shellMetal)
            member(rear(a),rear(b),0.19,0.18)
            let s = roofPoint(b,0.34), e = roofPoint(b,0.46)
            let mid = (a+b)*0.5
            member(mid+lip,(start+s)*0.5,0.036,0.075,.shellMetal)
            member((end+e)*0.5,rear(mid),0.036,0.075,.shellMetal)
            westGallerySheets.append((a+lip,b+lip,s,start))
            westGallerySheets.append((end,e,rear(b),rear(a)))
            westGalleryLights.append((start,s,e,end))
            member(start,s,0.105,0.2,.steel)
            member(end,e,0.105,0.2,.steel)
        }
        for t:Float in [0,1] {
            let h = head(t), bottom = front(t,t==0 ? 5.41 : 0)
            roofFolds.append((h,rear(h),bottom))
            roofFolds.append((bottom,rear(h),rear(bottom)))
            member(h,rear(h),0.22,0.31)
        }
    }

    // Both terrace faces use the same 32 bays as the atrium roof grid.
    // The outward slope is a dark window band. The upper slope returns
    // to the level skylight behind a projecting folded-metal edge.
    private func westAtriumEaves() {
        let u = World.upper
        func bar(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ mat:Mat = .portalRod) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:mat))
        }
        let corner = V3(-14.8,u+5.44,84)
        let outside = V3(-17.52,u+8.83,81.28)
        let head = V3(-14.8,u+10.9,84)
        bar(corner,outside,0.15,0.15)
        bar(head,outside,0.15,0.15)
        for alongX in [false,true] {
            let span:Float = alongX ? 44.8 : 45
            let pitch = span/32
            func v(_ t:Float,_ depth:Float,_ h:Float) -> V3 {
                alongX ? V3(-14.8+t,u+h,84-depth) : V3(-14.8-depth,u+h,84+t)
            }
            // Miter the two faces at the common corner. Carry the central
            // transom around it and close the other end against the gallery.
            let tip = v(0,2.72,8.83)
            westEaveEnds.append((corner,tip,outside))
            roofFolds.append((head,outside,tip))
            bar(tip,outside,0.25,0.23)
            bar((corner+tip)*0.5,(corner+outside)*0.5,0.074,0.08)
            roofFolds.append((v(span,0,5.44),v(span,2.72,8.83),v(span,0,10.9)))
            for i in 0...32 {
                let a = Float(i)*pitch, b = Float(i+1)*pitch
                let sill = v(a,0,5.44), lip = v(a,2.72,8.83), ridge = v(a,0,10.9)
                bar(sill,lip,0.083,0.115)
                bar(lip,ridge,0.069,0.098,.shellMetal)
                if i.isMultiple(of:4) {
                    // Tie the fascia into the nearest upper grid chord.
                    let inset:Float = alongX ? 1.3 : 0.8
                    let chord = v((alongX ? 0.8 : 1.3)+Float(i)*1.375,inset,10.6)
                    bar(lip,chord,0.135,0.19,.wallPanel)
                    bar(V3(chord.x,u+8,chord.z),lip,0.087,0.095,.steel)
                }
                if i==32 { break }
                let next = v(b,2.72,8.83), bottom = v(b,0,5.44)
                westEaveGlass.append((sill,bottom,next,lip))
                bar((sill+lip)*0.5,(bottom+next)*0.5,0.074,0.08)
                bar(sill,bottom,0.23,0.18)
                bar(lip,next,0.26,0.25,.canopy)
                bar(v(a,2.83,8.76),v(b,2.83,8.76),0.094,0.073,.shellMetal)
                let high = v(b,0,10.9)
                westEaveCaps.append((lip,next,high,ridge))
                bar(ridge,high,0.14,0.16)
                bar(v(a,1.96,9.44),v(b,1.96,9.44),0.076,0.073,.steel)
                // Repeated low triangular caps along the skylight edge.
                if i%4 == 2 {
                    let peak = v((a+b)*0.5,0,11.23)
                    let toe = v((a+b)*0.5,0.59,10.45)
                    roofFolds.append((ridge,high,peak))
                    roofFolds.append((ridge,peak,toe))
                    roofFolds.append((toe,peak,high))
                    bar(peak,toe,0.049,0.056,.shellMetal)
                }
            }
        }
    }

    private func roofGlazing() {
        let u = World.upper
        westFourGalleryRoof()
        westAtriumEaves()
        // Square-panel return at the high end of the curtain wall.
        box(-38.35,-38.25,u,u+14.7,147,196.5,.wallPanel,solid:false)
        box(-38.49,-38.24,u+14.66,u+14.88,146.57,196.5,.steel,solid:false)
        box(-38.44,-38.35,u,u+0.48,147,196.5,.concrete,solid:false)
        box(-38.35,-30.96,u,u+14.72,146.62,146.75,.wallPanel,solid:false)
        box(-38.45,-30.91,u+14.71,u+14.85,146.53,146.83,.shellMetal,solid:false)
        for i in 0...6 {
            let x = -38.35+Float(i)*1.22
            box(x-0.018,x+0.018,u+0.12,u+14.71,146.59,146.62,.steel,solid:false)
        }
        for i in 1...13 {
            let y = u+Float(i)*1.05
            box(-38.35,-31.04,y-0.014,y+0.014,146.58,146.62,.steel,solid:false)
        }
        // Recess trim, sill, projecting side window and the deeper end bays.
        box(-33.12,-31.84,u,u+2.88,146.51,146.62,.pierFrame,solid:false)
        box(-33.04,-31.92,u+0.08,u+2.78,146.49,146.51,.wallPanel,solid:false)
        box(-37.48,-36.29,u+0.63,u+1.74,146.41,146.61,.canopy,solid:false)
        box(-38.62,-38.35,u+4.03,u+8.32,147.28,151.16,.pierPane,solid:false)
        for z:Float in [147.28,148.57,149.86,151.16] {
            box(-38.69,-38.32,u+4.03,u+8.32,z-0.045,z+0.045,.shellMetal,solid:false)
        }
        for h:Float in [4.03,6.17,8.32] {
            box(-38.69,-38.32,u+h-0.055,u+h+0.055,147.23,151.21,.shellMetal,solid:false)
        }
        for z in stride(from:Float(152),to:196.4,by:5.5) {
            box(-38.4,-38.35,u+0.48,u+14.67,z,z+0.045,.steel,solid:false)
            box(-38.76,-38.35,u+5.21,u+5.43,z+1.1,z+2.66,.shellMetal,solid:false)
        }
        box(-38.47,-38.35,u+6.2,u+6.33,151.5,196.45,.wallPanel,solid:false)
    }

    // South exhibition floors share column axes. The secondary steelwork and
    // fixture spacing are estimated from the venue's interior photographs.
    // E_S1_c through E_S4_c. The drawings face the gallery on the
    // right. Positive drawing offsets therefore decrease world X.
    private func southServiceCovers(_ bay:SouthBay,base:Float) {
        let cx = bay.cx, cz = bay.cz
        let lower = base == 0
        if lower {
            for x in [cx-15.815,cx+15.815] {
                box(x-0.39,x+0.39,base+0.062,base+0.064,cz-34.5,cz+34.5,.southPit,solid:false)
            }
        }
        for row in -5...5 {
            let z = cz+Float(row)*5.75
            if lower {
                // The run beside the fire service recess turns toward
                // the gallery at the second row past the centreline.
                let start:Float = row==2 ? -74.65 : -79.5
                box(start,-19.5,base+0.062,base+0.067,z-0.39,z+0.39,.southPit,solid:false)
                if row==2 {
                    let outline = pts(start,z-0.39,start,z+0.39,-79.5,z-0.84,-79.5,z-1.62)
                    prism(outline,base+0.062,base+0.067,.southPit,solid:false)
                }
                continue
            }
            // The upper lid groups alternate single and double widths.
            // Two secondary pits alone occupy the centre row.
            func cover(_ offset:Float,_ width:Float) {
                let x = cx-offset
                box(x-width/2,x+width/2,base+0.062,base+0.067,z-0.445,z+0.445,.southPit,solid:false)
            }
            if row==0 {
                for offset:Float in [-17.25,17.25] { cover(offset,0.78) }
                continue
            }
            let paired = !row.isMultiple(of:2)
            for k in -5...5 {
                let offset = Float(k)*5.75
                cover(offset,paired && abs(k) != 3 ? 1.9 : 1.02)
            }
            for offset:Float in [-25.2,-19,-13.7,-7.95,-2.2,3.55,9.3,15.5,19,26.55] {
                cover(offset,1.02)
            }
            if paired {
                cover(-15.5,1.02)
                cover(13.7,1.02)
            }
        }
    }

    private func southInterior(_ bay: SouthBay, number: Int) {
        let a = bay.cz - bay.half, b = bay.cz + bay.half
        let u = World.upper
        let marker = bay.cz + (number == 1 ? -0.7 : 0.6)
        for base in [Float(0), u] {
            southServiceCovers(bay,base:base)
            let cap = base + (base == 0 ? 12 : 13)
            columns(xs: [-50], zs: [number == 1 ? b - 2.9 : a + 2.9], base, cap, size: 1.52, round: true, mat: .wallPanel)
            // Square piers sit inside the perimeter recesses. The lower
            // west stair and escalator cutout replaces one of each pair.
            let rows: [Float] = number == 1 ? [266.2,272.1,301.4,307.3] : [336.7,342.6,372,377.9]
            for (i,z) in rows.enumerated() {
                let xs: [Float] = base == 0 && i == 2 ? [-16.6] : [-82.4,-16.6]
                columns(xs:xs,zs:[z],base,base+4.4,size:1.28,mat:.wallPanel)
            }
            let endZ = number == 1 ? a - 0.68 : b + 0.68
            // The upper south end piers stand in front of the projecting
            // columns on the room divisions, clear of the open leaves.
            if number==1 && base==u {
                columns(xs:[-70.55,-64.67,-34.6,-28.69],zs:[253.8],base,base+4.4,size:1.28,mat:.wallPanel)
            } else {
                columns(xs: [-70.4, -64.4, -35.6, -29.6], zs: [endZ], base, base+4.4, size: 1.28, mat: .wallPanel)
            }
            // The lower hall lining wraps behind the 2F rooms. Keep the
            // original 69 m truss and floor grid beyond the soffit.
            let inset:Float = number == 1 && base == 0 ? 2.48 : 0
            let end = number == 1 ? a+inset : b
            box(-80, -19, base + 5, cap, end - 0.29, end + 0.29, .wallPanel, solid: false)
            for y: Float in [7.55, 10.05] {
                box(-80, -19, base + y, base + y + 0.86, end - 0.32, end + 0.32, .southFascia, solid: false)
            }
            for i in 0..<10 {
                let x = -76.5 + Float(i) * 6
                box(x - 0.78, x + 0.78, base + 4.88, base + 5, end - 0.55, end + 0.55, .light, solid: false)
            }
            for side: Float in [-1, 1] {
                let x = bay.cx + side * 30.5
                func trim(_ offset: Float, _ depth: Float, _ y: Float, _ h: Float, _ z: Float, _ width: Float, _ mat: Mat) {
                    let p = x - side * offset
                    box(p - depth / 2, p + depth / 2, base + y, base + y + h, z - width / 2, z + width / 2, mat, solid: false)
                }
                trim(0.11, 0.2, 5, cap - base - 5, bay.cz+inset/2, 69-inset, .wallPanel)
                for y: Float in [7.55, 10.05] {
                    trim(0.25, 0.1, y, 0.86, bay.cz+inset/2, 69-inset, .southFascia)
                    trim(0.26, 0.12, y, 0.055, bay.cz+inset/2, 69-inset, .rail)
                    for i in 0..<12 {
                        let z = a + (Float(i) + 0.5) * 5.75
                        guard abs(z-marker) > 3.7, z-a > inset+1.2 else { continue }
                        for dz: Float in [-0.89, 0.89] {
                            airOutlets.append((V3(x-side*0.31,base+y+0.43,z+dz),P2(-side,0),0.219))
                        }
                        if y < 8 { trim(0.34, 0.35, 4.93, 0.08, z, 1.4, .light) }
                    }
                }
                trim(0.46, 0.86, 0, cap - base, marker, 5.9, .southFascia)
                trim(0.91, 0.035, 0.15, 5.78, marker, 4.08, .shutter)
                for edge: Float in [-2.09,2.09] { trim(0.925,0.07,0,6.04,marker+edge,0.085,.steel) }
                sign("南 \(number + (base == 0 ? 0 : 2))", x - side * 0.94, base + 8.1, marker,
                     yaw: side < 0 ? east : west, width: 3.85)
            }
        }

        // Timber-faced lower chords, services and lights above the 12 m datum.
        for i in 0...12 {
            let x = -80 + Float(i) * 61 / 12
            box(x - 0.23, x + 0.23, 12, 12.64, a, b, .southBeam, solid: false)
            box(x - 0.38, x + 0.38, 13.45, 14.1, a, b, .steel, solid: false)
            if i == 12 { continue }
            // Ladder trays run between the timber grid and the slab.
            for dx:Float in [0.33,0.88] {
                box(x+dx-0.04,x+dx+0.04,12.49,12.68,a,b,.rail,solid:false)
            }
            for k in 0..<144 {
                let z = a+Float(k)*69/144
                box(x+0.34,x+0.87,12.54,12.59,z,z+0.052,.steel,solid:false)
            }
            for j in 0..<12 {
                let z = a + Float(j) * 5.75
                let dx: Float = j % 2 == 0 ? 1 : -1
                beams.append(Beam(p0: V3(x, 12.5, z + 2.875 - dx * 2.875),
                                  p1: V3(x, 14.1, z + 2.875 + dx * 2.875), width: 0.23, height: 0.24, mat: .truss))
                for dz: Float in [0.76, 4.99] {
                    box(x+0.29,x+0.92,12.27,12.55,z+dz-0.32,z+dz+0.32,.rail,solid:false)
                    box(x+0.38,x+0.83,12.23,12.28,z+dz-0.22,z+dz+0.22,.southLamp,solid:false)
                }
                for offset: Float in [1.8, 2.45, 3.1] {
                    box(x + offset, x + offset + 0.12, 13.03, 13.15, z, z + 5.75, .steel, solid: false)
                }
            }
        }
        for j in 0...12 {
            let z = a + Float(j) * 5.75
            box(-80, -19, 12.01, 12.63, z - 0.23, z + 0.23, .southBeam, solid: false)
            box(-80, -19, 13.2, 13.42, z + 0.65, z + 1.2, .steel, solid: false)
        }

        // Offset upper nodes tie the four corners of each lower square
        // to a common apex. The upper chords follow the stepped diamond.
        func tube(_ p:V3,_ q:V3,_ width:Float,_ mat:Mat = .truss) {
            beams.append(Beam(p0:p,p1:q,width:width,height:width,mat:mat))
        }
        func node(_ i:Int,_ j:Int,_ high:Bool) -> V3 {
            let x = (Float(i)+(high ? 0.5 : 0))*2.5
            let z = (Float(j)+(high ? 0.5 : 0))*2.875
            return bay.point(x,z,high ? bay.chordHeight(x,z) : u+13.13)
        }
        for i in -12...12 {
            for j in -12...12 {
                let p = node(i,j,false)
                if i<12 { tube(p,node(i+1,j,false),0.103) }
                if j<12 { tube(p,node(i,j+1,false),0.103) }
                guard i<12 && j<12 else { continue }
                let top = node(i,j,true)
                if i<11 { tube(top,node(i+1,j,true),0.098) }
                if j<11 { tube(top,node(i,j+1,true),0.098) }
                for (di,dj) in [(0,0),(1,0),(0,1),(1,1)] {
                    tube(top,node(i+di,j+dj,false),0.076)
                }
                if i % 4 == 0 && j % 4 == 0 && abs(i)<12 && abs(j)<12 {
                    // Two banks of three downlights hang from a common rail.
                    for side:Float in [-1,1] {
                        let z = p.z+side*0.79
                        box(p.x-0.8,p.x+0.8,u+13.19,u+13.37,z-0.23,z+0.23,.rail,solid:false)
                        for dx:Float in [-0.53,0,0.53] {
                            let x = p.x+dx
                            box(x-0.205,x+0.205,u+13.055,u+13.19,z-0.2,z+0.2,.dark,solid:false)
                            box(x-0.166,x+0.166,u+13.01,u+13.06,z-0.165,z+0.165,.southLamp,solid:false)
                        }
                    }
                }
            }
        }
        // Deeper triangular girders follow the four edges of the raised roof.
        let tips:[P2] = [P2(30,0),P2(0,-34.5),P2(-30,0),P2(0,34.5)]
        for i in tips.indices {
            let left = tips[i], right = tips[(i+1)%4]
            func edge(_ t:Float,_ h:Float) -> V3 {
                let q = left+(right-left)*t
                return bay.point(q.x,q.y,u+h)
            }
            tube(edge(0,13),edge(1,13),0.3,.rail)
            tube(edge(0,14.12),edge(1,14.12),0.22)
            for j in 0..<12 {
                let t = Float(j)/12
                let apex = edge(t+1/24,14.12)
                tube(edge(t,13.1),apex,0.145)
                tube(edge(t+1/12,13.1),apex,0.145)
            }
        }
    }

    // 2F guide plan, registered between the two vestibules. Coordinates here
    // precede the westward translation shared by the whole South connection.
    private func southWalks() {
        let d = World.deck, axis: Float = -92.6
        for start: Float in [66.3,110.3,154.3] {
            let end = start+35
            escalator(from:P2(axis,start),to:P2(axis,end),y0:d,y1:d)
            for offset:Float in [-1.33,0,1.33] {
                let x = axis+offset
                solids.append(Solid(pts:rect(x-0.055,x+0.055,start-1.56,end+1.56),y0:d,y1:d+1.03))
                box(x-0.055,x+0.055,d+0.16,d+0.26,start-1.3,end+1.3,.rail,solid:false)
            }
            for x in [axis-0.665,axis+0.665] {
                for edge in [x-0.49,x+0.49] {
                    box(edge-0.019,edge+0.019,d+0.069,d+0.072,start,end,.safetyYellow,solid:false)
                }
                for (z,dir) in [(start,Float(-1)),(end,Float(1))] {
                    let landing = z+dir*1.14
                    box(x-0.65,x+0.65,d+0.021,d+0.035,landing-1.13,landing+1.13,.rail,solid:false)
                    box(x-0.642,x+0.642,d+0.035,d+0.067,landing-1.123,landing+1.123,.walkwayLanding,solid:false)
                    for step:Float in [0.057,1.46,2.24] {
                        let line = z+dir*step
                        box(x-0.643,x+0.643,d+0.067,d+0.071,line-0.009,line+0.009,.dark,solid:false)
                    }
                    for side:Float in [-1,1] {
                        let post = x+side*0.585
                        box(post-0.048,post+0.048,d+0.068,d+0.165,landing-0.17,landing+0.17,.dark,solid:false)
                    }
                    let grate = z+dir*2.46
                    for i in -7...7 {
                        let u = x+Float(i)*0.065
                        for row in -3...3 {
                            let dot = grate+Float(row)*0.035
                            box(u-0.014,u+0.014,d+0.02,d+0.026,dot-0.011,dot+0.011,.steel,solid:false)
                        }
                    }
                }
            }
        }
    }

    private func southCorridorInterior() {
        let d = World.deck, a: Float = 35.4, b: Float = 210.9
        overlay(rect(-97.8,-90.7,a,b),.walkwayStone,y:d,t:0.018)
        // Low continuous sill facing the bay. Four panes per structural bay.
        wallZ(x:-97.86,a,b,d,d+0.38,.canopy,t:0.32)
        wallZ(x:-97.9,a,b,d+0.38,d+2.85,.pierPane,t:0.16)
        wallZ(x:-97.86,a,b,d+2.85,d+3.4,.canopy,t:0.32)
        box(-98.02,-97.37,d+0.33,d+0.41,a,b,.canopy,solid:false)
        box(-97.79,-97.51,d+0.41,d+0.47,a,b,.steel,solid:false)
        box(-97.79,-97.51,d+2.78,d+2.86,a,b,.steel,solid:false)
        let pitch = (b-a)/20
        for i in 0...80 {
            let z = a+Float(i)*pitch/4
            box(-97.99,-97.55,d+0.41,d+2.83,z-0.059,z+0.059,.steel,solid:false)
            if i%4 != 0 { continue }
            box(-97.89,-97.32,d+0.4,d+2.92,z-0.15,z+0.15,.canopy,solid:false)
            if i%16 == 8 {
                box(-97.54,-97.27,d+0.76,d+2.92,z-0.49,z+0.49,.wallPanel,solid:false)
                box(-97.4,-95.65,d+2.53,d+2.64,z-0.46,z+0.46,.canopy,solid:false)
                box(-97.26,-95.68,d+2.51,d+2.53,z-0.44,z+0.44,.steel,solid:false)
                box(-97.25,-97.21,d+1.06,d+2.54,z-0.045,z+0.045,.canopy,solid:false)
                box(-97.26,-97.24,d+0.86,d+1.05,z-0.07,z+0.07,.dark,solid:false)
            }
        }
        // Layered ceiling with two continuous coves, return-air grille and
        // curved transitions at the window and solid walls.
        box(-94.92,-92.79,d+2.96,d+3.37,a,b,.walkwayCeiling,solid:false)
        box(-92.79,-92.4,d+3.058,d+3.38,a,b,.southSlot,solid:false)
        for edge:Float in [-94.92,-92.4] {
            box(edge-0.014,edge+0.014,d+3.09,d+3.21,a,b,.light,solid:false)
        }
        for (x0,x1) in [(Float(-97.72),Float(-94.91)),(-90.78,-92.41)] {
            func profile(_ j:Int) -> V3 {
                let t = Float(j)/10
                return V3(x0+(x1-x0)*t,d+2.81+0.49*sqrt(t), (a+b)/2)
            }
            for j in 0..<10 {
                beams.append(Beam(p0:profile(j),p1:profile(j+1),width:b-a,height:0.08,mat:.walkwayCeiling))
            }
            for i in 1..<20 {
                let z = a+Float(i)*pitch
                for j in 0..<10 {
                    var p = profile(j), q = profile(j+1)
                    p.z = z
                    q.z = z
                    p.y -= 0.011
                    q.y -= 0.011
                    beams.append(Beam(p0:p,p1:q,width:0.016,height:0.03,mat:.steel))
                }
            }
        }
        for i in 0..<80 {
            let z = a+Float(i)*pitch/4
            if abs(z-46.2)<1.4 || abs(z-205)<1.4 { continue }
            box(-90.808,-90.79,d+0.04,d+2.9,z-0.008,z+0.008,.steel,solid:false)
        }
        // Return-air blades run across the slot. Set them back from the
        // lower lip so the channel retains its depth at grazing angles.
        for x:Float in [-92.79,-92.4] {
            box(x-0.014,x+0.014,d+2.945,d+3.15,a,b,.steel,solid:false)
        }
        for i in 0..<1560 {
            let z = a+(Float(i)+0.5)*(b-a)/1560
            beams.append(Beam(p0:V3(-92.785,d+2.953,z),p1:V3(-92.405,d+2.953,z),
                              width:0.008,height:0.092,mat:.steel))
        }
        // The ceiling panels cross the entire passage at the glazed sign.
        for z:Float in [61.78,63.47] {
            box(-94.92,-92.79,d+2.949,d+2.965,z-0.006,z+0.006,.steel,solid:false)
        }
        for x:Float in [-94.96,-92.33] {
            box(x-0.021,x+0.021,d+2.898,d+2.977,61.765,61.837,.steel,solid:false)
        }
        // Removable inspection panels and the recessed door beside the
        // first landing, as seen from the West end of the corridor.
        for z:Float in [64.85,108.85,152.85] {
            box(-90.875,-90.79,d+0.02,d+2.29,z-0.517,z+0.517,.steel,solid:false)
            box(-90.88,-90.873,d+0.046,d+2.25,z-0.487,z+0.487,.wallPanel,solid:false)
            box(-90.902,-90.88,d+0.85,d+1.04,z+0.354,z+0.403,.steel,solid:false)
            box(-90.956,-90.89,d+0.945,d+0.98,z+0.32,z+0.407,.steel,solid:false)
            box(-90.947,-90.891,d+0.748,d+0.806,z+0.353,z+0.404,.dark,solid:false)
            for h:Float in [0.21,1.16,2.07] {
                box(-90.894,-90.87,d+h,d+h+0.085,z-0.501,z-0.473,.rail,solid:false)
            }
        }
        for (l,r) in [(Float(35.4),Float(44.9)),(47.5,203.7),(206.3,210.9)] {
            box(-90.825,-90.798,d+0.018,d+0.09,l,r,.steel,solid:false)
            box(-90.815,-90.798,d+1.174,d+1.183,l,r,.steel,solid:false)
        }
        sign("南展示棟  South Halls  190m",-93.66,d+2.64,61.8,yaw:north,width:2.8)
    }

    // South Hall 2F plan. The triangular counter faces arriving visitors at
    // the turn from the waterfront connection into the long concourse.
    private func southReception() {
        let d = World.deck
        // The public face curves back toward the staff opening. Carry the
        // radius through the recessed plinth and the two thin counter edges.
        func counter(_ inset:Float) -> [P2] {
            let r:Float = 0.32-inset
            var outline = [P2(-90.35-inset,223.96+inset)]
            for i in 0...12 {
                let a = Float.pi*Float(i)/24
                outline.append(P2(-90.93-r*sin(a),224.28-r*cos(a)))
            }
            for i in 0...12 {
                let a = Float.pi*Float(i)/24
                outline.append(P2(-90.93-r*cos(a),228.38+r*sin(a)))
            }
            outline.append(P2(-90.35-inset,228.7-inset))
            return outline
        }
        prism(counter(0.055),d,d+0.135,.steel)
        prism(counter(0),d+0.135,d+1.026,.deskOak)
        prism(counter(-0.032),d+1.026,d+1.06,.steel)
        prism(counter(-0.037),d+1.06,d+1.093,.canopy)
        let wing = pts(-90.35,228.7,-88.42,226.77,-88.94,226.25,-90.35,227.66)
        prism(wing,d,d+0.135,.steel)
        prism(wing,d+0.135,d+1.026,.deskOak)
        prism(wing,d+1.026,d+1.06,.steel)
        prism(wing,d+1.06,d+1.093,.canopy)
        // Two backlit maps on freestanding stainless bases. Keep the staff
        // access along the short end of the desk clear.
        for (index,z) in [Float(223.24),225.19].enumerated() {
            box(-87.94,-87.45,d,d+0.26,z-0.87,z+0.87,.steel)
            box(-87.87,-87.57,d+0.26,d+2.27,z-0.908,z+0.908,.rail)
            box(-87.903,-87.85,d+0.28,d+2.25,z-0.897,z+0.897,.light,solid:false)
            sign(index==0 ? "South site directory" : "South level directory",
                 -87.91,d+1.265,z,yaw:west,width:1.78,height:1.96)
            for h:Float in [0.345,2.18] {
                for side:Float in [-1,1] {
                    let v = z+side*0.825
                    box(-87.923,-87.904,d+h,d+h+0.021,v-0.011,v+0.011,.steel,solid:false)
                }
            }
        }
        box(-91.23,-91.13,d+2.46,d+3.175,225.19,227.51,.canopy,solid:false)
        for side:Float in [-1,1] {
            sign("案内所  Information",-91.18+0.058*side,d+2.815,226.35,
                 yaw:side<0 ? west : east,width:2.30,height:0.698)
        }
        // Flared jacket at the point where the desk meets the hall wall.
        frusta.append(Frustum(cx:-91.48,cz:229.51,y0:d+0.09,half0:0.36,y1:d+3.18,half1:0.64,mat:.canopy))
        box(-91.84,-91.14,d,d+0.1,229.15,229.87,.steel)
        box(-91.84,-91.14,d+0.1,d+3.15,229.15,229.87,.canopy)
        for side:Float in [-1,1] {
            beams.append(Beam(p0:V3(-91.85,d+0.09,229.51+side*0.36),
                              p1:V3(-92.13,d+3.18,229.51+side*0.64),width:0.035,height:0.035,mat:.portalRod))
        }
        // Low ceiling over the desk and its approach, with recessed channels.
        box(-100.9,-87.75,d+3.18,d+3.42,218.6,229,.southCove,solid:false)
        for i in 0...4 {
            let z = 218.65+Float(i)*2.56
            box(-100.85,-87.8,d+3.09,d+3.18,z,z+0.082,.steel,solid:false)
            for x:Float in [-98,-94,-90] {
                box(x-0.19,x+0.19,d+3.07,d+3.1,z,z+0.08,.light,solid:false)
            }
        }
        // Inspection lids, pin spots and transverse reveals above the queue.
        for x:Float in [-99.15,-95.55,-92.05,-88.96] {
            for z:Float in [219.99,225.05,227.58] {
                box(x-0.29,x+0.29,d+3.169,d+3.18,z-0.29,z+0.29,.steel,solid:false)
                box(x-0.283,x+0.283,d+3.166,d+3.169,z-0.283,z+0.283,.southCove,solid:false)
                let circle = (0..<16).map { j -> P2 in
                    let angle = Float(j)*Float.pi/8
                    return P2(x+0.72+cos(angle)*0.042,z+sin(angle)*0.042)
                }
                prism(circle,d+3.154,d+3.18,.rail,solid:false)
            }
        }
        // Follow the turn to the hall entrances with a lit direction strip.
        box(-101.42,-91.96,d+2.58,d+3.145,230.04,230.18,.canopy,solid:false)
        sign("South reception directions",-96.69,d+2.86,230.026,yaw:north,width:9.42,height:0.55)
        box(-101.48,-91.75,d+3.145,d+3.42,229,237.48,.southCove,solid:false)
        box(-101.48,-91.75,d+3.42,d+5.62,237.34,237.48,.canopy,solid:false)
        for x:Float in [-99.69,-96.65,-93.63] {
            box(x-0.025,x+0.025,d+3.14,d+3.19,230.07,230.13,.steel,solid:false)
        }
        area("South Information","南展示棟 案内所",1,rect(-98,-87.75,222,229),.south,label:false)
    }

    // Estimate the clear width from the plan relative to the repeated hall bays.
    private var southPortals: [Door] { [Door(310,8.8,2.62), Door(380.6,8.8,2.62)] }

    // Keep relief behind the applied hall numerals and stop at shutter jambs.
    private func southTimberCourses(_ a:Float,_ b:Float,base:Float,rows:Int,shutters:[Float] = []) {
        for row in 0..<rows {
            let y = base+Float(row)*0.29
            let shift:Float = row.isMultiple(of:2) ? 0 : 0.083
            for j in -1...Int((b-a)/0.166) {
                let l = a+Float(j)*0.166+shift
                let left = max(a,l), right = min(b,l+0.162)
                if right-left < 0.02 || shutters.contains(where:{ left < $0+2.38 && right > $0-2.38 }) { continue }
                let depth:Float = (j+row).isMultiple(of:2) ? 0.055 : 0.021
                box(-91.84-depth,-91.838,y,y+0.285,left,right,.southBlocks,solid:false)
            }
        }
    }

    // Aligned 2F drawing. Each pair shares an entry recess with doors on
    // opposite sides of the dividing wall. The four rooms are above 1-B/2-B.
    private var southMeetingPairs: [(lo:Float, left:Float, right:Float, hi:Float)] {
        [(273.46,277.79,278.07,282.54),(343.85,348.18,348.46,352.79)]
    }

    private func southMeetingPair(_ index:Int) {
        let pair = southMeetingPairs[index], d = World.deck
        let mid = (pair.left+pair.right)/2
        let entry = rect(-91.78,-90.06,mid-1.94,mid+1.94)
        overlay(entry,.lobbyFloor,y:d+0.04,t:0.017)
        box(-91.78,-90.04,d+2.56,d+2.66,mid-1.95,mid+1.95,.canopy,solid:false)
        for side:Float in [-1,1] {
            let jamb = mid+side*1.94
            box(-91.77,-90.06,d,d+2.57,jamb-0.044,jamb+0.044,.wallPanel)
            box(-91.47,-91.32,d+2.54,d+2.56,mid+side-0.28,mid+side+0.28,.light,solid:false)
        }
        box(-90.39,-90.08,d,d+2.58,mid-0.29,mid+0.29,.wallPanel)
        for room in 1...2 {
            let dir:Float = room==1 ? -1 : 1
            let lo = room==1 ? pair.lo : pair.right, hi = room==1 ? pair.left : pair.hi
            let center = (lo+hi)/2, door = mid+dir*0.95
            let name = "South \(index+1) Meeting Room \(room)", jp = "南\(index+1) 商談室（\(room)）"
            let plan = rect(-90.08,-81.42,lo,hi)
            area(name,jp,1,plan,.south,label:false)
            overlay(plan,.taupeCarpet,y:d+0.04,t:0.026)
            func item(_ x:Float,_ offset:Float,_ w:Float,_ depth:Float,_ h:Float,_ height:Float,_ mat:Mat,_ solid:Bool=false) {
                let z = center+dir*offset
                box(x-w/2,x+w/2,d+0.066+h,d+0.066+h+height,z-depth/2,z+depth/2,mat,solid:solid)
            }
            // Close the gaps in the traced wall around the two open doors.
            for edge:Float in [-1,1] {
                let z = door+edge*0.65
                box(-90.43,-90.02,d,d+2.22,z-0.037,z+0.037,.steel)
            }
            let hinge = door+dir*0.59
            box(-90.41,-90.03,d+2.19,d+2.62,door-0.67,door+0.67,.wallPanel)
            box(-91.49,-90.37,d+0.09,d+2.18,hinge-0.032,hinge+0.032,.officeWall)
            box(-91.39,-91.35,d+0.98,d+1.04,hinge-0.127,hinge+0.127,.rail,solid:false)
            box(-90.46,-89.99,d+0.063,d+0.074,door-0.61,door+0.61,.steel,solid:false)
            sign(jp+"  Meeting Room \(room)",-91.8,d+2.389,door,yaw:west,width:1.79,height:0.272)
            box(-91.78,-91.72,d+2.23,d+2.56,door-0.906,door+0.906,.steel,solid:false)
            box(-90.37,-90.03,d,d+2.69,min(hinge+dir*0.08,mid+dir*2.11),max(hinge+dir*0.08,mid+dir*2.11),.wallPanel)
            // Warm wall linings and skirting. Keep the inside edge of the
            // shared entry clear, with the wall clock facing the tables.
            item(-85.75,0,8.66,hi-lo,2.69,0.16,.southCove)
            for side:Float in [-1,1] {
                let gap = (hi-lo)/2
                item(-85.75,side*(gap-0.019),8.66,0.038,0,2.69,.southLining)
                item(-85.75,side*(gap-0.05),8.66,0.029,0,0.069,.dark)
            }
            item(-81.447,0,0.054,hi-lo,0,2.69,.southLining)
            item(-81.49,0,0.032,hi-lo,0,0.069,.dark)
            item(-90.01,0.797,0.17,2.708,0,2.69,.southLining,true)
            item(-89.91,0.797,0.03,2.708,0,0.069,.dark)
            sign("South office clock",-85.74,d+2.37,center-dir*((hi-lo)/2-0.06),yaw:dir<0 ? north : south,width:0.278,height:0.278)
            for x:Float in [-88.4,-85.74,-83.08] {
                for z:Float in [-1.26,1.26] {
                    item(x,z,1.97,0.099,2.657,0.033,.light)
                }
                item(x,0,1.29,0.79,2.662,0.025,.canopy)
                for z:Float in [-0.338,0.338] { item(x,z,1.23,0.041,2.652,0.011,.dark) }
            }
            for x:Float in [-89.33,-82.21] {
                item(x,-0.73,0.24,0.24,2.65,0.024,.louvre)
                item(x,0.58,0.55,0.55,2.682,0.008,.steel)
                item(x,0.58,0.53,0.53,2.679,0.004,.southCove)
            }
            // The venue views show folding tables, spare chairs and stacked
            // blue screens. Furniture is movable, so the aisle is left open.
            func chair(_ x:Float,_ z:Float,_ facing:Float) {
                item(x,z,0.425,0.424,0.403,0.063,.auditoriumBlue,true)
                item(x+facing*0.205,z,0.047,0.424,0.526,0.263,.auditoriumBlue)
                for dz:Float in [-0.183,0.183] {
                    item(x+facing*0.19,z+dz,0.021,0.022,0.04,0.61,.rail)
                    item(x-facing*0.19,z+dz,0.021,0.022,0.04,0.37,.rail)
                    item(x,z+dz,0.433,0.024,0.027,0.023,.rail)
                    for dx:Float in [-0.19,0.19] { item(x+dx,z+dz,0.046,0.045,0,0.036,.dark) }
                }
            }
            for x:Float in [-88.14,-86.01,-83.88] {
                item(x,1.06,0.62,1.81,0.675,0.052,.canopy,true)
                for side:Float in [-1,1] {
                    let foot = 1.06+side*0.785
                    item(x,foot,0.102,0.066,0.045,0.64,.wallPanel,true)
                    item(x,foot,0.596,0.072,0.025,0.053,.wallPanel)
                    chair(x-0.578,1.06+side*0.435,-1)
                }
            }
            for j in 0..<4 { chair(-81.91,0.075+Float(j)*0.49,1) }
            for j in 0..<3 {
                let x = -81.72-Float(j)*0.095
                item(x,-1.38,0.07,1.15,0.14,1.57,.auditoriumBlue,true)
                for dz:Float in [-0.575,0.575] {
                    item(x,-1.38+dz,0.036,0.033,0.05,1.69,.rail)
                    item(x,-1.38+dz,0.29,0.05,0.038,0.056,.steel)
                }
            }
            item(-89.87,-0.32,0.07,0.153,1.12,0.28,.canopy)
            item(-89.82,-0.32,0.046,0.076,1.16,0.21,.steel)
            for z:Float in [0.25,0.56] { item(-89.7,z,0.32,0.285,0,0.445,.southCabinet,true) }
            for x:Float in [-88.3,-84.44] { item(x,-2.115,0.156,0.041,0.235,0.077,.steel) }
        }
    }

    private func southConcourse() {
        let d = World.deck, u = World.upper
        southReception()
        // The wall panels above the two hall entrances are staggered timber
        // blocks. Bays between them contain service shutters.
        for i in 0..<2 {
            let portal = southPortals[i], z = portal.center
            let a = z-55, b = min(z+15.6,391)
            box(-91.84,-91.74,d+2.62,d+5.55,a,b,.southTimber,solid:false)
            let shutters:[Float] = [i==0 ? 286.1 : 356.5,z+7.5]
            southTimberCourses(a,b,base:d+2.62,rows:10,shutters:shutters)
            box(-91.94,-91.77,d+5.53,d+5.59,a,b,.light,solid:false)
            for center in shutters {
                box(-91.94,-91.82,d+0.03,d+5.52,center-2.28,center+2.28,.southShutter,solid:false)
                for side:Float in [-1,1] {
                    let end = center+side*2.3
                    box(-92,-91.79,d+0.03,d+5.52,end-0.066,end+0.066,.steel,solid:false)
                }
            }
            for side:Float in [-1,1] {
                let end = z+side*(portal.width/2+0.07)
                box(-91.92,-91.73,d,d+2.61,end-0.065,end+0.065,.steel,solid:false)
            }
            box(-91.93,-90.97,d+2.62,d+2.7,z-4.4,z+4.4,.canopy,solid:false)
            for offset:Float in [-3,0,3] {
                box(-90.3,-84,d+3.32,d+3.4,z+offset,z+offset+0.12,.light,solid:false)
            }
            sign("南 SOUTH "+String(i+1),-91.92,d+3.65,z+2.65,yaw:west,width:2.85)
        }
        // Folded soffit along the hall wall. Keep the stair wells and
        // daylight slots along the opposite wall open to the upper gallery.
        for i in 0..<27 {
            let a = 229+Float(i)*6, z = a+3
            let h = d+5.62
            box(-94.83,-91.5,h,h+0.12,a,a+5.98,.southCove,solid:false)
            beams.append(Beam(p0:V3(-94.83,h,z),p1:V3(-96.49,h+1.52,z),
                              width:5.98,height:0.15,mat:.southCove))
            box(-96.5,-96.37,h+1.52,u-0.8,a,a+6,.canopy,solid:false)
            // Narrow tracks bend with the plaster rather than terminating
            // at the corner. Twin clusters of three recessed lamps per bay.
            box(-94.85,-91.9,h-0.025,h,a+0.02,a+0.14,.steel,solid:false)
            beams.append(Beam(p0:V3(-94.83,h-0.024,a+0.08),p1:V3(-96.49,h+1.496,a+0.08),
                              width:0.063,height:0.03,mat:.steel))
            for x:Float in [-94.45,-93.15] {
                for off:Float in [-0.084,0,0.084] {
                    box(x+off-0.035,x+off+0.035,h-0.03,h-0.024,a+0.04,a+0.12,.dark,solid:false)
                    box(x+off-0.024,x+off+0.024,h-0.033,h-0.029,a+0.053,a+0.107,.light,solid:false)
                }
            }
        }
        // The west window head returns towards the aisle, concealing
        // the light source above the lower panes. Keep the escalator side clear.
        for i in 0..<42 {
            let z = 243+Float(i)*3.52
            let end = z+3.52
            box(-101.8,-101.33,d+0.37,u-0.81,z,z+0.16,.southReveal,solid:false)
            columns(xs:[-101.34],zs:[z+0.08],d+0.4,d+2.71,size:0.28,round:true,mat:.southReveal)
            for edge:Float in [z+0.16,end-0.05,z+1.815] {
                box(-101.65,-101.54,d+0.4,d+2.71,edge,edge+0.05,.steel,solid:false)
            }
            box(-101.65,-101.43,d+2.64,d+2.71,z,end,.steel,solid:false)
            beams.append(Beam(p0:V3(-101.65,d+2.71,z+1.76),p1:V3(-101.13,d+3.44,z+1.76),
                              width:3.50,height:0.115,mat:.southReveal))
            box(-101.65,-101.13,d+3.44,d+3.93,z,end-0.018,.southReveal,solid:false)
            box(-101.45,-101.21,d+3.93,d+3.956,z+0.19,end-0.03,.southGlow,solid:false)
            box(-101.64,-101.46,d+3.93,d+6.42,z+0.16,end-0.012,.southReveal,solid:false)
            box(-101.64,-101.36,d+6.42,d+6.49,z,end,.steel,solid:false)
            for offset:Float in [0.08,1.84] {
                box(-101.59,-101.32,d+3.93,u-0.81,z+offset-0.042,z+offset+0.042,.southReveal,solid:false)
            }
            box(-101.71,-101.14,d+0.3,d+0.42,z,end,.southReveal,solid:false)
            box(-101.34,-101.21,d+0.42,d+0.44,z+0.29,z+3.21,.southSlot,solid:false)
            box(-101.145,-101.134,d+0.315,d+0.397,z+0.29,z+3.21,.dark,solid:false)
            for k in 0..<3 {
                let h = d+0.323+Float(k)*0.026
                box(-101.14,-101.126,h,h+0.009,z+0.29,z+3.21,.steel,solid:false)
            }
        }
        // Groups of three triangular benches shown beside the window in plan.
        for center:Float in [258.7,329.1,387] {
            for i in -1...1 {
                let z = center+Float(i)*2.7
                let s:Float = i == 0 ? -1 : 1
                let x:Float = -99.4
                func seat(_ radius:Float) -> [P2] {
                    pts(x+s*radius,z,x-s*radius*0.4,z-radius,x-s*radius*0.64,z-radius*0.91,
                        x-s*radius*0.64,z+radius*0.91,x-s*radius*0.4,z+radius)
                }
                prism(seat(0.86),d,d+0.14,.steel)
                prism(seat(1.04),d+0.14,d+0.35,.wallPanel)
                prism(seat(1.16),d+0.35,d+0.47,.canopy)
            }
        }
    }

    // Register both plans at the hall partition (z 322). The upper
    // comb terminates on a short flat tongue inside the floor opening.
    private func southGalleryEscalators(_ bridge:Float) {
        let d = World.deck, u = World.upper, end = bridge-2.0
        let start = end-17.55, axis:Float = -99.46
        let apron = rect(axis-1.65,axis+1.65,end,bridge)
        floor(apron,y:u,.slab,thickness:0.52)
        overlay(apron,.steel,y:u,t:0.018)
        escalator(from:P2(axis,start),to:P2(axis,end),y0:d,y1:u)
        for x in [axis-1.33,axis,axis+1.33] {
            let step = (end-start)/44
            for i in 0..<44 {
                let t = Float(i)/44, z = start+t*(end-start), h = d+t*(u-d)
                solids.append(Solid(pts:rect(x-0.055,x+0.055,z,z+step),y0:h,y1:h+1.15))
            }
            for (z,h) in [(start-1.3,d),(end,u)] {
                solids.append(Solid(pts:rect(x-0.055,x+0.055,z,z+1.3),y0:h,y1:h+1.03))
            }
        }
        for side:Float in [-1,1] {
            let x = axis+side*0.665
            // Three removable floor plates along each lower approach.
            for panel in 0..<3 {
                let z = start-3.67+Float(panel)*0.78
                box(x-0.655,x+0.655,d+0.061,d+0.073,z,z+0.77,.steel,solid:false)
                for i in 0..<11 {
                    let line = z+0.04+Float(i)*0.069
                    box(x-0.626,x+0.626,d+0.073,d+0.075,line,line+0.012,.portalRod,solid:false)
                }
            }
            for (h,z) in [(d,start-1.32),(u,end+1.32)] {
                box(x-0.53,x+0.53,h+0.061,h+0.078,z-0.023,z+0.023,.safetyYellow,solid:false)
            }
            let edge = axis+side*1.49
            beams.append(Beam(p0:V3(edge,d-1.04,start),p1:V3(edge,u-1.04,end),
                              width:0.055,height:1.14,mat:.shellMetal))
            for i in 1..<10 {
                let t = Float(i)/10, z = start+t*(end-start), h = d+t*(u-d)
                box(edge-0.031,edge+0.031,h-1.04,h+0.085,z-0.012,z+0.012,.steel,solid:false)
            }
            box(edge-0.04,edge+0.04,u,u+1.05,end,bridge,.clearPane)
            box(edge-0.055,edge+0.055,u+1.05,u+1.1,end,bridge,.steel,solid:false)
        }
    }

    // The 4F plan has a wider mouth on the gallery side of each shutter.
    // Use the actual breaks in s4 rather than one cut through both walls.
    private var southUpperBays: [(start:Float, inner:Float, end:Float)] {
        [(272.21,280.59,282.54), (342.88,351.82,353.35)]
    }

    private func southUpperGallery(_ voids:[[Float]], end:Float) {
        let u = World.upper
        // Frames follow the five wells. Keep the cross-passages at the four
        // bridges clear between the pairs of opened leaves.
        for well in voids {
            let a = well[0], b = well[1]
            let count = max(1,Int(((b-a)/2.2).rounded()))
            box(-96.55,-96.49,u+1.05,u+4.55,a,b,.clearPane)
            for i in 0...count {
                let z = a+(b-a)*Float(i)/Float(count)
                box(-96.57,-96.4,u,u+4.57,z-0.043,z+0.043,.steel,solid:false)
            }
            for h:Float in [0.11,1.04,3.14,4.48] {
                box(-96.6,-96.37,u+h,u+h+0.07,a,b,.canopy,solid:false)
            }
        }
        for i in 1..<voids.count {
            let a = voids[i-1][1], b = voids[i][0]
            box(-96.59,-96.4,u+2.65,u+4.53,a,b,.clearPane,solid:false)
            box(-96.6,-96.31,u+2.55,u+2.68,a,b,.canopy,solid:false)
            // Transom mullions, hinged doors and glass returns along the
            // short edges of the wells. Leave an opening at each escalator.
            for j in 0...4 {
                let z = a+(b-a)*Float(j)/4
                box(-96.57,-96.4,u+2.68,u+4.56,z-0.034,z+0.034,.steel,solid:false)
            }
            for (z,hasRise) in [(a,i==2 || i==4),(b,false)] {
                let last:Float = hasRise ? -97.97 : -101.7
                box(last,-96.55,u+1.1,u+4.5,z-0.032,z+0.032,.clearPane,solid:false)
                for h:Float in [1.1,3.14,4.48] {
                    box(last,-96.55,u+h,u+h+0.065,z-0.048,z+0.048,.canopy,solid:false)
                }
                for x:Float in [last,-99.94,-98.24] where x<=(-96.55) && x>=last {
                    box(x-0.045,x+0.045,u,u+4.56,z-0.05,z+0.05,.steel)
                }
            }
            for z in [a+0.14,b-0.14] {
                box(-96.48,-95.55,u+0.08,u+2.54,z-0.035,z+0.035,.clearPane)
                for x:Float in [-96.45,-95.57] {
                    box(x-0.035,x+0.035,u+0.07,u+2.55,z-0.055,z+0.055,.steel,solid:false)
                }
                for side:Float in [-1,1] {
                    let handle = z+side*0.125
                    box(-95.76,-95.72,u+0.78,u+1.42,handle-0.021,handle+0.021,.portalRod,solid:false)
                    for h:Float in [0.82,1.38] {
                        box(-95.76,-95.72,u+h,u+h+0.032,min(handle,z),max(handle,z),.steel,solid:false)
                    }
                }
                box(-96.48,-95.55,u+0.97,u+1.04,z-0.065,z+0.065,.steel,solid:false)
            }
        }
        box(-102.67,-96.51,u+4.56,u+4.7,229,end,.southCove,solid:false)
        box(-96.51,-91.5,u+4.18,u+4.7,243,end,.southCove,solid:false)
        box(-96.35,-96.2,u+4.13,u+4.19,243,end,.southGlow,solid:false)
        for z in stride(from: Float(230), to:end-2,by:2.2) {
            box(-102.76,-102.57,u,u+4.56,z,z+0.09,.canopy,solid:false)
        }
        for z in stride(from: Float(244), to:end-1,by:4.4) {
            box(-96.19,-91.82,u+4.11,u+4.19,z,z+0.12,.steel,solid:false)
            for x:Float in [-95.6,-93.9,-92.2] {
                box(x-0.24,x+0.24,u+4.09,u+4.12,z,z+0.12,.light,solid:false)
            }
        }
        for (i,bay) in southUpperBays.enumerated() {
            let n = String(i+3), a = bay.start, b = bay.end
            let t = Float(i)*70.6
            box(-91.84,-91.73,u+2.62,u+4.18,a-5,b+2.8,.southTimber,solid:false)
            southTimberCourses(a-5,b+2.8,base:u+2.62,rows:5)
            box(-91.92,-91.77,u+4.07,u+4.16,a-5,b+2.8,.southGlow,solid:false)
            sign("南 SOUTH "+n,-91.94,u+3.33,b-1.56,yaw:west,width:2.85)
            for z in [a,b] {
                box(-91.75,-91.22,u,u+2.62,z-0.08,z+0.08,.steel)
            }
            box(-91.91,-91.19,u+2.56,u+2.63,a,b,.canopy,solid:false)
            // Retracted shutter with its guide channels and recessed side bay.
            for z in [a,bay.inner] {
                box(-87.23,-86.97,u,u+3.4,z-0.09,z+0.09,.steel)
            }
            box(-87.2,-87.03,u+2.93,u+3.4,a,bay.inner,.southShutter)
            box(-87.24,-86.99,u+2.89,u+2.95,a,bay.inner,.steel,solid:false)
            box(-87.21,-87.02,u+2.866,u+2.89,a,bay.inner,.dark,solid:false)
            box(-87.36,-86.86,u+3.4,u+3.67,a,bay.inner,.shellMetal,solid:false)
            // Closed soffit above the shutter and recessed light strips.
            box(-91.48,-80.01,u+3.4,u+3.69,a,b,.ceiling,solid:false)
            for edge in [a,bay.inner] {
                box(-87.27,-86.91,u+0.1,u+2.9,edge-0.044,edge+0.044,.dark,solid:false)
                for h:Float in [0.22,0.92,1.62,2.32] {
                    box(-87.29,-87.26,u+h,u+h+0.042,edge-0.024,edge+0.024,.steel,solid:false)
                }
            }
            for x:Float in [-91.55,-87.08,-80.02] {
                box(x-0.065,x+0.065,u+0.099,u+0.107,a,bay.inner,.steel,solid:false)
            }
            box(-87.19,-87.04,u,u+3.4,bay.inner,b,.wallPanel)
            for x:Float in [-90.3,-88.4,-85.3,-81.6] {
                box(x-0.08,x+0.08,u+3.31,u+3.4,a+0.3,bay.inner-0.3,.light,solid:false)
            }

            let door = 267+t
            sign("南"+n+" 主催者事務室  Organizer’s Office",-91.84,u+2.43,door,yaw:west,width:2.88,height:0.326)
            for z in [door-0.73,door+0.73] {
                box(-91.75,-91.21,u,u+2.24,z-0.045,z+0.045,.steel)
            }
            southOfficePassage(n,door:door)
            southOrganizerOffice(n,first:256.45+t,last:264.91+t)
            overlay(rect(-91.5,-87.07,a,b),.lobbyFloor,y:u+0.091,t:0.008)
            let landing = 304+t
            sign("← 南"+n+"  South "+n+"     ↓ 2F",-91.79,u+2.45,landing,yaw:west,width:3.55)
        }
    }

    // The short passage beside each organizer office has its own door
    // into the hall. The two leaves open away from the passage.
    private func southOfficePassage(_ n:String,door:Float) {
        let y = World.upper, inner = door+0.4
        box(-91.5,-84.71,y+2.67,y+2.8,door-1.95,door+1.3,.ceiling,solid:false)
        for x:Float in [-90.32,-88.1,-85.91] {
            box(x-0.11,x+0.11,y+2.63,y+2.67,door-0.48,door+0.83,.light,solid:false)
        }
        box(-84.73,-84.55,y+2.24,y+4.4,inner-0.66,inner+0.66,.wallPanel)
        for dz:Float in [-0.63,0.63] {
            box(-84.79,-84.49,y,y+2.24,inner+dz-0.034,inner+dz+0.034,.steel)
        }
        box(-84.79,-84.49,y+2.19,y+2.25,inner-0.66,inner+0.66,.steel,solid:false)
        sign("南"+n+"  ギャラリー  Gallery",-84.48,y+2.47,inner,yaw:east,width:2.18)
        for (hinge,z,dir,len) in [(Float(-91.74),door-0.64,Float(-1),Float(1.27)),
                                  (-84.55,inner+0.55,1,1.09)] {
            let tip = hinge+dir*len, l = min(hinge,tip), r = max(hinge,tip)
            box(l,r,y+0.09,y+2.18,z-0.032,z+0.032,.wallPanel)
            for h:Float in [0.12,2.1] {
                box(l,r,y+h,y+h+0.062,z-0.035,z+0.035,.steel,solid:false)
            }
            for h:Float in [0.29,1.04,1.89] {
                box(hinge-0.025,hinge+0.025,y+h,y+h+0.12,z-0.05,z+0.05,.rail,solid:false)
            }
            for side:Float in [-1,1] {
                let handle = tip-dir*0.115, face = z+side*0.081
                box(handle-0.022,handle+0.022,y+0.87,y+1.2,face-0.016,face+0.016,.rail,solid:false)
                for h:Float in [0.88,1.16] {
                    box(handle-0.021,handle+0.021,y+h,y+h+0.03,min(z,face),max(z,face),.rail,solid:false)
                }
            }
        }
        // Frame the turn from the shared passage into the office.
        let rear = door-2.04
        for x:Float in [-89.76,-87.54] {
            box(x-0.046,x+0.046,y+0.09,y+2.25,rear-0.09,rear+0.09,.steel,solid:false)
        }
        box(-89.8,-87.5,y+2.25,y+2.67,rear-0.08,rear+0.08,.wallPanel,solid:false)
        sign("南"+n+" 主催者事務室  Organizer’s Office",-88.65,y+2.43,rear+0.092,yaw:south,width:2.08)
    }

    // The lower offices face the exhibition floor. Local z runs from
    // the door and lockers towards the sink and equipment racks.
    private func southLowerOffice(_ number:Int, first:Float, last:Float) {
        let length = last-first, y:Float = 0.092
        let plan = rect(-89.24,-84.35,first,last)
        area("South \(number) Organizer’s Office","南\(number) 主催者事務室",0,plan,.south,label:false)
        overlay(plan,.southOfficeTile,y:y-0.012,t:0.012)
        func part(_ x:Float,_ z:Float,_ w:Float,_ depth:Float,_ base:Float,_ height:Float,_ mat:Mat,_ solid:Bool = false) {
            box(x-w/2,x+w/2,y+base,y+base+height,first+z-depth/2,first+z+depth/2,mat,solid:solid)
        }
        // Inset wall linings, jambs and a leaf swung out into the hall.
        part(-86.8,length/2,4.94,length,2.7,0.12,.southCove)
        part(-89.16,length/2,0.16,length,0,2.7,.officeWall,true)
        part(-86.75,length-0.015,4.87,0.03,0,2.7,.officeWall,true)
        part(-86.79,0.015,4.9,0.03,0,2.7,.officeWall,true)
        part(-84.38,(length+1.4)/2,0.055,length-1.4,0,2.7,.officeWall)
        part(-84.17,0.7,0.46,1.4,2.14,2.18,.wallPanel,true)
        for z:Float in [0.045,1.355] {
            part(-84.17,z,0.5,0.09,0,2.14,.steel,true)
        }
        part(-84.17,0.7,0.5,1.4,2.1,0.05,.steel)
        part(-84.17,0.7,0.5,1.25,-0.012,0.018,.steel)
        part(-83.4,1.33,1.08,0.065,0,2.08,.wallPanel,true)
        part(-82.99,1.33,0.035,0.19,0.97,0.04,.rail)
        sign("南\(number) 主催者事務室  Organizer’s Office",-83.91,y+2.34,first+0.7,yaw:east,width:2.42,height:0.31)
        part(-88.46,0.046,1.02,0.06,0,2.14,.steel)
        part(-88.46,0.085,0.92,0.032,0,2.08,.wallPanel)
        part(-88.11,0.14,0.15,0.09,0.96,0.04,.rail)
        sign("South office clock",-86.76,y+2.39,first+0.055,yaw:south,width:0.31,height:0.31)
        for x:Float in [-88.17,-85.38] {
            for j in 0..<3 {
                let span = (length-0.64)/3
                part(x,0.32+span*(Float(j)+0.5),0.105,span-0.036,2.667,0.032,.light)
            }
        }
        for z:Float in [1.55,6.41] {
            part(-86.7,z,0.73,1.44,2.67,0.03,.canopy)
            for dx:Float in [-0.32,0.32] { part(-86.7+dx,z,0.053,1.36,2.654,0.015,.dark) }
            part(-88.67,z,0.24,0.24,2.67,0.03,.louvre)
        }
        for j in 0..<6 {
            let x = -87.55+Float(j)*0.34
            part(x,0.31,0.332,0.51,0,1.83,.southCabinet,true)
            part(x-0.166,0.567,0.008,0.01,0.06,1.77,.steel)
            part(x,0.568,0.328,0.011,0.045,0.03,.steel)
            part(x-0.094,0.57,0.08,0.015,1.56,0.033,.canopy)
            part(x+0.104,0.58,0.026,0.038,1.02,0.12,.rail)
            for k in 0..<3 { part(x,0.569,0.135,0.007,1.62+Float(k)*0.033,0.009,.steel) }
        }
        part(-89.067,length/2,0.027,length,0,0.086,.dark)
        part(-84.42,(length+1.4)/2,0.028,length-1.4,0,0.086,.dark)
        part(-86.74,length-0.046,4.65,0.026,0,0.086,.dark)
        // Board, pen tray and magnetic eraser.
        part(-84.435,3.68,0.066,4.16,0.88,1.17,.steel)
        part(-84.477,3.68,0.024,4.09,0.92,1.09,.canopy)
        part(-84.51,3.68,0.125,4.16,0.875,0.045,.rail)
        part(-84.53,1.84,0.064,0.14,0.925,0.05,.auditoriumBlue)
        func chair(_ x:Float,_ z:Float,_ back:Float) {
            part(x,z,0.424,0.422,0.405,0.064,.auditoriumBlue,true)
            part(x,z+back*0.216,0.425,0.042,0.54,0.254,.auditoriumBlue)
            for dx:Float in [-0.185,0.185] {
                part(x+dx,z+back*0.19,0.023,0.023,0.02,0.62,.rail)
                part(x+dx,z-back*0.19,0.023,0.023,0.02,0.39,.rail)
                part(x+dx,z,0.026,0.444,0.018,0.023,.rail)
                for end:Float in [-0.19,0.19] { part(x+dx,z+end,0.047,0.06,0,0.036,.dark) }
            }
        }
        for z:Float in [2.61,5.39] {
            part(-85.58,z,1.78,0.74,0.69,0.048,.canopy,true)
            for dir:Float in [-1,1] {
                let x = -85.58+dir*0.78
                part(x,z,0.058,0.065,0.048,0.65,.rail,true)
                part(x,z,0.066,0.68,0.024,0.05,.rail)
                for dx:Float in [-0.39,0.39] { chair(-85.58+dx,z+dir*0.59,dir) }
            }
        }
        // Two-seat counter, partition and telephones.
        part(-88.27,1.52,1.58,0.65,0.69,0.045,.canopy,true)
        part(-88.27,1.22,1.58,0.056,0,0.97,.officeWall,true)
        part(-88.27,1.29,1.58,0.235,0.97,0.042,.canopy)
        for dx:Float in [-0.375,0.375] {
            part(-88.27+dx*2,1.52,0.055,0.65,0,0.69,.officeWall,true)
            part(-88.27+dx,1.55,0.17,0.18,0.735,0.055,.wallPanel)
            part(-88.324+dx,1.55,0.05,0.201,0.79,0.035,.steel)
            chair(-88.27+dx,2.06,1)
        }
        for z:Float in [3.48,4.86] {
            for dx:Float in [-0.225,0.225] {
                for dz:Float in [-0.64,0.64] { part(-88.84+dx,z+dz,0.032,0.032,0,1.84,.steel) }
            }
            for h:Float in [0.09,0.52,0.95,1.38,1.81] { part(-88.84,z,0.49,1.34,h,0.043,.wallPanel,true) }
        }
        // Sink and folded blue screens beside the equipment cabinets.
        part(-88.79,6.89,0.6,1.43,0,0.84,.southCabinet,true)
        part(-88.79,6.89,0.64,1.45,0.84,0.055,.rail)
        part(-88.77,6.99,0.41,0.62,0.895,0.012,.dark)
        part(-88.99,6.98,0.036,0.036,0.9,0.27,.rail)
        part(-88.9,6.98,0.22,0.036,1.15,0.04,.rail)
        part(-88.91,6.89,0.38,1.43,1.51,0.89,.southCabinet)
        for h:Float in [0.08,1.52] {
            let face:Float = h<1 ? -88.48 : -88.71
            part(face,6.89,0.015,0.009,h,0.75,.steel)
            for dz:Float in [-0.075,0.075] {
                part(face+0.018,6.89+dz,0.036,0.022,h+(h<1 ? 0.48 : 0.13),0.13,.rail)
            }
        }
        for x:Float in [-87.85,-87.66] {
            part(x,length-0.51,0.052,0.89,0.116,1.62,.auditoriumBlue,true)
            part(x,length-0.51,0.24,0.87,0.055,0.06,.rail)
        }
        for j in 0..<4 {
            let x = -87.14+Float(j)*0.637
            part(x,length-0.34,0.626,0.59,0,2.67,.southCabinet,true)
            part(x,length-0.647,0.4,0.026,2.24,0.175,.louvre)
            part(x-0.314,length-0.638,0.01,0.013,0,2.67,.steel)
            for h:Float in [0.07,0.66,2.13] {
                part(x,length-0.639,0.622,0.015,h,0.011,.steel)
            }
            part(x-0.24,length-0.661,0.022,0.046,1.3,0.155,.rail)
            if j==1 {
                part(x,length-0.65,0.47,0.035,0.27,0.26,.steel)
                for k in 0..<6 {
                    part(x-0.17+Float(k)*0.068,length-0.68,0.032,0.029,0.35,0.094,.dark)
                }
            }
            if j>=2 {
                for h:Float in [0.87,1.46] {
                    part(x,length-0.655,0.49,0.047,h,0.46,.dark)
                    part(x,length-0.689,0.39,0.025,h+0.07,0.28,.darkGlass)
                }
            }
        }
        for z:Float in [1.9,3.2,4.65,6.2] { part(-87.42,z,0.14,0.14,0,0.006,.steel) }
    }

    // South 3 and South 4 organizer-office panoramas show the same fit-out.
    // Local z starts at the storage end opposite the entrance.
    private func southOrganizerOffice(_ n:String, first:Float, last:Float) {
        let y = World.upper+0.11
        func item(_ x:Float,_ z:Float,_ w:Float,_ d:Float,_ bottom:Float,_ h:Float,_ m:Mat,_ solid:Bool=false) {
            box(x-w/2,x+w/2,y+bottom,y+bottom+h,first+z-d/2,first+z+d/2,m,solid:solid)
        }
        area("South "+n+" Organizer’s Office","南"+n+" 主催者事務室",2,
             rect(-90.08,-85,first,last),.south,label:false)
        overlay(rect(-90,-85.1,first,last),.southStone,y:y-0.02,t:0.02)
        item(-87.56,4.23,4.92,8.46,2.67,0.17,.ceiling)
        item(-87.55,0,4.9,0.08,0,2.7,.wallPanel,true)
        for x:Float in [-89.2,-87.55,-85.9] {
            for z:Float in [1.45,4.23,7] { item(x,z,0.105,2.74,2.642,0.03,.light) }
        }
        for z:Float in [2.18,6.25] {
            item(-87.55,z,0.84,0.86,2.63,0.04,.canopy)
            for dx:Float in [-0.34,0.34] { item(-87.55+dx,z,0.055,0.74,2.62,0.012,.dark) }
        }
        // Whiteboard and tray along the long wall.
        item(-85.18,4.78,0.08,5.3,0.83,1.17,.steel)
        item(-85.23,4.78,0.035,5.24,0.86,1.11,.canopy)
        item(-85.26,4.78,0.14,5.3,0.83,0.035,.rail)
        for z:Float in [3.48,6.93] { item(-85.29,z,0.055,0.13,0.87,0.04,.auditoriumBlue) }
        func chair(_ x:Float,_ z:Float,_ dir:Float) {
            item(x,z,0.43,0.43,0.38,0.07,.auditoriumBlue,true)
            item(x,z+dir*0.21,0.43,0.045,0.53,0.27,.auditoriumBlue)
            for s:Float in [-0.19,0.19] {
                item(x+s,z+dir*0.19,0.022,0.024,0,0.63,.rail)
                item(x+s,z-dir*0.19,0.022,0.024,0,0.4,.rail)
                item(x+s,z,0.026,0.45,0,0.03,.rail)
            }
        }
        for z:Float in [2.64,5.46] {
            item(-86.84,z,1.8,0.77,0.68,0.06,.canopy,true)
            for side:Float in [-1,1] {
                item(-86.84+side*0.81,z,0.08,0.69,0,0.68,.canopy,true)
                for dx:Float in [-0.41,0.41] { chair(-86.84+dx,z+side*0.58,side) }
            }
        }
        // Storage shelves, sink, folded screen and equipment cabinet.
        for z:Float in [2.1,3.46] {
            for dz:Float in [-0.65,0.65] {
                for x:Float in [-89.91,-89.48] { item(x,z+dz,0.04,0.04,0,1.84,.steel) }
            }
            for h:Float in [0.1,0.51,0.93,1.35,1.8] { item(-89.7,z,0.5,1.35,h,0.05,.wallPanel,true) }
        }
        item(-89.6,0.68,0.68,1.23,0,0.86,.wallPanel,true)
        item(-89.6,0.68,0.69,1.24,0.86,0.05,.rail)
        item(-89.57,0.68,0.39,0.55,0.91,0.01,.dark)
        item(-89.65,0.62,0.59,1.12,1.53,0.79,.wallPanel)
        item(-88.47,0.27,1.01,0.26,0.06,1.57,.auditoriumBlue,true)
        item(-85.55,1.01,0.8,1.86,0,2.66,.wallPanel,true)
        for z:Float in [0.46,1.05,1.65] { item(-85.96,z,0.026,0.41,2.17,0.24,.louvre) }
        // Low work counter with raised writing shelf facing the door.
        item(-89.14,6.97,1.51,0.63,0.67,0.05,.canopy,true)
        item(-89.14,7.26,1.51,0.06,0,1,.wallPanel,true)
        item(-89.14,7.24,1.51,0.23,1,0.05,.canopy)
        for dx:Float in [-0.7,0.7] {
            item(-89.14+dx,6.97,0.055,0.63,0,0.7,.wallPanel,true)
            chair(-89.14+dx*0.52,6.46,-1)
        }
        for i in 0..<5 {
            let x = -86.99+Float(i)*0.32
            item(x,8.16,0.312,0.51,0,1.51,.wallPanel,true)
            item(x+0.09,7.89,0.028,0.033,0.92,0.11,.rail)
        }
    }

    // The paired South 4 meeting rooms open onto the recessed end aisle.
    // Clear areas follow E_S4_d. The outer rooms wrap around a rear pier.
    // End galleries on E_S_all, 2F. X decreases from right to left in
    // world space when viewed from the corridor facing the room doors.
    private struct SouthEndRoom {
        let hall:Int, number:Int
        let x:Float, width:Float, depth:Float
        var front:Float { hall == 1 ? 249 : 394 }
        var back:Float { front+depth }
        var offset:Float { width/2-0.86 }
        var title:String { "South \(hall) Meeting Room \(number)" }
    }

    private var southEndRooms:[SouthEndRoom] {
        var rooms = [SouthEndRoom(hall:1,number:3,x:-34.24,width:14,depth:6),
                     SouthEndRoom(hall:1,number:4,x:-20,width:14,depth:6)]
        for (i,x) in [Float(-65.6),-57.4,-41.6,-33.4].enumerated() {
            rooms.append(SouthEndRoom(hall:2,number:i+3,x:x,width:8,depth:2.875))
        }
        return rooms
    }

    // Combined configuration on the venue's South A+B photograph. The
    // movable partition is parked, with its track above the 220/170 split.
    private var southSuiteDoors:[Float] { [-42.64,-33.62,-28.72,-20.98] }
    private func southConferenceSuite() {
        let d = World.deck, ceiling = d+4.05
        let left:Float = -45.67, right:Float = -19.67, split:Float = left+220/15
        let rear:Float = 230.93, front:Float = 245.93
        let footprint = rect(left,right,rear,front)
        floor(footprint,y:d,.slab,rail:false)
        overlay(footprint,.suiteBlue,y:d,t:0.047)
        box(left,right,ceiling+0.43,World.upper-0.8,rear,front,.southCove)
        for (a,b,letter) in [(left,split,"B"),(split,right,"A")] {
            area("South Conference Room "+letter,"南会議室"+letter,1,rect(a,b,rear,front),.south)
        }
        for x in [left,right] {
            let side:Float = x==left ? 1 : -1
            let inner = x+side*0.022
            wallZ(x:inner,rear,front,d,ceiling,.suitePlaster,t:0.044)
            wallZ(x:x+side*0.057,rear,front,d,d+0.14,.dark,t:0.026)
            // Closed side doors to the support spaces, with paired leaves in B.
            for z in [rear+2.77,front-2.88] {
                let count = x==left ? 2 : 1
                for i in 0..<count {
                    let c = z+Float(i)*0.92-Float(count-1)*0.46
                    wallZ(x:x+side*0.076,c-0.46,c+0.46,d+0.05,d+2.31,.steel,t:0.025)
                    wallZ(x:x+side*0.096,c-0.446,c+0.446,d+0.061,d+2.292,.suitePlaster,t:0.024)
                    let latch = c+(i==0 ? 0.33 : -0.33)
                    wallZ(x:x+side*0.14,latch-0.08,latch+0.08,d+1,d+1.043,.rail,t:0.088)
                }
            }
        }
        wallX(z:rear+0.022,left,right,d,ceiling,.suitePlaster,t:0.044)
        wallX(z:rear+0.057,left,right,d,d+0.14,.dark,t:0.026)
        for z in [rear+0.068,front-0.023] {
            box(split-0.06,split+0.06,d,ceiling,z-0.042,z+0.042,.steel)
        }
        box(split-0.04,split+0.04,ceiling-0.018,ceiling,rear,front,.dark,solid:false)
        let gaps = southSuiteDoors.map { Door($0,1.72,2.34) }
        wallX(z:front-0.018,left,right,d,ceiling,.suitePlaster,doors:gaps,t:0.036)
        wallX(z:front-0.046,left,right,d,d+0.14,.dark,doors:gaps,t:0.025)
        box(left,right,d+2.86,ceiling,front+0.048,246,.suitePlaster,solid:false)
        for (i,x) in southSuiteDoors.enumerated() {
            let letter = i<2 ? "B" : "A"
            box(x-1.23,x+1.23,d+2.365,d+2.868,246.062,246.88,.wallPanel,solid:false)
            box(x-0.48,x+0.48,d+2.351,d+2.365,246.45,246.53,.light,solid:false)
            sign("南会議室"+letter+"  Conference Room "+letter,x,d+2.56,246.895,yaw:south,width:2.34,height:0.31)
            box(x-0.92,x+0.92,d+2.31,d+2.364,245.88,246.095,.steel,solid:false)
            box(x-0.86,x+0.86,d+0.04,d+0.055,245.89,246.1,.steel,solid:false)
            for side:Float in [-1,1] {
                let jamb = x+side*0.86, leaf = x+side*1.292
                box(jamb-0.037,jamb+0.037,d,d+2.35,245.88,246.09,.steel)
                // Hold both leaves flat to keep the opposing doors clear.
                box(leaf-0.398,leaf+0.398,d+0.062,d+2.31,246.103,246.167,.suitePlaster)
                let latch = leaf+side*0.259
                box(latch-0.08,latch+0.08,d+0.98,d+1.035,246.16,246.236,.rail,solid:false)
            }
        }
        for x:Float in [-42,-36,-26,-21] {
            for k in 0..<3 {
                let cx = x+Float(k)*0.2
                box(cx-0.064,cx+0.064,d+0.26,d+0.388,rear+0.04,rear+0.057,.canopy,solid:false)
                box(cx-0.04,cx+0.04,d+0.28,d+0.366,rear+0.057,rear+0.065,.dark,solid:false)
            }
        }
        for (a,b) in [(left,split),(split,right)] {
            let w = (b-a)/2
            for col in 0..<2 {
                let x = a+w*(Float(col)+0.5)
                for z:Float in [234.68,242.18] {
                    southSuiteCove(x,z,w,ceiling)
                    box(x-0.09,x+0.09,d+0.047,d+0.052,z-0.07,z+0.07,.steel,solid:false)
                }
            }
        }
    }

    private func southSuiteCove(_ x:Float,_ z:Float,_ width:Float,_ y:Float) {
        // Nested rounded apertures with two separate returns and strip lights.
        func outline(_ inset:Float,_ radius:Float) -> [P2] {
            var points:[P2] = []
            for corner in 0..<4 {
                let sx:Float = corner==0 || corner==3 ? 1 : -1
                let sz:Float = corner<2 ? 1 : -1
                let cx = x+sx*(width/2-inset-radius), cz = z+sz*(3.75-inset-radius)
                for i in 0...10 {
                    let angle = Float(corner*10+i)*Float.pi/20
                    points.append(P2(cx+radius*cos(angle),cz+radius*sin(angle)))
                }
            }
            return points
        }
        func ring(_ outer:[P2],_ inner:[P2],_ base:Float,_ height:Float,_ mat:Mat) {
            for i in outer.indices {
                let j = (i+1)%outer.count
                let edge = outer[i] == outer[j] ? [outer[i]] : [outer[i],outer[j]]
                prism(edge+[inner[j],inner[i]],y+base,y+base+height,mat,solid:false)
            }
        }
        let opening = outline(0.64,0.76), ledge = outline(0.72,0.68)
        let upper = outline(0.88,0.59)
        ring(outline(0,0),opening,0,0.18,.suiteSoffit)
        ring(opening,ledge,0.136,0.063,.southGlow)
        ring(ledge,upper,0.18,0.19,.southCove)
        ring(upper,outline(0.96,0.51),0.344,0.085,.southGlow)
        prism(outline(0.96,0.51),y+0.39,y+0.44,.suiteVault,solid:false)
        func spot(_ cx:Float,_ cz:Float,_ base:Float,_ radius:Float=0.064,_ mat:Mat = .light) {
            let rim:[P2] = (0..<12).map { i in
                let angle = Float(i)*Float.pi/6
                return P2(cx+radius*cos(angle),cz+radius*sin(angle))
            }
            prism(rim,base-0.013,base+0.003,mat,solid:false)
        }
        for dx:Float in [-1,0,1] {
            for dz:Float in [-1.75,0,1.75] { spot(x+dx*(width/2-1.65),z+dz,y+0.389) }
        }
        for side:Float in [-1,1] {
            spot(x+side*(width/2-1.29),z+side*0.92,y+0.389,0.124,.canopy)
            spot(x+side*(width/2-1.29),z+side*0.92,y+0.374,0.103,.southSlot)
            let line = z+side*3.44
            box(x-width*0.27,x+width*0.27,y-0.012,y+0.006,line-0.037,line+0.037,.southSlot,solid:false)
            for dx:Float in [-1,1] { spot(x+dx*width*0.36,line,y) }
        }
    }

    // South 2F plan E_S_all. Measure along the bank from the women's
    // entrance towards the escalator end, then into the room from the aisle.
    private func southConferenceWashrooms() {
        let d = World.deck
        func x(_ a:Float) -> Float { -48-a }
        func part(_ a:Float,_ b:Float,_ z:Float,_ end:Float,_ h:Float,_ top:Float,_ mat:Mat,_ solid:Bool=false) {
            box(x(b),x(a),d+h,d+top,249+min(z,end),249+max(z,end),mat,solid:solid)
        }
        func oval(_ a:Float,_ z:Float,_ w:Float,_ depth:Float,_ h:Float,_ top:Float,_ mat:Mat) {
            var rim:[P2] = []
            for i in 0..<16 {
                let angle = Float(i)*Float.pi/8
                rim.append(P2(x(a)+w*cos(angle),249+z+depth*sin(angle)))
            }
            prism(rim,d+h,d+top,mat,solid:false)
        }
        let entries = [Door(x(0.78),1.36,2.36),Door(x(26.42),1.36,2.36)]
        wallX(z:248.92,x(27.2),x(0),d,d+2.89,.wallPanel,doors:entries,t:0.16)
        part(0,27.2,5.66,6,0,2.89,.officeWall,true)
        part(0,27.2,-0.16,6,2.89,World.upper-0.8-d,.southCove,true)
        for a:Float in [0.04,12.2,27.16] {
            part(a-0.04,a+0.04,0,5.66,0,2.89,.officeWall,true)
        }
        for men in [false,true] {
            let start:Float = men ? 12.2 : 0, end:Float = men ? 27.2 : 12.2
            let room = rect(x(end),x(start),249,254.66)
            overlay(room,.southOfficeTile,y:d+0.041,t:0.019)
            area(men ? "South 2F Men's Restroom" : "South 2F Women's Restroom",
                 men ? "南展示棟 男子トイレ" : "南展示棟 女子トイレ",1,room,.south,label:false)
            let door:Float = men ? 26.42 : 0.78
            let accent:Mat = men ? .stationBlue : .red
            part(door-0.79,door+0.79,-0.194,-0.16,2.38,2.81,accent)
            sign(men ? "男子  Men" : "女子  Women",x(door),d+2.59,248.79,yaw:north,width:1.42,height:0.32)
            for a in [door-0.68,door+0.68] {
                part(a-0.035,a+0.035,-0.178,0.012,0,2.38,.steel)
            }
            for a in stride(from:start+1.25,to:end,by:2.48) {
                for z:Float in [0.98,3.02,4.87] {
                    part(a-0.69,a+0.69,z-0.068,z+0.068,2.856,2.89,.light)
                }
                part(a-0.2,a+0.2,1.87,2.14,2.867,2.89,.southSlot)
            }
        }
        // Counter lip, inset porcelain, drain, sensor tap, mirror and lamp.
        func vanity(_ a:Float,_ count:Int,_ pitch:Float) {
            let b = a+Float(count)*pitch
            part(a,b,0.03,0.57,0.16,0.814,.southCabinet,true)
            part(a-0.02,b+0.02,0,0.615,0.814,0.876,.canopy)
            part(a,b,0.006,0.067,0.876,2.19,.steel)
            part(a+0.03,b-0.03,0.067,0.078,1.03,2.16,.darkGlass)
            part(a,b,0.07,0.18,2.16,2.211,.light)
            for i in 0..<count {
                let c = a+(Float(i)+0.5)*pitch
                oval(c,0.36,0.261,0.199,0.876,0.913,.ivory)
                oval(c,0.36,0.224,0.16,0.913,0.918,.wallPanel)
                oval(c,0.36,0.032,0.032,0.918,0.924,.steel)
                part(c-0.024,c+0.024,0.12,0.18,0.87,1.055,.rail)
                part(c-0.024,c+0.024,0.12,0.276,1.02,1.063,.rail)
                if i>0 { part(c-pitch/2-0.01,c-pitch/2+0.01,0.078,0.091,1.03,2.16,.steel) }
            }
        }
        vanity(1.74,5,0.57)
        vanity(19.23,7,0.713)
        // Wide corner compartments. Keep their doors slid aside.
        func toilet(_ a:Float,_ z:Float,_ dir:Float) {
            part(a-0.195,a+0.195,z,z+dir*0.42,0.06,0.42,.ivory,true)
            oval(a,z+dir*0.35,0.199,0.286,0.39,0.483,.ivory)
            oval(a,z+dir*0.35,0.13,0.194,0.483,0.488,.wallPanel)
            part(a-0.181,a+0.181,z,z+dir*0.15,0.42,0.81,.canopy)
        }
        for (a,b) in [(Float(0.08),Float(2.43)),(24.86,27.12)] {
            let c = (a+b)/2
            let side = a<1 ? b : a
            part(side-0.046,side+0.046,2.94,5.66,0,2.89,.officeWall,true)
            part(a,c-0.58,2.94,3.04,0,2.89,.wallPanel,true)
            part(c+0.58,b,2.94,3.04,0,2.89,.wallPanel,true)
            part(a,b,2.94,3.04,2.27,2.89,.wallPanel)
            sign("多目的  Accessible",x(c),d+2.55,251.926,yaw:north,width:1.68,height:0.29)
            let pan = c+(a<1 ? 0.36 : -0.36)
            toilet(pan,5.55,-1)
            for rail in [pan-0.39,pan+0.39] {
                part(rail-0.02,rail+0.02,4.83,5.66,0.782,0.826,.steel)
            }
            part(side-0.05,side+0.05,3.45,4.01,0.82,1.02,.steel)
        }
        func bank(_ a:Float,_ b:Float,_ count:Int,_ back:Float,_ front:Float) {
            let width = (b-a)/Float(count), dir:Float = front>back ? 1 : -1
            for i in 0...count {
                let edge = a+Float(i)*width
                part(edge-0.026,edge+0.026,back,front,0.139,2.2,.partition,true)
                if i==count { break }
                let c = edge+width/2
                part(edge+0.034,edge+width-0.034,front-0.02,front+0.02,0.172,2.12,.officeWall,true)
                part(edge+0.11,edge+0.17,front-0.053,front+0.053,1.02,1.12,.steel)
                part(c-0.19,c+0.19,back,back+dir*0.62,0.06,0.46,.ivory)
            }
            part(a,b,front-0.046,front+0.046,2.15,2.224,.steel)
        }
        bank(4.79,12.16,8,5.66,3.81)
        bank(5.03,9.61,5,0,1.95)
        bank(9.61,12.16,1,0,1.95)
        bank(12.24,15.86,4,5.66,3.81)
        bank(12.24,14,1,0,2.1)
        bank(14,15.86,2,0,2.1)
        // Women's dressing counter and the return beside the basins.
        for a:Float in [2.59,4.49] {
            part(a-0.121,a+0.121,3.51,5.65,0.08,0.82,.southCabinet,true)
            part(a-0.18,a+0.18,3.51,5.65,0.82,0.88,.canopy)
            part(a-0.03,a+0.03,3.51,5.65,0.9,2.08,.darkGlass)
        }
        part(4.62,4.78,0,2.01,0,2.24,.officeWall,true)
        part(1.49,1.61,0,1.57,0,2.24,.officeWall,true)
        part(24.15,24.32,0,1.58,0,2.24,.officeWall,true)
        // Three urinal runs including the free-standing central bank.
        func run(_ first:Float,_ count:Int,_ z:Float,_ dir:Float) {
            for i in 0..<count {
                let a = first+Float(i)*0.705
                part(a-0.19,a+0.19,z,z+dir*0.169,0.19,1.117,.ivory,true)
                oval(a,z+dir*0.164,0.19,0.191,0.205,0.504,.ivory)
                oval(a,z+dir*0.181,0.147,0.127,0.504,0.512,.wallPanel)
                part(a-0.037,a+0.037,z+dir*0.17,z+dir*0.18,0.976,1.043,.steel)
                if i>0 { part(a-0.367,a-0.338,z,z+dir*0.42,0.35,1.43,.partition) }
            }
        }
        part(16.89,23.53,2.72,2.93,0,1.91,.officeWall,true)
        part(16.86,23.56,2.69,2.96,1.91,1.96,.steel)
        run(16.29,12,5.64,-1)
        run(17.35,9,2.93,1)
        run(17.35,3,0.06,1)
    }

    private func southEndGalleries() {
        let d = World.deck, top = World.upper-0.8
        // South 1 connects to the diagonal escalator landing. South 2
        // connects through the passage between the stair and hall opening.
        let bands:[(Int,Float,Float,Float,Float,Float)] = [(1,-76,-11,246,255,249),(2,-83,-20,391,397,394)]
        for (hall,left,right,start,end,front) in bands {
            let plan = rect(left,right,start,end)
            floor(plan,y:d,.slab,rail:false)
            overlay(plan,.lobbyFloor,y:d,t:0.04)
            box(left,right,d+2.87,top,start,end,.southCove)
            box(left,left+0.14,d,d+2.87,start,end,.wallPanel)
            box(right-0.14,right,d,d+2.87,start,end,.wallPanel)
            let entry:Float = hall==1 ? -70 : -82
            var openings = [Door(entry,1.84,2.45)]
            if hall==1 { openings += southSuiteDoors.map { Door($0,1.72,2.34) } }
            wallX(z:start,left,right,d,d+2.88,.wallPanel,doors:openings,t:0.14)
            area("South \(hall) Meeting Corridor","南\(hall) 商談室前",1,rect(left,right,start,front),.south,label:false)
            var edge = left
            if hall==1 {
                box(left,-75.2,d,d+2.87,front-0.16,end,.wallPanel)
                southConferenceWashrooms()
                edge = -48
            }
            for room in southEndRooms where room.hall == hall {
                let a = room.x-room.width/2, b = room.x+room.width/2
                box(edge,a,d,d+2.87,front-0.16,end,.wallPanel)
                southEndInterior(room)
                edge = b
            }
            box(edge,right,d,d+2.87,front-0.16,end,.wallPanel)
            for x in stride(from:left+1.35,to:right-0.9,by:3) {
                box(x-0.87,x+0.87,d+2.84,d+2.87,start+1.34,start+1.49,.light,solid:false)
                if hall==1 && southSuiteDoors.contains(where:{ abs($0-x)<1 }) { continue }
                box(x-0.04,x+0.04,d+0.06,d+2.85,start+0.071,start+0.087,.steel,solid:false)
            }
            let last = hall==1 ? 4 : 6
            sign("商談室  Meeting Rooms 3–\(last)",entry,d+2.643,start-0.09,yaw:north,width:2.62,height:0.31)
        }
        let link = rect(-72,-68,243,246)
        floor(link,y:d,.slab,rail:false)
        overlay(link,.lobbyFloor,y:d,t:0.04)
        for x:Float in [-72,-68] { wallZ(x:x,243,246,d,d+3.2,.wallPanel,t:0.16) }
        box(-72,-68,d+3.2,top,243,246,.southCove)
        box(-71,-69,d+3.17,d+3.2,244.3,244.44,.light,solid:false)
        sign("南1 商談室 3・4  ↑",-70,d+2.71,242.82,yaw:north,width:2.15)
        sign("南2 商談室 3–6  ↑",-82,d+2.59,387.68,yaw:north,width:2.06)
    }

    private func southEndInterior(_ r:SouthEndRoom) {
        let d = World.deck, x = r.x, f = r.front, b = r.back
        let l = x-r.width/2, h = x+r.width/2, mid = (f+b)/2
        let large = r.hall==1
        let jp = "南\(r.hall) 商談室（\(r.number)）"
        let doors = [x-r.offset,x+r.offset]
        wallX(z:f-0.08,l,h,d,d+2.88,.southLining,doors:doors.map { Door($0,1.26,2.2) },t:0.16)
        box(l,h,d,d+2.87,b,b+0.12,.southLining)
        box(l,h,d+0.06,d+0.15,b-0.022,b,.dark,solid:false)
        box(l,h,d+2.78,d+2.87,f,b,.southCove,solid:false)
        for side:Float in [-1,1] {
            let a = x+side*(r.width/2-0.017)
            box(a-0.017,a+0.017,d,d+2.81,f,b,.southLining)
            let base = a-side*0.027
            box(base-0.012,base+0.012,d+0.06,d+0.15,f,b,.dark,solid:false)
            let door = x+side*r.offset
            for jamb in [door-0.63,door+0.63] {
                box(jamb-0.036,jamb+0.036,d,d+2.22,f-0.2,f+0.05,.steel)
            }
            box(door-0.672,door+0.672,d+2.17,d+2.23,f-0.2,f+0.05,.steel,solid:false)
            let leaf = door+side*0.558
            box(leaf-0.034,leaf+0.034,d+0.08,d+2.16,f-1.29,f-0.16,.officeWall)
            box(leaf-0.134,leaf+0.134,d+0.98,d+1.04,f-1.16,f-1.11,.rail,solid:false)
            box(door-0.6,door+0.6,d+0.037,d+0.07,f-0.18,f+0.04,.steel,solid:false)
            sign(jp+"  Meeting Room \(r.number)",door,d+2.43,f-0.21,yaw:north,width:1.94,height:0.29)
            let vent = x+side*r.width*0.266
            box(vent-0.65,vent+0.65,d+2.746,d+2.78,mid-0.37,mid+0.37,.canopy,solid:false)
            for z in [mid-0.32,mid+0.32] {
                box(vent-0.62,vent+0.62,d+2.74,d+2.75,z-0.022,z+0.022,.dark,solid:false)
            }
            // Recesses in the large rooms have half-height sills and soffits.
            if large {
                let c = x+side*3.91
                let depth:Float = r.number==3 ? 2.07 : 0.69
                box(c-1.45,c+1.45,d,d+0.96,f,f+depth,.southLining)
                box(c-1.47,c+1.47,d+0.96,d+1.01,f,f+depth+0.025,.canopy,solid:false)
                box(c-1.45,c+1.45,d+2.11,d+2.79,f,f+depth,.southLining,solid:false)
                for end in [c-1.45,c+1.45] {
                    box(end-0.04,end+0.04,d,d+2.78,f,f+depth,.southLining)
                }
            }
        }
        let plan = rect(l,h,f,b)
        area(r.title,jp,1,plan,.south,label:false)
        overlay(plan,.taupeCarpet,y:d+0.041,t:0.025)
        sign("South office clock",x,d+2.36,b-0.024,yaw:north,width:0.28,height:0.28)
        for i in 0..<(large ? 5 : 3) {
            let cx = x+Float(i-(large ? 2 : 1))*2.53
            for z in [mid-r.depth*0.29,mid+r.depth*0.29] {
                box(cx-0.926,cx+0.926,d+2.75,d+2.78,z-0.052,z+0.052,.light,solid:false)
            }
        }
        for j:Float in [-0.17,0.17] {
            box(x+j-0.152,x+j+0.152,d+0.067,d+0.51,f,f+0.29,.southCabinet)
            box(x+j-0.105,x+j+0.105,d+0.51,d+0.517,f+0.07,f+0.22,.dark,solid:false)
        }
        box(l+1.8,l+1.96,d+1.12,d+1.39,f,f+0.055,.canopy,solid:false)
        box(l+1.83,l+1.93,d+1.21,d+1.33,f+0.05,f+0.07,.steel,solid:false)
    }

    // South 3's end wall is split by the loading passage. Register the
    // five narrow bays against the traced s4 jambs. The two wider bays
    // replace the solid return alongside the upper escalator landing.
    private func southThreeRooms(_ top:Float) {
        let u = World.upper
        floor(rect(-79.5,-62,243,251.5),y:u,.slab,rail:false)
        box(-79.5,-62,u+4.4,top,243,251.5,.slatWood)
        box(-79.5,-62,u,u+4.4,243,246.33,.slatWood)
        box(-64.59,-62,u,u+4.4,246.33,251.5,.slatWood)
        // The bays straddling the columns have half-pier recesses.
        let bays:[(Float,Float,Float,[Float],Bool,Bool)] = [
            (-79.34,-70.64,39,[-78.35,-71.87],false,true),
            (-70.46,-64.76,25,[-69.32,-65.82],true,true),
            (-43.66,-39.34,27,[-41.45],false,false),
            (-39.16,-34.69,27,[-36.52],false,true),
            (-34.51,-28.78,35,[-31.63],true,true),
            (-28.60,-24.13,27,[-26.12],true,false),
            (-23.95,-19.48,27,[-21.12],false,false)
        ]
        for (i,bay) in bays.enumerated() {
            let (l,r,size,doors,lp,rp) = bay
            let f:Float = i<2 ? 251.34 : 250.56
            let pier:Float = 0.41, span:Float = 1.02
            let depth = (size+span*((lp ? pier : 0)+(rp ? pier : 0)))/(r-l)
            let b = f-depth, c = (l+r)/2, m = (b+f)/2
            let a = m-span/2, h = m+span/2
            var outline = [P2(l,b),P2(r,b)]
            if rp { outline += [P2(r,a),P2(r-pier,a),P2(r-pier,h),P2(r,h)] }
            outline += [P2(r,f),P2(l,f)]
            if lp { outline += [P2(l,h),P2(l+pier,h),P2(l+pier,a),P2(l,a)] }
            let number = String(i+1), label = "南3 商談室（"+number+"）"
            area("South 3 Meeting Room "+number,label,2,outline,.south,label:false)
            overlay(outline,.taupeCarpet,y:u+0.061,t:0.022)
            box(l,r,u,u+2.91,b-0.14,b,.southLining)
            box(l,r,u+0.08,u+0.16,b,b+0.019,.dark,solid:false)
            box(l,r,u+2.84,u+2.91,b,f,.southCove,solid:false)
            for side:Float in [-1,1] {
                let edge = side<0 ? l : r
                let outside = edge+side*0.089
                box(min(edge,outside),max(edge,outside),u,u+4.4,b-0.14,f+0.16,.southLining)
                let base = edge-side*0.016
                box(min(edge,base),max(edge,base),u+0.08,u+0.16,b,f,.dark,solid:false)
                if side<0 ? lp : rp {
                    let p = edge-side*pier
                    box(min(edge,p),max(edge,p),u,u+2.85,a,h,.southLining)
                    box(min(edge,p),max(edge,p),u+0.08,u+0.16,a-0.01,h+0.01,.dark,solid:false)
                }
                let vent = c+side*(r-l)*0.33
                box(vent-0.31,vent+0.31,u+2.82,u+2.84,b+0.34,b+0.89,.canopy,solid:false)
                for j in 0..<7 {
                    let z = b+0.42+Float(j)*0.065
                    box(vent-0.242,vent+0.242,u+2.811,u+2.82,z,z+0.028,.steel,solid:false)
                }
            }
            sign("South office clock",c,u+2.39,b+0.028,yaw:south,width:0.31,height:0.31)
            let count = i==0 ? 3 : 2
            for k in 0..<count {
                let x = l+(r-l)*(Float(k)+0.5)/Float(count)
                for z in [m-depth/4,m+depth/4] {
                    box(x-0.118,x+0.118,u+2.81,u+2.84,z-0.81,z+0.81,.canopy,solid:false)
                    box(x-0.084,x+0.084,u+2.8,u+2.81,z-0.77,z+0.77,.light,solid:false)
                }
            }
            wallX(z:f+0.08,l,r,u,u+4.4,.southLining,doors:doors.map { Door($0,1.28,2.25) },t:0.16)
            for x in doors {
                for edge in [x-0.64,x+0.64] {
                    box(edge-0.042,edge+0.042,u,u+2.26,f-0.038,f+0.19,.steel)
                }
                box(x-0.68,x+0.68,u+2.21,u+2.27,f-0.04,f+0.19,.steel,solid:false)
                box(x-0.6,x+0.6,u+0.049,u+0.083,f-0.04,f+0.21,.rail,solid:false)
                // Open leaf with a narrow vertical vision panel.
                let p = x+(x<c ? -0.55 : 0.55)
                box(p-0.036,p+0.036,u+0.09,u+2.2,f+0.17,f+0.9,.officeWall)
                box(p-0.036,p+0.036,u+0.09,u+2.2,f+1.06,f+1.16,.officeWall)
                box(p-0.026,p+0.026,u+0.09,u+2.2,f+0.9,f+1.06,.darkGlass)
                box(p-0.138,p+0.138,u+1.01,u+1.05,f+1.076,f+1.108,.rail,solid:false)
                sign(label+"  Meeting Room "+number,x,u+2.53,f+0.21,yaw:south,width:2,height:0.32)
            }
            // Wall telephone, small shelf and electrical outlets.
            let phone = doors[0]+(doors[0]<c ? 1 : -1)
            box(phone-0.09,phone+0.09,u+1.23,u+1.5,f-0.064,f,.ivory,solid:false)
            box(phone-0.086,phone-0.021,u+1.24,u+1.49,f-0.11,f-0.064,.canopy,solid:false)
            box(phone-0.26,phone+0.26,u+0.81,u+0.85,f-0.24,f,.canopy)
            for leg in [phone-0.22,phone+0.22] {
                box(leg-0.017,leg+0.017,u+0.082,u+0.81,f-0.21,f-0.18,.rail,solid:false)
            }
            box(phone-0.225,phone+0.225,u+0.36,u+0.39,f-0.207,f,.canopy,solid:false)
            for dx:Float in [0.006,0.035,0.064] {
                for dy:Float in [1.28,1.31,1.34,1.37] {
                    box(phone+dx-0.01,phone+dx+0.01,u+dy,u+dy+0.018,f-0.072,f-0.064,.steel,solid:false)
                }
            }
            // Waste bins against the short wall beside the door.
            let last = doors[doors.count-1]
            let binX = last+(doors.count==1 ? (last<c ? -1.14 : 1.14) : -1.14)
            for offset:Float in [-0.156,0.156] {
                let x = binX+offset
                box(x-0.144,x+0.144,u+0.082,u+0.61,f-0.296,f-0.021,.southCabinet)
                box(x-0.15,x+0.15,u+0.61,u+0.64,f-0.303,f-0.014,.canopy,solid:false)
                box(x-0.1,x+0.1,u+0.64,u+0.642,f-0.196,f-0.118,.dark,solid:false)
            }
            for x in [l+0.55,r-0.55] {
                box(x-0.061,x+0.061,u+0.29,u+0.42,b+0.02,b+0.033,.steel,solid:false)
            }
            if i==1 { southThreeFurniture(c,m,b) }
        }
    }

    private func southThreeFurniture(_ c:Float,_ m:Float,_ b:Float) {
        let y = World.upper+0.083
        func item(_ x:Float,_ z:Float,_ w:Float,_ d:Float,_ bottom:Float,_ height:Float,_ mat:Mat,_ solid:Bool=false) {
            box(x-w/2,x+w/2,y+bottom,y+bottom+height,z-d/2,z+d/2,mat,solid:solid)
        }
        for x in [c-1.235,c+1.235] {
            item(x,m,0.72,1.8,0.69,0.047,.canopy,true)
            for dir:Float in [-1,1] {
                let leg = m+dir*0.76
                item(x,leg,0.09,0.075,0,0.69,.canopy)
                item(x,leg,0.69,0.09,0,0.039,.canopy)
                for dz:Float in [-0.43,0.43] {
                    let px = x+dir*0.55, z = m+dz
                    item(px,z,0.42,0.44,0.4,0.065,.auditoriumBlue,true)
                    item(px+dir*0.2,z,0.05,0.43,0.54,0.29,.auditoriumBlue)
                    for s:Float in [-0.18,0.18] {
                        item(px,z+s,0.46,0.025,0,0.03,.rail)
                        item(px+dir*0.19,z+s,0.024,0.025,0,0.69,.rail)
                        item(px-dir*0.19,z+s,0.024,0.025,0,0.41,.rail)
                    }
                }
            }
        }
        for i in 0..<4 {
            let x = c+1.83+Float(i)*0.101, z = b+(i%2==0 ? 0.51 : 0.64)
            item(x,z,0.063,0.87,0.09,1.72,.auditoriumBlue,true)
            for t:Float in [-0.44,0.44] { item(x,z+t,0.066,0.021,0,1.82,.steel) }
        }
    }

    private func southFourRooms() {
        let u = World.upper
        let back:Float = 396.88
        let aisle = rect(-80,-19,391,397)
        floor(aisle,y:u,.slab,rail:false)
        overlay(aisle,.lobbyFloor,y:u)
        wallX(z:396.94,-80,-19,u,u+4.4,.hallBase,t:0.12)
        for x:Float in [-80,-19] { wallZ(x:x,391,397,u,u+4.4,.hallBase,t:0.16) }
        // Central service enclosure between rooms 2 and 3.
        box(-53.1,-45.9,u,u+4.4,391.35,396.88,.wallPanel)
        sign("商談室  Meeting Rooms 1–4",-49.5,u+2.95,391.31,yaw:north,width:5.25)
        for x in stride(from:Float(-78),through:-21,by:3) {
            box(x-0.39,x+0.39,u+4.32,u+4.4,392.86,393.04,.light,solid:false)
        }
        for n in 1...4 {
            let outer = n == 1 || n == 4
            let side:Float = n<=2 ? -1 : 1
            let cx:Float = -49.5+side*(outer ? 20.36 : 9.85)
            let width:Float = outer ? 9 : 11.7
            let depth:Float = outer ? (24+1.1*0.64)/width : 25/width
            let front = back-depth
            let left = cx-width/2, right = cx+width/2
            // Thin cream lining and dark base trim stop at the door reveals.
            box(left,right,u+0.08,u+2.79,back-0.016,back,.southLining,solid:false)
            box(left,right,u+0.08,u+0.17,back-0.029,back-0.016,.taupeCarpet,solid:false)
            for x in [left,right] {
                box(x-0.015,x+0.015,u+0.08,u+2.79,front,back,.southLining,solid:false)
            }
            box(left,right,u+2.775,u+2.79,front,back,.southLining,solid:false)
            let offset:Float = outer ? 3.34 : 4
            let title = "South 4 Meeting Room "+String(n)
            let outline = outer ? pts(left,front,right,front,right,back,cx+0.55,back,
                                      cx+0.55,back-0.64,cx-0.55,back-0.64,cx-0.55,back,left,back)
                                : rect(left,right,front,back)
            area(title,"南4 商談室（"+String(n)+"）",2,outline,.south,label:false)
            overlay(outline,.taupeCarpet,y:u+0.061,t:0.02)
            wallX(z:front-0.08,left,right,u,u+2.82,.hallBase,
                  doors:[Door(cx-offset,1.3,2.24),Door(cx+offset,1.3,2.24)],t:0.16)
            for (x0,x1) in [(left,cx-offset-0.65),(cx-offset+0.65,cx+offset-0.65),(cx+offset+0.65,right)] {
                box(x0,x1,u+0.08,u+2.79,front,front+0.015,.southLining,solid:false)
                box(x0,x1,u+0.08,u+0.17,front+0.015,front+0.03,.taupeCarpet,solid:false)
            }
            for x in [left-0.08,right+0.08] {
                wallZ(x:x,front-0.16,back,u,u+2.82,.hallBase,t:0.16)
            }
            box(left-0.16,right+0.16,u+2.79,u+4.4,front-0.16,back,.hallBase)
            if outer {
                box(cx-0.55,cx+0.55,u,u+2.8,back-0.64,back,.southLining)
                for i in 0..<2 {
                    let px = right-0.16-Float(i)*0.065
                    let pz = back-0.48-Float(i)*0.79
                    box(px-0.03,px+0.03,u+0.2,u+1.78,pz-0.38,pz+0.38,.auditoriumBlue)
                    box(px-0.13,px+0.13,u+0.1,u+0.2,pz-0.28,pz+0.28,.steel,solid:false)
                }
            }
            for dir:Float in [-1,1] {
                let door = cx+dir*offset
                for dx:Float in [-0.65,0.65] {
                    box(door+dx-0.035,door+dx+0.035,u,u+2.24,front-0.19,front+0.035,.steel)
                }
                sign("南4 商談室 ("+String(n)+")",door,u+2.51,front-0.2,yaw:north,width:1.86)
                // Keep both door approaches clear of the chairs.
                let tables:[Float] = outer ? [1.65] : [0.9,2.55]
                for k in tables {
                    let x = cx+dir*k
                    let half:Float = outer ? 0.77 : 0.56
                    let z = back-half-0.05
                    box(x-0.31,x+0.31,u+0.75,u+0.81,z-half,z+half,.canopy)
                    for edge:Float in [0.08-half,half-0.08] {
                        box(x-0.27,x+0.27,u+0.08,u+0.75,z+edge-0.04,z+edge+0.04,.canopy)
                    }
                    for face:Float in [-1,1] {
                        for dz:Float in [-half/2,half/2] {
                            let px = x+face*0.54, pz = z+dz
                            box(px-0.19,px+0.19,u+0.46,u+0.53,pz-0.21,pz+0.21,.seat)
                            let bx = px+face*0.19
                            box(bx-0.025,bx+0.025,u+0.55,u+0.89,pz-0.21,pz+0.21,.seat,solid:false)
                            for s:Float in [-0.18,0.18] {
                                let v = pz+s
                                box(bx-0.014,bx+0.014,u+0.08,u+0.66,v-0.014,v+0.014,.rail,solid:false)
                                box(px-0.19,px+0.19,u+0.08,u+0.11,v-0.014,v+0.014,.rail,solid:false)
                            }
                        }
                    }
                    box(x-0.085,x+0.085,u+2.74,u+2.8,front+0.42,back-0.42,.light,solid:false)
                }
                let vent = cx+dir*(offset+1.28)/2
                box(vent-0.35,vent+0.35,u+2.72,u+2.8,back-1.53,back-0.73,.canopy,solid:false)
                for dx:Float in [-0.29,0.29] {
                    box(vent+dx-0.022,vent+dx+0.022,u+2.71,u+2.72,back-1.46,back-0.8,.dark,solid:false)
                }
            }
        }
        area("South 4 Meeting Rooms","南4 商談室前",2,aisle,.south,label:false)
    }

    // E_S_all, 5F sheet. The stairs enter from the outside at 4F and
    // return to a landing beside a short passage on the hall side at 5F.
    private func southEndStair(westSide:Bool) {
        let u = World.upper, y = World.southFifth, mid = (u+y)/2
        let start:Float = westSide ? -91.5 : -8.5
        let dir:Float = westSide ? 1 : -1
        func x(_ d:Float) -> Float { start+dir*d }
        func strip(_ a:Float,_ b:Float,_ c:Float,_ d:Float) -> [P2] {
            rect(min(x(a),x(b)),max(x(a),x(b)),c,d)
        }
        func landing(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ h:Float) {
            let outline = strip(a,b,c,d)
            floor(outline,y:h,.slab,thickness:0.27,rail:false)
            overlay(outline,.lobbyFloor,y:h,t:0.027)
        }
        let end:Float = 10.1
        let lo = min(start,x(end)), hi = max(start,x(end))
        landing(westSide ? -0.5 : 0,end,391,397,u)
        landing(7.4,end,393.13,396.35,mid)
        landing(0,2.2,393.13,397,y)
        landing(0,end,391,393.13,y)
        stairs(from:P2(x(2.2),395.45),to:P2(x(7.4),395.45),width:1.5,y0:u,y1:mid,hollow:true)
        stairs(from:P2(x(7.4),393.95),to:P2(x(2.2),393.95),width:1.5,y0:mid,y1:y,hollow:true)
        // Close the gap beside the flights, preserving the full turn at mid level.
        prism(strip(2.15,2.23,394.75,396.5),y,y+1.06,.glass)
        prism(strip(2.13,2.25,394.75,396.5),y+1.06,y+1.12,.rail,solid:false)
        prism(strip(2.21,7.37,394.655,394.745),u,y+0.07,.wallPanel)
        prism(strip(2.2,end,393.07,393.18),u,y+1.08,.wallPanel)
        prism(strip(2.2,end,393.04,393.21),y+1.08,y+1.14,.rail,solid:false)
        prism(strip(0,end,396.5,397),u,y+3.1,.wallPanel)
        prism(strip(0,end,391,391.14),u,y+3.1,.wallPanel)
        wallZ(x:start,391,397,u,y+3.1,.wallPanel,doors:[Door(395.45,1.72,2.4)],t:0.17)
        wallZ(x:x(end),391,397,u,y,.wallPanel,t:0.16)
        wallZ(x:x(end),391,397,y,y+3.1,.wallPanel,doors:[Door(392.18,1.48,2.22)],t:0.16)
        for z:Float in [394.6,396.3] {
            prism(strip(-0.12,0.12,z-0.04,z+0.04),u,u+2.4,.steel)
        }
        for dx:Float in [1.18,5.05,8.86] {
            prism(strip(dx-0.13,dx+0.13,393.65,396),y+2.97,y+3.1,.light,solid:false)
        }
        sign("↑ 5F  南4 商談室 (5–8)",x(-0.13),u+2.73,394.45,yaw:westSide ? west : east,width:3.7)
        sign("4F ↓",x(end-0.12),y+2.5,392.18,yaw:westSide ? west : east,width:1.26)
        area("South 4 Stairs","南4 階段",2,rect(lo,hi,391,397),.south,label:false)
        area("South 5F Stairs","南展示棟 階段",Area.fifth,rect(lo,hi,391,397),.south,label:false)
    }

    private func southUpperRooms() {
        let y = World.southFifth
        // Reserve the floor below the upper passage, leaving both wells open.
        floor(rect(-81.4,-18.6,391,397),y:y,.slab,rail:false)
        overlay(rect(-81.4,-18.6,391,397),.lobbyFloor,y:y)
        for westSide in [true,false] { southEndStair(westSide:westSide) }
        wallX(z:396.94,-81.4,-18.6,y,y+3.1,.hallBase,t:0.12)
        box(-81.4,-18.6,y+2.92,y+3.1,391,397,.ceiling)
        // The 5F drawing shows a separate bank of closed service doors
        // beyond the four public meeting rooms.
        box(-53.55,-18.6,y,y+2.92,393.9,396.88,.wallPanel)
        for x:Float in [-45.5,-41.6,-33,-24.2] {
            box(x-0.91,x+0.91,y+0.06,y+2.28,393.83,393.91,.steel,solid:false)
            for side:Float in [-1,1] {
                let a = x+side*0.43
                box(a-0.419,a+0.419,y+0.11,y+2.22,393.81,393.83,.hallBase,solid:false)
                let handle = x+side*0.12
                box(handle-0.02,handle+0.02,y+0.91,y+1.23,393.73,393.81,.rail,solid:false)
            }
        }
        for x:Float in [-70.4,-64.4,-52.4,-46.4,-34.4,-28.4] {
            box(x-0.48,x+0.48,y,y+2.95,391.22,391.75,.wallPanel)
        }
        for i in 0..<17 {
            let x = -80+Float(i)*3.75
            box(x-0.51,x+0.51,y+2.88,y+2.93,392.48,392.64,.light,solid:false)
        }
        let front:Float = 393.36
        var left:Float = -79.65
        for number in 5...8 {
            // Room 6 has a short extension along its rear wall.
            let width:Float = number == 5 ? 6 : (number == 6 ? 6.16 : 6.65)
            let depth:Float = number == 5 ? 3.5 : 19/6.65
            let right = left+width, back = front+depth, door = left+0.98
            let rear:Float = number == 6 ? (19-width*depth)/2.6 : 0
            let outline = number == 6 ? pts(left,front,right,front,right,back,left+2.6,back,
                left+2.6,back+rear,left,back+rear) : rect(left,right,front,back)
            let title = "South 4 Meeting Room "+String(number)
            area(title,"南4 商談室（"+String(number)+"）",Area.fifth,outline,.south,label:false)
            overlay(outline,.taupeCarpet,y:y+0.061,t:0.016)
            wallX(z:front-0.08,left,right,y,y+2.8,.southLining,doors:[Door(door,1.31,2.21)],t:0.16)
            for x in (number == 8 ? [left-0.08,right+0.08] : [left-0.08]) {
                wallZ(x:x,front-0.16,396.88,y,y+2.8,.southLining,t:0.16)
            }
            if number == 6 {
                box(left,left+2.6,y,y+2.8,back+rear,396.88,.southLining)
                box(left+2.6,right,y,y+2.8,back,396.88,.southLining)
            } else {
                box(left,right,y,y+2.8,back,396.88,.southLining)
            }
            box(left-0.16,right+0.16,y+2.76,y+2.93,front-0.16,396.88,.southLining)
            sign("南4 商談室 ("+String(number)+")",door,y+2.49,front-0.19,yaw:north,width:1.95)
            for dx:Float in [-0.65,0.65] {
                box(door+dx-0.04,door+dx+0.04,y,y+2.22,front-0.19,front+0.04,.steel)
            }
            let center = (left+right)/2, z = (front+back)/2
            for dx:Float in [-1.58,1.58] {
                box(center+dx-0.087,center+dx+0.087,y+2.725,y+2.76,z-0.78,z+0.78,.light,solid:false)
            }
            box(center-0.49,center+0.49,y+2.705,y+2.76,z-0.48,z+0.48,.canopy,solid:false)
            for dx:Float in [-0.38,0.38] {
                box(center+dx-0.02,center+dx+0.02,y+2.69,y+2.705,z-0.37,z+0.37,.dark,solid:false)
            }
            // Room 5 panorama shows a mostly clear floor with a small side
            // table, low cabinet and wall-mounted intercom near the door.
            box(door+0.91,door+1.04,y+1.15,y+1.47,front,front+0.095,.canopy,solid:false)
            box(door+0.71,door+0.85,y+1.24,y+1.39,front,front+0.04,.steel,solid:false)
            box(left+0.05,left+0.57,y+0.08,y+0.73,back-0.77,back-0.06,.wallPanel)
            box(left+0.04,left+0.58,y+0.73,y+0.76,back-0.79,back-0.05,.canopy)
            box(door+1.29,door+2.07,y+0.68,y+0.73,front+0.03,front+0.5,.wallPanel)
            for dx:Float in [1.33,2.03] {
                for dz:Float in [0.07,0.46] {
                    box(door+dx-0.02,door+dx+0.02,y+0.08,y+0.69,front+dz-0.02,front+dz+0.02,.rail)
                }
            }
            left = right+0.16
        }
        area("South 5F Corridor","南展示棟 5F 通路",Area.fifth,rect(-81.4,-18.6,391,393.36),.south,label:false)
    }

    // Facility guide 2F, measured from the last pair of Event Plaza columns.
    // Keep this in site coordinates so that the return meets the shifted corridor.
    private func waterfrontTerrace() {
        let d = World.deck
        let deck = pts(-95,-17.5, -98.9,-17.5, -98.9,-12.65, -105.9,-12.65,
                       -111.5,13.25, -111.5,27, -95,27)
        floor(deck,y:d,.slab)
        for z:Float in [-5.8,3.2,12.2,21.2] {
            columns(xs:[-104,-98],zs:[z],0,d-1.25,size:0.76,round:true,mat:.concrete)
            box(-105.5,-96.2,d-1.25,d-0.8,z-0.5,z+0.5,.concrete)
        }
        overlay(deck,.southStone,y:d,t:0.024)
        area("Waterfront Terrace","イベントプラザ 海側",1,deck,.south,label:false)
        for z:Float in [-3,3] {
            overlay(rect(-99.05,-88.5,z-0.46,z+0.46),.concrete,y:d+0.03,t:0.012)
            for x:Float in [-95.55,-90.85] {
                overlay(rect(x-0.46,x+0.46,z-0.46,z+0.46),.dark,y:d+0.045,t:0.01)
            }
        }
        // Low planted beds step back alongside the two stair cores.
        for s:Float in [-1,1] {
            func bed(_ a:Float,_ b:Float,_ near:Float,_ far:Float) {
                let z0 = min(s*near,s*far), z1 = max(s*near,s*far)
                box(a,b,d,d+0.43,z0,z1,.concrete)
                box(a-0.04,b+0.04,d+0.43,d+0.52,z0-0.04,z1+0.04,.southFascia)
                box(a+0.1,b-0.1,d+0.52,d+0.67,z0+0.1,z1-0.1,.grass,solid:false)
                for x in stride(from:a+0.36,to:b-0.15,by:0.55) {
                    for z in stride(from:z0+0.61,to:z1-0.28,by:1.13) {
                        terracePlants.append(V3(x,d+0.66,z))
                    }
                }
            }
            bed(-97.92,-91.56,6.4,7.75)
            bed(-95.7,-92.72,7.75,11.95)
            bed(-95.7,-92.72,11.95,17.65)
            plazaTrees.append(V3(-94.2,d+0.63,10.4*s))
            plazaTrees.append(V3(-94.5,d+0.63,15.4*s))
        }
        // Direction marker on the right as seen from the shops.
        box(-92.1,-91.52,d,d+3.6,-7.83,-6.33,.southFascia)
        box(-92.16,-91.46,d,d+0.14,-7.91,-6.25,.dark)
        sign("南",-91.49,d+2.84,-7.08,yaw:east,width:1.32,height:1.06)
        sign("South Halls  ↖",-91.49,d+2.05,-7.08,yaw:east,width:1.34,height:0.39)
        // Outer rail posts follow the slanted glass balustrade.
        func edge(_ z:Float) -> Float { -105.9-5.6*min(1,(z+12.65)/25.9) }
        for i in 0...31 {
            let z = -12.43+Float(i)*1.25
            let x = edge(z)+0.16
            box(x-0.048,x+0.048,d,d+1.09,z-0.036,z+0.036,.steel)
        }
        // Two pitched spans. Each soffit panel spans the exact changing
        // width so there are no steps or gaps along the diagonal fascia.
        func roof(_ z:Float,_ u:Float) -> V3 {
            let a = -98.93+max(0,z-13.25)*0.096
            let b = edge(z)-0.65+max(0,z-13.25)*0.287
            let h = d+3.4+max(0,27-z)*0.091
            return V3(a+(b-a)*u,h,z)
        }
        func beam(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ material:Mat) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:material))
        }
        let down = V3(0,0.12,0)
        for i in 0..<22 {
            let a = i<13 ? -6.25+Float(i)*1.5 : 13.25+Float(i-13)*13.75/9
            let b = i<13 ? a+1.5 : a+13.75/9
            terraceRoof.append((roof(a,0),roof(a,1),roof(b,1),roof(b,0)))
            beam(roof(a,0)-down,roof(a,1)-down,0.075,0.14,.steel)
            for u:Float in [0,1] {
                beam(roof(a,u)-down,roof(b,u)-down,0.19,0.55,.canopy)
            }
            for u:Float in [0.25,0.5,0.75] {
                beam(roof(a,u)-down,roof(b,u)-down,0.075,0.13,.canopy)
            }
            if i%3==1 {
                for u:Float in [0.25,0.75] {
                    let light = roof((a+b)/2,u)-V3(0,0.17,0)
                    beam(light-V3(0.66,0,0),light+V3(0.66,0,0),0.13,0.09,.fabricLight)
                }
            }
        }
        beam(roof(-6.25,0)-down,roof(-6.25,1)-down,0.22,0.55,.canopy)
        for z:Float in [-5.8,3.2,12.2,21.2] {
            for u:Float in [0.1,0.89] {
                let p = roof(z,u)
                columns(xs:[p.x],zs:[z],d,p.y-0.12,size:0.34,round:true,mat:.canopy)
                columns(xs:[p.x],zs:[z],d,d+0.21,size:0.49,round:true,mat:.steel)
                for s:Float in [-1,1] {
                    beam(p-V3(0,1.48,0),roof(max(-6.24,z+s*2.05),u)-down,0.17,0.21,.canopy)
                }
            }
        }
        // Framed entrance and transom over the two sliding door openings.
        for z:Float in [27,35.4] {
            for s:Float in [-1,1] {
                for w:Float in [2.34,3.42] {
                    let x = -103.6+s*w
                    box(x-0.055,x+0.055,d,d+3.41,z-0.12,z+0.12,.steel)
                }
            }
            box(-107.8,-100.7,d+2.4,d+2.59,z-0.16,z+0.16,.steel,solid:false)
            box(-103.77,-103.43,d+2.43,d+2.56,z-0.21,z-0.15,.dark,solid:false)
            overlay(rect(-105.92,-101.28,z-0.92,z+0.92),.westLining,y:d+0.065,t:0.012)
        }
        sign("南展示棟  South Halls  ↑",-103.6,d+2.97,26.78,yaw:north,width:4.96,height:0.69)
        sign("イベントプラザ  Event Plaza  ↑",-103.6,d+2.97,35.62,yaw:south,width:4.96,height:0.69)
    }

    // The West and South aprons share a road around a rectangular well
    // (facility guide, overall plan). Keep both arms at the 4F datum.
    private func southYardLink() {
        let u = World.upper
        for patch in [rect(-62,-47.2,215,229),rect(-13,2.7,215,229),rect(-47.2,-13,226,229)] {
            floor(patch,y:u,.slab,rail:false)
            overlay(patch,.hallFloor,y:u)
            area("South Truck Yard 4F","南展示棟 4F 車路",2,patch,.south,label:false)
        }
        let cross = rect(-62,-8.5,229,237.5)
        overlay(cross,.hallFloor,y:u)
        area("South Truck Yard 4F","南展示棟 4F 車路",2,cross,.south,label:false)
        for x:Float in [-47.2,-13,-62,2.7] {
            let end:Float = x == -62 || x == 2.7 ? 229 : 226
            wallZ(x:x,215,end,u-0.8,u+1.07,.wallPanel,t:0.23)
            wallZ(x:x,215,end,u+1.07,u+1.15,.steel,t:0.28)
        }
        wallX(z:226,-47.2,-13,u-0.8,u+1.07,.wallPanel,t:0.23)
        wallX(z:226,-47.2,-13,u+1.07,u+1.15,.steel,t:0.28)
        wallZ(x:-62,229,237.5,u,u+1.16,.wallPanel,t:0.25)
        for x:Float in [-60.5,-49,-11.4,1.1] {
            box(x-0.074,x+0.074,u+0.062,u+0.07,215.2,225.6,.lotStripe,solid:false)
            box(x-0.38,x+0.38,u-1.57,u-0.8,215,229,.concrete,solid:false)
            columns(xs:[x],zs:[227.5],0,u-0.8,size:0.93,round:true)
        }
        box(-62,2.7,u-1.55,u-0.8,226.94,227.84,.concrete,solid:false)
        box(-46.8,-13.4,u+0.062,u+0.071,226.83,226.97,.lotStripe,solid:false)
        box(-52.3,-9.6,u+0.062,u+0.071,236.48,236.62,.lotStripe,solid:false)
        box(-62,2.7,0.029,0.047,215,229,.asphalt,solid:false)
        for x:Float in [-60.99,-53.97] {
            box(x-0.075,x+0.075,0.048,0.053,217,229,.lotStripe,solid:false)
        }
        // This passage has an outer shutter and a second, slightly
        // wider one at the inner lobby. The C entrances are shown open.
        for (x,z,y,width,height,label) in [
            (Float(-57.5),Float(229),Float(0),Float(6.9),Float(4.1),"南1-C"),
            (-57.5,251.61,0,7,4.1,"南1"),
            (-57.15,247.42,u,8.3,4.6,"南3-C")
        ] {
            let l = x-width/2, r = x+width/2
            box(l,r,y+height,y+height+0.29,z-0.116,z+0.116,.shutter,solid:false)
            for edge in [l-0.065,r+0.065] {
                box(edge-0.065,edge+0.065,y,y+height+0.3,z-0.16,z+0.16,.steel)
            }
            box(l,r,y+0.061,y+0.073,z-0.12,z+0.12,.steel,solid:false)
            if y>0 || z<240 {
                sign(label,x,y+height+0.95,y>0 ? 237.38 : z-0.52,yaw:north,width:2.78,height:0.8)
            }
        }
        // The 1F lobby crosses the driveway at the two existing side doors.
        for z:Float in [232,236,240,244,248] {
            box(-59.3,-55.7,4.29,4.36,z-0.089,z+0.089,.light,solid:false)
        }
        for x:Float in [-61.37,-52.93] {
            box(x-0.069,x+0.069,u,u+4.6,237.5,251.6,.wallPanel)
        }
        for z:Float in [239,242.5,246,249.5] {
            for x:Float in [-59.6,-54.7] {
                box(x-0.32,x+0.32,u+4.612,u+4.66,z-0.138,z+0.138,.light,solid:false)
            }
        }
        area("South 3 Loading Passage","南3 搬入口",2,rect(-61.3,-53,237.5,255),.south,label:false)
        area("South 1 Loading Passage","南1 搬入口",0,rect(-61,-54,229,252.1),.south,label:false)
    }

    // The 1F road changes from an exposed transfer frame at Hall 1 to a
    // suspended ceiling and screened parking at Hall 2. The upper fascia
    // steps out twice, leaving a shadow line between the projecting bands.
    private func southRoadElevation(_ doors:[Door]) {
        let u = World.upper
        let posts = SouthYard.posts
        let transition = SouthYard.transition
        func trim(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ e:Float,_ f:Float,_ mat:Mat) {
            box(a,b,c,d,e,f,mat,solid:false)
        }
        func downlight(_ x:Float,_ y:Float,_ z:Float) {
            trim(x-0.118,x+0.118,y-0.018,y,z-0.118,z+0.118,.steel)
            trim(x-0.082,x+0.082,y-0.024,y-0.018,z-0.082,z+0.082,.light)
        }
        for level:Float in [0,u] {
            let upper = level>0
            let lintel = level+(upper ? 4.6 : 4.1)
            let canopy = lintel+0.14
            let edge:Float = upper ? -6.48 : -6.91
            let openings = upper ? doors : [Door(279,10.3,4.1),Door(349,10.3,4.1)]
            var start:Float = 255
            for gate in openings {
                let l = gate.center-gate.width/2, r = gate.center+gate.width/2
                trim(-8.26,-8.045,level+0.08,canopy,start,l-0.23,.yardPanel)
                trim(-8.08,-8.01,level+0.08,level+0.24,start,l-0.23,.concrete)
                start = r+0.23
            }
            trim(-8.26,-8.045,level+0.08,canopy,start,391,.yardPanel)
            trim(-8.08,-8.01,level+0.08,level+0.24,start,391,.concrete)
            trim(-8.31,edge,canopy,canopy+2.62,254.94,391.08,.yardRibs)
            trim(-8.3,edge+0.04,canopy-0.032,canopy,254.91,391.11,.ceiling)
            trim(edge-0.04,edge+0.04,canopy+2.62,canopy+2.71,254.94,391.08,.steel)
            for z in spaced(256,390,2.8) { downlight(-7.38,canopy-0.032,z) }
            for gate in openings {
                let z = gate.center-gate.width/2-2.12
                trim(edge,edge+0.07,canopy+0.32,canopy+2.23,z-1.28,z+1.28,.steel)
                trim(edge+0.07,edge+0.09,canopy+0.36,canopy+2.19,z-1.24,z+1.24,.officeWall)
                trim(edge+0.09,edge+0.12,canopy+0.36,canopy+2.19,z-0.015,z+0.015,.steel)
                trim(edge,edge+0.15,canopy+2.29,canopy+2.44,z-0.21,z+0.21,.red)
            }
        }
        // Recessed plant strip with paired grilles and overhead support channels.
        trim(-8.26,-8.19,u+7.36,u+9.67,255,391,.dark)
        trim(-8.31,-6.5,u+9.67,u+14.8,255,391,.yardRibs)
        trim(-8.31,-6.45,u+9.57,u+9.67,255,391,.wallPanel)
        trim(-8.31,-6.43,u+14.8,u+14.94,255,391,.steel)
        for z in spaced(256,390,11.2) {
            trim(-8.21,-6.54,u+7.36,u+9.57,z-0.24,z+0.24,.yardRibs)
            for s:Float in [-1,1] {
                let p = z+s*2.52
                if p<255 || p>391 { continue }
                trim(-8.19,-7.78,u+7.64,u+9.34,p-1.38,p+1.38,.steel)
                trim(-7.78,-7.68,u+7.7,u+9.27,p-1.29,p+1.29,.southSlot)
            }
        }
        trim(-8.25,-8.19,6.87,14.2,255,391,.yardRibs)
        trim(-6.91,2.7,4.208,4.53,transition,396,.ceiling)
        trim(-8.25,2.7,4.53,14.2,transition,transition+0.21,.wallPanel)
        for z in spaced(transition+1.1,395,3.92) {
            for x:Float in [-5.64,-1.64,1.28] { downlight(x,4.208,z) }
        }
        for z in posts[3...10] {
            trim(-8.24,2.44,7.66,8.24,z-0.25,z+0.25,.wallPanel)
            trim(-8.25,2.44,7.6,7.66,z-0.29,z+0.29,.steel)
        }
        for x:Float in [-5.7,-0.45] {
            trim(x-0.084,x+0.084,8.54,8.72,255,transition,.steel)
            for z in posts[3...10] {
                trim(x-0.022,x+0.022,8.24,8.54,z-0.075,z+0.075,.steel)
            }
        }
        for z:Float in [287,357.1] {
            trim(1.52,1.69,u,u+0.31,z-4.61,z+4.61,.concrete)
            for s:Float in [-1,1] {
                let p = z+s*4.56
                trim(1.51,2.64,u+0.3,u+3.28,p-0.048,p+0.048,.steel)
            }
        }
    }

    // The thin parallel drive outside the parking row continues from
    // South Passage to the turn beside the car park.
    private func southYardDrive() {
        let drive = pts(2.7,229,8.46,229,8.46,376.9,6.24,393.1,2.7,397)
        overlay(drive,.yardAsphalt,y:0.074,t:0.018)
        area("South Outer Drive","南展示棟 外周車路",0,drive,.south,label:false)
        for (a,b) in [(Float(253),Float(285)),(288.4,320.4),(323.8,347.9),(349.4,381.8)] {
            box(6.27,6.39,0.093,0.099,a,b,.lotStripe,solid:false)
        }
        let verge = pts(8.46,237,12.4,248,12.4,391,6.68,391,8.46,376.9)
        overlay(verge,.gardenLawn,y:0.052,t:0.035)
        for (i,z) in spaced(251,386,9.6).enumerated() {
            gardenTrees.append(P2(i%2==0 ? 11.2 : 10.55,z))
            if i%3 != 0 {
                box(9.33,10.1,0.09,0.87,z-2.86,z+2.86,.clippedHedge)
            }
        }
    }

    private func southYardParking() {
        let posts = SouthYard.posts
        let lane = SouthYard.lane
        func mark(_ x:Float,_ a:Float,_ x1:Float,_ b:Float) {
            ribbons.append(Ribbon(line:[P2(x,a),P2(x1,b)],width:0.105,y:0.077,thickness:0,mat:.lotStripe))
        }
        columns(xs:[0.93],zs:posts,0,World.upper-0.8,size:0.9,mat:.wallPanel)
        mark(lane,posts[0],lane,posts[18])
        for i in 0..<18 {
            let a = posts[i], b = posts[i+1]
            let stalls = SouthYard.stalls(i)
            mark(lane,a+0.635,1.96,a+0.635)
            for z in stalls {
                mark(lane,z+SouthYard.pitch/2,1.96,z+SouthYard.pitch/2)
                for c in [z-0.68,z+0.68] {
                    box(0.82,1.02,0.061,0.205,c-0.27,c+0.27,.concrete,solid:false)
                    box(0.81,0.82,0.116,0.163,c-0.085,c+0.085,.lotStripe,solid:false)
                }
            }
            let end = a+0.635+SouthYard.pitch*Float(stalls.count)
            box(1.87,2.09,0.06,0.235,a+0.62,end,.concrete)
            if i<11 {
                box(2.09,2.66,0.07,0.86,a+0.08,end,.clippedHedge)
            } else {
                // Leave the wider breaks open. Behind the three S2 markings
                // facing 2-A the steel blades run between the uprights.
                solids.append(Solid(pts:rect(1.91,2.16,a+0.44,end),y0:0.18,y1:4.208))
                for z in spaced(a+0.46,end,1.91) {
                    box(1.91,2.06,0.22,4.208,z-0.057,z+0.057,.steel,solid:false)
                }
                for h in spaced(0.29,4.01,0.46) {
                    box(2.03,2.22,h,h+0.138,a+0.45,end,.wallPanel,solid:false)
                    box(1.97,2.22,h-0.037,h,a+0.45,end,.steel,solid:false)
                }
            }
            if SouthYard.returns.contains(i) {
                let start = end+0.41
                mark(lane,start,2.58,start)
                mark(lane,start+4.07,2.58,start+4.07)
                if i==6 {
                    // The South 1 panorama shows an exit panel across
                    // the approach side of this return and a hatched strip.
                    box(-1.82,2.67,0,7.64,b-0.52,b+0.36,.wallPanel)
                    box(-1.85,2.67,1.31,2.56,b-0.55,b-0.52,.dark,solid:false)
                    box(-1.85,-1.82,1.31,2.56,b-0.52,b+0.36,.dark,solid:false)
                    sign("南  1",-1.88,1.94,b-0.08,yaw:west,width:0.85,height:0.61)
                    sign("出口  Exit  →",0.57,1.94,b-0.58,yaw:north,width:2.14,height:0.41)
                    for j in 0..<5 {
                        let x = -2.87+Float(j)*0.94
                        mark(x,b-1.69,x+0.75,b-0.57)
                    }
                    mark(lane,b-1.69,2.55,b-1.69)
                }
            }
        }
        // In the panorama the lane arrows turn into the two A openings.
        for z:Float in [279,349] {
            box(-6.08,lane,0.072,0.076,z-0.068,z+0.068,.lotStripe,solid:false)
            prism(pts(-6.78,z,-5.53,z-0.58,-5.9,z,-5.53,z+0.58),0.076,0.081,.lotStripe,solid:false)
        }
    }

    private func southLoadingRoad(_ upperDoors:[Door]) {
        let u = World.upper
        // Open-sided lower apron. The upper truck road is outdoors.
        for z in SouthYard.posts {
            box(-8.3,2.67,u-1.62,u-0.8,z-0.36,z+0.36,.wallPanel,solid:false)
            box(-3.17,-2.93,u-1.7,u-1.62,z-0.31,z+0.31,.light,solid:false)
        }
        for x:Float in [-8.01,0.93] {
            box(x-0.37,x+0.37,u-1.68,u-0.8,229,399,.wallPanel,solid:false)
        }
        for x:Float in [-6.86,-0.84] {
            box(x-0.07,x+0.07,u+0.062,u+0.071,229,399,.lotStripe,solid:false)
        }
        for z in stride(from:Float(230),to:399,by:5.75) {
            box(-8.5,2.7,u+0.061,u+0.062,z,z+0.022,.steel,solid:false)
        }
        for z:Float in [287,357.1] {
            box(-8.25,-8.01,u,u+2.55,z-1.24,z+1.24,.steel)
            for c in [z-0.58,z+0.58] {
                box(-8.01,-7.96,u+0.1,u+2.48,c-0.57,c+0.57,.officeWall,solid:false)
            }
            box(-7.96,-7.88,u+1.03,u+1.08,z-0.3,z+0.3,.rail,solid:false)
            box(1.67,2.67,u,u+3.27,z-4.6,z+4.6,.wallPanel)
            box(1.62,1.67,u+2.01,u+2.94,z-4.6,z+4.6,.dark,solid:false)
            sign("出口  Exit  →",1.59,u+2.48,z,yaw:west,width:3.96,height:0.72)
        }
        for (i,door) in upperDoors.enumerated() {
            let name = ["南3-A","南3-B","南4-A","南4-B"][i]
            southLoadingMouth(door.center,door.width,u,name)
        }
        southLoadingMouth(279,10.3,0,"南1-A")
        southLoadingMouth(349,10.3,0,"南2-A")
    }

    private func southLoadingMouth(_ z:Float,_ width:Float,_ y:Float,_ name:String) {
        let half = width/2, h:Float = y>0 ? 4.6 : 4.1
        let cap = y+h
        box(-19,-8.5,y+0.061,y+0.075,z-half,z+half,.hallFloor,solid:false)
        if y>0 {
            sign(name,-6.45,cap+0.9,z,yaw:east,width:2.71,height:0.76)
        } else {
            // The lower signs are on the jambs below the overhang.
            for c in [z-half-1.06,z+half+1.06] {
                box(-8.05,-7.97,1.69,3.52,c-0.72,c+0.72,.officeWall,solid:false)
                sign(name,-7.94,3.12,c,yaw:east,width:1.36,height:0.52)
                sign("H 4.1 m",-7.94,2.53,c,yaw:east,width:1.27,height:0.38)
                sign("W 10.3 m",-7.94,2.05,c,yaw:east,width:1.27,height:0.38)
            }
        }
        sign(name,-19.45,cap+0.85,z,yaw:west,width:2.77,height:0.76)
        for side:Float in [-1,1] {
            let edge = z+side*half
            let c = edge+side*0.11
            box(-18.98,-8.22,y,cap,c-0.11,c+0.11,.wallPanel)
            box(-8.23,-8.08,y,cap+0.24,c-0.11,c+0.11,.steel)
            let guardZ = edge+side*0.37
            columns(xs:[-7.67],zs:[guardZ],y,y+1.02,size:0.15,round:true,mat:.red)
            columns(xs:[-7.67],zs:[guardZ],y+0.85,y+0.946,size:0.159,round:true,mat:.rescueWhite)
            box(-18.82,-6.42,y+0.078,y+0.081,edge-0.058,edge+0.058,.rescueOrange,solid:false)
            let p = z+side*(half-1.18)
            let lamp:Float = y == 0 ? 4.31 : World.upper+4.60
            for x:Float in [-16.5,-13.2,-10.1] {
                box(x-0.14,x+0.14,lamp,lamp+0.054,p-0.14,p+0.14,.light,solid:false)
            }
        }
        box(-8.06,-7.95,y+0.078,y+0.081,z-half,z+half,.rescueOrange,solid:false)
        for k in 0..<Int(width/1.26) {
            let at = z-half+Float(k)*1.26
            let path = [P2(-8,at),P2(-6.47,at+1.06)]
            ribbons.append(Ribbon(line:path,width:0.108,y:y+0.083,thickness:0,mat:.rescueOrange))
        }
    }

    private func buildSouth() {
        let u = World.upper
        let top: Float = u + 14.8
        let x0: Float = -91.5, x1: Float = -8.5, xe: Float = 2.7
        let z0: Float = 255, zm: Float = 322, z1: Float = 391

        overlay(rect(x1, xe, 229, 399), .yardAsphalt)
        rooms(-62, x1, 229, 252.1, PlanWalls.f1, top: World.deck, mat: .hallBase,
              open:[[-60.95,-54.05,228.3,229.3],[-61,-54,251.3,252.2]])
        box(-52.3, -45.2, 0, World.deck, 252.1, 255.6, .hallBase)
        box(-62,x1,World.deck,u-0.8,229,230.93,.hallBase)
        box(-62,-45.67,World.deck,u-0.8,230.93,246,.hallBase)
        box(-19.67,x1,World.deck,u-0.8,230.93,246,.hallBase)
        southConferenceSuite()
        box(x0,-76,World.deck,u-0.8,243,252.1,.hallBase)
        box(-76,-72,World.deck,u-0.8,243,246,.hallBase)
        box(-68,-62,World.deck,u-0.8,243,246,.hallBase)
        box(-11,x1,World.deck,u-0.8,246,252.1,.hallBase)
        rooms(-62, x1, 237.5, 251.6, PlanWalls.s4, y: u, height: 4.67, top: top, mat: .hallBase,
              open:[[-43.76,-19.38,244.04,251.31],[-61.3,-53,236.8,252.3]])
        southYardLink()
        southThreeRooms(top)
        floor(rect(-62, -19, 251.6, z0), y: u, .slab, rail: false)
        // Match the hall surface to the two different threshold lines.
        overlay(rect(-79.5,-62,251.5,z0),.hallFloor,y:u)
        overlay(rect(-62,-19,251.6,z0),.hallFloor,y:u)
        prism(rect(-62, x1, 229, 237.5), u - 0.8, u, .roof)
        let hall = pts(-69, 243, -89, 243, -89, 229.5, -81, 221.5, -75.5, 221.5, -68, 229.5, -69, 229.5)
        overlay(hall, .lobbyFloor)
        rooms(x0, -62, 243, 252.1, PlanWalls.f1, top: World.deck, mat: .hallBase)
        rooms(-69, -62, 229, 243, PlanWalls.f1, top: u - 0.8, mat: .hallBase)
        box(x0, -89, 0, u - 0.8, 229, 237, .hallBase)
        box(x0, -89, 0, u - 0.8, 239.6, 243, .hallBase)
        box(x0, -89, 0, World.deck, 237, 239.6, .hallBase)
        box(x0, -89, World.deck + 2.5, u - 0.8, 237, 239.6, .hallBase)
        sign("南展示棟  South Halls", -91.9, World.deck + 3.1, 238.3, yaw: west, width: 3)
        for (a, b) in [(Float(3.2), World.deck - 0.8), (World.deck + 3.2, u - 0.8)] {
            box(-69.12, -69, a, b, 229.5, 243, .slatWood, solid: false)
            box(-89, -69, a, b, 242.88, 243, .slatWood, solid: false)
        }
        wallZ(x: -89, 229.5, 243, 0, World.deck, .glass)
        wallZ(x: -89, 229.5, 243, World.deck, u, .glass, doors: [Door(238.3, 2.4, 2.4)])
        wallZ(x: -89, 229.5, 243, u, top, .glass, doors: [Door(240, 4.5, 3.2)])
        wall(P2(-89, 229.5), P2(-81, 221.5), 0, World.deck - 0.8, .glass)
        wallX(z: 221.5, -81, -75.5, 0, World.deck - 0.8, .glass, doors: [Door(-78.25, 4, 3.2)])
        wall(P2(-75.5, 221.5), P2(-68, 229.5), 0, World.deck - 0.8, .glass, doors: [Door(5.5, 4, 3.2)])
        let tip = pts(-80.5, 210.9, -62.9, 228.5, -68, 229.5, -75.5, 221.5, -78, 221.5, -78, 210.9)
        floor(tip, y: World.deck, .slab, rail: false)
        overlay(tip, .lobbyFloor, y: World.deck)
        wall(P2(-62.9, 228.5), P2(-80.5, 210.9), World.deck, top, .glass)
        wall(P2(-80.5, 210.9), P2(-87.5, 217), World.deck, top, .glass)
        wall(P2(-87.5, 217), P2(-90.7, 213.6), World.deck, top, .glass)
        wallZ(x: -90.7, 210.9, 213.6, World.deck, top, .glass)
        wallX(z: 210.9, -107.8, -90.7, World.deck + 3.4, top, .glass)
        wall(P2(-107.8, 210.9), P2(-101.5, 227.3), World.deck, World.deck + 3.4, .glass)
        wall(P2(-107.8, 210.9), P2(-100.5, 222.8), 28, top, .wallPanel)
        for y in stride(from: World.deck + 3.4, to: 27, by: 3.8) {
            wall(P2(-107.8, 210.9), P2(-100.5, 222.8), y, y + 2.4, .wallPanel)
            wall(P2(-107.8, 210.9), P2(-100.5, 222.8), y + 2.4, y + 3.8, .glass, t: 0.12)
        }
        wall(P2(-100.5, 222.8), P2(-101.5, 227.3), World.deck + 3.4, top, .glass)
        wallZ(x: -101.5, 227.3, 229.5, World.deck, top, .glass)
        prism(pts(-62.9, 228.5, -80.5, 210.9, -107.8, 210.9, -101.5, 227.3, -103, 229.5, -62, 229.5), top, top + 0.8, .roof)
        wallZ(x: -69, 229.5, 243, u, top, .glass)
        wallZ(x: x0, 243, z0, u, top, .hallWall)
        wallX(z: 243, x0, -89, u, top, .hallWall)
        box(x0, -62, top, top + 0.8, 229, z0, .roof)
        prism(pts(-89, 229.5, -81, 221.5, -75.5, 221.5, -68, 229.5), top, top + 0.8, .roof)
        let k: Float = 0.7071
        func q(_ a: Float, _ b: Float) -> P2 { P2(-70.5 - (a + b) * k, 229.5 + (a - b) * k) }
        func rq(_ a0: Float, _ a1: Float, _ b0: Float, _ b1: Float) -> [P2] { [q(a0, b0), q(a1, b0), q(a1, b1), q(a0, b1)] }
        let mid = World.deck
        escalator(from: q(11.6, 1.6), to: q(1, 1.6), y0: 0, y1: mid)
        floor(rq(-2, 1, 0, 6.3), y: mid, .slab)
        overlay(rq(-2, 1, 0, 6.3), .lobbyFloor, y: mid)
        for piece in [pts(-89, 231.5, -89, 243, -77.5, 243), pts(-89, 235, -89, 229.5, -81, 221.5, -75.5, 221.5),
                      pts(-69, 229.5, -69, 243, -77.5, 243, -80.75, 239.75, -70.5, 229.5)] {
            floor(piece, y: mid, .slab)
            overlay(piece, .lobbyFloor, y: mid)
        }
        area("South Escalator Hall", "南展示棟エスカレーターホール", 1, rect(x0, -62, 221, 243), .south, label: false)
        escalator(from: q(1, 4.7), to: q(14.5, 4.7), y0: mid, y1: u)
        // A single landing follows the two stringers right to the comb.
        // The old square cut at z=237 missed the end of the outer lane.
        let rim = [q(1.2,0),q(1.2,3.2),q(14.5,3.2),q(14.5,6.2),
                   q(1.2,6.2),q(1.2,9.2),q(14.5,9.2),P2(-89,235),
                   P2(-89,243),P2(-73,243),P2(-73,237),P2(-78,237)]
        floor(rim,y:u,.slab,rail:false)
        overlay(rim,.southStone,y:u,t:0.046)
        prism(rim,u-0.85,u-0.8,.southCove,solid:false)
        for i in [0,1,3,4,5,6,9,10,11] {
            let a = rim[i], b = rim[(i+1)%rim.count]
            glazedGuard(a,b,u)
            for (h,depth,mat) in [(Float(0.006),Float(0.13),Mat.steel),(-0.43,0.72,.canopy),(-0.8,0.056,.light)] {
                beams.append(Beam(p0:V3(a.x,u+h,a.y),p1:V3(b.x,u+h,b.y),width:0.094,height:depth,mat:mat))
            }
        }
        floor(rect(x0,-79.5,243,z0),y:u,.slab,rail:false)
        overlay(rect(x0,-79.5,243,z0),.lobbyFloor,y:u)
        floor(rect(-79.5,-62,251.5,z0),y:u,.slab,rail:false)
        // Light strips under the landing, set in parallel to the flights.
        for b:Float in [1.56,7.72] {
            for a:Float in [2.15,5.16,8.17,11.18] {
                prism(rq(a,a+2.12,b-0.098,b+0.098),u-0.885,u-0.85,.light,solid:false)
                prism(rq(a-0.12,a-0.082,b-1.36,b+1.36),u-0.858,u-0.85,.steel,solid:false)
            }
        }
        // Cantilever returns and recessed lamps on the two lower edges.
        for level:Float in [mid,u] {
            for x in stride(from:Float(-87.5),through:-75.5,by:3) {
                if level==mid && x == -78.5 { continue }
                box(x-0.63,x+0.63,level-0.906,level-0.797,241.37,241.51,.light,solid:false)
            }
        }
        for x:Float in [-87.83,-85.15,-82.47] {
            let z = x+320.94
            box(x-0.07,x+0.07,mid-0.84,mid-0.8,z,z+2.19,.light,solid:false)
        }
        // Narrow returns cast shadows on the timber lining. Recesses at
        // the bottom of each run separate it from the stone panels below.
        for (base,cap) in [(Float(3.2),mid-0.8),(mid+3.2,u-0.8)] {
            for x in stride(from:Float(-88.89),to:-69.14,by:0.15) {
                box(x,x+0.03,base,cap,242.822,242.884,.deskOak,solid:false)
            }
            for z in stride(from:Float(229.58),to:242.8,by:0.15) {
                box(-69.18,-69.118,base,cap,z,z+0.03,.deskOak,solid:false)
            }
            box(-89,-69.09,base-0.081,base,242.8,242.95,.dark,solid:false)
            box(-89,-69.09,base,base+0.043,242.785,242.85,.southGlow,solid:false)
            box(-69.2,-69.06,base-0.081,base,229.5,242.86,.dark,solid:false)
            box(-69.21,-69.16,base,base+0.043,229.5,242.86,.southGlow,solid:false)
        }
        // Frame the three openings on the gallery and the lower entrance.
        func portal(_ p:P2,_ axis:P2,_ span:Float,_ base:Float,_ height:Float) {
            func at(_ t:Float,_ h:Float) -> V3 {
                let xy = p+axis*t
                return V3(xy.x,base+h,xy.y)
            }
            let half = span/2
            for s:Float in [-1,1] {
                let c = s*(half+0.045)
                beams.append(Beam(p0:at(c,0),p1:at(c,height),width:0.12,height:0.38,mat:.steel))
            }
            beams.append(Beam(p0:at(-half-0.1,height+0.097),p1:at(half+0.1,height+0.097),
                              width:0.61,height:0.194,mat:.canopy))
            beams.append(Beam(p0:at(-half+0.1,height-0.018),p1:at(half-0.1,height-0.018),
                              width:0.085,height:0.036,mat:.light))
        }
        portal(P2(-78.25,221.5),P2(1,0),4,0,3.2)
        portal(P2(-89,238.3),P2(0,1),2.4,mid,2.4)
        portal(P2(-89,240),P2(0,1),4.5,u,3.2)
        let diagonal = simd_normalize(P2(7.5,8))
        portal(P2(-75.5,221.5)+diagonal*5.5,diagonal,4,0,3.2)
        // Suspend wayfinding parallel to the landing edge.
        func flightBoard(_ a:Float,_ b:Float,_ y:Float,_ anchor:Float,_ title:String,_ yaw:Float) {
            let p = q(a,b), end = q(a+0.068,b)
            prism(rq(a-0.059,a+0.059,b-1.48,b+1.48),y-0.31,y+0.31,.dark,solid:false)
            for t:Float in [-1.21,1.21] {
                let c = q(a,b+t)
                box(c.x-0.017,c.x+0.017,y+0.31,anchor,c.y-0.017,c.y+0.017,.steel,solid:false)
            }
            let face = yaw<0 ? end : 2*p-end
            sign(title,face.x,y,face.y,yaw:yaw,width:2.91,height:0.54)
        }
        flightBoard(14.96,1.6,2.92,mid-0.8,"↑  2F  南展示棟  South Halls",-.pi/4)
        flightBoard(0.12,4.7,mid+3.08,top,"↑  4F  南3・4  South 3–4",3 * .pi/4)
        let reverse = q(0.19,4.7)
        sign("1F  南1・2  South 1–2  →",reverse.x,mid+3.08,reverse.y,yaw: -.pi/4,width:2.91,height:0.54)
        box(-62, -19, top, top + 0.8, 251.5, z0, .roof)
        sign("4F  南3・南4  South 3 · 4  ↑", -80.5, 4, 240.5, yaw: south, width: 5)
        sign("南展示棟  South Halls", -78.25, 4.6, 221.1, yaw: north, width: 5)
        sign("南3・南4  South 3 · 4  →", -88.6, u + 3.6, 240, yaw: east, width: 4)
        sign("主催者事務室  Organizer's Office", -79.6, u + 3, 265, yaw: east, width: 4)
        sign("主催者事務室  Organizer's Office", -79.6, u + 3, 335.6, yaw: east, width: 4)
        sign("主催者事務室  Organizer's Office", -79.6, 3, 265, yaw: east, width: 4)
        sign("主催者事務室  Organizer's Office", -79.6, 3, 335.6, yaw: east, width: 4)
        sign("4F  南3・南4  ↑   1F  南1・南2  ↓", -70, World.deck + 3.4, 228.4, yaw: north, width: 5)
        area("South Escalator Hall", "南展示棟エスカレーターホール", 0, rect(x0, -62, 221, z0), .south, label: false)
        area("South Escalator Hall", "南展示棟エスカレーターホール", 2, rect(x0, -62, 221, z0), .south, label: false)
        box(x0,x1,0,World.deck,z1,397,.hallBase)
        box(x0,-83,World.deck,u-0.8,z1,397,.hallBase)
        box(-20,x1,World.deck,u-0.8,z1,397,.hallBase)
        southEndGalleries()
        box(x0,x1,World.southFifth+3.1,top,z1,397,.hallBase)
        box(-81.4,-80,u-0.8,u+4.4,z1,397,.hallBase)
        box(-19,-18.6,u-0.8,u+4.4,z1,397,.hallBase)
        southUpperRooms()
        southFourRooms()
        southYardParking()
        southYardDrive()
        wallZ(x: x0, z0, z1, 0, World.deck, .hallWall, doors: [Door(279, 10.3, 4.1, truck: true), Door(349, 10.3, 4.1, truck: true)])
        let meetingEntries = southMeetingPairs.map { Door(($0.left+$0.right)/2,3.88,2.56) }
        wallZ(x: x0, z0, z1, World.deck, u, .hallBase, doors: southPortals + meetingEntries + [Door(337.5, 1.4, 2.3)])
        for i in southMeetingPairs.indices { southMeetingPair(i) }
        southConcourse()
        let hallMouths = southUpperBays.map { Door(($0.start+$0.end)/2,$0.end-$0.start,2.62) }
        wallZ(x: x0, z0, z1, u, top, .hallWall,
              doors: hallMouths + [Door(267,1.46,2.24),Door(337.6,1.46,2.24)])
        box(x0, x1, u - 0.8, u, 252.1, z0, .hallBase)
        overlay(rect(-80, -19, 252.1, z0), .hallFloor)
        wallX(z: z0, x0, -79.5, u, top, .hallWall)
        wallX(z: z0, -19, x1, u, top, .hallWall)
        wallZ(x: -79.5, 251.5, z0, u, top, .hallWall)
        wallZ(x: -19, 251.6, z0, u, top, .hallWall)
        wallX(z: z1, x0, x1, 0, u, .hallWall,doors:[Door(-82,1.84,World.deck+2.45)])
        box(-82.93,-81.07,0,World.deck,z1-0.25,z1+0.25,.hallWall)
        wallX(z: z1, x0, x1, u+4.4, top, .hallWall)
        wallZ(x: x1, z0, z1, 0, u, .hallWall, doors: [Door(279, 10.3, 4.1, truck: true), Door(349, 10.3, 4.1, truck: true)])
        let loading = [Door(279.5,7.2,4.6,truck:true),Door(294,7.2,4.6,truck:true),
                       Door(349.9,7.2,4.6,truck:true),Door(364.3,6.8,4.6,truck:true)]
        wallZ(x: x1, z0, z1, u, top, .hallWall, doors: loading)
        southLoadingRoad(loading)
        southRoadElevation(loading)
        wallX(z: zm, x0, x1, 0, u - 0.8, .partition, doors: [Door(-49.5, 60, 12)])
        southLowerOffice(1,first:257.54,last:265.50)
        southLowerOffice(2,first:327.93,last:336.03)
        let mid2 = World.deck
        for (i, (a, b)) in [(z0, zm), (zm, z1)].enumerated() {
            let t: Float = i == 0 ? 0 : 70.6
            let hole: [Float] = [-86.7, -80, 293.2 + t, 304.8 + t]
            rooms(x0, -80, a, b, PlanWalls.f1, top: mid2, mat: .hallBase,
                  open: [[-92, -79, 273.85, 284.15], [-92, -79, 343.85, 354.15], [-87, -78.9, 290.1 + t, 306.6 + t]], shaft: hole)
            rooms(x0, -80, a, b, PlanWalls.s2, y: mid2, height: 3.4, top: u - 0.8, mat: .hallBase,
                  open: [[-87, -78.9, 290.1 + t, 315 + t], [-92.2, -86, 305.5 + t, 314.5 + t]], bare: true)
            box(-88.9, -87.4, mid2, mid2 + 3.4, 303.8 + t, 305.4 + t, .steel)
            sign("EV", -88.15, mid2 + 2.2, 305.44 + t, yaw: south, width: 1)
            for piece in [rect(x0, hole[0], a, b), rect(hole[0], -80, a, hole[2]), rect(hole[0], -80, hole[3], b)] {
                overlay(piece, .lobbyFloor, y: mid2, t: 0.03)
            }
            stairs(from: P2(-84.9, 294 + t), to: P2(-84.9, 304.8 + t), width: 3.2, y0: 0, y1: mid2)
            escalator(from: P2(-79.75, 294.4 + t), to: P2(-79.75, 304.8 + t), y0: 0, y1: mid2, lanes: 1)
            escalator(from: P2(-82.3, 304.8 + t), to: P2(-82.3, 294.4 + t), y0: mid2, y1: 0, lanes: 1)
            let lip = rect(-80, -78.5, 304.8 + t, 318 + t)
            floor(lip, y: mid2, .slab, rail: false)
            overlay(lip, .lobbyFloor, y: mid2, t: 0.03)
            box(-78.6, -78.5, mid2, mid2 + 1.1, 304.8 + t, 318 + t, .glass)
            box(-80, -78.5, mid2, mid2 + 1.1, 318 + t, 318.1 + t, .glass)
            box(-79.1, -78.5, mid2, mid2 + 1.1, 304.7 + t, 304.8 + t, .glass)
            sign("2F  主催者諸室  ↑", -82.3, 3.7, 293 + t, yaw: north, width: 4)
            sign("1F  南\(i + 1)  South \(i + 1)  ↓", -82.3, mid2 + 2.6, 306.4 + t, yaw: south, width: 4)
        }
        area("South Hall 2F Rooms", "南展示棟 2F", 1, rect(x0, -78.5, z0, z1), .south, label: false)
        rooms(-19, x1, z0, z1, PlanWalls.f1, top: u - 0.8, mat: .hallBase,
              open: [[-20, -7.8, 273.7, 284.3], [-20, -7.8, 343.7, 354.3]])
        rooms(x0, -80, z0, z1, PlanWalls.s4, y: u, top: top, mat: .hallBase,
              open: southUpperBays.map { [-92, -79.4, $0.start, $0.inner] } +
                    [ [-92,-87.2,280.59,282.54], [-92,-87.2,351.82,353.35],
                      [-85.26,-84.34,266.74,268.06], [-92,-87.5,266.27,267.73], [-89.8,-87.5,264.8,267.73],
                      [-85.26,-84.34,337.34,338.66], [-92,-87.5,336.87,338.33], [-89.8,-87.5,335.4,338.33] ])
        rooms(-19, x1, z0, z1, PlanWalls.s4, y: u, height: 4.69, top: top, mat: .hallBase,
              open: loading.map { [-20, -7.8, $0.center - $0.width / 2, $0.center + $0.width / 2] })
        wallX(z: zm, x0, x1, u, top, .partition, doors: [Door(-49.5, 60, 13)])

        for (a, b) in [(z0, zm), (zm, z1)] {
            overlay(rect(x0, x1, a, b), .southConcrete)
            floor(rect(x0, x1, a, b), y: u, .slab, rail: false)
            // The two perimeter room strips already supply their own tile finish.
            overlay(rect(-80, -19, a, b), .southConcrete, y: u)
        }
        for (index, cz) in [zm - 34.5, zm + 34.5].enumerated() {
            let bay = SouthBay(cz: cz)
            southBays.append(bay)
            southInterior(bay, number: index + 1)
        }
        box(x0, -84, top - 0.35, top, 253, z1, .roof)
        box(x0 + 0.5, -87.6, top, top + 0.09, 254, z1 - 1, .grass, solid: false)
        for z in stride(from: Float(261), through: 385, by: 17.5) {
            box(-87, -84.4, top, top + 1.65, z - 4, z + 4, .wallPanel, solid: false)
            box(-87.2, -84.2, top + 1.65, top + 1.85, z - 4.2, z + 4.2, .roof, solid: false)
            box(-87.08, -87, top + 0.3, top + 1.5, z - 3.8, z + 3.8, .louvre, solid: false)
        }
        box(-15, x1, top - 0.35, top, 253, z1, .roof)
        for y in [Float(12), u + 13] {
            box(-80, -19, y, y + 1.25, zm - 3.75, zm + 3.75, .wallPanel, solid: false)
        }
        let upperDeck = rect(x1, xe, 229, 399)
        floor(upperDeck, y: u, .slab)
        overlay(upperDeck, .hallFloor, y: u)
        let gallery = rect(-103, x0, 229, z1)
        let voids: [[Float]] = [[242.5, 264.5], [273.4, 299.5], [308.8, 335.1], [344, 370.1], [379.4, z1 - 1.3]]
        slab(-103, x0, 229, z1, holes: voids.map { [-101.7, -96.5, $0[0], $0[1]] }, y: u, top: .lobbyFloor, rail: true)
        let low = World.deck
        let eave: Float = 19.6
        box(-103.3, -103, u - 0.8, u, 229, z1, .steel, solid: false)
        box(-101.9, -101.5, low - 1.4, low + 0.37, 243, z1, .wallPanel, solid: false)
        box(-103.6, -101.6, 9, 10, 229, z1, .canopy, solid: false)
        prism(pts(-102.8, 224, -109.6, 224, -112, 233.6, -112, z1 + 0.6, -102.8, z1 + 0.6), eave, eave + 0.8, .canopy, solid: false)
        box(-102.6, -102.4, eave + 0.8, eave + 1.4, 229, z1, .glass, solid: false)
        box(-102.7, -102.3, eave + 1.4, 26.6, 229, z1, .wallPanel, solid: false)
        box(-102.9, x0, 26.6, 27, 229, z1, .canopy, solid: false)
        wallX(z: 229, -102.5, x0, eave + 0.8, 26.6, .wallPanel, t: 0.3)
        wallX(z: z1, -102.5, x0, eave + 0.8, 26.6, .wallPanel, t: 0.3)
        let glassEnd = z1 - 12
        box(-104.2, -103.3, low + 1.2, eave, glassEnd, z1, .glass, solid: false)
        box(-104.3, -103.2, 9, 10, glassEnd - 0.1, z1 + 0.1, .canopy, solid: false)
        for (tier, y0, first) in [(0, Float(10), Float(232)), (1, 14, 238)] {
            var a = first
            var b = 229 + (tier == 0 ? Float(26) : 13)
            var index = 0
            while a < glassEnd - 1 {
                let e = min(b, glassEnd)
                let out: Float = -105.1 - Float((index + tier) % 2) * 0.35
                let zm = (a + e) / 2, w = e - a - 0.5
                for k in 0..<4 {
                    let f0 = Float(k) / 4, f1 = Float(k + 1) / 4
                    let zk = zm - 0.3 * Float(k)
                    beams.append(Beam(p0: V3(out + (-103.5 - out) * f0, y0 + 3.8 * f0, zk),
                                      p1: V3(out + (-103.5 - out) * f1, y0 + 3.8 * f1, zk), width: w, height: 0.15, mat: .canopy))
                }
                box(out, -103.3, y0 - 0.12, y0, a + 0.25, e - 0.25, .canopy, solid: false)
                a = e
                b += 26
                index += 1
            }
        }
        box(-101.8, -101.64, low + 0.37, u - 0.8, 243, z1, .pierPane)
        for z in stride(from: Float(262), through: z1 - 12, by: 21) {
            box(-100, -93, 27, 30.2, z, z + 7, .wallPanel, solid: false)
            box(-100.05, -99.95, 28, 29.8, z + 1.2, z + 5.8, .glass, solid: false)
        }
        slab(-101.5, x0, 243, z1, holes: [], y: low, top: .southStone,
             rail: true)
        let wrap = pts(-78, 210.9, -107.8, 210.9, -101.5, 227.3, -101.5, 243, x0, 243, x0, 229, -89, 229.5, -81, 221.5, -78, 221.5)
        floor(wrap, y: low, .slab, rail: false)
        overlay(wrap, .southStone, y: low, t: 0.03)
        wallX(z: 210.9, -107.8, -90.7, low, low + 3.4, .glass, doors: [Door(-103.6, 4.6, 2.4)], t: 0.15)
        for c in [P2(-75.7, 218.5), P2(-86.1, 223.7), P2(-81, 214.5)] {
            columns(xs: [c.x], zs: [c.y], low, low + 9.4 + 14.8, size: 0.6, round: true)
        }
        area("South West Deck 2F", "南展示棟 2F デッキ", 1, rect(-101.5, x0, 210.9, 243), .south, label: false)
        area("South Concourse 2F", "南展示棟 2F コンコース", 1, rect(-101.5, x0, 243, z1), .south, label: false)

        let corridor = snapshot()
        let side = rect(-97.8, -87.6, 27, 210.9)
        floor(side, y: low, .slab)
        overlay(rect(-90.7,-87.6,35.4,210.9), .paving, y: low, t: 0.03)
        box(-90.7, -87.6, low + 3.2, low + 3.4, 36, 217, .canopy, solid: false)
        for z in stride(from: Float(36.5), through: 210, by: 8.8) {
            box(-90.7, -90.5, low, low + 3.2, z - 0.1, z + 0.1, .steel, solid: false)
            box(-87.8, -87.6, low, low + 3.2, z - 0.1, z + 0.1, .steel, solid: false)
        }
        // At the turnaround the waterside support line steps back
        // under the deck. Coordinates precede the corridor translation.
        for z in stride(from: Float(210), through: 30, by: -17.6) {
            let outer:Float = z>=68 && z<=105 ? -90.85 : -97.2
            columns(xs:[outer,-88.2],zs:[z],0,low-1.32,size:0.9)
            box(-97.8,-87.6,low-1.32,low-0.8,z-0.54,z+0.54,.concrete,solid:false)
            if outer > -97 {
                beams.append(Beam(p0:V3(outer,low-2.25,z),p1:V3(-96.9,low-1.32,z),
                                  width:0.84,height:0.38,mat:.concrete))
            }
        }
        southWalks()
        let hallway = rect(-97.8, -90.7, 35.4, 210.9)
        overlay(rect(-97.8, -87.8, 9, 35.4), .triPaving, y: low)
        wallZ(x: -87.8, 8.3, 35.4, low, low + 3.4, .wallPanel, t: 0.3)
        wallX(z: 27, -97.8, -87.8, low, low + 3.4, .glass, doors: [Door(-93.6, 4.6, 2.4)], t: 0.15)
        prism(rect(-98.2, -87.6, 27, 35.4), low + 3.4, low + 3.7, .canopy, solid: false)
        southCorridorInterior()
        prism(hallway, low + 3.4, low + 3.7, .canopy, solid: false)
        prism(rect(-97.3, -91.2, 36, 210.4), low + 3.7, low + 3.78, .grass, solid: false)
        prism(rect(-90.7, -87.2, 36, 210.4), low + 3.7, low + 3.8, .wood, solid: false)
        box(-88, -80, low, low + 7, 36, 47.7, .glass, solid: false)
        box(-88.2, -79.8, low + 7, low + 7.3, 35.8, 47.9, .canopy, solid: false)
        wallZ(x: -90.7, 35.4, 210.9, low, low + 3.4, .walkwayPanel, doors: [Door(46.2, 2.6, 2.4), Door(205, 2.6, 2.4)], t: 0.2)
        wallX(z: 35.4, -97.8, -90.7, low, low + 3.4, .glass, doors: [Door(-93.6, 4.6, 2.4)], t: 0.15)
        floor(rect(-87.6, -83.6, 44.7, 47.7), y: low, .slab)
        stairs(from: P2(-85.2, 44.7), to: P2(-85.2, 34.5), width: 3, y0: low, y1: 0)
        sign("南展示棟  South Halls  ↑", -89.15, low + 2.8, 37, yaw: north, width: 3)
        sign("南展示棟  South Halls  ↑", -89.15, low + 2.8, 150, yaw: north, width: 3)
        sign("会議棟・東展示棟  Conference Tower / East Halls  ↑", -89.15, low + 2.8, 209, yaw: south, width: 3)
        area("West–South Connecting Corridor", "南展示棟連絡通路", 1, side, .south, label: false)
        translate(since: corridor, by: P2(-10, 0))
        waterfrontTerrace()
        for i in [1,3] { southGalleryEscalators(voids[i][1]) }
        floor(rect(x0, -89, 229, 243), y: u, .slab, rail: false)
        wallZ(x: -103, 229, z1, u, u + 5, .glass)
        wallX(z: 229, -103, -89, u, u + 5, .glass)
        wallX(z: z1, -103, x0, u, u + 5, .glass, doors: [Door(-96.7, 2.4, 2.4)])
        box(-103.3, x0, u + 5, u + 5.4, 229, z1, .roof, solid: false)
        southPierRoad()
        let piers = spaced(240,z1-6,18,skip:[279,349,310,380],clear:5.7)
        columns(xs:[-92.2],zs:piers+[272.8,285.2,342.8,355.2],0,u-0.8,size:0.8)
        southUpperGallery(voids,end:z1)
        area("South Gallery", "南展示棟 4F 通路", 2, gallery, .south, label: false)
        sign("南1  South 1  →", -70, 3.6, 251.5, yaw: north, width: 5)
        // A portrait hall marker projects through the low 2F washroom
        // slab here. Suspend the horizontal panel below the soffit.
        box(-59.57,-55.43,4.16,4.74,252.3,252.39,.dark,solid:false)
        for x:Float in [-59.18,-55.82] {
            box(x-0.022,x+0.022,4.74,4.84,252.32,252.37,.steel,solid:false)
        }
        sign("南1ホール  South Hall 1",-57.5,4.45,252.284,yaw:north,width:4,height:0.52)



        southGarage()
        area("South 3", "南3", 2, rect(x0, x1, z0, zm), .south)
        area("South 4", "南4", 2, rect(x0, x1, zm, z1), .south)
        let link = rect(-4.2, xe, 399, 444.4)
        floor(link, y: u, .slab)
        overlay(link, .asphalt, y: u)
        columns(xs: [-0.75], zs: [404, 416, 428, 440], 0, u - 0.8, size: 1.2, round: true)
        ramp(from: P2(-4.2, 440.8), to: P2(-94.2, 440.8), width: 7.2, y0: u, y1: 0, mat: .asphalt)
        for x in stride(from: Float(-16), through: -70, by: -18) {
            columns(xs: [x], zs: [440.8], 0, u * (x + 94.2) / 90 - 0.6, size: 1.1, round: true)
        }
        sign("1F  ↓  一方通行  One Way", -1, u + 3, 437, yaw: north, width: 5)
        area("South Truck Ramp", "南3・4 搬出スロープ", 2, link, .south, label: false)
        area("South Truck Yard 4F", "南展示棟 4F 車路", 2, upperDeck, .south, label: false)
        area("South 1", "南1", 0, rect(x0, x1, z0, zm), .south)
        area("South 2", "南2", 0, rect(x0, x1, zm, z1), .south)
        area("South Truck Yard", "南展示棟 搬入車路", 0, rect(x1, xe, 229, 399), .south, label: false)
    }

    // P3 has its own numbering. The pedestrian bridges land on 2F and
    // 5F here, level with South 2F and 4F respectively.
    private func southGarage() {
        let floors = SouthGarage.heights, roof = floors[7]
        let stairsX:[Float] = [-89,-8]
        let lifts = SouthGarage.lifts
        let bounds = SouthGarage.bounds
        for layer in 0...2 { area("South Parking","南棟立体駐車場",layer,bounds,.south,label:false) }
        overlay(bounds,.lotAsphalt,y:0.025,t:0.02)
        func stripe(_ a:P2,_ b:P2,_ y:Float,_ width:Float = 0.1,_ mat:Mat = .lotStripe) {
            ribbons.append(Ribbon(line:[a,b],width:width,y:y+0.064,thickness:0,mat:mat))
        }
        let structural = (0...6).map { -76.8+Float($0)*9.45 }
        for x in structural {
            for z:Float in [397.64,410.96,419.06,428.42] {
                if z<400 && x < -67 { continue }
                let base:Float = z<400 || z>420 ? 0 : floors[1]
                box(x-0.35,x+0.35,base,roof,z-0.35,z+0.35,.concrete)
            }
        }
        for (i,y) in floors.enumerated() {
            let label = SouthGarage.labels[i]
            let ceiling = i<7 ? floors[i+1]-0.8 : y+2.8
            if i>0 {
                var holes:[[Float]] = [[-59.6,-25.3,420,428]]
                for x in stairsX { holes.append([x-1.68,x+1.68,412,419.2]) }
                for x in lifts { holes.append([x-1.25,x+1.25,397.5,400]) }
                slab(-92,-5,397,429,holes:holes,y:y,mat:.concrete)
                let low = floors[i-1]
                let a = P2(-59.6,424), b = P2(-25.3,424)
                rampSolid(a,b,width:8,y0:low,y1:y,hollow:true,conveyor:0,soffit:0.31)
                func incline(_ z:Float,_ offset:Float,_ width:Float,_ height:Float,_ mat:Mat) {
                    beams.append(Beam(p0:V3(a.x,low+offset,z),p1:V3(b.x,y+offset,z),width:width,height:height,mat:mat))
                }
                incline(424,-0.31,8,0.32,.lotAsphalt)
                incline(424,0.018,0.14,0.009,.lotStripe)
                for z:Float in [420.12,427.88] {
                    incline(z,0,0.24,0.21,.concrete)
                    incline(z,0.21,0.24,0.015,.safetyYellow)
                }
                box(-59.6,-25.3,y,y+1.05,419.82,420,.concrete)
                for x in stairsX {
                    let mid = (low+y)/2
                    stairs(from:P2(x-0.83,412),to:P2(x-0.83,417.4),width:1.56,y0:low,y1:mid,hollow:true,soffit:0.28)
                    stairs(from:P2(x+0.83,417.4),to:P2(x+0.83,412),width:1.56,y0:mid,y1:y,hollow:true,soffit:0.28)
                    floor(rect(x-1.68,x+1.68,417.4,419.2),y:mid,.step,thickness:0.28,rail:false)
                    for side:Float in [-1,1] {
                        let t = x+side*1.58
                        let start = side<0 ? low : y
                        beams.append(Beam(p0:V3(t,start+0.86,412),p1:V3(t,mid+0.86,417.4),width:0.058,height:0.065,mat:.rail))
                    }
                }
            }
            for x in stairsX {
                for s:Float in [-1,1] {
                    let t = x+s*1.75
                    box(t-0.07,t+0.07,y,ceiling+0.8,411.92,419.35,.wallPanel)
                }
                box(x-1.8,x+1.8,y,ceiling+0.8,419.2,419.36,.concrete)
                box(x-0.055,x+0.055,y,ceiling+0.8,412,417.2,.steel)
                sign(label,x, y+1.75,419.4,yaw:south,width:1.32,height:0.67)
                if i==7 {
                    box(x-1.85,x+1.85,ceiling,ceiling+0.2,411.5,419.4,.roof)
                    box(x-1.66,x,y,y+1.1,411.9,412,.rail)
                }
            }
            // Two cars face the lobby. Keep the shaft enclosed on every
            // deck, including the side adjacent to the accessible aisle.
            for x in lifts {
                for s:Float in [-1,1] {
                    let t = x+1.29*s
                    box(t-0.055,t+0.055,y,ceiling+0.8,397.37,400.16,.wallPanel)
                }
                box(x-1.35,x+1.35,y,ceiling+0.8,397.35,397.5,.hallBase)
                wallX(z:400.07,x-1.3,x+1.3,y,ceiling,.wallPanel,doors:[Door(x,1.55,2.13)],t:0.14)
                for side:Float in [-1,1] {
                    let t = x+side*0.82
                    box(t-0.04,t+0.04,y,y+2.15,400.14,400.19,.steel,solid:false)
                }
                box(x+0.97,x+1.13,y+0.9,y+1.49,400.14,400.18,.dark,solid:false)
                box(x+1.01,x+1.09,y+1.1,y+1.18,400.18,400.19,.southGlow,solid:false)
            }
            box(-89.04,-88.26,y,ceiling,397.37,400.14,.wallPanel)
            sign("P3 directory "+label,-88.65,y+1.45,400.21,yaw:south,width:0.79,height:1.25)
            if i<7 {
                for x in stride(from:Float(-88),through:-8,by:5.4) {
                    for z:Float in [404.9,409.8,416] where z != 416 || (x > -85 && x < -12) {
                        box(x-0.86,x+0.86,ceiling-0.076,ceiling,z-0.11,z+0.11,.steel,solid:false)
                        box(x-0.79,x+0.79,ceiling-0.096,ceiling-0.076,z-0.08,z+0.08,.southGlow,solid:false)
                    }
                }
            }
            if i==0 {
                for j in 0..<8 {
                    let x = -76.35+Float(j/2)*8.61+Float(j%2)*3.52
                    for side:Float in [-1,1] {
                        let t = x+side*1.76
                        stripe(P2(t,397.8),P2(t,403.9),y)
                    }
                    stripe(P2(x-1.76,397.8),P2(x+1.76,397.8),y)
                    // Painted wheel, seat, back and footrest.
                    var wheel:[P2] = []
                    for k in 0...20 {
                        let a = (Float(k)*13+35)*Float.pi/180
                        wheel.append(P2(x-0.17+0.66*cos(a),401.4+0.66*sin(a)))
                    }
                    ribbons.append(Ribbon(line:wheel,width:0.14,y:0.071,thickness:0,mat:.lotStripe))
                    stripe(P2(x-0.38,399.95),P2(x-0.21,401.15),y,0.16)
                    stripe(P2(x-0.21,401.15),P2(x+0.5,401.15),y,0.16)
                    stripe(P2(x+0.5,401.15),P2(x+0.86,401.94),y,0.16)
                    columns(xs:[x-0.4],zs:[399.76],0.061,0.071,size:0.38,round:true,mat:.lotStripe)
                    if j%2==1 {
                        for k in 0..<9 {
                            let z:Float = 397.96+Float(k)*0.62
                            stripe(P2(x+1.76,z),P2(x+3.28,z+0.68),y)
                        }
                    }
                }
                for x:Float in [-57,-48.4] {
                    for t in [x-2.63,x,x+2.63] { stripe(P2(t,411),P2(t,417),y) }
                }
                box(-76.8,-59.8,0,ceiling,410.8,418.9,.wallPanel)
                box(-44.7,-26,0,ceiling,410.8,418.9,.wallPanel)
                for x:Float in [-72,-64,-40,-32] {
                    box(x-1.1,x+1.1,0,2.48,410.7,410.8,.steel,solid:false)
                }
                for z:Float in [402.7,407.4] {
                    box(-26.5,-16.2,0,0.2,z-0.3,z+0.3,.concrete)
                    box(-21.6,-21,0.2,1.37,z-0.26,z+0.26,.safetyYellow)
                    box(-21.6,-21,0.87,1.23,z-0.29,z+0.29,.dark,solid:false)
                }
            } else {
                for j in 0...(i==7 ? 27 : 28) {
                    let x = -85.1+Float(j)*2.83
                    stripe(P2(x,397.74),P2(x,403.2),y)
                }
                if i==7 {
                    box(-8.5,-5.65,y,y+1.12,397.6,402.8,.steel)
                }
                for x in structural.dropLast() {
                    for j in 0...3 {
                        let t = x+0.54+Float(j)*2.79
                        stripe(P2(t,410.55),P2(t,416.4),y)
                    }
                    stripe(P2(x+0.54,416.4),P2(x+8.91,416.4),y)
                    if i<7 {
                        box(x+0.4,x+9.05,y+0.12,y+1.12,418.74,418.95,.louvre)
                    }
                }
                if i<7 {
                    for x:Float in [-91.5,-5.5] {
                        let inner:Float = x < -50 ? x+5.65 : x-5.65
                        for z:Float in [420.6,423.4,426.2] { stripe(P2(x,z),P2(inner,z),y) }
                    }
                }
                // Straight lanes and half-round ends in the upper circulation loop.
                stripe(P2(-74,406.9),P2(-22,406.9),y)
                for side:Float in [-1,1] {
                    let x:Float = side<0 ? -74 : -22
                    var turn:[P2] = []
                    for j in 0...28 {
                        let a = Float(j)*Float.pi/28
                        turn.append(P2(x+side*8.55*sin(a),415.45-8.55*cos(a)))
                    }
                    ribbons.append(Ribbon(line:turn,width:0.11,y:y+0.064,thickness:0,mat:.lotStripe))
                    stripe(P2(x,424),P2(side<0 ? -59.6 : -25.3,424),y)
                }
            }
            for x:Float in [-69,-31] {
                for side:Float in [-1,1] {
                    let z:Float = 406.9-side*1.65
                    stripe(P2(x-side*1.45,z),P2(x+side*1.45,z),y,0.18)
                    for t:Float in [-1,1] { stripe(P2(x+side*1.4,z),P2(x+side*0.42,z+t*0.48),y,0.16) }
                }
            }
        }
        for x in lifts {
            addElevator(center:P2(x,398.75),door:P2(x,400),stops:floors,half:1.25)
            elevators.last?.parkingCar = true
        }
        box(-92,-85.5,roof+2.8,roof+3.06,397.2,401,.roof)
        // Guard the two ends where there is no continuing grade.
        box(-59.79,-59.6,roof,roof+1.12,420,428,.concrete)
        box(-25.3,-25.11,0,floors[1]-0.8,420,428,.concrete)
        // Open strips above the louvres, with the floor bands visible at each storey.
        for (i,y) in floors.enumerated() {
            let top = i==7 ? y+1.2 : floors[i+1]-0.8
            let openings = i==1 || i==4
            wallZ(x:-91.91,397,429,y,top,.louvre,doors:openings ? [Door(404,2.5,2.24)] : [],t:0.18)
            wallZ(x:-5.09,397,429,y,top,.louvre,doors:i==0 ? [Door(405,11.4,4.2)] : [],t:0.18)
            for z:Float in [397.1,428.9] {
                box(-92,-5,y,min(top,y+1.17),z-0.1,z+0.1,.louvre)
                if i<7 {
                    box(-92,-5,top-0.38,top,z-0.1,z+0.1,.louvre)
                    box(-92,-5,y+1.28,y+1.35,z-0.04,z+0.04,.rail,solid:false)
                }
            }
            if i>0 {
                for x:Float in [-92,-5] {
                    box(x-0.24,x+0.24,y-0.82,y+0.08,397,429,.steel,solid:false)
                }
            }
        }
        for x in stride(from:Float(-92),through:-5,by:8.7) {
            box(x-0.23,x+0.23,0,roof+1.22,428.92,429.21,.wallPanel)
        }
        for i in [1,4] {
            let y = floors[i]
            floor(rect(-101.5,-92,391,407),y:y,.slab,rail:false)
            overlay(rect(-101.5,-92,391,407),.lobbyFloor,y:y)
            wallZ(x:-101.48,391,407,y,y+3.14,.glass,t:0.15)
            wallX(z:407,-101.5,-92,y,y+3.14,.glass,t:0.15)
            // The South 4 stair already owns this wall and its 5F access door.
            if i==1 { wallZ(x:-92,391,397,y,y+3.14,.wallPanel,t:0.16) }
            box(-101.6,-92,y+3.14,y+3.42,391,407,.canopy)
            area("P3 Connection","南棟立体駐車場 連絡口",World.level(forHeight:y),rect(-101.5,-92,391,407),.south,label:false)
            sign(i==1 ? "南1·2   South 1–2  →" : "南3·4   South 3–4  →",-92.18,y+2.68,404,yaw:west,width:4.4,height:0.55)
            sign("P3  駐車場  Parking  "+SouthGarage.labels[i],-96.55,y+2.72,406.88,yaw:north,width:4.7,height:0.54)
            for x:Float in [-99.4,-94.4] {
                for z:Float in [394,399,404] { box(x-0.13,x+0.13,y+3.07,y+3.14,z-1.1,z+1.1,.southGlow,solid:false) }
            }
        }
        sign("P3  南棟立体駐車場  Parking",-92.26,5,417,yaw:west,width:8)
    }


    // West 2 and the waterfront, registered to the 44 m loading-door grid.
    private func westWaterfrontYard() {
        let yard = pts(-97.6,44,-82,44,-82,196.5,-12,196.5,-12,214,-97.6,214)
        overlay(yard,.terminalRoad,y:0.064,t:0.012)
        area("West 2 Loading Yard","西2ホール搬入ヤード",0,yard,.west,label:false)
        func line(_ points:[P2],_ y:Float = 0.09,_ width:Float = 0.12) {
            ribbons.append(Ribbon(line:points,width:width,y:y,thickness:0,mat:.lotStripe))
        }
        func arc(_ x:Float,_ z:Float,_ r:Float,_ start:Float,_ end:Float,_ count:Int) -> [P2] {
            (0...count).map { i in
                let theta = (start+(end-start)*Float(i)/Float(count))*Float.pi/180
                return P2(x+r*cos(theta),z+r*sin(theta))
            }
        }
        // Raised returns are separated by the three full-width entries.
        for (a,b) in [(Float(60),Float(81.6)),(89,125.6),(133,169.3),(176.7,205)] {
            var kerb = arc(-88.5,a+1.9,1.9,270,180,8)
            kerb += arc(-88.5,b-1.9,1.9,180,90,8)
            kerb += [P2(-82.32,b),P2(-82.32,a)]
            prism(kerb,0,0.19,.concrete)
            overlay(kerb,.paving,y:0.19,t:0.012)
        }
        for z:Float in [63.6,72.4,80.2,91.2,98.5,107.3,116.1,123.5,135.2,142.5,151.3,160.1,167.5,179.2,188,196.8,205.6] {
            box(-89.8,-86.6,0,6.68,z-0.39,z+0.39,.concrete)
            box(-89.91,-86.55,0,0.54,z-0.44,z+0.44,.dark)
            for h:Float in [0.77,1.17] {
                box(-89.825,-86.58,h,h+0.15,z-0.4,z+0.4,.safetyYellow,solid:false)
            }
            box(-92,-82,6.68,7,z-0.42,z+0.42,.steel,solid:false)
            box(-91.68,-90.09,6.6,6.68,z-0.14,z+0.14,.southGlow,solid:false)
        }
        box(-92,-82,7,7.3,59.5,206,.canopy,solid:false)
        box(-92.05,-91.82,6.84,7.37,59.5,206,.rail,solid:false)
        for z in stride(from:Float(48),to:195,by:5.5) {
            line([P2(-93.4,z),P2(-93.4,z+2.7)])
        }
        line(arc(-84.4,199.2,9,180,90,18))
        for x in stride(from:Float(-83),to:-15,by:5.5) {
            line([P2(x,208.2),P2(x+2.7,208.2)])
        }
        // Short enclosures under the moving walk occupy alternate bays.
        for z:Float in [109.8,127.4,145,162.6,180.2,197.8] {
            let x:Float = z<120 ? -100.8 : -102
            box(x,-97.55,0,4.78,z-4.9,z+4.9,.wallPanel)
            box(-97.55,-97.46,0.19,2.74,z-1.14,z+1.14,.steel,solid:false)
            for i in 0..<11 {
                let h = 0.45+Float(i)*0.18
                box(-97.46,-97.41,h,h+0.066,z-1,z+1,.dark,solid:false)
            }
        }
        // The planted turnaround sits on a separate road outside the link.
        let cx:Float = -118.6, cz:Float = 87.3
        func circle(_ radius:Float) -> [P2] { Array(arc(cx,cz,radius,0,360,72).dropLast()) }
        let road = pts(-126.4,0,-108.5,0,-110.4,32,-110.9,53,-109.2,65,-102,81.3,
                       -135.2,81.3,-128.4,65,-126.5,53,-126.7,34)
        overlay(road,.terminalRoad,y:0.067,t:0.012)
        overlay(circle(16.64),.terminalRoad,y:0.08,t:0.009)
        area("Waterfront Turnaround","海側ロータリー",0,circle(16.64),.west,label:false)
        area("Waterfront Approach","海側車路",0,road,.west,label:false)
        prism(circle(6.86),0,0.23,.concrete)
        overlay(circle(6.54),.grass,y:0.23,t:0.03)
        line(arc(cx,cz,16.27,-22,202,54),0.105)
        // Connect the two flared edges and keep the centre marking on
        // the approach clear of the circulating lane.
        line([P2(-126,0),P2(-126.3,34),P2(-126.1,53),P2(-128,65),P2(-133.68,81.2)],0.105)
        line([P2(-108.9,0),P2(-110.8,32),P2(-111.3,53),P2(-109.6,65),P2(-103.52,81.2)],0.105)
        for border in [
            pts(-134.3,0,-126.5,0,-126.8,34,-126.6,53,-128.55,65,-134.3,77),
            pts(-108.4,0,-106,0,-106,71,-109.05,65,-110.8,53,-110.3,32)
        ] {
            prism(border,0,0.17,.concrete)
            overlay(border,.grass,y:0.17,t:0.024)
        }
        line(arc(cx,cz,7.35,0,360,72),0.105)
        for i in 0..<18 {
            let angle = Float(i)*20
            line(arc(cx,cz,11.7,angle,angle+9,3),0.105)
        }
        for z in stride(from:Float(1),through:62,by:5.5) {
            let x = -117.45-z*0.021
            line([P2(x,z),P2(x-0.052,z+2.5)])
        }
        for p in [P2(cx,cz),P2(cx-3.7,cz-1.9),P2(cx+3.1,cz-2.9),P2(cx+1.1,cz+3.8)] {
            trees.append(p)
        }
        for s:Float in [-1,1] {
            for z in stride(from:Float(9),through:56,by:11.5) {
                let x = cx+s*11.45-1.65
                trees.append(P2(x,z))
                columns(xs:[x],zs:[z+4.8],0,4.95,size:0.15,round:true,mat:.steel)
                box(x-0.28,x+0.28,4.95,5.12,z+4.52,z+5.08,.southGlow,solid:false)
            }
        }
    }

    // Parking beneath the 2F concourse faces the inner lane. The outer
    // service road follows the length of the screened parking row.
    private func southPierRoad() {
        let road = rect(-109.3,-91.52,214,401)
        area("South Pier Road","南展示棟 海側車路",0,road,.south,label:false)
        overlay(road,.terminalRoad,y:0.081,t:0.013)
        func stripe(_ x:Float,_ z:Float,_ x1:Float,_ z1:Float,_ mat:Mat = .lotStripe) {
            ribbons.append(Ribbon(line:[P2(x,z),P2(x1,z1)],width:0.1,y:0.106,thickness:0,mat:mat))
        }
        for z in stride(from:Float(221),through:381,by:18) {
            stripe(-106.95,z,-106.95,z+15)
        }
        // Register the five parking groups to the centre partition.
        // Each has three banks of three bays with two pier strips.
        let centres = (0..<5).map { 322+Float($0-2)*35.3 }
        let top = World.deck-0.8
        let first = centres[0]-30.25
        let last = centres[4]+4.04
        box(-103.3,-102.92,0,0.4,first,last,.concrete)
        box(-103.31,-101.5,top-0.18,top,first,last,.wallPanel,solid:false)
        stripe(-96.94,first,-96.94,last)
        for c in centres {
            let start = c-30.25
            for group in 0..<3 {
                let a = start+Float(group)*8.825
                for i in 0...3 {
                    let z = a+Float(i)*2.52
                    stripe(-102.92,z,-97.29,z)
                    if i==3 { continue }
                    for t:Float in [0.61,1.91] {
                        box(-102.13,-101.91,0.09,0.25,z+t-0.25,z+t+0.25,.concrete)
                        box(-101.91,-101.90,0.14,0.205,z+t-0.08,z+t+0.08,.lotStripe,solid:false)
                    }
                }
                if group==2 { continue }
                let p = a+8.19
                box(-99.86,-98.92,0,top,p-0.47,p+0.47,.concrete)
                box(-99.9,-98.88,0,0.49,p-0.51,p+0.51,.dark,solid:false)
                for y:Float in [0.77,1.1] {
                    box(-99.885,-98.895,y,y+0.119,p-0.495,p+0.495,.safetyYellow,solid:false)
                }
                box(-103.25,-91.67,4.37,top,p-0.24,p+0.24,.concrete,solid:false)
            }
            // Louver blades are separate from their rails so daylight and
            // the trees on the pier remain visible through the screen.
            let end = c-3.79
            // Use one collision volume for the closely spaced blades.
            solids.append(Solid(pts:rect(-103.24,-102.92,start,end),y0:0.4,y1:top))
            for z in spaced(start,end,2.39) {
                box(-103.23,-103.05,0.4,top,z-0.047,z+0.047,.steel,solid:false)
            }
            for y in spaced(0.47,4.46,0.355) {
                box(-103.06,-102.92,y,y+0.15,start,end,.wallPanel,solid:false)
                box(-103.24,-102.92,y+0.15,y+0.18,start,end,.steel,solid:false)
            }
            // The road face steps back between the paired square returns.
            box(-103.27,-99.8,0,top,c-3.79,c+3.79,.yardPanel)
            for s:Float in [-1,1] {
                let z = c+s*3.48
                box(-100.3,-98.96,0,top,z-0.41,z+0.41,.wallPanel)
                box(-100.36,-98.9,0,0.44,z-0.47,z+0.47,.concrete,solid:false)
            }
            box(-99.8,-99.66,0.12,0.42,c-3.08,c+3.08,.concrete,solid:false)
            box(-99.8,-99.7,3.06,4.13,c-2.91,c+2.91,.southSlot,solid:false)
            box(-103.33,-103.27,0.44,top,c-3.79,c+3.79,.yardRibs,solid:false)
            box(-103.27,-91.67,4.37,top,c-0.24,c+0.24,.concrete,solid:false)
            for z in spaced(start+1,c+2.75,4.1) {
                box(-95.7,-94.05,4.30,4.36,z-0.144,z+0.144,.steel,solid:false)
                box(-95.61,-94.14,4.28,4.30,z-0.104,z+0.104,.light,solid:false)
                box(-94.98,-94.86,4.36,top,z-0.047,z+0.047,.steel,solid:false)
            }
        }
        for (i,z) in [Float(279),349].enumerated() {
            let label = "南\(i+1)-B"
            // The drawings give a 10.6 m rough opening and 10.3 m
            // usable span between the two 150 mm guide assemblies.
            box(-91.77,-79.94,0.063,0.096,z-5.15,z+5.15,.hallFloor,solid:false)
            box(-91.91,-91.76,4.1,4.36,z-5.3,z+5.3,.steel,solid:false)
            box(-91.8,-80,4.19,4.34,z-5.15,z+5.15,.ceiling,solid:false)
            box(-79.98,-79.81,4.1,4.37,z-5.15,z+5.15,.steel,solid:false)
            for s:Float in [-1,1] {
                let edge = z+s*5.15, p = edge+s*0.075
                box(-91.76,-80,0,4.19,p-0.075,p+0.075,.yardPanel)
                for x:Float in [-91.84,-79.94] {
                    box(x-0.105,x+0.105,0,4.35,p-0.075,p+0.075,.steel)
                }
                let guardZ = edge+s*0.44
                columns(xs:[-92.76],zs:[guardZ],0.1,1.04,size:0.17,round:true,mat:.red)
                columns(xs:[-92.76],zs:[guardZ],0.86,0.955,size:0.18,round:true,mat:.rescueWhite)
                stripe(-93.44,edge,-80.02,edge,.rescueOrange)
                for x:Float in [-89.86,-86.1,-82.34] {
                    let t = edge-s*1.26
                    box(x-0.17,x+0.17,4.15,4.19,t-0.17,t+0.17,.light,solid:false)
                }
                let pier = z+s*6.2
                sign(label,-92.63,3.19,pier,yaw:west,width:0.78,height:0.37)
                sign("H 4.1 m",-92.63,2.78,pier,yaw:west,width:0.78,height:0.29)
            }
            stripe(-93.44,z-5.15,-93.44,z+5.15,.rescueOrange)
            for i in 0..<8 {
                let p = z-5.15+Float(i)*1.29
                stripe(-93.44,p,-91.91,p+1.16,.rescueOrange)
            }
            sign(label,-79.72,4.61,z,yaw:east,width:2.56,height:0.41)
        }
    }



    // Register the 1F plan's straight quay with the turning circle and
    // South Hall loading facade. Positive z runs toward the port.
    private func pierPark() {
        let edge:Float = -139.62
        let promenade = rect(-140,-116,104,405)
        area("Ariake West Pier Park","有明西ふ頭公園",0,promenade,.outdoor,label:false)
        area("Quayside Walk","海沿いの遊歩道",0,rect(-140,-135,-8,104),.outdoor,label:false)
        overlay(rect(-140,-115,104,405),.parkPavers,y:0.062,t:0.014)
        box(-140.1,-139.24,-0.55,0.14,-8,405,.concrete)
        // Single collision strip and a continuous handrail over narrow pickets.
        solids.append(Solid(pts:rect(edge-0.09,edge+0.09,-8,405),y0:0,y1:1.26))
        for h:Float in [0.23,1.05,1.21] {
            box(edge-0.041,edge+0.041,h,h+0.052,-8,405,.dark,solid:false)
        }
        for i in 0...172 {
            let z = -8+Float(i)*413/172
            box(edge-0.062,edge+0.062,0.14,1.28,z-0.062,z+0.062,.dark,solid:false)
            if i==172 { break }
            for j in 1..<16 {
                let t = z+Float(j)*413/(172*16)
                box(edge-0.014,edge+0.014,0.256,1.06,t-0.013,t+0.013,.dark,solid:false)
            }
            if i%21==9 {
                // Segmented orange life rings with white bindings.
                func ring(_ index:Int) -> V3 {
                    let a = Float(index)*Float.pi/12
                    return V3(edge+0.125,0.67+0.304*sin(a),z+0.304*cos(a))
                }
                for j in 0..<24 {
                    beams.append(Beam(p0:ring(j),p1:ring(j+1),width:0.104,height:0.104,mat:j%6==0 ? .rescueWhite : .rescueOrange))
                }
            }
        }
        // Warm aggregate panels and grey cross bands on the fishing walk.
        for i in 0..<60 {
            let z = Float(i)*5+104
            if z>208 && z<250 { continue }
            for (a,b) in [(Float(-139.12),Float(-135.06)),(-134.42,-133.22)] {
                overlay(rect(a,b,z+0.38,z+4.62),.parkSand,y:0.077,t:0.009)
            }
        }
        func bed(_ p:[P2]) {
            prism(p,0.06,0.21,.concrete)
            overlay(p,.grass,y:0.21,t:0.027)
        }
        // Two diagonal paths meet the paved square at the turn in the gallery.
        bed(pts(-132.6,124,-123.1,124,-132.6,201))
        bed(pts(-120.2,132,-118.2,132,-118.2,208,-129.9,208))
        bed(pts(-132.6,255,-132.6,368,-129.4,368,-123.6,255))
        bed(pts(-120.5,263,-126.1,368,-118.1,368,-118.1,263))
        for i in 0..<10 {
            let z:Float = 130+Float(i)*7.7
            trees.append(P2(-131+max(0,3-Float(i)*0.53),z))
            trees.append(P2(-119.3,z+1.4))
        }
        for i in 0..<14 {
            let z:Float = 259+Float(i)*7.9
            trees.append(P2(-128.1-Float(i)*0.21,z))
            trees.append(P2(-119.5,z+2))
        }
        for z in stride(from:Float(112),through:398,by:22) {
            columns(xs:[-132.92],zs:[z],0,4.66,size:0.12,round:true,mat:.dark)
            columns(xs:[-132.92],zs:[z],0,0.48,size:0.24,round:true,mat:.dark)
            box(-133.51,-132.85,4.53,4.69,z-0.14,z+0.14,.dark,solid:false)
            box(-133.46,-133,4.49,4.53,z-0.12,z+0.12,.southGlow,solid:false)
        }
        // Timber piles step down toward the South Halls. Short log seats
        // are staggered on the land side, leaving both through paths open.
        for (i,h) in [Float(3.28),2.91,2.04,1.28].enumerated() {
            let z:Float = 221+Float(i)*2.95
            columns(xs:[-132],zs:[z],0,h,size:0.53,round:true,mat:.pierTimber)
            for j in 0..<3 {
                let x = -130.4+Float(j)*1.77
                let y:Float = 0.38+Float((i+j)%3)*0.11
                columns(xs:[x],zs:[z+Float((i+j)%2)*0.82],0,y,size:0.5,round:true,mat:.pierTimber)
            }
        }
        // Northern facilities block. Keep services closed and the paved
        // cross path to the turning circle open.
        box(-126.4,-122,0,3.7,113.6,122.1,.wallPanel)
        box(-126.98,-121.42,3.7,4,113,122.7,.steel,solid:false)
        for z:Float in [115.6,120.1] {
            box(-126.46,-126.4,0.08,2.32,z-0.62,z+0.62,.dark,solid:false)
            sign("トイレ  WC",-126.51,2.66,z,yaw:west,width:2.3,height:0.48)
        }
        // Open gabled timber shelter with staggered slats, deck and benches.
        overlay(rect(-132.6,-122.4,377.5,395.5),.roofTimber,y:0.08,t:0.042)
        for x:Float in [-132,-123] {
            for z:Float in [378,382,386,390,394] {
                box(x-0.13,x+0.13,0,3.12,z-0.13,z+0.13,.pierTimber)
            }
            box(x-0.14,x+0.14,2.96,3.2,377.6,394.4,.pierTimber,solid:false)
            for z:Float in [380,384,388,392] {
                let cx:Float = x < -127 ? x+0.74 : x-0.74
                for t in [z-0.9,z+0.9] {
                    box(cx-0.21,cx+0.21,0.12,0.5,t-0.086,t+0.086,.dark)
                }
                for i in 0..<5 {
                    let a = cx-0.285+Float(i)*0.12
                    box(a,a+0.104,0.5,0.57,z-1.38,z+1.38,.wood)
                }
                box(cx+0.27,cx+0.34,0.56,0.93,z-1.38,z+1.38,.wood)
            }
            for i in 0...64 {
                let z:Float = 378+Float(i)*0.25
                beams.append(Beam(p0:V3(x,3.19,z),p1:V3(-127.5,4.74,z),width:0.15,height:0.12,mat:.pierTimber))
            }
        }
        box(-127.66,-127.34,4.51,4.76,377.75,394.25,.pierTimber,solid:false)
    }


    // Register the 1F yard and the West 4F apron on the three loading
    // openings. Their 44 m centres fix the scale of both support rows.
    private func buildLink() {
        let road = World.upper
        let stations:[Float] = [59,67.7,79.5,91.2,103,111.7,123.5,135.2,147,155.7,167.5,179.2,191,199.7,202.5]
        let apron = pts(98.6,59,117.5,59,117.5,179.3,131.65,179.3,131.65,190.6,
                        123.6,190.6,117.5,192.2,117.5,215,98.6,215)
        floor(apron,y:road,.slab,rail:false)
        overlay(apron,.asphalt,y:road)
        floor(rect(-63,98.6,203,215),y:road,.slab)
        overlay(rect(-63,98.6,203,215),.asphalt,y:road)
        overlay(rect(-38,98.6,196.5,203),.asphalt,y:road)
        area("West 4F Truck Road","西展示棟 4F 車路",2,apron,.west,label:false)
        area("West 4F Truck Road","西展示棟 4F 車路",2,rect(-63,98.6,203,215),.west,label:false)
        area("West 1 Loading Yard","西1ホール搬入ヤード",0,rect(11.6,117.5,196.5,221.2),.west,label:false)
        overlay(rect(11.6,117.5,196.5,221.2),.terminalRoad,y:0.032,t:0.014)
        func post(_ x:Float,_ z:Float) {
            columns(xs:[x],zs:[z],0,road-0.8,size:1.47,round:true)
            columns(xs:[x],zs:[z],0,0.44,size:1.53,round:true,mat:.dark)
            for y:Float in [0.79,1.14] {
                columns(xs:[x],zs:[z],y,y+0.12,size:1.49,round:true,mat:.safetyYellow)
            }
        }
        // The second row turns the corner beyond the D and E doors.
        for x:Float in [-57,-45.3,-33.6,-21.9,-10.2,4.5,13.3,25,36.7,48.5,57.1,68.8,80.5,89.3,100.9,103.85,116.95] {
            post(x,214.2)
            if x < -38 { post(x,203.8) }
            box(x-0.46,x+0.46,road-1.72,road-0.8,x < -38 ? 203 : 201.7,215,.concrete,solid:false)
        }
        for z in stations {
            for x:Float in [103.85,116.95] { post(x,z) }
            box(99,117.5,road-1.72,road-0.8,z-0.46,z+0.46,.concrete,solid:false)
            for x:Float in [106.3,114.5] {
                box(x-0.84,x+0.84,road-1.81,road-1.72,z-0.15,z+0.15,.rail,solid:false)
                box(x-0.76,x+0.76,road-1.84,road-1.81,z-0.12,z+0.12,.southGlow,solid:false)
            }
        }
        for x:Float in [103.85,116.95] {
            box(x-0.43,x+0.43,road-1.43,road-0.8,59,215,.concrete,solid:false)
        }
        func parapet(_ a:P2,_ b:P2) {
            wall(a,b,road-0.8,road+1.04,.wallPanel,t:0.25)
            wall(a,b,road+1.04,road+1.13,.rail,t:0.29)
        }
        for i in [0,1,3,4,5,6,7] { parapet(apron[i],apron[i+1]) }
        parapet(P2(98.6,59),P2(98.6,59.5))
        // Paired ramp lanes meet the apron through a short transverse
        // landing. Maintain clearance below the slope over the parking.
        let lo:Float = 43.4, hi:Float = 179.3, x0:Float = 123.25, x1:Float = 131.65
        func height(_ z:Float) -> Float { (z-lo)*road/(hi-lo) }
        func slope(_ x:Float,_ a:Float,_ b:Float,_ offset:Float,_ w:Float,_ h:Float,_ m:Mat) {
            beams.append(Beam(p0:V3(x,height(a)+offset,a),p1:V3(x,height(b)+offset,b),width:w,height:h,mat:m))
        }
        let mid = (x0+x1)*0.5
        let surface = rampSolid(P2(mid,lo),P2(mid,hi),width:x1-x0,y0:0,y1:road,hollow:true,conveyor:0,soffit:0.92)
        namedRamps.append((surface, Area(name:"West Truck Ramp",jp:"西展示棟 車路スロープ",
                                         level:0,pts:surface.pts,zone:.west,floorOverride:"1F ↔ 4F")))
        slope(mid,lo,hi,-0.92,x1-x0,0.86,.concrete)
        slope(mid,lo,hi,-0.06,x1-x0,0.078,.asphalt)
        for x in [x0,x1] {
            slope(x,lo,hi,-0.92,0.27,1.98,.wallPanel)
            slope(x,lo,hi,1.06,0.32,0.09,.rail)
            let inside:Float = x==x0 ? 0.45 : -0.45
            slope(x+inside,lo,hi,0.024,0.13,0.006,.lotStripe)
            rampSolid(P2(x,lo),P2(x,hi),width:0.27,y0:1.15,y1:road+1.15,hollow:true,conveyor:0,soffit:2.07)
        }
        for z in stride(from:lo+1,through:hi-3,by:5.4) {
            slope(mid,z,z+2.45,0.025,0.115,0.006,.lotStripe)
        }
        for z in stations where z>=91 && z<hi {
            let h = height(z)-0.92
            for x:Float in [123.78,131.12] {
                box(x-0.49,x+0.49,0,h-0.5,z-0.49,z+0.49,.concrete)
            }
            box(x0,x1,h-0.62,h+0.06,z-0.52,z+0.52,.concrete,solid:false)
        }
        for z:Float in [62.98,106.95,150.98] {
            box(117.65,121.38,0,3.34,z-2.85,z+2.85,.wallPanel)
            box(117.54,121.49,3.34,3.58,z-2.98,z+2.98,.roof,solid:false)
            box(117.56,117.65,0.06,2.46,z-0.75,z+0.75,.steel,solid:false)
            for j in 0..<9 {
                let h = 0.41+Float(j)*0.18
                box(117.52,117.56,h,h+0.08,z-0.58,z+0.58,.dark,solid:false)
            }
        }
        // Groups of stalls lie between piers. The last three groups run
        // under the raised ramp, with a clear aisle on its inner side.
        func paint(_ a:P2,_ b:P2,_ y:Float) {
            ribbons.append(Ribbon(line:[a,b],width:0.104,y:y,thickness:0,mat:.lotStripe))
        }
        for (x,start,n) in [(Float(117.62),Float(71.05),3),(117.62,80.31,4),
                            (125.12,92.08,4),(125.12,112.56,4),(125.12,124.34,4),
                            (117.62,191.91,2)] {
            let back = x+5.22
            paint(P2(back,start),P2(back,start+Float(n)*2.5),0.056)
            for i in 0...n {
                let z = start+Float(i)*2.5
                paint(P2(x,z),P2(back,z),0.056)
                if i<n {
                    let c = z+1.25
                    paint(P2(x+2.57,c-0.36),P2(x+2.57,c+0.36),0.056)
                    box(back-0.86,back-0.71,0.046,0.18,c-0.77,c+0.77,.concrete)
                }
            }
        }
        for start:Float in [15,26.9,38.6,50.4,59.2,70.8,82.45,105.65] {
            paint(P2(start,220.6),P2(start+9.6,220.6),0.056)
            for i in 0...4 {
                let x = start+2.4*Float(i)
                paint(P2(x,215.4),P2(x,220.6),0.056)
                if i<4 { box(x+0.45,x+1.95,0.046,0.18,219.8,219.95,.concrete) }
            }
        }
        // Orient the same exterior frame and bay markings on both walls.
        func loadingBay(_ bay:String,_ centre:Float,_ y:Float,end:Bool = false,reverse:Bool = false) {
            let face:Float = end ? 196.5 : (reverse ? -82 : 98.6)
            func point(_ depth:Float,_ offset:Float) -> P2 {
                end ? P2(centre+offset,face+depth) : P2(face+(reverse ? -depth : depth),centre+offset)
            }
            func panel(_ a:Float,_ b:Float,_ h:Float,_ k:Float,_ l:Float,_ r:Float,_ m:Mat,solid:Bool = false) {
                let p = point(a,l), q = point(b,r)
                box(min(p.x,q.x),max(p.x,q.x),y+h,y+k,p.y,q.y,m,solid:solid)
            }
            for offset:Float in [-3.84,3.84] {
                paint(point(0.3,offset),point(7.9,offset),y+0.072)
                panel(0.27,0.56,0,4.14,offset-0.14,offset+0.14,.steel,solid:true)
                for j in 0..<4 {
                    let h = 0.37+Float(j)*0.4
                    panel(0.56,0.58,h,h+0.21,offset-0.14,offset+0.14,.safetyYellow)
                }
            }
            let head:Float = reverse ? 4.82 : (y>0 && !end ? 5.38 : 6.71)
            panel(0.24,0.46,head-0.46,head+0.46,-2.33,2.33,.dark)
            let p = point(0.475,0)
            sign("西  West  "+bay,p.x,y+head,p.y,yaw:end ? south : (reverse ? west : east),width:4.57,height:0.89)
        }
        for (i,z) in [Float(85.3),129.3,173].enumerated() {
            loadingBay(["1-A","1-B","1-C"][i],z,0)
            loadingBay(["2-E","2-D","2-C"][i],z,0,reverse:true)
            loadingBay(["3-B","3-A","4-A"][i],z,road)
        }
        loadingBay("2-A",-13.8,0,end:true)
        loadingBay("2-B",-58.4,0,end:true)
        loadingBay("1-D",75,0,end:true)
        loadingBay("1-E",30.4,0,end:true)
        loadingBay("4-B",75,road,end:true)
        loadingBay("4-C",30.6,road,end:true)
        loadingBay("4-D",-13.7,road,end:true)
    }

    // Paired travelators stop at each crossing, leaving a clear path to the
    // stairs and escalators. Positions here precede the East building transform.
    // Guide sign manual p.10. Hang the three cases from the first lattice girder.
    private func galleriaGate(_ x:Float, _ z:Float) {
        let y = World.deck+4.3
        func casing(_ depth:Float,_ half:Float,_ offset:Float,_ mat:Mat) {
            box(x-depth/eastScale,x+depth/eastScale,y-0.95,y+0.95,z+offset-half,z+offset+half,mat,solid:false)
        }
        casing(0.18,1.85,0,.steel)
        for h:Float in [-1,1] {
            box(x-0.115,x+0.115,y+h-0.05,y+h+0.05,z-4.7,z+4.7,.rail,solid:false)
            for offset:Float in [1.76,4.39] {
                let u = z+h*offset
                beams.append(Beam(p0:V3(x,y+1,u),p1:V3(x,18.8,u),width:0.046,height:0.046,mat:.portalRod))
                box(x-0.08,x+0.08,y+1,y+1.18,u-0.08,u+0.08,.steel,solid:false)
            }
            let u = z+h*3.275
            casing(0.135,1.425,h*3.275,.dark)
            sign(h<0 ? "東 6・5・4" : "東 3・2・1",x-0.15/eastScale,y,u,yaw:west,width:2.69,height:1.74)
            sign(h<0 ? "↗ 西展示棟  West Halls" : "↗ 会議棟  Conference Tower",x+0.15/eastScale,y,u,yaw:east,width:2.69,height:1.74)
            sign("東京ビッグサイト  Tokyo Big Sight",x+h*0.193/eastScale,y,z,yaw:h<0 ? west : east,width:3.62,height:1.82)
        }
    }

    private func galleriaRun(_ a: Float, _ b: Float) {
        let d = World.deck
        // Pale stone runs to the end of the newel, inside the longer
        // recessed landing plates. The two strips share one inlay pitch.
        let apron:Float = 2.52/eastScale, nose:Float = 1.53/eastScale
        let axis:Float = -3.825
        let left = a-nose, right = b+nose
        box(left,right,d+0.061,d+0.076,axis-1.61,axis+1.61,.galleryAisle,solid:false)
        let repeats = Int(((right-left)*eastScale/0.68).rounded())
        let pitch = (right-left)/Float(repeats)
        for i in 0..<repeats {
            let x = left+(Float(i)+0.5)*pitch
            for side:Float in [-1,1] {
                let z = axis+side*1.07
                box(x-0.036/eastScale,x+0.036/eastScale,d+0.076,d+0.078,z-0.21,z+0.21,.galleryStripe,solid:false)
            }
        }
        // Orange guide visible beside East 2, looking toward the bridge.
        if a==351.5 {
            box(left,right,d+0.076,d+0.078,axis+0.645,axis+0.683,.galleryGuide,solid:false)
        }
        for end in [left,right] {
            box(end-0.012,end+0.012,d+0.076,d+0.078,axis-1.61,axis+1.61,.pierFrame,solid:false)
        }
        for z: Float in [-1.4,-6.25] {
            let forward = z > -4
            escalator(from:P2(forward ? a : b,z),to:P2(forward ? b : a,z),y0:d,y1:d,lanes:1)
            for (x,dir) in [(a,Float(-1)),(b,Float(1))] {
                let edge = x+dir*apron
                let l = min(x,edge), r = max(x,edge)
                box(l,r,d+0.06,d+0.079,z-0.84,z+0.84,.pierFrame,solid:false)
                box(l+0.025,r-0.025,d+0.079,d+0.084,z-0.81,z+0.81,.galleryLanding,solid:false)
                for off:Float in [0.13,1.29] {
                    let seam = x+dir*off/eastScale
                    box(seam-0.009,seam+0.009,d+0.084,d+0.087,z-0.8,z+0.8,.dark,solid:false)
                }
                // Ribbed plate meets the moving pallet at the brass comb.
                let comb = x+dir*0.047
                box(comb-0.051,comb+0.051,d+0.074,d+0.088,z-0.523,z+0.523,.safetyYellow,solid:false)
                for hand:Float in [-1,1] {
                    let u = z+hand*0.665, tip = x+dir*nose
                    let rubber = x+dir*1.30/eastScale
                    // End cap and dark throat under the returning handrail.
                    box(tip-0.018,tip+0.018,d+0.084,d+0.23,u-0.124,u+0.124,.bridgeMetal,solid:false)
                    box(rubber-0.17,rubber+0.17,d+0.131,d+0.218,u-0.071,u+0.071,.dark,solid:false)
                    let endFace = tip+dir*0.02
                    box(endFace-0.004,endFace+0.004,d+0.153,d+0.199,u-0.067,u+0.067,.dark,solid:false)
                    for dz:Float in [-0.091,0.091] {
                        box(endFace-0.005,endFace+0.005,d+0.117,d+0.131,u+dz-0.007,u+dz+0.007,.rail,solid:false)
                    }
                    let marker = x-dir*0.34
                    let skirt = u-hand*0.143
                    box(marker-0.042,marker+0.042,d+0.124,d+0.171,skirt-0.009,skirt+0.009,.dark,solid:false)
                    box(marker-0.022,marker+0.022,d+0.132,d+0.163,skirt-0.011,skirt+0.011,.galleryGuide,solid:false)
                    let decal = x+dir*1.10/eastScale
                    let pane = u-hand*0.022
                    beams.append(Beam(p0:V3(decal,d+0.788,pane),p1:V3(decal-dir*0.19/eastScale,d+0.788,pane),
                                      width:0.126,height:0.126,mat:.galleryDecal))
                }
            }
            for side: Float in [-1,1] {
                let u = z + side*0.665
                let reach:Float = 1.71/eastScale
                solids.append(Solid(pts:rect(a-reach,b+reach,u-0.063,u+0.063),y0:d,y1:d+1.03))
                box(left,right,d+0.082,d+0.208,u-0.14,u+0.14,.pierFrame,solid:false)
                // Inclined sheet returns from each skirt to the glass shoe.
                for s:Float in [-1,1] {
                    let mid = (a+b)/2
                    beams.append(Beam(p0:V3(mid,d+0.202,u+s*0.14),p1:V3(mid,d+0.265,u+s*0.033),
                                      width:(right-left)*eastScale,height:0.015,mat:.rail))
                }
                box(left,right,d+0.205,d+0.278,u-0.034,u+0.034,.bridgeMetal,solid:false)
            }
        }
        // The underside seen from 1F has four coffer bays between
        // piers. Stop the lining where the transverse bridges begin.
        let bays = Int(((b-a)*eastScale*4/EastGalleriaGrid.bay).rounded())
        let step = (b-a)/Float(bays)
        box(a,b,d-1.15,d-0.79,-6.81,-0.79,.ceiling,solid:false)
        for i in 0..<bays {
            let l = a+Float(i)*step, r = l+step, cx = (l+r)/2
            box(l,l+0.22,d-1.39,d-1.14,-6.8,-0.8,.canopy,solid:false)
            for edge:Float in [-6.17,-1.43] {
                box(l+0.22,r,d-1.26,d-1.14,edge-0.34,edge+0.34,.canopy,solid:false)
                let ring = (0..<12).map { j -> P2 in
                    let angle = Float(j)*Float.pi/6
                    return P2(cos(angle)/eastScale,sin(angle))
                }
                let center = P2(cx+0.11,edge)
                prism(ring.map { center+$0*0.118 },d-1.28,d-1.25,.dark,solid:false)
                prism(ring.map { center+$0*0.077 },d-1.29,d-1.27,.light,solid:false)
            }
            for s:Float in [-1,1] {
                beams.append(Beam(p0:V3(l+0.27,d-1.16,-3.8+s*1.98),
                                  p1:V3(r-0.05,d-1.16,-3.8-s*1.98),width:0.022,height:0.022,mat:.rail))
            }
        }
        // White fascia under the travelators, visible from the lower level.
        for (z,side) in [(Float(-7.3),Float(-1)),(-0.3,1)] {
            box(a,b,d-0.88,d-0.12,z-0.05,z+0.05,.wallPanel,solid:false)
            // Split the fascia into replaceable panels with a sloping soffit.
            // scaleX maps beam endpoints only. Width across the incline
            // runs along X, so apply the plan scale to that dimension here.
            let count = Int(ceil((b-a)*eastScale/1.8))
            let inset = z-side*0.47
            box(a,b,d-1.38,d-0.8,inset-0.02,inset+0.02,.wallPanel,solid:false)
            for k in 0..<count {
                let l = a+(b-a)*Float(k)/Float(count)+0.009
                let r = a+(b-a)*Float(k+1)/Float(count)-0.009
                let face = z+side*0.08
                box(l,r,d-0.48,d-0.19,face-0.024,face+0.024,.canopy,solid:false)
                box(l,r,d-0.88,d-0.5,face-0.015,face+0.015,.canopy,solid:false)
                beams.append(Beam(p0:V3((l+r)/2,d-0.92,face),
                                  p1:V3((l+r)/2,d-1.38,z-side*0.47),
                                  width:(r-l)*eastScale,height:0.045,mat:.canopy))
            }
            box(a,b,d-0.18,d-0.12,z-0.073,z+0.073,.rail,solid:false)
            beams.append(Beam(p0:V3(a,d-0.83,z),p1:V3(b,d-0.83,z),width:0.21,height:0.08,mat:.rail))
            let tray = z-side*0.65
            box(a,b,d-1.38,d-1.32,tray-0.19,tray+0.19,.canopy,solid:false)
        }
    }

    private func galleriaCrossing(_ x: Float) {
        let d = World.deck
        overlay(rect(x-3.22,x+3.22,-7.3,-0.3),.galleryStone,y:d+0.061,t:0.008)
        // The diagonal bands bound a dark central diamond. Clip the
        // outside ends to the stone and keep them below the apron rims.
        let axis:Float = -3.825
        let length = Float(3.22)*eastScale
        for sx:Float in [-1,1] {
            for sz:Float in [-1,1] {
                let reach:Float = sz>0 ? 3.525 : 3.475
                func p(_ a:Float,_ b:Float)->P2 { P2(x+sx*a/eastScale,axis+sz*b) }
                let near:Float = 0.59, far:Float = 1.10
                let band = [p(-length,near-length),p(reach-near,reach),
                            p(reach-far,reach),p(-length,far-length)]
                overlay(band,.galleryMarble,y:d+0.069,t:sz==sx ? 0.003 : 0.005)
            }
        }
        let radius:Float = 0.59
        overlay([P2(x-radius/eastScale,axis),P2(x,axis-radius),P2(x+radius/eastScale,axis),P2(x,axis+radius)],
                .galleryStripe,y:d+0.069,t:0.004)
    }

    // Looking from the Galleria, two black panels meet in a shallow V
    // above the open well. They are supported from the beam behind them.
    private func eastHallMarker(_ n:Int, _ x:Float, _ s:Float) {
        let axis:Float = s > 0 ? 8.2 : -15.3
        // The dashed triangle in E_E1_c is about 3.6 m wide on the
        // 9 m grid. The media core underside is marked FL + 3,000.
        let z = axis-s*1.72, spread:Float = 2.4/sqrt(Float(2))
        let bottom:Float = 3, top:Float = 10.95
        let lip = axis+s*0.4, edge:Float = s > 0 ? 11.4 : -19
        // The perforated fascia continues from the media core over
        // both entrances. The west end at East 1 meets the stair bay.
        let left = x - (n == 1 ? 8.75 : 13.17), right = x+13.17
        let balcony = rect(left,right,lip,edge)
        floor(balcony,y:World.deck,.slab)
        overlay(balcony,.lobbyFloor,y:World.deck)
        let back:Float = s > 0 ? 13.4 : -21
        for hand:Float in [-1,1] {
            let start = x+hand*3.85, end = hand<0 ? left : right
            let face = lip-s*0.27
            let count = Int((abs(end-start)*eastScale/2.3).rounded())
            let step = (end-start)/Float(count)
            // Full-height mullioned glass over the vent strip. The pane
            // occupies the outside guard line, so no open rail crosses it.
            let pane = lip-s*0.15
            box(start,end,5.6,9.37,pane-0.035,pane+0.035,.galleryLobbyGlass)
            box(start,end,5.57,5.78,lip+s*0.03,face,.wallPanel,solid:false)
            for j in 0...(count*2) {
                let u = start+step*Float(j)*0.5
                box(u-0.029,u+0.029,5.77,9.37,lip,face,.rail,solid:false)
            }
            box(start,end,4.86,5.53,lip,face,.canopy,solid:false)
            for y:Float in [4.83,5.55] {
                box(start,end,y-0.026,y+0.026,lip,face-s*0.018,.eastSteel,solid:false)
            }
            box(start,end,4.71,4.81,lip,back,.wallPanel,solid:false)
            box(start,end,9.37,9.64,lip,back,.ceiling,solid:false)
            for j in 0..<count {
                let a = start+step*Float(j), center = a+step/2
                box(a-0.009,a+0.009,4.88,5.51,face,face-s*0.01,.steel,solid:false)
                for offset:Float in [-0.33,0.33] {
                    let p = V3(center+offset,5.19,face)
                    beams.append(Beam(p0:p,p1:p-V3(0,0,s*0.052),width:0.237,height:0.237,mat:.shopVent))
                }
                for y:Float in [4.71,9.37] {
                    let z = lip+s*(y<5 ? 1.58 : 0.74)
                    box(center-0.11,center+0.11,y-0.022,y,z-0.11,z+0.11,.eastSteel,solid:false)
                    box(center-0.075,center+0.075,y-0.032,y-0.021,z-0.075,z+0.075,.light,solid:false)
                }
            }
        }
        box(x-3.85,x+3.85,8.07,9.65,lip-0.09,lip+0.09,.ceiling,solid:false)
        for hand:Float in [-1,1] {
            let a = x+hand*3.83, face = lip-s*0.11
            for y:Float in [8.08,9.62] {
                beams.append(Beam(p0:V3(x,y,face),p1:V3(a,17.7-y,face),width:0.028,height:0.023,mat:.steel))
            }
        }
        for hand:Float in [-1,1] {
            let a = P2(x+hand*0.075, z-s*spread)
            let b = P2(a.x+hand*spread/eastScale,z)
            mediaFace("Galleria 東\(n)",campaign:n <= 3 ? "Design Market" : "Bay Studio",
                      center:(a+b)/2,yaw:atan2(hand,-s),base:bottom,top:top,
                      insertY:7.42,short:false,xScale:eastScale)
            for p in [a,b] {
                box(p.x-0.037,p.x+0.037,bottom,top,p.y-0.037,p.y+0.037,.steel,solid:false)
            }
            let post = b.x-hand*0.23
            for y:Float in [4.98,9.12] {
                beams.append(Beam(p0:V3(post,y,z),p1:V3(post,y,lip),width:0.14,height:0.19,mat:.dark))
                beams.append(Beam(p0:V3(post,y,z),p1:V3(b.x,y,z),width:0.09,height:0.12,mat:.dark))
                beams.append(Beam(p0:V3(post,y,z),p1:V3(x,y,a.y+s*0.34),width:0.12,height:0.12,mat:.dark))
            }
            for k in 0..<6 {
                let y = 5+Float(k)*0.69
                beams.append(Beam(p0:V3(x,y,a.y+s*0.34),p1:V3(post,y+0.69,z),width:0.075,height:0.075,mat:.dark))
            }
        }
    }

    private func eastDeskGroup(_ cx:Float,_ cz:Float,_ y:Float) {
        func part(_ a:Float,_ b:Float,_ l:Float,_ r:Float,_ low:Float,_ high:Float,_ mat:Mat,solid:Bool=false) {
            box(cx+a/eastScale,cx+b/eastScale,y+low,y+high,cz+l,cz+r,mat,solid:solid)
        }
        part(-1.36,1.36,-1.36,1.36,0.074,0.082,.columnShade)
        for half:Float in [-1,1] {
            part(-0.9,0.9,half*0.006,half*0.47,0.74,0.79,.ceiling,solid:true)
            part(-0.9,0.9,half*0.006,half*0.47,0.725,0.74,.rail)
        }
        for j: Float in [-1,1] {
            let a = 0.72*j
            part(a-0.035,a+0.035,-0.35,0.35,0.08,0.13,.rail)
            part(a-0.035,a+0.035,-0.04,0.04,0.13,0.74,.rail)
            for k:Float in [-1,1] {
                let b = 0.43*k, c = 0.72*j
                part(b-0.39,b+0.39,c-0.38,c+0.38,0.074,0.082,.columnShade)
                part(b-0.21,b+0.21,c-0.21,c+0.21,0.47,0.53,.seat)
                part(b-0.21,b+0.21,c+j*0.19,c+j*0.24,0.53,0.91,.seat)
                for lane:Float in [-0.17,0.17] {
                    for foot: Float in [-0.17,0.17] {
                        part(b+lane-0.018,b+lane+0.018,c+foot-0.018,c+foot+0.018,0.075,0.47,.rail)
                    }
                }
            }
        }
    }

    // East 2F plan, in the same unscaled x coordinates as PlanWalls.f2.
    // Each run stops at the stair core. Zero denotes the dressing room.
    private func eastSuites(_ side: Float, _ front: Float) -> [[Float]] {
        var cuts: [[Float]] = []
        func run(_ hall:Int, _ grid:[Float], _ schedule:[(Int,Float)]) {
            let a = grid.first!, b = grid.last!
            let near = front-side*0.7, far = front+side*7.88
            cuts.append([a,b,min(near,far),max(near,far)])
            for (i,room) in schedule.enumerated() {
                eastSuite(hall,room.0,room.1,grid[i],grid[i+1],side,front)
            }
        }
        if side > 0 {
            run(1,[258.8,267.6,276],[(2,66),(3,63)])
            run(1,[285.6,294,302.7],[(4,63),(0,62)])
            run(2,[347,355.6,364],[(2,63),(3,63)])
            run(2,[373.5,381.9,390.7],[(4,63),(0,62)])
            run(3,[435,443.5,451.9],[(1,63),(2,63)])
            run(3,[461.5,469.9,478.7,487.4],[(3,63),(4,62),(0,66)])
        } else {
            run(4,[294,302.7,311.5,319.9],[(0,38),(1,62),(2,63)])
            run(4,[329.5,338,346.4],[(3,63),(4,63)])
            run(5,[390.7,399.5,407.9],[(0,62),(2,63)])
            run(5,[417.5,425.9,434.3],[(3,63),(4,63)])
            run(6,[478.7,487.5,495.7],[(0,62),(2,63)])
            run(6,[505.5,514,523.1],[(3,63),(4,68)])
        }
        return cuts
    }

    private func eastSuite(_ hall:Int,_ number:Int,_ sqm:Float,_ lo:Float,_ hi:Float,
                           _ side:Float,_ front:Float) {
        let d = World.deck, changing = number == 0
        let w = (hi-lo)*eastScale-0.18, depth = sqm/w
        // Local coordinates start against the hall, matching the light grid
        // and the reflected fixtures in the ground-floor offices.
        func x(_ u:Float) -> Float { (lo+hi)/2+side*(u-w/2)/eastScale }
        func z(_ v:Float) -> Float { front+side*(0.14+depth-v) }
        func part(_ a:Float,_ b:Float,_ l:Float,_ r:Float,_ y:Float,_ h:Float,_ mat:Mat,solid:Bool=false) {
            box(x(a),x(b),d+y,d+h,z(l),z(r),mat,solid:solid)
        }
        let plan = rect(x(0),x(w),z(0),z(depth))
        let name = changing ? "Dressing Room" : "Meeting Room \(number)"
        let label = changing ? "休憩更衣室" : "商談室 (\(number))"
        area("East \(hall) "+name,"東\(hall) "+label,1,plan,.east,label:false)
        overlay(plan,.officeFloor,y:d+0.061,t:0.01)
        let door:Float = number.isMultiple(of:2) ? w-1.43 : 1.43
        wallX(z:front+side*0.07,lo+0.02,hi-0.02,d,d+3.7,.officeWall,
              doors:[Door(x(door),1.55/eastScale,2.23)],t:0.14)
        part(0,w,-0.14,0,0,3.7,.officeWall,solid:true)
        for u:Float in [0,w] {
            let s:Float = u == 0 ? 1 : -1
            part(u-s*0.09,u,-0.14,depth,0,3.7,.officeWall,solid:true)
            part(u,u+s*0.025,0,depth,0.07,0.16,.bridgeMetal)
            part(u,u+s*0.03,0,depth,0.93,0.965,.steel)
        }
        for offset:Float in [-0.8,0.8] {
            let u = door+offset
            part(u-0.035,u+0.035,depth-0.025,depth+0.175,0,2.28,.rail)
        }
        part(door-0.84,door+0.84,depth-0.025,depth+0.175,2.23,2.29,.rail)
        sign("東\(hall) "+label+"  "+name,x(door),d+2.61,front-side*0.05,
             yaw:side > 0 ? north : south,width:2.72)

        // Blinds cover two narrow hall-facing lights in the venue panoramas.
        for u in [w*0.26,w*0.74] {
            part(u-0.33,u+0.33,0,0.075,0.53,2.55,.rail)
            part(u-0.26,u+0.26,0.075,0.085,0.6,2.48,.bridgeMetal)
            for i in 0..<23 {
                let h = 0.62+Float(i)*0.08
                part(u-0.26,u+0.26,0.085,0.11,h,h+0.026,.steel)
            }
        }
        let h:Float = 2.82
        overlay(plan,.ceiling,y:d+h,t:0.1)
        for u in stride(from:Float(1.25),to:w-0.7,by:2.5) {
            for v in stride(from:Float(1.15),to:depth-0.4,by:2.35) {
                part(u-0.67,u+0.67,v-0.2,v+0.2,h-0.04,h,.steel)
                part(u-0.62,u+0.62,v-0.16,v+0.16,h-0.05,h-0.04,.light)
            }
        }
        for offset in -3...3 {
            let v = 2.32+Float(offset)*0.05
            part(w/2-0.55,w/2+0.55,v,v+0.022,h-0.01,h,.dark)
        }
        if changing {
            for i in 0..<6 {
                let u = 0.38+Float(i)*0.61
                part(u-0.3,u+0.3,depth-0.55,depth,0.08,2.01,.bridgeMetal,solid:true)
                part(u-0.28,u+0.28,depth-0.57,depth-0.55,0.16,1.97,.steel)
                part(u+0.17,u+0.22,depth-0.61,depth-0.57,0.94,1.09,.dark)
            }
            part(0,0.05,0.64,1.56,0.31,2.15,.rail)
            part(0.05,0.065,0.69,1.51,0.36,2.1,.pierPane)
        }
        // Folding screens parked on casters and outlet plates along the dado.
        if !changing {
            for j in 0..<3 {
                let a = 0.13+Float(j)*0.13
                part(a,a+0.085,0.62,1.64,0.2,2.08,.rail,solid:true)
                part(a+0.085,a+0.098,0.66,1.6,0.24,2.04,.bridgeMetal)
                for v:Float in [0.76,1.5] {
                    part(a-0.026,a+0.12,v-0.045,v+0.045,0.13,0.2,.steel)
                    part(a,a+0.06,v-0.04,v+0.04,0.07,0.13,.dark)
                }
            }
        }
        for u in [w*0.15,w*0.52,w*0.84] {
            part(u-0.1,u+0.1,0,0.02,0.32,0.44,.steel)
            for offset:Float in [-0.044,0.044] {
                part(u+offset-0.018,u+offset+0.018,0.02,0.025,0.36,0.4,.dark)
            }
        }
        // The published panoramas include both furnished and cleared rooms.
        if number != 3 {
            for u in [w*0.29,w*0.71] {
                eastDeskGroup(x(u),z(depth*0.36),d)
                if !changing { eastDeskGroup(x(u),z(depth*0.7),d) }
            }
        }
    }

    // The 1F lobby and 2F service rooms share a narrow return stair.
    // The gap beside the stair is the sign enclosure on the hall plans.
    private func eastLobbyCore(_ hall:Int, _ cx:Float, _ side:Float, _ front:Float) -> [Float] {
        let d = World.deck, pitch = d/4
        let face:Float = 1.93, rear:Float = 7.48
        let start:Float = 3.33, finish:Float = 6.08
        let half:Float = 1.42
        func z(_ depth:Float) -> Float { front+side*depth }
        let z0 = min(z(face),z(rear)), z1 = max(z(face),z(rear))
        let yaw = side > 0 ? north : south
        let footprint = rect(cx-half,cx+half,z0,z1)
        for level in 0...1 {
            area("East \(hall) Stairs","東\(hall) 階段",level,footprint,.east,label:false)
        }
        // One opening onto the vestibule per floor. Keep the wall solid at
        // the intermediate landing, where the flights pass the entry again.
        let door = Door(cx,1.28,2.23)
        for y in [Float(0),d] {
            wallX(z:z(face),cx-half,cx+half,y,y == 0 ? d : d+3.7,.officeWall,doors:[door],t:0.14)
            for s:Float in [-1,1] {
                let x = cx+0.68*s
                box(x-0.04,x+0.04,y,y+2.31,z(face-0.1),z(face+0.1),.steel,solid:false)
            }
            box(cx-0.72,cx+0.72,y+2.23,y+2.31,z(face-0.1),z(face+0.1),.steel,solid:false)
            let label = y == 0 ? "2F  商談室  Meeting Rooms" : "1F  東\(hall)  East \(hall)"
            sign(label,cx,y+2.58,z(face-0.1),yaw:yaw,width:2.53)
            sign(y == 0 ? "1F" : "2F",cx,y+2.46,z(face+0.1),yaw:side > 0 ? south : north,width:0.78)
        }
        wallX(z:z(rear),cx-half,cx+half,0,d+3.7,.officeWall,t:0.15)
        for s:Float in [-1,1] {
            wallZ(x:cx+s*half,z0,z1,0,d+3.7,.officeWall,t:0.14)
        }
        let panel = cx-side*half
        box(panel,panel-side*2.35,0,d+3.7,z(face),z(rear),.wallPanel)
        // Split the central newel wall short of both turning platforms.
        box(cx-0.055,cx+0.055,0,d+2.55,z(start),z(finish),.officeWall)
        for i in 0..<4 {
            let outbound = i.isMultiple(of:2)
            let x = cx+(outbound ? -side : side)*0.7
            let a = z(outbound ? start : finish), b = z(outbound ? finish : start)
            let bottom = Float(i)*pitch, top = bottom+pitch
            stairs(from:P2(x,a),to:P2(x,b),width:1.28,y0:bottom,y1:top,hollow:true,soffit:0.4)
            let end = z(outbound ? rear : face)
            let landing = rect(cx-half,cx+half,b,end)
            floor(landing,y:top,.slab,thickness:0.2,rail:false)
            overlay(landing,.terrazzo,y:top,t:0.012)
            if i > 0 {
                let mid = (b+end)/2
                box(cx-0.63,cx+0.63,top-0.27,top-0.2,mid-0.14,mid+0.14,.steel,solid:false)
                box(cx-0.58,cx+0.58,top-0.28,top-0.27,mid-0.11,mid+0.11,.light,solid:false)
            }
        }
        for depth:Float in [2.6,4.7,6.75] {
            box(cx-0.64,cx+0.64,d+3.56,d+3.65,z(depth)-0.16,z(depth)+0.16,.light,solid:false)
        }
        sign("東\(hall)  2F ↑",cx,3.02,z(rear-0.1),yaw:yaw,width:1.6)
        sign("東\(hall)  1F ↓",cx,5.78,z(rear-0.1),yaw:yaw,width:1.6)
        return [cx-half,cx+half,z0,z1]
    }

    // The venue guide establishes the order and side of each shop. Fit the
    // frontage into the existing service strip, retaining the rear partitions.
    private func galleryShops(_ side: Float, _ front: Float, _ back: Float, _ start: Float) {
        let d = World.deck
        // The 2F plan places each dining room between partition lines
        // about 25 grid metres apart. Row counts are tables per wing.
        let shops:[(Float,String,String,[Int])] = side > 0
            ? [(324.8,"Harbor Kitchen","港キッチン",[14,14,10]),
               (412.7,"Market Diner","市場食堂",[18,18,13])]
            : [(281.2,"Pocket Mart","ポケットマート ガレリア店",[]),
               (368.7,"GALLERY CAFÉ","ギャラリーカフェ",[14,14,10]),
               (456.65,"Curry & Curry","カレー＆カレー",[12,12,9])]
        let rear = front+side*7.58
        var cuts: [[Float]] = shops.map { x,_,_,rows in
            let w:Float = rows.isEmpty ? 3.34 : 12.55
            return [x-w,x+w,min(front-side*0.7,rear),max(front-side*0.7,rear)]
        }
        cuts += eastSuites(side,front)
        let centers: [Float] = side > 0 ? [281.75,369.75,457.75] : [323.75,411.75,499.6]
        let shafts = centers.enumerated().map {
            eastLobbyCore((side > 0 ? 1 : 4)+$0.offset,$0.element,side,front)
        }
        for cx in centers {
            cuts.append([cx-2,cx+2,min(front-side*0.7,front+side*7.62),max(front-side*0.7,front+side*7.62)])
        }
        let low = min(front,back), high = max(front,back)
        slab(start,541,low,high,holes:shafts,y:d,top:.lobbyFloor)
        rooms(start,541,low,high,PlanWalls.f2,y:d,height:3.7,top:10.5,open:cuts,bare:true)
        overlay(rect(start,541,low,high),.ceiling,y:d+3.65,t:0.04)
        for shop in shops {
            let (x,title,jp,rows) = shop
            let store = rows.isEmpty, galleryCafe = title == "GALLERY CAFÉ"
            let curry = title.contains("Curry & Curry"), bay = title.contains("Harbor Kitchen")
            let half:Float = store ? 3.3 : 12.5
            let door:Float = store ? x+1.64 : x
            let face = front-side*0.12
            let yaw = side > 0 ? north : south
            let trim:Mat = store ? .steel : curry ? .dark : .wood
            let top:Mat = galleryCafe ? .wood : curry ? .ivory : .stageMaple
            // u follows the shopfront, v runs from the windows to the back.
            func part(_ u:Float,_ v:Float,_ w:Float,_ depth:Float,_ y:Float,_ h:Float,_ m:Mat,_ solid:Bool = false) {
                let z = front+side*v
                box(x+u-w/2,x+u+w/2,d+y,d+y+h,z-depth/2,z+depth/2,m,solid:solid)
            }
            let floor = rect(x-half,x+half,face,rear)
            area(title,jp,1,floor,.east,label:false)
            overlay(floor,store ? .terrazzo : .galleryDining,y:d+0.061,t:0.008)
            wallX(z:face,x-half,x+half,d,d+3.6,.clearPane,doors:[Door(door,2.55,2.8)],t:0.09)
            wallX(z:rear,x-half,x+half,d,d+3.7,store ? .wallPanel : .slatWood,t:0.12)
            for s:Float in [-1,1] {
                wallZ(x:x+s*half,min(face,rear),max(face,rear),d,d+3.7,.wallPanel,t:0.12)
                let jamb = door+s*1.32
                part(jamb-x,-0.12,0.12,0.22,0,2.82,trim)
                let edge = x+s*half
                let n = max(1,Int(round(abs(edge-jamb)/1.6)))
                for k in 0..<n {
                    let u = edge+(jamb-edge)*Float(k)/Float(n)-x
                    part(u,-0.12,0.08,0.18,0,2.82,trim)
                }
                for y:Float in [0.09,2.36] {
                    part((edge+jamb)/2-x,-0.12,abs(edge-jamb),0.19,y,0.085,trim)
                }
            }
            part(0,-0.12,2*half,0.42,2.8,0.88,store ? .canopy : .dark)
            if store {
                part(0,-0.34,2*half,0.03,3.51,0.15,.cedar)
                part(0,-0.34,2*half,0.03,2.81,0.09,.wood)
            }
            sign(title,x,d+3.21,front-side*0.37,yaw:yaw,width:store ? 3.9 : 8.6,height:store ? 0.62 : 0.83)
            for u in stride(from:-half+0.8,to:half,by:1.6) {
                for v:Float in [1.05,3.8,6.6] {
                    part(u,v,store ? 1.24 : 0.21,0.21,3.59,0.06,.fabricLight)
                }
            }
            if store {
                for v:Float in [1.24,3.3,5.4,7.08] {
                    let wide = v > 7
                    let w:Float = wide ? 6.1 : 2.46
                    let u:Float = wide ? 0 : -0.83
                    part(u,v,w,0.64,0,wide ? 2.12 : 1.38,.shopStock,true)
                    for k in 0...(wide ? 6 : 4) {
                        part(u,v,w+0.04,0.72,0.1+Float(k)*0.32,0.044,.canopy)
                    }
                }
                for hand:Float in [-1,1] {
                    let u = hand*2.96
                    let v:Float = hand < 0 ? 3.65 : 2.4
                    let length:Float = hand < 0 ? 6.1 : 3.62
                    part(u,v,0.48,length,0.08,2.13,.shopStock,true)
                    for k in 0...6 {
                        part(u,v,0.56,length,0.1+Float(k)*0.347,0.04,.canopy)
                    }
                    part(u,v,0.59,length,2.23,0.16,.fabricLight)
                }
                part(2.51,5.41,1.08,1.65,0,0.98,.teal,true)
                part(2.51,5.41,1.12,1.7,0.98,0.06,.canopy)
                part(2.44,5.27,0.41,0.23,1.04,0.36,.dark)
                continue
            }
            // A clear centre aisle leads to the serving hatch. The rear
            // dining rows finish on either side of the kitchen enclosure.
            let kitchen:Float = rows[2] == 13 ? 3.2 : 4.7
            part(0,6.53,kitchen*2,1.94,0,1.01,trim,true)
            part(0,6.53,kitchen*2+0.1,2.1,1.01,0.07,.canopy)
            part(0,6.53,kitchen*2,1.94,2.28,1.37,.slatWood)
            for s:Float in [-1,1] {
                part(s*kitchen,6.53,0.15,1.94,1.08,1.2,trim)
                part(s*kitchen*0.52,6.95,kitchen*0.86,0.57,1.08,0.91,.steel)
                part(s*kitchen*0.52,6.01,kitchen*0.9,0.08,2.23,0.05,.fabricLight)
                part(s*kitchen*0.53,5.49,1.08,0.08,2.77,0.66,.dark)
                let menu = s*kitchen*0.53
                part(menu,5.44,0.99,0.03,2.82,0.56,.darkGlass)
                for j in 0..<4 {
                    let h = 3.266-Float(j)*0.109
                    part(menu,5.42,0.87,0.014,h,0.022,j == 0 ? .stageMaple : .canopy)
                }
                for j in 1...5 {
                    let u = s*kitchen*Float(j)/6
                    part(u,6.52,0.28,0.37,1.08,0.067,.ivory)
                    part(u,6.52,0.24,0.33,1.147,0.028,j%2 == 0 ? .brick : .stageMaple)
                }
                for y:Float in [1.5,1.93] {
                    part(s*kitchen*0.51,6.6,kitchen*0.92,0.21,y,0.04,.steel)
                }
                part(s*12.38,3.72,0.07,7.33,0.08,1.1,.slatWood)
                for v:Float in [1.04,3.79,6.54] {
                    part(s*12.36,v,0.07,1.76,1.43,1.32,trim)
                    part(s*12.31,v,0.04,1.64,1.5,1.18,.ivory)
                    part(s*12.28,v,0.03,1.46,1.64,0.95,bay ? .teal : .stageMaple)
                }
            }
            sign(bay ? "お渡し口   Pick up" : "ご注文   Order",x,d+2.48,front+side*5.51,yaw:yaw,width:2.65,height:0.36)
            for s:Float in [-1,1] {
                for (r,n) in rows.enumerated() {
                    let v:Float = 1.04+Float(r)*2.75
                    let start:Float = r == 2 ? kitchen+0.58 : 1.42
                    let pitch = (12.18-start)/Float(n)
                    for j in 0..<n {
                        let u = s*(start+(Float(j)+0.5)*pitch)
                        part(u,v,pitch-0.026,0.72,0.76,0.055,top,true)
                        part(u,v,0.082,0.082,0.08,0.68,.dark)
                        part(u,v,0.39,0.4,0.071,0.03,.dark)
                        if j%3 == 1 {
                            part(u,v,0.21,0.095,0.815,0.13,.wood)
                            part(u,v,0.17,0.032,0.945,0.048,.ivory)
                        }
                        for facing:Float in [-1,1] {
                            // End positions kept open at the two less dense restaurants.
                            if r == 2 && j == 0 && facing < 0 && (galleryCafe || (bay && s < 0)) { continue }
                            let z = v+facing*0.56
                            part(u,z,0.422,0.42,0.445,0.062,galleryCafe ? .seat : top,true)
                            part(u,z+facing*0.19,0.422,0.043,0.507,0.38,bay || curry ? .ivory : trim)
                            for a:Float in [-0.175,0.175] {
                                for b:Float in [-0.17,0.17] { part(u+a,z+b,0.03,0.03,0.07,0.375,.rail) }
                            }
                        }
                    }
                }
                if curry {
                    part(s*7,3.79,9.8,0.41,2.54,0.29,.dark)
                    for i in 0..<19 {
                        let u = s*(2.36+Float(i)*0.51)
                        for k in 0..<5 {
                            let a = Float(i*5+k)*2.4
                            let base = V3(x+u+0.075*Float(k-2),d+2.81,front+side*3.79)
                            let tip = base+V3(0.16*cos(a),0.22+0.13*sin(3*a),0.29*sin(a))
                            beams.append(Beam(p0:base,p1:tip,width:0.12,height:0.06,mat:k%2 == 0 ? .plazaLeaf : .grass))
                        }
                        if i%3 == 0 { part(u,3.8,0.29,0.29,2.33,0.21,.fabricLight) }
                    }
                }
            }
        }
    }

    // Dim Sum Terrace, above the East 7/8 end of the Galleria. Dimensions are fitted
    // to the existing deck and roof grid. The venue publishes 170 seats.
    private func dimSumTerrace() {
        let d = World.deck, y: Float = 10.5
        let site = rect(518.5,533,-21,13.4)
        floor(site,y:y,.slab,rail:false)
        area("Dim Sum Terrace","飲茶テラス",Area.mezzanine,
             pts(518.5,-21,533,-21,533,13.4,518.5,13.4,518.5,5.09,
                 517.25,5.09,517.25,1.41,518.5,1.41),.east)
        overlay(rect(518.5,521.1,-21,13.4),.terrazzo,y:y)
        overlay(rect(521.1,533,-21,13.4),.diningTile,y:y)
        overlay(rect(521.2,532.9,-13.85,6.65),.lobbyFloor,y:y+0.063,t:0.013)
        // The two lanes meet the balcony at an angle. The landing rail
        // stops at the ends of the handrails so both lanes stay accessible.
        escalator(from:P2(507.5,10.35),to:P2(518.5,3.25),y0:d,y1:y)
        for (a,b) in [(Float(-21),Float(1.41)),(5.09,13.4)] {
            wallZ(x:518.55,a,b,y,y+1.08,.clearPane,t:0.1)
            box(518.46,518.64,y+1.08,y+1.15,a,b,.rail,solid:false)
            for z in stride(from:a,to:b,by:1.6) {
                box(518.51,518.59,y,y+1.08,z,z+0.07,.steel,solid:false)
            }
        }
        for z: Float in [-14.5,-9,1,6.5] {
            columns(xs:[519.3],zs:[z],d,y-0.8,size:0.85,round:true)
        }
        box(518.38,518.62,y-1.28,y,-21,13.4,.concrete,solid:false)
        for z: Float in [8.95,11.65] {
            box(506.55,506.61,d+3.48,19.7,z,z+0.045,.rail,solid:false)
        }
        sign("3F  飲茶テラス  Dim Sum Terrace  ↗",506.6,d+3.25,10.3,yaw:west,width:3.2)
        wallZ(x:521.1,-21,13.4,y,20,.clearPane,doors:[Door(3.1,3.4,3.1)],t:0.09)
        wallZ(x:532.88,-21,13.4,y,20,.clearPane,t:0.09)
        let ridge: Float = -3.8
        for x: Float in [521.1,532.88] {
            gables.append(Gable(x0:x-0.03,x1:x+0.03,z0:-21,z1:13.4,eave:20,ridge:25.76,alongX:true,mat:.clearPane))
            for j in -10...10 {
                let z = ridge+Float(j)*1.7
                let bottom = x < 522 && abs(z-3.1)<1.65 ? y+3.1 : y
                box(x-0.065,x+0.065,bottom,25.78-abs(z-ridge)*0.336,z-0.048,z+0.048,.rail,solid:false)
            }
            for z: Float in [-20.94,ridge,13.34] {
                box(x-0.16,x+0.16,y,z == ridge ? 25.75 : 20,z-0.17,z+0.17,.truss)
            }
            for s: Float in [-1,1] {
                for h: Float in [14.45,20] {
                    for slope: Float in [-1,1] where h > 15 || slope > 0 {
                        beams.append(Beam(p0:V3(x,h,ridge),p1:V3(x,h+5.45*slope,ridge+s*17.1),
                                          width:0.27,height:0.33,mat:.truss))
                    }
                }
            }
        }
        sign("DIM SUM TERRACE",520.74,17.55,1.3,yaw:west,width:9.4)
        sign("飲茶テラス",520.72,15.51,8.14,yaw:west,width:2.7)
        sign("麺",520.72,15.51,-15.4,yaw:west,width:2.7)
        sign("飲茶テラス  Dim Sum Terrace",520.95,y+3.17,3.1,yaw:west,width:3.8)

        // Counter, menu screens and warming trays along the north end.
        box(521.2,532.8,y,y+4.55,-21,-19.65,.wallPanel)
        box(521.2,532.8,y+3.29,y+3.64,-19.68,-19.42,.red,solid:false)
        sign("DIM SUM TERRACE",527,y+3.43,-19.38,yaw:south,width:4.75)
        box(522,532.1,y,y+1.04,-18,-17.1,.wood)
        box(521.9,532.2,y+1.04,y+1.13,-18.12,-16.99,.steel)
        for j in 0..<6 {
            let x = 522.97+Float(j)*1.62
            box(x-0.74,x+0.74,y+2.18,y+3.03,-19.6,-19.4,.dark,solid:false)
            box(x-0.67,x+0.67,y+2.25,y+2.96,-19.4,-19.37,.fabricLight,solid:false)
            for i in 0..<3 {
                let h = y+2.38+Float(i)*0.2
                box(x-0.57,x+0.42,h,h+0.047,-19.37,-19.35,i == 2 ? .red : .wood,solid:false)
            }
            box(x-0.61,x+0.61,y+1.13,y+1.26,-17.89,-17.23,.rail,solid:false)
            box(x-0.56,x+0.56,y+1.26,y+1.27,-17.83,-17.29,j.isMultiple(of:2) ? .wood : .stageMaple,solid:false)
            box(x-0.65,x-0.61,y+1.13,y+1.63,-17.21,-17.15,.steel,solid:false)
        }
        box(522.25,531.96,y+1.14,y+1.62,-17.16,-17.1,.clearPane,solid:false)

        func table(_ x: Float, _ z: Float, pair: Bool) {
            let half: Float = pair ? 0.35 : 0.66
            box(x-half,x+half,y+0.78,y+0.84,z-0.39,z+0.39,.wood,solid:false)
            box(x-0.075,x+0.075,y+0.08,y+0.78,z-0.075,z+0.075,.steel,solid:false)
            box(x-0.31,x+0.31,y+0.08,y+0.115,z-0.25,z+0.25,.dark,solid:false)
            solids.append(Solid(pts:rect(x-half,x+half,z-0.91,z+0.91),y0:y,y1:y+0.94))
            let offsets: [Float] = pair ? [0] : [-0.32,0.32]
            for dx in offsets {
                let u = x+dx
                for s: Float in [-1,1] {
                    let v = z+s*0.65
                    box(u-0.217,u+0.217,y+0.48,y+0.53,v-0.21,v+0.21,.canopy,solid:false)
                    for k: Float in [-1,1] {
                        let foot = u+k*0.175
                        for side: Float in [-1,1] {
                            let leg = v+side*0.17
                            box(foot-0.015,foot+0.015,y+0.06,y+0.49,leg-0.015,leg+0.015,.rail,solid:false)
                        }
                    }
                    beams.append(Beam(p0:V3(u,y+0.51,v+s*0.17),p1:V3(u,y+0.91,v+s*0.26),
                                      width:0.42,height:0.085,mat:.canopy))
                }
            }
        }
        for x: Float in [522.48,525.29,528.69,531.49] {
            for j in 0..<10 {
                let z = -12.68 + Float(j)*1.92 + (j>=8 ? 1.72 : 0)
                table(x,z,pair:false)
            }
        }
        for i in 0..<5 { table(523.7+Float(i)*1.72,10.3,pair:true) }
    }

    // Grid follows the side columns. Leave the entrance and restaurant
    // under clear glazing, with five fabric drops on either side of the ridge.
    private func galleriaGlazing(_ rows:[Float], _ ridge:Float, _ half:Float, _ h:Float) {
        let stations = [Float(249.5)] + rows + [533]
        let cloth = half * 0.72
        func height(_ offset:Float) -> Float { h + 6 * (1 - offset/half) }
        for (a,b) in zip(stations,stations.dropFirst()) {
            if a >= rows[2] && b <= rows[rows.count-3] {
                gables.append(Gable(x0:a,x1:b,z0:ridge-cloth,z1:ridge+cloth,
                                    eave:height(cloth)-0.47,ridge:h+5.53,alongX:true,
                                    mat:.galleriaShade,shadePanels:4))
            }
            for side:Float in [-1,1] {
                for i in 0..<4 {
                    let x = a + (b-a)*Float(i)/4
                    let outer = ridge+side*half
                    if i != 0 {
                        beams.append(Beam(p0:V3(x,h-0.3,outer),p1:V3(x,h+5.7,ridge),
                                          width:0.085,height:0.14,mat:.truss))
                    }
                    if a >= rows[2] && b <= rows[rows.count-3] {
                        // Support the short edges at each quarter-bay.
                        beams.append(Beam(p0:V3(x,height(cloth)-0.61,ridge+side*cloth),
                                          p1:V3(x,h+5.39,ridge),width:0.086,height:0.35,mat:.steel))
                    }
                    // Open-web rafters over the two glass strips.
                    let end = ridge+side*cloth
                    beams.append(Beam(p0:V3(x,h-0.68,outer),p1:V3(x,height(cloth)-0.68,end),
                                      width:0.12,height:0.09,mat:.steel))
                    for j in 0..<8 {
                        let z = outer + (end-outer)*(Float(j)+0.5)/8
                        let y = height(abs(z-ridge))
                        box(x-0.044,x+0.044,y-0.63,y-0.22,z-0.05,z+0.05,.steel,solid:false)
                    }
                }
                // Short lamp stems at the seams between fabric strips.
                for k in [1,4] {
                    let offset = cloth*Float(k)/5
                    let z = ridge + side*offset, y = height(offset)
                    for x in [a,(a+b)/2] {
                        box(x-0.025,x+0.025,y-1.24,y-0.36,z-0.025,z+0.025,.rail,solid:false)
                        box(x-0.18,x+0.18,y-1.32,y-1.14,z-0.15,z+0.15,.steel,solid:false)
                        box(x-0.145,x+0.145,y-1.34,y-1.32,z-0.13,z+0.13,.light,solid:false)
                    }
                }
            }
        }
        for side:Float in [-1,1] {
            for k in 0...6 where k != 0 || side > 0 {
                let offset = k == 6 ? (half+cloth)/2 : cloth*Float(k)/5
                let z = ridge+side*offset, y = height(offset)
                box(249.5,533,y-0.58,y-0.22,z-0.068,z+0.068,.truss,solid:false)
            }
        }
    }

    // E_E1_c ... E_E6_c. Local metres run from the lobby towards the
    // pantry (u), and from the hall-side passage towards the Galleria (v).
    private func eastOffice(_ n: Int, edge: Float, front: Float, top: Float) -> [Float] {
        let s: Float = n <= 3 ? 1 : -1
        func x(_ u: Float) -> Float { edge + s*u/eastScale }
        func z(_ v: Float) -> Float { front - s*(3.15+v) }
        func footprint(_ a: Float,_ b: Float,_ l: Float,_ r: Float) -> [P2] {
            rect(x(a),x(b),z(l),z(r))
        }
        func part(_ a: Float,_ b: Float,_ l: Float,_ r: Float,_ y: Float,_ h: Float,_ m: Mat, solid: Bool = false) {
            box(x(a),x(b),y,h,z(l),z(r),m,solid:solid)
        }
        let meeting = n != 3 && n != 4
        let sqm: Float = [228,227,203,125,227,228][n-1]
        let height: Float = [2.75,2.75,2.74,2.75,2.745,2.745][n-1]
        let width: Float = 19.6, step: Float = meeting ? 1.7 : 0
        let depth = (sqm + 5*step)/width
        let reach: Float = meeting ? 31 : 22
        let end = depth-step
        var outline = [P2(x(0),z(0)),P2(x(width),z(0)),P2(x(width),z(depth))]
        if meeting { outline += [P2(x(5),z(depth)),P2(x(5),z(end))] }
        outline.append(P2(x(0),z(end)))
        area("East \(n) Organizer Office","東\(n) 主催者事務室",0,outline,.east,label:false)

        func side(_ u: Float,_ l: Float,_ r: Float,_ doors: [Door]) {
            wallZ(x:x(u),min(z(l),z(r)),max(z(l),z(r)),0,top,.officeWall,doors:doors,t:0.14)
            for door in doors {
                for j: Float in [-1,1] {
                    let p = door.center+j*(door.width/2+0.036)
                    box(x(u-0.1),x(u+0.1),0,2.22,p-0.04,p+0.04,.rail,solid:false)
                }
                box(x(u-0.1),x(u+0.1),2.15,2.23,door.center-door.width/2,door.center+door.width/2,.rail,solid:false)
            }
        }
        func back(_ a:Float,_ b:Float,_ v:Float) {
            part(a,b,v-0.07,v+0.07,0,top,.officeWall,solid:true)
            part(a,b,v-0.085,v+0.085,0.07,0.15,.bridgeMetal)
            part(a,b,v-0.09,v+0.09,0.91,0.94,.steel)
        }
        let entry:Float = n == 4 ? 2.7 : 3
        var doors = [Door(z(entry),n == 4 ? 0.98 : 1.75,2.15)]
        if n != 4 { doors.append(Door(z(7.2),0.98,2.15)) }
        side(-0.07,-0.14,end+0.14,doors)
        side(width+0.07,-0.14,depth+0.14,[Door(z(n == 4 ? 1.3 : 3),1.75,2.15)])
        back(0,width,-0.07)
        if meeting {
            back(0,5,end+0.07)
            side(4.93,end,depth+0.14,[])
            back(5,width,depth+0.07)
        } else { back(0,width,depth+0.07) }
        sign("東\(n) 主催者事務室  Organizer Office",x(-0.18),2.49,z(entry),yaw:s > 0 ? west : east,width:3.3)

        func finish(_ a:Float,_ b:Float,_ l:Float,_ r:Float,_ h:Float) {
            let plan = footprint(a,b,l,r)
            if h > 2.4 { overlay(plan,.officeFloor,y:0.061,t:0.01) }
            overlay(plan,.ceiling,y:h+0.071,t:0.1)
            for u in stride(from:a+1.25,to:b-0.7,by:2.5) {
                for v in stride(from:l+1.15,to:r-0.4,by:2.35) {
                    part(u-0.66,u+0.66,v-0.2,v+0.2,h+0.03,h+0.07,.steel)
                    part(u-0.62,u+0.62,v-0.16,v+0.16,h+0.02,h+0.03,.light)
                }
            }
        }
        finish(0,width,0,depth,height)
        if n != 4 {
            finish(0,5,4.5,end,2.285)
            part(0,5,4.48,4.55,2.356,height+0.075,.officeWall)
            part(4.95,5,4.5,end,2.356,height+0.075,.officeWall)
        }
        for u:Float in [4.5,13.5] {
            for v:Float in [4.5,10.5] where v+0.45 < depth {
                part(u-0.45,u+0.45,v-0.45,v+0.45,0,top,.officeWall,solid:true)
            }
        }
        // Narrow return-air grilles in the spaces between light rows.
        for u:Float in [5,12.5,17.5] {
            for v:Float in [2.32,7.02] where v < depth-0.7 {
                part(u-0.59,u+0.59,v-0.16,v+0.16,height+0.052,height+0.07,.steel)
                for j in -2...2 {
                    let line = v+Float(j)*0.05
                    part(u-0.54,u+0.54,line-0.011,line+0.011,height+0.045,height+0.052,.dark)
                }
            }
        }
        // Whiteboards, paired folding desks and dark upholstered stacking chairs.
        part(6,9.6,0.08,0.16,1,2.28,.rail)
        part(6.05,9.55,0.16,0.18,1.05,2.23,.ceiling)
        part(6,9.6,0.16,0.25,0.99,1.03,.steel)
        func group(_ u:Float,_ v:Float) { eastDeskGroup(x(u),z(v),0) }
        for u: Float in [7,10.2,16.4] {
            group(u,n == 4 ? 4.5 : 5.7)
            if meeting { group(u,9.45) }
        }
        // Freestanding metal shelving along the far wall.
        for u:Float in [10.7,11.8,12.9] {
            part(u-0.025,u+0.025,depth-0.43,depth-0.02,0.07,2.05,.steel)
        }
        for y:Float in [0.17,0.62,1.07,1.52,1.97] {
            part(10.7,12.9,depth-0.43,depth-0.02,y,y+0.04,.steel,solid:true)
        }
        // Pantry ends the side corridor. Halls 3 and 4 have all meeting rooms on 2F.
        back(width,reach,depth)
        let pantry:Float = n == 4 ? 4.1 : 7.8
        if pantry < depth {
            part(width+0.14,21.72,pantry,pantry+0.12,0,top,.officeWall,solid:true)
            part(21.12,21.68,pantry-0.66,pantry,0.08,0.94,.steel,solid:true)
        }
        if meeting {
            let start:Float = 21.85, stop:Float = 30.85
            let rear:Float = 10.7, near = rear-69/(stop-start)
            area("East \(n) Meeting Room 1","東\(n) 商談室 (1)",0,footprint(start,stop,near,rear),.east,label:false)
            side(start-0.07,near-0.14,rear+0.14,[Door(z(6),1.7,2.15)])
            side(stop+0.07,near-0.14,rear+0.14,[])
            back(start,stop,near-0.07)
            back(start,stop,rear+0.07)
            finish(start,stop,near,rear,2.746)
            sign("東\(n) 商談室 (1)  Meeting Room 1",x(start-0.18),2.48,z(6),yaw:s > 0 ? west : east,width:2.8)
            for u: Float in [24.3,28.35] {
                group(u,4.34)
                group(u,9.1)
            }
        }
        return [min(x(-0.65),x(reach)),max(x(-0.65),x(reach)),min(z(-0.2),z(depth+0.1)),max(z(-0.2),z(depth+0.1))]
    }

    // Fully retracted partitions, as in the venue's linked-hall photos.
    // Two round uprights and three tiers of bracing straddle each joint.
    private func eastDivider(_ x:Float,_ mid:Float,_ half:Float,after hall:Int) {
        // Static meshes are rescaled after buildEast. Store moving panels
        // in final world coordinates for the scene, map and player.
        eastPartitions.append(EastPartition(first:hall,x:eastX(x),mid:mid,halfSpan:half))
        let clear = EastPartition.height
        let a = mid-half, b = mid+half
        let r:Float = 2.36/eastScale
        columns(xs:[x-r,x+r],zs:[mid],0,15.85,size:0.84,round:true,mat:.canopy)
        box(x-r,x+r,clear,clear+0.34,mid-0.35,mid+0.35,.canopy)
        box(x-r,x+r,0,0.36,mid-0.43,mid+0.43,.concrete)
        for j in 0..<3 {
            let bottom = 0.36+Float(j)*4
            box(x-r,x+r,bottom,bottom+0.32,mid-0.35,mid+0.35,.canopy)
            for sign:Float in [-1,1] {
                beams.append(Beam(p0:V3(x+sign*r,bottom,mid),p1:V3(x-sign*r,bottom+4,mid),
                                  width:0.52,height:0.57,mat:.canopy))
            }
        }
        // The diagonals cross the player's body throughout the centre bay.
        solids.append(Solid(pts:rect(x-r,x+r,mid-0.32,mid+0.32),y0:0,y1:clear))
        // Tapered track housing from the long section, spanning both openings.
        let halfWidth:Float = 3.035
        box(x-halfWidth/eastScale,x+halfWidth/eastScale,16.34,16.825,a,b,.wallPanel)
        box(x-0.8/eastScale,x+0.8/eastScale,clear+0.02,clear+0.19,a,b,.rail)
        for dx:Float in [-0.47,0,0.47] {
            let line = x+dx/eastScale
            box(line-0.047,line+0.047,clear,clear+0.34,a,b,.dark,solid:false)
        }
        for side:Float in [-1,1] {
            let bottom = x+side*0.8/eastScale
            let top = x+side*halfWidth/eastScale
            beams.append(Beam(p0:V3(bottom,clear,mid),p1:V3(top,16.34,mid),width:b-a,height:0.17,mat:.wallPanel))
            // Short return walls close the two ends where the wings meet.
            for z in [a,b] {
                let direction:Float = z == a ? 1 : -1
                box(x,top,0,16.82,z,z+direction*EastPartition.endReturn,.wallPanel)
                box(x,top,0,0.23,z+direction*EastPartition.endReturn,z+direction*(EastPartition.endReturn+0.08),.steel)
            }
        }
    }

    private func buildEast() {
        let d = World.deck, c = d - 0.8
        let h: Float = 20, eave: Float = 17
        let zS: Float = 21.4, zN: Float = -28.9
        let bS: Float = 13.4, bN: Float = -21
        let mid: Float = -3.75
        overlay(rect(241, 541, zN, zS), .checker)

        let bridges: [(Float, Float)] = [(300, 306.5), (345, 351.5), (388, 394.5), (433, 439.5), (477.5, 484)]
        let bays: [(Float, Float)] = [(273, 300), (306.5, 345), (351.5, 388), (394.5, 433), (439.5, 477.5), (484, 518.5)]
        let sLobbies = EastGalleriaGrid.south, nLobbies = EastGalleriaGrid.north

        let blocks: [(Float, Float, Float, Float)] = [
            (241, 263.5, 2, zS), (300, 351.5, 7.4, zS), (388, 439.5, 7.4, zS), (477.5, 518.5, 7.4, zS), (518.5, 541, 2, zS),
            (241, 273, zN, -9.5), (273, 306.5, zN, -18.6), (345, 394.5, zN, -15), (433, 484, zN, -15), (518.5, 541, zN, -10)
        ]
        var offices = sLobbies.enumerated().map { eastOffice($0.offset+1,edge:$0.element.1,front:zS,top:c) }
        offices += nLobbies.enumerated().map { eastOffice($0.offset+4,edge:$0.element.0,front:zN,top:c) }
        for r in blocks {
            let cuts = offices.filter { $0[0] < r.1 && $0[1] > r.0 && $0[2] < r.3 && $0[3] > r.2 }
            rooms(r.0,r.1,r.2,r.3,PlanWalls.f1,top:c,open:cuts)
        }

        func lobby(_ n: Int, _ r: (Float, Float), _ s: Float) -> [Door] {
            let cx = (r.0 + r.1) / 2
            let line: Float = s > 0 ? 13.7 : -21.3
            let doors = [Door(cx - 9, 7, 3.2), Door(cx + 9, 7, 3.2)]
            wallX(z: line, r.0, r.1, 0, c, .glass, doors: doors)
            // Leave a transverse vestibule between the sign casing and glazing.
            // Stainless framing around the four central glazed bays.
            for k in -2...2 {
                let x = cx+Float(k)*1.03
                box(x-0.043,x+0.043,0,3.25,line-0.28,line+0.28,.rail,solid:false)
            }
            for h:Float in [0.07,1.15,2.23,3.19] {
                box(cx-2.08,cx+2.08,h,h+0.063,line-0.28,line+0.28,.rail,solid:false)
            }
            // Stainless returns flank the central four-pane bay. Keep
            // both hall openings clear for the exhibition configuration.
            for hand:Float in [-1,1] {
                let skin = line-s*0.32
                func panel(_ a:Float,_ b:Float,_ y:Float,_ top:Float,_ inset:Float,_ mat:Mat) {
                    box(cx+hand*a,cx+hand*b,y,top,skin,skin-s*inset,mat,solid:false)
                }
                panel(2.08,5.41,0,3.22,0.048,.bridgeMetal)
                panel(2.08,5.41,0,0.14,0.08,.eastSteel)
                for k in 0..<4 {
                    let seam = 2.12+Float(k)*0.82
                    panel(seam,seam+0.016,0.14,3.22,0.059,.eastSteel)
                }
                panel(3.02,3.94,0.87,2.34,0.085,.eastSteel)
                for k in 0..<2 {
                    let leaf = 3.04+Float(k)*0.45
                    panel(leaf,leaf+0.427,0.90,2.31,0.103,.wallPanel)
                    panel(leaf+0.17,leaf+0.26,1.32,1.42,0.128,.dark)
                }
                panel(5.39,5.5,0,3.2,0.25,.rail)
                panel(12.5,12.61,0,3.2,0.25,.rail)
            }
            let depth = line+s*1.12
            box(cx-3.22,cx+3.22,2.82,3.07,depth-0.64,depth+0.64,.ceiling,solid:false)
            box(cx-2.8,cx+2.8,2.76,2.82,depth-0.09,depth+0.09,.light,solid:false)
            // Continuous lintels over the paired lobby openings.
            let face = line - s*0.39
            box(r.0,r.1,3.22,4.76,face-0.13,face+0.13,.westLining,solid:false)
            for x in [cx - 9, cx + 9] {
                for delta: Float in [-3.55,3.55] {
                    box(x+delta-0.09,x+delta+0.09,0,3.25,face-0.1,face+0.1,.rail)
                }
                box(x-3.45,x+3.45,3.19,3.25,face-0.21,face+0.21,.light,solid:false)
                sign("東\(n)  East \(n)", x, 3.98, line - s * 0.55, yaw: s > 0 ? north : south, width: 6)
            }
            return doors
        }
        var sDoors: [Door] = [], nDoors: [Door] = []
        for (i, r) in sLobbies.enumerated() { sDoors += lobby(i + 1, r, 1) }
        for (i, r) in nLobbies.enumerated() { nDoors += lobby(i + 4, r, -1) }

        var decks: [[P2]] = [
            pts(249.5, bS, 249.5, -4, 247, -8, 257, -27, 263, -27, 263, bS),
            rect(263, 273, -27, 0.3), rect(263, 273, 7.4, zS),
            rect(273, 518.5, -5.45, -2.2), rect(273, 277, -7.3, -0.3), rect(516, 518.5, -7.3, -0.3),
            rect(273, 287, bN, -15), rect(287, 300, bN, -18.6), rect(273, 278, -15, -7.3),
            rect(518.5, 533, bN, bS),
            pts(533, bS, 541.4, bS, 553, -22, 533, -22), pts(548, -22, 553, -22, 556, -31, 551, -31)
        ]
        for b in bridges { decks.append(rect(b.0, b.1, bN, bS)) }
        let stops: [Float] = [277] + bridges.dropLast().flatMap { [$0.0, $0.1] } + [477.5]
        for i in stride(from: 0, to: stops.count, by: 2) {
            let a = stops[i], b = stops[i + 1]
            decks += [rect(a, b, -0.6, -0.3), rect(a, b, -7.3, -7.05)]
            galleriaRun(a,b)
        }
        // Beyond East 6 the belts give way to two rows of wooden benches.
        decks += [rect(484,516,-7.3,-5.45),rect(484,516,-2.2,-0.3)]
        for z: Float in [-6.38,-1.22] {
            for i in 0..<8 {
                let x = 486.1+Float(i)*3.98
                box(x-1.65,x+1.65,d+0.45,d+0.54,z-0.32,z+0.32,.stageMaple)
                for dx: Float in [-1.45,1.45] {
                    box(x+dx-0.095,x+dx+0.095,d,d+0.45,z-0.32,z+0.32,.dark)
                }
            }
        }
        for z: Float in [-5.1,-2.5] {
            for x in stride(from: Float(484.4), to:516, by:0.9) {
                box(x,x+0.085,d+0.061,d+0.067,z-0.21,z+0.21,.rail,solid:false)
            }
        }
        dimSumTerrace()
        for (i, bay) in bays.enumerated() {
            let (a, b) = bay
            if i % 2 == 0 {
                decks.append(rect(a, b, 11.4, bS))
                guard i > 0 else { continue }
                decks.append(rect(a, b, bN, -15))
                escalator(from: P2(a, -11.15), to: P2(a + 10.4, -11.15), y0: d, y1: 0)
                stairs(from: P2(b, -11.15), to: P2(b - 13, -11.15), width: 3.2, y0: d, y1: 0)
            } else {
                decks += [rect(a, b, 7.4, bS), rect(a, b, bN, -19)]
                escalator(from: P2(a, 3.55), to: P2(a + 10.4, 3.55), y0: d, y1: 0)
                stairs(from: P2(b, 3.55), to: P2(b - 13, 3.55), width: 3.2, y0: d, y1: 0)
            }
        }
        escalator(from: P2(263, 1.95), to: P2(273.4, 1.95), y0: d, y1: 0)
        stairs(from: P2(263, 5.6), to: P2(276, 5.6), width: 3, y0: d, y1: 0)
        for z in [Float(-9.6), -12.9] { escalator(from: P2(278, z), to: P2(288.4, z), y0: d, y1: 0) }
        stairs(from: P2(287, -17.05), to: P2(298, -17.05), width: 3, y0: d, y1: 0)
        stairs(from: P2(553.5, -31), to: P2(557.3, -42.4), width: 3, y0: d, y1: 0)
        for deck in decks {
            floor(deck, y: d, .slab)
            overlay(deck, .lobbyFloor, y: d)
        }

        galleryShops(1,bS,zS,249.5)
        galleryShops(-1,bN,zN,273)
        wallX(z: bS, 249.5, 533, 10.5, h, .glass)
        wallX(z: bN, 273, 533, 10.5, h, .glass)
        wallZ(x: 249.5, -4, bS, d, h, .glass)
        wall(P2(249.5, -4), P2(247, -8), d, h, .glass)
        wall(P2(247, -8), P2(257, -27), 10, h, .glass)
        wallX(z: -27, 257, 273, d, h, .glass)
        wallZ(x: 273, -27, bN, d, h, .glass)
        wallZ(x: 533, bN, bS, d, h, .glass, doors: [Door(mid, 9, 3.2)])
        wallZ(x: 247.5, -9.5, 2, 0, c, .glass, doors: [Door(mid, 8, 3.2)])
        wallZ(x: 535.5, -10, 2, 0, c, .glass, doors: [Door(mid, 9, 3.2)])

        let ridge = (bS + bN) / 2, half = (bS - bN) / 2
        gables.append(Gable(x0: 249.5, x1: 533, z0: bN, z1: bS, eave: h, ridge: h + 6, alongX: true, mat: .glass))
        columns(xs: Array(stride(from: Float(250.8), through: 546, by: 8.78)), zs: [mid], 0, c, size: 0.8, round: true)
        let rows = Array(stride(from: Float(259.4), through: 525, by: 8.78))
        galleriaGlazing(rows,ridge,half,h)
        galleriaGate(rows[1],ridge)
        for z: Float in [8.2, -15.3] {
            let start: Float = z > 0 ? 249.5 : 273
            box(start, z > 0 ? 508 : 518.5, 9.6, 10.7, z - 0.52, z + 0.52, .concrete, solid: false)
            box(start, 533, h - 0.4, h, z - 0.4, z + 0.4, .wallPanel, solid: false)
        }
        func tube(_ a:V3,_ b:V3,_ size:Float) {
            beams.append(Beam(p0:a,p1:b,width:size,height:size,mat:.portalRod))
        }
        // Deep window reveals behind the braced galleries. Keep the outer
        // glass skin and divide each structural bay into four tall lights.
        for side:Float in [-1,1] {
            let start:Float = side>0 ? 249.5 : 273
            let z = (side>0 ? bS : bN)-side*0.28
            box(start,533,10.51,h-0.04,z-0.016,z+0.016,.galleryWindow,solid:false)
            for y:Float in [10.58,12.16,18.03,19.93] {
                box(start,533,y-0.048,y+0.048,z-0.108,z+0.108,.steel,solid:false)
            }
            for x in stride(from:rows[0]-8.78,through:Float(533),by:2.195) where x>=start {
                box(x-0.039,x+0.039,10.52,h,z-0.13,z+0.13,.steel,solid:false)
            }
        }
        for z: Float in [8.2,-15.3] {
            let sign: Float = z > 0 ? -1 : 1
            let first: Float = z > 0 ? 249.5 : 273
            let face = z+sign*0.94
            let stop: Float = z > 0 ? 508 : 518.5
            let rail = face+sign*0.21
            // Clamp pitch follows the quarter-bay roof grid. Clip the
            // partial lengths to the restaurant and bridge returns.
            let joints = [first]+stride(from:rows[0]-8.78,to:stop-0.15,by:2.195).filter{$0>first+0.15}+[stop]
            for y:Float in [11.24,11.77] {
                tube(V3(first,y,rail),V3(stop,y,rail),0.048)
            }
            for x in joints {
                tube(V3(x,10.66,rail),V3(x,11.79,rail),0.055)
                tube(V3(x,10.74,rail),V3(x,10.56,z),0.074)
                box(x-0.075,x+0.075,9.64,9.72,face-0.1,face+0.1,.light,solid:false)
            }
            for (a,b) in zip(joints,joints.dropFirst()) {
                beams.append(Beam(p0:V3(a,10.205,face),p1:V3(b,10.205,face),
                                  width:1.02,height:0.99,mat:.galleryDuct))
            }
            for x in rows.dropLast() where x>=first && x+8.78<=stop+0.5 {
                let apex = V3(x+4.39,h-0.18,z)
                for foot in [x,x+8.78] {
                    let base = V3(foot,10.63,z)
                    tube(base,apex,0.354)
                    // Short sleeves seat each diagonal in the head beam.
                    tube(apex,apex+(base-apex)*0.055,0.41)
                }
                box(x+4.03,x+4.75,h-0.47,h-0.34,z-0.37,z+0.37,.steel,solid:false)
            }
        }
        // The enclosed bays use square piers below the suspended ceiling.
        for z:Float in [8.2,-15.3] {
            for x in rows where z > 0 || (x > 262 && !(286.5...298.5).contains(x)) {
                let enclosed = offices.contains { x >= $0[0] && x <= $0[1] && z >= $0[2] && z <= $0[3] }
                columns(xs:[x],zs:[z],enclosed ? c : 0,h+1.4,round:true)
            }
        }
        for x in rows {
            for z in [bN, bS] {
                beams.append(Beam(p0: V3(x, h - 0.3, z), p1: V3(x, h + 5.7, ridge), width: 0.2, height: 0.5, mat: .truss))
            }
        }
        // Two lattice planes tied across the width and triangulated in
        // plan. The guide hangers meet the bottom cross bars at the gate.
        for x in [rows[1],rows[2],rows[rows.count-3],rows[rows.count-2]] {
            let r = Float(0.62)/eastScale
            for side:Float in [-1,1] {
                let u = x+side*r
                for y: Float in [18.79,19.98] {
                    tube(V3(u,y,bN),V3(u,y,bS),0.176)
                }
                for j in 0..<24 {
                    let a = bN+Float(j)*(bS-bN)/24
                    let b = bN+Float(j+1)*(bS-bN)/24
                    let up = j.isMultiple(of:2)
                    tube(V3(u,up ? 18.79 : 19.98,a),V3(u,up ? 19.98 : 18.79,b),0.128)
                    let y:Float = side>0 ? 18.79 : 19.98
                    tube(V3(x-r,y,up ? a : b),V3(x+r,y,up ? b : a),0.077)
                    if up { tube(V3(x-r,y,a),V3(x+r,y,a),0.106) }
                }
                let endY:Float = side>0 ? 18.79 : 19.98
                tube(V3(x-r,endY,bS),V3(x+r,endY,bS),0.106)
                for z in [bN,bS] { tube(V3(u,18.79,z),V3(u,19.98,z),0.158) }
                if x == rows[1] {
                    for offset:Float in [1.76,4.39] {
                        let z = ridge+side*offset
                        box(x-r,x+r,18.72,18.86,z-0.075,z+0.075,.steel,solid:false)
                    }
                }
            }
        }
        for bridge in bridges { galleriaCrossing((bridge.0+bridge.1)/2) }
        for (i,bay) in (sLobbies+nLobbies).enumerated() {
            eastHallMarker(i+1,(bay.0+bay.1)/2,i < 3 ? 1 : -1)
        }

        // The two rows are staggered by half a bay about the site centre.
        func row(_ start: Float) -> [(Float, Float)] {
            let step = 90 / eastScale
            // Adjacent polygons must use the same rounded Float at a joint.
            let axes = (0...3).map { 391 + (start + Float($0)) * step }
            return (0..<3).map { (axes[$0],axes[$0+1]) }
        }
        let sHalls = row(-1.75), nHalls = row(-1.25)
        let sBays: [(Float, Float)] = [(273, 288.7), (361.2, 377), (449.2, 465)]
        let nBays: [(Float, Float)] = [(333.6, 317.8), (421.6, 405.8), (509.8, 493.8)]
        func trucks(_ bays: [(Float, Float)]) -> [Door] {
            func opening(_ x:Float,_ profile:FreightGate.Opening) -> Door {
                Door(x,profile.clearWidth/eastScale,profile.height,truck:true)
            }
            return bays.flatMap { [opening($0.0,.eastA),opening($0.1,.eastB)] }
        }
        func hallRow(_ halls: [(Float, Float)], _ lobbies: [(Float, Float)], _ loading: [(Float, Float)],
                     _ doors: [Door], first: Int, front: Float, far: Float) {
            let x0 = halls[0].0, x1 = halls[2].1
            let direction: Float = far > front ? 1 : -1
            let back = front + direction * (90 - 3.638 - 3.738)
            let mid = (front + back) / 2
            wallX(z: front, x0, x1, 0, eave, .hallWall, doors: doors)
            wallX(z: far, x0, x1, 0, 8, .hallWall, doors: trucks(loading))
            for x in [x0, x1] {
                wallZ(x:x,min(back,far),max(back,far),0,14.36,.hallWall)
            }
            eastYardRoof(x0,x1,far,direction)
            for (i, r) in halls.enumerated() {
                if i > 0 {
                    eastDivider(r.0,mid,abs(back-front)/2,after:first+i-1)
                }
                let cx = (lobbies[i].0 + lobbies[i].1) / 2
                eastHall(first + i, r.0, r.1, min(front, far), max(front, far), front: front, back: back,
                         entries: [cx - 9, cx + 9], endX: i == 0 ? x0 : i == 2 ? x1 : nil, bays: loading[i])
            }
        }
        hallRow(sHalls, sLobbies, sBays, sDoors, first: 1, front: zS, far: 115)
        hallRow(nHalls, nLobbies, nBays, nDoors, first: 4, front: zN, far: -122)

        sign("会議棟・西展示棟  Tower / West Halls", 249.9, d + 4.2, 6, yaw: east, width: 10)
        sign("東7・東8  East 7 / 8", 518.3, d + 3.16, mid, yaw: west, width: 6)
        sign("東7・東8  East 7 / 8", 535.1, 4.2, mid, yaw: west, width: 8)

        area("East Galleria 2F", "ガレリア", 1, rect(241, 556, zN, zS), .east, label: false)
        area("East Galleria", "ガレリア", 0, rect(241, 556, zN, zS), .east, label: false)
    }

    // East 7, East 8 and Link Space share services on a 6 m pitch.
    // Intersect each run with the plan, including the angled truck-yard walls.
    private func annexServices(_ outline: [P2], section: AnnexSection, rows: [Float], cross: [Float]) {
        func span(_ at: Float, alongZ: Bool) -> (Float, Float)? {
            var hits = [Float]()
            for i in outline.indices {
                let p = outline[i], q = outline[(i + 1) % outline.count]
                let a = alongZ ? p.x : p.y, b = alongZ ? q.x : q.y
                guard at >= min(a, b), at < max(a, b) else { continue }
                let r = p + (q - p) * ((at - a) / (b - a))
                hits.append(alongZ ? r.y : r.x)
            }
            guard let lo = hits.min(), let hi = hits.max(), hi - lo > 1.4 else { return nil }
            return (lo, hi)
        }
        for x in cross {
            guard let (a, b) = span(x, alongZ: true), b - a > 5 else { continue }
            box(x - 0.38, x + 0.38, 0.061, 0.074, a + 2, b - 2, .annexGrate, solid: false)
        }
        for z in rows {
            guard let (a, b) = span(z, alongZ: false), b - a > 5 else { continue }
            box(a + 2, b - 2, 0.061, 0.076, z - 0.34, z + 0.34, .annexGrate, solid: false)
        }

        let lo = outline.map(\.x).min()!, hi = outline.map(\.x).max()!
        let start = outline.map(\.y).min()!, end = outline.map(\.y).max()!
        func member(_ a:P2,_ b:P2,_ offset:Float,_ w:Float,_ h:Float,_ mat:Mat, suspended:Bool = false) {
            func end(_ p:P2) -> V3 {
                let level = suspended ? section.clearance(p.x) : section.deck(p.x)
                return V3(p.x,level+offset,p.y)
            }
            beams.append(Beam(p0:end(a),p1:end(b),width:w,height:h,mat:mat))
        }
        // Ribbed deck on paired flanges, with crossing tension rods.
        for x in stride(from: lo + 5, to: hi, by: 5) {
            guard let (a,b) = span(x,alongZ:true) else { continue }
            let p = P2(x,a+0.22), q = P2(x,b-0.22)
            let yellow = section == .eight && x < 573
            member(p,q,-0.42,0.055,0.43,.truss)
            member(p,q,-0.48,0.22,0.06,yellow ? .safetyYellow : .truss)
            for z in stride(from:start+3,to:end-6,by:6) {
                guard z>a, z+6<b, Poly.contains(outline,P2(x-5,z)), Poly.contains(outline,P2(x-5,z+6)) else { continue }
                member(P2(x-5,z),P2(x,z+6),-0.5,0.05,0.05,.rail)
                member(P2(x,z),P2(x-5,z+6),-0.5,0.05,0.05,.rail)
            }
        }
        let stations = section.stations.map(\.x)
        func cuts(_ a:Float,_ b:Float) -> [Float] { [a] + stations.filter { $0>a && $0<b } + [b] }
        for (i,z) in stride(from:start+3,to:end,by:6).enumerated() {
            guard let (a,b) = span(z,alongZ:false), b-a>3 else { continue }
            let left = a+1.05, right = b-1.05
            let xs = cuts(left,right)
            for (l,r) in zip(xs,xs.dropFirst()) {
                let p = P2(l,z), q = P2(r,z)
                member(p,q,-0.74,0.08,0.74,.truss)
                member(p,q,-0.8,0.32,0.06,i%4 == 0 ? .safetyYellow : .truss)
                for dz:Float in [-0.49,0.49] {
                    let s = P2(l,z+dz), t = P2(r,z+dz)
                    for h:Float in [0.2,0.49,0.82] {
                        member(s,t,h,0.04,0.04,.eastSteel,suspended:true)
                    }
                }
                for dz:Float in [-0.22,0,0.22] {
                    member(P2(l,z+dz),P2(r,z+dz),0.32,0.07,0.075,.steel,suspended:true)
                }
            }
            for x in stride(from:left+0.2,to:right,by:0.75) {
                let y = section.clearance(x)
                box(x-0.02,x+0.02,y+0.24,y+0.29,z-0.5,z+0.5,.eastSteel,solid:false)
            }
            for x in stride(from:left+0.2,to:right,by:2.25) {
                for dz:Float in [-0.49,0.49] {
                    box(x-0.028,x+0.028,section.clearance(x)+0.2,section.deck(x),z+dz-0.028,z+dz+0.028,.eastSteel,solid:false)
                }
            }
            // Keep paired luminaires aligned across the oblique end bays.
            for x in stride(from:lo+3,to:right-1,by:6) where x>left+1 {
                let y = section.clearance(x)
                box(x-0.93,x+0.93,y+0.12,y+0.25,z-0.48,z+0.48,.eastSteel,solid:false)
                for dx:Float in [-0.45,0.45] {
                    box(x+dx-0.32,x+dx+0.32,y+0.04,y+0.13,z-0.34,z+0.34,.steel,solid:false)
                    box(x+dx-0.255,x+dx+0.255,y,y+0.045,z-0.28,z+0.28,.eastLamp,solid:false)
                }
            }
        }
        let axes:[Float]
        switch section {
        case .seven: axes = [-111.5,-87.5,-63.5,-39.5]
        case .eight: axes = [38.2]
        case .link: axes = []
        }
        for z in axes {
            guard let (a,b) = span(z,alongZ:false) else { continue }
            let xs = cuts(a+0.22,b-0.22)
            for (l,r) in zip(xs,xs.dropFirst()) {
                let p = P2(l,z), q = P2(r,z)
                member(p,q,-1.5,0.16,1.5,.steel)
                member(p,q,-1.56,0.54,0.06,.truss)
                member(p,q,-0.1,0.54,0.08,.truss)
            }
            for x:Float in [573,603,633,663] where x>a+2 && x<b-2 {
                columns(xs:[x],zs:[z],0,section.deck(x)-1.5,size:1.1,mat:.annexMetal)
            }
        }
    }

    // Inward-facing maintenance galleries and repeated twin air outlets.
    private func annexGallery(_ a: P2, _ b: P2, hall: Int, vents: Bool) {
        let length = simd_distance(a, b)
        let d = (b - a) / length, n = P2(-d.y, d.x)
        let base: Float = 6
        func strip(_ offset: Float, _ y: Float, _ width: Float, _ h: Float, _ mat: Mat) {
            let p = a + n * offset, q = b + n * offset
            beams.append(Beam(p0: V3(p.x, y, p.y), p1: V3(q.x, y, q.y), width: width, height: h, mat: mat))
        }
        // Upper perimeter catwalk follows the roof pitch even on the
        // diagonal freight wall. Split every rail at the East 7 ridge.
        let section: AnnexSection = hall == 7 ? .seven : .eight
        func highPoint(_ s:Float,_ inset:Float,_ h:Float) -> V3 {
            let p = a + d*s + n*inset
            return V3(p.x,section.deck(p.x)-2.38+h,p.y)
        }
        func highRail(_ inset:Float,_ h:Float,_ w:Float,_ t:Float,_ mat:Mat) {
            let p = highPoint(0,inset,h), q = highPoint(length,inset,h)
            var cuts: [Float] = [0,length]
            if hall == 7 && (p.x-633)*(q.x-633)<0 {
                cuts.insert(length*(633-p.x)/(q.x-p.x),at:1)
            }
            for (l,r) in zip(cuts,cuts.dropFirst()) {
                beams.append(Beam(p0:highPoint(l,inset,h),p1:highPoint(r,inset,h),width:w,height:t,mat:mat))
            }
        }
        highRail(0.84,0,1.36,0.14,.eastSteel)
        for h:Float in [0.15,0.64,1.16] { highRail(1.49,h,0.045,0.045,.rail) }
        for s in stride(from:Float(0.5),to:length,by:2.4) {
            let p = highPoint(s,1.49,0.1)
            box(p.x-0.026,p.x+0.026,p.y,p.y+1.1,p.z-0.026,p.z+0.026,.steel,solid:false)
            beams.append(Beam(p0:highPoint(s,0.19,-0.69),p1:highPoint(s,1.47,0),width:0.065,height:0.075,mat:.eastSteel))
        }
        strip(1.1, base, 2.1, 1.52, .annexMetal)
        for level: Float in [1.56, 1.99, 2.5] { strip(2.1, base + level, 0.055, 0.055, .rail) }
        for s in stride(from: Float(0.3), to: length, by: 2.4) {
            let p = a + d * s + n * 2.1
            box(p.x - 0.035, p.x + 0.035, base + 1.5, base + 2.55, p.y - 0.035, p.y + 0.035, .steel, solid: false)
        }
        for s in stride(from:Float(3),to:length-1,by:6) {
            let p = a+d*s+n*1.3
            box(p.x-0.13,p.x+0.13,base-0.05,base,p.y-0.13,p.y+0.13,.eastGlow,solid:false)
        }
        let yaw = atan2(n.x, n.y)
        if vents {
            for s in stride(from: Float(4), to: length - 2, by: 7.5) {
                for dx: Float in [-0.46, 0.46] {
                    let p = a + d * (s + dx) + n * 2.16
                    airOutlets.append((V3(p.x, base + 0.78, p.y), n, 0.3))
                }
            }
        }
        let count = max(1, Int(length / 37))
        for i in 0..<count {
            let p = a + d * (length * (Float(i) + 0.5) / Float(count)) + n * 0.44
            sign("東\(hall)", p.x, base + 2.47, p.y, yaw: yaw, width: 2.1)
        }
    }

    // Distances are local to the wall. Positive depth faces the exhibition floor.
    private func annexEntrance(_ gate: FreightGate, pedestrian: Bool = false) {
        func piece(_ l:Float,_ r:Float,_ y:Float,_ top:Float,_ a:Float,_ b:Float,_ material:Mat,_ solid:Bool = false) {
            prism([gate.point(l,a),gate.point(r,a),gate.point(r,b),gate.point(l,b)],y,top,material,solid:solid)
        }
        if pedestrian {
            // Closed pairs seen along the angled outer walls. Model the
            // hardware on both faces of the existing collision wall.
            for side:Float in [-1,1] {
                func trim(_ l:Float,_ r:Float,_ y:Float,_ top:Float,_ a:Float,_ b:Float,_ mat:Mat) {
                    piece(l,r,y,top,side*a,side*b,mat)
                }
                trim(-0.95,0.95,0,2.32,0.248,0.31,.eastSteel)
                for leaf:Float in [-1,1] {
                    trim(leaf*0.015,leaf*0.89,0.07,2.25,0.31,0.33,.concrete)
                    trim(leaf*0.08,leaf*0.75,0.95,1.02,0.33,0.39,.steel)
                    trim(leaf*0.015,leaf*0.89,0.08,0.25,0.33,0.34,.steel)
                }
                trim(-0.32,0.32,2.54,2.94,0.25,0.39,.steel)
                trim(-0.28,0.28,2.58,2.9,0.39,0.405,.teal)
                trim(-0.12,0.12,2.59,2.89,0.405,0.415,.light)
            }
            return
        }
        freightGates.append(gate)
        let half = gate.opening.width/2, clear = gate.opening.clearWidth/2
        let h = gate.opening.height
        for side:Float in [-1,1] {
            piece(side*clear,side*half,0,h, -0.29,0.29,.eastSteel,true)
            piece(side*clear,side*(half+0.15),0,h,0.29,0.38,.steel)
            piece(side*(clear+0.04),side*(clear+0.12),0,h,0.38,0.4,.dark)
            piece(side*(half+0.12),side*(half+0.27),0,1.18,0.32,0.51,.red)
            piece(side*(half+0.12),side*(half+0.27),1,1.08,0.32,0.52,.hallBase)
            piece(side*3.48,side*3.58,0.079,0.09,-7.8,-0.28,.safetyYellow)
        }
        piece(-4.28,4.28,h,6.49,-0.78,0.42,.annexMetal)
        piece(-4.29,4.29,h,5.99,-0.79,0.44,.steel)
        piece(-3.69,3.69,0.077,0.082,-0.46,0.32,.steel)
        piece(-3.68,3.68,0.08,0.085,-1.03,-0.58,.annexGrate)
        piece(-3.55,3.55,0.079,0.09,-7.82,-7.72,.safetyYellow)
        for i in 0..<7 {
            let x = Float(i)-3
            let a = gate.point(x-0.43,-2.48), b = gate.point(x+0.43,-1.63)
            beams.append(Beam(p0:V3(a.x,0.079,a.y),p1:V3(b.x,0.079,b.y),width:0.1,height:0.011,mat:.safetyYellow))
        }
        let inner = gate.point(0,2.21), outer = gate.point(0,-0.81)
        sign(gate.name,inner.x,6.76,inner.y,yaw:gate.yaw,width:3.55)
        sign(gate.name,outer.x,6.22,outer.y,yaw:gate.yaw + .pi,width:2.55)
    }

    private func buildEastLot() {
        let p = EastLot.point
        func slab(_ u:Float,_ v:Float,_ w:Float,_ h:Float,_ y:Float,_ top:Float,_ mat:Mat,_ solid:Bool = false) {
            prism(EastLot.strip(u,v,w,h),y,top,mat,solid:solid)
        }
        func line(_ a:P2,_ b:P2,_ w:Float = 0.13,_ mat:Mat = .lotStripe,_ y:Float = 0.109) {
            ribbons.append(Ribbon(line:[a,b],width:w,y:y,thickness:0,mat:mat))
        }
        // Keep the hall apron below the shutter thresholds. The service
        // lane ties into the existing road behind East 7.
        slab(0.24,-141,19.9,254,0.008,0.073,.lotAsphalt)
        slab(8,-158,12.2,290,0.01,0.075,.asphalt)
        for v in stride(from:Float(-141),to:126,by:8) {
            line(p(13,v),p(13,v+3),0.13,.lotStripe,0.086)
        }
        for u:Float in [8.25,17.7] {
            for (a,b) in [(Float(-143),Float(-92)),(-81,-11),(4,86),(97,127)] {
                line(p(u,a),p(u,b),0.14,.lotStripe,0.088)
            }
        }
        let outline = [p(22,-338),p(148.4,-354),p(148.4,33.5),p(88.63,135),p(22,135)]
        prism(outline,0.015,0.097,.lotAsphalt)
        area(EastLot.name,"東棟屋外臨時駐車場",0,outline,.outdoor,label:false)
        slab(117,-337,25,138,0.097,0.102,.concrete)
        for (a,b) in [(Float(-155),Float(-146)),(-91,-83),(-6,1),(23,30),(87,96),(124,132)] {
            slab(17.8,a,8,b-a,0.025,0.098,.lotAsphalt)
        }
        // The pedestrian opening in Link Space is offset from the parking
        // aisle. Continue the crossing along the building side of the lane.
        slab(3.1,-5.7,3.1,22.9,0.073,0.087,.paving)
        slab(0.26,13.9,2.84,3.3,0.073,0.087,.paving)
        slab(6.2,-5.7,1.8,6.4,0.073,0.087,.paving)
        for i in 0..<9 {
            let u = 8.6+Float(i)*1.06
            line(p(u,-5.5),p(u,0.5),0.5,.lotStripe,0.093)
        }
        let heading = atan2(EastLot.out.x,EastLot.out.y)
        let linkDoor = p(0.42,15.5)
        slab(0.25,12.7,0.15,5.6,2.86,3.86,.steel)
        sign("リンクスペース  Link Space",linkDoor.x,3.36,linkDoor.y,yaw:heading,width:5.22)
        let direction = p(0.45,-2)
        slab(0.25,-4.8,0.17,5.6,3.12,4.16,.steel)
        sign("←  東7・8  East Halls",direction.x,3.64,direction.y,yaw:heading,width:5.3)
        for v:Float in [2,9] {
            line(p(4.6,v-1.2),p(4.6,v+0.67),0.18)
            for du:Float in [-0.51,0.51] { line(p(4.6+du,v+0.14),p(4.6,v+1.05),0.2) }
        }
        // Survey imagery shows full paint at the inboard rows, short
        // registration marks on the water side and a clipped last block.
        let blocks:[(Float,Int)] = [(-332,52),(-190,40),(-82,30),(1,8),(30,38)]
        for (start,count) in blocks {
            for row in 0...6 {
                let center = 25.5+Float(row)*17
                let sides:[Float] = row == 0 ? [1] : [-1,1]
                for side in sides {
                    let x = center+side*2.5
                    var first:Float?, last:Float?
                    for j in 0..<count {
                        let v = start+Float(j)*2.5
                        if x+2.5>EastLot.shore(v+2.5)-8 { break }
                        if v < -198 && x>116 { continue }
                        if row==0 && ((v > -161 && v < -86) || (v > -14 && v < 33) || (v > 85 && v < 98)) { continue }
                        let index = parkingBays.count
                        let hash = (index*7919 + j*j*97 + row*113)%997
                        let busy = (v > -190 && v < -142) || (v > -25 && v < 55)
                        let occupied = hash < (busy ? 165 : 22)
                        let bay = ParkingBay(u:x,v:v+1.25,facing:side,car:occupied ? hash : nil)
                        parkingBays.append(bay)
                        if occupied {
                            solids.append(Solid(pts:EastLot.strip(x-2.22,v+0.37,4.44,1.76),y0:0.1,y1:1.47))
                        }
                        let length:Float = row<=2 ? 5 : 0.64
                        let outer = center+side*5
                        if last != v { line(p(outer,v),p(outer-side*length,v)) }
                        line(p(outer,v+2.5),p(outer-side*length,v+2.5))
                        if row>2 { line(p(center,v),p(center,v+0.34),0.11) }
                        if first == nil { first = v }
                        last = v+2.5
                    }
                    if row<=2, let a = first, let b = last {
                        line(p(center,a),p(center,b),0.105,.lotStripe,0.112)
                    }
                }
            }
        }
        // Low concrete seawall, galvanized edge rails and expansion joints.
        func barrier(_ a:P2,_ b:P2,_ height:Float,_ quay:Bool) {
            let length = simd_distance(a,b)
            let dir = (b-a)/length, n = P2(-dir.y,dir.x)
            let w:Float = quay ? 0.38 : 0.18
            let poly = Poly.normalized([a-n*w,b-n*w,b+n*w,a+n*w])
            prism(poly,quay ? -0.55 : 0,quay ? 0.53 : 0.28,.concrete,solid:false)
            solids.append(Solid(pts:poly,y0:0,y1:height))
            func rail(_ y:Float,_ width:Float,_ h:Float,_ mat:Mat) {
                beams.append(Beam(p0:V3(a.x,y,a.y),p1:V3(b.x,y,b.y),width:width,height:h,mat:mat))
            }
            rail(height-0.07,0.08,0.07,.rail)
            rail(0.82,0.05,0.05,.steel)
            if !quay { rail(0.31,0.045,0.045,.steel) }
            let posts = Int(ceil(length/2.4))
            for i in 0...posts {
                let q = a+dir*(Float(i)*length/Float(posts))
                box(q.x-0.045,q.x+0.045,0.22,height,q.y-0.045,q.y+0.045,.rail,solid:false)
            }
        }
        let edge = p(148.4,33.5)
        barrier(p(148.4,-356),edge,1.42,true)
        barrier(edge,p(85.1,141),1.42,true)
        for (a,b) in [(Float(-189),Float(-155)),(-146,-91),(-83,-6),(1,23),(30,87),(96,124)] {
            barrier(p(20.6,a),p(20.6,b),1.54,false)
            slab(18.4,a,2.1,b-a,0.07,0.13,.grass)
        }
        // Entry huts and their projecting canopies at the two cross aisles.
        for v:Float in [-141,-13] {
            slab(22.3,v,3.7,5.4,0.09,2.96,.wallPanel,true)
            slab(22.24,v-0.06,3.82,5.52,1.17,2.59,.darkGlass)
            slab(21.6,v-0.61,5.1,6.62,2.96,3.21,.steel)
            for u:Float in [22.22,25.94] {
                for z:Float in [0,2.68,5.31] { slab(u,v+z,0.13,0.13,0.12,2.97,.steel) }
            }
            slab(25.98,v+1,0.1,1.28,0.1,2.6,.steel)
            slab(26.08,v+1.09,0.045,1.1,0.18,2.48,.darkGlass)
            slab(26.13,v+1.2,0.06,0.07,0.9,1.36,.rail)
            slab(26.04,v+3.1,0.44,1.85,1.03,1.18,.steel)
            let back = p(26.14,v+2.7)
            sign("P  東棟屋外臨時駐車場",back.x,3.58,back.y,yaw:atan2(EastLot.out.x,EastLot.out.y),width:4.2)
            for dz:Float in [0.5,4.8] { slab(26,v+dz,0.12,0.14,3.2,4.01,.steel) }
            let q = p(21.92,v+2.7)
            sign("P  東棟屋外臨時駐車場",q.x,3.58,q.y,yaw:atan2(-EastLot.out.x,-EastLot.out.y),width:4.2)
            slab(22,v+0.5,0.12,0.14,3.2,4.01,.steel)
            slab(22,v+4.8,0.12,0.14,3.2,4.01,.steel)
        }
        for u:Float in [21.4,76.5,143.5] {
            for v in stride(from:Float(-316),through:119,by:48) {
                guard u+2 < EastLot.shore(v), !(u<22 && v < -189) else { continue }
                let q = p(u,v)
                columns(xs:[q.x],zs:[q.y],0,10.4,size:0.17,round:true,mat:.steel)
                slab(u-0.26,v-0.26,0.52,0.52,0.08,0.76,.concrete,true)
                slab(u-1.4,v-0.08,2.8,0.16,10.18,10.3,.steel)
                for d:Float in [-1.4,1.4] {
                    slab(u+d-0.42,v-0.24,0.84,0.48,10.03,10.23,.eastSteel)
                    slab(u+d-0.37,v-0.2,0.74,0.4,10,10.03,.light)
                }
            }
        }
    }

    private func buildNewEast() {
        func ex(_ z: Float) -> Float { 625.1 - 0.6165 * z }
        func wx(_ z: Float) -> Float { 558.6 - 0.3155 * z }
        let zs: Float = -15.5, zn: Float = 8.2, z7: Float = -135.5, z8: Float = 68.2, z8n: Float = 79.3
        let xw: Float = 573, ke = simd_length(P2(0.6165,1)), kw = simd_length(P2(0.3155,1))
        let rightNormal = P2(-1,-0.6165)/ke, leftNormal = P2(1,0.3155)/kw
        let c7:Float = -72.5, d7:Float = -73.8, a8:Float = 53.6, b8:Float = 53.2

        let connector = pts(545, -13, 565, -13, 565, 13, 545, 13)
        let link = pts(565, zs, ex(zs), zs, ex(zn), zn, 565, zn)
        let east7 = pts(xw, zs, ex(zs), zs, ex(-111.5), -111.5, 693, -111.5, 693, z7, xw, z7)
        let east8 = pts(602.5, zn, 556, zn, wx(z8), z8, ex(z8), z8, ex(31), 31, 602.5, 31)
        overlay(connector, .paving)
        for x in stride(from: Float(547), through: 558.5, by: 1.1) {
            box(x, x + 0.55, 0.06, 0.08, -9, 2, .light, solid: false)
        }
        shelter([P2(541, -3.75), P2(565, -3.75)], y: 0, width: 12, height: 4.4)
        overlay(link, .annexFloor)
        overlay(east7, .annexFloor)
        overlay(east8, .annexFloor)

        wallZ(x: 565, zs, zn, 0, 4.4, .wallPanel, doors: [Door(-3.25, 9, 3.2)])
        wallZ(x: 565, zs, zn, 4.4, 12, .khaki)
        box(563.2, 565, 4.2, 4.4, -9, 2.5, .wallPanel, solid: false)
        annexServices(link, section: .link, rows: [-12.5, -6.5, -0.5, 5.5], cross: [579, 594, 609])
        let ne = PlanWalls.ne
        rooms(565, 574, 1.7, zn, ne, top: 4.7)
        rooms(565, 574, zs, -9, ne, top: 4.7)
        rooms(611.6, 629, zs, -7.6, ne, top: 4.4, bare: true)
        rooms(611.6, 619, 0.2, zn, ne, top: 4.4, bare: true)
        for block in [pts(611.6, zs, ex(zs), zs, ex(-7.6), -7.6, 611.6, -7.6), pts(611.6, 0.2, ex(0.2), 0.2, ex(zn), zn, 611.6, zn)] {
            prism(block, 4.4, 4.7, .wallPanel, solid: false)
        }
        wall(P2(ex(zs), zs), P2(ex(zn), zn), 0, 12, .khaki, doors: [Door((-2.3 - zs) * ke, 4, 2.6)])
        annexRoofs.append(AnnexRoof(section:.link,outline:Poly.normalized(link)))
        sign("商談室 (1)(2)  Meeting Rooms", 620.5, 3, -7.2, yaw: south, width: 7)
        sign("トイレ  Toilets", 611.2, 3, 4.2, yaw: west, width: 4)

        let h7: Float = 13
        let visitor = { (c: Float) in Door(c, 8, 3.2) }
        func at(_ c: Float) -> Door { Door(c, FreightGate.Opening.annex.width, FreightGate.Opening.annex.height) }
        wallX(z: zs, xw, ex(zs), 0, h7, .khaki, doors: [Door(581.4, 10.5, 3.2), Door(595.5, 10.5, 3.2), Door(607, 5.6, 3.2)])
        wall(P2(ex(zs), zs), P2(ex(z7), z7), 0, h7, .khaki, doors: [at((zs - d7) * ke)])
        wallX(z: z7, xw, ex(z7), 0, h7, .khaki, doors: [at(618), at(648)])
        wallZ(x: xw, -78, -40, 0, h7, .khaki, doors: [at(c7)])
        box(563.3, 574, 0, 4.4, z7, -132.2, .hallBase)
        box(563.3, 574, 4.4, h7, z7, -132.2, .khaki)
        rooms(563.3, 574, -132.2, -78, ne, top: h7, mat: .khaki, open: [[572, 574.3, -92.2, -90], [572, 574.3, -101.8, -100.2]])
        rooms(566, 574, -40, zs, ne, top: 4.4, open: [[572.6, 574.4, -24.5, -22.7]], bare: true)
        wall(P2(564.6, zs), P2(571.2, -40), 0, 4.4, .khaki)
        wallX(z: -40, 571.2, xw, 0, 4.4, .khaki)
        prism(pts(693, -111.5, ex(-111.5), -111.5, ex(z7), z7, 693, z7), 0, h7, .concrete)
        prism(pts(xw, zs, 564.6, zs, 571.2, -40, xw, -40), 4.4, h7, .khaki)
        annexRoofs.append(AnnexRoof(section:.seven,outline:Poly.normalized(pts(564.6, zs, ex(zs), zs, ex(z7), z7, 563.3, z7, 563.3, -78, xw, -78, xw, -40, 571.2, -40))))
        box(566, xw, 6.4, 6.8, -78, -40, .roof, solid: false)
        for (a, b) in [(Float(655), Float(691.4)), (625.7, 637.5), (xw, 608.2)] {
            box(a, b, 0, 6, -141.8, z7 - 0.3, .concrete)
        }
        prism(pts(694, z7 - 0.3, ex(z7) + 1.5, z7 - 0.3, ex(z7) + 1.5, -144.3, 694, -144.3), 0, 6, .concrete)
        for (a, b) in [(Float(637.5), Float(655)), (608.2, 625.7)] {
            box(a, b, 6.4, 6.8, -144.3, z7 - 0.3, .roof, solid: false)
        }
        annexServices(east7, section: .seven,
                      rows: (1...19).map { z7 + 9 + Float($0 - 1) * 6 },
                      cross: (0..<8).map { 579 + Float($0) * 15 })
        annexGallery(P2(ex(zs), zs), P2(xw, zs), hall: 7, vents: true)
        annexGallery(P2(xw, zs), P2(xw, -78), hall: 7, vents: false)
        annexGallery(P2(574, -78), P2(574, z7), hall: 7, vents: false)
        annexGallery(P2(xw, z7), P2(693, z7), hall: 7, vents: false)
        annexGallery(P2(ex(-111.5), -111.5), P2(ex(zs), zs), hall: 7, vents: false)
        annexEntrance(FreightGate(name:"東7-A",center:P2(648,z7),inward:P2(0,1)))
        annexEntrance(FreightGate(name:"東7-B",center:P2(618,z7),inward:P2(0,1)))
        annexEntrance(FreightGate(name:"東7-C",center:P2(xw,c7),inward:P2(1,0)))
        annexEntrance(FreightGate(name:"東7-D",center:P2(ex(d7),d7),inward:rightNormal))
        for z:Float in [-18.5,-36.5,-64.5,-82.5,-103.5] {
            annexEntrance(FreightGate(name:"",center:P2(ex(z),z),inward:rightNormal),pedestrian:true)
        }
        sign("主催者事務室  Organizer Office", xw + 0.4, 3, -28, yaw: east, width: 7)
        sign("トイレ  Toilets", xw + 0.4, 3, -105, yaw: east, width: 4)
        sign("給湯室  Kitchenette", xw + 0.4, 3, -84, yaw: east, width: 4)

        let h8: Float = 12
        wallX(z: zn, 556, 602.5, 0, h8, .khaki, doors: [visitor(581.3), visitor(594.2)])
        rooms(602.5, 612, zn, 20, ne, top: 4.4, open: [[601.8, 603.4, 9.5, 14]], bare: true)
        rooms(602.5, 605.5, 20, 30, ne, top: 4.4, bare: true)
        prism(pts(602.5, zn, ex(zn), zn, ex(31), 31, 602.5, 31), 4.4, h8, .khaki)
        overlay(pts(602.5, zn, ex(zn), zn, ex(31), 31, 602.5, 31), .lobbyFloor)
        wall(P2(ex(zn), zn), P2(ex(z8n), z8n), 0, h8, .khaki, doors: [at((b8 - zn) * ke)])
        wall(P2(wx(zn), zn), P2(wx(z8n), z8n), 0, h8, .khaki, doors: [at((a8 - zn) * kw)])
        let room = { (c: Float) in Door(c, 1.8, 2.2) }
        wallX(z: z8, wx(z8), ex(z8), 0, h8, .khaki, doors: [room(571), room(562.5), room(549.5), room(544.5)])
        wallX(z: z8n, wx(z8n), ex(z8n), 0, h8, .khaki)
        for x in [Float(573), 564.5, 556, 547.7] { wallZ(x: x, z8, z8n, 0, 4.4, .wallPanel, t: 0.3) }
        prism(pts(wx(z8), z8 + 0.3, ex(z8), z8 + 0.3, ex(z8n), z8n, wx(z8n), z8n), 4.4, 4.7, .ceiling, solid: false)
        overlay(pts(wx(z8), z8, ex(z8), z8, ex(z8n), z8n, wx(z8n), z8n), .lobbyFloor)
        for cx in [Float(568.75), 560.25, 551.85] { meetingTable(cx, 70.5, 77) }
        for cx in [Float(621.3), 627.2] { meetingTable(cx, -13.9, -9.2) }
        annexRoofs.append(AnnexRoof(section:.eight,outline:Poly.normalized(pts(556, zn, ex(zn), zn, ex(z8n), z8n, wx(z8n), z8n))))
        annexServices(east8, section: .eight,
                      rows: (0..<9).map { zn + 3 + Float($0) * 6 }, cross: [550.5, 565.5, 580.5, 595.5])
        annexGallery(P2(556, zn), P2(602.5, zn), hall: 8, vents: true)
        annexGallery(P2(602.5, zn), P2(602.5, 31), hall: 8, vents: false)
        annexGallery(P2(ex(31), 31), P2(ex(z8), z8), hall: 8, vents: false)
        annexGallery(P2(ex(z8), z8), P2(wx(z8), z8), hall: 8, vents: true)
        annexGallery(P2(wx(z8), z8), P2(556, zn), hall: 8, vents: false)
        sign("商談室 (1)(2)(3)  Meeting Rooms", 560, 3, z8 - 0.4, yaw: north, width: 9)
        annexEntrance(FreightGate(name:"東8-A",center:P2(wx(a8),a8),inward:leftNormal))
        annexEntrance(FreightGate(name:"東8-B",center:P2(ex(b8),b8),inward:rightNormal))
        for z:Float in [33.5,47.6,59.1] {
            annexEntrance(FreightGate(name:"",center:P2(ex(z),z),inward:rightNormal),pedestrian:true)
        }
        for z:Float in [46.8,60.3] {
            annexEntrance(FreightGate(name:"",center:P2(wx(z),z),inward:leftNormal),pedestrian:true)
        }
        sign("主催者事務室  Organizer Office", 602.1, 3, 14, yaw: west, width: 6)
        sign("トイレ  Toilets", 602.1, 3, 24, yaw: west, width: 4)

        sign("東7  East 7", 583.5, 6.2, zs + 0.5, yaw: south)
        sign("東7  East 7", 608, 6.2, zs + 0.5, yaw: south)
        sign("東8  East 8", 588, 6.2, zn - 0.5, yaw: north)

        area("East 7", "東7", 0, east7, .east)
        area("East 8", "東8", 0, east8, .east)
        area("East 8 Meeting Rooms", "東8 商談室", 0, pts(wx(z8), z8, ex(z8), z8, ex(z8n), z8n, wx(z8n), z8n), .east, label: false)
        area("Link Space", "リンクスペース", 0, pts(545, -13, 565, -13, 565, zs, ex(zs), zs, ex(zn), zn, 565, zn, 565, 13, 545, 13), .east, label: false)
    }

    // Yurikamome's station plan shows three flights on the inner side
    // of each street exit, and a single uninterrupted escalator outside.
    private func stationExit(stairZ:Float, side:Float) {
        let d = World.deck, motor = stairZ+side*2.1, center = stairZ+side*0.93
        let low = center-2.15, high = center+2.15
        let exit = side > 0 ? "2A" : "1A"
        for level in 0...1 {
            area("Station Exit "+exit,"東京ビッグサイト駅 "+exit+"出口",level,
                 rect(level == 0 ? -144.1 : -133,-127,low,high),.outdoor,label:false)
        }
        floor(rect(-128.8,-127,low,high),y:d,.deck,rail:false)
        let h1 = d-1.92, h2 = d-3.84
        let profile:[(Float,Float)] = [(-127,d),(-128.8,d),(-132.64,h1),(-134.24,h1),
                                       (-138.08,h2),(-139.68,h2),(-143.2,0)]
        func member(_ a:V3,_ b:V3,_ w:Float,_ h:Float,_ material:Mat) {
            beams.append(Beam(p0:a,p1:b,width:w,height:h,mat:material))
        }
        for (i,pair) in zip(profile,profile.dropFirst()).enumerated() {
            let ((a,y),(b,h)) = pair
            if h < y {
                stairs(from:P2(a,stairZ),to:P2(b,stairZ),width:2.4,y0:y,y1:h,hollow:true,soffit:0.45,nosingDepth:0.026)
                member(V3(a,y-0.38,stairZ),V3(b,h-0.38,stairZ),2.4,0.3,.concrete)
            } else {
                if i > 0 {
                    floor(rect(b,a,stairZ-1.2,stairZ+1.2),y:y,.stair,thickness:0.38,rail:false)
                    for z in [stairZ-1.08,stairZ+1.08] {
                        member(V3(a,y+0.95,z),V3(b,y+0.95,z),0.07,0.07,.rail)
                    }
                }
                overlay(rect(b+0.22,b+0.76,stairZ-1,stairZ+1),.safetyYellow,y:y+0.008,t:0.012)
            }
            // The two profiles differ at each landing. Keep a physical
            // divider along the stair rather than allowing lateral drops.
            for offset:Float in [-1.18,1.18] {
                let z = stairZ+side*offset
                let pane:Mat = offset < 0 ? .clearPane : .steel
                member(V3(a,y-0.32,z),V3(b,h-0.32,z),0.13,0.59,.truss)
                member(V3(a,y+0.27,z),V3(b,h+0.27,z),0.055,0.82,pane)
                member(V3(a,y+1.09,z),V3(b,h+1.09,z),0.095,0.08,.rail)
                rampSolid(P2(a,z),P2(b,z),width:0.12,y0:y+1.12,y1:h+1.12,hollow:true,conveyor:0,soffit:1.6)
            }
        }
        escalator(from:P2(-141.9,motor),to:P2(-128.8,motor),y0:0,y1:d,lanes:1)
        let divider = stairZ+side*1.18
        columns(xs:[-127.12],zs:[divider],d,d+1.15,size:0.21,round:true,mat:.steel)
        box(-127.02,-126.998,d+0.63,d+1.04,divider-0.065,divider+0.065,.dark,solid:false)
        let outer = motor+side*0.92
        rampSolid(P2(-142,outer),P2(-128.8,outer),width:0.14,y0:1.12,y1:d+1.12,hollow:true,conveyor:0,soffit:2)
        box(-128.8,-127,d,d+1.12,outer-0.07,outer+0.07,.glass)
        overlay(rect(-144,-143.46,low+0.12,high-0.12),.safetyYellow,y:0.012,t:0.015)
        overlay(rect(-128.06,-127.52,motor-0.76,motor+0.76),.safetyYellow,y:d+0.038,t:0.014)

        // The first roof bays are level above the comb plate. Transverse
        // aluminium ribs carry a shallow translucent vault down to grade.
        func spring(_ x:Float) -> Float {
            3.02+d*max(0,min(1,(x+143.2)/14.4))
        }
        func arch(_ x:Float,_ j:Int) -> V3 {
            let t = Float(j)/5-1
            return V3(x,spring(x)+0.35*(1-t*t),center+2.16*t)
        }
        let spans:[Float] = [-126.48,-128.8,-132.4,-136,-139.6,-143.2,-145]
        for (i,x) in spans.enumerated() {
            for z in [low,high] {
                let base = max(0,spring(x)-(i == 2 || i == 4 ? 3.92 : 3.36))
                box(x-0.082,x+0.082,base,spring(x),z-0.09,z+0.09,.steel)
                if i == 2 || i == 4 {
                    box(x-0.19,x+0.19,0,base+0.14,z-0.19,z+0.19,.concrete)
                }
            }
            for j in 0..<10 {
                member(arch(x,j),arch(x,j+1),0.1,0.09,.steel)
            }
            if i == 0 { continue }
            let last = spans[i-1]
            for j in 0..<10 {
                stationVault.append((arch(last,j),arch(x,j),arch(x,j+1),arch(last,j+1)))
            }
            for j in [0,5,10] {
                let drop = V3(0,j == 5 ? 0.06 : 0.13,0)
                member(arch(last,j)-drop,arch(x,j)-drop,j == 5 ? 0.085 : 0.16,drop.y+0.04,.steel)
            }
            let mid = (x+last)/2
            for j in 0..<10 { member(arch(mid,j),arch(mid,j+1),0.052,0.06,.steel) }
            member(arch(mid+0.5,5)-V3(0,0.13,0),arch(mid-0.5,5)-V3(0,0.13,0),0.12,0.07,.light)
        }
    }

    // Gate apron, exit 2B, pier link and the oblique station deck. Mitre
    // both roof edges at each bend so there are no overlapping soffits.
    private func stationShelters() {
        let d = World.deck
        func rail(_ a:P2,_ b:P2,_ y:Float,_ w:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(a.x,d+y,a.y),p1:V3(b.x,d+y,b.y),width:w,height:h,mat:mat))
        }
        func run(_ a:P2,_ b:P2,_ start:P2,_ end:P2,_ half:Float,_ level:Float,
                 station:Bool, skip:[Float] = []) {
            let length = simd_distance(a,b), axis = (b-a)/length
            let normal = P2(-axis.y,axis.x)
            let count = Int((length/5.6).rounded())
            let bay = length/Float(count)
            func edge(_ offset:Float,_ w:Float,_ y:Float,_ h:Float,_ mat:Mat) {
                rail(a+start*offset,b+end*offset,y,w,h,mat)
            }
            prism([a-start*half,b-end*half,b+end*half,a+start*half],d+level,d+level+0.23,
                  station ? .truss : .canopy,solid:false)
            for side:Float in [-1,1] {
                edge(side*half,0.12,level-0.07,0.39,.steel)
                edge(side*(half-0.22),0.18,level-0.17,0.18,.truss)
            }
            if station {
                for j in -8...8 { edge(Float(j)*0.31,0.014,level-0.012,0.02,.steel) }
            }
            for i in 0..<count {
                let c = a+axis*((Float(i)+0.5)*bay)
                for side:Float in [-1,1] {
                    let lamp = c+normal*(side*1.28)
                    rail(lamp-axis*0.69,lamp+axis*0.69,level-0.06,0.24,0.07,.steel)
                    rail(lamp-axis*0.62,lamp+axis*0.62,level-0.085,0.16,0.03,.light)
                }
                if i == 0 { continue }
                let cross = a+axis*(Float(i)*bay)
                rail(cross-normal*half,cross+normal*half,level-0.12,0.12,0.13,.truss)
                // Raised mast and paired tension rods visible above the canopy.
                if !station || a == P2(-97.6,-152.5) {
                    let top = level+1.69
                    columns(xs:[cross.x],zs:[cross.y],d+level+0.21,d+top,size:0.105,round:true,mat:.canopy)
                    for s:Float in [-1,1] {
                        let foot = cross+normal*(s*(half-0.14))
                        beams.append(Beam(p0:V3(cross.x,d+top-0.26,cross.y),p1:V3(foot.x,d+level+0.22,foot.y),width:0.05,height:0.05,mat:.canopy))
                    }
                }
                for side:Float in [-1,1] {
                    let p = cross+normal*(side*(half-0.22))
                    // Leave the outside of each junction open for through traffic.
                    if skip.contains(where:{ abs(p.y-$0)<3.7 }) { continue }
                    columns(xs:[p.x],zs:[p.y],d,d+level-0.14,size:0.2,round:!station,mat:station ? .steel : .canopy)
                    columns(xs:[p.x],zs:[p.y],d,d+0.32,size:0.32,round:!station,mat:.truss)
                }
            }
        }
        let x = P2(1,0), z = P2(0,1)
        let gate = P2(-123.5,-175), turn = P2(-123.5,-152.5)
        let bend = P2(-97.6,-152.5), plaza = P2(-46.8,-99.5)
        let diagonal = simd_normalize(plaza-bend)
        let joint = P2(-diagonal.y/(1+diagonal.x),1)
        run(P2(-146.6,-175),gate,z,z-x,2.98,3.26,station:true)
        run(P2(-123.5,-213),P2(-123.5,-177.98),-x,-x,2.98,3.26,station:true,skip:[-197.63])
        run(gate,turn,z-x,-x+z,2.98,3.26,station:true)
        run(turn,bend,z-x,joint,2.98,3.26,station:true)
        run(bend,plaza,joint,z/diagonal.x,2.98,3.26,station:true)
        // Supports at the two open corners sit clear of the stair mouths.
        columns(xs:[-126.26,-120.74],zs:[-177.76,-172.24,-155.26,-149.74],d,d+3.26,size:0.22,mat:.steel)
        columns(xs:[-126.26,-120.74],zs:[-200.32,-194.94,-212.8],d,d+3.26,size:0.22,mat:.steel)
        rail(P2(-124.55,-174),P2(-124.55,-196.7),0.012,0.3,0.015,.safetyYellow)
        rail(P2(-124.55,-196.7),P2(-128.04,-196.7),0.012,0.3,0.015,.safetyYellow)
        let guidance = [P2(-146.6,-174),P2(-124.55,-174),P2(-124.55,-153.5),P2(-127.97,-153.5)]
        for (a,b) in zip(guidance,guidance.dropFirst()) {
            rail(a,b,0.012,0.3,0.015,.safetyYellow)
        }
        for p in guidance.dropFirst() {
            box(p.x-0.29,p.x+0.29,d+0.01,d+0.03,p.y-0.29,p.y+0.29,.safetyYellow,solid:false)
        }
        // White plaza fascia continues into the Event Plaza aisle. The
        // narrower return meets the spring line of the last bridge arch.
        run(P2(-44,-116.3),P2(-44,-30),-x,-x,2.8,3.4,station:false,skip:[-99.5,-70.2])
        run(P2(-95,-67.5),P2(-46.8,-67.5),z,z,2.82,3.4,station:false)
        run(P2(-41.2,-114.5),P2(-10.2,-114.5),z,z,2.3,3.4,station:false)
        box(-10.2,-5.6,d+3.29,d+3.53,-119,-112.2,.canopy,solid:false)
        columns(xs:[-9.63,-6.17],zs:[-112.7],d,d+3.29,size:0.175,round:true,mat:.canopy)
        rail(P2(-10.2,-112.7),P2(-5.6,-112.7),3.16,0.14,0.14,.truss)
        func suspended(_ text:String,_ center:P2,_ facing:P2,_ width:Float) {
            let along = P2(-facing.y,facing.x)
            let tip = along*(width/2)
            rail(center-tip,center+tip,2.48,0.09,0.57,.dark)
            for k:Float in [-0.36,0.36] {
                let p = center+along*(k*width)
                box(p.x-0.024,p.x+0.024,d+3.04,d+3.26,p.y-0.024,p.y+0.024,.steel,solid:false)
            }
            let front = center+facing*0.054
            sign(text,front.x,d+2.765,front.y,yaw:atan2(facing.x,facing.y),width:width,height:0.57)
        }
        // Facing +Z from the gates, the +X turn to the hall is on the left.
        suspended("← 1A",P2(-125.54,-193.4),z,1.26)
        suspended("↑ 1B  TFTビル  TFT Building",P2(-122.85,-193.4),z,3.94)
        suspended("← 2B  東京ビッグサイト  Tokyo Big Sight",P2(-122.85,-157),-z,3.94)
        suspended("2A →",P2(-125.54,-157),-z,1.26)
        suspended("↑ 2B  東京ビッグサイト  Tokyo Big Sight",P2(-119.5,-152.5),-x,4.4)
        suspended("ゆりかもめ  東京ビッグサイト駅  Tokyo Big Sight Station",plaza-diagonal*4,diagonal,4.7)
    }

    private func shelter(_ line: [P2], y: Float, width: Float = 5, height: Float = 3.4) {
        ribbons.append(Ribbon(line: line, width: width + 0.6, y: y + height + 0.15, thickness: 0.15, mat: .canopy))
        ribbons.append(Ribbon(line: line, width: (width + 0.6) * 0.72, y: y + height + 0.38, thickness: 0.25, mat: .canopy))
        ribbons.append(Ribbon(line: line, width: (width + 0.6) * 0.38, y: y + height + 0.55, thickness: 0.2, mat: .canopy))
        for i in 0..<(line.count - 1) {
            let a = line[i], b = line[i + 1]
            let length = simd_distance(a, b)
            guard length > 1 else { continue }
            let dir = (b - a) / length
            let n = P2(-dir.y, dir.x) * (width / 2)
            for side in [Float(-1), 1] {
                let p = a + n * side, q = b + n * side
                beams.append(Beam(p0: V3(p.x, y + height - 0.25, p.y), p1: V3(q.x, y + height - 0.25, q.y), width: 0.18,
                                  height: 0.25, mat: .truss))
                for t in spaced(0, length, 6) {
                    let c = p + dir * t
                    box(c.x - 0.16, c.x + 0.16, y, y + height, c.y - 0.16, c.y + 0.16, .canopy, solid: false)
                }
            }
        }
    }

    private func spaced(_ a: Float, _ b: Float, _ step: Float, skip: [Float] = [], clear: Float = 6) -> [Float] {
        let n = max(Int(((b - a) / step).rounded()), 1)
        return (0...n).map { a + (b - a) * Float($0) / Float(n) }
            .filter { v in !skip.contains { abs($0 - v) < clear } }
    }

    private func columns(xs: [Float], zs: [Float], _ y0: Float, _ y1: Float, size: Float = 0.9, round: Bool = false,
                         mat: Mat = .concrete) {
        for x in xs {
            for z in zs {
                if round {
                    prism((0..<10).map { i in
                        let a = Float(i) / 10 * 2 * .pi
                        return P2(x + cos(a) * size / 2, z + sin(a) * size / 2)
                    }, y0, y1, mat)
                } else {
                    box(x - size / 2, x + size / 2, y0, y1, z - size / 2, z + size / 2, mat)
                }
            }
        }
    }

    private func shutter(_ name: String, x: Float, z: Float, y: Float, width w: Float, height h: Float, yaw: Float) {
        if abs(sin(yaw)) < 0.5 {
            box(x - w / 2, x + w / 2, y, y + h, z - 0.06, z + 0.06, .shutter, solid: false)
            box(x - w / 2 - 0.3, x + w / 2 + 0.3, y + h, y + h + 0.3, z - 0.12, z + 0.12, .steel, solid: false)
        } else {
            box(x - 0.06, x + 0.06, y, y + h, z - w / 2, z + w / 2, .shutter, solid: false)
            box(x - 0.12, x + 0.12, y + h, y + h + 0.3, z - w / 2 - 0.3, z + w / 2 + 0.3, .steel, solid: false)
        }
        sign(name, x + sin(yaw) * 0.1, y + h + 1.1, z + cos(yaw) * 0.1, yaw: yaw, width: 4)
    }

    // Section through the truck yard. The loading rooms are under the
    // folded eave. Only the outer lip projects beyond the shutter line.
    private func eastYardRoof(_ a:Float,_ b:Float,_ far:Float,_ s:Float) {
        let mid = (a+b)/2
        func fold(_ x:Float,_ width:Float,_ u:Float,_ y:Float,_ v:Float,_ h:Float,_ mat:Mat) {
            beams.append(Beam(p0:V3(x,y,far+s*u),p1:V3(x,h,far+s*v),width:width,height:0.22,mat:mat))
        }
        yardEnds.append((eastX(a),far,s,-1))
        yardEnds.append((eastX(b),far,s,1))
        let span = (b-a)*eastScale
        box(a,b,8,8.2,far,far+s*0.9,.steel,solid:false)
        fold(mid,span,0.9,8,0.36,9.92,.hallWall)
        fold(mid,span,0.36,9.92,3.05,14.4,.annexMetal)
        box(a,b,14.36,14.67,far,far+s*3.05,.roof,solid:false)
        box(a,b,14.4,14.93,far+s*2.95,far+s*3.14,.steel,solid:false)
        for i in 0...30 {
            let x = a+(b-a)*Float(i)/30
            fold(x,0.1,0.92,8,0.38,9.92,.steel)
            fold(x,0.1,0.38,9.92,3.07,14.4,.steel)
        }
    }

    // Hall-facing arcade. Work in metres measured outward from the sign
    // pier, converting x back to the drawing coordinates before registration.
    private func eastArcade(_ pier:Float,_ wall:Float,_ facing:Float,_ side:Float,_ edge:Float) {
        let span = abs(edge-pier)*eastScale
        let door = 9*eastScale, jamb = 3.52*eastScale
        let start = door+jamb+0.58, step = (span-0.5-start)/3
        let depth:Float = 3.28, head:Float = 4.34
        func x(_ u:Float) -> Float { pier+side*u/eastScale }
        func z(_ d:Float) -> Float { wall+facing*d }
        func part(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ front:Float,_ back:Float,_ mat:Mat,_ solid:Bool = false) {
            box(x(a),x(b),low,high,z(front),z(back),mat,solid:solid)
        }
        part(2.95,3.52,0,8,0.25,depth,.concrete,true)
        part(3.52,span,head,5.9,0.25,depth,.concrete)
        part(3.52,span,head-0.06,head,0.26,depth-0.12,.ceiling)
        part(3.52,span,head,head+0.09,depth,depth+0.04,.eastSteel)
        part(3.52,span,5.89,8,0.56,0.74,.wallPanel)
        part(3.52,span,5.87,5.96,0.74,depth+0.03,.steel)
        // Three recessed service bays beyond the main lobby opening.
        part(start,span,0,head,0.25,0.31,.eastAlcove)
        part(start,span,0,0.16,0.31,0.36,.eastSteel)
        for i in 0...3 {
            let u = start+Float(i)*step
            part(u-0.5,u+0.5,0,head,depth-1,depth,.concrete,true)
            part(u-0.51,u+0.51,0,0.21,depth-1.01,depth+0.01,.steel)
        }
        // Match the wall wash in eastAlcove, including the stagger of the north row.
        let pitch:Float = 3.12
        let anchor = eastX(pier)
        let a = anchor+side*start, b = anchor+side*span
        for j in Int((min(a,b)/pitch).rounded(.down))...Int((max(a,b)/pitch).rounded(.down)) {
            let light = side*((Float(j)+0.5)*pitch-anchor)
            guard light>start+0.3 && light<span-0.3 else { continue }
            part(light-0.18,light+0.18,head-0.09,head-0.06,1.17,1.53,.eastSteel)
            part(light-0.13,light+0.13,head-0.10,head-0.09,1.22,1.48,.eastGlow)
        }
        // Recessed closed personnel leaves with a transom light.
        let axis = start+step*2.5
        part(axis-1.17,axis+1.17,0,2.42,0.31,0.38,.eastSteel)
        for hand:Float in [-1,1] {
            part(axis+hand*0.012,axis+hand*1.10,0.04,2.35,0.38,0.41,.wallPanel)
            part(axis+hand*0.12,axis+hand*0.16,0.87,1.19,0.41,0.47,.rail)
        }
        part(axis-0.54,axis+0.54,2.53,2.84,0.31,0.52,.teal)
        part(axis-0.26,axis+0.26,2.57,2.8,0.52,0.54,.light)
        // Keep the registered seven drawing-unit door clear through to the lobby.
        part(3.52,door-jamb,0,head,0.26,0.32,.eastAlcove)
        part(door-jamb-1.02,door-jamb,0,head,depth-1,depth,.concrete,true)
        part(door-jamb,door+jamb,3.21,head,0.25,0.47,.eastAlcove)
        part(door-jamb,door+jamb,3.21,3.31,0.47,0.56,.eastSteel)
        for hand:Float in [-1,1] {
            let u = door+hand*jamb
            part(u-0.06,u+0.06,0,3.21,-0.3,0.56,.eastSteel)
            part(u-0.08,u+0.08,0,1.05,0.56,0.64,.steel)
            let l = door+hand*2
            part(l-0.48,l+0.48,head-0.1,head-0.06,1.5,1.78,.eastGlow)
        }
        part(door-0.65,door+0.65,3.42,3.8,0.47,0.68,.teal)
        part(door-0.28,door+0.28,3.46,3.76,0.68,0.7,.light)
        part(start-0.43,start+0.43,head-0.25,head+0.61,depth+0.04,depth+0.16,.steel)
        sign("East arcade exit",x(start),head+0.18,z(depth+0.17),yaw:facing>0 ? south : north,width:0.8,height:0.8)
    }

    private func eastServiceWall(_ x0:Float,_ x1:Float,_ pier:Float,
                                 _ wall:Float,_ facing:Float,loading:Bool) {
        func part(_ a:Float,_ b:Float,_ lo:Float,_ hi:Float,_ start:Float,_ end:Float,_ mat:Mat) {
            box(a,b,lo,hi,wall+facing*start,wall+facing*end,mat,solid:false)
        }
        let gap:Float = 3.52/eastScale
        for (a,b) in [(x0+3.1/eastScale,pier-gap),(pier+gap,x1-3.1/eastScale)] {
            let bank = EastBank(a:eastX(a),b:eastX(b),wall:wall,facing:facing,loading:loading)
            eastBanks.append(bank)
            let lip = bank.projection+0.74
            part(a,b,8,12.524,0,0.74,.eastBand)
            part(a,b,11.77,12.524,0.74,lip-0.32,.eastBand)
            part(a,b,11.76,11.86,lip-0.32,lip+0.04,.eastSteel)
            part(a,b,12.39,12.524,lip-0.32,lip+0.1,.steel)
            part(a,b,12.524,12.62,lip-0.32,lip+0.1,.dark)
            part(a,b,12.524,16.825,0,0.44,.eastLining)
            part(a,b,12.55,12.63,0.48,0.68,.light)
            part(a,b,5.89,8,0,0.57,.concrete)
            if !loading {
                eastArcade(pier,wall,facing,a<pier ? -1 : 1,a<pier ? a : b)
            }
            // Shorter lintels above the pedestrian sections. Leave the
            // paired 5.9 m freight tunnels open beside the central pier.
            let end = pier+((a < pier) ? -1 : 1)*12.8/eastScale
            let pitch = (b-a)/12
            if loading {
                let start = a < pier ? a : end, stop = b > pier ? b : end
                part(start,stop,4.7,5.9,0,0.53,.hallBase)
                part(start,stop,4.7,4.82,0.54,0.61,.steel)
                for i in 0..<12 {
                    let x = a+(Float(i)+0.5)*pitch
                    if x >= start && x <= stop {
                        part(x-0.56,x+0.56,4.645,4.7,0.28,0.5,.eastGlow)
                    }
                }
            } else {
                for i in 0..<12 {
                    let x = a+(Float(i)+0.5)*pitch
                    part(x-0.075,x+0.075,6.08,8,0.74,0.79,.eastSteel)
                }
            }
            for i in 0...6 {
                let x = a+Float(i)*(b-a)/6
                part(x-0.024,x+0.024,12.62,16.825,0.44,0.486,.steel)
            }
        }
    }

    private func eastPierSigns(_ n:Int,_ x:Float,_ wall:Float,_ facing:Float,
                               _ low:Float,_ high:Float,loading:Bool) {
        let yaw = facing>0 ? south : north
        func z(_ offset:Float) -> Float { wall+facing*offset }
        func panel(_ w:Float,_ y:Float,_ h:Float,_ start:Float,_ end:Float,_ mat:Mat) {
            box(x-w/2/eastScale,x+w/2/eastScale,y,y+h,z(start),z(end),mat,solid:false)
        }
        // The dimensioned projecting sign is below the separately mounted hall ID.
        panel(5.5,0,16.82,-0.12,0,.wallPanel)
        for j in -2...2 {
            let u = x+Float(j)*0.96/eastScale
            box(u-0.015,u+0.015,0,16.82,z(0),z(0.018),.eastSteel,solid:false)
        }
        for h in 1...16 { panel(5.5,Float(h),0.026,0,0.018,.eastSteel) }
        let width:Float = loading ? 4.5 : 5.12
        panel(width,10.35,3.94,0,0.08,.dark)
        sign((loading ? "Yard " : "Exit ")+"東\(n)",x,12.32,z(0.1),yaw:yaw,width:width,height:3.94)
        panel(0.85,9.38,0.79,0,0.06,.teal)
        panel(0.39,9.47,0.61,0.06,0.074,.light)
        for side:Float in [-1,1] {
            let u = x+side*1.78/eastScale
            for offset:Float in [0.05,0.85] {
                box(u-0.07,u+0.07,low,high+0.38,z(offset),z(offset+0.1),.eastSteel,solid:false)
            }
            for h in [low,low+1.94,high] {
                box(u-0.075,u+0.075,h,h+0.11,z(0),z(0.96),.steel,solid:false)
            }
            for i in 0..<2 {
                let y = low+Float(i)*1.94
                beams.append(Beam(p0:V3(u,y,z(0)),p1:V3(u,y+1.94,z(0.86)),width:0.09,height:0.13,mat:.eastSteel))
                beams.append(Beam(p0:V3(u,y,z(0.86)),p1:V3(u,y+1.94,z(0)),width:0.09,height:0.13,mat:.eastSteel))
            }
        }
        panel(3.86,low,high-low,0.91,1.02,.steel)
        sign("Services 東\(n)",x,(low+high)/2,z(1.04),yaw:yaw,width:3.74,height:high-low)
    }

    // East utility plans E_E1_c through E_E6_c. u runs away from the
    // outside truck jamb, d toward the yard. The B wing contains the WCs.
    private func eastYardRooms(_ hall:Int,edge:Float,dir:Float,back:Float,row:Float,depth:Float) {
        func x(_ u:Float) -> Float { edge+dir*u/eastScale }
        func z(_ d:Float) -> Float { back+row*d }
        let face = row>0 ? north : south
        let wc = dir == row
        let rear = depth-0.26
        func part(_ u:Float,_ v:Float,_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ mat:Mat,_ solid:Bool = false) {
            box(x(u),x(v),low,high,z(a),z(b),mat,solid:solid)
        }
        func wall(_ u:Float,_ v:Float,_ a:Float,_ b:Float) {
            part(u,v,a,b,0,4.7,.wallPanel,true)
            part(u-0.01,v+0.01,a-0.01,b+0.01,0,0.14,.eastSteel)
        }
        func room(_ name:String,_ jp:String,_ u:Float,_ v:Float,_ a:Float,_ b:Float) {
            area("East \(hall) "+name,"東\(hall) "+jp,0,rect(x(u),x(v),z(a),z(b)),.east,label:false)
        }
        func enamel(_ u:Float,_ d:Float,_ w:Float,_ length:Float,_ y:Float,_ top:Float,_ mat:Mat) {
            let ring = (0..<16).map { i -> P2 in
                let t = Float(i)*Float.pi/8
                return P2(x(u+cos(t)*w),z(d+sin(t)*length))
            }
            prism(ring,y,top,mat,solid:false)
        }
        part(0,22.5,0,depth,4.7,14.36,.hallWall,true)
        part(0,22.5,0,depth,4.65,4.7,.ceiling)
        part(0,22.5,0,4.55,0.059,0.067,.eastConcrete)
        part(0,22.5,4.55,rear,0.059,0.071,.terrazzo)
        wall(0,0.15,0.95,rear)
        wall(22.18,22.5,0,rear)
        // Three spans, with a continuous recessed wall and a passage at each end.
        wall(2.18,20,4.55,4.73)
        part(2.18,20,4.52,4.55,0.15,4.65,.eastAlcove)
        for i in 0..<3 {
            let u = 3.28+Float(i)*7.76
            part(u-0.46,u+0.46,4.22,4.55,2.41,2.68,.teal)
            part(u-0.22,u+0.22,4.20,4.22,2.44,2.65,.light)
        }
        let anchor = eastX(edge)
        let end = eastX(x(22.5))
        for i in Int(min(anchor,end)/3.12)...Int(max(anchor,end)/3.12) {
            let u = dir*((Float(i)+0.5)*3.12-anchor)
            if u<0.25 || u>22.15 { continue }
            part(u-0.19,u+0.19,3.22,3.6,4.61,4.65,.eastSteel)
            part(u-0.13,u+0.13,3.28,3.54,4.60,4.61,.eastGlow)
        }
        for u:Float in [1.2,21.1] {
            part(u-0.14,u+0.14,5.1,9.6,4.59,4.65,.light)
        }
        part(-0.72,0.02,-0.10,0,4.35,5.09,.steel)
        sign("East arcade exit",x(-0.35),4.72,z(-0.12),yaw:face,width:0.69,height:0.69)

        if !wc {
            wall(2.18,2.35,4.73,8.14)
            wall(19.83,20,4.73,rear)
            wall(2.18,7.16,8.14,8.29)
            wall(7,7.16,8.29,rear)
            wall(3.75,3.9,9.5,rear)
            part(3.75,3.9,8.29,9.5,2.27,4.7,.wallPanel)
            part(4.25,6.94,rear-0.68,rear,0,0.88,.steel,true)
            part(4.21,6.98,rear-0.7,rear,0.88,0.93,.shellMetal)
            for i in 0..<3 {
                let u = 4.74+Float(i)*0.84
                part(u-0.33,u+0.33,rear-0.6,rear-0.09,0.93,0.94,.eastSteel)
                part(u-0.035,u+0.035,rear-0.13,rear-0.06,0.94,1.23,.rail)
                part(u-0.035,u+0.035,rear-0.35,rear-0.06,1.19,1.24,.rail)
            }
            part(3.75,7,8.29,rear,2.65,4.65,.ceiling)
            part(4.43,6.45,8.78,9.03,2.6,2.65,.light)
            sign("給湯室",x(5.5),2.3,z(8.11),yaw:face,width:1.04,height:0.32)
            room("Hot Water Room","給湯室",3.75,7,8.29,rear)
            return
        }

        // Screen the basins from the exhibition floor with two dog-leg entries.
        wall(10.28,10.44,4.73,rear)
        part(2.18,20,4.73,rear,2.88,4.65,.ceiling)
        for i in 0..<6 {
            let u = 3.85+Float(i)*2.88
            part(u-0.75,u+0.75,6.8,7.06,2.83,2.88,.light)
        }
        for women in [true,false] {
            func at(_ u:Float) -> Float { women ? u : 22.18-u }
            func local(_ a:Float,_ b:Float,_ c:Float,_ d:Float,_ y:Float,_ h:Float,_ mat:Mat,_ solid:Bool = false) {
                part(at(a),at(b),c,d,y,h,mat,solid)
            }
            let title = women ? "Women" : "Men"
            let jp = women ? "女子" : "男子"
            room(title+"’s Restroom",jp+"トイレ",women ? 2.18 : 10.44,women ? 10.28 : 20,4.73,rear)
            local(2.18,2.34,4.7,8.51,0,2.88,.wallPanel,true)
            local(2.34,3.06,8.34,8.51,0,2.88,.wallPanel,true)
            local(2.34,2.9,4.8,8.33,0,0.84,.steel,true)
            local(2.34,2.93,4.8,8.33,0.84,0.89,.ivory)
            local(2.34,2.38,4.8,8.33,1.11,2.21,.cityGlass)
            local(2.38,2.46,4.8,8.33,2.22,2.29,.light)
            for j in 0..<4 {
                let d = 5.2+Float(j)*0.88
                enamel(at(2.65),d,0.217,0.29,0.89,0.902,.steel)
                enamel(at(2.65),d,0.186,0.25,0.902,0.91,.canopy)
                local(2.4,2.45,d-0.03,d+0.03,0.89,1.08,.rail)
                local(2.4,2.61,d-0.03,d+0.03,1.04,1.08,.rail)
            }
            // Accessible room at the back of each wash area.
            local(4.29,4.42,7.72,rear,0,2.88,.partition,true)
            local(6.49,6.62,7.72,rear,0,2.88,.partition,true)
            local(4.42,4.84,7.72,7.84,0,2.88,.partition,true)
            local(5.98,6.49,7.72,7.84,0,2.88,.partition,true)
            local(4.84,5.98,7.72,7.84,2.19,2.88,.partition)
            local(4.5,4.59,8.31,9.55,0.74,0.81,.rail)
            local(4.82,5.38,rear-0.72,rear,0.08,0.43,.ivory,true)
            enamel(at(5.1),rear-0.58,0.24,0.31,0.42,0.48,.canopy)
            local(5.97,6.48,rear-0.63,rear,0,0.84,.steel,true)
            sign("♿︎",x(at(5.41)),2.47,z(7.69),yaw:face,width:0.43,height:0.43)
            let marker = at(3.25)
            part(marker-0.48,marker+0.48,4.38,4.52,2.92,3.88,.dark)
            sign(title+" WC",x(marker),3.4,z(4.36),yaw:face,width:0.91,height:0.91)
        }
        // Closed cubicle fronts along the two rows, with a central clear aisle.
        func stalls(_ lo:Float,_ hi:Float,_ count:Int,_ d:Float,_ hand:Float) {
            let w = (hi-lo)/Float(count)
            part(lo,hi,d,d+hand*1.28,0.14,2.09,.partition,true)
            for j in 0..<count {
                let u = lo+Float(j)*w
                part(u+0.04,u+w-0.04,d,d-hand*0.032,0.22,2.04,.ivory)
                part(u+w-0.16,u+w-0.1,d-hand*0.032,d-hand*0.08,0.94,1.11,.rail)
            }
        }
        stalls(4.29,10.28,5,6.22,-1)
        stalls(6.62,10.28,4,7.72,1)
        stalls(10.44,13.82,3,6.22,-1)
        stalls(10.44,15.56,4,7.72,1)
        for i in 0..<6 {
            let u = 14.24+Float(i)*0.68
            part(u-0.21,u+0.21,4.73,5.04,0.29,1.13,.ivory,true)
            enamel(u,5,0.21,0.185,0.26,0.53,.canopy)
        }
    }

    private func eastFreight(_ n:Int,_ back:Float,_ far:Float,_ s:Float,_ bays:(Float,Float)) {
        let mid = (bays.0+bays.1)/2
        let depth = abs(far-back)
        func z(_ t:Float) -> Float { back+s*t }
        func block(_ x:Float,_ w:Float,_ y:Float,_ top:Float,_ a:Float,_ b:Float,_ m:Mat,_ solid:Bool = false) {
            box(mid+(x-w/2)/eastScale,mid+(x+w/2)/eastScale,y,top,z(a),z(b),m,solid:solid)
        }
        let towardHall = s > 0 ? north : south
        let yard = s > 0 ? south : north
        // The inner face is stepped around the media panel. Leave the
        // passage between the two banks of cabinets open at both ends.
        block(0,abs(bays.1-bays.0)*eastScale-8.8,5.9,14.36,0,depth,.hallWall,true)
        block(0,5.56,0,5.9,0,2.78,.concrete,true)
        block(0,3.6,0,12.52,-0.12,0,.concrete,true)
        block(0,5.56,0,5.9,5.28,depth,.concrete,true)
        let low:Float = [3.575,3.595,3.600,3.604,3.590,3.609][n-1]
        let high:Float = [7.475,7.495,7.505,7.507,7.475,7.501][n-1]
        eastPierSigns(n,mid,z(-0.14),-s,low,high,loading:true)
        block(0,5.65,2.65,5.9,2.78,5.28,.ceiling,true)
        block(0,4.82,2.58,2.65,3.94,4.11,.eastGlow)
        block(0,5.65,0.061,0.075,2.78,5.28,.lobbyFloor)

        // The vending bank is on the yard side in East 1–3 and on the
        // hall side in East 4–6. Use the same cabinet depths on both rows.
        func cabinet(_ drinks:Bool,_ x:Float,_ w:Float,_ y:Float,_ h:Float,_ a:Float,_ b:Float,_ m:Mat,_ solid:Bool = false) {
            let inner = drinks == (s < 0)
            let face:Float = inner ? 2.78 : 5.28
            let dir:Float = inner ? 1 : -1
            block(x,w,y,h,face+dir*a,face+dir*b,m,solid)
        }
        cabinet(false,0,5.22,0,2,0,0.47,.dark,true)
        for col in 0..<12 {
            let x = (Float(col)-5.5)*0.43
            for row in 0..<4 {
                let y = Float(row)*0.47+0.1
                cabinet(false,x,0.418,y,y+0.455,0.47,0.5,.officeWall)
                cabinet(false,x+0.14,0.055,y+0.19,y+0.3,0.5,0.53,.steel)
            }
        }
        for j in 0..<4 {
            let x = (Float(j)-1.5)*1.25
            cabinet(true,x,1.2,0,1.91,0,0.65,j == 1 ? .red : .westLining,true)
            cabinet(true,x,1.1,0.95,1.82,0.65,0.673,.darkGlass)
            cabinet(true,x,0.85,0.22,0.44,0.65,0.68,.dark)
            cabinet(true,x+0.37,0.21,0.54,0.89,0.65,0.7,.steel)
            let face = s > 0 ? z(5.28)-0.68 : z(2.78)-0.68
            shelfInserts.append((V3(eastX(mid)+x,1.385,face),j,.pi))
            cabinet(true,x+0.37,0.15,0.76,0.85,0.7,0.72,.darkGlass)
            cabinet(true,x+0.37,0.08,0.62,0.66,0.7,0.72,.dark)
            cabinet(true,x,0.78,0.27,0.43,0.68,0.69,.steel)
        }
        for (door,label) in [(bays.0,"A"),(bays.1,"B")] {
            let x = (door-mid)*eastScale
            let name = "東\(n)-"+label
            let profile:FreightGate.Opening = label == "A" ? .eastA : .eastB
            freightGates.append(FreightGate(opening:profile,name:name,center:P2(eastX(door),far),inward:P2(0,-s)))
            // The tracks sit outside the net opening, flush with the yard jambs.
            let half = profile.clearWidth/2, head = profile.height
            block(x,profile.clearWidth+0.54,head,head+0.39,depth-0.36,depth+0.39,.eastSteel)
            block(x,profile.clearWidth+0.56,head,head+0.07,depth-0.38,depth+0.41,.steel)
            block(x,profile.clearWidth,0.078,0.086,depth-0.23,depth+0.23,.steel)
            for side:Float in [-1,1] {
                let guide = x+side*(half+0.12)
                block(guide,0.24,0,head,depth-0.28,depth+0.34,.eastSteel)
                block(guide,0.12,0,head,depth+0.34,depth+0.36,.steel)
                block(guide,0.27,0,1.12,depth+0.36,depth+0.47,.steel)
                for y:Float in [0.21,0.84] {
                    block(guide,0.28,y,y+0.12,depth+0.47,depth+0.48,.safetyYellow)
                }
            }
            sign(name,door,6.85,z(-0.62),yaw:towardHall,width:4)
            sign(name,door,6.85,z(depth+0.29),yaw:yard,width:4)
            block(x,8.8,5.9,14.36,0,depth,.hallWall,true)
            block(x,7.4,0.061,0.078,0,depth+4,.eastConcrete)
            block(x,7.4,0.078,0.088,depth+0.4,depth+0.68,.annexGrate)
            for side:Float in [-1,1] {
                let post = x+side*4
                for t:Float in [0,4.6,depth-0.85] {
                    block(post,0.8,0,5.9,t,t+0.85,.concrete,true)
                }
                block(x+side*3.15,0.12,0.079,0.09,0,depth+4,.canopy)
                block(x+side*2.4,0.24,5.81,5.9,1,depth-1,.eastGlow)
            }
        }
    }

    // C/D elevations. u is measured out from the 90 m grid, v from
    // the centre of the hall towards the loading yard. Use metres before
    // registering this row to the site so the four mirrored walls agree.
    private func eastEndWall(_ n:Int, axis:Float, outward:Float, center:Float, row:Float, half:Float) {
        func x(_ u:Float) -> Float { axis+outward*u/eastScale }
        func z(_ v:Float) -> Float { center+row*v }
        func piece(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ start:Float,_ end:Float,
                   _ mat:Mat,_ solid:Bool = false) {
            box(x(a),x(b),low,high,z(start),z(end),mat,solid:solid)
        }
        let boundary:Float = 4.325
        let face:Float = -3.1
        let heading = outward > 0 ? east : west
        // The slotted channels carry through the recesses. The upper
        // metal lining returns to the roof axis above the high soffits.
        piece(face,0,9.18,16.825,-half,half,.eastEndPanel,true)
        piece(0,0.08,8.5,16.825,-half,half,.hallWall)
        piece(face-0.06,face,16.65,16.825,-half,half,.steel)
        piece(0,boundary,8.24,8.5,-half,half,.roof)
        piece(0,boundary,8.5,8.87,-half,-half+0.18,.steel)
        piece(0,boundary,8.5,8.87,half-0.18,half,.steel)
        piece(boundary-0.12,boundary,8.5,8.87,-half,half,.steel)
        // The transverse pier stops just inside the innermost service
        // channel. The display is unlit in the venue's East 1 photograph.
        piece(face,2.87,0,9.18,-3.2,3.2,.concrete,true)
        piece(face-0.14,face,0,16.825,-2.05,2.05,.steel)
        for v:Float in [-2,-1,0,1,2] {
            piece(face-0.155,face-0.14,0,16.825,v-0.018,v+0.018,.eastSteel)
        }
        for h in 1...16 {
            piece(face-0.155,face-0.14,Float(h),Float(h)+0.033,-2.05,2.05,.eastSteel)
        }
        let bottom:Float, top:Float
        switch n {
        case 1: (bottom,top) = (3.575,7.475)
        case 3: (bottom,top) = (3.600,7.500)
        case 4: (bottom,top) = (3.588,7.491)
        default: (bottom,top) = (3.612,7.512)
        }
        piece(face-0.6,face-0.14,bottom,top,-2.03,2.03,.dark,true)
        let split = (bottom+top)/2
        for side:Float in [-1,1] {
            for h in [bottom+0.06,split+0.015] {
                piece(face-0.625,face-0.6,h,h+1.87,side*0.014,side*1.97,.eastDisplay)
            }
        }
        piece(face-0.23,face-0.16,10.75,11.63,-0.44,0.44,.steel)
        sign("East arcade exit",x(face-0.25),11.19,z(0),yaw:outward>0 ? west : east,width:0.82,height:0.82)
        // The exterior face of the display core has five pairs of leaves.
        // Scale the stepped jambs off the 9 m service channel spacing.
        let sill:Float = 3.10
        piece(2.87,boundary+0.18,2.55,8.24,-3.2,3.2,.hallWall,true)
        piece(2.88,sill,0,2.55,-3.2,3.2,.dark,true)
        piece(sill,4.5,2.49,2.55,-4.46,4.46,.steel)
        piece(sill,4.5,0.061,0.081,-4.46,4.46,.concrete)
        piece(sill,3.38,0.081,0.105,-3.2,3.2,.eastSteel)
        piece(4.51,4.77,0.052,0.083,-4.45,4.45,.annexGrate)
        for i in -2...2 {
            let mid = Float(i)*1.36
            for hand:Float in [-1,1] {
                func leaf(_ a:Float,_ b:Float,_ lo:Float,_ hi:Float,_ v:Float,_ w:Float,_ mat:Mat) {
                    piece(sill+a,sill+b,lo,hi,mid+hand*v,mid+hand*w,mat)
                }
                leaf(0,0.055,0.11,2.44,0.009,0.445,.steel)
                leaf(0.055,0.072,0.11,0.31,0.009,0.445,.eastSteel)
                for h:Float in [0.34,1.21,2.08] {
                    leaf(0.055,0.085,h,h+0.13,0.414,0.46,.eastSteel)
                }
                leaf(0.055,0.077,0.88,1.18,0.06,0.14,.eastSteel)
                leaf(0.077,0.14,1.01,1.05,0.088,0.116,.steel)
                leaf(0.14,0.17,0.995,1.065,0.088,0.255,.steel)
            }
            for k:Float in [-0.49,0.49] {
                piece(sill,sill+0.09,0.1,2.49,mid+k-0.037,mid+k+0.037,.eastSteel)
            }
            if i<2 {
                piece(sill,sill+0.04,0.1,2.49,mid+0.525,mid+0.835,.hallBase)
            }
            piece(sill,sill+0.09,2.43,2.49,mid-0.48,mid+0.48,.eastSteel)
        }
        for edge:Float in [-1,1] {
            // Offset returns leave a shallow pocket on each side of the bank.
            piece(2.1,boundary+0.18,2.55,4.7,edge*3.2,edge*4.46,.hallBase,true)
            piece(2.1,2.36,0,2.55,edge*3.2,edge*4.46,.hallBase,true)
            piece(2.36,boundary-0.18,0,2.55,edge*4.46,edge*4.72,.hallBase,true)
            piece(2.36,3.04,0,2.55,edge*3.2,edge*4.46,.concrete,true)
            piece(3.04,3.12,0.14,2.38,edge*3.27,edge*4.36,.eastSteel)
            for j in 0..<14 {
                let h = 0.34+Float(j)*0.095
                piece(3.12,3.17,h,h+0.042,edge*3.36,edge*4.28,.steel)
            }
            piece(3.51,4.16,2.44,2.49,edge*2.11,edge*2.46,.eastSteel)
            piece(3.55,4.12,2.43,2.44,edge*2.15,edge*2.42,.light)
            // Paired circular covers on a common rectangular bed in the apron.
            piece(5.4,6.17,0.03,0.086,edge*3.85,edge*6.24,.concrete)
            for v:Float in [4.59,5.49] {
                for r:Float in [0.34,0.295] {
                    let ring = (0..<24).map { j -> P2 in
                        let t = Float(j)*Float.pi/12
                        return P2(x(5.785+r*cos(t)),z(edge*v+r*sin(t)))
                    }
                    prism(ring,0.086,r>0.3 ? 0.093 : 0.098,r>0.3 ? .eastSteel : .annexGrate,solid:false)
                }
                for stripe:Float in [-0.095,0.095] {
                    piece(5.50,6.07,0.098,0.102,edge*v+stripe-0.016,edge*v+stripe+0.016,.eastSteel)
                }
            }
        }

        for side:Float in [-1,1] {
            func section(_ a:Float,_ b:Float,_ low:Float,_ high:Float,_ start:Float,_ end:Float,
                         _ mat:Mat,_ solid:Bool = false) {
                piece(a,b,low,high,side*start,side*end,mat,solid)
            }
            section(face,0,8.24,9.18,3.2,half,.eastEndPanel)
            section(face-0.04,face,9.18,16.65,2.05,3.2,.concrete)
            section(face-0.06,face,0.1,16.65,3.13,3.2,.eastSteel)
            section(face-0.065,face,0.14,0.36,4.61,5.39,.light)
            section(face,0,7.9,8.24,17.5,27.5,.eastSoffit,true)
            section(0,boundary,7.9,8.24,17.5,27.5,.eastSoffit,true)
            section(face-0.04,face,8.23,9.18,16.54,28.46,.wallPanel)
            section(face-0.065,face-0.035,9.1,9.19,16.54,28.46,.eastSteel)
            // Full-height shutter cassette, 10 m nominal, 9.2 m between guides.
            section(boundary-0.2,boundary+0.19,8,8.49,17.5,27.5,.shutter)
            section(boundary-0.58,boundary,7.9,8,17.5,27.5,.steel)
            let id = "東\(n)-"+(side>0 ? "C" : "D")
            let slot = P2(eastX(x(boundary-0.12)),z(side*22.5))
            freightGates.append(FreightGate(opening:.eastEnd,name:id,center:slot,inward:P2(-outward,0)))
            sign(id,x(boundary+0.22),8.36,slot.y,yaw:heading,width:3.3)
            section(face-0.13,face-0.05,4.39,5.29,27.56,28.46,.steel)
            sign("East arcade exit",x(face-0.15),4.84,z(side*28.01),yaw:outward>0 ? west : east,width:0.82,height:0.82)
            section(boundary-0.39,boundary+0.18,0.079,0.092,17.5,27.5,.annexGrate)
            for edge:Float in [-1,1] {
                let jamb = 22.5+edge*5
                section(boundary-0.91,boundary+0.22,0,8,jamb,jamb-edge*0.4,.steel,true)
                section(face,face+1.1,0,7.9,jamb,jamb+edge,.concrete,true)
                section(face-0.048,face,5.67,9.19,jamb+edge*0.94,jamb+edge*1.02,.eastSteel)
                // Light lining on the two cheeks above the lower bays.
                section(face+0.01,boundary-0.58,4.7,7.9,jamb,jamb-edge*0.045,.eastReveal)
                section(face+0.01,boundary-0.58,4.68,4.74,jamb,jamb-edge*0.07,.eastSteel)
                section(boundary-0.99,boundary-0.86,0,2.1,jamb,jamb+edge*0.1,.red)
                section(boundary+0.2,boundary+0.47,0,1.1,jamb,jamb+edge*0.24,.eastSteel)
                for h:Float in [0.28,0.73] {
                    section(boundary+0.47,boundary+0.48,h,h+0.19,jamb,jamb+edge*0.24,.safetyYellow)
                }
            }
            for span:(Float,Float) in [(3.2,17.5),(27.5,half)] {
                let (a,b) = span
                section(face,0,4.7,8.24,a,b,.eastSoffit,true)
                section(0,boundary,4.7,8.24,a,b,.eastSoffit,true)
                section(face-0.035,face,5.57,9.18,a+0.94,b-0.94,.eastEndPanel)
                section(face-0.033,face,5.57,9.18,a,a+0.94,.wallPanel)
                section(face-0.033,face,5.57,9.18,b-0.94,b,.wallPanel)
                section(face-0.048,face,5.54,5.62,a+0.94,b-0.94,.eastSteel)
                // Outward-opening pairs on both sides of C and D. Keep
                // the opening clear in both layers of the collision wall.
                let door = a == 3.2 ? b-2.65 : a+2.65
                let w = EastDoorPair.half, h = EastDoorPair.head
                eastDoorPairs.append(EastDoorPair(center:P2(eastX(x(boundary+0.21)),z(side*door)),inward:-outward))
                let jambStart:Float = a == 3.2 ? 4.46 : a
                section(boundary-0.18,boundary,h,4.7,jambStart,b,.eastReturn,true)
                section(boundary,boundary+0.18,h,4.7,jambStart,b,.hallBase,true)
                section(boundary+0.18,boundary+0.23,h,h+0.09,door-1.16,door+1.16,.eastSteel)
                section(3.99,4.15,h,h+0.09,door-1.16,door+1.16,.eastSteel)
                for (lo,hi) in [(jambStart,door-w),(door+w,b)] {
                    section(boundary-0.18,boundary,0,h,lo,hi,.eastReturn,true)
                    section(boundary,boundary+0.18,0,h,lo,hi,.hallBase,true)
                    section(boundary+0.18,boundary+0.21,0,0.27,lo,hi,.concrete)
                    section(boundary-0.23,boundary-0.18,0,0.16,lo,hi,.steel)
                }
                for k:Float in [-1,1] {
                    section(3.99,boundary+0.23,0,h,door+k*w,door+k*1.16,.eastSteel)
                }
                section(boundary,boundary+0.18,4.7,8.24,a,b,.hallWall)
                section(boundary+0.18,boundary+0.65,2.44,2.59,door-1.25,door+1.25,.steel)
                section(3.99,boundary+0.23,0.052,0.079,door-w,door+w,.steel)
                for k:Float in [-1,1] {
                    let pin = door+k*0.36
                    section(3.80,4.15,2.53,2.60,pin-0.035,pin+0.035,.eastSteel)
                }
                section(3.82,4.06,2.57,2.95,door-0.51,door+0.51,.eastSteel)
                section(3.79,3.82,2.60,2.92,door-0.48,door+0.48,.eastExitLight)
                sign("East arcade exit",x(3.77),2.76,z(side*door),yaw:outward>0 ? west : east,width:0.32,height:0.32)
                for j in 0..<3 {
                    let v = a+(b-a)*(Float(j)+0.5)/3
                    section(-0.62,-0.17,4.64,4.7,v-0.61,v+0.61,.steel)
                    section(-0.57,-0.22,4.63,4.64,v-0.56,v+0.56,.light)
                }
            }
            for j in 0..<4 {
                let v = 18.75+Float(j)*2.5
                for u:Float in [-1.13,2.60] {
                    section(u-0.26,u+0.26,7.85,7.9,v-0.31,v+0.31,.steel)
                    section(u-0.19,u+0.19,7.84,7.85,v-0.24,v+0.24,.light)
                }
            }
            section(face,face+1.04,0,4.7,4.55,5.45,.concrete,true)
            section(face,face+1.04,0,4.7,39.5,40.5,.concrete,true)
            section(face,boundary,0,8.24,half-0.2,half,.hallBase,true)
        }
    }

    private func eastHall(_ n: Int, _ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, front: Float, back: Float,
                          entries: [Float], endX: Float?, bays: (Float, Float)) {
        let eave: Float = 25.8
        let s: Float = front == z0 ? 1 : -1
        let far = front == z0 ? z1 : z0
        let cx = (x0 + x1) / 2, cz = (front + back) / 2
        // The utility drawings show thirteen alternating runs and a return
        // near each edge. End halls have a split run outside the grid.
        let outer:Float = endX == nil ? 0 : (endX == x0 ? -1 : 1)
        let extensionX = outer*4.325/eastScale
        let left = x0+min(0,extensionX), right = x1+max(0,extensionX)
        overlay(rect(x0,x1,z0,z1),.eastConcrete)
        func run(_ x:Float,_ a:Float,_ b:Float) {
            let w:Float = 0.48/eastScale
            box(x-w,x+w,0.06,0.076,min(a,b),max(a,b),.eastPit,solid:false)
        }
        for i in -7...7 {
            let offset = abs(i)==7 ? Float(i.signum())*41 : Float(i)*6
            let x = cx+offset/eastScale
            let inset:Float = i.isMultiple(of:2) ? 0 : 3.2
            run(x,front+s*inset,back-s*inset)
        }
        if let endX {
            let edge = endX+extensionX
            let slot = endX+outer*2/eastScale
            overlay(rect(endX,edge,front,back),.eastConcrete)
            run(slot,front+s*3.2,cz-s*5)
            run(slot,cz+s*5,back-s*3.2)
            eastEndWall(n,axis:endX,outward:outer,center:cz,row:s,half:abs(back-front)/2)
        }
        for offset:Float in [-27,-9,9,27] {
            let z = cz+offset
            box(x0+min(0,outer*2/eastScale),x1+max(0,outer*2/eastScale),0.076,0.085,z-0.48,z+0.48,.eastPit,solid:false)
        }
        eastRoofs.append(EastRoof(x0: x0, x1: x1, z0: cz - 45, z1: cz + 45))
        // Close the loading annex and the short return above the Galleria rooms.
        let rear = cz + s * 45, lip = cz - s * 45
        box(x0,x1,14.36,14.67,back,far,.roof,solid:false)
        box(x0,x1,14.36,17,back,rear,.hallWall,solid:false)
        box(x0, x1, 17, eave, rear - 0.12, rear + 0.12, .hallWall, solid: false)
        box(x0, x1, 16.75, 17, lip, front, .roof, solid: false)
        box(x0, x1, 17, eave, lip - 0.12, lip + 0.12, .hallWall, solid: false)
        for x in [x0, x1] {
            box(x - 0.09, x + 0.09, 16.825, eave, cz - 45, cz + 45, .hallWall, solid: false)
        }
        // The section gives 16.825 m at the perimeter and 31.454 m at
        // the crown. The intermediate chord levels are scaled from it.
        func point(_ x: Float, _ z: Float, _ y: Float) -> V3 { V3(cx + x / eastScale, y, cz + z) }
        func steel(_ a: V3, _ b: V3, _ w: Float) {
            beams.append(Beam(p0: a, p1: b, width: w, height: w, mat: .eastSteel))
        }
        // Twenty triangular bays across the lower span, ten across the
        // lantern. Each layer has chord lines in both plan directions.
        func lowerChord(_ r:Float) -> Float { 16.825+2.05*(1-r*r) }
        func chord(_ layer:Int,_ high:Bool,_ u:Float,_ v:Float) -> Float {
            let radius:Float = layer < 2 ? 42 : 21
            let r = max(abs(u),abs(v))/radius
            let diamond = abs(u)+abs(v)
            switch layer {
            case 0: return lowerChord(r)+(high ? 2.88 : 0)
            case 1:
                // Outer slope returns to a shallow valley on the centreline.
                let rise = 1.27*(1-abs(2*r-1))
                let ceiling:Float = 25.2+2.3*max(0,(45-diamond)/22.5)
                return min(21.94+rise+(high ? 2.85 : 0),ceiling)
            case 2: return 26.45+0.56*(1-r*r)+(high ? 2.5 : 0)
            default:
                let base = 29.17+2.284*(1-r*r)
                let limit = 31.83+3.3*max(0,1-diamond/22.5)
                return high ? min(base+2.78,limit) : base
            }
        }
        for layer in 0..<4 {
            let count = layer < 2 ? 20 : 10
            let radius:Float = layer < 2 ? 42 : 21
            for alongX in [false,true] {
                for row in 0...count {
                    let offset = Float(row)*4.2-radius
                    func node(_ i:Float,_ high:Bool) -> V3 {
                        let t = i*4.2-radius
                        let y = chord(layer,high,t,offset)
                        return alongX ? point(t,offset,y) : point(offset,t,y)
                    }
                    // Alternate the direction of the zigzag between layers.
                    let flip = layer.isMultiple(of:2)
                    for i in 0..<count {
                        let t = Float(i)
                        let m = node(t+0.5,!flip)
                        let web:Float = layer == 0 ? 0.1 : 0.071
                        steel(node(t,false),node(t+1,false),web*1.55)
                        steel(node(t,true),node(t+1,true),web*1.35)
                        steel(node(t,flip),m,web)
                        steel(m,node(t+1,flip),web)
                    }
                }
            }
        }
        // Standing seams trace the two diamonds visible in plan.
        let axes = [P2(1, 0), P2(0, -1), P2(-1, 0), P2(0, 1)]
        for i in axes.indices {
            let a = axes[i], b = axes[(i + 1) % 4]
            for (radius, y) in [(Float(45), Float(25.8)), (22.5, 32.4)] {
                let middle = (a + b) * radius / 2
                let crest: Float = radius == 45 ? 28.1 : 32.4
                for axis in [a, b] {
                    steel(point(axis.x * radius, axis.y * radius, y),
                          point(middle.x, middle.y, crest), 0.29)
                }
                steel(point((a.x + b.x) * radius, (a.y + b.y) * radius, y),
                      point((a.x - b.x) * radius, (a.y - b.y) * radius, y), 0.27)
            }
            steel(point(a.x * 22.5, a.y * 22.5, 32.4), point(0, 0, 35.7), 0.18)
        }
        // Connect the four truss levels along their perimeter rails.
        for alongX in [false,true] {
            for side:Float in [-1,1] {
                for i in -10...10 {
                    let v = Float(i)*4.2
                    func anchor(_ u:Float,_ y:Float) -> V3 {
                        alongX ? point(side*u,v,y) : point(v,side*u,y)
                    }
                    steel(anchor(42,16.825),anchor(42.16,25.48),0.22)
                    steel(anchor(42,19.705),anchor(44.97,19.705),0.2)
                    steel(anchor(42,24.79),anchor(44.97,25.44),0.19)
                    if abs(i)<=5 {
                        let y = chord(1,true,21,v)
                        steel(anchor(21,y),anchor(21.16,31.8),0.17)
                        steel(anchor(21,y),anchor(22.45,28.05),0.12)
                    }
                }
            }
        }
        let lens = (0..<16).map { k -> P2 in
            let angle = Float(k)*Float.pi/8
            return P2(cos(angle)/eastScale,sin(angle))
        }
        for i in -4...4 {
            for j in -4...4 {
                let x = Float(i) * 9, z = Float(j) * 9
                let r = max(abs(x), abs(z)) / 42
                let y = lowerChord(r)
                let p = point(x,z,y)
                // Tie each lamp cradle to the adjacent 4.2 m chords.
                let line = (x/4.2).rounded(.down)*4.2
                if abs(x)>0.01 && abs(z)>0.01 {
                    for end in [line,line+4.2] {
                        let h = lowerChord(max(abs(end),abs(z))/42)
                        steel(p,point(end,z,h),0.13)
                    }
                }
                box(p.x-0.065,p.x+0.065,y-0.12,y+0.09,z+cz-0.8,z+cz+0.8,.eastSteel,solid:false)
                for dz:Float in [-0.53,0.53] {
                    box(p.x-0.95,p.x+0.95,y-0.16,y-0.06,p.z+dz-0.22,p.z+dz+0.22,.eastSteel,solid:false)
                }
                for dx: Float in [-0.53, 0.53] {
                    for dz: Float in [-0.53, 0.53] {
                        let center = P2(p.x+dx/eastScale,p.z+dz)
                        prism(lens.map { center+$0*0.327 },y-0.39,y-0.16,.eastSteel,solid:false)
                        prism(lens.map { center+$0*0.284 },y-0.405,y-0.39,.eastLamp,solid:false)
                    }
                }
            }
        }
        let pier = (entries[0] + entries[1]) / 2
        box(pier - 2.8, pier + 2.8, 0, 16.825, front, front + s * 3.5, .concrete)
        // Hall-facing sign levels are dimensioned separately from the
        // suspended Galleria marker on each of the six utility plans.
        let low:Float = [3.575,3.595,3.600,3.607,3.597,3.618][n-1]
        let high:Float = [7.475,7.495,7.505,7.501,7.483,7.508][n-1]
        eastServiceWall(x0,x1,pier,front,s,loading:false)
        eastServiceWall(x0,x1,(bays.0+bays.1)/2,back,-s,loading:true)
        eastPierSigns(n,pier,front+s*3.52,s,low,high,loading:false)

        let b0 = min(back, far), b1 = max(back, far)
        let t0 = min(bays.0, bays.1), t1 = max(bays.0, bays.1)
        let margin = 4.4/eastScale
        for (lo,hi) in [(x0,t0-margin),(t1+margin,x1)] {
            let edge = lo == x0 ? hi : lo
            let dir:Float = lo == x0 ? -1 : 1
            let split = edge+dir*22.5/eastScale
            rooms(min(split,dir<0 ? lo : hi),max(split,dir<0 ? lo : hi),b0,b1,PlanWalls.f1,height:4.7,top:14.36,mat:.hallWall)
            eastYardRooms(n,edge:edge,dir:dir,back:back,row:s,depth:abs(far-back))
            // Two intermediate piers on the 7.5 m grid from the outer jamb.
            for i:Float in [1,2] {
                let x = edge+dir*(i*7.5-0.4)/eastScale
                box(x-0.4/eastScale,x+0.4/eastScale,0,4.7,back,back+s*0.96,.concrete)
                box(x-0.43/eastScale,x+0.43/eastScale,0,0.24,back-s*0.03,back+s*0.99,.steel)
            }
        }
        eastFreight(n,back,far,s,bays)
        let plan: [P2]
        if outer < 0 {
            plan = pts(x0,far,x1,far,x1,front,left,front,
                       left,cz-s*4.46,left+1.225/eastScale,cz-s*4.46,
                       left+1.225/eastScale,cz+s*4.46,left,cz+s*4.46,left,back,x0,back)
        } else if outer > 0 {
            plan = pts(x0,far,x1,far,x1,back,right,back,
                       right,cz+s*4.46,right-1.225/eastScale,cz+s*4.46,
                       right-1.225/eastScale,cz-s*4.46,right,cz-s*4.46,right,front,x0,front)
        } else {
            plan = rect(x0,x1,z0,z1)
        }
        area("East \(n)", "東\(n)", 0, plan, .east)
    }

    private func buildTeleports() {
        let d = World.deck, u = World.upper
        teleports = [
            Teleport(name: "Tokyo Big Sight Station", pos: V3(-204, 13, -177.7), yaw: -.pi / 2),
            Teleport(name: "Kokusai-Tenjijo Station · Rinkai Line", pos: V3(99.3, 0, -518), yaw: 0, pitch: 0.12),
            Teleport(name: "Entrance Plaza", pos: V3(0.8, d, -102), yaw: .pi, pitch: 0.27),
            Teleport(name: "Entrance Hall", pos: V3(56, d, 0), yaw: -.pi / 2),
            Teleport(name: "West Atrium", pos: V3(8, 0, 88), yaw: .pi, pitch: 0.17),
            Teleport(name: "West 4F Gallery", pos: V3(38, u, 100), yaw: .pi),
            Teleport(name: "South Concourse", pos: V3(-5.5, 0, 236), yaw: .pi),
            Teleport(name: "East Galleria", pos: V3(268, d, -3.75), yaw: -.pi / 2),
            Teleport(name: "East 7 · 8 Link Space", pos: V3(590, 0, 0), yaw: -.pi / 2),
            Teleport(name: "Aerial View", pos: V3(-330, 190, -330), yaw: .pi + 0.95, pitch: -0.4, fly: true),
            Teleport(name: "Rooftop Exhibition Area", pos: V3(-58, u, 76), yaw: -3.04, pitch: 0.05),
            Teleport(name: "Conference Tower 6F", pos: V3(22.85, 35.15, -0.11), yaw: .pi / 2, pitch: 0.045),
            Teleport(name: "International Conference Room 7F", pos: V3(15.2, 44.83, 3.8), yaw: .pi / 2, pitch: 0.035),
            Teleport(name: "Reception Hall Foyer", pos: V3(52, 0, -12), yaw: -.pi / 2)
        ]
        for (i, r) in eastRoofs.enumerated() {
            let southRow = r.z0 > 0
            let pos = V3((r.x0 + r.x1) / 2 + 2, 0, southRow ? r.z1 - 21 : r.z0 + 21)
            teleports.append(Teleport(name: "East Hall \(i + 1)", pos: pos, yaw: southRow ? 0 : .pi, pitch: 0.21))
        }
        teleports += [
            Teleport(name: "West Hall 1", pos: V3(89, 0, 72), yaw: 2.89, pitch: 0.13),
            Teleport(name: "West Hall 2", pos: V3(-63, 0, 185), yaw: -0.72, pitch: 0.17),
            Teleport(name: "West Hall 3", pos: V3(62, u, 72), yaw: -2.93, pitch: 0.19),
            Teleport(name: "West Hall 4", pos: V3(-29, u, 173.3), yaw: -.pi/2, pitch: 0.19),
            Teleport(name: "South Hall 1", pos: V3(-32, 0, 261), yaw: 2.76, pitch: 0.17),
            Teleport(name: "South Hall 2", pos: V3(-65, 0, 380), yaw: -0.36, pitch: 0.16),
            Teleport(name: "South Hall 3", pos: V3(-64, u, 261), yaw: -3.04, pitch: 0.19),
            Teleport(name: "South Hall 4", pos: V3(-34, u, 381), yaw: 0.12, pitch: 0.19),
            Teleport(name: "East Hall 7", pos: V3(587, 0, -124), yaw: -2.65, pitch: 0.14),
            Teleport(name: "East Hall 8", pos: V3(559, 0, 60), yaw: -0.55, pitch: 0.13),
            Teleport(name: "Conference Room 703", pos: V3(37.62, 43.55, 31.93), yaw: .pi / 2, pitch: 0.06),
            Teleport(name: "Speaker Room 7-5", pos: V3(-28.55, 43.55, 15.9), yaw: .pi / 2),
            Teleport(name: "Cloakroom 7F", pos: V3(35.71, 43.55, -5.73), yaw: 0.36, pitch: 0.24),
            Teleport(name: "Conference Room 802", pos: V3(-3.68, 52.6, 31.04), yaw: -2.17, pitch: -0.1),
            Teleport(name: "Reception Room 805", pos: V3(-30.3, 52.6, 2.27), yaw: .pi / 2, pitch: -0.15),
            Teleport(name: "Conference Room 605", pos: V3(1.62, 35.15, -11.91), yaw: -2.04, pitch: -0.09),
            Teleport(name: "Conference Room 609", pos: V3(13.69, 35.15, 20.64), yaw: 2.0, pitch: -0.1),
            Teleport(name: "6F Lobby", pos: V3(-24.2, 35.15, 12.95), yaw: -0.19, pitch: -0.08),
            Teleport(name: "Conference Support Center", pos: V3(29.46, 35.15, 17.14), yaw: 0, pitch: 0.15),
            Teleport(name: "Conference Room 101", pos: V3(80,0,-2.96), yaw: -1.97, pitch: -0.12),
            Teleport(name: "Conference Room 104", pos: V3(51.16,0,5.48), yaw: -2.08, pitch: -0.15),
            Teleport(name: "Reception Hall", pos: V3(76,0,-28.5), yaw: 0, pitch: 0.12),
            Teleport(name: "Reception Hall Stage", pos: V3(76,0.8,-63.7), yaw: .pi, pitch: 0.08),
            Teleport(name: "Main Entrance", pos: V3(9.6,d,-9.8), yaw: -2.1, pitch: 0.15),
            Teleport(name: "Connecting Bridge", pos: V3(190.55,d,-54.44), yaw: -2.167, pitch: 0),
            Teleport(name: "East Galleria Crosswalk", pos: V3(eastX(343),d,-3.8), yaw: -1.73, pitch: 0.08),
            Teleport(name: "East 2 Lobby", pos: V3(eastX(360.75),0,2), yaw: .pi, pitch: 0.05),
            Teleport(name:"Dim Sum Terrace · East 3F",pos:V3(eastX(527),10.5,3.5),yaw:0,pitch:0.07),
            Teleport(name:"East Galleria Benches",pos:V3(eastX(488),d,-3.8),yaw:-1.57,pitch:0.14),
            Teleport(name:"West 5F Meeting Rooms",pos:V3(47.45,World.westFifth,114),yaw:.pi,pitch:-0.04),
            Teleport(name:"West 4 Meeting Room 3",pos:V3(25.4,World.westFifth,148.4),yaw:-2.03,pitch:-0.13),
            Teleport(name:"West 1 Meeting Room 2",pos:V3(49.25,World.deck,113.65),yaw:-2.56,pitch:-0.12),
            Teleport(name:"Yagura Bridge",pos:V3(8.9,World.deck,-149),yaw:.pi,pitch:0.085),
            Teleport(name:"Plaza Display",pos:V3(27,d,-60),yaw:-2.76,pitch:0.16),
            Teleport(name:"Event Plaza",pos:V3(-39,d,0),yaw:.pi/2,pitch:0.16),
            Teleport(name:"South Halls Walkway",pos:V3(-104.35,d,57.4),yaw:.pi,pitch:0.015),
            Teleport(name:"South Concourse 2F",pos:V3(-95.2,d,248),yaw:.pi,pitch:0.105),
            Teleport(name:"South Information",pos:V3(-97.2,d,222.6),yaw:-2.2,pitch:0.02),
            Teleport(name:"South Gallery 4F",pos:V3(-95.35,World.upper,285.5),yaw:-0.54,pitch:0.075),
            Teleport(name:"South 4 Meeting Rooms",pos:V3(-57.7,u,387.2),yaw:2.94,pitch:0.045),
            Teleport(name:"South 5F Corridor",pos:V3(-80.62,World.southFifth,391.8),yaw:-1.93,pitch:0.025),
            Teleport(name:"Yagura Bridge Underpass",pos:V3(-10,0,-157.4),yaw:-2.28,pitch:0.095),
            Teleport(name:"East 1 Organizer Office",pos:V3(eastX(305.35),0,16.3),yaw:-0.94,pitch:-0.13),
            Teleport(name:"East 1 Meeting Room 2",pos:V3(eastX(263.2),d,14.37),yaw:3.03,pitch:-0.14),
            Teleport(name:"East 6 Dressing Room",pos:V3(eastX(483.1),d,-27.12),yaw:-2.87,pitch:-0.12),
            Teleport(name:"East 1 Lobby Stairs",pos:V3(eastX(281.05),0,16.04),yaw:.pi,pitch:0.03),
            Teleport(name:"East 1 Galleria Entrance",pos:V3(eastX(275.4),0,-0.4),yaw:-2.44,pitch:0.44),
            Teleport(name:"East 1 Loading Yard",pos:V3(eastX(290),0,129),yaw:0.46,pitch:0.34),
            Teleport(name:"East 1 End Wall",pos:V3(261,0,52),yaw:1.94,pitch:0.21),
            Teleport(name:"East 5 Exhibition Floor",pos:V3(406,0,-67),yaw:0.27,pitch:0.18)
        ]
        if let gate = freightGates.first(where: { $0.name == "東8-B" }) {
            let start = gate.point(0,18)
            teleports.append(Teleport(name:"East 8 Loading Entrance B",pos:V3(start.x,0,start.y),yaw:gate.yaw,pitch:0.16))
        }
        let lot = EastLot.point(34,-2)
        teleports.append(Teleport(name:EastLot.name,pos:V3(lot.x,0,lot.y),yaw:-0.20,pitch:0.025))
        teleports.append(Teleport(name:"Plaza Coffee",pos:V3(-74.4,d,6),yaw:.pi,pitch:0.09))
        teleports.append(Teleport(name:"Waterfront Terrace",pos:V3(-70,d,0),yaw:.pi/2,pitch:0.12))
        teleports.append(Teleport(name:"Central Terminal",pos:V3(0.6,0.24,-43.5),yaw:0,pitch:0.035))
        teleports.append(Teleport(name:"Tower Arrival Hall",pos:V3(0.6,0,-27.6),yaw:.pi,pitch:0.05))
        teleports.append(Teleport(name:"Terminal Island",pos:V3(-50.4,0.24,-80.8),yaw:1.16,pitch:0.15))
        teleports.append(Teleport(name:"Reception Entrance",pos:V3(34.9,0,-23.15),yaw:1.64,pitch:0.05))
        teleports.append(Teleport(name:"Information Counter",pos:V3(60,d,-6.5),yaw:0,pitch:0.04))
        teleports.append(Teleport(name:"Visitor & Business Center",pos:V3(75,d,6.9),yaw:.pi,pitch:0.03))
        teleports.append(Teleport(name:"Day Shop Entrance",pos:V3(109.5,d,4.5),yaw:.pi,pitch:0.03))
        teleports.append(Teleport(name:"BREW",pos:V3(122,d,4),yaw:.pi,pitch:0.03))
        teleports.append(Teleport(name:"Service Corner",pos:V3(73.4,d,-10.7),yaw:0,pitch:0.03))
        teleports.append(Teleport(name:"South Concourse · West Halls",pos:V3(65.6,d,22.4),yaw: 3 * .pi/4,pitch:0.04))
        teleports.append(Teleport(name:"North Concourse",pos:V3(122.54,d,-48.85),yaw:-.pi/4,pitch:0.065))
        teleports.append(Teleport(name:"Harbor Kitchen",pos:V3(eastX(324.8),d,15.82),yaw:-1.47,pitch:-0.12))
        teleports.append(Teleport(name:"Gallery Café",pos:V3(eastX(368.7),d,-17.9),yaw:0,pitch:0.07))
        teleports.append(Teleport(name:"Market Diner",pos:V3(eastX(412.7),d,15.82),yaw:1.48,pitch:-0.12))
        teleports.append(Teleport(name:"Curry & Curry",pos:V3(eastX(456.65),d,-23.42),yaw:-1.66,pitch:-0.1))
        teleports.append(Teleport(name:"Pocket Mart Galleria",pos:V3(eastX(282.84),d,-17.4),yaw:0.27))
        for (name,t,w,yaw): (String,Float,Float,Float) in [
            ("Restaurant Street",24,12.5,-.pi/4),("Seaside Cafeteria",42.55,11.9,.pi/4),
            ("Coffee Bucks",21.6,16.5,-3 * .pi/4),("Udon & Rice",34,16.5,-3 * .pi/4),
            ("Garden Bistro",61,16.5,-3 * .pi/4)] {
            let pt = streetPoint(t,w)
            teleports.append(Teleport(name:name,pos:V3(pt.x,0,pt.y),yaw:yaw,pitch:-0.04))
        }
        teleports.append(Teleport(name:"West 1–2 Shared Passage",pos:V3(8.3,0,148.7),yaw:3.02,pitch:0.025))
        teleports.append(Teleport(name:"East Galleria Guide",pos:V3(eastX(256.5),d,-3.8),yaw:-.pi/2,pitch:0.21))
        let landing = streetPoint(-1.8,4.7)
        teleports.append(Teleport(name:"Restaurant Street Access",pos:V3(landing.x,d,landing.y),yaw:-.pi/4,pitch:0.01))
        let outside = streetPoint(18,43)
        teleports.append(Teleport(name:"North Exterior Stair",pos:V3(outside.x,d,outside.y),yaw:-0.51,pitch:-0.08))
        teleports.append(Teleport(name:"Entrance Hall Junction",pos:V3(112.8,d,-12.4),yaw:-0.44,pitch:0.035))
        teleports.append(Teleport(name:"Hall End Terrace",pos:V3(144.1,d,-18.3),yaw:-3.01,pitch:0.055))
        teleports.append(Teleport(name:"Covered Drive",pos:V3(147.6,0,5.1),yaw:1.64,pitch:0.02))
        teleports.append(Teleport(name:"West 1 Loading Yard",pos:V3(112.2,0,74.5),yaw:2.35,pitch:0.12))
        teleports.append(Teleport(name:"West Truck Ramp",pos:V3(127.45,0,39.5),yaw:3.14,pitch:0.13))
        teleports.append(Teleport(name:"West 2 Loading Yard",pos:V3(-94.6,0,82.4),yaw:-1.79,pitch:0.11))
        teleports.append(Teleport(name:"Waterfront Turnaround",pos:V3(-118.6,0,64),yaw:3.14,pitch:0.04))
        teleports.append(Teleport(name:"Ariake West Pier Park",pos:V3(-135.8,0,213),yaw:-2.8,pitch:0.018))
        teleports.append(Teleport(name:"Pier Park Shelter",pos:V3(-136.5,0,370),yaw:-2.56,pitch:0.04))
        teleports.append(Teleport(name:"South Parking",pos:V3(-62,0,406.1),yaw:1.31,pitch:-0.05))
        teleports.append(Teleport(name:"P3 Lift Lobby",pos:V3(-90.25,World.deck,403.2),yaw:0,pitch:0.03))
        teleports.append(Teleport(name:"P3 Roof",pos:V3(-83,SouthGarage.heights[7],408),yaw:-1.74,pitch:-0.05))
        teleports.append(Teleport(name:"Palm Walk",pos:V3(-121,0,-81),yaw:-2.19,pitch:0.205))
        teleports.append(Teleport(name:"Station Garden",pos:V3(-72,0,-130.32),yaw:-1.53,pitch:0.055))
        teleports.append(Teleport(name:"Terminal Overlook",pos:V3(-92,d,-62),yaw:-2.96,pitch:0.06))
        teleports.append(Teleport(name:"Water Bus Bridge",pos:V3(-102,d,-67.5),yaw:.pi/2,pitch:0.02))
        teleports.append(Teleport(name:"Ariake Terminal",pos:V3(-132,d,-67.5),yaw:-.pi/2,pitch:0.05))
        teleports.append(Teleport(name:"Ariake Lounge",pos:V3(-134,d/2,-84),yaw:0.98,pitch:0))
        teleports.append(Teleport(name:"Ariake Pier",pos:V3(-186,0,-41.5),yaw:-1.57,pitch:0.07))
        teleports.append(Teleport(name:"Ariake Lift",pos:V3(-134.1,d,-71.5),yaw:.pi/2,pitch:0))
        teleports.append(Teleport(name:"Event Plaza Court",pos:V3(-53,d,-56),yaw:2.08,pitch:0.13))
        teleports.append(Teleport(name:"Garden Directory",pos:V3(-86,0,-129.76),yaw:.pi,pitch:0.265))
        teleports.append(Teleport(name:"Event Plaza North",pos:V3(-57,d,-58),yaw:2.94,pitch:0.12))
        teleports.append(Teleport(name:"Tower Glass Piers",pos:V3(0.8,d,-49),yaw:-2.38,pitch:0.25))
        teleports.append(Teleport(name:"Plaza Crossing",pos:V3(0.8,d,-92),yaw:.pi,pitch:0.075))
        teleports.append(Teleport(name:"West Atrium Stairs",pos:V3(8,0,132),yaw:-2.17,pitch:0.24))
        teleports.append(Teleport(name:"West Atrium Signs",pos:V3(15,0,101),yaw:-1.97,pitch:0.42))
        teleports.append(Teleport(name:"West Atrium Arrival",pos:V3(32,d,70.5),yaw:2.58,pitch:-0.26))
        teleports.append(Teleport(name:"West Long Escalator",pos:V3(-9.695,0,92),yaw:.pi,pitch:0.28))
        teleports.append(Teleport(name:"Rooftop Promenade",pos:V3(-82,u+0.6,86),yaw:-2.73,pitch:0.06))
        teleports.append(Teleport(name:"West 4 Terrace View",pos:V3(-47,u,128),yaw:-2.06,pitch:0.24))
        teleports.append(Teleport(name:"West Atrium Roof",pos:V3(-33,u,93),yaw:-2.04,pitch:0.26))
        teleports.append(Teleport(name:"Rooftop Pavilion",pos:V3(-47,u,99),yaw:-2.356,pitch:0.18))
        teleports.append(Teleport(name:"Main Entrance Doors",pos:V3(26.4,d,-5.75),yaw:-.pi/2,pitch:0.12))
        teleports.append(Teleport(name:"West Loading Aisle",pos:V3(-23,u,187),yaw:-1.03,pitch:0.25))
        teleports.append(Teleport(name:"West 4 Rooftop Doors",pos:V3(-29.3,u,135.9),yaw:-2.356,pitch:0.11))
        teleports.append(Teleport(name:"West 2 Shutters",pos:V3(-21,0,165),yaw:-1.78,pitch:0.18))
        if let wall = eastPartitions.first {
            teleports.append(Teleport(name:"East 1–2 Partition",pos:V3(wall.x-21,0,wall.mid+19),yaw:-0.88,pitch:0.21))
        }
        teleports.append(Teleport(name:"East 1 Service Bays",pos:V3(eastX(288.7)+15,0,87),yaw:.pi,pitch:0.15))
        teleports.append(Teleport(name:"East 1 Exterior Recess",pos:V3(222,0,59.5),yaw:-1.98,pitch:0.035))
        teleports.append(Teleport(name:"Plaza LED Display",pos:V3(32,d,-55),yaw:-2.86,pitch:0.22))
        teleports.append(Teleport(name:"Plaza Directory",pos:V3(0.8,d,-15.45),yaw:.pi,pitch:0.15))
        teleports.append(Teleport(name:"Entrance Hall Truss",pos:V3(88.15,d,-3.65),yaw:-0.72,pitch:0.29))
        teleports.append(Teleport(name:"Hall Glass Guides",pos:V3(108,d,-4.15),yaw:-.pi/2,pitch:0.145))
        teleports.append(Teleport(name:"West 3·4 Escalators",pos:V3(63.7,d,35.9),yaw:3 * .pi/4,pitch:0.16))
        teleports.append(Teleport(name:"West Lift",pos:V3(40.8,u,70.4),yaw:-2.63,pitch:0.06))
        teleports.append(Teleport(name:"West 1F Services",pos:V3(23.15,0,75.28),yaw:-0.27,pitch:0.08))
        teleports.append(Teleport(name:"West 2 Entrance Stair",pos:V3(-22.3,0,80.55),yaw:0.62,pitch:0.18))
        teleports.append(Teleport(name:"West 1 Gallery",pos:V3(46.38,d,75.45),yaw:2.95,pitch:0.04))
        teleports.append(Teleport(name:"West Atrium Overlook",pos:V3(33,d,139.76),yaw:1.07,pitch:-0.16))
        teleports.append(Teleport(name:"West 1 Kitchenette 5",pos:V3(45.55,d,143.66),yaw:-1.48,pitch:0.03))
        teleports.append(Teleport(name:"West 4 Organizer Office",pos:V3(22.48,World.upper,144.3),yaw:1.27,pitch:-0.1))
        teleports.append(Teleport(name:"West Atrium Exit",pos:V3(8,0,99.3),yaw:0,pitch:0.015))
        teleports.append(Teleport(name:"West Gallery Approach",pos:V3(0,0,95),yaw:-0.45,pitch:0.09))
        for (i,z) in [Float(257.54),327.93].enumerated() {
            teleports.append(Teleport(name:"South \(i+1) Organizer Office",pos:V3(-87.04,0,z+1.31),yaw:-2.81,pitch:-0.08))
        }
        for (i,pair) in southMeetingPairs.enumerated() {
            for room in 1...2 {
                let z = room==1 ? pair.left-0.93 : pair.right+0.93
                teleports.append(Teleport(name:"South \(i+1) Meeting Room \(room)",
                    pos:V3(-89.35,d,z),yaw:room==1 ? -1.05 : -2.09,pitch:-0.105))
            }
        }
        for r in southEndRooms {
            teleports.append(Teleport(name:r.title,pos:V3(r.x-r.offset,d,r.back-0.82),yaw:-1.2,pitch:-0.06))
        }
        teleports.append(Teleport(name:"South Conference Room A",pos:V3(-20.91,d,243.74),yaw:1.23,pitch:0.085))
        teleports.append(Teleport(name:"South Conference Room B",pos:V3(-44.14,d,243.94),yaw:-1.22,pitch:0.105))
        teleports.append(Teleport(name:"South 2F Restrooms",pos:V3(-72.1,d,246.71),yaw:2.36,pitch:0.084))
        teleports.append(Teleport(name:"South Escalator Hall 1F",pos:V3(-86.4,0,240.75),yaw:-0.8,pitch:0.24))
        teleports.append(Teleport(name:"South Escalator Hall 4F",pos:V3(-85.62,u,238.95),yaw:-0.81,pitch:-0.21))
        teleports.append(Teleport(name:"South 3 Meeting Rooms 1–2",pos:V3(-74.4,u,257.5),yaw:-0.55,pitch:0.035))
        teleports.append(Teleport(name:"South 3 Meeting Rooms 3–7",pos:V3(-39.3,u,257.8),yaw:-0.6,pitch:0.03))
        teleports.append(Teleport(name:"South Truck Yard 1F",pos:V3(0.96,0,279),yaw:1.57,pitch:0.09))
        teleports.append(Teleport(name:"South Truck Yard 4F",pos:V3(1.04,u,286.75),yaw:1.57,pitch:0.17))
        teleports.append(Teleport(name:"West–South Truck Road",pos:V3(-57,u,222),yaw:.pi,pitch:0.06))
        teleports.append(Teleport(name:"South Pier Road",pos:V3(-97.6,0,274.7),yaw:-2.16,pitch:0.06))
        teleports.append(Teleport(name:"South 1 Parking Row",pos:V3(-4.66,0,282.2),yaw:-2.64,pitch:0.035))
        teleports.append(Teleport(name:"South 2 Parking Row",pos:V3(-6.32,0,348.5),yaw:-1.57,pitch:-0.22))
        teleports.append(Teleport(name:"South 4F Rail Outlook",pos:V3(1.46,u,327.8),yaw:-1.99,pitch:-0.13))
        teleports.append(Teleport(name:"7F Lobby North",pos:V3(-9.9,43.55,-23.7),yaw:-1.4,pitch:0.012))
        teleports.append(Teleport(name:"7F Lobby South",pos:V3(9.16,43.55,23.08),yaw:1.86,pitch:0.015))
        teleports.append(Teleport(name:"Sky Dining",pos:V3(7.83,52.6,-31.55),yaw:0.75,pitch:-0.045))
        teleports.append(Teleport(name:"8F Meeting Corridor",pos:V3(19.78,52.6,28.7),yaw:1.56,pitch:0.016))
        teleports.append(Teleport(name:"Plaza Glass Canopy",pos:V3(0.8,d,-116.48),yaw:2.98,pitch:0.315))
        teleports.append(Teleport(name:"East 2 Moving Walks",pos:V3(eastX(393),d,-3.825),yaw:.pi/2,pitch:-0.17))
        teleports.append(Teleport(name:"East 2 Stone Inlay",pos:V3(eastX(369.75),0,-8.65),yaw:.pi,pitch:-0.19))
        teleports.append(Teleport(name:"East 2 Lobby",pos:V3(eastX(369.75),0,-3.65),yaw:.pi,pitch:0.21))
    }
}
