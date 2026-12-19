// summarize-tongs.mjs OUT: the tongs take's JSON (OUT/film.json) and MANIFEST.md from record-tongs.sh's run directory. The requests tongs
// sent to the chat endpoint (from the proxy's index.jsonl: each request's prompt, cached and completion tokens, first-byte time and the
// server's own timings as the server reported them), tongs' own `result` object (its last --json line), the task's wall (epoch ms taken
// by record-tongs.sh around the fenced run), the fence's findings, and the page: index.html, page.png (t = 1 s), loop/f_NNN.png with
// frames-check.mjs's reading of both. Exit 65 names a run the film cannot show (no request, a request without usage, no tongs result,
// no page, a blank page, a loop that does not move, a fence finding).
// The schema is film049.tongs/1. Nothing here is a number the run did not measure: a field the run did not report is null.
import fs from 'node:fs'
import path from 'node:path'

const OUT = process.argv[2]
if (!OUT) { console.error('usage: node summarize-tongs.mjs OUT'); process.exit(64) }
const readJson = (f) => (fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, 'utf8')) : null)
const kit = readJson(path.join(OUT, 'meta.json'))
const R = path.join(OUT, 'mistral5')
const meta = readJson(path.join(R, 'meta.json'))
const bad = []
const fail = (why) => { bad.push(why); console.error('summarize: ' + why); process.exitCode = 65 }

const idx = path.join(R, 'task-proxy', 'index.jsonl')
const recs = fs.existsSync(idx) ? fs.readFileSync(idx, 'utf8').trim().split('\n').filter(Boolean).map((l) => JSON.parse(l)) : []
const chat = recs.filter((r) => r.method === 'POST' && /\/chat\/completions/.test(r.url)).sort((a, b) => a.n - b.n)
const reqs = chat.map((r) => {
  const u = r.usage ?? {}, t = r.timings ?? {}
  const prompt = u.prompt_tokens ?? (t.prompt_n !== undefined ? t.prompt_n + (t.cache_n ?? 0) : null)
  const cached = u.prompt_tokens_details?.cached_tokens ?? t.cache_n ?? null
  return {
    n: r.n, status: r.status ?? null, t_start: r.t_start, t_first_byte: r.t_first_byte ?? null, t_end: r.t_end ?? null,
    ttft_ms: r.t_first_byte !== undefined ? r.t_first_byte - r.t_start : null,
    images: r.images ?? 0, prompt_tokens: prompt, cached_tokens: cached, completion_tokens: u.completion_tokens ?? t.predicted_n ?? null,
    prompt_n: t.prompt_n ?? null, cache_n: t.cache_n ?? null, prompt_ms: t.prompt_ms ?? null, predicted_per_second: t.predicted_per_second ?? null,
    prompt_per_second: t.prompt_per_second ?? null, finish: r.finish_reason ?? null, reasoning_chunks: r.reasoning_chunks ?? 0,
    tools: r.tools ?? [], aborted: !!r.aborted, error: r.error ?? null,
  }
})
if (!reqs.length) fail('the proxy logged no chat request')
for (const q of reqs) if (q.status === 200 && (q.prompt_tokens === null || q.completion_tokens === null)) fail(`request ${q.n} has no usage or timings`)
const ok = reqs.filter((q) => q.status === 200 && !q.aborted)
const sum = (k) => ok.reduce((s, q) => s + (q[k] ?? 0), 0)
const tools = ok.flatMap((q) => q.tools)
const med = (a) => { const s = a.filter((x) => x !== null && x !== undefined).sort((x, y) => x - y); return s.length ? s[Math.floor((s.length - 1) / 2)] : null }

// tongs' last --json line: the result object (docs/run.md)
const outFile = path.join(R, 'task.out')
const lines = fs.existsSync(outFile) ? fs.readFileSync(outFile, 'utf8').trim().split('\n').filter(Boolean) : []
const events = lines.map((l) => { try { return JSON.parse(l) } catch { return null } }).filter(Boolean)
const result = [...events].reverse().find((e) => e.event === 'result') ?? null
if (!result) fail('tongs wrote no result event (cut by the fence\'s cap or a kill)')
const evCounts = {}
for (const e of events) evCounts[e.event] = (evCounts[e.event] ?? 0) + 1

