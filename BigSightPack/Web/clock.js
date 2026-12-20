// Draws a wall clock's face for the current minute. Needs a canvas, so tools without one leave the baked face.
export function drawClock(device, clock, date, existing) {
  if (typeof OffscreenCanvas === 'undefined') return null
  const { width, height } = clock
  const canvas = new OffscreenCanvas(width, height)
  const ctx = canvas.getContext('2d')
  ctx.fillStyle = 'rgb(9, 7, 9)'
  ctx.fillRect(0, 0, width, height)
  const scale = height / 120, cell = width / Math.max(1, clock.zones.length)
  ctx.textAlign = 'center'
  ctx.textBaseline = 'bottom'
  clock.zones.forEach((zone, column) => {
    const x = (column + 0.5) * cell
    ctx.font = `500 ${29 * scale}px system-ui, sans-serif`
    ctx.fillStyle = 'rgb(222, 219, 217)'
    ctx.fillText(zone.split('/').pop().replaceAll('_', ' ').toUpperCase(), x, height - 76 * scale)
    ctx.font = `500 ${64 * scale}px ui-monospace, Menlo, monospace`
    ctx.fillStyle = 'rgb(255, 46, 23)'
    ctx.fillText(new Intl.DateTimeFormat('en-GB', { timeZone: zone, hour: '2-digit', minute: '2-digit', hour12: false }).format(date), x, height)
  })
  const texture = existing ?? device.createTexture({ size: [width, height], format: 'rgba8unorm-srgb',
    usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT })
  device.queue.copyExternalImageToTexture({ source: canvas }, { texture }, [width, height])
  return texture
}
