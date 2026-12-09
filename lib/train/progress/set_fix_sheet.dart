import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// What the set-fix sheet answers: the set's new values, or that the set
/// was not done.
sealed class SetFixAnswer {
  const SetFixAnswer();
}

class SetFixed extends SetFixAnswer {
  const SetFixed({this.kg, this.reps, this.seconds});

  /// Always kilograms.
  final double? kg;
  final int? reps;
  final int? seconds;
}

class SetNotDone extends SetFixAnswer {
  const SetNotDone();
}

/// A load as shown: pounds or kilograms, to the half.
double shownLoad(double kg, {required bool pounds}) =>
    ((pounds ? kg / kgPerPound : kg) * 2).round() / 2;

/// "12.5", "15".
String loadWords(double kg, {required bool pounds}) {
  final double shown = shownLoad(kg, pounds: pounds);
  return shown == shown.roundToDouble()
      ? shown.round().toString()
      : shown.toStringAsFixed(1);
}

/// The loads the stepper walks, ascending, in kilograms: [loads] when the
/// kit lists them, else every 2.5 kg to 200 (every 5 lb to 440). [kg], the
/// set's load as logged, is always among them, so a load the kit no longer
/// makes is kept until the person moves off it.
List<double> setFixLoads(
  List<double> loads,
  double? kg, {
  bool pounds = false,
}) {
  final List<double> out = loads.isNotEmpty
      ? <double>[...loads]
      : pounds
      ? <double>[for (int lb = 5; lb <= 440; lb += 5) lb * kgPerPound]
      : <double>[for (int i = 1; i <= 80; i++) i * 2.5];
  if (kg != null &&
      !out.any(
        (double l) =>
            loadWords(l, pounds: pounds) == loadWords(kg, pounds: pounds),
      )) {
    out.add(kg);
  }
  return out..sort();
}

/// Fixes one set: its load from the loads the kit can make, its reps (or a
/// hold's seconds), or that it was not done. Nothing is typed. It is given
/// plain values and answers with plain values; what is done with the answer
/// is the caller's.
class SetFixSheet extends StatefulWidget {
  const SetFixSheet({
    super.key,
    required this.exercise,
    required this.set,
    this.loads = const <double>[],
    this.loaded = true,
    this.kg,
    this.reps,
    this.seconds,
    this.pounds = false,
    this.phase = TrainPhase.work,
    this.canSkip = true,
  });

  /// The exercise's name, "Goblet squat".
  final String exercise;

  /// Which set, from 1.
  final int set;

  /// The loads the kit can make for this exercise, in kilograms; empty when
  /// it does not say, and the stepper then walks even steps.
  final List<double> loads;

  /// Whether the exercise takes a load at all; false for bodyweight.
  final bool loaded;

  /// The set as it stands: its load in kilograms, its reps, or for a hold
  /// its seconds. A hold shows seconds in place of reps.
  final double? kg;
  final int? reps;
  final int? seconds;

  /// Loads read in pounds; the answer is kilograms either way.
  final bool pounds;

  /// The hue the load's stepper takes.
  final TrainPhase phase;

  /// Whether "I didn't do this set" is offered.
  final bool canSkip;

  static const String save = 'Save';
  static const String notDone = "I didn't do this set";

  static Future<SetFixAnswer?> show(
    BuildContext context, {
    required String exercise,
    required int set,
    List<double> loads = const <double>[],
    bool loaded = true,
    double? kg,
    int? reps,
    int? seconds,
    bool pounds = false,
    TrainPhase phase = TrainPhase.work,
    bool canSkip = true,
  }) => showModalBottomSheet<SetFixAnswer>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (BuildContext context) => SingleChildScrollView(
      child: SetFixSheet(
        exercise: exercise,
        set: set,
        loads: loads,
        loaded: loaded,
        kg: kg,
        reps: reps,
        seconds: seconds,
        pounds: pounds,
        phase: phase,
        canSkip: canSkip,
      ),
    ),
  );

  @override
  State<SetFixSheet> createState() => _SetFixSheetState();
}

