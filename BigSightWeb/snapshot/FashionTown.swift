import Foundation
import simd

// Registration of the operator's TFT drawings to the walkthrough grid.
// Walls below keep the drawing coordinates so they can be read off the sheets.
enum TFTPlan {
    static let axis = P2(-194.75,-278)
    static let third:Float = 11.05
    static let fourth:Float = 14.6
    static let ninth:Float = 35.3
    static let pitch:Float = 4.15
    static let atrium:[Float] = [-225.8,-162.2,-287.4,-268.5]
    // floormap/img-E1f-01, E2f-01 and E3f-01: 2000 x 1200, north up.
    static func east(_ x:Float,_ y:Float,_ top:Float = 198) -> P2 { P2(-255+(x-575)*0.1416,-338.4+(y-top)*0.1435) }
    // eastside_tft.pdf (9F) at 1414 x 2000. The printed bar gives 30 m = 319 px.
    static func ninth(_ x:Float,_ y:Float) -> P2 { axis+P2(x-706.5,y-1000)*0.094 }
    // evacuation-route-map2f.pdf at 2000 x 1414, west up. 30 m = 405 px.
    static func west(_ x:Float,_ y:Float) -> P2 { P2(-337+(y-375)*0.0741,-278-(x-985)*0.0741) }

    struct Shop {
        let name:String
        let pts:[(Float,Float)]
        let fronts:[Int]
        let kind:Int
        let fascia:Mat
        init(_ name:String,_ pts:[(Float,Float)],_ fronts:[Int],_ kind:Int,_ fascia:Mat) {
            self.name = name; self.pts = pts; self.fronts = fronts; self.kind = kind; self.fascia = fascia
        }
        var outline:[P2] { pts.map { TFTPlan.east($0.0,$0.1) } }
    }
    static func block(_ a:Float,_ b:Float,_ c:Float,_ e:Float) -> [(Float,Float)] { [(a,c),(b,c),(b,e),(a,e)] }

    // Kinds: 0 shelving, 1 tables, 2 counter service.
    static let shops:[Shop] = [
        Shop("丸善",[(1040,316),(1089,316),(1089,238),(1353,238),(1353,336),(1040,336)],[1,5],0,.stationBlue),
        Shop("Can★Do",[(733,238),(912,238),(912,316),(960,316),(960,405),(748,405),(733,390)],[1,3],0,.canopy),
        Shop("薬局ワンザファーマシー",block(685,732,238,373),[2],0,.canopy),
        Shop("TFT内郵便局",[(617,389),(722,389),(722,466),(671,466),(671,581),(617,581)],[4],2,.canopy),
        Shop("翠苑",[(1040,415),(1248,415),(1248,466),(1144,466),(1144,507),(1040,507)],[5],1,.tftCherry),
        Shop("ニルワナム",[(1264,415),(1386,415),(1386,566),(1364,566),(1364,466),(1264,466)],[5,1],1,.harborOak),
        Shop("ミニストップ",block(620,665,658,782),[0],0,.canopy),
        Shop("そじ坊",block(620,665,783,817),[2],1,.harborOak),
        Shop("長寿韓酒房",[(666,752),(710,752),(710,770),(752,770),(752,797),(692,797),(692,817),(666,817)],[4],1,.stationBlue),
        Shop("Tsukiji Shokudo Genchan",[(765,770),(812,770),(812,752),(875,752),(875,797),(765,797)],[4],1,.tftMaple),
        Shop("SUBWAY",[(946,728),(975,728),(993,745),(993,797),(946,797)],[0,3],2,.canopy),
        Shop("ZETTERIA",[(1032,728),(1080,728),(1080,797),(1014,797),(1014,745)],[0,2],2,.canopy),
        Shop("PRONTO",[(1364,680),(1390,680),(1390,823),(1349,823),(1349,782),(1364,782)],[0,1],1,.dark),
        Shop("鮒忠",[(1081,773),(1334,782),(1334,848),(1206,848),(1081,797)],[3],1,.harborOak),
        Shop("自家製麵  杵屋麦丸",block(1014,1080,816,882),[3,0],2,.harborOak),
        Shop("すき家",block(925,993,816,882),[1,0],2,.canopy),
        Shop("ほおずきや",[(815,821),(867,816),(924,816),(924,882),(866,882),(866,973),(751,973),(751,881),(815,881)],[0,1],1,.harborOak),
        Shop("CoCo壱番屋",block(751,814,821,879),[0],1,.canopy)
    ]
    // Grey back-of-house blocks on the 2F sheet.
    static let closed:[[(Float,Float)]] = [
        block(617,684,238,373), block(1040,1320,346,402), block(1333,1386,382,413),
        [(723,390),(748,415),(960,415),(960,507),(766,507),(766,455),(723,455)],
        block(672,753,467,581), block(1145,1248,467,507), block(1264,1363,467,581),
        block(666,752,658,751), block(876,945,728,797), block(1264,1363,658,772),
        [(1081,816),(1204,868),(1204,882),(1081,882)], block(1204,1304,868,973), block(1141,1204,882,973), block(710,752,751,769), block(766,811,752,769), block(1306,1350,868,973),
        block(620,750,829,973)
    ]
    // Closed room and store blocks on the west 2F sheet: x0, x1, y0, y1.
    static let westClosed:[[Float]] = [
        [236,330,459,467],[330,689,459,481],[850,903,459,467],[903,1120,459,481],[1279,1552,459,481],[1552,1737,459,467],[229,237,459,915],
        [330,344,481,497],[330,344,532,913],[330,344,969,1003],[219,330,638,903],[317,330,969,1003],
        [317,388,1003,1024],[416,604,1003,1024],[630,690,1003,1024],
        [662,690,481,577],[662,690,627,768],[662,690,795,831],[662,690,880,908],[662,690,958,1003],
        [690,703,680,735],[703,728,732,736],[728,776,672,681],[728,774,681,727],[728,776,727,754],[818,865,672,754],[865,893,636,700],[776,783,671,675],[808,816,671,675],
        [893,903,481,485],[893,903,510,587],[893,903,635,754],[851,858,466,587],
        [1106,1120,481,587],[1106,1120,637,754],[930,1079,727,754],
        [1120,1157,645,754],[1194,1243,672,754],[1243,1260,727,754],[1157,1195,641,648],[1260,1279,700,754],
        [1279,1293,481,587],[1279,1293,636,754],[1284,1293,781,853],
        [1538,1552,481,503],[1538,1552,528,556],[1538,1589,556,756],[1538,1589,782,870],[1322,1510,814,870],
        [1624,1737,556,718],[1622,1747,718,753],[1647,1747,753,788],[1622,1747,788,823],[1730,1737,481,556],
        [726,773,980,1075],[720,727,897,980],[773,812,908,1030],[765,863,887,907],[852,868,954,1030],
        [1109,1207,887,907],[1159,1227,908,1030],[1105,1121,954,1030],[1121,1264,1030,1064],[1109,1264,1064,1081],[773,831,1030,1070],[773,868,1062,1081]
    ]
    struct Room {
        let name:String, x0:Float, x1:Float, y0:Float, y1:Float
        // Doors are named by wall (n, s, e, w) and drawing coordinate.
        let doors:[(Character,Float)]
        let style:Int
        var lo:P2 { TFTPlan.ninth(x0,y0) }
        var hi:P2 { TFTPlan.ninth(x1,y1) }
        init(_ name:String,_ x0:Float,_ x1:Float,_ y0:Float,_ y1:Float,_ doors:[(Character,Float)],_ style:Int) {
            self.name = name; self.x0 = x0; self.x1 = x1; self.y0 = y0; self.y1 = y1; self.doors = doors; self.style = style
        }
    }
    // Styles: 0 school desks on blue carpet, 1 school desks on grey carpet,
    // 2 hollow square, 3 marble dado, 4 cherry panelling, 5 lounge.
    static let rooms:[Room] = [
        Room("会議室  9-A",72,265,477,596,[("s",157),("s",253)],0),
        Room("研修室  901",367,457,477,596,[("s",409)],0),
        Room("研修室  902",458,560,477,596,[("s",505)],0),
        Room("研修室  904",463,559,653,890,[("n",511)],1),
        Room("研修室  905",560,661,653,890,[("n",607)],1),
        Room("研修室  906",662,854,653,890,[("n",716),("n",806)],1),
        Room("研修室  907",855,950,653,890,[("n",902)],1),
        Room("研修室  908",590,721,1109,1347,[("s",613),("s",697)],1),
        Room("研修室  909",722,854,1109,1347,[("s",812)],1),
        Room("研修室  910",855,950,1109,1222,[("e",1163)],1),
        Room("会議室  9-F",855,950,1223,1347,[("s",908)],2),
        Room("会議室  9-B",168,301,684,771,[("e",727)],3),
        Room("会議室  9-C",168,301,1228,1316,[("e",1272)],4),
        Room("会議室  9-E",1112,1238,1228,1347,[("w",1272)],2),
        Room("講師控室  2",752,787,527,596,[("s",761)],5),
        Room("講師控室  1",788,848,527,596,[("s",797)],5)
    ]
}

extension World {
    private func trim(_ a:Float,_ b:Float,_ h:Float,_ t:Float,_ c:Float,_ e:Float,_ m:Mat) {
        box(a,b,h,t,c,e,m,solid:false)
    }
    private func strut(_ a:V3,_ b:V3,_ w:Float,_ m:Mat = .canopy) {
        beams.append(Beam(p0:a,p1:b,width:w,height:w,mat:m))
    }
    private func board(_ text:String,_ p:P2,_ y:Float,_ yaw:Float,_ width:Float,_ height:Float = 0.42) {
        sign(text,p.x,y,p.y,yaw:yaw,width:width,height:height)
    }
    private func mirrored(_ a:Float,_ b:Float) -> (Float,Float) { (min(a,b),max(a,b)) }
    // u runs away from the atrium's short axis, v away from its long axis.
    private func cell(_ sx:Float,_ sz:Float,_ u0:Float,_ u1:Float,_ v0:Float,_ v1:Float,_ y0:Float,_ y1:Float,_ m:Mat,solid:Bool = true) {
        let x = mirrored(TFTPlan.axis.x+sx*u0,TFTPlan.axis.x+sx*u1), z = mirrored(TFTPlan.axis.y+sz*v0,TFTPlan.axis.y+sz*v1)
        box(x.0,x.1,y0,y1,z.0,z.1,m,solid:solid)
    }
    private func ringLamp(_ x:Float,_ z:Float,_ y:Float,_ half:Float = 0.62) {
        trim(x-half-0.08,x+half+0.08,y-0.012,y,z-half-0.08,z+half+0.08,.steel)
        for s:Float in [-1,1] {
            trim(x-half,x+half,y-0.03,y-0.012,z+s*(half-0.08)-0.08,z+s*(half-0.08)+0.08,.light)
            trim(x+s*(half-0.08)-0.08,x+s*(half-0.08)+0.08,y-0.03,y-0.012,z-half,z+half,.light)
        }
        trim(x-half+0.16,x+half-0.16,y-0.02,y-0.012,z-half+0.16,z+half-0.16,.tftCeiling)
    }
    private func leaves(_ p:P2,along x:Bool,_ y:Float,_ width:Float,_ height:Float,_ m:Mat = .steel) {
        for s:Float in [-1,1] {
            let c = s*width/4, w = width/4-0.015
            if x {
                trim(p.x+c-w,p.x+c+w,y,y+height,p.y-0.05,p.y+0.05,m)
                trim(p.x+s*0.09-0.02,p.x+s*0.09+0.02,y+0.8,y+1.25,p.y-0.1,p.y+0.1,.rail)
            } else {
                trim(p.x-0.05,p.x+0.05,y,y+height,p.y+c-w,p.y+c+w,m)
                trim(p.x-0.1,p.x+0.1,y+0.8,y+1.25,p.y+s*0.09-0.02,p.y+s*0.09+0.02,.rail)
            }
        }
    }

    func fashionTown() {
        townShell()
        townGarage()
        townCourt()
        townShops()
        townShowroom()
        townConference()
        townLinks()
        townWest()
        townHalls()
        townGrounds()
        townPromenade()
        for sx:Float in [-1,1] {
            for sz:Float in [-1,1] {
                let c = P2(TFTPlan.axis.x+sx*31.1,TFTPlan.axis.y+sz*12.1)
                addElevator(center:c,door:c+P2(0,sz*1.6),stops:[0,World.deck,TFTPlan.third,TFTPlan.ninth],half:1.48)
            }
        }
    }

    // Glass canopies, raking ladder trusses and the slabs behind the PLATEAU
    // office volumes. SceneBuilder keeps those volumes from 4F upwards.
    private func townShell() {
        let four = TFTPlan.fourth, a = TFTPlan.atrium
        slabPieces(-255,-134.5,-333.6,-221,holes:[a,[-208.2,-180.8,-232.4,-221],[-208.4,-180.6,-333.6,-323]]) {
            prism($0,four-0.55,four,.tftPanel,solid:false)
        }
        for z in [Float(-287.2),-277.9] { box(z<(-280) ? -257.6 : -257.5,-255,four-0.55,four,z,z+(z<(-280) ? 9.3 : 9.1),.tftPanel,solid:false) }
        box(-134.5,-131.4,four-0.55,four,-286.7,-268.4,.tftPanel,solid:false)
        slabPieces(-331,-284.8,-334,-221.1,holes:[]) { prism($0,14.1,14.6,.tftPanel,solid:false) }
        // Flat office roof with the atrium lantern left open.
        slabPieces(-254.1,-135.2,-322,-234,holes:[a]) { prism($0,39.1,39.62,.roof,solid:false) }
        for s:Float in [-1,1] {
            func z(_ south:Float) -> Float { s>0 ? south : 2*TFTPlan.axis.y-south }
            for (x0,x1,feet) in [(Float(-254.6),Float(-134.8),stride(from:Float(-252.4),through:-136,by:9.6).map { $0 }),
                                 (-331,-285,[-329.7,-320.1,-310.8,-304.3,-294.8,-286.3])] {
                let low = V3(0,10.3,z(-217.2)), high = V3(0,17.1,z(-220.7))
                let bays = Int(((x1-x0)/3.2).rounded())
                for i in 0..<bays {
                    let p = x0+(x1-x0)*Float(i)/Float(bays), q = x0+(x1-x0)*Float(i+1)/Float(bays)
                    for k in 0..<3 {
                        let t0 = Float(k)/3, t1 = Float(k+1)/3
                        let u = simd_mix(low,high,V3(repeating:t0)), v = simd_mix(low,high,V3(repeating:t1))
                        bridgeFaces.append((V3(p,u.y,u.z),V3(q,u.y,u.z),V3(q,v.y,v.z),V3(p,v.y,v.z),.tftCanopyGlass))
                        strut(V3(p,u.y,u.z),V3(p,v.y,v.z),0.05,.steel)
                        if k>0 { strut(V3(p,u.y,u.z),V3(q,u.y,u.z),0.04,.steel) }
                    }
                }
                for p in [low,high] { beams.append(Beam(p0:V3(x0,p.y,p.z),p1:V3(x1,p.y,p.z),width:0.42,height:0.34,mat:.tftPanel)) }
                for x in feet {
                    let base = V3(x,0.45,z(-212.7)), top = V3(x,17,z(-220.9))
                    box(x-0.95,x+0.95,0,0.6,z(-212.7)-0.7,z(-212.7)+0.7,.southStone)
                    for e:Float in [-0.42,0.42] { strut(base+V3(e,0,0),top+V3(e,0,0),0.27) }
                    for k in 1..<9 {
                        let p = simd_mix(base,top,V3(repeating:Float(k)/9))
                        strut(p-V3(0.42,0,0),p+V3(0.42,0,0),0.17)
                    }
                    // Ties back to the slab edge, omitted where 3F fills the north bay.
                    if s<0 && x > -260 { continue }
                    let tie = simd_mix(base,top,V3(repeating:0.66))
                    strut(tie,V3(x,tie.y,z(-221.2)),0.14)
                    strut(tie,V3(x,14.4,z(-221.2)),0.09,.steel)
                }
            }
            let bay = mirrored(z(-231.6),z(-231.9))
            box(-208.6,-181,38.1,41.1,bay.0,bay.1,.tftPanel,solid:false)
            // Recessed centre bay: glazed lean-to in front of the set-back wall.
            let inner:Float = s>0 ? -231.8 : -322.9, outer = z(-220.7)
            for i in 0..<13 {
                let p = Float(-208.2)+Float(i)*2.107, q = p+2.107
                bridgeFaces.append((V3(p,17.2,outer),V3(q,17.2,outer),V3(q,18.6,inner),V3(p,18.6,inner),.tftCanopyGlass))
                strut(V3(p,17.2,outer),V3(p,18.6,inner),0.15)
            }
            // Glazed slot between the twin panels of every escape stair.
            for (c,face) in [(Float(-231.25),s>0 ? Float(-220.8) : -335.2),(-157.6,s>0 ? -221 : -334.75),(-308.1,s>0 ? -220.2 : -334.6)] {
                let o = face+s*0.04, x = mirrored(face,o)
                box(c-0.85,c+0.85,0,43.6,min(face,face-s*0.6),max(face,face-s*0.6),.darkGlass,solid:false)
                trim(c-0.85,c+0.85,8,43.6,x.0,x.1,.darkGlass)
                for y in stride(from:Float(8.4),through:43,by:1.38) { trim(c-0.85,c+0.85,y,y+0.07,min(face,face+s*0.09),max(face,face+s*0.09),.steel) }
                for e:Float in [-1.02,1.02] { trim(c+e-0.18,c+e+0.18,8,44.9,min(face,face+s*0.5),max(face,face+s*0.5),.tftPanel) }
                // The stair shafts continue to the ground behind the canopy.
                let depth = face-s*12
                for e:Float in [-1,1] { box(c+e*4.1-0.12,c+e*4.1+0.12,14.6,17.3,min(face,depth),max(face,depth),.tftPanel,solid:false) }
            }
        }
        // Atrium lantern above the roof, on trusses at 4.3 m centres.
        let l:[Float] = [-220.3,-168.6]
        for i in 0...12 {
            let x = l[0]+(l[1]-l[0])*Float(i)/12
            strut(V3(x,40.0,a[2]),V3(x,40.0,a[3]),0.2)
            strut(V3(x,42.1,a[2]),V3(x,42.1,a[3]),0.2)
            for k in 0..<6 {
                let z0 = a[2]+(a[3]-a[2])*Float(k)/6, z1 = a[2]+(a[3]-a[2])*Float(k+1)/6
                strut(V3(x,k%2==0 ? 42.1 : 40.0,z0),V3(x,k%2==0 ? 40.0 : 42.1,z1),0.13)
                strut(V3(x,40.0,z0),V3(x,42.1,z0),0.11)
                if i<12 {
                    let n = x+(l[1]-l[0])/12
                    strut(V3(x,42.1,z0),V3(n,42.1,z0),0.12)
                    if k%2==0 { trim(x+1.9,x+2.2,41.2,41.5,z0+1.4,z0+1.7,.canopy) }
                }
            }
        }
        for k in 0..<3 {
            let z0 = a[2]+(a[3]-a[2])*Float(k)/3
            trim(l[0],l[1],44.2,44.3,z0,z0+(a[3]-a[2])/3,.tftCanopyGlass)
        }
        for z in [a[2],a[3]] { box(l[0],l[1],39.6,44.4,z-0.12,z+0.12,.tftPanel,solid:false) }
        for x in l { box(x-0.12,x+0.12,39.6,44.4,a[2],a[3],.tftPanel,solid:false) }
        // White soffit with a rounded reveal at each short end of the void.
        for (x0,x1) in [(a[0],l[0]),(l[1],a[1])] {
            box(x0,x1,39.05,39.6,a[2],a[3],.canopy,solid:false)
            for inset:Float in [0.55,0.85] {
                trim(x0+inset,x1-inset,39.03,39.05,a[2]+inset,a[2]+inset+0.12,.dark)
                trim(x0+inset,x1-inset,39.03,39.05,a[3]-inset-0.12,a[3]-inset,.dark)
                trim(x0+inset,x0+inset+0.12,39.03,39.05,a[2]+inset,a[3]-inset,.dark)
                trim(x1-inset-0.12,x1-inset,39.03,39.05,a[2]+inset,a[3]-inset,.dark)
            }
        }
        // 4F-8F office fronts: panel spandrels, ribbon glass and lit rooms.
        for i in 0..<6 {
            let y = four+Float(i)*TFTPlan.pitch
            for (z,s) in [(a[2],Float(-1)),(a[3],Float(1))] {
                let near = z, far = z+s*0.5
                let q = mirrored(near,far)
                trim(a[0],a[1],y-0.6,y+0.85,q.0,q.1,.tftPanel)
                if y<TFTPlan.ninth-1 { trim(a[0],a[1],y+0.85,y+2.6,min(z+s*0.2,z+s*0.28),max(z+s*0.2,z+s*0.28),.tftOfficeGlass) }
                trim(a[0],a[1],y+2.6,y+3.56,q.0,q.1,.tftPanel)
                for x in stride(from:a[0],through:a[1],by:3.18) { trim(x-0.035,x+0.035,y+0.85,y+2.6,q.0+0.12,q.1-0.05,.steel) }
            }
            // Refresh balconies bow into both short ends below the soffit.
            for (x,s) in [(a[0],Float(1)),(a[1],Float(-1))] {
                if y>TFTPlan.ninth-1 { continue }
                let out = mirrored(x-s*2.6,x+s*0.3)
                trim(out.0,out.1,y-0.55,y,a[2],a[3],.tftPanel)
                let bow = mirrored(x,x+s*2.3)
                trim(bow.0,bow.1,y-0.55,y+0.05,a[2]+2.8,a[3]-2.8,.tftPanel)
                let rail = mirrored(x+s*2.2,x+s*2.3), side = mirrored(x+s*0.22,x+s*0.3)
                trim(rail.0,rail.1,y+0.05,y+1.12,a[2]+2.8,a[3]-2.8,.clearPane)
                trim(rail.0,rail.1,y+1.12,y+1.2,a[2]+2.8,a[3]-2.8,.steel)
                for (z0,z1) in [(a[2],a[2]+2.8),(a[3]-2.8,a[3])] {
                    trim(side.0,side.1,y,y+1.12,z0,z1,.clearPane)
                    trim(side.0,side.1,y+1.12,y+1.2,z0,z1,.steel)
                }
                let back = mirrored(x-s*2.7,x-s*2.6)
                trim(back.0,back.1,y,y+3.6,a[2],a[3],.canopy)
                for k in 0..<6 {
                    let z = a[2]+1.6+Float(k)*3.15
                    trim(x-s*1.3-0.2,x-s*1.3+0.2,y+3.5,y+3.56,z-0.2,z+0.2,.light)
                }
                for z in [a[2]+6.4,a[3]-6.4] { trim(back.0-0.02,back.1+0.02,y,y+2.3,z-0.8,z+0.8,.dark) }
            }
        }
    }

