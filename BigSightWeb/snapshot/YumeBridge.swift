import Foundation
import simd

// Yume-no-Ohashi over Ariake West Canal. Plan from OpenStreetMap and the GSI
// aerial, approaches from the GSI 5 m grid, the arch from side photographs.
enum YumePlan {
    static let foot:Float = -558, joint:Float = -618, landing:Float = -1004, tail:Float = -1160
    static let axis:Float = -385, half:Float = 20, radius:Float = 30
    static let circles:[Float] = [-863,-733.5]
    static let west:Float = -898, abutment:Float = -978

    private static func arch(_ x:Float) -> Float { 11-1.525e-4*(x+832)*(x+832) }
    static func height(_ x:Float) -> Float {
        if x >= foot || x <= tail { return 0 }
        if x > joint { return arch(joint)*(foot-x)/(foot-joint) }
        if x < landing { return arch(landing)*(x-tail)/(landing-tail) }
        return arch(x)
    }
    // Half the deck width, wider where the round terraces overhang the canal.
    static func reach(_ x:Float) -> Float {
        circles.reduce(half) { max($0,(max(0,radius*radius-(x-$1)*(x-$1))).squareRoot()) }
    }
    static let stations:[Float] = {
        var out = stride(from:landing,to:joint,by:9.65).filter { x in circles.allSatisfy { abs(x-$0)>24 } }+[joint]
        let edge = asin(half/radius)
        for c in circles {
            for i in 0...20 { out.append(c-radius*cos(edge+(Float.pi-2*edge)*Float(i)/20)) }
        }
        return out.sorted()
    }()

    // The canal runs north from the south channel to the bay.
    static let ariake:[P2] = [P2(-661,-110),P2(-663,-155),P2(-668,-259),P2(-672,-269),P2(-668,-282),P2(-663,-439),P2(-701,-440)]
    static func bank(_ z:Float) -> Float { -701-(z+440)*(-8.0/1060) }
}

extension World {
    private func trim(_ a:Float,_ b:Float,_ h:Float,_ t:Float,_ c:Float,_ e:Float,_ m:Mat) {
        box(a,b,h,t,c,e,m,solid:false)
    }
    private func strut(_ a:V3,_ b:V3,_ w:Float,_ m:Mat) {
        beams.append(Beam(p0:a,p1:b,width:w,height:w,mat:m))
    }
    private func face(_ a:V3,_ b:V3,_ c:V3,_ d:V3,_ m:Mat) { bridgeFaces.append((a,b,c,d,m)) }

    func addYumeBridge() {
        yumeDeck()
        yumeApproaches()
        yumeRails()
        yumeLights()
        yumePlanting()
        yumeCanal()
        let bounds = Poly.rect(YumePlan.landing,-598,YumePlan.axis-YumePlan.radius,YumePlan.axis+YumePlan.radius)
        for level in 0...1 { area("Yume-no-Ohashi","夢の大橋",level,bounds,.outdoor,label:false) }
    }

