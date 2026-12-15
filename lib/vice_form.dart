import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/habit_line.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/limits.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/health_write/health_write.dart';
import 'package:tracker/label/label_sheet.dart';
import 'package:tracker/label/label_source.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/habit_summary_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/ui/count_chips.dart';
import 'package:tracker/train/food/ui/entry_food.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/pick_food.dart';
import 'package:tracker/train/intake/intake_store.dart' show IntakeSave;
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/widgets/amount_fields.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/pill_toggle.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';
import 'package:tracker/widgets/tap_away.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// Adds a vice, or with [vice] edits that one.
class ViceForm extends ConsumerStatefulWidget {
  static const String usualFoodLabel = 'Usual food or drink';
  static const String usualFoodAdd = 'Choose what it usually is';
  static const String usualFoodHelp =
      'Goes with each tap of this habit, and into your food log.';
  static const String usualFoodClear = 'Clear the usual';

  const ViceForm({super.key, this.vice});

  static const String lockedMessage =
      'Not saved. This habit did not open with your journal key, so its '
      'name and unit cannot be changed here.';

  static const Key unitLabelKey = ValueKey<String>('vice-form-unit-label');
  static const Key unitSingularKey = ValueKey<String>(
    'vice-form-unit-singular',
  );
  static const Key costKey = ValueKey<String>('vice-form-cost');
  static const Key currencyKey = ValueKey<String>('vice-form-currency');
  static const Key lineAmountKey = ValueKey<String>('vice-form-line-amount');

  static const Key servingKey = ValueKey<String>('vice-form-serving');
  static const Key abvKey = ValueKey<String>('vice-form-abv');
  static const Key drinkGramsKey = ValueKey<String>('vice-form-drink-grams');
  static const Key caffeineKey = ValueKey<String>('vice-form-caffeine');

  static const String strengthLabel = 'Strength (optional)';
  static const String strengthNone = 'None';
  static const String alcoholLabel = 'Alcohol %';
  static const String caffeineLabel = 'Caffeine mg';
  static const String readLabel = 'Read a label';
  static const Key readLabelKey = ValueKey<String>('vice-form-read-label');
  static const String strengthHelp =
      'Adds a Units view to Trends. It only measures: no guideline, no '
      'warnings.';

  static const Key healthWriteKey = ValueKey<String>('vice-form-health-write');
  static const String healthWriteLabel = 'Also write to Apple Health';
  static const String healthWriteAlcohol =
      'Each entry as alcoholic drinks, one per serving: Health counts a beer, '
      'a glass of wine or a mixed drink as one, whatever its strength.';
  static const String healthWriteCaffeine =
      'Each entry’s caffeine in mg. An entry with no mg writes nothing.';
  static const String healthWriteFootnote =
      'New entries and those of the last 30 days, written by this iPhone; '
      'edits and deletes follow. Penchant never reads them back. They are your '
      'Health data: signing out or deleting your account leaves them there.';
  static const String healthWriteRefused =
      'Health did not allow it. To change that, open Settings › Health › '
      'Data Access & Devices › Penchant.';
  static const String healthRemoveTitle = 'Remove from Health too?';
  static const String healthRemoveBody =
      'Penchant stops writing this habit to Health. What it already wrote '
      'stays there unless you remove it now.';
  static const String healthKeep = 'Keep';
  static const String healthRemove = 'Remove';

  static const String lineLabel = 'Your line (optional)';
  static const String lineNone = 'None';
  static const String lineHelp =
      'Shown as a mark on Today and a dashed line in Trends. Nothing else '
      'changes: no alerts, no streaks, no colour for going over.';

  final Vice? vice;

  @override
  ConsumerState<ViceForm> createState() => _ViceFormState();
}

