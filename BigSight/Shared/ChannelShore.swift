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
        eastHarbor()
        aomiLanding()
        portDistrict()
    }
}

private struct Quay {
    let origin, along, back: P2

    init(_ a: P2, _ b: P2) {
        origin = a
        along = simd_normalize(b-a)
        back = P2(along.y,-along.x)
    }
    func point(_ u: Float, _ v: Float) -> P2 { origin + along*u + back*v }
    func rect(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> [P2] {
        [point(a,c),point(b,c),point(b,d),point(a,d)]
    }
}

extension World {
    private func freightShed(_ q: Quay, _ width: Float, _ depth: Float, _ h: Float, _ bays: Int, _ trim: Mat) {
        func part(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ base: Float, _ top: Float, _ m: Mat) {
            prism(q.rect(a,b,c,d),base,top,m,solid:false)
        }
        prism(q.rect(0,width,0,depth),0,h,.wallPanel)
        part(-0.4,width+0.4,-0.45,depth+0.45,h,h+0.7,.southRoofSkin)
        part(-0.2,width+0.2,-0.22,depth+0.22,h-1.4,h,trim)
        part(0,width,-2.4,0,0,1.12,.concrete)
        part(0,width,-5,0,5.8,6.2,.steel)
        if h > 16 {
            for base in stride(from:Float(11.6),to:h-2.2,by:5.14) {
                part(-0.13,width+0.13,-0.14,depth+0.14,base,base+1.64,.darkGlass)
                part(-0.21,width+0.21,-0.21,depth+0.21,base-0.27,base,.steel)
            }
        }
        let dx = width/Float(bays)
        for i in 0..<bays {
            let u = dx*(Float(i)+0.5)
            part(u-2.4,u+2.4,-0.18,0,1.12,5.4,.dark)
            part(u-2.1,u+2.1,-0.22,-0.18,1.12,5.2,i%5==1 ? .darkGlass : .shutter)
            part(u-3.5,u+3.5,-0.16,0,7.6,9.4,.darkGlass)
            if h > 16 { part(u-0.31,u+0.31,-0.23,0,10,h-1.4,.wallPanel) }
            if i%2==0 {
                part(u-1.4,u+1.4,6,depth-6,h+0.7,h+1.15,.canopy)
                part(u-2.4,u+2.4,depth-5,depth-2,h+0.7,h+2.5,.steel)
            }
            if i%4==0 {
                prism(q.rect(u-1.23,u+1.23,-14,-2.5),1,3.95,i%3==0 ? trim : .whiteAuto)
                part(u-1.06,u+1.06,-13.2,-3.2,0,1,.dark)
                prism(q.rect(u-1.21,u+1.21,-16.52,-14.08),0.57,1.92,trim)
                part(u-1.16,u+1.16,-16.46,-14.13,1.92,2.92,.darkGlass)
                part(u-1.19,u+1.19,-16.46,-14.13,2.92,3.22,trim)
                part(u-1.05,u+1.05,-15.95,-14.83,0.02,0.61,.dark)
                part(u-1.14,u+1.14,-16.62,-16.51,0.86,1.18,.canopy)
            }
            if i+1<bays {
                part(u+dx*0.5-0.07,u+dx*0.5+0.07,-17,-2.5,0.042,0.062,.lotStripe)
            }
        }
    }