    private func townCores(_ y:Float,_ top:Float,ground:Bool = false,outer:Float = 35.3,short:Bool = false) {
        for (sx,sz,name) in [(Float(-1),Float(-1),"A"),(1,-1,"B"),(1,1,"C"),(-1,1,"D")] {
            let w:Mat = ground ? .concrete : .tftPanel
            let outer = short && sx>0 ? outer+1.6 : outer
            cell(sx,sz,22.9,outer,10.0,10.2,y,top,w)
            // Shaft walls leave the outermost car open to its lobby.
            cell(sx,sz,22.9,29.45,10.2,13.65,y,top,w)
            for u:Float in [29.45,32.6] { cell(sx,sz,u,u+0.15,10.2,13.65,y,top,w) }
            cell(sx,sz,32.7,outer,10.2,13.65,y,top,w)
            cell(sx,sz,29.6,32.6,13.65,13.75,y+2.7,top,.steel)
            for u:Float in [25.4,28.2] {
                cell(sx,sz,u-0.62,u+0.62,13.65,13.71,y,y+2.3,.steel,solid:false)
                cell(sx,sz,u-0.01,u+0.01,13.65,13.73,y,y+2.3,.dark,solid:false)
                cell(sx,sz,u+0.86,u+1.02,13.65,13.7,y+1.0,y+1.35,.steel,solid:false)
            }
            // Fourth car and escape stair across the lobby.
            cell(sx,sz,22.9,min(outer,outer<33 ? 31.3 : outer),16.5,!short ? 20.9 : name=="D" ? 18.8 : name=="C" ? 21.6 : 20.9,y,top,w)
            cell(sx,sz,23.6,25,16.42,16.5,y,y+2.3,.steel,solid:false)
            cell(sx,sz,29.9,30.9,16.42,16.5,y,y+2.1,.steel,solid:false)
            for u:Float in [24.6,27.6,30.6] { cell(sx,sz,u-0.18,u+0.18,14.9,15.26,top-0.05,top-0.01,.light,solid:false) }
            let p = P2(TFTPlan.axis.x+sx*27.1,TFTPlan.axis.y+sz*16.4)
            board("EV  "+name,p,y+2.72,sz<0 ? south : north,1.5,0.4)
        }
    }

    private func townGarage() {
        let top = World.deck-0.75
        func at(_ x:Float,_ y:Float) -> P2 { TFTPlan.east(x,y,184) }
        overlay(Poly.rect(-254.8,-134.6,-338.2,-221.2),.lotAsphalt,y:0.005,t:0.02)
        area("TFT East Entrance","TFT東館",0,Poly.rect(-257,-128,-344,-218),.outdoor)
        areas[areas.count-1].floorOverride = "1F"
        // Vehicle portals at sheet rows 345 and 860, on both short sides.
        for x:Float in [-254.8,-134.7] {
            wallZ(x:x,-338.2,-221.2,0,top,.tftPanel,doors:[Door(-315.3,7,3.6),Door(-241.4,7,3.6)],t:0.3)
            for z:Float in [-315.3,-241.4] {
                let west = x<(-200), entry = west == (z<(-278))
                sign(entry ? "P  入口  IN" : "P  出口  OUT",x+(west ? -0.2 : 0.2),4.1,z,yaw:west ? -.pi/2 : .pi/2,width:3.6,height:0.6)
            }
        }
        for (x0,x1) in [(Float(-254.8),Float(-208.2)),(-180.9,-134.7)] {
            wallX(z:-221.2,x0,x1,0,top,.tftPanel,t:0.3)
            for i in 0..<14 {
                let x = x0+1.2+Float(i)*3.2
                if x+2.8<x1 {
                    bridgeFaces.append((V3(x,1.9,-220.3),V3(x+2.8,1.9,-220.3),V3(x+2.8,3.72,-218.5),V3(x,3.72,-218.5),.tftPanel))
                    for k in 0..<9 {
                        let t = (Float(k)+0.5)/9
                        strut(V3(x+0.1,1.9+1.82*t,-220.27+1.8*t),V3(x+2.7,1.9+1.82*t,-220.27+1.8*t),0.07,.steel)
                    }
                }
            }
        }
        for x:Float in [-208.2,-180.9] { wallZ(x:x,-231.6,-221.2,0,top,.tftPanel,t:0.3) }
        wallX(z:-231.6,-208.2,-180.9,0,top,.tftPanel,t:0.3)
        for x in stride(from:Float(-247.6),through:-140,by:9.6) {
            for z in stride(from:Float(-321.2),through:-230,by:9.6) where abs(z+278)>6 {
                let inCore = (22...36).contains(abs(x-TFTPlan.axis.x)) && (9...22).contains(abs(z-TFTPlan.axis.y))
                if !inCore { box(x-0.45,x+0.45,0,top,z-0.45,z+0.45,.concrete) }
            }
        }
        for (x0,x1,y0,y1) in [(Float(610),Float(972),Float(277),Float(323)),(1025,1387,277,323),(884,972,367,835),(1025,1113,367,835),
                              (610,740,367,480),(610,740,690,835),(1260,1385,372,480),(1260,1385,690,840),(610,972,886,932),(1025,1387,886,932)] {
            let p = at(x0,y0), q = at(x1,y1)
            if q.x-p.x > q.y-p.y {
                for x in stride(from:p.x,through:q.x,by:2.56) { overlay(Poly.rect(x-0.06,x+0.06,p.y,q.y),.lotStripe,y:0.026,t:0.004) }
            } else {
                for z in stride(from:p.y,through:q.y,by:2.56) { overlay(Poly.rect(p.x,q.x,z-0.06,z+0.06),.lotStripe,y:0.026,t:0.004) }
            }
        }
        for z in stride(from:Float(-319),through:-226,by:7.8) {
            for x in stride(from:Float(-246),through:-141,by:9.6) { trim(x-0.65,x+0.65,top-0.32,top-0.24,z-0.09,z+0.09,.light) }
        }
        // North arcade: 7-Eleven, the school and the estate agent beside
        // the escalator hall, with plant rooms beyond.
        for (x0,x1,y1,name) in [(Float(573),Float(646),Float(237),""),(648,720,237,""),(746,894,237,"東急リバブル"),(895,966,274,"ALEX  International School"),
                                (1032,1178,274,"7-Eleven"),(1179,1251,237,""),(1278,1424,237,"")] {
            let p = at(x0,184)+P2(0.15,1.9), q = at(x1,y1)
            for x in [p.x,q.x] { box(x-0.1,x+0.1,0,top,p.y,q.y,.tftPanel) }
            wallX(z:q.y,p.x,q.x,0,top,.tftPanel,t:0.2)
            if name.isEmpty {
                wallX(z:p.y,p.x,q.x,0,top,.tftPanel,t:0.2)
                trim(p.x+0.6,q.x-0.6,2.6,4.3,p.y-0.2,p.y-0.1,.louvre)
                continue
            }
            let c = (p.x+q.x)/2
            wallX(z:p.y,p.x,q.x,0,top,.clearPane,doors:[Door(c,2.2,2.4)],t:0.1)
            trim(p.x,q.x,2.95,3.75,p.y-0.2,p.y-0.06,.canopy)
            sign(name,c,3.35,p.y-0.24,yaw:north,width:min(6.4,q.x-p.x-0.6),height:0.66)
            overlay(Poly.rect(p.x+0.1,q.x-0.1,p.y,q.y),.lobbyFloor,y:0.02,t:0.02)
            for x in stride(from:p.x+1.6,through:q.x-1.6,by:3) where abs(x-c)>1.6 {
                box(x-0.4,x+0.4,0,1.45,p.y+2,q.y-1.4,name=="7-Eleven" ? .tftDesk : .deskOak)
                trim(x-0.5,x+0.5,3.02,3.1,p.y+1,q.y-0.8,.light)
            }
            trim(p.x,q.x,3.1,3.2,p.y,q.y,.tftCeiling)
        }
        townCores(0.03,top,ground:true)
        // North arrival: escalator pair and flight inside the projecting porch.
        let foot:Float = -344.6, head:Float = -334.8, d = World.deck
        escalator(from:P2(-197.1,foot),to:P2(-197.1,head),y0:0,y1:d,lanes:2)
        stairs(from:P2(-192.9,foot),to:P2(-192.9,head),width:3.1,y0:0,y1:d,hollow:true)
        for x:Float in [-199.6,-190.7] {
            wallZ(x:x,-344.2,-338.2,0,9.4,.tftOfficeGlass,t:0.12)
            for z:Float in [-344.1,-341.2,-338.3] { trim(x-0.13,x+0.13,0,9.7,z-0.13,z+0.13,.canopy) }
        }
        box(-200.6,-189.7,9.4,9.75,-346.4,-338.2,.tftPanel,solid:false)
        sign("TFTビル  TOKYO FASHION TOWN",-195.1,9.05,-346.45,yaw:north,width:8,height:0.6)
        for x:Float in [-199.6,-190.7] { box(x-0.1,x+0.1,0,top,-338.2,-325.5,.tftPanel) }
    }

    private func townCourt() {
        let d = World.deck, a = TFTPlan.atrium
        let under = TFTPlan.third-2.32
        // The 2F floor returns around both notches and the north arrival.
        let grand:[Float] = [-208.2,-180.9,-230.7,-216], arrive:[Float] = [-199.5,-190.8,-339,-334.8]
        var shafts:[[Float]] = []
        for sx:Float in [-1,1] {
            for sz:Float in [-1,1] {
                let x = TFTPlan.axis.x+sx*31.1, z = TFTPlan.axis.y+sz*12.1
                shafts.append([x-1.48,x+1.48,z-1.48,z+1.48])
            }
        }
        slabPieces(-255,-134.5,-338.6,-217.2,holes:shafts+[grand,arrive]) { floor($0,y:d,.slab,thickness:0.75,rail:false) }
        for (r,m) in [([Float(-255),Float(-134.5),Float(-338.6),Float(-332.7)],Mat.pierTimber),([-255,-134.5,-227.2,-217.2],.pierTimber),
                      ([-255,-249.1,-332.7,-227.2],.pierTimber),([-140.2,-134.5,-332.7,-227.2],.pierTimber)] {
            slabPieces(r[0],r[1],r[2],r[3],holes:[grand,arrive]) { overlay($0,m,y:d,t:0.03) }
        }
        slabPieces(-249.1,-140.2,-332.7,-227.2,holes:shafts+[grand]) { overlay($0,.tftGranite,y:d,t:0.03) }
        // Perimeter terrace: leaning parapet panels under a glazed rail.
        func edge(_ p:P2,_ q:P2) { glazedGuard(p,q,d) }
        for s:Float in [-1,1] {
            let z:Float = s>0 ? -217.35 : -338.45
            for (x0,x1) in s>0 ? [(Float(-254.9),Float(-208.2)),(-180.9,-134.6)] : [(-254.9,-199.6),(-190.7,-134.6)] {
                edge(P2(x0,z),P2(x1,z))
                bridgeFaces.append((V3(x0,d,z+s*0.35),V3(x1,d,z+s*0.35),V3(x1,d-1.9,z-s*1.1),V3(x0,d-1.9,z-s*1.1),.tftPanel))
                trim(x0,x1,d-0.02,d+0.12,min(z,z+s*0.4),max(z,z+s*0.4),.tftPanel)
            }
        }
        for (x,gaps) in [(Float(-254.85),[Float(-287),Float(-269.1)]),(-134.65,[-286.7,-268.4])] {
            for (z0,z1) in [(Float(-338.4),gaps[0]),(gaps[1],Float(-217.4))] {
                if x > -200 && z0 < -330 {
                    edge(P2(x,z0),P2(x,-330.6)); edge(P2(x,-327.2),P2(x,z1))
                } else if x < -200 && z1 > -220 {
                    edge(P2(x,z0),P2(x,-222.7))
                } else if x > -200 && z1 > -220 {
                    edge(P2(x,z0),P2(x,-221.1))
                } else { edge(P2(x,z0),P2(x,z1)) }
            }
        }
        for x:Float in [-208.2,-180.9] { edge(P2(x,-230.7),P2(x,-217.3)) }
        for x:Float in [-199.55,-190.75] { edge(P2(x,-338.4),P2(x,-334.8)) }
        // Broad south flight in the recessed centre bay.
        stairs(from:P2(TFTPlan.axis.x+0.2,-217.4),to:P2(TFTPlan.axis.x+0.2,-230.7),width:27,y0:0,y1:d,finish:.southStone)
        for x:Float in [-255,-245.4,-235.8,-226.2,-216.6,-172.8,-163.2,-153.6,-144] {
            for z:Float in [-224.2,-331.8] { columns(xs:[x+2],zs:[z],d,TFTPlan.fourth-0.5,size:0.66,round:true,mat:.canopy) }
        }
        // Terrace furniture beneath the south canopy.
        for x:Float in [-250,-243.6,-237.2,-222,-215.6,-173,-166.6,-149,-142.6] {
            cafeTable(x,-219.9,d,.canopy)
            columns(xs:[x],zs:[-219.9],d+0.78,d+2.45,size:0.06,round:true,mat:.steel)
            frusta.append(Frustum(cx:x,cz:-219.9,y0:d+2.05,half0:1.25,y1:d+2.6,half1:0.05,mat:.canopy))
        }
        // Ceiling: lit coffers over seating, recessed lamps along the aisles.
        slabPieces(-255,-134.5,-338.6,-221,holes:[a,grand,[-208.4,-180.6,-338.6,-329.4]]) { prism($0,under,under+0.12,.tftCeiling,solid:false) }
        for sx:Float in [-1,1] {
            for z in stride(from:Float(-329),through:-295,by:4.6) {
                let x = TFTPlan.axis.x+sx*2.7
                coffer(x,z,under)
            }
            for z:Float in [-264.2,-291.8] { coffer(TFTPlan.axis.x+sx*8.1,z,under) }
        }
        for x in stride(from:Float(-247),through:-142,by:3.2) where x<a[0]-0.4 || x>a[1]+0.4 {
            for z:Float in [-280.9,-274.8] { trim(x-0.17,x+0.17,under-0.03,under,z-0.17,z+0.17,.light) }
        }
        for (p,q) in [((Float(690),Float(809)),(Float(990),Float(809))),((625,381),(730,381)),((1050,341),(1350,341)),((965,409),(1320,409)),
                      ((1018,804),(1090,804)),((1090,806),(1330,862)),((1003,735),(1003,880)),((759,400),(759,575)),((1256,410),(1256,575)),((1256,665),(1256,770)),((759,665),(759,800))] {
            let s = TFTPlan.east(p.0,p.1), e = TFTPlan.east(q.0,q.1), n = max(1,Int(simd_distance(s,e)/2.4))
            for i in 0...n {
                let c = simd_mix(s,e,P2(repeating:Float(i)/Float(n)))
                trim(c.x-0.15,c.x+0.15,under-0.03,under,c.y-0.15,c.y+0.15,.light)
            }
        }
        // Stone paving for the restaurant street on the south side.
        for r in [[Float(692),Float(1014),Float(797),Float(816)],[993,1014,728,883],[752,765,658,811],[1014,1081,797,816],[752,814,816,821]] {
            let p = TFTPlan.east(r[0],r[2]), q = TFTPlan.east(r[1],r[3])
            overlay(Poly.rect(p.x,q.x,p.y,q.y),.tftStone,y:d+0.03,t:0.015)
        }
        overlay([(1081,797),(1206,848),(1345,848),(1345,868),(1204,868),(1081,816)].map { TFTPlan.east($0.0,$0.1) },.tftStone,y:d+0.03,t:0.015)
        // Shower Tree 35: a shallow round basin with the winged mast.
        let c = TFTPlan.axis
        func disc(_ r:Float,_ y0:Float,_ y1:Float,_ m:Mat,_ solid:Bool) {
            prism((0..<40).map { c+r*P2(cos(Float($0)*Float.pi/20),sin(Float($0)*Float.pi/20)) },y0,y1,m,solid:solid)
        }
        disc(3.45,d,d+0.14,.dark,true)
        disc(3.2,d+0.14,d+0.16,.galleryMarble,false)
        disc(1.7,d+0.16,d+0.17,.water,false)
        columns(xs:[c.x],zs:[c.y],d+0.14,d+6.3,size:0.12,round:true,mat:.dark)
        let hub = V3(c.x,d+6.3,c.y)
        for (tip,w) in [(V3(-0.5,3.7,1),Float(0.42)),(V3(0.4,3.3,-0.9),0.42),(V3(-0.3,1.1,2.4),0.34),(V3(0.2,-1.1,1.9),0.3),(V3(-0.2,-1,-1.1),0.3)] {
            beams.append(Beam(p0:hub+tip*0.08,p1:hub+tip,width:w,height:0.07,mat:.steel))
        }
        for r:Float in [0.08,0.16,0.24,0.32,0.40,0.50] {
            for k in 0..<16 {
                let g = Float(k)*Float.pi/8, n = g+Float.pi/8
                bridgeFaces.append((V3(c.x+2.2*r*cos(g),d+0.17,c.y+2.2*r*sin(g)),V3(c.x+2.2*r*cos(n),d+0.17,c.y+2.2*r*sin(n)),
                                    V3(c.x+r*cos(n),38.6,c.y+r*sin(n)),V3(c.x+r*cos(g),38.6,c.y+r*sin(g)),.tftWaterThread))
            }
        }
        columns(xs:[c.x],zs:[c.y],38.6,39.7,size:0.9,round:true,mat:.plazaChrome)
        // Palms in timber boxes at the four corners of the basin.
        for sx:Float in [-1,1] {
            for sz:Float in [-1,1] {
                let x = c.x+sx*8.2, z = c.y+sz*4.7
                box(x-1.5,x+1.5,d,d+0.62,z-1.1,z+1.1,.tftMaple)
                trim(x-1.42,x+1.42,d+0.55,d+0.64,z-1.02,z+1.02,.planterSoil)
                hedges.append((P2(x-1.25,z),P2(x+1.25,z),d+0.62))
                for (dx,h) in [(Float(-0.7),Float(4.1)),(0.65,3.2)] { parlourPalm(V3(x+dx,d+0.62,z+dx*0.4),h) }
            }
        }
        // White square piers along both long sides of the void.
        for x in [Float(-14.4),-4.8,4.8,14.4] {
            for z in [a[2]-0.75,a[3]+0.75] {
                box(c.x+x-0.75,c.x+x+0.75,d,TFTPlan.third-0.65,z-0.75,z+0.75,.tftMarble)
                box(c.x+x-0.75,c.x+x+0.75,TFTPlan.third-0.65,TFTPlan.fourth,z-0.75,z+0.75,.tftPanel)
            }
        }
        // Cafe seating in pale and primary chairs, clear of the cross aisles.
        for sx:Float in [-1,1] {
            for (i,z) in stride(from:Float(-328.5),through:-295,by:2.35).enumerated() {
                for (k,u) in [Float(2.2),4.4].enumerated() {
                    cafeTable(c.x+sx*u,z+Float(k)*0.5,d,[Mat.tftPaleBlue,.tftYellow,.tftPaleBlue,.canopy,.tftYellow,.stationBlue,.red][(i*2+k*3+(sx>0 ? 2 : 0))%7])
                }
            }
            for (i,p) in [P2(9.2,-291),P2(6.2,-291),P2(9.2,-265.2),P2(6.4,-265.2),P2(9.2,-261.6),P2(6.4,-261.6),P2(3.6,-291.6),P2(3.6,-263.4)].enumerated() {
                cafeTable(c.x+sx*p.x,p.y,d,[Mat.tftYellow,.canopy,.tftPaleBlue,.stationBlue,.red][(i+(sx>0 ? 1 : 0))%5])
            }
        }
        townCores(d,under,outer:33.4,short:true)
        cell(-1,1,17.6,22.9,16.5,18.8,d,under,.tftPanel)
        // Chamfered corner blocks and the escalators tucked beside them.
        for (sx,sz) in [(Float(-1),Float(-1)),(1,-1),(1,1),(-1,1)] {
            func q(_ u:Float,_ v:Float) -> P2 { P2(c.x+sx*u,c.y+sz*v) }
            prism([q(17.6,8.7),q(17.6,10.2),q(22.9,10.2),q(22.9,13.6),q(11.6,13.6),q(11.6,10.9),q(14.4,8.7)],d,under,.tftPanel)
            if sx*sz>0 { prism([q(12.4,16.5),q(22.9,16.5),q(22.9,sx>0 ? 21.6 : 18.8),q(12.4,sx>0 ? 21.6 : 18.8)],d,under,.tftPanel) }
            // Closed core base below the escalator head and its 3F landing.
            cell(sx,sz,21.8,sx>0 ? 35 : 33.4,5.5,10.2,d,TFTPlan.third-0.62,.tftPanel)
            for k in 0..<3 {
                let u = 17.6+Float(k)*1.4
                cell(sx,sz,u,u+1.4,6.3,10.2,d,d+(u-12.2)*0.5677-0.7,.tftPanel)
            }
            let y3 = TFTPlan.third
            escalator(from:q(12.2,7.5),to:q(21.8,7.5),y0:d,y1:y3,lanes:1)
            let land = mirrored(c.x+sx*21.8,c.x+sx*32.6), zz = mirrored(c.y+sz*6.4,c.y+sz*9.6)
            floor(Poly.rect(land.0,land.1,zz.0,zz.1),y:y3,.tftPanel,thickness:0.6,rail:false)
            glazedGuard(q(21.8,6.4),q(32.2,6.4),y3)
            // Slatted timber cheek below each flight, as in the atrium photo.
            for k in 0..<9 {
                let u = 13+Float(k)*1.05
                let hi = d+(u-12.2)/9.6*(y3-d)-0.9
                if hi>d+0.2 { cell(sx,sz,u-0.46,u+0.46,8.55,8.65,d,hi,.southTimber,solid:false) }
            }
        }
        // Doors at the four ends of the cross aisles.
        for (x,z,along,w) in [(Float(-248.9),Float(-277.9),false,Float(10.7)),(-140.6,-277.9,false,10.7),(-194.75,-332.6,true,11.2),(-194.3,-240.2,true,3)] {
            let far = 0.5*w
            if along { wallX(z:z,x-far,x+far,d,under,.tftOfficeGlass,doors:[Door(x,min(4.4,w-0.2),2.5)],t:0.1) }
            else { wallZ(x:x,z-far,z+far,d,under,.tftOfficeGlass,doors:[Door(z,4.4,2.5)],t:0.1) }
            for e in stride(from:-far,through:far,by:far/3) where abs(e)>2.1 || w<5 {
                if along { trim(x+e-0.05,x+e+0.05,d,under,z-0.09,z+0.09,.canopy) } else { trim(x-0.09,x+0.09,d,under,z+e-0.05,z+e+0.05,.canopy) }
            }
        }
        sign("↑  TFT HALL   西館  ↑",-224.6,d+2.95,-277.9,yaw:east,width:7.6,height:0.52)
        sign("東館出口   りんかい線  国際展示場駅  ↑",-164.5,d+2.95,-277.9,yaw:-.pi/2,width:7.6,height:0.52)
        sign("東京ビッグサイト   ゆりかもめ  ↑",-194.75,d+2.86,-262.4,yaw:north,width:5.6,height:0.46)
        sign("レストラン街   Restaurants",-194.3,d+2.62,-240.1,yaw:south,width:2.9,height:0.42)
        sign("TFTビル   東京ファッションタウン",-194.75,d+2.86,-332.8,yaw:north,width:6.8,height:0.5)
        area("TFT East Atrium","TFT東館 アトリウム",1,Poly.rect(-257.6,-131.3,-338.6,-217),.outdoor)
    }

