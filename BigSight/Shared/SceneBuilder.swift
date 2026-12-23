import Accelerate
import AppKit
import CoreText
import CryptoKit
import ImageIO
import Metal
import ObjectiveC
import SceneKit

private nonisolated(unsafe) var bsPackedTextureKey: UInt8 = 0

extension NSImage {
    fileprivate static func bsPacked(_ texture: MTLTexture, size: NSSize) -> NSImage {
        let img = NSImage(size: size)
        objc_setAssociatedObject(img, &bsPackedTextureKey, texture, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return img
    }
    fileprivate var bsPackedMTLTexture: MTLTexture? {
        objc_getAssociatedObject(self, &bsPackedTextureKey) as? MTLTexture
    }
}

extension SCNMaterialProperty {
    fileprivate static let bsInstallPackedUnwrap: Void = {
        let cls: AnyClass = SCNMaterialProperty.self
        let orig = class_getInstanceMethod(cls, #selector(setter: SCNMaterialProperty.contents))!
        let swiz = class_getInstanceMethod(cls, #selector(SCNMaterialProperty.bs_setContents(_:)))!
        method_exchangeImplementations(orig, swiz)
    }()

    @objc private func bs_setContents(_ value: Any?) {
        if let img = value as? NSImage, let tex = img.bsPackedMTLTexture {
            bs_setContents(tex)
        } else {
            bs_setContents(value)
        }
    }
}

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
    static var textureDevice: MTLDevice?
    static func expectedContents(for image: NSImage?) -> AnyObject? {
        (image?.bsPackedMTLTexture ?? image) as AnyObject?
    }
    private static var bitmapCache: [Data: NSImage] = [:]
    private static let exposureOffset:CGFloat = -0.35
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
                          wellEdges:[(V3,V3,V3,V3)] = [], feet:[P2] = [], furniture:[PrismItem] = [], cloth:MeshBuilder? = nil,
                          projection:P2? = nil) -> NSImage {
        let light = SCNNode()
        light.eulerAngles = sunAngles
        let ray = light.simdWorldFront
        let slope = projection ?? (P2(ray.x,ray.z) / -ray.y)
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
        guard let cg = projection.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return projection }
        let w = cg.width, h = cg.height, stride = w + 1
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let raw = ctx.data else { return projection }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let data = raw.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = w * 4
        let radius = Int(1.65*CGFloat(w)/galleriaBounds.width)
        var sum = [Int](repeating:0,count:stride*(h+1))
        for y in 0..<h {
            var row = 0
            for x in 0..<w {
                row += Int(data[y*bytesPerRow+4*x+1])
                sum[(y+1)*stride+x+1] = sum[y*stride+x+1]+row
            }
        }
        for y in 0..<h {
            let lo = max(0,y-radius), hi = min(h,y+radius+1)
            for x in 0..<w {
                let a = max(0,x-radius), b = min(w,x+radius+1)
                let total = sum[hi*stride+b]-sum[lo*stride+b]-sum[hi*stride+a]+sum[lo*stride+a]
                let mean = Float(total)/Float((hi-lo)*(b-a))
                let i = y*bytesPerRow+x*4
                let direct = Float(data[i+1])
                let level = 218+0.15*(mean-208)+0.028*(direct-mean)
                data[i] = UInt8(level)
                data[i+1] = UInt8(level+1)
                data[i+2] = UInt8(level+4)
            }
        }
        guard let out = ctx.makeImage() else { return projection }
        return packImage(out, width: w, height: h)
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
                    float span = smoothstep(413.2,413.6,hit.y)*(1.0-smoothstep(429.6,430.0,hit.y));
                    span *= 1.0-smoothstep(422.4,422.6,hit.y)*(1.0-smoothstep(423.8,424.0,hit.y));
                    float rim = 1.0-smoothstep(0.026,0.09,min(abs(hit.y-422.5),abs(hit.y-423.9)));
                    float refl = max(band,rim)*span*step(4.94,hit.x)*step(hit.x,24.95)*step(0.0,t);
                    {
                        // The screen stands 760 mm clear of the garage.
                        // Trace the backing separately so its posts slide
                        // behind the planter shelves as the viewer moves.
                        float2 back = q.yz+((-92.0-q.x)/v.x)*float2(v.y,-v.z);
                        float storey = fract((back.x-5.6)/3.133333)*3.133333;
                        float bay = abs(fract((back.y-413.4)/2.2286+0.5)-0.5)*2.2286;
                        float post = 1.0-smoothstep(0.042,0.105,bay);
                        float railDist = min(abs(storey-1.194),abs(storey-1.394));
                        float rails = 1.0-smoothstep(0.024,0.072,railDist);
                        float opening = smoothstep(1.02,1.12,storey)*(1.0-smoothstep(1.91,2.00,storey));
                        float wall = smoothstep(413.3,413.5,back.y)*(1.0-smoothstep(428.9,429.1,back.y));
                        wall *= step(5.6,back.x)*step(back.x,24.4);
                        float reveal = wall*opening*(1.0-refl);
                        _output.color.rgb *= 1.0-mix(0.82,0.37,lower)*reveal;
                        // Plain wall and open landings before the first planter.
                        if (lower<1.0 && back.y<413.4 && back.y>407.3 && back.x<24.4) {
                            float landing = smoothstep(410.5,410.7,back.y)*smoothstep(0.08,0.16,storey)*
                                            (1.0-smoothstep(2.3,2.4,storey));
                            float jamb = 1.0-smoothstep(0.08,0.16,abs(back.y-411.98));
                            float pale = (1.0-lower)*(1.0-landing*(1.0-jamb));
                            _output.color.rgb *= 1.0-0.6*(1.0-lower);
                            _output.color.rgb += float3(0.036,0.078,0.094)*pale;
                        }
                        _output.color.rgb += float3(0.052,0.12,0.124)*reveal*max(post,0.6*rails);
                        // Three steel uprights per tray bay, on the inner
                        // face of the shelves (SouthDetails.addSouthRefinements).
                        float2 inner = q.yz+((-92.61-q.x)/v.x)*float2(v.y,-v.z);
                        float pitch = mix(9.1,5.86,step(423.2,inner.y));
                        float start = inner.y<423.2 ? 413.4 : 423.9;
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
                if (p.y>4.95 && p.y<25.6 && (p.x < -92.35 || p.z > 429.43)) {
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
                _output.color.rgb *= mix(float3(1.0),float3(0.043,0.05,0.064),cover);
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

    // Interior surfaces of the TFT buildings and how strongly each mirrors its room.
    static let townFinish:[Mat:Float] = [
        .tftPanel:0, .tftPlaster:0, .tftGranite:1, .tftStone:0.3, .tftPaleBlue:0.1, .tftYellow:0.1, .tftAcoustic:0, .tftChecker:0,
        .tftMaple:0, .tftMapleFloor:0.5, .tftCherry:0, .tftMast:0, .tftBlack:0, .tftHallCarpet:0, .tftFoyerCarpet:0, .tftGreyCarpet:0,
        .tftBlueCarpet:0, .tftWovenCarpet:0, .tftOfficeCarpet:0, .tftDesk:0.15, .tftChair:0, .tftCeiling:0, .tftFrosted:0, .tftTeal:0, .tftMarble:0,
        .canopy:0, .dark:0.12, .southStone:0, .harborOak:0, .harborMaple:0, .red:0, .stationBlue:0, .taupeCarpet:0, .lobbyFloor:0.45,
        .shopStock:0, .khaki:0, .creamLeather:0, .blackLeather:0, .roomCarpet:0, .southTimber:0, .ivory:0, .clippedHedge:0,
        .planterSoil:0, .plazaLeaf:0, .palmShade:0, .palmBark:0, .meetingArt:0, .galleryMarble:0.5
    ]

    // Shared with the web viewer, which supplies q, m and eye itself.
    static let townLight:String = {
        let a = TFTPlan.atrium, c = TFTPlan.axis
        func room(_ name:String) -> String {
            let r = TFTPlan.rooms.first { $0.name.hasSuffix(name) }!
            return "q.x>\(r.lo.x) && q.x<\(r.hi.x) && q.z>\(r.lo.y) && q.z<\(r.hi.y)"
        }
        func west(_ x0:Float,_ x1:Float,_ y0:Float,_ y1:Float) -> String {
            let p = TFTPlan.west(x1,y0), r = TFTPlan.west(x0,y1)
            return "q.x>\(p.x) && q.x<\(r.x) && q.z>\(p.y) && q.z<\(r.y)"
        }
        let hall = TFTPlan.west(1293,481), hallEnd = TFTPlan.west(1538,814)
        let cx = (hall.x-hallEnd.x+5.1)/6, cz = (hall.y-hallEnd.y-2.6)/5
        return """
        if (q.x>-331.0 && q.x<-134.9 && q.z>-336.6 && q.z<-221.45 && q.y>5.55 && q.y<44.4) {
            float lo = 0.0;
            float hi = 0.0;
            float3 tone = float3(0.0);
            float3 extra = float3(0.0);
            float side = 0.74;
            float top = 0.7;
            float hall = 0.0;
            float3 ray = normalize(q-eye);
            float3 sun = float3(0.50,0.56,0.66);
            float sunny = max(0.0,dot(m,sun));
            if (q.x>-255.0) {
                bool open = q.x>\(a[0]) && q.x<\(a[1]) && q.z>\(a[2]) && q.z<\(a[3]);
                if (open || (q.y>10.0 && q.x>\(a[0]-2.75) && q.x<\(a[1]+2.75) && q.z>\(a[2]-0.52) && q.z<\(a[3]+0.52))) {
                    lo = 5.6; hi = 46.0; side = 0.84;
                    float rise = saturate((q.y-5.6)/33.0);
                    tone = mix(float3(1.22,1.16,1.08),float3(0.72,0.77,0.78),rise);
                    // Pink spill from the lit water onto the basin and paving.
                    float2 basin = q.xz-float2(\(c.x),\(c.y));
                    float3 spill = float3(1.1,0.30,0.95)*exp(-dot(basin,basin)*0.13)*saturate(m.y)*step(q.y,6.2);
                    // Office floors light their spandrels from the ribbon windows between them.
                    float band = fract((q.y-14.6)/4.15);
                    if (q.y>13.9 && q.y<39.0) { extra = float3(0.30,0.29,0.27)*exp(-6.0*min(band,1.0-band)); }
                    float3 roof = q+sun*max(0.0,(39.6-q.y)/0.56);
                    float beam = step(\(a[0]+5.5),roof.x)*step(roof.x,\(a[1]-6.4))*step(\(a[2]),roof.z)*step(roof.z,\(a[3]));
                    beam *= smoothstep(0.03,0.07,abs(fract((roof.x+220.3)/4.308+0.5)-0.5));
                    extra += float3(1.5,1.38,1.2)*beam*sunny+spill;
                } else if (q.y<8.95 && q.x>-249.12 && q.x<-140.15 && q.z>-332.7 && q.z<-227.18 && (q.z<-240.21 || q.x<-213.7 || q.x>-175.0)) {
                    lo = 5.6; hi = 8.73;
                    tone = mix(float3(1.10,1.06,1.00),float3(1.26,1.05,0.78),smoothstep(-264.0,-259.0,q.z));
                    top = 0.80;
                } else if (q.y>10.32 && q.y<14.06) {
                    lo = 11.05; hi = 14.05; tone = float3(1.10,1.05,0.96);
                } else if (q.y>35.27 && q.y<38.06 && q.x>-254.0 && q.x<-135.3 && q.z>-324.85 && q.z<-230.9) {
                    lo = 35.3; hi = 38.0; tone = float3(1.20,1.15,1.05); side = 0.86; top = 0.76;
                    if (\(room("9-B"))) { tone = float3(0.98,0.95,0.86); extra = float3(0.35)*exp(-abs(q.z+303.6)*0.7)*saturate(m.y); }
                    if (\(room("9-C"))) {
                        tone = float3(1.06,0.92,0.74);
                        // Scallops from the downlights along both long walls.
                        float spot = abs(fract((q.x+243.95)/2.4+0.5)-0.5)*2.4;
                        extra = float3(0.55,0.42,0.26)*exp(-spot*spot*2.6-abs(q.y-37.25)*1.7)*abs(m.z);
                    }
                    if (q.z<-315.8) {
                        float3 day = q.x<-215.0 ? float3(1.18,1.30,1.52) : float3(1.55,1.45,1.28);
                        tone = mix(float3(1.10,1.09,1.07),day,exp(-(q.z+324.8)*0.30));
                    }
                }
            } else if (q.x>-330.4 && q.x<-284.55 && q.z>-333.75 && q.z<-222.2 && q.y<14.12) {
                lo = 5.6; hi = 10.05; tone = float3(0.98,0.90,0.79);
                if (\(west(344,662,481,1003))) {
                    hi = 14.0; hall = 1.0; tone = float3(1.22,1.18,1.04); side = 0.60;
                    float along = abs(m.z)>0.5 ? abs(fract((q.x+323.5)/6.32+0.5)-0.5)*6.32 : abs(fract((q.z+242.9)/6.4+0.5)-0.5)*6.4;
                    float lift = q.y-10.6;
                    extra = float3(1.0,0.80,0.42)*0.75*exp(-along*along*2.4-lift*lift*(lift>0.0 ? 1.1 : 7.0))*(1.0-abs(m.y));
                } else if (\(west(903,1106,481,727))) {
                    hi = 14.0; hall = 1.0; tone = float3(1.18,1.11,1.07); side = 0.78;
                } else if (\(west(1293,1538,481,814))) {
                    hi = 13.7; hall = 2.0; tone = float3(1.60,1.27,1.02); side = 0.74; top = 0.60;
                } else if (\(west(1290,1740,866,1084))) {
                    // The foyer is daylit: soft light from the glass and sun across the carpet.
                    hi = 13.6; side = 0.66; top = 0.58;
                    float pane = -284.8-q.x;
                    tone = float3(0.50,0.48,0.46)+float3(0.34,0.36,0.38)*(exp(-pane*0.22)+exp(-(q.z+333.7)*0.24));
                    float3 hit = q+sun*(max(0.0,pane)/0.50);
                    float beam = step(-333.6,hit.z)*step(hit.z,-300.8)*step(5.9,hit.y)*step(hit.y,14.0);
                    beam *= smoothstep(0.035,0.055,abs(fract((hit.z+300.8)/1.61+0.5)-0.5));
                    beam *= smoothstep(0.55,0.62,abs(hit.z+round((-300.3-hit.z)/6.37)*6.37+300.3));
                    beam *= smoothstep(0.05,0.09,abs(hit.y-9.95))*smoothstep(0.05,0.09,abs(hit.y-8.05));
                    extra += float3(3.6,3.3,2.9)*beam*sunny*(1.0-0.75*step(10.0,q.y));
                }
            }
            if (hi>0.0) {
                float foot = max(0.0,q.y-lo);
                float level = m.y>0.0 ? mix(side,1.0,m.y) : mix(side,top,-m.y);
                float upright = 1.0-abs(m.y);
                level *= 1.0-0.09*abs(m.x);
                level *= 1.0-upright*(0.26*exp(-foot*3.6)+0.18*exp(-max(0.0,hi-q.y)*4.0));
                if (m.y<-0.5 && q.y<hi-0.6 && q.y<14.0) { level *= 0.45; }
                if (hall==1.0) {
                    // Downlight cones cross the walls below a dark ceiling.
                    level *= 1.0-upright*0.42*smoothstep(3.6,8.2,foot);
                    if (q.y>13.75) { level *= 0.3; }
                }
                float3 light = tone*level+extra;
                _surface.emission.rgb += _surface.diffuse.rgb*light*(1.0-0.30*TOWN_POLISH);
                _surface.diffuse.rgb *= 0.08;
                _surface.roughness = max(_surface.roughness,0.8);
                if (TOWN_POLISH>0.0 && m.y>0.9) {
                    float3 bounce = reflect(ray,m);
                    float climb = max(0.03,bounce.y);
                    float reach = (hi-q.y)/climb;
                    float3 seen = q+bounce*reach;
                    float blur = 0.10+reach*0.035;
                    float3 mirror = tone*0.50;
                    if (lo==5.6 && q.x>-255.0) {
                        float under = (8.73-q.y)/climb;
                        float3 panel = q+bounce*under;
                        blur = 0.05+under*0.014;
                        float2 crate = float2(abs(abs(panel.x-(\(c.x)))-2.7)-1.95,abs(panel.z+312.3)-18.7);
                        float lit = 1.0-smoothstep(-blur,blur,max(crate.x,crate.y));
                        float seam = smoothstep(0.0,0.35,abs(fract((panel.z+329.0)/4.6+0.5)-0.5)*4.6-1.95);
                        mirror = tone*(0.50+0.95*lit*(1.0-0.5*seam));
                        float2 spot = (fract(panel.xz/3.2)-0.5)*3.2;
                        mirror += float3(0.55,0.52,0.46)*(1.0-lit)*(1.0-smoothstep(0.05,0.30+blur,length(spot)))*smoothstep(3.0,9.0,under);
                        float2 gap = float2(min(panel.x-(\(a[0])),\(a[1])-panel.x),min(panel.z-(\(a[2])),\(a[3])-panel.z));
                        float well = smoothstep(-blur,blur,min(gap.x,gap.y));
                        float floors = 0.72+0.28*sin((q.y+bounce.y*14.0/max(0.2,length(bounce.xz)))*1.51);
                        mirror = mix(mirror,float3(0.80,0.84,0.86)*floors,well);
                        mirror = mix(mirror,tone*0.42,smoothstep(14.0,46.0,under)*(1.0-well));
                    } else if (hall==2.0) {
                        float2 cell = float2((seen.x-(\(hallEnd.x-0.5)))/\(cx),(seen.z-(\(hallEnd.y+1.3)))/\(cz));
                        float2 lamp = (fract(cell)-0.5)*float2(\(cx),\(cz));
                        mirror = tone*0.34+float3(3.0,2.7,2.2)*(1.0-smoothstep(0.38,0.5+blur*1.4,length(lamp)))*0.3/(0.3+blur);
                    }
                    float graze = pow(1.0-saturate(-dot(ray,m)),3.0);
                    _surface.emission.rgb += mirror*TOWN_POLISH*(0.16+0.70*graze);
                }
            }
        }
        """
    }()

    private static func lightTown(_ m:SCNMaterial,_ mat:Mat) {
        guard let polish = townFinish[mat] else { return }
        var mods = m.shaderModifiers ?? [:]
        mods[.surface] = (mods[.surface] ?? "#pragma body")+"\n"+"""
        {
            float3 q = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 m = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float3 eye = scn_frame.inverseViewTransform[3].xyz;
            \(townLight.replacingOccurrences(of:"TOWN_POLISH",with:String(polish)))
        }
        """
        m.shaderModifiers = mods
    }

    private static func townShade(_ world:World,bounds b:CGRect,deck:Float) -> NSImage {
        let scale = 448/max(b.width,b.height)
        let pieces = world.prisms.filter { item in
            guard item.y0<deck+1, item.y1>deck+0.12, let p = item.pts.first else { return false }
            return b.insetBy(dx:-1,dy:-1).contains(CGPoint(x:CGFloat(p.x),y:CGFloat(p.y)))
        }
        return bitmap(width:Int(b.width*scale)/8*8,height:Int(b.height*scale)/8*8) { rect in
            NSColor.white.setFill()
            rect.fill()
            let c = NSGraphicsContext.current!.cgContext
            c.saveGState()
            c.scaleBy(x:rect.width/b.width,y:rect.height/b.height)
            c.translateBy(x:-b.minX,y:-b.minY)
            furnitureShade(c,boxes:pieces,deck:CGFloat(deck))
            c.restoreGState()
            NSColor(white:1,alpha:0.30).setFill()
            rect.fill(using:.sourceOver)
            // A clear rim keeps the clamped map neutral beyond its floor.
            NSColor.white.setStroke()
            let rim = NSBezierPath(rect:rect); rim.lineWidth = 5; rim.stroke()
        }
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
        rubber.diffuse.contents = bitmap(width:256,height:1024) { rect in
            rgb(0.105,0.112,0.125).setFill()
            rect.fill()
            // Slightly polished contact strip with mould seams and wear.
            for i in 0..<128 {
                let dx = (CGFloat(i)-81)/31
                let value = 0.09+0.091*exp(-dx*dx)+0.009*sin(CGFloat(i)*1.43)
                rgb(value,value+0.008,value+0.016).setFill()
                CGRect(x:i,y:0,width:1,height:1024).fill()
                rgb(value*0.64,value+0.28,value+0.58).setFill()
                CGRect(x:i+128,y:0,width:1,height:1024).fill()
            }
            for i in 0..<90 {
                let x = (i*37)%124, y = (i*193)%1024
                rgb(0.35,0.35,0.37,0.24).setFill()
                CGRect(x:x,y:y,width:2,height:5+i%17).fill()
            }
            for y in [185,697] {
                rgb(0.055,0.059,0.065).setFill()
                CGRect(x:0,y:y,width:256,height:4).fill()
                rgb(0.28,0.28,0.29).setFill()
                CGRect(x:0,y:y+4,width:256,height:1).fill()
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
        if (treadP.x< -154.59 && treadP.x> -167.41 && abs(treadP.z+175.15)<1.47) {
            float edge = saturate((0.022-drop)/footprint+0.5)*min(1.0,0.022/footprint);
            float paint = smoothstep(0.06,0.22,_surface.diffuse.r-_surface.diffuse.b);
            _output.color.rgb *= 0.12+0.88*paint;
            if (abs(treadN.y)<0.5) {
                _output.color.rgb += float3(0.53,0.29,0.015)*edge;
            }
        }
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
                                paired:!ramp.oneWay,blue:ramp.rampA == P2(-154.6,-175.15),glass:galleria ? walkGlass : (westLong ? inclineGlass : glass),trim:trim)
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

    private static func townStair(_ p:V3) -> Bool {
        if p.y>42.2 { return true }
        let ends = p.z > -232.4 || p.z < -323.6
        return ends && [Float(-231.25),-157.6,-308.1].contains { abs(p.x-$0)<4.6 }
    }

    private static func townCut(_ poly:[V3],_ axis:Int,_ value:Float,_ side:Float) -> [V3] {
        var out:[V3] = []
        for i in poly.indices {
            let a = poly[i], b = poly[(i+1)%poly.count]
            let u = (a[axis]-value)*side, v = (b[axis]-value)*side
            if u>=0 { out.append(a) }
            if (u<0) != (v<0) { out.append(a+(b-a)*(u/(u-v))) }
        }
        return out
    }

    // Leave the TFT atrium open beneath its glazed lantern.
    private static func townRoof(_ face:[V3]) -> [[V3]] {
        let hole = TFTPlan.atrium
        var rest = face, pieces:[[V3]] = []
        for (axis,value,side) in [(0,hole[0],Float(-1)),(0,hole[1],1),(2,hole[2],-1),(2,hole[3],1)] {
            let outer = townCut(rest,axis,value,side)
            if outer.count>2 { pieces.append(outer) }
            rest = townCut(rest,axis,value,-side)
            if rest.count<3 { break }
        }
        return pieces
    }

    static func makeScene(world: World) -> SCNScene {
        bitmapCache.removeAll(keepingCapacity: true)
        defer { bitmapCache.removeAll() }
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
            let town = exterior.kind == "tft"
            // Public TFT floors replace the closed podium. Preserve the
            // surveyed upper office elevations and roof plant.
            let vertices = exterior.vertices.map { v in
                guard town else { return v }
                // Survey noise overhangs the north roof edge between the stair towers.
                let rake = v.y>39 && v.x > -258 && !townStair(V3(v.x,40,v.z)) ? max(v.z,-333.6+(v.y-19.5)*0.515) : v.z
                return V3(v.x,max(14,v.y),rake)
            }
            for (material,indices) in zip([exterior.facade,Mat.roof,Mat.steel],exterior.faces) {
                for i in stride(from:0,to:indices.count,by:3) {
                    let a=vertices[indices[i]], b=vertices[indices[i+1]], c=vertices[indices[i+2]]
                    guard town else { builder(material).tri(a,b,c); continue }
                    // Drop faces that lie wholly in the overhanging survey noise.
                    let stray = (0..<3).allSatisfy { vertices[indices[i+$0]].z-exterior.vertices[indices[i+$0]].z>0.3 }
                    if stray { continue }
                    if max(a.y,b.y,c.y)<=17.2 { continue }
                    let cross = simd_cross(b-a,c-a), area = simd_length(cross), mid = (a+b+c)/3
                    if area<0.0001 { continue }
                    let lantern = mid.x > -221.5 && mid.x < -167.5 && mid.z > -288.4 && mid.z < -265
                    if mid.y>39.8 && lantern { continue }
                    let level = abs(cross.y)/area>0.9
                    let mat:Mat = level ? .roof : townStair(mid) ? .tftPanel : exterior.facade
                    if mat == exterior.facade && max(a.y,b.y,c.y)>36.1 {
                        // Real 9F glazing fills the top band, below a plain parapet.
                        let sideways = abs(cross.x)/area>0.7, reach = abs(mid.z-TFTPlan.axis.y)
                        let open = mid.x > -258 && (sideways ? (mid.x < -250 || mid.x > -140) && reach>9.8 : true)
                        for (lo,hi,skin) in [(Float(0),Float(36.1),Optional(mat)),(36.1,38,open ? nil : mat),(38,39,mat),(39,99,.tftPanel)] {
                            guard let skin else { continue }
                            let piece = townCut(townCut([a,b,c],1,lo,1),1,hi,-1)
                            if piece.count>2 { for k in 1..<piece.count-1 { builder(skin).tri(piece[0],piece[k],piece[k+1]) } }
                        }
                        continue
                    }
                    for piece in level && mid.y>38 ? townRoof([a,b,c]) : [[a,b,c]] {
                        for k in 1..<max(2,piece.count-1) { builder(mat).tri(piece[0],piece[k],piece[k+1]) }
                    }
                }
            }
        }
        addTreadBelts(world,to:root,glass:builder(.glass),trim:builder(.steel))
        let glazedRuns = addGlazedBalustrades(world,to:root)
        let trainWindows = world.prisms.filter {
            $0.mat == .rinkaiWindow || $0.mat == .rinkaiDoorWindow || $0.mat == .rinkaiEndWindow || $0.mat == .rinkaiCabWindow
        }.sorted { $0.pts[0].x < $1.pts[0].x }
        for (prismIndex,p) in world.prisms.enumerated() {
            if glazedRuns.contains(prismIndex) { continue }
            if p.mat == .u11Enamel && p.pts.count == 10 {
                let center = (p.pts[0]+p.pts[5])/2
                builder(p.mat).prism(p.pts,y0:p.y0,y1:p.y1,radialCenter:center)
                continue
            }
            if p.mat == .rinkaiGlassBlocks {
                builder(p.mat).glassBlocks(p)
                continue
            }
            if p.mat == .rinkaiGate {
                MeshBuilder.fareGate(p,builder:builder)
                continue
            }
            if p.mat == .rinkaiGuides || p.mat == .rinkaiStuds || p.mat == .rinkaiSill || p.mat == .rinkaiCabinetBase || p.mat == .rinkaiPaidFloor {
                var material = p.mat
                if p.y1>0 && p.pts[0].y<RinkaiPlan.gateZ {
                    if p.mat == .rinkaiGuides { material = .rinkaiPaidGuides }
                    if p.mat == .rinkaiStuds { material = .rinkaiPaidStuds }
                }
                builder(material).platformMarking(p)
                continue
            }
            if p.onRinkaiGrade {
                if p.mat == .rinkaiFareNotice {
                    builder(p.mat).columnNotice(p)
                } else if p.mat == .rinkaiShell && p.y1-p.y0>2 {
                    builder(.rinkaiShell).trainBody(p,windows:trainWindows,builder:builder)
                } else if p.mat == .rinkaiJamb {
                    builder(.rinkaiJamb).trainJamb(p)
                } else if p.mat == .rinkaiQueue1 || p.mat == .rinkaiQueue2 {
                    builder(p.mat).boardingQueue(p)
                } else if p.mat == .rinkaiWomen || p.mat == .rinkaiStopPlate {
                    builder(p.mat).platformMarking(p)
                } else if p.mat == .rinkaiWindow || p.mat == .rinkaiDoorWindow || p.mat == .rinkaiEndWindow || p.mat == .rinkaiCabWindow || p.mat == .rinkaiDoorPair {
                    builder(p.mat).trainPane(p)
                } else {
                    let axis = p.pts.count==24 && p.mat == .canopy ? (p.pts[0]+p.pts[12])/2 : nil
                    builder(p.mat).prism(p.pts,y0:p.y0,y1:p.y1,rise:World.rinkaiRise,radialCenter:axis)
                    if let center = axis {
                        builder(.columnShade).contactShade(at:center,radius:P2(repeating:0.93),y:p.y0+World.rinkaiRise(center.x)+0.01)
                    }
                }
                continue
            }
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
        for (i,p) in world.evergreens.enumerated() { MeshBuilder.evergreen(at:p.base,spread:p.spread,height:p.height,index:i,builder:builder) }
        for p in world.receptionChairs { MeshBuilder.receptionChair(p, builder: builder) }
        for (a,b,c,d,mat) in world.towerFaces { builder(mat).quad(a,b,c,d) }
        for sign in world.signs where sign.text == entranceName {
            entranceLetters(sign,builder(.rinkaiLetter))
        }
        for wheel in world.u11Wheels {
            let offset = V3(0,0,0.13)
            builder(.dark).tube(wheel-offset,wheel+offset,diameter:0.62)
            for side:Float in [-1,1] {
                let center = wheel+offset*side
                for j in 0..<12 {
                    let angle = Float(j)*Float.pi/6
                    let next = angle+side*Float.pi/6
                    let a = V3(cos(angle),sin(angle),0), b = V3(cos(next),sin(next),0)
                    builder(.dark).quad(center+a*0.18,center+a*0.31,center+b*0.31,center+b*0.18)
                    builder(.steel).tri(center,center+a*0.18,center+b*0.18)
                }
            }
        }
        for (a,b,c,d,mat) in world.u11CabFaces { builder(mat).quad(a,b,c,d) }
        for (a,b,c,d,mat) in world.bridgeFaces {
            if mat == .u11Bench { builder(mat).punchedSeat(a,b,c,d) }
            else { builder(mat).quad(a,b,c,d) }
        }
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
        for (a,b,c,d) in world.stationVault { builder(.u11ExitGlass).quad(a,b,c,d) }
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
            if b.mat == .rinkaiStrap || b.mat == .rinkaiPriorityGrip {
                builder(b.mat).trainHandle(b.p0,b.p1)
                continue
            }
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

        let flat: Set<Mat> = [.u11Pavers,.rinkaiShopGlass,.arcadeGlass,.eventStone,.receptionGlass,.eastOuterGlass,.eastClerestory,.eastRoofHalo,.atriumHalo,.westClerestory,.galleryWindow,.southConcrete,.southPit,.southLamp,.southHalo,.westSkylight,.westTerraceSlope,.westTerracePane,.westEave,.westSash,.crossingBrick,.forecourtStone,.walkBrick,.warningStuds,.gardenLawn,.stationPavers,.stationApron,.parkPavers,.parkSand,.linkFloor, .linkBand, .terminalRoad, .lotAsphalt, .lotStripe, .annexFloor, .annexChannel, .annexOutlet, .eastLampHalo, .eastDaylight, .eastLamp, .westLamp, .eastGlow, .eastConcrete, .eastPit, .bridgeTile, .towerIncline, .escalatorPane, .towerBay, .pierPane, .plazaTile, .plazaInlay, .columnShade, .water, .ground, .asphalt, .paving, .portalTile, .portalThreshold, .portalStripe, .portalInlay, .grass, .path, .hallFloor, .lobbyFloor, .atriumFloor, .atriumGlass, .triPaving, .chevron, .hallStone, .northStone, .northGlass, .concourseStone, .terrazzo, .pastelCarpet, .roomCarpet, .meetingCarpet, .glass, .entryGlass, .clearPane,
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
        let savedDevice = textureDevice
        textureDevice = nil
        let rawGalleria = deckShade(frameMeshes,bounds:galleriaBounds,height:CGFloat(World.deck)+0.068,
                                    scale:16,cloth:builders[.galleriaShade])
        textureDevice = savedDevice
        shades.covered = diffuseGalleria(rawGalleria)
        shades.exposed = deckShade(frameMeshes,bounds:galleriaBounds,height:CGFloat(World.deck)+0.068,scale:16)
        let rooftopShade = deckShade(casters,bounds:rooftopBounds,height:CGFloat(World.upper),scale:13)
        let lotBounds = CGRect(x:520,y:-325,width:455,height:535)
        let lotShade = deckShade(casters,bounds:lotBounds,height:0,scale:4)
        let street = deckShade(casters + [builder(.plazaField)],bounds:streetBounds,height:0,scale:12)
        let promenadeBounds = CGRect(x: 29, y: -536, width: 102, height: 108)
        let promenadeShadow = deckShade(casters,bounds:promenadeBounds,height:0.095,scale:9)
        let skyline = (world.prisms + world.cityExteriors.flatMap { $0.reflectionVolumes }).compactMap(SkylineBlock.init)
        let townFloors:[(name:String,mats:[Mat],bounds:CGRect,deck:Float)] = [
            ("court",[.tftGranite,.tftStone],CGRect(x:-249.6,y:-333.2,width:110,height:106.6),World.deck+0.03),
            ("showroom",[.tftGreyCarpet],CGRect(x:-255.4,y:-337.2,width:121,height:116.2),TFTPlan.third+0.02),
            ("conference",[.tftOfficeCarpet,.tftBlueCarpet,.tftWovenCarpet],CGRect(x:-254.8,y:-325.8,width:120.4,height:95.8),TFTPlan.ninth+0.02),
            ("halls",[.tftHallCarpet,.tftFoyerCarpet,.tftMapleFloor],CGRect(x:-331,y:-334.4,width:47,height:112.8),World.deck+0.03)
        ]
        var townShades:[String:NSImage] = [:]
        for mat in Mat.allCases {
            guard let b = builders.removeValue(forKey: mat), !b.isEmpty else { continue }
            autoreleasepool {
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
            } else if mat == .u11Pavers {
                let bounds = CGRect(x:-230,y:-202,width:100,height:54)
                applyDeckShade(deckShade(casters,bounds:bounds,height:0.08,scale:19,projection:P2(0.19,-0.36)),bounds:bounds,to:surface)
            } else if mat == .stationPavers || mat == .stationApron {
                applyDeckShade(promenadeShadow,bounds:promenadeBounds,to:surface)
            } else if mat == .crossingBrick || mat == .forecourtStone || mat == .walkBrick || mat == .warningStuds || mat == .parkPavers || mat == .gardenLawn || mat == .terminalRoad || mat == .asphalt || mat == .path || mat == .ground || mat == .paving {
                applyDeckShade(street,bounds:streetBounds,to:surface)
            }
            if mat == .rinkaiTile || mat == .rinkaiAccent {
                surface.shaderModifiers = [.fragment: """
                #pragma body
                float3 site = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                float3 ray = normalize(site-scn_frame.inverseViewTransform[3].xyz);
                float hit = site.z+545.25+3.48*ray.z/max(0.06,-ray.y+0.005*ray.x);
                float band = abs(abs(hit)-3.84);
                float glow = 0.24*exp(-band*band*4.0)+0.055*exp(-abs(hit));
                _output.color.rgb += float3(1.0,0.98,0.91)*glow*smoothstep(0.42,1.0,abs(ray.x));
                """]
            }
            if mat == .rinkaiShell || mat == .rinkaiBand || mat == .rinkaiBarrier {
                let finish:String
                switch mat {
                case .rinkaiShell:
                    finish = """
                    float wash = smoothstep(1.16,2.04,h);
                    float lip = smoothstep(1.94,2.02,h)*(1.0-smoothstep(2.16,2.21,h));
                    float3 steel = mix(float3(0.49,0.45,0.41),float3(1.00,0.96,0.90),wash);
                    _output.color.rgb = mix(_output.color.rgb,steel,0.82)+float3(0.20,0.21,0.22)*lip;
                    """
                case .rinkaiBand:
                    finish = """
                    float3 paint = mix(float3(0.145,0.28,0.57),float3(0.14,0.46,1.29),step(1.0,h));
                    _output.color.rgb = mix(_output.color.rgb,paint,0.94);
                    """
                default:
                    finish = """
                    float3 enamel = mix(float3(0.92,0.84,0.73),float3(1.14,1.10,1.01),smoothstep(0.08,1.32,h));
                    _output.color.rgb = mix(_output.color.rgb,enamel,0.86);
                    """
                }
                surface.shaderModifiers = [.fragment: """
                #pragma body
                float3 site = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
                float h = site.y+8.0-(site.x-86.8)*0.005;
                \(finish)
                """]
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
            if let plan = townFloors.first(where: { $0.mats.contains(mat) }) {
                let shade = townShades[plan.name] ?? townShade(world,bounds:plan.bounds,deck:plan.deck)
                townShades[plan.name] = shade
                applyDeckShade(shade,bounds:plan.bounds,to:surface)
            }
            lightTown(surface,mat)
            geometry.materials = [surface]
            let node = mat == .galleriaShade ? shades : SCNNode()
            node.geometry = geometry
            node.castsShadow = !flat.contains(mat) && mat != .sixthPane
            if mat == .sixthPane { node.renderingOrder = 11 }
            if mat == .eastRoofHalo || mat == .southHalo || mat == .atriumHalo { node.renderingOrder = 5 }
            if mat == .rinkaiWindow || mat == .rinkaiDoorWindow || mat == .rinkaiEndWindow || mat == .rinkaiCabWindow { node.renderingOrder = 9 }
            if mat == .rinkaiFanlight || mat == .rinkaiGlazing || mat == .rinkaiShopGlass || mat == .arcadeGlass || mat == .sampleGlass || mat == .receptionGlass || mat == .galleryLobbyGlass || mat == .approachGlass || mat == .westSkylight || mat == .westTerracePane || mat == .westTerraceSlope || mat == .westEave || mat == .westSash || mat == .northGlass || mat == .towerIncline || mat == .escalatorPane || mat == .towerBay || mat == .glass || mat == .entryGlass || mat == .clearPane || mat == .pierPane { node.renderingOrder = 10 }
            root.addChildNode(node)
            }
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
            autoreleasepool {
                let east = s.text.hasPrefix("Hall event ") && s.pos.x>240
                (east ? posters : root).addChildNode(signNode(s))
            }
        }
        addElevatorNodes(world, to: root)
        terminalMarkings(root)
        southYardMarkings(root)
        root.addChildNode(sawSculpture())
        root.addChildNode(treeNodes(world.trees,offset:world.treeSeedOffset))
        root.addChildNode(treeNodes(world.gardenTrees,scale:0.62))
        root.addChildNode(treeNodes(world.parkTrees.map { P2($0.base.x,$0.base.z) },place:world.parkTrees))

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
        root.addChildNode(rinkaiFlaps())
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

    static func flapMaterials() -> (faces:[SCNMaterial], edge:SCNMaterial) {
        let edge = SCNMaterial(), blue = rgb(0.28,0.43,0.84)
        edge.lightingModel = .constant
        edge.diffuse.contents = blue
        let faces = [312,248].map { x in
            let face = SCNMaterial()
            face.lightingModel = .constant
            face.diffuse.contents = bitmap(width:560,height:440) { rect in
                blue.setFill()
                rect.fill()
                rgb(0.89,0.08,0.11).setFill()
                NSBezierPath(ovalIn:CGRect(x:x-96,y:123,width:192,height:184)).fill()
                NSColor.white.setFill()
                CGRect(x:x-87,y:196,width:174,height:38).fill()
            }
            return face
        }
        return (faces,edge)
    }

    private static func rinkaiFlaps() -> SCNNode {
        let bank = SCNNode(), size = RinkaiPlan.flapSize
        bank.name = "R03 flaps"
        let (faces,edge) = flapMaterials()
        let panels = faces.map { face in
            let panel = SCNBox(width:CGFloat(size.x),height:CGFloat(size.y),length:CGFloat(size.z),chamferRadius:0.009)
            panel.materials = [face,edge,edge,edge,edge,edge,edge]
            return panel
        }
        for (lane,side) in RinkaiPlan.flaps {
            let pair = SCNNode()
            pair.simdPosition = RinkaiPlan.flapCenter(lane,side)
            pair.simdEulerAngles.y = side>0 ? 0 : .pi
            for direction:Float in [-1,1] {
                let pivot = SCNNode(), leaf = SCNNode(geometry:panels[direction<0 ? 0 : 1])
                pivot.simdPosition.x = direction*RinkaiPlan.hinge
                leaf.simdPosition.x = -direction*size.x/2
                pivot.addChildNode(leaf)
                pair.addChildNode(pivot)
            }
            bank.addChildNode(pair)
        }
        return bank
    }

    static func syncEntranceDoors(root:SCNNode,eye:V3) {
        if let flaps = root.childNode(withName:"R03 flaps",recursively:false) {
            for pair in flaps.childNodes {
                let angle = RinkaiPlan.flapOpening(eye,pair.simdPosition)*Float.pi/2
                for pivot in pair.childNodes {
                    pivot.simdEulerAngles.y = pivot.simdPosition.x<0 ? angle : -angle
                }
            }
        }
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
        camera.exposureOffset = exposureOffset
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

    private static let platformSun = """
        float3 deckHit = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
        float2 deckLocal = deckHit.xz+float2(209.4,175.15);
        float2 raySlope = float2(-0.363,0.125);
        float2 ridgeHit = deckLocal+raySlope*(17.12-deckHit.y);
        float bayCenter = clamp(floor((ridgeHit.x-13.2)/4.4+0.5),0.0,10.0)*4.4+13.2;
        float2 pane = float2(ridgeHit.x-bayCenter,abs(ridgeHit.y)-3.25);
        float aperture = 1.0-smoothstep(0.864,0.956,max(abs(pane.x)*1.092,abs(pane.y)));
        float2 peak = float2(0.174,-sign(ridgeHit.y)*0.06);
        float2 spoke = pane-peak;
        float2 diagonalEnd = sign(spoke)*float2(0.92,1.0)-peak;
        float diagonal = abs(spoke.x*diagonalEnd.y-spoke.y*diagonalEnd.x)*0.707;
        float glassFrame = smoothstep(0.052,0.126,diagonal)*smoothstep(0.036,0.092,abs(spoke.y));
        float2 fork = deckLocal+raySlope*(15.96-deckHit.y);
        float braceX = abs(fract(fork.x/4.4+0.5)-0.5)*4.4;
        float postX = 0.92-braceX;
        float braceZ = abs(fork.y)-3.08;
        float brace = min(abs(braceZ+braceX*0.902),abs(braceZ-braceX*1.272));
        float shade = mix(1.0,smoothstep(0.048,0.129,brace),smoothstep(0.20,0.40,postX));
        float head = abs(pane.x+0.04*pane.y);
        float header = smoothstep(0.083,0.168,head);
        float shaft = aperture*glassFrame*header;
            float outside = smoothstep(2.79,3.82,-deckLocal.y);
            shaft *= 1.0-0.58*outside;
        float floorLight = smoothstep(13.0,13.04,deckHit.y)*(1.0-smoothstep(13.1,13.15,deckHit.y));
        float sillLight = smoothstep(4.27,4.35,-deckLocal.y)*(1.0-smoothstep(4.53,4.65,-deckLocal.y));
        float spill = floorLight+0.47*sillLight*smoothstep(13.08,13.18,deckHit.y)*(1.0-smoothstep(13.46,13.64,deckHit.y));
        _surface.emission.rgb += float3(1.19,1.105,1.01)*shaft*shade*spill;
        """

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
        func townTile(_ x:CGFloat,_ y:CGFloat,_ w:Int,_ h:Int,_ draw:(CGRect) -> Void) {
            let k:CGFloat = min(w,h) < 512 ? 1 : 0.75
            tiled(bitmap(width:Int(CGFloat(w)*k),height:Int(CGFloat(h)*k)) { _ in
                NSGraphicsContext.current!.cgContext.scaleBy(x:k,y:k)
                draw(CGRect(x:0,y:0,width:w,height:h))
            },size:1)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(1/x,1/y,1)
        }
        func townSpecks(_ count:Int,_ side:Int,_ low:CGFloat,_ high:CGFloat) {
            var seed:UInt32 = 35
            func next(_ n:Int) -> Int { seed = seed &* 1664525 &+ 1013904223; return Int(seed>>10)%n }
            for _ in 0..<count {
                let v = low+(high-low)*CGFloat(next(100))/100
                rgb(v,v*0.98,v*0.95,0.5).setFill()
                CGRect(x:CGFloat(next(side)),y:CGFloat(next(side)),width:2,height:2).fill()
            }
        }
        // Broken pile streaks laid over carpet squares, turned a quarter on alternate tiles.
        func townPile(_ side:Int,_ tiles:Int,_ base:(CGFloat,CGFloat,CGFloat),_ range:CGFloat,_ long:Int,_ turned:Bool) {
            var seed:UInt32 = 77
            func next(_ n:Int) -> Int { seed = seed &* 1664525 &+ 1013904223; return Int(seed>>10)%n }
            rgb(base.0,base.1,base.2).setFill()
            CGRect(x:0,y:0,width:side,height:side).fill()
            let w = side/tiles, turn = 2*CGFloat.pi/CGFloat(side)
            for i in 0..<side*side/26 {
                let x = next(side), y = next(side), across = turned && (x/w*7+y/w*3+(x/w)*(y/w)*5)%3==1
                let u = CGFloat(x)*turn, v = CGFloat(y)*turn
                let drift = 0.6*sin(u*5+2.6*sin(v*3+1))*sin(v*7+2.2*sin(u*4+2))+0.5*sin(u*13+3*sin(v*5))*sin(v*11+2*sin(u*9))
                let tone = range*(0.75*(CGFloat(next(100))/50-1)+(turned ? 0.55*drift : 0))
                rgb(base.0+tone,base.1+tone,base.2+tone).setFill()
                let l = long/2+next(long)
                let r = across ? CGRect(x:x,y:y,width:l,height:1+i%2) : CGRect(x:x,y:y,width:1+i%2,height:l)
                r.fill()
                if r.maxX>CGFloat(side) { r.offsetBy(dx:-CGFloat(side),dy:0).fill() }
                if r.maxY>CGFloat(side) { r.offsetBy(dx:0,dy:-CGFloat(side)).fill() }
            }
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
        case .stationPavers, .stationApron:
            let apron = mat == .stationApron
            let blue:Set<Int> = apron
                ? [6,11,16,19,22,25,27,29,31,33,34,36,37,39,40,41,42,44,45]
                : [6,13,17,20,22,24,26,27,29,30,31,33,34,35,36,37,38,40,41,42,43,44,45]
            tiled(bitmap(width:1472,height:1472) { rect in
                rgb(0.28,0.28,0.27).setFill()
                rect.fill()
                for col in 0..<46 {
                    let offset = apron ? (col<23 ? 64 : 18) : 0
                    for row in 0..<92 {
                        let band = (row+offset)%92
                        let tint = CGFloat((row*13+col*37+row*col*19)%43-21)/900
                        let v = 0.51+tint
                        let stone = blue.contains(min(band,91-band))
                            ? rgb(v+0.045,v+0.123,v+0.193)
                            : rgb(v,v-0.014,v-0.039)
                        stone.setFill()
                        CGRect(x:col*32,y:(91-row)*16,width:31,height:15).fill()
                    }
                }
            },size:9.2)
            m.roughness.contents = 0.85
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
                        let value:CGFloat = (j<4 ? 0.39 : 0.665)+CGFloat((i*17+j*7+i*j*11)%23)*0.003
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
        case .rinkaiGate:
            m.diffuse.contents = rgb(0.73,0.74,0.76)
            m.metalness.contents = 0.57
            m.roughness.contents = 0.39
        case .rinkaiIC:
            m.diffuse.contents = rgb(0.12,0.55,0.84)
        case .rinkaiTap:
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.17,0.44,1)
        case .gateLED:
            m.lightingModel = .constant
            m.diffuse.contents = rgb(0.32,1,0.12)
        case .rinkaiConcourse:
            tiled(bitmap(width:768,height:768) { rect in
                rgb(0.33,0.34,0.36).setFill()
                rect.fill()
                let tones = [rgb(0.69,0.69,0.7),rgb(0.55,0.59,0.64),rgb(0.66,0.67,0.7),rgb(0.49,0.53,0.59)]
                for row in 0..<8 {
                    for col in 0..<8 {
                        let tone = row==1 ? 3 : row==2 ? 0 : [0,1,2,2,1,0,2,0][(col*3+row*5+row*col)%8]
                        tones[tone].setFill()
                        CGRect(x:96*col+1,y:96*row+1,width:95,height:95).fill()
                    }
                }
            },size:4.8)
            m.roughness.contents = 0.25
        case .rinkaiPaidFloor:
            tiled(bitmap(width:1088,height:952) { rect in
                rgb(0.27,0.28,0.30).setFill()
                rect.fill()
                let stone = [rgb(0.45,0.47,0.49),rgb(0.57,0.59,0.6),rgb(0.49,0.52,0.53),rgb(0.38,0.41,0.44)]
                for col in 0..<8 {
                    for row in 0..<9 {
                        let height = row<4 ? 68 : 136
                        let top = row<4 ? row*68 : (row-2)*136
                        let tone = row==0 ? 3 : row<3 ? 1 : (row+col*3+row*col)%3
                        stone[tone].setFill()
                        CGRect(x:col*136+1,y:953-top-height,width:134,height:height-2).fill()
                    }
                }
            },size:1)
            m.roughness.contents = 0.24
        case .rinkaiThreshold:
            panel(rgb(0.58,0.56,0.54),rgb(0.37,0.37,0.36),size:0.3,lineWidth:3,noise:0.043,roughness:0.56)
        case .rinkaiTile:
            panel(rgb(0.91,0.90,0.885),rgb(0.63,0.62,0.61),size:0.4,lineWidth:2,noise:0.034,roughness:0.34)
            m.diffuse.contentsTransform.m41 = 0.5
            m.diffuse.contentsTransform.m42 = 0.5
        case .rinkaiLetter:
            m.diffuse.contents = rgb(0.04,0.095,0.18)
            m.isDoubleSided = true
        case .rinkaiMullion:
            m.diffuse.contents = rgb(0.125,0.16,0.195)
            m.roughness.contents = 0.44
            m.isDoubleSided = true
        case .rinkaiArchRed:
            m.diffuse.contents = rgb(0.34,0.02,0.13)
            m.isDoubleSided = true
        case .rinkaiSoffitTrim:
            m.diffuse.contents = rgb(0.38,0.32,0.23)
        case .rinkaiFanlight:
            tiled(bitmap(width:32,height:256) { rect in
                let sky = rgb(0.032,0.14,0.30,0.84)
                let shade = rgb(0.025,0.073,0.085,0.93)
                NSGradient(starting:sky,ending:shade)?.draw(in:rect,angle:90)
            },size:16)
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.lightingModel = .constant
        case .rinkaiFascia:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.48,0.54,0.57).setFill()
                rect.fill()
                for x in 0..<512 {
                    let wear = pow(abs(sin(CGFloat(x)*0.093)*cos(CGFloat(x)*0.151)),8)
                    rgb(0.24,0.22,0.19,0.13*wear).setFill()
                    CGRect(x:x,y:0,width:1,height:512).fill()
                }
            },size:3.2)
            m.isDoubleSided = true
            m.roughness.contents = 0.5
        case .rinkaiSoffit, .rinkaiReveal:
            m.diffuse.contents = mat == .rinkaiSoffit ? rgb(0.34,0.27,0.14) : rgb(0.15,0.155,0.13)
            m.isDoubleSided = true
            m.roughness.contents = 0.52
        case .rinkaiGlassBlocks:
            m.diffuse.contents = bitmap(width:736,height:640) { rect in
                rgb(0.62,0.625,0.62).setFill()
                rect.fill()
                for row in 0..<20 {
                    for col in 0..<23 {
                        let x = CGFloat(col*32), y = CGFloat(row*32)
                        let pane = CGRect(x:x+1,y:y+1,width:30,height:30)
                        let edge = NSBezierPath(roundedRect:pane,xRadius:4,yRadius:4)
                        let noise = CGFloat((col*37+row*79+col*row*17)%101)/100
                        let cool = CGFloat(col)/22
                        let light = 0.51+0.1*cool+0.09*noise+0.10*CGFloat(row)/19
                        let sky = rgb(light,light+0.01,light-0.05+0.11*cool)
                        NSGradient(colors:[rgb(0.48,0.47,0.42),rgb(0.86,0.87,0.87),sky,rgb(0.50,0.51,0.52)])?.draw(in:edge,angle:67)
                        let core = NSBezierPath(roundedRect:pane.insetBy(dx:3,dy:3),xRadius:4,yRadius:4)
                        NSGradient(colors:[rgb(0.89,0.9,0.93),sky,rgb(light-0.12,light-0.11,light-0.14+0.08*cool)])?.draw(in:core,angle:64+noise*44)
                        rgb(1,1,0.99,0.52).setStroke()
                        core.lineWidth = 0.65
                        core.stroke()
                        let flare = exp(-pow((CGFloat(row)-14.2+noise)*0.53,2))
                        rgb(1,0.99,0.89,0.16+0.7*flare).setFill()
                        NSBezierPath(roundedRect:CGRect(x:x+6+noise*4,y:y+6,width:3+noise*4,height:3+12*flare),xRadius:2,yRadius:2).fill()
                        rgb(1,1,1,0.66).setFill()
                        NSBezierPath(ovalIn:CGRect(x:x+20,y:y+25,width:3+noise*6,height:1.6)).fill()
                    }
                }
            }
            m.lightingModel = .constant
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
        case .rinkaiGlazing:
            m.diffuse.contents = rgb(0.045,0.105,0.18)
            m.transparency = 0.64
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.19
        case .rinkaiShopGlass:
            tiled(bitmap(width:16,height:16) { rect in
                rgb(0.58,0.68,0.69,0.09).setFill()
                rect.fill(using:.copy)
            },size:1)
            m.blendMode = .alpha
            m.roughness.contents = 0.19
            m.writesToDepthBuffer = false
        case .rinkaiUpholstery, .rinkaiPrioritySeat:
            let priority = mat == .rinkaiPrioritySeat
            panel(priority ? rgb(0.52,0.12,0.23) : rgb(0.08,0.31,0.58),
                  priority ? rgb(0.4,0.07,0.17) : rgb(0.06,0.25,0.44),size:0.45,lineWidth:2,noise:0.09)
        case .rinkaiStrap, .rinkaiPriorityGrip:
            m.diffuse.contents = mat == .rinkaiStrap ? rgb(0.96,0.94,0.87) : rgb(1,0.65,0.08)
            m.isDoubleSided = true
        case .rinkaiFarGlass:
            m.diffuse.contents = rgb(0.46,0.62,0.65,0.135)
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.24
        case .rinkaiCabWindow:
            m.diffuse.contents = bitmap(width:137,height:280) { rect in
                rgb(0.67,0.69,0.71).setFill()
                rect.fill()
                let window = NSBezierPath(roundedRect:rect.insetBy(dx:5,dy:5),xRadius:3,yRadius:3)
                window.addClip()
                NSGraphicsContext.current?.cgContext.clear(rect)
                NSGradient(starting:rgb(0.12,0.23,0.25,0.53),ending:rgb(0.41,0.55,0.61,0.39))?.draw(in:rect,angle:-90)
            }
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.21
        case .rinkaiJamb:
            m.diffuse.contents = bitmap(width:564,height:772) { rect in
                NSGradient(colors:[rgb(0.58,0.60,0.62),rgb(0.84,0.85,0.86),rgb(0.69,0.71,0.72)])?.draw(in:rect,angle:38)
                func rivet(_ x:CGFloat,_ y:CGFloat) {
                    rgb(0.92,0.93,0.94).setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-2,y:y-2.6,width:4,height:4)).fill()
                    rgb(0.32,0.33,0.35).setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-1.6,y:y-1.5,width:3.2,height:3.2)).fill()
                }
                for i in 0..<13 { rivet(CGFloat(42+40*i),765) }
                for x:CGFloat in [7,557] {
                    for i in 0..<18 { rivet(x,CGFloat(42+40*i)) }
                }
            }
            m.metalness.contents = 0.58
            m.roughness.contents = 0.35
        case .rinkaiShell:
            m.diffuse.contents = rgb(0.74,0.75,0.77)
            m.roughness.contents = 0.45
            m.metalness.contents = 0.62
        case .rinkaiBand:
            m.diffuse.contents = rgb(0.04,0.46,0.77)
        case .rinkaiDoorPair:
            m.diffuse.contents = bitmap(width:532,height:752) { rect in
                rgb(0.18,0.19,0.21).setFill()
                rect.fill()
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect:rect.insetBy(dx:7,dy:7),xRadius:57,yRadius:57).addClip()
                NSGradient(starting:rgb(0.68,0.7,0.73),ending:rgb(0.82,0.83,0.85))?.draw(in:rect,angle:80)
                NSGradient(starting:rgb(0.13,0.13,0.14,0.55),ending:rgb(0.13,0.13,0.14,0))?.draw(in:CGRect(x:0,y:724,width:532,height:28),angle:-90)
                for x:CGFloat in [134,398] {
                    let rim = CGRect(x:x-77,y:338,width:154,height:386)
                    rgb(0.51,0.53,0.55).setFill()
                    NSBezierPath(roundedRect:rim.insetBy(dx:-11,dy:-11),xRadius:55,yRadius:55).fill()
                    NSGradient(starting:rgb(0.74,0.76,0.8),ending:rgb(0.97,0.97,0.98))?.draw(in:NSBezierPath(roundedRect:rim.insetBy(dx:-8,dy:-8),xRadius:52,yRadius:52),angle:-90)
                    NSGraphicsContext.saveGraphicsState()
                    NSBezierPath(roundedRect:rim.insetBy(dx:1,dy:1),xRadius:44,yRadius:44).addClip()
                    NSGraphicsContext.current?.cgContext.clear(rim)
                    NSGraphicsContext.restoreGraphicsState()
                }
                rgb(0.9,0.91,0.94).setFill()
                CGRect(x:258,y:0,width:16,height:752).fill()
                rgb(0.11,0.12,0.13).setFill()
                CGRect(x:261,y:0,width:10,height:752).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
            m.metalness.contents = 0.52
            m.roughness.contents = 0.4
        case .rinkaiWindow, .rinkaiDoorWindow, .rinkaiEndWindow:
            let wide = mat == .rinkaiWindow
            let door = mat == .rinkaiDoorWindow
            m.diffuse.contents = bitmap(width:wide ? 612 : door ? 308 : 216,height:door ? 772 : 300) { rect in
                rgb(0.16,0.17,0.18).setFill()
                rect.fill()
                let edge:CGFloat = door ? 5 : 7
                let radius:CGFloat = door ? 88 : 42
                let glass = NSBezierPath(roundedRect:rect.insetBy(dx:edge,dy:edge),xRadius:radius-edge,yRadius:radius-edge)
                glass.addClip()
                NSGraphicsContext.current?.cgContext.clear(rect)
                NSGradient(starting:rgb(0.18,0.35,0.38,0.185),ending:rgb(0.56,0.72,0.74,0.255))?.draw(in:rect,angle:-90)
                if door { rinkaiDoorDecal() }
                if mat == .rinkaiEndWindow {
                    NSColor.white.setFill()
                    CGRect(x:30,y:129,width:156,height:128).fill()
                    rgb(0.17,0.51,0.19).setFill()
                    CGRect(x:30,y:221,width:156,height:36).fill()
                    CGRect(x:30,y:149,width:156,height:17).fill()
                    signInk("優先席",68,226,80,25,.white,.bold)
                    signInk("Priority Seats",70,151,76,11,.white,.medium)
                    let navy = rgb(0.1,0.28,0.55)
                    for (i,x) in [CGFloat(39),76,113,150].enumerated() {
                        navy.setFill()
                        NSBezierPath(ovalIn:CGRect(x:x+6,y:203,width:11,height:11)).fill()
                        let seat = NSBezierPath()
                        seat.move(to:CGPoint(x:x+9,y:201))
                        seat.line(to:CGPoint(x:x+12,y:185))
                        seat.line(to:CGPoint(x:x+23,y:185))
                        seat.line(to:CGPoint(x:x+26,y:172))
                        seat.lineWidth = 6
                        navy.setStroke()
                        seat.stroke()
                        if i==0 {
                            let cane = NSBezierPath()
                            cane.move(to:CGPoint(x:x+19,y:194))
                            cane.line(to:CGPoint(x:x+28,y:194))
                            cane.line(to:CGPoint(x:x+28,y:170))
                            cane.lineWidth = 2
                            cane.stroke()
                        } else if i==1 {
                            NSBezierPath(ovalIn:CGRect(x:x+17,y:193,width:9,height:9)).fill()
                            NSBezierPath(ovalIn:CGRect(x:x+13,y:185,width:10,height:10)).fill()
                        } else if i==2 {
                            NSBezierPath(ovalIn:CGRect(x:x+8,y:185,width:13,height:14)).fill()
                        } else {
                            NSBezierPath(roundedRect:CGRect(x:x+16,y:171,width:8,height:11),xRadius:2,yRadius:2).fill()
                        }
                    }
                }
            }
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
            m.roughness.contents = 0.21
        case .rinkaiFareNotice:
            m.diffuse.contents = bitmap(width:540,height:768) { rect in
                let ink = rgb(0.09,0.12,0.19), blue = rgb(0.12,0.34,0.69)
                let red = rgb(0.82,0.06,0.14)
                rgb(0.78,0.78,0.75).setFill()
                rect.fill()
                NSColor.white.setFill()
                CGRect(x:9,y:13,width:522,height:742).fill()
                ink.setFill()
                CGRect(x:16,y:704,width:508,height:44).fill()
                signInk("インフォメーション",27,713,264,25,.white,.bold)
                rgb(1,0.9,0.12).setFill()
                CGRect(x:30,y:507,width:480,height:185).fill()
                signInk("折返し乗車には",141,608,258,35,ink,.bold)
                signInk("乗車区間の運賃が必要です",48,539,444,37,ink,.bold)
                for x:CGFloat in [83,457] {
                    let triangle = NSBezierPath()
                    triangle.move(to:CGPoint(x:x,y:666))
                    triangle.line(to:CGPoint(x:x-37,y:598))
                    triangle.line(to:CGPoint(x:x+37,y:598))
                    triangle.close()
                    NSColor.white.setFill()
                    triangle.fill()
                    ink.setStroke()
                    triangle.lineWidth = 4
                    triangle.stroke()
                    signInk("!",x-4,608,8,33,ink,.heavy)
                }
                let arrow = NSBezierPath()
                arrow.move(to:CGPoint(x:311,y:263))
                arrow.line(to:CGPoint(x:185,y:263))
                arrow.curve(to:CGPoint(x:185,y:439),controlPoint1:CGPoint(x:67,y:263),controlPoint2:CGPoint(x:67,y:439))
                arrow.line(to:CGPoint(x:265,y:439))
                red.setStroke()
                arrow.lineWidth = 42
                arrow.stroke()
                arrow.removeAllPoints()
                arrow.move(to:CGPoint(x:248,y:491))
                arrow.line(to:CGPoint(x:323,y:439))
                arrow.line(to:CGPoint(x:248,y:387))
                arrow.close()
                red.setFill()
                arrow.fill()
                rgb(0.73,0.86,1).setFill()
                NSBezierPath(ovalIn:CGRect(x:26,y:428,width:197,height:62)).fill()
                signInk("折返し乗車",51,447,148,24,blue,.bold)
                blue.setFill()
                CGRect(x:31,y:326,width:464,height:48).fill()
                for x in [501,511,521] { CGRect(x:x,y:326,width:5,height:48).fill() }
                for (i,name) in ["新木場","東雲","国際展示場","東京テレポート"].enumerated() {
                    let x = CGFloat(62+i*124)
                    NSColor.white.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-13,y:337,width:26,height:26)).fill()
                    for (j,c) in name.enumerated() {
                        let y = CGFloat(282-j*38)
                        if c=="ー" {
                            ink.setFill()
                            CGRect(x:x-2,y:y,width:4,height:31).fill()
                        } else {
                            if (i==1 || i==2) && j==1 {
                                for dx:CGFloat in [-2,0,2] {
                                    for dy:CGFloat in [-2,0,2] {
                                        signInk(String(c),x-15+dx,y+dy,30,31,.white,.semibold)
                                    }
                                }
                            }
                            signInk(String(c),x-15,y,30,31,ink,.semibold)
                        }
                    }
                }
                signInk("りんかい線",34,34,106,21,blue,.bold)
            }
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
        case .rinkaiSlats:
            tiled(bitmap(width:512,height:512) { rect in
                for x in stride(from:0,to:512,by:64) {
                    let value:CGFloat = x%192 == 0 ? 0.82 : 0.80
                    rgb(value,value,value-0.01).setFill()
                    CGRect(x:x,y:0,width:64,height:512).fill()
                    rgb(0.34,0.34,0.36).setFill()
                    CGRect(x:x,y:0,width:2,height:512).fill()
                    rgb(0.95,0.95,0.95).setFill()
                    CGRect(x:x+2,y:0,width:2,height:512).fill()
                }
            },size:1.6)
            m.emission.contents = rgb(0.54,0.54,0.53)
        case .rinkaiVent:
            tiled(bitmap(width:128,height:32) { rect in
                rgb(0.12,0.13,0.15).setFill()
                rect.fill()
                for x in stride(from:0,to:128,by:16) {
                    rgb(0.47,0.48,0.49).setFill()
                    CGRect(x:x,y:0,width:6,height:32).fill()
                    rgb(0.69,0.69,0.68).setFill()
                    CGRect(x:x,y:0,width:2,height:32).fill()
                }
            },size:0.16)
        case .rinkaiCove:
            let period:CGFloat = 545.25/250
            tiled(bitmap(width:128,height:512) { _ in
                for i in 0..<512 {
                    let distance = (CGFloat(i)+0.5)/512
                    let shade = 0.24*pow(min(distance,1-distance)*period/1.08,6)
                    rgb(0.89-shade,0.84-shade,0.72-shade).setFill()
                    CGRect(x:0,y:i,width:128,height:1).fill()
                }
            },size:period)
            m.lightingModel = .constant
        case .rinkaiQueue1, .rinkaiQueue2:
            let color = mat == .rinkaiQueue1 ? rgb(0.17,0.69,0.63) : rgb(0.18,0.22,0.49)
            m.diffuse.contents = bitmap(width:1440,height:1280) { rect in
                NSColor.clear.setFill()
                rect.fill(using:.copy)
                func arrow(_ x:CGFloat,_ y:CGFloat,_ scale:CGFloat,_ ink:NSColor) {
                    let path = NSBezierPath()
                    path.move(to:CGPoint(x:x,y:y-45*scale))
                    path.line(to:CGPoint(x:x,y:y+43*scale))
                    path.move(to:CGPoint(x:x-34*scale,y:y+9*scale))
                    path.line(to:CGPoint(x:x,y:y+43*scale))
                    path.line(to:CGPoint(x:x+34*scale,y:y+9*scale))
                    path.lineWidth = abs(scale)*16
                    ink.setStroke()
                    path.stroke()
                }
                let ctx = NSGraphicsContext.current!.cgContext
                let accent = mat == .rinkaiQueue1 ? rgb(0.48,0.83,0.7) : rgb(0.21,0.67,0.81)
                let emblem = bitmap(width:38,height:20) { _ in
                    let context = NSGraphicsContext.current!.cgContext
                    context.scaleBy(x:0.083,y:0.086)
                    rinkaiOperatorMark(context,compact:true,ink:.white)
                }
                for start:CGFloat in [40,920] {
                    color.setFill()
                    for x in [start,start+230,start+460] {
                        CGRect(x:x,y:30,width:20,height:546).fill()
                    }
                    for x in [start+125,start+355] {
                        ctx.saveGState()
                        ctx.translateBy(x:x,y:518)
                        ctx.scaleBy(x:1,y:1.38)
                        color.setFill()
                        NSBezierPath(roundedRect:CGRect(x:-30,y:-30,width:60,height:60),xRadius:4,yRadius:4).fill()
                        ctx.rotate(by:start<720 ? -.pi/4 : .pi/4)
                        arrow(0,0,0.46,.white)
                        ctx.restoreGState()
                    }
                    for car in 1...10 {
                        ctx.saveGState()
                        ctx.translateBy(x:start,y:CGFloat(610+(10-car)*68))
                        color.setFill()
                        CGRect(x:0,y:-6,width:480,height:60).fill()
                        for (x,fill) in [(CGFloat(146),accent),(157,NSColor.white),(324,accent),(335,color)] {
                            let path = NSBezierPath()
                            path.move(to:CGPoint(x:x+9,y:-6))
                            path.curve(to:CGPoint(x:x+9,y:54),controlPoint1:CGPoint(x:x-4,y:5),controlPoint2:CGPoint(x:x-4,y:43))
                            path.line(to:CGPoint(x:480,y:54))
                            path.line(to:CGPoint(x:480,y:-6))
                            path.close()
                            fill.setFill()
                            path.fill()
                        }
                        signInk(String(car)+" 号 車",car==10 ? 167 : 179,12,car==10 ? 76 : 64,18,color)
                        signInk("Car No. "+String(car),259,12,car==10 ? 50 : 44,10,color)
                        signInk("りんかい線",61,10,30,7,.white,.bold)
                        emblem.draw(in:CGRect(x:57,y:19,width:38,height:20))
                        ctx.restoreGState()
                    }
                }
                rgb(1,0.84,0.23).setFill()
                ctx.translateBy(x:720,y:327)
                ctx.scaleBy(x:1,y:1.38)
                NSBezierPath(roundedRect:CGRect(x:-80,y:-80,width:160,height:160),xRadius:13,yRadius:13).fill()
                arrow(0,0,-1.23,rgb(0.18,0.18,0.19))
            }
            m.writesToDepthBuffer = false
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
        case .rinkaiWomen:
            m.diffuse.contents = bitmap(width:512,height:320) { rect in
                rgb(0.8,0.19,0.45).setFill()
                rect.fill()
                for (text,y,size) in [("女性専用車",185,75),("Women Only",108,46),("指定時間帯のみ",26,32)] {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.boldSystemFont(ofSize:CGFloat(size)),.foregroundColor:NSColor.white]
                    let x = (512-(text as NSString).size(withAttributes:attrs).width)/2
                    (text as NSString).draw(at:CGPoint(x:x,y:CGFloat(y)),withAttributes:attrs)
                }
            }
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
        case .rinkaiCabinetBase:
            tiled(bitmap(width:300,height:350) { rect in
                tileImage(base:rgb(0.59,0.53,0.44),line:.clear,lineWidth:0,noise:0.18).draw(in:rect)
                NSGradient(starting:rgb(0.05,0.04,0.03,0.85),ending:rgb(0.05,0.04,0.03,0))?.draw(in:CGRect(x:0,y:0,width:300,height:110),angle:90)
                rgb(0.18,0.15,0.11).setFill()
                CGRect(x:0,y:0,width:5,height:350).fill()
            },size:1)
        case .rinkaiSill:
            tiled(bitmap(width:300,height:410) { rect in
                NSGradient(colors:[rgb(0.19,0.17,0.15),rgb(0.24,0.21,0.18),rgb(0.45,0.40,0.33),rgb(0.80,0.75,0.64)])?.draw(in:rect,angle:90)
                for y in stride(from:4,to:410,by:10) {
                    rgb(0.1,0.09,0.08,0.55).setFill()
                    CGRect(x:0,y:y,width:300,height:3).fill()
                    rgb(0.96,0.93,0.85,0.42).setFill()
                    CGRect(x:0,y:y+3,width:300,height:2).fill()
                }
                rgb(0.12,0.11,0.1).setFill()
                CGRect(x:0,y:0,width:6,height:410).fill()
                CGRect(x:0,y:0,width:300,height:4).fill()
            },size:1)
        case .rinkaiGuides, .rinkaiStuds, .rinkaiPaidGuides, .rinkaiPaidStuds:
            let guides = mat == .rinkaiGuides || mat == .rinkaiPaidGuides
            let paid = mat == .rinkaiPaidGuides || mat == .rinkaiPaidStuds
            let count = guides ? (paid ? 5 : 4) : (paid ? 7 : 5)
            let pitch = CGFloat(300)/CGFloat(count)
            tiled(bitmap(width:300,height:300) { rect in
                rgb(0.94,0.8,0.48).setFill()
                rect.fill()
                for i in 0..<(guides ? 1 : count) {
                    for j in 0..<count {
                        let y = (CGFloat(j)+0.5)*pitch
                        let r = guides ? CGRect(x:15,y:y-14.5,width:270,height:28) :
                            CGRect(x:(CGFloat(i)+0.5)*pitch-10,y:y-10,width:20,height:20)
                        func bump(_ box:CGRect) {
                            if guides { NSBezierPath(roundedRect:box,xRadius:6,yRadius:6).fill() }
                            else { NSBezierPath(ovalIn:box).fill() }
                        }
                        rgb(0.66,0.49,0.2).setFill()
                        bump(r.offsetBy(dx:2,dy:-3))
                        rgb(1,0.91,0.64).setFill()
                        bump(r)
                        rgb(0.91,0.74,0.39).setFill()
                        bump(r.insetBy(dx:3,dy:3))
                    }
                }
                rgb(0.56,0.46,0.32).setFill()
                CGRect(x:0,y:0,width:2,height:300).fill()
                CGRect(x:0,y:0,width:300,height:2).fill()
            },size:1)
        case .rinkaiAccent:
            panel(rgb(0.826,0.815,0.797),.clear,size:0.4,lineWidth:0,noise:0.087,roughness:0.34)
        case .rinkaiStripe:
            m.diffuse.contents = rgb(0.13,0.72,0.65)
        case .rinkaiStopPlate:
            m.diffuse.contents = rinkaiStopNotice(top:true)
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 8
        case .rinkaiBarrier:
            m.diffuse.contents = rgb(0.99,0.975,0.93)
            m.roughness.contents = 0.36
        case .rinkaiBlue:
            m.diffuse.contents = rgb(0.12,0.21,0.56)
        case .rinkaiWall, .rinkaiWave:
            let olive = mat == .rinkaiWave
            tiled(bitmap(width:32,height:512) { rect in
                for row in 0..<512 {
                    let distance = abs(CGFloat(row)-255.5)*13.2/512
                    let v = max(0.29,0.615-distance*0.115)
                    let paint = olive ? rgb(v-0.089,v-0.078,v-0.141) : rgb(v,v+0.012,v+0.023)
                    paint.setFill()
                    CGRect(x:0,y:row,width:32,height:1).fill()
                }
            },size:13.2)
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
            // from the black-and-white checkerboard at Le Parc.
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
            float shelf = 1.0-smoothstep(34.9,35.74,p.y);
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
            float waterfront = smoothstep(27.0,28.4,p.x)*(1.0-step(0.8,pos.x));
            float station = (1.0-step(-28.3,pos.z))*(1.0-step(41.0,pos.y));
            float3 observer = scn_frame.inverseViewTransform[3].xyz;
            if (observer.y>35.1 && observer.y<39.5 && pos.y<41.0 &&
                max(abs(observer.x-0.8),abs(observer.z))<27.65) {
                _surface.diffuse.a = 0.035;
                _surface.emission.rgb = float3(0.008,0.012,0.016);
            } else if (station>0.5) {
                // Project the reflected ray onto the mouth of the triangular fold.
                // Only the slice below the projecting lamp shelf can see the sky.
                float3 ray = pos-scn_frame.inverseViewTransform[3].xyz;
                float travel = 4.04/max(0.2,ray.z);
                float2 hit = float2(pos.x-0.8,pos.y)+travel*ray.xy;
                // The shelf and the two inclined cheeks clip the reflection.
                // The upper strip catches pale light from the shelf lip.
                float aperture = (50.61-hit.y)*(15.8/23.31)-abs(hit.x);
                float head = 42.95-hit.y;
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
                _surface.diffuse.a = 0.50+0.07*sky+(0.10+0.25*step(30.0,abs(observer.x-0.8)))*waterfront;
                _surface.emission.rgb += float3(0.008,0.022,0.048)*sky;
            }
            """]
            m.setValue(NSNumber(value:Float(1)),forKey:"stationReflection")
        case .u11StoreGlass:
            m.diffuse.contents = rgb(0.029,0.057,0.065)
            m.transparency = 0.46
            m.transparencyMode = .singleLayer
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.19
            m.isDoubleSided = true
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 store = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 view = normalize(store-scn_frame.inverseViewTransform[3].xyz);
            float3 aim = float3(view.x,view.y,-view.z);
            float3 hit = store+aim*((9.14-store.y)/max(0.035,aim.y));
            float slot = 1.0-smoothstep(0.03,0.115,abs(abs(hit.z+175.15)-4.21));
            float2 cove = abs(hit.xz+float2(137.5,175.55))-float2(4.2,1.86);
            float panel = 1.0-smoothstep(-0.08,0.08,max(cove.x,cove.y));
            float ceiling = step(0.035,aim.y)*smoothstep(-162.0,-159.0,hit.x);
            _surface.emission.rgb += float3(0.41,0.45,0.52)*(slot+0.59*panel)*ceiling;
            """]
        case .u11GateSteel:
            m.diffuse.contents = rgb(0.43,0.408,0.38)
            m.roughness.contents = 0.36
            m.metalness.contents = 0.7
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 cabinet = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float base = smoothstep(5.66,6.43,cabinet.y);
            float glint = 1.0-smoothstep(0.02,0.25,abs(cabinet.y-6.38));
            _output.color.rgb *= float3(1.0,0.93,0.84)*(0.43+0.49*base+0.36*glint);
            """]
        case .u11GateBlack:
            m.diffuse.contents = rgb(0.026,0.021,0.036)
            m.roughness.contents = 0.32
            m.metalness.contents = 0.78
            m.shaderModifiers = [.fragment: "#pragma body\n_output.color.rgb *= 0.18;"]
        case .u11Soffit:
            m.diffuse.contents = rgb(0.79,0.736,0.666)
            m.metalness.contents = 0.39
            m.roughness.contents = 0.44
        case .u11Crate:
            m.diffuse.contents = rgb(0.017,0.396,0.155)
            m.roughness.contents = 0.49
        case .u11Floor:
            tiled(bitmap(width:512,height:512) { rect in
                rgb(0.092,0.074,0.098).setFill()
                rect.fill()
                for i in 1...120 {
                    let x = (i*239+i*i*19)%509, y = (i*397+i*i*11)%503
                    let shade:CGFloat = i%3==0 ? 0.98 : 0.76
                    rgb(shade,shade,shade-0.034,0.93).setFill()
                    CGRect(x:x,y:y,width:2+i%11,height:2+i%9).fill()
                }
                rgb(0.47,0.445,0.43).setFill()
                for q in [0,256] {
                    CGRect(x:0,y:q,width:512,height:3).fill()
                    CGRect(x:q,y:0,width:3,height:512).fill()
                }
            },size:1.2)
            m.roughness.contents = 0.48
            m.metalness.contents = 0.46
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 floorPoint = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 viewRay = floorPoint-scn_frame.inverseViewTransform[3].xyz;
            float2 local = floorPoint.xz+float2(136.8,175.15);
            float2 pitch = local+viewRay.xz/max(0.2,-viewRay.y)*3.83;
            float2 edge = abs(pitch-float2(-0.7,-0.4))-float2(4.2,1.86);
            float skylight = 1.0-smoothstep(-0.7,1.1,max(edge.x,edge.y));
            float2 falloff = (local-float2(4.23,-0.4))/float2(1.96,1.68);
            float spill = 1.0-smoothstep(0.12,1.24,length(falloff));
            float2 panel = local+viewRay.xz/max(0.2,-viewRay.y)*0.62;
            float gateZ = abs(panel.y);
            float distanceZ = min(abs(gateZ-4.11),abs(gateZ-clamp(floor(gateZ/1.12),0.0,2.0)*1.12-0.56));
            float gate = (1.0-smoothstep(0.05,0.34,distanceZ))*(1.0-smoothstep(0.8,1.42,abs(panel.x)));
            float3 tint = mix(float3(0.035,0.001,0.009),float3(0.001,0.005,0.033),smoothstep(1.82,2.89,gateZ));
            float wall = smoothstep(3.0,4.3,abs(local.y));
            float aisle = smoothstep(0.0,1.6,abs(local.x));
            _surface.diffuse.rgb *= (0.36+0.22*aisle)*(1.0-0.42*wall);
            _surface.emission.rgb += gate*tint+float3(0.19,0.176,0.153)*(skylight*aisle+spill);
            float fleck = smoothstep(0.082,0.43,_surface.diffuse.r);
            _surface.emission.rgb += float3(0.098,0.094,0.091)*fleck;
            """, .fragment: """
            #pragma body
            float3 ft = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float along = smoothstep(-144.0,-135.8,ft.x);
            float cross = 1.0-smoothstep(3.1,4.4,abs(ft.z+175.15));
            _output.color.rgb *= mix(1.0,(0.32+0.39*along)*(0.64+0.36*cross),smoothstep(-161.5,-155.5,ft.x));
            """]
        case .u11CabGlass:
            m.diffuse.contents = rgb(0.025,0.09,0.14)
            m.roughness.contents = 0.13
            m.metalness.contents = 0.48
            m.isDoubleSided = true
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 cabPos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 cabNormal = normalize((scn_frame.inverseViewTransform * float4(_surface.normal,0.0)).xyz);
            float3 reflected = reflect(normalize(cabPos-scn_frame.inverseViewTransform[3].xyz),cabNormal);
            float sky = smoothstep(-0.25,0.54,reflected.y);
            float canopy = smoothstep(0.08,0.38,reflected.y)*smoothstep(0.28,0.64,abs(reflected.z));
            float backing = smoothstep(0.9,0.98,abs(cabNormal.z))*step(cabPos.z,-170.0);
            float line = 1.0-smoothstep(0.012,0.036,abs(cabPos.y-14.875+reflected.y*0.39));
            _surface.emission.rgb += mix(float3(0.009,0.014,0.016),float3(0.049,0.098,0.124),sky)*(1.0-0.7*canopy)*(1.0-0.78*backing);
            _surface.specular.rgb *= 1.0-0.72*backing;
            _surface.emission.rgb += float3(0.16,0.155,0.135)*line*backing;
            """]
        case .u11Locker:
            m.diffuse.contents = rgb(0.5,0.503,0.49)
            m.metalness.contents = 0.29
            m.roughness.contents = 0.43
        case .u11Stone:
            panel(rgb(0.69,0.64,0.58),rgb(0.4,0.37,0.34),size:0.56,lineWidth:2,noise:0.044)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 stone = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float wash = smoothstep(7.7,9.1,stone.y);
            float cove = smoothstep(0.0,0.4,-179.23-stone.z);
            float passage = smoothstep(-166.0,-159.0,stone.x);
            _surface.diffuse.rgb *= 0.61-0.34*passage;
            _surface.emission.rgb += float3(0.135,0.107,0.08)*(wash+cove*0.52)*(1.0-0.72*passage);
            """]
        case .u11Ceiling:
            panel(rgb(0.44,0.416,0.395),rgb(0.185,0.17,0.16),size:0.9,lineWidth:2,noise:0.02)
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 panelPos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            _output.color.rgb *= 0.31+0.69*smoothstep(-148.0,-141.0,panelPos.x);
            """]
        case .u11Pink, .u11Blue:
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 point = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            if (abs(point.x+136.8)<1.2 && point.y<6.68) {
                _output.color.rgb *= 0.28+0.34*smoothstep(5.74,6.56,point.y);
            }
            """]
            m.diffuse.contents = mat == .u11Pink ? rgb(0.71,0.095,0.31) : rgb(0.04,0.25,0.57)
            m.roughness.contents = 0.32
        case .u11Enamel:
            m.diffuse.contents = rgb(0.84,0.80,0.74)
            m.roughness.contents = 0.58
        case .u11Pier, .u11Underside, .u11Road:
            m.diffuse.contents = mat == .u11Pier ? rgb(0.52,0.485,0.455) :
                (mat == .u11Road ? rgb(0.075,0.083,0.1) : rgb(0.116,0.105,0.115))
            m.roughness.contents = mat == .u11Underside ? 0.36 : 0.81
            m.shaderModifiers = [.fragment: "#pragma body\n_output.color.rgb *= 0.54;"]
        case .u11Bridge:
            m.diffuse.contents = rgb(0.91,0.868,0.817)
            m.roughness.contents = 0.47
            m.emission.contents = rgb(0.25,0.23,0.22)
        case .u11Cladding, .u11Portal:
            m.diffuse.contents = mat == .u11Portal ? rgb(0.828,0.752,0.687) : rgb(0.80,0.765,0.74)
            m.roughness.contents = 0.44
            m.metalness.contents = 0.24
        case .u11Siding:
            m.diffuse.contents = rgb(0.69,0.67,0.685)
            m.roughness.contents = 0.5
            m.metalness.contents = 0.2
        case .u11Gutter:
            m.diffuse.contents = rgb(0.36,0.35,0.35)
            m.roughness.contents = 0.45
            m.metalness.contents = 0.4
        case .u11Accessible:
            m.diffuse.contents = rgb(0.05,0.5,0.39)
            m.roughness.contents = 0.5
        case .u11Travertine:
            panel(rgb(0.62,0.585,0.54),rgb(0.47,0.44,0.405),size:0.6,lineWidth:2,noise:0.05,roughness:0.55)
            m.emission.contents = rgb(0.2,0.185,0.165)
        case .u11RestroomFloor:
            panel(rgb(0.27,0.27,0.28),rgb(0.15,0.15,0.155),size:0.45,lineWidth:2,noise:0.03,roughness:0.5)
            m.emission.contents = rgb(0.045,0.045,0.047)
        case .u11Reflector:
            m.diffuse.contents = rgb(0.31,0.28,0.262)
            m.roughness.contents = 0.24
            m.metalness.contents = 0.5
        case .u11Step:
            m.diffuse.contents = rgb(0.385,0.345,0.294)
            m.roughness.contents = 0.64
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 stepPos = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float edge = abs(abs(stepPos.z+175.1)-21.6);
            float slot = 1.0-smoothstep(0.015,0.12,abs(edge-0.745));
            _output.color.rgb *= 0.37+0.41*slot+0.48*smoothstep(0.83,1.08,edge);
            """]
        case .u11ExitGlass:
            m.diffuse.contents = rgb(0.059,0.096,0.1)
            m.isDoubleSided = true
            m.transparency = 0.56
            m.transparencyMode = .singleLayer
            m.roughness.contents = 0.29
            m.writesToDepthBuffer = false
        case .u11StreetGlass:
            m.diffuse.contents = rgb(0.33,0.385,0.38)
            m.isDoubleSided = true
            m.transparency = 0.82
            m.transparencyMode = .singleLayer
            m.roughness.contents = 0.22
            m.writesToDepthBuffer = false
        case .u11Pavers:
            tiled(bitmap(width:768,height:768) { rect in
                rgb(0.46,0.435,0.406).setFill()
                rect.fill()
                let palette = [rgb(0.81,0.775,0.724),rgb(0.77,0.735,0.707),rgb(0.767,0.661,0.592),
                               rgb(0.74,0.743,0.719),rgb(0.85,0.816,0.787),rgb(0.77,0.72,0.68)]
                for row in 0..<24 {
                    for col in -1..<12 {
                        let x = col*64 + (row.isMultiple(of:2) ? 0 : 32)
                        let seed = row*73+col*37+row*col*19+431
                        palette[(seed*seed/17+seed/7)%palette.count].setFill()
                        CGRect(x:x,y:row*32,width:63,height:31).fill()
                    }
                }
            },size:2.4)
            m.roughness.contents = 0.88
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 paving = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float shade = smoothstep(-146.0,-145.65,paving.x)*(1.0-smoothstep(1.99,2.11,abs(abs(paving.z+175.1)-22.53)));
            _output.color.rgb *= float3(1.55,1.51,1.47)*(1.0-0.87*shade);
            """]
        case .u11Rib:
            m.diffuse.contents = rgb(0.79,0.74,0.69)
            m.roughness.contents = 0.61
            m.metalness.contents = 0.19
        case .u11Sash:
            m.diffuse.contents = rgb(0.33,0.32,0.31)
            m.roughness.contents = 0.32
            m.metalness.contents = 0.64
            m.shaderModifiers = [.surface: "#pragma body\n"+platformSun]
        case .u11Screen, .u11ShadePane:
            let backed = mat == .u11ShadePane
            tiled(bitmap(width:16,height:16) { rect in
                (backed ? rgb(0.012,0.041,0.031,0.73) : rgb(0.85,0.93,0.99,0.18)).setFill()
                rect.fill(using:.copy)
            },size:1)
            m.isDoubleSided = true
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
            m.roughness.contents = 0.28
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 panePoint = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 paneRay = normalize(panePoint-scn_frame.inverseViewTransform[3].xyz);
            float grazing = 1.0-abs(paneRay.z);
            float clearSide = 1.0-step(-175.15,panePoint.z);
            _surface.specular.rgb *= mix(0.06,0.64,clearSide);
            _surface.diffuse.rgb *= mix(0.48,1.0,clearSide);
            _surface.emission.rgb += float3(0.191,0.216,0.237)*clearSide;
            float3 paneHit = panePoint+float3(paneRay.x,paneRay.y,-paneRay.z)*((16.82-panePoint.y)/max(0.05,paneRay.y));
            float strip = 1.0-smoothstep(0.035,0.16,abs(abs(paneHit.z+175.15)-2.18));
            float joint = abs(fract((paneHit.x+209.69)/2.2)-0.5);
            float glow = strip*(1.0-smoothstep(0.42,0.48,joint))*step(0.05,paneRay.y);
            float3 mirror = float3(paneRay.x,paneRay.y,-paneRay.z);
            float3 opposite = panePoint+mirror*(7.54/max(0.06,abs(mirror.z)));
            float spacing = abs(fract((opposite.x+209.4)/4.4+0.5)-0.5)*4.4;
            float upright = (1.0-smoothstep(0.13,0.22,spacing))*step(13.0,opposite.y)*step(opposite.y,15.4);
            float header = 1.0-smoothstep(0.12,0.19,abs(opposite.y-15.425));
            float extent = step(-204.8,opposite.x)*step(opposite.x,-149.4)*step(0.7,abs(panePoint.z+175.15));
            _surface.emission.rgb += (float3(0.12,0.117,0.107)*upright+float3(0.014,0.029,0.067)*header)*extent;
            float reflectedBay = abs(fract((opposite.x+201.7)/4.4+0.5)-0.5)*4.4;
            float edge = min(min(reflectedBay,2.2-reflectedBay),abs(reflectedBay-0.87));
            float daylight = smoothstep(0.062,0.135,edge)*smoothstep(13.6,13.74,opposite.y);
            daylight *= 1.0-smoothstep(15.09,15.26,opposite.y);
            float strand = 1.0-smoothstep(0.012,0.045,abs(opposite.y-14.61));
            _surface.emission.rgb += (float3(0.024,0.064,0.071)*daylight+float3(0.056,0.06,0.061)*strand)*extent*(1.0-clearSide)*grazing;
            _surface.emission.rgb += float3(0.8,0.76,0.68)*glow*grazing;
            """]
            if backed {
                m.shaderModifiers?[.fragment] = "#pragma body\n_output.color.rgb *= float3(0.41,0.49,0.45);"
            }
        case .u11Skylight:
            m.diffuse.contents = rgb(0.82,0.88,0.9)
            m.emission.contents = rgb(0.84,0.85,0.84)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 skyPoint = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float skylightTop = smoothstep(-0.15,0.15,normalize(scn_frame.inverseViewTransform[3].xyz-skyPoint).y);
            _surface.emission.rgb *= 1.0-skylightTop;
            _surface.diffuse.rgb *= mix(float3(1.0),float3(0.23,0.26,0.29),skylightTop);
            """]
            m.transparency = 0.69
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.roughness.contents = 0.62
        case .u11Glass:
            m.diffuse.contents = rgb(0.46,0.62,0.59)
            m.transparency = 0.76
            m.transparencyMode = .singleLayer
            m.isDoubleSided = true
            m.roughness.contents = 0.22
        case .u11BinLid:
            m.diffuse.contents = rgb(0.148,0.16,0.161)
            m.metalness.contents = 0.56
            m.roughness.contents = 0.39
            m.isDoubleSided = true
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 lid = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 eye = normalize(scn_frame.inverseViewTransform[3].xyz-lid);
            float wing = step(lid.z,-175.15);
            float band = abs(fract((lid.x+151.79)/0.42+0.5)-0.5);
            float sheen = smoothstep(0.08,0.48,band)*wing*(1.0-abs(eye.z));
            _output.color.rgb *= mix(float3(0.17,0.18,0.19),float3(0.52,0.6,0.65),wing);
            _output.color.rgb += float3(0.035,0.049,0.059)*sheen;
            """]
        case .u11BenchCap:
            m.diffuse.contents = rgb(0.63,0.57,0.52)
            m.metalness.contents = 0.72
            m.roughness.contents = 0.42
            m.isDoubleSided = true
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 cap = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float end = abs(fract((cap.x+153.0)/0.59+0.5)-0.5);
            float ridge = 1.0-smoothstep(0.003,0.022,abs(abs(cap.z+175.15)-0.085));
            _output.color.rgb *= (1.0-0.52*smoothstep(0.39,0.49,end))*(0.55+0.45*ridge);
            """]
        case .u11BinInterior:
            m.diffuse.contents = rgb(0.025,0.026,0.03)
            m.lightingModel = .constant
            m.isDoubleSided = true
        case .u11Bench:
            m.diffuse.contents = rgb(0.47,0.391,0.32)
            m.isDoubleSided = true
            m.metalness.contents = 0.58
            m.roughness.contents = 0.44
            m.shaderModifiers = [.fragment: """
            #pragma body
            float3 seat = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float rim = smoothstep(0.40,0.49,abs(fract((seat.x+153.0)/0.59+0.5)-0.5));
            float nose = smoothstep(0.49,0.63,abs(seat.z+175.15));
            _output.color.rgb *= (0.44+0.36*rim+0.26*nose)*mix(0.53,1.24,step(seat.z,-175.15));
            """]
        case .u11Studs:
            tiled(bitmap(width:128,height:128) { rect in
                rgb(0.86,0.67,0.31).setFill()
                rect.fill()
                for i in 0..<5 {
                    for j in 0..<5 {
                        let dot = CGRect(x:(CGFloat(i)+0.5)*25.6-7.5,y:(CGFloat(j)+0.5)*25.6-7.5,width:15,height:15)
                        rgb(0.58,0.38,0.09).setFill()
                        NSBezierPath(ovalIn:dot).fill()
                        rgb(0.97,0.8,0.44).setFill()
                        NSBezierPath(ovalIn:dot.offsetBy(dx:1,dy:2)).fill()
                    }
                }
            },size:0.3)
            m.shaderModifiers = [.surface: "#pragma body\n"+platformSun+"""

            _surface.diffuse.rgb *= mix(float3(1.0),float3(0.57,0.54,0.75),floorLight);
            """]
        case .platformTile:
            panel(rgb(0.413,0.386,0.372),rgb(0.14,0.13,0.115),size:0.4,lineWidth:5,noise:0.055,roughness:0.78)
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 tilePoint = (scn_frame.inverseViewTransform * float4(_surface.position,1.0)).xyz;
            float3 tileRay = tilePoint-scn_frame.inverseViewTransform[3].xyz;
            float2 aislePos = tilePoint.xz+float2(209.4,175.15);
            float lateral = abs(aislePos.y);
            float bay = abs(fract(aislePos.x/4.4+0.5)-0.5)*4.4;
            float post = length(float2(bay,lateral-3.08));
            float foot = smoothstep(0.16,0.54,post);
            float edgeShade = smoothstep(2.81,4.45,lateral);
            float2 seatDist = abs(aislePos-float2(56.4,0.0))-float2(0.96,0.62);
            float2 binDist = abs(aislePos-float2(58.03,0.0))-float2(0.63,0.29);
            float2 guardDist = abs(aislePos-float2(45.8,0.0))-float2(3.8,1.5);
            float plinth = min(length(max(binDist,float2(0.0))),length(max(guardDist,float2(0.0))));
            float contact = smoothstep(0.0,0.67,plinth);
            float bounce = smoothstep(0.17,1.55,lateral)*smoothstep(-0.7,2.8,aislePos.y);
            float seatShade = 1.0-smoothstep(-0.15,0.56,max(seatDist.x,seatDist.y));
            float grain = sin(dot(floor(tilePoint.xz/0.4),float2(31.91,77.73)));
            _surface.diffuse.rgb *= (0.78+0.088*grain)*(0.26+0.74*foot)*(1.0-0.59*edgeShade)*(1.0-0.79*seatShade);
            _surface.diffuse.rgb *= (0.21+0.79*contact)*mix(float3(1.03,0.99,0.94),float3(0.83,0.97,1.24),bounce);
            float exitDistance = (aislePos.y+4.46)/max(0.05,-tileRay.z);
            float windowHeight = -tileRay.y*exitDistance;
            float windowX = aislePos.x+tileRay.x*exitDistance;
            float opening = smoothstep(0.28,0.86,windowHeight)*(1.0-smoothstep(1.7,2.58,windowHeight));
            float frame = abs(fract((windowX-7.7)/4.4+0.5)-0.5)*4.4;
            float mullion = min(abs(frame-0.81),min(frame,2.2-frame));
            float lightBand = smoothstep(0.0,0.31,mullion)*opening*step(0.05,-tileRay.z);
            float daylight = lightBand*foot*contact*(1.0-seatShade)*smoothstep(-0.1,1.5,-aislePos.y);
            _surface.emission.rgb += float3(0.023,0.026,0.032)*daylight;
            float2 mirror = aislePos+tileRay.xz*(4.12/max(0.1,-tileRay.y));
            float roofGlow = 1.0-smoothstep(0.35,1.48,abs(abs(mirror.y)-3.25));
            float roofBay = clamp(floor((mirror.x-13.2)/4.4+0.5),0.0,10.0)*4.4+13.2;
            float endFade = 1.0-smoothstep(0.54,1.86,abs(mirror.x-roofBay));
            _surface.emission.rgb += float3(0.026,0.028,0.032)*roofGlow*endFade*foot*contact*(1.0-seatShade);
            \(platformSun)
            """]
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
        case .frontierFacade, .twinOffice, .skylineTower, .skylineBrick, .skylineOffice:
            m.roughness.contents = 0.42
            m.metalness.contents = 0.1
            m.shaderModifiers = [.surface: skylineShader(mat)]
        case .tftFacade:
            townTile(3.18,4.15,256,332) { r in
                rgb(0.80,0.81,0.80).setFill(); r.fill()
                let k = r.height/4.15
                func band(_ a:CGFloat,_ b:CGFloat) {
                    rgb(0.22,0.33,0.40).setFill(); CGRect(x:0,y:a*k,width:r.width,height:(b-a)*k).fill()
                    rgb(0.32,0.44,0.50).setFill(); CGRect(x:r.width*0.52,y:a*k,width:r.width*0.4,height:(b-a)*k).fill()
                }
                band(3.0,4.15); band(0,0.6)
                rgb(0.52,0.55,0.56).setFill()
                for y:CGFloat in [2.96,0.6] { CGRect(x:0,y:y*k,width:r.width,height:4).fill() }
                for x:CGFloat in [0,0.5] {
                    rgb(0.70,0.72,0.72).setFill()
                    CGRect(x:x*r.width,y:0,width:6,height:0.6*k).fill()
                    CGRect(x:x*r.width,y:3*k,width:6,height:1.15*k).fill()
                    rgb(0.60,0.61,0.60).setFill()
                    CGRect(x:x*r.width,y:0.6*k,width:2,height:2.4*k).fill()
                }
                CGRect(x:0,y:1.8*k,width:r.width,height:2).fill()
            }
            m.roughness.contents = 0.4
        case .tftPanel:
            townTile(3.2,3.6,512,576) { r in
                for i in 0..<8 {
                    let v = CGFloat((i*5)%7)*0.006
                    rgb(0.83+v,0.845+v,0.85+v).setFill()
                    CGRect(x:CGFloat(i%2)*256,y:CGFloat(i/2)*144,width:256,height:144).fill()
                }
                for i in 0..<8 {
                    let x = CGFloat(i%2)*256, y = CGFloat(i/2)*144
                    rgb(0.55,0.57,0.58).setFill()
                    CGRect(x:x,y:y,width:256,height:3).fill(); CGRect(x:x,y:y,width:3,height:144).fill()
                    rgb(0.93,0.94,0.945).setFill()
                    CGRect(x:x+3,y:y+3,width:253,height:1.5).fill()
                }
            }
            m.roughness.contents = 0.42
        case .tftPlaster:
            townTile(2.4,2.4,512,512) { r in
                rgb(0.895,0.89,0.87).setFill(); r.fill()
                townSpecks(9000,512,0.86,0.93)
                for x:CGFloat in [0,256] {
                    rgb(0.72,0.715,0.70).setFill(); CGRect(x:x,y:0,width:1.6,height:512).fill()
                    rgb(0.94,0.935,0.92).setFill(); CGRect(x:x+1.6,y:0,width:1.2,height:512).fill()
                }
            }
        case .tftOfficeGlass, .tftCanopyGlass, .tftWaterThread:
            let tint = mat == .tftOfficeGlass ? rgb(0.45,0.62,0.68,0.2) : mat == .tftCanopyGlass ? rgb(0.60,0.76,0.80,0.34) : rgb(0.98,0.60,0.92,0.11)
            tiled(bitmap(width:16,height:16) { r in tint.setFill(); r.fill(using:.copy) },size:1)
            m.roughness.contents = 0.12
            m.blendMode = .alpha
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            if mat == .tftWaterThread { m.emission.contents = rgb(0.50,0.16,0.46) }
        case .tftCeiling:
            townTile(3.2,3.2,512,512) { r in
                rgb(0.90,0.895,0.875).setFill(); r.fill()
                townSpecks(5200,512,0.78,0.88)
                rgb(0.66,0.655,0.64).setFill()
                CGRect(x:0,y:0,width:r.width,height:2.5).fill(); CGRect(x:0,y:0,width:2.5,height:r.height).fill()
                rgb(0.80,0.795,0.78).setFill()
                CGRect(x:256,y:0,width:1.5,height:r.height).fill()
            }
        case .tftFrosted:
            m.diffuse.contents = rgb(0.88,0.92,0.92)
        case .tftTeal:
            m.diffuse.contents = rgb(0.42,0.50,0.51)
            m.emission.contents = rgb(0.17,0.22,0.23)
        case .tftGranite:
            townTile(1.8,1.8,512,512) { r in
                let w = r.width/3
                for i in 0..<9 {
                    let v = CGFloat((i*17)%11)*0.0085
                    rgb(0.565+v,0.55+v,0.53+v).setFill()
                    CGRect(x:CGFloat(i%3)*w,y:CGFloat(i/3)*w,width:w,height:w).fill()
                }
                townSpecks(13000,512,0.36,0.86)
                var seed:UInt32 = 911
                func next(_ n:Int) -> Int { seed = seed &* 1664525 &+ 1013904223; return Int(seed>>10)%n }
                for i in 0..<2250 {
                    (i%3==0 ? rgb(0.20,0.19,0.19,0.6) : i%3==1 ? rgb(0.86,0.84,0.81,0.6) : rgb(0.62,0.52,0.45,0.55)).setFill()
                    CGRect(x:CGFloat(next(512)),y:CGFloat(next(512)),width:CGFloat(2+next(4)),height:CGFloat(2+next(3))).fill()
                }
                rgb(0.40,0.385,0.37).setFill()
                for i in 0..<3 { CGRect(x:CGFloat(i)*w,y:0,width:1.6,height:512).fill(); CGRect(x:0,y:CGFloat(i)*w,width:512,height:1.6).fill() }
            }
            m.roughness.contents = 0.1
        case .tftStone:
            townTile(2.4,2.4,512,512) { r in
                rgb(0.33,0.28,0.22).setFill(); r.fill()
                // Irregular flagstones from jittered cells that wrap at the tile edge.
                func node(_ i:Int,_ j:Int) -> CGPoint {
                    let a = (i+5)%5, b = (j+5)%5
                    let dx = CGFloat((a*37+b*61+a*b*13)%17)/17-0.5, dy = CGFloat((a*53+b*29+a*b*7)%19)/19-0.5
                    return CGPoint(x:(CGFloat(i)+0.72*dx)*102.4,y:(CGFloat(j)+0.72*dy)*102.4)
                }
                for i in -1..<6 { for j in -1..<6 {
                    let q = [node(i,j),node(i+1,j),node(i+1,j+1),node(i,j+1)]
                    let a = (i+5)%5, b = (j+5)%5
                    for (k,t) in (((a+b)%2==0) ? [[q[0],q[1],q[2]],[q[0],q[2],q[3]]] : [q]).enumerated() {
                        let c = t.reduce(CGPoint.zero) { CGPoint(x:$0.x+$1.x/CGFloat(t.count),y:$0.y+$1.y/CGFloat(t.count)) }
                        let v = CGFloat((a*31+b*17+k*5)%11)*0.013
                        rgb(0.83+v,0.74+v,0.56+v*0.8).setFill()
                        let path = NSBezierPath()
                        for (n,p) in t.enumerated() {
                            let l = hypot(p.x-c.x,p.y-c.y), e = CGPoint(x:c.x+(p.x-c.x)*(1-5/l),y:c.y+(p.y-c.y)*(1-5/l))
                            if n==0 { path.move(to:e) } else { path.line(to:e) }
                        }
                        path.close(); path.fill()
                    }
                } }
            }
        case .tftEggcrate:
            townTile(1.95,1.95,384,384) { r in
                for i in 0..<12 {
                    for j in 0..<12 {
                        let u = (CGFloat(i)+0.5)/6-1, v = (CGFloat(j)+0.5)/6-1
                        let k = 0.66+0.34*exp(-(u*u*1.1+v*v*2.4))
                        let cell = CGRect(x:CGFloat(i)*32,y:CGFloat(j)*32,width:32,height:32)
                        rgb(0.60*k,0.565*k,0.49*k).setFill(); cell.fill()
                        rgb(0.86*k,0.82*k,0.73*k).setFill(); CGRect(x:cell.minX+4,y:cell.minY+4,width:28,height:28).fill()
                        rgb(min(1,1.06*k),1.02*k,0.93*k).setFill(); CGRect(x:cell.minX+4,y:cell.minY+13,width:28,height:19).fill()
                    }
                }
            }
            m.emission.contents = m.diffuse.contents
            m.emission.contentsTransform = m.diffuse.contentsTransform
            m.emission.wrapS = .repeat
            m.emission.wrapT = .repeat
            m.emission.mipFilter = .linear
            m.emission.intensity = 1.15
        case .tftPaleBlue:
            m.diffuse.contents = rgb(0.55,0.71,0.80)
        case .tftYellow:
            m.diffuse.contents = rgb(0.92,0.79,0.30)
        case .tftAcoustic:
            townTile(1.2,2.2,384,704) { r in
                rgb(0.60,0.60,0.55).setFill(); r.fill()
                for (x,y,w,h) in [(CGFloat(22),CGFloat(296),CGFloat(162),CGFloat(384)),(200,296,162,384)] {
                    rgb(0.47,0.47,0.43).setFill(); CGRect(x:x,y:y,width:w,height:h).fill()
                    rgb(0.535,0.535,0.49).setFill(); CGRect(x:x+3,y:y+3,width:w-6,height:h-6).fill()
                    rgb(0.43,0.43,0.395).setFill()
                    for v in stride(from:y+10,to:y+h-8,by:9) { for u in stride(from:x+10,to:x+w-8,by:9) { CGRect(x:u,y:v,width:3,height:3).fill() } }
                }
                for x:CGFloat in [44,118,226,300] {
                    rgb(0.40,0.40,0.37).setFill(); CGRect(x:x,y:60,width:44,height:190).fill()
                    rgb(0.50,0.50,0.46).setFill()
                    for v in stride(from:CGFloat(66),to:246,by:8) { CGRect(x:x+3,y:v,width:38,height:3).fill() }
                }
                rgb(0.42,0.42,0.39).setFill()
                CGRect(x:0,y:0,width:4,height:704).fill(); CGRect(x:0,y:0,width:384,height:4).fill(); CGRect(x:0,y:272,width:384,height:3).fill()
            }
        case .tftMarble:
            townTile(1.5,1.5,512,512) { r in
                NSGraphicsContext.current!.cgContext.scaleBy(x:512.0/768,y:512.0/768)
                rgb(0.86,0.86,0.855).setFill(); CGRect(x:0,y:0,width:768,height:768).fill()
                var seed:UInt32 = 53
                func next(_ n:Int) -> Int { seed = seed &* 1664525 &+ 1013904223; return Int(seed>>10)%n }
                for i in 0..<620 {
                    let x = CGFloat(next(900)-60), y = CGFloat(next(900)-60), l = CGFloat(30+next(120)), lean = CGFloat(next(60))-10
                    let v = CGFloat(next(24))*0.01
                    let path = NSBezierPath()
                    path.move(to:CGPoint(x:x,y:y))
                    path.curve(to:CGPoint(x:x+lean,y:y+l),controlPoint1:CGPoint(x:x+CGFloat(next(40)-20),y:y+l*0.3),controlPoint2:CGPoint(x:x+lean+CGFloat(next(40)-20),y:y+l*0.7))
                    path.lineWidth = CGFloat(1+next(i%7==0 ? 9 : 4))
                    rgb(0.50+v,0.505+v,0.515+v,0.32).setStroke(); path.stroke()
                }
                rgb(0.50,0.50,0.49).setFill()
                CGRect(x:0,y:0,width:3,height:768).fill(); CGRect(x:0,y:0,width:768,height:3).fill()
            }
            m.roughness.contents = 0.2
        case .tftPlaza:
            townTile(1.2,1.2,512,512) { r in
                for i in 0..<16 {
                    let v = CGFloat((i*5)%7)*0.007
                    rgb(0.585+v,0.58+v,0.595+v).setFill()
                    CGRect(x:CGFloat(i%4)*128,y:CGFloat(i/4)*128,width:128,height:128).fill()
                }
                rgb(0.29,0.285,0.30).setFill()
                for i in 0..<4 { CGRect(x:CGFloat(i)*128,y:0,width:7,height:512).fill(); CGRect(x:0,y:CGFloat(i)*128,width:512,height:6).fill() }
            }
        case .promenadeGreen:
            m.diffuse.contents = rgb(0.10,0.37,0.28)
            m.roughness.contents = 0.5
        case .promenadeBrick, .promenadeStone:
            let stone = mat == .promenadeStone, across = stone ? 4 : 8, down = stone ? 8 : 16
            townTile(stone ? 1.8 : 1.6,stone ? 1.8 : 1.6,384,384) { r in
                (stone ? rgb(0.43,0.40,0.36) : rgb(0.31,0.27,0.235)).setFill(); r.fill()
                let w = 384/CGFloat(across), h = 384/CGFloat(down)
                for row in 0..<down {
                    for col in -1..<across {
                        let cell = (col+across)%across
                        let seed = (row*31+cell*47+row*cell*13)%29
                        let dark:CGFloat = seed<3 ? 0.83 : 1, v = dark*(0.93+CGFloat(seed%7)*0.02)
                        (stone ? rgb(0.665*v,0.625*v,0.57*v) : rgb(0.595*v,0.53*v,0.465*v)).setFill()
                        CGRect(x:(CGFloat(col)+(row.isMultiple(of:2) ? 0 : 0.5))*w,y:CGFloat(row)*h,width:w-2,height:h-2).fill()
                    }
                }
            }
            m.roughness.contents = 0.88
        case .tftChecker:
            townTile(1.8,1.8,512,512) { r in
                for i in 0..<4 {
                    let dark = (i%2+i/2)%2==1, v:CGFloat = dark ? 0.655 : 0.835
                    let x = CGFloat(i%2)*256, y = CGFloat(i/2)*256
                    rgb(v,v*0.985,v*0.975).setFill()
                    CGRect(x:x,y:y,width:256,height:256).fill()
                    if dark {
                        rgb(0.52,0.51,0.505).setFill()
                        for u in 0..<20 { for w in 0..<20 { CGRect(x:x+10+CGFloat(u)*12,y:y+10+CGFloat(w)*12,width:4,height:4).fill() } }
                    }
                    rgb(0.50,0.49,0.485).setFill()
                    CGRect(x:x,y:y,width:2.5,height:256).fill(); CGRect(x:x,y:y,width:256,height:2.5).fill()
                }
                rgb(0.36,0.355,0.35).setFill(); CGRect(x:0,y:0,width:512,height:9).fill()
                rgb(0.93,0.92,0.91).setFill(); CGRect(x:0,y:9,width:512,height:4).fill()
            }
        case .tftMapleFloor:
            townTile(1.8,1.8,512,512) { r in
                var seed:UInt32 = 19
                func next(_ n:Int) -> Int { seed = seed &* 1664525 &+ 1013904223; return Int(seed>>10)%n }
                let w = r.width/24
                for i in 0..<24 {
                    let x = CGFloat(i)*w
                    var y = -CGFloat(next(180)), k = 0
                    while y<512 {
                        let l = CGFloat(130+next(230)), v = CGFloat(next(100))/100*0.13-0.075
                        rgb(0.86+v*0.8,0.67+v,0.475+v).setFill()
                        CGRect(x:x,y:y,width:w,height:l).fill()
                        rgb(0.66,0.46,0.28,0.55).setFill()
                        CGRect(x:x,y:y,width:w,height:1.2).fill()
                        for _ in 0..<3 { rgb(0.72,0.51,0.31,0.22).setFill(); CGRect(x:x+CGFloat(next(Int(w)-2)),y:y,width:1.2,height:l).fill() }
                        y += l; k += 1
                    }
                    rgb(0.64,0.45,0.28,0.5).setFill(); CGRect(x:x,y:0,width:1,height:512).fill()
                }
            }
            m.roughness.contents = 0.34
        case .tftMaple, .tftCherry:
            let cherry = mat == .tftCherry
            let base:(CGFloat,CGFloat,CGFloat) = cherry ? (0.60,0.355,0.18) : (0.82,0.615,0.42)
            townTile(1.8,cherry ? 2.7 : 1.8,768,768) { r in
                for i in 0..<(cherry ? 2 : 6) {
                    let v = CGFloat((i*7)%5)*0.005-0.01
                    rgb(base.0+v,base.1+v,base.2+v).setFill()
                    (cherry ? CGRect(x:CGFloat(i)*384,y:0,width:384,height:768) : CGRect(x:CGFloat(i%2)*384,y:CGFloat(i/2)*256,width:384,height:256)).fill()
                }
                var seed:UInt32 = 29
                func next(_ n:Int) -> Int { seed = seed &* 1664525 &+ 1013904223; return Int(seed>>10)%n }
                for i in 0..<1500 {
                    let k:CGFloat = i%4==0 ? 1.1 : 0.86
                    rgb(min(1,base.0*k),base.1*k,base.2*k,0.20).setFill()
                    CGRect(x:CGFloat(next(768)),y:CGFloat(next(900)-140),width:CGFloat(1+next(2)),height:CGFloat(60+next(260))).fill()
                }
                rgb(base.0*0.50,base.1*0.46,base.2*0.42).setFill()
                for x:CGFloat in [0,384] { CGRect(x:x,y:0,width:2.5,height:768).fill() }
                if !cherry { for y:CGFloat in [0,256,512] { CGRect(x:0,y:y,width:768,height:2.5).fill() } }
            }
            m.roughness.contents = 0.42
        case .tftMast:
            m.diffuse.contents = rgb(0.12,0.20,0.18)
            m.roughness.contents = 0.45
        case .tftUplight:
            m.diffuse.contents = rgb(0.95,0.88,0.74)
            m.emission.contents = rgb(0.62,0.54,0.42)
        case .tftBlack:
            m.diffuse.contents = rgb(0.035,0.035,0.04)
            m.roughness.contents = 0.95
        case .tftHallCarpet, .tftGreyCarpet, .tftOfficeCarpet, .tftBlueCarpet, .tftWovenCarpet, .tftFoyerCarpet:
            switch mat {
            case .tftHallCarpet: townTile(1.2,1.2,512,512) { _ in townPile(512,1,(0.625,0.60,0.545),0.36,15,false) }
            case .tftBlueCarpet: townTile(1,1,512,512) { _ in townPile(512,2,(0.46,0.455,0.46),0.20,18,true) }
            case .tftWovenCarpet: townTile(1,1,512,512) { _ in townPile(512,2,(0.64,0.61,0.565),0.20,20,true) }
            case .tftGreyCarpet, .tftOfficeCarpet: townTile(1,1,512,512) { _ in townPile(512,1,(0.645,0.62,0.57),0.085,3,false) }
            default:
                townTile(1,1,512,512) { r in
                    rgb(0.30,0.265,0.235).setFill(); r.fill()
                    var seed:UInt32 = 41
                    func next(_ n:Int) -> Int { seed = seed &* 1664525 &+ 1013904223; return Int(seed>>10)%n }
                    // Short cut-pile ribs in staggered groups.
                    for i in 0..<64 {
                        var y = -next(90)
                        while y<512 {
                            let l = 40+next(90), v = CGFloat(next(100))/100*0.11
                            rgb(0.43+v,0.39+v,0.35+v).setFill()
                            CGRect(x:CGFloat(i)*8+1.5,y:CGFloat(y),width:5,height:CGFloat(l)-3).fill()
                            y += l
                        }
                    }
                }
            }
            m.roughness.contents = 1
        case .tftDesk:
            m.diffuse.contents = rgb(0.90,0.90,0.88)
            m.roughness.contents = 0.4
        case .tftChair:
            m.diffuse.contents = rgb(0.06,0.06,0.07)
        case .skylineBalcony:
            let balcony = mat == .skylineBalcony
            m.roughness.contents = 0.53
            m.metalness.contents = 0.09
            m.shaderModifiers = [.surface: """
            #pragma body
            float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
            float3 n = abs((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
            float horizontal = n.x>n.z ? p.z : p.x;
            float pitch = \(balcony ? "3.45" : "4.55");
            float2 cell = float2(horizontal/3.25,(p.y-2.2)/pitch);
            float2 uv = abs(fract(cell)-0.5);
            float2 aa = min(fwidth(cell),float2(0.18));
            float2 pane = 1.0-smoothstep(float2(0.47,0.36)-aa,float2(0.485,0.39)+aa,uv);
            float variation = fract(sin(dot(floor(cell),float2(16.34,74.79)))*851.3);
            float sky = smoothstep(0.0,90.0,p.y);
            float3 glass = mix(float3(0.046,0.086,0.128),float3(0.21,0.37,0.50),sky);
            glass *= 0.84+0.22*variation;
            float3 stone = \(balcony ? "float3(0.74,0.74,0.71)" : "float3(0.51,0.50,0.46)");
            float mask = pane.x*pane.y;
            if (\(balcony ? "true" : "false")) {
                mask *= 0.57+0.43*pane.y;
                stone *= 0.68+0.32*pane.x;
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
        case .leafLitter:
            tiled(mineralFinish(base:(139,112,82)),size:1.9)
            m.roughness.contents = 1
            m.normal.contents = nil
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
                    storefront("PRONTO emblem",aspect:1,keepCPU:true)?.draw(in:CGRect(x:112,y:750,width:256,height:256))
                    for (i,letter) in "PRONTO".enumerated() {
                        textImage(String(letter),width:200,height:190,background:nil,color:.white,weight:.bold)
                            .draw(in:CGRect(x:140,y:610-i*110,width:200,height:140))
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

    private static func packImage(_ cg: CGImage, width: Int, height: Int) -> NSImage {
        guard let device = textureDevice else {
            return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
        }
        _ = SCNMaterialProperty.bsInstallPackedUnwrap
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        if device.supportsFamily(.apple5) && max(width, height) >= 32 {
            // Flip vertically because ImageIO writes ASTC rows bottom-up while Metal expects top-down.
            guard let fctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                       space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
            }
            fctx.interpolationQuality = .high
            fctx.translateBy(x: 0, y: CGFloat(height))
            fctx.scaleBy(x: 1, y: -1)
            fctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard var current = fctx.makeImage() else {
                return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
            }
            let mipmapped = max(width, height) >= 128
            let options: [CFString: Any] = [
                kCGImagePropertyEncoder: kCGImagePropertyASTCEncoder,
                kCGImagePropertyASTCBlockSize: 0x44,
                kCGImageDestinationLossyCompressionQuality: 0.85
            ]
            var levels: [(Int, Int, Data)] = []
            var cw = width, ch = height
            while true {
                let out = NSMutableData()
                guard let dest = CGImageDestinationCreateWithData(out, "org.khronos.astc" as CFString, 1, nil) else { break }
                CGImageDestinationAddImage(dest, current, options as CFDictionary)
                guard CGImageDestinationFinalize(dest), out.length > 16 else { break }
                levels.append((cw, ch, (out as Data).dropFirst(16)))
                if !mipmapped || (cw <= 4 && ch <= 4) { break }
                cw = max(1, cw / 2)
                ch = max(1, ch / 2)
                guard let mctx = CGContext(data: nil, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: cw * 4,
                                           space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { break }
                mctx.interpolationQuality = .high
                mctx.draw(current, in: CGRect(x: 0, y: 0, width: cw, height: ch))
                guard let next = mctx.makeImage() else { break }
                current = next
            }
            if !levels.isEmpty {
                let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .astc_4x4_srgb, width: width, height: height, mipmapped: levels.count > 1)
                desc.mipmapLevelCount = levels.count
                desc.usage = .shaderRead
                desc.storageMode = .shared
                if let tex = device.makeTexture(descriptor: desc) {
                    for (level, (lw, lh, bytes)) in levels.enumerated() {
                        let across = (lw + 3) / 4
                        bytes.withUnsafeBytes { raw in
                            tex.replace(region: MTLRegionMake2D(0, 0, lw, lh), mipmapLevel: level, withBytes: raw.baseAddress!, bytesPerRow: across * 16)
                        }
                    }
                    return NSImage.bsPacked(tex, size: NSSize(width: width, height: height))
                }
            }
        }
        if let rctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
           let data = rctx.data {
            rctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: width, height: height, mipmapped: false)
            desc.usage = .shaderRead
            desc.storageMode = .shared
            if let tex = device.makeTexture(descriptor: desc) {
                tex.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
                return NSImage.bsPacked(tex, size: NSSize(width: width, height: height))
            }
        }
        return NSImage(cgImage: cg, size: NSSize(width: width, height: height))
    }

    private static func bitmap(width: Int, height: Int, keepCPU: Bool = false, draw: (CGRect) -> Void) -> NSImage {
        let bytesPerRow = width * 4
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        draw(CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        var hasher = SHA256()
        withUnsafeBytes(of: (Int32(width), Int32(height), UInt8(keepCPU ? 1 : 0))) { hasher.update(bufferPointer: $0) }
        hasher.update(bufferPointer: UnsafeRawBufferPointer(start: ctx.data!, count: bytesPerRow * height))
        let digest = Data(hasher.finalize())
        if let cached = bitmapCache[digest] { return cached }
        let cg = ctx.makeImage()!
        let image = keepCPU ? NSImage(cgImage: cg, size: NSSize(width: width, height: height))
                            : packImage(cg, width: width, height: height)
        bitmapCache[digest] = image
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
        let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let pixels = ctx.data!.assumingMemoryBound(to: UInt8.self)
        for i in field.indices {
            let chip = grain()
            let delta = concrete ? field[i]*0.63+chip*6 : field[i]+chip*17+chip*chip*chip*14
            let k = Int(delta.rounded())
            pixels[4*i] = UInt8(clamping:base.0+k)
            pixels[4*i+1] = UInt8(clamping:base.1+k)
            pixels[4*i+2] = UInt8(clamping:base.2+k)
            pixels[4*i+3] = 255
        }
        return packImage(ctx.makeImage()!, width: n, height: n)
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
        bitmap(width: 2048, height: 1024, keepCPU: true) { rect in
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
        let items = burger ? [("ハンバーガー","Hamburger"),("チェダーチーズ","Cheddar"),("ダブル","Double"),("てりやき","Teriyaki")] :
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

    private static func rinkaiTicketHeader(_ multi:Bool) -> NSImage {
        bitmap(width:900,height:440) { rect in
            let blue = multi ? rgb(0.08,0.10,0.15) : rgb(0.04,0.16,0.34)
            let side = multi ? rgb(0.19,0.22,0.27) : rgb(0.09,0.21,0.37)
            let ink = rgb(0.95,0.95,0.97)
            blue.setFill()
            rect.fill()
            side.setFill()
            CGRect(x:0,y:0,width:264,height:440).fill()
            rgb(1,1,1,0.09).setFill()
            CGRect(x:0,y:0,width:264,height:181).fill()
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.translateBy(x:31,y:multi ? 355 : 358)
            ctx.scaleBy(x:0.286,y:0.26)
            rinkaiOperatorMark(ctx,compact:true,ink:ink)
            ctx.restoreGState()
            signInk("りんかい線",45,329,101,19,ink,.semibold)
            signInk(multi ? "定期券・きっぷ" : "きっぷ・チャージ",296,329,multi ? 540 : 570,79,ink,.medium)
            if multi {
                signInk("Commuter Pass",297,269,343,39,ink)
                signInk("Tickets",298,214,157,37,ink)
            } else {
                signInk("Tickets, Charge",298,244,383,57,ink)
            }
            rgb(0.93,0.91,0.93).setFill()
            NSBezierPath(roundedRect:CGRect(x:781,y:221,width:92,height:61),xRadius:6,yRadius:6).fill()
            signInk("IC",801,230,53,33,rgb(0.70,0.35,0.46),.heavy)
            NSGradient(starting:rgb(0.97,0.89,0.96),ending:rgb(0.92,0.75,0.89))?.draw(in:CGRect(x:264,y:179,width:636,height:18),angle:0)
            signInk("防犯カメラ作動中",594,157,96,12,ink)
            signInk("Security System is in Operation",594,146,110,8,ink)
            rgb(0.02,0.03,0.06).setFill()
            NSBezierPath(roundedRect:CGRect(x:593,y:30,width:105,height:109),xRadius:6,yRadius:6).fill()
            for i in 0..<13 {
                for j in 0..<8 {
                    NSBezierPath(ovalIn:CGRect(x:31+i*13,y:34+j*13,width:5,height:5)).fill()
                }
            }
            if multi {
                rgb(0.31,0.34,0.39,0.89).setFill()
                CGRect(x:0,y:28,width:250,height:101).fill()
                signInk("チャージ",295,131,118,28,ink)
                signInk("Charge",296,100,67,21,ink)
                signInk("Suicaご購入",295,57,175,30,ink)
                signInk("Purchase Suica",296,30,144,18,ink)
                let mirror = NSBezierPath(roundedRect:CGRect(x:714,y:31,width:155,height:107),xRadius:8,yRadius:8)
                NSGradient(colors:[rgb(0.65,0.66,0.68),rgb(0.29,0.30,0.33),.white,rgb(0.38,0.39,0.41)])?.draw(in:mirror,angle:32)
                ink.setStroke()
                mirror.lineWidth = 4
                mirror.stroke()
            } else {
                signInk("车票  車票",296,105,240,55,ink)
                signInk("승차권",296,32,162,55,ink)
            }
        }
    }

    private static func rinkaiTicketScreen(_ multi:Bool) -> NSImage {
        bitmap(width:800,height:640) { rect in
            let ink = rgb(0.09,0.10,0.16), blue = rgb(0.07,0.24,0.84)
            let paper = rgb(0.86,0.88,0.95)
            paper.setFill()
            rect.fill()
            func key(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                let path = NSBezierPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),xRadius:5,yRadius:5)
                NSGradient(starting:color,ending:color.blended(withFraction:0.17,of:.white) ?? color)?.draw(in:path,angle:90)
            }
            ink.setFill()
            CGRect(x:0,y:592,width:800,height:48).fill()
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.translateBy(x:12,y:608)
            ctx.scaleBy(x:0.13,y:0.125)
            rinkaiOperatorMark(ctx,compact:true,ink:.white)
            ctx.restoreGState()
            signInk("りんかい線",18,596,49,9,.white)
            for (i,unit) in ["IC","10","50","100","500","1000","2000","5000","10000"].enumerated() {
                let coin = (1...4).contains(i)
                let x = CGFloat(i)*41+422
                let w:CGFloat = coin ? 28 : 38
                key(x,604,w,23,paper)
                signInk(unit,x+3,609,w-6,12,ink,.bold)
            }
            key(0,548,800,43,rgb(0.68,0.71,0.79))
            signInk("おとな  1人",46,561,92,17,ink)
            signInk("Language",257,562,84,19,ink)
            for (i,language) in ["日本語","English","简体中文","繁體中文","한국어"].enumerated() {
                let x = CGFloat(i)*84+376
                key(x,549,81,40,i==0 ? ink : paper)
                signInk(language,x+9,561,63,16,i==0 ? .white : ink)
            }
            signInk("ご希望のボタンを押してください",155,505,356,24,ink)
            let tabs = ["りんかい線","連絡きっぷ","大崎経由ＪＲ線","回数券","おトクなきっぷ",multi ? "Suica購入" : "往復券",multi ? "定期券" : "チャージ","払いもどし"]
            for (i,name) in tabs.enumerated() {
                let y = CGFloat(7-i)*68+4
                key(5,y,128,65,i==0 && !multi ? blue : i==7 ? rgb(1,0.65,0.15) : paper)
                signInk(name,12,y+30,min(114,CGFloat(name.count)*16),15,i==0 && !multi ? .white : ink)
            }
            if multi {
                let pink = rgb(0.83,0.10,0.42)
                for (i,name) in ["きっぷ","定期券","チャージ（入金）","りんかいSuicaの購入"].enumerated() {
                    let x = CGFloat(i%2)*307+150, y = CGFloat(1-i/2)*196+108
                    key(x,y,294,160,[blue,ink,pink,ink][i])
                    signInk(name,x+15,y+106,min(268,CGFloat(name.count)*29),27,.white,.medium)
                    if i==1 {
                        signInk("・新規     ・継続",x+21,y+68,138,18,.white)
                    } else if i==2 {
                        signInk("・残額表示    ・履歴印字",x+21,y+68,186,17,.white)
                    }
                    if i==3 {
                        signInk("・記名式Suicaカード",x+17,y+70,169,16,.white)
                        signInk("・無記名Suicaカード",x+17,y+47,169,16,.white)
                    }
                    key(x+188,y+18,84,44,rgb(0.42,0.8,0.94))
                    signInk(i==0 ? "きっぷ" : "IC",x+204,y+30,50,16,ink)
                }
            } else {
                let fares = [("新木場","280"),("東雲","210"),("東京テレポート","210"),("天王洲アイル","280"),
                             ("品川シーサイド","280"),("大井町","340"),("大崎","340")]
                for (i,fare) in fares.enumerated() {
                    let x = CGFloat(i%4)*158+154, y = CGFloat(1-i/4)*112+247
                    key(x,y,151,94,ink)
                    let badge = NSBezierPath(ovalIn:CGRect(x:x+9,y:y+60,width:26,height:26))
                    blue.setFill()
                    badge.fill()
                    rgb(0.51,0.92,1).setStroke()
                    badge.lineWidth = 2
                    badge.stroke()
                    signInk("R",x+19,y+74,7,9,.white,.bold)
                    signInk("0"+String(i<2 ? i+1 : i+2),x+15,y+64,15,9,.white,.bold)
                    signInk("りんかい線",x+44,y+65,86,15,.white)
                    let w = min(141,CGFloat(fare.0.count)*23)
                    signInk(fare.0,x+76-w/2,y+34,w,20,.white,.semibold)
                    signInk(fare.1,x+53,y+7,46,20,.white,.bold)
                }
                let transfers = [("目黒","500"),("渋谷","540"),("新宿","550"),("池袋","600")]
                for (i,transfer) in transfers.enumerated() {
                    let x = CGFloat(i)*158+154
                    key(x,138,151,94,ink)
                    signInk("大崎経由",x+40,202,72,18,.white)
                    signInk("ＪＲ線 "+transfer.0,x+27,175,97,16,.white,.medium)
                    signInk(transfer.1,x+52,145,49,21,.white,.bold)
                }
                key(154,24,151,94,ink)
                signInk("りんかい線",185,78,89,15,.white)
                signInk("１日乗車券",177,46,104,21,.white)
                key(628,24,151,94,ink)
                signInk("入場券",665,78,77,24,.white)
                signInk("210",679,42,49,21,.white,.bold)
            }
        }
    }

    private static func rinkaiShopDisplay(_ title:String) -> NSImage {
        let poster = title.hasSuffix("そば")
        let navy = rgb(0.053,0.15,0.28), red = rgb(0.62,0.08,0.075), cream = rgb(1,0.95,0.81)
        return bitmap(width:480,height:poster ? 580 : 320) { rect in
            func block(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                color.setFill()
                CGRect(x:x,y:y,width:w,height:h).fill()
            }
            func label(_ name:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
                let attr:[NSAttributedString.Key:Any] = [.font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:color]
                let text = name as NSString
                let bounds = text.size(withAttributes:attr)
                text.draw(at:CGPoint(x:x-bounds.width/2,y:y-bounds.height/2),withAttributes:attr)
            }
            if poster {
                let egg = title=="月見そば"
                let ink = egg ? navy : cream
                (egg ? cream : red).setFill()
                rect.fill()
                label("いろり庵きらく",240,524,27,ink)
                label(title,240,442,69,ink)
                func oval(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                    color.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x,y:y,width:w,height:h)).fill()
                }
                oval(43,44,394,277,navy)
                oval(39,78,402,262,.white)
                oval(54,91,372,234,rgb(0.34,0.16,0.06))
                for i in 0..<16 {
                    let angle = CGFloat(i)*0.39
                    oval(179+85*cos(angle),166+63*sin(angle),103,55,rgb(0.79,0.57,0.33))
                }
                if egg {
                    oval(146,144,186,129,.white)
                    oval(188,184,94,75,rgb(1,0.57,0.015))
                } else {
                    let count = title=="天ぷらそば" ? 3 : 1
                    for i in 0..<count {
                        block(137,155+CGFloat(i)*37,202,count==1 ? 106 : 33,rgb(0.96,0.66,0.19))
                    }
                }
                for i in 0..<12 {
                    oval(108+CGFloat((i*43)%87),218+CGFloat((i*31)%52),17,11,rgb(0.17,0.48,0.18))
                }
            } else {
                cream.setFill()
                rect.fill()
                block(0,246,480,74,red)
                label(title,240,283,38,.white)
                for (i,name) in ["かけそば","きつねそば","月見そば","天ぷらそば"].enumerated() {
                    let x = CGFloat(i%2)*234+11, y = CGFloat(i/2)*113+12
                    block(x,y,223,102,.white)
                    label(name,x+112,y+51,30,navy)
                }
            }
        }
    }

    private static func rinkaiDestination() -> NSImage {
        bitmap(width:800,height:228) { bounds in
            let bezel = NSBezierPath(roundedRect:bounds.insetBy(dx:2,dy:2),xRadius:60,yRadius:60)
            rgb(0.60,0.60,0.60).setFill()
            bounds.fill()
            NSGradient(starting:rgb(0.15,0.14,0.15),ending:rgb(0.035,0.035,0.035))?.draw(in:bezel,angle:90)
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            NSBezierPath(roundedRect:bounds.insetBy(dx:9,dy:10),xRadius:51,yRadius:51).addClip()
            NSGradient(starting:rgb(0.26,0.26,0.28),ending:rgb(0.10,0.10,0.09))?.draw(in:bounds,angle:8)
            NSGradient(starting:rgb(0.07,0.06,0.06,0.9),ending:rgb(0.07,0.06,0.06,0))?.draw(
                from:CGPoint(x:0,y:218),to:CGPoint(x:0,y:156),options:[])
            ctx.restoreGState()
            let matrix = CGRect(x:84,y:36,width:632,height:160)
            let pitch = matrix.width/128
            NSGradient(starting:rgb(0.18,0.17,0.15),ending:rgb(0.10,0.09,0.07))?.draw(in:matrix,angle:0)
            var lit = Set<Int>()
            func glyph(_ x:Int,_ y:Int,_ width:Int,_ rows:[Int]) {
                for (row,bits) in rows.enumerated() {
                    for col in 0..<width where bits & (1 << (width-1-col)) != 0 {
                        lit.insert((y+row)*128+x+col)
                    }
                }
            }
            glyph(16,1,24,[
                0x060000,0x06003c,0x7fe7f8,0x7fe7c0,0x108600,0x198600,0x090600,0xfff7fc,
                0xfff7fc,0x060630,0x060630,0x7fe630,0x7fe630,0x0e0630,0x0f0630,0x1f8630,
                0x3fc630,0x76e630,0xe66430,0xc60c30,0x060c30,0x061830,0x061030])
            glyph(52,1,24,[
                0x001800,0x001800,0x001800,0x001800,0x3ffffc,0x3ffffc,0x001800,0x003c00,
                0x003c00,0x007e00,0x007e00,0x00db00,0x00db00,0x019980,0x0399c0,0x0718e0,
                0x0e1870,0x3c183c,0x38181c,0x30180c,0x001800,0x001800,0x001800])
            glyph(88,1,24,[
                0x061ff8,0x061ff8,0x061818,0x061818,0x061ff8,0x061ff8,0x3f9818,0x3f9818,
                0x061ff8,0x061ff8,0x060000,0x067fff,0x061800,0x061ffe,0x063ffe,0x07b336,
                0x3f6736,0x3cce76,0x319ce6,0x0079c6,0x00e386,0x00073e,0x001c3c])
            glyph(28,25,5,[15,16,16,30,16,16,16])
            glyph(34,25,5,[0,0,14,17,17,17,14])
            glyph(40,25,5,[0,0,30,17,16,16,16])
            glyph(52,25,5,[15,16,16,14,1,1,30])
            glyph(58,25,5,[16,16,30,17,17,17,17])
            for x in [64,85] { glyph(x,25,3,[2,0,6,2,2,2,7]) }
            glyph(68,25,5,[0,0,30,17,17,17,17])
            glyph(74,25,5,[0,0,0,0,31])
            glyph(80,25,4,[8,8,9,10,12,10,9])
            glyph(89,25,5,[16,16,30,17,17,17,30])
            glyph(95,25,5,[0,0,14,1,15,17,15])
            func cell(_ i:Int) -> CGRect {
                CGRect(x:matrix.minX+pitch*CGFloat(i%128),y:matrix.maxY-5*CGFloat(1+i/128),width:pitch,height:5)
            }
            rgb(0.06,0.055,0.045).setFill()
            for x in stride(from:16,to:128,by:16) {
                CGRect(x:matrix.minX+CGFloat(x)*pitch-1,y:matrix.minY,width:2,height:matrix.height).fill()
            }
            CGRect(x:matrix.minX,y:matrix.midY-1,width:matrix.width,height:2).fill()
            for i in 0..<4096 {
                let level = 0.32-0.105*CGFloat(i%128)/127
                rgb(level,level-0.012,level-0.04).setFill()
                NSBezierPath(ovalIn:cell(i).insetBy(dx:i%16==0 || i%16==15 ? 0.55 : 0.25,dy:0.25)).fill()
            }
            let glow = CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                                  colors:[rgb(1,0.28,0.2,0.24).cgColor,rgb(1,0.28,0.2,0).cgColor] as CFArray,
                                  locations:[0,1])!
            ctx.saveGState()
            ctx.clip(to:matrix)
            let active = lit.sorted()
            for i in active where i < 25*128 {
                let dot = cell(i)
                let center = CGPoint(x:dot.midX,y:dot.midY)
                ctx.drawRadialGradient(glow,startCenter:center,startRadius:0,endCenter:center,endRadius:9,options:[])
            }
            for i in active {
                let dot = cell(i)
                let red = i<25*128
                (red ? rgb(0.94,0.39,0.30) : rgb(0.46,0.49,0.18)).setFill()
                NSBezierPath(ovalIn:dot.insetBy(dx:0.51,dy:0.51)).fill()
                (red ? rgb(1,0.93,0.83) : rgb(0.88,0.94,0.50)).setFill()
                NSBezierPath(ovalIn:dot.insetBy(dx:1.45,dy:1.45)).fill()
            }
            ctx.restoreGState()
        }
    }

    private static let entranceName = "国際展示場駅  Kokusai-tenjijo Station"

    private static func entranceOutlines() -> [NSBezierPath] {
        let train = NSBezierPath(roundedRect:CGRect(x:122,y:39,width:75,height:84),xRadius:14,yRadius:14)
        train.append(NSBezierPath(roundedRect:CGRect(x:130,y:77,width:59,height:30),xRadius:4,yRadius:4))
        train.append(NSBezierPath(rect:CGRect(x:145,y:111,width:29,height:5)))
        for x in [131,173] { train.append(NSBezierPath(ovalIn:CGRect(x:x,y:53,width:10,height:10))) }
        let rails = NSBezierPath()
        rails.move(to:CGPoint(x:136,y:39))
        for (x,y) in [(114,14),(127,14),(140,30),(178,30),(191,14),(204,14),(182,39)] {
            rails.line(to:CGPoint(x:x,y:y))
        }
        rails.close()
        var paths = [train,rails]
        func text(_ value:String,_ frame:CGRect,_ weight:NSFont.Weight) {
            let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:100,weight:weight)]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string:value,attributes:attrs))
            let box = CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
                for i in 0..<CTRunGetGlyphCount(run) {
                    var glyph:CGGlyph = 0
                    var origin = CGPoint.zero
                    CTRunGetGlyphs(run,CFRange(location:i,length:1),&glyph)
                    CTRunGetPositions(run,CFRange(location:i,length:1),&origin)
                    var transform = CGAffineTransform(translationX:frame.minX,y:frame.minY)
                        .scaledBy(x:frame.width/box.width,y:frame.height/box.height)
                        .translatedBy(x:origin.x-box.minX,y:origin.y-box.minY)
                    if let path = CTFontCreatePathForGlyph(font,glyph,&transform) {
                        paths.append(NSBezierPath(cgPath:path))
                    }
                }
            }
        }
        text("国際展示場駅",CGRect(x:233,y:60,width:427,height:62),.bold)
        text("Kokusai-tenjijo Station",CGRect(x:233,y:5,width:438,height:40),.semibold)
        return paths
    }

    private static func entranceLetters(_ sign:Sign,_ mesh:MeshBuilder) {
        let scale = sign.width/792
        func point(_ p:CGPoint,_ depth:Float) -> V3 {
            sign.pos+V3((Float(p.x)-396)*scale,(Float(p.y)-62)*scale,depth)
        }
        let depth:Float = 0.08
        for path in entranceOutlines() {
            let outline = NSBezierPath(cgPath:path.cgPath.flattened(threshold:0.14))
            var start = CGPoint.zero, last = CGPoint.zero
            var edges = [(CGPoint,CGPoint)]()
            var points = [CGPoint](repeating:.zero,count:3)
            for i in 0..<outline.elementCount {
                let kind = outline.element(at:i,associatedPoints:&points)
                var p = points[0]
                if kind == .moveTo { start = p; last = p; continue }
                if kind == .closePath { p = start }
                if last != p {
                    mesh.quad(point(last,0),point(p,0),point(p,depth),point(last,depth))
                    if last.y != p.y { edges.append(last.y < p.y ? (last,p) : (p,last)) }
                }
                last = p
            }
            // Pair contour crossings in each horizontal band so the counters remain open.
            let levels = Set(edges.flatMap { [$0.0.y,$0.1.y] }).sorted()
            for (low,high) in zip(levels,levels.dropFirst()) {
                let middle = (low+high)/2
                var spans = [(CGPoint,CGPoint)]()
                for (a,b) in edges where a.y < middle && middle < b.y {
                    let slope = (b.x-a.x)/(b.y-a.y)
                    spans.append((CGPoint(x:a.x+slope*(low-a.y),y:low),CGPoint(x:a.x+slope*(high-a.y),y:high)))
                }
                spans.sort { $0.0.x+$0.1.x < $1.0.x+$1.1.x }
                for i in stride(from:0,to:spans.count-1,by:2) {
                    let l = spans[i], r = spans[i+1]
                    mesh.quad(point(l.0,depth),point(r.0,depth),point(r.1,depth),point(l.1,depth))
                }
            }
        }
    }

    private static func signInk(_ text:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,
                                _ color:NSColor,_ weight:NSFont.Weight = .regular,font:NSFont? = nil) {
        let attrs:[NSAttributedString.Key:Any] = [.font:font ?? NSFont.systemFont(ofSize:100,weight:weight),.foregroundColor:color]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attrs))
        let bounds = CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
        guard !bounds.isEmpty, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x:x,y:y)
        ctx.scaleBy(x:w/bounds.width,y:h/bounds.height)
        ctx.textPosition = CGPoint(x:-bounds.minX,y:-bounds.minY)
        CTLineDraw(line,ctx)
        ctx.restoreGState()
    }

    private static let logoDirectories:[URL] = {
        let env = ProcessInfo.processInfo.environment
        guard env["BIGSIGHT_PROCEDURAL_LOGOS"] != "1" else { return [] }
        var roots:[URL] = []
        if let path = env["BIGSIGHT_LOGOS_DIR"], !path.isEmpty {
            roots.append(URL(fileURLWithPath:path,isDirectory:true))
        }
        if let bundle = Bundle.main.resourceURL { roots.append(bundle.appendingPathComponent("Logos")) }
        for path in ["Shared/Resources/Logos","BigSight/Shared/Resources/Logos",
                     "../BigSight/Shared/Resources/Logos","snapshot/Resources/Logos"] {
            roots.append(URL(fileURLWithPath:path,isDirectory:true))
        }
        return roots
    }()

    private static func localLogo(_ key:String) -> CGImage? {
        for root in logoDirectories {
            let url = root.appendingPathComponent(key+".png")
            guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
                  CGImageSourceGetType(source) as String? == "public.png",
                  let image = CGImageSourceCreateImageAtIndex(source,0,nil),
                  CGImageSourceGetStatusAtIndex(source,0) == .statusComplete else { continue }
            return image
        }
        return nil
    }

    private static func drawLogo(_ image:CGImage, in bounds:CGRect, context:CGContext, tint:NSColor? = nil) {
        let scale = min(bounds.width/CGFloat(image.width),bounds.height/CGFloat(image.height))
        let w = CGFloat(image.width)*scale, h = CGFloat(image.height)*scale
        let rect = CGRect(x:bounds.midX-w/2,y:bounds.midY-h/2,width:w,height:h)
        context.saveGState()
        context.interpolationQuality = .high
        if let tint {
            context.clip(to:rect,mask:image)
            context.setFillColor(tint.cgColor)
            context.fill(rect)
        } else {
            context.draw(image,in:rect)
        }
        context.restoreGState()
    }

    private static let storefrontKeys:[String:String] = [
        "FamilyMart":"familymart","7-Eleven":"seven-eleven","7-Eleven pier":"seven-eleven",
        "LAWSON":"lawson","DOUTOR COFFEE":"doutor","PRONTO":"pronto","PRONTO emblem":"pronto",
        "TULLY’S COFFEE":"tullys","STARBUCKS":"starbucks","Tokyo Bay Kitchen":"tokyo-bay-kitchen",
        "Tsukiji Shokudo Genchan":"genchan","Royal Cafeteria":"royal-cafeteria",
        "C&C Dining":"cc-dining","カレーショップ C&C Dining":"cc-dining",
        "生蕎麦  いろり庵きらく":"irorian-kiraku","Hibiya Matsumotoro":"matsumotoro",
        "アルポルト  Al Porto":"al-porto","LE PARC":"le-parc","香港飲茶楼 ル・パルク  Le Parc":"le-parc",
        "CoCo壱番屋":"coco-ichibanya","すき家":"sukiya","鮒忠":"funachu","翠苑":"suien",
        "ニルワナム":"nirvanam","TFT内郵便局":"jp-post","Can★Do":"cando",
        "South Bento Stand   お弁当":"south-bento-stand","FOOD SQUARE   フードスクエアー":"food-square",
        "うどんとおむすび大吉   Daikichi":"daikichi","カフェテリアマーメイド   Cafeteria Mermaid":"mermaid"
    ]

    private static func rinkaiOperatorMark(_ ctx:CGContext,compact:Bool,ink:NSColor) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        if !compact {
            let spans:[(CGFloat,CGFloat,CGFloat,CGFloat,Int)] = [(168,46,0,66,7),(227,61,2,66,8),(298,61,3,65,8),(368,64,3,59,6),(434,64,0,71,9)]
            for (letter,(x,w,y,h,weight)) in zip("りんかい線",spans) {
                signInk(String(letter),x*1.32,3+y*1.30,w*1.32,h*1.30,ink,font:NSFont(name:"HiraginoSans-W\(weight)",size:100))
            }
        }
        if let mark = localLogo("twr-rinkai") {
            let bounds = compact ? CGRect(x:2,y:2,width:444,height:220) : CGRect(x:2,y:91,width:440,height:182)
            drawLogo(mark,in:bounds,context:ctx,tint:ink)
            return
        }
        ctx.translateBy(x:2,y:compact ? 222 : 273)
        ctx.scaleBy(x:compact ? 1.335 : 1.32,y:compact ? -1.59 : -1.30)
        ink.setFill()
        let path = NSBezierPath()
        path.move(to:CGPoint(x:54,y:21))
        for (x,y) in [(60,1),(149,1),(149,51),(169,1),(191,1),(191,51),(211,1),(247,1)] {
            path.line(to:CGPoint(x:x,y:y))
        }
        path.curve(to:CGPoint(x:248,y:40),controlPoint1:CGPoint(x:274,y:1),controlPoint2:CGPoint(x:270,y:33))
        for (x,y) in [(257,67),(237,69),(226,34),(236,34)] {
            path.line(to:CGPoint(x:x,y:y))
        }
        path.curve(to:CGPoint(x:240,y:17),controlPoint1:CGPoint(x:248,y:34),controlPoint2:CGPoint(x:251,y:17))
        for (x,y) in [(227,17),(203,75),(176,78),(176,29),(155,78),(129,81),(129,21),(106,21),(92,82),(68,84),(83,21)] {
            path.line(to:CGPoint(x:x,y:y))
        }
        path.close()
        path.move(to:CGPoint(x:14,y:103))
        path.line(to:CGPoint(x:20,y:84))
        path.line(to:CGPoint(x:275,y:64))
        path.curve(to:CGPoint(x:277,y:19),controlPoint1:CGPoint(x:326,y:60),controlPoint2:CGPoint(x:318,y:28))
        path.curve(to:CGPoint(x:273,y:74),controlPoint1:CGPoint(x:330,y:27),controlPoint2:CGPoint(x:331,y:68))
        path.close()
        path.move(to:CGPoint(x:0,y:139))
        path.line(to:CGPoint(x:9,y:116))
        path.line(to:CGPoint(x:278,y:80))
        path.curve(to:CGPoint(x:277,y:19),controlPoint1:CGPoint(x:341,y:70),controlPoint2:CGPoint(x:337,y:34))
        path.curve(to:CGPoint(x:280,y:90),controlPoint1:CGPoint(x:348,y:32),controlPoint2:CGPoint(x:353,y:77))
        path.close()
        path.fill()
    }

    private static func rinkaiStopNotice(top:Bool) -> NSImage {
        bitmap(width:896,height:top ? 552 : 180) { rect in
            let red = rgb(0.68,0.105,0.06), yellow = rgb(1,0.84,0.065)
            NSColor.white.setFill()
            rect.fill()
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.scaleBy(x:2,y:2)
            red.setStroke()
            for x in stride(from:-216,through:448,by:36) {
                let stripe = NSBezierPath()
                stripe.move(to:CGPoint(x:x,y:0))
                stripe.line(to:CGPoint(x:x+207,y:276))
                stripe.lineWidth = 17
                stripe.stroke()
            }
            func badge(_ x:CGFloat,_ y:CGFloat,_ size:CGFloat) {
                ctx.saveGState()
                ctx.translateBy(x:x,y:y)
                ctx.scaleBy(x:size,y:size)
                red.setFill()
                CGRect(x:0,y:0,width:64,height:64).fill()
                signInk("STOP",5,41,54,17,.white,.heavy)
                NSColor.white.setFill()
                NSBezierPath(roundedRect:CGRect(x:7,y:9,width:23,height:26),xRadius:4,yRadius:4).fill()
                for u in [10,23] { CGRect(x:u,y:5,width:4,height:5).fill() }
                red.setFill()
                CGRect(x:10,y:18,width:17,height:11).fill()
                for u in [11,22] { NSBezierPath(ovalIn:CGRect(x:u,y:11,width:4,height:4)).fill() }
                NSColor.white.setFill()
                for (i,h) in [12,29,18,16,14].enumerated() {
                    NSBezierPath(roundedRect:CGRect(x:35+i*5,y:7,width:5,height:h),xRadius:2,yRadius:2).fill()
                }
                CGRect(x:40,y:5,width:18,height:12).fill()
                ctx.restoreGState()
            }
            if top {
                NSColor.white.setFill()
                CGRect(x:26,y:54,width:188,height:175).fill()
                badge(35,96,1.3)
                yellow.setFill()
                CGRect(x:122,y:60,width:86,height:163).fill()
                CGRect(x:252,y:54,width:165,height:175).fill()
                signInk("→",140,143,53,39,.black,.heavy)
                signInk("非常停止",129,105,72,21,.black,.bold)
                signInk("ボタン",138,78,54,20,.black,.bold)
                red.setFill()
                CGRect(x:261,y:180,width:99,height:38).fill()
                signInk("STOP",268,186,85,25,.white,.heavy)
                signInk("→",269,108,47,43,.black,.heavy)
                signInk("非常停止ボタン",262,67,141,22,.black,.bold)
                let ring = NSBezierPath(ovalIn:CGRect(x:325,y:95,width:76,height:76))
                NSGradient(starting:rgb(0.96,0.93,0.86),ending:rgb(0.15,0.13,0.1))?.draw(in:ring,angle:90)
                NSGradient(starting:red,ending:rgb(0.23,0.04,0.015))?.draw(in:NSBezierPath(ovalIn:CGRect(x:331,y:101,width:64,height:64)),angle:90)
            } else {
                NSColor.white.setFill()
                CGRect(x:130,y:6,width:287,height:73).fill()
                badge(134,11,1)
                yellow.setFill()
                CGRect(x:202,y:11,width:210,height:64).fill()
                signInk("非常停止ボタン",215,49,109,16,.black,.bold)
                signInk("Emergency Train Stop Button",210,33,123,11,.black,.medium)
                signInk("紧急停车按钮   비상 정지 버튼",221,17,103,10,.black,.medium)
                let arrow = NSBezierPath()
                arrow.move(to:CGPoint(x:372,y:18))
                arrow.line(to:CGPoint(x:372,y:63))
                arrow.move(to:CGPoint(x:351,y:40))
                arrow.line(to:CGPoint(x:372,y:64))
                arrow.line(to:CGPoint(x:393,y:40))
                arrow.lineWidth = 8
                NSColor.black.setStroke()
                arrow.stroke()
            }
        }
    }

    private static func rinkaiDoorDecal() {
        let ink = rgb(0.09,0.11,0.10), green = rgb(0.02,0.26,0.12)
        let paper = NSBezierPath(roundedRect:CGRect(x:72,y:421,width:164,height:134),xRadius:7,yRadius:7)
        rgb(0.80,0.82,0.79).setFill()
        paper.fill()
        rgb(0.55,0.57,0.55).setStroke()
        paper.lineWidth = 2
        paper.stroke()
        signInk("かけこみ乗車はキケンです",84,533,140,10,ink,.bold)
        ink.setStroke()
        for x:CGFloat in [112,154] {
            let leaf = NSBezierPath(roundedRect:CGRect(x:x,y:438,width:42,height:86),xRadius:5,yRadius:5)
            leaf.lineWidth = 3
            leaf.stroke()
            let pane = NSBezierPath(roundedRect:CGRect(x:x+9,y:487,width:24,height:28),xRadius:5,yRadius:5)
            pane.lineWidth = 2
            pane.stroke()
        }
        for d:CGFloat in [-1,1] {
            let arrow = NSBezierPath()
            arrow.move(to:CGPoint(x:154+d*14,y:471))
            for (x,y) in [(26,480),(26,475),(39,475),(39,467),(26,467),(26,462)] {
                arrow.line(to:CGPoint(x:154+d*CGFloat(x),y:CGFloat(y)))
            }
            arrow.close()
            rgb(0.67,0.06,0.07).setFill()
            arrow.fill()
        }
        green.setFill()
        NSBezierPath(ovalIn:CGRect(x:145,y:499,width:15,height:15)).fill()
        let runner = NSBezierPath()
        runner.lineCapStyle = .round
        runner.lineJoinStyle = .round
        runner.move(to:CGPoint(x:125,y:487))
        runner.line(to:CGPoint(x:137,y:494))
        runner.line(to:CGPoint(x:165,y:490))
        runner.line(to:CGPoint(x:177,y:498))
        runner.move(to:CGPoint(x:150,y:492))
        runner.line(to:CGPoint(x:142,y:473))
        runner.line(to:CGPoint(x:130,y:460))
        runner.line(to:CGPoint(x:119,y:460))
        runner.move(to:CGPoint(x:142,y:473))
        runner.line(to:CGPoint(x:161,y:462))
        runner.line(to:CGPoint(x:172,y:446))
        green.setStroke()
        runner.lineWidth = 8
        runner.stroke()
    }

    private static func rinkaiDoorNotice(_ s:Sign) -> NSImage {
        let fields = s.text.components(separatedBy:" - ")
        let car = fields[0], door = fields[1]
        let height = Int(((s.height ?? 0)*1000).rounded())
        return bitmap(width:632,height:height*2) { rect in
            let ink = rgb(0.12,0.12,0.14), red = rgb(0.63,0.09,0.14)
            let blue = s.pos.z < -545.25
            let stripe = blue ? rgb(0.10,0.16,0.38) : rgb(0.02,0.57,0.45)
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.scaleBy(x:2,y:2)
            ctx.translateBy(x:0,y:CGFloat(height-550))
            func plate(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                color.setFill()
                NSBezierPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),xRadius:7,yRadius:7).fill()
            }
            ctx.saveGState()
            let header = NSBezierPath(roundedRect:CGRect(x:0,y:370,width:316,height:180),xRadius:8,yRadius:8)
            header.addClip()
            NSColor.white.setFill()
            header.fill()
            for (x,color) in [(CGFloat(250),blue ? rgb(0.24,0.65,0.81) : rgb(0.55,0.87,0.71)),(268,stripe)] {
                let curve = NSBezierPath()
                curve.move(to:CGPoint(x:x,y:370))
                curve.curve(to:CGPoint(x:x,y:550),controlPoint1:CGPoint(x:x+33,y:422),controlPoint2:CGPoint(x:x+33,y:498))
                curve.line(to:CGPoint(x:316,y:550))
                curve.line(to:CGPoint(x:316,y:370))
                color.setFill()
                curve.fill()
            }
            ctx.restoreGState()
            signInk(car,car=="10" ? 14 : 29,457,car=="10" ? 81 : 45,67,ink)
            let suffix:CGFloat = car=="10" ? 105 : 91
            signInk("号",suffix,480,19,19,ink,.semibold)
            signInk("車",suffix,458,19,19,ink,.semibold)
            signInk(door,139,457,34,53,ink)
            signInk("番ドア",196,458,61,19,ink,.medium)
            signInk("Car No. "+car,17,423,car=="10" ? 127 : 114,20,ink)
            signInk("Door No. "+door,car=="10" ? 152 : 140,423,car=="10" ? 98 : 102,17,ink)
            let route = NSBezierPath()
            route.move(to:CGPoint(x:15,y:395))
            route.line(to:CGPoint(x:244,y:395))
            route.line(to:CGPoint(x:251,y:402))
            route.line(to:CGPoint(x:244,y:409))
            route.line(to:CGPoint(x:15,y:409))
            stripe.setFill()
            route.fill()
            for i in 0..<10 {
                let x = 26+CGFloat(i)*23
                let number = String(blue ? i+1 : 10-i)
                let w:CGFloat = number=="10" ? 12 : 6
                signInk(number,x-w/2,398,w,8,.white,.medium)
                if number==car {
                    let pointer = NSBezierPath()
                    pointer.move(to:CGPoint(x:x-5,y:381))
                    pointer.line(to:CGPoint(x:x,y:391))
                    pointer.line(to:CGPoint(x:x+5,y:381))
                    red.setFill()
                    pointer.fill()
                }
            }
            if height != 550 {
                if car=="10" {
                    plate(0,232,316,124,rgb(0.74,0.08,0.27))
                    for (x,y,r): (CGFloat,CGFloat,CGFloat) in [(52,285,15),(79,340,7),(238,277,8),(274,322,12),(132,338,4)] {
                        let star = NSBezierPath()
                        for i in 0..<10 {
                            let angle = CGFloat(i)*CGFloat.pi/5
                            star.move(to:CGPoint(x:x,y:y))
                            star.line(to:CGPoint(x:x+r*cos(angle),y:y+r*sin(angle)))
                        }
                        rgb(1,0.84,0.9,0.35).setStroke()
                        star.stroke()
                    }
                    signInk("女性専用車",67,298,182,32,.white,.bold)
                    signInk("Women-Only Car",94,277,128,13,.white)
                    NSColor.white.setFill()
                    CGRect(x:42,y:252,width:232,height:18).fill()
                    signInk("指定時間帯のみ",94,256,128,10,ink)
                } else if car=="9" {
                    let color = rgb(0.18,0.49,0.66)
                    plate(0,260,316,96,color)
                    plate(4,264,308,88,.white)
                    signInk("弱",77,303,36,39,ink,.bold)
                    signInk("冷房車",118,303,123,39,color,.bold)
                    signInk("Moderate air-conditioning",48,274,220,17,ink)
                }
                if (door=="1" && car != "1") || (door=="4" && car != "10") {
                    let y:CGFloat = car=="10" ? 132 : (car=="9" ? 160 : 268)
                    let green = rgb(0.37,0.58,0.24)
                    plate(0,y,316,88,green)
                    NSColor.white.setFill()
                    CGRect(x:3,y:y+3,width:310,height:32).fill()
                    signInk("優先席",34,y+39,123,36,.white,.bold)
                    signInk("Priority Seat",169,y+41,113,18,.white)
                    for i in 0..<5 {
                        let x = CGFloat(101+i*27)
                        ink.setFill()
                        NSBezierPath(ovalIn:CGRect(x:x,y:y+24,width:6,height:6)).fill()
                        let seat = NSBezierPath()
                        seat.move(to:CGPoint(x:x+2,y:y+22))
                        if i==1 { seat.line(to:CGPoint(x:x+8,y:y+20)) }
                        if i==2 { seat.line(to:CGPoint(x:x+3,y:y+17)) }
                        if i==3 { seat.line(to:CGPoint(x:x+6,y:y+18)) }
                        seat.line(to:CGPoint(x:x+5,y:y+14))
                        seat.line(to:CGPoint(x:x+13,y:y+14))
                        seat.line(to:CGPoint(x:x+15,y:y+6))
                        seat.lineWidth = 4
                        ink.setStroke()
                        seat.stroke()
                    }
                    if car=="1" || car=="10" {
                        let navy = rgb(0.13,0.18,0.40)
                        let bottom = y-103
                        plate(0,bottom,91,91,navy)
                        plate(106,bottom,91,91,navy)
                        ctx.translateBy(x:0,y:bottom)
                        NSColor.white.setFill()
                        NSColor.white.setStroke()
                        func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) {
                            NSBezierPath(ovalIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r)).fill()
                        }
                        func line(_ points:[CGPoint],_ width:CGFloat) {
                            let path = NSBezierPath()
                            path.move(to:points[0])
                            for p in points.dropFirst() { path.line(to:p) }
                            path.lineWidth = width
                            path.lineCapStyle = .round
                            path.stroke()
                        }
                        dot(35,73,7)
                        let wheel = NSBezierPath()
                        wheel.appendArc(withCenter:CGPoint(x:34,y:31),radius:21,startAngle:103,endAngle:350)
                        wheel.lineWidth = 5
                        wheel.stroke()
                        line([CGPoint(x:35,y:62),CGPoint(x:39,y:40),CGPoint(x:59,y:40),CGPoint(x:68,y:20),CGPoint(x:77,y:24)],6)
                        line([CGPoint(x:38,y:51),CGPoint(x:54,y:51)],5)
                        dot(166,74,7)
                        line([CGPoint(x:164,y:61),CGPoint(x:164,y:41)],13)
                        line([CGPoint(x:153,y:12),CGPoint(x:164,y:42),CGPoint(x:175,y:12)],7)
                        line([CGPoint(x:165,y:61),CGPoint(x:149,y:46),CGPoint(x:138,y:21),CGPoint(x:121,y:21)],5)
                        dot(129,42,5)
                        dot(119,14,5)
                        dot(140,14,5)
                        CGRect(x:119,y:25,width:23,height:10).fill()
                    }
                }
                return
            }
            plate(0,0,316,365,.white)
            let captions = [["ホームドアから","身を乗り出さない","でください"],["ホームドアに物を","立てかけないで","ください"],
                            ["かけ込み乗車は","おやめください"],["線路内立入禁止"]]
            let english = [["Do not lean over the","platform doors."],["Do not lean objects","on the platform doors."],
                           ["Do not rush to board","the train."],["Stay off the tracks."]]
            for i in 0..<4 {
                let x = CGFloat(86+140*(i%2)), y = CGFloat(309-187*(i/2))
                func stroke(_ width:CGFloat,_ points:CGPoint...) {
                    let path = NSBezierPath()
                    path.move(to:points[0])
                    for point in points.dropFirst() { path.line(to:point) }
                    path.lineWidth = width
                    path.lineCapStyle = .round
                    path.lineJoinStyle = .round
                    ink.setStroke()
                    path.stroke()
                }
                func p(_ a:CGFloat,_ b:CGFloat) -> CGPoint { CGPoint(x:x+a,y:y+b) }
                if i<2 {
                    stroke(3,p(-38,7),p(38,7))
                    for dx:CGFloat in [-30,30] { stroke(3,p(dx,7),p(dx,-30)) }
                }
                if i==1 {
                    for dx:CGFloat in [-6,6] { stroke(6,p(dx-10,-31),p(dx+10,31)) }
                } else {
                    let dx:CGFloat = i==3 ? 0 : 10
                    ink.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x+dx-6,y:y+20,width:12,height:12)).fill()
                    stroke(13,p(dx-3,13),p(-5,-5))
                    if i==2 {
                        stroke(6,p(-28,-4),p(-13,-12),p(-5,-5),p(9,-13),p(4,-29))
                        stroke(5,p(-18,12),p(-6,17),p(19,4))
                    } else {
                        stroke(6,p(-12,-29),p(-5,-5),p(4,-29))
                        stroke(5,p(-16,i==0 ? 9 : -5),p(-9,14),p(7,13),p(i==0 ? 22 : 12,i==0 ? 7 : -5))
                    }
                }
                let ring = NSBezierPath(ovalIn:CGRect(x:x-43,y:y-43,width:86,height:86))
                ring.move(to:p(-30,30))
                ring.line(to:p(30,-30))
                ring.lineWidth = 7
                red.setStroke()
                ring.stroke()
                var baseline = y-67
                for line in captions[i] {
                    signInk(line,x-56,baseline,CGFloat(line.count)*13,12,ink,.bold)
                    baseline -= 16
                }
                for line in english[i] {
                    signInk(line,x-56,baseline,CGFloat(line.count)*5,9,ink)
                    baseline -= 12
                }
            }
        }
    }

    private static func rinkaiMural(_ sparks:Bool) -> NSImage {
        bitmap(width:1000,height:1760) { rect in
            let red = rgb(0.58,0.17,0.14), amber = rgb(0.88,0.55,0.13)
            let ivory = rgb(0.93,0.85,0.64), navy = rgb(0.12,0.15,0.26), jade = rgb(0.08,0.38,0.33)
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.translateBy(x:0,y:rect.height)
            ctx.scaleBy(x:2,y:-2)
            red.setFill()
            CGRect(x:0,y:0,width:500,height:880).fill()
            func line(_ color:NSColor,_ thickness:CGFloat,_ points:CGPoint...) {
                let path = NSBezierPath()
                path.move(to:points[0])
                for pt in points.dropFirst() { path.line(to:pt) }
                if thickness == 0 {
                    path.close()
                    color.setFill()
                    path.fill()
                } else {
                    path.lineWidth = thickness
                    color.setStroke()
                    path.stroke()
                }
            }
            func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:NSColor) {
                color.setFill()
                NSBezierPath(ovalIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
            }
            func arc(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ from:CGFloat,_ to:CGFloat,_ color:NSColor) {
                let path = NSBezierPath()
                path.appendArc(withCenter:CGPoint(x:x,y:y),radius:radius,startAngle:from,endAngle:to)
                path.lineWidth = 11
                color.setStroke()
                path.stroke()
            }
            func p(_ x:CGFloat,_ y:CGFloat) -> CGPoint { CGPoint(x:x,y:y) }
            ctx.translateBy(x:0,y:81.5)
            if sparks {
                line(navy,0,p(16,83),p(147,146),p(212,231))
                line(amber,0,p(157,27),p(207,41),p(186,105))
                line(jade,0,p(180,31),p(212,38),p(192,79))
                line(ivory,0,p(275,16),p(359,60),p(298,68))
                line(red,4,p(291,74),p(319,37))
                dot(91,58,10,ivory)
                dot(417,181,16,jade)
                line(navy,0,p(409,68),p(451,76),p(443,104),p(400,98))
                line(amber,0,p(173,277),p(255,100),p(282,108))
                line(ivory,0,p(179,272),p(340,117),p(328,157),p(480,113),p(304,185),p(309,164))
                line(amber,15,p(18,148),p(75,226),p(91,215),p(139,263))
                line(ivory,6,p(25,144),p(80,222),p(96,210),p(145,260))
                line(ivory,0,p(226,284),p(369,148),p(415,196))
                arc(275,264,126,-55,0,jade)
                arc(290,267,99,-61,1,amber)
                line(jade,6,p(275,235),p(329,252))
                dot(166,140,41,ivory)
                line(jade,10,p(180,103),p(156,179))
                dot(216,250,8,navy)
                line(jade,0,p(48,251),p(78,227),p(86,260))
                let below:CGFloat = 417
                ctx.translateBy(x:0,y:below)
                dot(62,52,14,amber)
                dot(364,43,8,ivory)
                dot(226,127,31,amber)
                line(navy,0,p(261,13),p(288,18),p(282,43),p(257,39))
                line(ivory,0,p(44,142),p(151,17),p(97,220))
                line(navy,0,p(36,182),p(104,97),p(71,196))
                line(amber,0,p(346,117),p(455,36),p(470,61))
                line(ivory,0,p(239,65),p(328,65),p(470,157))
                line(navy,11,p(333,78),p(355,141),p(282,162),p(300,223),p(205,260))
                line(jade,10,p(184,55),p(211,106),p(244,151))
                line(ivory,0,p(171,0),p(211,103),p(202,106))
                line(ivory,0,p(233,154),p(249,145),p(339,254))
                line(amber,0,p(157,61),p(180,298),p(125,242),p(168,323))
                arc(170,187,152,26,118,ivory)
                arc(165,188,172,56,131,jade)
                line(jade,0,p(414,257),p(467,242),p(484,300),p(434,324))
            } else {
                for i in 0...1 {
                    ctx.saveGState()
                    if i==0 {
                        ctx.translateBy(x:500,y:300)
                        ctx.scaleBy(x:-1,y:-1)
                    } else { ctx.translateBy(x:0,y:417) }
                    line(jade,0,p(99,118),p(219,66),p(309,217),p(182,269))
                    line(jade,9,p(33,44),p(72,30),p(86,65),p(120,54),p(142,95))
                    arc(174,120,94,252,302,ivory)
                    arc(174,120,81,270,340,navy)
                    line(amber,0,p(198,130),p(308,24),p(299,57),p(427,13),p(282,80),p(286,60))
                    line(ivory,0,p(204,147),p(423,77),p(466,95))
                    line(ivory,0,p(18,143),p(69,78),p(81,130))
                    line(red,5,p(37,102),p(81,130))
                    line(amber,0,p(348,130),p(412,111),p(441,181),p(371,197))
                    line(jade,0,p(356,159),p(382,123),p(427,145),p(397,186))
                    line(navy,0,p(3,230),p(137,162),p(203,145))
                    for j in 0..<33 {
                        let angle = CGFloat(j)*2.4
                        let r = 19+CGFloat(j)*2.58
                        dot(187+r*cos(angle),144+r*sin(angle),CGFloat(3+j%8),j%4==1 ? amber : ivory)
                    }
                    ctx.restoreGState()
                }
            }
            ctx.restoreGState()
            let edge = rgb(0.055,0.047,0.045,0.76)
            let upper = NSGradient(starting:rgb(0.26,0.135,0.20,0.31),ending:edge)
            let lower = NSGradient(starting:rgb(0.49,0.115,0.14,0.25),ending:edge)
            upper?.draw(in:CGRect(x:0,y:880,width:1000,height:880),angle:90)
            lower?.draw(in:CGRect(x:0,y:0,width:1000,height:880),angle:-90)
        }
    }

    private static func rinkaiOutline(_ ctx:CGContext,_ x:CGFloat,_ y:CGFloat,_ paths:[[Int]]) {
        ctx.saveGState()
        ctx.translateBy(x:x,y:y)
        ctx.scaleBy(x:1/16,y:1/16)
        for path in paths {
            ctx.move(to:CGPoint(x:CGFloat(path[0]),y:CGFloat(path[1])))
            for i in stride(from:2,to:path.count,by:2) {
                ctx.addLine(to:CGPoint(x:CGFloat(path[i]),y:CGFloat(path[i+1])))
            }
            ctx.closePath()
        }
        ctx.fillPath(using:.evenOdd)
        ctx.restoreGState()
    }

    private static func rinkaiStationLettering(_ ctx:CGContext,_ ink:NSColor,_ muted:NSColor,_ osaki:Bool, previous:Bool) {
        ctx.saveGState()
        ctx.scaleBy(x:0.5,y:-0.5)
        ctx.translateBy(x:0,y:-500)
        ctx.setFillColor(ink.cgColor)
        if !previous && osaki {
            // こくさいてんじじょう
            rinkaiOutline(ctx,892,47,[
                [219,393,213,415,201,429,185,471,185,537,201,565,209,571,213,583,251,609,271,617,279,625,
                 297,621,313,633,343,631,355,637,381,633,417,641,493,641,503,637,587,639,615,635,625,627,
                 623,599,627,585,617,577,575,575,557,581,451,579,443,583,425,583,405,577,389,583,375,577,
                 337,579,297,567,283,559,257,535,249,511,249,473,259,443,283,405,283,389,275,377,259,369,
                 249,369],
                [597,213,593,203,595,179,587,169,541,169,507,163,487,167,419,169,237,167,209,175,201,193,
                 205,213,217,225,229,229,303,231,319,225,347,227,357,223,369,227,377,235,377,253,373,259,
                 379,281,395,293,409,291,443,271,483,261,501,247,525,245,539,233,581,227],
                [1107,143,1087,153,1075,171,1053,185,1031,209,1019,215,981,251,941,275,891,323,847,381,849,423,
                 875,451,887,453,905,471,919,475,927,483,995,519,1021,541,1043,549,1065,573,1119,601,1179,655,
                 1195,657,1231,627,1229,605,1217,593,1065,491,1021,473,981,441,943,423,929,409,923,395,925,381,
                 977,339,1005,311,1027,297,1041,281,1059,273,1083,251,1111,235,1157,187,1161,171,1153,159,1121,143],
                [1489,251,1481,269,1481,291,1485,297,1503,305,1551,301,1563,305,1659,303,1737,307,1765,343,1773,369,
                 1795,415,1811,431,1833,473,1841,479,1861,479,1893,455,1881,439,1877,425,1857,405,1837,365,1829,357,
                 1823,313,1839,303,1859,303,1887,295,1907,295,1957,285,1961,279,1963,255,1959,237,1945,229,1891,239,
                 1795,245,1787,237,1773,209,1769,177,1759,157,1747,149,1709,151,1703,161,1709,203,1721,227,1721,237,
                 1717,241,1697,245,1657,243,1645,249,1537,249,1525,245,1499,245],
                [1509,499,1509,539,1529,589,1555,613,1613,641,1641,645,1659,653,1881,653,1901,647,1911,625,1909,603,
                 1893,593,1863,599,1777,597,1699,601,1677,593,1643,593,1601,579,1583,567,1565,533,1573,505,1573,489,
                 1599,465,1609,449,1637,441,1665,419,1665,403,1653,383,1637,383,1621,391,1603,393,1565,417,1531,453,
                 1521,483],
                [2211,185,2199,201,2195,231,2197,293,2193,305,2193,339,2197,357,2197,411,2205,445,2205,487,2221,551,
                 2231,569,2235,587,2265,625,2323,647,2347,647,2375,641,2389,633,2443,577,2451,549,2463,531,2469,513,
                 2469,491,2449,471,2439,469,2427,473,2413,489,2395,533,2381,545,2373,561,2343,587,2331,587,2299,565,
                 2281,533,2265,489,2267,453,2259,415,2257,367,2261,345,2259,265,2263,253,2265,197,2247,185],
                [2581,195,2557,215,2553,227,2559,245,2597,297,2605,327,2619,349,2625,385,2635,407,2643,457,2647,567,
                 2653,581,2663,587,2705,583,2711,577,2715,561,2711,537,2711,445,2705,413,2695,393,2693,361,2675,325,
                 2663,285,2643,259,2635,241,2615,223,2599,199],
                [3397,173,3369,169,3257,173,3247,177,3183,175,3163,181,3081,183,3071,187,2991,185,2919,191,2901,203,
                 2901,237,2913,247,2983,249,3015,241,3065,243,3081,237,3105,237,3113,241,3133,239,3147,245,3147,253,
                 3107,293,3081,309,3075,323,3051,351,3045,375,3033,393,3031,409,3021,427,3015,463,3021,515,3027,529,
                 3045,549,3061,579,3103,613,3137,625,3161,639,3191,637,3293,655,3341,651,3349,645,3349,599,3339,591,
                 3287,591,3277,587,3243,589,3165,573,3113,541,3083,503,3075,449,3101,381,3141,333,3175,305,3197,281,
                 3227,265,3237,267,3263,249,3301,237,3345,231,3393,235,3401,231,3409,215,3407,185],
                [3765,149,3745,173,3741,187,3743,201,3715,267,3713,291,3695,333,3681,401,3657,463,3649,501,3627,553,
                 3625,583,3611,601,3611,637,3621,645,3639,647,3655,655,3669,649,3671,619,3683,593,3691,553,3707,505,
                 3723,485,3721,475,3755,441,3797,419,3829,423,3847,431,3861,443,3863,551,3889,613,3905,631,3941,651,
                 4003,651,4021,647,4055,631,4087,599,4089,587,4111,543,4113,523,4123,499,4127,475,4127,453,4115,429,
                 4091,417,4077,423,4069,453,4067,485,4049,531,4031,563,4019,575,3991,589,3963,589,3949,585,3935,565,
                 3923,511,3927,467,3919,443,3919,425,3907,407,3907,395,3877,369,3855,361,3817,361,3797,357,3777,367,
                 3769,367,3761,355,3763,339,3799,243,3805,209,3817,179,3817,165,3811,157,3783,145],
                [4395,157,4383,169,4381,237,4385,261,4383,445,4389,531,4399,553,4401,571,4415,601,4439,631,4463,645,
                 4487,653,4505,651,4555,663,4615,657,4637,647,4661,645,4681,631,4705,625,4755,565,4779,515,4797,449,
                 4793,437,4761,423,4743,425,4735,437,4737,453,4727,485,4713,509,4707,531,4695,549,4627,593,4585,601,
                 4547,601,4505,595,4475,575,4451,533,4443,465,4443,367,4449,273,4447,231,4451,215,4447,169,4433,159,
                 4419,155],
                [4629,221,4615,235,4615,251,4629,265,4631,277,4649,309,4659,315,4671,315,4687,305,4693,295,4685,267,
                 4671,245,4647,223],
                [4697,193,4691,201,4691,215,4713,239,4725,269,4735,275,4753,271,4765,257,4757,225,4741,211,4739,203,
                 4727,189,4709,187],
                [5081,157,5073,175,5067,271,5069,363,5073,371,5067,407,5069,471,5073,487,5071,523,5079,537,5083,563,
                 5101,585,5113,613,5129,631,5195,661,5293,661,5381,629,5423,595,5431,573,5451,549,5477,477,5477,437,
                 5461,427,5439,429,5431,435,5419,459,5419,469,5407,491,5407,499,5393,521,5389,535,5361,565,5333,587,
                 5297,599,5271,597,5233,607,5213,601,5187,585,5163,581,5153,567,5151,553,5137,527,5133,509,5133,389,
                 5129,371,5135,349,5135,175,5127,163,5115,163,5099,153],
                [5309,227,5301,239,5303,257,5317,271,5333,307,5345,315,5367,309,5375,301,5377,289,5353,241,5325,223],
                [5385,189,5377,197,5377,207,5387,225,5401,237,5413,259,5425,271,5441,271,5449,259,5443,225,5429,213,
                 5415,191,5405,187],
                [6115,335,6079,331,6055,335,5979,333,5967,325,5961,299,5963,275,5957,259,5951,253,5935,253,5915,261,
                 5901,281,5905,309,5905,373,5899,459,5891,469,5881,473,5849,473,5831,483,5819,481,5791,487,5757,519,
                 5743,545,5739,597,5745,613,5765,641,5787,655,5839,669,5867,669,5889,661,5925,655,5941,645,5953,631,
                 5961,607,5963,579,5977,563,6001,567,6013,581,6069,613,6091,637,6105,639,6137,603,6123,583,6121,573,
                 6077,549,6063,535,6037,529,6023,517,5995,505,5967,487,5963,409,5977,395,5995,391,6111,391,6119,385,
                 6125,367,6123,345],
                [5807,541,5817,535,5839,531,5863,531,5893,541,5905,559,5905,575,5899,593,5877,613,5835,613,5807,599,
                 5793,581,5795,561],
                [6759,317,6735,311,6705,293,6695,293,6679,301,6661,291,6651,291,6633,299,6619,291,6611,291,6595,299,
                 6487,307,6475,315,6421,319,6405,329,6403,345,6409,369,6425,379,6447,379,6491,365,6545,365,6585,353,
                 6619,353,6633,349,6687,353,6699,357,6731,381,6739,411,6743,457,6737,503,6713,547,6661,585,6635,589,
                 6621,597,6581,609,6507,613,6481,621,6473,627,6473,639,6487,669,6599,661,6625,649,6665,647,6695,633,
                 6717,615,6755,593,6761,577,6781,559,6795,533,6809,465,6805,445,6805,395,6791,373,6785,347],
                [6459,165,6459,187,6467,197,6495,205,6533,203,6599,221,6613,219,6695,237,6711,245,6725,241,6737,227,
                 6739,199,6737,189,6729,181,6719,177,6697,177,6665,163,6585,147,6479,141,6463,155],
            ])
            // 国際展示場
            rinkaiOutline(ctx,800,102,[
                [193,231,185,247,185,1819,191,1895,201,1921,293,1927,355,1919,367,1897,367,1853,379,1841,409,1831,
                 1455,1831,1483,1837,1629,1837,1647,1855,1657,1919,1669,1929,1825,1927,1833,1911,1837,1801,1837,301,1829,235,
                 1813,229,283,223],
                [375,413,405,395,585,393,725,399,1049,393,1527,393,1587,399,1607,393,1637,405,1651,441,1649,1035,
                 1655,1067,1647,1307,1651,1587,1641,1649,1603,1665,1427,1659,393,1659,381,1653,371,1627,369,459],
                [497,547,491,641,497,671,511,683,813,687,887,699,901,743,901,871,885,907,867,917,543,921,
                 529,931,525,955,527,1027,543,1061,577,1067,811,1067,883,1077,897,1097,901,1303,895,1333,883,1347,
                 847,1355,705,1351,461,1359,453,1371,451,1477,461,1507,993,1515,1505,1515,1559,1507,1567,1481,1565,1369,
                 1539,1355,1421,1351,1393,1339,1405,1321,1455,1299,1463,1279,1429,1181,1395,1123,1389,1087,1407,1073,1479,1069,
                 1493,1059,1499,1033,1499,943,1493,929,1473,919,1107,919,1093,913,1077,889,1077,719,1087,703,1143,691,
                 1523,689,1535,675,1539,559,1529,541,1411,535,609,533,509,537],
                [1093,1077,1135,1069,1241,1079,1241,1091,1211,1111,1207,1135,1255,1219,1289,1307,1293,1333,1281,1349,1251,1355,
                 1099,1351,1081,1335,1077,1115],
                [3925,249,3911,239,3877,237,3501,239,3475,227,3445,173,3383,173,3325,185,3315,205,3315,229,3291,243,
                 3099,245,3075,229,3079,185,3073,173,2937,155,2919,175,2887,259,2775,429,2735,475,2663,537,2653,523,
                 2653,505,2687,379,2691,333,2687,221,2679,201,2661,195,2203,201,2187,235,2191,1373,2185,1421,2191,1911,
                 2201,1935,2343,1939,2357,1923,2357,1609,2367,1407,2359,1279,2359,391,2373,357,2417,347,2491,353,2511,365,
                 2515,381,2481,561,2441,697,2395,813,2395,835,2437,907,2487,1017,2527,1147,2541,1243,2535,1339,2523,1363,
                 2501,1381,2479,1387,2393,1393,2381,1411,2439,1557,2453,1563,2551,1561,2579,1553,2657,1495,2689,1429,2701,1345,
                 2695,1195,2659,1037,2551,817,2583,701,2621,609,2639,609,2653,621,2673,661,2703,697,2771,703,2851,769,
                 2887,809,2887,829,2849,869,2757,931,2699,955,2689,971,2711,1011,2741,1035,2791,1095,2829,1079,3009,937,
                 3027,953,3031,1031,3053,1045,3651,1045,3669,1031,3673,959,3681,951,3697,951,3805,1045,3859,1073,3925,1011,
                 3957,961,3959,943,3785,803,3739,751,3729,707,3823,593,3851,539,3893,483,3925,417,3931,363],
                [3077,1523,3029,1497,2937,1467,2869,1571,2785,1657,2649,1757,2637,1773,2639,1781,2681,1817,2717,1861,2749,1881,
                 2773,1877,2899,1781,2979,1699,3029,1635,3049,1595,3075,1573,3087,1547],
                [2795,1249,2797,1365,2813,1377,2871,1383,3193,1379,3223,1385,3241,1403,3243,1699,3235,1737,3221,1751,3167,1759,
                 3065,1759,3041,1773,3049,1847,3069,1919,3083,1933,3113,1941,3301,1939,3379,1905,3401,1879,3423,1801,3423,1409,
                 3435,1389,3505,1381,3871,1379,3893,1369,3897,1351,3895,1233,3887,1225,3845,1219,2825,1217,2803,1227],
                [2877,547,2889,541,2907,545,2997,599,3039,633,3043,645,3031,677,3001,711,2971,713,2845,611,2843,587],
                [2995,377,3043,367,3145,369,3169,377,3165,423,3115,515,3099,517,2973,441,2971,417],
                [3357,417,3369,429,3419,563,3471,661,3605,847,3609,877,3591,887,3209,891,3087,883,3079,873,3083,847,
                 3187,721,3287,553,3335,427,3347,415],
                [3749,373,3757,383,3757,401,3737,453,3669,545,3635,577,3621,579,3559,483,3529,417,3527,385,3539,375,
                 3573,369],
                [3713,1457,3595,1515,3577,1533,3579,1549,3659,1701,3729,1793,3809,1877,3839,1883,3861,1873,3945,1791,3947,1775,
                 3849,1667,3731,1467],
                [4331,217,4325,233,4327,1131,4319,1303,4287,1537,4247,1683,4209,1759,4201,1793,4189,1807,4191,1821,4285,1891,
                 4333,1915,4345,1913,4405,1809,4453,1653,4489,1405,4503,1357,4521,1347,4717,1347,4739,1353,4749,1367,4749,1721,
                 4739,1737,4723,1745,4557,1757,4541,1771,4555,1859,4581,1925,4745,1919,4805,1905,4919,1895,4951,1885,5139,1861,
                 5251,1835,5269,1789,5265,1691,5253,1675,4983,1713,4955,1711,4937,1697,4937,1373,4945,1357,4961,1347,5067,1345,
                 5111,1351,5127,1361,5173,1423,5195,1473,5289,1593,5427,1717,5627,1835,5857,1925,5877,1925,5941,1829,5963,1779,
                 5959,1765,5805,1717,5665,1657,5653,1633,5691,1591,5763,1541,5849,1457,5847,1433,5793,1379,5799,1351,5927,1347,
                 5955,1333,5961,1309,5955,1211,5941,1201,5701,1203,5611,1195,5591,1179,5583,1115,5587,1009,5609,987,5865,981,
                 5875,969,5875,857,5859,843,5609,839,5587,817,5583,747,5589,693,5599,679,5615,673,5873,669,5885,661,
                 5891,597,5885,221,5861,209,5125,205,4551,205,4523,213,4499,207,4363,207],
                [4519,683,4669,671,4833,679,4849,691,4853,821,4843,837,4733,843,4603,839,4585,855,4587,957,4603,979,
                 4813,983,4837,989,4853,1005,4857,1129,4853,1173,4839,1191,4539,1195,4513,1183,4505,1121,4513,885,4509,695],
                [5705,375,5705,503,5695,521,5669,529,4639,531,4529,527,4511,517,4509,505,4511,381,4525,361,4539,357,
                 5641,353,5695,361],
                [5031,1005,5053,987,5091,983,5393,987,5411,1005,5413,1175,5399,1193,5383,1197,5045,1193,5031,1175],
                [5413,697,5413,807,5397,837,5067,843,5049,839,5033,821,5029,703,5035,685,5053,675,5357,673,5399,681],
                [5331,1375,5339,1351,5379,1345,5651,1347,5671,1361,5647,1401,5523,1515,5489,1535,5473,1535,5449,1521,5383,1457],
                [6671,1101,6529,1073,6503,1083,6459,1253,6387,1423,6345,1483,6327,1523,6267,1605,6205,1669,6203,1691,6321,1799,
                 6343,1801,6405,1743,6425,1707,6487,1635,6503,1591,6531,1557,6593,1431,6619,1341,6647,1283,6687,1129,6685,1115],
                [6207,809,6211,867,6217,881,6231,887,6979,891,7003,907,7011,987,7007,1729,6977,1753,6691,1759,6675,1769,
                 6681,1859,6703,1931,6801,1939,7073,1935,7109,1927,7169,1897,7191,1861,7199,1813,7201,1695,7199,921,7207,905,
                 7233,891,7979,889,7991,883,7999,775,7991,729,7957,713,6279,715,6215,727],
                [6327,235,6333,369,6349,377,6785,379,6829,387,6971,379,7297,383,7327,377,7407,385,7635,377,7719,383,
                 7863,375,7877,355,7877,225,7861,211,7823,207,6357,207,6335,215],
                [7533,1101,7525,1125,7547,1205,7661,1461,7777,1669,7873,1789,7887,1787,7941,1743,8005,1671,7989,1627,7877,1463,
                 7781,1279,7759,1253,7731,1165,7689,1071,7665,1067],
                [8413,155,8401,183,8399,517,8387,533,8371,539,8235,541,8221,547,8213,561,8211,649,8213,693,8221,711,
                 8249,719,8387,727,8399,747,8407,1187,8403,1327,8387,1369,8219,1421,8203,1433,8205,1547,8217,1605,8267,1607,
                 8321,1591,8637,1471,8659,1471,8699,1511,8725,1513,8777,1495,8961,1385,9017,1335,9083,1329,9145,1333,9155,1353,
                 9141,1377,9027,1479,8851,1589,8701,1647,8639,1679,8637,1695,8679,1765,8705,1795,8723,1799,8891,1731,9097,1607,
                 9245,1475,9365,1337,9401,1329,9475,1333,9493,1349,9477,1393,9381,1519,9299,1607,9181,1701,9005,1787,8979,1807,
                 8987,1841,9049,1923,9069,1939,9085,1941,9157,1911,9223,1863,9267,1843,9365,1767,9491,1635,9601,1479,9673,1345,
                 9689,1333,9747,1329,9763,1335,9777,1355,9773,1493,9753,1683,9733,1743,9697,1761,9453,1763,9435,1771,9433,1793,
                 9461,1909,9497,1943,9771,1939,9813,1927,9845,1907,9891,1855,9919,1765,9929,1701,9957,1351,9955,1199,9937,1189,
                 9877,1185,9209,1183,9191,1173,9191,1159,9227,1093,9243,1077,9273,1069,9953,1069,9999,1063,10013,1035,10007,937,
                 9985,929,8759,925,8743,937,8739,959,8741,1039,8751,1061,8813,1069,9019,1071,9043,1083,9043,1097,9001,1157,
                 8933,1225,8869,1273,8787,1321,8753,1327,8723,1273,8601,1299,8585,1281,8583,747,8589,731,8605,721,8697,719,
                 8725,705,8729,575,8725,557,8705,543,8605,539,8587,521,8581,483,8577,161,8563,151,8445,149],
                [9881,219,9865,209,9663,203,8857,207,8843,213,8831,235,8833,503,8827,629,8835,809,8851,821,8895,825,
                 9823,825,9873,817,9885,805,9889,785],
                [8999,377,9017,347,9043,341,9683,341,9699,347,9711,367,9713,435,9699,457,9679,461,9021,461,9003,443],
                [9001,599,9019,579,9685,579,9709,597,9717,653,9713,677,9701,693,9661,701,9033,699,9013,695,9001,677],
            ])
            // Kokusai-tenjijo
            rinkaiOutline(ctx,897,252,[
                [149,215,137,245,135,381,137,969,141,977,195,987,229,981,235,859,233,689,297,619,315,617,
                 371,685,401,731,411,761,457,813,477,851,503,879,569,979,585,987,661,985,665,969,657,945,
                 633,915,621,889,587,849,563,805,513,743,389,545,395,523,423,479,485,421,535,351,629,247,
                 637,219,589,209,557,211,537,219,469,305,427,345,385,407,329,467,297,519,257,561,245,565,
                 235,553,231,235,223,221,209,213,167,209],
                [1013,419,925,427,859,447,815,475,767,527,733,589,715,679,715,759,729,823,751,877,829,963,
                 855,969,897,991,965,1003,1061,993,1093,983,1143,955,1203,899,1221,873,1257,769,1259,683,1251,617,
                 1229,557,1207,521,1167,479,1139,461,1059,427],
                [987,489,1029,495,1063,509,1115,555,1145,617,1159,715,1155,767,1137,819,1111,869,1079,901,1027,923,
                 977,929,921,915,877,889,839,841,825,799,811,729,817,649,827,607,855,557,909,509,941,495],
                [1393,177,1383,189,1385,393,1379,503,1383,637,1377,665,1383,865,1379,937,1385,983,1425,991,1461,989,
                 1473,981,1481,785,1513,743,1535,735,1557,753,1589,803,1619,831,1673,919,1701,945,1727,983,1751,991,
                 1829,989,1831,977,1813,939,1679,771,1643,713,1619,687,1611,667,1613,651,1635,629,1645,609,1785,467,
                 1791,443,1777,435,1737,433,1687,443,1671,471,1637,503,1589,567,1535,619,1507,659,1495,669,1485,667,
                 1479,631,1475,187,1465,177,1441,169],
                [1921,441,1911,459,1915,673,1909,771,1923,863,1937,901,1961,941,2003,979,2023,983,2041,997,2073,1005,
                 2127,1005,2197,987,2241,959,2279,925,2287,925,2295,939,2297,975,2309,989,2377,989,2385,981,2379,597,
                 2383,513,2375,443,2363,437,2297,439,2285,453,2283,777,2275,833,2229,895,2181,921,2123,925,2077,911,
                 2059,895,2029,853,2013,799,2009,453,1999,441,1969,435],
                [2767,427,2683,423,2617,443,2589,459,2553,493,2523,551,2523,615,2553,667,2589,703,2721,763,2759,795,
                 2775,831,2767,885,2733,919,2685,933,2623,931,2547,903,2531,903,2523,909,2513,965,2523,977,2603,1001,
                 2645,1007,2741,997,2755,987,2787,981,2837,941,2853,919,2867,869,2869,835,2867,795,2853,761,2823,727,
                 2761,685,2705,667,2649,635,2623,611,2613,585,2615,561,2631,527,2667,503,2693,495,2763,497,2809,515,
                 2823,513,2841,471,2839,455],
                [3003,463,2997,477,2999,495,3009,519,3019,527,3085,501,3129,495,3177,495,3219,505,3269,541,3285,585,
                 3285,629,3273,643,3205,643,3195,649,3145,651,3067,675,3027,697,2987,731,2955,797,2951,861,2955,895,
                 2983,945,3003,967,3041,989,3107,1005,3199,993,3255,965,3281,939,3295,947,3309,985,3321,991,3385,991,
                 3391,979,3385,953,3383,605,3375,567,3349,505,3301,457,3255,435,3181,423,3113,427,3043,445],
                [3285,715,3291,809,3273,867,3247,895,3205,925,3157,933,3117,933,3071,899,3051,867,3051,809,3063,781,
                 3095,743,3131,723,3203,709],
                [3581,217,3565,221,3541,239,3529,261,3529,279,3563,329,3593,335,3623,323,3639,309,3643,259,3637,243,
                 3617,225],
                [3561,437,3547,445,3541,465,3537,523,3539,981,3559,993,3621,991,3637,975,3637,477,3625,441],
                [4031,683,4023,655,3999,647,3769,649,3755,663,3751,703,3769,717,4013,715,4025,711],
                [4217,319,4181,331,4165,357,4167,389,4159,425,4149,435,4113,435,4091,443,4081,465,4081,485,4091,505,
                 4111,511,4153,509,4167,529,4167,851,4175,901,4193,945,4221,975,4259,1001,4311,1007,4367,1005,4389,997,
                 4401,983,4399,933,4387,923,4327,925,4295,913,4281,899,4263,853,4261,527,4273,515,4313,503,4337,509,
                 4391,509,4401,503,4407,489,4407,457,4399,443,4379,437,4275,435,4261,407,4261,331,4249,317],
                [4651,441,4585,473,4549,507,4525,541,4489,617,4477,677,4473,739,4489,823,4509,871,4553,935,4585,961,
                 4623,975,4651,995,4717,1005,4813,1005,4869,997,4913,979,4931,959,4919,923,4907,909,4867,923,4791,933,
                 4721,929,4653,905,4613,867,4591,835,4571,775,4571,747,4585,735,4663,729,4945,733,4965,715,4965,647,
                 4949,573,4923,523,4885,475,4837,445,4791,427,4729,423],
                [4577,639,4587,593,4631,527,4667,501,4711,491,4769,497,4821,521,4853,565,4867,615,4867,649,4849,663,
                 4617,663,4587,657],
                [5449,441,5431,433,5363,423,5295,431,5241,459,5225,477,5189,501,5173,495,5167,455,5157,439,5085,443,
                 5081,451,5085,607,5083,967,5093,989,5143,993,5159,987,5175,989,5181,981,5181,671,5193,587,5229,543,
                 5261,521,5315,505,5349,505,5395,519,5433,555,5453,605,5459,641,5461,977,5469,989,5481,993,5537,995,
                 5555,983,5557,621,5541,551,5507,491],
                [5809,439,5755,435,5737,441,5727,453,5729,985,5721,1009,5719,1051,5705,1093,5663,1141,5597,1163,5581,1175,
                 5587,1223,5597,1237,5643,1235,5679,1225,5747,1191,5789,1139,5793,1119,5809,1095,5819,1049,5827,931,5821,765,
                 5827,515,5817,447],
                [5759,219,5739,229,5721,249,5715,263,5715,295,5721,307,5747,327,5787,331,5809,325,5833,297,5831,251,
                 5795,219],
                [5999,223,5971,265,5971,285,5979,301,6013,331,6067,325,6085,295,6087,261,6081,243,6055,217,6015,217],
                [6015,433,5989,443,5981,457,5985,687,5981,971,5987,983,6005,993,6067,995,6081,979,6081,453,6071,437],
                [6337,437,6269,435,6255,447,6251,1027,6241,1077,6215,1123,6173,1149,6127,1157,6115,1169,6107,1193,6113,1219,
                 6125,1237,6199,1229,6263,1201,6303,1157,6339,1093,6353,999,6351,451],
                [6281,219,6245,251,6249,297,6271,323,6297,333,6325,329,6357,305,6355,247,6333,221],
                [6773,425,6693,429,6637,443,6591,465,6553,495,6525,525,6497,577,6475,651,6469,701,6477,795,6491,847,
                 6527,909,6573,953,6645,995,6723,1009,6807,1001,6849,985,6911,949,6977,871,6993,835,7009,759,7007,645,
                 6997,623,6993,591,6963,537,6913,475,6821,433],
                [6765,497,6805,505,6851,545,6885,587,6907,649,6911,747,6905,791,6865,867,6831,901,6803,919,6737,935,
                 6667,913,6613,871,6579,791,6571,751,6569,687,6587,605,6613,559,6633,539,6685,503],
            ])
        } else if !previous {
            // こくさいてんじじょう
            rinkaiOutline(ctx,857,47,[
                [241,445,231,489,231,543,263,595,283,613,295,615,315,627,351,639,391,639,405,645,461,645,
                 483,651,505,645,549,645,563,651,623,647,661,635,669,625,671,607,665,585,651,577,625,583,
                 575,581,533,583,521,587,421,587,375,581,347,573,317,555,299,535,295,521,297,457,331,411,
                 329,393,317,377,305,373,287,377,281,389,267,401,259,423],
                [643,185,639,175,629,167,591,169,549,165,537,169,505,167,491,171,311,171,263,177,255,187,
                 255,217,265,235,281,239,335,235,361,229,395,229,423,235,425,249,415,265,419,277,433,295,
                 457,299,511,273,523,263,549,259,571,247,631,233,641,217],
                [1157,137,1133,151,1105,181,1083,191,1057,225,1021,245,991,279,921,331,893,367,885,391,885,413,
                 891,429,905,447,925,457,939,471,969,491,979,493,999,509,1023,519,1037,533,1065,551,1077,555,
                 1147,611,1185,631,1197,649,1215,659,1235,659,1243,655,1253,637,1265,627,1269,615,1263,605,1189,547,
                 1163,535,1141,515,1113,503,1069,473,1057,459,1019,447,979,419,965,401,969,381,987,369,1011,341,
                 1041,327,1053,311,1105,275,1123,255,1137,247,1149,231,1169,223,1195,199,1209,167,1197,163,1187,151,
                 1171,141],
                [1517,253,1515,297,1527,307,1573,309,1595,303,1611,309,1687,307,1717,311,1735,305,1763,305,1777,311,
                 1787,321,1795,355,1837,437,1873,483,1893,483,1901,479,1917,463,1923,451,1901,419,1891,391,1873,371,
                 1873,363,1857,331,1859,313,1865,307,1895,305,1925,293,1977,293,1995,285,2001,275,1993,237,1987,229,
                 1979,227,1927,231,1885,241,1833,241,1815,225,1805,175,1795,151,1785,143,1773,143,1739,159,1737,171,
                 1745,199,1747,229,1737,241,1703,247,1623,245,1613,241,1591,247,1547,243,1531,245],
                [1547,481,1539,507,1539,565,1561,599,1573,603,1627,643,1685,647,1719,655,1737,653,1751,659,1787,657,
                 1797,661,1811,657,1847,659,1913,655,1927,651,1933,643,1941,605,1937,599,1921,591,1829,593,1819,597,
                 1761,593,1725,595,1695,589,1673,591,1657,581,1631,577,1617,567,1605,543,1603,505,1623,475,1643,457,
                 1687,439,1701,427,1703,417,1699,397,1693,387,1683,381,1671,381,1655,391,1643,391,1593,421,1573,441,
                 1569,455],
                [2239,185,2231,195,2231,229,2225,249,2221,371,2233,495,2241,537,2253,557,2255,581,2289,625,2317,645,
                 2329,649,2375,649,2395,639,2405,641,2451,597,2459,579,2471,567,2503,503,2503,493,2487,475,2465,465,
                 2455,467,2425,519,2415,529,2407,553,2383,573,2367,579,2345,577,2325,563,2305,521,2303,493,2295,471,
                 2291,333,2299,193,2293,187,2271,181],
                [2615,191,2583,213,2581,233,2605,267,2615,293,2631,315,2641,349,2655,377,2655,411,2667,487,2665,567,
                 2679,583,2729,581,2737,575,2741,565,2737,505,2739,457,2735,443,2735,415,2723,385,2721,351,2703,311,
                 2697,285,2673,253,2667,237,2631,195],
                [3427,163,3405,159,3369,165,3351,163,3335,169,3317,165,3267,171,3187,169,3159,175,3105,173,3021,177,
                 2987,183,2941,181,2929,189,2925,199,2925,233,2931,241,2951,249,2963,245,3013,247,3059,243,3101,233,
                 3125,233,3139,239,3161,237,3167,241,3159,261,3097,313,3085,343,3055,385,3051,417,3039,439,3039,499,
                 3043,515,3059,545,3099,597,3127,607,3149,623,3175,627,3191,637,3211,637,3239,645,3269,643,3289,651,
                 3323,651,3331,647,3361,649,3369,643,3373,631,3373,599,3369,587,3363,583,3331,579,3269,581,3247,575,
                 3225,577,3163,557,3149,541,3137,535,3111,505,3107,489,3109,437,3113,409,3131,389,3131,377,3161,341,
                 3195,311,3201,299,3229,277,3271,259,3293,243,3317,239,3339,229,3375,231,3425,223,3439,207,3443,193,
                 3439,175],
                [3787,145,3769,173,3763,215,3747,237,3745,255,3735,273,3731,311,3715,343,3705,387,3691,415,3679,473,
                 3667,489,3657,517,3659,535,3645,555,3639,583,3627,603,3627,631,3635,639,3655,647,3685,647,3703,597,
                 3717,527,3735,493,3745,483,3753,459,3767,451,3781,435,3803,423,3823,417,3845,417,3863,421,3879,439,
                 3887,485,3885,539,3897,597,3933,629,3967,645,4021,647,4057,639,4071,621,4087,611,4119,577,4125,555,
                 4135,539,4135,517,4145,495,4149,459,4155,447,4153,431,4135,411,4101,411,4089,431,4089,473,4077,491,
                 4075,513,4063,545,4037,571,4009,583,3983,581,3971,575,3961,565,3951,539,3953,497,3947,477,3949,433,
                 3927,381,3913,367,3875,351,3849,351,3815,361,3805,361,3795,353,3793,335,3809,297,3811,273,3831,229,
                 3835,203,3851,165,3851,153,3845,147,3813,143],
                [4423,147,4415,161,4409,199,4409,245,4413,259,4405,309,4407,461,4411,479,4409,519,4421,559,4441,585,
                 4447,613,4459,617,4479,633,4503,639,4521,653,4551,651,4563,655,4653,649,4711,623,4729,607,4745,599,
                 4781,557,4801,515,4817,469,4821,443,4815,423,4809,419,4787,421,4781,417,4769,417,4761,423,4745,497,
                 4733,509,4723,533,4711,547,4687,557,4677,573,4663,577,4659,583,4595,595,4563,587,4519,585,4483,547,
                 4473,505,4469,393,4477,367,4475,313,4481,253,4481,155,4471,147,4451,147,4441,151],
                [4655,211,4641,223,4641,241,4647,259,4663,277,4681,309,4697,309,4711,301,4719,291,4721,273,4699,239,
                 4675,213,4665,209],
                [4725,185,4719,191,4717,201,4729,225,4763,263,4771,267,4789,263,4797,249,4797,235,4775,197,4747,177],
                [5113,151,5105,161,5099,193,5097,505,5119,585,5139,603,5159,629,5185,641,5239,653,5323,653,5351,641,
                 5375,637,5401,617,5415,615,5427,607,5463,569,5465,557,5477,547,5485,509,5499,487,5509,441,5505,427,
                 5491,419,5467,419,5453,429,5445,465,5427,505,5415,517,5409,535,5387,559,5347,581,5275,591,5243,591,
                 5223,583,5207,583,5189,569,5165,523,5157,435,5163,377,5163,287,5169,241,5167,159,5153,149],
                [5349,209,5329,227,5327,239,5375,307,5385,309,5399,303,5409,295,5413,285,5409,271,5379,227,5357,209],
                [5429,173,5409,189,5409,207,5439,255,5457,267,5467,267,5477,259,5483,247,5471,205,5439,175],
                [6151,325,6127,321,6013,323,6001,311,6001,267,5995,255,5975,241,5949,247,5937,265,5931,455,5919,463,
                 5885,463,5839,473,5827,481,5805,487,5795,495,5785,517,5773,529,5767,553,5767,583,5779,615,5805,643,
                 5827,649,5849,661,5911,657,5929,647,5959,641,5983,615,5999,561,6005,555,6015,553,6071,583,6117,627,
                 6133,629,6141,625,6163,599,6165,585,6161,573,6135,551,6105,535,6085,517,6011,485,6001,467,5997,431,
                 5999,399,6011,387,6041,379,6097,383,6151,379,6159,369,6159,335],
                [5849,525,5877,519,5915,519,5923,523,5929,533,5925,585,5895,603,5865,603,5835,587,5825,571,5823,553],
                [6805,309,6795,307,6773,291,6757,285,6647,281,6623,287,6579,287,6535,299,6457,305,6449,313,6447,353,
                 6461,369,6517,365,6557,353,6603,351,6635,341,6725,339,6751,349,6767,365,6779,393,6779,463,6771,499,
                 6759,523,6713,565,6653,591,6621,593,6599,601,6583,597,6567,603,6545,601,6517,607,6511,613,6515,645,
                 6521,653,6535,657,6589,655,6607,649,6679,639,6725,623,6807,569,6821,549,6829,525,6841,505,6851,441,
                 6851,415,6833,339],
                [6505,135,6505,183,6513,187,6537,187,6545,191,6577,189,6603,201,6631,203,6659,213,6713,219,6751,231,
                 6771,231,6779,215,6785,181,6781,173,6771,167,6735,161,6711,151,6695,151,6655,141,6631,141,6615,135,
                 6603,137,6587,131,6533,133,6513,129],
            ])
            // 国際展示場
            rinkaiOutline(ctx,765,102,[
                [261,237,251,249,245,361,225,1603,229,1687,223,1737,223,1915,229,1931,265,1941,385,1939,403,1921,
                 407,1863,429,1849,991,1841,1079,1847,1593,1839,1641,1843,1655,1853,1663,1917,1679,1935,1747,1939,1833,1931,
                 1845,1909,1869,479,1869,249,1863,237,1847,231,455,231],
                [441,413,519,405,1655,405,1675,417,1681,433,1667,1531,1663,1637,1649,1661,1545,1669,439,1671,411,1655,
                 409,1365,425,489,431,427],
                [1569,555,1545,541,739,547,601,541,549,553,541,573,543,679,557,697,895,699,917,705,933,719,
                 941,771,937,887,925,921,863,931,675,927,587,933,573,951,571,1059,589,1079,891,1077,917,1085,
                 931,1103,933,1261,925,1347,901,1363,507,1365,489,1389,493,1509,519,1525,655,1527,869,1521,1531,1523,
                 1581,1511,1589,1429,1581,1371,1559,1359,1453,1359,1419,1349,1425,1335,1483,1301,1487,1271,1415,1095,1433,1081,
                 1511,1075,1523,1063,1527,971,1519,941,1465,925,1143,925,1121,913,1115,869,1117,745,1131,707,1149,701,
                 1559,697,1571,665],
                [1125,1085,1231,1079,1257,1091,1257,1103,1237,1121,1233,1135,1301,1275,1317,1333,1309,1353,1289,1359,1161,1361,
                 1115,1349,1113,1099],
                [3943,245,3925,233,3513,235,3495,225,3479,179,3467,169,3353,181,3339,189,3333,225,3319,239,3145,245,
                 3101,231,3107,181,3091,165,2957,153,2857,343,2761,469,2707,523,2679,535,2673,513,2715,349,2717,221,
                 2707,201,2489,195,2251,201,2227,209,2219,217,2215,609,2205,823,2203,1385,2193,1793,2195,1917,2203,1939,
                 2221,1945,2339,1945,2355,1935,2363,1869,2371,1441,2377,1425,2389,1423,2403,1439,2441,1555,2477,1569,2553,1565,
                 2609,1543,2661,1493,2695,1429,2713,1331,2709,1199,2657,1001,2569,821,2587,749,2641,617,2657,617,2677,637,
                 2717,697,2775,699,2823,731,2899,809,2895,835,2851,875,2705,971,2707,991,2733,1029,2797,1097,2817,1095,
                 2847,1077,3017,937,3027,939,3035,953,3035,1021,3053,1047,3653,1043,3673,1033,3681,955,3693,949,3835,1067,
                 3863,1075,3941,993,3965,953,3965,941,3941,915,3837,839,3759,759,3737,719,3753,687,3811,625,3833,585,
                 3855,563,3937,419,3947,371],
                [2519,355,2533,363,2537,381,2531,447,2467,679,2411,833,2473,955,2517,1071,2537,1149,2547,1309,2533,1363,
                 2517,1379,2481,1391,2391,1395,2377,1389,2371,1365,2389,375,2413,355],
                [3073,1521,2999,1481,2941,1469,2923,1485,2905,1525,2839,1607,2709,1721,2645,1757,2637,1781,2733,1879,2761,1883,
                 2837,1833,2915,1765,2991,1685,3079,1563,3085,1535],
                [3895,1227,3877,1217,3665,1213,3619,1219,3425,1219,3399,1213,2829,1217,2813,1223,2803,1241,2801,1353,2809,1375,
                 2831,1383,3143,1381,3213,1383,3237,1393,3243,1413,3239,1713,3221,1751,3201,1757,3051,1759,3035,1769,3053,1903,
                 3071,1939,3281,1941,3365,1911,3407,1843,3417,1797,3431,1395,3447,1383,3879,1379,3891,1373,3897,1359],
                [2891,553,2903,547,2931,553,3049,633,3053,661,3011,713,2981,711,2867,613,2865,589],
                [3019,377,3137,371,3175,375,3185,383,3187,401,3143,501,3129,515,3101,509,2999,447,2991,419],
                [3375,423,3425,545,3445,573,3455,611,3551,773,3617,863,3613,873,3595,883,3221,889,3113,887,3097,881,
                 3091,873,3097,851,3265,627,3359,427],
                [3761,371,3771,393,3737,469,3653,567,3641,573,3625,569,3583,499,3545,407,3545,379,3561,371,3611,367],
                [3707,1459,3649,1481,3581,1519,3575,1547,3595,1599,3709,1779,3789,1873,3827,1891,3939,1787,3941,1771,3833,1651,
                 3773,1557,3733,1467],
                [4347,213,4335,247,4325,1047,4309,1349,4287,1491,4253,1637,4177,1807,4185,1825,4203,1843,4317,1911,4337,1907,
                 4389,1809,4433,1683,4471,1511,4489,1371,4509,1347,4593,1339,4721,1345,4741,1363,4743,1685,4737,1717,4721,1735,
                 4551,1755,4529,1769,4533,1821,4547,1851,4553,1893,4571,1923,4627,1923,4997,1875,5239,1827,5255,1799,5251,1691,
                 5239,1667,4943,1705,4921,1683,4921,1505,4931,1357,4957,1343,5093,1341,5121,1359,5249,1553,5379,1687,5499,1767,
                 5643,1843,5821,1909,5871,1911,5953,1779,5951,1763,5923,1745,5819,1719,5693,1669,5653,1647,5641,1633,5641,1621,
                 5657,1599,5763,1523,5845,1453,5845,1423,5793,1375,5789,1355,5797,1345,5937,1337,5949,1329,5955,1213,5945,1195,
                 5927,1191,5687,1193,5599,1185,5585,1161,5585,1021,5603,987,5631,977,5861,971,5879,937,5877,849,5845,833,
                 5611,829,5591,809,5589,743,5595,687,5615,673,5755,663,5857,665,5893,657,5907,237,5899,209,5847,201,
                 4869,199,4699,205,4417,201],
                [4837,675,4851,687,4857,711,4857,803,4843,825,4729,837,4605,837,4587,857,4589,967,4607,981,4837,983,
                 4853,1007,4855,1099,4847,1177,4827,1191,4591,1195,4523,1189,4507,1167,4515,699,4521,685,4541,671,4789,669],
                [4521,375,4543,355,4665,347,4729,353,5691,349,5709,361,5715,381,5715,469,5707,507,5685,521,4541,525,
                 4521,501],
                [5033,997,5047,983,5065,979,5327,977,5397,983,5411,1003,5413,1127,5405,1175,5385,1189,5349,1193,5047,1189,
                 5029,1169,5027,1043],
                [5037,685,5053,673,5217,665,5401,675,5419,695,5411,817,5397,833,5055,831,5039,817,5033,795],
                [5321,1357,5337,1343,5603,1339,5651,1345,5659,1353,5659,1369,5523,1499,5477,1527,5465,1527,5439,1513,5369,1443,
                 5327,1383],
                [6677,1093,6569,1065,6515,1063,6505,1069,6451,1253,6381,1413,6313,1521,6199,1659,6197,1675,6207,1699,6317,1795,
                 6335,1789,6439,1675,6455,1641,6497,1593,6507,1563,6559,1479,6657,1233,6683,1117],
                [8009,713,7987,701,7929,699,7805,707,7599,699,6237,707,6219,715,6215,733,6215,865,6235,881,6829,877,
                 6967,881,7003,895,7011,915,7009,1329,6997,1715,6981,1737,6947,1745,6681,1749,6665,1759,6661,1797,6677,1895,
                 6701,1923,6813,1929,7067,1923,7143,1899,7175,1861,7189,1817,7205,951,7213,893,7243,881,7361,883,7461,875,
                 7593,881,7993,875,8005,869,8011,845],
                [6341,235,6343,359,6359,371,6411,375,7879,367,7899,353,7905,243,7893,199,7759,191,6819,197,6781,191,
                 6745,197,6367,199,6347,209],
                [7535,1091,7527,1107,7537,1157,7555,1189,7579,1269,7595,1291,7661,1445,7795,1683,7871,1775,7883,1775,8001,1663,
                 8005,1645,7859,1415,7807,1319,7703,1067,7683,1055],
                [8449,141,8433,181,8423,513,8411,523,8257,533,8247,539,8235,569,8235,681,8243,695,8303,709,8353,703,
                 8401,711,8421,737,8411,1335,8403,1349,8371,1369,8209,1419,8203,1435,8207,1509,8223,1585,8235,1593,8341,1571,
                 8657,1449,8675,1453,8717,1497,8749,1493,8901,1417,9039,1319,9169,1319,9175,1339,9159,1361,9029,1473,8825,1593,
                 8647,1663,8645,1679,8681,1743,8715,1779,8737,1781,8931,1701,9067,1621,9223,1495,9327,1391,9385,1321,9405,1315,
                 9509,1317,9515,1323,9509,1363,9483,1389,9465,1429,9331,1579,9269,1631,9163,1703,8989,1793,8987,1807,9001,1833,
                 9073,1921,9095,1925,9267,1831,9395,1735,9531,1591,9625,1461,9699,1327,9727,1313,9779,1313,9797,1323,9803,1339,
                 9799,1477,9783,1625,9761,1715,9735,1735,9693,1747,9465,1751,9455,1759,9453,1779,9479,1909,9495,1923,9775,1921,
                 9813,1915,9873,1885,9923,1807,9949,1719,9985,1381,9989,1183,9937,1169,9889,1175,9845,1169,9261,1169,9225,1163,
                 9217,1155,9217,1139,9257,1075,9279,1057,9303,1053,10021,1047,10039,1037,10049,1007,10045,927,10037,919,10005,913,
                 9851,909,8773,917,8759,927,8759,1037,8767,1051,9023,1055,9061,1061,9065,1081,9013,1153,8963,1201,8819,1301,
                 8763,1315,8741,1259,8695,1263,8643,1283,8615,1281,8599,1259,8609,733,8627,709,8711,709,8741,703,8751,693,
                 8753,551,8737,531,8631,525,8615,513,8609,419,8615,187,8609,151,8593,139],
                [8873,201,8867,223,8857,771,8867,803,8953,809,9901,805,9921,789,9935,483,9935,285,9925,203,9859,193,
                 9415,189,9375,195,9283,189,8895,193],
                [9757,583,9751,667,9741,679,9717,683,9065,685,9051,681,9033,659,9033,587,9049,567,9075,561,9699,561,
                 9745,567],
                [9035,353,9047,331,9065,325,9733,327,9759,349,9759,421,9749,437,9735,443,9667,449,9081,447,9051,443,
                 9037,427],
            ])
            // Kokusai-tenjijo
            rinkaiOutline(ctx,862,252,[
                [627,217,553,211,529,223,463,307,443,323,437,341,413,361,303,503,243,569,235,567,227,553,
                 231,235,217,221,189,217,155,219,139,227,135,509,129,531,133,607,127,979,133,989,195,991,
                 219,981,227,701,247,667,263,655,279,629,293,621,305,621,325,637,337,665,355,683,395,753,
                 423,785,449,837,493,893,503,921,541,971,561,987,587,993,643,989,651,983,651,967,635,951,
                 625,923,583,873,553,815,507,755,465,681,391,581,377,545,381,531,425,483,449,445,505,389,
                 517,367,575,307,599,269,631,231],
                [995,421,931,423,891,431,827,459,803,485,785,495,759,523,723,585,703,639,697,705,697,767,
                 725,865,747,901,801,955,841,979,889,995,921,995,935,1003,959,1005,1065,981,1149,931,1189,881,
                 1215,835,1227,803,1237,737,1231,623,1199,539,1157,489,1093,445,1043,427],
                [991,491,1031,499,1051,519,1077,533,1107,571,1135,655,1135,749,1127,789,1109,835,1089,867,1047,907,
                 985,929,935,927,875,905,827,853,799,771,795,713,801,647,827,571,875,521,921,497],
                [1375,177,1367,195,1359,467,1363,547,1353,821,1357,979,1369,989,1415,991,1439,989,1449,979,1455,791,
                 1479,747,1497,733,1511,731,1553,779,1561,805,1591,827,1601,855,1679,969,1703,985,1799,987,1801,973,
                 1781,939,1673,799,1657,765,1619,727,1589,675,1595,639,1655,581,1687,539,1717,515,1721,503,1765,457,
                 1771,441,1765,435,1727,431,1673,439,1481,661,1465,669,1457,659,1459,185,1447,175,1421,169],
                [2347,433,2273,433,2259,443,2249,807,2231,851,2193,889,2167,907,2123,921,2057,913,2017,881,1997,851,
                 1981,797,1983,757,1977,727,1977,661,1983,647,1981,455,1971,439,1959,435,1905,433,1893,441,1883,519,
                 1887,573,1881,703,1889,845,1913,917,1935,945,1979,981,2041,1001,2119,999,2197,963,2245,917,2259,923,
                 2263,967,2271,983,2295,989,2345,981,2353,667,2353,443],
                [2791,437,2711,417,2643,419,2585,437,2567,455,2539,469,2507,509,2491,561,2493,615,2505,641,2529,675,
                 2555,697,2601,723,2613,723,2663,747,2705,773,2727,799,2737,847,2727,881,2707,903,2675,919,2637,927,
                 2597,925,2499,899,2487,907,2477,929,2473,963,2477,969,2573,999,2681,995,2755,969,2805,925,2825,887,
                 2835,823,2821,763,2807,743,2755,697,2693,663,2635,645,2601,615,2585,579,2589,537,2633,497,2665,489,
                 2725,491,2765,507,2795,507,2809,477,2805,445],
                [2971,457,2963,467,2963,481,2983,517,3031,499,3117,485,3155,489,3191,501,3221,523,3241,547,3249,579,
                 3249,623,3241,633,3173,633,3087,649,3045,669,3017,675,2979,699,2927,763,2911,817,2913,867,2927,919,
                 2965,967,3017,989,3055,997,3141,991,3199,963,3235,935,3253,939,3263,975,3273,985,3341,983,3349,963,
                 3347,589,3313,491,3295,469,3247,437,3179,419,3113,417,3061,423],
                [3239,703,3249,715,3253,759,3249,823,3225,869,3199,897,3135,923,3109,927,3069,921,3033,895,3013,859,
                 3011,811,3021,779,3049,743,3069,729,3091,727,3119,711,3197,701],
                [3591,427,3525,431,3513,439,3507,457,3499,965,3513,985,3587,983,3599,961,3603,877,3599,769,3605,701,
                 3601,581,3609,475,3603,445],
                [3543,209,3511,233,3501,259,3505,285,3515,309,3533,321,3587,319,3613,295,3617,251,3607,231,3571,211],
                [3711,663,3719,699,3737,709,3977,709,3993,699,3997,687,3993,649,3971,635,3941,641,3913,635,3877,641,
                 3835,635,3753,637,3723,643],
                [4207,305,4153,319,4141,329,4129,417,4121,425,4059,429,4051,441,4049,475,4059,497,4121,503,4137,545,
                 4129,571,4133,603,4127,839,4137,903,4157,945,4193,981,4221,983,4251,995,4305,997,4341,989,4361,975,
                 4365,933,4355,917,4291,915,4267,907,4231,863,4225,783,4229,519,4237,507,4257,497,4359,497,4375,483,
                 4377,447,4369,431,4345,425,4265,429,4245,425,4231,405,4231,315,4225,305],
                [4605,433,4555,461,4513,501,4483,545,4453,621,4439,681,4439,761,4459,837,4481,883,4509,919,4565,963,
                 4603,983,4663,995,4747,999,4777,989,4819,989,4885,963,4893,943,4883,907,4873,897,4775,917,4717,919,
                 4649,907,4607,887,4573,855,4553,823,4537,773,4539,733,4553,723,4917,721,4927,711,4931,693,4931,615,
                 4913,555,4899,535,4889,505,4853,463,4799,429,4765,415,4665,415],
                [4539,627,4543,603,4581,541,4615,507,4665,485,4709,481,4755,489,4799,521,4809,545,4829,569,4831,637,
                 4821,651,4557,651,4541,643],
                [5463,459,5429,435,5393,419,5365,413,5275,417,5211,441,5189,467,5159,493,5151,493,5141,477,5139,443,
                 5129,431,5111,425,5083,429,5063,425,5055,431,5049,465,5047,923,5041,947,5043,967,5053,981,5129,981,
                 5145,967,5149,651,5157,601,5177,555,5231,509,5261,497,5295,493,5335,495,5383,521,5399,539,5419,581,
                 5425,715,5421,967,5433,981,5507,981,5517,973,5523,945,5523,579,5499,509],
                [5783,427,5715,425,5707,433,5697,491,5687,1015,5675,1059,5655,1097,5621,1127,5545,1157,5539,1171,5541,1205,
                 5551,1219,5565,1225,5623,1217,5665,1201,5713,1171,5751,1129,5775,1073,5791,959,5795,811,5793,619,5799,445],
                [5727,207,5697,247,5697,287,5723,317,5775,317,5807,289,5809,245,5795,219,5781,209],
                [6041,423,5971,423,5961,429,5957,441,5949,961,5963,977,6037,977,6049,965,6059,459,6053,433],
                [6003,205,5963,225,5951,255,5951,279,5967,307,5995,319,6019,321,6043,311,6061,291,6069,253,6065,235,
                 6051,217,6023,205],
                [6315,425,6243,425,6231,439,6217,1013,6201,1075,6177,1105,6151,1127,6089,1143,6075,1153,6075,1207,6089,1223,
                 6149,1217,6231,1179,6289,1111,6311,1059,6321,987,6323,747,6329,681,6325,521,6331,439],
                [6297,201,6267,205,6237,221,6227,235,6225,279,6251,313,6275,317,6311,311,6329,295,6339,275,6339,253,
                 6325,213],
                [6773,409,6655,415,6587,441,6565,461,6535,477,6511,501,6473,555,6449,633,6443,685,6447,769,6469,845,
                 6519,915,6569,959,6609,969,6635,983,6727,991,6837,965,6845,953,6861,949,6883,933,6929,885,6981,793,
                 6991,727,6991,667,6981,589,6963,543,6935,501,6897,463,6855,435],
                [6753,479,6807,501,6855,553,6871,587,6889,665,6881,769,6871,807,6821,873,6785,899,6741,911,6689,915,
                 6621,889,6601,861,6583,849,6577,831,6565,819,6547,741,6549,657,6561,603,6583,555,6621,515,6653,493,
                 6673,491,6695,479],
            ])
        }
        if previous && osaki {
            ctx.setFillColor(muted.cgColor)
            rinkaiOutline(ctx,22,148,[
                [533,161,529,165,527,225,515,245,513,259,529,283,527,299,517,313,517,327,529,347,529,425,
                 541,441,545,457,599,495,657,493,683,479,715,479,727,475,735,467,745,463,783,425,785,413,
                 799,393,797,355,789,351,779,351,769,359,767,371,757,383,749,407,711,449,595,449,585,445,
                 563,423,559,415,559,347,553,331,559,313,559,167,549,159],
                [1029,211,993,247,993,275,977,297,977,311,981,321,981,335,977,345,977,381,981,387,981,397,
                 977,405,977,425,997,445,1013,447,1033,463,1067,461,1103,425,1107,415,1115,407,1121,381,1135,359,
                 1135,327,1151,301,1153,271,1165,251,1167,229,1185,209,1197,209,1211,219,1225,217,1243,223,1255,223,
                 1265,233,1265,249,1279,269,1281,293,1287,309,1281,327,1281,391,1243,431,1223,433,1203,447,1179,449,
                 1153,473,1185,495,1195,493,1211,479,1257,477,1279,455,1283,441,1311,409,1311,393,1327,377,1327,265,
                 1311,249,1311,231,1289,209,1267,195,1255,193,1241,179,1223,177,1207,165,1193,161,1133,161,1109,177,
                 1083,177,1051,207],
                [1099,209,1121,233,1121,325,1105,343,1105,361,1089,377,1089,395,1085,407,1069,417,1031,417,1003,393,
                 1007,371,1007,341,1003,333,1003,321,1007,311,1007,281,1063,223,1075,221,1091,209],
                [1581,179,1559,193,1547,207,1527,211,1489,263,1489,301,1473,327,1473,345,1485,361,1485,395,1499,409,
                 1503,429,1529,447,1539,449,1551,457,1563,457,1579,447,1597,447,1611,439,1619,409,1627,395,1621,385,
                 1621,377,1627,371,1637,369,1647,359,1661,321,1663,247,1667,239,1701,209,1719,207,1731,209,1743,219,
                 1761,227,1773,239,1779,251,1779,259,1793,279,1793,295,1803,309,1803,321,1793,341,1795,371,1793,377,
                 1779,389,1773,401,1761,413,1749,419,1721,449,1703,449,1671,461,1657,463,1651,467,1649,475,1663,491,
                 1671,495,1701,495,1721,479,1749,479,1765,465,1785,461,1791,453,1793,439,1823,409,1823,373,1829,359,
                 1825,325,1835,311,1835,297,1823,281,1821,253,1807,231,1769,193,1753,193,1737,177,1701,177,1677,171,
                 1649,175,1633,167,1621,167,1607,177],
                [1623,217,1633,229,1633,251,1639,263,1633,281,1633,307,1629,327,1615,347,1613,361,1601,369,1599,375,
                 1561,413,1531,415,1517,399,1509,395,1503,373,1503,339,1519,313,1521,285,1535,263,1573,225,1593,223,
                 1607,217],
                [2035,195,2017,219,2019,249,2027,261,2027,267,2019,277,2013,295,2001,311,2001,327,1987,349,1987,369,
                 1995,387,1995,409,2003,435,2009,443,2027,449,2039,463,2089,463,2119,431,2135,427,2141,419,2143,409,
                 2159,391,2159,375,2175,357,2175,331,2191,309,2191,279,2213,261,2219,261,2235,271,2249,271,2265,287,
                 2275,289,2285,297,2289,309,2289,331,2295,343,2289,363,2289,407,2263,429,2245,435,2229,449,2189,449,
                 2169,453,2151,469,2151,475,2161,489,2169,495,2221,495,2231,491,2245,479,2261,479,2277,465,2289,459,
                 2335,407,2335,357,2325,335,2329,309,2319,295,2319,279,2279,241,2269,239,2247,225,2235,211,2217,209,
                 2207,199,2205,173,2197,163,2183,161,2165,185,2161,201,2153,209,2133,211,2119,225,2071,225,2043,195],
                [2037,337,2045,335,2055,339,2063,347,2065,359,2081,375,2085,391,2093,405,2091,411,2081,419,2071,423,
                 2055,423,2039,417,2033,411,2031,391,2019,375,2019,361],
                [2139,261,2151,279,2145,297,2145,313,2127,335,2107,335,2097,323,2089,297,2091,287,2101,273,2121,271,
                 2133,261],
            ])
            rinkaiOutline(ctx,22,190,[
                [1247,247,1239,241,1187,239,859,241,841,227,823,225,801,203,799,167,771,147,759,147,745,159,
                 723,165,721,185,697,225,673,227,629,241,601,241,585,235,503,235,471,241,455,239,441,231,
                 411,227,299,225,281,229,259,259,259,267,269,283,267,297,279,319,679,319,707,347,705,377,
                 679,401,357,401,341,415,337,423,337,763,341,775,379,799,407,793,471,799,523,789,535,797,
                 587,799,597,805,601,817,593,841,569,863,549,867,519,897,501,899,489,913,471,915,427,959,
                 407,961,387,975,365,979,353,989,333,995,311,1009,293,1009,275,1025,271,1043,291,1083,315,1105,
                 357,1103,377,1087,395,1085,409,1071,423,1071,441,1055,457,1055,501,1009,523,1005,535,991,547,989,
                 571,973,615,927,651,903,661,881,677,879,689,867,699,865,717,889,721,909,719,1125,727,1135,
                 793,1135,799,1129,801,1107,811,1093,811,1083,801,1067,799,943,805,923,801,899,811,887,815,871,
                 823,863,831,863,857,879,889,907,907,913,953,961,971,975,987,977,1031,1021,1051,1025,1061,1037,
                 1079,1043,1113,1071,1129,1071,1181,1101,1211,1101,1247,1065,1247,1047,1253,1031,1239,1013,1223,1009,1207,993,
                 1183,991,1159,977,1133,975,1095,949,1079,945,1065,931,1047,929,1017,899,999,897,967,869,947,861,
                 911,827,911,821,935,799,1151,797,1175,785,1197,763,1199,747,1183,727,1183,423,1159,405,1145,401,
                 825,401,803,375,799,357,811,337,839,319,1161,319,1175,325,1225,319,1245,303,1253,281,1253,263],
                [421,517,431,505,431,489,441,479,681,479,703,497,707,531,697,545,665,561,471,561,457,547,
                 439,545,423,527],
                [721,667,719,685,703,703,679,707,663,721,473,721,451,707,439,705,431,697,431,663,447,643,
                 475,627,485,627,501,637,513,637,535,625,651,623,677,637,697,639],
                [799,665,825,637,849,629,863,629,889,639,1061,637,1089,643,1105,663,1105,679,1091,693,1089,711,
                 1077,721,843,721,801,687],
                [1105,505,1103,531,1077,561,823,561,815,553,813,493,825,479,1075,477,1085,481],
                [1617,839,1617,871,1643,895,1831,895,1841,903,1847,917,1841,935,1841,965,1825,983,1825,999,1803,1023,
                 1763,1041,1679,1039,1665,1047,1665,1085,1689,1119,2051,1119,2075,1103,2099,1109,2119,1103,2311,1103,2333,1089,
                 2371,1087,2399,1101,2427,1103,2471,1149,2487,1151,2505,1135,2521,1135,2543,1113,2543,1089,2525,1061,2427,963,
                 2385,927,2383,917,2407,895,2597,895,2607,887,2607,855,2597,835,2571,827,2541,833,2511,819,2425,817,
                 2409,823,2375,823,2361,817,2215,817,2201,823,2189,819,2151,823,2107,817,1637,817],
                [1647,331,1649,387,1639,405,1639,417,1649,439,1643,489,1649,501,1649,537,1655,543,1719,543,1727,535,
                 1727,513,1733,491,1729,477,1729,405,1751,383,1799,383,1819,367,1863,367,1885,381,1897,381,1915,367,
                 2027,367,2057,383,2065,391,2067,403,2081,425,2081,599,2087,611,2103,623,2121,623,2139,609,2145,595,
                 2145,565,2157,547,2159,509,2147,485,2147,475,2159,441,2159,393,2169,383,2203,381,2221,369,2261,367,
                 2283,377,2299,367,2427,367,2455,383,2473,383,2497,407,2497,425,2511,445,2507,471,2511,495,2507,505,
                 2513,521,2533,541,2551,543,2575,509,2575,329,2567,321,2199,321,2185,317,2159,293,2159,279,2177,257,
                 2225,253,2243,241,2253,241,2271,253,2375,255,2419,245,2435,249,2463,245,2479,253,2501,255,2527,231,
                 2529,205,2525,195,2515,191,2443,183,2389,183,2337,193,2301,193,2277,181,2267,181,2243,193,2203,187,
                 2181,187,2159,193,2137,187,2103,187,2087,193,2039,193,2025,187,1983,191,1967,183,1957,183,1947,191,
                 1925,187,1907,193,1849,193,1835,187,1819,191,1767,191,1745,179,1725,179,1697,199,1695,225,1703,239,
                 1721,239,1741,253,1845,255,1865,253,1877,245,1893,249,1949,249,1963,243,2041,249,2065,263,2065,297,
                 2057,305,2039,307,2023,321,1815,321,1787,315,1739,321,1721,315,1701,315,1677,321,1659,319],
                [1697,695,1699,713,1719,735,2509,735,2523,727,2527,709,2527,681,2515,671,2469,667,2451,661,2419,669,
                 2389,663,2379,671,2361,667,2327,671,2307,657,2225,659,2195,673,2171,673,2151,657,2113,659,2085,669,
                 2075,669,2055,657,2011,663,1957,657,1735,659,1713,675],
                [1809,457,1809,469,1817,479,1831,479,1851,495,1887,493,1909,481,1947,489,1957,481,1977,479,1985,469,
                 1985,455,1977,447,1957,443,1945,449,1913,449,1895,433,1869,433,1845,449,1815,449],
                [1823,567,1823,579,1829,589,1855,593,1877,605,1889,605,1907,597,1979,591,1985,583,1985,571,1973,559,
                 1915,551,1879,551,1857,545,1833,549],
                [1917,1007,1919,999,1935,981,1935,967,1951,953,1969,917,1977,911,1995,909,2009,895,2105,895,2117,885,
                 2141,895,2315,895,2327,899,2343,919,2337,935,2321,951,2321,983,2327,1005,2321,1019,2313,1025,2249,1025,
                 2205,1035,2177,1031,2155,1041,2139,1041,2115,1025,2101,1027,2087,1041,2055,1041,2041,1035,1947,1041,1919,1017],
                [2231,453,2231,465,2241,477,2253,481,2279,479,2293,485,2311,479,2393,479,2401,467,2399,455,2393,449,
                 2377,449,2363,443,2345,449,2303,449,2275,443],
                [2239,573,2241,585,2251,593,2275,601,2303,603,2333,591,2393,591,2401,581,2395,561,2373,549,2359,551,
                 2343,545,2283,545,2261,561,2251,559,2243,563],
            ])
            rinkaiOutline(ctx,22,274,[
                [439,177,415,179,397,187,343,193,327,205,309,211,273,247,273,277,261,299,261,325,273,345,
                 275,379,299,385,327,413,347,417,357,429,389,431,425,459,439,463,465,487,467,511,475,527,
                 475,537,465,553,463,579,435,607,371,611,263,609,259,619,297,655,393,657,451,653,473,639,
                 493,619,499,601,527,567,527,507,511,489,511,471,499,455,495,439,467,419,441,417,425,401,
                 409,401,393,385,377,381,359,369,329,337,313,337,303,327,303,315,317,291,321,269,343,241,
                 373,239,393,223,419,223,443,235,457,233,465,237,483,237,493,229,493,211,473,193,459,193],
                [637,163,627,171,623,195,609,215,609,323,619,341,619,353,609,375,609,499,615,517,609,535,
                 609,629,629,653,647,655,669,627,671,561,665,519,671,505,671,425,685,411,689,391,697,383,
                 711,383,729,367,807,367,833,393,833,409,839,423,837,437,847,453,839,495,847,513,849,635,
                 859,647,875,649,879,643,879,619,891,599,885,561,895,537,895,427,879,407,877,381,863,359,
                 843,339,825,333,809,321,745,321,725,337,677,337,669,325,671,265,655,245,655,207,661,183,
                 653,165],
                [1019,335,1009,341,1003,373,1009,395,1009,469,993,491,993,515,999,535,997,549,1009,571,997,613,
                 1011,637,1033,655,1049,635,1039,587,1045,569,1043,553,1055,533,1053,517,1045,507,1045,495,1055,473,
                 1055,453,1041,429,1041,413,1055,393,1055,363,1037,339],
                [1007,211,1003,219,1009,231,1009,247,1019,255,1037,251,1041,239,1039,215,1033,209],
                [1387,339,1367,337,1349,325,1311,323,1285,337,1257,337,1237,353,1209,353,1193,337,1175,337,1169,343,
                 1169,379,1159,401,1165,439,1155,453,1153,469,1169,489,1169,585,1163,603,1169,615,1169,635,1183,651,
                 1195,653,1199,649,1201,625,1211,595,1205,573,1211,539,1199,521,1199,475,1215,453,1217,413,1239,383,
                 1255,379,1269,367,1335,367,1373,399,1377,423,1393,439,1395,627,1415,645,1435,631,1439,619,1439,555,
                 1427,535,1427,521,1439,503,1433,475,1439,455,1439,427,1423,407,1421,375],
                [1609,337,1537,409,1537,439,1521,459,1523,475,1531,485,1523,525,1535,543,1539,579,1553,601,1593,639,
                 1609,639,1623,655,1717,657,1747,653,1771,637,1819,583,1825,557,1839,537,1839,455,1821,437,1817,423,
                 1819,409,1781,355,1753,337,1735,335,1717,321,1659,321,1639,337],
                [1701,355,1719,367,1751,371,1759,381,1765,407,1793,439,1793,541,1773,577,1723,623,1653,625,1623,609,
                 1583,569,1583,509,1579,489,1567,473,1567,455,1581,435,1583,407,1607,383,1635,367,1665,367,1691,355],
                [1943,337,1935,349,1937,475,1923,499,1923,509,1933,523,1927,559,1937,579,1931,599,1931,617,1937,633,
                 1955,645,1965,643,1973,633,1967,617,1967,517,1973,505,1971,491,1983,467,1983,425,1999,407,1999,391,
                 2035,367,2121,367,2141,383,2145,393,2161,409,2161,649,2167,655,2201,655,2207,649,2207,443,2191,409,
                 2175,391,2175,375,2153,353,2127,337,2037,337,2023,349,2007,353,1995,367,1989,367,1961,337],
                [2423,321,2409,325,2375,349,2359,353,2321,391,2319,403,2305,423,2303,467,2291,485,2293,533,2305,551,
                 2307,587,2375,655,2387,657,2409,671,2485,671,2507,655,2521,655,2607,569,2607,537,2613,521,2613,503,
                 2607,489,2607,423,2591,409,2587,393,2565,371,2559,359,2537,339,2497,335,2459,321],
                [2409,367,2489,367,2529,393,2559,445,2561,549,2545,569,2541,593,2499,623,2427,625,2409,609,2391,609,
                 2351,569,2349,525,2335,501,2337,461,2351,441,2351,423],
                [3165,391,3153,379,3147,361,3127,353,3111,337,3087,337,3065,331,3015,337,2977,381,2969,381,2953,369,
                 2935,369,2919,353,2905,349,2889,337,2805,337,2777,353,2751,355,2743,353,2733,339,2723,337,2705,359,
                 2705,499,2699,519,2699,537,2705,551,2705,633,2715,641,2727,641,2749,611,2749,597,2737,579,2737,563,
                 2747,551,2751,537,2751,511,2745,491,2751,473,2751,409,2777,387,2795,381,2809,367,2873,367,2897,391,
                 2913,421,2913,613,2929,631,2933,643,2941,645,2955,639,2961,625,2957,555,2959,441,2975,425,2975,391,
                 2979,383,3015,383,3031,369,3041,367,3097,383,3119,413,3121,439,3133,459,3131,473,3137,493,3137,521,
                 3131,535,3131,553,3137,565,3135,643,3143,655,3161,655,3167,649,3167,523,3179,503,3183,483,3183,459,
                 3167,437],
                [3367,337,3351,349,3337,353,3319,369,3305,369,3283,397,3281,423,3265,443,3265,565,3281,583,3281,599,
                 3297,617,3321,635,3337,639,3349,653,3367,655,3387,671,3401,671,3415,665,3433,665,3445,671,3477,671,
                 3503,649,3503,639,3495,629,3471,627,3449,641,3403,641,3385,625,3371,625,3349,609,3335,609,3311,583,
                 3311,521,3321,511,3415,511,3431,505,3453,511,3481,511,3541,497,3551,489,3549,429,3523,391,3519,377,
                 3495,353,3479,351,3465,337,3423,337,3403,331],
                [3313,429,3329,405,3371,367,3445,367,3489,407,3489,425,3495,443,3481,465,3467,465,3445,481,3433,481,
                 3413,465,3335,465,3315,445],
            ])
        } else if osaki {
            ctx.setFillColor(rgb(1,0.98,0.96).cgColor)
            rinkaiOutline(ctx,1660,148,[
                [391,225,385,231,381,263,369,281,367,339,351,363,309,403,291,429,289,489,293,503,309,525,
                 327,527,343,541,393,545,405,553,411,553,423,545,459,545,469,547,485,557,491,557,511,545,
                 581,541,589,531,589,517,563,499,457,497,433,483,389,481,369,463,367,439,371,431,407,399,
                 421,399,441,383,455,383,473,367,503,367,525,351,563,349,573,341,577,331,577,315,573,307,
                 565,303,529,303,509,295,471,295,455,289,431,265,429,245,409,225],
                [791,209,785,217,785,231,805,253,835,257,863,279,835,303,789,307,781,317,769,325,769,347,
                 793,367,833,365,859,351,913,353,945,375,949,391,959,405,959,427,949,441,945,457,907,495,
                 887,497,869,513,829,515,807,533,807,539,823,549,843,549,869,543,917,543,937,527,955,525,
                 1003,481,1009,469,1009,461,1023,441,1021,365,1011,353,1003,335,959,297,959,245,945,229,933,223,
                 921,211,871,207],
                [1201,259,1187,273,1185,281,1197,297,1203,313,1213,301,1223,297,1323,299,1333,309,1333,317,1325,325,
                 1213,327,1205,335,1191,337,1185,343,1185,377,1191,383,1207,383,1217,393,1217,421,1201,439,1203,505,
                 1225,527,1237,527,1257,543,1289,543,1303,549,1321,549,1335,557,1353,559,1417,557,1439,539,1445,525,
                 1443,513,1433,499,1415,497,1397,481,1369,481,1355,487,1331,481,1287,481,1265,463,1263,435,1267,425,
                 1281,413,1273,395,1275,385,1281,379,1333,377,1345,381,1349,387,1349,401,1345,411,1359,421,1363,447,
                 1375,457,1385,457,1407,441,1409,405,1431,383,1451,381,1487,345,1485,337,1475,327,1471,313,1459,301,
                 1455,283,1455,249,1445,241,1389,239,1373,227,1351,223,1335,209,1321,209,1307,223,1283,239,1241,241,
                 1221,257],
                [1445,289,1445,303,1433,311,1379,309,1371,301,1373,289,1381,283,1429,281],
                [1851,323,1801,321,1767,289,1743,287,1731,293,1729,379,1725,391,1707,415,1687,417,1673,427,1655,433,
                 1633,455,1633,505,1657,539,1687,547,1699,557,1717,559,1737,553,1753,543,1765,529,1783,523,1799,511,
                 1863,513,1871,507,1871,487,1791,409,1791,401,1801,387,1825,381,1849,367,1865,367,1871,361,1877,343,
                 1863,335],
                [1699,443,1709,443,1715,453,1733,467,1733,477,1721,485,1709,501,1699,501,1691,489,1675,477,1675,467,
                 1687,459],
                [2113,209,2105,213,2097,223,2099,237,2121,241,2153,267,2165,271,2171,277,2171,283,2165,289,2137,289,
                 2119,305,2093,307,2073,319,2063,331,2063,341,2067,349,2075,353,2101,355,2131,365,2159,365,2187,351,
                 2231,351,2255,373,2263,391,2257,457,2233,481,2211,495,2195,499,2179,511,2137,513,2119,533,2119,539,
                 2125,543,2211,541,2223,531,2243,525,2265,511,2303,473,2303,459,2319,439,2319,361,2303,343,2303,327,
                 2283,307,2263,293,2251,291,2241,283,2241,275,2255,263,2255,231,2249,225,2233,225,2215,209],
            ])
            rinkaiOutline(ctx,1660,190,[
                [163,199,161,279,189,303,323,303,343,309,417,305,433,315,459,323,517,307,535,317,579,319,
                 593,327,585,335,565,339,491,339,459,333,405,349,393,349,377,337,363,337,345,353,281,353,
                 267,367,249,369,241,379,241,441,231,465,231,479,239,499,241,551,229,591,239,627,241,793,
                 257,813,279,815,299,831,439,831,477,857,477,871,439,913,411,927,379,959,359,961,347,975,
                 329,977,315,991,293,995,265,1025,249,1025,235,1039,219,1041,201,1057,187,1057,179,1063,175,1081,
                 177,1113,195,1131,215,1165,235,1169,295,1167,309,1153,327,1151,341,1137,361,1133,391,1105,411,1101,
                 423,1087,441,1085,473,1059,489,1055,535,1009,555,1005,585,975,613,973,629,977,641,997,641,1113,
                 655,1175,679,1199,759,1199,767,1191,769,1175,783,1159,783,1111,797,1091,799,985,805,973,821,963,
                 837,973,857,975,869,989,905,1009,953,1051,971,1057,985,1071,999,1071,1033,1103,1047,1103,1065,1119,
                 1079,1119,1093,1133,1111,1135,1129,1151,1159,1151,1177,1167,1193,1167,1207,1153,1221,1151,1231,1143,1235,1129,
                 1263,1095,1263,1063,1259,1055,1223,1025,1207,1023,1193,1009,1177,1009,1159,993,1129,993,1115,979,1099,977,
                 1081,961,1069,959,1039,941,1015,917,997,911,943,855,949,847,967,843,985,831,1121,829,1145,815,
                 1161,815,1183,793,1187,777,1199,761,1189,709,1199,691,1199,489,1193,473,1197,437,1183,407,1185,379,
                 1157,353,1093,353,1067,339,1019,337,999,353,941,351,919,337,869,339,859,331,859,325,883,313,
                 899,317,919,313,947,315,985,303,1017,303,1031,309,1049,309,1063,303,1217,301,1247,281,1247,267,
                 1263,247,1263,203,1243,179,1111,175,1099,167,1047,171,1033,163,997,163,965,171,953,163,823,161,
                 783,137,781,117,761,97,729,83,701,81,677,97,663,97,657,103,655,121,615,161,435,163,
                 415,171,395,167,355,171,333,165,303,175,247,171,231,177,187,177],
                [405,677,425,659,437,655,457,655,479,669,497,669,521,655,593,657,609,671,607,685,589,697,
                 547,705,507,705,483,689,457,695,423,695,411,689],
                [415,503,443,479,567,479,577,487,583,501,573,515,551,529,519,529,497,519,485,519,477,527,
                 467,527,451,515,431,513],
                [829,495,841,479,907,479,939,493,949,493,967,483,989,505,981,513,953,509,923,513,841,513,
                 831,505],
                [831,671,847,657,1015,655,1027,667,1031,681,1011,703,997,703,981,689,939,689,913,703,871,705,
                 835,687],
                [1377,201,1377,281,1393,301,1431,317,1549,313,1569,305,1611,305,1627,315,1657,319,1705,317,1721,305,
                 1761,303,1791,317,1807,319,1817,317,1831,305,1893,317,1913,317,1925,309,1935,309,1955,317,2007,319,
                 2027,307,2059,303,2441,303,2457,297,2473,281,2479,263,2481,223,2479,215,2439,177,2057,177,2039,161,
                 2023,161,2001,139,1999,107,1975,81,1895,81,1861,111,1855,139,1831,161,1771,161,1751,175,1701,175,
                 1685,171,1677,175,1417,177,1399,183],
                [1703,853,1677,847,1657,833,1639,833,1623,849,1607,851,1571,887,1555,917,1467,1007,1447,1021,1433,1025,
                 1395,1061,1391,1085,1395,1115,1433,1151,1459,1153,1511,1151,1545,1119,1559,1119,1677,1001,1681,981,1709,953,
                 1713,933,1727,921,1725,877],
                [2329,385,2057,385,2041,375,2015,383,1953,375,1941,381,1913,385,1545,385,1507,405,1499,489,1491,503,
                 1489,527,1491,545,1503,565,1495,593,1499,611,1495,629,1499,671,1489,697,1489,725,1505,745,1507,779,
                 1545,799,1831,799,1859,829,1859,891,1871,911,1873,951,1859,995,1857,1047,1847,1057,1817,1063,1787,1061,
                 1767,1073,1709,1073,1689,1087,1679,1101,1681,1173,1703,1199,1719,1201,1737,1215,1909,1215,1929,1199,1943,1199,
                 1997,1145,1999,1015,2015,983,2015,921,2001,897,1999,855,2017,819,2039,799,2183,799,2195,803,2217,799,
                 2295,799,2311,785,2343,783,2351,777,2353,753,2367,725,2367,475,2353,431,2351,407],
                [1647,537,1657,527,1677,525,1695,513,2199,511,2227,539,2231,565,2227,581,2227,645,2221,655,2199,659,
                 2185,671,2103,667,2083,673,2021,667,1995,673,1967,659,1927,663,1913,671,1895,671,1883,663,1855,671,
                 1743,671,1719,657,1657,657,1647,647],
                [2165,835,2113,889,2115,907,2127,917,2133,935,2147,955,2207,1015,2221,1033,2225,1047,2263,1085,2281,1089,
                 2309,1115,2327,1119,2343,1135,2371,1149,2407,1151,2445,1115,2449,1095,2463,1081,2461,1061,2395,995,2363,975,
                 2333,933,2233,833,2197,821],
                [2675,1115,2713,1151,2805,1151,2825,1135,2851,1135,2871,1119,2887,1117,2905,1103,2923,1101,2937,1087,2955,1085,
                 2969,1071,2983,1071,3087,967,3089,951,3119,919,3119,905,3133,891,3135,873,3151,855,3151,839,3167,807,
                 3167,763,3181,745,3183,653,3195,635,3209,621,3221,619,3241,607,3543,605,3569,579,3569,523,3563,489,
                 3547,481,3411,479,3391,471,3369,479,3313,479,3289,467,3241,479,3143,479,3113,467,3029,471,3021,475,
                 2987,467,2931,467,2893,475,2861,469,2841,479,2823,479,2809,467,2775,467,2751,479,2635,481,2627,485,
                 2595,519,2593,549,2609,585,2633,607,2953,609,2965,617,2997,611,3025,627,3041,647,3039,713,3027,735,
                 3025,791,3011,807,3009,825,2993,841,2991,859,2965,889,2959,907,2919,945,2905,945,2869,977,2851,977,
                 2825,993,2807,995,2795,1007,2775,1011,2759,1025,2729,1025,2705,1039,2681,1045,2671,1067],
                [2689,239,2691,257,2703,279,2729,303,3445,303,3471,279,3471,199,3449,177,2731,177,2705,199,2703,217],
                [3871,145,3851,157,3825,189,3825,1095,3841,1127,3853,1135,3975,1133,3995,1119,4055,1119,4073,1105,4117,1103,
                 4137,1089,4181,1087,4201,1071,4215,1071,4231,1057,4249,1055,4269,1041,4283,1037,4297,1023,4311,1023,4329,1007,
                 4343,1007,4359,991,4395,973,4425,943,4441,941,4509,873,4513,855,4561,805,4577,773,4591,759,4591,745,
                 4605,731,4607,713,4621,699,4625,677,4651,647,4655,631,4685,577,4687,541,4703,519,4705,477,4695,453,
                 4667,449,4645,433,4611,433,4601,437,4593,455,4577,473,4575,491,4561,505,4559,523,4547,535,4543,563,
                 4529,583,4527,603,4513,617,4511,635,4501,643,4479,683,4467,693,4463,713,4419,757,4417,773,4409,783,
                 4373,803,4311,865,4301,867,4281,881,4267,881,4247,897,4233,897,4217,913,4199,915,4185,929,4167,931,
                 4151,945,4119,947,4101,961,4053,961,4029,975,4007,975,3981,951,3983,921,3969,889,3967,181,3959,165,
                 3945,161,3925,145],
                [5065,563,5035,561,4993,599,4993,615,4979,639,4975,721,4961,743,4959,769,4947,787,4945,807,4929,825,
                 4929,855,4915,869,4913,887,4899,901,4895,923,4865,953,4865,965,4847,989,4849,1017,4905,1071,4921,1071,
                 4933,1077,4945,1075,4991,1031,5003,1015,5007,1001,5023,985,5037,957,5039,937,5055,919,5055,889,5069,873,
                 5071,855,5087,835,5087,809,5103,777,5105,707,5119,677,5119,601,5103,579],
                [5781,81,5671,81,5633,119,5633,133,5617,153,5617,231,5633,265,5649,283,5649,297,5623,321,5431,319,
                 5407,301,5391,281,5389,239,5377,217,5375,167,5351,145,5273,145,5249,169,5249,265,5235,291,5233,311,
                 5223,321,4955,321,4917,337,4879,335,4865,343,4863,369,4851,395,4867,429,4889,447,5195,449,5211,459,
                 5237,465,5243,471,5249,489,5251,1063,5263,1081,5265,1117,5277,1133,5347,1137,5375,1113,5375,1049,5389,1025,
                 5385,995,5389,985,5391,905,5385,867,5389,859,5391,713,5385,675,5391,647,5391,471,5399,463,5415,463,
                 5433,447,5683,447,5701,443,5721,431,5735,431,5743,423,5743,329,5805,267,5811,249,5823,233,5823,137,
                 5809,123,5807,105],
                [5565,561,5535,587,5537,615,5531,631,5531,649,5537,665,5537,711,5553,747,5555,781,5567,799,5569,839,
                 5585,857,5587,889,5601,903,5603,915,5631,951,5633,983,5647,997,5651,1017,5685,1053,5715,1071,5737,1055,
                 5751,1055,5767,1041,5783,1039,5807,1015,5805,989,5775,951,5775,937,5761,923,5759,905,5729,867,5727,841,
                 5713,827,5711,809,5695,791,5695,761,5679,743,5679,697,5663,679,5663,635,5649,617,5645,581,5625,561],
                [5687,143,5721,133,5737,143,5749,143,5759,151,5767,203,5753,225,5707,227,5683,215,5673,181,5679,151],
                [6943,585,6917,559,6599,559,6569,547,6551,547,6527,559,6487,559,6477,555,6423,561,6231,559,6219,555,
                 6131,559,6113,553,6093,559,5961,561,5951,571,5953,597,5947,615,5947,649,5953,677,5963,687,6901,687,
                 6933,669,6941,659],
                [7441,113,7415,115,7395,129,7367,129,7361,135,7359,153,7345,171,7345,823,7351,839,7351,857,7359,871,
                 7361,999,7355,1015,7355,1033,7361,1049,7361,1113,7389,1137,7449,1135,7471,1113,7473,631,7485,617,7485,589,
                 7495,575,7571,575,7593,591,7609,591,7629,607,7641,607,7663,621,7685,623,7705,639,7719,639,7737,655,
                 7751,655,7765,669,7783,671,7799,687,7815,687,7833,703,7851,705,7863,719,7879,719,7893,733,7909,735,
                 7925,749,7943,751,7959,761,7969,761,7997,747,7999,715,8015,693,8011,671,7987,653,7987,647,8001,635,
                 7999,627,7993,623,7975,623,7947,593,7927,591,7899,561,7881,561,7869,545,7859,545,7843,561,7819,561,
                 7783,529,7769,529,7747,513,7725,513,7703,497,7685,495,7671,481,7641,481,7619,465,7593,465,7575,449,
                 7545,449,7531,435,7511,431,7487,409,7485,391,7471,373,7471,135,7449,115],
            ])
            rinkaiOutline(ctx,1660,274,[
                [4073,193,4035,213,4033,247,4043,255,4101,255,4121,271,4135,271,4161,301,4161,645,4171,655,4203,655,
                 4223,635,4229,587,4227,571,4239,551,4237,485,4225,465,4229,443,4225,407,4239,389,4237,367,4229,351,
                 4237,283,4247,271,4265,269,4281,255,4321,253,4343,241,4351,233,4351,217,4343,209,4329,209,4309,193],
                [4459,337,4387,403,4383,433,4369,455,4369,535,4385,553,4383,581,4399,599,4401,615,4425,639,4437,639,
                 4455,655,4471,657,4489,671,4585,669,4597,657,4615,655,4649,627,4665,621,4687,599,4689,587,4697,579,
                 4697,405,4679,385,4651,371,4617,337,4601,335,4581,321,4521,321,4503,335],
                [4507,383,4557,385,4569,395,4587,401,4609,427,4609,485,4615,501,4609,555,4591,587,4567,609,4521,609,
                 4503,597,4487,593,4449,529,4449,511,4461,491,4463,425],
                [4777,191,4753,215,4753,259,4737,281,4737,293,4753,313,4753,359,4735,385,4743,405,4741,575,4721,589,
                 4737,599,4737,613,4751,629,4757,653,4777,657,4805,655,4815,645,4817,629,4831,615,4831,551,4841,543,
                 4855,543,4863,549,4879,581,4927,635,4957,655,4989,653,5005,639,5009,621,4993,603,4989,583,4945,539,
                 4943,491,4927,461,4943,437,4943,423,4967,399,4977,395,4985,381,4985,339,4981,333,4937,335,4889,383,
                 4871,387,4849,405,4837,405,4831,395,4831,347,4815,327,4817,291,4825,269,4829,231,4817,219,4811,195,
                 4803,191],
                [5301,337,5257,337,5235,357,5233,377,5219,397,5217,423,5201,441,5201,473,5177,497,5167,491,5139,455,
                 5135,439,5121,419,5119,379,5101,357,5075,335,5023,335,5019,339,5013,369,5023,395,5023,407,5055,437,
                 5057,471,5073,489,5073,517,5087,533,5089,551,5105,567,5107,585,5121,601,5121,669,5105,697,5071,731,
                 5057,753,5055,773,5065,785,5083,789,5115,781,5181,715,5185,695,5199,681,5201,663,5215,647,5215,633,
                 5231,615,5231,589,5247,567,5249,541,5275,503,5277,491,5293,467,5295,439,5311,423,5311,347],
                [5449,321,5431,337,5415,337,5399,349,5381,355,5345,391,5345,405,5329,427,5329,533,5345,553,5347,571,
                 5361,585,5363,603,5415,653,5463,655,5479,669,5511,669,5531,655,5559,655,5579,639,5593,639,5631,599,
                 5631,585,5647,567,5649,545,5647,421,5631,393,5631,377,5609,355,5591,351,5577,337,5559,335,5545,321],
                [5543,383,5567,407,5571,429,5583,445,5585,549,5547,591,5523,595,5505,607,5485,609,5463,593,5445,591,
                 5425,563,5417,525,5423,501,5423,441,5439,423,5441,405,5465,383],
                [6115,195,6045,191,5837,193,5825,201,5823,225,5829,237,5879,239,5897,255,5919,257,5937,281,5939,601,
                 5951,613,5953,633,5961,639,5977,639,5997,617,6001,269,6013,257,6049,253,6071,241,6121,237,6127,229,
                 6127,209],
                [6253,323,6229,339,6179,389,6163,413,6159,457,6151,469,6155,493,6149,517,6161,539,6161,567,6195,603,
                 6211,633,6219,639,6249,641,6265,655,6377,653,6401,629,6399,617,6393,611,6283,609,6225,553,6225,541,
                 6247,511,6273,509,6297,495,6425,495,6431,489,6433,469,6431,393,6381,341,6361,337,6343,321],
                [6241,389,6279,367,6313,367,6329,379,6343,383,6353,393,6353,409,6359,421,6355,437,6343,449,6247,449,
                 6237,437],
                [6521,177,6497,203,6497,617,6505,635,6535,641,6559,617,6559,521,6571,483,6559,443,6569,389,6559,371,
                 6559,233,6545,217,6543,185,6533,177],
                [6715,321,6683,351,6663,355,6645,377,6641,393,6625,409,6625,567,6657,601,6657,613,6663,621,6679,623,
                 6697,639,6715,641,6729,655,6853,655,6877,635,6879,617,6875,611,6775,609,6729,589,6703,553,6703,519,
                 6713,511,6729,511,6751,497,6889,495,6911,469,6911,441,6897,411,6895,389,6883,375,6879,361,6855,337,
                 6841,337,6823,321],
                [6709,407,6729,381,6737,381,6761,367,6791,367,6829,399,6833,425,6807,449,6729,449,6717,437],
                [7175,321,7097,321,7077,337,6985,337,6977,343,6975,363,6961,377,6961,645,6977,667,6977,759,6987,769,
                 7009,767,7021,755,7025,669,7047,645,7061,643,7083,655,7145,653,7159,641,7191,639,7243,593,7261,571,
                 7265,549,7279,535,7279,441,7265,419,7263,391,7207,337,7195,337],
                [7097,367,7145,367,7159,371,7183,389,7185,407,7201,429,7201,551,7185,569,7181,583,7157,595,7143,609,
                 7105,607,7081,595,7041,555,7039,521,7023,499,7025,471,7037,457,7039,425,7055,407,7057,389,7065,383,
                 7081,381],
                [7415,323,7401,337,7383,339,7361,365,7349,371,7315,405,7313,421,7299,439,7299,457,7307,469,7301,501,
                 7313,519,7315,553,7345,585,7353,603,7367,607,7383,623,7411,637,7469,641,7527,639,7541,625,7563,621,
                 7597,579,7603,553,7629,515,7629,493,7615,471,7615,393,7579,355,7565,351,7545,337,7531,337,7511,321,
                 7459,319],
                [7471,357,7515,369,7551,405,7555,441,7569,457,7569,521,7555,549,7551,571,7529,591,7511,595,7495,609,
                 7443,609,7415,593,7391,567,7391,553,7375,519,7375,441,7391,407,7429,369,7455,365],
                [7959,273,7929,271,7899,303,7881,309,7865,321,7801,321,7781,337,7719,337,7699,353,7687,373,7695,397,
                 7681,425,7683,497,7697,521,7697,613,7715,637,7725,637,7741,611,7743,445,7759,423,7759,409,7783,383,
                 7807,369,7831,367,7853,349,7865,351,7877,365,7895,371,7921,413,7919,551,7923,603,7959,639,8007,639,
                 8013,635,8013,613,7967,567,7967,505,7955,485,7957,455,7951,429,7967,403,7969,373,7977,367,7993,367,
                 8009,361,8025,347,8025,341,8011,323,7967,297,7967,285],
            ])
            ctx.setFillColor(rgb(0.89,0.90,0.93).cgColor)
            rinkaiOutline(ctx,54,396,[
                [279,435,261,447,231,451,195,487,189,507,177,521,175,751,179,791,213,831,253,863,305,867,
                 367,863,407,839,447,789,449,527,447,519,433,505,429,487,391,451,361,447,343,435],
                [299,523,329,527,353,553,353,757,327,785,297,785,271,759,269,557,287,531],
                [391,35,367,57,367,129,363,143,365,179,355,201,355,215,363,231,369,341,377,349,425,349,
                 431,343,433,327,445,311,447,263,455,255,465,253,495,279,497,295,511,313,513,327,535,349,
                 587,349,605,331,605,325,591,309,587,283,561,247,559,219,591,183,591,173,603,147,605,121,
                 593,105,591,87,555,51,545,47,523,47,503,35],
                [447,121,459,109,503,111,513,119,515,147,503,161,459,163,447,151],
                [615,435,599,447,567,451,513,503,511,551,521,561,581,561,617,527,663,527,673,537,673,599,
                 625,651,623,659,595,685,585,703,531,759,529,773,513,791,499,827,509,843,511,855,525,865,
                 581,865,607,875,655,875,695,869,727,877,749,863,759,861,785,837,779,819,759,799,727,797,
                 707,787,661,785,653,775,653,765,683,731,687,713,765,631,767,617,781,599,779,523,765,493,
                 743,467,729,465,711,449,697,449,677,435],
            ])
            rinkaiOutline(ctx,1072,378,[
                [471,675,447,687,425,689,409,703,391,707,323,775,321,791,307,809,303,859,305,1205,317,1227,
                 323,1257,345,1283,407,1341,439,1345,461,1359,563,1359,583,1345,601,1343,617,1329,631,1327,687,1273,
                 701,1247,705,1209,717,1193,717,855,705,837,703,795,687,771,687,761,647,721,633,719,601,691,
                 585,689,567,675],
                [491,799,537,801,577,841,579,871,587,887,587,909,591,921,591,983,585,1003,591,1033,585,1067,
                 591,1097,589,1155,579,1175,575,1209,551,1233,535,1235,521,1247,505,1247,485,1233,473,1233,449,1209,
                 447,1195,431,1171,433,871,445,857,447,839,471,813],
                [613,51,595,71,593,105,595,503,607,533,619,543,679,543,697,527,703,515,703,379,725,355,
                 745,353,783,391,785,407,799,423,803,441,817,457,817,471,833,491,833,503,857,535,871,543,
                 941,541,957,523,959,509,943,485,943,473,927,455,925,439,911,423,911,409,897,393,893,373,
                 879,355,883,339,927,295,929,281,943,265,947,237,957,215,957,183,945,165,943,135,929,119,
                 925,103,885,69,855,63,841,51,833,49],
                [705,167,713,159,729,157,747,145,777,145,793,157,825,161,833,169,847,197,849,211,839,227,
                 807,257,719,259,703,245],
                [969,675,947,689,925,689,891,717,873,721,819,777,815,857,821,871,833,877,901,879,917,869,
                 971,811,989,799,1033,801,1047,813,1061,815,1071,823,1073,837,1087,855,1085,901,1073,921,1049,945,
                 1031,947,1017,959,1001,961,993,969,991,1043,1003,1065,1013,1071,1033,1073,1053,1087,1063,1087,1089,1113,
                 1095,1137,1089,1205,1061,1233,975,1235,965,1231,929,1193,927,1179,919,1169,903,1167,885,1155,827,1155,
                 801,1177,803,1225,815,1241,817,1257,833,1277,833,1287,855,1309,871,1313,909,1343,931,1343,955,1357,
                 979,1359,1079,1357,1095,1345,1113,1343,1129,1329,1149,1323,1199,1273,1211,1253,1217,1209,1229,1187,1229,1129,
                 1217,1113,1215,1083,1165,1011,1169,997,1197,967,1199,953,1213,933,1213,807,1201,793,1197,775,1131,707,
                 1111,703,1095,689,1067,687,1047,675],
            ])
            rinkaiOutline(ctx,2089,397,[
                [251,433,233,447,213,453,197,475,193,487,177,505,173,579,175,767,179,779,191,793,193,807,
                 235,849,249,849,263,861,327,861,345,849,357,849,391,831,409,813,417,789,429,775,429,519,
                 417,503,413,485,377,449,357,437,327,431],
                [295,513,315,515,337,537,339,559,337,753,325,769,315,771,279,769,257,741,257,551],
                [373,35,353,57,351,257,355,329,363,337,385,347,395,347,409,337,429,311,429,251,437,241,
                 443,241,479,279,483,297,507,329,537,349,565,337,575,321,571,309,559,295,555,275,545,263,
                 541,209,543,201,575,163,575,105,571,85,537,49,521,47,499,33],
                [433,115,449,105,489,111,499,127,495,153,483,161,441,161,431,149,429,123],
                [621,433,593,459,593,469,577,489,577,501,561,521,561,533,545,555,545,567,533,581,529,599,
                 515,617,511,645,485,677,479,699,467,711,467,775,487,797,493,799,613,799,637,821,639,839,
                 655,855,671,863,693,853,715,831,723,811,749,779,751,733,719,691,717,661,701,643,691,639,
                 645,643,631,669,627,695,621,703,603,707,591,697,591,669,607,647,609,631,623,615,623,601,
                 637,583,641,555,655,535,655,521,669,505,671,489,687,465,685,447,675,435],
            ])
        } else if previous {
            ctx.setFillColor(muted.cgColor)
            rinkaiOutline(ctx,22,148,[
                [405,163,385,183,383,189,385,215,381,225,373,233,369,247,369,297,305,359,305,377,291,397,
                 289,441,301,457,305,473,331,495,379,495,391,501,413,501,435,509,457,511,535,511,557,497,
                 581,493,587,487,587,473,575,455,567,449,407,449,391,443,381,435,359,433,351,425,351,391,
                 389,353,409,349,423,335,439,335,459,319,501,319,521,303,551,303,577,277,575,263,569,257,
                 553,257,539,251,507,257,455,257,431,233,431,183,411,163],
                [819,155,811,159,779,163,769,177,771,189,793,207,825,207,845,221,875,223,887,233,887,245,
                 855,257,791,259,777,271,759,273,737,295,735,305,737,313,743,319,825,319,839,313,853,315,
                 875,303,903,303,929,327,929,407,887,445,875,447,851,463,791,465,769,487,771,495,791,511,
                 859,511,871,507,887,495,905,495,919,491,939,477,959,455,961,449,987,423,991,409,991,311,
                 961,283,957,269,951,261,933,257,921,247,943,219,943,185,935,177,919,177,899,163,841,161,
                 827,155],
                [1173,211,1155,227,1151,243,1159,255,1175,255,1191,265,1239,269,1255,253,1355,253,1365,261,1365,269,
                 1357,275,1257,275,1243,291,1145,293,1137,305,1137,329,1143,335,1155,337,1167,347,1181,353,1187,365,
                 1185,375,1169,391,1167,437,1171,459,1183,469,1189,481,1199,491,1207,495,1239,495,1259,511,1361,511,
                 1379,505,1397,489,1395,477,1385,465,1369,465,1355,455,1343,455,1321,465,1289,465,1239,449,1215,423,
                 1215,405,1221,389,1211,365,1211,357,1229,343,1249,337,1271,339,1283,349,1303,351,1313,363,1313,377,
                 1335,399,1349,409,1355,409,1375,389,1375,345,1387,335,1419,333,1439,313,1441,307,1439,295,1419,275,
                 1401,273,1383,279,1373,269,1373,263,1379,255,1399,251,1411,237,1413,229,1407,213,1401,209,1367,209,
                 1353,195,1333,191,1321,177,1307,171,1289,177,1273,177,1261,193,1241,209],
                [1807,291,1755,289,1721,257,1699,257,1681,279,1679,367,1657,385,1637,385,1625,389,1617,397,1607,401,
                 1585,423,1585,473,1625,511,1689,511,1737,461,1767,463,1783,479,1807,477,1815,469,1819,459,1805,437,
                 1785,429,1777,421,1767,417,1727,375,1727,359,1743,339,1753,335,1797,335,1807,327,1819,309,1815,299],
                [1635,433,1651,429,1663,435,1667,443,1667,453,1657,465,1641,465,1633,459,1629,447],
                [2009,277,2001,287,1999,309,2011,321,2105,319,2121,307,2149,303,2169,319,2185,319,2193,327,2193,425,
                 2167,449,2153,449,2135,465,2087,465,2071,477,2055,481,2033,501,2033,507,2053,517,2071,511,2135,511,
                 2149,497,2165,495,2187,479,2199,479,2207,471,2211,457,2225,437,2239,425,2241,413,2249,403,2255,387,
                 2251,361,2239,341,2237,309,2199,273,2075,271,2023,273],
                [2033,183,2033,201,2039,207,2055,207,2075,223,2159,223,2185,229,2205,219,2205,213,2185,193,2175,189,
                 2167,181,2155,177,2119,177,2099,163,2059,161,2045,167],
            ])
            rinkaiOutline(ctx,22,190,[
                [181,131,167,151,167,161,175,179,177,219,199,239,481,239,517,243,529,249,543,249,561,241,
                 587,241,601,251,617,255,625,263,627,291,599,321,319,319,301,307,291,307,263,321,243,343,
                 241,617,227,639,227,657,241,681,241,711,235,725,239,743,265,767,489,767,497,775,499,787,
                 483,807,481,825,373,899,361,913,343,915,315,943,297,945,281,961,265,961,251,975,233,977,
                 215,993,201,993,185,1009,165,1011,161,1017,161,1049,173,1065,179,1083,203,1103,261,1103,279,1087,
                 321,1067,333,1057,359,1055,425,991,443,989,463,963,481,955,535,897,555,893,581,865,595,861,
                 607,867,611,877,609,901,625,919,625,1113,639,1131,663,1149,697,1149,719,1125,719,969,735,937,
                 733,857,741,847,749,847,761,859,779,865,903,989,921,991,951,1021,971,1025,1017,1067,1051,1073,
                 1081,1103,1147,1101,1165,1081,1171,1065,1191,1037,1191,1019,1161,993,1149,991,1129,977,1111,977,1095,961,
                 1063,959,1029,927,1017,925,983,901,967,897,953,883,935,879,865,815,841,779,853,767,1111,767,
                 1117,761,1119,681,1125,665,1123,651,1135,625,1135,601,1129,585,1129,567,1135,553,1135,361,1121,345,
                 1119,329,1111,321,921,321,895,305,885,307,871,321,777,321,739,295,737,277,757,255,781,239,
                 801,241,827,255,875,253,885,249,937,253,953,239,995,239,1015,253,1035,253,1071,243,1115,253,
                 1137,241,1191,239,1199,229,1199,163,1195,153,1187,147,1159,143,1059,143,1051,139,1025,143,1005,135,
                 947,135,911,145,889,131,865,143,849,143,829,135,763,131,751,121,751,107,735,89,735,71,
                 713,49,679,33,663,33,641,55,639,97,617,129],
                [335,619,357,593,385,591,405,581,423,589,501,591,517,585,535,589,615,591,625,601,625,647,
                 597,673,379,673,361,659,345,657,337,651],
                [345,439,359,415,615,415,625,425,627,465,625,473,599,497,379,497,351,473],
                [735,601,745,591,763,589,779,575,793,577,809,591,835,591,857,575,881,589,955,585,971,591,
                 1017,591,1025,601,1025,649,999,673,759,673,735,649],
                [733,445,761,415,999,415,1025,439,1025,469,999,497,757,497,745,493,737,483],
                [1609,817,1559,817,1489,893,1475,901,1447,941,1429,947,1367,1009,1347,1019,1329,1047,1349,1073,1379,1101,
                 1387,1105,1433,1101,1535,999,1539,985,1583,951,1595,935,1599,919,1613,905,1617,885,1641,859,1631,839],
                [1343,169,1345,247,1353,255,1371,257,2181,255,2203,261,2219,255,2361,255,2373,233,2371,219,2383,201,
                 2361,161,2335,159,2309,145,2259,147,2237,155,2203,159,2097,161,2087,159,2073,147,1957,147,1941,151,
                 1919,137,1917,119,1909,107,1913,85,1905,73,1903,55,1895,49,1831,51,1809,73,1809,119,1783,145,
                 1385,145,1369,159,1351,161],
                [2249,371,2187,363,2165,363,2157,367,2051,363,2031,355,1901,353,1881,359,1821,353,1751,355,1739,363,
                 1713,353,1481,353,1457,375,1457,485,1447,539,1457,557,1457,585,1451,599,1457,639,1455,665,1443,679,
                 1441,693,1457,715,1455,725,1459,733,1477,741,1511,735,1557,735,1573,741,1611,735,1783,735,1809,761,
                 1809,951,1793,987,1793,1033,1783,1041,1637,1043,1617,1063,1617,1105,1621,1125,1639,1151,1737,1153,1749,1161,
                 1765,1157,1803,1161,1815,1153,1833,1151,1845,1137,1863,1131,1885,1115,1887,1081,1893,1065,1887,985,1901,961,
                 1903,905,1893,881,1893,869,1903,855,1903,759,1911,751,1957,745,2013,749,2059,735,2103,735,2125,751,
                 2145,749,2175,737,2185,737,2199,749,2231,751,2255,729,2255,377],
                [1551,489,1555,479,1573,463,2135,463,2161,489,2161,617,2137,641,1577,641,1551,615],
                [2069,819,2047,843,2051,875,2079,903,2081,921,2127,967,2131,987,2187,1041,2219,1057,2229,1069,2249,1083,
                 2263,1087,2285,1105,2297,1103,2323,1075,2347,1057,2351,1047,2349,1029,2293,975,2275,963,2263,961,2225,921,
                 2221,903,2201,883,2183,879,2161,857,2159,839,2121,803,2105,801,2091,815],
                [2595,1083,2617,1105,2649,1113,2665,1103,2681,1103,2725,1089,2749,1073,2777,1071,2789,1057,2807,1055,2825,1039,
                 2841,1039,2855,1023,2891,1005,2915,975,2943,953,2959,933,2959,919,2991,889,2993,869,3009,837,3023,825,
                 3023,807,3031,789,3033,759,3039,747,3039,727,3051,711,3055,693,3055,617,3069,601,3071,583,3077,577,
                 3153,575,3173,565,3185,565,3209,575,3385,573,3409,561,3431,561,3441,549,3437,469,3431,465,3269,463,
                 2869,465,2787,463,2765,455,2739,455,2697,465,2677,453,2661,455,2639,449,2571,449,2531,467,2527,473,
                 2527,531,2531,543,2549,559,2567,559,2581,565,2595,561,2635,565,2649,559,2677,559,2701,565,2727,559,
                 2753,573,2781,573,2801,565,2815,565,2835,573,2951,575,2961,587,2961,663,2957,679,2945,697,2945,745,
                 2915,797,2913,825,2899,837,2895,857,2827,927,2807,931,2779,959,2761,961,2743,977,2713,977,2695,993,
                 2667,993,2647,1009,2617,1009,2599,1025,2587,1027,2577,1045,2593,1065],
                [3359,181,3337,161,3067,161,3039,151,3025,151,2997,161,2821,159,2813,155,2789,161,2745,161,2717,155,
                 2693,161,2637,159,2625,167,2625,247,2633,255,2681,255,2707,261,2731,255,2783,255,2843,265,2853,257,
                 2865,255,2891,265,2909,255,2951,255,2967,261,3005,261,3037,271,3055,269,3073,261,3093,265,3129,261,
                 3147,271,3205,271,3223,265,3241,265,3255,271,3323,271,3341,261,3347,233,3359,215],
                [4559,455,4523,433,4489,433,4483,437,4481,469,4465,491,4465,505,4453,521,4447,539,4433,555,4433,569,
                 4421,585,4417,601,4401,619,4401,633,4369,663,4351,699,4337,713,4337,729,4305,759,4305,775,4295,785,
                 4281,785,4267,799,4249,805,4241,823,4215,849,4201,849,4185,865,4167,867,4135,897,4119,897,4101,913,
                 4077,915,4057,929,4041,929,4021,945,3993,945,3961,961,3929,961,3905,975,3875,975,3863,965,3847,961,
                 3823,933,3823,887,3833,865,3833,853,3823,841,3823,781,3837,753,3837,739,3825,723,3823,701,3827,681,
                 3837,667,3833,631,3839,617,3839,153,3831,145,3751,145,3745,151,3745,201,3739,215,3745,257,3745,425,
                 3729,443,3731,495,3743,527,3743,541,3729,565,3739,593,3729,653,3729,729,3735,743,3729,765,3731,1093,
                 3749,1103,3815,1103,3849,1087,3909,1087,3929,1071,3991,1071,4005,1057,4025,1055,4045,1041,4087,1039,4101,1025,
                 4119,1023,4133,1009,4151,1003,4185,975,4199,975,4217,959,4233,959,4247,945,4265,943,4297,909,4347,871,
                 4351,857,4383,823,4383,809,4415,777,4419,761,4447,729,4451,713,4479,681,4481,669,4497,643,4525,617,
                 4527,583,4541,563,4543,539,4559,509],
                [4949,561,4903,561,4883,581,4881,651,4865,681,4865,725,4849,755,4849,791,4833,807,4831,819,4817,839,
                 4815,859,4773,905,4769,919,4737,953,4737,969,4727,981,4727,987,4737,999,4737,1015,4777,1055,4809,1055,
                 4847,1017,4849,1005,4875,967,4879,951,4895,937,4897,925,4909,909,4911,873,4927,853,4927,825,4943,809,
                 4943,793,4957,771,4959,693,4973,667,4975,583],
                [5239,145,5161,145,5153,153,5153,165,5139,181,5139,195,5153,219,5153,281,5141,297,5137,313,5121,325,
                 5049,321,5031,333,5005,337,4975,323,4919,321,4883,337,4849,321,4793,321,4769,339,4753,361,4753,409,
                 4795,431,5111,431,5139,457,5143,471,5141,485,5153,507,5147,535,5153,555,5153,617,5141,633,5141,647,
                 5151,661,5153,675,5151,691,5137,711,5137,759,5151,781,5151,801,5143,817,5151,861,5137,883,5137,903,
                 5151,917,5151,925,5141,939,5139,977,5143,983,5141,997,5147,1023,5137,1045,5137,1067,5143,1081,5141,1095,
                 5159,1119,5175,1125,5233,1119,5243,1111,5247,1089,5245,1069,5231,1049,5231,1033,5245,1017,5245,1005,5233,987,
                 5231,923,5243,901,5241,887,5247,871,5247,859,5231,837,5231,743,5245,723,5247,683,5233,667,5231,651,
                 5243,629,5235,587,5247,565,5247,455,5271,431,5609,431,5615,425,5617,405,5615,343,5609,337,5589,335,
                 5571,323,5557,323,5541,333,5495,331,5471,337,5289,337,5247,297,5247,153],
                [5447,561,5427,577,5419,619,5425,633,5425,677,5439,701,5441,727,5455,751,5459,787,5473,807,5473,823,
                 5485,841,5483,857,5491,899,5503,927,5507,949,5521,965,5521,983,5533,1001,5537,1017,5553,1027,5575,1055,
                 5591,1055,5611,1041,5629,1035,5661,1005,5663,985,5631,953,5617,931,5615,919,5599,903,5597,877,5587,865,
                 5581,845,5551,793,5551,757,5535,729,5535,667,5519,645,5519,585,5497,561],
                [5609,75,5593,81,5577,81,5547,99,5525,139,5531,147,5543,149,5563,129,5591,111,5625,111,5665,151,
                 5665,217,5627,255,5617,257,5579,241,5561,241,5533,211,5533,199,5529,195,5523,197,5517,215,5521,235,
                 5547,269,5589,285,5603,297,5611,297,5629,279,5665,267,5695,233,5711,203,5709,157,5699,145,5691,121,
                 5673,113,5643,83],
                [5827,589,5827,603,5841,617,5839,661,5843,669,5851,673,5889,673,5909,685,5945,681,5961,687,6137,687,
                 6171,675,6221,685,6241,671,6251,673,6267,687,6507,687,6527,677,6539,677,6555,687,6583,687,6605,673,
                 6621,671,6647,677,6679,675,6699,687,6807,687,6815,679,6817,587,6791,565,6777,561,6637,561,6619,571,
                 6567,567,6551,561,6467,563,6459,567,6431,561,6355,563,6347,567,6329,561,5893,561,5881,567,5853,569,
                 5837,577],
                [7335,129,7301,131,7287,151,7273,157,7265,181,7265,407,7259,421,7265,439,7265,459,7255,481,7255,495,
                 7265,517,7265,651,7255,671,7255,683,7265,697,7265,711,7259,729,7261,757,7251,783,7251,797,7263,813,
                 7265,853,7255,869,7261,903,7249,923,7249,935,7261,953,7253,969,7255,999,7249,1011,7249,1031,7261,1051,
                 7249,1081,7255,1097,7255,1133,7259,1143,7269,1151,7335,1151,7341,1147,7353,1119,7349,1091,7355,1067,7343,1049,
                 7343,1015,7357,995,7359,887,7347,871,7349,851,7359,827,7359,811,7353,795,7359,779,7359,663,7353,633,
                 7359,619,7359,579,7369,563,7435,555,7451,573,7475,577,7523,605,7559,607,7593,639,7625,655,7641,655,
                 7655,671,7673,671,7687,687,7709,701,7729,707,7741,717,7777,723,7785,731,7799,735,7815,751,7843,753,
                 7861,771,7869,771,7903,743,7903,729,7919,709,7917,693,7875,653,7869,625,7847,623,7833,607,7801,607,
                 7789,593,7769,591,7753,575,7721,575,7707,559,7689,559,7675,543,7657,543,7641,527,7609,527,7595,511,
                 7577,511,7565,495,7553,495,7541,509,7511,485,7495,481,7475,467,7437,463,7417,449,7399,447,7383,433,
                 7367,433,7359,423,7359,331,7365,315,7359,297,7359,153],
            ])
            rinkaiOutline(ctx,22,274,[
                [411,147,375,151,361,145,149,147,133,157,121,175,129,199,139,207,209,209,241,231,241,249,
                 247,263,247,281,241,293,241,521,227,541,231,571,225,597,233,607,247,611,263,623,279,619,
                 303,585,303,265,311,235,321,225,343,219,361,207,427,205,431,199,431,167],
                [679,289,637,287,617,273,585,273,565,289,535,289,523,303,505,305,497,313,493,327,465,359,
                 463,371,451,389,451,521,465,539,465,553,495,587,499,597,509,605,521,607,537,623,629,623,
                 647,609,683,605,733,555,765,491,767,419,751,393,751,375,737,361,735,343],
                [567,335,633,335,689,391,689,451,699,469,689,489,689,505,659,533,655,555,617,577,589,575,
                 569,561,549,559,527,537,527,519,511,501,513,403,523,391,529,373],
                [853,135,837,145,817,169,817,357,801,389,801,423,807,439,805,455,817,475,815,489,803,501,
                 803,515,817,535,817,599,839,623,859,621,879,599,879,505,889,495,921,495,929,503,931,515,
                 945,537,973,569,977,583,997,605,1015,611,1025,621,1035,621,1053,603,1055,593,1039,569,1037,549,
                 993,507,979,487,975,457,961,441,959,425,961,413,977,389,1037,331,1039,295,1033,289,999,291,
                 979,311,977,327,971,335,953,341,935,365,917,371,907,385,901,385,893,377,879,347,879,151,
                 859,135],
                [1353,305,1325,303,1311,309,1283,341,1281,407,1267,421,1265,439,1249,455,1245,471,1227,491,1221,491,
                 1201,467,1199,441,1183,425,1183,409,1169,387,1167,363,1151,343,1151,327,1129,305,1099,303,1091,307,
                 1089,343,1105,363,1105,391,1119,405,1121,425,1135,445,1137,485,1153,507,1155,523,1169,537,1169,571,
                 1185,601,1185,613,1169,633,1169,649,1153,665,1149,679,1125,691,1105,711,1095,735,1095,747,1121,765,
                 1133,767,1161,751,1197,715,1203,697,1227,663,1233,645,1247,633,1249,621,1263,599,1263,583,1279,569,
                 1279,537,1295,517,1295,491,1311,471,1311,455,1325,435,1327,409,1343,391,1345,349,1357,335,1361,323,
                 1359,311],
                [1497,289,1463,317,1445,323,1409,359,1409,375,1393,393,1393,533,1421,569,1427,587,1461,621,1479,623,
                 1499,639,1575,639,1591,625,1609,623,1625,607,1641,607,1665,581,1679,553,1695,533,1695,379,1645,325,
                 1603,291],
                [1535,335,1559,335,1577,351,1601,355,1633,393,1633,473,1619,495,1615,531,1595,559,1565,577,1509,575,
                 1471,535,1469,511,1455,475,1455,453,1465,429,1471,375,1493,353],
                [1887,163,1865,175,1855,189,1857,201,1879,223,1957,221,1967,225,1985,247,1985,377,1975,401,1975,415,
                 1985,447,1975,511,1985,537,1985,609,1991,617,2005,619,2031,597,2031,283,2047,261,2047,231,2055,223,
                 2135,223,2157,205,2161,189,2157,179,2149,175,2123,177,2105,163],
                [2313,289,2299,303,2279,305,2265,319,2251,323,2227,353,2221,375,2195,405,2193,517,2209,539,2213,567,
                 2247,607,2275,609,2295,623,2313,625,2329,639,2367,637,2393,623,2423,619,2431,607,2429,597,2423,593,
                 2389,591,2311,593,2283,563,2267,561,2255,551,2241,531,2239,507,2269,477,2359,479,2375,469,2403,477,
                 2437,475,2463,453,2463,407,2449,387,2447,361,2393,305,2363,305,2345,289],
                [2255,377,2279,351,2297,351,2319,337,2343,335,2363,351,2377,351,2401,375,2401,411,2377,433,2281,433,
                 2253,405],
                [2565,159,2551,161,2545,167,2545,281,2529,313,2529,599,2547,621,2557,625,2569,623,2577,611,2575,541,
                 2589,513,2589,495,2581,479,2581,469,2591,451,2591,409,2585,393,2585,375,2575,355,2575,301,2585,283,
                 2581,257,2589,241,2591,217,2585,201,2587,187,2573,163],
                [2743,305,2727,321,2713,325,2705,345,2675,373,2673,405,2657,425,2657,503,2671,525,2673,567,2727,623,
                 2743,623,2761,639,2851,637,2885,617,2883,611,2855,607,2839,593,2779,593,2761,577,2745,573,2719,553,
                 2719,499,2729,483,2743,479,2907,479,2919,475,2929,457,2927,393,2911,375,2911,361,2855,305],
                [2879,401,2879,411,2857,433,2739,433,2729,429,2721,419,2719,377,2729,367,2743,363,2759,351,2811,345,
                 2825,351,2841,351],
                [3203,307,3143,305,3123,319,3093,321,3067,333,3039,319,3019,319,3009,327,3009,345,3003,357,3009,387,
                 2993,411,3007,491,2993,519,2995,543,3007,565,3007,591,2995,613,3005,679,2995,691,2993,711,2997,727,
                 3017,753,3029,753,3039,745,3039,663,3043,649,3063,623,3097,623,3115,639,3175,639,3195,623,3227,621,
                 3263,585,3263,571,3279,551,3281,525,3295,505,3295,457,3279,437,3279,379,3233,325],
                [3097,351,3177,351,3193,363,3207,367,3217,377,3221,391,3233,407,3233,535,3219,549,3213,567,3189,593,
                 3095,593,3055,551,3055,409,3071,393,3071,375],
                [3465,305,3443,319,3431,321,3413,337,3399,337,3379,359,3377,375,3361,391,3361,405,3345,425,3347,545,
                 3361,569,3391,599,3397,615,3419,625,3433,639,3543,639,3557,625,3579,621,3629,571,3633,541,3647,515,
                 3647,439,3633,419,3629,373,3591,337,3577,333,3539,307],
                [3465,351,3529,351,3541,365,3559,371,3571,395,3585,407,3585,535,3571,549,3567,569,3543,593,3527,593,
                 3509,609,3479,609,3467,595,3449,589,3423,567,3419,553,3407,537,3405,509,3391,487,3393,447,3407,425,
                 3407,407,3439,371],
                [3865,321,3815,321,3795,339,3771,339,3747,319,3735,321,3727,331,3729,373,3715,399,3715,417,3727,447,
                 3727,465,3713,491,3713,601,3717,615,3733,637,3739,637,3759,617,3759,545,3769,511,3761,469,3773,451,
                 3777,413,3791,391,3815,367,3831,367,3847,353,3867,351,3875,345,3877,333],
                [3965,255,3953,263,3953,281,3915,319,3895,321,3887,327,3887,333,3937,375,3937,581,3953,601,3955,619,
                 3975,639,4005,639,4021,649,4033,649,4047,637,4053,615,4025,593,4007,593,3999,585,3997,567,3983,549,
                 3983,441,3989,425,3991,395,4001,371,4027,351,4057,351,4063,345,4065,333,4057,321,4009,317,4001,307,
                 3999,295,3983,279,3983,263,3973,255],
            ])
        } else {
            ctx.setFillColor(rgb(0.92,0.94,0.94).cgColor)
            // Ticket Gate
        rinkaiOutline(ctx,1900,148,[
                [2139,143,2129,153,2127,171,2125,387,2129,423,2141,439,2145,455,2165,475,2173,479,2183,479,2205,493,
                 2295,493,2313,481,2341,477,2371,453,2413,407,2417,377,2429,361,2431,353,2427,341,2407,323,2393,323,
                 2369,345,2367,359,2355,375,2353,389,2327,417,2313,419,2295,433,2241,435,2215,431,2189,405,2187,357,
                 2179,337,2179,327,2187,313,2189,295,2191,157,2189,151,2179,143],
                [2681,161,2661,177,2653,177,2639,187,2595,231,2593,245,2579,265,2573,311,2573,353,2579,407,2613,445,
                 2631,449,2651,461,2667,459,2681,449,2713,445,2735,423,2735,411,2749,393,2753,375,2765,361,2767,331,
                 2781,309,2785,233,2805,209,2821,207,2839,221,2853,223,2865,235,2867,247,2881,265,2885,301,2881,359,
                 2867,375,2863,391,2839,415,2825,417,2807,431,2763,433,2739,453,2737,465,2741,475,2751,481,2767,485,
                 2787,485,2837,479,2857,465,2873,463,2919,419,2943,387,2945,351,2957,325,2957,281,2945,263,2943,237,
                 2939,229,2921,207,2871,161,2855,159,2839,147,2743,145,2727,147,2693,161],
                [2709,221,2721,231,2719,311,2707,329,2705,345,2689,363,2689,373,2685,379,2671,387,2647,387,2639,379,
                 2625,343,2625,331,2637,311,2639,283,2669,243,2683,235,2695,223],
                [3177,163,3149,185,3113,221,3089,251,3087,277,3075,297,3075,375,3087,395,3087,405,3091,413,3119,441,
                 3131,449,3175,451,3203,447,3223,433,3247,407,3247,397,3263,375,3263,363,3275,339,3279,323,3281,281,
                 3293,265,3295,257,3295,231,3315,211,3333,209,3349,219,3379,249,3389,269,3391,339,3379,359,3377,375,
                 3337,415,3323,417,3303,431,3255,435,3249,441,3249,471,3259,481,3295,483,3333,479,3355,465,3383,461,
                 3427,421,3439,403,3439,393,3453,375,3457,327,3455,253,3439,227,3439,217,3387,165,3379,161,3355,159,
                 3335,147,3229,145,3205,159],
                [3205,221,3211,223,3229,245,3229,255,3219,279,3217,307,3203,333,3203,349,3199,363,3175,387,3157,387,
                 3147,383,3137,367,3135,303,3149,281,3151,265,3187,227],
                [3819,133,3795,129,3783,131,3775,141,3775,151,3761,171,3759,185,3747,193,3689,195,3679,185,3671,169,
                 3645,149,3633,151,3619,165,3619,255,3617,263,3603,279,3597,299,3585,315,3583,389,3585,407,3621,445,
                 3657,457,3677,449,3703,447,3727,433,3739,431,3759,407,3759,395,3773,377,3777,359,3791,343,3791,331,
                 3805,311,3809,277,3831,255,3847,255,3889,297,3889,373,3881,385,3845,417,3833,417,3811,429,3795,433,
                 3747,435,3745,455,3763,477,3779,481,3825,479,3853,467,3877,463,3907,439,3949,391,3951,287,3935,263,
                 3935,253,3931,245,3911,225,3895,221,3867,197,3843,189,3825,165,3825,145],
                [3667,333,3675,333,3685,347,3699,359,3699,377,3677,403,3667,403,3643,379,3643,357],
                [3743,253,3749,261,3749,283,3745,291,3735,299,3731,319,3725,323,3715,323,3707,313,3707,287,3719,273,
                 3721,263,3729,253],
            ])
            // Ticket Gate
        rinkaiOutline(ctx,1900,190,[
                [1857,231,1855,295,1859,313,1869,319,2239,319,2277,323,2291,341,2291,357,2279,369,2201,373,1999,373,
                 1973,383,1945,383,1925,403,1921,411,1919,771,1923,779,1933,785,2131,787,2157,799,2163,807,2163,819,
                 2139,845,2121,851,2087,881,2059,895,2039,913,2023,917,1995,941,1977,945,1963,957,1943,961,1925,973,
                 1901,977,1877,993,1867,993,1843,1013,1841,1031,1855,1049,1857,1063,1891,1099,1899,1103,1923,1103,1945,1089,
                 1965,1085,1979,1075,2019,1059,2043,1039,2061,1033,2089,1009,2103,1007,2121,991,2135,989,2201,929,2215,925,
                 2269,877,2283,881,2289,891,2289,1109,2299,1121,2311,1121,2327,1131,2359,1133,2379,1121,2391,1119,2399,1111,
                 2403,999,2411,977,2413,891,2427,877,2443,881,2471,909,2505,929,2537,959,2567,975,2599,1005,2617,1009,
                 2677,1051,2695,1055,2715,1071,2725,1071,2747,1087,2803,1091,2837,1057,2847,1041,2849,1001,2825,977,2809,975,
                 2791,961,2775,959,2757,945,2745,945,2725,931,2699,925,2681,913,2663,909,2631,881,2613,877,2585,851,
                 2563,843,2541,819,2541,805,2571,785,2771,783,2783,775,2785,761,2797,743,2799,431,2795,391,2759,371,
                 2595,373,2441,369,2429,357,2429,343,2461,319,2839,317,2861,299,2865,279,2865,237,2845,213,2835,209,
                 2443,209,2429,197,2429,187,2417,169,2415,139,2411,133,2403,129,2329,129,2307,149,2305,181,2279,209,
                 1901,211,1879,223,1867,223],
                [2031,655,2041,639,2055,637,2073,625,2265,625,2291,653,2289,677,2281,687,2219,691,2057,691,2037,673],
                [2041,497,2047,485,2059,477,2273,477,2283,481,2291,491,2291,515,2283,527,2265,531,2059,531,2045,519],
                [2415,649,2421,641,2439,637,2457,625,2663,625,2675,639,2675,669,2663,687,2439,689,2419,673],
                [2417,503,2441,477,2501,477,2519,467,2625,465,2649,477,2663,477,2675,489,2675,517,2667,527,2655,531,
                 2441,529],
                [3187,831,3201,871,3209,877,3399,879,3411,889,3411,917,3395,937,3393,951,3353,993,3285,997,3265,1005,
                 3239,1007,3221,1029,3219,1043,3233,1095,3245,1103,3547,1101,3629,1089,3845,1085,3883,1073,3989,1071,4041,1121,
                 4085,1119,4103,1105,4119,1101,4137,1085,4143,1069,4127,1047,4125,1033,4001,907,3997,889,4013,877,4169,875,
                 4205,839,4205,809,4181,783,3213,785,3201,793,3199,807],
                [3281,169,3281,229,3293,239,3617,239,3633,249,3635,261,3619,275,3305,275,3285,287,3241,289,3231,299,
                 3229,321,3219,347,3219,503,3237,527,3261,531,3315,529,3331,517,3341,503,3343,393,3361,373,3373,367,
                 3623,367,3647,391,3647,611,3641,619,3617,625,3293,627,3281,635,3267,669,3285,717,3407,721,3731,717,
                 4081,719,4107,715,4127,695,4127,645,4103,625,3773,625,3759,615,3757,593,3761,551,3761,409,3773,389,
                 3775,375,3785,367,4055,367,4067,381,4067,485,4079,507,4081,521,4089,527,4163,527,4173,521,4179,487,
                 4177,463,4189,439,4189,313,4169,287,4135,275,3787,275,3777,267,3779,257,3805,239,4105,237,4135,223,
                 4141,215,4143,177,4133,161,4103,157,4089,149,4039,147,3415,149,3401,157,3301,159],
                [3391,543,3393,569,3417,589,3567,589,3589,577,3599,565,3599,533,3591,521,3577,513,3417,513,3399,527],
                [3391,425,3391,453,3415,477,3573,477,3599,455,3601,447,3597,419,3577,403,3415,403],
                [3525,971,3531,957,3551,935,3557,915,3593,879,3851,877,3879,879,3889,889,3873,917,3873,937,3887,963,
                 3887,969,3879,977,3803,979,3781,991,3545,993],
                [3805,541,3807,567,3819,577,3895,577,3933,589,3945,587,3961,577,3999,575,4011,565,4015,551,4013,533,
                 3991,513,3819,515,3809,523],
                [3807,425,3807,455,3833,477,3971,477,3993,465,4007,463,4015,453,4017,433,4015,423,3991,401,3833,403],
            ])
            // Ticket Gate
        rinkaiOutline(ctx,1900,274,[
                [1125,163,1081,159,1003,161,983,175,965,179,949,193,937,195,915,217,911,233,897,251,895,321,
                 901,347,953,399,965,403,1001,429,1027,431,1051,447,1061,447,1089,475,1089,485,1103,505,1103,519,
                 1081,561,1063,577,1049,579,1033,591,967,591,951,579,919,575,895,579,885,591,881,609,885,619,
                 905,637,935,641,953,651,1031,653,1055,643,1089,639,1135,603,1169,565,1169,553,1181,531,1181,489,
                 1169,457,1151,435,1151,427,1125,401,1095,383,1013,351,973,309,973,269,1013,227,1049,221,1101,225,
                 1145,223,1153,213,1153,185],
                [1255,147,1249,157,1245,427,1237,447,1235,529,1237,593,1247,617,1247,629,1259,639,1289,639,1311,617,
                 1313,447,1325,423,1331,391,1353,369,1367,367,1385,353,1415,353,1459,393,1471,421,1473,631,1483,639,
                 1527,639,1537,627,1547,593,1549,407,1539,393,1535,361,1521,343,1519,329,1501,311,1479,303,1463,291,
                 1389,289,1361,305,1339,307,1331,303,1325,293,1325,169,1301,143],
                [1657,301,1637,307,1631,327,1629,443,1621,463,1619,599,1631,617,1635,635,1641,639,1675,639,1691,629,
                 1697,605,1699,465,1709,437,1709,329,1691,305,1683,301],
                [1639,177,1631,191,1633,231,1641,239,1685,241,1707,221,1711,213,1709,197,1679,167,1665,165],
                [2041,307,2025,303,2005,289,1941,287,1913,291,1893,305,1867,307,1839,299,1801,303,1793,309,1789,323,
                 1789,449,1779,475,1779,611,1795,635,1801,639,1831,639,1855,617,1857,427,1869,409,1871,393,1893,369,
                 1911,365,1931,351,1957,351,1987,369,1997,379,2003,407,2015,425,2013,533,2017,619,2029,631,2047,639,
                 2061,635,2081,617,2093,551,2093,393,2081,375,2075,341],
                [2389,289,2345,285,2265,289,2251,301,2225,311,2161,379,2159,407,2145,427,2143,475,2147,519,2159,537,
                 2163,565,2183,591,2213,619,2229,623,2249,637,2301,643,2375,637,2397,623,2405,623,2433,599,2465,565,
                 2477,545,2481,507,2493,489,2493,425,2481,407,2479,377,2465,359,2463,345,2419,305,2407,303],
                [2315,337,2331,339,2345,349,2357,349,2373,361,2399,389,2403,407,2415,425,2415,487,2403,507,2399,537,
                 2363,573,2347,577,2323,591,2313,591,2295,579,2279,577,2239,539,2223,513,2225,423,2237,407,2241,389,
                 2277,353,2295,349],
                [2793,293,2755,285,2683,289,2639,307,2617,305,2599,291,2571,291,2561,299,2559,311,2547,329,2547,615,
                 2563,633,2571,637,2597,637,2621,615,2625,445,2637,423,2637,399,2641,389,2669,359,2681,351,2695,349,
                 2741,351,2769,377,2771,421,2781,439,2781,457,2773,479,2779,503,2775,523,2781,545,2781,611,2795,629,
                 2809,637,2823,637,2843,621,2849,597,2849,507,2859,483,2861,425,2851,403,2845,345],
                [3157,289,3119,285,3091,275,3061,287,3021,289,2983,319,2967,323,2947,343,2941,363,2929,377,2925,395,
                 2913,409,2915,535,2927,551,2931,567,2969,607,2999,623,3015,625,3035,639,3127,637,3147,623,3157,623,
                 3205,593,3245,535,3249,505,3261,487,3261,423,3247,387,3247,377,3233,359,3231,345,3193,307,3179,305],
                [3065,337,3111,337,3131,351,3167,391,3171,423,3183,443,3183,471,3171,493,3169,519,3149,547,3111,577,
                 3049,577,3003,533,2993,517,2989,487,2991,411,3007,389,3007,379,3035,351,3045,351],
                [3319,307,3315,315,3313,609,3321,623,3339,627,3367,625,3389,599,3393,393,3409,371,3431,351,3445,349,
                 3459,339,3471,339,3495,349,3521,379,3525,417,3523,597,3543,623,3575,625,3597,607,3601,577,3603,423,
                 3613,407,3615,379,3641,351,3655,349,3673,337,3695,341,3743,393,3745,613,3757,623,3797,623,3805,617,
                 3821,517,3821,393,3809,375,3805,339,3791,313,3781,305,3773,305,3753,289,3737,287,3717,275,3673,275,
                 3589,319,3573,305,3561,303,3543,289,3527,287,3505,275,3463,277,3447,287,3431,289,3413,303,3389,305,
                 3367,289,3339,289],
                [4009,275,3993,287,3977,289,3959,303,3947,305,3905,345,3903,357,3891,373,3887,393,3875,413,3875,519,
                 3887,535,3889,551,3961,621,3999,625,4027,637,4135,621,4147,603,4147,585,4139,575,4025,575,4007,563,
                 3991,561,3953,519,3951,491,3961,479,3987,477,4013,465,4161,465,4175,457,4187,431,4187,413,4177,393,
                 4175,361,4161,343,4159,329,4131,299,4087,275],
                [3963,405,3963,389,3969,373,4001,341,4011,335,4029,333,4073,337,4095,357,4099,375,4111,391,4085,417,
                 3975,417],
            ])
            ctx.setFillColor(rgb(0.89,0.90,0.93).cgColor)
            rinkaiOutline(ctx,41,396,[
                [221,417,211,423,205,443,161,491,161,759,175,777,177,791,199,813,213,815,233,831,339,831,
                 365,811,397,777,399,761,415,741,415,493,405,477,385,457,381,445,343,417,313,413],
                [283,495,301,499,321,519,321,725,293,753,277,751,255,731,253,695,249,685,253,663,249,639,
                 253,615,253,525,255,519],
                [357,25,339,65,337,295,349,315,367,323,409,317,415,309,417,257,421,247,435,237,441,239,
                 463,263,465,279,499,317,523,323,553,319,559,311,559,283,543,261,541,239,529,221,527,203,
                 561,151,561,137,573,119,573,105,561,89,559,71,543,51,543,41,533,33,519,31,501,17,
                 393,15],
                [459,81,481,101,483,119,459,143,445,145,429,133,425,113,437,95,453,81],
                [601,417,563,455,561,471,547,489,543,507,529,521,529,535,515,551,513,567,497,585,497,597,
                 481,619,481,633,469,651,465,665,449,683,449,759,473,781,581,783,609,809,609,821,615,829,
                 641,835,679,833,703,805,705,789,731,763,733,727,721,713,717,695,701,677,701,647,679,625,
                 615,627,609,639,609,661,587,687,579,687,573,679,575,649,587,637,591,617,607,597,609,569,
                 621,555,623,541,639,519,639,507,655,487,655,477,671,455,669,429,659,419],
            ])
            rinkaiOutline(ctx,1032,377,[
                [583,689,461,689,439,703,423,705,411,717,393,721,339,775,337,789,321,811,319,919,307,953,
                 307,1191,319,1207,321,1251,351,1287,355,1303,361,1309,375,1313,407,1341,423,1343,445,1359,507,1363,
                 581,1359,603,1343,615,1343,669,1299,671,1291,701,1257,703,1241,717,1221,721,1067,721,859,717,817,
                 687,759,647,719,629,705,603,701],
                [491,813,557,815,575,829,593,859,593,1171,579,1193,577,1209,533,1249,491,1249,449,1211,445,1175,
                 433,1145,433,1079,437,1069,437,1047,445,1027,447,857,463,837,465,829,477,817],
                [649,51,623,73,623,87,611,107,611,229,619,247,611,279,609,459,613,523,631,545,651,557,
                 663,557,681,545,697,545,711,539,719,517,721,377,731,367,771,365,783,373,797,395,801,409,
                 813,421,817,441,831,457,833,473,845,491,849,515,871,541,889,545,955,545,965,541,971,533,
                 973,521,961,505,959,487,943,467,943,443,929,427,927,411,913,395,909,377,897,361,897,345,
                 957,283,961,263,973,249,973,169,959,149,957,133,943,117,941,103,933,97,919,95,889,67,
                 865,63,841,51],
                [721,185,747,157,835,159,847,167,851,183,865,201,865,227,839,257,807,259,789,269,771,269,
                 741,257,721,233],
                [955,689,937,703,919,705,901,721,889,721,851,757,835,787,833,805,819,825,817,853,841,879,
                 919,879,983,815,999,813,1015,801,1033,801,1051,815,1063,815,1089,841,1089,917,1065,945,1049,947,
                 1031,961,1017,961,993,985,993,1049,1007,1067,1015,1071,1031,1071,1065,1087,1089,1111,1091,1129,1103,1145,
                 1101,1171,1091,1189,1089,1207,1073,1225,1059,1235,1049,1235,1029,1249,983,1247,943,1209,939,1195,925,1173,
                 913,1167,827,1167,803,1191,803,1209,813,1227,817,1255,833,1273,837,1291,871,1325,887,1327,905,1343,
                 917,1343,937,1357,1003,1361,1079,1359,1101,1343,1121,1343,1131,1339,1197,1275,1201,1257,1213,1243,1215,1227,
                 1231,1201,1229,1127,1217,1109,1215,1081,1201,1065,1197,1047,1169,1015,1183,997,1183,985,1213,951,1217,905,
                 1225,889,1225,871,1217,851,1213,793,1201,779,1197,761,1177,739,1159,735,1127,705,1115,705,1093,689],
            ])
            rinkaiOutline(ctx,2094,394,[
                [281,419,265,431,245,437,195,489,189,529,189,569,183,583,187,601,181,615,181,739,193,763,
                 197,789,207,805,235,831,245,831,267,847,357,847,377,833,397,827,447,775,449,735,461,707,
                 461,507,447,487,447,475,421,449,413,447,375,419],
                [315,497,327,497,343,507,369,539,367,711,351,749,325,769,307,767,297,761,273,727,273,571,
                 285,547,287,519],
                [393,33,387,43,385,313,407,335,439,335,445,331,449,313,461,295,463,233,475,223,485,223,
                 511,247,513,263,525,277,529,295,553,327,573,335,603,333,611,321,609,289,605,277,593,263,
                 589,233,577,213,589,199,591,185,607,167,609,153,623,133,621,89,607,71,605,57,579,35,
                 553,31,537,19,431,17,419,21,407,31],
                [465,103,477,93,487,93,497,85,507,83,537,105,543,115,543,129,531,143,521,147,479,147,
                 465,135],
                [709,421,675,415,619,417,583,433,569,445,555,449,531,473,525,519,527,535,539,545,581,545,
                 589,541,619,509,635,499,655,495,673,503,691,525,687,569,641,619,627,643,515,763,511,817,
                 513,825,535,845,745,845,763,833,781,809,779,789,759,769,675,767,661,761,655,753,655,743,
                 669,727,671,713,749,633,753,617,781,583,785,545,783,493,767,471,763,459,751,447],
            ])
        }
        ctx.restoreGState()
    }

    private static func rinkaiNameplate(_ osaki:Bool) -> NSImage {
        bitmap(width:2200,height:500) { _ in
            let ink = rgb(0.50,0.53,0.57), muted = osaki ? rgb(0.60,0.62,0.65) : rgb(0.595,0.615,0.635)
            let blue = rgb(0.14,0.21,0.40)
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.scaleBy(x:2,y:2)
            func wash(_ stops:[(CGFloat,NSColor)],_ start:CGPoint,_ end:CGPoint) {
                let gradient = CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                                          colors:stops.map { $0.1.cgColor } as CFArray,
                                          locations:stops.map { $0.0 })!
                ctx.drawLinearGradient(gradient,start:start,end:end,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            }
            let paper:[(CGFloat,CGFloat)] = osaki
                ? [(0,0.87),(0.06,0.90),(0.14,0.944),(0.25,0.96),(0.6,0.95),(1,0.92)]
                : [(0,0.78),(0.035,0.795),(0.10,0.895),(0.21,0.943),(0.65,0.94),(1,0.92)]
            wash(paper.map { ($0.0,rgb($0.1,$0.1,$0.1)) },.zero,CGPoint(x:1100,y:0))
            let inner:CGFloat = osaki ? 735 : 762
            let outer:CGFloat = osaki ? 784 : 818
            for x in [inner,outer] {
                ctx.saveGState()
                let trim:CGFloat = osaki ? 81 : 82
                ctx.move(to:CGPoint(x:x,y:trim))
                ctx.addCurve(to:CGPoint(x:x+(osaki ? -2 : 2),y:250),control1:CGPoint(x:x+29,y:132),control2:CGPoint(x:x+(osaki ? 28 : 30),y:199))
                ctx.addLine(to:CGPoint(x:1100,y:250))
                ctx.addLine(to:CGPoint(x:1100,y:osaki ? 82 : 84))
                ctx.clip()
                if x == inner {
                    ctx.setFillColor((osaki ? rgb(0.82,0.91,0.88) : rgb(0.59,0.87,0.90)).cgColor)
                    ctx.fill(CGRect(x:x,y:81,width:1100-x,height:169))
                } else {
                    let field = osaki ? [rgb(0.54,0.88,0.81),rgb(0.48,0.83,0.75),rgb(0.42,0.77,0.68)]
                                      : [rgb(0.17,0.29,0.59),rgb(0.09,0.205,0.52),rgb(0.07,0.17,0.46)]
                    wash([(0,field[0]),(0.56,field[1]),(1,field[2])],CGPoint(x:x,y:0),CGPoint(x:1100,y:0))
                }
                ctx.restoreGState()
            }
            ctx.saveGState()
            ctx.move(to:.zero)
            ctx.addLine(to:CGPoint(x:1100,y:0))
            ctx.addLine(to:CGPoint(x:1100,y:osaki ? 79.5 : 81.5))
            ctx.addQuadCurve(to:CGPoint(x:0,y:osaki ? 79.5 : 80.5),control:CGPoint(x:550,y:osaki ? 77.5 : 76))
            ctx.closePath()
            ctx.clip()
            let start = osaki ? rgb(0.11,0.17,0.36) : rgb(0.08,0.12,0.29)
            wash([(0,start),(0.12,rgb(0.14,0.23,osaki ? 0.53 : 0.50)),(0.28,rgb(0.20,0.28,osaki ? 0.58 : 0.56)),
                  (0.45,rgb(0.22,0.30,osaki ? 0.6 : 0.57)),(0.64,rgb(0.18,0.28,0.55)),(0.8,rgb(0.12,0.23,0.54)),
                  (1,rgb(0.07,0.15,0.41))],.zero,CGPoint(x:1100,y:0))
            let glow = CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                                  colors:[rgb(0.92,0.96,1,0.17).cgColor,rgb(0.92,0.96,1,0).cgColor] as CFArray,
                                  locations:[0,1])!
            ctx.saveGState()
            ctx.scaleBy(x:1,y:0.135)
            let light = CGPoint(x:500,y:644)
            ctx.drawRadialGradient(glow,startCenter:light,startRadius:0,endCenter:light,endRadius:485,options:[])
            ctx.restoreGState()
            wash([(0,rgb(0.87,0.94,1,0.13)),(0.25,rgb(0.87,0.94,1,0.045)),(1,rgb(0.87,0.94,1,0))],CGPoint(x:0,y:80),CGPoint(x:0,y:59))
            wash([(0,rgb(0,0,0,0.08)),(1,rgb(0,0,0,0))],.zero,CGPoint(x:0,y:33))
            ctx.restoreGState()
            let badges:[(CGFloat,CGFloat,CGFloat)] = osaki
                ? [(42,37,23),(560,37,36),(1059,37,22)]
                : [(35,37,22),(540,37.5,36),(1062,38,23)]
            for (cx,cy,radius) in badges {
                let k = radius/36
                let shaded = !osaki && cx<100
                let core = radius == 36 ? rgb(0.31,0.38,0.56) : blue
                let rim = radius == 36 ? rgb(0.60,0.81,0.84) : shaded ? rgb(0.46,0.63,0.65) : rgb(0.52,0.74,0.78)
                let border = shaded ? rgb(0.68,0.76,0.78) : rgb(0.86,0.90,0.92)
                let outline = radius == 36 ? rgb(0.79,0.88,0.9) : rim
                for (r,c) in [(CGFloat(36),outline),(34.5,rim),(29,border),(26,core)] {
                    c.setFill()
                    NSBezierPath(ovalIn:CGRect(x:cx-r*k,y:cy-r*k,width:2*r*k,height:2*r*k)).fill()
                }
            }
            rinkaiStationLettering(ctx,ink,muted,osaki,previous:false)
            let groups:[(CGFloat,CGFloat)] = osaki ? [(670,13),(770,13),(869,14)] : [(663,14),(765,15),(868,15)]
            let chevrons = osaki
                ? [rgb(0.26,0.40,0.53),rgb(0.32,0.51,0.54),rgb(0.39,0.61,0.59),rgb(0.47,0.82,0.75)]
                : [rgb(0.28,0.40,0.54),rgb(0.36,0.51,0.61),rgb(0.42,0.64,0.70),rgb(0.53,0.83,0.86)]
            for (start,base) in groups {
                for (i,color) in chevrons.enumerated() {
                    let x = start+CGFloat(i)*18.5-(i==3 ? 1 : 1.5)
                    let w:CGFloat = i==3 ? 17 : 12
                    let arrow = NSBezierPath()
                    arrow.move(to:CGPoint(x:x,y:base))
                    for (dx,y) in [(w,0),(w+21,22),(w+1,44),(1,44),(21,22)] {
                        arrow.line(to:CGPoint(x:x+dx,y:base+CGFloat(y)))
                    }
                    arrow.close()
                    color.setFill()
                    arrow.fill()
                }
            }
            let edge = [(CGFloat(0),rgb(0,0,0,0.25)),(0.38,rgb(0,0,0,0.065)),(1,rgb(0,0,0,0))]
            let side:[(CGFloat,NSColor)] = osaki
                ? [(0,rgb(0,0,0,0.19)),(0.36,rgb(0,0,0,0.04)),(1,rgb(0,0,0,0))]
                : [(0,rgb(0,0,0,0.1)),(0.3,rgb(0,0,0,0.025)),(1,rgb(0,0,0,0))]
            wash(side,.zero,CGPoint(x:35,y:0))
            wash([(0,rgb(0,0,0,osaki ? 0.13 : 0.22)),(1,rgb(0,0,0,0))],CGPoint(x:0,y:250),CGPoint(x:26,y:224))
            wash(edge,CGPoint(x:1100,y:0),CGPoint(x:1061,y:0))
            wash(edge,.zero,CGPoint(x:0,y:28))
            let top:[(CGFloat,NSColor)] = [(0,rgb(0,0,0,0.17)),(0.12,rgb(0,0,0,0.10)),(0.42,rgb(0,0,0,0.053)),(1,rgb(0,0,0,0))]
            wash(top,CGPoint(x:0,y:250),CGPoint(x:0,y:osaki ? 219 : 213))
            // Diffuse the backlight before printing the fine previous-station lettering.
            if let pixels = ctx.data {
                var panel = vImage_Buffer(data:pixels,height:vImagePixelCount(ctx.height),width:vImagePixelCount(ctx.width),rowBytes:ctx.bytesPerRow)
                let kernel:[Int16] = [1,4,1,4,20,4,1,4,1]
                let count = ctx.bytesPerRow*ctx.height
                withUnsafeTemporaryAllocation(of:UInt8.self,capacity:count) { buffer in
                    var source = panel
                    source.data = memcpy(buffer.baseAddress!,pixels,count)
                    vImageConvolve_ARGB8888(&source,&panel,nil,0,0,kernel,3,3,40,nil,vImage_Flags(kvImageEdgeExtend))
                }
            }
            rinkaiStationLettering(ctx,ink,muted,osaki,previous:true)
        }
    }

    private static func rinkaiDirectory(_ map:Bool) -> NSImage {
        bitmap(width:2480,height:620) { _ in
            NSGraphicsContext.current?.cgContext.scaleBy(x:2,y:2)
            let paper = rgb(0.98,0.96,0.89), ink = rgb(0.1,0.15,0.19), gold = rgb(0.94,0.72,0.27)
            let red = rgb(0.72,0.17,0.16), pine = rgb(0.14,0.42,0.36), blue = rgb(0.21,0.38,0.55)
            func block(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                color.setFill()
                CGRect(x:x,y:y,width:w,height:h).fill()
            }
            func shape(_ points:[CGPoint],_ color:NSColor) {
                let path = NSBezierPath()
                path.move(to:points[0])
                for p in points.dropFirst() { path.line(to:p) }
                path.close()
                color.setFill()
                path.fill()
            }
            block(0,0,1240,310,paper)
            if map {
                for (dx,dy,color) in [(0,0,pine),(34,34,gold),(0,34,ink),(34,0,blue)] {
                    block(CGFloat(dx)+38,CGFloat(dy)+213,30,30,color)
                }
                signInk("A R I A K E   G A R D E N",135,224,770,44,ink,.semibold)
                for (i,name) in ["有明ガーデン","ショッピングモール","シアター・ホテル","天然温泉・スパ"].enumerated() {
                    let y = 163-CGFloat(i)*40
                    block(16,y-10,272,36,[gold,red,pine,blue][i].withAlphaComponent(0.13))
                    signInk(name,27,y,CGFloat(name.count)*20,18,ink,.medium)
                }
                for (x,y,w,h,color,name) in [(CGFloat(342),CGFloat(53),CGFloat(246),CGFloat(99),red,"MALL"),
                    (632,98,180,53,pine,"THEATER"),(842,60,68,112,blue,"HOTEL"),(663,25,143,59,gold,"SPA")] {
                    block(x,y,w,h,color.withAlphaComponent(0.5))
                    shape([CGPoint(x:x,y:y+h),CGPoint(x:x+65,y:y+h+49),
                           CGPoint(x:x+w+65,y:y+h+49),CGPoint(x:x+w,y:y+h)],color.withAlphaComponent(0.24))
                    shape([CGPoint(x:x+w,y:y),CGPoint(x:x+w+65,y:y+49),
                           CGPoint(x:x+w+65,y:y+h+49),CGPoint(x:x+w,y:y+h)],color.withAlphaComponent(0.75))
                    signInk(name,x+8,y+h*0.27,w-16,min(38,h*0.49),ink,.bold)
                }
                block(1044,90,155,63,red)
                signInk("当駅",1067,101,108,41,.white,.bold)
                signInk("改札を出て左へ",972,50,237,31,red,.bold)
                block(894,21,346,11,red)
                shape([CGPoint(x:835,y:21),CGPoint(x:901,y:75),CGPoint(x:901,y:21)],red)
                let route = NSBezierPath()
                route.move(to:CGPoint(x:1121,y:153))
                for (x,y) in [(1121,209),(876,209),(811,174)] {
                    route.line(to:CGPoint(x:x,y:y))
                }
                red.setStroke()
                route.lineWidth = 7
                route.stroke()
                signInk("駅前広場",1062,235,118,24,ink)
            } else {
                for i in 0..<4 {
                    let x = CGFloat(i)*310
                    let accent = [pine,red,blue,ink][i]
                    block(x,0,310,310,[rgb(0.81,0.76,0.63),rgb(0.95,0.78,0.57),rgb(0.8,0.86,0.91),rgb(0.61,0.78,0.75)][i])
                    switch i {
                    case 0:
                        for side:CGFloat in [-1,1] {
                            let u = x+155
                            for j in 0..<5 {
                                let k = CGFloat(j), scale = pow(0.71,k)
                                let edge = u+side*155*scale, next = u+side*110*scale
                                let h = 119*scale
                                shape([CGPoint(x:edge,y:149-h),CGPoint(x:edge,y:149+h),
                                       CGPoint(x:next,y:149+h*0.71),CGPoint(x:next,y:149-h*0.71)],
                                      [ink,pine,red,blue][j%4].withAlphaComponent(0.72))
                                block(edge-2,149-h,5,h*2,paper)
                                block(min(edge,next),149+h*0.42,abs(next-edge),h*0.19,gold)
                                block(min(edge,next)+3,149-h*0.53,abs(next-edge)*0.6,h*0.73,paper.withAlphaComponent(0.62))
                            }
                        }
                    case 1:
                        for j in 0..<3 {
                            let u = x+58+CGFloat(j)*96
                            block(u-2,213,4,37,ink)
                            shape([CGPoint(x:u-15,y:218),CGPoint(x:u+15,y:218),CGPoint(x:u+36,y:185),CGPoint(x:u-36,y:185)],red)
                            block(u-29,93,58,49,ink)
                            block(u-33,98,66,44,red)
                            block(u-17,152,34,6,paper)
                        }
                        block(x+21,140,268,12,pine)
                        for dx:CGFloat in [40,255] { block(x+dx,66,12,74,ink) }
                    case 2:
                        block(x+29,79,252,143,blue)
                        for dx:CGFloat in [57,160] {
                            block(x+dx,141,92,43,paper)
                            block(x+dx+6,150,80,26,.white)
                        }
                        block(x+44,82,222,59,paper)
                        block(x+44,91,222,19,gold)
                        for dx:CGFloat in [37,271] {
                            block(x+dx,139,5,39,ink)
                            block(x+dx-14,174,33,24,gold)
                        }
                    default:
                        for j in 0..<3 {
                            let u = x+95+CGFloat(j)*60
                            let steam = NSBezierPath()
                            steam.move(to:CGPoint(x:u,y:137))
                            steam.curve(to:CGPoint(x:u,y:224),controlPoint1:CGPoint(x:u+43,y:173),controlPoint2:CGPoint(x:u-43,y:184))
                            steam.lineWidth = 10
                            paper.setStroke()
                            steam.stroke()
                        }
                        for j in 0..<3 {
                            let y = 76+CGFloat(j)*16
                            block(x+33,y,244,10,j==1 ? paper : blue)
                        }
                    }
                    block(x,245,310,65,paper.withAlphaComponent(0.9))
                    let w:CGFloat = [246,196,159,108][i]
                    signInk(["SHOPPING","DINING","HOTEL","SPA"][i],x+155-w/2,258,w,36,ink,.bold)
                    block(x,0,310,88,accent)
                    signInk(["ショップ","レストラン","ホテル","天然温泉"][i],x+83,51,144,29,paper,.semibold)
                }
            }
        }
    }

    private static func rinkaiTactileMap() -> NSImage {
        bitmap(width:1008,height:840) { rect in
            let ink = rgb(0.12,0.13,0.17), paper = rgb(0.94,0.92,0.84)
            let yellow = rgb(1,0.81,0.13)
            paper.setFill()
            rect.fill()
            ink.setFill()
            rect.insetBy(dx:24,dy:24).fill()
            signInk("国際展示場駅　構内案内図",69,744,506,43,paper,.bold)
            signInk("Kokusai-tenjijo Station",604,745,324,23,paper,.medium)
            func line(_ points:[CGPoint],_ width:CGFloat,_ color:NSColor) {
                let path = NSBezierPath()
                path.move(to:points[0])
                for pt in points.dropFirst() { path.line(to:pt) }
                path.lineWidth = width
                path.lineJoinStyle = .round
                color.setStroke()
                path.stroke()
            }
            func outline(_ box:CGRect) {
                let path = NSBezierPath(rect:box)
                path.lineWidth = 7
                paper.setStroke()
                path.stroke()
            }
            signInk("1F",63,636,54,36,paper,.bold)
            outline(CGRect(x:144,y:405,width:788,height:219))
            for (letter,x) in [("A",CGFloat(238)),("B",496),("C",824)] {
                ink.setFill()
                CGRect(x:x-27,y:611,width:54,height:25).fill()
                signInk("出口 "+letter,x-49,657,98,31,paper,.bold)
                signInk("Exit "+letter,x-34,635,68,15,paper)
                line([CGPoint(x:x,y:619),CGPoint(x:x,y:560)],10,yellow)
            }
            line([CGPoint(x:238,y:560),CGPoint(x:824,y:560)],10,yellow)
            for (x,y) in [(CGFloat(528),CGFloat(445)),(591,596),(604,497)] {
                line([CGPoint(x:x,y:560),CGPoint(x:x,y:y)],10,yellow)
            }
            for x:CGFloat in [238,496,528,591,604,824] {
                yellow.setFill()
                NSBezierPath(ovalIn:CGRect(x:x-10,y:550,width:20,height:20)).fill()
            }
            for x:CGFloat in [222,397,688,862] {
                outline(CGRect(x:x-23,y:423,width:46,height:50))
                for j in 1...3 { CGRect(x:x-18,y:422+CGFloat(j)*13,width:36,height:5).fill() }
            }
            for j in 0..<7 {
                paper.setFill()
                CGRect(x:454+j*15,y:480,width:7,height:27).fill()
            }
            signInk("改札",460,419,50,21,paper,.bold)
            signInk("きっぷ",584,458,67,21,paper,.bold)
            signInk("WC",161,467,44,23,paper,.bold)
            signInk("EV",524,415,37,18,paper,.bold)
            signInk("現在地",627,584,83,25,yellow,.bold)
            rgb(0.96,0.23,0.14).setFill()
            NSBezierPath(ovalIn:CGRect(x:577,y:582,width:28,height:28)).fill()
            signInk("B1",60,305,57,36,paper,.bold)
            outline(CGRect(x:144,y:225,width:788,height:105))
            for x:CGFloat in [222,397,528,688,862] { outline(CGRect(x:x-17,y:263,width:34,height:30)) }
            signInk("2　新木場方面",158,342,186,24,paper,.bold)
            signInk("1　大井町・大崎方面",677,188,240,24,paper,.bold)
            paper.setFill()
            CGRect(x:47,y:46,width:914,height:111).fill()
            for (i,t) in ["現在地","改札口","きっぷうりば","エレベーター","お手洗い"].enumerated() {
                let x = 62+CGFloat(i)*181
                signInk(t,x,66,min(146,CGFloat(t.count)*24),22,ink,.semibold)
                signInk(["●","▥","切符","EV","WC"][i],x,101,i==0 ? 29 : 47,32,ink,.bold)
            }
        }
    }

    private static func rinkaiLiftPlate(concourse:Bool) -> NSImage {
        bitmap(width:380,height:1430) { rect in
            let navy = rgb(0.065,0.15,0.34)
            navy.setFill()
            rect.fill()
            for (y,color) in [(CGFloat(1040),rgb(0.15,0.69,0.71)),(1004,NSColor.white)] {
                let curve = NSBezierPath()
                curve.move(to:.zero)
                curve.line(to:CGPoint(x:0,y:y))
                curve.curve(to:CGPoint(x:380,y:y),controlPoint1:CGPoint(x:132,y:y+65),controlPoint2:CGPoint(x:248,y:y+65))
                curve.line(to:CGPoint(x:380,y:0))
                color.setFill()
                curve.fill()
            }
            NSColor.white.setStroke()
            NSColor.white.setFill()
            let frame = NSBezierPath(rect:CGRect(x:125,y:1163,width:130,height:132))
            frame.lineWidth = 10
            frame.stroke()
            for x in [154,190,226] {
                NSBezierPath(ovalIn:CGRect(x:x-11,y:1251,width:22,height:22)).fill()
                NSBezierPath(roundedRect:CGRect(x:x-14,y:1208,width:28,height:40),xRadius:6,yRadius:6).fill()
                for dx in [-10,2] { CGRect(x:x+dx,y:1183,width:8,height:36).fill() }
            }
            for (x,dy) in [(CGFloat(155),CGFloat(-1)),(225,1)] {
                let arrow = NSBezierPath()
                arrow.move(to:CGPoint(x:x,y:1348-30*dy))
                arrow.line(to:CGPoint(x:x,y:1348+30*dy))
                arrow.move(to:CGPoint(x:x-30,y:1348))
                arrow.line(to:CGPoint(x:x,y:1348+30*dy))
                arrow.line(to:CGPoint(x:x+30,y:1348))
                arrow.lineWidth = 11
                arrow.stroke()
            }
            signInk("エレベーター",22,846,336,48,navy,.semibold)
            signInk("Elevator",105,810,170,25,navy,.medium)
            for row in 0...1 {
                let y = CGFloat(490-row*94)
                let here = (row==0)==concourse
                let ink = here ? navy : rgb(0.37,0.4,0.44)
                ink.setFill()
                CGRect(x:16,y:y,width:56,height:88).fill()
                signInk(row==0 ? "1F" : "B1",24,y+30,40,28,.white,.bold)
                signInk(row==0 ? "改札口・出口" : "ホーム",86,y+48,row==0 ? 240 : 130,35,ink,.medium)
                signInk(row==0 ? "Ticket Gate / Exit" : "Platforms",86,y+9,row==0 ? 240 : 132,23,ink)
            }
        }
    }

    private static func rinkaiFascia(_ rect:CGRect,_ samples:[(CGFloat,CGFloat,CGFloat)]) {
        let colors = samples.map { rgb($0.0/255,$0.1/255,$0.2/255) }
        NSGradient(colors:colors)?.draw(in:rect,angle:0)
    }

    private static func rinkaiGateLettering(_ ctx:CGContext) {
        ctx.saveGState()
        ctx.translateBy(x:0,y:204)
        ctx.scaleBy(x:1,y:-1)
        ctx.setFillColor(rgb(0.24,0.16,0.025).cgColor)
        // 改札
        rinkaiOutline(ctx,1640,30,[
                [1407,729,1669,729,1697,743,1707,761,1705,909,1701,951,1689,1005,1685,1079,1657,1193,1651,1237,1629,1289,
                 1625,1323,1611,1353,1605,1383,1589,1411,1567,1433,1547,1431,1513,1397,1511,1387,1495,1365,1477,1309,1445,1253,
                 1431,1207,1413,1171,1407,1137,1385,1091,1381,1053,1367,1015,1365,975,1345,925,1345,875,1339,837,1351,791,
                 1373,749,1387,737],
                [3195,225,3177,237,3171,267,3165,379,3169,403,3167,485,3171,511,3169,591,3173,639,3171,795,3175,817,
                 3175,913,3171,945,3175,969,3177,1397,3181,1453,3183,1717,3189,1773,3181,1841,3191,1873,3197,2015,3213,2053,
                 3231,2075,3261,2097,3289,2105,3445,2109,3493,2103,3521,2109,3715,2111,3741,2105,3797,2103,3843,2081,3861,2063,
                 3891,2003,3895,1953,3909,1905,3913,1871,3911,1825,3919,1795,3917,1753,3923,1731,3923,1669,3911,1595,3903,1579,
                 3875,1563,3825,1559,3781,1541,3767,1541,3757,1547,3749,1615,3747,1709,3739,1747,3735,1817,3719,1877,3689,1911,
                 3667,1919,3567,1917,3541,1923,3483,1915,3469,1917,3445,1929,3421,1931,3385,1905,3367,1875,3361,1847,3361,1733,
                 3353,1569,3357,1521,3351,1417,3353,1115,3349,1047,3353,1007,3349,941,3353,881,3345,729,3347,539,3341,499,
                 3345,401,3341,385,3343,339,3337,277,3331,253,3321,235,3305,225],
                [2611,219,2587,231,2571,249,2557,313,2555,343,2561,409,2555,481,2559,519,2557,567,2547,591,2523,613,
                 2503,621,2437,615,2359,617,2333,609,2305,609,2239,617,2225,635,2221,761,2223,773,2235,789,2271,797,
                 2369,799,2441,795,2479,799,2515,811,2523,827,2505,931,2491,957,2483,991,2461,1033,2455,1061,2437,1105,
                 2411,1145,2389,1201,2361,1241,2343,1279,2331,1291,2297,1347,2219,1437,2217,1463,2233,1549,2249,1581,2265,1635,
                 2283,1655,2311,1653,2369,1571,2391,1515,2417,1477,2433,1437,2449,1415,2459,1377,2485,1329,2493,1293,2519,1251,
                 2529,1217,2541,1205,2555,1211,2569,1243,2573,1363,2579,1915,2583,1935,2581,2103,2585,2119,2605,2133,2673,2137,
                 2709,2133,2727,2123,2739,2105,2739,1989,2733,1953,2739,1871,2735,1853,2737,1785,2733,1771,2731,1427,2723,1329,
                 2731,1233,2749,1207,2759,1207,2773,1217,2803,1275,2809,1299,2833,1339,2843,1375,2855,1385,2907,1475,2925,1493,
                 2947,1493,2967,1479,2979,1459,3017,1359,3011,1329,2981,1303,2967,1273,2919,1221,2901,1181,2873,1157,2863,1133,
                 2841,1109,2821,1065,2793,1027,2775,985,2747,941,2729,867,2727,829,2745,805,2767,795,2973,801,3027,785,
                 3035,771,3035,757,3029,735,3027,679,3011,617,2991,611,2851,611,2823,617,2787,617,2753,609,2729,593,
                 2715,563,2719,469,2715,419,2721,369,2711,269,2695,237,2677,223,2661,219],
                [325,299,313,315,307,359,307,433,311,457,319,471,333,477,377,483,419,477,529,483,675,477,
                 771,481,787,489,801,511,809,569,813,715,811,871,805,895,783,919,759,929,681,923,641,931,
                 617,923,597,923,547,935,479,931,459,925,411,925,399,929,379,945,373,1017,379,1551,385,1655,
                 381,1751,387,1803,385,1845,393,1911,413,1953,429,1969,461,1989,503,1997,575,1995,601,2001,665,1997,
                 727,2001,869,1999,947,1971,977,1939,995,1893,1015,1795,1017,1747,1025,1719,1029,1635,1023,1609,1025,1577,
                 1013,1561,967,1557,933,1535,915,1531,885,1531,875,1539,875,1581,865,1611,859,1661,857,1731,837,1777,
                 819,1799,791,1813,741,1807,681,1817,609,1813,587,1801,555,1765,547,1733,545,1533,539,1445,543,1341,
                 537,1297,535,1203,541,1133,549,1119,569,1109,621,1107,697,1113,759,1109,825,1111,839,1107,941,1111,
                 987,1095,1017,1095,1059,1129,1087,1159,1105,1171,1119,1173,1141,1159,1159,1133,1195,1097,1217,1093,1227,1097,
                 1241,1115,1281,1233,1293,1297,1317,1345,1323,1367,1351,1417,1375,1493,1391,1523,1435,1581,1443,1607,1443,1635,
                 1415,1685,1369,1727,1353,1751,1331,1773,1229,1841,1185,1879,1157,1895,1129,1901,1099,1915,1079,1929,1065,1933,
                 1049,1947,1049,1959,1061,1981,1081,2049,1099,2073,1113,2103,1129,2117,1145,2121,1169,2119,1201,2103,1255,2059,
                 1331,2007,1359,1979,1409,1941,1479,1875,1499,1847,1523,1831,1535,1817,1553,1805,1575,1803,1607,1821,1623,1847,
                 1655,1877,1689,1921,1717,1943,1757,1989,1795,2011,1821,2039,1857,2059,1903,2101,1933,2113,1957,2105,1973,2087,
                 2021,1987,2027,1961,2027,1945,2021,1933,1973,1897,1963,1895,1911,1851,1877,1831,1847,1801,1805,1771,1783,1741,
                 1741,1707,1707,1669,1687,1619,1685,1597,1693,1563,1749,1447,1761,1411,1767,1371,1781,1351,1797,1313,1815,1203,
                 1829,1157,1833,1111,1845,1077,1845,1033,1855,999,1855,955,1861,935,1863,883,1873,837,1873,789,1879,761,
                 1889,747,1919,731,1981,727,1989,721,1995,705,1999,629,1987,555,1971,539,1957,535,1643,539,1599,533,
                 1563,539,1513,539,1481,533,1459,515,1449,497,1449,477,1463,433,1465,391,1481,337,1483,281,1477,241,
                 1461,227,1439,221,1359,209,1337,211,1325,219,1319,235,1287,423,1245,569,1241,597,1205,691,1195,707,
                 1187,741,1159,807,1141,827,1129,855,1103,891,1079,943,1039,991,1021,997,993,985,981,965,983,911,
                 979,885,983,847,979,807,983,713,977,605,979,499,967,317,959,301,927,287,777,289,755,293,
                 691,289,615,291,595,287,551,293,509,289,409,295,345,291],
        ])
        // Ticket Gate
        rinkaiOutline(ctx,1900,28,[
                [4117,815,4137,829,4145,845,4145,891,4151,911,4149,947,4121,1011,4085,1045,4035,1065,4001,1065,3963,1049,
                 3945,1031,3931,995,3927,931,3933,909,3957,883,3977,851,3997,835,4023,825,4089,815],
                [4823,723,4839,693,4843,669,4857,637,4909,593,4923,585,4947,581,4997,585,5029,601,5077,667,5091,703,
                 5091,727,5085,741,5073,755,5053,763,4973,763,4895,769,4833,753,4823,743],
                [2087,701,2117,635,2141,605,2189,581,2231,579,2289,599,2313,619,2343,671,2349,723,2343,741,2327,757,
                 2311,763,2205,761,2137,769,2111,763,2091,747,2085,731],
                [797,521,777,525,765,537,753,597,753,1041,757,1063,755,1097,761,1115,779,1129,813,1133,833,1123,
                 849,1089,845,1019,851,951,851,695,847,677,847,577,835,541,819,525],
                [4905,515,4843,541,4781,605,4735,699,4723,787,4715,813,4715,859,4731,961,4751,1009,4781,1059,4831,1109,
                 4857,1121,4933,1141,5011,1143,5075,1139,5109,1123,5139,1101,5147,1085,5143,1065,5115,1051,5083,1051,5037,1065,
                 4965,1065,4933,1049,4897,1043,4877,1033,4839,981,4825,935,4819,871,4823,859,4833,849,4851,841,4907,843,
                 4965,839,4987,845,5105,843,5131,851,5155,851,5177,835,5189,803,5187,749,5175,701,5169,653,5155,621,
                 5143,605,5091,555,5043,525,4997,511],
                [3933,521,3897,539,3881,555,3873,577,3885,595,3895,599,3945,599,3983,583,4033,579,4085,599,4115,623,
                 4131,653,4139,685,4137,707,4117,731,4097,743,3997,761,3949,777,3879,829,3851,867,3835,903,3831,1009,
                 3835,1039,3857,1071,3871,1105,3895,1123,3931,1141,3981,1143,4069,1127,4121,1095,4143,1099,4163,1123,4175,1129,
                 4211,1133,4227,1127,4243,1109,4249,1089,4243,921,4241,713,4227,637,4201,585,4149,537,4119,521,4041,505,
                 3977,509],
                [2269,503,2205,511,2173,509,2127,523,2103,537,2055,585,2031,621,1997,699,1979,795,1983,889,1995,963,
                 2011,995,2021,1005,2043,1053,2091,1093,2155,1127,2235,1141,2297,1129,2351,1125,2385,1115,2407,1095,2409,1073,
                 2405,1061,2389,1049,2351,1053,2279,1051,2233,1061,2187,1049,2133,1013,2107,983,2089,945,2085,899,2073,871,
                 2075,857,2089,841,2111,835,2153,841,2267,841,2307,835,2415,843,2433,835,2447,797,2437,691,2405,611,
                 2377,581,2365,557,2353,545],
                [1301,501,1195,511,1139,521,1071,571,1051,591,1039,613,1009,649,973,767,969,795,969,885,983,923,
                 987,971,999,991,1005,1015,1069,1089,1133,1121,1189,1141,1301,1137,1333,1127,1363,1107,1377,1069,1369,1053,
                 1351,1043,1323,1043,1247,1055,1193,1047,1135,1017,1109,975,1097,963,1081,931,1067,857,1067,799,1077,771,
                 1081,731,1091,711,1101,673,1113,655,1151,619,1179,599,1209,589,1339,593,1367,579,1375,563,1369,539,
                 1351,521,1331,509],
                [4455,367,4429,377,4423,385,4421,441,4405,485,4373,519,4345,539,4339,557,4347,579,4363,593,4389,603,
                 4405,631,4409,695,4419,745,4423,817,4423,997,4431,1045,4441,1075,4459,1103,4491,1125,4535,1141,4579,1139,
                 4613,1127,4629,1113,4635,1099,4635,1081,4631,1071,4613,1059,4553,1047,4535,1027,4521,999,4515,917,4515,797,
                 4509,679,4523,623,4541,603,4559,597,4611,593,4631,579,4643,555,4639,545,4627,535,4599,525,4543,517,
                 4525,509,4505,485,4503,395,4499,383,4485,369],
                [2633,357,2613,363,2603,375,2595,451,2583,485,2565,505,2521,539,2519,559,2531,583,2569,605,2581,621,
                 2585,639,2585,665,2593,701,2591,811,2595,853,2591,969,2605,1061,2637,1107,2683,1139,2731,1139,2785,1129,
                 2803,1121,2811,1109,2811,1091,2803,1073,2791,1063,2731,1047,2709,1029,2687,997,2683,713,2693,633,2701,609,
                 2717,597,2735,593,2783,593,2801,583,2809,567,2811,547,2805,531,2793,523,2717,515,2693,501,2681,477,
                 2677,419,2665,371,2657,361],
                [781,279,769,283,753,301,743,327,743,355,751,373,765,389,787,399,803,399,829,387,841,373,
                 849,351,849,323,839,305,819,287,799,279],
                [151,269,129,287,123,301,125,323,145,357,155,361,301,361,313,365,329,379,343,441,349,507,
                 345,619,357,903,353,1089,361,1111,375,1123,391,1129,417,1129,439,1113,449,1089,449,975,441,795,
                 445,633,439,483,451,447,455,389,459,379,477,361,489,357,585,361,645,351,663,339,671,321,
                 671,301,659,281,631,271,509,271,477,277,371,271,235,279,181,269],
                [3479,265,3371,287,3341,299,3277,335,3257,353,3237,385,3181,445,3129,575,3123,633,3113,669,3117,761,
                 3113,811,3127,841,3147,917,3167,963,3211,1033,3227,1049,3291,1093,3361,1125,3431,1139,3537,1139,3579,1129,
                 3667,1119,3695,1109,3715,1095,3729,1071,3735,1007,3733,839,3719,757,3719,703,3701,693,3643,683,3543,683,
                 3525,687,3501,703,3495,717,3495,739,3501,753,3517,763,3583,765,3611,775,3621,785,3639,845,3637,931,
                 3641,993,3635,1015,3621,1033,3601,1043,3509,1055,3465,1053,3375,1033,3341,1011,3303,977,3255,917,3241,877,
                 3225,851,3219,815,3219,763,3211,725,3213,655,3243,541,3271,489,3303,443,3347,407,3373,379,3403,367,
                 3489,355,3575,357,3647,371,3665,365,3683,343,3679,313,3667,297,3645,285,3591,275,3543,273,3509,265],
                [1521,235,1507,255,1501,277,1495,373,1499,575,1495,765,1499,791,1499,935,1503,951,1499,997,1501,1093,
                 1515,1117,1531,1127,1565,1127,1587,1111,1595,1081,1599,1019,1597,943,1615,877,1625,867,1639,863,1661,873,
                 1683,895,1711,945,1745,989,1771,1043,1825,1109,1861,1125,1889,1125,1909,1119,1921,1105,1919,1079,1887,1043,
                 1873,1005,1847,981,1829,949,1813,931,1795,889,1757,853,1749,815,1739,799,1733,771,1739,745,1761,723,
                 1831,629,1833,619,1861,577,1877,525,1859,517,1837,517,1807,525,1789,543,1765,581,1739,605,1705,661,
                 1643,737,1631,747,1613,747,1595,725,1591,519,1595,491,1595,329,1583,249,1573,235,1561,231],
        ])
        ctx.restoreGState()
        let ink = rgb(0.32,0.23,0.055)
        signInk("检票口",1910,43,101,35,ink,.light)
        signInk("剪票口",2047,44,100,35,ink,.regular)
        signInk("개찰구",2181,42,102,35,ink,.light)
    }

    private static func rinkaiExits(side:Bool = false) -> NSImage {
        bitmap(width:3500,height:175) { rect in
            let yellow = rgb(0.99,0.9,0.24)
            var ink = rgb(0.14,0.105,0.035)
            if side {
                yellow.setFill()
                rect.fill()
            } else {
                rinkaiFascia(rect,[(226,222,72),(224,219,70),(220,214,72),(216,210,68),
                                   (222,216,78),(230,225,93),(239,237,117),(242,240,126)])
                ink = rgb(0.26,0.19,0.024)
            }
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.translateBy(x:0,y:175)
            ctx.scaleBy(x:1,y:-1)
            ctx.setFillColor(ink.cgColor)
            rinkaiOutline(ctx,8,48,[
                [803,283,759,287,687,285,653,299,585,379,545,437,509,475,423,599,393,619,359,673,313,717,
                 293,757,267,783,245,817,219,841,181,897,137,939,121,961,123,991,155,1045,213,1107,283,1201,
                 309,1227,395,1349,497,1473,523,1499,553,1541,581,1569,621,1629,651,1657,685,1669,839,1669,859,1657,
                 863,1649,851,1617,795,1569,773,1535,743,1507,709,1455,679,1429,645,1375,601,1333,579,1295,553,1267,
                 529,1227,505,1201,473,1153,461,1125,461,1115,477,1097,517,1089,925,1093,1079,1087,1281,1087,1321,1091,
                 1337,1085,1347,1075,1351,1063,1351,1017,1341,967,1343,903,1339,889,1327,875,1283,865,1249,865,1219,873,
                 1153,875,1129,867,1065,873,1043,863,983,865,947,861,915,865,889,859,619,863,585,869,523,869,
                 507,859,473,821,469,805,473,779,535,719,567,669,629,609,649,573,685,525,709,501,711,493,
                 763,431,821,371,851,315,853,297,835,287],
            ])
            rinkaiOutline(ctx,252,42,[
                [671,503,689,505,713,545,729,637,745,683,755,743,773,797,793,881,809,921,825,995,837,1023,
                 845,1077,869,1141,871,1169,865,1187,837,1221,821,1227,751,1225,705,1229,687,1225,639,1225,547,1231,
                 527,1225,507,1211,489,1185,491,1115,515,1063,525,993,579,819,583,779,609,695,617,639,633,575,
                 651,525],
                [619,317,601,331,587,361,581,399,565,443,549,531,535,581,523,607,517,647,489,753,473,795,
                 455,881,431,943,423,993,397,1067,389,1119,363,1193,351,1267,329,1319,309,1413,289,1469,263,1573,
                 251,1601,239,1667,203,1757,197,1787,199,1813,217,1831,273,1831,309,1817,327,1799,339,1761,345,1709,
                 357,1683,389,1573,427,1401,439,1367,453,1351,477,1339,523,1343,585,1339,629,1343,675,1339,757,1343,
                 855,1337,897,1353,921,1385,923,1413,947,1471,969,1571,991,1633,1003,1701,1015,1739,1019,1783,1025,1797,
                 1037,1813,1067,1829,1147,1829,1157,1823,1163,1811,1159,1755,1133,1699,1109,1591,1081,1523,1063,1425,1021,1283,
                 1013,1229,1001,1207,965,1071,955,1055,941,1011,939,973,921,917,917,879,891,805,867,701,841,631,
                 819,529,797,471,787,411,773,365,757,335,733,315,711,315,691,323,667,323,643,315],
            ])
            rinkaiOutline(ctx,1075,42,[
                [449,1033,469,1029,539,1033,627,1031,707,1051,775,1079,801,1097,839,1135,871,1179,903,1243,913,1281,
                 917,1401,909,1475,901,1501,867,1569,815,1621,789,1641,757,1657,707,1673,639,1687,557,1693,509,1693,
                 471,1687,445,1673,429,1653,411,1601,411,1559,417,1525,419,1081,425,1053],
                [465,343,503,337,649,339,675,343,703,357,725,361,757,377,801,409,835,447,857,489,871,539,
                 877,589,877,659,867,727,837,787,793,841,755,873,675,915,653,919,617,909,521,907,493,915,
                 477,913,453,903,423,871,413,849,413,409,429,371],
                [345,235,315,249,295,269,287,355,285,645,291,815,287,875,291,1137,283,1205,287,1377,283,1475,
                 289,1531,281,1723,283,1779,297,1799,315,1807,343,1811,465,1817,585,1817,637,1811,691,1811,757,1795,
                 817,1769,851,1763,875,1749,907,1717,935,1701,949,1687,955,1675,981,1651,999,1619,1005,1595,1029,1551,
                 1037,1501,1059,1441,1055,1393,1057,1335,1045,1243,1027,1203,1015,1187,999,1131,951,1069,907,1033,871,989,
                 839,961,829,939,839,913,883,887,953,821,965,803,985,731,999,705,1009,669,1009,651,1001,621,
                 1001,531,997,503,979,451,933,359,883,313,875,311,867,301,829,279,805,259,757,249,725,235,
                 653,221,501,217,439,229],
            ])
            if !side { ctx.setFillColor(rgb(0.48,0.38,0.14).cgColor) }
            rinkaiOutline(ctx,3290,42,[
                [863,233,843,237,785,263,713,283,619,335,563,391,515,427,475,473,455,517,439,541,423,581,
                 397,621,377,695,361,729,351,765,343,833,329,879,317,993,321,1173,345,1331,359,1359,379,1443,
                 475,1635,493,1655,531,1685,575,1735,617,1765,691,1803,699,1811,749,1829,771,1831,809,1845,863,1857,
                 933,1855,991,1865,1029,1863,1137,1847,1183,1831,1201,1829,1237,1813,1263,1795,1279,1775,1281,1753,1267,1709,
                 1257,1693,1235,1679,1213,1679,1153,1703,1103,1715,1011,1713,967,1719,921,1719,853,1693,799,1685,749,1657,
                 703,1625,639,1565,605,1541,585,1519,537,1427,491,1303,481,1261,479,1221,471,1183,465,999,477,827,
                 547,635,587,573,665,483,715,443,811,395,877,377,969,365,1021,375,1097,379,1163,401,1209,403,
                 1219,399,1237,375,1245,343,1245,317,1233,291,1203,265,1161,251,1107,247,1017,227],
            ])
            rinkaiOutline(ctx,3381,42,[
                [685,323,651,333,635,349,637,371,679,415,717,483,777,567,799,593,839,623,889,697,939,753,
                 969,779,987,803,1013,825,1021,845,1021,861,1013,881,983,903,905,903,855,919,787,927,719,921,
                 521,927,479,921,439,925,267,925,229,919,167,921,157,925,139,943,135,957,133,1013,121,1049,
                 113,1113,121,1141,139,1159,171,1171,239,1161,353,1167,505,1167,679,1159,733,1167,855,1169,963,1159,
                 991,1163,1015,1175,1033,1201,1029,1229,957,1327,935,1381,913,1405,891,1421,857,1477,795,1545,779,1569,
                 715,1631,667,1693,667,1725,685,1745,731,1757,793,1759,859,1749,887,1735,905,1717,919,1691,947,1665,
                 983,1621,999,1593,1045,1543,1065,1505,1101,1461,1113,1437,1207,1331,1241,1273,1307,1207,1333,1171,1381,1087,
                 1391,1019,1379,989,1355,965,1331,923,1293,893,1227,829,1203,777,1185,749,1155,717,1097,669,1079,635,
                 1017,581,997,545,949,479,891,417,869,381,851,363,821,349,777,341,743,329],
            ])
            ctx.restoreGState()
            ctx.scaleBy(x:2.5,y:2.5)
            rgb(0.57,0.51,0.25).setFill()
            for x in [342,690,1043] { CGRect(x:x,y:0,width:2,height:70).fill() }
            func exit(_ x:CGFloat) {
                signInk("出口",x,24,37,22,ink,.light)
                signInk("Exit",x,6.5,17,11,ink,.light)
                signInk("출구",x+27,6.5,18,11,ink,.light)
            }
            exit(50)
            signInk("新交通ゆりかもめ",148,24,145,20,ink,.light)
            signInk("方面",296,24,25,15,ink,.light)
            signInk("for YURIKAMOME",148,7,88,11,ink)
            exit(381)
            signInk("国際展示場",468,38,46,10,ink)
            signInk("（東京ビッグサイト）方面",468,24,89,10,ink)
            signInk("for Tokyo International Exhibition Center",468,14,104,6,ink)
            signInk("(Tokyo Big Sight)",468,6,42,6,ink)
            rgb(0.85,0.8,0.69).setFill()
            CGRect(x:592,y:0,width:200,height:58).fill()
            rgb(0.59,0.54,0.43).setFill()
            for x in [597,787] {
                for y in [5,51] { NSBezierPath(ovalIn:CGRect(x:x,y:y,width:2,height:2)).fill() }
            }
            if !side { ink = rgb(0.36,0.285,0.04) }
            for (x,taxi) in [(CGFloat(804),false),(906,true)] {
                let textX = taxi ? 926 : x+24
                signInk(taxi ? "タクシーのりば" : "バスのりば",textX,20,taxi ? 84 : 57,13,ink)
                signInk(taxi ? "Taxi Stand" : "Bus Stop",textX,7,taxi ? 33 : 29,7,ink)
                let width:CGFloat = taxi ? 11 : 17
                ink.setFill()
                NSBezierPath(roundedRect:CGRect(x:x,y:17,width:width,height:taxi ? 5 : 9),xRadius:1.5,yRadius:1.5).fill()
                for dx in [CGFloat(2),width-5] { NSBezierPath(ovalIn:CGRect(x:x+dx,y:15,width:3,height:3)).fill() }
                if taxi {
                    NSBezierPath(roundedRect:CGRect(x:x+1,y:20,width:9,height:6),xRadius:2,yRadius:2).fill()
                    signInk("TAXI",x-3,28,17,5,ink,.bold)
                    yellow.setFill()
                    CGRect(x:x+2,y:22,width:7,height:3).fill()
                    for dx:CGFloat in [1,8] { NSBezierPath(ovalIn:CGRect(x:x+dx,y:19,width:2,height:2)).fill() }
                } else {
                    yellow.setFill()
                    for i in 0..<4 { CGRect(x:x+1+CGFloat(i*4),y:22,width:3,height:3).fill() }
                }
            }
            if !side { ink = rgb(0.435,0.36,0.11) }
            signInk("有明コロシアム",1084,25,136,21,ink,.light)
            signInk("方面",1223,25,30,16,ink,.light)
            signInk("for Ariake Coliseum",1154,7,99,11,ink)
            exit(1265)
        }
    }

    private static func rinkaiConsoleCase(_ rect:CGRect) {
        NSGradient(starting:rgb(0.08,0.09,0.105),ending:rgb(0.16,0.18,0.22))?.draw(in:rect,angle:90)
    }

    private static func rinkaiLEDRow(_ frame:CGRect,columns:Int,english:Bool = false,shinKiba:(CGFloat,CGFloat)? = nil,draw:() -> Void) {
        let strip = bitmap(width:columns,height:20) { bounds in
            rgb(0.048,0.061,0.077).setFill()
            bounds.fill()
            if let (origin,pitch) = shinKiba { rinkaiShinKiba(origin,pitch:pitch,split:columns==352) }
            draw()
        }
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        ctx.interpolationQuality = .none
        strip.draw(in:frame,from:.zero,operation:.copy,fraction:1)
        ctx.restoreGState()
        let dx = frame.width/CGFloat(columns), dy = frame.height/20
        ctx.saveGState()
        ctx.clip(to:frame.insetBy(dx:0,dy:dy))
        ctx.interpolationQuality = .high
        for offset in [CGPoint(x:dx,y:0),CGPoint(x:-dx,y:0),CGPoint(x:0,y:dy),CGPoint(x:0,y:-dy)] {
            strip.draw(in:frame.offsetBy(dx:offset.x,dy:offset.y),from:.zero,operation:.plusLighter,fraction:0.105)
        }
        if english {
            ctx.saveGState()
            ctx.clip(to:CGRect(x:frame.minX+40*dx,y:frame.minY,width:frame.width-40*dx,height:frame.height))
            for offset in [CGPoint(x:-0.55,y:0),CGPoint(x:0.36,y:0),CGPoint(x:0,y:-0.54),CGPoint(x:0,y:0.34)] {
                strip.draw(in:frame.offsetBy(dx:offset.x*dx,dy:offset.y*dy),from:.zero,operation:.plusLighter,fraction:0.30)
            }
            let destination = CGRect(x:frame.minX+40*dx,y:frame.minY,width:68*dx,height:frame.height)
            ctx.clip(to:destination)
            let source = CGRect(x:40,y:0,width:69,height:20)
            strip.draw(in:destination.offsetBy(dx:0,dy:-dy*0.65),from:source,operation:.plusLighter,fraction:0.64)
            ctx.restoreGState()
        }
        let reflection = bitmap(width:columns/5,height:4) { bounds in
            NSGraphicsContext.current!.imageInterpolation = .high
            strip.draw(in:bounds)
        }
        reflection.draw(in:frame,from:.zero,operation:.plusLighter,fraction:0.12)
        if let (origin,pitch) = shinKiba {
            ctx.translateBy(x:frame.minX,y:frame.minY)
            ctx.scaleBy(x:dx,y:dy)
            ctx.setBlendMode(.plusLighter)
            for (spread,alpha) in [(CGFloat(0.43),CGFloat(0.36)),(0.29,0.55)] {
                rgb(0.86,0.88,1,alpha).setFill()
                rinkaiShinKiba(origin,pitch:pitch,split:columns==352,spread:spread)
            }
        }
        ctx.restoreGState()
        rgb(0,0,0,0.36).setFill()
        for i in 1..<columns {
            CGRect(x:frame.minX+(CGFloat(i)-1/12)*dx,y:frame.minY,width:dx/6,height:frame.height).fill()
        }
        for i in 1..<20 {
            CGRect(x:frame.minX,y:frame.minY+(CGFloat(i)-1/12)*dy,width:frame.width,height:dy/6).fill()
        }
    }

    private static let shinKibaDots = [[
            0x06006,0x0601f,0x3fefe,0x3fef8,0x18cc0,0x18cc0,
            0x0d8c0,0x7feff,0x7feff,0x060cc,0x7fecc,0x7fecc,
            0x0f0cc,0x1f8cc,0x36dcc,0x76d8c,0x6638c,0x0670c
        ], [
            0x00300,0x00300,0x00300,0x00300,0x7ffff,0x7ffff,
            0x00fc0,0x01fe0,0x01b60,0x03b70,0x07338,0x0e31c,
            0x1c30e,0x38307,0x70303,0x60301,0x00300,0x00300
        ], [
            0x18ffe,0x18ffe,0x18c06,0x18ffe,0x18c06,0x7effe,
            0x7effe,0x18000,0x19fff,0x19fff,0x18600,0x18fff,
            0x19fff,0x3f99b,0x7f333,0x70663,0x00ccf,0x0198e
        ]]

    private static let splitShinKibaDots = [[
            0x0300c,0x0307c,0x3fef8,0x3fec0,0x0ccc0,0x0ccc0,
            0x3feff,0x3feff,0x078cc,0x3fecc,0x3fecc,0x078cc,
            0x0fccc,0x0fccc,0x1b78c,0x3318c,0x0330c,0x0330c
        ], [
            0x00700,0x00700,0x00700,0x00700,0x3fffe,0x3fffe,
            0x00f80,0x01fc0,0x01fc0,0x03fe0,0x07770,0x0e738,
            0x1c71c,0x3870e,0x30706,0x00700,0x00700,0x00700
        ], [
            0x0cffc,0x0cffc,0x0cc0c,0x0cffc,0x3ec0c,0x3effc,
            0x0cffc,0x0c000,0x0dffe,0x0dffe,0x0e600,0x3effe,
            0x3dffe,0x0199e,0x00736,0x00e66,0x000ce,0x0018c
        ]]

    private static func rinkaiShinKiba(_ x:CGFloat, pitch:CGFloat, split:Bool, spread:CGFloat = 0) {
        if spread == 0 { NSColor.white.setFill() }
        let path = CGMutablePath()
        for (i,rows) in (split ? splitShinKibaDots : shinKibaDots).enumerated() {
            for (row,mask) in rows.enumerated() {
                for col in 0..<19 where mask & (1 << (18-col)) != 0 {
                    let dot = CGRect(x:x+CGFloat(i)*pitch+CGFloat(col),y:CGFloat(18-row),width:1,height:1)
                    path.addRect(dot.insetBy(dx:-spread,dy:-spread*0.82))
                }
            }
        }
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.addPath(path)
        ctx.fillPath()
    }

    private static let departureDots:[Character:[UInt8]] = [
        "1":[12,28,60,108,76,12,12,12,12,12,12,12,12,12,12,12],
        "2":[60,126,195,195,195,3,6,12,24,48,96,192,192,192,255,255],
        "3":[60,126,195,195,3,6,28,28,6,3,3,3,195,195,126,60],
        "7":[255,255,3,3,6,6,12,12,24,24,24,48,48,48,48,48],
        ":":[0,0,56,56,56,0,0,0,0,0,0,56,56,56],
        "K":[195,195,198,198,204,216,240,240,216,216,204,204,198,198,195,195],
        "Ō":[0,0,60,126,195,195,195,195,195,195,195,195,195,195,126,60],
        "a":[0,0,0,0,60,126,195,3,63,127,195,195,195,199,127,59],
        "w":[0,0,0,0,195,195,195,219,219,219,219,219,126,102,102,102],
        "g":[0,0,0,0,59,127,198,198,198,124,56,96,126,255,195,195,255,126],
        "o":[0,0,0,0,60,126,195,195,195,195,195,195,195,195,126,60],
        "e":[0,0,0,0,60,126,195,195,255,255,192,192,192,195,126,60],
        "m":[0,0,0,0,230,255,219,219,219,219,219,219,219,219,219,219],
        "i":[24,24,0,0,24,24,24,24,24,24,24,24,24,24,24,24],
        "y":[0,0,0,0,195,195,195,195,195,195,195,199,127,59,3,195,126,60],
        "L":[128,128,128,128,128,128,128,128,128,128,128,128,128,128,128,254],
        "l":[64,64,64,64,64,64,64,64,64,64,64,64,64,64,64,64],
        "c":[0,0,0,0,0,60,66,128,128,128,128,128,128,128,66,60],
        "R":[248,252,198,198,198,198,252,248,216,216,204,204,204,198,198,198],
        "p":[0,0,0,0,248,252,204,204,204,204,204,204,252,248,192,192,192,192],
        "d":[6,6,6,6,62,126,198,198,198,198,198,198,198,198,126,62]
    ]

    private static func departureText(_ text:String, columns:[Int], color:NSColor = .white) {
        color.setFill()
        for (letter,x) in zip(text,columns) {
            let rows:[UInt8]
            switch (text,letter) {
            case ("Local","a"): rows = [0,0,0,0,0,60,66,2,2,62,66,130,130,130,70,58]
            case ("Local","o"): rows = [0,0,0,0,0,60,66,129,129,129,129,129,129,129,66,60]
            default:
                guard let glyph = departureDots[letter] else { continue }
                rows = glyph
            }
            if letter == "Ō" { CGRect(x:x+1,y:18,width:6,height:1).fill() }
            for (row,bits) in rows.enumerated() {
                for col in 0..<8 where bits & (128 >> col) != 0 {
                    CGRect(x:x+col,y:17-row,width:1,height:1).fill()
                }
            }
        }
    }

    private static func departureTime(_ row:Int, at x:Int) {
        departureText(row == 0 ? "7:13" : "7:21",columns:[x,x+10,x+20,x+30])
    }

    private static func rinkaiSplitDepartures(trackOne:Bool, left:Bool) -> NSImage {
        bitmap(width:2080,height:544) { rect in
            rinkaiConsoleCase(rect)
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.scaleBy(x:2,y:2)
            let printInk = rgb(0.82,0.83,0.86)
            let green = rgb(0.035,0.54,0.42), blue = rgb(0.08,0.26,0.54)
            let numeral:CGFloat = trackOne ? 34 : 47
            let inset:CGFloat = trackOne ? 0 : 5
            signInk(trackOne ? "1" : "2",left ? inset : 1040-numeral-inset,trackOne ? 189 : 192,numeral,trackOne ? 81 : 76,printInk,.medium)
            (trackOne ? green : blue).setFill()
            for y in [200,224,248] { CGRect(x:left ? 63 : 957,y:y,width:21,height:16).fill() }
            if trackOne {
                let start:CGFloat = left ? 101 : 2
                CGRect(x:start,y:203,width:937,height:9).fill()
                blue.setFill()
                for x in [start,start+497] { CGRect(x:x,y:203,width:195,height:9).fill() }
                signInk("大井町・大崎・JR埼京線（新宿）",start,225,433,38,printInk,.medium)
                signInk("方面",start+440,225,50,31,printInk,.medium)
                signInk("for Ōimachi & Ōsaki & JR Saikyo Line (Shinjuku)",start+504,219,433,29,printInk,.medium)
            } else {
                let start:CGFloat = left ? 101 : 585
                CGRect(x:start,y:203,width:354,height:9).fill()
                signInk("新木場",start,225,117,38,printInk,.medium)
                signInk("方面",start+126,225,64,31,printInk,.medium)
                signInk("for Shin-kiba",start+205,226,149,21,printInk,.medium)
            }
            let x:CGFloat = trackOne ? (left ? 56 : 58) : (left ? 39.5 : 76.5)
            rgb(0.012,0.016,0.023).setFill()
            CGRect(x:x-6,y:trackOne ? 19 : 24.5,width:936,height:trackOne ? 177 : 173).fill()
            let ink = NSColor.white
            for row in 0...2 {
                let frame = CGRect(x:x,y:trackOne ? CGFloat(138-row*57) : 140.5-CGFloat(row*56),width:924,height:54)
                rinkaiLEDRow(frame,columns:352,english:trackOne && row<2,shinKiba:!trackOne && row<2 ? (37,28) : nil) {
                    if !trackOne {
                        if row==2 {
                            signInk("とともに、マスク着用などによる咳エチ",0,1,351,18,ink,.bold)
                        } else {
                            departureTime(row,at:122)
                        }
                        return
                    }
                    if row==2 {
                        signInk("のご協力をお願いいたします。",0,2,239,16,ink,.bold)
                        signInk("りんかい線",242,2,109,16,green,.bold)
                        return
                    }
                    let local = row==0
                    rgb(0.08,0.72,1).setFill()
                    CGRect(x:0,y:0,width:40,height:20).fill()
                    if local {
                        departureText("Local",columns:[1,9,18,27,37],color:rgb(0.02,0.14,0.52))
                        departureText("Ōmiya",columns:[49,60,71,82,93])
                    } else {
                        departureText("Rapid",columns:[1,9,18,23,30])
                        departureText("Kawagoe",columns:[40,50,60,70,80,90,100])
                    }
                    departureTime(row,at:136)
                }
            }
        }
    }

    private static func rinkaiDepartures(trackOne:Bool, left:Bool, gates:Bool) -> NSImage {
        bitmap(width:1800,height:540) { rect in
            rinkaiConsoleCase(rect)
            let printInk = rgb(0.82,0.83,0.86)
            let green = rgb(0.035,0.54,0.42), blue = rgb(0.08,0.26,0.54)
            let primary = trackOne ? green : blue
            let numeral:CGFloat = trackOne ? 59 : 82
            signInk(trackOne ? "1" : "2",left ? 6 : 1794-numeral,349,numeral,148,printInk,.medium)
            let start:CGFloat = left ? (gates ? 100 : 86) : (gates ? 68 : 80)
            let title:CGFloat = trackOne ? (left ? 171 : 76) : (left ? 171 : 1004)
            if trackOne {
                signInk("大井町・大崎・JR埼京線（新宿）",title,411,744,68,printInk,.medium)
                signInk("方面",title+758,411,86,54,printInk,.medium)
                signInk("for Ōimachi & Ōsaki & JR Saikyo Line (Shinjuku)",title+868,412,left ? 748 : 712,41,printInk,.medium)
            } else {
                signInk("新木場",title,411,202,68,printInk,.medium)
                signInk("方面",title+218,411,110,54,printInk,.medium)
                signInk("for Shin-kiba",title+354,415,258,36,printInk,.medium)
            }
            primary.setFill()
            for y in [389,432,475] { CGRect(x:left ? 108 : 1662,y:y,width:32,height:32).fill() }
            let length:CGFloat = trackOne ? (left ? 1616 : 1580) : 612
            CGRect(x:title,y:382,width:length,height:16).fill()
            if trackOne {
                blue.setFill()
                for x in [title,title+length*0.54] {
                    CGRect(x:x,y:382,width:length*0.205,height:16).fill()
                }
            }
            let ink = NSColor.white
            for row in 0...2 {
                let drop = trackOne ? 0 : (gates ? [2,0,0] : [3,1,0])[row]
                let top = (gates ? 259 : 257)-108*row-drop
                let frame = CGRect(x:start,y:CGFloat(top),width:1620,height:102)
                rgb(0.08,0.085,0.10).setFill()
                frame.insetBy(dx:-5,dy:-3).fill()
                let destination:CGFloat = gates ? 86 : 45
                rinkaiLEDRow(frame,columns:360,shinKiba:!trackOne && row<2 ? (destination,30) : nil) {
                    if row==2 {
                        let ticker = trackOne ? (gates ? "ていただくとともに、マスク着用などに" : "のご協力をお願いいたします。")
                                              : (gates ? "９月２１日〜３０日　「秋の交" : "とともに、マスク着用などによる咳エチ")
                        let offset:CGFloat = trackOne ? 0 : (gates ? 101 : 5)
                        signInk(ticker,offset,1,trackOne && !gates ? 258 : 351-offset,18,ink,.bold)
                        return
                    }
                    let x:CGFloat = gates ? 40 : 0
                    if gates { signInk(trackOne ? "1番線" : "2番線",1,2,37,16,ink,.bold) }
                    if trackOne {
                        (row==0 ? green : blue).setFill()
                        CGRect(x:x,y:0,width:40,height:20).fill()
                        signInk(row==0 ? "各停" : "快速",x+1,1,38,18,ink,.bold)
                        signInk(row==0 ? "大" : "川",x+41,1,19,18,ink,.bold)
                        signInk(row==0 ? "宮" : "越",x+100,1,19,18,ink,.bold)
                        if !gates { signInk("りんかい線内  大崎",246,3,111,13,ink,.bold) }
                        else if row==1 { signInk("恵比寿  渋谷  新宿  池袋",219,3,131,13,ink,.bold) }
                    }
                    let time:CGFloat = trackOne ? (gates ? 136 : 139) : 145
                    departureTime(row,at:Int(x+time))
                }
            }
        }
    }

    private static func rinkaiClock(split:Bool) -> NSImage {
        bitmap(width:480,height:480) { rect in
            rinkaiConsoleCase(rect)
            let dial = split ? CGRect(x:70,y:18,width:340,height:334) : CGRect(x:90,y:6,width:290,height:321)
            rgb(0.47,0.49,0.41).setFill()
            CGRect(x:dial.minX,y:dial.minY,width:dial.width+11,height:dial.height+9).fill()
            NSGradient(starting:rgb(0.09,0.15,0.09),ending:rgb(0.16,0.22,0.14))?.draw(in:dial,angle:12)
            let transform = NSAffineTransform()
            transform.translateX(by:split ? 233 : 240,yBy:split ? 179 : 174)
            transform.scale(by:split ? 0.79 : 0.75)
            transform.translateX(by:-240,yBy:-240)
            transform.concat()
            let lime = rgb(0.62,0.76,0.19)
            func hand(_ fraction:CGFloat,_ inner:CGFloat,_ outer:CGFloat,_ width:CGFloat) {
                let a = fraction*2*CGFloat.pi
                let path = NSBezierPath()
                path.move(to:CGPoint(x:240+sin(a)*inner,y:240+cos(a)*inner))
                path.line(to:CGPoint(x:240+sin(a)*outer,y:240+cos(a)*outer))
                path.lineWidth = width
                (inner < 0 ? rgb(0.74,0.78,0.145) : lime).setStroke()
                path.stroke()
            }
            let radius:CGFloat = split ? 187 : 182
            for i in 0..<60 {
                let major = i%5==0
                hand(CGFloat(i)/60,radius-(major ? 16 : 14),radius,major ? 10 : 3)
            }
            let numerals:[(CGFloat,CGFloat,CGFloat)] = [
                (85,124,22),(129,70,40),(148,-3,40),(119,-72,44),
                (70,-125,40),(-3,-145,40),(-72,-125,35),(-125,-70,41),
                (-146,0,40),(-114,65,60),(-69,122,51),(4,146,64)
            ]
            for (i,(x,y,w)) in numerals.enumerated() {
                signInk(String(i+1),240+x-w/2,219+y,w,42,lime,.bold)
            }
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.saveGState()
            ctx.translateBy(x:207,y:316)
            ctx.scaleBy(x:0.15,y:0.13)
            rinkaiOperatorMark(ctx,compact:true,ink:.white)
            ctx.restoreGState()
            signInk("りんかい線",216,302,48,9,.white)
            hand(4.0/60,-54,176,12)
            hand(424.0/720,-38,115,15)
            rgb(0.45,0.44,0.27).setFill()
            NSBezierPath(ovalIn:CGRect(x:230,y:230,width:20,height:20)).fill()
        }
    }

    private static func platformIndicator(_ text:String) -> NSImage {
        let ink = rgb(0.028,0.04,0.065)
        func label(_ value:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
            (value as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                .font:NSFont.boldSystemFont(ofSize:pt),.foregroundColor:color])
        }
        if text == "U11 clock" {
            return bitmap(width:360,height:360) { rect in
                ink.setFill()
                rect.fill()
                let green = rgb(0.64,0.94,0.24)
                rgb(0.045,0.14,0.045).setFill()
                NSBezierPath(ovalIn:rect.insetBy(dx:5,dy:5)).fill()
                func point(_ tick:Int,_ radius:CGFloat) -> CGPoint {
                    let theta = CGFloat(tick)*CGFloat.pi/30
                    return CGPoint(x:180+radius*sin(theta),y:180+radius*cos(theta))
                }
                green.setStroke()
                for tick in 0..<60 {
                    let mark = NSBezierPath()
                    mark.move(to:point(tick,164))
                    mark.line(to:point(tick,tick%5==0 ? 148 : 158))
                    mark.lineWidth = tick%5==0 ? 5 : 2
                    mark.stroke()
                    if tick%5==0 {
                        let c = point(tick,122), n = tick==0 ? 12 : tick/5
                        label(String(n),c.x-(n>9 ? 19 : 10),c.y-19,31,green)
                    }
                }
                for (tick,length) in [(0,Float(107)),(10,78)] {
                    let hand = NSBezierPath()
                    hand.move(to:point(tick,-11))
                    hand.line(to:point(tick,CGFloat(length)))
                    hand.lineWidth = tick==0 ? 6 : 10
                    hand.stroke()
                }
                green.setFill()
                NSBezierPath(ovalIn:CGRect(x:172,y:172,width:16,height:16)).fill()
            }
        }
        if text.hasPrefix("U11 emergency ") {
            return bitmap(width:240,height:320) { rect in
                rgb(0.055,0.17,0.41).setFill()
                rect.fill()
                rgb(0.77,0.055,0.085).setFill()
                CGRect(x:0,y:129,width:240,height:191).fill()
                label("非常停止",27,255,46,.white)
                label("STOP",39,199,51,.white)
                label("↓",91,129,67,.white)
                label(String(text.suffix(1)),90,27,81,.white)
                label("のりば",69,5,31,.white)
            }
        }
        let left = text.hasSuffix("left"), toyosu = text.hasPrefix("U11 departures 1")
        return bitmap(width:1470,height:380) { rect in
            rgb(0.87,0.87,0.85).setFill()
            rect.fill()
            let x:CGFloat = left ? 275 : 42
            label(toyosu ? "1" : "2",left ? 57 : 1240,23,277,rgb(0.045,0.13,0.29))
            for (dx,jp,en) in [(CGFloat(0),"発車時刻","Departure time"),(330,"種別","Classification"),(720,"行先","Destination")] {
                label(jp,x+dx,332,37,ink)
                label(en,x+dx,298,31,ink)
            }
            ink.setFill()
            CGRect(x:x-8,y:28,width:1158,height:264).fill()
            let green = rgb(0.46,0.95,0.23)
            for row in 0...1 {
                let y = CGFloat(161-row*127)
                let minute = (toyosu ? 2 : 1)+5*row
                label("14:0"+String(minute),x+3,y,104,rgb(1,0.65,0.18))
                label("普通",x+338,y,103,green)
                label(toyosu ? "豊　洲" : "新　橋",x+728,y,103,green)
            }
            rgb(0.012,0.012,0.019,0.48).setFill()
            for i in 0..<228 { CGRect(x:x+CGFloat(i)*5,y:32,width:1,height:256).fill() }
            for i in 0..<51 { CGRect(x:x,y:32+CGFloat(i)*5,width:1140,height:1).fill() }
        }
    }

    private static func yurikamomeBoard(_ text:String) -> NSImage {
        let gate = text == "U11 gate", name = text.hasPrefix("U11")
        let width = gate ? 2340 : text == "U11 facade" ? 872 : name ? 1048 : 570
        return bitmap(width:width,height:120) { rect in
            let navy = rgb(0.04,0.1,0.24)
            (gate ? rgb(0.08,0.08,0.09) : name ? navy : .white).setFill()
            rect.fill()
            func label(_ value:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
                (value as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:color])
            }
            if text.hasPrefix("U11 next ") {
                let ariake = text.hasSuffix("U12")
                for (x,number) in [(CGFloat(44),"11"),(CGFloat(767),ariake ? "12" : "10")] {
                    let ring = NSBezierPath(ovalIn:CGRect(x:x,y:13,width:94,height:94))
                    rgb(0.025,0.21,0.43).setFill()
                    ring.fill()
                    NSColor.white.setStroke()
                    ring.lineWidth = 2
                    ring.stroke()
                    label("U",x+36,60,26,.white)
                    label(number,x+21,13,42,.white)
                }
                label("東京ビッグサイト",156,44,57,.white)
                label("とうきょうびっぐさいと",160,10,29,.white)
                label("→",669,17,72,.white)
                label(ariake ? "有明" : "青海",876,46,49,.white)
                label(ariake ? "ありあけ" : "あおみ",878,12,27,.white)
                rgb(0.28,0.31,0.36).setFill()
                CGRect(x:640,y:0,width:2,height:120).fill()
            } else if text == "U11 facade" || text == "U11 entrance" {
                let facade = text == "U11 facade"
                let blue = rgb(0,0.52,0.78)
                if facade {
                    NSColor.white.setFill()
                    rect.fill()
                    blue.setFill()
                    CGRect(x:0,y:91,width:1048,height:29).fill()
                    label("ゆりかもめ    YURIKAMOME",24,94,18,.white)
                } else {
                    rgb(0.035,0.21,0.47).setFill()
                    rect.fill()
                    let arc = NSBezierPath()
                    arc.move(to:CGPoint(x:21,y:55))
                    arc.curve(to:CGPoint(x:94,y:55),controlPoint1:CGPoint(x:24,y:107),controlPoint2:CGPoint(x:86,y:107))
                    NSColor.white.setStroke()
                    arc.lineWidth = 6
                    arc.stroke()
                    label("ゆりかもめ",108,45,36,.white)
                    label("YURIKAMOME",112,18,24,.white)
                }
                let ink:NSColor = facade ? navy : .white
                let x:CGFloat = facade ? 34 : 435
                let ring = NSBezierPath(ovalIn:CGRect(x:x,y:6,width:80,height:80))
                if facade {
                    blue.setFill()
                    ring.fill()
                } else {
                    NSColor.white.setStroke()
                    ring.lineWidth = 3
                    ring.stroke()
                }
                label("U",x+31,49,23,.white)
                label("11",x+16,7,38,.white)
                label("東京ビッグサイト駅",x+98,37,46,ink)
                label("Tokyo Big Sight Station",x+101,4,27,ink)
            } else if name {
                let x:CGFloat = gate ? 1010 : 176
                if gate {
                    label("ゆりかもめ",x-279,51,49,.white)
                    label("YURIKAMOME",x-273,7,32,.white)
                }
                let badge = NSBezierPath(ovalIn:CGRect(x:x,y:6,width:108,height:108))
                rgb(0,0.39,0.65).setFill()
                badge.fill()
                NSColor.white.setStroke()
                badge.lineWidth = 3
                badge.stroke()
                label("U",x+41,65,31,.white)
                label("11",x+23,10,48,.white)
                label(gate ? "東京ビッグサイト駅" : "東京ビッグサイト",x+133,46,56,.white)
                label(gate ? "Tokyo Big Sight Station" : "とうきょうびっぐさいと   Tokyo Big Sight",x+137,4,31,.white)
            } else {
                let toyosu = text.hasPrefix("1")
                for i in 0..<2 {
                    let x:CGFloat = (toyosu ? 79 : 426)+CGFloat(i)*57
                    navy.setFill()
                    NSBezierPath(ovalIn:CGRect(x:x,y:35,width:51,height:51)).fill()
                    label("U",x+19,59,15,.white)
                    label(toyosu ? ["12","16"][i] : ["01","10"][i],x+11,35,22,.white)
                }
                label(toyosu ? "1" : "2",toyosu ? 493 : 15,1,98,rgb(0.04,0.18,0.39))
                label(toyosu ? "豊洲 方面" : "台場・新橋 方面",toyosu ? 268 : 97,46,43,navy)
                label(toyosu ? "for Toyosu" : "for Daiba, Shimbashi",toyosu ? 310 : 98,16,25,navy)
            }
        }
    }

    private static func storefront(_ title:String, aspect:CGFloat, keepCPU:Bool = false) -> NSImage? {
        let blue = rgb(0,0.46,0.76), green = rgb(0,0.48,0.30), red = rgb(0.84,0.07,0.11)
        let gold = rgb(1,0.82,0), cream = rgb(1,0.94,0.78), ink = rgb(0.095,0.07,0.06)
        let navy = rgb(0.13,0.21,0.33), ochre = rgb(0.83,0.61,0.22)
        let paper:NSColor
        switch title {
        case "LAWSON","LAWSON bands": paper = .white
        case "PRONTO","PRONTO emblem","STARBUCKS": paper = ink
        case "DOUTOR COFFEE","HONG KONG EXPRESS","香港飲茶楼","C&C Dining": paper = rgb(0.07,0.07,0.08)
        case "TULLY’S COFFEE": paper = rgb(0.19,0.09,0.05)
        case "生蕎麦  いろり庵きらく": paper = rgb(0.39,0.21,0.11)
        case "カフェテリアマーメイド   Cafeteria Mermaid": paper = rgb(0.12,0.34,0.53)
        case "すき家","Hibiya Matsumotoro","CAFETERIA RESTAURANT": paper = red
        case "FamilyMart","7-Eleven","7-Eleven pier","7-Eleven stripes","Tokyo Bay Kitchen",
             "Tsukiji Shokudo Genchan","Royal Cafeteria","カレーショップ C&C Dining",
             "CoCo壱番屋","TFT内郵便局","鮒忠","翠苑","ニルワナム","Can★Do","アルポルト  Al Porto",
             "South Bento Stand   お弁当","うどんとおむすび大吉   Daikichi",
             "LE PARC","香港飲茶楼 ル・パルク  Le Parc","FOOD SQUARE   フードスクエアー",
             "ミニストップ","薬局ワンザファーマシー","ZETTERIA","IDC OTSUKA   有明ショールーム","東急リバブル",
             "ALEX  International School","東京ファッションタウンビルクリニック","TFTビル オリオンデンタルオフィス","ニチイキッズ  ありあけ保育園": paper = .white
        case "丸善": paper = rgb(0.10,0.13,0.27)
        case "臨海副都心エリアマップ": paper = rgb(0.10,0.37,0.28)
        case "Promenade area map": paper = rgb(0.66,0.78,0.84)
        case "SUBWAY": paper = rgb(0,0.42,0.22)
        case "そじ坊","ほおずきや": paper = rgb(0.17,0.11,0.08)
        case "長寿韓酒房": paper = rgb(0.62,0.12,0.10)
        case "自家製麵  杵屋麦丸": paper = cream
        case "↑  TFT HALL   西館  ↑","←  1000        TFT HALL        300 · 500  →": paper = gold
        default: return nil
        }
        let logo = storefrontKeys[title].flatMap(localLogo)
        let width = min(4096,max(384,Int(384*aspect))), height = Int(CGFloat(width)/aspect)
        return bitmap(width:width,height:height,keepCPU:keepCPU) { rect in
            paper.setFill()
            rect.fill()
            let ctx = NSGraphicsContext.current!.cgContext
            ctx.translateBy(x:rect.midX,y:0)
            ctx.scaleBy(x:rect.height/100,y:rect.height/100)
            let w = rect.width/rect.height*100
            let serif = "Baskerville-Bold", brush = "HiraMinProN-W6", script = "SnellRoundhand-Black"
            func box(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ color:NSColor) {
                color.setFill()
                CGRect(x:x-a/2,y:y-b/2,width:a,height:b).fill()
            }
            func oval(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ color:NSColor) {
                color.setFill()
                NSBezierPath(ovalIn:CGRect(x:x-a/2,y:y-b/2,width:a,height:b)).fill()
            }
            func shape(_ pts:[CGPoint],_ color:NSColor) {
                ctx.beginPath()
                ctx.addLines(between:pts)
                ctx.closePath()
                ctx.setFillColor(color.cgColor)
                ctx.fillPath()
            }
            func word(_ text:String,_ x:CGFloat,_ y:CGFloat,_ limit:CGFloat,_ size:CGFloat,_ color:NSColor,_ face:String = "HelveticaNeue-Bold",_ spacing:CGFloat = 0) {
                let font = NSFont(name:face,size:size) ?? NSFont.boldSystemFont(ofSize:size)
                let attrs:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color,.kern:spacing]
                let label = text as NSString
                let bounds = label.size(withAttributes:attrs)
                ctx.saveGState()
                ctx.translateBy(x:x,y:y)
                ctx.scaleBy(x:min(1,limit/bounds.width),y:1)
                label.draw(at:CGPoint(x:-bounds.width/2,y:-bounds.height/2),withAttributes:attrs)
                ctx.restoreGState()
            }
            func stroke(_ pts:[CGPoint],_ thickness:CGFloat,_ color:NSColor) {
                ctx.beginPath()
                ctx.addLines(between:pts)
                ctx.setStrokeColor(color.cgColor)
                ctx.setLineWidth(thickness)
                ctx.strokePath()
            }
            func place(_ image:CGImage,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat) {
                drawLogo(image,in:CGRect(x:x-width/2,y:y-height/2,width:width,height:height),context:ctx)
            }
            if let logo {
                switch title {
                case "FamilyMart","7-Eleven","7-Eleven pier","LAWSON","DOUTOR COFFEE",
                     "PRONTO","PRONTO emblem","TULLY’S COFFEE","STARBUCKS": break
                case "C&C Dining","Hibiya Matsumotoro":
                    let span = min(w-16,CGFloat(logo.width)/CGFloat(logo.height)*84+32)
                    box(0,50,span,96,.white)
                    place(logo,0,50,span-16,84)
                    return
                default:
                    place(logo,0,50,w-16,92)
                    return
                }
            }
            switch title {
            case "FamilyMart":
                let sky = rgb(0,0.52,0.79), leaf = rgb(0,0.66,0.31)
                box(0,88,w,24,leaf)
                box(0,9,w,18,sky)
                if let logo {
                    place(logo,0,47,w-24,49)
                    return
                }
                box(-166,58,53,17,leaf)
                box(-166,36,53,17,sky)
                word(title,36,48,318,58,sky,"AvenirNext-Bold",-2)
            case "7-Eleven","7-Eleven pier","7-Eleven stripes":
                let orange = rgb(1,0.44,0)
                box(0,81,w,24,orange)
                box(0,50,w,24,green)
                box(0,19,w,24,red)
                if title == "7-Eleven stripes" { return }
                if title.hasSuffix("pier") {
                    box(0,16,w,32,.white)
                    word("セブン‐イレブン  ›  2F",0,16,w-8,21,ink)
                    ctx.translateBy(x:0,y:32)
                    ctx.scaleBy(x:0.68,y:0.68)
                }
                box(0,50,112,100,.white)
                if let logo {
                    place(logo,0,50,98,95)
                    return
                }
                box(0,50,100,100,rgb(0,0.54,0.27))
                shape([.init(x:-43,y:94),.init(x:43,y:94),.init(x:34,y:6),.init(x:-34,y:6)],.white)
                box(-12,79,46,18,orange)
                shape([.init(x:11,y:88),.init(x:29,y:88),.init(x:11,y:70)],orange)
                ctx.move(to:.init(x:33,y:88))
                ctx.addCurve(to:.init(x:-13,y:2),control1:.init(x:-4,y:68),control2:.init(x:-13,y:38))
                ctx.addLine(to:.init(x:9,y:2))
                ctx.addCurve(to:.init(x:33,y:66),control1:.init(x:9,y:28),control2:.init(x:13,y:51))
                ctx.closePath()
                ctx.setFillColor(red.cgColor)
                ctx.fillPath()
                box(0,44,77,21,.white)
                word("ELEVEn",0,44,68,24,green,"HelveticaNeue-CondensedBlack")
            case "LAWSON bands":
                box(0,55,w,63,rgb(0.06,0.25,0.69))
                box(0,12,w,6,rgb(0.94,0.25,0.42))
            case "LAWSON":
                word("LAWSON",55,46,461,85,rgb(0.06,0.22,0.55),"Rockwell-Bold",1)
                ctx.translateBy(x:-231,y:50)
                if let logo {
                    place(logo,0,0,91,94)
                    return
                }
                ctx.scaleBy(x:1.15,y:1.15)
                for color in [navy,NSColor.white,blue] {
                    shape([.init(x:-38,y:34),.init(x:0,y:41),.init(x:38,y:34),.init(x:32,y:0),.init(x:38,y:-34),.init(x:0,y:-41),.init(x:-38,y:-34),.init(x:-32,y:0)],color)
                    ctx.scaleBy(x:0.92,y:0.92)
                }
                word("LAWSON",0,27,63,14,.white,serif)
                word("STATION",0,-27,63,13,.white,serif)
                box(0,15,19,4,.white)
                box(0,8,16,7,.white)
                shape([.init(x:-8,y:6),.init(x:8,y:6),.init(x:13,y:0),.init(x:13,y:-17),.init(x:-13,y:-17),.init(x:-13,y:0)],.white)
            case "DOUTOR COFFEE":
                if let logo {
                    place(logo,-w*0.244,50,w*0.445,70)
                    word("COFFEE",w*0.244,50,w*0.436,84,.white,"HelveticaNeue-CondensedBlack",2)
                    return
                }
                let font = NSFont(name:"HelveticaNeue-CondensedBlack",size:84) ?? NSFont.boldSystemFont(ofSize:84)
                let label = NSMutableAttributedString(string:title,attributes:[.font:font,.kern:2,.foregroundColor:NSColor.white])
                label.addAttribute(.foregroundColor,value:gold,range:NSRange(location:4,length:1))
                let bounds = label.size()
                ctx.scaleBy(x:w*0.90/bounds.width,y:1)
                label.draw(at:CGPoint(x:-bounds.width/2,y:50-bounds.height/2))
            case "PRONTO","PRONTO emblem":
                if title == "PRONTO" {
                    word(title,54,50,427,70,.white,"AvenirNext-DemiBold",7)
                    ctx.translateBy(x:-223,y:0)
                }
                if let logo {
                    place(logo,0,50,92,92)
                    return
                }
                oval(0,50,80,80,.white)
                oval(-11,62,77,77,ink)
                var rays:[CGPoint] = []
                for i in 0..<24 {
                    let a = CGFloat(i)*CGFloat.pi/12
                    let r:CGFloat = i.isMultiple(of:2) ? 33 : 16
                    rays.append(.init(x:-13+r*cos(a),y:62+r*sin(a)))
                }
                shape(rays,gold)
            case "TULLY’S COFFEE":
                word("TULLY’S COFFEE",51,51,w-128,65,cream,serif)
                ctx.translateBy(x:-w/2+58,y:0)
                if let logo {
                    place(logo,0,50,90,94)
                    return
                }
                oval(0,50,88,98,ochre)
                oval(0,50,83,93,.black)
                ctx.saveGState()
                NSBezierPath(ovalIn:CGRect(x:-38,y:7,width:76,height:86)).addClip()
                for j in -4...4 { box(CGFloat(j)*9,50,9,90,j.isMultiple(of:2) ? rgb(0,0.24,0.13) : rgb(0.75,0.32,0.05)) }
                ctx.restoreGState()
                box(0,50,84,44,cream)
                box(0,50,84,41,.black)
                word("TULLY’S",0,56,79,20,.white,serif)
                word("COFFEE",0,39,73,12,cream,serif,2)
            case "STARBUCKS":
                word("STARBUCKS COFFEE",53,50,w-132,55,.white,"AvenirNext-Heavy",2)
                ctx.translateBy(x:-w/2+57,y:50)
                if let logo {
                    place(logo,0,0,94,94)
                    return
                }
                oval(0,0,96,96,.white)
                oval(0,0,92,92,green)
                NSBezierPath(ovalIn:CGRect(x:-46,y:-46,width:92,height:92)).addClip()
                word("★",0,36,16,15,.white)
                oval(0,3,29,32,.white)
                oval(0,2,25,29,green)
                shape([.init(x:-20,y:29),.init(x:-10,y:20),.init(x:0,y:32),.init(x:10,y:20),.init(x:20,y:29),.init(x:13,y:14),.init(x:-13,y:14)],.white)
                oval(0,2,21,24,.white)
                for side:CGFloat in [-1,1] {
                    oval(4*side,5,4,2,green)
                    for j in 0..<3 {
                        let a = CGFloat(j)*6
                        let line = NSBezierPath()
                        line.move(to:.init(x:side*(11+a),y:11))
                        line.curve(to:.init(x:side*(9+a),y:-48),controlPoint1:.init(x:side*(24+a),y:-8),controlPoint2:.init(x:side*(1+a),y:-13))
                        line.lineWidth = 3.5
                        NSColor.white.setStroke()
                        line.stroke()
                    }
                    shape([.init(x:side*26,y:7),.init(x:side*32,y:25),.init(x:side*35,y:16),.init(x:side*43,y:17),.init(x:side*43,y:11)],.white)
                    for j in 0..<5 {
                        let y = CGFloat(j)*8-26
                        stroke([.init(x:side*31,y:y+6),.init(x:side*39,y:y+2),.init(x:side*46,y:y)],3.8,.white)
                    }
                }
                oval(0,-3,6,2,green)
            case "Tokyo Bay Kitchen":
                oval(-345,50,90,90,ochre)
                ctx.saveGState()
                ctx.translateBy(x:-345,y:50)
                NSBezierPath(ovalIn:CGRect(x:-45,y:-45,width:90,height:90)).addClip()
                for (x,y,r) in [(CGFloat(-18),CGFloat(16),CGFloat(0.52)),(-4,29,1)] {
                    stroke([.init(x:x-14*r,y:y+8*r),.init(x:x-5*r,y:y+5*r),.init(x:x,y:y-2*r),.init(x:x+10*r,y:y-1*r),.init(x:x+21*r,y:y-7*r)],3*r,.white)
                }
                box(-25,2,50,6,.white)
                box(-29,-17,6,38,.white)
                word("B",-4,-16,35,48,.white,"HelveticaNeue-Bold")
                stroke([.init(x:47,y:5),.init(x:17,y:-15),.init(x:46,y:-35)],6,.white)
                ctx.restoreGState()
                word("Tokyo Bay-kitchen",48,47,670,78,ink,serif)
            case "Tsukiji Shokudo Genchan":
                for r:CGFloat in [49,45,42] {
                    shape([.init(x:-231-r,y:50),.init(x:-231,y:50+r),.init(x:-231+r,y:50),.init(x:-231,y:50-r)],r == 45 ? .white : navy)
                }
                word("源",-231,50,47,41,.white,"HiraginoSans-W8")
                word("ちゃん",-231,25,28,9,.white)
                oval(-231,76,17,5,.white)
                word("築地食堂",-67,52,191,46,red,"HiraginoSans-W8")
                word("源",88,50,85,84,ink,"HiraginoSans-W8")
                word("ちゃん",204,67,146,48,ink,"HiraginoSans-W8")
                box(205,26,136,25,red)
                word("GEN-CHAN",205,26,123,21,.white,"AvenirNext-Heavy")
            case "Royal Cafeteria":
                word("ROYAL",-161,48,254,72,red,serif,-4)
                word("CAFETERIA",134,48,318,56,red)
            case "C&C Dining","カレーショップ C&C Dining":
                let brown = rgb(0.29,0.15,0.12)
                let front = title == "C&C Dining"
                let lettering = front ? cream : brown
                oval(-247,59,75,75,front ? gold : brown)
                word("C&C",-247,58,63,30,front ? brown : .white,serif)
                word("curry shop",-120,82,160,29,front ? gold : brown,serif)
                word("C&C",-95,36,200,73,lettering,"AvenirNext-Heavy")
                word("Dining",133,45,239,69,lettering,"Baskerville-BoldItalic")
                box(133,14,202,2,lettering)
            case "生蕎麦  いろり庵きらく":
                word("生蕎麦と自家製かき揚げ",-224,49,376,35,.white,brush)
                word("いろり庵きらく",189,49,410,61,.white,brush)
                box(418,50,40,42,red)
                word("庵",418,50,35,32,.white,brush)
            case "CAFETERIA RESTAURANT":
                box(0,96,w,3,cream)
                box(0,4,w,3,cream)
                word(title,0,70,w-40,45,.white)
                word("♛   HIBIYA   Matsumotoro",0,29,w-120,36,cream,serif)
            case "Hibiya Matsumotoro":
                box(0,5,w,3,cream)
                word("♛   HIBIYA",0,80,175,23,cream,serif)
                word("Matsumotoro",0,40,w-24,66,.white,serif,-2)
            case "アルポルト  Al Porto":
                word("Tokyo Big Sight",0,83,247,23,navy,"AvenirNext-Heavy",2)
                word("Al Porto",0,34,400,72,navy,"SignPainter-HouseScript")
            case "HONG KONG EXPRESS":
                box(0,92,w,3,red)
                box(0,8,w,3,red)
                word(title,0,50,w-26,69,rgb(1,0.65,0.22),"AvenirNext-BoldItalic")
            case "香港飲茶楼":
                stroke([.init(x:1-w/2,y:2),.init(x:1-w/2,y:98),.init(x:w/2-1,y:98),.init(x:w/2-1,y:2),.init(x:1-w/2,y:2)],0.6,red)
                word("EXPRESS",0,92,w-5,5,ochre,"AvenirNext-BoldItalic")
                let size = min(w*0.73,78/CGFloat(title.count))
                for (i,c) in title.enumerated() {
                    word(String(c),0,50+(CGFloat(title.count-1)/2-CGFloat(i))*size,w*0.86,size,.white,"HiraginoSans-W7")
                }
            case "LE PARC","香港飲茶楼 ル・パルク  Le Parc":
                box(0,50,114,100,red)
                word("香港   点心   飲茶",0,88,206,18,ink,brush)
                stroke([.init(x:-139,y:19),.init(x:-139,y:75),.init(x:139,y:75),.init(x:139,y:19),.init(x:-139,y:19)],2,ink)
                word("Le Parc",0,47,265,57,ink,script)
                word("HONG KONG",0,9,108,11,ink)
            case "CoCo壱番屋":
                oval(-206,50,85,85,ink)
                oval(-206,50,71,71,cream)
                oval(-206,50,61,61,gold)
                oval(-189,39,20,23,cream)
                stroke([.init(x:-188,y:39),.init(x:-158,y:58)],4,ink)
                oval(-158,58,13,13,ink)
                word("CURRY HOUSE",-54,81,180,20,ink)
                word("CoCo壱番屋",54,38,407,65,ink,serif)
            case "すき家":
                box(0,94,w,12,gold)
                word(title,2,53,259,66,ink,brush)
                word(title,0,55,259,64,.white,brush)
                box(0,11,164,22,.black)
                word("SUKIYA",0,11,133,19,.white)
            case "鮒忠":
                oval(-130,50,84,84,red)
                word("鮒",-130,50,62,53,.white,brush)
                word("鶏料理とやきとり",48,84,167,17,ink,brush)
                word(title,49,39,200,72,ink,brush)
            case "翠苑":
                word("翠 苑",0,59,288,74,green,brush)
                word("中国料理",32,15,112,17,green,brush,4)
            case "ニルワナム":
                word("North and South Indian Restaurant",0,85,411,18,ink)
                box(0,70,352,5,rgb(0.62,0.21,0.1))
                word("nirvanam",0,38,424,77,rgb(0.62,0.21,0.1),"AvenirNext-MediumItalic")
            case "TFT内郵便局":
                let postal = rgb(0.78,0,0.21)
                word("JP",-166,59,121,70,postal,"AvenirNext-HeavyItalic",-4)
                word("POST",-166,19,113,17,postal,"AvenirNext-Bold",6)
                word("TFT内郵便局",73,50,328,58,postal,"HiraginoSans-W7")
            case "Can★Do":
                box(-234,50,74,74,ochre)
                oval(-234,50,61,61,.white)
                word("100",-234,50,52,32,ochre)
                word("Can",-106,50,151,74,ink)
                word("★",0,50,62,62,ochre)
                word("Do",90,50,111,74,ink)
            case "臨海副都心エリアマップ":
                let field = rgb(0.10,0.37,0.28)
                oval(0,63,56,56,.white)
                oval(1,81,11,11,field)
                box(1,60,10,22,field); box(-4,69.5,12,4,field); box(1,48,24,4.5,field)
                word(title,0,23,w*0.92,15,.white,"HiraginoSans-W6")
                word("Tokyo Waterfront City Area Map",0,10,w*0.92,9,.white,"HelveticaNeue-Medium")
            case "Promenade area map":
                let land = rgb(0.90,0.88,0.80), park = rgb(0.58,0.74,0.50), road = NSColor.white
                shape([CGPoint(x:-w*0.46,y:12),CGPoint(x:w*0.30,y:6),CGPoint(x:w*0.46,y:34),CGPoint(x:w*0.46,y:80),CGPoint(x:-w*0.10,y:84),CGPoint(x:-w*0.46,y:62)],land)
                box(0,46,w*0.86,9,park)
                for x in stride(from:-w*0.32,through:w*0.36,by:w*0.17) { box(x,46,2.4,64,road) }
                for y:CGFloat in [28,64] { box(0,y,w*0.88,2.4,road) }
                for (x,y) in [(-0.23,72),(-0.06,72),(0.11,72),(-0.23,20),(0.11,20),(0.28,55)] as [(CGFloat,CGFloat)] { box(w*x,y,w*0.09,7,rgb(0.70,0.66,0.60)) }
                oval(w*0.02,36,6,6,red)
                box(0,94,w,12,rgb(0.10,0.37,0.28))
                word("臨海副都心エリアマップ",0,94,w*0.8,8,.white,"HiraginoSans-W6")
            case "丸善":
                word("MARUZEN",0,64,w*0.8,50,.white,"Baskerville-Bold",3)
                word("丸善",0,18,120,25,.white,brush,6)
            case "ミニストップ":
                box(0,91,w,18,rgb(0,0.23,0.55)); box(0,8,w,16,gold)
                word("MINISTOP",0,49,w*0.8,54,rgb(0,0.23,0.55),"AvenirNext-Heavy")
            case "薬局ワンザファーマシー":
                box(0,7,w,14,green)
                word("薬局  ワンザファーマシー",0,55,w*0.92,52,green,"HiraginoSans-W7")
            case "SUBWAY":
                word("SUB",-72,50,150,72,.white,"AvenirNext-HeavyItalic")
                word("WAY",84,50,158,72,gold,"AvenirNext-HeavyItalic")
            case "ZETTERIA":
                word("ZETTERIA",0,50,w*0.86,62,red,"AvenirNext-Heavy",2)
            case "そじ坊","ほおずきや":
                word(title,0,50,w*0.8,70,cream,brush,8)
            case "長寿韓酒房":
                word(title,0,50,w*0.88,66,gold,brush,6)
            case "自家製麵  杵屋麦丸":
                word("自家製麵",-w*0.31,50,w*0.26,34,red,brush)
                word("杵屋麦丸",w*0.13,50,w*0.56,66,ink,brush)
            case "↑  TFT HALL   西館  ↑","←  1000        TFT HALL        300 · 500  →":
                word(title,0,50,w*0.94,64,ink,"HiraginoSans-W7")
            case "IDC OTSUKA   有明ショールーム","東急リバブル","ALEX  International School","東京ファッションタウンビルクリニック","TFTビル オリオンデンタルオフィス","ニチイキッズ  ありあけ保育園":
                word(title,0,50,w*0.92,52,title=="東急リバブル" ? green : navy,"HiraginoSans-W6")
            case "South Bento Stand   お弁当":
                word("South",-195,50,176,57,ink,"ArialRoundedMTBold")
                word("Be",-53,50,74,57,ink,"ArialRoundedMTBold")
                word("n",0,50,35,57,red,"ArialRoundedMTBold")
                word("to",47,50,53,57,ink,"ArialRoundedMTBold")
                word("Stand",187,50,175,57,ink,"ArialRoundedMTBold")
            case "FOOD SQUARE   フードスクエアー":
                box(0,75,w,50,rgb(0.89,0.02,0.18))
                box(0,25,w,50,rgb(0.26,0.25,0.24))
                word("FOOD",0,80,224,46,.white,serif,8)
                word("フードスクエアー",0,56,145,10,.white,brush,3)
                word("SQUARE",0,24,240,52,gold,serif)
            case "うどんとおむすび大吉   Daikichi":
                word("うどんとおむすび",-105,51,265,32,ink,brush)
                word("大吉",133,50,148,76,ink,brush)
                oval(237,57,46,46,red)
                word("△",237,59,36,33,.white)
                word("Daikichi",237,20,91,18,ink,serif)
            case "カフェテリアマーメイド   Cafeteria Mermaid":
                word("Cafeteria",-72,77,203,27,.white,"Baskerville-Italic")
                word("MERMAID",-41,37,362,65,.white,"Baskerville")
                word("✳",146,72,53,49,.white)
                word("カフェテリア",271,65,166,26,.white)
                word("マーメイド",271,32,166,29,.white)
            default: break
            }
        }
    }

    private static func signNode(_ s: Sign) -> SCNNode {
        if s.text == "World clocks 6F" { return zoneDisplay(s) }
        if s.text == "Plaza LED" { return plazaProgram(s) }
        if s.text == "TOKYO BIG SIGHT" { return raisedLetters(s) }
        let m = SCNMaterial()
        var fascia = false
        m.lightingModel = .constant
        var size = CGSize(width: CGFloat(s.width), height: CGFloat(s.width) / 5)
        var lift: CGFloat = 0
        if s.text == "LE PARC" { size.height = size.width*0.102 }
        let aspect = size.width / (s.height.map { CGFloat($0) } ?? size.height)
        if let image = storefront(s.text,aspect:aspect) {
            m.diffuse.contents = image
        } else if ["U11 men","U11 women","U11 all"].contains(where:{ s.text.hasPrefix($0) }) {
            let all = s.text.hasPrefix("U11 all"), women = s.text.hasPrefix("U11 women")
            let cutout = s.text.hasSuffix("figure")
            let tint = all ? rgb(0.07,0.07,0.08) : women ? rgb(0.71,0.095,0.31) : rgb(0.04,0.25,0.57)
            m.diffuse.contents = bitmap(width:Int(400*s.width),height:Int(400*(s.height ?? 1))) { rect in
                (cutout ? NSColor.clear : tint).setFill()
                rect.fill(using:.copy)
                let scale:CGFloat = cutout ? (all ? 0.27 : 0.45) : all && s.width<0.6 ? 0.92 : 1.3
                let spread:CGFloat = all ? 53*scale : 0
                let foot = cutout ? 2 : 0.46*rect.height-112*scale
                (cutout ? tint : NSColor.white).setFill()
                for hand:CGFloat in all ? [-1,1] : [0] {
                    let cx = rect.midX+hand*spread
                    func bar(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat) {
                        NSBezierPath(roundedRect:CGRect(x:cx+x*scale,y:foot+y*scale,width:w*scale,height:h*scale),
                                     xRadius:r*scale,yRadius:r*scale).fill()
                    }
                    bar(-17,190,34,34,17)
                    for side:CGFloat in [-1,1] { bar(side*9-7,0,14,96,3) }
                    if women || hand<0 {
                        let dress = NSBezierPath()
                        for (k,point) in [(-22,184),(22,184),(45,68),(-45,68)].enumerated() {
                            let to = CGPoint(x:cx+CGFloat(point.0)*scale,y:foot+CGFloat(point.1)*scale)
                            if k == 0 { dress.move(to:to) } else { dress.line(to:to) }
                        }
                        dress.close()
                        dress.fill()
                    } else {
                        bar(-20,84,40,100,8)
                        for side:CGFloat in [-1,1] { bar(side*30-7,92,14,92,7) }
                        bar(-37,166,74,18,9)
                    }
                }
                if let number = s.text.last, number.isNumber {
                    (String(number) as NSString).draw(at:CGPoint(x:26,y:rect.height-128),withAttributes:[
                        .font:NSFont.systemFont(ofSize:92,weight:.medium),.foregroundColor:NSColor.white])
                }
            }
        } else if s.text.hasPrefix("U11 wheelchair") {
            m.diffuse.contents = bitmap(width:400,height:812) { rect in
                rgb(0.05,0.5,0.39).setFill()
                rect.fill()
                (String(s.text.suffix(1)) as NSString).draw(at:CGPoint(x:30,y:684),withAttributes:[
                    .font:NSFont.systemFont(ofSize:92,weight:.medium),.foregroundColor:NSColor.white])
                let shift = NSAffineTransform()
                shift.translateX(by:62,yBy:250)
                shift.scale(by:1.1)
                shift.concat()
                NSColor.white.setFill()
                NSColor.white.setStroke()
                NSBezierPath(ovalIn:CGRect(x:82,y:188,width:36,height:36)).fill()
                let body = NSBezierPath()
                body.lineWidth = 17
                body.lineJoinStyle = .round
                body.move(to:CGPoint(x:101,y:182))
                for (x,y) in [(107,104),(160,104),(182,48),(208,58)] { body.line(to:CGPoint(x:x,y:y)) }
                body.move(to:CGPoint(x:104,y:145))
                body.line(to:CGPoint(x:152,y:145))
                body.stroke()
                let wheel = NSBezierPath()
                wheel.lineWidth = 15
                wheel.appendArc(withCenter:CGPoint(x:107,y:78),radius:57,startAngle:128,endAngle:336)
                wheel.stroke()
            }
        } else if s.text == "U11 enter" || s.text == "U11 closed" {
            let enter = s.text == "U11 enter"
            m.diffuse.contents = bitmap(width:148,height:284) { rect in
                NSColor.black.setFill()
                rect.fill()
                let color = enter ? rgb(0.18,0.96,0.56) : rgb(1,0.19,0.12)
                color.setFill()
                NSBezierPath(ovalIn:CGRect(x:9,y:142,width:130,height:130)).fill()
                NSColor.black.setFill()
                if enter {
                    let arrow = NSBezierPath()
                    arrow.move(to:CGPoint(x:74,y:256))
                    for (x,y) in [(119,206),(87,206),(87,161),(61,161),(61,206),(29,206)] {
                        arrow.line(to:CGPoint(x:x,y:y))
                    }
                    arrow.close()
                    arrow.fill()
                } else {
                    CGRect(x:22,y:194,width:104,height:26).fill()
                }
                let text = enter ? "進入可" : "進入禁止"
                let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.boldSystemFont(ofSize:34),.foregroundColor:color]
                let width = (text as NSString).size(withAttributes:attrs).width
                (text as NSString).draw(at:CGPoint(x:(148-width)/2,y:58),withAttributes:attrs)
            }
            m.emission.contents = m.diffuse.contents
            m.emission.intensity = 0.45
        } else if s.text == "U11 information" {
            m.diffuse.contents = bitmap(width:480,height:560) { rect in
                rgb(0.035,0.39,0.245).setFill()
                rect.fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn:CGRect(x:80,y:186,width:320,height:320)).fill()
                let ink = rgb(0.05,0.1,0.17)
                ink.setFill()
                NSBezierPath(ovalIn:CGRect(x:208,y:413,width:54,height:54)).fill()
                for r in [CGRect(x:213,y:237,width:53,height:156),CGRect(x:183,y:373,width:58,height:20),
                          CGRect(x:181,y:229,width:117,height:20)] { r.fill() }
                for (text,y,pt) in [("臨海副都心エリアマップ",86,36),("Tokyo Waterfront City Area Map",46,28)] {
                    (text as NSString).draw(at:CGPoint(x:33,y:y),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:CGFloat(pt)),.foregroundColor:NSColor.white])
                }
            }
        } else if s.text == "U11 waterfront" {
            m.diffuse.contents = bitmap(width:900,height:1054) { rect in
                let ink = rgb(0.06,0.23,0.47), green = rgb(0.47,0.65,0.35)
                func fill(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:NSColor) {
                    color.setFill()
                    CGRect(x:x,y:y,width:w,height:h).fill()
                }
                func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
                    (text as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:color])
                }
                rgb(0.97,0.96,0.915).setFill()
                rect.fill()
                for i in 0...1 {
                    let y = CGFloat(888-i*166)
                    ink.setStroke()
                    let frame = NSBezierPath(roundedRect:CGRect(x:6,y:y+4,width:888,height:156),xRadius:37,yRadius:37)
                    frame.lineWidth = 4
                    frame.stroke()
                    label(i==0 ? "↓" : "↑",54,y+52,88,ink)
                    label(i==0 ? "600m" : "230m",35,y+14,32,ink)
                    fill(167,y+21,124,124,ink)
                    if i==0 {
                        NSColor.white.setFill()
                        NSBezierPath(roundedRect:CGRect(x:191,y:y+51,width:76,height:79),xRadius:14,yRadius:14).fill()
                        fill(199,y+85,60,29,ink)
                        for x:CGFloat in [205,253] {
                            ink.setFill()
                            NSBezierPath(ovalIn:CGRect(x:x-5,y:y+62,width:10,height:10)).fill()
                            fill(x-4,y+37,8,17,.white)
                        }
                    } else {
                        fill(211,y+87,36,20,.white)
                        fill(223,y+104,9,21,.white)
                        let hull = NSBezierPath()
                        hull.move(to:CGPoint(x:182,y:y+81))
                        for (x,b) in [(276,81),(257,55),(200,55)] { hull.line(to:CGPoint(x:CGFloat(x),y:y+CGFloat(b))) }
                        NSColor.white.setFill()
                        hull.fill()
                        fill(187,y+43,84,5,.white)
                    }
                    label(i==0 ? "国際展示場駅" : "有明客船ターミナル",326,y+75,62,ink)
                    label(i==0 ? "Kokusai-tenjijo Sta." : "Ariake Passenger Ship Terminal",326,y+22,34,ink)
                }
                fill(8,10,679,705,rgb(0.84,0.8,0.7))
                for a in 0..<8 {
                    for b in 0..<8 {
                        let x = CGFloat(14+a*84), y = CGFloat(16+b*87)
                        fill(x,y,78,80,.white)
                        fill(x+4,y+4,70,72,(a+b*3)%9==0 ? green : rgb(0.76,0.73,0.68))
                    }
                }
                fill(268,386,162,329,rgb(0.39,0.62,0.79))
                fill(254,364,211,20,green)
                fill(12,308,670,27,.white)
                fill(203,12,20,696,.white)
                fill(12,132,663,21,.white)
                fill(379,12,18,355,.white)
                fill(16,168,161,114,rgb(0.9,0.85,0.78))
                label("TFT",55,219,23,ink)
                label("東京ビッグサイト",244,264,21,ink)
                label("国際展示場駅",289,42,20,ink)
                label("有明客船ターミナル",263,342,16,ink)
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn:CGRect(x:208,y:215,width:26,height:26)).fill()
                label("現在地",243,217,20,.systemRed)
                for (i,name) in ["有明","Ariake","東京ビッグサイト","Tokyo Big Sight","TFT","国際展示場駅","Kokusai-tenjijo","ゆりかもめ","Yurikamome","りんかい線","Rinkai Line"].enumerated() {
                    let y = CGFloat(677-i*42)
                    fill(704,y,12,16,i==0 ? .systemRed : ink)
                    label(name,726,y-3,18,ink)
                }
            }
        } else if s.text == "U11 lift exit" {
            m.diffuse.contents = bitmap(width:468,height:164) { rect in
                rgb(1,0.79,0.1).setFill()
                rect.fill()
                ("↓ 出口  Exit" as NSString).draw(at:CGPoint(x:52,y:63),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:68),.foregroundColor:NSColor.black])
                ("エレベーター   Elevator" as NSString).draw(at:CGPoint(x:24,y:9),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:40),.foregroundColor:NSColor.black])
            }
        } else if s.text == "U11 clock" || s.text.hasPrefix("U11 departures ") || s.text.hasPrefix("U11 emergency ") {
            m.diffuse.contents = platformIndicator(s.text)
        } else if s.text == "U11 display" {
            m.diffuse.contents = bitmap(width:720,height:410) { rect in
                rgb(0.05,0.08,0.14).setFill()
                rect.fill()
                func label(_ value:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
                    (value as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:pt),.foregroundColor:color])
                }
                label("運行情報",22,330,42,.white)
                label("Train Information",24,300,20,.white)
                for i in 0...1 {
                    let y = CGFloat(198-i*111)
                    rgb(0.09,0.3,0.56).setFill()
                    CGRect(x:20,y:y,width:48,height:48).fill()
                    label(String(i+1),33,y+3,32,.white)
                    label(i==0 ? "豊洲方面" : "新橋方面",82,y+15,25,.white)
                    label(i==0 ? "Toyosu" : "Shimbashi",82,y-10,19,.white)
                }
                rgb(0.86,0.91,0.95).setFill()
                CGRect(x:226,y:56,width:486,height:346).fill()
                let blue = rgb(0.04,0.29,0.57)
                label("東京ビッグサイト",259,319,38,blue)
                label("Tokyo Big Sight",261,277,28,blue)
                blue.setFill()
                CGRect(x:251,y:165,width:436,height:12).fill()
                for i in 0...6 {
                    let side:CGFloat = i==3 ? 46 : 25
                    NSBezierPath(ovalIn:CGRect(x:265+CGFloat(i)*68-side/2,y:171-side/2,width:side,height:side)).fill()
                }
                label("U11",446,97,24,blue)
                label("ゆりかもめ    YURIKAMOME",22,11,24,.white)
            }
        } else if s.text == "U11 end" {
            m.diffuse.contents = bitmap(width:480,height:492) { rect in
                rgb(0.05,0.19,0.46).setFill()
                rect.fill()
                let circle = NSBezierPath(ovalIn:CGRect(x:172,y:323,width:136,height:136))
                NSColor.white.setStroke()
                circle.lineWidth = 4
                circle.stroke()
                func label(_ value:String,_ y:CGFloat,_ size:CGFloat) {
                    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:NSColor.white]
                    let width = (value as NSString).size(withAttributes:attrs).width
                    (value as NSString).draw(at:CGPoint(x:(480-width)/2,y:y),withAttributes:attrs)
                }
                label("U",389,44)
                label("11",315,72)
                label("東京ビッグサイト",247,49)
                label("Tokyo Big Sight",197,36)
                for i in 0..<16 {
                    for j in 0..<6 {
                        rgb(0.43+CGFloat((i*3+j*7)%5)*0.06,0.21,0.48+CGFloat((i+j)%3)*0.055).setFill()
                        CGRect(x:30*i,y:30*j,width:30,height:30).fill()
                    }
                }
            }
        } else if let label = [
            "U11 cans":"Cans, Bottles, Plastic Bottles","U11 cans ja":"ビン・カン",
            "U11 paper":"Newspapers/Magazines","U11 paper ja":"新聞・雑誌",
            "U11 waste":"Combustible Waste","U11 waste ja":"もえるごみ"
        ][s.text] {
            let japanese = s.text.hasSuffix(" ja")
            m.diffuse.contents = bitmap(width:600,height:116) { rect in
                (japanese ? rgb(0.15,0.16,0.16) : rgb(0.79,0.79,0.76)).setFill()
                rect.fill()
                let value = label as NSString
                let size:CGFloat = japanese ? 68 : (label.count>23 ? 36 : 44)
                let style:[NSAttributedString.Key:Any] = [
                    .font:NSFont.systemFont(ofSize:size,weight:.medium),
                    .foregroundColor:japanese ? rgb(0.83,0.83,0.79) : rgb(0.05,0.1,0.17)]
                let bounds = value.size(withAttributes:style)
                value.draw(at:CGPoint(x:(600-bounds.width)/2,y:(116-bounds.height)/2),withAttributes:style)
            }
        } else if s.text == "U11 door-warning" {
            m.diffuse.contents = bitmap(width:360,height:435) { rect in
                rgb(0.95,0.95,0.91).setFill()
                rect.fill()
                let red = rgb(0.78,0.09,0.085)
                let ink = rgb(0.08,0.12,0.14)
                for (index,symbol) in ["✋","↔","🏃","☂","🛄"].enumerated() {
                    let x = CGFloat(index<3 ? 70+index*110 : 125+(index-3)*110)
                    let y = CGFloat(index<3 ? 349 : 223)
                    let mark = (symbol+"︎") as NSString
                    let style:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:51),.foregroundColor:ink]
                    let size = mark.size(withAttributes:style)
                    mark.draw(at:CGPoint(x:x-size.width/2,y:y-size.height/2),withAttributes:style)
                    red.setStroke()
                    let border = NSBezierPath(ovalIn:CGRect(x:x-43,y:y-43,width:86,height:86))
                    border.move(to:CGPoint(x:x-30,y:y+30))
                    border.line(to:CGPoint(x:x+30,y:y-30))
                    border.lineWidth = 8
                    border.stroke()
                }
                ("ドアにご注意" as NSString).draw(at:CGPoint(x:36,y:80),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:48),.foregroundColor:ink])
                ("Watch the doors" as NSString).draw(at:CGPoint(x:53,y:35),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:31),.foregroundColor:ink])
            }
        } else if s.text.hasPrefix("U11 door ") {
            let numbers = s.text.split(separator:" ").suffix(2)
            m.diffuse.contents = bitmap(width:310,height:180) { rect in
                rgb(0.96,0.96,0.95).setFill()
                rect.fill()
                let ink = rgb(0.07,0.08,0.1)
                func label(_ value:String,_ x:CGFloat,_ y:CGFloat,_ pt:CGFloat,_ color:NSColor) {
                    (value as NSString).draw(at:CGPoint(x:x,y:y),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:pt),.foregroundColor:color])
                }
                let car = String(numbers.first!), door = String(numbers.last!)
                label(car,18,66,79,ink)
                label("号車",72,77,32,ink)
                label(door,144,66,79,ink)
                label("番ドア",201,77,29,ink)
                ink.setFill()
                CGRect(x:0,y:0,width:310,height:59).fill()
                label("Car "+car+"     Door "+door,37,10,33,.white)
            }
        } else if s.text == "U11 lift path" {
            m.diffuse.contents = bitmap(width:256,height:512) { rect in
                rgb(0.032,0.032,0.05).setFill()
                rect.fill()
                for (text,x,y,size) in [("↑",51,278,156),("階段",72,199,54),("エレベーター",22,143,35),("Stairs / Elevator",21,98,26)] {
                    (text as NSString).draw(at:CGPoint(x:CGFloat(x),y:CGFloat(y)),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:CGFloat(size)),.foregroundColor:NSColor.white])
                }
            }
        } else if s.text == "U11 service" {
            m.diffuse.contents = bitmap(width:512,height:140) { rect in
                rgb(0.039,0.034,0.044).setFill()
                rect.fill()
                ("運行情報" as NSString).draw(at:CGPoint(x:199,y:26),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:68),.foregroundColor:rgb(1,0.72,0.095)])
            }
            m.emission.contents = m.diffuse.contents
            m.emission.intensity = 0.65
        } else if s.text == "U11 IC" {
            m.diffuse.contents = textImage("IC",width:128,height:128,background:rgb(0.035,0.08,0.45),color:.white)
            m.emission.contents = m.diffuse.contents
            m.emission.intensity = 0.42
        } else if s.text == "U11 office" {
            m.diffuse.contents = textImage("駅務室",width:300,height:420,background:rgb(0.03,0.28,0.63),color:.white)
        } else if s.text == "U11 machine" {
            m.diffuse.contents = bitmap(width:480,height:320) { rect in
                rgb(0.8,0.88,0.9).setFill()
                rect.fill()
                rgb(0.04,0.18,0.34).setFill()
                CGRect(x:0,y:258,width:480,height:62).fill()
                ("きっぷ   Tickets" as NSString).draw(at:CGPoint(x:20,y:265),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:32),.foregroundColor:NSColor.white])
                for i in 0..<6 {
                    let x = 16+i%3*152, y = 18+i/3*114
                    (i==4 ? rgb(0.03,0.5,0.56) : NSColor.white).setFill()
                    NSBezierPath(roundedRect:CGRect(x:x,y:y,width:140,height:107),xRadius:7,yRadius:7).fill()
                    let label = ["お台場海浜公園","台場","東京国際クルーズターミナル","新橋","豊洲","有明"][i]
                    (label as NSString).draw(in:CGRect(x:x+6,y:y+11,width:128,height:80),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:21),.foregroundColor:i==4 ? NSColor.white : NSColor.black])
                }
            }
        } else if s.text.hasPrefix("U11 pillar ") {
            m.diffuse.contents = bitmap(width:120,height:512) { rect in
                let ink = rgb(0.04,0.1,0.24)
                rgb(0.94,0.94,0.93).setFill()
                rect.fill()
                (String(s.text.suffix(1)) as NSString).draw(at:CGPoint(x:31,y:395),withAttributes:[
                    .font:NSFont.boldSystemFont(ofSize:96),.foregroundColor:ink])
                ink.setFill()
                CGRect(x:53,y:31,width:12,height:342).fill()
                for i in 0..<16 {
                    let y = 27+22*i
                    let station = s.text.hasSuffix("1") ? i+1 : 16-i
                    (station==11 ? rgb(0,0.53,0.76) : ink).setFill()
                    NSBezierPath(ovalIn:CGRect(x:49,y:y,width:20,height:20)).fill()
                    NSColor.white.setFill()
                    NSBezierPath(ovalIn:CGRect(x:54,y:y+5,width:10,height:10)).fill()
                    (String(format:"%02d",station) as NSString).draw(at:CGPoint(x:73,y:y-1),withAttributes:[
                        .font:NSFont.boldSystemFont(ofSize:17),.foregroundColor:ink])
                }
            }
        } else if s.text == "U11 entry arrow" || s.text == "U11 no entry" {
            let entry = s.text == "U11 entry arrow"
            m.diffuse.contents = bitmap(width:128,height:128) { rect in
                (entry ? rgb(0.035,0.095,0.44) : .white).setFill()
                rect.fill()
                NSColor.white.setFill()
                if entry {
                    let arrow = NSBezierPath()
                    arrow.move(to:CGPoint(x:16,y:65))
                    for (x,y) in [(64,114),(112,65),(90,65),(90,20),(38,20),(38,65)] {
                        arrow.line(to:CGPoint(x:x,y:y))
                    }
                    arrow.fill()
                } else {
                    rgb(0.76,0.042,0.12).setFill()
                    NSBezierPath(ovalIn:rect.insetBy(dx:12,dy:12)).fill()
                    NSColor.white.setFill()
                    CGRect(x:22,y:53,width:84,height:22).fill()
                }
            }
            m.emission.contents = m.diffuse.contents
            m.emission.intensity = entry ? 0.5 : 0.12
        } else if s.text == "Pier caution" {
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
                storefront("TULLY’S COFFEE",aspect:6.4,keepCPU:true)?.draw(in:CGRect(x:36,y:167,width:1110,height:174))
                line("↱",1182,117,220,.white)
                line("タリーズコーヒー",57,19,59,.white)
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
        } else if s.text.hasPrefix("U11 ") || s.text == "2  新橋方面  Shimbashi" || s.text == "1  豊洲方面  Toyosu" {
            m.diffuse.contents = yurikamomeBoard(s.text)
            if s.text == "U11 gate" {
                m.emission.contents = m.diffuse.contents
                m.emission.intensity = 0.61
            }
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
        } else if s.text.hasPrefix("¥") {
            m.diffuse.contents = textImage(s.text,width:320,height:160,
                background:rgb(1,0.965,0.86),color:rgb(0.20,0.085,0.045),weight:.bold)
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
        } else if s.text.hasPrefix("RAMEN ") || s.text.hasPrefix("BURGERS ") {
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
        } else if s.text == "R03 free space" {
            m.diffuse.contents = bitmap(width:400,height:200) { rect in
                let blue = rgb(0.03,0.36,0.72)
                blue.setFill()
                rect.fill()
                NSColor.white.setFill()
                CGRect(x:197,y:0,width:6,height:200).fill()
                func stroke(_ points:[CGPoint],_ width:CGFloat) {
                    let line = NSBezierPath()
                    line.move(to:points[0])
                    for pt in points.dropFirst() { line.line(to:pt) }
                    line.lineJoinStyle = .round
                    line.lineWidth = width
                    NSColor.white.setStroke()
                    line.stroke()
                }
                NSBezierPath(ovalIn:CGRect(x:60,y:144,width:34,height:34)).fill()
                stroke([CGPoint(x:78,y:140),CGPoint(x:88,y:82),CGPoint(x:137,y:82),CGPoint(x:160,y:37),CGPoint(x:179,y:43)],15)
                stroke([CGPoint(x:84,y:113),CGPoint(x:127,y:113)],12)
                let wheel = NSBezierPath()
                wheel.appendArc(withCenter:CGPoint(x:82,y:68),radius:46,startAngle:115,endAngle:345)
                wheel.lineWidth = 13
                wheel.stroke()
                NSBezierPath(ovalIn:CGRect(x:316,y:148,width:29,height:29)).fill()
                stroke([CGPoint(x:332,y:141),CGPoint(x:318,y:89),CGPoint(x:352,y:26)],16)
                stroke([CGPoint(x:319,y:90),CGPoint(x:293,y:26)],14)
                stroke([CGPoint(x:328,y:133),CGPoint(x:303,y:104),CGPoint(x:278,y:105),CGPoint(x:254,y:60)],12)
                NSBezierPath(roundedRect:CGRect(x:224,y:65,width:52,height:24),xRadius:10,yRadius:10).fill()
                for x in [224,261] { NSBezierPath(ovalIn:CGRect(x:x,y:35,width:21,height:21)).fill() }
            }
        } else if s.text=="R03 office" {
            m.diffuse.contents = bitmap(width:896,height:300) { rect in
                guard let ctx = NSGraphicsContext.current?.cgContext else { return }
                ctx.clear(rect)
                ctx.scaleBy(x:2,y:1.34)
                rinkaiOperatorMark(ctx,compact:true,ink:rgb(0.21,0.14,0.56))
            }
        } else if s.text=="ごあんない 入口" {
            m.diffuse.contents = bitmap(width:540,height:288) { rect in
                guard let ctx = NSGraphicsContext.current?.cgContext else { return }
                ctx.clear(rect)
                let ink = rgb(0.10,0.12,0.23)
                signInk("ごあんない",157,187,367,72,ink,.bold)
                signInk("入口",221,105,146,69,ink,.bold)
                let arrow = NSBezierPath()
                arrow.move(to:CGPoint(x:15,y:34))
                arrow.line(to:CGPoint(x:466,y:34))
                arrow.curve(to:CGPoint(x:466,y:130),controlPoint1:CGPoint(x:539,y:34),controlPoint2:CGPoint(x:539,y:130))
                arrow.line(to:CGPoint(x:416,y:130))
                arrow.lineWidth = 32
                rgb(0.98,0.79,0.05).setStroke()
                arrow.stroke()
                signInk("◀",380,92,68,76,rgb(0.98,0.79,0.05))
                ink.setFill()
                NSBezierPath(roundedRect:CGRect(x:40,y:7,width:97,height:144),xRadius:15,yRadius:15).fill()
                NSBezierPath(ovalIn:CGRect(x:42,y:156,width:91,height:87)).fill()
                NSBezierPath(roundedRect:CGRect(x:23,y:214,width:129,height:36),xRadius:17,yRadius:17).fill()
                NSColor.white.setFill()
                CGRect(x:46,y:214,width:83,height:6).fill()
                CGRect(x:54,y:108,width:30,height:14).fill()
            }
        } else if s.text=="弱冷房車" {
            m.diffuse.contents = bitmap(width:432,height:120) { rect in
                rgb(0.025,0.34,0.48).setFill()
                rect.fill()
                signInk(s.text,20,13,392,94,.white,.bold)
            }
        } else if s.text.hasPrefix("R03 TWR") {
            m.name = "Rinkai operator mark"
            let compact = s.text == "R03 TWR"
            m.diffuse.contents = bitmap(width:compact ? 448 : 664,height:compact ? 224 : 276) { rect in
                let blue = rgb(0.045,0.19,0.52)
                guard let ctx = NSGraphicsContext.current?.cgContext else { return }
                ctx.clear(rect)
                rinkaiOperatorMark(ctx,compact:compact,ink:blue)
            }
        } else if s.text.hasPrefix("R03 car ") {
            let number = String(s.text.dropFirst(8))
            m.diffuse.contents = bitmap(width:180,height:180) { rect in
                rgb(0.28,0.32,0.38).setFill()
                rect.fill()
                let w:CGFloat = number.count==1 ? 85 : 152
                signInk(number,(180-w)/2,25,w,130,.white,.semibold)
            }
        } else if s.text == "新木場" {
            m.diffuse.contents = rinkaiDestination()
        } else if s.text == "Rinkai sparks" || s.text == "Rinkai arcs" {
            m.diffuse.contents = rinkaiMural(s.text == "Rinkai sparks")
        } else if s.pos.y < -5 && s.text.contains(" - ") && s.width == 0.316 {
            m.diffuse.contents = rinkaiDoorNotice(s)
        } else if s.text == "R03 finger guard" {
            fascia = true
            m.diffuse.contents = bitmap(width:180,height:180) { rect in
                let yellow = rgb(1,0.81,0.15)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect:rect,xRadius:17,yRadius:17).addClip()
                rgb(0.99,0.98,0.96).setFill()
                rect.fill()
                yellow.setFill()
                CGRect(x:0,y:0,width:180,height:55).fill()
                let triangle = NSBezierPath()
                triangle.move(to:CGPoint(x:90,y:166))
                triangle.line(to:CGPoint(x:33,y:67))
                triangle.line(to:CGPoint(x:147,y:67))
                triangle.close()
                triangle.fill()
                triangle.lineWidth = 8
                triangle.lineJoinStyle = .round
                NSColor.black.setStroke()
                triangle.stroke()
                NSColor.black.setFill()
                CGRect(x:82,y:76,width:5,height:60).fill()
                let pinch = NSBezierPath()
                pinch.move(to:CGPoint(x:78,y:118))
                for i in 0..<7 {
                    pinch.line(to:CGPoint(x:i%2==0 ? 66 : 75,y:113-i*5))
                }
                pinch.lineWidth = 2.5
                pinch.stroke()
                NSBezierPath(roundedRect:CGRect(x:100,y:84,width:21,height:24),xRadius:6,yRadius:6).fill()
                for i in 0..<4 {
                    NSBezierPath(roundedRect:CGRect(x:88,y:83+i*6,width:21,height:5),xRadius:2,yRadius:2).fill()
                }
                let thumb = NSBezierPath()
                thumb.move(to:CGPoint(x:94,y:115))
                thumb.line(to:CGPoint(x:113,y:104))
                thumb.lineWidth = 6
                thumb.lineCapStyle = .round
                thumb.stroke()
                signInk("ドアに注意",31,29,118,21,.black,.bold)
                signInk("CAUTION",49,9,82,14,.black,.bold)
                NSGraphicsContext.restoreGraphicsState()
            }
        } else if s.text == "R03 stop button" {
            m.diffuse.contents = rinkaiStopNotice(top:false)
        } else if s.text.hasPrefix("R03  ") && s.pos.y < 0 {
            fascia = true
            m.diffuse.contents = rinkaiNameplate(s.text.hasSuffix("R04"))
        } else if s.text == "国際展示場駅  触知案内図" {
            m.diffuse.contents = rinkaiTactileMap()
        } else if s.text == "C  有明コロシアム  Ariake Coliseum →" || s.text == "← A  新交通ゆりかもめ方面" {
            let a = s.text.hasPrefix("←")
            let strip = rinkaiExits(side:true)
            m.diffuse.contents = bitmap(width:a ? 1600 : 1920,height:180) { rect in
                rgb(0.99,0.9,0.24).setFill()
                rect.fill()
                strip.draw(in:CGRect(x:a ? 325 : 475,y:2,width:a ? 855 : 885,height:175),
                           from:CGRect(x:a ? 0 : 2615,y:0,width:a ? 855 : 885,height:175),operation:.copy,fraction:1)
            }
        } else if s.text == "出口 A  Exit A" || s.text == "出口 C  Exit C" {
            let a = s.text.hasPrefix("出口 A")
            m.diffuse.contents = bitmap(width:1200,height:216) { rect in
                let ink = rgb(0.14,0.105,0.035)
                rgb(0.99,0.9,0.24).setFill()
                rect.fill()
                signInk("出口",60,87,143,84,ink)
                signInk("Exit  출구",60,33,168,41,ink)
                signInk(a ? "A" : "C",273,32,105,149,ink,.light)
                signInk(a ? "新交通ゆりかもめ方面" : "有明コロシアム方面",446,91,675,77,ink)
                signInk(a ? "for YURIKAMOME" : "for Ariake Coliseum",446,33,366,39,ink)
            }
        } else if s.text.hasPrefix("出口 A・B・C") {
            fascia = true
            m.diffuse.contents = rinkaiExits()
        } else if s.text == "R03 bus stop" {
            m.diffuse.contents = bitmap(width:210,height:890) { _ in
                let green = rgb(0.2,0.45,0.18), ink = rgb(0.16,0.19,0.21)
                green.setFill()
                NSBezierPath(ovalIn:CGRect(x:0,y:680,width:210,height:210)).fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn:CGRect(x:12,y:705,width:186,height:160)).fill()
                signInk("バス",44,762,122,54,ink,.bold)
                green.setFill()
                CGRect(x:10,y:453,width:190,height:220).fill()
                rgb(0.96,0.87,0.48).setFill()
                CGRect(x:19,y:462,width:172,height:182).fill()
                signInk("国際展示場駅",24,582,162,37,ink,.bold)
                signInk("Kokusai-tenjijo",25,553,160,23,ink)
                signInk("のりば",55,481,100,39,ink,.bold)
                rgb(0.92,0.92,0.88).setFill()
                CGRect(x:10,y:0,width:190,height:452).fill()
                for y in [20,218] {
                    ink.setFill()
                    CGRect(x:24,y:y+158,width:162,height:17).fill()
                    for row in 0..<12 {
                        CGRect(x:24,y:y+row*13,width:162,height:2).fill()
                    }
                    for x in [24,48,117,185] {
                        CGRect(x:x,y:y,width:2,height:158).fill()
                    }
                }
                signInk("時刻表",59,403,92,31,ink,.bold)
            }
        } else if s.text == "Promenade mesh" {
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.diffuse.contents = bitmap(width:768,height:120) { rect in
                rgb(0.71,0.71,0.68).setFill()
                rect.fill()
                NSColor.clear.setFill()
                for row in 0..<15 {
                    for col in 0..<96 {
                        CGRect(x:col*8+row%2*4,y:row*8,width:6,height:6).fill(using:.copy)
                    }
                }
            }
        } else if s.text == "ようこそ  有明ガーデン" || s.text == "Ariake Garden Promenade" {
            let welcome = s.text.hasPrefix("ようこそ")
            m.diffuse.contents = bitmap(width:welcome ? 1072 : 1368,height:welcome ? 260 : 192) { rect in
                rgb(0.95,0.94,0.89).setFill()
                rect.fill()
                let ink = rgb(0.21,0.19,0.17)
                if welcome {
                    signInk("ようこそ",384,179,304,58,ink,.bold)
                    signInk("海と緑にかこまれた街",359,133,354,29,ink)
                    signInk("有明ガーデン",183,20,706,96,rgb(0.53,0.19,0.13),.black)
                } else {
                    signInk("A R I A K E   G A R D E N",151,86,1066,76,ink,.bold)
                    signInk("ショップ ＆ レストラン",443,21,482,38,ink)
                }
            }
        } else if s.text == "Ariake Garden Map" || s.text == "Ariake Garden Shops" {
            m.diffuse.contents = rinkaiDirectory(s.text == "Ariake Garden Map")
        } else if s.text == "R03 coin locker notice" {
            m.diffuse.contents = bitmap(width:240,height:1044) { rect in
                rgb(0.07,0.21,0.47).setFill()
                rect.fill()
                NSColor.white.setStroke()
                let frame = NSBezierPath(rect:CGRect(x:40,y:799,width:160,height:151))
                frame.lineWidth = 16
                frame.stroke()
                NSColor.white.setFill()
                CGRect(x:65,y:824,width:110,height:83).fill()
                CGRect(x:95,y:897,width:50,height:25).fill()
                NSBezierPath(ovalIn:CGRect(x:37,y:971,width:44,height:44)).fill()
                CGRect(x:67,y:987,width:103,height:14).fill()
                for x in [140,161] { CGRect(x:x,y:971,width:10,height:20).fill() }
                for (i,line) in ["コインロッカーは","外にもあります"].enumerated() {
                    for (j,c) in line.enumerated() {
                        let glyph = c == "ー" ? "｜" : String(c)
                        let width:CGFloat = c == "ー" ? 8 : 82
                        signInk(glyph,171-CGFloat(i)*103-width/2,686-CGFloat(j)*93-(i==1 ? 81 : 0),width,81,.white,.bold)
                    }
                }
            }
        } else if s.text == "R03 emergency exit" {
            m.diffuse.contents = bitmap(width:240,height:318) { rect in
                let green = rgb(0.02,0.59,0.31)
                green.setFill()
                rect.fill()
                NSColor.white.setFill()
                CGRect(x:46,y:0,width:148,height:280).fill()
                green.setFill()
                NSBezierPath(ovalIn:CGRect(x:72,y:213,width:39,height:39)).fill()
                for points in [[(87,107),(105,143),(126,192),(156,192),(168,151)],
                               [(126,192),(87,181),(61,144)],[(105,143),(67,92),(40,30)],
                               [(105,143),(145,93),(206,93)]] {
                    let stroke = NSBezierPath()
                    stroke.lineJoinStyle = .round
                    stroke.lineWidth = points.count == 5 ? 30 : 21
                    for (i,p) in points.enumerated() {
                        let point = CGPoint(x:p.0,y:p.1)
                        if i==0 { stroke.move(to:point) } else { stroke.line(to:point) }
                    }
                    green.setStroke()
                    stroke.stroke()
                }
            }
        } else if s.text.hasPrefix("1  大井町・大崎") || s.text == "2  新木場  Shin-kiba" {
            let one = s.text.hasPrefix("1 ")
            let left = one == (s.yaw>0)
            m.diffuse.contents = s.height==0.68 ? rinkaiSplitDepartures(trackOne:one,left:left)
                : rinkaiDepartures(trackOne:one,left:left,gates:s.pos.y>0)
        } else if s.text == "R03 console grille" {
            m.diffuse.contents = bitmap(width:1812,height:21) { rect in
                rgb(0.14,0.15,0.16).setFill()
                rect.fill()
                rgb(0.02,0.025,0.03).setFill()
                for i in 0..<151 where !(47...51).contains(i) {
                    let slot = CGRect(x:12*i+3,y:1,width:6,height:19)
                    NSBezierPath(roundedRect:slot,xRadius:3,yRadius:3).fill()
                }
            }
        } else if s.text == "R03 clock" {
            m.diffuse.contents = rinkaiClock(split:s.width==0.62)
        } else if ["月見そば","天ぷらそば","きつねそば","おしながき","食券"].contains(s.text) {
            m.diffuse.contents = rinkaiShopDisplay(s.text)
        } else if s.text == "R03 keypad" {
            m.diffuse.contents = bitmap(width:278,height:318) { rect in
                rgb(0.67,0.67,0.64).setFill()
                rect.fill()
                for (i,key) in ["1","2","3","4","5","6","7","8","9","＊","0","＃"].enumerated() {
                    let x = CGFloat(i%3)*80+59, y = CGFloat(3-i/3)*72+46
                    rgb(0.10,0.10,0.11).setFill()
                    NSBezierPath(ovalIn:CGRect(x:x-32,y:y-26,width:64,height:52)).fill()
                    signInk(key,x-13,y-17,26,34,.white,.medium)
                }
            }
        } else if s.text == "R03 amount" {
            m.diffuse.contents = bitmap(width:620,height:122) { rect in
                rgb(0.045,0.05,0.06).setFill()
                rect.fill()
                signInk("投入金額",25,72,124,31,.white)
                signInk("Total Amount",25,47,116,15,.white)
                signInk("円",554,17,24,23,.white)
            }
        } else if s.text == "R03 cancel" {
            m.diffuse.contents = bitmap(width:180,height:212) { rect in
                rgb(0.81,0.8,0.76).setFill()
                rect.fill()
                signInk("とりけし",14,151,119,32,.black)
                signInk("Cancel",14,115,94,24,.black)
                for (r,color) in [(CGFloat(42),NSColor.darkGray),(36,rgb(0.76,0.04,0.09))] {
                    color.setFill()
                    NSBezierPath(ovalIn:CGRect(x:99-r,y:56-r,width:2*r,height:2*r)).fill()
                }
            }
        } else if s.text == "R03 coin slot" {
            m.diffuse.contents = bitmap(width:480,height:280) { rect in
                NSGradient(starting:rgb(0.68,0.67,0.62),ending:rgb(0.25,0.25,0.24))?.draw(in:rect,angle:148)
                rgb(0.06,0.055,0.05).setFill()
                NSBezierPath(roundedRect:CGRect(x:123,y:7,width:37,height:165),xRadius:13,yRadius:13).fill()
                rgb(0.91,0.9,0.86).setFill()
                NSBezierPath(roundedRect:CGRect(x:236,y:19,width:223,height:240),xRadius:12,yRadius:12).fill()
                signInk("硬貨",264,197,72,38,.black,.medium)
                signInk("Coin",264,157,68,28,.black)
                signInk("← ¥",273,73,137,59,.black,.bold)
            }
        } else if s.text=="きっぷ・チャージ" || s.text=="定期券・きっぷ" {
            m.diffuse.contents = rinkaiTicketHeader(s.text=="定期券・きっぷ")
        } else if s.text=="きっぷ画面" || s.text=="定期券画面" {
            m.diffuse.contents = rinkaiTicketScreen(s.text=="定期券画面")
        } else if s.text == "りんかい線 路線図" {
            m.diffuse.contents = bitmap(width:1920,height:314) { rect in
                NSColor.white.setFill()
                rect.fill()
                let blue = rgb(0.01,0.23,0.5)
                func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
                    let style:[NSAttributedString.Key:Any] = [.font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:color]
                    let value = text as NSString
                    value.draw(at:CGPoint(x:x-value.size(withAttributes:style).width/2,y:y),withAttributes:style)
                }
                blue.setFill()
                CGRect(x:0,y:242,width:1920,height:72).fill()
                label("りんかい線 路線図   Rinkai Line",349,247,48,.white)
                blue.setFill()
                CGRect(x:155,y:153,width:1610,height:18).fill()
                let stops = [("大崎","Ōsaki"),("大井町","Ōimachi"),("品川シーサイド","Shinagawa Seaside"),
                             ("天王洲アイル","Tennōzu Isle"),("東京テレポート","Tokyo Teleport"),
                             ("国際展示場","Kokusai-tenjijo"),("東雲","Shinonome"),("新木場","Shin-kiba")]
                for (i,stop) in stops.enumerated() {
                    let x = CGFloat(155+230*i)
                    let color = i==5 ? rgb(0.81,0.12,0.12) : blue
                    color.setFill()
                    NSBezierPath(roundedRect:CGRect(x:x-55,y:129,width:110,height:66),xRadius:18,yRadius:18).fill()
                    label("R0"+String(8-i),x,138,37,.white)
                    label(stop.0,x,66,31,i==5 ? color : .black)
                    label(stop.1,x,27,24,.black)
                }
            }
        } else if s.text == entranceName {
            m.diffuse.contents = bitmap(width:3168,height:496) { rect in
                NSGradient(starting:rgb(0.86,0.87,0.92),ending:rgb(0.94,0.94,0.96))?.draw(in:rect,angle:90)
                let ctx = NSGraphicsContext.current!.cgContext
                ctx.scaleBy(x:4,y:4)
                ctx.translateBy(x:16,y:-5)
                rgb(0.44,0.49,0.60).setFill()
                for path in entranceOutlines() {
                    path.windingRule = .evenOdd
                    path.fill()
                }
            }
        } else if s.text == "改札  Ticket Gate" {
            let exit = s.pos.z < RinkaiPlan.gateZ
            fascia = exit
            m.diffuse.contents = bitmap(width:exit ? 3972 : 1060,height:204) { rect in
                if exit {
                    rinkaiFascia(rect,[(212,183,22),(206,177,29),(200,170,21),(196,165,9),
                                       (194,163,1),(190,158,0),(191,159,0),(189,157,0)])
                    rgb(0.59,0.48,0.11).setFill()
                    for x in [1216,2732] { CGRect(x:x,y:0,width:4,height:204).fill() }
                    rinkaiGateLettering(NSGraphicsContext.current!.cgContext)
                    return
                }
                rgb(0.08,0.13,0.27).setFill()
                rect.fill()
                let ink:NSColor = .white
                signInk("改札",188,43,248,121,ink,.medium)
                signInk("Ticket Gate",465,99,342,58,ink)
                signInk("检票口   剪票口   개찰구",465,44,407,37,ink)
            }
        } else if ["ICカード専用","裏が黒いきっぷ・定期券","幅の広い改札","R03 closed lane"].contains(s.text) {
            m.diffuse.contents = bitmap(width:720,height:160) { rect in
                if s.text == "R03 closed lane" {
                    rgb(0.16,0.16,0.18).setFill()
                    rect.fill()
                    rgb(1,0.12,0.16).setFill()
                    NSBezierPath(ovalIn:CGRect(x:302,y:23,width:116,height:116)).fill()
                    NSColor.white.setFill()
                    CGRect(x:314,y:69,width:92,height:24).fill()
                } else if s.text == "ICカード専用" {
                    NSColor.white.setFill()
                    rect.fill()
                    rgb(0.46,0.76,0.81).setFill()
                    rect.insetBy(dx:48,dy:10).fill()
                    signInk(s.text,160,81,405,56,.white,.medium)
                    signInk("IC Card Only",258,34,211,35,.white,.medium)
                } else if s.text == "幅の広い改札" {
                    rgb(0.23,0.21,0.47).setFill()
                    rect.fill()
                    signInk(s.text,137,77,431,79,.white,.semibold)
                    signInk("Wide Ticket Gate",223,20,251,40,.white,.medium)
                } else {
                    rgb(0.14,0.12,0.40).setFill()
                    rect.fill()
                    NSColor.white.setFill()
                    rect.insetBy(dx:34,dy:12).fill()
                    rgb(0.15,0.14,0.15).setFill()
                    rect.insetBy(dx:38,dy:16).fill()
                    signInk(s.text,95,76,537,57,.white,.semibold)
                    signInk("Ticket with Black Back or Commuter Pass",97,38,532,29,.white,.medium)
                }
            }
        } else if s.text == "IC 専用" {
            m.diffuse.contents = bitmap(width:240,height:176) { rect in
                rgb(0.12,0.55,0.84).setFill()
                rect.fill()
                signInk("IC",43,78,154,94,.white,.heavy)
                signInk("専用",57,6,126,57,.white,.bold)
            }
        } else if s.text == "R03 IC lamp" {
            m.diffuse.contents = bitmap(width:160,height:192) { rect in
                NSColor.black.setFill()
                rect.fill()
                signInk("IC",16,36,128,122,rgb(1,0.35,0.04),.heavy)
            }
        } else if s.width == 0.083 && s.height == 0.068 && Int(s.text) != nil {
            m.diffuse.contents = bitmap(width:166,height:136) { rect in
                let plate = NSBezierPath()
                plate.move(to:CGPoint(x:0,y:68))
                plate.line(to:CGPoint(x:40,y:0))
                plate.line(to:CGPoint(x:166,y:0))
                plate.line(to:CGPoint(x:166,y:136))
                plate.line(to:CGPoint(x:40,y:136))
                rgb(0.93,0.93,0.94).setFill()
                plate.fill()
                let w:CGFloat = s.text.count==1 ? 43 : 84
                signInk(s.text,96-w/2,29,w,78,.black,.medium)
            }
        } else if s.text == "進入禁止" && s.width == 0.129 {
            m.diffuse.contents = bitmap(width:128,height:128) { rect in
                NSColor.black.setFill()
                rect.fill()
                rgb(1,0.05,0.03).setFill()
                NSBezierPath(ovalIn:rect.insetBy(dx:4,dy:4)).fill()
                NSColor.white.setFill()
                CGRect(x:16,y:52,width:96,height:24).fill()
            }
        } else if s.text == "R03 priority notice" {
            m.diffuse.contents = bitmap(width:340,height:480) { rect in
                rgb(0.97,0.96,0.91).setFill()
                rect.fill()
                let ink = rgb(0.18,0.16,0.15)
                for (column,line) in ["車いすをご利用の方","お身体の不自由な方","などにおゆずりください","りんかい線"].enumerated() {
                    let size:CGFloat = column==3 ? 21 : 30
                    let bottom:CGFloat = column==3 ? 151 : 448
                    for (i,c) in line.enumerated() {
                        let letter = String(c)
                        let font = NSFont.systemFont(ofSize:size,weight:.medium)
                        letter.draw(at:CGPoint(x:CGFloat(258-74*column),y:bottom-CGFloat(i+1)*(size+6)),
                                    withAttributes:[.font:font,.foregroundColor:ink])
                    }
                }
            }
        } else if s.text == "R03 lift 1F" || s.text == "R03 lift B1" {
            m.diffuse.contents = rinkaiLiftPlate(concourse:s.text=="R03 lift 1F")
        } else if s.text == "↑ 改札  Ticket Gate" || s.text == "R03 escalator up" {
            let gate = s.text == "↑ 改札  Ticket Gate"
            m.diffuse.contents = bitmap(width:gate ? 900 : 232,height:236) { rect in
                let ink = gate ? NSColor.black : rgb(0.06,0.13,0.31)
                (gate ? rgb(1,0.88,0.08) : NSColor.white).setFill()
                rect.fill()
                let x:CGFloat = gate ? 316 : 116
                let arrow = NSBezierPath()
                arrow.move(to:CGPoint(x:x-52,y:126))
                for (dx,y) in [(0,181),(52,126),(52,106),(8,151),(8,56),(-8,56),(-8,151),(-52,106)] {
                    arrow.line(to:CGPoint(x:x+CGFloat(dx),y:CGFloat(y)))
                }
                arrow.close()
                ink.setFill()
                arrow.fill()
                if gate {
                    signInk("改札",411,110,157,72,ink,.medium)
                    signInk("Ticket Gate",415,51,230,33,ink)
                }
            }
        } else if s.text == "改札  Ticket Gates" || s.text.hasPrefix("出口 B  ↑") {
            let pixels = Int(128*s.width/(s.height ?? 1))
            m.diffuse.contents = textImage(s.text,width:pixels,height:128,background:rgb(1,0.82,0.03),color:.black,weight:.semibold)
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
        m.diffuse.intensity = fascia ? exp2(-exposureOffset) : 0.85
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
                    let joint = SCNBox(width:0.015,height:e.compactDoors ? 2.13 : 2.44,length:e.rinkai ? 0.035 : 0.018,chamferRadius:0)
                    joint.materials = [e.rinkai ? landingSteel : pbr(rgb(0.15,0.15,0.16),roughness:0.7,metalness:0.2)]
                    let center = SCNNode(geometry:joint)
                    center.position = SCNVector3(0.063,e.compactDoors ? 0 : -0.28,0)
                    node.addChildNode(center)
                }
                if e.yagura || e.rinkai || e.u11 {
                    // Two inset panes in the moving landing assembly.
                    node.geometry = nil
                    let brushed = e.rinkai ? pbr(rgb(0.11,0.19,0.42),roughness:0.4,metalness:0.23)
                        : pbr(rgb(0.74,0.716,0.65),roughness:0.39,metalness:0.53)
                    let pane = pbr(rgb(0.28,0.38,0.40),roughness:0.17,metalness:0.34)
                    pane.transparency = 0.52
                    func leaf(_ u:CGFloat,_ v:CGFloat,_ low:CGFloat,_ high:CGFloat,_ glass:Bool = false) {
                        let box = SCNBox(width:glass ? 0.024 : 0.115,height:high-low,length:v-u,chamferRadius:0.004)
                        box.materials = [glass ? pane : brushed]
                        let panel = SCNNode(geometry:box)
                        panel.position = SCNVector3(0,(low+high)/2-1.065,(u+v)/2)
                        node.addChildNode(panel)
                    }
                    let ground = e.yagura && j==0
                    let half:CGFloat = ground ? CGFloat(Elevator.yaguraGroundWidth)/2 : (e.rinkai ? CGFloat(Elevator.rinkaiDoorWidth)/2 : 0.78)
                    let low:CGFloat = ground ? 0.61 : (e.rinkai ? 0.55 : 0.36)
                    let high:CGFloat = ground ? 1.81 : (e.rinkai ? 1.72 : 1.86)
                    let inset:CGFloat = ground ? 0.116 : (e.rinkai ? 0.165 : 0.255)
                    for a in [-half,0] {
                        let shift:CGFloat = ground ? (a<0 ? 0.025 : -0.025) : 0
                        let l = a+inset+shift, r = a+half-inset+shift
                        leaf(a,a+half,0,low)
                        leaf(a,a+half,high,2.13)
                        leaf(a,l,low,high)
                        leaf(r,a+half,low,high)
                        leaf(l,r,low,high,true)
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

    // Variants 0 and 1 are round evergreens, 2 and 3 are light trees with several stems.
    static func treeMeshes(_ variant:Int) -> [(MeshBuilder,SCNMaterial)] {
        let branch = MeshBuilder(), leaves = [MeshBuilder(),MeshBuilder()], turn = Float(variant)*0.94
        func way(_ a:Float) -> V3 { V3(cos(a),0,sin(a)) }
        func leaf(_ q:V3,_ out:V3,_ seed:Float,_ size:Float,_ tone:Int) {
            let n = simd_normalize(out+V3(sin(seed*3.1),sin(seed*5.3),cos(seed*4.7))*0.75)
            let u = simd_normalize(simd_cross(n,V3(sin(seed),0.31,cos(seed)))), v = simd_cross(n,u)
            leaves[tone].leaf(q-u*size,q-v*size*0.46-u*size*0.15,q+u*size,q+v*size*0.46-u*size*0.15,normal:simd_normalize(out+n*0.5))
        }
        if variant<2 {
            branch.limb(V3(0,0,0),V3(0,1.7,0),0.21,0.16,sides:8)
            for j in 0..<6 {
                let a = Float(j)*1.05+turn
                branch.limb(V3(0,1.6,0),way(a)*1.25+V3(0,3.5+0.5*sin(a*3),0),0.11,0.05,sides:5)
            }
            let middle = V3(0,4.7,0)
            func dome(_ up:Float,_ a:Float) -> V3 { middle+V3(cos(up)*cos(a)*1.75,sin(up)*(up>0 ? 2.05 : 1.6),cos(up)*sin(a)*1.75) }
            for r in 0..<6 {
                for k in 0..<10 {
                    let u0 = (Float(r)/6-0.5)*Float.pi, u1 = (Float(r+1)/6-0.5)*Float.pi
                    let a = Float(k)*Float.pi/5, b = Float(k+1)*Float.pi/5
                    leaves[0].quad(dome(u0,a),dome(u1,a),dome(u1,b),dome(u0,b))
                }
            }
            for j in 0..<20 {
                let h = 1-Float(j)*1.62/19, a = Float(j)*2.4+turn, flat = sqrt(max(0,1-h*h))
                let out = V3(flat*cos(a),h,flat*sin(a))
                let c = middle+V3(out.x*1.5,out.y*(h>0 ? 1.75 : 1.35),out.z*1.5), size = 0.86+0.14*sin(a*3.7)
                for k in 0..<112 {
                    let y = 1-Float(k)*2/112, t = Float(k)*2.4+a, w = sqrt(max(0,1-y*y))
                    let d = V3(w*cos(t),y,w*sin(t))
                    guard simd_dot(d,out) > -0.35 else { continue }
                    let seed = Float(k)+Float(j)*7.3
                    leaf(c+d*size*(0.94+0.1*sin(seed*2.3)),simd_normalize(d+out*0.6),seed,0.215+0.03*sin(seed),d.y+0.35*sin(seed*1.7)>0.42 ? 1 : 0)
                }
            }
        } else {
            for j in 0..<4 {
                let a = Float(j)*Float.pi/2+turn+0.3*sin(Float(j)*2.1), lean = way(a)
                let foot = lean*0.1, knee = lean*(0.34+0.06*sin(a*2))+V3(0,1.15+0.2*cos(a*3),0)
                let fork = lean*(0.85+0.12*cos(a*5))+V3(0,2.5+0.35*sin(a*4),0)
                branch.limb(foot,knee,0.095,0.075,sides:6)
                branch.limb(knee,fork,0.075,0.055,sides:6)
                for k in 0..<7 {
                    let b = a+(Float(k)-3)*0.5+0.2*sin(Float(k*3+j)), reach = 0.5+1.8*Float((k*5+j*2)%7)/6
                    let start = knee+(fork-knee)*(0.45+0.55*Float((k*3)%7)/6)
                    let tip = way(b)*reach+V3(0,5.75-reach*reach*0.46+0.25*sin(Float(k)*2.7+a),0)
                    let elbow = start+(tip-start)*0.5+V3(0,0.28,0)
                    branch.limb(start,elbow,0.042,0.028,sides:4)
                    branch.limb(elbow,tip,0.028,0.009,sides:4)
                    for i in 0..<86 {
                        let t = Float(i)*2.4+b, r = sqrt(Float(i)/86)*(0.88+0.2*sin(t*3))
                        let seed = Float(i)+Float(k)*5.1+Float(j)*3.7
                        let q = tip+V3(r*cos(t),0.4*(1-r*r)-0.2+0.36*sin(seed*2.9),r*sin(t))
                        let round = simd_normalize(V3(q.x*0.35+cos(t)*r*0.5,0.9,q.z*0.35+sin(t)*r*0.5))
                        leaf(q,round,seed,0.15+0.025*sin(seed*1.3),(i+k)%5<2 ? 1 : 0)
                    }
                }
            }
        }
        let light = variant>1
        return [(branch,pbr(light ? rgb(0.35,0.30,0.25) : rgb(0.31,0.24,0.17),roughness:0.95,metalness:0)),
                (leaves[0],pbr(light ? rgb(0.35,0.48,0.17) : rgb(0.20,0.34,0.13),roughness:1,metalness:0)),
                (leaves[1],pbr(light ? rgb(0.49,0.60,0.24) : rgb(0.30,0.45,0.17),roughness:1,metalness:0))]
    }

    private static func treeNodes(_ trees: [P2],scale:CGFloat = 1,offset:(from:Int,count:Int)? = nil,place:[(base:V3,scale:Float,round:Bool)]? = nil) -> SCNNode {
        func tree(_ variant:Int) -> SCNNode {
            let root = SCNNode()
            root.name = "Tree " + String(variant)
            for (mesh,material) in treeMeshes(variant) {
                material.isDoubleSided = true
                let geometry = mesh.geometry()
                geometry.materials = [material]
                root.addChildNode(SCNNode(geometry:geometry))
            }
            return root
        }
        let templates = (0..<(place==nil ? 2 : 4)).map(tree)
        let group = SCNNode()
        for (index, t) in trees.enumerated() {
            let i = index + (offset.map { index >= $0.from ? $0.count : 0 } ?? 0)
            let node = templates[place.map { ($0[index].round ? 0 : 2)+i%2 } ?? i%2].clone()
            node.eulerAngles.y = CGFloat(i)*2.4
            let s = scale*(0.8 + CGFloat((i * 37) % 10) / 20)
            let besideShelter = abs(t.x-29.4)<0.01 && (-438 ... -358).contains(t.y)
            let spread = besideShelter ? min(s,0.68) : s
            node.scale = SCNVector3(spread, s, spread)
            node.position = SCNVector3(t.x, 0, t.y)
            if let p = place?[index] {
                let size = CGFloat(p.scale)
                node.scale = SCNVector3(size,size*0.94,size)
                node.position.y = CGFloat(p.base.y)
            }
            group.addChildNode(node)
        }
        return group
    }
}

extension SceneBuilder {
    // Facade rhythms are read from the Commons views of 1 January 2019 and
    // the park operator's promenade photographs. Colours are estimates.
    static func skylineShader(_ mat:Mat) -> String {
        let finish:String
        switch mat {
        case .frontierFacade:
            finish = """
            float centre = p.z < -268.0 ? -309.0 : -224.0;
            float core = 1.0-smoothstep(4.6,5.0,abs(n.x)>0.7 ? abs(p.z-centre) : abs(p.x+71.4));
            float2 cell = float2(along/1.6,(p.y-1.2)/4.15);
            float2 blur = clamp(fwidth(cell),float2(0.002),float2(0.5));
            float row = fract(cell.y), sky = smoothstep(18.0,110.0,p.y);
            float3 glass = mix(float3(0.10,0.25,0.36),float3(0.27,0.47,0.60),sky);
            float mullion = (1.0-smoothstep(0.03,0.03+blur.x,0.5-abs(fract(cell.x)-0.5)))*(1.0-0.8*smoothstep(0.1,0.4,blur.x));
            glass *= 1.0-0.22*mullion;
            float3 white = float3(0.80,0.84,0.86);
            if (p.z < -268.0) {
                float band = smoothstep(0.0,blur.y,row)*(1.0-smoothstep(0.46-blur.y,0.46+blur.y,row));
                band = max(band,smoothstep(108.5,109.0,p.y));
                float seam = 0.88+0.12*smoothstep(0.02,0.05,abs(fract(along/2.4)-0.5));
                finish = mix(glass,white*mix(1.0,seam,core),max(band,core));
            } else {
                float edge = 0.5-abs(fract(cell.y*2.0)-0.5);
                float line = (1.0-smoothstep(0.07,0.07+2.0*blur.y,edge))*mix(1.0,0.42,smoothstep(0.1,0.5,blur.y));
                finish = mix(glass*1.12,white,0.72*line);
                finish = mix(finish,glass*0.42+0.1*line,core);
            }
            """
        case .twinOffice:
            finish = """
            bool annex = p.z > -480.0;
            float2 cell = annex ? float2(along/3.3,(p.y-2.4)/3.35) : float2(along/2.4,(p.y-2.4)/4.05);
            float2 uv = abs(fract(cell)-0.5), aa = clamp(fwidth(cell)*0.5,float2(0.004),float2(0.3));
            float2 limit = annex ? float2(0.42,0.24) : float2(0.24,0.16);
            float2 inset = 1.0-smoothstep(limit-aa,limit+aa,uv);
            float pane = inset.x*inset.y;
            if (!annex) pane *= 0.62;
            pane = max(pane,annex ? 0.0 : inset.x*step(92.2,p.y)*(1.0-step(94.2,p.y)));
            float3 stone = annex ? float3(0.67,0.63,0.57) : float3(0.77,0.80,0.80);
            float joint = max(smoothstep(0.47-aa.x,0.5,uv.x),smoothstep(0.47-aa.y,0.5,uv.y));
            finish = mix(stone*(1.0-0.13*joint),float3(0.15,0.19,0.22),pane);
            """
        case .skylineOffice:
            finish = """
            float2 cell = float2(along/1.8,(p.y-1.0)/4.3);
            float blur = clamp(fwidth(cell.y),0.003,0.5);
            float row = fract(cell.y);
            float band = (1.0-smoothstep(0.30-blur,0.30+blur,row))*(abs(n.z)>0.6 ? 0.85 : 0.35);
            finish = mix(float3(0.10,0.13,0.17),float3(0.46,0.48,0.49),band);
            """
        default:
            finish = """
            float2 cell = float2(along/3.4,(p.y-2.2)/3.3);
            float2 uv = abs(fract(cell)-0.5), aa = clamp(fwidth(cell)*0.5,float2(0.004),float2(0.3));
            float2 inset = 1.0-smoothstep(float2(0.31,0.27)-aa,float2(0.31,0.27)+aa,uv);
            float3 pale = float3(0.70,0.70,0.67);
            float3 stone = \(mat == .skylineBrick ? "mix(pale,float3(0.27,0.13,0.125),smoothstep(3.4,3.8,abs(abs(n.x)>0.7 ? p.z+738.5 : min(abs(p.x+1046.0),abs(p.x+983.0)))))" : "pale");
            finish = mix(stone,float3(0.17,0.20,0.23),0.8*inset.x*inset.y);
            """
        }
        return """
        #pragma body
        float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
        float3 n = normalize((scn_frame.inverseViewTransform*float4(_surface.normal,0.0)).xyz);
        float along = dot(p.xz,float2(n.z,-n.x));
        float3 finish;
        \(finish)
        _surface.diffuse.rgb = finish;
        _surface.emission.rgb += 0.24*finish;
        """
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
