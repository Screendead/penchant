# "Continue with Apple" on an existing email account opens a second, empty account

**Severity:** high

A person who signed up with email and then taps "Continue with Apple" before linking Apple in Account Settings gets a new account with an empty journal. The app never merges two accounts. Nothing on the sign-in screen warns of this, so the person may think their journal has gone. The handover records the trap for Jack and the second person; any future user meets it too.

## Evidence

- `lib/account/account.dart:196` — the app never merges the two accounts
- `lib/account/account_copy.dart:44` — `continueWithApple` on the sign-in screen
- `HANDOVER.md` — "Jack's calls, feedback on the one app": link Apple first
