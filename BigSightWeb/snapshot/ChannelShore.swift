import Foundation
import simd

extension World {
    // GSI seamless photograph, zoom 18. Match the north-east corner of
    // the freight apron and the two bank lines to buildSite's ground.
    // All geometry here is scenery beyond the visitor route.
    func addChannelShore() {
        // A narrow coping catches light above the dark strip at water level.
        // The two quay lines differ by a few metres over the length of the pier.
        func quay(_ a: P2, _ b: P2) {
            let d = simd_normalize(b-a)
            let inland = P2(-d.y,d.x)
            func strip(_ lo: Float, _ hi: Float, _ y0: Float, _ y1: Float, _ m: Mat) {
                prism([a+inland*lo,b+inland*lo,b+inland*hi,a+inland*hi],y0,y1,m,solid:false)
            }
            strip(-0.20,0.15,-0.60,0.28,.dark)
            strip(-0.28,0.72,0.28,0.64,.concrete)
            strip(-0.33,0.78,0.64,0.77,.rescueWhite)
            let count = Int(simd_distance(a,b)/12)
            for i in 0..<count {
                let q = a+d*(6+12*Float(i))
                let p = q-inland*0.35
                box(p.x-0.14,p.x+0.14,-0.46,0.56,p.y-0.14,p.y+0.14,.dark,solid:false)
            }
        }
        quay(P2(-151,-110),P2(-660,-110))
        quay(P2(-797,-9.90),P2(-448,-12))
        quay(P2(-448,-12),P2(-452,559))
        // The bank path widens into a pale landing in front of the lawn.
        overlay(Poly.rect(-658,-160,-113.1,-110.72),.path,y:0.08,t:0.035)
        overlay(Poly.rect(-300,-227,-115.35,-113.1),.path,y:0.08,t:0.035)
        // The promenade photographs show an unbroken belt of dark pines on this
        // bank. Fill the pre-existing 9 m forest grid without covering
        // the open lawn or the two converging footpaths.
        func grove(_ x0: Float, _ x1: Float, _ z: Float, _ spread: Float) {
            for (i,x) in stride(from:x0,through:x1,by:3.4).enumerated() {
                let q = P2(x+0.56*sin(x*2.3),z+spread*cos(x*1.8))
                if trees.contains(where:{ simd_distance_squared($0,q)<5 }) { continue }
                evergreens.append((V3(q.x,0,q.y),3.0+0.4*sin(x*1.3),i%3==2 ? 6.4 : 9.4+0.9*sin(x)))
            }
        }
        grove(-463,-438,-117.8,1.6)
        grove(-430,-396,-117.1,1.2)
        grove(-370,-321,-117.8,1.4)
        grove(-424,-373,-143,2.3)
        grove(-236,-166,-120.1,2.2)
        grove(-238,-190,-133,3)
        grove(-324,-294,-120.5,2.2)
        grove(-326,-296,-134,3)
        grove(-398,-374,-131,3)
        grove(-530,-518,-131.7,1.7)

        // The two mapped road decks are at 6 m. Cap the running surfaces
        // and add the dark longitudinal girders.
        for (a,b) in [(P2(-502.4,-110.6),P2(-568.1,-6.6)),
                      (P2(-484.3,-110.6),P2(-548.6,-8.7))] {
            let v = simd_normalize(b-a)
            let side = P2(v.y,-v.x)
            func span(_ offset: Float, _ width: Float, _ base: Float, _ height: Float, _ m: Mat) {
                let u = a+offset*side-v*2.75
                let w = b+offset*side+v*2.75
                beams.append(Beam(p0:V3(u.x,base,u.y),p1:V3(w.x,base,w.y),
                                  width:width,height:height,mat:m))
            }
            span(0,10.8,6.0,0.07,.asphalt)
            for sign:Float in [-1,1] {
                span(sign*4.68,0.62,3.16,1.64,.guideway)
                span(sign*5.26,0.46,6.0,1.02,.concrete)
                span(sign*4.73,0.16,6.07,0.01,.rescueWhite)
            }
            for q in [a,b] {
                prism([q-side*5.4-v,q+side*5.4-v,q+side*5.4+v,q-side*5.4+v],
                      -0.5,4.8,.concrete,solid:false)
            }
        }
        // Freight apron. The aerial view shows a short transverse bank
        // at the water, then lines of trailers separated by circulation aisles.
        overlay(Poly.rect(-533,-449.6,-11.1,100),.lotAsphalt,y:0.01,t:0.02)
        let paint: [Mat] = [.wallPanel,.steel,.khaki,.whiteAuto,.teal,.whiteAuto,.red,.concrete]
        func trailer(_ x:Float,_ z:Float,_ index:Int,_ transverse:Bool) {
            let dx:Float = transverse ? 1.22 : 6.04
            let dz:Float = transverse ? 6.04 : 1.22
            box(x-dx,x+dx,0.94,3.57,z-dz,z+dz,paint[index%paint.count],solid:false)
            box(x-dx,x+dx,3.57,3.66,z-dz,z+dz,.steel,solid:false)
            for ratio:Float in [-0.72,0.72] {
                let u = transverse ? x : x+ratio*dx
                let v = transverse ? z+ratio*dz : z
                box(u-0.65,u+0.65,0.03,0.94,v-0.65,v+0.65,.dark,solid:false)
            }
        }
        for i in 0..<7 {
            trailer(-501+Float(i)*3.32,-3.1,i,true)
        }
        for (row,x) in [Float(-497),-483,-468].enumerated() {
            for i in 0..<26 where (i*13+row*7)%17>3 {
                trailer(x,Float(i)*3.34+19.5,i*3+row*5,false)
            }
        }
        grove(-697,-602,-6.3,1.2)
    }
}
