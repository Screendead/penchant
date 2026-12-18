#!/usr/bin/env bash
# The Store's Firebase tests against the Auth and Firestore emulators, under master's firestore.rules, on a
# demo- project and on ports away from the defaults (8080, 9099), so a run beside tools/e2e.sh or the rules tests
# does not collide. The config lives outside the repo; the rules are read from the repo's firestore.rules.
#
#   tools/store-emulator-tests.sh             # on this Mac: swift test, emulator tests enabled
#   STORE_DEST=<simulator udid> tools/store-emulator-tests.sh   # the same tests in an iOS Simulator
#
# Firebase Auth keeps the signed-in user in the keychain, which neither an unsigned macOS test process nor a
# Simulator test bundle without a host app may use (-34018), so on this Mac only the tests that need no sign-in
# pass; the whole set runs in a Simulator, hosted by tools/store-emulator-host.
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

export STORE_EMULATORS=1 STORE_FIRESTORE_PORT="$FIRESTORE_PORT" STORE_AUTH_PORT="$AUTH_PORT" STORE_PROJECT="$PROJECT"
if [ -n "${STORE_DEST:-}" ]; then
  HOST="$ROOT/build/store-emulator-host"
  rm -rf "$HOST" && mkdir -p "$HOST" && cp -R "$ROOT/tools/store-emulator-host/." "$HOST/"
  sed -i '' "s#\.\./\.\./Packages#$ROOT/Packages#g" "$HOST/project.yml"
  (cd "$HOST" && xcodegen generate --quiet)
  RUN="cd '$HOST' && TEST_RUNNER_STORE_EMULATORS=1 TEST_RUNNER_STORE_FIRESTORE_PORT=$FIRESTORE_PORT \
TEST_RUNNER_STORE_AUTH_PORT=$AUTH_PORT TEST_RUNNER_STORE_PROJECT=$PROJECT xcodebuild test \
-project StoreEmulatorHost.xcodeproj -scheme StoreEmulatorTests -destination 'id=$STORE_DEST' \
-derivedDataPath '$ROOT/build/store-tests' -quiet"
else
  RUN="swift test --package-path '$ROOT/Packages/Store' --filter StoreFirebaseTests"
fi

cd "$CONFIG_DIR"
firebase emulators:exec --project "$PROJECT" --config "$CONFIG_DIR/firebase.json" --only auth,firestore "$RUN"
