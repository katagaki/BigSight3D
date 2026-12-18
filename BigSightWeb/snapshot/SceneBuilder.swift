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
    static let entranceBounds = CGRect(x:-114,y:-240,width:178,height:296)
    static let sunAngles = SCNVector3(-0.59,0.645,0)

    static let streetBounds = CGRect(x:-130,y:-252,width:185,height:249)
    // Integrate blocked skylight over a cosine-weighted hemisphere. A
    // single nonzero-winding fill per direction counts overlapping parts
    // only once, even through several boards and the steel frame.
    static func furnitureShade(_ context: CGContext, boxes: [PrismItem], deck: CGFloat) {
        let pieces = boxes.compactMap { box -> (CGRect, CGFloat, CGFloat)? in
            let low = max(0,CGFloat(box.y0)-deck)
            let high = min(1.5,CGFloat(box.y1)-deck)
            guard high > low, box.pts.count == 4 else { return nil }
            let a = box.pts[0], b = box.pts[2]
            return (CGRect(x:CGFloat(a.x),y:CGFloat(a.y),width:CGFloat(b.x-a.x),
                           height:CGFloat(b.y-a.y)).standardized,low,high)
        }
        guard !pieces.isEmpty else { return }
        context.saveGState()
        context.setShouldAntialias(true)
        context.setFillColor(NSColor.black.cgColor)
        context.setAlpha(0.016)
        for i in 0..<64 {
            let t = (CGFloat(i)+0.5)/64
            let angle = CGFloat(i)*2.39996323
            let slope = sqrt(t/(1-t))
            let dx = slope*cos(angle), dz = slope*sin(angle)
            context.beginPath()
            for (base,low,high) in pieces {
                // Clip long grazing projections to the local neighbourhood.
                let top = min(high,2.4/slope)
                if top <= low { continue }
                let a = base.offsetBy(dx:low*dx,dy:low*dz)
                let b = base.offsetBy(dx:top*dx,dy:top*dz)
                // Trace both visible halves of the swept rectangle in
                // the same winding regardless of the direction of light.
                let left = dx < 0 ? b : a, right = dx < 0 ? a : b
                let near = dz < 0 ? b : a, far = dz < 0 ? a : b
                context.move(to:CGPoint(x:left.minX,y:left.minY))
                context.addLine(to:CGPoint(x:near.minX,y:near.minY))
                context.addLine(to:CGPoint(x:near.maxX,y:near.minY))
                context.addLine(to:CGPoint(x:right.maxX,y:right.minY))
                context.addLine(to:CGPoint(x:right.maxX,y:right.maxY))
                context.addLine(to:CGPoint(x:far.maxX,y:far.maxY))
                context.addLine(to:CGPoint(x:far.minX,y:far.maxY))
                context.addLine(to:CGPoint(x:left.minX,y:left.maxY))
                context.closePath()
            }
            context.fillPath()
        }
        context.restoreGState()
    }

    static func deckShade(_ meshes:[MeshBuilder],bounds b:CGRect,height:CGFloat,scale:CGFloat,
                          wellEdges:[(V3,V3,V3,V3)] = [], feet:[P2] = [], furniture:[PrismItem] = [], cloth:MeshBuilder? = nil) -> NSImage {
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
            furnitureShade(context,boxes:furniture,deck:height)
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

    // The lowered sails act as broad light sources. Average the projected
    // framing over the spread of the transmitted light, leaving a small
    // directional component from the clear side strips. Use a summed area
    // table so the cost is independent of the blur radius.
    private static func diffuseGalleria(_ projection:NSImage) -> NSImage {
        guard let rep = projection.representations.first as? NSBitmapImageRep,
              rep.samplesPerPixel==4, rep.bitsPerSample==8, let data = rep.bitmapData else { return projection }
        let w = rep.pixelsWide, h = rep.pixelsHigh, stride = w+1
        // The fabric scatters the truss shadows across several tiles.
        // Preserve a faint direct component and the separate curb contact.
        let radius = Int(1.65*CGFloat(w)/galleriaBounds.width)
        var sum = [Int](repeating:0,count:stride*(h+1))
        for y in 0..<h {
            var row = 0
            for x in 0..<w {
                row += Int(data[y*rep.bytesPerRow+4*x+1])
                sum[(y+1)*stride+x+1] = sum[y*stride+x+1]+row
            }
        }
        for y in 0..<h {
            let lo = max(0,y-radius), hi = min(h,y+radius+1)
            for x in 0..<w {
                let a = max(0,x-radius), b = min(w,x+radius+1)
                let total = sum[hi*stride+b]-sum[lo*stride+b]-sum[hi*stride+a]+sum[lo*stride+a]
                let mean = Float(total)/Float((hi-lo)*(b-a))
                let i = y*rep.bytesPerRow+x*4
                let direct = Float(data[i+1])
                let level = 218+0.15*(mean-208)+0.028*(direct-mean)
                data[i] = UInt8(level)
                data[i+1] = UInt8(level+1)
                data[i+2] = UInt8(level+4)
            }
        }
        return projection
    }

    // A broad polished-stone highlight follows the reflected sightline
    // to the end glass and clerestories. Fade the rail contact shadow at
    // the five breaks in the moving walks.
    private static func galleriaPolish(_ m:SCNMaterial, runs:[(Float,Float)]) {
        let distances = runs.map { a,b in
            "endDistance = max(endDistance,min(p.x-(\(a)),(\(b))-p.x));"
        }.joined(separator:"\n")
        m.shaderModifiers = [.surface:"""
        #pragma body
        float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
        if (p.x>264.0 && p.x<490.0 && p.z> -8.0 && p.z<1.0 && p.y>5.65 && p.y<5.7) {
            float3 r = normalize(p-scn_frame.inverseViewTransform[3].xyz);
            r.y = -r.y;
            float endDistance = -1000.0;
            \(distances)
            float lane = smoothstep(-0.15,0.65,endDistance);
            float curb = abs(abs(p.z+3.825)-1.61);
            float occlusion = lane*(0.21*exp(-curb*6.0)+0.075*exp(-curb*1.85));
            _surface.diffuse.rgb *= 1.0-occlusion;
            float reach = (r.x>0.0 ? 540.33-p.x : p.x-242.2)/max(abs(r.x),0.02);
            float2 endHit = p.zy+reach*r.zy;
            float2 offset = (endHit-float2(-3.8,13.5))/(float2(6.0,7.0)+0.033*reach);
            float endLight = exp(-dot(offset,offset));
            float side = r.z>0.0 ? 13.12 : -20.72;
            float t = abs(side-p.z)/max(0.001,abs(r.z));
            float glass = smoothstep(9.9,13.0,p.y+t*r.y)*(1.0-smoothstep(18.6,22.0,p.y+t*r.y));
            glass *= 1.0-smoothstep(reach-4.0,reach+4.0,t);
            float across = p.x+t*r.x;
            // Fine mullion reflections merge on rough stone at grazing angles.
            float posts = 0.76-0.14*cos((across-391.0)*2.722)*exp(-0.025*t);
            float sheen = pow(1.0-clamp(r.y,0.0,1.0),4.0);
            // A rough polished surface also reflects the broad light of
            // the roof between the high windows. Suppress the grazing
            // highlight where the handrail screens the stone.
            float sky = smoothstep(0.55,0.91,1.0-r.y)*(1.0-occlusion);
            _surface.emission.rgb += float3(1.0,0.99,0.96)*(sheen*(0.55*endLight+0.18*glass*posts)+0.138*sky*_surface.diffuse.r);
        }
        """]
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

    // One static map for the ten 6F rooms. Integrate nested rounded
    // footprints for broad overhead light, then trace the low tubular bases.
    private static func meetingShade(_ world:World, bounds b:CGRect) -> NSImage {
        let scale:CGFloat = 48
        return bitmap(width:Int(b.width*scale),height:Int(b.height*scale)) { rect in
            NSColor.white.setFill()
            rect.fill()
            let c = NSGraphicsContext.current!.cgContext
            c.scaleBy(x:scale,y:scale)
            c.translateBy(x:-b.minX,y:-b.minY)
            c.setFillColor(NSColor.black.cgColor)
            for item in world.prisms {
                let desk = item.mat == .sixthDesk
                guard desk || (item.mat == .sixthBlue && item.pts.count==8) else { continue }
                var lo = item.pts[0], hi = lo
                for p in item.pts {
                    lo = simd_min(lo,p)
                    hi = simd_max(hi,p)
                }
                let footprint = CGRect(x:CGFloat(lo.x),y:CGFloat(lo.y),
                                       width:CGFloat(hi.x-lo.x),height:CGFloat(hi.y-lo.y))
                // Higher tops have a wider, lighter penumbra than seat pans.
                c.setAlpha(desk ? 0.021 : 0.026)
                for i in 0..<12 {
                    let t = (CGFloat(i)+0.5)/12
                    let spread = (desk ? 0.57 : 0.36)*(t-0.30)
                    let box = footprint.insetBy(dx:-spread,dy:-spread)
                    let radius = max(0.04,spread+0.065)
                    c.addPath(CGPath(roundedRect:box,cornerWidth:radius,cornerHeight:radius,transform:nil))
                    c.fillPath()
                }
            }
            c.setStrokeColor(NSColor.black.cgColor)
            c.setLineCap(.round)
            for beam in world.beams where beam.mat == .meetingChrome {
                guard beam.p0.y<35.30, beam.p0.y==beam.p1.y else { continue }
                let a = CGPoint(x:CGFloat(beam.p0.x),y:CGFloat(beam.p0.z))
                let end = CGPoint(x:CGFloat(beam.p1.x),y:CGFloat(beam.p1.z))
                let gap = max(0,CGFloat(beam.p0.y-beam.height/2)-35.238)
                for i in 1...6 {
                    c.setAlpha(0.082/(1+gap*33))
                    c.setLineWidth(CGFloat(beam.width)+CGFloat(i)*(0.013+gap))
                    c.move(to:a)
                    c.addLine(to:end)
                    c.strokePath()
                }
            }
        }
    }

    // Reduce sky fill and reflections below the two plaza slabs. Keep the
    // lamps and sign faces emissive, with gradual eye adaptation on entry.
    // The top of each shop approach is solid. Limit the loss of sky
    // light to the actual soffit spans, letting daylight in at both ends.
    // P3 has open bays on the seaward faces. The light falls off
    // behind the edge beams while the projecting planter lips catch sky.
    // Local daylight and shade on the park elevation and East crossing.
    // Work in world metres so each pass also holds from oblique viewpoints.
    private static func facadeLight(_ material:SCNMaterial, mat:Mat) {
        let effect:String
        // The projecting upper blade screens the sky at the lower head.
        // Follow the inclined sheet across its ribs and steel reveal.
        let shadeSeam = """
        if (q.z>229.0 && q.z<407.0 && q.y>12.38 && q.y<14.10) {
            float x = \(SouthParkShade.feet[0])+(q.y-10.16)*\(SouthParkShade.lean)/3.8;
            if (abs(q.x-x)<0.095) {
                float drop = max(13.96-q.y,0.0);
                _output.color.rgb *= 0.055+0.945*smoothstep(0.0,1.58,drop);
            }
        }
        """
        switch mat {
        case .steel:
            effect = shadeSeam
        case .shopVent:
            effect = """
            // East 1 louvres are sheltered by the projecting lintel.
            if (q.x>286.27 && q.x<302.15 && abs(q.z-7.86)<0.012 &&
                q.y>8.899 && q.y<9.241) {
                _output.color.rgb *= 0.20;
            }
            """
        case .officeWall:
            effect = """
            // Recesses facing the East aisle sit beneath the service
            // gallery. Only the outer skin recedes into shadow.
            float side = q.z<0.0 ? -1.0 : 1.0;
            float front = side<0.0 ? -21.0 : 13.4;
            if (q.x>244.0 && q.x<540.0 && abs(q.z-front)<0.019 && q.y>5.59 && q.y<9.32) {
                float cove = smoothstep(7.45,9.28,q.y);
                float3 tint = float3(0.092,0.084,0.074)*(1.0-0.48*cove);
                float aisle = abs(scn_frame.inverseViewTransform[3].z-front);
                tint = mix(tint,float3(0.33,0.32,0.31),1.0-smoothstep(1.0,6.0,aisle));
                _output.color.rgb *= tint;
            }
            """
        case .bayTrim:
            effect = """
            // The folded skirt is recessed behind the projecting station deck.
            if (abs(q.x-0.8)<4.75 && abs(q.z+40.96)<0.012 &&
                q.y>42.049 && q.y<43.531) {
                float cover = smoothstep(42.05,43.43,q.y);
                _output.color.rgb *= mix(0.54,0.31,cover);
            }
            """
        case .portalRod:
            effect = """
            // The terrace web is silhouetted against the glazed clerestory.
            // The deck screens the underside from the bright granite floor.
            if (q.x< -13.55 && q.x> -14.62 && q.z>85.0 && q.z<129.2 &&
                q.y>19.95 && q.y<23.24) {
                float3 n = (scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz;
                float sky = smoothstep(-0.32,0.68,n.y);
                float window = smoothstep(-0.2,0.6,-n.z);
                float bounce = smoothstep(-0.28,0.28,n.y*n.z);
                _output.color.rgb *= mix(0.12+0.48*window,0.67,sky)*mix(0.58,1.48,bounce);
            }
            // Diffuse sky through the exposed strip washes the upper
            // supports. The maintenance gallery screens their feet.
            float offset = min(abs(q.z-8.2),abs(q.z+15.3));
            if (q.x>241.0 && q.x<541.0 && offset<0.25 && q.y>10.6 && q.y<22.0) {
                float3 normal = (scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz;
                float rim = smoothstep(0.08,0.94,abs(normal.x));
                float sky = smoothstep(10.6,13.6,q.y);
                // The north braces receive less diffuse daylight under the head.
                float head = \(EastGalleriaGrid.windowHead);
                if (q.z<0.0) {
                    float cover = smoothstep(13.25,14.55,q.y)*(1.0-smoothstep(head-0.65,head,q.y));
                    sky *= 1.0-0.75*cover;
                }
                _output.color.rgb += float3(0.34,0.312,0.28)*sky*(0.29+0.71*rim);
            }
            // The transverse lattice is backlit by the fabric strips.
            if (q.x>343.95 && q.x<355.1 && q.y>18.68 && q.y<20.0 && q.z> -21.1 && q.z<13.5) {
                float3 n = (scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz;
                _output.color.rgb *= 0.45+0.49*smoothstep(-0.25,0.63,n.y);
            }
            """
        case .canopy,.wallPanel:
            effect = """
            // The sloped cap over the terrace receives diffuse light from
            // the clerestory. Limit this bounce to the inside of the fold.
            if (q.x< -14.79 && q.x> -17.53 && q.z>84.0 && q.z<129.0 &&
                abs(q.y-25.9-(q.x+14.8)*(2.07/2.72))<0.012) {
                float3 eye = scn_frame.inverseViewTransform[3].xyz;
                if (eye.y<25.9+(eye.x+14.8)*(2.07/2.72)) {
                    _output.color.rgb += float3(0.34,0.36,0.42);
                }
            }
            // The lower fold catches less direct light than the header.
            if (q.x>286.27 && q.x<302.15 && abs(q.z-7.845)<0.032 &&
                q.y>8.559 && q.y<8.616) {
                _output.color.rgb *= 0.72;
            }
            // Warm reflected daylight on the inner window head and soffit.
            if (q.x>241.0 && q.x<541.0 && abs(q.y-\(EastGalleriaGrid.windowHead - 0.305))<0.315 &&
                (abs(q.z-8.2)<0.45 || abs(q.z+15.3)<0.45)) {
                float height = q.y-\(EastGalleriaGrid.windowHead);
                float groove = 1.0-smoothstep(0.015,0.05,abs(height+0.49));
                float face = smoothstep(-0.55,-0.41,height);
                float sun = step(0.0,q.z);
                _output.color.rgb += mix(float3(0.095,0.082,0.067),float3(0.30,0.261,0.212),sun)*(1.0-0.39*face);
                _output.color.rgb *= 1.0-0.55*groove;
            }
            if (q.z>229.0 && q.z<407.0 && q.y>10.14 && q.y<18.08) {
                // Both folded faces catch direct sun at their projecting
                // feet. Follow their inward lean up to the shaded heads.
                float tier = step(14.12,q.y);
                float up = q.y-10.16-tier*3.99;
                float footX = mix(\(SouthParkShade.feet[0]),\(SouthParkShade.feet[1]),tier);
                float plane = q.x-footX-up*\(SouthParkShade.lean)/3.8;
                if (abs(plane)<0.095 && up<3.91) {
                    float edge = mix(1.58,1.91,tier);
                    float shadow = smoothstep(edge,edge+mix(0.12,0.31,tier),up);
                    float fill = 0.61+0.39*max(tier,smoothstep(2.45,3.10,up));
                    float sun = mix(1.09,1.0,tier);
                    _output.color.rgb *= mix(float3(2.02,2.01,2.08)*sun,float3(0.77,0.82,0.96)*fill,shadow);
                }
            }
            \(shadeSeam)
            """
        case .shellMetal:
            effect = """
            if (q.z>407.22 && q.z<407.38 && q.y>21.16 && q.y<22.87 && q.x> -103.38 && q.x< -92.13) {
                _output.color.rgb *= float3(0.23,0.255,0.29);
            }
            """
        case .southPlanting,.clippedHedge:
            effect = """
            if (q.x> -103.31 && q.x< -103.07 && q.y<4.8 && q.z>291.0 && q.z<389.0) {
                float leaf = sin(q.z*15.7+q.y*39.0)+0.69*sin(q.z*43.1-q.y*24.1);
                _output.color.rgb *= mix(float3(0.11,0.12,0.14),float3(1.15,1.11,0.79),smoothstep(-0.48,1.63,leaf));
            }
            """
        case .thermalGlass:
            effect = """
            // Blue solar-control glazing on the five west-facing roof bays.
            // Retain the glass shader's view-dependent highlights.
            bool plantLight = abs(q.x+97.06)<0.012 && q.y>27.37 && q.y<34.99 &&
                              q.z>247.69 && q.z<360.31;
            bool terminalLight = abs(q.x+98.06)<0.012 && q.y>26.17 && q.y<29.99 &&
                                 q.z>391.69 && q.z<396.11;
            if (plantLight || terminalLight) {
                _output.color.rgb *= plantLight ? float3(0.28,0.82,1.18) : float3(0.18,1.06,1.67);
                _output.color.rgb += float3(0.003,0.004,0.083);
            }
            bool endPane = abs(q.z-407.22)<0.012 && q.x> -103.32 && q.x< -92.13;
            bool shadeReturn = abs(q.z-407.06)<0.012 && q.x> -105.32 && q.x< -103.30 &&
                               q.y>10.15 && q.y<17.96;
            if (endPane || shadeReturn) {
                // The 2F ribbon sits under the projecting sill, with
                // darker glass between reflected shelves than on 4F.
                float lower = 1.0-smoothstep(9.12,9.42,q.y);
                _output.color.rgb *= mix(float3(0.28,0.55,0.67),float3(0.15,0.36,0.35),lower);
                // Mirror the west P3 shelf plane in the glazed return.
                // Reject rays behind the glass or facing away from P3.
                float3 v = q-scn_frame.inverseViewTransform[3].xyz;
                if (v.x>0.001 && v.z<0.0 && q.x< -92.0) {
                    float t = (-92.76-q.x)/v.x;
                    float2 hit = q.yz+t*float2(v.y,-v.z);
                    float h = fract((hit.x-5.06)/3.133333)*3.133333;
                    float dist = abs(fract(h/0.487+0.5)-0.5)*0.487;
                    float band = (1.0-smoothstep(0.042,0.105,dist))*step(h,1.62);
                    float span = smoothstep(411.4,411.8,hit.y)*(1.0-smoothstep(429.6,430.0,hit.y));
                    float rim = 1.0-smoothstep(0.026,0.09,abs(hit.y-420.3));
                    float refl = max(band,rim)*span*step(4.94,hit.x)*step(hit.x,24.4)*step(0.0,t);
                    {
                        // The screen stands 760 mm clear of the garage.
                        // Trace the backing separately so its posts slide
                        // behind the planter shelves as the viewer moves.
                        float2 back = q.yz+((-92.0-q.x)/v.x)*float2(v.y,-v.z);
                        float storey = fract((back.x-5.6)/3.133333)*3.133333;
                        float bay = abs(fract((back.y-411.6)/2.175+0.5)-0.5)*2.175;
                        float post = 1.0-smoothstep(0.042,0.105,bay);
                        float railDist = min(abs(storey-1.194),abs(storey-1.394));
                        float rails = 1.0-smoothstep(0.024,0.072,railDist);
                        float opening = smoothstep(1.02,1.12,storey)*(1.0-smoothstep(2.00,2.09,storey));
                        float wall = smoothstep(411.5,411.7,back.y)*(1.0-smoothstep(428.9,429.1,back.y));
                        wall *= step(5.6,back.x)*step(back.x,24.4);
                        float reveal = wall*opening*(1.0-refl);
                        _output.color.rgb *= 1.0-mix(0.82,0.37,lower)*reveal;
                        // Before the first open bay, P3 has an eight-slat
                        // louvre with a green blade every fourth course.
                        float aa = clamp(fwidth(back.x)*(4.0/3.13),0.02,0.48);
                        if (lower<1.0 && back.y<411.6 && back.x<24.4) {
                            float course = storey*(8.0/3.13);
                            float blade = 1.0-smoothstep(0.3125-aa,0.3125+aa,abs(fract(course)-0.5));
                            float green = 1.0-step(0.5,abs(fmod(floor(course),4.0)-1.0));
                            float screen = (1.0-lower)*(1.0-smoothstep(2.28,2.35,storey));
                            _output.color.rgb *= 1.0-0.72*screen;
                            _output.color.rgb += mix(float3(0.063,0.136,0.165),float3(0.032,0.086,0.04),green)*blade*screen;
                        }
                        _output.color.rgb += float3(0.052,0.12,0.124)*reveal*max(post,0.6*rails);
                        // Three steel uprights per tray bay, on the inner
                        // face of the shelves (SouthDetails.addSouthRefinements).
                        float2 inner = q.yz+((-92.61-q.x)/v.x)*float2(v.y,-v.z);
                        float pitch = mix(8.7,9.46,step(420.3,inner.y));
                        float start = inner.y<420.3 ? 411.6 : 420.3;
                        float along = (inner.y-start)/pitch;
                        float brace = abs(fract(4.0*along+0.5)-0.5)*pitch*0.25;
                        float support = (1.0-smoothstep(0.032,0.096,brace))*step(0.1,along)*step(along,0.9);
                        float row = fract((inner.x-5.05)/3.133333)*3.133333;
                        refl = max(refl,0.56*support*step(row,1.75)*step(5.05,inner.x)*step(inner.x,22.47));
                    }
                    _output.color.rgb += mix(float3(0.18,0.29,0.34),float3(0.13,0.215,0.25),lower)*refl;
                }
            }
            """
        default: return
        }
        var mods = material.shaderModifiers ?? [:]
        mods[.fragment] = (mods[.fragment] ?? "#pragma body")+"\n"+"""
        {
            float3 q = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            \(effect)
        }
        """
        material.shaderModifiers = mods
    }

    private static func parkingShade(_ material:SCNMaterial, mat:Mat) {
        let effect:String
        switch mat {
        case .clippedHedge, .southPlanting:
            effect = """
                if (p.y>4.95 && p.y<23.0 && (p.x < -92.35 || p.z > 429.43)) {
                    float t = p.x < -92.35 ? p.z : p.x;
                    float clump = sin(t*7.2+p.y*12.3)+0.58*sin(t*29.5-p.y*19.0);
                    float top = smoothstep(-0.8,1.47,clump);
                    _output.color.rgb *= mix(float3(0.085,0.095,0.13),float3(0.55,0.58,0.42),top);
                }
            """
        case .canopy:
            effect = """
                if (p.y>4.9 && (p.x < -92.38 || p.z > 429.42)) {
                    float3 normal = (scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz;
                    _output.color.rgb *= mix(float3(0.18,0.21,0.28),float3(1.32,1.38,1.5),smoothstep(-0.85,-0.05,normal.y));
                }
            """
        case .louvre,.hallBase,.hallWall,.terminalRoad:
            effect = "" // Only the recessed end of the link is shaded.
        case .concrete,.wallPanel,.pierFrame,.steel,.lotAsphalt,.lotStripe,.rail:
            effect = """
                float edge = min(p.x+92.0,429.0-p.z);
                float cover = smoothstep(-0.36,0.45,edge);
                float inside = smoothstep(0.25,3.4,edge);
                float3 eye = scn_frame.inverseViewTransform[3].xyz;
                float approach = min(eye.x+92.0,429.0-eye.z);
                float adapt = smoothstep(-0.8,2.8,approach);
                float roof = 1.0-smoothstep(23.9,24.39,p.y);
                float shade = mix(0.50,0.074,inside);
                float3 light = mix(float3(1.0),shade*float3(0.77,0.86,1.08),cover);
                _output.color.rgb *= mix(float3(1.0),light,roof*(1.0-0.94*adapt));
            """
        default: return
        }
        var mods = material.shaderModifiers ?? [:]
        mods[.fragment] = (mods[.fragment] ?? "#pragma body")+"\n"+"""
        {
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            // Recessed ground floor below the park gallery. Feather
            // at the edge of the slab and through the end of the link.
            if (p.y<5.32 && p.z>379.0 && p.z<407.0 && p.x> -103.5 && p.x< -91.45) {
                float cover = smoothstep(-103.5,-101.5,p.x)*smoothstep(0.0,1.2,407.0-p.z);
                cover *= smoothstep(379.0,385.0,p.z);
                float3 eye = scn_frame.inverseViewTransform[3].xyz;
                cover *= smoothstep(0.0,7.0,max(-103.5-eye.x,eye.z-407.0));
                _output.color.rgb *= mix(float3(1.0),float3(0.08,0.093,0.12),cover);
            }
            if (p.x> -93.14 && p.x< -4.71 && p.z>411.24 && p.z<430.83 && p.y>0.0 && p.y<26.0) {
                \(effect)
            }
        }
        """
        material.shaderModifiers = mods
    }

    private static func arcadeShade(_ material:SCNMaterial, shopWalls:Bool) {
        func spans(_ side:Float) -> String {
            EastGalleriaGrid.arcades(side).map { a,b in
                let x0 = 391+(a-391)*EastGalleriaGrid.scale
                let x1 = 391+(b-391)*EastGalleriaGrid.scale
                return "edge = max(edge,min(q.x-\(x0),\(x1)-q.x));"
            }.joined(separator:"\n")
        }
        // The walls behind shop glazing are under the same roof as the
        // arcade. Restore interior exposure gradually while entering a shop.
        let exposure = shopWalls ? """
                float eyeDepth = side*(scn_frame.inverseViewTransform[3].z-(side>0.0 ? 13.4 : -21.0));
                float inside = smoothstep(-1.2,2.8,eyeDepth);
                float rear = 1.0-smoothstep(13.35,14.1,depth);
                shade = mix(1.0,shade,rear*(1.0-0.91*inside));
        """ : ""
        var mods = material.shaderModifiers ?? [:]
        let code = """
        {
            float3 q = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            if (q.x>242.0 && q.x<540.5 && q.y>5.55 && q.y<11.1 && q.z> \(shopWalls ? "-29.5" : "-21.1") && q.z<\(shopWalls ? "22.4" : "13.5")) {
                float side = q.z>0.0 ? 1.0 : -1.0;
                float depth = side*(q.z-(side>0.0 ? 8.2 : -15.3));
                float edge = -100.0;
                if (side>0.0) {
                    \(spans(1))
                } else {
                    \(spans(-1))
                }
                float bay = smoothstep(-1.4,2.6,edge);
                // In the north non-retail bays the deep beam shades the
                // wall above the office doors and the columns beneath.
                if (side<0.0 && q.y>5.6 && q.x>270.0 && q.x<510.0) {
                    float header = smoothstep(9.17,9.34,q.y)*smoothstep(2.9,5.4,depth);
                    float post = 1.0-smoothstep(0.48,0.7,abs(depth));
                    float falloff = (1.0-smoothstep(10.42,10.78,q.y))*smoothstep(5.6,5.87,q.y);
                    float shade = max(header,0.78*post)*falloff*(1.0-bay);
                    _output.color.rgb *= mix(float3(1.0),float3(0.28,0.255,0.21),shade);
                }
                float cover = smoothstep(-2.5,3.6,depth)*bay;
                float wall = smoothstep(3.4,side>0.0 ? 5.2 : 5.7,depth)*bay;
                float head = smoothstep(7.9,9.4,q.y)*(1.0-smoothstep(9.6,10.9,q.y));
                float shade = (1.0-0.71*cover)*(1.0-0.32*wall)*(1.0-0.47*head*bay);
                // Ground contact and the broader penumbra behind round columns.
                float dx = (q.x-\(391+(Float(259.4)-391)*EastGalleriaGrid.scale))/\(EastGalleriaGrid.bay);
                dx = (dx-round(dx))*\(EastGalleriaGrid.bay);
                float base = max(0.0,length(float2(dx,depth))-0.45);
                float foot = exp(-base*2.4-max(0.0,q.y-5.6)*4.0);
                float penumbra = exp(-dx*dx*0.83-depth*depth*0.19);
                shade *= 1.0-bay*(0.62*foot+0.24*penumbra*(1.0-smoothstep(5.62,5.86,q.y)));
                \(exposure)
                float fade = smoothstep(10.45,11.1,q.y);
                _output.color.rgb *= mix(float3(1.0),float3(1.0,0.965,0.925)*shade,bay*(1.0-fade)*smoothstep(-3.0,-1.0,depth));
            }
        }
        """
        mods[.fragment] = (mods[.fragment] ?? "#pragma body")+"\n"+code
        material.shaderModifiers = mods
    }

    private static func terminalShade(_ m: SCNMaterial) {
        var modifiers = m.shaderModifiers ?? [:]
        let skylights = PlazaSkylight.all.map { light in
            """
            {
                float2 q = (p.xz-float2(\(light.corner.x),\(light.corner.y)))*float2(\(light.direction.x),\(light.direction.y));
                float edge = min(min(q.x,q.y),(\(Float(PlazaSkylight.bays)*PlazaSkylight.pitch)-q.x-q.y)*0.7071);
                sky = max(sky,0.68*smoothstep(-spread,spread,edge));
            }
            """
        }.joined(separator:"\n")
        let code = """
        {
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            // Sky exposure under the tapered terrace and its stepped return.
            if (p.y < 4.82 && p.y >= 0.0 && p.x < -92.0 && p.x > -111.5 && p.z > -17.5 && p.z < 27.0) {
                float edgeX = -105.9-5.6*clamp((p.z+12.65)/25.9,0.0,1.0);
                float deckDepth = min(p.x-edgeX,p.z+12.65);
                float cornerDepth = min(p.x+98.9,p.z+17.5);
                float inset = min(max(deckDepth,cornerDepth),min(-92.0-p.x,27.0-p.z));
                float shade = smoothstep(0.0,5.7-0.65*p.y,inset);
                _output.color.rgb *= mix(float3(1.0),float3(0.26,0.29,0.33),shade);
            }
            if (p.y < 5.1 && p.y > -0.1 && p.x > -95.0 && p.x < 49.0 && p.z > -118.0 && p.z < -25.0) {
                float outer = min(p.x+95.0,p.z+75.0);
                float mainBay = min(p.x+46.5,p.z+118.0);
                float depth = min(max(outer,mainBay),min(49.0-p.x,-25.0-p.z));
                float spread = max(0.55,(5.6-p.y)*0.63);
                float2 offset = abs(p.xz-float2(0.6,-70.2))-float2(5.05,3.64);
                float well = min(min(offset.x,offset.y),(offset.y-offset.x)*0.7071);
                well = min(well,10.82-offset.y);
                float sky = smoothstep(-spread,spread,well);
                \(skylights)
                float2 lift = abs(p.xz-float2(-70.025,-46.925));
                sky = max(sky,0.48*smoothstep(-spread,spread,5.05-max(lift.x,lift.y)));
                float3 eye = scn_frame.inverseViewTransform[3].xyz;
                float inside = min(max(min(eye.x+95.0,eye.z+75.0),min(eye.x+46.5,eye.z+118.0)),min(49.0-eye.x,-25.0-eye.z));
                float adaptation = smoothstep(0.0,13.0,inside)*(1.0-smoothstep(3.4,5.6,eye.y));
                float cover = smoothstep(0.0,8.5-0.96*p.y,depth)*(1.0-smoothstep(4.81,5.1,p.y));
                float bounce = 0.12 + 0.27*adaptation + 0.09*(1.0-smoothstep(0.2,3.9,p.y));
                float3 shade = float3(0.94,0.98,1.07)*bounce;
                _output.color.rgb *= mix(float3(1.0),shade,cover*(1.0-0.89*sky));
            }
        }
        """
        modifiers[.fragment] = (modifiers[.fragment] ?? "#pragma body") + "\n" + code
        m.shaderModifiers = modifiers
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
        let walkGlass = MeshBuilder()
        let inclineGlass = MeshBuilder()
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
        """, .fragment: """
        #pragma body
        // The West incline is recessed between the steel skirts.
        // Reduce sky fill on the grooved metal, keeping the yellow noses.
        float3 treadP = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
        float3 treadN = (scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz;
        // The riser UV measures twice the distance below the moving nose.
        // Integrate the narrow worn lip across a pixel as the steps recede.
        float drop = (_surface.diffuseTexcoord.y-0.1)*0.5;
        float footprint = max(0.001,fwidth(drop));
        if (abs(treadP.x+10.5)<1.61 && treadP.z>97.94 && treadP.z<125.46) {
            float paint = smoothstep(0.06,0.22,_surface.diffuse.r-_surface.diffuse.b);
            _output.color.rgb *= mix(float3(0.39,0.36,0.31),float3(1.0),paint);
            if (abs(treadN.y)<0.5) {
                float lip = saturate((0.014-drop)/footprint+0.5)*min(1.0,0.014/footprint);
                float bounce = 1.0-smoothstep(0.0,0.115,drop);
                _output.color.rgb += float3(1.0,0.92,0.77)*(0.115*lip+0.013*bounce)*(1.0-paint);
            }
        }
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
                let galleria = ramp.oneWay && abs(rise)<0.001 && abs(y-World.deck)<0.01 &&
                    start.x>260 && start.x<490 && (abs(start.y+6.25)<0.01 || abs(start.y+1.4)<0.01)
                let westLong = ramp.oneWay && abs(abs(rise)-World.upper)<0.01 &&
                    abs(start.x-WestLongTruss.axis)<0.82 && abs(min(start.y,ramp.rampB.y)-WestLongTruss.foot)<0.01
                rails.handBelts(start:V3(start.x,y,start.y),direction:direction,
                                run:simd_distance(ramp.rampA,ramp.rampB),rise:rise,
                                paired:!ramp.oneWay,glass:galleria ? walkGlass : (westLong ? inclineGlass : glass),trim:trim)
                node.name = "Moving treads"
                node.simdPosition = V3(start.x,y,start.y)
                node.simdEulerAngles.y = atan2(direction.x,direction.y)
                root.addChildNode(node)
            }
        }
        if !inclineGlass.isEmpty {
            // The two skins of each glass guard overlap when looking
            // across the escalator. Let the dark treads show through.
            let glass = SCNMaterial()
            glass.lightingModel = .physicallyBased
            glass.diffuse.contents = rgb(0.15,0.17,0.16,0.09)
            glass.roughness.contents = 0.32
            glass.isDoubleSided = true
            glass.writesToDepthBuffer = false
            glass.blendMode = .alpha
            glass.shaderModifiers = [.surface: """
            #pragma transparent
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 ray = normalize(p-scn_frame.inverseViewTransform[3].xyz);
            float grazing = pow(1.0-abs(ray.x),4.0);
            _surface.diffuse.a = 0.085+0.24*grazing;
            """, .fragment: """
            #pragma body
            // The four overlapping guards can reflect the same skylight.
            // Roll off the brightest reflection before alpha blending.
            float peak = max(_output.color.r,max(_output.color.g,_output.color.b));
            float limit = 0.16*max(0.085,_output.color.a);
            float excess = max(peak-limit,0.0);
            _output.color.rgb *= (limit+excess/(1.0+0.5*excess/limit))/max(limit,peak);
            """]
            let panes = inclineGlass.geometry()
            panes.materials = [glass]
            let node = SCNNode(geometry:panes)
            node.name = "West long escalator glass"
            node.castsShadow = false
            node.renderingOrder = 11
            root.addChildNode(node)
        }
        if !walkGlass.isEmpty {
            let panes = walkGlass.geometry()
            panes.materials = [material(for:.glass)]
            let node = SCNNode(geometry:panes)
            node.name = "Galleria moving walk glass"
            node.castsShadow = false
            node.renderingOrder = 11
            root.addChildNode(node)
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
        for exterior in world.cityExteriors {
            // Public TFT floors replace the closed podium. Preserve the
            // surveyed upper office elevations and roof plant.
            let vertices = exterior.vertices.map { v in
                exterior.kind == "tft" ? V3(v.x,max(15,v.y),v.z) : v
            }
            for (material,indices) in zip([exterior.facade,Mat.roof,Mat.steel],exterior.faces) {
                let mesh = builder(material)
                for i in stride(from:0,to:indices.count,by:3) {
                    let a=vertices[indices[i]], b=vertices[indices[i+1]], c=vertices[indices[i+2]]
                    if exterior.kind=="tft" && max(a.y,b.y,c.y)<=15 { continue }
                    mesh.tri(a,b,c)
                }
            }
        }
        addTreadBelts(world,to:root,glass:builder(.glass),trim:builder(.steel))
        let glazedRuns = addGlazedBalustrades(world,to:root)
        for (prismIndex,p) in world.prisms.enumerated() {
            if glazedRuns.contains(prismIndex) { continue }
            if p.mat == .eastLamp || p.mat == .westLamp || p.mat == .southLamp {
                let center = (p.pts[0]+p.pts[p.pts.count/2])/2
                if p.mat == .southLamp {
                    builder(.southHalo).lampHalo(center,y:p.y0-0.03,radius:p.y0>15 ? 1.48 : 1.82)
                } else if p.mat == .westLamp && p.y0>World.upper {
                    builder(.eastRoofHalo).lampHalo(center,y:p.y0-0.04,radius:1.39)
                } else if p.mat == .eastLamp && p.pts.count == 16 {
                    builder(.eastRoofHalo).lampHalo(center,y:p.y0-0.032,radius:1.64)
                } else {
                    builder(.eastLampHalo).lampHalo(center,y:p.y0-0.009)
                }
            }
            if p.mat == .light && p.pts.count == 16 && abs(p.y0-16.53)<0.001 {
                let center = (p.pts[0]+p.pts[8])/2
                if center.x>50 && center.x<142 && abs(abs(center.y+4.15)-4.08)<0.01 {
                    builder(.eastRoofHalo).lampHalo(center,y:p.y0-0.018,radius:0.81)
                }
            }
            if p.mat == .light && abs(p.y0-22.87)<0.001 {
                let center = (p.pts[0]+p.pts[p.pts.count/2])/2
                if center.x > -14 && center.x < 30 && center.y > 85.3 && center.y < 129.3 {
                    builder(.atriumHalo).lampHalo(center,y:p.y0-0.045,radius:1.34)
                }
            }
            if p.mat == .sixthPane {
                // Keep the collision wall thickness, but transmit light once at
                // the plane just behind the continuous 6F mullions.
                let x0 = p.pts.map { $0.x }.min()!, x1 = p.pts.map { $0.x }.max()!
                let z:Float = p.pts[0].y<0 ? -27.65 : 27.65
                builder(.sixthPane).quad(V3(x0,p.y0,z),V3(x1,p.y0,z),V3(x1,p.y1,z),V3(x0,p.y1,z))
            }
            else if p.mat == .blackLeather || p.mat == .creamLeather { builder(p.mat).upholstery(p) }
            else if p.mat == .southSeat { builder(p.mat).southSeat(p) }
            else if p.mat == .acousticGlow { builder(p.mat).acousticCorner(p) }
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
            else if p.mat == .plazaField || p.mat == .garageRoof {
                builder(p.mat).prism(p.pts,y0:p.y0,y1:p.y1,soffit:builder(.concrete))
            }
            else if p.pts.count == 10 && [.bridgePier, .concrete, .dark, .safetyYellow, .steel, .palmBark].contains(p.mat)
                        && builder(p.mat).roundSupport(p) { continue }
            else if p.mat == .westCover { builder(.westCover).westServiceCover(p) }
            else if p.mat == .southPit || p.mat == .annexChannel {
                builder(p.mat).fittedPit(p,pitch:p.mat == .southPit ? 0.96 : 0.30)
            }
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
        builder(.westSphere).ball(World.westSphereCentre,radius:World.westSphereRadius,rings:36)
        for end in world.westTubeEnds { builder(.portalRod).ball(end,radius:0.157,rings:12) }
        for joint in world.westGalleryNodes { builder(.portalRod).ball(joint,radius:0.245,rings:8) }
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
        for p in world.terminalCrowns { MeshBuilder.terminalEvergreen(p,builder:builder) }
        for (a,b,h) in world.hedges { MeshBuilder.hedge(a,b,h,builder:builder) }
        for pier in world.bridgePiers { builder(.bridgePier).bridgePier(pier) }
        for p in world.bridgePlanters { MeshBuilder.bridgeFlowers(at:p,builder:builder) }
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
            if b.mat == .yaguraLamp {
                let mesh = builder(b.mat)
                func rim(_ i:Int) -> V3 {
                    let a = Float(i)*Float.pi/20
                    return b.p0+V3(cos(a),sin(a),0)*(b.width/2)
                }
                for i in 0..<40 { mesh.tri(b.p1,rim(i+1),rim(i)) }
            }
            else if b.mat == .executiveRail || b.mat == .meetingChrome || b.mat == .westHeader || b.mat == .westChord || b.mat == .portalLamp || b.mat == .stayCable || b.mat == .staySocket || b.mat == .plazaChrome || b.mat == .portalRod || b.mat == .westDuct || b.mat == .southDuct || b.mat == .rescueOrange || b.mat == .rescueWhite { builder(b.mat).tube(b.p0,b.p1,diameter:b.width) }
            else if b.mat == .atriumGrate { builder(.atriumGrate).atriumGrating(b) }
            else if b.mat == .bayReflector {
                builder(.bayReflector).towerReflector(b,barrel:builder(.pierFrame),lens:builder(.bayTrim))
            }
            else if b.mat == .galleryPendant {
                builder(.galleryPendant).galleryPendant(b,lens:builder(.fabricLight),trim:builder(.gallerySteel))
            }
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
            if let seed = bay.car {
                let car = ParkedVehicle(center:bay.center,forward:EastLot.out*bay.facing,floor:0.1,seed:seed)
                MeshBuilder.parkedCar(car,builder:builder)
            }
        }
        for car in world.garageCars { MeshBuilder.parkedCar(car,builder:builder) }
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
            // A rolled metal rim shades the dark throat. Proportion its
            // profile to each outlet, including the smaller gallery jets.
            let r = outlet.radius
            for i in 0..<20 {
                let a = rim(i,radius:r,depth:0)
                let b = rim(i,radius:r*0.955,depth:r*0.073)
                let c = rim(i,radius:r*0.864,depth:r*0.10)
                let d = rim(i,radius:r*0.805,depth:r*0.012)
                let e = rim(i+1,radius:r,depth:0)
                let f = rim(i+1,radius:r*0.955,depth:r*0.073)
                let g = rim(i+1,radius:r*0.864,depth:r*0.10)
                let h = rim(i+1,radius:r*0.805,depth:r*0.012)
                builder(.pierFrame).quad(a,e,f,b)
                builder(.steel).quad(b,f,g,c)
                builder(.westDuct).quad(c,g,h,d)
                builder(.dark).tri(outlet.center+n*(0.009*r),d,h)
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
        for center in world.southFanCenters { MeshBuilder.southFan(at:center,builder:builder) }
        for bay in world.southBays {
            MeshBuilder.southRoof(bay,builder:builder)
        }
        for bay in world.westBays {
            MeshBuilder.westCap(bay, builder:builder)
            builder(.westRoofSheet).westRoofLining(bay)
        }
        for roof in world.eastRoofs {
            builder(.eastFold).eastRoof(roof, lining: false, daylight:builder(.eastOuterGlass))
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

        let flat: Set<Mat> = [.arcadeGlass,.eventStone,.receptionGlass,.eastOuterGlass,.eastClerestory,.eastRoofHalo,.atriumHalo,.westClerestory,.galleryWindow,.southConcrete,.southPit,.southLamp,.southHalo,.westSkylight,.westTerraceSlope,.westTerracePane,.westEave,.westSash,.crossingBrick,.forecourtStone,.walkBrick,.warningStuds,.gardenLawn,.stationPavers,.parkPavers,.parkSand,.linkFloor, .linkBand, .terminalRoad, .lotAsphalt, .lotStripe, .annexFloor, .annexChannel, .annexOutlet, .eastLampHalo, .eastDaylight, .eastLamp, .westLamp, .eastGlow, .eastConcrete, .eastPit, .bridgeTile, .towerIncline, .escalatorPane, .towerBay, .pierPane, .plazaTile, .plazaInlay, .columnShade, .water, .ground, .asphalt, .paving, .portalTile, .portalThreshold, .portalStripe, .portalInlay, .grass, .path, .hallFloor, .lobbyFloor, .atriumFloor, .atriumGlass, .triPaving, .chevron, .hallStone, .northStone, .northGlass, .concourseStone, .terrazzo, .pastelCarpet, .roomCarpet, .meetingCarpet, .glass, .entryGlass, .clearPane,
                              .light]
        let casters = Mat.allCases.compactMap { flat.contains($0) ? nil : builders[$0] }
        let feet = world.beams.compactMap { b -> P2? in
            guard b.mat == .plazaChrome && abs(b.p0.y-World.deck-0.047)<0.001 else { return nil }
            return P2(b.p0.x,b.p0.z)
        }
        let mask = deckShade(casters,bounds:entranceBounds,height:CGFloat(World.deck),scale:16,
                             wellEdges:world.plazaScreens,feet:feet,
                             furniture:world.plazaFurniture.flatMap { world.prisms[$0] })
        let rooftopBounds = CGRect(x:-87,y:60,width:132,height:148)
        // The high glass admits sun. Project just the solid frame and
        // shades onto the centre lane, including the gaps above each belt.
        let galleryFrame:[Mat] = [.galleryWeb,.gallerySteel,.galleryPendant,.portalRod,.steel,.truss,.concrete,.galleryDuct,.wallPanel]
        let frameMeshes = galleryFrame.compactMap { builders[$0] }
        let runs = world.prisms.filter { $0.mat == .galleryAisle }.map { item in
            let xs = item.pts.map { $0.x }
            return (xs.min()!,xs.max()!)
        }
        let shades = GalleriaShades()
        shades.name = "Galleria roof shades"
        shades.covered = diffuseGalleria(deckShade(frameMeshes,bounds:galleriaBounds,height:CGFloat(World.deck)+0.068,
                                  scale:16,cloth:builders[.galleriaShade]))
        shades.exposed = deckShade(frameMeshes,bounds:galleriaBounds,height:CGFloat(World.deck)+0.068,scale:16)
        let rooftopShade = deckShade(casters,bounds:rooftopBounds,height:CGFloat(World.upper),scale:13)
        let lotBounds = CGRect(x:520,y:-325,width:455,height:535)
        let lotShade = deckShade(casters,bounds:lotBounds,height:0,scale:4)
        let street = deckShade(casters + [builder(.plazaField)],bounds:streetBounds,height:0,scale:12)
        let promenadeBounds = CGRect(x: -39, y: -531, width: 111, height: 267)
        let promenadeShadow = deckShade(casters,bounds:promenadeBounds,height:0.095,scale:9)
        let skyline = (world.prisms + world.cityExteriors.flatMap { $0.reflectionVolumes }).compactMap(SkylineBlock.init)
        for mat in Mat.allCases {
            guard let b = builders[mat], !b.isEmpty else { continue }
            let geometry = b.geometry()
            let surface = mat == .pierPane ? pierGlazing(skyline,frontage:frontageBounds(world)) : material(for: mat, skyline:skyline, banks:world.eastBanks, roofs:world.eastRoofs)
            if mat == .sixthWeave {
                let rooms = CGRect(x:-16,y:-29,width:33,height:58)
                surface.name = "6F woven carpet"
                applyDeckShade(meetingShade(world,bounds:rooms),bounds:rooms,to:surface)
            }
            if mat == .harborTile || mat == .curryTile {
                let b = mat == .harborTile ? CGRect(x:307,y:13,width:29,height:8.5)
                                            : CGRect(x:445.5,y:-29,width:29,height:8.5)
                let pieces = world.prisms.filter { item in
                    guard item.y0>=World.deck+0.065 && item.y0<World.deck+1.1, let p = item.pts.first else { return false }
                    return b.contains(CGPoint(x:CGFloat(p.x),y:CGFloat(p.y)))
                }
                let mask = bitmap(width:1392,height:408) { rect in
                    NSColor.white.setFill()
                    rect.fill()
                    let c = NSGraphicsContext.current!.cgContext
                    c.scaleBy(x:48,y:48)
                    c.translateBy(x:-b.minX,y:-b.minY)
                    furnitureShade(c,boxes:pieces,deck:CGFloat(World.deck)+0.061)
                }
                applyDeckShade(mask,bounds:b,to:surface)
            }
            if mat == .eastSteel { lightEastTrusses(surface,roofs:world.eastRoofs) }
            if mat == .eventStone || mat == .portalTile || mat == .portalThreshold || mat == .portalStripe || mat == .portalInlay || mat == .bridgeTile || mat == .plazaTile || mat == .plazaInlay || mat == .plazaField {
                applyDeckShade(mask,bounds:entranceBounds,to:surface)
                if [.portalTile,.portalThreshold,.portalStripe,.portalInlay].contains(mat) {
                    lightPortalStone(surface)
                }
            } else if mat == .galleryMarble || mat == .galleryGuide || mat == .galleryAisle || mat == .galleryStripe || mat == .galleryStone || mat == .galleryLanding {
                if mat != .galleryLanding { galleriaPolish(surface,runs:runs) }
                shades.surfaces.append(surface)
                if let mask = shades.covered { applyDeckShade(mask,bounds:galleriaBounds,to:surface) }
            } else if mat == .roofResin || mat == .roofTimber {
                applyDeckShade(rooftopShade,bounds:rooftopBounds,to:surface)
            } else if mat == .garageRoof {
                let garage = CGRect(x:-93,y:396,width:89,height:34)
                let shade = deckShade(casters,bounds:garage,height:CGFloat(SouthGarage.heights[7]),scale:18)
                applyDeckShade(shade,bounds:garage,to:surface)
            } else if mat == .lotAsphalt || mat == .lotStripe {
                applyDeckShade(lotShade,bounds:lotBounds,to:surface)
            } else if mat == .stationPavers {
                applyDeckShade(promenadeShadow,bounds:promenadeBounds,to:surface)
            } else if mat == .crossingBrick || mat == .forecourtStone || mat == .walkBrick || mat == .warningStuds || mat == .parkPavers || mat == .gardenLawn || mat == .terminalRoad || mat == .asphalt || mat == .path || mat == .ground || mat == .paving {
                applyDeckShade(street,bounds:streetBounds,to:surface)
            }
            switch mat {
            case .terminalRoad, .asphalt, .paving, .lotStripe, .safetyYellow, .bridgePier,
                 .plazaField, .concrete, .steel, .rail, .whiteAuto, .teal, .red, .darkGlass, .dark:
                terminalShade(surface)
            default: break
            }
            let shopWall = mat == .wallPanel || mat == .slatWood
            if mat == .lobbyFloor || mat == .concrete || mat == .gallerySoffit || shopWall {
                arcadeShade(surface,shopWalls:shopWall)
            }
            facadeLight(surface,mat:mat)
            parkingShade(surface,mat:mat)
            geometry.materials = [surface]
            let node = mat == .galleriaShade ? shades : SCNNode()
            node.geometry = geometry
            node.castsShadow = !flat.contains(mat) && mat != .sixthPane
            if mat == .sixthPane { node.renderingOrder = 11 }
            if mat == .eastRoofHalo || mat == .southHalo || mat == .atriumHalo { node.renderingOrder = 5 }
            if mat == .arcadeGlass || mat == .sampleGlass || mat == .receptionGlass || mat == .galleryLobbyGlass || mat == .approachGlass || mat == .westSkylight || mat == .westTerracePane || mat == .westTerraceSlope || mat == .westEave || mat == .westSash || mat == .northGlass || mat == .towerIncline || mat == .escalatorPane || mat == .towerBay || mat == .glass || mat == .entryGlass || mat == .clearPane || mat == .pierPane { node.renderingOrder = 10 }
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
        // Small projecting toilet markers above the two single cabinets.
        let marker = SCNMaterial()
        marker.lightingModel = .constant
        marker.diffuse.contents = bitmap(width:320,height:400) { rect in
            rgb(0.91,0.895,0.86).setFill()
            rect.fill()
            for x:CGFloat in [91,229] {
                (x<160 ? rgb(0.63,0.15,0.24) : rgb(0.12,0.18,0.32)).setFill()
                NSBezierPath(ovalIn:CGRect(x:x-21,y:281,width:42,height:42)).fill()
                for dx:CGFloat in [-14,14] {
                    NSBezierPath(roundedRect:CGRect(x:x+dx-10,y:76,width:20,height:117),xRadius:9,yRadius:9).fill()
                }
                NSBezierPath(roundedRect:CGRect(x:x-26,y:169,width:52,height:103),xRadius:12,yRadius:12).fill()
                for dx:CGFloat in [-38,38] {
                    NSBezierPath(roundedRect:CGRect(x:x+dx-8,y:181,width:16,height:85),xRadius:8,yRadius:8).fill()
                }
                if x<160 {
                    let skirt = NSBezierPath()
                    skirt.move(to:CGPoint(x:x-19,y:234))
                    skirt.line(to:CGPoint(x:x+19,y:234))
                    skirt.line(to:CGPoint(x:x+48,y:145))
                    skirt.line(to:CGPoint(x:x-48,y:145))
                    skirt.close()
                    skirt.fill()
                }
            }
        }
        for side:Float in [-1,1] {
            let plate = SCNPlane(width:0.62,height:0.775)
            plate.materials = [marker]
            let node = SCNNode(geometry:plate)
            node.simdPosition = V3(side>0 ? 42.53 : -26.75,3.28,132.99)
            node.simdEulerAngles.y = -side*Float.pi/2
            root.addChildNode(node)
        }
        let posters = SCNNode()
        posters.name = eastPosters
        posters.isHidden = true
        root.addChildNode(posters)
        for s in world.signs {
            let east = s.text.hasPrefix("Hall event ") && s.pos.x>240
            (east ? posters : root).addChildNode(signNode(s))
        }
        addElevatorNodes(world, to: root)
        terminalMarkings(root)
        southYardMarkings(root)
        root.addChildNode(sawSculpture())
        root.addChildNode(treeNodes(world.trees,offset:world.treeSeedOffset))
        root.addChildNode(treeNodes(world.gardenTrees,scale:0.62))

        scene.background.contents = skyImage(zenith: rgb(0.105, 0.27, 0.60), horizon: rgb(0.78, 0.88, 0.96),
                                             ground: rgb(0.5, 0.53, 0.56), visibleSky: true)
        scene.lightingEnvironment.contents = skyImage(zenith: rgb(0.74, 0.82, 0.95), horizon: rgb(0.93, 0.93, 0.92),
                                                      ground: rgb(0.5, 0.48, 0.45), visibleSky: false)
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
        root.addChildNode(sideEntranceDoors(parking:true))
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
        for x in WestPassage.returns {
            let a = WestPassage.returnZ-WestPassage.returnHalf
            let b = WestPassage.returnZ+WestPassage.returnHalf
            let t = WestPassage.halfDepth
            shutters.prism(Poly.rect(x-t,x+t,a,b),y0:0.07,y1:WestPassage.returnHead)
            shutters.prism(Poly.rect(x-t-0.04,x+t+0.04,a,b),y0:0.06,y1:0.15)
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
        bool lateral = p.z < 133.0;
        float top = lateral ? 4.35 : 3.13;
        float shade = 0.63+0.37*smoothstep(0.0,0.58,min(p.y,top-p.y));
        if (lateral) {
            float edge = abs(p.z-128.95);
            shade *= 0.30*(1.0-0.77*smoothstep(2.55,3.55,edge));
        }
        if (abs(p.z-143.78)<0.24) {
            float dx = abs(p.x-(p.x>8.0 ? 31.0 : -14.7));
            float2 lamp = float2(dx-2.04,(p.y-1.38)*0.95);
            float pool = exp(-0.56*dot(lamp,lamp));
            _surface.emission.rgb += float3(0.205,0.163,0.112)*pool*shade*(1.0-0.18*ridge);
            shade *= (0.68+0.32*smoothstep(0.02,0.17,dx))*(0.46+0.18*pool);
            shade *= 1.0-0.55*smoothstep(3.46,4.04,dx);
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

    private static func sideEntranceDoors(parking:Bool = false) -> SCNNode {
        let bank = SCNNode()
        bank.name = parking ? "P3 sliders" : "Side entrance sliders"
        let glass = material(for:.westSash)
        let metal = material(for:.pierFrame)
        let stripe = material(for:.ivory)
        let origins = parking ? SouthGarage.connections.map {
            V3(SouthGarage.portalX,SouthGarage.heights[$0],SouthGarage.portalZ)
        } : [V3(SidePortal.line+0.12,World.deck,-SidePortal.center),V3(SidePortal.line+0.12,World.deck,SidePortal.center)]
        for origin in origins {
            let frame = SCNNode()
            frame.simdPosition = origin
            for direction:Float in [-1,1] {
                let leaf = SCNNode()
                let half = (parking ? SouthGarage.leaf : SidePortal.half)/2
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
                if parking { leaf.simdScale.y = 2.14/2.67 }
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
        if let sliders = root.childNode(withName:"P3 sliders",recursively:false) {
            for frame in sliders.childNodes {
                let t = SouthGarage.opening(eye:eye,level:frame.simdPosition.y)
                for (i,leaf) in frame.childNodes.enumerated() {
                    leaf.simdPosition.z = (i==0 ? -1 : 1)*SouthGarage.leaf*(0.5+t)
                }
            }
        }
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
        // The deck guard at order 10 is behind the belts from the aisle,
        // but in front of them from the shop galleries across the wells.
        if let glass = root.childNode(withName:"Galleria moving walk glass",recursively:false) {
            let order = abs(eye.z+3.825)<3.4 ? 11 : 9
            if glass.renderingOrder != order { glass.renderingOrder = order }
        }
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

    struct Frontage {
        let low, high: V3
    }

    static func frontageBounds(_ world:World) -> [Frontage] {
        world.reflectedFrontage.compactMap { range in
            guard !range.isEmpty else { return nil }
            var low = V3(repeating:Float.infinity), high = -low
            for part in world.prisms[range] {
                for p in part.pts {
                    low = simd_min(low,V3(p.x,part.y0,p.y))
                    high = simd_max(high,V3(p.x,part.y1,p.y))
                }
            }
            return Frontage(low:low,high:high)
        }
    }

    private static func skylineTables(_ skyline:[SkylineBlock]) -> String {
        // Fallback for a bundle without city context. Metal arrays
        // require a nonzero length, even when the loop is skipped.
        func table(_ name:String,_ row:(SkylineBlock)->String) -> String {
            let values = skyline.isEmpty ? "float4(0.0)" : skyline.map(row).joined(separator:",")
            return "const float4 \(name)[] = {\(values)};"
        }
        return table("frames") { "float4(\($0.center.x),\($0.center.y),\($0.axis.x),\($0.axis.y))" }
            + table("limits") { "float4(\($0.halfSize.x),\($0.halfSize.y),\($0.base),\($0.roof))" }
    }

    static func pierGlazing(_ skyline:[SkylineBlock],frontage:[Frontage] = []) -> SCNMaterial {
        let glazing = material(for:.pierPane,skyline:skyline,frontage:frontage)
        glazing.setValue(NSNumber(value:Float(1)),forKey:"nearReflection")
        // SceneKit adds its environment specular after the surface modifier.
        // Occlude that light too on glass sheltered by the conference arms.
        glazing.shaderModifiers?[.fragment] = """
        #pragma body
        float3 pierPoint = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
        float2 pierOffset = abs(pierPoint.xz-float2(0.8,0.0));
        float innerFace = min(pierOffset.x,pierOffset.y);
        // The west face of the South Gallery reflects the sky below
        // the projecting shelves. Keep the interior view transparent.
        float3 eyeP = scn_frame.inverseViewTransform[3].xyz;
        if (pierPoint.z>=229.0 && pierPoint.z<407.23 && pierPoint.x> -103.4 &&
            pierPoint.x< -101.5 && eyeP.x<pierPoint.x) {
            float highPane = step(14.9,pierPoint.y);
            float depth = mix(1.4,1.6,highPane);
            float lip = mix(9.0,20.32,highPane);
            float rise = (pierPoint.y-eyeP.y)/max(0.1,pierPoint.x-eyeP.x);
            float gap = lip-pierPoint.y-depth*max(0.0,rise);
            float skyView = smoothstep(-0.18,0.20,gap);
            float pane = floor((pierPoint.z-229.0)*110.0/178.0);
            float tint = fract(sin(pane*17.38)*132.7);
            float3 transmission = mix(float3(0.24,0.88,1.27),float3(0.074,0.74,1.58),highPane);
            float grazingSky = smoothstep(0.85,0.99,abs(normalize(pierPoint-eyeP).z));
            // The receding end picks up pale sky, strongest above the canopy.
            transmission += grazingSky*mix(float3(0.39,0.10,0.035),float3(0.29,0.13,0.13),highPane);
            float haze = smoothstep(0.956,0.991,abs(normalize(pierPoint-eyeP).z));
            transmission += haze*float3(0.34,0.21,0.12)*highPane;
            _output.color.rgb *= transmission*(0.86+0.28*tint)*mix(0.32,1.0,skyView);
        }
        if (innerFace>15.5 && innerFace<16.1 && max(pierOffset.x,pierOffset.y)<31.3 &&
            pierPoint.y>=5.59 && pierPoint.y<=27.31) {
            float shelter = smoothstep(13.0,23.0,pierPoint.y);
            _output.color.rgb *= mix(float3(0.83,0.89,0.94),float3(0.16,0.21,0.27),shelter);
        }
        """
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

    private static func material(for mat: Mat, skyline:[SkylineBlock] = [], frontage:[Frontage] = [], banks:[EastBank] = [], roofs:[EastRoof] = []) -> SCNMaterial {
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
            tiled(mineralFinish(base:(133,131,126),concrete:true),size:3.072)
            m.shaderModifiers = [.surface: """
            #pragma body
            float2 paved = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xz;
            float2 slab = paved/0.60;
            float2 joint = 0.5-abs(fract(slab)-0.5);
            float2 blur = clamp(fwidth(slab),float2(0.002),float2(0.5));
            float2 seam = 1.0-smoothstep(float2(0.0),blur+0.009,joint);
            seam *= min(float2(1.0),0.012/blur);
            float stain = sin(dot(floor(slab),float2(16.43,3.21)));
            _surface.diffuse.rgb *= (1.0-0.31*max(seam.x,seam.y))*(1.0+0.055*stain);
            """]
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
        case .yaguraFabric:
            m.name = "Yagura roof membrane"
            m.isDoubleSided = true
            m.diffuse.contents = rgb(0.86,0.87,0.89)
            m.roughness.contents = 0.85
            m.shaderModifiers = [.surface:"""
            #pragma arguments
            float transmitted;
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float x = abs(p.x+7.9);
            float t = abs(fract((p.z+231.0)*0.25)-0.5)*4.0;
            float rail = smoothstep(4.2,6.2,abs(p.z+175.41));
            float aboveRoof = smoothstep(0.0,0.22,scn_frame.inverseViewTransform[3].y-p.y);
            float seam = 1.0-smoothstep(0.014,0.032,abs(t-1.0));
            float border = smoothstep(0.05,0.29,min(2.275-x,2.0-t));
            float shade = mix(0.31,1.0,border)*mix(0.38,1.0,smoothstep(0.045,0.18,t));
            _surface.diffuse.rgb *= (1.0-0.12*seam)*(0.67+0.33*rail);
            _surface.emission.rgb += transmitted*float3(0.47,0.386,0.27)*rail*(1.0-aboveRoof)*shade*(1.0-0.32*seam);
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"transmitted")
        case .bridgeScreen:
            m.diffuse.contents = rgb(0.56,0.62,0.64)
            m.transparency = 0.88
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.38
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 weave = float2(p.z+p.y,p.z-p.y)*16.0;
            float2 pixel = max(fwidth(weave),float2(0.008));
            float2 wire = 1.0-smoothstep(float2(0.055)-pixel*0.5,float2(0.055)+pixel*0.5,abs(fract(weave)-0.5));
            wire = mix(wire,float2(0.11),smoothstep(float2(0.13),float2(0.55),pixel));
            _surface.diffuse.a = 1.0-(1.0-wire.x)*(1.0-wire.y);
            """]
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
            tiled(mineralFinish(base:(207,171,121)),size:2.4)
            m.shaderModifiers = [.surface: """
            #pragma body
            float2 sand = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xz;
            // Faded edges where the aggregate meets the cross bands.
            float crossBand = abs(fract((sand.y-104.0)/5.0)-0.5)*5.0;
            float edgeWear = smoothstep(1.73,2.13,crossBand);
            float variation = sin(floor((sand.y-104.0)/5.0)*13.17);
            _surface.diffuse.rgb *= 1.0-0.19*edgeWear+0.047*variation;
            """]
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
            m.name = "Ariake channel"
            // Reflect the same oriented city volumes as the tower windows.
            // The shorter wave bands fade individually at their pixel limit.
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 channelPos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 sea = channelPos.xz;
            float2 footprint = fwidth(sea);
            float fine = 1.0-smoothstep(0.08,0.36,length(footprint));
            float midWave = 1.0-smoothstep(0.29,1.46,length(footprint));
            float swell = 1.0-smoothstep(1.4,7.5,length(footprint));
            // Deform the wind bands with smooth random fields on rotated
            // grids. Independent slopes avoid a lattice of identical glints.
            float2 uvWave = float2(dot(sea,float2(0.54,0.19)),dot(sea,float2(-0.09,0.25)));
            float3 field = float3(0.0);
            for (int band=0;band<3;++band) {
                float2 cell = floor(uvWave);
                float2 w = fract(uvWave);
                w = w*w*(3.0-2.0*w);
                float baseHash = dot(cell,float2(1.0,157.0));
                float4 seed = fract((baseHash+float4(0,1,157,158))*0.1031);
                seed *= seed+33.33;
                seed *= seed+seed;
                float4 corners = fract(seed)*2.0-1.0;
                field[band] = mix(mix(corners.x,corners.y,w.x),mix(corners.z,corners.w,w.x),w.y);
                uvWave = float2(2.43*uvWave.x+1.92*uvWave.y,2.43*uvWave.y-1.92*uvWave.x);
            }
            float bend = sin(dot(sea,float2(0.19,0.042)))+sin(dot(sea,float2(-0.048,0.23)));
            float longWave = swell*(field.x+0.35*sin(dot(sea,float2(0.69,0.17))+bend+field.x));
            float crossing = midWave*(field.y+0.42*sin(dot(sea,float2(2.83,0.81))+2.8*longWave+field.y));
            float capillary = fine*(field.z+0.57*sin(dot(sea,float2(13.7,3.21))+2.1*crossing+field.z));
            float3 tilt = float3(0.021*longWave+0.036*crossing+0.072*capillary,0.0,
                                 0.035*crossing-0.047*capillary-0.018*longWave);
            _surface.normal = normalize(_surface.normal+(scn_frame.viewTransform*float4(tilt,0.0)).xyz);
            _surface.diffuse.rgb *= 1.0+0.095*longWave+0.12*crossing+0.14*capillary;
            """, .fragment: """
            #pragma body
            float3 point = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 viewRay = normalize(point-scn_frame.inverseViewTransform[3].xyz);
            float3 waveN = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float grazing = 1.0-smoothstep(0.015,0.53,-viewRay.y);
            if (point.y<0.0 && waveN.y>0.8) {
                // Diffuse shade under the park coping and at the ferry basin.
                float shore = (1.0-smoothstep(0.0,3.8,abs(point.x+140.0)))
                            *smoothstep(-10.0,-7.0,point.z)*(1.0-smoothstep(403.0,406.0,point.z));
                float3 tint = float3(0.47,0.70,0.98);
                if (grazing>0.0) {
                    float3 ray = reflect(viewRay,normalize(mix(float3(0,1,0),waveN,0.45)));
                    // At grazing angles a pixel spans several waves. Break
                    // up distant silhouettes in angular space and soften
                    // the transition into the haze above the waterline.
                    float unresolved = 1.0-smoothstep(0.012,0.10,-viewRay.y);
                    float bearing = dot(viewRay.xz,float2(19.0,-13.0));
                    float streak = sin(1060.0*viewRay.y+bearing+1.4*sin(247.0*viewRay.y-2.1*bearing))
                                 +0.6*sin(641.0*viewRay.y-3.7*bearing);
                    ray.xz += float2(-ray.z,ray.x)*0.014*streak*unresolved;
                    ray.y += 0.026*streak*unresolved;
                    float flecks = sin(873.0*viewRay.y+29.1*bearing+1.6*streak)
                                 +0.57*sin(509.0*viewRay.y-37.4*bearing+streak);
                    tint *= 1.0+(0.053*streak+0.071*flecks)*unresolved;
                    float nearest = 2000.0;
                    \(skylineTables(skyline))
                    for (int i=0; i<\(skyline.count); ++i) {
                        float4 frame = frames[i], box = limits[i];
                        float2 side = float2(-frame.w,frame.z);
                        float2 delta = frame.xy-point.xz;
                        float2 offset = float2(dot(delta,frame.zw),dot(delta,side));
                        float2 dir = float2(dot(ray.xz,frame.zw),dot(ray.xz,side));
                        float2 inv = select(float2(-1.0),float2(1.0),dir>=0.0)/max(abs(dir),float2(0.00001));
                        float2 span = box.xy*abs(inv);
                        float2 front = offset*inv-span, back = offset*inv+span;
                        float hit = max(front.x,front.y);
                        float height = point.y+hit*max(0.0,ray.y);
                        if (hit>0.0 && hit<nearest && hit<min(back.x,back.y) && height<box.w && height>box.z-1.0) {
                            nearest = hit;
                            float face = front.x>front.y ? abs(dir.x) : abs(dir.y);
                            float3 building = mix(float3(0.24,0.37,0.52),float3(0.94,0.86,0.73),face*face);
                            tint = mix(building,float3(0.47,0.70,0.98),0.24*unresolved);
                        }
                    }
                }
                float relief = clamp(1.0+1.9*waveN.x-1.2*waveN.z,0.67,1.37);
                _output.color.rgb *= mix(float3(0.86,1.02,1.07),tint*relief,grazing)*(1.0-0.43*shore);
            }
            """]
        case .ground: panel(rgb(0.5, 0.5, 0.5), rgb(0.46, 0.46, 0.46), size: 12, noise: 0.0315, roughness: 0.95)
        case .whiteAuto:
            m.diffuse.contents = rgb(0.83,0.84,0.85)
            m.roughness.contents = 0.24
            m.metalness.contents = 0.28
        case .terminalRoad:
            tiled(mineralFinish(base:(107,105,101)),size:3.072)
            m.roughness.contents = 0.94
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 lane = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            if (lane.x < -81.0 && lane.z > -49.0 && lane.z < -41.0) {
                float t = lane.z+0.07*sin(lane.x*0.56);
                float rut = min(abs(abs(t+46.45)-0.91),abs(abs(t+42.83)-0.83));
                float traffic = exp(-rut*rut*7.5)*smoothstep(81.0,93.0,-lane.x);
                _surface.diffuse.rgb *= 1.0-0.19*traffic;
                _surface.roughness *= 1.0-0.13*traffic;
            }
            """]
        case .garageRoof:
            panel(rgb(0.73,0.74,0.73),rgb(0.67,0.68,0.67),size:4.725,lineWidth:1.4,noise:0.042,roughness:0.87)
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            // Parallel tyre paths around both half-round ends of the loop.
            float2 delta = p.xz-float2(clamp(p.x,-74.0,-22.0),415.45);
            float track = abs(abs(length(delta)-8.55)-1.65)-0.75;
            float traffic = exp(-track*track*5.4);
            float wear = sin(2.13*p.x+0.37*p.z)*sin(1.62*p.z+0.43*p.x);
            float edge = min(min(p.x+92.0,-5.0-p.x),min(p.z-397.0,429.0-p.z));
            _surface.diffuse.rgb *= (1.0-0.105*traffic+0.027*wear)*(0.73+0.27*smoothstep(0.16,0.86,edge));
            """]
        case .lotAsphalt:
            panel(rgb(0.36,0.37,0.375),rgb(0.35,0.36,0.37),size:4.7,lineWidth:1,noise:0.066,roughness:0.96)
        case .lotStripe:
            m.diffuse.contents = rgb(0.86,0.855,0.785)
        case .asphalt:
            tiled(mineralFinish(base:(86,87,90)),size:3.072)
            m.roughness.contents = 0.93
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 st = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            if (st.y < 0.08 && st.z > -145.0 && st.z < -22.0 && abs(st.x+111.7)<5.65) {
                float center = mix(-111.8,-111.6,smoothstep(-63.0,-30.0,st.z));
                float dx = abs(st.x-center);
                float track = abs(dx-2.48)-0.89;
                float worn = exp(-track*track*5.0);
                float grain = _surface.diffuse.g;
                float paint = 1.0-smoothstep(0.04,0.075+fwidth(dx),dx);
                float fade = smoothstep(-145.0,-139.0,st.z)*(1.0-smoothstep(-29.0,-22.0,st.z));
                float fleck = smoothstep(0.048,0.14,grain+0.025*sin(st.z*1.36));
                _surface.diffuse.rgb *= 1.0+fade*(0.28-0.18*worn-0.34*smoothstep(4.85,5.5,dx));
                _surface.diffuse.rgb += float3(0.35,0.34,0.31)*paint*fade*fleck;
            }
            """]
        case .paving: panel(rgb(0.54, 0.52, 0.48), rgb(0.43, 0.41, 0.38), size: 2.4, lineWidth: 2, noise: 0.036)
        case .galleriaShade, .entranceShade:
            // Diffuse daylight through the fabric fades near the metal tracks.
            let cloth = bitmap(width:256,height:256) { _ in
                for i in 0..<256 {
                    let u = CGFloat(i)/255
                    let light = mat == .entranceShade
                        ? 0.61 + 0.145*pow(max(0,sin(.pi*u)),0.38)
                        : 0.48 + 0.41*pow(sin(.pi*u),0.55)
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
            m.emission.intensity = mat == .entranceShade ? 0.145 : 0.34
            if mat == .entranceShade {
                m.name = "Entrance Hall fabric"
                m.shaderModifiers = [.surface: """
                #pragma body
                float2 uv = _surface.diffuseTexcoord;
                float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
                float side = smoothstep(6.4,9.35,abs(p.z+4.15));
                float hem = min(uv.x,1.0-uv.x);
                float rolled = smoothstep(0.0,0.032,hem);
                float tone = (0.77+0.23*rolled)*(1.0-0.19*side);
                _surface.diffuse.rgb *= tone*float3(1.04,0.975,0.952);
                _surface.emission.rgb *= tone;
                """]
            }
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
            // The upper lights are tinted beneath the projecting header.
            // A reflected ray through the far gallery duct sees sheet metal.
            float head = smoothstep(7.38,8.50,p.y);
            float ductY = p.y+ray.y*(22.78/max(0.6,facing));
            float duct = 1.0-smoothstep(0.46,0.58+blur,abs(ductY-10.205));
            light *= (1.0-0.92*head)*(1.0-0.88*duct);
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
            tiled(mineralFinish(base:(189,188,181),concrete:true),size:3.072)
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
        case .yaguraLamp:
            m.diffuse.contents = rgb(0.96,0.93,0.81)
            m.emission.contents = rgb(0.59,0.56,0.49)
        case .warningStuds:
            tiled(bitmap(width:128,height:128) { rect in
                rgb(0.38,0.36,0.32).setFill()
                rect.fill()
                for x in stride(from:0,to:128,by:32) {
                    for y in stride(from:0,to:128,by:32) {
                        rgb(0.21,0.2,0.18).setFill()
                        NSBezierPath(ovalIn:CGRect(x:x+7,y:y+5,width:19,height:19)).fill()
                        rgb(0.89,0.81,0.59).setFill()
                        NSBezierPath(ovalIn:CGRect(x:x+6,y:y+9,width:17,height:17)).fill()
                    }
                }
            },size:0.2)
        case .forecourtStone, .walkBrick:
            let walk = mat == .walkBrick
            tiled(bitmap(width:768,height:768) { rect in
                rgb(0.31,0.30,0.28).setFill()
                rect.fill()
                for row in 0..<12 {
                    for col in -1..<12 {
                        let x = col*64 + (walk && !row.isMultiple(of:2) ? 32 : 0)
                        let tone = CGFloat((row*13+col*37+row*col*19+88)%43)/540
                        let v:CGFloat = (walk ? 0.48 : 0.757)+tone
                        rgb(v,v-0.017,v-0.042).setFill()
                        CGRect(x:x,y:row*64,width:walk ? 62 : 63,height:walk ? 62 : 63).fill()
                    }
                }
            },size:walk ? 2.4 : 3.6)
            m.roughness.contents = 0.83
            if !walk {
                m.shaderModifiers = [.surface: """
                #pragma body
                float3 w = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
                float x = abs(w.x-1.0);
                float z = abs(fract((w.z+251.0)/9.6+0.5)-0.5)*9.6;
                float stripe = min(abs(x-4.8),z);
                float fade = max(0.003,fwidth(stripe));
                float band = 1.0-smoothstep(0.21-fade,0.21+fade,stripe);
                _surface.diffuse.rgb *= mix(float3(1.0),float3(0.45,0.49,0.55),band);
                """]
            }
        case .yaguraGrip:
            m.diffuse.contents = rgb(0.39,0.365,0.34)
            m.roughness.contents = 0.84
        case .yaguraStep:
            // Each riser is one course high. Three tile rows fill a tread.
            m.diffuse.contents = rgb(0.79,0.77,0.73)
            m.roughness.contents = 0.82
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 n = abs((scn_frame.inverseViewTransform * float4(_surface.normal,0.0)).xyz);
            float x = abs(p.x-1.0);
            float along = (p.z+250.8)*7.5;
            float across = (p.x-1.0)/0.15556;
            float rise = p.y*(36.0/5.6);
            float2 g = n.y>0.7 ? float2(across,along) : float2(n.z>0.7 ? across : along,rise);
            float2 line = abs(fract(g+0.5)-0.5);
            float2 fw = max(fwidth(g),float2(0.001));
            float2 seam = (1.0-smoothstep(float2(0.006),fw+0.024,line))*min(float2(1.0),0.052/fw);
            float variation = fract(sin(dot(floor(g),float2(23.3,57.9)))*134.59);
            float patina = 0.91+0.14*variation;
            float margin = smoothstep(6.15,6.46,x)*(1.0-smoothstep(6.46,6.51,x));
            float track = smoothstep(0.16,0.23,x)*(1.0-smoothstep(6.44,6.52,x));
            float finish = (1.0-0.69*max(seam.x,seam.y))*(1.0-0.49*margin);
            _surface.diffuse.rgb *= patina*finish*(1.06-0.21*track);
            """]
        case .yaguraTile:
            panel(rgb(0.75,0.74,0.705),rgb(0.36,0.355,0.34),size:0.194,lineWidth:9,noise:0.035)
        case .bridgeTile:
            m.name = "Yagura bridge paving"
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.3,0.29,0.27).setFill()
                rect.fill()
                for i in 0..<16 {
                    for j in 0..<16 {
                        let base: CGFloat = j < 4 ? 0.39 : 0.665
                        let variation = (i*17 + j*7 + i*j*11) % 23
                        let value = base + CGFloat(variation)*0.003
                        rgb(value,value-0.009,value-0.032).setFill()
                        CGRect(x:i*32,y:j*32,width:30,height:30).fill()
                    }
                }
            },size:2.4)
            m.roughness.contents = 0.83
            // Additional skylight occlusion at the planter rims, curb and
            // metal feet. The deck mask already handles the direct sun.
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 q = abs(p.xz-float2(0.6,-175.0));
            float curb = max(abs(q.x-5.76)-0.53,max(7.4-q.y,q.y-33.36));
            if (q.y>33.36) { curb = length(q-float2(5.76,33.36))-0.53; }
            float edge = min(abs(curb),abs(q.x-10.34));
            float shade = 1.0-0.48*exp(-edge*10.0)*(1.0-smoothstep(5.65,5.75,p.y));
            float2 delta = abs(q-float2(5.76,33.24))-float2(0.19,0.18);
            float base = length(max(delta,float2(0.0)));
            float planter = max(abs(q.x-5.45)-0.22,max(21.54-q.y,q.y-32.48));
            shade *= 1.0-0.54*exp(-base*9.0)-0.39*exp(-max(planter,0.0)*8.0);
            float2 post = float2(min(abs(p.x+9.63),abs(p.x+6.17)),4.0*abs(fract((p.z+231.0)/4.0+0.5)-0.5));
            shade *= 1.0-0.59*exp(-max(length(post)-0.18,0.0)*6.0);
            _surface.diffuse.rgb *= float3(0.96,0.945,0.92)*shade;
            """]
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
            float3 officeP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float h = officeP.y;
            // Carry the cove through Room 6 to each end wall. The second
            // bank mirrors the first at x=8.3 (westSecondFloor).
            if (abs(officeP.z-144.42)<0.035 && abs(officeP.x-8.3)<39.71 && h>5.59 && h<9.02) {
                float strip = exp(-2.55*abs(h-9.0));
                // West 1 loses the direct roof light as the gallery turns
                // into the side aisle. Keep the cove itself luminous.
                float daylight = 1.0-0.68*smoothstep(32.5,45.5,officeP.x);
                _surface.diffuse.rgb *= 0.34*daylight;
                _surface.emission.rgb = float3(1.0,0.89,0.75)*(0.037*daylight+0.32*strip);
            }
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
            float2 tile = float2(sp.x+49.5,sp.z-322.0);
            bool upper = sp.y>14.0;
            float2 pitch = upper ? float2(10.0,12.0) : float2(61.0/12.0,6.0);
            float2 origin = upper ? tile : tile-float2(0.605,0.0);
            float2 grid = (fract(origin/pitch+0.5)-0.5)*pitch;
            float2 spread = grid/pitch;
            float lux = exp(-5.4*dot(spread,spread));
            // Select the hall at the reflected hit rather than at the eye.
            // Rays can cross the open partition in the centre of the pair.
            float2 hit = origin-toEye.xz*(upper ? 13.01 : 12.23)/max(toEye.y,0.5);
            float2 lamp = (fract(hit/pitch+0.5)-0.5)*pitch;
            float lampZ = abs(abs(hit.y)-reflectionSpan);
            float limit = upper ? 1.0-smoothstep(22.0,25.0,max(abs(hit.x),lampZ*0.82))
                                : (1.0-smoothstep(26.0,27.8,abs(hit.x+61.0/24.0)))
                                  *(1.0-smoothstep(35.5,37.0,lampZ));
            lamp.y = abs(lamp.y)-(upper ? 0.79 : 0.76);
            float gloss = limit*exp(-dot(lamp,lamp)*(upper ? 0.15 : 0.39));
            float wear = sin(dot(tile,float2(0.58,0.19))+sin(tile.y*0.67))+cos(dot(tile,float2(-0.31,0.78)));
            _surface.diffuse.rgb *= 0.98+0.095*lux+0.024*wear;
            if (\(lid ? "true" : "false")) {
                float tone = sin(dot(floor(sp.xz+0.4),float2(5.75,8.4)));
                _surface.diffuse.rgb *= 1.0+0.054*tone;
                _surface.emission.rgb += float3(0.13,0.15,0.18)*gloss;
            } else {
                _surface.emission.rgb += float3(0.035,0.041,0.053)*gloss;
                // Broad diffuse return from both banks on the sealed floor.
                float grazing = 1.0-smoothstep(0.025,0.42,normalize(toEye).y);
                float wash = (upper ? 0.165 : 0.108)*(0.42+0.58*grazing);
                _surface.emission.rgb += float3(0.94,0.96,1.0)*wash;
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
                // About 48 ribs across a 960 mm cover. Filter the bright
                // crests and dark flanks together along grazing sightlines.
                tiled(eastTreadImage(),size:1.28)
                m.roughness.contents = 0.61
                m.metalness.contents = 0.24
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
                float path = mix(gridP.x,gridP.y,longitudinal)/0.75;
                float plate = floor(path);
                float lane = floor(mix(gridP.y,gridP.x,longitudinal)+0.5);
                float seed = fract(sin(plate*7.23+lane*5.71)*1349.17);
                float tint = 0.93+0.14*seed;
                // Occasional pale strips of adhesive and a darker seam.
                float residue = (1.0-smoothstep(0.09,0.125,abs(fract(path)-0.19))) * step(0.912,seed);
                float wear = smoothstep(0.26,0.75,_surface.diffuse.r);
                _surface.diffuse.rgb = mix(_surface.diffuse.rgb,float3(0.66,0.65,0.62),residue*(0.24+0.28*wear));
                _surface.diffuse.rgb *= tint*(1.0-0.72*fade*(1.0-detail));
                _surface.roughness += 0.15*residue;
            } else {
                // Broken stand layout marks aligned to the floor grid.
                // Vary their positions independently of the 8 m slab tile.
                float2 block = floor(gridP/3.0);
                float2 jitter = fract(sin(float2(dot(block,float2(14.1,73.4)),
                                                  dot(block,float2(34.7,9.2))))*14782.6);
                float2 p = fract(gridP/3.0)*3.0-0.65-1.7*jitter;
                if (jitter.x>0.5) p = p.yx;
                float2 q = abs(p);
                float soften = clamp(max(fwidth(gridP.x),fwidth(gridP.y)),0.002,0.09);
                float bar = max(abs(q.x-0.109)-0.014,q.y-0.13);
                float link = max(q.x-0.116,q.y-0.012);
                float mark = 1.0-smoothstep(-soften,soften,min(bar,link));
                float pigment = smoothstep(0.34,0.57,_surface.diffuse.r);
                float worn = smoothstep(0.62,0.89,jitter.y)*(1.0-smoothstep(0.014,0.075,soften));
                _surface.diffuse.rgb *= 1.0-mark*worn*(0.63-0.51*pigment);
                _surface.diffuse.rgb *= float3(1.047,1.022,0.984);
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
            float blur = \(cover ? "0.62" : "1.19");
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
                (float3(0.21,0.19,0.155)+float3(0.39,0.325,0.215)*bayLight));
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
            float2 pane = abs(fract(float2(3.0*(q.x-q.y),q.x+q.y)/5.5)-0.5);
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
                        let beam = 0.76*exp(-15*r*r)+0.42*exp(-4.5*r*r)
                        rgb(min(1,beam),min(1,beam*0.94),beam*0.79).setFill()
                    } else { rgb(v*0.9,v*0.93,v).setFill() }
                    NSBezierPath(ovalIn:rect.insetBy(dx:CGFloat(i),dy:CGFloat(i))).fill()
                }
            }
        case .eventPanel:
            m.name = "Event Plaza housing panels"
            m.diffuse.contents = rgb(0.82,0.824,0.81)
            m.roughness.contents = 0.57
            m.metalness.contents = 0.12
            m.isDoubleSided = true
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float foot = max(0.0,p.y-5.6);
            float shadow = 1.0-0.23*exp(-foot*1.7);
            float top = p.x < -80.0 ? 17.76 : 17.42;
            float row = floor((p.y-5.6)*10.0/(top-0.065-5.6));
            float grain = fract(sin(dot(floor(p*145.0),float3(4.27,1.63,5.18)))*174.53);
            float finish = 0.988+0.018*fract(sin(4.37*row)*29.8)+0.016*grain;
            _surface.diffuse.rgb *= finish*shadow*(1.0-0.17*exp(-abs(top-0.065-p.y)*14.0));
            """]
        case .eastOuterGlass:
            let crowns = roofs.map { roof in
                let x = (roof.x0+roof.x1)/2, z = (roof.z0+roof.z1)/2
                return "float4(\(x),\(z),\(roof.cap),\(roof.peak))"
            }.joined(separator:",")
            let radii = roofs.map { String($0.capRadius) }.joined(separator:",")
            m.name = "East outer lantern glass"
            m.lightingModel = .constant
            m.isDoubleSided = false
            m.diffuse.contents = NSColor.white
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float roofReflection;
            float cityReflection;
            float hallReflection;
            #pragma body
            float2 uv = _surface.diffuseTexcoord;
            float3 eyeRay = normalize((scn_frame.inverseViewTransform*float4(_surface.position,0.0)).xyz);
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 ray = reflect(eyeRay,n);
            float facing = saturate(dot(ray,n));
            float along = dot(ray,float3(n.z,0.0,-n.x));
            float cell = floor((uv.x+22.5)/2.25);
            float pane = fract(sin(cell*17.27+dot(n,float3(7.0,0.0,13.0)))*423.7);
            float localX = uv.x+22.5-cell*2.25;
            float edge = min(min(localX-0.095,2.25-localX),min(uv.y,1.66-uv.y));
            float aa = max(0.001,max(fwidth(uv.x),fwidth(uv.y)));
            // Intersect the reflected ray with the 2.30 in 22.5 fall.
            // Rays that miss the upper diamond can reach the low corners.
            float down = -ray.y-facing*(2.30/22.5)+0.009*(pane-0.5);
            float t = (uv.y+0.92)/max(0.001,down);
            float x = 22.5+facing*t;
            float z = abs(uv.x+along*t);
            float upper = 1.0-smoothstep(44.5,45.5,x+z);
            float farT = (uv.y+4.27)/max(0.001,down);
            float farEdge = max(22.5+facing*farT,abs(uv.x+along*farT));
            float metal = max(upper,1.0-smoothstep(44.0,46.0,farEdge));
            float3 sky = mix(float3(0.56,0.68,0.76),float3(0.14,0.34,0.61),smoothstep(0.0,0.65,ray.y));
            float3 horizon = mix(float3(0.16,0.20,0.23),sky,smoothstep(-0.09,0.04,ray.y));
            float3 sheet = float3(0.62,0.63,0.61)*(0.78+0.22*upper);
            // Trace from each pane to the same oriented building volumes
            // as the conference piers. The local roof masks distant hits.
            if (metal<1.0 && ray.y > -0.32 && ray.y < 0.65) {
                float3 pos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                float2 sight = ray.xz+float2(-ray.z,ray.x)*(pane-0.5)*0.005;
                float nearest = 2000.0;
                float3 background = horizon;
                \(skylineTables(skyline))
                for (int j=0; j<\(skyline.count); ++j) {
                    float4 f = frames[j], box = limits[j];
                    float2 side = float2(-f.w,f.z);
                    float2 delta = f.xy-pos.xz;
                    float2 offset = float2(dot(delta,f.zw),dot(delta,side));
                    float2 dir = float2(dot(sight,f.zw),dot(sight,side));
                    float2 inv = select(float2(-1.0),float2(1.0),dir>=0.0)/max(abs(dir),float2(0.00001));
                    float2 entry = offset*inv-box.xy*abs(inv);
                    float2 exitT = offset*inv+box.xy*abs(inv);
                    float hit = max(entry.x,entry.y);
                    float height = pos.y+hit*ray.y;
                    if (hit>0.0 && hit<nearest && hit<min(exitT.x,exitT.y) && height>=box.z && height<=box.w) {
                        nearest = hit;
                        float incidence = entry.x>entry.y ? abs(dir.x) : abs(dir.y);
                        float floorBand = smoothstep(0.28,0.48,abs(fract((box.w-height)/3.8)-0.5));
                        float3 facade = float3(0.13,0.19,0.24)*(0.56+0.52*incidence)+0.095*floorBand;
                        background = mix(horizon,mix(facade,sky,0.36*smoothstep(150.0,1100.0,hit)),cityReflection);
                    }
                }
                const float4 crowns[] = {\(crowns.isEmpty ? "float4(0.0)" : crowns)};
                const float radii[] = {\(radii.isEmpty ? "1.0" : radii)};
                for (int j=0; j<\(roofs.count); ++j) {
                    float4 crown = crowns[j];
                    float2 offset = crown.xy-pos.xz;
                    if (max(abs(offset.x),abs(offset.y))<23.0) continue;
                    // Intersect the square lantern and the raised diamond
                    // in its diagonal axes. Clip the ridge by all four slopes.
                    for (int tier=0; tier<2; ++tier) {
                        float2 d = tier==0 ? sight : float2(sight.x+sight.y,sight.x-sight.y);
                        float2 o = tier==0 ? offset : float2(offset.x+offset.y,offset.x-offset.y);
                        float width = tier==0 ? 22.5 : radii[j];
                        float2 inv = select(float2(-1.0),float2(1.0),d>=0.0)/max(abs(d),float2(0.00001));
                        float2 start = o*inv-width*abs(inv), stop = o*inv+width*abs(inv);
                        float hit = max(start.x,start.y), endT = min(stop.x,stop.y);
                        float y = pos.y+hit*ray.y;
                        if (hit<0.0 || hit>=endT || hit>=nearest || y<28.1) continue;
                        float3 finish;
                        if (tier==0) {
                            if (y>\(EastRoof.shoulder)) continue;
                            float2 p = abs(hit*d-o);
                            float frame = smoothstep(0.43,0.5,abs(fract((min(p.x,p.y)+22.5)/2.25)-0.5));
                            finish = y>29.02 && y<30.68 ? float3(0.07,0.105,0.13)+0.09*frame : float3(0.24,0.25,0.26);
                        } else {
                            float slope = (crown.w-crown.z)/width;
                            // Inside the pyramid, height plus the fall in
                            // each signed diagonal cannot exceed the peak.
                            float4 speeds = ray.y+slope*float4(d,-d);
                            float4 gaps = crown.w-pos.y+slope*float4(o,-o);
                            for (int face=0; face<4; ++face) {
                                float rate = speeds[face];
                                if (rate>0.00001) endT = min(endT,gaps[face]/rate);
                                else if (rate< -0.00001) hit = max(hit,gaps[face]/rate);
                                else if (gaps[face]<0.0) endT = -1.0;
                            }
                            if (hit>=endT || hit>=nearest) continue;
                            finish = y>crown.z ? float3(0.78,0.77,0.72) : float3(0.20,0.21,0.22);
                        }
                        nearest = hit;
                        background = mix(background,finish,hallReflection);
                    }
                }
                horizon = background;
            }
            float3 reflected = mix(horizon,sheet,metal);
            float fresnel = 0.17+0.62*pow(1.0-facing,5.0);
            float topShade = 1.0-0.48*exp(-max(0.0,1.66-uv.y)*6.0);
            float3 glass = float3(0.044,0.072,0.087)*(0.89+0.22*pane);
            glass += reflected*roofReflection*fresnel*(0.94+0.12*pane);
            float seal = (1.0-smoothstep(0.012,0.032+0.5*aa,edge))*min(1.0,0.042/aa);
            _surface.diffuse.rgb = glass*topShade*(1.0-0.74*seal);
            """]
            for key in ["roofReflection","cityReflection","hallReflection"] {
                m.setValue(NSNumber(value:Float(1)),forKey:key)
            }
        case .eastClerestory:
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.955,0.975,1)
            m.emission.contents = rgb(0.69,0.78,0.93)
        case .eastFold:
            m.name = "East folded metal"
            m.isDoubleSided = true
            m.diffuse.contents = rgb(0.79,0.79,0.77)
            m.roughness.contents = 0.58
            m.metalness.contents = 0.12
            m.shaderModifiers = [.surface: """
            #pragma body
            float2 p = abs(_surface.diffuseTexcoord);
            float3 normal = abs((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float r = max(p.x,p.y);
            float d = p.x+p.y;
            float h = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).y;
            float stepDist = (h>30.9 ? (h>32.1 ? d-23.12 : d-22.5) : d-45.0)*0.707107;
            float shadow = stepDist>0.0 ? exp(-stepDist*0.73) : 0.0;
            float run = min(p.x,p.y);
            float aa = max(0.002,fwidth(run));
            float rib = abs(fract(run/0.5625+0.5)-0.5)*0.5625;
            float seam = (1.0-smoothstep(0.007,0.017+aa,rib))*(1.0-smoothstep(0.11,0.45,aa));
            float sheet = 0.99+0.018*sin(floor(run/2.25)*17.43);
            float wall = 1.0-smoothstep(0.12,0.35,normal.y);
            float foot = max(0.0,r-22.5);
            float recess = (h<29.0 && r>22.5) ? exp(-foot*0.84) : 0.0;
            float gain = sheet*(1.0-0.24*seam)*(1.0-0.38*shadow-0.28*recess);
            _surface.diffuse.rgb *= mix(float3(gain),float3(0.46,0.49,0.53),wall);
            """]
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
            // Only the recessed back walls of the loading galleries face
            // the 4.60 m downlights. Preserve the lobby-side treatment.
            bool yard = abs(wall.z)>100.0;
            float h = max(0.0,(yard ? 4.60 : 4.32)-wall.y);
            float dx = (fract(wall.x/3.12)-0.5)*3.12;
            float wash = exp(-dx*dx/(0.29+0.33*h)-0.55*h);
            _surface.diffuse.rgb *= (0.74+0.26*smoothstep(0.0,0.65,h))*smoothstep(-0.2,0.29,wall.y);
            _surface.emission.rgb += float3(0.37,0.295,0.18)*wash;
            if (yard) {
                // A broad reflected component fills in the wall between
                // the narrow pools on the 3.12 m pitch in eastYardRooms.
                float spread = exp(-dx*dx/(0.91+0.44*h));
                float fill = (0.53+0.47*spread)*smoothstep(0.14,0.80,wall.y);
                _surface.emission.rgb += float3(0.235,0.171,0.064)*fill;
            }
            """]
        case .eastLining:
            panel(rgb(0.7,0.695,0.66),rgb(0.55,0.55,0.53),size:2.3,lineWidth:2,noise:0.025)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float pool = 0.85+0.15*cos(p.x*0.96);
            _surface.emission.rgb += float3(0.54,0.51,0.45)*pool*exp(-0.49*max(0.0,p.y-12.52));
            _surface.diffuse.rgb *= 1.0-0.56*smoothstep(15.1,16.83,p.y);
            // On the East 1 loading elevation the three broad pools
            // above each register bank fade into shadow at the truss seat.
            // This material is the vertical lining, separate from the roof.
            if (abs(p.z)>100.0) {
                float origin = p.z>0.0 ? 233.5 : 278.5;
                float offset = abs(fract((p.x-origin)/90.0)*90.0-45.0);
                float poolPhase = (41.90-offset)*(3.0/38.38);
                float broad = 0.5-0.5*cos(6.2831853*poolPhase);
                float shadow = smoothstep(12.62,16.62,p.y);
                float gain = (0.61+0.39*broad)*(1.0-0.67*shadow);
                _surface.diffuse.rgb *= gain;
                _surface.emission.rgb *= float3(1.0,0.97,0.88)*gain;
            }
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
                // Match the stagger and the four starts in southTimberCourses.
                bool upper = pos.y>15.0;
                float start = upper ? (pos.z<320.0 ? 267.21 : 337.88) : (pos.z<325.6 ? 255.0 : 325.6);
                float row = (pos.y-(upper ? 17.62 : 8.22))/0.29;
                float2 cell = float2((pos.z-start)/0.166-0.5*fmod(floor(row),2.0),row);
                float2 uv = fract(cell);
                float variation = fract(sin(dot(floor(cell),float2(37.1,9.4)))*1432.4);
                float proud = 1.0-fmod(abs(floor(cell.x)+floor(row)),2.0);
                float lip = smoothstep(0.0,0.14,uv.y);
                float edge = smoothstep(0.01,0.17,min(uv.x,1.0-uv.x));
                float relief = (0.69+0.31*lip)*(0.68+0.32*edge)*(0.74+0.26*proud);
                float drop = (upper ? 19.07 : 11.12)-pos.y;
                float wash = exp(-pow(abs(drop-0.32)*1.58,2.0))+0.18*exp(-abs(drop)*0.7);
                float3 wood = _surface.diffuse.rgb*float3(0.87,0.97,0.84)*(0.81+0.32*variation);
                _surface.diffuse.rgb = wood*relief;
                _surface.emission.rgb += wood*relief*0.18+float3(0.86,0.51,0.205)*wash*relief;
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
        case .southSeat:
            m.diffuse.contents = rgb(0.89,0.865,0.81)
            m.roughness.contents = 0.42
            m.shaderModifiers = [.surface: """
            #pragma body
            float seatY = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).y;
            float bounce = smoothstep(5.72,6.04,seatY);
            _surface.diffuse.rgb *= 0.48+0.52*bounce;
            _surface.emission.rgb += float3(0.15,0.125,0.095)*bounce;
            """]
        case .southWainscot:
            m.diffuse.contents = rgb(0.9,0.9,0.88)
            m.roughness.contents = 0.59
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 wall = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            if (wall.x < -91.74 && wall.y<8.23) {
                float h = wall.y-5.6;
                float2 grid = float2(wall.z-255.0,h-0.095);
                float2 pitch = float2(3.0,0.505);
                float2 joint = abs(grid-pitch*round(grid/pitch));
                float2 pixel = clamp(fwidth(grid),float2(0.001),float2(0.08));
                float2 seam = (1.0-smoothstep(float2(0.002),0.002+pixel,joint))*min(1.0,0.009/pixel);
                float shade = 1.0-0.4*max(seam.x,seam.y);
                shade *= 0.65+0.35*smoothstep(0.08,0.11,h);
                shade *= 1.0-0.32*exp(-abs(2.62-h)*7.0);
                _surface.diffuse.rgb *= shade;
                _surface.emission.rgb += shade*float3(0.30,0.28,0.26);
            }
            """]
        case .eventStone:
            // One grid across the plaza and terrace. The longitudinal bands
            // and offset blocks are registered to the 9.4 m structural bays.
            tiled(mineralFinish(base:(181,174,164),concrete:true),size:3.072)
            m.roughness.contents = 0.72
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 uv = float2((p.x+88.5)/1.175,p.z/0.5875+0.5);
            float2 cell = floor(uv);
            float2 seam = abs(fract(uv+0.5)-0.5)*float2(1.175,0.5875);
            float joint = min(seam.x,seam.y);
            float aa = clamp(fwidth(joint),0.001,0.07);
            float variation = fract(sin(dot(cell,float2(21.31,58.71)))*3762.51);
            float3 stone = float3(0.91,0.93,0.95)*(0.93+variation*0.13);
            if (abs(p.z)<11.7 && p.x > -99.05) {
                float row = abs(cell.y);
                float phase = fract(cell.x/4.0);
                if (row==0.0) stone = float3(1.22,1.29,1.37);
                else if (row==5.0 || row==13.0) stone = float3(0.48,0.48,0.49);
                else if (phase==0.0 && (row<5.0 || row>9.0)) stone *= 0.69;
                else if (phase==0.5 && row>5.0 && row<11.0) stone *= 1.18;
                else if (row==3.0 || row==8.0) stone *= 0.85;
            }
            float occlusion = 1.0-0.24*smoothstep(7.5,12.0,abs(p.z))*smoothstep(-92.0,-84.0,p.x);
            _surface.diffuse.rgb *= stone*occlusion*(1.0-0.43*(1.0-smoothstep(0.001,0.005+aa,joint))*min(1.0,0.009/aa));
            """]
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
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            if (p.x > -91.4 && p.y<9.0) {
                float light = exp(-abs(p.y-7.71)*1.4);
                float rib = 0.84+0.16*cos((p.y-5.645)*74.8);
                _surface.diffuse.rgb *= float3(0.72,0.82,0.96)*rib;
                _surface.emission.rgb += float3(0.17,0.24,0.39)*(0.54+0.68*light)*rib;
            } else if (p.y<11.2) {
                float z = p.z<320.0 ? min(abs(p.z-286.1),abs(p.z-317.5)) : min(abs(p.z-356.5),abs(p.z-388.1));
                float wash = exp(-abs(10.87-p.y)*2.1);
                float edge = 1.0-0.38*smoothstep(2.06,2.28,z);
                float rib = 0.89+0.11*cos((p.y-5.63)*74.8);
                _surface.diffuse.rgb *= edge*rib*float3(0.94,0.91,0.88);
                _surface.emission.rgb += edge*rib*float3(0.61,0.54,0.45)*wash;
            }
            """]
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
                    _surface.emission.rgb += float3(0.25,0.125,0.05)*wash;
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
            if mat == .galleryLanding {
                // Resolve individual ribs up close and preserve the coarser
                // grouping of the extrusions at the crossing.
                m.shaderModifiers = [.surface: """
                #pragma body
                float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                float3 eye = scn_frame.inverseViewTransform[3].xyz;
                float3 ray = normalize(p-eye);
                float lane = p.z > -3.825 ? -1.4 : -6.25;
                float z = p.z-lane;
                float rib = z*80.0;
                float aa = fwidth(rib);
                float ridge = cos(6.283185*fract(rib))*(1.0-smoothstep(0.17,0.63,aa));
                float seam = abs(fract(rib/8.0+0.5)-0.5);
                float joint = (1.0-smoothstep(0.008,0.03+aa*0.08,seam))*(1.0-smoothstep(1.2,3.9,aa));
                float streak = 0.5+0.5*cos(79.0*z+sin(2.0*p.x));
                float brush = 0.93+0.08*streak+0.39*ridge-0.31*joint;
                float edge = 1.0-0.37*smoothstep(0.745,0.81,abs(z));
                float shine = pow(1.0-abs(ray.y),2.0);
                float lateral = abs(ray.z)-0.52;
                float crossLight = exp(-6.0*lateral*lateral);
                _surface.diffuse.rgb = float3(0.167,0.158,0.15)*edge*brush;
                _surface.emission.rgb += float3(1.0,0.982,0.955)*edge*brush*(0.013+0.132*shine*crossLight);
                """]
            }
        case .harborOak:
            m.diffuse.contents = rgb(0.225,0.157,0.133)
            m.roughness.contents = 0.47
        case .curryTile:
            panel(rgb(0.95,0.86,0.74),rgb(0.51,0.44,0.36),size:0.6,lineWidth:2,noise:0.13,roughness:0.32)
        case .curryAsh, .harborMaple:
            tiled(mineralFinish(base:mat == .curryAsh ? (231,202,165) : (188,159,123)),size:0.74)
            m.roughness.contents = 0.4
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 q = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float grain = 350.0*q.z+2.8*sin(7.0*q.x+9.0*q.z);
            _surface.diffuse.rgb *= 0.98+0.063*sin(grain)*(1.0-smoothstep(1.0,3.1,fwidth(grain)));
            """]
        case .harborBrick:
            tiled(mineralFinish(base:(160,111,74)),size:1.14)
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 q = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 uv = float2(q.x+q.z,q.y-5.6)/float2(0.265,0.067);
            uv.x += 0.5*fmod(floor(uv.y),2.0);
            float2 edge = min(fract(uv),1.0-fract(uv))*float2(0.265,0.067);
            float joint = min(edge.x,edge.y);
            float aa = max(0.0006,0.6*fwidth(joint));
            float brick = smoothstep(0.003-aa,0.003+aa,joint);
            float noise = fract(sin(dot(floor(uv),float2(7.31,37.71)))*1241.6);
            _surface.diffuse.rgb = mix(float3(0.62,0.51,0.36),_surface.diffuse.rgb*(0.64+noise*0.74),brick);
            """]
        case .harborTile:
            panel(rgb(0.767,0.664,0.53),rgb(0.36,0.292,0.225),size:0.6,lineWidth:2,noise:0.142,roughness:0.26)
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
        case .galleryPendant:
            m.diffuse.contents = rgb(0.48,0.474,0.45)
            m.metalness.contents = 0.34
            m.roughness.contents = 0.42
        case .gallerySteel:
            m.diffuse.contents = rgb(0.375,0.36,0.34)
            m.metalness.contents = 0.32
            m.roughness.contents = 0.55
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            // Sky fill rises across the last glazing bar outside the fabric.
            float edge = abs(p.z+3.8)-\(EastGalleriaGrid.shadeHalfWidth);
            float daylight = smoothstep(-0.48,0.32,edge)*smoothstep(19.2,19.9,p.y);
            _surface.emission.rgb += float3(0.51,0.50,0.49)*daylight;
            """]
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
            float edge = z-\(EastGalleriaGrid.shadeHalfWidth);
            _surface.emission.rgb += float3(0.40,0.386,0.37)*smoothstep(-0.48,0.32,edge);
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
            float rise = smoothstep(10.45,13.9,p.y)*(1.0-0.26*smoothstep(18.6,20.0,p.y));
            float cell = floor((p.x-391.0)/2.308262+131.6/2.195);
            float haze = fract(sin(74.22*cell)*182.47);
            float sill = smoothstep(10.45,11.7,p.y);
            float reveal = abs(fract((p.x-391.0)/2.308262+131.6/2.195)-0.5);
            float sky = 0.16+0.32*sill+rise*(0.56+0.12*haze);
            sky *= 1.0-0.16*smoothstep(0.405,0.5,reveal);
            _surface.emission.rgb += float3(1.0,0.99,0.975)*sky;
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
            panel(rgb(0.861,0.854,0.834),rgb(0.785,0.779,0.749),size:1.2,lineWidth:1,noise:0.043,roughness:0.34)
        case .galleryStripe:
            m.diffuse.contents = rgb(0.348,0.344,0.335)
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
                // Internal rails below the conference arms see a narrower
                // strip of daylight than those facing the open plaza.
                float2 radial = abs(w.xz-float2(0.8,0.0));
                float inner = 1.0-smoothstep(16.0,17.0,min(radial.x,radial.y));
                _surface.diffuse.rgb *= 1.0-inner*(0.56+0.28*(1.0-hood));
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
            float2 localRoof = p.xz-float2(8.0,107.3);
            float2 roofUV = float2(localRoof.x-localRoof.y,localRoof.x+localRoof.y)
                *float2(3.0,1.0)/5.5+0.5;
            float2 cell = floor(roofUV);
            float pane = fract(sin(dot(cell,float2(42.12,78.27)))*785.4);
            float above = smoothstep(-0.2,0.2,scn_frame.inverseViewTransform[3].y-p.y);
            _surface.diffuse.rgb *= 0.89+0.12*pane;
            // Frosted panes have a slightly warmer, darker border
            // where they overlap the glazing bars.
            float2 uv = fract(roofUV);
            float2 edge = min(uv,1.0-uv);
            float inset = smoothstep(0.025,0.14,min(edge.x,3.0*edge.y));
            float3 light = mix(float3(0.28,0.235,0.17),float3(0.91,0.888,0.84),inset);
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
                if (west && p.y>20.43 && r.x>0.01) {
                    // Reflect the opposite truss line across the raked panes.
                    float3 hit = p+r*((30.0-p.x)/r.x);
                    float chord = abs(hit.y-20.17);
                    float web = abs(hit.y-20.17-5.66*abs(fract((hit.z-84.0)*9.0/44.0)-0.5));
                    float blur = clamp(0.16+fwidth(hit.y),0.16,1.6);
                    tint *= 1.0-0.19*(1.0-smoothstep(0.0,blur,min(web,chord)));
                }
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
        case .sixthPane:
            m.name = "6F room glazing"
            m.diffuse.contents = rgb(0.54,0.70,0.78,0.14)
            m.roughness.contents = 0.12
            m.blendMode = .alpha
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float roomExposure;
            #pragma transparent
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            if (eye.z*sign(p.z)<27.65 && eye.y>35.1 && eye.y<39.5 && abs(eye.z)>19.0 && eye.z*p.z>0.0) {
                float3 ray = normalize(p-eye);
                float grazing = pow(1.0-abs(ray.z),4.0);
                float horizon = smoothstep(-0.51,0.02,ray.y);
                float3 daylight = mix(float3(0.41,0.47,0.50),float3(1.04,1.13,1.21),horizon);
                // Mirror the actual paired downlight rows in the ceiling above
                // each room. Clip reflected rays at the operable partition.
                float travel = (38.828-p.y)/max(ray.y,0.0001);
                float2 hit = p.xz+float2(ray.x,-ray.z)*travel;
                float u = abs(hit.x-0.8);
                float v = abs(hit.y);
                bool outer = p.z<0.0 && abs(p.x-0.8)>5.98;
                float start = outer ? 6.06 : 0.08;
                float endX = p.z>0.0 ? 14.43 : (outer ? 14.40 : 5.90);
                float pitch = (endX-start)/(p.z>0.0 ? 5.0 : (outer ? 3.0 : 2.0));
                float dx = abs(fract((u-start)/pitch)-0.5)*pitch-0.7;
                float dz = abs(fract((v-23.70)/1.38+0.5)-0.5)*1.38;
                float radius = length(float2(dx,dz));
                float aa = max(fwidth(radius),0.008);
                float lamp = 1.0-smoothstep(0.069-aa,0.069+aa,radius);
                if (travel<=0.0 || ray.y<=0.0 || u<start || u>endX || abs(v-23.7)>3.1 ||
                    hit.y*p.z<0.0 || (hit.x-0.8)*(p.x-0.8)<0.0) { lamp = 0.0; }
                _surface.diffuse.rgb = float3(0.065,0.084,0.09);
                _surface.diffuse.a = 0.14+0.18*grazing+0.03*horizon;
                _surface.emission.rgb = roomExposure*(daylight*(0.21-0.08*grazing)+float3(0.39,0.32,0.26)*lamp);
            }
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"roomExposure")
        case .sixthDesk:
            m.diffuse.contents = rgb(0.87,0.817,0.72)
            m.roughness.contents = 0.48
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float windowLight = smoothstep(20.0,27.6,abs(p.z));
            _surface.diffuse.rgb *= float3(1.02,0.96,0.90);
            _surface.emission.rgb += float3(0.10,0.083,0.068)+float3(0.22,0.23,0.26)*windowLight;
            """]
        case .sixthBrace:
            m.diffuse.contents = rgb(0.86,0.85,0.82)
            m.emission.contents = rgb(0.42,0.42,0.4)
            m.roughness.contents = 0.49
        case .sixthDrape:
            m.diffuse.contents = rgb(0.41,0.323,0.225)
            m.roughness.contents = 0.95
        case .sixthBlue:
            m.diffuse.contents = rgb(0.067,0.127,0.315)
            m.emission.contents = rgb(0.039,0.074,0.19)
            m.roughness.contents = 0.84
        case .sixthWall:
            m.diffuse.contents = rgb(0.79,0.77,0.73)
            m.roughness.contents = 0.82
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 q = abs(p.xz-float2(0.8,0.0));
            float h = p.y-35.23;
            float edge = smoothstep(0.0,0.24,h);
            float glow = smoothstep(3.07,4.03,h);
            float seam = 1.0;
            if (q.y<13.55) {
                float2 n = abs((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xz);
                float2 uv = float2(dot(q,n.yx)/1.135,h/1.16);
                float2 line = abs(fract(uv+0.5)-0.5);
                float2 mask = smoothstep(float2(0.0),max(fwidth(uv),float2(0.004)),line);
                seam = 0.62+0.38*min(mask.x,mask.y);
            }
            float3 wash = float3(0.27,0.248,0.215)*(0.61+0.39*edge)+float3(0.42,0.41,0.39)*glow;
            _surface.diffuse.rgb *= seam;
            _surface.emission.rgb += wash*seam;
            """]
        case .sixthRaft:
            m.diffuse.contents = rgb(0.78,0.75,0.69)
            m.roughness.contents = 0.85
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 local = abs(p.xz-float2(0.8,0.0))-float2(6.855,6.72);
            float2 grid = abs(local)/float2(5.9,5.79);
            float outer = smoothstep(0.994,1.006,grid.x+grid.y);
            float2 line = abs(fract((grid+float2(grid.y,-grid.x))*4.0+0.5)-0.5);
            float joint = smoothstep(0.0,0.017,min(line.x,line.y));
            float2 lamp = abs(fract((abs(local)-float2(0.935,0.91))/float2(1.38,1.36)+0.5)-0.5);
            float halo = exp(-34.0*dot(lamp,lamp));
            float tint = mix(1.0,0.39+0.075*joint,outer);
            _surface.diffuse.rgb *= tint;
            _surface.emission.rgb += float3(0.48,0.411,0.31)*tint+float3(0.47,0.33,0.18)*halo;
            """]
        case .sixthWeave:
            m.roughness.contents = 1.0
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 q = p.xz-float2(0.8,0.0);
            float2 grid = q/0.5;
            float2 cell = floor(grid);
            float variation = fract(sin(dot(cell,float2(45.7,71.1)))*2714.1);
            float u = fract((cell.x+cell.y)*0.5)<0.25 ? grid.x : grid.y;
            float detail = 1.0-smoothstep(0.17,0.53,fwidth(u)*28.0);
            float yarnGain = 1.0+0.31*sin(175.93*u)*detail;
            float3 wool = abs(q.y)<14.0 ? float3(0.43,0.313,0.203) : float3(0.129,0.094,0.07);
            wool *= (0.862+0.276*variation)*yarnGain;
            float sky = smoothstep(19.75,27.58,abs(q.y));
            wool *= float3(1.0,1.01,1.04)+float3(0.57,0.66,0.82)*sky;
            _surface.diffuse.rgb = wool;
            _surface.emission.rgb += 0.16*wool;
            """]
        case .receptionGlass:
            tiled(bitmap(width:16,height:16) { rect in
                rgb(0.33,0.44,0.45,0.17).setFill()
                rect.fill(using:.copy)
            },size:1)
            m.blendMode = .alpha
            m.roughness.contents = 0.12
            m.metalness.contents = 0.21
            m.isDoubleSided = false
            m.writesToDepthBuffer = false
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 r = normalize(p-scn_frame.inverseViewTransform[3].xyz);
            float2 hit = p.xz+r.xz*(57.074-p.y)/max(0.05,-r.y);
            float2 lamp = abs(fract((hit-float2(-38.125,1.025))/1.15+0.5)-0.5);
            float shine = (1.0-smoothstep(0.026,0.068,length(lamp)))*step(abs(hit.x+34.1),4.55)*step(abs(hit.y-2.75),2.3);
            float side = 1.0-abs((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).y);
            _surface.diffuse.a = saturate(0.12+0.29*pow(1.0-abs(r.y),4.0)+0.53*side+0.62*shine);
            _surface.emission.rgb += float3(1.0,0.92,0.79)*shine*1.8;
            """]
        case .receptionPrint:
            m.roughness.contents = 0.86
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 pigment;
            if (p.z<0.0) {
                // Three original black and brass panels above the 804 table.
                float2 q = float2(p.x+34.35,p.y-54.645);
                float2 d = float2(q.x+0.48*q.y,q.y-0.48*q.x);
                float stroke = 1.0-smoothstep(0.003,0.012,abs(d.y+0.25*sin(d.x*4.0)));
                float tile = step(abs(fract(d.x*1.63)-0.5),0.127)*step(abs(fract(d.y*1.77)-0.5),0.16);
                pigment = mix(float3(0.018,0.016,0.02),float3(0.89,0.57,0.14),max(stroke,tile));
            } else {
                // Two original views of hills across the water.
                float2 q = p.x<(-31.0) ? float2((p.x+34.45)/1.178,(p.y-54.58)/0.86) :
                                          float2((p.z-2.75)/0.91,(p.y-54.2635)/0.597);
                float grain = fract(sin(dot(floor(q*180.0),float2(29.1,17.7)))*4381.7);
                float ridge = p.x<(-31.0) ? 0.08+0.13*sin(6.0*q.x)+0.04*sin(26.0*q.x)+0.04*grain :
                                            0.31-0.76*abs(q.x+0.12)+0.03*grain;
                pigment = mix(float3(0.84,0.73,0.48),float3(0.18,0.4,0.53),smoothstep(0.0,0.5,q.y));
                if (q.y<ridge) pigment = float3(0.08,0.25,0.26);
                if (q.y<(-0.12)) pigment = float3(0.085,0.26,0.42)*(0.91+0.17*sin(q.y*160.0+grain));
                if (q.y<(-0.45)+0.46*q.x+0.09*grain) pigment = float3(0.37,0.36,0.096);
                pigment *= 0.81+0.39*grain;
            }
            _surface.diffuse.rgb = pigment;
            _surface.emission.rgb += 0.32*pigment;
            """]
        case .blackLeather, .creamLeather:
            let dark = mat == .blackLeather
            m.diffuse.contents = dark ? rgb(0.067,0.062,0.058) : rgb(0.89,0.735,0.51)
            m.roughness.contents = dark ? 0.35 : 0.54
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 ray = reflect(normalize((scn_frame.inverseViewTransform*float4(_surface.position,0.0)).xyz),n);
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            // The diagonal bay of 803 and the two west-facing bays receive
            // terrace light from different directions.
            float2 axis = p.z>20.0 ? float2(-0.68,0.733) : float2(-1.0,0.0);
            float windowLight = smoothstep(0.56,0.98,dot(ray.xz,axis));
            float rim = pow(1.0-saturate(abs(dot(normalize(_surface.position),_surface.normal))),3.0);
            float ceiling = smoothstep(0.46,0.98,ray.y);
            _surface.emission.rgb += float3(0.72,0.84,1.0)*(0.056*windowLight+0.06*rim)
                                  + float3(1.0,0.91,0.72)*0.032*ceiling
                                  + _surface.diffuse.rgb*0.32;
            """]
        case .boardVeneer:
            m.diffuse.contents = rgb(0.54,0.315,0.16)
            m.roughness.contents = 0.36
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 uv = p.z>20.0 ? p.zx : p.xz;
            float v = uv.y+0.008*sin(uv.x*3.0+uv.y*8.0)+0.003*sin(uv.x*8.2+uv.y*31.0);
            float grain = 0.92+0.11*sin(v*168.0)+0.07*sin(v*324.0+sin(uv.x*7.0));
            float3 color = p.z>20.0 ? float3(0.32,0.124,0.044) : float3(0.54,0.255,0.081);
            _surface.diffuse.rgb = grain*color;
            _surface.emission.rgb += color*grain*0.23;
            """]
        case .meetingChrome, .executiveRail:
            m.diffuse.contents = rgb(0.66,0.65,0.62)
            m.metalness.contents = 0.88
            m.roughness.contents = 0.26
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 view = normalize((scn_frame.inverseViewTransform*float4(_surface.position,0.0)).xyz);
            float3 ray = reflect(view,n);
            float band = smoothstep(0.06,0.28,ray.y);
            float floorWash = 1.0-smoothstep(-0.52,-0.11,ray.y);
            _surface.emission.rgb += float3(1.0,0.95,0.85)*(0.032+0.38*band+0.17*floorWash);
            """]
        case .meetingLining:
            m.diffuse.contents = rgb(0.82,0.785,0.72)
            m.roughness.contents = 0.82
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float h = p.y-52.68;
            float joint = abs(fract(h/1.08+0.5)-0.5);
            float line = 0.68+0.32*smoothstep(0.0,max(fwidth(h),0.006),joint);
            float rise = smoothstep(0.0,0.4,h);
            float cove = smoothstep(2.6,4.16,h);
            float light = 0.18+0.18*rise+0.27*cove;
            if (p.x<(-29.5) && abs(p.z-2.75)<2.77) {
                float dx = abs(fract((p.x+34.2)/1.76+0.5)-0.5)*1.76;
                float up = h-2.79;
                float glow = smoothstep(-0.06,0.12,up)*exp(-1.9*abs(up));
                light += glow*exp(-dx*dx/(0.035+0.22*abs(up)))*0.6;
            }
            _surface.diffuse.rgb *= line;
            _surface.emission.rgb += float3(1.0,0.9,0.76)*light*line;
            """]
        case .meetingArt:
            // Original woven diagonal pattern for the wall opposite the screen.
            m.diffuse.contents = rgb(0.83,0.8,0.72)
            m.roughness.contents = 0.96
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 d = float2(p.z-34.65,p.y-54.39);
            float a = d.x+d.y, b = d.x-d.y;
            float offset = floor((a+5.7)/1.8);
            float u = b+0.62*offset;
            float3 ink = d.x<(-1.3) ? float3(0.83,0.58,0.12) :
                         (d.x>1.65 ? float3(0.12,0.23,0.43) : float3(0.35,0.18,0.26));
            float3 base = mix(float3(0.63,0.55,0.44),float3(0.2,0.19,0.18),step(0.5,fract(u/3.1)));
            float stripe = step(0.52,fract(u/0.33))*step(0.64,fract(u/2.64));
            float3 color = mix(base,ink,step(0.54,fract(a/1.8)));
            color = mix(color,float3(0.88,0.81,0.68),stripe);
            _surface.diffuse.rgb = color*0.71;
            _surface.emission.rgb += color*0.23;
            """]
        case .pierRiser:
            // Reconstruct a smooth radial normal for the reflection of the
            // tall window in each service tube behind the curtain wall.
            m.diffuse.contents = rgb(0.37,0.43,0.49)
            m.metalness.contents = 0.64
            m.roughness.contents = 0.38
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pipeP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 radial = pipeP.xz-float2(0.8,0.0);
            float2 localP = abs(radial)-23.5;
            float2 p = abs(localP);
            float2 face = p.x>p.y ? float2(1,0) : float2(0,1);
            float u = dot(p,face.yx);
            float axis = u<5.72 ? 5.32 : (u<6.13 ? 5.86 : 6.4);
            float2 delta = p-face*6.85-face.yx*axis;
            float2 normalXZ = delta/max(0.001,length(delta));
            float2 eyeXZ = scn_frame.inverseViewTransform[3].xz-pipeP.xz;
            float2 incident = -sign(localP)*sign(radial)*eyeXZ/max(0.001,length(eyeXZ));
            float2 bounce = reflect(incident,normalXZ);
            float windowLight = smoothstep(-0.32,0.96,dot(bounce,face));
            float strip = smoothstep(0.78,0.99,dot(bounce,face*0.87-face.yx*0.49));
            float hood = smoothstep(0.0,2.1,27.3-pipeP.y);
            _surface.emission.rgb += float3(0.65,0.82,1.0)*(0.014+hood*(0.092*windowLight+0.058*strip));
            """]
        case .pierWeb:
            // Pale painted steel behind the blue curtain wall. Indirect
            // light reaches the faces of the webs between the floor trays.
            m.diffuse.contents = rgb(0.71,0.76,0.79)
            m.roughness.contents = 0.52
            m.metalness.contents = 0.18
            m.emission.contents = rgb(0.235,0.265,0.29)
        case .bayReflector:
            m.diffuse.contents = rgb(0.74,0.76,0.75)
            m.emission.contents = rgb(0.24,0.25,0.24)
            m.metalness.contents = 0.62
            m.roughness.contents = 0.28
            m.isDoubleSided = true
        case .towerBrace:
            m.diffuse.contents = rgb(0.84,0.86,0.88)
            m.roughness.contents = 0.48
            m.emission.contents = rgb(0.29,0.31,0.34)
        case .stationFascia:
            m.diffuse.contents = rgb(0.68,0.67,0.64)
            m.metalness.contents = 0.42
            m.roughness.contents = 0.43
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float x = abs(p.x-0.8);
            float edge = 1.0-smoothstep(7.2,11.5,x);
            float shelf = 1.0-smoothstep(34.48,35.27,p.y);
            float panel = fract(sin(floor((p.x-0.8)/1.51)*31.13)*917.4);
            float shade = (0.34+0.66*edge)*(0.36+0.64*shelf)*(0.94+0.1*panel);
            _surface.diffuse.rgb *= shade;
            _surface.emission.rgb += float3(0.035,0.032,0.026)*shade;
            """]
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
            m.name = "Tower bay glass"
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
            #pragma arguments
            float stationReflection;
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 p = abs(pos.xz-float2(0.8,0.0));
            float opening = 5.1-min(p.x,p.y)-0.83*(pos.y-35.16);
            float sky = smoothstep(-0.2,0.2,opening);
            float waterfront = smoothstep(30.0,33.0,p.x)*(1.0-step(0.8,pos.x));
            float station = 1.0-step(-30.0,pos.z);
            float3 observer = scn_frame.inverseViewTransform[3].xyz;
            if (observer.y>35.1 && observer.y<39.5 && abs(observer.z)>19.0 &&
                abs(observer.z)<27.65 && observer.z*pos.z>0.0 && p.y>33.9 && abs(observer.x-0.8)<14.6) {
                _surface.diffuse.a = 0.035;
                _surface.emission.rgb = float3(0.008,0.012,0.016);
            } else if (station>0.5) {
                // Project the reflected ray onto the mouth of the triangular fold.
                // Only the slice below the projecting lamp shelf can see the sky.
                float3 ray = pos-scn_frame.inverseViewTransform[3].xyz;
                float travel = 6.81/max(0.2,ray.z);
                float2 hit = float2(pos.x-0.8,pos.y)+travel*ray.xy;
                // The shelf and the two inclined cheeks clip the reflection.
                // The upper strip catches pale light from the shelf lip.
                float aperture = (50.61-hit.y)*(15.8/23.31)-abs(hit.x);
                float head = 41.94-hit.y;
                float openSky = smoothstep(-0.16,0.19,aperture)*smoothstep(-0.12,0.14,head);
                float cell = floor((pos.x-0.8)/1.68)+floor((pos.y-35.32)/1.54)*11.0;
                // The low glazing sees the sky through the fold. Near the
                // jambs the reflected cheeks and curtains absorb daylight.
                float reveal = smoothstep(4.9,8.5,p.x);
                float shade = (0.95-0.45*reveal)*(1.0-0.55*smoothstep(38.65,40.1,pos.y));
                float tint = 0.94+0.06*cos(cell*7.21);
                float band = 1.0-smoothstep(0.0,0.64,abs(head-0.13));
                float3 skyColor = mix(float3(0.008,0.044,0.149),float3(0.041,0.097,0.184),
                                      smoothstep(35.4,39.8,pos.y));
                skyColor += float3(0.029,0.039,0.045)*band;
                _surface.diffuse.a = 0.51-0.21*openSky+0.13*reveal;
                _surface.diffuse.rgb = float3(0.008,0.018,0.019)*shade;
                _surface.metalness = 0.065;
                _surface.roughness = 0.34;
                _surface.emission.rgb += tint*mix(float3(0.008,0.016,0.015)*shade,skyColor,openSky*stationReflection);
            } else {
                _surface.diffuse.a = 0.50+0.07*sky+0.10*waterfront;
                _surface.emission.rgb += float3(0.008,0.022,0.048)*sky;
            }
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"stationReflection")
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
                // Thin laminated glass under the rear balcony. Both faces
                // are drawn, so each contributes only a little reflected sky.
                bool rear = p.z>138.0 && p.z<141.1 && abs(p.x-8.0)<32.7;
                bool westOne = p.x>40.44 && p.x<43.06 && p.z>112.35 && p.z<138.56;
                if ((rear || westOne) && p.y>5.65 && p.y<6.71) {
                    float3 view = normalize(p-camera);
                    // The short returns face across the long guard panels.
                    float3 normal = (scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz;
                    float angle = saturate(abs(dot(view,normal)));
                    _surface.diffuse.rgb = float3(0.085,0.105,0.095);
                    _surface.diffuse.a = 0.084+0.13*pow(1.0-angle,3.0);
                    // The last rear bays turn into the same shaded aisle.
                    float shelter = westOne ? 1.0 : smoothstep(26.15,40.5,p.x);
                    _surface.diffuse.rgb *= mix(1.0,0.16,shelter);
                    _surface.diffuse.a += 0.23*shelter;
                    _surface.specular.rgb *= mix(1.0,0.18,shelter);
                }
                // Event Plaza has a light scattering glazed roof. Keep the
                // steel grid visible through it from above and below.
                if (p.x>=-86.09 && p.x<=-46.54 && abs(p.z)<12.96 && p.y>18.77 && p.y<22.91) {
                    float3 sight = normalize(p-camera);
                    float3 plane = normalize(float3(0.0,1.0,sign(p.z)*0.3112));
                    float grazing = pow(1.0-abs(dot(sight,plane)),2.0);
                    float2 pane = floor(float2((p.x+85.115)/1.175,abs(p.z)/1.295));
                    float tint = fract(sin(dot(pane,float2(45.7,7.38)))*356.3);
                    _surface.diffuse.rgb = float3(0.56,0.68,0.72);
                    _surface.diffuse.a = 0.48+0.22*grazing+0.08*tint;
                    _surface.emission.rgb += float3(0.20,0.24,0.27)*(0.9+0.15*tint);
                }
                if (p.x>267.0 && p.x<475.0 && p.y>5.58 && p.y<9.25 &&
                    (abs(p.z-13.28)<0.06 || abs(p.z+20.88)<0.06)) {
                    float3 sight = normalize(p-camera);
                    float oblique = pow(1.0-abs(sight.z),3.0);
                    float hood = smoothstep(7.25,8.52,p.y);
                    _surface.diffuse.rgb = float3(0.09,0.095,0.10);
                    _surface.diffuse.a = 0.18+0.16*hood+0.23*oblique;
                    _surface.emission.rgb += float3(0.046,0.057,0.072)*oblique*(1.0-hood);
                }
                if (abs(abs(p.z)-29.0)<0.09 && p.y>35.14 && p.y<40.13 && abs(p.x-0.8)<11.31 &&
                    camera.y>35.1 && camera.y<39.5 && abs(camera.z)>19.0 && abs(camera.z)<27.65 &&
                    camera.z*p.z>0.0 && abs(camera.x-0.8)<14.6) {
                    _surface.diffuse.a = 0.025;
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
                let blocks = skylineTables(skyline)
                func corners(_ key:KeyPath<Frontage,V3>) -> String {
                    if frontage.isEmpty { return "float3(0.0)" }
                    return frontage.map {
                        let p = $0[keyPath:key]
                        return "float3(\(p.x),\(p.y),\(p.z))"
                    }.joined(separator:",")
                }
                m.shaderModifiers = [.surface: """
                #pragma arguments
                float nearReflection;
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
                    // The 47 m eave is above the cross-shaped soffit. A
                    // reflected ray can strike the underside well before it
                    // clears the outer lip. Test the four tapered supports
                    // between the pier caps and the first conference floor.
                    if (horizon>0.001 && open>0.0) {
                        float2 atCeiling = abs(local+dir*((33.52-pos.y)/horizon));
                        float arm = max(max(atCeiling.x,atCeiling.y)-34.5,min(atCeiling.x,atCeiling.y)-11.45);
                        float clearance = arm;
                        // In each quadrant the four side inequalities reduce
                        // to a pair of linear bounds along each horizontal axis.
                        float start = (27.3-pos.y)/horizon;
                        float finish = (34.35-pos.y)/horizon;
                        float4 speed = float4(dir,-dir)-0.6245*horizon;
                        float4 inverse = select(float4(-1.0),float4(1.0),speed>=0.0)/max(abs(speed),float4(0.00001));
                        float4 early = select(float4(0.0),float4(1.0),speed<0.0);
                        for (int k=0;k<4;k++) {
                            float2 delta = local-float2(k<2 ? -23.5 : 23.5,k%2==0 ? -23.5 : 23.5);
                            float4 tSide = (7.7+0.6245*(pos.y-27.3)-float4(delta,-delta))*inverse;
                            float4 entry = mix(float4(start),tSide,early);
                            float4 exitT = mix(tSide,float4(finish),early);
                            float first = max(start,max(max(entry.x,entry.y),max(entry.z,entry.w)));
                            float last = min(finish,min(min(exitT.x,exitT.y),min(exitT.z,exitT.w)));
                            clearance = min(clearance,first-last);
                        }
                        open *= smoothstep(-0.32,0.32,clearance);
                    }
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
                    float inward = 1.0-smoothstep(16.0,17.0,abs(origin));
                    float returnLight = 1.0-0.63*inward;
                    float glint = skyLight*(0.72+0.56*tint)*(0.014+1.65*fresnel*returnLight);
                    // The reflected sky is pale just above the skyline
                    // and bluer high on the inward faces of the piers.
                    float3 slotColor = mix(float3(0.69,0.78,0.89),float3(0.19,0.39,0.73),
                                           smoothstep(0.035,0.19,horizon));
                    float3 edgeColor = mix(float3(0.32,0.38,0.44),slotColor,inward);
                    float edgeSky = smoothstep(0.42,0.88,grazing)*skyLight*returnLight;
                    _surface.metalness = 0.76;
                    _surface.roughness = 0.24+0.08*tint;
                    _surface.diffuse.rgb = float3(0.002,0.008,0.019)*(0.55+0.6*tint);
                    _surface.emission.rgb += float3(0.44,0.73,1.0)*glint + edgeColor*edgeSky
                        +float3(0.018,0.016,0.014)*soffit+float3(0.012,0.019,0.023)*bevel
                        +float3(0.02,0.03,0.043)*opposite*bars;
                    // Reflections below the skyline. Intersect the actual
                    // display cabinet and shelter extents before the distant
                    // towers. Only the outside of the station wall sees them.
                    float nearMask = 0.0;
                    float3 nearLight = float3(0.0);
                    if (pos.z < -31.10 && abs(n.z)>0.99 && eye.z<pos.z && pos.y<14.0) {
                        const float3 lows[] = {\(corners(\.low))};
                        const float3 highs[] = {\(corners(\.high))};
                        float2 bow = (pane-0.5)*0.005;
                        float3 r = float3(sight.x+bow.x,horizon+bow.y,sight.y);
                        float3 invR = select(float3(-1.0),float3(1.0),r>=0.0)/max(abs(r),float3(0.0001));
                        for (int j=0;j<\(frontage.count);++j) {
                            float3 ta = (lows[j]-pos)*invR;
                            float3 tb = (highs[j]-pos)*invR;
                            float3 entry = min(ta,tb), leave = max(ta,tb);
                            float hit = max(entry.x,max(entry.y,entry.z));
                            float endHit = min(leave.x,min(leave.y,leave.z));
                            if (hit<=0.0 || hit>=nearest || endHit<=hit) { continue; }
                            nearest = hit;
                            float3 q = pos+r*hit;
                            float3 span = highs[j]-lows[j];
                            float side = entry.x>entry.z ? 1.0 : 0.0;
                            float roof = entry.y>max(entry.x,entry.z) ? 1.0 : 0.0;
                            float width = mix(q.x-lows[j].x,q.z-lows[j].z,side);
                            float seamDist = abs(fract(width/1.65+0.5)-0.5);
                            float joint = 1.0-smoothstep(0.005,0.026,seamDist);
                            float light = mix(0.20,0.105,side)*(1.0-0.32*joint);
                            if (span.y<1.0) {
                                light = mix(0.32,r.y<0.0 ? 0.24 : 0.082,roof);
                            } else {
                                // The steel back of the display faces the tower.
                                // Allow the pipes to show through at normal
                                // incidence and brighten only at grazing angles.
                                float incidence = saturate(1.0-abs(dot(r,n)));
                                float gain = 0.16+0.84*pow(incidence,3.0);
                                light *= gain*mix(1.0,1.8,roof);
                            }
                            nearLight = float3(0.77,0.90,0.98)*light*(0.85+0.3*tint);
                            nearMask = nearReflection*smoothstep(0.0,0.12,endHit-hit);
                        }
                        _surface.emission.rgb = mix(_surface.emission.rgb,nearLight,nearMask);
                    }
                    float shade = inward*(1.0-open);
                    _surface.emission.rgb *= 1.0-0.68*shade;
                    _surface.diffuse.a = min(0.95,0.48+0.14*tint+0.27*glint+0.15*fresnel+0.31*shade+0.1*nearMask);
                } else if (pos.z>=210.5 && pos.z<228.99 && pos.x< -90.5 && pos.x> -108.2 &&
                           scn_frame.inverseViewTransform[3].x<pos.x) {
                    float3 ray = normalize(pos-scn_frame.inverseViewTransform[3].xyz);
                    float sky = smoothstep(-0.02,0.45,ray.y);
                    _surface.diffuse.rgb = float3(0.012,0.055,0.09);
                    _surface.diffuse.a = 0.71;
                    _surface.emission.rgb = mix(float3(0.01,0.06,0.069),float3(0.012,0.142,0.26),sky);
                } else if (pos.z>=228.99 && pos.z<=407.23 && pos.x< -101.5 && pos.x> -103.4 &&
                           scn_frame.inverseViewTransform[3].x<pos.x) {
                    // Blue sky reflection on the park side. Preserve the
                    // clear view out of the gallery when looking west.
                    float3 ray = normalize(pos-scn_frame.inverseViewTransform[3].xyz);
                    float light = smoothstep(-0.07,0.36,ray.y);
                    float shade = 1.0-smoothstep(0.15,0.95,(pos.y>14.9 ? 20.32 : 9.12)-pos.y);
                    float tint = fract(sin(floor((pos.z-229.0)/1.62)*37.19)*241.8);
                    _surface.diffuse.rgb = float3(0.008,0.055,0.105);
                    _surface.diffuse.a = 0.79+0.13*light;
                    _surface.emission.rgb = float3(0.002,0.146,0.415)*(0.45+0.56*light+0.11*tint)*(pos.y>14.9 ? 0.49 : 1.0)*(1.0-0.65*shade);
                }
                """]
            }
        case .glass:
            tiled(glassImage(), size: 3)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            // Both thin skins of a moving walk see the reflected floor.
            // Project onto the aisle and belt in metres, including the dark
            // skirt and the bright strip along the foot of the glass.
            float lane = p.z > -3.825 ? -1.4 : -6.25;
            float rail = abs(p.z-lane);
            if (p.x>269.0 && p.x<485.0 && p.y>5.73 && p.y<6.56 && abs(rail-0.665)<0.021) {
                float3 view = normalize(p-scn_frame.inverseViewTransform[3].xyz);
                float grazing = pow(1.0-abs(view.z),4.0);
                float reach = (p.y-5.68)/max(0.01,-view.y);
                float hit = p.z-view.z*reach;
                float aisle = 1.0-smoothstep(1.52,1.68,abs(hit+3.825));
                // Across the central aisle the reflected ray can hit the
                // opposite belt instead of the one supporting this pane.
                float hitLane = hit > -3.825 ? -1.4 : -6.25;
                float belt = 1.0-smoothstep(0.49,0.55,abs(hit-hitLane));
                float shoe = exp(-19.0*abs(abs(hit-hitLane)-0.665));
                float bounce = (0.16+0.23*aisle-0.12*belt+0.28*shoe)*smoothstep(0.0,0.12,-view.y);
                // The two skins overlap along the aisle. Keep the clear
                // broadside view and attenuate transmitted floor light
                // when sighting down the moving walk (East photo 05).
                float oblique = 1.0-smoothstep(0.48,0.84,abs(view.z));
                // A longer path through the laminated edge transmits
                // less light as the sightline approaches the lane axis.
                float pathLength = 1.0/max(0.22,abs(view.z));
                float absorption = 1.0-exp(-0.52*pathLength);
                _surface.diffuse.rgb = float3(0.033,0.041,0.038)*(1.0-0.65*oblique);
                _surface.diffuse.a = mix(0.16+0.18*grazing,absorption,oblique);
                _surface.emission.rgb = float3(0.97,1.0,0.995)*bounce*(0.060+0.045*grazing);
                // Laminated balustrades are dielectric. The metal backing
                // of the general facade glass gives these panes a white
                // highlight even when the reflected ray meets the belt.
                _surface.metalness = 0.0;
                _surface.roughness = 0.28;
            }
            // Tint the exposed strip of roof glass and the glazing above
            // the shade gaps only when seen from below the hall roof.
            float span = abs(p.z+4.15);
            if (p.x>=49.99 && p.x<=141.91 && span<=11.66 &&
                abs(p.y-20.0+span*6.0/11.65)<0.025 && scn_frame.inverseViewTransform[3].y<p.y) {
                float reveal = smoothstep(9.2,9.55,span);
                _surface.diffuse.a = 0.975-0.115*reveal;
                _surface.diffuse.rgb = float3(0.045,0.054,0.062)+float3(0.046)*reveal;
                _surface.metalness = 0.08;
                _surface.roughness = 0.55;
            }
            float z = abs(p.z+3.8);
            if (p.x>242.15 && p.x<540.35 && z<17.2 && abs(p.y-26.0+z*6.0/17.2)<0.033
                && scn_frame.inverseViewTransform[3].y<p.y) {
                float frame = abs(fract((p.x-391.0+131.6*1.0516)/(2.195*1.0516/2.0))-0.5);
                float haze = (1.0-0.135*smoothstep(10.0,17.2,z))*(1.0-0.18*smoothstep(0.34,0.5,frame));
                _surface.diffuse.a = 0.82;
                _surface.diffuse.rgb = float3(0.24,0.26,0.28);
                float reveal = smoothstep(-0.14,0.46,z-\(EastGalleriaGrid.shadeHalfWidth));
                _surface.emission.rgb += float3(0.96,0.955,0.945)*haze*(1.0+0.32*reveal);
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
        case .channelTower:
            m.roughness.contents = 0.43
            m.metalness.contents = 0.12
            m.shaderModifiers = [.surface: channelFacadeShader()]
        case .channelOffice:
            m.roughness.contents = 0.43
            m.metalness.contents = 0.12
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float along = dot(p.xz,float2(n.z,-n.x));
            float2 unit = float2(along/1.85,(p.y-3.4)/4.38);
            float2 uv = abs(fract(unit)-0.5);
            float2 blur = clamp(0.45*fwidth(unit),float2(0.005),float2(0.30));
            float2 limit = float2(0.46,0.31);
            float2 inset = 1.0-smoothstep(limit-blur,limit+blur,uv);
            float3 stone = float3(0.65,0.66,0.64);
            float3 glass = mix(float3(0.024,0.057,0.086),float3(0.10,0.20,0.28),smoothstep(0.0,100.0,p.y));
            float pane = inset.x*inset.y;
            float3 finish = mix(stone,glass,pane);
            _surface.diffuse.rgb = finish;
            _surface.emission.rgb += 0.24*finish;
            """]
        case .frontierFacade, .tftFacade, .skylineBalcony:
            let frontier = mat == .frontierFacade
            let balcony = mat == .skylineBalcony
            m.roughness.contents = frontier ? 0.23 : 0.53
            m.metalness.contents = frontier ? 0.33 : 0.09
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 n = abs((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float horizontal = n.x>n.z ? p.z : p.x;
            float pitch = \(frontier ? "4.5" : (balcony ? "3.45" : "4.55"));
            float2 cell = float2(horizontal/\(frontier ? "1.6" : "3.25"),(p.y-2.2)/pitch);
            float2 uv = abs(fract(cell)-0.5);
            float2 aa = min(fwidth(cell),float2(0.18));
            float2 pane = 1.0-smoothstep(float2(0.47,0.36)-aa,float2(0.485,0.39)+aa,uv);
            float variation = fract(sin(dot(floor(cell),float2(16.34,74.79)))*851.3);
            float sky = smoothstep(0.0,90.0,p.y);
            float3 glass = mix(float3(0.046,0.086,0.128),float3(0.21,0.37,0.50),sky);
            glass *= 0.84+0.22*variation;
            float3 stone = \(frontier ? "float3(0.21,0.25,0.28)" : "float3(0.51,0.50,0.46)");
            float mask = pane.x*pane.y;
            if (\(balcony ? "true" : "false")) {
                mask *= 0.57+0.43*pane.y;
                stone *= 0.68+0.32*pane.x;
            }
            if (\(frontier ? "true" : "false")) {
                float edge = min(abs(p.x+53.0),abs(p.x+89.7));
                float corner = n.z>0.65 ? edge : min(abs(p.z+295.6),abs(p.z+242.7));
                glass *= 0.60+0.40*smoothstep(1.4,3.1,corner);
            }
            float3 finish = mix(stone,glass,mask);
            _surface.diffuse.rgb = finish;
            _surface.emission.rgb += finish*(0.16+0.34*mask);
            """]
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
                        let border = (9...10).contains(dx) && (row+5)%8<2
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
            var uv = SCNMatrix4MakeScale(1/size,1/size,1)
            uv.m41 = 0.5-0.8/size
            uv.m42 = 0.5+70.2/size
            if !lane && !inlay {
                // Centre the outer repeats symmetrically on the plaza axis.
                // Bitmap rows run opposite to the site's Z direction.
                uv.m41 -= 3/32.0
                uv.m42 += 3/32.0
            }
            m.diffuse.contentsTransform = uv
            // Reflected daylight on open paving under the tower shadow.
            // Preserve the darker contact strip at the feet and curb.
            m.name = lane ? "Plaza centre tiles" : (inlay ? "Plaza inset" : "Plaza field")
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float plazaBounce;
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float clear = smoothstep(-120.0,-104.0,p.z)*(1.0-smoothstep(-52.0,-30.0,p.z));
            // The 24 texels of each tile include one recessed grout strip.
            // Filter both the bevel and the fine aggregate at grazing angles.
            float2 tiles = _surface.diffuseTexcoord*\(Float(n));
            float2 phase = fract(tiles);
            float2 footprint = fwidth(tiles);
            float2 bevel = smoothstep(float2(0.0),float2(0.075),phase)
                         - smoothstep(float2(0.88),float2(0.96),phase);
            float2 fine = 1.0-smoothstep(float2(0.025),float2(0.18),footprint);
            float2 stoneUV = tiles*24.0;
            float2 sampleID = floor(stoneUV);
            float3 seed = fract(float3(sampleID.xyx)*float3(0.1031,0.1030,0.0973));
            seed += dot(seed,seed.yzx+33.33);
            float grain = fract((seed.x+seed.y)*seed.z)-0.5;
            float resolved = 1.0-smoothstep(0.025,0.105,max(footprint.x,footprint.y));
            float weather = 0.023*sin(p.x*3.7+p.z*1.42)*sin(p.z*2.34-p.x*0.94);
            float wear = dot(1.0-bevel,fine);
            _surface.diffuse.rgb *= 1.0+weather+0.19*grain*resolved-0.18*wear;
            _surface.roughness = 0.72+0.10*wear+0.12*grain*resolved;
            float mask = _surface.multiply.r;
            float shade = (1.0-smoothstep(0.46,0.94,mask))*smoothstep(0.04,0.36,mask);
            float curb = smoothstep(5.66,5.71,p.y)*(1.0-smoothstep(5.73,5.80,p.y));
            float3 fill = float3(0.35,0.33,0.29)*shade+float3(0.43,0.37,0.28)*curb;
            _surface.emission.rgb += _surface.diffuse.rgb*fill*clear*plazaBounce;
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"plazaBounce")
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
        case .arcadeGlass:
            configureArcadeGlass(m)
        case .sampleGlass:
            m.diffuse.contents = rgb(0.66,0.78,0.81,0.042)
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.14
            m.shaderModifiers = [.surface: """
            #pragma body
            float edge = 1.0-abs(dot(normalize(_surface.normal),normalize(_surface.view)));
            _surface.diffuse.a += 0.23*edge*edge;
            """]
        case .sampleChina:
            m.diffuse.contents = rgb(0.98,0.95,0.89)
            m.roughness.contents = 0.18
            m.emission.contents = rgb(0.53,0.48,0.39)
        case .currySauce, .curryCrumb:
            let sauce = mat == .currySauce
            let tone = sauce ? rgb(0.53,0.20,0.046) : rgb(0.89,0.49,0.095)
            m.diffuse.contents = tone
            m.emission.contents = tone
            m.emission.intensity = 0.36
            m.roughness.contents = sauce ? 0.25 : 0.87
            if !sauce {
                tiled(mineralFinish(base:(230,143,51)),size:0.31)
            }
        case .crossingBrick:
            panel(rgb(0.61,0.37,0.32),rgb(0.36,0.25,0.21),size:0.26,lineWidth:6,noise:0.12)
        case .gardenLawn:
            panel(rgb(0.31,0.47,0.17),rgb(0.29,0.45,0.16),size:3.9,noise:0.094)
        case .clippedHedge:
            panel(rgb(0.24,0.39,0.095),rgb(0.21,0.36,0.08),size:1.38,noise:0.17)
        case .palmBark:
            tiled(mineralFinish(base:(132,105,85)),size:1.18)
            m.roughness.contents = 0.97
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 bark = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float furrow = sin(76.0*bark.x+83.0*bark.z+sin(4.0*bark.y));
            float fiber = smoothstep(0.0,0.85,furrow)*(1.0-smoothstep(0.3,2.8,fwidth(furrow)));
            float band = 0.91+0.14*sin(3.2*bark.y+sin(6.1*bark.z));
            float shade = 1.0-0.44*smoothstep(9.4,11.5,bark.y);
            _surface.diffuse.rgb *= (band-0.19*fiber)*shade;
            """]
            m.isDoubleSided = true
        case .palmShade,.palmSun:
            m.diffuse.contents = mat == .palmShade ? rgb(0.16,0.30,0.08) : rgb(0.54,0.64,0.18)
            m.roughness.contents = 0.92
            m.isDoubleSided = true
        case .planterSoil:
            m.diffuse.contents = rgb(0.17,0.13,0.097)
            m.roughness.contents = 1
            m.shaderModifiers = [.surface:"""
            #pragma body
            float2 s = floor(_surface.diffuseTexcoord*120.0);
            _surface.diffuse.rgb *= 0.57+0.88*fract(sin(dot(s,float2(9.17,3.27)))*4721.0);
            """]
        case .planterSlat:
            m.diffuse.contents = rgb(0.62,0.395,0.221)
            m.roughness.contents = 0.58
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float offset = p.x-47.6;
            float localZ = p.z+69.0-4.45*round((p.z+69.0)/4.45);
            float seat = 1.0-step(-0.516,offset);
            float face = step(abs(localZ),0.931);
            float u = mix((offset+0.516)/0.104,(localZ+0.93)/0.104,face);
            u = mix(u,(offset+1.07)/0.092,seat);
            float v = mix(p.y-5.6,localZ,seat);
            float t = fract(sin(floor(u)*21.32+round((p.z+69.0)/4.45))*736.7);
            float grain = 48.0*u+1.4*sin(5.1*v+t*12.0)+0.8*sin(9.9*v+u);
            float resolved = 1.0-smoothstep(0.008,0.06,fwidth(u));
            float edge = smoothstep(0.0,0.058,min(fract(u),0.9-fract(u)));
            float finish = 0.82+0.28*t+resolved*(0.09*sin(grain)+0.04*sin(2.7*grain)+0.12*(1.0-edge));
            float contact = smoothstep(0.0,0.13,abs(offset+0.518)+abs(p.y-6.05));
            _surface.diffuse.rgb *= finish*(0.65+0.35*contact);
            """]
        case .plazaLeaf:
            m.diffuse.contents = rgb(0.39,0.53,0.17)
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float green = fract(sin(dot(abs(n),float3(34.1,71.2,11.9)))*536.4);
            _surface.diffuse.rgb *= mix(float3(0.49,0.62,0.77),float3(1.32,1.19,0.94),green);
            _surface.emission.rgb += _surface.diffuse.rgb*(0.11+0.16*abs(n.y));
            """]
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
            m.name = "Plaza punched stainless steel"
            m.diffuse.contents = rgb(0.54,0.55,0.56)
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float rimReflection;
            #pragma body
            float2 grid = _surface.diffuseTexcoord / float2(0.105,0.102);
            float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 view = normalize(scn_frame.inverseViewTransform[3].xyz-p);
            // Use the visible side even when the triangular plan is mirrored.
            if (dot(n,view)<0.0) n = -n;
            float3 ray = reflect(-view,n);
            float height = smoothstep(0.0,1.24,_surface.diffuseTexcoord.y);
            float band = min(_surface.diffuseTexcoord.y,1.242-_surface.diffuseTexcoord.y);
            // Preserve staggered holes until their projected diameter
            // falls below a pixel. Blend the unresolved rows toward their
            // mean coverage instead of shrinking each hole to a pinprick.
            float2 footprint = fwidth(grid);
            float pixel = max(footprint.x,footprint.y);
            float detail = (1.0-smoothstep(0.42,0.91,pixel))*smoothstep(0.03,0.05,band);
            grid.x += 0.5*fmod(floor(grid.y),2.0);
            float2 aperture = (fract(grid)-0.5)*float2(1.0,0.102/0.105);
            float r = length(aperture);
            float blur = clamp(0.44*pixel,0.009,0.26);
            float hole = 1.0-smoothstep(0.2667-blur,0.2667+blur,r);
            float bevel = max(0.0,1.0-abs(r-0.275)/(0.034+blur));
            if (hole*detail>0.985) { discard_fragment(); }
            float sky = smoothstep(-0.03,0.26,ray.y);
            float sunset = smoothstep(-0.6,0.7,ray.x);
            float3 pavement = mix(float3(0.105,0.13,0.155),float3(0.38,0.309,0.20),sunset);
            float3 reflected = mix(pavement,float3(0.41,0.56,0.74),sky);
            float reveal = 0.25+0.75*smoothstep(0.01,0.64,height);
            float lip = 0.5+0.5*smoothstep(0.0,0.09,band);
            float metal = 1.0-0.88*mix(0.23,hole,detail);
            _surface.emission.rgb += rimReflection*reflected*reveal*lip*metal;
            _surface.emission.rgb += detail*bevel*max(0.0,aperture.y*2.1-aperture.x)*0.48*metal;
            _surface.diffuse.rgb *= metal*(1.0+0.31*bevel*detail)*lip;
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"rimReflection")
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
            panel *= mix(1.0,0.216+0.584*daylight,grazing);
            panel *= mix(float3(1.0),float3(0.88,0.96,1.08),grazing*(1.0-daylight));
            _surface.diffuse.rgb = panel*(0.64+0.52*daylight);
            _surface.emission.rgb += panel*(0.045+paving+openDeck*0.35*daylight);
            _surface.roughness = 0.44+0.09*tint-0.04*relief;
            """]
        case .towerSkin:
            // Mipmap the fine scoring and panel seals independently of
            // the moving highlights on the pressed metal.
            m.name = "Tower pressed aluminium"
            tiled(bitmap(width:512,height:1088) { rect in
                rgb(0.756,0.736,0.711).setFill()
                rect.fill()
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
            #pragma arguments
            float facetRelief;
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
            // Integrate each narrow reveal over its projected pixel
            // width. A fixed threshold breaks the diagonal into dots at
            // the bridge and can make a seam flash as the camera moves.
            float footprint = max(0.002,0.48*fwidth(edge));
            float border = (1.0-smoothstep(1.79-footprint,1.79+footprint,edge))*
                           (1.0-smoothstep(0.05,0.15,inset));
            float2 dist = abs(edge-float2(1.79,0.42));
            float2 halfSeal = float2(0.063,0.044);
            float2 coverage = (min(dist+footprint,halfSeal)-max(dist-footprint,-halfSeal))/
                              (2.0*footprint);
            float gap = abs(fract(v+0.5)-0.5);
            float span = max(0.003,0.48*fwidth(v));
            float lap = 1.0-0.59*clamp((min(gap+span,0.011)-max(gap-span,-0.011))/(2.0*span),0.0,1.0);
            float2 score = abs(fract(float2(u+0.5*v,u-0.5*v)*4.0+0.5)-0.5);
            float incised = 0.88+0.12*smoothstep(0.0,0.038,min(score.x,score.y));
            float3 rim = float3(0.49,0.443,0.397)*lap*incised;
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
            // Each course contains eight rows of embossed triangles.
            // Split the rhombus on its short diagonal, then pick the nearest
            // edge in barycentric space to recover the three pressed faces.
            float2 grid = float2(u-0.5*v,v)*8.0;
            float2 cell = fract(grid);
            float flip = cell.x+cell.y>1.0 ? -1.0 : 1.0;
            if (flip<0.0) cell = 1.0-cell;
            float3 bary = float3(cell,1.0-cell.x-cell.y);
            // Blend only across the projected width of each crease.
            // The footprint comes from unwrapped coordinates, so cell
            // boundaries do not turn off the relief.
            float pixel = max(fwidth(grid.x),fwidth(grid.y));
            float nearest = min(bary.x,min(bary.y,bary.z));
            float3 weights = 1.0-smoothstep(0.0,max(0.008,0.68*pixel),bary-nearest);
            weights /= weights.x+weights.y+weights.z;
            float2 tilt = flip*float2(0.866*(weights.z-weights.x),0.5*(weights.x+weights.z)-weights.y);
            // Project the eye onto the sheet axes, with the horizontal
            // direction reversed on the mirrored halves of the elevation.
            float side = p.x>p.y ? sign(local.y)*view.z : sign(local.x)*view.x;
            float vertical = dot(view,normalize(float3(0.6245*plane.x,1.0,0.6245*plane.z)));
            float2 direction = float2(side,vertical);
            float detail = 1.0-smoothstep(0.19,0.52,pixel);
            // Near the pier caps the underside of each fold sees the
            // bright forecourt against a shaded field. The upper rows
            // receive more uniform skylight. Keep the mean centred.
            float low = 1.0-smoothstep(0.9,6.9,v);
            float glimmer = dot(tilt,direction)*(0.32+0.19*low)
                          + (0.025+0.267*low)*tilt.y;
            float foldLight = 1.0+facetRelief*detail*glimmer;
            // Downward-facing titanium picks up the shaded paving.
            // Attenuate the cool sky contribution on the outer slopes,
            // keeping the recessed folds and bright returns independent.
            float slope = smoothstep(0.70,0.83,radial)*(1.0-reveal);
            reflected *= mix(float3(1.0),float3(0.88,0.80,0.71),slope);
            float3 metal = mix(_surface.diffuse.rgb*(0.923+0.154*sheet)*foldLight,rim,border);
            float seals = dot(clamp(coverage,0.0,1.0),float2(0.71,0.55));
            metal *= 1.0-slope*seals*(1.0-smoothstep(0.05,0.15,inset));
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
            _surface.emission.rgb += metal*below*inward*(0.018+0.772*floorLight);
            _surface.roughness = 0.48+0.105*sheet;
            _surface.metalness *= shade;
            """]
            // The bay-facing aluminium sees the shaded Event Plaza instead
            // of the open station approach. Filter the final environment
            // contribution too, including SceneKit's specular component.
            m.shaderModifiers?[.fragment] = """
            #pragma arguments
            float waterfrontLight;
            #pragma body
            float3 panelPos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 panelN = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 sight = normalize(panelPos-scn_frame.inverseViewTransform[3].xyz);
            float3 reflectedRay = reflect(sight,panelN);
            float west = 0.8-panelPos.x;
            float outerWall = 31.2+0.6245*(panelPos.y-27.3);
            // The shaded glass and paving cool the lowest courses of the
            // station elevation. Fade to the warmer sheet above the piers.
            float onStation = smoothstep(0.70,0.83,abs(panelN.z))*(1.0-smoothstep(0.12,0.55,abs(outerWall+panelPos.z)));
            float plazaLift = smoothstep(29.0,36.0,panelPos.y);
            float3 plazaTint = mix(float3(0.73,0.876,1.045),float3(0.916,1.027,1.126),plazaLift);
            _output.color.rgb *= mix(float3(1.0),plazaTint,onStation);
            // Only the station apex insert sits 14 mm proud of the 192 mm
            // folded rim. Its recessed finish receives less reflected light
            // than the adjacent sheets (station photo 08, tower-elevation).
            if (abs(west)<0.45 && panelPos.y>49.44 && panelPos.y<49.85 &&
                abs(outerWall+panelPos.z+0.206)<0.005) {
                _output.color.rgb *= 0.49;
            }
            float onWest = smoothstep(0.70,0.83,abs(panelN.x))*(1.0-smoothstep(0.12,0.55,abs(outerWall-west)));
            // Beyond the corner the station face gradually loses reflected
            // daylight at grazing incidence. Keep its frontal response.
            float corner = smoothstep(0.56,0.85,abs(panelN.z))*smoothstep(18.0,33.0,west);
            corner *= smoothstep(0.36,0.89,sight.x)*(1.0-smoothstep(0.12,0.55,abs(outerWall-abs(panelPos.z))));
            if (onWest+corner>0.0) {
                float course = smoothstep(29.0,51.5,panelPos.y);
                float falloff = mix(0.64,0.245,course);
                float energy = mix(1.0,falloff,onWest);
                energy *= 1.0-0.51*corner;
                // Intersect the reflected ray with the two pitched glass
                // planes. Soft bounds approximate blurred images of the
                // gable and its steel ribs on the pressed surface.
                float glint = 0.0;
                for (int i=0;i<2;i++) {
                    float s = i==0 ? -1.0 : 1.0;
                    float pitch = s*(4.03/12.95);
                    float t = (panelPos.y-22.81+pitch*panelPos.z)/max(0.05,-reflectedRay.y-pitch*reflectedRay.z);
                    float2 hit = panelPos.xz+reflectedRay.xz*t;
                    float width = clamp(0.19*t,1.0,12.0);
                    float2 dist = abs(hit-float2(-66.315,s*6.475))-float2(19.765,6.475);
                    float aperture = 1.0-smoothstep(-width,width,max(dist.x,dist.y));
                    float ribs = 0.5+0.5*cos((hit.x+85.115)*0.66842);
                    glint += aperture*smoothstep(0.0,3.0,t)*(0.14+0.05*ribs);
                }
                float3 tint = energy*float3(0.985,1.0,1.045);
                tint += onWest*glint*float3(0.94,1.0,1.12);
                _output.color.rgb *= mix(float3(1.0),tint,waterfrontLight);
            }
            """
            m.setValue(NSNumber(value:Float(1)),forKey:"waterfrontLight")
            m.setValue(NSNumber(value:Float(1)),forKey:"facetRelief")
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
        case .southRoofSkin:
            panel(rgb(0.88,0.90,0.91),rgb(0.63,0.68,0.71),size:3,lineWidth:1.35,noise:0.021,roughness:0.64)
            m.emission.contents = rgb(0.33,0.35,0.37)
        case .southPlanting:
            panel(rgb(0.49,0.64,0.21),rgb(0.49,0.64,0.21),size:2,noise:0.23,roughness:1)
            m.shaderModifiers = [.surface:"""
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 uv = p.xz;
            float patch = sin(dot(uv,float2(1.43,2.25)))*cos(uv.y*0.61)+0.41*sin(uv.x*6.5+uv.y*3.3);
            float edge = min(p.x+102.18,-94.5-p.x);
            float light = 0.68+0.32*smoothstep(0.0,0.55,edge);
            float bay = abs(fract((p.z-250.0)/36.0+0.5)-0.5)*36.0;
            light *= 0.72+0.28*smoothstep(0.0,1.1,max(bay-3.2,-95.64-p.x));
            _surface.diffuse.rgb *= float3(1.0+0.17*patch,1.0+0.1*patch,1.0-0.08*patch)*light;
            _surface.emission.rgb = _surface.diffuse.rgb*0.38;
            """]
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
            m.roughness.contents = 0.23
            m.metalness.contents = 0.32
            m.shaderModifiers = [.surface:"""
            #pragma body
            float2 moduleUV = _surface.diffuseTexcoord*float2(2.0,1.0);
            float2 cell = floor(moduleUV);
            float tone = fract(sin(dot(cell,float2(8.11,14.93)))*583.3);
            float resolved = 1.0-smoothstep(0.12,0.55,max(fwidth(moduleUV.x),fwidth(moduleUV.y)));
            _surface.diffuse.rgb *= float3(0.45,0.91,1.05)*(1.0+(tone-0.5)*0.21*resolved);
            _surface.emission.rgb += float3(0.001,0.012,0.022);
            _surface.roughness += (tone-0.5)*0.06*resolved;
            """]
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
            m.name = "South lower timber"
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float timberLight;
            #pragma body
            float3 woodPos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 woodN = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            // Lower deck. Luminaires run beside the longitudinal members,
            // 605 mm off axis. Their paired centres flank the transverse grid.
            float woodPitch = 61.0/12.0;
            float rail = clamp(round((woodPos.x+79.395)/woodPitch),0.0,11.0);
            float railX = -79.395+rail*woodPitch;
            float crossZ = 250.0+6.0*round((woodPos.z-250.0)/6.0);
            float spill = 0.0;
            for (int j=0; j<2; ++j) {
                float lampZ = crossZ+(j==0 ? -0.76 : 0.76);
                if (lampZ<250.0 || lampZ>394.0) continue;
                float3 delta = float3(railX,12.23,lampZ)-woodPos;
                float face = max(0.0,dot(woodN,normalize(delta)));
                float depth = smoothstep(-0.18,0.24,delta.y);
                spill += (0.07+face*0.93)*(0.20+0.80*depth)/(0.14+dot(delta,delta)*1.8);
            }
            float along = abs(woodN.x)>0.5 ? woodPos.z : woodPos.x;
            float grain = 0.5+0.5*sin(68.0*woodPos.y+0.42*sin(along*2.6));
            float detail = 1.0-smoothstep(0.016,0.052,fwidth(woodPos.y));
            _surface.diffuse.rgb *= 1.0+0.12*detail*(grain-0.5);
            _surface.emission.rgb += timberLight*(float3(0.012,0.006,0.002)
                                     +float3(0.36,0.21,0.12)*spill);
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"timberLight")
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
            m.name = "West service plates"
            // Two alternating diagonal ribs form a repeating raised tread.
            // Bake the highlights and recesses for stable mipmaps down the hall.
            tiled(bitmap(width:1536,height:768) { rect in
                tileImage(base:rgb(0.66,0.654,0.65),line:rgb(0.54,0.53,0.52),
                          lineWidth:0.5,noise:0.09).draw(in:rect)
                let ribs = NSBezierPath()
                for j in 0..<48 {
                    for i in 0..<96 {
                        let x = CGFloat(16*i+8), y = CGFloat(16*j+8)
                        let dy:CGFloat = (i+j).isMultiple(of:2) ? 5 : -5
                        ribs.move(to:CGPoint(x:x-5,y:y-dy))
                        ribs.line(to:CGPoint(x:x+5,y:y+dy))
                    }
                }
                ribs.lineCapStyle = .round
                ribs.lineWidth = 4
                rgb(0.36,0.35,0.35).setStroke()
                ribs.stroke()
                ribs.transform(using:AffineTransform(translationByX:-1,byY:1.7))
                ribs.lineWidth = 2.7
                rgb(0.82,0.82,0.8).setStroke()
                ribs.stroke()
            },size:1)
            m.roughness.contents = 0.53
            m.metalness.contents = 0.32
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
        case .westHeader:
            m.diffuse.contents = rgb(0.58,0.54,0.47)
            m.roughness.contents = 0.34
            m.metalness.contents = 0.67
            m.isDoubleSided = true
        case .westChord:
            m.diffuse.contents = rgb(0.71,0.7,0.66)
            m.roughness.contents = 0.54
            m.metalness.contents = 0.18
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
            m.name = "West upper roof lining"
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float westBounce;
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 station = p.xz-float2(74.3,85.3);
            float2 bay = abs(fract(station/44.0+0.5)-0.5)*44.0;
            float2 lights = abs(fract(station/11.0)-0.5)*11.0;
            float falloff = exp(-dot(lights,lights)*0.095);
            float edge = smoothstep(17.5,21.5,max(bay.x,bay.y));
            float tray = p.z>151.3 ? bay.y : bay.x;
            float shadow = 1.0-0.58*exp(-tray*tray*0.62);
            float2 grid = abs(fract(station/2.75+0.5)-0.5)*2.75;
            float joint = smoothstep(0.014,0.035+min(0.08,fwidth(p.y)),min(grid.x,grid.y));
            float3 light = float3(0.34,0.319,0.29)+float3(0.53,0.51,0.48)*falloff+float3(0.16,0.18,0.24)*edge;
            _surface.emission.rgb += _surface.diffuse.rgb*light*shadow*westBounce;
            _surface.diffuse.rgb *= mix(0.45,1.0,joint);
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"westBounce")
            m.isDoubleSided = true
            m.roughness.contents = 0.85
        case .westSphere:
            m.name = "West 1 cobalt sphere"
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.03,0.065,0.23)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 norm = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 incident = normalize(pos-scn_frame.inverseViewTransform[3].xyz);
            float3 ray = reflect(incident,norm);
            float2 hit = pos.xz+ray.xz*(12.39-pos.y)/max(0.05,ray.y);
            float2 lamps = float2(4.0*clamp(round(hit.x/4.0),-6.0,10.0),
                                  65.0+4.0*clamp(round((hit.y-65.0)/4.0),0.0,18.0));
            float2 delta = hit-lamps;
            float filterWidth = clamp(length(fwidth(hit)),0.04,2.5);
            // Only the perimeter carries downlights. The nearest 2F
            // balcony obscures the far rows at low angles of reflection.
            float rim = step(29.0,lamps.x)+step(lamps.x,-13.0)+step(128.0,lamps.y)+step(lamps.y,86.0);
            float2 spacing = lamps-float2(\(World.westSphereCentre.x),\(World.westSphereCentre.z));
            float visibility = saturate(rim)*exp(-0.0105*dot(spacing,spacing));
            float spec = visibility*exp(-dot(delta,delta)/(0.062+0.22*filterWidth*filterWidth));
            float edge = pow(1.0-saturate(-dot(norm,incident)),4.0);
            float sky = smoothstep(-0.82,0.92,norm.y);
            float3 blue = float3(0.003,0.007,0.046)*(0.26+1.54*sky);
            _surface.diffuse.rgb = blue+float3(0.052,0.062,0.096)*edge
                +float3(1.0,0.94,0.86)*spec*step(0.05,ray.y)/(1.0+filterWidth*filterWidth);
            """]
        case .atriumScreen:
            // Trace the reflection in the front glass to the far clerestory
            // or to the underside of the glazed roof, whichever comes first.
            m.name = "West display cover glass"
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.014,0.014,0.024)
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
            float beamBlur = min(0.25,0.4*length(fwidth(grid))/pitch);
            float pane = smoothstep(0.025,0.085+beamBlur,min(bars.x,bars.y));
            float diag = abs(fract((grid.x+grid.y)/5.5+0.5)-0.5);
            float frame = smoothstep(0.02,0.046,diag);
            float light = smoothstep(8.2,10.1,hit.y)*(1.0-smoothstep(21.0,23.0,abs(grid.x)));
            float transmission = 0.24+0.76*smoothstep(14.5,15.5,hit.y);
            float mask = (0.16+0.84*pane*frame)*light*transmission;
            // Fold the far pier pair into the lower reflected band.
            float pier = abs(abs(grid.x)-2.5);
            mask *= mix(1.0,smoothstep(0.49,0.68+fwidth(pier),pier),step(wallT,roofT));
            float ticker = exp(-11.0*max(point.y-6.85,0.0));
            float glint = exp(-6.5*abs(point.y-9.42)-18.0*abs(abs(point.x-8.0)-0.82));
            _surface.diffuse.rgb = float3(0.0006,0.0006,0.0012)+float3(0.046,0.048,0.072)*mask
                +float3(0.105,0.104,0.119)*ticker+float3(0.55,0.31,0.105)*glint;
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
                let paper = rgb(0.925, 0.902, 0.855), stone = rgb(0.415, 0.465, 0.405)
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
                let sand = rgb(0.805,0.71,0.58)
                square(48/Self.atriumSlab,sand)
                for _ in 0..<4 {
                    for j in -6...6 {
                        basalt.setFill()
                        // Half a slab of sand frames the 70-slab field.
                        // Each radial band meets this border without a gap.
                        CGRect(x:CGFloat(j*5)-0.5,y:35.5,width:1,height:43.5).fill()
                    }
                    let turn = NSAffineTransform()
                    turn.rotate(byDegrees:90)
                    turn.concat()
                }
                // The side aisles continue under the rear galleries. Keep
                // their warm cross bands clear of the central diamond field.
                for side:CGFloat in [-1,1] {
                    rgb(0.36,0.305,0.265).setFill()
                    for j in 7...11 {
                        CGRect(x:side>0 ? 35.5 : -61,y:CGFloat(j*5)-0.5,width:25.5,height:1).fill()
                        CGRect(x:side>0 ? 35.5 : -61,y:CGFloat(-j*5)-0.5,width:25.5,height:1).fill()
                    }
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
                // Photo 40 puts both diagonal stone edges 37 slab widths
                // along the axes. The surrounding grid stays 70 slabs wide.
                clip.move(to:CGPoint(x:0,y:37))
                clip.line(to:CGPoint(x:37,y:0))
                clip.line(to:CGPoint(x:0,y:-37))
                clip.line(to:CGPoint(x:-37,y:0))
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
        case .annexOutlet:
            m.name = "Annex flush inserts"
            m.diffuse.contents = rgb(0.29,0.25,0.21)
            m.roughness.contents = 0.58
            m.shaderModifiers = [.surface: """
            #pragma body
            float p = _surface.diffuseTexcoord.x*50.0;
            float rib = smoothstep(0.24,0.36,abs(fract(p)-0.5));
            _surface.diffuse.rgb *= 0.58+1.65*mix(0.4,rib,1.0-smoothstep(0.25,0.65,fwidth(p)));
            """]
        case .annexChannel:
            m.name = "Annex ribbed covers"
            m.diffuse.contents = rgb(0.715,0.70,0.67)
            m.metalness.contents = 0.22
            m.roughness.contents = 0.58
            m.shaderModifiers = [.surface: """
            #pragma body
            // UVs count whole plates along the run and one across.
            float2 uv = _surface.diffuseTexcoord;
            float2 fw = max(fwidth(uv),float2(0.0001));
            float2 edge = abs(fract(uv+0.5)-0.5);
            float2 joint = (1.0-smoothstep(float2(0.0),float2(0.009,0.006)+fw,edge))
                         * min(float2(1.0),float2(0.014,0.009)/fw);
            float rib = cos(uv.x*6.283185*19.0)*(1.0-smoothstep(0.22,0.6,19.0*fw.x));
            float wear = 0.97+0.06*fract(sin(floor(uv.x)*13.37)*17425.0);
            float shade = (1.0-0.53*max(joint.x,joint.y))*(1.0+0.31*rib)*wear;
            _surface.diffuse.rgb *= shade;
            _surface.emission.rgb += float3(0.095,0.088,0.079)*shade;
            """]
        case .annexFloor:
            m.name = "Annex slab"
            tiled(slabImage(south:true),size:11.5)
            m.roughness.contents = 0.65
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
            // Align the saw cuts to the hall axes and soften their edges
            // as they recede. The paired lights sit midway between cuts.
            float2 seam = (0.5-abs(uv))*6.0;
            float2 fw = max(fwidth(a.xz),float2(0.001));
            float2 line = (1.0-smoothstep(float2(0.0),fw+0.006,seam))*min(float2(1.0),0.009/fw);
            float joint = max(line.x,line.y);
            float patch = fract(sin(dot(floor((a.xz-origin)/6.0+0.5),float2(53.4,16.8)))*8173.0);
            float tone = (0.965+0.07*patch)*(1.0-0.37*joint);
            _surface.diffuse.rgb *= tone*float3(1.05,1.02,0.98);
            _surface.emission.rgb += wash*float3(1.0,0.86,0.68)*gain*tone;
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
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 pos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            if (pos.x > 530.0 && pos.z > -136.0 && pos.z < 79.0) {
                // Wall wash from successive lighting bays below the catwalk.
                float along = abs(pos.x+0.6165*pos.z-625.1)<0.55 ? pos.z+135.5 :
                              (abs(pos.z+15.5)<0.45 || abs(pos.z+135.5)<0.45 ||
                               abs(pos.z-8.2)<0.45 || abs(pos.z-68.2)<0.45 ?
                               pos.x-573.0 : pos.z-8.2);
                float bay = (fract(along/6.0)-0.5)*6.0;
                float dy = pos.y-8.2;
                float pool = exp(-0.29*bay*bay-0.19*dy*dy);
                float shade = 0.74+0.26*smoothstep(4.0,7.4,pos.y);
                _surface.diffuse.rgb *= shade+0.55*pool;
                _surface.emission.rgb += float3(0.054,0.044,0.034)*pool;
            }
            """]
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
        case .guideShell, .guideBase:
            let face = mat == .guideShell
            m.diffuse.contents = face ? rgb(0.97,0.95,0.9) : rgb(0.852,0.788,0.69)
            m.emission.contents = face ? rgb(0.26,0.255,0.23) : rgb(0.17,0.15,0.12)
            m.roughness.contents = 0.59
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
            float deskReflection;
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
            // Alternating green and warm stone under the desk and map stand.
            if (hallP.x>=56.1 && hallP.x<=62.7 && hallP.z < -12.4) {
                float lane = abs(fract((hallP.x-56.1)/1.1+0.25)-0.5);
                float edge = smoothstep(0.25-aa,0.25+aa,lane);
                stone = mix(float3(0.87,0.68,0.425),float3(0.056,0.107,0.083),edge);
            }
            float pillar = length(float2(bay,abs(hallUV.y)-11.65));
            float2 deskDelta = hallP.xz-float2(60.0,-14.65);
            float counter = max(0.0,length(deskDelta)-1.78);
            float rackGap = length(max(abs(hallP.xz-float2(57.13,-13.65))-float2(0.355,0.26),float2(0.0)));
            float kioskGap = length(max(abs(hallP.xz-float2(57.82,-13.49))-float2(0.265,0.275),float2(0.0)));
            float gap = min(counter,min(rackGap,kioskGap));
            float contact = exp(-gap*gap*92.0);
            stone *= (1.0-0.46*exp(-pillar*pillar))*(1.0-0.34*exp(-gap*gap*4.0)-0.52*contact);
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
            // Reflected rays reaching the information bay before the side wall.
            // Intersect the three curved bands from the public side, then
            // depth-test the two freestanding signs against the nearest hit.
            if (slope.y < -0.001 && hallP.z > -15.03 && edgeH > 0.0) {
                float2 rayEnd = hallP.xz+slope*min(3.55,edgeH);
                if (rayEnd.y < -12.55 && min(hallP.x,rayEnd.x)<62.2 && max(hallP.x,rayEnd.x)>56.5) {
                    float3 reflected = lightReturn;
                    float nearest = edgeH;
                    float speed2 = max(dot(slope,slope),0.00001);
                    float projection = -dot(slope,deskDelta)/speed2;
                    float2 closest = deskDelta+slope*projection;
                    float miss2 = dot(closest,closest);
                    for (int k=0;k<3;k++) {
                        float radius = k==0 ? 1.81 : (k==1 ? 1.94 : 1.78);
                        float base = k==0 ? 0.0 : (k==1 ? 0.52 : 2.16);
                        float top = k==0 ? 0.52 : (k==1 ? 1.08 : 3.305);
                        float chord = radius*radius-miss2;
                        float h = max(base,projection-sqrt(max(0.0,chord)/speed2));
                        float blur = 0.026+0.043*h;
                        float2 q = deskDelta+slope*h;
                        if (h<nearest && h<top+blur && q.y>=0.0 && dot(q,q)<(radius+blur)*(radius+blur)) {
                            float cover = (1.0-smoothstep(top-blur,top+blur,h))*(1.0-smoothstep(radius,radius+blur,length(q)));
                            float3 paint = k==0 ? float3(0.33,0.265,0.196) : float3(0.64,0.58,0.46);
                            if (k==2) paint *= 1.0-0.86*(1.0-smoothstep(0.15,0.35,length(float2(q.x,h-3.0))));
                            if (k==1) paint *= 1.0-0.6*smoothstep(0.97,1.08,h);
                            reflected = mix(lightReturn,paint*(0.64+0.36*q.y/radius),cover);
                            nearest = h;
                        }
                    }
                    for (int j=0;j<2;j++) {
                        float h = ((j==0 ? -13.55 : -13.31)-hallP.z)*invSlope.y;
                        float lateral = abs(hallP.x+h*slope.x-(j==0 ? 57.13 : 57.82));
                        float width = j==0 ? 0.355 : 0.226;
                        float blur = 0.025+0.05*h;
                        if (h>0.0 && h<min(nearest,1.84) && lateral<width+blur) {
                            float3 tone = j==0 ? float3(0.23,0.26,0.27) : float3(0.72,0.65,0.53);
                            if (j==0) tone += float3(0.14,0.11,0.06)*cos(h*30.5);
                            if (j==1 && h>1.02) tone = h<1.32 ? float3(0.046,0.09,0.14) : float3(0.51,0.12,0.065);
                            tone *= 1.0-0.90*smoothstep(1.47,1.57,h);
                            float cover = (1.0-smoothstep(width-blur,width+blur,lateral))*(1.0-smoothstep(1.64,1.84,h));
                            reflected = mix(reflected,tone,cover);
                            nearest = h;
                        }
                    }
                    lightReturn = mix(lightReturn,reflected,deskReflection);
                }
            }
            lightReturn *= 1.0-0.78*contact;
            float viewWeight = smoothstep(0.0,0.5,hallCam.y-hallP.y)*(1.0-smoothstep(11.5,12.0,abs(hallUV.y)));
            float sheen = hallReflection*viewWeight*(0.08+0.32*pow(1.0-facing,2.1));
            _surface.diffuse.rgb *= 1.0-sheen;
            _surface.emission.rgb += lightReturn*sheen;
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"hallReflection")
            m.setValue(NSNumber(value:Float(1)),forKey:"deskReflection")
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
            let finish = mat == .westCover ? """
            float2 uv = _surface.diffuseTexcoord;
            float2 plate = abs(fract(uv)-0.5);
            float2 blur = clamp(fwidth(uv)*0.65,float2(0.0006),float2(0.09));
            float edge = min((0.497-plate.x)/blur.x,(0.494-plate.y)/blur.y);
            float rim = smoothstep(-1.0,1.0,edge);
            float band = floorP.y>15.0 ? 0.1667 : 0.105;
            float strip = floorP.y>15.0 ? plate.y : plate.x;
            float aa = floorP.y>15.0 ? blur.y : blur.x;
            float insert = 1.0-smoothstep(band-aa,band+aa,strip);
            float seam = 1.0-smoothstep(0.0,0.004+aa,abs(strip-band));
            float recess = floorP.y>15.0 ? length(float2((plate.x-0.354)*1.74,plate.y))-0.024 :
                length(float2(max(0.0,plate.x-0.029)*2.0,plate.y-0.31))-0.009;
            float hole = 1.0-smoothstep(-0.002,0.004+aa,recess);
            float resolve = 1.0-smoothstep(0.008,0.046,max(blur.x,blur.y));
            float3 alloy = mix(float3(0.91,0.93,1.02),float3(1.27,1.29,1.36),insert);
            float shade = (0.34+0.66*rim)*(1.0-0.57*seam*resolve)*(1.0-0.94*hole*resolve);
            _surface.diffuse.rgb *= mix(float3(1.0),alloy*shade,westFinish);
            _surface.roughness = 0.54-0.1*insert+0.21*hole;
            """ : """
            // Cool diffuse return at grazing angles on worn epoxy.
            float incidence = abs(normalize(eyeP-floorP).y);
            float wearBand = sin(floorP.x*1.32+sin(floorP.z*0.81))*cos(floorP.z*1.47);
            float polish = pow(1.0-incidence,3.0)*(0.87+0.13*wearBand);
            _surface.emission.rgb += westFinish*float3(0.089,0.092,0.097)*polish;
            _surface.roughness = 0.35+0.055*wearBand;
            """
            m.shaderModifiers = [.surface: """
            #pragma arguments
            float westFinish;
            #pragma body
            float3 floorP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eyeP = scn_frame.inverseViewTransform[3].xyz;
            \(finish)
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
            m.setValue(NSNumber(value:Float(1)),forKey:"westFinish")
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
            if (((atr.y>20.39 && atr.y<20.5) || (atr.y>23.79 && atr.y<23.91)) && ((atr.z>21.68 && atr.z<37.9 &&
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
                float wash = exp(-abs(atr.y-8.96)*2.55)*rear;
                // Reduce light behind the balcony rail and on the return
                // above the air outlets. Preserve the continuous cove.
                float lowerWall = smoothstep(5.44,5.71,atr.y)*(1.0-smoothstep(8.54,9.03,atr.y));
                gain *= 1.0-0.34*rear*lowerWall;
                float upperWall = smoothstep(9.79,9.92,atr.y)*(1.0-smoothstep(12.2,12.43,atr.y));
                gain *= 1.0-0.30*rear*upperWall;
                _surface.emission.rgb += float3(1.0,0.85,0.63)*wash*0.46;
                float lid = smoothstep(19.8,21.0,atr.z)*(1.0-smoothstep(33.3,33.6,atr.z));
                lid *= 1.0-smoothstep(0.03,0.1,abs(atr.y-12.43));
                // Downlights at x=4n and z=129,133,137. Keep the rear
                // edge dim while warming the panel around each recessed rim.
                float2 lampDelta = entry-float2(4.0*clamp(round(entry.x*0.25),-6.0,10.0),
                                                129.0+4.0*clamp(round((entry.y-129.0)*0.25),0.0,2.0));
                float bulbD = dot(lampDelta,lampDelta);
                float lampHalo = 0.32*exp(-4.7*bulbD)+0.095*exp(-0.63*bulbD);
                float backFade = 1.0-smoothstep(129.0,141.0,entry.y);
                _surface.emission.rgb += float3(1.0,0.82,0.57)*lid*(0.022+0.075*backFade+lampHalo);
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
            if (tileP.y>5.59 && tileP.y<5.72 && tileP.z>218.6 && tileP.z<407.1 &&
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
                float bar = hallHit.y-(229.08+6.0*clamp(round((hallHit.y-229.08)/6.0),2.0,28.0));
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
                // Project the opposite surfaces into the limestone. As the
                // eye moves, the mullions and timber band slide across it.
                float face = slope.x>0.0 ? -91.84 : -101.54;
                float travel = (face-tileP.x)/(abs(slope.x)>0.01 ? slope.x : 0.01);
                float wallZ = tileP.z+travel*slope.y;
                float onWall = smoothstep(243.0,245.0,wallZ)*(1.0-smoothstep(403.0,405.0,wallZ));
                float reflection = onWall*smoothstep(0.0,0.6,travel)*(1.0-smoothstep(5.5,8.3,travel));
                float mullion = abs(fract((wallZ-243.08)/1.76+0.5)-0.5);
                float light = smoothstep(0.018,0.19,mullion)*(1.0-smoothstep(2.56,3.54,travel));
                float timber = smoothstep(2.21,3.05,travel)*(1.0-smoothstep(5.12,5.95,travel));
                float3 reflected = slope.x<0.0 ? float3(0.21,0.225,0.24)*light : float3(0.12,0.068,0.034)*timber;
                // The nearest alternating triangle in each group occludes
                // both the window reflection and the soft skylight at its foot.
                float groupZ = tileP.z<293.9 ? 258.7 : (tileP.z<358.05 ? 329.1 : 394.6);
                if (abs(tileP.z-groupZ)<5.8 && tileP.x < -96.0) {
                    float contact = 0.0;
                    for (int k=-1;k<=1;k++) {
                        float side = k==0 ? -1.0 : 1.0;
                        float2 local = float2(side*(tileP.x+99.4),tileP.z-groupZ-float(k)*2.7);
                        float edgeDist = max(-local.x-0.74,0.521*(local.x-1.16)+0.854*abs(local.y));
                        float hard = 1.0-smoothstep(-0.34,-0.06,edgeDist);
                        float soft = 1.0-smoothstep(-0.28,0.48,edgeDist);
                        contact = max(contact,0.45*hard+0.41*soft);
                        // Mirror ray reaches the top of the seat at 47 cm.
                        float2 hit = local+slope*float2(side,1.0)*0.41;
                        float clip = max(-hit.x-0.74,0.521*(hit.x-1.16)+0.854*abs(hit.y));
                        reflection *= smoothstep(-0.19,0.26,min(edgeDist,clip));
                    }
                    shade *= 1.0-contact;
                    sky *= 1.0-contact;
                    glint *= 1.0-contact;
                }
                _surface.emission.rgb += reflected*reflection;
                _surface.diffuse.rgb *= 1.0-0.18*reflection;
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
        if mat == .wallPanel {
            let daylight = m.shaderModifiers?[.surface] ?? "#pragma body"
            m.shaderModifiers = [.surface: daylight + "\n" + """
            // Warm reflected light on the two returns under the side coves.
            if (atr.z>24.9 && atr.z<34.1 && abs(atr.x)>29.4 && abs(atr.x)<35.2 && atr.y<4.81) {
                float wallWash = 0.145+0.26*exp(-1.7*abs(4.55-atr.y));
                float feather = smoothstep(24.9,25.65,atr.z)*smoothstep(29.4,30.5,abs(atr.x));
                _surface.emission.rgb += float3(1.0,0.88,0.72)*wallWash*feather*smoothstep(0.0,0.36,atr.y);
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
            float shine = (1.0-smoothstep(19.8,22.0,extent))*(0.003+0.032*exp(-broad*3.6));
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
            // Reflect the twelve gallery supports in the polished floor.
            // Closest approach in plan gives the reflected height and
            // lateral miss distance. Roughness broadens the higher details.
            float planSpeed = max(0.001,length(eyeRay.xz));
            float2 planDir = eyeRay.xz/planSpeed;
            float pierReflection = 0.0;
            float pierLight = 0.0;
            for (int row=0;row<3;row++) {
                float2 axis = row==0 ? float2(22.0) :
                    (row==1 ? float2(22.0,2.5) : float2(2.5,22.0));
                float radius = row==2 ? 0.55 : 0.63;
                for (int quadrant=0;quadrant<4;quadrant++) {
                    float2 centreP = axis*float2((quadrant&1)==0 ? 1.0 : -1.0,
                                               (quadrant&2)==0 ? 1.0 : -1.0);
                    float2 deltaP = centreP-atr.xz;
                    float distP = dot(deltaP,planDir);
                    float heightP = distP/planSpeed;
                    float missP = abs(dot(deltaP,float2(-planDir.y,planDir.x)));
                    float blurP = 0.06+0.048*max(distP,0.0);
                    float weightP = smoothstep(0.0,0.38,distP)*(1.0-smoothstep(11.2,13.0,heightP));
                    weightP *= radius/(radius+blurP);
                    float bodyP = 1.0-smoothstep(max(0.0,radius-blurP),radius+blurP,missP);
                    pierReflection = max(pierReflection,bodyP*weightP);
                    float haloP = 1.0-smoothstep(0.25,1.34+blurP,missP);
                    pierLight = max(pierLight,haloP*weightP*(1.0-smoothstep(0.26,1.62,abs(heightP-11.42))));
                }
            }
            _surface.diffuse.rgb *= 1.0-pierReflection*(0.32+0.31*grazing);
            _surface.emission.rgb += float3(1.0,0.77,0.53)*(0.031*pierReflection+0.12*pierLight);

            // The opaque pan shades the floor more strongly at the foot.
            // Higher up, light from the skylight spreads around both edges.
            float runZ = worldFloor.y-97.95;
            float spanH = clamp(runZ*15.0/27.5,0.0,15.0);
            float penumbra = 0.14+0.34*spanH;
            // Include the lattice outriggers and diffuse sky blocked by the
            // gallery behind the inclined span. Its inner edge is at x=-12.5.
            float outerX = \(WestLongTruss.axis + WestLongTruss.outer);
            float sideGap = max(-12.5-worldFloor.x-0.19*spanH,worldFloor.x-0.14*spanH-outerX);
            float spanGap = max(sideGap,max(-runZ-1.24,runZ-29.75));
            float spanShade = (1.0-smoothstep(-penumbra,penumbra,spanGap))/(1.0+0.078*spanH);
            float toeGap = length(max(float2(abs(worldFloor.x+10.5)-1.65,abs(runZ+0.55)-0.86),float2(0.0)));
            float toeShade = 1.0-smoothstep(0.0,0.46,toeGap);
            float outerFoot = length(max(abs(worldFloor-float2(outerX,\(WestLongTruss.contact)))-float2(0.14,0.22),float2(0.0)));
            float lowerContact = max(toeShade,1.0-smoothstep(0.0,0.46,outerFoot));
            // Intersect the reflected ray with the moving lane underside.
            float divisor = 1.0-eyeRay.z*(15.0/27.5);
            float hitH = (runZ*(15.0/27.5)-0.76-atr.y)/(abs(divisor)<0.001 ? 0.001 : divisor);
            float2 hitP = worldFloor+eyeRay.xz*hitH;
            float spread = 0.11+0.055*abs(hitH)*planSpeed;
            float hitGap = max(abs(hitP.x+10.5)-1.64,max(97.95-hitP.y,hitP.y-125.45));
            float reflectedPan = smoothstep(0.0,0.23,hitH)*(1.0-smoothstep(-spread,spread,hitGap));
            float galleryShade = smoothstep(6.0,14.0,-worldFloor.x);
            galleryShade *= (1.0-smoothstep(17.0,26.0,-worldFloor.x));
            galleryShade *= smoothstep(-4.0,3.0,runZ)*(1.0-smoothstep(20.0,31.0,runZ));
            float occlusion = (1.0-0.98*spanShade)*(1.0-0.58*lowerContact)*(1.0-0.66*galleryShade);
            _surface.emission.rgb *= occlusion*(1.0-0.86*reflectedPan);
            // The cabinet fronts are vertical planes. Intersect the
            // reflected ray at each face, then blur the three shelf rows
            // with distance. The glass only emits into the public aisle.
            if (worldFloor.y>115.0 && abs(atr.x)>17.0) {
                float bankSide = sign(atr.x);
                float wallX = bankSide>0.0 ? 42.74 : -26.96;
                float aisle = (wallX-worldFloor.x)*bankSide;
                float outward = eyeRay.x*bankSide;
                float cabinetLight = 0.0;
                float contact = 0.0;
                for (int k=0;k<3;k++) {
                    float z0 = k==0 ? 132.78 : (k==1 ? 136.73 : 137.99);
                    float gap = aisle-(k==0 ? 0.844 : 0.794);
                    float h = gap/max(0.025,outward);
                    float offsetZ = worldFloor.y-z0+eyeRay.z*h;
                    float falloff = 0.05+0.047*max(gap,0.0);
                    float row = clamp(round((h+atr.y-1.385)/0.278),-1.0,1.0);
                    float dy = abs(h+atr.y-1.385-row*0.278);
                    float cover = 1.0-smoothstep(0.47,0.54+falloff,abs(offsetZ));
                    cabinetLight += cover*(1.0-smoothstep(0.065,0.125+falloff,dy));
                    float2 delta = max(float2(gap,abs(worldFloor.y-z0)-0.6),float2(0.0));
                    contact = max(contact,exp(-5.8*length(delta)));
                }
                _surface.diffuse.rgb *= 1.0-0.76*contact;
                _surface.emission.rgb += float3(0.85,0.88,1.0)*cabinetLight*step(0.025,outward)
                    *0.32*exp(-0.16*max(0.0,aisle-0.8));
            }
            // Polished granite beneath the blue sphere and West 1 cabinet.
            float2 toBall = worldFloor-float2(\(World.westSphereCentre.x),\(World.westSphereCentre.z));
            float2 toPost = worldFloor-float2(\(World.westCabinet.x),\(World.westCabinet.y));
            float baseShade = exp(-2.7*length(toBall))+exp(-5.4*max(0.0,length(toPost)-0.36));
            _surface.diffuse.rgb *= 1.0-0.77*saturate(baseShade);
            float3 mirrorRay = normalize(float3(eyeRay.x,1.0,eyeRay.z));
            float3 target = float3(-toBall.x,\(World.westSphereCentre.y)-atr.y,-toBall.y);
            float miss = length(cross(mirrorRay,target));
            float blueCast = (1.0-smoothstep(0.48,1.22,miss))*step(0.0,dot(mirrorRay,target));
            _surface.diffuse.rgb *= 1.0-float3(0.42,0.38,0.16)*blueCast*exp(-0.29*length(toBall));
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
            // In oblique views a pixel covers many fine inclusions.
            // Retain the coarser mineral clusters without a fixed screen grain.
            float2 rock = float2(atr.x-atr.z*0.71,atr.z+atr.x*0.71)*7.2;
            float3 rockHash = fract(floor(rock).xyx*float3(0.097,0.113,0.101));
            rockHash += dot(rockHash,rockHash.yzx+27.63);
            float cluster = fract((rockHash.y+rockHash.z)*rockHash.x);
            float clusterAA = 1.0-smoothstep(0.65,2.3,length(fwidth(rock)));
            float mineralWeight = smoothstep(0.009,0.18,_surface.diffuse.g)*polish;
            _surface.diffuse.rgb *= 1.0+clusterAA*(cluster-0.5)*(0.056+0.40*mineralWeight);
            // Square metal rim set into the rotated paving on the
            // entrance side, ten diagonal slab pitches from the origin.
            float2 lid = abs(float2(atr.x+atr.z,atr.z-atr.x)*0.707107+10.0*slab);
            float rim = abs(max(lid.x,lid.y)-0.137);
            // A second cover follows the unrotated joints near the
            // West escalator. Its centre is estimated from photo 40.
            float2 cover = abs(worldFloor-float2(-2.145,102.429));
            rim = min(rim,abs(max(cover.x,cover.y)-0.14));
            float aa = max(0.001,0.5*fwidth(rim));
            float line = (1.0-smoothstep(0.005,0.009+aa,rim))*min(1.0,0.011/aa);
            _surface.diffuse.rgb = mix(_surface.diffuse.rgb,float3(0.23,0.19,0.14),line);
            // The frosted roof scatters direct light over the inlay.
            // Diffuse roof light fills the dark minerals most noticeably
            // near the centre, away from the shadows of the side galleries.
            // Shade after evaluating the mineral colours so that a shadow
            // crossing limestone does not introduce dark granite flecks.
            _surface.diffuse.rgb *= occlusion*(1.0-0.44*reflectedPan);
            float skylightSpan = 1.0-smoothstep(16.0,24.0,edge);
            float darkFill = 1.0-smoothstep(0.24,0.49,_surface.diffuse.g);
            float fill = mix(0.092,0.51,darkFill)*skylightSpan;
            _surface.emission.rgb += _surface.diffuse.rgb*float3(1.02,1.0,0.99)*fill;
            float diffuseSky = 0.64*skylightSpan;
            _surface.emission.rgb += _surface.diffuse.rgb*float3(1.03,1.0,0.96)*diffuseSky;
            _surface.diffuse.rgb *= 1.0-diffuseSky;
            """, .fragment: """
            #pragma body
            // The outside sky map is occluded by the atrium roof. Retain
            // the projected glass, lamps and vending cases in emission,
            // filtering only the remaining direct and environment light.
            float3 floorP = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 atriumD = abs(floorP.xz-float2(8.0,107.3));
            float perimeter = smoothstep(14.0,24.0,max(atriumD.x,atriumD.y));
            float3 inside = _surface.emission.rgb + _surface.diffuse.rgb *
                mix(float3(1.04,1.035,1.02),float3(1.19,1.105,0.97),perimeter);
            float sunSide = smoothstep(8.0,19.0,floorP.x-8.0);
            float outside = mix(0.26,0.095,sunSide);
            _output.color.rgb = mix(inside,_output.color.rgb,outside);
            """ ]
        }
        if mat == .portalRod || mat == .steel || mat == .truss || mat == .atriumGrate {
            var modifiers = m.shaderModifiers ?? [:]
            let prior = modifiers[.surface] ?? "#pragma body"
            modifiers[.surface] = prior + "\n" + """
            // Sky bounced off the warm granite reaches the underside of
            // the tubular frame. Keep the service grating in partial shade.
            float3 webP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 webXZ = abs(webP.xz-float2(8.0,107.3));
            // The cream tubular truss picks up diffuse light from the
            // atrium paving. Keep the recessed pan dark between the chords.
            if (webP.x > -12.6 && webP.x < -7.25 && webP.z>96.64 && webP.z<127.71) {
                float level = 15.0*clamp((webP.z-97.95)/27.5,0.0,1.0);
                float height = webP.y-level;
                // The polished channels immediately below the rubber
                // handrails pick up alternating roof lights and rafters.
                if (height>0.925 && height<0.970 && abs(abs(abs(webP.x+10.5)-0.805)-0.665)<0.032) {
                    float3 view = normalize(webP-scn_frame.inverseViewTransform[3].xyz);
                    float band = 0.5+0.5*cos((webP.z+view.z*6.0)*1.62);
                    _surface.emission.rgb += float3(1.0,0.95,0.84)*(0.36+0.42*band);
                }
                if (webP.z>97.8 && height > -1.65 && height<1.09) {
                    float bounce = smoothstep(0.26,0.69,_surface.diffuse.g);
                    _surface.emission.rgb += float3(0.244,0.211,0.162)*bounce;
                    _surface.diffuse.rgb *= float3(1.0,0.97,0.91);
                }
            }
            if (max(webXZ.x,webXZ.y)<22.5 && webP.y>20.5 && webP.y<25.85) {
                float wash = smoothstep(20.5,23.0,webP.y);
                float3 webN = (scn_frame.inverseViewTransform * float4(_surface.normal,0.0)).xyz;
                float bounce = 0.45+0.55*max(0.0,-webN.y);
                _surface.emission.rgb += float3(0.081,0.066,0.052)*wash*bounce;
            }
            """
            m.shaderModifiers = modifiers
        }
        if mat == .darkGlass || mat == .dark || mat == .steel || mat == .pierFrame {
            var modifiers = m.shaderModifiers ?? [:]
            let prior = modifiers[.surface] ?? "#pragma body"
            modifiers[.surface] = prior + "\n" + """
            // Recessed grille, triangular returns and diagonal joints under the
            // conference floors. Light from the deck reaches the ribs
            // more readily than the cavities behind them.
            float3 hubP = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float2 hub = abs(hubP.xz-float2(0.8,0.0));
            if (hubP.y>33.31 && hubP.y<33.62 && max(hub.x,hub.y)<11.6) {
                float ribs = \(mat == .steel || mat == .pierFrame ? "0.56" : "0.16");
                _surface.diffuse.rgb *= ribs;
                _surface.metalness *= 0.33;
                _surface.roughness = 0.63;
            }
            """
            m.shaderModifiers = modifiers
        }
        // Soft light from the three ceiling rows across the 2F entrances.
        // Include the floor beyond the sill and the return under the lintel.
        if mat == .lobbyFloor || mat == .hallBase || mat == .southWainscot || mat == .canopy || mat == .wallPanel {
            var mods = m.shaderModifiers ?? [:]
            let body = mods[.surface] ?? "#pragma body"
            mods[.surface] = body + "\n" + """
            float3 entryP = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            if (entryP.y>=5.59 && entryP.y<9.04 && entryP.x > -91.94 && entryP.x < -79.8) {
                float entryZ = min(abs(entryP.z-310.06),abs(entryP.z-380.66));
                float entryWidth = 1.0-smoothstep(3.9,5.1,entryZ);
                float entryLength = 1.0-smoothstep(-85.0,-79.8,entryP.x);
                float lampDist = min(entryZ,abs(entryZ-3.0));
                float pool = exp(-lampDist*lampDist*0.81);
                float heightGain = 0.62+0.38*exp(-abs(entryP.y-5.63)*1.95);
                float strength = entryWidth*entryLength*heightGain*(0.55+0.30*pool);
                _surface.emission.rgb += float3(0.37,0.48,0.68)*strength;
            }
            """
            m.shaderModifiers = mods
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
        // The service cavity between the timber and the upper slab sees
        // reflected interior light. Attenuate outdoor specular highlights
        // on the cable trays, braces and insulated ducts inside it.
        if mat == .rail || mat == .steel || mat == .truss || mat == .southDuct || mat == .slab {
            var modifiers = m.shaderModifiers ?? [:]
            modifiers[.fragment] = (modifiers[.fragment] ?? "#pragma body") + "\n" + """
            {
                float3 servicePos = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                if (servicePos.y>12.18 && servicePos.y<14.97 &&
                    abs(servicePos.x+49.5)<31.0 && abs(servicePos.z-322.0)<72.0) {
                    float bayX = (servicePos.x+79.395)/(61.0/12.0);
                    float railDist = abs(bayX-round(bayX))*(61.0/12.0);
                    float station = (servicePos.z-250.0)/6.0;
                    float lampDist = abs(station-round(station))*6.0-0.76;
                    float bounce = exp(-1.7*(railDist*railDist+lampDist*lampDist));
                    float3 warm = float3(0.51,0.46,0.40)+float3(0.33,0.29,0.23)*bounce;
                    _output.color.rgb *= warm;
                }
            }
            """
            m.shaderModifiers = modifiers
        }
        if mat == .clippedHedge || mat == .palmShade || mat == .palmSun || mat == .plazaLeaf {
            // Light reaches the outer shoots but falls off rapidly toward
            // the stems of the four interlocking driveway evergreens.
            var mods = m.shaderModifiers ?? [:]
            let body = mods[.surface] ?? "#pragma body\n"
            mods[.surface] = body + """

            float3 shrub = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float2 bed = abs(shrub.xz-float2(-99.45,-34.905));
            if (bed.x<3.65 && bed.y<3.65 && shrub.y<8.6) {
                float2 branch = bed-float2(1.17,1.155);
                float tip = max(0.0,(shrub.y-5.45)*0.78);
                float radius = length(float3(branch,tip));
                float outer = smoothstep(1.68,2.24,radius);
                float skirt = smoothstep(0.58,2.7,shrub.y);
                float cluster = sin(7.3*shrub.x+4.4*shrub.y)*sin(8.7*shrub.z-5.2*shrub.y);
                float light = (0.23+0.92*outer)*(0.53+0.47*skirt)*(1.0+0.32*cluster);
                float edge = smoothstep(3.33,3.64,max(bed.x,bed.y));
                float3 foliage = mix(light*float3(0.75,1.0,0.86),float3(1.0),edge);
                _surface.diffuse.rgb *= foliage;
                _surface.emission.rgb *= foliage;
            }
            """
            m.shaderModifiers = mods
        }
        // The side balconies intercept the roof light at both levels.
        // In photo 40 the recessed 1F portals are darker than the front
        // panels. Keep the rear cove and luminous fixtures independent.
        switch mat {
        case .officeWall, .wallPanel, .hallBase, .slab, .steel, .ceiling,
             .lobbyFloor, .atriumFloor, .westDeck, .concrete, .shellMetal:
            var mods = m.shaderModifiers ?? [:]
            mods[.fragment] = (mods[.fragment] ?? "#pragma body")+"\n"+"""
            {
                float3 w = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                float span = abs(w.x-8.0);
                // The walls beyond the open Room 5 and kitchenette doors
                // receive borrowed light from the gallery. Let the eye
                // adapt on entering, as in the adjoining corridor.
                if (w.x>47.9 && w.x<55.19 && w.z>135.0 && w.z<146.16 && w.y>5.6 && w.y<9.0) {
                    float3 eye = scn_frame.inverseViewTransform[3].xyz;
                    float depth = smoothstep(47.9,49.8,w.x);
                    float entry = smoothstep(37.0,47.9,eye.x);
                    float shade = depth*(1.0-entry)*(1.0-smoothstep(8.2,9.0,w.y));
                    _output.color.rgb *= 1.0-0.84*shade;
                }
                if (span>26.0 && span<44.0 && w.z>77.0 && w.z<144.0 && w.y>=0.0 && w.y<10.0) {
                    float side = smoothstep(77.0,85.0,w.z)*(1.0-smoothstep(138.0,144.0,w.z));
                    side *= 1.0-smoothstep(40.0,44.0,span);
                    float floor2 = smoothstep(5.25,5.62,w.y);
                    float cover = smoothstep(26.0,36.0,span);
                    float recess = smoothstep(35.3,38.2,span);
                    float bounce = 0.10*exp(-abs(w.y-1.45)*0.85);
                    float lower = mix(0.36+bounce,0.115+0.45*bounce,recess);
                    float cove = exp(-abs(w.y-8.98)*2.4);
                    // The lit corridor adapts gradually as the visitor
                    // crosses the gallery edge. Ceiling panels cast a
                    // diffuse pool on the landing, clear of meeting rooms.
                    float3 eye = scn_frame.inverseViewTransform[3].xyz;
                    float inside = smoothstep(29.0,36.0,abs(eye.x-8.0));
                    inside *= smoothstep(5.4,6.9,eye.y)*(1.0-smoothstep(8.6,10.0,eye.y));
                    float panelX = w.x>8.0 ? 46.375 : -29.775;
                    float panelZ = 113.5+3.0*clamp(round((w.z-113.5)/3.0),0.0,9.0);
                    float2 delta = w.xz-float2(panelX,panelZ);
                    float panel = exp(-0.18*dot(delta,delta))*smoothstep(111.0,113.0,w.z);
                    float upper = 0.255+0.43*cove+(0.205*inside+0.105*panel)*(1.0-cove);
                    // Light falls off toward the floor inside the deep
                    // West 1 return, beyond the last glazed side bay.
                    float bay = smoothstep(110.9,112.4,w.z)*smoothstep(39.5,43.0,w.x);
                    upper *= 1.0-0.71*bay*(1.0-inside)*(1.0-cove);
                    float attenuation = mix(lower,upper,floor2);
                    float amount = side*cover*(1.0-smoothstep(9.0,10.0,w.y));
                    _output.color.rgb *= mix(float3(1.0),float3(1.0,0.90,0.76)*attenuation,amount);
                }
            }
            """
            m.shaderModifiers = mods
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
    private static func eastTreadImage() -> NSImage {
        bitmap(width:1024,height:1024) { bounds in
            let ctx = NSGraphicsContext.current!.cgContext
            rgb(0.584,0.578,0.575).setFill()
            bounds.fill()
            ctx.setLineCap(.round)
            for row in 0..<64 {
                for col in 0..<64 {
                    let slope:CGFloat = (row+col).isMultiple(of:2) ? 1 : -1
                    let x = CGFloat(col*16+8), y = CGFloat(row*16+8)
                    let tint = CGFloat((row*37+col*73+row*col)%17)*0.004
                    func ridge(_ offset:CGFloat,_ width:CGFloat,_ light:CGFloat) {
                        ctx.setStrokeColor(rgb(light+tint,light+tint,light+tint+0.008).cgColor)
                        ctx.setLineWidth(width)
                        ctx.move(to:CGPoint(x:x-4.4,y:y-4.4*slope+offset))
                        ctx.addLine(to:CGPoint(x:x+4.4,y:y+4.4*slope+offset))
                        ctx.strokePath()
                    }
                    ridge(-1.1,3.8,0.32)
                    ridge(0.85,2.9,0.824)
                    ridge(2.1,0.85,0.925)
                }
            }
        }
    }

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
                ctx.setAlpha(south ? (count == n ? 0.076 : 0.032) : (count == n ? 0.085 : 0.035))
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
                // Irregular abrasion where stands and wheeled equipment
                // have crossed the slab. Keep the marks inside the tile.
                for _ in 0..<92 {
                    ctx.saveGState()
                    ctx.translateBy(x:74+random()*876,y:74+random()*876)
                    ctx.rotate(by:random()*6.28)
                    for _ in 0..<23 {
                        ctx.setFillColor(rgb(0.19,0.17,0.14,0.03+random()*0.11).cgColor)
                        ctx.fillEllipse(in:CGRect(x:random()*22-11,y:random()*17-8,
                                                  width:1+random()*8,height:1+random()*3))
                    }
                    ctx.restoreGState()
                }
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

    // Periodic value noise at four scales plus individual chips. Mesh UVs
    // are in metres, so the 3.072 m tile resolves grains down to 4 mm.
    private static func mineralFinish(base: (Int,Int,Int), concrete: Bool = false) -> NSImage {
        let n = 768
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
            colorSpaceName:.deviceRGB,bytesPerRow:n*4,bitsPerPixel:32)!
        var seed:UInt64 = 0x42534754
        func grain() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40)/8388608 - 1
        }
        var field = [Float](repeating:0,count:n*n)
        for (step,strength) in [(192,Float(5)),(48,4),(12,4),(3,9)] {
            let m = n/step
            let values = (0..<(m*m)).map { _ in grain()*strength }
            for y in 0..<n {
                let row = y/step, v = Float(y%step)/Float(step)
                let a = row*m, b = (row+1)%m*m
                for x in 0..<n {
                    let i = x/step, j = (i+1)%m, u = Float(x%step)/Float(step)
                    let l = values[a+i]*(1-v)+values[b+i]*v
                    let r = values[a+j]*(1-v)+values[b+j]*v
                    field[y*n+x] += l*(1-u)+r*u
                }
            }
        }
        let pixels = rep.bitmapData!
        for i in field.indices {
            let chip = grain()
            let delta = concrete ? field[i]*0.63+chip*6 : field[i]+chip*17+chip*chip*chip*14
            let k = Int(delta.rounded())
            pixels[4*i] = UInt8(clamping:base.0+k)
            pixels[4*i+1] = UInt8(clamping:base.1+k)
            pixels[4*i+2] = UInt8(clamping:base.2+k)
            pixels[4*i+3] = 255
        }
        let image = NSImage(size:NSSize(width:n,height:n))
        image.addRepresentation(rep)
        return image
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

    // Project a wind-sheared cirrus layer onto the upper hemisphere.
    // Sampling in the horizontal plane keeps the panorama join continuous
    // and gives the streaks a common vanishing point toward the horizon.
    private static func cirrus() -> NSImage {
        let width = 2048, height = 512
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
            colorSpaceName:.deviceRGB,bitmapFormat:.alphaNonpremultiplied,bytesPerRow:width*4,bitsPerPixel:32)!
        var seed:UInt64 = 0x5a7249
        let samples:[Float] = (0..<65536).map { _ in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float(seed >> 40)/8388608-1
        }
        func noise(_ x:Float,_ y:Float) -> Float {
            let i = Int(floor(x)), j = Int(floor(y))
            let a = x-Float(i), b = y-Float(j)
            let u = a*a*(3-2*a), v = b*b*(3-2*b)
            let p = (j&255)*256, q = ((j+1)&255)*256
            let l = i&255, r = (i+1)&255
            return (samples[p+l]*(1-u)+samples[p+r]*u)*(1-v)
                 + (samples[q+l]*(1-u)+samples[q+r]*u)*v
        }
        let directions = (0..<width).map { col -> SIMD2<Float> in
            let angle = (Float(col)+0.5)*2*Float.pi/Float(width)+0.31
            return SIMD2(cos(angle),sin(angle))
        }
        let pixels = rep.bitmapData!
        for row in 0..<height {
            let elevation = (Float(height-row)-0.5)*Float.pi/1024
            let radius = 1/max(0.06,tan(elevation))
            // The longer path through low coastal haze suppresses contrast
            // near the horizon and filters the finest foreshortened wisps.
            let transmission = min(1,max(0,(elevation-0.22)/0.28))
            let haze = transmission*transmission*(3-2*transmission)
            for col in 0..<width {
                let p = directions[col]*radius
                let x = p.x+8.1, y = p.y+4.7
                let warp = noise(x*1.8,y*1.8)*0.077+noise(x*6,y*6)*0.018
                let v = y+warp
                let cover = noise(x*0.76,y*0.84)
                var density = 0.37*cover+0.38*noise(x*1.3,v*5.2)
                density += 0.22*noise(x*3.5,v*13)+0.13*noise(x*9,v*29)
                density += 0.09*noise(x*30,v*54)+0.055*noise(x*74,v*92)
                let amount = min(1,max(0,(density+0.095)*1.6))
                let offset = (row*width+col)*4
                pixels[offset] = 244
                pixels[offset+1] = 248
                pixels[offset+2] = 255
                pixels[offset+3] = UInt8(139*haze*amount*amount*(2-amount))
            }
        }
        let image = NSImage(size:NSSize(width:width,height:height))
        image.addRepresentation(rep)
        return image
    }

    private static func skyImage(zenith: NSColor, horizon: NSColor, ground: NSColor, visibleSky: Bool) -> NSImage {
        bitmap(width: 2048, height: 1024) { rect in
            let lower = CGRect(x: 0, y: 0, width: rect.width, height: rect.height / 2)
            let upper = CGRect(x: 0, y: rect.height / 2, width: rect.width, height: rect.height / 2)
            NSGradient(colors: [ground, ground, horizon], atLocations: [0, 0.9, 1], colorSpace: .sRGB)?
                .draw(in: lower, angle: 90)
            // Keep the diffuse lighting probe soft. The visible panorama
            // follows the clear-day station photo, with haze concentrated
            // in the first few degrees above the waterfront.
            if visibleSky {
                NSGradient(colors: [horizon, rgb(0.54,0.74,0.92), rgb(0.39,0.61,0.88),
                                    rgb(0.29,0.48,0.78), rgb(0.17,0.35,0.67), zenith],
                           atLocations: [0,0.055,0.15,0.29,0.58,1], colorSpace: .sRGB)?
                    .draw(in: upper, angle: 90)
                cirrus().draw(in:upper)
            } else {
                NSGradient(colors: [horizon, zenith.blended(withFraction: 0.5, of: horizon) ?? zenith, zenith],
                           atLocations: [0, 0.25, 1], colorSpace: .sRGB)?.draw(in: upper, angle: 90)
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
        paint("止まれ",-101.52,-42.84,.pi/2,2.8,.white)
        // Characters face drivers entering from the waterfront. Use one
        // stretched glyph per position along the two inbound destinations.
        for (line,z,color) in [("バスターミナル",Float(-47.53),NSColor.white),
                               ("地下駐車場",Float(-45.49),rgb(1,0.68,0.22))] {
            let symbols = Array(line)
            let step:Float = 4.48/Float(symbols.count)
            for (index,char) in symbols.enumerated() {
                paint(String(char),-102.88+step*(Float(index)+0.5),z,-.pi/2,CGFloat(step)*1.86,color)
            }
            paint("↑",-97.46,z,-.pi/2,2.12,color)
        }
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
        let face = pbr(portal ? rgb(0.96,0.97,0.95) : rgb(0.07,0.125,0.203),roughness:0.45,metalness:0.25)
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

    // The newer Galleria markers carry the red East badge alongside
    // the number. Fit the numeral by its ink height so a 1 stays narrow.
    private static func eastMarker(_ node:SCNNode, digit:String) {
        node.name = "East marker "+digit
        let badge = SCNBox(width:0.74,height:0.72,length:0.085,chamferRadius:0.065)
        let red = pbr(rgb(0.72,0.045,0.085),roughness:0.49,metalness:0.1)
        red.emission.contents = rgb(0.29,0.012,0.025)
        badge.materials = [red]
        let plate = SCNNode(geometry:badge)
        plate.name = "East badge"
        plate.simdPosition = V3(-0.55,3.31,0.044)
        node.addChildNode(plate)
        let label = SCNPlane(width:0.64,height:0.62)
        let ink = SCNMaterial()
        ink.lightingModel = .constant
        ink.diffuse.contents = bitmap(width:256,height:248) { rect in
            for (word,y,pt) in [("East",CGFloat(159),CGFloat(58)),("東",CGFloat(-12),CGFloat(149))] {
                let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:pt),.foregroundColor:NSColor.white]
                let str = word as NSString
                str.draw(at:CGPoint(x:(256-str.size(withAttributes:attrs).width)/2,y:y),withAttributes:attrs)
            }
        }
        ink.diffuse.mipFilter = .linear
        label.materials = [ink]
        let lettering = SCNNode(geometry:label)
        lettering.simdPosition.z = 0.044
        lettering.castsShadow = false
        plate.addChildNode(lettering)

        let text = SCNText(string:digit,extrusionDepth:5)
        text.font = NSFont.systemFont(ofSize:96,weight:.regular)
        text.flatness = 0.23
        text.chamferRadius = 0.35
        let front = pbr(rgb(0.87,0.86,0.85),roughness:0.49,metalness:0.1)
        front.emission.contents = rgb(0.43,0.42,0.41)
        let side = pbr(rgb(0.29,0.28,0.27),roughness:0.47,metalness:0.41)
        text.materials = [front,side,side,side,side]
        let number = SCNNode(geometry:text)
        let (a,b) = number.boundingBox
        let scale = Float(1.12)/Float(b.y-a.y)
        number.name = "Upper hall "+digit
        number.pivot = SCNMatrix4MakeTranslation((a.x+b.x)/2,(a.y+b.y)/2,a.z)
        number.simdScale = V3(scale,scale,0.069/Float(b.z-a.z))
        number.simdPosition = V3(0.51,3.08,0.004)
        node.addChildNode(number)
    }

    static let eastPosters = "Galleria event posters"

    private static func signNode(_ s: Sign) -> SCNNode {
        if s.text == "World clocks 6F" { return zoneDisplay(s) }
        if s.text == "Plaza LED" { return plazaProgram(s) }
        if s.text == "TOKYO BIG SIGHT" { return raisedLetters(s) }
        let m = SCNMaterial()
        m.lightingModel = .constant
        var size = CGSize(width: CGFloat(s.width), height: CGFloat(s.width) / 5)
        var lift: CGFloat = 0
        if s.text == "Pier caution" {
            m.diffuse.contents = bitmap(width:480,height:320) { rect in
                rgb(0.96,0.83,0.29).setFill()
                rect.fill()
                let ink = rgb(0.10,0.13,0.12)
                ink.setFill()
                CGRect(x:0,y:0,width:480,height:82).fill()
                func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ colour:NSColor) {
                    (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:colour])
                }
                label("⚠",14,139,115,ink)
                label("2.5m",155,140,121,ink)
                label("水深注意",153,92,45,ink)
                label("足もとにご注意ください",31,15,37,.white)
            }
        } else if let i = ["Design Market","Bay Studio","Travel Fair","Garden Show"].firstIndex(of:s.text) {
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
                centered("OPEN MART",226,112,.white)
                centered("オープンマート   ›   2F",25,98,ink)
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
        } else if s.text.hasPrefix("P3 landing ") {
            m.diffuse.contents = textImage(String(s.text.suffix(2)),width:440,height:240,
                                          background:.clear,color:rgb(0.06,0.06,0.07),weight:.bold)
            m.transparencyMode = .aOne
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
                        rgb(0.07,0.4,0.24).setFill()
                        CGRect(x:164,y:y+44,width:42,height:42).fill()
                        line("南",170,y+45,30,.white)
                        line(i==1 ? "1・2" : "3・4",216,y+38,41,ink)
                        if i==1 {
                            for (j,text) in ["東","西","会議"].enumerated() {
                                [rgb(0.69,0.09,0.13),rgb(0.06,0.21,0.48),rgb(0.43,0.35,0.2)][j].setFill()
                                let x = CGFloat(410+j*63)
                                CGRect(x:x,y:y+43,width:58,height:41).fill()
                                line(text,x+5,y+47,23,.white)
                            }
                        }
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
        } else if s.text == "案内端末" {
            m.diffuse.contents = bitmap(width:420,height:444) { rect in
                let ink = rgb(0.075,0.085,0.112)
                ink.setFill()
                rect.fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn:CGRect(x:122,y:244,width:176,height:176)).fill()
                textImage("i",width:156,height:193,background:nil,color:ink,weight:.bold)
                    .draw(in:CGRect(x:132,y:238,width:156,height:190))
                rgb(0.88,0.305,0.25).setFill()
                CGRect(x:0,y:0,width:420,height:222).fill()
                textImage("施設案内",width:400,height:92,background:nil,color:.white)
                    .draw(in:CGRect(x:10,y:106,width:400,height:90))
                textImage("Visitor Guide",width:360,height:62,background:nil,color:.white)
                    .draw(in:CGRect(x:30,y:32,width:360,height:62))
            }
        } else if s.text == "案内所" || s.text == "館内案内" {
            let header = s.text == "案内所"
            m.diffuse.contents = bitmap(width: 400, height: header ? 520 : 220) { rect in
                let ink = rgb(0.09,0.11,0.18)
                (header ? NSColor.clear : rgb(0.78,0.92,1)).setFill()
                rect.fill(using:.copy)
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
        } else if s.text == "お呼出番号    Order numbers" {
            m.diffuse.contents = bitmap(width:960,height:536) { rect in
                rgb(0.29,0.53,0.88).setFill()
                rect.fill()
                rgb(0.64,0.105,0.055).setFill()
                CGRect(x:0,y:444,width:960,height:92).fill()
                (s.text as NSString).draw(at:CGPoint(x:48,y:461),withAttributes:[
                    .font:NSFont.systemFont(ofSize:48,weight:.semibold),.foregroundColor:NSColor.white])
                for (i,n) in ["034","039","041"].enumerated() {
                    (n as NSString).draw(at:CGPoint(x:54+i*300,y:260),withAttributes:[
                        .font:NSFont.monospacedDigitSystemFont(ofSize:110,weight:.medium),.foregroundColor:NSColor.white])
                }
            }
        } else if s.text == "Curry plate illustration" {
            m.diffuse.contents = bitmap(width:384,height:384) { rect in
                rgb(0.103,0.071,0.058).setFill()
                rect.fill()
                func disc(_ x:Int,_ y:Int,_ diameter:Int,_ color:NSColor) {
                    color.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x,y:y,width:diameter,height:diameter)).fill()
                }
                disc(64,64,256,.white)
                disc(90,90,204,rgb(0.6,0.266,0.064))
                disc(110,129,135,rgb(1,0.956,0.845))
                for i in 0..<5 {
                    disc(180+11*i,108+31*i,42,rgb(0.89,0.56,0.17))
                }
                disc(147,167,75,.white)
                disc(164,186,39,rgb(1,0.64,0.025))
            }
        } else if s.text == "Curry & Curry   Dining" || s.text.hasPrefix("¥") {
            m.diffuse.contents = textImage(s.text,width:s.text.hasPrefix("¥") ? 320 : 1560,height:160,
                background:rgb(1,0.965,0.86),color:rgb(0.20,0.085,0.045),weight:.bold)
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
            size.height = 2.625
            let left = s.pos.x>8
            m.diffuse.contents = bitmap(width:600,height:812) { rect in
                rgb(0.955,0.94,0.915).setFill()
                rect.fill()
                rgb(0.075,0.195,0.5).setFill()
                let centre:CGFloat = left ? 408 : 192
                NSBezierPath(roundedRect:CGRect(x:centre-148,y:404,width:296,height:345),xRadius:46,yRadius:46).fill()
                for (text,y,pt) in [("West",615,82),("西",423,189),("西展示棟",231,83),("West Halls",143,72),("西展览馆 / 西展覽館 / 서 전시장",73,36)] {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:CGFloat(pt),weight:y>300 ? .semibold : .regular),
                        .foregroundColor:y>300 ? NSColor.white : NSColor.darkGray]
                    let label = text as NSString
                    let width = label.size(withAttributes:attrs).width
                    let x:CGFloat = y>300 ? centre-width/2 : (left ? 550-width : 50)
                    label.draw(at:CGPoint(x:x,y:CGFloat(y)),withAttributes:attrs)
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
        } else if s.text.hasPrefix("South hanging ") {
            let number = String(s.text.suffix(1))
            m.diffuse.contents = bitmap(width:780,height:774) { rect in
                rgb(0.65,0.45,0.315).setFill()
                rect.fill()
                for j in 0..<390 {
                    let shade = 0.047*sin(CGFloat(j)*0.29)+0.024*cos(CGFloat(j)*1.37)
                    rgb(0.65+shade,0.45+shade,0.315+shade).setFill()
                    CGRect(x:2*j,y:0,width:2,height:774).fill()
                }
                rgb(0.13,0.73,0.24).setFill()
                NSBezierPath(roundedRect:CGRect(x:481,y:284,width:252,height:252),xRadius:34,yRadius:34).fill()
                func centered(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ ink:NSColor,_ weight:NSFont.Weight) {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:ink]
                    let str = text as NSString, bounds = str.size(withAttributes:attrs)
                    str.draw(at:CGPoint(x:x-bounds.width/2,y:y-bounds.height/2),withAttributes:attrs)
                }
                centered(number,245,514,550,.white,.regular)
                centered("South",607,484,48,.white,.medium)
                centered("南",607,380,148,.white,.semibold)
                let ink = rgb(0.14,0.09,0.06)
                centered("南"+number+"ホール",390,193,53,ink,.semibold)
                centered("South Hall "+number,390,124,46,ink,.medium)
                centered("南"+number+"展厅   南"+number+"展廳   남"+number+"홀",390,63,28,ink,.regular)
            }
            m.diffuse.intensity = 1
        } else if s.text=="South outbound distances" {
            m.diffuse.contents = bitmap(width:2192,height:688) { rect in
                rgb(0.93,0.92,0.87).setFill()
                rect.fill()
                let ink = rgb(0.08,0.085,0.083)
                ink.setFill()
                let arrow = NSBezierPath()
                arrow.move(to:CGPoint(x:264,y:585))
                for (x,y) in [(445,404),(445,324),(295,474),(295,186),(233,186),(233,474),(83,324),(83,404)] {
                    arrow.line(to:CGPoint(x:x,y:y))
                }
                arrow.close()
                arrow.fill()
                func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:.medium),.foregroundColor:color]
                    let str = text as NSString
                    str.draw(at:CGPoint(x:x-str.size(withAttributes:attrs).width/2,y:y),withAttributes:attrs)
                }
                let destinations = [("東","East","東展示棟","East Halls","690m",rgb(0.70,0.11,0.13)),
                                    ("西","West","西展示棟","West Halls","530m",rgb(0.035,0.19,0.38)),
                                    ("会議","Conference","会議棟","Conference Tower","440m",rgb(0.39,0.34,0.24))]
                for (j,item) in destinations.enumerated() {
                    let x = CGFloat(741+j*529)
                    item.5.setFill()
                    NSBezierPath(roundedRect:CGRect(x:x-164,y:278,width:328,height:328),xRadius:48,yRadius:48).fill()
                    label(item.1,x,487,j==2 ? 46 : 62,.white)
                    label(item.0,x,294,j==2 ? 136 : 160,.white)
                    label(item.2,x,182,60,ink)
                    label(item.3,x,110,49,ink)
                    label(item.4,x,47,39,ink)
                }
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
        let deskRadius:CGFloat = s.text=="案内所" ? 1.791 : (s.text=="TOKYO BIG SIGHT  •  案内所" ? 1.948 : 0)
        if s.text == "Atrium column West" || deskRadius>0 {
            // Width is the developed length of the vinyl on a 1.1 m pier.
            let radius:CGFloat = deskRadius>0 ? deskRadius : 0.559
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
        node.position = SCNVector3(CGFloat(s.pos.x), CGFloat(s.pos.y) + lift, CGFloat(s.pos.z)-deskRadius)
        node.eulerAngles.x = CGFloat(s.pitch)
        node.eulerAngles.y = CGFloat(s.yaw)
        if s.text.hasPrefix("Galleria 東"), let digit = s.text.last {
            eastMarker(node,digit:String(digit))
        }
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
        let landingSteel = pbr(rgb(0.62,0.60,0.56),roughness:0.36,metalness:0.72)
        landingSteel.shaderModifiers = [.surface:"""
        #pragma body
        float3 q = (scn_node.inverseModelTransform*float4(scn_frame.inverseViewTransform*float4(_surface.position,1.0))).xyz;
        float3 eye = (scn_node.inverseModelTransform*scn_frame.inverseViewTransform[3]).xyz;
        float3 ray = normalize(q-eye);
        float band = ray.y+0.13*q.y+0.014*sign(q.z);
        float glow = exp(-65.0*(band-0.14)*(band-0.14));
        float sky = exp(-13.0*(band+0.23)*(band+0.23));
        float grain = 0.008*sin(q.y*610.0)*saturate(1.0-200.0*fwidth(q.y));
        _surface.emission.rgb += float3(1.0,0.96,0.87)*(0.025+0.27*glow+0.07*sky+grain);
        """]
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
                if e.reverseUpperDoor {
                    // Through cars have openings at both local X ends.
                    // At each end keep only the two returns beside the door.
                    let edge = CGFloat(0.78*4.5/e.half)
                    for end:CGFloat in [-4.18,4.18] {
                        for side:CGFloat in [-1,1] {
                            trim(end,1.065,side*(4.18+edge)/2,0.11,2.13,4.18-edge,lining)
                        }
                        trim(end,2.41,0,0.11,0.56,8.36,lining)
                    }
                } else {
                    trim(-4.18,1.36,0,0.11,2.72,8.42,lining)
                    trim(-4.10,1.79,0,0.08,1.36,5.54,steel)
                    trim(-4.04,1.79,0,0.06,1.27,5.31,mirror)
                    trim(-4.08,0.1,0,0.1,0.2,8.34,seam)
                }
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
                door.materials = [e.parkingCar ? landingSteel : steel]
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
                if e.yagura {
                    // Two inset panes in the moving landing assembly.
                    node.geometry = nil
                    let brushed = pbr(rgb(0.74,0.716,0.65),roughness:0.39,metalness:0.53)
                    let pane = pbr(rgb(0.28,0.38,0.40),roughness:0.17,metalness:0.34)
                    pane.transparency = 0.52
                    func leaf(_ u:CGFloat,_ v:CGFloat,_ low:CGFloat,_ high:CGFloat,_ glass:Bool = false) {
                        let box = SCNBox(width:glass ? 0.024 : 0.115,height:high-low,length:v-u,chamferRadius:0.004)
                        box.materials = [glass ? pane : brushed]
                        let panel = SCNNode(geometry:box)
                        panel.position = SCNVector3(0,(low+high)/2-1.065,(u+v)/2)
                        node.addChildNode(panel)
                    }
                    for a:CGFloat in [-0.78,0] {
                        leaf(a,a+0.78,0,0.36)
                        leaf(a,a+0.78,1.86,2.13)
                        leaf(a,a+0.255,0.36,1.86)
                        leaf(a+0.525,a+0.78,0.36,1.86)
                        leaf(a+0.255,a+0.525,0.36,1.86,true)
                    }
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

    private static func treeNodes(_ trees: [P2],scale:CGFloat = 1,offset:(from:Int,count:Int)? = nil) -> SCNNode {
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
        for (index, t) in trees.enumerated() {
            let i = index + (offset.map { index >= $0.from ? $0.count : 0 } ?? 0)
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

extension SceneBuilder {
    // World.buildRailings emits a 100 mm collision strip followed immediately
    // by its 160 mm cap. Only replace the render mesh of these paired items.
    // A closed box with double-sided alpha would composite the same infill twice.
    static func addGlazedBalustrades(_ world: World, to root: SCNNode) -> Set<Int> {
        var runs = Set<Int>()
        var positions = [SCNVector3](), normals = [SCNVector3]()
        var coords = [CGPoint](), indices = [Int32]()
        for (i,p) in world.prisms.enumerated() {
            guard p.mat == .glass, p.pts.count == 4, abs(p.y1-p.y0-1.05)<0.001,
                  i+1 < world.prisms.count else { continue }
            let cap = world.prisms[i+1]
            guard cap.mat == .rail, cap.pts.count == 4, abs(cap.y0-p.y1)<0.001,
                  abs(cap.y1-cap.y0-0.07)<0.001 else { continue }
            let j = simd_distance(p.pts[0],p.pts[1])<0.17 ? 0 : 1
            let k = (j+3)%4
            guard abs(simd_distance(p.pts[j],p.pts[j+1])-0.10)<0.001,
                  abs(simd_distance(cap.pts[j],cap.pts[j+1])-0.16)<0.001 else { continue }
            let a = (p.pts[j]+p.pts[j+1])*0.5
            let b = (p.pts[j+2]+p.pts[k])*0.5
            let capA = (cap.pts[j]+cap.pts[j+1])*0.5
            let capB = (cap.pts[j+2]+cap.pts[k])*0.5
            let length = simd_distance(a,b)
            guard length>0.4, simd_distance(a,capA)<0.001, simd_distance(b,capB)<0.001 else { continue }
            let axis = (b-a)/length
            let normal = SCNVector3(-axis.y,0,axis.x)
            let panels = CGFloat(max(1,(length/1.45).rounded()))
            let first = Int32(positions.count)
            positions += [SCNVector3(a.x,p.y0,a.y), SCNVector3(b.x,p.y0,b.y),
                          SCNVector3(b.x,p.y1,b.y), SCNVector3(a.x,p.y1,a.y)]
            normals += Array(repeating:normal,count:4)
            coords += [CGPoint.zero,CGPoint(x:panels,y:0),CGPoint(x:panels,y:1),CGPoint(x:0,y:1)]
            indices += [first,first+1,first+2,first,first+2,first+3]
            runs.insert(i)
        }
        guard !runs.isEmpty else { return runs }
        let geometry = SCNGeometry(sources:[
            SCNGeometrySource(vertices:positions),SCNGeometrySource(normals:normals),
            SCNGeometrySource(textureCoordinates:coords)
        ],elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
        let material = SCNMaterial()
        material.name = "Deck balustrade glass"
        material.lightingModel = .physicallyBased
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        material.roughness.contents = 0.17
        material.metalness.contents = 0.08
        material.diffuse.contents = bitmap(width:8,height:8) { rect in
            NSColor.white.withAlphaComponent(0.18).setFill()
            rect.fill(using:.copy)
        }
        material.shaderModifiers = [.surface: """
        #pragma transparent
        #pragma arguments
        float guardLight;
        #pragma body
        float2 uv = _surface.diffuseTexcoord;
        float2 blur = clamp(fwidth(uv)*0.5,float2(0.0005),float2(0.15));
        float along = 0.5-abs(fract(uv.x)-0.5);
        float edge = (1.0-smoothstep(0.005-blur.x,0.005+blur.x,along))*min(1.0,0.005/blur.x);
        float shoe = 1.0-smoothstep(0.057-blur.y,0.057+blur.y,uv.y);
        float underCap = smoothstep(0.965,1.0,uv.y);
        float3 eye = normalize(_surface.view);
        float3 n = normalize(_surface.normal);
        float grazing = pow(saturate(1.0-abs(dot(n,eye))),4.0);
        float3 ray = (scn_frame.inverseViewTransform*float4(reflect(-eye,n),0.0)).xyz;
        float daylight = smoothstep(-0.28,0.32,ray.y);
        float3 glass = mix(float3(0.068,0.104,0.10),float3(0.18,0.29,0.34),daylight);
        float3 glassEdge = float3(0.015,0.064,0.056);
        float3 finish = mix(glass,glassEdge,max(edge,underCap));
        finish = mix(finish,float3(0.18,0.20,0.22),shoe);
        float density = max(max(0.14+0.40*grazing,0.64*edge),max(0.44*underCap,shoe));
        _surface.diffuse.rgb = mix(glass,finish,guardLight);
        _surface.diffuse.a = mix(0.14,density,guardLight);
        _surface.emission.rgb += glass*guardLight*(0.07+0.35*grazing)*(1.0-shoe)*(1.0-edge);
        """]
        material.setValue(NSNumber(value:Float(1)),forKey:"guardLight")
        geometry.materials = [material]
        let node = SCNNode(geometry:geometry)
        node.name = "Deck balustrades"
        node.castsShadow = false
        node.renderingOrder = 10
        root.addChildNode(node)
        return runs
    }
}
