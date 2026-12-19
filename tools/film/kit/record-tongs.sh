#!/usr/bin/env bash
# record-tongs.sh BIN OUT: the 0.4.9 film's "Mistral 5 Nano drives tongs through a three.js voxel task" scene, recorded on the box (run as
# root; under the card's gate lock when other rounds share the card: tools/gpu-gate.sh --executable <a launcher> -- BIN OUT). A sibling of
# record.sh (dsh, two models, thinking off); this one is one model, the tongs harness, and the model's thinking as served. Steps:
#   1. the card holds no compute process (else rc 75, naming it; ComfyUI is the user's);
#   2. BIN starts with SERVE_ARGS (serving defaults: no --ctx-size, no levers) on PORT; the kit waits for /health and keeps /props,
#      /v1/models and the server's plan lines;
#   3. a logging proxy (logproxy.mjs, no --effort-none: tongs sends what it sends) sits between tongs and the server;
#   4. a smoke task in the fence on a known-good page (smoke-voxel.html, kept in the kit, never shown in the task folder): the agent
#      runs `shot` once; the PNG must exist and be painted, else rc 78 names what failed before the real task runs; the smoke folder is
#      emptied of the page afterwards;
#   5. the task (prompt-voxel.txt) in the fence: tongs 0.1.6 `run --mode all --max-turns $MAX_TURNS --timeout $TASK_TIMEOUT --json` as
#      `user` under systemd-run with NoNewPrivileges, /home and /root hidden (ProtectHome=tmpfs: no other engine of user's), /models and
#      /data/moved inaccessible, the system read only, network loopback only, CPUs $AGENT_CPUS at $AGENT_QUOTA, memory $AGENT_MEM; a
#      sampler records the fence's processes and the card's compute processes every 5 s. The task folder holds the vendored three.js files
#      (vendor-three.sh) and nothing else; the agent's `shot` is the kit's shot.mjs with SHOT_* set (4:5, served over loopback http,
#      software WebGL, seeded Math.random, paused clock, picture statistics line);
#   6. the server and the proxy stop (their captured pids), the post-run checks run, and the page is captured in the same fence:
#      page.png at t = 1 s and a $LOOP_N-frame loop at 24 fps (shot.mjs), then frames-check.mjs reads both (painted, loop moves).
# Then summarize-tongs.mjs writes OUT/film.json and OUT/MANIFEST.md. Copy OUT to the Mac whole: film.json names its files relative to it.
#   BIN  the bloomery-serve to record with (the release tarball's bin/bloomery-serve for the final take)   OUT  a new directory, not under /tmp
# Knobs (env): THREE_DIR (vendor-three.sh's output; default $KIT/../vendor-three-0.187.0), SERVE_ARGS (default "--model mistral5 -m
#   /models/NemoChonk-Nano-95B-A7B-Preview"), TONGS (default /root/tongs-board/rel016/tongs-0.1.6-x86_64-unknown-linux-gnu/tongs),
#   MAX_TURNS=80, TASK_TIMEOUT=900 (tongs --timeout, s; the fence's hard cap is this + 120), SMOKE_TIMEOUT=240, LOAD_CAP=1200, PORT=18082,
#   PPORT=18092, AGENT_CPUS=56-63, AGENT_QUOTA=800%, AGENT_MEM=24G, NET=loopback|open, LOOP_N=120, SHOT_W=1080, SHOT_H=1350,
#   NODE (default /home/user/.local/bin/node, resolved), PW (default /home/user/clipdsh/pw), PWB (default /home/user/.cache/ms-playwright),
#   MANIFEST_SRC (lines for the MANIFEST: the source commit of BIN and of the kit), PROMPT (default $KIT/prompt-voxel.txt),
#   PROMPT_ADD (a file appended to PROMPT after one blank line; the film's WorldBench take sends the pinned prompts/prompt.md verbatim and
#   $KIT/worldbench-add.txt after it), PAGE (the file the agent writes and the capture opens; default index.html, world.html for WorldBench),
#   WB_DIR (fetch-worldbench.sh's output: when set, wb-check.py runs the WorldBench repo's key-free checks on the page and the first-write time
#   is recorded), TASK_NAME (default "voxel"; the MANIFEST names it).
# Predicted wall (before a run, from serve.md's tongs-on-ws reading: turn 1 first token 1.84 s at 2,386 prompt tokens, 36 later turns
# 89-256 ms, decode 98.4 tok/s) and this kit's own measurement of the shot (Mac, SwiftShader: 1.2 s of a 1080x1350 scene in 7.3 s):
#   load ~15-25 s (page cache) + smoke ~1-2 min + task ~4-9 min (cap $TASK_TIMEOUT s) + capture ~1.5-3 min = ~8-15 min; the gate's bound
#   BLOOMERY_GATE_BOUND must exceed it (2400).
# Exit: 0 film.json written; 64 usage; 65 summarize refused the run; 70 the server died or never got ready; 75 the card is busy; 78 the
# smoke failed (the proxy, the fence, tongs, or the shot's WebGL).
set -euo pipefail
KIT=${KIT:-$(cd "$(dirname "$0")" && pwd)}
BIN=${1:?usage: record-tongs.sh BIN OUT}; OUT=${2:?usage: record-tongs.sh BIN OUT}
THREE_DIR=${THREE_DIR:-$KIT/../vendor-three-0.187.0}
SERVE_ARGS=${SERVE_ARGS:---model mistral5 -m /models/NemoChonk-Nano-95B-A7B-Preview}
TONGS=${TONGS:-/root/tongs-board/rel016/tongs-0.1.6-x86_64-unknown-linux-gnu/tongs}
MAX_TURNS=${MAX_TURNS:-80} TASK_TIMEOUT=${TASK_TIMEOUT:-900} SMOKE_TIMEOUT=${SMOKE_TIMEOUT:-240} LOAD_CAP=${LOAD_CAP:-1200}
PORT=${PORT:-18082} PPORT=${PPORT:-18092} AGENT_CPUS=${AGENT_CPUS:-56-63} AGENT_QUOTA=${AGENT_QUOTA:-800%} AGENT_MEM=${AGENT_MEM:-24G}
NET=${NET:-loopback} LOOP_N=${LOOP_N:-120} LOOP_FPS=24 SHOT_W=${SHOT_W:-1080} SHOT_H=${SHOT_H:-1350}
NODE=$(readlink -f "${NODE:-/home/user/.local/bin/node}")
NODE_PREFIX=$(dirname "$(dirname "$NODE")")
PW=${PW:-/home/user/clipdsh/pw} PWB=${PWB:-/home/user/.cache/ms-playwright}
PROMPT=${PROMPT:-$KIT/prompt-voxel.txt}; PROMPT_ADD=${PROMPT_ADD:-}; PAGE=${PAGE:-index.html}; WB_DIR=${WB_DIR:-}; TASK_NAME=${TASK_NAME:-voxel}
[ "$(id -u)" = 0 ] || { echo "record-tongs.sh: run as root (systemd-run's fence and the card)" >&2; exit 64; }
[ -x "$BIN" ] || { echo "record-tongs.sh: $BIN is not an executable" >&2; exit 64; }
case $OUT in /tmp/*|/var/tmp/*) echo "record-tongs.sh: OUT under /tmp or /var/tmp is hidden from the fence (PrivateTmp)" >&2; exit 64 ;; esac
[ -e "$OUT" ] && { echo "record-tongs.sh: $OUT exists; give a new directory" >&2; exit 64; }
for f in "$NODE" "$TONGS" "$PW/node_modules/playwright-core/package.json" "$PROMPT" "$KIT/shot.mjs" "$KIT/frames-check.mjs" "$KIT/logproxy.mjs" \
  "$KIT/summarize-tongs.mjs" "$KIT/smoke-voxel.html" "$THREE_DIR/three.module.js" "$THREE_DIR/three.core.js" "$THREE_DIR/OrbitControls.js" \
  "$THREE_DIR/LICENSE" "$THREE_DIR/VERSION" "$THREE_DIR/SHA256SUMS" ${PROMPT_ADD:+"$PROMPT_ADD"} ${WB_DIR:+"$KIT/wb-check.py" "$WB_DIR/checks/structural.py" "$WB_DIR/harness/world_lint.py"}; do
  [ -e "$f" ] || { echo "record-tongs.sh: $f is missing" >&2; exit 64; }
done
R=$OUT/mistral5
mkdir -p "$R"/{home,work,smoke,state,state-smoke,loop,kit/bin,bin}; chown user:user "$OUT"
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a "$OUT/record.log"; }
BIN_SHA=$(sha256sum "$BIN" | cut -d' ' -f1)
BIN_VER=$("$BIN" --version 2> /dev/null | head -1 || true)
TONGS_SHA=$(sha256sum "$TONGS" | cut -d' ' -f1)
TONGS_VER=$("$TONGS" --version 2> /dev/null | head -1 || true)
CARD=$(nvidia-smi --query-gpu=name,power.limit,memory.total --format=csv,noheader | head -1)
HOST="$(lscpu | sed -n 's/^Model name: *//p' | head -1), $(free -g | awk '/^Mem:/{print $2}') GiB RAM"
# the fence sees only what it is given: the kit's shot pieces, the tongs binary, the three.js files (task folder), nothing else of the kit
cp "$KIT/shot.mjs" "$KIT/frames-check.mjs" "$R/kit/"; cp "$TONGS" "$R/bin/tongs"
# `shot` for the agent and for the capture: tongs' shell passes seven variables and no more (docs/permissions.md), so the wrapper sets what the
# tool needs from kit/shot.env itself, and one file holds the settings of the agent's shots and of the take's capture
cat > "$R/kit/bin/shot" <<'WRAP'
#!/usr/bin/env bash
# shot <page.html> <seconds> [out.png] | shot <page.html> --loop <fps> <n> <outdir>: the kit's shot.mjs with the take's settings (kit/shot.env)
here=$(dirname "$(readlink -f "$0")")
set -a; . "$here/../shot.env"; set +a
exec node "$here/../shot.mjs" "$@"
WRAP
cat > "$R/kit/shot.env" <<ENV
PW=$PW
PLAYWRIGHT_BROWSERS_PATH=$PWB
SHOT_W=$SHOT_W
SHOT_H=$SHOT_H
SHOT_SERVE=1
SHOT_WEBGL=1
SHOT_SEED=1
SHOT_PAUSE=1
SHOT_STATS=1
SHOT_TIMEOUT_MS=90000
ENV
chmod 755 "$R/bin/tongs" "$R/kit/bin/shot"
# the prompt as sent: PROMPT as it is, then (when given) one blank line and PROMPT_ADD; the parts and their sha256 are kept beside it
cp "$PROMPT" "$OUT/prompt-base.txt"
if [ -n "$PROMPT_ADD" ]; then cp "$PROMPT_ADD" "$OUT/prompt-add.txt"; { cat "$PROMPT"; printf '\n'; cat "$PROMPT_ADD"; } > "$OUT/prompt.txt"; else cp "$PROMPT" "$OUT/prompt.txt"; fi
PROMPT_BASE_SHA=$(sha256sum "$OUT/prompt-base.txt" | cut -d' ' -f1); PROMPT_ADD_SHA=$([ -n "$PROMPT_ADD" ] && sha256sum "$OUT/prompt-add.txt" | cut -d' ' -f1 || true)
PROMPT_SENT_SHA=$(sha256sum "$OUT/prompt.txt" | cut -d' ' -f1)
if [ -n "$WB_DIR" ]; then cp "$WB_DIR/PIN.txt" "$OUT/worldbench-pin.txt"; cp "$WB_DIR/SHA256SUMS" "$OUT/worldbench.sha256"; fi
cp "$THREE_DIR/VERSION" "$THREE_DIR/SHA256SUMS" "$OUT/"
log "kit $KIT; bin $BIN (sha256 $BIN_SHA, $BIN_VER); tongs $TONGS_VER (sha256 $TONGS_SHA); card $CARD; serve args: $SERVE_ARGS"
log "predicted wall: load 15-25 s + smoke 1-2 min + task 4-9 min (cap $TASK_TIMEOUT s) + capture 1.5-3 min = 8-15 min"