    private func coffer(_ x:Float,_ z:Float,_ y:Float) {
        trim(x-2.05,x+2.05,y-0.05,y,z-2.05,z+2.05,.canopy)
        trim(x-1.95,x+1.95,y-0.07,y-0.05,z-1.95,z+1.95,.tftEggcrate)
    }

    private func cafeTable(_ x:Float,_ z:Float,_ y:Float,_ color:Mat) {
        box(x-0.38,x+0.38,y+0.7,y+0.735,z-0.38,z+0.38,.harborMaple)
        trim(x-0.03,x+0.03,y,y+0.7,z-0.03,z+0.03,.steel)
        trim(x-0.3,x+0.3,y+0.02,y+0.05,z-0.03,z+0.03,.steel)
        trim(x-0.03,x+0.03,y+0.02,y+0.05,z-0.3,z+0.3,.steel)
        for s:Float in [-1,1] {
            let c = x+s*0.72
            box(c-0.21,c+0.21,y+0.43,y+0.47,z-0.22,z+0.22,color)
            trim(c+s*0.2-0.02,c+s*0.2+0.02,y+0.45,y+0.84,z-0.21,z+0.21,color)
            for e:Float in [-0.18,0.18] {
                trim(c-0.19,c-0.17,y,y+0.44,z+e-0.012,z+e+0.012,.steel)
                trim(c+0.17,c+0.19,y,y+0.44,z+e-0.012,z+e+0.012,.steel)
            }
        }
    }

    private func parlourPalm(_ base:V3,_ height:Float) {
        for k in 0..<5 {
            let a = Float(k)*1.31+base.x, lean = V3(cos(a),0,sin(a))
            let top = base+V3(0,height*(0.72+0.07*Float(k%3)),0)+lean*0.42
            strut(base+lean*0.12,top,0.055,.palmBark)
            for j in 0..<6 {
                let b = a+Float(j)*1.047, dir = V3(cos(b),0,sin(b)), side = V3(-sin(b),0,cos(b))
                var p = top
                for s in 0..<4 {
                    let t = Float(s+1)/4
                    let q = top+dir*(1.25*t)+V3(0,0.62*t-1.05*t*t,0)
                    let w0 = side*(0.24*(1-Float(s)/4.4)), w1 = side*(0.24*(1-Float(s+1)/4.4))
                    let mat:Mat = (j+k).isMultiple(of:2) ? .plazaLeaf : .palmShade
                    bridgeFaces.append((p-w0+V3(0,-0.09,0),q-w1+V3(0,-0.09,0),q,p,mat))
                    bridgeFaces.append((p,q,q+w1+V3(0,-0.09,0),p+w0+V3(0,-0.09,0),mat))
                    p = q
                }
            }
        }
    }

    private func townShops() {
        let d = World.deck, top = TFTPlan.third-2.32
        for block in TFTPlan.closed { prism(block.map { TFTPlan.east($0.0,$0.1) },d,top,.tftPanel) }
        for (x,y,name,yaw) in [(Float(816),Float(416.5),"お手洗い  Restrooms",Float.pi),(910,799,"お手洗い  Restrooms",0)] {
            board(name,TFTPlan.east(x,y)+P2(0,yaw==0 ? 0.25 : -0.3),d+2.5,yaw,2.6,0.36)
        }
        // Timber lining and posters on the lavatory block facing the restaurants.
        let lav = TFTPlan.east(876,797), end = TFTPlan.east(945,797)
        trim(lav.x,end.x,d,d+2.3,lav.y,lav.y+0.05,.southTimber)
        trim(lav.x,end.x,d+2.3,d+2.36,lav.y,lav.y+0.09,.dark)
        for x:Float in [882,894,927,939] {
            let c = TFTPlan.east(x,797)
            trim(c.x-0.4,c.x+0.4,d+0.75,d+1.95,c.y+0.05,c.y+0.07,.dark); trim(c.x-0.36,c.x+0.36,d+0.79,d+1.91,c.y+0.07,c.y+0.08,.shopStock)
        }
        for shop in TFTPlan.shops {
            let p = shop.outline, n = p.count
            overlay(p,shop.kind==0 ? .lobbyFloor : (shop.kind==1 ? .tftMapleFloor : .lobbyFloor),y:d+0.03,t:0.01)
            for i in p.indices {
                let a = p[i], b = p[(i+1)%n], l = simd_distance(a,b), axis = (b-a)/l
                guard shop.fronts.contains(i) else { wall(a,b,d,top,.tftPlaster,t:0.16); continue }
                var out = P2(-axis.y,axis.x)
                if Poly.contains(Poly.normalized(p),(a+b)/2+out*0.3) { out = -out }
                let mid = (a+b)/2, yaw = atan2(out.x,out.y)
                wall(a,b,d,d+2.45,.clearPane,doors:[Door(l/2,min(2.4,l*0.6),2.44)],t:0.08)
                wall(a,b,d+2.45,top,shop.fascia,t:0.3)
                board(shop.name,mid+out*0.2,d+2.78,yaw,min(6.2,l*0.82),0.52)
                for e in [Float(0),1] { let q = a+axis*(l*e); trim(q.x-0.1,q.x+0.1,d,d+2.45,q.y-0.1,q.y+0.1,shop.fascia) }
                // Lanterns, short curtains and banners dress the restaurant fronts.
                if shop.kind>0 && a.y > -262 && b.y > -262 {
                    let n = max(2,Int(l/1.1))
                    for k in 0..<n {
                        let q = a+axis*(l*(Float(k)+0.5)/Float(n))+out*0.32
                        for (y0,h0,y1,h1) in [(Float(2.02),Float(0.08),Float(2.1),Float(0.15)),(2.1,0.15,2.32,0.15),(2.32,0.15,2.4,0.08)] {
                            frusta.append(Frustum(cx:q.x,cz:q.y,y0:d+y0,half0:h0,y1:d+y1,half1:h1,mat:k%4==1 ? .red : .canopy))
                        }
                    }
                    let w = min(2.4,l*0.6)/2
                    for k in 0..<4 {
                        let u = mid+axis*(w*(Float(k)/2-1)+0.02), v = mid+axis*(w*(Float(k+1)/2-1)-0.02)
                        prism([u,v,v+out*0.02,u+out*0.02],d+2.02,d+2.45,shop.fascia == .dark ? .taupeCarpet : .stationBlue,solid:false)
                    }
                    for s:Float in [-1,1] where l>4 {
                        let q = mid+axis*(s*(w+0.13)), u = q-axis*0.12+out*0.06, v = q+axis*0.12+out*0.06
                        prism([u,v,v+out*0.02,u+out*0.02],d+0.55,d+2,s>0 ? .stationBlue : .red,solid:false)
                    }
                }
                // Glazed cases flank food shop doors.
                if shop.kind>0 && l>4 {
                    for s:Float in [-1,1] {
                        let u0 = min(2.4,l*0.6)/2+0.25, u1 = min(l/2-0.25,u0+2.6)
                        if u1-u0<0.6 { continue }
                        func strip(_ e0:Float,_ e1:Float,_ n0:Float,_ n1:Float) -> [P2] {
                            [mid+axis*(s*e0)-out*n0,mid+axis*(s*e1)-out*n0,mid+axis*(s*e1)-out*n1,mid+axis*(s*e0)-out*n1]
                        }
                        prism(strip(u0,u1,0.06,0.56),d,d+0.78,.tftMaple)
                        prism(strip(u0,u1,0.54,0.56),d+0.78,d+1.72,.canopy,solid:false)
                        prism(strip(u0,u1,0.06,0.56),d+1.72,d+1.82,.tftMaple,solid:false)
                        // Projecting box sign above each case.
                        let e = (u0+u1)/2, c = mid+axis*(s*e)
                        prism([c+out*0.16-axis*0.07,c+out*0.16+axis*0.07,c+out*0.7+axis*0.07,c+out*0.7-axis*0.07],d+2.5,d+3.02,s>0 ? .canopy : .red,solid:false)
                    }
                }
            }
            let ring = Poly.normalized(p)
            let lo = p.reduce(p[0]) { simd_min($0,$1) }, hi = p.reduce(p[0]) { simd_max($0,$1) }
            func clear(_ q:P2,_ m:Float) -> Bool { Poly.contains(ring,q) && Poly.edgeDistance(ring,q)>m }
            for x in stride(from:lo.x+1.5,through:hi.x-1,by:shop.kind==0 ? 2.5 : 2.9) {
                for z in stride(from:lo.y+1.5,through:hi.y-1,by:shop.kind==0 ? 2.6 : 2.3) where clear(P2(x,z),1.05) {
                    let near = shop.fronts.contains { i in
                        simd_distance(P2(x,z),(p[i]+p[(i+1)%n])/2)<2.3
                    }
                    trim(x-0.5,x+0.5,top-0.05,top-0.01,z-0.08,z+0.08,.light)
                    if near { continue }
                    if shop.kind==0 {
                        box(x-0.38,x+0.38,d,d+1.5,z-0.95,z+0.95,.tftDesk)
                        trim(x-0.42,x+0.42,d+1.5,d+1.54,z-0.98,z+0.98,.canopy)
                    } else {
                        cafeTable(x,z,d,.harborOak)
                    }
                }
            }
            if shop.kind==2, let i = shop.fronts.last {
                let a = p[i], b = p[(i+1)%n], axis = simd_normalize(b-a)
                var into = P2(-axis.y,axis.x)
                if !Poly.contains(ring,(a+b)/2+into*0.3) { into = -into }
                let depth = simd_dot((lo+hi)/2-(a+b)/2,into)*1.35
                let c = (a+b)/2+into*depth, half = axis*(simd_distance(a,b)*0.36), t = into*0.35
                prism([c-half-t,c+half-t,c+half+t,c-half+t],d,d+1.05,.harborMaple)
                prism([c-half-t,c+half-t,c+half+t,c-half+t].map { $0+into*0.2 },d+2,d+2.42,.light,solid:false)
            }
        }
    }

