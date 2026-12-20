#!/usr/bin/env bash
# Runs an xcodebuild command with the version settings for the current commit: MARKETING_VERSION from project.yml and
# the number of commits on HEAD as CURRENT_PROJECT_VERSION. A setting given on the command line reaches every target,
# so the Watch app and the extensions carry the same numbers as the app.
# Usage: tools/build-version.sh xcodebuild archive ...
# With no arguments it prints the two settings instead.
# The Flutter app numbered its builds the same way on master; this branch holds all of master's history up to the fork
# and every rebuild commit after it, so its count stays above any Flutter build's.
set -euo pipefail
cd "$(dirname "$0")/.."

name=$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([0-9][0-9.]*\)"\{0,1\} *$/\1/p' project.yml | head -1)
[ -n "$name" ] || { echo "no MARKETING_VERSION in project.yml" >&2; exit 1; }
if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
  echo "shallow clone: fetch full history for a correct build number" >&2
  exit 1
fi
number=$(git rev-list --count HEAD)
if [ $# -eq 0 ]; then
  echo "MARKETING_VERSION=$name CURRENT_PROJECT_VERSION=$number"
else
  exec "$@" "MARKETING_VERSION=$name" "CURRENT_PROJECT_VERSION=$number"
fi
