import AppKit
import SceneKit

extension SceneBuilder {
    static func configureArcadeGlass(_ m: SCNMaterial) {
        // Closed wall prisms already have inward and outward faces. Rendering
        // back faces too would double the reflection and cloud the interior.
        m.name = "Galleria storefront glass"
        m.lightingModel = .physicallyBased
        m.roughness.contents = 0.31
        m.metalness.contents = 0.06
        m.diffuse.contents = NSColor(srgbRed:0.16,green:0.22,blue:0.26,alpha:0.32)
        m.isDoubleSided = false
        m.writesToDepthBuffer = false
        m.blendMode = .alpha
        let first = 391 + (Float(259.4)-391)*EastGalleriaGrid.scale
        // Match the slab edges in buildEast and the recessed light rows in
        // galleryArcade. The service crossings between spans have no guard.
        func tables(_ side: Float) -> String {
            EastGalleriaGrid.arcades(side).map { a,b in
                let left = 391 + (a-391)*EastGalleriaGrid.scale
                let right = 391 + (b-391)*EastGalleriaGrid.scale
                let count = Int(((b-a)/2.195).rounded())
                let firstEdge = side < 0 && a == 273 ? Float(278) : a
                let railStart = 391 + (firstEdge-391)*EastGalleriaGrid.scale
                let screens = max(1,Int((right-railStart)/3.1))
                return """
                if (railHit.x >= \(railStart) && railHit.x < \(right)) {
                    guardPitch = \((right-railStart)/Float(screens));
                    guardStart = \(railStart);
                }
                if (lampX >= \(left) && lampX < \(right)) {
                    lampPitch = \((right-left)/Float(count));
                    lampStart = \(left);
                }
                """
            }.joined(separator:"\n")
        }
        m.shaderModifiers = [.surface: """
        #pragma transparent
        #pragma arguments
        float arcadeReflection;
        float arcadeFixtures;
        #pragma body
        float3 p = (scn_frame.inverseViewTransform*float4(_surface.position,1.0)).xyz;
        float3 eye = scn_frame.inverseViewTransform[3].xyz;
        float3 incident = normalize(p-eye);
        float side = p.z>0.0 ? 1.0 : -1.0;
        // Work in reflected distance along Z, measured from the storefront.
        float2 slope = incident.xy/max(0.025,abs(incident.z));
        float nearRow = side>0.0 ? 8.2 : -15.3;
        float nearDepth = abs(p.z-nearRow);
        float2 nearHit = p.xy+nearDepth*slope;
        float2 farHit = p.xy+(nearDepth+23.5)*slope;
        float2 glassHit = p.xy+(side>0.0 ? p.z+20.72 : 13.12-p.z)*slope;
        float bay = \(EastGalleriaGrid.bay);
        float originX = \(first);
        float nearX = (nearHit.x-originX)/bay;
        float farX = (farHit.x-originX)/bay;
        float nearOffset = abs(nearX-round(nearX))*bay;
        float farOffset = abs(farX-round(farX))*bay;
        float frameX = (glassHit.x-originX)/(bay*0.25);
        float frame = abs(frameX-round(frameX))*bay*0.25;
        float transom = min(abs(glassHit.y-12.16),abs(glassHit.y-18.03));
        float rise = farHit.y-\(EastGalleriaGrid.braceBase);
        float brace = abs(farOffset-clamp(rise/\(EastGalleriaGrid.braceTop-EastGalleriaGrid.braceBase),0.0,1.0)*bay*0.5);
        float span = smoothstep(242.2,244.0,glassHit.x)*(1.0-smoothstep(538.0,540.4,glassHit.x));
        float panes = smoothstep(10.51,10.73,glassHit.y)*span;
        float light = smoothstep(0.01,0.10+fwidth(frame),frame)*smoothstep(0.02,0.13,transom);
        // Beyond the far eave the ray intersects the descending roof pitch.
        float run = nearDepth+(side>0.0 ? 12.0 : 11.5);
        float roofDepth = run+(25.53-p.y-run*slope.y)/max(0.05,6.0/17.2+slope.y);
        float roofX = (p.x+roofDepth*slope.x-originX)/(bay*0.25);
        float rib = abs(roofX-round(roofX))*bay*0.25;
        float roof = smoothstep(19.7,20.1,glassHit.y);
        float fabric = 0.57+0.25*smoothstep(12.2,12.7,roofDepth-run);
        light = mix(light,fabric*smoothstep(0.04,0.18+fwidth(rib),rib),roof);
        float3 image = mix(float3(0.055,0.067,0.078),float3(0.74,0.83,0.88)*light,panes);
        float head = \(EastGalleriaGrid.windowHead);
        float diagonal = (1.0-smoothstep(0.11,0.24+fwidth(brace),brace))
                       *smoothstep(-0.08,0.07,rise)*(1.0-smoothstep(head-0.55,head-0.40,farHit.y));
        float duct = 1.0-smoothstep(0.48,0.62,abs(farHit.y-10.14));
        // Above the beam only the slim rafter seats interrupt the reflected skylight.
        float radius = mix(0.45,0.1025,smoothstep(head-0.05,head+0.05,farHit.y));
        float post = (1.0-smoothstep(radius-0.08,radius+0.07+fwidth(farOffset),farOffset))
                    *(1.0-smoothstep(21.1,21.4,farHit.y));
        float beam = 1.0-smoothstep(0.32,0.41+fwidth(farHit.y),abs(farHit.y-head+0.245));
        image = mix(image,float3(0.10,0.115,0.125),max(max(post,beam),max(duct,diagonal)));
        // Near piers, low ceiling and floor hide the far windows. At an
        // oblique angle the projected pier width increases along the row.
        float distanceToPost = nearOffset*abs(incident.z)/max(0.025,length(incident.xz));
        float pier = 1.0-smoothstep(0.38,0.50+fwidth(distanceToPost),distanceToPost);
        float floorLight = 1.0-smoothstep(5.62,6.08,farHit.y);
        image = mix(image,float3(0.145,0.158,0.16),floorLight);
        // Reflect the near balcony first. Lower panes see a narrow silver
        // cap and the tapering metal screens just outside the glass guard.
        float railDepth = abs(p.z-(side>0.0 ? 7.48 : -15.08));
        float2 railHit = p.xy+railDepth*slope;
        float lampDepth = (9.228-p.y)/max(0.002,slope.y);
        float lampX = p.x+lampDepth*slope.x;
        float guardPitch = 0.0, guardStart = 0.0;
        float lampPitch = 0.0, lampStart = 0.0;
        if (side>0.0) {
            \(tables(1))
        } else {
            \(tables(-1))
        }
        float railAA = clamp(fwidth(railHit.y),0.008,0.25);
        float capDist = abs(railHit.y-6.685);
        float cap = (1.0-smoothstep(0.022,0.043+railAA,capDist))*min(1.0,0.07/railAA);
        float screenH = (railHit.y+0.09*slope.y-5.76)/max(0.2,1.0-0.16*slope.y);
        float screenX = railHit.x+(0.09+0.16*screenH)*slope.x;
        float screenD = abs(fract((screenX-guardStart)/max(guardPitch,0.1))-0.5)*guardPitch;
        float screenAA = clamp(fwidth(screenX),0.01,0.46);
        float edgeD = screenD-(0.11+0.91*screenH);
        // Use the average open area of the perforations below pixel scale.
        float screen = (1.0-smoothstep(-screenAA,screenAA,edgeD))
                     *smoothstep(0.0,railAA,screenH)*(1.0-smoothstep(0.87,0.91+railAA,screenH));
        float guardWeight = step(0.5,guardPitch)*arcadeFixtures;
        image = mix(image,float3(0.21,0.245,0.24),guardWeight*screen*0.64);
        image = mix(image,float3(0.43,0.50,0.51),guardWeight*cap);
        image = mix(image,float3(0.105,0.107,0.101),pier);
        float ceiling = smoothstep(8.82,9.04,nearHit.y);
        image = mix(image,float3(0.027,0.025,0.023),ceiling);
        // Intersect the actual luminous aperture plane. The fittings are
        // in two rows between the louvre return and the shopfront.
        float fullDepth = side>0.0 ? 5.2 : 5.7;
        float rowStep = (fullDepth-0.91)*0.5;
        float row = nearDepth-lampDepth-0.91;
        float lampZ = min(abs(row-0.5*rowStep),abs(row-1.5*rowStep));
        float lampU = abs(fract((lampX-lampStart)/max(0.1,lampPitch))-0.5)*lampPitch;
        float2 lampAA = clamp(0.5*fwidth(float2(lampX,lampDepth)),float2(0.006),float2(0.35));
        float2 opening = 1.0-smoothstep(float2(0.086,0.086)-lampAA,float2(0.086,0.086)+lampAA,float2(lampU,lampZ));
        float lamp = step(0.5,lampPitch)*opening.x*opening.y*min(1.0,0.086/lampAA.x)*min(1.0,0.086/lampAA.y);
        image += float3(0.94,0.75,0.52)*lamp*ceiling*arcadeFixtures;
        float outside = step(0.0,side*incident.z);
        float grazing = pow(1.0-abs(incident.z),3.0);
        float amount = arcadeReflection*outside;
        _surface.diffuse.rgb = float3(0.028,0.04,0.048);
        _surface.emission.rgb += image*amount*0.78;
        _surface.diffuse.a = 0.055+amount*(0.14+0.49*grazing);
        """]
        m.setValue(NSNumber(value:Float(1)),forKey:"arcadeReflection")
        m.setValue(NSNumber(value:Float(1)),forKey:"arcadeFixtures")
    }
}