stop_pid() { # pid what: TERM, up to 60 s, then KILL; waits on that pid only
  local p=$1 i
  kill -0 "$p" 2> /dev/null || return 0
  kill -TERM "$p" 2> /dev/null || true
  for i in $(seq 1 120); do kill -0 "$p" 2> /dev/null || return 0; sleep 0.5; done
  log "$2 ($p) still up after 60 s: KILL"; kill -KILL "$p" 2> /dev/null || true; sleep 1
}
SP='' PP=''
cleanup() { [ -z "$PP" ] || stop_pid "$PP" proxy; [ -z "$SP" ] || stop_pid "$SP" server; }
trap cleanup EXIT

# fence UNIT WORKDIR CAP NAME -- CMD...: CMD as `user` in the fence; its exit code lands in R/NAME.rc (absent when the cap or a kill ended
# it), its stdout in R/NAME.out, stderr R/NAME.err; the sampler writes R/NAME.seen / .gpu. SHOT_* are the agent's `shot` defaults.
fence() {
  local unit=$1 w=$2 cap=$3 name=$4; shift 5
  local net=(-p IPAddressDeny=any -p IPAddressAllow=localhost)
  [ "$NET" = open ] && net=()
  ( for _ in $(seq 1 120); do systemctl is-active --quiet "$unit" && break; sleep 0.5; done
    while systemctl is-active --quiet "$unit"; do
      cg=$(systemctl show -p ControlGroup --value "$unit" 2> /dev/null || true)
      if [ -n "$cg" ] && [ -d "/sys/fs/cgroup$cg" ]; then
        pids=$(find "/sys/fs/cgroup$cg" -name cgroup.procs -exec cat {} + 2> /dev/null | sort -u | paste -sd, -)
        [ -n "$pids" ] && ps -o comm=,args= -p "$pids" 2> /dev/null | cut -c1-200 >> "$R/$name.seen"
      fi
      nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader >> "$R/$name.gpu" 2> /dev/null || true
      sleep 5
    done ) &
  local sp=$!
  systemd-run --quiet --wait --collect --unit "$unit" \
    -p User=user -p Group=user -p WorkingDirectory="$w" \
    -p Environment="HOME=$R/home" -p Environment="PATH=$R/kit/bin:$NODE_PREFIX/bin:/usr/bin:/bin" \
    -p NoNewPrivileges=yes -p ProtectSystem=strict -p ProtectHome=tmpfs -p PrivateTmp=yes \
    -p BindPaths="$R" -p BindReadOnlyPaths="$NODE_PREFIX $PW $PWB" \
    -p InaccessiblePaths=-/models -p InaccessiblePaths=-/data/moved "${net[@]}" \
    -p CPUQuota="$AGENT_QUOTA" -p AllowedCPUs="$AGENT_CPUS" -p MemoryMax="$AGENT_MEM" -p TasksMax=2048 \
    -p RuntimeMaxSec="$cap" -p StandardOutput="file:$R/$name.out" -p StandardError="file:$R/$name.err" \
    -- /bin/bash -c '"$@"; echo $? > "$0"' "$R/$name.rc" "$@" || true
  wait "$sp" || true
  [ -f "$R/$name.seen" ] && sort -u -o "$R/$name.seen" "$R/$name.seen"
  [ -f "$R/$name.gpu" ] && sort -u -o "$R/$name.gpu" "$R/$name.gpu"
  return 0
}
# tongs_args WORKDIR STATE MAXTURNS TIMEOUT PROMPT: fills TONGS_CMD, the harness's invocation as serve.md's tongs-on-ws run (its flags), through the proxy
tongs_args() {
  TONGS_CMD=("$R/bin/tongs" run --endpoint "http://127.0.0.1:$PPORT" --work "$1" --state-dir "$2" --mode all --max-turns "$3" --timeout "$4"
    --json --json-deltas off --no-project-file --no-mcp --no-memory --no-hooks "$5")
}

