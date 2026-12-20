// Walking, collision, conveyors and lifts over the package's baked solids.
import { inflate } from './pack.js'

export const WALKER = { radius: 0.35, height: 1.7, eye: 1.58, stepHeight: 0.5 }
const STRIDE = 52

export class Walker {
  position = [0, 0, 0]
  yaw = 0
  pitch = 0
  vy = 0
  flying = false
  onGround = true

  get eyePosition() { return [this.position[0], this.position[1] + WALKER.eye, this.position[2]] }

  apply(spawn) {
    this.position = [...spawn.position]
    this.yaw = spawn.yaw
    this.pitch = spawn.pitch
    this.flying = spawn.fly
    this.vy = 0
    this.onGround = !spawn.fly
  }

  step(input, dt, nav) {
    this.yaw += input.turn * 1.8 * dt
    this.pitch = Math.min(Math.max(this.pitch + input.look * 1.2 * dt, -1.5), 1.5)
    const p = this.position
    const forward = [-Math.sin(this.yaw), -Math.cos(this.yaw)], right = [Math.cos(this.yaw), -Math.sin(this.yaw)]
    if (this.flying) {
      const speed = (input.run ? 150 : 45) * dt, cp = Math.cos(this.pitch)
      p[0] += (forward[0] * cp * input.forward + right[0] * input.strafe) * speed
      p[1] += (Math.sin(this.pitch) * input.forward + input.vertical) * speed
      p[2] += (forward[1] * cp * input.forward + right[1] * input.strafe) * speed
      p[1] = Math.max(p[1], 0.5)
      return
    }
    let mx = forward[0] * input.forward + right[0] * input.strafe, mz = forward[1] * input.forward + right[1] * input.strafe
    const length = Math.hypot(mx, mz)
    if (length > 1) { mx /= length; mz /= length }
    const speed = (input.run ? 16 : 5.5) * dt
    mx *= speed
    mz *= speed
    const steps = Math.max(1, Math.ceil(Math.hypot(mx, mz) / 0.15))
    for (let i = 0; i < steps; i++) {
      const resolved = nav.resolve([p[0] + mx / steps, p[2] + mz / steps], p[1])
      if (resolved) { p[0] = resolved[0]; p[2] = resolved[1] }
      if (this.onGround) {
        const g = nav.ground([p[0], p[2]], p[1])
        if (g > p[1]) p[1] = g
      }
    }
    if (this.onGround) {
      const v = nav.conveyorVelocity([p[0], p[2]], p[1])
      const moved = v && nav.resolve([p[0] + v[0] * dt, p[2] + v[1] * dt], p[1])
      if (moved) { p[0] = moved[0]; p[2] = moved[1] }
    }
    if (input.jump && this.onGround) {
      this.vy = 7
      this.onGround = false
    }
    const ground = nav.ground([p[0], p[2]], p[1])
    if (this.onGround && p[1] - ground < 0.6) {
      p[1] = ground
      this.vy = 0
    } else {
      this.vy -= 25 * dt
      p[1] += this.vy * dt
      if (p[1] <= ground) {
        p[1] = ground
        this.vy = 0
        this.onGround = true
      } else {
        this.onGround = false
      }
    }
  }
}

class Lift {
  constructor(info) {
    this.info = info
    this.y = info.stops[0]
    this.at = 0
    this.moving = false
    this.dwell = 0
    this.needsExit = false
    this.through = false
    this.dir = 1
  }

  barrierOpen(index) { return !this.moving && this.at === index }

  contains(position, flying) {
    const info = this.info
    const dx = position[0] - info.center[0], dz = position[2] - info.center[1]
    const l = Math.hypot(info.doorOffset[0], info.doorOffset[1])
    const fx = info.doorOffset[0] / l, fz = info.doorOffset[1] / l
    return !flying && Math.abs(dx * fx + dz * fz) < info.half * 0.8 && Math.abs(-dx * fz + dz * fx) < info.half * 0.8
      && Math.abs(position[1] - this.y) < 0.6
  }
}