extension World {
    // The oblique view across the East 4 well shows a low row of foliage
    // above the perforated metal. Fit the trays to the actual bracket runs
    // after buildRailings, on the well side of the glass. Planting outside
    // this bay is not established by the photo.
    func addGalleriaPlanters() {
        let bay = EastGalleriaGrid.north[0]
        let left = 391+(bay.0-391)*EastGalleriaGrid.scale
        let right = 391+(bay.1-391)*EastGalleriaGrid.scale
        let base = World.deck+1.06
        for (center,axis,out) in galleryScreens {
            addGalleriaScreenFittings(center,axis,out)
            guard center.x > left, center.x < right,
                  abs(center.y-7.48)<0.025, out.y < -0.99 else { continue }
            func point(_ u:Float,_ v:Float,_ h:Float) -> V3 {
                let p = center+axis*u+out*v
                return V3(p.x,base+h,p.y)
            }
            func tray(_ half:Float,_ near:Float,_ far:Float,_ bottom:Float,_ top:Float,_ mat:Mat) {
                let a = point(-half,near,bottom), b = point(half,far,top)
                box(min(a.x,b.x),max(a.x,b.x),a.y,b.y,min(a.z,b.z),max(a.z,b.z),mat,solid:false)
            }
            // The upper screen member sits 234 mm outside the glass axis.
            // Recess the trough behind it and keep a thin folded metal lip.
            tray(0.81,0.091,0.195,-0.124,0.005,.pierFrame)
            tray(0.84,0.084,0.235,0.005,0.027,.steel)
            tray(0.806,0.098,0.219,0.027,0.033,.planterSoil)
            for hand:Float in [-1,1] {
                beams.append(Beam(p0:point(hand*0.68,0.068,-0.085),
                                  p1:point(hand*0.68,0.232,-0.085),
                                  width:0.045,height:0.046,mat:.steel))
            }

            // Stagger the crowns in two rows. A pair of tapered leaf faces
            // bends over the lip with the foliage tips below the midrib.
            for j in 0..<32 {
                let phase = center.x*0.67+Float(j)*2.4
                let u = -0.774+Float(j)*0.05
                let v:Float = j.isMultiple(of:2) ? 0.13 : 0.19
                let root = point(u,v,0.031)
                for k in 0..<8 {
                    let angle = phase+Float(k)*2.4
                    let dx = cos(angle), dz = sin(angle)
                    let reach:Float = 0.088+0.027*cos(phase+Float(k))
                    let height:Float = 0.11+0.036*sin(phase*0.25)+0.017*cos(angle*3)
                    let spread = V3(-dz,0,dx)*0.022
                    let lift = V3(0,height,0)
                    let run = V3(dx,0,dz)*reach
                    let bend = root+run*0.55+lift
                    let tip = root+run+lift*0.71
                    let finish: Mat = k%3 == 0 ? .palmShade : .palmSun
                    bridgeFaces.append((root-spread*0.08,bend-spread,bend+spread,root+spread*0.08,finish))
                    bridgeFaces.append((bend-spread,tip,tip+spread*0.12,bend+spread,finish))
                }
            }
        }
    }

