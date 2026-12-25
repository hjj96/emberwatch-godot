// Offline finish for both Frontier players. Node 20+, no npm dependencies.
// Use the original frontier-live-heroes.glb from the parent of the art change.
// node tools/finish-frontier-heroes.mjs original.glb assets/frontier-live-heroes.glb
import { readFileSync, writeFileSync } from 'node:fs'
import { strict as assert } from 'node:assert'

const [input, output] = process.argv.slice(2)
assert(input && output && input !== output, 'Specify different input and output .glb paths')
const source = readFileSync(input)
assert.equal(source.toString('ascii', 0, 4), 'glTF')
const jsonEnd = 20 + source.readUInt32LE(12)
const gltf = JSON.parse(source.toString('utf8', 20, jsonEnd))
const { accessors, bufferViews, meshes, nodes, materials } = gltf
const blocks = bufferViews.map(({byteOffset = 0, byteLength}) =>
  source.subarray(jsonEnd + 8 + byteOffset, jsonEnd + 8 + byteOffset + byteLength))
const primitive = i => meshes[i].primitives[0]
const values = i => {
  const {bufferView, componentType, type, count, byteOffset = 0} = accessors[i]
  const block = blocks[bufferView], stride = type === 'SCALAR' ? 1 : 3
  const ArrayType = {5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array}[componentType]
  const data = new ArrayType(block.buffer, block.byteOffset + byteOffset, count * stride)
  return stride === 1 ? data : Array.from({length: count}, (_, k) => Array.from(data.subarray(k*3, k*3+3)))
}
const axes = [0, 1, 2]
const sub = (a,b) => [a[0]-b[0], a[1]-b[1], a[2]-b[2]]
const mul = (a,k) => [a[0]*k, a[1]*k, a[2]*k]
const dot = (a,b) => a[0]*b[0] + a[1]*b[1] + a[2]*b[2]
const cross = (a,b) => [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
const unit = a => mul(a, 1 / Math.hypot(...a))
const mix = (x,y,t) => x + (y-x)*t

// Radius-limited visibility in bind space. Each rigid part gets its own tree.
// Rays never hit their source part. The free hands, feet and weapon cast no
// permanent shadow on the torso when the pose changes.
function tree(tris) {
  const lo = [Infinity,Infinity,Infinity], hi = lo.map(x => -x)
  for (const t of tris) for (const v of t) for (const k of axes) {
    lo[k] = Math.min(lo[k], v[k])
    hi[k] = Math.max(hi[k], v[k])
  }
  if (tris.length <= 8) return {lo, hi, faces: tris.map(([a,b,c]) => [a, sub(b,a), sub(c,a)])}
  const sizes = sub(hi, lo), k = sizes.indexOf(Math.max(...sizes))
  const center = t => t[0][k]+t[1][k]+t[2][k]
  tris.sort((a,b) => center(a)-center(b))
  const mid = tris.length >> 1
  return {lo, hi, left: tree(tris.slice(0,mid)), right: tree(tris.slice(mid))}
}
function nearest(node, p, dir, inv, limit) {
  let near = .0004, far = limit
  for (let k=0; k<3; k++) {
    const a = (node.lo[k]-p[k])*inv[k], b = (node.hi[k]-p[k])*inv[k]
    near = Math.max(near, Math.min(a,b))
    far = Math.min(far, Math.max(a,b))
    if (near > far) return limit
  }
  if (!node.faces) return nearest(node.right, p, dir, inv, nearest(node.left,p,dir,inv,limit))
  for (const [a,e,f] of node.faces) {
    const h = cross(dir,f), det = dot(e,h)
    if (Math.abs(det) < 1e-10) continue
    const s = sub(p,a), u = dot(s,h)/det
    if (u < 0 || u > 1) continue
    const q = cross(s,e), v = dot(dir,q)/det
    if (v < 0 || u+v > 1) continue
    const distance = dot(f,q)/det
    if (distance > .0004 && distance < limit) limit = distance
  }
  return limit
}

const pieces = []
function collect(node, transforms = []) {
  assert(!node.rotation && !node.scale && !node.translation, 'Expected the original matrix rig')
  if (node.matrix) transforms = [node.matrix, ...transforms]
  if (node.mesh != null) {
    const prim = primitive(node.mesh)
    assert(prim.attributes.COLOR_0 == null, 'Expected the unfinished player model')
    const transform = (v, w) => transforms.reduce((v,m) =>
      axes.map(i => m[i]*v[0] + m[i+4]*v[1] + m[i+8]*v[2] + m[i+12]*w), v)
    const points = values(prim.attributes.POSITION).map(v => transform(v,1))
    const normals = values(prim.attributes.NORMAL).map(v => unit(transform(v,0)))
    const indices = values(prim.indices), faces = []
    for (let i=0; i<indices.length; i+=3) faces.push([points[indices[i]],points[indices[i+1]],points[indices[i+2]]])
    pieces.push({name: node.name, prim, points, normals, indices, root: tree(faces)})
  }
  for (const child of node.children ?? []) collect(nodes[child], transforms)
}
// The guest uses the same geometry and a separate beard material.
const host = nodes.find(n => n.name === 'Hero_host')
function find(n, name) {
  if (n.name === name) return n
  for (const id of n.children ?? []) {
    const child = find(nodes[id], name)
    if (child) return child
  }
}
collect(find(host, 'BodyPivot'))
const rays = Array.from({length: 160}, (_,i) => {
  const y = 2*(i+.5)/160-1, r = Math.sqrt(1-y*y), a = (i+.5)*2.399963229728653
  const dir = [Math.cos(a)*r, y, Math.sin(a)*r]
  return {dir, inv: dir.map(v => 1/v)}
})
for (const part of pieces) {
  if (/^(Pupil|Glint)/.test(part.name)) continue
  const {name, points, normals, indices, prim} = part
  const radius = /^(Body|Shorts)/.test(name) ? .18 : .112
  const strength = name.startsWith('EyeWhite') ? .19 : .43
  const shadows = points.map((p,i) => {
    const targets = pieces.filter(o => o !== part && axes.every(k =>
      p[k] + radius > o.root.lo[k] && p[k] - radius < o.root.hi[k]))
    if (!targets.length) return 0
    let blocked = 0, total = 0
    for (const {dir,inv} of rays) {
      const weight = dot(normals[i], dir)
      if (weight <= 0) continue
      let nearestHit = radius
      for (const o of targets) nearestHit = nearest(o.root, p, dir, inv, nearestHit)
      const t = 1 - nearestHit/radius
      blocked += weight*t*t*(3-2*t)
      total += weight
    }
    return blocked / total
  })
  // One adjacency pass softens contacts on the low-poly belt and beard.
  const accum = new Float32Array(points.length), weights = new Uint16Array(points.length)
  for (let i=0; i<indices.length; i+=3) {
    const tri = indices.subarray(i,i+3)
    const mean = (shadows[tri[0]] + shadows[tri[1]] + shadows[tri[2]]) / 3
    for (const a of tri) { accum[a] += mean; weights[a]++ }
  }
  const bytes = Buffer.alloc(points.length*4, 255)
  for (let i=0; i<points.length; i++) {
    const shade = mix(shadows[i], accum[i]/(weights[i] || 1), .56)
    bytes.fill(Math.round(255*(1-strength*shade)), i*4, i*4+3)
  }
  const view = bufferViews.push({buffer: 0, target: 34962, byteLength: bytes.length})-1
  blocks.push(bytes)
  const id = accessors.push({bufferView: view, componentType: 5121, normalized: true, count: points.length, type: 'VEC4'})-1
  for (const mesh of meshes) for (const p of mesh.primitives)
    if (p.attributes.POSITION === prim.attributes.POSITION) p.attributes.COLOR_0 = id
}

for (const material of materials) {
  if (['Eyes', 'Pupils', 'Eye highlights'].includes(material.name)) continue
  const pbr = material.pbrMetallicRoughness
  pbr.roughnessFactor = Math.min(.95, +(pbr.roughnessFactor + (pbr.metallicFactor > 0 ? .11 : .075)).toFixed(3))
}


// Original outer silhouette, inset cheek, half thickness of the poll or edge.
// The outer blade has a thin land. Two bevels roll into the broad flat cheek.
const profile = [
  [.644, .116, .614, .083, .047],
  [.644, -.605, .614, -.551, .042],
  [.631, -.619, .604, -.560, .011],
  [.551, -.624, .549, -.564, .011],
  [.445, -.614, .453, -.555, .011],
  [.346, -.592, .365, -.533, .011],
  [.260, -.557, .287, -.504, .011],
  [.177, -.508, .232, -.470, .011],
  [.172, -.491, .230, -.452, .011],
  [.415, -.111, .445, -.119, .042],
  [.415, .116, .445, .083, .047],
  [.424, .130, .454, .100, .047],
  [.635, .130, .605, .100, .047]
]
function axe(attributes) {
  const pos = values(attributes.POSITION), normal = values(attributes.NORMAL), color = values(attributes.COLOR_0)
  const handle = color.findIndex(c => c[0] !== color[0][0])
  assert(handle === 720 && pos.length === 1014, 'Expected the original Stoneborn axe')
  const face = color[handle], edge = color[780], poll = color[888]
  for (const data of [pos,normal,color]) data.length = handle
  function triangle(a,b,c,shade,reverse = false) {
    if (reverse) [b,c] = [c,b]
    const n = unit(cross(sub(b,a), sub(c,a)))
    assert(n.every(Number.isFinite))
    pos.push(a,b,c)
    normal.push(n,n,n)
    color.push(shade,shade,shade)
  }
  function strip(a,b,c,d,shade,reverse) {
    triangle(a,b,c,shade,reverse)
    triangle(a,c,d,shade,reverse)
  }
  function ring(side, row) {
    return profile.map(([y,z,iy,iz,x]) => {
      const t = [0,.69,1][row], width = [x,.059,.063][row]
      return [side*width, mix(y,iy,t), mix(z,iz,t)]
    })
  }
  for (const side of [-1,1]) {
    const outer = ring(side,0), shoulder = ring(side,1), inner = ring(side,2)
    const back = ring(-1,0), reverse = side < 0
    for (let i=0; i<outer.length; i++) {
      const j = (i+1) % outer.length, blade = i >= 2 && i <= 7
      if (side > 0) strip(outer[i],outer[j],back[j],back[i],blade ? mul(edge,1.26) : poll)
      strip(shoulder[i],shoulder[j],outer[j],outer[i],blade ? mul(edge,1.13) : mul(face,1.21),reverse)
      strip(inner[i],inner[j],shoulder[j],shoulder[i],blade ? mul(edge,.87) : mul(face,1.08),reverse)
      triangle([side*.063,.513,-.217],inner[j],inner[i],face,reverse)
    }
  }
  // Replace only the original non-indexed triangle soup, preserving grip,
  // local basis, blade dimensions, single surface and original shaft geometry.
  for (const [key,data] of Object.entries({POSITION:pos, NORMAL:normal, COLOR_0:color})) {
    const acc = accessors[attributes[key]], view = bufferViews[acc.bufferView]
    const raw = new Float32Array(data.flat())
    acc.count = data.length
    acc.min = axes.map(k => Math.fround(Math.min(...data.map(v => v[k]))))
    acc.max = axes.map(k => Math.fround(Math.max(...data.map(v => v[k]))))
    blocks[acc.bufferView] = Buffer.from(raw.buffer)
    view.byteLength = raw.byteLength
  }
}
for (const player of ['Hero_host','Hero_guest']) {
  const tool = find(nodes.find(n => n.name === player), 'Stoneborn broadhead')
  axe(primitive(nodes[tool.children[0]].mesh).attributes)
}

const u32 = n => { const b = Buffer.alloc(4); b.writeUInt32LE(n); return b }
const pad = (b, fill = 0) => Buffer.concat([b,Buffer.alloc((4-b.length%4)%4,fill)])
let offset = 0
for (const [i,v] of bufferViews.entries()) {
  v.byteOffset = offset
  blocks[i] = pad(blocks[i])
  offset += blocks[i].length
}
const bin = Buffer.concat(blocks)
gltf.buffers[0].byteLength = bin.length
const json = pad(Buffer.from(JSON.stringify(gltf)),32)
writeFileSync(output, Buffer.concat([
  Buffer.from('glTF'),u32(2),u32(28+json.length+bin.length),u32(json.length),Buffer.from('JSON'),json,
  u32(bin.length),Buffer.from('BIN\0'),bin
]))
