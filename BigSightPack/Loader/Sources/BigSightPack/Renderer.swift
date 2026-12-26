import Foundation
import Metal
import simd

public struct PackCamera: Sendable {
    public var position = SIMD3<Float>(0, 0, 0)
    public var yaw: Float = 0
    public var pitch: Float = 0
    // Vertical field of view in degrees, widened on portrait screens.
    public var fieldOfView: Float = 60
    public init() {}
}

// What a drawing added to the scene needs to line up with it.
public struct PackView: Sendable {
    public var viewProjection = matrix_identity_float4x4
    public var eye = SIMD3<Float>(0, 0, 0), right = SIMD3<Float>(1, 0, 0), up = SIMD3<Float>(0, 1, 0)
}

public struct PackFrameStatistics: Sendable {
    public var drawCalls = 0
    public var triangles = 0
    // Draws into the two live shadow maps: everything near the viewer, and moving parts farther out.
    public var nearShadowDraws = 0
    public var farShadowDraws = 0
}

private let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Frame {
    float4x4 viewProjection;
    float4 eye;
    float4 sun;
    float4 sunColor;
    float4 zenith;
    float4 horizon;
    float4 fog;
    float4 right;
    float4 up;
    float4 forward;
    float4 params;
    float4 shadow0;
    float4 shadow1;
    float4 shadow2;
    float4 shadowInfo;
    float4 shadowSlope;
    float4 light;
    float4x4 view;
    float4x4 inverseView;
    float4x4 live0;
    float4x4 live1;
    float4 liveInfo;
    float4 liveBias;
    float4 daylight;
};

struct Material {
    float4 color;
    float4 emission;
    float4 uvLinear;
    float4 uvOffset;
    float4 surface;
    float4 belt;
    float4x4 model;
    float4 uv2Linear;
    float4 uv2Offset;
};

struct ScnSurface {
    float4 diffuse;
    float4 emission;
    float4 specular;
    float4 multiply;
    float3 position;
    float3 normal;
    float3 view;
    float2 diffuseTexcoord;
    float roughness;
    float metalness;
};

struct ScnFrame {
    float4x4 viewTransform;
    float4x4 inverseViewTransform;
};

struct ScnNode {
    float4x4 modelTransform;
    float4x4 inverseModelTransform;
};

struct ScnOutput {
    float4 color;
};

static float4x4 affine_inverse(float4x4 m) {
    float3 a = m[0].xyz, b = m[1].xyz, c = m[2].xyz;
    float3 r0 = cross(b, c), r1 = cross(c, a), r2 = cross(a, b);
    float scale = 1 / dot(a, r0);
    float3x3 inverse = transpose(float3x3(r0 * scale, r1 * scale, r2 * scale));
    float3 t = -(inverse * m[3].xyz);
    return float4x4(float4(inverse[0], 0), float4(inverse[1], 0), float4(inverse[2], 0), float4(t, 1));
}

struct VertexIn {
    float3 position [[attribute(0)]];
    float4 normal [[attribute(1)]];
    float2 uv [[attribute(2)]];
};

struct VertexOut {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float2 uv;
    float2 uv2;
    uint instance [[flat]];
};

static float3 sky_color(float3 d, constant Frame &frame, texture2d<float> sky, sampler smp, float lod) {
    if (frame.params.y > 0) {
        float2 uv = float2(atan2(d.x, -d.z) * 0.15915494 + 0.75, acos(clamp(d.y, -1.0, 1.0)) * 0.31830989);
        float3 base = sky.sample(smp, uv, level(lod)).rgb;
        if (frame.daylight.x >= 1) return base;
        float toward = max(0.0, dot(d.xz, frame.daylight.zw));
        float dusk = frame.daylight.y * exp(-4.6 * abs(d.y)) * (0.21 + 0.79 * pow(toward, 4.0));
        float3 tint = mix(float3(0.018, 0.034, 0.085), float3(1.0), frame.daylight.x);
        return base * tint + float3(0.8, 0.28, 0.082) * dusk * (0.46 + 0.54 * base.r);
    }
    float3 color = mix(frame.horizon.rgb, frame.zenith.rgb, pow(saturate(d.y * 1.15), 0.55));
    return mix(color, frame.fog.rgb * 0.82, saturate(-d.y * 6));
}

static float3 probe_color(float3 d, constant Frame &frame, texture2d<float> probe, sampler smp, float lod) {
    float2 uv = float2(atan2(d.x, -d.z) * 0.15915494 + 0.75, acos(clamp(d.y, -1.0, 1.0)) * 0.31830989);
    return probe.sample(smp, uv, level(lod)).rgb * frame.light.y;
}

// Soft comparison against the baked sun height map. Each tap is judged against the
// receiving plane, so sloped surfaces do not shadow themselves.
static float sun_light(float3 world, float3 n, constant Frame &frame, texture2d<float> map, sampler smp) {
    if (frame.shadowInfo.w == 0) { return 1; }
    float4 h = float4(world + n * 0.05, 1);
    float3 c = float3(dot(frame.shadow0, h), dot(frame.shadow1, h), dot(frame.shadow2, h));
    if (c.x <= 0 || c.y <= 0 || c.x >= 1 || c.y >= 1) { return 1; }
    float towards = max(dot(n, frame.shadow2.xyz), frame.shadowSlope.z);
    float2 slope = -float2(dot(n, frame.shadow0.xyz) * frame.shadowSlope.x, dot(n, frame.shadow1.xyz) * frame.shadowSlope.y) / towards;
    float2 size = frame.shadowInfo.xy;
    float2 t = c.xy * size - 0.5;
    float2 cell = floor(t), f = t - cell;
    float wx[4] = {1 - f.x, 1, 1, f.x};
    float wy[4] = {1 - f.y, 1, 1, f.y};
    float total = 0;
    for (int gy = 0; gy < 2; gy++) {
        for (int gx = 0; gx < 2; gx++) {
            float2 corner = cell + float2(gx * 2, gy * 2);
            float4 d = map.gather(smp, corner / size);
            float2 lo = (corner - 0.5) / size - c.xy, hi = (corner + 0.5) / size - c.xy;
            float4 level = c.z + frame.shadowInfo.z + float4(lo.x * slope.x + hi.y * slope.y, hi.x * slope.x + hi.y * slope.y,
                                                             hi.x * slope.x + lo.y * slope.y, lo.x * slope.x + lo.y * slope.y);
            float4 open = step(d, level);
            total += open.w * wx[gx * 2] * wy[gy * 2] + open.z * wx[gx * 2 + 1] * wy[gy * 2]
                + open.x * wx[gx * 2] * wy[gy * 2 + 1] + open.y * wx[gx * 2 + 1] * wy[gy * 2 + 1];
        }
    }
    return total / 9;
}

static float live_light(float3 world, float4x4 m, depth2d<float> map, sampler cmp, float bias, float spread) {
    float3 c = (m * float4(world, 1)).xyz;
    if (c.x <= 0 || c.y <= 0 || c.x >= 1 || c.y >= 1 || c.z >= 1) { return 1; }
    float z = c.z - bias;
    if (spread < 0) {
        // The wide map is coarse, so it takes the darkest of four taps to cover a caster's edges.
        return min(min(map.sample_compare(cmp, c.xy + float2(spread, spread), z), map.sample_compare(cmp, c.xy + float2(-spread, spread), z)),
                   min(map.sample_compare(cmp, c.xy + float2(spread, -spread), z), map.sample_compare(cmp, c.xy - float2(spread, spread), z)));
    }
    return (map.sample_compare(cmp, c.xy + float2(spread, spread * 0.4), z) + map.sample_compare(cmp, c.xy + float2(-spread * 0.4, spread), z)
        + map.sample_compare(cmp, c.xy + float2(-spread, -spread * 0.4), z) + map.sample_compare(cmp, c.xy + float2(spread * 0.4, -spread), z)) * 0.25;
}

