#!/bin/sh
# Asks Apple, from a throwaway app signed as Penchant and then as PenchantSync, whether this Mac offers
# App Attest and DeviceCheck to each. Takes the bundle IDs, profiles and entitlements from the signed
# Penchant.app given (default /Applications/Penchant.app); contacts no Firebase service and prints no token.
set -eu
app=${1:-/Applications/Penchant.app}
work=$(mktemp -d)
trap 'trash "$work"' EXIT
swiftc -O "$(dirname "$0")/probe.swift" -o "$work/probe"
for source in "$app" "$app/Contents/Library/LoginItems/PenchantSync.app"; do
  name=$(basename "$source" .app)Probe
  contents="$work/$name.app/Contents"
  mkdir -p "$contents/MacOS"
  cp "$work/probe" "$contents/MacOS/$name"
  cp "$source/Contents/embedded.provisionprofile" "$contents/"
  plutil -create xml1 "$contents/Info.plist"
  plutil -insert CFBundleIdentifier -string \
    "$(plutil -extract CFBundleIdentifier raw "$source/Contents/Info.plist")" "$contents/Info.plist"
  plutil -insert CFBundleExecutable -string "$name" "$contents/Info.plist"
  plutil -insert CFBundlePackageType -string APPL "$contents/Info.plist"
  plutil -insert LSBackgroundOnly -bool YES "$contents/Info.plist"
  codesign -d --entitlements "$work/$name.ent" --xml "$source" 2>/dev/null
  identity=$(codesign -dvv "$source" 2>&1 | sed -n 's/^Authority=\(Apple Development.*\)/\1/p' | head -1)
  codesign -f -s "$identity" --entitlements "$work/$name.ent" "$work/$name.app" 2>/dev/null
  "$contents/MacOS/$name"
done
