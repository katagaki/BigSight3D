import { translate } from './translate.js'

const common = /* wgsl */ `
diagnostic(off, derivative_uniformity);

struct Frame {
  viewProjection: mat4x4f,
  eye: vec4f,
  sun: vec4f,
  sunColor: vec4f,
  zenith: vec4f,
  horizon: vec4f,
  fog: vec4f,
  right: vec4f,
  up: vec4f,
  forward: vec4f,
  params: vec4f,
  shadow0: vec4f,
  shadow1: vec4f,
  shadow2: vec4f,
  shadowInfo: vec4f,
  shadowSlope: vec4f,
  light: vec4f,
  view: mat4x4f,
  inverseView: mat4x4f,
  live0: mat4x4f,
  live1: mat4x4f,
  liveInfo: vec4f,
  liveBias: vec4f,
}

struct Material {
  color: vec4f,
  emission: vec4f,
  uvLinear: vec4f,
  uvOffset: vec4f,
  surface: vec4f,
  belt: vec4f,
  model: mat4x4f,
  uv2Linear: vec4f,
  uv2Offset: vec4f,
}

struct VertexIn {
  @location(0) position: vec3f,
  @location(1) normal: vec4f,
  @location(2) uv: vec2f,
  @location(3) m0: vec4f,
  @location(4) m1: vec4f,
  @location(5) m2: vec4f,
  @location(6) m3: vec4f,
}

@group(0) @binding(0) var<uniform> frame: Frame;
@group(1) @binding(0) var<uniform> material: Material;

struct Placed {
  local: vec3f,
  uv: vec2f,
}

fn place(in: VertexIn) -> Placed {
  var local = in.position;
  var uv = in.uv;
  if (material.belt.x > 0) {
    // Each tread stays level while its centre follows the flight, and tucks in at both combs.
    let pitch = material.belt.x;
    let travel = (frame.params.x * material.belt.y) % pitch;
    let centre = round(local.z / pitch) * pitch;
    let along = centre + travel;
    let boundary = clamp(local.z + travel, 0.0, uv.x);
    let slope = uv.y / uv.x;
    var v = (boundary - along) / pitch + 0.5;
    if (abs(in.normal.y) < 0.5) { v = 0.1 + (centre * slope + 0.068 - local.y) * 2; }
    local.y += slope * (clamp(along, 0.0, uv.x) - centre);
    uv = vec2f(local.x / 1.05 + 0.5, v);
    local.z = boundary;
  }
  return Placed(local, uv);
}
`

const shadowSource = common + /* wgsl */ `
@group(0) @binding(1) var<uniform> caster: mat4x4f;

@vertex fn shadow_vertex(in: VertexIn) -> @builtin(position) vec4f {
  let placed = place(in);
  return caster * (mat4x4f(in.m0, in.m1, in.m2, in.m3) * vec4f(placed.local, 1));
}
`

