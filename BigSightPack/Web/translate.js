// Translates the package's surface shader bodies, written in the Metal dialect SceneKit accepts, to WGSL.

const TYPES = { float: 'f32', int: 'i32', uint: 'u32', bool: 'bool', float2: 'vec2f', float3: 'vec3f', float4: 'vec4f' }
const STRUCTS = {
  _surface: { diffuse: 'vec4f', emission: 'vec4f', specular: 'vec4f', multiply: 'vec4f', position: 'vec3f', normal: 'vec3f',
    view: 'vec3f', diffuseTexcoord: 'vec2f', roughness: 'f32', metalness: 'f32' },
  _output: { color: 'vec4f' },
  scn_frame: { viewTransform: 'mat4', inverseViewTransform: 'mat4' },
  scn_node: { modelTransform: 'mat4', inverseModelTransform: 'mat4' }
}
const WIDEST = new Set(['max', 'min', 'clamp', 'smoothstep', 'step', 'pow', 'mix', 'fmod', 'atan2'])
const SAME = new Set(['abs', 'floor', 'ceil', 'fract', 'sin', 'cos', 'tan', 'exp', 'exp2', 'log', 'sign', 'round', 'saturate',
  'normalize', 'sqrt', 'fwidth', 'reflect', 'cross', 'trunc'])
const SCALAR = new Set(['length', 'dot', 'distance'])

const size = t => (t.startsWith('vec') ? Number(t[3]) : 1)
const isVec = t => t.startsWith('vec')
const isBoolVec = t => isVec(t) && t.endsWith('b')

