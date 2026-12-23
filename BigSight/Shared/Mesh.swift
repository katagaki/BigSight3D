import SceneKit

final class MeshBuilder {
    private var positions: [SCNVector3] = []
    private var normals: [SCNVector3] = []
    private var uvs: [CGPoint] = []
    private var indices: [Int32] = []

    var isEmpty: Bool { indices.isEmpty }

    private func push(_ p: V3, _ n: V3) {
        positions.append(SCNVector3(p.x, p.y, p.z))
        normals.append(SCNVector3(n.x, n.y, n.z))
        let a = abs(n)
        if a.y >= a.x && a.y >= a.z {
            uvs.append(CGPoint(x: CGFloat(p.x), y: CGFloat(p.z)))
        } else if a.x >= a.z {
            uvs.append(CGPoint(x: CGFloat(p.z), y: CGFloat(-p.y)))
        } else {
            uvs.append(CGPoint(x: CGFloat(p.x), y: CGFloat(-p.y)))
        }
    }

    func tri(_ a: V3, _ b: V3, _ c: V3) {
        let cross = simd_cross(b - a, c - a)
        guard simd_length_squared(cross) > 1e-10 else { return }
        let n = simd_normalize(cross)
        let base = Int32(positions.count)
        push(a, n); push(b, n); push(c, n)
        indices += [base, base + 1, base + 2]
    }

    func leaf(_ a:V3,_ b:V3,_ c:V3,_ d:V3,normal:V3) {
        let base = Int32(positions.count), front = simd_dot(simd_cross(b-a,c-a),normal)>0
        for p in front ? [a,b,c,d] : [d,c,b,a] { push(p,normal) }
        indices += [base,base+1,base+2,base,base+2,base+3]
    }

    func limb(_ a:V3,_ b:V3,_ r0:Float,_ r1:Float,sides:Int) {
        let axis = simd_normalize(b-a), base = Int32(positions.count), n = Int32(sides)
        let u = simd_normalize(simd_cross(axis,abs(axis.y)<0.95 ? V3(0,1,0) : V3(1,0,0))), v = simd_cross(axis,u)
        for k in 0..<sides {
            let t = Float(k)*2*Float.pi/Float(sides), w = u*cos(t)+v*sin(t)
            push(a+w*r0,w); push(b+w*r1,w)
        }
        for k in 0..<n {
            let i = base+k*2, j = base+(k+1)%n*2
            indices += [i,j,j+1,i,j+1,i+1]
        }
    }