class _ViceFormState extends ConsumerState<ViceForm> {
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  // EditVice rebuilds this with the live document, so a change is measured
  // against what the form opened with, not against [widget.vice].
  late final Vice? opened = widget.vice;
  late final TextEditingController viceNameController = TextEditingController(
    text: opened?.name,
  );
  late Unit? unit = opened?.unit;
  // A vice written before categories opens on the guess the migration makes.
  late ViceCategory category = switch (opened) {
    null => ViceCategory.fallback,
    final Vice vice when !vice.categoryStored => guessCategory(vice.name),
    final Vice vice => vice.category,
  };
  late final TextEditingController unitLabelController = TextEditingController(
    text: opened?.unitLabel,
  );
  late final TextEditingController unitSingularController =
      TextEditingController(text: opened?.unitSingular);
  // Shown to three places, so an untouched field keeps the stored cost
  // rather than its rounding.
  late final String openedCostText = switch (opened?.costPerUnit) {
    final double cost => formatAmount(cost),
    null => '',
  };
  late final TextEditingController costController = TextEditingController(
    text: openedCostText,
  );
  late final TextEditingController currencyController;
  // This device's choice while the form is open; null follows what is
  // stored. Applied on save, the removal with it.
  bool? healthWrite;
  bool removeFromHealth = false;
  bool healthRefused = false;
  late LinePeriod? linePeriod = opened?.line?.period;
  // As the cost: an untouched amount keeps the stored value, not its
  // rounding.
  late final String openedLineText = switch (opened?.line) {
    final HabitLine line => formatAmount(line.amount),
    null => '',
  };
  late final TextEditingController lineController = TextEditingController(
    text: openedLineText,
  );
  // Null for no strength; else whether it is alcohol or caffeine.
  late bool? alcohol = opened?.strength?.unit.alcohol;
  late StrengthUnit alcoholUnit = switch (opened?.strength?.unit) {
    final StrengthUnit unit when unit.alcohol => unit,
    _ =>
      ref
              .read(viceListProvider)
              .value
              ?.map((Vice v) => v.strength?.unit)
              .nonNulls
              .where((StrengthUnit u) => u.alcohol)
              .firstOrNull ??
          StrengthUnit.ukUnit,
  };
  // Each opens on its stored value; an untouched one keeps it exactly.
  late final ({TextEditingController controller, double? stored}) serving =
      _strengthText(opened?.strength?.servingMl);
  late final ({TextEditingController controller, double? stored}) abv =
      _strengthText(opened?.strength?.abv);
  late final ({TextEditingController controller, double? stored}) drinkGrams =
      _strengthText(opened?.strength?.drinkGrams);
  late final ({TextEditingController controller, double? stored}) caffeine =
      _strengthText(opened?.strength?.caffeineMg);
  bool saving = false;

  // The usual food chosen here; null with [usualEdited] for none.
  FoodAmount? usualPicked;
  bool usualEdited = false;

  static ({TextEditingController controller, double? stored}) _strengthText(
    double? stored,
  ) => (
    controller: TextEditingController(
      text: stored == null ? '' : formatAmount(stored),
    ),
    stored: stored,
  );

  static double? _valueOf(
    ({TextEditingController controller, double? stored}) field,
  ) {
    final String text = field.controller.text.trim();
    if (field.stored case final double stored
        when text == formatAmount(stored)) {
      return stored;
    }
    return switch (parseAmount(text)) {
      final num value when value > 0 => value.toDouble(),
      _ => null,
    };
  }

  HabitStrength? get _strength {
    switch (alcohol) {
      case null:
        return null;
      case false:
        return HabitStrength.caffeine(caffeineMg: _valueOf(caffeine));
      case true:
        final double? ml = _valueOf(serving);
        if (ml == null) return null;
        return HabitStrength.alcohol(
          unit: alcoholUnit,
          servingMl: ml,
          abv: _valueOf(abv),
          drinkGrams: alcoholUnit == StrengthUnit.standardDrink
              ? _valueOf(drinkGrams)
              : null,
        );
    }
  }

  // A price is in the habit's currency, else another habit's, else the
  // device region's.
  @override
  void initState() {
    super.initState();
    currencyController = TextEditingController(
      text:
          opened?.currency ??
          ref
              .read(viceListProvider)
              .value
              ?.map((Vice v) => v.currency)
              .nonNulls
              .firstOrNull ??
          deviceCurrency(),
    );
  }

