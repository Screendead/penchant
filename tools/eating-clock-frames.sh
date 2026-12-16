#!/usr/bin/env bash
# Renders When you eat (test/eating_clock_frames_render_test.dart) and writes
# <out>/stills/*.png, <out>/eating-clock.mp4 (390 wide, 60 fps, H.264) and
# <out>/eating-clock-poster.webp, a frame with a Saturday open.
#   tools/eating-clock-frames.sh <out-dir>
set -euo pipefail
out=${1:?out dir}
cd "$(dirname "$0")/.."
rm -rf "$out/demo"
flutter test test/eating_clock_frames_render_test.dart --dart-define=RENDER_DIR="$out" >/dev/null
ffmpeg -loglevel error -y -framerate 30 -i "$out/demo/frame-%04d.png" \
  -vf "scale=390:-2:flags=lanczos,fps=60" -c:v libx264 -pix_fmt yuv420p \
  -movflags +faststart "$out/eating-clock.mp4"
poster=$(ls "$out"/demo/frame-*.png | sed -n '620p')
sips --resampleWidth 390 "$poster" --out "$out/poster.png" >/dev/null
cwebp -quiet -q 90 "$out/poster.png" -o "$out/eating-clock-poster.webp" && rm "$out/poster.png"
rm -rf "$out/demo"
