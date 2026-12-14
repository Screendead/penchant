import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/loads_draft.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/train_setup.dart' show equipmentWord;
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The loads [kit] (dumbbells or a kettlebell) can be set to: plates on
/// handles, or weights that come whole. Saves the profile's rack itself, or
/// with [onDone] (first run, before there is a profile) hands the rack back
/// instead: null for "any load".
class LoadsEditorPage extends ConsumerStatefulWidget {
  const LoadsEditorPage({
    super.key,
    required this.kit,
    this.initial,
    this.pounds,
    this.onDone,
  }) : assert(kit == Equipment.dumbbells || kit == Equipment.kettlebell);

  final Equipment kit;

  /// With [onDone]: the rack to start from. Otherwise the profile's is.
  final Rack? initial;

  /// With [onDone]: the unit to show. Otherwise the profile's is.
  final bool? pounds;
  final ValueChanged<Rack?>? onDone;

  static const String eyebrow = 'Kit and loads';
  static const String adjustableMode = 'Adjustable';
  static const String platesMode = 'Plates';
  static const String fixedMode = 'Fixed';
  static const String rangeLabel = 'Its settings';
  static String lightest(String unit) => 'Lightest, $unit';
  static String heaviest(String unit) => 'Heaviest, $unit';
  static String increment(String unit) => 'Goes up in, $unit';
  static const String presetsLabel = 'Or a common set';
  static const String handlesLabel = 'Handles';
  static const String howMany = 'How many';
  static String eachWeighs(String unit) => 'Each weighs, $unit';
  static const String platesLabel = 'Plates';
  static const String noPlates = 'No plates yet. Add the sizes you have.';
  static const String addPlate = 'Add a plate size';
  static const String addPlateTitle = 'Add a plate size';
  static const String otherPlate = 'Another size';
  static const String plateLabel = 'Each plate weighs';
  static String whichLabel(String unit) => 'Which do you have? $unit';
  static const String otherWeight = 'Another weight';
  static const String otherWeightTitle = 'Another weight';
  static const String weightLabel = 'It weighs';
  static const String countLabel = 'How many of each';
  static const String oneOfEach = 'One of each';
  static const String pairOfEach = 'A pair of each';
  static const String madeLabel = 'Loads you can make';
  static const String pairTitle = 'A pair, each hand';
  static const String aloneTitle = 'One alone';
  static const String oneTitle = 'One';
  static const String pairListTitle = 'A pair';
  static const String showAll = 'Show every load';
  static const String showFewer = 'Show fewer';
  static const String playerTitle = 'The player offers only these';
  static const String playerBody =
      'Its load stepper snaps from one load you can make to the next, and '
      'your coach plans with the same list.';
  static const String thinned =
      ' With more than 40, your coach is sent 40 of them, spread evenly.';
  static const String nothingTitle = 'Nothing to make yet';
  static String nothingBody(String kit) =>
      'Saved like this, ${kit.toLowerCase()} take any load: the player steps '
      'by 2.5 kg or 5 lb.';
  static const String anyLoad = 'Use any load instead';
  static String remove(String kit) => 'I don’t have ${kit.toLowerCase()}';
  static const String save = 'Save';
  static const String fullList = 'That is all the list holds.';
  static String tooHeavy(String max) => 'Up to $max.';

  static String title(Equipment kit) =>
      kit == Equipment.kettlebell ? 'Kettlebells' : 'Dumbbells';

  /// Opens the editor for the profile's [kit], saving as it closes.
  static Future<void> open(BuildContext context, Equipment kit) =>
      pushSettings<void>(context, LoadsEditorPage(kit: kit));

  @override
  ConsumerState<LoadsEditorPage> createState() => _LoadsEditorPageState();
}

class _LoadsEditorPageState extends ConsumerState<LoadsEditorPage> {
  late final TrainingProfile? _profile = widget.onDone == null
      ? ref.read(trainingProfileProvider).value
      : null;
  late final bool _pounds = widget.pounds ?? _profile?.liftsInPounds ?? false;
  late final Rack? _stored = widget.onDone == null
      ? rackOf(_profile?.kit, widget.kit)
      : widget.initial;
  late LoadsDraft _draft = LoadsDraft.of(_stored, widget.kit, pounds: _pounds);
  bool _saving = false;
  bool _allOne = false;
  bool _allPair = false;
  double _countFrom = 0;
  double? _lastTop;