    func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3) {
        var cross = simd_cross(b - a, c - a)
        if simd_length_squared(cross) < 1e-10 { cross = simd_cross(c - a, d - a) }
        guard simd_length_squared(cross) > 1e-10 else { return }
        let n = simd_normalize(cross)
        let base = Int32(positions.count)
        push(a, n); push(b, n); push(c, n); push(d, n)
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    func punchedSeat(_ a:V3,_ b:V3,_ c:V3,_ d:V3) {
        let depth = simd_distance(a,b)
        guard depth>0.044 else { quad(a,b,c,d); return }
        let along = simd_normalize(b-a), across = simd_normalize(d-a)
        let rows = Int((depth/0.017).rounded())
        let step = depth/Float(rows)
        let span = simd_distance(a,d)
        let pitch:Float = 0.018
        let radius:Float = 0.0074
        let circle = (0..<8).map { i -> V3 in
            let angle = Float(i)*Float.pi/4
            return radius*(along*cos(angle)+across*sin(angle))
        }
        for row in 0..<rows {
            let start = a+along*(Float(row)*step)
            let offset:Float = row%2==0 ? 0.011 : 0.02
            let end = offset+31*pitch
            let rise = along*step
            for (l,r) in [(Float(0),offset),(end,span)] {
                let left = start+across*l, right = start+across*r
                quad(left,left+rise,right+rise,right)
            }
            let u = rise/2, v = across*(pitch/2)
            let border = [u,u+v,v,v-u,-u,-u-v,-v,u-v]
            for column in 0..<31 {
                let center = start+u+across*(offset+(Float(column)+0.5)*pitch)
                for i in 0..<8 {
                    let j = (i+1)%8
                    quad(center+border[i],center+border[j],center+circle[j],center+circle[i])
                }
            }
        }
    }

    // Local coordinates follow each West Hall trench, including mirrored
    // runs. Keep one full lid across the width and no partial end plates.
    func westServiceCover(_ p:PrismItem) {
        let start = uvs.count
        prism(p.pts,y0:p.y0,y1:p.y1,bottom:false)
        let low = p.pts.reduce(P2(repeating:Float.infinity)) { simd_min($0,$1) }
        let high = p.pts.reduce(P2(repeating:-Float.infinity)) { simd_max($0,$1) }
        let size = high-low
        let run = max(size.x,size.y)
        let count:Float = p.y1>World.upper ? 1 : max(1,(run/1.8).rounded())
        for i in start..<uvs.count {
            let v = positions[i]
            let q = (P2(Float(v.x),Float(v.z))-low)/size
            let along = size.x>size.y ? q.x : q.y
            let across = size.x>size.y ? q.y : q.x
            uvs[i] = CGPoint(x:CGFloat(along*count),y:CGFloat(across))
        }
    }

    // Fit complete lids between the ends of a trench. Keep the UV axes
    // aligned with its edges even on the two diagonal gallery returns.
    func fittedPit(_ p:PrismItem, pitch:Float) {
        let start = uvs.count
        prism(p.pts,y0:p.y0,y1:p.y1,bottom:false)
        let origin = p.pts[0]
        let a = p.pts[1]-origin, b = p.pts[3]-origin
        let along = abs(a.x)>abs(b.x) ? a : b
        let across = abs(a.x)>abs(b.x) ? b : a
        let turn = abs(across.y)>2
        let n = max(1,(simd_length(turn ? across : along)/pitch).rounded())
        for i in start..<uvs.count {
            let v = positions[i]
            let dx = (Float(v.x)-origin.x)/along.x
            let dz = (Float(v.z)-origin.y-dx*along.y)/across.y
            uvs[i] = CGPoint(x:CGFloat(n*(turn ? dz : dx)),y:CGFloat(turn ? dx : dz))
        }
    }

    // Measure from the lobby-side corner so reflected fittings follow
    // each room's own grid, including the rotated north row.
    func officeFloor(_ p:[P2], y:Float) {
        let start = uvs.count
        prism(p,y0:y-0.01,y1:y,bottom:false)
        let side:Float = p[0].y > 0 ? 1 : -1
        let u = p.map { side*$0.x }.min()!
        let v = p.map { -side*$0.y }.min()!
        // Encode the grid extents as 32 m offsets in the two UV channels.
        // A room is under 20 m across, so interpolation preserves both counts.
        let nx = floor((p.map { side*$0.x }.max()! - u + 0.55)/2.5)
        let nz = floor((p.map { -side*$0.y }.max()! - v + 0.8)/2.35)
        for i in start..<uvs.count {
            let q = positions[i]
            uvs[i] = CGPoint(x:CGFloat(side)*q.x+CGFloat(32*nx-u), y:CGFloat(-side)*q.z+CGFloat(32*nz-v))
        }
    }

    // The collision model uses ten vertices for a circular support. Rebuild
    // only regular rings, keeping hard cap edges and radial side normals.
    func roundSupport(_ item:PrismItem) -> Bool {
        let ring = item.pts
        guard ring.count == 10 else { return false }
        let center = (ring[0]+ring[5])*0.5
        let radius = simd_distance(center,ring[0])
        guard radius > 0.04 else { return false }
        let axis = (ring[0]-center)/radius
        let tangent = P2(-axis.y,axis.x)
        let count = radius > 0.3 ? 40 : 20
        func radial(_ i:Int) -> P2 {
            let a = Float(i)*2*Float.pi/Float(count)
            return axis*cos(a)+tangent*sin(a)
        }
        for i in ring.indices {
            if simd_distance(ring[i],center+radius*radial(i*(count/10))) > 0.001 { return false }
        }
        let low = V3(center.x,item.y0,center.y), high = V3(center.x,item.y1,center.y)
        for i in 0..<count {
            let a = radial(i), b = radial((i+1)%count)
            let u = V3(a.x,0,a.y), v = V3(b.x,0,b.y)
            let l = radius*u, r = radius*v
            tri(high,high+r,high+l)
            if item.y0 > 0.5 { tri(low,low+l,low+r) }
            let k = Int32(positions.count)
            push(low+l,u); push(high+l,u); push(high+r,v); push(low+r,v)
            indices += [k,k+1,k+2,k,k+2,k+3]
        }
        return true
    }

    static func fareGate(_ item:PrismItem,builder:(Mat)->MeshBuilder) {
        let center = (item.pts[0]+item.pts[2])/2
        var profile = [P2]()
        for corner in 0..<4 {
            let c = P2(corner==0 || corner==3 ? 0.88 : -0.88,corner<2 ? 0.84 : 0.20)
            for step in 0...6 {
                let a = Float(corner*6+step)*Float.pi/12
                profile.append(c+0.12*P2(cos(a),sin(a)))
            }
        }
        let steel = builder(.rinkaiGate)
        let index = RinkaiPlan.posts.firstIndex { abs($0-center.x)<0.001 }!
        func point(_ p:P2,_ dx:Float) -> V3 { V3(center.x+dx,p.y,center.y+p.x) }
        for i in profile.indices {
            let a = profile[i], b = profile[(i+1)%profile.count]
            let z = (a.x+b.x)/2
            for side:Float in [-1,1] {
                let lane = side>0 ? index : index+1
                let tint:Mat = RinkaiPlan.icOnly.contains(lane) ? .rinkaiIC : .dark
                let face = builder(abs(z)>0.86 ? tint : .dark)
                let l:Float = side>0 ? -0.15 : 0.008
                face.quad(point(a,l),point(a,l+0.142),point(b,l+0.142),point(b,l))
                let x = side*0.15
                steel.tri(point(P2(0,0.52),x),point(side>0 ? b : a,x),point(side>0 ? a : b,x))
            }
            steel.quad(point(a,-0.008),point(a,0.008),point(b,0.008),point(b,-0.008))
        }
    }

    func columnNotice(_ p:PrismItem) {
        let count = p.pts.count-1
        for i in 0..<count {
            let left = p.pts[count-i], right = p.pts[count-i-1]
            let u = CGFloat(i)/CGFloat(count), v = CGFloat(i+1)/CGFloat(count)
            let base = uvs.count
            func point(_ q:P2,_ y:Float) -> V3 { V3(q.x,y+World.rinkaiRise(q.x),q.y) }
            quad(point(left,p.y0),point(right,p.y0),point(right,p.y1),point(left,p.y1))
            uvs[base] = CGPoint(x:u,y:1)
            uvs[base+1] = CGPoint(x:v,y:1)
            uvs[base+2] = CGPoint(x:v,y:0)
            uvs[base+3] = CGPoint(x:u,y:0)
            if i>0 {
                let a = normals[base-3], b = normals[base]
                let n = simd_normalize(V3(Float(a.x+b.x),0,Float(a.z+b.z)))
                for j in [base-3,base-2,base,base+3] { normals[j] = SCNVector3(n.x,0,n.z) }
            }
        }
    }

    func glassBlocks(_ p:PrismItem) {
        let start = uvs.count
        prism(p.pts,y0:p.y0,y1:p.y1)
        let offset = (4.6-(p.pts[1].x-p.pts[0].x))/2
        for i in start..<uvs.count {
            let q = positions[i]
            uvs[i] = CGPoint(x:CGFloat((Float(q.x)-p.pts[0].x+offset)/4.6),
                             y:CGFloat((p.y1-Float(q.y))/4))
        }
    }

    func boardingQueue(_ p:PrismItem) {
        let a = p.pts[0], b = p.pts[1], d = p.pts[3]
        let reverse = p.mat == .rinkaiQueue1
        let car = Int((((a.x+b.x)/2-0.6)/20).rounded())
        func corner(_ u:Float,_ v:Float) -> V3 {
            let q = a+(b-a)*(reverse ? 1-u : u)+(d-a)*(reverse ? 1-v : v)
            return V3(q.x,p.y1+World.rinkaiRise(q.x),q.y)
        }
        func strip(_ top:Float,_ bottom:Float,_ row:CGFloat,_ rows:CGFloat) {
            let i = uvs.count
            quad(corner(0,top),corner(0,bottom),corner(1,bottom),corner(1,top))
            let v = row/1280, end = (row+rows)/1280
            uvs[i] = CGPoint(x:0,y:v)
            uvs[i+1] = CGPoint(x:0,y:end)
            uvs[i+2] = CGPoint(x:1,y:end)
            uvs[i+3] = CGPoint(x:1,y:v)
        }
        // Ten numbered strips share a single set of queue lines and arrows.
        let header:Float = 0.12/simd_distance(d,a)
        strip(0,header,CGFloat(car*68+10),48)
        strip(header,1,704,552)
    }

    func platformMarking(_ p:PrismItem) {
        let start = positions.count
        let a = p.pts[0], b = p.pts[1], d = p.pts[3]
        let side:Float = a.y > -545.25 ? 1 : -1
        func vertex(_ q:P2) -> V3 { V3(q.x,p.y1+(p.onRinkaiGrade ? World.rinkaiRise(q.x) : 0),q.y) }
        quad(vertex(a),vertex(d),vertex(p.pts[2]),vertex(b))
        let width = b.x-a.x, depth = d.y-a.y
        for i in start..<positions.count {
            let q = positions[i]
            let u = (Float(q.x)-a.x)/width
            let v = (Float(q.z)-a.y-u*(b.y-a.y))/depth
            if p.mat == .rinkaiPaidFloor {
                uvs[i] = CGPoint(x:CGFloat(u*width/3.6),y:CGFloat(1-v))
            } else if p.mat == .rinkaiSill || p.mat == .rinkaiCabinetBase {
                let blocks = max(1,(width/0.3).rounded())
                uvs[i] = CGPoint(x:CGFloat(u*blocks),y:CGFloat(side>0 ? v : 1-v))
            } else if p.mat == .rinkaiGuides || p.mat == .rinkaiStuds {
                let along = CGFloat(u*(width/0.3).rounded()), across = CGFloat(v*(depth/0.3).rounded())
                uvs[i] = depth>width && p.mat == .rinkaiGuides ? CGPoint(x:across,y:along) : CGPoint(x:along,y:across)
            } else {
                uvs[i] = CGPoint(x:CGFloat(side>0 ? 1-u : u),y:CGFloat(side>0 ? 1-v : v))
            }
        }
    }

    func trainBody(_ body:PrismItem, windows:[PrismItem], builder:(Mat)->MeshBuilder) {
        let a = body.pts[3], b = body.pts[2], depth = a.y-body.pts[0].y
        let slope = (b.y-a.y)/(b.x-a.x)
        func point(_ x:Float,_ y:Float,_ d:Float) -> V3 {
            V3(x,y+World.rinkaiRise(x),a.y+(x-a.x)*slope-d)
        }
        func panel(_ x:Float,_ end:Float,_ y:Float,_ top:Float,_ d:Float,_ material:Mat) {
            builder(material).quad(point(x,y,d),point(end,y,d),point(end,top,d),point(x,top,d))
        }
        let cab = windows.first { $0.mat == .rinkaiCabWindow && $0.pts[0].x>a.x && $0.pts[1].x<b.x }
        let start = a.x + (cab.map { $0.pts[0].x-a.x < 2 } == true ? World.rinkaiCabRadius : 0)
        let finish = b.x - (cab.map { b.x-$0.pts[1].x < 2 } == true ? World.rinkaiCabRadius : 0)
        for x in [start,finish] {
            let l:Float = x==start ? 0 : depth
            quad(point(x,body.y0,depth-l),point(x,body.y0,l),point(x,body.y1,l),point(x,body.y1,depth-l))
        }
        for y in [body.y0,body.y1] {
            let d:Float = y==body.y0 ? depth : 0
            quad(point(start,y,d),point(finish,y,d),point(finish,y,depth-d),point(start,y,depth-d))
        }
        func shell(_ x:Float,_ end:Float,_ y:Float,_ top:Float) {
            panel(x,end,y,top,0,.rinkaiShell)
            panel(x,end,y,top,depth-0.07,.wallPanel)
            panel(end,x,y,top,depth,.rinkaiShell)
        }
        builder(.canopy).quad(point(start,body.y1-0.12,0),point(finish,body.y1-0.12,0),
                              point(finish,body.y1-0.12,depth),point(start,body.y1-0.12,depth))
        var cursor = start
        for w in windows where w.pts[0].x>start && w.pts[1].x<finish {
            let x = w.pts[0].x, end = w.pts[1].x
            shell(cursor,x,body.y0,body.y1)
            shell(x,end,body.y0,w.y0)
            shell(x,end,w.y1,body.y1)
            cursor = end
            let radius:Float = w.mat == .rinkaiCabWindow ? 0.018 : w.mat == .rinkaiDoorWindow ? 0.11 : 0.14
            let bezel = builder(.dark)
            for corner in 0..<4 {
                let cx = corner==0 || corner==3 ? end : x
                let cy = corner<2 ? w.y1 : w.y0
                let ox = cx==x ? cx+radius : cx-radius
                let oy = cy==w.y0 ? cy+radius : cy-radius
                func arc(_ i:Int) -> V3 {
                    let t = Float(corner*6+i)*Float.pi/12
                    return point(ox+radius*cos(t),oy+radius*sin(t),0)
                }
                for i in 0..<6 { tri(point(cx,cy,0),arc(i+1),arc(i)) }
            }
            for edge in [x,end] {
                let other = edge==x ? edge+0.025 : edge-0.025
                bezel.quad(point(edge,w.y0,0),point(other,w.y0,0.085),point(other,w.y1,0.085),point(edge,w.y1,0))
            }
            let l = x+0.027, r = end-0.027, bottom = w.y0+0.027, top = w.y1-0.027
            let d = depth-0.09
            panel(x,l,w.y0,w.y1,d,.dark)
            panel(r,end,w.y0,w.y1,d,.dark)
            panel(l,r,w.y0,bottom,d,.dark)
            panel(l,r,top,w.y1,d,.dark)
            panel(l,r,bottom,top,d,.rinkaiFarGlass)
            if w.mat == .rinkaiWindow, let sash = World.rinkaiSash(bay:(x+end)/2,car:(start+finish)/2) {
                let y = w.y0+sash.rise
                panel(sash.post-0.032,sash.post+0.032,bottom,top,d-0.02,.steel)
                panel(sash.bar-sash.width/2,sash.bar+sash.width/2,y-0.0225,y+0.0225,d-0.02,.steel)
            }
        }
        shell(cursor,finish,body.y0,body.y1)
    }

    func trainHandle(_ a:V3,_ b:V3) {
        tube(a,b,diameter:0.017)
        let left = b+V3(-0.067,-0.113,0), right = b+V3(0.067,-0.113,0)
        for (p,q) in [(b,left),(left,right),(right,b)] {
            let axis = simd_normalize(q-p)
            let side = V3(-axis.y,axis.x,0)*0.01
            let front = V3(0,0,0.01)
            let start = p-axis*0.008, end = q+axis*0.008
            quad(start-side+front,end-side+front,end+side+front,start+side+front)
            quad(start+side+front,end+side+front,end+side-front,start+side-front)
            quad(start-side-front,end-side-front,end-side+front,start-side+front)
        }
    }

    func trainJamb(_ p:PrismItem) {
        let a = p.pts[3], b = p.pts[2]
        let width = b.x-a.x, height = p.y1-p.y0
        let first = positions.count
        func ring(_ inset:Float,_ radius:Float,_ depth:Float)->[V3] {
            var points = [V3]()
            for corner in 0..<4 {
                let cx = corner==0 || corner==3 ? width-inset-radius : inset+radius
                let cy = corner<2 ? height-inset-radius : inset+radius
                for j in 0...10 {
                    let angle = Float(10*corner+j)*Float.pi/20
                    let x = cx+radius*cos(angle)
                    let q = a+(b-a)*(x/width)
                    points.append(V3(q.x,p.y0+cy+radius*sin(angle)+World.rinkaiRise(q.x),q.y-depth))
                }
            }
            return points
        }
        var outer = ring(0,0.022,0.109)
        for (inset,radius,depth) in [(Float(0.004),Float(0.022),Float(0.006)),(0.01,0.024,0),
                                     (0.043,0.142,0),(0.05,0.149,0.005),(0.054,0.153,0.029)] {
            let inner = ring(inset,radius,depth)
            for i in outer.indices {
                let j = (i+1)%outer.count
                quad(outer[i],outer[j],inner[j],inner[i])
            }
            outer = inner
        }
        for i in first..<positions.count {
            let v = positions[i], x = Float(v.x)
            let h = Float(v.y)-World.rinkaiRise(x)-p.y0
            uvs[i] = CGPoint(x:CGFloat((x-a.x)/width),y:CGFloat(1-h/height))
        }
    }

    func trainPane(_ p:PrismItem) {
        let a = p.pts[3], b = p.pts[2]
        let radius:Float = p.mat == .rinkaiCabWindow ? 0.018 : p.mat == .rinkaiDoorPair ? 0.16 : p.mat == .rinkaiDoorWindow ? 0.11 : 0.14
        let r = P2(radius/(b.x-a.x),radius/(p.y1-p.y0))
        let normal = simd_normalize(V3(a.y-b.y,0,b.x-a.x))
        let base = Int32(positions.count)
        func sample(_ uv:P2) {
            let q = a+(b-a)*uv.x
            push(V3(q.x,p.y0+(p.y1-p.y0)*uv.y+World.rinkaiRise(q.x),q.y),normal)
            uvs[uvs.count-1] = CGPoint(x:CGFloat(uv.x),y:CGFloat(1-uv.y))
        }
        sample(P2(0.5,0.5))
        for corner in 0..<4 {
            let center = P2(corner==0 || corner==3 ? 1-r.x : r.x,corner<2 ? 1-r.y : r.y)
            for i in 0...6 {
                let angle = Float(corner*6+i)*Float.pi/12
                sample(center+r*P2(cos(angle),sin(angle)))
            }
        }
        let count = Int32(positions.count)-base-1
        for i in 0..<count { indices += [base,base+1+i,base+1+(i+1)%count] }
    }

    func prism(_ p: [P2], y0: Float, y1: Float, bottom: Bool = true, soffit: MeshBuilder? = nil, rise: ((Float)->Float)? = nil, radialCenter:P2? = nil) {
        func point(_ q:P2,_ y:Float) -> V3 { V3(q.x,y+(rise?(q.x) ?? 0),q.y) }
        let tris = Poly.triangulate(p)
        for t in stride(from: 0, to: tris.count, by: 3) {
            let a = p[tris[t]], b = p[tris[t + 1]], c = p[tris[t + 2]]
            tri(point(a, y1), point(c, y1), point(b, y1))
            if bottom { (soffit ?? self).tri(point(a, y0), point(b, y0), point(c, y0)) }
        }
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            quad(point(a, y0), point(a, y1), point(b, y1), point(b, y0))
            if let center = radialCenter {
                let l = simd_normalize(a-center), r = simd_normalize(b-center)
                let start = normals.count-4
                for j in 0..<4 {
                    let n = j<2 ? l : r
                    normals[start+j] = SCNVector3(n.x,0,n.y)
                }
            }
        }
    }

    // Roll the cushion edges around a smaller box. Sharing the analytic
    // normals across face boundaries keeps the highlights continuous.
    func upholstery(_ p:PrismItem) {
        let a = p.pts[0], b = p.pts[2]
        let center = V3((a.x+b.x)/2,(p.y0+p.y1)/2,(a.y+b.y)/2)
        let half = abs(V3(a.x-b.x,p.y1-p.y0,a.y-b.y))/2
        let r = min(0.068,0.46*min(half.x,half.y,half.z))
        let core = half-V3(repeating:r)
        func coordinate(_ i:Int,_ h:Float) -> Float {
            let k = i<4 ? 3-i : i-4
            return (i<4 ? -1:1)*(h+Float(k)*r/3)
        }
        for axis in 0...2 {
            let u = (axis+1)%3, v = (axis+2)%3
            for sign:Float in [-1,1] {
                let base = Int32(positions.count)
                for j in 0..<8 {
                    for i in 0..<8 {
                        var q = V3.zero
                        q[axis] = sign*half[axis]
                        q[u] = coordinate(i,core[u])*sign
                        q[v] = coordinate(j,core[v])
                        let nearest = simd_clamp(q,-core,core)
                        let n = simd_normalize(q-nearest)
                        push(center+nearest+n*r,n)
                        if i<7 && j<7 {
                            let k = base+Int32(j*8+i)
                            indices += [k,k+1,k+9,k,k+9,k+8]
                        }
                    }
                }
            }
        }
    }

    // Cast shell with a recessed foot, flared sides and a rolled rim.
    func southSeat(_ p:PrismItem) {
        let center = p.pts.reduce(P2.zero,+)/Float(p.pts.count)
        let profile:[(Float,Float)] = [(0,0.59),(0.022,0.67),(0.24,0.976),
                                       (0.271,1),(0.317,1),(0.339,0.986),(0.347,0.956)]
        func ring(_ height:Float,_ radius:Float) -> [V3] {
            p.pts.map { q in
                let pt = center+(q-center)*radius
                return V3(pt.x,p.y0+height,pt.y)
            }
        }
        var lower = ring(profile[0].0,profile[0].1)
        let base = lower
        for (h,r) in profile.dropFirst() {
            let upper = ring(h,r)
            for i in p.pts.indices {
                let j = (i+1)%p.pts.count
                quad(lower[i],upper[i],upper[j],lower[j])
            }
            lower = upper
        }
        for i in p.pts.indices {
            let j = (i+1)%p.pts.count
            tri(V3(center.x,p.y1,center.y),lower[j],lower[i])
            tri(V3(center.x,p.y0,center.y),base[i],base[j])
        }
    }

    // Centre the printed face toward the public aisle. Repeat it on the back.
    func columnWrap(_ p: PrismItem) {
        let c = (p.pts[0]+p.pts[2])/2
        func point(_ i: Int, _ y: Float) -> V3 {
            let angle = Float(i)*Float.pi/24
            return V3(c.x+0.41*cos(angle),y,c.y-0.41*sin(angle))
        }
        for i in 0..<48 {
            let start = uvs.count
            quad(point(i,p.y1),point(i,p.y0),point(i+1,p.y0),point(i+1,p.y1))
            let u = CGFloat(i%24)/24, v = u+1.0/24
            uvs[start] = CGPoint(x:u,y:0)
            uvs[start+1] = CGPoint(x:u,y:1)
            uvs[start+2] = CGPoint(x:v,y:1)
            uvs[start+3] = CGPoint(x:v,y:0)
        }
    }

    // A rolled lip, tapered throat and recessed black disc facing the aisle.
    func ventFace(_ b: Beam, trim: MeshBuilder, throat: MeshBuilder) {
        let out:Float = b.p1.z > b.p0.z ? 1 : -1
        let c = b.p1 - V3(0,0,out*0.035)
        func rim(_ i:Int, _ scale:Float, _ depth:Float) -> V3 {
            let a = Float(i)*Float.pi/12*out
            return b.p1 + V3(cos(a),sin(a),0)*(b.width/2*scale) - V3(0,0,out*depth)
        }
        for i in 0..<24 {
            func band(_ mesh:MeshBuilder,_ r:Float,_ d:Float,_ s:Float,_ t:Float) {
                mesh.quad(rim(i,r,d),rim(i+1,r,d),rim(i+1,s,t),rim(i,s,t))
            }
            band(trim,1,0.045,1,0.007)
            band(trim,1,0.007,0.95,0)
            band(trim,0.95,0,0.88,0)
            band(throat,0.88,0,0.76,0.035)
            tri(c,rim(i,0.76,0.035),rim(i+1,0.76,0.035))
        }
    }

    // A single indexed batch for the spherical space-frame connectors.
    func ball(_ center:V3,radius:Float,rings:Int=6) {
        let base = Int32(positions.count)
        let count = rings*2, stride = Int32(count)
        let step = Float.pi/Float(rings)
        for j in 0...rings {
            let a = Float(j)*step
            for i in 0..<count {
                let b = Float(i)*step
                let n = V3(sin(a)*cos(b),cos(a),sin(a)*sin(b))
                push(center+n*radius,n)
                if j<rings {
                    let p = base+Int32(j*count+i), q = base+Int32(j*count+(i+1)%count)
                    if j>0 { indices += [p,q,p+stride] }
                    if j<rings-1 { indices += [q,q+stride,p+stride] }
                }
            }
        }
    }

    // Round tubular braces at the public entrance. Parallel rings remain
    // perpendicular to the axis even on the steep mast stays.
    // Open directional air outlet. The back plate is recessed inside
    // the throat, so the near edge masks it at shallow viewing angles.
    func westOutlet(_ b:Beam, inside:MeshBuilder, back:MeshBuilder) {
        let axis = simd_normalize(b.p1-b.p0)
        let u = simd_normalize(simd_cross(axis,V3(0,1,0)))
        let v = simd_cross(axis,u)
        let r = b.width/2
        for i in 0..<16 {
            func radial(_ j:Int)->V3 {
                let t = Float(j)*Float.pi/8
                return u*cos(t)+v*sin(t)
            }
            let a = radial(i), c = radial(i+1)
            func band(_ mesh:MeshBuilder,_ p:V3,_ ra:Float,_ q:V3,_ rb:Float) {
                mesh.quad(p+a*ra,p+c*ra,q+c*rb,q+a*rb)
            }
            let seat = b.p0+axis*0.085, rim = b.p1-axis*0.07, inner = b.p1-axis*0.35
            band(self,b.p0,r+0.074,seat,r+0.074)
            band(self,seat,r+0.074,seat,r)
            band(self,seat,r,rim,r)
            band(self,rim,r+0.018,b.p1,r+0.018)
            band(self,b.p1,r+0.018,b.p1,r-0.029)
            band(inside,b.p1,r-0.029,inner,r-0.029)
            back.tri(inner,inner+a*(r-0.029),inner+c*(r-0.029))
        }
    }

    // One circular transfer just inside each handrail return. Keep the
    // face tangent to the glass and the graphic upright at either end.
    func galleryTransfer(_ b:Beam) {
        let base = uvs.count
        let x = simd_normalize(b.p1-b.p0)*b.width/2, y = V3(0,b.height/2,0)
        let c = b.p0
        quad(c-x-y,c+x-y,c+x+y,c-x+y)
        uvs[base] = CGPoint(x:0,y:1)
        uvs[base+1] = CGPoint(x:1,y:1)
        uvs[base+2] = CGPoint(x:1,y:0)
        uvs[base+3] = CGPoint(x:0,y:0)
    }

    // Folded sheet metal with a raised band around the end of each
    // segment. The section runs counterclockwise in the y,z plane.
    func galleryDuct(_ beam:Beam, band:MeshBuilder) {
        let center = beam.p0
        let ry = beam.height/2, rz = beam.width/2
        let ring = [P2(-1,-0.55),P2(-0.52,-1),P2(0.74,-1),P2(1,-0.76),
                    P2(1,0.76),P2(0.74,1),P2(-0.52,1),P2(-1,0.55)]
        func point(_ x:Float,_ i:Int,_ scale:Float) -> V3 {
            let q = ring[i%ring.count]*scale
            return V3(x,center.y+ry*q.x,center.z+rz*q.y)
        }
        let a = center.x, b = beam.p1.x
        for i in ring.indices {
            let p = point(a,i,1), q = point(a,i+1,1)
            let u = point(b,i,1), v = point(b,i+1,1)
            quad(p,q,v,u)
            tri(center,q,p)
            tri(beam.p1,u,v)
            let l = point(a,i,1.055), m = point(a,i+1,1.055)
            let n = point(a+0.085,i+1,1.055), r = point(a+0.085,i,1.055)
            band.quad(l,m,n,r)
            band.quad(p,q,m,l)
            band.quad(r,n,point(a+0.085,i+1,1),point(a+0.085,i,1))
        }
    }

    // Revolve the stepped housing from its suspension rod down to the
    // rolled lip. Recess the circular lens behind the lower edge.
    func galleryPendant(_ b:Beam, lens:MeshBuilder, trim:MeshBuilder) {
        let up = V3(0,1,0)
        let center = b.p1
        trim.tube(b.p0,center+up*0.41,diameter:0.052)
        let profile:[P2] = [P2(0.025,0.43),P2(0.103,0.43),P2(0.103,0.33),
                            P2(0.144,0.29),P2(0.144,0.25),P2(0.129,0.245),
                            P2(0.129,0.19),P2(0.17,0.11),P2(0.17,0.04),
                            P2(0.181,0.035),P2(0.181,0),P2(0.146,0),P2(0.134,0.043)]
        let aperture = center+up*0.043
        for i in 0..<16 {
            func radial(_ k:Int) -> V3 {
                let t = Float(k)*Float.pi/8
                return V3(cos(t),0,sin(t))
            }
            let a = radial(i), c = radial(i+1)
            func point(_ v:V3,_ p:P2) -> V3 { center+v*p.x+up*p.y }
            for (u,v) in zip(profile,profile.dropFirst()) {
                quad(point(a,u),point(c,u),point(c,v),point(a,v))
            }
            lens.tri(aperture,aperture+a*0.134,aperture+c*0.134)
        }
    }

    // Station-facing downlight. The barrel can pivot under its round
    // mounting plate. Revolve the lip back into the silver reflector.
    func towerReflector(_ b:Beam, barrel:MeshBuilder, lens:MeshBuilder) {
        let axis = simd_normalize(b.p1-b.p0)
        let side = V3(1,0,0), across = simd_cross(axis,side)
        let mouth = b.p1, radius = b.width/2
        let focus = mouth-axis*b.height
        for i in 0..<32 {
            func spoke(_ j:Int) -> V3 {
                let a = Float(j)*Float.pi/16
                return side*cos(a)+across*sin(a)
            }
            let a = spoke(i), c = spoke(i+1)
            let u = mouth+a*radius, v = mouth+c*radius
            barrel.quad(b.p0+a*0.135,b.p0+c*0.135,v,u)
            let l = mouth+a*(radius-0.025), r = mouth+c*(radius-0.025)
            quad(u,v,r,l)
            let p = focus+a*0.071, q = focus+c*0.071
            quad(l,r,q,p)
            lens.tri(focus,p,q)
        }
    }

    func tube(_ a:V3,_ b:V3,diameter:Float) {
        let axis = simd_normalize(b-a)
        let reference = abs(axis.y) < 0.95 ? V3(0,1,0) : V3(1,0,0)
        let u = simd_normalize(simd_cross(axis,reference))
        let v = simd_cross(axis,u)
        let base = Int32(positions.count)
        for i in 0..<12 {
            let theta = Float(i)*Float.pi/6
            let n = u*cos(theta)+v*sin(theta)
            let offset = n*(diameter/2)
            push(a+offset,n)
            push(b+offset,n)
            let j = base+Int32(i*2), k = base+Int32((i+1)%12*2)
            indices += [j,k,k+1,j,k+1,j+1]
        }
    }

    // True perpendicular section for the steep East divider diagonals.
    // Recess both broad faces between narrow raised edges.
    func dividerBrace(_ b:Beam) {
        let axis = simd_normalize(b.p1-b.p0)
        let across = V3(-axis.y,axis.x,0)*b.height*0.5
        let depth = V3(0,0,b.width*0.5)
        let profile = [P2(-1,-1),P2(-0.78,-1),P2(-0.78,-0.91),P2(0.78,-0.91),
                       P2(0.78,-1),P2(1,-1),P2(1,1),P2(0.78,1),P2(0.78,0.91),
                       P2(-0.78,0.91),P2(-0.78,1),P2(-1,1)]
        let ends = profile.map { across*$0.x+depth*$0.y }
        for i in ends.indices {
            let a = ends[i], c = ends[(i+1)%ends.count]
            quad(b.p0+a,b.p0+c,b.p1+c,b.p1+a)
        }
    }

    func beam(_ p0: V3, _ p1: V3, width: Float, height: Float) {
        let flat = P2(p1.x - p0.x, p1.z - p0.z)
        let l = simd_length(flat)
        if l <= 0.01 {
            // Plumb members have no plan tangent. Use their cross section
            // in XZ with the two endpoint elevations as the end planes.
            guard abs(p1.y-p0.y)>0.001, width>0, height>0 else { return }
            let c = (p0+p1)*0.5
            prism(Poly.rect(c.x-width/2,c.x+width/2,c.z-height/2,c.z+height/2),
                  y0:min(p0.y,p1.y),y1:max(p0.y,p1.y))
            return
        }
        let d = flat / l
        let n = V3(-d.y, 0, d.x) * (width / 2)
        let up = V3(0, height, 0)
        let a = p0 + n, b = p1 + n, c = p1 - n, e = p0 - n
        quad(a + up, b + up, c + up, e + up)
        quad(a, e, c, b)
        quad(a, b, b + up, a + up)
        quad(e, e + up, c + up, c)
        quad(a, a + up, e + up, e)
        quad(b, c, c + up, b + up)
    }

    // A slender multi-stem tree, batched with the other plaza trees.
    // A trimmed evergreen has an irregular cylindrical skirt and a rounded
    // crown. Short leafy shoots break up the silhouette and hide the core.
    static func terminalEvergreen(_ p:V3, builder:(Mat)->MeshBuilder) {
        let core = builder(.clippedHedge)
        let leaves = [builder(.palmShade),builder(.plazaLeaf),builder(.palmShade)]
        let up = V3(0,1,0)
        func surface(_ angle:Float,_ t:Float) -> V3 {
            let round = max(0,(t-0.66)/0.34)
            let cap = sqrt(max(0,1-round*round))
            let bulge = 0.075*sin(7*angle+12*t)+0.045*cos(13*angle-16*t)
            let r = (1.81+bulge+0.14*sin(t*3.1))*cap
            return p+V3(cos(angle)*r,t*(7.32+0.15*sin(p.x+p.z)),sin(angle)*r)
        }
        let tau = Float.pi*2
        for i in 0..<36 {
            let a = Float(i)*tau/36, b = Float(i+1)*tau/36
            for j in 0..<18 {
                let t = Float(j)/18, u = Float(j+1)/18
                core.quad(surface(a,t),surface(a,u),surface(b,u),surface(b,t))
            }
        }
        // Deterministic shoots at different depths, with paired leaflets.
        for j in 0..<1700 {
            let phase = Float(j)*2.39996+p.z+0.084*sin(Float(j)*0.86+p.x)
            let t = (Float(j)+0.5+0.41*sin(phase*5.39))/1700
            let radial = V3(cos(phase),0,sin(phase))
            let across = V3(-radial.z,0,radial.x)
            let root = surface(phase,t)
            let lift = max(0,(t-0.7)/0.3)
            let normal = simd_normalize(radial*(1-lift)+up*lift)
            let tip = root+normal*(0.16+0.095*sin(phase*11.2))
            for k in 0..<5 {
                let a = Float(k)*1.257+phase*8.7
                let axis = simd_cross(normal,across)
                let span = across*cos(a)+axis*sin(a)
                let fold = simd_cross(normal,span)*0.055
                let end = tip+span*0.137+normal*0.06
                let mid = (tip+end)*0.5+up*0.027
                let leaf = leaves[(j+k)%3]
                leaf.tri(tip,mid+fold,end)
                leaf.tri(tip,end,mid-fold)
            }
        }
    }

    static func fanPalm(at crown:V3, builder:(Mat)->MeshBuilder) {
        let stem = builder(.palmBark)
        let leaves = [builder(.palmShade),builder(.plazaLeaf),builder(.palmSun)]
        let up = V3(0,1,0)
        // Use a stable variation per planting. The exposed fans bend together
        // along the street, with the oldest blades hanging below the crown.
        var seed = UInt64(abs(crown.z)*1000)+11
        func vary() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40)/8388608-1
        }
        let wind = V3(-0.12,0,-0.37)*(1+0.31*vary())
        // Trimmed petiole bases form rough spirals, with a heavier skirt
        // immediately below the live fans.
        for i in 0..<285 {
            let a = Float(i)*2.39996+crown.z+0.07*vary()
            let axis = V3(cos(a),0,sin(a)), side = V3(-sin(a),0,cos(a))
            let drop = Float(i)*0.041+0.018*vary()
            if crown.y-drop < 0.42 { break }
            let skirt = max(0,1-drop*0.53)
            let base = crown-up*drop+axis*0.208
            let width = side*(0.13+0.024*vary())
            let peak = base+axis*(0.056+0.026*vary()+skirt*0.23)
            let top = peak+up*(0.081+0.034*vary()+0.19*skirt)
            let toe = base-up*0.14
            stem.tri(toe,base-width,top)
            stem.tri(toe,top,base+width)
            stem.tri(top,base-width,base+width)
        }
        for i in 0..<44 {
            let age = Float(i)/43
            let a = Float(i)*2.4+crown.z+0.26*vary()
            let axis = V3(cos(a),0,sin(a)), side = V3(-sin(a),0,cos(a))
            let tilt = 1.42-2.18*age+0.22*vary()
            let out = axis*cos(tilt)+up*sin(tilt)
            let normal = up*cos(tilt)-axis*sin(tilt)
            let roll = 0.69*vary()
            let across = side*cos(roll)+normal*sin(roll)
            let fold = normal*cos(roll)-side*sin(roll)
            let base = crown+axis*0.11-up*(age*0.64)
            let elbow = base+out*0.47+up*0.1
            let root = base+out*(0.98+0.31*vary())+wind*0.24
            let rib = i>37 ? stem : leaves[1]
            rib.beam(base,elbow,width:0.062,height:0.054)
            rib.beam(elbow,root,width:0.043,height:0.038)
            let spread = 0.94+0.23*vary()
            let reach = 1.26+0.21*vary()
            let sag = 0.18+0.69*age+0.12*vary()
            let color = i>39 ? 0 : (vary()>0.64 ? 2 : 1)
            // A connected, pleated inner blade splits into narrow ribbons.
            // Adjacent ribs share both edges until the split.
            func blade(_ t:Float,_ d:Float) -> V3 {
                let ray = out*cos(t*spread)+across*sin(t*spread)
                let arc = ray*(reach*d*(1-0.16*t*t))
                return root+arc+wind*(d*d)-up*(sag*d*d*d)
            }
            for j in -12...12 {
                let t = Float(j)/12.5
                let l = blade(t-0.04,0.51), r = blade(t+0.04,0.51)
                let ridge = blade(t,0.51)+fold*0.026
                let bend = blade(t,0.78)+fold*(0.021+0.032*vary())
                let edge = (r-l)*0.51
                let tip = blade(t,1+0.12*vary())+across*(0.061*vary())
                let m = i>=41 && vary()>0 ? stem : leaves[vary() < -0.67 ? 0 : color]
                m.tri(root,l,ridge)
                m.tri(root,ridge,r)
                m.quad(l,bend-edge,bend,ridge)
                m.quad(ridge,bend,bend+edge,r)
                m.tri(bend-edge,tip,bend+edge)
            }
        }
    }

    static func hedge(_ a:P2,_ b:P2,_ h:Float,builder:(Mat)->MeshBuilder) {
        let axis = simd_normalize(b-a)
        let n = P2(-axis.y,axis.x)
        let foliage = [builder(.palmShade),builder(.plazaLeaf),builder(.palmSun)]
        for i in 0..<Int(simd_distance(a,b)*44) {
            let t = Float(i)*2.4+a.x
            let side:Float = i.isMultiple(of:2) ? -1 : 1
            let top = i%3==0
            let p = a+axis*(Float(i)/44)+n*(top ? 0.72*sin(t) : 0.734*side)
            let center = V3(p.x,top ? h+0.015 : h*(0.59+0.39*sin(t)),p.y)
            let v = V3(cos(t),0.44,sin(t))*0.14
            let w = V3(-sin(t),0.67,cos(t))*0.073
            foliage[(i/4)%3].quad(center-v,center+w,center+v,center-w)
        }
    }

    // Folded blades, varied in height and direction along each planting box.
    // Flowering clumps among the shorter foliage along Yagura Bridge.
    static func bridgeFlowers(at center:V3,builder:(Mat)->MeshBuilder) {
        let leaf = builder(.grass), stem = builder(.plazaLeaf), petals = builder(.safetyYellow)
        for i in 0..<16 {
            let phase = Float(i)*2.4+center.z
            let root = center+V3(0.11*sin(phase),0,Float(i)*0.072-0.54)
            let height = 0.27+0.085*sin(phase*3.1)
            for j in 0..<4 {
                let a = phase+Float(j)*1.57
                let across = V3(-sin(a),0,cos(a))*0.014
                let bend = V3(cos(a),0,sin(a))
                let mid = root+bend*0.038+V3(0,height*0.56,0)
                let tip = root+bend*0.12+V3(0,height*0.94,0)
                leaf.tri(root,mid-across,mid+across)
                leaf.tri(mid+across,mid-across,tip)
            }
            let head = root+V3(0.06*cos(phase),height+0.065,0.04*sin(phase))
            let right = V3(0.004,0,0.003)
            stem.quad(root-right,root+right,head+right,head-right)
            if i%3==0 || i==7 || i==8 {
                for j in 0..<6 {
                    let a = phase+Float(j)*Float.pi/3
                    let side = V3(-sin(a),0,cos(a))*0.013
                    let mid = head+V3(cos(a),0.5,sin(a))*0.022
                    let tip = head+V3(cos(a),0.32,sin(a))*0.037
                    petals.quad(head,mid+side,tip,mid-side)
                    petals.quad(head,mid-side,tip,mid+side)
                }
            }
        }
    }

    static func bridgePlants(at center:V3,builder:(Mat)->MeshBuilder) {
        let dark = builder(.grass), pale = builder(.plazaLeaf)
        for i in 0..<88 {
            let theta = Float(i)*2.4+center.z
            let root = center+V3(0.127*sin(theta),0,Float(i)*0.013-0.565)
            for j in 0..<7 {
                let a = theta+Float(j)*0.898
                let outward = V3(cos(a),0,sin(a))
                let edge = V3(-sin(a),0,cos(a))*0.011
                let h = 0.106+0.056*sin(a*7.34)
                let mid = root+outward*0.038+V3(0,h*0.72,0)
                let tip = root+outward*0.105+V3(0,h,0)
                let leaf = j.isMultiple(of:3) ? pale : dark
                leaf.tri(root,mid+edge,mid-edge)
                leaf.tri(mid-edge,mid+edge,tip)
            }
        }
    }

    // Broad crown carried close to the ground on several short stems.
    static func evergreen(at p:V3,spread:Float,height:Float,index:Int,builder:(Mat)->MeshBuilder) {
        let bark = builder(.wood), core = builder(.clippedHedge)
        let leaves = [builder(.palmShade),builder(.palmShade),builder(.plazaLeaf),builder(.palmShade),builder(.clippedHedge)]
        let turn = Float(index)*2.4, tall = height>2.4
        let foot:Float = tall ? height*0.13 : 0.05
        let lobes = tall ? 6 : 4
        for i in 0..<lobes {
            let a = turn+Float(i)*2.4, top = i==0
            let away = top ? 0 : spread*(0.46+0.1*sin(a*3))
            let r = spread*(top ? 0.62 : 0.52+0.07*sin(a*5))
            let half = (height-foot)*(top ? 0.34 : 0.29)
            let y = top ? height-half : foot+half+(height-foot)*0.36*Float(i%3)/2*0.9
            let c = p+V3(away*cos(a),y,away*sin(a))
            if tall {
                bark.limb(p+V3(0.07*cos(a),-0.05,0.07*sin(a)),c,0.05,0.024,sides:5)
            }
            func shell(_ u:Float,_ t:Float) -> V3 {
                c+V3(cos(u)*cos(t)*r*0.84,sin(u)*half*0.84,cos(u)*sin(t)*r*0.84)
            }
            for j in 0..<4 {
                let u0 = (Float(j)/4-0.5)*Float.pi, u1 = (Float(j+1)/4-0.5)*Float.pi
                for k in 0..<7 {
                    let t0 = Float(k)*2*Float.pi/7, t1 = Float(k+1)*2*Float.pi/7
                    core.quad(shell(u0,t0),shell(u1,t0),shell(u1,t1),shell(u0,t1))
                }
            }
            let count = tall ? 142 : 84
            for k in 0..<count {
                let h = 1-Float(k)*1.8/Float(count), t = Float(k)*2.4+a, w = sqrt(max(0,1-h*h))
                let out = V3(w*cos(t),h,w*sin(t)), s = Float(k)*1.7+a
                let q = c+V3(out.x*r,out.y*half,out.z*r)*(0.9+0.13*sin(s*2.3))
                let n = simd_normalize(out+V3(sin(s*3.1),0.4*sin(s*5.3),cos(s*4.7))*0.55)
                let u = simd_normalize(simd_cross(n,V3(sin(s),0.31,cos(s)))), v = simd_cross(n,u)
                let size = (tall ? 0.148 : 0.125)*(1+0.25*sin(s*1.9))
                leaves[k%5].leaf(q-u*size,q-v*size*0.55,q+u*size,q+v*size*0.55,normal:simd_normalize(out+n*0.4))
            }
        }
    }

    static func plazaTree(at p: V3, index: Int, builder: (Mat) -> MeshBuilder) {
        let bark = builder(.wood), foliage = builder(.plazaLeaf)
        let height = 3.45 + 0.55*sin(Float(index)*3.8)
        let width = 0.87+0.14*cos(Float(index)*4.41)
        let up = V3(0,1,0)
        // Successive rings keep a continuous taper through each fork.
        func branch(_ a:V3,_ b:V3,_ r0:Float,_ r1:Float) {
            let axis = simd_normalize(b-a)
            let u = simd_normalize(simd_cross(axis,abs(axis.y)<0.95 ? up : V3(1,0,0)))
            let v = simd_cross(axis,u)
            var last = u
            for k in 1...6 {
                let t = Float(k)*Float.pi/3
                let next = u*cos(t)+v*sin(t)
                bark.quad(a+last*r0,a+next*r0,b+next*r1,b+last*r1)
                last = next
            }
        }
        for i in 0..<4 {
            let angle = Float(i)*1.57 + Float(index)
            let axis = V3(cos(angle),0,sin(angle))
            let tip = p + axis*(0.56*width) + up*(height+0.55*cos(angle))
            let bend = p+axis*0.17+up*(height*0.32)
            branch(p+axis*0.08,bend,0.047,0.032)
            branch(bend,tip,0.032,0.009)
            for j in 0..<9 {
                let a = angle+Float(j)*2.4
                let out = V3(cos(a),0,sin(a))
                let root = bend+(tip-bend)*(Float(j)*0.121)
                let end = root+out*((0.79-Float(j)*0.045)*width)+up*(0.51+0.2*sin(a))
                branch(root,end,0.019,0.007)
                for k in 0..<6 {
                    let t = Float(k)*2.4+a
                    let base = root+(end-root)*(0.63+0.072*Float(k))
                    let twig = V3(0.42*cos(t),0.18+0.22*sin(t*3.7),0.42*sin(t))
                    branch(base,base+twig,0.008,0.002)
                    for leaf in 0..<9 {
                        let phase = t+Float(leaf)*2.4
                        let q = base+twig*(0.25+0.093*Float(leaf))
                        let edge = V3(-sin(phase),0.23,cos(phase))*0.047
                        let spine = V3(cos(phase),0.65*sin(phase*2.7),sin(phase))*0.172
                        foliage.quad(q,q+spine*0.46+edge,q+spine,q+spine*0.46-edge)
                    }
                }
            }
        }
    }

    // Preserve round perforations on both axial and diagonal panels.
    func plazaPanel(_ a:V3,_ b:V3,_ c:V3,_ d:V3) {
        let start = uvs.count
        quad(a,b,c,d)
        let axis = simd_normalize(b-a)
        for (i,p) in [a,b,c,d].enumerated() {
            let x = simd_dot(p-a,axis)
            let y = simd_length(p-a-axis*x)
            uvs[start+i] = CGPoint(x:CGFloat(x),y:CGFloat(y))
        }
    }

    func frustum(cx: Float, cz: Float, y0: Float, half0: Float, y1: Float, half1: Float, outerOnly: Bool) {
        let b = half0, t = half1
        // Anchor the triangular sheet joints to the tower, including its site offset.
        let start = uvs.count
        defer {
            let origin = V3(cx - (cx > 0 ? 23.5 : -23.5),0,cz - (cz > 0 ? 23.5 : -23.5))
            for i in start..<uvs.count {
                let n = normals[i]
                uvs[i].x -= CGFloat(abs(n.x) >= abs(n.z) ? origin.z : origin.x)
            }
        }
        if outerOnly {
            // Continue the folded cheeks into the central recess on each elevation.
            // The east skin stops at the long escalator enclosure on the sixth floor.
            let back: Float = 27.8
            let sx: Float = cx > 0 ? 1 : -1, sz: Float = cz > 0 ? 1 : -1
            func point(_ u: Float, _ v: Float, _ y: Float) -> V3 { V3(cx + sx * u, y, cz + sz * v) }
            // Each corner supplies one half of two pointed window heads.
            // Use the registered centre, including the offset of the X axis.
            let axisX = cx-sx*23.5, axisZ = cz-sz*23.5
            // The top course bridges the tips of the two returns. Leave
            // the pointed opening one shallow course below the outer lip.
            let lip = V3(axisX,52.6,axisZ+sz*47)
            let lipX = V3(axisX+sx*47,52.6,axisZ)
            tri(lip,V3(axisX,50.63,axisZ+sz*45.8),V3(axisX+sx*15.8,27.3,axisZ+sz*31.26))
            tri(lipX,V3(axisX+sx*45.8,50.63,axisZ),V3(axisX+sx*31.26,27.3,axisZ+sz*15.8))
            // The 6F window is recessed much farther than the 7F gallery.
            // Step the return inside the floor slab so the outer sheets
            // cannot slice through the occupied gallery at walking height.
            let split:Float = 42.72
            let middle = b + (t-b)*(split-y0)/(y1-y0)
            func cheeks(_ low:Float,_ high:Float,_ bottom:Float,_ top:Float,_ depth:Float) {
                let inner = depth-23.5
                quad(point(-bottom,bottom,low),point(-top,top,high),
                     point(-top,inner,high),point(-bottom,inner,low))
                quad(point(bottom,-bottom,low),point(top,-top,high),
                     point(inner,-top,high),point(inner,-bottom,low))
            }
            cheeks(y0,split,b,middle,back)
            // Run the upper returns straight back from the mouth to the
            // window, where they meet on a level ridge.
            for across in [false,true] {
                func bay(_ u:Float,_ h:Float,_ r:Float) -> V3 {
                    V3(axisX+sx*(across ? r : u),h,axisZ+sz*(across ? u : r))
                }
                let mouth = 23.5-middle
                quad(bay(0,50.63,45.8),bay(0,50.63,31.3),
                     bay(mouth,split,31.3),bay(mouth,split,23.5+middle))
            }
        }
        if outerOnly && cx > 0 && cz < 0 {
            let lintel: Float = 39.1
            let h = b + (t - b) * (lintel - y0) / (y1 - y0)
            for side: Float in [-1, 1] {
                let z: Float = -20.9 + side * 1.91
                quad(V3(cx + b, y0, z), V3(cx + h, lintel, z),
                     V3(cx + h, lintel, cz + side * h), V3(cx + b, y0, cz + side * b))
            }
            quad(V3(cx + h, lintel, cz - h), V3(cx + t, y1, cz - t), V3(cx + t, y1, cz + t), V3(cx + h, lintel, cz + h))
        } else if !outerOnly || cx > 0 {
            quad(V3(cx + b, y0, cz - b), V3(cx + t, y1, cz - t), V3(cx + t, y1, cz + t), V3(cx + b, y0, cz + b))
        }
        if !outerOnly || cx < 0 {
            quad(V3(cx - b, y0, cz - b), V3(cx - b, y0, cz + b), V3(cx - t, y1, cz + t), V3(cx - t, y1, cz - t))
        }
        if !outerOnly || cz > 0 {
            quad(V3(cx - b, y0, cz + b), V3(cx + b, y0, cz + b), V3(cx + t, y1, cz + t), V3(cx - t, y1, cz + t))
        }
        if !outerOnly || cz < 0 {
            quad(V3(cx - b, y0, cz - b), V3(cx - t, y1, cz - t), V3(cx + t, y1, cz - t), V3(cx + b, y0, cz - b))
        }
        guard !outerOnly else { return }
        quad(V3(cx - t, y1, cz - t), V3(cx - t, y1, cz + t), V3(cx + t, y1, cz + t), V3(cx + t, y1, cz - t))
        quad(V3(cx - b, y0, cz - b), V3(cx + b, y0, cz - b), V3(cx + b, y0, cz + b), V3(cx - b, y0, cz + b))
    }

    // In plan, the four edge midpoints form a diamond. A second square is
    // inscribed in it. The same fold repeats above the raised central drum.
    static func parkedCar(_ car:ParkedVehicle,builder:(Mat)->MeshBuilder) {
        let seed = car.seed
        // Tyres have 340 mm radius and their hubs sit at local y = 0.44.
        let base = car.floor-0.1
        let body = builder([Mat.whiteAuto,.steel,.whiteAuto,.eastSteel,.whiteAuto,.red,.dark,.whiteAuto,.dark,.whiteAuto,.steel][seed%11])
        let glass = builder(.darkGlass), rubber = builder(.dark)
        let high = seed%4 == 0
        let top:Float = high ? 1.88 : 1.55
        func at(_ x:Float,_ z:Float,_ y:Float) -> V3 {
            let p = car.point(x,z)
            return V3(p.x,base+y,p.y)
        }
        func ring(_ x0:Float,_ x1:Float,_ w:Float,_ y:Float) -> [V3] {
            [at(x0+0.16,-w,y),at(x1-0.16,-w,y),at(x1,-w+0.16,y),at(x1,w-0.16,y),
             at(x1-0.16,w,y),at(x0+0.16,w,y),at(x0,w-0.16,y),at(x0,-w+0.16,y)]
        }
        func join(_ a:[V3],_ b:[V3],_ m:MeshBuilder) {
            for i in a.indices {
                let j = (i+1)%a.count
                m.quad(a[i],b[i],b[j],a[j])
            }
        }
        let sill = ring(-2.18,2.18,0.84,0.33)
        let waist = ring(-2.23,2.23,0.89,0.78)
        let belt = ring(-2.13,2.07,0.85,1)
        let lower = ring(high ? -2.1 : -1.9,1.42,0.84,1.01)
        let upper = ring(high ? -1.98 : -1.38,0.79,0.69,top-0.08)
        let roof = ring(high ? -1.92 : -1.32,0.73,0.65,top)
        join(sill,waist,body)
        join(waist,belt,body)
        join(belt,lower,body)
        join(lower,upper,glass)
        join(upper,roof,body)
        for i in 1..<7 { body.tri(roof[0],roof[i+1],roof[i]) }
        // Split the fascia from the body so the grille, reflectors and
        // number plates remain visible on the chamfered end panels.
        func trim(_ mat:Mat,_ l:Float,_ r:Float,_ a:Float,_ b:Float,_ y:Float,_ h:Float) {
            let footprint = car.footprint(min(l,r),min(a,b),abs(l-r),abs(a-b))
            builder(mat).prism(footprint,y0:base+y,y1:base+y+h)
        }
        for x:Float in [-1,1] {
            trim(.dark,2.155*x,2.235*x,-0.685,0.685,0.39,0.115)
            trim(.steel,2.16*x,2.254*x,-0.685,0.685,0.505,0.04)
            trim(.hallBase,2.206*x,2.264*x,-0.166,0.166,0.51,0.165)
            trim(.dark,2.264*x,2.269*x,-0.12,0.12,0.552,0.036)
        }
        trim(.dark,2.123,2.24,-0.37,0.37,0.688,0.214)
        for y:Float in [0.72,0.79,0.86] { trim(.rail,2.235,2.25,-0.35,0.35,y,0.014) }
        trim(.rail,-2.24,-2.19,-0.66,0.66,0.754,0.04)
        for side:Float in [-1,1] {
            trim(.red,-2.248,-2.16,0.395*side,0.714*side,0.69,0.2)
            trim(.rail,-2.253,-2.244,0.47*side,0.65*side,0.735,0.042)
            trim(.hallBase,2.117,2.244,0.39*side,0.715*side,0.739,0.14)
            trim(.safetyYellow,2.18,2.249,0.67*side,0.713*side,0.738,0.117)
            trim(.dark,-1.02,1.02,0.833*side,0.877*side,0.335,0.065)
            trim(.dark,0.79,1.01,0.77*side,1.026*side,1.053,0.115)
            for x:Float in [-1.29,-0.12] { trim(.rail,x,x+0.18,0.86*side,0.893*side,0.867,0.032) }
        }
        for t:Float in [-1.18,0,1.18] {
            builder(.columnShade).contactShade(at:car.point(t,0),radius:P2(1.49,1.32),y:car.floor+0.018)
        }
        for s:Float in [-1,1] {
            func side(_ m:MeshBuilder,_ a:V3,_ b:V3,_ c:V3,_ d:V3) {
                if s>0 { m.quad(a,b,c,d) } else { m.quad(d,c,b,a) }
            }
            side(rubber,at(-0.36,s*0.852,1),at(-0.23,s*0.852,1),at(-0.23,s*0.704,top-0.08),at(-0.36,s*0.704,top-0.08))
            for x:Float in [-1.42,1.42] {
                func spoke(_ i:Int,_ radius:Float,_ width:Float) -> V3 {
                    let a = Float(i)*Float.pi/8
                    return at(x+cos(a)*radius,width*s,0.44+sin(a)*radius)
                }
                for i in 0..<16 {
                    let a = spoke(i,0.34,0.918), b = spoke(i+1,0.34,0.918)
                    side(rubber,a,spoke(i,0.34,0.69),spoke(i+1,0.34,0.69),b)
                    let c = spoke(i,0.22,0.922), d = spoke(i+1,0.22,0.922)
                    side(rubber,a,b,d,c)
                    let center = at(x,s*0.932,0.44)
                    if s>0 { builder(.rail).tri(center,c,d) } else { builder(.rail).tri(center,d,c) }
                }
            }
        }
    }

    static func annexRoof(_ roof: AnnexRoof, builder: (Mat)->MeshBuilder) {
        let section = roof.section
        let deck = builder(.deckCeiling), skin = builder(.roof), wall = builder(.khaki)
        func point(_ p:P2) -> V3 { V3(p.x,section.deck(p.x),p.y) }
        let rise = V3(0,0.92,0)
        for face in roof.faces {
            let indices = Poly.triangulate(face)
            for i in stride(from:0,to:indices.count,by:3) {
                let a = point(face[indices[i]]), b = point(face[indices[i+1]]), c = point(face[indices[i+2]])
                deck.tri(a,b,c)
                skin.tri(a+rise,c+rise,b+rise)
            }
            for i in face.indices {
                let p = face[i], q = face[(i+1)%face.count]
                if section == .seven && p.x == 633 && q.x == 633 { continue }
                let a = point(p), b = point(q)
                skin.quad(a,a+rise,b+rise,b)
                let u = V3(p.x,section.wallTop-0.01,p.y), v = V3(q.x,section.wallTop-0.01,q.y)
                wall.quad(u,a,b,v)
                wall.quad(v,b,a,u)
            }
        }
    }

    static func eastBank(_ bank:EastBank, builder:(Mat)->MeshBuilder) {
        let face = builder(.eastBand), steel = builder(.eastSteel)
        let n = bank.normal
        let u = V3(bank.facing,0,0)
        let v = simd_cross(n,u)
        let left = bank.facing>0 ? bank.a : bank.b
        let right = bank.facing>0 ? bank.b : bank.a
        let a = bank.point(left,8), b = bank.point(right,8)
        let c = bank.point(right,11.77), d = bank.point(left,11.77)
        face.quad(a,b,c,d)
        let l = V3(a.x,d.y,a.z), r = V3(b.x,c.y,b.z)
        face.tri(a,d,l)
        face.tri(b,r,c)
        // A duct below each lower nozzle follows the same sloping plane.
        for i in 0..<12 {
            for upper in [true,false] {
                let p = bank.outlet(i,upper:upper)
                let radius:Float = upper ? 0.32 : 0.355
                if !upper {
                    let foot = bank.point(p.x,8)+n*0.025
                    let edge = p+n*0.025
                    steel.quad(foot-u*radius,foot+u*radius,edge+u*radius,edge-u*radius)
                }
                func ring(_ j:Int,_ r:Float,_ depth:Float) -> V3 {
                    let t = Float(j)*Float.pi/8
                    return p+(u*cos(t)+v*sin(t))*(radius*r)+n*depth
                }
                let lip:Float = upper ? 0.16 : 0.26
                for j in 0..<16 {
                    let e = ring(j,1,lip), f = ring(j+1,1,lip)
                    let g = ring(j,0.77,lip), h = ring(j+1,0.77,lip)
                    steel.quad(ring(j,1.09,0),ring(j+1,1.09,0),f,e)
                    builder(.steel).quad(e,f,h,g)
                    builder(.dark).tri(p+n*0.04,g,h)
                }
            }
        }
    }

    // Open service grating. Long flat bars bear on the transverse
    // supports and narrow tie bars sit flush with the walking surface.
    func atriumGrating(_ span:Beam) {
        let along = simd_normalize(span.p1-span.p0)
        let across = V3(-along.z,0,along.x)
        let half = span.width/2
        for i in -8...8 {
            let side = abs(i)==8
            let offset = across*(Float(i)*(half-0.009)/8)
            beam(span.p0+offset,span.p1+offset,width:side ? 0.018 : 0.007,height:span.height)
        }
        for i in 0..<32 {
            let p = span.p0+(span.p1-span.p0)*((Float(i)+0.5)/32)+V3(0,span.height-0.007,0)
            let edge = across*(half-0.012)
            beam(p-edge,p+edge,width:0.009,height:0.008)
        }
    }

    func lampHalo(_ center:P2, y:Float, radius:Float = 0.96) {
        let base = uvs.count
        func at(_ u:Float,_ v:Float) -> V3 { V3(center.x+u,y,center.y+v) }
        quad(at(-radius,-radius),at(radius,-radius),at(radius,radius),at(-radius,radius))
        uvs[base] = .zero
        uvs[base+1] = CGPoint(x:1,y:0)
        uvs[base+2] = CGPoint(x:1,y:1)
        uvs[base+3] = CGPoint(x:0,y:1)
    }

    func eastRoof(_ roof: EastRoof, lining: Bool, daylight:MeshBuilder) {
        let cx = (roof.x0 + roof.x1) / 2, cz = (roof.z0 + roof.z1) / 2
        // Metre coordinates relative to this hall, including the
        // vertical reveals. Repeat the daylight falloff on all six roofs.
        let first = positions.count
        defer {
            for index in first..<positions.count {
                let p = positions[index]
                uvs[index] = CGPoint(x:CGFloat(p.x)-CGFloat(cx),y:CGFloat(p.z)-CGFloat(cz))
            }
        }
        let half = (roof.x1 - roof.x0) / 2
        let drop: Float = lining ? 0.26 : 0
        func vertex(_ offset: P2, _ height: Float) -> V3 {
            V3(cx + offset.x, height - drop, cz + offset.y)
        }
        let directions = [P2(1, 0), P2(0, -1), P2(-1, 0), P2(0, 1)]
        for i in directions.indices {
            let a = directions[i], b = directions[(i + 1) % 4]
            let corner = (a + b) * half
            let left = (a - b) * half
            let outer = vertex(corner,EastRoof.eave)
            let lowEdge = vertex(a*half,EastRoof.eave)
            let lowEnd = vertex(b*half,EastRoof.eave)
            let lowMid = vertex(corner/2,EastRoof.eave+EastRoof.rise)
            let step = V3(0,EastRoof.lift,0)
            let edge = lowEdge+step, inner = lowMid+step
            tri(lowEdge,outer,lowMid)
            tri(outer,lowEnd,lowMid)
            // Linear ramps keep the inside face behind the fascia.
            // The sheet edges stay welded at both ends of each return.
            func fascia(_ p:V3,_ q:V3,_ t:V3,_ u:V3) {
                guard lining else { quad(p,q,t,u); return }
                let inset = V3(a.x+b.x,0,a.y+b.y)*0.10
                let y = V3(0,0.14,0)
                let l = p-inset+y, r = q-inset+y
                let topL = u-inset-y, topR = t-inset-y
                quad(p,q,r,l)
                quad(l,r,topR,topL)
                quad(topL,topR,t,u)
                if abs(p.x-cx)<0.001 || abs(p.z-cz)<0.001 { quad(p,l,topL,u) }
                if abs(q.x-cx)<0.001 || abs(q.z-cz)<0.001 { quad(q,t,topR,r) }
            }
            fascia(lowEdge,lowMid,inner,edge)
            fascia(lowMid,lowEnd,lowEnd+step,inner)
            tri(edge,inner,vertex(left/2,EastRoof.eave+EastRoof.rise+EastRoof.lift))
            // The lantern has a continuous daylight band. Share the
            // reveal heights between the roof skin and its inner lining.
            func jamb(_ t:Float,_ y:Float) -> V3 {
                let inset:Float = lining ? 0.14 : 0
                return vertex(a*(half/2-inset)+b*t,y+(lining ? drop : 0))
            }
            func band(_ lo:Float,_ hi:Float,_ start:Float,_ end:Float,_ target:MeshBuilder) {
                let q = jamb(start,lo), r = jamb(end,lo), s = jamb(end,hi), t = jamb(start,hi)
                if lining { target.quad(t,s,r,q) } else { target.quad(q,r,s,t) }
            }
            let h = half/2
            band(EastRoof.eave+EastRoof.rise+EastRoof.lift-drop,29.02,-h,h,self)
            band(30.68,EastRoof.shoulder-drop,-h,h,self)
            for k in 0..<20 {
                let start = -h+Float(k)*2.25
                band(29.02,30.68,start,start+0.095,self)
                if lining {
                    band(29.02,30.68,start+0.095,start+2.25,daylight)
                } else {
                    // Recess the outer pane within the 140 mm reveal.
                    // Store metres along the face and above the sill.
                    let l = start+0.095, r = start+2.25
                    let shift = V3(a.x,0,a.y)*0.066
                    let q = jamb(l,29.02), e = jamb(r,29.02)
                    let t = jamb(l,30.68), u = jamb(r,30.68)
                    quad(q,e,e-shift,q-shift)
                    quad(t,t-shift,u-shift,u)
                    quad(q,q-shift,t-shift,t)
                    quad(e,u,u-shift,e-shift)
                    let firstPane = daylight.uvs.count
                    daylight.quad(q-shift,e-shift,u-shift,t-shift)
                    daylight.uvs[firstPane] = CGPoint(x:CGFloat(l),y:0)
                    daylight.uvs[firstPane+1] = CGPoint(x:CGFloat(r),y:0)
                    daylight.uvs[firstPane+2] = CGPoint(x:CGFloat(r),y:1.66)
                    daylight.uvs[firstPane+3] = CGPoint(x:CGFloat(l),y:1.66)
                }
            }
            if lining {
                // The inner wall sits 140 mm behind the outer cladding.
                // Return to the sloping sheets, then project a folded lip
                // inward on either side of the continuous window strip.
                func fold(_ y:Float,_ offset:Float,_ from:Float,_ to:Float) {
                    func at(_ x:Float,_ z:Float) -> V3 {
                        vertex(a*x+b*z,y+drop)
                    }
                    quad(at(from,-h),at(from,h),at(to,h),at(to,-h))
                    if offset != 0 {
                        quad(at(to,-h),at(to,h),at(to,h)+V3(0,offset,0),at(to,-h)+V3(0,offset,0))
                    }
                }
                fold(EastRoof.eave+EastRoof.rise+EastRoof.lift-drop,0,h,h-0.14)
                fold(EastRoof.shoulder-drop,0,h-0.14,h)
                fold(29.02,-0.095,h-0.14,h-0.45)
                fold(30.68,0.095,h-0.14,h-0.45)
                for k in 0..<20 {
                    let z = -h+Float(k)*2.25+0.0475
                    let p = a*(h-0.14)+b*z
                    let q = a*(h-0.45)+b*z
                    quad(vertex(p,29.02+drop),vertex(q,29.02+drop),
                         vertex(q,30.68+drop),vertex(p,30.68+drop))
                }
            }
            let foot = vertex(a*h,EastRoof.shoulder)
            let end = vertex(b*h,EastRoof.shoulder)
            // A thin folded edge projects beyond the inset upper wall.
            // Close the soffit so the overhang reads from the Galleria.
            let reach = lining ? h : roof.capRadius
            let cap = vertex(a*reach,roof.cap)
            let next = vertex(b*reach,roof.cap)
            tri(foot,vertex(corner/2,EastRoof.shoulder),end)
            if lining {
                fascia(foot,end,next,cap)
            } else {
                let under = roof.cap-0.14
                let u = vertex(a*h,under), v = vertex(b*h,under)
                let lip = vertex(a*reach,under), tip = vertex(b*reach,under)
                quad(foot,end,v,u)
                quad(u,v,tip,lip)
                quad(lip,tip,next,cap)
            }
            tri(cap,next,vertex(.zero,roof.peak))
        }
    }

    // Suspended fabric shades sag between adjacent transverse roof rails.
    // Subdivide across the slope as well, leaving thin seams between sheets.
    func shades(_ g: Gable, panels: Int) {
        let step = (g.x1 - g.x0) / Float(panels)
        let axis = (g.z0 + g.z1) / 2
        for outer in [g.z0, g.z1] {
            for panel in 0..<panels {
                let start = g.x0 + step * Float(panel)
                func point(_ u:Float,_ position:Float,_ row:Float) -> V3 {
                    let arc = 4*u*(1-u)
                    var v = position
                    if g.mat == .galleriaShade {
                        // In img-east-05 the daylight slits taper at the
                        // rafters. Fit each hem outside the 136 mm purlin
                        // and let its free edge draw inward between tracks.
                        // The estimated tension varies between fabric drops.
                        let draw:Float = 0.058 + 0.022*sin(1.7*start + outer + 21*position)
                        v += (1-2*row)*arc*draw/abs(axis-outer)
                    }
                    let fold = abs(sin(v*5*Float.pi))
                    var sag = arc*(0.15+0.115*fold)
                    var x = start+0.035+(step-0.07)*u
                    if g.mat == .entranceShade {
                        // The two long edges sit on the tracks. The free
                        // transverse hem bows down and draws in at midspan.
                        let wave = 0.5-0.5*cos(10*Float.pi*v)
                        let depth = 0.15+0.038*sin(1.7*start+outer)
                        let scale = min(1,step/2.1)
                        sag = scale*(depth*wave+0.033*arc*fold)
                        x += (1-2*u)*wave*0.044*scale
                    } else if g.mat == .galleriaShade {
                        // Bow the exposed edges too. Keep the deepest
                        // fold 265 mm below the track, clear of the ties.
                        sag = arc*(0.212+0.053*fold)
                    }
                    return V3(x,g.eave+(g.ridge-g.eave)*v-sag,outer+(axis-outer)*v)
                }
                for strip in 0..<5 {
                    // Offset adjacent fabric edges so highlights can pass
                    // through the gap beside the longitudinal purlins.
                    let inset:Float = g.mat == .galleriaShade ? 0.082/abs(axis-outer) : 0.005
                    let a = Float(strip) / 5 + inset
                    let b = Float(strip + 1) / 5 - inset
                    let divisions = g.mat == .entranceShade ? 8 : 4
                    for row in 0..<divisions {
                      for segment in 0..<6 {
                        let u = Float(segment) / 6, v = Float(segment + 1) / 6
                        let lo = Float(row)/Float(divisions), hi = Float(row+1)/Float(divisions)
                        let va = a+(b-a)*lo, vb = a+(b-a)*hi
                        let base = uvs.count
                        quad(point(u, va, lo), point(v, va, lo), point(v, vb, hi), point(u, vb, hi))
                        if uvs.count == base+4 {
                            // One texture per drop, independent of roof slope and site scale.
                            uvs[base] = CGPoint(x:CGFloat(u),y:CGFloat(lo))
                            uvs[base+1] = CGPoint(x:CGFloat(v),y:CGFloat(lo))
                            uvs[base+2] = CGPoint(x:CGFloat(v),y:CGFloat(hi))
                            uvs[base+3] = CGPoint(x:CGFloat(u),y:CGFloat(hi))
                        }
                      }
                    }
                }
            }
        }
    }

    // Stackable 450 × 550 mm chairs. Draw the backs with a slight recline and rounded shoulders.
    static func receptionChair(_ p: P2, builder: (Mat) -> MeshBuilder) {
        let fabric = builder(.auditoriumBlue), frame = builder(.rail)
        fabric.prism(Poly.rect(p.x-0.218,p.x+0.218,p.y-0.275,p.y+0.17),y0:0.45,y1:0.51)
        func back(_ x: Float, _ h: Float, _ depth: Float) -> V3 {
            V3(p.x+x,h,p.y+0.18+(h-0.52)*0.12+depth)
        }
        var outline = [P2(-0.22,0.51),P2(0.22,0.51)]
        for i in 0...8 {
            let a = Float(i) * .pi / 8
            outline.append(P2(0.22*cos(a),0.82+0.115*sin(a)))
        }
        for i in outline.indices {
            let a = outline[i], b = outline[(i+1)%outline.count]
            let u = back(a.x,a.y,0.04), v = back(b.x,b.y,0.04)
            let r = back(a.x,a.y,-0.025), s = back(b.x,b.y,-0.025)
            fabric.tri(back(0,0.7,0.04),u,v)
            fabric.tri(back(0,0.7,-0.025),s,r)
            fabric.quad(u,r,s,v)
        }
        for side: Float in [-0.193,0.193] {
            for dir: Float in [-1,1] {
                frame.beam(V3(p.x+side,0.08,p.y+dir*0.23),V3(p.x+side,0.47,p.y+dir*0.12),width:0.024,height:0.065)
            }
        }
    }

    // One mesh per finish, even with all 1,000 seats in view.
    static func auditoriumSeat(_ seat: AuditoriumSeat, builder: (Mat) -> MeshBuilder) {
        let rear = seat.rear, across = P2(-rear.y, rear.x)
        func point(_ p: P2, _ z: Float) -> V3 {
            let q = rear * p.x + across * z
            return seat.origin + V3(q.x, p.y, q.y)
        }
        func profile(_ mat: Mat, _ points: [P2], _ a: Float, _ b: Float) {
            let mesh = builder(mat)
            for i in points.indices {
                let p = points[i], q = points[(i + 1) % points.count]
                mesh.quad(point(p, a), point(q, a), point(q, b), point(p, b))
                if i > 0 && i < points.count - 1 {
                    mesh.tri(point(points[0], b), point(p, b), point(q, b))
                    mesh.tri(point(points[0], a), point(q, a), point(p, a))
                }
            }
        }
        // The pan folds against the back when vacant. A dark shell wraps
        // the rear of the cushion and the two arm panels carry the pivots.
        profile(.dark, Poly.rect(-0.11,0.16,0,0.43),-0.06,0.06)
        profile(.seat, [P2(0.055,0.34),P2(0.16,0.34),P2(0.247,0.99),P2(0.135,1.02)],-0.244,0.244)
        profile(.velour, [P2(0.028,0.47),P2(0.09,0.47),P2(0.163,0.97),P2(0.109,0.97)],-0.24,0.24)
        let navy = builder(.seat)
        navy.tri(point(P2(0.103,0.97),0.235),point(P2(0.103,0.97),-0.235),point(P2(0.058,0.702),0))
        profile(.velour,[P2(-0.172,0.385),P2(0.04,0.376),P2(0.053,0.446),
                         P2(-0.106,0.617),P2(-0.174,0.601),P2(-0.201,0.55)],-0.233,0.233)
        profile(.dark,[P2(-0.209,0.386),P2(-0.17,0.37),P2(-0.167,0.56),P2(-0.211,0.54)],-0.216,0.216)
        // Smooth bolster with fabric end caps and a small pale seat plate.
        let center = P2(0.155,1.026)
        navy.tube(point(center,-0.249),point(center,0.249),diameter:0.174)
        for i in 0..<12 {
            let a = Float(i)*Float.pi/6, b = Float(i+1)*Float.pi/6
            let p = center+P2(cos(a),sin(a))*0.087
            let q = center+P2(cos(b),sin(b))*0.087
            navy.tri(point(center,0.249),point(p,0.249),point(q,0.249))
            navy.tri(point(center,-0.249),point(q,-0.249),point(p,-0.249))
        }
        // One atlas shared by every row and bank. From behind a chair,
        // decreasing transverse coordinate runs toward the viewer's right.
        let tag = builder(.seatPlate)
        let a = P2(0.148,1.115), b = P2(0.196,1.108)
        let base = tag.uvs.count
        tag.quad(point(a,-0.044),point(a,0.044),point(b,0.044),point(b,-0.044))
        let l = (CGFloat(seat.number-1)+0.035)/54
        let r = (CGFloat(seat.number)-0.035)/54
        let t = (CGFloat(seat.row)+0.05)/24
        let bottom = (CGFloat(seat.row)+0.95)/24
        tag.uvs[base] = CGPoint(x:r,y:t)
        tag.uvs[base+1] = CGPoint(x:l,y:t)
        tag.uvs[base+2] = CGPoint(x:l,y:bottom)
        tag.uvs[base+3] = CGPoint(x:r,y:bottom)
        // One shared divider per pitch, with a second end at the aisle.
        for z:Float in [-0.295,0.295] where z>0 || seat.startsBank {
            profile(.velour,[P2(-0.156,0.286),P2(0.147,0.31),P2(0.17,0.634),
                             P2(-0.177,0.634),P2(-0.205,0.562)],z-0.031,z+0.031)
            profile(.dark,[P2(-0.214,0.61),P2(0.163,0.624),P2(0.17,0.678),
                           P2(-0.176,0.678),P2(-0.214,0.657)],z-0.037,z+0.037)
            profile(.steel,Poly.rect(-0.213,-0.205,0.48,0.535),z-0.022,z+0.022)
        }
    }

    // The local positive depth axis points from the acoustic wall into
    // the room. All three glazed galleries share the same section.
    static func auditoriumBooth(_ booth: AuditoriumBooth, builder: (Mat) -> MeshBuilder) {
        let d = booth.tangent
        func p(_ x:Float,_ h:Float,_ r:Float) -> V3 {
            booth.origin+V3(x*d.x-r*d.y,h,x*d.y+r*d.x)
        }
        let trim = builder(.wallPanel), dark = builder(.dark), glass = builder(.darkGlass)
        let metal = builder(.steel)
        // Tilted glass, splayed returns, and a bevel underneath the sill.
        trim.quad(p(-5.66,6.04,0.36),p(5.66,6.04,0.36),p(6,6.64,1.14),p(-6,6.64,1.14))
        glass.quad(p(-6,6.64,1.14),p(6,6.64,1.14),p(6,8.49,0.69),p(-6,8.49,0.69))
        for s:Float in [-1,1] {
            let a = p(s*6,6.64,1.14), b = p(s*6,8.49,0.69)
            let c = p(s*6,8.49,0.34), e = p(s*5.66,6.04,0.34)
            if s>0 { trim.quad(a,e,c,b) } else { trim.quad(a,b,c,e) }
        }
        for j in -4...4 {
            let x = Float(j)*1.5
            metal.tube(p(x,6.62,1.16),p(x,8.51,0.71),diameter:0.067)
        }
        for j in -3...3 {
            let x = Float(j)*1.64
            // A short, dark circular grille with a projecting metal rim.
            func ring(_ i:Int,_ radius:Float,_ r:Float) -> V3 {
                let a = Float(i)*Float.pi/10
                return p(x+radius*cos(a),5.48+radius*sin(a),r)
            }
            for i in 0..<20 {
                let a = ring(i,0.291,0.63), b = ring(i+1,0.291,0.63)
                dark.quad(ring(i,0.291,0.35),ring(i+1,0.291,0.35),b,a)
                metal.quad(a,b,ring(i+1,0.255,0.63),ring(i,0.255,0.63))
                dark.tri(p(x,5.48,0.55),ring(i,0.264,0.63),ring(i+1,0.264,0.63))
            }
        }
    }

    func acousticCorner(_ wall: PrismItem) {
        for i in wall.pts.indices {
            let a = wall.pts[i], b = wall.pts[(i + 1) % wall.pts.count]
            guard simd_distance(a, b) > 1 else { continue }
            quad(V3(a.x, wall.y0, a.y), V3(a.x, wall.y1, a.y), V3(b.x, wall.y1, b.y), V3(b.x, wall.y0, b.y))
            let start = uvs.count - 4
            uvs[start] = CGPoint(x: 0, y: 1)
            uvs[start + 1] = CGPoint(x: 0, y: 0)
            uvs[start + 2] = CGPoint(x: 1, y: 0)
            uvs[start + 3] = CGPoint(x: 1, y: 1)
        }
    }

    func contactShade(at center: P2, radius r:P2, y:Float) {
        let n = V3(0, 1, 0)
        let base = Int32(positions.count)
        for uv in [P2(0, 0), P2(0, 1), P2(1, 1), P2(1, 0)] {
            let point = center + (uv * 2 - P2(repeating: 1)) * r
            push(V3(point.x, y, point.y), n)
            uvs[uvs.count - 1] = CGPoint(x: CGFloat(uv.x), y: CGFloat(uv.y))
        }
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    // Each square is divided into four raised faces and four flat corners.
    // Trim in metres in the plane of the face so the access paths stay
    // parallel even across the long diagonals.
    static func southFan(at center:V3, builder:(Mat)->MeshBuilder) {
        let rim = builder(.steel), well = builder(.dark), blade = builder(.pierFrame)
        func point(_ i:Int, _ r:Float, _ h:Float) -> V3 {
            let theta = Float(i)*Float.pi/12
            return center+V3(r*cos(theta),h,-r*sin(theta))
        }
        for i in 0..<24 {
            let j = i+1
            well.tri(center+V3(0,0.01,0),point(i,0.5,0.01),point(j,0.5,0.01))
            rim.quad(point(i,0.53,0),point(j,0.53,0),point(j,0.53,0.17),point(i,0.53,0.17))
            rim.quad(point(i,0.49,0.17),point(i,0.53,0.17),point(j,0.53,0.17),point(j,0.49,0.17))
            well.quad(point(i,0.49,0.17),point(j,0.49,0.17),point(j,0.49,0),point(i,0.49,0))
            for radius:Float in [0.2,0.34,0.46] {
                rim.beam(point(i,radius,0.175),point(j,radius,0.175),width:0.014,height:0.014)
            }
        }
        for i in stride(from:0,to:24,by:4) {
            blade.quad(point(i,0.065,0.07),point(i+1,0.465,0.05),point(i+3,0.46,0.115),point(i+2,0.065,0.09))
            rim.beam(point(i,0,0.18),point(i,0.5,0.18),width:0.019,height:0.019)
        }
        rim.tube(center,center+V3(0,0.19,0),diameter:0.19)
    }

    static func southRoof(_ bay:SouthBay, builder:(Mat)->MeshBuilder) {
        let sheet = builder(.southRoofSkin), frame = builder(.steel), cells = builder(.solar)
        let edge = builder(.dark)
        func bank(_ outline:[V3],axis:V3) {
            let u = simd_normalize(axis)
            let normal = simd_normalize(simd_cross(outline[1]-outline[0],outline[2]-outline[0]))
            let v = simd_cross(normal,u)
            // The two service walks crossing the crown are wider than
            // the module aisles. Offset each edge in its own face plane.
            func margin(_ a:V3,_ b:V3) -> Float {
                guard normal.y < 0.99999 else { return 0.49 }
                if abs(a.x-bay.cx)+abs(b.x-bay.cx)<0.01 ||
                   abs(a.z-bay.cz)+abs(b.z-bay.cz)<0.01 { return 1.14 }
                return 0.49
            }
            var ring = outline.indices.map { i -> V3 in
                let p = outline[i]
                let before = simd_normalize(outline[(i+outline.count-1)%outline.count]-p)
                let after = simd_normalize(outline[(i+1)%outline.count]-p)
                let incoming = margin(p,outline[(i+outline.count-1)%outline.count])
                let outgoing = margin(p,outline[(i+1)%outline.count])
                let sine = simd_length(simd_cross(before,after))
                let inset = (before*outgoing+after*incoming)/sine
                return p + inset + normal*0.14
            }
            // A corner of the centre strip touches each ridge without
            // sharing an edge. Clip those tips along the roof plane.
            if normal.y < 0.99999 && outline.count == 4 {
                for axis in [0,2] {
                    let centre = axis == 0 ? bay.cx : bay.cz
                    let side:Float = ring[0][axis] < centre ? -1 : 1
                    var clipped:[V3] = []
                    for i in ring.indices {
                        let p = ring[i], q = ring[(i+1)%ring.count]
                        let a = side*(p[axis]-centre)-1.14
                        let b = side*(q[axis]-centre)-1.14
                        if a >= 0 { clipped.append(p) }
                        if (a<0) != (b<0) { clipped.append(p+(q-p)*(a/(a-b))) }
                    }
                    ring = clipped
                }
            }
            for i in ring.indices {
                let p = ring[i], q = ring[(i+1)%ring.count]
                edge.quad(p-normal*0.145,q-normal*0.145,q,p)
                frame.beam(p-V3(0,0.03,0),q-V3(0,0.03,0),width:0.087,height:0.068)
            }
            let start = cells.uvs.count
            // All banks are convex, including the five-sided returns.
            let base = Int32(start)
            for p in ring {
                cells.push(p,normal)
                let delta = p-ring[0]
                cells.uvs[cells.uvs.count-1] = CGPoint(x:CGFloat(simd_dot(delta,u)),y:CGFloat(simd_dot(delta,v)))
            }
            for i in 2..<ring.count {
                cells.indices += [base,base+Int32(i-1),base+Int32(i)]
            }
        }
        let ends = [P2(1,0),P2(0,-1),P2(-1,0),P2(0,1)]
        func point(_ p:P2,_ y:Float) -> V3 { bay.point(p.x*bay.half,p.y*bay.half,y+0.02) }
        let peak = point(.zero,bay.peak)
        for i in ends.indices {
            let a = ends[i], b = ends[(i+1)%4]
            let left = point(a,bay.eave), right = point(b,bay.eave)
            let corner = point(a+b,bay.eave)
            let highA = point(a,bay.lip), highB = point(b,bay.lip)
            sheet.tri(corner,right,left)
            sheet.tri(left,right,corner)
            sheet.quad(left,right,highB,highA)
            sheet.quad(highA,highB,right,left)
            sheet.tri(peak,highA,highB)
            sheet.tri(highB,highA,peak)
            if (corner.z-bay.cz)*bay.dividerDirection > 0 {
                // The two inside corners share the divider walk. The
                // transverse lanes run continuously between both crowns.
                let h = bay.half, mid = h/2
                let x:Float = corner.x < bay.cx ? 1 : -1
                func inner(_ a:Float,_ b:Float) -> V3 {
                    corner+V3(x*a,0,-bay.dividerDirection*b)
                }
                func field(_ points:[V3]) {
                    let order = x*bay.dividerDirection > 0 ? points : Array(points.reversed())
                    bank(order,axis:V3(1,0,0))
                }
                let l:Float = 13, r:Float = 24
                field([corner,inner(l,0),inner(l,mid),inner(0,mid)])
                field([inner(l,0),inner(r,0),inner(r,h-r),inner(mid,mid),inner(l,mid)])
                field([inner(r,0),inner(h,0),inner(r,h-r)])
                field([inner(0,mid),inner(l,mid),inner(l,h-l),inner(0,h)])
                field([inner(l,mid),inner(mid,mid),inner(l,h-l)])
            } else {
                // End corners have a diagonal walk through the 3x3 grid.
                func flat(_ j:Int,_ k:Int)->V3 {
                    corner+(right-corner)*(Float(j)/3)+(left-corner)*(Float(k)/3)
                }
                for j in 0..<3 {
                    for k in 0..<(3-j) {
                        let origin = flat(j,k), u = flat(j+1,k), v = flat(j,k+1)
                        if j == k {
                            let end = j == 0 ? flat(1,1) : (u+v)/2
                            bank([origin,u,end],axis:right-corner)
                            bank([origin,end,v],axis:right-corner)
                        } else {
                            var field = [origin,u]
                            if j+k<2 { field.append(flat(j+1,k+1)) }
                            field.append(v)
                            bank(field,axis:right-corner)
                        }
                    }
                }
            }
            // Rotated rectangular centre strip between three triangles.
            let m = (peak+highA)/2, n = (peak+highB)/2
            let axis = highB-highA, p = highA+axis*0.25, q = highB-axis*0.25
            bank([peak,m,n],axis:axis)
            bank([m,highA,p],axis:axis)
            bank([m,p,q,n],axis:axis)
            bank([n,q,highB],axis:axis)
            frame.beam(highA,highB,width:0.25,height:0.16)
            frame.beam(peak,highA,width:0.19,height:0.12)
        }
    }

    // Four curved faces meet along the cardinal ridges. Run the standing
    // seams down each face, carrying their spacing onto the lower sheet.
    static func westCap(_ bay:WestBay, builder:(Mat)->MeshBuilder) {
        let sheet = builder(.westCapMetal), rim = builder(.wallPanel)
        let shadow = builder(.darkGlass), frame = builder(.shellMetal)
        let count = 32
        func coord(_ i:Int)->Float { Float(i)*2/Float(count)-1 }
        let center = bay.point(0,0,0)
        let down = V3(0,Float(0.34),0)
        for face in 0..<4 {
            func cap(_ t:Float,_ r:Float = 1)->V3 {
                switch face {
                case 0: return bay.skin(r,t*r)
                case 1: return bay.skin(-t*r,r)
                case 2: return bay.skin(-r,-t*r)
                default: return bay.skin(t*r,-r)
                }
            }
            let mid = cap(0)
            let axis = simd_normalize(V3(mid.x,0,mid.z)-center)
            let along = V3(-axis.z,0,axis.x)
            let footRadius = WestBay.outerHalf - 0.44*sqrt(Float(2))
            func inset(_ t:Float) -> V3 {
                let p = cap(t)
                return p+(V3(center.x,p.y,center.z)-p)*(1-footRadius/WestBay.outerHalf)
            }
            func base(_ t:Float) -> V3 { inset(t)-V3(0,1.55,0) }
            // The sheet finishes with an arch on each side of the square.
            // Its low points meet the perimeter gutter at the corners.
            func edge(_ t:Float) -> V3 {
                let l = base(t)
                let end = l+axis*(footRadius*(1-abs(t))/sqrt(Float(2)))
                let arch = abs(t)*(2-abs(t))
                return V3(end.x,WestBay.eave+(l.y-WestBay.eave)*arch,end.z)
            }
            func outer(_ v:V3)->V3 {
                let p = center+(v-center)*(WestBay.half/footRadius)
                return V3(p.x,v.y,p.z)
            }
            let start = sheet.uvs.count
            for i in 0..<count {
                let a = coord(i), b = coord(i+1)
                for j in 0..<8 {
                    let r = Float(j)/8, s = Float(j+1)/8
                    if j == 0 { sheet.tri(cap(0,0),cap(b,s),cap(a,s)) }
                    else { sheet.quad(cap(a,r),cap(b,r),cap(b,s),cap(a,s)) }
                    if i == 0 { frame.beam(cap(a,r),cap(a,s),width:0.16,height:0.075) }
                }
                let p = cap(a), q = cap(b), l = base(a), r = base(b)
                let toe = inset(a)-down, next = inset(b)-down
                rim.quad(p,q,q-down,p-down)
                frame.quad(p-down,q-down,next,toe)
                shadow.quad(toe,next,r,l)
                rim.beam(l,r,width:0.46,height:0.14)
                let h = (p+inset(a))/2-down
                frame.quad(h,toe,l,h-V3(0,1.21,0))
                frame.beam(l,h,width:0.085,height:0.06)
                let e = edge(a), f = edge(b)
                sheet.quad(l,r,f,e)
                let g = V3(e.x,WestBay.eave,e.z), k = V3(f.x,WestBay.eave,f.z)
                rim.quad(e,f,k,g)
                rim.beam(e,f,width:0.28,height:0.14)
                // Close the valley between adjoining bays at the eave datum.
                frame.quad(g,k,outer(k),outer(g))
            }
            for i in start..<sheet.uvs.count {
                let v = sheet.positions[i]
                let d = V3(Float(v.x),0,Float(v.z))-center
                sheet.uvs[i] = CGPoint(x:CGFloat(simd_dot(d,along)),y:CGFloat(simd_dot(d,axis)))
            }
        }
    }

    func westRoofLining(_ bay: WestBay) {
        let axes = [P2(1, 0), P2(0, -1), P2(-1, 0), P2(0, 1)]
        func vertex(_ v: P2, _ height: Float) -> V3 {
            bay.point(v.x * WestBay.half, v.y * WestBay.half, height - 0.3)
        }
        for i in axes.indices {
            let a = axes[i], b = axes[(i + 1) % 4]
            let p = vertex(a, WestBay.eave), q = vertex(b, WestBay.eave)
            let r = vertex(a, WestBay.lip), s = vertex(b, WestBay.lip)
            tri(p, vertex(a + b, WestBay.eave), q)
            quad(p, q, s, r)
            tri(r, s, vertex(.zero, WestBay.peak))
        }
    }

    func entranceGlazing(frontGlass:MeshBuilder) {
        let frames = EntranceRoof.frames
        let front = frames[0]
        frontGlass.tri(front.point(-1,0),front.point(1,0),front.point(1,1))
        for (a,b) in zip(frames,frames.dropFirst()) {
            for side:Float in [-1,1] {
                // The change of angle twists the rear panels. Triangulate each
                // light separately so the seams follow the actual rafters.
                let count = Int(((b.x-a.x)/1.65).rounded())
                func point(_ i:Int,_ j:Int) -> V3 {
                    let t = Float(j)/8
                    let p = a.point(side,t)
                    return p+(b.point(side,t)-p)*(Float(i)/Float(count))
                }
                for i in 0..<count {
                    for j in 0..<8 {
                        let lo = side<0 ? j : j+1, hi = side<0 ? j+1 : j
                        let p = point(i,lo), q = point(i,hi)
                        let r = point(i+1,hi), s = point(i+1,lo)
                        tri(p,q,r)
                        tri(p,r,s)
                    }
                }
            }
        }
    }

    func gable(x0: Float, x1: Float, z0: Float, z1: Float, eave: Float, ridge: Float, alongX: Bool, openStart: Bool) {
        if alongX {
            let zm = (z0 + z1) / 2
            quad(V3(x0, eave, z0), V3(x0, ridge, zm), V3(x1, ridge, zm), V3(x1, eave, z0))
            quad(V3(x0, ridge, zm), V3(x0, eave, z1), V3(x1, eave, z1), V3(x1, ridge, zm))
            if !openStart { tri(V3(x0, eave, z0), V3(x0, eave, z1), V3(x0, ridge, zm)) }
            tri(V3(x1, eave, z0), V3(x1, ridge, zm), V3(x1, eave, z1))
        } else {
            let xm = (x0 + x1) / 2
            quad(V3(x0, eave, z0), V3(x0, eave, z1), V3(xm, ridge, z1), V3(xm, ridge, z0))
            quad(V3(xm, ridge, z0), V3(xm, ridge, z1), V3(x1, eave, z1), V3(x1, eave, z0))
            tri(V3(x0, eave, z0), V3(xm, ridge, z0), V3(x1, eave, z0))
            tri(V3(x0, eave, z1), V3(x1, eave, z1), V3(xm, ridge, z1))
        }
    }

    func ribbon(_ line: [P2], width: Float, y: Float, thickness: Float = 0) {
        guard line.count > 1 else { return }
        for i in 0..<(line.count - 1) {
            var d = line[i + 1] - line[i]
            let l = simd_length(d)
            guard l > 0.05 else { continue }
            d /= l
            let n = P2(-d.y, d.x) * (width / 2)
            let a = line[i] - d * (width * 0.25), b = line[i + 1] + d * (width * 0.25)
            let p = Poly.normalized([a + n, b + n, b - n, a - n])
            if thickness > 0 {
                prism(p, y0: y - thickness, y1: y)
            } else {
                quad(V3(p[0].x, y, p[0].y), V3(p[3].x, y, p[3].y), V3(p[2].x, y, p[2].y), V3(p[1].x, y, p[1].y))
            }
        }
    }

    // Project static triangles onto the horizontal entrance deck. Filter in
    // site space before rasterizing so the other exhibition wings cost no fill.
    func shadeDeck(_ context: CGContext, slope: P2, bounds: CGRect, deck: CGFloat) {
        let sx = CGFloat(slope.x), sz = CGFloat(slope.y)
        func project(_ v: SCNVector3) -> CGPoint {
            let h = max(0,v.y-deck)
            return CGPoint(x:v.x+sx*h,y:v.z+sz*h)
        }
        for i in stride(from:0,to:indices.count,by:3) {
            let p = positions[Int(indices[i])]
            let q = positions[Int(indices[i+1])]
            let r = positions[Int(indices[i+2])]
            guard max(p.y,q.y,r.y) > deck+0.08 else { continue }
            let a = project(p), b = project(q), c = project(r)
            guard min(a.x,b.x,c.x) < bounds.maxX, max(a.x,b.x,c.x) > bounds.minX,
                  min(a.y,b.y,c.y) < bounds.maxY, max(a.y,b.y,c.y) > bounds.minY else { continue }
            context.move(to:a)
            context.addLine(to:b)
            context.addLine(to:c)
            context.fillPath()
        }
    }

    func bridgePier(_ pier:BridgePier) {
        let h = pier.lintel
        func p(_ x:Float,_ y:Float,_ side:Float) -> V3 {
            let shift = abs(x) == pier.half ? (x < 0 ? -1 : Float(1))*pier.spread(y) : 0
            return V3(pier.center.x+x+shift,y,pier.center.y+side*pier.radius(y))
        }
        for (a,b) in pier.segments {
            quad(p(a,0,-1),p(a,h,-1),p(b,h,-1),p(b,0,-1))
            quad(p(b,0,1),p(b,h,1),p(a,h,1),p(a,0,1))
            quad(p(a,0,1),p(a,h,1),p(a,h,-1),p(a,0,-1))
            quad(p(b,0,-1),p(b,h,-1),p(b,h,1),p(b,0,1))
        }
    }

    // Both rails are built looking along the direction of travel. The
    // centre divider on a paired flight carries two opposing belts.
    func handBelts(start:V3, direction:P2, run:Float, rise:Float, paired:Bool, blue:Bool,
                   glass:MeshBuilder, trim:MeshBuilder) {
        let axis = V3(direction.x,0,direction.y)
        let across = V3(direction.y,0,-direction.x)
        let up = V3(0,1,0)
        let radius:Float = 0.415
        let slope = atan2(rise,run)
        let count = 24
        // Roll the shoulders of the rubber profile into a narrower shoe.
        let profile:[P2] = [
            P2(-0.046,-0.017),P2(-0.036,-0.032),P2(0.036,-0.032),P2(0.046,-0.017),
            P2(0.048,0.009),P2(0.044,0.022),P2(0.034,0.03),P2(0,0.033),
            P2(-0.034,0.03),P2(-0.044,0.022),P2(-0.048,0.009)
        ]
        let stride = profile.count+1
        for x:Float in [paired ? -0.606 : -0.665,0.665] {
            let origin = start+across*x
            func point(_ z:Float,_ y:Float) -> V3 { origin+axis*z+up*y }
            var previous:Int32?
            func ring(_ center:V3,_ normal:V3,_ distance:Float) {
                let base = Int32(positions.count)
                for j in 0...profile.count {
                    let i = j%profile.count
                    let t = profile[(i+1)%profile.count]-profile[(i+profile.count-1)%profile.count]
                    let n = simd_normalize(across*t.y-normal*t.x)
                    push(center+across*profile[i].x+normal*profile[i].y,n)
                    let u = CGFloat(j)/CGFloat(profile.count)
                    uvs[uvs.count-1] = CGPoint(x:(blue ? 0.5 : 0)+0.5*u,y:CGFloat(distance))
                }
                if let previous {
                    for j in 0..<Int32(stride-1) {
                        let a = previous+j, b = base+j
                        indices += [a,b+1,b,a,a+1,b+1]
                    }
                }
                previous = base
            }
            // The distance coordinate is horizontal through the incline so
            // a rider and the rubber directly beside them stay in phase.
            for end in 0...1 {
                let upper = end==1
                let z:Float = upper ? run+1.3 : -1.3
                let y:Float = upper ? rise : 0
                let hub = point(z,y+0.58)
                var last:V3?
                for k in 0...count {
                    let angle = Float(upper ? k : k-count)*Float.pi/Float(count)
                    let radial = up*cos(angle)+axis*sin(angle)
                    ring(hub+radial*radius,radial,z+radius*angle)
                    let edge = hub+radial*(radius-0.018)
                    if let last {
                        for dx:Float in [-0.018,0.018] {
                            let offset = across*dx
                            glass.tri(hub+offset,last+offset,edge+offset)
                        }
                    }
                    last = edge
                }
                trim.beam(point(z-0.14,y+0.105),point(z+0.14,y+0.105),width:0.109,height:0.125)
                if !upper {
                    let joint = up-axis*tan(slope/2)
                    ring(point(0,0.995),joint,0)
                    ring(point(run,rise+0.995),joint,run)
                }
            }
            let path = [point(-1.3,0),point(0,0),point(run,rise),point(run+1.3,rise)]
            for (a,b) in zip(path,path.dropFirst()) {
                trim.beam(a+up*0.927,b+up*0.927,width:0.059,height:0.041)
                for dx:Float in [-0.018,0.018] {
                    let p = a+across*dx, q = b+across*dx
                    glass.quad(p+up*0.16,q+up*0.16,q+up*0.93,p+up*0.93)
                }
            }
        }
    }

    // Include one spare tread behind the comb for the start of each cycle.
    // Half-width stays just below half pitch so the vertex shader can
    // identify a step's centre even at the ends of a long moving walk.
    func treadBelt(run:Float,rise:Float,pitch:Float) {
        let depth = abs(rise/run)*pitch+0.025
        func panel(_ a:V3,_ b:V3,_ c:V3,_ d:V3) {
            quad(a,b,c,d)
            for i in (uvs.count-4)..<uvs.count {
                uvs[i] = CGPoint(x:CGFloat(run),y:CGFloat(rise))
            }
        }
        for index in -1...Int(ceil(run/pitch)) {
            let z = Float(index)*pitch
            let y = 0.068+z*(rise/run)
            let a = V3(-0.525,y,z-pitch*0.497)
            let b = V3(-0.525,y,z+pitch*0.497)
            let c = b+V3(1.05,0,0), d = a+V3(1.05,0,0)
            panel(a,b,c,d)
            let drop = V3(0,depth,0)
            if rise>0 { panel(a,d,d-drop,a-drop) }
            else { panel(c,b,b-drop,c-drop) }
        }
    }

    func geometry() -> SCNGeometry {
        let element: SCNGeometryElement
        if positions.count <= Int(UInt16.max) {
            let small = indices.map { UInt16($0) }
            element = SCNGeometryElement(indices: small, primitiveType: .triangles)
        } else {
            element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        }
        return SCNGeometry(sources: [
            SCNGeometrySource(vertices: positions),
            SCNGeometrySource(normals: normals),
            SCNGeometrySource(textureCoordinates: uvs)
        ], elements: [element])
    }
}
