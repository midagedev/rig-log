#!/usr/bin/env bash
# One sitting of tokenizer rows on the ws box: every tool on every corpus of one family, each row repeated as a fresh process
# (the cold pass is a process's first), pinned to the idlest physical core. The bloomery tree's `crates/tokenizer/tools/` holds
# the portable tools (tokbench-llama.cpp, tokbench-hf.py, tokbench-corpus.py); this script holds the box's paths.
#
#   tokbench-matrix.sh FAMILY RUNS CORPORA...
#
# Run it from the bloomery tree's root (the remote directory), after `cargo build --release -p bloomery-tokenizer`.
# FAMILY names a line of the table below; RUNS is the repeat count; each CORPUS is a file under $DATA (`fineweb`, `ko`, ...).
# The tools are `bloomery-tokbench` (ours), `tokbench-llama` and, where the family has a `tokenizer.json`, `tokbench-hf.py`.
# Every line is printed under a `### ` header naming family, corpus, tool and run, with the pinned CPU and /proc/pressure/cpu
# before and after.
#
# Paths (override with the environment): DATA the corpora, BIN the built tokbench-llama and idlecpus.py, PY the python with
# `tokenizers`, OURS the built bloomery-tokbench, TOOLS the tools to run, HFJ_GEMMA / HFJ_TEKKEN a family's tokenizer.json.
set -u
FAMILY=$1; RUNS=$2; shift 2
DATA=${DATA:-/root/tokspeed/data}
BIN=${BIN:-/root/tokspeed/bin}
PY=${PY:-/root/tokspeed/venv/bin/python}
OURS=${OURS:-target/release/bloomery-tokbench}
TOOLS=${TOOLS:-ours llama hf}
THREADS=${THREADS:-1}
REPS=${REPS:-1}
HF_TOOL=${HF_TOOL:-crates/tokenizer/tools/tokbench-hf.py}
# Families run side by side: PICK_INDEX names which of the idlest cores this one pins to.
PICK_INDEX=${PICK_INDEX:-1}
ROWS=${ROWS:+--rows $ROWS}
# DEPTHS=4096,65536 adds the depth lines: the rows joined to that many tokens, encoded as one text.
DEPTHS_ARG=${DEPTHS:+--depths $DEPTHS}
case $FAMILY in
  qwen35)  MODEL=${MODEL:-/data/models/Qwen3.8-Flash-Next/Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf}; HFJ=${HFJ_QWEN35:-/data/models/Qwen3.8-27B-NVFP4/tokenizer.json} ;;
  gemma)   MODEL=${MODEL:-/models/embeddinggemma-300M/embeddinggemma-300M-Q8_0.gguf}; HFJ=${HFJ_GEMMA:-/root/tokspeed/hf/gemma/tokenizer.json} ;;
  tekken)  MODEL=${MODEL:-/models/fixtures/mistrallarge4/mistrallarge4-fixture-00001-of-00001.gguf}; HFJ=${HFJ_TEKKEN:-} ;;
  lfm2)    MODEL=${MODEL:-/data/models/LFM3-1.7B-GGUF/LFM3-1.7B-Q4_K_M.gguf}; HFJ= ;;
  pixtral) MODEL=${MODEL:-/models/NVIDIA-Nemotron-3-Nano-4B-GGUF/NVIDIA-Nemotron3-Nano-4B-Q4_K_M.gguf}; HFJ= ;;
  *) echo "unknown family $FAMILY" >&2; exit 2 ;;
esac
pressure() { head -1 /proc/pressure/cpu; }
for corpus in "$@"; do
  for run in $(seq 1 "$RUNS"); do
    if [ "$THREADS" = 1 ]; then
      pick=$(python3 $BIN/idlecpus.py 1 $((PICK_INDEX + 2)) | sed -n 's/^pickset=//p' | cut -d, -f"$PICK_INDEX")
    else
      pick=$(python3 $BIN/idlecpus.py 1 $((THREADS + PICK_INDEX)) | sed -n 's/^pickset=//p' | cut -d, -f"$PICK_INDEX-$((PICK_INDEX + THREADS - 1))")
    fi
    for tool in $TOOLS; do
      echo "### family=$FAMILY corpus=$corpus tool=$tool run=$run threads=$THREADS cpu=$pick"
      echo "pressure_before $(pressure)"
      case $tool in
        ours)  taskset -c "$pick" $OURS -m $MODEL -f $DATA/$corpus.docs --reps $REPS --threads $THREADS $ROWS $DEPTHS_ARG ;;
        llama) CUDA_VISIBLE_DEVICES= taskset -c "$pick" $BIN/tokbench-llama -m $MODEL -f $DATA/$corpus.docs --reps $REPS --threads $THREADS $ROWS $DEPTHS_ARG ;;
        hf)    [ -n "$HFJ" ] && [ -f "$HFJ" ] && taskset -c "$pick" $PY $HF_TOOL --tokenizer $HFJ -f $DATA/$corpus.docs --reps $REPS --threads $THREADS ${ROWS:+--rows ${ROWS#--rows }} $DEPTHS_ARG || echo "hf: no tokenizer.json for $FAMILY" ;;
      esac
      echo "pressure_after $(pressure)"
    done
  done
done