  bool get _dumbbells => widget.kit == Equipment.dumbbells;
  String get _unit => loadUnit(pounds: _pounds);
  String get _kitWord => LoadsEditorPage.title(widget.kit);

  void _set(LoadsDraft next) => setState(() => _draft = next);

  Future<void> _save(Rack? rack) async {
    if (widget.onDone case final ValueChanged<Rack?> done) {
      done(rack);
      Navigator.of(context).pop();
      return;
    }
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _saving = true);
    final bool saved = await saveProfileEdit(
      ref,
      messenger,
      withLoads(widget.kit, rack),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  Future<void> _remove() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    if (await saveProfileEdit(ref, messenger, withKit(widget.kit, false))) {
      navigator.pop();
    }
  }

  String? _refuse(double kg) => kg > maxRackKg
      ? LoadsEditorPage.tooHeavy(
          loadWords(maxRackKg, pounds: _pounds, fine: true),
        )
      : null;

  Future<void> _addPlate() async {
    final List<double> offered = <double>[
      for (final double shown in commonPlates(pounds: _pounds))
        if (!_draft.plateRows.any(
          (Plates p) => shownLoad(p.kg, pounds: _pounds, fine: true) == shown,
        ))
          shown,
    ];
    final double? picked = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: Colors.transparent,
      // The sheet inside draws its own frame; this clear host has none.
      shape: const RoundedRectangleBorder(),
      builder: (BuildContext context) => TrainSheet(
        title: LoadsEditorPage.addPlateTitle,
        children: <Widget>[
          TrainChoiceChips<double>(
            options: <(double, String)>[
              for (final double shown in offered)
                (shown, '${weightNumber(shown)} $_unit'),
            ],
            selected: const <double>{},
            onTap: (double shown) => Navigator.of(context).pop(shown),
          ),
          const SizedBox(height: DialSpace.s),
          Align(
            alignment: Alignment.centerLeft,
            child: TrainButton(
              label: LoadsEditorPage.otherPlate,
              kind: TrainButtonKind.quiet,
              expand: false,
              flush: true,
              icon: const StrokeIcon(DialGlyph.plus),
              onPressed: () => Navigator.of(context).pop(-1.0),
            ),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final double? kg = picked > 0
        ? kgOf(picked, pounds: _pounds)
        : await askForWeight(
            context,
            title: LoadsEditorPage.otherPlate,
            label: LoadsEditorPage.plateLabel,
            pounds: _pounds,
            refuse: _refuse,
          );
    if (kg != null && mounted) _set(_draft.withPlateSize(kg));
  }

  Future<void> _addWeight() async {
    final double? kg = await askForWeight(
      context,
      title: LoadsEditorPage.otherWeightTitle,
      label: LoadsEditorPage.weightLabel,
      pounds: _pounds,
      refuse: _refuse,
    );
    if (kg != null && mounted && !_draft.hasWeight(kg)) {
      _set(_draft.toggledWeight(kg));
    }
  }

  // A list of values for the stepper that always holds [current].
  List<double> _with(List<double> steps, double current) =>
      steps.any((double s) => (s - current).abs() < 1e-6)
      ? steps
      : (<double>[...steps, current]..sort());

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final LoadsView view = loadsView(_draft, widget.kit, pounds: _pounds);
    final double? top = view.top;
    if (top != _lastTop) {
      _countFrom = _lastTop ?? 0;
      _lastTop = top;
    }
    final Rack? rack = _draft.rack;
    final bool owned = _profile?.equipment.contains(widget.kit) ?? false;
    return TrainRoute(
      eyebrow: LoadsEditorPage.eyebrow,
      title: _kitWord,
      pinned: TrainButton(
        label: LoadsEditorPage.save,
        large: true,
        onPressed: _saving ? null : () => _save(rack),
      ),
      children: <Widget>[
        TrainChoiceChips<LoadsMode>(
          options: const <(LoadsMode, String)>[
            (LoadsMode.adjustable, LoadsEditorPage.adjustableMode),
            (LoadsMode.plates, LoadsEditorPage.platesMode),
            (LoadsMode.fixed, LoadsEditorPage.fixedMode),
          ],
          selected: <LoadsMode>{_draft.mode},
          even: true,
          onTap: (LoadsMode mode) => _set(_draft.withMode(mode)),
        ),
        settingsGap,
        AnimatedSwitcher(
          duration: trainDuration(context, TrainMotion.stepChange),
          switchInCurve: DialMotion.enter,
          switchOutCurve: DialMotion.exit,
          layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
            alignment: Alignment.topCenter,
            children: <Widget>[...previous, ?current],
          ),
          child: KeyedSubtree(
            key: ValueKey<LoadsMode>(_draft.mode),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: switch (_draft.mode) {
                LoadsMode.adjustable => _adjustable(),
                LoadsMode.plates => _plates(train),
                LoadsMode.fixed => _fixed(train),
              },
            ),
          ),
        ),
        const SizedBox(height: DialSpace.l),
        const TrainSectionLabel(LoadsEditorPage.madeLabel),
        AnimatedSize(
          duration: trainDuration(context, TrainMotion.setDone),
          curve: DialMotion.enter,
          alignment: Alignment.topCenter,
          child: rack == null
              ? TrainNotice(
                  title: LoadsEditorPage.nothingTitle,
                  body: LoadsEditorPage.nothingBody(_kitWord),
                )
              : TrainCard(hue: train.accent, child: _made(view, train)),
        ),
        const SizedBox(height: DialSpace.s),
        TrainNotice(
          icon: const TrainIcon(TrainGlyph.dumbbell),
          title: LoadsEditorPage.playerTitle,
          body:
              LoadsEditorPage.playerBody +
              (view.one.length > maxCoachLoads ||
                      (view.pair?.length ?? 0) > maxCoachLoads
                  ? LoadsEditorPage.thinned
                  : ''),
        ),
        if (widget.onDone == null && (_stored != null || owned)) ...<Widget>[
          const SizedBox(height: DialSpace.l),
          if (_stored != null)
            Center(
              child: TrainButton(
                label: LoadsEditorPage.anyLoad,
                kind: TrainButtonKind.quiet,
                expand: false,
                onPressed: _saving ? null : () => _save(null),
              ),
            ),
          if (owned)
            Center(
              child: TrainButton(
                label: LoadsEditorPage.remove(_kitWord),
                kind: TrainButtonKind.quiet,
                danger: true,
                expand: false,
                onPressed: _saving ? null : _remove,
              ),
            ),
        ],
      ],
    );
  }