const pageFile = kit.settings.page_file ?? 'index.html'
const page = fs.existsSync(path.join(R, 'work', pageFile))
if (!page) fail(`the task folder holds no ${pageFile}`)
const loopDir = path.join(R, 'loop')
const loop = fs.existsSync(loopDir) ? fs.readdirSync(loopDir).filter((f) => /^f_\d{3}\.png$/.test(f)).sort() : []
if (page && loop.length !== kit.loop.n) fail(`${loop.length} loop frames, want ${kit.loop.n}`)
let pageCheck = null
try { pageCheck = fs.existsSync(path.join(R, 'check-page.json')) ? JSON.parse(fs.readFileSync(path.join(R, 'check-page.json'), 'utf8').trim().split('\n')[0]) : null } catch { pageCheck = null }
const loopCheck = readJson(path.join(R, 'check-loop.json'))
if (page && !pageCheck) fail('page.png was not read by frames-check (no page.png or a PNG the decoder refuses)')
else if (page && pageCheck.painted_pct < 1) fail(`page.png is blank (painted ${pageCheck.painted_pct} %)`)
if (page && (!loopCheck || loopCheck.red.length)) fail(`the loop check is red or missing: ${loopCheck ? loopCheck.red.slice(0, 3).join(' | ') : (fs.existsSync(path.join(R, 'check-loop.err')) ? fs.readFileSync(path.join(R, 'check-loop.err'), 'utf8').trim().split('\n').slice(0, 3).join(' | ') : 'no output')}`)
if (meta.fence.findings.length) fail(`fence findings: ${meta.fence.findings.join('; ')}`)

