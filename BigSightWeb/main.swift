import SceneKit
import AppKit
import CryptoKit
var mats = [[String:Any]](), signs = [[String:Any]]()
func material(_ m:SCNMaterial, _ name:String) -> [String:Any] {
 let t=m.diffuse.contentsTransform
 var info:[String:Any]=["name":name,"uv":[t.m11,t.m22,t.m41,t.m42],"alpha":m.transparency,"lit":m.lightingModel != .constant]
 if let c=(m.diffuse.contents as? NSColor)?.usingColorSpace(.sRGB) {
 info["rgb"]=[c.redComponent,c.greenComponent,c.blueComponent]
 info["alpha"]=m.transparency*c.alphaComponent
 }
 if let im=m.diffuse.contents as? NSImage {
 let scale=min(1,(name=="sign" ? 384 : 768)/max(im.size.width,im.size.height))
 let sz=NSSize(width:max(1,round(im.size.width*scale)),height:max(1,round(im.size.height*scale)))
 let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(sz.width),pixelsHigh:Int(sz.height),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
 im.draw(in:NSRect(origin:.zero,size:sz))
 NSGraphicsContext.restoreGraphicsState()
 let data=rep.representation(using:.png,properties:[:])!
 let file=SHA256.hash(data:data).prefix(10).map{String(format:"%02x",$0)}.joined()+".png"
 try! data.write(to:URL(fileURLWithPath:"public/data/"+file))
 info["image"]=file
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
 mats.append(material(m,name))
}
_ = NSApplication.shared
let w=World(contextData:try! Data(contentsOf:URL(fileURLWithPath:"snapshot/Resources/context.json")))
let scene=SceneBuilder.makeScene(world:w)
scene.rootNode.enumerateChildNodes { node,_ in
 guard let g=node.geometry as? SCNPlane, let m=g.firstMaterial else {return}
 autoreleasepool {
 var s=material(m,"sign")
 let t=node.worldTransform
 s["matrix"]=[t.m11,t.m12,t.m13,t.m14,t.m21,t.m22,t.m23,t.m24,t.m31,t.m32,t.m33,t.m34,t.m41,t.m42,t.m43,t.m44]
 s["size"]=[g.width,g.height]
 signs.append(s)
 }
}
func pts(_ a:[P2])->[Float]{a.flatMap{[$0.x,$0.y]}}
let stops:[[Any]]=w.teleports.map{[$0.name,$0.pos.x,$0.pos.y,$0.pos.z,$0.yaw,$0.pitch,$0.fly]}
let solids:[[Any]]=w.solids.map{s in
 let ramp:[Float]=s.isRamp ? [s.rampA.x,s.rampA.y,s.rampB.x,s.rampB.y,s.rampYA,s.rampYB,s.conveyor,s.oneWay ? 1:0] : []
 return [s.y0,s.y1,s.hollow ? s.soffitDepth : 0,ramp,pts(s.pts)]
}
let areas:[[Any]]=w.areas.map{[$0.name,$0.floorLabel,pts($0.pts)]}
let result:[String:Any]=["mats":mats,"signs":signs,"stops":stops,"solids":solids,"areas":areas]
try! JSONSerialization.data(withJSONObject:result).write(to:URL(fileURLWithPath:"raw/world.json"))
print(mats.count,signs.count,solids.count,stops.count)