    private func townShowroom() {
        let y = TFTPlan.third, top = TFTPlan.fourth-0.55, a = TFTPlan.atrium
        func at(_ x:Float,_ z:Float) -> P2 { TFTPlan.east(x,z,191) }
        var holes:[[Float]] = [a,[-208.2,-180.9,-231.6,-221],[-208.4,-180.7,-338.4,-328.4]]
        for sx:Float in [-1,1] {
            for sz:Float in [-1,1] {
                let x = TFTPlan.axis.x+sx*31.1, z = TFTPlan.axis.y+sz*12.1
                holes.append([x-1.48,x+1.48,z-1.48,z+1.48])
            }
        }
        // The surveyed footprint carries 3F out beneath the north canopy.
        slabPieces(-254.9,-134.6,-338.2,-221.2,holes:holes) {
            prism($0,y-0.62,y,.tftPanel)
            overlay($0,.tftGreyCarpet,y:y,t:0.02)
        }
        slabPieces(-254.9,-134.6,-336.7,-221.2,holes:holes) { prism($0,top-0.02,top,.tftCeiling,solid:false) }
        for (z0,z1) in [(Float(-336.7),Float(-221.3))] {
            for x:Float in [-254.8,-134.7] {
                wallZ(x:x,z0,z1,y,y+0.75,.tftPanel,t:0.2)
                wallZ(x:x,z0,z1,y+0.75,top,.tftOfficeGlass,t:0.1)
                wallZ(x:x,-338.1,z0,y,y+1.1,.tftPanel,t:0.2)
            }
        }
        for z:Float in [-338.1,-221.3] {
            let north = z<(-300)
            for (x0,x1) in [(Float(-254.8),z<(-300) ? Float(-208.4) : -208.2),(z<(-300) ? -180.7 : -180.9,-134.7)] {
                wallX(z:z,x0,x1,y,y+0.75,.tftPanel,t:0.2)
                if north { wallX(z:z,x0,x1,y+0.75,y+1.1,.tftPanel,t:0.2) } else { wallX(z:z,x0,x1,y+0.75,top,.tftOfficeGlass,t:0.1) }
                for x in stride(from:x0,through:x1,by:3.2) where !north { trim(x-0.05,x+0.05,y,top,z-0.12,z+0.12,.canopy) }
            }
            let back:Float = z<(-300) ? -328.4 : -231.6
            wallX(z:back,-208.3,-180.8,y,y+0.75,.tftPanel,t:0.2)
            wallX(z:back,-208.3,-180.8,y+0.75,top,.tftOfficeGlass,t:0.1)
            for x:Float in [-208.3,-180.8] { wallZ(x:x,max(min(z,back),-336.7),max(z,back),y,top,.tftOfficeGlass,t:0.12) }
        }
        // Void edge: panel upstand and glass, broken at the escalator bridges.
        for z in [a[2],a[3]] {
            let s:Float = z<TFTPlan.axis.y ? -1 : 1
            glazedGuard(P2(-173.1,z),P2(-216.4,z),y)
            trim(a[0],a[1],y-1,y,min(z,z+s*0.3),max(z,z+s*0.3),.tftPanel)
        }
        for (x,s) in [(a[0],Float(-1)),(a[1],Float(1))] {
            glazedGuard(P2(x,TFTPlan.axis.y-6.4),P2(x,TFTPlan.axis.y+6.4),y)
            trim(min(x,x+s*0.3),max(x,x+s*0.3),y-1,y,a[2],a[3],.tftPanel)
        }
        townCores(y,top,outer:32.75)
        func rect(_ r:[Float]) -> (P2,P2) { (at(r[0],r[2]),at(r[1],r[3])) }
        // Furniture showroom bays, open to the ring corridor. Glass fronts
        // stand on the corridor lines of the 3F sheet.
        func front(_ p:P2,_ q:P2,_ m:Mat,_ doors:[Float]) {
            let l = simd_distance(p,q)
            wall(p,q,y,y+2.45,m,doors:doors.map { Door($0*l,3.2,2.44) },t:0.1)
            wall(p,q,y+2.45,top,.tftPanel,t:0.2)
        }
        front(at(750,314),at(750,900),.clearPane,[0.12,0.5,0.88])
        front(at(781,314),at(781,375),.clearPane,[])
        front(at(781,375),at(1230,375),.clearPane,[0.2,0.5,0.8])
        front(at(1230,314),at(1230,375),.clearPane,[])
        front(at(1261,549),at(1261,900),.clearPane,[0.3,0.8])
        front(at(781,843),at(1230,843),.clearPane,[0.2,0.5,0.8])
        front(at(781,843),at(781,900),.clearPane,[])
        front(at(1230,843),at(1230,900),.clearPane,[])
        front(at(871,406),at(1142,406),.clearPane,[0.25,0.75])
        front(at(871,811),at(1142,811),.clearPane,[0.25,0.75])
        for x:Float in [871,1142] {
            wall(at(x,406),at(x,520),y,top,.tftPlaster,t:0.2)
            wall(at(x,700),at(x,811),y,top,.tftPlaster,t:0.2)
        }
        front(at(750,314),at(781,314),.tftPlaster,[])
        front(at(750,900),at(781,900),.tftPlaster,[])
        front(at(1230,900),at(1261,900),.tftPlaster,[])
        // Clinic, dentist and nursery on the north-east corner.
        front(at(1230,314),at(1282,314),.tftPlaster,[])
        front(at(1282,314),at(1355,314),.tftOfficeGlass,[0.5])
        front(at(1356,314),at(1424,314),.tftOfficeGlass,[0.5])
        for x:Float in [1282,1355] { wall(at(x,193),at(x,203),y,y+1.1,.tftPlaster,t:0.2); wall(at(x,203),at(x,314),y,top,.tftPlaster,t:0.2) }
        let gray = rect([1261,1424,345,375]); box(gray.0.x,gray.1.x,y,top,gray.0.y,gray.1.y,.tftPlaster)
        front(at(1261,376),at(1261,493),.tftOfficeGlass,[0.5])
        let store = rect([1261,1342,493,549]); box(store.0.x,store.1.x,y,top,store.0.y,store.1.y,.tftPlaster)
        wall(at(1342,549),at(1424,549),y,top,.tftPlaster,t:0.2)
        for r in [[Float(781),Float(868),Float(406),Float(490)],[1143,1230,406,490],[781,868,734,811],[1143,1230,734,811]] {
            let b = rect(r)
            box(b.0.x,b.1.x,y,top,b.0.y,b.1.y,.tftPlaster)
            let north = r[2]<500, z = north ? b.0.y : b.1.y
            board("お手洗い  Restrooms",P2((b.0.x+b.1.x)/2,z+(north ? -0.12 : 0.12)),y+2.5,north ? .pi : 0,2.4,0.34)
        }
        board("IDC OTSUKA   有明ショールーム",at(1005,375)+P2(0,0.14),y+2.72,south,6.4,0.42)
        board("IDC OTSUKA   有明ショールーム",at(1005,843)+P2(0,-0.14),y+2.72,north,6.4,0.42)
        board("東京ファッションタウンビルクリニック",at(1318,314)+P2(0,0.14),y+2.72,south,4.8,0.38)
        board("TFTビル オリオンデンタルオフィス",at(1390,314)+P2(0,0.14),y+2.72,south,4.8,0.38)
        board("ニチイキッズ  ありあけ保育園",at(1261,434)+P2(-0.14,0),y+2.72,-.pi/2,5,0.42)
        // Sofas, dining sets and rugs, with timber floors by the windows.
        let bays:[[Float]] = [[585,740,205,1000],[800,1215,270,365],[885,1130,415,540],[885,1130,690,800],[800,1215,850,930],[1275,1415,565,1000]]
        for (k,r) in bays.enumerated() {
            let b = rect(r)
            overlay(Poly.rect(b.0.x,b.1.x,b.0.y,b.1.y),k%2==0 ? .tftMapleFloor : .tftGreyCarpet,y:y+0.02,t:0.01)
            var i = k
            for x in stride(from:b.0.x+3,through:b.1.x-3,by:6.4) {
                for z in stride(from:b.0.y+2.8,through:b.1.y-2.6,by:5.6) {
                    if (x > -210 && x < -179) && (z < -327 || z > -234) { continue }
                    let m:Mat = [.taupeCarpet,.tftPaleBlue,.khaki,.creamLeather,.canopy][i%5]
                    i += 1
                    if i%3==0 {
                        box(x-0.9,x+0.9,y+0.68,y+0.73,z-0.48,z+0.48,.harborOak)
                        for e:Float in [-0.6,0.6] {
                            trim(x+e-0.05,x+e+0.05,y,y+0.68,z-0.3,z+0.3,.harborOak)
                            for s:Float in [-0.85,0.85] {
                                box(x+e-0.22,x+e+0.22,y+0.4,y+0.46,z+s-0.22,z+s+0.22,m)
                                trim(x+e-0.22,x+e+0.22,y+0.46,y+0.86,z+s*1.24-0.03,z+s*1.24+0.03,m)
                            }
                        }
                    } else {
                        trim(x-1.5,x+1.5,y+0.03,y+0.045,z-1.4,z+1.2,.roomCarpet)
                        box(x-1.05,x+1.05,y+0.1,y+0.42,z-1.2,z-0.35,m)
                        box(x-1.05,x+1.05,y+0.42,y+0.82,z-1.2,z-0.98,m)
                        for e:Float in [-0.96,0.96] { box(x+e-0.1,x+e+0.1,y+0.1,y+0.6,z-1.2,z-0.35,m) }
                        box(x-0.55,x+0.55,y+0.3,y+0.36,z+0.3,z+0.85,.harborOak)
                    }
                }
            }
            for x in stride(from:b.0.x+2,through:b.1.x-1.4,by:3.2) {
                for z in stride(from:b.0.y+1.6,through:b.1.y-1.4,by:3.2) where !((x > -210 && x < -179) && (z < -327 || z > -234)) {
                    trim(x-0.14,x+0.14,top-0.05,top-0.02,z-0.14,z+0.14,.light)
                }
            }
        }
        for x in stride(from:Float(-229),through:-160,by:3.2) {
            for z:Float in [390,828] { let p = at(0,z).y; trim(x-0.14,x+0.14,top-0.05,top-0.02,p-0.14,p+0.14,.light) }
        }
        for z in stride(from:Float(-319),through:-238,by:3.2) {
            for x:Float in [765,1245] { let p = at(x,0).x; trim(p-0.14,p+0.14,top-0.05,top-0.02,z-0.14,z+0.14,.light) }
        }
        area("TFT East 3F","TFT東館",World.level(forHeight:y),Poly.rect(-255,-134,-338.6,-221),.outdoor)
        areas[areas.count-1].floorOverride = "3F"
    }

    private func townConference() {
        let y = TFTPlan.ninth, top = y+2.7
        func at(_ x:Float,_ z:Float) -> P2 { TFTPlan.ninth(x,z) }
        var holes:[[Float]] = [[at(352,0).x,at(1062,0).x,at(0,897).y,at(0,1103).y]]
        for sx:Float in [-1,1] {
            for sz:Float in [-1,1] {
                let x = TFTPlan.axis.x+sx*31.1, z = TFTPlan.axis.y+sz*12.1
                holes.append([x-1.48,x+1.48,z-1.48,z+1.48])
            }
        }
        let recess:[[Float]] = [[at(566,0).x,at(848,0).x,-340,at(0,521).y],[at(566,0).x,at(848,0).x,at(0,1478).y,-210]]
        let bounds:[Float] = [-254.2,-135.1,-325.2,-230.4]
        slabPieces(bounds[0],bounds[1],bounds[2],bounds[3],holes:holes+recess) {
            prism($0,y-0.5,y,.slab)
            overlay($0,.tftOfficeCarpet,y:y,t:0.02)
        }
        slabPieces(bounds[0],bounds[1],bounds[2],bounds[3],holes:holes+recess) { prism($0,top,top+0.05,.tftCeiling,solid:false) }
        // Raked window wall on the long fronts, upright on the short ones.
        func window(_ p:P2,_ q:P2,_ lean:P2) {
            wall(p,q,y,y+0.8,.canopy,t:0.36)
            let l = simd_distance(p,q), axis = (q-p)/l
            let up = lean
            func v(_ c:P2,_ h:Float) -> V3 { V3(c.x,h,c.y) }
            bridgeFaces.append((v(p,y+0.8),v(q,y+0.8),v(q+up,top),v(p+up,top),.tftOfficeGlass))
            solids.append(Solid(pts:Poly.normalized([p,q,q+axis*0.01+P2(axis.y,-axis.x)*0.08,p+P2(axis.y,-axis.x)*0.08]),y0:y,y1:top))
            for i in 0...max(1,Int(l/3.2)) {
                let c = p+axis*(l*Float(i)/Float(max(1,Int(l/3.2))))
                strut(v(c,y+0.8),v(c+up,top),0.11)
            }
            beams.append(Beam(p0:v(p+lean*0.66,y+2.0),p1:v(q+lean*0.66,y+2.0),width:0.06,height:0.06,mat:.canopy))
        }
        let nz:Float = -324.9, sz:Float = -230.85
        func rim(_ x:Float,_ z:Float) -> P2 { P2(at(x,0).x,z<1000 ? nz : sz) }
        window(rim(72,477),rim(265,477),P2(0,1)); window(rim(367,477),rim(560,477),P2(0,1))
        window(rim(854,477),rim(1046,477),P2(0,1)); window(rim(1149,477),rim(1341,477),P2(0,1))
        window(at(566,527),at(848,527),P2(0,0))
        window(rim(72,1523),rim(265,1523),P2(0,-1)); window(rim(367,1523),rim(560,1523),P2(0,-1))
        window(rim(854,1523),rim(1046,1523),P2(0,-1)); window(rim(1149,1523),rim(1341,1523),P2(0,-1))
        window(at(566,1472),at(848,1472),P2(0,0))
        for x in [bounds[0]+0.2,bounds[1]-0.2] { window(P2(x,nz),P2(x,sz),P2(0,0)) }
        // Corridor lines and closed office suites.
        let blocks:[[Float]] = [
            [72,145,597,959],[72,111,959,1040],[72,145,1040,1391],[301,331,477,563],[301,331,1437,1523],[1082,1112,477,563],[1082,1112,1437,1523],[72,265,1391,1523],[168,301,652,683],[168,301,771,927],[168,301,1072,1228],[168,301,1316,1347],
            [265,301,477,628],[331,366,477,628],[265,301,1372,1523],[331,367,1372,1523],
            [848,1046,477,596],[1046,1082,477,628],[1112,1149,477,628],[1149,1341,477,628],[1112,1341,628,771],[1112,1245,771,927],[1245,1341,771,890],
            [1119,1341,927,1072],[1112,1245,1072,1228],[1245,1341,1072,1228],[1239,1341,1228,1385],[1112,1341,1385,1523],
            [367,560,1372,1523],[560,848,1372,1472],[848,1082,1372,1523],
            [331,415,653,759],[998,1082,653,759],[331,415,1241,1347],[998,1082,1241,1347],
            [433,463,653,778],[950,980,653,778],[433,463,1222,1347],[950,980,1222,1347],[464,589,1109,1347],
            [464,499,653,684],[524,559,653,684],[561,595,653,684],[620,661,653,684],[663,704,653,684],[728,794,653,684],[818,853,653,684],[856,890,653,684],[914,949,653,684]
        ]
        for b in blocks {
            let p = simd_max(at(b[0],b[2]),P2(bounds[0]+0.4,nz+1.1)), q = simd_min(at(b[1],b[3]),P2(bounds[1]-0.4,sz-1.1))
            box(p.x,q.x,y,top,p.y,q.y,.tftPlaster)
            // Closed suites read as dark glass from the street.
            if b[2]<480 { trim(p.x,q.x,y+0.8,top,nz+1.03,nz+1.08,.darkGlass) }
            if b[3]>1520 { trim(p.x,q.x,y+0.8,top,sz-1.08,sz-1.03,.darkGlass) }
            if b[0]<75 { trim(bounds[0]+0.33,bounds[0]+0.38,y+0.8,top,p.y,q.y,.darkGlass) }
            if b[1]>1340 { trim(bounds[1]-0.38,bounds[1]-0.33,y+0.8,top,p.y,q.y,.darkGlass) }
        }
        for sx:Float in [-1,1] {
            for (x,z) in [(Float(-1),Float(-1)),(1,1)] where x==sx {
                let p = TFTPlan.axis+P2(sx*31.3,z*(z<0 ? 32.75 : 32.7))
                board("お手洗い  Restrooms",p+P2(0,z*0.1),y+2.35,z<0 ? .pi : 0,2.2,0.3)
            }
        }
        // Panel joints and closed leaves of the unlet suites.
        for x in stride(from:Float(382),through:1040,by:86) {
            let p = at(x,1372)
            leaves(P2(p.x,p.y-0.06),along:true,y,1.7,2.1,.canopy)
        }
        for z in stride(from:Float(640),through:1330,by:98) {
            let p = at(145,z)
            leaves(P2(p.x+0.06,p.y),along:false,y,1.7,2.1,.canopy)
        }
        townCores(y,top)
        // Atrium fronts: panel upstand, glass and white truss braces.
        for (v,s) in [(Float(890),Float(1)),(1109,-1)] {
            let z = at(0,v).y, x0 = at(463,0).x, x1 = at(950,0).x
            wallX(z:z,x0,x1,y,y+0.85,.canopy,t:0.24)
            wallX(z:z,x0,x1,y+0.85,top,.stationGlazing,t:0.08)
            trim(at(352,0).x,at(1062,0).x,y-0.6,y+0.85,min(z+s*0.3,z+s*0.65),max(z+s*0.3,z+s*0.65),.tftPanel)
            trim(at(352,0).x,at(1062,0).x,top-0.05,39.6,min(z+s*0.3,z+s*0.65),max(z+s*0.3,z+s*0.65),.tftPanel)
            for x in stride(from:x0,through:x1,by:3.2) { trim(x-0.04,x+0.04,y+0.85,top,z-0.08,z+0.08,.canopy) }
            for bay in [Float(-9.6),0,9.6] {
                let c = TFTPlan.axis.x+bay, w = z-s*0.55
                for e:Float in [-4.8,0,4.8] { trim(c+e-0.3,c+e+0.3,y,top,w-0.2,w+0.2,.canopy) }
                for e:Float in [-1,1] {
                    beams.append(Beam(p0:V3(c+e*4.6,y+0.1,w),p1:V3(c+e*0.3,top-0.1,w),width:0.34,height:0.5,mat:.canopy))
                }
            }
        }
        for (u,s) in [(Float(331),Float(1)),(1082,-1)] {
            let edge = at(u==331 ? 363 : 1050,0).x
            let back = at(u,0).x
            floor(Poly.rect(min(edge,back),max(edge,back),at(0,927).y,at(0,1072).y),y:y,.tftPanel,thickness:0.5,rail:false)
            overlay(Poly.rect(min(edge,back),max(edge,back),at(0,927).y,at(0,1072).y),.tftOfficeCarpet,y:y,t:0.02)
            glazedGuard(P2(edge,at(0,927).y),P2(edge,at(0,1072).y),y)
            for z:Float in [927,1072] {
                let q = at(0,z).y, lip = at(u==331 ? 352 : 1062,0).x
                glazedGuard(P2(lip,q),P2(edge,q),y)
                glazedGuard(P2(lip,q),P2(lip,z<1000 ? at(0,897).y : at(0,1103).y),y)
            }
            for z:Float in [955,1000,1045] {
                let c = P2((edge+back)/2+s*0.6,at(0,z).y)
                box(c.x-0.35,c.x+0.35,y,y+0.42,c.y-0.75,c.y+0.75,.taupeCarpet)
            }
            let vend = at(u==331 ? 342 : 1072,1067)
            box(vend.x-0.4,vend.x+0.4,y,y+1.85,vend.y-0.55,vend.y+0.55,.red)
            trim(vend.x-0.42,vend.x+0.42,y+0.9,y+1.75,vend.y-0.48,vend.y+0.48,.shopStock)
        }
        let gate = at(295,1000)
        wallZ(x:gate.x,at(0,927).y,at(0,1072).y,y,top,.tftPlaster,doors:[Door(gate.y,2.1,2.15)],t:0.14)
        // Smoking room and the reception lobby with drum stools by the window.
        let sm = at(566,527), sn = at(650,628)
        wallX(z:sn.y,sm.x,sn.x,y,top,.tftOfficeGlass,doors:[Door(sn.x-1.4,1,2.2)],t:0.1)
        wallZ(x:sn.x,sm.y,sn.y,y,top,.tftOfficeGlass,t:0.1)
        overlay(Poly.rect(sm.x,sn.x,sm.y,sn.y),.lobbyFloor,y:y+0.02,t:0.01)
        trim(sm.x,sn.x-2,y+0.95,y+1.75,sn.y+0.055,sn.y+0.06,.tftFrosted)
        trim(sm.x,sn.x,top-0.06,top-0.03,sm.y,sn.y,.dark)
        for x in stride(from:sm.x+0.6,through:sn.x,by:1.6) { trim(x-0.03,x+0.03,y,top,sn.y-0.07,sn.y+0.07,.steel) }
        board("喫煙スペース  Smoking Room",P2((sm.x+sn.x)/2,sn.y+0.1),y+2.45,south,2.6,0.3)
        overlay(Poly.rect(at(651,0).x,at(751,0).x,at(0,528).y,at(0,630).y),.tftWovenCarpet,y:y+0.02,t:0.005)
        let desk = at(806,596), end = at(866,628)
        box(desk.x,end.x-0.1,y,y+1.02,end.y-0.75,end.y-0.15,.canopy)
        trim(desk.x-0.05,end.x-0.05,y+1.02,y+1.07,end.y-0.8,end.y-0.1,.harborOak)
        board("受付  Reception",P2((desk.x+end.x)/2,end.y-0.1),y+2.35,south,2.4,0.34)
        for (i,p) in [(Float(664),Float(560)),(680,590),(696,552),(712,584),(728,556),(676,614),(706,612),(662,586),(732,586),(698,598)].enumerated() {
            let c = at(p.0,p.1), r:Float = i%2==0 ? 0.62 : 0.27
            let m = [Mat.tftGreyCarpet,.taupeCarpet,.canopy][i%3], long:Float = i%2==0 ? 1.35 : 1
            func ring(_ k:Float) -> [P2] { (0..<28).map { c+r*k*P2(long*cos(Float($0)*Float.pi/14),sin(Float($0)*Float.pi/14)) } }
            prism(ring(0.94),y,y+0.05,m)
            prism(ring(1),y+0.05,y+0.38,m)
            prism(ring(0.95),y+0.38,y+0.43,m)
            if i%4==0 {
                trim(c.x-0.17,c.x+0.17,y+0.43,y+0.53,c.y-0.07,c.y+0.07,.tftMaple)
                trim(c.x-0.15,c.x+0.15,y+0.53,y+0.66,c.y-0.05,c.y+0.05,.clippedHedge)
            }
        }
        for (x,z) in [(Float(657),Float(549)),(736,536)] {
            let c = at(x,z)
            columns(xs:[c.x],zs:[c.y],y,y+0.42,size:0.42,round:true,mat:.canopy)
            parlourPalm(V3(c.x,y+0.4,c.y),1.1)
        }
        let bar = at(656,533), stop = at(742,533)
        box(bar.x,stop.x,y+1.0,y+1.05,bar.y-0.1,bar.y+0.35,.harborOak)
        for x in stride(from:bar.x+0.4,through:stop.x-0.3,by:1.05) {
            columns(xs:[x],zs:[bar.y+0.75],y,y+0.74,size:0.05,round:true,mat:.steel)
            columns(xs:[x],zs:[bar.y+0.75],y+0.72,y+0.79,size:0.36,round:true,mat:.canopy)
        }
        for k in 0..<2 {
            let v = at(743,545+Float(k)*16)
            box(v.x-0.38,v.x+0.38,y,y+1.85,v.y-0.6,v.y+0.6,.canopy)
            trim(v.x-0.4,v.x-0.37,y+0.95,y+1.7,v.y-0.5,v.y+0.5,.shopStock)
        }
        for room in TFTPlan.rooms { conferenceRoom(room,y,top) }
        // Folding partitions between 904 and 907 run on ceiling tracks.
        for x:Float in [559.5,661.5,854.5] {
            for s:Float in [-1,1] {
                let c = at(x,0).x+s*0.13, z0 = at(0,686).y, z1 = at(0,889).y
                trim(c-0.02,c+0.02,top-0.09,top,z0,z1,.steel)
                trim(c-0.02,c+0.02,y+0.02,y+0.1,z0,z1,.dark)
                let n = 16
                for i in 0...n { let z = z0+(z1-z0)*Float(i)/Float(n); trim(c-0.012,c+0.012,y+0.1,top-0.09,z-0.012,z+0.012,.dark) }
            }
        }
        // Square ring lights in the lobby, spots along the corridors.
        for (x,z) in [(Float(670),Float(575)),(705,575),(740,612),(775,612),(670,612),(190,955),(240,955),(190,1000),(240,1000),(190,1045),(240,1045)] {
            let p = at(x,z); ringLamp(p.x,p.y,top)
        }
        for z:Float in [640,1360] {
            for x in stride(from:Float(320),through:1100,by:34) { let p = at(x,z); trim(p.x-0.12,p.x+0.12,top-0.02,top,p.y-0.12,p.y+0.12,.light) }
        }
        for x:Float in [156,316,1097] {
            for z in stride(from:Float(x==156 ? 620 : 580),through:x==156 ? 1380 : 1420,by:34) { let p = at(x,z); trim(p.x-0.12,p.x+0.12,top-0.02,top,p.y-0.12,p.y+0.12,.light) }
        }
        // Projecting ends of the long north-south corridors lead to the stairs.
        for x:Float in [316,1097] {
            for z:Float in [565,1435] {
                let p = at(x,z), s:Float = z<1000 ? -1 : 1
                box(p.x-1.42,p.x+1.42,y,top,min(p.y,p.y+s*0.2),max(p.y,p.y+s*0.2),.tftPlaster)
                leaves(P2(p.x,p.y-s*0.06),along:true,y,1,2.1,.canopy)
                board("非常口  EXIT",P2(p.x,p.y-s*0.1),y+2.38,z<1000 ? 0 : .pi,1.2,0.26)
            }
        }
        area("TFT East 9F","TFT東館 会議室・研修室",World.level(forHeight:y),Poly.rect(-257,-131,-338,-218),.outdoor)
        areas[areas.count-1].floorOverride = "9F"
    }

