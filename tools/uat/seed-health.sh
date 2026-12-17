#!/bin/bash
# Seeds a UAT persona's synthetic Apple Health data (and calendar events) into
# an iPhone simulator through a separate helper app, Persona Seeder
# (com.screendead.uat.personaseeder, tools/uat/health-seeder), so Penchant
# reads it as another app's data.
#
#   tools/uat/seed-health.sh <simulator udid> <persona> [--days N] [--no-health] [--no-calendar]
#
# Personas: tools/uat/health-seeder/Sources/Personas.swift. nadia has nothing
# and returns at once without installing anything.
#
# Calendar access is granted to the helper with `simctl privacy` (never to
# Penchant). Health access has no simctl service: on the first run on an
# erased simulator HealthKit shows its sheet over the helper, and this script
# prints "TAP: allow Health access on <udid>" and keeps waiting. The caller,
# with a simulator tool, taps "Select All 12 Topics" (721x1568 point screen: about
# 207,770), swipes up from 360,1300 to 360,200, then taps "Allow" (about
# 360,1219). Later runs on the same simulator show no sheet.
#
# Re-running replaces the helper's earlier data, never adds to it. The build is
# cached under ~/Library/Caches/uat-persona-seeder, keyed on the sources.
# Exits 0 on "SEED DONE", 1 on "SEED FAILED", 124 on timeout (SEED_TIMEOUT,
# default 900 s).
set -euo pipefail

udid=${1:?usage: seed-health.sh <udid> <persona> [--days N] [--no-health] [--no-calendar]}
persona=${2:?persona}
shift 2
extra=("$@")

# nadia has no data: nothing to install, but a helper already on the device
# still runs once to remove what an earlier persona left.
if [[ $persona == nadia ]] && ! xcrun simctl get_app_container "$udid" com.screendead.uat.personaseeder >/dev/null 2>&1; then
  echo "SEED DONE persona=nadia (no data; helper not installed)"
  exit 0
fi

here=$(cd "$(dirname "$0")/health-seeder" && pwd)
bundle=com.screendead.uat.personaseeder
cache="$HOME/Library/Caches/uat-persona-seeder"
timeout=${SEED_TIMEOUT:-900}
mkdir -p "$cache"

key=$(cd "$here" && cat project.yml Sources/*.swift | shasum | cut -c1-16)
app="$cache/DerivedData/Build/Products/Debug-iphonesimulator/PersonaSeeder.app"
if [[ ! -d $app || "$(cat "$cache/key" 2>/dev/null)" != "$key" ]]; then
  echo "building Persona Seeder..."
  (cd "$here" && xcodegen generate --spec project.yml --quiet)
  xcodebuild -project "$here/PersonaSeeder.xcodeproj" -scheme PersonaSeeder -configuration Debug \
    -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$cache/DerivedData" build -quiet >"$cache/build.log" 2>&1 \
    || { tail -30 "$cache/build.log"; echo "SEED FAILED build"; exit 1; }
  echo "$key" >"$cache/key"
fi

state=$(xcrun simctl list devices | grep -F "$udid" || true)
[[ -n $state ]] || { echo "SEED FAILED no simulator $udid"; exit 1; }
if [[ $state != *"(Booted)"* ]]; then
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" >/dev/null
fi

xcrun simctl install "$udid" "$app"
xcrun simctl privacy "$udid" grant calendar "$bundle"

data=$(xcrun simctl get_app_container "$udid" "$bundle" data)
status="$data/Documents/seed-status.txt"
rm -f "$status"

log="$cache/run-$persona.log"
xcrun simctl launch --terminate-running-process "$udid" "$bundle" --persona "$persona" ${extra[@]+"${extra[@]}"} >"$log" 2>&1

start=$(date +%s)
tapped=0
seen=0
while :; do
  if [[ -f $status ]]; then
    snapshot=$(cat "$status")
    lines=$(printf '%s\n' "$snapshot" | wc -l)
    if ((lines > seen)); then
      printf '%s\n' "$snapshot" | sed -n "$((seen + 1)),${lines}p"
      seen=$lines
    fi
    if [[ $snapshot == *"AUTH NEEDED"* && $snapshot != *"health authorized"* ]] && ((tapped == 0)); then
      echo "TAP: allow Health access on $udid (Select All N Topics, scroll to the bottom, Allow)"
      tapped=1
    fi
    last=$(printf '%s\n' "$snapshot" | tail -1)
    [[ $last == "SEED DONE"* ]] && exit 0
    [[ $last == "SEED FAILED"* ]] && exit 1
  fi
  if (($(date +%s) - start > timeout)); then
    echo "SEED FAILED timeout after ${timeout}s"
    exit 124
  fi
  sleep 1
done
