import Foundation
import simd

extension World {
    // TPTC Ariake West Pier Park, promenade photographs (img_slider3 and 5)
    // and the 2019 Commons view from the south end. Dry banks rise from the
    // promenade under a continuous belt of evergreens. The southern end has
    // young trees on tripods. Bank heights are estimates from eye level.
    func addPierPlanting() {
        southQuayHedges()
        southQuaySaplings()
        southQuayVerge()
        let edge: Float = -132.6
        func width(_ z: Float) -> Float {
            if z < 201 { return 9.5 * (201 - z) / 77 }
            return 9 - 5.8 * (z - 255) / 113
        }
        let profile: [(Float,Float)] = [(0.02,0.02),(0.16,0.34),(0.36,0.82),(0.56,1),(0.76,0.76),(0.96,0.03)]
        func crest(_ z:Float,_ start:Float,_ end:Float) -> Float {
            let taper = min(1,min(z-start,end-z)/4)
            return min(1.45+0.12*sin(z*0.41),width(z)*0.21)*taper*taper*(3-2*taper)
        }
        func ground(_ t:Float,_ z:Float,_ start:Float,_ end:Float) -> V3 {
            let i = min(profile.count-2,profile.lastIndex { $0.0<=t } ?? 0)
            let (a,b) = (profile[i],profile[i+1])
            let h = a.1+(b.1-a.1)*max(0,min(1,(t-a.0)/(b.0-a.0)))
            return V3(edge+width(z)*t,0.236+h*crest(z,start,end)+0.03*sin(z*2.1+t*9)*h,z)
        }

        for (start,end) in [(Float(124),Float(199)),(255,368)] {
            box(edge-0.012,edge+0.125,0.2,0.264,start,end,.concrete,solid:false)
            let young:Float = 345
            var shoulder:[P2] = [], back:[P2] = []
            for z in stride(from:start,to:end,by:1) {
                for i in 0..<profile.count-1 {
                    let (t,u) = (profile[i].0,profile[i+1].0)
                    let grass = i>2
                    bridgeFaces.append((ground(t,z,start,end),ground(t,z+1,start,end),
                                        ground(u,z+1,start,end),ground(u,z,start,end),grass ? .gardenLawn : .leafLitter))
                }
                // Low strappy clumps break up the litter beside the kerb.
                if Int(z)%4 != 1 || width(z)<2 { continue }
                let root = ground(0.12+0.05*sin(z*2.4),z+0.4,start,end), size = 0.24+0.07*sin(z*1.37)
                for j in 0..<7 {
                    let angle = Float(j)*2.4+z
                    let blade = V3(cos(angle),0,sin(angle)), side = V3(-blade.z,0,blade.x)*0.042
                    let mid = root+blade*(size*0.42)+V3(0,size*0.64,0)
                    let tip = root+blade*size+V3(0,size*(0.67+0.32*cos(angle*4)),0)
                    bridgeFaces.append((root,mid+side,tip,mid-side,j%3 == 0 ? .plazaLeaf : .palmShade))
                }
            }
            for z in stride(from:start+3,through:end-3,by:2) where width(z)>2.2 {
                shoulder.append(P2(edge+width(z)*0.3,z))
                back.append(P2(edge+width(z)*0.8,z))
            }
            for i in 1..<shoulder.count {
                solids.append(Solid(pts:[shoulder[i-1],back[i-1],back[i],shoulder[i]],y0:0,y1:1.6))
            }
            var n = 0
            for z in stride(from:start+3.4,through:end-3,by:2.35) {
                n += 1
                let w = width(z), room = w*0.5
                if w<2.6 { continue }
                if z>young {
                    if n%2==0 { stakedTree(ground(0.55,z,start,end)) }
                    continue
                }
                let spread = min(1.9,room*0.72)*(0.92+0.1*sin(z*3.1))
                evergreens.append((ground(0.58+0.06*sin(z*1.7),z,start,end)-V3(0,0.05,0),spread,3.55+0.55*sin(z*1.13)))
                if w>5 && n%2==0 {
                    let low = n%4==0
                    evergreens.append((ground(0.32+0.04*cos(z),z+0.8,start,end)-V3(0,0.05,0),
                                       low ? 0.82 : 1.2,low ? 1.25 : 2.75))
                }
            }
        }
        // The landward strip screens the pier road below the 2F glazing.
        for (start,end) in [(Float(135),Float(205)),(266,365)] {
            for (i,z) in stride(from:start,through:end,by:3.1).enumerated() {
                evergreens.append((V3(-119.32,0.21,z),i%3==1 ? 0.84 : 1.05,i%3==1 ? 1.5 : 3.1+0.35*sin(z)))
            }
        }
    }

