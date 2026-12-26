import SceneKit
import AppKit
import CryptoKit
var mats = [[String:Any]](), signs = [[String:Any]]()
var imageCache = [String: String]()
let texDir = "raw/tex"
try? FileManager.default.createDirectory(atPath: texDir, withIntermediateDirectories: true)
func texture(_ im:NSImage, limit:CGFloat) -> String {
  let key="\(ObjectIdentifier(im).hashValue)|\(Int(limit))"
  if let cached=imageCache[key] { return cached }
  let scale=min(1,limit/max(im.size.width,im.size.height))
  let sz=NSSize(width:max(1,round(im.size.width*scale)),height:max(1,round(im.size.height*scale)))
  let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(sz.width),pixelsHigh:Int(sz.height),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
  im.draw(in:NSRect(origin:.zero,size:sz))
  NSGraphicsContext.restoreGraphicsState()
  let data=rep.representation(using:.png,properties:[:])!
  let hash=SHA256.hash(data:data).prefix(10).map{String(format:"%02x",$0)}.joined()
  let pngPath=texDir+"/"+hash+".png"
  if !FileManager.default.fileExists(atPath:pngPath) {
   try! data.write(to:URL(fileURLWithPath:pngPath))
  }
  let file=hash+".webp"
  imageCache[key]=file
  return file
}
func material(_ m:SCNMaterial, _ name:String, limit:CGFloat = 768) -> [String:Any] {
 let t=m.diffuse.contentsTransform
 var info:[String:Any]=["name":name,"uv":[t.m11,t.m22,t.m41,t.m42],"alpha":m.transparency,"lit":m.lightingModel != .constant]
 if let c=(m.diffuse.contents as? NSColor)?.usingColorSpace(.sRGB) {
 info["rgb"]=[c.redComponent,c.greenComponent,c.blueComponent]
 info["alpha"]=m.transparency*c.alphaComponent
 }
 if let im=m.diffuse.contents as? NSImage {
  info["image"]=texture(im,limit:limit)
 }
 if let mask=m.multiply.contents as? NSImage {
  let u=m.multiply.contentsTransform
  info["multiply"]=texture(mask,limit:2048)
  info["multiplyUV"]=[u.m11,u.m12,u.m21,u.m22,u.m41,u.m42]
  info["multiplyClamp"]=m.multiply.wrapS != .repeat && m.multiply.wrapT != .repeat
 }
 if let mat=Mat.allCases.first(where:{ String(describing:$0)==name }),let polish=SceneBuilder.townFinish[mat] { info["town"]=polish }
 if name=="cityGlass" || name=="cityConcrete" { info["facade"]=SceneBuilder.streetFacade(name=="cityGlass") }
 if m.lightingModel != .constant {
  info["metalness"]=(m.metalness.contents as? NSNumber)?.doubleValue ?? 0
  info["roughness"]=(m.roughness.contents as? NSNumber)?.doubleValue ?? 0.6
  if let c=(m.emission.contents as? NSColor)?.usingColorSpace(.sRGB) {
   info["emission"]=[c.redComponent,c.greenComponent,c.blueComponent]
  } else if let im=m.emission.contents as? NSImage, im === (m.diffuse.contents as? NSImage) {
   info["glow"]=true
  }
  if m.emission.intensity != 1 { info["emissionIntensity"]=m.emission.intensity }
 }
 return info
}
func mesh(_ b:MeshBuilder,_ m:SCNMaterial,_ name:String) {
 var data=Data()
 func put<T>(_ a:[T]) { a.withUnsafeBytes { data.append(contentsOf:$0) } }
 put([UInt32(b.positions.count)])
 let p=b.positions.flatMap{[Float($0.x),Float($0.y),Float($0.z)]}
 put(p)
 put(b.normals.flatMap{[Float($0.x),Float($0.y),Float($0.z)]})
 put(b.uvs.flatMap{[Float($0.x),Float($0.y)]})
 put(b.indices)
 try! data.write(to:URL(fileURLWithPath:"raw/\(mats.count)"))
 mats.append(material(m,name,limit:["stationPavers","stationApron"].contains(name) ? 1472 : (name=="rinkaiQueue1" || name=="rinkaiQueue2" ? 1440 : 768)))
}
_ = NSApplication.shared
let w=World(contextData:try! Data(contentsOf:URL(fileURLWithPath:"snapshot/Resources/context.json")))
let scene=SceneBuilder.makeScene(world:w,instanceEvergreens:true)
var promenadeTrees = Array(repeating:[[Float]](),count:8)
scene.rootNode.enumerateChildNodes { node,_ in
 if let name=node.name, name.hasPrefix("Tree "),let variant=Int(name.dropFirst(5)),
    variant>=4 || ((-520 ... -275).contains(node.position.z) && abs(node.position.x)<43)
     || ((-430 ... -339).contains(node.position.z) && (-545 ... -36).contains(node.position.x)) {
  let t=node.simdWorldTransform
  promenadeTrees[variant].append([t.columns.0,t.columns.1,t.columns.2,t.columns.3].flatMap { [$0.x,$0.y,$0.z,$0.w] })
 }
 guard let g=node.geometry as? SCNPlane, let m=g.firstMaterial else {return}
 autoreleasepool {
 let t=node.worldTransform
 let u11 = (-205 ... -146).contains(t.m43) && (-213 ... -120).contains(t.m41)
 let station = (-570 ... -514).contains(t.m43) && (-13 ... 194).contains(t.m41)
 let promenade = (-374 ... -342).contains(t.m43) && (31 ... 38).contains(t.m41)
 var s=material(m,"sign",limit:station ? 4096 : (u11 ? 2340 : (promenade ? 1536 : 384)))
 s["matrix"]=[t.m11,t.m12,t.m13,t.m14,t.m21,t.m22,t.m23,t.m24,t.m31,t.m32,t.m33,t.m34,t.m41,t.m42,t.m43,t.m44]
 if m.name == "Rinkai operator mark" { s["blend"]=true }
 s["size"]=[g.width,g.height]
 signs.append(s)
 }
}
for variant in promenadeTrees.indices {
 for (builder,surface) in SceneBuilder.treeMeshes(variant) {
  mesh(builder,surface,variant>=4 ? "districtTree" : "promenadeTree")
  mats[mats.count-1]["variant"]=variant
 }
}
func pts(_ a:[P2])->[Float]{a.flatMap{[$0.x,$0.y]}}
let stops:[[Any]]=w.teleports.map{[$0.name,$0.pos.x,$0.pos.y,$0.pos.z,$0.yaw,$0.pitch,$0.fly]}
let solids:[[Any]]=w.solids.map{s in
 let ramp:[Float]=s.isRamp ? [s.rampA.x,s.rampA.y,s.rampB.x,s.rampB.y,s.rampYA,s.rampYB,s.conveyor,s.oneWay ? 1:0] : []
 return [s.y0,s.y1,s.hollow ? s.soffitDepth : 0,ramp,pts(s.pts)]
}
let areas:[[Any]]=w.areas.map{[$0.name,$0.floorLabel,pts($0.pts)]}
func liftParts(_ name:String) -> [[String:Any]] {
 guard let node=scene.rootNode.childNode(withName:name,recursively:false) else { fatalError("Missing "+name) }
 func parts(_ n:SCNNode) -> [[String:Any]] {
  var result=n.childNodes.flatMap(parts)
  if let box=n.geometry as? SCNBox, let m=box.firstMaterial {
   let t=n.worldTransform
   var part=material(m,"lift")
   part["matrix"]=[t.m11,t.m12,t.m13,t.m14,t.m21,t.m22,t.m23,t.m24,t.m31,t.m32,t.m33,t.m34,t.m41,t.m42,t.m43,t.m44]
   part["size"]=[box.width,box.height,box.length]
   result.append(part)
  }
  return result
 }
 return parts(node)
}
let lifts:[[String:Any]] = w.elevators.enumerated().compactMap { i,e in
 guard e.rinkai || e.yagura || e.u11 || e.center == P2(-46.1,-117.8) else { return nil }
 let name="elevator-\(i)"
 return ["doorHeight":e.compactDoors ? 2.13 : 3.0,"center":[e.center.x,e.center.y],"half":e.half,"stops":e.stops,"car":e.car,"barriers":e.barriers,
         "cabin":liftParts(name),"doors":e.stops.indices.map { liftParts(name+"-door-"+String($0)) }]
}
let flapMaterials = SceneBuilder.flapMaterials()
let flapSize = RinkaiPlan.flapSize
let flaps:[String:Any] = [
 "size":[flapSize.x,flapSize.y,flapSize.z],"hinge":RinkaiPlan.hinge,
 "faces":flapMaterials.faces.map { material($0,"flapFace") },"edge":material(flapMaterials.edge,"flapEdge"),
 "pairs":RinkaiPlan.flaps.map { lane,side in
    let p=RinkaiPlan.flapCenter(lane,side)
    return [p.x,p.y,p.z,side]
 }
]
let station:[String:Any] = [
 "flaps":flaps,"trees":promenadeTrees,
 "front":RinkaiPlan.front,"exitBGuide":RinkaiPlan.exitBGuide,
 "exits":RinkaiPlan.exits.map { [$0.letter,$0.door.center,$0.door.width] as [Any] },
 "posts":RinkaiPlan.posts,"gateZ":RinkaiPlan.gateZ,"wideGate":RinkaiPlan.wideGate,
 "approach":pts(RinkaiPlan.approach)
]
var env=[String:String]()
if let sky=scene.background.contents as? NSImage { env["sky"]=texture(sky,limit:2048) }
if let probe=scene.lightingEnvironment.contents as? NSImage { env["probe"]=texture(probe,limit:256) }
let result:[String:Any]=["town":SceneBuilder.townLight,"env":env,"station":station,"lifts":lifts,"mats":mats,"signs":signs,"stops":stops,"solids":solids,"areas":areas]
try! JSONSerialization.data(withJSONObject:result).write(to:URL(fileURLWithPath:"raw/world.json"))
print(mats.count,signs.count,solids.count,stops.count)
