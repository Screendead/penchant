#!/bin/bash
# Times taps in the app on the preview journal (UITests/LatencyTests.swift): a Debug build compiled with -O, on the
# Simulator, no emulators and no network. Prints one line per tap from the app's probe (App/Spine/LatencyHarness.swift):
# frame_ms, from the finger lifting to the first frame after it; push_ms, pop_ms, present_ms or dismiss_ms, to the first
# frame of that transition; long_frames and worst_ms over the 0.6 s after it starts.
#
#   tools/latency.sh [paper|neon|terminal ...]     every theme by default
#
# LATENCY_TRACE=<dir> also records a Time Profiler trace of the Simulator per theme into <dir>.
#
# Shares the Simulator lock with tools/render-screens.sh. LATENCY_DEVICE names another simulator (UDID).
set -euo pipefail

themes=("$@")
[ ${#themes[@]} -gt 0 ] || themes=(paper neon terminal)
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

device=${LATENCY_DEVICE:-}
if [ -z "$device" ]; then
  list=$(xcrun simctl list devices available)
  for name in "iPhone 18 Pro" "iPhone 18 Pro Max" "iPhone"; do
    device=$(printf '%s\n' "$list" | grep -F "    $name" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/' || true)
    [ -n "$device" ] && break
  done
fi
[ -n "$device" ] || { echo "latency: no iPhone simulator is installed" >&2; exit 1; }

# Built before the lock is taken, so a render run elsewhere waits only for the taps.
xcodegen generate --quiet
build=(-project Penchant.xcodeproj -scheme PenchantClip -destination "platform=iOS Simulator,id=$device"
  -derivedDataPath build/dd-opt -clonedSourcePackagesDirPath "$HOME/Library/Caches/penchant-spm")
xcodebuild build-for-testing "${build[@]}" SWIFT_OPTIMIZATION_LEVEL=-O CODE_SIGNING_ALLOWED=NO -quiet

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
  [ $((waited % 60)) -eq 0 ] && echo "latency: waiting for another Simulator run (pid ${holder:-?})" >&2
  sleep 5
  waited=$((waited + 5))
done
echo $$ > "$lock/pid"
trap 'rm -rf "$lock"' EXIT

xcrun simctl boot "$device" 2>/dev/null || true
xcrun simctl bootstatus "$device" -b > /dev/null

for theme in "${themes[@]}"; do
  case "$theme" in
    paper) t=testPaper ;; neon) t=testNeon ;; terminal) t=testTerminal ;;
    *) echo "latency: unknown theme $theme" >&2; exit 2 ;;
  esac
  start=$(date "+%Y-%m-%d %H:%M:%S")
  tracer=""
  if [ -n "${LATENCY_TRACE:-}" ]; then
    mkdir -p "$LATENCY_TRACE"
    rm -rf "$LATENCY_TRACE/$theme.trace"
    xcrun xctrace record --template "Time Profiler" --device "$device" --all-processes \
      --output "$LATENCY_TRACE/$theme.trace" --time-limit 10m > /dev/null 2>&1 &
    tracer=$!
    sleep 5
  fi
  xcodebuild test-without-building "${build[@]}" -only-testing:"PenchantUITests/LatencyTests/$t" -quiet ||
    echo "latency: $theme's walk failed; its taps so far follow" >&2
  if [ -n "$tracer" ]; then kill -INT "$tracer"; wait "$tracer" || true; fi
  echo "== $theme"
  xcrun simctl spawn "$device" log show --start "$start" --style compact \
    --predicate 'subsystem == "com.screendead.penchant.latency"' | grep -o 'tap .*' || true
done