    private func conferenceRoom(_ room:TFTPlan.Room,_ y:Float,_ top:Float) {
        let lo = room.lo, hi = room.hi, mid = (lo+hi)/2
        func openings(_ side:Character) -> [Door] {
            room.doors.filter { $0.0==side }.map { d in
                Door(side=="n" || side=="s" ? TFTPlan.ninth(d.1,0).x : TFTPlan.ninth(0,d.1).y,room.style==5 ? 0.95 : 1.8,2.15)
            }
        }
        let atriumNorth = abs(hi.y-TFTPlan.ninth(0,890).y)<0.1, atriumSouth = abs(lo.y-TFTPlan.ninth(0,1109).y)<0.1
        let windowed = lo.y<TFTPlan.ninth(0,530).y
        if !atriumSouth && !windowed { wallX(z:lo.y,lo.x,hi.x,y,top,.tftPlaster,doors:openings("n"),t:0.14) }
        if !atriumNorth { wallX(z:hi.y,lo.x,hi.x,y,top,.tftPlaster,doors:openings("s"),t:0.14) }
        wallZ(x:lo.x,lo.y,hi.y,y,top,.tftPlaster,doors:openings("w"),t:0.14)
        wallZ(x:hi.x,lo.y,hi.y,y,top,.tftPlaster,doors:openings("e"),t:0.14)
        for (side,c) in room.doors {
            let along = side=="n" || side=="s"
            let p = along ? P2(TFTPlan.ninth(c,0).x,side=="n" ? lo.y : hi.y) : P2(side=="w" ? lo.x : hi.x,TFTPlan.ninth(0,c).y)
            let out = along ? P2(0,side=="n" ? -1 : 1) : P2(side=="w" ? -1 : 1,0)
            let w:Float = room.style==5 ? 0.95 : 1.8
            // Leaves stand open against the corridor wall.
            for s:Float in room.style==5 ? [1] : [-1,1] {
                let hinge = p-out*0.45+(along ? P2(s*w/2,0) : P2(0,s*w/2))
                trim(hinge.x-(along ? 0.025 : 0.42),hinge.x+(along ? 0.025 : 0.42),y,y+2.13,hinge.y-(along ? 0.42 : 0.025),hinge.y+(along ? 0.42 : 0.025),room.style==4 ? .tftCherry : .canopy)
            }
            board(room.name,p+out*0.1,y+2.4,atan2(out.x,out.y),1.7,0.28)
        }
        let carpet:[Mat] = [.tftBlueCarpet,.tftOfficeCarpet,.tftOfficeCarpet,.tftBlueCarpet,.tftWovenCarpet,.tftOfficeCarpet]
        overlay(Poly.rect(lo.x,hi.x,lo.y,hi.y),carpet[room.style],y:y+0.02,t:0.01)
        switch room.style {
        case 0,1,2:
            let nx = max(1,Int(((hi.x-lo.x)/3.2).rounded(.down))), nz = max(1,Int(((hi.y-lo.y)/3.2).rounded(.down)))
            for i in 0..<nx {
                for j in 0..<nz { ringLamp(mid.x+(Float(i)-Float(nx-1)/2)*3.2,mid.y+(Float(j)-Float(nz-1)/2)*3.2,top) }
            }
        case 3:
            // Folded skylight over the table: lit panes between dark ribs.
            let bays = 9, pane = (hi.x-lo.x-2.4)/Float(bays)
            for i in 0...bays {
                let x = lo.x+1.2+Float(i)*pane, y0 = top-0.03, y1 = top-0.36
                for s:Float in [-1,1] {
                    strut(V3(x,y0-0.02,mid.y+s*1.1),V3(x,y1-0.02,mid.y),0.07,.dark)
                    if i<bays {
                        let l = s<0 ? x : x+pane, r = s<0 ? x+pane : x
                        bridgeFaces.append((V3(l,y0,mid.y+s*1.1),V3(r,y0,mid.y+s*1.1),V3(r,y1,mid.y),V3(l,y1,mid.y),.light))
                    }
                    if i<bays && i%2==0 { for e:Float in [-0.13,0.13] { trim(x+0.5+e-0.08,x+0.5+e+0.08,top-0.02,top,mid.y+s*2.7-0.08,mid.y+s*2.7+0.08,.light) } }
                }
            }
            trim(lo.x+1.2,hi.x-1.2,top-0.42,top-0.35,mid.y-0.05,mid.y+0.05,.dark)
            for s:Float in [-1,1] { trim(lo.x+1,hi.x-1,top-0.18,top,mid.y+s*1.24-0.08,mid.y+s*1.24+0.08,.canopy) }
            for (x0,x1,z0,z1) in [(lo.x+0.07,hi.x-0.07,lo.y+0.07,lo.y+0.11),(lo.x+0.07,hi.x-0.07,hi.y-0.11,hi.y-0.07),(lo.x+0.07,lo.x+0.11,lo.y+0.07,hi.y-0.07)] {
                trim(x0,x1,y,y+0.95,z0,z1,.tftMarble)
                trim(x0,x1,y+0.95,y+0.98,z0,z1,.steel)
                trim(x0,x1,y+0.98,top,z0,z1,.ivory)
            }
        case 4:
            for i in 0..<3 {
                let x = lo.x+(hi.x-lo.x)*(Float(i)+0.5)/3
                trim(x-0.8,x+0.8,top-0.16,top-0.1,mid.y-0.55,mid.y+0.55,.tftTeal)
                for e:Float in [-0.35,0.35] { for f:Float in [-0.2,0.2] { trim(x+e-0.07,x+e+0.07,top-0.18,top-0.16,mid.y+f-0.07,mid.y+f+0.07,.light) } }
                trim(x-1.8,x-1.74,top-0.05,top,lo.y+0.1,hi.y-0.1,.canopy)
            }
            for x in stride(from:lo.x+1.5,through:hi.x-1,by:2.4) {
                for z in [lo.y+0.9,hi.y-0.9] { trim(x-0.09,x+0.09,top-0.02,top,z-0.09,z+0.09,.light) }
            }
            // The north wainscot sweeps down toward the door end.
            func sweep(_ i:Int) -> V3 {
                let k = Float(i)/40, t = max(0,min(1,(k-0.45)/0.35))
                return V3(lo.x+0.07+(hi.x-lo.x-0.14)*k,y+1.55-0.75*t*t*(3-2*t),lo.y+0.12)
            }
            for i in 0..<40 {
                let u = sweep(i), v = sweep(i+1)
                bridgeFaces.append((V3(u.x,y,u.z),V3(v.x,y,v.z),v,u,.tftCherry))
                strut(u,v,0.05,.tftCherry)
            }
            trim(lo.x+0.07,lo.x+0.13,y,y+1.55,lo.y+0.07,hi.y-0.07,.tftCherry)
            trim(lo.x+0.07,hi.x-0.07,y,top,hi.y-0.13,hi.y-0.07,.tftCherry)
            // Bowed display wall with a small lit picture recess.
            prism((0...8).map { i in
                let t = Float(i)/8
                return P2(mid.x-2.2+4.4*t,hi.y-0.13-0.62*sin(t*Float.pi))
            }+[P2(mid.x+2.2,hi.y-0.1),P2(mid.x-2.2,hi.y-0.1)],y,top,.tftCherry)
            trim(mid.x-0.95,mid.x+0.95,y+1.05,y+2.35,hi.y-0.8,hi.y-0.68,.ivory)
            trim(mid.x-0.46,mid.x+0.46,y+1.32,y+2.02,hi.y-0.84,hi.y-0.8,.harborOak)
            trim(mid.x-0.4,mid.x+0.4,y+1.38,y+1.96,hi.y-0.85,hi.y-0.84,.meetingArt)
        default: break
        }
        func chair(_ x:Float,_ z:Float,_ facing:P2,_ m:Mat) {
            trim(x-0.22,x+0.22,y+0.42,y+0.47,z-0.22,z+0.22,m)
            let b = P2(x,z)-facing*0.22
            let side = P2(-facing.y,facing.x)*0.22
            let l = simd_min(b-side,b+side)-P2(0.02,0.02), h = simd_max(b-side,b+side)+P2(0.02,0.02)
            trim(l.x,h.x,y+0.5,y+0.84,l.y,h.y,m)
            if room.style==3 || room.style==4 {
                // Upholstered swivel chairs on five-spoke bases.
                if room.style==4 { trim(l.x,h.x,y+0.84,y+1.08,l.y,h.y,m) }
                for e in [side,-side] {
                    let q = P2(x,z)+e*1.05, t = simd_abs(facing)*0.2+P2(0.02,0.02)
                    trim(q.x-t.x,q.x+t.x,y+0.6,y+(room.style==3 ? 0.76 : 0.64),q.y-t.y,q.y+t.y,m)
                }
                trim(x-0.03,x+0.03,y+0.1,y+0.42,z-0.03,z+0.03,.steel)
                for k in 0..<5 {
                    let g = Float(k)*1.2566
                    strut(V3(x,y+0.12,z),V3(x+0.29*cos(g),y+0.07,z+0.29*sin(g)),0.035,.steel)
                }
                return
            }
            for e in [side,-side] {
                for f:Float in [-0.17,0.17] {
                    let q = P2(x,z)+e*0.9+facing*f
                    trim(q.x-0.011,q.x+0.011,y,y+0.43,q.y-0.011,q.y+0.011,.steel)
                }
            }
        }
        func desk(_ x:Float,_ z:Float,_ along:Bool,_ m:Mat = .tftDesk) {
            let a:Float = along ? 0.9 : 0.225, b:Float = along ? 0.225 : 0.9
            box(x-a+0.02,x+a-0.02,y+0.68,y+0.715,z-b+0.02,z+b-0.02,m)
            for e:Float in [-0.72,0.72] {
                let q = along ? P2(x+e,z) : P2(x,z+e)
                trim(q.x-(along ? 0.025 : 0.21),q.x+(along ? 0.025 : 0.21),y,y+0.05,q.y-(along ? 0.21 : 0.025),q.y+(along ? 0.21 : 0.025),.steel)
                trim(q.x-0.03,q.x+0.03,y+0.05,y+0.68,q.y-0.03,q.y+0.03,.steel)
            }
        }
        switch room.style {
        case 0,1:
            // School rows face the short wall away from the main window bay.
            let long = hi.x-lo.x > hi.y-lo.y
            let depth = long ? hi.x-lo.x : hi.y-lo.y, breadth = long ? hi.y-lo.y : hi.x-lo.x
            let start:Float = 3, rows = Int((depth-start-(atriumNorth ? 4 : 1.6))/1.35)
            let blocks = max(1,Int((breadth-1.8)/2.55))
            for r in 0..<rows {
                for c in 0..<blocks {
                    let t = start+Float(r)*1.35, b = breadth/2+(Float(c)-Float(blocks-1)/2)*2.5
                    if (atriumNorth || atriumSouth) && t>depth-1.7 { continue }
                    // Keep every room door clear along the back rows.
                    let p = long ? P2(hi.x-t,lo.y+b) : (atriumSouth ? P2(lo.x+b,lo.y+t) : P2(lo.x+b,hi.y-t))
                    if atriumNorth && p.y<lo.y+3.7 { continue }
                    let blocked = room.doors.contains { side,v in
                        let q = side=="n" || side=="s" ? P2(TFTPlan.ninth(v,0).x,side=="n" ? lo.y : hi.y) : P2(side=="w" ? lo.x : hi.x,TFTPlan.ninth(0,v).y)
                        return simd_distance(p,q)<2.5
                    }
                    if blocked { continue }
                    desk(p.x,p.y,!long)
                    let face = long ? P2(1,0) : P2(0,atriumSouth ? -1 : 1)
                    for e:Float in [-0.6,0,0.6] {
                        let q = p-face*0.52+(long ? P2(0,e) : P2(e,0))
                        chair(q.x,q.y,face,.tftChair)
                    }
                }
            }
        case 2,3,4:
            let hx = (hi.x-lo.x)/2-2.3, ends = max(1,Int((hi.y-lo.y-3.55)/1.82)), hz = Float(ends)*0.91-0.225
            let m:Mat = room.style==2 ? .tftDesk : .dark, seat:Mat = room.style==4 ? .taupeCarpet : .tftChair
            for s:Float in [-1,1] {
                let nx = max(1,Int(hx*2/1.85)), nz = ends
                for i in 0..<nx {
                    let x = mid.x+(Float(i)-Float(nx-1)/2)*1.82
                    desk(x,mid.y+s*hz,true,m)
                    for e:Float in [-0.45,0.45] { chair(x+e,mid.y+s*(hz+0.55),P2(0,-s),seat) }
                }
                for i in 0..<nz {
                    let z = mid.y+(Float(i)-Float(nz-1)/2)*1.82, x = mid.x+s*(Float(nx)*0.91+0.225)
                    desk(x,z,false,m)
                    for e:Float in [-0.45,0.45] { chair(x+s*0.55,z+e,P2(-s,0),seat) }
                }
            }
        default:
            let m:Mat = room.name.hasSuffix("1") ? .creamLeather : .blackLeather
            box(lo.x+0.3,lo.x+1.05,y,y+0.42,mid.y-1,mid.y+0.8,m)
            box(lo.x+0.3,lo.x+0.5,y,y+0.8,mid.y-1,mid.y+0.8,m)
            box(hi.x-1,hi.x-0.3,y,y+0.42,mid.y-0.9,mid.y-0.1,m)
            box(hi.x-0.5,hi.x-0.3,y,y+0.8,mid.y-0.9,mid.y-0.1,m)
            trim(mid.x-0.3,mid.x+0.3,y+0.38,y+0.42,mid.y-0.9,mid.y+0.5,.harborOak)
            ringLamp(mid.x,mid.y-1,top)
        }
    }

