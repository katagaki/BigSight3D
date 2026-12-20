// A walker, its navigation and the streamed scene around it.
import { Pack, defaults } from './pack.js'
import { Navigation, Walker } from './navigation.js'
import { Renderer } from './renderer.js'

// Texture formats in order of preference, then optional extras.
export const TEXTURES = ['texture-compression-astc', 'texture-compression-bc']
export const features = adapter => [TEXTURES.find(f => adapter.features.has(f)), 'depth-clip-control'].filter(f => f && adapter.features.has(f))

export class Session {
  static async create(device, pack, targetFormat, options = {}) {
    const s = new Session()
    const configuration = { ...defaults(), ...options }
    configuration.enabledLayers = new Set([...(options.enabledLayers ?? []), ...pack.manifest.layers.filter(l => l.visible).map(l => l.name)])
    s.pack = pack
    s.renderer = await Renderer.create(device, pack, configuration, targetFormat)
    s.streamer = s.renderer.streamer
    s.navigation = await Navigation.load(pack)
    s.walker = new Walker()
    s.input = { forward: 0, strafe: 0, vertical: 0, turn: 0, look: 0, run: false, jump: false }
    // Selects the next stop while standing in a lift: 1 up, -1 down.
    s.liftDirection = 0
    s.fieldOfView = 60
    s.sinceStream = 1
    for (const layer of pack.manifest.layers) {
      if (configuration.enabledLayers.has(layer.name)) for (const b of layer.barriers ?? []) s.navigation.setBarrier(b, true)
    }
    const start = pack.spawn('Entrance Hall') ?? pack.manifest.spawnPoints.find(p => p.entrance) ?? pack.manifest.spawnPoints[0]
    if (start) s.teleport(start)
    return s
  }

  teleport(spawn) {
    this.walker.apply(spawn)
    this.fieldOfView = spawn.fieldOfView
    this.sinceStream = 1
  }

  get shownLayers() { return this.streamer.configuration.enabledLayers }

  // Shows or hides an optional layer such as a hall partition. Refuses to close one on the walker.
  setLayer(name, shown) {
    const layer = this.pack.manifest.layers.find(l => l.name === name)
    if (!layer) return false
    const barriers = layer.barriers ?? []
    if (shown && !this.walker.flying && barriers.some(b => this.navigation.occupies(b, this.walker.position))) return false
    for (const b of barriers) this.navigation.setBarrier(b, shown)
    if (shown) this.shownLayers.add(name); else this.shownLayers.delete(name)
    this.renderer.layersChanged()
    this.sinceStream = 1
    return true
  }

  get isReady() { return this.streamer.isReady(this.walker.eyePosition) }
  get area() { return this.pack.area(this.walker.position) }

  update(dt) {
    dt = Math.min(dt, 0.05)
    this.renderer.time += dt
    this.navigation.updateLifts(dt, this.walker, this.liftDirection)
    this.walker.step(this.input, dt, this.navigation)
    this.sinceStream += dt
    if (this.sinceStream > 0.12) {
      this.sinceStream = 0
      this.streamer.update(this.walker.eyePosition)
    }
    const camera = this.renderer.camera
    camera.position = this.walker.eyePosition
    camera.yaw = this.walker.yaw
    camera.pitch = this.walker.pitch
    camera.fieldOfView = this.fieldOfView
    this.renderer.updateMovables(this.navigation, camera.position)
  }
}

export { Pack }
