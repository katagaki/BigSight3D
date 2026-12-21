// Checks a --web package under Dawn for Node: every surface shader compiles, buffers are aligned, and named views render to PNG.
// Usage: node check.mjs PACK [--poses POSES_JSON] [--bc] [--render OUT_DIR [--size=WxH] NAME ...]
import fs from 'node:fs'
import path from 'node:path'
import { create, globals } from 'webgpu'
import { PNG } from 'pngjs'
import { Pack, Session, TEXTURES, features } from './session.js'
import { WALKER } from './navigation.js'

Object.assign(globalThis, globals)
const args = process.argv.slice(2)
const root = args.shift()
let poses = {}
if (args[0] === '--poses') {
  poses = JSON.parse(fs.readFileSync(args[1]))
  args.splice(0, 2)
}
let failed = false
const check = (ok, text) => {
  console.log((ok ? 'PASS ' : 'FAIL ') + text)
  if (!ok) failed = true
}

globalThis.gpu = create([])
const adapter = await gpu.requestAdapter()
const bc = args.includes('--bc')
if (bc) args.splice(args.indexOf('--bc'), 1)
const device = await adapter.requestDevice({ requiredFeatures: features(adapter).map(f => (bc && f === TEXTURES[0] ? TEXTURES[1] : f)) })
let problems = []
device.addEventListener('uncapturederror', e => problems.push(e.error.message))
const pack = await Pack.open(async file => {
  const b = await fs.promises.readFile(path.join(root, file))
  return b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength)
})
const format = 'rgba8unorm-srgb'
const session = await Session.create(device, pack, format)
const manifest = pack.manifest

const failures = await session.renderer.prepareShaders()
for (const f of failures.slice(0, 5)) console.log(`  shader ${f.index}: ${f.error.split('\n').slice(0, 4).join(' ')}`)
check(failures.length === 0, `All ${manifest.shaders.length} surface shaders translate to WGSL and compile`)
check(manifest.textures.every(t => t.width % (t.format.includes('8x8') ? 8 : 4) === 0 && t.height % (t.format.includes('8x8') ? 8 : 4) === 0),
  'Every texture is a whole number of blocks')

const start = pack.spawn('Entrance Hall')
session.teleport(start)
await session.streamer.loadAll(session.walker.eyePosition)
let aligned = true
for (const tile of session.streamer.resident.values()) {
  for (const c of tile.data.chunks) if (c.vertexOffset % 4 || c.indexOffset % 2) aligned = false
  for (const g of tile.data.groups) if (g.matrixOffset % 4) aligned = false
}
check(aligned, `Vertex, index and matrix offsets are aligned in ${session.streamer.resident.size} tiles`)
check(session.navigation.ground([start.position[0], start.position[2]], start.position[1] + 0.3) > start.position[1] - 1, 'The entrance has floor under it')
const before = [...session.walker.position]
session.input.forward = 1
for (let i = 0; i < 120; i++) session.update(1 / 60)
session.input.forward = 0
const moved = Math.hypot(session.walker.position[0] - before[0], session.walker.position[2] - before[2])
check(moved > 2 && moved < 12, `Walking forward for two seconds moves ${moved.toFixed(1)} m`)

const i = args.indexOf('--render')
if (i >= 0) {
  const out = args[i + 1]
  fs.mkdirSync(out, { recursive: true })
  let width = 1280, height = 800
  for (const name of args.slice(i + 2)) {
    if (name.startsWith('--size=')) {
      [width, height] = name.slice(7).split('x').map(Number)
      continue
    }
    if (name.startsWith('--time=')) {
      session.renderer.time = Number(name.slice(7))
      continue
    }
    const pose = poses[name], spawn = pack.spawn(name)
    if (pose) {
      session.walker.flying = true
      session.setLayer('West passage shutters', pose.closed === true)
      session.walker.position = [pose.x, pose.y - WALKER.eye, pose.z]
      session.walker.yaw = pose.yaw
      session.walker.pitch = pose.pitch
      session.fieldOfView = pose.fov
    } else if (spawn) {
      session.teleport(spawn)
    } else {
      check(false, 'Spawn or pose exists: ' + name)
      continue
    }
    await session.streamer.loadAll(session.walker.eyePosition)
    session.update(0)
    if (pose) session.renderer.camera.position = [pose.x, pose.y, pose.z]
    const target = device.createTexture({ size: [width, height], format, usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC })
    session.renderer.render(target.createView(), width, height)
    const row = Math.ceil(width * 4 / 256) * 256
    const buffer = device.createBuffer({ size: row * height, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ })
    const encoder = device.createCommandEncoder()
    encoder.copyTextureToBuffer({ texture: target }, { buffer, bytesPerRow: row }, [width, height])
    device.queue.submit([encoder.finish()])
    await buffer.mapAsync(GPUMapMode.READ)
    const data = new Uint8Array(buffer.getMappedRange())
    const png = new PNG({ width, height })
    for (let y = 0; y < height; y++) png.data.set(data.subarray(y * row, y * row + width * 4), y * width * 4)
    fs.writeFileSync(path.join(out, name.replaceAll('/', '-') + '.png'), PNG.sync.write(png))
    buffer.unmap()
    const s = session.renderer.statistics
    console.log(`  rendered ${name}: ${s.drawCalls} draws, ${s.triangles} triangles, shadow draws ${s.nearShadowDraws} near and ${s.farShadowDraws} far`)
  }
}
await device.queue.onSubmittedWorkDone()
for (const p of problems.slice(0, 5)) console.log('  ' + p.split('\n').slice(0, 6).join(' | '))
check(problems.length === 0, 'WebGPU reported no validation errors')
console.log(failed ? 'Some web package checks failed' : 'All web package checks passed')
process.exit(failed ? 1 : 0)
