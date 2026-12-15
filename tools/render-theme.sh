#!/bin/sh
# Renders the render tests named (default: the screens a theme reaches) under
# one theme, each into <dir>/<test>/, one flutter test at a time:
#   tools/render-theme.sh <dir> terminal [test/kitchen_render_test.dart ...]
# Run tools/private-fonts.sh first for Terminal's own face. A skinned theme
# offers dark only: its light stills repeat the dark ones.
set -u
dir=$1
theme=$2
shift 2
if [ $# -eq 0 ]; then
  set -- test/one_today_render_test.dart test/fidelity_amount_sheet_render_test.dart \
    test/train_home_render_test.dart test/train_render_test.dart \
    test/train_progress_render_test.dart test/train_lift_render_test.dart \
    test/train_food_render_test.dart test/kitchen_render_test.dart \
    test/food_spend_render_test.dart test/cookbook_render_test.dart \
    test/fidelity_insights_render_test.dart test/pitch_stills_render_test.dart \
    test/one_settings_render_test.dart test/year_render_test.dart \
    test/weekly_review_render_test.dart test/empty_states_render_test.dart
fi
status=0
for t in "$@"; do
  name=$(basename "$t" _render_test.dart)
  mkdir -p "$dir/$name"
  flutter test "$t" --dart-define=RENDER_DIR="$dir/$name" \
    --dart-define=THEME="$theme" --dart-define=SKIN="$theme" \
    --dart-define=RENDER_THEME="$theme" -r failures-only >"$dir/$name.log" 2>&1 ||
    { status=1; echo "FAIL $t (see $dir/$name.log)"; }
  echo "done $t"
done
exit $status
