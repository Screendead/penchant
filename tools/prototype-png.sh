#!/bin/bash
# Renders routes of docs/rebuild/plan/prototype/index.html to PNGs at 402x874 points, 2x, as the reference the
# Swift screens are compared with. Chrome will not make a window narrower than 500, so each route is drawn in a
# centred 402-point iframe and the picture cropped to its middle.
#   tools/prototype-png.sh <out-dir> <route>...      e.g. tools/prototype-png.sh docs/rebuild/plan/prototype/png coach needs
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$1"; shift
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$out"
for route in "$@"; do
  name="$(echo "$route" | tr '/' '-')"
  cat > "$work/frame.html" <<HTML
<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:#fff}iframe{border:0;width:402px;height:874px;display:block;margin:0 auto}</style>
<iframe src="file://$root/docs/rebuild/plan/prototype/index.html#$route"></iframe>
HTML
  "$chrome" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files --force-device-scale-factor=2 \
    --window-size=600,874 --virtual-time-budget=4000 --screenshot="$work/shot.png" "file://$work/frame.html" >/dev/null 2>&1
  sips -c 1748 804 "$work/shot.png" --out "$out/$name.png" >/dev/null
  echo "$out/$name.png"
done
