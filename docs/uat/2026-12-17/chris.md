# Chris: Account and privacy

| | |
|---|---|
| Persona | Chris |
| Patience | Medium |
| Goal | Back up the journal and find out how to move it to a new phone |
| Outcome | Partly: backup saved and recovery key checked, but unsure whether they were needed or what to do on the new phone |
| Actions taken | 24 |
| Simulator UAT | 2 |

## Verdict

"I've got a backup and the key's written down, so I think I'm safe. But I still don't know if I needed any of that, or if signing in on the new phone would have done it."

Would keep using: Yes. The backup worked and the key check made me feel looked after, but I'd want one clear 'moving to a new phone' guide so I'm not guessing.

## Journey

1. On the Today screen I tapped the gear at the top right. The first tap did nothing. The second one opened Settings.
2. I scrolled down and found 'Privacy and data' with Export my data, Make a report, Backup and Recovery key. 'Backup' looked like what I wanted.
3. The Backup screen explained it: one locked file with all my habits and entries, saved wherever I pick, and it only opens with my recovery key. It also says some things are left out: coach photos, Health values, places, letters.
4. I tapped 'Save a backup'. The button said 'Preparing...' for about 15 seconds with no progress shown, then the iPhone's save-file window opened.
5. I wanted iCloud Drive so the file would be there on the new phone, but it asked me to sign in to iCloud. I went back and saved it to 'On My iPhone' instead. The app showed 'Backup saved.' and 'Last saved from this device on Dec 17, 2026.'
6. The backup screen told me the key was under Settings > Account > Recovery key. I found it under Privacy and data instead. It showed 8 blocks of four characters with Copy and Share buttons, and I wrote them down.
7. I tapped 'I've saved it'. It asked me to type the last block to prove I had a copy. I typed it and got 'Recovery key checked'.
8. I opened Account to see whether signing in on the new phone brings everything back. That page only has my name, email, Sign in with Apple and Delete account. There's no recovery key there and nothing about moving to a new phone.
9. I stopped there. I have a backup and the key, but I'm still not sure whether I even needed them, or what I do on the new phone.

## What worked

- Backup and Recovery key were easy to find under 'Privacy and data'.
- The Backup screen says plainly what's in the file and what isn't. I liked knowing that up front.
- Typing back the last block of the key to prove I'd saved it is a good idea. It stops you skipping it.
- 'Last saved from this device on Dec 17, 2026' is reassuring to see.
- The recovery key is big and easy to read, and has Copy and Share buttons.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| Major | Settings > Backup, and Settings > Account | Nothing tells me what happens when I switch phones. I have an account with my email, so will my journal just be there when I sign in on the new phone? Or do I need this backup file? The backup screen says 'Nothing is kept anywhere else', which made me worry the journal only lives on this phone. Nowhere does it say 'getting a new phone? do this'. | [chris-01-backup-explainer](shots/chris-01-backup-explainer.jpg) |
| Minor | Settings > Backup text vs the Account Settings screen | The backup screen says the recovery key is in 'Settings > Account > Recovery key'. It isn't there. It's under Privacy and data. I only found it because I'd already seen it there. | [chris-04-account-no-recovery-key](shots/chris-04-account-no-recovery-key.jpg) |
| Minor | Settings > Backup > Save a backup | After I tapped 'Save a backup' it just said 'Preparing...' for about 15 seconds with no progress bar. I nearly tapped it again or gave up. | [chris-02-preparing-stuck](shots/chris-02-preparing-stuck.jpg) |
| Minor | Save-file window after 'Save a backup' | I couldn't save to iCloud Drive because it wanted me to sign in to iCloud, so I had to use 'On My iPhone'. I'm not sure a file saved there will come across to the new phone, and the app gave no warning about that. | [chris-03-icloud-not-signed-in](shots/chris-03-icloud-not-signed-in.jpg) |
| Minor | Today screen, gear icon at the top right | My first tap on the settings gear did nothing. It took a second tap. | none |

## Confusing words

- "Nothing is kept anywhere else"
- "Journal key kept in iCloud Keychain"
- "Restore ... if it has nothing in it yet"
- "recovery key that was current when the backup was saved"
- "Settings > Account > Recovery key" (it is not there)

## Suggestions

- Add a short 'Getting a new phone?' section on the Backup screen, or in Account, that says exactly what moves across when you sign in and what needs a backup file.
- Fix the text that sends people to 'Settings > Account > Recovery key', or move the key there.
- Show some progress or a 'this can take a minute' message while the backup is being made.
- If someone saves the backup to 'On My iPhone', warn them it may not come across to a new phone and suggest iCloud Drive or emailing it to themselves.
- Explain what 'Journal key kept in iCloud Keychain' means for switching phones.

## Possibly the test setup

- The simulator isn't signed in to iCloud, so iCloud Drive asked me to sign in and I couldn't save the backup there. That's the test setup, not the app.
- The 'Journal key kept in iCloud Keychain' note may not mean much on a simulator with no iCloud sign-in.
- The first tap on the gear doing nothing might be the simulator being slow, not the app.
- The 15-second 'Preparing...' might be partly down to the test machine.

## Setup

Final screenshot shows Penchant (debug build) signed in on Today, Thu 17 Dec, Day Dial with 5 entries and tallies (Coffee 2, Vape 10, Walks 40 min) plus Trends strip; no sign-in screen. Oddities: prepare.sh took about 11 minutes, since a parallel prepare for another device was running; Health seed completed (SEED DONE, 300 days).
