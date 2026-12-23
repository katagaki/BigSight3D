// Draws a package with WebGPU: live and baked sun shadows, the scene in high dynamic range, then bloom.
import { PackBuffer, Streamer, inflate } from './pack.js'
import { sceneSource, shadowSource, postSource } from './shaders.js'
import { drawClock } from './clock.js'

const HDR = 'rgba16float'
const DEPTH = 'depth32float'
const LIVE = 2048
const MATERIAL_STRIDE = 256

const linear = c => (c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4))
const linear3 = c => [linear(c[0]), linear(c[1]), linear(c[2])]
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
const normalize = a => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l] }

function multiply(a, b) {
  const out = new Float32Array(16)
  for (let c = 0; c < 4; c++) {
    for (let r = 0; r < 4; r++) out[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]
  }
  return out
}

// Rows of an affine matrix, as SIMD's rows initialiser takes them.
const rows = (x, y, z) => new Float32Array([x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, x[3], y[3], z[3], 1])

function quaternion(m, s) {
  const a = m[0] / s[0], b = m[4] / s[1], c = m[8] / s[2], d = m[1] / s[0], e = m[5] / s[1], f = m[9] / s[2]
  const g = m[2] / s[0], h = m[6] / s[1], i = m[10] / s[2]
  const trace = a + e + i
  if (trace > 0) {
    const k = Math.sqrt(trace + 1) * 2
    return [(h - f) / k, (c - g) / k, (d - b) / k, k / 4]
  }
  if (a > e && a > i) {
    const k = Math.sqrt(1 + a - e - i) * 2
    return [k / 4, (b + d) / k, (c + g) / k, (h - f) / k]
  }
  if (e > i) {
    const k = Math.sqrt(1 + e - a - i) * 2
    return [(b + d) / k, k / 4, (f + h) / k, (c - g) / k]
  }
  const k = Math.sqrt(1 + i - a - e) * 2
  return [(c + g) / k, (f + h) / k, k / 4, (d - b) / k]
}

// Blends two placements by scale, rotation and position, for doors that swing.
function blend(a, b, t) {
  const scale = m => [Math.hypot(m[0], m[1], m[2]) || 1e-9, Math.hypot(m[4], m[5], m[6]) || 1e-9, Math.hypot(m[8], m[9], m[10]) || 1e-9]
  const sa = scale(a), sb = scale(b)
  const qa = quaternion(a, sa)
  let qb = quaternion(b, sb)
  let cosine = qa[0] * qb[0] + qa[1] * qb[1] + qa[2] * qb[2] + qa[3] * qb[3]
  if (cosine < 0) { qb = qb.map(v => -v); cosine = -cosine }
  let wa = 1 - t, wb = t
  if (cosine < 0.9995) {
    const angle = Math.acos(cosine), sine = Math.sin(angle)
    wa = Math.sin((1 - t) * angle) / sine
    wb = Math.sin(t * angle) / sine
  }
  const q = normalize4(qa.map((v, i) => v * wa + qb[i] * wb))
  const [x, y, z, w] = q
  const s = sa.map((v, i) => v + (sb[i] - v) * t)
  const out = new Float32Array(16)
  out.set([(1 - 2 * (y * y + z * z)) * s[0], 2 * (x * y + z * w) * s[0], 2 * (x * z - y * w) * s[0], 0,
    2 * (x * y - z * w) * s[1], (1 - 2 * (x * x + z * z)) * s[1], 2 * (y * z + x * w) * s[1], 0,
    2 * (x * z + y * w) * s[2], 2 * (y * z - x * w) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0,
    a[12] + (b[12] - a[12]) * t, a[13] + (b[13] - a[13]) * t, a[14] + (b[14] - a[14]) * t, 1])
  return out
}
function normalize4(q) {
  const l = Math.hypot(q[0], q[1], q[2], q[3]) || 1
  return q.map(v => v / l)
}

function planes(m) {
  const row = i => [m[i], m[4 + i], m[8 + i], m[12 + i]]
  const r0 = row(0), r1 = row(1), r2 = row(2), r3 = row(3)
  const add = (a, b, s) => a.map((v, i) => v + s * b[i])
  return [add(r3, r0, 1), add(r3, r0, -1), add(r3, r1, 1), add(r3, r1, -1), add(r3, r2, -1)]
}

function visible(lo, hi, sides) {
  for (const p of sides) {
    if (p[0] * (p[0] > 0 ? hi[0] : lo[0]) + p[1] * (p[1] > 0 ? hi[1] : lo[1]) + p[2] * (p[2] > 0 ? hi[2] : lo[2]) + p[3] < 0) return false
  }
  return true
}