export class Navigation {
  static async load(pack) {
    const info = pack.manifest.navigation
    const data = await pack.read(info.file)
    const head = new DataView(data)
    if (head.getUint32(0, true) !== 0x564e5342 || head.getUint32(4, true) !== 1) throw new Error('Unsupported navigation')
    const solidCount = head.getUint32(8, true), pointCount = head.getUint32(12, true), size = head.getUint32(16, true)
    const payload = await inflate(new Uint8Array(data, 20), size)
    return new Navigation(new DataView(payload.buffer), solidCount, pointCount, info)
  }

  constructor(view, solidCount, pointCount, info) {
    const f = o => view.getFloat32(o, true), u = o => view.getUint32(o, true)
    const base = solidCount * STRIDE
    this.px = new Float32Array(pointCount)
    this.pz = new Float32Array(pointCount)
    for (let i = 0; i < pointCount; i++) {
      this.px[i] = f(base + i * 8)
      this.pz[i] = f(base + i * 8 + 4)
    }
    this.solids = []
    for (let i = 0; i < solidCount; i++) {
      const o = i * STRIDE, flags = u(o + 40)
      const s = { y0: f(o), y1: f(o + 4), soffitDepth: f(o + 8), conveyor: f(o + 12), ax: f(o + 16), az: f(o + 20), bx: f(o + 24), bz: f(o + 28),
        rampYA: f(o + 32), rampYB: f(o + 36), isRamp: (flags & 1) !== 0, circular: (flags & 2) !== 0, hollow: (flags & 4) !== 0,
        oneWay: (flags & 8) !== 0, first: u(o + 44), count: u(o + 48), lx: Infinity, lz: Infinity, hx: -Infinity, hz: -Infinity }
      for (let k = s.first; k < s.first + s.count; k++) {
        s.lx = Math.min(s.lx, this.px[k]); s.hx = Math.max(s.hx, this.px[k])
        s.lz = Math.min(s.lz, this.pz[k]); s.hz = Math.max(s.hz, this.pz[k])
      }
      this.solids.push(s)
    }
    this.cell = info.gridCell
    this.grid = new Map()
    const pad = WALKER.radius + 0.01
    this.solids.forEach((s, i) => {
      const x0 = Math.floor((s.lx - pad) / this.cell), x1 = Math.floor((s.hx + pad) / this.cell)
      const z0 = Math.floor((s.lz - pad) / this.cell), z1 = Math.floor((s.hz + pad) / this.cell)
      for (let x = x0; x <= x1; x++) {
        for (let z = z0; z <= z1; z++) {
          const key = (x + 32768) * 65536 + z + 32768
          const list = this.grid.get(key)
          if (list) list.push(i); else this.grid.set(key, [i])
        }
      }
    })
    this.lifts = info.lifts.map(l => new Lift(l))
    this.lifts.forEach(l => this.sync(l))
  }

  key(q) { return (Math.floor(q[0] / this.cell) + 32768) * 65536 + Math.floor(q[1] / this.cell) + 32768 }
  candidates(q) { return this.grid.get(this.key(q)) ?? [] }

  top(s, q) {
    if (!s.isRamp) return s.y1
    const dx = s.bx - s.ax, dz = s.bz - s.az
    const t = Math.min(Math.max(((q[0] - s.ax) * dx + (q[1] - s.az) * dz) / (dx * dx + dz * dz), 0), 1)
    return s.rampYA + (s.rampYB - s.rampYA) * t
  }

  inBounds(s, q, margin) {
    return q[0] + margin > s.lx && q[0] - margin < s.hx && q[1] + margin > s.lz && q[1] - margin < s.hz
  }