    private func eastHarbor() {
        let a = P2(951,-241), b = P2(1405,-11)
        let pier = Quay(a,b)
        prism([a,b,P2(1536,-264),P2(1500,-300)],-4,0,.ground)
        let length = simd_distance(a,b)
        func band(_ u: Float, _ end: Float, _ v: Float, _ far: Float, _ base: Float, _ top: Float, _ m: Mat) {
            prism(pier.rect(u,end,v,far),base,top,m,solid:false)
        }
        band(0,length,0,134,0,0.032,.lotAsphalt)
        band(0,length,-0.42,1.1,-0.65,0.48,.concrete)
        band(0,length,-0.51,1.2,0.48,0.65,.rescueWhite)
        for i in 0..<34 {
            let u = Float(i)*15+3
            band(u,u+0.85,-0.88,-0.42,-0.56,0.43,.dark)
            if i%3==0 { band(u,u+2,0,1,0.65,1.08,.safetyYellow) }
        }
        freightShed(Quay(pier.point(18,31),pier.point(247,31)),229,83,36.7,18,.mastBlue)
        freightShed(Quay(pier.point(273,156),pier.point(380,156)),107,59,13.8,10,.teal)
        freightShed(Quay(pier.point(408,148),pier.point(487,148)),79,71,22,7,.steel)
        for i in 0..<6 {
            let u = Float(i%3)*27+315, v = Float(i/3)*31+43
            let h: Float = i==2 ? 15 : 11.8
            let ring = (0..<18).map { n -> P2 in
                let t = Float(n)*Float.pi/9
                return pier.point(u+cos(t)*11,v+sin(t)*11)
            }
            prism(ring,0,h,.canopy)
            prism(ring,h,h+0.55,.steel,solid:false)
            band(u-1.4,u+1.4,v-1.6,v+1.6,h+0.55,h+1.44,.wallPanel)
        }
        for u: Float in [294,419,459] {
            let h: Float = u==419 ? 46 : 33
            band(u,u+3,59,62,0,h-10,.concrete)
            for j in 0..<4 {
                let top = h-Float(j)*2.5
                band(u,u+3,59,62,top-2.5,top,j%2==0 ? .rescueOrange : .canopy)
            }
        }
        band(304,308,-61,0,0.07,1.5,.concrete)
        band(288,329,-63,-58,0.07,1.5,.concrete)
        for u: Float in [289,306,328] { band(u,u+0.8,-62,-61,-0.5,3.4,.steel) }
        let basin = Quay(P2(1723,-43),P2(1284,675))
        let logs = Quay(basin.point(0,942),basin.point(1,942))
        prism(logs.rect(0,944,0,790),-4,0,.ground)
        prism(logs.rect(0,944,-1.5,1),-0.6,0.5,.concrete,solid:false)
        for i in 0..<7 {
            let u = Float(i)*129+24
            let h: Float = [18,22,16,26,12,20,14][i]
            prism(logs.rect(u,u+106,55,170),0,h,.cityConcrete)
            prism(logs.rect(u-1,u+107,54,171),h,h+1.2,.steel,solid:false)
            prism(logs.rect(u,u+106,54,55),4,8,.darkGlass,solid:false)
            for j in 0..<5 {
                let c = u+Float(j)*20
                prism(logs.rect(c,c+8,29,37),0,4.4,j%3==0 ? .teal : .khaki,solid:false)
            }
        }
        for run in 0..<4 {
            let v: Float = [0,186,381,574][run]
            let start = Float(run)*6
            prism(basin.rect(start,878,v,v+1.2),-0.61,0.15,.pierTimber,solid:false)
            for u in stride(from:start,through:878,by:48) {
                prism(basin.rect(u,u+2,v-0.4,v+1.6),-0.6,0.9,.steel,solid:false)
            }
        }
        for u: Float in [0,418,876] {
            prism(basin.rect(u,u+1.2,0,920),-0.62,0.24,.pierTimber,solid:false)
        }
        for i in 0..<9 {
            let u = Float(i%3)*111+41
            let v = Float(i/3)*187+27
            for j in 0..<8 {
                let x = u+Float(j*5%9), z = v+Float(j)*5.2
                prism(basin.rect(x,x+72,z,z+4.6),-0.52,-0.13,j%3==0 ? .khaki : .wood,solid:false)
            }
            prism(basin.rect(u+8,u+12,v-1,v+42),-0.13,0.08,.pierTimber,solid:false)
            prism(basin.rect(u+59,u+63,v-1,v+42),-0.13,0.08,.pierTimber,solid:false)
        }
        for u: Float in [19,826] {
            prism(basin.rect(u,u+29,5,38),-0.48,0.69,.concrete,solid:false)
            prism(basin.rect(u+4,u+24,8,21),0.69,4.85,.wallPanel,solid:false)
            prism(basin.rect(u+3,u+25,7,22),4.85,5.41,.teal,solid:false)
            prism(basin.rect(u+4,u+24,7.9,8),2.66,4.2,.darkGlass,solid:false)
        }
        for (x,z) in [(Float(935),Float(-157)),(1081,-95),(832,113),(-413,309)] {
            let tug = Quay(P2(x,z),P2(x+6,z-13))
            func plate(_ a: Float, _ b: Float, _ d: Float, _ y0: Float, _ y1: Float, _ mat: Mat) {
                prism(tug.rect(a,b,-d,d),y0,y1,mat,solid:false)
            }
            let hull = [tug.point(-11,0),tug.point(-7,3.14),tug.point(9.4,3.14),tug.point(9.4,-3.14),tug.point(-7,-3.14)]
            prism(hull,-0.71,0.46,.mastBlue,solid:false)
            prism(hull,0.46,0.7,.dark,solid:false)
            prism(hull,0.7,0.86,.rescueWhite,solid:false)
            plate(-4.6,5.23,2.44,0.86,2.89,.canopy)
            plate(-3.67,1.42,2.11,2.89,4.08,.darkGlass)
            plate(-4.26,1.86,2.53,4.08,4.26,.canopy)
            plate(-0.39,-0.15,0.13,4.26,7.63,.steel)
            plate(-0.43,-0.12,1.32,6.62,6.82,.canopy)
            plate(3.16,4.36,1,2.89,4.12,.rescueOrange)
            plate(3.16,4.36,1,4.12,4.38,.dark)
            for j in 0..<6 {
                let u = Float(j)*2.92-6.06
                for side: Float in [-1,1] {
                    let v = side*3.06
                    prism(tug.rect(u,u+0.57,v-0.27,v+0.27),-0.23,0.75,.dark,solid:false)
                    prism(tug.rect(u,u+0.082,v-0.068,v+0.068),0.86,1.65,.canopy,solid:false)
                }
            }
            for side: Float in [-1,1] {
                let v = side*3.06
                prism(tug.rect(-6.06,8.62,v-0.038,v+0.038),1.62,1.69,.rescueWhite,solid:false)
            }
            for i in 0..<4 { let u = -3.27+Float(i)*1.37; plate(u,u+0.072,2.16,2.89,4.13,.rescueWhite) }
        }
        for (x,z) in [(Float(996),Float(289)),(1073,611),(1292,815)] {
            let q = Quay(P2(x,z),P2(x-12,z+20))
            let hull = [q.point(-19,0),q.point(-12,4.1),q.point(17,4.1),q.point(17,-4.1),q.point(-12,-4.1)]
            prism(hull,-0.62,0.22,.red,solid:false)
            prism(hull,0.22,1.42,.dark,solid:false)
            prism(q.rect(-3,7,-3,3),1.42,4.2,.canopy,solid:false)
            prism(q.rect(-3.25,3,-3.2,3.2),4.2,5.72,.darkGlass,solid:false)
            prism(q.rect(-3.62,3.4,-3.5,3.5),5.72,6.14,.rescueWhite,solid:false)
            prism(q.rect(1,1.28,-0.2,0.2),6.14,10,.steel,solid:false)
            prism(q.rect(8,10,-1.6,1.6),1.42,5.2,.rescueOrange,solid:false)
        }
    }