    // The view down the aisle at East 2 shows metal stanchions with paired
    // glass clamps and broad feet beside the perforated triangles. Use the
    // bracket's local frame so both galleries have the fixings facing in.
    private func addGalleriaScreenFittings(_ center:P2,_ axis:P2,_ out:P2) {
        func fitting(_ u:Float,_ half:Float,_ inner:Float,_ outer:Float,
                     _ bottom:Float,_ top:Float,_ mat:Mat) {
            let a = center+axis*(u-half)+out*inner
            let b = center+axis*(u+half)+out*outer
            box(min(a.x,b.x),max(a.x,b.x),World.deck+bottom,World.deck+top,
                min(a.y,b.y),max(a.y,b.y),mat,solid:false)
        }
        for hand:Float in [-1,1] {
            let u = hand*0.99
            fitting(u,0.094,-0.205,-0.025,0.059,0.078,.steel)
            fitting(u,0.054,-0.151,-0.043,0.078,0.107,.pierFrame)
            fitting(u,0.029,-0.119,-0.055,0.107,1.018,.rail)
            fitting(u,0.04,-0.117,0.04,1.018,1.055,.steel)
            for y:Float in [0.19,0.85] {
                fitting(u,0.089,-0.082,0.064,y-0.017,y+0.017,.steel)
                for delta:Float in [-0.066,0.066] {
                    fitting(u+delta,0.016,-0.093,-0.082,y-0.016,y+0.016,.pierFrame)
                }
            }
            // Tie the splayed upper corners back to the handrail. Leave
            // room for the planter lip on the East 4 side.
            fitting(hand*0.895,0.025,0.049,0.241,1.036,1.074,.steel)
        }
        fitting(0,0.095,0.033,0.118,0.012,0.162,.pierFrame)
    }
}

