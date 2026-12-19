// shot.mjs: the screenshot tool of the dsh task (the agent calls it as `shot index.html 0`) and the kit's page capture.
// A page at a CSS viewport of 1280x720, deviceScaleFactor 1, at a given second of its own clock: Playwright's fake clock
// (Date, timers, requestAnimationFrame, performance.now) installed at 0 and run forward t s, every CSS/Web animation paused
// at t, and an SVG's SMIL timeline set to t. So a shot at t is the same picture however long the machine took.
//   node shot.mjs <page.html> <seconds> [out.png]           one shot; prints the PNG path and the page's console errors
//   node shot.mjs <page.html> --loop <fps> <n> <outdir>      n frames at t = k / fps (f_000.png ...), for the film's loop
// PW names a directory holding node_modules/playwright-core (default /home/user/clipdsh/pw). Network: the page gets none
// (every request outside file:// is aborted and printed as an error), as the task asks for one file with nothing external.
// Knobs (environment; with none set the tool is the 1280x720 file:// tool above, byte for byte):
//   SHOT_W, SHOT_H     the viewport in CSS px (default 1280, 720); the tongs take's 4:5 page is 1080x1350
//   SHOT_SERVE=1       open the page over http://127.0.0.1:<port>/ from a static server on the page's folder (GET only, that folder
//                      only), not file://: Chromium refuses `import` of a module from a file:// page, and a page that works only
//                      under a flag is not a page that works. The only request the page may make outside file: is to that port
//   SHOT_WEBGL=1       WebGL on a machine with no card for the browser: ANGLE's SwiftShader, in-process GPU (the box's headless
//                      Chromium has no GL without them, docs/release-film.md "함정"). --disable-gpu-compositing is there because
//                      with --in-process-gpu a page with no canvas at all (text only) fails Page.captureScreenshot; measured on
//                      the box 2026-12-18: with it a text page, a 2D canvas and a WebGL page with a DOM overlay all capture
//   SHOT_SEED=N        Math.random is a fixed generator seeded N, so a page that scatters trees with it draws the same picture in
//                      the one shot and the loop
//   SHOT_STATS=1       after a one-shot capture, print one line on the picture (frames-check.mjs picture()): size, the share of
//                      pixels that are not the background colour, distinct colours, luma spread. A model with no eyes reads
//                      "painted 0 %" as a blank page
//   SHOT_PAUSE=1       stop the page's clock after the install (Playwright's installed clock keeps running at real speed until it is
//                      paused: measured, a page clock moved 2002 ms in 2000 ms of real time with no runFor), so the page's time
//                      moves only by the runFor below and a shot at t is the same picture however long the machine took. The page
//                      then starts at 100 ms of its own clock and is run 100 ms (six frames) before the first capture, so a page has drawn once at t = 0: page time = 0.2 s + t. Without it a page drawn from requestAnimationFrame
//                      is as many frames ahead as the machine was slow
//   SHOT_TIMEOUT_MS    the page's default timeout, load included (default 30000); a software-GL scene needs more
//   SHOT_BROWSER       the path of a Chromium executable to launch instead of Playwright's own (a Mac whose Playwright cache is of
//                      another revision than playwright-core wants)
import fs from 'node:fs'
import http from 'node:http'
import path from 'node:path'
import { createRequire } from 'node:module'

const PW = process.env.PW || '/home/user/clipdsh/pw'
const { chromium } = createRequire(path.join(PW, 'x.js'))('playwright-core')
const [html, a2, ...rest] = process.argv.slice(2)
if (!html || a2 === undefined) {
  console.error('usage: shot <page.html> <seconds> [out.png] | shot <page.html> --loop <fps> <n> <outdir>')
  process.exit(64)
}
const dim = (name, dflt) => {
  const v = process.env[name] === undefined || process.env[name] === '' ? dflt : Number(process.env[name])
  if (!Number.isInteger(v) || v < 64 || v > 4096) { console.error(`shot: ${name} is a whole number of CSS px from 64 to 4096`); process.exit(64) }
  return v
}
const VW = dim('SHOT_W', 1280)
const VH = dim('SHOT_H', 720)
const SERVE = process.env.SHOT_SERVE === '1'
const WEBGL = process.env.SHOT_WEBGL === '1'
const STATS = process.env.SHOT_STATS === '1'
const PAUSE = process.env.SHOT_PAUSE === '1'
const SEED = process.env.SHOT_SEED === undefined || process.env.SHOT_SEED === '' ? null : Number(process.env.SHOT_SEED)
if (SEED !== null && !Number.isInteger(SEED)) { console.error('shot: SHOT_SEED is a whole number'); process.exit(64) }
const TIMEOUT = process.env.SHOT_TIMEOUT_MS ? Number(process.env.SHOT_TIMEOUT_MS) : 30000
if (!Number.isFinite(TIMEOUT) || TIMEOUT < 1000) { console.error('shot: SHOT_TIMEOUT_MS is milliseconds, at least 1000'); process.exit(64) }
const file = path.resolve(html)
if (!fs.existsSync(file)) {
  console.error(`shot: ${html}: no such file`)
  process.exit(66)
}
const loop = a2 === '--loop'
const times = loop ? Array.from({ length: Number(rest[1]) }, (_, k) => k / Number(rest[0])) : [Number(a2)]
if (times.some((t) => !Number.isFinite(t) || t < 0 || t > 600)) {
  console.error('shot: seconds is a number from 0 to 600')
  process.exit(64)
}
const outs = loop
  ? times.map((_, k) => path.join(rest[2], `f_${String(k).padStart(3, '0')}.png`))
  : [path.resolve(rest[0] || `shot-${a2}.png`)]