    private func townLinks() {
        let d = World.deck
        // Covered bridge between the west doors and TFT Hall.
        let z0:Float = -281, z1:Float = -274.9
        floor(Poly.rect(-280.5,-255,z0,z1),y:d,.tftPanel,thickness:0.95,rail:false)
        overlay(Poly.rect(-280.5,-255,z0,z1),.tftGranite,y:d,t:0.03)
        area("TFT Skybridge","TFT連絡橋",1,Poly.rect(-280.5,-257.6,z0,z1),.outdoor)
        for z in [z0+0.1,z1-0.1] {
            glazedGuard(P2(-280.4,z),P2(-257.7,z),d)
            for i in 0..<8 {
                let x = Float(-280.4)+Float(i)*3.18, n = x+3.18
                strut(V3(x,d+3.1,z),V3(n,d+3.1,z),0.16)
                strut(V3(x,d+4.2,z),V3(n,d+4.2,z),0.16)
                strut(V3(x,d+3.1,z),V3(x+1.59,d+4.2,z),0.1)
                strut(V3(x+1.59,d+4.2,z),V3(n,d+3.1,z),0.1)
                if i%2==0 { box(x-0.1,x+0.1,d,d+3.1,z-0.1,z+0.1,.canopy,solid:false) }
            }
        }
        for i in 0..<16 {
            let x = Float(-280.4)+Float(i)*1.59
            bridgeFaces.append((V3(x,d+4.3,z0-0.4),V3(x+1.59,d+4.3,z0-0.4),V3(x+1.59,d+4.75,(z0+z1)/2),V3(x,d+4.75,(z0+z1)/2),.tftCanopyGlass))
            bridgeFaces.append((V3(x,d+4.75,(z0+z1)/2),V3(x+1.59,d+4.75,(z0+z1)/2),V3(x+1.59,d+4.3,z1+0.4),V3(x,d+4.3,z1+0.4),.tftCanopyGlass))
            strut(V3(x,d+4.3,z0-0.3),V3(x,d+4.72,(z0+z1)/2),0.08)
            strut(V3(x,d+4.72,(z0+z1)/2),V3(x,d+4.3,z1+0.3),0.08)
        }
        for z in [z0+0.7,z1-0.7] { columns(xs:[-268],zs:[z],0,d-0.9,size:0.9,round:true,mat:.concrete) }
        // West landing under the projecting office bay.
        floor(Poly.rect(-257.6,-255,-287,-269.1),y:d,.tftPanel,thickness:0.75,rail:false)
        overlay(Poly.rect(-257.6,-255,-287,-269.1),.tftGranite,y:d,t:0.03)
        glazedGuard(P2(-257.5,-286.9),P2(-257.5,z0),d); glazedGuard(P2(-257.5,z1),P2(-257.5,-269.2),d)
        for z:Float in [-286.9,-269.2] { glazedGuard(P2(-257.5,z),P2(-255,z),d) }
        // Uncovered southern link to the west building's corner.
        floor(Poly.rect(-281,-255,-222.6,-217),y:d,.tftPanel,thickness:0.95,rail:false)
        overlay(Poly.rect(-281,-255,-222.6,-217),.stationPavers,y:d,t:0.02)
        for z:Float in [-222.5,-217.1] { glazedGuard(P2(-280.4,z),P2(-255,z),d) }
        for z:Float in [-221.6,-218] { columns(xs:[-268],zs:[z],0,d-0.9,size:0.8,round:true,mat:.concrete) }
        area("TFT Link Deck","TFT連絡デッキ",1,Poly.rect(-280.5,-257.6,-222.6,-217),.outdoor,label:false)
        // East porch: escalator pair and stair to the park side.
        floor(Poly.rect(-134.5,-131.2,-286.7,-268.4),y:d,.tftPanel,thickness:0.75,rail:false)
        overlay(Poly.rect(-134.5,-131.2,-286.7,-268.4),.tftGranite,y:d,t:0.03)
        escalator(from:P2(-121.4,-280.6),to:P2(-131.2,-280.6),y0:0,y1:d,lanes:2)
        stairs(from:P2(-121.4,-275.4),to:P2(-131.2,-275.4),width:5.6,y0:0,y1:d,finish:.southStone)
        for (p,q) in [(Float(-286.6),Float(-282.4)),(-278.7,-278.3),(-272.5,-268.5)] { glazedGuard(P2(-131.3,p),P2(-131.3,q),d) }
        for z:Float in [-286.6,-268.5] { glazedGuard(P2(-134.5,z),P2(-131.3,z),d) }
        // Winged porch roof from the section drawing.
        for (z,s) in [(Float(-277.55),Float(-1)),(-277.55,1)] {
            bridgeFaces.append((V3(-134.5,10.9,z),V3(-134.5,11.6,z+s*9.2),V3(-120.6,12.2,z+s*9.2),V3(-120.6,11.4,z),.tftPanel))
            bridgeFaces.append((V3(-134.5,11.2,z),V3(-120.6,11.7,z),V3(-120.6,12.4,z+s*9.2),V3(-134.5,11.8,z+s*9.2),.tftPanel))
        }
        for z:Float in [-285.4,-269.7] {
            for x:Float in [-130.8,-122.6] { columns(xs:[x],zs:[z],0,11.7,size:0.42,round:true,mat:.canopy) }
        }
        sign("TFTビル   TOKYO FASHION TOWN",-120.55,11.75,-277.55,yaw:east,width:8,height:0.6)
        // North-east corner escalator and stair beneath the swept canopy.
        floor(Poly.rect(-134.5,-127.6,-330.6,-327.2),y:d,.tftPanel,thickness:0.75,rail:false)
        overlay(Poly.rect(-134.5,-127.6,-330.6,-327.2),.pierTimber,y:d,t:0.03)
        escalator(from:P2(-129.2,-341.1),to:P2(-129.2,-330.6),y0:0,y1:d,lanes:2)
        stairs(from:P2(-132.5,-341.1),to:P2(-132.5,-330.6),width:2.4,y0:0,y1:d,hollow:true)
        glazedGuard(P2(-134.5,-327.3),P2(-127.7,-327.3),d); glazedGuard(P2(-127.7,-330.5),P2(-127.7,-327.3),d)
        for k in 0..<8 {
            func p(_ i:Int) -> V3 { let t = Float(i)/8; return V3(0,9.1+2.1*t*t,-326.8-17*t) }
            let u = p(k), v = p(k+1)
            bridgeFaces.append((V3(-135,u.y,u.z),V3(-126.4,u.y+0.5,u.z),V3(-126.4,v.y+0.5,v.z),V3(-135,v.y,v.z),.tftPanel))
            bridgeFaces.append((V3(-135,u.y-0.28,u.z),V3(-135,v.y-0.28,v.z),V3(-126.4,v.y+0.3,v.z),V3(-126.4,u.y+0.3,u.z),.steel))
        }
        columns(xs:[-127.2],zs:[-328,-336],0,10.2,size:0.38,round:true,mat:.canopy)
        area("TFT East Porch","TFT東館 出入口",1,Poly.rect(-131.3,-120.4,-344,-268),.outdoor,label:false)
        // Station lift tower at the south-east corner of the terrace.
        box(-133.4,-130.3,0,d+3.4,-216.8,-213.7,.tftOfficeGlass)
        box(-133.6,-130.1,d+3.4,d+3.7,-217,-213.5,.tftPanel,solid:false)
        for x:Float in [-133.4,-130.3] { for z:Float in [-216.8,-213.7] { trim(x-0.12,x+0.12,0,d+3.4,z-0.12,z+0.12,.canopy) } }
        sign("ゆりかもめ  東京ビッグサイト駅  EV",-131.85,2.7,-213.55,yaw:south,width:2.8,height:0.34)
    }

    private func townWest() {
        let d = World.deck, top:Float = 14.1
        func at(_ x:Float,_ z:Float) -> P2 { TFTPlan.west(x,z) }
        func piece(_ b:[Float],_ y0:Float,_ y1:Float,_ m:Mat,solid:Bool = true) {
            let p = at(b[1],b[2]), q = at(b[0],b[3])
            box(p.x,q.x,y0,y1,p.y,q.y,m,solid:solid)
        }
        // Podium, truck ramp and the open promenade around the halls.
        // The truck lane and both bays lie one metre below the hall floor.
        func sunk(_ x0:Float,_ x1:Float,_ y0:Float,_ y1:Float) -> [Float] { let p = at(x1,y0), q = at(x0,y1); return [p.x,q.x,p.y,q.y] }
        let bays:[(Float,Float)] = [(690,850),(1120,1279)], yard = d-1
        let docks = bays.flatMap { [sunk($0.0,$0.1,459,578),sunk($0.0+29,$0.1-27,578,606)] }, lane = sunk(258,1696,380,459)
        slabPieces(-331,-284.4,-333.6,-221.6,holes:docks+[lane]) { prism($0,0,d-0.75,.tftPanel) }
        for b in docks { box(b[0],b[1],0,yard-0.3,b[2],b[3],.tftPanel) }
        for b in docks+[lane] {
            floor(Poly.rect(b[0],b[1],b[2],b[3]),y:yard,.slab,thickness:0.3,rail:false)
            overlay(Poly.rect(b[0],b[1],b[2],b[3]),.yardAsphalt,y:yard,t:0.02)
        }
        slabPieces(-337,-280.4,-339.1,-217,holes:docks+[lane]) { floor($0,y:d,.slab,thickness:0.75,rail:false) }
        slabPieces(-337,-280.4,-339.1,-217,holes:[[-330.4,-284.8,-333.8,-222.2],lane]) { overlay($0,.stationPavers,y:d,t:0.02) }
        for (x0,x1) in [(Float(288),Float(262)),(1670,1696)] {
            stairs(from:at(x0,390),to:at(x1,390),width:1.4,y0:yard,y1:d,finish:.concrete)
            let z = at(x0>x1 ? 258 : 1696,0).y
            glazedGuard(P2(-335.1,z),P2(-330.9,z),d)
        }
        for (x0,x1) in bays {
            for x in [x0+9,x1-11] { stairs(from:at(x,560),to:at(x,578),width:0.74,y0:yard,y1:d,finish:.concrete) }
            for x in stride(from:x0+38,through:x1-34,by:17) {
                let p = at(x,606); trim(p.x-0.12,p.x,d-0.5,d-0.12,p.y-0.2,p.y+0.2,.dark)
            }
        }
        for x in stride(from:Float(-334),through:-281,by:9.6) {
            for z:Float in [-336.6,-219.4] { columns(xs:[x],zs:[z],0,d-0.75,size:0.8,round:true,mat:.concrete) }
        }
        glazedGuard(P2(-280.5,-339),P2(-280.5,-281),d); glazedGuard(P2(-280.5,-274.9),P2(-280.5,-222.6),d)
        for z:Float in [-339,-217.1] { glazedGuard(P2(-337,z),P2(-280.5,z),d) }
        box(-337.1,-336.85,d-0.75,d+1.5,-339,-217,.southConcrete)
        slabPieces(-330.4,-284.8,-333.8,-222.2,holes:[]) { overlay($0,.tftFoyerCarpet,y:d,t:0.03) }
        // Tiled vestibule and lift halls.
        for r in [[Float(812),Float(1159),Float(897),Float(1081)]] { piece(r,d+0.03,d+0.045,.tftGranite,solid:false) }
        for b in TFTPlan.westClosed { piece(b,d,top,.tftPlaster) }
        let steps:[(Float,Float)] = [(1227,923),(1253,923),(1253,944),(1275,944),(1275,963),(1292,963),(1292,1081)]
        for i in 0..<steps.count-1 {
            let p = at(steps[i].0,steps[i].1), q = at(steps[i+1].0,steps[i+1].1)
            if i==0 { wall(p,q,d,top,.tftPlaster,doors:[Door(simd_distance(p,q)/2,1.1,2.2)],t:0.14) } else { wall(p,q,d,top,.tftPlaster,t:0.14) }
        }
        do {
            let p = at(727,907), q = at(773,907)
            wall(p,q,d,top,.tftPlaster,doors:[Door(simd_distance(p,q)/2,1.1,2.2)],t:0.14)
        }
        for r in [[Float(727),Float(773),Float(908),Float(980)],[1227,1253,930,1030],[1264,1292,966,1081]] {
            piece(r,d+0.03,d+0.045,.tftGreyCarpet,solid:false)
            piece(r,d+2.7,d+2.75,.tftCeiling,solid:false)
            let c = at((r[0]+r[1])/2,(r[2]+r[3])/2); ringLamp(c.x,c.y,d+2.7)
        }
        for b in [[Float(922),Float(932),Float(885),Float(978)],[1040,1050,885,978]] { piece(b,d,d+4.4,.dark) }
        // Lift fronts, organiser rooms and lavatory entrances.
        for y:Float in [929,965,1003] {
            for (x,s) in [(Float(812),Float(-1)),(1159,1)] { leaves(at(x,y)+P2(0,s*0.06),along:true,d,1.1,2.2) }
        }
        for (x,y,w,s) in [(Float(774),Float(698),Float(1.8),Float(-1)),(818,697,1.1,1),(1157,665,1.1,-1),(1157,699,1.1,-1),(1194,698,1.8,1)] {
            leaves(at(x,y)+P2(0,s*0.06),along:true,d,w,2.3)
            board(w>1.5 ? "荷物用エレベーター" : "EV",at(x,y)+P2(0,s*0.1),d+2.65,s<0 ? .pi : 0,w>1.5 ? 1.7 : 0.7,0.26)
        }
        for (name,x) in [("EV",Float(830)),("EV",1138)] { board(name,at(x,908)+P2(-0.1,0),d+2.6,-.pi/2,1,0.4) }
        board("主催者控室",at(750,908)+P2(-0.1,0),d+2.4,-.pi/2,1.4,0.3)
        board("主催者控室",at(1240,922)+P2(-0.1,0),d+2.4,-.pi/2,1.4,0.3)
        for (name,y) in [("女子お手洗い",Float(620)),("男子お手洗い",690)] {
            board(name,at(1624,y)+P2(0,0.1),d+2.45,south,2,0.34)
            leaves(at(1624,y)+P2(0,0.05),along:true,d,1.2,2.2,.dark)
        }
        for x:Float in [796,1175] { leaves(at(x,754)+P2(0.06,0),along:false,d,1.8,2.3,.harborOak) }
        leaves(at(716,736)+P2(0.06,0),along:false,d,1.1,2.2,.harborOak)
        // Folded timber screens facing the entrance.
        for (x0,x1) in [(Float(865),Float(956)),(1017,1109)] {
            piece([x0,x1,794,801],d,d+3.2,.tftCherry)
            let n = 8
            for i in 0..<n {
                let a = at(x0+(x1-x0)*Float(i)/Float(n),801), b = at(x0+(x1-x0)*Float(i+1)/Float(n),801), m = (a+b)/2+P2(0.4,0)
                prism([a,b,m],d,d+3.2,i%2==0 ? .tftCherry : .southTimber,solid:false)
            }
        }
        sign("←  1000        TFT HALL        300 · 500  →",at(985,801).x+0.7,d+3.75,-278,yaw:east,width:9.4,height:0.62)
        // Glass and doors: vestibule, foyer front, two end exits.
        let head = d+4.4
        func glazed(_ p:P2,_ q:P2,_ doors:[Float],_ high:Float,_ width:Float = 3.4) {
            let l = simd_distance(p,q), axis = (q-p)/l
            wall(p,q,d,high,.tftOfficeGlass,doors:doors.map { Door($0*l,width,2.4) },t:0.1)
            let n = max(1,Int((l/1.6).rounded()))
            for i in 0...n {
                let c = p+axis*(l*Float(i)/Float(n))
                if doors.contains(where: { abs($0*l-l*Float(i)/Float(n))<width/2-0.05 }) { continue }
                trim(c.x-0.05,c.x+0.05,d,high,c.y-0.05,c.y+0.05,.steel)
            }
            for y in stride(from:d+2.45,through:high-0.2,by:1.9) {
                beams.append(Beam(p0:V3(p.x,y,p.y),p1:V3(q.x,y,q.y),width:0.08,height:0.08,mat:.steel))
            }
        }
        glazed(at(932,964),at(1040,964),[0.5],head,5.2)
        glazed(at(932,1015),at(1040,1015),[0.5],head,5.2)
        for (x0,x1) in [(Float(868),Float(922)),(1050,1105)] { glazed(at(x0,978),at(x1,978),[0.5],head,2); glazed(at(x0,1015),at(x1,1015),[],head) }
        for x:Float in [932,1040] { glazed(at(x,978),at(x,1015),[],head) }
        glazed(at(237,1081),at(690,1081),[],top)
        glazed(at(690,1081),at(726,1081),[0.5],top,1.9)
        glazed(at(1292,1081),at(1737,1081),[0.277],top,3.4)
        glazed(at(1737,893),at(1737,1081),[],top)
        glazed(at(232,968),at(232,1081),[],top)
        glazed(at(245,915),at(245,968),[0.5],top,3.4)
        glazed(at(1694,823),at(1694,893),[0.5],top,3.4)
        piece([1604,1737,888,894],d,d+3.6,.tftCherry)
        piece([1604,1737,888,894],d+3.6,top,.tftPlaster)
        piece([229,245,905,915],d,top,.tftPlaster)
        for x:Float in [849,1105] { piece([x,x+18,1062,1081],0,top,.dark) }
        piece([868,1105,1015,1081],d+5.1,top,.tftPanel,solid:false)
        // Columns: polished rounds in the foyer, square piers at the glass.
        for x:Float in [250,338,424,511,596,684,1286,1371,1458,1546,1632,1716] {
            let p = at(x,1068); box(p.x-0.45,p.x+0.45,d,top,p.y-0.45,p.y+0.45,.southStone)
        }
        for p in [at(1286,897),at(1716,986),at(250,986)] { box(p.x-0.45,p.x+0.45,d,top,p.y-0.45,p.y+0.45,.southStone) }
        for x:Float in [1286,1631] { let p = at(x,986); columns(xs:[p.x],zs:[p.y],d,top,size:1.12,round:true,mat:.southStone) }
        // Ceilings: flat over the lobby, stepped and lit over the foyer.
        let low = d+4.45
        piece([690,1290,754,1015],low,low+0.12,.tftCeiling,solid:false)
        for x in stride(from:Float(710),through:1275,by:43) {
            for y:Float in [775,835,868] { let p = at(x,y); trim(p.x-0.13,p.x+0.13,low-0.03,low,p.y-0.13,p.y+0.13,.light) }
        }
        piece([237,690,1024,1081],low,low+0.12,.tftCeiling,solid:false)
        piece([1589,1624,481,888],low,low+0.12,.tftCeiling,solid:false)
        piece([1624,1737,823,888],low,low+0.12,.tftCeiling,solid:false)
        for x in stride(from:Float(250),through:680,by:43) { let p = at(x,1050); trim(p.x-0.13,p.x+0.13,low-0.03,low,p.y-0.13,p.y+0.13,.light) }
        let foyer:[Float] = [1292,1737,870,1081]
        for k in 0..<6 {
            let i = 16+Float(k)*8, y = low+Float(k)*0.55
            let o = [foyer[0]+i,foyer[1]-i,foyer[2]+i,foyer[3]-i], b = k==0 ? foyer : [o[0]-8,o[1]+8,o[2]-8,o[3]+8]
            for r in [[b[0],o[0],b[2],b[3]],[o[1],b[1],b[2],b[3]],[o[0],o[1],b[2],o[2]],[o[0],o[1],o[3],b[3]]] { piece(r,y,y+0.1,.canopy,solid:false) }
            for r in [[o[0]-1.2,o[0],o[2],o[3]],[o[1],o[1]+1.2,o[2],o[3]],[o[0],o[1],o[2]-1.2,o[2]],[o[0],o[1],o[3],o[3]+1.2]] {
                piece(r,y,y+0.55,.canopy,solid:false)
                piece(r,y-0.02,y,.tftUplight,solid:false)
            }
        }
        piece([1348,1681,926,1025],low+3.3,low+3.4,.canopy,solid:false)
        for i in 1..<6 { piece([1348+Float(i)*55.5-2,1348+Float(i)*55.5+2,926,1025],low+3.05,low+3.3,.canopy,solid:false) }
        // Timber wall panels, tea lounge bar and window benches.
        piece([1322,1510,870,872],d,d+2.7,.tftCherry,solid:false)
        piece([1538,1589,870,872],d,d+2.7,.tftCherry,solid:false)
        let bar = at(1674,895)
        prism((0...14).map { i in
            let g = Float(i)/14*Float.pi
            return bar+P2(3.1*sin(g),-2.7*cos(g))
        },d,d+1.02,.tftCherry)
        for (x,y) in [(Float(1665),Float(970)),(1700,970),(1665,1005),(1700,1005),(1665,1040),(1700,1040)] { let p = at(x,y); cafeTable(p.x,p.y,d,.dark) }
        for y0:Float in [905,1012] { piece([1629,1633,y0,y0+52],d,d+1.5,.tftOfficeGlass) }
        for x:Float in [1328,1500,1588] {
            let p = at(x,1064)
            box(p.x-0.3,p.x+0.3,d+0.36,d+0.44,p.y-1.4,p.y+1.4,.blackLeather)
            for e:Float in [-1.1,1.1] { trim(p.x-0.2,p.x+0.2,d,d+0.36,p.y+e-0.04,p.y+e+0.04,.steel) }
        }
        // Loading docks between the halls, a metre below the hall floor.
        for (x0,x1,name) in [(Float(690),Float(850),"HALL 1000 · HALL 300  搬入口"),(1120,1279,"HALL 500  搬入口")] {
            for b in [[x0,x0+29,578,606],[x1-27,x1,578,606],[x0,x1,606,672]] { piece(b,d+0.03,d+0.05,.southConcrete,solid:false) }
            for b in [[x0+29,x1-27,606,608],[x0+27,x0+29,578,608],[x1-27,x1-25,578,608]] { piece(b,d+0.05,d+0.06,.safetyYellow,solid:false) }
            piece([x0,x1,466,672],d+4.4,d+4.5,.southConcrete,solid:false)
            for x in stride(from:x0+20,through:x1-15,by:30) { let p = at(x,560); trim(p.x-0.14,p.x+0.14,d+4.36,d+4.4,p.y-0.14,p.y+0.14,.light) }
            piece([x0,x1,459,481],d+4.5,top,.tftPanel)
            board(name,at((x0+x1)/2,459)+P2(-0.12,0),d+4.95,-.pi/2,6,0.5)
        }
        // Fitting rooms: mirror wall and long counter.
        for r in [[Float(237),Float(330),Float(481),Float(638)],[858,893,481,587],[1552,1730,481,556]] {
            piece(r,d+0.03,d+0.045,.lobbyFloor,solid:false)
            piece(r,d+2.8,d+2.9,.tftCeiling,solid:false)
            piece([r[0]+4,r[1]-4,r[2]+1,r[2]+8],d+0.72,d+0.76,.harborMaple)
            piece([r[0]+4,r[1]-4,r[2],r[2]+1],d+0.9,d+2,.plazaChrome,solid:false)
            let p = at((r[0]+r[1])/2,(r[2]+r[3])/2); ringLamp(p.x,p.y,d+2.8)
        }
        // Upper cladding of the podium and the glazed corner screens.
        for (x0,x1) in [(Float(229),Float(690)),(850,1120),(1279,1737)] { piece([x0,x1,455,459],d,14.6,.tftPanel,solid:false) }
        area("TFT West Foyer","TFT西館 ロビー・ホワイエ",1,Poly.rect(-337,-280.5,-339.2,-217),.outdoor)
    }

