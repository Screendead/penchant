#!/usr/bin/env bash
# Records integration_test/theme_tour_test.dart on an iOS Simulator against the
# emulators. Writes the video, the run log, and <log>.times with the recording's
# wall-clock start and stop in ms, to map the test's TOUR lines to offsets.
#
#   tools/theme-tour.sh <simulator udid> <out.mov> <log>
set -uo pipefail
cd "$(dirname "$0")/.."
udid=$1
mov=$2
log=$3
ms() { python3 -c 'import time; print(int(time.time() * 1000))'; }

xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b >/dev/null

# A background job of a non-interactive shell ignores SIGINT, and recordVideo
# finalises the file only on SIGINT; job control gives it the default handler.
set -m
xcrun simctl io "$udid" recordVideo --codec=h264 --force "$mov" 2>"$log.rec" &
rec=$!
set +m
for _ in $(seq 100); do
  grep -q "Recording started" "$log.rec" 2>/dev/null && break
  sleep 0.1
done
echo "REC-START $(ms)" >"$log.times"

E2E_DEVICE=$udid tools/e2e.sh integration_test/theme_tour_test.dart 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

echo "REC-STOP $(ms)" >>"$log.times"
kill -INT "$rec"
wait "$rec"
exit "$status"