if (loop) fs.mkdirSync(rest[2], { recursive: true })

// The static server of SHOT_SERVE: GET and HEAD of files under the page's folder, nothing else.
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.json': 'application/json',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.txt': 'text/plain', '.wasm': 'application/wasm' }
let server = null
let origin = null
let url = 'file://' + file
if (SERVE) {
  const root = path.dirname(file)
  server = http.createServer((req, res) => {
    const p = path.resolve(root, '.' + decodeURIComponent(new URL(req.url, 'http://x').pathname))
    if ((req.method !== 'GET' && req.method !== 'HEAD') || (p !== root && !p.startsWith(root + path.sep)) || !fs.existsSync(p) || !fs.statSync(p).isFile()) {
      res.writeHead(404, { 'content-type': 'text/plain' })
      res.end('not found')
      return
    }
    res.writeHead(200, { 'content-type': MIME[path.extname(p)] ?? 'application/octet-stream', 'cache-control': 'no-store' })
    res.end(req.method === 'HEAD' ? undefined : fs.readFileSync(p))
  })
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok))
  origin = `http://127.0.0.1:${server.address().port}`
  url = `${origin}/${encodeURIComponent(path.basename(file))}`
}
const launchArgs = WEBGL ? ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--in-process-gpu', '--disable-gpu-compositing'] : []
const allowed = (u) => u.startsWith('file:') || (origin !== null && (u === origin || u.startsWith(origin + '/')))
const seedScript = (s) => `(() => { let a = ${s} >>> 0; Math.random = () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296 } })()`

const browser = await chromium.launch({ headless: true, args: launchArgs, ...(process.env.SHOT_BROWSER ? { executablePath: process.env.SHOT_BROWSER } : {}) })
const errors = []
async function open() {
  const page = await browser.newPage({ viewport: { width: VW, height: VH }, deviceScaleFactor: 1 })
  page.setDefaultTimeout(TIMEOUT)
  page.on('console', (m) => { if (m.type() === 'error') errors.push(`console.error: ${m.text()}`) })
  page.on('pageerror', (e) => errors.push(`pageerror: ${String(e.message ?? e)}`))
  await page.route((u) => !allowed(u.href), (r) => { errors.push(`blocked request: ${r.request().url()}`); r.abort() })
  if (SEED !== null) await page.addInitScript(seedScript(SEED))
  return page
}
// A loop is one page whose clock runs forward from frame to frame: a fresh page a frame would restart the page at every
// frame, and a page that draws from Math.random (a ball's first direction) would show a different game in each frame.
if (loop) {
  const page = await open()
  if (!page.clock) { console.error('shot: --loop needs Playwright\'s page.clock'); process.exit(69) }
  await page.clock.install({ time: 0 })
  if (PAUSE) await page.clock.pauseAt(100)
  await page.goto(url, { waitUntil: 'load', timeout: TIMEOUT })
  if (PAUSE) await page.clock.runFor(100)
  let now = 0
  for (let i = 0; i < times.length; i++) {
    const ms = Math.round(times[i] * 1000)
    await page.clock.runFor(ms - now)
    now = ms
    await page.evaluate((ms) => {
      for (const a of document.getAnimations()) { a.pause(); a.currentTime = ms }
      for (const s of document.querySelectorAll('svg')) if (s.pauseAnimations) { s.pauseAnimations(); s.setCurrentTime(ms / 1000) }
    }, ms)
    await page.screenshot({ path: outs[i], type: 'png' })
  }
  await page.close()
}
for (let i = 0; i < (loop ? 0 : times.length); i++) {
  const t = times[i]
  const page = await open()
  if (page.clock) await page.clock.install({ time: 0 })
  if (PAUSE && page.clock) await page.clock.pauseAt(100)
  await page.goto(url, { waitUntil: 'load', timeout: TIMEOUT })
  if (PAUSE && page.clock) await page.clock.runFor(100)
  if (page.clock) await page.clock.runFor(Math.round(t * 1000))
  await page.evaluate((ms) => {
    for (const a of document.getAnimations()) { a.pause(); a.currentTime = ms }
    for (const s of document.querySelectorAll('svg')) if (s.pauseAnimations) { s.pauseAnimations(); s.setCurrentTime(ms / 1000) }
  }, t * 1000)
  await page.screenshot({ path: outs[i], type: 'png' })
  await page.close()
}
await browser.close()
if (server) server.close()
if (!loop) console.log(`saved ${outs[0]} (${VW}x${VH}, t = ${times[0]} s)`)
else console.log(`saved ${outs.length} frames in ${rest[2]} (${VW}x${VH}, ${rest[0]} fps)`)
if (STATS && !loop) {
  const { picture } = await import('./frames-check.mjs')
  const p = picture(fs.readFileSync(outs[0]))
  console.log(`picture: ${p.w}x${p.h}, painted ${p.painted_pct} % (pixels that are not the background colour rgb(${p.background.join(',')})), ${p.distinct} distinct colours, luma spread ${p.luma_sd}${p.painted_pct < 1 ? ' - the page is blank' : ''}`)
}
const uniq = [...new Set(errors)]
console.log(uniq.length ? `console errors (${uniq.length}):\n` + uniq.join('\n') : 'console errors: none')