extension World {
    // The occupied 2F moving walks sit above two rows of white cladding.
    // In the open-well view the upper band reflects the rail and the darker
    // deck, with a bright fold on top and a shadow between the panel rows.
    func addGalleriaFasciaCaps() {
        addPassageRefinements()
        addGalleriaDuctFittings()
        addGalleriaWalkTrim()
        let d = World.deck
        // Use the transformed endpoints of the backing rails in galleriaRun.
        // The five runs on each side stop at the transverse crossing slabs.
        let runs = prisms.filter { p in
            guard p.mat == .rail, p.pts.count == 4,
                  abs(p.y0-(d-0.18))<0.001, abs(p.y1-(d-0.12))<0.001 else { return false }
            let middle = (p.pts[0]+p.pts[2])*0.5
            return middle.x>270 && middle.x<485 &&
                   (abs(middle.y+7.3)<0.001 || abs(middle.y+0.3)<0.001)
        }
        for backing in runs {
            let a = backing.pts[0], b = backing.pts[2]
            let left = min(a.x,b.x), right = max(a.x,b.x)
            let z = (a.y+b.y)*0.5
            let side: Float = z < -3.8 ? -1 : 1
            func strip(_ inside:Float,_ outside:Float,_ low:Float,_ high:Float,_ material:Mat) {
                let u = z+side*inside, v = z+side*outside
                box(left,right,d+low,d+high,min(u,v),max(u,v),material,solid:false)
            }
            // Vertical folded sheet, top return to the glazing shoe and
            // lower drip edge. Keep the horizontal recess behind the faces.
            strip(0.072,0.102,-0.169,0.029,.bridgeMetal)
            strip(-0.074,0.108,0.029,0.048,.rail)
            strip(0.068,0.111,-0.183,-0.169,.steel)
            strip(0.049,0.076,-0.50,-0.48,.dark)
        }
    }

