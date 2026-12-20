# Server side (Cloud Functions)

`functions/index.js` holds two scheduled functions and eight callables, plain CommonJS on Node 22,
firebase-functions v2.

## Callables

| Callable | Feature | Doc |
| --- | --- | --- |
| `readNote` | Note reader, Follow-up question | `claude-features.md` |
| `tidyTags` | Tidy my tags | `claude-features.md` |
| `writeWeekly` | Weekly review in words | `claude-features.md` |
| `writeLetter` | Letter | `claude-features.md` |
| `readEntries` | Say it to log, now and earlier days | `claude-features.md` |
| `askJournal` | Ask your journal | `ask-and-analyst.md` |
| `investigate` | Analyst | `ask-and-analyst.md` |
| `coachTalk` | Train's coach | `training.md` |

Every callable:

- requires sign-in and a valid App Check token: `unauthenticated` without (`enforceAppCheck`,
  https://firebase.google.com/docs/app-check/cloud-functions);
- refuses a guest or unverified account with `permission-denied` before its cap and any model call
  (`requireVerified` over `verifiedCaller` in `functions/caller.js`): it needs a true `email_verified` claim, or an
  `apple.com` entry in the token's `firebase.identities`, since an email account that links Apple keeps its own
  unverified address while Firebase counts every Apple ID's email as verified (firebase.google.com/docs/auth/users);
- answers `failed-precondition` until the Anthropic workload identity federation is configured (`configuredClient`;
  repository variables that `functions.yml` writes to `functions/.env.screendead-vice-tracker` at deploy);
- takes one from its own `DailyCap` (`functions/note_reader.js`): a count per uid held in memory per instance,
  cleared when the UTC date changes. A cap is therefore approximate (each of up to two instances counts alone, and a
  cold start forgets) and resets at midnight UTC. Over the cap it logs `daily_cap` and refuses.

They share `maxInstances: 2`, 15 s, 256 MiB and the `note-reader@` service account, except: `tidyTags` 30 s;
`readEntries` 50 s; `askJournal` 60 s; `investigate` 120 s and 512 MiB (one step, inside the app's 130 s wait);
`writeLetter` 220 s and 512 MiB (its Anthropic client times out at 200 s, inside the app's 240 s); `coachTalk` 360 s
and 1 GiB. `coachTalk`'s 360 s is the length a week of meals needs (other turns end at their own budgets inside it);
its memory is for photos: one turn with six of the largest peaks at 244 MiB and twelve at once at 642 MiB, measured
with `node functions/tools/coach-photo-memory.js <turns>`.

## monthlySummaries

03:00 UTC on the 1st. Writes `summaries/{uid}` for every user owning a vice:
`{computedAt, windowDays: 90, vices: {viceID: {typical, count}}}`, the median positive quantity of their last 90 days
of activities and how many entries it covers (`functions/summary.js`, the same median as `typicalQuantity` in
`lib/data/dial_layout.dart`).

- It reads only `viceID`, `quantity` and `createdAt` (the paging cursor), never a name or unit, which are sealed;
  amounts and times stay plaintext for it (Sealed fields, `sealing-and-backup.md`).
- Per user, one paged query on the existing (`ownerID`, `createdAt` desc) index, capped at 20,000 entries; writes go
  in batches of 400. It deletes the summary of any uid owning no vice (a deleted account keeps its summary until the
  next run).
- Rules let the owner read `summaries/{uid}` and nobody write it; the Admin SDK bypasses them.

On the device `habitSummaryProvider` (`lib/providers/habit_summary_provider.dart`) follows the provider chain, and
`storedTypicalsProvider` gives each habit's typical (absent while loading, failed or never written) to:

- Today's and Trends' `DayDial` (`lib/vice_tracker.dart`, `lib/trends/trends_day.dart`);
- the amount step of the amount fields and the habit form (`AmountFields.stepFor`, `lib/widgets/amount_fields.dart`,
  `lib/vice_form.dart`);
- the time dial (`lib/widgets/time_dial.dart`);
- Say it's "Far above your usual", shown when an amount is over three times the typical
  (`lib/say_it/entry_words_page.dart`).

## eraseAllowance

The Swift app's account erase calls it after deleting `keys/{uid}`; it deletes `allowances/{uid}`, which no client may
delete, and refuses (`failed-precondition`) while the key still exists, so it cannot reset a day's allowance
(`functions/coach_turn/erase.js`).

## dailyOrphanCleanup

04:30 UTC (`functions/cleanup.js`). Finds the Firestore documents of guest Auth users that Firebase's
anonymous-account clean-up deleted after 30 days, across `OWNED_COLLECTIONS` (which must match
`Account.deletedCollections`), plus `keys`, `summaries` and the coach's `allowances` by uid. It runs dry while `DELETE_ORPHANED_DATA` is false.

- A uid is deleted only when two runs at least 20 hours apart (`MIN_RUN_GAP_MS`) both found it missing from Auth. A
  run sooner than that after the last (the scheduler can fire a job twice) confirms nothing and keeps the stored
  state (`{candidates, scannedAt}`, at most 5,000 candidates; any past that are picked up once those before are gone).
- Household members count as owners (households carry no `ownerID`): a confirmed uid is removed from each household's
  `members` with its `keys/{uid}` and `summaries/{uid}`, and a household it leaves empty is deleted whole
  (`recursiveDelete`) with its invites (`leaveHouseholds`). A cut-short pass leaves the uid in `members`, so the next
  run's member scan finds it again. The rules never let a client leave a household empty.
- Each run also deletes invites past their expiry, which no client can list (the last member out leaves its live
  ones), and households whose document is gone but whose subcollections stay (the frozen app's dissolve leaves the
  Swift app's `eveningSpans` and `mealExtras`), found by `listDocuments`; both counts go in the log under `counts`.
  Removing a confirmed uid from a household also deletes its `eveningSpans/{uid}`.

## Regions

Every function, callable and scheduled, runs in London alone (`REGION` in `functions/index.js`, `europe-west2`),
which is where the app calls (`functionsRegion`, `lib/account/claude_access.dart`); older builds that call
`us-central1` get no answer. CI's deploy refuses to delete a function, so taking a region or a function away needs its
production copy deleted by hand first. A region's first deploy can fail some builds, which start before Google has
made its image store: run it again. It also needs its own image clean-up rule (`functions.yml` sets London's).
Firestore is in `eur3` (Belgium and the Netherlands) and its location can never be changed. Anthropic offers no
European or UK processing on its own API (`inference_geo` is `us` or `global`).