  @override
  void dispose() {
    viceNameController.dispose();
    unitLabelController.dispose();
    unitSingularController.dispose();
    costController.dispose();
    currencyController.dispose();
    lineController.dispose();
    for (final TextEditingController c in <TextEditingController>[
      serving.controller,
      abv.controller,
      drinkGrams.controller,
      caffeine.controller,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  HabitLine? get _line {
    final LinePeriod? period = linePeriod;
    if (period == null) return null;
    final String text = lineController.text.trim();
    final double? amount = text == openedLineText && opened?.line != null
        ? opened!.line!.amount
        : parseAmount(text)?.toDouble();
    return amount == null ? null : HabitLine(amount, period);
  }

  num get _lineTyped => parseAmount(lineController.text) ?? 0;

  // As the amount sheet's stepper: a step of one keeps a typed fraction.
  void _stepLine(int step, int direction) {
    final num typed = _lineTyped;
    final num next = step == 1
        ? typed + direction
        : direction > 0
        ? ((typed / step).floor() + 1) * step
        : ((typed / step).ceil() - 1) * step;
    lineController.text = formatAmount(next < 1 ? 1 : next);
  }

  UnitAndPrice get _unitAndPrice {
    final String label = unitLabelController.text.trim();
    final String one = unitSingularController.text.trim();
    final String costText = costController.text.trim();
    final double? cost = costText == openedCostText
        ? opened?.costPerUnit
        : parseAmount(costText)?.toDouble();
    return (
      unitLabel: label.isEmpty ? null : label,
      unitSingular: label.isEmpty || one.isEmpty ? null : one,
      costPerUnit: cost,
      currency: cost == null
          ? null
          : currencyController.text.trim().toUpperCase(),
    );
  }

  Future<void> _save(User user) async {
    // A locked vice's name and unit are placeholders, never to be saved.
    if (opened?.locked ?? false) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(ViceForm.lockedMessage)));
      return;
    }
    if (!formKey.currentState!.validate() || unit == null) {
      return;
    }

    final Vice? vice = opened;
    final String name = viceNameController.text;
    final UnitAndPrice unitAndPrice = _unitAndPrice;
    final bool unitAndPriceChanged =
        vice != null && unitAndPrice != unitAndPriceOf(vice);
    final HabitLine? line = _line;
    final bool lineChanged = vice != null && line != vice.line;
    final HabitStrength? strength = _strength;
    final bool strengthChanged = vice != null && strength != vice.strength;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    // The label, price, line and strength exist only sealed, so they wait for
    // the key too.
    if ((vice == null ||
            unitAndPriceChanged ||
            lineChanged ||
            strengthChanged) &&
        !ref.read(trackerWritesProvider).canCreate) {
      // The form stays open with what was typed.
      messenger.showSnackBar(
        const SnackBar(content: Text('Not saved. $noJournalKeyMessage')),
      );
      return;
    }

    final SentWrite? write;
    if (vice == null) {
      write = ref
          .read(trackerWritesProvider)
          .addVice(
            ownerID: user.uid,
            name: name,
            unit: unit!,
            category: category,
            unitAndPrice: unitAndPrice,
            line: line,
            strength: strength,
          );
    } else if (name != vice.name ||
        unit != vice.unit ||
        !vice.categoryStored ||
        category != vice.category ||
        unitAndPriceChanged ||
        lineChanged ||
        strengthChanged) {
      // Only the changed fields are written: an untouched unit may be a
      // legacy value the parser shows as the fallback.
      write = ref
          .read(trackerWritesProvider)
          .updateVice(
            vice,
            name: name == vice.name ? null : name,
            unit: unit == vice.unit ? null : unit,
            category: vice.categoryStored && category == vice.category
                ? null
                : category,
            unitAndPrice: unitAndPriceChanged ? unitAndPrice : null,
            line: lineChanged ? (line: line) : null,
            strength: strengthChanged ? (strength: strength) : null,
          );
    } else {
      write = null;
    }

    setState(() {
      saving = true;
    });

    try {
      if (write != null &&
          !await ref
              .read(rejectedWritesProvider.notifier)
              .settle(
                write,
                vice == null
                    ? 'Not saved: the habit $name'
                    : 'Change not saved: the habit ${vice.name}',
              )) {
        messenger.showSnackBar(const SnackBar(content: Text(queuedMessage)));
      }
      final String? viceID = vice?.id ?? write?.id;
      if (viceID != null) {
        if (usualEdited) {
          unawaited(
            setHabitUsual(
              ref.read(oneEventProvider),
              ref.read(coachStateProvider).value ?? const CoachState(),
              viceID,
              usualPicked,
            ).then((IntakeSave saved) => saySave(messenger, saved)),
          );
        }
        await _applyHealthWrite(user.uid, viceID, strength, messenger);
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while saving a habit');
      if (mounted) {
        setState(() {
          saving = false;
        });
        messenger.showSnackBar(
          SnackBar(content: Text('Not saved. ${firestoreErrorMessage(e)}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final User? user = ref.watch(userProvider).value;
    final String title = widget.vice == null ? 'Add Habit' : 'Edit Habit';

    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in to add a habit')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        bottom: saving
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: SkinProgress(
                  value: null,
                  child: LinearProgressIndicator(),
                ),
              )
            : null,
        actions: <Widget>[
          TextButton(
            onPressed: saving ? null : () => _save(user),
            child: const Text('Save'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: viceNameController,
                decoration: const InputDecoration(labelText: 'Habit Name'),
                validator: (String? value) =>
                    viceNameError(value, unchanged: opened?.name),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<Unit>(
                initialValue: unit,
                items: Unit.values
                    .map(
                      (Unit unit) => DropdownMenuItem<Unit>(
                        value: unit,
                        child: Text(unit.plural),
                      ),
                    )
                    .toList(),
                onChanged: (Unit? value) {
                  if (value != null) {
                    setState(() {
                      unit = value;
                    });
                  }
                },
                decoration: const InputDecoration(labelText: 'Unit'),
                validator: (Unit? value) {
                  if (value == null) {
                    return 'Please select a unit';
                  }

                  return null;
                },
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: ViceForm.unitLabelKey,
                      controller: unitLabelController,
                      decoration: InputDecoration(
                        labelText: 'Own unit (optional)',
                        hintText: 'cups, mg, sessions',
                        helperText:
                            'Shown in place of ${unit?.plural ?? 'the unit'}',
                        helperMaxLines: 2,
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: unitLabelError,
                    ),
                  ),
                  if (unitLabelController.text.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        key: ViceForm.unitSingularKey,
                        controller: unitSingularController,
                        decoration: const InputDecoration(
                          labelText: 'For one',
                          hintText: 'cup',
                          helperText: 'Optional',
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: unitLabelError,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextFormField(
                      key: ViceForm.costKey,
                      controller: costController,
                      onTapOutside: closeKeyboardOnTapOutside,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Cost per unit (optional)',
                        helperText: 'For what you spend',
                        suffixText: unitLabelController.text.trim().isEmpty
                            ? null
                            : 'per ${_unitAndPrice.unitSingular ?? unitLabelController.text.trim()}',
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (String? value) =>
                          value?.trim() == openedCostText
                          ? null
                          : costPerUnitError(value),
                    ),
                  ),
                  if (costController.text.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 96,
                      child: TextFormField(
                        key: ViceForm.currencyKey,
                        controller: currencyController,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 3,
                        decoration: const InputDecoration(
                          labelText: 'Currency',
                          counterText: '',
                        ),
                        validator: (String? value) =>
                            currencyCodePattern.hasMatch(
                              value?.trim().toUpperCase() ?? '',
                            )
                            ? null
                            : 'Use a code like GBP',
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<ViceCategory>(
                initialValue: category,
                items: ViceCategory.values
                    .map(
                      (ViceCategory category) => DropdownMenuItem<ViceCategory>(
                        value: category,
                        child: Text(category.label),
                      ),
                    )
                    .toList(),
                onChanged: (ViceCategory? value) {
                  if (value != null) {
                    setState(() {
                      category = value;
                    });
                  }
                },
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              const SizedBox(height: 20),
              if (_usualFood(context) case final Widget usual) ...<Widget>[
                usual,
                const SizedBox(height: 20),
              ],
              _strengthField(context),
              const SizedBox(height: 20),
              _lineField(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _number(
    ({TextEditingController controller, double? stored}) field, {
    required Key key,
    required String label,
    required String suffix,
    required double most,
    String? hint,
    bool optional = true,
  }) => TextFormField(
    key: key,
    controller: field.controller,
    onTapOutside: closeKeyboardOnTapOutside,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffix,
    ),
    onChanged: (_) => setState(() {}),
    validator: (String? value) =>
        field.stored != null && value?.trim() == formatAmount(field.stored!)
        ? null
        : strengthError(value, most, optional: optional),
  );

  // A label's values go into the fields only, for the person to check; the
  // form's Save writes them like typed ones.
  Future<void> _readLabel(LabelSource source, String one) async {
    final LabelPick? pick = await showLabelSheet(
      context,
      source: source,
      one: one,
    );
    if (pick == null || !mounted) return;
    void fill(TextEditingController controller, double? value) {
      if (value != null) controller.text = formatAmount(value);
    }

    setState(() {
      if (pick.caffeineMg != null) {
        alcohol = false;
        fill(caffeine.controller, pick.caffeineMg);
      } else {
        alcohol = true;
        fill(serving.controller, pick.servingMl);
        fill(abv.controller, pick.abv);
      }
    });
  }

  bool _healthWriteStored(String uid) =>
      opened != null &&
      ref.read(healthWriteChoicesProvider(uid)).contains(opened!.id);

  // Asked again on every save that leaves it on, since a changed strength
  // may need the other type; Health shows nothing for one already answered.
  Future<void> _applyHealthWrite(
    String uid,
    String viceID,
    HabitStrength? strength,
    ScaffoldMessengerState messenger,
  ) async {
    final bool? chosen = healthWrite;
    final HealthWriteKind? kind = HealthWriteKind.of(strength);
    final HealthWriteChoices choices = ref.read(
      healthWriteChoicesProvider(uid).notifier,
    );
    if (chosen == false) {
      await choices.choose(viceID, on: false);
      if (removeFromHealth) {
        await ref.read(healthWriterProvider).deleteHabit(viceID);
      }
      return;
    }
    final bool on = chosen ?? _healthWriteStored(uid);
    if (!on || kind == null) {
      return;
    }
    if (await ref.read(healthWriterProvider).requestWrite(kind)) {
      await choices.choose(viceID, on: true);
    } else {
      await choices.choose(viceID, on: false);
      messenger.showSnackBar(
        const SnackBar(content: Text(ViceForm.healthWriteRefused)),
      );
    }
  }

  Future<void> _toggleHealthWrite(
    String uid,
    HealthWriteKind kind,
    bool on,
  ) async {
    if (on) {
      final bool allowed = await ref
          .read(healthWriterProvider)
          .requestWrite(kind);
      if (!mounted) return;
      setState(() {
        healthWrite = allowed;
        healthRefused = !allowed;
        removeFromHealth = false;
      });
      return;
    }
    bool remove = false;
    if (_healthWriteStored(uid)) {
      remove =
          await showDialog<bool>(
            context: context,
            builder: (BuildContext context) => AlertDialog(
              title: const Text(ViceForm.healthRemoveTitle),
              content: const Text(ViceForm.healthRemoveBody),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text(ViceForm.healthKeep),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text(ViceForm.healthRemove),
                ),
              ],
            ),
          ) ??
          false;
      if (!mounted) return;
    }
    setState(() {
      healthWrite = false;
      healthRefused = false;
      removeFromHealth = remove;
    });
  }

  Widget _healthWriteField(BuildContext context, HealthWriteKind kind) {
    final DialColors colors = DialColors.of(context);
    final String? uid = ref.watch(userProvider).value?.uid;
    if (uid == null) {
      return const SizedBox.shrink();
    }
    final bool stored =
        opened != null &&
        ref.watch(healthWriteChoicesProvider(uid)).contains(opened!.id);
    final bool on = healthWrite ?? stored;
    final TextStyle muted = DialTypeScale.bodyS.copyWith(color: colors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        MergeSemantics(
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  ViceForm.healthWriteLabel,
                  style: DialTypeScale.body,
                ),
              ),
              Switch.adaptive(
                key: ViceForm.healthWriteKey,
                value: on,
                activeTrackColor: Theme.of(context).colorScheme.primary,
                onChanged: (bool value) => _toggleHealthWrite(uid, kind, value),
              ),
            ],
          ),
        ),
        Text(
          kind == HealthWriteKind.alcohol
              ? ViceForm.healthWriteAlcohol
              : ViceForm.healthWriteCaffeine,
          style: muted,
        ),
        if (healthRefused) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          Text(
            ViceForm.healthWriteRefused,
            style: DialTypeScale.bodyS.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        if (on) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          Text(ViceForm.healthWriteFootnote, style: muted),
        ],
      ],
    );
  }

  // Only for what is eaten or drunk, or a habit that already has one.
  Widget? _usualFood(BuildContext context) {
    final CoachState? state = ref.watch(coachStateProvider).value;
    final FoodAmount? shown = usualEdited
        ? usualPicked
        : switch (opened == null ? null : state?.usualOf(opened!.id)) {
            (:final Usual usual, :final Food food) => (
              food: food,
              amount: usual.amount,
              unit: usual.unit,
            ),
            null => null,
          };
    if (shown == null && !goesWithFood(category)) return null;
    final DialColors colors = DialColors.of(context);
    Future<void> pick() async {
      final FoodAmount? picked = await askForFood(
        context,
        title: ViceForm.usualFoodLabel,
        picked: shown?.food.name,
      );
      if (picked == null || !mounted) return;
      setState(() {
        usualEdited = true;
        usualPicked = picked;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          ViceForm.usualFoodLabel,
          style: DialTypeScale.bodyS.copyWith(color: colors.muted),
        ),
        const SizedBox(height: DialSpace.xs),
        if (shown == null)
          EntryAddFood(label: ViceForm.usualFoodAdd, onTap: pick)
        else
          EntryFoodCard(
            title: shown.title,
            figures: shown.figures(),
            also: <CountedHabit>[
              for (final CountedHabit c in habitsOf(shown.food))
                if (c.habit != opened?.id) c,
            ],
            onTap: pick,
          ),
        const SizedBox(height: DialSpace.xs),
        Text(
          ViceForm.usualFoodHelp,
          style: DialTypeScale.bodyS.copyWith(color: colors.muted),
        ),
        if (shown != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(
                  DialSize.minTapTarget,
                  DialSize.minTapTarget,
                ),
              ),
              onPressed: () => setState(() {
                usualEdited = true;
                usualPicked = null;
              }),
              child: const Text(ViceForm.usualFoodClear),
            ),
          ),
      ],
    );
  }

  Widget _strengthField(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final bool? kind = alcohol;
    final HabitStrength? strength = _strength;
    final String one =
        _unitAndPrice.unitSingular ??
        _unitAndPrice.unitLabel ??
        (unit ?? Unit.fallback).singular;
    final double? each = strength?.perServing();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                ViceForm.strengthLabel,
                style: DialTypeScale.bodyS.copyWith(color: colors.muted),
              ),
            ),
            if (ref.watch(labelSourceProvider) case final LabelSource source)
              TextButton.icon(
                key: ViceForm.readLabelKey,
                onPressed: () => _readLabel(source, one),
                icon: const Icon(Icons.photo_camera_outlined, size: 20),
                label: const Text(ViceForm.readLabel),
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    DialSize.minTapTarget,
                    DialSize.minTapTarget,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: DialSpace.xs),
        PillSegments<bool?>(
          segments: const <({bool? value, String label, String spoken})>[
            (value: null, label: ViceForm.strengthNone, spoken: 'No strength'),
            (
              value: true,
              label: ViceForm.alcoholLabel,
              spoken: 'Alcohol strength',
            ),
            (
              value: false,
              label: ViceForm.caffeineLabel,
              spoken: 'Caffeine amount',
            ),
          ],
          selected: kind,
          onChanged: (bool? value) => setState(() => alcohol = value),
        ),
        if (kind == true) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _number(
                  serving,
                  key: ViceForm.servingKey,
                  label: 'Each $one',
                  hint: '568',
                  suffix: 'ml',
                  most: maxServingMl,
                  optional: false,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _number(
                  abv,
                  key: ViceForm.abvKey,
                  label: 'Usual strength',
                  hint: '4.5',
                  suffix: '% ABV',
                  most: maxAbv,
                ),
              ),
            ],
          ),
          const SizedBox(height: DialSpace.s),
          DropdownButtonFormField<StrengthUnit>(
            initialValue: alcoholUnit,
            items: <DropdownMenuItem<StrengthUnit>>[
              for (final StrengthUnit u in StrengthUnit.values)
                if (u.alcohol)
                  DropdownMenuItem<StrengthUnit>(
                    value: u,
                    child: Text(u.label),
                  ),
            ],
            onChanged: (StrengthUnit? value) {
              if (value != null) setState(() => alcoholUnit = value);
            },
            decoration: const InputDecoration(labelText: 'Count in'),
          ),
          if (alcoholUnit == StrengthUnit.standardDrink) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            _number(
              drinkGrams,
              key: ViceForm.drinkGramsKey,
              label: 'One standard drink',
              suffix: 'g of alcohol',
              most: maxDrinkGrams,
              optional: false,
            ),
          ],
        ],
        if (kind == false) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          _number(
            caffeine,
            key: ViceForm.caffeineKey,
            label: 'Usual caffeine, each $one',
            hint: '95',
            suffix: 'mg',
            most: maxCaffeineMg,
          ),
        ],
        const SizedBox(height: DialSpace.xs),
        Text(
          kind == true && alcoholUnit == StrengthUnit.ukUnit
              ? 'A UK unit is 10 ml of pure alcohol (NHS).'
                    '${each == null ? '' : ' One $one: ${strength!.label(each)}.'}'
                    ' ${ViceForm.strengthHelp}'
              : kind == true && alcoholUnit == StrengthUnit.grams
              ? 'Counted at 8 g of alcohol per UK unit (NHS).'
                    '${each == null ? '' : ' One $one: ${strength!.label(each)}.'}'
                    ' ${ViceForm.strengthHelp}'
              : '${each == null ? '' : 'One $one: ${strength!.label(each)}. '}'
                    '${ViceForm.strengthHelp}',
          style: DialTypeScale.bodyS.copyWith(color: colors.muted),
        ),
        if (ref.watch(healthWriteSupportedProvider) &&
            HealthWriteKind.of(strength) != null) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          _healthWriteField(context, HealthWriteKind.of(strength)!),
        ],
      ],
    );
  }

  Widget _lineField(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final LinePeriod? period = linePeriod;
    final UnitAndPrice words = _unitAndPrice;
    final UnitWords units = UnitWords(
      unit ?? Unit.fallback,
      words.unitLabel,
      words.unitSingular,
    );
    final int step = AmountFields.stepFor(
      ref.watch(storedTypicalsProvider)[opened?.id],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          ViceForm.lineLabel,
          style: DialTypeScale.bodyS.copyWith(color: colors.muted),
        ),
        const SizedBox(height: DialSpace.xs),
        PillSegments<LinePeriod?>(
          segments: <({LinePeriod? value, String label, String spoken})>[
            (value: null, label: ViceForm.lineNone, spoken: 'No line'),
            for (final LinePeriod p in LinePeriod.values)
              (value: p, label: 'A ${p.name}', spoken: 'A line ${p.words}'),
          ],
          selected: period,
          onChanged: (LinePeriod? value) => setState(() {
            linePeriod = value;
            if (value != null && lineController.text.trim().isEmpty) {
              lineController.text = formatAmount(1);
            }
          }),
        ),
        if (period != null) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          ListenableBuilder(
            listenable: lineController,
            builder: (BuildContext context, _) => Row(
              children: <Widget>[
                StepButton(
                  glyph: DialGlyph.minus,
                  tooltip: 'Lower line',
                  onPressed: _lineTyped > 1 ? () => _stepLine(step, -1) : null,
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      TextFormField(
                        key: ViceForm.lineAmountKey,
                        controller: lineController,
                        textAlign: TextAlign.center,
                        style: DialTypeScale.monoXL.copyWith(
                          fontSize: 28,
                          color: scheme.onSurface,
                        ),
                        onTapOutside: closeKeyboardOnTapOutside,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Line',
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                        ),
                        validator: (String? value) =>
                            value?.trim() == openedLineText &&
                                opened?.line != null
                            ? null
                            : lineAmountError(value),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${units.nameFor(_lineTyped)} ${period.words}',
                        style: DialTypeScale.bodyS.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                StepButton(
                  glyph: DialGlyph.plus,
                  tooltip: 'Raise line',
                  onPressed: () => _stepLine(step, 1),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: DialSpace.xs),
        Text(
          ViceForm.lineHelp,
          style: DialTypeScale.bodyS.copyWith(color: colors.muted),
        ),
      ],
    );
  }
}

class EditVice extends ConsumerWidget {
  const EditVice({super.key, required this.viceID});

  final String viceID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Vice>?> viceListValue = ref.watch(viceListProvider);
    final List<Vice>? viceList = viceListValue.value;

    if (viceList == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Habit')),
        body: switch (viceListValue.error) {
          final Object error => ErrorView(
            message: loadErrorMessage('your habits', error),
            onRetry: () =>
                ref.invalidate(viceListForUserProvider, asReload: true),
          ),
          null => const Center(child: CircularProgressIndicator()),
        },
      );
    }

    final Vice? vice = viceList.where((Vice v) => v.id == viceID).firstOrNull;

    if (vice == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Habit')),
        body: const Center(child: Text('Habit not found')),
      );
    }

    return ViceForm(key: ValueKey<String>(vice.id), vice: vice);
  }
}