    private func portDistrict() {
        func apron(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float) {
            overlay(Poly.rect(x0,x1,z0,z1),.lotAsphalt,y:0.014,t:0.022)
        }
        apron(859,1351,-509,-346)
        for i in 0..<7 {
            let x = 1117+Float(i)*29
            let z = -309+Float(i)*6.2
            let h = 12+Float((i*7)%5)*2.4
            box(x,x+24,0,h,z-34,z,.cityConcrete)
            box(x-0.25,x+24.25,h,h+0.7,z-34.4,z+0.4,.southRoofSkin,solid:false)
            box(x+2,x+20,h+0.7,h+3,z-29,z-25,.steel,solid:false)
        }
        let site = Quay(P2(756,-315),P2(793,-470))
        prism(site.rect(0,157,0,32),0,11.7,.cityConcrete)
        prism(site.rect(-0.5,158,-0.4,32.4),11.7,12.5,.canopy,solid:false)
        for i in 0..<16 {
            let u = Float(i)*9.6
            prism(site.rect(u,u+3.8,2,27),12.5,13.2,.steel,solid:false)
            let p = site.point(u,39)
            evergreens.append((V3(p.x,0,p.y),3.35,5.3+sin(u)))
        }
        apron(193,504,181,353)
        freightShed(Quay(P2(486.9,254.6),P2(337.3,210.9)),155.85,91.36,21.6,14,.steel)
        freightShed(Quay(P2(297.1,406.2),P2(432.5,445.2)),140.9,91.48,20.3,12,.mastBlue)
        freightShed(Quay(P2(311.6,208.1),P2(197.3,207.7)),114.3,45.55,19.4,11,.teal)
        freightShed(Quay(P2(219.7,348.2),P2(289.9,348.5)),70.22,94.9,19.4,6,.teal)
        for i in 0..<37 {
            let x = 202+Float(i)*8.12
            let z = 182+Float(i)*0.095
            if x>325 && x<345 || x>428 && x<443 { continue }
            if i%6==0 {
                box(x-0.11,x+0.11,0,8.28,z-0.11,z+0.11,.steel)
                box(x-0.45,x+0.45,8.25,8.48,z-2.7,z+0.16,.steel,solid:false)
                box(x-0.4,x+0.4,8.19,8.25,z-2.62,z-1.81,.light,solid:false)
            } else {
                box(x-3.6,x+3.6,0.05,0.24,z-1.6,z+1.6,.concrete,solid:false)
                box(x-3.49,x+3.49,0.24,0.44,z-1.46,z+1.46,.clippedHedge,solid:false)
                evergreens.append((V3(x,0,z),3.15+cos(x)*0.35,5.85+sin(x)))
            }
        }
        for i in 0..<31 {
            let x = 187+Float(i)*10
            ribbons.append(Ribbon(line:[P2(x,170.37+0.017*(x-186)),P2(x+4,170.44+0.017*(x-186))],
                                  width:0.17,y:0.079,thickness:0,mat:.lotStripe))
        }
        apron(-550,-464,554,877)
        freightShed(Quay(P2(-536,645),P2(-536,760)),115,62,19.2,10,.mastBlue)
        freightShed(Quay(P2(-536,783),P2(-536,864)),81,63,13.8,7,.red)
        freightShed(Quay(P2(-534,558),P2(-534,627)),69,54,12.7,6,.teal)
        apron(-133,2,780,893)
        freightShed(Quay(P2(-107,862),P2(-3,862)),104,60,15.5,10,.steel)
        for coast in [[P2(-448,-12),P2(-452,559),P2(-446,947)],
                      [P2(552,194),P2(521,302),P2(394,737),P2(-130,977)],
                      [P2(-147,961),P2(-148,586),P2(-140,450)]] {
            for (a,b) in zip(coast,coast.dropFirst()) {
                let q = Quay(a,b), length = simd_distance(a,b)
                prism(q.rect(0,length,-0.66,0.66),-0.65,0.44,.concrete,solid:false)
                prism(q.rect(0,length,-0.68,0.68),0.44,0.59,.rescueWhite,solid:false)
                for i in 0..<Int(length/16) {
                    let v = 16*Float(i)+4
                    prism(q.rect(v,v+0.77,-1,1),-0.46,0.47,.dark,solid:false)
                    prism(q.rect(v,v+1.35,-0.58,0.58),0.59,0.96,.safetyYellow,solid:false)
                }
            }
        }
    }

