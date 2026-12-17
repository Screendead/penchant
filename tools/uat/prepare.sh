#!/usr/bin/env bash
# Makes one simulator a clean phone holding one UAT persona
# (integration_test/uat/personas.dart): erases it, seeds the persona into the
# running emulators through the real app, then installs the normal app (from
# build-app.sh) over the seed's test app, keeping its keychain and data, and
# launches it signed in.
#
#   tools/uat/prepare.sh <simulator udid> <persona>
#
# Needs the Auth and Firestore emulators already running (demo-tracker,
# ports 9099 and 8080). Logs go to ~/Library/Caches/penchant-uat/logs.
set -euo pipefail
udid="${1:?usage: prepare.sh <simulator udid> <persona>}"
persona="${2:?usage: prepare.sh <simulator udid> <persona>}"
cd "$(dirname "$0")/../.."
root="$PWD"
cache="${UAT_APP_DIR:-$HOME/Library/Caches/penchant-uat}"
app="$cache/Runner.app"
bundle=com.screendead.penchant
logs="$cache/logs"
mkdir -p "$logs"
log="$logs/$persona-$udid.log"
[ -d "$app" ] || { echo "No $app: run tools/uat/build-app.sh first" >&2; exit 1; }
for port in 8080 9099; do
  nc -z localhost "$port" >/dev/null 2>&1 || { echo "No emulator on port $port" >&2; exit 1; }
done

t0=$SECONDS
xcrun simctl shutdown "$udid" 2>/dev/null || true
xcrun simctl erase "$udid"
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b >/dev/null
echo "erased and booted in $((SECONDS - t0))s"

# One flutter build at a time in a checkout: concurrent builds share build/.
lock="$root/build/.uat-seed.lock"
mkdir -p "$root/build"
until mkdir "$lock" 2>/dev/null; do
  holder=$(cat "$lock/pid" 2>/dev/null || true)
  if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
    rm -rf "$lock"
    continue
  fi
  sleep 2
done
echo $$ > "$lock/pid"
trap 'rm -rf "$lock"' EXIT

t1=$SECONDS
# --no-uninstall: flutter test removes its app afterwards by default, and the
# app's data container with it (the Preview switches, the Firestore cache).
if ! flutter test integration_test/uat/seed_test.dart -d "$udid" --no-uninstall \
  --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=USE_FUNCTIONS_EMULATOR=true \
  --dart-define=UAT_PERSONA="$persona" >"$log" 2>&1; then
  tail -40 "$log" >&2
  echo "Seed failed; full log: $log" >&2
  exit 1
fi
rm -rf "$lock"
trap - EXIT
grep 'UAT ' "$log" || true
echo "seeded in $((SECONDS - t1))s"

# Over the test app: same bundle id, so the data container and keychain stay.
xcrun simctl terminate "$udid" "$bundle" 2>/dev/null || true
xcrun simctl install "$udid" "$app"
installed="$(xcrun simctl get_app_container "$udid" "$bundle" app)"
blob=Frameworks/App.framework/flutter_assets/kernel_blob.bin
if ! cmp -s "$app/$blob" "$installed/$blob"; then
  echo "The installed app is not the normal build" >&2
  exit 1
fi
xcrun simctl launch "$udid" "$bundle" >/dev/null
echo "$persona ready on $udid in $((SECONDS - t0))s"