  contains(s, q) {
    let inside = false
    let j = s.first + s.count - 1
    for (let i = s.first; i < s.first + s.count; i++) {
      const ax = this.px[i], az = this.pz[i], bx = this.px[j], bz = this.pz[j]
      if ((az > q[1]) !== (bz > q[1]) && q[0] < (bx - ax) * (q[1] - az) / (bz - az) + ax) inside = !inside
      j = i
    }
    return inside
  }

  closest(i, j, q) {
    const ax = this.px[i], az = this.pz[i], dx = this.px[j] - ax, dz = this.pz[j] - az
    const l = dx * dx + dz * dz
    if (l <= 1e-9) return [ax, az]
    const t = Math.min(Math.max(((q[0] - ax) * dx + (q[1] - az) * dz) / l, 0), 1)
    return [ax + dx * t, az + dz * t]
  }

  edgeDistance(s, q) {
    let best = Infinity
    for (let i = 0; i < s.count; i++) {
      const c = this.closest(s.first + i, s.first + (i + 1) % s.count, q)
      best = Math.min(best, Math.hypot(c[0] - q[0], c[1] - q[1]))
    }
    return best
  }

  low(s, top) { return s.hollow ? top - s.soffitDepth : s.y0 }

  ground(q, y) {
    let best = -1000
    for (const i of this.candidates(q)) {
      const s = this.solids[i]
      if (!this.inBounds(s, q, 0.12)) continue
      const top = this.top(s, q)
      if (!(top <= y + WALKER.stepHeight + 0.01 && top > best)) continue
      if (this.contains(s, q) || this.edgeDistance(s, q) < 0.12) best = top
    }
    return best
  }

  blocks(s, q, y) {
    const top = this.top(s, q)
    return this.low(s, top) < y + WALKER.height && top > y + WALKER.stepHeight
  }

  resolve(target, y) {
    const r = WALKER.radius
    const q = [target[0], target[1]]
    for (let pass = 0; pass < 3; pass++) {
      let pushed = false
      let ids = this.candidates(q)
      let current = this.key(q)
      let cursor = 0
      while (cursor < ids.length) {
        const index = ids[cursor++]
        const s = this.solids[index]
        if (!this.inBounds(s, q, r)) continue
        if (this.blocks(s, q, y)) {
          if (s.circular) {
            const cx = (s.lx + s.hx) * 0.5, cz = (s.lz + s.hz) * 0.5, radius = (s.hx - s.lx) * 0.5
            let dx = q[0] - cx, dz = q[1] - cz
            if (Math.abs(dx) < 0.0002) dx = 0
            if (Math.abs(dz) < 0.0002) dz = 0
            const distance = Math.hypot(dx, dz)
            if (distance <= radius) return null
            if (distance < radius + r) {
              const k = (radius + r + 0.001) / distance
              q[0] = cx + dx * k
              q[1] = cz + dz * k
              pushed = true
            }
          } else {
            if (this.contains(s, q)) return null
            for (let i = 0; i < s.count; i++) {
              const c = this.closest(s.first + i, s.first + (i + 1) % s.count, q)
              const d = Math.hypot(c[0] - q[0], c[1] - q[1])
              if (d < r && d > 1e-5) {
                q[0] += (q[0] - c[0]) / d * (r - d + 0.001)
                q[1] += (q[1] - c[1]) / d * (r - d + 0.001)
                pushed = true
              }
            }
          }
        }
        // A push can enter another cell. Resume after this solid in construction order.
        if (this.key(q) !== current) {
          current = this.key(q)
          ids = this.candidates(q)
          cursor = ids.findIndex(v => v > index)
          if (cursor < 0) cursor = ids.length
        }
      }
      if (!pushed) return q
    }
    for (const i of this.candidates(q)) {
      const s = this.solids[i]
      if (!this.inBounds(s, q, r) || !this.blocks(s, q, y)) continue
      if (this.contains(s, q) || this.edgeDistance(s, q) < r - 0.02) return null
    }
    return q
  }