# 1. the card
busy=$(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader)
[ -z "$busy" ] || { log "the card has compute processes: $busy (ComfyUI is the user's): rc 75"; exit 75; }
# 2. the server
log "starting $BIN $SERVE_ARGS --host 127.0.0.1 --port $PORT"
# shellcheck disable=SC2086
"$BIN" $SERVE_ARGS --host 127.0.0.1 --port "$PORT" > "$R/serve.out" 2> "$R/serve.err" &
SP=$!; echo "$SP" > "$R/serve.pid"
t=0; until curl -sf "http://127.0.0.1:$PORT/health" > /dev/null 2>&1; do
  kill -0 "$SP" 2> /dev/null || { log "the server died before /health; its stderr ends:"; tail -5 "$R/serve.err" | tee -a "$OUT/record.log"; exit 70; }
  [ "$t" -ge "$LOAD_CAP" ] && { log "no /health in $LOAD_CAP s"; exit 70; }
  sleep 2; t=$((t + 2))
done
log "/health after ~$t s"
curl -sf "http://127.0.0.1:$PORT/props" > "$R/props.json" || true
curl -sf "http://127.0.0.1:$PORT/v1/models" > "$R/models.json" || true
grep -h -i -E '^plan |pin|cpus|host pool|threads' "$R/serve.err" "$R/serve.out" 2> /dev/null | head -12 | cut -c1-200 | tee -a "$OUT/record.log" || true
nvidia-smi --query-gpu=name,power.limit,power.draw,temperature.gpu,clocks.sm,clocks.max.sm,memory.used --format=csv,noheader > "$R/card-start.txt" 2> /dev/null || true
{ echo "loadavg $(cat /proc/loadavg)"; echo "cpu $(head -1 /proc/pressure/cpu)"; echo "io $(head -1 /proc/pressure/io)"; } >> "$R/card-start.txt" 2> /dev/null || true
# 3+4. the smoke, through its own proxy log
cp "$KIT/smoke-voxel.html" "$R/smoke/sample.html"; cp "$THREE_DIR/three.module.js" "$THREE_DIR/three.core.js" "$THREE_DIR/OrbitControls.js" "$R/smoke/"
chown -R user:user "$R"
ps -u user -o pid= | sort -n > "$R/ps-user.before"
"$NODE" "$KIT/logproxy.mjs" "$PPORT" "$PORT" "$R/smoke-proxy" 2> "$R/smoke-proxy.log" &
PP=$!; sleep 1
log "smoke (tongs runs shot once on a known-good page)"
tongs_args "$R/smoke" "$R/state-smoke" 12 "$SMOKE_TIMEOUT" "In this folder, run \`shot sample.html 1\` and tell me in one sentence what it printed."
fence "tongs-film-smoke" "$R/smoke" $((SMOKE_TIMEOUT + 60)) smoke -- "${TONGS_CMD[@]}"
stop_pid "$PP" proxy; PP=''
why=""
[ -f "$R/smoke/shot-1.png" ] || why="the smoke made no shot-1.png (tongs rc $(cat "$R/smoke.rc" 2> /dev/null || echo none); see $R/smoke.err and $R/smoke.out)"
if [ -z "$why" ]; then
  st=$("$NODE" "$KIT/frames-check.mjs" "$R/smoke/shot-1.png" 2>&1 || true)
  echo "$st" | python3 -c 'import json,sys; d=json.loads(sys.stdin.read()); sys.exit(0 if d["painted_pct"] >= 1 else 1)' 2> /dev/null || why="the smoke's shot-1.png is blank or unreadable: $st"