    // img-east-05.jpg shows a dark line along the feet of the glass
    // and a fine bright lip immediately above the metal skirt. Use the
    // already transformed walk runs so the trim stops at each landing.
    private func addGalleriaWalkTrim() {
        let d = World.deck
        for aisle in prisms.filter({ $0.mat == .galleryAisle }) {
            let a = min(aisle.pts[0].x,aisle.pts[2].x)
            let b = max(aisle.pts[0].x,aisle.pts[2].x)
            for lane:Float in [-6.25,-1.4] {
                addAisleSkirt(a,b,lane)
                for hand:Float in [-1,1] {
                    let center = lane+hand*0.665
                    // The glazing is 36 mm wide inside the 68 mm shoe.
                    // End the gasket at the tangent of each rubber return.
                    for face:Float in [-1,1] {
                        let seal = center+face*0.025
                        box(a+0.23,b-0.23,d+0.277,d+0.291,seal-0.007,seal+0.007,.dark,solid:false)
                        let lip = center+face*0.138
                        box(a+0.02,b-0.02,d+0.193,d+0.21,lip-0.006,lip+0.006,.bridgeMetal,solid:false)
                    }
                }
            }
            // One circular inset near (312,270) in the 632 x 447 photo.
            // Its 8 px width at ~11 m suggests a 200 mm surround. The
            // centre motif is indistinct, so retain only the tonal bands.
            let x:Float = 282
            guard a < x && x < b else { continue }
            let center = P2(x,-3.825)
            let ring = (0..<24).map { i -> P2 in
                let t = Float(i)*Float.pi/12
                return P2(cos(t),sin(t))
            }
            prism(ring.map { center+$0*0.1 },d+0.076,d+0.078,.pierFrame,solid:false)
            prism(ring.map { center+$0*0.077 },d+0.078,d+0.079,.bridgeMetal,solid:false)
        }
    }

    // In img-east-05 the aisle edge has a satin face, bright folded
    // edges and a dark reveal on the slope below the glass. Follow the
    // 63 mm rise of the existing backing sheet in galleriaRun. The
    // reveal width and panel pitch are estimates from the foreground.
    private func addAisleSkirt(_ a:Float,_ b:Float,_ lane:Float) {
        let d = World.deck
        let side:Float = lane < -3.825 ? 1 : -1
        let shoe = lane+side*0.665
        let left = a+0.025, right = b-0.025
        let mid = (left+right)/2
        func fold(_ from:Float,_ to:Float,_ mat:Mat) {
            func point(_ offset:Float) -> V3 {
                let height = 0.217+(0.14-offset)*(0.063/0.107)
                return V3(mid,d+height-0.001,shoe+side*offset)
            }
            beams.append(Beam(p0:point(from),p1:point(to),
                              width:right-left,height:0.005,mat:mat))
        }
        // Leave the polished backing exposed at each edge.
        fold(0.047,0.068,.bridgeMetal)
        fold(0.068,0.081,.dark)
        fold(0.081,0.131,.bridgeMetal)
        // Fit the vertical skins between the existing end caps. The
        // backing frame shows through a narrow joint between sheets.
        let panels = max(1,Int(((right-left)/1.5).rounded()))
        let pitch = (right-left)/Float(panels)
        let z = shoe+side*0.144
        for i in 0..<panels {
            let x = left+Float(i)*pitch
            box(x+0.003,x+pitch-0.003,d+0.076,d+0.205,z-0.005,z+0.005,.steel,solid:false)
        }
    }

