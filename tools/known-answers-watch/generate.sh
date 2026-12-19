#!/bin/bash
# Writes fixtures/known-answers/28-watch-context.json from the frozen Flutter app's own Swift
# (origin/master:ios/PenchantWatch/WatchModel.swift, Foundation only) and the rebuild's Packages/Wire.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -C "$root" show origin/master:ios/PenchantWatch/WatchModel.swift > "$work/Frozen.swift"
(cd "$work" && swiftc -parse-as-library -emit-library -emit-module -module-name Wire -Xlinker -install_name -Xlinker @rpath/libWire.dylib "$root"/Packages/Wire/Sources/Wire/*.swift)
swiftc -I "$work" -L "$work" -lWire -Xlinker -rpath -Xlinker "$work" \
  "$work/Frozen.swift" "$root/tools/known-answers-watch/main.swift" -o "$work/generate"
"$work/generate" > "$root/fixtures/known-answers/28-watch-context.json"