    private func aomiLanding() {
        aomiArena()
        overlay(Poly.rect(-1223,-965,-578,-426),.lotAsphalt,y:0.01,t:0.024)
        for x: Float in [-1223,-968] {
            overlay(Poly.rect(x-2.2,x+2.2,-584,-416),.walkBrick,y:0.042,t:0.028)
            for i in 0..<17 {
                let z = -577+Float(i)*9.6
                evergreens.append((V3(x+3.5,0,z),2.7+cos(z)*0.4,6.8+sin(z)))
            }
        }
        for j in 0..<5 {
            let z = -566+Float(j)*28
            for i in 0...53 {
                let x = -1207+Float(i)*4.1
                box(x-0.06,x+0.06,0.043,0.057,z,z+11.6,.lotStripe,solid:false)
                if i%17==0 && j%2==1 {
                    layoverBus(x+2.05,z+0.53,"回送",i%2==0 ? .red : .teal)
                }
            }
        }
        overlay(Poly.rect(-1499,-1160,-405,-365),.promenadeBrick,y:0.04,t:0.024)
        for z: Float in [-411,-359] {
            overlay(Poly.rect(-1498,-966,z-6,z+6),.gardenLawn,y:0.015,t:0.023)
            for i in 0..<45 where i != 12 && i != 28 {
                let x = -1486+Float(i)*11.4
                evergreens.append((V3(x,0,z+sin(x)*1.4),3.4+0.7*sin(x),6.8+cos(x)*1.2))
                if i%2==0 { evergreens.append((V3(x+4,0,z+3*cos(x)),2.2,2.8+cos(x))) }
            }
        }
        for z: Float in [-398,-372] {
            for i in 0..<14 {
                let x = -1472+Float(i)*23
                box(x-0.12,x+0.12,0,5.9,z-0.12,z+0.12,.yumePost)
                box(x-0.34,x+0.34,5.8,6.44,z-0.34,z+0.34,.light,solid:false)
                box(x-0.37,x+0.37,6.44,6.56,z-0.37,z+0.37,.yumePost,solid:false)
                box(x+4,x+9.8,0.05,0.44,z-0.65,z+0.65,.concrete)
                box(x+3.88,x+9.92,0.44,0.57,z-0.76,z+0.76,.planterSlat,solid:false)
            }
        }
        for x: Float in [-1198,-1182,-1166] {
            overlay(Poly.rect(x-6,x+6,-365,-310),.walkBrick,y:0.056,t:0.017)
        }
        overlay(Poly.rect(-1193,-1105,-310,-187),.promenadeStone,y:0.055,t:0.02)
        overlay(Poly.rect(-1251,-908,-132,-111),.gardenLawn,y:0.035,t:0.027)
        for i in 0..<36 {
            let x = -1248+Float(i)*9.48
            box(x,x+9.48,-0.69,0.45,-110.77,-109.96,.concrete,solid:false)
            box(x,x+9.48,0.45,0.62,-110.84,-109.89,.wallPanel,solid:false)
            evergreens.append((V3(x,0,-127+sin(x)*0.87),2.77,5.8+cos(x)))
        }
        ribbons.append(Ribbon(line:[P2(-1250,-116),P2(-1170,-116),P2(-1108,-121),P2(-1041,-116),P2(-909,-116)],
                              width:4.6,y:0.079,thickness:0,mat:.walkBrick))
        for z: Float in [-407.2,-362.8] {
            box(-1167.3,-1167.1,0,3.2,z-0.14,z+0.14,.yumePost)
            box(-1167.1,-1166.92,1.28,3.14,z-2.4,z+2.4,.mastBlue,solid:false)
            sign("東京テレポート駅", -1166.88,2.24,z,yaw:.pi/2,width:4.56,height:0.73)
            sign("夢の大橋", -1167.34,2.59,z,yaw:-.pi/2,width:3.46,height:0.57)
            sign("東京ビッグサイト", -1167.34,1.82,z,yaw:-.pi/2,width:4.16,height:0.47)
        }
    }

