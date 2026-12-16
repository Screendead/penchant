# Product ideas backlog

What is still worth building in Penchant, as of 2026-12-16. Penchant is a personal app: Jack uses it, and so does the
second person in his household. Jack decided on 2026-11-06 (`r2-privacy`): "I'm not actually going to put it on the
App Store; it's just for me." So the stages below rank ideas by what they give the two people using it. Store, legal
and payment work is parked until and unless Jack decides to sell. Security and data-safety work stays active, since
the journal holds real, sensitive data either way.

Each subdirectory is one stage, and each file is one idea. Unlike `tech-debt/`, these files are pitches: what the idea
is, why it matters (with evidence), then either the options with one recommendation (always Claude's, never a
decision) or, where Jack has decided, the decision with its date and call id. Each ends with the effort, the revenue
impact (it only matters if he sells), what it depends on, and whether it needs a call from Jack. An idea marked
**Needs Jack: yes** goes to him as a pitch before anything is built on it; one marked **no** can be built as written.

The backlog burns down by deletion. When an idea ships, its file and its line below go in the PR that ships it. When
Jack rejects one, or it becomes moot, its file goes too, and "Set aside, with reasons" below records why. Each
deletion fixes the counts. The evidence behind the market and platform claims is in [market-scan.md](market-scan.md).

**Stages** (one directory each):

- **Next** (`next/`): worth building now for the two people using it.
- **Later** (`later/`): useful, but nobody is waiting on it.
- **Waits on a paid Apple team** (`paid-team/`): needs a capability the free signing team cannot sign. Jack is not
  getting a paid team for now.
- **Only if selling** (`only-if-selling/`): store listing, legal pages, age rating, purchases, the paywall line.
  Parked with the reason in each file's Priority line; decisions already made stay recorded in them.

Effort runs S, M, L, XL.

**15 ideas: 2 next, 3 later, 1 waits on a paid Apple team, 9 only if selling. None needs a call from Jack; two need a
console step or a paid team from him.**

## Build order (Claude's recommendation, not a decision)

1. [Keep journal content out of crash reports](next/crash-reports-carry-no-content.md). S. Data safety: an
   exception's message can carry decrypted text to Crashlytics today.
2. [Harden the backend: budget alerts left](next/backend-hardening.md). S. Jack's console step; App Check is
   enforced since 2026-12-11.
3. [Finish an entry's detail: its own cost, a duration, who with, and triggers that follow the person](later/entry-detail-left.md).
   S each. Free-text trigger counts first.
4. [Read the calendar on the device: the Mac's comparison, and findings without Health](later/calendar-integration.md). M.
5. [Add a discreet mode: a neutral widget and an alternate icon](later/discreet-mode.md). S. Decided free
   (`r2-applock`); worth building only if either person wants it.

## Next (2)

- [Keep journal content out of crash reports](next/crash-reports-carry-no-content.md). S
- [Harden the backend: budget alerts left](next/backend-hardening.md). S. Needs Jack's console step

## Later (3)

- [Finish an entry's detail: its own cost, a duration, who with, and triggers that follow the person](later/entry-detail-left.md). S each. Decided (`r2-data-model`, C18)
- [Read the calendar on the device to see which events come before use](later/calendar-integration.md): the Mac and the no-Health run left. M
- [Add a discreet mode: a neutral widget and an alternate icon](later/discreet-mode.md). S. Decided (`r2-applock`)

## Waits on a paid Apple team (1)

- [Feed the insights engine from more sources on the device](paid-team/more-data-sources.md): Journaling Suggestions,
  Music, Weather, Screen Time, Spending and Focus left; every unblocked source is built. M each

## Only if selling (9)

In the order they would go if Jack decided to sell:

- [Position the app as a neutral journal for learning about yourself](only-if-selling/positioning-and-target-user.md). S. Decided (C15)
- [Keep the framing neutral, rate the app 18+, and show a disclaimer](only-if-selling/neutral-framing-and-age-rating.md). S. Decided (C16, `r2-age`)
- [Publish a privacy policy, App Privacy labels and the Health, Calendar, Reminders and location disclosures](only-if-selling/privacy-policy-and-labels.md). M. No policy for now (`r2-privacy`)
- [Build the Support, About and legal pages the listing and Settings point to](only-if-selling/support-about-and-legal-pages.md). S
- [Frame the store screenshots and add the Mac set](only-if-selling/store-icon-and-screenshots.md). S
- [Ship a signed iOS build through TestFlight, then the store](only-if-selling/ios-release-pipeline-and-testflight.md). L. Decided (C6, `r2-testflight`); needs the paid team
- [Sell the insights once: a one-time Pro unlock](only-if-selling/business-model-and-paywall.md). M. Decided (C17, `r2-pro`)
- [Add purchase, restore and an entitlement check behind one provider](only-if-selling/iap-and-entitlements.md). M. Decided (`r2-billing`)
- [Decide which trend views are Pro](only-if-selling/trend-views.md). S. Every view is built free

## Where the path stands

Built since the backlog was written on 2026-11-03, and removed from it: the on-device insights engine (with
self-experiments), Apple Health with its history and write-through, the unblocked extra sources, Calendar and
Reminders on iOS, trend views, units and cost per unit with spend, a habit's optional line (the goals idea), widgets,
Control Centre controls, Siri and Shortcuts, the Mac target with its menu bar, the app lock, Crashlytics, end-to-end
encryption, and most of the entry detail. How each works is in `docs/architecture/`.

The decided calls are in `HANDOVER.md` (rounds 1 to 34). Those that shaped this backlog: C6, C15–C19, `r2-privacy`,
`r2-age`, `r2-pro`, `r2-billing`, `r2-testflight`, `r2-applock`, `r2-data-model`, `r4-vice-cap`, `r10-analytics`.

## Set aside, with reasons

- **Content-free product analytics beyond Crashlytics** (was `v1-must-haves/crash-reporting-and-analytics.md`): moot.
  Jack chose none beyond Crashlytics (`r10-analytics` A, 2026-11-08), and the only reason to add events was pricing a
  Pro unlock. Comes back only with a decision to sell.
- **A Mac App Store listing and universal purchase** (the distribution part of the macOS target idea): moot without a
  store. The Mac app itself is built and in use.
- **A cap on the number of habits** (`r4-vice-cap`, Jack, 2026-11-06: none): with two users, a cap protects nothing.
- **A separate beta Firebase project for TestFlight** (`r2-testflight`, Jack, 2026-11-06: production, no beta
  project).
- **Pooled models across users** (option D of the insights engine): needs data to leave the device, against C15.
- **Unit conversion** between units, mg and standard drinks (option C of units and cost): rules differ by country and
  edge toward medical claims.
- **Recently played music through MediaPlayer's `lastPlayedDate`**: keeps each song's last play only, not a history;
  not worth building (`paid-team/more-data-sources.md`).
- **Harm-reduction framing, and the moderation, alcohol-only and quit-counter positionings** (C15, C16): the app is a
  neutral journal. Goals survive as a habit's optional line, now built.
- **Android, the web app and PR previews** (C6, C11): removed 2026-11-03; re-add only on a new call.