    private func townHalls() {
        let d = World.deck
        func at(_ x:Float,_ z:Float) -> P2 { TFTPlan.west(x,z) }
        // Hall floor rectangles on the evacuation map, with published CH.
        let plans:[(Int,[Float],Mat,Mat)] = [(1000,[344,662,481,1003],.tftAcoustic,.tftHallCarpet),(300,[903,1106,481,727],.tftChecker,.tftHallCarpet),
                                             (500,[1293,1538,481,814],.tftMaple,.tftMapleFloor)]
        for (n,b,skin,carpet) in plans {
            let p = at(b[1],b[2]), q = at(b[0],b[3])
            overlay(Poly.rect(p.x,q.x,p.y,q.y),carpet,y:d+0.03,t:0.015)
            areas.insert(Area(name:"TFT Hall "+String(n),jp:"TFTホール"+String(n),level:1,pts:Poly.rect(p.x,q.x,p.y,q.y),zone:.outdoor),at:0)
            let lining = d+8.2
            // Openings follow the door swings on each 1:200 hall plan.
            var south:[Door] = [], north:[Door] = [], east:[Door] = []
            func gx(_ y0:Float,_ y1:Float,_ h:Float = 2.6) -> Door { Door((at(0,y0).x+at(0,y1).x)/2,abs(at(0,y1).x-at(0,y0).x)-0.1,h) }
            func gz(_ x0:Float,_ x1:Float) -> Door { Door((at(x0,0).y+at(x1,0).y)/2,abs(at(x1,0).y-at(x0,0).y)-0.1,2.6) }
            if n==1000 {
                south = [gx(497,532),gx(913,969)]; north = [gx(577,627,3.4),gx(768,795),gx(831,880),gx(908,958)]; east = [gz(388,416),gz(604,630)]
            } else if n==300 {
                south = [gx(485,510),gx(587,635,3.4)]; north = [gx(587,637,3.4)]; east = [gz(903,930),gz(1079,1106)]
            } else {
                south = [gx(587,636,3.4),gx(754,781)]; north = [gx(503,528),gx(756,782)]; east = [gz(1293,1322),gz(1510,1538)]
            }
            wallX(z:q.y,p.x,q.x,d,lining,skin,doors:south,t:0.16)
            wallX(z:p.y,p.x,q.x,d,lining,skin,doors:north,t:0.16)
            wallZ(x:p.x,p.y,q.y,d,lining,skin,t:0.16)
            wallZ(x:q.x,p.y,q.y,d,lining,skin,doors:east,t:0.16)
            for (doors,z) in [(south,q.y),(north,p.y)] {
                for g in doors { trim(g.center-0.4,g.center+0.4,d+g.height+0.1,d+g.height+0.36,z-0.12,z+0.12,.eastExitLight) }
            }
            // Black upper volume, truss downstands and the pipe grid.
            let sky = d+8.5
            if n != 500 {
                for (x0,x1,z0,z1) in [(p.x,q.x,p.y,p.y+0.04),(p.x,q.x,q.y-0.04,q.y),(p.x,p.x+0.04,p.y,q.y),(q.x-0.04,q.x,p.y,q.y)] { trim(x0,x1,lining,14.1,z0,z1,.tftBlack) }
                trim(p.x,q.x,14.0,14.1,p.y,q.y,.tftBlack)
                for x in stride(from:p.x+5.7,through:q.x-1,by:6.35) { trim(x-0.6,x+0.6,13.4,14.0,p.y,q.y,.dark) }
                for x in stride(from:p.x+0.9,through:q.x-0.5,by:1.9) {
                    trim(x-0.03,x+0.03,sky-0.65,sky-0.59,p.y+0.8,q.y-0.8,.steel)
                    if Int((x-p.x)/1.9)%2==0 {
                        for z in stride(from:p.y+1.3,through:q.y-1,by:n==300 ? 1.45 : 1.9) { trim(x-0.11,x+0.11,sky-0.88,sky-0.65,z-0.11,z+0.11,.light) }
                    }
                }
                for z in stride(from:p.y+3.2,through:q.y-2,by:4.7) { trim(p.x,q.x,sky-0.05,sky,z-0.06,z+0.06,.dark) }
            }
        }
        // Hall 1000 paired stone pilasters with uplit heads.
        let h = plans[0].1, a = at(h[1],h[2]), b = at(h[0],h[3])
        func pilaster(_ p:P2,_ along:Bool,_ s:Float) {
            for e:Float in [-0.42,0.42] {
                let c = along ? p+P2(e,s*0.17) : p+P2(s*0.17,e)
                let hx:Float = along ? 0.31 : 0.17, hz:Float = along ? 0.17 : 0.31
                box(c.x-hx,c.x+hx,d,d+4.75,c.y-hz,c.y+hz,.southStone)
                trim(c.x-hx*0.8,c.x+hx*0.8,d+4.75,d+4.8,c.y-hz*0.7,c.y+hz*0.7,.light)
                trim(c.x-hx*0.9,c.x+hx*0.9,d+4.8,d+5.5,c.y-(along ? 0.02 : hz*0.9)-s*(along ? 0.12 : 0),c.y+(along ? 0.02 : hz*0.9)-s*(along ? 0.12 : 0),.tftUplight)
            }
        }
        for y:Float in [557,641,727,812,896,983] {
            let x = at(0,y).x
            for (z,s) in [(a.y+0.08,Float(1)),(b.y-0.08,-1)] { pilaster(P2(x,z),true,s) }
        }
        for x:Float in [424,511,596] {
            let z = at(x,0).y
            pilaster(P2(a.x+0.08,z),false,1); pilaster(P2(b.x-0.08,z),false,-1)
        }
        for y in stride(from:d+0.95,through:d+7.6,by:2.2) {
            for z in [a.y+0.1,b.y-0.1] { trim(a.x,b.x,y,y+0.05,z-0.03,z+0.03,.steel) }
        }
        // Hall 300 control window and timber dado line.
        let t = plans[1].1, t0 = at(t[1],t[2]), t1 = at(t[0],t[3])
        trim(t1.x-0.12,t1.x-0.06,d+4.5,d+5.6,t0.y+3.6,t1.y-3.6,.darkGlass)
        for z in [t0.y+0.1,t1.y-0.1] { trim(t0.x,t1.x,d,d+0.3,z-0.03,z+0.03,.steel) }
        // Hall 500 timber room: raking dark steel masts, slatted bays and
        // thirty lit coffers east of the stage bay.
        let f = plans[2].1, f0 = at(f[1],f[2]), f1 = at(f[0],f[3]), roof = d+7.3
        trim(f0.x,f1.x,roof+0.85,roof+0.95,f0.y,f1.y,.tftMaple)
        for (z,s) in [(f0.y,Float(1)),(f1.y,-1)] {
            for i in 0...6 {
                let x = f0.x+1.2+Float(i)*3.85
                beams.append(Beam(p0:V3(x,d,z+s*0.18),p1:V3(x,roof,z+s*1.35),width:0.24,height:0.34,mat:.tftMast))
                beams.append(Beam(p0:V3(x+0.42,d,z+s*0.18),p1:V3(x+0.42,roof,z+s*1.35),width:0.1,height:0.2,mat:.tftMast))
                if i<6 && ![2].contains(i) {
                    let l = x+0.7, r = x+3.5
                    func w(_ x:Float,_ y:Float,_ depth:Float) -> V3 { V3(x,y,z+s*depth) }
                    bridgeFaces.append((w(l,d+0.35,0.1),w(r,d+0.35,0.1),w(r,roof,1.2),w(l,roof,1.2),.tftMaple))
                    for k in 0..<20 {
                        let y = d+0.6+Float(k)*0.2, depth = 0.14+(y-d-0.35)/7.7*1.1
                        beams.append(Beam(p0:w(l+0.12,y,depth),p1:w(r-0.12-Float(k)*0.055,y,depth),width:0.05,height:0.07,mat:.harborOak))
                    }
                }
            }
        }
        let cx = (f1.x-f0.x-5.1)/6, cz = (f1.y-f0.y-2.6)/5
        for i in 0..<6 {
            for j in 0..<5 {
                let x = f1.x-0.5-cx*(Float(i)+0.5), z = f0.y+1.3+cz*(Float(j)+0.5)
                for k in 0..<4 {
                    let e = Float(k)*0.34, y = roof+Float(k)*0.17, ox = cx/2-0.06-e, oz = cz/2-0.06-e
                    for s:Float in [-1,1] {
                        trim(x-ox,x+ox,y,y+0.18,z+s*(oz-0.17)-0.17,z+s*(oz-0.17)+0.17,k%2==0 ? .tftMaple : .harborMaple)
                        trim(x+s*(ox-0.17)-0.17,x+s*(ox-0.17)+0.17,y,y+0.18,z-oz,z+oz,k%2==0 ? .tftMaple : .harborMaple)
                    }
                }
                trim(x-0.52,x+0.52,roof+0.5,roof+0.66,z-0.52,z+0.52,.dark)
                for u:Float in [-0.26,0.26] { for v:Float in [-0.26,0.26] { trim(x+u-0.14,x+u+0.14,roof+0.47,roof+0.5,z+v-0.14,z+v+0.14,.light) } }
            }
            let x = f1.x-0.5-cx*Float(i)
            trim(x-0.05,x+0.05,roof-0.08,roof,f0.y,f1.y,.tftMast)
        }
        // Control room windows and the retractable seating store.
        trim(f1.x-0.2,f1.x-0.08,d+4.6,d+4.9,f0.y,f1.y,.harborMaple)
        for (z,w) in [((f0.y+f1.y)/2,Float(2)),(f0.y+3.4,1.1),(f1.y-3.4,1.1)] { trim(f1.x-0.16,f1.x-0.07,d+5.6,d+6.9,z-w,z+w,.darkGlass) }
        for i in 0..<14 { let z = f0.y+2.2+Float(i)*1.05; trim(f1.x-0.11,f1.x-0.07,d+0.05,d+3.2,z-0.01,z+0.01,.dark) }
        // Lobby faces of the halls carry their numbers beside open leaves.
        for (text,p,yaw) in [("HALL 1000",at(690,781.5),Float.pi),("HALL 1000",at(690,855),Float.pi),("HALL 1000",at(690,933),Float.pi),
                             ("HALL 300",at(916,754),Float.pi/2),("HALL 300",at(1092,754),Float.pi/2),("HALL 500",at(1307,870),Float.pi/2),("HALL 500",at(1524,870),Float.pi/2)] {
            let out = P2(sin(yaw),cos(yaw))
            board(text,p+out*0.12,d+3.05,yaw,2.3,0.46)
        }
        for (x0,x1) in [(Float(903),Float(930)),(1079,1106),(1293,1322),(1510,1538)] {
            let row:Float = x0<1200 ? 754 : 870, p = at(x1,row-2), q = at(x0,row)
            box(p.x,q.x,d+2.7,14.1,p.y,q.y,.tftPlaster)
        }
        for (y0,y1) in [(Float(768),Float(795)),(831,880),(908,958)] {
            let p = at(690,y0), q = at(688,y1)
            box(p.x,q.x,d+2.7,14.1,p.y,q.y,.tftPlaster)
        }
    }

    // Lawns, clipped hedges and paths traced from the GSI aerial.
    private func townGrounds() {
        overlay(Poly.rect(-257,-134,-217.2,-195.4),.tftPlaza,y:0.012,t:0.012)
        for (x0,x1,z0,z1) in [(Float(-257),Float(-236.5),Float(-203.4),Float(-195.6)),(-229,-199.5,-203.4,-196),(-192,-162.5,-203.4,-196.4),(-157,-134,-203.2,-200.8),(-305,-282.5,-203.6,-196)] {
            box(x0,x1,0,0.42,z0,z1,.southStone)
            trim(x0+0.25,x1-0.25,0.42,0.5,z0+0.25,z1-0.25,.gardenLawn)
        }
        for (x0,x1,z) in [(Float(-257),Float(-236.5),Float(-210)),(-229,-199.8,-210),(-190.4,-162.5,-210),(-156,-136,-210),(-333,-316.5,-209.6),(-305,-286,-209.6)] {
            for (x,y) in stride(from:x0,to:x1-1,by:9.6).map({ ($0,min($0+8.4,x1)) }) {
                box(x,y,0,0.38,z-1.1,z+1.1,.southStone)
                trim(x+0.2,y-0.2,0.38,0.88,z-0.88,z+0.88,.clippedHedge)
            }
        }
        for x:Float in [-245,-214,-177,-150] {
            box(x-1.2,x+1.2,0.36,0.46,-206.4,-205.8,.southStone)
            for e:Float in [-0.8,0.8] { box(x+e-0.2,x+e+0.2,0,0.36,-206.35,-205.85,.southStone) }
        }
    }
}

// Symbol Promenade Park between the Frontier Building and Tsudoi Bridge.
// Beds, lawns and crowns follow the GSI aerial, levels the GSI 5 m grid.
enum ParkPlan {
    static let foot:Float = -284, crest:Float = -380, level:Float = 5.1
    static let landing:Float = -482, tail:Float = -546
    static func holds(_ pts:[P2]) -> Bool {
        pts.allSatisfy { $0.x > -410 && $0.x < -38 && $0.y > -428 && $0.y < -340 }
    }
    static func height(_ x:Float) -> Float {
        if x < landing { return level*max(0,(x-tail)/(landing-tail)) }
        return level*min(1,max(0,(foot-x)/(foot-crest)))
    }
}

extension World {
    func parkBed(_ pts:[P2],_ y:Float = 0,tree:Bool = false) {
        let lo = pts.reduce(pts[0],simd_min), hi = pts.reduce(pts[0],simd_max), c = (lo+hi)/2
        // Beds on the slope keep a level rim above the higher side.
        let base = min(y,ParkPlan.height(hi.x),ParkPlan.height(lo.x)), top = max(y,ParkPlan.height(lo.x))+0.4
        box(lo.x,hi.x,base,top,lo.y,hi.y,.southStone)
        trim(lo.x+0.25,hi.x-0.25,top,top+(tree ? 0.12 : 0.5),lo.y+0.25,hi.y-0.25,tree ? .gardenLawn : .clippedHedge)
        if tree { parkTrees.append((V3(c.x,top,c.y),1.05,false)) }
    }

    func parkToilet(_ pts:[P2],_ y:Float) {
        let lo = pts.reduce(pts[0],simd_min), hi = pts.reduce(pts[0],simd_max), c = (lo+hi)/2
        prism(pts,y,y+3.1,.concrete)
        for i in 0..<5 {
            let z = lo.y+(hi.y-lo.y)*(0.16+Float(i)*0.17)
            trim(lo.x-0.02,lo.x+0.02,y+1.35,y+2.45,z-0.07,z+0.07,.dark)
        }
        for (dx,name) in [(Float(-1.6),"女子"),(1.6,"男子")] {
            trim(c.x+dx-0.55,c.x+dx+0.55,y,y+2.2,hi.y,hi.y+0.05,.dark)
            sign(name,c.x+dx,y+2.55,hi.y+0.06,yaw:south,width:0.7,height:0.28)
        }
    }

    private func parkPillar(_ x:Float,_ z:Float,_ y:Float) {
        trim(x-0.13,x+0.13,y,y+1.3,z-0.13,z+0.13,.steel)
        trim(x-0.13,x+0.13,y+1.3,y+3.5,z-0.13,z+0.13,.tftFrosted)
        solids.append(Solid(pts:Poly.rect(x-0.13,x+0.13,z-0.13,z+0.13),y0:y,y1:y+2.2))
    }

    private func parkLamp(_ x:Float,_ z:Float,_ y:Float) {
        columns(xs:[x],zs:[z],y,y+3.7,size:0.2,round:true,mat:.southStone)
        for (h,t,d,m) in [(Float(3.7),Float(3.78),Float(0.26),Mat.dark),(3.78,4.02,0.38,.light),(4.02,4.1,0.58,.dark)] {
            columns(xs:[x],zs:[z],y+h,y+t,size:d,round:true,mat:m)
        }
    }

    private func parkBench(_ x:Float,_ z:Float,_ y:Float) {
        for i in 0..<4 { trim(x-0.95,x+0.95,y+0.4,y+0.45,z-0.21+Float(i)*0.11,z-0.12+Float(i)*0.11,.southTimber) }
        for s:Float in [-0.65,0.65] { trim(x+s-0.05,x+s+0.05,y,y+0.4,z-0.18,z+0.18,.dark) }
        solids.append(Solid(pts:Poly.rect(x-0.95,x+0.95,z-0.22,z+0.22),y0:y,y1:y+0.45))
    }

    private func parkMap(_ x:Float,_ z:Float,_ y:Float) {
        columns(xs:[x],zs:[z],y,y+3,size:0.11,round:true,mat:.steel)
        trim(x-0.16,x-0.04,y+2.3,y+2.95,z-0.02,z+0.02,.steel)
        trim(x-0.74,x-0.14,y+2.3,y+2.95,z-0.03,z+0.03,.promenadeGreen)
        for (s,yaw) in [(Float(0.04),south),(-0.04,.pi)] { sign("臨海副都心エリアマップ",x-0.44,y+2.625,z+s,yaw:yaw,width:0.6,height:0.65) }
        trim(x-0.04,x+0.04,y+0.1,y+1.6,z-1.3,z-0.1,.promenadeGreen)
        for (s,yaw) in [(Float(0.05),Float.pi/2),(-0.05,-.pi/2)] { sign("Promenade area map",x+s,y+1.02,z-0.7,yaw:yaw,width:1.04,height:0.96) }
    }

    private func parkPosts(_ x:Float,_ z0:Float,_ z1:Float,_ y:Float = 0) {
        for z in stride(from:z0,through:z1,by:2.1) { columns(xs:[x],zs:[z],y,y+0.8,size:0.24,round:true,mat:.southStone) }
    }