export class Renderer {
  static async create(device, pack, configuration, targetFormat) {
    const r = new Renderer()
    await r.setup(device, pack, configuration, targetFormat)
    return r
  }

  async setup(device, pack, configuration, targetFormat) {
    const manifest = pack.manifest
    this.device = device
    this.pack = pack
    this.targetFormat = targetFormat
    this.camera = { position: [0, 0, 0], yaw: 0, pitch: 0, fieldOfView: 60 }
    this.time = 0
    this.clockDate = null
    this.lightOverride = null
    this.liveShadows = true
    this.statistics = { drawCalls: 0, triangles: 0, nearShadowDraws: 0, farShadowDraws: 0 }
    this.samples = 4
    this.shared = await PackBuffer.load(pack, device, manifest.shared.file)
    this.movableData = await PackBuffer.load(pack, device, manifest.movableFile.file)
    const shadow = manifest.environment.shadow
    const environment = manifest.environment
    const pinned = [...manifest.shared.textures, ...manifest.movableFile.textures, environment.sky, environment.probe].filter(t => t != null)
    this.streamer = new Streamer(pack, device, configuration,
      manifest.shared.residentBytes + manifest.movableFile.residentBytes + (shadow?.residentBytes ?? 0), pinned)
    await this.streamer.textures.retain(pinned)

    const materials = new Float32Array(Math.max(1, manifest.materials.length) * MATERIAL_STRIDE / 4)
    manifest.materials.forEach((m, i) => {
      const glow = m.glow === true
      const u = m.multiplyUV ?? [0, 0, 0, 0, 0, 0]
      const kind = m.blend === 'alpha' ? 1 : m.blend === 'add' ? 2 : 0
      materials.set([...linear3(m.color), m.color[3], ...(glow ? m.emission : linear3(m.emission)), glow ? 1 : 0,
        m.uv[0], m.uv[1], m.uv[2], m.uv[3], m.uv[4], m.uv[5], m.lit ? 1 : 0, m.blend === 'cutout' ? 0.3 : 0,
        m.metalness, m.roughness, m.scroll ?? 0, kind, m.belt?.[0] ?? 0, m.belt?.[1] ?? 0, m.physical === true ? 1 : 0, 0,
        ...(m.model ?? [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]), u[0], u[1], u[2], u[3], u[4], u[5], m.multiply == null ? 0 : 1, m.fade ?? 1],
      i * MATERIAL_STRIDE / 4)
    })
    this.materialBuffer = this.buffer(materials, GPUBufferUsage.UNIFORM)
    this.identity = this.buffer(new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]), GPUBufferUsage.VERTEX)
    this.partBase = []
    let parts = 0
    for (const movable of manifest.movables) {
      this.partBase.push(parts)
      parts += movable.parts.length
    }
    this.matrices = new Float32Array(Math.max(1, parts) * 16)
    this.movableMatrices = device.createBuffer({ size: this.matrices.byteLength, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST })
    this.movableVisible = manifest.movables.map(() => true)
    this.shadowing = manifest.materials.map(m => m.shadow !== false && m.blend !== 'add')
    this.frameData = new Float32Array(152)
    this.frameBuffer = device.createBuffer({ size: this.frameData.byteLength, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST })
    this.castBuffers = [0, 1].map(() => device.createBuffer({ size: 64, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST }))
    this.postBuffers = [0, 1, 2, 3, 4, 5].map(() => device.createBuffer({ size: 16, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST }))

    const filtering = (address, extra = {}) => device.createSampler({ minFilter: 'linear', magFilter: 'linear', mipmapFilter: 'linear',
      addressModeU: address, addressModeV: address, ...extra })
    this.repeatSampler = filtering('repeat', { maxAnisotropy: 8 })
    this.clampSampler = filtering('clamp-to-edge', { maxAnisotropy: 8 })
    this.skySampler = filtering('repeat', { addressModeV: 'clamp-to-edge' })
    this.postSampler = device.createSampler({ minFilter: 'linear', magFilter: 'linear', addressModeU: 'clamp-to-edge', addressModeV: 'clamp-to-edge' })
    this.compareSampler = device.createSampler({ minFilter: 'linear', magFilter: 'linear', compare: 'less-equal',
      addressModeU: 'clamp-to-edge', addressModeV: 'clamp-to-edge' })
    this.white = device.createTexture({ size: [1, 1], format: 'rgba8unorm', usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST })
    device.queue.writeTexture({ texture: this.white }, new Uint8Array([255, 255, 255, 255]), {}, [1, 1])
    this.whiteView = this.white.createView()
    this.liveMaps = [0, 1].map(() => device.createTexture({ size: [LIVE, LIVE], format: 'depth16unorm',
      usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING }))
    this.liveViews = this.liveMaps.map(t => t.createView())

    if (shadow) {
      const heights = await inflate(new Uint8Array(await pack.read(shadow.file)), shadow.width * shadow.height * 2)
      this.shadowMap = device.createTexture({ size: [shadow.width, shadow.height], format: 'r16uint',
        usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST })
      device.queue.writeTexture({ texture: this.shadowMap }, heights, { bytesPerRow: shadow.width * 2 }, [shadow.width, shadow.height])
    } else {
      this.shadowMap = device.createTexture({ size: [1, 1], format: 'r16uint', usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST })
    }

    const both = GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, pixel = GPUShaderStage.FRAGMENT
    this.frameLayout = device.createBindGroupLayout({ entries: [
      { binding: 0, visibility: both, buffer: {} },
      { binding: 1, visibility: pixel, texture: {} },
      { binding: 2, visibility: pixel, texture: {} },
      { binding: 3, visibility: pixel, texture: { sampleType: 'uint' } },
      { binding: 4, visibility: pixel, texture: { sampleType: 'depth' } },
      { binding: 5, visibility: pixel, texture: { sampleType: 'depth' } },
      { binding: 6, visibility: pixel, sampler: {} },
      { binding: 7, visibility: pixel, sampler: { type: 'comparison' } }] })
    this.materialLayout = device.createBindGroupLayout({ entries: [
      { binding: 0, visibility: both, buffer: { hasDynamicOffset: true, minBindingSize: 192 } }] })
    this.textureLayout = device.createBindGroupLayout({ entries: [
      { binding: 0, visibility: pixel, texture: {} }, { binding: 1, visibility: pixel, sampler: {} },
      { binding: 2, visibility: pixel, texture: {} }, { binding: 3, visibility: pixel, sampler: {} }] })
    this.castLayout = device.createBindGroupLayout({ entries: [
      { binding: 0, visibility: GPUShaderStage.VERTEX, buffer: {} }, { binding: 1, visibility: GPUShaderStage.VERTEX, buffer: {} }] })
    this.postLayout = device.createBindGroupLayout({ entries: [
      { binding: 0, visibility: pixel, texture: {} }, { binding: 1, visibility: pixel, texture: {} },
      { binding: 2, visibility: pixel, sampler: {} }, { binding: 3, visibility: pixel, buffer: {} }] })
    this.sceneLayout = device.createPipelineLayout({ bindGroupLayouts: [this.frameLayout, this.materialLayout, this.textureLayout] })
    this.materialGroup = device.createBindGroup({ layout: this.materialLayout,
      entries: [{ binding: 0, resource: { buffer: this.materialBuffer, size: 192 } }] })
    this.castGroups = this.castBuffers.map(buffer => device.createBindGroup({ layout: this.castLayout,
      entries: [{ binding: 0, resource: { buffer: this.frameBuffer } }, { binding: 1, resource: { buffer } }] }))

    this.vertexBuffers = [
      { arrayStride: 24, attributes: [{ shaderLocation: 0, offset: 0, format: 'float32x3' }, { shaderLocation: 1, offset: 12, format: 'snorm8x4' },
        { shaderLocation: 2, offset: 16, format: 'float32x2' }] },
      { arrayStride: 64, stepMode: 'instance', attributes: [3, 4, 5, 6].map((shaderLocation, i) => ({ shaderLocation, offset: i * 16, format: 'float32x4' })) }]
    this.plain = device.createShaderModule({ code: sceneSource(null) })
    this.modules = new Map()
    this.pipelines = new Map()
    this.pending = new Set()
    this.skyPipeline = device.createRenderPipeline({ layout: device.createPipelineLayout({ bindGroupLayouts: [this.frameLayout] }),
      vertex: { module: this.plain, entryPoint: 'sky_vertex' },
      fragment: { module: this.plain, entryPoint: 'sky_fragment', targets: [{ format: HDR }] },
      depthStencil: { format: DEPTH, depthCompare: 'always', depthWriteEnabled: false }, multisample: { count: this.samples } })
    const clamp = device.features.has('depth-clip-control')
    this.shadowPipeline = device.createRenderPipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts: [this.castLayout, this.materialLayout] }),
      vertex: { module: device.createShaderModule({ code: shadowSource }), entryPoint: 'shadow_vertex', buffers: this.vertexBuffers },
      primitive: { cullMode: 'none', unclippedDepth: clamp },
      depthStencil: { format: 'depth16unorm', depthCompare: 'less-equal', depthWriteEnabled: true, depthBias: 1, depthBiasSlopeScale: 1.5 } })
    const post = device.createShaderModule({ code: postSource })
    const postPipeline = (entryPoint, format) => device.createRenderPipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts: [this.postLayout] }),
      vertex: { module: post, entryPoint: 'post_vertex' }, fragment: { module: post, entryPoint, targets: [{ format }] } })
    this.brightPipeline = postPipeline('post_bright', HDR)
    this.blurPipeline = postPipeline('post_blur', HDR)
    this.compositePipeline = postPipeline('post_composite', targetFormat)

    this.textureGroups = new Map()
    this.textureVersion = -1
    this.clockTextures = new Map()
    this.clockMinute = null
    this.casters = [[], []]
    this.casts = [new Float32Array(16), new Float32Array(16)]
    this.opaque = []
    this.blended = []
    this.updateMovables(null, [0, 1e6, 0])
  }

  buffer(data, usage) {
    const buffer = this.device.createBuffer({ size: (data.byteLength + 3) & ~3, usage, mappedAtCreation: true })
    new Uint8Array(buffer.getMappedRange()).set(new Uint8Array(data.buffer, data.byteOffset, data.byteLength))
    buffer.unmap()
    return buffer
  }

  descriptor(module, material) {
    const blend = material.blend === 'alpha' || material.blend === 'add'
      ? { color: { srcFactor: 'one', dstFactor: material.blend === 'add' ? 'one' : 'one-minus-src-alpha' }, alpha: { srcFactor: 'zero', dstFactor: 'one' } }
      : undefined
    return { layout: this.sceneLayout,
      vertex: { module, entryPoint: 'pack_vertex', buffers: this.vertexBuffers },
      fragment: { module, entryPoint: 'pack_fragment', targets: [{ format: HDR, blend }] },
      primitive: { frontFace: 'ccw', cullMode: material.doubleSided ? 'none' : 'back' },
      // Reversed depth keeps precision across the whole site.
      depthStencil: { format: DEPTH, depthCompare: 'greater-equal', depthWriteEnabled: material.depthWrite },
      multisample: { count: this.samples } }
  }

  variant(material) {
    return `${material.blend === 'cutout' ? 'opaque' : material.blend}|${material.doubleSided ? 1 : 0}|${material.depthWrite ? 1 : 0}`
  }

  module(index) {
    let module = this.modules.get(index)
    if (!module) {
      module = this.device.createShaderModule({ code: sceneSource(this.pack.manifest.shaders[index]) })
      this.modules.set(index, module)
    }
    return module
  }

  // Surface shaders compile on first sight, and their materials draw plain until ready.
  pipeline(material) {
    const variant = this.variant(material)
    const key = `${material.shader ?? -1}|${variant}`
    const ready = this.pipelines.get(key)
    if (ready) return ready
    if (material.shader != null && !this.pending.has(key)) {
      this.pending.add(key)
      this.device.createRenderPipelineAsync(this.descriptor(this.module(material.shader), material))
        .then(made => this.pipelines.set(key, made), error => console.error(`Surface shader ${material.shader}: ${error.message}`))
    }
    const fallback = `-1|${variant}`
    let plain = this.pipelines.get(fallback)
    if (!plain) {
      plain = this.device.createRenderPipeline(this.descriptor(this.plain, material))
      this.pipelines.set(fallback, plain)
    }
    return plain
  }

  // Compiles every surface shader now and resolves to the ones that failed.
  async prepareShaders() {
    const failures = []
    const seen = new Set()
    for (const material of this.pack.manifest.materials) {
      if (material.shader == null) continue
      const key = `${material.shader}|${this.variant(material)}`
      if (seen.has(key) || this.pipelines.has(key)) continue
      seen.add(key)
      this.pending.add(key)
      this.device.pushErrorScope('validation')
      try {
        this.pipelines.set(key, await this.device.createRenderPipelineAsync(this.descriptor(this.module(material.shader), material)))
      } catch (error) {
        failures.push({ index: material.shader, error: error.message })
      }
      const error = await this.device.popErrorScope()
      if (error) failures.push({ index: material.shader, error: error.message })
    }
    return failures
  }

  // Places lift cars, landing doors and proximity doors for this frame.
  updateMovables(navigation, eye) {
    this.pack.manifest.movables.forEach((movable, index) => {
      let lift = 0, open = 0, shown = true
      const state = movable.lift != null ? navigation?.lifts[movable.lift] : null
      if (movable.kind === 'liftCar') {
        if (state) lift = state.y - state.info.stops[0]
      } else if (movable.kind === 'liftDoor') {
        shown = state && movable.stop != null ? !state.barrierOpen(movable.stop) : movable.stop !== 0
      } else if (movable.kind === 'proximity' && movable.trigger && movable.openWithin != null && movable.closedBeyond != null) {
        const d = Math.hypot(movable.trigger[0] - eye[0], movable.trigger[1] - eye[1], movable.trigger[2] - eye[2])
        const t = Math.min(1, Math.max(0, (movable.closedBeyond - d) / (movable.closedBeyond - movable.openWithin)))
        open = t * t * (3 - 2 * t)
      }
      this.movableVisible[index] = shown
      movable.parts.forEach((part, q) => {
        const m = open > 0 && part.open ? blend(part.closed, part.open, open) : part.closed
        const at = (this.partBase[index] + q) * 16
        this.matrices.set(m, at)
        this.matrices[at + 13] += lift
      })
    })
  }

  slideHidden(movable, q) {
    return movable.kind === 'slide' && Math.floor(this.time / (movable.period ?? 15)) % movable.parts.length !== q
  }

  collect(index, right, up, cx, cy, radius, statics) {
    const manifest = this.pack.manifest
    const list = []
    const inside = (lo, hi) => {
      const c = [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2]
      const r = Math.hypot(hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2]) / 2 + radius
      return Math.abs(dot(c, right) - cx) < r && Math.abs(dot(c, up) - cy) < r
    }
    const add = (chunk, buffer, instances, offset, count) => {
      if (this.shadowing[chunk.material]) list.push({ chunk, buffer, instances, offset, count })
    }
    for (const tile of this.streamer.resident.values()) {
      if (!(statics || tile.layer != null) || !inside(tile.lo, tile.hi)) continue
      for (const chunk of tile.data.chunks) if (inside(chunk.lo, chunk.hi)) add(chunk, tile.data.buffer, this.identity, 0, 1)
      for (const group of tile.data.groups) {
        if (!inside(group.lo, group.hi)) continue
        const range = manifest.sharedMeshes[group.mesh].chunks
        for (let k = range.first; k < range.first + range.count; k++) add(this.shared.chunks[k], this.shared.buffer, tile.data.buffer, group.matrixOffset, group.count)
      }
    }
    manifest.movables.forEach((movable, p) => {
      if (!this.movableVisible[p]) return
      movable.parts.forEach((part, q) => {
        const slot = this.partBase[p] + q
        let lo = [this.matrices[slot * 16 + 12] - 30, this.matrices[slot * 16 + 13] - 30, this.matrices[slot * 16 + 14] - 30]
        let hi = lo.map(v => v + 60)
        if (movable.bounds) { lo = movable.bounds.min; hi = movable.bounds.max }
        if (!inside(lo, hi) || this.slideHidden(movable, q)) return
        for (let k = part.chunks.first; k < part.chunks.first + part.chunks.count; k++) {
          add(this.movableData.chunks[k], this.movableData.buffer, this.movableMatrices, slot * 64, 1)
        }
      })
    })
    this.casters[index] = list
  }

  prepare(aspect) {
    const manifest = this.pack.manifest, environment = manifest.environment, camera = this.camera
    const vertical = Math.max(camera.fieldOfView * Math.PI / 180, 2 * Math.atan(Math.tan(27 * Math.PI / 180) / aspect))
    const f = 1 / Math.tan(vertical / 2), near = 0.1
    const projection = new Float32Array([f / aspect, 0, 0, 0, 0, f, 0, 0, 0, 0, 0, -1, 0, 0, near, 0])
    const cy = Math.cos(camera.yaw), sy = Math.sin(camera.yaw), cp = Math.cos(camera.pitch), sp = Math.sin(camera.pitch)
    const right = [cy, 0, -sy], forward = [-sy * cp, sp, -cy * cp]
    const up = cross(right, forward)
    const eye = camera.position
    const view = new Float32Array([right[0], up[0], -forward[0], 0, right[1], up[1], -forward[1], 0, right[2], up[2], -forward[2], 0,
      -dot(right, eye), -dot(up, eye), dot(forward, eye), 1])
    const inverseView = new Float32Array([...right, 0, ...up, 0, -forward[0], -forward[1], -forward[2], 0, ...eye, 1])
    const sun = normalize(environment.sunDirection)
    const tangent = Math.tan(vertical / 2)
    const sky = environment.sky != null ? this.streamer.textures.texture(environment.sky) : null
    const probe = (environment.probe != null ? this.streamer.textures.texture(environment.probe) : null) ?? sky
    const d = this.frameData
    d.fill(0)
    d.set(multiply(projection, view), 0)
    d.set([...eye, Math.max(1, environment.fogEnd - environment.fogStart)], 16)
    d.set([...sun, 0.85], 20)
    d.set([...linear3(environment.sunColor), 1], 24)
    d.set([...linear3(environment.skyZenith), 1], 28)
    d.set([...linear3(environment.skyHorizon), 1], 32)
    d.set([...linear3(environment.fogColor), environment.fogStart], 36)
    d.set(right.map(v => v * tangent * aspect), 40)
    d.set(up.map(v => v * tangent), 44)
    d.set(forward, 48)
    d.set([this.time, sky ? 1 : 0, environment.emissionStrength ?? 1, 0], 52)
    const shadow = environment.shadow
    if (shadow) {
      const m = shadow.matrix
      d.set(m, 56)
      d.set([shadow.width, shadow.height, 0.08 / shadow.depth, 1], 68)
      const r0 = m[0] * m[0] + m[1] * m[1] + m[2] * m[2], r1 = m[4] * m[4] + m[5] * m[5] + m[6] * m[6], r2 = m[8] * m[8] + m[9] * m[9] + m[10] * m[10]
      d.set([r2 / r0, r2 / r1, 0.2 * Math.sqrt(r2), environment.shadowDistance ?? 0], 72)
    }
    const strengths = this.lightOverride ?? [environment.sunStrength ?? 1, environment.ambientStrength ?? 1, environment.shadowFloor ?? 0.25]
    d.set([...strengths, Math.max(0, (probe?.mipLevelCount ?? 1) - 3)], 76)
    d.set(view, 80)
    d.set(inverseView, 96)
    if (this.liveShadows && shadow) {
      const lightRight = normalize(cross([0, 1, 0], sun)), lightUp = cross(sun, lightRight)
      const close = 40, reach = environment.shadowDistance ?? 420
      const texels = [], ranges = []
      ;[close, reach].forEach((radius, index) => {
        const texel = 2 * radius / LIVE
        const cx = Math.round(dot(eye, lightRight) / texel) * texel, cy = Math.round(dot(eye, lightUp) / texel) * texel
        const top = 500, range = top + radius + 60
        const x = [...lightRight.map(v => v / radius), -cx / radius], y = [...lightUp.map(v => v / radius), -cy / radius]
        const z = [...sun.map(v => -v / range), (dot(eye, sun) + top) / range]
        this.casts[index] = rows(x, y, z)
        d.set(rows(x.map((v, i) => v * 0.5 + (i === 3 ? 0.5 : 0)), y.map((v, i) => v * -0.5 + (i === 3 ? 0.5 : 0)), z), index === 0 ? 112 : 128)
        texels.push(texel)
        ranges.push(range)
        this.collect(index, lightRight, lightUp, cx, cy, radius, index === 0)
      })
      d.set([close, close * 0.8, texels[0] * 1.5, 1], 144)
      d.set([0.02 / ranges[0], texels[1] * 0.5, 0.1 / ranges[1], 0.75 / LIVE], 148)
    } else {
      this.casters = [[], []]
    }
    this.device.queue.writeBuffer(this.frameBuffer, 0, d)
    this.casts.forEach((m, i) => this.device.queue.writeBuffer(this.castBuffers[i], 0, m))
    this.device.queue.writeBuffer(this.movableMatrices, 0, this.matrices)

    // Cull against a finite frustum that shares the reversed projection's sides.
    const far = 4000
    const finite = new Float32Array([f / aspect, 0, 0, 0, 0, f, 0, 0, 0, 0, far / (near - far), -1, 0, 0, near * far / (near - far), 0])
    const sides = planes(multiply(finite, view))
    const opaque = [], blended = []
    const add = (chunk, buffer, instances, offset, count, depth) => {
      const m = manifest.materials[chunk.material]
      const translucent = m.blend === 'alpha' || m.blend === 'add' || !m.depthWrite
      const item = { chunk, buffer, instances, offset, count, order: m.order, depth }
      if (translucent) blended.push(item); else opaque.push(item)
    }
    const span = (lo, hi) => Math.hypot(Math.max(lo[0] - eye[0], eye[0] - hi[0], 0), Math.max(lo[1] - eye[1], eye[1] - hi[1], 0),
      Math.max(lo[2] - eye[2], eye[2] - hi[2], 0))
    const centre = (lo, hi) => Math.hypot((lo[0] + hi[0]) / 2 - eye[0], (lo[1] + hi[1]) / 2 - eye[1], (lo[2] + hi[2]) / 2 - eye[2])
    const props = this.streamer.configuration.propDistance
    for (const tile of this.streamer.resident.values()) {
      if (!visible(tile.lo, tile.hi, sides)) continue
      for (const chunk of tile.data.chunks) {
        if (visible(chunk.lo, chunk.hi, sides)) add(chunk, tile.data.buffer, this.identity, 0, 1, centre(chunk.lo, chunk.hi))
      }
      for (const group of tile.data.groups) {
        if (!visible(group.lo, group.hi, sides) || span(group.lo, group.hi) >= props) continue
        const range = manifest.sharedMeshes[group.mesh].chunks
        for (let k = range.first; k < range.first + range.count; k++) {
          add(this.shared.chunks[k], this.shared.buffer, tile.data.buffer, group.matrixOffset, group.count, centre(group.lo, group.hi))
        }
      }
    }
    manifest.movables.forEach((movable, p) => {
      movable.parts.forEach((part, q) => {
        const slot = this.partBase[p] + q
        let depth = Math.hypot(this.matrices[slot * 16 + 12] - eye[0], this.matrices[slot * 16 + 13] - eye[1], this.matrices[slot * 16 + 14] - eye[2])
        if (movable.bounds) {
          if (!visible(movable.bounds.min, movable.bounds.max, sides)) return
          depth = span(movable.bounds.min, movable.bounds.max)
        }
        if (this.slideHidden(movable, q) || !this.movableVisible[p] || depth >= props) return
        for (let k = part.chunks.first; k < part.chunks.first + part.chunks.count; k++) {
          add(this.movableData.chunks[k], this.movableData.buffer, this.movableMatrices, slot * 64, 1, depth)
        }
      })
    })
    // Opaque draws group by material. Blended draws go by order, then back to front.
    opaque.sort((a, b) => a.chunk.material - b.chunk.material)
    blended.sort((a, b) => a.order - b.order || b.depth - a.depth)
    this.opaque = opaque
    this.blended = blended

    const date = this.clockDate ?? new Date()
    const minute = Math.floor(date.getTime() / 60000)
    if (minute !== this.clockMinute) {
      this.clockMinute = minute
      for (const clock of manifest.clocks ?? []) {
        const texture = drawClock(this.device, clock, date, this.clockTextures.get(clock.material)?.texture)
        if (texture) this.clockTextures.set(clock.material, { texture, view: texture.createView() })
      }
      this.textureGroups.clear()
    }
  }

  textureGroup(index, material) {
    const textures = this.streamer.textures
    if (textures.version !== this.textureVersion) {
      this.textureVersion = textures.version
      this.textureGroups.clear()
    }
    let group = this.textureGroups.get(index)
    if (!group) {
      const view = t => (t != null ? textures.texture(t)?.createView() : null) ?? this.whiteView
      const covered = material.multiplyLayer == null || this.streamer.configuration.enabledLayers.has(material.multiplyLayer)
      group = this.device.createBindGroup({ layout: this.textureLayout, entries: [
        { binding: 0, resource: this.clockTextures.get(index)?.view ?? view(material.texture) },
        { binding: 1, resource: material.clamp ? this.clampSampler : this.repeatSampler },
        { binding: 2, resource: view(covered ? material.multiply : material.multiplyHidden) },
        { binding: 3, resource: material.multiplyClamp === false ? this.repeatSampler : this.clampSampler }] })
      this.textureGroups.set(index, group)
    }
    return group
  }

  // Call after showing or hiding a layer that swaps a material's light mask.
  layersChanged() {
    this.textureGroups.clear()
  }

  resize(width, height) {
    if (this.width === width && this.height === height) return
    this.width = width
    this.height = height
    for (const t of [this.hdr, this.hdrSamples, this.depthTarget, this.bloomA, this.bloomB]) t?.destroy()
    const make = (format, w, h, sampleCount, sampled) => this.device.createTexture({ size: [Math.max(1, w), Math.max(1, h)], format, sampleCount,
      usage: GPUTextureUsage.RENDER_ATTACHMENT | (sampled ? GPUTextureUsage.TEXTURE_BINDING : 0) })
    this.hdr = make(HDR, width, height, 1, true)
    this.hdrSamples = make(HDR, width, height, this.samples, false)
    this.depthTarget = make(DEPTH, width, height, this.samples, false)
    this.bloomA = make(HDR, width >> 1, height >> 1, 1, true)
    this.bloomB = make(HDR, width >> 1, height >> 1, 1, true)
    this.views = { hdr: this.hdr.createView(), hdrSamples: this.hdrSamples.createView(), depth: this.depthTarget.createView(),
      bloomA: this.bloomA.createView(), bloomB: this.bloomB.createView() }
  }

  draw(pass, items, bindMaterial) {
    let current = -1, vertices = null, vertexOffset = -1, instances = null, instanceOffset = -1, indices = null, indexOffset = -1
    for (const item of items) {
      const chunk = item.chunk
      if (chunk.material !== current) {
        current = chunk.material
        bindMaterial(current)
      }
      if (vertices !== item.buffer || vertexOffset !== chunk.vertexOffset) {
        vertices = item.buffer
        vertexOffset = chunk.vertexOffset
        pass.setVertexBuffer(0, item.buffer, chunk.vertexOffset)
      }
      if (instances !== item.instances || instanceOffset !== item.offset) {
        instances = item.instances
        instanceOffset = item.offset
        pass.setVertexBuffer(1, item.instances, item.offset)
      }
      if (indices !== item.buffer || indexOffset !== chunk.indexOffset) {
        indices = item.buffer
        indexOffset = chunk.indexOffset
        pass.setIndexBuffer(item.buffer, 'uint16', chunk.indexOffset)
      }
      pass.drawIndexed(chunk.indexCount, item.count)
    }
  }

  // Draws the scene into the target view, whose format is the one given at creation.
  render(target, width, height) {
    const device = this.device, manifest = this.pack.manifest, environment = manifest.environment
    this.resize(width, height)
    this.prepare(width / Math.max(1, height))
    const encoder = device.createCommandEncoder()
    for (let index = 0; index < 2; index++) {
      const pass = encoder.beginRenderPass({ colorAttachments: [],
        depthStencilAttachment: { view: this.liveViews[index], depthClearValue: 1, depthLoadOp: 'clear', depthStoreOp: 'store' } })
      pass.setPipeline(this.shadowPipeline)
      pass.setBindGroup(0, this.castGroups[index])
      this.draw(pass, this.casters[index], material => pass.setBindGroup(1, this.materialGroup, [material * MATERIAL_STRIDE]))
      pass.end()
    }

    const textures = this.streamer.textures
    const sky = environment.sky != null ? textures.texture(environment.sky) : null
    const probe = (environment.probe != null ? textures.texture(environment.probe) : null) ?? sky
    if (this.frameSky !== sky || this.frameProbe !== probe || !this.frameGroup) {
      this.frameSky = sky
      this.frameProbe = probe
      this.frameGroup = device.createBindGroup({ layout: this.frameLayout, entries: [
        { binding: 0, resource: { buffer: this.frameBuffer } },
        { binding: 1, resource: sky?.createView() ?? this.whiteView },
        { binding: 2, resource: probe?.createView() ?? this.whiteView },
        { binding: 3, resource: this.shadowMap.createView() },
        { binding: 4, resource: this.liveViews[0] },
        { binding: 5, resource: this.liveViews[1] },
        { binding: 6, resource: this.skySampler },
        { binding: 7, resource: this.compareSampler }] })
    }
    const pass = encoder.beginRenderPass({
      colorAttachments: [{ view: this.views.hdrSamples, resolveTarget: this.views.hdr, loadOp: 'clear', storeOp: 'discard', clearValue: [0, 0, 0, 1] }],
      depthStencilAttachment: { view: this.views.depth, depthClearValue: 0, depthLoadOp: 'clear', depthStoreOp: 'discard' } })
    pass.setBindGroup(0, this.frameGroup)
    pass.setPipeline(this.skyPipeline)
    pass.draw(3)
    const stats = { drawCalls: 0, triangles: 0, nearShadowDraws: this.casters[0].length, farShadowDraws: this.casters[1].length }
    const items = this.opaque.concat(this.blended)
    this.draw(pass, items, index => {
      const material = manifest.materials[index]
      pass.setPipeline(this.pipeline(material))
      pass.setBindGroup(1, this.materialGroup, [index * MATERIAL_STRIDE])
      pass.setBindGroup(2, this.textureGroup(index, material))
    })
    for (const item of items) stats.triangles += item.chunk.indexCount / 3 * item.count
    stats.drawCalls = items.length
    this.statistics = stats
    pass.end()

    const bloom = environment.bloom ?? [1, 0]
    const exposure = environment.exposure ?? 1
    let slot = 0
    const post = (pipeline, to, source, other, values) => {
      const buffer = this.postBuffers[slot++]
      device.queue.writeBuffer(buffer, 0, new Float32Array(values))
      const p = encoder.beginRenderPass({ colorAttachments: [{ view: to, loadOp: 'clear', storeOp: 'store' }] })
      p.setPipeline(pipeline)
      p.setBindGroup(0, device.createBindGroup({ layout: this.postLayout, entries: [{ binding: 0, resource: source }, { binding: 1, resource: other },
        { binding: 2, resource: this.postSampler }, { binding: 3, resource: { buffer } }] }))
      p.draw(3)
      p.end()
    }
    const v = this.views
    if (bloom[1] > 0) {
      post(this.brightPipeline, v.bloomA, v.hdr, this.whiteView, [bloom[0], bloom[1], exposure, 0])
      for (const spread of [1, 2]) {
        post(this.blurPipeline, v.bloomB, v.bloomA, this.whiteView, [0, 0, spread / this.bloomA.width, 0])
        post(this.blurPipeline, v.bloomA, v.bloomB, this.whiteView, [0, 0, 0, spread / this.bloomA.height])
      }
    }
    post(this.compositePipeline, target, v.hdr, bloom[1] > 0 ? v.bloomA : v.hdr, [bloom[0], bloom[1], exposure, 0])
    device.queue.submit([encoder.finish()])
  }
}
