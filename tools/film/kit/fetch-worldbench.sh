#!/usr/bin/env bash
# fetch-worldbench.sh OUTDIR: the WorldBench prompt and the two key-free checkers at the pinned commit (worldbench.pin), each verified
# against worldbench.sha256. OUTDIR gets prompts/prompt.md, checks/structural.py, harness/world_lint.py and PIN.txt. Exit 65 on any
# sha256 mismatch (the file is removed), 64 on usage.
set -euo pipefail
KIT=$(cd "$(dirname "$0")" && pwd)
OUT=${1:?usage: fetch-worldbench.sh OUTDIR}
. "$KIT/worldbench.pin"
mkdir -p "$OUT"
while read -r sum path; do
  mkdir -p "$OUT/$(dirname "$path")"
  curl -sfL "https://raw.githubusercontent.com/$REPO/$COMMIT/$path" -o "$OUT/$path"
  got=$(shasum -a 256 "$OUT/$path" | cut -d' ' -f1)
  [ "$got" = "$sum" ] || { rm -f "$OUT/$path"; echo "fetch-worldbench.sh: $path at $COMMIT has sha256 $got, pinned $sum" >&2; exit 65; }
  echo "$sum  $path"
done < "$KIT/worldbench.sha256" > "$OUT/SHA256SUMS"
{ echo "repo https://github.com/$REPO"; echo "commit $COMMIT"; } > "$OUT/PIN.txt"
cat "$OUT/PIN.txt" "$OUT/SHA256SUMS"
