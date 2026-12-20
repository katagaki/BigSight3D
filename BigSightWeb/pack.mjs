import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { gzipSync } from 'node:zlib'

const execFileAsync = promisify(execFile)
const MAGIC_BST2 = 0x32545342
const world = JSON.parse(fs.readFileSync('raw/world.json'))
const tiles = new Map()
const maxJobs = Math.max(1, Math.floor(os.cpus().length / 2))

function save(name, b) {
  const bytes = gzipSync(b, { level: 6 })
  if (bytes.length > 25 * 1024 ** 2) throw Error(name + ' exceeds Workers limit')
  fs.writeFileSync('public/data/' + name + '.bin', bytes)
}

function packU16DeltaSplit(arr) {
  const n = arr.length
  const out = Buffer.allocUnsafe(n * 2)
  let prev = 0
  for (let i = 0; i < n; i++) {
    const v = arr[i]
    const d = (v - prev) & 0xffff
    prev = v
    out[i] = d & 0xff
    out[n + i] = d >>> 8
  }
  return out
}

function emitChunk(parts, matId, ids, a, n) {
  let chunks = 0
  let offset = 0
  while (offset < ids.length) {
    const remap = new Map()
    const vertIds = []
    const localIdx = []
    while (offset < ids.length) {
      const i0 = ids[offset], i1 = ids[offset + 1], i2 = ids[offset + 2]
      let add = 0
      if (!remap.has(i0)) add++
      if (i1 !== i0 && !remap.has(i1)) add++
      if (i2 !== i0 && i2 !== i1 && !remap.has(i2)) add++
      if (vertIds.length + add > 65535 && localIdx.length > 0) break
      for (const idx of [i0, i1, i2]) {
        let j = remap.get(idx)
        if (j === undefined) {
          j = vertIds.length
          remap.set(idx, j)
          vertIds.push(idx)
        }
        localIdx.push(j)
      }
      offset += 3
    }

    const vc = vertIds.length, ic = localIdx.length
    let x0 = Infinity, x1 = -Infinity, y0 = Infinity, y1 = -Infinity, z0 = Infinity, z1 = -Infinity
    let u0 = Infinity, u1 = -Infinity, v0 = Infinity, v1 = -Infinity
    for (let j = 0; j < vc; j++) {
      const i = vertIds[j]
      const x = a[i * 3], y = a[i * 3 + 1], z = a[i * 3 + 2]
      const u = a[n * 6 + i * 2], v = a[n * 6 + i * 2 + 1]
      if (x < x0) x0 = x; if (x > x1) x1 = x
      if (y < y0) y0 = y; if (y > y1) y1 = y
      if (z < z0) z0 = z; if (z > z1) z1 = z
      if (u < u0) u0 = u; if (u > u1) u1 = u
      if (v < v0) v0 = v; if (v > v1) v1 = v
    }
    const xSpan = x1 - x0, ySpan = y1 - y0, zSpan = z1 - z0
    const uSpan = u1 - u0, vSpan = v1 - v0
    const quantPos = Math.max(xSpan, ySpan, zSpan) <= 128
    const quantUV = Number.isFinite(u0) && Number.isFinite(u1) && Number.isFinite(v0) && Number.isFinite(v1) && uSpan <= 4096 && vSpan <= 4096
    const flags = (quantPos ? 1 : 0) | (quantUV ? 2 : 0)

    parts.push(Buffer.from(new Uint32Array([matId, vc, ic, flags]).buffer))
    if (quantPos) {
      parts.push(Buffer.from(new Float32Array([x0, y0, z0, xSpan, ySpan, zSpan]).buffer))
      const sx = xSpan > 0 ? 65535 / xSpan : 0
      const sy = ySpan > 0 ? 65535 / ySpan : 0
      const sz = zSpan > 0 ? 65535 / zSpan : 0
      const qx = new Uint16Array(vc), qy = new Uint16Array(vc), qz = new Uint16Array(vc)
      for (let j = 0; j < vc; j++) {
        const i = vertIds[j]
        qx[j] = Math.round((a[i * 3] - x0) * sx)
        qy[j] = Math.round((a[i * 3 + 1] - y0) * sy)
        qz[j] = Math.round((a[i * 3 + 2] - z0) * sz)
      }
      parts.push(packU16DeltaSplit(qx), packU16DeltaSplit(qy), packU16DeltaSplit(qz))
    } else {
      const xs = new Float32Array(vc), ys = new Float32Array(vc), zs = new Float32Array(vc)
      for (let j = 0; j < vc; j++) {
        const i = vertIds[j]
        xs[j] = a[i * 3]; ys[j] = a[i * 3 + 1]; zs[j] = a[i * 3 + 2]
      }
      parts.push(Buffer.from(xs.buffer), Buffer.from(ys.buffer), Buffer.from(zs.buffer))
    }

    const nxs = new Int8Array(vc), nys = new Int8Array(vc), nzs = new Int8Array(vc)
    for (let j = 0; j < vc; j++) {
      const i = vertIds[j]
      nxs[j] = Math.max(-127, Math.min(127, Math.round(a[n * 3 + i * 3] * 127)))
      nys[j] = Math.max(-127, Math.min(127, Math.round(a[n * 3 + i * 3 + 1] * 127)))
      nzs[j] = Math.max(-127, Math.min(127, Math.round(a[n * 3 + i * 3 + 2] * 127)))
    }
    parts.push(Buffer.from(nxs.buffer), Buffer.from(nys.buffer), Buffer.from(nzs.buffer))

    if (quantUV) {
      parts.push(Buffer.from(new Float32Array([u0, v0, uSpan, vSpan]).buffer))
      const su = uSpan > 0 ? 65535 / uSpan : 0
      const sv = vSpan > 0 ? 65535 / vSpan : 0
      const qu = new Uint16Array(vc), qv = new Uint16Array(vc)
      for (let j = 0; j < vc; j++) {
        const i = vertIds[j]
        qu[j] = Math.round((a[n * 6 + i * 2] - u0) * su)
        qv[j] = Math.round((a[n * 6 + i * 2 + 1] - v0) * sv)
      }
      parts.push(packU16DeltaSplit(qu), packU16DeltaSplit(qv))
    } else {
      const us = new Float32Array(vc), vs = new Float32Array(vc)
      for (let j = 0; j < vc; j++) {
        const i = vertIds[j]
        us[j] = a[n * 6 + i * 2]; vs[j] = a[n * 6 + i * 2 + 1]
      }
      parts.push(Buffer.from(us.buffer), Buffer.from(vs.buffer))
    }

    parts.push(packU16DeltaSplit(Uint16Array.from(localIdx)))
    chunks++
  }
  return chunks
}