  occupies(barrier, p) {
    return p[1] < barrier.maxY && p[1] + WALKER.height > barrier.minY && this.inBounds(this.solids[barrier.solid], [p[0], p[2]], WALKER.radius)
  }

  setBarrier(barrier, closed) {
    this.solids[barrier.solid].y0 = closed ? barrier.minY : -60
    this.solids[barrier.solid].y1 = closed ? barrier.maxY : -59
  }

  conveyorVelocity(q, y) {
    for (const i of this.candidates(q)) {
      const s = this.solids[i]
      if (!(s.conveyor > 0 && this.inBounds(s, q, 0) && this.contains(s, q))) continue
      if (!(Math.abs(this.top(s, q) - y) < 0.2)) continue
      const l = Math.hypot(s.bx - s.ax, s.bz - s.az)
      const dx = (s.bx - s.ax) / l, dz = (s.bz - s.az) / l
      const lateral = (q[0] - s.ax) * -dz + (q[1] - s.az) * dx
      const speed = s.oneWay || lateral < 0 ? s.conveyor : -s.conveyor
      return [dx * speed, dz * speed]
    }
    return null
  }

  sync(lift) {
    const info = lift.info
    this.solids[info.car].y0 = lift.y - 0.25
    this.solids[info.car].y1 = lift.y + 0.02
    info.barriers.forEach((index, i) => {
      const open = lift.barrierOpen(i)
      this.solids[index].y0 = open ? -60 : info.stops[i]
      this.solids[index].y1 = open ? -59 : info.stops[i] + info.doorHeight
    })
  }

  // Call once per frame before stepping the walker. A non-zero direction selects the next stop while riding.
  updateLifts(dt, walker, direction = 0) {
    const p = walker.position
    for (const lift of this.lifts) {
      const stops = lift.info.stops
      const inside = lift.contains(p, walker.flying)
      if (lift.moving) {
        const target = stops[lift.at], step = 6 * dt
        if (Math.abs(target - lift.y) <= step) {
          lift.y = target
          lift.moving = false
          lift.dwell = 0
          lift.needsExit = inside && (lift.at === 0 || lift.at === stops.length - 1 || (lift.info.bank != null && stops[lift.at] === 5.6))
          lift.through = inside
        } else {
          lift.y += target > lift.y ? step : -step
        }
      } else {
        if (!inside) {
          lift.needsExit = false
          lift.through = false
        }
        lift.dwell = inside && !lift.needsExit ? lift.dwell + dt : 0
        const has = i => i >= 0 && i < stops.length
        let next = null
        if (inside && lift.info.selectable && direction !== 0 && has(lift.at + direction)) {
          next = lift.at + direction
        } else if (lift.dwell > (lift.through ? 3 : 1)) {
          const n = lift.info.bank
          if (n != null && Math.fround(stops[lift.at]) === Math.fround(5.6) && !lift.through) lift.dir = n === 1 || n === 4 ? -1 : 1
          if (!has(lift.at + lift.dir)) lift.dir = -lift.dir
          next = lift.at + lift.dir
        } else if (!walker.flying && !inside && Math.hypot(p[0] - lift.info.center[0], p[2] - lift.info.center[1]) < lift.info.half + 3.5) {
          const i = stops.findIndex(s => Math.abs(p[1] - s) < 1)
          if (i >= 0 && i !== lift.at) next = i
        }
        if (next != null) {
          lift.dir = next > lift.at ? 1 : -1
          lift.at = next
          lift.moving = true
        }
      }
      this.sync(lift)
    }
  }

  liftContaining(position) {
    return this.lifts.findIndex(lift => Math.abs(position[0] - lift.info.center[0]) < lift.info.half
      && Math.abs(position[2] - lift.info.center[1]) < lift.info.half && lift.info.stops.some(s => Math.abs(s - position[1]) < 0.6))
  }
}