    private func yumeDeck() {
        let h = YumePlan.height, axis = YumePlan.axis, xs = YumePlan.stations
        func girder(_ x:Float) -> Float {
            YumePlan.circles.reduce(Float(2.1)) { $0+2.2*exp(-(x-$1)*(x-$1)/560) }
        }
        for (a,b) in zip(xs,xs.dropFirst()) {
            let (ra,rb) = (YumePlan.reach(a),YumePlan.reach(b)), (ya,yb) = (h(a),h(b))
            let bank = b <= YumePlan.abutment+1
            rampSolid(P2(a,axis),P2(b,axis),width:2*max(ra,rb),y0:ya,y1:yb,hollow:!bank,conveyor:0,soffit:2)
            face(V3(a,ya,axis-ra),V3(a,ya,axis+ra),V3(b,yb,axis+rb),V3(b,yb,axis-rb),.yumePaver)
            for s:Float in [-1,1] {
                // Pale kerb, sloping fascia and the darker girder beneath it.
                let rows:[(Float,Float,Float,Float,Mat)] = [
                    (ra-0.55,rb-0.55,-0.22,-0.22,.southStone),(ra-0.55,rb-0.55,0,0,.southStone),(ra+0.15,rb+0.15,0,0,.southStone),(ra+0.15,rb+0.15,0.75,0.75,.southStone),
                    (ra-0.9,rb-0.9,1.75,1.75,.bridgePier),(min(ra,20)-6,min(rb,20)-6,girder(a),girder(b),.bridgePier),(0,0,girder(a),girder(b),.bridgePier)]
                for (p,q) in zip(rows,rows.dropFirst()) {
                    let quad = [V3(a,ya-p.2,axis+s*p.0),V3(a,ya-q.2,axis+s*q.0),V3(b,yb-q.3,axis+s*q.1),V3(b,yb-p.3,axis+s*p.1)]
                    if s>0 { face(quad[0],quad[1],quad[2],quad[3],q.4) } else { face(quad[3],quad[2],quad[1],quad[0],q.4) }
                }
            }
        }
        for x in [YumePlan.joint,YumePlan.abutment] { trim(x-0.22,x+0.22,h(x)-0.1,h(x)+0.025,axis-19.4,axis+19.4,.dark) }
        // Curved bands swing from one parapet to the other between the terraces.
        func sway(_ x:Float,_ i:Int) -> Float { axis+13*sin((x+798)*2*Float.pi/129.5)+Float(i-2)*1.5 }
        for i in 0..<5 {
            for x in stride(from:Float(-960),to:-630,by:3) {
                let (p,q) = (sway(x,i),sway(x+3,i)), (ya,yb) = (h(x)+0.016,h(x+3)+0.016)
                face(V3(x,ya,p-0.09),V3(x,ya,p+0.09),V3(x+3,yb,q+0.09),V3(x+3,yb,q-0.09),.bridgePier)
            }
        }
        for c in YumePlan.circles {
            // Compass cross and the ring of radial slabs on each terrace.
            for s in stride(from:Float(-11),to:11,by:2) {
                face(V3(c+s,h(c+s)+0.02,axis-0.22),V3(c+s,h(c+s)+0.02,axis+0.22),V3(c+s+2,h(c+s+2)+0.02,axis+0.22),V3(c+s+2,h(c+s+2)+0.02,axis-0.22),.southStone)
            }
            face(V3(c-0.22,h(c-0.22)+0.021,axis-11),V3(c-0.22,h(c-0.22)+0.021,axis+11),V3(c+0.22,h(c+0.22)+0.021,axis+11),V3(c+0.22,h(c+0.22)+0.021,axis-11),.southStone)
            for s:Float in [-1,1] {
                for i in 0..<15 {
                    let t = 0.62+(Float.pi-1.24)*Float(i)/14
                    func p(_ r:Float,_ w:Float) -> V3 {
                        let a = t+w/r, x = c+r*cos(a)
                        return V3(x,h(x)+0.018,axis+s*r*sin(a))
                    }
                    let q = [p(20.5,-0.12),p(28.6,-1.1),p(28.6,1.1),p(20.5,0.12)]
                    if s>0 { face(q[3],q[2],q[1],q[0],.promenadeBrick) } else { face(q[0],q[1],q[2],q[3],.promenadeBrick) }
                }
            }
            // Wall pier with rounded ends.
            let pier = (0..<20).map { i -> P2 in
                let a = Float(i)*Float.pi/10+Float.pi/20
                return P2(c+2.7*cos(a),axis+(sin(a)>0 ? 15.6 : -15.6)+2.7*sin(a))
            }
            prism(pier,-3,h(c)-3.6,.bridgePier)
            trim(c-3.4,c+3.4,h(c)-4.9,h(c)-3.6,axis-15.5,axis+15.5,.bridgePier)
        }
        for x:Float in [-655,-930] { box(x-0.8,x+0.8,-3,h(x)-2,axis-15,axis+15,.bridgePier) }
        box(YumePlan.joint-0.6,YumePlan.joint,0,h(YumePlan.joint)-0.3,axis-19.8,axis+19.8,.bridgePier)
        box(YumePlan.abutment,YumePlan.abutment+0.6,0,h(YumePlan.abutment)-0.3,axis-19.8,axis+19.8,.bridgePier)
    }