    // Dark steel pickets, drawn as crossed faces.
    private func parkFence(_ a:P2,_ b:P2,_ y:Float) {
        let length = simd_distance(a,b), axis = (b-a)/length, n = P2(-axis.y,axis.x)
        solids.append(Solid(pts:Poly.normalized([a+n*0.05,b+n*0.05,b-n*0.05,a-n*0.05]),y0:y,y1:y+1.12))
        for h:Float in [0.1,1.08] { strut(V3(a.x,y+h,a.y),V3(b.x,y+h,b.y),0.05,.dark) }
        let count = max(1,Int(length/0.17))
        for i in 0...count {
            let p = a+axis*(length*Float(i)/Float(count)), w = i%12==0 ? Float(0.03) : 0.011
            for d in [axis*w,n*w] {
                let q = [V3(p.x-d.x,y,p.y-d.y),V3(p.x+d.x,y,p.y+d.y),V3(p.x+d.x,y+1.08,p.y+d.y),V3(p.x-d.x,y+1.08,p.y-d.y)]
                bridgeFaces.append((q[0],q[1],q[2],q[3],.dark)); bridgeFaces.append((q[3],q[2],q[1],q[0],.dark))
            }
        }
    }

    private func townPromenade() {
        let h = ParkPlan.height
        // Evergreens fill the middle of each grove behind lighter trees along the walks.
        func grove(_ list:[(Float,Float)],_ scale:Float) {
            for (i,p) in list.enumerated() {
                let round = scale<1.1 || (-402 ... -376).contains(p.1)
                parkTrees.append((V3(p.0,h(p.0),p.1),scale*(0.92+Float(i%4)*0.06),round))
            }
        }
        // Level blocks beside TFT East and the Frontier Building.
        for (x0,x1,z0) in [(Float(-257.5),Float(-121),Float(-346.9)),(-101,-37,-346.9)] {
            overlay(Poly.rect(x0,x1,-428,z0),.promenadeBrick,y:0.074,t:0.012)
            for x in stride(from:x0+0.6,to:x1-1.3,by:2.6) { overlay(Poly.rect(x,x+1.3,-361.6,z0),.walkBrick,y:0.086,t:0.005) }
        }
        ribbons.append(Ribbon(line:[P2(-180.5,-411),P2(-182,-399),P2(-185.4,-390),P2(-189,-379),P2(-192.5,-368)],width:2,y:0.126,thickness:0,mat:.walkBrick))
        // Clipped shrubs wrap the raking truss feet along the north front.
        for x in stride(from:Float(-252.4),through:-136,by:9.6) where abs(x-TFTPlan.axis.x)>4 {
            for s:Float in [-1,1] { trim(x+s*1.35-0.4,x+s*1.35+0.4,0,0.72,-344.8,-341.9,.clippedHedge) }
            trim(x-0.95,x+0.95,0,0.72,-344.8,-344,.clippedHedge)
        }
        for (x0,x1) in [(Float(-95.2),Float(-90.4)),(-89,-83),(-82,-75.4),(-73.8,-67.6),(-66.2,-60.2),(-58.8,-53.8)] {
            parkBed(Poly.rect(x0,x1,-367,-362.4))
        }
        for (x,z) in [(Float(-81.5),Float(-356)),(-65.5,-355.6),(-48,-356.4),(-88.4,-417.8),(-74.2,-417.8)] {
            parkBed(Poly.rect(x-2.6,x+2.6,z-2.2,z+2.2),tree:true)
        }
        grove([(-249,-404),(-243,-398),(-237,-404),(-232,-396.5),(-226,-404),(-221,-394.5),(-215,-402),(-209,-399),(-203,-404),
               (-198,-398),(-192.5,-396.5),(-187,-401),(-173,-401),(-168,-396),(-162,-400.5),(-156,-396),(-153,-403),(-147,-398),(-141,-395.5),
               (-136,-401),(-130,-400.5),(-250,-372),(-246,-378),(-241,-371),(-237,-378),(-214,-380),(-218,-383.5),(-211,-372),(-205,-377.5),
               (-202,-371),(-182,-375),(-176,-370.5),(-171,-375),(-166,-379),(-161,-371),(-156,-376.5),(-150,-371),(-146,-377),(-139.5,-371.5),
               (-134.5,-376),(-130,-370.5)],1.6)
        grove([(-92,-404),(-88,-397.5),(-84,-405),(-93,-395),(-82,-398.5),(-76,-404),(-70,-399),(-66,-405),(-60,-402),(-62,-395.5),
               (-59,-409),(-91,-377),(-85,-373),(-76,-373),(-69.5,-377),(-64,-372),(-59.5,-379),(-60,-390)],1.6)
        grove([(-47,-377),(-47.5,-366.5)],1.25)
        grove([-422,-414,-407,-398.5,-388.5,-382,-374.5,-350.3,-342.5].map { (-262.2,$0) }+[-408,-369,-352.5].map { (-116.5,$0) },1)
        grove([-422,-414.5,-406.5,-398,-389.8,-382.6,-374.2,-367.5,-349.5,-341.7].map { (-275.4,$0) },1)
        parkCauldron(P2(-47.5,-386))
        // Ground cover under the groves, open where the paths pass.
        for (x0,x1,z0,z1) in [(Float(-254.5),Float(-232.5),Float(-368.4),Float(-362.6)),(-229,-211,-367.2,-362.6),(-208.5,-194.5,-367.4,-362.6),(-190,-151,-367.4,-362.6),(-149,-128,-368.4,-362.6),
                              (-254,-182.5,-410.6,-405.5),(-178.5,-151.5,-410.4,-406.6)] {
            trim(x0,x1,0,0.42,z0,z1,.clippedHedge)
        }
        for x in stride(from:Float(-247),through:-132,by:19.2) { parkPillar(x,-348.9,0) }
        for x:Float in [-86,-66.8] { parkPillar(x,-352,0) }
        for (x,z) in [(Float(-256),Float(-366)),(-122.8,-366),(-99.6,-346.2),(-256,-412),(-122.8,-412),(-99.6,-392)] { parkLamp(x,z,0) }
        for x:Float in [-241,-203.6,-165,-145] { parkBench(x,-360.7,0) }
        parkMap(-128.7,-363.1,0); parkMap(-253.4,-363.1,0)
        for x:Float in [-261,-117.6,-100.6] { parkPosts(x,-361.8,-347.6) }
        // Banded plant house beside the first truss.
        for i in 0..<5 {
            let y = Float(i)*0.5
            box(-259.2,-254.8,y,y+0.5,-346,-341.6,i%2==0 ? .steel : .southStone)
        }
        trim(-259.23,-259.18,0.1,2,-344.4,-343.4,.canopy)
        parkSlope()
        parkCrossing()
        area("Center Promenade","センタープロムナード",0,Poly.rect(-265,-41,-428,-341),.outdoor,label:false)
    }

    // Sloping slab between two stations, lifted by a surface layer.
    private func parkSlab(_ x0:Float,_ x1:Float,_ z0:Float,_ z1:Float,_ lift:Float,_ m:Mat,_ t:Float = 0.05) {
        let h = ParkPlan.height
        beams.append(Beam(p0:V3(x0,h(x0)+lift-t,(z0+z1)/2),p1:V3(x1,h(x1)+lift-t,(z0+z1)/2),width:z1-z0,height:t,mat:m))
    }

    private func parkCheek(_ x0:Float,_ x1:Float,_ z:Float,_ rail:Bool = true) {
        let h = ParkPlan.height
        for (a,b) in [(x0,x1),(x1,x0)] {
            bridgeFaces.append((V3(a,-0.05,z),V3(b,-0.05,z),V3(b,h(b)+0.02,z),V3(a,h(a)+0.02,z),.southStone))
        }
        guard rail else { return }
        for lift:Float in [0.45,0.95] { strut(V3(x0,h(x0)+lift,z),V3(x1,h(x1)+lift,z),0.05,.canopy) }
        let n = max(1,Int(abs(x1-x0)/2))
        for i in 0...n {
            let x = x0+(x1-x0)*Float(i)/Float(n), y = h(x)
            box(x-0.035,x+0.035,y,y+0.97,z-0.035,z+0.035,.canopy,solid:false)
        }
        for i in 0..<n {
            let a = x0+(x1-x0)*Float(i)/Float(n), b = x0+(x1-x0)*Float(i+1)/Float(n)
            solids.append(Solid(pts:Poly.rect(min(a,b),max(a,b),z-0.06,z+0.06),y0:min(h(a),h(b)),y1:max(h(a),h(b))+1))
        }
    }

    // The block beside TFT West climbs 5 m to meet the bridge.
    private func parkSlope() {
        let h = ParkPlan.height, foot = ParkPlan.foot, crest = ParkPlan.crest, top = ParkPlan.level
        rampSolid(P2(foot,-370.5),P2(crest,-370.5),width:47,y0:0,y1:top,hollow:false,conveyor:0)
        rampSolid(P2(foot,-411),P2(-340,-411),width:34,y0:0,y1:h(-340),hollow:false,conveyor:0)
        parkSlab(foot,crest,-394,-347,0.02,.promenadeBrick,0.3)
        parkSlab(foot,-340,-428,-394,0.02,.promenadeBrick,0.3)
        overlay(Poly.rect(foot,-280.6,-428,-347),.promenadeBrick,y:0.074,t:0.012)
        for x in stride(from:Float(-287),to:-376,by:-2.6) { parkSlab(x,x-1.3,-362.6,-347,0.026,.walkBrick,0.02) }
        parkSlab(-285.2,-336,-402.3,-368.5,0.07,.grass)
        parkSlab(-336,-365.4,-387.4,-368.5,0.07,.grass)
        parkCheek(foot,crest,-347); parkCheek(foot,-340,-428); parkCheek(-340,crest,-394)
        for (a,b) in [(Float(-428),Float(-394)),(-394,-428)] {
            bridgeFaces.append((V3(-340,-0.05,a),V3(-340,-0.05,b),V3(-340,h(-340)+0.02,b),V3(-340,h(-340)+0.02,a),.southStone))
        }
        parkFence(P2(-340,-428),P2(-340,-394),h(-340))
        for x:Float in [-296,-315.2,-334.4,-353.6,-372.8] { parkPillar(x,-348.9,h(x)) }
        for (x,z) in [(Float(-282.4),Float(-367)),(-282.4,-405),(-338,-392.6),(-368,-392.6)] { parkLamp(x,z,h(x)) }
        parkMap(-286.2,-369.2,h(-286.2)+0.07)
        parkPosts(-278.6,-361.8,-347.6)
        for x:Float in [-362,-354,-346.5,-339,-324,-316.5,-301.5,-294] { parkBed(Poly.rect(x-1.3,x+1.3,-366.2,-363.8),h(x)) }
        for x:Float in [-325,-316.5,-301,-293.5,-286.5] { parkBed(Poly.rect(x-1.3,x+1.3,-410.4,-407.8),h(x)) }
        for (x,z) in [(Float(-331),Float(-365)),(-309,-365),(-286.8,-364.4),(-361,-355.5),(-346,-355.8),(-330,-355.8),(-316,-355.5),(-300,-355),(-286.8,-355),
                      (-329,-418),(-314,-418),(-298,-417.5),(-286.4,-418.5),(-334.5,-409.2),(-308,-409.6)] {
            parkBed(Poly.rect(x-2.2,x+2.2,z-1.8,z+1.8),h(x),tree:true)
        }
        func grove(_ list:[(Float,Float)]) { for (x,z) in list { parkTrees.append((V3(x,h(x),z),1.45,z < -364.5)) } }
        grove([(-333,-400.5),(-327.5,-398.5),(-320,-401),(-298.5,-399.5),(-291,-401),(-361.5,-381),(-358,-375),(-353,-377),(-348.5,-371.5),
               (-341,-372.5),(-331,-377),(-326,-373.5),(-306.5,-371.5),(-292,-373)])
    }

    // Tsudoi Bridge spans both carriageways and lands on a raised plaza.
    private func parkCrossing() {
        let h = ParkPlan.height, y = ParkPlan.level, land = ParkPlan.landing, tail = ParkPlan.tail, crest = ParkPlan.crest
        for (x0,x1,z0,z1) in [(Float(-391),crest,Float(-401.7),Float(-347)),(land,Float(-464),Float(-428),Float(-347))] {
            box(x0,x1,0,y-0.3,z0,z1,.southStone)
            floor(Poly.rect(x0,x1,z0,z1),y:y,.southStone,thickness:0.3,rail:false)
            overlay(Poly.rect(x0,x1,z0,z1),.promenadeStone,y:y,t:0.02)
        }
        floor(Poly.rect(-464,-391,-401.7,-372),y:y,.bridgePier,thickness:0.9,rail:false)
        overlay(Poly.rect(-464,-391,-401.7,-372),.promenadeStone,y:y,t:0.02)
        for x:Float in [-450.8,-404.8] {
            box(x-0.6,x+0.6,0,y-0.9,-400.5,-373.2,.bridgePier)
            overlay(Poly.rect(x-0.2,x+0.2,-401.6,-372.1),.dark,y:y+0.02,t:0.006)
        }
        for (a,b) in [(Float(-460),Float(-438)),(-418.5,-396)] {
            for (outer,inner) in [(Float(-401.3),Float(-398)),(-372.5,-376)] {
                let bed = Poly.normalized([P2(a-2,outer),P2(b+2,outer),P2(b-1.5,inner),P2(a+1.5,inner)])
                prism(bed,y,y+0.45,.southStone); prism(bed,y+0.45,y+0.8,.clippedHedge,solid:false)
            }
        }
        for z:Float in [-401.6,-372.1] {
            parkFence(P2(-464,z),P2(-391,z),y)
            let s:Float = z < -390 ? -1 : 1
            trim(-450,-405.6,y-1.75,y-0.02,min(z,z+s*0.3),max(z,z+s*0.3),.southStone)
        }
        for z:Float in [-396.9,-376.9] { overlay(Poly.rect(-464,crest,z-0.15,z+0.15),.warningStuds,y:y+0.022,t:0.006) }
        for x:Float in [-446,-434,-412,-400] {
            for (z,s) in [(Float(-397.9),Float(1)),(-376.1,-1)] { box(x-0.25,x+0.25,y,y+0.68,min(z,z+s*0.3),max(z,z+s*0.3),.steel) }
        }
        parkFence(P2(-391,-372),P2(-391,-347.1),y); parkFence(P2(-391,-347.1),P2(crest,-347.1),y)
        parkFence(P2(-391,-401.6),P2(crest,-401.6),y); parkFence(P2(crest,-401.6),P2(crest,-394),y)
        parkFence(P2(-464.1,-428),P2(-464.1,-401.6),y); parkFence(P2(-464.1,-372),P2(-464.1,-347),y)
        for z:Float in [-427.9,-347.1] { parkFence(P2(land,z),P2(-464,z),y) }
        for (z0,z1) in [(Float(-428),Float(-424.5)),(-350.5,-347)] { parkFence(P2(land,z0),P2(land,z1),y) }
        parkToilet(Poly.rect(-388.5,-381.5,-367.6,-354.6),y)
        for (x,z) in [(Float(-383.4),Float(-371.2)),(-471,-402),(-471.6,-372)] {
            box(x-1.6,x+1.6,y,y+0.4,z-1.6,z+1.6,.southStone); trim(x-1.4,x+1.4,y+0.4,y+0.52,z-1.4,z+1.4,.gardenLawn)
            parkTrees.append((V3(x,y+0.4,z),0.9,false))
        }
        // West walk returning to street level between the two groves.
        rampSolid(P2(tail,-389.5),P2(land,-389.5),width:15.8,y0:0,y1:y,hollow:false,conveyor:0)
        parkSlab(tail,land,-397.4,-381.6,0.02,.promenadeStone,0.3)
        parkGroves()
        for x:Float in [-500,-515,-530] { overlay(Poly.rect(x-0.1,x+0.1,-397.3,-381.7),.dark,y:h(x)+0.02,t:0.004) }
        area("Tsudoi Bridge","つどい橋",1,Poly.rect(-482,-380,-428,-347),.outdoor,label:false)
    }

    // Four rows of cherries shade planted banks on both sides of the west walk.
    private func parkGroves() {
        let h = ParkPlan.height, land = ParkPlan.landing, tail = ParkPlan.tail
        for (z0,z1,edge) in [(Float(-424.5),Float(-397.4),Float(-424.5)),(-381.6,-350.5,-350.5)] {
            rampSolid(P2(tail,(z0+z1)/2),P2(land,(z0+z1)/2),width:z1-z0,y0:0,y1:ParkPlan.level,hollow:false,conveyor:0)
            parkSlab(tail,land,z0,z1,0,.gardenLawn,0.3)
            parkCheek(tail,land,edge,false)
        }
        for (row,z) in [Float(-419),-404.5,-375,-356].enumerated() {
            for i in 0..<7 {
                let x = -531+Float(i)*7.1+Float(row%2)*1.8
                if row==3 && x > -494 { continue }
                parkTrees.append((V3(x,h(x),z+Float((i*3)%4)*0.5),1.3+Float((i+row)%3)*0.08,false))
            }
        }
        for x:Float in [-537,-518,-499] {
            for z:Float in [-398.6,-380.4] {
                parkPillar(x,z,h(x))
                box(x+3,x+6.4,h(x),h(x+6.4)+0.35,z-0.7,z+0.7,.clippedHedge,solid:false)
            }
        }
        for z:Float in [-398.8,-380.2] { parkLamp(-544,z,h(-544)) }
        parkPosts(-545.4,-396.2,-382.4)
    }

    // Preserved Olympic flame dish over a drum of polished rods.
    private func parkCauldron(_ c:P2) {
        func ring(_ r:Float) -> [P2] { (0..<40).map { let a = Float($0)*Float.pi/20; return c+P2(cos(a),sin(a))*r } }
        prism(ring(4.2),0,0.42,.southStone); prism(ring(3.8),0.42,0.5,.planterSoil,solid:false)
        for i in 0..<56 {
            let a = Float(i)*0.1122, r = 3.3+0.25*sin(Float(i)*2.3), p = c+P2(cos(a),sin(a))*r, s = 0.24+0.05*sin(Float(i)*5.1)
            trim(p.x-s,p.x+s,0.5,1.15+0.16*sin(Float(i)*3.7),p.y-s,p.y+s,.clippedHedge)
        }
        solids.append(Solid(pts:ring(2.5),y0:0,y1:4))
        for i in 0..<110 {
            let a = Float(i)*Float.pi/55, r = 2.3+0.14*sin(Float(i)*2.9), p = c+P2(cos(a),sin(a))*r
            let top = 3.05+0.4*sin(a*2)+0.42*sin(Float(i)*1.93)
            strut(V3(p.x,0.5,p.y),V3(p.x,top,p.y),0.055,.portalRod)
        }
        columns(xs:[c.x],zs:[c.y],0.5,3.9,size:0.34,round:true,mat:.steel)
        let o = V3(c.x,4.45,c.y)
        for k in 0..<7 {
            func at(_ i:Int,_ e:Float) -> V3 {
                let t = Float(i)/8, a = Float(k)*0.8976+t*0.75+e*0.3*sin(Float.pi*min(1,t+0.12)), v = -1.35+t*2.1
                return o+V3(cos(v)*cos(a),sin(v),cos(v)*sin(a))*0.68
            }
            for i in 0..<8 {
                let (a,b,d,e) = (at(i,-1),at(i,1),at(i+1,1),at(i+1,-1))
                bridgeFaces.append((a,b,d,e,.canopy)); bridgeFaces.append((e,d,b,a,.canopy))
            }
        }
    }
}
