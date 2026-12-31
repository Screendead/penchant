#!/usr/bin/env bash
# The Store's Firebase tests against the Auth and Firestore emulators, under the repo's firestore.rules, on a
# demo- project and on ports away from the defaults (8080, 9099), so a run beside tools/e2e.sh or the rules tests
# does not collide. The emulator config lives outside the repo.
#
#   tools/store-emulator-tests.sh                        # on the first available "iPhone 18 Pro" Simulator
#   STORE_DEST=<simulator udid> tools/store-emulator-tests.sh
#   STORE_ONLY=EraseEmulatorTests tools/store-emulator-tests.sh   # one suite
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

# A Simulator's first minutes are busy with its own start-up work, so it starts beside the build and is waited for
# before the tests, which a busy one leaves idle for over a minute.
xcrun simctl boot "$DEST" 2>/dev/null || true

HOST="$ROOT/build/store-emulator-host"
rm -rf "$HOST" && mkdir -p "$HOST" && cp -Rp "$ROOT/tools/store-emulator-host/." "$HOST/"
sed -i '' "s#\.\./\.\./Packages#$ROOT/Packages#g" "$HOST/project.yml"
cd "$HOST"
xcodegen generate --quiet
XCODE=(-project StoreEmulatorHost.xcodeproj -scheme StoreEmulatorTests -destination "id=$DEST"
  -derivedDataPath "$ROOT/build/store-tests" -quiet)
xcodebuild build-for-testing "${XCODE[@]}" COMPILER_INDEX_STORE_ENABLE=NO -jobs 4
xcrun simctl bootstatus "$DEST" -b >/dev/null

rm -rf "$ROOT/build/store-tests.xcresult"
RUN="cd '$HOST' && TEST_RUNNER_STORE_EMULATORS=1 TEST_RUNNER_STORE_FIRESTORE_PORT=$FIRESTORE_PORT \
TEST_RUNNER_STORE_AUTH_PORT=$AUTH_PORT TEST_RUNNER_STORE_PROJECT=$PROJECT xcodebuild test-without-building \
$(printf "'%s' " "${XCODE[@]}") -resultBundlePath '$ROOT/build/store-tests.xcresult' ${STORE_ONLY:+-only-testing:StoreEmulatorTests/$STORE_ONLY}"

cd "$CONFIG_DIR"
firebase emulators:exec --project "$PROJECT" --config "$CONFIG_DIR/firebase.json" --only auth,firestore "$RUN"
