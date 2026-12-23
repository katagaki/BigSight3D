// Opens a .bspack baked with --web and keeps the tiles around the viewer resident within a byte budget.

export async function inflate(bytes, size) {
  const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate-raw'))
  const out = new Uint8Array(await new Response(stream).arrayBuffer())
  if (out.length !== size) throw new Error('Corrupt payload')
  return out
}

export class Pack {
  // read(path) resolves to an ArrayBuffer of that file inside the package.
  static async open(read) {
    const pack = new Pack()
    pack.read = read
    pack.manifest = JSON.parse(new TextDecoder().decode(await read('manifest.json')))
    const m = pack.manifest
    if (m.format !== 'bigsight.pack' || m.version !== 4) throw new Error('Unsupported package version ' + m.version)
    if (m.compression !== 'deflate') throw new Error('This package was not baked with --web')
    return pack
  }

  spawn(name) {
    return this.manifest.spawnPoints.find(s => s.name === name)
  }

  area(position) {
    for (const a of this.manifest.areas) {
      if (position[1] < a.minY || position[1] >= a.maxY) continue
      const o = a.outline
      let inside = false
      for (let i = 0, j = o.length - 2; i < o.length; j = i, i += 2) {
        if ((o[i + 1] > position[2]) !== (o[j + 1] > position[2])
          && position[0] < (o[j] - o[i]) * (position[2] - o[i + 1]) / (o[j + 1] - o[i + 1]) + o[i]) inside = !inside
      }
      if (inside) return a
    }
    return null
  }
}

