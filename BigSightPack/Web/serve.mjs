// Serves the viewer with a package at /pack/. Usage: node serve.mjs PACK_DIR [PORT]
import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const here = path.dirname(fileURLToPath(import.meta.url))
const pack = path.resolve(process.argv[2] ?? path.join(here, '../build/Web.bspack'))
const port = Number(process.argv[3] ?? 8790)
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json' }

http.createServer((request, response) => {
  const name = decodeURIComponent(new URL(request.url, 'http://localhost').pathname)
  const inPack = name.startsWith('/pack/')
  const root = inPack ? pack : here
  const file = path.join(root, inPack ? name.slice(6) : name === '/' ? 'index.html' : name)
  if (!file.startsWith(root + path.sep) || (!inPack && !/^\/[\w.-]*$/.test(name))) {
    response.writeHead(403).end()
    return
  }
  fs.stat(file, (error, stat) => {
    if (error || !stat.isFile()) {
      response.writeHead(404).end()
      return
    }
    response.writeHead(200, { 'Content-Type': types[path.extname(file)] ?? 'application/octet-stream', 'Content-Length': stat.size,
      'Cache-Control': inPack ? 'public, max-age=3600' : 'no-cache' })
    fs.createReadStream(file).pipe(response)
  })
}).listen(port, () => console.log(`http://localhost:${port} serving ${pack}`))
