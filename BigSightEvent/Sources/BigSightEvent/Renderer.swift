import Foundation
import Metal
import simd

private let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Scene { float4x4 viewProjection; float4 eye; float4 right; float4 up; };
struct Vertex { packed_float3 position; packed_float3 normal; float part; };
struct Part { packed_float3 position; float yaw; packed_float3 size; float pitch; uint color; };
struct Figure { packed_float3 position; float yaw; float width; float height; uint tints[4]; };
struct Sign { packed_float3 position; float width; uint color; uint slice; float yaw; };

struct Out {
    float4 position [[position]];
    float3 color;
    float fog;
};

static float3 linear_rgb(uint c) {
    float3 v = float3((c >> 16) & 255, (c >> 8) & 255, c & 255) / 255.0;
    return select(pow((v + 0.055) / 1.055, 2.4), v / 12.92, v <= 0.04045);
}

static Out finish(float3 world, float3 n, float3 albedo, float daylight, constant Scene &scene) {
    const float3 sun = normalize(float3(0.50, 0.56, 0.66));
    float3 ambient = mix(float3(0.42, 0.40, 0.37), float3(0.80, 0.90, 1.05), n.y * 0.5 + 0.5) * mix(0.8, 1.0, daylight);
    float3 direct = float3(1.0, 0.89, 0.75) * 1.05 * saturate(dot(n, sun)) * mix(0.12, 1.0, daylight);
    Out out;
    out.position = scene.viewProjection * float4(world, 1);
    float dusk = (1.0 - scene.eye.w) * daylight;
    ambient *= mix(float3(1.0), float3(0.28, 0.35, 0.53), dusk);
    direct *= (1.0 - 0.94 * dusk) * mix(float3(1.0), float3(1.0, 0.57, 0.28), scene.right.w * daylight);
    out.color = albedo * (ambient + direct);
    float haze = saturate((distance(world, scene.eye.xyz) - 700.0) / 2800.0);
    out.fog = haze * haze * 0.85;
    return out;
}

vertex Out event_part(uint id [[vertex_id]], uint instance [[instance_id]], const device Vertex *vertices [[buffer(0)]],
                      const device Part *parts [[buffer(1)]], constant Scene &scene [[buffer(2)]]) {
    Vertex v = vertices[id];
    Part p = parts[instance];
    float3 size = float3(p.size), at = float3(v.position) * size, n = float3(v.normal) / max(abs(size), 1e-5);
    float s = sin(p.pitch), c = cos(p.pitch);
    at = float3(at.x, c * at.y - s * at.z, s * at.y + c * at.z);
    n = float3(n.x, c * n.y - s * n.z, s * n.y + c * n.z);
    s = sin(p.yaw); c = cos(p.yaw);
    at = float3(c * at.x + s * at.z, at.y, c * at.z - s * at.x);
    n = normalize(float3(c * n.x + s * n.z, n.y, c * n.z - s * n.x));
    return finish(at + float3(p.position), n, linear_rgb(p.color), float(p.color >> 24) / 255.0, scene);
}

// Floor finishes are up to 6 cm thick, so contact shadows move that much closer to the eye without shifting on screen.
vertex Out event_contact(uint id [[vertex_id]], uint instance [[instance_id]], const device Vertex *vertices [[buffer(0)]],
                         const device Part *parts [[buffer(1)]], constant Scene &scene [[buffer(2)]]) {
    Part p = parts[instance];
    float3 at = float3(vertices[id].position) * float3(p.size);
    float s = sin(p.yaw), c = cos(p.yaw);
    float3 world = float3(c * at.x + s * at.z, at.y, c * at.z - s * at.x) + float3(p.position), ray = scene.eye.xyz - world;
    Out out;
    out.position = scene.viewProjection * float4(world + ray * saturate(0.06 / max(ray.y, 0.12)), 1);
    out.color = 0;
    out.fog = length(float3(vertices[id].position)) / 0.45;
    return out;
}

vertex Out event_figure(uint id [[vertex_id]], uint instance [[instance_id]], const device Vertex *vertices [[buffer(0)]],
                        const device Figure *figures [[buffer(1)]], constant Scene &scene [[buffer(2)]]) {
    Vertex v = vertices[id];
    Figure p = figures[instance];
    uint part = uint(v.part);
    // Order: coat, face, hair, legs, backpack.
    uint tint = part < 4 ? p.tints[part] : 0x242833;
    float3 size = float3(p.width, p.height, p.width) * (part == 4 && (p.tints[2] >> 24) == 0 ? 0.0 : 1.0);
    float3 at = float3(v.position) * size, n = float3(v.normal);
    float s = sin(p.yaw), c = cos(p.yaw);
    at = float3(c * at.x + s * at.z, at.y, c * at.z - s * at.x);
    n = float3(c * n.x + s * n.z, n.y, c * n.z - s * n.x);
    return finish(at + float3(p.position), n, linear_rgb(tint), float(p.tints[0] >> 24) / 255.0, scene);
}