const scene = common + /* wgsl */ `
@group(0) @binding(1) var sky: texture_2d<f32>;
@group(0) @binding(2) var probe: texture_2d<f32>;
@group(0) @binding(3) var shadowMap: texture_2d<u32>;
@group(0) @binding(4) var liveNear: texture_depth_2d;
@group(0) @binding(5) var liveFar: texture_depth_2d;
@group(0) @binding(6) var skySmp: sampler;
@group(0) @binding(7) var compareSmp: sampler_comparison;
@group(2) @binding(0) var image: texture_2d<f32>;
@group(2) @binding(1) var smp: sampler;
@group(2) @binding(2) var multiplyMap: texture_2d<f32>;
@group(2) @binding(3) var multiplySmp: sampler;

struct ScnSurface {
  diffuse: vec4f,
  emission: vec4f,
  specular: vec4f,
  multiply: vec4f,
  position: vec3f,
  normal: vec3f,
  view: vec3f,
  diffuseTexcoord: vec2f,
  roughness: f32,
  metalness: f32,
}
struct ScnFrame {
  viewTransform: mat4x4f,
  inverseViewTransform: mat4x4f,
}
struct ScnNode {
  modelTransform: mat4x4f,
  inverseModelTransform: mat4x4f,
}
struct ScnOutput {
  color: vec4f,
}

fn affine_inverse(m: mat4x4f) -> mat4x4f {
  let a = m[0].xyz;
  let b = m[1].xyz;
  let c = m[2].xyz;
  let r0 = cross(b, c);
  let r1 = cross(c, a);
  let r2 = cross(a, b);
  let scale = 1 / dot(a, r0);
  let inverse = transpose(mat3x3f(r0 * scale, r1 * scale, r2 * scale));
  let t = -(inverse * m[3].xyz);
  return mat4x4f(vec4f(inverse[0], 0), vec4f(inverse[1], 0), vec4f(inverse[2], 0), vec4f(t, 1));
}

struct VertexOut {
  @builtin(position) position: vec4f,
  @location(0) world: vec3f,
  @location(1) normal: vec3f,
  @location(2) uv: vec2f,
  @location(3) uv2: vec2f,
  @location(4) @interpolate(flat) m0: vec4f,
  @location(5) @interpolate(flat) m1: vec4f,
  @location(6) @interpolate(flat) m2: vec4f,
  @location(7) @interpolate(flat) m3: vec4f,
}

fn around(d: vec3f) -> vec2f {
  return vec2f(atan2(d.x, -d.z) * 0.15915494 + 0.75, acos(clamp(d.y, -1.0, 1.0)) * 0.31830989);
}

fn sky_color(d: vec3f) -> vec3f {
  if (frame.params.y > 0) { return textureSampleLevel(sky, skySmp, around(d), 0).rgb; }
  let color = mix(frame.horizon.rgb, frame.zenith.rgb, pow(saturate(d.y * 1.15), 0.55));
  return mix(color, frame.fog.rgb * 0.82, saturate(-d.y * 6));
}

fn probe_color(d: vec3f, lod: f32) -> vec3f {
  return textureSampleLevel(probe, skySmp, around(d), lod).rgb * frame.light.y;
}

fn height(at: vec2f) -> f32 {
  let limit = vec2i(textureDimensions(shadowMap)) - 1;
  return f32(textureLoad(shadowMap, clamp(vec2i(at), vec2i(0), limit), 0).r) / 65535.0;
}

// Soft comparison against the baked sun height map. Each tap is judged against the
// receiving plane, so sloped surfaces do not shadow themselves.
fn sun_light(world: vec3f, n: vec3f) -> f32 {
  if (frame.shadowInfo.w == 0) { return 1; }
  let h = vec4f(world + n * 0.05, 1);
  let c = vec3f(dot(frame.shadow0, h), dot(frame.shadow1, h), dot(frame.shadow2, h));
  if (c.x <= 0 || c.y <= 0 || c.x >= 1 || c.y >= 1) { return 1; }
  let towards = max(dot(n, frame.shadow2.xyz), frame.shadowSlope.z);
  let slope = -vec2f(dot(n, frame.shadow0.xyz) * frame.shadowSlope.x, dot(n, frame.shadow1.xyz) * frame.shadowSlope.y) / towards;
  let size = frame.shadowInfo.xy;
  let t = c.xy * size - 0.5;
  let cell = floor(t);
  let f = t - cell;
  let wx = array<f32, 4>(1 - f.x, 1, 1, f.x);
  let wy = array<f32, 4>(1 - f.y, 1, 1, f.y);
  var total = 0.0;
  for (var gy = 0; gy < 2; gy++) {
    for (var gx = 0; gx < 2; gx++) {
      let corner = cell + vec2f(f32(gx * 2), f32(gy * 2));
      let d = vec4f(height(corner + vec2f(-1, 0)), height(corner), height(corner + vec2f(0, -1)), height(corner + vec2f(-1, -1)));
      let lo = (corner - 0.5) / size - c.xy;
      let hi = (corner + 0.5) / size - c.xy;
      let level = c.z + frame.shadowInfo.z + vec4f(lo.x * slope.x + hi.y * slope.y, hi.x * slope.x + hi.y * slope.y,
                                                   hi.x * slope.x + lo.y * slope.y, lo.x * slope.x + lo.y * slope.y);
      let open = step(d, level);
      total += open.w * wx[gx * 2] * wy[gy * 2] + open.z * wx[gx * 2 + 1] * wy[gy * 2]
        + open.x * wx[gx * 2] * wy[gy * 2 + 1] + open.y * wx[gx * 2 + 1] * wy[gy * 2 + 1];
    }
  }
  return total / 9;
}

fn live_near(world: vec3f, bias: f32, spread: f32) -> f32 {
  let c = (frame.live0 * vec4f(world, 1)).xyz;
  if (c.x <= 0 || c.y <= 0 || c.x >= 1 || c.y >= 1 || c.z >= 1) { return 1; }
  let z = c.z - bias;
  return (textureSampleCompareLevel(liveNear, compareSmp, c.xy + vec2f(spread, spread * 0.4), z)
    + textureSampleCompareLevel(liveNear, compareSmp, c.xy + vec2f(-spread * 0.4, spread), z)
    + textureSampleCompareLevel(liveNear, compareSmp, c.xy + vec2f(-spread, -spread * 0.4), z)
    + textureSampleCompareLevel(liveNear, compareSmp, c.xy + vec2f(spread * 0.4, -spread), z)) * 0.25;
}

// The wide map is coarse, so it takes the darkest of four taps to cover a caster's edges.
fn live_far(world: vec3f, bias: f32, spread: f32) -> f32 {
  let c = (frame.live1 * vec4f(world, 1)).xyz;
  if (c.x <= 0 || c.y <= 0 || c.x >= 1 || c.y >= 1 || c.z >= 1) { return 1; }
  let z = c.z - bias;
  return min(min(textureSampleCompareLevel(liveFar, compareSmp, c.xy + vec2f(spread, spread), z),
                 textureSampleCompareLevel(liveFar, compareSmp, c.xy + vec2f(-spread, spread), z)),
             min(textureSampleCompareLevel(liveFar, compareSmp, c.xy + vec2f(spread, -spread), z),
                 textureSampleCompareLevel(liveFar, compareSmp, c.xy - vec2f(spread, spread), z)));
}

// Near the viewer a map drawn each frame gives crisp shadows from everything, moving parts included.
// Beyond it the baked map takes over, joined by a wide map of only the moving parts.
fn shade(world: vec3f, n: vec3f) -> f32 {
  let away = distance(world, frame.eye.xyz);
  var reach = 0.0;
  if (frame.shadowSlope.w > 0) { reach = smoothstep(0.85, 1.0, away / frame.shadowSlope.w); }
  if (frame.liveInfo.w == 0) { return mix(sun_light(world, n), 1.0, reach); }
  let t = smoothstep(frame.liveInfo.y, frame.liveInfo.x, away);
  var close = 1.0;
  var distant = 1.0;
  if (t < 1) { close = live_near(world + n * frame.liveInfo.z, frame.liveBias.x, frame.liveBias.w); }
  if (t > 0) { distant = min(sun_light(world, n), live_far(world + n * frame.liveBias.y, frame.liveBias.z, frame.liveBias.w)); }
  return mix(mix(close, distant, t), 1.0, reach);
}

@vertex fn pack_vertex(in: VertexIn) -> VertexOut {
  let model = mat4x4f(in.m0, in.m1, in.m2, in.m3);
  let placed = place(in);
  let uv = placed.uv;
  let world = model * vec4f(placed.local, 1);
  var out: VertexOut;
  out.position = frame.viewProjection * world;
  out.world = world.xyz;
  out.normal = (model * vec4f(in.normal.xyz, 0)).xyz;
  out.uv = vec2f(uv.x * material.uvLinear.x + uv.y * material.uvLinear.z + material.uvOffset.x,
                 uv.x * material.uvLinear.y + uv.y * material.uvLinear.w + material.uvOffset.y
                   + fract(material.surface.z * frame.params.x));
  out.uv2 = vec2f(in.uv.x * material.uv2Linear.x + in.uv.y * material.uv2Linear.z + material.uv2Offset.x,
                  in.uv.x * material.uv2Linear.y + in.uv.y * material.uv2Linear.w + material.uv2Offset.y);
  out.m0 = in.m0;
  out.m1 = in.m1;
  out.m2 = in.m2;
  out.m3 = in.m3;
  return out;
}

struct SkyOut {
  @builtin(position) position: vec4f,
  @location(0) ray: vec3f,
}

@vertex fn sky_vertex(@builtin(vertex_index) id: u32) -> SkyOut {
  let p = vec2f(select(-1.0, 3.0, id == 1), select(-1.0, 3.0, id == 2));
  var out: SkyOut;
  out.position = vec4f(p, 0, 1);
  out.ray = frame.forward.xyz + p.x * frame.right.xyz + p.y * frame.up.xyz;
  return out;
}

@fragment fn sky_fragment(in: SkyOut) -> @location(0) vec4f {
  return vec4f(sky_color(normalize(in.ray)), 1);
}
`