let total = 0
for (let m = 0; m < world.mats.length; m++) {
  const buf = fs.readFileSync('raw/' + m), n = buf.readUInt32LE(0)
  const a = new Float32Array(buf.buffer, buf.byteOffset + 4, n * 8)
  const idx = new Uint32Array(buf.buffer, buf.byteOffset + 4 + n * 32, (buf.length - 4 - n * 32) / 4)
  total += idx.length / 3
  const groups = new Map()
  const detail = world.mats[m].name !== 'rinkaiLetter'
  for (let i = 0; i < idx.length; i += 3) {
    const p = idx[i] * 3, q = idx[i + 1] * 3, r = idx[i + 2] * 3
    const x = a[p], z = a[p + 2]
    let key = Math.max(Math.abs(x - a[q]), Math.abs(x - a[r]), Math.abs(z - a[q + 2]), Math.abs(z - a[r + 2])) > 48
      ? 'base' : Math.floor(x / 64) + '_' + Math.floor(z / 64)
    const u = a[q] - x, v = a[q + 1] - a[p + 1], w = a[q + 2] - z
    const l = a[r] - x, h = a[r + 1] - a[p + 1], d = a[r + 2] - z
    if (detail && key !== 'base' && (v * d - w * h) ** 2 + (w * l - u * d) ** 2 + (u * h - v * l) ** 2 < 0.36)
      key += '~'
    if (world.mats[m].name === 'promenadeTree') key = 'promenade'
    if (!groups.has(key)) groups.set(key, [])
    groups.get(key).push(idx[i], idx[i + 1], idx[i + 2])
  }
  for (const [key, ids] of groups) {
    if (!tiles.has(key)) tiles.set(key, { count: 0, parts: [] })
    const entry = tiles.get(key)
    entry.count += emitChunk(entry.parts, m, ids, a, n)
  }
}

for (const [key, entry] of tiles) {
  const header = Buffer.from(new Uint32Array([MAGIC_BST2, entry.count]).buffer)
  save(key, Buffer.concat([header, ...entry.parts]))
}
world.tiles = [...tiles.keys()]
save('world', JSON.stringify(world))

// Convert referenced textures to WebP with a persistent temp cache.
const usedImages = new Set(Object.values(world.env))
const collect = obj => {
  if (obj.image) usedImages.add(obj.image)
  if (obj.multiply) usedImages.add(obj.multiply)
}
world.mats.forEach(collect)
world.signs.forEach(collect)
for (const l of world.lifts || []) {
  (l.cabin || []).forEach(collect)
  for (const d of l.doors || []) d.forEach(collect)
}
if (world.station?.flaps) {
  (world.station.flaps.faces || []).forEach(collect)
  collect(world.station.flaps.edge)
}

const cacheDir = path.join(os.tmpdir(), 'BigSightWebTexCache')
fs.mkdirSync(cacheDir, { recursive: true })
const imageList = [...usedImages]
let cursor = 0
async function worker() {
  while (cursor < imageList.length) {
    const file = imageList[cursor++]
    const hash = file.replace(/\.webp$/, '')
    const srcPng = path.join('raw/tex', hash + '.png')
    const cached = path.join(cacheDir, hash + '-q82.webp')
    const dst = path.join('public/data', file)
    if (fs.existsSync(cached)) {
      fs.copyFileSync(cached, dst)
    } else if (fs.existsSync(srcPng)) {
      await execFileAsync('cwebp', ['-quiet', '-q', '82', srcPng, '-o', cached])
      fs.copyFileSync(cached, dst)
    }
  }
}
await Promise.all(Array.from({ length: maxJobs }, worker))

// Remove stale files from public/data
const keep = new Set([...usedImages, 'world.bin', ...world.tiles.map(k => k + '.bin')])
for (const f of fs.readdirSync('public/data')) {
  if (!keep.has(f)) fs.unlinkSync(path.join('public/data', f))
}

console.log(total, 'triangles', tiles.size, 'tiles', world.stops.length, 'locations', usedImages.size, 'textures')
