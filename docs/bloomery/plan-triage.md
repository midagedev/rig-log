# bloomery — 트리아지(열린 항목)

여기는 **아직 할 일만** 있다. 2026-09-25 새벽에 다시 썼다 — 그 전 판(라운드 보고 절 스무 개와 09-23 GPU 선 목록의 원문, 155 KB)은 [`plan-ledger.md`](plan-ledger.md) 「plan-triage.md 2026-09-25 이전 판」에 원문 그대로 있고, 항목의 근거·수치·기제가 필요하면 거기서 찾는다. 항목은 받을 라운드별로 한 줄씩이고 크기는 XS·S·M·L이다. 착륙한 줄은 지운다(원문은 장부, 결과는 커밋 메시지와 rig-log). 수치는 `[유도]`가 아니면 실측이다.

## Release 0.3.14 — headline undecided (lead, 2026-11-09; the user: "다음 릴리즈 피쳐로 뭘 할지 고민되네")

The rule a headline meets: a visible gain in one line, on others' machines too (portable by default: the device picks
k, precision and on/off), with its numbers from the release sitting. Decision point: the two c_v readings below.

| Candidate | User-visible gain | State | What is left | Risk |
|---|---|---|---|---|
| **DSpine block drafter** (Qwen3.8-27B dense; CUDA and Metal) | decode ×τ/(c_v+c_d): τ(8) prose 2.65, code 4.04, gsm8k 5.11 (block 16: 2.71 / 4.45 / 6.17) [offline sim, our Q4_K_M taps, 20 prompts × 512, greedy]; at c_v(8) = 1.0–1.3 (the card's prediction) prose ≈ ×2, code ≈ ×3 [유도] | branch `dspine`: taps, the simulator (any machine), exact-k, Q8_0 drafter (τ within 0.5 %, so ship Q8_0), the seeded width chooser (#1151's incumbent rule), `bench_verify_rows`, `metal_verify_time` | c_v(k) on a card and on the second Mac (today); R1 reader + pairing check; R2–R7 (engine path, chooser wiring, serve) | c_v(8) > 1.5 drops the gain to ×1.5–2 [유도]; the chooser turns it off where it loses |
| **256k context by default** (floor + spill) | every main family serves 262,144 positions with ctx unset | ctxfloor R3 on main; kvhost (`BLOOMERY_KV_HOST`) and GLM-5.3's 262,144 oracle positions landing now (train1109 + kvhost2) | one A6000 sitting (off / floor+spill / all × depths 6, 4096, 65536, 262144), then the default flip for selecting-attention families | small; GLM-5.3's 16,384-a-slot cap and the K3.1 prompt rate are the off cells to state |
| **LoRA by merge at quantization** | run a fine-tuned variant: `bloomery-quantize --lora` adds (α/r)·B·A to the bf16 weights before quantizing | none (no adapter support; the tree's `q_lora`/`kv_lora` are MLA ranks) | one round: read PEFT safetensors, merge per named tensor, a gate against a reference merge | small; one file per adapter, no hot swap |
| LoRA at run time | hot swap, per-request adapters (llama-server's `/lora-adapters`) | no common projection owner: each family body calls its gemv | a common projection owner first, then A·x batched per shared input and B·(A·x) folded into the gemv epilogue (bytes +~2 % at r = 16, d = 5120 [유도]; the launch count is the cost) | large; later, on demand |
| K3.1 speed | 1T-class decode (0.3.13: bp 3.0 tok/s, with the Spark node 4.0 at D = 512) | what 0.3.13 scoped is in (DSA past top-k, prompt passes, pass arena); the 11-07 levers are not: the step is serial page-fault latency (305 ms, the drive at 1.46 of 6.4 GB/s) | the pick prefetch after the router (fadvise / explicit reads), k31mirror (WIP branch), residency + xstream on K3.1 (its body refuses residency today), lookup drafts with a k-row verify, the node-side paged tier (~8 tok/s alone [유도]) | each gain predicted, none measured; box- and Spark-bound |

Riding regardless (not headlines): no model path in the tree (nopaths train), the imatrix collector and safetensors
input of `bloomery-quantize`, `just sweep`.

Lead's recommendation: DSpine as the headline with 256k-by-default beside it; if c_v(8) reads above 1.5, swap them and
move DSpine to the release after. The c_v rows go here when they land.

c_v readings (`metal_verify_time`, branch `dspine` ac4e962d6, the second Mac, 2026-11-09):

| Device | Model | depth | c_v(2) | c_v(4) | c_v(8) | c_v(16) pass / chain | step ms (k = 1) |
|---|---|---|---|---|---|---|---|
| Apple M1 Pro, macOS 27.0.1 | Qwen3.8-27B-4bit (MLX) | 6 | 1.350 | 2.701 | 5.409 | 9.079 / 10.840 | 91.046 |
| Apple M1 Pro, macOS 27.0.1 | Qwen3.8-27B-4bit (MLX) | 1024 | 1.337 | 2.670 | 5.333 | 8.894 / 10.714 | 93.842 |
| Apple M1 Pro, macOS 27.0.1 | Qwen3.8-27B-4bit (MLX) | 4096 | 1.355 | 2.703 | 5.445 | 9.107 / 10.997 | 94.403 |

Medians of 5; k ≤ 8 is `via=chain` (k/2 verifies of 2 rows: Metal has no wider verify), k = 16 also one GEMM pass.
Read: on the M1 Pro the verify is compute-bound, each 2-row verify costing 1.35 steps, so DSpine loses there: prose
τ(8)/c_v(8) = 2.65 / 5.33 ≈ ×0.50, code 4.04 / 5.33 ≈ ×0.76, before the draft's own cost [유도]. On this device the
device-picks rule turns DSpine off. The headline still waits on the CUDA reading (`bench_verify_rows` on the A6000,
after the kcover box batch); a Metal win needs a wide verify kernel first, which is a separate round.

CUDA reading (`bench_verify_rows`, the A6000 under the lease, `/models/Qwen3.8-27B/Qwen3.8-27B-Q4_K_M.gguf`, branch
`dspine` card outcome 19dca8ee1, medians of 5, spread ≤ 0.61 %):

| depth | step ms | c_v(2) | c_v(4) | c_v(8) captured pass | c_v(9) wide | c_v(16) wide |
|---|---|---|---|---|---|---|
| 6 | 27.564 | 1.6627 | 2.9974 | 5.6750 | 1.8279 | 1.8367 |
| 1024 | 27.813 | 1.6617 | 2.9915 | 5.6707 | 1.8493 | 1.8560 |
| 4096 | 28.205 | 1.6702 | 3.0106 | 5.7106 | 1.9116 | 1.9121 |

Read: the captured pass (k ≤ 8) is out of its 1.0–1.3 band and linear in k (about 0.67 step a row); the wide GEMM arm is
flat at 1.83–1.91 for 9 to 16 rows. With block 16 on the wide arm, decode ×τ(16)/c_v(16) is prose 2.71/1.84 ≈ ×1.47,
code 4.45/1.84 ≈ ×2.42, gsm8k 6.17/1.84 ≈ ×3.35 before the drafter's own cost c_d [유도]. Clock-event mask 0x400 at
five of six witnesses (the card's condition asked 0x0); the ratios are interleaved in one window.

**Decision (lead, 2026-11-09, by the rule above):** c_v(8) reads above 1.5 on both devices, so **256k context by
default is the 0.3.14 headline** (its A6000 sitting next) and DSpine moves to the release after. DSpine's next rounds,
in order: (1) read which of Body35's `enqueue_rows` launches repeat per row and make the k ≤ 8 pass read the weights
once (target c_v(8) ≤ 1.3); (2) the drafter's own cost c_d on the A6000; (3) the engine's block-16 path on the wide
arm. Metal needs a wide verify kernel before any of it pays there.

## Open: one common owner for the batched prompt pass (the user, 2026-12-18: "배치 프롬프트는 모델마다 다 각자 구현해야 되니? 하나로 못 써?"; after 0.4.9)

The parts are common already (`sched::walk` + `LayerProgram`, the prompt unit plan, `BatchLeg`, `PromptStream`,
`PromptTiming`); the call driver around them is written ~20 times (~7,600 lines [derived], near-copies: nemotron_h and
nemotron_h_moe `prefill_with`, ernie55 `feed` and hy4 `placed_call`). Overlap (group >= 2) is missing in 7 families and
prompt streaming in 8, by porting gaps. Design: a common `PassCall` (frame, unit/checkpoint ranges, fault read) and a
`PassBody` hook beside `LayerProgram` with a `RoutedUnit` trait; bit-equal refactor first (0 ms predicted), then spreading
overlap/streaming per family by A/B (MiniMax admit was -13.2 % at pp512, `docs/perf-tried.md`). Net about -900 to -1,400
lines; a new model writes 60-150 lines of prompt pass. Survey: `~/.cache/bloomery/specs/passwalk/report.md`. The user put
it after the release that day ("공통화는 투두로 남기고 오늘 릴리즈 목표로 일단 가자").

## Open: 0.4.6 was re-released on 2026-12-09 — pointers (lead, 2026-12-09)

The first 0.4.6 Linux and GB10 archives could not load Qwen4's draft head from a split requant file. The owner of each
item is its GitHub issue; this section only points.

- **#1309** (closed by #1314, ed1b2c8f3): the load defect. The tag `v0.4.6` moved to abc85f3b6 and the three Linux
  archives were replaced; the macOS archive and the dmg are the first build's files. **Windows zips and the desktop
  `setup.exe` are still the first build** — rebuild when the box is free.
- **#1310**: a streamed repeat of a non-streamed tools request re-read 38 of 196 tokens (an observation, the missing
  pairs are not run yet).
- **#1311**: what a client that manages its own cache cannot learn over HTTP.
- **#1312**: main's reds on the tag's tree.
- **#1313**: follow-ups after #1309 (a fixture tier for the split requant path among them).

## Open: 0.4.6 — the cache as an asset, and the gaps it walks past (the user, 2026-12-07; lead)

The user's picture: a long prompt (text and example images) prefilled once, saved under a name, forked cheaply, and
used for consistent bulk translation or image classification, "lora가 필요 없게"; editing a cache is out ("편집은 오바"),
fork must be easy; and "오늘 작동이 문제는 아니야, 이런거 하면서 채워야 되는 것들다 채워야해.. 캐시 관련해서 미비한 지점들,
로컬엔진으로서 미흡한것들": every gap found on the way gets a fix round, not a "not supported" note.

Landed on main (6e3490cbc): one owner for the cache options (`serve::cachepolicy`), `--cache-ram`, `--cache-ttl`,
`--kv-floor`, `--checkpoint-budget` on every seat, the TTL working; `--kv-giveback` still refused by name.

State on 2026-12-07 evening (main 701a1c5d6). Landed since: the support table's cache columns and the readable page
`docs/support.md` (21 owners, 24 rows; 211 attached, 140 na, 153 missing); `GET /cache`, `POST /cache/clear`, names
and pins (K2, with its first review's fixes); choice scores (F2); the item ladder's runner and its two cards (F3a,
B0); the cache file container with two reviews' fixes (K1; nothing calls it yet). Running: K3 save/load, the second
K2 fix (a regression its first fix put on main: on a turn engine a request admitted to a slot whose sequence was due
can be served from the expired sequence; not in a release), A1 below, give1's pair sitting, the samplers (R-G5, with
R-G2's known-field refusals, in review), a common two-slot clause for every serve gate, a GLM repeat-run
investigation, a fix for the lease window below. Next: F1 fork (spec written), K4 flags, the multi-slot attaches.

State on 2026-12-08 morning (main 92092f42b). Landed as one stack, checked once on the box at its tip (`gate-serve`,
the gpu and gates lib tests, `gate-ds41-bind`, `gate-gpu-swap`, the fixture serve gates of Inkling 2, GLM, DeepSeek,
MiMo, EXAONE, Mistral Large 4 and qwen38's plain arm, the card self-tests at 1,174 tests and 0 failed) and on the Mac
(1,752 tests, cross-lint at the ratchet): the one-card cleanup (the serve gates of four families run on a one-card
box), the give-back's review fixes (a failed give-back leaves the model at position 0; `gave_back` is read off the
seat), and the cache files (K3: `POST /cache/save`, `/cache/load`, `GET /cache/files`, `POST /cache/files/delete` on
three seats, with its review's fixes).
- Cache files, real file (Qwen4-35B-A3B through `--model qwen38`, ctx 32768, side readings, no lease): 8,192 ids
  saved, the server restarted, loaded, `cache_n` 8192; the file is 432 MB; a save holds the engine thread 36–48 ms.
  Not done, named in the docs: the planes seats decode a loaded state on the engine thread (Mistral Large 4, 44 MB:
  42 ms), and `loadable` checks the container only, not the engine header.
- Left to the real tier by the cleanup, not run this time: DeepSeek's `completion_ids_are_generate_ds41` (the fixture's
  near ties part the server and the CLI on one 5090); ten MiMo clauses fed by a reference set dumped from a moved
  file are deferred by name until a re-dump.
- The qwen38 drafted-arm red is the lead's own commit 0332c134d (2026-12-05, in 0.4.5): by A/B, reverting its
  `body38.rs` hunk turns the fixture arms and the real drafted arm green. Round q38arm (opus) reads: a single drafted
  request's ids did not change; a request continued after a drafted answer runs its short call on the prompt-walk arm,
  so its bits depend on where the last draft window stopped. It fixes the engine (a call stays on the prompt-walk arm
  only when the row before it is one), not the gate.
- In flight: the fork join (fork and the `cache` request field over the landed snapshot-skip rule and the cache
  files; a saved entry keeps its name, pin and parent), the Mac server's prompt cache (metalcache: the Mac rows have
  no prompt cache, slot files or cache files today), q38arm.
- Rule kept from the night: a measurement spec that holds the card names its longest hold (a probe held the gate
  lock about 14 minutes at a time, twice back to back, and four gates queued up to 28 minutes).

Later on 2026-12-08 (main 229b41a83).
- The second give-back pair (one leased pair, n = 1, `docs/cards/cache046-giveback-pair2.card` in the bloomery repo):
  a fresh Inkling 2 Small server's second 512-token request is about 9.5 % faster than its first (42.207 against
  38.520 tok/s), in both arms. `reset` puts the machine back in the fresh load's state, so the first request after it
  is the slow first one again (3.58 % under `off` there) and the next is back at the warm rate; `off` stays 4.7 % and
  7.3 % under the warm rate after a long request. The first pair's unexplained gap was this. The default stays `off`
  until a three-arm pair (off, reset, a partial relay). Round givewarm reads why a fresh layout's first request is slow
  (the residency's adaptation is the candidate) and what a warm start would take: every user's first request pays it.
- Committed on branches, in review: the fork join (`POST /cache/fork`, the `cache` request field, forks in cache files
  at container version 2) and the Mac Inkling 2 server's prompt cache, slot files and cache files (a sequence's byte
  form on Metal; restore of 224 MB read 29.8 ms against 24.7 s of prefill on the fixture, side readings on the second
  Mac). The other Mac families have no byte form yet and refuse the flags by name.
- A main red found on the way: the Metal Inkling 2 row's `k_pass_pin` reads 1.462e-2 against its 0.014 band on an
  untouched tree. Round kpasspin bisects it.

Evening of 2026-12-08 (main 3a0ee6d63).
- On main: the fork (`POST /cache/fork`, forks in cache files, its review's eleven findings) and the Mac Inkling 2
  server's prompt cache, slot files and cache files with their review's fixes. The Metal `k_pass_pin` red is closed
  (its band is 0.018 against the pin, measured on two GPU generations).
- The slow first request, three probes, all by counts with no lease, Inkling 2 Small on the RTX 5090. A rank made from
  other content does not warm a fresh server (host picks a step 158.47 to 146.73, the warm state 133.76; shuffled
  ranks read 150.73 and 162.84). Damping the swap rule loses: flips are the layout's learning (the rule off reads
  186.91 against 154.59; no arm reached the kill line of 146.59). A flip costs about 130 us of step wall, 2 to 4 % of
  a step at the default rule; a cross-life regression that read 461 us was a path artifact (lives generate different
  text). Staging flips only while the step's window is open would gain about 1 %: a card is drafted, not run. The
  rule and the seed stay; the probes and three probe levers are on branch `givewarm`, not landed. The give-back
  default stays `off`.
- In rounds: every Mac family gets the prompt cache (the default session's byte form passes `k_cache` on eight gate
  rows; the Qwen4 row runs on a synthetic four-layer file), with the draft resuming after a restore; the Qwen3.8
  continuation rule (an independent review found the first fix closed only continuations under nine new ids); the
  retirement settle that turned `gate-gpu-lib` red twice under a parallel pass.

Midday of 2026-12-08 (engine main 0a1db9f1b). Landed: the retirement settle fix (`gate-gpu-lib`'s flake: a wait
for cuda-core's one retirement thread from the parallel test pass read 8.0 to 14.2 s against a 10 s bound, 0.1 s in
the serial pass; the waiters are `hw_held_` tests now, the Inkling 2 give-back's settle is gone, the product's
frees-gate bound stays its own 10 s and says a wait over 1 s on stderr). On branches, each waiting for what its line
says:
- `metalmerge` (2d6bd6404): the Mac prompt cache on every family + a draft's side in a sequence's state, so the
  cache and `--draft` run together at the default budget. Mac checks green (2,376 tests); the second Mac's rows
  green; the Qwen4 synthetic row's seed settled by measurement (a float tie, gap 7.5e-5 against rows 1.9e-3 apart;
  the gate asserts 8 times the measured distance). Waits for: the draft delta's review, the box's CUDA serve gates.
  Owed after landing: a real Qwen3.8-27B + sidecar run (the fixture MTP accepts 0 of 15, so a restored MTP side is
  not told from a rejected one), the real Qwen4 row, 8k/32k state probes.
- `q38arm`: "an answer leaves no row behind it" (a continued Qwen3.8 request read other bits after a drafted
  answer). Its review: the tail-step rule sat in the common pump for every drafting seat (up to 31 steps on the
  Inkling 2 recall window [derived]) and reddened `gate-serve`; round q38fix makes it a seat's declaration.
  **Known gap kept by name**: an answer ended by a stop string, a loop guard, an error or a disconnect still leaves
  window rows (self-healing recompute, not wrong bits); the fix is consume-then-commit in the pump, its own round.
- `recfit`: `bloomery.recommend/2` (`pick` = runs in the room free now, `machine_pick` = fits the empty machine,
  `need`/`room`/`short`, a start refusal with `ctx_fits`). The lead's Mac read: Qwen3.8-27B fits the machine and is
  6.9 GB short now; four models were `disk-short` (the disk was at 15 GB). Open: the qwen3 seat's whole-card loads
  say no `need` yet; a model that only lacks disk has no `machine_pick`.
- The Mac ladder (round macladder, second Mac smokes, no speed): Qwen3.5-4B (room 5.56 GB), Qwen2.5-Coder-7B
  (6.70), Qwen3.5-9B 4-bit (7.96) and 8-bit (12.44) run; none has a gate row ("no registered instance holds this
  shape"), so they are RUNS until a round adds one. Kestrel-4B-Coder opens with six ignored config keys. The CUDA
  catalog has the same hole: one verified row under 16 GB (Nemotron-3-Nano-4B).
- Desktop (local repo): `welcome-fit` 65631d0 (cards by `machine_pick`, the short-memory prompt, `room.json`; two
  vision verdicts) waits for the engine contract's final shape; the driver chain is at `desk-wire` 7529e35 (dialogs,
  `pc_menu`, the save route, `written()`, the overlay cursor wired; 1,488 tests; nothing shown on a screen, the
  save route LIVE-UNPROVEN) with its second review running.
- Machines: the second Mac's work volume is at its 350 GB quota (8 GB free after removing five stale track
  directories); four GGUF files there (80 GB) are the inputs of the unverified Mac variants.

Evening of 2026-12-08 (engine main 85d1a3c19). Landed:
- **A JSON reply starts where a no-thinking answer starts** (3 commits, pushed direct). On Inkling 2 a
  `response_format` request ended its prompt with no answer-block opener, so the document was forced before the
  model opened a block. Box (RTX 5090, Inkling 2 Mini UD-Q4_K_XL, 200 items of 10-class 20 Newsgroups): schema
  replies 77.0 % (thinking off) and 64.0 % (default) before, 82.5 % and 82.5 % after; a free answer 82.0 %. The
  same class on think-span templates (the template's own empty-think spelling): Qwen4-35B-A3B 86.0 % vs 84.5 %,
  no measured gap on that file; qwen3 and mimo templates have no file on the box, so they rest on tests. A string
  that spells a control token now comes back as written (it came back changed in a 200). Review round: no blocker.
- **Jump versus step is not a defect.** A schema jump's row equals the full prompt pass's last row; prompt-pass
  rows differ from step rows by a median 0.5-0.9 logit on a 10-way decision (picks differ 3 of 60), deterministic.
- **The recommend contract `bloomery.recommend/2`** (9335604be): `need`, `room`, `short` each nullable, disk short
  named with bytes still to fetch, exit 82.
- **Mac ladder rows** (branch, not pushed): Qwen3.5 4B and 9B (4- and 8-bit), Kestrel 4B Coder, Qwen2.5-Coder 7B,
  each with a gate row green on the second Mac. Open: restore clauses red on the Qwen3 row on main too ("the save
  says 160 positions; the sequence holds 159"), skipped on two rows; the 9B 4-bit row picks end-of-text after a
  restore beside a lookup draft (cause not found); a round narrows both.
- **A Mac probe for the desktop app's sort scene** (Inkling 2 Mini MLX 4-bit, one M4 Pro 48 GB; side readings on a
  loaded Mac, not a sitting): a kept context answers an item in a median 1.09 s against 18.7 s cold; 165/200
  (82.5 %) on the same 200 items; a named cache forked from the messages serves fully after a restart, a slot saved
  after an answer does not (`cache_n` 0), and a slot fork is refused 409 on this seat.

Incident: a mutant gate run on the second Mac (`gate_metal_qwen35moe_e2e --row qwen35d4 --mutant
dense_weight_half`) panicked its kernel (IOGPUFamily data abort, ~19:44) and took a shared machine's other jobs
down. No mutant device run on a Mac from now on; a mutant is shown red only where a host test holds it.

Open from the evening: a request that carries `tools` reasons even with thinking off; `docs/serving.md` describes a
slot fork the Mac seat always refuses; the Mac backend has rows for 3 of 20 model families and its support cells
overstate draft support on the MoE rows (survey: `specs/macgap/out/survey.md`).

Afternoon of 2026-12-08 (engine main 348a0cba4). Landed:
- **The Qwen3.8 continuation rule** (PR #1287, 6 commits): a continued request reads the same bits whether MTP drafted
  the answer or not, for an answer ended by `max_tokens` or an end-of-generation id. `Engine::steps_answer_tail` (the
  Qwen3.8 seat only): a window starts only while the ids left are at least its rows. Box (RTX 5090): `gate-gpu-lib`
  648 + 28, `gate-gpu-qwen38-serve` on the fixture and the real tier (three arms each), `gate-serve`,
  `gate-gpu-gates-lib`. One clause re-pinned with its derivation (`DRAFTED_SAMPLED_SHORT` 8 -> 24: under the tail
  rule a request of 8 ids drafts one window, and the shared pass hung on which prompt ended first; red on the real
  tier at 8). Still open: an answer ended by a `stop` string, the loop guard, an error or a closed connection can
  leave a drafted window's rows (the consume-then-commit round); the tail steps' cost is not measured.
- **The Mac cache beside a draft** (branch `metalmerge`, pushed direct): prompt cache, slot files and cache files on
  every Mac row with a draft on; `Engine::reads_saved` and `Slot::restore_checked` (header, length and draft side
  checked before the engine is touched); `/slots` and `timings` say `draft: "off"` with its reason, `/cache/files`
  says each file's draft side. Second Mac: the default row whole, the Qwen3.8 MTP row, six rows' `k_cache`, the
  lookup clause, Inkling 2's three clauses, all pass on the merged tree; the Qwen3.8 non-MTP row was not run (its
  fixture is not on that Mac). A real 27B file with its MTP sidecar: after a cache hit, a `/cache/load` in a new
  process and a slot restore in a new process, `cache_n` 703 of 708 and the same picks as the cold run. Open from
  it: the MTP engine's delta ring differs from a plain run after 64 ids while every other region is equal (cause
  not found; the gate excepts the ring); `STAMP_WAIT` of 1 s ends the server under load; the audit of the unretained
  command buffers found the server path safe and six places outside it (`specs/cache046/unretained/out/findings.md`).
- **PR review runs by itself again.** GitHub blocks `pull_request_target` on public repositories by default since
  2026-12-02, so `labels.yml` had ended `startup_failure` since 12-03; an Actions policy now allows it for
  `labels.yml` and `review.yml`, and `review.yml` triggers on a ready pull request again. A workflow that needs the
  event must be added to that policy.

Main reds seen and not ours: `crates/model-hf/tests/ergo_quantize.rs`
`a_folder_whose_shards_are_still_arriving_is_planned_from_its_config` fails on main since #1293 (two runs, on the
Mac); `gate-gpu-gates-lib`'s `models_picked_side_by_side_decide_what_one_at_a_time_decides` failed once with
`Text file busy` (it writes a fake `curl` and runs it) and passed on the rerun.

Desktop, the same afternoon (main 34c84f7, local): the welcome's two verdicts (memory and disk apart, a size not
given said in words, the failed start offering the card's way out; four vision rounds, the last all SHIP); the
answer-language menu taking the mouse in WebKit; the session record (schema 5: the fold mark with its context, token
counts a reply, a job's prompt and tool-result text bounded at 480,000 characters, `prefix_key`, the reopen verdict;
one independent review, eight findings fixed). Running: the engine client for kept state (`sessr2`), the
recommendation contract's final shape on the engine side (`recfit2`).

The hero the next film is built around (the user, 2026-12-08: "스키마 점프로 꽤 쌓인 컨텍스트를 활용해서 이미지나 문서를
분류하는 작업"): a conversation teaches a taxonomy, its state is kept, and hundreds of items are sorted against it, each
paying for its own rows and a schema-fixed answer; the session with its cache is reopened from a list. Probe
`specs/deskharness/sortprobe`: on the 13-layer gate cut of Inkling 2 Mini (a loaded M1 Pro, side readings) a kept
8,140-token context made an item of about 415 ids 1.63 s at the median against 27.4 s cold, and the jump arm was
0.227 s an item faster than the step arm with 15 of 15 answers equal. The full model did not fit that Mac beside
another account's work; accuracy and the real seconds are measured on the lead's Mac the same evening.

Desktop, evening of 2026-12-08. `pc_do` (several steps in one tool call) is committed on `desk-m7` (1,267 tests);
round M2 (the read-only Mac driver with a read budget) runs. The live probe ran on the lead's Mac
(`~/.cache/bloomery/specs/deskharness/macdriver/out/sitting-results.md`): accessibility actions work in the
background; keys posted to a process reach a background window, pixel clicks and the wheel do not; TextEdit's Save is
disabled in the background by every public path tried; a Finder list window read whole is 4,594 nodes and 3.3 to
4.6 s; an untitled TextEdit document becomes an iCloud file without a Save. Not settled: posting with the
Accessibility grant alone, an Electron app with content.

The desktop app's harness, 2026-12-08. The user answered the four open questions with the lead's recommendations:
the hero video is Mac-first (rewind from any step, resume after quit), a macOS computer-use driver gets built (a
design round first), MCP stays cut for now with skills, schedules and cross-session memory. Tier 0 is on the desktop
main (4cd207e) after its vision verdict (three axes SHIP; a 140-character reason line was three lines, now a step's
size and two); it is not measured on a real engine yet and does not ship in a desktop release before that. On branches
above it (not on main until a Windows build): the reliability floor with its vision fix (an absent cell one ink step
above a failed one), and the driver's round M0 (`windesk` is `desk`; the facts that were Windows ids in neutral code
come from the driver; 1,176 tests); round M1 (the pure Mac decisions) is running. The
decisive probe (`~/.cache/bloomery/specs/deskharness/probe/`, frozen release pages, the box's server, side
readings):
- Confidence marks are dropped: 6 of 254 of the model's own cells were wrong (2.4 %), and the choice-score signal read
  AUROC 0.53 on them (0.76 on injected wrong values, 0.93 on directly found cells, 0.57 on counted ones). The decision
  line asked for 30 natural wrong cells; at this rate that is 1,200 to 10,000 cells [derived].
- A row whose fact is not on the page runs to the turn cap with no cell: 46 of 300 rows. A "not on the page" close
  joins the reliability floor (round deskfloor, with a loop guard, read-after-write and snippets that cut no token).
- Opening the next row's page early saves 5.8–6.6 s of a 12-row job (17–18 %) [derived] and the next address is
  predictable in 12 of 22 jobs: at the kill line's edge. The fixed waits of a navigate (two constants, 220 ms and 200 ms) come first.
- The largest job read 92.1 % of its prompt tokens as re-read prefix (964,708 of 1,046,945 over 23 turns): the
  prompt cache is the app's speed, and the Mac server has none yet.


State on 2026-12-07 night (main c64b93eff). Landed since the evening line, each with its round's gates and an
independent review unless said: the second K2 fix and a cross-origin gate on the cache-changing routes and
`/shutdown`; the choice scores' follow-ups; the lease/gate window fix (below); the samplers (typical_p, mirostat, DRY,
XTC, top_n_sigma, dynatemp, sampler order) with R-G2's known-field refusals; one common two-slot clause for eight
serve gates (`slots_together_as_alone`); the GLM repeat fix (the GLM resolver alone lacked "no host expert in the
plan → residency off": a load with every expert on the card ran the adaptive residency and a repeated greedy request
differed; e2e clause `(rr)`); `--kv-giveback off|reset` on the Inkling 2 seat with the support cell and `gave_back`
on a clear; the snapshot-skip rule (A1) with its review's fixes, on by default. A lint red the clause commit put on
main (`just mac-lint`, a redundant clone and a type-complexity warning; the lead re-ran only the box gates before
that merge) was fixed in 9b513b57c: a branch that touches a device crate gets the lead's own `mac-lint` before the merge.
- The give-back pair (one pair, n = 1; one RTX 5090 at 600 W, Inkling-2-Small-UD-Q2_K_XL, ctx 98304, under the
  lease, card `docs/cards/cache046-giveback-pair.card`): after a 98,000-token request the 512-token request ran at
  38.534 tok/s with `reset` and 40.189 with `off` (−4.12 %; `off` was 4.22 % over its own first request, which the
  card predicted 1.4 to 2.4 % under: not explained); a second long request took 573.65 s against 575.21 s (−0.27 %).
  The reset took 1,721.6 ms where the card derived 107 ms: one later reset read by phases (a side reading, no lease)
  was 1,677.1 ms = unmap 87.9 + fill 71.0 + send-back 300.9 (1,806 experts) + copy issue 31.7 + copy drain 1,183.8
  (1,998 copies, 21.5 GB): the reset relays the whole machine to the plan's placement, not only the 192 restored
  slots. The default stays `off`. Next: a pair with two short requests before and after the long one (runner option
  and card in round givefix), then the partial relay (copy back only the restored slots, 0.28–0.34 s [derived]),
  which gives up the gate's "bit equal to a fresh load" clause.
- A1's rule after review: skip only when the wait avoided exceeds 1.1 × the re-read it risks, each term measured on
  the slot; never on a tail with an image, a handed-over state or an offered snapshot. Real file, functional (30
  items over an 8,192-row prefix, Qwen4-35B-A3B): 30 of 30 answers equal on and off. The leased A/B
  (`docs/cards/cache046-sealskip.card`) has not run; its 9k cell sits near the margin (ratio 1.19 [derived]).
- In review or fix: K3 cache files (review FIX-FIRST: the three writing routes lacked the cross-origin gate main
  gained after K3's base, and one committed gate asserted the old "503 during a load"; fix round k3fix), F1 fork,
  givefix (a failed give-back leaves the model half reset; `gave_back` can over-report), onecard (serve gates and
  script self-tests that cannot run on a one-card box; the item ladder's runner takes its own lease).
- Seen red by three rounds on three trees and not yet checked on main: `gate-gpu-qwen38-serve`'s drafted arm
  (`drafted_ids_are_its_steps`, `continued_after_windows_drafts_the_plain_ids`, a near tie on the fixture); onecard
  runs it on main.
- GLM-5.3-Flash on its real file with residency on: one token's logprob at position 38 moved from −0.77 to −1.62
  between repeats of one request, more than rounding explains; a reading round on the card path against the host
  path is owed (the residency gate compares bytes only).

The desktop app's harness (the user, 2026-12-07: "기왕 이렇게 된거 데스크톱앱의 하네스 기능도 대폭 개선하자"). An
audit of the app's assistant against the engine and a field survey are in `~/.cache/bloomery/specs/deskharness/`.
The app calls five routes and none of the cache, scores, schema or slot features; the hero model (Inkling 2 Mini) has
no prompt cache, slot files or parallel slots on either backend, which is the engine prerequisite for every
cache-backed feature in the app. Tier 0 (a context fold at 70 % of the served context, the answer language on job
turns but not on a table row's run, one line of the model's reasoning per step, a cell's source, a job answer's
length) is on the desktop branch `harness-t0` with its review's fixes; nothing in it is measured on a real engine
yet (the app's real-engine harness runs on the box's Windows side). Launch candidates, each behind one number a
probe round is measuring: rewind from any step and resume after a quit (fork and cache files plus the Inkling
attach), opening the next row's page while the model writes, confidence marks from choice scores, parallel row
workers (5090 only). Not decided by the user yet: the hero video's machine, a Mac computer-use driver, MCP.

The item ladder (F3a and B0; one RTX 5090 at 600 W, Qwen4-35B-A3B UD-Q4_K_XL, under the lease, cards
`docs/cards/cache046-itemladder.card` and `cache046-segpass.card` in the bloomery repo):
- One 256-row item over a cached prefix is a 49.4 ms prompt call at a 9,221-id prefix, 50.6 ms at 33,797 and 58.3 ms
  at 132,101; with the prompt cache on, the next request then waits for the previous one's end-of-request snapshot:
  59.5, 102.6 and 193.4 ms. So items/s with the cache on against `--cache-ram 0`: 8.98 against 19.49, 6.34 against
  18.00, 3.77 against 13.76. The snapshot of a tail nobody will ask for is the largest term of a bulk run.
  → **A1** (running): do not start that snapshot when the tail is short and the entry it would refresh still covers
  the prefix (`BLOOMERY_CACHE_TAIL`, default 512 rows, on by default); its leased A/B follows the landing.
- A prompt call is 27.9 ms fixed + about 107 us a row (rows <= 128), at a 9k prefix: 13 rows 28.9 ms, 2,048 rows
  164.1 ms. At a 131,072-id prefix (prompt cache off): 13 / 256 / 2,048 rows 29.61 / 58.57 / 235.28 ms; the depth adds
  34.6 us a row and 0.36 ms a call. 2,048 rows / 8 = 29.41 ms, x1.99 over one item at a time.
- `--parallel` at 9k: 8.97, 16.06, 17.49 items/s at 1, 4, 8 slots; 0 of 200 answers differ across 1, 4, 8 slots and
  cache off.
- The one-pass path for N items (a segment table in the prompt pass, per-segment state restart, owner = the slots
  machinery so every client gains; design `cache046/bulkdesign/out/proposal.md`): x2 to x2.4 on the qwen38 seat, an
  L-XL kernel change under a bit-identity contract. **Deferred past 0.4.6** (lead; the user may overrule): A1 gives
  more for less, and fork, save/load and the missing prompt caches are closer to the picture.
- A first leased sitting of B0 was spoiled: a peer gate's server was still on the card when the lease was taken (the
  load came up 1.34 GB short and K/V spilled to the host). The runner now refuses a card that holds more than
  256 MiB; the window itself (a gate that passed the guard before the lease starts its binary under it) is being
  closed in `tools/gpu-gate.sh` and `tools/ref/lease.sh`.

Multi-slot (the user, 2026-12-07: "멀티슬롯 지원도 신경 안쓴지 오래됐네"; audit `gap046/slots/out/report.md`):
- `--parallel` is taken by qwen38, qwen3, glm, ds41, mimo2, minimaxm3, mistrallarge4, hy4, flint; refused by name by
  musespark, solar2, nemotron, raon1, ergo, ernie55, kimik3, inkling2, the host seat and Metal. Slots share one pass
  on qwen38 and qwen3 (8 rows) and glm, ds41, mimo2 (2 slots a pass); the others take turns. A missing seat was never
  attached; none is an architecture fact. The serve gates' two-slot clauses had not run green since 11-16.
- Attach order: Inkling 2 (with a prompt cache and slot files, after give1), the qwen3 seat's prompt cache and slot
  files, then raon1, nemotron, ernie55, musespark, solar2 one round each, ergo last; a prompt cache for the hybrid
  seats (hy4, flint, ernie55, kimik3, solar2). Not planned: one pass for the turn seats (the host experts set the
  wall), Metal and host multi-slot, Kimi K3.1.
- Found on the way: on the GLM fixture the same greedy request with `cache_prompt: false` at `--parallel 1` gives a
  first run that differs from the later runs at position 13 (investigation running).

Rounds (specs under `~/.cache/bloomery/specs/{cache046,gap046,localonly}/`):
- give1: the give-back's review fixes (a partial restore left a pool that looked whole; the reset order under poison),
  `--kv-giveback reset` on the Inkling 2 seat, then the long-then-short and long-then-long pair that decides the default.
- K1 container `*.bcache` (name, parent, pinned, ctx equality, the encoder identity for image entries) → K2 `GET /cache`,
  `POST /cache/clear`, names and pins → K3 save/load on ds41, qwen38, mistrallarge4 → K4 flags and the other seats →
  K5 Metal and the desktop app. A failed `--cache-save-on-exit` exits with a named non-zero code.
- F2 choice scores on the chat routes (`scores: true`: p over the options, `mass` = the options' share of the whole
  vocabulary) → F1 fork and the `cache` request field (a prefix mismatch is a named 409, never a silent re-prefill) →
  F4 the residency guard → F3b the bulk client with a journal → F5 a server bulk route only if the box says so.
- F3a the item ladder (under the lease): the cost of one item at a cached prefix of 8k, 32k, 128k; where the fixed
  cost of a short prompt call goes; `--parallel` 1, 4, 8; an A/A of 200 items at `--parallel` 1 and 4.

Gap ledger (census of the code, 22 rows; the fix rounds R-G1..R-G10):
- G1 no prompt cache on 10 CUDA seats, the host seat and Metal (7 seats keep one). G2 the support table has no cache
  columns and a refusal cites a cell that is not there → R-G1 adds `prompt_cache`, `slot_file`, `kv_share`,
  `draft_sampled`, `giveback`, `cut`. G3 seats take `--slot-save-path` and answer 501 at the request. G4 no gate
  measures what a restored state reuses when a request diverges before its end. G5 a slot file's identity holds the
  first shard's path, the card's name and ctx (a moved file or a new card kills every old file). G6 K/V shared across
  slots on qwen38 only. G7 `n` > 1 prefills the same prompt once a choice. G10 drafts are greedy-only on ds41,
  inkling2, mistrallarge4, raon1. G11/G12 two doc sentences say the opposite of the code (images in the prefix cache;
  Metal inkling2 checkpoints). G14 llama-server request fields accepted and ignored (R-G2, running). G15 six samplers
  refuse with 400. G16 logprobs capped at 100 (F2 reads the options' logits instead). G17 JSON-schema keywords refused.
  G18 no `/infill`. G20 `--chat-template`, `--lora`, `--control-vector` end as "unknown argument". G21 Metal has no
  prompt cache, slot file or parallel slots. G22 no model switch or unload.
- Also found: `cargo deny` fails on serde_json 1.0.151 (RUSTSEC-2026-0649, -0650) and CI does not run deny.
- Judged not worth filling now (the user may overrule): GBNF grammar and regex, LoRA and control vectors, context
  shift, CFG, model switch/unload (G22), rerank, Ollama chat routes. Metal's cache (G21) is deferred, not closed.

Idea ledger (research rounds `localonly/out/{lit,field}.md`; three citations re-fetched by the lead, all verbatim):
- Label-distribution classification (read the label scores, do not generate): **no speed gain; kept for abstaining.**
  Probe on Qwen4-35B-A3B UD-Q4_K_XL, one RTX 5090, `--parallel 1`, a 1,180-token cached prefix (35 examples), 200
  KLUE-YNAT items: generate and score gave the same 200 answers (accuracy 0.835 both); the margin's AUROC for a wrong
  answer 0.872; accuracy on the 80 % most confident 0.906; `cache_n` 1,180 on every item; a second pass changed 0
  answers. The predicted 3.5x was wrong: the schema-jump arm already makes a classification one prompt call. Medians
  31.74 ms (generate) and 33.34 ms (score), `[side reading, no lease]`; `prompt_ms` about 25.1 + 0.208 x rows: a fixed
  cost of about 25 ms a call sets the bulk rate, hence F3a. 21 % of the labels' first tokens were outside the top 100.
- Hidden-state probe head (a logistic regression on the last position's state): needs a tap route; after F2.
- Gradient-free cache tuning (search the example set by teacher-forced log-probability): after F1 and F3b.
- N forked samples + agreement pick for translation: decided by F3a's `--parallel` rows.
- Rewind sampler (phrase bans, a locked glossary): `cut` exists on some seats; needs the `cut` column (R-G1) first.
- Token inspector and reasoning edit for the desktop app (click a word, see the alternatives, branch): after F1.
- Dropped: few-shot examples compressed into an injected vector, control vectors (no evidence; no activation write
  path), trained caches (need gradients), position-independent cache blocks (reported quality cost), a schema-template
  cache and a forced-run cache (the forced run's K/V follows the item's tokens, so it differs per item).

## Open: a seeded answer on a mixed load depends on the requests before it (lead, 2026-12-07)

Hy4-flash Q4_K_M on one RTX 5090 (place a, 4,615 card / 16,377 host experts, residency mid-p0-s1), the 0.4.5 archive and
main 94c903fac, 10 Korean prompts x (off, soft, hard) in one server, T 0.6, seed 42: two runs gave identical answers for
the first four prompts and diverged from the fifth on, where the earlier requests differed. Within one run a filter-off
and a filter-on answer diverged at character 11-126 even with no foreign character in either. Qwen4-35B-A3B on one GB10
(the whole model on the card) gave identical answers up to the first foreign character. Likely the residency pool and the
prompt stream move experts between card and host by request history, and the two sides' sums differ. Decide: document
"a seed reproduces on a fresh server, not across a session on a mixed load" or make the host and card sums agree.
A fresh server per (prompt, arm) made the two arms identical up to the first foreign character (hy4-fresh.json), which
names request history as the cause. Raw: ~/.cache/bloomery/promo045/footage/olf/ws5090/{hy4,hy4-fresh}.json,
~/.cache/bloomery/specs/olfrec/hy4-94c.json.

## Open: ink2floor's review leftovers (lead, 2026-12-07; review round on the landing diff)

- Demotion is a one-way ratchet on Inkling 2: `reset` gives K/V pages back but the withdrawn card experts stay withdrawn
  (no fill/restore path), so after one long session later short ones run with fewer card experts, bounded below by the
  off arm's plan. Needs a give-back-to-the-machine on reset or settle; measure a long-then-short pair first.
- The seat and `Inputs` do not wire the common room padding (`tiered::room_pages`, `RoomPadded`): the floor plan counts
  K/V at the floor with no page rounding or spare page. Exact only at 8,192 on the Small; `BLOOMERY_KV_FLOOR=1000` would
  back ~224 MiB more than planned [derived].
- `ctx_floor` takes `KvDefault::SERVER`, whose host is `spill`: the plan record prints `kv_host=spill` for rooms that
  are card-only. Cosmetic.

## Open: the desktop app's answer-language setting, after PR #1274 lands (the user, 2026-12-07: "이거 피알 머지되면 데스크톱앱에 이거 설정 좀 넣자")

- Trigger: bloomery PR #1274 (`--output-lang`) merged. Then a bloomery-desktop round: a settings item that sends the
  per-request `output_lang` (and `output_lang_bias` only behind an advanced row) on the app's chat requests, so a change
  needs no engine restart; the engine slot moves to a build carrying #1274. Lead's proposed default: follow the UI
  language when it is Korean (`ko`, soft -5.0, answer scope), off otherwise; the user confirms the default.
- Evidence the round needs: one Korean chat on a leaking model (Qwen4-35B-A3B) with the setting on and off through the
  app, and an explicit Japanese request that still answers in Japanese.

## Open: d1-2B (lfm3-d1) — #1272 by Burntgogi (lead, 2026-12-07)

- Answered 2026-12-07: they take step 1 (the lfm3 reader refuses `lfm3.attention.causal = false` and `lfm3.decision.type`
  by name, so CUDA and Metal both refuse) and the host side in `crates/decision` (llama.cpp pinned at b12774); packing
  follows llama.cpp (group mask).
- Ours: today Metal opens a d1 file as a causal LFM3 (read in the source, not run). When step 1 lands, run the d1 file
  on a Mac once to see the refusal. Then the card body, the non-causal pass and the seat; no date set.

## Open: a quality benchmark for every model we add (the user, 2026-11-24: "속도뿐 아니라"; lead)

Design: [`research/model-quality-bench-2026-11-24.md`](research/model-quality-bench-2026-11-24.md). Our own tools, three
layers: **fidelity** (full-vocabulary KLD / top-1 / PPL against a reference, bloomery-side, a base writer without ik),
**template** (gBench-style template pairs through the API) and **tasks** (modelbench grown: KMMLU, MMLU-Pro, HumanEval+,
tool calls, long context; McNemar against the reference engine on the same items). Open: whether template and tasks move
into toktape (`check`, `eval`) — the user's call. First rounds: fid0, tt-check0, tt-eval0. modelbench (`tools/modelbench/`)
is uncommitted and not machine-specific: it moves to its owner with tt-eval0. ERNIE 5.5 is the first model to carry all
three.

- 2026-12-07: toktape 2767b75 lands the budget standard (cap-bound rows, `--max-tokens auto`, the budget curve, paired
  at the common budget). kogen 45 at a 16,384 cap (round qbench16k): Small 40, Mini 34, V4.1 42, Qwen4 26. Open from it:
  (a) KMMLU 60 again at `--max-tokens auto` (the 1,024 cap cut 16-29 of 60); (b) `tail_loop` reads 0 on the Mini's 9
  replies that repeat one sentence for 16,384 tokens; (c) `toktape eval` writes its tape only at the end (a 46-minute run
  is lost on a box reset): resume or a running tape; (d) the host-tier runs (Small, V4.1) answered byte-equal to the
  earlier build on 2/39 and 2/37 items while the card-only ones matched all: a same-binary rerun of a few items tells
  build drift from run-to-run spread.

## Landed 2026-11-16: the V4.1 default is bq3km; the 27B verify reads its weights once (lead)

- **dsdefault (bloomery f1113a3f5).** The catalog's DeepSeek-V4.1-Flash default is `midagedev/DeepSeek-V4.1-Flash-1017-GGUF`
  `bq3km` (revision 480bb14b, 347.4 GB, public on the hub): the Q3_K_M layout quantized by `bloomery-quantize` with the
  engine's own imatrix. KLD against UD-Q4_K_XL, 4 x 2,048 tokens: wikitext 0.215 (Q3_K_M 0.259), Korean 0.1191 (0.1345),
  code 0.0651 (0.0758); same types as the Q3_K_M, so the same bytes a token (pp4096 +4.0 %, decode equal, card
  `docs/cards/bq3km-ship.card`). The vcruz305 Q3_K_M stays an explicit, unverified row. Fixture batch 42 green.
- **imxdown (dd2ddedb1).** The imatrix collector counts the routed downs of host-served experts too (down count = up
  count). The v2 file it made measures the same as v1 (wiki 0.215 vs 0.212, ko 0.1191 vs 0.1178, code equal): the missing
  downs did not matter. Named miss: the collecting walk took 45 s a chunk against the 22.9 s plain walk; the round had
  derived x1.00..1.01. Open (S): read where the tap's per-expert mutex or the f64 sums cost, before the next collection.
- **q35ro (d3fab0eac).** A Qwen3.5-body dense FFN past one row (`site_gemv` m columns) and a verify's head read their
  weights once for every row. 27B Q4_K_M, A6000, `bench_verify_rows`: c_v(2/4/8) 1.662/2.987/5.664 -> 1.209/1.620/2.401
  steps at depth 6, 1.670/3.003/5.695 -> 1.223/1.660/2.495 at depth 4096 (card `q35ro-cv.card`, decide-in). The serve
  A/B of the same card was undecidable: `bloomery-serve` served the 27B plain under `BLOOMERY_DRAFT=mtp` (the gap q35mtp
  closes).
- In flight: q35mtp (the 27B's in-file MTP draft on `bloomery-serve`, prediction +21..+35 % at a 0.60..0.80), q35fit (the
  unset draft yields to the context through `draft_yield`; the 35B routed fit prices its draft), q35skip (the draft's
  refresh runs the head only on the row a token is read from, +2.3..+3.8 % [derived]); qoutdir (bloomery-quantize refuses
  a missing output directory by name) rides the q35mtp train.

## Landed 2026-11-15: the V4.1 prompt batch's unjoined Q3_K arms, the launch-queue default (lead)

- **q3kgroups (bloomery 57fdf551a).** 1dd382876 (the batch reads every attention format) ran a Q3_K q_b with no indexer
  query and the Q3_K kv of a ratio-1 source through the step's m-column launcher a chunk at a time: +124 route entries a
  full layer-batch on the default 1017 Q3_K_M, which `weekly-gpu-ds41-flowcounts` caught (route +124 on 30 layers,
  +63/+32/+1 on the tail). Back on one column-group launch a sub-block (bit for bit by the launcher's contract). Same
  lease, A6000, place a, P = 4096 prose, both arms at `CUDA_SCALE_LAUNCH_QUEUES=2x`: pp +0.43 % +- 0.21 % over the 6 warm
  rounds (card `docs/cards/q3kgroups.card`, predicted +0.4..+1.0), decode unmoved. flowcounts green on main 0bfa53cbf.
- **lqdefault (a912e9b3e).** `bloomery_levers::at_main` sets `CUDA_SCALE_LAUNCH_QUEUES=2x` when unset (written only
  while the process has one thread, Linux), keeps NVIDIA's documented values, refuses any other by name. Measured
  earlier the same day: pp +1.55 % (card `enqthread-lq2.card`).
- **enqthread (4ba7a02d1).** The shadow copies the q8_1 planes only on the tile path: 2 entries fewer a card chunk.
- The train's fixture batch: 151 gates green, none skipped, on the committed tree.

## Open: PR review 2026-11-11 (#1176 and #1177 landed) (lead, 2026-11-11)

- **`gate-model-host` is flaky on main.** `crates/model/tests/alloc.rs`: one of the zero-allocator tests (a different
  one each run) counts 1 allocator call over 8 calls. It failed 1 of 2 runs alone on main at e64353b3f. The counter is
  process-wide, so another test thread's allocation lands in the window. Fix the counter's scope (per thread, or every
  alloc test under `ONE_AT_A_TIME`), not the bound.
- **#1177 (nodeskip) landed** at main bde0145ef. Node 0 ends each pass that sent the node a layer with one `End`
  frame, and node 1 loses node 0 only while a pass is open. Fixture batch 150/150 green; the old-rule and one-pick
  mutants red. Left: the Spark A/B (`just depth-gpu-ds41` at the #1175 node arm, with a prediction card) is not run, so
  the PR claims no speed. `send_enqueue` waits for the previous reply before each send (a possible round trip per
  sent layer): price it in that A/B. `TierNode::launch`/`capture` and the server's Launch/Capture arms are now
  unreachable: delete them in a cleanup round.
- **`weekly-gpu-ds41-flowcounts` was red on main from 518c109d8 (11-04) to 2eb8899f7** (bisected on the box). The
  engine gave layers 0-1 card experts and the flow model still placed none there. Fixed at 2eb8899f7
  (`card_first_layer_tree`, `SHADOW_Q5_CHUNK`). Left: `tools/flow/routes-idprefix.tsv` still holds plan (a)'s
  placement for prose/code/korean (a `routes.py build` refresh), the imma floor prices layers 0-1's down at
  `expert_down_bytes` (~9 % low), and `n_card_total` (2668) wants a new anchored row before a CW timing row is scored.
  A weekly that does not run for a week hides a red: `just rotation-due` names it.
- **#1193 landed** at main 4ffb965b4 (rounds nemomoe, tierdead, seams, and the review's trunk lift): Nemotron-H-MoE
  runs `chain::hybrid`'s walk with one name resolver; both Nemotron-H programs share `hybrid::Trunk`; the node tier's
  launch protocol is gone (tags 4 and 5 refused by name); `hosted_hybrid`, `head64_gqa` (now test-only) and
  `sandwich_add` are gone; `tools/owners.tsv` names `chain_hybrid`, `rows_kit`, `ffn_situ`, `token_major` and
  `fault_step_order`. Left open:
  - the prompt pass-walk `prefill`/`prefill_with` is kept three times line for line
    (`crates/gpu/src/arch/{nemotron_h,nemotron_h_moe}/prefill.rs`, `musespark/body/prefill.rs`) though `owners.tsv`
    names `prompt_walks` common: one helper on `GpuModel<B>`, musespark's streaming wrapper family-side (a round,
    now unblocked);
  - the rounds' small reports: `enqueue_eager`'s `TierSide::Node` arm is unreachable; `run_block`'s doc sits on the
    wrong item; the Nemotron-H-MoE load reads `Hparams` twice; `tools/gate-class.tsv` names none of the four new
    owners (the check does not require it);
  - not cleared: `crates/runtime/src/swaprule.rs` test-only methods (maybe the elastic series' staged API).
- **A fixture batch on a shared box is not evidence while another job holds the cards.** #1193's first union batch had
  20 reds: rc 75 lock waits, out-of-memory and refused loads, all from another user's job on both cards, and one
  plan that moved 74 experts to the host because the card's free bytes shrank. All were green on an idle box. Read
  `nvidia-smi --query-compute-apps` before reading a red.
- **A round's "load flake" is a hypothesis.** Both of #1177's flakes were real defects. Before a landing, rerun a
  claimed flake alone on a quiet box.

## Open: what train2 (card-byte invariant) left (lead, 2026-11-10)

train2 (main e64353b3f, #1191) landed the made ≤ planned invariant with terms for pass heads, graphs (Qwen3.8 seat only), the ring floor and the
prompt batch parts. Left, each a small round:
- **Graphs term for the other seats.** glm, ds41, qwen3, mistrallarge4, minimaxm3 and mimo2 capture after their card
  reading with no term (`placement::graphs::CaptureRule`, one rule per seat like `shared/qwen38_captures.rs`).
- **`GRAPH_NODE_BYTES` sizes a pass at 8 driver steps, the box measured 7 at most.** A two-slot MTP load gives up about
  190 card experts [유도]. Counting nodes a layer exactly would tighten it.
- **Qwen3.5/3.6 ring floor is 0.** Needs a route trace on the box and its constants.
- **`plan_ring_last` does not refuse a half under `MIN_HALF`.** Four test fixtures use floors under 8; rescale them first.
- **`Plan::violations` does not count the ring.**
- **`--plan` prints no per-term card bytes.** So V4.1 plan (a)'s −53 card experts (892 MB) is not attributed; the
  likely cause is the parts rounded per buffer at the granule [유도].
- **The planner's granule model and the fill's page model differ** (90 vs 88 a layer on the fixture); the gate's twin
  works around it with `BLOOMERY_CARD_EXPERTS_CAP`.
- **Card rooms are unbudgeted** (`crates/gpu/src/room/mod.rs` `new_page`, `elastic.rs` `with_room`).
- **deepseek41 and kimi_k3 have no `fill_held`**, so a K/V fit past the margin has no fill to take back there.
- The fill_first test's provenance comment is stale (read under the old `free_under`).
- **A drafted tier plan reserves the stage card's pass heads on every card** (`plan_mtp_with_rows`, planner.rs:395,455),
  so a 3090 tier gives up 2 experts (7,236 → 7,234); `place.rs` ~1371 "the tier plans as without the draft" is no
  longer true. Conservative, never past the plan.
- **Gates that pass `plan_levers(mtp.card_bytes(..))` as a drafted load's extra** miss the heads and graphs terms the
  same way clause (d) did (gate_qwen4exp_mtp.rs:2878,4036,4110,5010,5852,7217,7448, gate_qwen38_serve.rs:6118,
  generate_qwen3moe.rs:1452,3164); green today, wrong if a count is ever pinned there.
- qwen4exp_meta's 16 drafted rows stay literals (PIN 2026-11-10); a spread twin in `placement` would let the Mac derive them.
- **The review bot could not approve #1191** (2026-11-11): GLM ran out of turns on the 40k-line diff, the Claude reviewer's
  API key had no credit, and Codex's login token had expired (refresh_token_reused). The user chose a maintainer fast-forward of main.
  The bot needs the credit and `CODEX_AUTH_JSON` renewed before the next landing.
- `.mutants/kcover26-mimo2-no-window-layer.patch` no longer applies to `crates/model/src/arch/mimo2/fixture.rs`.

## Open: glm256 held off the 11-09 landing — GLM-5.3 at its default ctx 262,144 runs out of card memory (lead, 2026-11-09)

Branch `glm256-hold` (a6670549c) keeps ORACLE_POSITIONS 262,144 and the d256kdsa sets. On the real file the serve gate's
unset plan reads `ctx=262144 place=bp card_experts=2222 card_free=50668240896`, loads, captures 1,421 nodes, then
`DriverError(2, "out of memory")` (gate-gpu-glm5next-serve, batch 20261109-102217): the plan's card bytes miss a term
that grows with ctx (first suspects: the DSA index cache and the pool per position, the graph's own allocations). Also
`unset_place_follows_the_census` FAIL on the same run. The real `ref_glm5next_d256kdsa` set was never dumped (only the
fixture one), so gate-gpu-glm-sel's real tier refuses by name. Next: a reading round on the byte terms at 262,144 against
the measured free bytes, then the real dump (hours [유도]) and the landing.

## Open: gate-gpu-qwen4exp-iqleg times out on the HDD copy (lead, 2026-11-09)

The gate reads `Qwen3.8-Flash-Next-UD-Q3_K_XL`, which lives only on /data (sda, rotational) since the 11-06 move; clause 3
passes, the engine children then exceed the 900 s bound (rc 124). Not a code regression. Fix: copy the file to /models
(1.78 TB free) and point the gate there, through the model map once nopaths lands.

## Open: the 11-06 file move left the refset identities and 20 paths behind (lead, 2026-11-07)

- When nvme0 filled on 11-06, GLM-5.3-Flash-UD-Q4_K_XL, Muse-Spark-Open UD-IQ2_XXS, the clef files, the fixture variants
  and others moved to `/data/moved/models/`, and Mistral Large 4 UD-IQ1_S to `/home/user/models/`. The 0.3.13 landing
  re-pointed the path strings the gates and recipes read (two commits in k31rel) and copied the fixture variants back, but
  every reference set names its model file's full path as its identity (`crates/refset/src/arch/*::MODEL`), so those
  constants stayed: `gate-tokenizer` is red (three families' first shards are not at `/models/...`), and every real-tier set
  of those families refuses by name until it is re-dumped at the new path. Close: re-point each family's `MODEL` and
  re-dump its sets (`just dump-ref-tokenizer <family>` first, the node dumps after), one family per landing. The
  movedpaths round also found 20 named paths that exist nowhere on the box (its report
  `~/.cache/bloomery/specs/movedpaths/report.md`): each is a gate to re-point or a set to re-take, by name.
- The AGENTS.md rule stands: a file a set names is never moved before the sets are re-dumped; 11-06 was the drive
  emergency, and this item is its debt.

## Open: gate-gpu-qwen35moe-e2e red in the real tier since 1b289718d (lead, 2026-11-05, #1167)

Real tier, 3090 and A6000: `prompt step 1024: worst l_out ratio 1.56–1.61 at layer 34 (band 1.5)` and the flips clause
(relative worst 4.144e-1 at call 34). Bisected on the box: 22ab72204 (1b289718d~1) PASS at 1.28/layer 35; 1b289718d
FAIL at 1.61/layer 34; b17e44a69, 35a7e8e52 and main f83a69dea FAIL. The fixture tier is green at every commit, so the
landing batches never saw it: a fixture gap to close by clause name (the real-tier prompt-step clause at 1024 needs a
fixture twin that reads the same layer). juliankang4 asked on #1167; the band stays.

## Closed 2026-11-15: two lanes of one gate-batch rsync into one remote dir (lead, 2026-11-05)

**Closed by bloomery db0c502a3 (2026-11-15).** It recurred in the q3kgroups train's batch (`gate-qdot rc=1 0s`, the same
`mv: cannot stat .sync-id.new`) after the tree was edited mid-batch. A direct box.sh call whose sync fails now reads the
remote `.sync-id` once and goes on when it is this tree's (another call of the same tree put it there), as the queued
path already did. Self-test clauses: a sibling's sync (rc 1, then the id) goes on; rc 1 with no id still ends 1;
FAIL-first on a mutant copy (3 clauses red).


The train's pass-1 batch (f83a69dea's union, fixture tier) ended `gate-gpu-qwen4exp-e2e rc=1 1s try=1`: `mv: cannot stat
'/root/repo/bloomery-train/.sync-id.new'` and `rsync error (code 1)` — lane B's box.sh sync raced lane A's in the same
remote dir, nothing of the gate ran, and its two variants (-2, -3) were green at 69–72 s. The batch's bulk recheck did
not retry it; pass 2 (the next commit's keys) ran it green. A gate-batch defect, not a gate red: the sync of a shared
remote dir needs one owner per batch (sync once before the lanes start, or a lock around `.sync-id.new`). Size ~20
lines in tools/box.sh or gate-batch.sh.

## Open: a tier node's census room, the one-value budget, and prefill with a node (lead, 2026-11-05, sparkr3)

From the first Spark bind (log/2026-11-05.md#spark-를-v41-의-expert-tier-노드로): ① the plan takes the node's census as a
card spec and plans the tier at 125.8 GB on a 121 GiB shared pool (OOM once, 791 MB free once); an integrated node's room
= free − the file's read pages − a floor, not total (placement/devices.rs `spec_of_device`, the node branch of the plan;
~40 lines); ② `BLOOMERY_CARD_BUDGET` with nodes takes one value for every card (generate_ds41 refuses `CUDAn=`), so the
small-tier regime the sparkr3 card derived cannot be recovered without cutting the A6000: a node-indexed word
(`NODE0=24G`), ~20 lines; ③ a prompt batch refuses a node tier (`HostTier::enqueue_download_tiered`, "feed the prompt as
steps"): the Spark helps decode only until the batch port's tier legs can run on a node (design, the r4prompt track).
④ the 580 driver's missing atomic-reduction memop: round r3b (kernel add by probe), then the Spark run by the lead.
⑤ (smallroom, 2026-11-05) `tier_server` keeps the closed load's memory (RSS 113 GB after `node 0 closed the load`, then
`listening on` in the same process); at a 116 GB tier (`BLOOMERY_CARD_BUDGET=110G`) on the 121 GiB pool, 2 of 6 opens were
refused `cuDevicePrimaryCtxRetain: out of memory` (FAIL rows, dropped). Release the tier on close, or refuse the open by
name from the node's free bytes before the context; `crates/gpu-gates/src/bin/tier_server.rs:94` and the node's close path.

## Open: sitting.sh's self-test `quiet` case flakes under the parallel static tier (lead, 2026-11-05)

`just mac-static origin/main` on the r3node tree (36783bdc5) ended check-recipes red on one case: `FAIL quiet: the output
lacks '[quiet] box quiet after 0 s'` with the line `sitting.sh: SITTING_QUIET_WAIT is whole seconds, got 'abc'` under it,
the message of the case that follows it (`ST_EXTRA=(SITTING_QUIET_WAIT=abc)`, tools/release/sitting.sh ~:1852). The tree
does not touch sitting.sh; `bash tools/release/sitting.sh --self-test` alone on main (c5b257933 + 1, quiet Mac) is `ok (106
cases)`. So the quiet case's output is read from a file another case already overwrote, or its 5 s bound (`:1798`, "too
short for six looks under load") ends early under the tier's parallel load. Reproduce with the self-test under load before
a fix; the fix is per-case output files or a longer bound, ~10 lines. Not a landing blocker: the red is the self-test's.

## Open: the second Mac's `just` is 1.58.0, `just remote-static` refuses (lead, 2026-11-05)

`tools/mac-setup.sh --check` on the second Mac names "missing: just 1.59.0 in PATH (found: just 1.58.0)", rc 69 before any
step, so the static tier ran on the lead's MacBook instead (`just mac-static origin/main`, 6 min). The second Mac is a
shared CI runner: the user decides the upgrade (`brew upgrade just`).

## Open: three timing flakes in one landing (lead, 2026-11-04, cde272491)

Each red once and green on the re-run, on a tree that touches none of them: `gate-model-host`'s
`hw_a_one_column_miss_allocates_nothing` (crates/model/tests/alloc.rs:614, "1 allocator calls over 8 calls, 0 with no tier":
the late tier's miss path allocates once when the fill lands late); on the second Mac under a 50-minute static run,
`load-ab.sh --self-test` case `a-stopped-at-the-record: 40 s` and one `sitting.sh --self-test` case (its name was past
the 40 tail lines). Fix each at its owner (a bound that names the machine's load, or a wait on the event), never by a
retry.

## Open: gate-gpu-lib's held-card room test reads another process's frees (lead, 2026-11-04)

`context_tests::hw_a_held_card_leaves_the_room_its_open_reads` (crates/gpu/src/lib.rs) measures the card's free bytes around
an open; gate-gpu-lib takes no gate lock, so a round's GPU gate on the same 3090 freeing memory meanwhile made it read
"the open took -25313280 B of the room" (landing batch of b1ed756bd, 2026-11-04). Fix: this test takes the card's gate
lock (or refuses by name while another compute process is on the card), not a looser bound.

## Open: depth-serve's cpu-busy probe counts our own exiting server, and a V4.1 bp server's TERM ends in a KILL (lead, 2026-11-06)

The 0.3.13 release sitting (box, V4.1-Flash `--place bp`, serving defaults) voided its D=4096 row `[cpu-busy]`: the
pre-probe read `bloomery-serve 99.8 %` over 6.5 s right after `[port-wait] the last server is gone after 4 s` — the
D=512 server, which `gate-bound.sh` had just SIGKILLed because it did not leave on TERM within the grace (its teardown
frees ~262 GB of pinned and cached host memory). `CPU_BUSY_COMMS` holds `bloomery-serve` by default (a foreign server
is a co-tenant), so the probe cannot tell the previous arm's exit from one. Two fixes, one owner each: the port-wait
waits until no process of the previous server's pid tree exists and its CPU is gone (not the port alone); the server's
TERM path releases the host set before the grace runs out, or the grace is sized to the plan's bytes. Until then a
sitting red on this tag is re-run. Evidence: `~/.cache/bloomery/specs/release-0.3.13/sitting2.log` (the lead's Mac).

## Open: the imatrix gate's `bp` arm: the pass refuses a tier split as hosted (lead, 2026-11-08)

`gate-gpu-kimik3-imatrix` runs the `a` arm alone by default since 997e5eb33 (`just gate-gpu-kimik3-imatrix a,bp` opts the
`bp` arm in). The arm's new clause `precondition tier [bp]` is green: the card-budget window (`shared/kimi_k3_budget.rs`,
lifted from the place gate) plans the fixture's experts on both cards and none on the host (stage 12, tier 12, host 0 at
a budget of 1769193716 B, `--granule 4096`). The walk is red: `crates/gpu/src/arch/kimi_k3/pass.rs` refuses the
collection with "layer 1 has experts on the host tier" because its check reads `Side::hosted`, which `placed.rs` sets to
`on_card < n_expert` with `on_card` the stage card's count alone, so a tier layer is "hosted". Two pieces before the arm
is green: the check tells the tier's experts from the host's (`SlotMap::on_tier`, `on_host`), and the collector is held
to collect through the tier leg (`BatchLeg`) — the gate's `counts [bp]` clause against llama's file is the proof. Second
item: with `arms='a'` the recipe still asks for both cards (`BLOOMERY_CARD=both`, solo lane) for a one-card arm — a
`held` card for the run's length; the recipe should take both only when `bp` is in its arms.

## Open: Kimi K3's real file needs the placed two-card loader (lead, 2026-11-06)

At 0.3.13 K3 runs end to end on the fixture only (#1178, #1179). The real UD-IQ1_S file (594 GB, 14 shards) is refused
at plan on one card: `dense trunk … 51415597332 B … past the 50668240896 B free by 747356436 B` (the A6000). The loader
that stages the trunk over two cards, the host and the NVMe tier does not exist; `Program::KimiK3Body` accepts one card.
Next: the placement inputs are in (#1178); write the two-card plan on the common placement owner (no K3 branch), then
the real-file bring-up round (kimiplan round 7) and the oracle trace (round 8). The e2e gate's forced top-1 clause is
vacuous on the fixture (vendor margins under σ̂): a real-file set closes it.

## Open: a fresh server's first request decodes slower than its second (lead, 2026-11-04)

The validation sitting on main 0190b04b6 (A6000 + 3090 box, `--fold depths`, Qwen3.6-35B-A3B UD-Q4_K_M at `--place a` on the
RTX 3090, D=512, serving defaults) read the first request of a fresh server at 103.71 tok/s decode and the same depth as
a shared request of a warm server at 157.50 tok/s; neither row is `[cold]`. A user's first request pays it. Open: which
term (lazy graph capture, residency fill, a JIT, the allocator) — a reading round first, then one probe that splits the
first request's step times. The release sitting reads fresh-server first requests (`--fold off`), as before.

## Idea: one executor rule beside the one placement rule (the user, 2026-11-03)

- **Card-free serving falls out of placement only if the executor is placed too.** `crates/placement` already sizes
  every byte over VRAM → host RAM → NVMe in one plan, but which side *runs* a site is not part of it: the host runs
  routed stacks only (`crates/placement/src/kernels.rs` `host_stack`: fused qdot rows), and attention, dense FFN, norms,
  head and the KV cache run only as card kernels in `GpuModel`. With zero cards the plan has bytes and no executor. The
  CPU engine (`crates/model`, `bloomery-decode`: V2-Lite on the CPU alone, 87.87 tok/s against ik 85.87, rig-log
  2026-09-23) has every site but is a separate engine. The idea: an executor fact per site (card, host, or host reading
  a streamed NVMe part) chosen by the same plan, with host arms for the dense and attention sites, so zero cards is one
  case of the rule. Trigger: a user's question about a pure-C CPU engine streaming a 2.78 T model from SSD in 8 GB of RAM
  (an X post, 2026-11-03; not measured by us). Open: whether today's plan refuses zero cards by name or plans them;
  the paper decomposition (active bytes a token ÷ NVMe and DRAM rates per model and RAM size) before any round. Size L.

## CUDA flow audit (cflow) — 0.3.12 speed (lead, 2026-10-30)

The audit's measurement sitting (cflmeas, RTX A6000, 2026-10-29; cards `docs/cards/cflow-m*.card` in bloomery) settled
which rows open:
- **T3, Q4_K/Q5_K decode gemvs on 128-bit loads: dropped (2026-10-30).** ncu `q4k_gemv_sel` at the Qwen3.6 decode
  shape: DRAM 44.2 % of peak, issue active 64.7 %, 13.2 cycles per issued instruction. Predicted +0 … +8 % decode on
  Qwen3.6 whole-card `[derived]`; card `cflv4-q4k-v4` band +1.5 … +8. Measured (A6000, Qwen3.6-35B-A3B Q4_K_M, n=96,
  depth-qwen3moe `bin:` arms against base ffe7d04e8): `U32x4` loads +0.34 % ± 0.15 at d 6 and +0.34 % ± 0.10 at d 4096
  (6 rounds); with `launch_bounds(256, 5)` (the v4 loads took `q4k_gemv_sel` from 48 to 64 registers, 5 → 4 blocks
  a SM) +0.55 and +0.62 % in two rounds before a peer's serve took the card. Below the band either way, so the card's
  rule drops it. Why the issue-bound kernel did not move is not measured (no ncu of the v4 build). Branch `cflv4` kept for reference, not landed.
- **T2, V4.1/GLM prompt card experts on the grouped IMMA GEMM: open, smaller.** nsys V4.1 prose P 4096: the two tile
  kernels are 28.55 % of card kernel time (2,559.56 of 8,963.94 ms), duty 0.811. Below the card's 38 % line, so the
  gain scales to +0 … +4.9 % pp4096 `[derived]`. The user's 10-29 decision lets the batch = step bit clause become a
  band. Design round `cflt2d` (GLM) first.
- **T5, sm_86 BF16 prompt sites on tensor cores: small.** Qwen3.8 P 4096: `bf16_tile_gemm` + `f32_tile_gemm` are
  3.92 % of kernel time, so +~2 % pp at most `[derived]`. Behind T2 and T3.
- **T4, Qwen3.8 card serial gaps: closed.** M3 measured 0.9 µs a join (plain) and 7.4 µs (verify), far under the 80 µs
  line. No card-latency round.
- M4 (page cache after a restart): Qwen3-30B-A3B read cold 5.1 s, warm 2.0 s, file 100 % resident after the first
  load. M5 (host DRAM idle under attention): no counter read it; H1 stays unpriced.

## Metal (Mac) — MLX first (the user, 2026-10-27)

Metal opens mlx-community folders directly and tunes MLX affine 4-bit; GGUF on Metal stays at Q4_K_M and UD-Q4_K_XL.
The measuring basis is the M4 Pro testbed (the user, 2026-10-27).

- **Waiting on an M5 number: the routed experts' grouped GEMM on the tensor path.** In the M5 Ultra's 4K prompt pass
  it is ~301 ms; the expected value is 165 ms `[derived]` (round a4p, from avlp12's `--pass-times` class table on
  #593). Closing it with the delta, dense GEMM and attention terms gives 9,225 tok/s, band 7,600–10,900 `[derived]`,
  against mlx-lm's 10,158 there. Only an M5 run can confirm it.
- Order: the direct folder open (R1–R4, landed #880), then ~~the delta core as chunked simdgroup-MMA (M4 Pro 4K: −200
  ms, band −120…−260)~~ (measured +1.39 % slower, dropped), then ~~a 128-slot experts tile (−100…−150 ms)~~ (measured
  +100 ms, threadgroup memory cuts occupancy). A bit-exact delta trim measured +0.86 % (±0.46 %) and is parked. The cost
  model was revised (a4p-rev): the M4 Pro prompt stack left is −158 ms (−114…−204) `[derived]`, and the Ultra figure is
  ~~9,225~~ 8,620 (7,390–9,960) `[derived]`. On the M4 Pro, Qwen3.6 leads mlx-lm 0.32.0 on prompt (1,081 vs 1,029 at
  4K) and decode (~+10 % best-vs-best at depth 6/1K/4K). Qwen3-Coder-30B-A3B runs (#886); its tool calls are #887.
- **LFM3 Metal speed, after #972 (2026-10-30).** LFM3-1.7B MLX 4-bit on an M1 Pro decodes ~140 tok/s (main
  before: 92.6; mlx-vlm 0.7.11: ~120) and prefills pp512 1225 / pp4096 1138 (mlx-vlm 916 / 912). The decode step is
  ~7.15 ms against a 5.59 ms DRAM line. The 1.6 ms gap is latency across the 171 dispatch groups, not mat-vec bytes:
  the geometry scan and a weights touch both measured worse (round lfm3stream). Open:
  - a pass gate for an all-F32 P1 with finite activations past the half range (the #972 review). No supported file
    has that shape today;
  - the one-pass flash by key head, so a GQA group shares its K/V loads (predicted for depth 8K–16K, not the
    short-depth headline);
  - the half-activation path is in; the next prefill term is the MMA issue itself (75 % of a K step at 4.54 TFLOPS
    peak, round lfm3gemm).
- **Metal decode at depth (rounds mdecode, mflash, 2026-10-30).** Qwen3-Coder-30B-A3B MLX 4-bit on an M1 Pro decodes
  56.0 / 36.0 / 13.1 / 7.9 ids/s at D = 512 / 4K / 16K / 32K, and decode equals a prefill re-run 32/32 at every depth.
  mflash rewrote the decode flash after MLX's `sdpa_vector_2pass`: no per-key 32-lane butterfly, the softmax rescale
  once per 4-key chunk, no barriers. The prediction was 1.9× at 16K and 2.1× at 32K `[derived]`; it measured 0.94 /
  0.96 / 0.99 / 1.02× (two samples an arm, interleaved). So the per-key latency terms were not the bound. What the
  two loops share is the next suspect: the (KV head × segment) grid streaming 2 KB per layer-position in 32-B
  per-thread loads, and the new loop's register load `[derived]`. Not landed (−6 % at D = 512); the diff and report
  are the lead's `specs/mflash/out/`. Next: a probe that varies only the K/V load width at 32K before any rewrite;
  the LFM3 item above (one-pass flash by key head, a GQA group sharing its K/V loads) is the same lever.
- **Dense Qwen3.8-27B on Metal (user 10-28: yes, two stages; design `d27`).** Opens mlx-community and
  lmstudio-community 27B-4bit (881k + 3.59M downloads, same bytes) and 3.6-27B.
  Stage (a), parity, 8.1 rounds: A1 `d27map` (dense trunk map, 0.8) ‖ A2 `d27delta` (48 value heads, 0.8)
  ‖ A3 `d27flash` (flash gqa 4/6/8 + dec4's decode-flash redesign, 2.5; 35B A/B at depth 4K)
  → A4 `d27dense` (dense route + 27B instance + `qwen35` fixture and refs, 3.0) → A5 `d27claim` (1.0).
  Prediction [derived]: decode 16.3 / 16.0 / 15.6 tok/s at depth 6 / 1K / 4K (bands 15.1–17.0,
  14.8–16.8, 14.4–16.3), mlx-lm's own M4 Pro baseline 15.7 (PR #990); pp4096 134 (128–137) vs
  mlx-lm 125–131. Parity line: paired 95 % interval of ours / mlx-lm above 0.98 at all three depths.
  Stage (b), 7.5 rounds: B1 `d27pp` GEMM tile (+1 %, ceiling +15 %) ‖ B2 `mtplift` (MTP window from
  `app` to `runtime`, move class) → B3 `d27verify` (Metal Verify/Tapped, M-row mat-vec, k+2 delta
  lanes) → B4 `d27mtp` (draft layer; dense in-file rule, also opens it on CUDA) → B5 `d27mtpclaim`.
  MTP prediction: WIDTH 1 ×1.68 (1.49–1.76), WIDTH 2 ×2.08 (1.85–2.24); least-trusted term the
  M-row verify cost, closed by one M4 probe before B3.
  Correction: CUDA has no 27B MTP (registry `qwen35` draft no); the donor is Body35's in-file layer.
  Open for the user: D2 MTP weights for MLX folders (range-fetch BF16 shard 18 and quantize vs wait
  for PR #990), D4 the mlx-lm MTP comparator (55.6 GB conversion), D1 the 24 GB cap.

## Release 0.3.9 — Muse Spark Open + MiniMax-M3.1-Flash (the user, 2026-10-23 ~11:40 KST: "muse랑 minimax지원 두개를 메인 피쳐로")

The plan of record; the 0.3.3 section below is history. Headline: two new models, text path, each served by
`bloomery-serve` on the real file on the box (RTX A6000 + RTX 3090 + host tier).

**Cut criteria, per model:** the real-file e2e gate green against its oracle sets; the serve gate; decode @ depth 6
and 4096 and pp @ P = 512 and 4096 beside the public baseline in one lease (prediction card first); the user-facing
pass (serving defaults, short and >= 4K prompt). Vision, audio and the DSpark draft are after 0.3.9.
**Cut rule:** cut when both pass or on 2026-10-26, whichever first; a model that misses moves to 0.3.10, the other
ships without waiting. The int039 content already on the integration head (42 commits on 10-23) rides along and lands
on main as topic PRs while the models work.

| Track | Stage | Owner / state (10-23 11:40) |
|---|---|---|
| Muse (#684) | (b) card body on the fixture vs mainline `ba3c05f71` | grok round musebody4 fixing the e2e (enqueue_gate_up shape); then ptx pins for 6 new entries |
| Muse | real-file oracle sets `ref_musespark_{a..e}` | box CPU dump after the M3.1F download frees the page cache; card `musespark-dump.card` |
| Muse | (c) placement (`plan_host_routed`), session, seat, real-file meta/load/e2e, serve gate, prompt batch | next GLM round after (b) lands |
| Muse | numbers | design §5: decode ~20-21 tok/s d6 host-DRAM bound, pp512 ~34-51 [derived] |
| M3.1F (#698) | design: reader split (attention kind vs FFN kind per layer), GGUF + oracle route, MSA on card, placement | grok round mm31design |
| M3.1F | weights | safetensors 252 GB at `76faee1b` into the box stage (MXFP8 + NVFP4 experts) |
| M3.1F | (a) reader split + tokenizer/template + our streaming convert + local llama.cpp oracle patch (sparse flag per layer) | after design |
| M3.1F | (b) MSA kernels + body on a fixture (one dense-FFN MSA layer + one MoE MSA layer) | after (a); the largest piece |
| M3.1F | (c) placement + serve on the real file, numbers | last; the GGUF users load: unsloth's if it appears, else ours (publishing needs the user's yes) |
| M3 (old) | not verified from 0.3.9 (user 10-23): its UD-IQ4_XS file is gone; code stays (M3.1F reuses gpu-minimaxm3); the five `gate-gpu-minimaxm3-*` real-only gates move to the M3.1F checkpoint; README + release notes say so | lead |

## Release 0.3.3 — current plan (lead, 2026-10-14 ~10:20 KST; this file is the plan of record from now on)

v0.3.2 shipped. main `4a9419ea` (#146 opt-axes docs landed; since 10-13: MiMo ring R-pieces, nvtier one-column
step fill, placement draft refusals, u64 tensor-range refusal, v3 AVX-512 encoding check, handoffs untracked `34d52f65`).

**Scope (the user: aggressive; defaults favor the best performer):**
- Defaults: prefetch / resident-first on **if they win** the same-lease A/B; mixed precision.
- MiniCPM-V 4.7: images (#147, Shingler MUST_FIX fold in progress — models) and draft serving (#90).
- Nemotron 4B in, its MTP as the draft; NVFP4 after Q4_K.
- LES tier experiment (les1 — engine).
- Fill existing model gaps before new models (#88, #30, #28, #29 class rows before #108/#60/#59/#61).

### Sessions (4 Claude Code workers; the lead orchestrates, merges after Shingler + green CI)

| Session | Owns | Now |
|---|---|---|
| engine | shared code, tiers, LES | #128 rebase (gate_p1 commit from models folded, ws GPU check green) → `--force-with-lease` to its branch; `ref-paths.sh` draft-only refusal (#53 D3 (a)); PR removing tracked handoff files from main; les1 |
| models | vision + quant, owns ws | **HF dataset refresh today** (glm5next + engram `corpus-prose.ids`, `fx_ref_glm5next_vis_taps`, ik MIT licence; `prose-all`/`threads` stay unpublished); #147 MUST_FIX fold; Nemotron 4B |
| perf | opt experiments, benchmarks, toktape | prefetch / resident-first / mixed-precision A/Bs for the defaults; opt-axes follow-ups (#146 left Q5_K and dense per-slot reuse open) |
| promo | promotion, video | MiniCPM-V 4.7 text toktape on the 3060 PC (recording); nothing public without the user's OK |

### Release 0.3.3 scope (draft rev 2, lead 10-14 ~11:15 KST)
Base: v0.3.2..main (main `33fb317b`). Sources: main log, gh, issue #40 board (10:56 KST), worktrees, `specs/perflab/queue.md`, `les-plan.md` §5.
**User decisions (10-14):** ctx-first #155 must-have and the release waits for it; its default-change PR goes up only after the 3060 PC 12 GB rerun. #30 qwen35moe MTP must-have. Nemotron 4B after #30, ride-along if green (models opens an issue). Mixed precision opt-in, official if its gates pass, default unchanged. **Cutoff = when every must-have is done.**

| Item | Status | Owner | Risk | Rec. |
|---|---|---|---|---|
| ctx-first placement (#155) | design done (`notes/ctx-first-design.md`), no PR | engine | High — default change on every seat | **must-have**; release waits |
| qwen35moe NextN MTP (#30) | not started | models | Med–High (M0–M3) | **must-have** |
| MiniCPM-V 4.7 images (#147) | PR open, CHANGES_REQUESTED; board: `b-real` red gate-gpu-minicpmv-tower, gate-gpu-qwen3-serve; `b-fix` running with reds | models | Med | **must-have** |
| MiniCPM draft serving (qwen3 seat; q36int branch: draft width record, 6 commits, no PR) | in progress | models | Med | **must-have** |
| #128 Qwen3.6 fixture tier + Q8_0 gemv (w3q35f2f) | PR open; board: `rerun128` + `p1real` green, `batch128` red (ds41-nvtier, xstream, glm5next-nvtier) | engine | Low–Med | **must-have** |
| qwen38-serve paged reds (q38pg; 0.3.2 known issue "fix → 0.3.3") | WIP branch, 1 commit, no PR | engine | Med | **must-have** (known issue we promised) |
| LES C1 resident hits while misses fill / C2 three-part fill | landed (#135 chain; a82dbfe0). C2 predicted +1..+7 % tok/s at shape A, **not yet measured** | engine/perf | — | in; A/B owed |
| LES C3 cross-layer prefetch (T6) | not started | perf | Med | lever must-have; default ON only on a win |
| Resident-first plain decode (T5) | not started | perf | Med | ride-along if green (default on a win) |
| PF-6 warmprof W2–W5 | analysis; W2 cherry-pick conflicts in `host/mod.rs`, no branch | perf | Med | defer to 0.3.4 unless it lands with T5 |
| Mixed precision (LES stage 2), opt-in file row | not started | models | Med | ride-along; official if gates pass |
| Nemotron 4B (MTP draft), after #30 | not started, no issue | models | High | ride-along if green |
| Nemotron 4B NVFP4 | not started | models | High | defer to 0.3.4 |
| q6down (Q6_K down launcher), ubgemm (Qwen3-30B prompt FFN), tilekern (MiMo MXFP4 tiles), dspaths (gate-paths rows) | branches, no PR (board "→ 0.3.3") | perf / engine | Low–Med | ride-along if green |
| #154 placed qwen35moe prompt doc (#29 premise corrected: units of 512) | PR open | perf | Low | ride-along |
| Near-end checkpoint mark; V4.1 short prompt in pairs | not started | engine / perf | Low (S) | ride-along |
| Query-tiled prefill flash | not started | perf | High | defer to 0.3.4 |
| PF-1, PF-4 | stopped / closed | perf | — | out |
| PF-2, PF-5 (Spark) | priced, no machine | perf | — | defer (Spark) |
| MiMo ring #129, #95 multi-node Spark, #120, #126, #125 | landed | — | — | in |
| Julian #86 #100 #148; avlp #98 | CHANGES_REQUESTED / awaiting re-push | contributors | Low | ride-along if merged |

**Board (#40) mismatches to fix:** "Now" is 16 h stale (still the 0.3.2 tag goal); no `specs/<role>/NOW` for the new sessions (engine/models/perf/promo); its "Held for the user" vision questions (ImageNumber 500 vs 400, tile cap, per-image replay signature) are not in this scope table — they gate #147; `card_leg.rs` gate-paths row (quant) and `dsfullr-real1` red (stage-gpu-load-v41; later `dsfullr-real2` green, #126 merged) need closing on the board.

**Release-blocking prerequisites:** every must-have Shingler-approved + CI green; board reds above cleared (minicpmv-tower, qwen3-serve, batch128 trio); 3060 PC 12 GB rerun before the ctx-first default PR; same-lease A/B on A6000 paged (shape A) for every default flip (C3, T5, ctx-first); Mac pool checks on the train tip; ws real-tier release batch + ptx-scan; HF dataset refresh (#53); tag by the user.

**Cutoff order:** #128 → q38pg → #147 (+ vision held questions) → MiniCPM draft serving → #30 → ctx-first #155 (3060 rerun → default PR) → C3/T5 A/Bs → ride-alongs green at that moment (Nemotron 4B, mixed precision, q6down/ubgemm/tilekern) → ws real-tier batch → Mac checks → tag.

**Overnight perf (10-13 evening → 10-14 morning):** PF-1 measured twice on A6000, tile arm slower (−0.079 ms, then −0.10155 ms median), stopped, no PR. PF-4 closed by analysis, no lever. PF-6 W2 apply conflicts, no confirm. PF-2/PF-5 Spark-only. #146 opt-axes (docs) and #111 qdot d/dmin landed. LES C1/C2 landed without a measured A/B yet. #154 corrects the #29 premise.

### Unstarted commitments (10-14 audit; verified against main 4a9419ea, gh, worktrees)
Ranked by value. Source = section in this file. Owner = suggested session.

| # | Item | Source | Owner | Pri |
|---|---|---|---|---|
| 1 | 12 GB-card default ctx must serve a 4K–8K prompt (2-slot × 4 GiB checkpoint reserve squeezes ctx; #28) | 0.3.0 day / 3060 run, Other q38s3060 | engine | P0 |
| 2 | Hybrid (placed) prompt path runs 8-row passes, ~145 tok/s on the 3060 PC; design round (#29) | 0.3.0 day / 3060 run | perf | P0 |
| 3 | qwen35moe NextN MTP (Role::Unused → draft; rounds M0–M3; #30) | 0.3.0 day / 3060 run, vision last row | models | P1 |
| 4 | Query-tiled prefill flash pass (`flash_gqa.rs` `seg_block`), L | common (10-13) | perf | P1 |
| 5 | Near-end checkpoint mark for think-span templates (costs Qwen3.5/3.8 today), S | common (10-13) | engine | P1 |
| 6 | V4.1 short prompt call: walk in pairs below P≈7 (≤26 ms per short turn), S | vision | perf | P1 |
| 7 | Unified-machine ctx38 headroom floor (Spark user-facing), S | sparkplan | engine | P1 |
| 8 | `host_only_reason` in the plan record (#22), S | sparkplan | engine | P2 |
| 9 | Pure plan bin `--pool BYTES` / `--plan-ctx` tools bin, M | sparkplan, sparkctx | engine | P2 |
| 10 | GLM media: real acceptance feed A vs B; `--mmproj --parallel 2` arm, M | vision | models | P2 |
| 11 | KV follow-ups: `justfile` `&&` hides drafted serve arm; cache.best reset on drafted miss; promptcache draft-only keys | KV follow-ups | engine | P2 |
| 12 | gate-gpu-lib 3090 lock vs stated card share | gate-gpu-lib lock | engine | P2 |
| 13 | Vision cleanups: Set D manifest + refset row; tower-generic `open_encoder`; Clef Resident 3rd copy; `TokenLimits` lift; `--plan` encoder-seat line; `glm5v_header` dup; bf16 RNE two impls; ff_padded/TILE_N dup; `vis_families!` consumers; `open_unplaced_qwen35`; `step_hidden()`; span_rows readback overlap | vision | models | P3 |
| 14 | Gate tooling: gate-batch median splits build from run; logprob diff tool into `tools/`; `Log::first(&PLAN38)` named reds; gate-paths rows for clefvis requests/sh; mac-remote self-test under contention; gate-batch lock-wait prediction | vision, qsamask | engine | P3 |
| 15 | Common copy rule production caller (ring R2/R3) | common (10-13) | engine | P3 |
| 16 | qsa kth-key three-pass dedup (~100 lines) | qsamask | perf | P3 |
| 17 | clef text-only PrefillPath::Auto → Wide, with its own prediction | Other | perf | P3 |
| 18 | toktape: card.go GiB/"GB" label; recorder quant/file_bytes fallback; release-026 film font | Clip and toktape | promo | P3 |
| 19 | Bolt gate regressions (Shingler non-blocking, #320 merged a688accb): a synthetic Q8_0 ssm_in/ssm_out with a companion .scale refused at Body::load (7a86ba5e3); a saturated sigmoid's inf/NaN cross_band fails as a difference in both tiers (5408540be) — FAIL-first cases for the two guards | Bolt gates | engine | P3 |
| 20 | #320 review follow-ups: moe.rs:373 fuse the two adds (one launch + 8×hidden bytes a MoE layer a token, derived); a gate-paths row for crates/gpu/src/arch/nemotron_h_moe/body.rs (narrow names gate-gpu-p1's dependency read) | Bolt | engine | P3 |

### Open, by owner
- **gate-gpu-qwen35moe-leg@q35iq3s6 red on main (2026-10-23).** fixture tier, A6000: `placed common wide arm: logits rel 1.102e-1 … (bound 1e-1) FAIL`, origin/main 31b5be41f와 mac-train HEAD에서 같은 값·같은 토큰(113331/102751). mac-train의 리베이스 전 실행(10-22 21:39)은 2.107e-2 PASS였으니 그 사이 main에 들어온 것이 옮겼다. 후보: dense prompt GEMM을 바꾼 `c7f7f41da`(BF16 tensor cores)·`6d98b58c2`(permuted shared rows). 할 일: 두 커밋 사이를 갈라 원인을 찾고, 옮긴 커밋의 owning gate가 왜 이 변형을 안 돌렸는지(변형 행이 affected에 안 잡혔나) 본다.
- **main의 픽스처 tier red 19개(2026-10-24, PR #726 배치가 찾고 main 549df2ec7로 같은 문구 확인).** 원인 넷. (1) glm5next·solar2
  픽스처의 기록된 카드 예산이 낡았다: 예산 아래 plan이 [0,0,202,202,202,0](glm5next)·[0,0,320,320](solar2) expert를 담아 절반(144·160)이
  아니다. `gate-fixture-budget`과 glm5next 11개(e2e, e2e@q2kxl, media, media-seat, nvtier ×2, stagger, tp, residency, mtp, twocard),
  `gate-gpu-solar2-twocard`가 이 한 줄로 red. 할 일: 계획이 바뀐 커밋을 찾고 예산을 다시 적거나(`fixture` bin) 계획 쪽을 고친다.
  (2) `/models/MiniMax-M3-UD-IQ4_XS/…-00001-of-00006.gguf`가 box에 없다: `gate-tokenizer`의 minimaxm3 두 테스트. 파일을 지운 쪽이
  M3.1로 옮긴 세션이면 tokenizer 테스트의 경로를 옮긴다. (3) 계획·바이트 핀: `gate-qwen4exp-meta`(reserve
  `a_drafted_plan_on_one_pool_counts_the_draft_once`, `hw_qwen4exp_mtp_plan`의 "target's plan is plan()'s (false)"),
  `gate-gpu-qwen4exp-mtp`, `gate-gpu-qwen38-serve`(unset_place_is_the_rule 등 셋), `gate-ds41-load`(check v: drop 뒤 0 B),
  `gate-flint-meta`(flint_meta.rs:18). (4) `gate-gpu-qwen35moe-leg@q35iq3s6`는 아래 항목 그대로.
- **gate-ptx-spill red on main (2026-10-23, found by the mac-train batch).** `generate_ds41`의 `mxfp8_gemv_ids`가 ptxas spill 28 / jit_local 16인데 `tools/ref/ptx-shapes.tsv` 핀은 0. origin/main 31b5be41f와 mac-train HEAD의 md5가 같다 (`6a1620374c4367a567928af5f9f4b0a0`), 그러니 트레인이 아니라 main의 상태. 후보는 MXFP8 head(`e53cabebb`)와 그 뒤 q8f32.rs를 건드린 `6d98b58c2`·`5b302b32a`. 할 일: 들어온 커밋을 스캔으로 가르고, spill을 없애거나(레지스터 압력) 날짜 붙은 근거로 재핀. 같은 날 PR #726 배치(main adbd8b6e9 기준 스캔과 같은 값)에서 `gemm_iq3s` spill 8, `gemm_iq3xxs` 16, `gemm_nvfp4p` 24도 핀 0 위로 올라왔다; 넷 모두 main 상태다. 별도로 gate-ptx-spill 중앙값 677 s가 900 s 한도의 0.75를 넘는다(gate-batch rc 65, `--over-budget-ok`로 돌림).
- **#128** (lead/engine): AGENTS.md one-liner `ds41_card_buckets` → `grouped_buckets` approved by the user; merge after
  Shingler re-approves and CI is green.
- **#53** (DGX Spark checklist): reply posted 10-14 (dataset "today", proposals flexible). Follow through: dataset
  upload (models), `ref-paths.sh` fix (engine), then tell Julian.
- **Julian (@juliankang4) owns:** PRs #86, #100, #95, #148, #153; issues #116, #118, #119, #151, #152 (and #137 list). We
  only step in when Shingler has given final approval and a rebase is all that blocks the merge — rebase on his branch,
  merge the original.
- **avlp #98:** awaiting the re-push; fallback after 2 days (~10-16) is an internal PR with `dee4ec48` plus the row.
- **PF-1:** parked.
- **feed-cache deploy:** waits on the user's Cloudflare re-login and approval.
- Release cut (tag) and gpu-verified labels stay with the user.
- **Solar-Open2 KDA decay gate** (models): SO0 (2026-10-20, card `docs/cards/solar-so0-gate.card`) kept gate (3),
  `-exp(A_log)·softplus(x+dt)` as Upstage's vLLM and the PAI patch ship it. Wikitext-2 512 × 40, IQ4_XS, both cards:
  PPL A (3) 4.1625 ± 0.091, B (2) 4.3732 ± 0.096 (paired B/A 1.051, 95 % [1.026, 1.076]). The delta sat in the card's
  -0.1..0.3 range, so the trained gate stays open; (1), HF's clamp at -5, was not measured ([derived] equal to (3)
  where the clamp does not bind).
- **Solar-Open2-250B after 0.3.6** (models; plan a landed in 0.3.6 on 2026-10-20). Open, in order:
  (1) bp, the two-card placement (`gpu-solar2/src/tier.rs` describe, LOAD_ROWS, NODE_FAMILY, a boundary-moving tier
  mutant); (2) the card vs host expert gap: the prompt reserve moves 64 experts to the host, and prompt d's worst
  Δlogprob goes 0.82 → 1.36 (inside the derived band, z 2.75 of 3.97); an `exact_ref` look at one expert's two tiers;
  (3) a narrower P = 1 prefill band needs per-site transients derived (GLM's `Crest` pattern). Done 2026-10-21, in
  review: (4) the fixture file, PR #554 (`/models/fixtures/solar2`, sets `fx_ref_solar2_a`–`d`); (5) the copies:
  `gdn_conv_prep` #556 (one `conv_body`), the seat's `run` and the serve gate's args #553 (`serve_seats/tiered.rs`,
  `SeatGate`), `refuse_front`/`card_terms`, `q8_act_bytes` and the `Program` name #555, and the routed block's router
  hand-off #558 (`crates/gpu/src/routed_block.rs`, Solar, MiMo, GLM, Nemotron); (6) `[e~[` in the EOG list #553.
  The Q6_K card down arm is inert for Solar: card experts are bytes-bound [derived].
- **Q6_K card down arm, parked** (models, 2026-10-21): WIP `0d2d6a3ac` on the local branch `q6mm`. The arm alone
  cards nothing, because the plan rule keys gate/up and down on one type and Q6_K has no gate/up rows. A per-role rule
  makes MiniMax-M3's 3 Q6_K-down layers card candidates, but it also moves GLM layers 11, 12 and 44 and Solar's
  candidates (24 → 48), for a derived Δt ≈ 0 (the host DRAM leg is the wall; the card budget holds the bytes). Reopen
  when the card budget grows or a family's Q6_K-down layers carry the step. Left: re-record glm5next's fixture budget,
  a `q3kdown` fixture, the real-tier GLM gates, and a check-arch literal at `accepts.rs:462`.
- **Small debts seen on 2026-10-21** (models, report only):
  - Solar's fixture misses the card-sum mutant M5; it needs a card on/off clause at `gate_solar2_e2e.rs:184`.
  - mimo2-serve's `BLOOMERY_CARD=both` pin; `gate_mimo2_serve.rs:427` is a third copy of the launch.
  - The default-profile regex lives in two places (`gate-batch.sh` and `fixture_dirs.py`).
  - `q5.rs:756` has an unused `x_rows` warning.
  - The `routed_legs` adapters keep their own `fn name()`.
  - `glm5next_card.rs` `gemv_pair` duplicates `card_leg`'s down-arm table (~40 lines; it missed Q6k once).
  - `gate_dspark_experts` refuses at load on a stale `ref-draft/code64_n32_w3`; it owns `mxfp4_gate_up_sel`.
  - `tools/gpu-ab.py` knows only `time-gpu-generate` (qwen3moe), so no card-path A/B recipe exists for Qwen3.6 or the
    other families.
- ~~**Old V4.1 Q3_K_M (9 shards, 470 GB with r8)**~~ done 2026-10-21: #559 moved `v41.rs` and `r8file` to the 1017
  file and re-dumped the sets (gate-qdot 94/94 after it); the old file, its r8 and the old data dir are deleted
  (/models 133 → 602 GB free).
- **vscale (verification must not grow with the model count; user 2026-10-21)** (lead): landed on main the
  ptx-spill JIT cache (56701473c), the class tables (`tools/gate-class.tsv`, `families.tsv`, `owners.tsv`, f1b0dd394),
  registry dispatch precision in `recipes.py` reach (959183c3b; e.g. qwen3moe/spec.rs selects 183 -> 55) and a canned
  mutant for each of the 46 common owners with `tools/owners_check.py` (fc8e0824e). `owners_check.py check` names 7
  owners with no common gate the fixture tier runs: elem_kernels and quant_gemm (their gates are real-file), and
  fixture_writer, node_link, placement_nodes, quant_gated, serve_embed (no common gate). Next: V2, the class stage in
  `affected`, default off; V4/V5, model-free or arch-fact-fixture gates for those 7; then the box audit (derived
  4–6 h, one weekly sitting); the class stage goes on, owner by owner, once that owner's mutant is red on an S0 gate.
- **Static-tier flakes seen on 2026-10-21** (lead, report only):
  - `tools/gate-bound.sh`'s cleanup-alive self-test case flakes under load (seen once in a mix, green alone).
  - `check-emb2` goes red in a loaded mix (96–99 s against 4.7 s alone; green twice alone): a load-bound wait.
  - The second Mac keeps static's `emb2-main` clone dir; it is harmless and can go at the next prune.
  - 2026-10-22 (models): `hw_drafted_passes_interleave_across_slots` (serve tests) flakes on the Mac, 4 of 6 on an
    unchanged base. Not yet read for its cause.
- **A new `[[bin]]` table keeps the full list** (models, 2026-10-22): one added `[[bin]]` table in
  `crates/gpu-gates/Cargo.toml` makes `just narrow` keep all 167 gates, since `recipes.py reach` does not map a manifest
  table to the bin it adds. Every new gate bin then pays a full landing. The fix is a reach row: a `[[bin]]` table selects
  only the recipes that build that bin. S–M.
- **Gate keys over-select by crate edge** (lead, round hfcut): three `crates/hf`-only commits moved 107 of 107 keys of
  a train (2026-10-20), because `crates/model` and `crates/gpu-gates` depend on hf whole.
- **lease.sh FIFO reader hang on EINTR** (lead, 2026-10-20; from round leaseflk2): under load on the Mac,
  `tools/gate-bound.sh:212`'s FIFO writer open fails with `Interrupted system call`. `lease.sh:560`
  `wait "$reader"` then never returns, about 1 in 52 parallel self-test loops. Wanted: retry the open on EINTR,
  bound the wait with a named error, and a self-test case that injects EINTR.
- **Machine-specific code out of bloomery** (user, 2026-10-20: machine code lives in rig-log): the audit lists 12
  MOVE, 7 SPLIT and about 75 KEEP-with-arguments items: boxq.py, mac-remote.sh, the board's launchd parts, box.sh's
  queue and lanes, lease.sh's netdata gate, workstation.rs's card constants. Order: after boxdev and boardfix land,
  first the MOVE files behind generic hooks, then the SPLITs, then the Rust constants as their own round.
- **Box resource ledger** (user, 2026-10-20): the boxres design, signalbox as the one owner. R1a (the ledger, grants
  and hold liveness) and R2 (bloomery's generic need record, `BLOOMERY_NEED_HOOK`, the pool's CPU mask) are running.
  R1b, R3-R7 follow.
- **String-arch ModelSpec deferred** (models, 2026-10-20): MK1b moves the three per-family tables (`models::Arch`
  name, placement `program_of`, gpu-gates `family_of`) into files listed in `tools/model-registries.txt`, so a family
  pays 1 PIN line instead of 6. `ModelSpec` carrying the registry name instead of the enum is deferred: it removes no
  per-family row, loses exhaustiveness, and touches `fault.rs`, which waits on faultcov.

## [history — shipped as v0.3.0..v0.3.2; open rows above supersede] Release 0.3.0 (or 0.2.10) — orchestration (the user, 2026-10-10 ~08:40: "worker들과 협력해서 릴리즈를 위한 오케스트레이션 가속")

**The version** (the user, ~09:20, "이게 다 되고 나면 0.3.0 갈만하지"): 0.3.0 if the cut carries all three pillars —
vision on the Qwen3-VL family's three seats, the unified tier with V4.1 and GLM attached, quantwide's Qwen3.6 and
Qwen3-30B ports — beside T1; if a pillar slips, 0.2.10. MiMo and Kolibri move to 0.3.x. The trains keep their names.

Scope (user, 10-10, memory release-0210-scope): T1 pulled in (the prompt headline), vision beyond V4.1, a stepwise promo
video from 0.2.6. Plus what is already queued: T3 (decode), r4glm + k1iq3s (GLM UD-IQ4_XS loads on big hosts),
effortlow (GLM `reasoning_effort: "none"` → low), the gate tools. Release-quality rules hold: same-lease A/B for every
speed piece, the user-facing pass, the dogfood pass, issue reporters thanked (@avlp12, #3).

### Tracks (one owner each; file boundaries decide who edits what)

| Track | Owner | Owner files | Pieces, in order |
|---|---|---|---|
| L — orchestration, T1, T3 R2, vision, release | leader (Sonnet rounds + opus reviews) | `crates/runtime/src/{sched,splitwalk}.rs`, `crates/gpu/src/host/{leg,xstream}.rs` and `host/mod.rs`'s pick entries (R1a); `crates/gpu/src/arch/qwen3moe/{wide38,body38}.rs`, `crates/gpu/src/host/{swap,batch}.rs`, `crates/runtime/src/xsplit.rs` (T1 R1b/R1c, until T1 lands); `crates/vision`, `crates/gpu-vision`, `serve_seats/decide.rs`, `crates/serve/src/{api,media}.rs`, README, release tools | T1 R1a + R1b (running) → opus review → R1c on their tips (the lead's rounds; T1 lands as one piece). **T3 R2** on t3r1's tip 2ca6c2f0 (the warm call; c_hot; HOST_LANES and warm on/off A/Bs), hunks in `moe.rs`/`step.rs` sequenced with W1's unitier. effortlow (running). Vision: design (running) → R0′ refs (mmproj F16 of all four fetched to `/models/mmproj/`) → R2 tower → R3 injection → R4 seats; Clef and Qwen3.6 first; Qwen3.8's injection after T1 R1c unless the design keeps it out of `wide38.rs`/`body38.rs`. GLM NVMe tier: a Mac design round only (0.2.11). Trains, landings, release pass, video sitting + opus video round |
| W1 — the unified tier (unitier), gate tools | worker1 | `tools/gpu-gate.sh`, `tools/gate-paths.tsv`, `tools/recipes.py`; unitier's: `crates/gpu/src/host/{swap_source,nvtier,swap,batch}.rs` (prompt union), `crates/levers/src/lib.rs` `room_for`, V4.1's `chain/ffn.rs` attach, `crates/gpu-glm5next`'s host tier, `crates/placement` (hunks told to W2 first) | gpuwall + gatepaths2 → C1 → steps-reference table (#4, the lead picks) → **unitier** (the user, 10-10: the unified residency controller ships in 0.2.10, V4.1 and GLM attached; design `specs/worker2/unitier/design.md` rev 2, W2 the design contact): R2 `excl` → R4 `arenaunion` (lifts the paged one-column and draft-off refusals) → R8a `offrule` owner lift → R7 V4.1 attach → GLM attach (an opus design addendum first: GLM UD-IQ4_XS on a 128 GB host) |
| W2 — quant (quantwide), fixture tier | worker2 | r4glm/k1iq3s files, `crates/gpu-gates` fixture-tier files, then quantwide's: `crates/placement/src/kernels.rs`, `crates/gpu/src/expert.rs`, `crates/model/src/arch/coverage.rs`, `qwen35moe/hparams.rs`, `body35.rs`, the qwen3moe family's type pins | fxr4 + fxr5 (box, after W1's phase 3) → r4glm + k1iq3s Mac-green on main (functional GLM UD-IQ4_XS load once the download ends, ~09:00) → **quantwide** (`specs/worker2/quantwide/design.md`; the user, 10-10: broad quant support ships in 0.2.10): R1 the common dispatch table → R2 qwen3moe port (+13.0 % of downloads, repo-weighted) → R3 qwen35 port + nextn read as `Unused` (+9.2 %) → K3 IQ4_XS/IQ4_NL card (+22.3 %) if time; each with a functional `-hf` default-file load. `body35.rs` and `coverage.rs` are W2's; vision's Body35 injection rebases on R3. Qwen3.8's Q8_0 PLE refusal (`body38.rs`) waits for T1 |
| W3 — MiMo-V2.6-Flash (then Kolibri-1) | worker3 (opened 10-10 ~09:30) | `crates/gpu-mimo2`, `crates/model/src/arch/mimo2`, `crates/refset/src/arch/mimo2`, a new `serve_seats/mimo2.rs`, `crates/gpu/src/mxfp4_sel.rs` (new) | the user, 10-10: more supported models. The serve seat (on GLM's seat pattern, common owners) → R5 card experts → R6 MTP → R7 through W1's unified tier. Kolibri-1 (design `specs/leader/kolibri1/report.md`; not in llama.cpp mainline) after, if time |

Shared files: `crates/levers/src/registry.rs` and `crates/gpu-gates/src/record.rs` take one owner per round; the
second editor re-reads fresh and edits last. **No round runs `just records-refresh` or commits regenerated
schema/plans**: the lead runs it once at each train cut, after applying the diffs in order. `docs/plan-triage.md` is
the lead's. T3 R2 (lead) and unitier (W1) share `moe.rs` and `host/step.rs`: hunks are named before either round starts.

### Trains
- **Tiers** (user-approved 10-09: a clean calibration moves trains to fixture A; releases keep the real tier). The
  train029a calibration found 0 items green in fixture and red in real. 0210a carries fxstack (the fixture oracle
  sets, item 9), so it runs **fixture + the deferred real-only list** (~61 min); 0210b runs **fixture A** (~27 min);
  the release batch runs the real tier.
- **0210a (cut time set from the workers' ETAs):** t3r1 2ca6c2f0, r4glm, k1iq3s, fxstack/fxr6, gatepaths2, gpuwall, C1, effortlow, T1 R1a + R1b.
  gpuwall moves every GPU key, so the union runs the full `just affected` list. A piece not Mac-green at the cut waits
  for 0210b. T1 and T3 R2 are not gated on 0210a: they land as whole pieces in whichever train they make. Express before it: anything whose gate set is small and disjoint
  (effortlow if serve-only).
- **0210b (cut when each speed piece has its A/B):** T1 (R1a–R1c, +R2/R3 if opened), T3 R2, vision R2–R4. Then the
  release. **Vision is a cut criterion:** by the time the vision design returns its round plan, the lead tells the user
  which family (Qwen3-VL: Clef, Qwen3.6, Qwen3.8; GLM-ViT) will not make 0.2.10, and why.

### Release cut
0210b green → `just release-build 0.2.10` → user-facing pass (candidate tarball's `bloomery-serve`, both cards, `a` and
`bp`, a short and a ≥ 4K prompt, levers unset) → dogfood pass (candidate serve + one outsource round) → notes (thank
@avlp12) → tag with the user's OK → opus release-clip round. The clip measures only 0.2.10; its "since 0.2.6" climb is
one part of the clip, drawn from derived values for the older releases (labelled derived), with no old-tarball sitting
and no digging through old records (the user, 10-10).

### Box queue (the lead orders it; a sitting holds `/root/bloomery-<owner>-hold`)
1. W1 gp2box phase 3 (12–20 min) — now.
2. W2 fxr4 (~10) + fxr5 (~8).
3. Rounds' `--round-ledger` batches (yield to a hold).
4. 0210a fixture + real tier (lead).
5. W1 T3 c_hot + A/Bs; W2 T1 R1c A/B (A6000, card `t1-split-pp`).
6. Vision gates; release pass.
The GLM download (idle IO priority) ends ~09:00; a lease sitting waits on its IO pressure until then.

## 0.3.0 day (2026-10-11, lead) — what the sessions left

Open items the 10-11 sessions reported to the lead, grouped by source. Sizes are the sessions' own markers.

### sparkplan
- `serve_seats/qwen38.rs` ctx38/margin38: the default ctx counts only card expert bytes; on a unified machine there is
  no pool headroom floor (Qwen3.8 UD-Q3_K_XL headroom 1.72 GB at 125.2 GB pool, 0.43 at 115.4 GiB, negative at #13's
  111.7 GB; load's host_bound probably lowers ctx). S. Spark user-facing.
- `gguf/src/lib.rs:553` refuses a set without split.tensors.count (apetersson V4.1 MixedQ2, arch deepseek4: not our
  layout anyway). Named refusal; keep unless a real file needs it. S. **[dropped 10-14 audit]** named refusal kept by design; no real file needs it.
- `qwen35moe/place.rs:312-318` describe reads room live; describe_in(split, room) makes a pure probe. S. **[done 10-14 audit]** `describe_in(split, room)` is on main (`place.rs:366`).
- No pure plan bin taking --pool BYTES and a header dir; sparkplan needed an aarch64 container + scratch crate. M.
  (probe sources: scratchpad/sparkplan/probe/src/bin/{plan,fetch}.rs)
- `qwen35moe/place.rs:130` host_only_reason not in the plan record; type-forced host layers show only n_l 0. S.

### sparkctx (out of its scope)
- `gate_qwen38_serve.rs:3115-3135`: state shared with the seat.
- Promote the ctx-chain probe to a tools/ bin (`--plan-ctx`), the same item as sparkplan's pure plan bin above
  (sparkplan item 6).
- `HostNeed` doc line on the unified pool (`workstation.rs:540`).

### KV follow-ups (worker2)
- `justfile:2221`: `&&` hides the drafted serve arm.
- `genloop.rs:~571`: cache.best loads then resets on a drafted break-even miss.
- promptcache covers cannot tell draft-only differences apart.

### qsamask
- `qsa.rs:887/1082/1265`: the kth-key three-pass is duplicated across three select kernels (~100 lines).
- narrow-scan.sh cannot scan an uncommitted tree (doc/AGENTS says --worktree). **[done 10-14 audit]** `tools/narrow-scan.sh --worktree` exists.
- gate-batch predicted wall ignores lock waits (1184 s predicted vs 6823 s actual).

### The 3060 test PC run (RTX 3060 12 GB, i7-12700F, WSL2)
- Qwen3.8-35B-A3B Q4_K_M, defaults, 2026-10-11 11:35: decode 56.3, prefill 145 tok/s (1464-token prompt, TTFT 10.1 s).
  - Default ctx 4096 total = 2048 a slot on a 12 GB card + 27 GB host: a ~6K-token prompt is refused (toktape long
    arm failed). Defaults must serve a 4K-8K prompt on a 12 GB card; the 2-slot default with 4 GiB checkpoint reserve
    each (w4ckpt) squeezes ctx.
  - Prefill on a placed (hybrid) load runs the prompt in 8-row passes: 145 tok/s against the reference's ~550 on the
    same class of machine (self-reported). Hybrid prompt path needs a design round (host experts at batch, or stream
    the prompt's experts to the card as xstream does).
  - qwen35moe files with NextN layers (e.g. the Qwen3.8-35B-A3B distill) have no MTP program (Role::Unused): the 3060
    decode leaves MTP's ~1.6x on the table.

### gate-gpu-lib lock (unitier)
- gate-gpu-lib takes no 3090 lock; its hw_ tests that need GBs of the card (hw_a_held_card 2.9 GB, the held save test
  before 8047fc2f) go OOM beside a peer gate. Decide with vision (gpu-gate.sh owner): take the 3090 lock, or keep every
  lib test under a stated card share.

### Clip and toktape (sparkclip)
- After contribarch lands (it owns the file): `docs/contrib/dgx-spark.md:16-18` still says #15 reviewed / #16 in
  review; both are in main. **[dropped 10-14 audit]** dgx-spark.md was rewritten (now sections 10/11 track open items).
- rig-log `tools/clip/release-026/film.html:694` shows "111 6B" (Gochi Hand G reads 6); swap to Caveat Brush for lines
  with G.
- toktape `internal/card/card.go:454` divides by GiB but prints "GB" → toktape session.
- toktape recorder: Qwen tape has no model.quant and file_bytes 0; fall back to the file name → toktape session.

### vision
- Set D (`/root/bloomery-data/clefvis/ref/images.jsonl`, `tools/ref/clef_ref.py images`) states no identity and has no
  refset family row; `crates/decision/tests/clef.rs` `hw_clef_image_ids_equal_the_release` reads it raw beside the same
  run's reference.jsonl (revision and ids), a substitute for the family check. Fix: the writer emits a node-dump MANIFEST
  (`# model`, `# build`, `# complete`; clef_ref.py:308, ~25 lines), a refset Kind and family row (~150 lines), one A6000
  re-dump that adds a request whose images split between `images` and state parts with different counts (D1/D2 are
  host-test-only today), then the clause moves onto the reader. S + one dump.
- `crates/app/src/arch/deepseek41/draft.rs:92-95`: the DSpark draft's resident is the card's free-bytes difference; a
  foreign CUDA context (~280 MB) turned weekly-gpu-ds41-serve's bp arm red once (8910077952 B vs 8629780480 B reserved),
  green alone. Sum the draft's own allocations. S–M. **In progress (vision, dsres)**: own buffers held to
  `dspark::card_bytes` term by term; the card's loss becomes the `taken` diagnostic, its overhead pinned ≤ scratch in a
  DSpark gate clause. **[done 10-14 audit]** bab58c85: resident bytes are the draft's own buffers, term by term.
- `serve_seats/ds41.rs` open_encoder: `Encoder::load` → `bloomery_gpu_vision::open` (Box<dyn Tower>) makes the seat
  tower-generic; place V4.1's own refusals. S.
- `vision_seat::span_rows`: one synchronous readback per image; a second activation set would overlap feed i's readback
  and splice under feed i+1's encode. M, term unmeasured.
- `gate_ds41_serve.rs:1885` comment names `serve::media::expand_spans` (now `vision::media`). XS. **[done 10-14 audit]** the comment now names `vision::media::expand_spans`.
- ~~`crates/serve/src/media.rs` + `api.rs:2462`: MediaError's PlaceholderCount/EmptySpan duplicate ExpandError~~
  **closed (vishyg, main 364417cf)**: `MediaError::Expand(#[from] ExpandError)`.
- `tools/gate-paths.tsv`: no rows for `tools/ref/clefvis/requests.jsonl` and `clefvis.sh` (row 181, lev, the precedent);
  confirm with reach. XS.
- refset `clefvis.rs:1103`, `arch/qwen35moe/vis.rs:34`: `vis_families!` has no consumers parameter; the Qwen3.6 families
  list `&[]`, none names gate-gpu-qwen35moe-media. ~8 lines.
- `shared/qwen35_open.rs:62` refuses non-dense files; gate_qwen35_media's `open_moe` duplicates what a whole-only
  `q3place::open_unplaced_qwen35` would do. ~20 lines.
- `crates/gpu/src/model.rs:1502`: no accessor for the decode step's normed row (heads private); S4 uses layer taps plus a
  host norm (~1e-7). A `step_hidden()`. ~10 lines.
- `tools/gate-batch.sh` budget refusal (header :251-258): the times median folds in build time, so a re-run is refused
  over budget; the times row already subtracts named waits. Split build from run in the median. S.
- ~~`crates/vision/src/mrope.rs`: R15 two subjects → `mrope/{seq,rows}.rs`; R14 PastSequence built twice~~ **closed
  in train1013c (vismrope de5b012a)**: `fit` is the one PastSequence refusal, `install` the one rewrite.
- `crates/gpu-vision/src/qwen3vl.rs:69-72,286`, `gemm_bf16.rs:41`: ff_padded recomputes vision's padded_ff; out_dim %
  TILE_N rechecked; TILE_N in two crates. S, needs ptx-scan.
- Two f32→bf16 RNE implementations (`gpu-vision lib.rs:63-68`, `vision preprocess::f32_to_bf16`), no gate holds them
  equal. S.
- ~~`resample.rs:163` hand-built Rgb8 length, `image.rs:211` unchecked `w*h*3`, `plan_image_grid` on a 0-sized
  image~~ **closed (vishyg 364417cf; vismrope de5b012a in train1013c)**: a short or overflowing frame is refused by
  name (`decoded_frame_len`, `frame_bytes`), and `plan_image_grid` states the caller contract.
- ~~Placed image clause~~ **closed, no clause (placedfloor 10-12)**: the placed server's host experts take only the
  normed f32 rows after layer 0's media copy (no media code under `crates/gpu/src/host/`), so an image fault is the
  all-card path's and set F holds it; a host-only fault is (o2)/(o5)'s in `gate_qwen35moe_e2e`. Measured, read from
  placedimg's runs (3090/A6000, c1+c2, n=32 each): top-2 gap rms between placed, all-card and A6000-whole is
  0.23–0.39, 3–5× the derived host term (0.05–0.08 nats [derived]), so a first-difference gap cannot separate the
  grid-swap mutant (0.2288) from clean (0.1596). Data: worker1 `placedfloor/{cmp.out.txt,data/}`.
- `gate_qwen3_serve.rs:2931` `F_NEAR_TIE` 0.1 sits inside the cross-configuration spread above (step 26's gap is
  0.027 on the 3090, 0.032 on the A6000, 0.160 placed): a harmless float-order change can move the first
  difference to a step whose gap is larger. Re-derive from the per-step spread or move the check to a
  prefix-length rule. S–M, design first. **[done 10-14 audit]** re-derived and pinned 0.5 (PIN 2026-10-12, `gate_qwen3_serve.rs:3330`).
- A logprob-stream diff tool (`placedfloor/cmp*.py`, `parse.py`) into `tools/` with a self-test. ~60 lines.
- `gate_qwen3_serve.rs:1721,2247,2428` read the plan line by prefix and `field_u64`; a missing record prints or
  compares `None` instead of a named red. `Log::first(&PLAN38)`, as set F's precondition does now. ~30 lines.
- `MARGIN_FLOOR` 0.5 is pinned twice (`gate_e2e.rs:125`, `gate_qwen3moe_e2e.rs:471`); one owner. ~10 lines. **[done 10-14 audit]** one owner, `gpu-gates/src/prompts.rs:261`.
- GLM media slot drops its NextN draft: **round 1 in train1013c (glmmd b42b137f)**: the draft stays on for an image
  request and reads the image token's embedding at a span position (feed A); fixture clause (sdm) with three mutants.
  Round 2 (feed B, the span's rows, as llama.cpp's MTP draft does): glmmdb 8a731607, fixture-green with three mutants
  red, in train1013d. Open: real acceptance A vs B from weekly media-serve and the A/B runner's image arm.
- V4.1's prompt call of P ≤ a few ids costs ~20 ms over a decode step (lease ds41-verify-width, 10-13, A6000 plan a:
  P = 1 is 42.9 ms against a 23.3 ms step). The prompt batch has no graph (enqueue 5.8 ms, wait 6–7), runs the union
  service at one column (26–27 ms for 197 host slots, ~2× the step's host leg), and adds a 7.5 ms prologue on some
  calls. That is the first token of every short follow-up turn and of a cut's re-feed. The step machinery: P steps
  (23.3 ms each) or pairs (35.6 ms per two ids, 09-25) against the batch's 42.9 / 61.8 / 81.1 / 88.3 / 119.0 ms at
  P = 1 / 2 / 3 / 4 / 6. Pairs win by 26 / 22 / 17 / 12 ms at P = 2 / 3 / 4 / 6 [derived]; the crossover is near
  P ≈ 7 (the batch's +15 ms a row against the pair's +17.8). A chat follow-up's template alone is ~5 ids, so the gain
  is ≤ 26 ms per short turn. S: the prompt walk takes pairs below the crossover, with the gate's bit equality held.
- `tools/mac-remote.sh --self-test` failed 3 cases (track-lock wait, busy slot holders, freed slot) inside a live
  remote-static on 10-12 and passed twice alone: timing under real slot contention. S.
- GLM `--mmproj` multi-slot check (glmv4 10-12, real tier, weekly): a media request on one slot turns that slot's
  NextN draft off once while a text request on the other keeps drafting. Needs a `--mmproj --parallel 2` arm in
  `gate_glm5next_serve.rs` on the real mmproj (no fixture serve arm). M.
- `serve_seats/decide.rs:325`: Clef's resident encoder is a third copy of `vision_seat::Resident`; convert it, then
  `open_tower` and the free `span_rows` go private. ~50 lines.
- `crates/vision/src/arch/qwen3vl/size.rs:25`: `TokenLimits` is shared by qwen3vl and glm5v; lift it above qwen3vl.
  ~30 lines.
- `bloomery-serve --plan` prints no encoder-seat line (which card the tower sits on, its reserve); a record kind. ~20
  lines.
- `vision_seat.rs` test helper `glm5v_header()` duplicates `glm5v::hparams::tests::glm()`. ~25 lines.
- qwen35moe NextN MTP: planned (attach table, oracle mainline 36a73916 `graph_mtp`, rounds M0–M3, ~12–16 h + gates);
  decided after the 0.3.0 cut.

### common (10-13): what the MiMo ring design left (design: bloomery session common, ring R1–R4 open under C4)
- **Prefill lead, not in any ring round:** `crates/gpu/src/flash_gqa.rs:1411-1428` (`seg_block`). The prompt pass
  gives each query row its own block, so a full layer's keys are re-read per row from L2 with scalar FMA. [derived]
  At 97K deep this adds +0.6–1.2 s a 512-row chunk on MiMo's 9 full layers (9 layers × 512 rows × 64 heads × k × 640
  FLOP at 15–30 TFLOP/s scalar). MiMo's measured prompt rate is 104 tok/s at P = 5,620 (README release table). The
  lever is a query-tiled pass. L. Ring R1 adds new entries beside this kernel and must not touch it.
- **The common copy rule has no production caller:** `crates/runtime/src/state.rs:129-140` (`copied`,
  `copied_layers`). Only state.rs's own tests call them; each body picks its copied stores itself. Ring R2 adds the
  `shadowed` fact and R3 the first caller; until then the rule is unenforced. S–M.
- **No near-end checkpoint mark:** `crates/runtime/src/seqstate.rs` `marks`. A template whose generation prompt opens
  the think span (V4.1's, GLM's, Qwen3.8's) parts a few tokens before the call's end, so the end mark lies past the cut
  and the next turn re-prefills from the previous mark. Ring R3 adds it for MiMo; it costs Qwen3.5/3.8 today. S.

### Other
- clef decide text-only: PrefillPath::Auto → Wide (a float-order change, needs its own prediction; dropped from worker1
  R4c).
- q38s3060: `qwen3moe_place.rs:1046` a 2-slot checkpoint reserve of 8.59 GB pushes 4.58 GB of experts to NVMe on a 16 GB
  PC (w4ckpt territory).
- r4b A/B came in above its band (+154 % against +10..+72): read the decode fills before any claim; the A/B log had no
  nvtier fill records. **[dropped 10-14 audit]** r4b superseded by unitier/nvtier work shipped in 0.3.x.
- shared /root/bloomery-data/bin/dump_ref is stale (built 09-27 from b67b0e92, source now e870963b); qw2h1 used a
  private bin-qw2h. **[done 10-14 audit]** dump.sh now refuses a stale or foreign dump_ref (8c53f522, 11cbab6b).

> **10-14 audit:** every section from here down (0.2.6–0.2.9 orchestration, trains, sittings, reviews) is **[dropped 10-14 audit]** as a whole: superseded by the v0.3.0–v0.3.2 cuts. Rows that still matter already live as GitHub issues (#22, #28, #29, #30, #71–#79, #81) or in the 0.3.3 list above; read below only as history.

## Release 0.2.7 — orchestration (the user, 2026-10-07 evening)

Scope, from the user: vision input, the prefill levers, a second decision model, Xiaomi MiMo-V2.6-Flash. Models are
added now **to improve the code**: each attachment lifts the logic it shares into common owners before the model's
own code, and every landing reports the files and lines it touched outside the model's own crate. The baselines are
Qwen3.8 core at 32 files and GLM-5.3 core at 28. The user rule for releases now holds: the user-facing pass runs
before the tag (AGENTS.md 「Commands」, Releases).

### Tracks (one owner each; file boundaries decide who may edit what)

| Track | Owner | Files it owns | Items, in order |
|---|---|---|---|
| L: decision models, vision, release | leader | `crates/decision`, `serve_seats/{decide,ds41}.rs`, `bind.rs`, `ds41_media.rs`, `crates/serve`, `crates/hf`, README, release tools | ① `cleflayout` (GLM, running): the decide seat reads llama.cpp's clef layout, which fixes 0.2.6's looping `--hf bartowski/…` line ② `decide2` (GLM design, running) → its implementation round: the second decision model, `crates/decision` made generic (lev/Kev family first) ③ `visseat2` (GLM, running): V4.1 `--mmproj` in the server, 10-06 work rebased ④ Clef vision (`clefvis` design) after ② and ③ share their owners ⑤ timed sittings and the release train |
| W1: MiMo, placement | worker1 | `crates/model/src/arch/mimo2`, `crates/models`, `crates/placement`, `crates/refset/src/arch/mimo2`, `crates/gpu/src/flash_gqa.rs`, `rope_neox.rs`, `mxfp4_sel.rs` (new) | ① `mimo1` (GLM, running): R1 the reader + lifts (router row, AttnShape V width, per-layer arrays) ② R2 refset (box, ik dump of the RL/MOPD file) ③ R3a/R3b flash K≠V, window, sinks ④ R4 first e2e, all experts on the host ⑤ R5 card experts (MXFP4 `_sel`, `CardFormat` row) ⑥ R6 MTP ⑦ R7 residency ⑧ R8 prompt path. Design: the lead's specs `mimo26/report.md` §4–§6. Then the open placement items below (q38big q3/q7/q8, Qwen3.x unset load on device 0, the never-run `sampled_served` arm) |
| W2: prefill, kernels, IQ | worker2 | `crates/gpu/src/host/*`, `crates/gpu/src/arch/qwen3moe/*`, `crates/gpu/src/{iq,iq_sel}.rs`, `crates/qdot`, `crates/runtime/src/xsplit*` | ① `pfcopy` (GLM, running): ppgap lever 2 (per-batch landed events), then lever 1 (run-ahead admits) ② ppgap lever 3 (selected flash: one block per (row, kv head), no 3× re-staging) and lever 4 (delta scan pipeline); lever 3 edits `flash_gqa.rs`, so it runs after W1's R3 lands or as W1's file with W2's spec ③ `capsync` (branch, box proof `specs/iq/capsync/box-proof.sh`) ④ the IQ file slower than Q4 at P = 512 (775 vs 943 tok/s, cause unread) ⑤ IQ host-leg gate (the Q3 file's e2e arm, run twice bit-equal) ⑥ `resprofile` (branch; `host/swap.rs`, after pfcopy) ⑦ more IQ types (IQ3_S, IQ2_*, IQ1_M, BF16): Strata-style files and the V4-Flash port |
| T: gate and tool speed | leader, as GLM rounds | `tools/gate-batch.sh`, `tools/gpu-gate.sh`, `tools/box*.sh`, `tools/gate-paths.tsv`, `crates/model/src/fixture` | the fixture tier (`fxcommon` branch → R1 `fxq38gen` → R2/R8 → R3…), gate-batch clean stop, gpu-gate.sh lock order, `gate-paths.tsv` rows (coverage.rs, mtp.rs, weights.rs), `check-loads` split (mac-static 59 → ~30 s), levers XSTREAM unset text |

The ppgap levers 1–4 together predict 1,258 → 2,000–2,700 tok/s at P = 4096 on the A6000 [derived, the lead's specs
`ppgap/report.md` §⑤]. Decode needs no round: the 4090 gap sits inside its hardware and file envelope.

### How the tracks run

- A track owner is a session (worker1, worker2) or the leader. It launches its own GLM rounds (`--effort max`, one
  worktree each, `--label` named by purpose), reviews their diffs, runs their owning gates with
  `tools/gate-batch.sh --round-ledger`, and commits to its own branch. **main moves only by the leader**, which
  re-runs the landing gates under its ledger.
- Round loop: `just mac-static main` (≤ 1 min) before a round reports.
- **Express vs train.** A branch whose `just affected --narrow` set is small or disjoint lands alone when green:
  decision, serve, hf, vision seat, tools. Branches touching `crates/gpu`, `crates/models` or `crates/placement` (77–120
  gates) ride **one train** (branches W1-R1/R3, W2-pfcopy/lever 3/capsync) when two or more are green. The train cuts
  at a time the leader announces to both workers a session ahead.
- **Box.** Functional gates take any idle card. Timed numbers are the leader's, in sittings under a hold
  (`/root/bloomery-<owner>-hold`), each ≤ 30 min with its card. A worker asks the leader for a sitting. Box jobs over
  30 minutes (downloads, R-b batches) need the user's approval.
  - The MiMo MOPD download (170 GB) is running under the user's go (2026-10-07).
  - The RL file is on the box already.
- **Coverage table up front.** Every feature round reports placement × model × binary on/off. The leader tells the
  user every off cell in the landing message.
- Each landing message also states the files touched outside the model's crate (model rounds) and the gate wall.

### 0.2.7 cut criteria

- the cleflayout fix;
- V4.1 vision in the server;
- the second decision model;
- pfcopy levers 1–2 with a timed A/B;
- MiMo through R4 (first e2e, all host experts) at least;
- then the user-facing pass and the tag.

MiMo R5–R8, the levers 3–4 and the fixture tier may land later in the line.

State on 2026-10-08 07:00 (main `d78c38d6`): the cleflayout fix, V4.1 vision in the server (`--mmproj`), the second
decision model (lev) and pfcopy lever 2 (timed: pp4096 +3.2 %, under its band; cause below) are on main. Open: MiMo
through R4 (worker1's train 2 carries R3a and the lifts), then the user-facing pass and the tag.

### What the 10-07/08 night left (leader — train 1 `68c0c067`, 143/143 green; train 2 running)

**leader**
- visseat2: the FAIL-first of `mmproj_the_placeholder_expands_to_the_span` was not run (rc 75, both cards held by
  train 2); rerun on the mutant tree after train 2. XS.
- visseat2: cuda-core 0.3.1 `DeviceBuffer::zeroed`/`from_host` allocate on the thread's current context but record
  `stream.context()` → nvlabs-ledger row 41; `serve_seats/ds41.rs` `on_encoder_card` is the workaround, removed when
  capsync binds at allocation. S.
- visseat2: `encoder_seat` (`serve_seats/ds41.rs`) and `seat_of` (`gate_ds41_serve.rs`) are two copies of one rule →
  one owner in the lib. S. The card-name token `.replace(' ', "_")` in five places → one helper. XS.
- visseat2: `--place a` with the DSpark draft on the 3090 puts the encoder beside the draft with no fit check. S.
  Loading the encoder after the model costs ≤ 1.1 s a start [derived] that overlap would save. S.
- No gate builds the release feature set (`glm5next,clef,vision`); a weekly item would close the binary cell. S.
  README.ko.md vision and lev rows (the leader writes Korean). XS.
- decidelat (design, 2026-10-08): R0 decidemeasure → R1 resetzero (−3.3..−3.8 ms) → R2 hosthead2 (head 22–28 → 5–8
  ms) ∥ R3 decideprefix (36-id prefix, −8.7/−22 ms) → R4 card head only on R2's residual → R5 schema-first opt-in.
  A6000 103 → ~69 ms, 3060 225 → ~165 ms [derived]. After train 2. M.
- T: `tools/gpu-gate.sh --cmd` (lev-dump.sh symlinks itself into `target/release` to take the card lock). S.
- T: `just records-refresh` plans `tools/flow/plans/ds41-p*.rec` from live MemAvailable (the same code gave three
  different plans); pin the planning machine's memory figure. S.
- T: gate-paths rows for `gpu-mimo2/**`, `app/arch/mimo2/**`, `models/**`, `model/lib.rs`, `gpu/fault.rs`,
  `flash_gqa`/rope, `host/swap_source.rs`, and worker2's nvtier patch. S.
- e2eharness: the named-tie path (second → tie_numbers → tie_allowed) never fires on any recipe set (0 ties
  measured), so its mutant stays green; needs a forced-tie arm or a tie set. S.

**worker1**
- `BreakEven` lib test repeats the qwen38 seat's rate literals. S.
- Stem/req/opt/required tables duplicated between `glm5next` and `mimo2` `roles.rs` → one lift. S.
- e2e harness conversions next: qwen4exp (−205 lines; a short tap becomes a named panic), qwen3moe/qwen35moe (their
  rel/quant_gap differ in algorithm: rename, not merge). S–M.

**worker2**
- A contended load picks a lighter Qwen3.8 prompt plan for the whole process: the lane probe at load sets m*, a probe
  beside another load reads low (7.4 vs 20.6 GB/s), and the process then admits ~30 % fewer experts (4,095 vs 5,805
  at 4096) for its life. The sitting runner tags it [probe-off]; the engine does not correct it. Derive among:
  re-probe at the first prompt call, max of N probes, a quiet probe point the engine controls, or the call's own
  measured copy rate updating m*. S–M.
- `pickrate` (next pfcopy lever): pfcopy lever 2 gave +3.2 % because the pick's copies run at ~15 GB/s through one
  staging thread (~24 ms a layer); N copy threads at the lane's 20 GB/s ≈ −0.29 s at pp4096 (+9..+10 %), −51..−57 ms
  at Q4 512 [derived]. M.
- iqtile follow-up: `tile_units` IQ rows in `crates/model/src/ops.rs`. S.
- pickrule: the triple measured pp4096 −399 ms (−12.8 %) but pp512 +57 ms slower; redesigned (τ a per-width level,
  0.125 µs × card picks); implementation running. M.
- nvtier: R2a held until R2b (the paged plan's union reads twice until the host-leg wiring). R3 sitting approved by
  the user (2026-10-08, ~25–30 min, R0's 20 s re-measure inside). The default at small RAM (max arena when room < ½
  host-leg bytes) trades pp4096 610–700 → 390–430 for decode 13–19 → 26–29 [derived]: the landing states that cost in
  the coverage table and the README limits.

## After 0.2.9 (10-10, leader — train029a: worker2's binslots chain, w1train, hostfloor, poolret, packsched2, prefill1, stepsim, sit3090, hfarch, nofixture, mixfix)

### What servestop left (worker1)
- servestop F4 design (a′): each seat names q = its checkpoint spacing (4096 on Qwen3.8/GLM), a quantum grid at
  absolute multiples, a cut-vs-whole gate per seat; GLM first, Qwen3.8 second, V4.1 excluded (CED holes). A decision for
  later.
- `keep_alive`'s own 400 for an unreadable request is outside `api::Answers` (~3 lines).
- `tools/spawn-allow.txt:12`'s reason for `decide.rs` is stale (1 line).

### The unitier R1 probe (worker2)
- Unified tier (0.2.9), worker2's R1 probe (10-09, functional, A6000 plan a 27G, arena 23.5e9): the paged plan's 72–74
  ms pass against 31.7 ms arena-0 is first-touch NVMe fills (5,194 fills, 16.3 GB, 1.0–1.1 ms each, O_DIRECT, ≈ 55
  ms a pass), not the drops (drop-off −3..−4 % p50, ≈ 0 mean). On a host with RAM to spare an arena fill could
  come from the page cache (`BLOOMERY_NVTIER_READ=buffered` exists; `buffered_reads=0` there). Price it on the depth
  runner's fresh-process window. S–M.

### What loadonce2 left (worker1)
- `check-recipes` rule: a recipe that redirects `gpu-gate.sh`'s stderr copies its `waited N s` line (loadonce2 found
  `gate-gpu-ds41-chat`'s 418 s row held 329 s of hidden V4.1 load-lock wait; that row dropped from `gate-times.tsv`
  10-09, backup `gate-times.tsv.bak-20261009-chatwait`).
- Load-once follow-ups: V4.1 `PREFILL_GROUP` has no runtime setter (`body.rs:275`), the lookup draft has no detach
  (`drop_captures` `pub(crate)`); each ~15 s a load.
- `state_back.rs:94` compares card counts, not names (a swapped card at the same index passes); `:79` the
  poisoned-mismatch text names one direction. XS each.

### What q38rtrace left (worker1)
- `route-trace-chat` / `route-trace-chat-q38` take no card gate lock (the driver is not `gpu-gate.sh`); worker1 held the
  A6000 lock by hand for the 10-09 recordings. Route them through `gpu-gate.sh`'s lock. XS–S.
- The `route-trace-chat` driver, a witness: at place a the host set is unpinned, and a concurrent big load evicts it
  silently (10-09 q38-stream3-4k: RSS 64 → 20 GB, majflt 590K → 953K, shard residency 53 % → 6.8 %, req
  ms/position 62.2/28.0/56.0 against d2's flat 18.7). Print shard residency and majflt at start and end of each request
  in the driver; its routes stay valid (greedy), its walls do not.
- `route-trace-chat`'s driver applies the template without `chat_template_kwargs` (thinking stays the template default)
  and a prompt row is one TSV line ("\n\n" becomes one space): a recorded trace of a thinking-off stream is not that
  stream. S.

### The stepsim evaluator (lead)
- stepsim evaluator: the `readme` preset's default hit 0.645 contradicts the README row (86.3 predicted vs 60.71); hit
  0.20–0.25 matches (synth-inversion Phase B). Fix the preset after Phase B; `server` 0.655 is a prose replay,
  unmeasured.
- stepsim evaluator, found by three Phase B synths (bytes, overlap F3, residency): `calibrate()` (`q38_step.py:812-834`)
  re-solves anchors (verify_row_frac on every machine; layer_extra_us, union_c_us on common-5090) under a scenario's
  `--set` unless the anchor itself is set, so byte/union/draft overrides get absorbed (5090 b1/L1 read −0.5/−2.6 %
  instead of +0.7/+4.2 %); and lat = anchor − bytes/bw_a6000 makes a byte cut alone read as a slowdown. Fix: a
  scenario-vs-correction flag (anchors solved once at today's constants). S.
- stepsim evaluator: the `readme` preset is a one-request model of a two-request row (README decode 60.71 = 2 requests
  summed; reproduced only at hit ≈ 0.24). S.
- stepsim evaluator: measured A6000 verify cost(k) 16.8/25.5/29.8/33.7 ms (`tape028/stream-a.log:57-59`) is
  front-loaded, the model is 2.7 ms short at w2; one hit for all depths; no fresh/chain per-request rows. S.
- stepsim evaluator: the lowhost preset (core_dram_gbs 12 assumed) is not a weak host. S.

### The expfast probe program (shelved)
- `discover/expfast-report.md` §7, the expfast probe program (shelved, open after the cut): R1 probe lever rows
  (`Class::X`, `at_main_probing`; only with R4), R2 `STEP_TRACE` (M, after q38rtrace), R3 runtime arms + `Body38`
  `StateBack` (M, after loadonce2/levphase2), R4 `probe.rs` injectors/idealizers (M–L, `crates/gpu` → its own
  train), R5 `card.py` probe/batch/look (S–M, Mac, no collision), R6 `exp-batch.sh` v1 (M, after packsched2), R7 pool
  honours affinity (S), R8 ROUTE+PRETOUCH (M+M), R9 remote fixture runner (S; fixture routers are random, so E3 decides
  no routing term), R10 scoped leases + A/A (M; the user's decision, after R4).

### What serveapi left (worker1)
- serveapi tracker rows (worker1 10-09): llama-server sampling fields we cannot honour (samplers, `typical_p`,
  `mirostat`, `dry_*`, `xtc_*`, `top_n_sigma`, `dynatemp_*`) are still silently ignored — a refusal-rule violation. M.
- `n_predict` < -1 silently → -1 where llama-server 400s. XS.
- tokenize's `content` of another type read as "" (1 line).
- `anthropic.rs:163-170` dead arm (3 lines).
- `tests/sampdraft.rs` Hold/Held duplicates `mock::Hold` (~60 lines).
- `anthropic.rs/responses.rs` native fields not swept by the typed reads. S.

### What quantwide, r4glm and k1iq3s left (worker2)
- GLM-5.3-Flash `UD-IQ4_XS` (157 GB, the file of a 10-09 X post: 5090 + 128 GB) does not load: routed gate/up are IQ3_S
  in 41 of 43 layers (IQ4_XS 1, Q3_K 1), down IQ4_XS 39 / Q6_K 3 / Q4_K 1, output Q6_K; every other tensor equals
  UD-Q4_K_XL (headers read 10-09 from the HF shards). IQ3_S has no activation format (`crates/gguf/src/quant.rs:1162`
  → NoActivationFormat), and GLM's card expert dispatch takes only Q4_K/Q5_K
  (`crates/gpu-glm5next/src/ffn.rs:536-570`). Needs: an IQ3_S host qdot kernel + activation format (S–M), card sel
  kernels behind one common iq dispatch (lift Qwen3.8's, M), and the prompt GEMM rows; on a 128 GB host also a GLM NVMe
  tier (unified tier, L). Expert bytes a token 0.77× UD-Q4_K_XL [derived: (2·3.44+4.25)/(2·4.5+5.5) bpw].
- `docs/models.md:40` says `UD-Q3_K_XL` does not run yet; README:45 and the 0.2.8 A6000 table run it. Stale line. XS.
- quantwide1 (worker2, opus, `specs/worker2/quantwide/report.md`): 35 of 489 serving files load (repo-weighted 17.0 %).
  Family ports alone → 42.7 %. Order R0 (hotfix) → R2 qwen3moe port → R3 qwen35 port + nextn Unused + shexp join
  → R4 GLM card-or-host rule → K1 IQ3_S host (with R4 loads GLM UD-IQ4_XS = the X post's file) → K2..K10. Next
  round after tag: R4+K1 first, R3 parallel.
- `README.md:45` "BF16 tensors are not loaded" is stale.
- gguf `lib.rs:781` q8_K 296 B (ik) vs mainline 292.
- gguf `lib.rs:898-910` `strict_tensors` ignores type sizing for Q4_0/Q4_1 (opens 24 bartowski GLM files, draft off).
- qdot `lib.rs:2126-3180` ~1,050 lines of V4.1 card-rule twins only gates call (wire or delete).
- Four duplicate type lists (`swap38.rs:32-38`, `qwen35moe/place.rs:114-125`, `card38.rs:301-380`, `TYPE_PINS`).
- Type id 41 clash: ik Q1_0_G128 vs mainline Q1_0.
- quantwide next (worker2, Sonnet, base main `eb41626d`): r4glm (`coverage.rs` GLM routed arm →
  `routed_unrun(card_routed)`) express first; k1iq3s (IQ3_S host: gguf grid + dequant, qdot AVX2 + mirror, ik refs,
  `iq3s-rate.card`) in parallel; R3 after r4glm. X-post file (GLM UD-IQ4_XS 156.8 GB, 50–65 min download) needs the
  user's OK (box job > 30 min) — ask in the morning; cheap shard-head --plan first.
- r4glm: GLM `UD-IQ4_XS` is host-only in every trunk MoE layer and GLM has no NVMe tier (`expert_nvme_tier` only in
  qwen35moe/qwen38 seats) → 156.8 GB must sit in host RAM: loads on the box (263 GB avail), refused by name on the
  X-post 128 GB machine → the X reply also needs the GLM NVMe tier (placement, roomone's area; unified tier goal).
- r4glm docs drift: `gpu-glm5next/src/swap.rs:16-19,38-43` (no Q3_K stack — false), `models/src/need.rs:298`
  `RoutedFormat` wording, `coverage.rs:39-40` `Glm5nextBody` doc, `shared/glm5next_tier.rs:106` `Shape::read` Q6_K-only
  host downs.
- r4glm next blockers: BoldingBuilds IQ3_XXS and ggml-org Q4_K on BF16 attention/hc pins.
- k1iq3s (worker2, done 00:1x): `29e05499` on `eb41626d` — gguf `IQ3S_GRID` + `dequant_iq3_s` + activation
  IQ3_S→Q8_K; qdot AVX2 dot + mirror + tiles + dispatch; `tools/ref` `iq3s_ref`/`iq3s_rate` + `dequant_ref` `types[]`;
  unsafe-ratchet qdot 102/56→109/60 PIN; Gate A = mirror (m1 red), Gate B = ik `DequantizerIQ3S` 0 ULP 64/64 (m2 red,
  A green), tile m3 red; ptx-scan `gate_e2e` identical. Landing step (worker2): refset `arch/dequant.rs` BUILD pin
  move + `just dump-ref-dequant` + `gate-1-1` + m4, together (`gate-1-1`/`gpu-gemm`/`gpu-iq`/`gpu-iq-sel` refuse
  between). Engine reach: IQ3_S routed stacks pass Qwen3.8/MiMo coverage (AtomicChat, mradermacher i1-IQ3_M) → host
  union; card `CardFormat::of(IQ3_S)=None`. Next train.
- k1iq3s measurement 1 (`iq3s-rate` + `iqhost-rate` rows, ~10–12 min lease) after the binary is on the box: card
  `iq3s-rate.card` predicts 4.6–6.2 GB/s/core at k=4096 (moved down from 5.6–7.6 before any timed run: 48 vpextrd +
  8 vextracti128, 333 instr/block) — under the union break-even 6.2–8.6 → read the fixed term first.

### What packsched2 left (worker2)
- `switch_candidate` rewrites `P_ENV` before its pos check (root of blocker 3, ~3 lines). S.
- `PYBAL` reads `f[8]`/`f[11]`/`f[12]`/`f[16]` positionally (pass `REC_FIELDS`, ~10). S.
- `rec_get` inside `$(…)` dies only its subshell (static name check, ~10). S.
- `mutant_of` does not syntax-check mutants (`bash -n` + py compile, ~15). S.
- ~25 `steal_case` times rows use bare keys. S.
- `fail()` dumps a stale `$out`. S.
- `/tmp/stkeep` + ~60 stray `gate-batch-*` dirs in the real `TMPDIR`. S.

### What hostfloor's window A left (worker2)
- `gate-gpu-nvtier`'s stepunion page-footprint clause counts any mapper's pages: worker2's hostfloor window A (10-09
  20:57–21:04) went red (+8,303 interior pages, at most 0 allowed) while worker1's q38rtrace serve (`--place a
  --cache-ram 0`) mapped the same Qwen3.8 file. Solo (X) in a landing batch, so trains do not see it; a round-ledger run
  beside another Qwen3.8 track goes red. Count only the gate's own mapping (mincore over its own VMAs) or refuse to
  start beside a mapper by name. S.

### The Mac (lead, 10-09)
- `tools/ref/lcpp-warm.sh`'s self-test leaks its Python llama-server stub: 21 alive on the Mac on 10-09
  (`/var/folders/…/lcpp-warm-self-test.*/llama-server -m /m.gguf …`, oldest 1 d 13 h). Kill the stub on exit (trap
  on the captured pid) and add a no-leftover check to the self-test. S. The lead does not kill the 21 by pattern; their
  pids go to a file first.
- Worktree cleanup after the cut: 147 worktrees remain. The Mac disk was 98 % (19 GiB free) on 10-09 ~21:20; the lead
  removed `target/` of 20 finished worktrees (clefvis*, defgaps, fxgen2, gatefix, levphase, loadonce1, nvbase, nvplan,
  paged2r, pagedoff, paghead*, roomneed, serve029*, stepunion, stepunion2, visseat, xdeinit) → 108 GiB free.

### What loadlock left (worker1)
- `visref.sh:56` / `justfile:1896-1897` `dump-ref-visref` takes the lock without `[group('v41-load')]`. XS–S.
- The 16 non-V4.1 `v41-load` recipes carry no reason comment (only `gate_nvtier.rs:54-56` states one). XS–S.
- `gpu-gate.sh:649-650/912-913` comments read V4.1-only. XS–S.
- `gate-batch.sh:1763-1776` checks group↔export but not model↔group. XS–S.
- packsched2's `CHAIN_SOLO_REAL` (`gate-batch.sh:362`) omits the two Qwen3.8 solo-real items with no reason. XS–S.

### What fxoracle left (worker2)
- `flip.rs:139` `tie_allowed` margin ≤ 2·dist always true at top == runner-up; `flip.rs:78-84` gap ≤ err always
  true on a top-k swap (only the cap decides; doc fix).
- `gate_qwen38_serve.rs:3364-3369` FileBound reason contradicts `qwen35moe/fixture.rs:84-89`; `ds41_skew.rs:143-146`
  mistagged FileBound.
- `margin_cap`/`flip_cap` copied (`gate_glm5next_mtp.rs:194`, `gate_qwen4exp_e2e.rs:2405/2432`); tally format copied in
  three gates.
- Refset `family.rs` `runs: Option<fn() -> String>` cannot fail. S–M.
- `dump-mtp.sh:47` hardcodes the real Qwen draft; `gguf-ranges.py` skips array keys.
- `gate_qwen4exp_e2e.rs:606-609` borrows `FREE_BAND` 0.10 underived.
- Refset real-file families identify by path only. M.
- fxr1 (worker2, Sonnet, base `fd8e0bff`, uncommitted): Mac-green; one CPU box job (~5 min) for the fill-digest `PINS`
  row approved 23:0x; then commit on `fxr1`. Lands red on `gate-refset`'s in-place test and `refset-check` until R2's
  dump sitting, as designed (not masked).
- Box handed to mixfix (worker1) first, then worker2's `fxtally` lib gate and fxr4/5/6 phase B.

### What lanex left (worker1; the tracker rows go to the packsched2 owner)
- RT rows wrong — nvtier 92 GB vs measured arena 23.49 GB, `qwen4exp-e2e` ~11 GB low, `iqleg` "both resident" but
  children sequential.
- `PACK_BUDGET` 299,000 B under its stated formula.
- Lane B idles 815 s in phase A (real-tier v41-load fixed to lane A, `gate-batch.sh:2103-2106`).
- The glm serve recipe comment self-contradicts.
- `qwen38-residency`'s `BLOOMERY_CARD=a6000` pin has no recorded fact.
- `gate-batch.sh:357-358` comment names a non-existent `PlanInputs::of` (it is `describe()`).
- lanex dropped (worker1 re-derivation 04:4x): packsched2 already took it; wall = chain 2,348 + X 2,056; the host-byte
  guard closes almost every pair. Wall levers in order: (a) shorten chain items, `glm5next-e2e` (773 s) first; (b)
  fixture tier; (c) X both-card + m items. worker1 next: (a) paper decomposition, then the room round.

### The 3090 sittings (sit3090, nsysgap)
- 3090 M1 (10-09 21:41): K1' 10.59 ms (in band) → slot-lanes design round opens; `leg_us` 10.40 ms above its 8.4..9.9
  band (391 slots) — host leg 5–12 % heavier than modelled; 47.6 tok/s one request at gate
  (`discover/m1-result.md`). rig-log cell to write.
- nsysgap (10-09 22:18, Sonnet, `discover/nsysgap-report.md`): `nsys-bridge.py` gains --post a,b / busy (union) / gaps /
  --joins N / --kernel / summary line / --self-test (22 assertions; 3 mutants each red on exactly its check), registered
  in check-recipes; `q38-3090-nsys.card` reader block rewritten (verify handoff is `ds41_ffn_handoff_10_cols`, router
  `qwen35moe_router_fused_512`; gap term = gaps_ms×1000/48). M2 sitting is now runnable.

### What the 0.2.9 hotfix left (glmarch, clefq3, hfarch)
- glmarch out-of-scope (worker2 10-09): `fetch_to` (`fetch.rs:386-431`) resumes a shorter cached file as a partial
  download instead of checking the `.verified` digest. S.
- glmarch out-of-scope: gate-side `expect_arch` (`lib.rs:196`) needs an Arch-level alias predicate so glm5-next passes
  without letting deepseek4 into ds41 gates. S.
- glmarch out-of-scope: the HF arch check of README `--hf` files. S, after the hotfix.
- glmarch out-of-scope: ik's arch table lacks "glm5-next" (`src/llama-arch.cpp:89`) — keep the old shard 1 for ik
  paths.
- Prevention (hotfix layer ②): a weekly/release check that each README `--hf` file's live listing (size+digest) equals
  the box's /models copy — the stale box copy hid both re-uploads. worker1's hfarch tool is the start; widen it from
  arch to size+digest.
- clefq3 out-of-scope: no test holds body35 `EMBED` = coverage pin (`coverage.rs:1058`, ~15 lines).
- clefq3 out-of-scope: odd-`n_sb` Q3_K/Q6_K embedding passes load, fails at first step (`body35.rs:870`).
- clefq3 out-of-scope: `ubatch.rs:341` calls `enqueue_embed_rows_q4k` directly for qwen3.
- clefq3 out-of-scope: `agreement.md` measured on the old Clef files.
- clefq3 out-of-scope: `elem.rs` and `crates/model/src/arch/mod.rs` have no gate-paths narrowing rows (raw affected
  125–127, S).
- clefq3 out-of-scope, box leftovers after release: `~/repo/bloomery-{glmarch,clefq3,clefq3-base,hotfix,fetchstale?}`,
  `/models/clef-flash-1005`, `/root/glmarch-ff`, `/root/clefq3-out`.
- `gate_clef_serve` loads the 10-02 qwen35-layout Q5_K_M + safetensors `--head`; move it to `/models/clef-flash-1005/`
  Q5_K_M (clef layout, no `--head`), pins re-derived (worker2, after the train). Keep `/models/clef-flash-1005`.

### What nsysgap left
- Mac self-test flakes under load avg 40–84 (nsysgap saw 3 of 5 `check-recipes` runs red on unrelated blocks):
  `q38-3090-server.sh` `B2: prompt_tokens=`, `lcpp-warm` `port0`, `gpu-gate.sh:235` `grep -q` early-exit Broken pipe,
  `stack-watch`/`lease-hold` "is gone". Stub-server waits need a condition, not a sleep; the grep -q pipe needs
  `grep >/dev/null`. S each. Logs: `scratchpad/nsysgap/check-recipes.run{2..5}-flake.out` (copy before the scratchpad
  goes). t3r1fix saw it too: `gpu-gate.sh` self-test flaked 3 of 6 under Mac load (`printf` Broken pipe at `:235`).

### What design-t3 and t3r1 left
- design-t3 (opus, 10-09 22:48, `discover/design-t3-report.md`): L3 warm of the next layer's predicted host experts in
  `wait_go`, CCD-major lanes (`threads::Pool::ccd_map`, `ops::Lanes{Flat,Ccd}`, both `run_group` and `UnionCall`),
  predictor pure in `crates/runtime/src/warm.rs` (reset per request; engine-shaped recall +9–11 pt over the finals').
  Predict 3090 server decode +8.5 % [+5.6, +14.0], --place gate one request +15.7 % [+11.6, +26.5] [derived from Mac
  replays]. Band set by c_hot. Rounds: R1 CCD map + warm routine (M, on fd8e0bff; A/B none, predicted 0) → S-T3a probe
  c_hot (6–8 box min, card `cards/t3-warm-probe.card`; 5–12 µs → R2) → R2 step-port warm + predictor (M–L;
  S-T3b gate predict 10..22 %, S-T3c server 5..12 %) → R3 table in host ledger (S, after roomone/hostfloor). R2 lands
  after levphase2. = the 0.2.10 decode candidate.
- t3r1 committed `959bced6` on branch `t3r1` (base `fd8e0bff`; rebase onto main after this train). 10 files
  +2352/−119; owning 5 gates green (round ledger), 3 ptx-scan pairs identical, 8 mutants red; mac-static/mac-test ok;
  unsafe-ratchet model 117→119/30→31 PIN(2026-10-09); gate-threads gains `--lib`. Report
  `specs/leader/t3r1/report.md`. Then S-T3a probe (6–8 min lease, card `specs/leader/t3r1/cards/t3-warm-probe.card`
  → copy into `docs/cards`) on the R1 bench binary.
- t3r1fix committed `642790eb` on `t3r1` (over `959bced6`): S1–S5 + N1–N11 closed (report
  `specs/leader/t3r1/fix-report.md`); 14 mutants killed; ptx-scan ×3 identical; mac-static ok, mac-test 716/0; round
  batch red=0. New lever `BLOOMERY_HOST_LANES` flat|ccd (default ccd) → R1 can be judged by a same-binary A/B (ccd vs
  flat arms) — required by AGENTS (dispatch path touched; S3/N5 move the split).
- Tracker (R27): the lever reaches `host_tier` through a process-global `AtomicBool` set at main (`set_host_lanes`)
  instead of the `HostRun`/pool constructor — thread it through when R2 touches the step port.

### What roomone left (worker1)
- roomone tip `863614cc` (worker1, branch `roomone` on `ee53e7c6` + rrroom `e772219e`/`84d59d2d`): affected 125/141 + 2
  weekly; needs records-refresh. FAIL-first done (bind glm reserve, declaration, hw hold_card A6000). Pending after
  rebase: anchor-only mutant, `gate-gpu-lib` hold test, qwen38-serve past `46e9bb48` red, GLM e2e/mtp/twocard/serve.
  merge-tree vs `fd8e0bff` conflicts `bind.rs/qwen38.rs/glm.rs` (`4144b1d8`).
- roomone rebased on `fd8e0bff` (worker1 22:5x): tip `a562e31b` (`f1fc06f2`, `014cf537` rrroom; `a562e31b` roomone),
  backup `roomone-pre-fd8=863614cc`. CacheRam keeps `4144b1d8` whole + roomone's checkpoints-inside-need; removed only
  `46e9bb48`'s `a_reserved_need_takes_no_checkpoints_beside_it` (replaced). mac-static `fd8e0bff` ok; box
  `gate-ds41-bind` 19/0 with Compiling. Items 1,2,4,5 → worker1 post-cut round.
- roomone open decision (1): `HostNeed::check` no margin vs `nvme_arena_of` filling room−floor (M, design call).
- roomone open decision (2): other seats/CLIs read room before any hold (ds41 `CacheRam`/`residency41`, `glm.rs:617`,
  `qwen3moe_place.rs:316`, `generate_qwen3moe`/`glm5next`; S each).
- roomone open decision (3): Qwen3.8 seat `--plan` now opens its card (~9 s JIT + ctx VRAM) — behaviour change.
- roomone open decision (4): GLM `Place::machine` public → enforce by type (S–M).
- roomone open decision (5): `gate_qwen38_serve` lacks plan room = load room clause (S).

### What design-t1 left
- design-t1 (opus, 10-09 22:50, `discover/design-t1-report.md`): the tournament's 'h' order breaks a data dependency
  (A's back needs UN(B)); the dependency-correct split re-prices 3090 server pp4096 1,192 → 1,783…2,016 (centre
  ≈1,880) [derived]. `ahead` has no V4.1 caller (GLM's group uses it); `wide38.rs:1942` does not darken a half unit
  (the ring's width test does); no expert-subset union needed. Rounds, all on the train tip after prefill1 lands: R1a
  common pieces no caller (S–M; BatchOrder::Fronts in `sched.rs`, leg unit rows, count scale, xstream share, runtime
  splitwalk rule) → R1b wide38 unit windows, move class (M, ~60 sites) → R1c split walk on (M–L; A/B card
  t1-split-pp predict +36..+47 % prose:4096 A6000) → R2 the walk's price (S–M, only if R1c's untimed arm says
  A-chain binds; +4..+8 %) → R3 T1 with prefill1's return (M). Collides with prefill1 (wide38/xsplit/body38/record)
  and levphase2 (registry phase). = the prompt-side candidate after T3.

### What prefill1 left (worker2)
- `gate_swap.rs:810/715` `staging_threads`/`tids` ENOENT false red (skip NotFound, S): `staging_threads` scans
  `/proc/self/task` and races with exiting threads (ENOENT, rc 1 before s11 on prefill1's m2; base has the same scan)
  — flaky-gate class.
- `swap.rs:3760-3765` pump 256 spins + 20 µs sleep → lane `wait_until` (S–M).
- `lane.rs:400` one `served` counter makes `wait_backlog` count return jobs (per-kind counters, M).
- `body38.rs:3207` first token handed after `stream_end` — overlap the deficit with the handoff (idea, M).

### The tarball pass B (10-09 23:10)
- GLM-5.3-Flash keeps thinking under `reasoning_effort: "none"` (tarball pass B, 10-09 23:10; cause found 10-10 00:15).
  Cause is the model's own template (unsloth shard 1, identical old/new and to
  `crates/serve/tests/fixtures/glm5-chat-template.jinja`): it has NO enable_thinking switch — `<|assistant|><think>`
  always (template line 256) — and its effort header takes low/high, else 'max'. Our `api.rs:2016-2024` maps "none"
  → enable_thinking=false and drops reasoning_effort (llama-server's resolution), so GLM renders "Reasoning Effort:
  Max" + `<think>`: the user asked for no thinking and silently gets max effort. The unit test
  `reasoning_effort_none_turns_thinking_off_on_glm5` (`api.rs:4607`) pins only "none" == enable_thinking:false, which on
  this template is the default. USER DECISION (morning): (a) 400 naming that this template has no off switch (no silent
  failure; may break clients sending "none"), (b) map "none" → the template's lowest effort ("low") with a
  record/warning, (c) leave as llama-server does. Lead recommends (b)+(a)-style warning line.

### The next train (train029b?)
- Next train (train029b?): r4glm `c96d06e0` (`coverage.rs` GLM routed arm → `routed_unrun(card_routed)`; Head pin
  q8_0/q6_K/q4_K; UD-Q3_K_XL passes coverage; 9 CPU/meta gates 9/0; ptx-scan serve identical) + k1iq3s + t3r1 +
  fxr1/fxr2/fxr3 (fxoracle R1–R3 land with R2's sets; fxr3 `314d155b` `site_rel` text-drift test to replace) +
  whatever lands from T1.

### Train shortening: gate-paths (gatepaths2)
- `tools/gate-paths.tsv` lacks narrowing rows for many core files (tracker → worker slot, train shortening):
  `elem.rs`, `crates/model/src/arch/mod.rs` (hotfix: raw 125–127), gpu-gates `tier.rs/flip.rs/act_rule.rs` (fxr3: 98
  for a lib-only add), `crates/model/src/{ops,moe}.rs` + threads `lib.rs` (t3r1: 128, 5,085 s for a ptx-equal move). One
  round derives rows from module trees + which gates exercise each file, FAIL-first by mutation (a row that drops a gate
  catching a planted defect is red). t3r1's drafted rows go to it.
- gatepaths2 (worker1, `6309aac3` on nofixture `490908c5`): reach derivation (`recipes.py` reach), `check-recipes` holds
  every row to it; found 336 gates missing from existing rows (refset clefvis +78, placement +45, `generate.rs` +24,
  serve `build.rs` unmapped); 186 hand-narrowings → named exceptions; 37 new rows. Wall effect 0 [derived] (V4.1 chain
  2,348 + solo pack 2,056 set the 4,577 s wall). Lands after its B sitting (instrument cross-check, ~17 min), in the
  landing after this train.

### The fixture-tier calibration (10-10)
- Calibration finding 2: `crates/model` host tests (`gate-forward`/`attn`/`alloc`) bypass the fence — they opened the
  real V2-Lite in the fixture tier and went green → those greens are real-file greens, not fixture coverage (count
  them so in the comparison). Route `crates/model` tests through the fence or mark them real-file.
- The fence refuses `lev-serve`'s gate-written mock files (`target/lev-serve-gate/{kev,no-decision}.gguf`) → T2 mock
  files cannot live in the fixture tier.
- `gate-gpu-nvtier`, fixture tier: `box.sh` exports the qwen4exp fixture `CARD_BUDGET`, `gate_nvtier` refuses
  `NotActedOn` — pre-existing → worker2 nofixture. The fixture tier run (DONE 00:30): total=136 red=32 (31 logs)
  deferred=78 real_only=30 no_fixture=2, wall 1,080 s (laneA 844, laneB 841, laneX 236). All 31 reds are
  tier-classification gaps, no train regression: 29 NotFixture (real-file kind; list `fx-reds.txt`),
  `gate-gpu-qwen38-residency` (inline exit-66 guard instead of `real-only.sh`), and this one. Next after the fixture
  tier: fxr2 sitting (worker2, started 00:30:54).

### What W3's R8a left (worker3, 10-10)
- **The MXFP4 one-column dot runs under its assumed rate (tracker; profile first).** `qdot-rate` on one pinned core,
  3 rounds (m2-mxfp4-tile sitting, 10-10 04:19Z, loadavg ~13, not a quiet box): `dot_mxfp4_q82x4_avx2` 10.1–10.8 GB/s
  against the 12.3–13.1 the R8 design assumed, and ~5–9 % under ik's `mxfp4_x4_rate` at k = 2048 (10.1 vs 11.1–11.4).
  Still above the 7.8 GB/s break-even, so MiMo's decode host leg stays DRAM-bound and R5 stays next. First step:
  `perf -e cpu-clock` on `qdot-rate`'s MXFP4 rows beside ik's x4 kernel, before any kernel round. The C = 8 tile's
  ratio to the one-column dot is 0.51 (105.0 ns per row-column at k = 4096), so the tile holds; the miss is the base.

### What W3's R9 left (worker3, 10-10)
- **MiMo's default `--parallel` stays 1 (tracker).** The seat serves N resident slots through the common `Slots`
  owner, but MiMo has no one-pass round of several rows, so two slots at the default would only halve each request's
  context. Its default goes to 2, the qwen3/GLM default, once such a round exists
  (`crates/gpu-gates/src/bin/shared/serve_seats/mimo2.rs`, `slots_given`).
- **"No sequence past the plan" lives in three bodies (tracker, after 0210b).** GLM
  (`crates/gpu-glm5next/src/body.rs`, `slots_planned`/`slots_made`), V4.1 (`crates/gpu-deepseek41/src/body.rs`) and
  MiMo (`crates/gpu-mimo2/src/body.rs`) each count the sequences made against the plan's count, and refuse one past it
  in `Slots::new_seq`. It is one rule, so it belongs to `GpuModel::add_slots`
  (`crates/gpu/src/model/slots.rs`), with the planned count given at the load. Size S–M.

## After 0.2.8 (10-09, leader — the post-tag train: paged2, bpslots, levphase, loadchain + packsched, roomneed, stepunion2, binslots)

### What paged1 and pagedoff left
- nvtier columns: the step port's multi-column union (`crates/gpu/src/host/step.rs`, `serve_cols`) reads a paged
  plan's tier ids through the file mapping, not the arena, so a paged plan serves one slot with the draft off and
  refuses a set `--parallel ≥ 2` or draft by name (paged1). Lift: `ExpertStack::matrix` (`crates/model/src/ops.rs`)
  gains the arena lookup, `HostLayer::experts_union_into` (`crates/model/src/moe.rs`) ensures the union's distinct
  tier ids first, `HostRun` passes the arena; bits equal by construction, a MockTier union case against the mapping.
  Part of the 0.2.9 unitier design; then paged1's refusals go. M.

### With rrroom
- `BOX_ROOM` (`crates/gpu-gates/src/qwen38_cards.rs`) and `tools/ref/plan-room.sh` both derive HOST_USABLE − OS_OTHER
  from `crates/placement/src/workstation.rs`: one `pub const` there. XS.

### The paged1 and pagedoff reviews
- nvtier middle band: a room over half the host leg and under its need pages experts with no arena (R1's mapping split; a
  64 GB machine's 58 GiB room). Residency and the column rule both stay as asked there; neither mid vs off nor two
  columns is measured on it. One test-host or box pair under BLOOMERY_HOST_ROOM. S.
- paged-plan box pin: gate_qwen38_serve's paged clause stops at the `parallel` line at `--place gate`, where the draft
  is already off by Gate; the user's case (one small card, place unset → a, the draft turned off by Paged, `load
  draft=off`) has only the test host's log. A box clause at `--place a`, a ~14 GiB room, on the A6000. S.
- paged1 outside items: bp's slot half may over-restrict a paged bp plan (S); generate_qwen3moe drafts unset with no
  arena check (S); the Qwen3.6 seat can page on a small host and should ask paged_columns (S–M); LOAD_DRAFT_OFF38's
  kind doc lists no yield, borrowed or paged reason (XS, next records-refresh).

### The unitier review (worker2)
- `crates/gpu/src/host/swap_source.rs`: `FileSwap::card_bytes` has no caller. XS.
- The serve path prints the nvtier record only at load; a per-call nvtier record (or stats()) for long-lived servers. S.
- The xstream probe prices copies beside union bursts ~1.7× cheap (unitier design). S, measure first.
- `HOST_USABLE` duplicates `HostNeed::check`'s room; one owner. XS–S.
- replan (worker1, design `specs/worker1/replan/design.md` + `levers-census.md`; parked): paste worker1's paragraph verbatim at landing.

### The 0.2.8 release pass
- The #3 fix's pool return costs time where it gains little: on the full A6000 the `call stream end` record times it
  at 0.87 s of a 5,536-token prompt's 4.4 s first token at `--ctx-size 16384` (0.21 s at 538 tokens; `bp` 0.56 s),
  0.19–0.35 s at 40960, where decode stayed in the pre-fix build's ranges; the gain was measured at the RTX 5090's
  card budget. A smaller context leaves the card more experts, so a prompt moves (and returns) more of them. Restore only when the call moved a
  share of the card pool the decode would read (a threshold from the pool's size against the decode's routed set), or
  overlap the return with the first token's step. Release notes and rig-log 10-09#rel028-pass hold the numbers. S–M.

### The Fable reviews of 8f5001a6 (host, plan, serve), routed after the tag

- **nvtier arena floor (host #1a).**
  - The defect: `slots_of` (`crates/gpu/src/host/nvtier.rs:87-99`) refuses only 0 slots. An arena of 1..top_k−1 slots a layer passes the load. Then the first decode step's `ensure` overflows ("every slot is filling: two ensures raced a layer", which is the wrong cause) and poisons the tier `Failed`.
  - When it hits: Qwen3.8 at top_k 10. The band is MemAvailable ≈ floor + 1..10 slot-sets, about 5.7–7.3 GB on the 3090 gate plan [derived], or a small `BLOOMERY_NVTIER_BYTES`.
  - Owner fix:
    - a count floor (top_k, plus the lanes when the machine can run) in `slots_of`/`of_paged`, refused by name at load;
    - `nvme_arena_of` (`placement.rs:2479`) knows the floor;
    - `claim_slots` names "misses > slots in one call" apart from "raced";
    - `NvTierStats` gains slots_per_layer;
    - FAIL-first: a gate_nvtier clause at arena = (top_k−1)·Σslot.
  - Gates: 95 (crates/gpu) or 125 (placement). The paged2 train.
- **nvtier fill vs a reading step (host #1b, structural).**
  - The defect: a lane's victim fill can evict a slot the step is reading when count ≤ the step's ids + lanes. Nothing pins a read slot.
  - 0.2.8 closes the trigger in the seat: a set residency on a paged plan is refused.
  - Structural fix: reading refcount or pin on ensure'd ids.
- **Lane victim fill through the pool's dispatch mutex (host #2).**
  - `NvTier::fill` → `threads::pool().for_each_chunk` runs under the lane's receive lock, so the decode's next dispatch waits on an NVMe read.
  - Fix: read_span on the lane thread, or a lane pool.
  - Add `Pool::stats().dispatch_wait_ns`.
- **Small host-tier items (host #3, #4).**
  - #3: `Body38::stream_begin` drops `call_end`'s error (`body38.rs:3243-3250`).
  - #4: `SwapMachine::boundary`'s early returns consume `end_us` and `call_picked` (`swap.rs:2159-2192`).
- **Checkpoint accounting, one owner (plan F3, serve F6).**
  - Today it is drawn four ways:
    - qwen3/qwen35: a plan reserve;
    - Qwen3.8 (seat reserve since 0.2.8) and GLM: one slot in `CacheRam::of_tier`;
    - V4.1: subtracts 4 GiB it never allocates.
  - Fix:
    - lift to the machine's host reserve row with (slots, has_checkpoints);
    - `CacheRam::of_tier(.., slots)`;
    - the residency38.rs:32-37 doc made true;
    - drop the Qwen3.8 double count in bind.rs:435 once the seat reserve is there.
- **Load check without the arena (plan S4).** Worker2's roomneed (50c71e9c) closes it.
- **Plan S1–S3.**
  - S1: tier `kv_bytes += rows` leaves `headroom_bytes` high by `rows` (`place.rs:408,712,722`).
  - S2: the census context's host bytes vs the room reads.
  - S3: `nvme_arena_of`'s dial is discontinuous at held/2 (0 ↔ room−floor).
- **Serve: ENGINE_STOP vs long prompt calls (serve F4, behaviour).** The prompt walk should read the stop between calls. 0.2.8 fixes only the doc.
- **Serve: halt's error event (serve F5, behaviour).** A stream at SIGTERM ends without an error event or `[DONE]`. 0.2.8 fixes only the doc.
- **Serve: V4.1's `--ctx-size` meaning (serve F8, decision).** ds41 gives 2 slots × the whole ctx; the others give 1 slot. Its `slot_count` should go through `placement::ctx::slots_of`. The user decides.
- **Serve: wrong-type fields ignored (serve F10).** `"stop": 5` and `"stream": "true"` are ignored. max_tokens vs max_completion_tokens precedence: check against llama-server.
- **Sampler factory's Err arm falls back to argmax (`bind.rs:215-224`).** 0.2.8 refuses non-finite input at the API. The arm itself should be a named error.
- **Serve suspects.**
  - S2: GLM's set-ctx refusal does not name NextN bytes.
  - S3: assistant `tool_calls[].function.arguments` reach the template as strings.
  - S4: a mixed round's single pass row bypasses the width chooser (`worker.rs:748-750`).
- **Release check (serve §4).** `tools/release/build.sh` asserts every bug-class commit is an ancestor of the tag, by `git merge-base --is-ancestor`. This catches the paged2-not-in-RC class.
- **bp paged plan (serve F1).** 0.2.8 serves one slot on a bp paged plan. paged2's 9c34cd76/bee691d1 (PagedAt.together) lift it.
  - Note: R1 stepunion2 (worker2) already carries the claim_slots split: a call asking more distinct ids than slots is refused by name before any claim. Still open: the load-time floor and nvme_arena_of.
- **Slots: one KV pool (user, 10-09).**
  - Today the seats split `--ctx-size` statically among the slots: 2 by default, 1 on a paged plan and on a set ctx with no `--parallel`.
  - llama-server's unset `--parallel` is auto: 4 slots over one unified KV pool, its log reading "setting n_parallel = 4 and kv_unified = true" (llama.cpp #17989).
  - Ollama is reported to pick 4, or 1 under memory pressure.
  - A shared pool would drop the static split's loss. It is a candidate after 0.2.9, needing a design round.
- **The 2-slot plan's floor fallback (0.2.8 seatfix):**
  - with the default slots, a HostRoomFloor at 2 slots re-plans at 1 (from=paged);
  - qwen38_place.rs's offer plan has no checkpoint reserve, so on a floor-edge host the offer passes and the load refuses (seatfix out-of-scope #1, 95–129 keys);
  - CacheRam/residency38 still double-count checkpoint_bytes(1) beside the seat's reserve (seatfix #2).

## Top priority: the common-machine gap (GitHub #1, the user, 2026-10-07)

A user measured bloomery 0.2.5 against Strata on one machine and one file: RTX 5090 32 GB, Core Ultra 9 285K (AVX2 +
AVX-VNNI, no AVX-512), dual-channel DDR5, 196 GB, WSL2; Qwen3.8-Flash-Next UD-Q4_K_XL; MTP on; greedy chat, thinking
off; 256 tokens; medians of 3. Strata is ahead 1.6–2.0× on decode (79.0 / 108.5 / 86.4 against 48.8 / 53.0 / 47.4
tok/s at a short, ~3.8K and ~29.6K prompt) and 3.8–7.1× on prefill (1,554 / 2,779 against 407 / 390 tok/s; first token
2.4 / 10.7 against 9.3 / 76.0 s). The machine is the common shape: a strong card and link, a weak host (about half our
147.7 GB/s [derived from the DIMM count]). Our engine was tuned on the opposite shape (8-channel host, PCIe 4.0), so the
goal is one rule that picks per machine from numbers it measures, not a second hard-coded shape. Strata's numbers stay
out of our tables. Sources: the lead's specs `strata/report.md` (agy, Strata `82f46a8c`, mechanisms re-read by the
lead) and the Sonnet cross-check round.

What the code shows (Strata, re-read by the lead):
- Prefill: from a 1,024-token chunk on, every expert the card does not hold streams through a card ring and runs as a
  card GEMM; the CPU computes none (`src/prefill/prefill.cpp:99-115`, `:2540-2572`). Chunks reach 8,192, so the ~60 GB
  stream is paid once per chunk; that is why its rate rises with the prompt.
- Decode verify windows: a share of each layer's distinct missed experts (0.55, scaled by an H2D probe) is read by the
  card over PCIe while the CPU computes the rest (`src/program/generate.cpp:548-551`, `:2355-2368`); misses are read
  once for all rows (`src/core/expert_source.cpp:2620-2650`).
- Draft width: chosen each window from measured round costs by size and an acceptance EMA; no draft unless it beats
  plain by 5 % (`src/spec/controller.cpp:35-55`, `src/spec/draft_policy.cpp`).
- Cache: seeded from an offline profile; every slot adapts, up to 96 swaps every 4 rounds.

Ours: the prefill's host experts run on the CPU, which is about 2.5 ms a token on that host and grows linearly. A
4-row window is fixed, and `Gated` (`crates/runtime/src/gate.rs`) has no caller in the Qwen3.8 seat. Half the card set
is pinned by id prefix (`mid-p57`). The residency clock counts passes, not tokens. The draft holds 933 card experts,
17 % of that card's set. The MTP gain on chat is mostly the genre: our +31…+52 % rows are prose (E = 3.0–3.7), our
chat runs E = 2.17–2.46, and our own W 2.07–2.25 gives −4…+19 % [derived]. The host share of W on his machine is the
second term. His `/metrics` (asked on #1) settle E and W.

| # | Track | Size | Band [derived] | State |
|---|---|---|---|---|
| G1 | Expert stream, one common owner: a prompt ubatch streams the non-card experts to a card ring and runs card GEMMs, with the host computing a balanced share so both finish together; the threshold and the share come from a load-time H2D probe and the host's measured rate | L | Qwen3.8 at ~4K on the 5090 407 → ~3,700 tok/s ceiling (4096 / 1.1 s), on our A6000 7.4 → ~1.6 s an ubatch; card GEMM not counted, and on his host the staging copies and the CPU share draw on one DRAM | design round `xstream` |
| G2 | The same owner in decode: the card reads a probed share of a window's distinct misses over PCIe | L | miss term 1.25–1.5× on a Gen5 link | in `xstream`'s design |
| G3 | Draft gate and width: wire `Gated` into the Qwen3.8 seat and CLI, and cut a window at a draft probability floor or by a measured cost per width; serve prints the windows' E | S–M | +3…+10 % on his machine's chat, 0 on our prose | round `draftgate` |
| G4 | Residency: count tokens, not passes; un-pin the id-prefix half; size the swap cap from the link | M | hit +2…+4 points | round `resclock` |
| G5 | Rulers for the common shape: a chat-corpus arm in `depth-qwen3moe.sh`, and a "common machine" arm on our box (card budget at his 5,482 experts, host threads capped); read E and W on English chat | S | — | round `chatarm` |
| G6 | A lighter draft (its 2.91 GB back to target experts) | M | +450–600 card experts on 32 GB | after G3 |
| G7 | AVX-VNNI host kernels | M | prefill share only; decode 0 | after G1 |
| G8 | drafted ≠ plain: verify row 0 differs from the plain step by ≥ 0.44 logits at the first divergence (Q4, row 0; Q3 rows 1); the README / `generate_qwen3moe.rs:164` equality claim is false on both files | S–M | — | worker2, opus narrowing |

### The 0.2.6 release: IQ quants and the two-channel host (the user, 2026-10-07; shipped as v0.2.6, open rows moved into 「Release 0.2.7」)

The user: these two lead and go out together.

**Schedule (the user, 2026-10-07 08:10: gatewall first; everything, prefill included, done before 15:00; Claude
rounds allowed freely).** One release train instead of a batch per piece (every `crates/gpu` piece selects the same
~120 gates):
1. iqwire lands alone when its batch ends (~09:00).
2. gatewall (opus `gatewallr`, worker2): lane-A work stealing, per-family arch rows and a `weights.rs` row, every
   functional 3090 pin that is not a public-number fact converted to `any`, AGENTS.md's card paragraph. It moves
   every key, so it lands alone, as soon as it is green.
3. Rounds on `relbase` (main + iqwire + wslfix6b): xstream R2+R3 (`xstream23`) and the profile seed
   (`resprofile`), both opus.
4. 11:30–12:30 sittings on the round trees, the decisive one first: xstream-pp, then the decode cards (resclock,
   draftgate, the wslfix6b A/B).
5. 12:15 cut-off: every piece Mac-green with its owning gates green on its round ledger: wslfix6b, resclock2,
   draftgate, xstreamrule, xstream23, resprofile, ple64r, q3seat. A piece that misses it goes to the next release.
6. One train branch in that order, the check scripts, `records-refresh`, one union batch (`--ledger`). Land all
   (~13:45), release notes, tag (~14:30).
- **IQ quants:**
  - iqwire (Qwen3.8 UD-Q3_K_XL: IQ3_XXS/IQ4_XS gate·up, IQ4_NL down, on the card and the host; landing batch
    running).
  - The Q3 serve-seat refusal (worker1; `Violation::CardOver` in `crates/placement`, the drafted gate plan, 8044 B).
  - ple64 (the 28.8 GB PLE table placed by host room, so a 64 GiB host loads the Q3 file).
  - The iq4xs maddubs saturation stays ik-faithful, banded by its clause.
- **Two-channel host** (rows G1–G5 above), each judged on the common-machine arm as well as our own:
  - G3 draftgate (width by cost, the gate, common across draft families).
  - G4 pieces 1+2, round resclock2: the token clock, and unpinned by default. Replay at a 22 % card share: +4.5…+9.9
    points of hit, decode +2…+4 % [derived]. Piece 3, the engine's own routing profile as the seed: +19…+47 % decode
    on that machine [derived]; the user chose (2026-10-07): the file lives in the user's cache dir (`~/.cache/bloomery/profiles/<model key>`), on by
    default (`BLOOMERY_RES_PROFILE=off` turns it off), one file per model file shared by every seat. It touches
    `host/swap.rs`, so it opens after wslfix6 lands.
    It is the retired corpus-learned list's idea with the in-sample defect removed (the engine's own routing, scored
    held-out). Its remaining risk is that list's: a profile learned on one genre seeding another.
    The cross-genre replay (round `profxgenre`, V4.1 traces prose/code/korean/chat, 16 learn→score pairs, shares
    18 % and 22.3 %, report in the leader's `specs/leader/profxgenre/`): 15 pairs clear the id prefix by +6…+58
    points static. One is below beyond noise: a mixed chat profile on code, −3.1/−3.3 static, −2.2 after 96 tokens,
    −0.7 after 672 (the lead recomputed the static cell independently: 16.3 vs 19.4). The cause is the genre mix in
    one file, not the sample size (chat's code requests alone give +11.8 on code). Neither partial fill (any f) nor
    decay toward recent use (any half-life) clears it.
    **Decision (the user, 2026-10-07): default-on stays; the gate is re-pinned** from "never below the id prefix" to
    "never worse than the measured worst-pair loss": a regression catcher with a `PIN(2026-10-07)` attribution, the
    derivation from that report, and FAIL-first from a deliberately mixed smoke pair. Public rows say "after N
    tokens of own use, held-out".
    Gap: all of this is V4.1. Qwen3.8, the #1 reporter's model, has no second-genre trace. Closing it takes
    `BLOOMERY_ROUTE_TRACE` in the qwen38 seat (resclock §8.2, S) and one chat dump; the piece 3 round carries it so
    the gate covers q38 too (the gate refuses a family with fewer than two genres).
  - G1 phase 1 (xstream R1 rule → R2 lane → R3 Qwen3.8 wiring → R4 sitting): pp4096 +85…+180 % on our A6000, about
    +380…+480 % on the common-machine arm [derived, `xstream` report §3.2, §6]. R2/R3 open after wslfix6 and iqwire
    land (`host/*`, `body38.rs`).
  - G5 rulers (chatarm).
- G2 (decode misses over PCIe) is out of phase 1: about 0 to negative on PCIe 4.0, +8…+15 % on his machine [derived].
- Also in: the 0.2.6 watchdog (wslfix-watchdog). The release asks the #1 reporter to re-run his table on the
  candidate.

## Direction: development speed first (the user, 2026-10-06)

Decisions of 2026-10-07 (the user: "proceed with the recommended defaults"):
- **P4** (clef/qwen3 serve gates to weekly): no, until the wall is re-measured with gatecut in.
- **gate_glm5next_e2e PP list:** no cut. 7, 8 and 9 are a chunk short, whole and one past it (the list's own doc,
  `gate_glm5next_e2e.rs`), so they are distinct boundary cases, not one path proven four times.
- **Kolibri-1:** flagship Q4_K_M + host tier + residency on the A6000 (Q3_K_M whole-card also lands); oracle by
  porting `build_kolibri1.cpp` into an ik tree; Q2_K refused by name in v1.
- **MiMo-V2.6-Flash:** the MOPD checkpoint; all experts on the host first, then card experts; one nextn layer first.
- **Model downloads** (MOPD ~170 GB, Kolibri 37.5 + 47.5 GB) and the llama.cpp mainline re-sit at b11443 are box
  jobs over 30 minutes and wait for the user's approval.
- **Per-step sync sweep:** not now.


Whether development slows down or speeds up depends on code quality, so quality work leads, ranked by how much it
cheapens the next change. Speed and coverage ride the same lever, one common owner per shared concept (AGENTS.md
"Common code first"). The lead tracks these per landing:

| Measure | Now | Way |
|---|---|---|
| Timed gate recipes, sum of last-5 medians | 203, 248 min (`gate-times.tsv`) | down |
| Recipes a `crates/gpu` change selects | 77–119 | down |
| Gate wall of one landing | serve union of 6, 1,770 s (0.2.5) | down |
| Files and lines a new model or format touches outside its own crate | baseline from the GLM-5.3 and Qwen3.8 landings (kolibri1/mimo26 design) | down |
| Rounds lost to a wrong premise or a regression | counted from round reports | down |

Order:
1. **gatecost** (GLM census, running): duplicate clauses, repeated loads, over-selection, and the structural cut
   behind 77–119. Implementation rounds follow its ranked list. Every merge names the gate that still pins each
   contract.
2. Then the files a new model touches outside its own crate. Next are big files by owner (R15), never a kernel or a
   `#[target_feature]` body (R12).
3. **Next models** (the user). Order:
   - Mistral Large 4 "Le Chonk": passed until its open weights are out (due by the end of October; the user,
     2026-10-07).
   - Xiaomi MiMo-V2.6-Flash (`mimo2`, in llama.cpp mainline).
   - Then Aleph Alpha Kolibri-1 (`kolibri1`, a patch beside its GGUF upload, not in mainline).
   - The design reports `mimo26` and `kolibri1` are in. These attachments are also the test of the
     files-outside-its-crate measure.
4. The IQ stacks (iqtrain → iqwire → iqoracle) open Qwen3.8 UD-Q3_K_XL. They are also the kernels the V4-Flash port
   needs (IQ3_XXS + MXFP4).
5. The llama.cpp b11443 speed changes (GLM rounds `lcpp-cuda` and `lcpp-host`). Mainline now runs GLM-5.3 and
   Qwen3.8 MTP, so those two bench rows re-sit against mainline, not a PR branch.

- **Functional gates are card-agnostic** (the user via worker2, 2026-10-07: "the 3090 basis exists mainly to write
  benchmark numbers in public documents; for general gates avoid a specific card and optimize for resources").
  A gate runs on any card it fits, picked by availability. Card-specific plans and pins (`--place gate`, the n3090
  rows) stay only where a public 3090 number is produced. The iqwire batch's remaining wall was the 3090 lock
  (lane A 1,363 s of `gpu-gate.sh 3090` v41-load items, lane X 3,345 s mostly `BLOOMERY_GATE_CARD=3090`, 295 s
  balanced). Order: gatewall's census of card-pinned gates (the fact that pins each, whether a per-card derivation
  replaces it) → one round that converts them and moves AGENTS.md's "the 3090 is the gate-and-build card" line.
- **Gate wall from the iqwire landing batch** (worker2, 2026-10-07; two S items, they move every ledger key, so they
  land between batches):
  - Lock waiting, not running: at 74 of 120 items lane A (3090) had run 2,825 s and waited 2,433 s on the 3090 gate
    lock behind other tracks (`gate-gpu-qwen3moe-rope` waited 726 of its 730 s); lane B waited 1 s. `gate-batch.sh`
    moves a lane-A item to an idle A6000 while the 3090 lock is contended and no timing lease is held, the rule
    `BLOOMERY_GATE_CARD=any` already applies per run.
  - Narrowing over-selects: `crates/model/src/arch/coverage.rs` and `arch/qwen35moe/mtp.rs` map to `*`
    (`tools/gate-paths.tsv:68`), and `crates/gpu/src/weights.rs` has no row. Map them by the family that reads them,
    and give `weights.rs` its row. (iqwire moved kernels, so its full list was right; the `*` rows widen every later
    coverage or mtp change.)
- **Work environment audit** (envaudit, 2026-10-07, the user: "what would a senior Rust/GPU engineer expect";
  lead's specs `envaudit/report-opus.md`). Linking is not the build cost: 138 warm bin builds in trainf took 284 s,
  and the linker is already LLD. The cost is `bloomery-gpu` compiled 6 times per batch, at 134–149 s each.
  - Build variants (XS): `crc32fast`/`indexmap` resolve to `[std]` in some builds and `[default,std]` in others, so
    `bloomery-gpu` and its cuda-* chain build in 3 variants. One edge in `crates/gpu/Cargo.toml` fixes it (branch
    `featedge`, ptx-scan pair running). It avoids 51 compiles in 95 clean batches [derived].
  - cargo-oxide `test` vs `build` rustflags (S fork + M pin move): `passthrough.rs:97-101` gives `test` CargoSelected
    and `build` ReleaseLike, so every test gate rebuilds the whole graph. It avoids 27 compiles. An upstream candidate.
  - A prebuild phase in gate-batch (S–M, after the edge): one build per feature set before the lanes start. It ends the
    cross-lane build-dir lock waits (trainf lane A 427 s; 207 wait lines in 82 batches).
  - Measure `bloomery-gpu`'s codegen (94 % of the unit): host LLVM or device PTX. If device and single-threaded,
    splitting kernels across device crates is the lever (L).
  - compute-sanitizer arm (S–M): memcheck/racecheck/initcheck/synccheck on `gate_kquant`, `gate_iq`, `gate_cand`,
    `gate_hc_gated` in an own remote dir, with a planted-OOB FAIL-first. No file:line yet, because the JIT load passes
    no line-info option and the PTX carries no `.loc`. Fixture e2e arms after R3.
  - Fuzz targets (S, Mac): cargo-fuzz on serve `http::read_request`/`read_chunked`, `template` parse, gguf
    `parse_header`, tool-call parsers. Two defects found by reading are in round `inputfix`: the chunked-size overflow
    (`http.rs:198`) and unbounded nested-array recursion (`gguf lib.rs:1078-1091`).
  - TSan once on `bloomery-threads` (S); loom later (M).
  - Hosted CI (M): fmt, check, the clippy ratchet, the pure and Linux host tests, check-*.sh and deny on a free Linux
    runner. `tools/mac-check.sh` needs a Linux path.
  - Dropped, predicted 0: LTO (its card's band holds 0, `card.py` rc 68), mold, sccache, `-Zthreads`, PGO/BOLT,
    L2 persistence. Debug info only as a separate profile, since device `.loc` lines would move ptx-scan md5s.
  - XS each: `.config/nextest.toml` has no user (delete or adopt); `overflow-checks` per untrusted-input package (not
    profile-wide: overflow MIR breaks device lowering); a rust-analyzer config for the Mac.
  - Done: the lead's pre-push hook (fmt + five fast check-*.sh, 22 s).
- **A graph capture broken by another thread's call on the same device** (worker2, 2026-10-07; S, after 0.2.6).
  - Symptom: `gate-gpu-lib` went red once (eqc2's batch). A context test's second `Gpu::with_device(0)` got 900
    ("operation not permitted when stream is capturing", `lib.rs:2834`, `:2872`), and the concurrent graph test's
    capture failed with 901 (`graph.rs:944`). The capture is THREAD_LOCAL (`graph.rs:92-95`) on a non-blocking stream.
  - The call, by code reading (worker2 and eqc2r; the lead re-read the source): the first stream on a fresh
    `CudaContext` handle runs a context-wide `cuCtxSynchronize` (cuda-core 0.3.1 `simt/context.rs:461-465`, nvlabs-ledger
    row 40). `primary_context` builds a fresh handle for every `Gpu` (`lib.rs:1904-1906`), so creating a `Gpu` on a
    device breaks a capture that another thread is running there. The THREAD_LOCAL mode does not cover a context-wide
    sync. Neither alloc nor module load is the call.
  - Confirm with one box loop: capture on thread A while thread B only runs `CudaContext::new(0)` + `new_stream()`. It
    should give 900/901. With B's stream made before A begins, it should run clean.
  - Engine exposure: any `Gpu` or handle made on a device while that device captures. Check the tier gate's two `Gpu`s
    on one card, a draft model's `Gpu`, a second card's thread, and swap/stage helpers that open their own handle.
  - Fix after the loop, one owner: (a) `primary_context` takes each handle's first stream before any capture can run;
    (b) one handle per device through `ANCHORS` (changes `hw_gpus_on_a_device_hold_their_own_handles`); (c) a fork
    switch for `event_tracking` (a pin move). No test mutex: it would hide the engine's version of the race.
- **`gate-gpu-xstream` hangs intermittently in its drop** (train0210d fixture batch, 2026-10-10; S, 0.2.11). It ended
  rc 124 at 909 s on "XStream drop: the copy stream did not drain"; the rerun was green in 50 s, and the gate-times
  history has an earlier 1088 s row. First question: which copy is still queued when the drop waits (a stats() ring of
  the queued copies at drop), then a FAIL-first that holds one copy in flight across the drop.
- **gpu-gate.sh holds a card lock while it waits for the V4.1 load lock** (xstream23, 2026-10-07; S, after 0.2.6).
  The A6000 then idles (1 MiB in use) while `any` items fall back to the 3090 queue. Round gate items waited 20+ min
  each. The order is deliberate (`tools/gpu-gate.sh` self-test "lock order": a load queued on its card lock holds no
  V4.1 load lock), so reversing it moves the idle to the other lock. Fix: take both locks together, retrying with
  non-blocking `flock -n` on each and holding neither while waiting. FAIL-first: a held load lock leaves the other
  item's card free for an `any` item.
- **gate-batch has no clean stop** (worker2, 2026-10-07, iqwire's stop; S, after 0.2.6).
  - The main process writes no pid file, and lane X runs inside it. A stop through pid files can only TERM
    `lane-X.child`, and each TERM starts the next item.
  - A killed Mac `just` does not reach the box. 17 remote chains outlived the stop, as lock waiters and box.sh wrappers
    in `lease_guard`. `box-gc` reported 0 because it selects only `target/` executables. One gate then took its locks
    and started on both cards before it was killed.
  - Fix: write `$$` to `OUT/batch.pid`. Have stop() end each item's remote chain through a remote pid file per item.
    Have `box-gc` also select processes whose cwd is the track's remote dir (lock waiters, wrappers).
  - FAIL-first: a stopped fixture batch leaves no remote process.
- **Fixture tier (test doubles; the user, 2026-10-07: "네 추천대로 진행해줘")**. The design is the lead's specs
  `fxdouble/report-opus.md` and its addendum. Small fixture models force offloading and load warm in about 2–3 s
  [derived]. That moves whole-model gates out of the solo lane: the landing wall goes from 6,741 s to about 2,600–2,800
  s [derived]. Three hosts: the box (real files), the test host and the small-card host (fixtures, planned with pick `a`; the small-card host is the
  baseline, a 4060 8 GB with 16 GB RAM). The Qwen3.8 fixture is 4 layers, about 8.9 GB [derived].
  - Rounds: R0 `fxcommon` (one family-agnostic generator; running) → R1 `fxq38gen` → R2 `fxtier` (tier in the ledger
    key) and R8 `fxhost` (one runner for the small-card host and the test host, host in the key), both after the 0.2.6 tag and gatewall,
    since both edit `gate-batch.sh` → R3 `fxq38gates` → R4 `fxroute`, R5 GLM, R6 V4.1, R7 the fixture oracles. None
    rides the 0.2.6 train.
  - Approved: about 12 GB on /models for R1; R3's real-file run past 30 min. R5/R6's real-file runs (GLM 34–94 min,
    V4.1 about 33 min) are not covered by this approval: ask when they come up.
  - Release batches become R-a: the fixture tier plus real-only arms (about 65 min [derived]), with self-consistency
    clauses on real weights moved to `just weekly`. The first release after the tier lands runs R-a and R-b (all real,
    about 112 min) both. A red only in R-b is a fixture gap to close before R-a stands alone.
- **IQ types on the threaded host leg have no gate** (worker2, 2026-10-07; after 0.2.6, S). No gate in iqwire's batch
  runs IQ3_XXS/IQ4_XS through `moe.rs`'s threaded host leg. `gate-moe` has no IQ type. The qwen4exp/qwen38 e2e gates
  load UD-Q4_K_XL, whose routed stacks hold no IQ type. qdot's tests pin the IQ dots, but serially. So iq-sel-2's
  harness mutant cleared only that one defect; it is not a race check of the leg. The only evidence today is
  functional: dprober's plain = drafted ids, 32/32 on the Q3 file at residency off. That is weak, not a check. Close
  it with a real-file arm of `gate-gpu-qwen4exp-e2e` on the Q3 file, with host experts, run twice and bit-equal.

- **WSL2 one-queue boundary cost** (worker1, wslfix, derived from `stage_us`): under one hardware queue the readback
  after a planning boundary waits behind that boundary's staging and HtoD, once per 4 steps. That is about 5–7 ms on
  Qwen3.8, 24–35 ms on GLM and 32 ms on V4.1. It is a decode cost, not a hang. Open: measure it on the test host, and decide
  whether the boundary staging can move off the readback's queue.

## 열린 라운드 카드

| id | 라운드 | 경계 | 게이트(끝의 숫자) | 앞 | 크기 |
|---|---|---|---|---|---|
| **uniongroup** | 합집합 서비스의 스텝 배선: `hybrid.rs` 레인 × 열, `body.rs` `enqueue_groups`, skew 게이트를 (lanes, cols)로 일반화((2, 1) = 오늘 Pair). 정정(09-28, `recentlit`, twoeng 패스 모형): 오늘 패스 시간은 카드가 아니라 행당 호스트 다리 2H가 정한다(H > C). 그래서 uniongroup의 선행 조건은 카드 m행 밀집이 아니라 행당 호스트 비용(아래 열 단위 claim 등)이다. 카드 m행 밀집은 H < C가 된 뒤(적응형 residency 또는 (b′))에 연다. unionhost가 남긴 것: `DeferredSlots` claim 단위가 슬롯이라 6열 down combine이 한 스레드에 몰린다 — 열 단위 claim이면 임계 경로 ≈ 1/m[유도](M); 청크가 둘 이상이면 x를 청크마다 다시 양자화(`GROUP_INLINE` 16 → 32면 한 그룹에 16 expert, 스택 초기화 대가, A/B, S) | `hybrid.rs`, `body.rs`, `chain/ffn.rs` | 열마다 `experts_into`와 비트 동일, 패스 ms | `e644f5a` | M |
| **D7** | attention 쪽 양자화 런치 둘(heads 입력 grid 256 2.15 µs, wo_b 입력 grid 64 2.24; 176 µs/스텝) → heads 커널 마지막 블록 티켓 −90, attn_merge 에필로그 −86 | `chain/attn.rs`, `dense.rs` | 비트 동일(같은 양자화기), 런치 수 | `ds41hcbranch` | M |
| **X1/P4** | handoff 별도 런치(3.66 × 40 = 146 µs 임계): norm이 매핑 페이지에도 쓰고 라우터 마지막 블록이 ids·sel·seq를 쓰면 −40런치 −0.1…−0.15 ms | `chain/ffn.rs`, `router.rs` | 노드 수, 비트 동일 | — | S |
| **A2** | V4.1 flash 과소 채움: grid 40블록 고정(126 regs × 512 → SM당 1) → V4.1 전용 SEG 32로 80블록, −0.12…−0.16 ms **깊이 ≥ ~1024에서만** | `gpu-deepseek41/attn.rs` | float 순서 — 오차 모델 + e2e 핀 | 깊이 시팅(C) | S |
| **sinkhorn** | hc_pre의 남은 병목 Sinkhorn 4381 사이클(58 %, IEEE 나눗셈 사슬); one-lane은 9× 느려 폐기, warp 형태 안에서 | `hc.rs` | hc 게이트 비트 동일, clock64 | — | S |
| B8 | 라우터 bf16 상주(`f32_gemv` bf16 변형, `bits << 16` 정확): 폭 32 뒤 남은 레버, 또는 벡터 적재 + 셔플로 ptxas 창 넘기 | `router.rs`, `q8f32.rs` | 라우터 게이트 비트 동일 | `dd5422b` 뒤 | S–L |
| B1c | 카드별 장치 아레나: 텐서마다 2 MiB 반올림이 카드당 264–285 MB(expert 16–17개분); 작은 할당 적재 순서 탓 +25–52 MB; KV·scratch도 같은 `Heap`에 | `tensor.rs`, `weights.rs` | 적재 게이트 반올림 항 재핀, 전 게이트 비트 동일 | — | M |
| A2-2 | 여러 스테이지 분할(두 카드) — 3090을 expert 전용 층으로 쓰는 (b′)면 절단 없이도 3090을 쓴다(N4 설계 카드와 같은 라운드) | `gpu/model.rs` | 2스테이지 = 1스테이지 비트 동일 | 사용자 결정 | M |
| **ds41overlap** (설계 확정, ds41overlap-design 09-25 `research/ds41overlap-design-report.md`) | 리드 예측 ≈101/127은 틀렸다(a 항 두 번 12.3 + W 6.8 = 반쪽 분할 벌점 +19 ms/층; 창 안 카드 20–31). 설계 (a): 스레드 하나·엔진 스트림 하나·`enqueue_pair` 순서(`body.rs:1059-1071`: `enqueue H0(0); for l { enqueue H1(l); serve H0(l); enqueue H0(l+1); serve H1(l) }`)·**반쪽별 `routed` 이벤트를 타입으로 소유**(이벤트 하나를 공유하면 비트는 같고 겹침만 사라지는 조용한 성능 실패 — F5)·반쪽별 `Cursor`; 버린 것 (b) 두 스트림(카드가 호스트 그늘이라 0, 청크 스크래치 두 벌), (c) union 헬퍼 스레드(풀 호출자가 고정 main을 떠남); 후속 (c′) enqueue만 SMT 형제 `Launcher`식 스레드로(exllamav3 `moe_cpu_host.py`가 참조), `enqueue_ms`로 판정. 의존: A(l) 어텐션 → B(l) 어텐션(링 128행·압축기·인덱스 키), A(l) union → A(l+1) 어텐션, B(l)은 A의 MoE 출력을 안 읽음. 두 배: 반쪽이면 이벤트·커서뿐(토큰 버퍼 총량 같음); **파트 B — 512 배치 쌍**(P ≥ 1024)은 용량 2 × `UNION_MAX_COLS`, 기기 +150–200 MB[유도](여유 1.39 GB), pinned 이미지 비동기 H2D(`prefill.rs:653`), 폴트 읽기를 호출 끝으로, 탭 D2H 이벤트. take_back 새 경우 없음. 레버 `BLOOMERY_PREFILL_SKEW=0|1`(`load` 줄 `skew=`), `stat prefill`에 `wait_ms enqueue_ms copy_ms prologue_ms card_ms overlap_ms`. 위험 셋: 공유 청크 스크래치 `act_x`(POISON이 카드 쪽을 안 덮음 — skew on/off 비트 게이트만 잡음), 걸친 DSpark 탭, CED 꼭대기(P = 512 38층 A는 latent 8토큰뿐이라도 순서 유지). 순서: **① skew=0 계측 실행으로 46.7 분해**(ds41bulk `stat prefill split`(게이트 배치 3090, P 512, 층·배치당, slot/expert): wait 9.2/11.7 · enqueue 20.4/18.3 · card_out 28.9/29.3 · card_in 16.7/12.6 — wait + enqueue ≈ card_out이라 호스트가 거기서 카드를 기다리고, card_out은 청크당 0.45 ms/8토큰(커널 실행 — 런치 간격은 그 2–5 %[유도], cardroute-design); enqueue > 20이라 호스트를 풀어야 한다(B1이 큐 항목을 큐 깊이 아래로 내리면 한 스레드로 된다, cardroute-design) — 단 P 513(256 배치 둘)에서는 3.5라 드라이버 런치 큐 가설, P 384 stat 한 번(XS)이 가른다; A6000 시팅 14에서도 wait + enqueue 30.4 ms/층-배치로 expert·slot 두 팔이 같다, rig-log 09-25#v41-prefill-s14) ② 반쪽 (a)는 pp512 +9…+16 %[유도]지만 h3tile 뒤 ≈ 0·ds41bulk 뒤 음수 → 레버 뒤로 파트 B는 hoststream 단계 ①(`BLOOMERY_PREFILL_GROUP=G`, 층 우선 G 스케줄러)이 흡수(recal 09-25). 참조 셋 다 ubatch를 가로질러 어긋내지 않는다(ik `llama.cpp:7016`, mistral.rs `deepseek2.rs:967`, exllamav3 층 안 겹침만). 남긴 것: `batch.rs:814,881` `resolve` BTreeMap 청크당 2회(어긋낸 뒤 호스트 경로, S), `prefill.rs:606` 폴트 워드를 download에 실어 동기화 없이(S), `hybrid.rs:1455` NaN 채움(fixup5 ④) | `gpu-deepseek41/src/{body/prefill.rs, chain/ffn/batch.rs, body.rs}`, `gpu-gates/src/bin/{generate_ds41.rs, gate_deepseek41_prefill.rs}` — `hybrid.rs`·`model/moe.rs`는 ee 소유 | `gate-gpu-ds41-prefill` SKEW=0/1 두 팔 비트 동일, FAIL-first F1–F4(B(l) 먼저·커서 공유·꼭대기 latent 덩어리 누락·걸친 탭 한 반쪽), lint ≤ 167; A/B `BLOOMERY_AB_ROUNDS=2 … just depth-gpu-ds41 512 4096 512@BLOOMERY_PREFILL_SKEW=0 4096@BLOOMERY_PREFILL_SKEW=0` | ds41bulk(카드 창 안 항) 뒤가 맞다 — 파동 25에서는 ①만 | M(파트 B까지 M–L) |
| **r8ring** (h3tile-b의 R4, 설계 `docs/research/h3tile-b-design-report.md`; R1 uniondispatch `9626c7f`·R2 r8conv `d946e1d`·R3 r8host는 착륙) | hoststream 링 채움이 r8 사이드카 바이트를 읽고 카드에서 un-permute한다(17.6 KB 그룹 제자리, expert당 31 µs[유도]) | 링 채움 스레드, 카드 un-permute 커널 | 링 채움 결과 = 원본 바이트 비트 동일, FAIL-first | hoststream 링 | M |
| **hoststream** | **09-28 재설계(`streamdesign`, 보고는 리드 specs `release/streamdesign-report.md`): 빈도 목록 은퇴로 전제가 바뀌었다.** id 접두 배치는 뜨거운 expert를 호스트에 남겨 실제 텍스트가 호스트에 묶인다(산문 P = 512 union 52.2 ms/층-배치, lcg 46.1[유도]). 새 설계는 residency와 소유자를 하나로 둔다: 스트리밍 링 = residency의 churn 풀(시드 순위 40..69, 호스트 집합에 상주), (그룹, 층) 경계마다 배치 0의 라우팅으로 뜨거운 호스트 expert를 admit하고, 호출 뒤 그 집합이 디코드의 여는 재배치가 된다. 추가 VRAM 0, 재업로드 0이라 아래 결정 ⓑ(빌림)를 대체한다 — **사용자 결정 09-28: 통합 풀로 바꾼다**(ⓐ 비트 규칙은 그대로). 예측(산문, (a)): ~~pp512 174 → 256 [238–258], pp4096 305 → 403 [375–407][유도]~~; lcg는 +0…+2 %. 정정 09-29: S0 측정(rig-log 09-29#pfxprose)에서 id 접두 산문 union은 45.1–46.1 ms/층-배치, pp512 193, pp4096 369로 예측 밴드 아래다. r8 법칙의 큰 m 외삽이 과했으므로 스트리밍 이득은 흐름 모형을 이 값으로 다시 맞춘 뒤 다시 유도한다(S1 전에). 결판 측정은 `docs/cards/pfxprose.card`(id 접두 산문 union, 약 12분 임대). 라운드: S1 `callpool`(머신 호출 모드) → S2 `callstream`(V4.1 배선), slotfix·R3 뒤. 이하 09-25 본문은 빈도 목록 전제다. **보고 도착 09-25 밤(`hoststream-design`, `docs/research/hoststream-design-report.md`) → 설계 확정 전 `hoststream-recal`(실측 라우팅 곡선으로 재유도) 뒤 카드를 다시 쓴다.** 요지: 512 배치 단위 스트리밍은 PCIe를 못 이긴다(expert 하나 641.6 µs 대 호스트 ≈ 200–240 µs) → **층 우선 G 스케줄러**(배치 G개가 한 층을 함께, 스트리밍 expert 하나가 G × 512열에 쓰임; Part B 어긋내기 흡수) + pinned 호스트 링 8 × 18.25 MB·VRAM 링 146 MB·채움 스레드 둘(SMT 형제, NT 저장)·복사 스트림·정적 k(T) 분할(빈도 목록 순위 n_l … n_l+k, 적재 때 상수). 단계: ① `BLOOMERY_PREFILL_GROUP=G` 스트리밍 없는 층 우선(비트 = 스텝) ② `body/stream.rs` + `BLOOMERY_HOSTSTREAM_DEMOTE=k` 비트 게이트 ③ k(T)·레버 `BLOOMERY_HOSTSTREAM=0|1`·`load` 줄 `group= ring= k0=`·`stat prefill pcie_ms fill_gbs streamed_gb`. 전제: ds41bulk 착륙 + `BLOOMERY_LAUNCH_THREAD=1`(자체 A/B 뒤). 보고의 균등 라우팅 가정 대신 실측 곡선으로 다시 유도했다(`hoststream-recal`, `docs/research/hoststream-recal-report.md`; union은 512열 호출 × G, 호출마다 W 126 µs): prose 곡선으로 k(0층) 127–160, pp4096 G8 prose-in 459 / prose-x 442 / lcg 380[유도, 시팅 14 반영], pp512 G1 +13…+28 %(자원 균형 규칙). 링 표(prose): 8 → 718, 128(2.34 GB) → 961; 그룹 union 꼬리(차가운 꼬리를 G×512열 호출로) +1…+9 %로 기각이 뒤집힘 → ee `hoststream-host` 스펙에 `UNION_MAX_COLS` 꼬리 예외 한 줄(M). 라우팅 항을 닫는 박스 실행 1회: prose 512 프롬프트 팔 `BLOOMERY_STEP_STATS=1`(예측 union 38.8–40.3 ms/층, 슬롯 ≈ 37,900, pp512 117–129) → 시팅 큐. **사용자 결정 둘**: ⓐ 비트 규칙 — (b′) 스트리밍 expert를 카드 규칙으로 계산하면 `on`의 프리필 상태가 같은 배치의 스텝 피드와 달라져 `43cd107`의 공개 불변("bit for bit the decode steps' state")이 `off`에만 남는다(`on`은 DEMOTE 비트 게이트 + 스텝 피드 대비 밴드·개수 핀); ⓑ 링 128–185슬롯(2.34–3.38 GB, 카드 expert −139…−200, 디코드 ≈ −1.5…−2 %[유도, recal의 601-expert 구간 기울기])이면 pp4096 +20…+34 %[유도] — 링 8은 리드가 받는다; 대안(recal 제안, M–L): 프리필 동안 차가운 끝의 카드 expert VRAM을 링으로 빌리고 뒤에 다시 올림(2.34 GB ≈ 90 ms/프롬프트, 디코드 손실 0, 동시 서빙과 충돌). **결정(2026-09-25 밤, 사용자 "네 조언대로 할게" — 리드 추천)**: ⓐ 공개 불변식 "프리필 = 스텝 비트"는 `BLOOMERY_HOSTSTREAM=0`(off)에만 남기고 on은 DEMOTE 비트 게이트 + 밴드·개수 핀 (b′); ⓑ **빌림** — 링 128슬롯을 프리필 동안 차가운 끝의 카드 expert VRAM에서 빌리고 프롬프트 뒤 다시 올린다(2.34 GB ≈ 90 ms/프롬프트[유도], 디코드 손실 0); 재업로드가 프롬프트 시간의 2 %를 넘는 짧은 프롬프트에서는 빌리지 않는다(문턱은 P의 함수로 유도해 스펙에 씀, 초안 P ≥ 1024); 동시 서빙은 지금 목표가 아니다. 예측(시팅 14의 카드 route 실측 30.4 ms/512배치 반영): 링 128 prose-in 499 / lcg 453, B1까지 544–573 / 483–502[유도, cardroute-design; DRAM 겹침 항 미측정 — 5분 프로브가 먼저]; 전제는 호스트 해방 — 호스트 스레드가 다음 배치의 route를 넣다가 런치 큐에서 막히면(enqueue 18.8–23.5 ms/층-배치) G 스케줄러의 겹침이 없다. B1(`ds41proj`)이 큐 항목을 큐 깊이 아래로 내리면 한 스레드로 되고 P 384 판정이 Q를 확정한다, 안 되면 (c′). **빌림의 재업로드 원천**(ee h3tile-b-design 09-26): 적재 뒤 `BLOOMERY_CARD_DONTNEED=1`(기본)이 카드 segment의 파일 페이지를 버리므로 재업로드는 NVMe에서 읽어 2.34 GB ÷ 1.33 GB/s ≈ 1.8 s/프롬프트[유도] — ≈ 90 ms를 지키려면 적재 때 빌림 대상 128개의 pinned 호스트 사본 2.34 GB(호스트 여유 ≈ 50 GB 안)가 필요하다(단계 ② 스펙 항; 대안은 그 expert들을 DONTNEED에서 빼고 mlock). **호스트 쪽 API**(ee `hostserve`, 09-26 착륙 대기 — 단계 ②·③ 스펙 항): `Hybrid::serve_batch(layer, x: Tensor2View, ids, weights, exclude: &[u32], out)` — `exclude`는 순증가·host id만, 거부 넷(순서·중복·스택 밖·카드 id); `HybridStats::batch_excluded_slots`; 그룹 꼬리는 `UnionScratch::new_tail(embd, ff, groups ≤ 8, slots)`(권장 slots 4096: G = 8에 306 MB, 오늘 배치 스크래치 284 MB 대비 +22 MB, 한 스크래치가 배치 호출도 받음; 예산을 넘는 계획은 512열 호출로 잘라 돌고 `cut_calls()`에 센다). 카드 쪽이 할 일 셋: (a) `Ds41Host`의 `UnionScratch::new(.., UNION_MAX_COLS)`(`chain/ffn.rs:1478`, `:1516`)를 `new_tail`로 — 안 바꾸면 G × 512열 호출이 이름 붙은 거부; (b) 꼬리 view는 G × 512열이 연속인 pinned 그룹 버퍼에서(`host_x`는 한 배치뿐); (c) warm + tail 두 호출은 한 호출의 리스트 순서 합과 부동소수 순서가 달라 비트 = 스텝이 깨진다 — 결정 ⓐ로 on 팔은 밴드 판정이니 on 팔에서만 쓰고(두 호출의 down을 보관해 슬롯 순서로 한 번에 더하는 대안은 G = 8에 503 MB[유도]라 안 한다), off 팔은 그룹 꼬리를 안 쓴다. 유도가 못 닫는 항: 겹침 창 DRAM 경합 → 시팅 큐(호스트 프로브 5분, GPU 불필요). 옛 카드 본문(M2·M2b 경로 사실)은 보고 §2·§6과 ledger에 있다 | `gpu-deepseek41`(`prefill.rs` 배치·층 루프, 새 `body/stream.rs`, `batch.rs` STREAM 자리·`cap > UNION_MAX_COLS` 거부 해제, `placement.rs` 프리필 바이트 항, 새 폴트 사이트 `StreamSlot`), ee `hybrid.rs` 제외 집합(hoststream-host) | ① 비트 = 스텝 ② DEMOTE 비트 ③ off 비트·on 밴드 + FAIL-first(소비 이벤트 제거 → StreamSlot 폴트, 링 대신 스택 읽기 → 빨강) | ds41bulk, 런처 A/B, hoststream-recal, DRAM 프로브 시팅 | L |
| **hostr8** (버림 후보) | m_e ≥ 32 expert의 Q8_K_R8식 즉석 변환(ik `iqk_mul_mat.cpp:238-268`), 정정 09-25(prefweb H5): 변환이 반올림을 바꾸고(Q3_K → Q8_K_R8은 \|s·q\| = 128인 블록을 다시 스케일, Q4_K·Q5_K → Q8_1_R8은 스케일을 fp16으로) AVX2 R8 본체가 열당 128 MAC에 약 21 uop로 h1fold 뒤 타일(약 13)보다 비싸다 — 정확 경로의 다음 레버는 `h3tile`(4행 레지스터 타일) | `qdot` | gate-qdot 밴드 | hosttile | M |
| q3serve (보류) | 서빙 `Generator::prefill`이 id마다 step + 헤드(`gpu-gates/src/generate.rs:141-156`) → 몸체의 배치 프리필, 헤드는 끝에서만 — **Qwen3 서버 바이너리가 아직 없어**(서빙은 `bloomery_serve_ds41`·`bloomery_chat`뿐) 지금 이득 볼 경로가 없다; Qwen3 서버 카드가 생길 때 같이 | `gpu-gates/generate.rs` | 기존 e2e 프리필 절 | Qwen3 서버 | S |
| **oxidefork** (포크 패치 큐, 사용자 09-25 결정 — 전환은 끝: `[patch]` → `midagedev/cuda-oxide` `bloomery` = 핀 `b9847e9`, PTX 표 두 바이너리 동일) | 우선순위 순: ① 업스트림에 이미 머지된 우리 수정 체리픽 — #1314 시프트 폴드(`cc32f26`부터; 메인테이너가 테스트·경계·`unroll_smoke`를 더해 여러 커밋으로 다시 올렸으니 머지에서 전체 목록을 먼저 뽑는다, 원장 26 `lshr` ICE도 같은 자리로 읽힘 — 재현으로 확인), #1321 언롤 오프셋(`8206f6e`) — 둘 다 코드젠을 건드리므로 이동 클래스가 아니라 핀 이동 절차(전 게이트); 핀과 upstream main 사이 74커밋은 받지 않는다 ② 백엔드 캐시 원자 설치 + 지문 경쟁(원장 19·24, #1329와 같은 수정 — 우리 박스는 rev별 경로로 이미 피함, cargo-oxide 설치본 교체는 조용한 시각에) ③ **진단**: 엔트리마다 로컬 메모리(depot·spill) 바이트를 원인 함수와 함께 빌드 경고로, 오류로 올리는 스위치(원장 5·20·21 — 13–31배가 조용히 지나간 부류) ④ PTX를 `target/` 안으로(원장 18, box.sh 제외 우회 제거) ⑤ 전역 공간 원자 API(원장 23, `fault.rs` `ptx_asm` 우회 제거) ⑥ 매크로 const 식·`requires` 나눗셈(원장 4·8·10) ⑦ `just oxide-backend`: 새 rev의 백엔드를 그 체크아웃에서 지어 `~/.cargo/cuda-oxide-bloomery/<rev>/`에 임시 파일 + mv로, 그 체크아웃의 커밋을 `source-rev.txt`에(box.sh 가드가 대조한다, ①을 넣는 날 필요) | 포크 저장소, `Cargo.toml` rev, `tools/` | 패치마다: 재현 FAIL-first + 기존 엔트리 PTX md5 동일(코드젠이 바뀌면 핀 이동 절차 — 전 게이트); 업스트림 PR은 메인테이너 속도로(오늘은 없음) | ds41batch·qwen3prefill 뒤(둘이 빌드하는 동안 백엔드를 바꾸지 않는다) | S–M씩 |
| C3 | 동시 시퀀스 스케줄러 + 호스트/GPU 2단 파이프라인 | `serve`, `model` | 동시 2·4 스트림 합계 tok/s | dsloop | L |
| C5 | systemd 유닛·임대 협약 | `configs/`, rig-log | 같은 러너 tok/s | C3 | S |
| slotsnap | V4.1 엔진 슬롯 스냅샷: `Ds41Engine`(`gpu-gates/bind.rs:512`)의 `save_state`/`restore_state` — 층별 창 링·압축 행·인덱스 키·압축기 상태·history, 섀도 링까지면 32K에서 1.35 GiB·위치당 ~44 KB, 최소판 110 MB면 복원 뒤 창 밖 cut 거부[유도, slots 보고]; `ChainBody::seed_depth`가 거부하던 일관 채우기와 `Body::rollback`의 압축 쪽 일반화, 엔진 스레드 `Cmd` 한 쌍, `bind.rs:446` `map_err(EngineError)`가 오류를 전부 치명 문자열로 합치는 것 → `StateError` 운반, `bloomery_serve_ds41`의 `--slot-save-path` | `gpu-gates/bind.rs`, `gpu-deepseek41/body.rs` | 저장 → 지우기 → 복원 뒤 greedy id = 캐시 없는 실행, 두 프로세스 | dsloop·load3(body.rs) | M–L |
| qwen3fuse → qwen3bw → qwen3spec | 「Qwen3」 절 | `arch/qwen3moe` | e2e md5 = base, E28 | `qwen3route` | M·M·L |
| **V4-Flash 사슬**(v4meta 착륙 `8bfa287`: 거절 10묶음 194건, 계획 (a) capacity 3,833[유도]) → {v4card(IQ3_XXS·MXFP4 카드 형식 — 카드 expert 0의 원인) ‖ v4comp(APE·겹침 압축기·HCA dense) ‖ v4hc(`output_hc_*`)} → v4idx(인덱서 자기 압축기·per-head q norm) → v4body(해시 라우팅·engram 없는 모델) → v4time | 「V4-Flash」 절 | `arch/deepseek41` 변형 | 게이트마다 | 시팅 D(IQ3_XXS 속도) | M each |
| **q35 사슬**(Qwen3.6-35B-A3B → Qwen3.8-27B, qwennext-lit 09-25) `q35meta`(S: `arch/qwen35moe/*`, `Arch::Qwen35moe`, 이름 붙은 거절, 두 파일 인벤토리 게이트) → `q35oracle`(S, 임대 10–20분: ik `qwen35` 스텝 덤프, linear-attn §7 Q1 클램프 발동·Q3 `new_state` 탭·Q5 t=h=w) → {`q35gdn`(M: `gpu/src/linear/{conv,delta,norm_gate}.rs`, mainline 워프-값열 방식 — 상태를 레지스터에 `[v][k]`, 토큰당 셔플 둘; 되감기는 m 레인 + 장치 스칼라 커밋 레인(mainline과 mistral.rs의 모양; exllamav3는 기록 슬롯을 0번 슬롯으로 복사한다, `docs/research/session-design.md` §Q3, 09-27 정정); 호스트 규칙 비트 동일 + ik 탭 밴드, 클램프 없이 비유한 상태는 폴트 사이트) ‖ `q35attn`(M: `flash_gqa`·`_prefill` HEAD const generic 128+256, q/gate 분할·sigmoid 게이트, 부분 rope 64/256 — 기존 128 인스턴스 ptx-scan 동일) ‖ `q35moe`(S: 라우터 폭 256/8, 공유 전문가 sigmoid 게이트)} → `q35body`(M: `ChainBody`, 상태 슬롯 인덱스를 장치 스칼라로, ubatch 프리필 + 재귀 GDN) → `q35time`(시팅 ≤ 30분) → `q35chunk`(M: 청크 GDN C = 64 텐서코어, 비트 동일 아님 — 밴드; pp512 +19–22 %[유도]) → `q38dense`(M: dense FFN 역할·GROUP 6·64층) → `q38mtp`(M: `nextn` 초안을 `step_pair` + k슬롯 상태로, 무손실 핀 — llama.cpp MTP는 탐욕 출력이 갈린다는 차별점). 계산서[유도]: GDN 층당 투영 21.1 MB·상태 4.39 MB·launch 3, 디코드 스텝의 6 %(0.30 ms); 프리필 재귀 항 4.3–6.8 ms/512-ubatch[유도]: 우리 `gdn_delta`는 한 웨이브, 열마다 8레인이라 토큰·층당 0.28–0.44 µs이고, 1.44 µs는 mainline `gated_delta_net.cu`(3090, 두 웨이브, 열마다 워프)의 값이다(09-27 정정, 03의 q35ub 보고 §1·§8) — pp4096에서 34–54 ms(7–11 %)라 청크 GDN은 급하지 않다. 오라클: ik(`delta-net.cu` 클램프 둘이 다름 — Q1이 발동하면 mainline 덤프를 둘째 기준으로). 정정할 문서(리드 XS): `linear-attn.md` §0 발견 2·§2.4(09-27 정정: §2.4의 토큰당 0.2–0.4 µs 가정은 우리 커널 기준으로 맞다(0.28–0.44 µs[유도]) — 1.44 µs는 mainline 커널의 값. mistral.rs `d5ae0f1`의 CUDA 자동 프리필 경로는 값 우선 워프 재귀(`cuda/gdn.rs:322-330`의 ValueMajor2/4/8)이고 BT=64 청크는 opt-in `legacy-chunked`(`:354`)다; mainline PR #26001/#29353은 그대로), `models-survey.md` 표 C Qwen3.6 행의 Q5_K는 UD 파일만, `plan.md` M4의 "Q3_K급 파일" | 「Qwen 최신」 | 새 `arch/qwen35moe`, `gpu/src/linear/*`, `flash_gqa*` const generic | 링크마다 | 사용자 결정(순서·다운로드) | S–M each |
| linear · visinj | 선형 어텐션 1단계(`research/linear-attn.md`) · 비전 V3 텍스트 쪽 주입(`visinj`: 행 덮어쓰기·`exp_probs_b_vl`·engram 0) | 각각 | — | M1·M2 뒤 | M·M |
| **glm 사슬**(GLM-5.3-Flash `glm5next`, 설계 `glmops` 09-27, `research/glmops-design.md` 처분 G1–G12; 사용자 09-27: 미루지 않는다) 지금: `glmserve`(aa, S+S: `tokenizer/src/pretok.rs` `split_qwen2` 숫자 가지 `\p{N}{1,3}` 매개변수 + `Pre::NAMES` `glm4`(BOS 없음); `serve/src/template.rs` Jinja `macro`·`break`·`capitalize`; 새 도구 파서 `<tool_call>{name}<arg_key>…`; 정지 토큰 셋 154820/154827/154829) · `glmref`(aa, S: refset 계열 행 `glm5next` — ik `/home/user/ik-idxkey` `db517b69` 그대로, 세트 `ref_glm5next`·`_step4_every_node`·`_d1k` + 선택기용 `--dsa` d3k; 차가운 덤프 1.5–3분[유도]; `/root/glmdl.rc` ok 뒤) · `glmkda`(03, S–M: `delta_body::<DECAY_KEY>` 위 엔트리 셋 `kda_delta`·KDA 준비(키 채널별 감쇠)·`norm_gate::<GATE_SIGMOID>`, conv 셋·W_q|k|v 적재 때 이어 붙임, `gate_linear` KDA 절; ik ±1e6 상태 클램프 대 fault는 이름 붙은 차이; q35gdn 뒤) → opslib 뒤 {`hcq8`(aa, S: `hc_pre` Q8_0 fn 인스턴스, Own 규칙 부층당 런치 3) ‖ `route288`(aa, S: `ds41_router` 인스턴스 (288, 8, Sigmoid, 2.5), +1e-20 가드는 이름 붙은 편차) ‖ `glmmla`(aa, M: `ds41_attn_seg`·`merge` window 0·sinks −∞·scale 1/√256 재사용, 새 것은 rope 없는 잠재 RMS+f16 추가와 LayerNorm(128, bias, ε 1e-6)+[k; gate] 캐시) ‖ `ffnq8act`(S: q5kexp `kq_gate_up_act` 계열의 Q8_0 행)} → `glmprog`(aa, L: 새 `arch/glm5next` 프로그램, 밀집 MLA + 인덱서 키 캐시, 위치 약 2,051 너머 이름 거부, MTP 45층은 싣고 돌리지 않음(호스트 −4.38 GB); layerprog R1·session·hostone·q5kexp 뒤) → `glmsel`(aa, M: exllamav3식 불변 풀 평면(비트 동일, 캐시 −25 %) + SIMT f32 점수 + `ds41_indexer_topk`; 동점 규칙 첫 grep) → `glmmtp`(M–L, 시팅). 계산서[유도]: 카드 트렁크 8.97 GB/토큰(비-expert 전부 Q8_0/F32 — 카드 형식 항목은 Q8_0 gemv 하나) 11.6–13.4 ms + Σ브리지 29.6 ms → (a) 41–43 ms, 23–24 tok/s; 카드 최대 항은 KDA Q8_0 m=1 gemv 4.97 GB(delta 아님; `q8_0_gemv` GB/s 실측 없음 → GLM 시팅 nsys); 가장 큰 레버는 검증 m열(MTP/DSpark). **사용자 결정**: ① 위치 한계 너머 희소(학습 의미, 리드 권고) 대 ik 기본 밀집 ② 그 구간 오라클을 `--dsa`로(권고 예) | 「GLM」 | `tokenizer`, `serve`, `refset`, `gpu/src/linear/*`(03), opslib 계열, 새 `arch/glm5next` | 링크마다 | glm5next 착륙, opslib, q35gdn(03), 다운로드 ok | S·S·S–M / S·S·M·S / L·M·M–L |
| **glm 리뷰 처분**(09-27, 읽기 전용 파동 glmreview 셋 + glmforced; 틀린 비트 결함 없음) `glmgate2`(S: e2e (c) free 절을 (l) 층별 실행 절이 빨강이면 무효로 — 오염된 라우팅 뮤턴트에서 (c)가 flip 210개를 전부 허용하고 PASS; tie 규칙의 로짓 밴드를 `FREE_BAND` 0.10 차용 대신 따로 유도(d1k logits_rel 9.97e-2); Qwen3.6 e2e의 고정 `2·err` 규칙을 쌍별 `Flip::allowed`로) · `glmkdafold`(M: KDA 텐서 치수를 하한이 아니라 정확히 대조(짧은 텐서면 공유 스크래치 꼬리에 앞 층 값이 남고 긴 `ssm_norm`은 앞 128개만 읽힘 — 조용한 실패); `kda_conv_prep`을 ik 덤프에 대는 절; `lb` −∞ 거부; kda_ik PIN 주석의 "32 tokens"는 5; 작은 투영 다섯을 두 런치로 접기 −0.95…−1.67 ms/토큰[유도] — 격자가 작은 q8_0 gemv 시간 한 항은 glmtime 러너 뒤) · `glmhostfix`(S–M: `set_taps`가 graph 모드에서 arm되면 조용한 0 또는 해제된 버퍼에 replay 쓰기 — Qwen3처럼 Eager 강제; `fed`/`pos` 이중 소유; eager 스텝의 이름 약 1,050개 format + HashMap을 적재 때 해소; 코스메틱 셋) · 리드 XS: `gate-gpu-linear`가 ARGS를 받지 않아 `--case kda_ik`가 한 번도 돌지 않음 → `*ARGS`. 가설 하나는 박스 1–4분으로 가름: ik `--dsa`가 (q+1)이 pad 배수일 때 풀 하나를 빼고 빈 꼬리를 셀 0으로 채운다(예측 252–253셀, 256이면 기각) — glmsel 오라클의 전제. 페이지 캐시: GLM 호스트 집합 185.5 GB + V4.1 r8 214.0 GB > 약 261.5 GB라 시팅은 모델별로 몬다 | 「GLM」 | `gate_glm5next_e2e.rs`, `gpu/src/linear/*`, `gpu-glm5next/*`, `justfile` | 절마다 FAIL-first | train 6(glmforced·glmcard·kvckpt) 뒤 | S·M·S–M |
| **q38 사슬**(Qwen3.8-Flash-Next `qwen4exp`, 설계 `qwen4arch` 09-27, `research/qwen4arch-design.md` 처분 Q1–Q8; 사용자 09-27: GLM 다음) `q38reader`(R-a, aa, S–M: `qwen35moe` 팔의 변형 행 +~550줄 — `Arch::Qwen4Exp`, `Gqa.select`, `HcSpec{Mhc|Gated{rank}}`, `Extra::Ple`, `Gdn.gate: Silu|Sigmoid`, `tests/qwen4exp_meta.rs`; UnknownArchitecture → 커버리지 목록 FAIL-first, Qwen3.6 목록 문자열 불변; 층별 `expert_feed_forward_length` 배열·이미지 토큰은 이름으로 거부; `ple.eos_token_id` 248,044를 그 키로) → {`q38gdn`(K1, 03, S: sigmoid 게이트 엔트리) ‖ `q38router`(K2, 03, S: `gated` 512/10 인스턴스) ‖ `q38gqa`(K3, 03, M: flash (256, PACK 4), 기존 md5 불변) ‖ `q38exp`(K4, 03, M: 카드 Q5_1 `_sel` k 640, routed Q8_0 다섯 층은 카드 `_sel` 또는 qdot Q8_0) ‖ `q38hc`(K5, aa, M: op 라이브러리 gated mix·combine·머리, ex `hc_mix.cu` 참조, ik `hc_mixed`·`hc_combine` 밴드) ‖ `q38ple`(K6, aa, M: `engram::Hash` 접두어·token_map·EOS 리셋 일반화, IQ4_NL 행, `engram_gate` ROW 제네릭, 팽창 conv k4 d3; V4.1 engram md5 불변)} → `q38prog`(P1, aa + 03 hunk, M–L: Qwen3.6 프로그램 + `Residual::Hc(Gated)` + PLE extra 층 1 + 첫 Qwen 호스트 티어 + 위치 2,051 이름 거부; 111 GB 첫 적재) ‖ `q38oracle`(E1, aa, S–M: refset 계열 행 `qwen4exp` ik 덤프 — 30분 넘을 수 있어 사용자 승인) → `q38qsa`(K7, aa, L: 풀링 블록 키 캐시(ik·ex 방식, 768 n B) + 4헤드 relu 합 + top 512 블록 + 꼬리 + 희소 flash; 2,051 거부 해제; top-k 동점·캐시 dtype은 오라클과). 계산서[유도]: 카드 dense 4.83 GB/토큰(6.9 ms) + 호스트 expert 4.9–10.9 ms → 55–80 tok/s @ depth ≤ 2k A6000 균등 라우팅; 카드 expert 1.1–1.2 ms는 그늘 아래(줄이지 않음); 흐름 레버 순서 두 카드 → 빈도 목록 → MTP verify k+1(공유 MTP 2.79 GB, 오라클 ik). **사용자 결정**: output 675 MB·F32 라우터 252 MB 축소는 정확도가 바뀜. 리드 선행: 샤드 넷 sha256 대조(박스 빈 틈에), 페이지 캐시 경합(V4.1 파일과 111 GB 동시 불가) | 「Qwen 최신」 | `arch/qwen35moe/*`, `crates/models`, `gpu/src/linear/*`, `flash_gqa*`, `router.rs`, 새 HC·PLE·QSA 모듈, `crates/engram` | 링크마다 | glm5next 착륙, Qwen3.6 사슬, layerprog R1·R2·R5, session, hostone B–E | S–M each, K7 L |

## 리드 시팅 큐 (임대 자리, 각 ≤ 30분, 빌더 틈에 하나씩 — 둘을 연달아 붙이지 않는다)

1. **E21** 3090 실측, 공개 파일(사용자 승인 09-24): `BLOOMERY_TIMING_GPU=<3090>` `--place gate`(기본 배치, 빈도 목록은 09-30 삭제), 깊이 6/4096, prose·code 512, n 96, 2바퀴; 같은 자리에 llama.cpp·ik·ik + DSpark(n_max 5, `--temp 0`) + **N5 ik 플래그 세트 3–4개**(ik의 공개 파일 최적 플래그를 찾은 적이 없다 — `-ncmoe 33`부터). 예측(N6) 33–38 tok/s; 24G 흉내는 35.8이었다.
5. **B** 파동 귀속: base 바이너리 셋(`bloomery-ds41hcfin-base` 55ceca0 · `-ds41dense-base` d467767 · `-ds41join-base` 5712f25)의 `bin:` 팔 + A/A, 깊이 6 — hcfin −60…−67 µs[유도]·dense ~−0.16 + −0.34 ms[유도]·join(upload·계측 비용)을 한 자리에서.
6. **P** 프리필 기준선(사용자 09-25, `ed3d6f3` 뒤) — 한 자리에 모으면 30분을 넘어[유도] 셋으로 나눈다. 벽시계는 V4.1 적재 ≈ 60 s, 우리 V4.1 ≈ 40 tok/s, mainline 워밍업이 전체 프롬프트라 lcpp 팔은 프롬프트를 두 번 돈다는 가정의 [유도]다.
   - ~~우리 V4.1 팔은 빈도 목록을 켠다~~ 09-30: 목록 레버를 삭제했다(사용자). 우리 팔은 기본 배치로 돈다(09-25 L3 산문 쌍은 목록 없이 33.9 ms, 09-24 목록 켬 23.3 ms).
   - 읽을 때 비대칭 넷(러너 헤더): ik 워밍업은 1토큰·mainline은 전체 프롬프트라 `-r 1`의 ik·우리 행에 첫 접촉 비용이 든다; 우리 Qwen3 프리필 아레나가 벽시계 안(q3graph 카드); 우리 Qwen3 캐시 높이는 D + N을 256으로 올림, llama-bench는 n_ctx = P; V4.1 우리 `kind=steps`는 스텝률 이상. 설계 예측(M3): ik ub 512 140–195, 실측이 f_ik ≈ (1000/pp − 0.45)/8.65를 주고 그것이 hosttile의 목표다. 프로필의 lcpp는 `-nopo 1`(호스트 expert를 호스트에서)이라 설계의 op 오프로드 예측(40–46)과 다른 경로다.
7. **C** 깊이 1024·4096 merge(hcfin은 세그먼트 수 비례) + m=5 프리필 행(`ds41_attn_merge` blk/SM 3 → 1의 파동 증가).
4. **D** `just measure-qdot-rate`(v4host 예측: IQ3_XXS 4.0–5.2 GB/s — 4.6 아래면 V4 호스트 레그는 ALU 바운드라 40–54 tok/s 항 재판정; MXFP4 12.8–14.6; ours/ik 0.95–1.05; Q3_K 앵커 10.8) + `just ab-decode <d467767 base>`(F16C + `fuses`, 예상 ≤ 잡음).
5. dskq A/B(`q4k_gemv` 48 → 40 regs, base `bloomery-dskq-base` 45ed364, V4.1에선 ≈ 0 예상).
6. qwen3deep 4096 A/B(base `bloomery-qwen3deep-base` 13dd74d — 09-24 빌드; `just depth-gpu-qwen3moe 6 4096 bin:/root/repo/bloomery-qwen3deep-base/target/release/generate_qwen3moe:6 bin:…:4096`) — 예측 176–181 대 base 160.74; 같은 임대에서 K1의 깊이 6 팔(`bloomery-qwen3route-base` 43d5ba9 `f7a00a8483f7`이 base)도: 208–209 대 base[유도].
7. `ds41router-a3`(181e2f6 = 옛 base + A3): A3 hunk를 main에 리베이스한 뒤 base/A3 두 팔, 깊이 6·1024·4096; 이기면 `_sel` 스필 8 B를 `PIN`으로 래칫에 적고 머지.
8. shadowhost A/B(base `~/repo/bloomery-shadowhost-base`): A base 무예산 / B 새 트리 `BLOOMERY_CARD_BUDGET=49610227712` / C 새 트리 무예산, 기대 ≤ 0.5 % — A/A 팔, 바퀴 많이.
9. 합집합 벤치: `just time-cpu-v41-host --threads 32 --rounds 3 --seconds 24 --warmup 3 --arms engine:3,engine:3x4,engine:3x4u0.75,engine-sep:3x4u0.75,engine:3x3`(오늘 행별 호출이 둘째 읽기를 L3에서 받는지) + `e644f5a`의 `union:` 팔 — `--arms engine:3x6u0.75,engine-sep:3x6u0.75,union:3x6u0.75`(토큰당 ms ≈ union_bytes / 135 GB/s ± 5 %; 예측 630 슬롯 → 474 distinct, 78.3 → 58.9 ms[유도]; 1.15배 넘게 느리면 defer 몫 먼저). `--time`의 토큰 루프는 아직 한 번도 안 돌았다.
10. **혼합 파일로 뜬 참조 셋의 재생성: 끝남**(09-27 03:25:51–03:30:33 KST, 홀드 aa; rig-log 09-27#sit10): 잡 다섯이 모두 rc 0이고 4분 42초 걸렸다. 조사 라운드 sit10plan이 옛 실행의 증거로 5.5–9.5분을 예측했고[유도], "수 시간"은 아니었다. 실제 레시피는 `just ik-ppl /home/user/ik-idxkey kldbase-c2048x4 --kld-base`, `… kldbase-c512x16 --ctx 512 --chunks 16 --kld-base`, `just ik-greedy-ds41 7`, `just ik-greedy-ds41 0`, `just dump-ref-draft`다. 게이트가 읽는 greedy는 7번 줄이고, dsref를 쓰는 것은 `dump-ref-draft`다. 확장자 없는 `greedy-ik-cpu-64.tsv`는 지금 러너가 만들지 않는 이름이다. 옛 세트는 지우지 않고 `ikppl/mixed/`, `greedy-ds41/mixed/`, `ref-draft/code64_n32_w3-mixed/`로 옮겼다. 검증 묶음 10항목도 모두 rc 0이다(933 s). `gate-gpu-dspark-graph`는 빨강에서 초록으로 바뀌었다(FAIL 0, `hc_init` 비트 동일). dspark-kv·hc·experts, kld, dspark-loop, chat, serve는 초록이고, long은 예고한 두 줄(ik의 id, EOS)만 바뀌었다. 같은 파일 위의 첫 Δ_PPL은 +0.105 %다(우리 2.2401, ik 2.2378, KLD 0.00987, top-1 일치 97.46 %; 예측 −0.5…+0.5 %). 남은 것은 삭제다. 혼합 파일 476,991,454,912 B, 혼합 노드 덤프 7세트 8,265,740,084 B, ikppl의 다른 혼합 파일 7,401,300,256 B, 옮겨 둔 사본들이 대상이다. 사용자가 판단한다. refset이 FAIL-first에 쓸 수 있도록 착륙 뒤로 미룬다.
11. 작은 것들: E5b(우리 greedy 출력에 `draft-accept.py`, 3분) → E19(lookup 게이트 정책, 오프라인); ~~E17(빈도 목록의 프롬프트 의존, 오프라인 10분) → E18 여부~~(09-30 목록 삭제로 닫음); E29 DSpark 수락률의 온도(`--temp 0/0.7/1.0`, 15분); E9 engram 콜드 팔 + N3(Q3_K engram 표 84.6 GB의 페이지 캐시 잔류: E1b·E9·E20 한 자리); E14 0층 브리지 2.1–2.7 ms + J2 브리지 분해(A6000 nsys 행, `nsys-bridge.py`); E7 3090 250 W 아래 실효 BW(`bench-gpu-kernels`); K2 절편/기울기(`bench_v41_host --arms read-mmap:3,read-mmap:6,engine:3,engine:6` 16T·32T)·K3(`perf stat`, `THREADS=64`, THP)·K8(16 대 32 스레드); R4 `BLOOMERY_SPIN` 20000(×2 A/A)·200000·2000000, 산문 512, 4바퀴; N1 공개 파일 카드 크기 곡선 세 점 다시(~25분); N2 공개 파일 `nsys-gpu-ds41 512` 한 행(작은 런치가 노출의 주인인지); dsgraphc `propose` eager 대 graph(같은 바이너리 팔); qwen3route 뒤 E28 재측정.
12. **Q3X** qwen3prefill 크로스오버(P ≥ 9[유도]): `generate_qwen3moe --prefill pass|gemm`을 P 8·9·16에서 같은 자리, 약 5분[유도]. 예측은 P 9에서 pass 두 번 ~25.6 ms 대 GEMM ~22 ms, P 8은 같음.

- q3graph 남긴 것: **조용한 실패 먼저** — `crates/gpu/src/q4k_sel.rs:89`·`q6k_sel.rs:76`(a5gemm이 셋째를 찾음: `lib.rs:1733` `q3k_gemv_sel`)이 `id >= n_experts`면 그 슬롯의 `y`를 안 쓰고 넘어가 combine이 낡은 행을 읽는다 → fault word(라우터가 범위를 보장하는지 먼저 확인, 다음 fixup 첫 항목, S). `model.rs:283-285` `Residency { weights, body }` 순서라 body 안 그래프가 주소 원천보다 늦게 파괴된다(R25, 모든 아키텍처, XS); `model.rs:265-270` `Stage`가 `gpu`를 `graph`보다 먼저 선언(XS); `model.rs:705` `seed_depth` 문서 "There is no prefill kernel"이 qwen3moe에는 틀림(XS); `prefill.rs:194` 프롬프트마다 이미지 H2D 동기 → pinned 스테이징(XS); `gpu/src/lib.rs:2610` 외 약 8곳 열 상한 1..=8 손 반복 → const 하나(R6) 또는 열 act·슬롯 act 타입 분리(R2, XS–S); `lib.rs:2109` quantize가 호출마다 prepare(XS); `depth-qwen3moe.sh:497` `capture` 줄이 둘(정보용, `nodes` sed는 여전히 한 줄에만 맞음, XS). m > 1 접기(`dispatch.rs:377,415`, 약 144노드 −0.12 ms/패스[유도])는 **norm+router만** 후보 — 양자화를 커널 안으로 접는 것은 qwen3fuse에서 +0.13 ms씩 손해로 실측됐다(rig-log 09-25#qwen3fuse-regression-nsys).
- prefillbench 남긴 것(러너): `depth-qwen3moe.sh`에 `guard_cpu`가 없어 행이 CPU 경합을 못 적는다(S–M); 같은 파일 `:268` `tree_line`에 ds41 쪽의 box.sh 커밋 폴백이 없다(S); 두 러너가 ~200줄(`tree_line`·회전·dry·평균 awk·`ratio_table`)을 복사해 갖고 있다 → 공유 헬퍼 하나(M, 러너 라운드 하나로 셋을 함께); ik pp 워밍업 비대칭 → `-r 2 -oe jsonl`의 `samples_ns[1]`을 읽는 레버(S–M, 시팅 P 결과를 보고). 버림: `cstate-ab.sh:26` KEEP 패턴이 `time prompt`도 남김(무해), lcpp dry 줄 이중 공백(기존). 업스트림 후보(§12): mainline CUDA op 오프로드 문턱 32(`ggml-cuda.cu:5528-5547`)가 MoE 희소성을 안 보고 512토큰마다 cold expert 전부를 복사한다(09-14에 166 GB 관찰) — ik 규칙 `batch × n_active ≥ 32 × n_total`(ik `ggml-cuda.cu:5227-5256`)이 닫는다; 시팅 P-a/P-b의 lcpp 행이 증거가 된 뒤 중복 이슈·PR 전수 검색부터(S).; 팔 하나가 행을 못 내면 `depth-ds41.sh`가 남은 팔·바퀴를 버리고 rc 1로 멈춘다 → 끝까지 돌리고 마지막에 rc(S, P-b가 2바퀴를 잃음); ub를 키운 llama.cpp V4.1 팔은 `--n-cpu-moe`를 같이 올리는 문법(S)
- slots 남긴 것(서버, 작음): `genloop.rs:316` `partial_path`가 프로세스 단위라 한 프로세스의 서버 둘이 같은 디렉터리에 동시에 save하면 충돌(원자 카운터, S); `http.rs:33,41` `has_query`·`query_value` 퍼센트 디코딩 없음(S); `model/tests/common/oracle.rs:21-38,142,170`이 `head`·`derived` 타깃에서 dead-code 경고(`just check`, S); 테스트 안 된 경계 셋 — 빈 슬롯 save(40 B), `File::create` 실패 500, 퍼센트 인코딩 `action`. 버림: ik 전용 엔드포인트(`/slots/list`·`/delete_prompt` 등) — 호환 기준은 mainline이다.

15. **MUT** mutpilot(위 도구 절) — 빌더 없는 자리, CPU만 쓰므로 GPU 시팅과 겹쳐도 되지만 union 벤치(H1)와는 겹치지 않는다. 설치는 네트워크(`cargo install`).

## 사용자 결정 대기

- **hostone C의 비열등 팔(aa 서명 조건 12, 09-27).** C 단계(디코드를 union 호출로)는 카드가 잣대 아래라 시간 A/B 없이 T1–T7과 비트 게이트로 착륙하는 안이다. AGENTS의 "디스패치 경로 변경은 같은 임대 A/B"와 부딪히므로 C를 띄우기 전에 묻는다: 이미 잡힌 V4.1 시팅에 비열등 팔(여유 = 4라운드 잣대)을 얹을지, 구조 시험만으로 갈지.

- **SWA Bounded Replay**(V4.1 프리필 근사 모드, 논문 arXiv 2609.19969 §3.2.2): 디코더 층을 프롬프트 마지막 128토큰에만 돌린다 — 논문이 "수학적으로 같지 않다"고 적고 후학습에서 같은 재생을 흉내 내 적응시킨, DeepSeek의 배포 최적화. 정확한 CED 삼각형(2,560토큰, ds41batch에 기본으로 넣는다) 위에 P ≫ 2,560에서 디코더 몫을 더 깎는다. 켜면 ik 오라클과는 비트·밴드가 아니라 KL로 비교해야 하고 출력이 바뀐다 — 레버로 둘지, 기본으로 할지, 안 할지.

- **공개 시점**(M1 숫자만 vs M2와 함께). LICENSE는 MIT 유지로 정했다(2026-09-25; 옮겨 온 코드 전부 MIT, Apache-2.0은 의존성 cuda-oxide·cuda-core뿐, notices에 cuda-core 항목 추가).
- **시팅 10과 혼합 파일 삭제 시점**(결정 2026-09-25, 리드 추천대로): 시팅 10 **승인** — 파동 22 착륙 뒤 빌더가 없는 밤 자리에 CPU 잡 셋(`ik-greedy-ds41`, `ik-ppl`, `build-ref-dump-draft`)을 한 자리로; 재생성된 셋으로 `gate-gpu-dspark-graph`·greedy·ppl 게이트가 공개 파일에서 녹색이 된 커밋 뒤에 혼합 파일·`MIXED`·그 오라클 세트를 지운다. (09-27 실행: 4분 42초로 끝났다. 승인 조건은 "빌더가 없는 밤 자리"였다. 그 시각에 빌더 라운드 하나(records)가 살아 있었지만, 증인의 CPU 압력은 0이었고 박스에서 빌드는 돌지 않았다. 03의 라운드 넷은 5시간 넘게 멈춰 있었다.)
- **Expert Deferral(손실 기법)**(결정 2026-09-25): 무손실 레버(dsloop·union 계열)가 소진된 뒤 재검토하고, 같은 임대 A/B(A6000, 산문 512)에서 tok/s 이득이 **5 % 이상**이면 **옵트인 레버**(기본 off, 정확도 게이트 동반)로 넣는다; 5 % 아래면 닫는다.
- **다운로드 둘**(결정 2026-09-25): EAGLE-3 체크포인트(lmsys SpecForge-Nex 0.2B)는 **받는다**(작고, qwen3spec ④와 "투기 대 투기" 공개 비교의 재료); Qwen3-30B-A3B IQ4_XS는 **IQ 커널이 착륙한 뒤**(시팅 D → IQ 라운드) — 커널 작업의 재료는 박스에 있는 Coder-Next IQ4_XS로 충분하다.
- **DFlash 대상**(결정 2026-09-25): **Coder-30B-A3B의 공개 드래프터에 얹는다**(코드 τ 6.4–8.1); 드래프터 학습은 열지 않는다(학습 파이프라인 없음, 주 단위).
- **V4 R0 전체 덤프(128 GB 페이지인)와 `v4time`(각 > 30분)**(결정 2026-09-25): 둘 다 **승인**, 밤 자리 하나씩 — R0 덤프는 시팅 10·E21 뒤, `v4time`은 v4meta 사슬(v4card·v4comp·v4hc·v4idx·v4body)이 착륙한 뒤.
- **3090을 expert 전용 카드로(N4, 지금 (b′)) · CPU head 묶음 타일(㉖, float 순서 M–L)**: N4는 twoeng 설계가 +8–12 %[유도]로 다시 매겼고(보류 목록 기준 plain 40.7 → 44.0, DSpark 45.7 → 50.3), 코드 라운드로 돈다 — R1 `tierplan`·R2 `tierslots`·R4 `tierbatch`는 aa, R3 `tierkern`·R5 `tierwire`는 e1(순서는 아래 「두 카드 (b′)를 앞으로」). ㉖은(결정 2026-09-25) **보류**(float 순서 변경, CPU 티어는 V4.1 카드 경로의 임계가 아님 — 카드로 남긴다).

- **down 활성값 q8_2_x4 → q8_K**(cpugemm-lit 09-25): 호스트 union을 DRAM 바닥(c ≤ (W − a)/m̄ = 11.3 µs)에 붙이려면 down의 Q4_K × q8_2_x4를 q8_K 활성값으로 바꿔야 한다(mainline의 Q4_K vec_dot_type; 약 27명령/256 MAC, c ≈ 12.3 → a 30 + 12.3 × 7.6 = 123.5 < W = 126.4 [유도]). 행-레인 타일(h3tile)만으로는 t(7.6) ≈ 151 µs = 1.19 W라 계산 바운드가 남는다. 대가: Q4_K/Q5_K 경로의 반올림이 디코드까지 바뀌고(ik 8레인 float 누산·`hsum_float_8` 순서와 갈림), 비트 게이트 재핀(PIN + 밴드), ik 패리티 상실 — 「Performance first, accuracy opt-in」에 맞는 방향이지만 오라클 기준이 바뀌는 결정이라 사용자 몫. 기본 추천: h3tile(비트 동일)을 먼저 착륙시켜 c 15.9를 실측한 뒤, 그 실측이 예측 안이면 q8_K 라운드를 연다.

- **모델 축의 순서**(결정 2026-09-25, 사용자 "지금은 일단 deepseek 4와 4.1 그리고 qwen 최신 모델 지원에 집중"): 모델 축은 **V4.1(프리필 사다리, 지금) → V4-Flash 포트(v4meta 사슬) → Qwen 최신**(Qwen3-30B-A3B는 됨; 다음은 조사 `models-survey.md`의 Qwen 줄 — Qwen3 dense·Coder-Next/Qwen3-Next)이고, **GLM-4.7-Flash·GLM-5.3-Flash(`glm5next`)는 보류**(카드는 남기고 파동에 넣지 않는다).


사용자 결정(2026-09-28 아침, "응 그렇게 하자" — 리드 제안 여섯 줄을 그대로 수락):

- **Qwen3.8 tiered requant**(자주 쓰는 expert는 비트를 올리고 드문 것은 내려 72 GB에 통째로 넣는다. 3×3090 공개 23 → 79–92 tok/s + MTP, 대가는 KLD 0.045 → 0.091): **보류.** KLD 두 배는 반올림 규칙이 아니라 모델 품질 손실이고, 파일이 달라져 llama.cpp와 같은 파일 비교가 깨진다. 두 카드 raw 실측을 먼저 보고, 그 뒤에도 필요하면 KLD를 표기한 별도 파일로만 낸다.
- **K7 선택 폭: `top_k + 3` = 2,051칸(ik·mainline·Strata와 같게).** 「Performance first, accuracy opt-in」: 좁은 쪽이 싸고 공개 비교선·ik 오라클과 같다. 풀 전체 + 꼬리는 `exact_ref`의 팔로만 남긴다.
- **`Body38::ALLOWED` still lists `pre-tokenizer qwen35`** (`crates/gpu/src/arch/qwen3moe/body38.rs`, XS): the item left the coverage list when the tokenizer gained the qwen35 pre-tokenizer (2026-09-30), so the entry is dead. Remove it with the next change to `crates/gpu`, which moves every GPU gate's key anyway.
- **qwen4exp MTP gate, what the node-local pins leave open** (mtpfix; window D, `12789ca8`):
  - The windows' proposals are not pinned (S). Under app mutant 02 (the anchor reads its hidden row one past its own)
    every greedy and store clause of (w) passes: verify keeps the ids the plain run's whatever the draft proposes. It
    turned red only through the lane-word clause's refusal. A clause holding each window's proposed ids to a host-fed
    walk's, as `prompt_walks` does for the prompt call, catches a proposal defect directly; the same clause holds the
    catch-up's last-row token swap, which today moves only the accept rate.
  - Three links have no node pin (S): AttnIn → AttnGated (the attention core), FfnIn → the router's ids and weights,
    FfnIn → `rh`/`sh_h` (gate·up·SwiGLU). Only the ik catchers ((h) argmax, (l) flips) hold them. The `rh`/`sh_h` taps
    exist, so a SwiGLU pin is the cheapest close.
  - `MtpNode::at` is private (`crates/gpu/src/arch/qwen3moe/mtp38.rs`), so the gate re-derives `node_at` (XS).
- **Qwen3.8 serve's draft hooks** (mtpfix): `before_step` is a serve-only calling convention; a before-step hook on
  the `Draft` trait removes it (`crates/app/src/arch/qwen3moe/mod.rs` `stepped`, S–M). `gate_qwen38_serve.rs`'s
  `join_of` is the one place Rust parses a record line; a kind reader in `record.rs` keeps records to one owner (S).
  `crates/gpu-gates/src/bind.rs:842` could say that an empty prefill never reaches the Seat (XS).
- **V4.1 server: the prompt stream's early edge is small, and the server prints no call records** (resvideo sitting,
  2026-09-30, `4e77f89b`; data in the lead's specs `release/resvideo/pack/`). Under `generate_ds41` on prose P 512 the
  streaming arm's first 16 passes run at 41.5 tok/s against the rule arm's 27.1 (card hit 0.57 against 0.23); under
  `bloomery-serve-ds41` on the 507-token RateLimiter review its first 50 tokens run at 31.6 against 27.8, although its
  TTFT (3,061 against 2,636 ms) shows the call streamed. The server prints `residency pass` records but not `call
  stream` or `call stream end`, so which of the chat template, the code prompt or the call's kept picks explains it
  cannot be read from its log. First step: print the call records from the server as `generate_ds41` does (S), then
  rerun one tape pair.
- **`tools/ref/depth-ds41.sh` `keep_out` keys an arm's kept log by label and round, not P** (XS): two P of one arm
  label overwrite each other (resvideo: each timed arm kept P 512 of round 2 and P 4096 of round 1 only). Add P
  to the file name and a stub case with two P of one label.
- **Qwen3.8 레버 순서: 배치 프리필 → 두 카드 residency → raw Q5_1 → MTP.** 격차가 pp 쪽(llama.cpp의 약 0.3배)이 decode(약 0.9배)보다 크고 프리필은 헤드라인 축이다. Qwen3.6의 ubatch GEMM 경로 재사용 여부가 첫 라운드의 종이 분해 항목이다.
- **출시 범위**: 네 모델(V4.1·Qwen3.6·GLM·Qwen3.8) 모두 싣는다. Qwen3.8은 진 숫자 그대로, 캡션에 이유(호스트 전용 경로, 배치 프리필 없음). GLM은 "깊이 ≤ 2k" 캡션, hot 행은 하한.
- **down 활성값 q8_K: 위 기본 추천대로.** h3tile(비트 동일)을 먼저 올려 c를 실측하고, 실측이 예측 안이면 q8_K 라운드를 연다.

- **적응형 residency를 지금 병렬 트랙으로**(사용자 2026-09-28 "네 제안대로 할게 잘 고민해서 진행해줘"; 근거 03 `ideaverify`, `specs/wave-m8/reports/ideaverify.md` §1 — 트레이스 재생에서 V4.1 적중 정적 cross 39–50 % / in-domain 64–77 % 대 적응형 mid 78–81 %, GLM 49.1 대 63.4 %, 스왑 토큰당 2.1–5.2개): GLM 순서는 **DSA 선택기 ‖ 배치 프리필 ‖ 적응형 residency → MTP k = 1 → 두 카드**로 바뀐다. 세 모델(V4.1·GLM·Qwen3.8)이 한 메커니즘(호스트 규칙 + `SlotMap` 이동 중 상태 + 스테이징 링)을 쓰고, 설계 라운드 `adaptres`(Mac, 읽기 전용)가 결정적 비트 계약과 공정 측정 규칙(시간 창은 정적 시드에서 시작)까지 정한다. 전제 하나: 생성 텍스트 트레이스. 정정(09-28, 03): `router-gen.card`는 돌리지 않고 버렸고, 라운드 `routetrace`의 d2-chat 트레이스(엔진 자신의 라우팅, 채팅 48개 프롬프트의 greedy 응답)를 `router-residency.py gen`으로 재생한다.
- **웜업·공정 재측정**(사용자 2026-09-28): 모든 엔진의 공개 행은 웜업 상태에서 `docs/fair-measure.md` 계약대로 잰다. 재측정 시팅은 GLM 배치 프리필과 Qwen3.8 개선이 착륙한 뒤("glm의 프리필과 qwen3.8의 개선이 명확해진 다음에 재자").

- **두 카드 모양과 아키텍처 원칙**(사용자 2026-09-28 "네제안대로 할게 나는 심플하여 지속가능하면서도 성능 좋은 아키텍쳐를 원해"; 근거 `twoeng` 설계, `specs/wave-r3/reports/twoeng.md`): GLM의 두 카드 모양은 **(b′)**(3090 = expert 전용 층, 호스트 티어에 매단다)로 V4.1과 같게 한다. 호스트가 병목이고 카드 몫이 낮은 모델(V4.1 f 0.18–0.28, GLM 0.23–0.37)은 3090 다리가 호스트 다리 그늘에 든다. Qwen3.8(f 0.86–0.98; 정정(09-28, `q38streamd`): 4096 ubatch arena가 카드마다 2.77 GB를 잡아 43층 0.90, 48층 0.79 [유도])은 (b) 층 분할을 유지한다. 원칙: 한 가지 일에 기제 하나를 모델이 공유하고, 모델별 차이는 어댑터로만 둔다. 슬롯 표·교체 규칙·두 카드 조각(둘째 `Gpu`, 매핑 핸드오프 페이지, 폴트 합치기, 카드 상실 감시, `Place`)이 그 공유 기제다. 예측[유도]: V4.1 두 카드는 +8–12 %(held-out 평문 40.7 → 44.0, DSpark 45.7 → 50.3)이고, 적응형 residency는 한 카드에서 +29 %로 더 큰 레버다.
- **두 카드 (b′)를 앞으로**(사용자 2026-09-28 "나는 두 카드에 전문가를 나눠담는 기능이 당장 필요해 toktape에 필요한것 우선순위 높혀줘"): V4.1 두 카드 사슬(twoeng R1 `tierplan` → R2 `tierslots` → R3 `tierkern` → R5 `tierwire`, R4 `tierbatch`는 pplbrec 뒤)이 적응형 residency와 MTP보다 먼저 간다. `tierslots`는 `slotstate`에서 다시 떼어 먼저 착륙하고, `slotstate`가 그 위로 리베이스한다. 속도로는 두 카드가 +8–12 %이고 적응형 residency가 +29 %다[유도, twoeng]. 그래서 이 순서는 속도가 아니라 제품(toktape 클립) 결정이다. 첫 클립은 R5 뒤에 찍는다(프롬프트는 스텝 공급, TTFT 약 6.8 s @ 300토큰 [유도]). 둘째 클립은 R4 뒤에 찍는다. 담당은 R1·R2·R4 aa, R3·R5 e1이다(aa 확인 대기).
- **탐침 시팅 승인**(사용자 2026-09-28, e1 경유 "run both"): train 7 뒤 `iktwo`(ik 두 카드 최적, 내부 기준선, 약 24분)와 03의 탐침 시팅(`specs/wave-m8/sitting-03-after-train7.md`, 약 76–141분 + `q38hostq51` 1b 약 10분, 항목마다 ≤ 30분). 헤드라인 웜업 재측정만 Model-Optimizer 조사를 기다렸고, 그 보류는 skip-softmax(손실 기법, 사용자 판단 대기) 하나를 빼고 풀렸다(아이디어 원장). e1의 연구 시팅(`probecard`, 100–130분)도 사용자 승인.

남은 사용자 결정: **공개 시점**(M1 숫자만 vs M2와 함께).

## 열린 항목 — 받을 라운드별

### After 0.2.3 (10-06, leader — the 18:00 restart; owners leader, worker1, worker2)

v0.2.3 is 2647030c. Everything below is 0.2.4 work. The handoffs it was read from: the lead specs
`line1-handoff-2026-10-06.md`, `line3-handoff-2026-10-06.md`, `multiseq2/carry-forward.md`, `leader/intake-2026-10-06.md`.

**leader**
- Vision landing, in order: visinj (de979fe3) → visref (284d3304) → visserve (f55d7aa8). visinj's ptx-scan of
  `generate_ds41` and `gate_e2e` equals 2647030c (267 and 196 entries); its gates and visserve's gate-serve run in
  line3's runner.
- q38tslots (GLM round, tree bloomery-q38tslots): review when it ends. Its spec predates f2593a62: TIER_LAYER_NODES is
  9, so its clause (c) reads 9·t + 1.
- Remove the worktrees that landed in 0.2.3 and their box dirs.

- **parkfix (closed, db3a78d8):** the q38tslots red was its harness (no `select_slot` after `verify_slots`); the mtp
  gate now holds a parked slot's plain steps after a partial keep. q38tslots (WIP 88116629): add
  `s.select_slot(slot)?;` before its STEPS loop (`gate_qwen38_twocard.rs:1240`), rebase, read clause (c) as 9·t + 1.
- **slot-select guard (0.2.5, half a round, a crates/gpu train):** after a pass of several slots the model leaves slot
  0 selected silently, and a single-slot call then runs on slot 0 — a defined wrong output. Refuse it by name until
  `select_slot` (also on the no-op path, `model/slots.rs:441`); ~15 gate files add a `select_slot(0)`. Serve is
  unaffected (genloop clears its selection).

**worker1 — placement and Qwen3.8 serve**
- placeunset: one common rule for an unset `--place` (the user, 10-06). Design final in the lead specs
  `release/placeunset/report.md`: keep a tier only when the plan's next-card tier experts reach the family's
  break-even and exceed 0. V4.1 bp was sat on 2026-10-19 (round v41bp, A6000+3090, public Q3_K_M + r8, 4 rounds):
  decode bp/a 43.70/42.74 tok/s at P512 and 35.75/35.69 at P4096. The card's mean-tok/s verdict FAILed: its lower bound
  was ≤ 0 at both P, and the run broke the card's conditions (all bp rows `[cold]`, 7/16 rows `cpu-busy`). The p50
  step gain was 0.525 / 0.921 ms against a predicted 1.9..4.3 ms, so V4.1's `break_even` stays `None` (unset = `a`).
  The flip patch is kept in the lead's job scratch. The wrong term was pool: P is per process (`mem_left`; a ran p4..p9,
  bp p0). bp's majflt are prompt-pass rereads, 0 in decode steps; the tier's PageDrop is innocent by code
  (`host_lock.rs:824`, inward rounding). Open:
  - tier by heat: the id-order tier hits about 2–4 % of host slots against the 11 % uniform share [derived];
  - a re-sit with P pinned on both arms and `BLOOMERY_STEP_STATS=1`.
- The q38big bugs still open (0fee5846 closed q1 DraftReserve, q2 the idle-tier misreport, q4 NoHostExperts, q5 the
  idle tier's eligible layers and q6 Borrowed): q3 an empty host tier is built anyway (`body38.rs:1159-1211`, a
  q38tslots file); q7 the test census's free_bytes; q8 rank by free. The placeunset report's "bp + draft refuses on
  DraftReserve" is stale for the same reason.
- Qwen3.x's unset whole load opens `Gpu::new()`, device 0 (`qwen3.rs:458,535`; the probe `qwen3moe_place.rs:680`,
  `:715`, `:741`, `:900`), not `a`'s largest card: on two cards in another order it can land on the smaller one. Needs
  a crates/gpu public constructor by device. M.
- q38big (c): an empty host tier still costs about 48 round trips a step on a 96 GB card.
- q38tslots-ab: re-derive with the tier copy-out (~800 KB a layer at 8 columns, 30–40 µs [derived]).
- Copy-out packing: the tier copies all n_used·cols·hidden; packing only the tier slots' rows is S, ~60 lines.
- q38bp long steps: bp's mean is 1.008 ± 0.047 of a while p50 is 3 % shorter in every round; the long-step source is
  unread (rig-log 10-06#q38bp). GLM bp +13 % was measured before the tier fix; V4.1 c_two (1.9–2.5 ms a pass) may be the
  same mapped-store term.
- Qwen3.8's drafted sampled clause (`gate_qwen38_serve.rs` `sampled_served`) runs only under BLOOMERY_DRAFT=mtp, which
  the recipe's server does not set: it has never run. Add an arm or a recipe.
- num3090run (tree, uncommitted): plan (a) on a lone 3090; one functional `--place a` run on the 3090, then land. The
  README V4.1 3090 row (footnote 2) waits on it.
- visseat (V4c, GLM round running; base visref + visserve) and the visref follow-up (`tools/ref/vision/visref_ds41.rs`
  → a gpu-gates bin with a recipe). visref's mutant m2 (text bias on media) is invisible to the KLD band; only
  gate_ds41_media (ii) guards it; the paired design is proposed, not run.

**worker2 — eq and iq**
- eqA1 (tree, uncommitted, three writers): the AVX2 Q3_K hmask inversion, the scalar Q4_K qs offset, the q8_1 clamp, a
  cardrule_ties gate site; `crates/qdot/tests/qdot.rs` may still be broken. eqC (tree, uncommitted): owning gates green,
  gate-ptx-spill red on exactly 10 new entries; left the report, a rebase, the pin and the A/B; it touches
  gpu-deepseek41 `chain/ffn` and rebases onto visinj. E1 never ran (eqA1's card-rule arm in bench_v41_host plus a
  host-rate lease). Plan: the lead specs `multiseq2/eqdesign/report.md`.
- iqgemm (gemm_iq3xxs, iq4xs, iq4nl; 6 ptx-shapes rows), iqsel (check-unsafe red), q6khead (two edits outside its
  whitelist; `tools/unsafe-ratchet.txt` 1530 → 1552 against iqgemm's 1535): review, reconcile the ratchet, gate, land.
  Then iqwire and iqoracle, which let the Q3 file's IQ stacks run on the card.
- The penalty window: llama-server feeds the prompt ids into the sampler (`tools/server/server-context.cpp:420-424`);
  we feed only the generated ids. Change `Gen::answer` (via `choose`) and `Gen::advance_sampled`'s history together;
  `hw_drafted_sampled_ids_are_the_plain_ids` (`crates/serve/tests/sampdraft.rs`) guards the pair.

**Unowned, small**
- `content: "\n\n"` before a tool call (Qwen3.8, OpenAI tools): from the shared ThinkSplit and emit.
- sched floor: `crates/serve/src/sched.rs:345-375` best_slot lets a 1-id shared prefix beat an empty slot; llama-server
  uses a 0.1 similarity floor. ~10 lines plus a gate.
- Blackwell audit: log the JIT error (`cuModuleLoadData`); `cuStreamBatchMemOp` lacks an attribute check.
- clefvis design (the lead specs `release/clefvis/design.md`): llama.cpp mtmd preprocessing (black pad, 8–4096 tokens)
  chosen over the release's stretch rule; open.
- the test-host runner script: the job's ssh is not retried on a kex reset with no start line (the lead specs its line 36).
- line2's carry-forward items (the lead specs `multiseq2/carry-forward.md`, `[open]` rows) stay there until a round
  takes them.

### The 0.2.2 cut (10-06, line1 — re-cut at 11:50 by the user: "too big; cut it, and finish 0.2.2 faster")

**Freeze 14:00 KST, release right after.** 0.2.2 holds what has landed and the following:
- glmbpdef: on main directly if glmresdiag is not green by 13:15;
- anthropic;
- qualmig;
- glmresdiag, only if green by 13:45;
- slotpoison, only if R1–R4 match by 13:30;
- num3090run (tools; not gating).

**Moved to 0.2.3, still running:**
- q38tslots and q38tseat: bp is slower than one A6000, so they ship with the bp step-penalty fix;
- vision, after visref's verdict;
- Clef vision (`clefvis`): Clef-Flash is multimodal (Qwen3.5-9B backbone; bartowski ships
  `mmproj-Cloudflare_clef-flash-{bf16,f16}.gguf`), and llama.cpp's `/v1/systemone` takes its images through mtmd
  (a4cb4c61 `server-decision.cpp:199-242`, data URLs, at most 8). We refuse them by name
  (`crates/decision/src/request.rs:144`). Needs the Qwen3.5 vision tower on `gpu-vision`'s kernels, the mmproj reader,
  and visinj's injection lifted to a common owner for Body35. Design done (clefvis, 2026-10-06, kept outside the
  repo): tower `qwen3vl_merger` (27 × 1152, heads of 72, learned 48×48 positions, 2×2 merge to 4096, no DeepStack);
  `vis_gemm_bf16` as it is plus five new `vis_` entries (V4.1 md5 unmoved); M-RoPE injection through a per-call rope
  table with no new kernel. Rounds R0 oracle sets (mainline llama.cpp) · R1 preprocess (Mac) · R2 tower (L) · R3
  injection after visinj · R4 decide seat (`--mmproj`, `--image-min/max-tokens`; the refusal's "backbone reads text
  only" wording goes) · R5 one sitting. Preprocessing follows llama.cpp's mtmd (black pad, 8–4096 tokens), which can be
  proven byte for byte; the release's stretch rule is the open alternative;
- residency invariance (E1, eqC, eqA*);
- parity1;
- structured output.

**0.2.3 is Qwen-centred** (user, 2026-10-06, after a public tester with RTX PRO 6000 Blackwell 96 GB cards announced a
Qwen3.8 test against Strata). Owners:
- line1:
  - qwenxml: the Qwen3-Coder `<function=…><parameter=…>` tool-call parser for Qwen3.6/3.8, `ToolFormat::QwenXml`;
    0.2.2 answers their `tools` requests with a named 501;
  - sampdraft: design for MTP drafts on sampled requests. Only greedy requests draft today (`engine.rs:156-163`), and
    an absent `temperature` is 0.8;
  - q38tslots, q38tseat;
  - the IQ card rounds (iqsel, iqgemm, q6khead) for `UD-Q3_K_XL`.
- line2: q38big — the Qwen3.8 plan on 1/2/4 × 96 GB cards (host need, auto ctx, an empty tier on a file that fits),
  with the README's host-RAM rows by card size.
- line3: placeunset — one rule for an unset `--place`, Qwen3.8's bp default included.
- Vision (V3b/V4c), eqA1, eqC, E1: 0.2.4. visserve rides along if it is green after qwenxml.
- After qwenxml: a gate that every shipped seat's template maps to a parsed `ToolFormat`. 0.2.2 shipped two seats
  whose markup had no parser, and nothing pinned it.
- Docker: `container.yml` runs on the tag push before `publish.sh` uploads the assets. Its first attempt failed on
  v0.2.2 with a 404, and the rerun succeeded. Trigger it on the release's publish, or wait on the assets.

**Blackwell readiness** (bwready, an agy audit, 2026-10-06; lead-checked):
- The sm_86 PTX (`.version 8.7`) JITs on sm_120 with driver R570+, which every Blackwell card needs anyway.
- No instruction the kernels use is missing on sm_120.
- The largest dynamic shared request, 100,352 B (`flash_gqa_prefill.rs:2376`), is under the 99 KiB per-block opt-in
  on both 8.6 and 12.x.
- The JIT output fits the 1 GiB default compute cache.
- An unknown card is sized from the driver's census (`devices.rs:145-166`).
- Open:
  - a failed JIT reports only the driver's code: `cuda-core` calls `cuModuleLoadData` with no
    `CU_JIT_ERROR_LOG_BUFFER`. Size M, in the fork; an upstream candidate;
  - `cuStreamBatchMemOp_v2` (`graph.rs:611`) runs without checking `CAN_USE_STREAM_WAIT_VALUE_NOR`, so a card or
    driver without it fails on a driver code rather than a named error. Size S;
  - WSL2 limits pinned host memory. A large host tier there is unmeasured beyond sih022's 3060.
  - Prebuilt cubins (the user asked, 2026-10-07; after 0.2.6): ship sm_89 and sm_120 cubins beside the sm_86 PTX,
    and have the loader pick by the card's compute capability with the PTX as the fallback. Speed gain 0 by the model:
    the driver JIT and offline ptxas already allocate the same registers on all 72 entries (gates3a). What it removes
    is the first start's JIT (10–25 s measured on the A6000; unmeasured on a 5090), the JIT stretching the upload
    (ledger #37), and the risk of a JIT failure. Work: a multi-arch `cargo oxide` bundle, `load_bundle` choosing by
    CC (today it prefers any cubin), the ptx-scan readers that refuse a bundle where a cubin hides the PTX, and the
    release checks and asset name (`cuda-sm86`, pinned by install.sh and the Homebrew formula). An sm_120 cubin
    needs one run on a Blackwell card before it ships; we have none. Size M.
- The audit's "grid 1 on 188 SMs" for norms and the router is a latency term the step already pays on 84 SMs: 0 by
  the model, no round.

**What makes it fast:**
- no new A/B (glmbpdef's effect is glmbp-ab; qualmig is host-only with ptx equal to base);
- the README re-sit is not gating;
- a warm-up `release-build` at 11:55 so the freeze build is incremental;
- the release notes drafted before the freeze;
- no new release clips (0.2.1's stand).

The table below is the morning plan, kept for the items that moved.


Verification is light by the user's rule ("the big verification ran in 0.2.1; verify the changed parts only"). Each
piece lands on its owning gates plus the static checks, with ptx-scan wherever a kernel could move. There is no
full union batch. A same-lease A/B runs only for a piece that moves a dispatch path.

**Landed (main):**
- `4bf06411`, `61c05232`, `23ff9777` q3ilv (line2): Qwen3.6's busy slots in one pass; gate-gpu-qwen35moe-e2e and
  gate-gpu-qwen3-serve green.
- `6cc3e868` iqhost (line1): IQ4_NL / IQ4_XS host dots, 0 ULP against ik on real rows; gate-qdot and
  gate-gpu-qwen4exp-e2e green. Its qdot-rate lease (`docs/cards/iqhost-rate.card`) is still to sit.
- `01d8b285` coldslots (line2), `dbc7951a`: the depth runners' residency column counts the slots passes.
- `c194026b`, `52b163c4`: README numbers on one RTX 3090 and on A6000 + 3090 (rig-log 10-06#num3090); CONTRIBUTING
  welcomes AI-assisted pull requests and pull requests for hardware we do not have.

**In flight:**

| Item | Owner | What it does | State |
|---|---|---|---|
| q38tslots | line1, GLM round | Qwen3.8 several slots in one pass on `--place bp` (the tier sized to the step port's 8 columns, `body38.rs:3957-3962` refusal gone) | running; spec `specs/release/q38tier/specs/q38tslots.md` |
| q38tseat | line1, after q38tslots + num3090run + qualmig | the qwen38 seat runs one pass on every placement (`pass_of_slots` loses `!tiered`) | spec ready |
| num3090run | line1, opus round | the runners time `--place a` on a lone 3090 (the server's own plan and residency); Qwen3.8's load line names its cards through `generate::card_words` | running |
| qualmig | line2 | every seat's rounds through `rounds::step_round` / `pass_round`; host only, ptx equal to base | gates on the round ledger |
| slotpoison | line2 | a host tier that refused after a launch releases the card's waits (no server hang) | in only if R1–R4 match today |
| glmresdiag | line3 | GLM's residency diagnosis flags and one residency clause owner | four-key rerun; GLM static may miss 0.2.2 |
| glmbpdef | line3 | the GLM seat's unset `--place` is `bp` when a second card is visible and the plan has room (glmbp-ab +13.0 % ± 2.8 decode, +11.1 % ± 0.5 pp512) | after glmresdiag |
| vision V3b/V4b/V3c/V4c | line3 owns the landing | V4.1 images: visinj (engine injection), visserve (API), visref (the smalinin-fork oracle, KLD and top-1 against a text-only control band, real-image answers to a vision judge), visseat (the seat) | visserve rebased; visinj in mutants; visref on the box; visseat to spec |
| eqA1, eqC, E1 | line2 | residency invariance as the default (below) | eqA1 and eqC running |
| anthropic | line1, opus round | `/v1/messages` and `/v1/messages/count_tokens` as llama-server serves them | running |
| parity1 | line1, after anthropic lands | `--api-key`, `/v1/responses` (+ `/input_tokens`), `/v1/completions`, `/chat/completions/input_tokens` | to spec |

**Re-sit for the README** (one hold, after num3090run): the following rows.
- V4.1 on the 3090 at `--place a` (residency on).
- Qwen3.8 bp, one stream and two.
- Qwen3.6 two-request on the 3090. The 10-06 window read 254.3 / 254.7 / 254.8 but carried [cpu-busy] [other-busy]
  [cold], so it is void.
- `q38tbp-gap` (where the bp step's +5.92 ms sits).

**Decisions of the day:**
- **Qwen3.8 on two cards** (design `specs/release/q38tier/report`):
  - The prompt is already batched over the tier (`d6ca8ed2`). Only the several-slots pass was missing.
  - bp is slower than the A6000 alone. One stream measures 44.95 tok/s (runner-rejected rows) against 61.22. Two
    streams after q38tslots are predicted at 63..78 against 82.70 [derived].
  - So Qwen3.8 keeps `--place a` as its recommendation and gets no bp default.
  - The lever is the bp step penalty, 123 µs a layer, up to +36 % [derived].
- **Residency invariance** (eqdesign, `specs/multiseq2/eqdesign/report.md`):
  - The user first chose an opt-in `--strict`, then withdrew it ("decided too early; handle it as fully as we can").
  - The goal is invariance on by default: the host takes the card's q8_1 rule (A), and one slot-order combine runs
    across the tiers (C).
  - Predicted cost [derived]: V4.1 decode −0.1..−0.4 %, prose prefill 0..−1.8 %, lcg prefill 0..−10 %. GLM decode
    ≤ −0.8 %. Qwen3.8 0..−1 %.
  - E1, the host bench of the card rule, measures the one open term before eqA2 wires V4.1.
  - If E1 shows a real cost, bring the number to the user before any opt-in mode.
  - 0.2.2 takes E1 and C if they are green today. eqA2 (V4.1), GLM and Qwen3.8 follow.

### llama-server parity (10-06, line1 — the user: "what llama-server does that we do not"; read from llama.cpp `9e47962ef` `tools/server/server.cpp:250-372` against our `crates/serve/src/api.rs:769`, `:849-865`)

| Gap | What uses it | Size | Release |
|---|---|---|---|
| `/v1/messages`, `/v1/messages/count_tokens` (Anthropic) | Claude Code, the Anthropic SDK (`ANTHROPIC_BASE_URL`) | S–M, serve only | 0.2.2 (round anthropic) |
| `--api-key` | any server reachable past localhost; today there is no key check at all | S | 0.2.2 (parity1) |
| `/v1/responses`, `/responses`, `/v1/responses/input_tokens` (OpenAI Responses API) | Codex CLI, new OpenAI SDK clients | S–M, a conversion layer like anthropic's | 0.2.2 (parity1) |
| `/v1/completions` (OpenAI text completion) | OpenAI-compatible text clients; we serve `/completion` and `/completions` only | XS | 0.2.2 (parity1) |
| `/chat/completions/input_tokens`, `/v1/chat/completions/input_tokens` | token counting before a request | XS, shares count_tokens' core | 0.2.2 (parity1) |
| `response_format` (JSON mode), `json_schema`, `grammar` | structured output for agents and apps; refused by name today (`api.rs:849-865`) | M–L: a grammar-constrained sampler on every seat | 0.2.3, first |
| `logprobs`, `top_logprobs`, `n_probs` | eval harnesses, some clients; refused today | S–M: per-token top-k of the head's logits | 0.2.3 |
| `n > 1` | several answers a request | M: the slots | later |
| `/infill` (FIM) | editor completion plugins; needs a model with FIM tokens | S | later, with a FIM-capable model |
| `/v1/chat/completions/control`, `GET/DELETE /v1/stream`, `/v1/streams/lookup` | stop a running generation, reattach a dropped stream | M | later |
| embeddings, rerank, audio transcription, LoRA adapters, `/models/load`·`/unload` (router mode), web UI, `/tools`, `/cors-proxy` | — | — | out of scope: no such model or mode in bloomery |

Rule for each row: llama-server's handler and its `tools/server/tests/unit/test_*.py` cases are the oracle. The cases
port to `crates/serve/tests/`, one test per contract. An unsupported field stays refused by name until its row
lands.

### The 0.2.1 cut (10-05 night → 10-06, line1 — the hold below is lifted: 0.2.1 waited for multistream on every family)

**In the train** (on main `6bcb1168`, version `c7eb555e`): every generative seat's slots are resident sequences
(V4.1 `a03e3612`·`5b7973ba`, GLM `22a80509`·`354eb29a`, Qwen3.6 `cb2f4687`); one pass of the busy rows on a whole-card
Qwen3-30B, V4.1 (two-row slot pass `008cb859`), GLM and Qwen3.8 (drafted windows O3c `285ad4d0`, glmseatdraft; plain
rows q38pass `c6008b16`); the GLM skip path pinned (glmskip `02d0a0b7`); the residency diagnosis owner (reslift
`ce552605`); GEN_SLOTS arms for V4.1, GLM, Qwen3.8 (sb41land, glmslots); the prompt-quantum mechanism with no seat
opted in (promptlv `d73f4479`); the vision encoder's scratch once a load (v3s `9bd5992a`). No seat takes turns any
more: `serve::SwapEngine` is built only by the serve crate's tests, and `bind::Parallel::of_turn_slots` only by
`bind.rs`'s own tests (census021, at `c7eb555e`).

**Morning branches (not in 0.2.1):**
- **slotpoison** (line2): green on glm5next-e2e, ds41-step, qwen3moe-e2e, qwen35moe-e2e; `gate-gpu-qwen4exp-e2e` red
  on its H5 window — Body38 refuses `select(1)` after a failed two-slot pass while a verify waits for its commit (an
  engine-owner question: should the poison path clear that wait). Also open: a poisoned tier that refuses after a
  launch without `release_all` hangs the card wait (reached only after a named device fault on a host-tier load).
- **q36rows** (line2): Qwen3.6 one pass (`Body35` gains `SlotRows`); red at 10-06 03:49; tree kept.
- **promptseat41** (line1): V4.1 opts into the prompt quantum at the window ring's rows (`Body::ring_rows`, 128);
  Mac green and the round-ledger trio green on base `14912d3d`; conflicts with stgseat2 in
  `serve_seats/ds41.rs`, `ds41_serve_levers.rs` and the ds41 schema (both add `BLOOMERY_STEP_STATS` wiring); box proof
  (q1 residency off, q2 default, the mutant) not run. Tree `bloomery-promptseat41`.
- **glmbpdef** `830e69f9` (line3): GLM `--place bp` when the tier holds ≥ E* = 526 experts — lands only if the glmbp
  sitting's lower bounds clear 0.
- **glmresdiag** (line3): GLM's wiring of the shared residency diagnosis, and the A6000 margin run at positions 20/12.
- **visinj / visserve** (line1): V4.1 vision V3a/V3b and V4b; GLM continuations from their `*-spec-c.md`.
- **detinv** (line1): placement-invariant expert arithmetic, the card mirroring the host qdot (q8_K x, q8_2_x4 h, the
  host sum order) and one int64 fixed-point combine owner — +0.2 % centre, +1.2 % worst [derived], size L.
- **qualmig** (line2): glm/ds41 `step_slots` and the GLM/qwen38 `pass_slots` onto the rounds helpers.
- GLM's sampled rows in one pass (a zero-proposal window; four owners) — design after 0.2.1.

**census021's outside items** (`c7eb555e` lines): the elastic-park code is dead (`crates/gpu-gates/src/bind.rs:424-551`,
`:711-714`, `:1047-1053`, its tests `:2215-2288`; delete or re-point, M); the turns half of the serve worker
(`crates/serve/src/swap.rs:66`, `crates/serve/src/worker.rs:721-1169`) is reachable only from `tests/slots`
(keep-or-cut, L); `bind.rs:759-764` still lists landed seats as future (S); the qwen3 seat's `load`/`listening`
records carry no `total` (`serve_seats/qwen3.rs:652-663`, S); qwen38's `BreakEven::of` stands `PLAIN_TPS` in for the
prompt rate under `--place bp` (`serve_seats/qwen38.rs:327-338`, S/M); the decide seat answers `--parallel` with a
generic `unknown argument` (`serve_seats/decide.rs:182`, S).

### 0.2.1 준비 회차 (10-03~04, 리드 — superseded by the cut above)

**착지 전부(main `da00c5d4`까지, 각 트랙 리드 검증 후 ff-머지·푸시·track 청소):**

- **좌석 ctx 전면**: qwen3 통짜(`7fab4e21`)·placed 폴백(placectx `ded96616`, 바닥 expert 분할 유지 최대)·qwen38 fit 마진(4096→40,704)·glm(2048→16,384, 공유 소유자 serve_seats::ctx, glmctx `5bb0b045`).
- **게이트 빚 5절 닫힘**(gatedebt `75d70794`); **cleanup 7항목**(`9110b7d4`; stub 실패는 머신 전체 pgmajfault 환경 노이즈 — ds41/qwen3moe 설계로 수선).
- **탄성 `--parallel` + qwen38 MTP 재결합**(parwave `88b0c888`; 기본 슬롯 min(4, 1+park/state 예산), 플래그는 상한; qwen38 좌석 `--parallel`+`--park-ram`, 뮤턴트 4종 red).
- **kvq8 3조각 완결**(형식 `00034f5c` → 읽기 `a5d233be` → 배선 `28ff8c03`): `KvPlanes`가 적재의 단일 캐시 형식 선택, 레버 `BLOOMERY_QWEN3_KV` + 좌석 `--cache-type-k q8_0|f16`(`--cache-type-v`는 이름으로 거부), 예산 17/16 B/value가 whole/placed ctx 탐색 전 경로에 — **자동 ctx f16 49,152 → q8_0 92,160 = 1.875× (기능 실측 3090)**, 계획 kv_bytes 132,120,576 → 70,189,056 B(정확히 17/32). 소유 게이트 3종 리드 재실행 초록; A6000에선 두 형식이 261,120에 닿아 성장 관계가 공소 → 17/32 계획항 핀(qwen3moe-e2e)과 resident-delta 관계(qwen3-serve)가 뮤턴트를 죽는다. 기본 전환은 별도 결정(레버 opt-in 유지).
- **`reasoning_budget` 요청 필드**(thinkcap `2ff186a1`, kvq8-3 대기 중 리드 설계): llama-server `--reasoning-budget`를 요청 단위로 — 프롬프트가 `<think>`로 스팬을 열 때만 살고, 스팬 열린 채 생성 id N개(0 포함; -1/생략 무제한)면 서버가 `</think>` id를 강제 먹여 닫는다. 엔진 트레잇 불변(`next(last)`의 서버 소유 피드) 덕에 트레잇 변경 없이 `Gen::answer` 대체점 + advance 게이트(`left < rows`면 단보)로 구현; close가 실제 컨텍스트에 들가는 것을 ds41 좌석 절 6개가 증명(자유 실행 8 id → 9번째 강제 close → continuation이 close를 프롬프트 id로 먹인 새 실행과 같음, 후속 턴 프리픽스 유지). reasoning_effort·chat_template_kwargs에 이어 빠진 마지막 reasoning 노브.
- **jitovl**(KEEP, `d4d5bc2d`): 번들 JIT를 적재 업로드 옆 스레드로. 측정 손익 0 — **드라이버가 same-context 업로드와 cuModuleLoadData 컴파일을 직렬화한다**는 것이 이 라운드의 실제 발견(ledger #37, cubin 페이로드가 max(JIT, load)의 길). 게이트 8 초록, ptx-scan 표 동일(551+406행, 번들 총바이트만 +151B 메타데이터 성장 — 엔트리 불변), unsafe 핀 1579/160 합산 해결.
- **smallfix**(`421050a1`): bp 손익의 근거가 qwen38 two-card 임대 A/B(`docs/cards/q38tier-ab.card`)를 기다린다고 코드 옆에 명명, /slots 낡은 줄 삭제.
- **출시 기계**(0.2.0 저녁~): `tools/release/publish.sh`(태그·양쪽 크레이트 버전 점검, 박스 재검증, build.sh 이름 그대로 업로드, tap 범프) · install.sh sha 수정 · container.yml actions 버전업. 채널 검증 상태는 C절 참조.

**QA 클립 (toktape 0.7.1, 10-04, A6000, functional — 임대 밖 숫자):** 4/6 녹화·허브 게시 — qwen3 f16 `slot_ctx 49152` agg 42.7 tok/s [tape](https://tape.midagedev.com/r/aay2zmi5njm5pgx2dk32) · **qwen3 q8_0 `slot_ctx 92160`** agg 38.4 [tape](https://tape.midagedev.com/r/wsmcsgk2yn4mszpnysvx) (자동-ctx 1.875×가 테이프 안에서 직접 보임; ~~스트림당 −9%는 스칼라 q8 읽기 경로~~ 정정 10-05: 디코드는 mma 패스이고 두 테이프는 ctx가 다르다(slot_ctx 92160 대 f16 팔). −9 %는 같은 ctx의 비교가 아니므로 형식 탓이 아니다. f16 기본 경로의 소스는 kvq8 전후로 바이트까지 같다(line3 감사 M15). 정식 A/B는 별도 결정) · glm place a `slot_ctx 16384` 17.9(추론 토큰 = 전체) [tape](https://tape.midagedev.com/r/43p2wqvh7f4g4zsdnqsk) · qwen38 2스트림 `slot_ctx 35840`(A6000 마진 규칙) 35.6 [tape](https://tape.midagedev.com/r/fhrkqev692cijuhen4b4). 미녹화 둘: **ds41** — V4.1 9샤드 + 호스트 티어 SwapMachine 적재가 toktape 15분 대기창을 넘김(다음은 `--wait 30m` 또는 예열 서버; 서버 자체는 건강했다) · **decide** — `/v1/chat/completions`가 없는 `/v1/systemone` 와이어, `toktape decide` 동사로 찍어야 한다. 클립 스크립트가 이 회차에서 배운 것: 서버 스폰은 서브셸 `( nohup … & )`로 떼어야 ssh가 닫힌다, 정지는 `pkill -x bloomery-serve`(패턴 `-f`는 자기 명령줄을 죽인다), 라벨은 `--tag`(`--label` 없음), decide 좌석엔 `--parallel` 플래그 자체가 없다, ds41 파일은 V4.1-Flash(Q3_K_M 9샤드)이지 V4-Flash가 아니다(258 피처 이름 거부가 올바르게 동작).

**보류 시점 (10-04, 사용자 결정 — 재개 조건):** 컷 직전까지 와 있었다(양쪽 크레이트 범프 → `just release-build` → `publish.sh` → 태그만 남음). 재개 전에 볼 것: 아래 qwen4exp-mtp 빨강(0.2.1의 qwen38 MTP 경로), 그리고 릴리스 노트가 인용할 A/B 카드 값(q38tier-ab 미시행).

**이 회차가 남긴 열린 것:**
- **`gate-gpu-qwen4exp-mtp` base 빨강 (S)**: `Mtp38: rows 0..8 of the Pass arena as positions 55..63 for a walk from 56: the arena holds positions 56..64` — walk 시작의 경계 off-by-one 버그 후보. parwave가 착지 배치에서 이 게이트를 안 돌렸고(Seq38 꼬리 clamp 둘이 이 문자와 닿는다) a5d233be에서도 빨강. **0.2.1의 qwen38 MTP 기능이 닿는 경로라 출시 전 검토 권고.**
- **`props_engine_bytes_are_the_plans` 센서스 빨강(셋째 사례, B절)**: live free-bytes 배치 vs 게이트의 정적 plan_gate 숫자 ~300 MB 어긋남. `weekly-gpu-ds41-serve`의 `&&` 사슬을 끊어 draft·bp 팔을 못 돌게 한다.
- ~~**parwave의 serve측 슬롯 경합 (S, 미수선)**: 슬롯 ≥2에서 이전 요청의 해제보다 먼저 온 요청이 LRU로 안 쓴 슬롯을 가져가고 슬롯 주소 `erase`가 다른 슬롯의 남은 것을 지운다(ids는 무스위치 실행과 동일로 검증됨). 게이트들은 `--parallel 1`로 고정.~~ **Split (10-05, slotrace):** (a) the request-arrival choice is closed by fslot `9f103368` (`end_request` releases before `Done`, the tie rule prefers the engine's slot); (b) the erase is real but sits in `run_turns`' switch before a slot action (`worker.rs:655-663`), fixed on branch `slotrace` `06860ce4` (two `hw_` gates in `tests/slots/mod.rs`, red before) — in the 0.2.1 batch.
- **선결 게이트 빚 둘 → 닫힘**: `gate-ds41-place`(테스트 strip이 free_bytes/held_by도 지우게, `f9c366ea`) · `gate-ds41-load` check v(jitonce 유지 모듈의 4 MiB 첫 드롭을 PIN(2026-10-04) `2×PINNED_GRANULE`로) — jitovl 착지 배치가 둘 다 초록으로 재확인.
- **placectx 열린 끝**: 여유 큰 카드에선 m1형 뮤턴트의 답이 정답과 우연히 같다 — 적재된 서버 옆 교차 센서스 비교가 필요.

### 다음 릴리즈 백로그 (10-04 수집, 리드 — 0.2.0·설치 채널 뒤의 열린 것을 한 곳에; 중복 줄은 아래 각절이 주인)

**범위 결정(10-04, 사용자)**: **0.2.1 소형 먼저** — A(서빙 견고성·UX) + B(게이트 빚) + C(출시 채널 빚) + D(청소 트레인) + GLM 조기 레버 둘(P=0 기본 XS·staging 창 밖 멈춤, 각각 아래 조건 뒤)을 넣고, E의 나머지(prompt-call pick·glmnext 레버·callstream·qwen38 사다리·warm 재측정 시팅·새 모델 행)는 **0.3.0**으로 간다. 0.2.1의 숫자 표는 갱신하지 않고 릴리스 노트가 A/B 카드 값을 조건과 함께 인용한다(전면 warm 재측정은 0.3.0의 시팅).

**A. 서빙 견고성·UX (사용자가 바로 겪음)**
- ~~서버 견고성 셋~~ **이미 착지(10-04 확인)**: `MAX_CONNECTIONS` 64 + Permit 503(`api.rs`), logits 재사용 버퍼(`genloop.rs` `logits_out()`), 초과 프롬프트의 400 `exceed_context_size_error`(`api.rs:1486`) — 출시 트랙 절의 이 세 줄은 낡았다.
- ~~`--ctx` 기본을 모델 학습 컨텍스트에서~~ **qwen3·glm 좌석 착지(10-04, `7fab4e21`·glmctx)**: qwen3의 통짜 적재는 학습 컨텍스트를 카드 여유에 맞는 최대(1024 단위, 하한 4096)로 상한; glm 좌석은 항상 배치 적재라 계획이 감당하는 최대(하한 2048, qwen38의 마진 규칙이 카드 전문가 1 GiB 이상 안 잃게, `serve_seats::ctx` 공유 소유)를 타고, stderr에 `ctx rule=…` 한 줄. 남은 것: qwen38(4096 기본 유지가 의도), ds41은 32k 기본 의도대로 둠.
- 탄성 `--parallel`: park 예산이 감당하는 만큼 기본, 플래그는 상한 (S) — 같은 미룸.
- Qwen3.8 MTP 재결합 → qwen38 좌석 `--parallel` (S–M) — glmsave의 공유 park/unpark 위 `Seq38`(glmsave2 보고 §6).
- ~~서빙 작은 것들: `partial_path` 프로세스 단위 충돌(원자 카운터, S) · `http.rs` 퍼센트 디코딩(S).~~ **Already in the code (10-05 check):** `genloop.rs:817` `partial_path` (pid + a per-process count; test `partial_paths_are_distinct_per_save`), `http.rs:63` `percent_decode`. slotsnap 절 참조.
- 빈 캐시 첫 시작의 마지막 JIT가 직렬 (M): 번들 JIT ~7 s를 적재 업로드 옆 스레드로 → 첫 시작 ≈ max(JIT, load). line3 절 참조.
- memguard 잔여: 홀드된 카드 위 serve 응답 비교 한 줄 · auto-placed 실행의 `--prefill gemm` 거부가 적재 뒤에 온다(좌석 문서에 이미 적힘).
- **lane X의 센서스 타는 핀이 같은 레인 앞 팔의 잔류에 흔들린다 (S, 10-04 ctxauto 묶음에서 발견)**: qwen38-serve의 `ctx_line_prints_the_fit_and_the_margin`이 glm 서버 SIGKILL 직후의 낮은 여유 판독에서 1 GiB 마진 경계가 385 KB 밀려 빨강, 단독 재실행 초록. 게이트가 카드 여유에 타는 핀을 절대값으로 쥐는 곳마다 같은 모양 — lane X가 다음 팔을 띄우기 전 카드 여유가 안정될 때까지 기다리는 것(gpu-gate.sh 또는 gate-batch)이 일반 수선, 아니면 그 핀을 서버와 같은 lost() 걸음에서 유도. glmctx 회차(10-04) 같은 모양 재확인: 병렬 회차의 게이트가 카드를 쥐고 있는 동안 3회 빨강(게이트의 재유도가 좌석의 줄과 389 MiB 어긋남 — 서버의 `plan` 줄이 플러시되기 전에 죽어 `card_free` 읽기가 빠지면 게이트가 여유 없이 짜는 모양과 맞물림 [추정]), 조용한 박스에서 단독 초록. **같은 패밀리 셋째 사례 (10-04, thinkcap이 분리)**: `gate_ds41_serve`의 `props_engine_bytes_are_the_plans`가 base `d03e788f`에서도 빨강 — 서버의 live placement(free-bytes 적응, `card_experts=1128`·온카드 `ngram` 클래스)가 게이트의 정적 `plan_gate` 숫자와 ~300 MB 어긋난다(같은 회차 초반엔 초록이었으니 기계 상태가 도는 중). 이 빨강이 `weekly-gpu-ds41-serve`의 `&&` 사슬을 끊어 draft·bp 팔이 그 회차에 못 돌았다(그 팔에는 budget 절이 없다).

**B. 게이트 빚 (증명 구멍, 모두 절 주인이 있는 것의 이름만)**
- ~~MODELS/FIRST_START 상수 줄 절 · qwen3 스왑 ids-동일 절 · `plan_nextn` FrontOver FAIL-first · serve 게이트의 drafted CLI arm 컷 · q38sel 풀 합 순서 절~~ **착지(10-03, `gatedebt`)**: 넷은 이번 라운드가 절과 뮤턴트 빨강으로 닫았고(clef-serve·qwen3-serve·glm5next-residency·glm5next-serve), 풀 합 순서 절은 이미 `f6a62a52`(poolord)가 싣고 있었다(트리아지 줄이 낡았다; m01 빨강은 이번 라운드가 박스에서 다시 증명).

**C. 설치·출시 채널 (0.2.0 저녁 작업의 빚)**
- **publish 절차 스키 없음 (S)**: 이번 애셋 이름 사고(`release-upload.tar.gz`로 404)는 수동 업로드 탓 — `tools/release/publish.sh`가 박스에서 타르볼·sha를 받아 네 검사를 재확인하고 build.sh가 쓴 이름으로만 업로드하며, 릴리스 body의 Install 절을 버전·sha와 함께 갱신한다. 크레이트 버전(bloomery-serve·gpu-gates 둘) 올리는 것도 절차에 넣는다.
- **채널 검증 상태 (10-04, 사용자 결정: 테스트 호스트에서 GPU·brew 전수검증은 하지 않는다)**: 검증된 것 — formula의 URL·sha256 바이트 정합과 파싱(맥 `brew fetch --bottle-tag=x86_64_linux`), ghcr 이미지 pull·CPU `--version`(맥 linux/amd64), curl|sh 설치자 end-to-end(테스트 호스트 WSL, 0.2.0 당시 8/8 응답 동일). 미검증 — `--gpus all` GPU 패스스루(도커 데몬이 nvidia-container-toolkit을 요구했고 설치는 취소), `brew install` 완주(실리콘 x86_64 brew 머신 없음). GitHub Actions의 ubuntu-latest에서 formula 빌드만은 검증 가능(비-GPU, --version 테스트 블록) — 후보로 남긴다.
- brew formula 실설치 검증: 맥의 `brew fetch`는 URL·sha를 뒀고 formula 파싱은 됐으나 전체 `brew install` 완주는 이 맥의 QEMU 컨테이너에서 불가했다(SSSE3 게이트·TTY 프로브·popen 교착). brew가 있는 x86_64 리눅스 한 대에서 한 번(S, 테스트 호스트 WSL에 brew를 설치할지는 사용자 결정).
- 도커 GPU 경로 실기 검증: ghcr 이미지의 `--version`까지는 검증; NVIDIA Container Toolkit 호스트에서의 서빙 실행은 한 번도 안 돌았다(맥에 NVIDIA 런타임 없음, 박스에 docker 없음).
- container.yml의 actions가 Node 20 deprecation 경고(버전 올리기, XS).
- 다음 릴리스부터 workflow가 자동으로 이미징한다(v* 태그) — 태그 푸시 = 이미지 게시임을 release 절차 문서에 한 줄.

**D. 청소 묶음 (XS~S 모음, 익스프레스 트레인 한 대)**
- `body35.rs:2`의 Clef backbone 이름 (XS) · A6000 이름 주석 넷 (S) · `recipes.py`의 `bind::` 테스트 수 핀 (S) · Body35 카드 형식·coverage 핀 (S, line3 절) · decide 좌석 listening 줄을 record Kind로 (S) · `depth-glm5next-stub` 매번 다른 케이스 실패(원인 모름, 조사 포함, M) · LANEPREFETCH 기본 on 플립(XS + V4.1 noninf 시팅) · qwen38 bp 손익분기의 프롬프트 률 한 번 (S).

**E. 헤드라인 성능 후보 (0.3.0의 살코기 — 아래 각절에 상세)**
- GLM: prompt-call pick (M, 가장 큰 레버) · `knee` 규칙 프리셋 · 창 밖 멈춤 staging. glmpaper-replay 절 참조.
- glmnext 잔여 레버: pack scale 경로 벡터화(+5.6 %), MLA front 깊이 기울기, 공유 expert GEMM.
- callstream(착지, 기본 off): pp 미스의 처분과 레버 전환. 재구성 절 참조.
- Qwen3.8 레버 순서(사용자 09-28 지정): 배치 프리필 → 두 카드 residency → raw Q5_1 → MTP.
- **공개 숫자 warm 재측정 시팅**(사용자 결정 09-28 "glm의 프리필과 qwen3.8의 개선이 명확해진 다음에 재자"): GLM 프리필 세 연착지(glmswap +36 %·glmgemm2 +13 %·glmnext +8.5 %)로 조건이 열렸다 — qwen38 개선을 어디까지 넣고 재지을지가 0.3.0 범위와 같은 결정.
- 새 모델 행: clefgguf(llama.cpp #29831 머지 뒤, ~360줄) · Kev-4B·lev 행(~820줄). line3 절 참조.

**F. 다음 버전에 닿는 사용자 결정 대기**
- 공개 시점(M1 숫자만 vs M2 함께) · 서빙 호스트 집합 잠금 기본(S) · skip-softmax·SWA bounded replay(손실 기법, 무손실 소진 뒤 재검토 조건 그대로).

### 0.2.0의 날이 남긴 것 (10-03 밤, 리드 — decideseat·q3off·slotswap·glmsave·P3·seatpick·P4·memguard·glmnext 착지, 8d62f74a·68f72d68)

- **Qwen3.8 MTP 재결합 (S–M)**: glmsave가 `mtp.rs`의 park/unpark를 공유 코드로 넣었다. `Seq38`에 스토어
  행과 held, 아레나의 Wrote/Held 위치 기록, 좌석의 `drafted.park()/unpark()` (glmsave2 보고 §6). 그 뒤
  qwen38 좌석도 `--parallel`.
- **`--ctx` 기본을 모델에서 (S, 0.2.1 후보)**: 학습 컨텍스트에서 읽고 메모리가 못 받으면 이름 붙인 거부.
- **탄력 `--parallel` (S, 0.2.1 후보)**: park 예산이 감당하는 만큼 기본, 플래그는 상한 (오늘은 llama 호환
  고정값 2).
- **flow 계획 핀은 여유를 탄다 (알림)**: `routes.py`의 계획 핀(2651)은 records-refresh 당시 카드 여유에
  의존한다 — 홀드된 카드에서 재생성하면 옮겨 적을 것 (PIN 주석 참조).
- **memguard 뒤에 남은 것**: 홀드된 카드 위 serve 응답 비교 한 줄(에이전트 보고 §7); auto-placed 실행의
  `--prefill gemm` 거부가 적재 뒤에 온다(좌석 문서에 이미 적힘).

### What glmquality left (line3, 10-05 — a read-only review of `crates/gpu-glm5next/src`, 16 files)

No silent-failure violation found. F6 (three copies of the embedding-row read) and F11 (host `as u32` narrowing) are
round glmq1; F10 was dropped (`GemmFront::act` and `project` differ on purpose: `project` refuses the SwiGLU rows).

- **F2 — `GlmHost` is a copy of the common `HostRun` (M). First round after 0.2.1.** `crates/gpu-glm5next/src/host.rs:23`
  repeats `crates/gpu/src/host/run.rs:30` field for field, with the same `experts_into`/`experts_union_into` bodies and
  the same refusal strings, and no measured-gain note. `HostRun::prepare_union` is also the stricter of the two (it
  refuses `cols` past what was made). Fix: `GlmHost` becomes `HostRun` built with GLM's layer lookup closure. Proof:
  move class (ptx-scan `generate_glm5next` equal); a gate clause matching a `GlmHost::` refusal text re-pins with its
  dated attribution. `Ds41Host` (`crates/gpu-deepseek41/src/chain/ffn.rs:1736`) is a third variant of the same
  adapter and follows in the same round.
- **F1 — the Steps feed has two marks walks with different failure rules (S, needs a decision).**
  `crates/gpu-glm5next/src/body.rs:1954` (`prompt`, reached by `feed` Steps and `prompt_with(Steps, None)`) steps a
  segment between marks at a time and passes a failed step's error up with the model standing mid-prompt.
  `crates/gpu-glm5next/src/prefill.rs:882` (`steps_with`, reached only with a sink) steps one id at a time and takes
  the model back to the call's start (`take_back`). Whether a failure rolls back depends on whether a sink was passed.
  Pick one rule, then one loop. Opt-in path only (`BLOOMERY_PREFILL=steps`, refused under a residency).
- **F3 — `refuse_steps_under_residency` twice (S).** `crates/gpu-glm5next/src/body.rs:2447` and
  `crates/gpu-deepseek41/src/body.rs:193`, the same rule and the same user-facing text; only ds41's has a unit test.
  One function beside `Residency` in `crates/gpu/src/host/swap.rs`, with the test moved beside it.
- **F4 — `take_back` twice (S/M).** `crates/gpu-glm5next/src/prefill.rs:1267` and
  `crates/gpu-deepseek41/src/body/prefill.rs:637`: the same branch (a fault passes, else `keep_point` and `rollback`),
  the rollback-failed message word for word. One helper beside `GpuModel::rollback`.
- **F5 — `PrefillMode` twice (S).** `crates/gpu-glm5next/src/prefill.rs:161` and
  `crates/gpu-deepseek41/src/body/prefill.rs:166`, the enum, `from_name` and `name` byte for byte; it is the type of
  the one lever row `BLOOMERY_PREFILL`. It moves into `bloomery_levers`, re-exported by each body.
- **F7 — routed stack names formatted on the step path (S/M, A/B).** `crates/gpu-glm5next/src/ffn.rs:296`
  (`stack_names`: three fresh `String`s and three map lookups a card layer a row a step, from `card_slots`, `card_rows`
  and the tier) breaks the crate's own contract (`crates/gpu-glm5next/src/tensors.rs:1`: names made once at load, the
  step "formats none"). The three names go into `FfnNames::Moe` at load. Dispatch-path touch: a same-lease A/B with an
  A/A arm.
- **F8 — a third FNV-1a, this one in a library crate (S).** `crates/gpu-glm5next/src/prefill.rs:1400` beside
  `crates/gpu-gates/src/lib.rs:446` (`Fnv1a64`, public) and `crates/gpu/src/host/swap.rs:2963` (`counts_digest`).
  `Fnv1a64` moves into `bloomery_gpu` (gpu-gates re-exports it) with a `u16`-words method for the f16 planes.
- **F9 — the Q4_K/Q5_K entry dispatch written four times (M).** `crates/gpu-glm5next/src/ffn.rs:536` (`card_slots`),
  `ffn.rs:719` (`card_rows`), `crates/gpu-glm5next/src/tier.rs:297` (`enqueue_block`) and `tier.rs:376`
  (`enqueue_layer`); a new routable type is four edits. One gate·up/down helper pair in `ffn.rs` for both pairs.
  Proof: ptx-scan equal.
- **Seal `SlotRange` (S/M, after 0.2.1; qual1-M3).** `crates/gpu/src/model/slots.rs:178` has public fields, while
  its one constructor, `GpuModel::slot_ranges` (`slots.rs:507-551`), lays the ranges from row 0 with no gap or overlap.
  So the bodies' own tiling checks guard a state no caller can reach today: `crates/gpu/src/arch/qwen3moe/body38.rs:4254`
  (`slot_rows`) and `crates/gpu/src/arch/qwen3moe/slot_pass.rs:241` (`check`). GLM's `Body::refuse_slots`
  (`crates/gpu-glm5next/src/pair.rs:579`) has none. Make the range set constructible only by `slot_ranges` (private
  fields, or a `SlotRanges` newtype), then delete the two body checks. Proof: move class; the slot gates of the three
  bodies stay green.
- **From the GLM two-card cards (glm2card, `docs/cards/glmbp-ab.card`, `glmbp-pp.card`) — four tier items:**
  - *The tier's prompt block on the tile path (M).* `crates/gpu-glm5next/src/tier.rs:281` still serves a prompt
    block by 8-token chunks of `_sel` launches, which re-read each slot's expert: ~8.6 GB of 3090 reads a
    layer-batch [derived] where glmnext's tile path would read ~0.6 GB, and fewer enqueue calls on the serve thread.
  - *Packed tier rows for GLM (S).* `crates/gpu/src/host/tier.rs:831` defaults `block_rows` to `BlockRows::Staged`,
    which GLM keeps: every slot's row crosses PCIe, 67.1 MB a layer-batch, against ~9.25 MB `Packed` [derived].
  - *The stage card's reserve taken off the tier too (S).* `crates/placement/src/placement.rs:1792-1801` hands the
    tier's `Fill` the same `reserve` (NextN bytes, arena, prompt front, card tiles, group units, ~628 MB) though the
    tier uses none of it: ~45 tier experts fewer (1,546 against 1,501 [derived]), ~+0.3 % decode under bp.
  - *`BLOOMERY_STEP_STATS` beside the draft (M).* `crates/gpu-gates/src/bin/generate_glm5next.rs:403` refuses the
    probes beside the NextN draft, so a drafted arm cannot print its host slots or tier hits; the two-card card had
    to read the tier through `host_experts` differences.
- **Outside the crate (from the same review).** `crates/gpu/src/weights.rs:549`: `Weights::get` is a
  `BTreeMap<String, _>` lookup, so every body pays name lookups on the step unless it resolves at load; a load-time
  handle is a design question (M). The Q8_0 block geometry has four private owners
  (`crates/gpu-deepseek41/src/chain/glue.rs:82`, `crates/gpu-glm5next/src/body.rs:658` writes `n_embd / 32 * 34`,
  and two in `crates/gpu/src`) while `gguf::quant` exposes `blck_size`/`type_size` (S). The attention scale
  `1 / sqrt(head_k)` is computed at each call site (`crates/gpu-glm5next/src/prefill.rs:2362`,
  `crates/gpu-glm5next/src/mla.rs:338`); one `Dims` field set at load (XS).

### What jitonce, relfollow, sysone and decideseat phase 1 left (line3, 10-03 — 412367f3, 2e0189f2)

- **Raw bundle loads outside `shared_module!` (S).** `crates/gpu-vision/src/{attn,mlp,norm,rope2d,aligner,gemm_bf16}.rs`
  and `encoder.rs:201` (7 loads per vision encoder), and `gate_kquant.rs`/`gate_swap.rs` in gpu-gates. One line each.
- **The empty-cache start's last JIT runs serially (M).** One bundle JIT (about 7 s [derived]) before the weights
  upload. Running it on a thread beside the upload brings an empty-cache start to about max(JIT, load) [derived].
  Upstream shape: a per-context module cache or a generated `load_shared` in cuda-host (nvlabs ledger #37).
- **Body35's routed types pass coverage and are refused at load (S).** `crates/placement/src/placement.rs:367`
  `CardFormat::of_routed` lets Q3_K/Q6_K routed gate·up through; Body35 reads Q4_K only.
- **Qwen3moeBody's coverage pins are looser than `kq_site` (S).** `crates/model/src/arch/coverage.rs` vs
  `gpu/src/arch/qwen3moe/body.rs:312-318` (q/k/o read Q4_K only).
- **Qwen3.8's bp break-even uses the decode rate (S, after q3off).** `serve_seats/qwen38.rs:284` `Kind38::Bp => PLAIN_TPS`;
  bp's prompt now runs ubatches, so its prompt rate needs one measurement.
- **Comments that still find the A6000 by name (S).** `tools/ref/depth-glm5next.sh:180,398`,
  `depth-qwen3moe.sh:956`, `nsys-ds41.sh:41`, `timing-card.sh:39`.
- **`depth-glm5next-stub.sh` fails a different case each run, on the base too (M).** Cause not known.
- **`tools/recipes.py:5183` pins the count of `bind::` tests at 2 (S).** Count them from the tree.
- **`body35.rs:2` calls Clef's backbone Qwen3.5-27B (XS, after q3off).** Clef-Flash is Qwen3.5-9B (4096 wide).
- **The decide seat's listening line is stdout text, not a record Kind (S, after q3off's record.rs).**
- **Decision rows after 0.2.0.** A `clefgguf`: llama.cpp's Clef layout (arch `clef`, head inside the GGUF;
  ggml-org/Clef-Flash-GGUF), after llama.cpp #29831 merges, ~360 lines plus one agreement box run. B: Kev-4B and lev
  rows (head in the GGUF or the LM head's label logits; tied output; `cls.output` role), ~820 lines, llama-server as
  the oracle. Both from sysone's report (line3 scratchpad `sysone.md` §6).

### What glmprefetch left (line1, 10-03 — the host union's lane pack prefetch, 07ec8f04)

Sat under the lease (A6000, place a, G2, same binary, 4 rounds, pp4096 only, clean): on / off +0.78 % [lower bound
+0.47 %], a noninf pass (`docs/cards/glmprefetch-ab.card`); the pack's stall was mostly not raw-row latency.

- **Flip `LANE_PREFETCH_DEFAULT` to on (XS, levers)**: the claim is under 1 %, so it needs an A/A arm beside the
  on/off pair, and the flip reaches V4.1's lane downs, so a V4.1 noninf sitting (`generate_ds41` acting on the lever,
  one line) first. The bits do not move.

### What glmswap left (line1, 10-02 — GLM-5.3's prompt front on the GEMM, 0a4c2d68)

Sat under the lease (A6000, place a, G1, 2 rounds, no void rows): pp512 93.98 → 128.44 tok/s (+36.7 %), pp4096
91.87 → 124.99 (+36.0 %), inside H1's +34..+42 % (`docs/cards/glmswap-pp.card`). Round `glmgemm2` takes the latent
heads and the FFNs next.

- **The plan reserves the front alone (M, glmgroup piece 3)**: the prompt batch's other `Bufs`, units and `hsum`
  still come out of the 1 GiB margin.

### What glmpaper-replay left (line1, 10-01 — a Mac replay of GLM residency over the ik router set glm5next-prose)

The replay (24 contexts of 2048, a 512-token prompt kept 0, then the engine's `mid` rule) puts the cold n = 96 arm at
hit 23.1 → 39.5 % and +3…+15 % at the timed prompt, the steady state at +28…+41 % (P 0) and +20…+30 % (P 33); P changes
nothing inside 95 steps [derived]. The one open term is τ, a flip's staging cost on the step, 0.13–0.60 ms
(`docs/cards/glmres-ab.card`).

- **The GLM runner keeps no host-slots column (S, `tools/`)**: `glmarms` (T2) gives `tools/ref/depth-glm5next.sh` the
  `<D>@NAME=VALUE` lever arm and the residency sums, but not the `stat` records, so the card's τ read-out needs the
  timed prompt's host slots from a route trace of ids 50000..50511 + 96 through the replay, or a `stat` column
  ported from depth-qwen3moe.sh (`q38stats`).
- ~~**GLM default P = 0 (XS, after the A/B)**~~ **착지 확인(10-04, glmctx; 절반은 이미 서 있었다)**: 좌석의 미설정 단어는
  glmseat(`f8c57c86`)부터 이미 `mid-p0-s1`이었다 — A/B(`glmres-ab.card`)의 decide-in이 확인만 했고, `generate_glm5next`의
  미설정은 `off`가 원래 오늘의 설계. 이 회차가 `residency host` 기록의 `pinned=0`과 `headroom_after ≥ 0`를
  gate-gpu-glm5next-serve의 절로 잡는다(뮤턴트: 단어를 `mid-p33-s1`로 되돌리면 빨강). 풀이 20.2 → 39.7 GB로 자라는 것은
  계획의 host 항 안에 있다: `glm_residency_at_plan`이 풀을 headroom·`MemAvailable`에 대보고 못 미치면 `off`와 이유를
  인쇄한다(조용한 적재 없음).
- **Prompt-call pick for GLM (M, the biggest lever)**: V4.1's callstream pick at floor 32 (22 experts a layer, 334 MB
  inside one 86–114 ms layer-batch): n = 96 at 58.3 % hit, +23…+34 %, and the MTP window at 32–34 tok/s [derived];
  floors 16 and 1 overflow the layer-batch.
- **Staging that pauses outside the window (S–M, `crates/gpu/src/host/swap.rs:815`)**: the window is read only when a
  job starts, so ~70 % of a memcpy runs over the host leg; re-reading it per 2 MiB piece could take τ near 0 —
  worth f·τ = 0.7–3.5 ms a step (+1.5…+9 %) [derived]. After τ is measured.
- **A `knee` rule preset (S–M, `crates/runtime/src/swaprule.rs:55`)**: 1.3–1.5 flips a step, steady state +30…+33 %
  at any τ; beats `mid` only when τ > 0.55. After τ is measured.
- **glm5next router set: chunk ≥ 1 routing drifts (S, oracle identity)**: `tools/ref/router_trace.cpp:442` clears only
  the KV cache between chunks. Engine vs ik id overlap is 95–96 % on chunk 0's late layers and 81–87 % on chunk 1's
  (early layers 98–99 % in both), so the KDA recurrent state may carry across chunks. Re-trace two contexts and
  compare before any gate reads chunk ≥ 1.
- **router-residency.py's `gen` is off the engine's shape by one pass (S)**: the zero arm and steady state run with
  n_l live (no spare), a `Budget(30)` link and no prompt pass (`tools/ref/router-residency.py:655, 750`); give it an
  engine-shape option.

### Upstream rename (10-01, line1)

- **cuda-oxide's repository is now NVIDIA/cuda-rust** (the project and crate names stay; GitHub redirects the old
  URLs, and `git ls-remote https://github.com/NVlabs/cuda-oxide.git` answers). The docs name the new repository
  since `oxrename`. The source URL stays NVlabs for now: `Cargo.toml` (`[workspace.dependencies]` and the `[patch]`
  key), `deny.toml` `allow-git`, `crates/oxide-ice-unroll/**/Cargo.toml`, and AGENTS.md's "declared against NVlabs".
  Moving it rewrites `Cargo.lock`'s source strings, so every gate's ledger key moves; it rides the next cuda-oxide
  pin move, which runs every gate anyway. Risk until then: a new repository under the old name would break the
  redirect for a fresh clone.

### What T0 and the 09-30 night left (line3 — `lanea`, `gmerge`, `mtppf`, `mtpcost`, `c4resid`, `resitrun`)

Qwen3.8 on the A6000 plan (a), prose, C 4352 (rig-log 09-30 #q38mtp-speed, #q38res-mtp, #q38mtp-wide): the MTP
draft takes decode from 51.6 to 84.0 tok/s at P 512 and from 52.2 to 68.5 at P 4096, and costs the prompt
3.1 % / 6.1 %. Residency on top gives 85.7 / 70.7 with the prompt at −7.0 % / −9.2 %. With both on, a reply
breaks even against the plain path at about 10 output tokens at P 512 and about 167 at P 4096 [derived].

- **gate-gpu-lib's capture race (investigation, S–M)**: on a card-locked runner it went red once in 4 runs on
  the 3090. Four hw_ tests failed with DriverError 900 "operation not permitted when stream is capturing":
  `hw_host_flag_holds_a_copy_until_raised`, `hw_boundary_gives_back_its_context_handles`,
  `hw_a_capture_body_that_fails_or_panics_leaves_the_stream_capturable` and
  `hw_nodes_report_a_captured_host_function`. The old path failed 0 of 6. The capture mode is THREAD_LOCAL
  (`crates/gpu/src/graph.rs`), and the mechanism is not known. It may become a line in the nvlabs ledger.
  (`lanea`) The red runs came from `tools/gpu-test.sh`, which did not land; main's `tools/gate.sh` path is the
  0-of-6 one. Candidate mechanism (code reading, 10-01, 8a): the lib tests run as threads of one process on device
  0's one primary context, and cuda-core 0.3.1's `DeviceBuffer` drop calls `cuCtxSynchronize` before its async free
  (`simt/device_buffer.rs:163-176`). One test's drop, synchronizing every stream while another test's stream is in a
  THREAD_LOCAL capture, gets 900 and records it as the context handle's sticky error (`record_err`). Discriminator:
  the same binary at `--test-threads=1` against the default, N runs each.
- ~~**callstream teardown segfault (M)**~~ closed by `efc983ea` on code reading (10-01, 8a): the gate runs
  `--place bp` on both cards (`gate_ds41_callstream.rs:3`, the recipe's `BLOOMERY_CARD=both`), the tier's stream
  memops cross the two contexts, and the crash is the model drop's second primary-context release, the stagewin
  mechanism; no `Gpu` drop releases a primary context now. The fault path's teardown has not run since: the next run
  of a faulting mutant (s1's slot read mid-copy) confirms it. (`gmerge`)
- ~~**stagewin teardown segfault**~~ closed by `efc983ea` (2026-10-01): the driver faults in the second
  `cuDevicePrimaryCtxRelease_v2` once one context's stream memops touched a portable host page of the other —
  reproduced without the engine (`docs/upstream/nvlabs-ledger.md` #36, `docs/upstream/ctxrelease-repro.c`). A device's
  primary context is now retained once and released only at exit. The callstream item below ran green in that
  landing batch (gate-gpu-ds41-callstream rc 0, no segfault in any log); re-read it before closing it.
- **t2review leftovers (S each, report `t2review`)**: host_stats' p50 convention; the residency refusal text differs
  between its two owners. (`DeviceTensor::window`'s unchecked product, the `scratch.rs` handle leak and the two
  `check-unsafe.sh` gaps closed in `80e86b6b`.)
- **callstream mutant s3-drop-admitted (S)**: it is caught by s2 and s4, not by s3, and its output is
  byte-identical to s2-acc-first's, so its site may be wrong. (`gmerge`)
- **Qwen3.8 MTP prompt cost after `mtpcost` (M, a placement round)**: at P 4096 the MTP arm's prompt is
  still about 0.43 s slower (pp 616.9 → 579.4). The store walks are no longer the term: `mtpcost` walks 64
  rows wide, so P 4096 runs about 64 walks, about 30 ms at their 0.45–0.6 ms fixed cost each [derived]. A
  graph capture of the walk would win under 1 %. The term is the draft's card reserve: 2.82 GB, 94 % of it
  the draft's 512 Q8_0 experts, moves target experts to the host, host_slots +8.0 % at P 4096 (+6.8 % at
  512). On a prompt union of 4.99 s that is about 0.40 s, nearly all of the rest [derived]. There are two
  levers. C1 requantizes the draft experts (L). C2 lends the draft's expert area to the target during the
  prompt (M–L). `head=full` borrows the target's output, so a smaller head frees no card bytes. The
  catch_up and stepped whole walks can also become store walks (XS). (`mtppf`, `mtpcost`)
- **MTP warm before the last layer's combine (S–M, after MTP phase B)**: on non-last prompt units (the Pass
  path, and a ubatch with P > U), the warm stores rows before the last layer's combine. Acceptance drops,
  and tokens do not change, so gate (w) cannot see it. The fix sites are `MtpDraft<B>::warm`, `prompt` (the
  per-unit warm in the sink) and `catch_up` in `crates/app/src/mtp.rs`.
- **`residency pass` has no hit field (S)**: residency's +3…+7 % per round was below its card band
  (+15…+70), and the hit per window could not be read to say why. Add the hit to the record, and read one
  window before any rule change. (`c4resid`)
- **The Qwen3.8 defaults on the 3090 (M, after the resit's 3090 cells)**: residency and MTP stay off under
  `--place gate` until a 3090 cell measures them.
- **Qwen3.8's deep oracle as a `weekly-*` recipe (XS, the 256k rule, `q38rules`)**: the d32k and d64k CPU dumps
  (`tools/ref/models/qwen4exp.sh:149-153`, 5–8 and 13–21 min [derived], `specs/release/research/longctx-report.md`)
  become one weekly recipe, triggered in `tools/gate-paths.tsv` by the attention, KV and QSA files
  (`crates/gpu/src/{qsa,flash_gqa}.rs`, `crates/runtime/src/{qsa,stores}.rs`, the qwen3moe arch's body and wide
  walks). Serving already goes to the file's 262,144 (`place::serve_ctx`); the verified depth stays D3K's 3,001
  until the weekly sets land, and no landing gate prefills past its depth today.
- **GLM G2: PRIME in the load (M, binary change)**: this is a follow-up of GLM's MTP arm. (`glmmtparm`)
- **gate_deepseek41_tier's lost_case and batch_lost_case (S)**: about 80 % of the two is the same, so one
  helper would serve both. (`gmerge`)
- **recipes.py's self-test names specific recipes (S)**: it breaks on every merge that renames one. (`gmerge`)

### dsres가 남긴 것 (09-29 아침, 03 종이 라운드 — ko-08 목록 + DSpark 잔차)

rig-log 09-29 #chatlist-dspark의 열린 잔차(ko-08 목록 + draft, 예측 54.2, 실측 46.4 tok/s, toktape 클립 값)를 코드와 트레이스로 가른 종이 판정이다. 쌍 패스는 행마다 한 토큰 스텝의 m = 1 체인을 한 A6000 스트림에서 번갈아 치러서(`gpu-deepseek41/src/body.rs`의 `enqueue_pair`, `runtime/src/sched.rs`의 `step_nth`), A6000 직렬 체인이 두 배가 된다. ko-08은 held A6000 적중이 67.7 %여서 쌍 패스의 호스트 수요 20.2 ms가 A6000 30.7 ms 아래로 내려간다. 그러면 벽시계는 max(호스트, A6000) + 결합 손실 2–3 ms + 가장자리다[유도]. 예측식 2Hd + 4.1은 카드를 늘 호스트 그늘로 두어서 이 경우를 놓쳤다. 보고서: `specs/wave-m8/reports/dsres.md`(세션 쪽 사본). 판정은 아래 측정 하나로 닫는다. 레버 판단은 그 결과를 보고 한다(aa).

- **측정(03, 약 8분, 임대)** — 09-30 닫음: ko-08 목록으로 도는 측정이었고 목록과 카드를 삭제했다. 원래 카드는 `docs/cards/dsres-goearly.card`(git 기록). 쌍 패스마다 go를 기다린 호스트 서비스 수(`stat step`의 served − go_early, 80 기준). 카드 가설이면 ko-08 36–71, en-04 8–26이고, draft 사슬 가설이면 ko-08도 26 이하다[유도]. 단일 스텝(served 40)은 구조상 호스트가 늘 go를 기다리므로 쌍 패스 행만 읽는다.
- **Cols(2) 검증, 상태에 따라 고름 (L)**: 쌍을 한 단위·두 열로 돌리고 호스트와 카드 모두 합집합으로 처리한다. ko-08 목록 45.2 → 51.1…54.5 tok/s, en-04는 0 또는 손해다[유도]. 카드에 묶인 상태에서만 이기므로 패스 종류를 상태로 고르는 설계가 필요하다.
- **front 노드 줄이기 (M–L)**: 행·층당 front를 10 µs 줄이면 ko-08 쌍 패스 −0.68 ms, en-04 −0.19 ms다[유도]. 한 토큰 스텝에도 똑같이 듣는다.
- **`take_go`에 기다린 시간 합 (S)**: `gpu/src/host/step.rs`의 `take_go`는 기다린 시간을 알면서 `go_early` 개수와 straggle만 남긴다. `go_wait_ns` 합을 `stat step`에 더하면 카드 노출을 개수가 아니라 시간으로 읽는다.
- **`bloomery-serve-ds41`이 `BLOOMERY_STEP_STATS`를 읽게 (S–M)**: 지금은 `generate_ds41`과 프리필 게이트만 읽어서, 서빙 클립의 잔차에는 호스트 카운터가 없다.
- **bp 스텝 공통 +2.2 ms의 출처 (조사, S–M)**: draft를 끈 bp 스텝 여섯 행이 dsparkfix의 plan (a) 보정보다 한결같이 1.9–2.5 ms 길다. 패스당 공통 항 하나로 맞추면 rms 0.25 ms이지만, 그 항이 패스당인지 방출 토큰당인지, 어디서 오는지는 확인하지 못했다. 측정이 카드 가설을 확정해도 이 항은 남는다.

### 열차 7 파동이 남긴 것 (09-28 오전 — aa `glmsel`·`glmppa`·`q38card`·`adaptres`·`twoeng`·`iktwo`·`swaprule`·`restool`·`toolfix`·`headrows`, 03 `q38gemm32`·`q38wide`·`q38refuse`·`q38hostq51`·목록 id 라운드·`docsprune`, e1 `servedraft`·`qwen3taps`·`q8kdown`)

**착륙 대기 스택**(train 7 뒤 한 열차, add 증명은 새 train 7 팁 기준으로 다시 잰다): `glmsel`(GLM DSA 선택기, 기준 `65d7bbf` → `--onto`), `glmppa`(GLM 배치 프리필, 같은 기준), `toolfix`, `restool`, `swaprule`, 목록 id 라운드, `servedraft`, `qwen3taps`, `probecard`(e1). 충돌 지점: `tools/ref/ptx-shapes.tsv`(glmsel·glmppa·q38card), `tools/check-recipes.sh`(toolfix·restool·slopguard), `place.rs`(q38card·q38wide). `q38card`는 train 8(`q38wide`) 위로 옮기며 `CARD_PLANS`를 arena 항과 함께 다시 유도한다. `q8kdown`(행동 변경)은 그다음 따로: 전체 목록 + 같은 임대 A/B(`q8kdown-ab.card`) + GLM·Qwen3.8 깊이 6 무회귀 행.

**적응형 residency 라운드 계획**(`adaptres` 보고 §7, `specs/wave-r3/reports/adaptres.md`): R1 규칙 `runtime::swaprule`(착륙 대기, 재생 도구 fixture와 교체 단위 일치; 예비 슬롯 S는 V4.1 d = 8에서 2, GLM d = 4에서 1 — 재생 창 적중 +0.6/+1.2점 대 슬롯 비용) → **R2 `slotstate`**: `host/slots.rs`의 용량·live·이동 중 상태와 두 카드의 장치 차원(twoeng R2 `tierslots`)을 한 라운드로 합치고, 장치 슬롯 표 사본 셋(`gpu-deepseek41/src/body.rs:2034`, `gpu-glm5next/src/body.rs:688`, `body38.rs:476`)의 소유자를 `HostTier` 하나로, `SlotMap::on_card`의 범위 밖 조용한 0(`slots.rs:206`)을 이름 붙은 오류로 → R3 V4.1 어댑터 → R4 GLM → R5 여는 재배치(열린 질문 둘: open 뒤 규칙 셈의 시작값, CED 프롬프트의 층별 건너뜀과 `RowMissing`) → R6 Qwen3.8. 박스 탐침 둘: `dma-dram-share`(03 P2), V4.1 16.77 MB 희생자 populate 속도(예측 3–7 GB/s). adaptres의 d = 8 예측은 예비 슬롯 둘을 가정한 재생이었다 — S = 1이면 창 적중 0.7–1.5점 낮다(`restool`).

**두 카드 라운드 계획**(`twoeng` §6): R1 `tierplan`(q38card 착륙 뒤, `placement.rs`), R2는 위 `slotstate`에 합침, R3 `tierkern`(3090 층 그래프·핸드오프·post 엔트리), R4 `tierbatch`(pplbrec 뒤), R5 `tierwire`(`Place::Bp`, 폴트 합치기, `CardLost`, 러너 수락 — servedraft 뒤), R6 두 카드 시팅(사용자 승인 필요). 드래프트 카드: (b′)면 3090, (b)면 A6000.

**Qwen3.8**: `q38wide`(배치 프리필, 예측 pp512 368–457·pp4096 398–494[유도] 대 pass 약 104) 창 4와 시간 측정은 train 7 뒤. ubatch arena(U = 4096에 2.84 GB)가 디코드 로드에서도 카드를 잡아 층당 카드 expert 약 22개를 밀어낸다 — "arena를 U 레버로 잡기"(S)는 D1b의 선행 조건, 별칭 공유(M, 약 1 GB)는 그 뒤. D1b는 `plan()` 기본값을 카드로 뒤집고 `qwen4exp_mtp_meta.rs:265` 핀을 같이 고친다. Qwen3.8 down은 열당 약 3.5 µs로 설계 가정 1.5–2.3의 두 배였다(q38hostq51의 발견). **R4 `q38stream` 재가격**(09-28, 종이 라운드 `q38streamd`, `specs/wave-m8/reports/q38streamd.md`): q38pfd는 전부 호스트 A6000, pinned 26.28 GB/s, union c 3.6–4.6 µs, 코퍼스 순위의 층 앞 prefetch로 pp4096 1,559–1,663[유도]을 냈다. 정정: 스테이징 링은 union 옆 21.19 GB/s, union은 a ≈ 0, c 6.9 µs/열(타일 5.15)이고(rig-log 09-28#q38-union, #q38-dram-share), 목록 없는 동적 집합이면 같은 배치에서 1,062–1,276[유도]이다. (b)에서는 U = 4096에 expert 하나가 호스트 410 µs 대 카드 17–26 µs라 층당 호스트 expert가 12–22개를 넘으면 호스트가 묶고, 호스트 전용 5층(2·4·30·46·47)은 늘 묶는다. R4 없이 b43 pp512 1,225–1,372, pp4096 1,236–1,351, R4(이 ubatch의 카운트 ≥ m*, m* 21.0 / 타일 28.2) pp4096 +51…+85 %[유도]다. pp512는 균등 라우팅이면 +0 %, 편중이면 +12…+58 %라 Qwen3.8 512창의 m ≥ m* 슬롯 몫 한 항에 걸린다(`docs/cards/q38route-mstar.card`, `just trace-router-qwen4exp`). 순서: (b)의 ubatch 카드 레그(D1b, q38two, 상주 expert의 ubatch 카드 route)가 먼저, R4는 그 위 증분이다. 링은 복사 차선 하나에 목적지 둘(residency spare와 층 간 임시 카드 링 0.3–0.7 GB)로 aa가 승인했고, 차선 분리는 slotfix 착륙 뒤 이동 클래스 라운드로 따로, 집합 규칙은 `crates/runtime`의 순수 함수 `stream_set`(정렬 도우미의 주인은 swaprule)이다. PLE 호스트 준비(`PleHost::fill`, U = 4096에 12–27 ms[유도], 벽시계의 0.4–2.0 %)는 임계 경로 위지만 묶지 않는다. 타이머가 없어 `q38ple-prep.card`(calibration)를 다음 Qwen3.8 프리필 시팅 후보로 둔다. 그 안의 스칼라 `dequant_iq4_nl`(`crates/gguf/src/quant.rs:984`, 오라클용 "Scalar on purpose")이 엔진 핫 경로에 쓰인다 — 엔진 쪽 SIMD 변형, 스칼라는 게이트로(S).

**Defaults (user decision 2026-09-30, round `defaults`).** From this commit on, a V4.1 a/bp row runs residency + streaming (`BLOOMERY_RESIDENCY` unset is `mid-p40-s1` under `--place a` and `bp`, off under `gate`, beside `BLOOMERY_CHECK_FINITE=1`, `BLOOMERY_ROUTE_TRACE` and `BLOOMERY_PREFILL=steps`; `BLOOMERY_HOSTSTREAM` follows it) and a qwen4exp row runs card experts (`BLOOMERY_QWEN38_EXPERTS` unset is `card`) unless it says otherwise; such rows do not share a table with earlier rows. The same-binary arms are `@BLOOMERY_RESIDENCY=off` and `@BLOOMERY_QWEN38_EXPERTS=host`.

**GLM**: 배치 프리필 시간 측정 쌍 `glmppa-pp.card`(7–11분, glmwarm 러너 위). R2 제안: 층별 체크포인트 take + G = 2 → pp2048 +20…+27 %[유도]. chunked KDA는 밴드 게이트와 함께 R2 이후. 선택기 절 10은 ik CPU flash가 우리 밴드의 10–30배 밖이라 ik 거리를 출력만 한다 — ik 오차 모델(f16 누산)을 유도하면 단언으로 되돌린다(M).

**V4.1 빈도 목록 (사용자 결정 09-28; 09-30 기능 삭제, 사용자).** 코퍼스에서 배운 빈도 목록은 기본값에서 뺀다. 기본 배치는 id 접두(목록 없음)이고, 공개 헤드라인은 이 기본값으로 잰다. 방향은 사용자별 사용 프로필이다. 엔진이 자기 라우터 선택을 층마다 384개 카운트로 세고(디코드와 프리필 모두, 호스트가 이미 id를 갖고 있다), 다음 로드가 그 카운트로 순위를 매긴다. 재배치는 로드 때만 하고 생성 중에는 바꾸지 않으므로, 동시 세션은 같은 카운트에 더해질 뿐이다. 공개하는 "사용 N토큰 뒤" 행은 held-out으로 잰다: 대화 앞 절반으로 배우고 뒤 절반에서 잰다. 설계 라운드는 e1이 아래 숫자가 나온 뒤 연다. 384개 빈도 목록 파일로 돈 과거 prose·code 행은 목록이 같은 코퍼스에서 배웠으므로 in-sample이다. rig-log의 그 행들에 선을 긋고 "목록 in-sample" 주를 단다(e1). lcg 행은 잰 그대로 두지만 실사용 헤드라인이 아니다. 지금 정직한 채팅 디코드는 A6000에서 약 26–27 tok/s다[손 계측 진단, 임대 없음, e1 hotdiag]. 03의 조각 D: D1은 공개 파일 목록(공개 파일 시드 목록)을 제품으로 만들지 않고, 파일·빌드 분리(`router-attr.card`, 4k 추적 둘: 우리 엔진의 라우팅이 ik와 맞는지)만 남는다. D2는 라운드 `routetrace`가 받았다. 엔진이 자기 라우팅을 위치마다 라우터 세트 형식으로 쓰는 상설 계측기(레버 하나, 끄면 스텝 비용 0)를 만들고, 자체 작성 프롬프트 48개(한국어 20, 영어 14, 코드 14, 프롬프트 단위 learn/held 교대)의 greedy 응답을 `bloomery-serve-ds41`로 추적한다. 이 추적은 온라인 캐시(사용자 승인, 교체 규칙은 `swaprule`의 Strata mid)의 상수를 e1이 재생으로 정하는 측정 입력일 뿐이고, 여기서 목록을 배우지 않는다. GLM의 `hot` 팔도 같은 규칙을 따른다. GLM 빈도 목록 파일은 `glm5next-prose`의 앞 50,000토큰으로 배웠고, 잰 프롬프트는 그 뒤 위치에서 시작하므로 위치로는 held-out이다(`GLM_PROSE_FROM`, `docs/fair-measure.md` 4.2). 다만 같은 코퍼스 안이라 in-domain 적중이다(V4.1 재생에서 in-domain 64–77 % 대 cross 39–50 %, `ideaverify`). 그래서 GLM 공개 헤드라인도 목록 없는 기본값으로 재고, `hot` 행은 in-domain 주를 달아 따로 둔다. 클립(toktape)은 serve + DSpark(servedraft)로 지금 구성에서도 찍을 수 있고, 드래프트가 켜지면 temperature > 0은 이름 붙은 400이라 `--temp 0`.

**도구·게이트 (각 한 줄)**
- `router-coverage.py`·목록 작성기의 모델 정체성 basename 비교 → 첫 샤드 전체 경로(toolfix·목록 id 라운드가 닫음).
- `ptx-spill-check.sh`가 표를 두 번 읽어 파이프 표에서 거짓 stale 136행(toolfix가 닫음); `justfile` `sass-scan`에 같은 위치 인자 함정(S), `ptx-scan.sh:108-109` 셋째 인자 이후 조용히 버림(S), `recipes.py:221` `\` 줄잇기(S).
- `gate_qwen4exp_e2e`에 절 필터(`--only`)가 없어 mutant마다 전체 로드(S). `program38.rs:89` `HEAD_LAUNCHES`가 head 종류와 무관한 상수(S). AcqRel 티켓 두 벌(`elem.rs` `argmax_rows_finite_fault`, `qwen3moe/head_argmax.rs:272-278`) → 공용 device helper(이동, reordered-only 확인, S).
- `gate-ds41-meta`: lib 빨강이 hw 단계를 가린다 — 한 빌드에 mutant 여럿을 넣지 않는다(S). `justfile:753` `gate-runtime`은 `--lib`만이라 `crates/runtime/tests/`는 orphan(관례 한 줄, XS). `check-recipes.sh` Mac 120 s 초과(S).
- `levers/src/registry.rs:742` `BLOOMERY_LEASE_PROC` 설명(XS); `justfile:1030` flowcounts에 g ≥ 2 팔(S); `depth-ds41.sh:362` echo 필터에 call·arm(XS); `records.py` `cmd_check`가 `load host_tier` 줄로 rc 1(XS).
- `timing-card.sh` 두 카드 모드가 `srv` 팔을 거부해 두 카드 공개 표에서 fair-measure §1.1을 못 지킨다(S–M, e1); 참조 팔 두 카드 모드·3090 캡·클록 증인 없음(S); `ik-draft.sh:208-215` 워밍업·`[cold]` 없음(S); `deepseek41.sh:43-58,68`·`ik-draft.sh:65` llama-cli `--n-cpu-moe`는 마지막 N층(주석 정정, XS).
- `router_trace.cpp:282`/`router-trace.sh`: gen 트레이스 manifest에 프롬프트 길이를 적어 `gen --prompt`와 대조(XS–S); `router-coverage.py:148,207` `T//2` ≠ 청크 경계 24576(XS); `window-union.py --policy strata`(S), `router-coverage.py bursts`(S–M).
- `ds41_dspark.rs:39` 드래프트 카드가 env에서 옴 → 배치를 따르게(S, e1); `step.rs:30` `GO_DEADLINE` 10 s → 스텝 p50의 배수(XS–S); `lib.rs:1885` 같은 카드 `Gpu` 둘이 모듈을 두 번 적재 → 공유(S).
- 문서: `docs/research/v41-placement/inv.json`·`roles.json` 0바이트라 derive·place.py가 트리에서 안 돈다(XS); `plan.md:185` "걸림돌 여섯"이 트리아지에 없다(XS); fair-measure §2.5 residency 시드 규칙 문안(adaptres §5)과 §3 exllamav3 dynamic placement 조항(XS).

### 열차 6이 남긴 것 (09-28 새벽 — 03 `q8qdot`·`q38load` 0–3·`poolord`·`hcspill`·`q8wrap`·`q38prog` B + P1/P2/P8, aa `glmforced`·`kvckpt`·`kvgate`·`kvhost`·`glmcard`·`glmtime`·`glmfit`, e1 `modelkey`·`toolsdedup`·`fitarm`·`q3cold` — 50커밋)

- **게이트 공백·잠정 핀**
  - `gate_qwen4exp_e2e`의 `FLIP_ERR_CAP = 2.0`은 `[잠정 — 백로그]` 핀이다. 깨끗한 실행의 허용 flip 최대 오차 0.942와 m06(PLE 생략)의 4.69 사이에 둔 것이다. 코시-슈바르츠 한계는 약 √2560배 느슨해 유도하지 못했다. Qwen3.8 강제 팔로 flip을 아는 한계를 유도해 이 핀을 대체한다(M).
  - GLM free 절도 같은 형태로 맞춘다. 공유 도우미는 `crates/gpu-gates`에 두고, 상한은 GLM 자신의 로그에서 정한다. `glmfix` 8번이 맡는다.
  - q38prog 변이 14개 중 m01은 m03의 첫 캡처 중단에 가려 따로 관측되지 않았다. 그 절 (s)는 m06(1146 ≠ 1151)이 빨강으로 보였다.
  - glmcard M5(back이 카드층에서도 `sh_y`를 씀)와 kvgate (a)(b)·kvhost `load()` 장치 FAIL-first 넷은 시팅 뒤 변이 창으로 미뤘다. 스크립트는 lead scratch `train6/kvmut.sh`에 있다.
- **도구**
  - `tools/ref/lease.sh:202` `cpu_busy_reading`은 프로세스 수명 평균 `ps pcpu`를 합한다. 그래서 러너 자기 팔이 `[cpu-busy]`로 찍힌다(09-27 v41-ppdepth 전 행). 구간 델타로 재고 자기 pid를 빼야 한다. `pplbrec`이 맡는다(S). 같은 파일 `:79` `CPU_BUSY_COMMS`에는 `generate_glm5next`·`generate_qwen3moe`가 빠져 있다(XS).
  - `depth-ds41.sh`의 `[cold]`는 majflt만 세서 readahead로 들어온 engram 행을 못 본다. 우리 산문 팔에는 engram 예열도 없다(S).
  - `nsys-ds41.sh:51`은 `prose:<P>`를 받지 않는다(S).
  - `router-trace.sh`·`dump.sh`·`dump-draft.sh`가 `ikgit`을 각자 정의한다. 공용 헬퍼 하나로 모은다(XS).
  - `lcpp-fit.sh:48` `lcpp_fit_eng`는 이름을 박아 둬서 러너마다 판별을 따로 둔다(S).
  - 트랙 디렉터리에서 `-C` 없이 git을 부르는 박스 스크립트는 Mac 경로 `.git`에 걸린다(`build-lcpp-pr.sh`에서 실측). check-recipes 검사 후보(XS).
  - `gguf-ranges.py:233` `host_set`은 앞쪽에 dense 층이 있는 모델(GLM 0–2)을 거절한다. 그래서 GLM은 예열을 쓸 수 없다(S).
  - 러너 셋에 `tree_line`·`guard_timing`·`ratio_table`이 복사돼 있다. `tools/ref/tables.sh`로 모은다(S).
  - `check-levers`는 게이트 bin의 `at_main(&[])` 누락을 못 잡는다(glmcard 창에서 GLM 두 게이트가 목록 레버를 거부한 원인, S).
  - `flow/constants.tsv:24` `idx_row_ns` hi는 prefill 청크에서 약 6배 높다. prose union 상수는 r8 이전 값이고, `flow/plans`는 4096에서 끝난다(XS–S).
  - `window-union.py:44` `DEFAULT_RANGES`가 V4.1 층 번호다(XS).
- **엔진**
  - V4.1 `chain/ffn.rs:922`도 `row_off`를 따로 계산한다. `SlotMap::row_offset`으로 옮긴다(S).
  - `gpu-glm5next/src/forced.rs` `ForcedRoute`의 필드를 e2e가 읽지 않는다(S).
  - `indexer.rs:1125` top-k는 청크당 8블록이라 84 SM 중 8개만 쓴다(M). `indexer.rs:1093`은 query를 다시 만든다(M).
  - `body/prefill.rs:1312,1423`: 그룹 끝 fault 읽기와 동기 프롤로그가 카드를 비운다. 256k 사다리 1단 후보다(M).
  - `generate_glm5next`에는 `--arm-sync`가 없어 팔마다 185 GB 호스트 집합을 다시 적재한다(M).
  - `head.rs:30-34`는 norm 이름이 `output_norm`으로 고정돼 있다. MTP `shared_head_norm`용 인자가 필요하다(S).
  - kvckpt `copied()`는 레인이 생기면 커밋된 레인을 복사해야 한다. `glmpair`와 함께 처리한다(S).
- **데이터·문서**
  - `corpus-prose.ids`는 75,268 ids라 128k·256k 산문 프롬프트가 없다(XS–S).
  - ctx256k 보고의 "256k 여유 0.35 GB"는 배치가 KV를 먼저 뺀다는 것을 놓쳤다. 실제 대가는 카드 expert 약 44개다(XS).
- **업스트림 후보**(FAIL-first·중복 점검 먼저)
  - exllamav3 `moe_cpu_host.py:537`: CPU 워커의 예외가 부모에 `ConnectionResetError`로만 보인다.
- **다음 라운드**(스펙 작성됨, `specs/wave-r3/`)
  - `glmfix`(12항, KDA 복원 스탬프 포함)
  - `pplbrec` → `v41-pplb` 시팅(사용자 승인 09-28)
  - GLM MTP 사슬: `glmmtpref` → 03 `deltalanes` → `glmpair` → `glmmtpload` → `glmmtp`(보고 `glmmtp.md`)
  - V4.1 256k: `candmask` → ~~`candwire`~~ (2251355f에 착지) → `candref` → `shadowlite`

### 열차 6 밤이 남긴 것 (09-28 새벽, 03 — `q8qdot`·`q38load`·`poolord`·`hcspill`·`q8wrap`·`q38prog`·`q36mrs`, 조사 `strataread`·`enginesurvey`·`q38mtpd`)

- **Qwen3.8 게이트** (`gate_qwen4exp_e2e`)
  - flip을 반영한 밴드를 강제 arm으로 유도한다(M). (t) 로짓 행은 동점 판정에만 쓰고, (c) flip 허용은 `FLIP_ERR_CAP` 2.0 `[잠정 — 백로그]`로 막아 두었다(`9eccbea`, `e12f17c`). 두 값 모두 유도가 아니라 측정 경계다. 층 0–2의 flip이 거의 모든 출력을 경로 밖 밴드에서 빼는 것도 같은 라운드가 닫는다. GLM의 free 절(glmfix 8)과 같은 모양으로 한다.
  - m01 단독 실행(XS, 박스 약 220 s). W3에서 m03이 먼저 중단해 가려졌다. 그 절((s) 노드 수)은 m06이 빨강으로 증명했다. 교훈: 중단형 뮤턴트는 단독으로 돌리거나 맨 뒤에 둔다.
  - `Flip.pairs`의 맨 튜플 `(u32, u32, f64, f64)`을 이름 붙은 구조체로 바꾼다(S). gap과 err가 뒤바뀌지 않게 한다.
  - `qwen4exp_host.rs:237`: `host::layer` 실패가 그 자리에서 panic해 뒤 층의 절을 가린다(XS). check로 기록하고 다음 층으로 넘어간다.
- **Qwen3.8 프로그램**
  - `program38`을 공유 `Program`으로 수렴시킨다(M–L). `program.rs:93-94`의 Port를 제네릭으로 하고, `dispatch::layer`에 잔차와 FFN 종류를 넣는다. 이동 클래스이므로 Qwen3와 Qwen3.6의 ptx·노드 수·e2e가 모두 동일해야 한다. layerprog §0 항목 7을 오늘은 어겼다.
  - `body38.rs` `refresh`: `copy_from_host`가 스텝마다 스트림을 동기화한다(S, 토큰당 0.1 ms 미만 [유도]). 비동기 pinned 복사로 바꾼다.
  - `PleHost::fill`: IQ4_NL 16행을 직렬로 읽는다. 캐시가 차가우면 0.1–1.6 ms/토큰이다(M). 한 스텝 앞서 읽거나 WILLNEED를 쓴다.
  - m02 경로가 날것의 `DriverError(900, capturing)`로 올라온다(S). 캡처 중 호스트 복사를 이름으로 거부한다.
  - `crates/gpu/src/gemm/mod.rs:53` `GEMM_MAX_SLOTS` = 4096 × 9는 Qwen3.6 기준이다. Qwen3.8의 공유 expert는 Q8_0이라 routed 스택에 합칠 수 없으므로 카드 GEMM은 토큰당 10슬롯이고 U ≤ 3,686에서 막힌다(q38pfd). U = 4096은 route 표를 2,048토큰 반쪽 둘로 나눠 지난다. 상수가 `gemm_route` 장치 코드 안에 있어 올리면 Qwen3.6 PTX가 움직이므로, 런치 인자로 옮기는 것이 따로 남는다(S). q38ub의 입력이다(XS).
- **`q38fix` 착륙** (커밋 `0ea39a9`, 브랜치 `q38fix`, base `49b350e`; Mac 단계 녹색, clippy 48; 시팅 뒤 aa의 묶음에 넣는다. 게이트 목록은 `reports/q38fix.md` §5)
  - 남은 것:
    - `engram/src/hash/ngram.rs:141` `History`에 손으로 쓴 `clone_from`을 둔다. derive는 할당을 없애지 못한다(XS).
    - `model/src/moe.rs:1172`: `UnionScratch`가 폭을 넘는 호출을 잘라 돌리는데(`cut_calls`), 이것이 조용한 실패인지 확인한다(S).
    - `model.rs:607` `run_tokens`에서 `step(&[1, IMAGE])`는 첫 토큰을 진행한 뒤에 거부한다(S).
    - `gate_qwen4exp_e2e.rs:958` (r) 절을 여러 pass로 넓힌다(step `[1, IMAGE]`, pass `[1;8]++[IMAGE]`). 이것이 mutant-5b의 FAIL-first다(S).
    - `head.rs:162` Q8_0 lm_head가 쓰지 않는 `act`를 할당한다(S).
    - `set_probe`의 `graphs.clear()`를 `drop_captures`로 옮기고, 아무도 쓰지 않는 `place.rs:34` `pub use`를 지운다(XS).
    - `PassRecord`와 `RowsParams`를 `scratch.rs`로 합친다(M).
  - mutant 1·3·4는 도달하는 게이트가 없다. 공개 API로 닿지 않는 거부라서 FAIL-first를 증명할 수 없고, 이 사실을 기록으로 남긴다.
- **(처분 전 원본) q38review의 발견 20건**
  - 정확성과 조용한 실패:
    - `body38.rs:574` `set_taps`가 `pub`이고 캡처된 그래프를 버리지 않는다(①). 무장한 채 캡처한 뒤 해제하면 replay가 해제된 메모리에 쓴다. 게이트의 지금 순서는 안전하다. `taps35.rs:322`처럼 `set_mode(Eager)`를 먼저 부르는 `set_layer_taps`로 옮기고, 뿌리인 `model.rs:756` `body_parts`도 같이 본다.
    - `stores.rs:22`에서 conv·taps가 0이면 `− 1`이 랩한다. 그 뿌리인 `hparams.rs:230`은 `ssm.conv_kernel`을 `positive`로 읽지 않는다.
    - `run.rs` `prepare_union`이 더 큰 `cols`에도 `Ok`를 돌려준다.
    - `program38.rs:835` `Pass38::head`가 m = 0을 이름으로 거부하지 않는다(형제 `program.rs:165`는 거부).
    - `body38.rs:771` `prompt38`은 이미지 placeholder를 미리 검사하지 않아, 거부된 뒤 Pass와 Step의 상태가 갈린다.
  - 한 소유자:
    - `place.rs:219`의 선택 층 바이트가 `stores.rs`의 식을 쓰지 않는다.
    - `coverage.rs:325,541`의 Qwen3.8 행이 plan38보다 넓게 받는다(GQA 인스턴스, IMROPE 섹션 합, BF16). IMROPE 판정이 네 곳에 있으니 술어 하나로 모은다.
  - 주석:
    - `fault.rs:329` QWEN35MOE 사이트 순서가 Qwen3.8의 실제 순서와 다르고, `qsa_key_append`의 PoolSelect 설명이 좁다.
    - `body38.rs:58`, `gate_qwen4exp_e2e.rs:15`의 "until P1 lands"는 이미 지난 일이다.
    - `gate_qwen4exp_e2e.rs:163`: selected flash가 두 런치라는 사실과 이력 문장.
    - `head.rs:188` 에러 `what`, `batch.rs` `download_pitched`의 SAFETY 문구.
  - 모양:
    - 튜플 인자 `q38.rs:425,466`, `plan38.rs:208`의 4-튜플, `mod.rs:29`의 `pub`, `body38.rs:209` `hist.clone()`, `place.rs:243` 중복 테스트.
    - 중복 `scratch38.rs:381` `PassRecord` ≈ `body35.rs:174` `RowsParams`, `download_pitched` ≈ `download`.
  - 버리는 것: `front` 125줄(R12, 두 화면 조금 넘음)과 `ALLOWED` 문자열 일치(거부는 조용하지 않음)는 program38 수렴 때 함께 본다. 게이트와 `open_qwen38`은 합치지 않는다(게이트는 독립 판정자).
- **Qwen3.6 게이트** (`gate_qwen35moe_e2e`)
  - (d) 스토어 비율 `PROMPT_RATIO` 2.5 `[잠정 — 백로그]`(`q35ratio`, 09-28)를 유도된 밴드로 바꾼다. 재귀 스토어가 1,024 위치 동안 flip을 적분해, ubatch와 pass의 거리가 pass와 ik의 거리의 0.5–1.4배까지 간다. 측정 비율은 모두 √(1+r²) 이하였다. Qwen3.8의 flip 반영 밴드와 모양이 같으므로 한 라운드로 닫는다.
  - (d)의 비율 절은 한쪽만 본다. 두 팔이 함께 지는 결함(q35ratio m2, 이미지 경로 first=0)에서는 분모가 커져 비율이 0.16으로 떨어졌다. 그 뮤턴트는 (u)가 잡았다. 같은 라운드에서 비율의 바닥이나 pass 팔의 ik 거리 절대 상한을 FAIL-first와 함께 넣는다(S).
- **Qwen3.8 레버** (strataread·q38mtpd 순서 [유도]: 카드 raw Q5_1 → MTP → 적응형 residency → expert별 프리필 규칙)
  - `q38card` raw Q5_1 팔(aa): 슬롯당 3.07 MB로 packed 4.87 MB 대신 파일 바이트를 그대로 쓴다. A6000에 올라가는 비율이 0.385에서 0.59로 늘고, T=1 기준 +5–15 %다.
  - MTP 사슬(03): `mtpread`(0a, Mac 완료, 박스 단계 대기) → `mtprule`(0b) ‖ `mtpmeasure`(0c) → `q38rows` → `mtpload` → `mtpprog` → `mtpwin`. 설계는 `specs/wave-m8/reports/q38mtpd.md`다. 순환 상태 레인은 `deltalanes`(03, `linear/delta.rs`, GDN과 KDA 공유)가 받는다.
  - 적응형 residency: 정책은 `runtime/residency.rs` 한 곳에 둔다. 카운터는 `host/step.rs:718-757`, 교체는 새 `host/swap.rs`다. `SlotMap`에 "in flight" 상태가 필요하다. 먼저 라우터 트레이스를 Mac에서 재생해 판정한다(`router-trace.sh`가 qwen4exp를 잡는다). GLM의 가장 큰 항이다.
  - expert별 프리필 규칙: 교차점 c* ≈ 27슬롯 [유도]. 호스트 절반은 이미 `batch.rs:470`의 `exclude`에 있다. 엔진 호출자가 없으니 배선하거나 은퇴시킨다.
  - `cuMemHostRegister`가 `crates/` 어디에도 없다(S). 모든 DMA 레버의 전제이고, 없으면 pageable 14.4 GB/s다. 약 210 GB 등록 비용을 재는 프로브를 함께 둔다.
- **q8qdot**
  - Q8_0의 −128 wrap이 ik와 패리티가 맞는지 보이게 한다(S). `tools/ref/q8f0_ref.cpp`에 단위 스케일 −128 열을 만들어 gate B가 wrap을 보게 한다. gate A 쪽은 `012a854`가 닫았다.
  - `dot_row`의 Q8_0 AVX2 팔을 빼면 `_ =>` 미러로 조용히 떨어진다(S). 속도만 느려지고 값 게이트는 못 잡는다. 이름 붙은 거부나 커널 존재 단언으로 막는다.
  - `quant.rs:1119` q8_2_x4 왕복이 포화하지 않는다. `qdot/lib.rs:3406` Q5_1 꼬리 `corr*0.25`가 비대칭이다(각 XS, 먼저 읽기).
- **스필·ptx 도구**
  - `tools/ref/ptx-shapes.tsv:2` 머리글이 spill을 "stores"라고 적지만, 실제는 저장과 적재의 합이다(`ptx-scan.sh:88`; 80 = STL 10 + LDL 10 × 4 B). XS.
  - hcspill의 `lds.sh`를 `tools/`로 올린다(S, e1). ptx-scan에 `ld.shared`·SASS `LDS`/`STL`/`LDL` 열을 더한다.
  - `ds41_attn_seg_stage` 8 B 스필을 hcspill과 같은 방식(합쳐진 로드의 생존 구간)으로 종이 확인한다(S).
  - `hc_gated.rs:510` `launch_bounds(512, 2)` + k 바깥 순서로 2 블록/SM(S–M, 기하 부류, 토큰당 0.1 ms 이하 [유도]).
- **게이트 하니스**
  - Mac 단계만 거친 라운드의 새 게이트 절이 착륙 묶음에서 처음 돌았고, 열차 6에서 둘이 빨갛게 나왔다. `q35ubi`의 (d)는 예측이 빗나갔고, `q38ple`의 rollback은 참조가 다른 층의 탭을 썼다. 새 절을 처음 박스에서 돌리는 일을 착륙 묶음보다 앞에 둘지 정한다. 예를 들면 라운드마다 박스 스모크를 한 번 돌리거나, `--round-ledger`에 녹색 기록이 없는 새 게이트는 묶음이 거부하게 한다(S).
  - `gate_deepseek41_prefill.rs:442` handoff·places 절은 카드와 합성 입력만 쓰는데 V4.1 전체를 적재한다(S–M). 적재 없는 게이트로 떼어 낸다. 뮤턴트 그룹당 약 150 s가 적재다.
  - `gate-qwen4exp-meta`의 `&&` 연쇄는 `mtpread`가 rc 수집으로 고쳤다(착륙 대기).
  - `spec_fail_first.rs:24-29`: AVAILABLE `at` 유일성을 전체 행에 대해 검사하는 lib 테스트를 둔다(S).
  - `tools/check-arch.sh` 규칙 ①이 패밀리 자신의 `model::arch::qwen35moe`까지 외부로 센다(S). 그래서 plan38·program38·body38에 인라인 경로가 약 40개 생겼다.
- **문서 (XS)**
  - `hybrid.md:43`, `hybrid-lit-report.md:449`의 "평평한 라우터면 hit ≈ γ(0.23–0.33)"는 09-23 held-out 실측(61–74 % @ 16.7 %)과 FreeToken·JigSaw가 반박한다. 줄을 긋고 정정한다.
  - `facts.md:66`(pageable H2D 14.4 GB/s)과 `plan.md:105`(21.2)를 맞춘다.
  - `session-design.md:371` 체크포인트를 프롬프트 끝이 아니라 특수 토큰 경계에 둔다(OpenCode·OpenClaw의 편집 위치). 복원 게이트에 쓰이지 않은 0 상태 사례를 넣는다(aa glmfix 12).
  - `plan.md:12` DSpark 1.4–1.5× 예측이 09-24 k-rows 선형 법칙 위에 있는지 확인한다. 두 외부 실측(JigSaw +17–20 %, ox-boost 순손실)이 오프로드에서 작다고 한다.
  - ~~빈도 목록의 깊이 드리프트: 목록은 25k 토큰 절반에서 배웠다. 깊이 4096 이상의 hit를 재지 않았다(exllamav3 #315: 앞 문맥만 바뀌어도 cold 20.8 → 28.6 %). 같은 재생으로 잰다.~~ 09-30 목록 삭제로 닫음.
  - `~/opt/bloomery-mac-env.sh`가 호출자의 `T` 변수를 덮어쓴다(XS, 두 번 당함).

### 출시 트랙이 남긴 것 (09-27, e1 — `relrunner`, `soak`, 창 1)

- **V4.1 교차 엔진 표가 비어 있다**(rig-log 09-27#v41-xeng, #e21-3090). 참조 팔을 예열해도 llama.cpp 행이 모두 차가웠다(pp512 73–76 tok/s, 폴트 17–19만, `-r 2`의 둘째 반복까지 차가움). 공개 표에는 09-25 아침 값을 조건과 함께 둔다. 원인과 공정한 창의 설계는 조사 라운드 `memfit`(비행 중)이 낸다. 후보는 r8 사이드카 페이지, llama.cpp 적재의 WILLNEED 262.7 GB, 예열이 넣지 않은 engram 페이지다. r8 뒤 배치 (a)의 우리 pp512도 두 바퀴 다 차가웠다. 우리 호스트 작업 집합이 캐시를 넘는지가 같은 조사에 있다(03 영역과 닿는다).
- **soak 30분**은 aa의 열차 2 뒤 틈에 돈다(`just soak-ds41 30`, 약 34분[유도]).

- **서빙의 호스트 집합이 잠기지 않는다**(soak 보고). `bloomery-serve-ds41`는 배치 (a)에서 `BLOOMERY_HOST_LOCK`을 켜지 않는다. 3분 soak의 warm-up 동안 파일 기반 호스트 expert 페이지 약 34 GB가 회수됐다가 다시 폴트로 읽혔다(RssFile 209 → 175 → 195 GB). 호스트 집합 214 GB와 r8 사이드카 128.7 GB가 251 GiB 박스에 함께 올라 있다. 다른 트랙의 적재 때문인지, 서빙 작업 집합이 램을 넘어서인지는 이 자료로 가를 수 없다. 서빙 바이너리의 기본값을 잠금으로 둘지는 사용자 결정이다(S).
- 서버가 연결마다 스레드를 상한 없이 만든다(`crates/serve/src/api.rs` 연결 수락 루프, S). temperature > 0에서 토큰마다 n_vocab 크기 `Vec`를 새로 잡는다(`crates/gpu-gates/src/bind.rs`의 `logits()`, 버퍼 재사용, S). 위치 상한을 넘는 요청이 엔진 오류가 되어 서버 전체가 exit 70으로 끝난다. 요청 검증에서 400으로 거절하면 클라이언트 실수 하나로 서버가 죽지 않는다(`body.rs`의 `check_defined`, S).
- 러너(relrunner): 예열의 둘째 패스(캐시에서 4–7 s로 호스트 집합을 활성 목록에 올린다)는 MGLRU에서의 효과를 종이로 못 정해 넣지 않았다. 첫 시팅의 잔여 `majflt`가 판단 근거다(XS). `depth-ds41.sh` 머리의 "V4.1's ours is one decode step per token today"는 `43cd107` 뒤로 틀렸다(XS). `generate_ds41.rs` 머리의 `--place a` "the one the timing runners use"도 이제 gate가 있어 낡았다(XS). `majflt`는 기계 전체 카운터라고 행에 밝힌다(XS). `ref_cmd`가 빈 `REF_ENV`에서 공백 두 칸(XS). `tools/ref/depth-ds41-stub.sh`(러너의 박스 자체 시험)는 아무 검사도 부르지 않는다 — `check-recipes`에 박스 단계가 없으니, 러너를 바꾸는 라운드의 증명 목록에 넣는다(XS).

### 03 재구성이 남긴 것 (09-27, `q3prune`·`q3rope`)

- **착륙 기록.** 묶음 1(09-27 새벽): `q3prune`(`fca8171`), `q3rope`(`ade3f76`), `sass_inflight.py`(`2997a58`, q3gemmd에서 도구만). 커널은 지운 `qwen3moe_router` 엔트리 말고 움직이지 않았다. q3prune의 ptx-scan 여섯 바이너리는 base `a229bfa`와 그 행·md5 줄만 다르고(번들 −16,152 B), q3rope의 두 바이너리는 base `e4c501a`와 같다. 두 base와 지금 main 사이 기기 코드 변경은 두 라운드의 diff와 파일이 겹치지 않아 합성으로 읽었다. 착륙 트리를 다시 스캔하지는 않았고, `gate-ptx-spill`은 generate_ds41·gate_e2e의 엔트리 집합과 spill만 본다. 묶음(`tools/gate-batch.sh` 두 레인, 벽시계 370 s)은 15개 모두 rc 0, lint 133 그대로였다. 묶음은 `2b461b3` 위 트리에서 돌았고, 그 뒤 main이 문서 한 줄(`56eaab6`)만큼 움직여 그 위로 리베이스했다(코드 diff 0). 돌린 것은 qwen3moe-meta·router·experts·flash·e2e(두 팔)·gpu-gemm·ptx-spill과 정적 여덟이다. 뺀 것은 V2-Lite p-게이트, V4.1·DSpark 게이트, qwen3moe-qknorm·rope·down, model 크레이트의 Qwen3 밖 게이트다. 이들의 코드는 바뀌지 않았고 `just check`가 모든 타깃을 컴파일한다.
- **gemmsplit 착륙**(`760825c`, 09-27 아침, 묶음 2). 묶음 2(`tools/gate-batch.sh`, 12항목)는 11개가 첫 실행에 rc 0이었고, `gate-gpu-qwen3moe-e2e` 하나가 A6000의 `out of memory`로 빨갛게 끝났다. r8land 라운드의 두 카드 `stage-gpu-load-v41`이 3090 게이트 락만 잡은 채 A6000을 31.7 GB 들고 있었다(트리아지의 두 락 모드 결함 — aa의 lockfix `b437046`이 닫았다). 카드가 빈 것을 확인하고 단독으로 다시 돌려 rc 0(152 s)이었고, lint는 133이다. `gemm.rs`(2,415줄)를 주인별로 `gemm/` 여섯 파일로 나눴다: `kernels.rs`(`#[cuda_module]` 하나와 `#[kernel]` 엔트리 여섯 — 모듈 로드 수 21 그대로), `grouped.rs`, `route.rs`, `swiglu.rs`, `act.rs`, `mod.rs`(재수출). 엔트리 머리는 `gemm_block!` 하나, 타일 워드는 `tile_word`/`tile_parts`, 슈퍼블록 크기·오프셋은 이름 붙은 상수와 const assert, `enqueue_gemm`은 `GemmArgs` + `GemmLaunch::check`(거부 문구 18개 순서 그대로)다. 증명은 이동 급이다: ptx-scan 여섯 바이너리의 행·md5가 base `f7d6ee0`과 같고(번들 +22 B는 `__shared_mem_N` 번호와 선언 순서), 리드가 두 번들을 ptxas로 컴파일해 SASS를 대조했더니 GEMM 계열 15함수가 명령 단위로 같았다(나머지 6함수는 상수 뱅크 4 슬롯 번호만 다름 — 공유 메모리 배치는 안 움직였다). 게이트 셋 판정 줄과 ubatch 덤프 md5 여섯도 같다. 계약(`requires`)은 매크로로 옮기지 못했다(nvlabs 원장 #28·#29). 옛 `gemm.rs` 줄과 새 파일의 대응은 라운드 보고(스펙 폴더 wave-m7 `report-gemmsplit.md` §1)에 있다. 넘긴 것: `q3pp.py:142–143`의 낡은 정규식(q3rope 뒤 `flash_consts`가 main에서도 exit 3; `q3input`에 넣음, XS), Q6_K 오프셋·크기 사본 셋(`lib.rs`, `q6k_sel.rs`, `gemm/grouped.rs` — 주인 하나를 `cores.rs`의 `q6k_dequant` 옆에, S, 커널 라이브러리 라운드), `GgmlType::type_size`가 `const fn`이 아니라 카드 쪽 크기를 파일 리더와 컴파일 시점에 못 묶음(XS), `grouped.rs`의 Q5_K 워드 오프셋과 Q4_K 스테이징 리터럴(R6, XS, q3act C′), `GemmArgs` 이름이 gpu-vision의 것과 겹침(XS, op 라이브러리 라운드).
- **r8land 착륙**(`6b0ec2c` r8host, `1ad6599` r8land, `ea32015` r8review F1, 09-27 아침, 묶음 3). 호스트 티어가 V4.1의 routed gate·up을 r8 사이드카에서 행-레인 타일로 읽는다(`qdot::dot_q3k_r8_cols`). `BLOOMERY_R8`은 등록부의 행이고 기본은 on이며, on·off·main의 비트가 같다. 적재 게이트의 check 4가 사이드카 27,920,531쪽이 상주하는지 확인한다. 호스트 세트는 청크 21개로 걷는다. plan (b)의 190.63 GB populate가 evict 뒤 27.9–28.1 s에 끝났다(런타임 값, 장치 6.83 GB/s가 벽시계를 정함). 사이드카는 모든 줄과 오류에서 경로로 불린다. 묶음 3a(`just affected df44c74` 전체 94항목, lockfix `b437046` 위로 리베이스한 트리)는 모두 rc 0이었다(lint 133, 벽시계 57분). 묶음 3b(정적 여덟, gate-r8, X 레인 셋 — 셋째 커밋을 얹은 트리)에서는 `-lock`이 처음 돌아 녹색이었다: 호스트 세트 190,634,840,064 B를 청크 21개로 5.0 s에 잠갔고(런타임 값), VmLck·파생 페이지 합집합·호스트 세트가 같으며 사이드카 줄은 114,362,494,976 B다(r8land 보고의 계산값과 같음). `gate-gpu-ds41-faults`는 묶음에서 한 스텝 minflt 3(핀 2)으로 빨강이었다. 같은 창에 A6000에 다른 트랙의 compute 프로세스가 있어 `stage-gpu-load-v41`이 rc 75로 여덟 번 재시도했고, 홀드를 올려 단독으로 다시 돌리니 minflt 최대 2로 녹색이었다. 이 핀은 경계값에 붙어 있어 옆 적재에 흔들린다(동시 적재가 잠긴 페이지를 옮긴다는 09-26의 가설과 같은 모양, 여전히 가설 — 핀이나 게이트 배치의 판단은 트리아지 게이트 항목으로). 셋째 커밋은 r8review F1을 막는다. `PageDrop::release_sidecar`에 resident 사이드카를 넘기면 익명 사본에 `MADV_DONTNEED`가 걸려 gate·up이 0으로 읽혔을 것이다. 이제 이름 붙은 오류로 거부한다. 오늘 이 경로로 들어오는 호출자는 없다. gate-r8 절은 수정 전 트리에서 빨강(`got Ok(())`)이었고 수정 뒤 녹색이다. 이 커밋은 3a가 끝난 뒤 올렸다. 이 함수를 부르는 곳은 `gate_load_v41` 하나라서 3b의 두 stage와 정적 검사가 그 증명이다. 묶음 뒤 main이 문서 두 커밋(`973731f`, `31fe26e`)만큼 움직여 그 위로 리베이스했다(코드 diff 0). 디스패치 경로 비용(r8review F14): Rows 경로(off 팔, V2-Lite CPU)에도 쌍마다 비교·나눗셈이 하나씩 늘었다. 스레드당 µs 단위라 layer-batch union 66.7 ms의 0.1 %보다 훨씬 작다[계산값]. 잣대 안이라 카드가 A/B를 거절하므로 재지 않았다. 착륙 뒤 시팅: r8host-pp(on 대 off, P 512·4096, lcg·산문; `docs/cards/r8host-pp.card`, 약 32–33분[계산값])는 사용자 승인을 기다린다.
- **r8review 보고 → 라운드 `r8fix`**(09-27, 03, S–M; 원문 스펙 폴더 wave-m7 `report-r8review.md`, 코드 읽기만). F1(HIGH, 잠재)은 착륙 묶음에서 고쳤다. 나머지 가운데 r8fix가 가져갈 것:
  - F2(MED, 잠재): 사이드카가 어느 source로 검사됐는지 타입이 모른다. 모델 A의 사이드카를 모양이 같은 모델 B의 split과 `build_r8`에 넘기면 조용히 섞인다 → 재사용 표의 `Seen`을 `Sidecar` 안으로 옮기고 `R8Stack::of`가 대조한다.
  - F4(MED): 재사용 판정 `gives`의 건전성이 `check`와 `Inputs::of`가 같은 입력을 따로 모은다는 데 달려 있다 → `check`가 `&Inputs`를 받게 한다. F2와 한 구조 수정이다.
  - F3(MED): 박스에 사이드카가 없으면 step·prefill·chain-ffn·load가 source 대 source로 녹색이 되고, 흔적은 stderr 한 줄뿐이다(조용한 커버리지 손실). → r8을 덮어야 하는 게이트(최소 chain-ffn, `gate_load_v41`)는 `BLOOMERY_R8=off`를 명시하지 않았는데 사이드카가 없으면 이름으로 거부한다. chain-ffn은 aa 파일이라 hunk 목록을 보낸다. 덤으로 `gate-ds41-host`에 `layer_r8` 팔을 두어 ik 밴드와 대조한다.
  - LOW(XS씩): F5 페이지 해제 코어 두 사본, F6 resident 사이드카에서 거짓이 되는 populate·mlock SAFETY 문장, F7 청크 스레드 패닉 때 lock된 span이 풀리지 않음, F8 `HostLayer::layouts` pub과 낡은 doc, F9 `gate_load_v41`의 "the engine's set the same"이 쪽 수만 봄, F10 `w.n / grain`이 격자 밖을 자름(`n % grain == 0` assert), F11 경로의 파일이 교체되면 `(dev, ino)`로 새로 열기, F12 `first_shard`의 `unwrap_or_default()`(이름 붙은 오류로), F13 `PairWork` doc, F15 AVX2+F16C가 필요한 평범한 `#[test]` 셋을 hw로, F16 게이트의 자유 형식 `host_populate=`·`host_lock=` 줄, `host_lock.rs:41-47` sysconf 실패 때 조용히 4096, `r8file.rs:217-230` 맨 파일 이름이면 `.-r8/` 숨김 디렉터리.
  - 다른 라운드로: F17 `hybrid.rs`의 `on_off` 사본과 `flag`의 trim → hostcfg. `bench_v41_host`의 `unionr8` 자체 구현 → benchprune(이미 있음). step 게이트 `swap_effect`와 chain-ffn 게이트의 `Split::open` 재열기 → aa(r8land 보고와 같은 항목).
- **q3rope는 A/B 없이 구조로 착륙했다.** 표 적재가 1,720 µs(ctx 4352, 런타임 값)라 pp4096 계산값이 +0.39…+0.55 %로 두 빌드 잣대 안이다. 근거는 "스텝은 적재 일을 하지 않는다"는 규칙이고, 카드 `q3rope-pp`는 쓰지 않았다.
- **지금 도는 것과 다음.** 착륙 묶음 5가 들어갔다(아래 항목). 원장 31(범위 `for` 언롤)은 포크에서 고쳐 업스트림 [#1346](https://github.com/NVlabs/cuda-oxide/pull/1346)으로 냈고, 메인테이너의 코드 기준(`docs/upstream/cuda-oxide-pr.md` 5절)으로 다시 보면서 실결함 하나를 찾아 고친 판이 올라가 있다. 포크 `bloomery`는 업스트림 main `ec4aa479` 위의 패치 셋(`dcf5636d` requires 상수, `29213c14` 매크로 진단, `c76f1e17` #1346)으로 옮겼고, 옛 핀은 태그 `pin/e589793a`로 남겼다. 지금 도는 것은 라운드 `pinmove`다: bloomery의 핀을 `c76f1e17`로 옮기고 백엔드를 짓고, 업스트림 74커밋이 우리 커널의 무엇을 움직이는지 ptx-scan으로 가른다. 결과에 따라 이동 급 또는 전체 목록으로 착륙한다. 그 뒤가 Qwen3.6 몸체 `q35body`(q35lanes가 준 lane·ring 인터페이스 위, aa의 layerprogdesign과 gpumodel 이름), 그다음 `q35prefill`이다. Qwen3 줄은 kernelshape M2 매크로 모듈 이동, 호스트 줄은 `benchprune` → `hostcfg` → `hostone`이다.
- **`actdesign` 보고**(09-27 새벽, 설계, 메모 `docs/research/act-planes-design.md`, **aa 서명 09-27** — 조건 넷은 메모 §7 끝). 활성값 버퍼의 평면 집합을 적재 때 정한다. 집합은 그 자리 소비자들의 가중치 타입과 경로 계열(gemv·전문가·GEMM)에서 표 하나(`card_reads(ty, Family)`)로 나오고, 커널이 없는 소비자는 적재 때 `Unimplemented`로 한꺼번에 거부된다. 기록기는 집합 안의 평면만 쓰고(평면마다 행 수; 없는 평면은 길이 0 버퍼라 커널 ABI는 그대로), 읽는 쪽은 타입 뷰를 받고, 열 수는 런치 인자가 된다. Qwen3 프롬프트는 층당 117.4 MB, P 4096 한 번에 5.637 GB를 덜 쓰고 pp4096은 +1.88…+1.97 %다[계산값]. 감사의 8–9 ms와 같고, 창이 511 → 442 ms로 줄어 비율만 올랐다. V4.1은 호스트 그늘이라 벽시계 ≈ 0이고, DS2의 선행 조건이다. 이행: A(표, 호스트) → B(`ActPlanes`로 이동, ptx-scan 동일; aa 파일 11개를 기계적으로 바꾸므로 gpumodel 착륙 뒤) → C(기록기 열 곳에 행 수, PTX 이동, A/B 한 번 — 카드 초안은 메모 §6) → C′·E·F. D는 aa의 batchwide가 한다. **사용자 결정(09-27): `gemm_q5k`는 남긴다.** 삭제는 "IMMA 결정 뒤"로 보류돼 있었다(`rebuild.md:302`). 그런데 Qwen3.6-35B-A3B는 routed down이 40층 중 36층, GLM-5.3-Flash UD-Q4_K_XL은 43층 중 40층이 Q5_K라, 지우면 두 새 모델 모두 프롬프트 경로에 down GEMM이 없다. 범위 밖(보고만): 전문가 정렬 순서로 바로 양자화하기(ik `quantize_mmq_q8_1_id`, mistral.rs `mmq_quantize.cu:238`; V4.1의 `ds41_card_gather`와 GEMM의 `acol` 간접 참조를 없앨 레버 후보, 유도 먼저, M), `tensor.rs:191-201`의 `Q8ACT_MAX_SLOTS`가 호스트 유니온 상수를 공용 타입에 박은 것(B에서, XS), Q8Act 크기 공식 사본 다섯(B에서 `ActShape::bytes()` 하나로, S).
- **`hosttier` 보고**(09-27, 설계, 박스 안 씀, 메모 `docs/research/host-tier-design.md`, **aa 서명 09-27** — 1–11·13, 12는 조건부; 조건과 03의 답은 메모 §7 끝). 호스트 티어는 하나(`HostTier`)이고 포트가 둘이다. 스텝용 `StepPort`는 캡처한 그래프 안의 memop으로 넘긴다(exllamav3의 핸드오프 기제를 그래프에 넣은 모양이고, 참조 셋 중 그래프로 잡는 곳은 없다). 배치용 `BatchPort`는 이벤트와 호스트 sync로 넘긴다(ik 스케줄러 모양). 두 벌씩 있던 사실 셋(폴트 판독, `MappedHost`, `capturing`)은 주인을 하나씩만 남긴다. 디코드를 한 열짜리 `UnionCall`로 옮겨도 풀 디스패치 수(2)와 레인 절단은 `serve`와 같고, 다른 둘(steal 블록 상한, claim의 cheap look)은 hostone이 없앤다. 예측 효과가 V4.1 스텝당 −0.01…−0.06 ms(−0.03…−0.19 %)[계산값]라 decode A/B 카드는 `CARD_UNDER_RULER`로 거부된다. 그래서 C 단계는 구조 시험 T1–T7과 비트 동일 게이트로 착륙한다(`rebuild.md` §6-0 ②의 1순위 길 — 03 계획의 "decode A/B 한 번"은 지웠다). 이행은 선행(r8land, hostcfg, benchprune) → A(사실마다 주인 하나, 이동) → B(포트와 배치 기계 이동, gpumodel 뒤) → C(디코드를 union 호출로) → D(삭제: `Entry::Cols`, `matmul_q_group_cols_into`, `exclude`·`excluded_lb`는 스키마 변경) → E(hybridgate)이고, 모두 aa의 DS6·layerprog·batchwide보다 먼저다. **다음 모델에 대한 발견.** GLM-5.3-Flash는 오늘 배치대로면 디코드가 전부 호스트다(토큰당 약 38 ms[계산값], DRAM 바이트 바닥). 호스트 티어 말고 빠진 것은 카드의 routed Q5_K 전문가 커널 하나다. Qwen3.6-35B-A3B는 용량으로는 호스트 티어가 필요 없다(A6000에 파일 22.4 GB가 통째로 들어가고, 3090에도 2–3 GB가 남는다[계산값]). 그런데 Q5_K 스택을 가진 37층을 돌릴 커널이 카드에 없고, qwen 프로그램에는 호스트 티어도 없다(`modelspec-design.md:763`). 두 모델 모두 이 커널이 선행이다 → 카드 routed Q5_K 전문가 gemv는 5파동에서 aa `opslib`의 첫 커널로 간다(두 다음 모델 공통, 유도 먼저 — 기존 Q4_K·Q6_K 전문가 코어의 형제; aa 서명 조건 13). 범위 밖(보고만)의 처분: `ops.rs:3441`·`:3484` claim의 cheap look 부재 → hostone C. `hybrid.rs:1412`·`:1465`·`:2099`의 한 열 x 페이지 복사 → hostone D(`Hybrid.x`, 메모 §2.6). `lib.rs:2253-2278` `Gpu::fault`의 단어별 sync와 `prefill.rs:1920-1924` `fault_or`의 겹친 sync → hostone A(§7-3). `hybrid.rs:1937-1940` 감시 없는 배치 거부가 NaN 행과 `Ok`를 돌려주는 길 → hostone A(§7-7). V4.1 엔진은 늘 감시하고(`body.rs:2259`), 감시 없는 길은 V2-Lite와 `gate_hybrid.rs:882`의 핀뿐이다. `batch.rs:1120`의 늘 빈 `exclude`와 `excluded_lb` → hostone D(스키마 변경, aa 파일). `hybrid.rs:468-485` `MappedHost`의 PORTABLE·Sync → hostone A(§7-4). 전송 계층에 박힌 top-6(`batch.rs:1020`·`:1026`·`:1061`, `ffn.rs:1578-1579`) → hostone B(`n_used` 매개변수, §7-1). `tests/ds41_host.rs`가 `HostScratch`의 f32 결합에 기대는 절 → hostone C(메모 §2.6의 대체 절). `bench_v41_host.rs:1587-1626` engine 팔의 `serve` 재구현 → benchprune. `audit/cpu.md` CPU6의 "빠지는 것" → 09-27 정정했다. ik `-ncmoe` 도움말 → 업스트림 후보, 박스 mistral.rs 트리 → 문서 항목. **aa가 넘긴 것**(del2 검토, 09-27): del2가 `GpuModel`의 launch 카운터를 지우면 `hybrid.rs`의 `first_serve_lag_ns`(`:1167–1171`, `:2006–2010`)와 `ReplayWatch.failed`(`:1373–1379`, `:2031–2036`, 생성자가 늘 `None`)를 읽는 곳이 없다 → 재생 감시 전체가 아무것도 싣지 않으니 인자로 바꾸지 않고 지운다. `gpumodel`(aa)이 `replay_graph`를 다시 쓰면서 `serving_replay` 감싸기를 걷고, `hybrid.rs` 쪽(`ReplayWatch`, `REPLAY`, `serving_replay`, 두 서비스 함수의 `watch` 인자와 지연 합산, `first_serve_lag_ns`)도 이름 붙은 hunk로 가져간다(03 사전 승인, 착륙 전 hunk 목록; 메모 §7 끝). `enum Chain`은 `hybrid.rs`에 두고 hostone B가 `host/step.rs`로 옮긴다 — 그래서 hostcfg는 `model.rs`를 만지지 않고 gpumodel 옆에서 날 수 있다. aa 파일 위의 두 B는 하나씩: q3act B가 먼저, hostone B가 다음.
- **다음 03 라운드로 넘긴 것.**
  - `q3input`: pass 경로의 0 채움과 토큰당 sincosf(`prefill.rs:185–208`, 패스당 ≤ 3.2 µs[유도]), ubatch의 pageable 복사와 sync → pinned 버퍼(`ubatch.rs:307–346`), `prefill.rs:140–142` SAFETY의 drop 순서, `dispatch.rs:325` 스케일 사본, ubatch `enqueue`의 인접 `usize` 둘과 `ctx_max` 사본, `depth-qwen3moe.sh:506` arm 필터가 `stat prompt`를 떨어뜨리는 것과 `:22`·`:137`의 낡은 "ubatches of up to 512"(XS).
  - `q3gates`: `gate_qwen3moe_e2e.rs:162–163` `LONG` 문서가 거짓이다("three ubatch-sized units" — 절 (u)는 기본 크기에서 경계를 넘지 않는다; 문서 XS, 커버리지 S). `gate_qwen3moe_flash.rs:89` PIN-as-history 줄(XS).
  - router 모듈을 여는 다음 라운드(`kernelshape` M2): `router.rs:554`·`:706` SAFETY "as above", `launch_bounds(256)`과 `block`을 `FUSED_THREADS`에 const assert로 묶기, 호출처 없는 `RouterOut::tokens()`, `flash_gqa_prefill.rs`의 `POSITIONS` `pub`(`tools/ref/q3pp.py:123`이 `^pub const`를 정규식으로 읽으니 `(?:pub )?`로 같이 고친다), `fused.rs:527`의 라운드 이름 "P0b"(XS씩).
  - 버림: decode rope refresh(스텝당 ≈ 0.4 µs[유도]).
- **`kernelshape` 보고**(09-26 밤, 설계, 스펙 폴더 wave-m7 `report-kernelshape.md`). 형상 상수가 레지스터 배열·MMA 프래그먼트 역할·smem 배치를 정하는 커널은 넷이다: 플래시 디코드 스칼라·MMA, 프리필, 라우터 `route_warp`. 나머지는 이미 런타임 형상이다. N_USED·NORM_K·rope HEAD는 비용 없이 런타임 인자가 된다. const 제네릭 `#[kernel]`은 이 핀에서 권하지 않는다(정적 `SharedArray` E0401, `requires`에 const 이름 불가, 번들 병합 JIT, 해시 엔트리 이름). 권고는 `#[cuda_module]` 전체를 `macro_rules!`로 인스턴스화하는 것이다. Qwen3 인스턴스의 PTX가 구성상 같아서 `ptx-scan` 동일이 증명이 된다. 이동은 M0–M5이고, M0–M2는 ptx-scan 동일, M3는 비트 동일에 잣대 아래라 시간 A/B가 없다. **M2 매크로 모듈(rustfmt를 포기하고 증명은 ptx-scan 한 번) 대 B′(정렬된 소스를 얻고 비트 게이트와 차이 판정을 치른다)는 탐침 한 번이 가른다(리드 결정 09-27).** M2 라운드는 가장 작은 인스턴스 키 커널 `gqa_flash_seg`(PTX 433줄)를 B′ 모양(const 제네릭 `#[inline(always)]` 몸체와 얇은 비제네릭 엔트리)으로 옮겨 base와 `ptx-scan`을 대조하는 데서 연다. 행과 md5가 같으면 기존 인스턴스를 모두 B′로 옮기고, 증명은 이동 급이다. `tools/ref/ptx-canon.py`가 `reordered-only`를 내고 자원 열이 같으면 삭제 급과 같은 규칙으로 B′를 받는다. 그 밖이면 기존 Qwen3 인스턴스는 M2 매크로 모듈로 가고(증명은 ptx-scan 한 번), B′는 맞출 base가 없는 M5 새 몸체에만 쓴다. Qwen3.6-35B-A3B의 새 형상은 플래시 (HEAD 256, GROUP 8)와 라우터 전문가 256이다(`models-survey.md:104`, `:127`). nvlabs-ledger #20(스칼라 인자 헬퍼 하나만 떼어도 명령열이 바뀐 재현)이 있어 B′가 PTX를 지킨다는 기대는 낮게 잡는다. 탐침은 컴파일 시점 사실이라 박스 실행이 빌드 하나다. **먼저 할 것**: Qwen3를 한 번 열 때 번들 전체를 18번 적재한다 → 한 번 적재하고 `from_module`로 묶어 1번(S–M, `plan-ledger.md:946` "공유 모듈 캐시"와 같은 항목, 인스턴스를 늘리기 전; `ubatch.rs`와 `lib.rs`에 닿으니 gemmsplit과 aa의 del2가 착륙한 뒤). 문서(XS씩): `docs/upstream/nvlabs-ledger.md` #8의 "`launch_bounds`는 리터럴만"은 핀 코드가 const 식을 받는다고 한다(리터럴 전용은 `launch_contract`의 `block`·`dynamic_shared`) — 빌드로 확인한 뒤 정정; `requires`가 const 이름을 못 받는 새 사례 둘(router 계약들, `flash_gqa_prefill` 계약).
- **r8host 보고 → 라운드 `r8land` — 착륙(묶음 3, 위 기록; 넘긴 것 가운데 두 락 모드는 lockfix, 한국어 주석은 착륙 커밋, `unionr8` 팔은 benchprune)**(09-27, 03, opus; 브랜치 `r8host` = main + WIP 한 커밋, 원문 스펙 폴더 wave-m7 `report-r8host.md`). 호스트 티어가 routed gate/up을 r8 사이드카에서 행-레인 타일로 읽는다. 비트는 on = off = main이다. r8land이 남은 것을 가져간다: 레버를 등록부에 올리기(`HostLevers.r8`, Direct [03] — 형제 셋과 함께 `hostcfg`가 옮긴다, aa 동의), 적재 게이트 check 4가 사이드카 몫을 증명하게, `-lock`의 `page_union`을 파일별로, 사이드카 populate를 여러 스레드로(102.4 s → ≈ 53 s[유도]), 오류가 사이드카를 경로로 부르게, 재사용 재검사 한 번으로. 넘긴 것: `bench_v41_host`의 `unionr8` 사본 대신 엔진의 `R8Stack`을 도는 팔(S, `benchprune`), gate-union·gate-r8 레시피의 한국어 주석(리드, r8land 착륙 때).

### 열차 4가 남긴 것 (09-27 밤 — 03 `train4k`·`hostprog` 18개 + aa `q38reader`·`fix3`·`glmops`·`servetpl` + e1 `mac-check`·`mac-test`·`relnotes`·`batchfix`·`serverobust` + 03 `kfix` 넷 + aa `glmref` + 스필 핀 — 34커밋)

- 묶음: 117항목(`just affected`가 고른 105/105 + 정적 7 + ptx-scan 3 + `stage-gpu-load-v41`·`-lock` 이름으로) 모두 녹색, wall 2,420 s, lint 48. 같은 날 먼저 `ce66086`에서 돌린 사전 묶음(116항목, wall 2,602 s)은 113 녹색이었고, 빨강 셋(qwen35moe-e2e 절 (t)의 첫 실행, gpu-lib의 `QWEN35MOE` 순서에 `CacheValue` 빠짐, 핀 전 ptx-spill)을 이 열차의 커밋들이 닫았다. ptx-scan은 4f1bda8 대비 generate_ds41 151 → 169(+18: K 10과 GLM 연산 8), gate_e2e·gate_qwen3moe_e2e 96 → 110(+14)이고, 기존 행과 md5는 하나도 움직이지 않았다. 원장 건너뜀은 0이었다. pin 이동으로 모든 키가 움직인 것은 맞는 결과다. 다만 사전 묶음과 최종 묶음 사이에 호스트 전용 게이트까지 다시 돈 것은 원장 키의 결함이다. `recipes.py` `model_dirs()`가 트리의 `/models/…` 문자열을 전부 모으는데, glmref 시험 픽스처의 가짜 경로와 `tools/ref/models/glm5next.sh`(`/models/glm5next.sh`로 잘못 읽음)가 새로 잡혀 모든 키를 움직였다. e1이 항목별 모델 키로 고친다(열차 5).
- **Qwen3.8(qwen4exp) 첫 프로그램으로 가는 길.** 03 `q38prog`가 지금 있는 팔을 부른다: Sigmoid GDN → `gdn_norm_gate_sigmoid`(glmkda), 그룹 12 → `_256_p4`(q38gqa), 라우터 512/10 → `_512`(q38router), routed Q5_1 down → `q5_1_gemv_sel`(q38exp), 16/48 GDN → 타일 맵. 오늘 Body35의 계획은 Sigmoid GDN과 키 선택이 있는 GQA를 이름으로 거부한다. `q38prog`가 들어오면 이 둘이 팔이 된다. 막는 것은 둘이다. `moe.rs:753` `EXPERTS_INTO_MAX = 8` 때문에 `PageLayout`이 `n_used = 10`을 거부한다(호스트 티어). 카드의 routed Q5_1은 원시 `DevWeight`·`CardFormat` 팔이 필요하다(packed 66.7 GB 대 raw 27.1 GB — aa P1). QSA 선택기(평균 풀 인덱서, 블록 top-k, 선택 블록만 도는 p4 flash)는 03 `q38sel`(K5)이 맡는다. 위치 2,050까지는 QSA가 가시 토큰을 전부 골라 dense GQA와 비트가 같다(`docs/research/qwen4arch-design.md` §3 C). 그래서 첫 프로그램은 그 범위만 돌고 그 너머를 이름으로 거부한다. `q38sel`은 그 한계를 푸는 항목이지 첫 부팅의 선행이 아니다.
- **GLM-5.3-Flash 첫 프로그램으로 가는 길.** 카드 연산 넷(Q8_0 FFN, `hc_pre_q8_0`, 라우터 288/8, NoPE latent와 인덱서 키)과 KDA·sigmoid 게이트 norm이 들어왔다. 남은 것: `ds41_ffn_handoff`(`chain/ffn.rs:221`)의 `N_USED = 6`이 컴파일 상수였다. 03 `slot8`(열차 5, add 급)이 handoff·post(+streams)·card_acc·card_gather에 `_8` 엔트리를 더하고 런처가 `n_used`로 고른다(6은 base 엔트리 그대로, 그 밖은 이름 붙은 `Shape`). GLM 레이어 프로그램은 aa `glmprog`(L, 맥)가 짓는 중이다. `hc_pre_q8_0`는 Own 규칙이라 임계 경로에 서고, 쌍둥이 실측(10.97 µs/런치)으로 토큰당 약 1 ms다[유도]. glmprog 계산서의 한 항이다. ik는 `kr_l`을 `--dsa`에서만 쓴다. 인덱서 키의 ik 밴드는 glmref의 `--dsa` 세트가 있어야 잰다.
- 03 몫: `of_routed`가 카드 `_sel` 커널이 있는지 안 본다. 그래서 커버리지 목록에 K4의 43+5층이 안 보인다. Qwen3.8 5개 층의 카드 Q8_0 `_sel`과 카드 우선 배치는 03 다음 라운드다. `kda_ik`는 glmref 착륙 뒤 레시피로 넣는다(`*ARGS` 통과 또는 레시피 하나). `body35.rs:339`에 (head, group) → 인스턴스 표를 둔다(q38prog). 메인라인 `build_gdn_l2_norm`은 1/√(Σx²+eps)이고 ggml `l2_norm`의 1/max(√Σ, eps)와 다르다. q38prog의 밴드가 이 차이를 이름으로 적는다. justfile의 `gate-gpu-linear`·`gate-gpu-qwen35moe-attn` 주석이 아직 Qwen3.6 모양만 말한다(XS).
- 호스트 티어: `HostCfg`가 `HYBRID_OVERLAP`·`DEFER_QUANT`·`STEAL_BLOCKS`를 은퇴시켰다. 위 「호스트 expert 티어」의 P2 꼬리 항목(`STEAL_BLOCKS` 4/16/64 A/A)은 그 레버가 없어져 돌 수 없다. 꼬리를 다시 볼 때는 `HostTier` 안의 블록 크기로 새 카드를 쓴다. hostab B의 V4.1 쪽(`hostb2`: 배치 기계 하나, `SlotMap`을 `HostTier`로, `impl Port for HostLeg`)은 열차 5다. 그 보고의 제안 둘(배치 포트 `BatchLeg`, handoff `_8`)은 aa가 판정한다.
- glmmut이 남긴 것: cr3 ⓑ `kquant/act.rs:45` `apply`가 모르는 act 코드를 silu로 돈다. 맞는 fault 사이트가 없다(`ExpertId`·`QuantColumn`뿐). 새 사이트 번호가 필요하다(16은 glmmla, 17부터는 03). `gate_kquant` `band_case`는 커널 출력이 비유한이면 FAIL 줄 대신 게이트를 끝내서 뒤 절이 안 보인다(S). `gate_deepseek41_hc` `check_q8_0`는 비융합 제곱 변이(D3)를 7케이스 중 하나로만 잡는다. 제곱 반올림이 드러나는 큰 동적 범위 입력이 필요하다(XS–S). `gate_kquant:1323`이 클램프된 행을 아직 `act::silu_ik`로 센다. 오라클과 같은 `qdot`으로 맞춘다(XS).
- progshape가 남긴 것: `crates/gpu/src/model.rs:590` `replay(1, Chain::Step)` 하드코딩 → 본체 쪽 상수 하나(XS). `ced.rs:259`의 `every`를 `runtime::state::every_position`으로(R2, S). `gate_deepseek41_skew.rs:861` pair memop 순서 손 사본 → `sched::order`에서 유도(S). `ffn.rs:1050` `enqueue_shadowed` 호출자 하나(XS). `affected-gates.sh`가 Cargo.lock 한 줄이나 dev-dep 한 줄에 모든 빌드를 고른다(패키지 단위로, S). check-arch 규칙 ⑤(프로그램이 스케줄 이름을 쓰지 않음)가 없다(XS).
- **착륙 전에 잡은 것 셋.** ① K 라운드의 두 커밋(glmkda, q38gqa)이 공유 몸체를 제네릭으로 만들면서 기존 Qwen3.6 엔트리 다섯(`gdn_conv_prep`, `gdn_norm_gate`, `gqa_flash_seg_256`, `gqa_flash_seg_mma_256`, `gqa_prefill_flash_256`)의 md5를 움직였다. add 급 증명이 서지 않는다. 03 `kfix`가 기존 엔트리를 4f1bda8의 본문으로 되돌렸고(호출 그래프 diff 0), 공유 몸체로 합치는 일은 비트 동일 증명과 Qwen3.6 A/B를 붙여 열차 5 이후에 한다. 같은 자리에서 p4 프리필의 jit_local 24 B가 cuda-oxide 결함으로 드러났다(nvlabs-ledger §12). ② `gate_qwen35moe_e2e`의 스텝 세트 절 (t)는 박스에서 한 번도 돈 적이 없었고, ik가 쓰는 K `[256, n_kv·cells]`·flash V 평면 모양을 몰랐다(03 `c737cd4`, 첫 실행에서 STEP4·D1K argmax가 ik와 같다). ③ `mod bind`(서버 엔진 스레드)의 단위 시험을 어느 게이트도 컴파일하지 않았다(`deepseek41` 피처 뒤). e1이 `gate-ds41-bind`를 더했다.
- **요청 사이 KV 재사용(감사 `kvreuse`, 읽기 전용, 09-27 밤; 보고는 리드 스크래치).** 지금 서빙되는 실모델은 V4.1 하나다. 10턴 채팅에서 토큰 가중 적중률은 thinking off 약 96 %, on 약 83 %[유도]다. 막는 것을 크기순으로 적는다.
  ① **재귀 모델(GLM·Qwen3.6·Qwen3.8)의 keep이 전부 아니면 0(M).** 한 바이트만 달라도 매 턴 전체를 다시 프리필한다. GLM은 reasoning을 돌려주지 않는 흔한 클라이언트에서 적중 0 %다. 엔진이 `prefill` 호출 끝마다 재귀 state와 conv 링의 호스트 체크포인트를 찍고, `keepable(n)`을 n 이하의 가장 큰 체크포인트로 둔다(GLM 152.6 MB, 복원 약 5.8 ms — session-design). 선례는 mainline `server-context.cpp:3549-3575`와 mistral.rs `prefix_cacher.rs`. 재귀 모델을 에이전트 작업에 쓰려면 이것이 최소 조건이다.
  ② **슬롯 하나, 호스트 프롬프트 캐시 없음(M–L).** 다른 접두사 요청 하나가 끼면 다음 턴이 대화 전체를 다시 계산한다(3.5k 약 12 s, 16k 약 56 s). V4.1 `save_state`/`restore_state`와 llama `--cache-ram` 같은 호스트 LRU가 필요하다.
  ③ **V4.1 CED hole(S).** 긴 첫 호출 안의 공유 시스템 프롬프트는 되돌아갈 수 없다. serve가 첫 요청을 첫 user 시작에서 두 호출로 나누면 풀린다(시스템 프롬프트당 +23 % 한 번[유도]).
  ④ 관찰성(XS): `/metrics`에 `prompt_tokens_cached_total`이 없고, `reuse`가 0으로 떨어질 때 남기는 기록도 없다.
  ⑤ 게이트(S): `gate_ds41_serve`에 thinking-on 2턴, 3턴 이상, 128 넘는 응답, 첫 호출 안쪽 분기를 넣는다. 오라클 `kept()`가 hole 규칙을 모른다.
  ⑥ Qwen3 서빙 바인딩(M).
  ~~V4.1의 16,384 서빙 캡도 에이전트 루프를 8–9스텝에서 막는다.~~ 2251355f가 캡을 걷었다. 이제 `--ctx`(기본 32,768)까지 서빙한다.
- 03 `hostsize`가 남긴 것(열차 5): `ops.rs:1896` `GROUP_INLINE=16`이라 Qwen3.8의 한 토큰 호스트 gate/up(짝 20)이 짝별 Flex 목록을 힙으로 넘긴다. 층 호출당 약 6회 할당이라 Qwen3.8에서만 "스텝은 할당하지 않는다"가 깨진다(M, 같은 임대 A/B). `ops.rs:2494` `MAX_DEFER_SLOTS=16`은 n_used ≥ 17이면 비트는 같지만 느린 사전 패스를 조용히 탄다. 적재 때 이름으로 알린다(S). `host/batch.rs:394` 배치 목록은 적재 때가 아니라 첫 최대 배치에서 자란다(S). `moe.rs` `HostLayer::experts_into`에 `fits` 검사가 없다(S). 문서 다섯 곳이 `EXPERTS_INTO_MAX`를 아직 현재형으로 쓴다(S).
- 빠진 스택: aa `lintexpect`(54파일, `allow` → `expect` + R16 reason)는 unfor·hostab과 겹쳐 열차 4 끝에서 새로 돈다. e1 `serverobust`는 처음 판이 열차 3 `session`의 "엔진이 위치 거울을 두지 않는다" 규칙과 어긋나 e1이 그 규칙대로 다시 얹었고, 이 열차에 탔다.

### 열차 3이 남긴 것 (09-27 저녁, `session` `605def7` · `launchlog` `38c7e84` · `q5kexp` `7f14cab` · `glm5next` `8965c95` · `glmserve` `09acc76` — aa 한 곳 착륙의 첫 열차)

- 묶음: 110항목(`just affected`가 고른 100/100 + 정적 7 + ptx-scan 3) 중 109 녹색, wall 3,067 s, lint 48. ptx-scan은 base `b05eaee`에 `kq_gate_up_act_q5k`·`q5k_gemv_sel` 두 행만 더해졌고(generate_ds41 149 → 151, gate_e2e·gate_qwen3moe_e2e 94 → 96) 나머지 행·md5는 같다. 빨강 하나는 gate-r8 `a_leftover_part_is_removed_and_a_live_one_is_not`이었다: libtest 병렬 테스트의 spawn이 fork와 exec 사이에 `.part` 잠금의 열린 파일 기술을 쥔다. 단독 3/3 녹색이고, 수정(LOCK_UN)은 03 `r8types`가 열차 4로 가져온다.
- session 커밋은 이동 이상이다: eager + 드래프트는 두 번째 헤드를 첫 타이밍 패스에서 만든다(`--warm` 기본 0), graph + 드래프트는 더미 쌍 패스를 돌지 않는다. 그 HEAD의 첫 시팅(e1 창 2)이 `time step`·`time pass`·SMOKE 줄의 구조를 열차 3 전 로그와 비교한다.
- 리뷰 `cr3`(23건, 보고 원문은 리드 스크래치)의 처분: runtime의 패스 안 EOG·verify 폭을 모르는 ctx 검사·드래프트 리셋 계약과 coverage 사본·스템 표 두 벌은 aa `fix3`(열차 4). app·`generate_ds41`의 여덟(④ eager 워밍, ⑧ `keepable`·`tap_width`가 오류를 0으로, ⑯ `Session.ctx` 중복 — oneload의 `from_model(model, ctx)`까지, ⑰ 노드 수 재계산, ⑱ `OpenLog` 순서 검사, ⑲ 빈 프롬프트가 토큰 0, ⑳ `skip_to`의 `as u32`, ㉒ 호출자 없는 API와 `logits` Vec 재할당)은 oneload 뒤 aa 픽스업(열차 5). kquant의 셋(act 절의 오라클이 커널 자신의 `swiglu_clamp` — `qdot::swiglu_clamp`로, `act::apply`가 모르는 코드를 silu로 처리 — fault로, `expf_ik` 사본 셋)은 `ffnq8act`가 박스 슬롯에서. serve의 도구 형식 추측(모르는 템플릿을 DSML로)은 aa `servetpl`이 `Unparsed` + 501로 닫았다(열차 4). Walk A와 cores의 겹침(⑦, M)과 Q5_K 고정 런처(⑮)는 opslib 몫.

### 03 착륙 묶음 5 (09-27, `q35attn` `4340bef`, `q35moe` `d47064c`·`ea9b603`, `q35lanes` `5f90fff`, `q3gates` `b3a4c68`)

- **착륙 기록.** 네 라운드를 aa의 열차 2와 e1의 도구 셋(`a0e6210`) 위에 한 줄로 쌓아 한 묶음으로 돌렸다. `q35moe`의 슬롯 상한이 `gemm_route`의 md5를 움직여 어차피 전체 목록이라 나머지 둘도 같이 실었다. 묶음 A는 94항목 중 93이 rc 0이고 wall은 2,120 s다(예측 2,484 s[유도]). 빨강 하나는 `check-levers`인데, e1의 relrunner2가 `BLOOMERY_AB_ORDER`를 레지스트리에 넣지 않은 base의 빨강이었다(main 트리에서도 같은 18건). 03이 먼저 착륙하고 e1이 그 위에 행을 넣는 순서로 가서 묶음을 다시 돌지 않았다(`4ad70ca`에서 녹색). V4.1 적재 셋은 묶음 B로 3/3, lint는 48이다.
  - `q35attn`: Qwen3.6 전체 어텐션 층의 카드 커널 — 헤드 256의 q/k 노름과 부분 NEOX 로프, 디코드 플래시(256, 8)와 프리필 플래시 256, 출력 게이트를 접은 q8_1 양자화. 새 (256, 8) 본체는 const-제네릭(`<HEAD, QW>`)이고 기존 Qwen3 엔트리는 그대로다(kernelshape M2 탐침: 128 본체를 옮기면 md5가 움직인다).
  - `q35moe`: 257행 게이트 라우터(256 전문가 + 공유 전문가를 아홉째 슬롯으로, 가중치 sigmoid, 재정규화 없음), F32 결합 스택, 슬롯 상한 36,864(4,096토큰 ubatch × 9)와 Qwen3 `UBATCH` 4,096 고정. ik의 합 순서는 `(routed + resid) + shexp`라 비교는 l_out 밴드다.
  - `q35lanes`: GDN 커널이 몸체의 상태 규칙을 받았다 — delta는 `[lanes][n_v][128][128]` 상태의 한 lane을 제자리에서 읽고 쓰고, lane은 디바이스 워드라 그래프 하나가 모든 스텝을 섬긴다. 범위 밖 워드는 새 폴트 `DeltaLane`, lanes > 1은 이름으로 거부. conv는 위치로 색인하는 ring(`pos mod 11`)을 읽어 롤백에 복사가 없고, 위치가 연속이 아니면 `LinearConv`. 디코드 conv 바이트 −16.6 %, 512토큰 호출은 +0.77 %[유도](예측 "같거나 작다"를 넘었다 — ring 쓰기).
  - `q3gates`: Qwen3 게이트를 계약마다 바이너리 하나로 — ubatch 라우터는 router 게이트로, head argmax는 새 `gate_qwen3moe_head`, qknorm은 rope의 한 절, 그룹 GEMM 벤치는 `gate_gemm`으로. e2e는 텐서 코어 플래시로 한 번만 돈다(163–219 s → 81 s). `BLOOMERY_GQA_MMA`는 퇴역했다. 스칼라 재실행이 덮던 것(스칼라 플래시 위의 e2e 절들)은 엔진 경로가 아니라 커밋에 날짜와 함께 적었다.
- **남긴 것**(각각 크기):
  - `q35attn`: 프리필 256의 레지스터가 예측 186–194에서 250으로 빗나갔다. SASS 생존 구간을 읽으면 256 본체의 ldmatrix 주소에 런타임 항 `half_lines`가 u32로 잘린 usize 식 안에 있어, (스텝, 타일)마다 오프셋이 레지스터 하나씩 끌어올려진다(LDSM만 먹는 IMAD 레지스터 60개, 128 본체는 8개). `4·LINE·half_lines`를 루프 앞에서 기준 주소에 한 번 더하면 약 195–200[유도]이다 — 지금은 smem 98 KB가 이미 SM당 1블록이라 0이고, smem을 줄일 때 값이 생긴다(XS). 교환 덧셈의 `if dh == 0 {a+b} else {b+a}`는 IEEE 덧셈이 교환적이라 한 번이면 된다(XS). `RopeRows`의 폭이 HEAD 고정(`scratch.rs:149`) — q35body가 n_rot 폭을 준다. 게이트 양자화를 `expf_ik` 시그모이드로 비트 일치(S), `Q8Act` 읽기 접근자(XS).
  - `q35moe`: `gate_gemm.rs`의 route 표에 ("qwen35", 257, 9) 없음(S), `elem.rs:306-309` 문서가 FMA 없다고 하나 PTX는 `fma.rn`(XS), `route_core.rs:57`·`experts.rs:4` 문서 낡음(XS), `RouterOut` 호스트 사본 둘(S), `gate-batch.sh`의 락 대기가 시간 중앙값에 섞이던 것은 e1의 `a0e6210`이 닫았다.
  - `q35lanes`: m > 8 호출은 ring 마지막 3행만 써도 된다(XS, 불변식이 둘로 갈림), delta 레지스터 +10의 출처를 prefetch 레버 전에 SASS로(S), fault `Display`가 cause를 두 번 찍는다(XS), `expf_ik` 중복(XS). lanes > 1의 토큰별 저장은 층·토큰당 2 MiB, m = 5 verify 30층이면 +0.37 ms[유도].
  - **조용한 0개 절**(aa의 round 테스트 호스트 실측, 09-27): `gate-qwen35moe-meta`의 앞절 `--lib -- arch::qwen35moe`는 `arch/qwen35moe`에 `#[test]`가 하나도 없어 테스트 0개를 돌고 녹색이다. 절은 지운다(XS). 부류를 닫는 자리는 `tools/gate.sh`다: 이름 필터를 준 호출이 통과 테스트 0개로 끝나면 이름 붙은 실패로 바꾼다(S — gate.sh는 모든 CPU 게이트의 키에 들어가니 다음 착륙 묶음에 싣는다). 같은 모양의 다른 절이 있는지는 그 가드가 첫 묶음에서 보여 준다.
  - `q3gates`: "ubatch 뒤 1–8토큰 꼬리 pass"를 한 토큰 경로와 (u) 밴드로 비교하는 절이 원래 없다 — (u) 프롬프트 하나를 ubatch 512, n = 1025로(S). `gate_gemm`의 `mod bench`와 `gate_p8`의 약 80줄 중복(S), rope 두 절이 `AttnRows`를 두 번 읽음(S), `GEMM_SPREAD_RATIO` PIN 문서의 "scalar arm"(XS, PIN이라 날짜 줄로).

### 03 착륙 묶음 4 (09-27, `q3input` `8bfaa81`, `q35oracle` `a55dd10`, `q35gdn` `f1e2b56`, `r8fix` `e927f1e`)

- **착륙 기록.** 네 커밋을 del2(`e28c7e2`) 위로 리베이스해 한 묶음으로 돌렸다. 묶음 A는 95항목이 모두 rc 0이고 wall은 3,810 s다(예측 3,070 s[유도], 1.24배 — aa의 두 라운드가 트랙 디렉터리에서 빌드했고 `stage-gpu-load-v41`이 rc 75를 아홉 번 재시도했다). lint는 48이다. V4.1을 적재하는 lane-B 셋(`gate-gpu-ds41-chain-ffn`, `gate-ds41-host`, `gate-ds41-kld`)은 두 레인 적재 겹침을 피해 묶음 B로 한 레인에서 돌렸다: 3항목 모두 rc 0, wall 26 s(chain-ffn 121 checks 0 failed, ds41-host r8=on 40층 PASS).
  - `q3input`: 세 경로(decode, P ≤ 8 pass, ubatch)가 입력 `ids + pos0` 하나를 쓰고, embedding 런치가 행마다 위치와 live key 수를 쓴다. rope는 몸체가 적재 때 만든 ctx × 128 표를 위치로 읽는다. dump 60개의 md5가 base와 같고 노드 핀 604/601/673 그대로다. PTX는 `embed_rows_q4k`와 `head_norm_neox_append`(regs 30 → 27)만 움직였다. 예측 효과 +0.02…+0.14 %[유도]는 잣대 안이라 timed A/B는 없다. `stat prompt`의 `copy_us`는 이제 enqueue만 재므로 옛 행과 같은 표에 두지 않는다.
  - `q35oracle`: qwen35moe refset 족과 모델 프로필, `dump-ref-qwen35moe` 레시피. 세 세트(배치, step4 every-node, d1k)가 박스에 있고 `gate-refset`이 16세트 녹색이다. 공유 `dump_ref`를 트리 소스로 다시 지었다(낡은 소스로 `[stale-binary]` 거부 중이었다). 서베이의 열린 질문 셋: Q1 ik의 클램프는 발동하지 않는다(최대 |S| 27.7, 모든 `ssm_a` < 0이라 g ≤ 0), Q3 `new_state`는 ik가 넘기는 상태다(30/30층 비트), Q5 텍스트 IMROPE는 64차원 NEOX와 같다(어텐션 10층 max|diff| 0). 덤프 wall은 58 s로 예측 1.5–2.8분보다 짧았다(틀린 항은 고정비, 카드에 적었다). 층 37에서 exp(g)가 f32 0으로 떨어지는 자리가 있다(스텝 세트당 960 중 1) — 근사 exp 커널은 거기서 비트가 갈린다.
  - `q35gdn`: Gated DeltaNet 카드 커널 셋(conv+준비, delta 스텝, 게이트 노름), 각각 호스트 규칙과 비트 동일, 512토큰 prefill = 1토큰 호출 512번. 상태는 `[n_v][v][k]`(mainline·mistral.rs 배치). 증명은 aa가 제안한 **add 급**의 첫 사례다: 기존 행과 md5가 그대로이고 새 행만 더해졌다. 디코드 층당 4.69 MB, 6.7 µs, 512 ubatch의 GDN 재귀 30층 합 4.3–6.0 ms[유도] — 옛 22 ms는 mainline 커널의 실측이었다. 원장 31은 이 라운드가 찾았다.
  - `r8fix`: r8 사이드카가 자기를 검사한 원본의 입력을 들고 다니고, split 옆에서 읽는 모든 곳이 먼저 짝을 확인한다(다른 모델의 split과 짝지으면 이름 붙은 거부). r8을 덮는 게이트는 사이드카가 없으면 거부한다(`BLOOMERY_R8=off`는 원본으로). 리뷰의 작은 항목 열둘. chain-ffn 게이트 네 줄은 aa가 승인했다. 적재 두 스테이지가 새 `populate:`/`lock:` 줄과 (파일, run) 비교로 녹색이다.
- **남긴 것**(각각 크기):
  - `q3input`: `crates/gpu-deepseek41/src/draft/stage.rs:82–141`의 `Inbox`와 qwen3moe `scratch.rs`의 `Inbox`가 같은 타입이다 — 공통 코어를 `crates/gpu`로(S, `lib.rs`는 aa). V2-Lite refresh(`arch/deepseek2/mod.rs:306,315`)가 스텝마다 `Vec`을 할당하고 sync 복사한다(M). `param_view` 창의 SAFETY 불변식 여섯 사본 → 수명 있는 `View<'a>`(R2, S–M). `model.rs:750–756` `step` 문서(XS, aa).
  - `q35oracle`: `build-ref-dump`가 기본 프로필(deepseek2)로 지어 다른 프로필에 `[foreign-lib]` 함정(한 줄), `dump_ref --list-nodes` 없음(S–M), qwen3moe 노드 덤프에 refset 족 없음(S), ik 스칼라 경로가 NaN 상태를 −1e6으로, NaN g를 50으로 바꾼다(ik 쪽, 업스트림 후보). Q3 전용 세트 `u1s4`/`u1s5`(3 GB)는 q35body 뒤에 지운다.
  - `q35gdn`: `expf_ik` 중복(`gpu-deepseek41/src/experts.rs:54`, XS), delta prefetch 레버(`linear/delta.rs:213`, 토큰당 ~700 → ~504 사이클[유도], M), 디코드 전용 norm_gate 융합(S–M), fault `Display`가 cause를 두 번 찍는다(XS). softplus는 ik와 맞추려고 ggml 모양으로 뒀다(log1p가 더 정확하다).
  - `r8fix`: `experts_into`/`stacks_of`/`populate`/`resident`/`HostLock::lock`이 호출마다 `&Split`을 받아 짝이 호출의 split까지 묶지 못한다(F2 부류, S), 적재 게이트 `evict`가 해제 뒤 짝 확인 창을 다시 부른다(XS), `drop_pages`의 호출자 계약 → `FileMapping` newtype(R28, S), 짝 거부가 `PlacementError::Host(String)`에 문자열로 싸여 있다(S, `placement.rs`·`lib.rs`).

### 재구성 열차 2가 남긴 것 (09-27 오후, `gpumodel` `ed9c368` · `modelspec` `2a35555` · `levers2` `6abaa16` — 한 묶음으로 착륙)

- **착륙 기록.** 셋을 한 스택으로 리베이스해(gpumodel → modelspec → levers2) 묶음 한 번으로 착륙했다(`plan.md` 「함대」 규칙 13). 묶음: `total=104 red=0 wall=1877 s lint_warnings=48 on 82fbcc2; the first batch on the same list was red on two items (the levers2 record test, fixed; gate-gpu-ds41-faults at one step's minflt, green on the rerun)`. 셋 다 이동이다 — gpumodel은 ptx-scan 세 bin(generate_ds41·gate_e2e·gate_qwen3moe_e2e)이 행·md5까지 base와 같고 노드 핀(1169/2338, 1172/2344, 648, 604, 601/673)이 그대로다; modelspec은 ptx-scan 셋 동일에 GPU 게이트 일곱과 dspark-loop의 verdict가 base와 같다; levers2는 자기 base(cdd90f3)에서 ptx-scan 동일·verdict 동일(이름 붙은 새 거절만 다름)이다. 이름 붙은 동작 변경은 커밋 메시지에 하나씩 적었다(V4-Flash 거절 목록의 인스턴스 항목 셋, 창 전용 층 인덱스 거절, qwen35moe 파일의 커버리지 거절; 미지 `BLOOMERY_*` 이름·바이너리가 안 쓰는 레버·`+2`/`02`·목록 밖 record kind의 거절). 커버리지 변경 하나: `gate-ds41-load` (iv)의 seed 절이 빠졌다 — V4.1 `Body`에 `seed_depth`가 없어(`Instrumented`는 V2-Lite·Qwen3만) 그 거절이 컴파일 오류가 됐다(09-27, 커밋 메시지에 사유).
- **리드가 리베이스에서 합친 것.** `crates/gpu-gates/src/engine.rs`: modelspec의 spec 디스패치(커버리지 검사 뒤 `read.spec.arch`로 분기) 위에 gpumodel의 생성자(`Deepseek2Model::open`, `Qwen3moeModel::open(Gpu::new()?, file, lever_opts(ctx)?)`). levers2의 레지스트리에 del2의 은퇴 행 셋을 다시 얹고 `DECISION_4` 상수를 뺐으며, del2의 이름별 거절 시험 둘은 levers2의 일반 시험(`retired_names_are_refused_whatever_their_value`, 은퇴 행 전부)이 덮어 싣지 않았다. 리드 행: `BLOOMERY_BOX_CARD`(러너; 이 행이 없으면 `at_main` 바이너리 전부가 거절한다 — levers2 보고의 예측대로), `BLOOMERY_GATE_ROUND_LEDGER`(e1 `437eb2e`의 경로), `BLOOMERY_R8`(main 것을 복사; r8land가 levers2의 base 뒤에 착륙), `ds41_meta.rs`의 `BLOOMERY_DSPARK_MODEL` 읽기를 direct 목록에; 기준 뒤 착륙한 코드와 맞춘 것 — 러너 행 `BLOOMERY_GEN_PLACE`·`BLOOMERY_PREHEAT`(`ref/depth-ds41.sh`), direct 목록에 `ds41_host.rs`의 R8 읽기(03 승인, `r8_lever()`가 hybrid.rs와 같은 제자리 on/off 읽기)와 soak의 `CUDA_VISIBLE_DEVICES`, `soak_ds41_serve`의 `at_main`에 서버와 같은 `ACTS_ON`, levers2의 record 시험에 r8fix의 `sidecar_bytes`(첫 묶음이 여기서 빨강); `BLOOMERY_CPU_RUST` 행 삭제(주인 `cpu-measure.sh`가 del2로 갔다). AGENTS: Commands에 `gate-qwen35moe-meta`, 변경 클래스 표에 **"add" 행**(새 커널 계열·엔트리: ptx-scan = base + 새 행만, gate-ptx-spill이 그 행에서만 빨강→핀→녹색, 계열 게이트 절마다 FAIL-first, 시간 A/B 없음; 첫 적용 `q5kexp`). `undocumented_unsafe_blocks`를 `deny`로(del2 뒤 0/48; MUL-11의 래칫은 닫힘 — 이슈는 리드가 닫는다).
- **03 파일의 훙크(03 승인 09-27).** gpumodel: `arch/qwen3moe/body.rs`(`OpenOpts`, `FlashKind::from_mma`, `impl GpuModel<Body> { open, lever_opts }`), `mod.rs` 한 줄, `hybrid.rs`의 replay-watch 배관 제거(del2가 런치 스레드를 지웠으니 죽은 배관). modelspec: `arch/qwen3moe/spec.rs` 신규 + `mod.rs` 한 줄. 03 주의: q3input(`99c0d39`)이 같은 body.rs를 크게 바꿨으므로(`RopeRows`, `Prefill::new(stream, dims)`, `resident_bytes`에 Inbox·RopeRows) 리베이스 뒤 e2e의 resident_bytes가 q3input 기록값과 같아야 한다 — 착륙 묶음의 `gate-gpu-qwen3moe-e2e`가 그 자리다. q3gates가 `BLOOMERY_GQA_MMA`를 은퇴시키면 `lever_opts`의 flash 읽기는 빠지고 `FlashKind`가 유일한 선택자가 된다.
- **gpumodel이 남긴 것(보고 `specs/wave-r2/reports/gpumodel.md` §5).** `GpuModel::body_parts`/`body`/`stage_stream`은 실패할 수 없는데 `Result`와 `what` 인자를 들고 있다 — 03의 qwen3moe 파일이 부르므로(약 150 호출 자리, S–M) 03의 q35 라운드들 뒤 기계 라운드로. `gate_deepseek41_skew.rs:1036` verdict 문구 `step_pair(...)`(다음 verdict를 건드리는 라운드에서 한 줄). `shared/ds41_dspark.rs:236` `target_ctx`의 실패 못 하는 `Result`(XS; session이 그 파일을 만지므로 session 뒤). `AnyEngine::open`의 Qwen3 팔이 모델을 다 적재한 뒤 호출자 둘(gate_e2e·generate)이 거절한다 — 적재 전에 거절하면 적재 한 번을 아낀다(S). `hybrid.rs` `Hybrid::serve_captured()`(인자 없음)는 호출자가 없다([03], XS). V4.1 `enqueue_pair`/`decode_pair`는 2행 고정이고 `Rows::enqueue_rows`가 `[a, b]`를 푼다 — layerprog R3 `rowsm`이 넓힌다.
- **modelspec이 남긴 것(보고 `specs/wave-r2/reports/modelspec.md` §5).** `crates/tokenizer/src/pretok.rs:211` `Pre::NAMES`가 `pub(crate)`라 `coverage::PRE_TOKENIZERS`가 사본을 든다 — pub으로 열고 시험으로 대조(XS). `arch/qwen3moe/body.rs:130-155` `pins()`의 hidden ≤ NORM_K·256 배수 검사가 커버리지 검사에 없다([03], S — q35body가 `LayerSpec`만 읽게 될 때 함께). `crates/serve`: Qwen3 spec이 오늘 동작대로 `tools: Some(Dsml)`로 기록되는데 틀린 값이다(S, serve 템플릿 라운드로). 설계 메모 §3·§6의 낡은 문장 둘은 이 커밋에서 날짜 주석으로 고쳤다.
- **machineaxes가 남긴 것(메모 `docs/research/machine-axes.md` §6, 처분 M1–M5).** `isarefuse`(S, 공개 전, fixup7과 함께 — 모든 bin의 `main` 첫 줄): `qdot/src/lib.rs:170-172,241`의 런타임 ISA 검사가 znver3 빌드에서 상수 참이라 폴백·거절이 죽은 코드(AVX2 없는 CPU에서 SIGILL); `ops.rs:3571`이 ISA 부족을 `UnsupportedType`으로 부른다 — ISA 변형으로. `archkey`(S, 도구, Qwen3.6 사슬 뒤): `tools/check-rustflags.sh:24`의 `znver3` 하드코딩, `tools/ptx-scan.sh:221-236`의 `blocks()` sm_86 상수(ARCH를 바꾸면 blk/SM 열이 틀림)와 `:192-194`의 "둘 다 GA102", `tools/gate.sh:24`의 둘째 `--arch sm_86` 주인, `gate_p8.rs:1030`의 82 SM 리터럴(`multiprocessor_count`로), `ptx-shapes.tsv`의 `*` 행 + arch 예외 행. XS 문서: `tools/flow/constants.tsv:8`의 `n_sm`은 "measured"가 아니라 사양이다. 보류(M): `threads/src/lib.rs:387-393`의 동일 코어 분배는 이종 코어 기계(GB10의 X925/A725)에서 가중이 필요하다.
- **levers2가 남긴 것(보고 `specs/wave-r2/reports/levers2.md` §5).** [03]으로 둘: `crates/model/tests/r8file.rs:564`의 1/4 플레이크 `R8(Busy)` — 가설은 `live.try_lock()`을 쥔 채 같은 프로세스의 CLI 시험이 `r8conv`를 spawn하면 fork–exec 사이 자식이 같은 open file description을 물어 `drop(live)` 뒤에도 잠금이 남는다는 것(해법: 잠금을 자식에서 잡기, S); `hybrid.rs:208` `fn flag`와 `ops.rs:2727` `parse_steal`이 값을 trim하는데 행은 `Kind::Flag`(trim 없음)라 문서와 동작이 다르다(XS). 도구(e1, S): `tools/recipes.py:553` `_LITERAL`이 레지스트리의 문서용 경로 리터럴을 입력으로 잡는다(`bench_v41_host.rs`·`bloomery-decode.rs`·`ds41_dspark.rs`가 각 87개 레시피) — `registry.rs`를 리터럴 스캔에서 뺀다. aa 픽스업 묶음(`fixup7`, M, 열차 3 뒤 — session·launchlog가 같은 파일을 만진다): `glue.rs:1104` `STEP_STATS`가 engram 통계 수집도 켠다(prefill 게이트는 split 줄만 찍는다, S); `body.rs:144` `OpenCfg::from_levers`가 `PREFILL=steps`에서 효과 없는 CED·GROUP을 받아들인다 — 이름으로 거절(S, 조용한 실패 부류); `body.rs:165` `BodyMeta` 공개 필드 문서(XS); `gate_deepseek41_step.rs:717,726`·`skew.rs:346,355`의 `st.ratio as usize`(XS); 위 gpumodel의 XS 셋도 같은 묶음. 받아들임(스펙대로): `at_main`이 pool을 안 만드는 바이너리에서도 THREADS·SPIN을 받는다(S, 다음 레버 라운드가 acts_on에 pool 여부를 더하면 닫힌다). 이미 맞음: `docs/gates-plan.md:98`의 `BLOOMERY_GATE_LEDGER=1`은 선이 그어져 있고 정정 문장이 뒤따른다.

### 재구성 파동 2가 남긴 것 (09-27, `levers` `64aaab8`, `records` `8fc1832`·`d2e42d3`, `refset` `30b25fc`, `toolsw2` `c2bea7b`)

- **착륙 기록.** `levers`는 호스트 전용 이동이다. 두 ptx-scan 표(generate_ds41, gate_e2e)가 행과 md5까지 베이스와 같다(라운드가 보이고 리드가 다시 스캔했다: `generate_ds41` 284줄과 `gate_e2e` 174줄이 `cmp`로 같다). 번들 바이트만 움직였다(nvlabs-ledger §11 부류: `bloomery-gpu` 2,507,392 → 2,507,363 B, `bloomery-gpu-deepseek41` 1,567,413 → 1,567,435 B). 리드 묶음 34항목이 모두 rc 0이고 wall은 1,729 s다. 예측은 1,781 s였다[유도]. 러너가 찍은 1,609 s는 기록이 없는 `stage-gpu-load-v41`에 기본값 45 s를 넣은 값이다(실제 162 s). lint는 133 그대로다. 돌린 것은 정적 검사 여덟과 ptx-spill·levers, 풀을 짓는 게이트(threads·ds41-host·hybrid·e2e·qwen3moe-e2e·gates-lib), 배치 계획(placement·qwen3moe-placement·ds41-plan), V4.1을 여는 게이트(ds41-lib·step·prefill 기본 팔과 `PREFILL_GROUP=1` 팔(P = 512만)·long·faults·skew·dspark-loop·ds41-load·chain-glue·ds41-engram·draft·ds41-serve·chat), `stage-gpu-load-v41`(계획 b)이다. 뺀 것은 넷이다. 커널만 도는 게이트는 PTX가 같다. V2-Lite CPU 게이트는 바뀐 경로가 풀을 짓는 한 곳뿐이고, 그 경로는 threads·ds41-host가 본다. prefill-q3ksplit은 `main`의 파싱만 바뀌었고 Q3K_SPLIT를 읽는 자리는 그대로다. `stage-gpu-load-v41-lock`은 같은 바이너리에 `HOST_LOCK=1`만 켠 팔이다. 잠금 경로(`gpu/hybrid.rs`)는 바뀌지 않았고, 넣으면 묶음이 30분을 넘는다[유도]. 이것은 다음 착륙 묶음에 넣는다. `CED=off` 팔은 설계상 빨강이다(게이트가 삼각형 켜짐을 고정한다). 라운드 묶음에서 그 팔의 판정 줄은 베이스와 같았다. 베이스 로그가 있는 게이트 열둘(prefill·step·e2e·hybrid·qwen3moe-e2e·placement·threads·ds41-lib·gates-lib·ds41-plan·draft·ds41-engram)은 `verdict-diff`로 모두 같고, `PREFILL_GROUP=1` 팔은 P = 512 케이스 줄이 베이스 팔의 그 줄과 같다(`group=1`, 배치 버퍼 457,177,792 B).
- **AGENTS의 레버 산문은 레지스트리로 갔다.** 116줄이 `crates/levers/src/registry.rs`를 가리키는 한 문단이 됐다. 표는 `just gate-levers`가 찍는다. 옛 산문의 원문은 행마다 인용하던 측정값과 함께 `382bde6`의 AGENTS.md 566–681행에 있다.
- **조용한 실패 둘(다음 레버 라운드, S).** 오타 난 `BLOOMERY_*` 이름(`BLOOMERY_PREFIL=steps`)이 아무 말 없이 통과한다. 레지스트리에 없는 이름을 거절하려면 러너·경로 변수(`BLOOMERY_BOX_ENV`, `BLOOMERY_REMOTE`, `BLOOMERY_DATA` 등)도 행이 있어야 한다. 은퇴 이름 거절도 `at_main`을 부르는 bin 12개에만 닿는다. gate_e2e와 V2-Lite·Qwen3 GPU bin, CPU 게이트, bloomery-decode, bench_v41_host는 `CARD_EXPERTS`·`STEP_PAIR`를 여전히 조용히 무시한다.
- **값을 삼키는 읽기(XS씩).** `model/src/ops.rs:150`(POISON)과 `:2284`(DEFER_QUANT)는 "0"이 아니면 전부 켬으로 읽는다([03] 소유라 03에 넘긴다). `model/src/profile.rs:84-86`은 쓰레기 값을 0으로, 7을 2로 바꾼다(v2fence). `gpu/src/flash_gqa.rs:108-109`, `flash.rs:250-251`, `lib.rs:264-265, 271-272`의 `Err(_) =>`는 UTF-8이 아닌 값을 기본값으로 삼킨다. `flash.rs:244`의 FLASH_MMA 거절도 그 값은 놓친다.
- **레버 도구(XS).** 값이 잘못되면 `--levers`가 표 대신 오류를 찍는다. Direct 행은 설정돼 있어도 `-`로 나온다(`set <raw> (read in place)`가 디버깅에 낫다). `check-levers`는 "목록은 줄기만 한다"를 강제하지 않는다. 베이스의 목록과 대조하면 된다.
- **은퇴 이름을 부르는 카드·도구(XS).** `docs/cards/cardtile-pp.card:2, 21`, `docs/cards/prose-cardin.card:10`(두 카드는 09-30 삭제), `tools/flow/ds41_prefill.py:1699, 2471`이 `CARD_EXPERTS`를 부른다. 그 카드를 다시 돌리면 이름으로 거절된다. `tools/ref/timing-card.sh:32`와 `depth-ds41.sh:458`은 `BLOOMERY_DRAFT`를 문자열로 비교하는 두 번째 파서다.
- **2파동 `gpumodel`으로.** `gpu/src/model.rs:61-65`의 `type Meta` 문서는 아직 "deepseek41's hyperparameters"라고 한다(이제 `BodyMeta{hp, levers}`). FLASH_SEG를 경로 인자로 옮기려면 `ChainBody::load`와 V2-Lite의 `seg_keys` 호출자(`arch/deepseek2/{dispatch,scratch}.rs`)를 함께 고쳐야 한다(v2fence와 같이).
- **3파동 `session`으로.** `BLOOMERY_DSPARK_CARD`(`gpu-gates/src/bin/shared/ds41_dspark.rs:74`)는 레지스트리 행이 없고 허용 목록에만 있다. `generate_ds41`은 계획을 두 번 짠다(`print_plan`과 `body::open`; 적재 때의 호스트 산술이다).
- **이번에 고쳤다.** `tools/recipes.py`의 `ALWAYS`와 `gate-batch.sh`의 스모크 목록에 `check-levers`를 넣었다. `verdict-diff.py`에 잡음 마스크를 더했다: 층-배치 시간 `*_lb`, `ms=`, `tok/s…=`, engram의 warm/cold 분할, just가 찍는 레시피 줄 번호. 지속 시간 마스크는 이제 `n=512 ms=`의 `512 ms`를 먹지 않는다. B 파일이 없으면 트레이스백 대신 이름 붙은 오류로 끝난다.
- **candmask가 더 본 것(XS씩).** `docs/research/v41-ops-report.md:91-93`의 "layers > 20" → 24·28·32·36(나머지는 목록을 재사용). 마스크가 착륙하면 `docs/v41-placement.md:120`의 1M 깊이 약 9 ms/토큰을 약 3.5 ms로[유도]. 후보 설정이 GGUF에 없다 → skel의 키 이름으로 변환기 PR(S, 업스트림). 후보 수 < top_k면 소비자가 −inf 행을 본다 → `with_candidates`가 이름으로 거절(R1). prompt batch의 점수 패스가 토큰마다 index key를 다 읽는다(`indexer.rs:297`; 32k 깊이 512위치 배치에 약 27.9 GB[유도]) → 청크 8토큰이 키 타일을 나누면 약 8배 준다(M, 긴 프롬프트의 배치 폭 레버). top-k 패스가 토큰당 블록 하나라 16k–32k 행에서 SM 84개 중 하나만 쓴다(`indexer.rs:597`; exllamav3의 나눠 합치기로 32k에서 스텝당 약 30–60 µs[유도], 잣대 아래라 ctx_max가 1M 쪽으로 갈 때만).
- 버림: `body.rs`의 `hp: inputs.hp.clone()`(적재 때 한 번).
- **leversreview가 찾은 것 → 라운드 `levers2`(S–M, `records` 착륙 뒤: 둘 다 바이너리의 `main`을 고친다).** 보고는 세션 밖 사본 `specs/wave-r2/reports/leversreview.md`에 있다. 맨 앞은 조용한 실패다. 바이너리 열두 개가 모든 Parsed 레버를 파싱하지만, 그 값을 쓰는 레버는 바이너리마다 다르다. 그래서 `BLOOMERY_PREFILL=steps just gate-gpu-ds41-prefill`, 스텝만 도는 바이너리의 `CED=off`, 열한 바이너리의 `DRAFT=lookup`이 아무 말 없이 무시되고, `--levers`는 그 값을 `set`으로 찍는다. CARD_EXPERTS를 거부하게 만든 실패와 같은 모양이다. 고침은 `at_main(acts_on)`이다. 바이너리가 쓰는 레버를 이름으로 대고, 목록 밖에서 설정된 레버는 이름으로 거부한다. 같은 라운드가 가져갈 것: 오타 난 `BLOOMERY_*` 이름 거부(위), `tests.rs`를 레지스트리를 도는 표 구동 시험 하나로(한 계약을 네 번 박고, 지운 식을 단언하는 `fail_first`, 산문이 사라진 뒤의 `prose_names_are_rows`), `from_env_named` → `PoolLevers`(부분 읽기가 전체 `Levers` 타입이라 다른 접근자가 패닉한다), `parse_bytes`의 `String` 오류 → 열거형(넘침 이유가 버려진다), 그룹 상한 8의 주인 셋(`registry.rs`, `GROUP_MAX`, 메시지) → 하나, `pub use registry::*`로 넓은 공개 표면, 공개 필드 문서, `card_budget` → `card_budget_bytes`, `check-levers`가 `tests/`와 `build.rs`도 훑게(42곳, 목록에 하네스 묶음 약 20줄), 이름을 인자로 받는 도우미(`ops.rs` `lever_var`, `hybrid.rs` `flag`)에 새 이름을 넘기면 통과하는 사각, 제자리 읽기 줄의 값 삼키기 모양(`.ok()`, `Err(_)` …)에 표지를 요구해 래칫. **[03]·v2fence 전환 때 정할 것:** Direct 행의 Kind는 아무도 검사하지 않는 문서다. 제자리 코드는 trim하거나 느슨하다(STEAL, ATTN_BUNDLE·HALVES, HYBRID_OVERLAP·HOST_*·CARD_DONTNEED, LAUNCH_THREAD). 전환하는 순간 오늘 먹히는 `" 1"` 같은 값이 거부되기 시작하므로, 행마다 조일지 trim을 둘지를 전환 스펙이 정한다. **흩어진 조용한 경로(XS씩, 주인별):** `attn.rs:1088, 1108`의 FLASH_SIMD·KV_PREFETCH는 `== "0"`만 봐서 `off`·`false`가 조용히 켜짐(v2fence); `bloomery-decode.rs:132-136` WEIGHTS 오타가 mapped로, `:122, :129`와 `bench_v41_host.rs:3415`의 PIN_MAIN·POPULATE가 "0" 아니면 켬(v2fence/[03]); `THREADS`가 cpu 수를 넘으면 조용히 슬롯을 나눠 씀(`threads/src/lib.rs` `cpu_for`); `attn.rs:2491-2495` ATTN_HALVES=2가 latent가 16의 배수가 아니면 조용히 1; `gate_deepseek41_chain_attn.rs:165, 181` UTF-8 아닌 MUTATE가 "변이 없음"으로 읽혀 FAIL-first 도구가 초록; UTF-8 아닌 값·빈 값을 unset으로 읽는 곳 여럿(`gguf/src/v41.rs:40-43`, `gpu-gates/src/lib.rs:107-108, 1112, 1115` 등). **그 밖:** chat은 프롬프트를 늘 스텝으로 먹인다(`generate.rs` → `GpuModel::step`; serve와 generate_ds41은 배치) → 3파동 `session`의 chat 배치 프리필(M). `serve/src/api.rs:660`의 `env!("BLOOMERY_SERVE_COMMIT")`는 레지스트리 밖 컴파일 시점 읽기. levers 착륙 기록의 "이동"에 한 줄: 잘못된 입력의 계약은 바뀌었다(이제 거부).
- **시팅 10이 남긴 것(sit10plan 보고, 2파동 `refset`이 대부분 가져감).** `tools/ref/dump-draft.sh`의 `nvidia-smi --query-compute-apps`는 카드를 지정하지 않는다. NVML은 `CUDA_VISIBLE_DEVICES`를 무시하므로, A6000의 프로세스 하나가 3090 덤프를 rc 75로 막는다(XS, `-i`). 또 이 스크립트는 3090 게이트 락의 두 번째 주인이다(`gpu-gate.sh` 밖의 raw `flock`). 그 락을 쥔 채 임대를 최대 30분 기다린다(S). `router/` 트레이스와 384개 빈도 목록 파일은 혼합 파일과 #2507 이전 ik에서 떴다. 모든 타이밍 시팅이 쓰는 목록인데, 공개 파일에서 순위를 다시 유도한 적이 없다(M, 아래 refset 절로 옮김).
- **착륙 기록 (`records` `8fc1832`·`d2e42d3`).** 호스트 전용 이동이다. 레코드 줄의 텍스트는 바이트 단위로 같고(이름을 바꾼 필드 0개), 새로 생긴 줄은 `call …`(배치 실행이면 적재 앞)과 STEP_STATS 아래의 `stat prefill front`·`stat prefill lb`뿐이다. 라운드가 보인 증명은 ptx-scan 두 표 동일, 소유 게이트 여섯(prefill·step·draft·chat·dspark-loop·serve)의 판정 줄 동일(serve는 pid·버전·포트만 다르다), gates-lib 46 통과, lint 133, 계획 검사의 FAIL-first다. 리드 묶음은 25항목 가운데 24개가 rc 0이다. 빨강 하나는 리드가 잘못 쓴 `ptx-scan` 항목이다(아래). wall은 1,999 s로 30분을 넘었다. 러너의 예측은 1,375 s[유도]였고, 30분 안이라 승인 없이 걸었다. 빠진 항은 V4.1 크레이트를 바꾼 뒤 첫 V4.1 게이트가 치르는 재빌드다(step 264 s, 중앙값 42 s). prefill·draft·serve도 중앙값보다 느렸다. 러너는 최근 다섯 행의 중앙값만 쓰므로 크레이트 재빌드를 모른다(도구 항목, 아래). lint는 133 그대로다. 베이스 로그(`d02d4e6`의 levers 묶음과 시팅 10 확인 묶음)가 있는 스물하나 가운데 열여덟은 판정 줄이 같다. 다른 셋은 모두 설명된다. gates-lib는 새 레코드 시험 다섯이 늘었다(41 → 46 통과). check-recipes의 카드 시험 203 → 206은 시팅 10이 넣은 카드 셋이다. ptx-spill은 `generate_ds41`의 번들 바이트만 4,095,648 → 4,095,632 B(−16 B)로 움직였다(행과 md5 동일, nvlabs-ledger §11 부류). 두 ptx-scan 표는 `d02d4e6` 베이스와 행·md5까지 같다(`generate_ds41` 284줄, `gate_e2e` 174줄). 뺀 것은 셋이다. `stage-gpu-load-v41`은 적재 경로 파일(`placement.rs`, `placement/`, `gpu/src/{hybrid,weights}.rs`, `gate_load_v41.rs`)이 `64aaab8` 이후 그대로이고 그때 녹색이었다. STEP_STATS `gen-ds41`에 `--counts`를 무는 확인은 라운드가 P 128·512·4096에서 `counts: equal`을 보였고, 그 뒤 prefill 경로 파일이 바뀌지 않았다(이 확인은 `toolsw2`가 게이트로 만든다). prefill-q3ksplit은 베이스 로그가 없고, 이 팔은 결정 4(09-27 확정)로 지운다. levers 착륙에서 넘어온 `stage-gpu-load-v41-lock`은 이번 묶음에 넣었다: 171 s, rc 0. 계획 (b)의 호스트 세트 190,634,930,176 B를 8샤드에 걸쳐 4.3 s에 mlock했고, VmLck가 그 값과 같아 PASS다.
- **리드 실수 하나(묶음 안, 해 없음).** 묶음 항목을 `ptx-scan:generate_ds41 gpu,deepseek41`로 썼다. 레시피는 피처를 `--features` 옵션으로만 받으므로 둘째 단어가 엔트리 필터로 갔다. cargo는 `generate_ds41`을 `--features gpu`로 지어(더미 main, `.oxart` 없음) 트랙의 바이너리를 덮었고, 스캔은 `section=none`으로 rc 1이었다. 레인 A의 다음 사용자(draft·dspark-loop)는 실행 전에 `--features deepseek41`로 다시 짓는데, cargo는 신선한 유닛도 산출물을 다시 링크하므로 더미를 돈 게이트는 없다. 스캔은 옵션 형태로 다시 돌렸다. 09-25에 이어 두 번째이고 wave 2 공통 계약이 라운드에 경고하던 바로 그 형태다. 부류 봉쇄는 `toolsw2` T9다(피처가 필요한 bin에 `required-features`를 달아 cargo가 짓기 전에 거절하게 한다). 닫음(`c2bea7b`).
- **흐름 모형의 카운트가 한 칸 뒤처져 있었다(`d2e42d3`, 고침).** `eb3e08a`(prefillgroup) 이후 엔진은 카드 타이밍이 켜지면 층-배치마다 표지 넷(셰도의 시작과 끝 포함)을 기록했는데, 모형은 예전 셋을 셌다. `--counts`를 처음 돌리자 드러났다. 백테스트의 PG 행이 마지막 자리에서 움직였다(PG.g2.pp +1.67 → +1.66, PG.g2.wait +6.92 → +6.90). B1·CT 행은 그대로다.
- **records가 남긴 것(보고는 세션 밖 사본 `specs/wave-r2/reports/records.md` 4·5절).**
  - **`levers2`로(XS).** `crates/gpu-gates/src/record.rs`의 `at_main`이 바이너리의 kind 목록을 등록하고 `Record::line`이 소속을 검사하면, "스키마에 없는 kind를 찍는다"는 부류가 닫힌다(약 15줄). 지금은 정적 스캔으로 네 바이너리의 kind와 목록이 양방향으로 같음만 확인했다. levers2가 같은 `main` 첫 줄을 고친다.
  - **3파동 `opslib`로(S–M).** 호출 쪽이 callee의 런치 수를 옆에 적어 센다(`prefill.rs`의 `Tally` 자리 다섯: front·route·engram·shadow·post). `Entries`를 `FfnPiece::enqueue_batch_route/shadow/join`, `FfnBatch::enqueue_download/upload`, `Glue::enqueue_batch_embed/engram`, `AttnChain::enqueue_step_of`까지 넘기면 셈의 주인이 enqueue 자리 하나가 된다(M). `prefill.rs`의 `reads_q8`·`shadow_entries`는 층-배치마다 가중치 이름 String을 만들어 찾는다. open 때 층별 상수로 정할 수 있다(S). 링 규칙 `ctx_max.min(hp.window)`이 `body.rs`의 `load_layer_kv`와 `prefill.rs`의 `BodyLevers::call_plan`(이번에 생김) 두 곳에 있다. 함수 하나로 모은다(XS). 어긋나면 `check_plan`이 이름으로 멈추므로 조용한 실패는 아니다. `body.rs`의 `pub use prefill::{…}`에 `CallPlan`·`PromptCounts`·`LbCount`·`FrontCount`가 없어서, 바이너리가 자체 view(`CallView`)를 만들었다(S).
  - **다음 삭제 묶음으로(XS).** `body/ced.rs`의 `Need::describe`는 부르는 곳이 없다.
  - **[03]으로.** `crates/model/src/moe.rs`가 `load host_tier`를 `eprintln`으로 찍는다. `record.rs` 밖에서 찍히는 유일한 줄이라, `records.py check`가 모든 V4.1 로그에서 rc 1이다. 기록 sink를 받거나 값을 돌려주게 한다(S). Qwen3 쪽 레코드 전환도 남았다: `generate_qwen3moe`의 출력 13곳, `depth-qwen3moe.sh`의 컷 약 5개, `q3pp.py`의 정규식 2개, `nsys-gpu.sh`의 qwen 분기다. 이번 Rust 작업의 절반 크기다(M, 계획과 카운터는 없음).
  - 버림(기록만): `--plan`에는 층-배치별 런치 목록이 없다. 런치 수는 적재된 가중치(양자화 형식이 join 여부와 토큰별·청크별 런치를 가르고, 카드 스택이 셰도 블록을 가른다)가 정하는데, `--plan`은 적재 전에 끝나도록 설계했다. 그 몫은 카운터 레코드와 `--counts`가 한다. prefill 게이트의 P = 512·128 route 평균(506.5·143.6)이 generate_ds41의 값(506.4·143.5)과 다른 원인은 호출 모양 차이로 좁혔고, 확인하지는 않았다(둘 다 베이스와 같다).
- **묶음 예측에 재빌드 항이 없다(도구, S).** `tools/gate-batch.sh`의 예측은 항목마다 최근 다섯 행의 중앙값이라, 크레이트를 바꾼 뒤 그 크레이트의 첫 게이트가 치르는 재빌드를 모른다. records 묶음이 이것으로 1,375 s[유도] 예측에 1,999 s가 걸렸다. `just affected`가 이미 박스의 bin별 dep-info 나이를 읽으므로, 바뀐 크레이트에 닿는 bin의 첫 항목에 그 bin의 빌드 시간(원장 행에서)을 더하면 된다.
- **혼합 파일 삭제(결정 8, refset 착륙 뒤 — `30b25fc`로 착륙, 핀 넷은 `del2` `e28c7e2`의 D4가 뺐다; 남은 것은 파일 삭제와 del2가 남긴 박스 데이터 21개, 조용한 창에 리드가).** 03이 알려 준 대로 파일만 지우면 빨강이 되는 핀이 aa 쪽에 넷 있다: `crates/model/tests/placement.rs`의 `MIXED: FilePins`(gate-placement), `crates/gguf/src/v41.rs`의 `MIXED`와 그 단위 시험(`set_suffix_of(MIXED)`), `gguf-inventory.rs`, `tools/ref/models/deepseek41.sh`의 `V41_MIXED`. 삭제 라운드가 이것을 날짜 붙인 커버리지 사유와 함께 빼서 착륙시킨 다음에 파일을 지운다(혼합 파일 476,991,454,912 B, 혼합 노드 덤프 8,265,740,084 B, ikppl 혼합 7,401,300,256 B, 옮겨 둔 `ikppl/mixed/`·`greedy-ds41/mixed/`·`ref-draft/code64_n32_w3-mixed/`). 박스 매니페스트가 `$BLOOMERY_DATA` 전체를 해시하므로 원장의 녹색 키가 전부 움직인다. 라우터 트레이스(`router/{code,prose,korean,threads,oracle}`)와 384·64개 빈도 목록 파일은 혼합 파일에서 떴다(09-23). 목록은 남으니 그것을 쓰는 카드는 그대로 돌지만, 공개 파일의 라우팅으로 다시 뜨려면 트레이스를 새로 돌려야 한다(V4.1 카드 경로 항목). rig-log 09-23의 트레이스·목록 출처 줄에 혼합 파일임을 적는다.
- **착륙 기록 (`refset` `30b25fc`).** 참조 세트의 판독기가 하나가 됐다. 새 크레이트 `crates/refset`(호스트 전용, gguf와 thiserror에만 의존)이 ik 노드 덤프(gpu-gates `lib.rs`에서 옮김), DSpark 드래프트 세트(게이트 넷의 사본 대신), greedy, KLD, 비전 세트를 열 이름으로 읽는다. 세트는 모두 계열 표(`src/arch/{deepseek41,deepseek41v}`)의 검사를 거쳐 열린다. 첫 샤드의 전체 경로가 트리가 돌리는 파일과 문자열로 같아야 하고, 계열의 ik 빌드·아키텍처여야 하며, 완결 표지가 있어야 한다. 아니면 `Stale`·`Foreign`·`Unfinished`로 이름을 대고 거절한다. Python 쪽은 `tools/bloomery/manifest.py` 하나다. 생성기 셋도 고쳤다. `ik-greedy.sh`·`ik-ppl.sh`는 다 쓴 파일만 이름을 바꿔 내놓고, `dump-draft.sh`의 교체 가드는 basename 대신 전체 경로를 비교한다. 라운드가 보인 증명: 두 ptx-scan 표가 베이스(`d02d4e6`)와 행·md5까지 같다. 판정 줄은 21개 게이트가 같고 14개는 다른데, 다른 곳마다 이유가 있다(옮긴 시험 수, 배치 레인, 3090/A6000 배정, 프로파일 시간). 제자리 세트 13개는 PASS다. 혼합 파일 사본 13개(ik 7, dsref 1, greedy 3, kld 2)는 경로로 읽혀 전부 이름 붙은 `Stale`이 됐다. 베이스의 KLD 게이트는 혼합 로그 옆에서 이름 없는 PPL 대역 빨강(Δln −0.1642, 대역 ±2.581e-4)이었는데, 이제 파일을 대고 거절한다. 예측이 빗나간 항은 하나다. `check-arch` ④가 공유 파일의 아키텍처 모듈 경로 11줄로 빨강이었고, 라운드는 검사를 고치지 않고 계열을 `src/arch/` 아래로 옮겨 닫았다. 리드 착륙: `e5cc69a` 위로 리베이스했다. 디바이스 크레이트 파일은 main과 한 줄도 다르지 않다. 두 ptx-scan 표는 `e5cc69a`의 표와 행·md5 블록까지 같다(`generate_ds41` 283줄, `gate_e2e` 173줄). 다른 곳은 머리줄의 `jit-card` 하나다. 이번 JIT는 A6000, 베이스는 3090에서 돌았다(둘 다 sm_86). 리드 묶음은 64항목이다. 라운드가 돌린 판독기 소비 게이트에 더해, 판독기를 부르는 bin인데 라운드가 뺀 17개(V2-Lite p0b·p4·p5·p6·p8·p8b, block·head·moe, qwen3moe e2e·experts, ds41 comp·engram·hc·index·rope·woa)를 넣었다. 판독기 호출을 grep해서 골랐다. 결과는 `DONE total=64 red=0 wall=757s lint_warnings=133`이다(예측 580 s[유도], 재빌드 항 없음). gates-lib는 42개 통과다(records 뒤 46개에서 refset으로 옮긴 5개를 빼고 묶는 시험 1개를 더했다). 뺀 것: `gate-gpu-ds41-{prefill,chat,serve,draft,dspark-loop,faults,lib}`와 `gate-gpu-e2e`는 판독기를 부르지 않는다(bin grep rc 1). faults는 long bin의 `--faults` 모드이고, 바뀐 줄은 `--free` 안에 있다. `run-ds41-ppl`(상한 1,680 s)은 같은 `refset::kld::check` 호출을 `gate-ds41-kld`가 제자리 세트와 혼합 사본 양쪽에서 이미 보였다. 리드가 고친 것 셋. DSpark 게이트 셋(`gate_dspark_{kv,experts,graph}.rs`)의 제자리 `BLOOMERY_DSPARK_MODEL` 읽기를 `refset::arch::deepseek41::dspark_model()` 하나로 모았다. 그래서 허용 목록은 라운드의 +1 대신 한 줄 줄었다(48 → 47줄, 읽기 −2). 목록에서 round가 `refset`이던 네 줄(`REF_CUDA`·`REF_SET`, `KLD_FILE`, `REF_CPU_SET`, `VISION_SET`)은 이 라운드가 바꿀 몫이 아니었으므로 `gatestoml`로 고쳐 적었다. AGENTS에는 Commands 두 줄, Layout 두 줄, 규약 "참조 세트는 판독기 하나"를 넣었다.
- **refset이 남긴 것(보고는 세션 밖 사본 `specs/wave-r2/reports/refset.md` 4·5절).**
  - **생성기의 새 경로는 아직 돈 적이 없다(XS, 다음 재취득 때).** `ik-greedy.sh`의 `.partial`, `ik-ppl.sh`의 `.log.part`는 `bash -n`과 shellcheck만 통과했다. 임대와 카드를 쓰고 `/root/bloomery-data`에 쓰는 실행이라, 다음 재취득(시팅)에서 처음 돈다. 그 시팅의 카드에 "완성 파일만 나타나는지"를 확인 항목으로 적는다. `ik-ppl.sh`는 `.kld.part`와 `.log.part`를 두 단계로 바꾸므로, 그 사이에 읽는 쪽은 새 베이스 옆의 옛 로그를 본다(임대 아래에서는 무해, XS). `ik-ppl.sh:266`의 `<tag>.out`은 실행 중에 덮어쓴다(게이트는 안 읽음, XS).
  - **도구로(XS–S).** `tools/ref/dump.sh:221`의 `model_of`도 basename을 비교한다. 지금은 `_plain` 접미가 막아 줄 뿐이다(XS). `dump-draft.sh:81`은 게이트 락에 raw `flock -w 1800 8`을 건다. `gpu-gate.sh` 밖의 둘째 주인이고, 락을 쥔 채 임대를 기다린다(S). `dump-draft.sh:33,35`와 `build-dump-draft.sh:25`의 `BASE_SHA=db517b69`·`DRAFT_MODEL`은 계열의 `IK_BUILD`, 프로필의 `DSPARK_MODEL`과 겹친다(S, `gatestoml`). `check-int-twins.py`의 기본 대상 `$BLOOMERY_DATA/ref`는 트윈이 생기기 전의 세트라 늘 빨강이다(52건, 베이스도 같음, XS).
  - **라우터 트레이스와 빈도 목록의 출처(M, V4.1 카드 경로).** `router/*` 트레이스는 혼합 파일과 ik `c10fbbcc`에서 떴다(트레이스 `MANIFEST.tsv`의 `# model` 줄). 모든 prose 타이밍이 켜는 384개 빈도 목록 파일도 그 횟수에서 배웠다. 목록 머리는 샤드 이름만 적어 두 파일을 가르지 못한다. `router-coverage.py:253`과 목록 작성기의 48행은 basename을 비교할 뿐이고 출처 검사가 없다. 라우터 계열을 refset에 두고, 공개 파일에서 트레이스를 다시 떠 목록을 다시 배운다(rig-log 09-23 두 절에 출처를 덧붙였다, `779b3e5`).
  - **refset 후속(S, 한 라운드로 묶는다).** KLD 판정이 결과 줄의 `kld_sha256=`(`ik-ppl.sh:328`)을 보지 않아, 크기가 같은 다른 베이스가 통과한다(XS). 신원 핀에 크기(또는 헤더 digest)를 더하면 같은 경로에서 다시 양자화한 파일을 잡는다(S). `refset-check`의 FAIL 줄에 계열의 `recipe`와 `consumers`를 찍으면 디버깅이 한 줄로 끝난다(XS). deepseek2·qwen3moe에도 노드 덤프 계열을 두면 `oracle/mod.rs`의 두 규칙(`open`은 arch 줄 없는 세트를 받고 `open_named`는 거절)이 하나가 된다(S). `Family::consumers`는 justfile이 이미 아는 사실의 둘째 주인이다. `recipes.py check`가 각 이름이 레시피인지 보게 하거나 필드를 뺀다(XS, 리드가 본 것). `crates/model/tests/ds41_host.rs:2`의 문서 주석에 `# build db517b69`가 남았다(핀 사본, XS). `data_dir()`는 UTF-8이 아닌 `BLOOMERY_DATA`를 기본 경로로 삼킨다(값을 삼키는 읽기 항목에 더한다).
  - **[03]으로(S).** `gate_qwen3moe_e2e.rs:1449`의 Qwen3 KLD 판독기에는 계열이 없다(n_vocab만 본다). `arch/qwen3moe`에 KLD 계열을 둔다.
  - **3파동 `session`으로(S).** 프롬프트 행 판독기가 셋이다(`prompts.rs:72 read_prompts`, `gate_deepseek41_dsloop.rs:105`, `generate_ds41.rs:345`). 셋 다 `prompt<P>.tsv`의 모델 줄(이제 전체 경로)을 읽지 않는다.
  - **`gatestoml`로(XS).** 남은 제자리 `BLOOMERY_DSPARK_MODEL` 읽기(`gate_dspark_hc.rs`, `gate_dspark_read.rs`, `shared/ds41_dspark.rs`, `v41fixture.rs`)도 `dspark_model()` 하나를 부를 수 있다(`v41fixture.rs`는 model 크레이트라 dev 의존만 있어 제외).
- **착륙 기록 (`toolsw2` `c2bea7b`).** 도구의 조용한 실패 아홉을 닫았다. 엔진 파일은 하나도 바뀌지 않았다. T1: `recipes.py`는 `#[cfg(test)]` 아래 모듈과 그 안의 literal·include를 자기 target의 시험 빌드에만 넣는다. 그래서 `tools/levers-direct.txt` 한 줄 편집이 고르는 게이트가 88개에서 1개(gate-levers)로, 스키마 jsonl 편집은 61개에서 3개로 줄었다. 레시피 130개의 closure가 파일을 잃기만 했다. T2: `BLOOMERY_BOX_READONLY=1`은 동기화도 mkdir도 하지 않는다. 원격 디렉터리가 없으면 66이다. 시팅 옆에서 읽기만 해도 커밋 안 한 편집이 실행 중인 스크립트 밑의 파일을 바꾸던 길이 닫혔다. `just box-gc`는 스크립트를 stdin으로 보낸다. T3: C++ 쓰기 가드 셋(`dump_ref`·`dump_draft`의 `BLOOMERY_REF_WRITE`, `router_trace`의 `BLOOMERY_ROUTER_WRITE`)은 값을 읽는다. 정확히 `1`이면 쓰고, 없거나 `0`이면 3, 그 밖은 이름을 대고 64다. 전에는 `0`이나 `yes`도 오라클 세트를 덮어쓸 수 있었다. T4: 러너 셋의 `BLOOMERY_GATE_BOUND`는 파서 하나(`tools/gate-bound.sh`)가 읽는다. 전에는 `gate.sh`가 `0`·`00`·빈 값을 "상한 없음"으로 받았다. T5: 새 게이트 `gate-gpu-ds41-flowcounts`가 흐름 모형의 큐 항목 수를 엔진의 카운터에 문다(P 512, G 기본과 G 1). FAIL-first는 `d2e42d3` 앞의 표지 셋 모형(shadow +1 × 40, `counts: DIFFER`)이다. G 1 팔은 P 512에서 배치가 하나라 순서의 증거는 아니고, `call plan group=1` 대응과 레버 파싱만 고정한다. T6: `ds41pp.py`는 B1 뒤의 트레이스를 `call lb`의 sub-block으로 자른다. 박스에 B1 뒤 트레이스가 없어 증거는 코드에서 옮긴 합성 트레이스뿐이다. 실제 트레이스 하나가 첫 확인이다. G ≥ 2 교차는 이름을 대고 거절한다. T7: `nsys-ds41.sh --analyze`가 `--plan`을 넘긴다. T8: 흐름 모형의 죽은 인용을 고쳤다. T9: 피처가 필요한 gpu-gates bin 58개에 `required-features`를 달았다. 피처 없이 지으면 cargo가 거절하므로, 스캔이 트랙의 바이너리를 더미 main으로 덮던 부류(09-25, 09-27)가 닫혔다. 리드가 더한 것: `check-recipes`가 파이썬 도구 여덟의 자체 시험을 돈다(맥 약 2.3 s). 전에는 어떤 레시피도 부르지 않던 시험이다. 자체 시험을 가진 도구가 목록에 없으면 빨강이다. `gate-*` 레시피가 바이너리를 `cargo run`으로 돌리면 빨강이다(상한과 러너 종료 코드가 없다). 그 첫 대상 `gate-gpu-block`은 `host-gate.sh`로 감쌌다. `box.sh`의 mkdir ssh에 `-n`을 붙였다. FAIL-first는 둘 다 봤다. main의 justfile에서 `cargo run` 규칙이 `gate-gpu-block`을 잡고, 목록 밖 도구와 실패하는 자체 시험이 각각 이름으로 빨강이다. AGENTS에 여섯 문장(READONLY는 동기화하지 않음, bound 파서, `required-features` 규약, cfg(test) closure, check-recipes의 두 규칙과 자체 시험), `docs/oracle.md`에 가드 값 규칙을 넣었다. 리드 묶음: `DONE total=23 red=0 wall=616s lint_warnings=133`(예측 227 s[유도]; Cargo.toml이 바뀌어 gpu-gates bin을 다시 지은 시간이 빠졌다 — 재빌드 항 도구 항목과 같은 부류). ptx-scan 두 표는 main과 행·md5 블록까지 같다(머리줄의 JIT 카드만 다르다). 착륙하면 `box.sh`가 BOX_GLOBALS라 원장의 녹색 키가 전부 한 번 움직인다(회귀 아님).
- **toolsw2가 남긴 것(보고는 세션 밖 사본 `specs/wave-r2/reports/toolsw2.md` 4·5절).**
  - **도구로(XS–S, 다음 도구 라운드).** flowcounts가 자기 입력(`tools/bloomery/records.py`, `schema/generate_ds41.jsonl`, `tools/flow/plans/*.rec`)의 변경에 선택되지 않는다. 스크립트 walk(`recipes.py` `script_closure`)가 파이썬 import와 데이터 경로를 따라가지 않는다(XS–S). `recipes.py`의 `_MOD`는 한 줄짜리 `#[cfg(test)] mod x;`와 `#[path=…] mod x;`를 놓친다(S). `card-tests/run.sh`에 READONLY가 동기화하지 않는지와 rc 66을 보는 시험이 없다(XS). READONLY도 맥의 `BLOOMERY_GIT_COMMIT`을 export하는데, 원격 트리는 동기화되지 않았으니 트리와 어긋날 수 있다(`box.sh:174-177`, XS). C++ 쓰기 가드가 세 파일에 같은 모양으로 있다(공유 헤더 후보, XS). flowcounts가 실패하면 박스의 `target/flowcounts-gate/`에만 로그가 남는다. 레시피가 실패 때 `--counts` 출력 끝을 찍게 한다(XS, 리드가 본 것).
  - **`levers2`로(XS).** `crates/levers/src/registry.rs`의 `BLOOMERY_GATE_BOUND` 행: `Kind::Count`의 `u64::from_str`는 `007`·`+5`를 받지만 러너는 이제 거절한다. `Site::Runner{file:"tools/gate.sh"}`는 러너 셋 중 하나만 가리키고, 이 literal 때문에 `tools/gate.sh`가 levers를 링크하는 모든 bin의 closure에 들어간다(`why tools/gate.sh` 95개).
  - **다음 삭제 묶음으로(S).** gpu-gates `src/bin`의 `cfg(not(feature…))` 더미 `main` 58개는 `required-features` 뒤로 죽은 코드다(예: `gate_q4k_sel.rs:46`).
  - **4파동 `gatesproc`로(M).** `generate_ds41`가 한 적재에서 두 G 값을 돌리면 flowcounts가 117 s에서 약 70 s로 준다[유도]. G는 적재 때 크기(`group_sets`)라 엔진 변경이 든다.
  - **다음 덤프 시팅의 운영 메모(XS).** `dump.sh`는 `just build-ref-dump`(소스 sha 기록)가 먼저 필요하다. 설치된 `dump_draft`는 다시 링크하기 전까지 옛 가드를 쓴다. `router_trace`는 실행마다 새로 짓는다.
  - **확인만 남은 것.** T6의 인코딩은 실제 B1 뒤 트레이스(nsys P 512 한 번)로 처음 확인된다. 다음 V4.1 nsys 시팅의 카드에 넣는다. P 4096의 G ≥ 2 교차는 아직 자르지 못하고 거절만 한다(`ds41pp.py:301`).
- **착륙 기록 (`del2` `e28c7e2`).** 사용자 결정 1·4·8(09-27)을 코드로 옮겼다. D1은 stage 0 크레이트 셋(q3k-gemv, q3k-cpu, gpu-spike)과 그 러너·하네스 여섯, 레시피 여섯을 지웠다. gpu-spike의 검사 다섯 가운데 둘(eager = replay, 캡처 몸체가 실패하거나 패닉해도 스트림을 다시 캡처할 수 있음)은 `crates/gpu`의 hw 시험으로 옮겨 gate-gpu-lib가 돈다. y_ref 대조는 gate-gpu-p1의 Q4_K 사례가 이미 잡는다. cooperative `two_phase`는 엔진에 cooperative 런치가 없어 커널과 함께 은퇴했다. 나머지 둘은 판정 없이 찍기만 하던 수치다. D2는 split-K Q3_K gemv(커널 셋과 규칙)와 `BLOOMERY_Q3K_SPLIT`·`_ITERS`를 지웠다. 기본 폭이 1이었으므로 남은 `enqueue_gemv_q3k`·`_groups`는 base의 분할 없는 가지와 런치 인자까지 같다. D3는 launch 스레드(`model/launcher.rs`, `libc` 의존)와 `BLOOMERY_LAUNCH_THREAD`를 지웠다. `replay_graph`는 base launcher의 `None` 가지에서 카운터 둘을 뺀 것이다. 기록에서는 load의 두 필드와 STEP_STATS의 네 필드(`go_early_first`, `launch_us`, `first_serve_lag_us`, `launch_wake_us`)와 그 평균이 빠졌다. 읽던 도구는 없다. 세 이름은 등록부의 Retired 행이라 `main`에서 거절된다. D4는 혼합 파일의 핀과 분기를 지웠다. placement 시험의 핀과 절(`file_pins()`는 핀이 없는 파일에 이름을 대고 패닉), `v41::MIXED`, inventory의 참조 파일 열, oracle 시험의 분기, 프로필의 `V41_MIXED`와 산문, gate-1-1의 빈 접미 분기다. lint는 133에서 48로 줄었고(예측 48[유도]), `undocumented_unsafe_blocks`는 58에서 0이 됐다. 라운드의 증명(`d9b6227` 위): ptx-scan 두 표가 base에서 정확히 넷(`q3k_gemv_split{,_groups,_mcol}`, `two_phase`, 8줄)을 뺀 것과 같고, gate-ptx-spill은 tsv 8행을 빼기 전 그 넷에서 빨강, 뺀 뒤 녹색이다. 옮긴 캡처 시험의 FAIL-first는 변이 셋(아무것도 안 하는 launch, Err 가지에서 EndCapture 건너뜀, 패닉 가지에서 건너뜀)이 각각 3·1·1 빨강이었다. 판정 줄은 gates-lib, placement, 1-1, mcol, ds41-step·prefill·draft·chat·serve·dspark-loop가 base와 같고, e2e는 카드 줄만, gpu-lib는 시험 둘이 바뀌었다(15 = 15). 리드 fixup: AGENTS의 stage 0 줄들(장치 크레이트·Mac·측정 러너 문장, Commands 넷, Layout 둘, lint 기준선 48과 unsafe 0, MUL-11 문장), CONTRIBUTING과 docs/BUILD의 러너·크레이트 이름, justfile 주석 둘(gate-gpu-lib의 hw 시험이 하는 일, p-게이트 위의 카드별 락). 리드 묶음(`b437046` 위로 리베이스): DONE total=33 red=0 skipped=0 wall=6426s laneA=6335s laneB=549s laneX=91s lint_warnings=48. ptx-scan은 main의 표에서 그 넷을 뺀 것과 main `e039209`의 표(03의 oxpin 증명)에서 그 넷을 뺀 것과 같다 — 표 4행·md5 4행씩(282 → 274, 172 → 164줄), 나머지 행·md5 전부 동일.
- **del2가 남긴 것(보고는 세션 밖 사본 `specs/wave-r2/reports/del2.md` 4·5절).**
  - **코드 모양으로(S–M).** `crates/gpu/src/cores.rs:975–1150`의 `*_span`이 받는 `it0..it1`은 split 커널만 쓰던 인자이고, 이제 늘 `0..iters`다. 접으면 md5가 움직이므로 ptx-canon과 비트 게이트가 있는 라운드에서 한다.
  - **도구로(XS–S).** `tools/gate-batch.sh:130`은 지운 `launcher.rs:278`을 인용하고, `:256`의 `TIMED` 정규식은 지운 `measure|cpu-measure`를 이름으로 잡는다. `tools/ref/lease.sh:36`, `:285–296`의 `stage0-*` 증인 필드는 부르는 러너가 없다(시험은 `card-tests/run.sh:494–498`). 프로필은 공개 파일이 아닌 V4.1 파일에서 `IK_NCMOE`·`LCPP_NCMOE`와 그 플래그를 두지 않는다. 그러면 `set -u` 러너가 `IK_GPU_FLAGS: unbound variable`(rc 127, `depth-ds41.sh:142`, `ik-draft.sh:75`)로 멈춘다. 사용처에서 `${IK_GPU_FLAGS:?…}`처럼 이유를 대고 거절하게 한다(XS).
  - **주석(S, 도구·코드 모양 라운드가 나눠 받는다).** 지운 파일을 가리키는 주석이 남아 있다: `tools/ref/cards.sh:8`, `tools/box.sh:7`, `tools/ref/build-qdot-ref.sh:13`, `tools/ref/dequant_ref.cpp:185`, `tools/ref/q4k_x4_ref.cpp:9`, `crates/gguf/src/quant.rs:4`·`:441–443`, `crates/threads/src/lib.rs:11–14`·`:534`, `crates/model/src/bin/bloomery-decode.rs:7`, `crates/model/src/ops.rs:2`([03]), `crates/gguf/RESULTS.md:81–100`.
  - **박스 데이터(혼합 파일 삭제와 같은 창).** 이제 아무도 읽지 않는 `/root/bloomery-data` 파일 21개(`attn.q4k`, `gate.q3k`, `big.q3k`, `output.q6k`, `x_m{1,8}.f32`, `y_ref_*.f32` 12개, 최상위 `q3k_ref`, `bin/q3k_ref`, `bin/q3k_cpu_ref`; 합 654,450,416 B)를 지운다. 지우기 전에 트리 grep으로 읽는 곳이 없음을 다시 본다.
- **착륙 기록 (`lockfix` `b437046`, 리드 fixup).** 두 카드 적재가 A6000 게이트 락 없이 돌던 결함을 닫았다. 결함은 이랬다. `stage-gpu-load-v41`·`-lock`은 box.sh의 `BLOOMERY_CARD=both` 아래에서 gpu-gate.sh를 기본 카드로 불렀고, 그래서 두 카드 적재가 3090 락 하나만 쥐었다. 다른 트랙의 `any` 게이트는 A6000이 비어 보이면 거기에 올라갔다. r8host의 check 2 빨강이 이것이었고, 09-27 03의 묶음 2에서는 `gate-gpu-e2e`가 `DriverError(2, "out of memory")`로 끝났다. 그때 r8land의 stage 적재가 A6000을 31.7 GB 쥐고 있었다. 고친 것은 셋이다. ① box.sh가 고른 카드를 박스에 `BLOOMERY_BOX_CARD`로 넘기고, gpu-gate.sh는 그 카드의 락을 잡는다. `both`면 3090 락을 먼저 잡고, 쥔 채로 A6000 락을 기다린다. 다른 실행은 락을 하나만 쥐므로 이 순서로는 교착이 없다. `BLOOMERY_GATE_CARD`가 다른 카드를 가리키거나 한 카드만 보이는데 `both`면 락을 열기 전에 64로 거절한다. stage 레시피는 고치지 않았다. ② 첫 설계는 "둘 다 비었을 때만 잡는" 5초 폴링이었는데, 다른 트랙 게이트가 도는 동안 한 번은 215 s, 다음에는 5분 넘게 굶었다. 그래서 막혀 기다리는 순서 대기로 바꿨다. ③ `/root` 락 파일을 못 여는 셸(root가 아니거나 박스가 아님)은 30분 동안 "경쟁"으로 돌다가 75로 끝났는데, 이제 이름을 대고 69로 바로 끝난다. FAIL-first는 박스의 실제 락으로 했다. 두 카드 잡이 25초 쥐는 동안 `any` 탐침을 넣었다. main에서는 탐침이 A6000에서 1초 만에 돌았고(1790461083.38, 쥐는 구간 ~1082.0–1107.0), 고친 트리에서는 쥐는 구간(1543.1–1568.1)이 끝난 뒤에 돌았다(1594.8. 끝난 뒤의 26초는 멈춘 첫 시도의 폴러가 그 틈에 두 락을 25초 잡은 몫이다). Mac 스텁 시험 일곱(거절 여섯, 락 파일 열기 하나)은 card-tests에 있어 check-recipes가 돈다(219/0). 리드 묶음은 `DONE total=6 red=1 wall=292s`였고 빨강은 이 변경 자신의 것이었다. gate-batch.sh에 새로 쓴 이유 문자열 "`…; gpu-gate.sh takes its gate lock`"을 걷기 도구가 명령 위치의 호출로 읽어 check-recipes와 smoke를 3090 고정으로 분류했다. 문구를 바꾸고, 걷기 도구가 gate-batch.sh 자기 텍스트를 읽지 않게 했다(`RUNNER_SELF`, FAIL-first 확인). check-recipes를 다시 돌려 ok였다. stage-gpu-load-v41은 레시피 수정 없이 "on both cards, both gate locks (asked both)"로 녹색 161 s였다.
- **lockfix가 남긴 것.**
  - **`levers2`로(XS, 착륙 때 리드가 확인).** 새 이름 `BLOOMERY_BOX_CARD`는 box.sh가 모든 박스 명령에 넘긴다. levers2의 L2(모르는 `BLOOMERY_*` 거절)가 착륙하려면 등록부에 이 이름의 비레버 행이 있어야 한다. 없으면 L2를 받는 바이너리가 전부 거절로 빨강이 된다. levers2의 상설 check-levers 규칙이 리베이스 때 이것을 잡아야 한다.
  - **도구로(XS–S).** 묶음 도중 트리 편집. 리드가 lockfix 묶음이 도는 워크트리에서 gate-batch.sh를 고쳤다가 되돌렸다. 본체가 차선들을 `for … wait` 복합 명령 안에서 기다리는 중이라 새 바이트를 읽지 않았지만, bash는 스크립트를 조금씩 읽고 뒤 항목은 동기화 시점의 트리를 시험한다. 묶음이 시작할 때 트리 상태(HEAD + `git status --porcelain`의 해시)를 적어 두고, 항목마다와 DONE 앞에서 비교해 바뀌었으면 결과를 무효로 이름 붙여 끝내게 한다. 러너 자신은 시작할 때 임시 사본으로 exec한다.
  - **도구로(XS).** 걷기 도구의 호출 패턴은 명령 위치(`;` 뒤)에 오는 문자열도 호출로 읽는다. 자기 파일은 이제 건너뛰지만, 다른 스크립트의 파이썬 문자열이나 heredoc에 같은 모양이 들어가면 같은 오분류가 난다. `MESSAGE`가 echo·printf만 거른다.
  - **그대로 둔 것.** 명시한 `a6000`(차선 B)이 타이밍 임대를 보지 않는 항목(`gpu-gate.sh`, 위 「게이트 시간 계획」 줄)은 이번에 손대지 않았다. `dump-draft.sh`·`dump-vision.sh`가 임대를 쥔 채 gpu-gate.sh를 부르는지부터 읽어야 한다. 부른다면 임대 검사는 교착이 된다.
- **`sessiondesign` 보고(09-27 아침, 설계, 박스 없음, 메모 `docs/research/session-design.md`).** 3파동 `session`의 설계다. 드라이버 셋(`generate_ds41`의 `drive`, lib `Generator`, `Ds41Engine`)과 표면 셋이 가진 사실을 표로 세었고, 위치 하나에 주인이 넷이다(`GpuModel.pos`, `Body.history`, `Ds41Engine.pos`, `Slot.held`). 모양은 크레이트 셋이다. `runtime`(호스트 전용: 생성 루프 하나, `Target`·`Verify`·`Draft`·`Advance`, `Lookup`), `app`(GPU: `Session<B>`, 엔진 스레드, bin `bloomery run|chat|serve|bench`), `serve`(HTTP, 요청 단위 `Engine`). 드래프트(n-gram, DSpark, MTP)는 `Draft<T: Verify>` 하나로 받고, 토큰 경로에 `dyn`이 없다. 순환 상태의 롤백은 m 레인과 장치 스칼라 커밋 레인(b)이 먼저다. mainline과 mistral.rs의 공통 핵이고, Qwen3.6에서 m = 8일 때 추가 0.66 ms 이하다[유도]. mistral.rs의 전이 로그(d)는 GLM의 수락률 자료가 나온 뒤다. chat을 배치 피드로 바꾸면 산문 P 512에서 약 4.8배, P 4096에서 6.5–7.4배다[유도, 스텝 피드는 디코드 속도로 대신 쟀다]. 리드 처분: 모양을 받는다. 라운드는 `session` → `oneloop`(chat 배치 피드는 opslib이 V4.1 계약을 밴드로 바꾸기 전에 비트 동일로 증명) → `draftserve` ∥ `cli`, `seqstate`는 `oneloop`부터 나란히다. 3파동의 `session` 칸에서 이어지고 4파동으로 넘친다. `gatesproc`(GD3)보다 **먼저** 간다(GD4의 순서를 뒤집는다: argv 심이 레시피·러너·레코드를 바이트 그대로 두므로, gatesproc은 in-process 케이스를 `Session`에 대고 한 번만 쓴다). serve의 페널티 이력은 mainline 규칙(프롬프트 + 생성)으로 한다. 오늘은 페널티에 닿을 길이 없어 보이는 변화가 없다. gpumodel이 열어 둔 여섯 가지(`Rows`의 m은 연관 상수, 그래프 키는 행 수 하나, 명시적 `capture(Rows(m))`, `Prompt` 능력, MTP를 위한 `Weights` 공유, 위치의 쓰기 하나)는 gpumodel 스펙에 넣었다. 라운드의 READONLY 호출 두 번이 메인 트리를 `~/repo/bloomery`에 동기화했는데, 그때 거기서 돈 잡은 없었다(두 리드의 묶음과 시팅은 모두 트랙 디렉터리에서 돌았다). 이 부류는 toolsw2 T2가 닫았다.
  - **3파동 `session` 라운드들이 가져갈 것(XS–S).** `bind.rs:167-174`의 샘플러 오류 → argmax 폴백(조용한 실패, S). `api.rs:480-481`과 `:546-583`: 모르는 필드(페널티)는 무시하면서 `generation_settings`는 중립 페널티를 보고한다(S). `genloop.rs:371`의 단일 EOS 정지 대 `eog()` 집합(S). `Ds41Engine.pos` 셋째 위치 사본(XS). `Place` 열거형 둘과 `print_plan` 넷(S). `generate.rs:1-4`의 "one real step per id" 문서와 `serve/src/sampling.rs:1-3`의 틀린 머리말(XS씩, `oneloop`에서 사라진다). `generate_ds41.rs:1413-1415` `feed_dspark`의 문서가 "one step each"라 하는데 배치 팔은 `prefill_with`를 돈다(XS). `bloomery_chat.rs:298`은 greedy에도 로짓 전체 517,120 B를 토큰마다 읽는다(스텝의 0.12 %[유도], 한 루프로 사라진다). `record.rs:1020` `LISTENING` 머리가 바이너리 이름을 박았다(XS, 스키마 VERSION 2 때).
  - **4파동 이상으로(M).** `body.rs:1229-1237`(`Holds`, 비율 슬롯): m > 2 검증이면 len − 1 아래 홀수 위치로 되돌리지 못한다. exllamav3는 투영 행 PAGE_SIZE + m의 링을 둬 256 안의 되감기를 커서 이동으로 하고, mainline은 압축기 상태에 스냅숏 평면을 준다. V4.1 행이 2를 넘기 전(DSpark 블록 5)에 필요하다.
  - **문서 고침(XS).** `docs/research/audit/gates-ds41.md:159`는 `gpu-ab.py`를 `generate_ds41` 독자로 적었는데, 그것은 V2-Lite `generate`만 읽는다. `audit/ds41.md:228-230`의 DS3 앵커가 낡았다. `audit/cpu.md` CPU5의 `slot_save_path` 인용은 `:188`이 아니라 `:200`이다. 위 「열린 라운드 카드」의 q35 사슬 행(`q35gdn`)의 "exllamav3 히스토리 슬롯 + 핑퐁"은 틀렸다: exllamav3는 기록 슬롯을 0번 슬롯으로 **복사**하고, 레인 색인은 mainline과 mistral.rs의 모양이다(그 자리에서 정정했다).

### 재구성 파동 1과 specdesign이 남긴 것 (09-27, `35c95ec`..`ef80083`)

조용한 실패 쪽이 먼저다. 커널을 건드리는 항목은 다음 V4.1 커널 라운드의 첫 항목으로 묶는다(GPU 착륙 목록 전체가 따라온다).
- **착륙 기록.** 1파동 `35c95ec`..`5cd4859`(09-27 00:17): 리드 묶음 34항목 rc 0, wall 853 s(예측 846 s[유도]), lint 144 → 133. ptx-scan은 지운 엔트리(generate_ds41 17개, gate_e2e 15개)를 뺀 모든 행과 md5가 베이스와 같다. md5가 움직인 둘(`flash_latent`, `flash_latent_q8`)은 `ptx-canon`이 reordered-only(독립 쌍)라 했고 자원 열도 같다. 돌린 게이트는 삭제가 닿은 것들이다: ds41-prefill·q4k-sel·draft·ds41-lib, ds41-step·attn·ds41-host·p0b·moe·gates-lib, e2e·p4·p5·p8·p8b·head·mcol·hybrid·gpu-lib·qwen3moe-e2e, engram·ds41-engram·lab-engram·ds41-plan, 정적 검사와 ptx-spill. 뺀 것은 prefill-q3ksplit, long, faults, chat, serve, dspark 넷, p1·p2·p3·p6·p9·p10·iq·block이다. 근거는 셋이다: 남은 엔트리의 PTX가 같고, `just lint`(clippy, `--features gpu`·`deepseek41`)가 모든 게이트 바이너리의 본문을 검사했고, 지운 이름을 문자열로 부르는 게이트가 없다(grep). 판정 줄은 베이스와 대조해 예고한 차이만 났다: prefill의 이식 케이스·적재 줄(배치 버퍼 761,556,192 → 758,283,552 B)·지운 런처 이름, step의 어휘 밖 id 거절 문구, e2e의 스칼라 팔 줄. ctxcap `ef80083`은 호스트 전용이다(두 ptx-scan 표가 `5cd4859`와 같음). 돌린 것은 step·prefill·draft·ds41-meta와 16,385 위치 효과 실행 한 번이다. 뺀 long(최대 330토큰)·faults(32스텝)·chat·serve(16토큰)는 16,384 위치에 닿지 않아 새 검사가 아무것도 바꾸지 않는다.
- **조용한 경로 셋(커널).** `q4k_sel.rs:160` `tile_at`이 `j >= start[e]`를 보지 않는다. run 앞을 가리키는 타일 단어가 다른 expert의 항목을 e의 가중치로 쓴다. 비교 하나에 게이트 케이스 하나다(S). `gpu-deepseek41/src/router.rs:280, :389`는 `n_expert ≠ N_EXPERT`이면 쓰지 않고 돌아간다. 호스트 검사(`:717`, `:780`)가 막아 도달할 수는 없지만, 규칙대로 폴트 단어를 올린다(XS). `gpu-deepseek41/src/indexer.rs:136-141`의 `relu`는 NaN을 +0으로 바꾸고, indexer 커널에는 폴트 싱크가 없다. indexer의 query나 weights에 NaN이 들면 그럴듯한 점수와 목록이 조용히 나온다 → 폴트 사이트 하나(S, candmask가 찾음).
- ~~**V4.1 후보 마스크 구축(M).**~~ R1(커널)과 R2(배선, `candwire` 2251355f)가 착지했다. 16,384를 넘는 위치에서 24·28·32·36층의 top-k는 20층이 고른 블록 안에서 뽑힌다. 깊이 증명은 두 갈래다. 착지 배치는 `gate-gpu-ds41-chain-attn`의 G2s(합성 KV, 16,384/16,385, 24,576, 32,768)를 돌리고, 실제 모델에서 보는 G2·G2b는 `weekly-gpu-ds41-cand`에만 있다. R3(ik 쪽 마스크)과 `candref`, `shadowlite`는 남아 있다. 설계는 끝났다: `docs/research/candmask-design.md`(조사 라운드 `candmask`, 09-27). 의미는 참조 28줄로 정해지고 리드가 원본(`model.py:498-506`, `:560-612`)에서 확인했다. 20층이 자기 점수로 블록을 고르고, 소비자는 24·28·32·36층 indexer다. 첫 두 게이트는 외부 오라클 없이 비트 단위로 본다. 비용은 어느 깊이에서도 스텝의 ±0.1 % 안이다[유도]. 처분은 재구성 파동 안이다. 커널(R1)은 3파동 `opslib`에 모델 이름 없는 계열로, 배선(R2)은 4파동 `layerprog`에 들어간다(후보 소스를 CED 소스 하나로 더하고, 거절은 삭제 클래스로 걷는다). 그때까지 16,384를 넘는 위치는 이름 붙은 거절로 남는다. ik 쪽 마스크(R3)는 파생 트리(db517b69 + 마스크, `ik-dspark-draft`와 같은 모양)에 짓는다. 후보 세트(d1c, d3)가 제 계열·빌드 id를 가지므로 시팅 10이 다시 뜨는 세트에는 닿지 않는다. d3와 CPU 끝-끝 진실 실행(6–48분[유도])은 R4 때 사용자 승인 항목이다. `CTX_MAX`를 16,384로 줄여 봐야 카드 KV는 약 52.4 MB만 준다[유도]. 계획은 그대로 둔다.
- **다음 삭제 묶음(S).** engram `FillMode::Populate`와 `Site::populate`(판정 끝, 366.5 대 363.1 µs); `batch.rs:1934` `card: Option<CardStacks>` → `bool`(XS); `batch.rs:1769`의 1024 expert 버킷 한도를 첫 prompt batch가 아니라 적재 때 거절(S).
- **주인 하나로.** `gate_deepseek41_plan.rs`의 `fn engram`이 `token_rows`의 blocked 규칙 사본 → 아래 코드 모양 절의 `Hash::map_window`와 합친다(S). engram `KEY_PREFIX = "deepseek41."`(`hash.rs:41`) → `split.arch_key`(XS, 3파동 `modelspec`). `ds41_host.rs`의 `Set` 사본 → 2파동 `refset`(GG5). attn 게이트 `LayerCase`의 sinks = `model_sinks`, `SetInfo::threads`는 찍기만 함 → GD2.
- **도구(XS–S).** engram-reuse `ROW_BYTES 272`와 머리말의 194 GiB는 혼합 파일 값(공개 파일 행은 110 B) → 실험실이 파일에서 행 바이트를 읽게(S). `tools/flow/constants.tsv:135` `batch_bytes_g1`이 이번에 3,272,640 B 줄어든 트리를 설명하지 못함(읽는 곳 없음, XS). `tools/flow/ds41_prefill.py:300-301`의 `batch.rs` 줄 인용이 옮겨진 코드를 가리킴(XS). `tools/ptx-scan.sh`가 md5가 움직인 엔트리마다 `ptx-canon`을 불러 판정 줄을 붙이게(S). `verdict-diff.py` MASKS에 draft 요약의 `tok/s(positions)=`(XS). 헤더를 층 범위별 텐서 형식으로 찍는 `gguf-inventory --keys --layers`(S — specdesign이 또 손으로 만들었다).
- **3파동 `modelspec`·`session`으로.** 파일 대 상수 검사 열 개(`chain/attn.rs:801-813` 등, 첫 불일치에서 멈춤)를 커버리지 검사가 대신한다. qwen3moe `feed_forward_length` 6144를 읽지도 알리지도 않는다(L6, XS). serve가 DSML 도구 파서와 DeepSeek 추론 분리를 모든 템플릿에 건다(`api.rs:1550-1555`, `reasoning.rs:32`, S — 오늘 실제 엔진을 묶는 것은 `bloomery-serve-ds41` 하나라 사용자에게 보이는 결함은 아직 없다). `batch.rs`·`prefill.rs`에 남은 V4.1 전용 상수(`N_USED` 6, Q3_K 행 `110 * n_sb`, `BUCKET_*` 1024, HC 4·24, `T_MAX`, `CHUNK`, 큐 7) → `opslib`의 입력 목록.

### V4.1 카드 경로 (기준 행: 공개 파일 nsys `nsys-ds41-d6-n8-101249.sqlite`, A6000; 생성 스텝 31.6 ms(그 런의 `time step` 평균, 스텝 1–7) = 카드 임계 8.56 + 브리지 22.61 + 재생 사이 유휴 0.42 ms(생성 재생 6–12의 행). 24.06은 프롬프트 공급 재생 0–5까지 넣은 13재생 평균이었다. 공급 재생의 브리지가 23.6–28.8 ms로 더 길어서 합이 32.62가 됐다(09-27 `tools/ref/nsys-bridge.py`로 같은 sqlite를 다시 읽음); 브리지 = 36.0 + 119.5·k_host µs)

- 카드 여섯 위(D7·X1·A2·sinkhorn·B8·load3)는 「열린 라운드 카드」. 손대지 말 것: E1 카드 `_sel`(k_card ≤ 4에서 노출 틈 ≥ 98 µs — 3090 DSpark로 카드 몫이 커지면 슬롯 압축 목록 + live 행 grid-stride −3…−5 µs/런치), D8·D9·E2 그늘(shexp gate·up 두 walk, Q5_K f32 gemv u32 적재, Q4_K 9 SB 셋째 반복 — E2는 Qwen3 전 카드 down에서 임계, `qwen3bw`).
- `plan-ledger.md`의 "Q3_K 클래스 천장 = 명령 수 598"(3090 V2-Lite)은 kr-dense의 산수(발행 천장 1.28 TB/s, `engram_wkv` 674 GB/s)와 맞지 않는다 — **suspect**, 재유도 후보.
- 노출 항 레버(전부 [유도], 혼합 파일 시대의 순위 — 공개 파일 nsys(N2)로 다시 매긴다): norm을 앞 커널 마지막 블록의 Σx²로 접고 소비 gemv 프롤로그에서 스케일(−0.4…−0.6 ms, 노드 −80…−120, M; `fused.rs:88` norm_quant에 코어가 없어 3c도 막힘); combine + HC_POST + 접기 한 커널(1·14층은 engram 뒤에서 끊는다, S; 39층 ffn이 `head.input_mut()`에 바로 쓰면 −1노드); 32k top-k 여러 블록(M); rope 융합 — `q_rope`를 gemv 에필로그(−34 µs, M), ROPE_BACK을 merge로(S–M), pooled·index key·indexer_q rope를 이웃 에필로그(S), K/V 커널의 kv 두 번 읽기를 레지스터 + `shfl_xor(1)`(−18 µs, S); 압축기 — kv·score 1024행 한 런치(−14…−20 µs), rope 전 q8_1을 `ds41_comp_pool` 안으로(−5.8 µs), 인덱스 키 gemv·norm·rope·Hadamard 한 블록(−3…−4 µs), 압축기 사슬을 그래프 가지로; hc — HC_PRE f64 `exp` → f32(−25…−45 µs, ik 비트 동일이 밴드로 바뀌므로 두 배 탐침으로 값부터), engram gate f64 점곱(층 둘뿐, 작음); heads `row / rows_per_head` 21명령 나눗셈 → 2-D 격자(런치당 +1.64 µs 실측, `wo_a` 토큰당 ~66 µs; `kernels.rs:112,182,260`); 작은 격자 사이트를 그래프 병렬 가지(attn_q_a ∥ attn_kv, ≤ −0.32 ms, M); heads K ≤ 128 warp당 4행(float, M); int8 활성 + dp4a(정확도 클래스, L); V2-Lite 잔차 memcpy 핑퐁·`router_topk` 융합(−0.15…−0.2 ms)·norm 접기 — V2-Lite는 디딤돌이라 Qwen3 라운드가 대신.
- 게이트·계측 공백: Q2 replay=eager가 D2(선택 살아 있고 파일 top_k)에 핀 없음(XS); Q3 `BLOOMERY_HYBRID_OVERLAP=0`을 도는 레시피·게이트 0건(XS); `gate_deepseek41_long`의 free 실행이 두 토큰(2296/83358)을 번갈아 내도 통과(붕괴 검사가 한 토큰 연속만, S); x4 커널의 i16 한계가 유도로만(Q5_K 31,496·Q6_K 32,512, 여유 255 — 최대 코드 × ±127 합성 행 대 f64 게이트, S); `SMALL_ALIGN`·first-fit은 맞춘 값(게이트 ②에서 디바이스 포인터 기록, S–M; `spread.py` 낡음); `join_probe.rs:326` 원시 `%globaltimer` 탐침(S); `bench_join` 시간 모드 memop 카운터 두 셀(S); heads 스트라이드 거부 경로 커버리지(XS); `gate_hybrid` σ 경계 √(3h)·`TAIL_FACTOR` 9(측정보다 4배 헐거움, 재핀 규칙, S); `rms_partial_sq` 런타임 루프의 로드·FMA 교대를 SASS로(XS); 라우터 꼬리·combine 바닥·go/wait 합류 비용 미측정(첫 nsys); 키 행 재읽기 4회(L2 75.5 MB/토큰, +131 µs 상한[유도], L2 대역 미측정); 원소별 커널 런치 하한을 「모델」 `t_floor`에(S); harness2 — hc 게이트가 d1n을, moe 게이트가 d1n·`-unfused`를 안 읽음(S); V4.1 커널 fma 개수 커널별 핀(`ds41_comp_pool` 25·`ds41_comp_rows` 5·`ds41_index_key` 5 — FMA 하나 뺀 변이 둘이 밴드 안이었다) + gemv 층 2 시뮬 밴드를 슈퍼블록 부분합 `γ(n_sb+4)`로(10–500배 헐거움, 몇 줄) + `predict_mix`의 `|e_ours|`·`|e_ik|`(진단); `gate_deepseek41_moe.rs:126` `n_ik_f32(k) = k`(로짓 밴드 ~1800배 헐거움, 5줄); 호스트 전사가 커널과 같은 함수를 부르는 공허한 검사 찾기(게이트마다 ~20줄); 라우터 probs·가중치의 glibc `expf`·`logf` 디바이스 전사(밴드 → 비트, ~80줄); b4engram 시그모이드 시뮬 규칙을 매니페스트 `# build`로(~40줄); `ds41_host` 밴드가 관측보다 ~2000배 넓음(S); `gate_hybrid.rs:681`·`gate_load_v41.rs:231,372` 판정 줄에 경쟁 카운터·런타임 free(S); ds41-plan·ds41-meta 줄 순서 `--test-threads=1`(XS); `MoeDims::read` 전 층 검사 FAIL-first 없음(XS); p4·p5·p6·ds41-attn `calls == 0`(XS); `gate_p10.rs:672,712` kid 행 `pack_q5_*`(XS); `PTX_SCAN_JIT=none`(XS); awk JIT 열 키 충돌(XS); `bench_v41.rs:967` `launch()` 오류에 사이트 이름 없음(XS); oxart_jit `.reqntid` 열(XS); b4attn `IK_SIM_BAND` 2e-7 조이기·`IkPath::Iqk` T>1·링 한 바퀴 세트 없음(S); 32행 미만 잔차(ub1↔ub16 KLD 0.0068)의 원인 op(`-ub 2/4` 대 `16`); 1블록 커널 t_floor(0.55–1.1 µs[유도])와 c_node 미측정; `nsys-d6-graph-234345`는 3090에서 떴다 — A6000으로(XS); `engram-corpus.sh` 정렬 로케일(XS); 맥 rustfmt 1.9 대 nightly 1.10(XS); `measure-profile`이 레버 env를 못 넘김(⑱ XS).
- 적재·배치: 폴트 워드 2 MiB 자기 할당 대 `placement.rs:942` `card_heaps`가 `Gpu`의 작은 할당을 먼저 세는 구조적 대안(반올림 핀 두 카드 −2 MiB, S); `join_rows`의 part + 결합본 동시 상주 최대 ~20 MB가 예산 margin에 없음(S); pinned 매핑이 카드 2 MiB를 먹는데 배치 항에 없음(XS; 프로브 `pinprobe2.py`는 `tools/` 후보); `hybrid.rs:681-706,798-823` `Boundary` 창 미반납으로 `Arc<CudaContext>` 누수 + `deepseek2/scratch.rs:160` `param_view` 같은 누수(S); 링 k 슬롯 과할당이면 k 이하 cut은 복원 불필요(exllamav3 `guaranteed_rollback`, k=768 ≈ 30 MB[유도], M); placement 핀이 `PUB_*` const와 `PUBLIC` 리터럴로 흩어짐(~40줄) + 38 GiB 예산 행 정확값 핀(S); shadow 검사가 커널 이름 문자열에 기댐 → 디바이스 크레이트 상수(~30줄); 공개 파일 step의 card free가 base보다 +56.6 MB(기제 미확인); `weights.rs` 다음 라운드: `gate_load_v41.rs` `buffers()` → `DevWeight::buffer_bytes`(XS); B12 잔여 — V2-Lite `_sel`의 `id >= n_experts` 둘째 판독자(`q4k_sel.rs:89`, `lib.rs:1323`, `q5.rs:736`, `moe_fused.rs:99`)를 슬롯 맵으로(M); 3090 둘째 모델(DSpark) 걸림돌 여섯(`body.rs:84-92` 카드 하나, `MappedHost` `PORTABLE` 없음, peer 없음, 전역 풀, q8_0 `_sel` 없음, 게이트 카드 예산 충돌 — 싼 길은 `PORTABLE|DEVICEMAP` + `cuStreamWaitValue32`); E27 3090 DSpark 자리 레버 셋(출력 헤드 공유 32개분, 드래프트 expert를 목록으로 나눔, 드래프트를 호스트 AVX2로).
- hcbranch 남긴 것: `chain/attn.rs:697` `hc_pre_bytes`와 `chain/ffn.rs:1364` `hc_pre_scratch_bytes`가 `HcPreScratch` 할당 공식 복제 → `HcPreScratch::device_bytes()`(~15줄, XS); `attn.rs:686`·`glue.rs:351`·`ffn.rs:1371` `q8act_bytes` 셋 → `Q8Act::device_bytes()`(~20줄, XS); step 게이트 `hc_branch`가 간선 수(+40)를 안 핀(예측 함수에 간선 계산 ~10줄, XS); 분기 스트림 우선순위 `new_stream_with_priority` 레버(비트 무관, A/B 팔 후보, XS); cuda-core `simt/stream.rs:143/169/178` `fork`·`join`·`record_event`가 호출마다 할당 — 캡처·핫 경로 금지 문서 제안(nvlabs-ledger 후보, 결함 아님); 러너 스크립트 `echo "$(cmd) rc=$?"`가 rc를 삼킨다(러너 템플릿·스펙에 한 줄).
- 남긴 것(작음): ds41join — nsys 판독기 이중 소유(`nsys-ds41.sh --analyze` 대 `nsys-table.py`·`nsys-bridge.py`, S), affinity 코드 두 벌(`threads/lib.rs:514,596`·`engram/prefetch.rs:491,503`) → `bloomery-threads` helper(M), `ChainBody::serve_replay` replay watch가 thread-local(`hybrid.rs:1151-1170`, M), OS 거부용 `GpuError` variant(S), cuda-oxide PTX 모듈 머리 정적 심볼 번호가 host 변경에 움직임(`ptx-scan` 머리줄에 정규화 md5, S; 원장 후보), `Instant::now()` 스텝당 2회(XS); hcfin — flash merge 셋이 정확히 64 regs(`maxrregcount` 없음, ptxas `-v`, S); dense — `RMS_BATCH=20`이 K ≥ 5120에서만(K=1280·V2-Lite 2048은 옛 루프, S), `fused.rs` phase B 직렬 사슬(블록 amax 셔플·q8_quad·저장)이 다음 레버(M), mistral.rs식 세 포인터 gemv면 `PartedBuffer` 불필요(M), `Query::of` 오류 문구(XS); loudnan — `ptx-shapes.tsv`에 `ld.local`/`st.local` 열 핀(S), V2-Lite `router_topk`·qwen3moe 라우터의 Router 폴트 없음(M), `flash.rs:2121` `quant_row` NaN → 코드 0(M), lint 카운터 ±2 흔들림 → 고유 (메시지, 위치) 수(S), `sass-scan.sh` 부분 문자열 필터(XS — `--exact`가 들어왔는지 확인); router — `_w32` 8폭 꼬리가 `f32_lane_partial_1col` 사본(M), `dflash_router`가 `ds41_router` 사본(const generic 코어, M; `router.rs`·`experts_mxfp4.rs` 마지막 블록 본문도 두 벌), `launch_bounds`/`launch_contract` 블록 리터럴이 상수와 안 묶임(S), `flash.rs:860` 인자 11/7(R8); pubflip — `pow2_reaching`·`silu64`·`HALF_SUBNORMAL`·flush 규칙이 `gate_deepseek41_moe.rs:1836`과 `ds41_host.rs`에 중복(공용 크레이트 필요, ~40줄), `docs/v41-inventory.md` 재생성(`just inventory-v41`, 리드); Q5_K 밀집(0·1층 shexp down) f32 한 열 커널 — mistral.rs는 q8_1(~80줄, 효과 미미); `gate-qdot` q5_K 덤프는 혼합 파일 것(바이트 동일 미측정); `q_nope2_cells_avx2_inner` 소프트웨어 f16·F16C 스윕의 Q5_0/Q5_1 꼬리(작음).

### 호스트 expert 티어 (㊴ auditcpu, kr-cpu, cpu1–5)

- P3 층당 풀 디스패치 셋(wait_go, gate/up, down) = 토큰당 120회, 0.19–0.83 ms — go를 본 워커가 handoff에서 바로 행으로(−40회, S–M); P1 층 l+1 라우터를 층 l handoff에 미리 적용해 예측 expert 앞머리를 L3로(천장 −12.95 ms × 적중 h; E10 오프라인 h ≥ 0.4면 설계 카드, L); 128.4 대 147.7 GB/s의 13 % = 3.47 ms/토큰 — 대부분 잣대(147.7은 best-of-5, 같은 임대 140–144; `facts.md` STREAM 천장 주석 후보 K1), 나머지는 A(mlock mmap 대 THP 순수 읽기) → B·C·D; 호스트 다리의 두 그룹 디스패치가 직렬(expert마다 gate/up → down 한 작업, ≈6.9 µs/층, 두 배 탐침 먼저, M).
- ㉑ 16블록 이하 행의 플랜을 세그먼트 하나로(깊이 200–500 −1.3 %, S) ㉒ prefetch를 청크 첫 head에만(XS) ㉓ `tests/kv.rs`·`tests/mt.rs`가 전부 6토큰 — 32키 넘는 깊이의 "프리필 = 증분"·스레드 불변 못 잼(M) ㉔ `attn.rs` `#[doc(hidden)] pub` 레버 접근자 R27(S) ㉕ 프로파일 `attn_heads` 디스패치별 span 열(S) ㉝ `flash_segment` 블록 경계 불균형(4097키 1.24배, 1025키 1.94배 — 키 단위 경계로 3 %[유도], M) ㉞ `SPLITK_R` 헤드 우선 패치(`scratchpad/cpu5/headmajor.py`, 측정 1회, S) ㉟ 2단계 KQ0 DRAM 스트림 교차 + prefetch(M) ⑲ 거리 d의 첫 d행 프리페치(XS) ⑳ spin 20000 재검토(R4 시팅).
- cpu1·2: `moe.rs:247-293` `route_inner` 층마다 `vec!` 9개(603 alloc/스텝 대부분, M); `moe.rs:643,703` zeros·clone 불필요(S); `deepseek2/attn.rs:155-158` rope sin/cos 캐시를 27층이 다시 계산(S), `:195` `new_rows` malloc(S); `ops.rs:878` `group_core`의 `TensorInfo` 콜드 미스 → 로드 때 `Weight`(0.1–0.2 ms/스텝); `forward.rs:233` argmax 스칼라 102,400(0.06 ms); `attn.rs:1386-1396` 프리페치 2–4행 앞 레버(S, **다음 CPU 라운드 첫 항목**); halves=1 깊이 4096 워커 park 12,982/864(`BLOOMERY_SPIN` 팔, S); `#[allow(too_many_arguments)]` R16 reason(XS); 레벨 1 표에 청크 평균 열(S).
- B2: `build-qdot-ref.sh:40`에 ik Q3_K 짝 하네스가 없어 호스트 바이트 60 %에 ik 기준 없음(S); 4 KiB 페이지 TLB 상한 0.8 ms/토큰[유도]; 우리 Q8_K 인코더는 ggml 규칙이라 ik AVX2와 스케일 마지막 비트가 다를 수 있음(ik 형태 포팅은 Q3_K roundtrip 재핀, S).
- ktok: `attn.rs:701` gm≠1 거부(비율 1 스트림 20층이 k=2에서 거부, S), `head.rs` m=1 assert(dspark도 막힘), `hc.rs:83` `HC_MAX_TOKENS=8`·gemv m≤8·`Q8Act` m≤8이 K_MAX 벽; `bench_v41_host.rs:425` `blocks()` 시간 안 할당(XS); `ops.rs:1599` `MAX_DEFER_SLOTS` 16 초과 그룹이 호출자 결합(행당 +0.19 ms[유도], XS–S); `cores.rs:817` q3_K 1col = 다열 열 0 비트 핀 없음(XS 게이트).

### DSpark·검증 패스

- dsloop·uniongroup·dspark-q3k는 카드. 남은 빈틈: clamp 경로에 끝에서 끝까지 오라클이 없다(`gate_dspark_graph` BAND_GAIN 8은 블록 3–11을 탭으로 판정할 때 clamp 켠 빨강을 FAIL-first로 재핀; 호스트 규칙은 silu(g)를 자르고 model.py는 g를 자른다, ≤ 4.5e-5[유도], XS); "우리 드래프트가 ik보다 낫다"는 이 빈틈부터.
- load3 남긴 것: 헬퍼 스레드가 스테이징을 쓰고 플래그도 직접 올리면 스텝 스레드가 0층 go에서 바로 서비스 → 이득이 R 전체(0.41–0.46 ms[유도], M — 다음 적재 라운드 첫 후보); `hybrid.rs:572-660` `op_*`/`mem_batch`/`capturing`·`:441` `MappedHost` 비공개라 `graph.rs`에 사본 → 주인 `graph.rs` 하나(S); 이미지 행 구역 중복 업로드(`params.rs:32-33`, `refresh_row` — 빼려면 `gate_deepseek41_load.rs:928-949` check iii 재조준, S); 락을 켜도 매 실행 step 26(위치 31)에서 헬퍼 밖 minor 2(첫 접촉 — `gate-alloc` 창 밖 할당 의심, XS–S 조사); step 게이트 `regions()`와 skew 게이트 그늘 순회가 같은 go/wait 구획을 두 번 구현 → `nodes.rs`(S); `gate-ds41-load` 이름이 `gate-gpu-ds41-*` 규칙 밖(XS). 공유 박스에서는 populate만으로 "fault 0"이 계약이 안 된다(다른 라운드 RSS가 회수) — fault 게이트는 락을 켜고 돈다.
- dsloop 남긴 것: 탭이 join과 다음 층 fork 사이 임계 경로에 있다(`body.rs:1426`) → 다음 층 MoE의 `ShadowWork`로 옮겨 숨김(행마다 7–12 µs[유도], S); `body.rs:914,916` 페이저블 `copy_to_host` → pinned(XS); `body.rs:647` `step_buffers()` 고정 길이 배열(버퍼 하나 더하면 호출부 전부, S); 프롬프트를 id마다 한 스텝으로 먹인다(`step(&ids)`는 마지막 위치 특징만 남김) → m행 프리필 경로의 탭(M); `generate_ds41.rs:725,970` `feed`/`feed_dspark` 중복, `:884` `Lookup`이 dspark에서도 생성(XS); `:1072` `Probe::read`가 타깃 카드 `mem_info`만(XS); `DraftBody`에 폴트 뒤 poisoned 상태 없음 — 서버 루프면 reset까지 거부해야(S, `draft/**`); 세트 대비 특징 밴드는 시팅 10 뒤(ik `dsv4_hc_mean_for_capture`와 합 순서 같음).
- dsgraph 남긴 것: router·shexp gate_up이 행마다 한 런치(`experts_mxfp4.rs:1044`, `experts.rs:353`, `block.rs:569,648` — m행 판이면 w 5에서 24노드 → 6, M); `block.rs:599` concat 플랜 dedup(M); `Head::with_m`이 gain·투영을 한 `Weights`에서(R14, S); `MxAct`/`Q8Act` 열 수 고정 → 폭별 버퍼(S); `block.rs:796` `stage`가 f32 네 스트림(bf16 한 행, S); `ds41_glue_embed` 런처 두 벌(S); `append`가 기다리지 않아 비동기 오류가 다음 `propose`에서(디버그 레버); prefill append(n > 8) eager; `gate_dspark_graph.rs:1152` tie 밴드·`:1328` `run()` 214줄(S); `router.rs:41,44` `N_EXPERT`/`N_USED` 컴파일 상수(128/3 드래프트 불가, S); `experts.rs:49` combine 슬롯 리터럴 6(S); `gguf/quant.rs:33` MXFP4(39) 없음(XS); `experts.rs:23` clamp 규칙 문서(XS).
- dspark-q3k 보고: `markov.rs:143` `p >= n_vocab`이면 0행을 읽는 clamp(조용한 실패 부류, 커널 시그니처에 FaultSink, S); `elem.rs:343,384` `embed_rows` 계열의 `id >= n_rows` → 0 clamp(같은 부류, S); `gate_dspark_graph.rs:215`·`gate_dspark_kv.rs:93` `read_set`이 세트의 `# model`을 안 본다(lib `:569-573`에 파서 있음; 넣으면 다른 파일의 세트는 잘못된 대조 대신 이름 붙은 거부 — kv의 공개 팔도 거부로 바뀐다, 시팅 10 뒤 S); `DraftBody`에 fault 뒤 poisoned 상태가 없고 sink가 `unlabelled_sink`라 `an unlabelled launch`로 찍힘(공유 `Gpu`에서 누가 지우나, 설계 메모 S — dsloop이 받는다); `arch/dspark.rs:449` `Borrowed::card_format` 문서가 bf16 행만(XS); `EmbdRows`가 `chain/glue.rs:86`(private)과 `draft/load.rs:43` 두 벌(S); `draft/mod.rs:221` 매 propose가 `split.find(token_embd)`(로드 때 한 번, XS); justfile `ptx-scan` 주석에 둘째 위치 인자 = 엔트리 필터, features는 `--features`로만(XS).
- E5·E19: 첫 드래프트는 DSpark가 아니라 n-gram lookup(D≈0; code 0.595·threads 0.477 > 손익분기 0.34, korean 0.288 불통과) — E5b·E19가 게이트 정책을 정한다(오라클 − 항상쌍 < 2 %면 버림).

### 게이트 하니스·테스트 env (① — 기계 라운드 하나, B4/B5 파동이 다 머지된 지금이 그때다)

- **overflow-checks 게이트 프로필**(S–M, 결정): release 게이트와 GPU 게이트는 정수 wrap이 조용하다(`gate-ops/attn/ffn/moe/head` 다섯만 dev라 켜져 있다, `justfile:455-467`). `[profile.gate] inherits = "release"`, `overflow-checks = true`, 디바이스 크레이트는 패키지별 off(cargo-oxide 주석: overflow-check MIR이 패턴 민감 디바이스 lowering을 깬다) — 게이트만 `--profile gate`. 대가: 타이밍 러너와 target 디렉터리가 갈려 게이트 빌드가 한 벌 더. 「조용한 실패」 규칙의 연장이라 리드 추천은 넣기; 다섯 dev 게이트도 같은 프로필로 통일(S).
- `.config/nextest.toml`이 박스에 `cargo-nextest`가 없어 죽은 설정(XS: 설치하거나 지운다 — 게이트는 `tools/gate.sh` → `cargo test`).
- **Instrument defect: batch order alone can turn `gate-gpu-ds41-residency`'s `resident` clause red** (S).
  - The clause asks `HostSet::serves`, which is `mincore` over the whole run (`crates/model/src/placement/host_lock.rs:365`). An item earlier in lane X that loads a large host set can evict V4.1 pages, and the clause then reads "not resident" for experts the load did hold.
  - Seen in land8b's batch on 09-30: 21 wrong after qwen4exp-e2e (~111 GB host set) and twocard in lane X, green
    on a solo rerun. The same clause's 1,574 wrong in fastupload's first batch was a real defect (page releases
    deferred to the end of the upload, so the tier card's pages evicted the host set) and went green only with the
    fix in `493ec88a` — the clause catches real evictions too, which is why it is worth fixing rather than dropping.
  - Two fixes are on the table:
    - Ask the clause right after populate, before the step runs.
    - Hold the expectation to a `mincore` snapshot taken at the end of the load.
  - Check in the same round whether the minflt pin on `gate-gpu-ds41-faults` (`gate_deepseek41_long.rs:463`, pin 2 per step) is the same class. It read 5 at step 26 in that batch and was green on rerun.

- V4.1 첫 샤드 경로 사본 여섯(`gate-1-1` 기본값, `gguf/tests/oracle.rs:17`, `model/tests/placement.rs:23`, `models/deepseek41.sh`, `build-qdot-ref.sh:36`, `qdot.rs` `Q5K_MODEL`)과 모델·데이터 경로를 다시 적는 12곳을 한 자리로(M); `ref-v41` 대 `ref_deepseek41` 디렉터리 이름 — `ref_dir`가 `Arch`를 받게, qdot·dequant 참조를 오라클 세트에서 분리(S).
- 매니페스트 파서 셋(`gpu-gates/oracle`, `model/tests/ds41_meta.rs` `Manifest`, `model/tests/ds41_host.rs:93` `Set`) → 세트 이름을 받는 읽기 함수 하나(model은 gpu-gates에 의존 못 하므로 작은 공용 크레이트, M); `Oracle::open`(`# arch` 없어도 받음)과 `open_named`(거절) 규칙 둘 — V2-Lite 세트를 다시 뜨면 하나로; `common/oracle.rs`에서 `common/model.rs` 분리(dead-code 13줄, S); 테스트 전용 GGUF 작성기 세 벌(S); `activation_format(F16)` 거부(XS).
- 하니스 새 경로로 옮길 사본 ~130줄(b4attn f16 리더·마스크, b4engram·b4hc·b4moe의 `STEP_SETS`·`open_set`·`# flags` 손 파싱) + 선형 스캔 `find_ref_row` ~40곳(p5, p8, p0b, head_gpu, moe_fused, gate_block, `block.rs`) → `(kind, name, occ)` 색인 한 번(S); `ref_tensor*`가 호출마다 매니페스트 재파싱, `gate_p4`가 층 루프 안에서(S); `route_ref` `(64, 6)` V2-Lite 모양(XS); `widened_f16_bits` 파일 전체 읽기(XS); `:1167` `0..64`(XS); `safe_name` 규칙 주인 셋(S); `check-arch` 허용 목록이 줄 철자에 묶임(S); `gate_p4.rs:70` `PROMPT` 대조(3줄); `step_of` MANIFEST 재파싱 → `RefHeader`(S); RopeSpec 짓는 길이 셋(S); `gate_p10`·`gate_moe_fused`가 모델을 두 번 염(S); FNV-1a 사본 넷·노드 종류 집계 네 벌 → lib(XS–S); `ptx.rs:95` `modules()` → `Result`(XS); `ik_q8_2.rs:18` `quantize`가 끝의 부분 블록을 조용히 버림(호출자 woa:193·engram:1136 확인 없음, XS — **첫 항목**); `lib.rs:1512` `ptx_shapes` 호출마다 실행 파일 읽기(S); 게이트 로컬 헬퍼 사본(step·glue·index·hc·engram·moe 게이트의 `q8_block`/`project`/`bands`/`scale_rel`/`tie_margin`/`softplus_err`/`comp_ring`/`v_q8`/`rotate`/`fast_ht`/`q8k_ik`/`key_of`/`exact_top` — 후보 `row_stats`/`par_chunks`/`post_elem`/`fold_elem`/`Pred`/`gap_ratio`, M); `graph.rs:250,258` `count_kinds`를 `NodeInfo` 옆으로(S); `verdict-diff.py` MASKS에 `host_tier` 수치·box-gc pid(XS); `gate_p4.rs` clippy 10건·`gate_p1.rs:59`(S); `gate_p1.rs:218` `q8_1_dequant`·`hc.rs:401` `q8_block`이 lib 규칙 사본(S); `gate_deepseek41_moe.rs:1466,1327` 엔진 양자화 호출을 ik 전사로(S); `gate_deepseek41_moe.rs:~1082` 근접 동률 제외 없음(S), 면제 분기 `x_near=true`가 한 번도 안 돎; `gate_deepseek41_engram.rs:163` hparams 손읽기(XS), `:1487` `Q8Act::with_k` 토큰마다 할당(XS); glue 게이트 ~150행이 engram 게이트 사본(M); `weights.rs:230` `load_where`가 `of_role`을 안 씀(S); `params.rs:181,288` `ImageLayout` 접근자·`body.rs:569` `engram_row_bytes` pub·`attn.rs:492,503` 바이트 공식 사본·`attn.rs:204` 창 뷰 사본(XS들); Hparams → classify → KvLayout → plan → violations 파이프라인 세 벌(`body.rs:68-88`, `gate_load_v41.rs:145-150`, `gate_deepseek41_load.rs:87-89`, S–M); `Body::reset`·다장 카드 계획은 돌려 본 적 없음.

### 도구 (② 남은 것)

- **참조 팔의 페이지 캐시 잔류**(S13b 09-25): `depth-ds41.sh`의 ikpp/lcpppp 팔은 우리 팔 뒤에서 파일 페이지가 밀려(347 GB > 264 GB) 둘째 반복도 차갑다(ik 165.8 → 144.6, llama.cpp 104.6 → 73.2; pgmajfault +127,790/팔). 러너 레버 둘: ① 팔 전후 `pgmajfault` 델타를 행에 적고 문턱(예: > 10,000)이면 `[cold]` 태그 — 지금 증인은 블록에만 있다(S) ② 참조 팔 앞 예열: 참조가 읽는 텐서 바이트를 `cat > /dev/null`(또는 `vmtouch -t`)로 미리 읽고 그 시간을 행 밖에 둔다(S; 우리 팔의 populate와 대칭). 그때까지 공개 표의 참조 행은 참조가 먼저 돈 임대(아침 P-a·P-b)의 값이다.

- `BLOOMERY_DRY=1`이 `just depth-gpu-ds41`에서 박스에 닿지 않는다(리드 09-25: 맥 환경 변수는 box.sh를 지나지 않고 `BLOOMERY_BOX_ENV`만 넘어간다) — 레시피가 `BLOOMERY_DRY`를 `BLOOMERY_AB_ROUNDS`처럼 export 접두로 넘기게(XS). 러너는 실패한 팔만 파일로 남기므로 성공 실행의 팔별 행은 호출자 출력이 유일한 원본 — 러너가 항상 `target/depth-ds41/<UTC>.log`를 남기게(S).

- `just ptx-scan <bin> <features>`의 조용한 실패(리드 09-25): 레시피 `ptx-scan BIN FEATURES='gpu' *ARGS`에 `generate_ds41 gpu,deepseek41`을 주면 둘째 인자가 FEATURES가 아니라 ARGS(엔트리 필터)로 가서 `--features gpu`로 짓고 — `.oxart` 없는 호스트 전용 `generate_ds41`이 트랙의 바이너리를 덮어썼다(보존 사본으로 복구). FEATURES를 위치 인자에서 빼 `PTX_SCAN_FEATURES` env로 하거나, `.oxart` 없는 산출을 빌드 직후 거부(XS).

- **게이트 시간 계획 `docs/gates-plan.md`**(사용자 09-25 밤 "예전엔 3분, 지금 왜 오래 걸리나 — e2e 두어 개 스모크로"): 원인은 개수(13 → 92 레시피, 묶음 38–49)·게이트당 적재 30 s × 25·직렬 한 차선. ①② `just smoke`와 두 차선 러너는 착륙했다(09-25 밤, 스모크 실측 라운드 212 s·리드 277 s). 남긴 것: `tools/gpu-gate.sh:41` 강제 `a6000`이 타이밍 임대를 안 봐서 묶음 도중 열린 시팅의 카드에 차선 B가 올라간다(`any`처럼 임대 중이면 rc 75, S); `justfile:716,752` lib 테스트 둘이 디바이스 코드를 게이트 락 없이 돈다(S); `justfile:277,282` `BLOOMERY_CARD=both`가 A6000 게이트 락을 안 잡는다(`gpu-gate.sh`가 두 락을, S); `gate_deepseek41_prefill.rs:159` `--cases`가 목록 밖 P와 중복을 받는다(XS); `recipes.py:66` `ALWAYS`와 `gate-batch.sh` `SMOKE`의 정적 부분이 같은 목록 두 벌(XS); `tools/box.sh:20` 항목마다 트리 전체 체크섬 rsync — 묶음 40–90개에 곱해진다, 비용 미측정(S, 3.5 앞에 잰다); solo 등급과 차선 균형은 `e4ae993`(`runnerlanes`, `docs/gates-plan.md` 3.3)으로 착륙했다(남긴 것 — 다음 러너 변경: `gate-batch.sh:724` 원장 재계산이 stderr를 버려 실패가 `ledger=changed`로 찍힌다(XS, 조용한 실패), `justfile:695` `smoke`를 묶음 항목으로 받으면 균형 대상이 되지만 안에서 두 차선을 돈다(거부, XS), `justfile:818` `gate-gpu-ds41-long --faults`로 폴트 핀이 solo 밖에서 돈다(그 인자 거부, XS), `gate-batch.sh:246` 이름 정규식이 구조 규칙과 거의 겹친다(`measure.sh`·`timing-card.sh`·`gpu-ab.py`만 남기기, XS), `:296` 구조 규칙이 스크립트 한 단계만 본다(S), `:734` 새 원격 디렉터리의 첫 행이 빌드 시간을 담아 중앙값을 끈다(S), `:589` 균형이 차선 사이 cargo 빌드 락 대기를 모른다(다음 묶음의 시간 행으로 잰다, S); fixup7: `gate_deepseek41_step.rs:2435` `vmstat()`이 키가 없으면 0을 측정값처럼 찍는다(XS); 호스트 메모리 락 — solo는 한 묶음 안에서만 혼자다(M, 아래 컴팩션 결정과 한 묶음)); 기계 쪽 레버 `vm.compact_unevictable_allowed=0`(컴팩션이 잠긴 페이지를 안 옮긴다 — 서빙 중 다른 프로세스의 파일 적재가 잠긴 호스트 셋을 옮겨 스텝을 멈추게 하는 경로도 같이 닫힌다)은 가설 단계다: 동시 적재 아래 폴트 게이트를 설정 두 값으로 도는 10분 A/B(vmstat 이동 카운터 전후)가 근거를 만들고, 설정 변경은 사용자 판단 — **결정(2026-09-26, 사용자 "제안대로 진행하자"): 10분 A/B 승인** — ds41-faults를 A6000의 동시 모델 적재 아래에서 설정 1·0으로 돌리고 vmstat 이동 카운터를 앞뒤로 적는다; 끝나면 원래 값으로 되돌리고, 설정을 0으로 둘지는 결과를 들고 다시 묻는다 ③ 원장 2층 착륙(09-26 새벽, `gate-batch.sh --ledger`, 맥의 `~/.cache/bloomery/gate-ledger.tsv`; 남긴 것: `crates/tokenizer/tools/oracle.sh:82`가 트리 `docs/*.md`를 읽는데 `affected`가 문서만 바뀐 diff에서 `gate-tokenizer`를 안 고른다(S); `recipes.py:656` 빌드 스크립트의 경로 리터럴을 버린다(오늘 해당 없음, S); `recipes.py:856` `script_closure`가 파이썬 안의 경로 문자열까지 따라간다(XS); `tools/ref/vision/dump-vision.sh:28`의 fp8 모델 디렉터리가 매니페스트에 약 100줄을 더해 그 파일 하나가 바뀌어도 모든 항목이 다시 돈다(S); 기록 직전 재검증이 배치 전 매니페스트를 쓴다 — 배치 끝에 한 번 더 받으면 박스 쪽 변화도 잡힌다(S); `<ledger>.parts/` 정리 없음(XS); `gate-1-1`을 ik HEAD·dirty·`libggml.so`까지 매니페스트에 넣으면 건너뛸 수 있다(M); `--lanes 1`과 `2`의 3090 차선 키가 `card=none`/`3090`으로 갈린다(XS)) ④ V4.1 게이트 적재 공유(25회 → 3회, −12분[유도], M). 게이트 완화 없음, 뺀 것은 사유.
  - **r8land 뒤의 새 조건(09-27, del2 묶음에서 실측).** V4.1 게이트의 적재가 r8 사이드카 호스트 셋(190.6 GB)을 populate하므로, 두 레인이 V4.1 적재를 동시에 하면 페이지 캐시가 밀려 IO 바운드가 된다: `gate-gpu-ds41-draft` 1,983 s(중앙값 165; 적재 넷), `-prefill` 1,079 s(364), 묶음 wall 예측 1,412 s 대 실측 6426s; 그때 `/proc/pressure/io` some avg60 20·avg300 7.6, loadavg 7.8/9.9/16. 처분(S, 도구): gate-batch.sh가 V4.1 적재 게이트를 한 레인에 직렬화하거나(`[group('v41-load')]` 같은 표시), `--lanes 1`로 돌린 예측을 같이 찍어 짧은 쪽을 고른다. 그때까지 두 리드의 V4.1 묶음은 겹치지 않는다.
- **gatesaffected ① 착륙 `1ea27fa`**(09-25 밤, 대기 창 라운드; 맥 전용, Rust 무변경): `just affected [BASE|A..B]`(`tools/recipes.py` + `tools/affected-gates.sh`) — crate 그래프·모듈 트리·스크립트·cargo 전역으로 diff → `gate-*` 목록, `unmapped:`, 박스 dep-info 나이(읽기 전용 ssh, `--no-box`); `check-recipes`가 같은 파서로 모든 레시피의 타깃·feature·러너·스크립트를 cargo metadata에 대조(3.6 s, 자기 시험 92 레시피 + 변이 5). 리드 배치 대조: v4meta 21/84, fixup5 48/76, **ds41ced 21/59 — 빠뜨린 것 0, 도구 초과 중 `fault.rs`가 31(그래프의 참값), 14는 `gpu-deepseek41`을 링크하는데 그 묶음이 안 돌린 게이트**(hc·moe·chain-ffn·mcol·rope·comp·engram·chain-glue·woa·faults·ds41-load·dspark-hc/experts/graph). 앞으로 리드 묶음은 이 목록에서 시작하고 뺀 것은 사유를 적는다. 남은 것: ② 원장 층(M, 아래 원 카드), 1.5층 `#[cfg(feature)]` 반영 walk(M — cfg로 가린 `bind.rs`가 gpu 전용 게이트를 과선택), `$BLOOMERY_DATA`를 만드는 스크립트의 변경은 unmapped(원장 몫); 스펙 밖: `justfile` `gate-gpu-block`이 러너 없이 `cargo run`(900 s 상한 없음, S), `probe-gpu-real-x` 맨손 실행(S), `real_x`·`forced_probe`·`generate` bin은 어느 gate-*도 안 빌드(보고만).
- **gatesaffected**(S+M, 사용자 질문 09-25 "nx의 affected 테스트처럼 필요한 게이트만"; ① 착륙, ② 남음): ① 정적 층 `just affected [BASE]` — justfile의 `gate-*` 91개를 타깃(`-p crate --test` | `--bin` + features)과 비코드 입력으로 파싱(`check-recipes`의 파서를 공유), 박스의 dep-info(`target/**/*.d`) ∪ `cargo metadata` 의존 폐포로 파일 → 타깃 → 레시피, `git diff --name-only`를 넣으면 돌릴 레시피 목록(선택한 파일과 함께, `unmapped:` 포함) — 실행 없음 ② 원장 층 `just gates-affected` — 레시피별 입력 해시(dep-info 폐포의 파일 **내용** + 비코드 입력 + 레시피 텍스트 + 툴체인·oxide 핀·config; 바이너리 해시가 아닌 이유는 트랙별 원격 경로가 박힘)를 박스 원장 `/root/bloomery-gate-ledger.tsv`와 대조해 녹색인 것은 `skip … (green at <commit>)`으로 찍고 나머지만 실행; 원장은 러너 둘이 **rc 0일 때만, 리드 묶음(`BLOOMERY_GATE_LEDGER=1`)에서만** 쓴다(check-recipes가 직접 쓰는 레시피를 거부). 정직한 기대: `crates/gpu`·`model` 변경은 GPU 게이트 전부가 맞는 답(ds41ced의 fault.rs 한 줄이 그랬다)이라 절약은 리프 변경·문서 커밋·리베이스 재실행에서 나고, 큰 가치는 목록 자체(빠뜨림 0, 건너뜀이 판단이 아니라 기록). 스펙 `specs/wave-m6/spec-gatesaffected.md`. 빌더 없는 파동 경계의 도구 라운드.

- **asmscan**(S, rustmodern): `ptx-scan`의 호스트 쌍둥이 `tools/asm-scan.sh <bin> [fn]` — objdump만으로 함수별 명령 수·레거시 SSE·VEX·호출·outlined `core_arch` 심볼(인라인 실패 = AGENTS의 "tens of times slower" 함정, 오늘 0/0 확인), `just asm-scan BIN`, 래칫 `tools/ref/asm-shapes.tsv`(oxcpu 전 트리에서 `generate_ds41` 1,688·`gate_e2e` 1,592로 FAIL-first). 선택: `cargo asm --mca`(LLVM 21 타르볼의 `llvm-mca`)로 "이 스칼라 루프가 벡터화되나"에 한 줄 답 — `ops.rs:2345` `tile_units`의 손 계수를 대체. 「Derive first」 표의 "instruction count" 클래스에 호스트 계기가 생긴다.
- 스크럽 한 줄 레시피 셋(XS 각각): `cargo machete`, `typos`, `RUSTDOCFLAGS=-D warnings cargo doc --document-private-items`. `cargo-semver-checks`는 해당 없음(16/17 `publish = false`). 박스 설치 필요(machete·typos·nextest — 네트워크).
- **mutpilot**(M, 박스 시팅 ≤ 30분[유도], 큐 15번): `cargo install cargo-mutants --locked` 뒤 `cargo mutants -p bloomery-threads -p bloomery-sampler --jobs 4 -- --release -- --include-ignored` — 뮤턴트 ≈ 100 + 90, 12 s × 190 / 4 ≈ 10분 + 콜드 사본 4벌 ≈ 15–20분. qdot는 ~1,500 뮤턴트라 안 들어감 → `--file crates/qdot/src/lib.rs --re 'check_row|quantize_col|non_finite'`로 좁힌 둘째 시팅. 산출물 = 잡히지 않은 뮤턴트 목록(비어 있는 게이트 축, §9 2층). `--in-place`는 `--jobs`와 못 쓰므로 임시 사본; 원격 디렉터리에 `.git`이 없을 때 target/ 제외 여부 미확인.

- `ik-ppl.sh`: `KLD_VOCAB`·`TEXT`를 프로필 속성으로(XS), `witness()`·임대 사본 → `lease.sh`(S), `usage()` `sed -n '2,19p'`(XS), stale-build 검사가 작업 트리 diff만·증분 빌드 거짓 양성(바이너리 `build = N (<hash>)` 대 HEAD, `ninja -n`), `--kld` 청크 수 다른 베이스 거부(헤더 오프셋 `cmp`), `.log` 비텍스트(`grep -a`), root가 user 소유 트리에서 `git diff`; `kldpos.py`·`compare.py`를 `tools/ref/`로(numpy는 `/home/user/ft/bin/python3`뿐); `models/deepseek41.sh`에 PPL 깊이 스텝 변형 `d3`(XS); `kld.rs:644` 파일 하나만(XS); `kld_diff | head` EPIPE(XS); `--tsv` 위치별 출력(S).
- 임대 둘째 주인: `justfile` `exact-ref`·`build-exact-forced`·`exact-taps`가 `flock -w 3600` 직접(witness 없음) → `lease.sh`(S); `tools/ref/measure.sh`는 임대 없이 3090 유휴만 기다림(S).
- 러너: `gate.sh`·`gpu-gate.sh`·`host-gate.sh` 상한·rc 논리 세 벌(S); `ab-decode` env 손 전달(XS); `box.sh` env 검증이 rsync 뒤(XS); `gate-1-1` `dequant_ref` 상한 없음(XS); `kvclear_probe`가 box-gc 밖(XS); `depth-ds41.sh` `guard_cpu`의 문턱 50 %는 고른 값이라 실측으로 재핀할 후보(XS); `box.sh:90` rsync 뒤 원격 트리에 커밋 스탬프 파일 → box.sh로 동기화한 모든 트리가 자기 head를 찍음(`bin:` base 팔의 `head=?`를 닫는다, S); `depth-qwen3moe.sh:185` 같은 `head=?` 줄(qwen3route 뒤, XS); `dump-draft.sh:96-117` staging 트랩 없음(XS); `ik-greedy.sh` qwen3moe 프로필 `~/` id 미핀이라 탐침 없음(XS); `generate.rs:98` `Generator::open`이 `Split`을 다시 연다(serve `:120`·chat `:222`가 연 핸들을 넘기면 이중 open 소멸, S); `gguf-inventory.rs:38` `REF_DENSE_GIB` 7.1320은 roofline.md에서 7.4431로 정정된 값("dense"의 정의 판단 먼저, XS) + `docs/v41-inventory.md:1470` 옛 열 이름(`just inventory-v41` 재생성, XS); `nsys-gpu.sh` CPU 샘플링·ctx d+128 고정(XS); `justfile:647` `ptx-scan` 둘째 위치 인자(S).
- 도구 안: `sass_inflight.py:96` 대기 판정 → SASS wait mask(M); `ptx-scan.sh`·`sass-scan.sh` `.oxart` 추출 두 벌(XS–S); qdot 테스트 병렬 출력이 `verdict-diff` DIFFERS(`--test-threads=1`, S); 스캔 배너 바이트 `__shared_mem_N` 순서 정규화(S).
- 사본: `engram-rate.sh:24`·`engram-corpus.sh:42` `BLOOMERY_V41_DIR` 기본값(XS); `prompts.tsv:20`·`models/deepseek2.sh:37` 같은 수열(XS); `gate_e2e.rs:593` `lcg_prompt` u64 정확 대 awk 배정밀도(셋째 id부터 갈림 — 같은 이름 다른 수열, S).
- 덤퍼: 연속 텐서의 logical 사본이 flat과 같은 바이트(세트의 35–40 %, S); 스텝 모드가 전체 캐시 세 벌(S–M); f16·bf16을 f32로 넓혀 씀(S–M); 융합·비융합 두 팔이 적재·프리필 두 번(M); `--tokens` `atoi`(XS); `ref-build-common.sh` RUNPATH → `-Wl,--disable-new-dtags`(XS); `dump.sh:158` `-dirty`만(diff sha256, S), `[foreign-lib]` lib sha256(S), `REF_THREADS_BATCH`(XS); `dump_ref.cpp:616` `on_tensor` 탭 필터 없음(321토큰 배치가 47 GB, S); `dump.sh:175` 실패 `.staging`(fixup3 #13); `chain/ffn.rs:597-613` `FfnTaps`에 라우터 입력·partial sum 핸들 없음(S).
- ⑩ #2455 결함 클래스의 구조적 봉쇄: 제자리 연산 별칭 검사기(`tools/`, S) — 매니페스트에 행마다 데이터 주소·`ggml_nbytes`·src 전부 `이름#occurrence`·`view_of`가 있어야(덤퍼 20–30줄 + 파이썬 60–80줄); `fattn` src[5] `mask_to_idx`·MUL_MAT_ID ids(src2) 열 없음(S).
- **`ptx-scan` columns for instruction shape** (S). Add three columns to the scan table: the entry's instruction count, the innermost loop body's instruction count (back-edge span), and the generic `ld`/`st` count (neither `.global`, `.shared`, `.param`, `.local` nor `.const`). The unsafe program's wave rule needs all three: the unsafew0 pilot's `next_cell` form cut `rms_norm`'s total from 143 to 142 while its apply loop went from 11 to 19 and its one `st.global` turned generic (Mac LLVM 21 over the box's IR). Depot, local and regs did not show it. The counter exists as a script, `specs/wave-m8/reports/unsafew0-box2/loops.py` in the lead's session, and should move into `tools/`. It shares a slot with ledger #20's normalized-instruction-stream md5 column. Add `stacksave` and `cvta.local` counts too: ledger #20's signature of inline helpers taking trait, `&mut` or closure arguments.
- **The move/delete proof passes a rewired operand** (S; the AGENTS.md wording is a user decision, so it stays here until then). The change-class table proves move and delete by an identical `ptx-scan` table, that is equal md5s, and runs `tools/ref/ptx-canon.py` only on rows whose md5 moved. `ptx::normalize` (`crates/gpu-gates/src/ptx.rs`) deletes register numbers before hashing, so `sub.f32 %r3, %r1, %r2` and `sub.f32 %r3, %r2, %r1` share an md5, as do swapped `div` and `fma` operands, a rewired operand and a retargeted branch. A wrong wiring therefore passes as a move. The unsafew0 pilot caught the gap on 2026-09-30 only because `ptx-canon` was run separately: `rms_norm`'s md5 equalled the base while canon found one (harmless) `mul.f32` operand swap. Proposed rule: move and delete proofs require a renumbered body comparison on every row, either `ptx-canon` identical or a renumbered-md5 column in the scan (registers, labels and depots renamed in order of first appearance, `ptx-canon`'s rule; bumps `ptx::DIGEST_METHOD`). FAIL-first: a mutant that swaps one `sub` operand passes today's rule and fails the new one. Until then, a move verdict states the `ptx-canon` verdict beside the md5.

### 코드 모양 (⑧ — 기계 라운드 묶음)

- **`unwrap_or*` 감사**(조용한 실패, slop 조사 C4, 읽기 라운드 S + 고침 S–M). `origin/main` `3750629`의 `crates/*/src`에 `unwrap_or*`가 515곳 있다(`unwrap_or_default()` 51곳; gpu-gates 192, refset 71, model 71, serve 54, gguf 30, gpu 23, 나머지 74). `tools/`와 justfile의 `|| true`는 74곳이다. 곳마다 셋 중 하나로 나눈다. ① 기본값 자체가 계약인 곳(CLI 기본 인자, ik가 같은 기본값을 쓰는 선택 메타 키)은 그대로 둔다. ② 없는 입력이나 틀린 입력을 그럴듯한 값으로 바꾸는 곳은 이름 붙은 오류로 바꾼다. 이미 트리아지에 있는 F12 `first_shard`, `moe.rs:159` `expert_weights_scale`, `host_lock.rs` sysconf 4096이 이 부류다. ③ 판단이 안 서는 곳은 목록으로 리드에게 넘긴다. 분류는 Mac 읽기 전용 라운드 하나로 하고, 고침은 파일 주인별로 나눠 다음 픽스업 묶음에 싣는다. 게이트 절은 ②로 바꾼 곳마다 FAIL-first 하나씩 둔다.
- rustmodern이 더한 것: **`#[expect(lint, reason)]`**(S) — expect 0, allow 209 = 사유 있음 183 + **사유 없음 26**(R16 위반: gpu `too_many_arguments` 20 — `flash.rs:960` 이후 —, model 3, gpu-gates `type_complexity` 1, gguf `non_camel_case_types` 1; 195/207이 `too_many_arguments`, 그중 67은 `#[kernel]`); 계속 발화해야 하는 것(커널 ABI 면제)은 `expect`로, 26곳에 사유, R16을 "allow는 cfg/피처에 따라 발화가 갈리는 자리에만"으로 개정 — 품질 라운드 D `args`와 한 축(`*Args`가 allow를 걷었는지 컴파일러가 알려 준다). 미결: `#[kernel]` 확장 뒤에서 `expect`가 충족되는지(커널 하나에 clippy 한 번). `moe.rs:287` `*offsets.last().unwrap()` → `expect`/fold(R10, XS); `q8f32.rs:65` `f32_lane_partials` safe fn의 호출자 계약 표기(R28, XS); `hc.rs:295-310` `get_unchecked` 24개 → `&[f32; 24]` 한 번 보기(R2, S, ptx-scan 명령 수로 증명; 디바이스에서 배열 변환 지원 미확인). 닫은 것: release 프로필 `lto`/`cgu=1`(이득 ≤ 1–1.5 %[유도], 자 아래; oxide 바이너리 LTO는 `join_codegen`의 `bytecode: None` 객체가 cross-crate LTO에서 어찌 되는지 미검증이라 위험), `panic="abort"`(threads `catch_unwind` 패닉 재생 계약이 무너짐 — 기각), `debug="line-tables-only"`(디바이스 PTX에도 라인 테이블이 붙으니 perf 전용 `[profile.perf]`만), `std::simd`(feature gate 0개, 자동 벡터화·libm 바운드라 0), `assert_unchecked`(ledger §7), 캐시라인 패딩(이미 `DoneMark`·`Lane`·`RowMark`), 타입스테이트(구조체 리터럴이 이미 강제), PGO/BOLT(0…1 %[유도], 도구는 박스에 있음), loom(SeqCst → AcqRel 취급이라 지금 코드로는 거짓 경보 확정, 펜스 변경 = 디스패치 경로 변경, M–L — 09-20 hang 부류를 증명으로 닫을 유일한 길이라 보류 카드로).

- R8 호스트 런처 잔여 열둘(`fused.rs:612`, `moe_fused.rs:201,321`, `q5.rs:1118,1213,1297`, `router.rs:365,423`, `q4k_sel.rs`, `elem.rs:620,665,776`) → `*Args`(ptx-scan 동일, S–M); kernel-entry allow 빠진 엔트리 여섯(lint −6, XS).
- R14: block-RMS 1단계 사본 넷(`elem.rs:285`, `fused.rs:125,307`, `rope.rs:407`) → `#[inline(always)]` 코어(S–M); sel 프롤로그 다섯 벌(`gpu/lib.rs:1308`, `q5.rs:736`, `moe_fused.rs:99`, `q4k_sel.rs:89`, `experts.rs:172`) → `cores::sel_row`(S); 레인 기하 상수 세 벌(`cores.rs:840,933`, `hc.rs`, S); `half_bits_to_f32` 주인 하나(XS); `flash.rs` 런처 8개 변환 블록 중복; `gate_p8.rs:728,751` 타이머 → lib(XS–S); `gate_p10` `kid_*` 꼬리 25줄·`run()` 360줄(M); `ops.rs` 융합 판정 4중 → `fused_cb(ty,k)`(S); qdot 지원 5타입 목록 4중(S); `ops.rs:855` `combine_timed` 클램프 가지 = `ffn.rs:30` `swiglu_timed` 사본(S); `ops.rs:1465,2294` 인라인 k/n(XS); `ffn.rs` `store4` = `hc.rs:337` 사본·`combine_post_at`의 hc 24로드 = `hc_post_at` 중복(S); `q8act_bytes`·`hc_pre_scratch_bytes`·`ROUTER_TICKET_BYTES` 재계산 → accessor(S); `Gpu::fused()` pub(crate)라 조각이 `FusedKernels` 따로 적재(S); 조각마다 모듈 적재(ffn +3.86 MB·attn +1.16 MB, 공유 캐시, M); `glue.rs:304` piece마다 `HcKernels`/`EngramGateKernels` load(S); `lookup.rs:41` `f32_gain`/`f32_tensor` pub(crate)(S); port 창 차단 규칙 둘(`gate_deepseek41_plan.rs:340`, `glue.rs:731` — engram `Hash` owner, S); `engram_row_bytes` owner 둘(XS); `glue.rs:261,627` row bytes 직접 계산(XS); `dispatch.rs:81` 96열·무검사 곱 넷·`Q8Blocks32::new` 상한 비대칭·`route_ref` `type_complexity`·`qdot/src/lib.rs:268` 도달 불가 arm·`parse_ik_dot_dump` 텐서 이름 버림·`threads/src/lib.rs:374` 스레드 이름 15바이트(전부 XS).
- unionhost 보고: `tests/ds41_host.rs:99-215` `Set`이 `tests/common/v41set.rs`와 중복(R14, S); `ops.rs:2518` collapsible-if 기준선(XS); `bench_v41_host.rs` `token()`의 `let xs: Vec<&Tensor2>` 층 시간 안 할당(XS, `blocks()`와 같은 부류).
- engram: `crates/engram/src/lib.rs:35-38` 낡은 "엄격한 리더" 문장(XS); blocked n-gram 규칙을 `Hash::map_window`로(~25줄); `layer_ids`·`head_count`·`key_length` 겹쳐 읽기를 plan 게이트에서 맞춤(~6줄).
- `PlacementError`가 V4.1 파일 읽기 전반의 오류 — 이름 바꾸거나 `ModelError`로(R9, 오류 열거형 셋); `moe.rs:159` `expert_weights_scale` `unwrap_or(1.0)`(ik 확인 뒤 걷기, XS); rustdoc 경고 28건 래칫 없음(S–M); `model::probe` → `instrument` 개명, 커널 모듈 `pub` 52개 가시성, exact_ref 재역양자화 캐시; `ops.rs:592` `ShardTensor::file` Split 지문(XS); `moe.rs:680` `Vec<GroupInput>` 스택 배열(할당 래칫 라운드, XS); V2-Lite `(Gguf, TensorInfo)` 짝 → `ShardTensor`(M); Q4_K/Q6_K 커널 `needless_range_loop` 넷·Q4_K 에뮬레이터 `neg_multiply`(lint −5, 비트 게이트 + A/B, XS–S); mechlint 핫 패스 6줄은 V4.1 호스트 티어가 그 경로를 타는 라운드에서; `elem.rs:177` "no fused multiply-add" 문서가 PTX와 다름(XS); `cores::q3k_row_dot` R28(XS); `q4k_gemv`·`_sel` launch contract에 `4 * iters >= n_sb`(S); `arch/qwen3moe/proj.rs:99,156` m > 1 열마다 `q4k_row_dot_1col` 재실행 되돌리기(~20줄 + A/B, S); `q8f32.rs:657,704` `gemv_lane_sums`/`store_sums` = `dense.rs` 사본(−60줄, S); `ds41_q3k_gemv_heads_mcol` 80 regs `col_stride` const generic(M); `tensor.rs:157` `Q8Act` m ≤ 8 상한 타입 묶임(XS).
- V4.1 GGUF 머리를 두 번 읽는다: 빈 여섯(`bloomery_chat.rs:246`, `bloomery_serve_ds41.rs:179`, `gate_load_v41.rs:208` 등)이 계획용으로 `PlanInputs::read`를 부르고, 로드 때 `gpu-deepseek41/src/body.rs:198`이 다시 읽는다. 계획이 읽은 값을 body에 넘긴다(S, fixup3 11번의 남은 절반).

### 문서 (XS)

- 박스 참조 트리의 상태 한 줄(`facts.md`): mistral.rs는 `d5ae0f1`에 우리 PR [#2430](https://github.com/EricLBuehler/mistral.rs/pull/2430)(열림)의 5줄 패치가 커밋 없이 얹혀 있다(`mistralrs-quant/src/gguf/cpu.rs`, 파일 시각 09-17). 이 트리를 `d5ae0f1` 원본으로 인용하는 라운드는 수정본을 읽는다. exllamav3는 `0740edc`에 추적 안 된 시험 파일 하나가 있다(hosttier 09-27).
- 공개 비교용 사실 한 줄(cpugemm-lit): mainline의 MUL_MAT_ID CPU 경로에는 GEMM이 없다 — Q3_K는 (행, 열)마다 `vec_dot`, 재패킹 Q4_K는 활성 행마다 gemv(`ggml-cpu.c:1525`, `repack.cpp:4497-4513`); ik는 Q3_K에서 우리와 같은 열 타일이고 행 인터리브는 `_R4`/`_R8`·nrc_y ≥ 32뿐. rig-log의 ik 165.8 대 llama.cpp 104.6이 여기서 온다.
`docs/oracle.md:81`(상태 입력과 정수 입력이 같은 첫 접촉자), `:52`(덤퍼 콜백은 비융합 CPU 경로, `argmax_ref.cpp`는 융합), 운영 규칙 한 줄(시뮬 참조는 매니페스트 `# build`의 박스 트리, 맥 체크아웃 아님); revisit이 짚은 낡은 곳 — plan 「지금」 DSpark 유도의 합집합 가정, E19의 r = 1.21·1.29(목록 뒤 1.52), `dsread-report.md:99` bf16 token_embd 가정, `v41-placement.md:361` 300 W, `gpu-design.md:9,37` "A6000 금지", attention 전부 Q8_0 서술, 64개 목록은 n_l > 64에서 (a)를 거부; `experts.rs` 문서 "whose weights are q8_0".

### 업스트림 후보 (MUL-7; 제출 전 FAIL-first·중복 점검, 한 레포에 열린 PR 1–2개)
- **ik 지금(09-28 오후).** 열린 우리 PR은 [#2554](https://github.com/ikawrakow/ik_llama.cpp/pull/2554)(비드래프트)와 드래프트 #2507 둘이다. #2554는 비스트림 응답이 UTF-8 문자 중간에서 끝나면 `res_ok`의 strict `json::dump()`가 던져 HTTP 500이 나는 결함이고, #1134 회귀다. `res_ok`와 `/detokenize`를 `safe_json_to_str`로 바꾼 두 줄이다. FAIL-first는 박스 CPU 빌드 둘에서 봤다(rig-log 09-28#ik-resok-utf8). 후보 여섯의 순위 조사(라운드 `ikrank`, 보고 사본 `specs/wave-m8/reports/ikrank.md`(세션 밖))에서 나머지 다섯은 낮음이다. `dsv4_append_zero_row`, split-K sink 누락(`iqk_flash_attn.cpp:403,455`, DSpark 드래프트 FA만 도달 미확인), `ple_eos_token_id`, perplexity 불일치 넷은 stock 경로로 출력이 바뀌지 않아 #2437처럼 닫힐 몫이다. 드래프트의 target `-ot` 상속은 속도만의 문제이고 #2366에서 설정 문제로 닫혔다. 다음 후보 둘: `-draft "<args>"`로 준 `-ot`·`--override-kv`가 드래프트에 먹지 않는다(target에 `-ot`가 있으면 종결자 뒤에 붙어 로더가 못 봄, `common/common.cpp:762-766`·`common/speculative.cpp:2025-2033`, 2–4줄, 중간). 채팅 EOS 경로의 잘못된 UTF-8 500은 #2554가 못 닫고 mainline #29161(M) 포트 몫이라, #2554 머지 뒤 이슈 한 줄로 둔다. #2554가 열려 있는 동안은 새 비드래프트 PR을 열지 않는다.
- ik `src/llama-hparams.cpp:2423` 주석은 GLM의 SwiGLU clamp를 "SiLU 앞"이라 적지만 커널(`ggml/src/ggml-cuda/unary.cu:80-82`)은 SiLU 뒤에서 자른다. 우리 `experts.rs:19-22`는 커널 규칙을 따른다. 주석 한 줄이라 가치는 작다(XS, 중복 점검 뒤, 열린 PR이 한둘 아래일 때; specdesign 09-27).
- ik `common/common.cpp:3310`의 `-ncmoe` 도움말은 "the first N layers"를 CPU에 둔다고 하는데, 단일 장치·ATTN·GRAPH 분할 경로(`src/llama-load-tensors.cpp:279-288`)는 마지막 층부터 센다(hosttier 09-27, 코드 읽기만). 제출 전에 적재 로그로 어느 층이 CPU에 가는지 실측하고(FAIL-first), 중복을 점검한다. 도움말 한 줄이라 가치는 작다(XS).

- cuda-oxide: `CARGO_ENCODED_RUSTFLAGS` 패스스루가 config rustflags를 가림(nvlabs-ledger §6) — 경고 또는 합치기 제안 이슈; cargo-miri의 처리를 형제 선례로 먼저 본다. `Assume` 버림(§7)은 낮은 우선순위.

**2026-09-25 사용자: 오늘은 새 업스트림 PR을 만들지 않는다**("지금 이미 너무 많이 열려있네"). #2522 ready 전환, CED ik PR, 원장 26(`lshr` ICE) 모두 다음 날 이후로 — 열린 PR의 반응만 본다.

- ik(열린 PR 현황은 위 줄; #2520·#2528 09-24 머지; **#2522 머지 09-25**(ikawrakow; rig-log 업스트림 표에 기록됨)(09-25 ikdspark: 리베이스 `20f7a72e` 깨끗, V4 드래프트 등식 성립 — main·PR 본문·드래프트 통계 바이트 동일, V4.1 공개 파일 수락 58.1 %/43.5 %; 다른 기여자가 09-21 #2438에서 V4.1 PR 보류를 요청했고 그 후속 #2512가 리뷰 중·파일 넷 중 셋 겹침 — 그때 커밋 메시지의 혼합 파일 수치도 교체, 제안 문구 rig-log 09-25#ik-dspark-not-lossless 근처 보고 사본 `scratchpad/ikdspark-report.md` §7) · [#2507](https://github.com/ikawrakow/ik_llama.cpp/pull/2507) idxkey — PPL 상승 원인 미규명): **ik DSpark가 탐욕 출력을 바꾼다**(V4.1 7/20·6/20만 같음, V4 경로도 — 이슈 후보, 수치 대 체크포인트 되감기(`src/llama-dsv4.cpp:1353-1372`) 가르기 M; 공개 비교표에 한 줄); 드래프트 SwiGLU clamp 미적용 확정(코드 독해: `llama-hparams.cpp:2059-2062`가 값을 읽고 `llama-model.h:671-676` `swiglu_limit()`이 arch만 봐 dflash에 0 — 참조 model.py·exllamav3는 드래프트도 clamp, V4·V4.1 둘 다; FAIL-first는 수락률 A/B, S, #2512 뒤); 변환기 target_layers 한 층 어긋남(V4.1 참조는 target 층의 입력, V4는 출력인데 `llama.cpp-v41/conversion/deepseek.py:1034`는 둘 다 `layer + 1` — mainline llama.cpp #28696 후보, 가설, XS); DSpark 드래프트가 target의 `-ot`를 물려받는다(`common/speculative.cpp:2030-2036`, V4 드래프트 expert 9.8 GB가 조용히 CPU로, S); 한국어 프롬프트 200토큰 뒤 HTTP 500은 원인을 찾아 #2554로 냈다(아래); V4/V4.1 `weights_sum` 0/0(iknan — 디버그 경로 전용 NaN + 다른 아키 비트 변화라 **보류**, 패치 `/home/user/ik-nanfix`; 열린 PR이 줄면 이슈 하나로); 드래프트 SwiGLU clamp 없음(`llama-model.h:665` `swiglu_limit()`이 dsv4일 때만, 드래프트 arch `dflash`; FAIL-first S); 드래프트 블록 causal 마스크(`llama-dflash.cpp:718,746`; model.py·exllamav3는 비인과 — 의도일 수 있음); `ggml-alloc.c` 제자리 쓰기 경고 env(~20줄, #2507 부류 봉쇄); `dsv4_append_zero_row` 실제 행 × 0(inf·NaN 전파, `ggml_fill` 2줄); `INDEXER_TOPK` op 이름 없음·`:1321` 이름 덮음(XS); `iqk_flash_attn.cpp:403,455` split-K 두 분기가 sink를 버림(증상 없음, S); 후보 사전필터(`candidate_source_layer_id` 20) 미구현 — 16K 넘는 긴 문맥 덤프 뒤(M); `ds4_build_engram` bf16 게인 스텝마다 GET_ROWS(~10줄, 작음); `llama-perplexity` 작은 결함 넷(n_ctx·n_vocab 불일치 경고만, `kl_divergence()` void, 쓰기 실패 무시, `:1954` rms 0); `add_cpu_buft_overrides` 로그 `CUDA_Host`(조사 S); `iqk_bucket_topk` 반올림 불일치(FAIL-first 먼저); `llama-perplexity`의 청크마다 `dsv4_build_raw_mask_view: Oops(KQ_mask_swa)` 출력(별건 후보).
- ik: V4.1 16,384 위치 너머를 마스크 없이 계산한다(`src/`에 candidate가 없다). 메인라인은 그 자리에서 컨텍스트를 자르는데 ik는 조용히 다른 모델을 계산하는 셈이다. 자르는 것도 한두 줄보다 커서 트리아지로 둔다. 우리 R3(파생 트리의 마스크)가 PR 초안이 된다(candmask-design §4).
- mainline: jinja 음수 step 슬라이스 — **패치 준비 끝(09-27, 라운드 `jinjaslice`, `~/repo/upstream/llama.cpp` 워킹 트리, 미커밋)**: #24580이 남긴 두 경우(`a[-10::-1]`이 `[0]`, `a[3:-1:-1]`이 `[3,2,1,0]`; Python은 둘 다 `[]`). 코드 3줄 + test-jinja 케이스 4개, FAIL-first 4/4, jinja2 3.1.6 대조 9,072 템플릿에서 불일치 180 → 0. **제출은 사용자 몫이다**: llama.cpp `CONTRIBUTING.md:25,35`와 `AGENTS.md:47,92,99`가 AI가 쓴 이슈·PR 본문·커밋 메시지·답글을 금지하고, 에이전트가 PR을 여는 것을 거절하라고 적는다(위반 시 밴) — 재현 이슈를 먼저 사람이 쓰고, 커밋은 사람이 요청할 때만 `Assisted-by:` 트레일러로. ik는 #24580 이전 상태라(음수 step이 start·stop을 무시) mainline 머지 뒤 둘을 함께 옮긴다.
- **ik: DSpark(DSV4 서명 DFlash) 드래프트가 SwiGLU clamp를 안 건다 — [#2546](https://github.com/ikawrakow/ik_llama.cpp/pull/2546) 머지(09-28, ikawrakow)**, 한 줄(`!hparams.dflash_dsv4`). V4.1에서 clamp가 걸려 20개 중 16개 프롬프트의 드래프트가 바뀌지만 n_max 3 수락은 58.1 → 58.3 %(+0.2 pp [−2.2, +2.1])로 그대로라 이득은 주장하지 않았다. V4 드래프트는 이 프롬프트들에서 clamp에 한 번도 닿지 않았다(rig-log 09-27#ik-dspark-clamp). 라운드가 본 ik 쪽 개선 셋(보고만): `llama-build-context.cpp:1214` split-graph 경로에서 shared expert가 routed 한계를 받음(지금 파일은 두 값이 같음, XS); `unary.cu:71` 대 `:80-82` limit 0 커널과 limit 커널의 식 순서가 달라 비트가 갈림(XS); `common/speculative.cpp:2030-2036` 드래프트가 target의 `-ot`를 물려받아 V4 드래프트 expert가 CPU로 감(S).
- cuda-oxide(장부 `docs/upstream/nvlabs-ledger.md` 1–23): 함수·식 단위 FP 수축 제어 없음·`{mul,add}_rn_f32` 호스트 `unreachable!()`(17, 기능 요청); PTX를 트리 루트에 씀(XS); 공유 백엔드 캐시 `.so` 제자리 재빌드로 다른 트랙 rustc SIGBUS(가설, 원자적 rename); PTX 모듈 머리 정적 심볼 번호가 host 변경에 움직임; `DynamicSharedArray … shared_mem_bytes` 경고 출처(XS). Nsight Compute 2026.2.1 `derived__local_spilling_requests_pct` 분자 = 분모(코드 독해).
- ik `ggml/src/ggml-cuda/topk-moe.cu:86-101`: butterfly에 인덱스 동점 규칙이 없다. 정확히 같은 값이면 expert가 빠지고 `ids[k]`에 경쟁이 생긴다(S).
- ik `ggml/src/ggml-cuda/argsort.cu:571-575`: 프리필의 분할 정렬이 안정 정렬이 아니다(S).
- ik `src/llama-hparams.cpp:775`: `ple.eos_token_id`가 조용히 0이 된다(S). 조용한 실패다.

### serve (propsengine 남긴 것 — 템플릿 정리 라운드 하나)

`template.rs:1334` 필터 인자·`:1124` kwargs 버림(`tojson(indent=2)`, `split(',', maxsplit=1)`, S); `:846` `render_py` 리스트 JSON 대 Python `str()`(S); `:16-18` 키 정렬(`preserve_order` 없음 — `tool | tojson` jinja2와 갈림, M); `split()`/`strip()` 공백 판정 U+001C–1F(XS); `bind.rs` `class_of`가 EngramDense를 `ngram`으로(toktape 안 읽힘; `active_bytes_per_token`을 `Row::read_bytes` 장치별 합으로, S); `/props` `engine.args` 비밀 플래그 가림; `gate_ds41_serve.rs:472` R24(S); `Generator::prefill`이 qwen3moe `prefill`을 안 씀(`bind.rs:292`, 프롬프트 2–3×[유도], S–M).

### Qwen3-30B-A3B (qwen3fast 지도, `research`; E28 실측 rig-log 09-24#qwen3-30b-a3b-e28)

- 바닥 2.67 ms(1,919.6 MB @ 720 GB/s), 오늘 4.855 ms = 55 %: 바닥 + 큰 커널 적자 0.52 + 작은 커널 ~1.05 + 노드 틈 0.56. 순서 ① `qwen3route` be05ad7(K1 착륙, 재유도 −43…−80 µs/스텝 → 208–209 tok/s[유도] — 시팅 6의 `bin:` 팔로 잰다; K4 커널 착륙·미배선; K5 설계만: 문맥 전체 rope 표 16 MiB[유도] + 토큰 반은 `head.rs`·`model.rs` `refresh` 변경, rope 행만으로는 스텝당 H2D 한 번이 남는다) ② `qwen3fuse` 착륙 `ae046aa`: K4 배선 + (d) 라우터 안 norm·(c) gate·up 안 q8_1·(a) o_resid 프롤로그 q8_1, 653 → 508노드, greedy 덤프 48개 md5 = base; 예측 −0.21…−0.38 ms → 223 tok/s[유도] — 시팅 Q3F. (b)는 (d)와 택일, (e)는 `rope_neox.rs:141-160` 트리가 코어가 아니라 정지. 원래 계획(참고): K2 653 → ~410노드(M, 238–250) — **K4 배선부터**: `head.rs` 접근자 하나(`scratch_mut() -> (&Q8Act, &mut logits, &mut token_out)`), `model.rs:845` `head.token()`, e2e `logits_to_host()`, `NODES_CHAIN` 653 → 652 ③ `qwen3bw` K3 큰 커널 대역(down `_sel` K=768 꼬리 경로 24/32레인 `cores.rs:307-350`, M, 253–270) ④ `qwen3spec` m행 검증 그래프화(`prefill.rs:175` eager) + 합집합 + EAGLE-3(L) ⑤ IQ4_XS ⑥ 메가커널(3.30–3.55 ms). 기각: L2 퍼시스턴스, Q4_0, 0.6B 드래프트(α 0.56–0.62). 공개 비교는 투기 대 투기(mainline에 EAGLE3·DFlash).
- qwen3fuse 남긴 것(다음 Qwen3 라운드 후보; attention `norm_quant`를 qkv 프롤로그나 마지막 블록 티켓으로 접는 안은 버렸다 — 둘 다 대역 묶임 그리드에서 +0.13 ms씩 졌다): `rope_neox.rs:141-160` 헤드 norm 트리를 `pub(crate)` 코어로 → (e)가 열린다(S–M); `flash_gqa.rs:670-735` merge 에필로그에서 q8_1(−48노드; (a)는 되돌렸으니 이제 이득은 노드 값뿐 — 접기 행으로 먼저 산수, merge 그리드는 가중치를 읽지 않아 (a)와 다르다, S–M); Q6_K 값 gemv 24층 별도 런치(`dispatch.rs:239`) → qkv 안 행 타입 분기 −24노드(M); down `_sel` + combine 마지막 도착자 합산(exllamav3 커널 B 모양, −48, M, crate 루트 경계); `elem.rs:179-221` `rms_partial_sq`가 k = 2048에서 종속 로드 꼬리 루프(로드만 묶으면 비트 동일, XS–S); ticket 패턴(fence + sync + fetch_add AcqRel + volatile) 여섯 벌 → 공용 코어(S); `head.rs` `enqueue`가 기본 꼬리로 `enqueue_with_tail`을 부르면 12줄 중복 제거(XS); 게이트 헬퍼 `quantize`/`upload`/`q8_equal` 세 바이너리 중복 → `gpu-gates/src/qwen3moe.rs`(XS); `DynamicSharedArray` 빌드 경고(base에도 있음, XS). 새 디바이스 관용구 둘(`SharedArray` 위 `DisjointSlice::from_raw_parts`, `core::slice::from_raw_parts`) — 이 핀에서 smem·spill 0·비트로 확인.
- q3unfold 남긴 것: `scratch.rs:83` `act_attn` doc 없음(XS, 다음 fixup); Qwen3 c_node를 nsys에서 바이너리별 (재생 주기 − 커널 합)/노드로 한 줄(q3unfold 역산 0.37 µs, 스펙이 쓴 0.66, 「모델」 표의 V4.1 빈 그래프 0.852 — 셋이 다르다; A/B가 nsys 예측보다 두 번 연속 크게 움직인 까닭도 이 줄이 가른다, 시팅 XS). `gate_up_row`·`GateUpShape` 되접기는 버림(호출처 하나가 됐지만 인라인하면 남은 커널의 PTX md5가 바뀌고 얻는 것이 없다).
- **v4quality**(S, v4 사슬의 v4comp·v4body 앞; `quality-v4meta` 보고 `docs/research/quality-v4meta-report.md`): ① V4 파일의 V4.1 전용 텐서(`exp_probs_b_vl`이 `Role::Unread`, `engram_wkv`·`engram_k`·`engram_q`가 engram 역할로 카드에 실림)를 `no_foreign_tensors`에서 이름으로 거절(`hparams.rs:765-808`, `roles.rs:44-50`; 지금은 `PlanInputs::read`의 전체 거절 뒤라 안 닿지만 v4body가 걷는 순간 조용한 수용) ② `LayerKind`의 불가능 조합(`stream`·`dense` 둘 다 Some, `hash_routed && !routed`, `index_keys && index_compressor`)을 enum 셋(`Attends{Window,Selected,Whole}`·`Ffn{Dense,Routed,HashRouted}`·`IndexKeys{None,Projected,Compressed}`)으로(R5, `hparams.rs:346-378`) ③ `row`·`fail_if_bad` 셋째 사본을 `tests/common`으로(R14, `deepseek4_meta.rs:52,61`) ④ 거절 판정 `CardFormat::of`(`place.rs:110`) 대 배치 `of_routed`(`placement.rs:366`) — IQ3_XXS/MXFP4 항목은 정확성이 아니라 성능 한계의 거절임을 문구에 ⑤ XS 묶음: `capacity()` 재유도 대신 플래너 값(`deepseek4_meta.rs:385`), `hw_deepseek4_plans` 두 계약 분리, 죽은 `names::indexer_compressor_norm`, `DEEPSEEK4`·`deepseek41_model` pub(crate), `gathered_rows` 문서에 HashTable, Display "194 feature(s)" → (층, 기능) 쌍, `hparams.rs:699` `unwrap_or(0)` 사유 문구, `check-arch.sh` 접힌 이름을 `tools/ref/models/*.sh`에서 유도, `host.rs:24`가 `hash_routed`를 안 봄(v4body 스펙에 적을 것), `From<ModelError>` 문맥(R11). 짝 없는 텐서(`_kv` 없는 `_gate`/`_ape`) 거절은 LOW(기형 파일).
- hoststream-design 스펙 밖 항목(09-25 밤): `batch.rs:478` 카드 버퍼 용량이 호스트 호출 폭(`UNION_MAX_COLS`)에 묶임(S, hoststream ①에서 푼다); `workstation.rs:49` 여유 1 GiB를 계획이 한 번도 안 씀(E8 1.29 GiB 유휴) → 프리필 항으로 계획에(S); 스펙의 "≈ 3 ms rest"는 43.8 ms 안에 이미 든다((71.8 + 43.8) × 40 = 4,624 ≈ 실측 4,626 ms, XS 문서); `hybrid.rs:1455` NaN 채움은 xview.
- 러너 큐(09-25 밤, recal): **공개 pp 행의 프롬프트가 `lcg_prompt`(난수 토큰, `tools/ref/lease.sh:205`·`depth-ds41.sh:19`)라 실제 텍스트를 대표하지 않는다** — 호스트 슬롯이 prose의 2.4배. `corpus-prose.ids` 프롬프트 팔을 depth-ds41에 추가(S)하고 README 표에 프롬프트 종류를 적는다. 같은 이유로 ds41bulk의 카드 expert 통합 읽기(슬롯별 `_sel` → expert별)는 prose에서 층·배치당 59–70 ms 대 호스트 42 ms[유도]라 hoststream보다 먼저 오는 레버다.
- 시팅 큐 추가(09-25 밤): **DRAM 겹침 프로브**(hoststream의 유일한 미닫힘 항, 약 5분, GPU 불필요, 임대 안): `bench_v41_host union:4x8u0.125` 옆에 매핑→pinned NT 복사 채움 스레드 둘(SMT 형제) + pinned를 26 GB/s로 읽는 DMA 흉내 리더 하나; 예측 채움 ≥ 26.3 GB/s 유지, union 감속 4–10 %[유도]. ee의 q3ubatch 시팅 뒤.
- ringstage 남긴 것: `ds41_attn_seg_stage` 8 B 스필은 핀으로 받는다(프리필 전용; 근본 해법은 `crates/gpu/src/flash.rs:411` `mma_segment_walk!`가 키마다 행 포인터 식을 받게 — V2-Lite PTX 바이트 동일 확인, S, 프리필 타이밍이 생기면 값을 매긴다); `gpu-deepseek41/src/attn.rs:188` `limit = count.min(src_keys)`가 링 높이를 넘는 카운트를 조용히 자른다 → fault(`crates/gpu`에 site 신설, XS–S, 다음 fixup — 조용한 실패); 등록의 미시도 대안 둘(MAP_PRIVATE RW 매핑을 flags 0으로, `pageable_access=1` HMM으로 커널이 매핑을 직접 읽기)은 hoststream 스펙에서 먼저 산수.
- a5gemm 남긴 것: `GemmAct`가 q3/q4/q6 세 순열을 다 기록(`gemm.rs:1377-1379`, 활성 쓰기 3배, quantizer에 q6 전용 모드 — 공유 커널 게이트 동반, M); dense 작은 T 그리드(16·⌈T/64⌉블록, split-K 또는 BM 64, M); route 채우기가 워프 하나(`gemm.rs:1050` 부근, T 512에 68.6 µs, S–M); A 조각을 한 스텝 앞에서 읽지 않음(디코드 매크로 `@load`, A6000이 예측을 10–25 % 밑돈 1순위 용의자, M — qwen3prefill 전에 값 매김); `Q8Act`(64열)와 `GemmAct`(4096열) 통합(S); 원장 26 `lshr` 폭 ICE — 업스트림 후보, cuda-oxide #1329 뒤(한 번에 하나).
- **품질 리뷰 ds41batch**(09-25, 대기 창 라운드 `quality-ds41batch`, 원문 `docs/research/quality-ds41batch-report.md`, 37건): 심한 둘 = `chain/attn.rs:1617-1637` `staging_view`의 수동 반납이 `enqueue_staged(..)?` 오류 경로에서 빠져 `Arc<CudaContext>`가 샘(ds41ced에도 그대로), `draft/stage.rs:17-76` `View`에 Drop이 없어 창마다 참조가 샘(enqueue당 5개) — 둘 다 「창 해제 사본 7벌」 부류. 라운드 컷: **A `window`**(R14/R28, 비트 중립, ds41ced 착륙 뒤): `tensor.rs`의 `window()` 옆에 Drop 가드를 가진 `Window<'a,T>`/`WindowMut` 하나 — span.rs Drop 둘·attn `View`·stage `View`·`PartedBuffer`·`DeviceTensor::window/release`·body.rs:369·weights.rs:344를 그것으로, `release` fn 삭제; 증명 ptx-scan 동일 + step 1169/skew 2338/prefill/e2e + 같은 임대 A/B(창 생성이 디스패치 경로) — M. **B `layout`**(R14, 비트 중립): m==1 직접/아니면 raw+transpose 사본 4벌(`glue/batch.rs:264`, `ffn/batch.rs:926`, `attn.rs:1768` `project()`), `TransposeKernels` 세 번 load → 한 소유자, row-major 부분 오프셋 손계산(`attn.rs:1483,2015,2149`) → `RowMajor<N>::part(i,m)`, 토큰-major 창 `span(.., at*s4, m*s4)` 15번·cuts 루프 6번 → `Chunk{k,at,m,first}` 이터레이터, `q8act_bytes` 세 벌 → `Q8Act::device_bytes()`, `b = 4*(i/n)*n + i%n` 세 번 → const fn, `slots <= 8` 리터럴 두 벌 → `Q8ACT_MAX_COLS` 공개 + const assert; 증명 ptx-scan 동일 + prefill 비트 + pp512 A/B — S–M. **C `pubcrate`**(R13, 컴파일러 판정): `FfnBatch`·`ChunkIo`·`JoinIo`·`GlueBatch`·`PromptRows`·`StageIo`·`TransposeKernels`·`enqueue_layer_staged`·`enqueue_router_into`·`card_sum_elem`·`join_elem`·`span_mut`·`prepare_union`·`pub use CHUNK`는 크레이트 밖 호출 0 → `pub(crate)`, 드러나는 dead_code(`FfnBatch::cap`) 삭제 — S. **D `args`**(R8): 호스트 런처 `allow(too_many_arguments)` 새로 5개(`router.rs` `enqueue_router_into`·`launch` 9인자, `attn.rs:1297`, `glue/batch.rs:186`) → `RouterArgs`, `StageIo`는 `AttnIo`의 Option; R12 분할(`enqueue_layer_at` 333줄, `enqueue_batch_chain` 215→ds41ced 256줄, `enqueue_batch_shadow` 156줄)은 B 뒤 — S. **XS는 fixup5로**: `span.rs:111` `// SAFETY: as in span`(R1 아님), `ffn/batch.rs:563` unsafe 블록 하나에 dtoh 셋, `:349`/`:267` 블록 하나에 연산 여럿, `unsafe fn` 셋의 `/// SAFETY:` → `# Safety`(R3), `prefill.rs:55-61` `CHUNKS_MAX = T_MAX/CHUNK + 1`에 `T_MAX % CHUNK == 0` const assert 없음·`chunks()`의 `u/CHUNK + 2`와 경계 불일치·`cuts.len() > CHUNKS_MAX`는 이름 없는 패닉, `ffn/batch.rs:823` 등 `THREADS/32`·`6`·`24`·`4` 리터럴, `with_rows`의 `rows`가 세 뜻(R5), u32/usize 왕복(`prefill.rs:128…`), `transpose.rs:78` `rows * m` `checked_mul`, `chain/ffn.rs:1469/1507` lazy insert 두 벌, `bind.rs:480-486` `Generator::prefill` 검사 복제·`generate_ds41.rs`의 `passes` 재유도, `prefill.rs:474,531` 빈 cuts → 위치 0(ds41ced `:633/:695`), `attn.rs:1662` `rows == 0` 거부보다 clamp가 먼저(ds41ced `:1788`), `prefill.rs:358-371` 문서와 검사 불일치(`u > T_MAX`만), 게이트 `:507,511` 표에 없는 층이 빈 md5로 통과·`f32::max` fold가 NaN을 버림(R23)·`:285` 폭 역산, `prefill.rs:38-41` 계획 문장 주석, `prefill.rs:269` 배치마다 `chunks()` Vec. **결정(리드)**: (a) `hybrid.rs:1429` 비유한 x → `out.fill(NAN); Ok` 대신 이름 붙은 오류(사용자 규칙 「둘 다 정의된 출력 대 이름 붙은 오류면 오류」; 배치 경로는 카운터가 없어 비용 0) — fixup5 ④와 합침; (b) 배치 중간 오류의 history 선행은 ds41ced `take_back`이 닫음; (c) `LayerWeights::resolve`가 청크마다 두 번(배치당 64×43×2회)은 union 그늘 아래라 값 0 — 트래커만, `ds41overlap` 뒤 카드가 그늘에서 나오면 층당 한 번 호이스트(S); (d) `FfnBatch::serve:584` 8 MB 복사의 원인은 `Tensor2`가 `Vec`을 소유하는 것(`model/moe.rs`, ee 트랙) — ee 정정: 복사는 union 앞 호출 스레드 직렬이라 그늘이 아니고 층당 0.5–1 ms(union의 ~1 %)[유도]; 레버는 `experts_union_into`가 빌린 열 창(`&[f32]` + ne0/ne1)을 받는 것, 호출자 서명이 같이 움직이므로 ee 카드 `xview`(S, 두 소유자 한 커밋)로. **R4 비동기 복사 헬퍼**(`sys::cuMemcpy*Async` 원시 호출이 `ffn/batch.rs:626`, `hybrid.rs:972`, `graph.rs:518`, `lib.rs:1875`, `glue.rs:552` 다섯 곳) → `bloomery_gpu`에 pinned↔device unsafe fn 한 쌍(S) — `graph.rs`·`lib.rs`는 두 리드 공유 파일이라 소유를 정한 뒤. 목록 밖: `ffn/batch.rs:400,730,808` `enqueue_norm_quant`가 청크마다 두 번(값을 먼저 유도), `hybrid.rs:1273` `host_mut`가 `&mut H`를 통째로 엶 → `prepare_batch()`(XS), `attn.rs:1409-1456` norm 분기 두 쌍 본문 동일(XS), 게이트가 Split을 두 번 엶·`T_MAX_TOKENS` 별칭·`feed_mode` 두 번 계산(XS). lint 예상 167 불변[유도].
- **fixup5 착륙 `7928a0f`**(09-25 밤; 리드 묶음 49 + 리베이스 뒤 14 재실행 전부 rc 0, lint 167 → **144**): 폴트 사이트 마스크(워드 0 최소값 + 층별 `red.or` 마스크, 리드백 `[tokens.., word, sites]`, `Fault { layer, code, sites }`·`Fault::at`, 아키텍처별 step 순서 표 + 단위 시험), 테이블 밖 id → NaN 행(embed ×2, markov), `ds41_ffn_handoff`·`q5_0_gemv_sel`·`moe_fused`의 조용한 건너뜀 → `ExpertId` 발사(HOST만 조용), V2-Lite hybrid `card_sel` 슬롯 목록(층당 런치 +1, `gate_hybrid` +2r), `gate-gpu-ds41-long` free arm이 파일 EOS에서 멈춤 + 리드가 prompt 7로 이동(ik 64 id, EOS 없음; 생성 0번째에서 margin 0.41 < 1.5로 갈려 ik 비교는 거기까지, 330토큰은 seam·eager·붕괴 검사), `tests/common` 6분할(매니페스트 trailer·model·타입·bytes 검사, 나쁜 id panic), `Generator::check_feed` 단일 소유. 남긴 것(fixup6 후보): `_sel` 런처가 스텝 안에서도 `LAYER_NONE`으로 발사(층 sink 받게, M); q8f32 R28 표시(ee `router.rs` 호출 2곳); `moe.rs:287`(ee); `hybrid.rs:1455` NaN 채움(xview); `hybrid.rs:1629` 모르는 id를 host로 보내 MissingTensor가 ExpertId보다 먼저 보임(S, ee).
- **fixup7 후보 — V4.1 호스트 거부의 회귀 케이스**(09-26 00:0x, ee의 q3fix2 항목 4가 넘김): q3fix2가 V4.1 배선 두 줄(`body.rs` `hybrid.watch_fault(gpu.fault_word())`·`ChainBody::take_host_refusal`)을 함께 착륙시키지만 그걸 고정하는 케이스가 없다. `gate-gpu-ds41-faults`에: ① batch — 프롬프트 한 열의 residual에 NaN을 심어 그 층에서 `serve_batch`가 카드 `Fault`(층 ≤ L)를 돌려주고, 그 열만 NaN·나머지 열 비트 동일 ② step — 한 층 eager에서 호스트 거부가 카드 폴트 이름으로 나온다. FAIL-first: 두 줄 없는 트리에서 batch는 `Ok` + NaN 열, step은 호스트의 provisional `Protocol` 오류(S).
- **fixup7 추가 — `UnionScratch` 슬롯 예산**(09-26 08:2x, ee가 uniondispatch `9626c7f` 착륙 때 넘김): `Ds41Host`가 `UnionScratch`에 n_used를 아는 슬롯 예산을 넘기면 스크래치가 173.3 → 130.7 MB, −42.6 MB[유도](`chain/ffn.rs:1568`·`:1606`). 조건: 예산은 한 호출의 host 슬롯 수의 증명된 상한(T × n_used 이하)이고, 예산을 넘는 계획은 지금처럼 `cut_calls`(512열 호출을 차례로)로 간다 — 비트 그대로, 게이트는 prefill 케이스(XS).
- **결정(2026-09-26, 사용자 "제안대로 진행하자") — B4는 결정 ⓐ와 같은 틀**: 공개 불변식 "프리필 = 스텝 비트"는 off 팔에만 남기고, int8 GEMM 프로젝션은 on 팔에서 밴드 + PIN으로 판정한다. 순서는 그대로 B1·G 스케줄러·스트리밍 뒤이고, 그때 스펙이 두 팔의 스위치와 밴드를 유도해 쓴다. 원래 후보(B4, cardroute-design): 프로젝션 넷을 int8 텐서코어 GEMM(a5gemm 경로)으로 — B1 위 route −6.9…−10.6 ms[유도], G1 lcg pp512 136–146·pp4096 193–205, 스트리밍 링 128 위 571–649 / prose-in 699–877[유도]; GEMM의 합 순서(`gpu/src/gemm.rs:40-43`, 128값 블록마다 fma)가 gemv와 달라 프리필 = 스텝 비트가 깨진다 — 결정 ⓐ와 같은 부류(불변식을 off 팔에만 남기고 on은 밴드 + PIN), 프리필 뒤 디코드 궤적이 갈린다. 순서상 B1·G 스케줄러·스트리밍 뒤.
- **cardroute-design 남긴 것**: `crates/gpu/src/lib.rs:2208-2210` 런처가 매 호출 `prepare_*`(모양별 캐시 후보, S); `crates/gpu-deepseek41/src/chain/attn.rs:2727-2744` `q3_k()`·`vector()`가 런치마다 이름으로 가중치를 찾는다 — "The step does no load-time work" 위반, `Derived`로(S, fixup7); cuda-core·cuda-macros의 런치마다 속성 질의·인자 `Vec` → `docs/upstream/nvlabs-ledger.md` §8; `crates/gpu/src/graph.rs:243-244` fork·join 이벤트가 타이밍 켜진 기본 플래그(XS, fixup7); `crates/gpu-deepseek41/src/chain/glue/batch.rs:215` engram_rows를 토큰마다 한 번 런치 → 층 1·14에서 청크당 한 번(S, fixup7).
- **ds41bulk 남긴 것**(09-25 밤, 보고 「스펙 밖」): `chain/ffn/batch.rs` shadow `Before`의 청크별 `norm_quant`(층당 64)와 plane 복사 128이 route의 것과 중복 → `b.x`에 `enqueue_quantize_q8_1` 한 번(바이트 동일, S); `ds41_card_buckets` 단일 블록 직렬 스캔 층당 수십 µs[유도] → warp-per-expert(S); `enqueue_batch_shadow_chunk` 두 화면 초과(R-규칙, S); P 512 enqueue 20.4 대 P 513 3.5의 런치 큐 가설 → P 384 stat 한 번(XS, 러너 큐); 카드 route는 union 그늘 아래가 아니라 union 앞 직렬이다(시팅 14: 두 팔 모두 30.4 ms/층-배치, 모형의 10–18을 빗나간 항) — 그래서 다음 카드 라운드가 B1(`ds41proj`)이었고 `2f45a79`로 착륙했다. **품질 리뷰 `quality-ds41bulk`**(같은 밤, `docs/research/quality-ds41bulk-report.md`, HIGH 없음, MED 8): ③ R8 호스트 런처 인자 11개(`router.rs:701`, `q4k_sel.rs:369`) + R12 두 화면 초과(`enqueue_batch_shadow_chunk` 164줄, `enqueue_batch_chain` 264줄, `router_cases` 111줄) → 인자 구조체·분할(S, 비트 불변); ④ 디코드 `ds41_router` md5 이동에 같은 임대 디코드 A/B 없음 — 리드 수용(유한 투표 ≈ 0[유도], 다음 디코드 시팅이 잰다); ⑤ 폴트 뒤 `select`의 그럴듯한 id — 설계대로(스텝은 Poisoned, 리드 판정); route의 q8 평면을 shadow가 재계산(`batch.rs:1207,1481`, 층·배치당 −64 런치[유도], M, card_out 바닥 항목); 빈 전문가 블록 조기 종료 그리드(`batch.rs:1400`, S).
- **fixup6 착륙 `5089bba`**(09-26 새벽, hostserve `c58cb37` 위로 리베이스; 리드 묶음: 바뀐 코드 24개 rc 0, faults 단독 rc 0, 나머지 19개 중 18개 rc 0 — 빨강 하나는 f1d1168 이래의 표준 dspark-graph로 FAIL 줄이 ds41bulk 착륙 때와 md5까지 같음, lint 144; main `1633232` 위로 다시 리베이스한 트리에서 정적 8개 rc 0): 카드 슬롯 열만 양자화하는 새 커널 `q8_1_quantize_sel`(배치 두 팔·디코드 스텝, 디코드 그래프 노드 1169·런치 수 불변, 비용은 런치당 0.3 µs 아래·층의 host-leg 그늘 안[유도, 미측정 — 다음 V4.1 디코드 시팅의 depth 행이 확인]), `q4k_sel::grouped_run`(맞지 않는 run → `ExpertId`, 조기 반환으로 레지스터 기준값 유지), places의 스택 밖 id → `ExpertId`, R6·R14 정리, `resolve_batch` 층·배치당 한 번, EOS 헬퍼, `body::batch_count`, `FfnKernels::enqueue_handoff`와 그 FAIL-first. `dspark-graph`는 두 트리 모두 표준 빨강 61줄 그대로. 남긴 것 — fixup7(B1과 겹치지 않는 파일): `chain/ffn/batch.rs:111`·`experts.rs:142` 두 생산자가 slot map 값을 그대로 믿어 카드 수 이상이면서 HOST가 아닌 값이 조용히 호스트로 읽힌다 — 생산자에서 이름 붙은 폴트(XS, 새 사이트면 ee `fault.rs`와 조율); `chain/glue.rs:1380` `as_nanos() as u64` 셋 → `chain::nanos`(XS); `q4k_sel.rs:523` grouped down 런처 위치 인자 열 개 → 구조체(XS–S); `gguf`가 Q3_K 블록 상수를 안 내보내 게이트가 110·108을 직접 쓴다(XS); ee `hostserve`가 넘긴 `copy_ns`·`take_serve_times`·split `copy` 칸이 이제 view 생성만 잰다(XS, split 줄은 B1 파일이라 B1 뒤). B1 뒤: `gate_deepseek41_prefill.rs:818` 카드 가중치 NaN 주입 헬퍼를 공유 도구로(S), `:1287` `checked_div(..).unwrap_or(0)`(XS), V4.1 호스트 거부 회귀 케이스(q3fix2가 넘긴 것). q3fix3가 넘긴 것(ee 09-26, fixup7): `gpu-deepseek41/src/hc.rs:519` HcQuant를 올린 뒤에도 유한 q8_1을 쓴다 — q3fix3 항목 1과 같은 부류(S, `hc.rs`는 B1 편집 파일이라 B1 뒤); `gate_q4k_sel` `nan_in_a_card_column`이 거부된 열의 바이트를 대조하지 않는다 — d8 NaN·코드 0을 핀(XS); `_sel` gemv(`crates/gpu/src/lib.rs:1755` `q3k_gemv_sel` 등, `q4k_sel`)가 스택 밖 id의 슬롯을 비워 둔다(`gate_gemm`이 `slot1_untouched=true`를 핀) → NaN을 쓰게, 그 핀은 FAIL-first와 함께 재핀(S–M, lib.rs라 B1·q3fix3 뒤; ee 동의 09-26: `q3k_gemv_sel`(:1755)도 fixup7이 가져가고, ee 파일 `gate_gemm`은 `slot1_untouched` 핀 절만 FAIL-first와 함께 재핀). 결정(69, 09-26): q3fix3가 드러낸 호스트 거부 poison의 reset 누락은 `Hybrid::reset`(ee `hostreset`, uniondispatch 뒤, q3fix3와 동시 착륙)으로 — 호스트 스레드 정지 확인 뒤 `Cnt`·`served` 정리, reset 뒤 스텝이 실제로 호스트를 기다렸는지와 토큰 비트 동일을 fault_case에 핀, panic은 이름 붙은 에러로 종결, `HybridStats`에 reset·poison 원인; `body.rs:1960` 호출 한 줄은 hunk 받고 서명. 카드 라운드: GPU판 poison 레버 — 배치 scratch를 할당·reset 때 NaN으로 채워 "쓰지 않은 열 읽기"를 일반 게이트가 잡게(S–M); `batch.rs:1602` shadow chunk 173줄·`enqueue_batch_chain` 265줄과 route·shadow의 q8 평면 중복(M, 기존 항목).
- **nsyspp 착륙 `afe86d5`**(09-26 아침; 도구만 — check-recipes·shellcheck·py_compile rc 0, 5089bba의 녹색 정적 묶음 뒤 Rust 입력 변화 없음): `nsys-gpu-ds41-prefill`·`ncu-gpu-ds41-pp`, 절단의 단일 소유자 `tools/ref/ds41pp.py`, 옛 디코드 폼이 배치 feed 트레이스를 틀린 표로 통과시키던 조용한 실패를 닫음. 남긴 것: `chain/attn.rs:2551` qkv 결합 224블록 0.44 웨이브(프롬프트당 약 72 ms[유도], M — B1이 배치 폭으로 합치면 같이 풀리는지 B1 보고에서 확인); `dense.rs:502` `ds41_q3k_gemv_heads_mcol` 레지스터 80 → 64 이하면 SM당 4블록[유도](S–M, B1 파일이라 B1 뒤); q_b `q3k_gemv`(K 1280, 반복 3회) LSU 82–84 %, 에필로그 셔플이 LSU 명령 50개 중 18개 → 로드 폭·에필로그(M); `crates/gpu/src/cores.rs:1129` `q3k_row_dot_cols_span`이 반복마다 super-block 오프셋(IMAD.WIDE ×110)과 SR_LANEID를 다시 계산(S); `justfile:1034,1047` ptx-scan·sass-scan이 일반 `cargo build`를 섞어 다음 oxide 빌드가 `generate_ds41`을 다시 링크 — sha로 묶인 트레이스가 무효가 된다(이번 시팅에서 실제로 `9d8cfdb05d4a`, S, 다음 도구 fixup); `generate_ds41.rs:854` NVTX 범위(S, B1 파일); ncu ds41pp가 `.ncu-rep`를 안 남김(XS–S), 재요약 진입점 없음(XS), `--cache-control none` 선택지(qkv의 ncu/nsys 2.15× 해소용, XS); `docs/research/cardroute-design-report.md:112-114` 정수 연산을 64/clk 파이프 하나로 묶음 — GA10x는 alu·fmaheavy 둘(워프-반복당 109–119, 97–107 실측), 선 긋기(XS, 리드).
- **컴팩션 A/B**(사용자 승인 09-26, rig-log 09-26#compact-unevictable-ab): 네 팔 모두 녹색이고 compaction은 앞 두 팔에서만 돌아 설정이 스텝 창에서 시험되지 않았다 — 판정 없음, 설정 1로 복원. 묶음 안 빨강은 runnerlanes의 solo 등급이 이미 막는다. 2차 A/B(적재를 게이트의 첫 스텝 줄에 맞춤)는 시스템 설정 변경이라 사용자가 원할 때만.
- **박스 절약(사용자 09-26 "실험 반복 대신 증명", "실 모델 대신 훨씬 작은 픽스처")**: `flowmodel`(실행 가능한 V4.1 프리필 시간선 — 시팅 13·14·15·S13b backtest를 통과한 뒤에만 예측, 박스 없음), `predcard`(임대가 예측 카드 없는 실행을 거부 — 잴 항·예측 대역·잣대 검사·조건 보장·결과별 다음 행동, 임시 임대는 `lease-hold.sh`), `fixture`(V4.1 게이트를 자기 일관성·오라클·실파일 전용으로 가르고 작은 V4.1 모양 GGUF를 설계 — 박스 없음; fixup6 착륙 묶음 4,007 item-초 중 V4.1·DSpark 파일을 여는 29개가 2,424초) 비행 중. 게이트 선택의 커널 폐포 증명(게이트가 띄우는 PTX 엔트리 + md5 + 호스트 경로가 그대로면 증명 줄을 찍고 건너뜀, 기준선 fixup6 착륙 게이트 약 44분)은 설계를 앞당겼다: **gatesel 보고**(09-26 08:40, 박스 없음, `docs/research/gatesel-design-report.md`): 이력상 증명으로 건너뛸 항목은 적다 — 커널 본문만 바뀐 착륙이 116개 중 0개(커널 변경엔 늘 호스트 변경이 같이 왔다), 소스 수준 hunk + 커버리지(c)는 상한 4.6 %·창 안 벽시계 0이라 만들지 않고, 바이너리 전체 동일성(a)은 `.oxart`가 `SHF_ALLOC`라 번들 크기만 바뀌어도 배치가 밀려 채택하지 않는다. 남은 후보 (d) = 함수 단위 재배치 기호화 동일성(b) + 번들 sha + 발사한 엔트리의 닫힘 digest(CUPTI 주입 기록) + 같은 묶음의 ptx-spill 녹색(번들 전체 JIT) + footprint 비증가 — q3router류 아키텍처 국소 착륙에서 3,143 → 394 s[유도], 커널을 더하는 착륙은 0. **처분**: ① 리드의 손 제외 관행을 멈춘다(`docs/gates-plan.md` 3.2에 정정) — 착륙 묶음은 `just affected` 목록 전부. ② fixup6이 손으로 뺀 29개(p0–p10·p0b·p8b·iq·hybrid·moe·block·head·mcol·vision·gates-lib·ds41-oracle·plan·kld·dspark-read·qwen3moe-qknorm/rope/router/flash/kernels)는 증명되지 않았다 — `q8_1_quantize_sel` 추가로 모든 GPU 바이너리의 호스트 코드가 바뀌었다. B1(ds41proj)이 `crates/gpu`를 바꾸니 그 착륙 묶음이 affected로 전부 돌고, 빨강이면 `5089bba`부터 이분한다. ③ 결정 측정 하나(보고 §6: base에 P1 호출 없는 `pub fn`·P2 qwen3moe 라우터 커널 본문·P3 q3router 모양 호스트 함수, 빌드 4회, (a)·(b) 비교, 박스 ≈10분[유도], 임대 없음)를 박스가 빌 때 작은 라운드 `gatesel-probe`로 — (b)에서 무관한 함수가 흔들리면 접고 fixture만, 아니면 gatesel-dev(S) → gatesel-host(L, cargo 전역 `-Wl,--emit-relocs`라 파동 경계) → gatesel-ledger(M, toolsfix 뒤) → gatesel-launch(M). 후보: `crates/gpu/src/lib.rs:1877-1886` 번들 아홉 번 적재(`kernels::load` + `XKernels::load` 여덟) → 한 번 적재 뒤 `from_module`로 나눔, 모든 GPU 게이트·엔진 열기의 적재 시간에 걸리니 적재 시간을 먼저 잰다(fixup7, S — ds41proj가 lib.rs를 편집 중이라 B1 뒤); `ptx-scan.sh:49-57` "digest = 같은 코드" 문구 정정(XS, toolsfix 뒤); `gate_e2e.rs:667` 외 5곳 `env!("CARGO_MANIFEST_DIR")`가 트랙 경로를 바이너리에 박음(XS); `tools/recipes.py` box 매니페스트에 libc·libstdc++ 버전 없음(XS); `gate-batch.sh:114-133` 한계 목록에 10 s 데드라인 둘(`hybrid.rs:457`, `launcher.rs:96`) 빠짐(XS, toolsfix 뒤); `recipes.py select`의 `#[cfg(test)]` 전용 hunk가 모든 bin을 고름(백테스트 115건, S).
- **09-26 오전 착륙·보고(리밋 뒤 세션 교체, 라운드 넷 인계 파일로 재스폰)**: **`toolsfix` 착륙 `66c121a`** — ptx-spill JIT `any`(묶음에서 887 → 12–64 s, 두 카드 JIT 표 동일), 빌드 전 카드 선검사 27개(check-recipes가 순서를 지킨다; 착륙 검사에서 ee의 `r8-sidecar`를 잡아 한 토큰 넣음), 임대 대기자가 쥔 프로세스를 이름으로, 자식 fd 9 상속 + timeout 상한, raw flock 전환, t 표 `tdist.py` 하나. 남긴 것: 의존 레시피에서 빌드하는 timed 8개(ab-decode 등)에 precheck를 첫 의존으로(S), `recipes.py exec_closure`와 gate-batch `walk()` 두 워커 통합(M), `governor-ab.sh:23` ik 호출 `2>/dev/null`(XS), `timing-card.sh:108` SC2100(XS). **`flowcal` 착륙 `8181acc`**(`tools/flow/`, 박스 없음): 큐는 event가 아니라 activity를 센다(Q 1,068 하나로 모든 시팅 맞음), route 잔여는 0(전부 커널 시간), m = 8 프로젝션은 웨이브당 지연 L 2.47–3.69 µs(종이는 디코드 0.47), shadow 21.6 ms/층-배치(종이 9.9의 2.2배) — 사다리가 카드 쪽으로 기운다: prose에서는 오늘 이미 40층 중 38층이 카드 병목이라 다음 레버는 grouped shadow(`chain/ffn/batch.rs` `ds41_expert_gate_up_grouped`+`q4k_gemv_grouped`, 1.17 GB에 15.3 ms = DRAM 하한의 약 8배, 프로젝션과 같은 잔류 부족 지연, S–M). 사다리[유도, 목록 384, lcg/prose]: now 136/192 · 151/216 → B1 148/209 · 166/237 → +G 148/252 · 166/236 → +stream 156/342 · 163/238 → +h3tile-b 189/361 · 163/239 → +B4 219/425 · 193/282 (P 512/4096). h3tile-b는 lcg P 512에서만 크다(+21 %), P 4096 +5.5 %, prose 0. B1 착륙 런의 `card_proj`가 모형의 `full_res_lat`을 닫는다(기대 14.8, 9.2–16.6 ms/층-배치). `ds41proj`(B1) 보고: 카드 route 3090 런타임 28.8–29.3 → 19.14 ms/층-배치(재유도 대역 −5.4…−9.5의 윗끝), enqueue ≈20 → 3.78, 게이트 전부 녹색, FAIL-first 셋; `fxgen` 보고: 생성기·`v41fixture`·`gate-fixture`, 계획 60,854,838,208 + 드래프트 7,972,960,256 B, 전체 생성 38–40 s·피크 3.19 GB[유도]. 둘은 한 착륙 묶음(affected 86/94 + fixup6 미증명분, 약 46–47분[유도])으로 — 사용자 승인(09-26), 착륙은 아래 정오 항목. fxgen 남긴 것: `gguf/write.rs:105-113` Layout 오프셋 접근자(XS), `write.rs:356` 조각 쓰기 API(S), `r8file.rs:295,544` sha256·free_bytes 중복(XS), `tests/r8file.rs:31-37` drop guard(XS), `engram/lib.rs:603-611` 사이트 텐서 중복 조용한 덮어쓰기 → 이름 붙은 오류(XS). B1 남긴 것: `chain/attn.rs:1317,1342` 쓰이지 않는 `enqueue_layer_staged`/`_part`(S), `body/prefill.rs:528` `mod queue`가 손으로 맞춘 항목 규칙 → `FfnBatch`가 스스로 세게(S), `tensor.rs:218` `Q8Act` 열 창(S–M), `cut_calls` 통계는 ee 파일 네 곳 편집이 필요(보고의 정확한 편집, ee에게).
- **09-26 정오 착륙 — B1(`ds41proj`)과 fxgen**(main `1da4390`, 스택 `0b95904` fxgen · `2f45a79` B1 · `1da4390` 이동): 착륙 묶음은 `just affected` 전부 86개, 벽시계 37분(예측 46–47분[유도]) — 85개 rc 0, 빨강 하나는 f1d1168 이래 표준 `gate-gpu-dspark-graph`(검사 줄이 fixup6 때와 같음, md5 차이는 justfile 줄 번호뿐); 정적 검사에서 `check-arch`가 `crates/model/src/fixture.rs`의 V4.1 리터럴을 잡아 `arch/deepseek41/` 아래로 옮기고 `v41fixture` 디스패치 항목을 더함(라운드가 check-arch를 안 돌림) — 옮긴 뒤 check·check-arch·check-comments·check-recipes·fmt-check·lint(144)·gate-fixture rc 0. **잰 것**: fixture 생성 34.6 s(예측 38–40), 68,827,798,464 B 계획과 같음, 되읽기 통과(`/models/v41-fixture`, rig-log 09-26#v41-fixture-gen). B1 pp 깨끗한 네 바퀴 **pp512 1.108 ± 0.011, pp4096 1.102 ± 0.011**(144.6 / 201.0 대 130.6 / 182.4 tok/s; 예측 윗끝에 걸침), `card_out` 29.7 → 19.6 ms/층-배치, `card_proj` 12.1(모형 14.8, 9.2–16.6), `enqueue` 18.8 → 3.8(G의 한 스레드 겹침 조건 ≤ 5.5 충족 → G는 launcher 없이 설계대로), 디코드 효과 없음(0.991 ± 0.015 / 0.995 ± 0.006); prose `card_in` 45.3 ms(예측 45–53 → decide-in: cardtile 설계대로), prose pp512 171.6(rig-log 09-26#b1-pp-ab). 흐름 모형의 `full_res_lat`에 12.1을 넣고 사다리를 다시 돌린다(리드, 박스 없음). **`cardnext` 설계 보고**(박스 없음, `docs/research/cardnext-design-report.md`): 스펙의 전제가 틀렸다 — grouped shadow는 잔류 부족이 아니라 gate·up이 슬롯마다 가중치를 DRAM에서 다시 읽고(R) down은 지연에 묶였다; T(전문가 × 행 타일 × 8열 타일, 비트 그대로) prose shadow 53 → 21 ms, prose pp512 166 → 218(+31 %)[유도], 그다음 G(층을 넘는 발행) lcg pp4096 +26 %[유도]. **`prefilllit2` 조사 보고**(박스 없음, `docs/research/prefill-lit2-report.md`, 리드 표본 대조 둘 통과): shadow를 이미 있는 IMMA `gemm_q3k`/`gemm_q4k`로 돌리면 prose 53 → 3.6–7.3 ms(pp +27 %[유도])이나 float 합 순서가 바뀌어 프리필 = 스텝 비트 불변식이 깨진다 — B4(프로젝션 IMMA)도 같아 둘을 한 재핀으로 묶을 수 있다; megakernel·stream-K는 ≈ 0, PDL은 cc 9.0 전용이라 해당 없음(닫음). **처분**: ① 두 레버 모두 prose `card_in` 5분 보정 측정이 먼저(흐름 모형의 shadow 항 하나, 카드 필요) ② 그 값으로 T(`cardtile`, M, 비트 그대로) 대 IMMA shadow + B4(비트 변경, 재핀 한 번) 중 하나를 **사용자에게 묻는다**(비트 불변식은 사용자 결정) ③ 그 뒤 G(`prefillgroup`, L) ④ fixture 후속 fxseam ∥ fxgates → fxtier → fxoracle, fixup7, gatesel-probe(≈10분)는 박스 창에 맞춰. **`b1review`**(09-26 정오, 박스 없음, 보고 원문 `specs/wave-m6/report-b1review.md` — 리드 사본): 확정 버그 둘 — `gate_deepseek41_prefill.rs:1721-1725` `written_rows`가 `hp.layers.get(l).map_or(0, ..)` 뒤 `checked_div(..).unwrap_or(0)`이라 rows가 있는 층이 ratio 0을 읽으면 양쪽 빈 md5로 **쓰이지 않은 압축 캐시에서도 초록**(잠재, 리드가 코드 대조), `fixture.rs:1452` `plan_draft`의 `n - got.len()`이 k > 9 드래프트에서 release wrap → `target_layers = []`를 조용히 쓰고 검증도 통과(잠재 — 오늘 DSpark는 k = 3). **fixup7을 파일 기준 세 묶음으로**: A 바이트 공식·배치 버퍼(`q8act_bytes` 세 벌·HcPreScratch 공식 네 벌 → 단일 소유자, `batch()` 끝 `device_bytes() == need` 단언, 거부 문구 "card budget"은 실은 free bytes, tokens = 0 별도 문구, `Dims::out_groups()`, `q3k_words_check`, `pub(crate)`, 거부 라벨; `crates/gpu`라 affected 전부) · B 게이트(`written_rows` 이름 붙은 에러, `poison_card` 행 폭을 스택에서 유도하는 검사 헬퍼 + 게이트 다섯의 `NAN_F16` 공유, `gate-gpu-ds41-prefill`에 `BLOOMERY_Q3K_SPLIT=2` 팔 — split·split_groups 커널을 도는 게이트가 없다; FAIL-first 둘) · C fixture(`plan_draft` checked_sub, `free_bytes`·헤더 클램프·`sha256_hex`를 r8file과 공유, 정렬 규칙은 `gguf::write` 것 공개, 나머지 버림·`unwrap_or(1)`·`p[0]`·`exists()` → 이름 붙은 에러, verb별 플래그 거부) — 이것에 앞서 적은 fixup7 항목(slot map 생산자 폴트, `as_nanos`, grouped down 인자 구조체 등)을 더한다. fixup7 밖: 죽은 per-chunk 경로(`attn.rs:1317,1342` `enqueue_layer_staged`/`_part`, 호출자 0 — 게이트 바이너리 포함 grep; 배치 doc의 비트 기준을 decode step으로 다시 적기, M), `hc_pre_block`·`ds41_hc_pre` 공통 코어와 인자 17개(decode PTX 변경 — 게이트 전부 + 같은 임대 A/B, M), 배치 계획에 프리필 배치 항(AttnBatch 101 MB가 margin 1 GiB 안에서 산다; `CARD_BUDGET` 흉내가 3090이 거부할 배치를 통과시킨다 — 적재 게이트 재핀, M), `enqueue_norm_quant`에 `cols` 인자(Q8Act 24개 → 둘, 비트 그대로, M), `queue` 계수를 `FfnBatch`·`GlueBatch`가 자기 런치 자리에서 + `entries_route`/`_shadow` 구조 핀(흐름 모형 N_r/N_s 506.5/477.0의 입력이라 드리프트가 조용히 모형을 편향, S). 범위 밖: `col_sums`/`store_cols` 인라인 사본 여섯(M, ptx-scan 동일), `getrusage` 여섯 곳(S), `upload_tables` 동기 H2D 한 번 더(XS), `col_group_count` 언더플로 debug_assert(XS).
**`flowb1`**(09-26 오후, 박스 없음, 착륙 `be9a4c3`, 보고 원문 `specs/wave-m6/report-flowb1.md`): 흐름 모형을 B1 시팅과 prose 보정으로 교정 — 코드에서 센 호출 수가 stat 줄의 983.4 / 1,024.9와 같다(`mod queue`의 손 계수는 지금 맞다), `card_proj` 12.1 → `full_res_lat` −0.525, 발행 2.42 µs(직접 비 3.87은 큐 막힘을 발행으로 읽은 값), prose shadow가 53.0이던 것은 라우팅 탓(plan (a)의 층 0–1 호스트 전용)이고 슬롯당 모형은 맞다(45.6 대 45.3). **G1의 호스트 발행은 route 아래 숨고 prologue만 직렬**(`body/prefill.rs:1175-1265`, `:1041`) — 리드의 +13 % 읽기는 발행을 두 번 셌다. 사다리와 칸별 값은 `docs/plan.md` 「흐름 모델」 09-26 갱신. **순서: T(cardtile) → G(prefillgroup)**; T의 카드는 `docs/cards/cardtile-pp.card`(prose P 512 +17.1…+25.2 %, P 4096 +15.8…+22.8 %, 2바퀴 — prose 보정 카드의 decide-in 문구 +27…+31 %를 대신한다; sd 1.1 %는 lcg의 바퀴 비 흩어짐을 옮긴 값[유도]), G의 카드 `prefillgroup-pp.card`(lcg P 4096 목록 없음, T 위 G2 대 G1, +19.0…+24.1 %, 하한은 union-duty 외삽으로 손으로 내림)와 대안 `gfirst-pp.card`는 `specs/wave-m6/`에. **IMMA shadow 결정은 미룬다(버리지 않는다)**: T 뒤 모든 칸에서 union·route 그늘 아래라 0, T+G 뒤 prose P 4096에서만 +4.3 [+1.0, +15.6] % — 그때 B4와 한 재핀으로 사용자에게 묻는다. named red 새 하나 `union-duty`(B1 팔 union이 같은 코드에서 +0.5–0.9 ms/층-배치, CPU 클럭 가설), 가설 `clk_cardbound`(prose route ×1.124, SM 클럭 가설) — 둘 다 증인에 클럭이 들어가면(`fixup7b` 파트 3) 다음 임대가 답한다. `--backtest` rc는 이제 BLAME에 이름 없는 빨강에서만 1(base는 이름 붙은 빨강 10개로 늘 rc 1이었다). 남긴 것: DECISIONS의 +stream·+h3tile-b·+B4 문구에 교정 전 숫자(XS, 리드), source joint 프로젝션을 모형이 청크마다 셈(≤ 0.2 ms/lb, XS), union을 B1 행에 재앵커(S), `chain/glue/batch.rs:190-297` engram_rows 토큰마다 런치 → 청크당 한 런치(engram 층이 B1 뒤에도 Q를 넘김, G에서 union 시작을 미룰 수 있음, S, 후보), prologue 동기 pageable H2D(`prefill.rs:1041-1043`, G 뒤 유일한 직렬 호스트 항, S). **파동(09-26 오후)**: `cardtile`(T, M) ∥ `fixup7b`(게이트 결함 1a·1b·1c, depth 러너 prose 팔 — T A/B의 선행, 증인에 SM·CPU 클럭; justfile 소유) ∥ `fixup7c`(fixture 생성기의 조용한 기본값·중복 헬퍼, 오늘 입력의 출력 바이트 불변 증명; r8file.rs는 ee 것이라 hunk만 보고) 비행 중. fixup7-A(바이트 공식, `crates/gpu` lib.rs 공유)는 cardtile 뒤.
**ee `hostreset`이 드러낸 것**(09-26, 서명 aa): 소스 압축기 `SourceScratch::pre`(gm 그룹)를 매 패스 전부 양자화하는데(`attn.rs:2491`) 키는 끝난 그룹만 읽고 `pre`를 비우는 곳이 없어, fault 한 번 뒤 NaN이 매 스텝 다시 걸린다 — reset으로 회복 불가(배치 경로 `batch.rs:1027`도 같은 버퍼). 봉쇄는 ee 착륙의 `AttnChain::reset`(`pre` 0) + `Body::reset` 호출; **구조적 해법은 카드 라운드**: 끝난 그룹만 양자화(장치 쪽 카운트, PTX 변경, S–M).
- **fixture 설계**(09-26 아침, 박스 없음, `docs/research/fixture-design-report.md`): 컴파일 상수(`N_EXPERT` 384·`N_USED` 6·`HC_STREAMS` 4·`ROW` 5120·`LATENT` 512 등, 거부 지점까지 `path:line`)가 층당 실제 모양을 강제하므로 fixture는 **층 종류마다 하나 = 9층, 실제 모양, ≈ 60.9 GB**(드래프트 포함 ≈ 69.4 GB)[유도]이고, 이득은 크기보다 **RAM 안에 통째로 들어가 매 적재가 warm**이 되는 것과 40 → 9층이다 — 오늘 V4.1 게이트는 `CARD_DONTNEED` 때문에 적재마다 카드 23 GB를 NVMe에서 콜드로 읽는다(`ds41-load`의 두 적재 30.1·31.4 s). 예측[유도]: 무거운 엔진 게이트 9개 1,797 → 319–456 s, 착륙 묶음 ≈ 42 → 11–13분; op·헤더·호스트 게이트와 faults·load-v41은 실파일, 파동 경계에서 오늘 목록 전체. 구현 순서: (0) ee `r8conv`의 `gguf::write` 착륙 `d946e1d`(writer는 `Layout::new` → `Writer::new` → `tensor` → `finish`, `write_file`은 테스트 전용) → (1) **`fxgen` 착륙 `0b95904`·`1da4390`**(09-26 정오; 생성기·`plan`/`generate`/`verify`·`gate-fixture`; 모듈은 check-arch 때문에 `crates/model/src/arch/deepseek41/fixture.rs`로, `bin/v41fixture.rs`는 디스패치 항목, M) → (2) `fxseam`(v41 판별·box.sh 운반·REF == V41 단언, S) ∥ `fxgates`(미룸 줄, prefill `:153`·`:1352` 리터럴, S) → (3) `fxtier`(`gate-batch.sh` 티어 `--tier fixture|real`, 기본 real, S) → (4) 리드: 생성 ≈ 70 GB + 첫 fixture 묶음 — **`/models` 디스크는 사용자 승인** → (5) `fxoracle`(ik 적재기 독해 뒤 fixture 세트·greedy·KLD, 박스 5–10분, M). 바로 할 것: `gate-ptx-spill`의 887 s는 빌드(75 s)가 아니라 JIT(`tools/ptx-scan.sh:44`)가 3090 게이트 락을 기다린 시간이다 — 러너는 이 레시피를 디바이스 코드 없음으로 분류(`tools/gate-batch.sh:26-27`), JIT를 `any`로 돌리거나 3090 항목으로 분류(S, 다음 도구 fixup). 그 밖의 후보: `gguf/src/v41.rs:58-64` 공개 파일이 아닌 모든 파일이 `""` 세트명(XS); `box.sh:78-89,129` BOX_ENV의 `BLOOMERY_V41_MODEL`만 바뀌고 `REF_MODEL`은 그대로(XS); `gpu-gates/src/lib.rs:118`·`oracle/mod.rs:96` `ref_model_path == v41::model` 단언(XS); `placement/workstation.rs:68` `CUT = 20`·`:131` plan_gate의 3090 고정(S–M); `weights.rs:181-195` 실파일 게이트의 콜드 카드 적재를 문서로(XS); `gate_deepseek41_index.rs:822-835` 합성 검사가 세트 다섯을 연 뒤에만(S); `gate_deepseek41_engram.rs:449` 캐시된 테이블에서 콜드 경로 미실행(S); `gate_deepseek41_comp.rs:562-570` source 층을 덤프에서만(XS).
- **predcard 착륙 `085b1c3`**(09-26 아침; 맥 card-tests 89/89·check-recipes·shellcheck·py_compile, 박스에서 카드 없는 러너 거부와 `lease-hold.sh` 자체 시험): `lease_take`가 `BLOOMERY_LEASE_CARD` 없는 실행을 거부하고, A/B는 잣대 t(0.975, 2N−2)·sd·√(2/N) 안이면 시작 전 거부(rc 68), `exclusive`(측정 없는 임대, r8 사이드카 변환), `gpu-ab.py`가 BOX_ENV를 합치고 팔보다 먼저 카드를 검사, `example-*` 임대 거부, 박스에서 가짜 락 거부, AGENTS 「Know the ruler」 23·63 → 13·32바퀴 정정; 규칙은 `~/.claude/agents/round.md`와 파동 `common.md`에도. 남긴 것(→ **`toolsfix`가 가져감**, 09-26 07:50~, 스펙 `specs/wave-m6/spec-toolsfix.md`; ptx-spill JIT 분류도 같은 라운드): 타이밍 레시피가 빌드 **전에** 카드를 검사(카드 없으면 수 분짜리 cargo 빌드 전에 거부, S); raw `flock` 사용처를 두 모양으로 — `ik-ppl.sh:248-251`, `ik-greedy.sh:127-130`은 자기 증인을 가진 러너라 `lease_take`로(카드는 호출자가 실행마다 `BLOOMERY_LEASE_CARD`로; 고정 대역을 박은 커밋 카드는 목적에 어긋남), `justfile:129,151,174`(exact_ref 심판, 64스레드)는 러너가 없으니 `lease-hold.sh` + 커밋된 `exclusive` 카드 하나(S, 시팅 10 전에); 측정 바이너리가 fd 9를 물려받아 러너가 죽으면 고아가 임대를 쥔다 → 정정(리드 판단 09-26): 닫지 않는다. 살아남은 무거운 자식이 끝날 때까지 임대를 쥐는 쪽이 옳다 — 임대가 풀리면 다음 시팅이 그 옆에서 행을 적고 `busiest` 증인만 그걸 말하는 조용한 오염이고, 쥐면 대기자가 요란하게 멈출 뿐이다. 결함은 멈춤이 익명이라는 것이다(`lease_take`는 `waiting for …`만 찍고 30분 뒤 rc 75, `lock-holder` 증인은 자기 pid): 대기자가 쥔 프로세스를 몇 초 안에 찍고(pid·comm·exe·cwd·경과·그 프로세스의 카드), 러너 자식은 전부 timeout 상한, `lease-hold.sh`의 `9>&-`도 같은 이유로 되돌리고 그 스텁 시험("남긴 프로세스는 임대를 쥐지 않는다")은 새 규칙으로 바꾼다(S); 증인의 `__witness_gpus`·`stage0_*`가 맨 파이프라인이라 Xid 79로 nvidia-smi가 실패하면 러너가 죽는다(`lease.sh:193,199,202`, S); t 표의 awk 사본 둘(`depth-ds41.sh:457`, `depth-qwen3moe.sh:528`) → 공용(S; 사본들은 한 표가 아니다 — awk는 df 20 뒤 상수 2.0, `gpu-ab.py`는 df 30 뒤 1.96 + 2.4/df라 공용 `tdist.py`로 모으면 awk 쪽 df ≥ 21 구간만 참 분위수 쪽으로 움직인다: 게이트가 읽지 않는 구간 출력이라 완화가 아니다); `cstate-ab.sh:23` ROUNDS 정수 검증(XS); 러너 안에서 다른 러너를 부르는 중첩은 여전히 30분 대기 뒤 rc 75(lease.sh의 "exports nothing" 계약과 부딪혀 설계 판단, S).
- fixup4 남긴 것은 fixup5가 처리했다(위): ① `model/tests/common/oracle.rs` dead-code — `common/{model_path,oracle,asserts}.rs`로 갈라 열한 개 `tests/*.rs`의 `#[path]`를 타깃별로(alloc은 model_path만, derived·forward·kv·mt·profile은 +Oracle, attn·ffn·head·ops는 +assert_close, moe는 +assert_exact_i32) — `model/tests/*.rs`가 unionreal 것이라 그 뒤(S) ② `chain/ffn.rs:210-217`·`chain/ffn/batch.rs:~78`가 id ≥ n_expert를 HOST로 바꿔 호스트 목록으로 보낸다 — 호스트는 `expert_of`(`moe.rs:803`)가 `MissingTensor("expert e of block b")`로 거절하니 조용하진 않지만 이름이 틀리다 → 카드 이음매에서 `ExpertId`를 올린다(XS–S) ③ 같은 조용한 스킵 셋: `q5.rs:734` `q5_0_gemv_sel`·`moe_fused.rs:56`(V2-Lite 하이브리드 `deepseek2/dispatch.rs:919`가 HOST 대신 원 id에 기대므로 먼저 HOST로), `gpu-deepseek41/src/experts.rs`(S) ④ `hybrid.rs:1433` 비유한 x에 `out.fill(NaN)` 뒤 `Ok` → 뒤 quantizer가 엉뚱한 site로 올린다(S) ⑤ `arch/qwen3moe/scratch.rs:172`·`ubatch.rs:267-270` `param_view` 창 Arc 누수(fixup4가 hybrid·deepseek2에 넣은 Drop과 같은 꼴, S), `Boundary::with_rows`의 `?` 실패 시 창 누수(XS) ⑥ 창 해제 코드 세 벌(span.rs `release` safe fn R28, `PartedBuffer`, 이번 Drop) → `tensor.rs` `Window<T>` 하나(R14, S) ⑦ `oracle.rs:130-137` `as_chunks::<4>().0`가 꼬리를 조용히 버림·`ne` 대조 없음(XS) ⑧ ds41-long free 실행이 48번째부터 7토큰 구절을 40번 반복하고 통과 — ik는 EOS에서 멈춘 자리라 「EOS 이후 무시」 규칙이 먼저(S). 닫힌 것: 항목 5 `/slots` 리셋은 전제가 틀렸다(ik·mainline 둘 다 prompt/params 유지, 토큰만 비움 — 우리와 같음), 스펙에 선 그음; 항목 4의 lists Vec 재사용은 배치당 40회 × ~100 ns라 하지 않기로(유도). cpugemm-lit이 더한 것: ⑩ `qdot/src/lib.rs:459-461` `dot_row_cols`가 행·런마다 `check_row`를 C번 부른다 → 슬롯당 한 번(c의 약 1–2 %[유도], S) ⑪ `model/src/ops.rs:1522-1525` 런마다 슬라이스 8개를 경계검사하며 새로 만든다(1 % 미만, XS; unionreal 뒤 줄 번호 재확인).
- qwen3prefill 남긴 것: `crates/gpu/src/elem.rs:384` `embed_rows_q4k`가 범위 밖 id를 조용히 0행으로 바꾼다(조용한 실패 — 프리필은 호스트 검사로 막았고 다른 호출자는 무방비) → fault 플래그(XS, 엔트리 PTX 변경, 다음 fixup); `arch/qwen3moe/router.rs:124-215` `route_warp`가 NaN logit이면 id 0을 중복시키고 fused·ubatch 둘 다 FaultSink가 없다(유한한 `normed`에서 logit이 inf로 넘치는 경우와 router 가중치의 NaN은 안 잡힌다) → `FaultSite::Router`(S, ~15줄, router 엔트리 4개 PTX 변경·비트 그대로, `_sel` 조용한 건너뜀과 같은 fixup 묶음); `tools/ref/depth-qwen3moe.sh:22,135-138` 문서("8 positions per pass", 아레나 첫 호출 할당)가 낡았고 `:453` `parse_pp`가 `kind=` 끝 고정이라 plan 모양이 `time prompt`가 아닌 `step 0` 줄에 있다 → regex 넓히고 plan을 옮긴다(XS, 리드); `ubatch.rs:450` q·k·v가 GEMM 셋이고 k·v 512행은 32블록이라 SM을 못 채운다 → 한 런치(ubatch당 2–4 ms[유도], M; prefweb G5); 잔차 add가 별도 런치(`ubatch.rs:534`, 층당 ~15 µs[유도] — GEMM store에 잔차 에필로그가 생길 때); 밴드 여유(올바른 1.86 대 변이 3.74)를 프롬프트 둘에서만 쟀다 → 프롬프트 추가(XS, 게이트); 크로스오버 P ≥ 9[유도]는 미검증 → 시팅 Q3X; `gemm_route` 1블록과 ubatch 그래프 캡처는 카드 q3ubatch·q3pflash로.
- q3pflash 남긴 것(보고 09-25; ①② 닫힘 — `q3fix` `a0ae8f6`, ③은 두 리드 항목으로): ① `flash_gqa.rs:786-801` `enqueue_pass_upto`는 이제 `enqueue_pass`(`:783`)만 부른다(보고는 "호출자 없음"이라 했으나 틀림) — "max_keys 넘는 행의 키는 빠진다"는 호출자 보장 계약을 pub에서 내려 `enqueue_pass`에 접기(XS) ② `flash_gqa.rs:269,466,690` count > ctx를 `.min(ctx)`로 조용히 자름, `:729` n_keys = 0이면 merge가 `acc·(1/0)`으로 NaN — 둘 다 `KeyCount` fault로(S, decode PTX 변경) ③ `gguf/src/quant.rs:484-486` `f32_to_f16_bits`가 NaN을 ±inf로 바꿈 — 두 MMA flash의 query 반올림이 쓴다(XS) — ①②③은 다음 Qwen3 fixup(router NaN·`experts.rs` 묶음)으로; ④ 깊은 곳의 작은 꼬리 ubatch(T 9…~100)는 블록 ceil(T/8)×4개가 키 전부를 걷는다(T = 9, p0 = 3584면 8블록 × 57타일) → 위치 고정 split(64·k 배수) + 오름차순 fold(M) ⑤ attention half의 `enqueue_quantize_gemm(&a.attn…)`을 flash 에필로그에 합치기(quad 안 amax 셔플 둘) — 런치 하나와 attn 행 왕복, ubatch당 약 1 ms[유도](M) ⑥ regs 255라 여유 0 — Q를 smem에서 읽는 변형(llama.cpp `Q_in_reg=false`)이 레지스터 32개를 풀고 smem +17 KB(스필이 나면, M) ⑦ query 스테이징의 소프트웨어 `f32_to_f16_bits`(스레드당 64회) → 하드웨어 cvt.rn(유한값에서 같은 결과, 대신 decode MMA와의 점수 비트 동일은 구성이 아니라 게이트로, XS) ⑧ ubatch 그래프 캡처가 이제 열린다: ubatch당 런치 약 962개, eager 간격 대비 개당 0.5–2 µs → 512-ubatch당 0.5–2 ms(0.6–2.4 %)[유도] → q3ubatch와 함께 ⑨ `generate_qwen3moe`의 `ubatch_attn=`은 `load` 줄에 있다 — `depth-qwen3moe.sh:453` `parse_pp`가 `kind=` 줄 끝 고정이라서(위 regex 항과 같은 일).
- **q3fix 착륙 `a0ae8f6`**(09-25): Qwen3의 조용한 실패 넷 → router 비유한 logit(`Router`, 입력 finite ballot — V4.1식 승자·weight 검사보다 강하고, −inf 하나가 유한 weight로 통과하는 구멍을 막음), gate·up `_sel` 스택 밖 id(`ExpertId` + NaN), decode flash count 0·ctx 초과(`KeyCount` + NaN, `live_keys` 한 규칙), `enqueue_pass_upto` 흡수; decode 디스패치가 층 sink를 넘겨 fault가 층을 단다; fault 없는 실행 비트 그대로, PTX 92개 중 84개 바이트 동일, `router_fused` 정적 점유 6 → 5(디코드 밖, 그리드 128블록이라 실효 불변 — A/B 없음); box.sh `--exclude '/.oxide-artifacts/'` 같이. 넘긴 것(69 fixup5): V4.1 라우터 NaN/−inf 조용한 떨굼, `embed_rows_q4k` 거부 id에 row 0 값, fault word 층 안 순서(atomic min이라 같은 층에서 작은 코드가 이김). 남긴 것: `rope_neox.rs:198-202` 기기 pos ≥ ctx면 append를 조용히 건너뜀(Qwen3는 같은 이미지의 n_keys가 KeyCount로 잡지만 pos 하나만 상하면 무음 — 새 사이트 여부, S); `q4k_sel.rs:94-99`·`q6k_sel.rs`가 Qwen3에서도 `u32::MAX`(HOST)를 예외로 두고 거부 슬롯의 y를 안 건드림(host tier 없는 체인, gate·up이 먼저 올려 지금은 안 샘, S); `fused::norm_quant`가 NaN 행에 `NormQuant`를 올리면서 finite q8_1(0 코드)을 씀(그럴듯한 출력, S); `FlashGqaKernels::enqueue`(`gqa_mma()` 경로) 호출자 없는 pub fn(XS); `FaultSink` `!Sync`(원시 포인터 — 근거 달아 `unsafe impl Sync` 검토, XS); `dispatch.rs` `Ctx::new`의 `(n, layer)` 튜플 → `LayerRef`(XS); `GpuModel`에 `gpu()` 없음(XS).
- q3ubatch 남긴 것(보고 09-25): `model/src/placement/workstation.rs:49` `SCRATCH = 64 MiB`에 GEMM 프리필 아레나(U 4096이면 944 MB)가 빠져 Qwen3 whole-card 계획의 마진이 조용히 흡수(S); `ubatch.rs` `UbImage::write`·`prefill.rs` `Prefill::write`가 토큰마다 호스트 `rope.push`(sin_cos 64회)를 첫 발사 전 직렬로 — 4096토큰에 5–10 ms[유도], 적재 때 rope 표(S); `gemm.rs` `gemm_block` 가중치 한 스텝 앞 prefetch 없음 — 적합 고정항 약 38 µs/파, 절반이면 512토큰당 약 −5 ms[유도](M, regs 상한 128); `gemm.rs:1379` `gemm_swiglu_quant`·`q3k_quantize_q8_1` 32스레드 블록이라 SM당 16/48 워프(글루 23.7 ms 항 안, M–S); gate·up f32 출력을 swiglu_quant가 다시 읽음 → 에필로그 합치기 512토큰당 약 3.4 ms[유도](L); `taps.rs:113` `kv_rows`가 ctx 평면 전체를 읽음(게이트 속도, S). 정정 09-25(q3next-design, `docs/research/q3next-design-report.md`): dense GEMM 약 18 %가 빠진 값 — P 4096에서 GEMM 전체 약 62 %·글루 17 %·attention 15 %·라우터 3.5 %, P 512에서 GEMM 77 %[유도].
- **q3next-design 보고 도착**(09-25 밤, `docs/research/q3next-design-report.md`): 항 합 544(506–583) ms = 실측 546.9 @P 4096, 81.7 = 80.0 @512[유도]. 정정(09-26, q3gemma A/B, rig-log 09-26#q3gemma-ab): L1TEX에 묶이지 않는다 — 레버 A가 파면을 39 % 줄였는데 경과 사이클이 그대로였고, 스텝은 어느 유닛도 채우지 않는 지연이다. 아래 순위의 A·A3+C(i)·A-Q6K는 이 읽기 위에 선 것이다. Q4_K 가중치를 LDG.32 레인당 16개로 스텝 머리에서 동기로 읽고 cp.async는 활성값만(`gemm.rs:685-712`, 리드 대조). 순위: **A** 가중치 슬랩을 활성값과 같은 commit 그룹으로 smem에 한 스텝 앞서(A0 헤더 한 번 먼저; smem 41,984 B/블록, SM당 2블록 그대로, 비트 동일; pp4096 7,900–9,100[유도], M) → **F** `router_logits` 워프당 4행 × 16토큰(비트 동일, pp4096 −8…−21 ms, S — `router.rs`·`q8f32.rs`라 q3fix2 뒤) → A3+C(i) GEMM 전용 활성 면(A 뒤) → A-Q6K(down 24층이 Q6_K) → B′ gate·up 한 커널 + SwiGLU-q8_1 에필로그(L) → E 카드 rope 표(S). 코드 전 박스 실행 둘: ncu `gemm_q4k` T 4096(기대 L1TEX 55–65 % 최상위, 파면 ≈1.29e8/런치) · P 4096 프리필 nsys(기대 `router_logits` 0.36–0.54 ms/런치) — 러너가 아직 그 모양을 못 돌아서 도구 라운드 `q3prof`가 먼저. 남긴 것: `gemm.rs:943-944` route의 장치 `.min`/`.clamp` 무음(XS), GemmAct q3·q4 면 무용 112 MB(S), `gate_gemm`이 γ 대역뿐(A의 증명이 비트 전사 조항을 더함, S), `gate_p8` GEMM 벤치 균등 라우팅(S), `generate_qwen3moe` 시간 재는 프리필이 첫 프리필(워밍업 없음, S), `ubatch.rs:253` 이미지가 ctx 전체 채움(ctx 32k면 2–4 ms, S), `ubatch.rs:474` q·k·v GEMM 셋 → 한 런치(I, S–M).
- **q3gemm-lit 보고 도착**(09-25 밤, `docs/research/q3gemm-lit-report.md`): 참조 셋(Marlin·exl3·CUTLASS grouped)이 모두 가중치를 `cp.async`로 smem에 올린다 — A 그 자체. 그들은 1 블록/SM + 3–4단, 우리는 2 블록/SM + 2단이고, 우리 스텝(≈5,700–8,000 cyc)이 전역 지연의 5배 넘게 길어 **3–4단·swizzle(20워드 피치에서 뱅크 충돌 0)·`ldmatrix`(LDS.32 8개와 같은 파면)는 가치 0**[유도] → A = 2단, 정적 smem 41,984 B, A0(헤더 슈퍼블록당 한 번) 흡수, 파면 2,496 → 1,848. **B′ go, A 뒤**: 512스레드(워프 0–7 gate, 8–15 up), `launch_bounds(512, 1)`, 동적 smem 62,464 B, 에필로그가 `q8_1_quant_vals`를 그대로 불러 `gemm_swiglu_quant`와 같은 파티션 → 구성상 비트 동일; 네 엔진 누구도 프리필 GEMM 에필로그에서 activation+requant를 안 한다. 다음 후보: 적재 때 슬랩 재배열(전역 파면 −120, 단 디코드가 같은 Q4_K 버퍼를 읽어 사본 약 13.6 GB 또는 디코드 재배열이 전제) → A2(BN 128, 1 블록/SM, −11 %). stream-k·stripe는 f32 k순 접기 계약을 깨서 불가, f16 MMA는 A6000에서 int8의 절반 천장이라 불가. 공개 비교 사실: mistral.rs GGUF MoE 프리필 = llama.cpp MMQ 포트, 플래그로 Marlin·CUTLASS에 못 보냄(affine 재패킹은 rank 2만, CUTLASS는 bf16만) — 정정(09-26, mrs-pp4096): 최선은 GEMM에만 맞다 — 우리 바이너리가 flash-attn 없이 빌드돼 프롬프트 attention이 eager 경로였고, 2.6배는 그 P² 항이다[유도]; 업스트림 결함 아님(아래 mrs 줄).
- **q3gemma 기준 커널 프로파일**(09-26 새벽, 리드 시팅, rig-log 09-25#q3gemma-base-prof; main `ffb6b41` + q3gemma의 러너 모드 둘): ncu `gemm_q4k` MoE T4096 — **L1TEX 70.6 %가 최상위 유닛, LSU 웨이브프런트 1.278e8/런치(유도 1.29e8과 1 % 안)**, issue 54.4 %·tensor 28.2 %·DRAM 24.9 %(셋 다 밴드 위), 멈춤 1·2위 wait 17.6 %·short_scoreboard 16.4 %, 카드는 299 W 캡(1,515 MHz); nsys P4096 창 549.6 ms — **GEMM 둘 54.4 %(유도 ≈ 62 %)**, `gqa_prefill_flash` 16.0 %, **`qwen3moe_router_logits` 1.19 ms/런치·57.2 ms·10.4 %(유도 0.36–0.54)**. 판정: 정정(09-26): 측정은 맞고 추론이 틀렸다 — 70.6 %는 포화가 아니었고, 레버 A가 수요를 줄여도 사이클이 따라오지 않았다(아래 q3gemma 착륙 줄); **F의 천장이 57.2 ms로 커져 A와 병렬로 연다**(`spec-q3router`: 오늘 커널 층당 L2→SM 1.07 GB / 1.19 ms ≈ 0.90 TB/s[유도], 설계 F 0.39 GB). 러너 요약의 "Memory Throughput" 줄 단위 섞임(9.0e10 %)은 q3gemma 착륙 전 수정.
- **q3gemma 착륙 `e8605c7`(09-26 새벽, 레버 A는 빼고)**: 같은 임대 A/B(rig-log 09-26#q3gemma-ab, A6000): 레버 A(Q4_K 가중치를 한 스텝 앞서 `cp.async`로 smem)는 `gemm_q4k`의 LSU 파면을 1.278e8 → 7.76e7/런치(예측 0.938e8보다 더), L1TEX 70.6 → 42.9 %로 내렸는데 경과 사이클 2,190,925 → 2,193,264, 벤치 MoE T4096 69.8 → 70.5 TOPS(예측 97.7, 80–110), pp4096 A/base 0.997 ± 0.005(예측 8,730), pp512 1.002 ± 0.018 — **속도 0**. base 블록-스텝 ≈ 3,530 SM 사이클 안에서 L1TEX ≈ 2,450·tensor ≈ 1,000·스케줄러당 issue ≈ 1,920[유도]이라 스텝을 채우는 유닛이 없다: 워프 의존 사슬의 지연이 SM당 16워프(2블록 × 8)로 다 가려지지 않는다(A가 issue를 14 % 늘리고도 사이클 그대로). 착륙은 도구만 — `ncu-gpu-gemm`·`nsys-gpu-qwen3moe-prefill` 러너 모드, `gate_gemm` 계약 전사·`y_fnv`·ragged 케이스(base = A digest 328/328), `gate_p8 --bench-arm`. 레버 A는 smem 21,504 → 41,984 B로 smem 기준 SM당 블록 상한 4 → 2 — 착륙하지 않고 브랜치 `q3gemma-leverA`(`7bc317c`, 로컬)에 둔다(q3gemmlat: SM당 3블록은 스레드당 레지스터 ≤ 80이 필요한데 누산기·isum·조각·주소만 ≈ 100이라, smem과 무관하게 이미 막혀 있다). **다음은 구현이 아니라 설계 `q3gemmlat`**(ee): 블록-스텝의 노출 지연이 어느 사슬(wait·short_scoreboard·barrier, 배리어 뒤 MMA 몰림 가설 — math_pipe_throttle 9.2 → 12.6 %인데 tensor 28 %)에서 오는지 코드로 세고, 가리는 레버를 비교 — 레지스터 128 → ≤ 80으로 SM당 3블록(≤ 64면 4블록) / 스텝 안 소프트웨어 파이프라인(다음 k-청크 디코드와 이번 MMA 겹치기) / 블록 위상 스큐. q3gemm-lit의 "3–4단 가치 0"은 전역 지연 얘기라 여기 안 닿는다. **A3+C(i)·A-Q6K는 열지 않는다**(같은 읽기라 0일 공산), B′는 에필로그 접기 몫만 지연 모형으로 다시 계산. 어긋난 것 하나 더: 라운드가 0으로 센 뱅크 충돌이 1.30e6 → 2.09e6/런치(파면의 1 %).
- **q3gemmlat 보고 도착**(09-26 아침, 설계, `docs/research/q3gemmlat-design-report.md`, 박스 실행 0 — SASS와 ncu CSV만): 블록-스텝 = 워프-스텝 명령 수 × CPI ÷ 2(886 × 7.26 ÷ 2 = 3,216, 실측 3,257; 분모는 SM당 블록-스텝 661.7이고, 3,530을 낸 620은 틀린 분모였다). A는 사슬에서 가중치 대기를 뺐지만(모형 ×1.15–1.17) 워프-스텝당 +125 명령이 staging을 429 → 1,175 사이클로 늘려 상쇄했다; A 근처에서 명령 +1 %는 사이클 +1.2–1.3 %. **다음 라운드 `q3gemmb`**(ee, M; q3fix3 착륙 뒤 — 같은 `gemm.rs`): `leanA2`(A의 16 B `cp.async`, 복사 코드 청크당 6명령) → `nobr` + `hh` → `ntout`, 전부 비트 동일, 단계마다 SASS 스텝 경로 명령 수를 타이밍 전에 컴파일로(목표 876/874 → 740/770), 레지스터 ≤ 128·spill 0, 그다음 같은 임대 A/B(벤치 팔 T4096·T512와 pp). 예측[유도]: `gemm_q4k` T4096 1,476 → 1,160 µs(1,120–1,210), T512 282 → 197 µs(191–214), pp4096 8,024 → ≈ 9,070(8,870–9,230), pp512 6,815 → ≈ 8,470(7,920–8,800; P 512 커널 몫이 유도값이라 넓고, P 512 nsys 한 번이 핀). `gemm_q6k`는 몸체를 공유하지만 `nobr` + `ntout`만 맞는다(210 B 슈퍼블록이라 16 B `cp.async` 불가, ×1.05–1.10 유추); dense Q4_K GEMM은 같은 엔트리라 같은 비. 같이 넣을 것: SASS 경로 추출기(모형 사본 `ctrl.py`·`prog.py`)를 `tools/`로 올려 스텝 명령 수를 컴파일 래칫으로(M), `tools/ref/ncu-gpu.sh`에 `SourceCounters` + `--export` + `--import --page source`(모형 확인 런용, S), `gemm.rs:77` 주석이 모형·측정과 반대(XS). 남긴 것: `gemm.rs:773-784` 저장 꼬리(레인당 STG 32개 직렬, 64-bit 주소 재계산, 꼬리 528명령, S), `:632`·`:664` 프롤로그의 런타임 나눗셈 둘과 의존 LDG 사슬(XS–S). smem을 안 늘리는 대안 `ldgE`는 단독 ×1.045(비동기만, 벌크 없음).
- **q3tail 보고 도착**(09-26 아침, 설계, `docs/research/q3tail-design-report.md`, 박스 실행 0): 꼬리는 평평하다 — 레버 하나로 창의 2 %를 넘는 것은 FA뿐이고, 사다리 전체가 창 −55…−72 ms(라운드 여섯일곱). 순위[유도, P 4096 창]: ① **H1** head_norm 합을 f32로(−7.4…−10.0 ms, S, **비트 이동** — 디코드 포함, `NORM_BAND`·호스트 전사·e2e 대역 재유도) ② **Q** `GemmAct`에 q6·s8·d8만 쓰기(아무도 안 읽는 q3·q4 면 층당 117.4 MB, −8.2…−8.5, S, 비트 동일, q3fix3 뒤) ③ **FA** flash 명령 다이어트(−9…−17, M, 비트 동일, SASS 루프 1,292 → ≤ 750을 타이밍 전에 컴파일로) ④ F4 add → O GEMM 에필로그(−6.6…−7.0, S–M, q3fix3·q3gemmb 뒤) ⑤ H2 q-노름 + rope → flash 프롤로그(−9…−12, M, H1·FA 뒤) ⑥ F2 norm + quant 한 패스(−7.7…−9.6, M, q3fix3·Q 뒤) ⑦ F3 attn-out quantize → flash 에필로그(−5.7, FA 안이면 S) ⑧ FS/FB 위상(ncu 판정 뒤). 예측[유도]: 상위 둘 pp4096 8,280–8,330·pp512 7,000–7,030, 상위 다섯 8,710–8,980·7,210–7,300, 전부 8,990–9,350·7,400–7,540; q3gemmb와 시간이 더해져 ≈ 9,420(상위 둘)…10,500(전부). F1(swiglu를 gate/up GEMM에 접기)은 누산기 2배로 레지스터 다이어트와 정면 충돌이라 기각. **다음**: q3gemmb 착륙 뒤 FA(M) → Q(S) → H1(S); flash ncu 한 번(층 24 한 launch, 스톨 구성 — `math_pipe_throttle` ≥ 25 %면 FS, `short_scoreboard` + `wait`면 FA만, `no_instruction` > 10 %면 i-캐시)을 다음 시팅에 끼운다(예측: 클록 1.46–1.55 GHz, 텐서 56–60 %, 스케줄러당 발행 0.36–0.40). 찾은 것: `gate_qwen3moe_e2e.rs:86-89` `--dump`에 GEMM ubatch 경로가 없다 — 비트 동일을 주장하는 ubatch 라운드의 교차 빌드 md5 수단이 없다(S, q3gemmb 착륙 전에 필요할 수 있다), `elem.rs:273-276` "no fused multiply-add" 주석이 틀림(`:302`가 FFMA로 컴파일; 의도대로면 `mul_rn_f32`로 비트 이동, XS/S), cuda-oxide `f32::max`가 네 명령(장부 #27, 리드 PTX 확인), `gemm.rs:927-1124` gemm_route가 블록 하나(층당 56 µs, 다중 블록이면 창 ≤ 2 ms, S–M), head의 rms_norm + quantize → `norm_quant` 한 launch(XS), `gate_gemm.rs:1553-1555`가 안 읽히는 면을 핀(XS, Q와 함께). 스펙 전제 정정: ubatch 경로는 그래프가 아니다(창의 965 커널 전부 일반 launch, 호스트가 5.4 ms에 다 넣어 카드 그늘 아래).
- **mistral.rs 공개 행 — flash-attn 빌드**(09-26 새벽 mrs-pp4096, `docs/research/mrs-pp4096-report.md`, rig-log 09-26#mrs-noflash): 박스 바이너리(`d5ae0f18f`)가 `--features cuda`로만 빌드돼(fingerprint 리드 확인) 프롬프트 attention이 eager `naive_sdpa`(층마다 32 × P × P 점수 위 일곱 패스, P 4096에서 forward당 ≈ 1.19 TB[유도]) — 토큰당 0.288 → 0.757 ms 격차 전부가 그 항[유도]. 업스트림 권장 빌드(릴리스 sm_86·install.sh·문서)는 flash-attn을 켜고 master 해당 파일은 우리와 같아 **업스트림 이슈 없음**. 공개 표에 빌드 조건 달았음(README, rig-log 09-25 행 다섯·09-26). **다음**: 지금 바이너리를 사본으로 남기고 같은 트리에 `--features "cuda flash-attn"` 빌드(`sudo -u user`, 트리 소유자; flash 커널 53개 + CUTLASS라 30분 넘을 수 있어 사용자 승인 항목 — **사용자 확인(ee 세션, 09-26 06:5x) — 빌드 06:56 KST 시작**; 빌드 스크립트 준비(착륙 전 `tools/ref/build-mrs.sh`: `taskset -c 0-31`로 nvcc 16잡, nice 19, systemd scope MemoryHigh 96G/Max 140G, `CUDA_COMPUTE_CAP` 미설정 — cudaforge가 이 변수에 rerun을 걸어 설정하면 커널 크레이트 전부가 다시 빌드된다; 임대는 잡지 않고 시작 때 임대가 잡혀 있으면 rc 75, 그 창에는 시팅을 열지 않는다 — 69 통지)) **측정(09-26 08:16 KST)**: 빌드는 50분 35초에 rc 0(fingerprint `flash-attn`, sha256 `8da64b84d5e5`, `flash_fwd` 심볼 43,012), 카드 `mrs-flash-qwen3`(baseline)로 한 임대 3바퀴(no-flash 팔은 넣지 않음) — pp512 **4,835**·pp4096 **7,890**으로 예측을 넘었다. 틀린 항은 no-flash 분해의 선형 항 L이다(L(512) ≤ 104.6, L(4096) ≤ 448 ms[유도], 분해는 123.9–130.4 / 575–1,044). 우리/mrs 1.411 ± 0.005 / **1.015 ± 0.009** — P 4096은 사실상 동률이고 공개 표의 가장 약한 칸이다. README 표를 교체했고 rig-log 09-26#mrs-flash에 적었다. nsys 확인은 하지 않는다(flash가 아니면 P 4096에서 이 값이 나올 수 없다). **mrsq3 보고**(09-26 10:4x, 설계, 박스 실행 0): P 4096은 청크 없이 forward 한 번이고, 두 엔진이 비기는 것은 항들이 서로 상쇄해서다[유도]. mistral.rs가 짧은 항은 FA2 −4…−24, q/k 노름·rope·KV −12…−17, bf16 라우터 −10.5…−12 ms이고, 우리가 짧은 항은 int8 GEMM +10…+61, 활성값 양자화 +4…+12 ms다. 그쪽 MMQ는 128열 타일(패딩 24 %, 우리 12 %)에 SM당 1블록·단일 버퍼이고, 전문가 × ⌈P/128⌉ 격자를 다 띄워 P 4096에서 MMQ 블록의 92 %가 빈 블록이다. P 512의 격차 30.8 ms는 거의 전부 MMQ 몫이다(+29…+38). 코드로 못 닫는 항은 P 4096의 MMQ 합 하나(300–370 ms)다. 1.10배(창 ≤ 471.9 ms)의 조건: q3gemmb 단독으로 예측의 67 %(−39.5 ms) 이상, 또는 FA+H1+Q와 함께 −4…−15 ms 이상. q3gemmb가 0이면 꼬리 사다리 전부(F2–F4, route)까지 가야 1.116–1.150배다. 레버가 없는 차이 둘은 bf16 잔차 흐름과 bf16 라우터다(우리 f32 계약이 배제). 위험: 그쪽이 빈 블록과 gather의 8배 읽기를 고치면 pp4096이 8,310–8,830[유도]. **다음**: q3gemmb A/B 시팅에 mistral.rs nsys(P 4096·512, profile 카드 초안 보고 §3.7)를 한 임대로 끼운다. 업스트림 후보(성능, 트리아지): MoE MMQ 격자 = ncols_max라 빈 블록 — mistral.rs `fast_mmq.rs:1478`, llama.cpp도 NVIDIA에서 같음(`mmq.cu:249-252`), 압축 타일 목록이 해법(M); mistral.rs gather-quantize가 x를 8번 읽음(`fast_mmq.rs:1404-1418`, llama.cpp는 `dedup_bcast`, S). 원문 `docs/research/mrsq3-design-report.md`. 도구(XS–S): `depth-qwen3moe.sh` 증인에 mistral.rs 빌드 피처(fingerprint 또는 `mistralrs doctor`의 Build features)와 `FlashAttention is enabled` grep, `:370`·`:123`·`:145-149` 문구 정정, `models/qwen3moe.sh:64-66` 두 번째 MRSBIN(flash 팔). 업스트림 후보(성능, 트리아지): mistral.rs eager 경로의 scale 패스 접기(−9 %)·causal 청크 키 자르기(−37.5 %)·flash 없는 CUDA 경고; candle `softmax_f32` 블록당 워프 1(16/48)·`__restrict__` 없음(huggingface/candle).
- **q3fix3 착륙 `6123133`**(09-26 오후, hostreset과 한 묶음 — 101개 전체 목록 중 100개 rc 0, 빨강은 표준 `dspark-graph` 63줄로 B1 착륙 때와 md5가 같음, lint 144)(09-26 아침, 브랜치 `q3fix3`, base `e9721a3`; 아래 q3fix2 남은 것 1–4 전부 구현): 거부의 단일 소유자 `q8_1_quant_vals`(32레인 `quad_finite` ballot, 거부 블록은 d8 NaN·코드와 s8 0, `refused` advisory) — 호출자 아홉 커널(Qwen3·V2-Lite·V4.1·DSpark, fixup6 `q8_1_quantize_sel`은 변경 없이 맞음), GEMM 거부 슬롯은 tile-0 블록이 NaN으로, `gate_gemm` 라우터 센티널과 거부 절 둘, `card_sel` ExpertId, 두 append CachePos, V2-Lite 라우터 비유한 로짓 거부(-inf 포함 — 전에는 확률 0으로 라우팅했다; 오버플로만 만드는 값이라 거부가 맞다고 리드 판단), `step_layer_hybrid`의 Fault가 `in_arch`로. ptx-scan md5 이동 18/94(gate_e2e)·19/146(generate_ds41) = 예측 목록과 정확히 일치, spill·blk/SM 불변, lint 144, FAIL-first 전부(스크래치 사본에서). **빨강 하나 — `gate-gpu-ds41-step` fault_case**: base는 심은 NaN이 조용히 양자화돼 호스트가 그럴싸한 활성으로 돌았고(바로 이 라운드가 닫은 조용한 실패), 이제 NaN이 호스트까지 가서 이름 붙은 거부 → `Hybrid::poisoned` + `boundary.release()` — 그리고 `GpuModel::reset()`·두 `Body::reset`이 그 poison을 풀지 않는다(`hybrid.rs:1291`), 그래서 reset 뒤 프롬프트가 죽는다. **다음 = 라운드 `hostreset`**(ee, S–M; uniondispatch가 `hybrid.rs`를 놓은 뒤, q3fix3를 main 위로 리베이스한 트리에서): `Hybrid::reset(stream)` — synchronize, 행마다 `Word::Cnt` 0(release가 남긴 `1<<30`), `served`를 카드 `Word::Gen`에, `poisoned`·`refusal`·`step_refusal`·`pair_row0` 지움; 호스트 전문가 안 panic은 종결로 둘지 라운드가 정한다; 두 `Body::reset`에서 호출(body.rs:1960은 69 서명); q3fix3와 한 묶음으로 착륙. 69에 통지(09-26). q3fix3가 찾은 것: `lib.rs:1755` `q3k_gemv_sel` 등 `_sel` gemv가 스택 밖 id 슬롯을 안 씀(항목 2와 같은 부류, S–M, q4k_sel은 69), `q5.rs:331` Q5Quant 올린 뒤 유한 블록(S), `gpu-deepseek41 hc.rs:519` HcQuant 같은 부류(S, 69), V2-Lite 스텝 양자화기가 unlabelled 싱크라 층을 못 댐(`deepseek2/dispatch.rs:588` 등, XS–S), `gemm.rs:1148` 도달 불가 else(XS), `router.rs:203` 낡은 주석(XS), `deepseek2/scratch.rs:677` 계약 한 줄(XS), `gate_p6.rs:316` 주석(XS), `gate_q4k_sel` `nan_in_a_card_column`이 거부 열 바이트를 안 봄(XS, 69).
- **hostreset 착륙 `a9fa916`**(q3fix3와 한 묶음, aa가 서명한 `AttnChain::reset`·`Body::reset` hunk 포함, FAIL-first는 커밋 메시지; `Poison::Failed`는 종결, `HybridStats`는 `Copy` 유지로 원인은 `PoisonMark`와 `Hybrid::last_poison()`으로 나눔). 남긴 것: `deepseek2/dispatch.rs:1316`·`:1333`이 호스트 슬롯의 `h_exp` 행까지 양자화한다 — 카드 슬롯만 양자화하면 부류가 닫히고, reset의 0 채우기는 복구 쪽 절반이다(S–M); `model/launcher.rs:210` `Launcher::wait`가 기한을 넘기면 상태가 `POSTED`로 남고 아무 기록이 없다(S); `hybrid.rs` `refuse_if_poisoned`가 원인을 대지 못해 게이트가 정적 문구를 맞춘다(XS); 오염되지 않은 티어의 reset은 스트림이 바쁘면 at-rest 점검을 건너뛴다(문서화됨, XS). 원래 줄:(09-26 08:3x, ee, opus): base `19bb0e4` = main `9626c7f` 위로 리베이스한 q3fix3 WIP(`gate_hybrid.rs` 두 hunk 충돌은 리드가 양쪽을 살려 풀었고, 그 트리의 `just lint`(gpu 피처) 144·rc 0). `Hybrid::reset`과 두 `Body::reset`, 69의 조건 넷(호스트 정지 확인, RELEASE 누수 없음과 리셋 뒤 실제 호스트 서비스 핀, 패닉은 재적재 오류로 종결, `HybridStats`의 리셋 수·마지막 오염 원인). `body.rs` 한 줄은 69 서명 대상이다. 착륙은 q3fix3와 함께, 그 뒤 q3gemmb.
- **q3gemmb 착륙 `ccdd3dc`**(묶음 66개 중 65개 rc 0, 빨강은 표준 dspark-graph; 벽시계 52분으로 예측 40분보다 길었다) — 측정(Qwen3 시팅 04:37 UTC, rig-log 09-26#q3gemmb-ab): pp4096 **+10.8 ± 0.9 %**, pp512 **+13.3 ± 0.5 %**, 디코드 0 — 밴드(+18…+24 / +30…+38 %) 아래라 카드 decide-below대로 착륙하고, 모형이 부풀린 항(CPI 대 창 희석)은 `gemm_q4k` ncu 소스 페이지 한 번으로 가른다. 정렬·크기 거부 절 `q4k_stack_misaligned`를 넣었다(FAIL-first: 변이에서 `ACCEPTED`). 착륙 묶음 66개는 사용자 승인. 보고(09-26 10:4x, ee; 첫 에이전트가 리밋으로 죽은 뒤 두 번째가 증거를 닫음, 브랜치 `q3gemmb` base `f6085d9`): 꾸러미 leanA2 + ntout + nobr + hh, 비트 동일(`gate_gemm` y_fnv 328/328 = base, qwen3moe kernels·e2e rc 0). `gemm_q4k` 풀타일 워프-스텝 889 → **630 / 682**(목표 740 / 770; `tools/sass_inflight.py --step`, 캘리브레이션 889/915 재현), regs 128·spill 0 — spill을 없앤 것은 §G의 (a)(b)가 아니라 ntout(isum 32 → 4)였다. ptx-scan에서 움직인 엔트리는 스펙의 둘이 아니라 넷(q3k·q5k·q6k도 공유 매크로로 재전개, 비트는 gate_gemm이 잡음). 모형 사이클 ×1.49–1.52(T 4096), pp4096 ≈ 9,800·pp512 ≈ 9,430[유도] — 레버 A도 모형은 ×1.15였고 실측 ×1.00이었으니 착륙은 같은 임대 A/B로 판정한다(카드 초안: 리드 스크래치 `cards/q3gemmb-pp.card`, 밴드 +18…+24 %). 순서: q3fix3 + hostreset 착륙 → q3gemmb를 그 위로 리베이스 → 한 임대에 q3gemmb A/B와 mrsq3의 mistral.rs nsys. 남긴 것: 새 Q4_K 정렬·크기 거부의 gate_gemm 절 없음(`gemm.rs:2322`, S — 착륙 전에 넣는다), q6k는 이제 L1에 붙음(210 B 슈퍼블록이 leanA2를 막음, 설계 M), plain walk(q3k·q5k)를 base 모양으로 고정할 매크로 인자(S), 스텝 명령 수 래칫(630/682 핀, S–M).
- **q3fa 보고, 보류**(09-26 오후, 03, 브랜치 `q3fa`, main `a9fa916` 위 미커밋): q3tail의 FA를 그대로 — 내부 타일 무마스크, u32, `max.f32`(`ptx_asm!`), f16 가중치 exp만 `ex2.approx.ftz`, 32비트 주소 증분, max가 안 바뀐 행의 재스케일 생략. 비-HMMA 1,137 → **496**, 레지스터 255 → 194, spill 0, 비트 동일(새 ubatch `--dump` md5가 베이스와 같음 — 교차 빌드 비트 핀이 이제 있다). 측정(rig-log 09-26#q3fa-ab): pp4096 **+1.06 ± 0.37 %**, 예측 +3.0…+4.2 %, 자 1.36 % 안이라 카드대로 **보류**. 레버 A와 같은 모양(한 유닛 수요를 깎았는데 스텝이 그대로)이라 합 모형이 flash에서도 틀렸다. 다음: 층 24 `gqa_prefill_flash` ncu 스톨 구성 한 번(베이스와 q3fa 둘) — 형식은 q3ncu가 넣었다(`0c0603d`, `just ncu-gpu-qwen3-pp`, 카드 `q3ncu-flash`; `q3gemmb-ncu` 카드와 한 시팅, aa의 cardtile A/B 뒤). 같은 날 mistral.rs FA2는 런치당 1.276 ms(우리 1.854, 다른 창)라 flash 틈 ≈ 28 ms는 명령 수가 아닌 곳에 있다. q3fa가 찾은 것: `flash_gqa_prefill.rs:600` `1.0 / s`가 줄 밖 div 호출(XS), scale·log2e FFMA 접기(워프-타일당 −32…−64, **비트 이동**, S), 행 합을 1로 채운 n8 열 HMMA로(비트 이동, S–M), `warp::shuffle_xor_f32`의 BRA.DIV(XS), 풀린 레지스터 61개는 H2·F3 에필로그 몫; cuda-oxide `f32::max`는 SASS에서 4가 아니라 3명령(장부 #27 정정).
- **ncu 시팅 16**(09-26 08:26–08:28 UTC, rig-log 09-26#q3ncu-s16, 설계 원문 `docs/research/q3flashlit-design-report.md`): 층 24·P 4096 flash 한 런치를 세 커널에서 쟀다. 경과 SM 사이클은 main 2,911,224, q3fa 2,773,303(−4.7 %, nsys로 환산 ≈ 1.77 ms라 유도 1.70–1.78 안), FA2 2,141,803이다. 텐서는 56.1 / 59.1 / **81.1 %**로 FA2가 카드 밴드(86–96) 아래다 — 목표는 텐서 천장이 아니라 FA2다. no_instruction은 모두 1 % 아래라 fetch 읽기는 죽었다. q3fa는 math_pipe_throttle 27.4 %(FS 조건 충족), long_scoreboard 18.1 %(FA2 2.1)다. **새 항**: L2→SM 읽기 섹터가 우리 1,547/블록-타일(49.5 KB), FA2 1,040(33.3 KB)으로, 설계의 "같다"가 틀렸다 — 리드가 다시 셈: 1.5 × (K+V) + Q + n_keys = 102,959,104로 실측과 80섹터 안에서 맞는다 — 272 B로 패딩한 smem 행(`mma_row_words`)의 홀수 행에서 cp.async 섹터가 갈라진다는 가설. `gemm_q4k` 소스 페이지도 80 B 행 가중치 LDGSTS를 ncu의 "L2 Theoretical Sectors" 기준 정확히 1.5배로, 활성 타일(144 B 행)은 1.62–1.75배로 보인다. 치료는 FA2식 XOR 스위즐(비트 동일, smem만), 확인은 패딩 32 B 탐침. 설계 라운드 **q3fstep**(opus, 종이, FA2 스텝 모양 + 프롤로그 다이어트)에 실측을 넘겨 재개했다. `gemm_q4k`는 1.746 M 사이클(착륙 전 2,190,925에서 −20.3 %)로 카드 밴드 1.44–1.47 위 → decide-above: 다음 GEMM 라운드 전에 소스 페이지(`/root/bloomery-data/ncu/ncu-gemm-gemm_q4k_moe_t4096-082817.source.csv`)의 명령별 스톨을 읽는다. 러너 결함: `BLOOMERY_NCU_SOURCE=1`이면 ncu `--log-file`에 `==PROF==` 줄만 남아 details 페이지를 건너뛰고 rc 3 — 메트릭 행 유무로 판정하게 고쳤다(`tools/ref/ncu-gpu.sh` source_pages).
- **q3gemmsrc 보고**(09-26 오후, 조사, 원문 스펙 폴더 `report-q3gemmsrc.md`): `gemm_q4k` 1.746 M과 모형 1.44–1.47 M의 간극은 명령 수에 비례하지 않는 스텝당 항 셋 — barrier(+179), math_pipe_throttle(IMMA 32개/워프-스텝, +227), mio_throttle(staging·LDS 연발이 더 촘촘해져서, +481 워프-사이클/워프-스텝) — 이 거의 전부다(+887 / +904). 레버 A와 q3gemmb의 두 빗나감이 같은 뿌리. 레버: **F1 + F2**(스텝당 BAR 하나 + 다음 스텝 staging을 compute 사이에; 루프 불변 열 주소를 밖으로, 비트 동일, M, 런치 1.43–1.59 M, 창 −21…−40 ms[유도]) → **q3gemmc 판정 밴드 위, 착륙 안 함**(시팅 19, rig-log 09-26#q3gemmc-ncu, `docs/research/q3gemmc-report.md`: 1.746 → 1.715 M 사이클, −1.8 %; 배리어는 워프-스텝당 562 → 345로 예측대로 줄었지만 옮긴 복사가 주소 레지스터 한 쌍 `R52:R53`을 돌려써 long_sb 76 → 349, 계산 안 short_sb 615 → 848, 부분 타일 3,243 → 3,533이라 pp512 회귀 공산) → **q3gemmd 착륙 안 함**(시팅 20, rig-log 09-26#q3gemmd-ncu). T = 4096 두 런치의 중앙값(둘의 평균)이 main 1.7528 M, F2 단독 1.7535 M, 트리 1.7854 M 사이클이다 — F2는 0이고(+0.04 %) 트리는 +1.9 %다. F2는 복사 구간에서 명령 28.6개와 206 워프-사이클을 뺐지만, 첫 배리어 +101과 계산 +43으로 돌아와 스텝은 −45에 그쳤다. 복사가 촘촘해지자 그 구간의 `lg_throttle`이 17 → 126으로 올랐다. 스테이징은 복사의 MIO·LG 드레인에 묶여 있으니 주소 작업보다 F3(복사 명령 수 줄이기)가 먼저다. 트리의 JIT 목록은 `ldgsts-war` n = 0이라(F2 1, main 5) WAR는 항이 아니었다. T = 512는 두 런치가 1.4–2.2 % 갈려 무효다. 도구만 착륙했다: `sass_inflight.py`의 `--bars-per-step`과 `ldgsts-war`(`2997a58`; 먼 루프 운반 쓰기(+401)를 가까운 쓰기와 같게 세는 것은 남음, `:418`, XS). 커널은 성능 라운드 정지(09-27 사용자 결정) 동안 보류하고, 다음 GEMM 라운드는 아래 gemmpipe 순위에서 연다. 원래 줄 — (03, opus, base `1e6d803` = q3gemmc, 보고 원문 스펙 폴더 `report-q3gemmd.md`): F1을 빼고 main의 두 배리어 순서로 돌아가 F2 + 복사 주소 쌍을 WAR 없이(`sass_inflight.py --step`의 `ldgsts-war` n = 0, 새 점검 FAIL-first 있음) + s8·d8 복사를 워프 4–7로 + 가중치 복사를 먼저; 비트 동일(`gate_gemm` `y_fnv` 328/328, ubatch `--dump` md5 여섯), ptxas 워프-스텝 풀 630/685 → 599/652·부분 656/709 → 624/677, 네 엔트리 레지스터 ≤ 128·spill 0, lint 144. 종이 위에서 F1은 두 T 모두 F2 단독을 못 이긴다(부분 타일이 P = 512 전부). 계산값 T4096 **1.57–1.66 M**(main 1.746 M, −5…−10 %)·T512 **0.30–0.33 M**(main 0.337 M[유도], 페이지 없음), F2 단독 바닥 팔과 0.4–1.5 % 차이; 카드 `q3gemmd-ncu`·`q3gemmd-ncu-t512`(profile, 시팅 20 = main·F2 단독·q3gemmd × 두 T, F2 단독 바이너리는 박스 aux `~/repo/bloomery-q3gemmd-f2`) → decide-in이면 pp A/B 카드를 실측 비로 쓰고 그것으로 착륙. 스펙 밖: 저장 에필로그 5.8 %(원소마다 `slot_sh` LDS, S), 스텝 모양 래칫(599/652·BAR 2·war 0을 핀하는 컴파일 시점 게이트, S–M), `oxart_jit`가 JIT 이미지를 덤프하지 않음(재는 코드는 JIT, M), gate_p8에 `gemm_q6k` 팔 없음(Qwen3 ubatch 경로, S); F3 s8/d8 모음(−3…−7 ms), F4 스위즐·적재 재배열(L2가 벽이 아니라 0…−5.7 ms). 섹터 과잉은 가중치 ×1.625(smem 80 B 행 + 전역 144 B 슈퍼블록의 16 B 어긋남, 스위즐만으로는 ×1.25), 활성값 ×1.5, 헤더·s8 ×2, d8 ×8. 남긴 것: 부분타일 루프 CPI 8.33·샘플 11.4 %(S), 저장 꼬리 5.8 %(S), `ncu-gpu.sh` details에 fmaheavy·lts 섹터·ldgsts 웨이브프런트 추가(S).
- **gemmpipe 보고**(09-26 밤, 조사, 원문 스펙 폴더 wave-m7 `report-gemmpipe.md`, 모형 스크립트 `specs/wave-m7/gemmpipe-tools/`): `gemm_q4k` T = 4096 main 1.746 M 사이클에서는 어느 유닛도 스텝을 채우지 않는다(issue 50.6 %, IMMA 35.4 %, L1TEX 52.6 %, L2 66.5 %, DRAM 31.5 %). 벽시계가 워프 사슬 지연의 합이라, 값이 있는 레버는 ILP나 점유를 바꾸는 것뿐이다. 순위(main 대비 점추정[유도]): ① c1a — s8을 n-tile 하나 앞서 적재하고 imin을 dp2a/dp4a로(T4096 −6.6 %, T512 −4.0 %, 같은 정수 imin이라 비트 동일; IMAD short_scoreboard 445를 겨눈다) ② c3 — LPT 타일 순서(T4096 0…−1.7 %, T512 −2.3 %, 비트 동일) ③ c1b — B·d8을 n-tile 하나 앞서(−2.3 % / −4.5 %) ④ c2 — 부분 워크 tier(c1b 뒤 T512 −2.4 %, i-cache +58 KB). 합은 T4096 −10.8 %(≈ 1.56 M), T512 −35…−43 k 사이클(DRAM 80 % 천장). 모형은 main에서 −0.4 %, q3gemmc Δ를 14 % 크게 잡았다. 3단계 파이프라인은 2 블록/SM에 들어가지 않아 버리고, stream-k는 합 순서가 바뀌어 버린다. T = 512는 페이지가 없어 전부 [유도]다. 성능 라운드 정지 중이라 `gemmsplit`·`q3act` 뒤에 연다. 스펙 밖(XS–S): `ncu-gpu.sh:234` GEMM 팔의 `GEMM_SECTIONS`에 LaunchStats·Occupancy가 없다(q3pp 팔 `:512`에는 있다); `sass_inflight.py`에 n-tile별 LDS→첫 사용 거리 행(컴파일 시점 래칫 후보, S–M); mistral.rs `moe_grouped.cu:814` 바이트 단위 가중치 복사와 `:773` 토큰 청크마다의 재읽기(업스트림 가설 — FAIL-first 측정 먼저).
- **q3swz 착륙**(단독 — 사용자 결정으로 q3gemmc는 빠짐)(09-26 저녁, 브랜치 `q3swz` = q3fa `39571bd` + 스위즐 `be2d6bb` + q3pp 단위 `f8d6f29`, main `cbc712a` 위): ncu 시팅 18(rig-log 09-26#q3swz-ncu, 카드 `q3swz-ncu` decide-in) — 층 24 flash 2,765,883 → **2,319,186** 사이클(밴드 2.14–2.50 M, main 대비 −20.3 %), 섹터 69,339,372(하한 +236), 텐서 70.4 %, long_scoreboard 17.7 → 7.0 %. 착륙 묶음 67개 중 66개 rc 0, 빨강은 표준 `dspark-graph`(FAIL 63줄, md5 `6a161c8c…`, B1 착륙 때와 같음)(벽시계 89분, 예측 42분 — V4.1 게이트가 3090 게이트 락을 r8host와 나눴다); pp A/B 카드 `q3swz-pp`: main `4786c1e` 바이너리 대비 pp4096 **+2.5…+4.5 %**[유도] (층 24 flash −592,038 사이클 × 48런치, 1.57–1.95 GHz에서 −14.6…−18.1 ms, 창 464.5 ms; 4바퀴 자 1.04 %). **측정**(임대 12:11–12:16Z, rig-log 09-26#q3swz-pp): pp4096 **9,268 대 8,838 tok/s, +4.87 ± 0.44 %**, pp512 7,854 대 7,714 +1.82 ± 0.86 %, 디코드 ±0.2 % 안, `[other-busy]` 0/16 — 밴드 윗선 위라 **decide-above**: 창 −21.5 ms는 28.4 M 사이클의 1.32 GHz 상당[유도]이라, 파이프라인 클록이 1.57 GHz 아래이거나 스위즐 이득이 파이프라인 안에서 더 크다 → L2 순서 레버의 값을 매기기 전에 P = 4096 nsys 한 번(profile 카드)으로 클록 항을 다시 맞춘다. P = 512 +1.8 %도 카드의 +0.5 % 스크린보다 크다(프롤로그 다이어트 몫이 짧은 키 걸음에서 크다는 것이 후보[추정]). q3swz 보고 D의 가중치·활성값 배율 표기가 뒤바뀐 것은 스펙에서 옮겨 온 오류로, `docs/research/q3swz-report.md` 리드 메모에서 바로잡았다(1.500배가 활성값 q6 복사, 1.75·1.625·1.607배가 가중치 qs). 다음 flash 레버: long_sb 7.0 % > 5 %라 카드대로 L2 순서(헤드 묶음 LPT, DRAM 재읽기 ≈ 55 MB)가 fstep보다 먼저 — 다만 long_sb 7.0 %가 다 사라져도 1.29 ms 런치의 ≈ 90 µs × 48 ≈ 4.3 ms, 창 ≈ 448 ms의 **≤ +1 %**[유도]로 4바퀴 자 안이라 A/B 카드가 아니라 ncu 프로파일 카드로만 재고, GEMM 레버 뒤에 연다; 출력 `STG` 64개가 2.0배(4 B 쌍 저장, 67 MB, S). q3swz 스펙 밖: 기기 쪽 소프트웨어 `f32_to_f16_bits` 사용처(`flash_gqa.rs:532-533`·`flash.rs:462-463`·`rope_neox.rs:215-219`·`fused.rs:369,395-396`)를 전수 게이트가 있는 헬퍼로(각 S, 비트 동일), `f32x2_to_f16x2_bits` 쌍당 11 → 8 SASS(XS), `sass_inflight.py --segments/--prologue`(S), q3pp summary에 기대 섹터 한 줄(XS). 원래 줄 — **q3fstep 보고 → 라운드 `q3swz` 비행 중**(09-26 오후, 03, opus, 브랜치 `q3swz` = main + q3fa 커밋 `a2a4ed5`): flash K/V 타일 XOR 스위즐(비트 동일, smem −2 KB) + 프롤로그 다이어트(`cvt_f16x2_f32` + NaN select, 2³² 전수 게이트) + ncu 요약의 명령별 L2 섹터 초과 줄. 예측(카드 `q3swz-ncu`): 층 24 flash 2.14–2.50 M 사이클(q3fa 2,773,303), 섹터 69.34 M ±0.1 %, pp4096 q3fa 대비 +1.8…+4.4 %[유도]. q3fa는 이 라운드와 한 묶음으로 착륙(단독 +1.06 %는 L2 벽에 먹힌 값). FA2 스텝 모양(fstep)은 S 뒤 long_scoreboard ≤ 5 %일 때만(0…−7 %). **시팅 17(09:23 UTC, rig-log 09-26#padprobe): 기제 확인** — 288 B 행 탐침의 섹터 69,339,067(하한 69,339,136), q3fa 소스 페이지의 K/V LDGSTS 1.5008배·Q 1.00배, 두 카드 decide-in. 같은 페이지에서 출력 `STG`가 이상값의 2.0배(쓰기 67 MB가 섹터로 두 배 — flash 에필로그, S, q3swz 뒤). 러너 결함: `BLOOMERY_NCU_SOURCE=1`이면 q3pp 요약이 details 페이지의 사람용 단위(Ghz·MB·B)를 원시 단위로 읽어 클록 0.000 GHz·DRAM 150 B로 찍는다(XS–S, `tools/ref/q3pp.py`, q3swz가 그 파일을 쥐고 있으니 착륙 뒤). 같은 부류의 다른 자리: cp.async를 쓰는 곳은 `gemm.rs`·`flash_gqa_prefill.rs`·`qwen3moe/router.rs` 셋뿐이고(aa 확인, V4.1 쪽은 일반 로드), router의 목적지는 패딩 없는 줄이다.
- **q3review 보고**(09-26 저녁, 읽기 전용 리뷰, 원문 스펙 폴더 `report-q3review.md`, 트리 `q3swz` `e4c501a`) — **09-27 처분 현황**: ①은 q3rope 착륙(`ade3f76`)으로 닫혔다. ③의 prefill flash 정렬 검사, router `tokens`의 두 뜻, SAFETY "as …" 셋, R6 assert 둘, `blocks_for`의 `pub`, router 할당 본문 사본은 q3prune(`fca8171`)이 닫았다. 남은 것은 아래 「03 재구성이 남긴 것」에 라운드별로 옮겼다. 원래 줄: R-규칙 발견 39개(gemm 18·flash_pf 5·ubatch 8·prefill 2·dispatch 2·router 4)와 규칙 밖 성능 셋. 오늘의 호출자로 닿는 틀린 결과는 없고, 매 프롬프트 닿는 것은 자원 누수 하나다. 처분 — ① **P3·P2**(프롬프트마다 토큰당 rope 행 libm 128회, 이미지 `cap·131` 워드 전체를 0으로 채우고 통째로 복사, 둘 다 첫 런치 앞 직렬) → **라운드 `q3rope` 비행 중**(03, opus, base `e4c501a`; 로드 때 카드에 rope 표 `ctx·HEAD` f32를 두고 `io.cs`는 그 창, 이미지는 토큰 워드만 닿는 만큼 복사, `stat prompt` 줄, 호스트만·비트 동일, 카드 `q3rope-pp`) ② **P1**(`GemmAct` 양자화기 둘이 GEMM이 안 읽는 q3·q4 면을 층당 117.4 MB 씀 — q3tail 사다리의 Q, PTX 이동)과 **`gemm.rs`의 나머지**(`:620–624` 네 계약의 `requires`에 `n_slots <= act_cols·slot_div`·`slot_div >= 1`; `:1186–1187` 상한 밖 클램프를 계약과 fault로; `:1356` 타일 표 넘침이 `ExpertId` site로 찍히는 R11; 엔트리 머리 R14와 SAFETY "as …" 여섯; 타일 워드 `const fn`; 슈퍼블록 크기 R6 assert; 파일 밖 참조 0인 `pub` 넷) → q3gemmd 착륙 뒤 `gemm.rs` 한 라운드 ③ **03 fixup S 묶음**(q3rope·r8host 착륙 뒤): 창 수명 R28(`ubatch.rs:414–426`·`:276–300`·`prefill.rs:231–238` — 지금은 `unsafe fn` + `# Safety`; 창을 쥔 채 `set_ubatch`면 해제된 범위를 읽는다), prefill flash 정렬 검사(`flash_gqa_prefill.rs:374–378`·`:457–461` — `enqueue`가 `q` 8 B·`kc`/`vc` 16 B 정렬을 이름 있는 오류로; 지금은 끈적한 misaligned-address), router `tokens`의 두 뜻(ubatch용 `RouterOut`에서 m 9–4096이 호스트 검사를 지나 이름 없는 `GpuError::Launch`로 나감), XS 묶음(SAFETY "as …" 셋 — flash_pf 둘·router 하나; `prefill.rs:140–142` SAFETY가 drop 순서를 틀리게 댐; R6 assert 둘 `HEAD == 128`·`N_EXPERT == 128 && N_USED == 8`; R13 `pub` 둘; `dispatch.rs:325` 스케일 사본; router `with_tokens`·`for_ubatch` 할당 본문 사본; ubatch `enqueue`의 인접 `usize` 둘과 `ctx_max` 사본), 그리고 gfix가 넘긴 `hybrid.rs:1813` `serve_batch` poison 어긋남(위 gfix ②) ④ **트래커**(열어 둠): R2 뷰 타입 `DeviceView<'a, T>`(M — 창 호출부 16곳의 수명 논증과 `tensor.rs:21–30` 창마다 `Arc<CudaContext>` 강한 참조가 영구히 오르는 누수를 함께 닫는다; 지금은 `CudaContext::drop`이 끝내 안 돈다), R15 `gemm.rs` 2,415줄을 소유자별로(M), R12 `enqueue_gemm` 138줄의 검증 분리(S), R8 인자 수(`enqueue_gemm` 8·`attention` 9, S), R14 레코드 필러 셋(`ubatch.rs:256–268`·`prefill.rs:188–204`·`body.rs:380–391`, S — q3rope가 첫째를 바꾸니 그 뒤), `GemmAct`가 `Q8Act` 사본(S), `GpuError::Launch`에 엔트리 이름(`lib.rs:92`, S — 런처들이 `requires`를 손으로 다시 검사하는 이유), Q6_K 오프셋 맨 숫자 사본 셋(XS–S).
- **mistral.rs nsys**(rig-log 09-26#mrs-nsys, 카드 `mrsq3-nsys`): P = 4096 MMQ 합 **351.9 ms**로 예측 300–370 안 → 사다리 순서(q3gemmb, FA, H1, Q) 유지. flash 61.2 ms(×48), P = 512 MMQ 83.8 ms.
- **udfix 착륙 `7d9e139`**(09-26 오후; 93개 중 91개 rc 0 — 리드의 bench hunk fmt-check 빨강은 고쳐 정적 셋 재실행 녹색, 나머지 하나는 표준 dspark-graph; aa 서명 `chain/ffn.rs` `union_scratch` 포함, 1,024슬롯 스크래치 42.57 MB 감소[유도]; 시간 A/B는 유도 −0.04…−0.17 ms/층-배치로 자 안이라 안 함). 남긴 것: `hybrid.rs:1919` 거부 경로의 x 전체 `to_vec`(XS), `reuse_slices`가 std의 in-place collect에 기댐(S), 디코드 `HostLayer::experts_into`가 토큰마다 전문가별 `expert()` — 호출당 `stack()` 한 번으로(XS + 같은 임대 A/B), `sum_col`의 (열, 전문가)마다 이진 탐색 둘(M), `ops.rs` 4,579줄 → `ops/union.rs` 이동(M, 이동 클래스), V2-Lite `MoeBlockPlan::build`는 적재 때 fused 검사 없음(S, 설계 판단). 원래 줄 — (03, opus, base `a9fa916`) — 아래 원래 줄의 항목에 `UnionCall::run` 소유자·로드 시 거부·게이트 공백·참이 아닌 주석. 원래 줄:
- **09-26 오후 착륙 — cardtile(T)·fixup7c·fixup7b·attndead**(main `efc202f`, 스택 `237321a`·`ff6afb6`·`e4c37cf`·`c0e6695`·`ff381f2`·`efc202f`): 착륙 묶음 `just affected` 전부 93개, 벽시계 68분(예측 43–55분[유도]보다 길다 — A 레인 62분, B 20분, X 6.5분으로 3090 고정 레인이 벽이었다) — 92개 rc 0, 빨강은 표준 `dspark-graph`(FAIL 63줄, md5 `6a161c8c…`, B1 착륙 때와 같음); 0c0603d·9c24cd3 위로 리베이스한 뒤 정적 여섯(check-recipes·fmt-check·check·lint 144·check-comments·check-arch) 녹색. **A/B**(rig-log 09-26#cardtile-ab, 카드 `cardtile-pp`, 2바퀴, busy 0/8): 산문 pp512 173.6 → **216.1**(1.245 ± 0.060, 밴드 +17.1…+25.2 안), pp4096 250.3 → **292.1**(1.167 ± 0.011, 밴드 +15.8…+22.8 안), 디코드 그대로 → decide-in: T 유지, G로. 벽을 줄인 것은 `wait`(30.7 → 17.5 ms/층-배치)다 — expert 팔은 shadow가 union을 넘어 다음 층 route가 그 꼬리 뒤에 줄을 섰다. **틀린 항**: `card_in`이 P 512에서 23.1로 예측 17.8 [15.5–19.9]보다 16 % 길다(P 512에선 그늘 아래라 0). P 4096 산문에서는 카드 22.5 + 21.7 = 44.2, 호스트 39.1 + 4.7 = 43.8 ms/층-배치로 맞서므로, G 뒤에는 산문에서 카드 항이 벽에 걸린다 → **후속 `gtocc`**(G 착륙 뒤): GT 커널 ptxas `-v`·ncu 한 번(카드의 decide-below 조치), 게이트·업 분할 여부; streampaper의 시간선에도 이 값을 넣는다.
- **09-26 저녁 착륙 — G(prefillgroup)**(main `eb3e08a`·카드 `e690f54`): 착륙 묶음 29개 31.7분(예측 33.5분[유도]), 빨강은 표준 `dspark-graph`(63줄, md5 같음). 리드 리뷰 뒤 사용자 지적("무거운 실험만 반복, 코드를 읽어라")으로 **착륙 범위 규칙 개정**(AGENTS `56c1b47`: 호스트만 바꾸고 ptx-scan이 같으면 바뀐 경로의 게이트만). **A/B**(rig-log 09-26#prefillgroup-ab): lcg pp4096 G2/G1 **1.204**(1.177 · 1.232; 1바퀴 G2 행은 임대 첫 실행이라 prologue 1,018 ms), `wait` 17.8 → 0.8, chain 비 0.814 · 0.810 → decide-in. **후속**: ① `gfix` 비행 중(greview M1 — 같은 그룹에서 fault 뒤 fault 아닌 오류가 오면 poison 안 됨, G 이전부터 있던 부류; L1 가짜 hole, L2 stage 키, L3 반쪽 통계; 보고 원문 `specs/wave-m6/report-greview.md`) ② VRAM: G2의 `vram_free_load` 0.783 GB로 plan의 1 GiB 마진 안 — 세트 3벌 규칙(홀수 꼬리)을 꼬리 g=1로 바꾸면 +119 MB만(S), hoststream 링을 들이기 전에 정한다 ③ 흐름 모형 보정: G1 기준 모형 208.2 대 실측 200.4, lcg `union` 63.3 대 68.7–69.1 — `streampaper`(보고 `specs/wave-m6/report-streampaper.md`, 브랜치 `streampaper` 미착륙)의 스트리밍 모형과 함께, `cardinread`(보고 `specs/wave-m6/report-cardinread.md`)가 찾은 τ(타일당 67.3 µs, 산문의 활성값 작업집합 11.3 MB > L2)로 τ를 (m 혼합, 층당 카드 슬롯)의 함수로 고친 뒤 착륙 ④ `gtocc`는 열지 않는다 — cardinread: G 뒤 card_in 레버의 가치는 pp4096 ≤ 0.9 %, 재독 가설을 가를 ncu 카드 초안(`scratchpad/cardinread/gtdram.card`)은 호스트 선이 내려간 뒤 다른 시팅에 묶는다 ⑤ 다음 레버는 호스트(h3tile-b, hoststream 2·3단계; streampaper: G 2에서 스트리밍 +6.8 %, G 8에서 +36.3 %[유도], G 기본값 인상은 3단계와 같은 착륙).
- **임대 중 빌드가 하루 두 번, 그리고 가짜 "잡힘" 한 번**(09-26: 03:12Z 03의 check·lint가 aa의 B1 시팅 중 — 1바퀴 무효; ~08:40Z aa의 `just fmt-check`가 03의 ncu 시팅 16 중; 정정(03 확인, 박스 저널): 09:35:55Z에는 임대가 없었다 — gfix의 `flock -n <lease> true` 탐침이 rc 1을 받은 것은 **탐침끼리의 충돌**이다. `flock -n … true`는 그 자체가 몇 ms짜리 배타 잠금이라 동시에 들어온 탐침(09:35:50·09:35:54 다른 세션, `gpu-gate.sh:41`의 `any` 카드 선택도 5초마다) 하나가 가짜로 "잡힘"을 받는다(`lease.sh:119` 주석이 이 경우를 말한다). 그 라운드는 확인과 빌드를 한 명령에 묶어 rc 1이 빌드를 막지 못했으니, 진짜 임대였어도 막지 못했을 것이다). 스펙 문장(「박스 명령 전에 flock -n」)은 두 번 지켜지지 않았고, 셋째는 지켰지만 탐침이 틀렸다 — 규약은 지시문이 아니라 러너가 가져야 한다. **구조 봉쇄 후보 `boxlease`(S)**: ① 탐침의 단일 소유자 — `lease.sh`에 `lease_held`(공유 잠금 `flock -s -n <lease> true`: 탐침끼리는 부딪히지 않고 배타 임대가 있을 때만 실패; `lease_take`의 배타 `flock -n`이 공유 탐침과 겹치면 기존 대기 루프로 넘어간다) 하나를 두고 `gpu-gate.sh:41`·`gate-batch.sh:931`·`build-mrs.sh:62`·`lease-hold.sh:59`·스펙 문장이 그것만 부른다(03 제안 09-26, aa 쪽 픽스업으로); ② `tools/box.sh`가 원격 명령을 돌리기 전에 임대(`/root/bloomery-cpu.lock`)와 홀드 파일을 스스로 읽고, 잡혀 있으면 명령을 돌리지 않고 기다리거나(상한 뒤 rc 75) 이름 붙여 거부한다. 예외는 임대를 쥔 러너 자신과 그 자식(서술자 9 상속)뿐; 읽기 전용 조회(`BLOOMERY_BOX_READONLY=1` 같은 명시 옵트인)는 통과. FAIL-first: 임대를 쥔 채 `just check`가 거부되는 것. 러너의 빌드 단계는 임대를 잡기 전에 돌므로 영향 없음.
- **09-26 저녁 착륙 — gfix(`80e9c9c` 항목 · `dfbbb00` 순수 이동)과 흐름 모형(`3693dd9`, streampaper + flowg)**. gfix는 **좁힌 착륙 규칙의 첫 적용**: 정적 넷 + `gate-gpu-ds41-prefill`(G2·G1) + faults + step + ptx-scan 9개, 13.6분, 전부 녹색(전체 목록이면 29개 약 32분); ptx-scan 표·md5 316줄 base와 같음, 번들 바이트만 1,608,671 → 1,608,685(`.shared` 번호, nvlabs-ledger §11); 리드가 경계 밖 `body.rs` rollback hunk를 얹었다. **gfix가 남긴 것**(보고 `specs/wave-m6/report-gfix.md` §5): ① `faultstep`(aa)은 09-26 밤 착륙(`7197e22`·`0edc484`, 아래 항목) — `crates/gpu/src/model.rs:896` `note_fault`의 step 경로(`:853` step, `:952` step_pair, `:1310-1316` run_rows)에 같은 구멍: Fault 아닌 오류가 fault word를 읽지 않고 반환돼 롤백 뒤 다음 readback이 지난 fault를 낸다 — `note_fault` 한 곳이 세 경로와 qwen3moe prefill까지 닫는다(03 동의, model.rs는 03 라운드가 안 만짐); `GpuError::Fault`에 원인 오류 필드(fault로 바뀐 비-fault 오류의 문구 보존, S)를 같이 ② `hybrid.rs:1813` `serve_batch`가 어떤 오류든 tier를 poison — 모델 poison과 어긋남(03 몫, r8host 착륙 뒤) ③ `chain/attn/batch.rs:494` `marked`가 실패한 그룹을 넘어 산다(XS) ④ `FfnBatch::new` `[cap, sets]`(L4 잔여, XS) ⑤ greview L6–L11(XS 묶음). **흐름 모형이 남긴 것**(보고 `specs/wave-m6/report-flowg.md`): ⑥ 교정 측정 하나 — `BLOOMERY_CED=off` lcg 목록 없음 P 512·4096 한 임대(약 8분, 예상 두 P 모두 union 70.06 ms/층-배치[유도]; 같으면 CED 꼬리의 작은 T 호출, P 4096이 +1 ms면 호스트 클럭) — 엔진이 아니라 예측을 바꾸는 측정이라 다음 시팅 묶음에 끼울지만 판단 ⑦ `route-4096`(P 4096 route 창 0.4–1.0 ms 과소)은 P 4096 nsys 한 번 ⑧ stat 줄의 배치별 `union_host_slots`/`union_lb` 분리(S) — `prose_phi_4096` 0.382가 밴드 [0.395, 0.586] 밖인 것을 판정 ⑨ **`depth-ds41.sh`의 첫 실행이 차갑다**(S14·UD·B1·PG에서 매번 되풀이된 예외 — 버리는 워밍업 실행 하나, S) ⑩ `q4k_sel.rs:114-116` `tile_cap`이 호스트 슬롯까지 세어 격자의 lcg 79 %·산문 47 %가 빈 블록(S) ⑪ **산문용 카드 레버 GT (e, ρ, t) 블록 순서**(cardnext §2.3, S, 48-레지스터 게이트) — 먼저 `scratchpad/cardinread/gtdram.card` ncu(3분; 층 10 P 512 GT `dram__bytes_read` 재독이면 3.41 GB, L2가 잡으면 0.72 GB[유도])로 기제를 가른 뒤 ⑫ 흐름 모형의 `decode_tok_s` 42.9는 09-25 plain 44.8로 낡았다(XS).
- **09-26 밤 착륙 — faultstep(`7197e22` `note_fault`의 단일 소유 · `0edc484` `GpuError::Fault { behind }`)**: 좁힌 착륙 규칙의 두 번째 적용 — 정적 일곱(check-recipes·check-rustflags·check-comments·check-arch·fmt-check·check·lint 144) + 바뀐 경로의 게이트 열넷(lib·e2e·hybrid·qwen3moe-e2e·gemm·ds41-step·-prefill·-long·-faults·-skew·-draft·-dspark-loop·-chat·-serve) + ptx-scan 둘(generate_ds41·gate_e2e), 24.1분(예측 23.5분[유도]), 전부 녹색; ptx-scan 표·md5가 base(`fa61362`)와 같다(generate_ds41 318줄·gate_e2e 204줄, diff 0; 번들 바이트만 1,608,685 → 1,608,662와 2,786,859 → 2,786,857로 엔트리 밖 `.shared` 번호, nvlabs-ledger §11 — generate_ds41 스캔은 원장이 거짓 skip해 리드가 A6000에서 다시 돌렸다, 아래 항목). `just affected`가 고른 60개 중 뺀 46개는 목록 머리에 이름으로 적었다(`GpuModel::{step, step_pair, run_rows}`를 부르지 않는 bin들; `dspark-graph`는 표준 빨강). FAIL-first 둘: 고치기 전 트리에서 step 게이트의 새 케이스 "fault behind an error"가 FAIL(라운드), `behind: None` 변형에서 같은 케이스만 FAIL(리드 배치, 나머지 케이스 PASS). `gate-gpu-ds41-faults`: 라운드에서 두 번 빨강(22–23번째 스텝부터 minflt가 핀 2를 넘음 — 1차 최대 3, 2차 38; 두 번 모두 다른 트랙 `gate_deepseek41_skew`가 로드 중, kswapd0·kcompactd0 동작)이었고 착륙 배치의 solo 레인에서는 초록(46 s) → 라운드의 두 빨강은 간섭으로 판정. **남긴 것**(보고 §4·§7): ① **eager 하이브리드의 wait→serve 창**(S–M) — 층의 wait를 건 뒤 serve 전에 정적 런치 오류가 나면(`chain/ffn.rs:1095–1098`의 eager 팔, overlap 끔이면 `:1270` 뒤; `deepseek2/dispatch.rs:66–85`) 걸린 wait 때문에 `fault_behind`의 synchronize가 게이트 상한까지 붙잡힌다. 전에는 오류가 먼저 돌아오고 다음 sync에서 걸렸다. graph 모드(운영 경로)는 실패하면 모든 wait를 풀어 주므로 해당 없음 → eager 오류에서 tier를 release하는 가드 하나. `chain/ffn.rs`는 03 r8host의 seam과 겹치므로 그 착륙 뒤에 연다 ② `engram/src/hash.rs:246–251` `map_token`이 범위 밖 id를 조용히 pad로 바꾼다 — 스텝이 실패하는 것은 뒤의 `embd_rows_into`가 거부하기 때문일 뿐이다(무조용 실패 규칙, S) ③ XS 묶음: `model.rs` `seed_depth`에 `refuse_if_poisoned` 없음; `run_tokens`가 `check_pos`를 토큰마다 한다(`step_pair`처럼 앞에서 한 번이면 런치 전에 거부); `run_rows`의 `Ok(false)`(워드 판독을 호출자의 마지막 pass에 맡김)는 문서에만 있고 핀이 없다; `deepseek2/mod.rs:630` `step_layer_hybrid`(계측 함수)가 다른 오류 뒤에서 워드를 읽지 않는다(S); `gate_deepseek41_prefill.rs:906–911` `f32s`와 step 게이트의 인라인 F32 조회가 겹친다(R14); **[03]** `arch/qwen3moe/prefill.rs:554–605` 첫 `run_rows`가 poison을 거부하기 전에 입력 쓰기와 캡처가 먼저 돈다.
- **09-26 밤 착륙 — boxlease(`4774b5c`)**: `tools/box.sh`가 모든 박스 명령 앞에서 임대와 hold를 스스로 읽고 기다린다(`tools/ref/lease-probe.sh`의 `lease_guard`: 30초 폴링, 조용한 폴링 둘 뒤 시작, `BLOOMERY_BOX_WAIT` 1800초 뒤 rc 75, 기다리는 동안 `[guard]` 줄이 보유자를 이름으로 댄다; hold는 `/root/bloomery-<owner>-hold`, `BLOOMERY_HOLD_OWNER`는 자기 hold만 통과, 둘이면 늦게 올린 쪽이 곧바로 양보; 읽기는 `BLOOMERY_BOX_READONLY=1`로 대기 없이, 빌드 단어는 rc 64). 탐침의 주인은 공유 잠금 `lease_free` 하나다 — 배타 탐침은 병렬 1,000회 중 429회를 "잡힘"으로 읽었고 공유 탐침은 0회다(09-26 박스). depth-ds41에 버리는 워밍업 행 하나(`BLOOMERY_AB_WARMUP`, 73–128 s[유도]). 리드 확인: check-recipes(card-tests 203/0), guard 다섯(READONLY 읽기 0·cargo 64, hold 없음 0, 남의 hold 75, 자기 hold 0), gate-batch 스모크 3/3(214 s, 두 레인). **남긴 것**(보고 §4·§5): ① `tools/gpu-ab.py:262` 팔 사이 틈 — 실행 전체에 자기 hold를 올리고 팔 호출에 `BLOOMERY_HOLD_OWNER`(M) ② `tools/gate-batch.sh:972-975` 가드의 75와 카드 잠금의 75가 재시도 11회를 같이 쓴다 — 최악 20,100초[유도], 가드용 코드를 따로(S) ③ hold의 살아 있음 — 죽은 시팅의 hold 하나가 모든 호출을 30분씩 막는다; hold 파일에 Mac 호스트와 pid를 적고 가드가 확인(S) ④ READONLY도 rsync를 한다(`box.sh:63`, S) ⑤ READONLY 정규식이 명령 문자열 전체에 걸려 `~/.cargo/`·`target/` 아래 로그 읽기도 거부 — 그런 읽기는 plain `ssh ws`(문서, XS) ⑥ `lease.sh:188` `CPU_BUSY_COMMS`에 python3가 없다 — box-manifest 첫 해싱을 `[cpu-busy]`로 못 잡음(S) ⑦ `recipes.py` `--lease` 호출자 없음(S) ⑧ `gpu-gate.sh`에 넣은 주석이 한국어 — AGENTS의 영어 주석 규칙대로 옮김(XS) ⑨ depth-qwen3moe에는 워밍업을 넣지 않았다: 모델이 카드에 올라 있어 첫 행이 낮지 않다(r1이 +0.3…+1.4 %).
- **udfix (ee, hostreset 뒤)** — udreview(uniondispatch 착륙 전 읽기 전용 리뷰, HIGH 0·MED 9)의 후속이다.
  - M2: 비융합 스택을 첫 프롬프트가 아니라 적재 때 거부한다(`HostLayer::build`에서 `qdot::fuses`).
  - M3: `UnionCall::run`이 패스 순서를 소유한다(최소안은 `gate_up` 진입의 `xq_up` 계약 assert).
  - 게이트 공백: k = 8·9(좁은·넓은 경계), `UnionStack::of` 거부 셋의 단위 시험, 진짜 union이 거부 배치를 받는 절, 한 청크 안 여러 비유한 열의 `first_non_finite_col`.
  - 주석: `moe.rs:1116` qc 보폭은 `down.cb`이다; `compute_rows` SAFETY에 claim 대기를 적는다.
  - XS 묶음: `dispatches` → `passes`, const assert 둘(`UNION_BLOCK_ROWS·4 % 64`, `UNION_INLINE_COLS == DEFER_MAX_COLS`), `xq_up` 선할당, 호출당 resolve 한 번, D5 합을 출력 열에 바로(10.5 MB 복사 제거).
  - 레버의 조용한 기본값 넷(`threads/lib.rs:331-342`, `ops.rs` DEFER_QUANT·POISON, `profile.rs:81-85`, `bench_v41_host.rs:3396`)을 `parse_bool_lever` 하나로 모아 이름 붙여 거부한다.
  - M1: 엔진 호출자가 없어진 옛 그룹 열 경로(`matmul_q_group_cols_into`, `QuantizedCols` 등)를 벤치 `union`·`unionr8`·`unionq` 팔과 함께 지운다 — r8host 설계가 그 팔을 쓰는지 먼저 본다.
  - M4: 유니온 엔진을 `ops/union.rs`로 옮긴다(이동 클래스, 별도 커밋).
  - 크기는 S–M이고 박스는 가볍다. hostreset과 `hybrid.rs`가 겹치므로 그 뒤에 연다.
- **q3router 착륙 `ef00f78`(09-26 새벽, F)**: 같은 임대 A/B(rig-log 09-26#q3router-ab, A6000): pp4096 7,439 → **8,024**(1.079 ± 0.013), pp512 6,383 → **6,815**(1.068 ± 0.012), 디코드 그대로; `qwen3moe_router_logits` 1.19 → **0.281 ms**/런치(48런치 57.2 → 13.5 ms), 창 554 → 511 ms. 예측 0.12–0.20 ms·pp4096 8,200–8,270보다 느림 — 틀린 항은 발행 효율(가정 70–100 %, 실측 환산 ≈ 40 %)과 7웨이브 꼬리(1블록/SM, 512블록/84 SM)[유도]. 모양: 512스레드 블록 = 토큰 32 × 행 32, 워프 8 × 8 타일, `cp.async` 3단, regs 127·smem 49,152 B; 12개 T에서 퓨즈드와 비트 동일. 남긴 것(보고 5절): ① `q8f32.rs:74` `f32_lane_partials` m > 1 몸체가 열별 가드 FMA·반복당 주소 18개로 MLP 6에 묶임 — 디코드 퓨즈드 라우터(m 2–8)·`f32_gemv`가 공유, `q8_0_lane_partials_mcol` 식 `const M` 변형(S, 디코드 쪽); ② `gate_gemm` router 케이스에 n_tok 뒤 센티널이 없어 과다 저장이 초록으로 지나가고, 새 거부 둘(k의 64 배수·16 B 정렬) 조항 없음(S); ③ `ubatch.rs:564` `enqueue_quantize_gemm`과 라우터 logits가 둘 다 `a.normed`만 읽어 두 번째 스트림에서 겹칠 수 있음 — P 4096 프롬프트당 ≈ 5 ms[유도](M, 이제 라우터 0.28 ms라 상한이 작다); ⑤ 스테이지 루프 199명령 중 33이 주소·회전·분기 — 3배 전개로 버퍼 번호 정적화(S, regs 127이라 위험). 라우터는 이제 창의 2.6 %라 ①–③⑤는 다음 Qwen3 fixup 묶음으로. 큰 항 순서(nsys P 4096, 510 ms): `gemm_q4k` 258.7(50.7 %) → `gqa_prefill_flash` 89.0 → `gemm_q6k` 43.4 → combine 23.2 → head_norm_neox_append 21.9 → swiglu_quant 19.6 → quantize 18.0 — GEMM 설계는 `q3gemmlat`(비행 중).
- **fixup (ee) — quality-h3tile**(09-26 새벽, `docs/research/quality-h3tile-report.md`; HIGH 0, 전부 비트 불변) — **qdot 쪽 착륙 `e0fea62`(qdotfix, 09-26)**: k = 0 repack `Ok`(길이 검사 뒤), 스칼라 Q3_K unpack 하나(`q3k_scales6`/`q3k_codes`, Gate 4 그대로), r8 레이아웃 const assert 둘, `RowGroupBytes { buf }`, `r8_pack_block(&mut [u8; 880])`, 게이트(합성 그룹 d 여덟 개 서로 다름, 오프셋 7 사본, 스칼라 미러 32그룹 0.70 s, 거부 뒤 센티널 대조) — FAIL-first 넷. **남은 것 = 벤치 쪽**(R1 uniondispatch가 `bench_v41_host.rs`를 만질 때 같이): unionq Column 모드 무검사·끝 행 조용히 안 셈, 원시 쓰기 전제 단언 둘, reason 없는 allow, `narrow`의 poison 빠진 사본, `Cells` `T: Send` 경계. qdotfix가 새로 찾은 것(qdot fixup 후보): `qdot/src/lib.rs:569` `n_rows * row_bytes`가 release에서 wrap — wrap된 need가 버퍼 길이와 같으면 엉뚱한 행 수로 `Ok`(조용한 실패, `checked_mul` + 이름 붙은 에러, XS); `:588` `as_chunks_mut().0`이 나머지를 버림(증명상 빔, `.1.is_empty()` 단언, XS); `tests/qdot.rs:2717` Q4_K·Q5_K 타일 게이트도 행·열이 늘 16 B 정렬 — `misaligned_copy` 재사용(S); 라이브러리 `try_into().unwrap()`(R10, `lib.rs:1185`·`:2418-2420`·`:2654`·`:3558`·`:3564`, 각 XS); 헬퍼 행 인자 `&[u8; Q3K_BLOCK]`(R6, XS–S); 테스트 사본 둘(R14, S), `Gguf::open` 열 번(XS). 원래 목록: `qdot/src/lib.rs:569` `repack_q3k_r8`가 k = 0에서 std의 이름 없는 panic(`chunks_exact(0)`) — `dot_row`처럼 빈 입력을 받거나 이름 붙은 거부(XS); `bench_v41_host.rs:1130`·`:1201`·`:1206` unionq Column 모드가 ff % 8 ≠ 0의 끝 행을 조용히 안 셈·타입/k 무검사(XS); `bench:1147` 원시 쓰기의 두 전제(`outs.len() == 2·mats.len()`, narrow 폭)에 단언 없음(R28, XS); `bench:921`·`:1113` reason 없는 allow(R8·R16, XS); `lib.rs:1427`·`:1443` 스칼라 unpack 두 번째 사본(R14, S, 기존 스칼라 게이트가 재증명); `lib.rs:1412` 레이아웃 불변식(`R8_CODES + 8·R8_PAIR == Q3K_R8_BLOCK`) const assert 없음(R6, XS); `bench:712` `narrow`가 `set_cols`의 poison NaN 채움을 뺀 사본(R14 — `set_cols`를 pub으로, XS); `bench:706`·`:708` `unsafe impl Send/Sync for Cells<T>`에 `T: Send` 경계(R1, XS); 게이트 약점 — 합성 그룹의 d가 행마다 같아 d 레인 치환은 V4.1 행만 잡음, 그룹 시작이 늘 16 B 정렬, 스칼라 미러가 32그룹 중 2그룹(S). `Cells` 여섯 사본 통합(MED 4)은 h3tile-b가 엔진으로 옮길 때.
- **union 좁은 디스패치의 x 양자화 직렬**(quality-h3tile 범위 밖 7): `ops.rs:2124-2128`·`:2138` `wait_ready` — 좁은 호출(≤ 8열)의 x 슬롯을 참가자 한 명이 양자화하는 동안 31명이 스핀; 열 단위 claim이면 정지가 k·t_q → ≈ t_q[유도]. hostserve 착륙 뒤(같은 파일), S.
- hosttile 남긴 것: `ops.rs:220` `set_cols`가 청크마다 늘어난 칸을 채움(S–M); `bench_v41_host.rs:578` 호출마다 `lists` collect(XS); 한 열 커널을 C = 1 타일 인스턴스로 합치기(같은 임대 A/B 뒤, R14, M); C = 8 Q4/Q5 타일이 ymm 16개를 넘을 수 있음 — 디스어셈블리로 스필을 세고 4열 × 2와 비교(exllamav3 AVX2 MAX_M 4, S 탐침). h1fold 남긴 것: C = 8 Q3_K 타일의 스필 15/15(C = 4 × 2 또는 살아 있는 레지스터 줄이기, S 탐침 — 측정 전 디스어셈블리로); Q4_K down 타일의 열당 48.5명령(unpck 12개, FP12 병목)이 이제 union 열당 비용의 최대 항(정수 unpack 트리만 손댈 수 있다 — float 순서는 한 열 비트에 묶임, M); 한 열 `field_dot`에도 같은 접기(약 15줄, 비트 동일, 디코드 이득 0[유도] — 코드 모양 통일용, XS). unionreal 남긴 것: `ops.rs` `tile_units`는 디스어셈블리 정적 명령 수를 손으로 옮긴 상수라 커널이 바뀌면 조용히 낡는다 — h3tile의 원자 큐 디스패치가 레인 비용 자체를 없애니 그 라운드에서 지운다(라운드 제안: ik식 쌍별 균등 분할도 시뮬레이션상 1.000/1.054/1.105로 같은 균형, 상수 불필요); `bench_v41_host.rs:1651` union 팔은 expert마다 같은 m·x ≤ 16열이라 512열 바이노미얼 모양을 못 만든다 → routed 팔(약 40줄, S); `moe.rs` `stash_downs`·`UnionDowns::sum_col` — 청크마다 down을 store로 복사(층당 49 MB)하고 최종 합이 DRAM에서 다시 읽으며 (열, expert)마다 이진 탐색 둘, 합쳐 약 0.5 ms/층[유도] → `UnionPlan::build`에서 위치 표(M); plan 「모델」의 c = 27.02는 m = 16 점의 호출자 combine을 품는다 → 시팅 뒤 재적합(문서, 리드); union 호출의 할당 없음을 지키는 게이트가 없다(`tests/alloc.rs:98`, 전역 카운터라 mutex 직렬화, 약 30줄, S); `qdot/src/lib.rs:293` `dot_row` Q4_K 1열 루프를 라운드의 루프 탐지기가 180명령/sb로 읽음(타일 1열 fit 96.5) — cold 블록 합산 의심, objdump 한 번(S 탐침, 디코드 m = 1 경로); `ops.rs:2848` `matvec_q_local` `collapsible_if`(기존 경고, 3줄, lint −1, XS); `serve_union`이 첫 expert를 두 번 resolve(XS); `QuantizedCols`는 첫 넓은 호출에서 `reserve_exact`(3.03 MB) — `UnionScratch::new`가 가중치 타입을 몰라서, 적재 때로 옮기려면 타입 인자(XS).
- qwen3route 남긴 것: `q8f32.rs:230-240` w32 워크 문서 "32청크 비행"이 거짓 — ptxas 40 regs에서 26적재만 선발행(V4.1 `router.rs:148`도 같은 워크, sass-scan 먼저, S); `gate_qwen3moe_router.rs:384-427` 티켓 off-by-one을 못 본다(변이 `+2 == gridDim` 초록 — 재생 루프나 지연 블록으로 핀, S); Q6_K 1열 행 본문 세 벌(`lib.rs:879`, `q6k_sel.rs:55`, `head_argmax.rs`) → `cores::q6k_row_dot_1col`(splitk 뒤, M); `router.rs` `route_warp` NaN 레인 → 중복 id 0, 폴트 없음(V4.1은 `FaultSite::Router`; 조용한 실패, S); `f32_lane_partials` 다열에 적재 선발행 없음 → 프리필 라우터 지연 사슬(S–M); `justfile:920` `ptx-scan` 위치 FEATURES를 조용히 받아 장치 섹션 없는 바이너리를 만든다(거부, S).
- qwen3perf 남긴 것: `gate_up_swiglu_q4k` regs 40 → 48(blk/SM 6 → 5, `slot / slots_per_col` 나눗셈 추정 — timed A/B 1회, m = 1 분기 복원 가능 `experts.rs:55`); `q4k_gemv` 여러 열 경로가 K 4096에서 1열과 비트 다름(col 0 1037/2048, `cores.rs:384` "bit for bit" 거짓 — 원인 + 누산 통일 + 게이트 한 줄, M); `q6k_gemv` 행 코어 없음(`lib.rs:805`, M); `Q8Act` m ≤ 8이 프리필 막음(S–M); seg 패스가 n_kv·segs 블록 전부(`flash_gqa.rs:227`, ctx 32k −0.1 ms, M); `gate_deepseek41_step.rs:2190,2418` `top2`/`ppl` 중복(S).
- 비교 대상: local-ai-registry PR #83의 Qwen3.6-35B-A3B EXL3 3.0 bpw + MTP 252/352 tok/s(3090). 박스 파일은 UD-Q4_K_XL(스텝 2,884 MB, 바닥 324 tok/s 3090 / 243 A6000[유도], MTP 층 없음) — **첫 목표: 35B-A3B Q3_K급 파일, 드래프트 없이 3090에서 252 초과**(`research/linear-attn.md` §6). dense 27B는 이용률 + MTP k>1이 있어야.

### V4-Flash 포트 (v4port 결정: `arch/deepseek41`·`gpu-deepseek41` 안의 변형, `docs/arch-split.md` 원칙 3 예외 한 줄)

- v4meta 남긴 것(09-25): `bloomery-decode.rs:109`·`engine.rs:53`이 `Arch::name()`을 찍어 V4 파일에 `deepseek41`이 나온다 → `Model::name()`/파일 문자열(XS 둘); `bind.rs:210` `gathered_or_unread`에 `HashTable` 없음(`/props` 합 ~9 MB, 지금은 거절이 먼저라 무해, XS); `tools/check-arch.sh:49` 규칙 ② KEYS가 `arch/<이름>/` 디렉터리에서 나와 `"deepseek4.` 접두를 못 잡는다 — 디렉터리 없는 아키텍처 문자열의 첫 사례, 한 줄(XS); `gguf-inventory`에 메타데이터 키 표 없음 — 라운드의 ssh 파이썬 헤더 덤퍼를 상설 도구로(S); `RowTypes::engram()` 오류 키가 `deepseek4.` 고정(XS); 박스 보조 디렉터리 `bloomery-v4meta-base`는 워크트리 제거 뒤 `box-tracks --remove`. 거절 목록 → 링크: iq3_xxs·mxfp4 카드 experts(전 층) v4card / `attn_compressor_ape`(2–42)·겹치는 압축기 그룹(짝수 2–42)·HCA 전 행 스트림(홀수 3–41) v4comp / 인덱서 자기 압축기 키(짝수 2–42) v4idx / `output_hc_*` v4hc / per-head 쿼리 RMS norm v4idx 또는 v4body / 해시 라우팅(0–2)·engram 없는 모델 v4body. 층당 상태 바이트는 ik `llama-dsv4.cpp:985-990`과 같다(CSA 65,536·LID 16,384·HCA 524,288).

- 파일 `unsloth/DeepSeek-V4-Flash-0731-GGUF` `UD-Q3_K_M`(1,328 텐서 128.07 GB; routed gate/up IQ3_XXS(26층 MXFP4), down MXFP4, dense Q8_0, hc F32, 라우터 BF16, 해시 I32; expert 10,878,976 B; MTP 없음). 차이 여섯은 층 종류 값·모델 값(디스패치에 `if arch` 없음). 예측[유도] 40–54 tok/s(중심 46) — 가장 크게 빗나갈 항은 IQ3_XXS AVX2 실효 GB/s(시팅 D; 80 아래면 30대). v4host 착륙(`55b5249`, 속도 미측정). 남은 것: `moe.rs:967,980` 융합 커널 없는 형식의 조용한 `dequant_row` 폴백(거절 또는 `load` 줄 — v4host가 `load host_tier … path=` 줄을 넣었다, 거절인지 확인), `hc_f32.rs:6` 토큰당 블록 하나 → v4hc split-K, 예측 5번의 카드 dense 3.9 GB 역산을 인벤토리로(리드 XS). V4 R0 덤프·`v4time`은 사용자 승인.

### 두 카드 게이트

V4.1 `--place gate` 게이트는 카드 이름 "3090"이 박혀 `BLOOMERY_GATE_CARD=any`로도 3090에서만 — A6000에서 `BLOOMERY_CARD_BUDGET`(3090 usable)으로 슬롯 단위 흉내면 두 카드로 나뉜다(핀 대상이 바뀜, S–M); 레시피별 카드 태그(V2-Lite e2e·p6·chain-ffn, qwen3moe, vision, kv, dspark-kv는 `any`)를 justfile에 한 번에(XS).

### 아이디어 원장 (외부 레포·조사에서 얻은 것 — 한 줄에 처분과 근거)

**램보다 큰 MoE를 NVMe에서 서빙하기** (문헌 조사 라운드 moeres-b, 2026-12-05, Sonnet 5.5. 대상은 63층 × expert 256개 × top-8, 4-bit 원본인 MoE(expert 하나 67 M 가중치이므로 라우팅 expert만 1.08 T 가중치 `[유도]`; 처음엔 750B급이라 잘못 적었다, 2026-12-05 정정)를 카드 32 GB + 호스트 250 GB + NVMe 3.3 GB/s에서 돌리는 문제. 「lead 대조」는 리드가 arXiv 초록 페이지를 직접 열어 제목과 인용문을 맞춰 본 것이고, 나머지는 라운드의 인용이다. 우리 수치는 전부 `[유도]`이고 잰 것이 없다. 보고 원문은 리드 세션 사본):
- **토큰당 expert 절반 + 기준 질량 정규화(arXiv 2609.04575, 훈련 없음, lead 대조): 미구현, 1순위 탐침.** 상위 k₁개만 계산하고 상위 k₂개의 확률 질량으로 정규화한다. 초록: "On Qwen3.6-35B-A3B, reducing from 8 to 4 experts causes a 4.65-point MMLU drop under standard renormalization but only 0.35 points with k2=16", 397B(10→5)는 −0.55점. 우리 호스트 다리는 읽는 가중치 수에 묶여 있어 CPU 항과 NVMe 항이 함께 절반이 된다 `[유도]`. 논문은 양자화와 겹쳤을 때의 손실을 재지 않았다. 탐침: 지금 도는 Qwen4-35B-A3B에서 k₁=4, k₂=16의 KLD와 tg, 통하면 공통 라우터 소유자에 넣는다.
- **정밀도를 한 expert의 세분화 깊이로 저장(PagedMoE, arXiv 2611.03173, lead 대조): 보류, 미스율을 잰 뒤.** expert를 접두 호환 트리 코드북과 비트플레인 배치로 한 번만 저장하고 앞부분만 읽으면 저정밀이 된다. 라운드 인용: 24 GiB 캐시에서 균일 4-bit 1.58, 독립 동적 정밀도 2.12, PagedMoE 2.64 tok/s(GLM5.2), Qwen3.5-397B 5.71→8.89 tok/s, GSM8K −2점. 그쪽 측정은 캐시가 작은 깊은 페이징이고 우리는 65–70 % 상주라 구간이 다르다. 파일 형식과 커널을 새로 써야 한다(L).
- **놓친 expert를 기다리지 않는 정책(HOBBIT arXiv 2411.01433, 캐시 조건부 라우팅 arXiv 2412.00099, 둘 다 lead 대조): 보류, 미스율을 잰 뒤.** HOBBIT은 덜 중요한 미스 expert를 저정밀 사본으로 바꾼다(라운드 인용: 정확도 손실 1 % 이내). 2412.00099는 이미 램에 있는 expert 쪽으로 라우팅을 기울인다(라운드 인용: 미스율 50 % 넘게 감소, perplexity +0.1–3 %). 같은 계열의 BuddyMoE는 정확도 −5.4 %로 비싸고, MC-MoE(arXiv 2410.06270)는 게이트 가중치만 보는 임계값이 약 10 % 손실이라고 쟀다 — 게이트 가중치 단독 건너뛰기는 하지 않는다.
- **층 하나 앞선 expert 예측(Pre-gated, Fate arXiv 2502.12224, AdapMoE, DAOP): 채택 안 함(NVMe에는).** 이 계열은 호스트→카드 PCIe 지연을 가리는 용도다. 우리에게 층 하나의 여유는 2–3 ms인데 그 층의 미스 8개를 NVMe에서 읽는 데 53 ms가 든다 `[유도]`. NVMe를 가리려면 토큰 단위로 앞서야 하고, 그 방법은 훈련된 prerouter(Edge0, arXiv 2609.18063, lead 대조: 35B MoE를 활성 메모리 3 GiB에서 20 tok/s, 예측기와 복구 LoRA 훈련 필요)나 draft/MTP 기반(SP-MoE, Specter)뿐이다. 미스율이 5 % 이하일 때만 값이 있다 `[유도]`.
- **expert 단위 정렬 연속 읽기와 읽기 풀: 확인만.** 한 취미 측정(단일 작성자)은 16 MiB 겹침 읽기 2.80 GB/s 대 mmap 페이징 377 MB/s를 냈다. 우리 NVMe tier는 이미 O_DIRECT이고 expert당 4.6 ms가 3.3 GB/s 포화라면 닫힌 항이다.
- **판단 기준 `[유도]`와 첫 실험.** 2.6 bpw 파일(expert 21.8 MB, NVMe 6.6 ms)에서 손익분기 미스율은 3.8–5.5 %이고, 10 %를 넘으면 NVMe가 CPU 그늘을 벗어나 읽는 바이트를 줄이는 것만 의미가 있다. 남의 모델 측정(GLM-5 취미 측정: 128토큰 구간에 expert 69.6 % 사용, 구간 간 이월 약 82 %; Qwen3-30B-A3B 단일 저자 trace arXiv 2608.18261: 트래픽 95 %가 expert 52.5 %를 지남)을 옮기면 우리는 3–4.3 %이지만 모델이 다르다. 8-of-256, 1 T급에서 직접 잰 적중률은 찾지 못했다. 첫 실험은 라우팅 trace 약 2만 토큰을 박스에서 한 번 기록하고 Mac에서 상주율 × 정책(LRU, LFU, pin, Belady)별 미스율을 재생해 세는 것이다.
- **확인하지 못한 것.** SGLang "SSD Expert Pack"(LMSYS 블로그 2026-08-29)의 코드 공개 여부, OD-MoE(arXiv 2512.03927)의 예측기 기제(초록만 읽음), Ban&Pick의 "1.25×"(본문 미확인), io_uring 대 GPUDirect Storage 비교(찾지 못함).
- **리드의 처음 추측 다섯 가지 중 둘은 문헌이 반박한다(2026-12-05).** "뒤쪽 층 라우터를 미리 돌려 선읽기"는 위 층 단위 예측과 같은 이유로 NVMe에 쓸모가 없고, "게이트 가중치가 작은 것 건너뛰기"는 MC-MoE의 측정대로 단독으로는 손실이 크다. "저정밀 대역 expert"는 HOBBIT이 이미 한 일이다.

**2.5 bpw 아래에서 손실을 가장 덜 내는 압축** (문헌 조사 라운드 moeres-a, 2026-12-05, Sonnet 5.5. 같은 대상 모델. 「lead 대조」는 위와 같다. 보고 원문은 리드 세션 사본):
- **먼저 잴 항: host 다리가 바이트에 묶였는가 가중치 수에 묶였는가.** 같은 expert 모양에서 t(IQ2_XXS) / t(IQ1_S)를 잰다. DRAM에 묶였으면 1.32, 연산에 묶였으면 1.00–1.10 `[유도]`. 1.25 이상이면 바이트가 비용이라 아래 순위 그대로, 1.10 이하이면 가중치 수가 비용이라 expert 수 축소가 1순위이고 trellis 계열은 가중치당 사이클을 재기 전까지 금지다. 우리 ergordma 종이 모델은 "가중치 수에 묶임"(1.8–2.65 bpw에서 expert당 245–255 µs)이라고 `[유도]`했고 잰 적은 없다.
- **보정된 동적 혼합(텐서 종류·층별 민감도): 채택 방향, 새 커널 없음.** 라운드 인용: DeepSeek V3 671B에서 llama.cpp Q2_K_L(2.91 bpw) 평균 61.51 대 FP8 70.05, R1의 동적 2.70 bpw는 82.63 대 83.48(arXiv 2505.02390, lead 대조: 초록이 동적 3-bit `DQ3_K_M`이 Q3_K_M을 크게 앞선다고 쓴다). 1 T급 MoE의 PPL 비는 라운드 인용으로 1.14배(2.92 bpw), 1.41배(2.26 bpw), 1.73배(1.83 bpw)이고, 약 1.7 bpw 동적 IQ1_S는 PPL 1.77배에 top-1 일치 78.9 %다(둘 다 공개 양자화 배포자의 수치, 다른 모델). **1.8 bpw의 손실은 작지 않다는 것이 문헌의 일관된 방향이다.** 우리 `bloomery-quantize --fit --sensitivity`가 이 길이고, 민감도 표(qfit)를 Ergo fixture에서 재는 것이 남았다.
- **GSQ(arXiv 2604.18556, lead 대조): 보류, 비용이 크다.** Gumbel-Softmax로 좌표별 격자 배정과 그룹 스케일을 함께 배우는 사후 스칼라 양자화다. 결과가 보통 스칼라 블록 형식이라 디코드 커널은 그대로다. 라운드 인용: 1 T급 4-bit 원본 MoE의 expert를 2.13 bpp로, AIME25 95.33→93.00, GPQA-D 89.29→76.57, 비용 8×H200 24시간. IQ 격자 타입에는 안 맞는다. 우리 카드 한 장으로는 못 돌린다.
- **expert 가지치기(REAP, arXiv 2510.13999, lead 대조)와 공유 기저(MoBE, arXiv 2508.05257, lead 대조): 보류, 저장 바이트만 줄인다.** REAP 초록: 20B–1T에서 생성 과제는 병합보다 가지치기가 낫고 코드 생성은 50 %에서도 거의 무손실. 라운드 인용: 1 T 모델 25 % 가지치기는 code 0.631→0.640, 50 %에서 다중 턴 도구 호출 0.355→0.164. MoBE는 up/gate 행렬을 W = AB로 분해하고 B를 층 안에서 공유 기저의 선형 결합으로 둔다(라운드 인용: 671B와 1T에서 24–30 % 축소, 정확도 −1–2 %). 둘 다 토큰당 읽는 양은 그대로라 속도는 안 오르고, 램에 더 높은 비트를 넣을 자리를 만든다. MoBE는 리드의 "공통 부분 + 저랭크 차이" 추측과 같은 계열이고 재구성 오차 최소화 학습이 필요하다.
- **trellis 코덱(QTIP 계열, EXL3): 채택 안 함(CPU 디코드).** 라운드 인용: 70B dense에서 0.25–0.45 bit 이득이지만 CPU 디코드가 느리다(ik_llama의 2-bit trellis 타입이 16코어에서 8B 모델 10.4 t/s). 우리 expert의 95 %가 host에서 돈다.
- **4-bit 원본의 엔트로피 부호화: 채택 안 함.** arXiv 2508.19263(lead 대조: FP8·FP4로 ZipNN을 확장, 초록은 BF16 62 %, FP8 83 % 압축비만 말한다)의 본문은 FP4 값에 일관된 통계적 중복이 없다고 쓴다(라운드 인용). 4-bit 원본을 다시 양자화하는 문제를 직접 다룬 논문은 찾지 못했다.
- **빈도 기반 expert별 비트 배정: 채택 안 함.** 라우팅이 균형이면 빈도 신호가 사라진다(라운드 인용, arXiv 2609.04575 등). 리드의 첫 번째 추측이었다. 민감도 기반(텐서 종류, 층)은 유효하다.
- **확인하지 못한 것.** GEMQ, ProQuant, Q-Strata, MoBiE, KBVQ-MoE, TriS-MoE는 초록만 읽었다. 큰 모델이 저비트를 더 잘 견딘다는 증거는 dense뿐이고(arXiv 2411.17691) MoE 크기별 대조는 찾지 못했다.

**엔진 커밋 스캔** (조사 라운드 10개와 코드 대조 라운드 5개, 2026-11-22. 대상은 llama.cpp, ik_llama.cpp, vLLM, SGLang, MLX/mlx-lm, exllamav3, mistral.rs, ktransformers/fastllm, FlashInfer/TensorRT-LLM, 신생 엔진 ninfer·imp·infr의 11-01~11-22 커밋. 보고 원문은 리드 세션 사본):
- **LoopCD(arXiv 2610.02185, 루프 트랜스포머의 pass 대조 디코딩, 2026-11-25 사용자 전달): 미구현, 0.3.17 뒤 라운드.** `z′ = z_R + ω(z_R − z_1)`, ω = ω_max[1 − (p₁ − p₂)], z_1 = lm_head(coda(h_1))라 token마다 head가 한 번 더 돈다(논문 FLOPs 1.01–1.31×, 실측 속도 없음). 논문 본문은 Ouro·Huginn·Parcae·Looped-Qwen3만 쟀고, Inkling 2 Mini 수치(AA-Omniscience −9.0 → −3.4)는 저자 후속 게시물이다. 출력 분포를 바꾸므로 opt-in 레버(기본 off)로 넣고, MTP draft·verify 경로도 같은 규칙을 따른다. 추가 head 비용은 먼저 계산하고 5090 A/B로 잰다. 품질은 toktape eval의 off/on으로 판정한다.
- **squid5090(Inkling 2 Mini, 5090 한 장) 격차 분해(2026-11-25, 읽기 조사, 측정 없음): 조건이 다르다, 같은 급으로는 1.76배.** 그쪽 plain 248–263 tok/s는 dense·head까지 4-bit인 `nvfp4` 모드(KLD 0.026)이고 우리 Q8_0 dense와 같은 급인 `fp8`의 plain은 195, code 427(CLI, 짧은 프롬프트, prefill 제외; 같은 README의 HTTP 표는 308.5). 우리는 plain 163–165, code 243(ctx 8192, 프롬프트 2k–4k, 256 ids, 리스 없는 look). 1.76 = plain 1.19 × draft 배율 1.48 [유도]. 수용률(4.47 대 3.82)과 tap 위치는 격차가 아니다. 엔진 전체 기준 레버: ① speculative 루프의 verify 밖 잔여 2.6–3.3 ms(draft, tap readback, host; `crates/runtime`, `app`, `draft_taps.rs`)와 lookup의 폭 8, ② 라우팅 expert `_cols` 커널의 m=8 대역폭(`mxfp4_sel.rs`), ③ 작은 grid f32 타일·q8 mcol의 m행 융합(Inkling에서는 verify(8) −3.1–3.6 ms로 가장 큼, 0.3.17의 ink2vproj). 소커널 융합(launch 1,198 대 ~600)은 Inkling 전용 비중이 크다. 잔여를 가르는 nsys 한 번이 다음 측정이다(기대 합 2.6–3.3 ms, draft 1.1–1.5). 정정: "plain step 2.84–3.1 ms"는 fixture tier의 값이고 real Mini는 ~6.1 ms다.
- **Inkling 2 루프 컨트롤러 폭(vLLM #69168, 5090 small-M GEMM, 디코드 스텝 −6.5…−7.5 %): 채택, R4 입력.** 우리 `loop_control`은 그리드가 m 블록(`loop_control.rs:376`)이다. 그래서 M = 1에서는 SM 하나가 f32 가중치 2.36 MB를 읽고, launch당 30–220 µs가 든다. 토큰당 96 launch면 2.4–20 ms다[유도, 측정 없음]. down 출력을 여러 블록에 나누고 마지막 블록이 gain/forget을 합치면 3–5 µs다[유도]. 잴 항은 m = 1, 8에서의 nsys 한 번이다. 세 컨트롤러를 한 launch로 묶는 것과 attention 투영 6개를 1–3 launch로 줄이는 것(토큰당 0.16–0.5 ms[유도])도 R4에 넣는다. short conv N = 32의 split-K는 토큰당 ≤ 16 µs[유도]라 기각한다. 가중치를 bf16으로 저장하는 안은 체크포인트 dtype을 읽어서 정한다.
- **MoE 캐시 CRF 축출(llama.cpp #31233, +6–7 %)과 CPU share·프롬프트 상주 재사용(ik #2883/#2915, ik #2938): 이미 있음.** 카드 캐시인 `SwapRule`이 감쇠 빈도(패스마다 ×0.9)다. HOST 슬롯만 호스트로 간다(`host/batch.rs`). 다른 정책은 `tools/flow/resplay.py`에 정책 단어로 더해 Mac에서 값을 매긴다.
- **핀 실패의 조용한 퇴화(imp #3170, 63.8 → 102.6 tok/s): 해당 없음.** mlock과 cudaHostRegister가 실패하면 이름 붙은 오류가 난다(`host_lock.rs:651`, `graph.rs:737`).
- **few-row int8 MMA 검증(llama.cpp #31533/#32065, 5090 0.99–1.10×): 새것 없음.** dense m열 GEMV는 가중치 타일을 한 번만 디코드한다. routed expert의 행 간 중복 제거는 위 「Qwen3 검증 m행의 expert 묶기」와 같은 항목이다.
- **Metal few-row `qmv_mma`(MLX #4787/#4890, M2 Pro b8 70 → 202 tok/s): 보류, 측정 먼저.** 우리 M = 3..16은 가중치를 한 번만 읽는 64행 타일 GEMM이다. MLX의 기준선은 행마다 다시 읽는 `qmv`라 우리와 다르다. 잴 항은 `metal_matvec_time` mrow R = 4·8 대 R = 1이다. Metal verify는 A4 전용이고 `MROWS = 2`이므로 Q4_K/Q8_0 verify 커버리지와 함께 연다.
- **draft head 경량화(SGLang #49595 MXFP8, FlashInfer #9780 picked-row, TRT #22058 lm_head+argmax 융합): 기각.** draft head는 이미 Q8_0에 picked-row 리스트(`HeadSet::List`)다. 확률에 행 전체가 필요하니 argmax 융합은 맞지 않는다. 09-28 어휘 축소 기각과 같은 근거다.
- **DSpark tap의 위치마다 D2H→H2D 왕복(`draft_taps.rs:197`): 보류.** 잴 항은 nsys에서의 `to_host_vec` 시간 하나다.
- **Qwen3.8 MTP KV가 262k 전체 f16을 dense로 읽음(`mtp38.rs:395`): 보류, 설계.** 윈도우로 자르면 제안이 바뀐다.
- **MXFP4 → NVFP4 W4A4 prefill(ik #2880, GB10 pp512 +32 %): 이미 있음(`nvfp4mma.rs`).** ik의 공유 활성 양자화와 SWIGLU 에필로그 비교는 트래커의 sm_121 FP4 MMA 항목으로 보낸다.
- **실행 중 CPU 재탐침(fastllm e2c82c220): 해당 없음.** 실행 중 피드백 루프가 없고, 비용은 로드 때의 프로브와 저장소에서 온다. **graph 안 D2H expert mailbox(fastllm bc723395c): 보류, 설계.** callstream과 비교한다.
- **launch_bounds 2 blocks/SM(exllamav3 #590): 보류.** `gate-ptx-spill` 표의 regs 열로 sm_120a의 웨이브 수를 Mac에서 계산한다.
- **버그 클래스 대조.**
  - 빈틈 4개는 수정 라운드 `gapfix1`로 보낸다(조용한 실패 금지).
    - DSA indexer의 NaN 무신호(vLLM #66839 계열)
    - `gpu-gemma4a` u32 곱
    - Metal attention uint 인덱스에 호스트 경계가 없음(MLX #4807 계열)
    - topology가 오프라인 CPU에서 잘림
  - 나머지는 안전하다.
    - router NaN과 bias 순서(llama.cpp #31005)
    - 0×NaN tail 마스크(FlashInfer f0031919b)
    - router f32
    - PDL 미사용
    - Metal 0 크기
    - mmap wire(MLX #4883)
    - 업로드 실패 슬롯
    - verify 수치(imp #3190)

**vllm-project/Kimi-K3.1-Pro-pruned75** (사용자 링크, 2026-11-06; 모델 카드만 읽음): Kimi-K3.1-Pro(K3 가 아닌 `kimi_k31`, 비전 포함, 원본 ~1.5 TB)의 라우팅 전문가를 층당 896 → 224 로 잘라낸 vLLM 스모크 테스트용 체크포인트 — 랭킹은 보정 데이터 없이 라우터 행의 부호 합(`sum(router.weight[i])`), MXFP4 safetensors 443–476 GB, GGUF 없음, GSM8K 5-shot 43.7 %(원본 수치 미기재), 카드 스스로 "큰 품질 회귀"를 경고.
- **지원 대상: 기각.** 다른 아키텍처·GGUF 없음·박스에 안 들어가는 크기·스모크 테스트용 품질.
- **라우터 가중치 부호 합 = 데이터 없는 핫/콜드 프록시: 비교만.** k3trace 의 실제 트레이스(`kimi-k3-rank.tsv`)가 나오면 GGUF 의 `ffn_gate_inp` 행 합 순위와 층별 겹침을 한 줄로 잰다(XS). 겹치면 트레이스 없이 콜드 블록을 노드로 보내는 플랜 B. 75 % 제거에서 43 % 는 "제거" 대신 "콜드 전문가를 느린 티어에"라는 우리 방향의 근거.

조사 대상에는 추론 엔진뿐 아니라 모델 변환·학습 도구(NVIDIA Model-Optimizer, llm-compressor, z-lab DFlash)도 넣는다. DSpark 작업이 09-24에 시작됐는데, ModelOpt의 DFlash 오프라인 학습(0.45, 07-06)을 09-28에야 봤다.

**NVIDIA Model-Optimizer `23355ed`** (조사 라운드 `modelopt`, 09-28; 보고 원문 `specs/research/modelopt-report.md`, 리드 세션 사본):
- **DFlash target 층 규약: 기록만.** ModelOpt의 `target_layer_ids`는 층 *출력*(`hidden_states[lid + 1]`, `hf_dflash.py:1044-1045`)이고, 서빙 캡처 id는 거기에 +1이다(`dspark.md` 표). 우리 [37, 38, 39]는 층 *입력*(`draft/mod.rs:12-15`)이라 ModelOpt id로는 [36, 37, 38], 캡처 id로는 [37, 38, 39]다. 두 규약이 한 칸 어긋나 있어서 변환기의 [38, 39, 40] 같은 +1 오류가 생기기 쉽다. 다만 V4.1 draft가 어느 층으로 학습됐는지를 독립적으로 증명하지는 않는다.
- **acceptance length 정의: 형식만 채택.** specdec_bench는 반복마다 낸 토큰 수의 평균이고(첫 프리필 토큰 포함, 턴 평균의 평균), 우리 positions/passes와 n = 96에서 −0.9 % 차이[유도]. 폭이 다른 AL끼리는 비교하지 않는다(그쪽 기본값 7, 우리 w = 1). w > 1 팔이 생기면 위치별 조건부 수락률을 `draft summary`에 한 줄 추가(XS).
- **V4.1 DSpark 재학습: 기각.** ModelOpt의 DSpark 바디는 Qwen3 dense 층이라 V4.1 모양 draft를 미세조정할 수 없다. w = 1에서 AL 상한은 2.0이므로 1.89에서 최대 +5.8 %[유도]다. 09-25 결정「드래프터 학습은 열지 않는다」를 유지한다.
- **draft 헤드 어휘 축소(`calibrate_frequent_vocab`)와 Markov W2 bf16: 기각.** 라운드는 draft 읽기를 제안당 1.45 GB, 2.1–2.6 ms로 잡고 절감을 0.72–0.89 ms로 예측했다. 그러나 rig-log 09-25 「짝 패스」 절이 이미 draft 본체와 특징 읽기를 패스당 0.3–1.6 ms로 쟀고, 패스가 스텝의 1.61배인 원인은 두 행 검증 패스 자체로 판명돼 있다(짝 패스, draft 없음, 1.58–1.61배). 이 레버들의 몫은 그 0.3–1.6 ms 안에 있어 잣대 아래다. 정정(09-28, `recentlit`): 오늘은 행당 호스트 다리 H가 카드 직렬 C보다 커서, 패스 = C_p + 2H(twoeng 모형, 실측 36 ms에 맞음)다. 카드 m행 런치는 어긋난 행 B의 카드 일을 없애지만, 그 일은 이미 A의 호스트 다리 그늘에 있어서 −0.8…+0.4 ms ≈ 0[유도]이다. 패스를 줄이는 것은 H다(적응형 residency, (b′), 행당 호스트 비용). m행 런치가 버는 것은 H < C가 된 뒤, (b′) + 적응형에서 +1.5–4.5 %[유도]다.
- **confidence head로 약한 제안 건너뛰기: 보류.** 우리 파일의 `conf_proj`는 적재만 되고 쓰이지 않는다(게이트 두 곳만 읽음). 패스 = 1.61 스텝이라 수락 확률이 p > 0.61[유도]인 제안만 이긴다. 평균 α가 0.89라 이득은 p < 0.61인 제안의 비율에 달렸다. 잴 항은 제안마다 confidence 출력과 실제 수락의 결합 분포 하나(박스 프로브, 기록 한 줄 추가가 필요). 검증 패스 레버 뒤에 둔다.
- **V4.1 DSpark 검증 폭: 닫힘(2026-10-13).** 적응형 residency 아래 합집합 호스트 슬롯은 r × 1.00–1.01로 는다(lease
  ds41-verify-width, A6000 plan a: r = 1/2/3/4/6에서 197/390/595/799/1198). 연속 토큰이 호스트 꼬리 전문가를 ~1 %만
  나눠 쓰므로 H는 행마다 13–15 ms 그대로다. 폭 w의 이득은 E(w)/(t₁ + w·H + D)로 α 0.9에서 +5 % 이하, α = 1 상한도 w = 4에서
  +20 %[유도]. `uniongroup`의 호스트 절약 전제(09-25 겹침 0.15–0.26)는 적응형 residency 이전 값이라 무효. 레버는 폭이 아니라
  H(드래프트 행당 호스트 바이트: 상주 전문가, bp의 둘째 카드)다.
- **GGML IQ1_S / IQ2_XXS / IQ2_XS 인코더(0.48 미릴리스): 기각.** k-quant 인코더가 없고, 출력도 GGUF가 아니라 safetensors 블록이며, 보정 없이 균일하다. llama.cpp의 IQ 양자화는 imatrix 가중이 필수다(`ggml-quants.c:3302`, `:3338`). 우리 IQ 계획(IQ4_XS)과도 겹치지 않는다.
- **AutoQuantize(비용·Shapley): 「Qwen3.8 tiered requant」 보류 전제 불변.** 층 하나의 expert 전체가 한 포맷을 쓰고, 활성 비율은 top_k/N 균일값이다. KL을 비트 예산 안에서 줄일 뿐 품질 손실 자체는 남는다. 공개 파일이 아니게 되고, 후보 포맷에 k-quant가 없으며, BF16 역전파가 필요하다.
- **skip-softmax sparse attention(0.48 미릴리스): 보류, 사용자 결정 사항.** 출력을 바꾸는 손실 근사다(질량을 버린다). 예측[유도]: Qwen3 pp4096 +1.6…+5.3 %, pp512 ≈ 0; V4.1 lcg 0(호스트 union 그늘 아래), prose ≤ 2 %; GLM은 해당 없음(본 attention이 이미 top-k). 그쪽 보정값은 128 × 128 기하라 우리 64 × 8 커널로 옮겨 올 수 없다.
- **Puzzletron·prune: 보류.** 구조가 다른 모델이 되고 공개 파일이 아니게 된다(tiered requant와 같은 이의에 더 강하다). 같은 목적은 적응형 residency가 무손실로 쫓는다.
- **KV AutoQuantize: 보류.** 후보가 FP8/NVFP4뿐이고, KV는 적재 몫이 작다(V4.1 kv32k 110 MB).

**recentlit** (조사 라운드, 09-28; 09-21~09-26 조사 이후 새로 나온 것. 보고 원문 `specs/research/recentlit-report.md`, 리드 세션 사본):
- **검증 패스의 카드 m행 런치: 보류, H < C 뒤로.** 위 정정과 같다. 잴 항 하나는 Σ_l (F_l − H_l)⁺이다. 층별 카드 앞단이 호스트 다리를 넘는 몫의 합으로, ideaverify 재생기의 층별 적중에 τ 182 µs/슬롯과 nsys 층별 F를 곱해 Mac에서 계산한다. 이것이 εC ≈ 0.5–1.5 ms를 넘을 때만 박스에서 ε(둘째 열의 앞단 추가 몫)를 잰다. 참고로 llama.cpp mmvq.cu의 MoE 다중 토큰 커널도 토큰마다 warp이고, expert 단위로 묶지 않는다.
- **등록 가능한 shm 호스트 아레나(exllamav3 #341, 09-15, MIT): 보류, adaptres 설계 입력.** ideaverify V5의 "host-register 거부 → 스왑 H2D가 DRAM을 세 번 지난다"는 파일 매핑에만 맞다. 익명 mmap의 flags 0 등록은 성공했다(`specs/wave-m6/notes-hoststream.md:5`, H2D 26.25 GB/s). 등록한 사본이면 스왑은 V4.1 −0.27, GLM −0.58 ms/토큰[유도]이다. 잴 항 하나는 등록 시간(s/GiB)과 두 카드 PORTABLE 여부(박스 프로브)다. 0.02 s/GiB 아래면 전체 등록, 그 위면 스왑 후보만 또는 배경 등록.
- **Qwen3.8 라우팅 국소성(llama.cpp #27861, 열림): 채택, adaptres 입력.** 정적 top-32는 다른 절반의 약 10 %만 덮고(균등 6.2 %), 층별 LRU-64는 약 67 %, LRU-128은 약 81 %다. 역산한 적응형 α 0.15–0.19는 V4.1형이라, A6000 한 장(f 0.36–0.59)이면 적중 0.82–0.92[유도]다. 그 67/81 %는 재생값이라 부풀었을 수 있다. 잴 항은 Qwen3.8 라우터 트레이스 재생(Mac)이고, 박스 덤프가 전제다.
- **두 카드 텐서 분할(카드 직렬 앞단을 두 카드로): 보류.** V4.1 +3…+17 %, Qwen3.8 (b) −3…+28 %[유도, 폭이 넓음]이다. 결판은 카드 간 리덕션 한 번의 지연 t_red 하나다(박스 프로브, 같은 자리에서 `cuDeviceCanAccessPeer`). t_red ≤ 10 µs면 사용자에게 올리고, ≥ 20 µs면 기각한다. 합 순서가 바뀌고 층마다 카드 간 동기가 생겨 "심플·지속가능" 원칙과 부딪힌다.
- **검증 폭을 생존확률로 고르기(vLLM #47808, llama.cpp #27210): w = 1은 기각(≤ +2 %), w > 1은 uniongroup 설계 입력.** 패스가 행에 선형이라 규칙이 닫힌 꼴이다. 초안 i를 S_i ≥ (H + O)/step ≈ 0.56일 때만 검증하면 오늘 k* ≈ 4, adaptres 뒤 7–8[유도]이다. 잴 항은 DSpark 위치별 신뢰도의 보정 곡선이다.
- **Qwen3 검증 m행의 expert 묶기: Qwen3 draft 설계 입력.** m = 8에서 routed 바이트가 Qwen3-30B −19 %, Qwen3.6 −10 %[유도]이고, V4.1은 m = 2에서 −0.8 %라 묶을 이유가 없다. 잴 항은 우리 Qwen3 체인의 r(m) = pass(m)/pass(1)이다.
- **SAM 코퍼스 draft(exllamav3 `07e612fa5`, 09-27, MIT): 보류, Qwen3 draft의 공짜 층 후보.** 잴 항은 고정 코퍼스를 더했을 때의 수락으로, `tools/ref/draft-accept.py`에 코퍼스 팔을 더해 Mac에서 잰다.
- **AVX2 호스트 커널: 새 레버 없음.** KT #2212의 L2 M-타일링은 m_e ≳ 110부터 효과가 나는데, 우리는 G8에서도 m_e ≤ 86[유도]이다. 기각.
- **VAMP(2609.13537), Routide(2609.29032): 기각.** VAMP의 expert → KV 전환은 단일 스트림에서 적중 < 1점이다. Routide는 adaptres 게이트에 "용량 < 순환 작업 집합" 합성 케이스 하나를 남긴다.

**처분 규칙(사용자 09-28, "어드바이저와 상담해서 실험하고 이득이 명확하면 하는거지")**: 원장 항목은 항목마다 사용자에게 묻지 않는다. 어드바이저와 상담하고, 잴 항을 잰 뒤, 같은 임대 A/B의 구간 하한이 0보다 크고 효과가 예측 안에 들면 착륙한다. 프로브는 항을 정할 뿐이고, 이득의 증명은 구현 뒤 A/B다. 출력을 바꾸는 손실 근사(skip-softmax, MoE-Spec, 가지치기, 재양자화)는 이 규칙 밖이라 계속 사용자 결정이다.

**modeltools** (조사 라운드, 09-28; 공개 draft·학습기·보정 도구. 보고 원문 `specs/research/modeltools-report.md`, 리드 세션 사본):
- **Qwen3 공개 DFlash — 수락률 닫힘, s 대기**(e1, 09-28): 우리 Q4_K_M greedy 출력 48시퀀스(산문 24·코드 24, 앵커 24,576)를 Mac에서 재생했다. 걷기 AL은 폭 2에서 2.27, 폭 7에서 3.06이고, 산문과 코드는 폭 7에서 0.12 차이다(rig-log 09-28#q3dflash-accept). S(j) = AL/(1 + s·j + D/t1)로 두면 어느 s에서도 폭 2가 최적이다. s = 0.30이면 1.31배(Q8)·1.22배(bf16), s = 0.46이면 1.10배·1.04배다[유도]. 판정 항은 s 하나이고, 탐침 시팅의 P = 2–5 항목이 잰다. s ≤ 0.35면 구현 라운드를 연다(5층 llama 드래프트, attention 모양이 `flash_gqa` HEAD 128 GROUP 8과 같음, 행별 argmax 필요). s ≈ 0.46이면 m행 expert 대역(s를 바닥 쪽으로 내리는 레버) 뒤로 보류한다.
- **unsloth imatrix의 층×expert 카운트: 채택(XS–S).** 우리 GLM·Qwen3.8 첫 샤드 헤더의 `quantize.imatrix.file`이 공개된 `imatrix_unsloth.gguf`를 가리키고, 그 안의 `blk.N.ffn_*_exps.weight.counts`가 라우팅 카운트다. GLM에 없던 held-out 정적 목록이다(예측 적중 38–50 % @ f 0.233[유추]). 적응형 residency에는 이득이 약 0이다(시드 무관). 검증은 `macverify`의 GLM 트레이스 재생.
- **V4.1 DSpark의 다른 학습본: 없다.** 전부 `mtp.*` 재포장이다. 다른 변환기(JigSawPT)도 `dflash.target_layers = [37, 38, 39]`를 쓴다. 다만 같은 PR 포크의 변환기라 완전히 독립된 확인은 아니다.
- **GLM DSpark(RedHat): 보류.** k = 1 천장이 네이티브 MTP와 같고, `glmmtp` 사슬이 이미 있다. **Qwen3.8 DFlash(PixelML): 기각**(NVFP4 타깃 전용, `q38mtpd`가 이 모델의 draft). **Qwen3.6 draft들: 보류**(Qwen3-30B의 두 항과 `deltalanes` 뒤).
- **draft 트레이너(speculators, SpecForge, DeepSpec): 보류.** 셋 다 오프라인 은닉 상태 파일로 학습하고, A6000 한 장에 들어간다. 한계는 데이터량(30B 탭 24.6 KB/토큰)이다. 공개 draft의 수락이 공개 수치보다 크게 낮을 때만 연다.
- **k-quant 보정 도구(AutoRound의 GGUF 출력): 기각.** 같은 크기에서 더 낫다는 KLD 증거가 없고, 파일 교체는 사용자 결정이다. TorchAO·llm-compressor는 GGUF를 쓰지 않는다.

**ideaaudit-models** (우리 조사 22개의 점검, 09-28; 보고 원문 `specs/research/ideaaudit-models-report.md`):
- **고아, 박스 프로브 카드로:**
  - B′(gate·up GEMM + SwiGLU-q8_1 에필로그, 512스레드): Qwen3 pp4096 +3.3…+7.3 %[유도]. "B′는 지연 모형으로 다시 계산한다"는 약속이 이행되지 않았다. 잴 항은 배리어 항(ncu).
  - gemm_q6k: −2…−20 ms[유도]. A-Q6K 기각(`:559`, "Q4_K와 같은 읽기")과 q3gemmb 보고의 "q6k는 이제 L1에 묶였다"가 부딪힌다. 잴 항은 병목 단위(ncu).
  - GLM 디코드 틈(실측 47.7 대 예측 41–43 ms): 카드 쪽이면 약 +13 %[유도]. `:59`가 "GLM 시팅 nsys"로 미룬 뒤 돌리지 않았다. 잴 항은 q8_0 gemv GB/s(nsys).
  - Qwen3 QKV 한 런치: pp512 +2…+4 %[유도]. 잴 항은 P = 512 k·v 런치 시간(nsys).
- **고아, 빌드만:** Qwen3 flash SM당 3블록(레지스터 196 → ≤ 168): pp4096 +1.4…+2.8 %[유도]. 잴 항은 ptxas 레지스터와 스필. 잣대 가장자리라, 카드 캡처 안에서 나오는 경우에만 쓴다.
- **전제 변화:** glmops G3와 qwen4arch Q6-③의 "검증하면 호스트 바이트가 m개 토큰에 나뉜다"는 실측 합집합(k = 2에서 0.906)과 모순이다. GLM MTP k = 1은 +2…+17 %[유도]로 줄고, 순서(선택기 ‖ 프리필 ‖ 적응형 → MTP)는 그대로다.
- **보류:** 접착 사다리 F2·F3·F4(+4.7…+5.3 %, act 평면 뒤), H1(head_norm f64 → f32, +1.7…+2.3 %, 비트 재핀), gemmpipe c1a(act 평면 뒤), pf/pf2(흔적 0, 출처를 다시 읽는다).
- **산술로 기각:** ubatch 그래프 캡처 0.37 %, GLM hc_post 접기 0.7 %, 디코드 스텝마다 ProMoE식 프리페치(PCIe 0.64 ms 대 호스트 계산 120 µs), 로드 때 slab 재배치·A2 BN128(GEMM이 지연에 묶임).

**ideaaudit-card** (우리 조사 36개의 점검, 09-28; 보고 원문 `specs/research/ideaaudit-card-report.md`):
- **전제 변화 — r8(`1ad6599`) 뒤 V4.1 프롬프트의 병목이 바뀌었다[유도].** lcg P = 512는 route 창이 직렬로 드러난 합(67.2 ms/층-배치)이고, lcg P = 4096은 호스트가 묶고(카드 여유 약 16), prose P = 4096은 카드가 묶는다(호스트 35 대 카드 44–46). 같은 칸의 레버는 헤드룸 하나를 나눠 써서 더해지지 않는다.
- **B4(프로젝션 넷 IMMA): 순서를 t_IMMA 실측으로 정한다.** 09-26 결정(B1 → G → 스트리밍 → B4)은 "lcg는 호스트에 묶인다"는 전제 위에 있었다. 새 예측은 lcg P = 512 +14…+18 %, prose P = 4096 단독 +14…+28 %[유도]다. 반면 hoststream은 r8 뒤 상한 +15…+20 %로 절반이 됐다. 프로브에서 m = 128 네 프로젝션의 t_IMMA를 재고, 예측이 서면 B4를 스트리밍 앞으로 옮긴다(위 처분 규칙). 비트 틀(off 팔 불변식, on 팔 밴드 + PIN)은 09-26 결정 그대로다.
- **비트 동일, prose P = 4096 카드 헤드룸(약 10–12 ms/층-배치)을 나눠 씀:** batchwide shadow(+9…+14 %, `cardnext:249`), GT (e, ρ, t) 블록 순서(+4…+6 %, S, gtdram ncu). 둘을 합치면 헤드룸이 거의 찬다. IMMA shadow는 그 뒤 약 0이다.
- **down 활성값 q8_K:** 사용자 조건("h3tile을 먼저 올려 c를 실측")의 앞 절반이 r8로 섰다. 잴 항은 r8 뒤 union 벤치 m 8·16의 c다. 예측은 lcg +5…+20 %, prose 0[유도].
- **장부에만 있던 열린 레버:** 디코드 join 고정 비용 36 µs × 40층 = 1.44 ms, 목록 켠 스텝의 6.5 %(`plan-ledger:1018`). 잴 항은 목록 켠 디코드 nsys다. L2 프리페치는 0.7–1.3 %로 잣대 가장자리라 보류.
- **보류:** draft-ahead(+0.7…+3.9 %), conf_proj 적응형 k, populate를 업로드 밑에 겹치기, 뜨거운 engram 행 고정.
- **기각:** 상주 expert 자기 초안(수락 1이어도 plain과 같다), b4hc(`ac250bb`가 임계 경로 밖으로 옮김), 다중 블록 argmax 0.22 %, K9, KV fp8/fp4(손실, 디코드가 깊이에 평평), MoE-Spec(손실).
- **흐름 모형:** 오늘 흐름(r8, G2, 스트리밍 없음)을 재현하는 칸이 없다. `macverify`가 r8 상수 행을 넣고 위 예측을 다시 낸다.

**ideaaudit-host** (우리 조사 30개의 점검, 09-28; 보고 원문 `specs/research/ideaaudit-host-report.md`). 흐름 모형에 오늘 구성(B1 + T + G2 + r8)을 넣은 시간선[유도]: lcg P = 4096은 호스트가 묶고(0.95), prose P = 4096은 카드가 묶는다(0.93). 그래서 호스트 레버는 lcg에서만 값이 있다.
- **down 활성값 q8_K: 조건 충족, 라운드를 연다.** 09-28 결정(`:130`)의 조건은 h3tile-a의 c가 예측 안에 드는 것이었고(22.20 → 14.63 µs, `ffb6b41`), r8도 기본값으로 착륙했다. 예측[유도]: 목록 없음 lcg pp512 +6.8…+9.0 %, pp4096 +8.8…+11.8 %; prose +1.6…+5.0 %; 디코드 0. 잴 항 하나는 c_r8 중 down 몫(예측 5.0–8.5 µs)이고, 프로브 시팅의 union 벤치가 잰다. q8_K 뒤 lcg union은 W 바닥에 닿아, 호스트 계산 레버가 0이 되고 스트리밍만 남는다.
- ~~**hoststream: q8_K 뒤로 보류.** r8 뒤 상한은 lcg P = 4096 +17…+20 %[유도]로, r8 전 사다리(+37.8 %)의 절반이다. q8_K와 대체재라 q8_K 위에 붙이면 추가분은 +11…+13 %다.~~ 정정 09-28(streamdesign): 이 판단과 위의 "prose는 카드가 묶는다"는 빈도 목록 384 전제다. id 접두 기본값에서는 실제 텍스트가 호스트에 묶이고, 스트리밍이 q8_K보다 먼저다(산문 pp512 +47 %[유도]; hoststream 행). triage의 DRAM 프로브 명세(`union:4x8u0.125`)는 r8 전 union이라 낡았다.
- **(c′) prefill route enqueue를 SMT 형제 스레드로: q8_K 뒤로 보류.** lcg P = 4096 +3.0…+7.6 %[유도]. 잴 항은 G2의 `stat prefill` `enqueue_ms`(프로브 시팅).
- **새 텍스트의 engram 행이 차갑다: 잰다.** r8 뒤 파일 캐시 여유는 47.5 GB로 engram 표 84.6 GB의 56 % 이하만 상주한다. 완전히 차가운 P = 4096 프롬프트는 −3…−6 %, 호출 시작에 WILLNEED를 한 번에 내면 +2.6…+5.3 %를 되찾는다[유도]. 따뜻한 공개 표에는 0이다. 잴 항은 held-out 프롬프트 행의 페이지 캐시 상주율(mincore, 읽기 전용).
- **E10(층 l+1 라우터로 다음 층 호스트 행 미리 끌기): E10만 잰다.** plain 디코드 상한 +15…+27 %[유도, kr-research], DSpark에서는 0이다. 잴 항은 E10의 h(handoff x 덤프 → Mac 재생). 09-23 이래 측정되지 않았다.
- **V4.1 prefill route 그래프 캡처:** prose +2…+6.5 %[유도, 런치 간격 가정]. 기존 nsys sqlite로 런치 간격 합을 읽는다. CED 폭이 층마다 달라 그래프 키가 많다.
- **Qwen3.8 ubatch 전체 expert 스트리밍:** routed 바이트를 GGUF 헤더에서 세는 Mac 산수가 먼저다. 크기 L.
- **산술로 기각:** 행 분할(통째 배치가 2.1–4.0배 낫다), 요청별 draft 선택·E19, hc-lag 층간 겹침(`ac250bb`가 이미 가져감), CacheGen(속도 0), Q6_K 호스트 타일(GLM union의 0.9 %).
- 적응형 residency(`da7a3ea` 등)와 Qwen3.8 계열 여럿(`5ef6051`, `39357f6`, `cf3fbbf`)은 아직 main이 아니라 브랜치에 있다. 이들을 전제로 한 판정은 착륙 뒤 다시 본다.
- **ik `-ub ≥ 2048` 프리필의 호스트 expert 스트리밍**(`iktwo` 보고, 09-28): ubatch마다 호스트 expert를 카드로 복사하는 방식이고, 오프로드 버퍼를 3090에 두면 PCIe 천장이 약 546 tok/s[유도]다. **처분: 새 라운드 없음** — 우리 `hoststream` 카드(위)와 같은 레버이고, 그 예측(pp4096 링 128 prose 499, B1까지 544–573[유도])과 맞는다. 참조 일치로 기록.

**residency 교체 비용** (e1, 09-29; rig-log 09-29#cprobe, #resnsys, #odprobe, #odmax, #swapprio-ab, #odswap-ab):
- **교체 H2D를 2 MiB 청크로 나눠 페이스 맞추기(swappace): 효과 없음.** 청크를 스텝 포트의 go에 맞춰 풀어도 주기 초과는 그대로였다. 초과의 주인은 링크가 아니었다.
- **스테이징을 호스트 대기 창 안으로(stagewin): 효과 없음.** `stage_out_bytes 0`(창 밖 스테이징 0)인데도 초과가 약 20 ms로 거의 그대로였다. 그때 초과는 언팩 대기가 지배하고 있었다.
- **언팩 뒤 배치 대기 제거(unpacksimt 42블록 + 스트림 우선순위 swapprio): 채택.** nsys에서 무거운 스텝 초과가 6.14 → 3.40 ms로 줄었고, 두 카드 A/B에서 residency 디코드가 32.65 → 37.36 tok/s(1.144 ± 0.021, 3바퀴)였다. r3fix와 함께 착륙한다.
- **교체 원본 O_DIRECT(d, odswap): 보류, 브랜치 `odswap`에 둔다.** c 1.74로 스테이징 7.72의 4.4분의 1이고, 한 스레드가 속도 제한 없이 6.12 GB/s를 읽는다(`odmax`). 구현은 게이트를 통과했고 호스트 다리를 16.41 → 15.28 ms로 줄였다. 하지만 A/B는 1.006 ± 0.009로 자 안이다. 창별로는 교체가 몰리는 앞 두 창이 빠르고 뒤 두 창이 세 바퀴 모두 느리다. 뒤쪽이 느린 기제는 모른다. 또 O_DIRECT를 받지 않는 파일 시스템에서는 `SwapMachine::new`가 이름을 대고 멈추는 요구가 새로 생긴다. 다음 확인은 패스별 기록(`late`, `od_bytes`, `stage_us`)이다. `depth-ds41.sh`는 팔의 원시 출력을 변수로 읽고 곡선만 남긴 뒤 버린다. 그래서 그 기록을 남기는 러너 줄(팔 출력 보관)이 먼저 필요하다.
- **익명 등록 영역 b-전체: 보류.** 직접 DMA c는 0.62로 가장 싸다. 그러나 모델 파일이 페이지 캐시에 있으면 204 GiB 사본이 RAM에 들어가지 않고, 참조 엔진의 따뜻한 로드와 부딪힌다. 등록 비용 팔은 `READ_ONLY` 익명 등록에서 801로 실패해 값이 없다.
- **GDS: 보류, 사용자 판단.** A6000은 지원하고 3090은 지원하지 않는다(GDR). NVMe P2PDMA 경로는 모듈 옵션 둘과 설정 하나, 재부팅이 필요하다(원장 B3의 정정 줄). (d)가 착륙한 뒤 남은 초과를 보고 판단한다.

- **Host streaming in a prompt call (callstream, `BLOOMERY_HOSTSTREAM`): landed off by default; on by default under a residency since the user's decision of 2026-09-30 (unset follows `BLOOMERY_RESIDENCY`).** Two rounds each, same binary (rig-log 09-30#callstream-pp-a, #callstream-pp-bp): pp4096 +3.8 % on plan (a) and −1.5 % on (b′), under both cards' bands (+10…+22, +8…+19); pp512 flat. The decode after the call is +20 % / +16 % on (a) and +18 % / +12 % on (b′) after 512 / 4096 prose tokens, because the call's picks stay for the decode. The pp miss is not staging (backlog 0, all 584 pick records). Summing the same logs' per-layer-batch records (round 1, P = 4096, off vs on; round `cspp`, report in the lead's specs `release/cspp-out/report.md`): the host union fell 9,746 → 7,350 ms, and the chain thread's enqueue + wait rose 1,149 → 3,280 ms, taking almost all of it back; the card's shadow phase (`card_in_ms`) rose 2,720 → 4,630 ms, so the prompt turned from host-bound to card-bound. The chain's new block is in the code: under streaming `shadow_pick` reads the route's ids through `routed_ids`, which calls `set.routed.synchronize()` on the chain thread once a pick (`crates/gpu/src/host/batch.rs:484`, `crates/gpu-deepseek41/src/body/prefill.rs:2342`), and the streamed pass waits for the pick's copies on the engine stream (`prefill.rs:2381`). Round 1's off row also paid the lease's cold first 4096-id read (prologue 515 ms against 227 ms). Levers [derived, not measured]: read the ids after an event instead of a chain-thread sync (8a's C1 track); cap admissions at the balance point (+5…+7 % at pp4096); pick from the previous group's counts so the fill gets a head start; per-expert landed events (`crates/gpu/src/host/swap.rs:2519` records one for the whole pick). The one term the logs cannot split is the growth of `card_in` into the landed wait, the streamed kernels and the pass split: nsys at `prose:512` with streaming on, layer 15 (20 admissions), which first needs `tools/ref/nsys-ds41.sh`'s prefill form to accept the corpus arms.

**TensorFold `c464617`** (0.6.0, Apache-2.0 since 0.6.0; investigation round `tensorfold`, 10-01; original report at `specs/release/research/tensorfold-report.md`, the lead session's copy). Its CUDA path needs sm_89+, so it does not run on our cards, and no number of theirs goes into our tables.
- **A. Reduced Qwen3.8 MTP head (`BLOOMERY_MTP_HEAD_ROWS`): to validate.** The lever exists but was never timed. The full Q8_0 head is 675.4 MB per walk × 3 walks = 2.03 GB per window. A list of 79,591 rows saves 2.0–2.3 ms per window, for a net +3…+6 % decode [derived]; coverage loss is the term that remains. Settled by a same-binary A/B (A6000, prose P 512/4096, 6 rounds), with the list built from text disjoint from the measured prompts.
- **B. Per-round width from draft confidence: to validate.** `MtpDraft.p` is already read back but `chain` drops it. A row pays when prefix acceptance > 0.665 [derived]. Fixed widths come out within 0.5 % [derived], so any gain comes from the per-round spread, which is unmeasured. Settled by a functional run that prints each window's (p_j, accepted_j), plus a Mac replay. Size S.
- **C. Exact sampled drafting: hold (L).** Today sampled requests are never drafted. 0…+60 % on sampled decode [derived]; acceptance under coupling is the unknown. Its first step is XS on its own: the sampler draws even when one candidate survives (`crates/sampler/src/lib.rs:299-304`), so draw n = position n.
- **D. Replay recurrent state instead of one lane per row: hold.** +0.9…+1.5 % at P 4096, under the ruler alone [derived, assuming the delta kernel is bound by state bytes]. Only alongside E.
- **E. Wider windows: hold, behind B and D.** 0…+5 % [derived].
- **F. Two verify rows per MMA tile (`flash_gqa.rs:43-45`, 8 of 16 rows idle): hold.** ≤ +1.3 % at P 4096 [derived upper bound].
- **Rejected:** trees (routed bytes are re-read per position), DSpark k ≥ 2 at fixed width, a bf16 lane matmul (our q8 m-column path is already row-independent), FP8/NVFP4/cluster kernels (sm_89+), a ring margin in place of the V4.1 shadow (≈0). Multi-stream shared rounds are throughput, not single-stream: hold.

**Resident slots in one pass** (line1's DeepGEMM round, out-of-scope spot, 10-05; line2 owns): today a qwen3 seat round
of N slots is N passes, one slot each (`crates/gpu/src/model/slots.rs`, `Engine::advance_slots`), so the dense
weights are read N times a round. One pass over all N slots reads them once; the m ≤ 8 arm already takes several
columns. **Hold (L), behind A8s.** Prediction for Qwen3-30B-A3B at N = 2 [derived, parameter counts, not measured]:
dense per token ≈ 1.2 B params (attention 0.91 B + head 0.31 B), routed ≈ 1.81 B; a round reads 6.0 → 4.8 units,
round −20 %, aggregate ≈ ×1.25 if the step is byte-bound, more where it is latency-bound (launches halve). Per-slot
attention stays per slot (separate KV planes). The term to measure first: our r(m) = pass(m)/pass(1) on the qwen3
chain at m = 2 (the same term as the recentlit "verify m-rows" line above).

- **llama.cpp b11443 speed changes** (10-06, GLM rounds lcpp-cuda and lcpp-host; reports in the lead specs
  `leader/lcpp11443/report-{K,H}.md`): nothing predicts ≥ 1 % on a greedy headline.
  - #29184 (the shared expert rides the routed MMVQ launch), ledger only. Folding our shexp gate_up (+ q8_1 + sh_down)
    into the routed `_sel` launches saves 2–3 launches per MoE layer: −68…−102 µs at L = 40 and c_node 0.852 µs, which
    is 0.2–0.3 % of the V4.1 step [derived]. It is 0 under residency, because it sits in the host bridge's shadow.
  - #29901 (the 4-head indexer tile; it dispatches for n_head == 4, i.e. qwen4exp, not GLM). Our `qsa_score` already
    stages the pooled key tile once per 8 rows. The residue is the per-row barrier pair and the 4× shared re-read, a
    ceiling of 10–20 % of that kernel. It is 0 at P ≤ 4096 (no scoring below position 2048); revisit at ≥ 32k contexts.
  - #29393 (RMS_NORM + SCALE), have: every norm of ours is one fused launch.
  - #27851 (CPU k-quant tiles), already rejected at the KT #2212 line above (m_e ≤ 86 < break-even).
  - **#27694 rejection-sampling verify (adopt candidate, serve at temp > 0):**
    - The problem: our drafted seats accept by exact match (`crates/runtime/src/speculative.rs:202`
      `accepted_rows`), so acceptance falls with temperature.
    - The fix: accept with min(1, p/q) and draw the residual from norm(max(0, p − q)). This keeps the distribution
      exactly.
    - Upstream measured +5–13 % acceptance length for draft-mtp at temp 0.7.
    - Predicted +4–12 % serve decode tok/s at temp 0.7 on q38/glmmtp [derived from upstream's band]. 0 on greedy
      headlines.
    - Out of scope: the V4.1 DSpark block draft.
    - Trap: the n-gram lookup draft keeps greedy verify (#29924's bug).
    - The draft's q already exists (`crates/gpu/src/mtp.rs`).
  - **Check (S): post-EOG kept rows** (#29638's class). `generate` truncates the emitted tokens at the first EOG
    (`crates/runtime/src/lib.rs:268`) after the verify has committed `kept` rows past it. If a serve seat keeps the
    context across turns, those rows can survive into the next turn's prefix. One serve trace confirms it, and the
    likely fix is to bound `kept` at the EOG.
  - Baseline movement: re-cut the llama.cpp rows at ≥ b11443 for Qwen3.8 (mainline draft-mtp #29761, upstream 1.55×
    on DGX Spark), GLM-5.3 (mainline #27773, still undrafted) and V4.1 (mainline, no longer the PR branch). Qwen3.6
    and Clef move a little (#29184, #29393). The V4.1 llama.cpp pp4096 arm has stood FAIL since 09-28 and must be
    resolved at that sitting. The box's `llama.cpp-mainline` (`53ed051ce`) moves first. The sitting needs the user's
    approval (> 30 min).

**NVIDIA / CUDA-Rust 수확** (조사 라운드 `harvest-toolchain`·`harvest-nvquant`·`harvest-wide` → 종합 `harvest-synth`, 10-11; 원문 worker4 세션 scratch `harvest/`):
- **명령 쪽 GEMV 기법(CUTLASS int4 magic-number·lop3, TRT interleaved converter, e2m1 LUT·cvt, epilogue 전역 스케일): 기각.** 우리 `_sel`은 A6000에서 이미 579–701 GB/s이고, dp4a 경로라 원소마다 int→float 변환이 없다. Spark는 풀 바이트당 발행 여유가 A6000의 1.7–3배[유도]라 두 기계 모두 모델이 0이다.
- **sm_121 block-scaled FP4 MMA: 트래커.** 핀에 `mxf8f6f4`(e2m1 × ue8m0, `register_mma.rs:1302`)가 있다. 값을 하는 곳은 e2m1 가중치(MiMo MXFP4)의 프리필뿐이고, 그것도 프리필이 지금의 IMMA보다 계산에 묶였다는 증명 뒤다. Qwen3.8·GLM의 K-quant 파일, 디코드, m ≤ 10 검증에서는 0. `sm_121a` 대상(archkey S3, 장부 32행)이 필요하다. 판정 항은 기여자 이슈 #18, 비트 대응 탐침은 #19.
- **NVFP4 저장 형식: 기각.** 4.5 bpw로 Q4_K(144 B/256)와 같고, 로더가 읽지 않는다.
- **호스트 샘플러 단일 임계값(TRT fusedSampling, w = p/p_max): 검증 먼저.** 실제 어휘 행에서 `Sampler::sample` Mac 벤치, 예측 0.1–1.5 ms. 0.3 ms 이상일 때만 이식하고, 같은 유지 집합과 같은 추첨으로 게이트한다. greedy 헤드라인은 0.
- **Spark logits 회수가 새 Vec으로 감(`head.rs:448`; cuTile 튜토리얼의 새 페이지 복사 0.13 GB/s): 검증 먼저.** 표본 토큰당 0–4.7 ms[유도]. 기여자 이슈 #17(표본 대 greedy).
- **Spark의 PDL: 트래커.** sm_90+라 sm_86에서 0. 2.6–4.4 ms의 비바이트 나머지에 작용한다. 기여자 이슈 #17의 nsys 판독 뒤.
- **GLM 프로모: 수확 레버 없음.** 벽시계는 카드 직렬 + Σ브리지이고, 카드 쪽 열린 항(q8_0 gemv GB/s)은 이미 원장에 있다. TRT의 KDA 최적 경로는 sm_100/103 전용이다.
- **Spark 풀 지속 읽기: 이미 측정됨(#13, juliankang4).** `cuMemAlloc` 233 GB/s, write-combined 235. 「200 이상이면 커널 작업은 바이트 레버 말고 0」 판정이 섰다.
- **이미 가진 것:** m열 GEMV, split-KV 디코드, KDA/GDN 디코드, conv1d update, router + quantize(qwen3moe), moe align, QK-norm + RoPE, gated norm, 디바이스 워드 그래프, n-gram 드래프트.
- **업스트림 후보: `cuda-intrinsics-gen`의 `mxf4nvf4` admission.** #1329 뒤. 중복 검색, 형제 선례, ptxas `sm_121a` FAIL-first가 남았다. 우리 쪽 소비자는 아직 없다.
- **장부 정정:** 1번 머지(`cc32f261`이 핀에 있음), 13번은 저장소 이전으로 닫힘(NVIDIA/cuda-rust#1438에서 다시 만든다), 19번 링크 이전, 3·15·25번 제출처 이전.
- **NVIDIA flare-local-inference(47581cc, 10-21 읽음) — 프롬프트 quantum 연결: 이슈 #583.** 서버 쪽 교대 실행은 이미 있다(d73f44793). 실제 좌석은 `prompt_quantum`에 `None`을 답한다. 카드 전체 Qwen3-30B에서 4,096 프롬프트가 다른 스트림을 약 0.60 s 세운다. 512 단위면 약 0.08 s[유도]. 0단계는 비트 동일 확인.
- **같은 출처 — 메시지 경계 체크포인트: 이슈 #582.** 저장 상태가 메시지 시작점을 갖고, 상태끼리 위치 행을 공유한다. 0단계는 놓친 접두를 재는 캐시 레코드.
- **같은 출처 — logprob 요청이 draft를 끈다(`serve/src/logprobs.rs:23`): 트래커.** Qwen3.8 P 4096에서 79.33→57.88 tok/s(plan.md의 q38rules 값). 축약을 호스트에서 한다: 토큰당 0.7–1.2 ms와 600 KB D2H[유도].
- **같은 출처 — 모두 NaN인 행의 샘플링(`sampler/src/lib.rs:436`이 id 0을 답한다): 확인 먼저.** logprob 경로는 이름 있는 거부다. 디바이스 fault word가 먼저 잡는지 읽고, 아니면 이름 있는 오류로.
- **같은 출처 — DSpark 채움 토큰: 확인 먼저.** 우리는 `tokenizer.ggml.mask_token_id`, 참조는 체크포인트의 `dspark_noise_token_id`. 변환 파일에서 두 값을 읽어 비교한다.
- **같은 출처 — 재생 전 scratch 오염 게이트: 채택 후보.** 캡처 그래프가 읽지만 그래프가 쓰지 않는 버퍼를 잡는다. MTP/DSpark 캡처 재생에 적용.
- **같은 출처 — GLM batched-speculation 결함: 우리와 무관.** 패키지 export가 scratch를 0으로 지우는 문제다. 우리는 export가 없고 행 수마다 캡처한다(최대 8).
- **같은 출처 — GLM NextN draft 폭 1 대 5, 샘플링 기본값을 모델 카드에서, T>0의 `min(1,p/q)` 수락: 트래커.** 각각 한 번의 A/B가 판정한다. 수락 규칙은 draft의 q가 필요하다(Qwen3.8만 있음).
- **같은 출처 — 기여 후보 셋: 닫음(2026-10-21).** 저장소가 PR을 협업자에게만 연다(`pull_request_creation_policy: collaborators_only`); 사용자 "우리 갈길 가자". 기록으로만 남긴다: D2 `docs/api.md:107`의 'temperature 0 거부'가 :372와 코드(clamp 뒤 검사)와 어긋난다(문서 한 줄). D1 export의 `os.pread` 11곳이 Windows를 막는다(TODO.txt의 요청, dopc에서 FAIL-first 가능). D3 공용 Jinja 경로가 클라이언트의 특수 토큰 철자를 토큰으로 읽는다(#573과 같은 부류, 이슈 먼저).
- **DeepSeek DeepInfer(774ce24)·deepseek-recipe(935817c), 10-21 읽음 — V4.1 프롬프트 형식이 공식 인코딩과 다르다: 라운드 후보 1순위(정확성).** 1017 GGUF의 `tokenizer.chat_template`은 우리 픽스처 `v41-chat-template.jinja`와 바이트 동일한데, V4식이다: `<｜System｜>` 토큰 없음, 사고 모드 기본 `Reasoning Effort: 75 (range 1-100…)` 줄 없음, max는 V4의 'Absolute maximum' 문단. 공식 V4.1 인코딩(`deepseek-recipe-encoding/src/v4/dsv41.rs`)은 셋 다 다르게 쓰고 후속 system의 `### Updated Tool Schemas`, `<｜latest_reminder｜>`도 있다. HF 1017 저장소에는 chat_template이 없다(`encoding/` 파이썬뿐). 품질 영향은 잰 적 없다.
- **같은 출처 — 프롬프트 제어 토큰 주입: #573으로 닫힘**(v41-spaced 템플릿이 그 게이트에 있다). 출력 쪽 DSML·`</think>`를 텍스트로만 판정하는 것(`serve/src/dsml.rs`)은 같은 부류의 남은 반쪽: 트래커.
- **같은 출처 — `use_qnorm`·`yoco_swa_share_hidden`: 결함 아님.** HF 1017 config.json에 두 키가 없고, DeepInfer의 HF 경로(`hugging_face/config.py:44,47`)는 둘 다 False로 채운다 = 우리.
- **같은 출처 — 디코더 SWA 경계 재생(손실 근사, P=1.5k −26 %·5.6k −11…−17 %[유도]), 샘플 요청 DSpark 거절 규칙(x1.02–1.12, a 가정), 신뢰도 헤드(+2.3…3.6 %[유도], 자체 표 −1.5 %@16), engram 상수 재유도, HC fn q3_K 품질 KL: 트래커.** 인덱서·후보 블록·rope·압축·HC 믹스·DSpark 특징 탭은 같은 수학. 보고서: 리드 세션 `night/deepinfer/report.md`.

**한 프로세스에 여러 모델** (사용자 아이디어, 10-12; 다른 엔진 조사는 리드 세션 웹 검색): llama.cpp router mode(`--models-max`, LRU), mistral.rs(런타임 로드·언로드), vLLM(인스턴스당 한 모델, sleep 1/2), Ollama·LM Studio는 모두 모델을 통째로 올리고 내린다. 여러 모델이 VRAM/RAM/NVMe 예산 하나를 텐서·expert 단위로 나눠 쓰는 엔진은 찾지 못했다(좁은 조사).
- **공유 residency(모델 N개, 티어 예산 하나): 보류, 기록만.** 통합 티어 residency의 확장이다. 쉬는 모델은 언로드하지 않고 RAM·NVMe로 밀려나므로, 전환 비용이 전체 재로드(vLLM 블로그 30–100 s 이상)에서 핫셋 page-in으로 바뀐다. 카드 시간도 공유이므로 스케줄러가 하나여야 한다. draft 모델은 이 구조에서 앉은 모델 하나가 된다.
- **빠른/느린 모델 전환, 디시전 모델 라우터: 보류, 공유 residency 뒤.** `serve/src/decide.rs`의 seat(요청당 프롬프트 한 번, 생성 없음)가 앞단 라우터의 뼈대다. 값은 라우팅 정확도로 정해진다.
- **작은 모델·임베딩(#59 EmbeddingGemma 2)으로 메인 모델 expert 선적재: 검증 먼저(Mac).** 프롬프트 단위 임베딩은 도메인 사전 분포만 주고, 토큰별 라우팅은 맞히지 못한다. 정상 상태 예측은 0 근처다(적응형이 이미 78–81 %, `ideaverify`). 후보 구간은 도메인 전환 직후의 콜드 스타트와 프리필 전 선적재뿐이다. 측정은 `routetrace` d2-chat 트레이스를 `router-residency.py`로 재생하고, 전환 뒤 N토큰 적중률을 적응형 단독과 프롬프트 사전 분포를 얹은 경우로 비교한다(박스 없음).
- **범위 충돌:** 위 「llama-server parity」 표가 embeddings와 `/models/load`·`/unload`(router mode)를 out of scope로 둔다. 착수할 때 사용자가 다시 결정한다.
- **vLLM Kimi K3 디코드(블로그 2026-10-16, GB300 TP8/16): 대부분 해당 없음.** 이득의 큰 몫은 NVLink TP all-reduce 융합이라 bloomery(PCIe, TP 없음)에 없다. 남은 세 가지는 `kimiread`(Haiku, 기록만, 박스 없음)로 값을 매겼다. (1) shared expert 측면 스트림: Bolt 3090 [유도] 0.20 ms/토큰(1.8 %, 대역 0.9–3.5 %), `Branch::fork/join`으로 그래프에서 합법, 열기 후보. Qwen3.8은 이미 호스트 다리 그늘이라 보류. (2) 다음 가중치 L2 프리페치: 6 MB L2에 5.7 MB, 창 2–4 µs에 프리페치 8.9 µs, 0.9 %로 자 아래라 드롭. (3) 층당 커널 수: 노드 하나가 0.0075 %라 노드 수를 세기 전까지 보류. 먼저 할 측정 하나는 Bolt 3090 d=512 한 스텝의 nsys `cuda_gpu_kern_sum`과 노드 수다. 커널 합 예측은 9.5–11.0 ms이고 스텝은 11.3 ms다(`bolt-rel-tg-3090.card`). 바이트 3.0 GB [유도]가 설명하는 것은 3.9–4.3 ms뿐이라, 설명되지 않은 3–7 ms가 셋 중 어느 것보다 크다. 교훈인 "동기화 대기 앞으로 옮겨진 읽기"는 last-block 티켓 9쌍 모두 fence → `fetch_add(AcqRel)` → `sync_threads` 순서였다. `gpu-deepseek41/src/hc.rs` `column_sum`만 일반 load라 SASS 확인 한 번이 남는다.
- **vLLM Humming `bb9f595d`(블로그 2026-10-21, 양자화 GEMM 커널; 조사 라운드 `humming`, Sonnet, 보고 `orca/briefs/w2300/night/humming/report.md`) — sm_86에서 도는 기법은 모두 이미 있다.** W4A8 int8 `mma.sync`는 우리 `gemm_*`(`gpu/src/gemm/grouped.rs`, `m16n8k32` s8, 6비트 스케일을 i32에서 접음)와 같고 스케일은 우리가 더 촘촘하다(Humming의 정수 스케일 경로는 토큰당 하나). NVFP4/MXFP4도 이미 int8로 계산한다(`mxfp4.rs`, `gemm32.rs`). 블로그의 V4.1 +43 %는 H20 효과다: ridge M* [유도, 피크] H20 17.8 / A6000 101 / 3090 76 토큰/전문가라 우리 디코드와 카드 타일은 ridge 한참 아래다.
- **같은 출처 — 남는 자리는 V4.1 카드 프롬프트 경로(아직 dp4a) 하나 = 기존 B4.** [모형, A6000, 09-26..29 상수] prose pp512 +19.9…+26.2 %, pp4096 +18.7…+24.2 %, lcg pp512 +13.3…+17.1 %, 디코드 0. 첫 단계는 네 Q3_K 프로젝션의 t_IMMA @ m=512 탐침(기대 2.7 ms, 띠 1.95–4), 6 ms 이상이면 중단. B4는 09-26 결정대로 on 팔 밴드 + PIN.
- **같은 출처 — 기각:** E8M0를 int8 가중치에 융합(K-quant 파일에 없음, 전문가당 3옥타브 밖은 손실, UE4M3 불가), M별 설정 표·작은 M 다단 `cp.async`(3–4단은 1 블록/SM, 디코드 상한 Qwen3 ≤ 10.7 %·V4.1 ≤ 2.7 %, 기대 ~0), 하이브리드 stream-K(꼬리 ≤ 2.4 %/8.6 %이고 f32 순서를 바꾼다; 순서 보존 대안은 gemmpipe c3), 형상별 NVRTC JIT(AOT라 해당 없음), cubin 패치 LDSM s4→s8(≤ 0.8 % issue).
- **같은 출처 — 곁가지(보고만, 크기 S):** `gpu/src/site.rs:844` NVFP4 dense 사이트가 gemv뿐(`gemm_nvfp4p`는 있음); dense o-proj P=512가 128 블록(상주의 0.78 웨이브) — 격자가 작을 때 BM=64면 비트 동일, 상한 pp512 ≤ 1.8 % [유도].

**DeepSeek DeepInfer `774ce244b` + deepseek-recipe `935817c66`** (조사 라운드 `deepinfer`, 2026-10-21; 보고 원문 리드 세션
`orca/briefs/w2300/night/deepinfer` 사본, 서브모듈 6개(tile_kernels·DeepSelect·FlashMLA·DeepGEMM 등)는 빈 채라 그 수학은 미확인):
- **디코드 레버: 없음.** SM100·와이드 EP 전제. 배치 1에서 우리 벽은 카드 13.5 ms + 호스트 레그 13–15 ms의 합이고, 커널 융합은
  P3–P5가 추적하는 런치 몫(≤ 0.3 ms)에만, 제로오버헤드 스케줄은 스텝 사이 유휴 천장(1.5–2.3 %)에만 닿는다[유도].
- **제어 토큰 주입: 채택, 라운드 `ctlsafe`(2026-10-21).** 렌더한 프롬프트 전체를 `parse_special`로 토큰화하므로, 사용자·도구
  내용 속 특수 토큰 문자열이 진짜 턴 경계와 DSML이 된다(`serve/api.rs:2698`). recipe는 렌더 때 특수 토큰 구간을 기록한다.
- **V4.1 DSML 방언: 우리 파일에는 해당 없음.** recipe의 V4.1 렌더는 `" calls"`/`" invoke"`처럼 공백이 붙지만, 우리 1017 GGUF의
  템플릿은 `tool_calls`/`invoke`/`parameter`를 쓴다(박스 헤더 grep, 2026-10-21). 템플릿이 바뀌면 `dsml.rs` 상수를 표로.
- **decoder SWA bounded replay: 품질 한 항부터.** 소비자 층의 정확한 삼각형 대신 20·min(P, 140)을 다시 돈다. 예측 pp512 ×1.36
  [1.30, 1.47], pp4096 ×1.24 [1.16, 1.26][유도]. 근사라 디코드 상태 비트가 움직인다. 교사 강제 KL·top-1 한 항을 박스에서
  잰 뒤 레버로 착륙한다(성능 우선 규약에 따라 통과 시 기본값 후보).
- **구조화 출력: 설계 참고.** 검증 행마다 matcher accept/rollback, 엔진 스레드 밖 컴파일, 트리거 토큰, 스키마를 시스템
  프롬프트에도. 비용은 스텝의 0.1 % 미만[유도]. 0.2.3 1순위 항목(`api.rs:1546` 거절)과 묶는다.
- **V4.1 DSpark 샘플 요청 경로: 한 항 측정 후.** 손익분기 수락 0.65, 예측 ×1.04–1.12[가정]. 창마다 (p_T(draft id), 1 − TV)
  결합 분포를 박스에서 잰다.
- **confidence head·요청 간 가변 검증·FP4 KV·후보-희소 채점·디바이스 융합 샘플러·배치 불변 모드: 기각 또는 보류.** 각 항이
  잡음(±1.0 %) 안이거나 배치 1에서 쓸 수 없다(완전 오라클 head 상한 +4.5 %, FP4 인덱스 키 128K에서 −1.0 %).
- **Mac 포트 조사에서 본 기존 커널(#593, 2026-10-22).** M2.2c 설계·리뷰 라운드의 범위 밖 목록을 훑었다. 작은 것 중 고칠 것은
  없었다(qdot의 import 셋은 쓰이고, `rope_neox`의 f64 합은 ik 순서를 맞춘 것이며, macOS SDK `sys/mman.h`에는
  `MADV_POPULATE_READ`가 없어 `host_lock.rs`의 한 바이트씩 읽기가 맞다. CUDA head가 argmax 때도 쓰는 1 MB logits는 스텝 바이트의
  ~0.05 %[유도], qwen3moe 라우터는 warp top-k라 Metal의 한 스레드 꼬리(F4)가 없다). 남은 둘:
  - **qwen35moe gated-delta state f16: 한 항 측정 후.** state는 층당 2 MiB 읽기 + 2 MiB 쓰기 × 30 = 125.8 MB/스텝이다. f16이면
    절반이고, 읽기·쓰기 효율 0.5에서 3090 기준 ~0.13 ms/스텝[유도]다(M4 Pro rwstream f 0.52–0.56 [측정]). 잴 항은 CUDA delta
    kernel의 달성 대역(ncu 한 번)이다. ≥ 0.8이면 이득이 ~0.08 ms로 줄어든다. ggml과 state 형식이 달라지는 정밀도 거래라 아래
    referee가 먼저이고, Metal S16과 한 결정으로 묶는다.
  - **qwen35moe chain referee(`exact_ref`): 열 것(L).** `crates/gpu-gates/src/bin/exact_ref.rs`는 deepseek2 전용이라 delta
    state·router 정밀도 레버를 σ로 판정할 `--act ours` 시뮬레이션이 qwen35moe에 없다. 위 f16 state와 Metal S16의 선행 조건이다.
  - CUDA의 장치 내 id 연쇄(run-ahead)는 위「제로오버헤드 스케줄」의 스텝 사이 유휴 천장(1.5–2.3 %)과 같은 항이라 따로 올리지
    않는다.
- **Mac 포트 라운드들이 남긴 것(#593, 2026-10-23).** M2.3·FIX2·PR #666 리뷰에서 범위 밖으로 적어 둔 것 가운데 바로 하지 않은 것.
  속도 아이디어는 모두 값을 먼저 매긴 뒤 만든다.
  - **Metal head 에필로그: 값 매긴 뒤.** 15,520개 threadgroup마다 thread 0이 logits 16개를 device 범위 장벽 둘 뒤에서 훑는다.
    M1 Pro에서 head 단독 4.6–4.9 ms, 바이트 몫 3.0–3.4 ms[측정]. 16행 키의 SIMD 축약으로 장벽 하나. 장벽 항을 먼저 잰다.
  - **Metal 라우터 `route_last`: 값 매긴 뒤(작을 듯).** 선택 라운드마다 threadgroup 장벽 둘, 이중 버퍼 stage면 하나.
    꼬리가 바이트 몫 위로 21–25 µs[측정, M1 Pro].
  - **Metal 라우터가 x̂를 한 번만 쓰기(M).** 라우터와 gate-up이 각각 잔차를 정규화하며 읽는다. 한 번 써 두면 짝이 다시
    정규화하지 않는다.
  - **토큰 경계 MTLFence 대 device 전용 MTLEvent(S).** objc2-metal `MTLFence` feature가 필요하고, 경계 항을 한 번 잰다.
  - **CUDA `FaultWord::read`가 스트림 전체를 sync(M).** `crates/gpu/src/device.rs:503-507`. CUDA run-ahead도 같은 벽에
    걸린다. 슬롯을 event 뒤에 읽는다.
  - **통합 메모리에서 `row_prefetch` 짝(설계 라운드).** `crates/gpu/src/lib.rs:2171`의 Metal 대응은 커널 변형이다.
  - **품질·도구:** `crates/device/src/fault.rs`의 병렬 표 셋을 `fault_sites!` 매크로 하나로(M); `record/lib.rs`(1548줄)와
    `gpu-gates/src/record.rs`(5128줄) 분할, R15(M–L); objc2-metal 0.3.2가 MTLDevice·MTLCommandQueue·MTLLibrary·
    MTLComputePipelineState에 Send+Sync를 선언하니 남은 `ThreadSafe` impl을 걷어 unsafe 핀을 내린다(M); `orphan-tests`가
    `lab-*` 레시피를 박스 cfg로 평가해 macOS 전용 lib 테스트를 등록할 수 없다(M); `--mutants-all`을 둘씩 돌려 51개 벽을
    반으로(S); `metal_matvec_time`이 어느 레시피에도 없다(S); 리뷰 봇의 증분 diff(PREV...HEAD)는 아직 API에 묻고 큰 interdiff에서
    406이 난다(S).
  - **CI t0에 clippy가 없다(S, 결정 필요).** contrib-check t0는 rustfmt만 설치한다. 기여 PR 셋이 clippy 오류를 안고 main에
    들어왔고 리드가 고쳤다(#665 MXFP8, unsafe append, BF16 f32tile). t0에 x86_64-linux clippy 교차 검사(링커 없음)를 넣거나 병합
    체크리스트에 `just remote-static`을 적는다.
  - **M4 Pro 디코드 프로파일과 레버 목록(PROF1, 2026-10-23).** 실파일 Q4_K_M, 위치 68–99, 그룹마다 따로 잰 GPU 시간
    합 12.93 ms 대 실제 스텝 12.70 ms(디스패치 비용은 작다)[측정, 개발 루프]. 240 GB/s 바닥은 8.9 ms(약 112 tok/s)[유도].
    구멍 큰 순서: attn_flash 1.10 ms(2.2 GB/s, 지연 묶임, key 100개에서 threadgroup 4개, lane 0 혼자 하는 append),
    router 0.85 ms(99.5 GB/s, SIMD group마다 입력 8 KB를 다시 읽고 노름), delta_out 1.00 ms(143 GB/s, 같은 모양 attn_out
    185 GB/s), mat-vec 묶음 약 1.9 ms(75–83 %). flash·router·delta_out만 메우면 약 10.7 ms ≈ 93 tok/s[유도].
    K1FLASH·K2ROUTE 라운드(GLM)가 받았다. 다음: Q4_K/Q6_K 행 코어에 MLX 레버(SIMD group당 4행, 512값 블록, m>1 wide,
    expert gather) — K2 착지 뒤(같은 파일). 표: `~/.cache/bloomery/mac-port/m4bench/prof1-m4pro.md`.
  - **PR #726 리뷰가 남긴 것(2026-10-23).** (D) Metal prompt가 id마다 host가 먹이는 한 스텝이다. M4 Pro turn 1 546 id에
    9.67 s, id당 약 17.7 ms[측정, 부하 4.3–5.1]. 묶은 prompt pass는 expert 가중치를 chunk당 한 번 읽는다(L, 다음 Metal 라운드).
    (E) checkpoint take가 73,728,000바이트 host `Vec`을 만들고 두 번 복사한다(shared pages→Vec→slot), cut은 같은 크기를
    0으로 채운다. shared pages끼리 바로 복사하면 take마다 할당 하나·복사 하나가 준다(S–M, unsafe 핀은 그대로 둘 방법을 먼저).
  - **M4 Pro MLX 4bit 비교(2026-10-24 11:10 KST, 개발 루프 증거: Mac에 타이밍 runner 없음).** mlx-community
    Qwen3.6-35B-A3B 4bit 폴더를 `prepare`로 split(19,522,095,840 B)으로 바꿔 `generate_metal`(f2b73ba65, md5 86d8f57c)로
    연다. greedy 40토큰이 mlx-lm 0.32.2와 글자까지 같다. 4라운드 교차 sitting(arm 순서 회전, AC 전원, 부하 2.6–4.9,
    `runs/a4-20261024T111032`), decode tok/s 평균±SD: ours-mlx ~~102.40±0.65~~ 101.60±0.64 · ours-q4k ~~87.12±0.67~~ 86.44±0.66 (정정 10-24: `decode_tok_s`가 prompt의 첫 토큰을 127 pass로 나눴다, avlp12 지적, #768) · mlx-lm(-p 16)
    93.08±0.40 · mlx-lm(-p 512) 91.95±0.41 · llama.cpp b11827 tg128 67.12±0.33. ours-mlx는 같은 깊이의 mlx-lm보다
    ~~+10.0 %~~ +9.2 %(95 % 구간 ±1.0 %), llama.cpp의 ~~1.53배~~ 1.51배. 예측(+8 %, ours-q4k 대비)이 +17.5 %로 빗나간 항: profile 32토큰
    (ours-mlx 1.896 GB·9.32 ms/토큰, ours-q4k 2.138 GB·11.52 ms)에서 (1) 바이트가 파일 크기 비보다 더 준다(−11.3 %, head
    Q6_K 418 MB→A4 287 MB, Q6_K down 262→214 MB); (2) 같은 바이트에서 A4 커널이 빠르다: gate_up 426 MB가 A4 223.8 GB/s,
    Q4_K 191.8 GB/s. **레버(H):** Q4_K pair·delta_p1·head가 같은 바이트의 A4보다 14–17 % 느리다. Q4_K의 6-bit scale
    풀기가 원인 후보다(K-quant 경로 전체 decode에 걸림, M). 측정 전 디코드 명령 수와 레지스터부터 비교한다.
  - **PR #757(MLX A4) 머지가 남긴 것(2026-10-24).** (F) 행 바이트 공식 `cols / values_per_block() * block_bytes()`가
    Metal 쪽 약 10곳에 반복된다(`shared/oracle.rs`, gate `fixture.rs`·`clauses_experts::row_bytes`, `metal_matvec_time`).
    `Quant::row_bytes(cols)` 한 owner로 모은다(S, 동작 불변). (G) `crates/chain/src/site.rs`에 `tools/gate-paths.tsv` 행이
    없어서 host만 바뀐 변경도 `just narrow`가 전체 목록(약 190개)으로 남는다. 이 파일을 읽는 게이트를 행으로 적으면
    다음 site 변경의 배치가 준다(S, recipes.py check로 확인).
  - **K3MV·QGEN·K1B 결과(2026-10-23, GLM 라운드).** K3MV(SIMD group당 4행, 9788dc79e): M1 Pro 프로브 +5–46 %, M4 Pro
    프로파일 GPU 13.56 → 11.79 ms/토큰(−13 %), 실제 decode A/B 79.2 → 80.0 tok/s는 부하 5–10에서 잡음 안[측정, 개발 루프].
    행 수(4 대 8)·sg는 조용한 저녁 창의 M4 Pro sweep로 정한다(오늘 sweep은 부하로 판정 불가). QGEN(d7f410146): 양자화별 디코드
    한 소유자(`quant.metal`), 본문 넷 템플릿, 57쌍 비트 동일 — A4가 본문 복사 없이 붙는다. K1B(어텐션, 미착지, `mac-k1b`
    14903f99d WIP): 정확성 green이나 100/4096 keys 동률, 512/1024 +50 % 회귀[측정, M1 Pro]. 남긴 사실: 의존 셔플 150–230 ns,
    분기 안 조건부 raise(원자)가 미발화에도 에필로그 ~13 µs, 거의 빈 dispatch 골격 80–95 µs(M1 Pro, threadgroup 2개). 다음
    어텐션 라운드의 레버: raise를 루프 밖 한 번으로(M, pair/fold도 같은 패턴), norm 나비 20셔플 단축(M), MLX 2-pass로 점수 교환
    셔플 사슬 끊기(L) — 어려운 라운드라 opus.
  - **M4 Pro 첫 실파일 실행(R5)에서 남은 것.** open 60–74 s(약 300 MB/s 복사, mmap/`newBufferWithBytesNoCopy`로 0에
    가깝게, M), 프롬프트는 호스트가 먹이는 한 토큰씩이라 약 2 tok/s(배치 프리필 R6, L), 첫 프롬프트 스텝 약 480 ms(원인 미상,
    값 매기기 S).
  - **main(78c3680d3)의 픽스처 계층 red 7개 이상(2026-10-23, 확인).** origin/main 워크트리에서 따로 돌린 7개가 모두 red:
    gate-fixture-budget, gate-gpu-mxfp8(`resident_sel_f32: blk.4.ssm_f_b.mxfp8.weight is not a q8_0, fp8_b128 or nvfp4
    stack`), gate-gpu-glm5next-e2e·tp("stale recorded fixture budget": 계획이 층마다 [202, 202, 202]개를 잡아 기록된 절반 144와
    다름), gate-ds41-load(check v의 drop 회수), gate-gpu-qwen38-serve(`unset_place_is_the_rule`·`slots_default_xstream_line`
    FAIL), gate-gpu-solar2-twocard(main rc 66, PR #666 트리에서는 같은 stale budget). PR #666 배치의 red 17개는 이 계열과
    알려진 iq3s6이다. 기록된 픽스처 예산이 main의 NVFP4·HC 착지 뒤 계획과 어긋난 것으로 보인다(int039 트랙의 "planned budget"
    작업과 겹치는지 확인). 로그: `~/.cache/bloomery/batches/bloomery-mainchk/`.
  - **`gate-serve` 흔들림: `slots::hw_drafted_passes_interleave_across_slots`(S).** PR #666 픽스처 배치(2026-10-23,
    레인 A, 다른 게이트와 동시)에서 "stream 1 ended before stream 0 began"으로 red, 같은 트리 단독 재실행 3/3 green. 트레인은
    `crates/serve`를 건드리지 않는다. 두 스트림의 도착 겹침을 벽시계 순서로 판정하므로 부하에서 갈린다. 겹침을 엔진 쪽 패스
    순서(이미 같은 테스트가 보는 `passes`)로만 판정하거나 첫 청크 전에 둘째 요청이 들어왔음을 보장한다.
  - **GLM 라운드 보고의 품질 항목(S).** R1TARGET의 ahead 거부 가드 중복; `Out::Logits` 동률 규칙이
    `crates/runtime/src/lib.rs:73-80` 문서에 없다; `chain.rs`·`target.rs`의 greedy 도우미 중복(공통 소유자 하나로).
  - **배치 프리필(PR #773, 2026-10-24) 뒤에 남은 것.** M4 Pro 실파일 prompt 760–855 tok/s, mlx-lm pp512 943·pp4096 1038의
    약 0.82배[측정, 개발 루프, 부하 2.3–5.9]. 연산 천장 약 1300 tok/s[유도: 토큰당 약 2.4 GMAC, 약 6.5 TFLOPS]의 약 66 %.
    (a) routed expert 타일 채움: 전문가 GEMM이 dense 3.2 TF 대비 약 1.1 TF(M1 Pro, L). (b) pass의 op마다 command buffer
    하나(약 200개/pass, `session.rs` `PassOps::one`): 같은 barrier로 pass당 한 buffer, `pass_profile`만 분할(M, 리뷰 봇 G).
    (c) open 43–46 s(19.5 GB, page fault 1.19M major, `arena.rs` `Loader::quant`의 mmap 복사): 청크 `pread`·`madvise`(M).
    (d) residency set 바이트를 `recommendedMaxWorkingSetSize`와 대조해 넘으면 이름으로 거부(S). (e) mark마다 73.7 MB state를
    두 번 복사(`snapshot_stores` → `Checkpoints::take`, S). (f) GPU 클럭이 100 ms 넘게 쉬면 떨어져 첫 스텝 gpu 10 → 22–30 ms;
    residency로는 안 고쳐진다(서버 첫 스텝 약 15 ms, 값 매긴 뒤). 원인 기록: residency 없이는 드라이버가 첫 바인딩에
    배선(첫 prompt 약 2.3 s)하고 오래 안 쓰인 buffer의 배선을 풀어 긴 pass 뒤 첫 decode 스텝이 최대 1.6 s였다.
    (g) 실패 경로 회귀 게이트(S–M, 리뷰 봇): rows arena 할당이 중간에 실패해도 residency set이 그대로인지, prefill pipeline
    빌드가 거부되면 state가 그대로인지 — 실패 주입 훅이 있어야 한다.
    **진행(2026-10-25):** (a)는 PR #777로 닫았다 — routed 64-row 타일, K 루프를 run의 fragment 수로 타일마다 한 번 고름(가설
    "weight 쪽 병목"은 틀렸다: 루프 안 `if (live)` 검사가 건너뛰는 MMA보다 비쌌다). M4 Pro 873 ids 764 → 914, 7985 ids 856 →
    990 tok/s[측정, 교대 2회, 부하 3.0–5.1]; experts class U=512 412 → 240 ms, U=2048 1095 → 771 ms. (b)·(e)는 mac-passfix
    브랜치(PF): pass 한 buffer + checkpoint/cut 복사 1회로 checkpoint 24.7 → 1.3 ms, chat turn 2 −41 %. 한 buffer는 느린
    칩에서 GPU timeout 위험이라 layer당 buffer로 다시 자르는 중(PF2).
    (h) 작은 pass(m ≤ 64)의 dense GEMM 64-row 타일 padding 약 29 ms/pass(M4, m=9·16·64 gemm class 31.9–33.6 ms vs byte
    floor 2.6 ms): small-m 타일(M). (i) 8 ids 이하 조각은 step으로 id당 약 10 ms(`target.rs:107`, S). (j) 프로세스 첫 call
    +85–101 ms(rows arena 465 MB host zero, residency, pipeline; `rows.rs:42`, S–M). (k) 메시지 시작점마다 call을 끊지
    말고 pass 하나에 `StateOut::after_rows = marks`로 snapshot: 26 ids 예 약 −93 ms[유도]; runtime `prompt.rs`와 CUDA를
    건드린다(M–L, 공통 소유). (l) `crates/device/src/pages.rs:111,125` copy가 원소마다 atomic이라 vectorize 안 됨(S).
    (m) M5 Ultra 확장성: 기여자 측정에서 M3 → M5 우리 1.25–1.29×, llama.cpp 2.0–2.1×, mlx-lm 2.2–3.1×(pp4096 M5 Ultra
    3579 vs mlx 10158). M5 GPU의 neural accelerator(Metal 4 tensor op `matmul2d`)를 우리 GEMM이 안 탄다 — mac-nax 라운드(NA).
    (n) main `tools/bloomery/reach_cache.py`(2d82c751c)가 Python 3.14에서 `marshal.dumps(code, 2)` ValueError로
    `just check-recipes` self-test 빨강(slice 상수는 marshal 5 이상): Mac 정적 계층 막힘(S, 작성 세션 소관).
    **진행(2026-10-25 새벽):** (b)·(e)는 PR #779(layer당 buffer, 복사 1회)로 닫았다. (k)는 PR #792(MK):
    `Engine::prefill_marked`로 mark를 call 하나에 넘기고, delta 커널(`gdn_rows_snap`·`gdn_ring_snap`)이 pass 안 mark 행의
    state를 복사본에 남긴다. M4 Pro chat turn 2 prompt_ms 187–191 → 113–114 ms[측정, 교대 2회]; mark 없는 경로는 같음
    (p4k 1000.3 vs 997.5 tok/s, 25행 pass wall 79.8 ms 양쪽). (m)은 mac-nax(NA): M5 판정(MLX `is_nax_available` 규칙)이
    tensor-op GEMM 라이브러리(language 4.0)를 고른다; M4에서는 dense ±0.5 %, routed +10–27 % 느림(선택 안 됨), M5 예측
    2048행 pass 약 572 → 255 ms[유도] — 기여자 측정 대기.
    (o) seqstate point 예산(`crates/runtime/src/seqstate.rs:141`)이 `every` 격자와 끝만 세고 message mark는 안 센다:
    ctx ≤ every면 2칸이라 mark 2개짜리 call이 첫 mark를 밀어낸다(MK 전에도 같은 예산, 회귀 아님; 공통 소유, M).
    (p) mark 복사 버퍼 142 MB를 첫 marked pass에서 연다 → turn 1에 1회 약 24–60 ms[유도]; (j)와 함께 open·warm-up으로(S).
    (q) point를 settle 뒤 host memcpy로 뜬다(개당 약 1.3 ms, 직렬): pass 끝 blit으로 GPU 뒤에 숨기기(M).
    (r) CUDA 엔진도 `prefill_marked`로 mark를 call 하나에 유지 가능(`gpu-gates/src/bind.rs:3026`, call당 pass floor 절약, L).
    (s) e2e `q_mark_cut`과 `q_free`가 1024-id stepped run을 각자 돈다: reference 공유로 gate wall 절약(S).
    (t) NA tensor 라이브러리를 open마다 source에서 runtime compile(`library.rs`): 4.0 metallib을 build에서(S).
    (u) NA tensor GEMM이 K step마다 activation을 cast·staging(`gemm_tensor.metal:147`): GEMM당 한 번 f16으로 cast해 두고
    device에서 바로 읽기 — M5에서 다음 항(M). (v) kernels 게이트 `headnorm_rows`가 linear_gate fault를 올린 채 끝나 다음
    clause 결과가 순서에 의존(`clauses_route.rs:1294`, S). (w) routed probe가 A4 f16만 잰다 — Q4_K GGUF expert 미측정(S).

**cold split 의 후속 (lead + the user, 2026-11-05; 로그 11-05 「coldsplit」 절: Spark 에 각 레이어의 가장 차가운 전문가를 주면 룸 128G 에서 decode 35 → 49, pp 107 → 211, 1 라운드씩)** — 비용 모델은 스텝 = 17 ms(카드 앞단) + 40 × a + 노드 슬롯 × 0.09 ms, a ≈ 40–50 µs [유도]; 숫자는 전부 유도이고 각 항은 라우터 세트 재생(`coldsplit.py`, 리드 캐시)으로 먼저 닫는다:
- **(a) 같은 랭크를 NVMe 꼬리에 (Spark 없는 사람용): 다음, 먼저.** 128 GB 단독 arm 은 `room.rs` `expert_nvme_tier` 가 `l.ids[..n]` 로 id 순 꼬리 94 GB 를 넘긴다. 가장 차가운 전문가를 넘기면 토큰당 NVMe 를 때리는 슬롯이 줄어 0.26 ms/GB 의 선형 항이 슬롯 항으로 바뀐다. 예측은 재생이 낸다(토큰당 NVMe 슬롯, id 꼬리 대 coldest); 코드는 작다(라운드 coldsplit 의 스펙 밖 후보). 19.5 tok/s 단독 행이 움직이면 "128 GB 단독" 헤드라인도 바뀐다.
- **(b) skip 레버: 노드 pick 이 없는 레이어는 왕복 생략: 다음(작음).** cold split 에서 노드 슬롯 토큰당 ~19 면 38 레이어 중 절반 넘게 빈 레이어: a × ~24 ≈ 1.2 ms, 19.9 ms 의 ~6 % [유도]. 빈 레이어 수는 재생의 `node-free layers` 열.
- **(c) 노드 다리를 카드 앞단 아래로 (비동기): 다음 사이팅.** 노드 항(왕복 40 회 + 슬롯)은 직렬 약 3–4 ms; 카드 앞단 17 ms 아래 숨기면 스텝 17–18 ms ≈ 55–58 tok/s [유도]. 디스패치 경로라 같은 리스 A/B 와 카드가 필요; 호스트 다리의 노출분(호스트 슬롯 46 × 0.14 = 6.4 ms, 앞단 아래)이 한계를 정한다.
- **(d) 세 집 적응 residency (Spark 도 residency 의 집): 견고성, 뒤.** 랭크 파일은 정적이고 이번 측정은 prose 가 학습에 섞였다(교차 코퍼스 예측 40–45). 어떤 입력이든 같은 코퍼스 행(~48)에 닿으려면 `swap.rs` 의 "티어 항목은 희생도 승격도 안 된다" 를 풀어야 한다. 헤드라인보다 입력 분포 견고성의 일.
- **(e) 릴리즈에 모델별 기본 랭크 파일: 포장.** 라우터 세트에서 `router-rank.py` 로 만든 파일을 모델 프로필이 기본으로 읽으면 사용자는 플래그 없이 이득을 받는다. 파일의 출처(세트, 위치 수)는 헤더에 있다.
- **(f) 열린 소견 둘 (lead, 2026-11-05, 릴리즈 패스 전 닫는다).** ① **serve 경로가 generate 보다 ~20 % 느리다**: 같은 cold-split 플랜(랭크·residency mid-p17-s1 이 serve 의 plan 줄에 확인됨)에서 toktape chat 요청 6건이 37–41 tok/s, generate 는 48.9. 원인 미상 — 후보는 serve 의 샘플링·스트리밍 턴당 비용, 요청 사이 residency 의 되돌림, 노드 다리의 스트림 순서; 사용자 패스에서 같은 리스로 generate 와 serve 를 번갈아 재고 첫 질문은 `BLOOMERY_STEP_STATS=1` 의 스텝 ms 가 같은지(같으면 토큰 밖의 비용). ② **Spark tier_server 의 첫 open 이 OOM**: 새로 뜬 tier_server 의 첫 노드 open 이 `cuDevicePrimaryCtxRetain: DriverError(2, "out of memory")`(dmesg NVRM `kgrctxAllocMainCtxBuffer` NV_ERR_NO_MEMORY)로 죽고 두 번째 open 은 성공 — RSS 가 아니라 드라이버 컨텍스트 쪽(580 드라이버; 메모리 11-05 「Spark node facts」의 atomic-reduction 거부와 같은 드라이버). 기록 스크립트는 자동 재시도 1회로 넘겼다; 릴리즈의 노드 경로는 tier_server 가 컨텍스트를 미리 잡고(서버 기동 시 open 한 번) 유지하는지 확인하고, 아니면 start 경로가 첫 open 실패를 이름 붙여 재시도한다.
- **(g) 번역층 + 영어·코드 보정 전문가 가지치기 (the user 의 질문, 2026-11-05; 보류 — 릴리즈 뒤에도 우선순위 아님).** 조사 보고 `research/expert-pruning-translation-pivot-2026-11-05.md` (Sonnet 라운드 prunelit, 31 출처, 리드가 REAP 의 SWE-Bench 행을 재확인). 요지: REAP(K2 384/8, 재학습 없음)은 코드·SWE 는 25/50 % 제거에서 ±0.03 안이지만 MMLU .872 → .809/.636, 다중 턴 tool call 은 반토막; 빈도만 쓰면 25 % 에서 코드가 무너짐. 큰 모델·고자원 언어에선 직접 추론이 번역 피벗을 이김(PaLM2-L 108개 중 94개; 한국어는 번역이 이기는 쪽이 아님). K3 는 전문가가 파라미터의 97.9 % 라 25/50 % 제거 = 594 GB 기준 약 120–290 GB [유도]. 결정 실험은 K3 에서 영어+코드 REAP 점수로 25 % 를 라우터 마스킹하고 MMLU 부분집합·코드 세트 점수(예측 코드 ±2, MMLU −3~−10; −3 안이면 진행, −10 넘으면 접기). V4.1 의 꼬리 KLD 재생(라운드 prunetest)은 결과가 오면 이 줄에 붙인다. 사용자 판정(22:40): "중요하지 않다, 결과만 남겨라".
  **prunetest 결과(2026-11-06 새벽, Sonnet 라운드; bloomery 브랜치 prunetest 19ba4d746 의 `just lab-prune-ds41`, A6000, V4.1-Flash
  Q3_K_M, `--place a`, 각 코퍼스 앞 2048 ids, 순위는 prose+code chunk 1..11 에서 학습; 전어휘 KLD f64, 가지치기 vs 원본) [측정]:**

  | 코퍼스 | 컷 % (층당 384 중) | KLD 평균 ± SE | p50 | p99 | argmax 일치 % | ΔNLL |
  |---|---|---|---|---|---|---|
  | prose | 25 / 40 / 50 | 0.029 ± 0.005 / 0.066 ± 0.009 / 0.112 ± 0.011 | 0.002 / 0.005 / 0.010 | 0.47 / 0.98 / 1.87 | 95.8 / 93.6 / 90.7 | +0.011 / +0.036 / +0.062 |
  | code | 25 / 40 / 50 | 0.012 ± 0.004 / 0.018 ± 0.004 / 0.027 ± 0.005 | 3e-5 / 5e-5 / 7e-5 | 0.15 / 0.23 / 0.41 | 98.9 / 98.9 / 98.6 | −0.005 / −0.003 / +0.007 |
  | 한국어(동백꽃) | 25 / 40 / 50 | 1.60 ± 0.04 / 2.63 ± 0.05 / 3.35 ± 0.05 | 1.00 / 2.14 / 2.94 | 7.7 / 9.5 / 10.1 | 51.9 / 35.8 / 26.8 | +1.15 / +2.09 / +2.75 |

  A/A 는 세 코퍼스 모두 KL 정확히 0. 잘리는 expert 바이트 60 / 97 / 121 GiB (전체 241 GiB). 리플레이(하위 X % 전문가의 슬롯
  비율, held-out 절반)는 순서(code < prose < threads < 한국어)는 맞혔고 크기는 틀렸다(prose 50/25 비 예측 [5.2, 27], 실측 3.84;
  틀린 항 = 채점 구간: 리플레이는 뒤 절반, 랩은 앞 2048). 판정: 영어·코드 꼬리 25 % 컷은 PPL +1 % 안이지만 같은 컷에서 한국어는
  PPL +217 %, top-1 52 % 로 무너진다 — prose+code 순위의 꼬리가 곧 한국어가 쓰는 전문가라 번역 피벗 안은 이 순위로는 성립하지
  않는다. 한국어 트레이스를 넣은 순위는 미시험. 엔진 레버 없음, 보류 유지.

**ggml v1.0.0** (the user 링크, 2026-11-15; 릴리스 노트와 llama.cpp PR 열 개의 본문을 읽고 우리 코드와 대조, 박스 없음). ik 트리를 링크하는 우리 하네스(`tools/ref/build-qdot-ref.sh`)는 삭제된 API(`DIAG_MASK`, deprecated 함수)를 쓰지 않아 API 정리는 영향 없음 — 공개 비교 엔진(llama.cpp) 빌드만 다음 핀에서 따라간다.
- **few-row MMQ, 2–24 열 int8 MMA (llama/31533): 다음, 측정 한 항 먼저.** 가중치를 한 번 읽고 한 번 풀어 int8 MMA 조각으로 모든 열을 텐서코어에서 곱한다. warp 별 K 슬라이스, cp.async 링, K 루프에 `__syncthreads` 없음, 끝에서 고정 순서 합(결정적). 저자 측 3090 Ti 8 열 패스 ×1.42(그쪽 MMVQ 대비 — 우리와 직접 비교 금지). 우리 `q8f32.rs` `blocks_gemv_mcol_staged`(4–8 열)는 열마다 m = 1 walk 의 dot 을 항 순서 그대로 반복한다(열 c 의 합이 m = 1 과 비트 동일이 계약). 그래서 열 수만큼 ALU 일이 는다. [유도] Q4_K, 3090: 936 GB/s 에서 dp4a 하나당 가중치 2 B, 8 열이면 ~3.7 T dp4a/s 필요, sm_86 피크 ~8.9 T/s(82 SM × 64/clk × 1.7 GHz)의 ~40 %, nibble·scale 명령 3–4 배를 얹으면 ALU 포화권 → 8 열 검증 패스는 대역폭이 아니라 명령 한계일 가능성. 잴 항 하나: 카드 위 밀집 모델 검증 경로(Qwen3.8 27B MTP, EXAONE MTP)에서 같은 행렬의 m = 8 staged 시간 ÷ m = 1 시간. ≥ 1.4 면 MMA 판의 상한은 (t8 − t1)/t8; ~1.0 이면 기각. 바꾸면 합 순서 변경 클래스(오차 모델 + `gate-gpu-e2e` 카운트 핀 + 시간 A/B 한 번)이고, verify 행 = decode 행 비트 동일을 핀하는 MTP 절은 다시 써야 한다. V4.1 DSpark 의 두 행 패스(스텝의 1.61 배)는 호스트 H 항(행당 13–15 ms)이 지배해 카드 GEMV 몫은 작다[유도].
  - **2026-11-16, measured term: read-once first, MMA after.** The 27B's verify did not take the MMA path's term: its dense
    FFN and head re-read the weights per column. q35ro (bloomery d3fab0eac) made them read once: c_v(2/4/8) 1.66/2.99/5.66
    -> 1.21/1.62/2.40 steps (A6000, depth 6). c_v(8) = 2.40 against an ideal ~1.0 is now the MMA lever's term; an ncu pass
    of `q4k_gemv_mcol` at m = 8 (issue vs DRAM share) comes before any MMA round.
- **MoE: 빈 stream-k 타일 건너뛰기 (32067): 이미 닫힘.** 그쪽 버그는 빈 전문가 타일이 `ids_dst` 를 한 칸 넘어 읽는 것. 우리 `q4k_sel.rs` `grouped_tiles` 는 전문가마다 ⌈run/8⌉ 타일이라 빈 전문가는 타일 0 개, 범위 밖 run 은 `FaultSite::ExpertId`. stream-k fixup 은 없다.
- **MoE: 바이어스 뒤 NaN 정화 (31005): 우리 규칙과 반대, 받지 않음.** 그쪽은 NaN 을 −FLT_MAX 로 바꿔 계속 간다. 우리 `gpu-deepseek41/src/router.rs` 는 점수·바이어스가 유한하지 않으면 `FaultSite::Router` 로 스텝을 거부한다(침묵 실패 금지). 동률은 큰 id(ds41)·작은 id(`gpu/src/router.rs`)로 고정.
- **radix Top-K 동률 결정화 (31084): 확인만(XS).** 그쪽 KLD 가 실행마다 0.0004–0.011 로 흔들린 원인. 우리 라우터는 동률 규칙이 명시돼 있다. DSA 인덱서 top-k(`gpu/src/indexer.rs`, ds41 `chain/attn.rs`)의 동률 규칙 한 줄 확인은 다음 인덱서 라운드에 붙인다.
- **MoE cache 가 미스 일부를 CPU 에서 계산 (30966): 비교만.** 우리 호스트 티어 + 적응 residency 가 이미 같은 일을 하고, 몫은 플래너가 유도한다. 그쪽 튜닝 스크립트의 기계 모델(업로드 GiB/s, CPU 전문가 GiB/s, 겹침 ms/GiB, 나머지 ms)은 우리 흐름 모델과 같은 꼴 — 가져올 항 없음.
- **FP8 KV 캐시 (28392), OCP FP8 (28413), NVFP4 gate/up+GLU 융합 (31296): 기각/이미 있음.** sm_86 은 FP8 연산이 없고, 저장 전용 e4m3 KV 는 우리 `q8_0` KV(17/16 B)와 바이트가 같아 이득 ≈ 0[유도]. E4M3 GEMV(`autotune.rs`)와 NVFP4(`gate_qwen4exp_nvfp4`)는 이미 있다. NVFP4 융합은 sm_120 기여자 메뉴감.
- **나머지: 해당 없음.** 스케줄러의 안 읽는 입력 업로드 생략(31419, 32100 — 우리는 범용 스케줄러 없음), CUDA 그래프 클러스터 차원 재인스턴스(31284 — sm_86 클러스터 없음), YaRN truncate=false(30206 — gpt-oss·PLaMo-3 용, 우리 패밀리 아님), CPU FA V f32 누적(29810 — 오라클은 ik), Vulkan/SYCL/OpenCL/WebGPU/Hexagon 항목.

**dangxingyu/megakernel** (사용자 링크, 2026-11-20; 블로그와 데이터 표만 읽음): 모델·GPU별로 디코드 한 스텝을 커널 하나로 합치고 경계 181개를 그리드 배리어로 바꿨다(Qwen3-8B BF16, H100, 배치 1: SGLang 6.09 → 5.13 ms, 무손실 12비트 가중치로 3.83 ms). 그쪽 분해에서 경계를 없앤 몫은 7.37 → 6.46 ms, 경계당 ~5 µs[유도] — 런치 비용이 아니라 다음 단계 가중치를 배리어 대기 중에 미리 읽는 겹침이다.
- **경계 → 그리드 배리어: 기각.** 우리 `c_barrier` 0.72 µs ≈ `c_node`(「모델」 표), fusion-report §4.1 `grid::sync` 2.4 µs. 5090 측정(아래)에서 경계당 빈틈이 0.18 µs라 바꿀 것이 없다.
- **12비트 무손실 형식: 해당 없음.** BF16 파일용이고 우리는 4비트 양자 파일을 돈다(그쪽도 4비트 MoE에서 이득이 작다고 적었다).
- **경계 너머 미리 읽기(PDL): 5090에서 한 번 잼, 카드 `pdl-gap-5090`.** Qwen3.8-27B Q4_K_M, depth 512, 카드 전부, `nsys-gpu-qwen35moe 512@model=…` 그래프 재생 둘: 커널 828개, 스텝 12.22 ms, 커널 합 12.07 ms, 빈틈 149 µs = **경계당 0.18 µs**(예측 0.5–1.5 → decide-below). 가중치 ~16.8 GB / 12.22 ms ≈ 1.37 TB/s, 1.79 TB/s의 77 %[유도]. 평균 5 µs 미만 커널 합 ~1.13 ms(9 %): `norm_quant` 1×1×1 그리드 128회 449 µs(3.7 %), `gdn_*` ~410 µs, `q3k_quantize_q8_1` 118 µs, `combine` 80 µs — 이 동안 HBM이 거의 논다. PDL 몫의 상한은 그 9 %이고, GB10에서는 행 프리페치 위에서 느렸다(bloomery `docs/research/sparkdec.md` §10). 처분: ① `norm_quant` 재그리드 또는 `o_resid` 꼬리로 접기(비트 그대로, S, 같은 임대 A/B) ② 그 뒤 5090 PDL 한 번(M, 타입 있는 PDL 런치 + nvlabs-ledger 42행). Nemotron Bolt는 `--seed-depth`가 Mamba 상태로 거부(프롬프트 꼴 필요, 판단에는 불필요).

**리드 세션이 읽은 것 (2026-11-23)**:
- **NVMe에 KV 캐시 풀(vLLM 블로그 2026-11-23 「Skip the DRAM Tier」, MoRI UMBP; Kimi-K3, MI355X 16장, AgentX 48–96 세션에서 같은 크기 DRAM 풀 대비 처리량 ±1 %, 70 세션에서 4.6 TB NVMe 풀이 1.0 TB DRAM 풀의 5.1×): 서버 prefix KV에만 해당, 값 매기기 먼저.** 근거는 셋이다. 처리량은 적중률을 따른다. 적중 한 번의 가치가 그 로드보다 크다. 로드(io_uring, O_DIRECT, 비동기 lookup)는 prefill 대기열 뒤에 숨는다. 토큰마다 읽는 우리 expert NVMe 티어에는 해당하지 않는다(숨을 대기열이 없다). 해당하는 자리는 `--parallel` 에이전트 세션의 prefix 재사용과 256k 문맥이다. 잴 항은 하나다: 요청당 KV 바이트 / NVMe 읽기 GB/s 대 그 prefix의 재계산 prefill 시간, 그리고 대기열이 없을 때 TTFT에 더해지는 몫(블로그: 128K prefix에 약 0.4 s). **결과(2026-11-24, nvkv 라운드, 종이 계산만, 잰 것 없음): 보류.** 상태를 저장하는 자리는 qwen38 seat 하나다(Inkling과 qwen3 seat은 스냅숏을 두지 않는다). 위치당 바이트[유도]: Flash-Next 25,344(f16)·13,824(q8_0), Qwen3.8-27B 65,536, Inkling 2 Mini 4,096 + 고정 266 MB. 128k Flash-Next f16 상태 4.22 GB는 모델 드라이브에서 0.62 s(QD 8)–0.93 s(한 스레드; 단일 스레드 O_DIRECT는 4.53 GB/s ± 10 %, `tools/ref/nvtier-read.sh`)에 읽히고, 재계산은 102.3 s다(149×). 그래서 적중률 하한은 없다. 그러나 대기열이 없는 한 사용자에게 NVMe는 RAM 티어보다 TTFT를 0.6–1.7 s 늘리고(`load`가 요청 경로에서 직렬), 층별 겹침도 128k 읽기를 Flash-Next에서 접미 ≥ ~630토큰 뒤에만 숨긴다. 용량은 128k f16 상태 기준 RAM 기본 8 GiB에 2개, `--cache-ram` 100 GiB에 25개, 모델 드라이브 여유 1,010 GB에 239개다. 32 GB 카드 한 장이 서빙하는 세션 수는 크기를 맞춘 `--cache-ram`이 다 덮는다. NVMe가 더 사는 것은 26–239번째 세션뿐이다. 다시 연다면 잴 항은 하나: 128k f16 복원 한 번, QD 8에서 0.69 s ± 10 % 예측, RAM의 `cache_ms`(예측 0.07–0.2 s) 대비.
- **Inkling 2 Mini DSpark draft를 서버에 붙이기(2단계): 지금은 손해, 원인은 검증 패스의 커널 하나.** ink2spec 라운드(2026-11-24, 종이 계산 + 개발용 nsys 한 번, 리스 없음): 8행 검증 한 번이 37.5 ms(스텝 6.5 ms)라 τ(7)을 넣으면 chat 0.35×, code 0.85×, prose 0.74×[유도]. 검증의 53 %(19.9 ms)가 `loop_control_down_rows`, 모듈마다 256스레드 블록 하나가 1.18 MB를 읽는 그리드(스텝 형태는 같은 바이트를 7.7 µs). 이전 설계(ink2dd §3.4)는 전문가 외 부분이 ×1.06–1.42로 넓어진다고 봤으나 잰 값은 ×8.7. 다음: ink2vrows 라운드(검증 행 형태를 스텝 수준으로), 예측 검증 20–22 ms → code 1.45–1.61×, prose 1.27–1.41×; 세 형태 모두 고치면 11–14 ms → code 2.2–2.7×.
- **증명된 커널(cuda-oxide `oxide-proofs-preview`, 2026-11 main; MIR을 Lean 4 정리로 옮겨 OOB·레이스·겹친 쓰기·분기 안 barrier를 증명하고, 증명된 bounds check는 PTX에서 지운다. B200 BF16 GEMM에서 검증본과 unchecked가 같은 TFLOP/s, 1회 측정): 탐침만, 핀 이동 라운드(`pinmove`)에서.** 우리 이득은 속도가 아니다(~700 GB/s 근처 커널에서 명령 수 항은 0). 이득은 `crates/gpu`의 unsafe 블록 3,548개 중 인덱싱을 SAFETY 주석 대신 증명으로 바꾸는 것과, 레이스·barrier 결함을 fault word보다 앞(빌드 시점)에서 막는 것이다. 미지수는 우리 커널의 shuffle·shared memory·포인터 오프셋이 preview의 MIR 부분집합에 드는지와 빌드 시간이다.
- **가변 루프 체크포인트(thinkingmachines `TML-d24-varloop-research`, 2026-11-20; Inkling 2 Mini와 텐서 1244개의 이름·모양·dtype이 같고 config는 `is_varloop: true` 한 줄만 다르다; 가운데 12층을 1–5패스로 학습, 후학습은 3패스; 카드의 SWE-bench Verified 1/2/3/4/5패스 = 56.3/76.5/78.7/79.3/79.6): 실험 목록, 사용자 지시(2026-11-23).** 우리 쪽 비용은 로더 한 줄과 패스 수 레버다: 로더는 지금 `is_varloop`를 이름으로 거부한다(`crates/model-hf/src/arch/inkling2.rs:170`). 패스 사이 테이블(`middle_cycle_cross_pass_*` 24행 = (3−1)×12)과 `attn_res.attn_queries` [3, 2304]는 3패스 기준이라 1–3패스는 그 안이고, 4–5패스의 행 규칙은 레퍼런스(vLLM/SGLang의 `inkling2_loop`)를 읽어야 안다. 예측[유도]: 2패스는 방문 48 → 36, 활성 3.4B → 약 2.4B, 디코드 바이트 약 −29 %, 대역폭 상한이면 디코드 최대 약 1.4×; 품질 대가는 카드 수치로 SWE −2.2. 잴 항은 하나: 5090에서 2패스 디코드 tok/s(예측 약 1.3–1.4× of 3패스)와 3패스 대비 greedy 일치·KLD. 3060에는 무관하다(가중치 크기는 패스 수와 무관). **결과(2026-11-24, varloop 라운드, main 9c7c22203에 랜딩):** 레퍼런스(vLLM `loop.py`, transformers `modeling_inkling2_loop.py`)가 1–5패스를 모두 정의해 `BLOOMERY_INK2_PASSES` 1..=5로 받는다. 5090 D=512 개발 수치(리스 없음, 3→2→1→1→2→3 교차): P=3 153.1, P=2 204.0(1.33×), P=1 305.3(1.99×) tok/s; P=3 대비 teacher-forced top-1 일치 P=2 93.3 %, P=1 86.7 %; P=2 영어·한국어 대화 정상. 예측의 활성 파라미터 항은 틀렸다(패스당 +1.0B라 P=1이 3.4B, P=3이 5.4B).
**microsoft/BitNet (bitnet.cpp)** (사용자 링크, 2026-11-20; README): 3값(1.58비트)으로 학습한 모델 전용, 공식 최대 2.4B·커뮤니티 ≤ 10B, CPU LUT 커널(T-MAC 계열). **기각.** 3값 학습 큰 MoE가 없고(사후 3값화는 품질 손실), LUT는 바이트를 못 줄인다(`research/cpu-llm-wider.md` G). 우리는 TQ1_0·TQ2_0 헤더만 읽고(bloomery `crates/gguf/src/qtype.rs:134`) bitnet.cpp는 I2_S를 쓴다 — 3값 학습 큰 MoE가 나오면 재검토.
**"LLM 추론 최적화 규칙 5개" 글** (사용자 붙여넣기, 2026-11-20; 출처·측정 없음): 플래시 타일링·퓨전·KV 메모리 벽·레이아웃·양자 커널. **새 레버 없음.** 우리 측정에 대 보면 ① 플래시: 이미 있음, depth 512에서 스텝의 1 % ② "퓨전 > 알고리즘": 반만 맞다 — 5090 디코드에서 버스를 놀리던 12블록 런치를 접은 것은 +1.29 %, 워프 직렬 사슬 둘을 한 런치에 접은 것은 +0.02 %(「모델」 접기 행); 그래프 재생의 경계는 0.18 µs ③ KV: 우리 대상(한 사용자, Qwen3.8-27B는 주의층 16개)에서는 벽이 아니고 256k 문맥에서만 항이 된다 ④ 레이아웃: 맞다 — 오늘 `gemv5090` 조사가 Q4_K 걷기의 4바이트 레인 로드와 32워프 점유를 82 % 버스의 원인으로 짚었고, 카드 `gemv5090-l1tex`로 잰다 ⑤ "바이트를 줄여라": 스텝 바닥은 가중치 바이트 / 1.79 TB/s ≈ 8.6 ms[유도] 대 11.9 ms — 남은 틈은 바이트 수가 아니라 그 바이트를 읽는 효율이고, 토큰당 바이트를 줄이는 길은 양자 크기와 MTP 드래프트다.
**sm_86 근거 닫힘 재검토** (2026-11-20, Sonnet 5.5 조사 라운드, 박스 없음; 표 `research/sm86-closures-2026-11-20.md`): 38건 — REOPEN 4(A1 PDL, A2 `setmaxnreg` warp-specialized `gemm_q4k`, B1 L2 행 프리페치, B5 170 SM 프리필 웨이브 꼬리), MEASURE 5, 유지 25, 무의미 4. 위 5090 측정이 A1의 상한을 9 %로 좁혔다(라운드의 −7…−23 %는 다른 조건의 유도). 먼저 할 것은 M0: 5090 비용 모형 재보정 한 시팅(`c_node`, `grid::sync`, 순수 읽기 GB/s, L2 크기) — A1·B1·B2·B4를 가른다.
- **어휘 행 편집으로 거절 억제("Vocab Surgery", Inkling-2-Mini, 사용자가 붙여 넣은 SNS 글 2026-11-24 — 원 출처와 "800여 시험에서 거절률 거의 0"은 확인 안 함): 엔진 기능으로 채택 안 함.** 글의 두 조작: ① unembedding에서 거절 토큰 7개와 safety 변형 3개의 행을 0.1배 — 우리 serve가 이미 요청마다 OpenAI `logit_bias`를 받으므로(`crates/serve/src/genloop.rs:180`) 사용자가 엔진 변경 없이 비슷한 억제를 건다(행 0.1배는 logit을 0.1배하는 것이라 고정 bias와 같지 않다, 근사). ② embedding에서 7개 토큰의 벡터를 반대어 쪽으로 90 % 이동 — 그 토큰이 평범한 문장에 나올 때도 뜻이 바뀐다("you cannot divide by zero"의 cannot이 can 쪽으로 읽힌다). 출력 정확도를 바꾸는 로드 시 텐서 편집이라, 엔진의 "정확도는 ggml 기준 band 안" 원칙과 맞지 않는다. 속도 항목도 아니다(바꾸는 바이트 0). 거절을 걷어낸 모델이 필요하면 공개된 abliterated 체크포인트를 그 파일 그대로 읽는다.

### 재판정 잔여 (revisit)

R2 Q3_K 밀집 m ≤ 8 대역(m=6이 m=1 GB/s의 90 % 밑이면 m > 1 명령 레버 카드 — DSpark 패스 +4.7 ms 위험; uniongroup 앞); R5 0·1층 Q5_K `_sel`을 카드로(순 −0.15…−0.4 ms); R6 목록 주장 확인·R7 DSpark 재유도(합집합 0.753로)·R8 rows % 4(plainfile이 덮었는지); N1·N2·N3·N4·N5는 시팅 큐와 사용자 결정.

### 트래커

「스펙 밖 개선 여지」 표는 [`research/spots-triage-report.md`](research/spots-triage-report.md). 09-24 시점 TRACKER 88건, 닫음 28(fixae·fixcd·fixbh); `fixup3`가 16건 중 15를 닫았다(9e72c80; 11번의 `body.rs` 반 — `body::open`(`body.rs:114`)이 호출부 일곱 곳이 이미 읽은 `PlanInputs`를 다시 읽는다, 인자로 받게(S) — 은 다음 fixup으로; gpuq1 카드는 삭제). 파동 보고에 「트래커 잔여 n건(이번에 m건 닫음)」 한 줄.

## Closed: `bloomery-serve-metal --version` prints 0.1.0 (lead, 2026-12-07; fixed on main the same day)

The 0.4.5 Mac archive's `bin/bloomery-serve-metal --version` printed `bloomery-serve-metal 0.1.0 (commit cb664700)`:
`crates/metal/Cargo.toml` is 0.1.0 and its `--version` reads that crate's version. `/props` is right (`engine.version`
"0.4.5 (cb664700)" from `bloomery-serve`'s `api::VERSION`, read from the binary's strings), so the desktop app's
answer-language gate reads it correctly; a user or script reading `--version` sees the wrong release. Fix: print
`bloomery_serve::api::VERSION` (or take the workspace version), with a test that `--version` and `/props` agree.

## Open: found during the 0.4.6 release and its film (lead, 2026-12-09)

Engine (tag v0.4.6 = 957262080 unless a line says otherwise). Each was seen in a real run; none is fixed.

- **Release sitting not re-run on the shipped binary.** The 5090 table and the two-machine RDMA rows were measured at
  09501eccd; the archives are 957262080 (six merges later, #1307 and #1308 change GPU decode paths). The notes say so. A
  docs commit with the re-run rows is owed.
- **Inkling 2 Mini, recall draft at depth 4,096 is slower than plain** (−8.7 % [derived from two sittings]): probe the
  depth cut-off first, then a rule that turns the draft off past it.
- **V4.1 `second_request_equals_first` failed once** in the main sitting (gap 2.19 against a band of 1.485) and passed
  twice on re-run; not reproduced.
- **Qwen3.8 pp4096 −5.1 %** against the README row; Inkling 2 Small pp −3 % between the portable and the tree build.
- **`read_ms` of `POST /cache/load` is not rounded** (`crates/serve/src/cachestore.rs:1131`; `318.51629199999996` on
  screen); `fork.rs:764` rounds `prefill_ms`.
- **A server that only loaded a cache file logs "cache save"** (`crates/serve/src/promptcache.rs:1022`: every insert).
- **A named state's `bytes` differ after save → restart → load** (172,743,928 → 172,746,851, +2,923 B, three runs, V4.1);
  cause not read.
- **V4.1's served template writes the thinking prompt unless switched off**, while `docs/serving.md:1814` (and `:1780`)
  says otherwise (`crates/serve/src/templates/v41-official.jinja:8-12`).
- **The default cache budget refuses a large named state**: on the box the default was `cache ram=541146112`, so a named
  state past about 158k positions [derived] gets 413 by default (`docs/serving.md:375`).
- **`prompt_progress` arrives once, after the prefill** (`crates/serve/src/api.rs:5885`): a client cannot draw a wait.
- **V4.1 prefill at 50k is faster a row than at 4k** (1.54–1.60 ms against 1.84 ms): the release sitting has no 50k row.
- **The first request after a start pays about 1.1 s for 13 tokens** on the Mac (the pipelines' first use); a warm-up at
  load would remove it.
- `tools/release/sitting.sh`: `:1095` (a re-run's first server is cold again, a cell needs two re-runs), `:338` (the
  predicted wall is 1.37× high), `:992` (per-cell server logs stay in `kept_work` after a resume).
- Two-machine: `swap.rs:3040` (late flip wait), `registry.rs:346` (stat step), `depth-serve.sh:865` (grow flip).
- Naming: the log says `dspark` where the row is the recall draft (`bind.rs:242`).

Desktop app (main 60f5f0f; the full list with `path:line` is the harness map's gap file, 19 items):

- The composer turns straight quotes into curly ones (WKWebView smart quotes): a pasted command or code breaks.
- Image attachments are refused before the model sees them (`crates/attach/src/lib.rs:189`), though the engine reads images.
- An attach ignores chips already in the composer (`backend.rs:1084`).
- A sort job that ends 0 moved / 0 skipped / N left shows `Halted` with no button (`crates/store/src/job_mover.rs:156-172`).
- A relative `--slot-save-path` starts with the wrong message instead of a refusal (`crates/shell/src/backend/sessions.rs:495-500`).
- Every answer rewrites the whole session state (`crates/shell/src/backend/sessions.rs:1372`; about 1.25 GB at 32k [derived]).
- A refused cache falls back to a full resend without telling the person (`crates/bot/src/surface.rs:1560-1566`).
- `TURN_TIME` 90 s is close to the Mac's cold 32k prefill, 77.7 s (`crates/bot/src/served.rs:68`).
- The sort job re-reads the call turn on every item (`crates/bot/src/sort.rs:514-522`, `:601-609`); a fork that holds
  the call turn is refused when the turn carries reasoning (`crates/serve/src/fork.rs:595-628`, read, not run).
- The Windows installer for 0.4.6 was installed silently and its engine named the version; the app's window was not opened.
- `docs/pc.md` still says the computer job is Windows-only.
