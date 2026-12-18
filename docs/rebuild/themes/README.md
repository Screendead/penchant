# Theme reference set

What the Swift themes are proved against (`../plan/themes-and-design.md` section 12): today's Flutter app in Paper,
Terminal and Neon, at 390×844 and pixel ratio 2 (780×1688 PNGs), on Wednesday 9 December 2026 at 15:30 with five
habits and nine entries (`test/skin_today.dart`). Terminal is set in Red Hat Mono, the face CI and every committed
render use; the private face is never rendered here.

## Layout

`<theme>/<brightness>/` for each brightness the theme offers (Paper light and dark; Terminal and Neon dark only):

- `place-today`, `place-training`, `place-food`, `place-coach`: each place at rest.
- `sheet`: the log-outcome sheet over Training. `controls`, `inputs`: every dressed control
  (`test/skin_controls.dart`). `dialog`, `menu` (with a snack bar), `sign-in`, `appearance`.
- `frames-*/fNNN.png`: frame sequences in the theme's first brightness. The trigger is frame 0 and frames run at 60
  a second, so `f034` is t = 34/60 s, about 567 ms. The frames kept bracket each effect's phases in
  `../keep-themes.md` 4.8 and 5.9:
  - `frames-press`: a Material and a Train button pressed at frame 0, let go at frame 8.
  - `frames-push`: a page pushed over the controls.
  - `frames-place-switch`: Today to Food from the bar.
  - `frames-launch`, `frames-theme-chosen` (from Paper's Appearance page), `frames-entry-saved` (from the first tally
    tile): the three moments; Paper has none.
- `terminal/dark/coach-thread`: the coach thread in Terminal.

`terminal/today-dark.png` and `neon/today-dark.png` are the two earlier stills `../keep-themes.md` 7 describes.

## Regenerate

```bash
flutter test test/theme_reference_test.dart --dart-define=REFERENCE_DIR=$PWD/docs/rebuild/themes
```

Add `--dart-define=THEME=terminal` for one theme. Without the define the test is skipped. With a private face in
`assets/private_fonts/` the run fails before writing; a local run with that face passes `PRIVATE_FACE=true` and a
directory outside the repository. A run takes under a minute and needs no Simulator or GPU.
