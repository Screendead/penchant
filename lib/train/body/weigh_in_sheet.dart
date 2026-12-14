// The one editor of a weigh-in: logging one from the Log button, the weekly
// notification, Progress or settings, and changing or deleting one.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/body_fat.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// [kg] to one place in the person's unit: "82.4 kg", "181.7 lb".
String weighWords(double kg, {required bool pounds}) =>
    '${weighNumber(kg, pounds: pounds)} ${pounds ? 'lb' : 'kg'}';

String weighNumber(double kg, {required bool pounds}) =>
    (pounds ? kg / kgPerPound : kg).toStringAsFixed(1);

/// Where the person puts the tape for [t]: DoD Instruction 1308.3's sites,
/// which differ by sex for the waist.
String tapeLabel(Tape t, NavySex? sex) => switch (t) {
  Tape.waist when sex == NavySex.female => 'Waist at its narrowest',
  Tape.waist => 'Waist at the navel',
  Tape.neck => 'Neck, just below the voice box',
  Tape.hips => 'Hips at their widest',
};

class WeighInWords {
  static const String title = 'Weigh-in';
  static const String changeTitle = 'Change weigh-in';
  static const String weightLabel = 'Weight';
  static const String when = 'When';
  static const String tape = 'Tape measurements';
  static const String tapeFoot =
      'Optional. With your height, they give an estimate of body fat by the '
      'US Navy formula, not a measurement.';
  static const String tapeNoSex =
      'Optional. An estimate of body fat needs your sex and height, from '
      'your answers to the coach’s questions.';
  static const String save = 'Save';
  static const String delete = 'Delete weigh-in';
  static const String saved = 'Weigh-in saved';
  static const String changed = 'Weigh-in changed';
  static const String deleted = 'Weigh-in deleted';
  static const String undo = 'Undo';
  static const String noKey =
      'Your journal key hasn’t loaded on this device yet, so nothing can be '
      'saved. Try again in a moment.';
  static String weightError(bool pounds) => pounds
      ? 'Enter a weight from 45 to 880 lb.'
      : 'Enter a weight from 20 to 400 kg.';
  static String tapeError(Tape t) =>
      'From ${t.minCm.round()} to ${t.maxCm.round()} cm.';
}

/// Opens the editor: a new weigh-in, or [editing] to change or delete.
Future<void> showWeighInSheet(BuildContext context, {LoggedWeighIn? editing}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => WeighInSheet(editing: editing),
    );

class WeighInSheet extends ConsumerStatefulWidget {
  const WeighInSheet({super.key, this.editing});

  final LoggedWeighIn? editing;

  @override
  ConsumerState<WeighInSheet> createState() => _WeighInSheetState();
}

class _WeighInSheetState extends ConsumerState<WeighInSheet> {
  late final bool _pounds =
      ref.read(trainingProfileProvider).value?.liftsInPounds ?? false;
  late final WeighIn? _was = widget.editing?.entry;
  late DateTime _at = _was?.at ?? _minute(clock.now());
  late final TextEditingController _kg = TextEditingController(
    text: switch (_was?.kg) {
      null => '',
      final double kg => weighNumber(kg, pounds: _pounds),
    },
  );
  bool _typed = false;

  // A new weigh-in starts at the latest weight, which may arrive after the
  // sheet opens, until something is typed.
  @override
  void initState() {
    super.initState();
    if (widget.editing != null) return;
    ref.listenManual<double?>(bodyKgProvider, (_, double? kg) {
      if (_typed || kg == null) return;
      _kg.text = weighNumber(kg, pounds: _pounds);
    }, fireImmediately: true);
  }

  late final Map<Tape, TextEditingController> _tape =
      <Tape, TextEditingController>{
        for (final Tape t in Tape.values)
          t: TextEditingController(
            text: switch (_was?.cm(t)) {
              null => '',
              final double cm => cm.toStringAsFixed(1).replaceFirst('.0', ''),
            },
          ),
      };
  late bool _measuring = _was?.measured ?? false;
  bool _busy = false;

  static DateTime _minute(DateTime t) =>
      DateTime(t.year, t.month, t.day, t.hour, t.minute);

  @override
  void dispose() {
    _kg.dispose();
    for (final TextEditingController c in _tape.values) {
      c.dispose();
    }
    super.dispose();
  }

