#!/usr/bin/env bash
# record-toktape.sh BIN OUT: the 0.4.9 film's Korean pair of the voxel take: toktape's `eval` suites kogen and kmmlu against the same model on
# the same serve binary and serving defaults as record-tongs.sh (no --ctx-size, no levers), on the box (run as root; under the card's gate lock:
# tools/gpu-gate.sh --executable <a launcher> -- BIN OUT). Method: rig-log docs/voxel-benchmarks.md, "한국어 짝 과제": the model as the server
# serves it (no thinking switch sent), temperature 0 and seed 0 (toktape's own), --max-tokens auto. Steps:
#   1. the card holds no compute process (else rc 75, naming it; ComfyUI is the user's);
#   2. BIN starts with SERVE_ARGS on PORT; the kit waits for /health and keeps /props, /v1/models, the plan lines, the card and load snapshots;
#   3. `toktape eval --suites SUITES` (TOKTAPE, a binary built from the pinned commit) runs under `timeout -s TERM CAP`: SIGTERM makes toktape
#      write the tape with the items finished (exit 6), so a cut run keeps its tape and says "stopped after N of M items";
#   4. the server stops (its captured pid) and OUT keeps: the tape (.toktape), the card (.card.txt, .card.png), eval.out/.err, serve logs,
#      props, the host and card state at start and end, and MANIFEST.md (toktape commit and sha, binary sha, flags, the card's rows).
# Knobs (env): SERVE_ARGS (default "--model mistral5 -m /models/NemoChonk-Nano-95B-A7B-Preview"), TOKTAPE (default /root/filmvoxel/bin/toktape),
#   TOKTAPE_COMMIT (recorded as given), SUITES=kogen,kmmlu, LIMIT=0 (toktape --limit: the first N items of each suite; 0 = every item),
#   CAP=3300 (s; the SIGTERM bound), LOAD_CAP=1200, PORT=18084, TAG, MANIFEST_SRC (lines for the MANIFEST).
# Exit: 0 the tape exists and the run ended on its own (toktape 0) or was cut by CAP (toktape 6: the MANIFEST says so, the exit stays 0 only
#   when the cut was ours; any other toktape code is returned); 64 usage; 70 the server died or never got ready; 75 the card is busy.
set -euo pipefail
BIN=${1:?usage: record-toktape.sh BIN OUT}; OUT=${2:?usage: record-toktape.sh BIN OUT}
SERVE_ARGS=${SERVE_ARGS:---model mistral5 -m /models/NemoChonk-Nano-95B-A7B-Preview}
TOKTAPE=${TOKTAPE:-/root/filmvoxel/bin/toktape}; TOKTAPE_COMMIT=${TOKTAPE_COMMIT:-unknown}
SUITES=${SUITES:-kogen,kmmlu}; LIMIT=${LIMIT:-0}; CAP=${CAP:-3300}; LOAD_CAP=${LOAD_CAP:-1200}; PORT=${PORT:-18084}
TAG=${TAG:-film049 Korean pair}
[ "$(id -u)" = 0 ] || { echo "record-toktape.sh: run as root" >&2; exit 64; }
[ -x "$BIN" ] || { echo "record-toktape.sh: $BIN is not an executable" >&2; exit 64; }
[ -x "$TOKTAPE" ] || { echo "record-toktape.sh: $TOKTAPE is not an executable" >&2; exit 64; }
[ -e "$OUT" ] && { echo "record-toktape.sh: $OUT exists; give a new directory" >&2; exit 64; }
mkdir -p "$OUT/tape"
log() { echo "[$(date +%H:%M:%S)] $*" | tee -a "$OUT/record.log"; }
BIN_SHA=$(sha256sum "$BIN" | cut -d' ' -f1); BIN_VER=$("$BIN" --version 2> /dev/null | head -1 || true)
TT_SHA=$(sha256sum "$TOKTAPE" | cut -d' ' -f1); TT_VER=$("$TOKTAPE" version 2> /dev/null | head -1 || true)
CARD=$(nvidia-smi --query-gpu=name,power.limit,memory.total --format=csv,noheader | head -1)
HOST="$(lscpu | sed -n 's/^Model name: *//p' | head -1), $(free -g | awk '/^Mem:/{print $2}') GiB RAM"
log "bin $BIN (sha256 $BIN_SHA, $BIN_VER); toktape $TOKTAPE ($TT_VER, sha256 $TT_SHA, commit $TOKTAPE_COMMIT); card $CARD; suites $SUITES limit $LIMIT cap $CAP s"
stop_pid() { # pid what: TERM, up to 60 s, then KILL; waits on that pid only
  local p=$1 i
  kill -0 "$p" 2> /dev/null || return 0
  kill -TERM "$p" 2> /dev/null || true
  for i in $(seq 1 120); do kill -0 "$p" 2> /dev/null || return 0; sleep 0.5; done
  log "$2 ($p) still up after 60 s: KILL"; kill -KILL "$p" 2> /dev/null || true; sleep 1
}
SP=''
cleanup() { [ -z "$SP" ] || stop_pid "$SP" server; }
trap cleanup EXIT
busy=$(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader)
[ -z "$busy" ] || { log "the card has compute processes: $busy (ComfyUI is the user's): rc 75"; exit 75; }
log "starting $BIN $SERVE_ARGS --host 127.0.0.1 --port $PORT"
# shellcheck disable=SC2086
"$BIN" $SERVE_ARGS --host 127.0.0.1 --port "$PORT" > "$OUT/serve.out" 2> "$OUT/serve.err" &
SP=$!; echo "$SP" > "$OUT/serve.pid"
t=0; until curl -sf "http://127.0.0.1:$PORT/health" > /dev/null 2>&1; do
  kill -0 "$SP" 2> /dev/null || { log "the server died before /health; its stderr ends:"; tail -5 "$OUT/serve.err" | tee -a "$OUT/record.log"; exit 70; }
  [ "$t" -ge "$LOAD_CAP" ] && { log "no /health in $LOAD_CAP s"; exit 70; }
  sleep 2; t=$((t + 2))
