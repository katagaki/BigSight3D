import AppKit
import SceneKit
import simd

struct RawMesh {
    var positions: [V3] = []
    var normals: [V3] = []
    var uvs: [P2] = []
    var indices: [UInt32] = []
    var triangles: Int { indices.count / 3 }

    mutating func append(_ other: RawMesh, transform m: simd_float4x4) {
        let base = UInt32(positions.count)
        let linear = simd_float3x3(columns: (V3(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                                             V3(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                                             V3(m.columns.2.x, m.columns.2.y, m.columns.2.z)))
        let determinant = simd_determinant(linear)
        let normalMatrix = abs(determinant) > 1e-12 ? linear.inverse.transpose : linear
        positions.reserveCapacity(positions.count + other.positions.count)
        for p in other.positions {
            let q = m * SIMD4(p.x, p.y, p.z, 1)
            positions.append(V3(q.x, q.y, q.z))
        }
        for n in other.normals {
            let v = normalMatrix * n
            let l = simd_length(v)
            normals.append(l > 1e-9 ? v / l : V3(0, 1, 0))
        }
        uvs += other.uvs
        if determinant < 0 {
            for i in stride(from: 0, to: other.indices.count - 2, by: 3) {
                indices += [base + other.indices[i], base + other.indices[i + 2], base + other.indices[i + 1]]
            }
        } else {
            for i in other.indices { indices.append(base + i) }
        }
    }

    var bounds: (V3, V3) {
        var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
        for p in positions {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        return (lo, hi)
    }
}

struct MovablePart {
    var meshes: [Int: RawMesh]
    var closed: simd_float4x4
    var open: simd_float4x4?
}

struct MovableGroup {
    var name: String
    var kind: PackMovableKind
    var lift: Int?
    var stop: Int?
    var trigger: V3?
    var openWithin: Float?
    var closedBeyond: Float?
    var parts: [MovablePart]
    var bounds: (V3, V3)?
    var period: Float?
}

struct Prototype {
    var meshes: [Int: RawMesh]
    var lo: V3
    var hi: V3
    var instances: [simd_float4x4] = []
}

final class Extractor {
    let world: World
    let root: SCNNode
    let textures: TextureStore
    var materials: [PackMaterial] = []
    private var materialIDs: [PackMaterial: Int] = [:]
    private var materialCache: [String: Int] = [:]
    var shaders: [PackShader] = []
    private var shaderIDs: [PackShader: Int] = [:]
    private var shaderCache: [ObjectIdentifier: Int?] = [:]
    private var geometryCache: [ObjectIdentifier: [(SCNMaterial, RawMesh)]] = [:]
    private var useCount: [ObjectIdentifier: Int] = [:]
    private var prototypeIDs: [String: Int] = [:]
    // Keeps cached geometries and materials alive so identifiers stay unique.
    private var retained: [AnyObject] = []
    private lazy var preparer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)

    var statics: [Int: RawMesh] = [:]
    var layers: [String: [Int: RawMesh]] = [:]
    var layerOrder: [String] = []
    var prototypes: [Prototype] = []
    var movables: [MovableGroup] = []
    var skipped: [String: Int] = [:]
    var shownLayers = Set<String>()
    private var shades: GalleriaShades?
    private var cars: ParkedCars?
    var lettering: Set<Int> = []
    // Plain green materials. Leaf clusters are many small pieces that should stay visible at mid range.
    var foliage: Set<Int> = []
    // Materials of the 6F world clock rows, upper row first.
    var clockMaterials: [(Float, Int)] = []

    init(world: World, scene: SCNScene, textures: TextureStore) {
        self.world = world
        root = scene.rootNode
        self.textures = textures
    }

    private func decode(_ geometry: SCNGeometry) -> [(SCNMaterial, RawMesh)] {
        if let cached = geometryCache[ObjectIdentifier(geometry)] { return cached }
        retained.append(geometry)
        let original = geometry
        var geometry = geometry
        // Extruded text only exposes its mesh through a copy.
        if (geometry.sources(for: .vertex).first?.vectorCount ?? 0) == 0 {
            _ = preparer.prepare(original, shouldAbortBlock: nil)
            if let copy = original.copy() as? SCNGeometry { geometry = copy }
        }
        func vec3s(_ semantic: SCNGeometrySource.Semantic) -> [V3]? {
            guard let source = geometry.sources(for: semantic).first, source.usesFloatComponents else { return nil }
            let count = source.vectorCount, size = source.bytesPerComponent, parts = min(3, source.componentsPerVector)
            let dataOffset = source.dataOffset, stride = source.dataStride
            return source.data.withUnsafeBytes { raw in
                var out = [V3]()
                out.reserveCapacity(count)
                for i in 0..<count {
                    let base = dataOffset + i * stride
                    func load(_ c: Int) -> Float {
                        guard c < parts else { return 0 }
                        let off = base + c * size
                        return size == 8 ? Float(raw.loadUnaligned(fromByteOffset: off, as: Double.self))
                                         : raw.loadUnaligned(fromByteOffset: off, as: Float.self)
                    }
                    out.append(V3(load(0), load(1), load(2)))
                }
                return out
            }
        }
        func vec2s(_ semantic: SCNGeometrySource.Semantic) -> [P2]? {
            guard let source = geometry.sources(for: semantic).first, source.usesFloatComponents else { return nil }
            let count = source.vectorCount, size = source.bytesPerComponent, parts = min(2, source.componentsPerVector)
            let dataOffset = source.dataOffset, stride = source.dataStride
            return source.data.withUnsafeBytes { raw in
                var out = [P2]()
                out.reserveCapacity(count)
                for i in 0..<count {
                    let base = dataOffset + i * stride
                    func load(_ c: Int) -> Float {
                        guard c < parts else { return 0 }
                        let off = base + c * size
                        return size == 8 ? Float(raw.loadUnaligned(fromByteOffset: off, as: Double.self))
                                         : raw.loadUnaligned(fromByteOffset: off, as: Float.self)
                    }
                    out.append(P2(load(0), load(1)))
                }
                return out
            }
        }
        var result: [(SCNMaterial, RawMesh)] = []
        guard var vertices = vec3s(.vertex), !vertices.isEmpty, !original.materials.isEmpty else {
            skipped["empty " + String(describing: type(of: original)), default: 0] += 1
            geometryCache[ObjectIdentifier(original)] = []
            return []
        }
        var normals = vec3s(.normal)
        let uvs = vec2s(.texcoord)
        if type(of: original) != SCNGeometry.self {
            // Built-in shapes report a unit mesh. Fit it to the real bounding box.
            var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
            for v in vertices {
                lo = simd_min(lo, v)
                hi = simd_max(hi, v)
            }
            let box = original.boundingBox
            let wantLo = V3(Float(box.min.x), Float(box.min.y), Float(box.min.z))
            let wantHi = V3(Float(box.max.x), Float(box.max.y), Float(box.max.z))
            var scale = V3(1, 1, 1), offset = V3(0, 0, 0)
            let span = hi - lo, wantSpan = wantHi - wantLo
            if span.x > 1e-6 && wantSpan.x > 1e-6 { scale.x = wantSpan.x / span.x; offset.x = wantLo.x - lo.x * scale.x }
            if span.y > 1e-6 && wantSpan.y > 1e-6 { scale.y = wantSpan.y / span.y; offset.y = wantLo.y - lo.y * scale.y }
            if span.z > 1e-6 && wantSpan.z > 1e-6 { scale.z = wantSpan.z / span.z; offset.z = wantLo.z - lo.z * scale.z }
            for i in vertices.indices { vertices[i] = vertices[i] * scale + offset }
            if normals != nil {
                for i in normals!.indices {
                    let n = normals![i] / scale
                    let l = simd_length(n)
                    normals![i] = l > 1e-9 ? n / l : V3(0, 1, 0)
                }
            }
        }
        for (index, element) in geometry.elements.enumerated() {
            var list: [UInt32] = []
            let width = element.bytesPerIndex
            element.data.withUnsafeBytes { raw in
                func read(_ i: Int) -> UInt32 {
                    switch width {
                    case 1: return UInt32(raw[i])
                    case 2: return UInt32(raw.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self))
                    default: return raw.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self)
                    }
                }
                switch element.primitiveType {
                case .triangles:
                    let n = element.primitiveCount * 3
                    list.reserveCapacity(n)
                    for i in 0..<n { list.append(read(i)) }
                case .triangleStrip:
                    list.reserveCapacity(element.primitiveCount * 3)
                    for i in 0..<element.primitiveCount {
                        let a = read(i), b = read(i + 1), c = read(i + 2)
                        if i % 2 == 0 { list.append(a); list.append(b); list.append(c) }
                        else { list.append(b); list.append(a); list.append(c) }
                    }
                default:
                    skipped["non-triangle element", default: 0] += 1
                }
            }
            guard !list.isEmpty else { continue }
            var mesh = RawMesh()
            var remap = [UInt32](repeating: UInt32.max, count: vertices.count)
            for i in stride(from: 0, to: list.count - 2, by: 3) {
                let i0 = Int(list[i]), i1 = Int(list[i + 1]), i2 = Int(list[i + 2])
                guard i0 < vertices.count && i1 < vertices.count && i2 < vertices.count else { continue }
                let p0 = vertices[i0], p1 = vertices[i1], p2 = vertices[i2]
                let face = simd_cross(p1 - p0, p2 - p0)
                guard simd_length_squared(face) > 1e-12 else { continue }
                if normals == nil {
                    let n = simd_normalize(face)
                    let base = UInt32(mesh.positions.count)
                    mesh.indices.append(base); mesh.indices.append(base + 1); mesh.indices.append(base + 2)
                    mesh.positions.append(p0); mesh.positions.append(p1); mesh.positions.append(p2)
                    mesh.normals.append(n); mesh.normals.append(n); mesh.normals.append(n)
                    mesh.uvs.append(uvs?[i0] ?? .zero)
                    mesh.uvs.append(uvs?[i1] ?? .zero)
                    mesh.uvs.append(uvs?[i2] ?? .zero)
                    continue
                }
                for idx in [i0, i1, i2] {
                    let known = remap[idx]
                    if known != UInt32.max {
                        mesh.indices.append(known)
                        continue
                    }
                    let id = UInt32(mesh.positions.count)
                    remap[idx] = id
                    mesh.indices.append(id)
                    mesh.positions.append(vertices[idx])
                    mesh.normals.append(normals![idx])
                    mesh.uvs.append(uvs?[idx] ?? .zero)
                }
            }
            if !mesh.indices.isEmpty {
                result.append((original.materials[index % original.materials.count], mesh))
            }
        }
        geometryCache[ObjectIdentifier(original)] = result
        return result
    }