  static double? _number(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  double? get _weight {
    final double? shown = _number(_kg.text);
    return shown == null
        ? null
        : boundedKg(_pounds ? shown * kgPerPound : shown);
  }

  bool _tapeOk(Tape t) =>
      _tape[t]!.text.trim().isEmpty ||
      t.bounded(_number(_tape[t]!.text)) != null;

  double? _cm(Tape t) => _measuring ? t.bounded(_number(_tape[t]!.text)) : null;

  Future<void> _pickWhen() async {
    final DateTime now = clock.now();
    final DateTime? day = await showDatePicker(
      context: context,
      initialDate: _at.isAfter(now) ? now : _at,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (day == null || !mounted) return;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
    );
    if (!mounted) return;
    final TimeOfDay t = time ?? TimeOfDay.fromDateTime(_at);
    final DateTime picked = DateTime(
      day.year,
      day.month,
      day.day,
      t.hour,
      t.minute,
    );
    setState(() => _at = picked.isAfter(now) ? _minute(now) : picked);
  }

  Future<void> _save() async {
    final double? kg = _weight;
    if (kg == null) return;
    final WeighIn entry = WeighIn(
      at: _at,
      kg: kg,
      waistCm: _cm(Tape.waist),
      neckCm: _cm(Tape.neck),
      hipsCm: _cm(Tape.hips),
      via: _was?.via ?? WeighInVia.sheet,
    );
    final LoggedWeighIn? editing = widget.editing;
    final WeighInStore store = ref.read(weighInStoreProvider);
    await _write(
      editing == null
          ? WeighInWrite(
              store.newId(),
              createdAt: entry.at,
              creates: true,
              entry: entry,
            )
          : WeighInWrite(
              editing.id,
              createdAt: editing.createdAt,
              creates: false,
              entry: entry,
              was: editing.entry,
            ),
      editing == null ? WeighInWords.saved : WeighInWords.changed,
    );
  }

  Future<void> _delete() async {
    final LoggedWeighIn editing = widget.editing!;
    await _write(
      WeighInWrite(
        editing.id,
        createdAt: editing.createdAt,
        creates: false,
        was: editing.entry,
      ),
      WeighInWords.deleted,
      undo: WeighInWrite(
        editing.id,
        createdAt: editing.createdAt,
        creates: true,
        entry: editing.entry,
      ),
    );
  }

  Future<void> _write(
    WeighInWrite change,
    String done, {
    WeighInWrite? undo,
  }) async {
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final WeighInStore store = ref.read(weighInStoreProvider);
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    final SentWrite sent;
    try {
      sent = await store.write(uid, change);
      if (change.entry != null && mounted) {
        SkinHost.mark(context, SkinOccasion.entrySaved);
      }
    } on CoachStateRefused {
      if (mounted) setState(() => _busy = false);
      showUndoBar(messenger, const TextSpan(text: WeighInWords.noKey));
      return;
    }
    navigator.pop();
    showUndoBar(
      messenger,
      TextSpan(text: done),
      onUndo: undo == null
          ? null
          : () async {
              final SentWrite back = await store.write(uid, undo);
              unawaited(settleWeighIn(rejected, back, undo));
            },
    );
    unawaited(settleWeighIn(rejected, sent, change));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final IntakeState intake =
        ref.watch(coachStateProvider).value?.intake ?? const IntakeState();
    final NavySex? sex = navySexOf(intake);
    final List<Tape> tapes = sex == null
        ? const <Tape>[Tape.waist, Tape.neck]
        : navyTapes(sex);
    final bool kgOk = _kg.text.trim().isEmpty || _weight != null;
    final bool ready =
        _weight != null && (!_measuring || tapes.every(_tapeOk)) && !_busy;
    final DateTime today = DateTime(
      clock.now().year,
      clock.now().month,
      clock.now().day,
    );
    final bool use24 = MediaQuery.alwaysUse24HourFormatOf(context);

    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.editing == null
                        ? WeighInWords.title
                        : WeighInWords.changeTitle,
                    style: DialTypeScale.displayM.copyWith(
                      fontSize: 20,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          const SizedBox(height: DialSpace.m),
          TextField(
            key: const ValueKey<String>('weigh-in-kg'),
            controller: _kg,
            autofocus: widget.editing == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: InputDecoration(
              labelText: WeighInWords.weightLabel,
              suffixText: _pounds ? 'lb' : 'kg',
              errorText: kgOk ? null : WeighInWords.weightError(_pounds),
            ),
            onChanged: (_) => setState(() => _typed = true),
          ),
          const SizedBox(height: DialSpace.s),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.today),
              title: WeighInWords.when,
              detail:
                  '${dayWord(_at, today)}, ${formatShortDay(_at)} · '
                  '${formatTime(_at, alwaysUse24HourFormat: use24)}',
              onTap: _busy ? null : () => unawaited(_pickWhen()),
            ),
          ),
          const SizedBox(height: DialSpace.s),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainSwitchRow(
              title: WeighInWords.tape,
              value: _measuring,
              onChanged: (bool on) => setState(() => _measuring = on),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              sex == null ? WeighInWords.tapeNoSex : WeighInWords.tapeFoot,
              style: DialTypeScale.bodyS.copyWith(
                color: DialColors.of(context).muted,
              ),
            ),
          ),
          if (_measuring)
            for (final Tape t in tapes) ...<Widget>[
              const SizedBox(height: DialSpace.s),
              TextField(
                key: ValueKey<String>('weigh-in-${t.name}'),
                controller: _tape[t],
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: InputDecoration(
                  labelText: tapeLabel(t, sex),
                  suffixText: 'cm',
                  errorText: _tapeOk(t) ? null : WeighInWords.tapeError(t),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
          const SizedBox(height: DialSpace.l),
          TrainButton(
            label: WeighInWords.save,
            large: true,
            onPressed: ready ? () => unawaited(_save()) : null,
          ),
          if (widget.editing != null) ...<Widget>[
            const SizedBox(height: DialSpace.xs),
            TrainButton(
              label: WeighInWords.delete,
              kind: TrainButtonKind.quiet,
              danger: true,
              onPressed: _busy ? null : () => unawaited(_delete()),
            ),
          ],
        ],
      ),
    );
  }
}
