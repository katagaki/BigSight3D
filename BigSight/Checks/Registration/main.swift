import Foundation
import simd

// Read the final geometry, including the East and Tower transforms.
// Reference points in the rotated GSI mosaic are documented in Checks/README.md.
// Keep a common translation for all wings. No rescaling or per-wing fitting.
let world = World(contextData:nil)
let skins = world.frusta.filter { $0.mat == .towerSkin && $0.half1 == 23.5 }
precondition(skins.count == 4)
let tower = skins.reduce(P2.zero) { $0 + P2($1.cx,$1.cz) } / 4
var controls:[(String,P2,P2)] = [("Tower",tower,P2(202,225))]
func sample(_ name:String, _ model:[P2], _ photo:[P2]) {
    precondition(model.count == photo.count)
    for i in photo.indices { controls.append(("\(name) \(i+1)",model[i],photo[i])) }
}
sample("East",world.eastRoofs.map { P2(($0.x0+$0.x1)/2,($0.z0+$0.z1)/2) },
       [P2(479,292),P2(570,292),P2(660,292),P2(524,156),P2(615,156),P2(705,156)])
sample("West bay",world.westBays.map { P2($0.x,$0.z) },
       [P2(271,314),P2(271,359),P2(271,405),P2(226,405),P2(181,405)])
sample("South bay",world.southBays.map { P2($0.cx,$0.cz) },[P2(145,522),P2(145,593)])

let offset = controls.reduce(P2.zero) { $0 + ($1.2 - $1.1) } / Float(controls.count)
var sum:Float = 0
print("roof,model_x_m,model_z_m,image_u,image_v,image_minus_model_x_m,image_minus_model_z_m,distance_m")
for (name,model,photo) in controls {
    let delta = photo-offset-model
    sum += simd_length_squared(delta)
    let fields = [model.x,model.y,photo.x,photo.y,delta.x,delta.y,simd_length(delta)]
    print(([name]+fields.map { String(format:"%.2f",$0) }).joined(separator:","))
}
let rms = sqrt(sum/Float(controls.count))
FileHandle.standardError.write(Data("Translation \(offset), RMS \(rms) m\n".utf8))