    private func aomiArena() {
        let x: Float = -1041.5, z: Float = -230.2
        func shell(_ rx: Float, _ rz: Float) -> [P2] {
            func power(_ v: Float) -> Float { copysign(pow(abs(v),0.85),v) }
            return (0..<64).map { i in
                let a = Float(i)*Float.pi/32
                return P2(x+rx*power(cos(a)),z+rz*power(sin(a)))
            }
        }
        let lobby = shell(49.7,58.5), drum = shell(52.4,61.4)
        prism(lobby,0,10.5,.parkPane)
        prism(drum,10.5,12.1,.steel,solid:false)
        prism(drum,12.1,17.8,.parkPane,solid:false)
        prism(drum,17.8,21.4,.dark,solid:false)
        prism(drum,21.4,30.88,.wallPanel,solid:false)
        for i in drum.indices {
            let q = drum[i], p = lobby[i]
            box(p.x-0.14,p.x+0.14,0,10.5,p.y-0.14,p.y+0.14,.bridgeMetal,solid:false)
            box(q.x-0.11,q.x+0.11,12.1,17.8,q.y-0.11,q.y+0.11,.steel,solid:false)
            box(q.x-0.19,q.x+0.19,21.4,30.88,q.y-0.19,q.y+0.19,.concrete,solid:false)
        }
        prism(shell(57.8,67.6),30.88,31.56,.cedar,solid:false)
        prism(shell(57.9,67.7),31.56,32.62,.steel,solid:false)
        prism(shell(54.5,64.2),32.62,34.36,.southRoofSkin,solid:false)
        for i in -8...8 {
            let u = Float(i)*4.8
            let extent = sqrt(1-u*u/(51*51))*52
            box(x+u-1.8,x+u+1.8,34.36,34.72,z-extent,z+extent,.parkPane,solid:false)
        }
        box(-1145,-1084,0,8.8,-295,-173,.concrete)
        box(-1145.18,-1144.9,2.2,7.6,-290,-180,.parkPane,solid:false)
        box(-1146,-1087,8.8,9.4,-296,-172,.southRoofSkin,solid:false)
        box(-1136,-1106,9.4,9.67,-227,-184,.gardenLawn,solid:false)
        box(-1146,-1129,0,13.75,-282,-233,.wallPanel)
        box(-1146.2,-1128.8,13.75,14.22,-282.2,-232.8,.steel,solid:false)
        box(-1146.4,-1146.2,9.86,12.3,-275,-240,.dark,solid:false)
        sign("TOYOTA ARENA TOKYO",-1146.45,11.1,-257.5,yaw:-.pi/2,width:29.3,height:1.76)
        let apron = shell(52.76,61.76)
        prism(apron,10.03,10.57,.dark,solid:false)
        prism(apron,12.03,12.26,.canopy,solid:false)
        prism(apron,14.95,15.12,.steel,solid:false)
        prism(apron,17.76,18.12,.bridgeMetal,solid:false)
        prism(apron,21.25,21.57,.steel,solid:false)
        prism(shell(52.82,61.82),28,30.93,.dark,solid:false)
        let eaves = shell(57.82,67.62)
        for i in drum.indices {
            let j = (i+1)%drum.count, p = lobby[i], n = lobby[j]
            let q = drum[i], end = drum[j], v = eaves[i]
            let m = (p+n)/2
            box(m.x-0.075,m.x+0.075,0,10.1,m.y-0.075,m.y+0.075,.dark,solid:false)
            let b = (q+end)/2
            box(b.x-0.064,b.x+0.064,12.21,17.76,b.y-0.064,b.y+0.064,.steel,solid:false)
            beams.append(Beam(p0:V3(p.x,5.9,p.y),p1:V3(n.x,5.9,n.y),width:0.24,height:0.14,mat:.bridgeMetal))
            beams.append(Beam(p0:V3(p.x,3.46,p.y),p1:V3(n.x,3.46,n.y),width:0.16,height:0.19,mat:.bridgeMetal))
            beams.append(Beam(p0:V3(q.x,30.81,q.y),p1:V3(v.x,30.81,v.y),width:0.093,height:0.13,mat:.dark))
            if i%4 == 0 {
                box(q.x-0.73,q.x+0.73,0,27.96,q.y-0.73,q.y+0.73,.wallPanel,solid:false)
            }
        }
        for (text,offset,w) in [("TOYOTA",Float(15.5),Float(14.7)),("ARENA",0,13.6),("TOKYO",-15.5,14.7)] {
            let a = offset/79.5, v = z-63.05+offset*offset/159
            let dir = P2(cos(a),sin(a)), q = P2(x+offset,v)
            let section = Quay(q-dir*w*0.54,q+dir*w*0.54)
            prism(section.rect(0,w*1.08,-2.1,0),27.94,30.86,.dark,solid:false)
            sign(text,q.x+0.1*sin(a),29.41,v-0.1*cos(a),yaw:.pi-a,width:w,height:2.39)
        }
        for i in 0..<5 {
            let a = -1053+Float(i)*4.59
            box(a,a+4.22,0.05,3.56,-289.29,-286.5,.parkPane)
            box(a-0.078,a+4.32,3.56,3.82,-289.51,-286.4,.dark,solid:false)
            for b: Float in [0.07,2.13,4.16] { box(a+b-0.055,a+b+0.055,0,3.56,-289.45,-289.26,.dark,solid:false) }
            box(a,a+4.22,1.2,1.29,-289.41,-289.34,.canopy,solid:false)
        }
        box(-1056,-1027.6,4.61,4.99,-294.2,-286.6,.dark,solid:false)
        box(-1055,-1028,4.54,4.62,-293.82,-293.55,.light,solid:false)
        sign("TOYOTA GATE",x,4.82,-294.24,yaw:.pi,width:4.62,height:0.34)
        overlay(Poly.rect(-1146,-968,-332,-281),.promenadeStone,y:0.052,t:0.027)
        for i in 0...38 {
            let a = -1143+Float(i)*4.46
            box(a,a+0.051,0.079,0.086,-331,-293,.steel,solid:false)
        }
        for a: Float in [-1119,-1097,-1074,-1009,-986] {
            for v: Float in [-322,-305] {
                box(a-6.1,a+6.1,0.072,0.48,v-2.36,v+2.36,.concrete)
                box(a-5.94,a+5.94,0.48,0.83,v-2.22,v+2.22,.clippedHedge,solid:false)
                for s: Float in [-1,1] {
                    box(a-4.82,a+4.82,0.41,0.57,v+s*2.63-0.34,v+s*2.63+0.34,.planterSlat,solid:false)
                    evergreens.append((V3(a+s*3.37,0.78,v),3.06,6.4+cos(a)))
                }
            }
        }
        for i in 0..<7 {
            let u = -1051+Float(i)*3.3
            box(u-0.085,u+0.085,0,0.96,-317.85,-317.68,.dark)
            box(u-0.086,u+0.086,0.77,0.84,-317.86,-317.67,.canopy,solid:false)
        }
        for v: Float in [-217,-289] {
            box(-1167,-1144,0.05,0.39,v-5.01,v+5.01,.concrete)
            box(-1166.7,-1144,0.39,0.58,v-4.75,v+4.75,.gardenLawn,solid:false)
            for i in 0..<4 { evergreens.append((V3(-1163+Float(i)*5.52,0.46,v+sin(v+Float(i))),3.1,6.24)) }
        }
        for v in stride(from:Float(-288),to:-178,by:3.92) {
            box(-1145.42,-1145.17,0,8.82,v-0.085,v+0.085,.steel,solid:false)
            if v < -231 && v > -283 { box(-1146.18,-1145.96,0.27,7.5,v-0.83,v+0.83,.parkPane,solid:false) }
        }
        for i in 0..<14 {
            let u = -1138+Float(i)*11.65
            evergreens.append((V3(u,0,-156+cos(u)*0.95),2.75,5.86+sin(u)))
        }
    }
}
