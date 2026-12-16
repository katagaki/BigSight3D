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

    func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3) {
        var cross = simd_cross(b - a, c - a)
        if simd_length_squared(cross) < 1e-10 { cross = simd_cross(c - a, d - a) }
        guard simd_length_squared(cross) > 1e-10 else { return }
        let n = simd_normalize(cross)
        let base = Int32(positions.count)
        push(a, n); push(b, n); push(c, n); push(d, n)
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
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

    func prism(_ p: [P2], y0: Float, y1: Float, bottom: Bool = true, soffit: MeshBuilder? = nil) {
        let tris = Poly.triangulate(p)
        for t in stride(from: 0, to: tris.count, by: 3) {
            let a = p[tris[t]], b = p[tris[t + 1]], c = p[tris[t + 2]]
            tri(V3(a.x, y1, a.y), V3(c.x, y1, c.y), V3(b.x, y1, b.y))
            if bottom { (soffit ?? self).tri(V3(a.x, y0, a.y), V3(b.x, y0, b.y), V3(c.x, y0, c.y)) }
        }
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            quad(V3(a.x, y0, a.y), V3(a.x, y1, a.y), V3(b.x, y1, b.y), V3(b.x, y0, b.y))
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
    func ball(_ center:V3,radius:Float) {
        let base = Int32(positions.count)
        for j in 0...6 {
            let a = Float(j)*Float.pi/6
            for i in 0..<12 {
                let b = Float(i)*Float.pi/6
                let n = V3(sin(a)*cos(b),cos(a),sin(a)*sin(b))
                push(center+n*radius,n)
                if j<6 {
                    let p = base+Int32(j*12+i), q = base+Int32(j*12+(i+1)%12)
                    if j>0 { indices += [p,q,p+12] }
                    if j<5 { indices += [q,q+12,p+12] }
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

    func beam(_ p0: V3, _ p1: V3, width: Float, height: Float) {
        let flat = P2(p1.x - p0.x, p1.z - p0.z)
        let l = simd_length(flat)
        guard l > 0.01 else { return }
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
    static func fanPalm(at crown:V3, builder:(Mat)->MeshBuilder) {
        let stem = builder(.palmBark)
        let leaves = [builder(.palmShade),builder(.plazaLeaf),builder(.palmSun)]
        // The bases of old fronds overlap in a short skirt above the stem.
        for i in 0..<54 {
            let a = Float(i)*2.4
            let radial = V3(cos(a),0,sin(a)), side = V3(-sin(a),0,cos(a))
            let p = crown+radial*0.215-V3(0,Float(i)*0.029,0)
            stem.tri(p-side*0.14,p+side*0.14,p+radial*0.23+V3(0,0.29,0))
        }
        for i in 0..<32 {
            let a = Float(i)*2.4+crown.z
            let radial = V3(cos(a),0,sin(a)), side = V3(-sin(a),0,cos(a))
            let tilt = 1.37-Float(i)*0.065+0.15*sin(a*7)
            let up = V3(0,1,0)
            let start = crown+radial*0.1-up*(Float(i)*0.015)
            let direction = radial*cos(tilt)+up*sin(tilt)
            let root = start+direction*(1.02+0.22*sin(a))
            stem.beam(start,root,width:0.055,height:0.06)
            for j in -10...10 {
                let t = Float(j)*0.105
                let ray = direction*cos(t)+side*sin(t)
                let w = (side*cos(t)-direction*sin(t))*0.05
                let mid = root+ray*0.69-up*0.09
                let tip = root+ray*(1.18+0.2*sin(a+Float(j)*3.7))-up*(0.38-tilt*0.18)
                let m = leaves[(i+j+12)%3]
                m.tri(root,mid+w,mid-w)
                m.tri(mid-w,mid+w,tip)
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

    static func plazaTree(at p: V3, index: Int, builder: (Mat) -> MeshBuilder) {
        let bark = builder(.wood), foliage = builder(.plazaLeaf)
        let height = 3.6 + 0.43*sin(Float(index)*3.8)
        for i in 0..<4 {
            let angle = Float(i)*1.57 + Float(index)
            let axis = V3(cos(angle),0,sin(angle))
            let tip = p + axis*0.54 + V3(0,height+0.55*cos(angle),0)
            bark.beam(p+axis*0.08,tip,width:0.062,height:0.19)
            for j in 0..<9 {
                let a = angle+Float(j)*2.4
                let out = V3(cos(a),0,sin(a))
                let root = p+(tip-p)*(0.28+Float(j)*0.086)
                let end = root+out*(0.78-Float(j)*0.043)+V3(0,0.68,0)
                bark.beam(root,end,width:0.027,height:0.04)
                for k in 0..<45 {
                    let t = Float(k)*2.4+a
                    let r = 0.46*sqrt(Float(k)/45)
                    let q = end + V3(r*cos(t),0.39*sin(t*3.7),r*sin(t))
                    let edge = V3(-sin(t),0.24,cos(t))*0.062
                    let spine = V3(cos(t),sin(t*2.7),sin(t))*0.124
                    foliage.quad(q-spine,q+edge,q+spine,q-edge)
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
            tri(V3(axisX,52.57,axisZ+sz*46.98),
                V3(axisX,46.43,axisZ+sz*41.26),
                V3(axisX+sx*5.72,43.54,axisZ+sz*41.26))
            tri(V3(axisX+sx*46.98,52.57,axisZ),
                V3(axisX+sx*41.26,46.43,axisZ),
                V3(axisX+sx*41.26,43.54,axisZ+sz*5.72))
            quad(point(-b, b, y0), point(-t, t, y1), point(-t, back - 23.5, y1), point(-b, back - 23.5, y0))
            quad(point(b, -b, y0), point(t, -t, y1), point(back - 23.5, -t, y1), point(back - 23.5, -b, y0))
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
    static func parkedCar(_ bay:ParkingBay,_ seed:Int,builder:(Mat)->MeshBuilder) {
        let body = builder([Mat.whiteAuto,.steel,.whiteAuto,.eastSteel,.whiteAuto,.red,.dark,.whiteAuto,.dark,.whiteAuto,.steel][seed%11])
        let glass = builder(.darkGlass), rubber = builder(.dark)
        let high = seed%4 == 0
        let top:Float = high ? 1.88 : 1.55
        func at(_ x:Float,_ z:Float,_ y:Float) -> V3 {
            let p = EastLot.point(bay.u+x*bay.facing,bay.v+z*bay.facing)
            return V3(p.x,y,p.y)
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
            let u = min(l*bay.facing,r*bay.facing)
            let v = min(a*bay.facing,b*bay.facing)
            builder(mat).prism(EastLot.strip(bay.u+u,bay.v+v,abs(l-r),abs(a-b)),y0:y,y1:y+h)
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
            builder(.columnShade).contactShade(at:bay.center+EastLot.out*t,radius:P2(1.49,1.32),y:0.118)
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

    func lampHalo(_ center:P2, y:Float) {
        let base = uvs.count
        func at(_ u:Float,_ v:Float) -> V3 { V3(center.x+u,y,center.y+v) }
        quad(at(-0.96,-0.96),at(0.96,-0.96),at(0.96,0.96),at(-0.96,0.96))
        uvs[base] = .zero
        uvs[base+1] = CGPoint(x:1,y:0)
        uvs[base+2] = CGPoint(x:1,y:1)
        uvs[base+3] = CGPoint(x:0,y:1)
    }

    func eastRoof(_ roof: EastRoof, lining: Bool, daylight:MeshBuilder) {
        let cx = (roof.x0 + roof.x1) / 2, cz = (roof.z0 + roof.z1) / 2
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
            let edge = vertex(a * half, 25.8)
            let outer = vertex(corner, 25.8)
            let inner = vertex(corner / 2, 28.1)
            let top = vertex(corner / 2, 32.4)
            let crown = vertex(a * (half / 2), 32.4)
            let peak = vertex(.zero, 35.7)
            // Split the diagonal at the upper corner to avoid T junctions.
            tri(edge, outer, inner)
            tri(outer, vertex(b * half, 25.8), inner)
            tri(edge, inner, vertex(left / 2, 28.1))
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
            band(28.1-drop,29.02,-h,h,self)
            band(30.68,32.4-drop,-h,h,self)
            for k in 0..<20 {
                let start = -h+Float(k)*2.25
                band(29.02,30.68,start,start+0.095,self)
                band(29.02,30.68,start+0.095,start+2.25,daylight)
            }
            tri(crown, top, vertex(b * (half / 2), 32.4))
            tri(crown, vertex(b * (half / 2), 32.4), peak)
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
                func point(_ u: Float, _ v: Float) -> V3 {
                    let east = g.mat == .galleriaShade
                    let arc = 4*u*(1-u)
                    let fold = abs(sin(v*5*Float.pi))
                    let sag = arc*(east ? 0.265 : min(0.23,step*0.105)*(0.55+0.45*fold))
                    return V3(start + 0.035 + (step - 0.07) * u,
                              g.eave + (g.ridge - g.eave) * v - sag,
                              outer + (axis - outer) * v)
                }
                for strip in 0..<5 {
                    // Offset adjacent fabric edges so highlights can pass
                    // through the gap beside the longitudinal purlins.
                    let a = Float(strip) / 5 + (g.mat == .galleriaShade ? 0.009 : 0.005)
                    let b = Float(strip + 1) / 5 - (g.mat == .galleriaShade ? 0.018 : 0.005)
                    let divisions = g.mat == .entranceShade ? 4 : 1
                    for row in 0..<divisions {
                      for segment in 0..<6 {
                        let u = Float(segment) / 6, v = Float(segment + 1) / 6
                        let lo = Float(row)/Float(divisions), hi = Float(row+1)/Float(divisions)
                        let va = a+(b-a)*lo, vb = a+(b-a)*hi
                        let base = uvs.count
                        quad(point(u, va), point(v, va), point(v, vb), point(u, vb))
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
        profile(.dark, Poly.rect(-0.11, 0.16, 0, 0.45), -0.06, 0.06)
        profile(.velour, [P2(-0.19, 0.39), P2(0.16, 0.39), P2(0.16, 0.49), P2(-0.16, 0.52)], -0.24, 0.24)
        profile(.seat, [P2(0.065, 0.37), P2(0.16, 0.37), P2(0.25, 1.01), P2(0.155, 1.01)], -0.245, 0.245)
        profile(.velour, [P2(0.05, 0.49), P2(0.09, 0.49), P2(0.16, 0.97), P2(0.12, 0.97)], -0.24, 0.24)
        builder(.seat).tri(point(P2(0.115, 0.97), 0.235), point(P2(0.115, 0.97), -0.235), point(P2(0.08, 0.745), 0))
        profile(.seat, [P2(0.085, 0.96), P2(0.21, 0.96), P2(0.24, 1.065), P2(0.20, 1.11),
                        P2(0.1, 1.11), P2(0.065, 1.06)], -0.251, 0.251)
        for z: Float in [-0.263, 0.263] {
            profile(.velour, [P2(-0.14, 0.32), P2(0.16, 0.32), P2(0.16, 0.64), P2(-0.2, 0.64)], z - 0.021, z + 0.021)
            profile(.dark, Poly.rect(-0.21, 0.17, 0.64, 0.675), z - 0.025, z + 0.025)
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

    func southRoof(_ bay: SouthBay, panels: Bool) {
        let directions = [P2(1, 0), P2(0, -1), P2(-1, 0), P2(0, 1)]
        func point(_ v: P2, _ y: Float) -> V3 {
            bay.point(v.x * bay.half, v.y * bay.half, y - 0.35)
        }
        func array(_ a: V3, _ b: V3, _ c: V3) {
            if panels {
                let centre = (a + b + c) / 3
                func inset(_ p: V3) -> V3 { centre + (p - centre) * 0.926 + V3(0, 0.06, 0) }
                tri(inset(a), inset(b), inset(c))
            } else { tri(a, b, c); tri(c, b, a) }
        }
        for i in directions.indices {
            let a = directions[i], b = directions[(i + 1) % 4]
            let left = point(a, bay.eave), right = point(b, bay.eave)
            let corner = point(a + b, bay.eave), midpoint = (left + right) / 2
            let highA = point(a, bay.lip), highB = point(b, bay.lip)
            array(left, corner, midpoint)
            array(midpoint, corner, right)
            if !panels {
                quad(left, right, highB, highA)
                quad(highA, highB, right, left)
            }
            array(highA, highB, point(.zero, bay.peak))
        }
    }

    // Raised diamond roofs seen from the plaza and the rooftop exhibition
    // area. Use a shared grid for the double curvature and the recessed band.
    static func westCap(_ bay:WestBay, builder:(Mat)->MeshBuilder) {
        let sheet = builder(.roof), rim = builder(.wallPanel)
        let shadow = builder(.darkGlass), frame = builder(.shellMetal)
        let count = 32
        func coord(_ i:Int)->Float { Float(i)*2/Float(count)-1 }
        for i in 0..<count {
            let a = coord(i), b = coord(i+1)
            for j in 0..<count {
                let c = coord(j), d = coord(j+1)
                let p = bay.skin(a,c), q = bay.skin(b,c)
                let r = bay.skin(b,d), s = bay.skin(a,d)
                sheet.quad(p,s,r,q)
                if i%2 == 0 {
                    frame.beam(p,s,width:0.045,height:0.045)
                }
            }
        }
        for face in 0..<4 {
            func edge(_ t:Float,_ inset:Float=0,_ drop:Float=0)->V3 {
                let uv:P2
                switch face {
                case 0: uv = P2(1,t)
                case 1: uv = P2(-t,1)
                case 2: uv = P2(-1,-t)
                default: uv = P2(t,-1)
                }
                let p = bay.skin(uv.x,uv.y)
                let center = V3(bay.x,p.y,bay.z)
                return p+(center-p)*(inset/15.556)-V3(0,drop,0)
            }
            // A sloped apron fills each corner of the square bay. Its outer
            // edges meet the adjoining bays at the continuous eave line.
            let mid = edge(0)
            let corner = bay.point(2*(mid.x-bay.x),2*(mid.z-bay.z),WestBay.eave)
            for i in 0..<count {
                let a = coord(i), b = coord(i+1)
                let p = edge(a), q = edge(b)
                let l = edge(a,0.44,1.55), r = edge(b,0.44,1.55)
                let toe = edge(a,0.44,0.34), next = edge(b,0.44,0.34)
                rim.quad(p,q,edge(b,0,0.34),edge(a,0,0.34))
                frame.quad(edge(a,0,0.34),edge(b,0,0.34),next,toe)
                shadow.quad(toe,next,r,l)
                sheet.tri(l,r,corner)
                rim.beam(l,r,width:0.46,height:0.14)
                // The fins project out from the dark recess under the lip.
                let h = edge(a,0.17,0.34)
                frame.quad(h,toe,l,edge(a,0.17,1.55))
                frame.beam(l,h,width:0.085,height:0.06)
                if i%4 == 0 { frame.beam(l,corner,width:0.07,height:0.08) }
            }
            let foot = edge(-1,0.44,1.55)
            let end = edge(-1)
            sheet.tri(foot,corner,bay.point(end.x-bay.x,end.z-bay.z,WestBay.eave))
            let other = edge(1)
            sheet.tri(edge(1,0.44,1.55),bay.point(other.x-bay.x,other.z-bay.z,WestBay.eave),corner)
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

    func entranceGlazing() {
        let frames = EntranceRoof.frames
        let front = frames[0]
        tri(front.point(-1,0),front.point(1,0),front.point(1,1))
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

    func geometry() -> SCNGeometry {
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [
            SCNGeometrySource(vertices: positions),
            SCNGeometrySource(normals: normals),
            SCNGeometrySource(textureCoordinates: uvs)
        ], elements: [element])
    }
}