fragment float4 event_fragment(Out in [[stage_in]]) {
    return float4(mix(in.color, float3(0.479, 0.604, 0.787), in.fog), 1);
}

fragment float4 event_shadow(Out in [[stage_in]]) {
    return float4(0.008, 0.007, 0.010, 0.42 * (1 - in.fog * in.fog));
}

struct SignOut {
    float4 position [[position]];
    float2 uv;
    float3 color;
    uint slice [[flat]];
};

vertex SignOut event_sign_vertex(uint id [[vertex_id]], uint instance [[instance_id]], const device Sign *signs [[buffer(1)]],
                                 constant Scene &scene [[buffer(2)]]) {
    Sign p = signs[instance];
    float2 q = float2(id & 1, id >> 1);
    float3 right = p.yaw < 9.0 ? float3(cos(p.yaw), 0, -sin(p.yaw)) : scene.right.xyz;
    float3 up = p.yaw < 9.0 ? float3(0, 1, 0) : scene.up.xyz;
    if (p.slice >= 288) up = float3(-sin(p.yaw), 0, -cos(p.yaw));
    float height = p.width * (p.slice >= 256 ? 4.0 : 1.0) / 3.0;
    float3 world = float3(p.position) + right * (q.x - 0.5) * p.width + up * (q.y - 0.5) * height;
    SignOut out;
    out.position = scene.viewProjection * float4(world, 1);
    out.uv = float2(q.x, 1 - q.y);
    out.color = linear_rgb(p.color);
    out.slice = p.slice;
    return out;
}

