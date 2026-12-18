import Foundation
import simd

extension World {
    // TPTC Ariake West Pier Park, promenade photograph (img_slider5.JPG).
    // The dry banks and their tripod supports stop at the diagonal paths.
    // Coordinates follow the park beds in pierPark(), in world metres.
    func addPierPlanting() {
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
}