// Near the viewer a map drawn each frame gives crisp shadows from everything, moving parts included.
// Beyond it the baked map takes over, joined by a wide map of only the moving parts.
static float shade(float3 world, float3 n, constant Frame &frame, texture2d<float> map, sampler smp,
                   depth2d<float> nearMap, depth2d<float> farMap, sampler cmp) {
    float away = distance(world, frame.eye.xyz);
    // The Mac build stops casting shadows at this distance.
    float reach = frame.shadowSlope.w > 0 ? smoothstep(0.85, 1.0, away / frame.shadowSlope.w) : 0;
    if (frame.liveInfo.w == 0) { return mix(sun_light(world, n, frame, map, smp), 1.0, reach); }
    float t = smoothstep(frame.liveInfo.y, frame.liveInfo.x, away);
    float close = 1, distant = 1;
    if (t < 1) { close = live_light(world + n * frame.liveInfo.z, frame.live0, nearMap, cmp, frame.liveBias.x, frame.liveBias.w); }
    if (t > 0) {
        distant = min(sun_light(world, n, frame, map, smp),
                      live_light(world + n * frame.liveBias.y, frame.live1, farMap, cmp, frame.liveBias.z, -frame.liveBias.w));
    }
    return mix(mix(close, distant, t), 1.0, reach);
}

static float3 place(VertexIn in, constant Frame &frame, constant Material &material, thread float2 &uv) {
    float3 local = in.position;
    if (material.belt.x > 0) {
        // Each tread stays level while its centre follows the flight, and tucks in at both combs.
        float pitch = material.belt.x;
        float travel = fmod(frame.params.x * material.belt.y, pitch);
        float centre = round(local.z / pitch) * pitch;
        float along = centre + travel;
        float boundary = clamp(local.z + travel, 0.0, uv.x);
        float slope = uv.y / uv.x;
        float v = (boundary - along) / pitch + 0.5;
        if (abs(in.normal.y) < 0.5) { v = 0.1 + (centre * slope + 0.068 - local.y) * 2; }
        local.y += slope * (clamp(along, 0.0, uv.x) - centre);
        uv = float2(local.x / 1.05 + 0.5, v);
        local.z = boundary;
    }
    return local;
}

struct ShadowOut {
    float4 position [[position]];
};

vertex ShadowOut pack_shadow_vertex(VertexIn in [[stage_in]], constant Frame &frame [[buffer(1)]],
                                    const device float4x4 *instances [[buffer(2)]], constant Material &material [[buffer(3)]],
                                    constant float4x4 &cast [[buffer(4)]], uint instance [[instance_id]]) {
    float2 uv = in.uv;
    float3 local = place(in, frame, material, uv);
    ShadowOut out;
    out.position = cast * (instances[instance] * float4(local, 1));
    return out;
}

vertex VertexOut pack_vertex(VertexIn in [[stage_in]], constant Frame &frame [[buffer(1)]],
                             const device float4x4 *instances [[buffer(2)]], constant Material &material [[buffer(3)]],
                             uint instance [[instance_id]]) {
    float4x4 model = instances[instance];
    float2 uv = in.uv;
    float3 local = place(in, frame, material, uv);
    float4 world = model * float4(local, 1);
    VertexOut out;
    out.position = frame.viewProjection * world;
    out.world = world.xyz;
    out.instance = instance;
    out.normal = (model * float4(in.normal.xyz, 0)).xyz;
    out.uv = float2(uv.x * material.uvLinear.x + uv.y * material.uvLinear.z + material.uvOffset.x,
                    uv.x * material.uvLinear.y + uv.y * material.uvLinear.w + material.uvOffset.y
                        + fract(material.surface.z * frame.params.x));
    out.uv2 = float2(in.uv.x * material.uv2Linear.x + in.uv.y * material.uv2Linear.z + material.uv2Offset.x,
                     in.uv.x * material.uv2Linear.y + in.uv.y * material.uv2Linear.w + material.uv2Offset.y);
    return out;
}

struct SkyOut {
    float4 position [[position]];
    float3 ray;
};

vertex SkyOut pack_sky_vertex(uint id [[vertex_id]], constant Frame &frame [[buffer(1)]]) {
    float2 p = float2(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0);
    SkyOut out;
    out.position = float4(p, 0, 1);
    out.ray = frame.forward.xyz + p.x * frame.right.xyz + p.y * frame.up.xyz;
    return out;
}

fragment float4 pack_sky_fragment(SkyOut in [[stage_in]], constant Frame &frame [[buffer(1)]],
                                  texture2d<float> sky [[texture(1)]], sampler skySmp [[sampler(1)]]) {
    return float4(sky_color(normalize(in.ray), frame, sky, skySmp, 0), 1);
}

struct PostOut {
    float4 position [[position]];
    float2 uv;
};

vertex PostOut post_vertex(uint id [[vertex_id]]) {
    float2 p = float2(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0);
    PostOut out;
    out.position = float4(p, 0, 1);
    out.uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    return out;
}

// Keeps only the light above the bloom threshold.
fragment float4 post_bright(PostOut in [[stage_in]], texture2d<float> source [[texture(0)]], sampler smp [[sampler(0)]],
                            constant float4 &p [[buffer(0)]]) {
    float3 c = source.sample(smp, in.uv).rgb * p.z;
    float l = dot(c, float3(0.2126, 0.7152, 0.0722));
    return float4(c * saturate((l - p.x) * 4.0), 1);
}

fragment float4 post_blur(PostOut in [[stage_in]], texture2d<float> source [[texture(0)]], sampler smp [[sampler(0)]],
                          constant float4 &p [[buffer(0)]]) {
    float3 c = source.sample(smp, in.uv).rgb * 0.2270270;
    c += (source.sample(smp, in.uv + p.zw * 1.3846154).rgb + source.sample(smp, in.uv - p.zw * 1.3846154).rgb) * 0.3162162;
    c += (source.sample(smp, in.uv + p.zw * 3.2307692).rgb + source.sample(smp, in.uv - p.zw * 3.2307692).rgb) * 0.0702703;
    return float4(c, 1);
}

fragment float4 post_composite(PostOut in [[stage_in]], texture2d<float> source [[texture(0)]], texture2d<float> bloom [[texture(1)]],
                               sampler smp [[sampler(0)]], constant float4 &p [[buffer(0)]]) {
    return float4(source.sample(smp, in.uv).rgb * p.z + bloom.sample(smp, in.uv).rgb * p.y, 1);
}
"""

private func fragmentSource(_ shader: PackShader?) -> String {
    let node = shader?.usesNode == true
        ? "scn_node.modelTransform = instances[in.instance] * material.model; scn_node.inverseModelTransform = affine_inverse(scn_node.modelTransform);"
        : "scn_node.modelTransform = float4x4(1); scn_node.inverseModelTransform = float4x4(1);"
    return """

\(shader?.declarations ?? "")

static void pack_surface(thread ScnSurface &_surface, thread ScnFrame &scn_frame, thread ScnNode &scn_node) {
\(shader?.arguments ?? "")
\(shader?.surface ?? "")
}

static void pack_output(thread ScnOutput &_output, thread ScnSurface &_surface, thread ScnFrame &scn_frame, thread ScnNode &scn_node) {
\(shader?.arguments ?? "")
\(shader?.fragment ?? "")
}

