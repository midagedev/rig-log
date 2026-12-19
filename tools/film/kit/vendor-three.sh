#!/usr/bin/env bash
# vendor-three.sh OUTDIR [VERSION]: the three.js files the tongs voxel take puts in its task folder (the fence has no network, so the page
# cannot load them from a CDN). Run it once, on a machine with npm, never in the fence. It packs `three@VERSION` from the npm registry,
# unpacks it in a new empty directory, checks every file against kit/three.sha256 (the pins; VERSION defaults to the pinned one, any other
# version has no pin and is refused: pin it first), and copies into OUTDIR:
#   three.module.js  three.core.js  OrbitControls.js  LICENSE  VERSION  SHA256SUMS
# three.module.js imports ./three.core.js since r171, so that file travels too; OrbitControls.js imports the bare name 'three', so a page
# needs an import map ("three": "./three.module.js"). The files are copied as the package ships them, byte for byte.
# Exit: 0 copied; 64 usage; 65 a file does not match its pin; 69 npm or the pack failed.
set -euo pipefail
KIT=$(cd "$(dirname "$0")" && pwd)
OUT=${1:?usage: vendor-three.sh OUTDIR [VERSION]}
PIN=$(sed -n 's/^version //p' "$KIT/three.sha256")
VER=${2:-$PIN}
[ "$VER" = "$PIN" ] || { echo "vendor-three: three@$VER has no pin in $KIT/three.sha256 (pinned: $PIN)" >&2; exit 64; }
[ ! -e "$OUT" ] || { echo "vendor-three: $OUT exists; give a new directory" >&2; exit 64; }
command -v npm > /dev/null || { echo "vendor-three: npm is missing" >&2; exit 69; }
sha() { if command -v sha256sum > /dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
W=$(mktemp -d "${TMPDIR:-/tmp}/vendor-three.XXXXXX")
trap 'rm -rf "$W"' EXIT
mkdir "$W/pack" "$W/x"
(cd "$W/pack" && npm pack "three@$VER" --silent > /dev/null) || { echo "vendor-three: npm pack three@$VER failed" >&2; exit 69; }
tar -xzf "$W/pack/three-$VER.tgz" -C "$W/x"
bad=0
check() { # relpath-in-package name
  local want got
  want=$(awk -v n="$2" '$2 == n { print $1 }' "$KIT/three.sha256")
  got=$(sha "$W/x/package/$1")
  if [ "$want" != "$got" ]; then echo "vendor-three: $2: sha256 $got, pinned $want" >&2; bad=1; fi
}
check build/three.module.js three.module.js
check build/three.core.js three.core.js
check examples/jsm/controls/OrbitControls.js OrbitControls.js
check LICENSE LICENSE
[ "$bad" = 0 ] || exit 65
mkdir -p "$OUT"
cp "$W/x/package/build/three.module.js" "$W/x/package/build/three.core.js" "$W/x/package/examples/jsm/controls/OrbitControls.js" "$W/x/package/LICENSE" "$OUT/"
echo "three $VER (npm tarball sha256 $(sha "$W/pack/three-$VER.tgz"), registry integrity $(npm view "three@$VER" dist.integrity 2> /dev/null || echo unread))" > "$OUT/VERSION"
(cd "$OUT" && for f in three.module.js three.core.js OrbitControls.js LICENSE; do echo "$(sha "$f")  $f"; done > SHA256SUMS)
cat "$OUT/VERSION" "$OUT/SHA256SUMS"
