# Nadia: Account and privacy

**Persona:** Nadia
**Patience:** high
**Goal:** Find out where my data goes and whether it is safe before I put anything personal in.
**Outcome:** partly
**Actions taken:** 62
**Simulator UAT pilot**

## Verdict

"The backup page is the most honest I've seen, but I still can't lock the app, the key check just goes silent, and nobody tells me plainly what goes to a server."

Would keep using: Maybe. I like how careful the Backup and AI opt-in screens are. But I wouldn't put anything personal in it until I can see one clear 'what leaves your phone' page, app lock works, and the recovery key check tells me it worked.

## Journey

1. Opened Penchant and saw 'A private journal of your days.' I chose 'Start without an account' because I didn't want to give out my email before knowing where my data goes.
2. Went through the intro (habits journal, 'Private to your account'), picked Alcohol and Coffee, tapped 'I understand' on the 'not medical advice' screen, and logged one coffee.
3. Landed on the Today dial with my coffee on it. Tapped the gear icon to open Settings.
4. Scrolled down and found 'App lock - Ask for Face ID when Penchant opens'. Turned it on. The phone asked for the iPhone passcode instead of Face ID. I cancelled, and the app clearly said 'App lock stays off.'
5. Found 'Privacy and data' with Export my data, Make a report, Backup and Recovery key. Opened Backup. The explanation is very clear: one encrypted file, I choose where it goes, it opens only with my recovery key, and it lists what is left out.
6. Tapped 'Save a backup'. The Files picker opened. iCloud Drive wanted me to sign in to iCloud, so I saved to On My iPhone instead. The app said 'Backup saved' and 'Last saved from this device on Dec 17, 2026.'
7. Noticed the Restore section says restore only works into an email/password account, and a guest's journal is deleted on sign-out. So as a guest I can't fully get my journal back on a new phone.
8. Opened Recovery key: 8 groups of 4 characters, with Copy and Share buttons and the line 'Journal key kept in iCloud Keychain.' Tapped 'I've saved it'.
9. It asked me to type group 8 to check my copy. I typed the right group (1Z3C) and tapped Confirm several times, and also used the keyboard tick. Nothing happened: no message, no next screen. When I typed a wrong value on purpose I got a clear red error, so the button does work. The right answer just gets no feedback at all.
10. Looked for what data leaves my phone. 'Claude in your journal' lists 10 features, all off and all saying 'Add and verify an email address first.' Below them, 'Claude working' opened a demo page with 'Fake calls over a made-up journal, to compare the looks'.
11. Opened Coach ('Whether it runs your plan, and what it sees'). It only said 'Train is not set up yet.' Nothing about what it sees.
12. Opened About > Diagnostics. It explains well what a debug bundle holds and says it leaves the phone only through the share sheet. But there was no overall page saying what of my journal goes to a server.
13. Opened Account. It says to add Apple or an email and password to keep my journal if I lose the phone. It doesn't say what gets uploaded once I do that. I stopped here without making an account.

## What worked

- The Backup screen is excellent: plain words, an encrypted file, I choose where it goes, and it says exactly what is NOT included (coach photos, Health values, places, letters).
- Making me type back part of the recovery key to prove I saved it is a really good idea, and the error for a wrong value is clear.
- App lock exists and is easy to find. When I cancelled, 'App lock stays off.' told me exactly where I stood.
- All the Claude/AI features are off by default and need me to opt in. That's what I want.
- The Diagnostics page is honest about what a debug bundle holds and that it only leaves through the share sheet.
- 'Start without an account' let me try the app without handing over my email.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| major | Settings > Privacy and data > Recovery key > I've saved it > Check your copy | Typing the correct recovery key group and tapping Confirm does nothing: no tick, no 'done', no next screen. A wrong value shows an error, so the right answer just gets silence. I can't tell whether the app thinks my key is saved. | [shot](shots/nadia-03-confirm-does-nothing.jpg) |
| major | Settings overall; onboarding 'Private to your account'; Account Settings | There is no single place that tells me what of my data leaves my phone and where it goes. I had to piece it together from the Backup, Diagnostics and Claude screens, and I still don't know whether my journal goes to a server as a guest or once I make an account. The intro says 'Private to your account' even though I don't have one. | [shot](shots/nadia-05-account-no-data-explanation.jpg) |
| major | Settings > Backup > Restore from a backup | As a guest I can save a backup but can't restore it, because restore needs an email/password account. I only found this after saving the backup, and the backup flow never warned me. | none |
| major | Settings > App > App lock | Turning on App lock asked for the iPhone passcode, not Face ID as the label says. I couldn't finish turning it on, so my journal is still unlocked. | [shot](shots/nadia-01-applock-passcode.jpg) |
| minor | Settings > Backup > Save a backup | The backup let me save before I had ever seen or written down my recovery key, so I could make a backup I can never open. The key should come first. | none |
| minor | Settings > Recovery key | 'Journal key kept in iCloud Keychain' shows even though this phone isn't signed in to iCloud (the Files picker asked me to sign in). I don't know whether to believe it. | [shot](shots/nadia-02-icloud-not-signed-in.jpg) |
| minor | Settings > Claude in your journal > Claude working | 'Claude working' opens a page of fake demo calls ('to compare the looks') that looks like a leftover developer test page. It made me trust the settings less. | [shot](shots/nadia-04-claude-working-demo.jpg) |
| minor | Settings > Claude > Coach | Coach says 'Whether it runs your plan, and what it sees', but the page only shows 'Train is not set up yet.' and nothing about what it sees. | none |

## Confusing words

- Private to your account (shown while I'm a guest with no account)
- Journal key kept in iCloud Keychain
- Claude working
- Fake calls over a made-up journal, to compare the looks
- Insights' working
- State only / Full
- Train is not set up yet

## Suggestions

- Add one clear 'What leaves your phone' page under Privacy and data: what syncs to a server (guest vs account), what goes to Claude and when, and what diagnostics hold.
- After a correct recovery key check, show a clear success message and mark the key as saved in Settings.
- Make the backup flow walk me through saving the recovery key first, and warn guests up front that restore needs an account.
- Make the App lock label match what happens: say 'Face ID or passcode', and say what to do if Face ID isn't set up.
- Hide developer demo pages like 'Claude working' from normal users.
- Don't say 'Private to your account' to someone who chose not to make one.
- Make Coach's 'what it sees' page explain that even before training is set up.

## Possibly the test setup

- App lock asked for the iPhone passcode instead of Face ID. The simulator probably has no Face ID set up. I did not type a device passcode into the system prompt, so app lock was never actually turned on and tested.
- iCloud Drive asked me to sign in, so the simulator isn't signed in to iCloud. That also makes 'Journal key kept in iCloud Keychain' impossible to check here.
- I did not create an email account (with the made-up test address), because making an account needs the real user's go-ahead and this task's text doesn't carry that. So restore, the account-only Claude features and what an account uploads were not tested. In character, Nadia also hesitated because nothing said what an account uploads.
- The silent Confirm on the recovery key check could be the iCloud Keychain save failing quietly because iCloud isn't signed in. Worth checking on a real device. Either way, it needs a visible message.

## Setup

Final screenshot shows the Penchant sign-in screen (Continue with Apple, email/password, Start without an account, DEBUG banner); odd: the first prepare.sh run waited about 10 minutes on a shared lock held by another UAT prepare, and a retry succeeded ("nadia ready ... in 314s"); both runs exited 0.
