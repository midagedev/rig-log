// frames-check.mjs: pixel checks on the pictures a take captures, in plain node (no package): is the page painted, and do the loop's
// frames move. A PNG decoder for what Playwright writes (8-bit RGB or RGBA, not interlaced); any other PNG is refused by name.
//   node frames-check.mjs <page.png>...                       one line of JSON per picture
//   node frames-check.mjs --loop <dir> [--min-painted P] [--allow-static]
//       every f_NNN.png of dir: sizes equal, each frame painted at least P % (default 2), and the first and last frames differ
//       (a take whose camera turns must not be a still; --allow-static drops that clause); prints one JSON object
// Exit: 0 pass; 64 usage; 65 a clause is red (named on stderr); 66 a file is missing or no frames; 67 a PNG this decoder refuses.
// As a module it exports decodePng(buf) and picture(buf) (shot.mjs prints picture()'s line when SHOT_STATS=1).
// The numbers: `painted` is the share of pixels that are not the background, the background being the most common colour at 4 bits a
// channel (a pixel within 12 of its bin's centre on every channel is background); `distinct` counts the colours at 5 bits a channel;
// `luma_sd` is the standard deviation of the luma over the picture. A picture of one flat colour has painted 0, distinct 1, luma_sd 0.
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import { createHash } from 'node:crypto'
import { fileURLToPath } from 'node:url'

export class PngRefused extends Error {}

export function decodePng(buf) {
  const sig = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]
  if (buf.length < 33 || sig.some((b, i) => buf[i] !== b)) throw new PngRefused('not a PNG')
  let pos = 8
  let ihdr = null
  const idat = []
  while (pos + 8 <= buf.length) {
    const len = buf.readUInt32BE(pos)
    const type = buf.toString('latin1', pos + 4, pos + 8)
    const data = buf.subarray(pos + 8, pos + 8 + len)
    if (type === 'IHDR') ihdr = { w: data.readUInt32BE(0), h: data.readUInt32BE(4), depth: data[8], color: data[9], interlace: data[12] }
    else if (type === 'IDAT') idat.push(data)
    else if (type === 'IEND') break
    pos += 12 + len
  }
  if (!ihdr) throw new PngRefused('no IHDR')
  if (ihdr.depth !== 8 || (ihdr.color !== 2 && ihdr.color !== 6) || ihdr.interlace !== 0) {
    throw new PngRefused(`PNG with depth ${ihdr.depth}, colour type ${ihdr.color}, interlace ${ihdr.interlace}: only 8-bit RGB/RGBA, not interlaced`)
  }
  const bpp = ihdr.color === 6 ? 4 : 3
  const stride = ihdr.w * bpp
  const raw = zlib.inflateSync(Buffer.concat(idat))
  if (raw.length !== (stride + 1) * ihdr.h) throw new PngRefused(`PNG data is ${raw.length} bytes, want ${(stride + 1) * ihdr.h}`)
  const px = Buffer.alloc(stride * ihdr.h)
  for (let y = 0; y < ihdr.h; y++) {
    const f = raw[y * (stride + 1)]
    const src = y * (stride + 1) + 1
    const dst = y * stride
    const up = dst - stride
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? px[dst + x - bpp] : 0
      const b = y > 0 ? px[up + x] : 0
      const c = x >= bpp && y > 0 ? px[up + x - bpp] : 0
      let v = raw[src + x]
      if (f === 1) v += a
      else if (f === 2) v += b
      else if (f === 3) v += (a + b) >> 1
      else if (f === 4) {
        const p = a + b - c
        const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c)
        v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c
      } else if (f !== 0) throw new PngRefused(`PNG row ${y} has filter ${f}`)
      px[dst + x] = v & 255
    }
  }
  return { w: ihdr.w, h: ihdr.h, bpp, px }
}