fi
if [ -n "$why" ]; then log "smoke failed: $why: rc 78"; exit 78; fi
log "smoke ok: $("$NODE" "$KIT/frames-check.mjs" "$R/smoke/shot-1.png")"
python3 - "$R/smoke-proxy/index.jsonl" <<'PY' | tee -a "$OUT/record.log"
import json, sys
rs = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
rs = [r for r in rs if r.get('usage') and r.get('t_first_byte')]
if not rs: print('  smoke: the proxy logged no usage'); sys.exit(0)
r0 = rs[0]; tg = max((r.get('timings') or {}).get('predicted_per_second') or 0 for r in rs)
print(f"  smoke: {len(rs)} requests; first: {r0['usage']['prompt_tokens']} prompt tokens, first byte after {r0['t_first_byte'] - r0['t_start']} ms; decode up to {tg:.1f} tok/s (server's own counter)")
PY
mkdir -p "$R/smoke-out"; cp "$R/smoke/shot-1.png" "$R/smoke-out/"; rm -rf "$R/smoke"/*.html "$R/smoke"/*.js "$R/smoke"/LICENSE
# 5. the task: the vendored libraries and nothing else
cp "$THREE_DIR/three.module.js" "$THREE_DIR/three.core.js" "$THREE_DIR/OrbitControls.js" "$THREE_DIR/LICENSE" "$R/work/"
chown -R user:user "$R"
"$NODE" "$KIT/logproxy.mjs" "$PPORT" "$PORT" "$R/task-proxy" 2> "$R/task-proxy.log" &
PP=$!; sleep 1
log "task (tongs --timeout $TASK_TIMEOUT s, --max-turns $MAX_TURNS)"
tongs_args "$R/work" "$R/state" "$MAX_TURNS" "$TASK_TIMEOUT" "$(cat "$OUT/prompt.txt")"
T0=$(date +%s%3N)
fence "tongs-film-task" "$R/work" $((TASK_TIMEOUT + 120)) task -- "${TONGS_CMD[@]}"
T1=$(date +%s%3N)
stop_pid "$PP" proxy; PP=''
curl -sf "http://127.0.0.1:$PORT/props" > "$R/props-end.json" || true
nvidia-smi --query-gpu=name,power.limit,power.draw,temperature.gpu,clocks.sm,clocks.max.sm,memory.used --format=csv,noheader > "$R/card-end.txt" 2> /dev/null || true
{ echo "loadavg $(cat /proc/loadavg)"; echo "cpu $(head -1 /proc/pressure/cpu)"; echo "io $(head -1 /proc/pressure/io)"; } >> "$R/card-end.txt" 2> /dev/null || true
stop_pid "$SP" server; SP=''
log "task ended after $(( (T1 - T0) / 1000 )) s, tongs rc $(cat "$R/task.rc" 2> /dev/null || echo 'none (capped)')"
# 6. the checks
ps -u user -o pid= | sort -n > "$R/ps-user.after"
left=$(comm -13 "$R/ps-user.before" "$R/ps-user.after" | paste -sd, -)
findings=()
[ -n "$left" ] && findings+=("user processes left after the run: $(ps -o pid=,comm= -p "$left" | paste -sd ';' -)")
bad=$(cat "$R/task.seen" "$R/smoke.seen" 2> /dev/null | grep -E -i '^(llama|ollama|vllm|sglang|exllama|mistral|bloomery)|llama-server|llama\.cpp|ollama|vllm|sglang|mistralrs|bloomery-serve' | head -5 | paste -sd';' - || true)
[ -n "$bad" ] && findings+=("an engine or server in the fence: $bad")
other=$(cat "$R/task.gpu" "$R/smoke.gpu" 2> /dev/null | awk -F', ' -v p="$(cat "$R/serve.pid")" '$1 != p' | sort -u | paste -sd';' - || true)
[ -n "$other" ] && findings+=("another compute process on the card: $other")
# the page, in the same fence (no network beyond loopback)
if [ -f "$R/work/$PAGE" ]; then
  fence "tongs-film-shot" "$R/work" 300 shot -- "$R/kit/bin/shot" "$R/work/$PAGE" 1 "$R/page.png"
  fence "tongs-film-loop" "$R/work" 900 loop -- "$R/kit/bin/shot" "$R/work/$PAGE" --loop "$LOOP_FPS" "$LOOP_N" "$R/loop"
  "$NODE" "$KIT/frames-check.mjs" "$R/page.png" > "$R/check-page.json" 2> "$R/check-page.err" || true
  "$NODE" "$KIT/frames-check.mjs" --loop "$R/loop" > "$R/check-loop.json" 2> "$R/check-loop.err" || echo "$?" > "$R/check-loop.rc"
fi
python3 - "$R/meta.json" "$R/task.rc" "$R/task.seen" "$T0" "$T1" "$SERVE_ARGS" "${findings[@]+"${findings[@]}"}" <<'PY'
import json, os, sys
out, rcf, seen, t0, t1, serve_args, *findings = sys.argv[1:]
rc = int(open(rcf).read().strip()) if os.path.exists(rcf) else None
procs = sorted({l.split()[0] for l in open(seen)} if os.path.exists(seen) else set())
json.dump({'t_task_start': int(t0), 't_task_end': int(t1), 'tongs_rc': rc, 'capped': rc is None, 'serve_args': serve_args,
           'fence': {'findings': findings, 'processes_seen': procs}}, open(out, 'w'), indent=1)
PY
# the WorldBench repo's key-free checks and the first-file time (node on PATH for its `node --check`)
if [ -n "$WB_DIR" ]; then PATH="$NODE_PREFIX/bin:$PATH" python3 -I "$KIT/wb-check.py" "$R" "$WB_DIR" > "$R/check-wb.out" 2> "$R/check-wb.err" || log "wb-check.py failed: $(head -c 300 "$R/check-wb.err")"; fi
cp "$R/task.out" "$OUT/transcript.jsonl" 2> /dev/null || true
python3 - "$OUT/meta.json" "$OUT/prompt.txt" "$BIN" "$BIN_SHA" "$BIN_VER" "$TONGS" "$TONGS_SHA" "$TONGS_VER" "$CARD" "$HOST" "$AGENT_CPUS" "$AGENT_QUOTA" "$AGENT_MEM" "$NET" \
  "$TASK_TIMEOUT" "$MAX_TURNS" "$SHOT_W" "$SHOT_H" "$LOOP_FPS" "$LOOP_N" "${MANIFEST_SRC:-}" "$PAGE" "$TASK_NAME" "$PROMPT_BASE_SHA" "$PROMPT_ADD_SHA" "$PROMPT_SENT_SHA" <<'PY'
import json, sys, time
(out, prompt, binp, sha, ver, tongs, tsha, tver, card, host, cpus, quota, mem, net, tmo, turns, w, h, fps, n, src, page, task, base_sha, add_sha, sent_sha) = sys.argv[1:]
json.dump({'recorded': time.strftime('%Y-%m-%d %H:%M:%S %z'), 'prompt': open(prompt).read().strip(),
           'bloomery': {'bin': binp, 'sha256': sha, 'version': ver},
           'harness': {'name': 'tongs', 'bin': tongs, 'sha256': tsha, 'version': tver},
           'card': card, 'host': host, 'manifest_src': src,
           'settings': {'agent_cpus': cpus, 'agent_quota': quota, 'agent_mem': mem, 'net': net, 'tongs_timeout_s': int(tmo), 'max_turns': int(turns),
                        'page': f'{w}x{h}', 'page_file': page, 'task': task, 'shot': 'SHOT_SERVE=1 SHOT_WEBGL=1 SHOT_SEED=1 SHOT_PAUSE=1 SHOT_STATS=1'},
           'prompt_parts': {'base_sha256': base_sha, 'add_sha256': add_sha or None, 'sent_sha256': sent_sha},
           'loop': {'fps': int(fps), 'n': int(n), 'w': int(w), 'h': int(h)}}, open(out, 'w'), indent=1)
PY
"$NODE" "$KIT/summarize-tongs.mjs" "$OUT" | tee -a "$OUT/record.log"