const shotCalls = tools.filter((t) => typeof t.command === 'string' && /(^|[\s;&|`])shot\s/.test(t.command)).length
const first = ok[0] ?? null
const later = ok.slice(1)
const text = (f) => (fs.existsSync(path.join(R, f)) ? fs.readFileSync(path.join(R, f), 'utf8').trim() : null)
const wbCheck = readJson(path.join(R, 'check-wb.json'))
const props = readJson(path.join(R, 'props.json'))
const wall = (meta.t_task_end - meta.t_task_start) / 1000
const run = {
  id: 'mistral5', served_model: readJson(path.join(R, 'models.json'))?.data?.[0]?.id ?? null, ctx: props?.default_generation_settings?.n_ctx ?? null,
  modalities: props?.modalities ?? null,
  requests: ok.length, requests_failed: reqs.length - ok.length,
  tokens_in: sum('prompt_tokens'), tokens_cached: sum('cached_tokens'), tokens_out: sum('completion_tokens'),
  cached_pct: sum('prompt_tokens') ? Math.round((sum('cached_tokens') / sum('prompt_tokens')) * 1000) / 10 : null,
  first_request: first ? { prompt_tokens: first.prompt_tokens, ttft_ms: first.ttft_ms, prompt_per_second: first.prompt_per_second } : null,
  later_ttft_ms: { median: med(later.map((q) => q.ttft_ms)), min: later.length ? Math.min(...later.map((q) => q.ttft_ms ?? Infinity)) : null, max: later.length ? Math.max(...later.map((q) => q.ttft_ms ?? -Infinity)) : null },
  decode_tok_s: { median: med(ok.map((q) => q.predicted_per_second)), min: ok.length ? Math.min(...ok.map((q) => q.predicted_per_second ?? Infinity)) : null, max: ok.length ? Math.max(...ok.map((q) => q.predicted_per_second ?? -Infinity)) : null },
  reasoning_requests: ok.filter((q) => q.reasoning_chunks > 0).length,
  shot_calls: shotCalls, tool_calls: tools.length,
  wall_s: wall, tongs_rc: meta.tongs_rc, capped: meta.capped,
  tongs_result: result ? {
    exit: result.exit, code: result.code, stop: result.stop, turns: result.turns, tool_calls: result.tool_calls, tokens: result.tokens, speed: result.speed,
    cache: result.cache, changed: result.changed, bounds: result.bounds, sandbox: result.sandbox, refusals: result.refusals, error: result.error, text: result.text,
  } : null,
  event_counts: evCounts,
  fence: meta.fence,
  page: page ? `mistral5/work/${pageFile}` : null, still: page ? 'mistral5/page.png' : null,
  page_check: pageCheck, loop_check: loopCheck, page_capture_stdout: text('shot.out'), worldbench_checks: wbCheck,
  loop: { dir: 'mistral5/loop', fps: kit.loop.fps, n: loop.length, w: kit.loop.w, h: kit.loop.h },
  card_start: text('card-start.txt'), card_end: text('card-end.txt'),
  requests_log: reqs,
}
const film = {
  schema: 'film049.tongs/1', standin: false, recorded: kit.recorded, prompt: kit.prompt, prompt_parts: kit.prompt_parts ?? null, harness: kit.harness, bloomery: kit.bloomery,
  card: kit.card, host: kit.host, serve_args: meta.serve_args,
  settings: {
    ...kit.settings,
    thinking: 'as served: tongs\' default reasoning budget (reasoning_budget 4096, "medium", asked because the server\'s /props declares it takes one); no reasoning_effort and no chat_template_kwargs of the kit\'s own; the proxy adds nothing to a request',
    ctx_size: 'the serving default (no --ctx-size)', levers: 'none set', model_dir_mounted_in_fence: false,
  },
  run,
}
fs.writeFileSync(path.join(OUT, 'film.json'), JSON.stringify(film, null, 1))

const sums = fs.existsSync(path.join(OUT, 'SHA256SUMS')) ? fs.readFileSync(path.join(OUT, 'SHA256SUMS'), 'utf8').trim() : '(missing)'
const verLine = fs.existsSync(path.join(OUT, 'VERSION')) ? fs.readFileSync(path.join(OUT, 'VERSION'), 'utf8').trim() : '(missing)'
const modelArg = (meta.serve_args.match(/-m\s+(\S+)/) ?? [])[1] ?? '(see serve args)'
const manifest = `# MANIFEST: ${path.basename(path.resolve(OUT))}

- recorded: ${kit.recorded}
- bloomery-serve: ${kit.bloomery.bin}
  - sha256 ${kit.bloomery.sha256}
  - version line: ${kit.bloomery.version || '(none printed)'}
  - serve args: ${meta.serve_args} (serving defaults: no --ctx-size, no levers)
- source: ${kit.manifest_src || '(not given: set MANIFEST_SRC)'}
- model path: ${modelArg}
- harness: ${kit.harness.version}, sha256 ${kit.harness.sha256}
- three.js: ${verLine}
\`\`\`
${sums}
\`\`\`
- card: ${kit.card}; host: ${kit.host}
- task: ${kit.settings.task ?? 'voxel'}; prompt as sent: prompt.txt (${kit.prompt.length} characters, sha256 ${kit.prompt_parts?.sent_sha256 ?? '(none)'})
  - base: prompt-base.txt, sha256 ${kit.prompt_parts?.base_sha256 ?? '(none)'}${fs.existsSync(path.join(OUT, 'worldbench-pin.txt')) ? ` (the published WorldBench prompts/prompt.md, verbatim; ${fs.readFileSync(path.join(OUT, 'worldbench-pin.txt'), 'utf8').trim().split('\n').join(', ')}; worldbench.sha256 lists the pinned files)` : ''}
${kit.prompt_parts?.add_sha256 ? `  - ADDITION of this run, appended after one blank line, not part of the published prompt (prompt-add.txt, sha256 ${kit.prompt_parts.add_sha256}):\n    > ${fs.readFileSync(path.join(OUT, 'prompt-add.txt'), 'utf8').trim()}\n` : ''}${wbCheck ? `- WorldBench repo checks (key-free; the repo's Gemini judge and capture were not run, no key): check_input_ready ${wbCheck.repo_checks?.check_input_ready?.passed ? 'passed' : 'FAILED'} (${wbCheck.repo_checks?.check_input_ready?.reason}); lint_world_html ${wbCheck.repo_checks?.lint_world_html ? `${wbCheck.repo_checks.lint_world_html.findings.length} finding(s)` : 'not run'}; ${wbCheck.file ? `${pageFile} ${wbCheck.file.bytes} bytes, ${wbCheck.file.lines} lines` : 'no page'}; first write of ${pageFile}: ${wbCheck.first_write ? `request ${wbCheck.first_write.request} (${wbCheck.first_write.tool}) at ${wbCheck.first_write.seconds_after_task_start} s of the task` : 'none seen'}\n` : ''}
- page: ${kit.settings.page} CSS px, deviceScaleFactor 1; shot: ${kit.settings.shot}
- result: tongs exit ${result?.exit ?? 'none'}, stop ${result?.stop ?? 'none'}, turns ${result?.turns ?? 'none'}, tool calls ${result?.tool_calls ?? 'none'}; ${ok.length} requests, wall ${wall.toFixed(1)} s
- files: film.json, page.png, loop/f_000..f_${String(Math.max(0, loop.length - 1)).padStart(3, '0')}.png (${kit.loop.fps} fps), transcript.jsonl (tongs --json events), mistral5/ (work/ the task folder, serve.out/.err, task-proxy/ every request and answer, state/ tongs' session journal, record.log at the top)
`
fs.writeFileSync(path.join(OUT, 'MANIFEST.md'), manifest)

const fx = (x, d = 1) => (x === null || x === undefined || !Number.isFinite(x) ? '-' : x.toFixed(d))
console.log(`mistral5: ${run.requests} requests (${run.requests_failed} failed), in ${run.tokens_in} (cached ${run.tokens_cached}, ${fx(run.cached_pct)} %), out ${run.tokens_out}, wall ${wall.toFixed(1)} s, tongs rc ${run.tongs_rc}${run.capped ? ' (capped)' : ''}, exit ${result?.exit ?? '-'}, turns ${result?.turns ?? '-'}, tool calls ${run.tool_calls}, shot ${run.shot_calls}`)
console.log(`  first token: turn 1 ${run.first_request?.ttft_ms ?? '-'} ms; later median ${fx(run.later_ttft_ms.median, 0)} ms (min ${fx(run.later_ttft_ms.min, 0)}, max ${fx(run.later_ttft_ms.max, 0)}); decode ${fx(run.decode_tok_s.median)} tok/s median (min ${fx(run.decode_tok_s.min)}, max ${fx(run.decode_tok_s.max)})`)
console.log(`  page: ${pageCheck ? `painted ${pageCheck.painted_pct} %, ${pageCheck.distinct} colours` : 'unread'}; loop: ${loopCheck ? `${loopCheck.frames} frames, ${loopCheck.unique_frames} unique, first vs last ${loopCheck.first_vs_last_changed_pct} % changed` : 'red or missing'}`)
if (wbCheck) console.log(`  worldbench: check_input_ready ${wbCheck.repo_checks?.check_input_ready?.passed ? 'passed' : 'FAILED'}, lint ${wbCheck.repo_checks?.lint_world_html ? wbCheck.repo_checks.lint_world_html.findings.length + ' finding(s)' : 'not run'}, ${wbCheck.file ? wbCheck.file.bytes + ' bytes' : 'no page'}, first write ${wbCheck.first_write ? 'request ' + wbCheck.first_write.request + ' at ' + wbCheck.first_write.seconds_after_task_start + ' s' : 'none'}`)
console.log(`film.json: ${path.join(OUT, 'film.json')}${bad.length ? ` (REFUSED: ${bad.length} finding(s) above)` : ''}`)
