#!/usr/bin/env bash
# The Dart tests a PR can break, for checks.yml, as files=<paths>; nothing printed means all of them.
#
# The app never reads the server's files, the fixtures or prose, but some tests do. A PR that changes nothing else can
# break only those, so it runs them and skips the rest.
set -euo pipefail
[ "${GITHUB_EVENT_NAME:-pull_request}" = pull_request ] || exit 0

# HEAD is the merge GitHub makes of the PR into its base, whose first parent is the base.
changed=$(git diff --name-only "${1:-HEAD^1}" HEAD)
outside='^(functions|admin|tests|fixtures|docs|ideas|tech-debt)/|^firestore\.(rules|indexes\.json)$|^firebase\.json$|^[^/]+\.md$'
if [ -z "$changed" ] || grep -qvE "$outside" <<<"$changed"; then exit 0; fi

# Outside a comment. A test may read them through a helper, so whoever imports a helper that names one counts too.
names="^(?!\s*//).*((functions|admin|tests|fixtures|docs|ideas|tech-debt)/|firestore\.(rules|indexes)|firebase\.json|\.md['\"])"
readers=$(git grep -lP "$names" -- 'test/*.dart')
while read -r helper; do
  readers+=$'\n'$(git grep -lF "$(basename "$helper")'" -- 'test/*_test.dart' || true)
done < <(grep -v '_test\.dart$' <<<"$readers")
echo "files=$(grep '_test\.dart$' <<<"$readers" | sort -u | tr '\n' ' ')"
