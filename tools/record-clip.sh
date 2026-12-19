#!/bin/bash
# Records the walkthrough UI test (UITests/WalkthroughTests.swift) as an H.264 clip: the real app on an iPhone 18 Pro
# Max Simulator against fresh Auth and Firestore emulators under demo-tracker.
#
#   tools/record-clip.sh <out.mp4>
#
# Shares the Simulator lock with tools/render-screens.sh. Simulator only; nothing here installs on a device or reaches
# production. CLIP_DEVICE names another simulator (UDID).
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: tools/record-clip.sh <out.mp4>" >&2; exit 2; }
mkdir -p "$(dirname "$1")"
out="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

level_file="$HOME/Library/Application Support/ClaudeThrottle/level"
[ "$(cat "$level_file" 2>/dev/null || echo full)" = paused ] && { echo "record-clip: load level is paused" >&2; exit 75; }

for port in 8080 9099; do
  if nc -z 127.0.0.1 "$port" 2>/dev/null; then
    echo "record-clip: port $port is taken; stop the emulator or process using it" >&2
    exit 1
  fi
done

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
  [ $((waited % 60)) -eq 0 ] && echo "record-clip: waiting for another Simulator run (pid ${holder:-?})" >&2
  sleep 5
  waited=$((waited + 5))
done
echo $$ > "$lock/pid"

work=$(mktemp -d "${TMPDIR:-/tmp}/record-clip.XXXXXX")
emulators=""
recorder=""
cleanup() {
  # SIGINT, then wait: the recorder writes the mp4's index on SIGINT, and a killed firebase leaves Java holding 8080.
  [ -n "$recorder" ] && kill -INT "$recorder" 2>/dev/null && wait "$recorder" 2>/dev/null || true
  [ -n "$emulators" ] && kill -INT "$emulators" 2>/dev/null && wait "$emulators" 2>/dev/null || true
  rm -rf "$lock" "$work"
}
trap cleanup EXIT

echo "record-clip: starting the emulators" >&2
firebase emulators:start --project demo-tracker --only auth,firestore > "$work/emulators.log" 2>&1 &
emulators=$!
for _ in $(seq 1 90); do
  nc -z 127.0.0.1 8080 2>/dev/null && nc -z 127.0.0.1 9099 2>/dev/null && break
  kill -0 "$emulators" 2>/dev/null || { cat "$work/emulators.log" >&2; exit 1; }
  sleep 1
done
{ nc -z 127.0.0.1 8080 && nc -z 127.0.0.1 9099; } > /dev/null 2>&1 || { echo "record-clip: emulators never came up" >&2; exit 1; }

device=${CLIP_DEVICE:-$(xcrun simctl list devices available | grep -F "    iPhone 18 Pro Max (" | head -1 |
  sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/' || true)}
[ -n "$device" ] || { echo "record-clip: no iPhone 18 Pro Max simulator is installed" >&2; exit 1; }
xcrun simctl boot "$device" 2>/dev/null || true
xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl ui "$device" appearance light
xcrun simctl status_bar "$device" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
# A sign-in and journal key left from an earlier run would skip the walkthrough's first screens.
xcrun simctl uninstall "$device" com.screendead.penchant 2>/dev/null || true
xcrun simctl keychain "$device" reset
# The keyboard's first-use tip covers the page and adds a second "Continue".
xcrun simctl spawn "$device" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true

echo "record-clip: building" >&2
xcodegen generate --quiet
build=(-project Penchant.xcodeproj -scheme PenchantClip -destination "platform=iOS Simulator,id=$device"
  -derivedDataPath build/dd -clonedSourcePackagesDirPath "$HOME/Library/Caches/penchant-spm")
xcodebuild build-for-testing "${build[@]}" -quiet

rm -f "$out"
xcrun simctl io "$device" recordVideo --codec=h264 --force "$out" > "$work/recorder.log" 2>&1 &
recorder=$!
for _ in $(seq 1 50); do grep -q "Recording started" "$work/recorder.log" && break; sleep 0.2; done

echo "record-clip: running the walkthrough" >&2
status=0
results=build/clip.xcresult
rm -rf "$results"
xcodebuild test-without-building "${build[@]}" -only-testing:PenchantUITests/WalkthroughTests/testWalkthrough \
  -resultBundlePath "$results" -quiet || status=$?

kill -INT "$recorder" && wait "$recorder" || true
recorder=""
xcrun simctl status_bar "$device" clear
[ "$status" -eq 0 ] && echo "record-clip: wrote $out" >&2 ||
  echo "record-clip: the walkthrough failed ($status); partial clip at $out, results in $results" >&2
exit "$status"
