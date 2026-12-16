#!/usr/bin/env bash
# Renders the Call it demo (test/call_it_frames_render_test.dart) and writes
# <out>/call-it.mp4 (60 fps, 390 wide), <out>/call-it-poster.webp and the
# stills in <out>/stills/, Paper light, dark and 2x, then Terminal.
#   tools/call-it-frames.sh <out-dir>
set -euo pipefail
out=${1:?out dir}
frames=$(mktemp -d)
cd "$(dirname "$0")/.."
flutter test test/call_it_frames_render_test.dart --dart-define=RENDER_DIR="$frames" >/dev/null
flutter test test/call_it_frames_render_test.dart --plain-name stills \
  --dart-define=RENDER_DIR="$frames" --dart-define=THEME=terminal >/dev/null
mkdir -p "$out/stills"
cp "$frames"/stills/*.png "$out/stills/"
list="$frames/scenes.txt"
: > "$list"
for scene in 1-call 2-dark-2x; do
  ffmpeg -loglevel error -y -framerate 60 -i "$frames/$scene/frame-%04d.png" \
    -vf "scale=390:-2:flags=lanczos" -c:v libx264 -pix_fmt yuv420p -crf 18 \
    "$frames/$scene.mp4"
  echo "file '$frames/$scene.mp4'" >> "$list"
done
ffmpeg -loglevel error -y -f concat -safe 0 -i "$list" -c copy "$out/call-it.mp4"
# Homebrew's ffmpeg has no WebP encoder.
ffmpeg -loglevel error -y -i "$frames/poster.png" -vf "scale=390:-2:flags=lanczos" \
  "$frames/poster-390.png"
cwebp -quiet -q 90 "$frames/poster-390.png" -o "$out/call-it-poster.webp"
trash "$frames"
