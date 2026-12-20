import { Pack, Session, TEXTURES, features } from './session.js'

const $ = id => document.getElementById(id)
const canvas = $('view'), message = $('message')
const query = new URLSearchParams(location.search)
const base = new URL(query.get('pack') ?? 'pack/', location.href)

async function start() {
  message.textContent = 'Loading…'
  if (!navigator.gpu) throw new Error('This browser does not support WebGPU.')
  const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' }) ?? await navigator.gpu.requestAdapter()
  if (!adapter) throw new Error('No WebGPU adapter is available.')
  if (!TEXTURES.some(f => adapter.features.has(f))) throw new Error('This GPU decodes neither ASTC nor BC textures, which the package uses.')
  const device = await adapter.requestDevice({ requiredFeatures: features(adapter) })
  device.lost.then(info => { message.textContent = 'The graphics device was lost. Reload the page. ' + (info.message ?? '') })
  const pack = await Pack.open(async file => {
    const response = await fetch(new URL(file, base))
    if (!response.ok) throw new Error(`${file}: ${response.status}`)
    return response.arrayBuffer()
  })
  const context = canvas.getContext('webgpu')
  const format = navigator.gpu.getPreferredCanvasFormat()
  context.configure({ device, format, viewFormats: [format + '-srgb'], alphaMode: 'opaque' })
  const budget = Number(query.get('budget'))
  const session = await Session.create(device, pack, format + '-srgb', budget > 0 ? { memoryBudget: budget << 20 } : {})
  session.streamer.onFailure = text => console.error(text)
  const place = query.get('place') && pack.spawn(query.get('place'))
  if (place) session.teleport(place)
  controls(session, pack, place)
  message.textContent = ''

  let last = performance.now(), frames = 0, since = 0, rate = 0
  function frame(now) {
    const dt = (now - last) / 1000
    last = now
    const scale = Math.min(devicePixelRatio || 1, 2)
    const width = Math.max(1, Math.round(canvas.clientWidth * scale)), height = Math.max(1, Math.round(canvas.clientHeight * scale))
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width
      canvas.height = height
    }
    session.update(dt)
    session.renderer.render(context.getCurrentTexture().createView({ format: format + '-srgb' }), width, height)
    frames++
    since += dt
    if (since >= 0.5) {
      rate = Math.round(frames / since)
      frames = 0
      since = 0
      status(session, rate)
    }
    requestAnimationFrame(frame)
  }
  requestAnimationFrame(frame)
  window.session = session
}

function status(session, rate) {
  const area = session.area
  const japanese = navigator.language.startsWith('ja')
  const name = area ? `${(japanese && area.localName) || area.name} · ${area.floor}` : ''
  const s = session.streamer.statistics
  $('status').textContent = `${name}${name ? ' — ' : ''}${rate} fps${s.pendingLoads ? ' · loading' : ''}`
  $('fly').setAttribute('aria-pressed', String(session.walker.flying))
  const lift = session.navigation.lifts.find(l => l.info.selectable && l.contains(session.walker.position, session.walker.flying))
  $('lift').hidden = !lift
}

function controls(session, pack, place) {
  const places = $('places')
  pack.manifest.spawnPoints.forEach((spawn, i) => places.add(new Option(spawn.name, String(i))))
  places.value = String(pack.manifest.spawnPoints.findIndex(s => s.name === (place?.name ?? 'Entrance Hall')))
  places.onchange = () => {
    session.teleport(pack.manifest.spawnPoints[Number(places.value)])
    places.blur()
  }
  for (const layer of pack.manifest.layers) {
    const label = document.createElement('label'), box = document.createElement('input')
    box.type = 'checkbox'
    box.checked = session.shownLayers.has(layer.name)
    box.onchange = () => { if (!session.setLayer(layer.name, box.checked)) box.checked = !box.checked }
    label.append(box, layer.name)
    $('layerList').append(label)
  }
  const fly = () => {
    session.walker.flying = !session.walker.flying
    session.walker.onGround = false
    session.walker.vy = 0
  }
  $('fly').onclick = fly
  const hold = (button, direction) => {
    button.onpointerdown = () => { session.liftDirection = direction }
    button.onpointerup = button.onpointerleave = () => { session.liftDirection = 0 }
  }
  hold($('liftUp'), 1)
  hold($('liftDown'), -1)

  const keys = new Set()
  const apply = () => {
    const k = code => (keys.has(code) ? 1 : 0)
    const input = session.input
    input.forward = k('KeyW') + k('ArrowUp') - k('KeyS') - k('ArrowDown') + stick.y
    input.strafe = k('KeyD') - k('KeyA') + stick.x
    input.turn = k('ArrowLeft') - k('ArrowRight')
    input.vertical = k('KeyE') - k('KeyQ')
    input.run = keys.has('ShiftLeft') || keys.has('ShiftRight') || Math.hypot(stick.x, stick.y) > 0.95
    input.jump = keys.has('Space')
  }
  const stick = { x: 0, y: 0, id: null, ox: 0, oy: 0 }
  addEventListener('keydown', e => {
    if (e.target instanceof HTMLSelectElement) return
    if (e.code === 'KeyF' && !e.repeat) fly()
    keys.add(e.code)
    apply()
    if (e.code.startsWith('Arrow') || e.code === 'Space') e.preventDefault()
  })
  addEventListener('keyup', e => { keys.delete(e.code); apply() })
  addEventListener('blur', () => { keys.clear(); apply() })

  // On touch screens the left half is a movement stick and the right half looks around. A mouse drag looks around.
  const looks = new Map()
  canvas.onpointerdown = e => {
    canvas.setPointerCapture(e.pointerId)
    if (e.pointerType === 'touch' && e.clientX < innerWidth / 2 && stick.id == null) {
      Object.assign(stick, { id: e.pointerId, ox: e.clientX, oy: e.clientY })
      const pad = $('stick')
      pad.hidden = false
      pad.style.left = e.clientX + 'px'
      pad.style.top = e.clientY + 'px'
    } else {
      looks.set(e.pointerId, [e.clientX, e.clientY])
    }
  }
  canvas.onpointermove = e => {
    if (e.pointerId === stick.id) {
      const dx = (e.clientX - stick.ox) / 50, dy = (e.clientY - stick.oy) / 50
      const l = Math.max(1, Math.hypot(dx, dy))
      stick.x = dx / l
      stick.y = -dy / l
      $('knob').style.transform = `translate(${stick.x * 34}px, ${-stick.y * 34}px)`
      apply()
      return
    }
    const from = looks.get(e.pointerId)
    if (!from) return
    const k = 0.0045 * session.fieldOfView / 60
    session.walker.yaw += (e.clientX - from[0]) * k
    session.walker.pitch = Math.min(1.5, Math.max(-1.5, session.walker.pitch + (e.clientY - from[1]) * k))
    looks.set(e.pointerId, [e.clientX, e.clientY])
  }
  canvas.onpointerup = canvas.onpointercancel = e => {
    looks.delete(e.pointerId)
    if (e.pointerId === stick.id) {
      Object.assign(stick, { id: null, x: 0, y: 0 })
      $('stick').hidden = true
      $('knob').style.transform = ''
      apply()
    }
  }
}

start().catch(error => {
  console.error(error)
  message.textContent = error.message
})