    // Three raking poles meet at a lashing around a slender trunk.
    private func stakedTree(_ root:V3) {
        plazaTrees.append(root)
        let collar = root+V3(0,1.95+0.09*sin(root.z),0)
        for j in 0..<3 {
            let a = Float.pi+Float(j)*2*Float.pi/3+0.15*sin(root.z)
            let leg = V3(cos(a),0,sin(a))
            beams.append(Beam(p0:root+leg*0.92-V3(0,0.18,0),p1:collar-leg*0.16+V3(0,0.5,0),width:0.07,height:0.07,mat:.pierTimber))
        }
        beams.append(Beam(p0:collar-V3(0.09,0,0),p1:collar+V3(0.09,0,0),width:0.16,height:0.08,mat:.dark))
    }

    // photo-south-parking.jpg carries the clipped hedge round to the ramp
    // foot, with loose grass along the top of the masonry wall.
    private func southQuayVerge() {
        box(-107.7,-95.4,0,0.19,433.92,435.52,.concrete)
        quayHedge(434.72,-107.62,-95.5,0.86,1.4,along:false)
        for i in 0..<116 {
            let z = 407.4+Float(i)*0.282
            let root = V3(-120.12+0.1*sin(Float(i)*2.7),0.07,z), size = 0.42+0.2*sin(Float(i)*1.9)
            for j in 0..<6 {
                let angle = Float(j)*2.4+z*3
                let blade = V3(cos(angle),0,sin(angle)), side = V3(-blade.z,0,blade.x)*0.03
                let tip = root+blade*size*0.45+V3(0,size*(0.95+0.3*cos(angle*4)),0)
                let mid = root+blade*size*0.16+V3(0,size*0.6,0)
                bridgeFaces.append((root,mid+side,tip,mid-side,j%3 == 0 ? .plazaLeaf : .palmShade))
            }
        }
    }

    // A clipped bed with rounded shoulders and an uneven crown.
    func quayHedge(_ line:Float,_ a:Float,_ b:Float,_ h:Float,_ width:Float,along:Bool = true) {
        func at(_ s:Float,_ y:Float,_ t:Float) -> V3 { along ? V3(line+s,y,t) : V3(t,y,line+s) }
        let half = width/2, low:Float = along ? 0.07 : 0.19
        let corners = [at(-half,0,a),at(half,0,a),at(half,0,b),at(-half,0,b)].map { P2($0.x,$0.z) }
        solids.append(Solid(pts:Poly.normalized(corners),y0:0,y1:h))
        let steps = Int(ceil((b-a)/0.24))
        func section(_ i:Int) -> [V3] {
            let t = a+(b-a)*Float(i)/Float(steps), taper = min(1,min(t-a,b-t)*2.2)
            return (-5...5).map { j in
                let u = Float(j)/5, round = pow(max(0,1-pow(abs(u),3.2)),0.6)
                let ripple = 0.035*sin(u*7+t*11)+0.05*sin(t*1.9)
                return at(u*half*(0.9+0.1*taper),low+(h-low+ripple)*round*(0.45+0.55*taper),t)
            }
        }
        var last = section(0)
        for i in 1...steps {
            let next = section(i)
            for j in 0..<10 {
                bridgeFaces.append((last[j],next[j],next[j+1],last[j+1],.clippedHedge))
                let root = (last[j]+next[j+1])*0.5
                for k in 0..<2 {
                    let angle = Float(i*20+j*2+k)*2.4
                    let blade = V3(cos(angle),0,sin(angle)), side = V3(-blade.z,0,blade.x)*0.045
                    let mid = root+blade*0.05+V3(0,0.05,0), tip = root+blade*0.12+V3(0,0.07+0.04*cos(angle*4),0)
                    bridgeFaces.append((root,mid+side,tip,mid-side,(i+j+k)%3 == 0 ? .plazaLeaf : .palmShade))
                }
            }
            last = next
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
