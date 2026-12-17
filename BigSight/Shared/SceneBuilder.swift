import AppKit
import SceneKit

// The shade switch is local to each scene. The six aisle materials
// share the same ground projection in either photographic configuration.
final class GalleriaShades: SCNNode {
    var surfaces: [SCNMaterial] = []
    var covered: NSImage?
    var exposed: NSImage?

    func toggleCoverage() {
        isHidden.toggle()
        for surface in surfaces {
            surface.multiply.contents = isHidden ? exposed : covered
        }
    }
}

enum SceneBuilder {
    static func loadWorld() -> World {
        let url = Bundle.main.url(forResource: "context", withExtension: "json")
        return World(contextData: url.flatMap { try? Data(contentsOf: $0) })
    }

    // Fixed sun, fixed deck elevation. Share one mask across adjacent paving
    // materials, using their unscaled metre UVs. The bitmap origin is bottom left.
    static let galleriaBounds = CGRect(x:264,y:-8,width:226,height:9)
    static let entranceBounds = CGRect(x:-96,y:-240,width:160,height:296)
    static let sunAngles = SCNVector3(-0.59,0.645,0)

    static let streetBounds = CGRect(x:-130,y:-252,width:185,height:249)
    static func deckShade(_ meshes:[MeshBuilder],bounds b:CGRect,height:CGFloat,scale:CGFloat,
                          wellEdges:[(V3,V3,V3,V3)] = [], feet:[P2] = [], cloth:MeshBuilder? = nil) -> NSImage {
        let light = SCNNode()
        light.eulerAngles = sunAngles
        let ray = light.simdWorldFront
        let slope = P2(ray.x,ray.z) / -ray.y
        return bitmap(width:Int(b.width*scale),height:Int(b.height*scale)) { rect in
            NSColor.white.setFill()
            rect.fill()
            let context = NSGraphicsContext.current!.cgContext
            context.scaleBy(x:scale,y:scale)
            context.translateBy(x:-b.minX,y:-b.minY)
            context.setShouldAntialias(false)
            // Fabric scatters light onto the stone. Project it first so
            // opaque framing still casts a full shadow through each drop.
            if let cloth = cloth {
                rgb(0.805,0.826,0.86).setFill()
                cloth.shadeDeck(context,slope:slope,bounds:b,deck:height)
            }
            rgb(0.64,0.685,0.76).setFill()
            for mesh in meshes { mesh.shadeDeck(context,slope:slope,bounds:b,deck:height) }
            // The downward-facing side of the flared rim occludes sky
            // light even inside the much broader tower shadow.
            if !wellEdges.isEmpty {
                context.setShouldAntialias(true)
                context.setLineCap(.round)
                context.setStrokeColor(NSColor.black.cgColor)
                context.setFillColor(NSColor.black.cgColor)
                for i in 1...12 {
                    let t = CGFloat(i)/12
                    context.setAlpha(0.029)
                    context.setLineWidth(t*1.7)
                    for (_,_,c,e) in wellEdges {
                        context.move(to:CGPoint(x:CGFloat(c.x),y:CGFloat(c.z)))
                        context.addLine(to:CGPoint(x:CGFloat(e.x),y:CGFloat(e.z)))
                    }
                    context.strokePath()
                    context.setAlpha(0.045)
                    let r = 0.052+t*0.20
                    for foot in feet {
                        context.fillEllipse(in:CGRect(x:CGFloat(foot.x)-r,y:CGFloat(foot.y)-r,width:2*r,height:2*r))
                    }
                }
            }
            // Clamp to a white border so distant roads remain unaffected.
            if height == 0 {
                context.setStrokeColor(NSColor.white.cgColor)
                for i in 0..<32 {
                    context.setAlpha(CGFloat(i+1)/32)
                    context.setLineWidth(0.2)
                    context.stroke(b.insetBy(dx:CGFloat(31-i)*0.125,dy:CGFloat(31-i)*0.125))
                }
            }
        }
    }

    // Fold the four corners of the canopy diamond onto one column.
    // The floor and column shaders share the same contact geometry.
    private static let portalCoordinates = """
    float3 portalPoint = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
    float2 delta = portalPoint.xz-float2(24.25,0.0);
    float2 axis = abs(delta.x)>abs(delta.y) ? float2(sign(delta.x),0.0) : float2(0.0,sign(delta.y));
    float2 radial = delta-axis*2.6;
    """

    private static func lightPortalStone(_ material:SCNMaterial) {
        material.name = "Entrance paving"
        material.shaderModifiers = [.surface: """
        #pragma body
        \(portalCoordinates)
        float gap = max(0.0,length(radial)-0.625);
        float contact = 1.0-0.56*exp(-gap*5.5);
        float shelter = smoothstep(15.4,24.0,portalPoint.x)*(1.0-smoothstep(6.0,9.0,abs(portalPoint.z)));
        // Warm diffuse light from the plaza falls off toward the doors.
        float3 bounce = mix(float3(2.06,1.74,1.37),float3(1.42,1.28,1.09),shelter);
        _surface.diffuse.rgb *= bounce*contact;
        """]
    }

    private static func applyDeckShade(_ mask:NSImage, bounds b:CGRect, to m:SCNMaterial) {
        var uv = SCNMatrix4MakeScale(1/b.width,-1/b.height,1)
        uv.m41 = -b.minX/b.width
        uv.m42 = b.maxY/b.height
        m.multiply.contents = mask
        m.multiply.contentsTransform = uv
        m.multiply.mipFilter = .linear
        m.multiply.maxAnisotropy = 8
    }

    // A shared material moves every step in lane-local +Z. The entire mesh
    // repeats after one pitch, so the clock stays precise on long walks.
    static let atriumSlab:CGFloat = 0.58
    static let treadPitch:Float = 0.4
    static func advanceTreads(_ distance:Float,dt:Float) -> Float {
        (distance+World.beltSpeed*dt).truncatingRemainder(dividingBy:treadPitch)
    }

    static let handrailRepeat:Float = 1.6
    static func advanceHandrails(_ distance:Float,dt:Float) -> Float {
        (distance+World.beltSpeed*dt).truncatingRemainder(dividingBy:handrailRepeat)
    }

    private static func handrailMaterial() -> SCNMaterial {
        let rubber = material(for:.dark)
        rubber.roughness.contents = 0.34
        rubber.diffuse.contents = bitmap(width:128,height:1024) { rect in
            rgb(0.105,0.112,0.125).setFill()
            rect.fill()
            // Slightly polished contact strip with mould seams and wear.
            for i in 0..<128 {
                let dx = (CGFloat(i)-81)/31
                let value = 0.09+0.091*exp(-dx*dx)+0.009*sin(CGFloat(i)*1.43)
                rgb(value,value+0.008,value+0.016).setFill()
                CGRect(x:i,y:0,width:1,height:1024).fill()
            }
            for i in 0..<90 {
                let x = (i*37)%124, y = (i*193)%1024
                rgb(0.35,0.35,0.37,0.24).setFill()
                CGRect(x:x,y:y,width:2,height:5+i%17).fill()
            }
            for y in [185,697] {
                rgb(0.055,0.059,0.065).setFill()
                CGRect(x:0,y:y,width:128,height:4).fill()
                rgb(0.28,0.28,0.29).setFill()
                CGRect(x:0,y:y+4,width:128,height:1).fill()
            }
        }
        rubber.diffuse.wrapT = .repeat
        rubber.diffuse.mipFilter = .linear
        rubber.diffuse.maxAnisotropy = 8
        rubber.shaderModifiers = [.geometry: """
        #pragma arguments
        float handrailTravel;
        #pragma body
        _geometry.texcoords[0].y = (_geometry.texcoords[0].y-handrailTravel)/\(handrailRepeat);
        """]
        rubber.setValue(NSNumber(value:Float(0)),forKey:"handrailTravel")
        return rubber
    }

    private static func addTreadBelts(_ world:World,to root:SCNNode,glass:MeshBuilder,trim:MeshBuilder) {
        let rails = MeshBuilder()
        let metal = material(for:.step)
        metal.diffuse.contents = bitmap(width:1024,height:384) { rect in
            rgb(0.14,0.15,0.17).setFill()
            rect.fill()
            for i in 0..<128 {
                let x = CGFloat(i*8)
                rgb(0.31,0.32,0.34).setFill()
                CGRect(x:x,y:0,width:4,height:384).fill()
                rgb(0.48,0.49,0.5).setFill()
                CGRect(x:x,y:0,width:1,height:384).fill()
            }
            rgb(0.82,0.61,0.12).setFill()
            for x:CGFloat in [0,1012] { CGRect(x:x,y:0,width:12,height:384).fill() }
            CGRect(x:0,y:0,width:1024,height:7).fill()
        }
        metal.diffuse.mipFilter = .linear
        metal.diffuse.maxAnisotropy = 8
        metal.isDoubleSided = true
        // UV holds run and rise on input. A tread stays horizontal while
        // its centre follows the collision ramp. At the comb, stop its
        // vertical motion and retract both edges behind the end plate.
        metal.shaderModifiers = [.geometry: """
        #pragma arguments
        float beltTravel;
        #pragma body
        float2 flight = _geometry.texcoords[0];
        float pitchM = \(treadPitch);
        float centreM = round(_geometry.position.z/pitchM)*pitchM;
        float alongM = centreM+beltTravel;
        float boundaryM = clamp(_geometry.position.z+beltTravel,0.0,flight.x);
        float slopeM = flight.y/flight.x;
        float travelM = clamp(alongM,0.0,flight.x)-centreM;
        float treadU = _geometry.position.x/1.05+0.5;
        float treadV = (boundaryM-alongM)/pitchM+0.5;
        if (abs(_geometry.normal.y)<0.5) {
            treadV = 0.1+(centreM*slopeM+0.068-_geometry.position.y)*2.0;
        }
        _geometry.texcoords[0] = float2(treadU,treadV);
        _geometry.position.y += slopeM*travelM;
        _geometry.position.z = boundaryM;
        """]
        metal.setValue(NSNumber(value:Float(0)),forKey:"beltTravel")
        for ramp in world.solids where ramp.conveyor>0 {
            let forward = simd_normalize(ramp.rampB-ramp.rampA)
            let normal = P2(-forward.y,forward.x)
            for lane in 0..<(ramp.oneWay ? 1 : 2) {
                let direction = lane==0 ? forward : -forward
                let offset:Float = ramp.oneWay ? 0 : (lane==0 ? -0.665 : 0.665)
                let start = (lane==0 ? ramp.rampA : ramp.rampB)+normal*offset
                let y = lane==0 ? ramp.rampYA : ramp.rampYB
                let rise = (lane==0 ? ramp.rampYB : ramp.rampYA)-y
                let mesh = MeshBuilder()
                mesh.treadBelt(run:simd_distance(ramp.rampA,ramp.rampB),rise:rise,pitch:treadPitch)
                let geometry = mesh.geometry()
                geometry.materials = [metal]
                let node = SCNNode(geometry:geometry)
                rails.handBelts(start:V3(start.x,y,start.y),direction:direction,
                                run:simd_distance(ramp.rampA,ramp.rampB),rise:rise,
                                paired:!ramp.oneWay,glass:glass,trim:trim)
                node.name = "Moving treads"
                node.simdPosition = V3(start.x,y,start.y)
                node.simdEulerAngles.y = atan2(direction.x,direction.y)
                root.addChildNode(node)
            }
        }
        let railMesh = rails.geometry()
        railMesh.materials = [handrailMaterial()]
        let handrails = SCNNode(geometry:railMesh)
        handrails.name = "Moving handrails"
        root.addChildNode(handrails)
    }

    static func makeScene(world: World) -> SCNScene {
        let scene = SCNScene()
        let root = scene.rootNode

        var builders: [Mat: MeshBuilder] = [:]
        func builder(_ m: Mat) -> MeshBuilder {
            if let b = builders[m] { return b }
            let b = MeshBuilder()
            builders[m] = b
            return b
        }
        addTreadBelts(world,to:root,glass:builder(.glass),trim:builder(.steel))
        for p in world.prisms {
            if p.mat == .eastLamp || p.mat == .westLamp || p.mat == .southLamp {
                let center = (p.pts[0]+p.pts[p.pts.count/2])/2
                if p.mat == .southLamp {
                    builder(.southHalo).lampHalo(center,y:p.y0-0.03,radius:p.y0>15 ? 1.48 : 1.82)
                } else if p.mat == .eastLamp && p.pts.count == 16 {
                    builder(.eastRoofHalo).lampHalo(center,y:p.y0-0.032,radius:1.64)
                } else {
                    builder(.eastLampHalo).lampHalo(center,y:p.y0-0.009)
                }
            }
            if p.mat == .light && abs(p.y0-22.87)<0.001 {
                let center = (p.pts[0]+p.pts[p.pts.count/2])/2
                if center.x > -14 && center.x < 30 && center.y > 85.3 && center.y < 129.3 {
                    builder(.atriumHalo).lampHalo(center,y:p.y0-0.045,radius:1.34)
                }
            }
            if p.mat == .acousticGlow { builder(p.mat).acousticCorner(p) }
            else if p.mat == .cafeWrap || p.mat == .serviceWrap { builder(p.mat).columnWrap(p) }
            else if p.mat == .columnShade {
                let a = p.pts[0], b = p.pts[2]
                builder(p.mat).contactShade(at:(a+b)/2,radius:abs(b-a)/2,y:p.y1)
            }
            else if p.mat == .concourseRoof {
                let mesh = builder(p.mat)
                func point(_ q:P2,_ y:Float) -> V3 { V3(q.x,y+(94-q.x-q.y)*(3.2/15.5),q.y) }
                let top = p.pts.map { point($0,p.y1) }, low = p.pts.map { point($0,p.y0) }
                mesh.quad(top[3],top[2],top[1],top[0])
                mesh.quad(low[0],low[1],low[2],low[3])
                for i in 0..<4 {
                    let j = (i+1)%4
                    mesh.quad(low[i],top[i],top[j],low[j])
                }
            }
            else if p.mat == .plazaField {
                builder(.plazaField).prism(p.pts,y0:p.y0,y1:p.y1,soffit:builder(.concrete))
            }
            else if p.mat == .southPit { builder(p.mat).southPit(p) }
            else if p.mat == .officeFloor { builder(p.mat).officeFloor(p.pts,y:p.y1) }
            else { builder(p.mat).prism(p.pts, y0: p.y0, y1: p.y1, bottom: p.y0 > 0.5) }
        }
        for (i, p) in world.plazaTrees.enumerated() { MeshBuilder.plazaTree(at:p,index:i,builder:builder) }
        for p in world.receptionChairs { MeshBuilder.receptionChair(p, builder: builder) }
        for (a,b,c,d,mat) in world.towerFaces { builder(mat).quad(a,b,c,d) }
        for (a,b,c,d,mat) in world.bridgeFaces { builder(mat).quad(a,b,c,d) }
        for (a,b,c) in world.eventSkylights { builder(.clearPane).tri(a,b,c) }
        for (a,b,c,mat) in world.westApproachPanels { builder(mat).tri(a,b,c) }
        for (a,b,c,mat) in world.northPanels {
            builder(mat).tri(a,b,c)
        }
        for (a,b,c,d) in world.westStairPanels { builder(.westCheek).quad(a,b,c,d) }
        for joint in world.atriumJoints { builder(.portalRod).ball(joint,radius:0.193) }
        for (a,b,c) in world.crownSheets {
            builder(.canopy).tri(a,b,c)
            if a.y > 57 {
                // The exposed underside has a darker metal lining than the roof.
                let drop = V3(0,0.29,0)
                builder(.bayTrim).tri(a-drop,c-drop,b-drop)
            } else {
                // Each wing has one sloping end per triangle. Extend that
                // edge down to the terrace to close the glazing.
                let end = b.y == a.y ? b : a
                let high = b.y == a.y ? c : b
                let glass = builder(.pierPane)
                glass.quad(end,high,V3(high.x,52.64,high.z),V3(end.x,52.64,end.z))
            }
        }
        for (a,b,c,d) in world.stationVault { builder(.stationGlazing).quad(a,b,c,d) }
        for (a,b,c) in world.southRooflight { builder(.pierPane).tri(a,b,c) }
        for (a,b,c) in world.roofLantern { builder(.westEave).tri(a,b,c) }
        for (a,b,c) in world.roofFolds { builder(.canopy).tri(a,b,c) }
        for (a,b,c,d) in world.westGalleryGlass { builder(.clearPane).quad(a,b,c,d) }
        for (a,b,c,d) in world.westGalleryLights { builder(.atriumGlass).quad(a,b,c,d) }
        for (a,b,c,d) in world.westGallerySheets {
            builder(.shellMetal).quad(a,b,c,d)
            builder(.ceiling).quad(d,c,b,a)
        }
        for (a,b,c,d) in world.westEaveGlass { builder(.westTerraceSlope).quad(a,b,c,d) }
        for (a,b,c) in world.westEaveEnds { builder(.westTerraceSlope).tri(a,b,c) }
        for (a,b,c,d) in world.westEaveCaps { builder(.canopy).quad(a,b,c,d) }
        for (a,b,c,d) in world.rooftopPanes { builder(.escalatorPane).quad(a,b,c,d) }
        for (a,b,c,e) in world.terraceRoof {
            let lift = V3(0,0.29,0)
            builder(.southCover).quad(a,e,c,b)
            builder(.roof).quad(a+lift,b+lift,c+lift,e+lift)
        }
        for p in world.palms { MeshBuilder.fanPalm(at:p,builder:builder) }
        for (a,b,h) in world.hedges { MeshBuilder.hedge(a,b,h,builder:builder) }
        for pier in world.bridgePiers { builder(.bridgePier).bridgePier(pier) }
        for p in world.bridgePlanters + world.terracePlants + world.rooftopPlants {
            MeshBuilder.bridgePlants(at:p,builder:builder)
        }
        for booth in world.auditoriumBooths { MeshBuilder.auditoriumBooth(booth, builder: builder) }
        for seat in world.auditoriumSeats { MeshBuilder.auditoriumSeat(seat, builder: builder) }
        for end in world.yardEnds {
            func point(_ d:Float,_ y:Float) -> V3 { V3(end.x,y,end.z+end.side*d) }
            func close(_ a:V3,_ b:V3,_ c:V3,_ d:V3) {
                let mesh = builder(.hallWall)
                if end.side == end.normal { mesh.quad(a,b,c,d) }
                else { mesh.quad(d,c,b,a) }
            }
            close(point(0,8),point(0,9.92),point(0.36,9.92),point(0.9,8))
            close(point(0,9.92),point(0,14.4),point(3.05,14.4),point(0.36,9.92))
        }
        for b in world.beams {
            if b.mat == .portalLamp || b.mat == .stayCable || b.mat == .staySocket || b.mat == .plazaChrome || b.mat == .portalRod || b.mat == .westDuct || b.mat == .southDuct || b.mat == .rescueOrange || b.mat == .rescueWhite { builder(b.mat).tube(b.p0,b.p1,diameter:b.width) }
            else if b.mat == .atriumGrate { builder(.atriumGrate).atriumGrating(b) }
            else if b.mat == .galleryDecal { builder(.galleryDecal).galleryTransfer(b) }
            else if b.mat == .galleryDuct { builder(.galleryDuct).galleryDuct(b,band:builder(.steel)) }
            else if b.mat == .westNozzle {
                builder(.westNozzle).westOutlet(b,inside:builder(.westDuct),back:builder(.shopVent))
            }
            else if b.mat == .shopVent {
                builder(.shopVent).ventFace(b,trim:builder(.portalRod),throat:builder(.westDuct))
            }
            else if b.mat == .dividerSteel { builder(b.mat).dividerBrace(b) }
            else { builder(b.mat).beam(b.p0,b.p1,width:b.width,height:b.height) }
        }
        for (a,b,c) in world.plazaGlass { builder(.escalatorPane).tri(a,b,c) }
        for (a,b,c,d) in world.plazaScreens { builder(.plazaScreen).plazaPanel(a,b,c,d) }
        for f in world.frusta {
            builder(f.mat).frustum(cx: f.cx, cz: f.cz, y0: f.y0, half0: f.half0, y1: f.y1, half1: f.half1,
                                    outerOnly: f.outerOnly)
        }
        // A floor contact gradient avoids noisy screen-space edges on distant trusses.
        for p in world.prisms where p.mat == .annexMetal && p.y0 == 0 {
            builder(.columnShade).contactShade(at:p.pts.reduce(.zero,+)/Float(p.pts.count),radius:P2(repeating:2.3),y:0.088)
        }
        for bus in world.terminalBuses {
            for z:Float in [-3.05,2.92] {
                for side:Float in [-1,1] {
                    func rim(_ i:Int,_ r:Float,_ w:Float) -> V3 {
                        let a = Float(i)*Float.pi/12
                        return V3(bus.x+side*w,0.59+r*sin(a),bus.y+z+r*cos(a))
                    }
                    for i in 0..<24 {
                        let j = i+1
                        let a = rim(i,0.505,1.268), b = rim(j,0.505,1.268)
                        let tire = builder(.dark)
                        if side > 0 { tire.quad(a,b,rim(j,0.505,1.17),rim(i,0.505,1.17)) }
                        else { tire.quad(b,a,rim(i,0.505,1.17),rim(j,0.505,1.17)) }
                        let first = side > 0 ? j : i, last = side > 0 ? i : j
                        func disc(_ mat:Mat,_ radius:Float,_ offset:Float) {
                            builder(mat).tri(rim(0,0,offset),rim(first,radius,offset),rim(last,radius,offset))
                        }
                        disc(.dark,0.505,1.268)
                        disc(.steel,0.31,1.28)
                        disc(.dark,0.13,1.29)
                    }
                }
            }
            for z:Float in [-4,-2,0,2,4] {
                builder(.columnShade).contactShade(at:bus+P2(0,z),radius:P2(1.88,2.4),y:0.113)
            }
        }
        for bay in world.parkingBays {
            if let seed = bay.car { MeshBuilder.parkedCar(bay,seed,builder:builder) }
        }
        for roof in world.annexRoofs { MeshBuilder.annexRoof(roof,builder:builder) }
        for bank in world.eastBanks { MeshBuilder.eastBank(bank,builder:builder) }
        for (center,axis,out) in world.galleryScreens {
            func corner(_ hand:Float,_ h:Float) -> V3 {
                let p = center+axis*hand*(0.11+0.91*h)+out*(0.09+0.16*h)
                return V3(p.x,World.deck+0.16+h,p.y)
            }
            let a = corner(-1,0), b = corner(1,0)
            let c = corner(1,0.9), e = corner(-1,0.9)
            builder(.galleryScreen).quad(a,b,c,e)
            for (u,v) in [(a,b),(b,c),(c,e),(e,a)] {
                builder(.steel).beam(u,v,width:0.04,height:0.035)
            }
        }
        for outlet in world.airOutlets {
            let n = V3(outlet.facing.x, 0, outlet.facing.y)
            let tangent = V3(n.z, 0, -n.x)
            func rim(_ i: Int, radius: Float, depth: Float) -> V3 {
                let angle = Float(i) * .pi / 10
                let radial = tangent * cos(angle) + V3(0, sin(angle), 0)
                return outlet.center + radial * radius + n * depth
            }
            for i in 0..<20 {
                let p = rim(i, radius: outlet.radius*0.85, depth: 0.035), q = rim(i + 1, radius: outlet.radius*0.85, depth: 0.035)
                builder(.dark).tri(outlet.center, p, q)
                builder(.steel).quad(p, rim(i, radius: outlet.radius, depth: 0), rim(i + 1, radius: outlet.radius, depth: 0), q)
            }
        }
        // Flush drain plugs in the tread plates. A narrow recessed gasket
        // separates the sloped stainless rim from the removable cap.
        for c in world.southDrainCaps {
            let trim = builder(.steel), seal = builder(.dark)
            for i in 0..<24 {
                func radial(_ j:Int) -> V3 {
                    let a = Float(j) * .pi/12
                    return V3(cos(a),0,-sin(a))
                }
                let a = radial(i), b = radial(i+1)
                let low = c+V3(0,0.002,0), high = c+V3(0,0.006,0)
                trim.quad(low+a*0.125,low+b*0.125,high+b*0.111,high+a*0.111)
                seal.quad(high+a*0.111,high+b*0.111,high+b*0.1,high+a*0.1)
                trim.tri(high,high+a*0.1,high+b*0.1)
            }
            for d:Float in [-0.064,0.064] {
                let centre = c+V3(d,0.008,0)
                let x = V3(0.006,0,0), z = V3(0,0,0.016)
                seal.quad(centre-x+z,centre+x+z,centre+x-z,centre-x-z)
            }
        }
        for bay in world.southBays {
            MeshBuilder.southRoof(bay,builder:builder)
        }
        for bay in world.westBays {
            MeshBuilder.westCap(bay, builder:builder)
            builder(.westRoofSheet).westRoofLining(bay)
        }
        for roof in world.eastRoofs {
            builder(.roof).eastRoof(roof, lining: false, daylight:builder(.atriumGlass))
            builder(.eastLiner).eastRoof(roof, lining: true, daylight:builder(.eastClerestory))
        }
        builder(.clearPane).entranceGlazing(frontGlass:builder(.entryGlass))
        for g in world.gables {
            if g.shadePanels > 0 {
                builder(g.mat).shades(g, panels: g.shadePanels)
                continue
            }
            builder(g.mat).gable(x0: g.x0, x1: g.x1, z0: g.z0, z1: g.z1, eave: g.eave, ridge: g.ridge,
                                 alongX: g.alongX, openStart:g.openStart)
        }
        for r in world.ribbons { builder(r.mat).ribbon(r.line, width: r.width, y: r.y, thickness: r.thickness) }

        let flat: Set<Mat> = [.eastClerestory,.eastRoofHalo,.atriumHalo,.westClerestory,.galleryWindow,.southConcrete,.southPit,.southLamp,.southHalo,.westSkylight,.westTerraceSlope,.westTerracePane,.westEave,.westSash,.crossingBrick,.gardenLawn,.stationPavers,.parkPavers,.parkSand,.linkFloor, .linkBand, .terminalRoad, .lotAsphalt, .lotStripe, .annexFloor, .eastLampHalo, .eastDaylight, .eastLamp, .westLamp, .eastGlow, .eastConcrete, .eastPit, .bridgeTile, .towerIncline, .escalatorPane, .towerBay, .pierPane, .plazaTile, .plazaInlay, .columnShade, .water, .ground, .asphalt, .paving, .portalTile, .portalThreshold, .portalStripe, .portalInlay, .grass, .path, .hallFloor, .lobbyFloor, .atriumFloor, .atriumGlass, .triPaving, .chevron, .hallStone, .northStone, .northGlass, .concourseStone, .terrazzo, .pastelCarpet, .roomCarpet, .meetingCarpet, .glass, .entryGlass, .clearPane,
                              .light]
        let casters = Mat.allCases.compactMap { flat.contains($0) ? nil : builders[$0] }
        let feet = world.beams.compactMap { b -> P2? in
            guard b.mat == .plazaChrome && abs(b.p0.y-World.deck-0.047)<0.001 else { return nil }
            return P2(b.p0.x,b.p0.z)
        }
        let mask = deckShade(casters,bounds:entranceBounds,height:CGFloat(World.deck),scale:16,
                             wellEdges:world.plazaScreens,feet:feet)
        let rooftopBounds = CGRect(x:-87,y:60,width:132,height:148)
        // The high glass admits sun. Project just the solid frame and
        // shades onto the centre lane, including the gaps above each belt.
        let galleryFrame:[Mat] = [.galleryWeb,.portalRod,.steel,.truss,.concrete,.galleryDuct,.wallPanel]
        let frameMeshes = galleryFrame.compactMap { builders[$0] }
        let shades = GalleriaShades()
        shades.name = "Galleria roof shades"
        shades.covered = deckShade(frameMeshes,bounds:galleriaBounds,height:CGFloat(World.deck)+0.068,
                                  scale:16,cloth:builders[.galleriaShade])
        shades.exposed = deckShade(frameMeshes,bounds:galleriaBounds,height:CGFloat(World.deck)+0.068,scale:16)
        let rooftopShade = deckShade(casters,bounds:rooftopBounds,height:CGFloat(World.upper),scale:13)
        let lotBounds = CGRect(x:520,y:-325,width:455,height:535)
        let lotShade = deckShade(casters,bounds:lotBounds,height:0,scale:4)
        let street = deckShade(casters + [builder(.plazaField)],bounds:streetBounds,height:0,scale:12)
        let promenadeBounds = CGRect(x: -39, y: -531, width: 111, height: 267)
        let promenadeShadow = deckShade(casters,bounds:promenadeBounds,height:0.095,scale:9)
        for mat in Mat.allCases {
            guard let b = builders[mat], !b.isEmpty else { continue }
            let geometry = b.geometry()
            let surface = mat == .pierPane ? pierGlazing(world.prisms.compactMap(SkylineBlock.init)) : material(for: mat, banks:world.eastBanks)
            if mat == .eastSteel { lightEastTrusses(surface,roofs:world.eastRoofs) }
            if mat == .portalTile || mat == .portalThreshold || mat == .portalStripe || mat == .portalInlay || mat == .bridgeTile || mat == .plazaTile || mat == .plazaInlay || mat == .plazaField {
                applyDeckShade(mask,bounds:entranceBounds,to:surface)
                if [.portalTile,.portalThreshold,.portalStripe,.portalInlay].contains(mat) {
                    lightPortalStone(surface)
                }
            } else if mat == .galleryMarble || mat == .galleryGuide || mat == .galleryAisle || mat == .galleryStripe || mat == .galleryStone || mat == .galleryLanding {
                shades.surfaces.append(surface)
                if let mask = shades.covered { applyDeckShade(mask,bounds:galleriaBounds,to:surface) }
            } else if mat == .roofResin || mat == .roofTimber {
                applyDeckShade(rooftopShade,bounds:rooftopBounds,to:surface)
            } else if mat == .lotAsphalt || mat == .lotStripe {
                applyDeckShade(lotShade,bounds:lotBounds,to:surface)
            } else if mat == .stationPavers {
                applyDeckShade(promenadeShadow,bounds:promenadeBounds,to:surface)
            } else if mat == .crossingBrick || mat == .parkPavers || mat == .gardenLawn || mat == .terminalRoad || mat == .asphalt || mat == .path || mat == .ground || mat == .paving {
                applyDeckShade(street,bounds:streetBounds,to:surface)
            }
            geometry.materials = [surface]
            let node = mat == .galleriaShade ? shades : SCNNode()
            node.geometry = geometry
            node.castsShadow = !flat.contains(mat)
            if mat == .eastRoofHalo || mat == .southHalo || mat == .atriumHalo { node.renderingOrder = 5 }
            if mat == .galleryLobbyGlass || mat == .approachGlass || mat == .westSkylight || mat == .westTerracePane || mat == .westTerraceSlope || mat == .westEave || mat == .westSash || mat == .northGlass || mat == .towerIncline || mat == .escalatorPane || mat == .towerBay || mat == .glass || mat == .entryGlass || mat == .clearPane || mat == .pierPane { node.renderingOrder = 10 }
            root.addChildNode(node)
        }

        let shelfMaterials = (0..<4).map(drinkShelf)
        for shelf in world.shelfInserts {
            let plane = SCNPlane(width:1.06,height:0.835)
            plane.materials = [shelfMaterials[shelf.variant]]
            let node = SCNNode(geometry:plane)
            node.simdPosition = shelf.center
            node.simdEulerAngles.y = shelf.yaw
            root.addChildNode(node)
        }
        for s in world.signs { root.addChildNode(signNode(s)) }
        addElevatorNodes(world, to: root)
        terminalMarkings(root)
        southYardMarkings(root)
        root.addChildNode(sawSculpture())
        root.addChildNode(treeNodes(world.trees))
        root.addChildNode(treeNodes(world.gardenTrees,scale:0.62))

        scene.background.contents = skyImage(zenith: rgb(0.2, 0.42, 0.78), horizon: rgb(0.76, 0.85, 0.94),
                                             ground: rgb(0.5, 0.53, 0.56), clouds: true)
        scene.lightingEnvironment.contents = skyImage(zenith: rgb(0.74, 0.82, 0.95), horizon: rgb(0.93, 0.93, 0.92),
                                                      ground: rgb(0.5, 0.48, 0.45), clouds: false)
        scene.lightingEnvironment.intensity = 1.15

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 1050
        sun.color = NSColor(calibratedRed: 1, green: 0.95, blue: 0.88, alpha: 1)
        sun.castsShadow = true
        sun.shadowMapSize = CGSize(width: 4096, height: 4096)
        sun.shadowCascadeCount = 4
        sun.shadowCascadeSplittingFactor = 0.6
        sun.automaticallyAdjustsShadowProjection = true
        sun.maximumShadowDistance = 420
        sun.shadowColor = NSColor(white: 0, alpha: 0.75)
        sun.shadowSampleCount = 8
        sun.shadowRadius = 3
        sun.shadowBias = 3
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.eulerAngles = sunAngles
        root.addChildNode(sunNode)

        scene.fogColor = NSColor(calibratedRed: 0.72, green: 0.8, blue: 0.9, alpha: 1)
        scene.fogStartDistance = 700
        scene.fogEndDistance = 3500
        scene.fogDensityExponent = 1.4
        addEntranceDoors(to:root)
        root.addChildNode(sideEntranceDoors())
        addFreightGates(world,root:root)
        addEastDoorPairs(world,root:root)
        addEastPartitions(world,root:root)
        addSouthSuitePartition(world,root:root)
        let shutters = MeshBuilder()
        for x in WestPassage.walls {
            for z in WestPassage.wide {
                let a = z-WestPassage.halfWidth, b = z+WestPassage.halfWidth
                let t = WestPassage.halfDepth
                shutters.prism(Poly.rect(x-t,x+t,a,b),y0:0.07,y1:WestPassage.head)
                shutters.prism(Poly.rect(x-t-0.04,x+t+0.04,a,b),y0:0.06,y1:0.15)
            }
        }
        for x in WestPassage.entries {
            let z = WestPassage.entryZ, t = WestPassage.halfDepth, w = WestPassage.entryHalf
            shutters.prism(Poly.rect(x-w,x+w,z-t,z+t),y0:0.07,y1:WestPassage.head)
            shutters.prism(Poly.rect(x-w,x+w,z-t-0.04,z+t+0.04),y0:0.075,y1:0.16)
            for s:Float in [-1,1] {
                let c = x+s*0.062
                shutters.prism(Poly.rect(c-0.048,c+0.048,z-t-0.07,z+t+0.07),y0:0.08,y1:WestPassage.head)
            }
        }
        let closure = SCNNode(geometry:shutters.geometry())
        let curtain = SCNMaterial()
        curtain.lightingModel = .physicallyBased
        curtain.diffuse.contents = rgb(0.78,0.74,0.69)
        curtain.metalness.contents = 0.23
        curtain.roughness.contents = 0.48
        curtain.shaderModifiers = [.surface: """
        #pragma body
        float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
        float slat = p.y*11.0;
        float relief = 1.0-smoothstep(0.15,0.72,fwidth(slat));
        float ridge = smoothstep(0.39,0.48,abs(fract(slat)-0.5));
        float shade = 0.63+0.37*smoothstep(0.0,0.58,min(p.y,3.13-p.y));
        if (abs(p.z-143.78)<0.24) {
            float dx = abs(p.x-(p.x>8.0 ? 31.0 : -14.7));
            float2 lamp = float2(dx-2.04,(p.y-1.38)*0.95);
            float pool = exp(-0.56*dot(lamp,lamp));
            _surface.emission.rgb += float3(0.42,0.31,0.192)*pool*shade*(1.0-0.18*ridge);
            shade *= 0.68+0.32*smoothstep(0.02,0.17,dx);
        }
        _surface.diffuse.rgb *= shade*(1.0-relief*(0.25*ridge+0.044*cos(slat*6.283)));
        """]
        closure.geometry?.materials = [curtain]
        closure.name = "West passage shutters"
        closure.isHidden = !world.westShuttersClosed
        root.addChildNode(closure)
        return scene
    }

    private static func addSouthSuitePartition(_ world:World,root:SCNNode) {
        let group = SCNNode(), faces = MeshBuilder(), seals = MeshBuilder()
        let x = SouthSuite.split, r = SouthSuite.halfThickness
        let low = World.deck+0.046, high = SouthSuite.ceiling-0.018
        let start = SouthSuite.rear+0.11, end = SouthSuite.front-0.065
        seals.prism(Poly.rect(x-r+0.006,x+r-0.006,start,end),y0:low,y1:high)
        let pitch = (end-start)/12
        for i in 0..<12 {
            let z = start+Float(i)*pitch
            faces.prism(Poly.rect(x-r,x+r,z+0.004,z+pitch-0.004),y0:low+0.086,y1:high-0.04)
        }
        for (mesh,finish) in [(faces,Mat.suitePlaster),(seals,Mat.dark)] {
            let geometry = mesh.geometry()
            geometry.materials = [material(for:finish)]
            group.addChildNode(SCNNode(geometry:geometry))
        }
        group.name = SouthSuite.nodeName
        group.isHidden = !world.southSuiteDivided
        root.addChildNode(group)
    }

    static func syncSouthSuite(_ world:World,root:SCNNode) {
        root.childNode(withName:SouthSuite.nodeName,recursively:false)?.isHidden = !world.southSuiteDivided
    }

    private static func addEastPartitions(_ world:World,root:SCNNode) {
        // White leaves suspended beneath the middle track. Build in
        // local metres and reuse the mesh for all four equal openings.
        guard let wall = world.eastPartitions.first else { return }
        let panels = MeshBuilder(), seals = MeshBuilder(), hardware = MeshBuilder()
        let top = EastPartition.height, depth = EastPartition.thickness/2
        let span = wall.halfClear, pitch = span/16
        func strip(_ mesh:MeshBuilder,_ r:Float,_ a:Float,_ b:Float,_ low:Float,_ high:Float) {
            mesh.prism(Poly.rect(-r,r,a,b),y0:low,y1:high)
        }
        strip(seals,depth-0.014,-span,span,0.06,top)
        for j in -16..<16 {
            let a = Float(j)*pitch, b = a+pitch
            strip(panels,depth,a+0.008,b-0.008,0.15,top-0.10)
            strip(hardware,depth+0.008,a+0.014,b-0.014,0.095,0.15)
            for z in [a+0.17,b-0.17] {
                strip(hardware,depth+0.004,z-0.029,z+0.029,1.22,1.30)
            }
        }
        let skin = SCNMaterial()
        skin.lightingModel = .physicallyBased
        skin.diffuse.contents = rgb(0.86,0.85,0.865)
        skin.roughness.contents = 0.77
        skin.shaderModifiers = [.surface: """
        #pragma body
        float3 p = (scn_node.inverseModelTransform*scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
        float z = p.z;
        float y = p.y/1.55;
        float seam = 1.0-smoothstep(0.001,0.009,abs(fract(y+0.5)-0.5));
        float head = 1.0-0.44*exp(-max(0.0,12.44-p.y)*1.1);
        float foot = 1.0-0.24*exp(-max(0.0,p.y)*1.6);
        float pier = 1.0-0.21*exp(-abs(z)*0.8);
        float falloff = 0.94+0.06*cos(6.283*z/5.5);
        _surface.diffuse.rgb *= head*foot*pier*falloff*(1.0-0.17*seam);
        """]
        let group = SCNNode()
        for (mesh,mat) in [(panels,skin),(seals,material(for:.pierFrame)),(hardware,material(for:.shellMetal))] {
            let geometry = mesh.geometry()
            geometry.materials = [mat]
            group.addChildNode(SCNNode(geometry:geometry))
        }
        for (i,p) in world.eastPartitions.enumerated() {
            let node = group.clone()
            node.name = p.name+" partition"
            node.simdPosition = V3(p.x,0,p.mid)
            node.isHidden = !world.closedEast.contains(i)
            root.addChildNode(node)
        }
    }

    static func syncEastPartitions(_ world:World,root:SCNNode) {
        for (i,p) in world.eastPartitions.enumerated() {
            root.childNode(withName:p.name+" partition",recursively:false)?.isHidden = !world.closedEast.contains(i)
        }
    }

    static func syncWestShutters(_ world:World,root:SCNNode) {
        root.childNode(withName:"West passage shutters",recursively:false)?.isHidden = !world.westShuttersClosed
    }

    private static func sideEntranceDoors() -> SCNNode {
        let bank = SCNNode()
        bank.name = "Side entrance sliders"
        let glass = material(for:.westSash)
        let metal = material(for:.pierFrame)
        let stripe = material(for:.ivory)
        for s:Float in [-1,1] {
            let frame = SCNNode()
            frame.simdPosition = V3(SidePortal.line+0.12,World.deck,s*SidePortal.center)
            for direction:Float in [-1,1] {
                let leaf = SCNNode()
                let half = SidePortal.half/2
                func part(_ z:Float,_ y:Float,_ width:Float,_ height:Float,_ t:Float,_ finish:SCNMaterial) {
                    let box = SCNBox(width:CGFloat(t),height:CGFloat(height),length:CGFloat(width),chamferRadius:0)
                    box.materials = [finish]
                    let node = SCNNode(geometry:box)
                    node.simdPosition = V3(0,y,z)
                    if finish === glass { node.renderingOrder = 10 }
                    leaf.addChildNode(node)
                }
                part(0,1.39,2*half-0.104,2.43,0.018,glass)
                for k:Float in [-1,1] { part(k*(half-0.026),1.37,0.052,2.62,0.065,metal) }
                part(0,0.12,2*half,0.125,0.065,metal)
                part(0,2.63,2*half,0.075,0.065,metal)
                part(0,1.16,2*half-0.104,0.10,0.027,stripe)
                leaf.simdPosition.z = direction*half
                frame.addChildNode(leaf)
            }
            bank.addChildNode(frame)
        }
        return bank
    }

    private static func addEntranceDoors(to root:SCNNode) {
        let bank = SCNNode()
        bank.name = "entrance-pivots"
        bank.simdPosition.y = World.deck
        let prototype = SCNNode()
        // Broad brushed panels pick up the light at the open plaza edge.
        // A fixed vertical grain remains attached to the moving leaf.
        let frame = pbr(rgb(0.77,0.76,0.73),roughness:0.39,metalness:0.43)
        frame.diffuse.contents = bitmap(width:512,height:512) { _ in
            for i in 0..<512 {
                let t = CGFloat(i)/512
                let grain = CGFloat((i*47+i*i*19)%29)/940
                let level = 0.748+grain+0.031*cos(t*11)+0.026*sin(t*5)
                rgb(level,level-0.005,level-0.022).setFill()
                CGRect(x:i,y:0,width:1,height:512).fill()
            }
        }
        frame.diffuse.mipFilter = .linear
        let seal = material(for:.pierFrame)
        let glass = material(for:.westSash)
        let half = EntranceDoor.leaf/2
        func piece(_ y:Float,_ z:Float,_ depth:Float,_ height:Float,_ width:Float,_ mat:SCNMaterial) {
            let mesh = SCNBox(width:CGFloat(depth),height:CGFloat(height),length:CGFloat(width),chamferRadius:0)
            mesh.materials = [mat]
            let node = SCNNode(geometry:mesh)
            node.simdPosition = V3(0,y,z)
            if mat === glass { node.renderingOrder = 10 }
            prototype.addChildNode(node)
        }
        // A narrow vision light sits next to each meeting stile. Mirror the
        // entire leaf around the pair axis, including the recessed pull.
        let slit = half-0.198
        piece(1.46,-0.154,0.065,2.76,2*half-0.308,frame)
        piece(1.46,half-0.044,0.066,2.76,0.088,frame)
        piece(1.46,slit,0.016,2.59,0.22,glass)
        for edge:Float in [-1,1] {
            piece(1.46,slit+edge*0.104,0.045,2.59,0.012,seal)
        }
        for h:Float in [0.122,2.798] {
            piece(h,slit,0.065,0.084,0.22,frame)
        }
        piece(0.102,0,0.071,0.051,2*half,seal)
        piece(1.17,slit,0.022,0.113,0.197,frame)
        for side:Float in [-1,1] {
            let handle = SCNNode(geometry:SCNBox(width:0.04,height:0.55,length:0.038,chamferRadius:0.013))
            handle.geometry?.materials = [seal]
            handle.simdPosition = V3(side*0.084,1.17,slit-0.19)
            prototype.addChildNode(handle)
            for h:Float in [0.94,1.4] {
                let pin = SCNNode(geometry:SCNBox(width:0.065,height:0.03,length:0.03,chamferRadius:0))
                pin.geometry?.materials = [seal]
                pin.simdPosition = V3(side*0.06,h,slit-0.19)
                prototype.addChildNode(pin)
            }
        }
        for center in EntranceDoor.centers {
            let bay = SCNNode()
            bay.simdPosition = V3(EntranceDoor.line,0,center)
            for side:Float in [-1,1] {
                let pivot = SCNNode()
                pivot.simdPosition.z = side*(EntranceDoor.leaf+0.005)
                let panel = prototype.clone()
                if side>0 { panel.simdOrientation = simd_quatf(angle:.pi,axis:V3(0,1,0)) }
                panel.simdPosition.z = -side*half
                pivot.addChildNode(panel)
                bay.addChildNode(pivot)
            }
            bank.addChildNode(bay)
        }
        root.addChildNode(bank)
    }

    static func syncEntranceDoors(root:SCNNode,eye:V3) {
        if let sliders = root.childNode(withName:"Side entrance sliders",recursively:false) {
            for frame in sliders.childNodes {
                let t = SidePortal.opening(eye:eye,center:frame.simdPosition.z)
                for (i,leaf) in frame.childNodes.enumerated() {
                    leaf.simdPosition.z = (i==0 ? -1 : 1)*SidePortal.half*(0.5+t)
                }
            }
        }
        guard let bank = root.childNode(withName:"entrance-pivots",recursively:false) else { return }
        for bay in bank.childNodes {
            let open = EntranceDoor.opening(eye:eye,center:bay.simdPosition.z)
            for (i,pivot) in bay.childNodes.enumerated() {
                let angle = (i==0 ? open : -open)*Float.pi/2
                pivot.simdOrientation = simd_quatf(angle:angle,axis:V3(0,1,0))
            }
        }
    }

    private static func addEastDoorPairs(_ world:World,root:SCNNode) {
        let bank = SCNNode()
        bank.name = "East personnel doors"
        let pair = SCNNode()
        let steel = material(for:.shellMetal), guardPlate = material(for:.eastSteel)
        let skin = material(for:.wallPanel)
        let w = EastDoorPair.half, h = EastDoorPair.head
        for hand:Float in [-1,1] {
            let hinge = SCNNode()
            hinge.simdPosition.x = hand*w
            func part(_ x:Float,_ y:Float,_ z:Float,_ width:Float,_ height:Float,_ depth:Float,_ mat:SCNMaterial) {
                let shape = SCNBox(width:CGFloat(width),height:CGFloat(height),length:CGFloat(depth),chamferRadius:0.002)
                shape.materials = [mat]
                let node = SCNNode(geometry:shape)
                node.simdPosition = V3(-hand*x,y,z)
                hinge.addChildNode(node)
            }
            part(w/2,h/2,0,w-0.012,h-0.02,0.066,steel)
            part(w/2,h/2,0.035,w-0.056,h-0.07,0.009,skin)
            for side:Float in [-1,1] {
                part(w/2,0.15,side*0.041,w-0.052,0.22,0.009,guardPlate)
                part(w-0.14,1.02,side*0.11,0.034,0.31,0.035,steel)
                for y:Float in [0.88,1.16] {
                    part(w-0.14,y,side*0.07,0.036,0.036,0.084,guardPlate)
                }
            }
            pair.addChildNode(hinge)
        }
        for door in world.eastDoorPairs {
            let node = pair.clone()
            node.simdPosition = V3(door.center.x,0,door.center.y)
            node.simdEulerAngles.y = door.yaw
            bank.addChildNode(node)
        }
        root.addChildNode(bank)
    }

    private static func addFreightGates(_ world: World, root: SCNNode) {
        let sheet = MeshBuilder()
        // Unit sheet shared by all opening sizes. The lower rail
        // translates separately so it retains its full section when raised.
        sheet.prism(Poly.rect(-0.5,0.5,-0.065,0.065),y0:-1,y1:0)
        let surface = SCNMaterial()
        surface.lightingModel = .physicallyBased
        surface.diffuse.contents = rgb(0.54,0.51,0.45)
        surface.metalness.contents = 0.53
        surface.roughness.contents = 0.37
        // Keep the slat pitch constant while the sheet retracts.
        surface.shaderModifiers = [.surface: """
        #pragma body
        float3 w = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
        float3 local = (scn_node.inverseModelTransform*float4(w,1.0)).xyz;
        float drop = length(scn_node.modelTransform[1].xyz);
        float ribs = (1.0+local.y)*drop*10.0;
        float seam = smoothstep(0.36,0.49,abs(fract(ribs)-0.5));
        // Interior strip lights are much stronger on the passage side.
        float3 eye = (scn_node.inverseModelTransform*scn_frame.inverseViewTransform[3]).xyz;
        float width = length(scn_node.modelTransform[0].xyz);
        float viewAngle = atan2(eye.x*width,max(0.1,abs(eye.z)));
        // The C/D light streaks lean toward the observer's side of the bay.
        float slope = abs(width-9.2)<0.01 ? -0.94*sin(viewAngle) : 0.68;
        float phase = local.x*14.0 - slope*w.y + 0.6*viewAngle;
        float shine = pow(max(0.0,cos(phase)),24.0);
        float relief = 1.0 - (0.34*seam+0.04*sin(6.283*ribs))*(1.0-smoothstep(0.13,0.52,fwidth(ribs)));
        float shade = 0.54+0.46*smoothstep(0.0,0.08,0.5-abs(local.x));
        float light = shade*(0.11 + 0.018*cos(phase*2.0) + (eye.z>0.0 ? 0.36 : 0.075)*shine);
        _surface.diffuse.rgb *= relief;
        _surface.emission.rgb += float3(1.0,0.89,0.76)*light*relief;
        """]
        let geometry = sheet.geometry()
        geometry.materials = [surface]
        let endSheet = sheet.geometry()
        let brushed = surface.copy() as! SCNMaterial
        brushed.diffuse.contents = rgb(0.39,0.39,0.40)
        endSheet.materials = [brushed]
        let bar = SCNBox(width:1,height:0.115,length:0.21,chamferRadius:0.005)
        bar.materials = [material(for:.eastSteel)]
        for gate in world.freightGates {
            let group = SCNNode()
            group.name = gate.name
            group.simdPosition = V3(gate.center.x,gate.opening.height,gate.center.y)
            group.simdScale.x = gate.opening.clearWidth
            group.simdEulerAngles = V3(0,gate.yaw,0)
            let panel = SCNNode(geometry:gate.opening == .eastEnd ? endSheet : geometry), foot = SCNNode(geometry:bar)
            panel.simdScale.y = gate.opening.height
            foot.simdPosition.y = -gate.opening.height+0.0575
            group.addChildNode(panel)
            group.addChildNode(foot)
            root.addChildNode(group)
        }
    }

    static func syncEastGates(_ world: World, root: SCNNode, eye: V3) {
        if let bank = root.childNode(withName:"East personnel doors",recursively:false) {
            for (door,node) in zip(world.eastDoorPairs,bank.childNodes) {
                let angle = door.angle(at:eye)
                let leaves = node.childNodes
                if abs(leaves[0].simdEulerAngles.y-angle)>0.0001 {
                    leaves[0].simdEulerAngles.y = angle
                    leaves[1].simdEulerAngles.y = -angle
                }
            }
        }
        for gate in world.freightGates {
            guard let group = root.childNode(withName:gate.name,recursively:false) else { continue }
            let drop = gate.opening.height-gate.lift(at:eye)
            if group.isHidden != (drop < 0.01) { group.isHidden = drop < 0.01 }
            if group.isHidden { continue }
            let parts = group.childNodes
            if parts[0].simdScale.y == drop { continue }
            parts[0].simdScale.y = drop
            parts[1].simdPosition.y = -drop+0.0575
        }
    }

    static func makeCamera() -> SCNNode {
        let camera = SCNCamera()
        camera.zNear = 0.2
        camera.zFar = 6000
        camera.fieldOfView = 60
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.35
        camera.bloomIntensity = 0.25
        camera.bloomThreshold = 1.1
        camera.screenSpaceAmbientOcclusionIntensity = 0
        camera.screenSpaceAmbientOcclusionRadius = 2.5
        camera.screenSpaceAmbientOcclusionBias = 0.05
        camera.screenSpaceAmbientOcclusionDepthThreshold = 0.3
        camera.screenSpaceAmbientOcclusionNormalThreshold = 0.3
        let node = SCNNode()
        node.camera = camera
        return node
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    // Use the minimum-area rectangle aligned to a footprint edge. Store
    // metres in world space so each pane has its own reflection origin.
    struct SkylineBlock {
        let center, axis, halfSize: P2
        let base, roof: Float

        init?(_ item:PrismItem) {
            guard item.mat == .cityGlass || item.mat == .cityConcrete || item.mat == .parkCladding,
                  item.y1 > 21, let last = item.pts.last else { return nil }
            var best = Float.infinity
            var u = P2.zero, mid = P2.zero, extent = P2.zero
            var prev = last
            for point in item.pts {
                let edge = point-prev
                prev = point
                guard simd_length_squared(edge)>0.001 else { continue }
                let a = simd_normalize(edge), b = P2(-a.y,a.x)
                var lo = P2(repeating:Float.infinity), hi = -lo
                for v in item.pts {
                    let q = P2(simd_dot(v,a),simd_dot(v,b))
                    lo = simd_min(lo,q)
                    hi = simd_max(hi,q)
                }
                let size = hi-lo
                let area = size.x*size.y
                if area < best {
                    best = area
                    u = a
                    mid = a*((hi.x+lo.x)/2)+b*((hi.y+lo.y)/2)
                    extent = size/2
                }
            }
            guard best.isFinite && best>0 else { return nil }
            center = mid
            axis = u
            halfSize = extent
            base = item.y0
            roof = item.y1
        }
    }

    static func pierGlazing(_ skyline:[SkylineBlock]) -> SCNMaterial {
        let glazing = material(for:.pierPane,skyline:skyline)
        glazing.name = "Pier glazing"
        return glazing
    }

    // Register to the two staggered groups after the East wing scale
    // correction. Only the high roof steel receives the lantern bounce.
    private static func lightEastTrusses(_ m:SCNMaterial, roofs:[EastRoof]) {
        guard roofs.count == 6 else { return }
        func origin(_ r:EastRoof)->String {
            "float2(\(r.x0),\((r.z0+r.z1)/2))"
        }
        m.name = "East lantern steel"
        m.shaderModifiers = [.surface: """
        #pragma arguments
        float eastBounce;
        #pragma body
        float3 steelP = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
        float2 rowP = steelP.xz-(steelP.z>0.0 ? \(origin(roofs[0])) : \(origin(roofs[3])));
        if (rowP.x>=0.0 && rowP.x<=270.0 && abs(rowP.y)<=45.0 && steelP.y>16.2) {
            float2 localP = float2(fract(rowP.x/90.0)*90.0-45.0,rowP.y);
            float2 q = abs(localP);
            // Distance to the nearest of the four 45 m clerestories.
            // Include the ends so the wash rounds off beyond each corner.
            float2 delta = float2(max(q.x,q.y)-22.36,max(0.0,min(q.x,q.y)-22.5));
            float heightGap = max(0.0,abs(steelP.y-29.85)-0.83);
            float distance2 = dot(delta,delta)+heightGap*heightGap;
            float sky = 1.13*exp(-distance2/16.0)+0.31*exp(-distance2/92.0);
            float3 normalW = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 target = float3(clamp(localP.x,-22.36,22.36),29.85,clamp(localP.y,-22.36,22.36));
            if (q.x>q.y) target.x = sign(localP.x)*22.36;
            else target.z = sign(localP.y)*22.36;
            float3 dir = target-float3(localP.x,steelP.y,localP.y);
            float facingBand = max(0.0,dot(normalW,dir)/max(length(dir),0.01));
            // The 9 m lighting grid follows the parabolic bottom chord.
            float2 rack = min(round(q/9.0)*9.0,float2(36.0));
            float radial = max(rack.x,rack.y)/42.0;
            float dy = steelP.y-(18.47-2.05*radial*radial);
            float2 planar = q-rack;
            float lamp = exp(-0.35*dot(planar,planar)-0.26*dy*dy);
            float3 bounce = float3(0.78,0.86,1.0)*sky*(0.32+0.68*facingBand);
            bounce += float3(0.14,0.14,0.155)*lamp;
            _surface.emission.rgb += eastBounce*bounce;
        }
        """]
        m.setValue(NSNumber(value:Float(1)),forKey:"eastBounce")
    }

    private static func material(for mat: Mat, skyline:[SkylineBlock] = [], banks:[EastBank] = []) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.roughness.contents = 0.85
        m.metalness.contents = 0.0
        func tiled(_ image: NSImage, size: CGFloat) {
            m.diffuse.contents = image
            m.diffuse.wrapS = .repeat
            m.diffuse.wrapT = .repeat
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 16
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(1 / size, 1 / size, 1)
        }
        func panel(_ base: NSColor, _ line: NSColor, size: CGFloat, lineWidth: CGFloat = 3, noise: CGFloat = 0.05,
                   roughness: CGFloat = 0.85, metalness: CGFloat = 0) {
            tiled(tileImage(base: base, line: line, lineWidth: lineWidth, noise: noise), size: size)
            m.roughness.contents = roughness
            m.metalness.contents = metalness
        }
        switch mat {
        case .pierBlocks:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.33,0.33,0.32).setFill()
                rect.fill()
                for i in 0..<8 {
                    for j in 0..<8 {
                        let v = CGFloat((i*37+j*11+i*j)%9)*0.009
                        let k:CGFloat = (i+j)%2==0 ? 0.56+v : 0.44+v
                        let x = CGFloat(i*64), y = CGFloat(j*64)
                        rgb(k,k-0.01,k-0.025).setFill()
                        CGRect(x:x+1,y:y+1,width:62,height:62).fill()
                        rgb(k+0.065,k+0.059,k+0.05).setFill()
                        CGRect(x:x+2,y:y+1,width:60,height:2).fill()
                    }
                }
            },size:2.4)
        case .pierPile:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.39,0.32,0.25).setFill()
                rect.fill()
                for i in 0..<256 {
                    let v = CGFloat((i*57+i*i*3)%23)*0.006
                    let x = CGFloat(i*2)
                    rgb(0.32+v,0.265+v,0.205+v).setFill()
                    CGRect(x:x,y:0,width:2,height:512).fill()
                    let y = CGFloat(i*173%401)
                    rgb(0.25+v,0.21+v,0.16+v).setFill()
                    CGRect(x:x,y:y,width:1,height:CGFloat(12+i*31%94)).fill()
                }
            },size:1.9)
            m.roughness.contents = 0.95
        case .bridgeScreen:
            m.diffuse.contents = rgb(0.56,0.62,0.64)
            m.transparency = 0.32
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.38
        case .nationalFlag, .whiteFlag:
            m.diffuse.contents = rgb(0.96,0.95,0.93)
            m.isDoubleSided = true
            m.roughness.contents = 0.96
            if mat == .nationalFlag {
                // A centred disc spanning three fifths of the 1.6 m hoist.
                m.shaderModifiers = [.surface:"""
                #pragma body
                float3 clothP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
                float radius = length(clothP.xy-float2(15.78,\(World.deck+8.1)));
                float aa = max(0.001,fwidth(radius)*0.55);
                _surface.diffuse.rgb = mix(float3(0.54,0.002,0.038),_surface.diffuse.rgb,smoothstep(0.48-aa,0.48+aa,radius));
                """]
            }
        case .mastBlue:
            m.diffuse.contents = rgb(0.18,0.44,0.65)
            m.roughness.contents = 0.42
        case .guideway:
            m.diffuse.contents = rgb(0.6,0.71,0.78)
        case .portalLamp, .stayCable:
            m.diffuse.contents = rgb(0.125,0.135,0.138)
        case .staySocket:
            m.diffuse.contents = rgb(0.39,0.43,0.46)
            m.metalness.contents = 0.46
        case .parkCladding:
            m.diffuse.contents = rgb(0.89,0.865,0.81)
            m.roughness.contents = 0.73
        case .parkPane:
            m.diffuse.contents = rgb(0.28,0.38,0.46)
            m.roughness.contents = 0.17
            m.metalness.contents = 0.29
        case .stationPavers:
            panel(rgb(0.53,0.61,0.67),rgb(0.31,0.34,0.37),size:0.27,lineWidth:6,noise:0.052)
        case .parkPavers:
            panel(rgb(0.49,0.49,0.48),rgb(0.33,0.33,0.32),size:0.32,lineWidth:5,noise:0.089)
        case .parkSand:
            panel(rgb(0.82,0.665,0.454),rgb(0.81,0.66,0.45),size:0.64,lineWidth:1,noise:0.069)
        case .pierTimber:
            panel(rgb(0.37,0.29,0.215),rgb(0.32,0.26,0.2),size:2.9,lineWidth:1,noise:0.14)
        case .rescueWhite:
            m.diffuse.contents = rgb(0.98,0.97,0.94)
        case .rescueOrange:
            m.diffuse.contents = rgb(0.98,0.29,0.04)
        case .water:
            m.diffuse.contents = rgb(0.09,0.265,0.34)
            m.roughness.contents = 0.32
            m.metalness.contents = 0.18
            // Two crossing wind directions break up the grazing reflection.
            m.shaderModifiers = [.surface: """
            #pragma body
            float2 sea = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xz;
            float phase = 1.7*sin(dot(sea,float2(1.71,0.85))) + 0.72*sin(dot(sea,float2(4.04,-1.2)));
            float chop = sin(dot(sea,float2(11.3,2.17))+phase) + 0.46*sin(dot(sea,float2(19.1,-4.7))-phase);
            float ripple = sin(dot(sea,float2(2.07,8.25))+chop*0.7);
            float fade = 1.0-smoothstep(30.0,145.0,length(_surface.position));
            float3 tilt = float3(chop*0.075,0.0,ripple*0.044)*fade;
            _surface.normal = normalize(_surface.normal+(scn_frame.viewTransform*float4(tilt,0.0)).xyz);
            _surface.diffuse.rgb *= 1.0+0.16*chop*fade;
            """]
        case .ground: panel(rgb(0.5, 0.5, 0.5), rgb(0.46, 0.46, 0.46), size: 12, noise: 0.0315, roughness: 0.95)
        case .whiteAuto:
            m.diffuse.contents = rgb(0.83,0.84,0.85)
            m.roughness.contents = 0.24
            m.metalness.contents = 0.28
        case .terminalRoad:
            panel(rgb(0.32,0.33,0.35),rgb(0.27,0.28,0.3),size:5,lineWidth:1,noise:0.085,roughness:0.96)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 road = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float depthInBay = min(road.x + 95.0, road.z + 75.0);
            _surface.diffuse.rgb *= 1.0 - 0.52 * smoothstep(0.0, 9.0, depthInBay);
            """]
        case .lotAsphalt:
            panel(rgb(0.36,0.37,0.375),rgb(0.35,0.36,0.37),size:4.7,lineWidth:1,noise:0.066,roughness:0.96)
        case .lotStripe:
            m.diffuse.contents = rgb(0.86,0.855,0.785)
        case .asphalt:
            m.diffuse.contents = rgb(0.2, 0.2, 0.22)
            m.roughness.contents = 0.9
        case .paving: panel(rgb(0.54, 0.52, 0.48), rgb(0.43, 0.41, 0.38), size: 2.4, lineWidth: 2, noise: 0.036)
        case .galleriaShade, .entranceShade:
            // Diffuse daylight through the fabric fades near the metal tracks.
            let cloth = bitmap(width:256,height:256) { _ in
                for i in 0..<256 {
                    let u = CGFloat(i)/255
                    let light = 0.48 + 0.41*pow(sin(.pi*u),0.55)
                    rgb(light,light,light*0.96).setFill()
                    CGRect(x:i,y:0,width:1,height:256).fill()
                }
                for y in [0,250] {
                    rgb(0.25,0.24,0.22,0.35).setFill()
                    CGRect(x:0,y:y,width:256,height:6).fill()
                    rgb(0.96,0.94,0.91,0.6).setFill()
                    CGRect(x:0,y:y+3,width:256,height:1).fill()
                }
            }
            tiled(cloth,size:1)
            m.emission.contents = cloth
            m.emission.mipFilter = .linear
            m.emission.intensity = mat == .entranceShade ? 0.17 : 0.34
            m.roughness.contents = 0.97
            m.isDoubleSided = true
        case .cafeOak:
            tiled(bitmap(width:512,height:512) { r in
                rgb(0.27,0.17,0.12).setFill()
                r.fill()
                for j in 0..<16 {
                    for k in -1...1 {
                        let x = k*256+(j*107)%256
                        let shade = CGFloat((j*7+(k+1)*9)%13)/100
                        rgb(0.48+shade,0.33+shade,0.205+shade).setFill()
                        CGRect(x:x,y:j*32,width:255,height:31).fill()
                        for a in 1..<15 {
                            rgb(0.27,0.15,0.08,0.06).setFill()
                            CGRect(x:x+(a*19)%83,y:j*32+a*2,width:86+(j*a)%76,height:1).fill()
                        }
                    }
                }
            },size:2.88)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float x = min(abs(pos.x+85.78),abs(fract((pos.x+81.45)/4.7+0.5)-0.5)*4.7);
            float z = min(abs(pos.z-18.75),min(abs(pos.z-21.74),abs(pos.z-24.02)));
            float contact = exp(-3.1*x*x-2.2*z*z);
            float light = exp(-1.25*x*x-1.15*z*z);
            float edge = min(pos.x+86.95,24.9-pos.z);
            _surface.diffuse.rgb *= (0.87-0.55*contact)*(1.0-0.55*exp(-max(0.0,edge)*4.0));
            _surface.emission.rgb += float3(0.052,0.025,0.008)*light*(1.0-contact);
            """]
        case .cafePlaster:
            m.diffuse.contents = rgb(0.69,0.56,0.42)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float x = min(abs(pos.x+85.78),abs(fract((pos.x+81.45)/4.7+0.5)-0.5)*4.7);
            float h = 9.21-pos.y;
            float r = x/(0.24+0.47*h);
            float pool = exp(-r*r-0.92*h)*smoothstep(0.0,0.56,h);
            _surface.emission.rgb += float3(0.85,0.53,0.23)*pool;
            """]
        case .diningTile:
            tiled(bitmap(width:128,height:128) { rect in
                rgb(0.88,0.86,0.8).setFill()
                rect.fill()
                rgb(0.12,0.13,0.14).setFill()
                CGRect(x:0,y:0,width:64,height:64).fill()
                CGRect(x:64,y:64,width:64,height:64).fill()
            },size:1.1)
            m.roughness.contents = 0.38
        case .linkFrame:
            m.diffuse.contents = rgb(0.78,0.8,0.78)
            m.metalness.contents = 0.46
            m.roughness.contents = 0.36
            m.isDoubleSided = true
        case .linkBand:
            m.diffuse.contents = rgb(0.065,0.39,0.41)
            m.roughness.contents = 0.23
        case .linkFloor, .linkLiner:
            let ceiling = mat == .linkLiner
            if ceiling {
                m.diffuse.contents = rgb(0.49,0.53,0.53)
                m.metalness.contents = 0.46
            } else {
                tiled(tileImage(base:rgb(0.66,0.65,0.63),line:rgb(0.6,0.59,0.57),lineWidth:1,noise:0.065),size:1.5)
            }
            m.roughness.contents = ceiling ? 0.31 : 0.25
            // Project the reflected ray onto the two truss lines and the
            // inclined window. Clip both projections at the bridge ends.
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float2 axis = normalize(float2(68.3276,46.5));
            float2 lateral = float2(-axis.y,axis.x);
            float2 p = pos.xz-float2(176.5,-64.0);
            float2 uv = float2(dot(p,axis),dot(p,lateral));
            float2 ray = (pos.xz-eye.xz)/max(0.12,abs(eye.y-pos.y));
            float2 dir = float2(dot(ray,axis),dot(ray,lateral));
            float side = sign(dir.y);
            float lengthM = length(float2(68.3276,46.5));
            float pitch = (lengthM-4.0)/20.0;
            float h = (6.04-side*uv.y)/max(0.01,abs(dir.y));
            float x = uv.x+dir.x*h;
            float y = \(ceiling ? "3.72-h" : "h");
            float phase = abs(fract((x-2.0)/(2.0*pitch)+0.5)-0.5)*2.0;
            float spread = min(1.1,0.19+0.13*h+fwidth(x));
            float frame = 1.0-smoothstep(0.08,0.42+spread,abs(y-phase*3.7-0.28));
            frame *= smoothstep(1.8,2.2,x)*(1.0-smoothstep(lengthM-2.2,lengthM-1.8,x));
            frame *= smoothstep(-0.1,0.1,y)*(1.0-smoothstep(3.55,3.84,y));
            float paneH = (\(ceiling ? "9.47" : "10.21")-side*uv.y+0.01*uv.x)/max(0.02,abs(dir.y)\(ceiling ? "-0.264" : "+0.264"));
            float paneX = uv.x+dir.x*paneH;
            float glassY = \(ceiling ? "3.72-paneH" : "paneH");
            float glass = smoothstep(0.65,1.19,glassY)*(1.0-smoothstep(4.0,4.6,glassY));
            glass *= smoothstep(0.0,1.5,paneX)*(1.0-smoothstep(lengthM-1.5,lengthM,paneX));
            float rib = abs(fract(paneX*20.0/lengthM+0.5)-0.5);
            float light = glass*(0.32+0.68*smoothstep(0.0,0.16,rib))*(1.0-frame);
            _surface.diffuse.rgb *= 1.0-0.34*frame;
            _surface.emission.rgb += float3(0.135,0.15,0.15)*light;
            """]
        case .bridgeMetal:
            m.diffuse.contents = rgb(0.42,0.47,0.46)
            m.roughness.contents = 0.29
            m.metalness.contents = 0.52
        case .portalPost:
            m.diffuse.contents = rgb(0.235,0.264,0.33)
            m.metalness.contents = 0.55
            m.roughness.contents = 0.37
        case .portalDrum:
            m.name = "Canopy column jackets"
            m.diffuse.contents = rgb(0.225,0.23,0.258)
            m.metalness.contents = 0.58
            m.roughness.contents = 0.32
            m.shaderModifiers = [.surface: """
            #pragma body
            \(portalCoordinates)
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float2 normal = radial/max(length(radial),0.001);
            float2 reflected = reflect(normalize(portalPoint.xz-eye.xz),normal);
            // Broad plaza opening and narrower strips beside the two piers.
            float plaza = smoothstep(0.58,0.98,-reflected.x);
            float strip = exp(-110.0*pow(abs(abs(reflected.x)-0.38),2.0));
            float rim = 1.0-abs(dot(normal,normalize(eye.xz-portalPoint.xz)));
            float shade = 1.0-0.65*smoothstep(7.8,8.7,portalPoint.y);
            _surface.emission.rgb = float3(0.98,0.99,1.0)*shade*(0.032*plaza+0.055*strip+0.065*rim*rim);
            """]
        case .galleryLobbyGlass:
            m.name = "East balcony glazing"
            // A non-opaque diffuse alpha enables blending in the Metal
            // render path even when a surface modifier supplies reflections.
            m.diffuse.contents = rgb(0.14,0.24,0.21,0.32)
            m.metalness.contents = 0.15
            m.roughness.contents = 0.21
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.isDoubleSided = false
            // Reflect the opposite clerestory across the glazed edge.
            // Keep the interior view out from the corridor unobstructed.
            m.shaderModifiers = [.surface: """
            #pragma transparent
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 ray = p-scn_frame.inverseViewTransform[3].xyz;
            float facing = sign(p.z+3.75)*ray.z;
            float grazing = pow(1.0-abs(normalize(ray).z),4.0);
            _surface.diffuse.a = mix(0.28,0.74,step(0.0,facing))+0.17*grazing;
            float2 hit = p.xy+ray.xy*(29.4/max(0.6,facing));
            float2 pitch = float2(2.308262,1.96);
            float2 g = abs(fract((hit-float2(252.609,10.5))/pitch+0.5)-0.5)*pitch;
            float blur = clamp(length(fwidth(hit)),0.035,0.55);
            float frame = smoothstep(0.04,0.11+blur,min(g.x,g.y));
            float glass = smoothstep(10.5,10.8,hit.y)*(1.0-smoothstep(19.6,20.0,hit.y));
            float braces = abs(abs(fract((hit.x-252.609)/9.233048)-0.5)*18.4+hit.y-19.8);
            float light = frame*glass*smoothstep(0.32,0.53+blur,braces)*step(0.6,facing);
            _surface.emission.rgb += light*float3(0.30,0.345,0.37);
            """]
        case .approachGlass:
            m.diffuse.contents = rgb(0.18,0.35,0.32)
            m.emission.contents = rgb(0.068,0.113,0.104)
            m.metalness.contents = 0.16
            m.roughness.contents = 0.38
            m.transparencyMode = .singleLayer
            m.transparency = 0.55
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
        case .portalRod:
            m.diffuse.contents = rgb(0.83,0.82,0.78)
            m.metalness.contents = 0.29
            m.roughness.contents = 0.38
        case .portalTile:
            // One atlas covers the forecourt. Centre the 400 mm grid on the
            // approach axis so the two diagonal cuts get mirrored border tiles.
            let span:CGFloat = 25.6
            let stones = bitmap(width:2048,height:2048) { rect in
                rgb(0.36,0.34,0.32).setFill()
                rect.fill()
                for row in 0..<64 {
                    let z = min(abs(row-32),abs(row-31))
                    for col in 0..<64 {
                        let x = col-32
                        let edge = Int((Double(z)+0.5)*1.06)-x
                        // Paired pale slabs share a single dark course. Break
                        // the crossbars where the long frames join.
                        let u = (col+1)%9, v = z%9
                        let rail = u==0 || v==0 || (u%3==0 && v<6) || (v%3==0 && u>3)
                        let tint = CGFloat((row*37+col*13+row*col)%11)*0.003
                        let level:CGFloat = (rail ? 0.49 : 0.845)+tint
                        var color = rgb(level,level-0.012,level-0.028)
                        if edge<=2 {
                            let clay = edge==1 && z%4<2
                            color = clay ? rgb(0.71+tint,0.515+tint,0.42+tint) :
                                           rgb(0.66+tint,0.64+tint,0.605+tint)
                        }
                        color.setFill()
                        CGRect(x:col*32,y:row*32,width:32,height:32).insetBy(dx:0.22,dy:0.22).fill()
                    }
                }
            }
            tiled(stones,size:span)
            var uv = SCNMatrix4MakeScale(1/span,1/span,1)
            uv.m41 = 0.5-21.2/span
            uv.m42 = 0.5
            m.diffuse.contentsTransform = uv
            m.roughness.contents = 0.69
        case .portalStripe:
            panel(rgb(0.46,0.445,0.425),rgb(0.32,0.31,0.3),size:0.4,lineWidth:3,noise:0.024)
        case .portalThreshold:
            panel(rgb(0.68,0.65,0.62),rgb(0.47,0.45,0.43),size:0.4,lineWidth:3,noise:0.022)
        case .portalInlay:
            panel(rgb(0.68,0.49,0.405),rgb(0.44,0.35,0.31),size:0.4,lineWidth:3,noise:0.028)
        case .bridgePier:
            panel(rgb(0.71,0.704,0.68),rgb(0.6,0.585,0.55),size:2.1,lineWidth:1.25,noise:0.047)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pier = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float edge = smoothstep(7.4,10.8,abs(pier.x-0.6));
            if (pier.x < -46.5 && pier.x > -95.1 && pier.z > -75.0 && pier.z < -25.0) { edge = 0.15; }
            float under = 1.0-0.63*smoothstep(2.1,4.7,pier.y);
            _surface.diffuse.rgb *= (0.56+0.44*smoothstep(0.0,0.56,pier.y))*mix(under,1.0,edge);
            """]
        case .bridgePanel:
            panel(rgb(0.45,0.42,0.38),rgb(0.3,0.29,0.28),size:2.5,lineWidth:1.4,noise:0.035)
        case .yaguraTile:
            panel(rgb(0.75,0.74,0.705),rgb(0.36,0.355,0.34),size:0.194,lineWidth:9,noise:0.035)
        case .bridgeTile:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.3,0.29,0.27).setFill()
                rect.fill()
                for i in 0..<16 {
                    for j in 0..<16 {
                        let value:CGFloat = (j<4 ? 0.39 : 0.665)+CGFloat((i*17+j*7+i*j*11)%23)*0.003
                        rgb(value,value-0.009,value-0.032).setFill()
                        CGRect(x:i*32,y:j*32,width:30,height:30).fill()
                    }
                }
            },size:2.4)
            m.roughness.contents = 0.83
        case .deck:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.63, 0.63, 0.64).setFill()
                rect.fill()
                rgb(0.47, 0.47, 0.5).setFill()
                for y in [CGFloat(0), 128] { CGRect(x: 0, y: y, width: 256, height: 64).fill() }
                rgb(0.42, 0.42, 0.44).setFill()
                for i in 0..<8 {
                    CGRect(x: CGFloat(i) * 32, y: 0, width: 1, height: 256).fill()
                    CGRect(x: 0, y: CGFloat(i) * 32, width: 256, height: 1).fill()
                }
            }, size: 4.8)
            m.roughness.contents = 0.85
        case .thermalGlass:
            m.diffuse.contents = rgb(0.12,0.21,0.31)
            m.roughness.contents = 0.19
            m.metalness.contents = 0.38
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 reflected = reflect(-normalize(_surface.view),_surface.normal);
            float sky = smoothstep(-0.15,0.75,(scn_frame.inverseViewTransform*float4(reflected,0.0)).y);
            float grazing = pow(1.0-saturate(dot(normalize(_surface.view),_surface.normal)),3.0);
            _surface.emission.rgb += float3(0.40,0.57,0.74)*sky*(0.12+0.39*grazing);
            """]
        case .crownGreen: panel(rgb(0.38,0.58,0.49),rgb(0.36,0.56,0.47),size:4,noise:0.035,roughness:0.9)
        case .grass: panel(rgb(0.27, 0.42, 0.2), rgb(0.25, 0.4, 0.19), size: 5, noise: 0.063, roughness: 1)
        case .path: panel(rgb(0.63, 0.6, 0.56), rgb(0.55, 0.52, 0.48), size: 1.5, lineWidth: 2, noise: 0.027)
        case .officeWall, .westMeetingWall:
            m.diffuse.contents = rgb(0.86,0.84,0.8)
            m.roughness.contents = 0.87
            m.emission.contents = rgb(0.39,0.37,0.34)
            m.shaderModifiers = [.surface: """
            #pragma body
            float h = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).y;
            if (h >= 5.59) { h -= \(mat == .westMeetingWall ? "21.6" : "(h >= 14.99 ? 15.0 : 5.6)"); }
            _surface.diffuse.rgb *= (0.8+0.2*smoothstep(0.9,0.94,h))*(0.68+0.32*smoothstep(0.07,0.32,h));
            """]
        case .officeFloor:
            m.diffuse.contents = rgb(0.53,0.51,0.48)
            m.roughness.contents = 0.48
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 cam = scn_frame.inverseViewTransform[3].xyz;
            float2 count = floor((_surface.diffuseTexcoord+0.05)/32.0);
            float2 uv = _surface.diffuseTexcoord-32.0*count;
            float2 direction = sign(p.z)*float2(1.0,-1.0);
            float2 mirror = uv+direction*(p.xz-cam.xz)*2.75/max(0.3,cam.y-p.y);
            float2 span = float2(2.5,2.35);
            float2 dist = abs(fract((mirror+float2(0.0,0.025))/span)-0.5)*span;
            float2 blur = max(dist-float2(0.48,0.08),0.0);
            float shine = exp(-dot(blur,blur)*14.0)*exp(-length(mirror-uv)*0.16);
            float2 edge = min(mirror,span*count-mirror);
            shine *= smoothstep(0.0,0.65,min(edge.x,edge.y));
            _surface.emission.rgb += float3(0.37*shine);
            _surface.diffuse.rgb *= 0.77+0.23*smoothstep(0.0,0.65,min(uv.x,uv.y));
            """]
        case .southConcrete, .southPit:
            let lid = mat == .southPit
            if lid {
                tiled(southLidImage(),size:1)
                m.roughness.contents = 0.48
                m.metalness.contents = 0.28
            } else {
                tiled(slabImage(south:true),size:10.3)
                m.roughness.contents = 0.67
            }
            // A rough reflection of the downlight grid. Project the eye
            // ray onto each deck's own luminaires, then broaden the lobes
            // at glancing angles to avoid a mirror-like second ceiling.
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 sp = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 toEye = scn_frame.inverseViewTransform[3].xyz-sp;
            // Preserve the sign of the reflected ray on either side of the divider.
            float reflectionSpan = \(SouthBay.radius);
            float2 tile = float2(sp.x+49.5,sp.z-322.0-sign(sp.z-322.0)*reflectionSpan);
            bool upper = sp.y>14.0;
            float2 pitch = upper ? float2(10.0,reflectionSpan/3.0) : float2(5.083333,reflectionSpan/6.0);
            float2 origin = upper ? tile : tile-float2(0.605,0.0);
            float2 grid = (fract(origin/pitch+0.5)-0.5)*pitch;
            float2 spread = grid/pitch;
            float lux = exp(-5.4*dot(spread,spread));
            float2 hit = origin-toEye.xz*(upper ? 13.0 : 12.2)/max(toEye.y,0.5);
            float2 lamp = (fract(hit/pitch+0.5)-0.5)*pitch;
            float limit = 1.0-smoothstep(0.91,1.12,max(abs(hit.x)/29.5,abs(hit.y)/reflectionSpan));
            // Paired emitters flank the rails on both levels.
            lamp.y = abs(lamp.y)-(upper ? 0.79 : 0.76);
            float gloss = limit*exp(-dot(lamp,lamp)*(upper ? 0.15 : 0.39));
            float wear = sin(dot(tile,float2(0.58,0.19))+sin(tile.y*0.67))+cos(dot(tile,float2(-0.31,0.78)));
            _surface.diffuse.rgb *= 0.91+0.14*lux+0.034*wear;
            if (\(lid ? "true" : "false")) {
                float tone = sin(dot(floor(sp.xz+0.4),float2(5.75,8.4)));
                _surface.diffuse.rgb *= 1.0+0.054*tone;
                _surface.emission.rgb += float3(0.13,0.15,0.18)*gloss;
            } else {
                _surface.emission.rgb += float3(0.035,0.041,0.053)*gloss;
            }
            """]
        case .eastConcrete, .eastPit:
            let cover = mat == .eastPit
            m.name = cover ? "East access plates" : "East sealed slab"
            // Each pair of outlet banks straddles a pier. Use the registered
            // inside edges so the reflection follows each actual offset.
            func centres(_ south:Bool,_ loading:Bool)->String {
                let row = banks.filter { ($0.wall>0)==south && $0.loading==loading }.sorted { $0.a<$1.a }
                guard row.count == 6 else { return "float3(-1000.0)" }
                let xs = [0,2,4].map { String((row[$0].b+row[$0+1].a)/2) }
                return "float3("+xs.joined(separator:",")+")"
            }
            if cover {
                // Align cover plates to the channel centre rather than the
                // world texture origin. Width and fixings are inferred.
                panel(rgb(0.598,0.596,0.602),.clear,size:0.87,lineWidth:0,noise:0.088,roughness:0.68,metalness:0.24)
            } else {
                tiled(slabImage(south:false),size:8)
                m.roughness.contents = 0.71
            }
            // Diffuse daylight under each square lantern and a broad,
            // rough reflection of its perimeter in the sealed floor.
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float eastPolish;
            #pragma body
            float3 floorP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eyeP = scn_frame.inverseViewTransform[3].xyz;
            float2 origin = floorP.z>0.0 ? float2(233.5,62.712) : float2(278.5,-70.212);
            float2 gridP = floorP.xz-origin;
            float wallD = abs(abs(gridP.y)-41.312);
            float2 bay = float2(fract(gridP.x/90.0)*90.0-45.0,gridP.y);
            float2 ray = (floorP.xz-eyeP.xz)/max(eyeP.y-floorP.y,0.3);
            float2 hit = abs(bay+ray*30.0);
            float band = max(hit.x,hit.y)-22.5;
            float shine = exp(-band*band/240.0);
            float daylight = exp(-dot(bay,bay)/1320.0);
            float edge = exp(-wallD*0.46);
            float wall = min(abs(gridP.x),abs(270.0-gridP.x));
            float endShade = exp(-wall*0.32);
            float variation = sin(dot(gridP,float2(0.63,0.35))+sin(gridP.y*1.3));
            _surface.diffuse.rgb *= (0.91+0.43*daylight+0.035*variation)*(1.0-0.38*edge)*(1.0-0.29*endShade);
            if (\(cover ? "true" : "false")) {
                float longitudinal = floorP.y<0.08 ? 1.0 : 0.0;
                float transverse = abs(fract(gridP.y/18.0)-0.5)*18.0;
                float axis = fract(gridP.x/90.0)*90.0;
                float offset = abs(axis-45.0);
                float lateral = offset<39.0 ? abs(fract(offset/6.0+0.5)-0.5)*6.0 : min(abs(offset-41.0),abs(offset-43.0));
                float across = mix(transverse,lateral,longitudinal);
                float along = abs(fract(mix(gridP.x,gridP.y,longitudinal)/0.75)-0.5)*0.75;
                float joint = min(0.48-across,0.375-along);
                float bolt = length(float2(across-0.399,along-0.302));
                float fade = 1.0-smoothstep(4.0,19.0,length(eyeP-floorP));
                float detail = smoothstep(0.001,0.009,joint)*smoothstep(0.012,0.022,bolt);
                // Alternating raised diagonal ribs. Fade sub-pixel tread
                // before it aliases at shallow viewing angles.
                float2 cell = floorP.xz/0.027;
                float visibility = 1.0-smoothstep(0.26,0.95,max(fwidth(cell.x),fwidth(cell.y)));
                float2 uv = fract(cell)-0.5;
                float hand = fract((floor(cell.x)+floor(cell.y))*0.5)*4.0-1.0;
                float rib = uv.x+hand*uv.y;
                float relief = (1.0-smoothstep(0.12,0.5,length(uv)))*rib*exp(-rib*rib*36.0);
                float plate = floor(mix(gridP.x,gridP.y,longitudinal)/0.75);
                float tint = 1.0+0.07*sin(plate*7.23+floor(mix(gridP.y,gridP.x,longitudinal)+0.5));
                _surface.diffuse.rgb *= tint*(1.0+3.9*relief*visibility)*(1.0-0.72*fade*(1.0-detail));
            }
            _surface.emission.rgb += float3(0.054,0.064,0.08)*shine+float3(0.10,0.078,0.04)*edge;
            // Project the reflected sightline onto the near faces of the
            // arcades. The two rows face in opposite directions.
            float rowDir = floorP.z>0.0 ? 1.0 : -1.0;
            bool freight = ray.y*rowDir>0.0;
            float signZ = ray.y>0.0 ? 1.0 : -1.0;
            float wallZ = freight ? 40.922 : 39.962;
            float rise = (wallZ-gridP.y*signZ)/max(abs(ray.y),0.001);
            float wallX = floorP.x+ray.x*rise;
            float3 lobbyX = rowDir>0.0 ? \(centres(true,false)) : \(centres(false,false));
            float3 yardX = rowDir>0.0 ? \(centres(true,true)) : \(centres(false,true));
            float3 piers = freight ? yardX : lobbyX;
            float station = wallX-origin.x;
            float pierX = station<90.0 ? piers.x : (station<180.0 ? piers.y : piers.z);
            float sideX = abs(wallX-pierX);
            float bankEnd = origin.x+90.0*clamp(floor(station/90.0),0.0,2.0)+(wallX<pierX ? 3.1 : 86.9);
            float span = abs(bankEnd-pierX);
            float pitch = (span-3.52)/12.0;
            float lampDX = freight ? (fract((sideX-3.52)/pitch)-0.5)*pitch : (fract(wallX/3.12)-0.5)*3.12;
            float blur = \(cover ? "0.40" : "0.68");
            float lampH = freight ? 4.645 : 4.24;
            float wash = exp(-lampDX*lampDX/(0.29+blur)-0.52*abs(lampH-rise));
            float glow = exp(-pow(abs(rise-lampH),2.0)/(0.52+blur));
            float openings = smoothstep(3.1,4.5,sideX)*(1.0-smoothstep(span-0.8,span+0.8,sideX));
            float arcade = smoothstep(12.6,14.5,sideX);
            float posts = abs(fract((sideX-13.75)*3.0/max(1.0,span-14.25)+0.5)-0.5);
            float clear = freight ? 1.0 : mix(1.0,smoothstep(0.01,0.14,posts),arcade);
            float bayLight = wash*(0.46+glow)*arcade + glow*0.34;
            if (freight && sideX<12.8) {
                // The two strip lights hang along each loading passage.
                float stripX = floorP.x+ray.x*(5.81-floorP.y);
                float stripZ = (gridP.y+ray.y*(5.81-floorP.y))*rowDir;
                float stripD = abs(abs(abs(stripX-pierX)-8.32)-2.4);
                bayLight = exp(-stripD*stripD/blur)*smoothstep(40.8,43.2,stripZ)*(1.0-smoothstep(49.0,52.0,stripZ));
            }
            float bounds = smoothstep(-0.3,0.8,station)*(1.0-smoothstep(269.2,270.3,station));
            float visible = bounds*smoothstep(0.0,0.6,rise)*(1.0-smoothstep(6.2,8.4,rise));
            visible *= 1.0-smoothstep(37.0,41.2,abs(gridP.y));
            float reflectance = eastPolish*visible*\(cover ? "0.34" : "0.25");
            _surface.diffuse.rgb *= 1.0-reflectance*(0.86-0.27*openings*clear);
            _surface.emission.rgb += reflectance*(float3(0.074,0.077,0.085)+openings*clear*
                (float3(0.21,0.19,0.155)+float3(0.78,0.65,0.43)*bayLight));
            // A softer cool return from the lantern on sealed concrete.
            float viewDist = length(eyeP-floorP);
            float haze = smoothstep(2.0,10.0,viewDist)*(1.0-smoothstep(18.0,41.0,viewDist));
            _surface.emission.rgb += float3(0.045,0.052,0.073)*daylight*haze*eastPolish;
            """]
            m.setValue(NSNumber(value:Float(banks.count == 24 ? 1 : 0)),forKey:"eastPolish")
        case .eastDisplay:
            m.diffuse.contents = rgb(0.32,0.39,0.42)
            m.roughness.contents = 0.24
            m.emission.contents = rgb(0.23,0.29,0.32)
        case .eastEndPanel:
            panel(rgb(0.68,0.675,0.67),rgb(0.81,0.805,0.79),size:2.4,lineWidth:2.6,noise:0.032)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(1/2.4,1/1.2,1)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float v = abs(p.z-(p.z>0.0 ? 62.712 : -70.212));
            float pool = 0.5+0.5*cos(6.283*v/9.0);
            float rise = smoothstep(6.0,13.6,p.y);
            float edge = smoothstep(14.9,16.83,p.y);
            float pier = 0.69+0.31*smoothstep(3.2,4.7,v);
            _surface.diffuse.rgb *= pier*(0.92+0.13*rise-0.48*edge);
            _surface.emission.rgb += float3(0.115,0.108,0.102)*pier*(0.46+1.05*rise*pool)*(1.0-edge);
            """]
        case .eastExitLight:
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.04,0.79,0.56)
            m.emission.contents = rgb(0.01,0.18,0.11)
        case .eastReveal, .eastSoffit:
            panel(rgb(0.65,0.64,0.61),rgb(0.49,0.48,0.46),size:1.2,lineWidth:1.5,noise:0.024)
            if mat == .eastReveal {
                m.shaderModifiers = [.surface: """
                #pragma body
                float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                // End axes of the two staggered rows, measured in world metres.
                float axis = p.z>0.0 ? 233.5 : 278.5;
                float u = p.x<391.0 ? axis-p.x : p.x-axis-270.0;
                float dx = min(abs(u+1.13),abs(u-2.60));
                float below = 7.9-p.y;
                float r = dx/(0.49+0.30*below);
                float pool = exp(-r*r)*smoothstep(0.0,0.85,below)/(1.0+0.16*below*below);
                _surface.diffuse.rgb *= 0.69;
                _surface.emission.rgb += float3(0.94,0.96,1.0)*pool;
                """]
            }
        case .eastReturn:
            panel(rgb(0.56,0.55,0.48),rgb(0.39,0.38,0.34),size:1.2,lineWidth:2,noise:0.055)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(1/0.9,1/2.32,1)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float v = abs(p.z-(p.z>0.0 ? 62.712 : -70.212));
            float start = v<22.5 ? 3.2 : 27.5;
            float span = v<22.5 ? 14.3 : 13.812;
            float dx = (fract(3.0*(v-start)/span)-0.5)*span/3.0;
            float down = 4.7-p.y;
            float edge = min(v-start,start+span-v);
            float r = dx/(1.03+0.32*down);
            float wash = exp(-r*r-0.24*(down-2.0)*(down-2.0));
            float ao = (0.54+0.46*smoothstep(0.0,0.86,edge))*(0.53+0.47*smoothstep(0.0,1.28,down));
            float grain = 0.95+0.035*sin(17.2*v)+0.025*sin(7.1*v);
            _surface.diffuse.rgb *= ao*grain*0.78;
            _surface.emission.rgb += float3(0.22,0.21,0.14)*wash*ao;
            """]
        case .westClerestory:
            // The two high returns above West 3 and 4 mirror the space
            // frame. Only the inward face picks up the diagonal roof grid.
            m.lightingModel = .constant
            m.diffuse.contents = NSColor.white
            m.isDoubleSided = true
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            bool rear = abs(pos.z-129.3)<0.05;
            float3 axis = rear ? float3(0.0,0.0,-1.0) : float3(-1.0,0.0,0.0);
            float3 ray = reflect(normalize(pos-eye),axis);
            float2 q = pos.xz+ray.xz*(25.6-pos.y)/max(0.025,ray.y)-float2(8.0,107.3);
            float2 bars = abs(fract(float2(q.x+q.y,q.x-q.y)/5.5+0.5)-0.5);
            float2 pane = abs(fract(q/1.375+0.5)-0.5);
            float roof = 1.0-smoothstep(21.0,22.2,max(abs(q.x),abs(q.y)));
            float frame = smoothstep(0.014,0.045,min(bars.x,bars.y));
            float sash = smoothstep(0.018,0.046,min(pane.x,pane.y));
            float glow = smoothstep(0.02,0.38,ray.y)*roof*frame*(0.55+0.45*sash);
            float3 shade = mix(float3(0.035,0.032,0.03),float3(0.125,0.117,0.109),glow);
            if (dot(eye-pos,axis)<0.0) shade = float3(0.15,0.187,0.209);
            _surface.diffuse.rgb = shade;
            """]
        case .eastRoofHalo, .eastLampHalo, .southHalo, .atriumHalo:
            m.lightingModel = .constant
            m.writesToDepthBuffer = false
            m.blendMode = .add
            m.diffuse.contents = bitmap(width:128,height:128) { rect in
                NSColor.black.setFill()
                rect.fill()
                for i in 1...63 {
                    let r = CGFloat(64-i)/64
                    let v = mat == .southHalo ? 0.58*exp(-10*r*r)+0.19*exp(-3*r*r) : 0.38*exp(-6*r*r)
                    if mat == .eastRoofHalo {
                        let glow = 0.79*exp(-18*r*r)+0.20*exp(-4.9*r*r)
                        rgb(glow*0.94,glow*0.965,glow).setFill()
                    } else if mat == .atriumHalo {
                        let beam = 0.78*exp(-16*r*r)+0.16*exp(-4*r*r)
                        rgb(beam,beam*0.82,beam*0.54).setFill()
                    } else { rgb(v*0.9,v*0.93,v).setFill() }
                    NSBezierPath(ovalIn:rect.insetBy(dx:CGFloat(i),dy:CGFloat(i))).fill()
                }
            }
        case .eastClerestory:
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.955,0.975,1)
            m.emission.contents = rgb(0.69,0.78,0.93)
        case .eastLiner:
            m.name = "East roof lining"
            m.isDoubleSided = true
            m.diffuse.contents = rgb(0.245,0.242,0.23)
            m.roughness.contents = 0.83
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float linerDaylight;
            #pragma body
            float2 p = abs(_surface.diffuseTexcoord);
            float h = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).y;
            float radius = max(p.x,p.y);
            float2 offset = float2(radius-22.36,max(0.0,min(p.x,p.y)-22.5));
            float gap = max(0.0,abs(h-29.85)-0.83);
            float d2 = dot(offset,offset)+gap*gap;
            float wash = 0.38*exp(-d2/9.0)+0.119*exp(-d2/106.0);
            // Shallow seams on the metal liner parallel to each eave.
            float run = min(p.x,p.y);
            float footprint = max(fwidth(run),0.001);
            float joint = abs(fract(run/1.125+0.5)-0.5)*1.125;
            float seam = (1.0-smoothstep(0.007,0.016+footprint,joint))
                       * (1.0-smoothstep(0.08,0.38,footprint));
            float edge = smoothstep(39.0,45.0,radius);
            float3 light = float3(0.043,0.041,0.038)*(1.0-0.61*edge)
                         + float3(0.72,0.84,1.0)*wash;
            _surface.diffuse.rgb *= 1.0-0.34*seam;
            _surface.emission.rgb += linerDaylight*light*(1.0-0.38*seam);
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"linerDaylight")
        case .eastDaylight:
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.77,0.86,0.98)
            m.emission.contents = rgb(0.37,0.46,0.6)
        case .dividerBand:
            m.diffuse.contents = rgb(0.355,0.342,0.33)
            m.roughness.contents = 0.74
            m.shaderModifiers = [.surface: """
            #pragma body
            float y = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).y;
            float edge = min(y-16.34,18.14-y);
            _surface.diffuse.rgb *= 0.62+0.38*smoothstep(0.0,0.42,edge);
            """]
        case .dividerHousing:
            m.diffuse.contents = rgb(0.84,0.825,0.785)
            m.roughness.contents = 0.71
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 panel = float2((p.y-12.44)/0.975,p.z/3.0);
            float2 dist = abs(fract(panel+0.5)-0.5);
            float2 blur = max(fwidth(panel),float2(0.001));
            float2 line = (1.0-smoothstep(float2(0.0),blur+0.004,dist))*min(float2(1.0),0.009/blur);
            float light = 0.86+0.14*smoothstep(12.4,15.6,p.y);
            _surface.diffuse.rgb *= light*(1.0-0.34*line.x-0.18*line.y);
            _surface.emission.rgb += float3(0.135,0.122,0.104)*light;
            """]
        case .dividerSteel:
            m.diffuse.contents = rgb(0.85,0.845,0.828)
            m.roughness.contents = 0.61
            m.shaderModifiers = [.surface: """
            #pragma body
            float h = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).y;
            float joint = abs(fract((h-0.18)/4.0+0.5)-0.5)*4.0;
            float aa = max(0.003,fwidth(h));
            float seam = (1.0-smoothstep(0.0,aa+0.01,joint))*min(1.0,0.026/aa);
            _surface.diffuse.rgb *= (1.0-0.42*seam)*(0.72+0.28*smoothstep(0.0,0.38,h));
            """]
        case .eastSteel:
            m.diffuse.contents = rgb(0.394,0.397,0.406)
            m.roughness.contents = 0.65
            m.metalness.contents = 0.42
        case .eastAlcove:
            panel(rgb(0.545,0.515,0.462),rgb(0.41,0.386,0.361),size:1.25,lineWidth:2,noise:0.054)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 wall = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float h = max(0.0,4.32-wall.y);
            float dx = (fract(wall.x/3.12)-0.5)*3.12;
            float wash = exp(-dx*dx/(0.29+0.33*h)-0.55*h);
            _surface.diffuse.rgb *= (0.74+0.26*smoothstep(0.0,0.65,h))*smoothstep(-0.2,0.29,wall.y);
            _surface.emission.rgb += float3(0.37,0.295,0.18)*wash;
            """]
        case .eastLining:
            panel(rgb(0.7,0.695,0.66),rgb(0.55,0.55,0.53),size:2.3,lineWidth:2,noise:0.025)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float pool = 0.85+0.15*cos(p.x*0.96);
            _surface.emission.rgb += float3(0.54,0.51,0.45)*pool*exp(-0.49*max(0.0,p.y-12.52));
            _surface.diffuse.rgb *= 1.0-0.56*smoothstep(15.1,16.83,p.y);
            """]
        case .eastBand:
            panel(rgb(0.62,0.624,0.62),rgb(0.5,0.51,0.5),size:1.5,lineWidth:1.5,noise:0.034)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 bandP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float gain = 0.82+0.18*smoothstep(7.85,9.3,bandP.y)-0.54*smoothstep(11.15,12.0,bandP.y);
            _surface.diffuse.rgb *= gain;
            _surface.emission.rgb += float3(0.125,0.13,0.135)*gain;
            """]
        case .eastLamp, .westLamp, .southLamp, .eastGlow:
            m.lightingModel = .constant
            m.diffuse.contents = mat == .eastGlow ? rgb(1,0.90,0.66) : rgb(0.92,0.955,1.0)
            m.emission.contents = mat == .eastGlow ? rgb(0.68,0.46,0.18) : NSColor.white
        case .hallFloor: panel(rgb(0.72, 0.69, 0.6), rgb(0.56, 0.55, 0.51), size: 6, lineWidth: 1, noise: 0.03,
                               roughness: 0.55)
        case .deskOak, .southBlocks:
            let desk = mat == .deskOak
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.53,0.31,0.16).setFill()
                rect.fill()
                for i in 0..<8 {
                    let f = CGFloat((i*3)%8)/104
                    for j in 1..<64 {
                        let tone = f+0.017*sin(CGFloat(j)*0.85)+0.011*sin(CGFloat(j)*2.85)
                        rgb((desk ? 0.77 : 0.62)+tone,(desk ? 0.54 : 0.355)+tone,
                            (desk ? 0.315 : 0.155)+tone).setFill()
                        CGRect(x:i*64+j,y:0,width:1,height:512).fill()
                    }
                }
            },size:desk ? 0.88 : 1.328)
            m.roughness.contents = 0.49
            if desk {
                m.emission.contents = rgb(0.32,0.22,0.14)
            } else {
                m.shaderModifiers = [.surface: """
                #pragma body
                float3 pos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                float2 cell = float2(pos.z/0.166,(pos.y-8.22)/0.29);
                cell.x -= 0.5*fmod(floor(cell.y),2.0);
                float shade = fract(sin(dot(floor(cell),float2(37.1,9.4)))*1432.4);
                float lip = smoothstep(0.01,0.24,fract(cell.y));
                float wash = exp(-abs(11.15-pos.y)*1.65);
                _surface.diffuse.rgb *= (0.78+0.42*shade)*(0.72+0.28*lip);
                _surface.emission.rgb += _surface.diffuse.rgb*(0.31+2.3*wash);
                """]
            }
        case .southTimber:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.24,0.14,0.07).setFill()
                rect.fill()
                for row in 0..<8 {
                    for col in 0..<16 {
                        let shade = CGFloat((col*13+row*17+col*row*7)%19)/140
                        let x = col*32, y = row*64
                        rgb(0.58+shade,0.34+shade,0.15+shade).setFill()
                        CGRect(x:x,y:y,width:31,height:62).fill()
                        rgb(0.4+shade,0.23+shade,0.09+shade).setFill()
                        CGRect(x:x,y:y,width:4,height:62).fill()
                        if (col+row)%2 == 0 { CGRect(x:x,y:y+54,width:31,height:8).fill() }
                    }
                }
            },size:2.4)
        case .walkwayCeiling:
            m.diffuse.contents = rgb(0.79,0.77,0.73)
            m.roughness.contents = 0.83
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float cove = p.x < -104.9 ? -104.91-p.x : p.x+102.41;
            float wash = exp(-max(cove,0.0)*1.45);
            float indirect = 0.17+0.85*wash;
            if (p.y<8.61 && p.x< -102.78 && p.x> -104.93) {
                indirect = 0.12+0.075*exp(-abs(p.x+102.79)*3.2);
            }
            _surface.emission.rgb = float3(1.0,0.949,0.91)*indirect;
            _surface.diffuse.rgb *= 0.65;
            """]
        case .walkwayPanel:
            m.diffuse.contents = rgb(0.71,0.68,0.63)
            m.roughness.contents = 0.29
            m.metalness.contents = 0.23
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 ray = (p-eye)/max(p.x-eye.x,0.12);
            float h = p.y-5.6;
            // Reflected cove, glass posts and daylight on the brushed wall.
            float projected = h+6.84*ray.y;
            float z = p.z+6.84*ray.z;
            float pane = abs(fract((z-35.4)/2.19375+0.5)-0.5);
            float windows = smoothstep(0.18,0.79,projected)*(1.0-smoothstep(2.52,3.16,projected));
            windows *= (0.32+0.68*smoothstep(0.01,0.15,pane));
            float strip = exp(-abs(h+4.12*ray.y-3.17)*3.6);
            float edge = smoothstep(0.0,0.21,h)*(1.0-smoothstep(2.43,2.86,h));
            _surface.emission.rgb = float3(0.96,0.88,0.79)*(0.086+0.103*edge+0.28*strip);
            _surface.emission.rgb += float3(0.71,0.84,1.0)*windows*0.14;
            """]
        case .walkwayStone:
            panel(rgb(0.78,0.76,0.71),rgb(0.66,0.64,0.61),size:0.84,lineWidth:1,noise:0.047,roughness:0.27)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float2 slope = (p.xz-eye.xz)/max(eye.y-p.y,0.2);
            float dist = max(0.0,p.x+107.6);
            float sill = 1.0-exp(-dist*5.0);
            float shadow = smoothstep(0.0,0.45,abs(p.x+102.6)-1.43);
            float span = abs(fract((p.z-83.8)/44.0+0.5)-0.5)*44.0;
            shadow = mix(shadow,1.0,smoothstep(18.8,19.66,span));
            if (p.z<63.8 || p.z>192.0) { shadow = 1.0; }
            float lit = smoothstep(0.75,1.45,dist/max(-slope.x,0.01));
            float z = p.z+dist*slope.y/max(-slope.x,0.01);
            float pane = abs(fract((z-35.4)/2.19375+0.5)-0.5);
            float ceiling = p.x+3.18*slope.x;
            float reflection = exp(-abs(ceiling+104.92)*2.2)+exp(-abs(ceiling+102.41)*2.2);
            _surface.diffuse.rgb *= float3(0.94,0.89,0.82)*(0.64+0.36*sill)*(0.55+0.45*shadow);
            _surface.emission.rgb += float3(1.0,0.92,0.83)*reflection*0.13;
            _surface.emission.rgb += float3(0.72,0.81,1.0)*sill*(1.0-lit)*smoothstep(0.02,0.20,pane)*0.17;
            """]
        case .southCabinet:
            m.diffuse.contents = rgb(0.79,0.75,0.67)
            m.emission.contents = rgb(0.28,0.25,0.21)
            m.roughness.contents = 0.58
        case .southOfficeTile:
            panel(rgb(0.72,0.68,0.61),rgb(0.48,0.46,0.42),size:0.60,lineWidth:2,noise:0.024,roughness:0.46)
        case .southStone:
            panel(rgb(0.81,0.795,0.76),rgb(0.68,0.67,0.65),size:0.9,lineWidth:1,noise:0.037,roughness:0.28)
        case .southFluting:
            tiled(tileImage(base:rgb(0.64,0.64,0.67),line:rgb(0.32,0.32,0.35),
                            lineWidth:50,noise:0.006,vertical:false),size:0.089)
            m.metalness.contents = 0.22
            m.roughness.contents = 0.57
        case .southShutter:
            tiled(tileImage(base:rgb(0.79,0.78,0.76),line:rgb(0.49,0.48,0.46),
                            lineWidth:38,noise:0.008,vertical:false),size:0.084)
            m.metalness.contents = 0.25
            m.roughness.contents = 0.45
        case .southReveal:
            m.diffuse.contents = rgb(0.90,0.87,0.82)
            m.roughness.contents = 0.68
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float uplight = exp(-abs(pos.y-9.55)*1.4);
            float rib = abs(fract((pos.z-243.08)/1.76+0.5)-0.5);
            _surface.diffuse.rgb *= 0.87+0.13*smoothstep(0.02,0.16,rib);
            _surface.emission.rgb += float3(0.42,0.35,0.28)*uplight;
            """]
        case .suiteBlue:
            panel(rgb(0.205,0.264,0.407),rgb(0.19,0.244,0.395),size:0.72,lineWidth:1,noise:0.076,roughness:1)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float edge = min(12.86667-abs(p.x+32.80333),min(245.93-p.z,p.z-(p.x > -24.93667 ? 230.13 : 230.93)));
            float pool = sin((p.x+31.0033)*3.14159/(p.x< -31.0033 ? 7.3333 : 5.53333))*sin((p.z-230.93)*0.41888);
            _surface.diffuse.rgb *= (0.68+0.32*smoothstep(0.0,1.05,edge))*(0.94+0.26*pool*pool);
            """]
        case .suiteSoffit:
            m.diffuse.contents = rgb(0.34,0.35,0.42)
            m.emission.contents = rgb(0.21,0.212,0.254)
        case .suiteVault, .suitePlaster:
            m.diffuse.contents = rgb(0.85,0.84,0.828)
            m.roughness.contents = 0.92
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            if (p.y>10.0) {
                float w = p.x < -31.0033 ? 7.33333 : 5.53333;
                float2 q = abs(fract((p.xz+float2(31.0033,-230.93))/float2(w,7.5))-0.5)*float2(w,7.5);
                float2 v = q-float2(w*0.5-1.47,2.28);
                float rim = length(max(v,float2(0.0)))+min(0.0,max(v.x,v.y))-0.51;
                _surface.emission.rgb = float3(0.35,0.347,0.34)+float3(0.74,0.71,0.67)*exp(-abs(rim)*3.0);
            } else {
                float h = p.y-5.647;
                float pool = pow(abs(cos((p.x+31.0033)*1.63)),4.0)*exp(-abs(h-3.18)*1.28);
                _surface.diffuse.rgb *= 0.60;
                _surface.emission.rgb = float3(0.41,0.399,0.393)*(0.68+0.32*smoothstep(0.0,0.65,h)+0.45*pool-0.4*smoothstep(3.5,4.0,h));
            }
            """]
        case .southCove, .southGlow:
            m.diffuse.contents = rgb(0.88,0.875,0.86)
            m.emission.contents = mat == .southGlow ? rgb(0.9,0.9,0.91) : rgb(0.65,0.65,0.66)
            m.roughness.contents = 0.85
            if mat == .southCove {
                m.shaderModifiers = [.surface: """
                #pragma body
                float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
                if (pos.y<14.2 && pos.z>218.5 && pos.x < -87.7) {
                    float wash = exp(-abs(pos.x+91.94)*1.65)*smoothstep(254.0,255.0,pos.z);
                    _surface.emission.rgb *= float3(1.0,0.91,0.80);
                    _surface.emission.rgb += float3(0.56,0.29,0.095)*wash;
                }
                """]
            }
        case .southSlot:
            tiled(bitmap(width:128,height:128) { rect in
                rgb(0.24,0.23,0.22).setFill()
                rect.fill()
                rgb(0.52,0.51,0.49).setFill()
                for i in 0..<8 { CGRect(x:0,y:i*16,width:128,height:4).fill() }
            },size:0.64)
        case .galleryScreen:
            m.diffuse.contents = rgb(0.62,0.62,0.59)
            m.isDoubleSided = true
            m.metalness.contents = 0.3
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 grid = float2(p.x/0.115,(p.y-5.76)/0.1);
            grid.x += 0.5 * fmod(floor(grid.y),2.0);
            float distanceToHole = length(fract(grid)-0.5);
            if (distanceToHole < 0.34) { discard_fragment(); }
            _surface.diffuse.rgb *= 0.62+0.38*smoothstep(0.34,0.41,distanceToHole);
            """]
        case .streetLanding, .galleryLanding, .walkwayLanding:
            m.diffuse.contents = rgb(0.45,0.44,0.43)
            m.metalness.contents = 0.42
            m.roughness.contents = 0.35
            m.shaderModifiers = [.surface: """
            #pragma body
            float2 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xz;
            float groove = \(mat == .streetLanding ? "(p.x+p.y)*0.70710678" : (mat == .walkwayLanding ? "p.x" : "p.y"))*62.0;
            float contrast = 1.0-smoothstep(0.18,0.6,fwidth(groove));
            _surface.diffuse.rgb *= 0.82+0.42*contrast*cos(groove*6.283185);
            """]
        case .galleryDining:
            // The Galleria restaurants have a pale tiled finish, distinct
            // from the black-and-white checkerboard at Dim Sum Terrace.
            panel(rgb(0.84,0.78,0.68),rgb(0.58,0.5,0.4),size:0.6,lineWidth:1.4,noise:0.065,roughness:0.34)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float x = (p.x-391.0)/1.0516+391.0;
            float v = p.z > 0.0 ? p.z-13.4 : -p.z-21.0;
            float u = p.z > 0.0 ? min(abs(x-324.8),abs(x-412.7)) : min(abs(x-368.7),abs(x-456.65));
            float row = abs(fract((v-1.04)/2.75+0.5)-0.5)*2.75;
            float shade = smoothstep(1.0,1.75,u)*(1.0-smoothstep(0.36,1.17,row));
            _surface.diffuse.rgb *= 1.0-0.38*shade;
            """]
        case .galleryStone:
            panel(rgb(0.85,0.75,0.67),rgb(0.54,0.49,0.41),size:0.6,lineWidth:1.8,noise:0.13,roughness:0.23)
        case .galleryWeb:
            // The web is vertical, so measure transverse distance along
            // the 6 in 17.2 roof pitch to keep the holes circular.
            m.diffuse.contents = rgb(0.45,0.435,0.41)
            m.roughness.contents = 0.49
            m.metalness.contents = 0.31
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float z = abs(p.z+3.8);
            float phase = fract(z*38.0/17.2)-0.5;
            float y = p.y-25.6575+z*6.0/17.2;
            float radius = length(float2(phase*(17.2/38.0),y));
            if (radius < 0.118) { discard_fragment(); }
            _surface.diffuse.rgb *= 0.62+0.38*smoothstep(0.119,0.141,radius);
            """]
        case .gallerySoffit:
            panel(rgb(0.54,0.515,0.465),rgb(0.46,0.43,0.38),size:2.3,lineWidth:1,noise:0.018)
            m.roughness.contents = 0.9
        case .galleryDuct:
            m.diffuse.contents = rgb(0.44,0.436,0.413)
            m.metalness.contents = 0.39
            m.roughness.contents = 0.46
        case .galleryWindow:
            m.diffuse.contents = rgb(0.34,0.39,0.42)
            m.roughness.contents = 0.32
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float rise = smoothstep(10.45,16.0,p.y)*(1.0-0.44*smoothstep(18.0,20.0,p.y));
            float cell = floor((p.x-391.0)/2.308262+131.6/2.195);
            float haze = fract(sin(74.22*cell)*182.47);
            float sill = smoothstep(10.5,11.5,p.y);
            _surface.emission.rgb += float3(0.90,0.955,1.0)*(0.14*sill+rise*(0.71+0.19*haze));
            """]
        case .galleryMarble:
            panel(rgb(0.91,0.89,0.82),rgb(0.72,0.69,0.62),size:0.6,lineWidth:1.5,noise:0.082,roughness:0.25)
        case .galleryGuide:
            m.diffuse.contents = rgb(0.76,0.345,0.178)
            m.roughness.contents = 0.46
        case .galleryDecal:
            m.diffuse.contents = bitmap(width:128,height:128) { rect in
                rgb(0.98,0.97,0.92).setFill()
                NSBezierPath(ovalIn:rect).fill()
                rgb(0.09,0.12,0.16).setFill()
                for x in [38,78] {
                    NSBezierPath(ovalIn:CGRect(x:x,y:27,width:13,height:13)).fill()
                }
                let cart = NSBezierPath()
                cart.move(to:CGPoint(x:21,y:91))
                for p in [CGPoint(x:34,y:91),CGPoint(x:43,y:48),CGPoint(x:85,y:48),
                          CGPoint(x:98,y:77),CGPoint(x:39,y:77)] { cart.line(to:p) }
                cart.lineWidth = 7
                rgb(0.09,0.12,0.16).setStroke()
                cart.stroke()
                let red = NSBezierPath(ovalIn:rect.insetBy(dx:6,dy:6))
                red.move(to:CGPoint(x:23,y:105))
                red.line(to:CGPoint(x:105,y:23))
                red.lineWidth = 10
                rgb(0.8,0.1,0.085).setStroke()
                red.stroke()
            }
            m.isDoubleSided = true
            m.diffuse.mipFilter = .linear
            m.shaderModifiers = [.surface: """
            #pragma body
            if (_surface.diffuse.a < 0.45) { discard_fragment(); }
            """]
        case .galleryAisle:
            panel(rgb(0.78,0.77,0.74),rgb(0.64,0.63,0.6),size:1.2,lineWidth:1,noise:0.023,roughness:0.32)
        case .galleryStripe:
            m.diffuse.contents = rgb(0.235,0.24,0.245)
            m.roughness.contents = 0.42
        case .lobbyFloor: panel(rgb(0.6, 0.58, 0.55), rgb(0.44, 0.43, 0.4), size: 1.2, lineWidth: 2, noise: 0.018,
                                roughness: 0.22)
        case .concrete: panel(rgb(0.66, 0.66, 0.64), rgb(0.58, 0.58, 0.56), size: 3.6, noise: 0.0315, roughness: 0.9)
        case .wallPanel: panel(rgb(0.72, 0.73, 0.74), rgb(0.5, 0.52, 0.54), size: 3, lineWidth: 2, noise: 0.0135,
                               roughness: 0.5, metalness: 0.25)
        case .atriumGlass:
            m.diffuse.contents = rgb(0.83, 0.88, 0.9)
            m.emission.contents = rgb(0.79, 0.8, 0.79)
            m.transparency = 0.54
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
        case .shellMetal:
            m.diffuse.contents = rgb(0.68,0.71,0.74)
            m.metalness.contents = 0.56
            m.roughness.contents = 0.38
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 w = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 delta = abs(abs(w.xz-float2(0.8,0.0))-23.5);
            float depth = max(delta.x,delta.y);
            if (depth<8.1 && w.y>5.59 && w.y<27.31) {
                // Recessed pipework and diagonals receive less skylight
                // than the channels projecting beyond the curtain wall.
                float exposed = smoothstep(7.38,7.85,depth);
                float hood = smoothstep(0.0,3.7,27.3-w.y);
                _surface.diffuse.rgb *= mix(0.69,0.86,exposed)*(0.72+0.28*hood);
                _surface.metalness = mix(0.48,0.56,exposed);
            }
            """]
        case .westSkylight:
            // Frosted roof lights diffuse the sky from below. The external
            // surface stays grey enough to read the aluminium glazing bars.
            tiled(bitmap(width:16,height:16) { rect in
                rgb(0.59,0.65,0.68,0.76).setFill()
                rect.fill(using:.copy)
            },size:1.375)
            m.roughness.contents = 0.68
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.isDoubleSided = true
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 cell = floor((p.xz-float2(-14.0,85.3))/1.375);
            float pane = fract(sin(dot(cell,float2(42.12,78.27)))*785.4);
            float above = smoothstep(-0.2,0.2,scn_frame.inverseViewTransform[3].y-p.y);
            _surface.diffuse.rgb *= 0.89+0.12*pane;
            // Frosted panes have a slightly warmer, darker border
            // where they overlap the glazing bars.
            float2 uv = fract((p.xz-float2(-14.0,85.3))/1.375);
            float2 edge = min(uv,1.0-uv);
            float inset = smoothstep(0.01,0.09,min(edge.x,edge.y));
            float3 light = mix(float3(0.52,0.45,0.34),float3(0.94,0.884,0.79),inset);
            _surface.emission.rgb += light*(1.0-above)*(0.92+0.08*pane);
            """]
        case .westTerracePane, .westTerraceSlope:
            // Keep the roof lantern and pivoting entrance leaves independent.
            let slope = mat == .westTerraceSlope
            m.name = slope ? "Atrium raked glass" : "Atrium terrace glass"
            m.lightingModel = .constant
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.isDoubleSided = true
            m.diffuse.contents = NSColor.white
            m.transparency = slope ? 0.94 : 0.82
            m.transparencyMode = .singleLayer
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 ray = normalize(p-scn_frame.inverseViewTransform[3].xyz);
            float3 r = reflect(ray,n);
            bool west = abs(n.x)>abs(n.z);
            float t = west ? (p.z-84.0)/1.40625 : (p.x+14.8)/1.4;
            float pane = fract(sin(floor(t)*39.67)*872.35);
            float edge = smoothstep(0.02,0.063,min(fract(t),1.0-fract(t)));
            float grazing = pow(1.0-abs(dot(ray,n)),3.0);
            float sky = smoothstep(-0.025,0.09,r.y+0.009*(pane-0.5));
            float3 tint = mix(float3(0.071,0.091,0.094),float3(0.29,0.36,0.416),sky);
            if (p.y > 20.43) {
                // The projecting band looks down at the shaded terrace.
                tint = mix(float3(0.009,0.016,0.019),float3(0.072,0.092,0.101),sky);
            } else if (!west && r.z < -0.01 && r.y > -0.12) {
                // Project the tower's sloping front onto the upright return.
                float k = (31.2+0.6245*(p.y-27.3)-p.z)/(r.z-0.6245*r.y);
                float2 hit = p.xy+r.xy*k;
                float halfSpan = 31.2+0.6245*(hit.y-27.3);
                float x = abs(hit.x-0.8);
                float inside = min(min(halfSpan-x,x+halfSpan-47.0),min(hit.y-27.3,52.6-hit.y));
                float3 pier = p+r*((31.2-p.z)/r.z);
                float post = min(7.7-abs(abs(pier.x-0.8)-23.5),27.3-pier.y);
                tint = mix(tint,float3(0.048,0.067,0.082),smoothstep(-0.55,0.55,post));
                tint = mix(tint,float3(0.15,0.16,0.164),smoothstep(-0.65,0.65,inside));
            } else if (west && r.x < -0.01) {
                // Four perimeter reflectors over the raised timber strip.
                float3 hit = p+r*((-79.7-p.x)/r.x);
                float dz = min(min(abs(hit.z-65.2),abs(hit.z-106.8)),min(abs(hit.z-150.7),abs(hit.z-193.4)));
                float disc = min(3.1-dz,0.18-abs(hit.y-23.6));
                float stem = min(0.23-abs(dz-2.34),22.87-hit.y);
                tint *= 1.0-0.52*smoothstep(-0.28,0.28,max(disc,stem));
            }
            // A bright diffusing band from the indoor side, with the
            // darker reflected terrace retained on the exterior.
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            bool insideGallery = west ? eye.x > -14.8 : eye.z > 84.0;
            if (insideGallery && eye.y<25.6) {
                float daylight = smoothstep(15.2,20.7,p.y);
                tint = mix(float3(0.46,0.445,0.44),float3(0.80,0.82,0.94),daylight);
            }
            _surface.diffuse.rgb = tint*(0.86+0.2*pane+0.25*grazing)*(0.48+0.52*edge);
            """]
        case .westEave, .westSash:
            // The leaning band reflects the deck, the upright windows the sky.
            let inclined = mat == .westEave
            let tint = inclined ? rgb(0.15,0.18,0.18,0.68) : rgb(0.49,0.54,0.53,0.41)
            tiled(bitmap(width:16,height:16) { rect in
                tint.setFill()
                rect.fill(using:.copy)
            },size:1)
            m.roughness.contents = inclined ? 0.21 : 0.34
            m.metalness.contents = 0.16
            m.blendMode = .alpha
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 ray = normalize(p-scn_frame.inverseViewTransform[3].xyz);
            float grazing = pow(1.0-abs(dot(n,ray)),3.0);
            float sky = smoothstep(-0.12,0.26,reflect(ray,n).y);
            float along = abs(n.x)>abs(n.z) ? (p.z-84.0)/1.40625 : (p.x+14.8)/1.4;
            float pane = fract(sin(floor(along)*39.67)*872.35);
            _surface.emission.rgb += mix(float3(0.026,0.026,0.022),float3(0.20,0.23,0.24),sky)
                * (0.68+0.22*pane+0.35*grazing);
            """]
        case .towerIncline:
            m.name = "Tower escalator glazing"
            m.diffuse.contents = rgb(0.08,0.29,0.39,0.36)
            m.roughness.contents = 0.12
            m.metalness.contents = 0.37
            m.isDoubleSided = false
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.shaderModifiers = [.surface: """
            #pragma transparent
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 ray = normalize(pos-eye);
            float grazing = pow(1.0-abs(ray.z),3.0);
            float slope = 22.55/46.4;
            float height = pos.y-35.15+(pos.x-38.3)*slope;
            float col = (pos.x+(3.4-height)*slope/(1.0+slope*slope)-43.5)*18.0/41.2;
            float row = (height+1.64)/1.26;
            float pane = fract(sin(floor(col)*29.52+floor(row)*11.2)*139.6);
            float open = smoothstep(43.6,49.0,pos.x);
            float3 tint = float3(0.105,0.225,0.31);
            bool outside = (eye.z+20.9)*sign(pos.z+20.9)>1.74;
            if (outside) {
                // The plaza-facing panes reflect the sky and darken
                // beneath the overhanging east corner of the tower.
                float2 uv = fract(float2(col,row));
                float2 edge = min(uv,1.0-uv);
                float gasket = smoothstep(0.005,0.023,min(edge.x,edge.y*0.55));
                float light = smoothstep(47.0,52.5,pos.x+0.56*height);
                float sky = smoothstep(-0.05,0.44,ray.y);
                float3 shade = float3(0.008,0.028,0.047);
                float3 blue = mix(float3(0.012,0.075,0.103),float3(0.123,0.273,0.348),sky);
                float roof = 1.0-smoothstep(0.0,0.095,abs(ray.y-0.16+0.014*(pane-0.5)));
                float3 reflected = mix(shade,blue,light)*(0.81+0.32*pane)*(0.52+0.48*gasket);
                _surface.diffuse.rgb *= 0.14;
                _surface.diffuse.a = 0.90+0.08*grazing;
                _surface.emission.rgb += reflected+float3(0.018,0.033,0.047)*roof*open;
            } else {
                // Leave the city visible through the nearer face when riding.
                _surface.diffuse.a = 0.34+0.38*grazing;
                float sky = smoothstep(-0.18,0.42,ray.y);
                float gain = (0.32+0.68*open)*(0.81+0.34*pane);
                _surface.emission.rgb += tint*sky*(0.74+grazing)*gain;
            }
            """]
        case .escalatorPane:
            m.name = "Plaza and roof glazing"
            m.diffuse.contents = rgb(0.08,0.29,0.39,0.36)
            m.roughness.contents = 0.12
            m.metalness.contents = 0.37
            m.isDoubleSided = false
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.shaderModifiers = [.surface: """
            #pragma transparent
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 ray = normalize(pos-eye);
            float sky = smoothstep(-0.18,0.42,ray.y);
            float grazing = pow(1.0-abs(ray.z),3.0);
            // Closed thin boxes have a face towards each observer.
            // Blend only that face so the tint is applied once per wall.
            _surface.diffuse.a = 0.34+0.38*grazing;
            float grade = 35.15-(pos.x-38.3)*22.55/46.4;
            float height = pos.y-grade;
            float column = floor((pos.x+(3.4-height)*0.393-43.5)*18.0/41.2);
            float pane = fract(sin(column*29.52+floor(height/0.84)*11.2)*139.6);
            // The landing shades the uphill end. A reflected roof band
            // crosses the panes as the observer walks past the tower.
            float open = smoothstep(43.6,49.0,pos.x);
            float stripe = 1.0-smoothstep(0.018,0.082,abs(ray.y-0.16));
            float gain = (0.32+0.68*open)*(0.81+0.34*pane);
            _surface.emission.rgb += float3(0.105,0.225,0.31)*sky*(0.74+grazing)*gain
                +float3(0.05,0.075,0.115)*stripe*open;
            """]
        case .pierFrame:
            m.diffuse.contents = rgb(0.32,0.39,0.42)
            m.metalness.contents = 0.73
            m.roughness.contents = 0.29
        case .pierWeb:
            // Pale painted steel behind the blue curtain wall. Indirect
            // light reaches the faces of the webs between the floor trays.
            m.diffuse.contents = rgb(0.71,0.76,0.79)
            m.roughness.contents = 0.52
            m.metalness.contents = 0.18
            m.emission.contents = rgb(0.235,0.265,0.29)
        case .towerBrace:
            m.diffuse.contents = rgb(0.84,0.86,0.88)
            m.roughness.contents = 0.48
            m.emission.contents = rgb(0.29,0.31,0.34)
        case .towerCurtain:
            // Irregular vertical folds with intermittent deeper seams.
            tiled(bitmap(width:512,height:16) { _ in
                for i in 0..<512 {
                    let t = CGFloat(i)*CGFloat.pi/256
                    let phase = 13*t+0.37*sin(5*t)+0.48*sin(2*t)
                    let fold = 0.59+0.11*cos(phase)-0.12*sin(2*phase)
                    let v = fold-0.055*cos(t)-0.04*cos(3*t)
                    rgb(v*0.92,v,v*0.93).setFill()
                    CGRect(x:i,y:0,width:1,height:16).fill()
                }
            },size:1.68)
            m.roughness.contents = 0.92
        case .bayTrim:
            m.diffuse.contents = rgb(0.30,0.30,0.29)
            m.roughness.contents = 0.49
            m.metalness.contents = 0.42
        case .towerBay:
            tiled(bitmap(width:16,height:16) { rect in
                rgb(0.065,0.19,0.29,0.32).setFill()
                rect.fill(using:.copy)
            },size:1)
            m.roughness.contents = 0.13
            m.metalness.contents = 0.24
            m.blendMode = .alpha
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 p = abs(pos.xz-float2(0.8,0.0));
            float opening = 5.1-min(p.x,p.y)-0.83*(pos.y-35.16);
            float sky = smoothstep(-0.2,0.2,opening);
            float waterfront = smoothstep(30.0,33.0,p.x)*(1.0-step(0.8,pos.x));
            float station = 1.0-step(-30.0,pos.z);
            if (station>0.5) {
                // Project the reflected ray onto the mouth of the triangular fold.
                // Only the slice below the projecting lamp shelf can see the sky.
                float3 ray = pos-scn_frame.inverseViewTransform[3].xyz;
                float travel = 5.6/max(0.2,ray.z);
                float2 hit = float2(pos.x-0.8,pos.y)+travel*ray.xy;
                float aperture = (50.61-hit.y)*(15.8/23.31)-abs(hit.x);
                float openSky = smoothstep(-0.22,0.26,aperture)*(1.0-smoothstep(41.70,42.03,hit.y));
                float tint = 0.94+0.06*cos(floor((pos.x-0.8)/1.68)*7.21);
                _surface.diffuse.a = 0.36+0.025*openSky;
                _surface.diffuse.rgb *= 0.53;
                _surface.emission.rgb += tint*mix(float3(0.006,0.009,0.015),float3(0.012,0.071,0.207),openSky);
            } else {
                _surface.diffuse.a = 0.50+0.07*sky+0.10*waterfront;
                _surface.emission.rgb += float3(0.008,0.022,0.048)*sky;
            }
            """]
        case .platformTile:
            panel(rgb(0.48,0.48,0.46),rgb(0.31,0.32,0.33),size:0.4,lineWidth:4,noise:0.018)
        case .stationBlue:
            m.diffuse.contents = rgb(0.035,0.105,0.24)
        case .stationGlazing:
            m.diffuse.contents = rgb(0.77,0.85,0.88)
            m.isDoubleSided = true
            m.transparency = 0.54
            m.transparencyMode = .singleLayer
            m.roughness.contents = 0.34
            m.writesToDepthBuffer = false
        case .entryGlass:
            m.name = "Entrance curtain wall"
            // On the outside of the vestibule trace the view back into
            // the shaded gap under the tower. Leave the view out clear.
            m.diffuse.contents = rgb(0.51,0.66,0.72,0.2)
            m.blendMode = .alpha
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.16
            m.shaderModifiers = [.surface: """
            #pragma transparent
            #pragma body
            float3 point = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            if (eye.x<31.92 && point.x<32.01) {
                float3 ray = normalize(point-eye);
                ray.x = -ray.x;
                float2 pane = floor(float2(point.z/1.4,(point.y-10.22)/1.88));
                float tint = fract(sin(dot(pane,float2(17.13,36.89)))*874.51);
                ray.y += (tint-0.5)*0.009;
                float fresnel = pow(1.0-abs(ray.x),3.0);
                float edge = min((point.x+46.2)/max(-ray.x,0.001),
                                 (47.0-sign(ray.z)*point.z)/max(abs(ray.z),0.001));
                float ceiling = smoothstep(33.2,34.2,point.y+ray.y*edge);
                float sky = smoothstep(0.0,0.12,ray.y)*(1.0-ceiling);
                float3 light = mix(float3(0.07,0.088,0.10),float3(0.43,0.62,0.77),sky);
                // Intersect the 15.4 m square tower piers and their rails.
                float2 origin = point.xz-float2(0.8,0.0);
                float2 inv = sign(ray.xz)/max(abs(ray.xz),float2(0.0001));
                float nearHit = 200.0;
                for (int i=0;i<4;i++) {
                    float2 center = float2(i<2 ? 23.5 : -23.5, i%2==0 ? 23.5 : -23.5);
                    float2 toCenter = (center-origin)*inv;
                    float2 halfRange = 7.7*abs(inv);
                    float2 enter = toCenter-halfRange;
                    float2 leave = toCenter+halfRange;
                    float t = max(enter.x,enter.y);
                    float h = point.y+ray.y*t;
                    if (t>0.0 && t<nearHit && t<min(leave.x,leave.y) && h<27.4 && h>5.6) {
                        nearHit = t;
                        float2 local = origin+ray.xz*t-center;
                        float u = enter.x>enter.y ? local.y : local.x;
                        float2 grid = abs(fract(float2(u/1.275,(h-5.6)/\(TowerPierGrid.pitch)))-0.5);
                        float rail = smoothstep(0.414,0.49,max(grid.x,grid.y));
                        light = float3(0.023,0.046,0.068)+rail*0.094;
                    }
                }
                float roof = (12.51-point.y)/(abs(ray.y)<0.001 ? 0.001 : ray.y);
                float2 hit = point.xz+ray.xz*roof;
                if (roof>0.0 && roof<nearHit && hit.x>=16.38 && hit.x<31.83 && abs(hit.y)<7.86) {
                    float seam = smoothstep(0.438,0.497,abs(fract((hit.x-16.85)/1.64)-0.5));
                    light = float3(0.075,0.08,0.09)+seam*0.08;
                }
                _surface.diffuse.rgb = float3(0.024,0.05,0.065);
                _surface.diffuse.a = 0.69+0.09*tint+0.21*fresnel;
                _surface.emission.rgb = light*(0.64+0.12*tint+0.21*fresnel);
            }
            """]
        case .clearPane, .pierPane:
            let tint = mat == .pierPane ? rgb(0.045,0.14,0.18,0.46) : rgb(0.65,0.81,0.88,0.15)
            tiled(bitmap(width: 16, height: 16) { rect in
                tint.setFill()
                rect.fill(using: .copy)
            }, size: 1)
            m.roughness.contents = 0.09
            m.blendMode = .alpha
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            if mat == .clearPane {
                // The terrace beyond the arrival wall is in direct daylight.
                // Limit glare to inward views of the upper and lower glazing.
                m.shaderModifiers = [.surface: """
                #pragma body
                float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
                float3 camera = scn_frame.inverseViewTransform[3].xyz;
                if (p.x>267.0 && p.x<475.0 && p.y>5.58 && p.y<9.25 &&
                    (abs(p.z-13.28)<0.06 || abs(p.z+20.88)<0.06)) {
                    float3 sight = normalize(p-camera);
                    float oblique = pow(1.0-abs(sight.z),3.0);
                    float hood = smoothstep(7.25,8.52,p.y);
                    _surface.diffuse.rgb = float3(0.09,0.095,0.10);
                    _surface.diffuse.a = 0.18+0.16*hood+0.23*oblique;
                    _surface.emission.rgb += float3(0.046,0.057,0.072)*oblique*(1.0-hood);
                }
                bool upperPane = abs(p.z-73.5)<0.08 && p.y>5.58 && p.y<12.48 && p.x<21.5;
                bool lowerPane = abs(p.z-74.02)<0.08 && p.y<4.81 && p.x<(-4.3);
                if ((upperPane || lowerPane) && p.x>(-21.5) && camera.z>74.2) {
                    float glare = smoothstep(74.2,83.0,camera.z)*(1.0-smoothstep(-4.0,7.0,p.x));
                    float sky = 0.27+0.58*smoothstep(0.0,10.0,p.y);
                    _surface.emission.rgb += float3(0.88,0.94,1.0)*sky*glare;
                }
                """]
            }
            if mat == .pierPane {
                // Fallback for a bundle without city context. Metal arrays
                // require a nonzero length, even when the loop is skipped.
                func table(_ name:String,_ row:(SkylineBlock)->String) -> String {
                    let values = skyline.isEmpty ? "float4(0.0)" : skyline.map(row).joined(separator:",")
                    return "const float4 \(name)[] = {\(values)};"
                }
                let blocks = table("frames") { "float4(\($0.center.x),\($0.center.y),\($0.axis.x),\($0.axis.y))" }
                    + table("limits") { "float4(\($0.halfSize.x),\($0.halfSize.y),\($0.base),\($0.roof))" }
                m.shaderModifiers = [.surface: """
                #pragma body
                float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
                float2 p = abs(pos.xz-float2(0.8,0.0));
                if (max(p.x,p.y)<32.0 && min(p.x,p.y)>15.5) {
                    float3 eye = scn_frame.inverseViewTransform[3].xyz;
                    float3 ray = normalize(pos-eye);
                    float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
                    float2 cell = floor(float2((dot(p,abs(n.zx))-23.5)/1.275,(pos.y-5.6)/\(TowerPierGrid.pitch)));
                    float tint = fract(sin(dot(cell,float2(38.17,15.52)))*127.2);
                    // Trace the reflection up to the edge of the conference
                    // floors. From the opposite pier the sky is visible only
                    // through the slot between the base and the sloping skin.
                    float3 reflected = reflect(ray,n);
                    float grazing = 1.0-saturate(abs(dot(n,ray)));
                    float fresnel = grazing*grazing*grazing;
                    float2 local = pos.xz-float2(0.8,0.0);
                    float2 dir = reflected.xz;
                    float2 exitDist = (47.0-sign(dir)*local)/max(abs(dir),float2(0.0001));
                    float travel = min(exitDist.x,exitDist.y);
                    float horizon = reflected.y+0.026*(tint-0.5);
                    float altitude = pos.y+travel*horizon;
                    float open = 1.0-smoothstep(49.5,53.0,altitude);
                    float sky = open*smoothstep(0.012,0.115,horizon);
                    float2 atEdge = local+dir*travel;
                    float2 pane = fract(float2((dot(p,abs(n.zx))-23.5)/1.275,(pos.y-5.6)/\(TowerPierGrid.pitch)));
                    float border = min(min(pane.x,1.0-pane.x),min(pane.y,1.0-pane.y));
                    float bevel = 1.0-smoothstep(0.012,0.042,border);
                    // An inward-facing pane sees the opposite 15.4 m pier
                    // until the reflected ray clears its outer corner.
                    float2 faceAxis = abs(n.xz);
                    float origin = dot(local,faceAxis);
                    float across = dot(dir,faceAxis);
                    float t = (abs(origin)+15.8)/max(abs(across),0.0001);
                    float lateral = dot(local+t*dir,faceAxis.yx);
                    float opposite = 1.0-smoothstep(7.5,8.1,abs(abs(lateral)-23.5));
                    opposite *= (origin*across<0.0 ? 1.0 : 0.0);
                    opposite *= 1.0-smoothstep(26.7,27.4,pos.y+t*horizon);
                    float bars = smoothstep(0.425,0.49,abs(fract((pos.y+t*horizon-5.6)/\(TowerPierGrid.pitch))-0.5));
                    // A small change in alignment between glazing units
                    // breaks up the reflected silhouette at the mullions.
                    float2 sight = dir+float2(-dir.y,dir.x)*(tint-0.5)*0.013;
                    float nearest = 2000.0;
                    float facade = 0.0;
                    if (open>0.0 && horizon>0.0 && sight.y<0.0) {
                        \(blocks)
                        for (int i=0; i<\(skyline.count); ++i) {
                            float4 frame = frames[i];
                            float4 box = limits[i];
                            float2 side = float2(-frame.w,frame.z);
                            float2 delta = frame.xy-pos.xz;
                            float2 offset = float2(dot(delta,frame.zw),dot(delta,side));
                            float2 stepDir = float2(dot(sight,frame.zw),dot(sight,side));
                            float2 inv = select(float2(-1.0),float2(1.0),stepDir>=0.0)/max(abs(stepDir),float2(0.00001));
                            float2 front = offset*inv-box.xy*abs(inv);
                            float2 back = offset*inv+box.xy*abs(inv);
                            float hit = max(front.x,front.y);
                            float height = pos.y+hit*horizon;
                            if (hit>0.0 && hit<nearest && hit<min(back.x,back.y) && height>=box.z && height<=box.w) {
                                nearest = hit;
                                float facing = front.x>front.y ? abs(stepDir.x) : abs(stepDir.y);
                                float floorBand = smoothstep(0.23,0.48,abs(fract((box.w-height)/3.8)-0.5));
                                facade = 0.10+0.32*facing+0.16*floorBand;
                            }
                        }
                    }
                    float skyline = smoothstep(0.018,0.056,horizon)*(nearest<2000.0 ? facade : 1.0);
                    float skyLight = sky*skyline*(1.0-opposite);
                    float seam = smoothstep(0.45,0.49,abs(fract((atEdge.x+atEdge.y)/4.7)-0.5));
                    float soffit = (1.0-open)*(1.0-0.7*seam);
                    // Station elevation shows a dark blue frontal face and
                    // a bright sliver of sky on the inward return. Keep
                    // the reflected buildings darker than the open sky.
                    float glint = skyLight*(0.72+0.56*tint)*(0.014+1.65*fresnel);
                    float edgeSky = smoothstep(0.42,0.88,grazing)*skyLight;
                    _surface.metalness = 0.76;
                    _surface.roughness = 0.24+0.08*tint;
                    _surface.diffuse.rgb = float3(0.002,0.008,0.019)*(0.55+0.6*tint);
                    _surface.emission.rgb += float3(0.44,0.73,1.0)*glint + float3(0.32,0.38,0.44)*edgeSky
                        +float3(0.018,0.016,0.014)*soffit+float3(0.012,0.019,0.023)*bevel
                        +float3(0.02,0.03,0.043)*opposite*bars;
                    _surface.diffuse.a = min(0.91,0.48+0.14*tint+0.27*glint+0.15*fresnel);
                } else if (pos.z>=210.5 && pos.z<228.99 && pos.x< -90.5 && pos.x> -108.2 &&
                           scn_frame.inverseViewTransform[3].x<pos.x) {
                    float3 ray = normalize(pos-scn_frame.inverseViewTransform[3].xyz);
                    float sky = smoothstep(-0.02,0.45,ray.y);
                    _surface.diffuse.rgb = float3(0.012,0.055,0.09);
                    _surface.diffuse.a = 0.71;
                    _surface.emission.rgb = mix(float3(0.01,0.06,0.069),float3(0.012,0.142,0.26),sky);
                } else if (pos.z>=228.99 && pos.z<=391.01 && pos.x< -101.5 && pos.x> -103.4 &&
                           scn_frame.inverseViewTransform[3].x<pos.x) {
                    // Blue sky reflection on the park side. Preserve the
                    // clear view out of the gallery when looking west.
                    float3 ray = normalize(pos-scn_frame.inverseViewTransform[3].xyz);
                    float light = smoothstep(-0.07,0.36,ray.y);
                    float shade = 1.0-smoothstep(0.15,0.95,(pos.y>14.9 ? 22.86 : 9.12)-pos.y);
                    float tint = fract(sin(floor((pos.z-229.0)/1.62)*37.19)*241.8);
                    _surface.diffuse.rgb = float3(0.008,0.055,0.105);
                    _surface.diffuse.a = 0.65+0.13*light;
                    _surface.emission.rgb = float3(0.007,0.142,0.275)*(0.45+0.56*light+0.11*tint)*(1.0-0.65*shade);
                }
                """]
            }
        case .glass:
            tiled(glassImage(), size: 3)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float z = abs(p.z+3.8);
            if (p.x>242.15 && p.x<540.35 && z<17.2 && abs(p.y-26.0+z*6.0/17.2)<0.033
                && scn_frame.inverseViewTransform[3].y<p.y) {
                float haze = 1.0-0.20*smoothstep(10.0,17.2,z);
                _surface.diffuse.a = 0.82;
                _surface.diffuse.rgb = float3(0.24,0.26,0.28);
                _surface.emission.rgb += float3(0.63,0.65,0.68)*haze;
            }
            """]
            m.roughness.contents = 0.08
            m.metalness.contents = 0.35
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.blendMode = .alpha
        case .darkGlass:
            panel(rgb(0.1, 0.16, 0.2), rgb(0.3, 0.33, 0.36), size: 3, lineWidth: 3, noise: 0.009, roughness: 0.08,
                  metalness: 0.9)
        case .cityGlass: panel(rgb(0.36, 0.46, 0.54), rgb(0.62, 0.65, 0.68), size: 4, lineWidth: 6, noise: 0.018,
                               roughness: 0.15, metalness: 0.7)
        case .cityConcrete: panel(rgb(0.74, 0.72, 0.68), rgb(0.3, 0.35, 0.4), size: 4, lineWidth: 10, noise: 0.0225)
        case .roof: panel(rgb(0.6, 0.62, 0.64), rgb(0.5, 0.52, 0.54), size: 6, lineWidth: 2, noise: 0.0225,
                          roughness: 0.6, metalness: 0.3)
        case .slab: panel(rgb(0.66, 0.66, 0.65), rgb(0.58, 0.58, 0.57), size: 3, lineWidth: 2, noise: 0.0135)
        case .steel: panel(rgb(0.6, 0.62, 0.64), rgb(0.5, 0.52, 0.54), size: 2, lineWidth: 2, noise: 0.0135,
                           roughness: 0.35, metalness: 0.9)
        case .plazaField, .plazaTile, .plazaInlay:
            // A single 150 mm grid runs across the deck. The centre lane
            // repeats a four-tile red square flanked by grey bars. A larger
            // version spans the crossing and the space under the glass.
            let lane = mat == .plazaTile, inlay = mat == .plazaInlay
            let n = inlay ? 40 : 32
            let size:CGFloat = inlay ? 5.9 : 4.8
            let paving = bitmap(width:n*24,height:n*24) { rect in
                rgb(0.31,0.30,0.28).setFill()
                rect.fill()
                for row in 0..<n {
                    for col in 0..<n {
                        let u = min(col,n-1-col), v = min(row,n-1-row)
                        let dx = n/2-1-u, dz = n/2-1-v
                        let mark = ((row+2)%8)<4
                        let border = (9...10).contains(dx) && (row+1)%8<2
                        let grey = lane ? ((mark && dx<6) || border) : row%8<2 && col%8<2
                        let fleck = CGFloat((row*47+col*11+col*row*3)%17)/420
                        let red = rgb(0.69+fleck,0.426+fleck,0.335+fleck)
                        let dark = rgb(0.325+fleck,0.346+fleck,0.351+fleck)
                        let warm = rgb(0.746+fleck,0.724+fleck,0.668+fleck)
                        let value:CGFloat = (grey ? 0.438 : 0.643)+fleck
                        var color = rgb(value,value-0.01,value-0.036)
                        if lane && mark && dx<2 { color = dx==0 && (dz%8==7 || dz%8==0) ? warm : red }
                        if inlay {
                            let ring = min(u,v)
                            color = ring==0 || ring==4 ? dark : ring<4 ? red : warm
                            if dx+dz<15 { color = dx+dz<8 ? red : dark }
                            if dx+dz<4 { color = warm }
                            if abs(dx-12)+abs(dz-12)<3 { color = red }
                        }
                        let x = CGFloat(col*24), y = CGFloat(row*24)
                        color.setFill()
                        CGRect(x:x,y:y,width:23,height:23).fill()
                        if lane && dx==0 && (dz%8==7 || dz%8==0) {
                            let a = x+(col<n/2 ? 23 : 0), b = y+(row%8==0 ? 0 : 23)
                            let diamond = NSBezierPath()
                            diamond.move(to:CGPoint(x:a,y:b))
                            diamond.line(to:CGPoint(x:2*x+23-a,y:b))
                            diamond.line(to:CGPoint(x:a,y:2*y+23-b))
                            diamond.close()
                            dark.setFill()
                            diamond.fill()
                        }
                    }
                }
            }
            tiled(paving,size:size)
            if lane || inlay {
                var uv = SCNMatrix4MakeScale(1/size,1/size,1)
                uv.m41 = 0.5-0.8/size
                uv.m42 = 0.5+70.2/size
                m.diffuse.contentsTransform = uv
            }
            m.roughness.contents = 0.84
        case .plazaChrome:
            m.diffuse.contents = rgb(0.56,0.59,0.63)
            m.metalness.contents = 0.91
            m.roughness.contents = 0.19
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 N = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 P = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 ray = reflect(normalize(P-scn_frame.inverseViewTransform[3].xyz),N);
            float sky = smoothstep(0.08,0.36,ray.y);
            float floorLight = 1.0-smoothstep(-0.49,-0.07,ray.y);
            _surface.emission.rgb += float3(0.024,0.029,0.032)+float3(0.35,0.46,0.56)*sky+float3(0.20,0.18,0.16)*floorLight;
            """]
        case .cedar:
            panel(rgb(0.68,0.41,0.21),rgb(0.48,0.27,0.12),size:1.8,lineWidth:1,noise:0.085)
        case .crossingBrick:
            panel(rgb(0.61,0.37,0.32),rgb(0.36,0.25,0.21),size:0.26,lineWidth:6,noise:0.12)
        case .gardenLawn:
            panel(rgb(0.31,0.47,0.17),rgb(0.29,0.45,0.16),size:3.9,noise:0.094)
        case .clippedHedge:
            panel(rgb(0.24,0.39,0.095),rgb(0.21,0.36,0.08),size:1.38,noise:0.17)
        case .palmBark:
            panel(rgb(0.40,0.31,0.235),rgb(0.26,0.19,0.15),size:0.22,lineWidth:13,noise:0.14)
            m.isDoubleSided = true
        case .palmShade,.palmSun:
            m.diffuse.contents = mat == .palmShade ? rgb(0.16,0.30,0.08) : rgb(0.54,0.64,0.18)
            m.roughness.contents = 0.92
            m.isDoubleSided = true
        case .plazaLeaf:
            m.diffuse.contents = rgb(0.39,0.53,0.17)
            m.roughness.contents = 0.94
            m.isDoubleSided = true
        case .plazaMitre:
            m.diffuse.contents = rgb(0.36,0.35,0.324)
            m.roughness.contents = 0.31
            m.metalness.contents = 0.66
            m.isDoubleSided = true
        case .plazaScreen:
            // MeshBuilder supplies distances in metres along and up the slope.
            // Fade to the mean coverage once the staggered holes become subpixel.
            m.diffuse.contents = rgb(0.61,0.64,0.68)
            m.shaderModifiers = [.surface: """
            #pragma body
            float2 grid = _surface.diffuseTexcoord / float2(0.105,0.102);
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float sky = smoothstep(-0.3,0.38,n.y);
            float height = smoothstep(0.0,1.24,_surface.diffuseTexcoord.y);
            float band = min(_surface.diffuseTexcoord.y,1.242-_surface.diffuseTexcoord.y);
            _surface.emission.rgb += mix(float3(0.025,0.024,0.019),float3(0.28,0.34,0.44),sky)*(0.48+0.52*height);
            float detail = 1.0-smoothstep(0.19,0.78,max(fwidth(grid.x),fwidth(grid.y)));
            detail *= smoothstep(0.045,0.062,band);
            grid.x += 0.5*fmod(floor(grid.y),2.0);
            float r = length(fract(grid)-0.5);
            if (r < 0.267*detail) { discard_fragment(); }
            float bevel = smoothstep(0.258,0.287,r)-smoothstep(0.287,0.315,r);
            _surface.diffuse.rgb *= mix(0.83,1.0+0.42*bevel,detail);
            """]
            m.isDoubleSided = true
            m.roughness.contents = 0.42
            m.metalness.contents = 0.39
        case .soffitSheet:
            // Square bays split into alternating triangles. Register the
            // centre seam to the tower origin rather than the global grid.
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.69,0.65,0.61).setFill()
                rect.fill()
                let path = NSBezierPath()
                for k in 0...2 {
                    let x = CGFloat(k*256)
                    path.move(to:CGPoint(x:x,y:0)); path.line(to:CGPoint(x:x,y:512))
                    path.move(to:CGPoint(x:0,y:x)); path.line(to:CGPoint(x:512,y:x))
                }
                for y in [0,512] {
                    path.move(to:CGPoint(x:0,y:y)); path.line(to:CGPoint(x:512,y:512-y))
                }
                path.lineWidth = 4.4
                rgb(0.2,0.18,0.17).setStroke()
                path.stroke()
            },size:5.7)
            var uv = SCNMatrix4MakeScale(1/5.7,1/5.7,1)
            uv.m41 = -0.8/5.7
            m.diffuse.contentsTransform = uv
            m.roughness.contents = 0.47
            m.metalness.contents = 0.48
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 xy = pos.xz-float2(0.8,0.0);
            float2 p = abs(xy);
            float2 grid = xy/2.85;
            float2 tile = floor(grid);
            // Main diagonals reverse across each joint. Give the two
            // triangular sheets independent tints and rolling directions.
            float2 cell = fract(grid);
            float parity = fract((tile.x+tile.y)*0.5)*2.0;
            float flank = step(mix(cell.x,1.0-cell.x,parity),cell.y);
            float tint = fract(sin(dot(tile,float2(12.99,78.23))+flank*51.7)*4375.8);
            // Four stamped repeats per bay. Keep the folds sharp overhead
            // and filter them out at grazing angles on the long approach.
            float2 stamp = grid*4.0;
            float2 uv = fract(stamp)-0.5;
            float2 slope = abs(uv.x)>abs(uv.y) ? float2(sign(uv.x),0.0) : float2(0.0,sign(uv.y));
            float2 footprint = fwidth(stamp);
            float detail = 1.0-smoothstep(0.09,0.48,max(footprint.x,footprint.y));
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 view = normalize(eye-pos);
            float2 light = normalize(float2(-0.72,0.52)+0.46*view.xz);
            float relief = dot(slope,light)*detail;
            float edge = min(11.45-min(p.x,p.y),abs(p.x-p.y));
            float shade = (0.38+0.62*smoothstep(0.0,2.4,edge))*(0.84+0.32*tint);
            // Soft reflection of paving beyond the roof shadow. On the
            // station approach the far arm catches more sky than the near one.
            float2 ground = xy-view.xz*(pos.y-5.6)/max(0.15,-view.y);
            float openDeck = smoothstep(30.0,73.0,length(ground));
            float across = dot(xy,-view.xz)/34.5;
            float daylight = smoothstep(-0.65,0.8,across);
            float3 panel = _surface.diffuse.rgb*shade*(1.0+0.15*relief);
            // Pale paving directly below, shaded by the piers near the
            // outside corners. Reduce this lobe at grazing incidence.
            float paving = smoothstep(0.32,0.91,-view.y)*(0.46-0.14*view.x);
            // Along the station axis the near arm reflects the shadow
            // beneath the tower. Preserve the open deck at the far end
            // and the paving directly below when looking straight up.
            float grazing = 1.0-smoothstep(0.41,0.78,-view.y);
            panel *= mix(1.0,0.31+0.49*daylight,grazing);
            _surface.diffuse.rgb = panel*(0.64+0.52*daylight);
            _surface.emission.rgb += panel*(0.045+paving+openDeck*0.35*daylight);
            _surface.roughness = 0.44+0.09*tint-0.04*relief;
            """]
        case .towerSkin:
            // Each large triangular sheet carries eight rows of pressed
            // facets. Bake the three faces into the mipmapped surface.
            tiled(bitmap(width:512,height:1088) { rect in
                rgb(0.68,0.66,0.63).setFill()
                rect.fill()
                let facets = [NSBezierPath(),NSBezierPath(),NSBezierPath()]
                for row in 0..<68 {
                    let y = CGFloat(row*16)
                    for column in -1...16 {
                        let x = CGFloat(column*32+(row.isMultiple(of:2) ? 0 : 16))
                        for sign:CGFloat in [-1,1] {
                            let vertices = [CGPoint(x:x,y:y),CGPoint(x:x+sign*32,y:y),
                                            CGPoint(x:x+sign*16,y:y+16)]
                            let down = sign < 0
                            let points = down ? [CGPoint(x:x,y:y),CGPoint(x:x-16,y:y+16),CGPoint(x:x+16,y:y+16)] : vertices
                            let center = CGPoint(x:down ? x : x+16,y:y+(down ? 10.667 : 5.333))
                            for k in 0..<3 {
                                let path = facets[down ? [2,0,1][k] : k]
                                path.move(to:points[k])
                                path.line(to:points[(k+1)%3])
                                path.line(to:center)
                                path.close()
                            }
                        }
                    }
                }
                for (path,value) in zip(facets,[CGFloat(0.761),0.696,0.808]) {
                    rgb(value,value-0.02,value-0.045).setFill()
                    path.fill()
                }
                func lattice(first:Int, rows:Int, step:Int, line:CGFloat, ink:NSColor) {
                    let path = NSBezierPath()
                    for row in 0..<rows {
                        let y = first+row*step
                        path.move(to:CGPoint(x:0,y:y))
                        path.line(to:CGPoint(x:512,y:y))
                        for x in stride(from:row.isMultiple(of:2) ? 0 : -step,through:512,by:2*step) {
                            path.move(to:CGPoint(x:x-step,y:y+step))
                            path.line(to:CGPoint(x:x,y:y))
                            path.line(to:CGPoint(x:x+step,y:y+step))
                        }
                    }
                    path.lineWidth = line
                    ink.setStroke()
                    path.stroke()
                }
                lattice(first:0,rows:68,step:16,line:0.72,ink:rgb(0.65,0.63,0.60))
                lattice(first:0,rows:8,step:128,line:4.1,ink:rgb(0.265,0.24,0.212))
                lattice(first:1024,rows:1,step:64,line:3.7,ink:rgb(0.265,0.24,0.212))
            },size:9.4)
            var uv = SCNMatrix4MakeScale(1/9.4,1/25.3,1)
            uv.m42 = 52.6/25.3
            m.diffuse.contentsTransform = uv
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 local = pos.xz-float2(0.8,0.0);
            float2 p = abs(local);
            float radius = max(p.x,p.y);
            float along = min(p.x,p.y);
            float extent = 31.2+0.6245*(pos.y-27.3);
            float inset = max(0.0,extent-radius);
            float edge = min(extent-along,along-(47.0-extent));
            float v = (pos.y-27.3)*8.5/25.3;
            float u = along/4.7;
            float a = floor(u+0.5*v);
            float b = floor(u-0.5*v);
            float sheet = fract(sin(a*14.21+b*27.17+floor(v)*9.85)*139.33);
            // The folded strips have a narrow outside hem and a plain band.
            // The fascia joints continue the horizontal courses across the fold.
            float border = (1.0-smoothstep(1.75,1.82,edge))*(1.0-smoothstep(0.05,0.15,inset));
            float joint = 0.34+0.66*smoothstep(0.015,0.081,abs(edge-1.79));
            float hem = smoothstep(0.0,0.098,abs(edge-0.42));
            float gap = abs(fract(v+0.5)-0.5);
            float lap = 0.32+0.68*smoothstep(0.004,0.017,gap);
            float2 score = abs(fract(float2(u+0.5*v,u-0.5*v)*4.0+0.5)-0.5);
            float incised = 0.88+0.12*smoothstep(0.0,0.038,min(score.x,score.y));
            float3 rim = float3(0.51,0.48,0.427)*joint*lap*incised*(0.4+0.6*hem);
            // Reflected daylight falls off from the projecting corners to
            // the recess. The inward-facing cheeks sit beneath both eaves.
            float high = smoothstep(0.4,8.1,v);
            float outer = smoothstep(10.0,47.0,along);
            float exposure = 0.14+0.84*high+0.34*outer;
            float bounce = exposure*exp(-0.7*inset);
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 view = normalize(eye-pos);
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 ray = reflect(-view,n);
            float horizon = smoothstep(-0.99,-0.48,ray.y);
            float glint = outer*(0.16+0.27*horizon);
            // Recess panels run across the depth of the fold. Their
            // inward normals distinguish them from the sunny cladding
            // even where both surfaces meet along a shared edge.
            float radial = p.x>p.y ? abs(n.x) : abs(n.z);
            float reveal = (1.0-smoothstep(0.58,0.80,radial))*smoothstep(33.0,35.0,pos.y);
            float seam = smoothstep(0.012,0.044,abs(fract((radius-40.42)/1.44+0.5)-0.5));
            // The sloping sheets mostly reflect the ground. Approximate the
            // broad sunlit side of the plaza in world space, so the warm
            // highlight travels across all four elevations with the eye.
            float3 plane = normalize(float3(n.x,0.0,n.z));
            float3 lateral = ray-plane*dot(plane,ray);
            float facing = dot(lateral.xz,float2(0.8,0.6));
            float lobe = smoothstep(-0.39,0.55,facing+(sheet-0.5)*0.043);
            float spread = 1.0-smoothstep(0.68,0.97,abs(dot(view,plane)));
            float sunlight = mix(0.53,lobe,spread);
            // Diffuse plaza light reaches both halves of the station face.
            // Keep the moving reflection strongest at oblique sightlines.
            float oblique = smoothstep(0.36,0.84,length(lateral.xz));
            float contrast = 0.24+0.37*oblique;
            float3 reflected = float3(1.118,1.077,1.003)
                             + (sunlight-0.53)*contrast*float3(1.0,0.96,0.87);
            float3 metal = mix(_surface.diffuse.rgb*(0.923+0.154*sheet),rim,border);
            metal = mix(metal,float3(0.126,0.121,0.116)*(0.42+0.58*seam),reveal);
            bounce *= 1.0-0.88*reveal;
            float shade = mix(0.055+0.945*exp(-0.65*inset),0.21,reveal);
            reflected = mix(reflected,float3(0.81),reveal);
            _surface.diffuse.rgb = metal*shade*(0.52+0.24*high)*reflected;
            _surface.emission.rgb += metal*reflected*bounce*(0.57+glint);
            // Inclined returns below the meeting floors reflect the bright
            // plaza through the gaps between piers. Keep the upper recess dark.
            float below = 1.0-smoothstep(33.2,34.25,pos.y);
            float inward = 1.0-smoothstep(0.52,0.78,radial);
            float floorLight = smoothstep(0.32,0.88,-view.y);
            _surface.emission.rgb += metal*below*inward*(0.05+0.74*floorLight);
            _surface.roughness = 0.48+0.105*sheet;
            _surface.metalness *= shade;
            """]
            m.roughness.contents = 0.42
            m.metalness.contents = 0.6
            m.isDoubleSided = true
        case .titanium:
            // Alternating courses of triangular panels. Each panel is pressed
            // with a finer repeat of the same pattern.
            tiled(bitmap(width: 512, height: 512) { rect in
                rgb(0.69, 0.66, 0.61).setFill()
                rect.fill()
                for n in [8, 1] {
                    let pitch = CGFloat(512) / CGFloat(n)
                    let path = NSBezierPath()
                    for row in 0..<(2 * n) {
                        let y = CGFloat(row) * pitch / 2
                        path.move(to: CGPoint(x: 0, y: y))
                        path.line(to: CGPoint(x: 512, y: y))
                        for col in -1...n {
                            let x = (CGFloat(col) + (row.isMultiple(of: 2) ? 0 : 0.5)) * pitch
                            for dx in [-pitch / 2, pitch / 2] {
                                path.move(to: CGPoint(x: x, y: y))
                                path.line(to: CGPoint(x: x + dx, y: y + pitch / 2))
                            }
                        }
                    }
                    path.lineWidth = n == 1 ? 5 : 1.8
                    (n == 1 ? rgb(0.32, 0.30, 0.28) : rgb(0.58, 0.56, 0.52)).setStroke()
                    path.stroke()
                }
            }, size: 5.25)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(1 / 5.25, 1 / 7.5, 1)
            m.roughness.contents = 0.42
            m.metalness.contents = 0.6
            m.isDoubleSided = true
        case .rail:
            m.diffuse.contents = rgb(0.75, 0.76, 0.78)
            m.roughness.contents = 0.25
            m.metalness.contents = 1
        case .stair: panel(rgb(0.6, 0.59, 0.56), rgb(0.5, 0.49, 0.46), size: 1.2, lineWidth: 2, noise: 0.02)
        case .red: m.diffuse.contents = rgb(0.78, 0.1, 0.08)
        case .pink:
            m.diffuse.contents = rgb(0.9, 0.62, 0.6)
            m.roughness.contents = 0.5
        case .dark:
            m.diffuse.contents = rgb(0.12, 0.13, 0.15)
            m.roughness.contents = 0.4
        case .step:
            m.diffuse.contents = rgb(0.1, 0.1, 0.11)
            m.roughness.contents = 0.7
            m.metalness.contents = 0.1
        case .truss:
            m.diffuse.contents = rgb(0.7, 0.71, 0.72)
            m.roughness.contents = 0.5
            m.metalness.contents = 0.3
        case .shutter:
            tiled(tileImage(base: rgb(0.5, 0.52, 0.54), line: rgb(0.3, 0.31, 0.33), lineWidth: 60, noise: 0,
                            vertical: false), size: 0.3)
            m.roughness.contents = 0.4
            m.metalness.contents = 0.8
        case .solar:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.046, 0.159, 0.254).setFill()
                rect.fill()
                for i in 0..<12 {
                    let x = CGFloat(i) * 256 / 12
                    rgb(0.28, 0.37, 0.46).setFill()
                    CGRect(x: x, y: 0, width: 0.9, height: 256).fill()
                    CGRect(x: 0, y: x, width: 256, height: 0.9).fill()
                }
                rgb(0.58, 0.64, 0.67).setFill()
                for x: CGFloat in [0, 128] { CGRect(x: x, y: 0, width: 2, height: 256).fill() }
                CGRect(x: 0, y: 0, width: 256, height: 2).fill()
            }, size: 2)
            m.roughness.contents = 0.25
            m.metalness.contents = 0.37
        case .southLining:
            m.diffuse.contents = rgb(0.86,0.812,0.708)
            m.roughness.contents = 0.95
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 room = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float h = room.y-(room.y>20.0 ? \(World.southFifth) : 15.0);
            float cx = abs(room.x+49.5);
            float dx = cx>15.78 ? abs(cx-20.36)-1.65 : abs(abs(cx-9.85)-1.725)-0.825;
            if (room.y<10.0 && room.x< -80.0) {
                h = room.y-5.666;
                dx = abs(room.x+85.74)-2.66*round(abs(room.x+85.74)/2.66);
            }
            if (room.y<10.0 && room.x>=-80.0 && ((room.z>=248.8 && room.z<=255.0) || (room.z>=393.8 && room.z<397.1))) {
                h = room.y-5.666;
                float center = room.x < -27.82 ? -35.64 : -20.0;
                float width = 15.4;
                if (room.z>=393.8) {
                    center = room.x < -49.5 ? (room.x < -61.5 ? -65.6 : -57.4) : (room.x < -37.5 ? -41.6 : -33.4);
                    width = 8.0;
                }
                dx = abs(abs(room.x-center)-width*0.239)-width*0.126;
            }
            if (room.y>20.0) {
                float ax = abs(room.x);
                float axis = ax>73.55 ? 76.65 : (ax>67.2 ? 70.41 : (ax>60.4 ? 63.845 : 57.035));
                dx = abs(ax-axis)-1.58;
            }
            float pool = exp(-dx*dx*0.82-abs(h-2.28)*0.85);
            _surface.diffuse.rgb *= 0.63+0.25*smoothstep(0.1,1.3,h)+0.42*pool;
            _surface.emission.rgb += float3(0.11,0.09,0.06)*(pool+smoothstep(2.7,2.79,h));
            """]
        case .yardAsphalt:
            m.diffuse.contents = rgb(0.206,0.21,0.225)
            m.roughness.contents = 0.91
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 lane = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 chip = floor(lane.xz*123.0);
            float3 seq = fract(float3(chip.xyx)*float3(0.1031,0.1030,0.0973));
            seq += dot(seq,seq.yzx+33.33);
            float grain = fract((seq.x+seq.y)*seq.z)-0.5;
            float track = (abs(lane.x+5.1)-1.03)*2.75;
            float wear = exp(-track*track);
            float shade = 0.77+0.23*smoothstep(-7.7,1.9,lane.x);
            float exitLight = exp(-0.22*abs(lane.z-351.0))+exp(-0.24*abs(lane.z-336.0));
            _surface.diffuse.rgb *= shade*(1.0+0.32*grain-0.11*wear);
            _surface.emission.rgb += float3(0.064,0.068,0.075)*exitLight*smoothstep(-6.0,2.2,lane.x);
            """]
        case .yardPanel, .yardRibs:
            // Roll-formed vertical ribs above horizontal enamel returns.
            // Fade subpixel grooves in distant and grazing views.
            m.diffuse.contents = rgb(0.78,0.795,0.81)
            m.roughness.contents = 0.52
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 yard = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float h = yard.y >= 15.0 ? yard.y-15.0 : yard.y;
            float pitch = \(mat == .yardPanel ? "h/0.24" : "yard.z/0.112");
            float groove = abs(fract(pitch)-0.5);
            float aa = max(fwidth(pitch),0.005);
            float line = (1.0-smoothstep(0.034,0.034+aa,groove))*(1.0-smoothstep(0.17,0.62,aa));
            float occlusion = 0.76+0.24*smoothstep(0.0,0.68,h);
            if (h<4.72) occlusion *= 1.0-0.34*smoothstep(3.1,4.72,h);
            if (yard.y<15.0) occlusion *= 0.83;
            _surface.diffuse.rgb *= occlusion*(1.0-0.31*line);
            """]
        case .southFascia:
            panel(rgb(0.52,0.525,0.55),rgb(0.41,0.42,0.45),size:2.875,lineWidth:1,noise:0.014)
        case .southCover:
            tiled(bitmap(width:256,height:256) { rect in
                rgb(0.37,0.37,0.38).setFill()
                rect.fill()
                rgb(0.64,0.64,0.65).setFill()
                CGRect(x:2,y:2,width:252,height:252).fill()
                for i in 0..<16 {
                    for j in 0..<16 {
                        let x = CGFloat(16*i+8), y = CGFloat(16*j+8)
                        let d:CGFloat = (i+j)%2 == 0 ? 4 : -4
                        let rib = NSBezierPath()
                        rib.move(to:CGPoint(x:x-4,y:y-d))
                        rib.line(to:CGPoint(x:x+4,y:y+d))
                        rib.lineWidth = 2.4
                        rgb(0.49,0.5,0.51).setStroke()
                        rib.stroke()
                    }
                }
            },size:0.5)
            m.metalness.contents = 0.52
            m.roughness.contents = 0.48
        case .southDuct:
            m.diffuse.contents = rgb(0.64,0.63,0.60)
            m.roughness.contents = 0.69
            m.metalness.contents = 0.18
        case .southBeam:
            panel(rgb(0.43, 0.30, 0.21), rgb(0.3, 0.2, 0.12), size: 4, lineWidth: 1, noise: 0.08)
        case .wood:
            m.diffuse.contents = rgb(0.42, 0.29, 0.18)
            m.roughness.contents = 0.5
        case .carpet: panel(rgb(0.26, 0.29, 0.36), rgb(0.24, 0.27, 0.34), size: 2, lineWidth: 1, noise: 0.05,
                            roughness: 1)
        case .ceiling:
            panel(rgb(0.86, 0.86, 0.85), rgb(0.72, 0.72, 0.71), size: 3, lineWidth: 2, noise: 0.0135, roughness: 0.8)
            m.emission.contents = rgb(0.62, 0.62, 0.6)
            m.isDoubleSided = true
        case .partition:
            tiled(tileImage(base: rgb(0.66, 0.65, 0.62), line: rgb(0.4, 0.4, 0.39), lineWidth: 6, noise: 0.01), size: 1.5)
            m.roughness.contents = 0.6
        case .westPassageGlass:
            m.diffuse.contents = rgb(0.39,0.39,0.40)
            m.roughness.contents = 0.22
            m.metalness.contents = 0.48
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 ray = pos-eye;
            float2 cell = floor(float2((pos.z-148.0)/2.56,(pos.y-5.21)/1.65));
            float tone = fract(sin(dot(cell,float2(12.69,34.12)))*187.55);
            float t = max(0.0,12.26-pos.y)/max(0.12,ray.y);
            float2 hit = float2(8.3+abs(pos.x-8.3)+t*abs(ray.x),pos.z+t*ray.z);
            float2 delta = (fract((hit-float2(16.55,66.05))/5.5+0.5)-0.5)*5.5;
            float2 edge = min(hit-float2(13.8,63.3),float2(96.3,195.3)-hit);
            float margin = min(min(edge.x,edge.y),max(hit.x-52.3,hit.y-145.8));
            float glint = exp(-dot(delta,delta)*6.4)*smoothstep(0.0,2.0,margin)*smoothstep(0.1,0.6,ray.y);
            float band = 0.5+0.5*cos(0.44*pos.z+0.12*pos.y);
            _surface.diffuse.rgb *= 0.67+0.33*tone;
            _surface.emission.rgb += float3(0.93,0.94,0.96)*(0.024+0.042*band+0.45*glint);
            """]
        case .westLookoutPane:
            m.diffuse.contents = rgb(0.63,0.68,0.65)
            m.roughness.contents = 0.43
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pane = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 uv = fract(float2((abs(pane.x-8.3)+pane.z)/2.45,(pane.y-3.67)/2.08));
            float rim = smoothstep(0.0,0.12,min(uv.y,1.0-uv.y));
            _surface.diffuse.rgb *= 0.79+0.10*rim+0.16*uv.y+0.04*sin(uv.x*6.283);
            """]
        case .westSoffit:
            panel(rgb(0.75,0.73,0.70),rgb(0.41,0.39,0.37),size:2.75,lineWidth:1.45,noise:0.009)
            m.isDoubleSided = true
        case .westNozzle:
            m.diffuse.contents = rgb(0.44,0.43,0.40)
            m.roughness.contents = 0.51
            m.metalness.contents = 0.24
        case .westDuct:
            m.diffuse.contents = rgb(0.32,0.31,0.3)
            m.isDoubleSided = true
        case .westDeck:
            // Scattered chips in the warm resin and narrow paired cart marks.
            tiled(bitmap(width:1536,height:1536) { rect in
                tileImage(base:rgb(0.81,0.75,0.63),line:rgb(0.79,0.73,0.61),
                          lineWidth:0.7,noise:0.035).draw(in:rect)
                var seed:UInt64 = 731
                func random() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat((seed >> 33) % 10000) / 10000
                }
                for _ in 0..<470 {
                    let x = random()*1536, y = random()*1536
                    let scale = 0.3+pow(random(),4)*1.7
                    rgb(0.24,0.22,0.19,0.13+random()*0.46).setFill()
                    for _ in 0..<5 {
                        let mark = CGRect(x:x+random()*7*scale,y:y+random()*3*scale,
                                          width:(1+random()*5)*scale,height:(1+random()*3)*scale)
                        NSBezierPath(ovalIn:mark).fill()
                    }
                }
                for _ in 0..<32 {
                    let x = random()*1250, y = random()*1350
                    let run = 28+random()*156
                    for offset:CGFloat in [0,52] {
                        let path = NSBezierPath()
                        path.move(to:CGPoint(x:x,y:y+offset))
                        path.curve(to:CGPoint(x:x+run,y:y+offset+55),
                                   controlPoint1:CGPoint(x:x+run*0.3,y:y+offset),
                                   controlPoint2:CGPoint(x:x+run*0.7,y:y+offset+20))
                        rgb(0.19,0.17,0.16,0.018+random()*0.042).setStroke()
                        path.lineWidth = 2+random()*3
                        path.stroke()
                    }
                }
            },size:14)
            m.roughness.contents = 0.32
        case .westCover:
            panel(rgb(0.56, 0.55, 0.54), rgb(0.3, 0.31, 0.32), size: 0.76, lineWidth: 2.8,
                  noise: 0.11, roughness: 0.55, metalness: 0.52)
        case .roofResin:
            // Hard urethane finish with regularly spaced flush anchor covers.
            tiled(bitmap(width:512,height:512) { rect in
                tileImage(base:rgb(0.755,0.755,0.77),line:rgb(0.725,0.725,0.74),
                          lineWidth:0.5,noise:0.034).draw(in:rect)
                rgb(0.55,0.57,0.6).setFill()
                CGRect(x:236,y:236,width:40,height:40).fill()
                rgb(0.67,0.69,0.72).setFill()
                CGRect(x:238,y:238,width:36,height:36).fill()
            },size:4)
            m.roughness.contents = 0.84
        case .roofTimber:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.19,0.17,0.14).setFill()
                rect.fill()
                for i in 0..<20 {
                    let t = CGFloat(i*7%11)*0.007
                    rgb(0.42+t,0.385+t,0.34+t).setFill()
                    CGRect(x:CGFloat(i)*25.6,y:0,width:24,height:510).fill()
                }
            },size:3.2)
            m.roughness.contents = 0.82
        case .westCapMetal:
            tiled(bitmap(width:512,height:512) { rect in
                for i in 0..<8 {
                    let x = CGFloat(i*64), t = CGFloat(i*3%7)*0.004
                    rgb(0.68+t,0.603+t,0.56+t).setFill()
                    CGRect(x:x,y:0,width:64,height:rect.height).fill()
                    rgb(0.46,0.415,0.38).setFill()
                    CGRect(x:x,y:0,width:3,height:rect.height).fill()
                    rgb(0.83,0.77,0.71).setFill()
                    CGRect(x:x+3,y:0,width:2,height:rect.height).fill()
                }
            },size:4.4)
            m.roughness.contents = 0.67
            m.metalness.contents = 0.22
        case .westRoofSheet:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.43,0.42,0.4).setFill()
                rect.fill()
                for x in stride(from:0,to:512,by:16) {
                    rgb(0.28,0.275,0.27).setFill()
                    CGRect(x:x,y:0,width:4,height:512).fill()
                    rgb(0.53,0.51,0.49).setFill()
                    CGRect(x:x+4,y:0,width:2,height:512).fill()
                }
                rgb(0.23,0.22,0.22).setFill()
                CGRect(x:0,y:0,width:512,height:6).fill()
            },size:5.5)
            m.isDoubleSided = true
            m.roughness.contents = 0.85
        case .atriumScreen:
            // Trace the reflection in the front glass to the far clerestory
            // or to the underside of the glazed roof, whichever comes first.
            m.diffuse.contents = rgb(0.022,0.024,0.033)
            m.roughness.contents = 0.34
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 point = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 ray = reflect(normalize(point-eye),float3(0.0,0.0,-1.0));
            float wallT = (point.z-85.3)/max(-ray.z,0.001);
            float roofT = (25.6-point.y)/max(ray.y,0.001);
            float3 hit = point+min(wallT,roofT)*ray;
            float2 grid = float2(hit.x-8.0,roofT<wallT ? hit.z-107.3 : hit.y-15.0);
            float pitch = roofT<wallT ? 2.75 : 2.2;
            float2 bars = abs(fract(grid/pitch+0.5)-0.5);
            float pane = smoothstep(0.025,0.085,min(bars.x,bars.y));
            float diag = abs(fract((grid.x+grid.y)/5.5+0.5)-0.5);
            float frame = smoothstep(0.02,0.046,diag);
            float light = smoothstep(8.2,10.1,hit.y)*(1.0-smoothstep(21.0,23.0,abs(grid.x)));
            float transmission = 0.24+0.76*smoothstep(14.5,15.5,hit.y);
            float mask = (0.16+0.84*pane*frame)*light*transmission;
            _surface.emission.rgb += float3(0.132,0.15,0.19)*mask;
            """]
        case .westCheek:
            m.diffuse.contents = rgb(0.86,0.83,0.79)
            m.roughness.contents = 0.72
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 wc = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            // Lay out the joints from the high corner of each mirrored wall.
            float2 delta = float2(abs(wc.x-8.0)-10.25,wc.y-(0.92+5.85*2.8/4.25));
            float2 rake = normalize(float2(4.25,2.8));
            float2 grid = float2(dot(delta,rake),dot(delta,float2(-rake.y,rake.x)))/1.06;
            float2 seam = abs(fract(grid+0.5)-0.5);
            float joint = 1.0-smoothstep(0.002,0.010,min(seam.x,seam.y));
            float foot = smoothstep(0.0,0.35,wc.y);
            float finish = (0.76+0.24*foot)*(1.0-0.14*joint);
            _surface.diffuse.rgb *= finish;
            _surface.emission.rgb += float3(0.34,0.269,0.212)*finish;
            """]
        case .westLining:
            panel(rgb(0.33, 0.32, 0.31), rgb(0.21, 0.21, 0.21), size: 2.75, lineWidth: 3,
                  noise: 0.03, roughness: 0.65)
            m.isDoubleSided = true
        case .pit:
            m.diffuse.contents = rgb(0.3, 0.31, 0.32)
            m.roughness.contents = 0.5
            m.metalness.contents = 0.6
        case .hallWall: panel(rgb(0.5, 0.51, 0.52), rgb(0.38, 0.39, 0.4), size: 1.5, lineWidth: 2, noise: 0.03,
                              roughness: 0.8)
        case .hallBase: panel(rgb(0.8, 0.8, 0.78), rgb(0.62, 0.62, 0.6), size: 3, lineWidth: 2, noise: 0.012,
                              roughness: 0.7)
        case .checker:
            // The column-to-column span in the 1F panoramas covers
            // fifteen tiles. The path through the marker is four wide.
            let axes = EastGalleriaGrid.axes.map { String($0) }.joined(separator:",")
            tiled(tileImage(base:rgb(0.93,0.92,0.89),line:.clear,lineWidth:0,noise:0.195),size:0.66)
            m.roughness.contents = 0.235
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            const float axes[] = {\(axes)};
            const float bay = \(EastGalleriaGrid.bay);
            float tile = bay/15.0;
            // Fit 75 tiles between successive sign axes, accounting for
            // the slightly shorter interval approaching the East 6 lobby.
            const int lastAxis = \(EastGalleriaGrid.axes.count-1);
            float u = (p.x-axes[0])/tile;
            for (int j=0; j<lastAxis; ++j) {
                if (p.x>=axes[j] && p.x<axes[j+1]) u = 75.0*float(j)+75.0*(p.x-axes[j])/(axes[j+1]-axes[j]);
            }
            if (p.x>=axes[lastAxis]) u = 75.0*float(lastAxis)+(p.x-axes[lastAxis])/tile;
            float x = abs(u-clamp(round(u/75.0),0.0,float(lastAxis))*75.0);
            float z = abs(p.z+3.75)/tile;
            float aa = clamp(fwidth(u)+fwidth(z),0.004,0.27);
            float3 cream = float3(0.96,0.95,0.92);
            float3 green = float3(0.028,0.085,0.073);
            float3 stone = mix(cream,float3(0.85,0.616,0.43),smoothstep(2.0-aa,2.0+aa,x));
            float stripe = abs(fract(u/5.0)-0.5)*5.0;
            stone = mix(stone,green,1.0-smoothstep(0.5-aa,0.5+aa,stripe));
            stone = mix(stone,cream,1.0-smoothstep(0.5-aa,0.5+aa,z));
            stone = mix(stone,green,1.0-smoothstep(4.5-aa,4.5+aa,x+z));
            float square = max(x,z);
            stone = mix(stone,cream,1.0-smoothstep(2.0-aa,2.0+aa,square));
            stone = mix(stone,float3(0.038,0.035,0.031),1.0-smoothstep(0.5-aa,0.5+aa,square));
            float2 grout = abs(fract(float2(u,z)+0.5)-0.5);
            float seam = min(grout.x,grout.y);
            stone *= 1.0-0.36*(1.0-smoothstep(0.001,0.006+aa,seam))*min(1.0,0.015/aa);
            // Contact around the central supports and the two balcony rows.
            float px = abs(fract((p.x-391.0+140.2*\(EastGalleriaGrid.scale))/bay+0.5)-0.5)*bay;
            float pz = min(abs(p.z+3.75),min(abs(p.z-8.2),abs(p.z+15.3)));
            float r = max(0.0,length(float2(px,pz))-0.42);
            _surface.diffuse.rgb *= stone*(1.0-0.60*exp(-3.5*r*r));
            """]
        case .atriumFloor:
            // One 96 m swatch. The granite diamonds share the skylight axis
            // and the outer paving continues as narrow bands to the galleries.
            m.name = "Atrium granite"
            tiled(bitmap(width: 2304, height: 2304) { _ in
                let paper = rgb(0.91, 0.875, 0.79), stone = rgb(0.415, 0.465, 0.405)
                let basalt = rgb(0.165, 0.152, 0.145)
                let transform = NSAffineTransform()
                transform.translateX(by: 1152, yBy: 1152)
                transform.scale(by: 24 * Self.atriumSlab)
                transform.concat()
                func square(_ half: CGFloat, _ color: NSColor) {
                    color.setFill()
                    CGRect(x: -half, y: -half, width: 2 * half, height: 2 * half).fill()
                }
                func diamond(_ radius: CGFloat, _ color: NSColor) {
                    let p = NSBezierPath()
                    p.move(to: CGPoint(x: 0, y: radius))
                    p.line(to: CGPoint(x: radius, y: 0))
                    p.line(to: CGPoint(x: 0, y: -radius))
                    p.line(to: CGPoint(x: -radius, y: 0))
                    p.close()
                    color.setFill()
                    p.fill()
                }
                // In the rectified venue photograph, the centre square
                // spans ten slab widths. Each green field is four across.
                let sand = rgb(0.79,0.67,0.535)
                square(48/Self.atriumSlab,sand)
                for _ in 0..<4 {
                    for j in -6...6 {
                        basalt.setFill()
                        CGRect(x:CGFloat(j*5)-0.5,y:37,width:1,height:42).fill()
                    }
                    let turn = NSAffineTransform()
                    turn.rotate(byDegrees:90)
                    turn.concat()
                }
                func cells(_ color:NSColor) {
                    for i in -7..<7 {
                        for j in -7..<7 {
                            let cell = CGRect(x:CGFloat(i*5),y:CGFloat(j*5),width:5,height:5)
                            color.setFill()
                            cell.insetBy(dx:0.5,dy:0.5).fill()
                            if i == j || i+j == -1 {
                                basalt.setFill()
                                cell.insetBy(dx:1.5,dy:1.5).fill()
                            }
                        }
                    }
                }
                cells(paper)
                NSGraphicsContext.saveGraphicsState()
                let clip = NSBezierPath()
                clip.move(to:CGPoint(x:0,y:35))
                clip.line(to:CGPoint(x:35,y:0))
                clip.line(to:CGPoint(x:0,y:-35))
                clip.line(to:CGPoint(x:-35,y:0))
                clip.close()
                clip.addClip()
                square(36,paper)
                cells(stone)
                NSGraphicsContext.restoreGraphicsState()
                square(10.5,paper)
                // Paint all four fields before stroking the interlocking
                // borders so that each crossing retains both diagonals.
                for _ in 0..<4 {
                    for outline in [false,true] {
                        for offset:CGFloat in [20,29,38,47] {
                            NSGraphicsContext.saveGraphicsState()
                            let shift = NSAffineTransform()
                            shift.translateX(by:0,yBy:offset)
                            shift.concat()
                            if outline {
                                let ring = NSBezierPath()
                                ring.move(to:CGPoint(x:0,y:9))
                                ring.line(to:CGPoint(x:9,y:0))
                                ring.line(to:CGPoint(x:0,y:-9))
                                ring.line(to:CGPoint(x:-9,y:0))
                                ring.close()
                                ring.lineWidth = sqrt(2.0)
                                basalt.setStroke()
                                ring.stroke()
                            } else {
                                diamond(9,paper)
                            }
                            NSGraphicsContext.restoreGraphicsState()
                        }
                    }
                    let turn = NSAffineTransform()
                    turn.rotate(byDegrees:90)
                    turn.concat()
                }
                diamond(10,stone)
                square(5,paper)
                square(1,basalt)
            }, size: 96)
            var uv = m.diffuse.contentsTransform
            uv.m41 = 0.5 - 8 / 96.0
            uv.m42 = 0.5 - 107.3 / 96.0
            m.diffuse.contentsTransform = uv
            m.roughness.contents = 0.38
        case .darkCeiling:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.1, 0.1, 0.11).setFill()
                rect.fill()
                rgb(0.42, 0.43, 0.44).setStroke()
                let path = NSBezierPath()
                for v in [CGFloat(0), 128, 256] {
                    path.move(to: CGPoint(x: v, y: 0)); path.line(to: CGPoint(x: v, y: 256))
                    path.move(to: CGPoint(x: 0, y: v)); path.line(to: CGPoint(x: 256, y: v))
                }
                for (a, b) in [(CGPoint(x: 0, y: 0), CGPoint(x: 128, y: 128)), (CGPoint(x: 128, y: 128), CGPoint(x: 256, y: 0)),
                               (CGPoint(x: 0, y: 256), CGPoint(x: 128, y: 128)), (CGPoint(x: 128, y: 128), CGPoint(x: 256, y: 256))] {
                    path.move(to: a); path.line(to: b)
                }
                path.lineWidth = 5
                path.stroke()
            }, size: 6)
            m.roughness.contents = 0.9
            m.isDoubleSided = true
        case .triPaving:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.78, 0.74, 0.66).setFill()
                rect.fill()
                for (i, c) in [rgb(0.56, 0.54, 0.5), rgb(0.66, 0.6, 0.5)].enumerated() {
                    c.setFill()
                    for (ox, oy) in [(CGFloat(0), CGFloat(0)), (128, 128)] {
                        let x = ox + CGFloat(i) * 128, y = oy
                        let tri = NSBezierPath()
                        tri.move(to: CGPoint(x: x, y: y))
                        tri.line(to: CGPoint(x: x + 128, y: y))
                        tri.line(to: CGPoint(x: x + (i == 0 ? 0 : 128), y: y + 128))
                        tri.close()
                        tri.fill()
                    }
                }
                rgb(0.5, 0.48, 0.44).setStroke()
                let grid = NSBezierPath()
                for v in [CGFloat(0), 128, 256] {
                    grid.move(to: CGPoint(x: v, y: 0)); grid.line(to: CGPoint(x: v, y: 256))
                    grid.move(to: CGPoint(x: 0, y: v)); grid.line(to: CGPoint(x: 256, y: v))
                }
                grid.lineWidth = 2
                grid.stroke()
            }, size: 1.8)
            m.roughness.contents = 0.6
        case .chevron:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.8, 0.8, 0.78).setFill()
                rect.fill()
                rgb(0.5, 0.5, 0.5).setStroke()
                let zig = NSBezierPath()
                for y in stride(from: CGFloat(-64), through: 256, by: 64) {
                    zig.move(to: CGPoint(x: 0, y: y))
                    zig.line(to: CGPoint(x: 64, y: y + 64))
                    zig.line(to: CGPoint(x: 128, y: y))
                    zig.line(to: CGPoint(x: 192, y: y + 64))
                    zig.line(to: CGPoint(x: 256, y: y))
                }
                zig.lineWidth = 22
                zig.stroke()
            }, size: 1.3)
            m.roughness.contents = 0.8
        case .louvre:
            tiled(bitmap(width: 64, height: 256) { rect in
                rgb(0.3, 0.32, 0.34).setFill()
                rect.fill()
                for (i, y) in stride(from: CGFloat(0), to: 256, by: 32).enumerated() {
                    (i % 4 == 1 ? rgb(0.38, 0.5, 0.3) : rgb(0.68, 0.7, 0.72)).setFill()
                    CGRect(x: 0, y: y + 9, width: 64, height: 20).fill()
                }
            }, size: 3.13)
            m.roughness.contents = 0.6
        case .slatWood:
            tiled(bitmap(width: 256, height: 64) { rect in
                rgb(0.84, 0.74, 0.58).setFill()
                rect.fill()
                for (i, x) in stride(from: CGFloat(0), to: 256, by: 32).enumerated() {
                    rgb(0.8 + CGFloat(i % 3) * 0.025, 0.69 + CGFloat(i % 2) * 0.03, 0.52).setFill()
                    CGRect(x: x + 2, y: 0, width: 28, height: 64).fill()
                }
            }, size: 2.4)
            m.roughness.contents = 0.7
        case .teal:
            m.diffuse.contents = rgb(0.16, 0.36, 0.4)
            m.roughness.contents = 0.5
        case .columnShade:
            m.lightingModel = .constant
            m.writesToDepthBuffer = false
            m.blendMode = .alpha
            m.diffuse.contents = bitmap(width: 128, height: 128) { bounds in
                NSColor.clear.setFill()
                bounds.fill(using: .copy)
                for i in 0..<48 {
                    let d = CGFloat(i)
                    NSColor(white: 0, alpha: 0.012).setFill()
                    let radius = (48 - d) * 0.84
                    NSBezierPath(roundedRect: bounds.insetBy(dx: d, dy: d), xRadius: radius, yRadius: radius).fill()
                }
            }
        case .annexFloor:
            panel(rgb(0.82,0.785,0.71),rgb(0.69,0.655,0.60),size:6,lineWidth:1,noise:0.04,roughness:0.52)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 a = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 origin = a.z < -15.5 ? float2(573.0,-135.5) :
                            (a.z > 8.2 ? float2(537.08,8.2) : float2(565.0,-15.5));
            float2 uv = fract((a.xz-origin)/6.0)-0.5;
            float wash = 0.17+0.045*exp(-dot(uv,uv)*6.0);
            float side = min(a.x-origin.x,(625.1-0.6165*a.z-a.x)*0.851);
            if (a.z>8.2) side = min((a.x-558.6+0.3155*a.z)*0.954,side);
            float distanceToWall = min(side,min(abs(a.z-origin.y),abs(a.z-(a.z < -15.5 ? -15.5 : (a.z>8.2 ? 68.2 : 8.2)))));
            float gain = 0.64+0.36*smoothstep(0.0,4.0,distanceToWall);
            _surface.diffuse.rgb *= gain;
            _surface.emission.rgb += wash*float3(1.0,0.84,0.67)*gain;
            """]
        case .annexMetal:
            panel(rgb(0.62, 0.54, 0.44), rgb(0.54, 0.46, 0.38), size: 3, lineWidth: 1, noise: 0.012, roughness: 0.54)
        case .safetyYellow:
            m.diffuse.contents = rgb(0.95, 0.71, 0.09)
        case .atriumGrate:
            m.name = "West open grating"
            m.diffuse.contents = rgb(0.45,0.42,0.39)
            m.roughness.contents = 0.57
            m.metalness.contents = 0.37
        case .annexGrate:
            tiled(bitmap(width: 128, height: 128) { rect in
                rgb(0.66, 0.66, 0.65).setFill()
                rect.fill()
                rgb(0.45, 0.45, 0.45).setFill()
                for x in stride(from: 0, to: 128, by: 6) {
                    CGRect(x: x, y: 0, width: 1, height: 128).fill()
                }
                CGRect(x: 0, y: 0, width: 128, height: 2).fill()
                CGRect(x: 0, y: 0, width: 2, height: 128).fill()
            }, size: 0.74)
            m.roughness.contents = 0.52
        case .khaki:
            tiled(bitmap(width: 64, height: 64) { rect in
                rgb(0.42, 0.39, 0.32).setFill()
                rect.fill()
                rgb(0.34, 0.31, 0.25).setFill()
                for y in stride(from: CGFloat(0), to: 64, by: 16) { CGRect(x: 0, y: y, width: 64, height: 5).fill() }
            }, size: 1.2)
            m.roughness.contents = 0.8
        case .deckCeiling:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.62, 0.62, 0.6).setFill()
                rect.fill()
                rgb(0.44, 0.44, 0.44).setFill()
                for x in stride(from: CGFloat(0), to: 256, by: 16) { CGRect(x: x, y: 0, width: 6, height: 256).fill() }
                rgb(0.56, 0.56, 0.55).setFill()
                CGRect(x: 0, y: 0, width: 256, height: 12).fill()
                CGRect(x: 0, y: 0, width: 10, height: 256).fill()
            }, size: 6)
            m.roughness.contents = 0.8
            m.isDoubleSided = true
        case .ivory:
            m.diffuse.contents = rgb(0.94,0.90,0.81)
            m.roughness.contents = 0.42
        case .shopVent:
            m.diffuse.contents = rgb(0.054,0.054,0.061)
        case .cafeWrap, .serviceWrap:
            let cafe = mat == .cafeWrap
            m.diffuse.contents = bitmap(width:480,height:1040) { rect in
                let ink = rgb(0.09,0.09,0.13)
                (cafe ? ink : NSColor.white).setFill()
                rect.fill()
                if cafe {
                    textImage("B",width:256,height:280,background:nil,color:rgb(1,0.84,0.16))
                        .draw(in:CGRect(x:112,y:750,width:256,height:280))
                    for (i,letter) in "BREW".enumerated() {
                        textImage(String(letter),width:200,height:190,background:nil,color:.white,weight:.bold)
                            .draw(in:CGRect(x:140,y:575-i*135,width:200,height:180))
                    }
                } else {
                    textImage("SERVICE",width:256,height:180,background:ink,color:.white,weight:.heavy)
                        .draw(in:CGRect(x:112,y:574,width:256,height:205))
                    textImage("サービスコーナー",width:400,height:115,background:nil,color:ink)
                        .draw(in:CGRect(x:40,y:474,width:400,height:106))
                    textImage("Service Corner",width:365,height:90,background:nil,color:ink)
                        .draw(in:CGRect(x:58,y:400,width:365,height:88))
                }
            }
            m.diffuse.mipFilter = .linear
        case .shopStock:
            // Package faces repeat in metre UVs along each run of shelving.
            tiled(bitmap(width:512,height:512) { rect in
                let colors = [rgb(0.79,0.16,0.1),rgb(0.94,0.67,0.16),rgb(0.15,0.49,0.63),
                              rgb(0.32,0.55,0.3),rgb(0.65,0.32,0.17),rgb(0.83,0.44,0.55)]
                rgb(0.94,0.89,0.76).setFill()
                rect.fill()
                for row in 0..<4 {
                    for col in 0..<10 {
                        let x = CGFloat(col)*51.2, y = CGFloat(row)*128
                        let ink = colors[(col/2+row*7+col*row)%colors.count]
                        ink.setFill()
                        CGRect(x:x+2,y:y+3,width:48,height:120).fill()
                        rgb(0.99,0.95,0.89).setFill()
                        CGRect(x:x+2,y:y+57,width:48,height:40).fill()
                        CGRect(x:x+6,y:y+11,width:39,height:5).fill()
                        ink.setFill()
                        NSBezierPath(ovalIn:CGRect(x:x+14,y:y+66,width:24,height:24)).fill()
                    }
                }
            },size:1.24)
            m.roughness.contents = 0.44
        case .concourseRoof:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.85,0.81,0.75).setFill()
                rect.fill()
                rgb(0.38,0.34,0.31).setStroke()
                let line = NSBezierPath()
                line.appendRect(rect)
                line.move(to:.zero)
                line.line(to:CGPoint(x:512,y:512))
                line.lineWidth = 1.6
                line.stroke()
            },size:3)
            m.isDoubleSided = true
            m.emission.contents = rgb(0.39,0.36,0.34)
        case .northGlass:
            m.isDoubleSided = true
            m.diffuse.contents = rgb(0.76,0.84,0.9)
            m.emission.contents = rgb(0.8,0.84,0.87)
            m.roughness.contents = 0.18
            m.transparency = 0.66
            m.transparencyMode = .singleLayer
            m.writesToDepthBuffer = false
        case .northStone:
            tiled(tileImage(base:rgb(0.92,0.89,0.85),line:rgb(0.63,0.59,0.54),
                            lineWidth:2.25,noise:0.21),size:0.6)
            m.roughness.contents = 0.44
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float2 axis = float2(0.70710678,-0.70710678);
            float2 across = float2(-axis.y,axis.x);
            float2 p = pos.xz-float2(109.0,-55.0);
            float2 uv = float2(dot(p,axis)-2.0,dot(p,across)-10.25);
            float2 corner = abs(float2((fract(uv.x/13.5+0.5)-0.5)*13.5,uv.y));
            float aa = clamp(fwidth(uv.x)+fwidth(uv.y),0.005,0.22);
            float bay = (fract(uv.x/13.5+0.5)-0.5)*13.5;
            // The diagonal turns at each pier. Short parallel bars run
            // out of the low aisle, ending at the edge of the diagonal.
            float bar = abs(fract(uv.x/2.25+0.5)-0.5)*2.25;
            float zig = abs(bay)*1.36;
            float seam = abs(uv.y-zig)*0.592;
            float inset = 1.0-smoothstep(0.25-aa,0.25+aa,seam);
            float bars = (1.0-smoothstep(0.26-aa,0.26+aa,bar))*(1.0-smoothstep(0.0,0.22,uv.y-zig-0.11));
            float dark = max(inset,bars);
            float3 stone = float3(0.96,0.655,0.505);
            float3 marble = mix(stone,float3(0.006,0.056,0.046),dark);
            marble = mix(float3(1.0,0.97,0.91),marble,smoothstep(0.42-aa,0.42+aa,abs(uv.y-15.8)));
            float blend = smoothstep(-9.0,0.0,uv.x);
            float shade = 0.85+0.25*smoothstep(-2.0,21.0,uv.y)-0.53*exp(-dot(corner,corner));
            _surface.diffuse.rgb *= mix(stone,marble*shade,blend);
            // Mirror rays use metres above the finished deck. The two rows
            // under the folds, the low soffit and the two window rows each
            // have a different drop. Keep photometric widths in world units.
            float2 ray = (pos.xz-eye.xz)/max(0.3,eye.y-pos.y);
            float2 dir = float2(dot(ray,axis),dot(ray,across));
            float3 reflected = float3(0.0);
            float footprint = clamp(length(fwidth(uv)),0.002,0.45);
            for (int i=0; i<5; ++i) {
                float level = i==0 ? 5.962 : i==1 ? 5.905 : i==2 ? 3.604 : i==3 ? 4.51 : 5.22;
                float2 hit = uv+dir*level;
                float2 spacing = i==0 ? float2(13.5,2.725) : float2(i<3 ? 2.25 : 4.5,80.0);
                float2 anchor = i==0 ? float2(0.94,1.3625) :
                    float2(i<3 ? 1.125 : 0.0,i==1 ? 0.75 : i==2 ? -2.85 : i==3 ? 18.25 : 24.25);
                float2 delta = (fract((hit-anchor)/spacing+0.5)-0.5)*spacing;
                float2 lamp = hit-delta;
                float mask = step(-0.01,lamp.x)*step(lamp.x,54.01);
                if (i==0) { mask *= step(0.0,lamp.y)*step(lamp.y,16.35); }
                else { mask *= step(abs(lamp.y-anchor.y),0.01); }
                if (i==1) { mask *= step(2.25,lamp.x-13.5*floor(lamp.x/13.5)); }
                float variance = 0.029+footprint*footprint*(1.0+level*0.66);
                float r2 = dot(delta,delta);
                float sharp = exp(-r2/variance)*0.036/variance;
                float halo = 0.15*exp(-r2*2.6);
                reflected += float3(1.0,0.92,0.79)*(sharp+halo)*mask;
            }
            // The steep triangular panes cross the hall at each bay end.
            float dx = max(abs(dir.x),0.01);
            float nextBay = (floor(uv.x/13.5)+step(0.0,dir.x))*13.5;
            float riseToBay = abs(nextBay-uv.x)/dx;
            float offset = uv.y+dir.y*riseToBay;
            float crossLight = smoothstep(5.82,5.98,riseToBay)*
                (1.0-smoothstep(5.86,6.02,riseToBay-2.41*offset/16.35));
            crossLight *= step(0.01,abs(dir.x))*step(13.5,nextBay)*step(nextBay,54.0)*step(0.0,offset)*step(offset,16.35);
            reflected += float3(0.48,0.51,0.56)*crossLight*smoothstep(0.0,0.1,abs(fract(offset/1.81667+0.5)-0.5));
            // Stop the outer wall reflection at the bridge entrance.
            float h = (27.45-uv.y)/max(0.05,dir.y);
            float t = uv.x+dir.x*h;
            float pane = abs(fract(t/1.52+0.5)-0.5);
            float glow = smoothstep(0.1,0.65,h)*(1.0-smoothstep(5.5,6.0,h));
            glow *= smoothstep(-0.2,0.2,t)*(1.0-smoothstep(35.4,36.4,t))*smoothstep(0.0,0.15,dir.y);
            reflected += float3(0.32,0.38,0.44)*glow*smoothstep(0.0,0.13,pane);
            float height = (16.35-uv.y)/max(0.05,dir.y);
            float station = uv.x+dir.x*height;
            float rise = 2.41*fract(station/13.5);
            float glass = step(0.01,dir.y)*smoothstep(5.7,6.0,height)*(1.0-smoothstep(5.9+rise,6.15+rise,height));
            glass *= smoothstep(0.0,0.4,station)*(1.0-smoothstep(53.6,54.0,station));
            reflected += float3(0.38,0.4,0.46)*glass*smoothstep(0.0,0.13,abs(fract(station/1.5+0.5)-0.5));
            // Cut reflected light off at the five concrete drums. The ray
            // segment stops where the narrower support starts above the vent.
            float obscured = 0.0;
            for (int i=0; i<5; ++i) {
                float2 toPost = float2(float(i)*13.5,0.0)-uv;
                float alongRay = clamp(dot(toPost,dir)/max(0.001,dot(dir,dir)),0.0,3.79);
                float dist = length(toPost-dir*alongRay);
                obscured = max(obscured,1.0-smoothstep(0.48-footprint,0.68+footprint,dist));
            }
            float polish = 0.64+0.36*smoothstep(0.5,4.0,length(dir));
            _surface.emission.rgb += reflected*blend*polish*(1.0-obscured);
            """]
        case .concourseStone:
            tiled(tileImage(base:rgb(0.92,0.87,0.83),line:rgb(0.51,0.47,0.41),
                            lineWidth:2.15,noise:0.22),size:0.6)
            m.roughness.contents = 0.43
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float2 local = float2(pos.z-pos.x+30.5,93.15-pos.x-pos.z)*0.70710678;
            float pitch = 8.485281;
            float bay = (fract(local.x/pitch+0.5)-0.5)*pitch;
            float aa = clamp(fwidth(local.x)+fwidth(local.y),0.008,0.18);
            float diagonal = abs(abs(bay)-local.y)*0.70710678;
            float returnBand = abs(pitch-abs(bay)-local.y)*0.70710678;
            float shortBar = abs(fract(local.x*4.0/pitch+0.5)-0.5)*pitch*0.25;
            float bars = max(shortBar,local.y-abs(bay)+0.12);
            float edge = min(min(abs(local.y),abs(bay)),min(bars,min(diagonal,returnBand)));
            float stripe = smoothstep(0.235-aa,0.235+aa,edge);
            float3 stone = mix(float3(0.013,0.035,0.031),float3(0.82,0.62,0.51),stripe);
            float light = smoothstep(-1.0,8.0,local.y);
            float shadow = exp(-1.2*(bay*bay+local.y*local.y));
            _surface.diffuse.rgb *= stone*(0.59+0.48*light-0.39*shadow);
            // Cast the reflected ray through the same stepped bays used
            // for the roof. Both lamp banks follow the higher of two slopes.
            float2 ray = (pos.xz-eye.xz)/max(0.25,eye.y-pos.y);
            float2 dir = float2(ray.y-ray.x,-ray.x-ray.y)*0.70710678;
            float blur = clamp(length(fwidth(local)),0.004,0.35);
            float3 sheen = float3(0.0);
            for (int i=0;i<6;++i) {
                float f = 0.25+float(i%3)*0.28;
                float phase = i<3 ? 0.23 : 0.73;
                float h = 3.682+3.2*max(f,phase);
                float2 hit = local+dir*h;
                float n = floor(hit.x/pitch-phase+0.5);
                float2 delta = hit-float2(pitch*(n+phase),10.96016*f-0.60104);
                float mask = step(0.0,n)*step(n,4.0);
                float var2 = 0.07+blur*blur*4.0;
                sheen += float3(1.0,0.94,0.81)*mask*exp(-dot(delta,delta)/var2)*0.019/var2;
            }
            // Splayed window bays have a deeper reveal at each bench.
            float depth = (10.359-local.y)/max(0.02,dir.y);
            float z = pos.z+depth*ray.y;
            float recess = max(0.0,max(min(z-31.5,37.5-z),min(z-47.5,53.5-z)));
            float window = smoothstep(0.04,0.32,depth)*(1.0-smoothstep(5.6,7.15,depth));
            window *= step(0.02,dir.y)*smoothstep(21.5,22.0,z)*(1.0-smoothstep(61.4,62.0,z));
            float mullion = abs(fract((z-21.5)/1.12+0.5)-0.5);
            sheen += float3(0.25,0.28,0.32)*window*mix(0.4,1.0,smoothstep(0.0,0.12,mullion+recess));
            float crossBay = (floor(local.x/pitch)+step(0.0,dir.x))*pitch;
            float rise = abs(crossBay-local.x)/max(0.01,abs(dir.x));
            float v = (local.y+dir.y*rise+0.60104)/10.96016;
            float glass = smoothstep(3.68,3.95,rise-3.2*v)*(1.0-smoothstep(6.8,7.05,rise));
            glass *= step(pitch,crossBay)*step(crossBay,5.01*pitch)*step(0.0,v)*step(v,1.0);
            sheen += float3(0.32,0.35,0.38)*glass*smoothstep(0.0,0.14,abs(fract(v*12.0+0.5)-0.5));
            float occlusion = 0.0;
            for (int i=0;i<6;++i) {
                float2 toPost = float2(float(i)*pitch,0.0)-local;
                float t = clamp(dot(toPost,dir)/max(dot(dir,dir),0.001),0.0,3.78);
                occlusion = max(occlusion,1.0-smoothstep(0.43-blur,0.6+blur,length(toPost-t*dir)));
            }
            _surface.emission.rgb += sheen*(1.0-occlusion);
            """]
        case .hallFascia:
            m.diffuse.contents = rgb(0.79,0.774,0.745)
            m.isDoubleSided = true
            m.roughness.contents = 0.54
            m.metalness.contents = 0.16
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float x = p.x-58.3;
            float pitch = (x<0.0 ? 8.3 : 8.8)/32.0;
            float aa = clamp(fwidth(x)+fwidth(p.y),0.003,0.09);
            float slot = length(float2((fract(x/pitch)-0.5)*pitch,(p.y-13.81)*1.9));
            float holes = 1.0-smoothstep(0.046-aa,0.046+aa,slot);
            float joint = abs(fract(x/(8.0*pitch)+0.5)-0.5)*8.0*pitch;
            float shade = 0.66+0.34*smoothstep(0.04,0.19,joint);
            _surface.diffuse.rgb *= shade*(1.0-0.94*holes);
            """]
        case .hallStone:
            m.name = "Entrance Hall polished stone"
            tiled(tileImage(base: rgb(0.92,0.91,0.9),line:rgb(0.65,0.64,0.63),
                            lineWidth:2,noise:0.14),size:0.55)
            m.roughness.contents = 0.36
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float hallReflection;
            #pragma body
            float3 hallP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 hallCam = scn_frame.inverseViewTransform[3].xyz;
            float2 hallUV = hallP.xz - float2(58.3,-4.15);
            float crossBand = abs(fract(hallUV.x/4.4+0.5)-0.5)*4.4;
            float bay = abs(fract(hallUV.x/8.8+0.5)-0.5)*8.8;
            float stripe = abs(abs(hallUV.y)-6.05);
            float diamond = stripe+bay;
            float3 pinkStone = float3(0.74,0.50,0.365);
            float3 blackStone = float3(0.048,0.059,0.053);
            float3 whiteStone = float3(0.95,0.91,0.84);
            float aa = clamp(fwidth(hallUV.x)+fwidth(hallUV.y),0.006,0.22);
            float3 stone = mix(blackStone,pinkStone,smoothstep(0.23-aa,0.23+aa,crossBand));
            stone = mix(whiteStone,stone,smoothstep(0.28-aa,0.28+aa,stripe));
            float border = abs(bay-0.99)-0.18;
            stone = mix(stone,whiteStone,1.0-smoothstep(0.9-aa,0.9+aa,bay));
            stone = mix(stone,blackStone,1.0-smoothstep(-aa,aa,min(border,diamond-1.92)));
            stone = mix(stone,whiteStone,1.0-smoothstep(1.15-aa,1.15+aa,diamond));
            stone = mix(stone,blackStone,1.0-smoothstep(0.31-aa,0.31+aa,diamond));
            float pillar = length(float2(bay,abs(hallUV.y)-11.65));
            float counter = max(0.0,length(hallP.xz-float2(60.0,-14.65))-1.78);
            stone *= 1.0-0.46*exp(-pillar*pillar)-0.55*exp(-counter*counter*3.0);
            float2 slab = floor(hallUV/0.55);
            float grain = fract(sin(dot(slab,float2(21.55,11.73)))*153.45);
            _surface.diffuse.rgb *= stone*(0.94+0.095*grain);
            // Reflect both lamps of each pendant pair. The two end spans
            // are shorter than the regular 8.8 metre structural bays.
            float2 mirror = hallUV+(hallP.xz-hallCam.xz)*(16.53-hallP.y)/max(0.25,hallCam.y-hallP.y);
            float pitch = mirror.x<0.0 ? 4.15 : (mirror.x<79.2 ? 4.4 : 2.2);
            float station = mirror.x<79.2 ? mirror.x : mirror.x-79.2;
            float dx = (fract(station/pitch)-0.5)*pitch;
            float dz = abs(mirror.y)-4.08;
            float footprint = clamp(length(fwidth(mirror)),0.01,1.8);
            float variance = 0.046+footprint*footprint*0.22;
            float core = exp(-pow(abs(abs(dx)-0.32),2.0)/variance-dz*dz/variance)*0.046/variance;
            float halo = exp(-1.85*dx*dx-3.1*dz*dz);
            float run = smoothstep(-8.3,-7.9,mirror.x)*(1.0-smoothstep(83.2,83.6,mirror.x));
            float facing = abs(normalize(hallCam-hallP).y);
            float polish = 0.22+0.78*pow(1.0-facing,3.0);
            _surface.emission.rgb += float3(0.92,0.96,1.0)*(core*0.84+halo*0.14)*run*polish;
            // Follow a reflected ray in metres per metre of rise above the
            // polished floor. Broaden the silhouettes with distance.
            float2 slope = (hallP.xz-hallCam.xz)/max(0.25,hallCam.y-hallP.y);
            float2 invSlope = mix(float2(-1.0),float2(1.0),step(float2(0.0),slope))/max(abs(slope),float2(0.001));
            float2 limit = (mix(float2(50.0,-15.8),float2(141.9,7.5),step(float2(0.0),slope))-hallP.xz)*invSlope;
            float edgeH = min(limit.x,limit.y);
            float2 edgeP = hallP.xz+slope*edgeH;
            float edgeBlur = 0.07+0.054*max(0.0,edgeH);
            float3 lightReturn = float3(0.106,0.093,0.082);
            if (edgeH>0.0 && edgeH<13.9) {
                if (limit.y<limit.x) {
                    // Lit side passages, round columns and the grey folded
                    // fascia over the vent strip on both long elevations.
                    float post = abs(fract((edgeP.x-58.3)/8.8+0.5)-0.5)*8.8;
                    float across = post*abs(slope.y)/max(0.01,length(slope));
                    float shaft = 1.0-smoothstep(0.32,0.47+edgeBlur,across);
                    float lower = 1.0-smoothstep(3.47-edgeBlur,3.58+edgeBlur,edgeH);
                    float lamps = 1.0-smoothstep(0.06,0.28+edgeBlur,abs(edgeH-3.51));
                    float fascia = 1.0-smoothstep(0.31,0.62+edgeBlur,abs(edgeH-4.72));
                    lightReturn = mix(float3(0.042,0.05,0.06),float3(0.61,0.52,0.405),lower);
                    lightReturn += float3(0.34,0.32,0.30)*fascia+float3(0.39,0.36,0.29)*lamps;
                    lightReturn = mix(lightReturn,float3(0.085,0.083,0.08),shaft);
                } else {
                    float mullion = abs(fract((edgeP.y+4.15)/1.165+0.5)-0.5);
                    float opening = smoothstep(0.0,0.21,mullion)*(1.0-smoothstep(6.4,10.0,edgeH));
                    lightReturn = float3(0.18,0.2,0.22)+float3(0.38,0.42,0.46)*opening;
                }
            }
            // Black direction signs span 3.53 to 8.53 m above the stone.
            // Only evaluate stations within that slice of the ray.
            float mask = 0.0;
            for (int j=0;j<10;j++) {
                float rise = (58.3+8.8*float(j)-hallP.x)*invSlope.x;
                if (rise>3.1 && rise<min(edgeH,9.0)) {
                    float offset = abs(abs(hallUV.y+slope.y*rise)-9.8);
                    float band = 1.0-smoothstep(2.25,2.78,abs(rise-6.03));
                    mask = max(mask,band*(1.0-smoothstep(0.19,0.58+rise*0.04,offset)));
                }
            }
            lightReturn = mix(lightReturn,float3(0.015,0.018,0.023),mask);
            // Freestanding hall guide with a dark header and pale map.
            float boardH = (75.9-hallP.x)*invSlope.x;
            if (boardH>0.0 && boardH<min(edgeH,2.73)) {
                float boardZ = abs(hallP.z+slope.y*boardH-1.9);
                float board = (1.0-smoothstep(1.09,1.31,boardZ))*smoothstep(0.0,0.17,boardH)
                              *(1.0-smoothstep(2.47,2.73,boardH));
                float map = smoothstep(0.39,0.55,boardH)*(1.0-smoothstep(1.77,2.03,boardH));
                lightReturn = mix(lightReturn,float3(0.067,0.075,0.09)+float3(0.65,0.63,0.59)*map,board);
            }
            float viewWeight = smoothstep(0.0,0.5,hallCam.y-hallP.y)*(1.0-smoothstep(11.5,12.0,abs(hallUV.y)));
            float sheen = hallReflection*viewWeight*(0.08+0.32*pow(1.0-facing,2.1));
            _surface.diffuse.rgb *= 1.0-sheen;
            _surface.emission.rgb += lightReturn*sheen;
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"hallReflection")
        case .terrazzo:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.83, 0.74, 0.69).setFill()
                rect.fill()
                rgb(0.85, 0.84, 0.81).setFill()
                CGRect(x: 0, y: 116, width: 256, height: 24).fill()
            }, size: 8.8)
            m.roughness.contents = 0.25
        case .pastelCarpet:
            // Center the diagonal carpet medallion on the hall's partition line.
            tiled(bitmap(width: 512, height: 512) { rect in
                rgb(0.82,0.76,0.78).setFill()
                rect.fill()
                func diamond(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: NSColor) {
                    let path = NSBezierPath()
                    path.move(to: CGPoint(x:x-r,y:y))
                    path.line(to: CGPoint(x:x,y:y+r))
                    path.line(to: CGPoint(x:x+r,y:y))
                    path.line(to: CGPoint(x:x,y:y-r))
                    path.close()
                    color.setFill()
                    path.fill()
                }
                for x: CGFloat in [0,512] {
                    for y: CGFloat in [0,512] {
                        diamond(x,y,251,rgb(0.72,0.78,0.59))
                        diamond(x,y,178,rgb(0.58,0.72,0.84))
                        diamond(x,y,112,rgb(0.36,0.48,0.7))
                    }
                }
                diamond(256,256,244,rgb(0.71,0.7,0.81))
                diamond(256,256,166,rgb(0.58,0.65,0.83))
                diamond(256,256,101,rgb(0.48,0.39,0.63))
                diamond(256,256,43,rgb(0.74,0.57,0.67))
            }, size: 32.4)
            var uv = m.diffuse.contentsTransform
            uv.m41 = 0.5 - 76 / 32.4
            uv.m42 = 0.5 + 46.5 / 32.4
            m.diffuse.contentsTransform = uv
            m.roughness.contents = 1
        case .westMeetingFloor:
            tiled(bitmap(width:256,height:256) { rect in
                rgb(0.185,0.197,0.248).setFill()
                rect.fill()
                rgb(0.153,0.166,0.218).setFill()
                for n in [0,128] { CGRect(x:n,y:n,width:128,height:128).fill() }
                NSColor.white.withAlphaComponent(0.024).setFill()
                for k in stride(from:0,to:128,by:3) {
                    for n in [0,128] {
                        CGRect(x:k+n,y:n,width:1,height:128).fill()
                        CGRect(x:128-n,y:k+n,width:128,height:1).fill()
                    }
                }
            },size:1.0)
            m.roughness.contents = 1
        case .meetingCarpet:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.51, 0.46, 0.41).setFill()
                rect.fill()
                rgb(0.72, 0.66, 0.59).setFill()
                for i in 0..<4 {
                    for j in 0..<4 {
                        let x = CGFloat(i * 64), y = CGFloat(j * 64)
                        if (i + j).isMultiple(of: 2) {
                            for dx: CGFloat in [4, 36] { CGRect(x: x + dx, y: y + 4, width: 24, height: 56).fill() }
                        } else {
                            CGRect(x: x + 4, y: y + 4, width: 56, height: 56).fill()
                        }
                    }
                }
            }, size: 3.2)
            m.roughness.contents = 1
        case .roomCarpet: panel(rgb(0.66, 0.6, 0.48), rgb(0.58, 0.53, 0.42), size: 0.5, lineWidth: 2, noise: 0.05,
                                roughness: 1)
        case .taupeCarpet: panel(rgb(0.36, 0.34, 0.3), rgb(0.29, 0.275, 0.245), size: 0.5, lineWidth: 2, noise: 0.06,
                                 roughness: 1)
        case .relief:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.8, 0.8, 0.82).setFill()
                rect.fill()
                let cols = [rgb(0.93, 0.82, 0.42), rgb(0.86, 0.86, 0.88), rgb(0.95, 0.86, 0.5), rgb(0.72, 0.73, 0.78),
                            rgb(0.88, 0.72, 0.72), rgb(0.42, 0.48, 0.72)]
                for (i, c) in cols.enumerated() {
                    let inset = CGFloat(i) * 17
                    let path = NSBezierPath()
                    path.move(to: CGPoint(x: 128, y: inset))
                    path.line(to: CGPoint(x: 256 - inset, y: 128))
                    path.line(to: CGPoint(x: 128, y: 256 - inset))
                    path.line(to: CGPoint(x: inset, y: 128))
                    path.close()
                    c.setFill()
                    path.fill()
                }
            }, size: 10)
            m.lightingModel = .constant
            m.roughness.contents = 0.9
        case .triCeiling:
            tiled(bitmap(width: 256, height: 256) { rect in
                rgb(0.9, 0.9, 0.88).setFill()
                rect.fill()
                rgb(0.7, 0.7, 0.68).setStroke()
                let path = NSBezierPath()
                path.lineWidth = 2
                for (a, b) in [(CGPoint(x: 0, y: 0), CGPoint(x: 256, y: 256)), (CGPoint(x: 0, y: 256), CGPoint(x: 256, y: 0)),
                               (CGPoint(x: 0, y: 1), CGPoint(x: 256, y: 1)), (CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 256))] {
                    path.move(to: a)
                    path.line(to: b)
                }
                path.stroke()
            }, size: 4.2)
            m.emission.contents = rgb(0.62, 0.62, 0.6)
            m.isDoubleSided = true
        case .brick:
            panel(rgb(0.62, 0.36, 0.26), rgb(0.5, 0.28, 0.2), size: 0.6, lineWidth: 4, noise: 0.05, roughness: 0.9)
        case .canopy:
            m.diffuse.contents = rgb(0.9, 0.91, 0.92)
            m.roughness.contents = 0.6
            m.isDoubleSided = true
        case .diningFloor:
            let floor = bitmap(width:512,height:512) { _ in
                for row in 0..<16 {
                    let y = CGFloat(row*32)
                    let offset = CGFloat((row*71)%256)
                    for i in -1...1 {
                        let x = CGFloat(i*256)+offset
                        let value = CGFloat((i*7+row*9+10)%13)/130
                        rgb(0.64+value,0.292+value,0.078+value).setFill()
                        CGRect(x:x,y:y,width:256,height:32).fill()
                        rgb(0.27,0.12,0.06,0.48).setFill()
                        CGRect(x:x,y:y,width:256,height:1).fill()
                        CGRect(x:x,y:y,width:1,height:32).fill()
                        for j in 1...12 {
                            rgb(0.95,0.7,0.4,0.07).setFill()
                            CGRect(x:x+CGFloat(j*7),y:y+CGFloat(j*5%31),width:132,height:1).fill()
                        }
                    }
                }
            }
            tiled(floor,size:2.4)
            m.emission.contents = rgb(0.146,0.067,0.031)
            m.roughness.contents = 0.26
            // Project the floor reflection onto the three window planes.
            // Fade the reflected transoms and posts across the timber grain.
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 room = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            float3 ray = normalize(room-eye);
            room.x -= 0.8;
            float d = (room.z+39.38)/max(-ray.z,0.001);
            float side = 1.0;
            for (int i=0; i<2; ++i) {
                float s = i==0 ? -1.0 : 1.0;
                float hit = (room.z+44.19-s*room.x*0.927)/max(s*ray.x*0.927-ray.z,0.001);
                if (hit<d) { d=hit; side=s*1.36; }
            }
            float h = 0.11-ray.y*d;
            float x = abs(room.x+ray.x*d);
            float u = abs(side)>1.1 ? (x-5.19)/0.914 : x/1.153+0.5;
            float window = smoothstep(0.035,0.21,abs(fract(u+0.5)-0.5));
            window *= smoothstep(0.02,0.23,abs(h-2.76))*(1.0-smoothstep(3.35,3.85,h));
            window *= smoothstep(0.14,0.42,h)*(1.0-smoothstep(12.0,14.3,x));
            float light = smoothstep(0.0,1.0,(-room.z-28.0)/9.0);
            _surface.diffuse.rgb *= float3(1.18,0.99,0.76)*(0.85+0.32*light);
            _surface.emission.rgb += float3(0.25,0.17,0.105)*window*smoothstep(0.1,0.8,d);
            """]
        case .diningLinen:
            m.diffuse.contents = rgb(0.29,0.4,0.27)
            m.emission.contents = rgb(0.075,0.093,0.061)
        case .diningChair:
            panel(rgb(0.73,0.53,0.31),rgb(0.66,0.44,0.26),size:0.52,lineWidth:0.55,noise:0.046,roughness:0.87)
            m.emission.contents = rgb(0.17,0.115,0.068)
        case .diningCeiling:
            m.diffuse.contents = rgb(0.86,0.78,0.64)
            m.emission.contents = rgb(0.46,0.335,0.22)
        case .loungeFrost:
            m.diffuse.contents = rgb(0.38,0.55,0.54)
            m.emission.contents = rgb(0.15,0.23,0.21)
            m.roughness.contents = 0.76
            m.transparency = 0.84
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
        case .foyerCarpet:
            panel(rgb(0.79,0.735,0.625),rgb(0.765,0.71,0.595),size:0.55,lineWidth:1,noise:0.06,roughness:1)
            m.emission.contents = rgb(0.34,0.305,0.25)
        case .foyerWine:
            panel(rgb(0.43,0.118,0.136),rgb(0.36,0.087,0.1),size:1.16,lineWidth:1,noise:0.03,roughness:0.94)
        case .seatPlate:
            let atlas = bitmap(width:54*72,height:24*40) { bounds in
                rgb(0.95,0.93,0.86).setFill()
                bounds.fill()
                let attrs: [NSAttributedString.Key:Any] = [
                    .font:NSFont.monospacedDigitSystemFont(ofSize:28,weight:.bold),
                    .foregroundColor:rgb(0.06,0.08,0.14)]
                for row in 0..<24 {
                    for number in 1...54 {
                        let label = AuditoriumSeat.address(row:row,number:number) as NSString
                        let size = label.size(withAttributes:attrs)
                        let x = CGFloat(number-1)*72+(72-size.width)/2
                        let y = CGFloat(23-row)*40+(40-size.height)/2
                        label.draw(at:CGPoint(x:x,y:y),withAttributes:attrs)
                    }
                }
            }
            tiled(atlas,size:1)
            m.roughness.contents = 0.74
        case .auditoriumBlue:
            panel(rgb(0.14, 0.24, 0.43), rgb(0.14, 0.24, 0.43), size: 1.5, noise: 0.095, roughness: 1)
        case .velour:
            panel(rgb(0.69, 0.56, 0.47), rgb(0.69, 0.56, 0.47), size: 1, noise: 0.06, roughness: 1)
        case .stageMaple:
            panel(rgb(0.88, 0.61, 0.31), rgb(0.72, 0.47, 0.25), size: 1, lineWidth: 1, noise: 0.042, roughness: 0.48)
            m.emission.contents = rgb(0.4, 0.23, 0.06)
        case .auditoriumWall:
            tiled(tileImage(base: rgb(0.51, 0.4, 0.33), line: rgb(0.24, 0.17, 0.14), lineWidth: 2, noise: 0.02), size: 1.6)
        case .acousticGlow:
            let lining = bitmap(width: 1024, height: 570) { rect in
                rgb(0.67, 0.51, 0.38).setFill()
                rect.fill()
                let field = NSBezierPath()
                field.move(to: .zero)
                field.line(to: CGPoint(x: 512, y: 570))
                field.line(to: CGPoint(x: 1024, y: 0))
                field.close()
                NSGraphicsContext.saveGraphicsState()
                field.addClip()
                NSGradient(starting: rgb(1, 0.94, 0.75), ending: rgb(0.58, 0.46, 0.28))!.draw(in: rect, angle: 90)
                for k in 0..<6 {
                    let c = CGPoint(x: CGFloat(k) * 170.67 + 85, y: 12)
                    NSGradient(starting: .white, ending: NSColor.white.withAlphaComponent(0))!
                        .draw(fromCenter: c, radius: 0, toCenter: c, radius: 100, options: [])
                }
                NSGraphicsContext.restoreGraphicsState()
                rgb(0.42, 0.29, 0.19, 0.7).setStroke()
                let seams = NSBezierPath()
                seams.lineWidth = 3
                for k in -3...9 {
                    let x = CGFloat(k) * 1024 / 6
                    for sign: CGFloat in [-1, 1] {
                        seams.move(to: CGPoint(x: x, y: 0))
                        seams.line(to: CGPoint(x: x + sign * 512, y: 570))
                    }
                }
                for y in [142.5, 285, 427.5] {
                    seams.move(to: CGPoint(x: 0, y: y))
                    seams.line(to: CGPoint(x: 1024, y: y))
                }
                seams.stroke()
            }
            m.diffuse.contents = lining
            m.emission.contents = lining
            m.emission.intensity = 0.65
        case .acoustic:
            tiled(bitmap(width: 512, height: 444) { rect in
                rgb(0.69, 0.5, 0.35).setFill()
                rect.fill()
                for j in 0..<2 {
                    for i in -1..<3 {
                        let x = CGFloat(i * 256 + j * 128), y = CGFloat(j * 222)
                        let triangle = NSBezierPath()
                        triangle.move(to: CGPoint(x: x, y: y))
                        triangle.line(to: CGPoint(x: x + 256, y: y))
                        triangle.line(to: CGPoint(x: x + 128, y: y + 222))
                        triangle.close()
                        rgb(0.74, 0.56, 0.42).setFill()
                        triangle.fill()
                        rgb(0.43, 0.32, 0.23).setStroke()
                        triangle.lineWidth = 2.5
                        triangle.stroke()
                    }
                }
            }, size: 3.25)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(1 / 3.25, 1 / 2.815, 1)
            m.emission.contents = rgb(0.24, 0.12, 0.04)
        case .fabricLight:
            m.diffuse.contents = rgb(0.96, 0.89, 0.73)
            m.emission.contents = rgb(0.84, 0.76, 0.63)
        case .seat:
            m.diffuse.contents = rgb(0.1, 0.14, 0.26)
            m.roughness.contents = 0.9
        case .light:
            m.lightingModel = .constant
            m.diffuse.contents = NSColor.white
            m.emission.contents = NSColor.white
        }
        // Polished slab and inset covers share the reflected lamp lattice.
        // Mirror the second L about the centre of the passage between halls.
        if mat == .westDeck || mat == .westCover {
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 floorP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eyeP = scn_frame.inverseViewTransform[3].xyz;
            // The epoxy on 4F reflects four lamps per 11 m square.
            // Clip the virtual lamp positions to the five actual roof bays.
            if (floorP.y>15.0 && eyeP.y>floorP.y) {
                float2 spotP = floorP.xz+(floorP.xz-eyeP.xz)*(28.05-floorP.y)/max(0.35,eyeP.y-floorP.y);
                float2 cell = (fract((spotP-float2(57.8,68.8))/11.0+0.5)-0.5)*11.0;
                float2 cluster = abs(cell)-float2(0.65);
                float2 limit = min(spotP-float2(-35.7,63.3),float2(96.3,195.3)-spotP);
                float margin = min(min(limit.x,limit.y),max(spotP.x-52.3,spotP.y-151.3));
                float glint = exp(-dot(cluster,cluster)*1.7)*smoothstep(0.0,3.5,margin);
                float2 local = floorP.z>150.5 ? float2(floorP.z-173.3,floorP.x+13.7) : float2(floorP.x-74.3,floorP.z-85.3);
                float border = abs(19.1-abs(local.x));
                float shade = exp(-border*0.6);
                float scuff = sin(3.1*local.x+cos(local.y))*sin(2.7*local.y+sin(5.7*local.x));
                _surface.diffuse.rgb *= float3(1.02,1.0,0.92)*(1.0-0.23*shade+0.032*scuff);
                _surface.emission.rgb += float3(0.21,0.206,0.19)*glint;
            }
            if (floorP.y<0.12 && eyeP.y>floorP.y) {
                float2 p = float2(8.3+abs(floorP.x-8.3),floorP.z);
                float2 ray = (floorP.xz-eyeP.xz)/max(0.3,eyeP.y-floorP.y);
                ray.x *= sign(floorP.x-8.3);
                float2 mirrorP = p+ray*(12.26-floorP.y);
                float2 delta = (fract((mirrorP-float2(16.55,66.05))/5.5+0.5)-0.5)*5.5;
                float2 edge = min(mirrorP-float2(13.8,63.3),float2(96.3,195.3)-mirrorP);
                float boundary = min(min(edge.x,edge.y),max(mirrorP.x-52.3,mirrorP.y-145.8));
                float sheen = exp(-dot(delta,delta)*0.66)*smoothstep(0.0,2.7,boundary);
                float2 pier = clamp(round((p-float2(74.3,85.3))/22.0),float2(-2.0,0.0),float2(0.0,4.0));
                if (pier.x<0.0) { pier.y = 4.0; }
                float dist = length(p-(float2(74.3,85.3)+22.0*pier));
                float wall = min(min(98.6-p.x,196.5-p.y),min(p.y-59.5,p.x-10.5));
                float shade = (1.0-0.58*exp(-max(0.0,dist-0.59)*1.65))*(1.0-0.34*exp(-max(0.0,wall)*0.55));
                float wear = sin(p.x*2.6+sin(p.y*2.0))*sin(p.y*1.1+cos(p.x));
                _surface.diffuse.rgb *= shade*(0.98+0.036*wear);
                _surface.emission.rgb += float3(0.155,0.143,0.126)*sheen*shade;
            }
            """]
        }
        // Approximate the falloff from the West Atrium skylight. Use world
        // metres so adjacent batches share a continuous pool of daylight.
        switch mat {
        case .atriumFloor, .wallPanel, .ceiling, .slab, .lobbyFloor, .concrete, .canopy, .steel, .stair:
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 atr = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz - float3(8.0, 0.0, 107.3);
            float edge = max(abs(atr.x),abs(atr.z));
            // The two enclosed 4F galleries receive little direct sky
            // light above the signs. Keep the individual fittings bright.
            if (atr.y>20.39 && atr.y<20.5 && ((atr.z>21.68 && atr.z<37.9 &&
                atr.x>-22.91 && atr.x<40.6) || (atr.x>21.99 && atr.x<40.6 &&
                atr.z>-23.31 && atr.z<=21.68))) {
                _surface.diffuse.rgb *= float3(0.34,0.30,0.28);
                _surface.emission.rgb *= 0.10;
            }
            if (edge < 40.0 && atr.y < 14.0 && atr.y > -0.1) {
                float influence = (1.0 - smoothstep(35.0,40.0,edge)) * (1.0 - smoothstep(12.5,14.0,atr.y));
                float daylight = 1.0 - smoothstep(15.0,34.0,edge);
                float low = 1.0 - smoothstep(3.9,5.5,atr.y);
                float soffit = smoothstep(28.0,35.0,edge) * low;
                float cove = exp(-abs(atr.y-11.05)*1.6) * smoothstep(29.0,34.0,edge);
                float3 gain = mix(float3(0.55,0.49,0.43),float3(1.12,1.06,0.98),daylight);
                // Project the shadow of the 2F arrival balcony onto the
                // piers and paving. Light spills in from the open west end.
                float2 entry = atr.xz+float2(8.0,107.3);
                float lip = min(84.4,min(max(75.5,entry.x+82.9),98.1-entry.x));
                float cover = (1.0-smoothstep(lip-1.6,lip+1.2,entry.y))*low;
                cover *= smoothstep(69.5,73.0,entry.y)*(1.0-smoothstep(21.5,26.0,entry.x));
                gain *= 1.0-0.51*cover;
                float pool = exp(-0.17*dot(entry-float2(8.0,80.0),entry-float2(8.0,80.0)));
                _surface.emission.rgb += float3(1.0,0.72,0.45)*pool*low*0.13;
                float spill = exp(-0.011*dot(entry-float2(-12.0,75.0),entry-float2(-12.0,75.0)));
                _surface.emission.rgb += float3(0.72,0.82,1.0)*spill*low*0.25;
                gain *= 1.0-0.52*soffit;
                // Warm indirect light from the recessed strip over the
                // rear gallery, fading down the wall behind the rail.
                // Warm reflected light under the stair landings on 1F.
                float under = smoothstep(30.0,33.0,atr.z)*(1.0-smoothstep(34.0,35.0,atr.z));
                under *= 1.0-smoothstep(3.0,4.5,atr.y);
                float stairBay = 1.0-smoothstep(15.0,18.0,abs(atr.x));
                float offsetX = abs(atr.x)-13.25;
                float hot = exp(-0.36*offsetX*offsetX);
                _surface.emission.rgb += float3(0.24,0.196,0.153)*under*stairBay*(0.75+0.6*hot);
                float rear = smoothstep(32.0,33.5,atr.z)*(1.0-smoothstep(36.0,36.3,atr.z));
                float wash = exp(-abs(atr.y-8.96)*1.28)*rear;
                _surface.emission.rgb += float3(1.0,0.85,0.63)*wash*0.46;
                float lid = smoothstep(19.8,21.0,atr.z)*(1.0-smoothstep(33.3,33.6,atr.z));
                lid *= 1.0-smoothstep(0.03,0.1,abs(atr.y-12.43));
                _surface.emission.rgb += float3(0.22,0.156,0.09)*lid;
                gain += float3(0.57,0.44,0.30)*cove;
                // Fold the twelve columns onto three centres. Keep the shadow
                // tight at floor level and wash the capitals from the side racks.
                float2 q = abs(atr.xz);
                float2 corner = abs(q-22.0);
                float2 side = abs(q-float2(22.0,2.5));
                float2 endPier = abs(q-float2(2.5,22.0));
                float pierD = min(min(length(corner),length(side))-0.63,length(endPier)-0.55);
                float rackD = min(length(corner-float2(0.0,0.98)),
                                  min(length(q-float2(22.0,3.48)),length(q-float2(3.4,22.0))));
                float foot = exp(-2.0*max(0.0,pierD)-1.6*abs(atr.y));
                gain *= 1.0-0.64*foot;
                float head = exp(-max(0.0,pierD)*1.6-abs(atr.y-12.43)*2.2);
                gain *= 1.0-0.48*head;
                float warm = exp(-rackD*1.68-abs(atr.y-11.42)*0.83);
                float fringe = exp(-abs(edge-21.0)*0.66-abs(atr.y-12.4)*1.4);
                _surface.emission.rgb += float3(1.0,0.69,0.38)*(warm*1.55+fringe*0.115);
                gain *= mix(float3(1.0),float3(1.19,1.09,0.99),1.0-smoothstep(0.0,1.4,pierD));
                _surface.diffuse.rgb *= mix(float3(1.0),gain,influence);
            }
            """]
        default: break
        }
        if mat == .southStone {
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 tileP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            // South 2F limestone. Project the ceiling tracks and the window
            // rhythm onto the polished surface, with diffuse light at the doors.
            if (tileP.y>5.59 && tileP.y<5.72 && tileP.z>218.6 && tileP.z<391.1 &&
                tileP.x > -101.55 && tileP.x < -87.74) {
                float3 eye = scn_frame.inverseViewTransform[3].xyz;
                float2 slope = (tileP.xz-eye.xz)/max(eye.y-tileP.y,0.18);
                float aisle = smoothstep(241.0,243.0,tileP.z);
                // Clip the reflected arrays to the installed fixtures so
                // points beyond the desk and the last bay don't light up.
                float2 deskHit = tileP.xz+slope*3.08;
                float2 origin = float2(-98.0,218.69);
                float2 pitch = float2(4.0,2.56);
                float2 lamp = origin + pitch*clamp(round((deskHit-origin)/pitch),float2(0.0),float2(2.0,4.0));
                float2 offset = deskHit-lamp;
                float glint = 0.46*exp(-dot(offset,offset)*2.6);
                float2 hallHit = tileP.xz+slope*5.6;
                float bar = hallHit.y-(229.08+6.0*clamp(round((hallHit.y-229.08)/6.0),2.0,26.0));
                float row = min(abs(hallHit.x+94.45),abs(hallHit.x+93.15));
                glint += 0.64*exp(-bar*bar*2.5-row*row*3.5)*aisle;
                float sill = max(tileP.x+101.14,0.0);
                float paneZ = tileP.z+slope.y*sill/max(-slope.x,0.01);
                float pane = abs(fract((paneZ-243.08)/3.52+0.5)-0.5);
                float sky = smoothstep(0.0,0.8,-slope.x)*smoothstep(0.01,0.24,pane)*exp(-sill*0.53)*aisle;
                float portal = min(abs(tileP.z-310.0),abs(tileP.z-380.6));
                float spill = (1.0-smoothstep(3.1,5.6,portal))*exp(-abs(tileP.x+91.8)*0.59);
                float edge = min(sill,abs(tileP.x+91.8));
                float shade = 1.0-0.28*exp(-edge*2.5)*aisle;
                _surface.diffuse.rgb *= float3(1.02,0.92,0.80)*shade;
                _surface.emission.rgb += glint*float3(0.19,0.15,0.105)+(sky+spill)*float3(0.12,0.16,0.23);
            }
            if (tileP.y>15.0 && tileP.y<15.1 && tileP.x<42.5 && tileP.x > -26.3 &&
                tileP.z>84.0 && tileP.z<140.5) {
                float2 q = abs(tileP.xz-float2(8.0,107.3));
                float rim = max(q.x,q.y);
                float light = 1.0-smoothstep(21.5,34.0,rim);
                float wall = min(42.5-tileP.x,140.5-tileP.z);
                float shade = 1.0-0.32*exp(-max(wall,0.0)*2.3);
                _surface.diffuse.rgb *= mix(float3(0.63,0.57,0.51),float3(1.04,1.02,0.99),light)*shade;
                // Mirror the actual two banks of recessed gallery lights.
                float3 camP = scn_frame.inverseViewTransform[3].xyz;
                float2 hit = tileP.xz+(tileP.xz-camP.xz)*(20.36-tileP.y)/max(0.35,camP.y-tileP.y);
                float2 east = clamp(round((hit-float2(33,86))/4.0),float2(0),float2(2,10))*4.0+float2(33,86);
                float2 back = clamp(round((hit-float2(-15,132))/4.0),float2(0),float2(14,2))*4.0+float2(-15,132);
                float r = min(distance(hit,east),distance(hit,back));
                _surface.emission.rgb += float3(0.19,0.152,0.111)*exp(-r*r*3.2);
            }
            """]
        }
        if mat == .atriumFloor {
            let daylight = m.shaderModifiers?[.surface] ?? "#pragma body"
            m.shaderModifiers = [.surface: daylight + "\n" + """
            // Project the reflected view ray onto the paired lamp tracks.
            // In diagonal coordinates the lower joints form a square lattice.
            float3 cameraPos = scn_frame.inverseViewTransform[3].xyz-float3(8.0,0.0,107.3);
            float2 reflected = atr.xz+(atr.xz-cameraPos.xz)*(22.87-atr.y)/max(0.35,cameraPos.y-atr.y);
            float2 tracks = float2(reflected.x+reflected.y,reflected.x-reflected.y)/5.5;
            float2 orbit = abs(fract(tracks+float2(0.0,0.5))-0.5)*3.88909;
            orbit.y -= 0.66;
            float broad = dot(orbit,orbit);
            float extent = max(abs(reflected.x),abs(reflected.y));
            float shine = (1.0-smoothstep(19.8,22.0,extent))*(0.008+0.044*exp(-broad*3.6));
            _surface.emission.rgb += float3(1.0,0.85,0.64)*shine;
            // Reflections of the perimeter downlights at 4 m centres and
            // of the five door bays in the two glazed entrance rows.
            float3 eyeRay = (atr-cameraPos)/max(cameraPos.y-atr.y,0.12);
            float2 lampP = atr.xz+eyeRay.xz*(12.39-atr.y);
            float2 lampCell = abs(fract((lampP+float2(32.0,42.3))/4.0+0.5)-0.5)*4.0;
            float rimLight = smoothstep(19.2,22.0,max(abs(lampP.x),abs(lampP.y)));
            rimLight *= (1.0-smoothstep(32.0,35.0,abs(lampP.x)))*(1.0-smoothstep(32.0,35.0,abs(lampP.y)));
            _surface.emission.rgb += float3(1.0,0.84,0.67)*rimLight*0.23*exp(-dot(lampCell,lampCell)*2.8);
            float2 worldFloor = atr.xz+float2(8.0,107.3);
            float doorway = 0.0;
            for (int bank=0;bank<2;bank++) {
                float rowZ = bank==0 ? 74.02 : 69.64;
                float rayH = (worldFloor.y-rowZ)/max(-eyeRay.z,0.001);
                float hitX = worldFloor.x+eyeRay.x*rayH;
                float2 span = bank==0 ? float2(-13.93,7.42) : float2(7.965,3.2);
                float dx = hitX-span.x;
                float blur = 0.055+0.019*abs(worldFloor.y-rowZ);
                float mask = (1.0-smoothstep(span.y-blur,span.y+blur,abs(dx)));
                mask *= smoothstep(0.0,0.22,rayH)*(1.0-smoothstep(4.8-blur,4.8+blur,rayH));
                float pitch = bank==0 ? 1.69 : 1.015;
                float frame = abs(fract(dx/pitch+0.5)-0.5)*pitch;
                float post = 1.0-smoothstep(0.016,0.08+blur,frame);
                float bar = abs(fract(rayH/1.2+0.5)-0.5)*1.2;
                float transom = 1.0-smoothstep(0.02,0.08+blur,bar);
                doorway += mask*(1.0-0.64*post)*(1.0-0.43*transom);
            }
            float grazing = smoothstep(0.64,0.998,1.0-1.0/max(1.0,length(eyeRay)));
            _surface.emission.rgb += float3(0.64,0.79,1.0)*doorway*(0.075+0.36*grazing)*step(0.01,-eyeRay.z);
            // Antialiased stone joints stay narrow at walking height.
            float slab = \(Self.atriumSlab);
            float2 tile = atr.xz/slab;
            float2 halfSpan = abs(tile);
            float along = max(halfSpan.x,halfSpan.y);
            float across = min(halfSpan.x,halfSpan.y);
            float arm = clamp(round((along-20.0)/9.0),0.0,3.0);
            if (abs(along-20.0-arm*9.0)+across<10.0) {
                tile = float2(tile.x+tile.y,tile.x-tile.y)*0.707107;
            } else if (along>5.0 && across>5.0) {
                tile += 0.5;
            }
            float2 joints = abs(fract(tile+0.5)-0.5)*slab;
            float2 px = max(fwidth(atr.xz),float2(0.0005));
            float2 grout = (1.0-smoothstep(float2(0.0),0.0025+px,joints))*min(float2(1.0),0.0035/px);
            _surface.diffuse.rgb *= 1.0-0.53*max(grout.x,grout.y);
            // Larger inclusions in the green and black stone stay
            // visible after the fine grain falls below the pixel scale.
            // A second, coarser grain survives the oblique view from 2F.
            // Rotate the two mineral fields independently to avoid a grid.
            float2 aggregate = float2(atr.x+atr.z*0.62,atr.z-atr.x*0.62)*13.0;
            float3 coarseBits = fract(floor(aggregate).xyx*float3(0.113,0.107,0.097));
            coarseBits += dot(coarseBits,coarseBits.yzx+31.41);
            float inclusion = fract((coarseBits.x+coarseBits.y)*coarseBits.z);
            float coverage = 1.0-smoothstep(0.85,2.8,length(fwidth(aggregate)));
            float2 centre = float2(0.22)+0.56*fract(coarseBits.xy*9.11);
            float speck = 1.0-smoothstep(0.05,0.32,length(fract(aggregate)-centre));
            float2 fleckUV = float2(atr.x-atr.z*0.27,atr.z+atr.x*0.27)*38.0;
            float2 field = floor(fleckUV);
            float3 bits = fract(field.xyx*float3(0.1031,0.1030,0.0973));
            bits += dot(bits,bits.yzx+33.33);
            float mineral = fract((bits.x+bits.y)*bits.z);
            float fade = 1.0-smoothstep(0.65,2.0,length(fwidth(fleckUV)));
            float fleck = 1.0-smoothstep(0.06,0.54,length(fract(fleckUV)-0.5));
            float darkStone = 1.0-smoothstep(0.2,0.55,_surface.diffuse.g);
            _surface.diffuse.rgb *= 1.0+coverage*(inclusion-0.5)*(0.045+0.31*darkStone);
            _surface.diffuse.rgb += coverage*speck*mix(-0.065,0.128*darkStone,smoothstep(0.44,0.83,inclusion));
            _surface.diffuse.rgb += darkStone*fade*fleck*(0.21*smoothstep(0.80,1.0,mineral)-0.078*(1.0-smoothstep(0.0,0.32,mineral)));
            _surface.diffuse.rgb = max(_surface.diffuse.rgb,float3(0.003));
            float2 stoneUV = float2(atr.x+atr.z*0.39,atr.z-atr.x*0.39)*148.0;
            float2 footprint = fwidth(stoneUV);
            float grainWeight = 1.0-smoothstep(0.4,1.9,max(footprint.x,footprint.y));
            float3 seed = fract(floor(stoneUV).xyx*float3(0.1031,0.1030,0.0973));
            seed += dot(seed,seed.yzx+33.33);
            float chip = fract((seed.x+seed.y)*seed.z);
            float polish = 1.0-smoothstep(0.1,0.66,_surface.diffuse.g);
            _surface.diffuse.rgb *= 1.0+grainWeight*(chip-0.5)*(0.14+0.63*polish);
            _surface.diffuse.rgb += grainWeight*polish*smoothstep(0.965,0.999,chip)*0.108;
            // Square metal rim set into the rotated paving on the
            // entrance side, ten diagonal slab pitches from the origin.
            float2 lid = abs(float2(atr.x+atr.z,atr.z-atr.x)*0.707107+10.0*slab);
            float rim = abs(max(lid.x,lid.y)-0.137);
            float aa = max(0.001,0.5*fwidth(rim));
            float line = (1.0-smoothstep(0.005,0.009+aa,rim))*min(1.0,0.011/aa);
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb,float3(0.23,0.19,0.14),line);
            // The frosted roof scatters direct light over the inlay.
            float diffuseSky = 0.64*(1.0-smoothstep(16.0,24.0,edge));
            _surface.emission.rgb += _surface.diffuse.rgb*float3(1.03,1.0,0.96)*diffuseSky;
            _surface.diffuse.rgb *= 1.0-diffuseSky;
            """]
        }
        if mat == .portalRod || mat == .steel || mat == .truss || mat == .atriumGrate {
            var modifiers = m.shaderModifiers ?? [:]
            let prior = modifiers[.surface] ?? "#pragma body"
            modifiers[.surface] = prior + "\n" + """
            // Sky bounced off the warm granite reaches the underside of
            // the tubular frame. Keep the service grating in partial shade.
            float3 webP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 webXZ = abs(webP.xz-float2(8.0,107.3));
            if (max(webXZ.x,webXZ.y)<22.5 && webP.y>20.5 && webP.y<25.85) {
                float wash = smoothstep(20.5,23.0,webP.y);
                float3 webN = (scn_frame.inverseViewTransform * float4(_surface.normal,0.0)).xyz;
                float bounce = 0.45+0.55*max(0.0,-webN.y);
                _surface.emission.rgb += float3(0.19,0.158,0.126)*wash*bounce*_surface.diffuse.rgb;
            }
            """
            m.shaderModifiers = modifiers
        }
        // South hall indirect light in building coordinates, repeated across
        // the divider. Reuse the same falloff on adjacent material batches.
        switch mat {
        case .southConcrete, .southPit, .hallFloor, .hallBase, .wallPanel, .southCover, .southFascia, .southBeam, .truss, .roof, .slab, .steel:
            var modifiers = m.shaderModifiers ?? [:]
            let prior = modifiers[.surface] ?? "#pragma body"
            modifiers[.surface] = prior + "\n" + """
            float3 sh = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
            if (sh.y>=15.0 && sh.y<29.6 && sh.x>=-38.0 && sh.z>=59.5 && sh.x<98.6 && sh.z<196.5 &&
                (sh.x>=48.6 || sh.z>=147.0)) {
                float h = sh.y-15.0;
                float across = sh.z>150.5 ? sh.z-173.3 : sh.x-74.3;
                float along = sh.z>150.5 ? sh.x+35.7 : sh.z-63.3;
                float recess = smoothstep(16.0,20.0,abs(across));
                float pool = exp(-abs(h-5.6)*0.44)*recess;
                float lamp = abs(fract(along/5.5)-0.5)*5.5;
                _surface.diffuse.rgb *= 1.0-0.39*smoothstep(12.9,14.4,h)-0.19*recess;
                _surface.emission.rgb += float3(0.38,0.292,0.19)*pool*(0.27+0.73*exp(-lamp*lamp*0.72));
            }
            float wx = 8.3+abs(sh.x-8.3);
            if (wx>10.5 && wx<98.7 && sh.z>59.5 && sh.z<196.6 && sh.y<14.19 &&
                (wx>48.6 || sh.z>147.0)) {
                float wall = min(98.6-wx,196.5-sh.z);
                float topShade = smoothstep(11.6,13.9,sh.y);
                float inner = abs(max(wx-55.4,sh.z-152.0));
                float down = exp(-abs(sh.y-4.38)*0.37)*exp(-inner*0.32);
                float edge = exp(-max(0.0,wall-0.7)*0.85)*exp(-abs(sh.y-6.9)*0.37);
                _surface.diffuse.rgb *= 1.0-0.44*topShade;
                _surface.emission.rgb += float3(0.25,0.196,0.121)*(edge+down);
            }
            if (sh.x>229.0 && sh.x<553.0 && sh.y<4.65) {
                float ez = sh.z>0.0 ? sh.z-21.4 : -sh.z-28.9;
                float stripD = min(abs(ez),abs(ez-82.624));
                float blend = smoothstep(-0.35,0.0,ez)*exp(-stripD*0.95)*exp(-abs(3.95-sh.y)*0.44);
                _surface.emission.rgb += float3(0.51,0.36,0.12)*blend;
            }
            if (sh.x>535.0 && sh.z>=-136.0 && sh.z<=69.0 && sh.y<4.1) {
                float dx = sh.z>8.2 ? sh.x-558.6+0.3155*sh.z : sh.x-573.0;
                float de = 625.1-0.6165*sh.z-sh.x;
                float u = min(abs(dx),abs(de)) < 1.0 ? sh.z : sh.x;
                float cone = 6.0*abs(fract(u/6.0)-0.5)/(0.42+0.42*(6.0-sh.y));
                float pool = 0.18*exp(-cone*cone);
                _surface.emission.rgb += float3(1.0,0.82,0.68)*(0.12+pool)*smoothstep(0.0,0.7,sh.y);
            }
            if (sh.x>=-19.0 && sh.x< -7.9 && sh.z>255.0 && sh.z<391.0) {
                float roadH = sh.y>=14.99 ? sh.y-15.0 : sh.y;
                if (roadH<4.70) {
                    float depth = min(-7.9-sh.x,sh.x+19.0);
                    float light = 0.72+0.28*exp(-depth*0.62);
                    float down = abs(fract((sh.x+10.1)/3.2+0.5)-0.5)*3.2;
                    _surface.diffuse.rgb *= light;
                    _surface.emission.rgb += float3(0.09,0.077,0.058)*exp(-down*down-abs(roadH-3.8));
                }
            }
            float sx = abs(sh.x + 49.5);
            float sz = abs(sh.z - 322.0);
            float sy = sh.y >= 14.97 ? sh.y-15.0 : sh.y;
            float halfBay = \(SouthBay.radius);
            float stepZ = halfBay/6.0;
            if (sx < halfBay && sz < 2.0*halfBay && sy >= -0.01 && sh.y < 33.1) {
                float dist = min(30.5-sx,69.0-sz);
                float inset = smoothstep(-4.0,0.5,dist);
                float along = abs(sz-stepZ*0.5);
                if (sh.y < 14.97) along = min(along,abs(sz-halfBay));
                float support = length(float2(sx,along));
                float occlusion = 1.0-0.58*exp(-max(0.0,support-0.76)*1.65);
                float lateral = abs(fract(sz/stepZ)-0.5)*stepZ;
                float cone = lateral/(0.37+max(0.0,5.0-sy)*0.37);
                float pool = exp(-cone*cone)*exp(-abs(sy-4.23)*0.36);
                float falloff = 0.56 + 0.35*inset;
                falloff += 1.24*pool*(1.0-smoothstep(0.0,2.7,dist));
                falloff *= 0.70+0.30*smoothstep(0.0,1.15,sy);
                if (sy<0.1) {
                    falloff = (0.72+0.39*inset)*occlusion;
                    falloff *= 1.0-0.32*exp(-abs(dist-0.9)*2.0)*(1.0-smoothstep(2.85,3.5,abs(sz-35.15)));
                }
                if (sy>5.0) {
                    falloff = 0.72+0.30*sin(clamp((sy-5.0)*0.42,0.0,3.14));
                    falloff *= 1.0-0.39*smoothstep(10.0,12.4,sy);
                    if (sh.y>27.9) {
                        float edgeRoof = abs((sx+abs(sz-halfBay))-halfBay);
                        falloff = 0.82-0.39*smoothstep(halfBay-4.1,halfBay,sx+abs(sz-halfBay));
                        falloff += 0.14*exp(-edgeRoof);
                        // Pale perimeter girders frame a light steel diamond.
                        // Beyond the step the exposed secondary grid is dark.
                        float radius = sx+abs(sz-halfBay);
                        float outer = smoothstep(halfBay+0.1,halfBay+0.6,radius);
                        float girder = 1.0-smoothstep(0.24,0.53,edgeRoof);
                        if (\(mat == .truss ? "true" : "false")) {
                            falloff = mix(falloff,0.26,outer)+0.71*girder;
                            _surface.emission.rgb += float3(0.14,0.136,0.132)*girder;
                        } else {
                            falloff = 0.91-0.17*outer;
                            if (sz<2.03 && sx<30.5) {
                                _surface.emission.rgb += float3(0.18,0.17,0.15);
                            }
                        }
                    }
                }
                _surface.diffuse.rgb *= mix(1.0,falloff,smoothstep(-4.0,-2.0,dist));
            }
            """
            m.shaderModifiers = modifiers
        default: break
        }
        return m
    }

    private static func bitmap(width: Int, height: Int, draw: (CGRect) -> Void) -> NSImage {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(rep)
        return image
    }

    private static func southLidImage() -> NSImage {
        bitmap(width:512,height:512) { bounds in
            rgb(0.22,0.23,0.25).setFill()
            bounds.fill()
            rgb(0.7,0.7,0.71).setFill()
            bounds.insetBy(dx:3,dy:3).fill()
            rgb(0.648,0.632,0.611).setFill()
            bounds.insetBy(dx:6,dy:6).fill()
            // Alternating diagonal ribs with a bright pressed edge.
            for offset:CGFloat in [-1.3,1.3] {
                let path = NSBezierPath()
                for i in 0..<32 {
                    for j in 0..<32 {
                        let x = CGFloat(16*i+8), y = CGFloat(16*j+8)+offset
                        let d:CGFloat = (i+j)%2 == 0 ? 4.1 : -4.1
                        path.move(to:CGPoint(x:x-4.1,y:y-d))
                        path.line(to:CGPoint(x:x+4.1,y:y+d))
                    }
                }
                path.lineCapStyle = .round
                path.lineWidth = 2.3
                (offset<0 ? rgb(0.42,0.44,0.47) : rgb(0.8,0.82,0.85)).setStroke()
                path.stroke()
            }
            for y:CGFloat in [26,486] {
                for x:CGFloat in [26,486] {
                    rgb(0.29,0.3,0.32).setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-7,y:y-7,width:14,height:14)).fill()
                    rgb(0.72,0.73,0.74).setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-4,y:y-4,width:8,height:8)).fill()
                }
                let slot = CGRect(x:215,y:y-8,width:82,height:16)
                rgb(0.27,0.28,0.29).setFill()
                NSBezierPath(roundedRect:slot,xRadius:6,yRadius:6).fill()
                rgb(0.68,0.69,0.7).setFill()
                slot.insetBy(dx:8,dy:6).fill()
            }
        }
    }

    // Seamless concrete for the East and South halls. Layer periodic noise from
    // trowel-scale mottling down to fine grit, then draw broken wheel marks.
    private static func slabImage(south:Bool) -> NSImage {
        let n = 1024
        var seed:UInt64 = south ? 93071 : 74219
        func random() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 40)/16777216
        }
        return bitmap(width:n,height:n) { bounds in
            (south ? rgb(0.836,0.771,0.657) : rgb(0.785,0.737,0.666)).setFill()
            bounds.fill()
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.interpolationQuality = .high
            for count in [8,16,32,64,128,256,512,1024] {
                // Wrap a one-pixel border so interpolation crosses tile edges.
                let side = count+2
                var noise = [UInt8](repeating:0,count:side*side)
                for y in 1...count {
                    for x in 1...count { noise[y*side+x] = UInt8(random()*256) }
                    noise[y*side] = noise[y*side+count]
                    noise[y*side+count+1] = noise[y*side+1]
                }
                for x in 0..<side {
                    noise[x] = noise[count*side+x]
                    noise[(count+1)*side+x] = noise[side+x]
                }
                let source = CGDataProvider(data:Data(noise) as CFData)!
                let layer = CGImage(width:side,height:side,bitsPerComponent:8,bitsPerPixel:8,
                                    bytesPerRow:side,space:CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo:[],provider:source,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
                let pad = CGFloat(n)/CGFloat(count)
                ctx.setAlpha(south ? (count == n ? 0.095 : 0.046) : (count == n ? 0.085 : 0.035))
                ctx.draw(layer,in:bounds.insetBy(dx:-pad,dy:-pad))
            }
            ctx.setAlpha(1)
            if south {
                // Overlapping tyre sweeps and pale tape residue left by stands.
                for _ in 0..<21 {
                    let x = 260+random()*504, y = 260+random()*504
                    let radius = 85+random()*140, angle = random()*6.28
                    for d:CGFloat in [-7,-2,4,8] {
                        ctx.beginPath()
                        ctx.addArc(center:CGPoint(x:x,y:y),radius:radius+d,
                                   startAngle:angle+random()*0.11,endAngle:angle+0.38+random()*0.37,clockwise:false)
                        ctx.setStrokeColor(rgb(0.18,0.16,0.15,0.076+random()*0.075).cgColor)
                        ctx.setLineWidth(1+random()*3)
                        ctx.strokePath()
                    }
                }
                for _ in 0..<24 {
                    let x = 25+random()*702, y = 25+random()*700
                    ctx.setStrokeColor(rgb(1,0.98,0.92,0.065+random()*0.075).cgColor)
                    ctx.setLineWidth(1.2+random()*2.4)
                    ctx.move(to:CGPoint(x:x,y:y+random()*112))
                    ctx.addLine(to:CGPoint(x:x,y:y))
                    ctx.addLine(to:CGPoint(x:x+42+random()*214,y:y))
                    ctx.strokePath()
                }
            }
            if !south {
                // Broken right angles and overlapping adhesive traces in
                // the empty exhibition floor photographs.
                for _ in 0..<32 {
                    ctx.saveGState()
                    ctx.translateBy(x:165+random()*694,y:165+random()*694)
                    ctx.rotate(by:CGFloat(Int(random()*4)) * .pi/2 + random()*0.06-0.03)
                    let width = 3+random()*5, run = 33+random()*116
                    ctx.setFillColor(rgb(0.99,0.97,0.91,0.08+random()*0.14).cgColor)
                    ctx.fill(CGRect(x:0,y:0,width:run,height:width))
                    ctx.fill(CGRect(x:0,y:width,width:width,height:20+random()*70))
                    for _ in 0..<11 {
                        ctx.setFillColor(rgb(0.16,0.14,0.11,0.04+random()*0.12).cgColor)
                        ctx.fill(CGRect(x:random()*run,y:random()*width,width:1+random()*10,height:random()*3))
                    }
                    ctx.restoreGState()
                }
            }
            for _ in 0..<(south ? 660 : 420) {
                let x = random()*1024, y = random()*1024
                let long = random()<0.14
                let width = long ? 10+random()*38 : 1+random()*5
                let angle = (random()<0.5 ? CGFloat.pi/2 : 0)+random()*0.36-0.18
                let ink = random()<0.8 ? NSColor.black : NSColor.white
                for dx:CGFloat in [0,x<512 ? 1024 : -1024] {
                    for dy:CGFloat in [0,y<512 ? 1024 : -1024] {
                        if abs(x+dx-512)>570 || abs(y+dy-512)>570 { continue }
                        ctx.saveGState()
                        ctx.translateBy(x:x+dx,y:y+dy)
                        ctx.rotate(by:angle)
                        ink.withAlphaComponent(long ? 0.13 : 0.235).setFill()
                        for j in 0..<5 {
                            let t = CGFloat(j)/5
                            ctx.fill(CGRect(x:t*width,y:sin(t*5),width:width*0.19,height:1+2*t))
                        }
                        ctx.restoreGState()
                    }
                }
            }
        }
    }

    private static func tileImage(base: NSColor, line: NSColor, lineWidth: CGFloat, noise: CGFloat,
                                  vertical: Bool = true) -> NSImage {
        bitmap(width: 256, height: 256) { rect in
            base.setFill()
            rect.fill()
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10000) / 10000
            }
            if noise > 0 {
                for _ in 0..<2600 {
                    let w = 2 + random() * 7, h = 2 + random() * 7
                    let shade = random() < 0.5 ? NSColor.black : NSColor.white
                    shade.withAlphaComponent(noise * random()).setFill()
                    NSBezierPath(ovalIn: CGRect(x: random() * 256 - w / 2, y: random() * 256 - h / 2,
                                                width: w, height: h)).fill()
                }
            }
            line.setFill()
            CGRect(x: 0, y: 0, width: rect.width, height: lineWidth).fill()
            if vertical { CGRect(x: 0, y: 0, width: lineWidth, height: rect.height).fill() }
        }
    }

    private static func skyImage(zenith: NSColor, horizon: NSColor, ground: NSColor, clouds: Bool) -> NSImage {
        bitmap(width: 2048, height: 1024) { rect in
            let lower = CGRect(x: 0, y: 0, width: rect.width, height: rect.height / 2)
            let upper = CGRect(x: 0, y: rect.height / 2, width: rect.width, height: rect.height / 2)
            NSGradient(colors: [ground, ground, horizon], atLocations: [0, 0.9, 1], colorSpace: .sRGB)?
                .draw(in: lower, angle: 90)
            NSGradient(colors: [horizon, zenith.blended(withFraction: 0.5, of: horizon) ?? zenith, zenith],
                       atLocations: [0, 0.25, 1], colorSpace: .sRGB)?.draw(in: upper, angle: 90)
            guard clouds else { return }
            var seed: UInt64 = 42
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10000) / 10000
            }
            NSColor(white: 1, alpha: 0.05).setFill()
            for _ in 0..<46 {
                let cx = random() * rect.width, cy = rect.height * (0.54 + random() * 0.2)
                let scale = 0.5 + random()
                for _ in 0..<26 {
                    let w = (40 + random() * 120) * scale, h = (8 + random() * 16) * scale
                    let x = cx + (random() - 0.5) * 150 * scale, y = cy + (random() - 0.5) * 18 * scale
                    for dx in [-rect.width, 0, rect.width] {
                        NSBezierPath(ovalIn: CGRect(x: x - w / 2 + dx, y: y - h / 2, width: w, height: h)).fill()
                    }
                }
            }
        }
    }

    private static func glassImage() -> NSImage {
        bitmap(width: 256, height: 256) { rect in
            NSColor(srgbRed: 0.62, green: 0.76, blue: 0.8, alpha: 0.2).setFill()
            rect.fill(using: .copy)
            NSColor(srgbRed: 0.34, green: 0.37, blue: 0.4, alpha: 1).setFill()
            CGRect(x: 0, y: 0, width: 256, height: 7).fill(using: .copy)
            CGRect(x: 0, y: 0, width: 7, height: 256).fill(using: .copy)
            CGRect(x: 128, y: 0, width: 4, height: 256).fill(using: .copy)
        }
    }

    private static func southYardMarkings(_ root:SCNNode) {
        // Share the two stencils across all of the painted spaces.
        let labels = ["S1","S2"].map { text -> SCNPlane in
            let plane = SCNPlane(width:1.29,height:1.09)
            let ink = SCNMaterial()
            ink.lightingModel = .constant
            ink.diffuse.contents = textImage(text,width:256,height:212,background:nil,
                                             color:rgb(0.87,0.86,0.82),weight:.medium,tracking:9)
            ink.diffuse.mipFilter = .linear
            ink.diffuse.maxAnisotropy = 8
            ink.writesToDepthBuffer = false
            plane.materials = [ink]
            return plane
        }
        for i in 0..<18 {
            for z in SouthYard.stalls(i) {
                let node = SCNNode(geometry:labels[z<322 ? 0 : 1])
                node.name = z<322 ? "South yard S1" : "South yard S2"
                node.simdPosition = V3(SouthYard.lane+0.54,0.082,z)
                node.eulerAngles = SCNVector3(-CGFloat.pi/2,-CGFloat.pi/2,0)
                node.renderingOrder = 2
                root.addChildNode(node)
            }
        }
    }

    // Local plane +Y points along the lane. Stretch the lettering to
    // compensate for foreshortening when viewed from a vehicle.
    private static func terminalMarkings(_ root: SCNNode) {
        func paint(_ text:String,_ x:Float,_ z:Float,_ direction:CGFloat,_ length:CGFloat,_ color:NSColor) {
            let plane = SCNPlane(width:1.96,height:length)
            let ink = SCNMaterial()
            ink.diffuse.contents = textImage(text,width:512,height:424,background:nil,color:color,weight:.bold)
            ink.diffuse.mipFilter = .linear
            ink.diffuse.maxAnisotropy = 8
            ink.writesToDepthBuffer = false
            plane.materials = [ink]
            let node = SCNNode(geometry:plane)
            node.name = "Terminal marking "+text
            node.simdPosition = V3(x,0.151,z)
            node.eulerAngles = SCNVector3(-CGFloat.pi/2,direction,0)
            node.renderingOrder = 2
            root.addChildNode(node)
        }
        paint("止まれ",-101.06,-43.21,.pi/2,2.8,.white)
        paint("←",-98.51,-43.21,.pi/2,2.34,.white)
        paint("バス",-101.45,-46.84,-.pi/2,2.65,.white)
        paint("タクシー",-98.45,-46.84,-.pi/2,2.77,.white)
        paint("専用",-95.67,-46.84,-.pi/2,2.38,rgb(1,0.68,0.22))
    }

    private static func textImage(_ text: String, width: Int, height: Int, background: NSColor?,
                                  color: NSColor, weight: NSFont.Weight = .semibold, tracking: CGFloat = 0) -> NSImage {
        bitmap(width: width, height: height) { rect in
            if let background {
                background.setFill()
                rect.fill()
            }
            var fontSize = CGFloat(height) * 0.5
            var attributes: [NSAttributedString.Key: Any] = [:]
            var size = CGSize.zero
            repeat {
                attributes = [.font: NSFont.systemFont(ofSize: fontSize, weight: weight), .foregroundColor: color]
                if tracking != 0 { attributes[.kern] = tracking }
                size = (text as NSString).size(withAttributes: attributes)
                fontSize -= 2
            } while size.width > rect.width * 0.92 && fontSize > 8
            (text as NSString).draw(at: CGPoint(x: (rect.width - size.width) / 2,
                                                y: (rect.height - size.height) / 2),
                                    withAttributes: attributes)
        }
    }

    private static func hallSign(_ text: String) -> (kanji: String, number: String, caption: String, color: NSColor)? {
        let zones: [(String, String, NSColor)] = [("東", "East", rgb(0.86, 0.1, 0.14)), ("西", "West", rgb(0.1, 0.42, 0.85)),
                                                  ("南", "South", rgb(0.15, 0.62, 0.36))]
        for (kanji, name, color) in zones where text.hasPrefix(kanji) {
            let rest = text.dropFirst()
            guard let digit = rest.first, digit.isNumber else { continue }
            let tail = rest.dropFirst()
            guard tail.isEmpty || tail == "  \(name) \(digit)" else { continue }
            return (kanji, String(digit), "\(kanji)\(digit)ホール  \(name) Hall \(digit)", color)
        }
        return nil
    }

    private static func hallSignImage(_ h: (kanji: String, number: String, caption: String, color: NSColor)) -> NSImage {
        bitmap(width: 512, height: 640) { rect in
            rgb(0.05, 0.05, 0.06).setFill()
            rect.fill()
            h.color.setFill()
            let cap = NSBezierPath()
            cap.move(to: CGPoint(x: 0, y: rect.height))
            cap.line(to: CGPoint(x: 0, y: rect.height - 70))
            cap.curve(to: CGPoint(x: rect.width, y: rect.height - 70),
                      controlPoint1: CGPoint(x: rect.width * 0.3, y: rect.height - 20),
                      controlPoint2: CGPoint(x: rect.width * 0.7, y: rect.height - 20))
            cap.line(to: CGPoint(x: rect.width, y: rect.height))
            cap.close()
            cap.fill()
            func draw(_ string: String, size: CGFloat, weight: NSFont.Weight, y: CGFloat) {
                let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                                 .foregroundColor: NSColor.white]
                let extent = (string as NSString).size(withAttributes: attributes)
                (string as NSString).draw(at: CGPoint(x: (rect.width - extent.width) / 2, y: y), withAttributes: attributes)
            }
            draw(h.kanji + " " + h.number, size: 230, weight: .medium, y: 210)
            draw(h.caption, size: 40, weight: .regular, y: 110)
        }
    }

    // Shared backlit shelf inserts. The frames, payment unit and pickup
    // flap remain physical geometry so their profiles read down the aisle.
    private static func drinkShelf(_ variant:Int) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = bitmap(width:800,height:630) { rect in
            func panel(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ radius:CGFloat,_ color:NSColor) {
                color.setFill()
                NSBezierPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius).fill()
            }
            func center(_ title:String,_ x:Int,_ y:Int,_ size:CGFloat,_ color:NSColor) {
                let style:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:.bold),.foregroundColor:color]
                let text = title as NSString
                text.draw(at:CGPoint(x:CGFloat(x)-text.size(withAttributes:style).width/2,y:CGFloat(y)),withAttributes:style)
            }
            let inks = [rgb(0.13,0.43,0.19),rgb(0.08,0.36,0.71),rgb(0.87,0.22,0.15),
                        rgb(0.21,0.14,0.13),rgb(0.82,0.46,0.08),rgb(0.06,0.59,0.69)]
            let labels = ["緑茶","水","SODA","珈琲","紅茶","ラムネ"]
            rgb(0.11,0.14,0.17).setFill()
            rect.fill()
            for row in 0..<3 {
                let y = row*210
                panel(0,y+56,800,151,0,rgb(0.85,0.91,0.93))
                panel(0,y+56,800,6,0,.white)
                for col in 0..<10 {
                    let x = col*80+40
                    let index = (col/2+row*2+variant)%inks.count
                    let ink = inks[index]
                    let bottle = index != 3 && row != 0
                    let h = bottle ? 110 : 96
                    if bottle {
                        panel(x-10,y+165,20,25,5,.white)
                        panel(x-12,y+185,24,10,3,ink)
                    }
                    panel(x-25,y+65,50,h,10,bottle ? rgb(0.62,0.77,0.8) : .lightGray)
                    panel(x-25,y+73,50,h-21,5,ink)
                    panel(x-19,y+77,5,h-28,2,rgb(1,1,1,0.25))
                    center(labels[index],x,y+98,16,.white)
                    center("¥"+String(130+index*10),x,y+34,15,.white)
                    panel(x-24,y+6,48,22,11,rgb(0.74,0.75,0.76))
                    panel(x-19,y+10,38,14,7,row == 0 ? rgb(0.96,0.26,0.12) : rgb(0.07,0.61,0.96))
                }
            }
        }
        return material
    }

    private static func eastPierArt(_ key:String) -> NSImage {
        bitmap(width:640,height:560) { rect in
            rgb(0.065,0.072,0.107).setFill()
            rect.fill()
            func text(_ str:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat) {
                let style:[NSAttributedString.Key:Any] = [.foregroundColor:NSColor.white,.font:NSFont.systemFont(ofSize:size,weight:.semibold)]
                let label = str as NSString
                label.draw(at:CGPoint(x:x-label.size(withAttributes:style).width/2,y:y),withAttributes:style)
            }
            if key.hasPrefix("Services ") {
                rgb(0.56,0.58,0.61).setFill()
                CGRect(x:316,y:0,width:8,height:560).fill()
                CGRect(x:0,y:276,width:640,height:8).fill()
                NSColor.white.setFill()
                CGRect(x:84,y:396,width:148,height:18).fill()
                for col in [214,229] { CGRect(x:col,y:426,width:7,height:37).fill() }
                rgb(0.91,0.1,0.14).setStroke()
                let ring = NSBezierPath(ovalIn:CGRect(x:61,y:319,width:198,height:198))
                ring.move(to:CGPoint(x:91,y:488))
                ring.line(to:CGPoint(x:229,y:350))
                ring.lineWidth = 18
                ring.stroke()
                text("↙",158,139,108)
                text("↓",480,139,108)
                // Paired restroom figures, wheelchair and telephone on
                // the lower row of the suspended four-square board.
                for (i,cx) in [CGFloat(73),148].enumerated() {
                    NSColor.white.setFill()
                    NSBezierPath(ovalIn:CGRect(x:cx-13,y:104,width:26,height:26)).fill()
                    let torso = NSBezierPath(roundedRect:CGRect(x:cx-22,y:52,width:44,height:47),xRadius:9,yRadius:9)
                    torso.fill()
                    if i == 1 {
                        let skirt = NSBezierPath()
                        skirt.move(to:CGPoint(x:cx,y:103))
                        skirt.line(to:CGPoint(x:cx-31,y:39))
                        skirt.line(to:CGPoint(x:cx+31,y:39))
                        skirt.close()
                        skirt.fill()
                    }
                    for dx:CGFloat in [-14,3] { CGRect(x:cx+dx,y:15,width:11,height:44).fill() }
                }
                text("♿︎",241,13,98)
                let receiver = NSBezierPath()
                receiver.move(to:CGPoint(x:405,y:110))
                receiver.curve(to:CGPoint(x:451,y:28),controlPoint1:CGPoint(x:402,y:74),controlPoint2:CGPoint(x:424,y:39))
                receiver.lineWidth = 18
                receiver.lineCapStyle = .round
                NSColor.white.setStroke()
                receiver.stroke()
                for p in [CGPoint(x:397,y:98),CGPoint(x:441,y:20)] {
                    NSBezierPath(roundedRect:CGRect(origin:p,size:CGSize(width:32,height:25)),xRadius:6,yRadius:6).fill()
                }
                text("♿︎",540,17,93)
            } else {
                let cap = NSBezierPath()
                cap.move(to:CGPoint(x:0,y:560))
                cap.curve(to:CGPoint(x:640,y:560),controlPoint1:CGPoint(x:190,y:470),controlPoint2:CGPoint(x:450,y:470))
                cap.close()
                rgb(0.81,0.08,0.16).setFill()
                cap.fill()
                let title = "東"+String(key.suffix(1))
                if key.hasPrefix("Exit ") {
                    text(title,215,155,196)
                    text("出口",481,274,65)
                    text("EXIT",481,202,48)
                } else { text(title,320,138,218) }
            }
        }
    }

    // Head-up diagram. From the station the East Halls are on the left
    // and the West and South wings extend away from the viewer.
    private static func southGuide(level:Bool) -> NSImage {
        bitmap(width:890,height:980) { rect in
            let ink = rgb(0.1,0.16,0.18), green = rgb(0.035,0.55,0.28)
            let route = rgb(0.76,0.81,0.82), red = rgb(0.89,0.2,0.21)
            func panel(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ color:NSColor) {
                color.setFill()
                CGRect(x:x,y:y,width:w,height:h).fill()
            }
            func label(_ str:String,_ x:Int,_ y:Int,_ size:Int,_ color:NSColor) {
                (str as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                    .font:NSFont.systemFont(ofSize:CGFloat(size),weight:.semibold),.foregroundColor:color])
            }
            rgb(0.925,0.978,0.967).setFill()
            rect.fill()
            panel(45,869,78,72,level ? green : ink)
            label(level ? "南" : "i",level ? 59 : 76,873,52,.white)
            label(level ? "2F  フロアガイド" : "会場案内",146,889,42,ink)
            label(level ? "South Halls   Floor Guide" : "Tokyo Big Sight   Site Guide",149,855,25,ink)
            panel(45,823,800,3,route)
            if level {
                panel(107,384,658,65,route)
                panel(115,278,46,141,route)
                for i in 0..<2 {
                    let x = 177+i*281
                    panel(x,462,268,221,green)
                    label("南 "+String(i+1),x+75,555,53,.white)
                    label("South Hall "+String(i+1),x+57,510,25,.white)
                    panel(x+87,437,88,34,green)
                    label("↑",x+118,436,26,.white)
                    panel(x+16,353,91,38,ink)
                    label("4F ↗",x+31,356,25,.white)
                }
                label("西展示棟  West Halls",51,223,23,ink)
                label("P",770,392,44,ink)
                red.setFill()
                NSBezierPath(ovalIn:CGRect(x:123,y:394,width:42,height:42)).fill()
                label("案内所  Information",49,707,26,ink)
            } else {
                panel(70,417,697,46,route)
                panel(466,228,43,490,route)
                for i in 0..<3 {
                    for j in 0..<2 {
                        let x = 128+i*94, y = 290+j*191
                        panel(x,y,83,108,red)
                        label(String(3-i+3*(1-j)),x+30,y+30,38,.white)
                    }
                }
                panel(47,291,69,298,red)
                label("7·8",59,412,28,.white)
                label("東展示棟  East",125,609,26,ink)
                panel(422,363,139,143,rgb(0.21,0.47,0.83))
                label("西 West",436,420,29,.white)
                panel(417,653,210,98,green)
                label("南 South",456,688,32,.white)
                panel(651,343,122,117,rgb(0.94,0.68,0.2))
                label("会議棟",665,387,29,ink)
                label("Conference Tower",595,297,25,ink)
                red.setFill()
                NSBezierPath(ovalIn:CGRect(x:465,y:636,width:34,height:34)).fill()
            }
            panel(44,170,801,2,route)
            label("●  現在地   You are here",50,94,29,red)
            label("案内所   Information",529,95,26,ink)
        }
    }

    private static func plazaDirectoryImage(plan:Bool) -> NSImage {
        bitmap(width:1236,height:plan ? 944 : 1016) { rect in
            let navy = rgb(0.056,0.105,0.17), white = NSColor.white
            let east = rgb(0.91,0.31,0.29), west = rgb(0.25,0.58,0.97)
            let south = rgb(0.15,0.73,0.63), amber = rgb(1,0.77,0.28)
            func block(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                color.setFill()
                CGRect(x:x,y:y,width:w,height:h).fill()
            }
            func text(_ str:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor = .white) {
                (str as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                    .font:NSFont.systemFont(ofSize:size,weight:.bold),.foregroundColor:color])
            }
            navy.setFill()
            rect.fill()
            if !plan {
                let arrow = NSBezierPath()
                arrow.move(to:CGPoint(x:422,y:749))
                arrow.line(to:CGPoint(x:110,y:749))
                arrow.move(to:CGPoint(x:259,y:903))
                arrow.line(to:CGPoint(x:105,y:749))
                arrow.line(to:CGPoint(x:259,y:595))
                arrow.lineWidth = 66
                white.setStroke()
                arrow.stroke()
                text("正面入口",510,751,133)
                text("Main Entrance",521,620,84)
                for (i,row) in [("東展示棟","East Halls",east),("西展示棟","West Halls",west),
                                ("南展示棟","South Halls",south),("会議棟","Conference Tower",amber)].enumerated() {
                    let y = CGFloat(398-i*121)
                    block(69,y+6,18,78,row.2)
                    text(row.0,125,y,65)
                    text(row.1,525,y+9,55)
                }
                return
            }
            text("会場案内",49,810,70)
            text("Site Guide",380,818,52)
            text("2F",1083,806,79,amber)
            block(48,773,1140,3,white)
            let path = rgb(0.65,0.73,0.8)
            block(86,326,817,33,path)
            block(672,344,31,286,path)
            block(888,160,31,201,path)
            for i in 0..<3 {
                let x = CGFloat(239+97*i)
                for j in 0...1 {
                    let y = CGFloat(215+j*155)
                    block(x,y,88,98,east)
                    text(String(3-i+3*(1-j)),x+29,y+21,43)
                }
            }
            block(113,215,116,253,east)
            text("7·8",133,307,44)
            text("東展示棟",120,494,54)
            text("East Halls",122,561,43)
            block(598,279,177,130,path)
            text("入口",627,319,50,navy)
            block(593,449,191,123,west)
            text("1 – 4",631,480,47)
            block(593,617,191,105,south)
            text("1 – 4",631,645,47)
            text("西展示棟",818,519,46)
            text("West Halls",820,464,39)
            text("南展示棟",818,668,46)
            text("South Halls",820,614,39)
            block(827,275,155,134,amber)
            text("会議棟",839,317,42,navy)
            text("Conference",989,345,36)
            text("Tower",989,301,36)
            amber.setFill()
            NSBezierPath(ovalIn:CGRect(x:872,y:210,width:63,height:63)).fill()
            text("現在地",694,209,48,amber)
            text("You are here",552,166,34,amber)
            text("東京ビッグサイト駅",678,85,40)
            text("Tokyo Big Sight Station",678,35,32,path)
        }
    }

    private static func directoryImage(inbound:Bool) -> NSImage {
        bitmap(width:1195,height:919) { r in
            let ink = rgb(0.09,0.13,0.17)
            rgb(0.975,0.97,0.95).setFill()
            r.fill()
            func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
                let style:[NSAttributedString.Key:Any] = [.foregroundColor:color,
                      .font:NSFont.systemFont(ofSize:size,weight:.semibold)]
                (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:style)
            }
            ink.setFill()
            CGRect(x:0,y:740,width:1195,height:179).fill()
            label("館内案内",52,786,77,.white)
            label("Hall Guide",403,796,52,.white)
            label("2F",1024,780,88,.white)
            func row(_ y:CGFloat,_ color:NSColor,_ letter:String,_ jp:String,_ en:String,_ arrow:String) {
                color.setFill()
                NSBezierPath(roundedRect:CGRect(x:52,y:y+39,width:157,height:157),xRadius:16,yRadius:16).fill()
                label(letter,84,y+56,92,.white)
                label(jp,260,y+105,72,ink)
                label(en,262,y+39,45,ink)
                label(arrow,965,y+35,132,ink)
                rgb(0.72,0.73,0.73).setFill()
                CGRect(x:52,y:y,width:1091,height:3).fill()
            }
            row(496,rgb(0.75,0.1,0.19),"東","東展示棟","East Halls",inbound ? "↖" : "↘")
            row(251,rgb(0.06,0.26,0.55),"西","西展示棟","West Halls",inbound ? "→" : "←")
            row(6,rgb(0.06,0.43,0.43),"会","会議棟","Conference Tower",inbound ? "←" : "→")
        }
    }

    private static func gateImage(_ title:String) -> NSImage {
        let center = title == "東京ビッグサイト  Tokyo Big Sight"
        return bitmap(width:center ? 1448 : 1076,height:center ? 728 : 696) { r in
            let ink = rgb(0.105,0.125,0.15)
            func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
                (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                    .font:NSFont.systemFont(ofSize:size,weight:.semibold),.foregroundColor:color])
            }
            if center {
                NSGradient(starting:rgb(0.70,0.73,0.75),ending:rgb(0.94,0.95,0.94))?.draw(in:r,angle:78)
                rgb(0.54,0.57,0.59).setFill()
                for k in [1,2] {
                    let f = CGFloat(k)/3
                    CGRect(x:r.width*f,y:0,width:2,height:r.height).fill()
                    CGRect(x:0,y:r.height*f,width:r.width,height:2).fill()
                }
                label("東京ビッグサイト",117,273,149,ink)
                label("T O K Y O   B I G   S I G H T",123,97,55,ink)
                return
            }
            rgb(0.98,0.975,0.95).setFill()
            r.fill()
            if title.hasPrefix("東") {
                let left = title.contains("6")
                for i in 0..<3 {
                    let n = (left ? 4 : 1)+i
                    let y = CGFloat(84+i*176)
                    rgb(0.76,0.055,0.11).setFill()
                    NSBezierPath(roundedRect:CGRect(x:79,y:y+17,width:142,height:142),xRadius:12,yRadius:12).fill()
                    label("東",101,y+24,97,.white)
                    label(String(n),249,y+2,140,ink)
                    label("東"+String(n)+"ホール",394,y+81,64,ink)
                    label("East Hall "+String(n),397,y+20,48,ink)
                    label(left ? "↖" : "↗",844,y+7,127,ink)
                    if i>0 { rgb(0.68,0.69,0.69).setFill(); CGRect(x:74,y:y,width:928,height:3).fill() }
                }
            } else {
                let west = title.contains("西")
                label("↗",78,199,260,west ? rgb(0.06,0.26,0.55) : rgb(0.06,0.43,0.43))
                label(west ? "西展示棟" : "会議棟",375,321,138,ink)
                label(west ? "West Halls" : "Conference Tower",379,214,67,ink)
            }
            for x:CGFloat in [68,538,1008] {
                for y:CGFloat in [62,634] {
                    ink.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-12,y:y-12,width:24,height:24)).fill()
                    NSColor.lightGray.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-8,y:y-7,width:15,height:15)).fill()
                }
            }
        }
    }

    // Raised lettering on the station-facing fascia. Fit the ink bounds,
    // excluding font ascender and baseline padding, to the metal band.
    private static func raisedLetters(_ s:Sign) -> SCNNode {
        let portal = s.height != nil
        let run = NSAttributedString(string:s.text,attributes:[
            .font:NSFont.systemFont(ofSize:96,weight:.bold), .kern:portal ? 11.0 : 6.0
        ])
        let text = SCNText(string:run,extrusionDepth:6)
        text.flatness = 0.28
        text.chamferRadius = 0.32
        let face = pbr(portal ? rgb(0.96,0.97,0.95) : rgb(0.062,0.091,0.13),roughness:0.45,metalness:0.25)
        if portal { face.emission.contents = rgb(0.29,0.31,0.32) }
        let edge = pbr(rgb(0.21,0.24,0.27),roughness:0.39,metalness:0.57)
        text.materials = [face,face,edge,edge,edge]
        let node = SCNNode(geometry:text)
        let (a,b) = node.boundingBox
        node.name = portal ? "Entrance canopy lettering" : "Station fascia lettering"
        node.pivot = SCNMatrix4MakeTranslation((a.x+b.x)/2,(a.y+b.y)/2,a.z)
        let width = portal ? s.width : s.width*0.915
        node.simdScale = V3(width/Float(b.x-a.x),(s.height ?? 1.09)/Float(b.y-a.y),
                            (portal ? 0.088 : 0.14)/Float(b.z-a.z))
        node.simdPosition = s.pos
        node.simdEulerAngles.y = s.yaw
        return node
    }

    // Match the display's 1920 x 1024 physical grid. Each image is drawn
    // once and reused across the playlist, including after a teleport.
    private static func plazaProgram(_ s:Sign) -> SCNNode {
        let bank = SCNNode()
        bank.name = s.text
        bank.simdPosition = s.pos
        bank.simdEulerAngles.y = s.yaw
        for garden in [false,true] {
            let title = garden ? "Garden Show" : "Design Market"
            let image = bitmap(width:1920,height:1024) { rect in
                let ink = rgb(0.045,0.112,0.19)
                let paper = rgb(1,0.965,0.845)
                let accent = garden ? rgb(0.86,0.965,0.43) : rgb(1,0.705,0.20)
                let field = garden ? rgb(0.025,0.31,0.255) : rgb(0.10,0.195,0.60)
                field.setFill()
                rect.fill()
                func label(_ string:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight) {
                    (string as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:size,weight:weight), .foregroundColor:color])
                }
                func disc(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ c:NSColor) {
                    c.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
                }
                accent.setFill()
                CGRect(x:0,y:0,width:1920,height:172).fill()
                label("TOKYO BIG SIGHT",86,862,57,accent,.bold)
                let words = title.components(separatedBy:" ")
                label(words[0],76,542,219,paper,.heavy)
                label(words[1],76,325,219,paper,.heavy)
                label(garden ? "ガーデンショー" : "デザインマーケット",93,219,69,paper,.semibold)
                label(garden ? "西 3・4" : "東 1・2・3",90,38,76,ink,.heavy)
                label(garden ? "WEST HALLS   3 · 4" : "EAST HALLS   1 · 2 · 3",1130,43,65,ink,.bold)
                if garden {
                    for i in 0..<12 {
                        let t = CGFloat(i)*CGFloat.pi/6
                        let petal = NSBezierPath(ovalIn:CGRect(x:-66,y:84,width:132,height:302))
                        var transform = AffineTransform()
                        transform.translate(x:1470,y:596)
                        transform.rotate(byRadians:t)
                        petal.transform(using:transform)
                        (i.isMultiple(of:2) ? paper : accent).setFill()
                        petal.fill()
                    }
                    disc(1470,596,98,rgb(1,0.58,0.18))
                } else {
                    let coral = rgb(1,0.32,0.23)
                    let mint = rgb(0.41,0.92,0.84)
                    for i in 0..<3 {
                        for j in 0..<3 {
                            let x = CGFloat(1220+i*246), y = CGFloat(350+j*246)
                            let color = [coral,accent,mint][(i+j)%3]
                            disc(x,y,119,color)
                            if i==j { disc(x,y,51,field) }
                            else {
                                paper.setFill()
                                CGRect(x:x-119,y:y-119,width:119,height:119).fill()
                            }
                        }
                    }
                }
            }
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = image
            mat.diffuse.mipFilter = .linear
            mat.diffuse.maxAnisotropy = 8
            mat.shaderModifiers = [.surface: """
            #pragma body
            float2 pixel = _surface.diffuseTexcoord*float2(1920.0,1024.0);
            float2 cell = abs(fract(pixel)-0.5);
            float2 footprint = fwidth(pixel);
            float fade = 1.0-smoothstep(0.17,0.66,max(footprint.x,footprint.y));
            _surface.diffuse.rgb *= 0.93-0.48*fade*smoothstep(0.35,0.47,max(cell.x,cell.y));
            """]
            let screen = SCNPlane(width:CGFloat(s.width),height:CGFloat(s.height ?? 4))
            screen.materials = [mat]
            let node = SCNNode(geometry:screen)
            node.name = title
            node.castsShadow = false
            node.isHidden = garden
            bank.addChildNode(node)
        }
        return bank
    }

    static func syncPlazaDisplay(_ bank:SCNNode,elapsed:TimeInterval) {
        let slides = bank.childNodes
        guard !slides.isEmpty else { return }
        let active = Int(elapsed/15)%slides.count
        for (i,node) in slides.enumerated() where node.isHidden == (i==active) {
            node.isHidden = i != active
        }
    }

    // Fictional campaigns coordinated with the plaza and exhibition hall signs.
    // Original bilingual posters shared by the two concourses.
    private static func concoursePoster(_ id:String, wide:Bool) -> NSImage {
        let n = (Int(id.dropFirst()) ?? 1)-1+(id.hasPrefix("S") ? 3 : 0)
        let w = wide ? 1024 : 512
        return bitmap(width:w,height:724) { canvas in
            let navy = rgb(0.035,0.13,0.22), paper = rgb(1,0.97,0.88)
            let red = rgb(0.97,0.32,0.21), gold = rgb(1,0.77,0.22)
            let green = rgb(0.024,0.35,0.31), sky = rgb(0.23,0.72,0.82)
            let j = n%5
            let bg = [navy,paper,green,red,paper][j]
            let ink = [paper,navy,paper,navy,green][j]
            let accent = [gold,red,sky,paper,gold][j]
            bg.setFill()
            canvas.fill()
            func label(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat) {
                (s as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                    .font:NSFont.systemFont(ofSize:size,weight:.bold),.foregroundColor:ink])
            }
            let edge = CGFloat(w)-32
            ink.setFill()
            CGRect(x:32,y:639,width:edge-32,height:3).fill()
            label(["東 1–3    EAST","西 1–2    WEST","東 4–6    EAST","西 3–4    WEST","有明    ARIAKE"][j],32,654,27)
            label("0"+String(n+1),edge-41,654,26)
            label(["Design","Travel","Bay","Garden","Tokyo"][j],26,526,94)
            label(["Market","Fair","Studio","Show","Bay"][j],26,435,94)
            label(["デザインマーケット","旅のフェア","ベイスタジオ","庭と暮らし展","東京の水辺"][j],32,375,36)
            let x0:CGFloat = wide ? 472 : 32
            let step:CGFloat = wide ? 130 : 112
            let rows = wide ? 4 : 3
            for r in 0..<rows {
                for c in 0..<4 {
                    let x = x0+CGFloat(c)*step, y = 23+CGFloat(r)*step
                    let k = (c+r+n)%3
                    (k==0 ? ink : accent).setFill()
                    let size = step-6
                    let tile = CGRect(x:x,y:y,width:size,height:size)
                    NSBezierPath(ovalIn:tile).fill()
                    if j==0 || j==3 {
                        CGRect(x:x+(k==1 ? size/2 : 0),y:y,width:size/2,height:size/2).fill()
                    } else if k != 0 {
                        bg.setFill()
                        NSBezierPath(ovalIn:tile.insetBy(dx:step*0.21,dy:step*0.21)).fill()
                    }
                }
            }
        }
    }

    private static func hallBanner(_ code:String) -> NSImage {
        let long = code.hasPrefix("N-")
        let film = code.hasSuffix("-3") && !long || code.hasSuffix("-4")
        let height = code=="Listings" ? 652 : film ? 764 : long ? 340 : (code=="E-1" ? 884 : 870)
        return bitmap(width:1600,height:height) { canvas in
            let cream = rgb(1,0.971,0.879), ink = rgb(0.035,0.12,0.22)
            let coral = rgb(0.98,0.29,0.18), gold = rgb(1,0.75,0.18)
            let blue = rgb(0.075,0.22,0.6), jade = rgb(0.025,0.34,0.29)
            func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                color.setFill()
                CGRect(x:x,y:y,width:w,height:h).fill()
            }
            func circle(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ c:NSColor) {
                c.setFill()
                NSBezierPath(ovalIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
            }
            func text(_ label:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
                (label as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                    .font:NSFont.systemFont(ofSize:pt,weight:.bold),.foregroundColor:color])
            }
            func wave(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ c:NSColor) {
                let path = NSBezierPath()
                path.move(to:CGPoint(x:x,y:y))
                for j in 0..<4 {
                    let a = x+CGFloat(j)*w/4
                    path.curve(to:CGPoint(x:a+w/4,y:y),controlPoint1:CGPoint(x:a+w/12,y:y+65),
                               controlPoint2:CGPoint(x:a+w/6,y:y-65))
                }
                path.lineWidth = 13
                c.setStroke()
                path.stroke()
            }
            if code=="Listings" {
                ink.setFill()
                canvas.fill()
                text("本日の催事    /    Today’s events",45,521,76,cream)
                for i in 0..<4 {
                    let y = CGFloat(3-i)*119+26
                    rect(45,y,1510,2,cream)
                    rect(47,y+16,280,86,i<2 ? coral : blue)
                    text(["東 1–3","東 4–6","西 1–2","西 3–4"][i],86,y+25,54,cream)
                    text(["Design Market","Bay Studio","Travel Fair","Garden Show"][i],368,y+22,61,cream)
                    text(["デザインマーケット","ベイスタジオ","旅のフェア","庭と暮らし展"][i],1015,y+33,46,cream)
                }
            } else if film {
                let travel = code.hasPrefix("W")
                let field = travel ? cream : jade, type = travel ? ink : cream
                let accent = travel ? coral : gold
                field.setFill()
                canvas.fill()
                text(travel ? "西展示棟     WEST  1–2" : "東展示棟     EAST  4–6",68,603,54,type)
                text(travel ? "Travel" : "Bay",55,338,200,type)
                text(travel ? "Fair" : "Studio",55,137,200,type)
                text(travel ? "旅のフェア" : "ベイスタジオ",69,49,63,type)
                circle(1212,436,276,accent)
                for i in 0..<7 {
                    let y = 65+CGFloat(i)*43
                    wave(826,y,800,field)
                    wave(826,y-15,800,type)
                }
            } else if long {
                let i = code=="N-1" ? 0 : (code=="N-2" ? 1 : 2)
                let paper = [blue,cream,jade][i], accent = [gold,coral,cream][i]
                let type = i==1 ? ink : cream
                paper.setFill()
                canvas.fill()
                text(["Design Market","Travel Fair","Bay Studio"][i],58,119,134,type)
                text(["デザインマーケット    /    東 1–3","旅のフェア    /    西 1–2","ベイスタジオ    /    東 4–6"][i],65,48,48,type)
                for n in 0..<3 {
                    let x = 1102+CGFloat(n)*192
                    circle(x,210,90,accent)
                    if i==0 { rect(x-90,120,90,90,paper) }
                }
                for n in 0..<3 { wave(997,46+CGFloat(n)*25,620,accent) }
            } else if code=="E-1" {
                cream.setFill()
                canvas.fill()
                circle(1280,475,250,coral)
                text("東京の水辺",67,585,172,ink)
                text("TOKYO WATERFRONT",80,478,74,blue)
                for i in 0..<27 {
                    let h = 56+CGFloat(i*i*19%171)
                    rect(CGFloat(i)*62,152,53,h,blue)
                }
                rect(0,0,1600,174,blue)
                for j in 0..<3 { wave(-15,34+CGFloat(j)*49,1640,cream) }
            } else {
                let garden = code=="W-2"
                let field = garden ? jade : blue
                let accent = garden ? rgb(0.82,0.96,0.37) : gold
                field.setFill()
                canvas.fill()
                text(garden ? "西展示棟     WEST  3–4" : "東展示棟     EAST  1–3",76,730,50,cream)
                text(garden ? "Garden" : "Design",65,422,206,cream)
                text(garden ? "Show" : "Market",65,215,206,cream)
                text(garden ? "庭と暮らし展" : "デザインマーケット",79,72,68,accent)
                if garden {
                    for j in 0..<10 {
                        let a = CGFloat(j)*CGFloat.pi/5
                        circle(1300+247*cos(a),435+247*sin(a),104,accent)
                    }
                    circle(1300,435,145,gold)
                } else {
                    for i in 0..<3 {
                        for j in 0..<4 {
                            let x = CGFloat(1060+i*220), y = CGFloat(104+j*220)
                            circle(x,y,105,(i+j)%2==0 ? coral : gold)
                            rect(x-(j%2==0 ? 105 : 0),y-(i%2==0 ? 105 : 0),105,105,field)
                        }
                    }
                }
            }
        }
    }

    private static func escalatorGlyph(_ rect:CGRect) {
        let path = NSBezierPath()
        func point(_ u:CGFloat,_ v:CGFloat) -> CGPoint {
            CGPoint(x:rect.minX+u*rect.width,y:rect.minY+v*rect.height)
        }
        path.move(to:point(0.09,0.31))
        path.line(to:point(0.28,0.31))
        path.line(to:point(0.68,0.75))
        path.line(to:point(0.91,0.75))
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        for (color,weight) in [(rgb(0.04,0.06,0.09),CGFloat(0.25)),(NSColor.white,CGFloat(0.115))] {
            color.setStroke()
            path.lineWidth = rect.height*weight
            path.stroke()
        }
        rgb(0.04,0.06,0.09).setFill()
        let head = point(0.42,0.87)
        let r = rect.height*0.073
        NSBezierPath(ovalIn:CGRect(x:head.x-r,y:head.y-r,width:2*r,height:2*r)).fill()
        CGRect(origin:point(0.375,0.54),size:CGSize(width:rect.width*0.09,height:rect.height*0.21)).fill()
    }

    // Simplified Natural Earth 1:110m land polygons (public domain).
    // Longitude,latitude pairs form the shallow raised relief behind the clocks.
    private static func zoneDisplay(_ s:Sign) -> SCNNode {
        let coasts = """
-650,-547 -692,-555 -747,-528 -677,-538
1483,-409 1479,-432 1460,-435 1454,-408
1742,-413 1731,-439 1693,-466 1667,-462 1730,-409
1785,-377 1752,-417 1726,-345 1746,-362
471,-249 440,-250 444,-162 492,-120 501,-136
1531,-261 1529,-316 1500,-374 1463,-390 1406,-380 1382,-344 1368,-353 1378,-329 1360,-349 1313,-315 1180,-351 1150,-342 1141,-218 1209,-197 1257,-142 1296,-150 1324,-111 1365,-119 1355,-150 1402,-177 1425,-107 1436,-138
1108,-65 1157,-84 1054,-69 1086,-68
1355,-34 1383,-17 1446,-39 1507,-106 1447,-76 1426,-93 1376,-84 1379,-54 1330,-41 1320,-28 1337,-22 1305,-9 1341,-12
1237,2 1202,2 1209,-14 1233,-6 1215,-19 1232,-53 1210,-26 1194,-54 1200,6 1252,14
1026,-42 953,55 1038,1 1061,-31 1058,-59
1190,9 1161,-40 1102,-29 1091,-5 1097,20 1167,69 1192,54 1179,18
1254,56 1236,78 1219,72 1254,98 1264,84
1217,143 1240,138 1241,125 1201,150 1213,185
-700,196 -683,186 -745,183 -726,199
-783,225 -742,203 -778,199 -818,226 -850,219 -823,232 -797,228
1403,351 1358,335 1310,339 1320,331 1302,314 1294,333 1326,354 1357,355 1414,414 1410,371
1455,433 1400,416 1420,456 1439,442
-535,492 -531,467 -593,476 -554,516 -561,507
1447,490 1432,493 1435,461 1421,460 1422,542 1436,507
-100,518 -97,539 -67,552 -68,523
-31,560 17,527 14,513 -52,500 -34,514 -53,520 -46,535 -29,540 -61,568 -30,586
-850,652 -801,637 -872,635 -852,657
-136,651 -187,635 -243,656 -145,665
-1699,660 -1730,643 -1787,661 -1800,650 -1800,690 -1750,666
-874,672 -855,699 -826,697 -813,676 -932,620 -947,589 -923,571 -823,551 -799,512 -786,526 -798,547 -765,565 -785,588 -781,623 -738,624 -696,611 -676,582 -646,603 -557,521 -664,502 -711,468 -651,492 -645,462 -598,459 -654,435 -644,453 -671,451 -707,430 -700,416 -755,395 -751,384 -759,372 -763,392 -757,356 -813,314 -804,252 -841,301 -966,283 -979,224 -963,193 -920,187 -871,215 -889,159 -834,153 -838,111 -814,88 -796,96 -768,86 -718,124 -717,91 -699,122 -682,106 -619,107 -571,60 -513,42 -504,-1 -400,-29 -347,-73 -387,-131 -409,-219 -476,-249 -538,-344 -584,-339 -568,-369 -651,-411 -635,-426 -673,-456 -660,-481 -691,-507 -682,-523 -710,-538 -749,-523 -756,-487 -741,-469 -756,-466 -727,-424 -743,-432 -702,-198 -760,-146 -812,-61 -798,-27 -809,-11 -771,38 -782,83 -809,72 -857,99 -875,133 -1035,183 -1148,318 -1094,232 -1122,247 -1244,403 -1247,482 -1226,471 -1228,490 -1274,508 -1341,581 -1471,609 -1517,592 -1506,613 -1584,560 -1648,544 -1570,589 -1620,587 -1661,615 -1608,648 -1681,657 -1617,661 -1668,684 -1566,714 -1365,689 -1281,705 -1089,674 -1062,688 -961,673 -942,691 -965,701 -952,719 -905,695
-1082,717 -1084,731 -1065,731 -1011,696 -1133,685 -1173,700 -1124,704 -1194,716 -1142,731
-722,716 -670,692 -688,687 -619,669 -639,650 -680,663 -647,634 -688,637 -662,619 -777,642 -740,655 -729,677 -790,702 -899,712 -894,731 -866,732
-974,738 -967,717 -1025,725 -1004,738
-1231,709 -1259,719 -1249,743 -1155,735 -1205,714
1390,746 1370,753 1388,761 1451,756
-982,750 -1025,756 -1026,763 -985,767
-1057,755 -1177,752 -1154,765 -1082,762
515,720 556,751 689,765 585,743 554,724 575,707
-892,756 -798,749 -898,745 -971,768 -947,771
-1171,765 -1229,761 -1191,775 -1162,776
1141,758 1094,742 1270,736 1313,708 1399,715 1405,728 1696,687 1705,701 1757,699 1800,690 1800,650 1774,646 1792,623 1635,599 1621,549 1568,510 1559,568 1645,626 1601,605 1567,614 1550,591 1422,590 1351,547 1399,542 1414,522 1382,463 1275,398 1291,351 1265,344 1253,396 1211,389 1216,409 1180,392 1189,374 1224,375 1192,349 1219,317 1217,282 1159,228 1059,198 1093,134 1052,86 1001,134 992,92 1030,55 1042,13 983,78 972,169 942,160 914,228 870,215 803,159 799,104 775,80 726,214 705,209 664,254 574,257 565,271 515,279 501,301 480,300 518,240 564,264 598,223 553,172 435,126 349,295 339,276 324,299 375,186 427,117 446,104 511,120 510,106 477,42 392,-47 408,-147 348,-198 356,-237 326,-257 322,-288 258,-339 184,-341 118,-181 137,-107 88,-11 94,37 43,63 -90,48 -166,122 -170,219 -59,358 95,374 111,369 103,338 191,303 215,328 338,310 362,367 276,367 262,395 335,420 417,420 367,452 391,473 339,444 307,466 277,426 288,411 226,403 240,377 225,364 195,417 131,457 126,441 185,402 169,404 161,380 89,444 31,431 -21,367 -89,369 -94,430 -14,440 -12,460 -46,487 81,535 85,571 106,577 109,540 197,544 216,574 241,570 233,592 291,600 213,607 215,632 254,651 222,657 178,627 171,613 188,601 159,561 129,554 104,595 57,586 50,620 148,678 245,710 411,675 384,660 332,666 370,638 372,651 439,661 435,686 463,683 463,667 537,689 599,683 606,699 685,681 667,710 726,728 737,684 713,663 724,662 751,678 731,714 747,728 764,712 815,718 805,736 872,751 1070,770
215,790 159,768 104,797 183,797
950,790 912,803 959,813 999,789
-858,793 -908,782 -967,802 -924,813 -870,797
-618,826 -769,793 -754,785 -806,762 -895,765 -850,775 -880,784 -851,793 -869,803 -818,805 -916,819 -685,831
-208,827 -319,822 -122,813 -200,802 -177,801 -197,788 -185,770 -217,766 -194,743 -248,723 -218,707 -264,702 -223,701 -398,655 -434,601 -483,609 -516,636 -540,672 -509,699 -547,696 -514,706 -558,717 -547,726 -586,755 -733,780 -657,794 -680,801 -627,818 -271,835
"""
        let root = SCNNode()
        root.simdPosition = s.pos
        root.simdEulerAngles.y = s.yaw
        let outlines = MeshBuilder()
        for ring in coasts.split(separator:"\n") {
            let polygon = ring.split(separator:" ").map { pair -> P2 in
                let xy = pair.split(separator:",")
                // Source points are in tenths of a degree. The extrusion
                // faces east and increasing latitude runs up the wall.
                return P2(Float(xy[0])!*0.00152,(140-Float(xy[1])!)*0.00118)
            }
            outlines.prism(Poly.normalized(polygon),y0:0,y1:0.045)
        }
        let map = outlines.geometry()
        let face = pbr(rgb(0.81,0.81,0.77),roughness:0.45,metalness:0.18)
        face.emission.contents = rgb(0.34,0.32,0.3)
        map.materials = [face]
        let relief = SCNNode(geometry:map)
        relief.name = "6F world map relief"
        relief.simdEulerAngles.x = .pi/2
        root.addChildNode(relief)
        let rows = [["America/Los_Angeles","America/New_York","Europe/London","Europe/Paris","Asia/Dubai"],
                    ["Asia/Kolkata","Asia/Bangkok","Asia/Singapore","Asia/Tokyo","Australia/Sydney"]]
        for (i,cities) in rows.enumerated() {
            let panel = SCNPlane(width:6.44,height:0.395)
            let ink = SCNMaterial()
            ink.lightingModel = .constant
            panel.materials = [ink]
            let node = SCNNode(geometry:panel)
            node.simdPosition = V3(0,i==0 ? 1.13 : -1.13,0.087)
            let zones = cities.compactMap { TimeZone(identifier:$0) }
            func refresh() {
                let now = Date()
                let image = bitmap(width:1920,height:120) { bounds in
                    rgb(0.035,0.029,0.035).setFill()
                    bounds.fill()
                    for (j,zone) in zones.enumerated() {
                        var calendar = Calendar(identifier:.gregorian)
                        calendar.timeZone = zone
                        let parts = calendar.dateComponents([.hour,.minute],from:now)
                        let time = String(format:"%02d:%02d",parts.hour!,parts.minute!)
                        let city = String(zone.identifier.split(separator:"/").last!).replacingOccurrences(of:"_",with:" ")
                        func line(_ text:String,_ y:CGFloat,_ font:NSFont,_ color:NSColor) {
                            let style:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color]
                            let name = text as NSString
                            let x = CGFloat(j)*384+192-name.size(withAttributes:style).width/2
                            name.draw(at:CGPoint(x:x,y:y),withAttributes:style)
                        }
                        line(city.uppercased(),76,.systemFont(ofSize:29,weight:.medium),rgb(0.87,0.86,0.85))
                        line(time,0,.monospacedDigitSystemFont(ofSize:64,weight:.medium),rgb(1,0.18,0.09))
                    }
                }
                ink.diffuse.contents = image
                ink.diffuse.mipFilter = .linear
            }
            refresh()
            let delay = 60-Date().timeIntervalSince1970.truncatingRemainder(dividingBy:60)
            node.runAction(.sequence([.wait(duration:delay),.repeatForever(.sequence([
                .run { _ in refresh() },.wait(duration:60)
            ]))]))
            root.addChildNode(node)
        }
        return root
    }

    private static func bayMenu(burger:Bool) -> NSImage {
        let items = burger ? [("クラシック","Classic"),("チーズ","Cheddar"),("ダブル","Double"),("てりやき","Teriyaki")] :
                             [("醤油","Shoyu"),("塩","Shio"),("味噌","Miso"),("味玉","Egg ramen")]
        return bitmap(width:2048,height:200) { rect in
            let ink = rgb(0.16,0.12,0.1), gold = rgb(0.93,0.59,0.2)
            let green = rgb(0.27,0.58,0.2), cream = rgb(1,0.97,0.87)
            cream.setFill()
            rect.fill()
            for (i,item) in items.enumerated() {
                let x = CGFloat(i*512)
                func oval(_ l:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                    color.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x+l,y:y,width:w,height:h)).fill()
                }
                func bar(_ y:CGFloat,_ h:CGFloat,_ color:NSColor) {
                    color.setFill()
                    NSBezierPath(roundedRect:CGRect(x:x+25,y:y,width:152,height:h),xRadius:9,yRadius:9).fill()
                }
                oval(18,12,166,156,rgb(0.86,0.81,0.69))
                if burger {
                    bar(39,23,gold)
                    bar(59,14,green)
                    bar(71,26,ink)
                    if i==2 { bar(96,17,ink) }
                    bar(i==2 ? 109 : 94,12,i==1 ? gold : rgb(0.79,0.21,0.1))
                    oval(25,102,152,63,gold)
                    for k in 0..<11 { oval(48+CGFloat(k*31%106),128+CGFloat(k*17%26),7,4,cream) }
                } else {
                    oval(15,15,172,172,.white)
                    oval(24,24,154,154,i==1 ? gold : rgb(0.61,0.31,0.13))
                    for k in 0..<7 {
                        let r = CGRect(x:x+48+CGFloat(k*7%22),y:51+CGFloat(k*13%30),width:82,height:65)
                        cream.setStroke()
                        let loop = NSBezierPath(ovalIn:r)
                        loop.lineWidth = 3
                        loop.stroke()
                    }
                    oval(105,107,53,49,rgb(0.93,0.67,0.49))
                    oval(46,65,42,50,.white)
                    oval(54,75,26,30,gold)
                    if i==3 { oval(83,45,42,50,.white); oval(91,55,26,30,gold) }
                    for k in 0..<14 { oval(55+CGFloat(k*17%50),124+CGFloat(k*11%24),9,7,green) }
                }
                for (label,y,pt) in [(item.0,114,42),(item.1,65,35),("¥"+String(800+100*i),13,36)] {
                    (label as NSString).draw(at:CGPoint(x:x+214,y:CGFloat(y)),withAttributes:[
                        .font:NSFont.systemFont(ofSize:CGFloat(pt),weight:.semibold),.foregroundColor:ink])
                }
                ink.setFill()
                CGRect(x:x,y:16,width:2,height:168).fill()
            }
        }
    }

    private static func signNode(_ s: Sign) -> SCNNode {
        if s.text == "World clocks 6F" { return zoneDisplay(s) }
        if s.text == "Plaza LED" { return plazaProgram(s) }
        if s.text == "TOKYO BIG SIGHT" { return raisedLetters(s) }
        let m = SCNMaterial()
        m.lightingModel = .constant
        var size = CGSize(width: CGFloat(s.width), height: CGFloat(s.width) / 5)
        var lift: CGFloat = 0
        if let i = ["Design Market","Bay Studio","Travel Fair","Garden Show"].firstIndex(of:s.text) {
            m.diffuse.contents = bitmap(width:960,height:560) { rect in
                let accent = [rgb(0.04,0.48,0.49),rgb(0.08,0.36,0.57),
                              rgb(0.14,0.31,0.52),rgb(0.52,0.59,0.19)][i]
                let ink = i < 2 ? NSColor.white : rgb(0.09,0.18,0.28)
                (i < 2 ? accent : rgb(0.95,0.96,0.93)).setFill()
                rect.fill()
                for j in 0..<6 {
                    (i < 2 ? NSColor.white : accent).withAlphaComponent(0.16).setFill()
                    NSBezierPath(ovalIn:CGRect(x:480+j*62,y: -240+j*45,width:465,height:465)).fill()
                }
                func line(_ str:String,_ y:CGFloat,_ pt:CGFloat) {
                    (str as NSString).draw(at:CGPoint(x:49,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:pt,weight:.bold),.foregroundColor:ink])
                }
                line("TOKYO BIG SIGHT",463,36)
                line(s.text,265,104)
                line(["デザインマーケット","ベイスタジオ","旅のフェア","庭と暮らし展"][i],187,49)
                ink.setFill()
                CGRect(x:50,y:143,width:860,height:4).fill()
                line(["東展示棟    EAST  1–3","東展示棟    EAST  4–6","西展示棟    WEST  1–2","西展示棟    WEST  3–4"][i],43,44)
            }
        } else if s.text == "Open Mart pier" {
            m.diffuse.contents = bitmap(width:1072,height:400) { rect in
                let ink = rgb(0.055,0.123,0.37)
                NSColor.white.setFill()
                rect.fill()
                ink.setFill()
                CGRect(x:0,y:190,width:1072,height:210).fill()
                func centered(_ value:String,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
                    let attributes:[NSAttributedString.Key:Any] = [
                        .font:NSFont.systemFont(ofSize:pt,weight:.semibold),.foregroundColor:color]
                    let label = value as NSString
                    let w = label.size(withAttributes:attributes).width
                    label.draw(at:CGPoint(x:(rect.width-w)/2,y:y),withAttributes:attributes)
                }
                centered("OPEN MART",208,142,.white)
                centered("オープンマート   ›   2F",35,84,ink)
            }
        } else if s.text == "Plaza dining" {
            m.diffuse.contents = bitmap(width:1440,height:400) { rect in
                rgb(0.095,0.063,0.067).setFill()
                rect.fill()
                rgb(0.49,0.17,0.09).setFill()
                CGRect(x:0,y:0,width:1440,height:118).fill()
                func line(_ text:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
                    (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:pt,weight:.semibold),.foregroundColor:color])
                }
                NSColor.white.setFill()
                NSBezierPath(ovalIn:CGRect(x:36,y:151,width:215,height:215)).fill()
                line("珈",75,182,132,rgb(0.29,0.135,0.06))
                line("PLAZA COFFEE",304,172,116,rgb(0.97,0.8,0.53))
                line("↱",1182,117,220,.white)
                line("プラザコーヒー",57,19,59,.white)
                line("Event Plaza    /    2F",767,23,56,.white)
            }
        } else if s.text == "Garden transit" || s.text == "Media exhibition" || s.text.hasPrefix("Media bay ") {
            let transit = s.text == "Garden transit"
            let bay = Int(s.text.suffix(1))
            m.diffuse.contents = bitmap(width:bay == nil ? 1730 : 850,height:transit || bay != nil ? 310 : 1020) { rect in
                let navy = rgb(0.045,0.13,0.22)
                let colors = [rgb(0.055,0.415,0.384),rgb(0.13,0.35,0.61),rgb(0.77,0.232,0.139),
                              rgb(0.34,0.244,0.49),rgb(0.08,0.43,0.56),navy]
                func line(_ value:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
                    (value as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:pt,weight:.bold),.foregroundColor:color])
                }
                NSColor.white.setFill()
                rect.fill()
                if let i = bay {
                    colors[i].setFill()
                    CGRect(x:4,y:4,width:842,height:302).fill()
                    let jp = ["会議棟","東展示棟","西展示棟","南展示棟","エントランス","イベントプラザ"]
                    let en = ["Conference Tower","East Halls","West Halls","South Halls","Entrance Hall","Event Plaza"]
                    line(jp[i],40,142,86,.white)
                    line(en[i],44,43,57,.white)
                } else if transit {
                    navy.setFill()
                    CGRect(x:0,y:0,width:526,height:310).fill()
                    line("交通アクセス",44,144,71,.white)
                    line("TRANSPORT",49,54,54,.white)
                    for (i,(jp,en)) in [("ゆりかもめ","Tokyo Big Sight Station"),("りんかい線","Kokusai-tenjijo Station"),("水上バス","Water Bus")].enumerated() {
                        let x = 556+CGFloat(i)*393
                        colors[i].setFill()
                        CGRect(x:x,y:246,width:351,height:18).fill()
                        line(jp,x,142,57,navy)
                        line(en,x,101,28,navy)
                        line(["東京ビッグサイト駅","国際展示場駅","有明客船ターミナル"][i],x,40,32,colors[i])
                    }
                } else {
                    // A fictional exhibition in the format of the operator's sample.
                    line("東京デザインマーケット",54,776,142,navy)
                    let teal = colors[0]
                    teal.setFill()
                    CGRect(x:64,y:152,width:610,height:572).fill()
                    for j in 0..<5 {
                        NSColor.white.withAlphaComponent(0.21).setFill()
                        let length = 510-j*67
                        NSBezierPath(ovalIn:CGRect(x:114+j*67,y:181,width:length,height:length)).fill()
                    }
                    line("TOKYO BIG SIGHT",70,46,65,navy)
                    line("DESIGN",752,566,136,teal)
                    line("MARKET",752,425,136,teal)
                    navy.setFill()
                    CGRect(x:758,y:370,width:866,height:7).fill()
                    line("東展示棟   1・2・3",753,198,83,navy)
                    line("EAST HALLS    1 – 3",760,105,59,navy)
                }
            }
        } else if s.text.hasPrefix("P3 directory ") {
            let current = String(s.text.suffix(2))
            m.diffuse.contents = bitmap(width:632,height:1000) { rect in
                rgb(0.96,0.96,0.95).setFill()
                rect.fill()
                let ink = rgb(0.12,0.13,0.14)
                func line(_ text:String,_ x:CGFloat,_ y:CGFloat,_ points:CGFloat,_ color:NSColor) {
                    (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:points,weight:.semibold),.foregroundColor:color])
                }
                line(current,30,830,118,ink)
                line("南棟立体駐車場",231,912,44,ink)
                line("South Parking",233,866,33,ink)
                for (i,name) in SouthGarage.labels.enumerated() {
                    let y = CGFloat(i)*99+18
                    (name==current ? rgb(0.84,0.89,0.92) : rgb(0.72,0.73,0.74)).setFill()
                    CGRect(x:18,y:y,width:596,height:name==current ? 98 : 2).fill()
                    line(name,36,y+16,52,ink)
                    if i==1 || i==4 {
                        line(i==1 ? "南 1・2" : "南 3・4",166,y+38,41,rgb(0.07,0.38,0.28))
                        line(i==1 ? "South Halls 1–2   2F" : "South Halls 3–4   4F",166,y+5,28,ink)
                    } else {
                        line(i==0 ? "車いす用駐車場" : "駐車場   Parking",166,y+27,31,ink)
                    }
                }
            }
        } else if ["東京ビッグサイト  Tokyo Big Sight","東 6・5・4","東 3・2・1","↗ 西展示棟  West Halls","↗ 会議棟  Conference Tower"].contains(s.text) {
            m.diffuse.contents = gateImage(s.text)
        } else if s.text == "東展示棟   East Halls 1–8   ↗" || s.text == "東展示棟   East Halls   →" {
            let approach = s.text.hasSuffix("↗")
            m.diffuse.contents = bitmap(width:approach ? 2040 : 1420,height:214) { rect in
                rgb(0.07,0.115,0.16).setFill()
                rect.fill()
                func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat) {
                    (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:size,weight:.medium),.foregroundColor:NSColor.white])
                }
                rgb(0.75,0.06,0.11).setFill()
                NSBezierPath(roundedRect:CGRect(x:36,y:25,width:164,height:164),xRadius:13,yRadius:13).fill()
                label("東",57,25,120)
                label("東展示棟",256,31,116)
                label("East Halls",approach ? 846 : 780,approach ? 44 : 62,approach ? 110 : 78)
                if approach { label("1–8",1465,36,124) }
                label(approach ? "↗" : "→",rect.width-214,13,158)
            }
        } else if s.text.hasPrefix("Concourse poster ") {
            m.diffuse.contents = concoursePoster(String(s.text.suffix(2)),wide:s.width>1)
        } else if s.text.hasPrefix("Hall film ") || s.text=="Hall listings" {
            m.diffuse.contents = hallBanner(s.text=="Hall listings" ? "Listings" : String(s.text.suffix(3)))
        } else if s.text.hasPrefix("Hall banner ") {
            m.diffuse.contents = hallBanner(String(s.text.dropFirst(12)))
        } else if s.text == "Plaza directions" || s.text == "Plaza site plan" {
            m.diffuse.contents = plazaDirectoryImage(plan:s.text=="Plaza site plan")
        } else if s.text == "館内案内  Hall Guide" {
            m.diffuse.contents = directoryImage(inbound:s.yaw<0)
        } else if s.text.hasPrefix("U11 ") {
            m.diffuse.contents = textImage(s.text,width:1536,height:160,background:rgb(0.035,0.105,0.24),color:.white)
        } else if s.text == "2  新橋方面  Shimbashi" || s.text == "1  豊洲方面  Toyosu" {
            m.diffuse.contents = textImage(s.text,width:1024,height:266,background:rgb(0.98,0.98,0.96),color:rgb(0.04,0.12,0.31))
        } else if s.text == "Women WC" || s.text == "Men WC" {
            let women = s.text == "Women WC"
            m.diffuse.contents = bitmap(width:256,height:256) { rect in
                rgb(0.06,0.076,0.11).setFill()
                rect.fill()
                (women ? rgb(1,0.48,0.45) : rgb(0.36,0.78,1)).setFill()
                NSBezierPath(ovalIn:CGRect(x:59,y:177,width:41,height:41)).fill()
                let body = NSBezierPath()
                body.move(to:CGPoint(x:57,y:168))
                body.line(to:CGPoint(x:102,y:168))
                body.line(to:CGPoint(x:women ? 127 : 102,y:92))
                body.line(to:CGPoint(x:women ? 32 : 57,y:92))
                body.close()
                body.fill()
                for x in [59,84] { CGRect(x:x,y:34,width:16,height:64).fill() }
                ("♿︎" as NSString).draw(at:CGPoint(x:130,y:64),withAttributes:[.foregroundColor:NSColor.white,.font:NSFont.systemFont(ofSize:98)])
            }
        } else if s.text == "East arcade exit" {
            m.diffuse.contents = bitmap(width:192,height:192) { rect in
                let green = rgb(0.04,0.47,0.29)
                green.setFill()
                rect.fill()
                NSColor.white.setFill()
                CGRect(x:42,y:12,width:108,height:164).fill()
                green.setFill()
                NSBezierPath(ovalIn:CGRect(x:69,y:133,width:28,height:28)).fill()
                green.setStroke()
                let figure = NSBezierPath()
                figure.lineWidth = 16
                figure.lineJoinStyle = .round
                for points:[CGPoint] in [[CGPoint(x:48,y:88),CGPoint(x:71,y:119),CGPoint(x:107,y:122),CGPoint(x:133,y:95)],
                                         [CGPoint(x:91,y:121),CGPoint(x:111,y:80),CGPoint(x:73,y:68),CGPoint(x:59,y:18)],
                                         [CGPoint(x:111,y:80),CGPoint(x:131,y:43),CGPoint(x:167,y:46)]] {
                    figure.move(to:points[0])
                    for point in points.dropFirst() { figure.line(to:point) }
                }
                figure.stroke()
            }
        } else if s.text.hasPrefix("Yard 東") || s.text.hasPrefix("Exit 東") || s.text.hasPrefix("Services 東") {
            m.diffuse.contents = eastPierArt(s.text)
        } else if s.text == "Garden Bistro" || s.text == "CAFETERIA RESTAURANT" {
            m.diffuse.contents = textImage(s.text,width:s.text.hasPrefix("Garden") ? 960 : 1450,height:192,
                                           background:rgb(0.79,0.12,0.12),color:rgb(1,0.96,0.8),weight:.medium)
        } else if s.text.hasPrefix("West Hall ") && s.text.hasSuffix(" corner") {
            if s.text.contains(" 1 ") || s.text.contains(" 2 ") {
                m.diffuse.contents = bitmap(width:1080,height:600) { rect in
                    rgb(0.98,0.97,0.94).setFill()
                    rect.fill()
                    let blue = rgb(0.07,0.18,0.48)
                    blue.setFill()
                    NSBezierPath(roundedRect:CGRect(x:64,y:190,width:235,height:220),xRadius:32,yRadius:32).fill()
                    func label(_ value:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ ink:NSColor) {
                        textImage(value,width:w,height:h,background:nil,color:ink,weight:.medium)
                            .draw(in:CGRect(x:x,y:y,width:w,height:h))
                    }
                    label("West",83,321,197,96,.white)
                    label("西",75,122,213,272,.white)
                    label(s.text.filter { $0.isNumber },298,12,278,576,.black)
                    label("出口",577,301,190,163,.black)
                    label("Exit",579,224,151,143,.black)
                    label("出口 / 出口 / 출구",578,174,427,96,.darkGray)
                }
            } else {
                m.diffuse.contents = bitmap(width:880,height:420) { rect in
                    rgb(0.98,0.97,0.94).setFill()
                    rect.fill()
                    let blue = rgb(0.07,0.18,0.48)
                    textImage("西",width:228,height:228,background:blue,color:.white)
                        .draw(in:CGRect(x:147,y:96,width:228,height:228))
                    textImage(s.text.filter { $0.isNumber },width:290,height:370,background:nil,color:blue)
                        .draw(in:CGRect(x:382,y:25,width:290,height:370))
                }
            }
        } else if s.text == "West 3·4 pillar" {
            m.diffuse.contents = bitmap(width:240,height:970) { rect in
                NSColor.white.setFill()
                rect.fill()
                let ink = rgb(0.06,0.07,0.1)
                func line(_ value:String,_ y:Int,_ height:Int) {
                    textImage(value,width:236,height:height,background:nil,color:ink)
                        .draw(in:CGRect(x:2,y:y,width:236,height:height))
                }
                textImage("↖",width:108,height:119,background:nil,color:ink)
                    .draw(in:CGRect(x:14,y:785,width:112,height:120))
                escalatorGlyph(CGRect(x:132,y:802,width:87,height:86))
                textImage("西",width:140,height:140,background:rgb(0.015,0.21,0.61),color:.white)
                    .draw(in:CGRect(x:50,y:614,width:140,height:140))
                line("3·4",455,176)
                line("西3・4ホール",406,66)
                line("West Halls 3, 4",355,62)
            }
        } else if s.text == "West 3·4 up" {
            m.diffuse.contents = bitmap(width:1536,height:180) { rect in
                NSColor.white.setFill()
                rect.fill()
                let ink = rgb(0.035,0.045,0.075)
                textImage("↑",width:138,height:164,background:nil,color:ink)
                    .draw(in:CGRect(x:100,y:8,width:138,height:164))
                escalatorGlyph(CGRect(x:255,y:28,width:132,height:120))
                textImage("西",width:136,height:136,background:rgb(0.015,0.21,0.61),color:.white)
                    .draw(in:CGRect(x:454,y:22,width:136,height:136))
                textImage("3·4",width:260,height:165,background:nil,color:ink)
                    .draw(in:CGRect(x:604,y:7,width:260,height:165))
                textImage("西3・4ホール",width:440,height:84,background:nil,color:ink)
                    .draw(in:CGRect(x:932,y:92,width:440,height:84))
                textImage("West Halls 3, 4",width:440,height:78,background:nil,color:ink)
                    .draw(in:CGRect(x:932,y:10,width:440,height:78))
            }
        } else if s.text == "West 3·4 split" || s.text == "West 3·4 turn" || s.text == "West 1·2 straight" {
            m.diffuse.contents = bitmap(width:2400,height:120) { rect in
                NSColor.white.setFill()
                rect.fill()
                func group(_ x:CGFloat,_ high:Bool) {
                    let ink = rgb(0.035,0.045,0.075)
                    textImage(high ? "↖" : "↑",width:120,height:152,background:nil,color:ink)
                        .draw(in:CGRect(x:high ? x-74 : x,y:0,width:114,height:120))
                    if high { escalatorGlyph(CGRect(x:x+36,y:20,width:73,height:80)) }
                    textImage("西",width:86,height:96,background:rgb(0.015,0.21,0.61),color:.white)
                        .draw(in:CGRect(x:x+125,y:16,width:85,height:88))
                    textImage(high ? "3·4" : "1·2",width:170,height:162,background:nil,color:ink)
                        .draw(in:CGRect(x:x+215,y:0,width:165,height:120))
                    let num = high ? "3, 4" : "1, 2"
                    textImage("西"+num+"ホール",width:268,height:69,background:nil,color:ink)
                        .draw(in:CGRect(x:x+395,y:53,width:268,height:61))
                    textImage("West Halls "+num,width:268,height:64,background:nil,color:ink)
                        .draw(in:CGRect(x:x+395,y:7,width:268,height:56))
                }
                if s.text.hasSuffix("split") { group(115,true); group(1600,false) }
                else { group(870,s.text.hasSuffix("turn")) }
            }
        } else if s.text == "Day Shop" || s.text == "OPEN MART" {
            let plaza = s.text == "OPEN MART"
            if plaza { size.height = 1.14 }
            m.diffuse.contents = bitmap(width:3200,height:150) { rect in
                let ink = plaza ? rgb(0.18,0.15,0.34) : rgb(0.02,0.34,0.34)
                ink.setFill()
                rect.fill()
                let label = textImage(s.text,width:780,height:150,background:nil,
                                      color:.white,weight:.bold,tracking:5)
                let centers:[CGFloat] = plaza ? [800,2400] : [1600]
                for x in centers {
                    label.draw(in:CGRect(x:x-390,y:0,width:780,height:150))
                    rgb(1,0.75,0.28).setFill()
                    for offset:CGFloat in [-330,330] {
                        NSBezierPath(ovalIn:CGRect(x:x+offset-13,y:62,width:26,height:26)).fill()
                    }
                }
            }
        } else if s.text == "BREW" {
            m.diffuse.contents = textImage("BREW",width:810,height:120,background:rgb(0.08,0.08,0.09),
                                           color:.white,weight:.bold,tracking:5)
        } else if s.text == "サービスコーナー" || s.text == "ビジター＆ビジネスセンター" {
            let business = s.text.hasPrefix("ビジター")
            let w: CGFloat = business ? 1800 : 800
            m.diffuse.contents = bitmap(width:Int(w),height:168) { rect in
                rgb(0.97,0.97,0.94).setFill()
                rect.fill()
                let ink = rgb(0.09,0.1,0.13)
                textImage("SERVICE",width:150,height:150,background:ink,color:.white)
                    .draw(in:CGRect(x:10,y:10,width:148,height:148))
                textImage(s.text,width:Int(w)-180,height:128,background:nil,color:ink)
                    .draw(in:CGRect(x:170,y:55,width:w-180,height:116))
                let en = business ? "Visitor & Business Center" : "Service Corner"
                textImage(en,width:Int(w)-180,height:86,background:nil,color:ink)
                    .draw(in:CGRect(x:170,y:0,width:w-180,height:68))
            }
        } else if s.text == "TOKYO BIG SIGHT  •  案内所" {
            m.diffuse.contents = textImage("TOKYO BIG SIGHT",width:640,height:160,background:nil,color:.white,weight:.bold)
        } else if s.text == "案内所" || s.text == "館内案内" {
            let header = s.text == "案内所"
            m.diffuse.contents = bitmap(width: 400, height: header ? 520 : 220) { rect in
                let ink = rgb(0.09,0.11,0.18)
                (header ? rgb(0.94,0.92,0.86) : rgb(0.78,0.92,1)).setFill()
                rect.fill()
                func label(_ value: String, _ y: CGFloat, _ pt: CGFloat, _ color: NSColor) {
                    let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:pt,weight:.semibold),
                                                                .foregroundColor:color]
                    let title = value as NSString
                    title.draw(at:CGPoint(x:200-title.size(withAttributes:attrs).width/2,y:y),withAttributes:attrs)
                }
                if header {
                    ink.setFill()
                    NSBezierPath(ovalIn:CGRect(x:80,y:251,width:240,height:240)).fill()
                    label("i",246,210,.white)
                    label("案内所",146,68,ink)
                    label("Information",80,48,ink)
                    label("问讯处    안내소",28,28,ink)
                } else {
                    rgb(0.04,0.44,0.63).setFill()
                    CGRect(x:0,y:166,width:400,height:54).fill()
                    label("TOKYO BIG SIGHT",177,26,.white)
                    label("館内案内",82,44,ink)
                    label("Facility Guide",38,28,ink)
                }
            }
        } else if s.text == "会議棟" || s.text == "西展示棟" {
            size.height = 5
            m.diffuse.contents = bitmap(width: 180, height: 1000) { rect in
                rgb(0.055, 0.055, 0.07).setFill()
                rect.fill()
                rgb(0.04, 0.56, 0.66).setFill()
                CGRect(x: 0, y: 0, width: 180, height: 28).fill()
                let westHall = s.text == "西展示棟"
                let right = westHall == (s.yaw < 0)
                func line(_ value: String, _ pt: CGFloat, _ y: CGFloat) {
                    let attr: [NSAttributedString.Key: Any] = [
                        .foregroundColor: NSColor.white,
                        .font: NSFont.systemFont(ofSize: pt, weight: .medium)
                    ]
                    let width = (value as NSString).size(withAttributes: attr).width
                    (value as NSString).draw(at: CGPoint(x: (180 - width) / 2, y: y), withAttributes: attr)
                }
                NSGraphicsContext.saveGraphicsState()
                let tr = NSAffineTransform()
                tr.translateX(by:72,yBy:760)
                tr.rotate(byDegrees:-90)
                tr.concat()
                line(westHall ? "W E S T   H A L L S" : "C O N F E R E N C E   T O W E R",24,0)
                NSGraphicsContext.restoreGraphicsState()
                line(westHall ? "西" : "会",112,296)
                line(right ? "→" : "←",126,156)
                line(s.text,27,101)
                line(westHall ? "West Halls" : "Conference Tower",17,65)
            }
        } else if s.text.hasPrefix("南 "), s.text.count == 3, let number = s.text.last, number.isNumber {
            size.height = size.width
            m.diffuse.contents = bitmap(width: 512, height: 512) { rect in
                NSColor.white.setFill()
                rect.fill()
                rgb(0.02,0.48,0.13).setFill()
                NSBezierPath(roundedRect:CGRect(x:64,y:174,width:188,height:194),xRadius:32,yRadius:32).fill()
                func text(_ value:String,_ x:Int,_ y:Int,_ size:CGFloat,_ color:NSColor = .black,_ weight:NSFont.Weight = .regular) {
                    let style:[NSAttributedString.Key:Any] = [.foregroundColor:color,.font:NSFont.systemFont(ofSize:size,weight:weight)]
                    (value as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:style)
                }
                text("南",101,180,112,.white)
                text("South",102,303,42,.white,.medium)
                let digit = String(number)
                text(digit,number=="1" ? 299 : 285,128,238,.black,.medium)
                func line(_ points:[CGPoint],_ tint:NSColor,_ width:CGFloat) {
                    let p = NSBezierPath()
                    p.move(to:points[0])
                    for point in points.dropFirst() { p.line(to:point) }
                    p.lineWidth = width
                    tint.setStroke()
                    p.stroke()
                }
                func arrow(_ x:CGFloat,_ side:CGFloat) {
                    line([CGPoint(x:x+side*44,y:91),CGPoint(x:x,y:47)],.black,11)
                    line([CGPoint(x:x,y:84),CGPoint(x:x,y:43),CGPoint(x:x+side*41,y:43)],.black,10)
                }
                func person(_ x:CGFloat,_ color:NSColor,_ skirt:Bool) {
                    color.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-7,y:82,width:14,height:14)).fill()
                    NSBezierPath(roundedRect:CGRect(x:x-11,y:49,width:22,height:30),xRadius:5,yRadius:5).fill()
                    for dx:CGFloat in [-6,6] { CGRect(x:x+dx-3,y:29,width:6,height:26).fill() }
                    if skirt { line([CGPoint(x:x-15,y:50),CGPoint(x:x+15,y:50)],color,10) }
                }
                if number=="1" || number=="2" {
                    let left = s.yaw>0
                    arrow(left ? 39 : 473,left ? 1 : -1)
                    let x:CGFloat = left ? 149 : 363
                    NSColor.black.setFill()
                    CGRect(x:x-28,y:32,width:56,height:43).fill()
                    for dx:CGFloat in [-16,0,16] {
                        NSColor.white.setFill()
                        CGRect(x:x+dx-4,y:37,width:8,height:19).fill()
                        NSBezierPath(ovalIn:CGRect(x:x+dx-4,y:58,width:8,height:8)).fill()
                    }
                    text("↓↑",Int(x)-31,68,36,.black,.bold)
                    let red = rgb(0.71,0.08,0.09)
                    let cx:CGFloat = left ? 435 : 77
                    let ring = NSBezierPath(ovalIn:CGRect(x:cx-32,y:34,width:64,height:64))
                    red.setStroke()
                    ring.lineWidth = 5
                    ring.stroke()
                    line([CGPoint(x:cx-21,y:59),CGPoint(x:cx+20,y:59)],.black,7)
                    line([CGPoint(x:cx+20,y:65),CGPoint(x:cx+14,y:73),CGPoint(x:cx+17,y:82)],.black,3)
                    line([CGPoint(x:cx-23,y:89),CGPoint(x:cx+23,y:43)],red,5)
                } else {
                    arrow(39,1)
                    arrow(473,-1)
                    for side:CGFloat in [-1,1] {
                        let woman = (side<0) == (s.yaw>0)
                        let tint = woman ? rgb(0.75,0.08,0.26) : rgb(0.02,0.26,0.64)
                        let x = 256+side*114
                        person(x,tint,woman)
                        text("↑",Int(x-side*34)-12,49,32,tint,.bold)
                        text("↓",Int(x-side*34)-12,24,32,tint,.bold)
                    }
                }
            }
        } else if s.text == "飲茶テラス" || s.text == "麺" {
            size.height = 9.7
            let noodle = s.text == "麺"
            m.diffuse.contents = bitmap(width:320,height:1120) { rect in
                (noodle ? rgb(0.97,0.93,0.81) : rgb(0.07,0.05,0.05)).setFill()
                rect.fill()
                for (j,c) in s.text.enumerated() {
                    let label = String(c) as NSString
                    let attrs: [NSAttributedString.Key:Any] = [
                        .font:NSFont.systemFont(ofSize:noodle ? 268 : 166,weight:.heavy),
                        .foregroundColor:noodle ? NSColor.black : NSColor.white]
                    label.draw(at:CGPoint(x:(320-label.size(withAttributes:attrs).width)/2,
                        y:CGFloat(noodle ? 710 : 870-190*j)),withAttributes:attrs)
                }
                rgb(0.73,0.12,0.05).setFill()
                CGRect(x:0,y:0,width:320,height:noodle ? 550 : 48).fill()
            }
        } else if s.text == "PLAZA COFFEE" {
            size.height = 0.97
            m.diffuse.contents = textImage(s.text,width:1240,height:194,background:nil,
                                           color:rgb(1,0.91,0.73),weight:.bold)
        } else if s.text == "DIM SUM TERRACE" {
            size.height = size.width*0.102
            m.diffuse.contents = textImage(s.text,width:1600,height:190,background:rgb(0.09,0.045,0.03),
                                           color:rgb(1,0.62,0.22),weight:.bold)
        } else if s.text == "Pocket Mart" || s.text == "GALLERY CAFÉ" || s.text.contains("Harbor Kitchen") || s.text.contains("Market Diner") || s.text.contains("Curry & Curry") {
            size.height = 0.83
            let color = s.text == "Pocket Mart" ? rgb(0.59,0.21,0.06) : s.text == "GALLERY CAFÉ" ? rgb(1,0.27,0.13) : rgb(1,0.92,0.78)
            m.diffuse.contents = textImage(s.text,width:s.text == "Pocket Mart" ? 960 : 1536,height:200,
                                           background:nil,color:color,weight:.bold)
        } else if s.text == "Atrium column West" {
            m.diffuse.contents = bitmap(width:512,height:768) { rect in
                rgb(0.045,0.20,0.54).setFill()
                rect.fill()
                for (text,y,pt) in [("West",581,87),("西",274,277),("西展示棟",139,68),("West Halls",74,53)] {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:CGFloat(pt),weight:.medium),.foregroundColor:NSColor.white]
                    let label = text as NSString
                    label.draw(at:CGPoint(x:(512-label.size(withAttributes:attrs).width)/2,y:CGFloat(y)),withAttributes:attrs)
                }
            }
        } else if s.text == "Atrium arrival directory" {
            m.diffuse.contents = bitmap(width:2000,height:440) { rect in
                rgb(0.97,0.96,0.93).setFill()
                rect.fill()
                let ink = rgb(0.06,0.075,0.1)
                func label(_ title:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
                    (title as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:pt,weight:.medium),.foregroundColor:color])
                }
                label("↓",42,23,210,ink)
                label("出口",264,132,86,ink)
                label("Exit",273,57,57,ink)
                for (i,jp,en,color) in [(0,"東","East Halls",rgb(0.77,0.15,0.22)),
                                        (1,"会","Conference Tower",rgb(0.82,0.47,0.03)),
                                        (2,"南","South Halls",rgb(0.04,0.43,0.21))] {
                    let y = CGFloat(307-i*128)
                    color.setFill()
                    NSBezierPath(roundedRect:CGRect(x:846,y:y,width:106,height:106),xRadius:12,yRadius:12).fill()
                    label(jp,861,y+5,77,.white)
                    label(["東展示棟","会議棟","南展示棟"][i],975,y+40,56,ink)
                    label(en,978,y-1,40,ink)
                }
                label("2F",1510,245,100,ink)
                label("↗",1714,148,238,ink)
                label("エスカレーター",1492,77,57,ink)
                label("Escalator",1498,24,44,ink)
            }
        } else if s.text == "Atrium exit arrow" {
            m.diffuse.contents = bitmap(width:180,height:325) { rect in
                NSColor.white.setFill()
                rect.fill()
                let green = rgb(0.03,0.45,0.24)
                green.setFill()
                CGRect(x:14,y:26,width:152,height:142).fill()
                for (word,y,ink) in [("↑",160,green),("出口",63,NSColor.white)] {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:y>100 ? 129 : 62,weight:.bold),.foregroundColor:ink]
                    let text = word as NSString
                    text.draw(at:CGPoint(x:(180-text.size(withAttributes:attrs).width)/2,y:CGFloat(y)),withAttributes:attrs)
                }
            }
        } else if s.text.hasPrefix("West stair blade "), let number = s.text.last {
            m.diffuse.contents = bitmap(width:420,height:1200) { rect in
                rgb(0.038,0.036,0.043).setFill()
                rect.fill()
                rgb(0.05,0.19,0.53).setFill()
                NSBezierPath(roundedRect:CGRect(x:35,y:990,width:104,height:121),xRadius:10,yRadius:10).fill()
                func line(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat) {
                    (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:size,weight:.regular),.foregroundColor:NSColor.white])
                }
                line("West",52,1063,28)
                line("西",55,993,62)
                line(String(number),165,805,303)
                line("西\(number)ホール",41,729,51)
                line("West Hall \(number)",42,677,47)
                line("西\(number)号厅   서 \(number)홀",43,632,32)
            }
        } else if s.text == "Atrium West Halls" {
            size.height = 2.8
            m.diffuse.contents = bitmap(width:512,height:816) { rect in
                rgb(0.97,0.96,0.93).setFill()
                rect.fill()
                rgb(0.06,0.21,0.62).setFill()
                NSBezierPath(roundedRect:CGRect(x:112,y:382,width:288,height:340),xRadius:30,yRadius:30).fill()
                for (text,y,pt) in [("West",592,84),("西",392,180),("西展示棟",233,82),("West Halls",151,68),("西展览馆   서 전시장",65,42)] {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:CGFloat(pt)),
                        .foregroundColor:y>300 ? NSColor.white : NSColor.darkGray]
                    let label = text as NSString
                    label.draw(at:CGPoint(x:(512-label.size(withAttributes:attrs).width)/2,y:CGFloat(y)),withAttributes:attrs)
                }
            }
        } else if s.text.hasPrefix("Hall event ") {
            let name = String(s.text.dropFirst("Hall event ".count))
            let short = (s.height ?? 0)<1
            m.diffuse.contents = bitmap(width:736,height:short ? 256 : 736) { rect in
                let accent:NSColor, jp:String
                switch name {
                case "Design Market": (accent,jp) = (rgb(0.04,0.48,0.49),"デザインマーケット")
                case "Bay Studio": (accent,jp) = (rgb(0.08,0.36,0.57),"ベイスタジオ")
                case "Travel Fair": (accent,jp) = (rgb(0.14,0.31,0.52),"旅のフェア")
                default: (accent,jp) = (rgb(0.39,0.49,0.13),"庭と暮らし展")
                }
                accent.setFill()
                rect.fill()
                for i in 0..<6 {
                    NSColor.white.withAlphaComponent(0.115).setFill()
                    NSBezierPath(ovalIn:CGRect(x:238+i*67,y: -212+i*46,width:440,height:440)).fill()
                }
                func line(_ str:String,_ y:CGFloat,_ pt:CGFloat) {
                    (str as NSString).draw(at:CGPoint(x:38,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:pt,weight:.bold),.foregroundColor:NSColor.white])
                }
                if short {
                    line(name,97,88)
                    line(jp,38,39)
                } else {
                    line("TOKYO BIG SIGHT",644,36)
                    let words = name.components(separatedBy:" ")
                    line(words[0],440,117)
                    line(words[1],318,117)
                    NSColor.white.setFill()
                    CGRect(x:42,y:292,width:648,height:5).fill()
                    line(jp,199,60)
                }
            }
        } else if s.text.hasPrefix("Atrium West "), let number = s.text.last {
            let lower = number == "1" || number == "2"
            m.diffuse.contents = bitmap(width:600,height:lower ? 1435 : 780) { rect in
                rgb(0.047,0.048,0.059).setFill()
                rect.fill()
                let y = rect.height
                let left = s.text.contains(" L")
                if !lower {
                    // Keep the number above the 1.84 × 0.64 m insert.
                    let tx = NSAffineTransform()
                    tx.translateX(by:72,yBy:y*0.29)
                    tx.scaleX(by:0.76,yBy:0.71)
                    tx.concat()
                }
                let shift:CGFloat = left ? 0 : 316
                rgb(0.04,0.2,0.79).setFill()
                NSBezierPath(roundedRect:CGRect(x:54+shift,y:y-291,width:177,height:182),xRadius:18,yRadius:18).fill()
                func label(_ text:String, _ x:CGFloat, _ top:CGFloat, _ pt:CGFloat) {
                    (text as NSString).draw(at:CGPoint(x:x,y:y-top),withAttributes:[
                        .font:NSFont.systemFont(ofSize:pt,weight:.regular),.foregroundColor:NSColor.white])
                }
                label("West",88+shift,176,47)
                label("西",97+shift,280,92)
                label(String(number),left ? 270 : 35,481,402)
                label("西\(number)ホール",73,581,70)
                label("West Hall \(number)",76,654,62)
                label("西\(number)号厅 / 서 \(number)홀",78,712,42)
            }
        } else if s.text.hasPrefix("Galleria 東"), let digit = s.text.last {
            m.diffuse.contents = bitmap(width:600,height:1988) { rect in
                rgb(0.058,0.062,0.074).setFill()
                rect.fill()
                func text(_ value:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ weight:NSFont.Weight = .regular) {
                    (value as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .foregroundColor:NSColor.white,.font:NSFont.systemFont(ofSize:pt,weight:weight)])
                }
                func badge(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat) {
                    rgb(0.77,0.055,0.092).setFill()
                    NSBezierPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),xRadius:20,yRadius:20).fill()
                }
                badge(52,481,189,185)
                text("East",106,605,38)
                text("東",87,474,120,.medium)
                text(String(digit),268,302,400,.medium)
                text("東\(digit)ホール",190,224,70,.medium)
                text("East Hall \(digit)",177,148,68,.medium)
                text("东\(digit)号厅 / 東\(digit)號館 / 동 \(digit)홀",47,75,37)
                badge(298,1815,239,105)
                text("東  East",320,1834,51,.medium)
                text(String(digit),314,1385,366,.regular)
                text("↓",48,1414,264,.medium)
            }
        } else if s.text.hasPrefix("東"), s.text.contains("  East "), let hall = hallSign(s.text) {
            size.height = 1.27
            m.diffuse.contents = textImage(hall.caption,width:1440,height:304,background:rgb(0.045,0.045,0.05),color:.white)
        } else if let hall = hallSign(s.text) {
            let w = s.width < 3 ? CGFloat(s.width) : max(CGFloat(s.width) * 0.3, 1.9)
            lift = w * 0.625 - size.height / 2
            size = CGSize(width: w, height: w * 1.25)
            m.diffuse.contents = hallSignImage(hall)
        } else if s.text == "会議サポートセンター" {
            m.diffuse.contents = bitmap(width: 1600, height: 320) { rect in
                rgb(0.97,0.96,0.91).setFill()
                rect.fill()
                for (line, baseline, points) in [(s.text, 188, 104), ("Conference Support Center", 80, 90),
                                                ("会议服务中心  /  會議服務中心  /  회의 지원 센터", 10, 52)] {
                    let attrs: [NSAttributedString.Key:Any] = [.foregroundColor: NSColor.black,
                        .font: NSFont.systemFont(ofSize: CGFloat(points), weight: .medium)]
                    let text = line as NSString
                    text.draw(at: CGPoint(x: (1600-text.size(withAttributes: attrs).width)/2, y: CGFloat(baseline)), withAttributes: attrs)
                }
            }
        } else if s.text.hasPrefix("東展示棟  East Halls · 西展示棟") {
            let compact = s.width<8
            m.diffuse.contents = bitmap(width:compact ? 1440 : 3584,height:300) { rect in
                rgb(0.92,0.915,0.895).setFill()
                rect.fill()
                func text(_ string:String,_ x:Int,_ y:Int,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight) {
                    (string as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .foregroundColor:color,.font:NSFont.systemFont(ofSize:size,weight:weight)])
                }
                let ink = rgb(0.1,0.11,0.15)
                // The white fascia spans all four door pairs. The clear
                // middle section sits behind the canopy's central posts.
                if compact {
                    text("↑",16,62,143,ink,.medium)
                    for (x,jp,en,mark,tint) in [(162,"東展示棟","East Halls","東",rgb(0.69,0.1,0.2)),
                                                (533,"西展示棟","West Halls","西",rgb(0.04,0.18,0.45)),
                                                (913,"会議棟","Conference Tower","会議",rgb(0.47,0.43,0.41))] {
                        tint.setFill()
                        NSBezierPath(roundedRect:CGRect(x:x,y:86,width:118,height:132),xRadius:17,yRadius:17).fill()
                        text(mark,x+16,mark.count==1 ? 101 : 120,mark.count==1 ? 78 : 42,.white,.medium)
                        text(jp,x+131,151,47,ink,.semibold)
                        text(en,x+131,96,39,ink,.regular)
                    }
                    return
                }
                text("↑",74,44,177,ink,.medium)
                for (x,jp,en,metres,letter,caption,tint) in [
                    (259,"東展示棟","East Halls","290m","東","East",rgb(0.69,0.1,0.2)),
                    (2315,"西展示棟","West Halls","130m","西","West",rgb(0.04,0.18,0.45)),
                    (2820,"会議棟","Conference Tower","40m","会議","Conference",rgb(0.47,0.43,0.41))] {
                    tint.setFill()
                    NSBezierPath(roundedRect:CGRect(x:x,y:62,width:148,height:176),xRadius:24,yRadius:24).fill()
                    let conference = letter.count>1
                    text(caption,x+(conference ? 7 : 35),182,conference ? 21 : 30,.white,.medium)
                    text(letter,x+(conference ? 9 : 29),78,conference ? 65 : 92,.white,.medium)
                    text(jp,x+166,169,54,ink,.semibold)
                    text(en,x+166,106,51,ink,.regular)
                    text(metres,x+166,56,38,ink,.regular)
                }
            }
        } else if s.text == "West room clock" {
            m.diffuse.contents = bitmap(width:256,height:256) { rect in
                NSColor.black.setFill()
                NSBezierPath(ovalIn:rect).fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn:rect.insetBy(dx:9,dy:9)).fill()
                NSColor.black.setStroke()
                func hand(_ hour:CGFloat,_ start:CGFloat,_ end:CGFloat,_ width:CGFloat) {
                    let a = hour*CGFloat.pi/6
                    let path = NSBezierPath()
                    path.lineWidth = width
                    path.move(to:CGPoint(x:128+start*sin(a),y:128+start*cos(a)))
                    path.line(to:CGPoint(x:128+end*sin(a),y:128+end*cos(a)))
                    path.stroke()
                }
                for i in 0..<12 { hand(CGFloat(i),96,110,5) }
                hand(10.16,-6,61,9)
                hand(2,-9,88,6)
            }
        } else if s.text == "South office clock" {
            m.diffuse.contents = bitmap(width:256,height:256) { rect in
                NSColor.gray.setFill()
                NSBezierPath(ovalIn:rect).fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn:rect.insetBy(dx:9,dy:9)).fill()
                NSColor.black.setStroke()
                func stroke(_ hour:CGFloat,_ inner:CGFloat,_ outer:CGFloat,_ width:CGFloat) {
                    let a = hour*CGFloat.pi/6
                    let line = NSBezierPath()
                    line.move(to:CGPoint(x:128+inner*sin(a),y:128+inner*cos(a)))
                    line.line(to:CGPoint(x:128+outer*sin(a),y:128+outer*cos(a)))
                    line.lineWidth = width
                    line.stroke()
                }
                for i in 0..<60 { stroke(CGFloat(i)/5,i%5==0 ? 93 : 105,112,i%5==0 ? 4 : 2) }
                stroke(10.17,-8,68,8)
                stroke(2,-10,92,5)
            }
        } else if s.text.hasPrefix("南 SOUTH ") {
            size.height = 1.52
            m.diffuse.contents = bitmap(width:1140,height:608) { _ in
                rgb(0.02,0.43,0.16).setFill()
                NSBezierPath(roundedRect:CGRect(x:143,y:63,width:304,height:304),xRadius:39,yRadius:39).fill()
                for (line,x,y,pt) in [("South",209,277,61),("南",193,75,198),(String(s.text.suffix(1)),490,0,523)] {
                    (line as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:CGFloat(pt),weight:.bold),.foregroundColor:NSColor.white])
                }
            }
        } else if s.text == "案内所  Information" {
            m.diffuse.contents = bitmap(width:1150,height:349) { rect in
                NSColor.white.setFill()
                rect.fill()
                NSColor.black.setFill()
                NSBezierPath(ovalIn:CGRect(x:26,y:26,width:297,height:297)).fill()
                for (t,x,y,h) in [("i",137,2,272),("案内所",366,207,98),("Information",367,102,89),
                                   ("问讯处   諮詢處   안내소",369,27,48)] {
                    (t as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:CGFloat(h),weight:.bold),
                        .foregroundColor:x<300 ? NSColor.white : NSColor.black])
                }
            }
        } else if s.text == "South site directory" || s.text == "South level directory" {
            m.diffuse.contents = southGuide(level:s.text == "South level directory")
        } else if s.text == "Bay noodles menu" || s.text == "Bay burgers menu" {
            m.diffuse.contents = bayMenu(burger:s.text == "Bay burgers menu")
        } else if s.text.hasPrefix("Noodle Bay ") || s.text.hasPrefix("Pier Burger ") || s.text.hasPrefix("BAY KITCHEN ") {
            m.diffuse.contents = textImage(s.text,width:1600,height:200,background:nil,color:.white,weight:.bold)
        } else if s.text == "South reception directions" {
            m.diffuse.contents = bitmap(width:3072,height:180) { rect in
                NSColor.white.setFill()
                rect.fill()
                for (i,jp,en,arrow) in [(0,"南 3・4","South Halls 3, 4","←"),(1,"エスカレーター","Escalators","←"),
                                       (2,"南 1・2","South Halls 1, 2","↑"),(3,"駐車場","Parking","↑")] {
                    let x = 768*i
                    let color = i.isMultiple(of:2) ? rgb(0.01,0.42,0.17) : NSColor.black
                    for (t,dx,y,h) in [(arrow,40,1,144),(jp,237,75,69),(en,240,18,43)] {
                        (t as NSString).draw(at:CGPoint(x:x+dx,y:y),withAttributes:[
                            .font:NSFont.systemFont(ofSize:CGFloat(h),weight:.semibold),.foregroundColor:color])
                    }
                    NSColor.gray.setFill()
                    CGRect(x:x,y:0,width:3,height:180).fill()
                }
            }
        } else if s.text.hasPrefix("Bus ") {
            m.diffuse.contents = bitmap(width:384,height:384) { rect in
                rgb(0.025,0.29,0.31).setFill()
                rect.fill()
                for (value,y,pt) in [(String(s.text.dropFirst(4)),82,224),("バス  BUS",16,45)] {
                    let attr:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:CGFloat(pt),weight:.bold),
                                                             .foregroundColor:NSColor.white]
                    let label = value as NSString
                    label.draw(at:CGPoint(x:(384-label.size(withAttributes:attr).width)/2,y:CGFloat(y)),withAttributes:attr)
                }
            }
        } else if s.text == "南" {
            m.diffuse.contents = textImage("南",width:384,height:320,background:rgb(0.02,0.44,0.18),color:.white,weight:.bold)
        } else if s.text == "南展示棟  South Halls  190m" {
            size.height = 0.63
            m.writesToDepthBuffer = false
            m.blendMode = .alpha
            m.diffuse.contents = bitmap(width:1400,height:315) { rect in
                rgb(0.29,0.30,0.28,0.32).setFill()
                rect.fill(using:.copy)
                rgb(0.23,0.25,0.24,0.65).setStroke()
                NSBezierPath(rect:rect.insetBy(dx:1,dy:1)).stroke()
                rgb(0.14,0.15,0.14,0.42).setFill()
                CGRect(x:0,y:0,width:275,height:315).fill()
                rgb(0.02,0.45,0.12).setFill()
                NSBezierPath(roundedRect:CGRect(x:316,y:44,width:226,height:226),xRadius:30,yRadius:30).fill()
                for (line,x,y,pt) in [("↑",32,12,230),("South",362,199,46),("南",360,48,136),
                                      ("南展示棟",586,169,88),("South Halls",586,83,77),("190m",586,22,46)] {
                    (line as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.systemFont(ofSize:CGFloat(pt),weight:.medium),.foregroundColor:NSColor.white])
                }
            }
        } else if s.text == "東京ビッグサイト" {
            size.height = 1.02
            m.diffuse.contents = textImage(s.text, width: 1024, height: 210, background: nil,
                                           color: rgb(0.05,0.07,0.12), weight: .bold)
        } else {
            // Preserve type proportions on long, shallow directional signs.
            let pixels = s.height.map { min(2560,max(256,Int(256*s.width/max(0.1,$0)))) } ?? 1280
            m.diffuse.contents = textImage(s.text, width: pixels, height: 256, background: rgb(0.07, 0.07, 0.08),
                                           color: .white)
        }
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        m.diffuse.intensity = 0.85
        if let height = s.height {
            size = CGSize(width:CGFloat(s.width),height:CGFloat(height))
            lift = 0
        }
        let plane:SCNGeometry
        if s.text == "Atrium column West" {
            // Width is the developed length of the vinyl on a 1.1 m pier.
            let radius:CGFloat = 0.559
            var vertices:[SCNVector3] = [], uv:[CGPoint] = [], indices:[Int32] = []
            for i in 0...32 {
                let t = CGFloat(i)/32
                let theta = (t-0.5)*size.width/radius
                for row:CGFloat in [0,1] {
                    vertices.append(SCNVector3(radius*sin(theta),(row-0.5)*size.height,radius*cos(theta)))
                    uv.append(CGPoint(x:t,y:1-row))
                }
                if i>0 {
                    let j = Int32(i*2)
                    indices += [j-2,j,j-1,j-1,j,j+1]
                }
            }
            plane = SCNGeometry(sources:[SCNGeometrySource(vertices:vertices),SCNGeometrySource(textureCoordinates:uv)],
                                elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
            plane.name = s.text
        } else {
            plane = SCNPlane(width:size.width,height:size.height)
        }
        plane.materials = [m]
        let node = SCNNode(geometry: plane)
        node.position = SCNVector3(CGFloat(s.pos.x), CGFloat(s.pos.y) + lift, CGFloat(s.pos.z))
        node.eulerAngles.x = CGFloat(s.pitch)
        node.eulerAngles.y = CGFloat(s.yaw)
        node.castsShadow = false
        return node
    }

    private static func pbr(_ color: NSColor, roughness: CGFloat, metalness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = roughness
        m.metalness.contents = metalness
        return m
    }

    private static func addElevatorNodes(_ world: World, to root: SCNNode) {
        let steel = pbr(rgb(0.62, 0.63, 0.65), roughness: 0.3, metalness: 0.9)
        let lamp = SCNMaterial()
        lamp.lightingModel = .constant
        lamp.diffuse.contents = NSColor.white
        for (i, e) in world.elevators.enumerated() {
            let car = SCNNode()
            car.name = "elevator-\(i)"
            let floor = SCNBox(width: 8.4, height: 0.22, length: 8.4, chamferRadius: 0)
            floor.materials = [pbr(rgb(0.25, 0.26, 0.28), roughness: 0.6, metalness: 0.2)]
            let floorNode = SCNNode(geometry: floor)
            floorNode.position.y = -0.1
            let ceiling = SCNBox(width: 8.4, height: 0.2, length: 8.4, chamferRadius: 0)
            ceiling.materials = [steel]
            let ceilingNode = SCNNode(geometry: ceiling)
            ceilingNode.position.y = 3.3
            let panel = SCNBox(width: 5, height: 0.05, length: 5, chamferRadius: 0)
            panel.materials = [lamp]
            let panelNode = SCNNode(geometry: panel)
            panelNode.position.y = 3.17
            let railing = SCNBox(width: 0.08, height: 0.08, length: 7.6, chamferRadius: 0)
            railing.materials = [steel]
            let railNode = SCNNode(geometry: railing)
            railNode.position = SCNVector3(-3.9, 1, 0)
            if e.reverseUpperDoor {
                railNode.eulerAngles.y = .pi/2
                railNode.position = SCNVector3(0,1,-3.9)
            }
            [floorNode, ceilingNode, panelNode, railNode].forEach { car.addChildNode($0) }
            if e.bankNumber != nil || e.compactDoors {
                // X and Z are in car-local units, Y is in metres.
                let lining = pbr(rgb(0.69,0.66,0.59),roughness:0.46,metalness:0.19)
                let seam = pbr(rgb(0.12,0.13,0.14),roughness:0.45,metalness:0.4)
                let mirror = pbr(rgb(0.38,0.46,0.51),roughness:0.09,metalness:0.87)
                func trim(_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,_ w:CGFloat,_ h:CGFloat,_ l:CGFloat,_ mat:SCNMaterial) {
                    let piece = SCNBox(width:w,height:h,length:l,chamferRadius:0)
                    piece.materials = [mat]
                    let node = SCNNode(geometry:piece)
                    node.position = SCNVector3(x,y,z)
                    car.addChildNode(node)
                }
                ceilingNode.position.y = 2.79
                panelNode.position.y = 2.66
                trim(-4.18,1.36,0,0.11,2.72,8.42,lining)
                trim(-4.10,1.79,0,0.08,1.36,5.54,steel)
                trim(-4.04,1.79,0,0.06,1.27,5.31,mirror)
                trim(-4.08,0.1,0,0.1,0.2,8.34,seam)
                for side:CGFloat in [-1,1] {
                    trim(0,1.36,side*4.18,8.41,2.72,0.11,lining)
                    trim(0,0.1,side*4.08,8.41,0.2,0.12,seam)
                    trim(0,1,side*3.86,7.75,0.07,0.16,steel)
                    trim(3.21,1.26,side*4.08,0.94,1.67,0.1,steel)
                    for j in 0..<5 {
                        trim(3.21,0.92+CGFloat(j)*0.134,side*4,0.25,0.073,0.06,seam)
                    }
                    for u:CGFloat in [-2.78,0,2.78] {
                        trim(u,1.41,side*4.108,0.028,2.41,0.028,seam)
                    }
                }
            }
            car.eulerAngles.y = CGFloat(e.cabinYaw)
            car.position = SCNVector3(e.center.x, e.y, e.center.y)
            car.scale = SCNVector3(CGFloat(e.half / 4.5), e.shipTerminal ? 0.87 : 1, CGFloat(e.half / 4.5))
            root.addChildNode(car)
            for (j, stop) in e.stops.enumerated() {
                let door = SCNBox(width: 0.12, height: e.compactDoors ? 2.13 : 3, length: e.compactDoors ? 1.56 : CGFloat(min(3.4, e.half * 2)), chamferRadius: 0)
                door.materials = [steel]
                let node = SCNNode(geometry: door)
                node.name = "elevator-\(i)-door-\(j)"
                node.eulerAngles.y = CGFloat(e.cabinYaw)
                let landing = e.landingDoor(j)
                node.position = SCNVector3(landing.x,stop+(e.compactDoors ? 1.065 : 1.5),landing.y)
                if e.bankNumber != nil || e.compactDoors {
                    let joint = SCNBox(width:0.015,height:e.compactDoors ? 2.13 : 2.44,length:0.018,chamferRadius:0)
                    joint.materials = [pbr(rgb(0.15,0.15,0.16),roughness:0.7,metalness:0.2)]
                    let center = SCNNode(geometry:joint)
                    center.position = SCNVector3(0.063,e.compactDoors ? 0 : -0.28,0)
                    node.addChildNode(center)
                }
                node.isHidden = e.barrierOpen(j)
                root.addChildNode(node)
            }
        }
    }

    static func syncElevators(_ world: World, root: SCNNode) {
        for (i, e) in world.elevators.enumerated() {
            root.childNode(withName: "elevator-\(i)", recursively: false)?.position.y = CGFloat(e.y)
            for j in e.stops.indices {
                root.childNode(withName: "elevator-\(i)-door-\(j)", recursively: false)?.isHidden = e.barrierOpen(j)
            }
        }
    }

    private static func sawSculpture() -> SCNNode {
        let blade = SCNBox(width: 0.25, height: 15, length: 4.2, chamferRadius: 0)
        blade.materials = [pbr(rgb(0.8, 0.81, 0.82), roughness: 0.25, metalness: 1)]
        let node = SCNNode(geometry: blade)
        node.position = SCNVector3(-37, 6.4, -133.5)
        node.eulerAngles.x = 0.42
        let handle = SCNBox(width: 1.3, height: 4.6, length: 5.6, chamferRadius: 0.5)
        handle.materials = [pbr(rgb(0.8, 0.08, 0.06), roughness: 0.35, metalness: 0)]
        let handleNode = SCNNode(geometry: handle)
        handleNode.position = SCNVector3(0, 9.6, 0)
        node.addChildNode(handleNode)
        return node
    }

    private static func treeNodes(_ trees: [P2],scale:CGFloat = 1) -> SCNNode {
        // Reuse three branch networks and rotate each planting. Clusters of
        // two-sided leaves keep gaps between boughs at pedestrian eye height.
        func tree(_ variant:Int) -> SCNNode {
            let root = SCNNode()
            let trunk = SCNCylinder(radius:0.18,height:3.4)
            trunk.radialSegmentCount = 8
            let bark = pbr(rgb(0.31,0.24,0.17),roughness:0.95,metalness:0)
            bark.isDoubleSided = true
            trunk.materials = [bark]
            let base = SCNNode(geometry:trunk)
            base.position.y = 1.7
            root.addChildNode(base)
            let branch = MeshBuilder(), leaves = [MeshBuilder(),MeshBuilder()]
            for j in 0..<19 {
                let a = Float(j)*2.4+Float(variant)*0.94
                let axis = V3(cos(a),0,sin(a))
                let r = (1.45+0.19*sin(3.3*a))*(j>13 ? 0.5 : 1)
                let p = V3(0,1.96+Float(j)*0.065,0)
                let elbow = V3(0,3.15+Float(j)*0.123,0)+axis*0.52
                let end = axis*r+V3(0,3.52+Float(j)*0.176,0)
                branch.beam(p,elbow,width:0.12,height:0.26)
                branch.beam(elbow,end,width:0.063,height:0.12)
                for k in 0..<112 {
                    let angle = Float(k)*2.4+a
                    let up = Float(k)/56-1
                    let radius = sqrt(max(0,1-up*up))*(0.79+0.25*sin(14.3*angle))
                    let q = end+V3(radius*cos(angle),up*1.18,radius*sin(angle))
                    let side = V3(-sin(angle),0.3*cos(5*angle),cos(angle))*0.19
                    let tip = V3(cos(angle),0.83*sin(6.7*angle),sin(angle))*0.27
                    leaves[(k+j)%3==0 ? 1 : 0].quad(q-tip,q+side,q+tip,q-side)
                }
            }
            for (mesh,material) in [(branch,bark),(leaves[0],pbr(rgb(0.19,0.34,0.12),roughness:1,metalness:0)),
                                   (leaves[1],pbr(rgb(0.34,0.46,0.16),roughness:1,metalness:0))] {
                material.isDoubleSided = true
                let geometry = mesh.geometry()
                geometry.materials = [material]
                root.addChildNode(SCNNode(geometry:geometry))
            }
            return root
        }
        let templates = (0..<3).map(tree)
        let group = SCNNode()
        for (i, t) in trees.enumerated() {
            let node = templates[i%3].clone()
            node.eulerAngles.y = CGFloat(i)*2.4
            let s = scale*(0.8 + CGFloat((i * 37) % 10) / 20)
            node.scale = SCNVector3(s, s, s)
            node.position = SCNVector3(t.x, 0, t.y)
            group.addChildNode(node)
        }
        return group
    }
}