function fragment(shader) {
  const node = shader?.usesNode
    ? 'scn_node.modelTransform = mat4x4f(in.m0, in.m1, in.m2, in.m3) * material.model; scn_node.inverseModelTransform = affine_inverse(scn_node.modelTransform);'
    : ''
  const surface = shader?.surface ? translate((shader.arguments ?? '') + '\n' + shader.surface) : ''
  const output = shader?.fragment ? translate((shader.arguments ?? '') + '\n' + shader.fragment) : ''
  return /* wgsl */ `
@fragment fn pack_fragment(in: VertexOut, @builtin(front_facing) front: bool) -> @location(0) vec4f {
  let texel = textureSample(image, smp, in.uv);
  let covering = textureSample(multiplyMap, multiplySmp, in.uv2).rgb;
  var base = material.color * texel;
  if (material.uvOffset.w > 0 && base.a < material.uvOffset.w) { discard; }
  var n = normalize(in.normal);
  if (!front) { n = -n; }
  var scn_frame: ScnFrame;
  scn_frame.viewTransform = frame.view;
  scn_frame.inverseViewTransform = frame.inverseView;
  var scn_node: ScnNode;
  ${node}
  var _surface: ScnSurface;
  _surface.diffuse = base;
  _surface.emission = vec4f(select(material.emission.rgb, texel.rgb * material.emission.rgb, material.emission.w > 0), 0);
  _surface.specular = vec4f(1);
  _surface.multiply = select(vec4f(1), vec4f(covering, 1), material.uv2Offset.z > 0);
  _surface.position = (frame.view * vec4f(in.world, 1)).xyz;
  _surface.normal = (frame.view * vec4f(n, 0)).xyz;
  _surface.view = normalize(-_surface.position);
  _surface.diffuseTexcoord = in.uv;
  _surface.roughness = material.surface.y;
  _surface.metalness = material.surface.x;
  {
${surface}
  }
  base = _surface.diffuse;
  n = normalize((frame.inverseView * vec4f(_surface.normal, 0)).xyz);
  var color = base.rgb;
  var alpha = base.a;
  var extra = vec3f(0);
  if (material.uvOffset.z > 0) {
    let view = normalize(frame.eye.xyz - in.world);
    let metal = saturate(_surface.metalness);
    let lit = shade(in.world, n);
    let facing = saturate(dot(n, frame.sun.xyz));
    // The coarsest rows of the probe stand in for the light arriving over each hemisphere.
    let ambient = probe_color(n, frame.light.w);
    let direct = frame.sunColor.rgb * (frame.light.x * facing * mix(frame.light.z, 1.0, lit));
    // The usual split-sum form: the probe blurred by roughness, weighted by a fitted response.
    let rough = saturate(_surface.roughness);
    let facingView = saturate(dot(n, view));
    let fresnel = mix(vec3f(0.04), base.rgb, metal);
    let r = rough * vec4f(-1, -0.0275, -0.572, 0.022) + vec4f(1, 0.0425, 1.04, -0.04);
    let a004 = min(r.x * r.x, exp2(-9.28 * facingView)) * r.x + r.y;
    let response = vec2f(-1.04, 1.04) * a004 + r.zw;
    let mirror = probe_color(reflect(-view, n), rough * frame.light.w);
    var shine = mirror * (fresnel * response.x + response.y);
    let a = max(rough * rough, 0.002);
    let a2 = a * a;
    let h = normalize(view + frame.sun.xyz);
    let nh = saturate(dot(n, h));
    let spread = nh * nh * (a2 - 1) + 1;
    let k = (rough + 1) * (rough + 1) / 8;
    let visible = 1 / ((facingView * (1 - k) + k) * (facing * (1 - k) + k) * 4 + 0.0001);
    let edge = fresnel + (1 - fresnel) * pow(1 - saturate(dot(view, h)), 5.0);
    shine += frame.sunColor.rgb * edge * min(a2 / (spread * spread) * visible, 20.0) * facing * mix(frame.light.z, 1.0, lit) * frame.light.x;
    shine *= _surface.specular.rgb;
    color = color * (1 - metal) * (ambient + direct);
    extra = shine;
  }
  extra += _surface.emission.rgb * frame.params.z;
  // Blended output is premultiplied, as SceneKit's is.
  let blended = material.surface.w > 0;
  if (blended) {
    if (material.belt.z > 0) { color = color * alpha + extra; } else { color = (color + extra) * alpha; }
    color *= material.uv2Offset.w;
    alpha *= material.uv2Offset.w;
  } else {
    color += extra;
  }
  color *= _surface.multiply.rgb;
  var _output: ScnOutput;
  _output.color = vec4f(color, alpha);
  {
${output}
  }
  color = _output.color.rgb;
  alpha = _output.color.a;
  let d = distance(in.world, frame.eye.xyz);
  var haze = saturate((d - frame.fog.w) / frame.eye.w);
  haze = haze * haze * frame.sun.w;
  var veil = 1.0;
  if (blended) { veil = select(alpha, 0.0, material.surface.w > 1); }
  color = mix(color, frame.fog.rgb * veil, haze);
  return vec4f(color, alpha);
}
`
}

