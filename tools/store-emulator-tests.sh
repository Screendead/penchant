#!/usr/bin/env bash
# The Store's Firebase tests against the Auth and Firestore emulators, under the repo's firestore.rules, on a
# demo- project and on ports away from the defaults (8080, 9099), so a run beside tools/e2e.sh or the rules tests
# does not collide. The emulator config lives outside the repo.
#
#   tools/store-emulator-tests.sh                        # on the first available "iPhone 18 Pro" Simulator
#   STORE_DEST=<simulator udid> tools/store-emulator-tests.sh
#
# The tests run in an iOS Simulator, hosted by a small app (tools/store-emulator-host): Firebase Auth keeps the
# signed-in user in the keychain, which neither an unsigned macOS test process nor a host-less Simulator test bundle
# may use (-34018). Plain `swift test` skips them (STORE_EMULATORS unset).
set -euo pipefail

PROJECT=demo-tracker
case "$PROJECT" in demo-*) ;; *) echo "Refusing: $PROJECT is not a demo- project." >&2; exit 1 ;; esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIRESTORE_PORT="${STORE_FIRESTORE_PORT:-8180}"
AUTH_PORT="${STORE_AUTH_PORT:-9199}"
CONFIG_DIR="$(mktemp -d "${TMPDIR:-/tmp}/store-emulators.XXXXXX")"
trap 'rm -rf "$CONFIG_DIR"' EXIT

cat >"$CONFIG_DIR/firebase.json" <<EOF
{
  "firestore": { "rules": "$ROOT/firestore.rules" },
  "emulators": {
    "auth": { "port": $AUTH_PORT },
    "firestore": { "port": $FIRESTORE_PORT },
    "hub": { "port": 4410 },
    "logging": { "port": 4510 },
    "ui": { "enabled": false },
    "singleProjectMode": true
  }
}
EOF

if [ -z "${JAVA_HOME:-}" ] && ! java -version >/dev/null 2>&1; then
  for j in /opt/homebrew/opt/openjdk /opt/homebrew/opt/openjdk@21; do
    [ -x "$j/bin/java" ] && export JAVA_HOME="$j" PATH="$j/bin:$PATH" && break
  done
fi

DEST="${STORE_DEST:-}"
if [ -z "$DEST" ]; then
  DEST="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if "iOS" in runtime:
        for d in devices:
            if d["name"] == name:
                print(d["udid"]); sys.exit()
' "${STORE_DEVICE_NAME:-iPhone 18 Pro}")"
fi
[ -n "$DEST" ] || { echo "No simulator named ${STORE_DEVICE_NAME:-iPhone 18 Pro}; set STORE_DEST." >&2; exit 1; }

# A Simulator's first minutes after boot are busy with its own start-up work, which on a 3-core CI runner left a
# test idle for over a minute. Booting here (CI boots it earlier, before the build) keeps that out of the tests.
xcrun simctl boot "$DEST" 2>/dev/null || true
xcrun simctl bootstatus "$DEST" -b >/dev/null

HOST="$ROOT/build/store-emulator-host"
rm -rf "$HOST" && mkdir -p "$HOST" && cp -R "$ROOT/tools/store-emulator-host/." "$HOST/"
sed -i '' "s#\.\./\.\./Packages#$ROOT/Packages#g" "$HOST/project.yml"
(cd "$HOST" && xcodegen generate --quiet)
# One test at a time: run side by side, the suites shared the runner's 3 cores with each other, and a test's own
# bounds (the store's 4 s wait for a transaction, the suites' time limits) measured the others' work as well.
RUN="cd '$HOST' && TEST_RUNNER_STORE_EMULATORS=1 TEST_RUNNER_STORE_FIRESTORE_PORT=$FIRESTORE_PORT \
TEST_RUNNER_STORE_AUTH_PORT=$AUTH_PORT TEST_RUNNER_STORE_PROJECT=$PROJECT xcodebuild test \
-project StoreEmulatorHost.xcodeproj -scheme StoreEmulatorTests -destination 'id=$DEST' \
-derivedDataPath '$ROOT/build/store-tests' -resultBundlePath '$ROOT/build/store-tests.xcresult' \
-parallel-testing-enabled NO -quiet"
rm -rf "$ROOT/build/store-tests.xcresult"

cd "$CONFIG_DIR"
firebase emulators:exec --project "$PROJECT" --config "$CONFIG_DIR/firebase.json" --only auth,firestore "$RUN"
