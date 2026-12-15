import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/limits.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/entry_mood.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/habit_summary_provider.dart';
import 'package:tracker/widgets/strength_field.dart';
import 'package:tracker/widgets/time_dial.dart';
import 'package:tracker/widgets/trigger_picker.dart';
import 'package:tracker/widgets/urge_note_fields.dart';
import 'package:tracker/widgets/tap_away.dart';

// The amount sheet's fields: a stepper over a typed amount, the entry's time
// on the mini dial, its triggers, and the optional urge and note. A new entry's sheet and the entry editor
// both build them, inside their own Form.
class AmountFields extends ConsumerWidget {
  const AmountFields({
    super.key,
    required this.quantityController,
    required this.unit,
    required this.timeController,
    this.editing,
    required this.triggers,
    required this.onTriggersChanged,
    required this.viceID,
    required this.viceName,
    required this.urge,
    required this.onUrgeChanged,
    required this.noteController,
    this.answersEnabled = true,
    this.enabled = true,
    this.quantityValidator = quantityError,
    this.error,
    this.strength,
    this.strengthController,
    this.mood,
    this.onMoodChanged,
    this.entryID,
  });

  static const String quantityLabel = 'Quantity';
  static const String lessTooltip = 'Less';
  static const String moreTooltip = 'More';
  // A habit typically logged in tens steps by fives, from its stored typical
  // entry.
  static int stepFor(double? typical) =>
      typical != null && typical >= 10 ? 5 : 1;

  final TextEditingController quantityController;
  final UnitWords unit;
  final EntryTimeController timeController;
  // The id of the entry being edited, which the dial leaves off its faded
  // entries.
  final String? editing;
  final List<String> triggers;
  final ValueChanged<List<String>> onTriggersChanged;
  final String? viceID;
  final String viceName;
  final int? urge;
  final ValueChanged<int?> onUrgeChanged;
  final TextEditingController noteController;
  // False for a locked entry, whose urge and note are not known.
  final bool answersEnabled;
  final bool enabled;
  final FormFieldValidator<String> quantityValidator;
  final String? error;
  // The habit's strength; with [strengthController], the entry may override
  // it.
  final HabitStrength? strength;
  final TextEditingController? strengthController;

  // While Mood is on: the feelings for this entry, from the wheel or as
  // stored, and where a change goes. Without [onMoodChanged] there is no
  // wheel here, and Feeling tags stay in the triggers as before.
  final MoodLog? mood;
  final ValueChanged<MoodLog?>? onMoodChanged;
  final String? entryID;

  num get _typed => parseAmount(quantityController.text) ?? 0;

  // A step of one keeps a typed fraction; a larger one lands on its multiples.
  void _stepBy(int step, int direction) {
    final num typed = _typed;
    final num next = step == 1
        ? typed + direction
        : direction > 0
        ? ((typed / step).floor() + 1) * step
        : ((typed / step).ceil() - 1) * step;
    quantityController.text = formatAmount(next < 1 ? 1 : next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int step = stepFor(ref.watch(storedTypicalsProvider)[viceID]);
    final bool wheel = onMoodChanged != null && ref.watch(moodPreviewProvider);
    // An old entry's Feeling tags are kept as stored, shown with the wheel's
    // feelings rather than as triggers the picker no longer offers.
    final List<String> oldFeelings = wheel
        ? <String>[
            for (final String t in triggers)
              if (isFeelingTrigger(t)) t,
          ]
        : const <String>[];
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: quantityController,
          builder: (BuildContext context, _) => Row(
            children: [
              StepButton(
                glyph: DialGlyph.minus,
                tooltip: lessTooltip,
                onPressed: enabled && _typed > 1
                    ? () => _stepBy(step, -1)
                    : null,
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: quantityController,
                      enabled: enabled,
                      textAlign: TextAlign.center,
                      style: DialTypeScale.monoXL.copyWith(
                        fontSize: 42,
                        color: scheme.onSurface,
                      ),
                      onTapOutside: closeKeyboardOnTapOutside,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: quantityLabel,
                        floatingLabelAlignment: FloatingLabelAlignment.center,
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                        isDense: true,
                      ),
                      validator: quantityValidator,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      unit.nameFor(_typed),
                      style: DialTypeScale.bodyS.copyWith(
                        color: colors.muted,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              StepButton(
                glyph: DialGlyph.plus,
                tooltip: moreTooltip,
                onPressed: enabled ? () => _stepBy(step, 1) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        EntryTimeField(
          controller: timeController,
          editing: editing,
          enabled: enabled,
        ),
        if ((strength, strengthController) case (
          final HabitStrength s,
          final TextEditingController c,
        )) ...[
          const SizedBox(height: DialSpace.s),
          StrengthField(
            strength: s,
            controller: c,
            quantityController: quantityController,
            enabled: enabled && answersEnabled,
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TriggersField(
            value: wheel ? withoutFeelingTriggers(triggers) : triggers,
            onChanged: wheel
                ? (List<String> picked) =>
                      onTriggersChanged(<String>[...oldFeelings, ...picked])
                : onTriggersChanged,
            viceID: viceID,
            viceName: viceName,
            at: () => timeController.value,
            enabled: enabled,
            feelings: !wheel,
          ),
        ),
        if (wheel)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: EntryMoodField(
              oldFeelings: oldFeelings,
              log: mood,
              onChanged: onMoodChanged!,
              activityID: entryID,
              habitName: viceName,
              at: () => timeController.value,
              enabled: enabled && answersEnabled,
            ),
          ),
        const SizedBox(height: DialSpace.s),
        UrgeField(
          value: urge,
          onChanged: onUrgeChanged,
          enabled: enabled && answersEnabled,
        ),
        const SizedBox(height: DialSpace.m),
        NoteField(
          controller: noteController,
          enabled: enabled && answersEnabled,
        ),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: TextStyle(color: scheme.error)),
        ],
      ],
    );
  }
}

// The stepper's 56 pt round buttons; Edit Habit's line takes them too.
class StepButton extends StatelessWidget {
  const StepButton({
    super.key,
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
  });

  static const double size = 56;

  final DialGlyph glyph;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return Opacity(
      opacity: onPressed == null ? 0.35 : 1,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: StrokeIcon(glyph, size: 22),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(size),
          minimumSize: const Size.square(size),
          backgroundColor: colors.surface2,
          disabledBackgroundColor: colors.surface2,
          foregroundColor: scheme.onSurface,
          disabledForegroundColor: scheme.onSurface,
        ),
      ),
    );
  }
}