export const sceneSource = shader => scene + fragment(shader)
export { shadowSource }

export const postSource = /* wgsl */ `
struct PostOut {
  @builtin(position) position: vec4f,
  @location(0) uv: vec2f,
}
@group(0) @binding(0) var source: texture_2d<f32>;
@group(0) @binding(1) var bloom: texture_2d<f32>;
@group(0) @binding(2) var smp: sampler;
@group(0) @binding(3) var<uniform> p: vec4f;

@vertex fn post_vertex(@builtin(vertex_index) id: u32) -> PostOut {
  let q = vec2f(select(-1.0, 3.0, id == 1), select(-1.0, 3.0, id == 2));
  return PostOut(vec4f(q, 0, 1), vec2f(q.x * 0.5 + 0.5, 0.5 - q.y * 0.5));
}

// Keeps only the light above the bloom threshold.
@fragment fn post_bright(in: PostOut) -> @location(0) vec4f {
  let c = textureSample(source, smp, in.uv).rgb * p.z;
  let l = dot(c, vec3f(0.2126, 0.7152, 0.0722));
  return vec4f(c * saturate((l - p.x) * 4.0) + textureSample(bloom, smp, in.uv).rgb * 0, 1);
}

@fragment fn post_blur(in: PostOut) -> @location(0) vec4f {
  var c = textureSample(source, smp, in.uv).rgb * 0.2270270;
  c += (textureSample(source, smp, in.uv + p.zw * 1.3846154).rgb + textureSample(source, smp, in.uv - p.zw * 1.3846154).rgb) * 0.3162162;
  c += (textureSample(source, smp, in.uv + p.zw * 3.2307692).rgb + textureSample(source, smp, in.uv - p.zw * 3.2307692).rgb) * 0.0702703;
  return vec4f(c + textureSample(bloom, smp, in.uv).rgb * 0, 1);
}

@fragment fn post_composite(in: PostOut) -> @location(0) vec4f {
  return vec4f(textureSample(source, smp, in.uv).rgb * p.z + textureSample(bloom, smp, in.uv).rgb * p.y, 1);
}
`
