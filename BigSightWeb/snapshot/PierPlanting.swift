import Foundation
import simd

extension World {
    // TPTC Ariake West Pier Park, promenade photograph (img_slider5.JPG).
    // The dry banks and their tripod supports stop at the diagonal paths.
    // Coordinates follow the park beds in pierPark(), in world metres.
    func addPierPlanting() {
        southQuayHedges()
        southQuaySaplings()
        let edge: Float = -132.6
        func width(_ z: Float) -> Float {
            if z < 201 { return 9.5 * (201 - z) / 77 }
            return 9 - 5.8 * (z - 255) / 113
        }

        for (start,end) in [(124,199),(255,368)] {
            // Narrow stone lip. Set the back of the bank into the existing turf.
            box(edge,edge+0.125,0.218,0.264,Float(start),Float(end),.concrete,solid:false)
            func section(_ z: Float) -> (V3,V3,V3) {
                let span = min(width(z)-0.18, 2.28+0.26*sin(0.63*z)+0.14*sin(1.31*z))
                let rise = min(0.27+0.05*cos(0.8*z),span*0.19)
                return (V3(edge+0.12,0.248,z), V3(edge+0.12+span*0.71,0.239+rise,z),
                        V3(edge+0.12+span,0.236,z))
            }
            for i in start..<end {
                let z = Float(i)
                let a = section(z), b = section(z+1)
                bridgeFaces.append((a.0,b.0,b.1,a.1,.palmBark))
                bridgeFaces.append((a.1,b.1,b.2,a.2,.gardenLawn))
                // Irregular clumps of strappy foliage above the earthen slope.
                if i%5 == 0 || width(z+1)<1.1 { continue }
                let t: Float = 0.56+0.24*sin(z*2.36)
                let front = (a.0+b.0)*0.5, ridge = (a.1+b.1)*0.5
                let root = front+(ridge-front)*t-V3(0,0.026,0)
                let size: Float = 0.26+0.09*sin(z*1.37)
                for j in 0..<7 {
                    let angle = Float(j)*2.4+z
                    let blade = V3(cos(angle),0,sin(angle))
                    let side = V3(-blade.z,0,blade.x)*0.042
                    let mid = root+blade*(size*0.42)+V3(0,size*0.64,0)
                    let tip = root+blade*size+V3(0,size*(0.67+0.32*cos(angle*4)),0)
                    let leaf: Mat = j%3 == 0 ? .plazaLeaf : .palmShade
                    bridgeFaces.append((root,mid+side,tip,mid-side,leaf))
                }
            }
        }

        // Fit three raking poles and a lashing around the actual trunk.
        // Exclude narrow ends where a stake could project over the path.
        for (index,p) in trees.enumerated() {
            let z = p.y
            guard (126...196).contains(z) || (257...366).contains(z) else { continue }
            guard p.x>edge+1.15, p.x<edge+width(z)-1.15 else { continue }
            let radius = 0.18*(0.8+Float((index*37)%10)/20)
            let height: Float = 1.73+0.08*sin(z)
            let collar = V3(p.x,height,z)
            for j in 0..<3 {
                let a = Float.pi+Float(j)*2*Float.pi/3+0.15*sin(z)
                let leg = V3(cos(a),0,sin(a))
                let foot = V3(p.x,0.218,z)+leg*1.03
                let top = collar+leg*(radius-0.01)+V3(0,0.055,0)
                beams.append(Beam(p0:foot,p1:top,width:0.073,height:0.073,mat:.pierTimber))
            }
            let ring = radius+0.06
            for j in 0..<8 {
                let a = Float(j)*Float.pi/4, b = Float(j+1)*Float.pi/4
                let u = collar+V3(cos(a),0,sin(a))*ring
                let v = collar+V3(cos(b),0,sin(b))*ring
                beams.append(Beam(p0:u,p1:v,width:0.026,height:0.072,mat:.dark))
            }
        }
    }