fragment float4 event_sign_fragment(SignOut in [[stage_in]], texture2d_array<float> text [[texture(0)]], texture2d<float> prints [[texture(1)]]) {
    constexpr sampler smp(filter::linear, mip_filter::linear, max_anisotropy(4));
    if (in.slice >= 256) {
        uint art = in.slice & 31;
        float2 uv = (float2(art % 8, art / 8) + mix(float2(0.012, 0.009), float2(0.988, 0.991), in.uv)) / float2(8, 3);
        return float4(prints.sample(smp, uv, bias(-0.25)).rgb, 1);
    }
    return float4(mix(in.color, float3(0.92), text.sample(smp, in.uv, in.slice).r), 1);
}
"""

private struct Scene {
    var viewProjection: simd_float4x4
    var eye, right, up: SIMD4<Float>
}

private struct Mesh {
    struct Vertex { var x, y, z, nx, ny, nz, part: Float }
    var vertices: [Vertex] = []

    private mutating func add(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ part: Int) { vertices.append(Vertex(x: p.x, y: p.y, z: p.z, nx: n.x, ny: n.y, nz: n.z, part: Float(part))) }

    // Revolves a profile of radius and height, listed from the bottom up.
    mutating func turn(_ profile: [(Float, Float)], _ sides: Int, scale: SIMD3<Float> = SIMD3(1, 1, 1), at: SIMD3<Float> = .zero, part: Int = 0, smooth: Bool = true) {
        let slopes = (1..<profile.count).map { i in simd_normalize(SIMD2(profile[i].1 - profile[i - 1].1, profile[i - 1].0 - profile[i].0)) }
        for i in 1..<profile.count {
            let lower = smooth && i > 1 ? simd_normalize(slopes[i - 1] + slopes[i - 2]) : slopes[i - 1]
            let upper = smooth && i < profile.count - 1 ? simd_normalize(slopes[i - 1] + slopes[i]) : slopes[i - 1]
            for k in 0..<sides {
                func corner(_ ring: Int, _ n: SIMD2<Float>, _ side: Int) -> (SIMD3<Float>, SIMD3<Float>) {
                    let a = Float(side) / Float(sides) * 2 * .pi, s = sin(a), c = cos(a)
                    return (SIMD3(profile[ring].0 * s, profile[ring].1, profile[ring].0 * c) * scale + at, simd_normalize(SIMD3(n.x * s, n.y, n.x * c) / scale))
                }
                let a = corner(i - 1, lower, k), b = corner(i - 1, lower, k + 1), c = corner(i, upper, k + 1), d = corner(i, upper, k)
                if profile[i - 1].0 > 0 { for v in [a, b, c] { add(v.0, v.1, part) } }
                if profile[i].0 > 0 { for v in [a, c, d] { add(v.0, v.1, part) } }
            }
        }
    }

    static let limb: Mesh = {
        var m = Mesh()
        m.turn([(0, -0.5), (0.34, -0.49), (0.44, -0.39), (0.5, 0.24), (0.46, 0.4), (0.32, 0.48), (0, 0.5)], 10)
        return m
    }()
    static let post: Mesh = {
        var m = Mesh()
        m.turn([(0.5, -0.5), (0.44, 0.5), (0, 0.5)], 6, smooth: false)
        return m
    }()
    static let cone: Mesh = {
        var m = Mesh()
        m.turn([(0.17, 0.04), (0.03, 0.72), (0, 0.72)], 8, smooth: false)
        return m
    }()
    static let disc: Mesh = {
        var m = Mesh()
        m.turn([(0.45, 0), (0, 0)], 12, smooth: false)
        return m
    }()
    static let box: Mesh = {
        var m = Mesh()
        for axis in 0..<3 {
            for sign in [-1, 1] as [Float] {
                var n = SIMD3<Float>.zero, u = SIMD3<Float>.zero, v = SIMD3<Float>.zero
                n[axis] = sign
                u[(axis + 1) % 3] = 0.5
                v[(axis + 2) % 3] = 0.5 * sign
                for (a, b) in [(-1, -1), (1, -1), (1, 1), (-1, -1), (1, 1), (-1, 1)] as [(Float, Float)] { m.add(n * 0.5 + u * a + v * b, n, 0) }
            }
        }
        return m
    }()

    // A person seen from far away: coat, face, hair, legs and backpack.
    static func figure(ground: Bool, simple: Bool) -> Mesh {
        var m = Mesh()
        func block(_ w: Float, _ h: Float, _ d: Float, _ y: Float, _ z: Float = 0, _ x: Float = 0, part: Int, cap: Bool = true) {
            m.turn([(0.5, -0.5), (0.44, 0.5)] + (cap ? [(0, 0.5)] : []), simple ? 4 : 5, scale: SIMD3(w, h, d), at: SIMD3(x, y, z), part: part, smooth: false)
        }
        if ground {
            block(0.52, 0.71, 0.37, 0.46, part: 0)
            if !simple { block(0.22, 0.26, 0.23, 0.91, 0.05, part: 1, cap: false) }
            block(0.24, simple ? 0.3 : 0.18, 0.25, simple ? 0.93 : 0.99, 0.02, part: 2)
            block(0.4, 0.44, 0.42, 0.24, 0.27, part: 3)
            if !simple { block(0.35, 0.42, 0.2, 0.22, -0.31, part: 4) }
        } else {
            block(0.52, 0.71, 0.37, 1.09, part: 0)
            block(0.22, 0.26, 0.23, 1.54, 0.02, part: 1, cap: false)
            block(0.24, 0.18, 0.25, 1.62, -0.01, part: 2)
            if simple { block(0.34, 0.85, 0.19, 0.43, part: 3, cap: false) } else { for x in [-0.1, 0.1] as [Float] { block(0.164, 0.85, 0.19, 0.43, 0, x, part: 3, cap: false) } }
            block(0.35, 0.47, 0.21, 1.1, -0.22, part: 4)
        }
        return m
    }
}

// The people and furniture of one moment, ready to draw.
public final class EventSnapshot: @unchecked Sendable {
    struct Batch {
        var buffer: MTLBuffer
        var count: Int
        init?<T>(_ list: [T], _ device: MTLDevice) {
            guard !list.isEmpty, let buffer = list.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else { return nil }
            self.buffer = buffer
            count = list.count
        }
    }
    struct Layer {
        var soft, hard, far, shadows, cones, signs: Batch?
        var figures: [Batch?]
        init(_ p: Painter, _ device: MTLDevice) {
            soft = Batch(p.soft, device)
            hard = Batch(p.hard, device)
            far = Batch(p.far, device)
            shadows = Batch(p.shadows, device)
            cones = Batch(p.cones, device)
            signs = Batch(p.signs, device)
            figures = p.figures.map { Batch($0, device) }
        }
    }
    let layers: [Layer]
    let atlas: SignAtlas

    let daylight: EventDaylight

    init(_ layers: [Layer], _ atlas: SignAtlas, _ daylight: EventDaylight) {
        self.daylight = daylight
        self.layers = layers
        self.atlas = atlas
    }
}

// Draws a snapshot into a render pass that already holds the venue.
public final class EventRenderer {
    public struct View {
        public var viewProjection: simd_float4x4
        public var eye, right, up: SIMD3<Float>
        public init(viewProjection: simd_float4x4, eye: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>) {
            self.viewProjection = viewProjection
            self.eye = eye
            self.right = right
            self.up = up
        }
    }
    private struct Shape { var buffer: MTLBuffer; var count: Int }

    private let parts, figures, shadows, signs: MTLRenderPipelineState
    private let write, read: MTLDepthStencilState
    private let limb, post, box, disc, cone: Shape
    private let people: [Shape]

    public init(device: MTLDevice, colorFormat: MTLPixelFormat, depthFormat: MTLPixelFormat, stencilFormat: MTLPixelFormat = .invalid, sampleCount: Int, reversedDepth: Bool = true) throws {
        let library = try device.makeLibrary(source: shaderSource, options: nil)
        func pipeline(_ vertex: String, _ fragment: String, blend: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = library.makeFunction(name: fragment)
            d.rasterSampleCount = sampleCount
            d.depthAttachmentPixelFormat = depthFormat
            d.stencilAttachmentPixelFormat = stencilFormat
            let c = d.colorAttachments[0]!
            c.pixelFormat = colorFormat
            c.isBlendingEnabled = blend
            c.sourceRGBBlendFactor = .sourceAlpha
            c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .zero
            c.destinationAlphaBlendFactor = .one
            return try device.makeRenderPipelineState(descriptor: d)
        }
        parts = try pipeline("event_part", "event_fragment")
        figures = try pipeline("event_figure", "event_fragment")
        shadows = try pipeline("event_contact", "event_shadow", blend: true)
        signs = try pipeline("event_sign_vertex", "event_sign_fragment")
        func depth(_ writes: Bool) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = reversedDepth ? .greaterEqual : .lessEqual
            d.isDepthWriteEnabled = writes
            return device.makeDepthStencilState(descriptor: d)!
        }
        write = depth(true)
        read = depth(false)
        func shape(_ m: Mesh) -> Shape {
            Shape(buffer: device.makeBuffer(bytes: m.vertices, length: MemoryLayout<Mesh.Vertex>.stride * m.vertices.count, options: .storageModeShared)!, count: m.vertices.count)
        }
        limb = shape(.limb)
        post = shape(.post)
        box = shape(.box)
        disc = shape(.disc)
        cone = shape(.cone)
        people = [(false, false), (true, false), (false, true), (true, true)].map { shape(.figure(ground: $0.0, simple: $0.1)) }
    }

    public func draw(_ snapshot: EventSnapshot, view: View, in encoder: MTLRenderCommandEncoder) {
        var scene = Scene(viewProjection: view.viewProjection, eye: SIMD4(view.eye, snapshot.daylight.light),
                          right: SIMD4(view.right, snapshot.daylight.warmth), up: SIMD4(view.up, 0))
        encoder.setVertexBytes(&scene, length: MemoryLayout<Scene>.stride, index: 2)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(.back)
        encoder.setDepthStencilState(write)
        func draw(_ batch: EventSnapshot.Batch?, _ shape: Shape) {
            guard let batch else { return }
            encoder.setVertexBuffer(shape.buffer, offset: 0, index: 0)
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: shape.count, instanceCount: batch.count)
        }
        encoder.setRenderPipelineState(parts)
        for l in snapshot.layers {
            draw(l.soft, limb)
            draw(l.hard, box)
            draw(l.far, post)
            draw(l.cones, cone)
        }
        encoder.setRenderPipelineState(figures)
        for l in snapshot.layers { for (batch, shape) in zip(l.figures, people) { draw(batch, shape) } }
        encoder.setRenderPipelineState(signs)
        encoder.setFragmentTexture(snapshot.atlas.texture, index: 0)
        encoder.setFragmentTexture(snapshot.atlas.prints, index: 1)
        encoder.setCullMode(.none)
        for l in snapshot.layers {
            guard let batch = l.signs else { continue }
            encoder.setVertexBuffer(batch.buffer, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: batch.count)
        }
        encoder.setRenderPipelineState(shadows)
        encoder.setDepthStencilState(read)
        for l in snapshot.layers { draw(l.shadows, disc) }
    }
}
