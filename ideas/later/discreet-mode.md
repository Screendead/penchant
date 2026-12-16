# Add a discreet mode: a neutral widget and an alternate icon

**Priority:** later

## What

The app lock has shipped: an optional Face ID, Touch ID or passcode lock (`lib/app_lock/`,
`docs/architecture/design.md`). Notifications already never name a habit or an amount
(`docs/architecture/urges-and-check-ins.md`).

Left, discreet mode:

- a neutral widget, showing no habit names on the Home or Lock Screen;
- an alternate app icon that does not read as a habit journal.

## Why

- INFERENCE: someone journaling drinking, cannabis or gambling on a shared or work device needs to trust the app
  before they log honestly every day, and an honest journal is the only one whose insights mean anything.
- SOURCED ([market scan](../market-scan.md)): privacy is the gap the competitors leave open; C15 makes "on the device"
  the positioning.

## Options

- **A.** Both parts of discreet mode, behind one switch in Settings.
- **B.** The alternate icon only.
- **C.** Neither, while the app has two users who know what it is.

## Recommendation

Claude's recommendation: **C for now, A if either person wants it.** With the app lock on, a phone left unlocked shows
little; the widget is the one place a habit name shows without a tap.

**Effort:** S (discreet mode)

**Revenue impact:** Low directly; it supports trust, and so conversion.

**Depends on:** nothing; the widgets (`ios/PenchantWidgets/`) have shipped.

**Needs Jack:** no. App lock and discreet mode are both free (`r2-applock`, Jack, 2026-11-06).