export class PackBuffer {
  static async load(pack, device, file) {
    const data = await pack.read(file)
    const view = new DataView(data)
    const u = o => view.getUint32(o, true)
    const v = o => [view.getFloat32(o, true), view.getFloat32(o + 4, true), view.getFloat32(o + 8, true)]
    const version = u(4)
    if (u(0) !== 0x4c545342 || (version !== 1 && version !== 2)) throw new Error('Unsupported tile ' + file)
    const chunkCount = u(8), groupCount = u(12), size = u(16)
    const out = new PackBuffer()
    out.chunks = []
    out.groups = []
    const vertexCounts = []
    for (let i = 0; i < chunkCount; i++) {
      const o = 24 + i * 44
      vertexCounts.push(u(o + 8))
      out.chunks.push({ material: u(o), vertexOffset: u(o + 4), indexOffset: u(o + 12), indexCount: u(o + 16), lo: v(o + 20), hi: v(o + 32) })
    }
    for (let i = 0; i < groupCount; i++) {
      const o = 24 + chunkCount * 44 + i * 36
      out.groups.push({ mesh: u(o), matrixOffset: u(o + 4), count: u(o + 8), lo: v(o + 12), hi: v(o + 24) })
    }
    const start = 24 + chunkCount * 44 + groupCount * 36
    const length = Math.max(16, (size + 3) & ~3)
    out.buffer = device.createBuffer({ size: length, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.INDEX, mappedAtCreation: true })
    const mapped = out.buffer.getMappedRange()
    if (version === 1) {
      const payload = await inflate(new Uint8Array(data, start), size)
      new Uint8Array(mapped).set(payload)
    } else {
      const packedSize = u(start)
      const packed = await inflate(new Uint8Array(data, start + 4), packedSize)
      const pv = new DataView(packed.buffer, packed.byteOffset, packed.byteLength)
      const dv = new DataView(mapped)
      const dstBytes = new Uint8Array(mapped)
      let off = 0
      for (let i = 0; i < chunkCount; i++) {
        const c = out.chunks[i], vc = vertexCounts[i], ic = c.indexCount
        const flags = packed[off++]
        const vb = c.vertexOffset
        if (flags & 1) {
          const sx = (c.hi[0] - c.lo[0]) / 65535, sy = (c.hi[1] - c.lo[1]) / 65535, sz = (c.hi[2] - c.lo[2]) / 65535
          const xOff = off, yOff = xOff + vc * 2, zOff = yOff + vc * 2
          off = zOff + vc * 2
          let px = 0, py = 0, pz = 0
          for (let k = 0; k < vc; k++) {
            px = (px + pv.getUint16(xOff + k * 2, true)) & 0xffff
            py = (py + pv.getUint16(yOff + k * 2, true)) & 0xffff
            pz = (pz + pv.getUint16(zOff + k * 2, true)) & 0xffff
            const vo = vb + k * 24
            dv.setFloat32(vo, c.lo[0] + px * sx, true)
            dv.setFloat32(vo + 4, c.lo[1] + py * sy, true)
            dv.setFloat32(vo + 8, c.lo[2] + pz * sz, true)
          }
        } else {
          const xOff = off, yOff = xOff + vc * 4, zOff = yOff + vc * 4
          off = zOff + vc * 4
          for (let k = 0; k < vc; k++) {
            const vo = vb + k * 24
            dv.setFloat32(vo, pv.getFloat32(xOff + k * 4, true), true)
            dv.setFloat32(vo + 4, pv.getFloat32(yOff + k * 4, true), true)
            dv.setFloat32(vo + 8, pv.getFloat32(zOff + k * 4, true), true)
          }
        }
        const nxOff = off, nyOff = nxOff + vc, nzOff = nyOff + vc
        off = nzOff + vc
        for (let k = 0; k < vc; k++) {
          const vo = vb + k * 24
          dstBytes[vo + 12] = packed[nxOff + k]
          dstBytes[vo + 13] = packed[nyOff + k]
          dstBytes[vo + 14] = packed[nzOff + k]
          dstBytes[vo + 15] = 0
        }
        if (flags & 2) {
          const u0 = pv.getFloat32(off, true), v0 = pv.getFloat32(off + 4, true)
          const su = pv.getFloat32(off + 8, true) / 65535, sv = pv.getFloat32(off + 12, true) / 65535
          off += 16
          const uOff = off, vOff = uOff + vc * 2
          off = vOff + vc * 2
          let pu = 0, pvq = 0
          for (let k = 0; k < vc; k++) {
            pu = (pu + pv.getUint16(uOff + k * 2, true)) & 0xffff
            pvq = (pvq + pv.getUint16(vOff + k * 2, true)) & 0xffff
            const vo = vb + k * 24
            dv.setFloat32(vo + 16, u0 + pu * su, true)
            dv.setFloat32(vo + 20, v0 + pvq * sv, true)
          }
        } else {
          const uOff = off, vOff = uOff + vc * 4
          off = vOff + vc * 4
          for (let k = 0; k < vc; k++) {
            const vo = vb + k * 24
            dv.setFloat32(vo + 16, pv.getFloat32(uOff + k * 4, true), true)
            dv.setFloat32(vo + 20, pv.getFloat32(vOff + k * 4, true), true)
          }
        }
        const ib = c.indexOffset
        let pi = 0
        for (let k = 0; k < ic; k++) {
          pi = (pi + pv.getUint16(off + k * 2, true)) & 0xffff
          dv.setUint16(ib + k * 2, pi, true)
        }
        off += ic * 2
      }
      const matBytes = packedSize - off
      if (matBytes > 0 && out.groups.length) {
        dstBytes.set(packed.subarray(off, packedSize), out.groups[0].matrixOffset)
      }
    }
    out.buffer.unmap()
    return out
  }
}

const FORMATS = { 0x93d0: [4, 'astc-4x4-unorm-srgb', 16], 0x93d7: [8, 'astc-8x8-unorm-srgb', 16],
  0x8c4c: [4, 'bc1-rgba-unorm-srgb', 8], 0x8c4f: [4, 'bc3-rgba-unorm-srgb', 16] }

export class TextureCache {
  constructor(pack, device) {
    this.pack = pack
    this.device = device
    // GPUs without ASTC read the package's BC copies.
    this.fallback = !device.features.has('texture-compression-astc')
    this.entries = new Map()
    this.bytes = 0
    // Changes whenever a texture arrives or leaves, so bind groups can be rebuilt.
    this.version = 0
  }

  texture(index) {
    return this.entries.get(index)?.texture ?? null
  }

  async retain(indices) {
    const waits = []
    for (const index of indices) {
      let entry = this.entries.get(index)
      if (!entry) {
        entry = { users: 0, bytes: 0, texture: null }
        entry.ready = this.load(this.pack.manifest.textures[index]).then(([texture, bytes]) => {
          entry.texture = texture
          entry.bytes = bytes
          this.bytes += bytes
          this.version++
        })
        this.entries.set(index, entry)
      }
      entry.users++
      waits.push(entry.ready)
    }
    await Promise.all(waits)
  }

