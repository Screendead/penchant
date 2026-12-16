# Sealed fields, the key service, sealed device files and backup

**Sealed fields** (`r2-e2ee`). A vice may hold its content fields (`name`, `unit`, `category`, `unitLabel`,
`unitSingular`, `costPerUnit`, `currency`, `lineAmount`, `linePeriod`) in one `sealed` bytes
field instead: the `lib/crypto/sealer.dart` envelope (`version | nonce | ciphertext | tag` around JSON padded to
64/256/1024/4096 bytes), the document path as associated data, so only the user's key opens it, only on that document.
An activity seals its content (`triggers`, `urge`, `note`, `zone`, `writtenAt`, `loggedVia`); `quantity`, `amount`, `createdAt`, `viceID`, `ownerID` stay plaintext (Jack,
2026-11-06: a server job aggregates amounts), and `monthlySummaries` reads only `viceID`, `quantity` and `createdAt`. A vice's
`ownerID`, `createdAt` and `archived` stay plaintext, so queries, indexes and `count()` are unchanged. A new content
field joins `contentFields` (`lib/data/sealed.dart`) and the rules' `sealedAlone` and `changedContent` calls, unless
the rules' create and update key lists refuse it in plaintext, as they do an activity's fields after `triggers`.
Rules refuse a create without `sealed` or with content beside it (Jack, 2026-11-09, `plaintext-creates` C), bound
`sealed` to 30 to 4125 bytes, refuse removing it, still let legacy plaintext documents be read and edited, and let an
update convert one by setting `sealed` and deleting the plaintext fields (a deleted field is an affected key). They
cannot read sealed content, so there `lib/data/limits.dart` is the only guard. The envelope binds the
document path only: an entry's plaintext time, quantity and habit, a vice's `archived`, and a roll-back to an older
`sealed` value are not detected, an accepted limit (Jack, 2026-11-11, round 14 `tamper` A).

`lib/data/sealed.dart` holds `FieldSealer` (sole implementation `lib/crypto/journal_field_sealer.dart`),
`sealerProvider` (null while no key exists: `TrackerWrites.canCreate` is false and `addVice`/`recordActivity` throw, so
every create path checks it first, says the journal key has not loaded and keeps the input; onboarding's Continue
waits; widget logs stay queued; updates stay plaintext. `e2eeEnabled` in `lib/crypto/e2ee_enabled.dart` is true, and
turning it off would strand every sealed journal and leave nothing creatable) and `SealedOpener`, run by each query
provider over its snapshots (`asyncMap`) and by the export. It never throws: a document that will not open parses as
`locked`, with a placeholder name and default content, reported once per listener. Listeners open a snapshot inside
`SealedOpener.snapshot` (or `openSnapshot`, which opens every document at once): an `EnvelopeMemo` keeps what each
envelope of the previous snapshot opened to, keyed on its seal context and every byte of the envelope, so only changed
documents are opened again (one of a 50-item kitchen, none on a metadata-only acknowledgement), and drops what a
snapshot no longer holds. A reseal draws a fresh nonce, so an edit from another device never matches. Opens outside
`snapshot` (one-off reads, the export) are never remembered; a memo lives and dies with its listener's opener, one per
key. Household listeners do the same through `HouseholdShelfOpener` (`household_service.dart`). With a sealer, `TrackerWrites`
reseals all content on a vice update (`updateVice` takes the `Vice`, refuses a locked one), seals every new activity,
even without triggers, and reseals an activity update only when its triggers, urge or note change, sealing the whole
`ActivityContent` again (`ViceActivity.content` with the answers changed, or after a log `cachedContent`, the
device's copy, so `zone`, `writtenAt` and `loggedVia` survive; the editor never sends a locked entry's content).
Without a key only a legacy entry's triggers may change, in plaintext (`canWrite`); anything else fails as a refused
save. A locked vice counts as `categoryStored`; `fillViceCategory` skips sealed vices. `SentWrite.fields`
holds only plaintext fields, since the envelope does not exist yet when the write is handed back. Tests override
`sealerProvider` with `test/fake_sealer.dart` (real envelope, fixed key). First-launch sealing
(`lib/crypto/plaintext_migrator.dart`) uses the same conversion: once `sealerProvider` has a key and `offlineProvider`
says online, once per uid and app version, it pages each collection with content fields from the server and seals each
document lacking `sealed`, so the next run finishes a cut-short one.

