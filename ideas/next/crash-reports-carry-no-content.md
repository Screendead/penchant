# Keep journal content out of crash reports

**Priority:** next (data safety)

## What

Crashlytics gets each uncaught error's exception and stack, plus the literal context
(`crashlyticsForwarder`, `lib/firebase_init.dart`). The forwarder already leaves out `informationCollector`, since a
widget's description can carry a habit name. But the exception object goes whole. An exception's message can hold the
value that failed: a decrypted habit name, a note, a trigger, a number read from Health. Then that text leaves the
device in plaintext, beside a journal that is otherwise sealed.

Add a scrubbing step before `record`: send the exception's type and stack, and drop or redact its message unless the
message is known to be free of content (for example, a fixed string from the app's own code).

Split from the privacy-policy idea (`only-if-selling/privacy-policy-and-labels.md`), where it was a note on the
end-to-end claim. It matters without a store listing: the journal's sealing is for the people using it now.

## Why

- SOURCED (`lib/firebase_init.dart`): the forwarder passes `details.exception` unchanged; only the context and the
  diagnostics are filtered.
- SOURCED (`CLAUDE.md`, Platform): "Crash reports carry the literal context, never what the user typed." The rule is
  kept for the context, not yet for the exception's message.
- INFERENCE: Dart's common exceptions (`FormatException`, `ArgumentError`, `StateError`) often quote the bad input in
  their message. A parse of a decrypted field that fails would quote the field.

## Options

- **A.** Send the type and stack only, never the message.
- **B.** Keep messages from a short allow-list of exception types the app throws with fixed text; strip the rest.
- **C.** Leave it as it is.

## Recommendation

Claude's recommendation: **A.** The stack and type find almost every bug, and the rule stays simple to test: a unit
test throws an exception whose message holds a marker string and checks the marker never reaches `record`.

**Effort:** S

**Revenue impact:** None; it protects the people using the app.

**Depends on:** nothing.

**Needs Jack:** no
