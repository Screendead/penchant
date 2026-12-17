#!/bin/bash
# A functions emulator beside emulators already running (Auth 9099, Firestore
# 8080 under demo-tracker), whose Claude callables call the real Anthropic API
# with a trial key behind a spend ceiling (functions/uat_spend.js). The app
# reaches it from an emulator build with both defines:
#   --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=USE_FUNCTIONS_EMULATOR=true
#
#   tools/uat-functions.sh start    # background; log and pid in $UAT_DIR
#   tools/uat-functions.sh stop
#   tools/uat-functions.sh status   # running or not, and the spend file
#
# The key is exported into the emulator's environment only, never printed.
# UAT_SPEND_CAP_USD (default 15) sets the ceiling; the total survives restarts
# in $UAT_DIR/spend.json until that file is deleted.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
UAT_DIR="${UAT_DIR:-$HOME/Library/Caches/uat-functions}"
KEY_FILE="${ANTHROPIC_ENV_FILE:-$HOME/development/tracker-tools/anthropic.env}"
PORT=5001 HUB=4410 LOGGING=4510
PID_FILE="$UAT_DIR/emulator.pid"
LOG="$UAT_DIR/emulator.log"

running() { [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; }

case "${1:-}" in
  start)
    if running; then echo "already running (pid $(cat "$PID_FILE"))"; exit 0; fi
    for p in $PORT $HUB $LOGGING; do
      if lsof -nP -iTCP:"$p" -sTCP:LISTEN >/dev/null 2>&1; then echo "port $p is taken" >&2; exit 1; fi
    done
    [[ "$(grep -c 'ANTHROPIC_API_KEY=' "$KEY_FILE")" == 1 ]] || { echo "no ANTHROPIC_API_KEY in the key file" >&2; exit 1; }
    mkdir -p "$UAT_DIR"
    # firebase-tools wants the source inside the config's directory.
    ln -sfn "$REPO/functions" "$UAT_DIR/functions"
    cat > "$UAT_DIR/firebase.json" <<EOF
{
  "functions": [{ "source": "functions", "codebase": "default" }],
  "emulators": {
    "functions": { "host": "127.0.0.1", "port": $PORT },
    "hub": { "port": $HUB },
    "logging": { "port": $LOGGING },
    "ui": { "enabled": false }
  }
}
EOF
    (
      cd "$UAT_DIR"
      set -a; . "$KEY_FILE"; set +a
      export FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
      export UAT_SPEND_FILE="$UAT_DIR/spend.json" UAT_SPEND_CAP_USD="${UAT_SPEND_CAP_USD:-15}"
      nohup firebase emulators:start --only functions --project demo-tracker --config "$UAT_DIR/firebase.json" \
        >"$LOG" 2>&1 &
      echo $! >"$PID_FILE"
    )
    echo "starting (pid $(cat "$PID_FILE")); log: $LOG"
    ;;
  stop)
    if running; then kill "$(cat "$PID_FILE")"; rm -f "$PID_FILE"; echo stopped; else echo "not running"; fi
    ;;
  status)
    if running; then echo "running (pid $(cat "$PID_FILE"))"; else echo "not running"; fi
    [[ -f "$UAT_DIR/spend.json" ]] && cat "$UAT_DIR/spend.json"
    ;;
  *) echo "usage: $0 start|stop|status" >&2; exit 2 ;;
esac