    private func yumeApproaches() {
        let h = YumePlan.height, axis = YumePlan.axis, w = YumePlan.half
        func slab(_ x0:Float,_ x1:Float,_ z0:Float,_ z1:Float,_ m:Mat,_ lift:Float = 0) {
            face(V3(x0,h(x0)+lift,z0),V3(x0,h(x0)+lift,z1),V3(x1,h(x1)+lift,z1),V3(x1,h(x1)+lift,z0),m)
        }
        func cheeks(_ x0:Float,_ x1:Float) {
            for s:Float in [-1,1] {
                let z = axis+s*w
                let q = [V3(x0,h(x0),z),V3(x0,-0.05,z),V3(x1,-0.05,z),V3(x1,h(x1),z)]
                if s>0 { face(q[0],q[1],q[2],q[3],.southStone) } else { face(q[3],q[2],q[1],q[0],.southStone) }
            }
        }
        rampSolid(P2(YumePlan.foot,axis),P2(YumePlan.joint,axis),width:2*w,y0:0,y1:h(YumePlan.joint),hollow:false,conveyor:0)
        slab(YumePlan.joint,-598,axis-w,axis+w,.yumePaver)
        slab(-598,-589,axis-w,axis+w,.promenadeBrick)
        slab(-589,YumePlan.foot,axis-w,axis+w,.promenadeStone)
        cheeks(YumePlan.joint,YumePlan.foot)
        rampSolid(P2(YumePlan.tail,axis),P2(YumePlan.landing,axis),width:2*w,y0:0,y1:h(YumePlan.landing),hollow:false,conveyor:0)
        slab(YumePlan.tail,YumePlan.landing,axis-w,axis+w,.promenadeBrick)
        slab(-1120,-1034,axis-9,axis+9,.gardenLawn,0.03)
        cheeks(YumePlan.tail,YumePlan.abutment)
        for i in 0..<7 {
            let x = -1112+Float(i)*11.4
            evergreens.append((V3(x,h(x),axis+(i%2==0 ? 4 : -4)),2.6,3.2))
        }
        // Planted banks soften both sides of the western approach.
        for z:Float in [axis-w-9,axis+w] { trim(YumePlan.tail,-985,0,0.03,z,z+9,.gardenLawn) }
        for i in 0..<10 {
            let x = -1146+Float(i)*16.8
            for s:Float in [-1,1] { evergreens.append((V3(x+Float((i*3)%4),0,axis+s*(w+4.8)),4.6,6+Float((i*5)%4)*0.6)) }
        }
    }

    // Bronze pickets between posts, following the arch and the round terraces.
    private func yumeRail(_ line:[P2]) {
        let h = YumePlan.height
        func at(_ p:P2,_ y:Float) -> V3 { V3(p.x,h(p.x)+0.22+y,p.y) }
        for (a,b) in zip(line,line.dropFirst()) {
            let length = simd_distance(a,b), d = (b-a)/length, n = P2(-d.y,d.x)
            solids.append(Solid(pts:Poly.normalized([a+n*0.1,b+n*0.1,b-n*0.1,a-n*0.1]),y0:min(h(a.x),h(b.x))-0.3,y1:max(h(a.x),h(b.x))+1.35))
            strut(at(a,1.08),at(b,1.08),0.11,.yumeRail); strut(at(a,0.12),at(b,0.12),0.06,.yumeRail)
            let count = max(1,Int(length/0.3))
            for i in 0..<count {
                let p = a+d*(length*Float(i)/Float(count)), v = d*0.045
                let q = [at(p-v,0),at(p+v,0),at(p+v,1.06),at(p-v,1.06)]
                face(q[0],q[1],q[2],q[3],.yumeRail); face(q[3],q[2],q[1],q[0],.yumeRail)
            }
            let post = at(a,0)
            trim(a.x-0.09,a.x+0.09,post.y-0.1,post.y+1.16,a.y-0.09,a.y+0.09,.yumeRail)
        }
    }