class _SetFixSheetState extends State<SetFixSheet> {
  late final List<double> _loads = widget.loaded
      ? setFixLoads(widget.loads, widget.kg, pounds: widget.pounds)
      : const <double>[];
  late final bool _hold = widget.seconds != null;
  late final List<int> _counts = _hold
      ? (<int>{for (int s = 5; s <= 180; s += 5) s, widget.seconds!}.toList()
          ..sort())
      : (<int>{
          for (int r = 1; r <= 50; r++) r,
          if (widget.reps case final int r when r > 0) r,
        }.toList()..sort());
  late int _load = _nearest(widget.kg);
  late int _count = _hold
      ? _counts.indexOf(widget.seconds!)
      : switch (widget.reps) {
          final int r when r > 0 => _counts.indexOf(r),
          _ => 9,
        };

  int _nearest(double? kg) {
    if (kg == null || _loads.isEmpty) return 0;
    int best = 0;
    for (int i = 1; i < _loads.length; i++) {
      if ((_loads[i] - kg).abs() < (_loads[best] - kg).abs()) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final String unit = widget.pounds ? 'lb' : 'kg';
    return TrainSheet(
      title: '${widget.exercise}, set ${widget.set}',
      children: <Widget>[
        const SizedBox(height: 4),
        if (_loads.isNotEmpty) ...<Widget>[
          TrainSnapStepper(
            values: <String>[
              for (final double l in _loads)
                loadWords(l, pounds: widget.pounds),
            ],
            index: _load,
            unit: unit,
            label: 'Load',
            hue: train.phase(widget.phase),
            lessTooltip: 'Lighter',
            moreTooltip: 'Heavier',
            onChanged: (int i) => setState(() => _load = i),
          ),
          const SizedBox(height: 4),
        ],
        TrainSnapStepper(
          values: <String>[for (final int c in _counts) '$c'],
          index: _count,
          unit: _hold ? 's' : null,
          label: _hold ? 'Seconds' : 'Reps',
          compact: _loads.isNotEmpty,
          hue: _loads.isEmpty ? train.phase(widget.phase) : null,
          lessTooltip: 'Fewer',
          moreTooltip: 'More',
          onChanged: (int i) => setState(() => _count = i),
        ),
        const SizedBox(height: 16),
        TrainButton(
          label: SetFixSheet.save,
          onPressed: () => Navigator.of(context).pop<SetFixAnswer>(
            SetFixed(
              kg: _loads.isEmpty ? null : _loads[_load],
              reps: _hold ? null : _counts[_count],
              seconds: _hold ? _counts[_count] : null,
            ),
          ),
        ),
        if (widget.canSkip)
          Center(
            child: TrainButton(
              label: SetFixSheet.notDone,
              kind: TrainButtonKind.quiet,
              expand: false,
              onPressed: () =>
                  Navigator.of(context).pop<SetFixAnswer>(const SetNotDone()),
            ),
          ),
      ],
    );
  }
}

/// [results] with set [set] (from 0) of the step at [step] put right:
/// changed, added after the step's last set when it had fewer, or with
/// [SetNotDone] taken out. Other sets keep their order.
List<SetLog> withSetFixed(
  List<SetLog> results, {
  required int step,
  required int set,
  required SetFixAnswer answer,
}) {
  final List<SetLog> out = <SetLog>[...results];
  final List<int> at = <int>[
    for (int i = 0; i < out.length; i++)
      if (out[i].step == step) i,
  ];
  final SetLog? fixed = switch (answer) {
    SetFixed(:final double? kg, :final int? reps, :final int? seconds) =>
      SetLog(step: step, kg: kg, reps: reps, seconds: seconds),
    SetNotDone() => null,
  };
  if (set < at.length) {
    if (fixed == null) {
      out.removeAt(at[set]);
    } else {
      out[at[set]] = fixed;
    }
    return out;
  }
  if (fixed == null) return out;
  // After the step's last set, else before the first set of a later step.
  int insert = out.length;
  if (at.isNotEmpty) {
    insert = at.last + 1;
  } else {
    for (int i = 0; i < out.length; i++) {
      if (out[i].step > step) {
        insert = i;
        break;
      }
    }
  }
  return out..insert(insert, fixed);
}