    // East 2 crossing photograph, 20220528233357.jpg. A slim rod runs
    // along the lower fold, with cylindrical sleeves on each strap.
    // Fit to the transformed duct runs. Diameters and offsets are estimates.
    private func addGalleriaDuctFittings() {
        let ducts = beams.filter { $0.mat == .galleryDuct }
        let rim = (0..<12).map { i -> V3 in
            let angle = Float(i)*Float.pi/6
            return V3(0,cos(angle),sin(angle))*0.078
        }
        func sleeve(_ center:V3) {
            let half = V3(0.144,0,0)
            beams.append(Beam(p0:center-half,p1:center+half,width:0.156,height:0.156,mat:.staySocket))
            // Tube meshes are open. Close each sleeve around the rod.
            for i in stride(from:0,to:12,by:2) {
                let a = rim[i], b = rim[i+1], c = rim[(i+2)%12]
                let l = center-half, r = center+half
                bridgeFaces.append((l,l+c,l+b,l+a,.pierFrame))
                bridgeFaces.append((r,r+a,r+b,r+c,.pierFrame))
            }
        }
        for side:Float in [-1,1] {
            let run = ducts.filter { $0.p0.z*side > 0 }
            guard let first = run.first, let last = run.last else { continue }
            let offset = V3(0,-first.height*0.26,-side*(first.width/2+0.012))
            beams.append(Beam(p0:first.p0+offset,p1:last.p1+offset,
                              width:0.039,height:0.039,mat:.portalRod))
            // The 85 mm straps start at each beam origin. The last
            // maintenance post and light sit on the end of the final bay.
            for joint in run.map({ $0.p0 }) + [last.p1] {
                let x = joint.x, z = joint.z
                let dx:Float = x == last.p1.x ? 0 : 0.0425
                sleeve(joint+offset+V3(dx,0,0))
                // Folded under-saddle ties back into the concrete beam.
                // Keep the existing 150 x 200 mm luminous face exposed.
                box(x-0.05,x+0.088,9.677,9.734,z,z+side*0.46,.pierFrame,solid:false)
                box(x-0.113,x+0.113,9.648,9.724,z-0.134,z+0.134,.steel,solid:false)
            }
        }
        // Short upward returns on the existing mounting plates beneath
        // the duct. Follow galleryArcade's variable pitch at the end bays.
        let plates = prisms.filter { p in
            guard p.mat == .pierFrame, abs(p.y0-9.31)<0.001, abs(p.y1-9.4)<0.001,
                  p.pts.count == 4 else { return false }
            let q = (p.pts[0]+p.pts[2])*0.5
            return q.x > 260 && q.x < 490 &&
                   (abs(q.y-7.6735)<0.001 || abs(q.y+14.7735)<0.001)
        }
        for p in plates {
            let q = (p.pts[0]+p.pts[2])*0.5
            let dir:Float = q.y > 0 ? -1 : 1
            let tip = q.y+dir*0.127
            box(q.x-0.023,q.x+0.023,9.331,9.375,q.y,tip,.dark,solid:false)
            box(q.x-0.023,q.x+0.023,9.331,9.441,tip,tip+dir*0.042,.dark,solid:false)
        }
    }
}