function tokens(source) {
  const text = source.replace(/\/\/[^\n]*/g, '').replace(/\/\*[\s\S]*?\*\//g, '')
  const pattern = /\s*(\d*\.\d+(?:[eE][-+]?\d+)?|\d+\.?(?:[eE][-+]?\d+)?|[A-Za-z_]\w*|\+\+|--|[-+*\/%]=|==|!=|<=|>=|&&|\|\||[-+*\/%<>=!?:;,.(){}\[\]&])/y
  const out = []
  let at = 0
  while (true) {
    pattern.lastIndex = at
    const m = pattern.exec(text)
    if (!m) break
    out.push(m[1])
    at = pattern.lastIndex
  }
  if (text.slice(at).trim()) throw new Error('Unreadable shader text: ' + text.slice(at, at + 40))
  return out
}

export function translate(source) {
  const list = tokens(source)
  let at = 0
  let temporary = 0
  const scopes = [new Map()]
  const peek = (k = 0) => list[at + k]
  const next = () => list[at++]
  const expect = t => { if (next() !== t) throw new Error(`Expected ${t} before ${list.slice(at - 1, at + 4).join(' ')}`) }
  const lookup = name => {
    for (let i = scopes.length - 1; i >= 0; i--) if (scopes[i].has(name)) return scopes[i].get(name)
    return null
  }

  const to = (e, type) => {
    if (e.type === type) return e.code
    if (e.type === 'i32' && type === 'f32') return e.literal ? e.code + '.0' : `f32(${e.code})`
    if (e.type === 'f32' && type === 'i32') return `i32(${e.code})`
    if (isVec(type) && !isVec(e.type) && !type.endsWith('b')) return `${type}(${to(e, 'f32')})`
    if (isVec(type) && e.type === 'bool') return `${type}(${e.code})`
    throw new Error(`Cannot use ${e.type} as ${type}: ${e.code}`)
  }
  const widest = items => {
    let best = 'i32'
    for (const e of items) {
      if (isVec(e.type)) { if (!isVec(best) || size(e.type) > size(best)) best = e.type } else if (e.type === 'f32' && best === 'i32') best = 'f32'
    }
    return best
  }

  function primary() {
    const t = next()
    if (t === '(') {
      const e = expression()
      expect(')')
      return { code: `(${e.code})`, type: e.type }
    }
    if (/^[\d.]/.test(t)) {
      const float = /[.eE]/.test(t)
      return { code: t.endsWith('.') ? t + '0' : t, type: float ? 'f32' : 'i32', literal: true }
    }
    if (t === 'true' || t === 'false') return { code: t, type: 'bool' }
    if (peek() === '(') {
      next()
      const args = []
      while (peek() !== ')') {
        args.push(expression())
        if (peek() === ',') next()
      }
      next()
      return call(t, args)
    }
    if (STRUCTS[t]) return { code: t, type: 'struct:' + t }
    const known = lookup(t)
    if (!known) throw new Error('Unknown name ' + t)
    return { code: known.name, type: known.type }
  }

  function call(name, args) {
    if (TYPES[name]) {
      const type = TYPES[name]
      if (!isVec(type)) return { code: `${type}(${args[0].code})`, type }
      return { code: `${type}(${args.map(a => (a.type === 'i32' ? to(a, 'f32') : a.code)).join(', ')})`, type }
    }
    if (name === 'select') {
      const type = widest([args[0], args[1]])
      return { code: `select(${to(args[0], type)}, ${to(args[1], type)}, ${args[2].code})`, type }
    }
    if (WIDEST.has(name)) {
      let type = widest(args)
      if (type === 'i32') type = 'f32'
      const list = args.map(a => to(a, type))
      if (name === 'fmod') return { code: `(${list[0]} % ${list[1]})`, type }
      return { code: `${name}(${list.join(', ')})`, type }
    }
    if (SAME.has(name)) {
      const type = args[0].type === 'i32' ? 'f32' : args[0].type
      return { code: `${name}(${args.map(a => to(a, type)).join(', ')})`, type }
    }
    if (SCALAR.has(name)) {
      const type = widest(args)
      return { code: `${name}(${args.map(a => to(a, type === 'i32' ? 'f32' : type)).join(', ')})`, type: 'f32' }
    }
    throw new Error('Unknown function ' + name)
  }

  function postfix() {
    let e = primary()
    while (true) {
      if (peek() === '.') {
        next()
        const member = next()
        if (e.type.startsWith('struct:')) {
          const type = STRUCTS[e.type.slice(7)][member]
          if (!type) throw new Error('Unknown member ' + member)
          e = { code: `${e.code}.${member}`, type }
        } else if (isVec(e.type)) {
          e = { code: `${e.code}.${member}`, type: member.length === 1 ? (e.type.endsWith('b') ? 'bool' : 'f32') : `vec${member.length}f`,
            base: e, swizzle: member }
        } else {
          throw new Error(`No member ${member} on ${e.type}`)
        }
      } else if (peek() === '[') {
        next()
        const index = expression()
        expect(']')
        const type = e.type === 'mat4' ? 'vec4f' : e.type.startsWith('array:') ? e.type.slice(6) : 'f32'
        e = { code: `${e.code}[${index.code}]`, type }
      } else {
        return e
      }
    }
  }

  function unary() {
    const t = peek()
    if (t === '-' || t === '+') {
      next()
      const e = unary()
      return t === '+' ? e : { code: `-${e.code}`, type: e.type, literal: e.literal }
    }
    if (t === '!') {
      next()
      const e = unary()
      return { code: `!${e.code}`, type: e.type }
    }
    return postfix()
  }

  const LEVELS = [['||'], ['&&'], ['&'], ['==', '!='], ['<', '>', '<=', '>='], ['+', '-'], ['*', '/', '%']]
  function combine(op, a, b) {
    if (op === '||' || op === '&&') return { code: `(${a.code} ${op} ${b.code})`, type: 'bool' }
    if (op === '&') return { code: `(${a.code} & ${b.code})`, type: 'i32' }
    if (['==', '!=', '<', '>', '<=', '>='].includes(op)) {
      if (a.type === 'bool') return { code: `(${a.code} ${op} ${b.code})`, type: 'bool' }
      const type = widest([a, b])
      return { code: `(${to(a, type)} ${op} ${to(b, type)})`, type: isVec(type) ? `vec${size(type)}b` : 'bool' }
    }
    if (a.type === 'mat4' || b.type === 'mat4') {
      return { code: `(${a.code} ${op} ${b.code})`, type: a.type === 'mat4' && b.type === 'mat4' ? 'mat4' : 'vec4f' }
    }
    const type = widest([a, b])
    const side = e => (isVec(e.type) ? e.code : to(e, isVec(type) ? 'f32' : type))
    return { code: `(${side(a)} ${op} ${side(b)})`, type }
  }
  function binary(level = 0) {
    if (level === LEVELS.length) return unary()
    let a = binary(level + 1)
    while (LEVELS[level].includes(peek())) {
      const op = next()
      a = combine(op, a, binary(level + 1))
    }
    return a
  }
  function expression() {
    const condition = binary()
    if (peek() !== '?') return condition
    next()
    const yes = expression()
    expect(':')
    const no = expression()
    let type = widest([yes, no])
    if (yes.type === 'bool') type = 'bool'
    if (isBoolVec(condition.type) && !isVec(type)) type = `vec${size(condition.type)}f`
    return { code: `select(${to(no, type)}, ${to(yes, type)}, ${condition.code})`, type }
  }

  const truth = e => (e.type === 'bool' ? e.code : `(${to(e, 'f32')} != 0.0)`)

  function assignment(terminator) {
    if (peek() === '++' || peek() === '--') {
      const op = next()
      const e = postfix()
      if (terminator) expect(terminator)
      return `${e.code}${op};`
    }
    const target = postfix()
    const op = next()
    if (op === '++' || op === '--') {
      if (terminator) expect(terminator)
      return `${target.code}${op};`
    }
    if (!['=', '+=', '-=', '*=', '/='].includes(op)) throw new Error('Unexpected ' + op)
    let value = expression()
    if (terminator) expect(terminator)
    if (target.swizzle && target.swizzle.length > 1) {
      if (op !== '=') value = combine(op[0], target, value)
      const base = target.base
      const name = `t${temporary++}_`
      const letters = 'xyzw', alias = { r: 'x', g: 'y', b: 'z', a: 'w' }
      const picked = [...target.swizzle].map(c => alias[c] ?? c)
      const parts = []
      for (let i = 0; i < size(base.type); i++) {
        const k = picked.indexOf(letters[i])
        parts.push(k < 0 ? `${base.code}.${letters[i]}` : `${name}[${k}]`)
      }
      return `{ let ${name} = ${to(value, target.type)}; ${base.code} = ${base.type}(${parts.join(', ')}); }`
    }
    if (op === '=') return `${target.code} = ${to(value, target.type)};`
    const right = isVec(target.type) && !isVec(value.type) ? to(value, 'f32') : value.type === 'mat4' ? value.code : to(value, target.type)
    return `${target.code} ${op} ${right};`
  }

  function declaration() {
    if (peek() === 'const') next()
    const type = TYPES[next()]
    const out = []
    while (true) {
      const name = next()
      const local = `v_${name}`
      if (peek() === '[') {
        next()
        if (peek() !== ']') next()
        expect(']')
        expect('=')
        expect('{')
        const items = []
        while (peek() !== '}') {
          items.push(to(expression(), type))
          if (peek() === ',') next()
        }
        next()
        out.push(`var ${local} = array<${type}, ${items.length}>(${items.join(', ')});`)
        scopes[scopes.length - 1].set(name, { name: local, type: 'array:' + type })
      } else if (peek() === '=') {
        next()
        const value = to(expression(), type)
        out.push(`var ${local}: ${type} = ${value};`)
        scopes[scopes.length - 1].set(name, { name: local, type })
      } else {
        out.push(`var ${local}: ${type};`)
        scopes[scopes.length - 1].set(name, { name: local, type })
      }
      if (peek() === ',') { next(); continue }
      break
    }
    return out.join(' ')
  }

  function block() {
    scopes.push(new Map())
    const out = []
    if (peek() === '{') {
      next()
      while (peek() !== '}') out.push(statement())
      next()
    } else {
      out.push(statement())
    }
    scopes.pop()
    return `{\n${out.join('\n')}\n}`
  }

  function statement() {
    const t = peek()
    if (t === '{') return block()
    if (t === ';') { next(); return '' }
    if (t === 'if') {
      next()
      expect('(')
      const condition = truth(expression())
      expect(')')
      let code = `if (${condition}) ${block()}`
      if (peek() === 'else') {
        next()
        code += peek() === 'if' ? ` else ${statement()}` : ` else ${block()}`
      }
      return code
    }
    if (t === 'for') {
      next()
      expect('(')
      scopes.push(new Map())
      const start = peek() === ';' ? '' : (TYPES[peek()] || peek() === 'const' ? declaration() : assignment(null)).replace(/;$/, '')
      expect(';')
      const condition = peek() === ';' ? 'true' : truth(expression())
      expect(';')
      const step = peek() === ')' ? '' : assignment(null).replace(/;$/, '')
      expect(')')
      const body = block()
      scopes.pop()
      return `for (${start}; ${condition}; ${step}) ${body}`
    }
    if (t === 'continue' || t === 'break') {
      next()
      expect(';')
      return t + ';'
    }
    if (t === 'discard_fragment') {
      next()
      expect('(')
      expect(')')
      expect(';')
      return 'discard;'
    }
    if (t === 'const' || (TYPES[t] && peek(1) !== '(')) {
      const code = declaration()
      expect(';')
      return code
    }
    return assignment(';')
  }

  const out = []
  while (at < list.length) out.push(statement())
  return out.join('\n')
}