    // The low P3 shrubs in photo-south-parking.jpg have rounded shoulders
    // and uneven tips. Dress the existing 0.89 m hedges in buildSite() and
    // southPierFrontage(), staying inside their 1.66 m concrete beds.
    private func southQuayHedges() {
        let beds: [(Float,Float)] = [(409,417),(420,430),(430.09,434.7)]
        let profile: [(x:Float,y:Float,slope:Float)] = [
            (0,0.89,1),(0.29,0.89,0.96),(0.58,0.89,0.74),(0.765,0.78,0.24),(0.70,0.39,0)
        ]
        for (start,end) in beds {
            let steps = Int(ceil((end-start)/0.19))
            func section(_ i: Int) -> [V3] {
                let z = start+(end-start)*Float(i)/Float(steps)
                let taper = i == 0 || i == steps ? Float(0) : min(1,min(z-start,end-z)*3.4)
                let rise: Float = 0.19+0.064*sin(z*2.4)+0.043*cos(z*7.3)
                var row: [V3] = []
                for j in -4...4 {
                    let t = Float(j)
                    let ripple: Float = sin(t*4.6+z*16.2)
                    let point = profile[abs(j)]
                    let y = point.y+taper*(rise*point.slope+0.032*ripple)
                    let side: Float = j<0 ? -1 : 1
                    // Return the skirts into the solid block at the ends
                    // and along the lower edge, leaving no open underside.
                    let spread = min(0.70+0.08*taper,point.x)
                    row.append(V3(-108.6+side*spread+0.018*ripple,y,z))
                }
                return row
            }
            var a = section(0)
            for i in 1...steps {
                let b = section(i)
                for j in 0..<8 {
                    bridgeFaces.append((a[j],b[j],b[j+1],a[j+1],.clippedHedge))
                    // Short sprays follow the crown rather than the flat
                    // block below it. Keep the crossing clear at both ends.
                    if i == 1 || i == steps || j == 0 || j == 7 { continue }
                    let root = (a[j]+b[j+1])*0.5
                    let angle = Float(i*8+j)*2.4
                    let blade = V3(cos(angle),0,sin(angle))
                    let side = V3(-blade.z,0,blade.x)*0.049
                    let mid = root+blade*0.054+V3(0,0.079,0)
                    let tip = root+blade*0.107+V3(0,0.091+0.055*cos(angle*4),0)
                    let leaf: Mat = (i+j)%3 == 0 ? .palmShade : .plazaLeaf
                    bridgeFaces.append((root,mid+side,tip,mid-side,leaf))
                }
                a = b
            }
        }
    }

    // photo-south-parking.jpg: the two slender crowns at x ≈ 686, 800
    // stand about 80 pixels above the hedge. At the existing P3 verge
    // depth the garage-photo camera gives ~28 px/m. Keep the trunks and
    // supports inside the beds at z=420…430 and 430.09…434.70.
    private func southQuaySaplings() {
        for z: Float in [429,434.2] {
            let root = V3(-108.6,0.19,z)
            let height: Float = z < 430 ? 3.64 : 3.48
            func stem(_ start: V3, _ end: V3, _ width: Float, _ mat: Mat = .palmBark) {
                beams.append(Beam(p0:start,p1:end,width:width,height:width,mat:mat))
            }
            let fork = root+V3(0,1.52,0)
            let leader = root+V3(0.038,height,0.055)
            stem(root,fork,0.068)
            stem(fork,leader,0.042)
            for side: Float in [-1,1] {
                let stake = root+V3(side*0.34,0,side*0.22)
                stem(stake,fork+V3(side*0.035,0.11,0),0.041,.pierTimber)
            }
            // Thin lateral shoots with small clusters at their tips.
            for i in 0..<13 {
                let t = Float(i)/13
                let angle = Float(i)*2.4+z
                let out = V3(cos(angle),0,sin(angle))
                let start = fork+(leader-fork)*(0.76*t)
                let tip = start+out*(0.36-0.16*t)+V3(0,0.42+0.22*sin(angle),0)
                stem(start,tip,0.022)
                for j in 0..<9 {
                    let a = angle+Float(j)*2.4
                    let base = tip+(start-tip)*(0.065*Float(j))
                    let side = V3(-sin(a),0,cos(a))*0.038
                    let end = base+V3(cos(a),0.5+0.35*sin(3*a),sin(a))*0.135
                    let mid = (base+end)*0.5+V3(0,0.027,0)
                    bridgeFaces.append((base,mid+side,end,mid-side,j%3 == 0 ? .palmShade : .plazaLeaf))
                }
            }
        }
    }
}