  release(indices) {
    for (const index of indices) {
      const entry = this.entries.get(index)
      if (!entry) continue
      if (--entry.users <= 0) {
        this.entries.delete(index)
        entry.ready.then(() => {
          this.bytes -= entry.bytes
          entry.texture?.destroy()
          this.version++
        }, () => {})
      }
    }
  }

  estimate(index) {
    const t = this.pack.manifest.textures[index]
    return this.fallback ? t.fallbackBytes ?? t.bytes : t.bytes
  }

  async load(info) {
    const file = this.fallback ? info.file.replace(/^textures/, this.pack.manifest.fallbackTextures) : info.file
    let data = await this.pack.read(file)
    let view = new DataView(data)
    let u = o => view.getUint32(o, true)
    if (u(0) === 0x5a58544b) {
      const raw = await inflate(new Uint8Array(data, 8), u(4))
      data = raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength)
      view = new DataView(data)
      u = o => view.getUint32(o, true)
    }
    const known = FORMATS[u(28)]
    if (u(12) !== 0x04030201 || !known) throw new Error('Unsupported texture ' + info.file)
    const [block, format, blockBytes] = known
    const width = u(36), height = u(40), levels = Math.max(1, u(56))
    const texture = this.device.createTexture({ size: [width, height], format, mipLevelCount: levels,
      usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST })
    let offset = 64 + u(60), total = 0
    for (let level = 0; level < levels; level++) {
      const size = u(offset)
      offset += 4
      const w = Math.max(1, width >> level), h = Math.max(1, height >> level)
      const across = Math.ceil(w / block), down = Math.ceil(h / block)
      this.device.queue.writeTexture({ texture, mipLevel: level }, data, { offset, bytesPerRow: across * blockBytes, rowsPerImage: down },
        [across * block, down * block])
      total += size
      offset += (size + 3) & ~3
    }
    return [texture, total]
  }
}

export const defaults = () => ({ memoryBudget: 416 << 20, maxConcurrentLoads: 4, radiusScale: 1, propDistance: 1200,
  enabledLayers: new Set(), verticalWeight: 2.5 })

export class Streamer {
  constructor(pack, device, configuration, baseBytes, pinned) {
    this.pack = pack
    this.device = device
    this.configuration = configuration
    this.textures = new TextureCache(pack, device)
    this.pinned = new Set(pinned)
    this.resident = new Map()
    this.loading = new Set()
    this.waiting = []
    this.generation = 0
    this.statistics = { residentTiles: 0, tileBytes: 0, textureBytes: 0, baseBytes, pendingLoads: 0, loads: 0, evictions: 0, failures: 0, budget: 0 }
    this.onFailure = null
  }

  distance(tile, eye) {
    const lo = tile.bounds.min, hi = tile.bounds.max
    const dx = Math.max(lo[0] - eye[0], eye[0] - hi[0], 0)
    let dy = Math.max(lo[1] - eye[1], eye[1] - hi[1], 0)
    const dz = Math.max(lo[2] - eye[2], eye[2] - hi[2], 0)
    if (tile.tier !== 0) dy *= this.configuration.verticalWeight
    return Math.hypot(dx, dy, dz)
  }

  plan(eye) {
    const manifest = this.pack.manifest, c = this.configuration
    const wanted = [], kept = []
    manifest.tiles.forEach((tile, i) => {
      if (tile.layer != null && !c.enabledLayers.has(tile.layer)) return
      const tier = manifest.tiers[tile.tier]
      const scale = tile.tier === 0 ? 1 : c.radiusScale
      const d = this.distance(tile, eye)
      if (d < tier.loadRadius * scale) {
        wanted.push([tile.tier === 0 ? d / tier.loadRadius - 1 : d / (tier.loadRadius * scale), i])
      } else if (this.resident.has(i) && d < tier.unloadRadius * scale) {
        kept.push([d / (tier.loadRadius * scale), i])
      }
    })
    wanted.sort((a, b) => a[0] - b[0])
    kept.sort((a, b) => a[0] - b[0])
    const budget = c.memoryBudget - this.statistics.baseBytes
    this.statistics.budget = c.memoryBudget
    const counted = new Set(this.pinned), keep = new Set(), load = []
    let used = 0
    for (const t of counted) used += this.textures.estimate(t)
    for (const [, i] of wanted.concat(kept)) {
      const tile = manifest.tiles[i]
      let cost = tile.residentBytes
      for (const t of tile.textures) if (!counted.has(t)) cost += this.textures.estimate(t)
      // Always admit the far tier so the site never disappears.
      if (used + cost > budget && tile.tier !== 0) break
      used += cost
      for (const t of tile.textures) counted.add(t)
      keep.add(i)
      if (!this.resident.has(i) && !this.loading.has(i)) load.push(i)
    }
    return [load, [...this.resident.keys()].filter(i => !keep.has(i))]
  }

