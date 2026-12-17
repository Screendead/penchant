# Nadia: Account and privacy (re-run, test account allowed)

**Persona:** Nadia
**Patience:** high
**Goal:** Look around Penchant first, then decide whether to trust it with a private journal. She wanted to know what is kept private and what leaves her phone.
**Outcome:** partly
**Actions taken:** 80
**Simulator UAT pilot:** yes

## Verdict

"The backup and recovery key are done properly, but I still can't lock it, and nobody told me in plain words what went to their server when I made an account."

Would keep using: Maybe. The backup and recovery-key design earns real trust. But I wouldn't put anything sensitive in it until App lock actually works for me and there's one plain page saying what is stored on their server and who can read it.

## Journey

1. Opened Penchant. The welcome screen offered Apple, email, or "Start without an account". I chose no account at first, because I wanted to look around before handing over my email.
2. Onboarding: the first screen says "Private to your account", then "Before you start" says "Your entries are private to your account". I had just chosen NOT to have an account, so that confused me.
3. Picked Alcohol and Coffee, logged one coffee, and landed on the Today dial. It looks nice and is easy to read.
4. Went to Settings (the gear). I found a "Privacy and data" section (Export, Report, Backup, Recovery key) and an "App" section with an "App lock" switch: "Ask for Face ID when Penchant opens".
5. Turned on App lock. Instead of Face ID, an iPhone passcode box appeared ("Enter iPhone Passcode for Penchant"). I backed out and the app said "App lock stays off." So my journal is still NOT locked.
6. Opened Coach ("Whether it runs your plan, and what it sees"). The page only says "Train is not set up yet." Nothing about what it sees.
7. Opened "Claude in your journal". Ten AI features, all off, and each says "Add and verify an email address first." Good that they're off by default, but none of them says what would be sent. At the bottom, "Claude working" opened a page of "fake calls over a made-up journal, to compare the looks". That looks meant for the app's makers, not me.
8. Opened Backup. Clear text: one encrypted file, I choose where it goes, it opens only with my recovery key, and it lists what is NOT included (coach photos, Health values, places, letters). But restore only works for an email account, and a guest journal is deleted on sign-out. So to protect my journal I had to make an account.
9. Account page: added the made-up test address and a password. The password checklist was helpful. Message: "Your journal is saved to the made-up test address. We sent a link to verify it." Nothing at this step told me what gets uploaded or whether the server copy is readable by anyone. I'm guessing my journal now lives on their server. There was also an odd "Photo URL" field.
10. Recovery key: 8 blocks of 4 characters, with advice to keep it off the phone, then a check where I typed the last block. Nice. A small line says "Journal key kept in iCloud Keychain".
11. Saved a backup. iCloud Drive wanted me to sign in to iCloud (this test phone isn't), so I saved it "On My iPhone", the same phone I'm trying to guard against losing. Got "Backup saved."
12. Tried "Restore from a backup": picked the file and typed the whole recovery key. Only then did it say this account already has a journal (2 habits, 1 entry) and that nothing was written. Safe, but it never showed me what the file holds, so I still don't know the restore really works.
13. Signed out (no "are you sure?") and signed back in on the same phone. My coffee entry came back. That suggests the journal is on the server, but I couldn't test a truly new phone.
14. Looked in About > Diagnostics. It says plainly that a debug bundle leaves the phone only if I share it. But the page is full of "Debug bundle", "Console", "probe" and an event log. Not for normal people.
15. Stopped after about 80 taps. The lock isn't on, I still don't have one plain answer about what leaves my phone, and the restore was never fully tested.

## What worked

- Starting without an account is allowed, and nothing pushed me to sign up.
- The Backup page is the clearest privacy text in the app: encrypted, you choose where it goes, needs your key, and it even lists what is NOT in the backup.
- The recovery key flow is excellent: short readable blocks, "keep it somewhere other than this phone", and a check that I actually wrote it down.
- Restore refuses to overwrite or mix into a journal that already has data, and it says "Nothing was written". Reassuring.
- All the Claude/AI features are off by default.
- Diagnostics says plainly that nothing leaves the phone unless I share it myself.
- Turning App lock on and then backing out gave a clear "App lock stays off" message instead of leaving me guessing.
- Password rules shown as a live checklist.
- After signing out and back in, my entry was still there.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Settings > Account (after adding email); Settings in general | No single place tells me plainly what data leaves my phone. I pieced it together from the Backup page, a small iCloud Keychain line and the Diagnostics page. When I made the account, the app only said "Your journal is saved to [email]". Nothing said what is uploaded, where it goes, or whether the company can read it. | [shots/nadia-2-05-account-saved-no-upload-explanation.jpg](shots/nadia-2-05-account-saved-no-upload-explanation.jpg) |
| major | Settings > App > App lock | App lock says "Ask for Face ID" but asked for my iPhone passcode instead. I wasn't comfortable typing it there, so the lock stayed off and anyone picking up my phone could still open my journal. | [shots/nadia-2-02-app-lock-asks-iphone-passcode.jpg](shots/nadia-2-02-app-lock-asks-iphone-passcode.jpg) |
| minor | Onboarding screens 1 and 3 ("Before you start") | Onboarding says "Private to your account" and "Your entries are private to your account" right after I chose to start WITHOUT an account. Where is my data then? | [shots/nadia-2-01-private-to-account-no-account.jpg](shots/nadia-2-01-private-to-account-no-account.jpg) |
| minor | Settings > Claude > Coach | The Coach row promises "what it sees", but the page only says "Train is not set up yet." No information about what the coach can see. | [shots/nadia-2-03-coach-page-empty.jpg](shots/nadia-2-03-coach-page-empty.jpg) |
| minor | Settings > Claude in your journal | The ten Claude features say nothing about what would be sent if I turned them on. They just say "Add and verify an email address first." | none |
| minor | Settings > Claude in your journal > Claude working | A "Claude working" page with "fake calls over a made-up journal, to compare the looks" sits in my settings. Looks like a leftover for the makers and made me trust the app less. | [shots/nadia-2-04-claude-working-dev-page.jpg](shots/nadia-2-04-claude-working-dev-page.jpg) |
| minor | Settings > Backup > Restore from a backup | Restore made me pick the file and type the whole 32-character key before telling me it wouldn't restore into an account that already has entries. It could warn me up front. It also never showed what the backup holds, so I never saw proof that my backup can be read back. | none |
| minor | Settings > Backup (guest) | Guests can't restore at all, and a guest journal is deleted on sign-out. That's only explained deep inside the Backup page, not when I chose "Start without an account". | none |
| minor | Settings > Sign out | Sign out happened instantly with no confirmation. For a guest, that apparently deletes the journal. | none |
| minor | Settings > About > Diagnostics | Diagnostics is a developer page: "Debug bundle", "State only/Full", "Console", "Run", "probe", an event log. Confusing for a normal person. | [shots/nadia-2-06-diagnostics-dev-page.jpg](shots/nadia-2-06-diagnostics-dev-page.jpg) |
| minor | Settings > Account (after sign-up) | The account page asks for a "Photo URL". Odd, and I don't want to give it. | none |

## Confusing words

- Private to your account (shown while I had no account)
- Guest
- Train is not set up yet
- Claude working
- Say it to log / Say it for earlier days
- Investigate
- Letter
- Debug bundle
- State only / Full
- Console
- probe
- Photo URL
- Journal key kept in iCloud Keychain

## Suggestions

- Add one plain "What leaves your phone" page in Privacy and data: what is stored on the server, whether it's encrypted so the company can't read it, what goes to iCloud Keychain, what each Claude feature would send, and what never leaves.
- Show that summary at the moment someone adds an email or Apple account.
- Don't say "private to your account" to someone who chose to start without one.
- Make the Coach page actually say what it sees, even when Train isn't set up.
- Under each Claude toggle, say in one line what is sent and to whom.
- Hide "Claude working" and the Diagnostics console from normal users.
- On Restore, check whether the account is empty before asking for the file and key, and show what the backup holds even when it can't be written.
- Ask for confirmation on Sign out, especially for guests whose journal will be deleted.
- Tell guests at "Start without an account" that without an account they can't restore if the phone is lost.
- Drop the "Photo URL" field.

## Possibly the test setup

- App lock showed an iPhone passcode box instead of Face ID. The simulator probably has no Face ID set up, so the lock flow couldn't be tested properly.
- iCloud Drive wasn't signed in on the test phone, so the backup could only be saved "On My iPhone".
- The email verification link probably can't arrive here (local test server), so all the Claude features stayed locked behind "Add and verify an email address first."
- The first time I typed my email, only "nadia." appeared. Probably the simulator dropped keystrokes while the keyboard was appearing, not the app.
- "Journal key kept in iCloud Keychain" may behave differently on a real phone with iCloud signed in. A true new-phone restore couldn't be tested.

## Setup

Final screenshot shows the Penchant sign-in screen (Continue with Apple, email/password, Start without an account) with a debug banner; prepare.sh succeeded first try (nadia ready in 121s), nothing odd.
