#!/bin/bash
# Draws every screen in App/**/*Renders.swift from the preview journal to PNGs: 402x874 points, light and dark, at
# the default and the largest accessibility text size.
#
#   tools/render-screens.sh <dir> [name-prefix,...]     e.g. tools/render-screens.sh "$TMPDIR/renders" today,log
#
# One run at a time on this Mac: a second caller waits for the first, so parallel worktrees never run Simulators at
# once. Simulator only; nothing here installs on a device. RENDER_DEVICE names another simulator (name or UDID);
# RENDER_JOBS limits how many files compile at once.
set -euo pipefail

[ $# -ge 1 ] || { echo "usage: tools/render-screens.sh <dir> [name-prefix,...]" >&2; exit 2; }
mkdir -p "$1"
out=$(cd "$1" && pwd)
only=${2:-}
root=$(cd "$(dirname "$0")/.." && pwd)

lock="$HOME/Library/Caches/claude-busy/penchant-sim.lock"
mkdir -p "$(dirname "$lock")"
waited=0
until mkdir "$lock" 2>/dev/null; do
  holder=$(cat "$lock/pid" 2>/dev/null || true)
  if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
    rm -rf "$lock"
    continue
  fi
  # A lock with no pid is mid-creation; one that stays that way was abandoned.
  if [ -z "$holder" ] && [ "$waited" -ge 30 ]; then rm -rf "$lock"; continue; fi
  [ $((waited % 60)) -eq 0 ] && echo "render-screens: waiting for another render run (pid ${holder:-?})" >&2
  sleep 5
  waited=$((waited + 5))
done
echo $$ > "$lock/pid"
trap 'rm -rf "$lock"' EXIT

device=${RENDER_DEVICE:-}
if [ -z "$device" ]; then
  list=$(xcrun simctl list devices available)
  for name in "iPhone 18 Pro" "iPhone 18 Pro Max" "iPhone"; do
    device=$(printf '%s\n' "$list" | grep -F "    $name" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/' || true)
    [ -n "$device" ] && break
  done
fi
[ -n "$device" ] || { echo "render-screens: no iPhone simulator is installed" >&2; exit 1; }
case "$device" in
  *-*-*-*-*) destination="platform=iOS Simulator,id=$device" ;;
  *) destination="platform=iOS Simulator,name=$device" ;;
esac

cd "$root"
xcodegen generate --quiet
run() {
  xcodebuild "$@" -project Penchant.xcodeproj -scheme Penchant -destination "$destination" \
    -derivedDataPath build/dd -clonedSourcePackagesDirPath "$HOME/Library/Caches/penchant-spm" \
    -only-testing:PenchantRenders CODE_SIGNING_ALLOWED=NO -quiet
}
run build-for-testing ${RENDER_JOBS:+-jobs "$RENDER_JOBS"}
# Over a copy from a signed build the test app hangs before it starts. Booted without the system's sounds.
xcrun simctl boot "$device" --disabledJob=com.apple.audio.systemsoundserver-simd 2>/dev/null || true
xcrun simctl bootstatus "$device" >/dev/null
xcrun simctl uninstall "$device" com.screendead.penchant 2>/dev/null || true
TEST_RUNNER_RENDER_DIR="$out" TEST_RUNNER_RENDER_ONLY="$only" run test-without-building
echo "render-screens: wrote $(ls "$out"/*.png | wc -l | tr -d ' ') PNGs to $out"