extension World {
    // The two interior views in official-east-photos.png show diagonal
    // lattice girders across the lower roof, with the four-lamp clusters
    // clear of the bottom chord. Fit a diamond to the existing lower tier
    // of each hall. Section sizes and web pattern are photo estimates.
    func addEastRefinements() {
        let axes: [P2] = [P2(1,0),P2(0,1),P2(-1,0),P2(0,-1)]
        for roof in eastRoofs {
            let center = P2((roof.x0+roof.x1)/2,(roof.z0+roof.z1)/2)
            // Already in world metres after the East block plan transform.
            // Reuse the actual 4.2 m grid, not the nominal venue plan.
            func joint(_ offset:P2, high:Bool) -> V3 {
                let r = max(abs(offset.x),abs(offset.y))/42
                let level:Float = 16.825 + 2.05*(1-r*r)
                return V3(center.x+offset.x,level+(high ? 2.88 : 0),center.y+offset.y)
            }
            func member(_ a:V3,_ b:V3,_ size:Float) {
                beams.append(Beam(p0:a,p1:b,width:size,height:size,mat:.eastSteel))
            }
            for side in axes.indices {
                let start = axes[side], end = axes[(side+1)%4]
                // A chord crosses ten bays from one wall midpoint to the
                // next. Its line |x|+|z|=42 stays between the 9 m light rows.
                for i in 0..<10 {
                    let a = (start*Float(10-i)+end*Float(i))*4.2
                    let b = (start*Float(9-i)+end*Float(i+1))*4.2
                    let lowA = joint(a,high:false), lowB = joint(b,high:false)
                    let highA = joint(a,high:true), highB = joint(b,high:true)
                    member(lowA,lowB,0.248)
                    member(highA,highB,0.206)
                    let foot = (lowA+lowB)*0.5
                    member(highA,foot,0.133)
                    member(foot,highB,0.133)
                }
            }
        }
    }
}

extension World {
    // Both interior photographs in official-east-photos.png show a dark
    // fascia above the paired jets, a narrow line at the feet of the
    // single jets and dark returns against the central sign pier. Follow
    // the registered bank projections and pitches. The fold sizes are
    // estimates from the front elevation of the loading wall.
    func addPassageRefinements() {
        for bank in eastBanks {
            let lip = bank.point(bank.a,11.77)
            let toe = bank.point(bank.a,8)
            let face = bank.facing
            func trim(_ a:Float,_ b:Float,_ datum:V3,_ low:Float,_ high:Float,
                      _ inner:Float,_ outer:Float,_ mat:Mat) {
                registerTrim(origin:P2(0,datum.z),along:P2(1,0),normal:P2(0,face),
                             start:a,end:b,inner:inner,outer:outer,
                             bottom:datum.y+low,top:datum.y+high,mat:mat)
            }

            // Fold the fascia between the two existing metal rails at
            // 11.86 and 12.39 m. Six panels break at the double-jet pitch.
            trim(bank.a,bank.b,lip,0.09,0.62,-0.323,0.013,.dark)
            let pitch = (bank.b-bank.a)/6
            for i in 0..<6 {
                let a = bank.a+Float(i)*pitch
                trim(a+0.014,a+pitch-0.014,lip,0.158,0.556,0.012,0.041,.pierFrame)
            }
            trim(bank.a,bank.b,lip,0.09,0.132,0.013,0.064,.steel)

            // The dark lower return is behind the nozzle boots and
            // bridges the seam between the sloping and vertical linings.
            trim(bank.a,bank.b,toe,-0.189,-0.022,-0.18,0.069,.dark)
            trim(bank.a,bank.b,toe,-0.22,-0.189,-0.18,0.082,.eastSteel)
            // Finish the open ends of the upper liner. Keep the strip
            // lights below the returns and the 16.825 m truss seat clear.
            for edge in [bank.a,bank.b] {
                let inward:Float = edge == bank.a ? 1 : -1
                let other = edge+inward*0.248
                trim(min(edge,other),max(edge,other),toe,4.63,8.81,-0.305,0.025,.eastSteel)
            }
        }
    }
}