    private func number(_ value: Any?, _ fallback: Float) -> Float {
        (value as? NSNumber)?.floatValue ?? fallback
    }

    // Splits a SceneKit shader modifier into file-scope declarations, argument constants and its body.
    private func modifier(_ text: String?, of m: SCNMaterial) -> (declarations: String, arguments: String, body: String) {
        guard let text else { return ("", "", "") }
        var declarations: [String] = [], arguments: [String] = [], body: [String] = []
        let lines = text.components(separatedBy: "\n")
        var section = lines.contains { $0.contains("#pragma body") } ? 0 : 2
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#pragma") {
                if trimmed.contains("arguments") { section = 1 }
                if trimmed.contains("body") { section = 2 }
                continue
            }
            if section == 2 {
                body.append(trimmed)
            } else if section == 1, trimmed.hasSuffix(";"), !trimmed.contains("("), !trimmed.contains("=") {
                let words = trimmed.dropLast().split(separator: " ")
                guard words.count == 2 else { continue }
                let value = (m.value(forKey: String(words[1])) as? NSNumber)?.floatValue ?? 0
                arguments.append("const \(words[0]) \(words[1]) = \(value);")
            } else {
                declarations.append(trimmed)
            }
        }
        return (declarations.joined(separator: "\n"), arguments.joined(separator: "\n"), body.joined(separator: "\n"))
    }

    private func shader(_ m: SCNMaterial) -> Int? {
        if let known = shaderCache[ObjectIdentifier(m)] { return known }
        let surface = modifier(m.shaderModifiers?[.surface], of: m), fragment = modifier(m.shaderModifiers?[.fragment], of: m)
        var id: Int?
        if !surface.body.isEmpty || !fragment.body.isEmpty {
            let arguments = Set((surface.arguments + "\n" + fragment.arguments).split(separator: "\n")).sorted().joined(separator: "\n")
            let packed = PackShader(declarations: [surface.declarations, fragment.declarations].filter { !$0.isEmpty }.joined(separator: "\n"),
                                    arguments: arguments, surface: surface.body, fragment: fragment.body,
                                    usesNode: (surface.body + fragment.body).contains("scn_node"))
            id = shaderIDs[packed] ?? {
                shaders.append(packed)
                shaderIDs[packed] = shaders.count - 1
                return shaders.count - 1
            }()
        }
        shaderCache[ObjectIdentifier(m)] = .some(id)
        return id
    }

    private func material(_ m: SCNMaterial, opacity: Float, order: Int, sign: Bool, belt: [Float]? = nil, text: Bool = false,
                          placed: simd_float4x4? = nil, clock: Int? = nil, shadow: Bool = true) -> Int {
        let shader = shader(m)
        let model: [Float]? = shader.map { shaders[$0].usesNode } == true ? placed.map { t in
            [t.columns.0, t.columns.1, t.columns.2, t.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }
        } : nil
        let key = "\(ObjectIdentifier(m).hashValue)|\(opacity)|\(order)|\(sign)|\(belt != nil)|\(text)|\(model ?? [])|\(clock ?? -1)|\(shadow)"
        if let id = materialCache[key] { return id }
        retained.append(m)
        var color: [Float] = [1, 1, 1, 1]
        var texture: Int?
        var translucentTexture = false, cutout = false
        let tiles = m.diffuse.wrapS == .repeat || m.diffuse.wrapT == .repeat
        // The clock rows are redrawn on the device, so their bake-time image is left out.
        let contents: Any? = clock != nil ? NSColor(srgbRed: 0.035, green: 0.029, blue: 0.035, alpha: 1) : m.diffuse.contents
        if let c = (contents as? NSColor)?.usingColorSpace(.sRGB) {
            color = [Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent), Float(c.alphaComponent)]
        } else if let image = contents as? NSImage {
            (texture, translucentTexture, cutout) = textures.add(image, repeats: tiles && !sign)
        } else if contents != nil, CFGetTypeID(contents as CFTypeRef) == CGImage.typeID {
            let image = NSImage(cgImage: contents as! CGImage, size: .zero)
            (texture, translucentTexture, cutout) = textures.add(image, repeats: tiles && !sign)
        } else if let contents {
            skipped["diffuse " + String(describing: type(of: contents)), default: 0] += 1
            color = [0.6, 0.6, 0.6, 1]
        }
        // Intensity scales linear light, so it is applied there and the result stored as sRGB again.
        func scaled(_ c: Float, _ k: Float) -> Float {
            let l = (c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)) * k
            return l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055
        }
        let intensity = Float(m.diffuse.intensity)
        for i in 0..<3 { color[i] = scaled(color[i], intensity) }
        // SceneKit blends a physically based material only when its colour, texture or shader asks for it.
        let physical = m.lightingModel == .physicallyBased
        let declared = m.shaderModifiers?.values.contains(where: { $0.contains("#pragma transparent") }) == true
        if !physical || declared { color[3] *= Float(m.transparency) }
        var emission: [Float] = [0, 0, 0]
        var glow = false
        if let c = (m.emission.contents as? NSColor)?.usingColorSpace(.sRGB) {
            emission = [Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent)].map { scaled($0, Float(m.emission.intensity)) }
        } else if let glowing = m.emission.contents as? NSImage {
            if glowing === (m.diffuse.contents as? NSImage) {
                glow = true
                emission = [Float](repeating: Float(m.emission.intensity), count: 3)
            } else {
                skipped["emission image apart from diffuse", default: 0] += 1
            }
        } else if let other = m.emission.contents {
            skipped["emission " + String(describing: type(of: other)), default: 0] += 1
        }
        var multiply: Int?
        if let mask = m.multiply.contents as? NSImage {
            multiply = textures.add(mask, repeats: true).0
        } else if let other = m.multiply.contents, !(other is NSColor) {
            skipped["multiply " + String(describing: type(of: other)), default: 0] += 1
        }
        for (label, contents) in [("metalness", m.metalness.contents), ("roughness", m.roughness.contents), ("normal", m.normal.contents),
                                  ("transparent", m.transparent.contents), ("ambientOcclusion", m.ambientOcclusion.contents)] {
            if let contents, !(contents is NSNumber), !(contents is NSColor) { skipped[label + " " + String(describing: type(of: contents)), default: 0] += 1 }
        }
        let t = m.diffuse.contentsTransform
        // The handrail shader divides V by its repeat length and moves it at belt speed.
        let rail = m.shaderModifiers?[.geometry]?.contains("handrailTravel") == true
        let vScale: Float = rail ? 1 / SceneBuilder.handrailRepeat : 1
        let scroll: Float? = rail ? -World.beltSpeed / SceneBuilder.handrailRepeat : nil
        let blend: PackBlend
        if m.blendMode == .add {
            blend = .add
        } else if color[3] < 0.995 || translucentTexture || declared || opacity < 0.995 {
            blend = .alpha
        } else {
            blend = cutout ? .cutout : .opaque
        }
        var packed = PackMaterial(name: text ? "Lettering" : m.name, color: color, texture: texture,
                                  uv: [Float(t.m11), Float(t.m12) * vScale, Float(t.m21), Float(t.m22) * vScale, Float(t.m41), Float(t.m42) * vScale],
                                  clamp: !tiles, lit: m.lightingModel != .constant, blend: blend,
                                  doubleSided: m.isDoubleSided || m.cullMode == .front,
                                  depthWrite: m.writesToDepthBuffer && blend != .add && blend != .alpha,
                                  emission: emission, metalness: number(m.metalness.contents, 0),
                                  roughness: number(m.roughness.contents, blend == .alpha ? 0.2 : 0.6), order: order, scroll: scroll, belt: belt)
        if let clock { packed.name = "World clocks \(clock + 1)" }
        packed.shader = shader
        packed.model = model
        if !shadow || color[3] <= 0 { packed.shadow = false }
        if glow { packed.glow = true }
        if physical { packed.physical = true }
        if opacity < 0.995 { packed.fade = opacity }
        if let shades, shades.surfaces.contains(where: { $0 === m }), let exposed = shades.exposed {
            packed.multiplyHidden = textures.add(exposed, repeats: true).0
            packed.multiplyLayer = shades.name
        }
        if let ground = cars?.grounds.first(where: { $0.surface === m }) {
            packed.multiplyHidden = textures.add(ground.empty, repeats: true).0
            packed.multiplyLayer = ParkedCars.nodeName
        }
        if let multiply {
            let u = m.multiply.contentsTransform
            packed.multiply = multiply
            packed.multiplyUV = [Float(u.m11), Float(u.m12), Float(u.m21), Float(u.m22), Float(u.m41), Float(u.m42)]
            packed.multiplyClamp = m.multiply.wrapS != .repeat && m.multiply.wrapT != .repeat
        }
        let id: Int
        if let known = materialIDs[packed] {
            id = known
        } else {
            id = materials.count
            materials.append(packed)
            materialIDs[packed] = id
        }
        if text { lettering.insert(id) }
        if texture == nil && blend == .opaque && color[1] > color[0] * 1.12 && color[1] > color[2] * 1.4 { foliage.insert(id) }
        materialCache[key] = id
        return id
    }

    // worldTransform applies a pivot on the wrong side, so rebuild pivoted nodes by hand.
    private func world(_ node: SCNNode) -> simd_float4x4 {
        let pivot = node.simdPivot
        guard pivot != matrix_identity_float4x4 else { return node.simdWorldTransform }
        var local = simd_float4x4(node.simdOrientation)
        local.columns.0 *= node.simdScale.x
        local.columns.1 *= node.simdScale.y
        local.columns.2 *= node.simdScale.z
        local.columns.3 = SIMD4(node.simdPosition, 1)
        return (node.parent?.simdWorldTransform ?? matrix_identity_float4x4) * local * simd_inverse(pivot)
    }

    private func count(_ node: SCNNode) {
        if let g = node.geometry { useCount[ObjectIdentifier(g), default: 0] += 1 }
        for child in node.childNodes { count(child) }
    }

    private func meshes(of node: SCNNode, opacity: Float, placed: simd_float4x4? = nil) -> [(Int, RawMesh)] {
        guard let geometry = node.geometry else { return [] }
        let sign = geometry is SCNPlane || geometry is SCNText
        guard node.name == "Moving treads" else {
            let plane = geometry as? SCNPlane
            let clock: Int? = plane.map { abs($0.width - 6.44) < 0.001 && abs($0.height - 0.395) < 0.001 } == true
                ? (node.simdPosition.y > 0 ? 0 : 1) : nil
            let parts = decode(geometry).map {
                (material($0.0, opacity: opacity, order: node.renderingOrder, sign: sign, text: geometry is SCNText,
                          placed: placed, clock: clock, shadow: node.castsShadow), $0.1)
            }
            if clock != nil, let first = parts.first, !clockMaterials.contains(where: { $0.1 == first.0 }) {
                clockMaterials.append((-node.simdPosition.y, first.0))
            }
            return parts
        }
        return decode(geometry).map {
            (material($0.0, opacity: opacity, order: node.renderingOrder, sign: false,
                      belt: [SceneBuilder.treadPitch, World.beltSpeed], shadow: node.castsShadow), $0.1)
        }
    }

    private func flatten(_ node: SCNNode, opacity: Float, into target: inout [Int: RawMesh], instancing: Bool) {
        let alpha = opacity * Float(node.opacity)
        if let geometry = node.geometry {
            let triangles = decode(geometry).reduce(0) { $0 + $1.1.triangles }
            let shared = instancing && useCount[ObjectIdentifier(geometry), default: 0] >= 4 && triangles >= 200
            let parts = meshes(of: node, opacity: alpha, placed: shared ? nil : world(node))
            if shared {
                let key = "\(ObjectIdentifier(geometry).hashValue)|\(alpha)|\(node.renderingOrder)|\(node.castsShadow)"
                let id: Int
                if let known = prototypeIDs[key] {
                    id = known
                } else {
                    id = prototypes.count
                    prototypeIDs[key] = id
                    var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
                    var grouped: [Int: RawMesh] = [:]
                    for (m, mesh) in parts {
                        grouped[m, default: RawMesh()].append(mesh, transform: matrix_identity_float4x4)
                        let b = mesh.bounds
                        lo = simd_min(lo, b.0)
                        hi = simd_max(hi, b.1)
                    }
                    prototypes.append(Prototype(meshes: grouped, lo: lo, hi: hi))
                }
                prototypes[id].instances.append(world(node))
            } else {
                for (m, mesh) in parts { target[m, default: RawMesh()].append(mesh, transform: world(node)) }
            }
        }
        for child in node.childNodes where !child.isHidden { flatten(child, opacity: alpha, into: &target, instancing: instancing) }
    }

    private func geometryNodes(_ node: SCNNode, _ out: inout [SCNNode]) {
        if node.geometry != nil { out.append(node) }
        for child in node.childNodes { geometryNodes(child, &out) }
    }

    private func parts(_ node: SCNNode, reference: simd_float4x4? = nil) -> ([SCNNode], [MovablePart]) {
        var nodes: [SCNNode] = []
        geometryNodes(node, &nodes)
        let parts = nodes.map { n -> MovablePart in
            var grouped: [Int: RawMesh] = [:]
            for (m, mesh) in meshes(of: n, opacity: 1) { grouped[m, default: RawMesh()].append(mesh, transform: matrix_identity_float4x4) }
            return MovablePart(meshes: grouped, closed: n.simdWorldTransform, open: nil)
        }
        return (nodes, parts)
    }

    private func proximity(_ node: SCNNode, name: String, trigger: V3, openWithin: Float, closedBeyond: Float,
                           sync: (V3) -> Void) {
        sync(V3(0, 5000, 0))
        let hidden = node.isHidden
        node.isHidden = false
        var (nodes, list) = parts(node)
        sync(trigger)
        for (i, n) in nodes.enumerated() {
            var open = n.simdWorldTransform
            // A fully raised shutter is hidden natively. Collapse it instead.
            if node.isHidden { open.columns.1 *= 0.001 }
            list[i].open = open
        }
        sync(V3(0, 5000, 0))
        node.isHidden = hidden
        movables.append(MovableGroup(name: name, kind: .proximity, trigger: trigger, openWithin: openWithin,
                                     closedBeyond: closedBeyond, parts: list))
    }

    func run() {
        shades = root.childNodes.first { $0 is GalleriaShades } as? GalleriaShades
        cars = root.childNodes.first { $0 is ParkedCars } as? ParkedCars
        count(root)
        // SceneKit tessellates built-in shapes differently once a renderer exists, and text
        // needs one. Decode every other geometry first so the result does not depend on order.
        root.enumerateHierarchy { node, _ in
            if let geometry = node.geometry, !(geometry is SCNText) { _ = self.decode(geometry) }
        }
        let gates = Set(world.freightGates.map(\.name))
        for node in root.childNodes {
            let name = node.name ?? ""
            if node.light != nil || node.camera != nil { continue }
            if name.hasPrefix("elevator-") {
                let fields = name.split(separator: "-")
                guard let lift = Int(fields[1]) else { continue }
                let (_, list) = parts(node)
                if fields.count == 4, let stop = Int(fields[3]) {
                    movables.append(MovableGroup(name: name, kind: .liftDoor, lift: lift, stop: stop, parts: list))
                } else {
                    movables.append(MovableGroup(name: name, kind: .liftCar, lift: lift, parts: list))
                }
            } else if name == "Plaza LED" {
                var list: [MovablePart] = []
                var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
                for slide in node.childNodes {
                    var part = parts(slide).1[0]
                    part.closed = world(slide)
                    for mesh in part.meshes.values {
                        for p in mesh.positions {
                            let q = part.closed * SIMD4(p, 1)
                            lo = simd_min(lo, V3(q.x, q.y, q.z))
                            hi = simd_max(hi, V3(q.x, q.y, q.z))
                        }
                    }
                    list.append(part)
                }
                movables.append(MovableGroup(name: name, kind: .slide, parts: list, bounds: (lo, hi), period: 15))
            } else if name == "Moving treads" {
                var (_, list) = parts(node)
                list[0].closed = world(node)
                var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
                for mesh in list[0].meshes.values {
                    for (i, p) in mesh.positions.enumerated() {
                        let run = mesh.uvs[i].x, rise = mesh.uvs[i].y
                        let z = min(max(p.z, 0), run)
                        for y in [p.y - abs(rise) / run * 0.4, p.y + abs(rise) / run * 0.4] {
                            let q = list[0].closed * SIMD4(p.x, y, z, 1)
                            lo = simd_min(lo, V3(q.x, q.y, q.z))
                            hi = simd_max(hi, V3(q.x, q.y, q.z))
                        }
                    }
                }
                movables.append(MovableGroup(name: "Treads \(movables.count)", kind: .belt, parts: list, bounds: (lo, hi)))
            } else if ["P3 sliders", "Side entrance sliders", "entrance-pivots", "East personnel doors"].contains(name) {
                for (i, bay) in node.childNodes.enumerated() {
                    let p = bay.simdWorldPosition
                    proximity(bay, name: "\(name) \(i + 1)", trigger: p + V3(0, 1.5, 0), openWithin: 2.4, closedBeyond: 5) { eye in
                        SceneBuilder.syncEntranceDoors(root: self.root, eye: eye)
                        SceneBuilder.syncEastGates(self.world, root: self.root, eye: eye)
                    }
                }
            } else if gates.contains(name), let gate = world.freightGates.first(where: { $0.name == name }) {
                proximity(node, name: name, trigger: V3(gate.center.x, 1.5, gate.center.y), openWithin: 4, closedBeyond: 16) { eye in
                    SceneBuilder.syncEastGates(self.world, root: self.root, eye: eye)
                }
            } else if node === shades || node === cars {
                shownLayers.insert(name)
                layerOrder.append(name)
                var target: [Int: RawMesh] = [:]
                flatten(node, opacity: 1, into: &target, instancing: false)
                layers[name] = target
            } else if node.isHidden {
                let layer = name.isEmpty ? "Hidden \(layers.count + 1)" : name
                if layers[layer] == nil { layerOrder.append(layer) }
                var target = layers[layer] ?? [:]
                node.isHidden = false
                flatten(node, opacity: 1, into: &target, instancing: false)
                node.isHidden = true
                layers[layer] = target
            } else {
                flatten(node, opacity: 1, into: &statics, instancing: true)
            }
        }
        geometryCache.removeAll()
    }
}