    private func yumeEdge(_ side:Float) -> [P2] {
        YumePlan.stations.map { P2($0,YumePlan.axis+side*(YumePlan.reach($0)-0.2)) }
    }

    private func yumeRails() {
        let z = YumePlan.half-0.2
        for s:Float in [-1,1] {
            let before = stride(from:Float(-1124),to:YumePlan.landing,by:10), after = stride(from:YumePlan.joint+6,through:-564,by:9)
            func side(_ x:Float) -> P2 { P2(x,YumePlan.axis+s*z) }
            yumeRail(before.map(side) + yumeEdge(s) + after.map(side))
        }
    }

    // Lamps modelled on firemen's standards and garden lanterns.
    private func yumeColumn(_ x:Float,_ z:Float,_ top:Float) {
        let y = YumePlan.height(x)
        columns(xs:[x],zs:[z],y-0.3,y+1.9,size:0.94,round:true,mat:.yumePost)
        columns(xs:[x],zs:[z],y+1.9,y+top,size:0.7,round:true,mat:.yumePost)
        for band:Float in [2.9,3.45] { columns(xs:[x],zs:[z],y+band,y+band+0.36,size:0.74,round:true,mat:.southStone) }
    }
    private func yumeGlobe(_ x:Float,_ y:Float,_ z:Float,_ r:Float = 0.22) {
        for (lo,hi,k) in [(Float(-1),Float(-0.55),Float(0.7)),(-0.55,0.55,1),(0.55,1,0.7)] {
            prism((0..<6).map { let a = Float($0)*Float.pi/3; return P2(x+r*k*cos(a),z+r*k*sin(a)) },y+lo*r,y+hi*r,.light,solid:false)
        }
    }
    private func yumeRing(_ x:Float,_ y:Float,_ z:Float,_ r:Float) {
        func p(_ i:Int) -> V3 { let a = Float(i)*Float.pi/6; return V3(x+r*cos(a),y,z+r*sin(a)) }
        for i in 0..<12 { strut(p(i),p(i+1),0.09,.yumeRail) }
        for i in 0..<4 { strut(V3(x,y,z),p(i*3),0.06,.yumeRail) }
    }
    private func yumeLights() {
        let h = YumePlan.height, rows:[(Float,[Float],[Float])] = [
            (-395.5,[-994,-963,-938,-810,-785,-681.6,-645,-609.7],[-889,-837,-759.5,-707]),
            (-375,[-979,-952.5,-913,-813,-787,-654,-630,-606.6],[-889,-837,-759.5,-707])]
        for (z,lanterns,standards) in rows {
            for x in lanterns {
                let y = h(x)
                yumeColumn(x,z,5.4)
                columns(xs:[x],zs:[z],y+5.4,y+5.55,size:1.9,round:true,mat:.yumePost)
                for i in 0..<4 { let a = Float(i)*Float.pi/2+0.78; yumeGlobe(x+0.72*cos(a),y+5.8,z+0.72*sin(a),0.25) }
            }
            for x in standards {
                let y = h(x)
                yumeColumn(x,z,5)
                columns(xs:[x],zs:[z],y+5,y+7.7,size:0.52,round:true,mat:.yumePost)
                columns(xs:[x],zs:[z],y+7.7,y+13.6,size:0.2,round:true,mat:.yumeRail)
                columns(xs:[x],zs:[z],y+8.3,y+8.4,size:2.1,round:true,mat:.yumeRail)
                for t in 0..<5 {
                    let v = y+9.6+Float(t)*0.92
                    yumeRing(x,v,z,1.12); yumeRing(x,v-0.38,z,0.76)
                    for i in 0..<6 { let a = Float(i)*Float.pi/3; yumeGlobe(x+0.72*cos(a),v+0.18,z+0.72*sin(a)) }
                }
            }
        }
        // Forked lamps stand just inside the parapet.
        for s:Float in [-1,1] {
            for x in stride(from:Float(-1000),through:-622,by:7.6) {
                let y = h(x), z = YumePlan.axis+s*(YumePlan.reach(x)-0.5)
                for e:Float in [-0.17,0.17] {
                    strut(V3(x+e,y,z),V3(x+e,y+2.7,z),0.07,.steel); strut(V3(x+e,y+2.7,z),V3(x+e*2.2,y+3.35,z),0.06,.steel)
                }
                strut(V3(x-0.17,y+2.55,z),V3(x+0.17,y+2.55,z),0.06,.steel)
                yumeGlobe(x,y+3.02,z,0.2)
            }
        }
    }

