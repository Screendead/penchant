# Train's quiet button centres a wrapped label at large text

**Severity:** low

At twice the text size the kit's quiet button wraps its label and centres it ("Change your answers", say); the button has no alignment option.

## Evidence

- `lib/train/ui/train_buttons.dart:130` — `TextAlign.center`