  async make(index) {
    const tile = this.pack.manifest.tiles[index]
    const retained = this.textures.retain(tile.textures)
    try {
      const data = await PackBuffer.load(this.pack, this.device, tile.file)
      await retained
      return { index, data, lo: tile.bounds.min, hi: tile.bounds.max, layer: tile.layer ?? null }
    } catch (error) {
      retained.catch(() => {})
      this.textures.release(tile.textures)
      throw error
    }
  }

  evict(index) {
    const tile = this.resident.get(index)
    if (!tile) return
    this.resident.delete(index)
    tile.data.buffer.destroy()
    const info = this.pack.manifest.tiles[index]
    this.textures.release(info.textures)
    this.statistics.tileBytes -= info.residentBytes
    this.statistics.evictions++
  }

  refresh() {
    this.statistics.residentTiles = this.resident.size
    this.statistics.textureBytes = this.textures.bytes
    this.statistics.pendingLoads = this.loading.size
  }

  admit(index, tile) {
    this.resident.set(index, tile)
    this.statistics.tileBytes += this.pack.manifest.tiles[index].residentBytes
    this.statistics.loads++
  }

  update(eye) {
    const [load, evictions] = this.plan(eye)
    evictions.forEach(i => this.evict(i))
    this.waiting = load
    this.pump()
    this.refresh()
  }

  // Starts the nearest waiting tiles, at most maxConcurrentLoads at once.
  pump() {
    while (this.loading.size < this.configuration.maxConcurrentLoads && this.waiting.length) {
      const index = this.waiting.shift()
      if (this.resident.has(index) || this.loading.has(index)) continue
      this.loading.add(index)
      const generation = this.generation
      this.make(index).then(tile => {
        this.loading.delete(index)
        if (generation === this.generation) {
          this.admit(index, tile)
        } else {
          tile.data.buffer.destroy()
          this.textures.release(this.pack.manifest.tiles[index].textures)
        }
      }, error => {
        this.loading.delete(index)
        this.statistics.failures++
        this.onFailure?.(`${this.pack.manifest.tiles[index].id}: ${error.message}`)
      }).finally(() => {
        this.pump()
        this.refresh()
      })
    }
  }

  // Loads everything wanted at this position before resolving. For tools and tests.
  async loadAll(eye) {
    while (true) {
      const [load, evictions] = this.plan(eye)
      evictions.forEach(i => this.evict(i))
      if (!load.length) break
      for (let i = 0; i < load.length; i += 8) {
        const batch = load.slice(i, i + 8)
        const made = await Promise.all(batch.map(index => this.make(index)))
        made.forEach((tile, k) => this.admit(batch[k], tile))
      }
    }
    this.refresh()
  }

  // True when every enabled tile within the radius of the eye is drawn.
  isReady(eye, radius = 24) {
    const manifest = this.pack.manifest
    for (let i = 0; i < manifest.tiles.length; i++) {
      const tile = manifest.tiles[i]
      if (this.resident.has(i)) continue
      if (tile.layer != null && !this.configuration.enabledLayers.has(tile.layer)) continue
      if (this.distance(tile, eye) < Math.min(radius, manifest.tiers[tile.tier].loadRadius * 0.9)) return false
    }
    return true
  }

  purge() {
    this.generation++
    this.waiting = []
    for (const i of [...this.resident.keys()]) this.evict(i)
    this.refresh()
  }
}