    private func yumePlanting() {
        let h = YumePlan.height, axis = YumePlan.axis
        func bed(_ pts:[P2]) {
            let ys = pts.map { h($0.x) }
            prism(pts,ys.min()!-0.2,ys.max()!+0.42,.southStone)
            let c = pts.reduce(P2(0,0),+)/Float(pts.count)
            prism(pts.map { $0+(c-$0)*0.1 },ys.max()!+0.42,ys.max()!+0.86,.clippedHedge,solid:false)
        }
        for (side,centers) in [(Float(-1),[Float(-902.5),-772.5,-643]),(1,[-953.5,-824,-694])] {
            for x in centers {
                func edge(_ i:Int) -> [P2] {
                    let u = Float(i)/4-1, b = 1-u*u, spread = Float(0.9)
                    return [P2(x+u*(13+spread),axis+side*(15.4-1.15*b)),P2(x+u*(13-spread),axis+side*(10.3+1.8*b))]
                }
                for i in 0..<8 { let (a,b) = (edge(i),edge(i+1)); bed([a[0],b[0],b[1],a[1]]) }
            }
        }
        for c in YumePlan.circles {
            for (u,v) in [(Float(-1),Float(-1)),(1,-1),(-1,1),(1,1)] {
                bed([P2(c+u*9.2,axis+v*10.4),P2(c+u*13.8,axis+v*10.4),P2(c+u*11.6,axis+v*13.2),P2(c+u*9.2,axis+v*14.8)])
            }
        }
    }

