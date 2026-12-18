#!/usr/bin/env bash
# One server, one probe, on the ws box: start `bloomery-serve` on MODEL, run the bloomery tree's
# crates/tokenizer/tools/ttft-probe.py against it, stop it. The probe is portable and lives in the tree; this script holds the
# box's paths. Run it under the card's gate lock, from the remote directory (the tree's root), as a binary the recipe put in
# target/release:
#
#   cp <this file> target/release/ttft_probe &&
#   BLOOMERY_GATE_BOUND=600 BLOOMERY_GATE_CARD=any bash tools/gpu-gate.sh ttft_probe MODEL DEPTHS CTX TAG [REPS]
#
# gpu-gate.sh runs a private copy of target/release's executables in `.run.<pid>/`, so `bloomery-serve` is found beside this
# script. The server is pinned to the eight idlest physical cores and the client to a ninth; every output file is
# $OUT/ttft-TAG.*. The server's pid is captured at its start and is the only one signalled.
#
# Paths (override with the environment): OUT the output directory, PY the client's python, BIN where idlecpus.py is, DOCS the
# corpus the probe cuts its conversations from, PROBE the probe, PORT the server's port.
set -u
MODEL=$1; DEPTHS=$2; CTX=$3; TAG=$4; REPS=${5:-5}
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-/root/tokspeed/out}; PY=${PY:-/root/tokspeed/venv/bin/python}; PORT=${PORT:-18787}
BIN=${BIN:-/root/tokspeed/bin}; DOCS=${DOCS:-/root/tokspeed/data/fineweb.docs}
PROBE=${PROBE:-crates/tokenizer/tools/ttft-probe.py}
mkdir -p $OUT
pick=$(python3 $BIN/idlecpus.py 1 9 | sed -n 's/^pickset=//p')
srv_cpus=$(echo "$pick" | cut -d, -f1-8); cli_cpu=$(echo "$pick" | cut -d, -f9)
echo "driver: model=$MODEL depths=$DEPTHS ctx=$CTX tag=$TAG server_cpus=$srv_cpus client_cpu=$cli_cpu pressure_before=$(head -1 /proc/pressure/cpu)"
nvidia-smi --query-gpu=name,power.limit,memory.used --format=csv,noheader
env -u BLOOMERY_REF_MODEL taskset -c "$srv_cpus" "$HERE/bloomery-serve" -m "$MODEL" --host 127.0.0.1 --port $PORT --ctx-size "$CTX" \
  > $OUT/ttft-$TAG.server.out 2> $OUT/ttft-$TAG.server.err &
spid=$!
trap 'kill $spid 2>/dev/null; wait $spid 2>/dev/null' EXIT
up=0
for _ in $(seq 1 240); do
  kill -0 $spid 2>/dev/null || { echo "driver: the server exited before it listened"; tail -20 $OUT/ttft-$TAG.server.err; exit 3; }
  if [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:$PORT/health)" = 200 ]; then up=1; break; fi
  sleep 2
done
[ $up = 1 ] || { echo "driver: the server did not answer /health in 480 s"; tail -20 $OUT/ttft-$TAG.server.err; exit 4; }
echo "driver: server up (pid $spid); load lines:"; grep -E "plan|load|listening|ctx|slots" $OUT/ttft-$TAG.server.err | head -12 | cut -c1-240
taskset -c "$cli_cpu" $PY $PROBE --base http://127.0.0.1:$PORT --docs $DOCS \
  --depths "$DEPTHS" --reps "$REPS" --out $OUT/ttft-$TAG.jsonl
rc=$?
echo "driver: probe rc=$rc pressure_after=$(head -1 /proc/pressure/cpu)"
exit $rc
