# "Continue with Apple" with a hidden or different email opens a second, empty account

**Severity:** medium

A person who signed up with email and taps "Continue with Apple" before linking Apple in Account Settings is refused with a clear message when the Apple ID shares that email. When the Apple ID hides its email or uses another one, Firebase sees a new Apple ID and makes a new account with an empty journal, and the app never merges the two. The person may think their journal has gone.

## Evidence

- `lib/account/account.dart:196` — the app never merges the two accounts
- `lib/account/account_copy.dart:44` — `continueWithApple` on the sign-in screen
- `lib/account/account.dart:190` — an Apple ID Firebase has not seen becomes a new, empty account
- `lib/account/auth_errors.dart:27` — the same-email case is refused with `appleEmailHasAccount`