    private func yumeCanal() {
        let west = YumePlan.west
        // Vertical quay and planted strip on the Aomi side.
        for (z0,z1) in [(Float(-662),Float(-112))] {
            trim(west-0.2,west+0.25,-0.6,0.3,z0,z1,.dark)
            trim(west-0.8,west+0.3,0.3,0.55,z0,z1,.concrete)
            overlay(Poly.rect(west-7,west-0.8,z0,z1),.promenadeBrick,y:0.05,t:0.02)
            overlay(Poly.rect(west-32,west-7,z0,z1),.gardenLawn,y:0.03,t:0.02)
            // The sunken road under the western span.
            overlay(Poly.rect(-963,-933,z0,z1),.asphalt,y:0.03,t:0.02)
            for x:Float in [-955.5,-940.5] {
                for z in stride(from:z0+4,to:z1-4,by:10) { overlay(Poly.rect(x-0.08,x+0.08,z,z+5),.rescueWhite,y:0.05,t:0.006) }
            }
            for x:Float in [-963,-948,-933] { trim(x-0.25,x+0.25,0,0.85,z0,z1,.concrete) }
        }
        for i in 0..<36 {
            let z = -655+Float(i)*15
            if abs(z-YumePlan.axis)<26 || (-206 ... -146).contains(z) || (-512 ... -462).contains(z) || (-584 ... -562).contains(z) || z < -600 { continue }
            evergreens.append((V3(west-14-Float((i*7)%5)*2.4,0,z),5.4,6+Float((i*3)%5)*0.7))
        }
        // Riprap below the brick walk on the Ariake side.
        let line = YumePlan.ariake.dropLast()
        for (a,b) in zip(line,line.dropFirst()) {
            let length = simd_distance(a,b), d = (b-a)/length, out = P2(d.y,-d.x)
            guard length>12 else { continue }
            for i in 0..<Int(length/1.7) {
                let p = a+d*(Float(i)*1.7+0.6)
                for (row,y) in [Float(0.12),-0.12].enumerated() {
                    let r = 0.75+0.22*sin(Float(i)*2.3+Float(row)), q = p+out*(-0.5+Float(row)*1.35+0.25*sin(Float(i)*1.7))
                    let turn = Float(i)*1.13+Float(row)
                    prism((0..<5).map { let k = turn+Float($0)*1.2566; return q+P2(cos(k),sin(k))*r },-0.8,y+0.14*sin(Float(i)*3.1),.concrete,solid:false)
                }
            }
        }
        for (z0,z1) in [(Float(-437),Float(-405.5)),(-364.5,-205)] {
            overlay(Poly.rect(-660.5,-655.5,z0,z1),.promenadeBrick,y:0.05,t:0.02)
            overlay(Poly.rect(-655.5,-645,z0,z1),.gardenLawn,y:0.03,t:0.02)
            overlay(Poly.rect(-645,-634,z0,z1),.promenadeBrick,y:0.05,t:0.02)
            for z in stride(from:z0+1,to:z1,by:3) { columns(xs:[-660.8],zs:[z],0,0.62,size:0.24,round:true,mat:.southStone) }
            for z in stride(from:z0+7,to:z1,by:15) { evergreens.append((V3(-650.5,0,z),3.6,4.6)) }
        }
        // Lawns and the winding path of the waterside park north of the bridge.
        for (x0,x1,z0,z1) in [(Float(-698),Float(-680),Float(-566),Float(-504)),(-675,-648,-566,-446),(-698,-680,-466,-446),(-645,-634,-470,-446)] {
            overlay(Poly.rect(x0,x1,z0,z1),.gardenLawn,y:0.03,t:0.02)
        }
        ribbons.append(Ribbon(line:[P2(-677.5,-566),P2(-677.5,-482),P2(-662,-470),P2(-646.5,-455),P2(-640,-437)],width:3.4,y:0.075,thickness:0,mat:.path))
        for (x,z) in [(Float(-653),Float(-556)),(-661,-559),(-670,-556),(-652,-520),(-654,-463),(-690,-455),(-640,-462),(-639,-450)] {
            evergreens.append((V3(x,0,z),4.2,5.6))
        }
        // The disused road bridge and the pipe truss to the north.
        let from = west-6, to = YumePlan.bank(-490)+22
        trim(from,to,1.7,2.9,-480,-469,.guideway); trim(from,to,2.9,3,-480,-469,.asphalt)
        for z:Float in [-480,-469.3] { trim(from,to,3,3.7,z,z+0.3,.concrete) }
        for x in [from-0.6,to] { box(x,x+0.6,0,3,-480,-469,.concrete) }
        for x:Float in [-880,-841,-789,-750,-711] {
            trim(x-1.2,x+1.2,-2,1.7,-479,-470,.concrete)
            trim(x-1.2,x+1.2,-2,1.7,-503,-498,.concrete)
        }
        for z:Float in [-502,-498.8] {
            for y:Float in [1.9,5.3] { strut(V3(west,y,z),V3(-701,y,z),0.34,.red) }
            for i in 0..<33 {
                let x = west+Float(i)*5.97
                strut(V3(x,1.9,z),V3(x+2.98,5.3,z),0.22,.red); strut(V3(x+2.98,5.3,z),V3(x+5.97,1.9,z),0.22,.red)
            }
        }
        for i in 0...33 { let x = west+Float(i)*5.97; strut(V3(x,1.9,-502),V3(x,1.9,-498.8),0.2,.red) }
        strut(V3(west,2.7,-500.4),V3(-701,2.7,-500.4),1.1,.steel)
        // Footway beside the bay road, level with the banks.
        trim(west,YumePlan.bank(-574)+0.5,-0.7,0.06,-577,-571.6,.concrete)
    }
}