  List<Widget> _adjustable() {
    final DialRange shown = shownRange(_draft.range, pounds: _pounds);
    final double maxShown = shownLoad(maxRackKg, pounds: _pounds, fine: true);
    void setRange(DialRange next) =>
        _set(_draft.withRange(next, pounds: _pounds));
    int at(List<double> values, double v) =>
        values.indexWhere((double x) => (x - v).abs() < 1e-6);
    final List<double> starts = _with(dialStarts(pounds: _pounds), shown.from);
    final List<double> bys = _with(dialIncrements(pounds: _pounds), shown.by);
    final double most = snapRange((
      from: shown.from,
      to: maxShown,
      by: shown.by,
    ), maxShown: maxShown).to;
    final List<double> tops = <double>[
      for (final double w in rangeSettings((
        from: shown.from,
        to: most,
        by: shown.by,
      )).skip(1))
        w,
    ];
    final List<({String name, DialRange range})> presets = dialPresets(
      pounds: _pounds,
    );
    bool matches(DialRange r) =>
        (r.from - shown.from).abs() < 1e-6 &&
        (r.to - shown.to).abs() < 1e-6 &&
        (r.by - shown.by).abs() < 1e-6;
    return <Widget>[
      const TrainSectionLabel(LoadsEditorPage.rangeLabel),
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TrainRows(
          inset: 16,
          children: <Widget>[
            TrainStepperRow(
              label: LoadsEditorPage.lightest(_unit),
              values: <String>[for (final double v in starts) weightNumber(v)],
              index: at(starts, shown.from),
              onChanged: (int i) =>
                  setRange((from: starts[i], to: shown.to, by: shown.by)),
            ),
            if (tops.isNotEmpty)
              TrainStepperRow(
                label: LoadsEditorPage.heaviest(_unit),
                values: <String>[for (final double v in tops) weightNumber(v)],
                index: at(tops, shown.to).clamp(0, tops.length - 1),
                onChanged: (int i) =>
                    setRange((from: shown.from, to: tops[i], by: shown.by)),
              ),
            TrainStepperRow(
              label: LoadsEditorPage.increment(_unit),
              values: <String>[for (final double v in bys) weightNumber(v)],
              index: at(bys, shown.by),
              onChanged: (int i) =>
                  setRange((from: shown.from, to: shown.to, by: bys[i])),
            ),
            if (_dumbbells)
              TrainStepperRow(
                label: LoadsEditorPage.howMany,
                values: const <String>['1', '2'],
                index: _draft.count - 1,
                onChanged: (int i) => _set(_draft.copyWith(count: i + 1)),
              ),
          ],
        ),
      ),
      settingsGap,
      const TrainSectionLabel(LoadsEditorPage.presetsLabel),
      TrainChoiceChips<int>(
        options: <(int, String)>[
          for (int i = 0; i < presets.length; i++) (i, presets[i].name),
        ],
        selected: <int>{
          for (int i = 0; i < presets.length; i++)
            if (matches(presets[i].range)) i,
        },
        dense: true,
        onTap: (int i) => setRange(presets[i].range),
      ),
    ];
  }

  List<Widget> _plates(TrainColors train) {
    final List<double> steps = _with(<double>[
      for (final double s in handleSteps(pounds: _pounds))
        kgOf(s, pounds: _pounds),
    ], _draft.handleKg);
    final int handleAt = steps.indexWhere(
      (double kg) => (kg - _draft.handleKg).abs() < 1e-6,
    );
    return <Widget>[
      const TrainSectionLabel(LoadsEditorPage.handlesLabel),
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TrainRows(
          inset: 16,
          children: <Widget>[
            if (_dumbbells)
              TrainStepperRow(
                label: LoadsEditorPage.howMany,
                values: const <String>['1', '2'],
                index: _draft.handles - 1,
                onChanged: (int i) => _set(_draft.copyWith(handles: i + 1)),
              ),
            TrainStepperRow(
              label: LoadsEditorPage.eachWeighs(_unit),
              values: <String>[
                for (final double kg in steps)
                  loadNumber(kg, pounds: _pounds, fine: true),
              ],
              index: handleAt,
              onChanged: (int i) => _set(_draft.copyWith(handleKg: steps[i])),
            ),
          ],
        ),
      ),
      settingsGap,
      const TrainSectionLabel(LoadsEditorPage.platesLabel),
      if (_draft.plateRows.isEmpty)
        const SettingsFoot(LoadsEditorPage.noPlates)
      else
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TrainRows(
            inset: 16,
            children: <Widget>[
              for (final Plates p in _draft.plateRows) _plateRow(p, train),
            ],
          ),
        ),
      if (_draft.canAddPlateSize)
        Align(
          alignment: Alignment.centerLeft,
          child: TrainButton(
            label: LoadsEditorPage.addPlate,
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            icon: const StrokeIcon(DialGlyph.plus),
            onPressed: _addPlate,
          ),
        ),
    ];
  }

  Widget _plateRow(Plates p, TrainColors train) {
    // Plates go on in pairs, one each end; an odd count already stored
    // stays reachable.
    final List<int> counts = <int>{
      for (int c = 0; c <= maxPlatesOfASize; c += 2) c,
      p.count,
    }.toList()..sort();
    return TrainStepperRow(
      label: loadWords(p.kg, pounds: _pounds, fine: true),
      leading: TrainLoadGlyph(
        plates: <double>[p.kg],
        hue: train.accent,
        size: const Size(52, 34),
      ),
      values: <String>[for (final int c in counts) '$c'],
      index: counts.indexOf(p.count),
      onChanged: (int i) => _set(_draft.withPlateCount(p.kg, counts[i])),
    );
  }

  List<Widget> _fixed(TrainColors train) {
    final List<double> common = commonWeights(widget.kit, pounds: _pounds);
    final Set<double> chosen = <double>{
      for (final double kg in _draft.weights)
        shownLoad(kg, pounds: _pounds, fine: true),
    };
    final List<double> shown = <double>{...common, ...chosen}.toList()..sort();
    return <Widget>[
      TrainSectionLabel(LoadsEditorPage.whichLabel(_unit)),
      TrainChoiceChips<double>(
        options: <(double, String)>[
          for (final double w in shown) (w, weightNumber(w)),
        ],
        selected: chosen,
        hue: train.accent,
        onTap: (double w) =>
            _set(_draft.toggledWeight(kgOf(w, pounds: _pounds))),
      ),
      if (_draft.weights.length < maxListWeights)
        Align(
          alignment: Alignment.centerLeft,
          child: TrainButton(
            label: LoadsEditorPage.otherWeight,
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            icon: const StrokeIcon(DialGlyph.plus),
            onPressed: _addWeight,
          ),
        )
      else
        const SettingsFoot(LoadsEditorPage.fullList),
      if (_dumbbells) ...<Widget>[
        const SizedBox(height: DialSpace.l),
        const TrainSectionLabel(LoadsEditorPage.countLabel),
        TrainChoiceChips<int>(
          options: const <(int, String)>[
            (1, LoadsEditorPage.oneOfEach),
            (2, LoadsEditorPage.pairOfEach),
          ],
          selected: <int>{_draft.count},
          even: true,
          onTap: (int n) => _set(_draft.copyWith(count: n)),
        ),
      ],
    ];
  }

  Widget _made(LoadsView view, TrainColors train) {
    final double? top = view.top;
    final bool plates = _draft.plates;
    final List<double>? pair = view.pair;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (plates && top != null) ...<Widget>[
          Row(
            children: <Widget>[
              TrainLoadGlyph(
                plates: view.topPlates,
                hue: train.accent,
                size: const Size(132, 48),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TrainCountUp(
                  value: top,
                  from: _countFrom,
                  format: weightNumber,
                  unit: _unit,
                  size: TrainNumeralSize.m,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (pair != null) ...<Widget>[
          _LoadList(
            title: plates
                ? LoadsEditorPage.pairTitle
                : LoadsEditorPage.pairListTitle,
            loads: pair,
            unit: _unit,
            note: view.pairNote,
            all: _allPair,
            each: !plates,
            onAll: () => setState(() => _allPair = !_allPair),
          ),
          const SizedBox(height: 16),
        ],
        _LoadList(
          title: plates ? LoadsEditorPage.aloneTitle : LoadsEditorPage.oneTitle,
          loads: view.one,
          unit: _unit,
          note: view.oneNote,
          all: _allOne,
          onAll: () => setState(() => _allOne = !_allOne),
        ),
      ],
    );
  }
}

// One way of loading: its name, every load as a tag (or the range and count
// past 16, with a way to see them all), and what limits it.
class _LoadList extends StatelessWidget {
  const _LoadList({
    required this.title,
    required this.loads,
    required this.unit,
    required this.note,
    required this.all,
    required this.onAll,
    this.each = false,
  });

  static const int _shownWhole = 16;

  final String title;
  final List<double> loads;
  final String unit;
  final String? note;
  final bool all;
  final VoidCallback onAll;

  // Fixed weights in a pair read "8 kg each".
  final bool each;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool whole = loads.length <= _shownWhole || all;
    final String last = each ? '$unit each' : unit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          title,
          style: DialTypeScale.label.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        if (loads.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: whole
                ? <Widget>[
                    for (int i = 0; i < loads.length; i++)
                      TrainTag(
                        i == loads.length - 1
                            ? '${weightNumber(loads[i])} $last'
                            : weightNumber(loads[i]),
                      ),
                  ]
                : <Widget>[
                    TrainTag(
                      '${weightNumber(loads.first)} to '
                      '${weightNumber(loads.last)} $unit',
                    ),
                    TrainTag('${loads.length} loads'),
                  ],
          ),
        ],
        if (note != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(note!, style: DialTypeScale.bodyS.copyWith(color: dial.muted)),
        ],
        if (loads.length > _shownWhole)
          Align(
            alignment: Alignment.centerLeft,
            child: TrainButton(
              label: all ? LoadsEditorPage.showFewer : LoadsEditorPage.showAll,
              kind: TrainButtonKind.quiet,
              expand: false,
              flush: true,
              onPressed: onAll,
            ),
          ),
      ],
    );
  }
}

/// The words for a kit row's loads, or the prompt to set them.
String kitLoadsDetail(TrainingProfile p, Equipment kit) =>
    rackSummary(rackOf(p.kit, kit), kit, pounds: p.liftsInPounds) ??
    'Any load: set what you have';

/// The kit's name as the editor's title uses it.
String kitWord(Equipment kit) =>
    takesLoads(kit) ? LoadsEditorPage.title(kit) : equipmentWord(kit);
