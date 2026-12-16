#!/usr/bin/env bash
# Renders the "What's still in you" demo (test/in_your_system_frames_render_test.dart)
# and writes <out>/stills/*.png, <out>/in-your-system.mp4 (H.264, yuv420p,
# 390 wide, 60 fps) and <out>/poster.webp. Static stretches are held by
# ffmpeg rather than captured.
#   tools/in-your-system-video.sh <out-dir>
set -euo pipefail
out=${1:?out dir}
raw="$out/raw"
cd "$(dirname "$0")/.."
mkdir -p "$out/stills"
[ -d "$raw" ] && trash "$raw"
flutter test test/in_your_system_frames_render_test.dart --dart-define=RENDER_DIR="$raw" >/dev/null
cp "$raw"/*.png "$out/stills/"
# scene, seconds held before, seconds held after
clips=()
for spec in "a-settings 1.0 1.2" "b-today 0.6 5.0" "c-sheet 0.4 7.0" "d-dark 0 4.0"; do
  read -r scene before after <<<"$spec"
  ffmpeg -loglevel error -y -framerate 60 -i "$raw/$scene/frame-%03d.png" \
    -vf "tpad=start_mode=clone:start_duration=$before:stop_mode=clone:stop_duration=$after,scale=390:-2:flags=lanczos,format=yuv420p" \
    -c:v libx264 -preset slow -crf 18 -r 60 "$raw/$scene.mp4"
  clips+=("file '$raw/$scene.mp4'")
done
printf '%s\n' "${clips[@]}" >"$raw/clips.txt"
ffmpeg -loglevel error -y -f concat -safe 0 -i "$raw/clips.txt" \
  -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart \
  "$out/in-your-system.mp4"
last=$(ls "$raw/b-today"/frame-*.png | tail -1)
cwebp -quiet -q 90 -resize 390 0 "$last" -o "$out/poster.webp"
