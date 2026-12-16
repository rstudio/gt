#!/usr/bin/env bash
# Phase 0: screenshot each table's HTML from two routes side by side.
#
#   shots.sh <out-dir> <left-tool> <right-tool> [entry ...]
#
# Uses headless Chrome; writes <out-dir>/shots/<entry>.<tool>.png and, if
# Pillow is available, <out-dir>/shots/<entry>.png with both side by side.
set -u
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
out="$1"; left="$2"; right="$3"; shift 3
entries=("$@")
[ ${#entries[@]} -eq 0 ] && entries=($(ls "$out/$left"))
mkdir -p "$out/shots"
for e in "${entries[@]}"; do
  for t in "$left" "$right"; do
    "$chrome" --headless=new --disable-gpu --hide-scrollbars --window-size=900,1100 \
      --screenshot="$out/shots/$e.$t.png" "file://$out/$t/$e/doc.html" > /dev/null 2>&1
  done
  python3 -I - "$out/shots/$e.$left.png" "$out/shots/$e.$right.png" "$out/shots/$e.png" <<'PY'
import sys
from PIL import Image
a, b = Image.open(sys.argv[1]), Image.open(sys.argv[2])
c = Image.new("RGB", (a.width + b.width + 10, max(a.height, b.height)), "red")
c.paste(a, (0, 0)); c.paste(b, (a.width + 10, 0)); c.save(sys.argv[3])
PY
done