The key service (`lib/crypto/key_service.dart`; `keyServiceOverrides` in `lib/crypto/key_wiring.dart` wires it, and
`startApp` passes them to its `ProviderScope`) supplies `sealerProvider` and the three recovery-key providers, each
inert while `e2eeEnabledProvider` is false. `KeyService.resolve(uid)` yields the keychain key at once (`KeyStore`,
synchronizable, this-device fallback), then checks it against `keys/{uid}` from the server: `keyID` (16 bytes of
SHA-256 over the key, base64url), `wrapped` (the key sealed under the recovery key, 61 bytes), `createdAt`, and the
account-wide `saved` and `cardDismissed` flags; the rules let only the owner touch it and fix that field set. With no
key anywhere it makes one, saves it to the keychain, then creates the record in a transaction, so of two racing
devices the loser adopts the winner's record and asks for its recovery key. A `keyID` that differs from the keychain's
locks the journal behind `RecoveryKeyGate`'s recovery-key entry. No key here (`KeyNeedsRecovery.otherKeyHere` false)
locks it behind the gate's waiting page instead, since iCloud Keychain may deliver the key after the first look (`RecoveryKeyWaitingPage`): rechecks keep reading
the keychain and the right key opens it with nothing typed; after 2 minutes (`slowAfter`) it adds "Still waiting.
iCloud Keychain can take a while; you can enter your recovery key instead."; "Enter recovery key instead" leads to
entry. Copying the recovery key goes through `SecretClipboard` (`lib/journal_key/secret_clipboard.dart`, native
`SecretPasteboard`), never a plain clipboard write: on iOS a local-only pasteboard item expiring after 2 minutes; on
macOS, which has no local-only item, Universal Clipboard still carries it, marked concealed and transient and cleared
after 2 minutes if still there. The gate also holds every route while
`journalKeyPendingProvider` says no key is here and the server has not answered. Offline with no key: `KeyUnknown`, no
gate, nothing creatable; each recheck (every 5 s and on resume) reads the keychain and asks the server again.
`StoredKey.location` and `syncRefusal` (the keychain's status code alone, for a refused synced lookup or write)
reach the Recovery key page through `RecoveryKeyStatus`, which says where this device keeps the key; a this-device
key stays one. `deleteAccount` deletes the record. Device files holding journal content, findings or
Health-derived values are sealed too (`lib/crypto/sealed_files.dart`): `Caches/sealed/<uid>/`, each file through
`Sealer.sealFile` (a 4-byte length prefix, padded to a power of two from 4096; the field envelope is unchanged) with
`device-file/v1/<uid length>:<uid>/<name>` as associated data. `sealedFilesProvider` is null while nobody is signed in or no key is
loaded, and then nothing is read or written; a file that will not open is deleted and read as absent. A user's first
use deletes other users' folders; each launch deletes the plaintext `health-daily.json` of earlier builds; sign-out and deletion clear
it all. In it: `health-daily` (the Health daily store) and `samples-<random>` (one settled hours-after span each, steps over the nights Health lacks among them,
`lib/insights/health_sample_cache.dart`; random names, since spans follow use times), `last-report` (the last
Insights view with a computed report, `lib/insights/last_report_file.dart` over `report_codec.dart`; a cold open with
no view in the session shows it, updating, until the fresh one lands; raise `insightsViewFormat` with any change to
the report's types), and `places` (Places' visits and names, which nothing can read again: Caches being emptied
restarts them). Under Application Support (`keptForUser`, same layout) are `experiment` and `call-it` (`insights.md`),
`chapter-names` (Chapters' names, `insights.md`; neither calls nor names are in a backup yet) and `diag-events`, the event
log (`diagnostics.md`), which holds codes and ids only but is sealed all the same. A Full debug
bundle (Jack, 2026-12-15: a plain file) is journal content in plaintext, staged in the temporary directory only while
the share sheet sends it and removed after (`diagnostics.md`). The Swift-written
`Caches/health-sync.json` (anchors and changed days, no values) stays plaintext. Most of `integration_test/` pumps `e2eApp()` (`integration_test/support.dart`):
`MyApp` sealing with `e2eSealer`, a fixed-key `FakeSealer`, and the first-launch migrator off so it cannot seal a test's
legacy documents midway; legacy plaintext goes in past the rules (`createBypassingRules`). Files launching through
`startApp` (`smoke_test.dart`) seal with the real key. `storedContent` and `storedViceID` open sealed
documents with either key.

**Backup.** Settings > Privacy and data > Backup, beside Recovery key, both shown only while sealing is on (`BackupPage`,
`lib/backup/backup_page.dart`, route `/settings/backup`) saves one file through the system's save panel and restores
one into an empty account; Today's `BackupOfferCard` offers it monthly (once the recovery key is saved and a month old,
no backup or dismissal on this device in 30 days, dates per uid in shared_preferences), never a notification. Format:
`docs/backup-format.md` (`lib/backup/backup_file.dart`): magic, version, a plaintext header (creation time, source
uid, and `keys/{uid}`'s `keyID` and 61-byte `wrapped`), one `Sealer.sealFile` envelope under the journal key with
everything before it as associated data, a SHA-256 trailer; the body holds every document of `Account.ownedCollections`
as the server holds it, envelopes unopened. `makeBackup` (`lib/backup/backup_service.dart`) reads through
`Account.fetchStored` (pending writes first, server only) and opens the file again with the device's recovery key
before the save panel sees it. `backupKeyProvider` (from `keyServiceOverrides`) is null until a key is checked against
its record. Restore (`lib/backup/restore.dart`) never stores or adopts the backup's key: `planRestore` opens each
envelope with it at the original path and re-seals the fields whole under the signed-in account's key at the new path
(deterministic ids, `viceID` remapped, `ownerID` rewritten, `createdAt` kept, `updatedAt` the server's), legacy
plaintext sealed as the migrator would; `runRestore` refuses (`AccountNotEmpty`) unless every owned document is one this
backup writes, then writes vices first and activities and urges 20 a batch (the rules' 20 access calls per batch),
skipping what is there, so a cut-short run finishes on the next. A collection restore does not know refuses the file;
`test/restore_test.dart` fails when `ownedCollections` gains one. Guests are refused. The native panels are
`BackupFiles` in `ios/Runner/AppDelegate.swift` (export from a tmp folder removed on close; open in place) and
`macos/Runner/MainFlutterWindow.swift` (`files.user-selected.read-write`). `integration_test/backup_test.dart` saves and
restores on the emulators.

**Mood.** `moods` (`mood.md`) is born sealed in the field envelope; backup carries it whole and restore reseals it
like a check-in, renaming inside the envelope the entry it was made from and its `habit:` about tags
(`_Renames.mood`); the export adds a moods CSV.

**Train.** `trainingProfiles` and `trainingSessions` are born sealed (`bornSealedCollections`); their content is read
only by `lib/data/training.dart`. Restore writes the profile under the destination uid, since the rules fix its id.
`coachState/{uid}` (one file envelope, plaintext `rev`) and `coachMessages` (field envelopes) are born sealed too and
are in `Account.ownedCollections`, so deletion, backup, export and restore cover them. Restore reseals the state at the
destination path with `rev` 1 and renames each verdict's and commendation's `messageId` to the restored message's id
(`restoredStateBytes`); a state the backup's key cannot open is skipped under "earlier key". A state that will not
open on the device shows as blank, and every write to it is refused (`unreadable`) rather than replace what another
key wrote, so "Start a new journal" deletes the state and every coach message (`CoachStore.forget`, not awaited:
offline it waits for the connection), with every meal, photo, weigh-in, kitchen item, meal plan and food shop. `meals` and `coachPhotos` hold the file envelope too
(`fileEnvelopeCollections`; a photo's opens as bytes under `jpeg`), as do `weighIns` (`food-and-kitchen.md`, Weigh-ins), which
backup and restore carry like meals, re-sealed unchanged at the new id; the export adds a weigh-ins CSV. `kitchenItems` and `mealPlans`
(`docs/fitness/coach-kitchen.md`) are file envelopes carried the same way, each keeping its `createdAt` (a plan's is its
Monday); the export adds a kitchen CSV and gives the plans in the JSON. A plan's shopping list `ticks`, a second
envelope bound to `mealPlans/{id}/ticks`, are left behind by restore (create never takes them, and the context names the
old id) and reach the export JSON still sealed, as base64. `dependents` (the children a household cooks for) are carried
like the kitchen, opened in the export JSON; a household's go to `penchant-household-children-*.json`. `foodSpend` (`data-model.md`, Food spend) is carried like
the kitchen, and the export adds a food spend CSV. A backup leaves `coachPhotos` out
(`Account.leftOutOfBackup`), since it is built, sealed and checked in memory; restore then drops the album and renames the
meal each undo names. A tap's meal takes its entry's new id (`restoredID('activities', …)`), and the habits and entries
that items, saved foods, usuals, unshared habits and undos name are renamed with them (`_Renames`); one the backup lacks
stays a name of nothing. The export writes each photo as a JPEG file. Photo documents are read 10 to a page.

**The household key** (`lib/household/household_key.dart`; `docs/design/household.md`). Two members' shared documents
are sealed with a third key, 32 random bytes made by the household's creator, through the same `Sealer`
(`HouseholdOpen.sealer` is a `JournalFieldSealer` over it), with the document's full path
(`households/{hid}/kitchenItems/{id}`) as the context. The server never holds it: each member keeps it at
`households/{hid}/keys/{uid}` wrapped under their own journal key, bound to the household and the member, so whatever
restores the journal key opens the household. A new member receives it in an invite sealed under a 128-bit one-time
code (the recovery key's format, shown as a QR or typed), bound to the household; after joining it compares the key's
`keyID` with the household's, read by id (the listened members query can miss a membership that just landed), and
leaves only on a real mismatch. "Start a new journal" leaves the wrap unopenable (`HouseholdLocked` `wrap_wont_open`)
until the other member shows a code again and this phone re-wraps. When one member remains after a join, their phone
moves the household to a fresh key and an id derived from their journal key, so the one who left, who kept the old key,
opens nothing written after. `householdJournalKeyProvider` is the only reader of the journal key itself outside the key
service. A member's summary (`summaries/{uid}`) is a file envelope of its JSON under the household key, bound to its
path (`householdSummaryContext`), written only by that member's phone (`lib/household/household_summary.dart`); a
summary read from the other phone is parsed into bounded types before anything of it reaches that phone's coach.

**The household in a backup, restore and export** (`lib/household/household_lifecycle.dart`). `Account` reaches the
household through `AccountHouseholds` (`ServiceAccountHouseholds` over `HouseholdService` and the journal key; household
documents have no `ownerID`). A backup (format 2) carries, per household this device can open (two while a move is
unfinished, the fresh one first), the member's own wrap and summary envelope and every document of all five shelves as stored (kitchen items, meal
plans, children, batches and settings),
envelopes unopened; never the other member's summary. `makeBackup`'s self-check counts them too. Restore unwraps the
household key with the backup's journal key and source uid, opens each document at `households/{hid}/{shelf}/{id}`, and
lands a kitchen item, plan or child in the restored account's own `kitchenItems`, `mealPlans` or `dependents`
(`settings` stays with the household; batches, below), sealed again under its key at an id from
`restoredID('households/{shelf}', …)` (so a document both households of a move hold lands once, and never at a
personal document's id, except a document the member brought in (`broughtInDocId`), which lands over the own document
it came from, and an own kitchen item the household no longer holds stays out once `settings/broughtIn` lists the
member); it never re-joins (the uid is new and the other member's copy newer), and a wrap or document
that will not open counts under "earlier key". The household's `batches` join the restored coach state's saved foods
instead, over an own food of the same name. The export adds a household kitchen CSV, a meal-plans CSV (one row per planned meal), the household's batches (`penchant-household-batches-*.json`), its children (`penchant-household-children-*.json`) and the member's own summary as JSON.