fragment float4 pack_fragment(VertexOut in [[stage_in]], bool front [[front_facing]], constant Frame &frame [[buffer(1)]],
                              const device float4x4 *instances [[buffer(2)]],
                              constant Material &material [[buffer(3)]], texture2d<float> image [[texture(0)]],
                              texture2d<float> sky [[texture(1)]], texture2d<float> shadowMap [[texture(2)]],
                              texture2d<float> probe [[texture(3)]], texture2d<float> multiplyMap [[texture(4)]],
                              depth2d<float> liveNear [[texture(5)]], depth2d<float> liveFar [[texture(6)]],
                              sampler smp [[sampler(0)]], sampler skySmp [[sampler(1)]], sampler shadowSmp [[sampler(2)]],
                              sampler multiplySmp [[sampler(3)]], sampler compareSmp [[sampler(4)]]) {
    float4 texel = image.sample(smp, in.uv);
    float4 base = material.color * texel;
    if (material.uvOffset.w > 0 && base.a < material.uvOffset.w) { discard_fragment(); }
    float3 n = normalize(in.normal);
    if (!front) { n = -n; }
    ScnFrame scn_frame;
    scn_frame.viewTransform = frame.view;
    scn_frame.inverseViewTransform = frame.inverseView;
    ScnNode scn_node;
    \(node)
    ScnSurface _surface;
    _surface.diffuse = base;
    _surface.emission = float4(material.emission.w > 0 ? texel.rgb * material.emission.rgb : material.emission.rgb, 0);
    _surface.specular = float4(1);
    _surface.multiply = material.uv2Offset.z > 0 ? float4(multiplyMap.sample(multiplySmp, in.uv2).rgb, 1) : float4(1);
    _surface.position = (frame.view * float4(in.world, 1)).xyz;
    _surface.normal = (frame.view * float4(n, 0)).xyz;
    _surface.view = normalize(-_surface.position);
    _surface.diffuseTexcoord = in.uv;
    _surface.roughness = material.surface.y;
    _surface.metalness = material.surface.x;
    pack_surface(_surface, scn_frame, scn_node);
    base = _surface.diffuse;
    n = normalize((frame.inverseView * float4(_surface.normal, 0)).xyz);
    float3 color = base.rgb;
    float alpha = base.a;
    float3 extra = float3(0);
    if (material.uvOffset.z > 0) {
        float3 view = normalize(frame.eye.xyz - in.world);
        float metal = saturate(_surface.metalness);
        float lit = shade(in.world, n, frame, shadowMap, shadowSmp, liveNear, liveFar, compareSmp);
        float facing = saturate(dot(n, frame.sun.xyz));
        // The coarsest rows of the probe stand in for the light arriving over each hemisphere.
        float3 ambient = probe_color(n, frame, probe, skySmp, frame.light.w);
        float3 direct = frame.sunColor.rgb * (frame.light.x * facing * mix(frame.light.z, 1.0, lit));
        // The usual split-sum form: the probe blurred by roughness, weighted by a fitted response.
        float rough = saturate(_surface.roughness), facingView = saturate(dot(n, view));
        float3 fresnel = mix(float3(0.04), base.rgb, metal);
        float4 r = rough * float4(-1, -0.0275, -0.572, 0.022) + float4(1, 0.0425, 1.04, -0.04);
        float a004 = min(r.x * r.x, exp2(-9.28 * facingView)) * r.x + r.y;
        float2 response = float2(-1.04, 1.04) * a004 + r.zw;
        float3 mirror = probe_color(reflect(-view, n), frame, probe, skySmp, rough * frame.light.w);
        float3 shine = mirror * (fresnel * response.x + response.y);
        float a = max(rough * rough, 0.002), a2 = a * a;
        float3 h = normalize(view + frame.sun.xyz);
        float nh = saturate(dot(n, h)), spread = nh * nh * (a2 - 1) + 1;
        float k = (rough + 1) * (rough + 1) / 8;
        float visible = 1 / ((facingView * (1 - k) + k) * (facing * (1 - k) + k) * 4 + 0.0001);
        float3 edge = fresnel + (1 - fresnel) * pow(1 - saturate(dot(view, h)), 5);
        shine += frame.sunColor.rgb * edge * min(a2 / (spread * spread) * visible, 20.0) * facing * mix(frame.light.z, 1.0, lit) * frame.light.x;
        shine *= _surface.specular.rgb;
        color = color * (1 - metal) * (ambient + direct);
        extra = shine;
    }
    extra += _surface.emission.rgb * frame.params.z;
    // Blended output is premultiplied, as SceneKit's is.
    bool blended = material.surface.w > 0;
    if (blended) {
        color = material.belt.z > 0 ? color * alpha + extra : (color + extra) * alpha;
        color *= material.uv2Offset.w;
        alpha *= material.uv2Offset.w;
    } else {
        color += extra;
    }
    color *= _surface.multiply.rgb;
    ScnOutput _output;
    _output.color = float4(color, alpha);
    pack_output(_output, _surface, scn_frame, scn_node);
    color = _output.color.rgb;
    alpha = _output.color.a;
    if (material.belt.w > 0 && frame.daylight.x < 1) {
        float3 ray = normalize(in.world - frame.eye.xyz);
        float toward = max(0.0, dot(ray.xz, frame.daylight.zw));
        color *= mix(float3(0.04, 0.07, 0.15), float3(1.0), frame.daylight.x);
        color += float3(0.36, 0.145, 0.044) * frame.daylight.y * pow(toward, 8.0) * exp(-4.6 * abs(ray.y));
    }
    float d = distance(in.world, frame.eye.xyz);
    float haze = saturate((d - frame.fog.w) / frame.eye.w);
    haze = haze * haze * frame.sun.w;
    color = mix(color, frame.fog.rgb * (blended ? (material.surface.w > 1 ? 0.0 : alpha) : 1.0), haze);
    return float4(color, alpha);
}
"""
}

private struct FrameUniforms {
    var viewProjection = matrix_identity_float4x4
    var eye = SIMD4<Float>(repeating: 0)
    var sun = SIMD4<Float>(repeating: 0)
    var sunColor = SIMD4<Float>(repeating: 0)
    var zenith = SIMD4<Float>(repeating: 0)
    var horizon = SIMD4<Float>(repeating: 0)
    var fog = SIMD4<Float>(repeating: 0)
    var right = SIMD4<Float>(repeating: 0)
    var up = SIMD4<Float>(repeating: 0)
    var forward = SIMD4<Float>(repeating: 0)
    var params = SIMD4<Float>(repeating: 0)
    var shadow0 = SIMD4<Float>(repeating: 0)
    var shadow1 = SIMD4<Float>(repeating: 0)
    var shadow2 = SIMD4<Float>(repeating: 0)
    var shadowInfo = SIMD4<Float>(repeating: 0)
    var shadowSlope = SIMD4<Float>(repeating: 0)
    var light = SIMD4<Float>(repeating: 0)
    var view = matrix_identity_float4x4
    var inverseView = matrix_identity_float4x4
    var live0 = matrix_identity_float4x4
    var live1 = matrix_identity_float4x4
    var liveInfo = SIMD4<Float>(repeating: 0)
    var liveBias = SIMD4<Float>(repeating: 0)
    var daylight = SIMD4<Float>(1, 0, 0, 0)
}

private struct MaterialUniforms {
    var color: SIMD4<Float>
    var emission: SIMD4<Float>
    var uvLinear: SIMD4<Float>
    var uvOffset: SIMD4<Float>
    var surface: SIMD4<Float>
    var belt: SIMD4<Float>
    var model: simd_float4x4
    var uv2Linear = SIMD4<Float>(repeating: 0)
    var uv2Offset = SIMD4<Float>(repeating: 0)
}

private struct DrawItem {
    var key: UInt64
    var buffer: MTLBuffer
    var vertexOffset: Int
    var indexOffset: Int
    var indexCount: Int
    var material: Int
    var instances: MTLBuffer
    var instanceOffset: Int
    var instanceCount: Int
}

private func linear(_ c: Float) -> Float {
    c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
}

private func linear(_ c: [Float]) -> SIMD3<Float> {
    SIMD3(linear(c[0]), linear(c[1]), linear(c[2]))
}

public final class PackRenderer {
    public let device: MTLDevice
    public let pack: Pack
    public let streamer: PackStreamer
    public var camera = PackCamera()
    // Seconds of animation, for escalators, moving walks and handrails.
    public var time: Float = 0
    // The wall clocks follow this date when set, and the device clock otherwise.
    public var clockDate: Date?
    // Replaces the package's sun strength, ambient strength and shadow floor when set.
    public var lightOverride: SIMD3<Float>?
    public var daylight = SIMD4<Float>(1, 0, 0, 0)
    private var clockTextures: [Int: MTLTexture] = [:]
    private var clockMinute = Int.min
    public private(set) var statistics = PackFrameStatistics()
    public let colorFormat: MTLPixelFormat
    public static let depthFormat = MTLPixelFormat.depth32Float

    private let shared: PackBuffer
    private let movableData: PackBuffer
    private let materialBuffer: MTLBuffer
    private let identity: MTLBuffer
    private var movableMatrices: MTLBuffer
    private var frameBuffers: [MTLBuffer]
    private var frameIndex = 0
    private var pipelines: [PackBlend: MTLRenderPipelineState] = [:]
    private let vertexFunction: MTLFunction
    private let vertexDescriptor: MTLVertexDescriptor
    public let sampleCount: Int
    private var shaderStates: [Int: [PackBlend: MTLRenderPipelineState]] = [:]
    private var shaderRequests: Set<Int> = []
    private let shaderLock = NSLock()
    private let shaderQueue = DispatchQueue(label: "bigsight.pack.shaders", qos: .utility)
    private let skyPipeline: MTLRenderPipelineState
    private let depthWrite: MTLDepthStencilState
    private let depthRead: MTLDepthStencilState
    private let depthSky: MTLDepthStencilState
    private let repeatSampler: MTLSamplerState
    private let clampSampler: MTLSamplerState
    private let skySampler: MTLSamplerState
    private let shadowSampler: MTLSamplerState
    private var shadowMap: MTLTexture?
    // Draws sun shadows around the viewer each frame, so they are crisp and follow moving parts.
    public var liveShadows = true
    // Draws more into the scene, after the opaque surfaces. Depth is reversed.
    public var overlay: ((MTLRenderCommandEncoder, PackView) -> Void)?
    private var view = PackView()
    public static let hdrFormat = MTLPixelFormat.rg11b10Float
    private static let liveSize = 2048
    private var hdr: MTLTexture?
    private var hdrSamples: MTLTexture?
    private var depthTarget: MTLTexture?
    private var bloomA: MTLTexture?
    private var bloomB: MTLTexture?
    private var liveMaps: [MTLTexture] = []
    private var casters: [[DrawItem]] = [[], []]
    private var casts = [matrix_identity_float4x4, matrix_identity_float4x4]
    private let shadowing: [Bool]
    private let shadowPipeline: MTLRenderPipelineState
    private let brightPipeline: MTLRenderPipelineState
    private let blurPipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    private let depthShadow: MTLDepthStencilState
    private let compareSampler: MTLSamplerState
    private let postSampler: MTLSamplerState
    private let white: MTLTexture
    private var opaque: [DrawItem] = []
    private var blended: [DrawItem] = []
    private var movableDraws: [(part: Int, chunk: Int)] = []
    private var movableVisible: [Bool] = []
    private var partBase: [Int] = []

    public init(device: MTLDevice, pack: Pack, configuration: PackConfiguration = PackConfiguration(),
                colorFormat: MTLPixelFormat = .bgra8Unorm_srgb) throws {
        guard device.supportsFamily(.apple2) else { throw PackError.unsupported("GPU without ASTC textures") }
        self.device = device
        self.pack = pack
        self.colorFormat = colorFormat
        let manifest = pack.manifest
        shared = try PackBuffer(url: pack.url.appendingPathComponent(manifest.shared.file), device: device)
        movableData = try PackBuffer(url: pack.url.appendingPathComponent(manifest.movableFile.file), device: device)
        streamer = try PackStreamer(pack: pack, device: device, configuration: configuration,
                                    baseBytes: manifest.shared.residentBytes + manifest.movableFile.residentBytes
                                        + (manifest.environment.shadow?.residentBytes ?? 0),
                                    pinned: manifest.shared.textures + manifest.movableFile.textures
                                        + [manifest.environment.sky, manifest.environment.probe].compactMap { $0 })

        var uniforms: [MaterialUniforms] = manifest.materials.map { m in
            let rgb = linear(m.color)
            let glow = m.glow == true
            let emission = glow ? SIMD3(m.emission[0], m.emission[1], m.emission[2]) : linear(m.emission)
            let u = m.multiplyUV ?? [0, 0, 0, 0, 0, 0]
            return MaterialUniforms(color: SIMD4(rgb.x, rgb.y, rgb.z, m.color[3]),
                                    emission: SIMD4(emission.x, emission.y, emission.z, glow ? 1 : 0),
                                    uvLinear: SIMD4(m.uv[0], m.uv[1], m.uv[2], m.uv[3]),
                                    uvOffset: SIMD4(m.uv[4], m.uv[5], m.lit ? 1 : 0, m.blend == .cutout ? 0.3 : 0),
                                    surface: SIMD4(m.metalness, m.roughness, m.scroll ?? 0, m.blend == .alpha ? 1 : (m.blend == .add ? 2 : 0)),
                                    belt: SIMD4(m.belt?[0] ?? 0, m.belt?[1] ?? 0, m.physical == true ? 1 : 0, m.name == "Ariake channel" ? 1 : 0),
                                    model: m.model.map(PackRenderer.matrix) ?? matrix_identity_float4x4,
                                    uv2Linear: SIMD4(u[0], u[1], u[2], u[3]),
                                    uv2Offset: SIMD4(u[4], u[5], m.multiply == nil ? 0 : 1, m.fade ?? 1))
        }
        if uniforms.isEmpty { uniforms.append(MaterialUniforms(color: .one, emission: .zero, uvLinear: .zero, uvOffset: .zero, surface: .zero, belt: .zero, model: matrix_identity_float4x4)) }
        materialBuffer = device.makeBuffer(bytes: &uniforms, length: uniforms.count * MemoryLayout<MaterialUniforms>.stride,
                                           options: .storageModeShared)!
        var one = matrix_identity_float4x4
        identity = device.makeBuffer(bytes: &one, length: 64, options: .storageModeShared)!
        var parts = 0
        for movable in manifest.movables {
            partBase.append(parts)
            parts += movable.parts.count
        }
        movableMatrices = device.makeBuffer(length: max(1, parts) * 64, options: .storageModeShared)!
        movableVisible = [Bool](repeating: true, count: manifest.movables.count)
        frameBuffers = (0..<3).map { _ in
            device.makeBuffer(length: MemoryLayout<FrameUniforms>.stride, options: .storageModeShared)!
        }

        let library = try device.makeLibrary(source: shaderSource + fragmentSource(nil), options: nil)
        let vertex = MTLVertexDescriptor()
        vertex.attributes[0].format = .float3
        vertex.attributes[1].format = .char4Normalized
        vertex.attributes[1].offset = 12
        vertex.attributes[2].format = .float2
        vertex.attributes[2].offset = 16
        vertex.layouts[0].stride = 24
        vertexDescriptor = vertex
        vertexFunction = library.makeFunction(name: "pack_vertex")!
        sampleCount = configuration.sampleCount
        let fragment = library.makeFunction(name: "pack_fragment")!
        for blend in [PackBlend.opaque, .alpha, .add] {
            pipelines[blend] = try PackRenderer.pipeline(device, vertexFunction, fragment, vertex, blend, sampleCount, PackRenderer.hdrFormat)
        }
        pipelines[.cutout] = pipelines[.opaque]
        let sky = MTLRenderPipelineDescriptor()
        sky.vertexFunction = library.makeFunction(name: "pack_sky_vertex")
        sky.fragmentFunction = library.makeFunction(name: "pack_sky_fragment")
        sky.rasterSampleCount = sampleCount
        sky.depthAttachmentPixelFormat = PackRenderer.depthFormat
        sky.colorAttachments[0].pixelFormat = PackRenderer.hdrFormat
        skyPipeline = try device.makeRenderPipelineState(descriptor: sky)
        let cast = MTLRenderPipelineDescriptor()
        cast.vertexFunction = library.makeFunction(name: "pack_shadow_vertex")
        cast.vertexDescriptor = vertex
        cast.depthAttachmentPixelFormat = .depth16Unorm
        shadowPipeline = try device.makeRenderPipelineState(descriptor: cast)
        func post(_ name: String, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "post_vertex")
            d.fragmentFunction = library.makeFunction(name: name)
            d.colorAttachments[0].pixelFormat = format
            return try device.makeRenderPipelineState(descriptor: d)
        }
        brightPipeline = try post("post_bright", PackRenderer.hdrFormat)
        blurPipeline = try post("post_blur", PackRenderer.hdrFormat)
        compositePipeline = try post("post_composite", colorFormat)
        shadowing = manifest.materials.map { $0.shadow != false && $0.blend != .add }
        func depth(_ compare: MTLCompareFunction, _ write: Bool) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = write
            return device.makeDepthStencilState(descriptor: d)!
        }
        // Reversed depth keeps precision across the whole site.
        depthWrite = depth(.greaterEqual, true)
        depthRead = depth(.greaterEqual, false)
        depthSky = depth(.always, false)
        depthShadow = depth(.lessEqual, true)
        let compare = MTLSamplerDescriptor()
        compare.minFilter = .linear
        compare.magFilter = .linear
        compare.compareFunction = .lessEqual
        compare.sAddressMode = .clampToEdge
        compare.tAddressMode = .clampToEdge
        compareSampler = device.makeSamplerState(descriptor: compare)!
        let smooth = MTLSamplerDescriptor()
        smooth.minFilter = .linear
        smooth.magFilter = .linear
        smooth.sAddressMode = .clampToEdge
        smooth.tAddressMode = .clampToEdge
        postSampler = device.makeSamplerState(descriptor: smooth)!
        let live = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth16Unorm, width: PackRenderer.liveSize,
                                                            height: PackRenderer.liveSize, mipmapped: false)
        live.usage = [.renderTarget, .shaderRead]
        live.storageMode = .private
        liveMaps = [device.makeTexture(descriptor: live)!, device.makeTexture(descriptor: live)!]
        func sampler(_ mode: MTLSamplerAddressMode) -> MTLSamplerState {
            let d = MTLSamplerDescriptor()
            d.minFilter = .linear
            d.magFilter = .linear
            d.mipFilter = .linear
            d.maxAnisotropy = 8
            d.sAddressMode = mode
            d.tAddressMode = mode
            return device.makeSamplerState(descriptor: d)!
        }
        repeatSampler = sampler(.repeat)
        clampSampler = sampler(.clampToEdge)
        let around = MTLSamplerDescriptor()
        around.minFilter = .linear
        around.magFilter = .linear
        around.mipFilter = .linear
        around.sAddressMode = .repeat
        around.tAddressMode = .clampToEdge
        skySampler = device.makeSamplerState(descriptor: around)!
        let nearest = MTLSamplerDescriptor()
        nearest.sAddressMode = .clampToEdge
        nearest.tAddressMode = .clampToEdge
        shadowSampler = device.makeSamplerState(descriptor: nearest)!
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        white = device.makeTexture(descriptor: descriptor)!
        var pixel: [UInt8] = [255, 255, 255, 255]
        white.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &pixel, bytesPerRow: 4)
        for (p, movable) in manifest.movables.enumerated() {
            for (q, part) in movable.parts.enumerated() {
                for chunk in part.chunks.first..<(part.chunks.first + part.chunks.count) {
                    movableDraws.append((partBase[p] + q, chunk))
                }
            }
        }
        updateMovables(navigation: nil, eye: SIMD3(0, 1e6, 0))
        if let shadow = manifest.environment.shadow {
            let url = pack.url.appendingPathComponent(shadow.file)
            guard let packed = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw PackError.missing(shadow.file) }
            let count = shadow.width * shadow.height * 2
            let heights = UnsafeMutableRawPointer.allocate(byteCount: count, alignment: 2)
            defer { heights.deallocate() }
            guard packed.withUnsafeBytes({ PackCodec.decompress($0, into: heights, count: count) }) else {
                throw PackError.corrupt(shadow.file)
            }
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Unorm, width: shadow.width, height: shadow.height,
                                                             mipmapped: false)
            let texture = device.makeTexture(descriptor: d)!
            texture.replace(region: MTLRegionMake2D(0, 0, shadow.width, shadow.height), mipmapLevel: 0, withBytes: heights,
                            bytesPerRow: shadow.width * 2)
            shadowMap = texture
        }
    }

    private static func pipeline(_ device: MTLDevice, _ vertex: MTLFunction, _ fragment: MTLFunction, _ layout: MTLVertexDescriptor,
                                 _ blend: PackBlend, _ samples: Int, _ format: MTLPixelFormat) throws -> MTLRenderPipelineState {
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = vertex
        d.fragmentFunction = fragment
        d.vertexDescriptor = layout
        d.rasterSampleCount = samples
        d.depthAttachmentPixelFormat = PackRenderer.depthFormat
        let color = d.colorAttachments[0]!
        color.pixelFormat = format
        if blend == .alpha || blend == .add {
            color.isBlendingEnabled = true
            color.sourceRGBBlendFactor = .one
            color.destinationRGBBlendFactor = blend == .add ? .one : .oneMinusSourceAlpha
            color.sourceAlphaBlendFactor = .zero
            color.destinationAlphaBlendFactor = .one
        }
        return try device.makeRenderPipelineState(descriptor: d)
    }

    private func compile(_ index: Int) throws -> [PackBlend: MTLRenderPipelineState] {
        let shader = pack.manifest.shaders![index]
        let library = try device.makeLibrary(source: shaderSource + fragmentSource(shader), options: nil)
        let fragment = library.makeFunction(name: "pack_fragment")!
        var made: [PackBlend: MTLRenderPipelineState] = [:]
        for blend in [PackBlend.opaque, .alpha, .add] {
            made[blend] = try PackRenderer.pipeline(device, vertexFunction, fragment, vertexDescriptor, blend, sampleCount, PackRenderer.hdrFormat)
        }
        made[.cutout] = made[.opaque]
        return made
    }

    // Compiles every surface shader now and returns the ones that failed. Without this they compile
    // in the background on first sight, and their materials draw plain until ready.
    @discardableResult
    public func prepareShaders() -> [(index: Int, error: String)] {
        var failures: [(index: Int, error: String)] = []
        for index in 0..<(pack.manifest.shaders?.count ?? 0) {
            do {
                let made = try compile(index)
                shaderLock.lock()
                shaderStates[index] = made
                shaderLock.unlock()
            } catch {
                failures.append((index, String(describing: error)))
            }
        }
        return failures
    }

    private func state(for material: PackMaterial) -> MTLRenderPipelineState {
        guard let index = material.shader else { return pipelines[material.blend]! }
        shaderLock.lock()
        defer { shaderLock.unlock() }
        if let ready = shaderStates[index] { return ready[material.blend]! }
        if !shaderRequests.contains(index) {
            shaderRequests.insert(index)
            shaderQueue.async { [self] in
                guard let made = try? compile(index) else { return }
                shaderLock.lock()
                shaderStates[index] = made
                shaderLock.unlock()
            }
        }
        return pipelines[material.blend]!
    }

    private static func matrix(_ values: [Float]) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(values[0], values[1], values[2], values[3]), SIMD4(values[4], values[5], values[6], values[7]),
                                SIMD4(values[8], values[9], values[10], values[11]),
                                SIMD4(values[12], values[13], values[14], values[15])))
    }

    private static func blend(_ a: simd_float4x4, _ b: simd_float4x4, _ t: Float) -> simd_float4x4 {
        func parts(_ m: simd_float4x4) -> (SIMD3<Float>, simd_quatf, SIMD3<Float>) {
            let x = SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z), y = SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z)
            let z = SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z)
            let scale = SIMD3(simd_length(x), simd_length(y), simd_length(z))
            let rotation = simd_float3x3(columns: (x / max(scale.x, 1e-9), y / max(scale.y, 1e-9), z / max(scale.z, 1e-9)))
            return (scale, simd_quatf(rotation), SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z))
        }
        let (sa, qa, ta) = parts(a), (sb, qb, tb) = parts(b)
        let s = sa + (sb - sa) * t, p = ta + (tb - ta) * t
        let r = simd_float3x3(simd_slerp(qa, qb, t))
        return simd_float4x4(columns: (SIMD4(r.columns.0 * s.x, 0), SIMD4(r.columns.1 * s.y, 0), SIMD4(r.columns.2 * s.z, 0),
                                       SIMD4(p, 1)))
    }

    // Places lift cars, landing doors and proximity doors for this frame.
    public func updateMovables(navigation: PackNavigation?, eye: SIMD3<Float>) {
        let target = movableMatrices.contents().bindMemory(to: simd_float4x4.self, capacity: movableMatrices.length / 64)
        for (index, movable) in pack.manifest.movables.enumerated() {
            var offset = SIMD3<Float>(0, 0, 0)
            var open: Float = 0
            var visible = true
            switch movable.kind {
            case .liftCar:
                if let lift = movable.lift.flatMap({ navigation?.lifts[$0] }) { offset.y = lift.y - lift.info.stops[0] }
            case .liftDoor:
                if let lift = movable.lift.flatMap({ navigation?.lifts[$0] }), let stop = movable.stop {
                    visible = !lift.barrierOpen(stop)
                } else {
                    visible = movable.stop != 0
                }
            case .proximity:
                if let trigger = movable.trigger, let near = movable.openWithin, let far = movable.closedBeyond {
                    let d = simd_distance(SIMD3(trigger[0], trigger[1], trigger[2]), eye)
                    let t = min(1, max(0, (far - d) / (far - near)))
                    open = t * t * (3 - 2 * t)
                }
            case .belt:
                break
            case .slide:
                break
            }
            movableVisible[index] = visible
            for (q, part) in movable.parts.enumerated() {
                var m = PackRenderer.matrix(part.closed)
                if open > 0, let other = part.open { m = PackRenderer.blend(m, PackRenderer.matrix(other), open) }
                m.columns.3 += SIMD4(offset, 0)
                target[partBase[index] + q] = m
            }
        }
    }

    private func planes(_ m: simd_float4x4) -> [SIMD4<Float>] {
        let r = m.transpose
        return [r.columns.3 + r.columns.0, r.columns.3 - r.columns.0, r.columns.3 + r.columns.1, r.columns.3 - r.columns.1,
                r.columns.3 - r.columns.2]
    }

    @inline(__always) private func visible(_ lo: SIMD3<Float>, _ hi: SIMD3<Float>, _ planes: [SIMD4<Float>]) -> Bool {
        for p in planes {
            let v = SIMD3(p.x > 0 ? hi.x : lo.x, p.y > 0 ? hi.y : lo.y, p.z > 0 ? hi.z : lo.z)
            if p.x * v.x + p.y * v.y + p.z * v.z + p.w < 0 { return false }
        }
        return true
    }

    private func collect(_ index: Int, right: SIMD3<Float>, up: SIMD3<Float>, cx: Float, cy: Float, radius: Float, statics: Bool) {
        let manifest = pack.manifest
        var list = casters[index]
        casters[index] = []
        list.removeAll(keepingCapacity: true)
        func inside(_ lo: SIMD3<Float>, _ hi: SIMD3<Float>) -> Bool {
            let c = (lo + hi) / 2, r = simd_length(hi - lo) / 2 + radius
            return abs(simd_dot(c, right) - cx) < r && abs(simd_dot(c, up) - cy) < r
        }
        func add(_ chunk: PackChunk, _ buffer: MTLBuffer, _ instances: MTLBuffer, _ offset: Int, _ count: Int) {
            guard shadowing[chunk.material] else { return }
            list.append(DrawItem(key: 0, buffer: buffer, vertexOffset: chunk.vertexOffset, indexOffset: chunk.indexOffset,
                                 indexCount: chunk.indexCount, material: chunk.material, instances: instances,
                                 instanceOffset: offset, instanceCount: count))
        }
        for tile in streamer.resident.values where (statics || manifest.tiles[tile.index].layer != nil) && inside(tile.lo, tile.hi) {
            for chunk in tile.data.chunks where inside(chunk.lo, chunk.hi) { add(chunk, tile.data.buffer, identity, 0, 1) }
            for group in tile.data.groups where inside(group.lo, group.hi) {
                let range = manifest.sharedMeshes[group.mesh].chunks
                for chunk in shared.chunks[range.first..<(range.first + range.count)] {
                    add(chunk, shared.buffer, tile.data.buffer, group.matrixOffset, group.count)
                }
            }
        }
        let matrices = movableMatrices.contents().bindMemory(to: simd_float4x4.self, capacity: movableMatrices.length / 64)
        for (p, movable) in manifest.movables.enumerated() where movableVisible[p] {
            for (q, part) in movable.parts.enumerated() {
                let slot = partBase[p] + q
                let origin = matrices[slot].columns.3
                var lo = SIMD3(origin.x, origin.y, origin.z) - 30, hi = lo + 60
                if let b = movable.bounds {
                    lo = SIMD3(b.min[0], b.min[1], b.min[2])
                    hi = SIMD3(b.max[0], b.max[1], b.max[2])
                }
                guard inside(lo, hi) else { continue }
                if movable.kind == .slide, Int(time / (movable.period ?? 15)) % movable.parts.count != q { continue }
                for chunk in part.chunks.first..<(part.chunks.first + part.chunks.count) {
                    add(movableData.chunks[chunk], movableData.buffer, movableMatrices, slot * 64, 1)
                }
            }
        }
        casters[index] = list
    }

    private func prepare(aspect: Float) -> MTLBuffer {
        let manifest = pack.manifest
        let environment = manifest.environment
        let lens = camera.fieldOfView * .pi / 180
        let vertical = max(lens, 2 * atan(tan(min(lens / 2, 27 * .pi / 180)) / aspect))
        let f = 1 / tan(vertical / 2), near: Float = 0.1
        let projection = simd_float4x4(columns: (SIMD4(f / aspect, 0, 0, 0), SIMD4(0, f, 0, 0), SIMD4(0, 0, 0, -1), SIMD4(0, 0, near, 0)))
        let cy = cos(camera.yaw), sy = sin(camera.yaw), cp = cos(camera.pitch), sp = sin(camera.pitch)
        let right = SIMD3<Float>(cy, 0, -sy)
        let forward = SIMD3<Float>(-sy * cp, sp, -cy * cp)
        let up = simd_cross(right, forward)
        let eye = camera.position
        let view = simd_float4x4(columns: (SIMD4(right.x, up.x, -forward.x, 0), SIMD4(right.y, up.y, -forward.y, 0),
                                           SIMD4(right.z, up.z, -forward.z, 0),
                                           SIMD4(-simd_dot(right, eye), -simd_dot(up, eye), simd_dot(forward, eye), 1)))
        let viewProjection = projection * view
        self.view = PackView(viewProjection: viewProjection, eye: eye, right: right, up: up)
        let sun = simd_normalize(SIMD3(environment.sunDirection[0], environment.sunDirection[1], environment.sunDirection[2]))
        let fog = linear(environment.fogColor), zenith = linear(environment.skyZenith), horizon = linear(environment.skyHorizon)
        let tangent = tan(vertical / 2)
        var frame = FrameUniforms()
        frame.viewProjection = viewProjection
        frame.eye = SIMD4(eye, max(1, environment.fogEnd - environment.fogStart))
        frame.sun = SIMD4(sun, 0.85)
        frame.sunColor = SIMD4(linear(environment.sunColor), 1)
        frame.zenith = SIMD4(zenith, 1)
        frame.horizon = SIMD4(horizon, 1)
        frame.fog = SIMD4(fog, environment.fogStart)
        frame.right = SIMD4(right * tangent * aspect, 0)
        frame.up = SIMD4(up * tangent, 0)
        frame.forward = SIMD4(forward, 0)
        let sky = environment.sky.flatMap { streamer.textures.texture($0) }
        frame.params = SIMD4(time, sky == nil ? 0 : 1, environment.emissionStrength ?? 1, 0)
        frame.view = view
        frame.inverseView = simd_inverse(view)
        if let shadow = environment.shadow, shadowMap != nil {
            let m = shadow.matrix
            frame.shadow0 = SIMD4(m[0], m[1], m[2], m[3])
            frame.shadow1 = SIMD4(m[4], m[5], m[6], m[7])
            frame.shadow2 = SIMD4(m[8], m[9], m[10], m[11])
            frame.shadowInfo = SIMD4(Float(shadow.width), Float(shadow.height), 0.08 / shadow.depth, 1)
            let r0 = simd_length_squared(SIMD3(m[0], m[1], m[2])), r1 = simd_length_squared(SIMD3(m[4], m[5], m[6]))
            let r2 = simd_length_squared(SIMD3(m[8], m[9], m[10]))
            frame.shadowSlope = SIMD4(r2 / r0, r2 / r1, 0.2 * r2.squareRoot(), environment.shadowDistance ?? 0)
        }
        let probe = environment.probe.flatMap { streamer.textures.texture($0) } ?? sky
        let strengths = lightOverride ?? SIMD3(environment.sunStrength ?? 1, environment.ambientStrength ?? 1,
                                               environment.shadowFloor ?? 0.25)
        frame.light = SIMD4(strengths.x, strengths.y, strengths.z,
                            Float(max(0, (probe?.mipmapLevelCount ?? 1) - 3)))
        if daylight.x < 1 {
            frame.daylight = daylight
            frame.light.x *= 0.045 + 0.955 * daylight.x
            frame.light.y *= 0.29 + 0.71 * daylight.x
            frame.sunColor.y *= 1 - 0.37 * daylight.y
            frame.sunColor.z *= 1 - 0.58 * daylight.y
            let twilight = simd_mix(SIMD3<Float>(0.027, 0.06, 0.159), fog, SIMD3(repeating: daylight.x))
            let haze = simd_mix(twilight, SIMD3(1, 0.503, 0.223), SIMD3(repeating: daylight.y * 0.27))
            frame.fog = SIMD4(haze, environment.fogStart)
        }
        if liveShadows, environment.shadow != nil {
            let lightRight = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), sun)), lightUp = simd_cross(sun, lightRight)
            let close: Float = 40, reach = environment.shadowDistance ?? 420
            var texels: [Float] = [], ranges: [Float] = []
            for (index, radius) in [close, reach].enumerated() {
                let texel = 2 * radius / Float(PackRenderer.liveSize)
                let cx = (simd_dot(eye, lightRight) / texel).rounded() * texel
                let cy = (simd_dot(eye, lightUp) / texel).rounded() * texel
                let top: Float = 500, range = top + radius + 60
                let x = SIMD4(lightRight / radius, -cx / radius), y = SIMD4(lightUp / radius, -cy / radius)
                let z = SIMD4(-sun / range, (simd_dot(eye, sun) + top) / range)
                casts[index] = simd_float4x4(rows: [x, y, z, SIMD4(0, 0, 0, 1)])
                let sample = simd_float4x4(rows: [x * 0.5 + SIMD4(0, 0, 0, 0.5), y * -0.5 + SIMD4(0, 0, 0, 0.5), z, SIMD4(0, 0, 0, 1)])
                if index == 0 { frame.live0 = sample } else { frame.live1 = sample }
                texels.append(texel)
                ranges.append(range)
                collect(index, right: lightRight, up: lightUp, cx: cx, cy: cy, radius: radius, statics: index == 0)
            }
            frame.liveInfo = SIMD4(close, close * 0.8, texels[0] * 1.5, 1)
            frame.liveBias = SIMD4(0.02 / ranges[0], texels[1] * 0.5, 0.1 / ranges[1], 0.75 / Float(PackRenderer.liveSize))
        } else {
            casters = [[], []]
        }
        frameIndex = (frameIndex + 1) % frameBuffers.count
        let frameBuffer = frameBuffers[frameIndex]
        frameBuffer.contents().copyMemory(from: &frame, byteCount: MemoryLayout<FrameUniforms>.stride)

        // Cull against a finite frustum that shares the reversed projection's sides.
        let far: Float = 4000
        let finite = simd_float4x4(columns: (SIMD4(f / aspect, 0, 0, 0), SIMD4(0, f, 0, 0),
                                             SIMD4(0, 0, far / (near - far), -1), SIMD4(0, 0, near * far / (near - far), 0)))
        let sides = planes(finite * view)
        opaque.removeAll(keepingCapacity: true)
        blended.removeAll(keepingCapacity: true)
        func add(_ chunk: PackChunk, _ buffer: MTLBuffer, _ instances: MTLBuffer, _ offset: Int, _ count: Int, depth: Float) {
            let m = manifest.materials[chunk.material]
            let translucent = m.blend == .alpha || m.blend == .add || !m.depthWrite
            // Opaque draws group by material. Blended draws go by order, then back to front.
            let key: UInt64 = translucent
                ? UInt64(max(0, m.order + 1000)) << 40 | UInt64(max(0, 16_000_000 - Int(depth * 1000)))
                : UInt64(chunk.material)
            let item = DrawItem(key: key, buffer: buffer, vertexOffset: chunk.vertexOffset, indexOffset: chunk.indexOffset,
                                indexCount: chunk.indexCount, material: chunk.material, instances: instances,
                                instanceOffset: offset, instanceCount: count)
            if translucent { blended.append(item) } else { opaque.append(item) }
        }
        func span(_ lo: SIMD3<Float>, _ hi: SIMD3<Float>) -> Float {
            simd_length(simd_max(simd_max(lo - eye, eye - hi), SIMD3(repeating: 0)))
        }
        let props = streamer.configuration.propDistance
        for tile in streamer.resident.values where visible(tile.lo, tile.hi, sides) {
            for chunk in tile.data.chunks where visible(chunk.lo, chunk.hi, sides) {
                add(chunk, tile.data.buffer, identity, 0, 1, depth: simd_distance((chunk.lo + chunk.hi) / 2, eye))
            }
            for group in tile.data.groups where visible(group.lo, group.hi, sides) && span(group.lo, group.hi) < props {
                let range = manifest.sharedMeshes[group.mesh].chunks
                for chunk in shared.chunks[range.first..<(range.first + range.count)] {
                    add(chunk, shared.buffer, tile.data.buffer, group.matrixOffset, group.count,
                        depth: simd_distance((group.lo + group.hi) / 2, eye))
                }
            }
        }
        let matrices = movableMatrices.contents().bindMemory(to: simd_float4x4.self, capacity: movableMatrices.length / 64)
        for (p, movable) in manifest.movables.enumerated() {
            for (q, part) in movable.parts.enumerated() {
                let slot = partBase[p] + q
                let origin = matrices[slot].columns.3
                var d = simd_distance(SIMD3(origin.x, origin.y, origin.z), eye)
                if let b = movable.bounds {
                    let lo = SIMD3(b.min[0], b.min[1], b.min[2]), hi = SIMD3(b.max[0], b.max[1], b.max[2])
                    guard visible(lo, hi, sides) else { continue }
                    d = span(lo, hi)
                }
                if movable.kind == .slide, Int(time / (movable.period ?? 15)) % movable.parts.count != q { continue }
                for chunk in part.chunks.first..<(part.chunks.first + part.chunks.count) where movableVisible[p] && d < props {
                    add(movableData.chunks[chunk], movableData.buffer, movableMatrices, slot * 64, 1, depth: d)
                }
            }
        }
        let date = clockDate ?? Date()
        let minute = Int((date.timeIntervalSince1970 / 60).rounded(.down))
        if minute != clockMinute {
            clockMinute = minute
            for clock in manifest.clocks ?? [] {
                clockTextures[clock.material] = PackClockFace.draw(clock, at: date, device: device)
            }
        }
        opaque.sort { $0.key < $1.key }
        blended.sort { $0.key < $1.key }
        return frameBuffer
    }

    private func texture(_ format: MTLPixelFormat, _ width: Int, _ height: Int, samples: Int = 1, read: Bool = true) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, width), height: max(1, height), mipmapped: false)
        d.usage = read ? [.renderTarget, .shaderRead] : .renderTarget
        d.storageMode = .private
        if samples > 1 {
            d.textureType = .type2DMultisample
            d.sampleCount = samples
        }
        return device.makeTexture(descriptor: d)
    }

    private func encodeShadows(_ commands: MTLCommandBuffer, _ frameBuffer: MTLBuffer) {
        for index in 0..<2 {
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = liveMaps[index]
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 1
            pass.depthAttachment.storeAction = .store
            guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { continue }
            encoder.setRenderPipelineState(shadowPipeline)
            encoder.setDepthStencilState(depthShadow)
            encoder.setCullMode(.none)
            encoder.setDepthClipMode(.clamp)
            encoder.setDepthBias(1, slopeScale: 1.5, clamp: 0)
            encoder.setVertexBuffer(frameBuffer, offset: 0, index: 1)
            encoder.setVertexBuffer(materialBuffer, offset: 0, index: 3)
            var cast = casts[index]
            encoder.setVertexBytes(&cast, length: 64, index: 4)
            var current = -1
            var boundBuffer: MTLBuffer?
            var boundInstances: MTLBuffer?
            for item in casters[index] {
                if item.material != current {
                    current = item.material
                    encoder.setVertexBufferOffset(current * MemoryLayout<MaterialUniforms>.stride, index: 3)
                }
                if boundBuffer !== item.buffer {
                    boundBuffer = item.buffer
                    encoder.setVertexBuffer(item.buffer, offset: item.vertexOffset, index: 0)
                } else {
                    encoder.setVertexBufferOffset(item.vertexOffset, index: 0)
                }
                if boundInstances !== item.instances {
                    boundInstances = item.instances
                    encoder.setVertexBuffer(item.instances, offset: item.instanceOffset, index: 2)
                } else {
                    encoder.setVertexBufferOffset(item.instanceOffset, index: 2)
                }
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: item.indexCount, indexType: .uint16,
                                              indexBuffer: item.buffer, indexBufferOffset: item.indexOffset,
                                              instanceCount: item.instanceCount)
            }
            encoder.endEncoding()
        }
    }

    private func post(_ commands: MTLCommandBuffer, _ pipeline: MTLRenderPipelineState, to target: MTLTexture,
                      _ sources: [MTLTexture], _ values: SIMD4<Float>) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        var values = values
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&values, length: 16, index: 0)
        encoder.setFragmentSamplerState(postSampler, index: 0)
        for (i, source) in sources.enumerated() { encoder.setFragmentTexture(source, index: i) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    // Draws the scene into the target: live shadow maps, the scene in high dynamic range, then bloom.
    public func render(commandBuffer commands: MTLCommandBuffer, target: MTLTexture) {
        let width = target.width, height = target.height
        if hdr?.width != width || hdr?.height != height {
            hdr = texture(PackRenderer.hdrFormat, width, height)
            hdrSamples = sampleCount > 1 ? texture(PackRenderer.hdrFormat, width, height, samples: sampleCount, read: false) : nil
            depthTarget = texture(PackRenderer.depthFormat, width, height, samples: sampleCount, read: false)
            bloomA = texture(PackRenderer.hdrFormat, width / 2, height / 2)
            bloomB = texture(PackRenderer.hdrFormat, width / 2, height / 2)
        }
        guard let hdr, let depthTarget, let bloomA, let bloomB else { return }
        let frameBuffer = prepare(aspect: Float(width) / Float(max(1, height)))
        encodeShadows(commands, frameBuffer)
        let pass = MTLRenderPassDescriptor()
        if let hdrSamples {
            pass.colorAttachments[0].texture = hdrSamples
            pass.colorAttachments[0].resolveTexture = hdr
            pass.colorAttachments[0].storeAction = .multisampleResolve
        } else {
            pass.colorAttachments[0].texture = hdr
            pass.colorAttachments[0].storeAction = .store
        }
        pass.colorAttachments[0].loadAction = .clear
        pass.depthAttachment.texture = depthTarget
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .dontCare
        if let encoder = commands.makeRenderCommandEncoder(descriptor: pass) {
            encode(encoder, frameBuffer)
            encoder.endEncoding()
        }
        let bloom = pack.manifest.environment.bloom ?? [1, 0]
        let values = SIMD4(bloom[0], bloom[1], pack.manifest.environment.exposure ?? 1, 0)
        if bloom[1] > 0 {
            post(commands, brightPipeline, to: bloomA, [hdr], values)
            for spread in [1, 2] as [Float] {
                post(commands, blurPipeline, to: bloomB, [bloomA], SIMD4(0, 0, spread / Float(bloomA.width), 0))
                post(commands, blurPipeline, to: bloomA, [bloomB], SIMD4(0, 0, 0, spread / Float(bloomA.height)))
            }
        }
        post(commands, compositePipeline, to: target, [hdr, bloom[1] > 0 ? bloomA : hdr], values)
    }

    private func encode(_ encoder: MTLRenderCommandEncoder, _ frameBuffer: MTLBuffer) {
        let manifest = pack.manifest
        let environment = manifest.environment
        let sky = environment.sky.flatMap { streamer.textures.texture($0) }
        let probe = environment.probe.flatMap { streamer.textures.texture($0) } ?? sky
        encoder.setVertexBuffer(frameBuffer, offset: 0, index: 1)
        encoder.setFragmentBuffer(frameBuffer, offset: 0, index: 1)
        encoder.setFragmentTexture(liveMaps[0], index: 5)
        encoder.setFragmentTexture(liveMaps[1], index: 6)
        encoder.setFragmentSamplerState(compareSampler, index: 4)
        encoder.setFragmentTexture(sky ?? white, index: 1)
        encoder.setFragmentSamplerState(skySampler, index: 1)
        encoder.setFragmentTexture(probe ?? white, index: 3)
        encoder.setFragmentTexture(shadowMap ?? white, index: 2)
        encoder.setFragmentSamplerState(shadowSampler, index: 2)
        encoder.setRenderPipelineState(skyPipeline)
        encoder.setDepthStencilState(depthSky)
        encoder.setCullMode(.none)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setVertexBuffer(materialBuffer, offset: 0, index: 3)
        encoder.setFragmentBuffer(materialBuffer, offset: 0, index: 3)
        var stats = PackFrameStatistics()
        var current = -1
        var boundBuffer: MTLBuffer?
        var boundInstances: MTLBuffer?
        func draw(_ items: [DrawItem]) {
            for item in items {
                if item.material != current {
                    current = item.material
                    let m = manifest.materials[current]
                    encoder.setRenderPipelineState(state(for: m))
                    encoder.setDepthStencilState(m.depthWrite ? depthWrite : depthRead)
                    encoder.setCullMode(m.doubleSided ? .none : .back)
                    let offset = current * MemoryLayout<MaterialUniforms>.stride
                    encoder.setVertexBufferOffset(offset, index: 3)
                    encoder.setFragmentBufferOffset(offset, index: 3)
                    encoder.setFragmentTexture(clockTextures[current] ?? m.texture.flatMap { streamer.textures.texture($0) } ?? white, index: 0)
                    encoder.setFragmentSamplerState(m.clamp ? clampSampler : repeatSampler, index: 0)
                    let covered = m.multiplyLayer.map { streamer.configuration.enabledLayers.contains($0) } ?? true
                    encoder.setFragmentTexture((covered ? m.multiply : m.multiplyHidden).flatMap { streamer.textures.texture($0) } ?? white, index: 4)
                    encoder.setFragmentSamplerState(m.multiplyClamp == false ? repeatSampler : clampSampler, index: 3)
                }
                if boundBuffer !== item.buffer {
                    boundBuffer = item.buffer
                    encoder.setVertexBuffer(item.buffer, offset: item.vertexOffset, index: 0)
                } else {
                    encoder.setVertexBufferOffset(item.vertexOffset, index: 0)
                }
                if boundInstances !== item.instances {
                    boundInstances = item.instances
                    encoder.setVertexBuffer(item.instances, offset: item.instanceOffset, index: 2)
                    encoder.setFragmentBuffer(item.instances, offset: item.instanceOffset, index: 2)
                } else {
                    encoder.setVertexBufferOffset(item.instanceOffset, index: 2)
                    encoder.setFragmentBufferOffset(item.instanceOffset, index: 2)
                }
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: item.indexCount, indexType: .uint16,
                                              indexBuffer: item.buffer, indexBufferOffset: item.indexOffset,
                                              instanceCount: item.instanceCount)
                stats.drawCalls += 1
                stats.triangles += item.indexCount / 3 * item.instanceCount
            }
        }
        draw(opaque)
        if let overlay {
            overlay(encoder, self.view)
            encoder.setFrontFacing(.counterClockwise)
            encoder.setVertexBuffer(frameBuffer, offset: 0, index: 1)
            current = -1
            boundBuffer = nil
            boundInstances = nil
        }
        draw(blended)
        stats.nearShadowDraws = casters[0].count
        stats.farShadowDraws = casters[1].count
        statistics = stats
    }
}
