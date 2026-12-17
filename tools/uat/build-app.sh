#!/usr/bin/env bash
# Builds the normal Penchant app for the iOS Simulator, pointed at the local
# emulators, and copies it out of build/ (where a seed run's test app lands
# next) to a stable place. Prints that path.
#
#   tools/uat/build-app.sh <simulator udid>
set -euo pipefail
udid="${1:?usage: build-app.sh <simulator udid>}"
cd "$(dirname "$0")/../.."
out="${UAT_APP_DIR:-$HOME/Library/Caches/penchant-uat}"
mkdir -p "$out"

# -d names the simulator: Runner embeds the Watch app, so an iOS build never
# takes -sdk.
flutter build ios --simulator --debug \
  --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=USE_FUNCTIONS_EMULATOR=true -d "$udid" >&2
rm -rf "$out/Runner.app"
cp -R build/ios/iphonesimulator/Runner.app "$out/Runner.app"
echo "$out/Runner.app"
