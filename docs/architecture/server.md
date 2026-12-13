# Server side (Cloud Functions)

**Server side.** Two scheduled functions in `functions/index.js`, and the callables `readNote` (Note reader,
Follow-up question), `writeWeekly` (Weekly review in words), `askJournal` (Ask your journal), `investigate` (Analyst),
`writeLetter` (Letter), `tidyTags` (Tidy my tags), `readEntries` (Say it to log, now and earlier days), and `coachTalk`
(Train's coach, 360 s and 1 GiB (the length a week of meals needs; other turns end at their own budgets), each turn held to its own budget inside it; `training.md`), each requiring
sign-in, a valid App Check token (`unauthenticated` without; `enforceAppCheck`, https://firebase.google.com/docs/app-check/cloud-functions)
and a verified, non-guest account (`permission-denied`; `verifiedCaller` in `functions/caller.js`: a true
`email_verified` claim, or an `apple.com` entry in the token's `firebase.identities`, since an email account that links
Apple keeps its own unverified address while Firebase counts every Apple ID's email as verified,
firebase.google.com/docs/auth/users), answering `failed-precondition` until the Anthropic federation is set, with its own `DailyCap`, and sharing
`maxInstances: 2`, 15 s, 256 MiB and the `note-reader@` service account (`writeLetter`: 220 s and 512 MiB, its client a
200 s timeout, inside the app's 240 s). `coachTalk`'s memory is for photos: one turn with six of the largest peaks at
244 MiB and twelve at once at 642 MiB, measured on a Mac with `node functions/tools/coach-photo-memory.js <turns>`. `monthlySummaries` (03:00 UTC on the 1st;
`r8-bead-size`) writes `summaries/{uid}` for every user owning a vice: `{computedAt, windowDays: 90, vices: {viceID:
{typical, count}}}`, the median positive quantity of their last 90 days of activities and the entries it covers
(`functions/summary.js`, same median as `typicalQuantity` in `lib/data/dial_layout.dart`). It reads only `viceID`,
`quantity` and `createdAt` (the paging cursor), never a name or unit, which `r2-e2ee` seals; amounts and times stay plaintext for it (Sealed fields, `sealing-and-backup.md`).
Per user, one paged query on the existing (`ownerID`, `createdAt` desc) index, capped at 20,000 entries; writes go in
batches of 400; it deletes the summary of any uid owning no vice (a deleted account keeps its summary until the next
run). Rules let the owner read `summaries/{uid}` and nobody write it; the Admin SDK bypasses them. `habitSummaryProvider`
(`lib/providers/habit_summary_provider.dart`) follows the provider chain; `storedTypicalsProvider` gives Today's and
Trends' `DayDial` each habit's typical, or none while loading, failed or never written. `dailyOrphanCleanup` (04:30
UTC, `functions/cleanup.js`) finds the Firestore documents of guest Auth users that Firebase's anonymous-account
clean-up deleted after 30 days; it runs dry while `DELETE_ORPHANED_DATA` is false (HANDOVER.md). Household members count
as owners (households carry no `ownerID`): a confirmed uid is removed from each household's `members` with its
`keys/{uid}` and `summaries/{uid}`, and a household it leaves empty is deleted whole (`recursiveDelete`) with its
invites (`leaveHouseholds`). Each run also deletes invites past their expiry, which no client can list (the last
member out leaves its live ones); the count goes in the log under `counts`. A household is never left empty by the
rules, and a cut-short pass leaves the uid in `members`, so the next run's member scan finds it again.

**Regions.** Every function, callable and scheduled, runs in London alone (`REGION` in `functions/index.js`,
`europe-west2`), which is where the app calls (`functionsRegion`, `lib/account/claude_access.dart`); a build from before
2026-12-10 calls `us-central1` and gets no answer. CI's deploy refuses to delete a function, so taking a region or a function away needs its
production copy deleted by hand first. A region's first deploy can fail some builds, which start before Google has
made its image store: run it again. It also needs its own image clean-up rule (`functions.yml` sets London's).
Firestore is in `eur3` (Belgium and the Netherlands) and its location can never be changed. Anthropic offers no
European or UK processing on its own API (`inference_geo` is `us` or `global`).
