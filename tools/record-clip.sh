#!/bin/bash
# Records a UI test as an H.264 clip: the real app on an iPhone 18 Pro Max Simulator against fresh emulators under
# demo-tracker.
#
#   tools/record-clip.sh <out.mp4>            the walkthrough (UITests/WalkthroughTests.swift); Auth and Firestore
#   tools/record-clip.sh <out.mp4> coach      the M3 coach question (UITests/CoachClipTests.swift); Functions too
#   tools/record-clip.sh <out.mp4> day        a day in the switch build (UITests/SwitchDayClipTests.swift); Functions too
#   tools/record-clip.sh <out.mp4> <What>Film a film (UITests/Films/<What>Film.swift), cut to start at its cold start
#
# The coach and day scenarios reach Claude only when CLIP_ANTHROPIC_ENV names a file that exports ANTHROPIC_API_KEY: it is
# sourced into the emulator's environment alone, never printed, and the Functions emulator meters every call
# (functions/uat_spend.js; UAT_SPEND_CAP_USD passes through). Without it coachTurn has no client and the reply fails.
# The coachTurn log lines (codes and counts only) are printed at the end.
#
# Shares the Simulator lock with tools/render-screens.sh. Simulator only; nothing here installs on a device or reaches
# production. CLIP_DEVICE names another simulator (UDID).
set -euo pipefail

[ $# -ge 1 ] && [ $# -le 2 ] || { echo "usage: tools/record-clip.sh <out.mp4> [walkthrough|coach|day|<What>Film]" >&2; exit 2; }
scenario=${2:-walkthrough}
functions=false
case "$scenario" in
  walkthrough) only=auth,firestore; ports="8080 9099"; test=PenchantUITests/WalkthroughTests/testWalkthrough ;;
  coach) only=auth,firestore,functions; ports="8080 9099 5001"; functions=true
    test=PenchantUITests/CoachClipTests/testCoachAnswersWithChart ;;
  day) only=auth,firestore,functions; ports="8080 9099 5001"; functions=true
    test=PenchantUITests/SwitchDayClipTests/testSwitchDay ;;
  *Film) only=auth,firestore; ports="8080 9099"
    [ -f "$(dirname "$0")/../UITests/Films/$scenario.swift" ] || { echo "record-clip: no film $scenario" >&2; exit 2; }
    test=PenchantUITests/$scenario/testFilm ;;
  *) echo "record-clip: unknown scenario $scenario" >&2; exit 2 ;;
esac
mkdir -p "$(dirname "$1")"
out="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

level_file="$HOME/Library/Application Support/ClaudeThrottle/level"
[ "$(cat "$level_file" 2>/dev/null || echo full)" = paused ] && { echo "record-clip: load level is paused" >&2; exit 75; }

for port in $ports; do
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
  [ "$functions" = true ] && grep -h "coachTurn" "$work/emulators.log" | grep -v "uat-spend" >&2 || true
  rm -rf "$lock" "$work"
}
trap cleanup EXIT

echo "record-clip: starting the emulators" >&2
(
  if [ "$functions" = true ] && [ -n "${CLIP_ANTHROPIC_ENV:-}" ]; then
    set -a
    # shellcheck disable=SC1090
    . "$CLIP_ANTHROPIC_ENV"
    set +a
    export UAT_SPEND_FILE="$work/spend.json"
  fi
  exec firebase emulators:start --project demo-tracker --only "$only"
) > "$work/emulators.log" 2>&1 &
emulators=$!
up() { for port in $ports; do nc -z 127.0.0.1 "$port" 2>/dev/null || return 1; done; }
for _ in $(seq 1 120); do
  up && break
  kill -0 "$emulators" 2>/dev/null || { cat "$work/emulators.log" >&2; exit 1; }
  sleep 1
done
up || { echo "record-clip: emulators never came up" >&2; exit 1; }
# The functions port opens before the functions load.
if [ "$functions" = true ]; then
  for _ in $(seq 1 60); do grep -q "functions\[.*coachTurn" "$work/emulators.log" && break; sleep 1; done
fi

device=${CLIP_DEVICE:-$(xcrun simctl list devices available | grep -F "    iPhone 18 Pro Max (" | head -1 |
  sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/' || true)}
[ -n "$device" ] || { echo "record-clip: no iPhone 18 Pro Max simulator is installed" >&2; exit 1; }
xcrun simctl boot "$device" 2>/dev/null || true
xcrun simctl bootstatus "$device" -b > /dev/null
xcrun simctl ui "$device" appearance light
xcrun simctl status_bar "$device" override --dataNetwork wifi --wifiMode active --wifiBars 3 \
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

echo "record-clip: running $scenario" >&2
status=0
results=build/clip.xcresult
rm -rf "$results"
xcodebuild test-without-building "${build[@]}" -only-testing:"$test" \
  -resultBundlePath "$results" -quiet || status=$?

stopped=$(python3 -c 'import time; print(time.time())')
kill -INT "$recorder" && wait "$recorder" || true
recorder=""
xcrun simctl status_bar "$device" clear
# Signing up and first run come before a film's cold start; a film that failed before it keeps them.
if [[ $scenario == *Film ]]; then
  xcrun xcresulttool get test-results activities --path "$results" --test-id "$scenario/testFilm()" > "$work/steps.json" || true
  length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out")
  # The recording began its own length before it was stopped; on a busy Mac its first frame says otherwise.
  cut=$(python3 - "$work/steps.json" "$stopped" "$length" <<'PY'
import json, sys
def steps(found):
    for step in found:
        yield step
        yield from steps(step.get("childActivities", []))
try:
    runs = json.load(open(sys.argv[1]))["testRuns"]
except (OSError, ValueError, KeyError):
    runs = []
named = {s["title"]: s["startTime"] for run in runs for s in steps(run["activities"]) if s.get("startTime")}
if "Film starts" in named:
    begin = max(0, named["Film starts"] - float(sys.argv[2]) + float(sys.argv[3]))
    print(f"-ss {begin:.2f}", f"-t {named['Film ends'] - named['Film starts']:.2f}" if "Film ends" in named else "")
PY
)
  if [ -n "$cut" ]; then
    # shellcheck disable=SC2086
    ffmpeg -v error -y $cut -i "$out" -c:v libx264 -crf 18 -preset fast -pix_fmt yuv420p "$work/cut.mp4" && mv "$work/cut.mp4" "$out"
  fi
fi
[ "$status" -eq 0 ] && echo "record-clip: wrote $out" >&2 ||
  echo "record-clip: $scenario failed ($status); partial clip at $out, results in $results" >&2
exit "$status"
