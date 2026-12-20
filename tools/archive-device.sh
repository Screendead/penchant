#!/bin/bash
# Archives Penchant for a generic iPhone (Release, against production, with the Watch app, widgets and Screen Time
# extension), exports it signed for development, and checks what was built before anything is installed:
#   - the bundled GoogleService-Info.plist is the committed copy of the Flutter app's registration;
#   - nothing of the emulators' setup is compiled in;
#   - the app, every extension and the Watch app carry one version and build number.
# Prints the app id, project id, version and build number, and the .app to install. Installs nothing.
#
#   tools/archive-device.sh [out-dir]        default build/device
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$root/build/device}
mkdir -p "$out"
out=$(cd "$out" && pwd)
cd "$root"

tools/private-fonts.sh
xcodegen generate --quiet
tools/build-version.sh xcodebuild archive -project Penchant.xcodeproj -scheme Penchant -configuration Release \
  -destination generic/platform=iOS -archivePath "$out/Penchant.xcarchive" -allowProvisioningUpdates \
  -derivedDataPath build/dd -clonedSourcePackagesDirPath "$HOME/Library/Caches/penchant-spm" -quiet

cat > "$out/export.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>debugging</string>
	<key>teamID</key>
	<string>8N575942RT</string>
	<key>signingStyle</key>
	<string>automatic</string>
</dict>
</plist>
PLIST
rm -rf "$out/export" "$out/Payload"
xcodebuild -exportArchive -archivePath "$out/Penchant.xcarchive" -exportPath "$out/export" \
  -exportOptionsPlist "$out/export.plist" -allowProvisioningUpdates -quiet
(cd "$out" && unzip -q export/Penchant.ipa)
app="$out/Payload/Penchant.app"

fail() { echo "archive-device: $1" >&2; exit 1; }

# Xcode writes the bundled copy as a binary plist, so the two are compared in one format.
[ -f "$app/GoogleService-Info.plist" ] &&
  diff -q <(plutil -convert xml1 -o - App/Live/GoogleService-Info.plist) \
    <(plutil -convert xml1 -o - "$app/GoogleService-Info.plist") >/dev/null ||
  fail "the bundled GoogleService-Info.plist is missing or not the committed one"
if grep -rlaE 'demo-tracker|AdemoKeyForTheLocalEmulatorsOnly' "$app" >/dev/null; then
  fail "the emulators' setup is compiled into this build"
fi

plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null; }
want="$(plist "$app/Info.plist" CFBundleShortVersionString) ($(plist "$app/Info.plist" CFBundleVersion))"
while IFS= read -r info; do
  got="$(plist "$info" CFBundleShortVersionString) ($(plist "$info" CFBundleVersion))"
  [ "$got" = "$want" ] || fail "${info#"$app"/} is $got, the app is $want"
done < <(find "$app" \( -path '*.appex/Info.plist' -o -path '*.app/Info.plist' \) -not -path '*/Frameworks/*')

echo "app id:  $(plist "$app/GoogleService-Info.plist" GOOGLE_APP_ID)"
echo "project: $(plist "$app/GoogleService-Info.plist" PROJECT_ID)"
echo "version: $want, in the app, $(find "$app" -name '*.appex' | wc -l | tr -d ' ') extensions and the Watch app"
echo "install: $app"
echo "watch:   $app/Watch/PenchantWatch.app"