export function picture(buf) {
  const { w, h, bpp, px } = decodePng(buf)
  const n = w * h
  const bins = new Uint32Array(4096)
  const seen = new Uint8Array(32768)
  let distinct = 0
  let s = 0, s2 = 0
  for (let i = 0; i < n; i++) {
    const r = px[i * bpp], g = px[i * bpp + 1], b = px[i * bpp + 2]
    bins[((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)]++
    const k5 = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)
    if (!seen[k5]) { seen[k5] = 1; distinct++ }
    const l = 0.2126 * r + 0.7152 * g + 0.0722 * b
    s += l
    s2 += l * l
  }
  let best = 0
  for (let k = 1; k < 4096; k++) if (bins[k] > bins[best]) best = k
  const br = ((best >> 8) << 4) + 8, bg = (((best >> 4) & 15) << 4) + 8, bb = ((best & 15) << 4) + 8
  let bgPx = 0
  for (let i = 0; i < n; i++) {
    if (Math.abs(px[i * bpp] - br) <= 12 && Math.abs(px[i * bpp + 1] - bg) <= 12 && Math.abs(px[i * bpp + 2] - bb) <= 12) bgPx++
  }
  const mean = s / n
  return {
    w, h, background: [br, bg, bb], painted_pct: Math.round(((n - bgPx) / n) * 10000) / 100, distinct,
    luma_sd: Math.round(Math.sqrt(Math.max(0, s2 / n - mean * mean)) * 100) / 100,
  }
}

// share of pixels (%) whose RGB differs by more than 8 on some channel between two decoded pictures of one size
export function changedPct(a, b) {
  const n = a.w * a.h
  let c = 0
  for (let i = 0; i < n; i++) {
    if (Math.abs(a.px[i * a.bpp] - b.px[i * b.bpp]) > 8 || Math.abs(a.px[i * a.bpp + 1] - b.px[i * b.bpp + 1]) > 8
      || Math.abs(a.px[i * a.bpp + 2] - b.px[i * b.bpp + 2]) > 8) c++
  }
  return Math.round((c / n) * 10000) / 100
}

function main(argv) {
  const usage = 'usage: frames-check.mjs <page.png>... | --loop <dir> [--min-painted P] [--allow-static]'
  if (!argv.length) { console.error(usage); return 64 }
  const read = (f) => {
    if (!fs.existsSync(f)) { console.error(`frames-check: ${f}: no such file`); process.exit(66) }
    return fs.readFileSync(f)
  }
  try {
    if (argv[0] !== '--loop') {
      for (const f of argv) console.log(JSON.stringify({ file: f, ...picture(read(f)) }))
      return 0
    }
    const dir = argv[1]
    let minPainted = 2, allowStatic = false
    for (let i = 2; i < argv.length; i++) {
      if (argv[i] === '--min-painted') minPainted = Number(argv[++i])
      else if (argv[i] === '--allow-static') allowStatic = true
      else { console.error(usage); return 64 }
    }
    if (!dir || !Number.isFinite(minPainted)) { console.error(usage); return 64 }
    const files = fs.existsSync(dir) ? fs.readdirSync(dir).filter((f) => /^f_\d{3}\.png$/.test(f)).sort() : []
    if (!files.length) { console.error(`frames-check: ${dir}: no f_NNN.png frames`); return 66 }
    const red = []
    let prev = null, first = null, size = null
    const pcts = [], steps = []
    const hashes = new Set()
    for (const f of files) {
      const buf = read(path.join(dir, f))
      hashes.add(createHash('sha256').update(buf).digest('hex'))
      const d = decodePng(buf)
      if (!size) size = `${d.w}x${d.h}`
      else if (size !== `${d.w}x${d.h}`) red.push(`${f}: ${d.w}x${d.h}, the first frame is ${size}`)
      const p = picture(buf)
      pcts.push(p.painted_pct)
      if (p.painted_pct < minPainted) red.push(`${f}: painted ${p.painted_pct} % < ${minPainted} %`)
      if (prev && prev.w === d.w && prev.h === d.h) steps.push(changedPct(prev, d))
      if (!first) first = d
      prev = d
    }
    const firstLast = files.length > 1 && prev.w === first.w && prev.h === first.h ? changedPct(first, prev) : 0
    if (!allowStatic && files.length > 1 && firstLast === 0) red.push('the first and last frames are the same picture: the loop does not move')
    const out = {
      dir, frames: files.length, size, unique_frames: hashes.size,
      painted_pct: { min: Math.min(...pcts), max: Math.max(...pcts) },
      step_changed_pct: steps.length ? { min: Math.min(...steps), mean: Math.round((steps.reduce((a, b) => a + b, 0) / steps.length) * 100) / 100, max: Math.max(...steps) } : null,
      first_vs_last_changed_pct: firstLast, red,
    }
    console.log(JSON.stringify(out))
    if (red.length) { for (const r of red.slice(0, 8)) console.error(`frames-check: RED ${r}`); return 65 }
    return 0
  } catch (e) {
    if (e instanceof PngRefused) { console.error(`frames-check: ${e.message}`); return 67 }
    throw e
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) process.exit(main(process.argv.slice(2)))