done
log "/health after ~$t s"
curl -sf "http://127.0.0.1:$PORT/props" > "$OUT/props.json" || true
curl -sf "http://127.0.0.1:$PORT/v1/models" > "$OUT/models.json" || true
grep -h -i -E '^plan |^load |threads' "$OUT/serve.err" "$OUT/serve.out" 2> /dev/null | head -6 | cut -c1-200 | tee -a "$OUT/record.log" || true
snap() { { nvidia-smi --query-gpu=name,power.limit,power.draw,temperature.gpu,clocks.sm,memory.used --format=csv,noheader 2> /dev/null || true
           echo "loadavg $(cat /proc/loadavg)"; echo "cpu $(head -1 /proc/pressure/cpu)"; echo "io $(head -1 /proc/pressure/io)"; } > "$1"; }
snap "$OUT/card-start.txt"
lim=(); [ "$LIMIT" = 0 ] || lim=(--limit "$LIMIT")
T0=$(date +%s)
log "toktape eval --suites $SUITES --max-tokens auto${lim[*]:+ ${lim[*]}} (SIGTERM at $CAP s)"
set +e
HOME=/root timeout --preserve-status -s TERM -k 90 "$CAP" "$TOKTAPE" eval --url "http://127.0.0.1:$PORT" --suites "$SUITES" --max-tokens auto "${lim[@]}" \
  --out "$OUT/tape" --tag "$TAG" --host-label ws > "$OUT/eval.out" 2> "$OUT/eval.err"
rc=$?
set -e
T1=$(date +%s)
snap "$OUT/card-end.txt"
curl -sf "http://127.0.0.1:$PORT/props" > "$OUT/props-end.json" || true
stop_pid "$SP" server; SP=''
log "toktape eval ended after $((T1 - T0)) s, exit $rc"
tape=$(ls -t "$OUT/tape"/*.toktape 2> /dev/null | head -1 || true)
# eval prints its card to stdout and writes only the tape; `toktape card` re-renders the same card from the tape (text, and the share PNG)
if [ -n "$tape" ]; then
  HOME=/root "$TOKTAPE" card "$tape" > "$OUT/card.txt" 2> "$OUT/card.err" || log "toktape card failed: $(head -c 300 "$OUT/card.err")"
  HOME=/root "$TOKTAPE" card "$tape" --png > "$OUT/card-png.out" 2>> "$OUT/card.err" || true
fi
if [ "$rc" = 0 ]; then how='ran to the end'; elif [ "$rc" = 6 ]; then how="stopped by our SIGTERM at the $CAP s bound: the tape holds the items finished, the card says how many"; else how='see eval.err'; fi
{
  echo "# MANIFEST: $(basename "$OUT")"
  echo
  echo "- recorded: $(date '+%Y-%m-%d %H:%M:%S %z')"
  echo "- bloomery-serve: $BIN, sha256 $BIN_SHA, $BIN_VER; serve args: $SERVE_ARGS (serving defaults: no --ctx-size, no levers)"
  echo "- source: ${MANIFEST_SRC:-(not given: set MANIFEST_SRC)}"
  echo "- toktape: $TT_VER, commit $TOKTAPE_COMMIT, binary sha256 $TT_SHA"
  echo "- command: toktape eval --url http://127.0.0.1:$PORT --suites $SUITES --max-tokens auto ${lim[*]:-} --out tape --tag '$TAG' (no thinking switch: the model as served; temperature 0, seed 0)"
  echo "- card: $CARD; host: $HOST"
  echo "- wall: $((T1 - T0)) s; toktape exit $rc ($how)"
  echo "- tape: ${tape:+tape/$(basename "$tape")} (sha256 $([ -n "$tape" ] && sha256sum "$tape" | cut -d' ' -f1))"
  echo "- files: tape/ (the .toktape and its .card.png), card.txt (toktape card on the tape), eval.out (eval's own stdout: the same card), eval.err (the progress lines), serve.out, serve.err, props.json, props-end.json, card-start.txt, card-end.txt, record.log"
} > "$OUT/MANIFEST.md"
if [ -s "$OUT/card.txt" ]; then echo; cat "$OUT/card.txt"; else echo "no card.txt; eval.out ends:"; tail -20 "$OUT/eval.out"; tail -5 "$OUT/eval.err"; fi | tee -a "$OUT/record.log"
[ "$rc" = 0 ] || [ "$rc" = 6 ] || exit "$rc"
exit 0
