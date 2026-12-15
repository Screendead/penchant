// Settings > Food > Children (docs/fitness/coach-kitchen.md, "Children"):
// the children the household cooks for, each as the parent records them.
// The coach plans from these; it never sets any of them.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/kitchen/child_food.dart' show canonicalAllergen;
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/dial_page.dart' show SectionLabel;
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

const String _eyebrow = 'Food';

abstract final class ChildrenWords {
  static const String title = 'Children';
  static const String none = 'None';
  static const String add = 'Add a child';
  static const String foot =
      'The app plans from what you tell it; your child’s dietitian decides '
      'reintroduction.';
  static const String newTitle = 'A child';
  static const String name = 'Name or nickname';
  static const String born = 'Date of birth';
  static const String pickBorn = 'Choose';
  static const String eats = 'Plan their meals';
  static const String eatsDetail = 'Their meals and snacks go in the plan.';
  static const String snacks = 'Snacks a day';
  static const String snacksDetail = 'A plain food, like a banana.';
  static const String nameToCoach = 'Tell the coach their name';
  static const String nameToCoachDetail =
      'Otherwise the coach knows them by age alone.';
  static const String allergies = 'Allergies';
  static const String milk = 'Cow’s milk protein';
  static const String kind = 'How it shows, as you were told';
  static const String milkWords = 'Other words for milk to watch for';
  static const String others = 'Other allergies';
  static const String othersHint = 'Egg, sesame';
  static const String clinician = 'What their clinician said';
  static const String mayContain = '“May contain” labels';
  static const String soya = 'Soya';
  static const String bakedMilk = 'Baked milk';
  static const String ladder = 'Milk ladder step';
  static const String ladderBy = 'Set by';
  static const String notes = 'Notes from their clinician';
  static const String milkTitle = 'Main milk';
  static const String formula = 'Formula';
  static const String ml = 'About how much a day, in ml';
  static const String plant = 'Which drink';
  static const String eating = 'Eating';
  static const String texture = 'Texture';
  static const String supplements = 'Supplements';
  static const String supplementsHint = 'Vitamin D drops';
  static const String dislikes = 'Dislikes';
  static const String checked = 'Labels you have checked';
  static const String checkedHint = 'Products safe for them, by name';
  static const String save = 'Save';
  static const String delete = 'Remove';
  static const String saved = 'Saved';
  static const String removed = 'Removed';
  static const String noKey =
      'Not saved: this device has no key yet. Open the app on your other '
      'device or enter your recovery key.';
  static const String notSaid = 'Not said';
  static const String allowed = 'Allowed';
  static const String notAllowed = 'Not allowed';

  static String age(int months) => months < 24
      ? '$months months'
      : '${months ~/ 12} years${months % 12 == 0 ? '' : ' ${months % 12} months'}';
}

String _kindLabel(AllergyKind k) => switch (k) {
  AllergyKind.ige => 'Quick (IgE)',
  AllergyKind.nonIge => 'Delayed (non-IgE)',
  AllergyKind.unknown => 'Not sure',
};

String _mayLabel(MayContain m) => switch (m) {
  MayContain.avoid => 'Avoid',
  MayContain.allow => 'Fine',
  MayContain.ask => 'Ask me',
};

String _byLabel(LadderBy b) => switch (b) {
  LadderBy.dietitian => 'Dietitian',
  LadderBy.doctor => 'Doctor',
  LadderBy.parent => 'Me',
};

String _milkLabel(MilkKind k) => switch (k) {
  MilkKind.breast => 'Breast milk',
  MilkKind.formula => 'Formula',
  MilkKind.plant => 'Plant drink',
  MilkKind.cows => 'Cow’s milk',
  MilkKind.none => 'None',
};

String _plantLabel(PlantDrink p) => switch (p) {
  PlantDrink.oat => 'Oat',
  PlantDrink.soya => 'Soya',
  PlantDrink.pea => 'Pea',
  PlantDrink.coconut => 'Coconut',
  PlantDrink.almond => 'Almond',
  PlantDrink.hemp => 'Hemp',
  PlantDrink.other => 'Other',
};

String _textureLabel(FoodTexture t) => switch (t) {
  FoodTexture.smooth => 'Smooth',
  FoodTexture.mashed => 'Mashed',
  FoodTexture.soft => 'Soft pieces',
  FoodTexture.family => 'Family food',
};

/// One line for a child on the list: their age and allergies.
String childLine(Dependent d, DateTime now) => <String>[
  ChildrenWords.age(d.ageMonths(now)),
  for (final ChildAllergyEntry a in d.allergies) a.milk ? 'cow’s milk' : a.name,
].join(' · ');

/// Settings' Food row for the children.
class ChildrenRow extends ConsumerWidget {
  const ChildrenRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<LoggedDependent> kids =
        ref.watch(dependentsProvider).value ?? const <LoggedDependent>[];
    return CardRow(
      label: ChildrenWords.title,
      value: Text(
        kids.isEmpty
            ? ChildrenWords.none
            : kids.map((LoggedDependent d) => d.entry.name).join(', '),
      ),
      glyph: DialGlyph.right,
      onTap: () => pushSettings<void>(context, const ChildrenPage()),
    );
  }
}

class ChildrenPage extends ConsumerWidget {
  const ChildrenPage({super.key});

  static const Key addButton = Key('children-add');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LoggedDependent>> kids = ref.watch(
      dependentsProvider,
    );
    final DateTime now = clock.now();
    return TrainRoute(
      eyebrow: _eyebrow,
      title: ChildrenWords.title,
      children: <Widget>[
        switch (kids) {
          AsyncData(:final List<LoggedDependent> value) when value.isNotEmpty =>
            DialCard(
              top: 0,
              children: <Widget>[
                for (final LoggedDependent d in value)
                  CardRow(
                    label: d.entry.name,
                    subtitle: childLine(d.entry, now),
                    glyph: DialGlyph.right,
                    onTap: () =>
                        pushSettings<void>(context, ChildEditPage(child: d)),
                  ),
              ],
            ),
          AsyncData() => TrainEmpty(
            art: InkArt.child,
            hue: TrainColors.of(context).sun,
          ),
          _ => const SettingsLoading(),
        },
        const SizedBox(height: DialSpace.m),
        TrainButton(
          key: addButton,
          label: ChildrenWords.add,
          kind: TrainButtonKind.quiet,
          onPressed: () => pushSettings<void>(context, const ChildEditPage()),
        ),
        const SettingsFoot(ChildrenWords.foot),
      ],
    );
  }
}

/// A comma list as typed, trimmed and each within [max].
List<String> _list(String text, int count, int max) => <String>[
  for (final String s in text.split(','))
    if (s.trim().isNotEmpty && s.trim().length <= max) s.trim(),
].take(count).toList();

class ChildEditPage extends ConsumerStatefulWidget {
  const ChildEditPage({super.key, this.child});

  /// Null for a new child.
  final LoggedDependent? child;

  static const Key nameField = Key('child-name');
  static const Key saveButton = Key('child-save');
  static const Key snacksRow = Key('child-snacks');

  @override
  ConsumerState<ChildEditPage> createState() => _ChildEditPageState();
}

class _ChildEditPageState extends ConsumerState<ChildEditPage> {
  late final Dependent? _had = widget.child?.entry;
  late final TextEditingController _name = TextEditingController(
    text: _had?.name ?? '',
  );
  late DateTime? _born = _had?.born;
  late bool _eats = _had?.eats ?? true;
  late int? _snacks = _had?.snacks;
  late bool _nameToCoach = _had?.nameToCoach ?? false;
  late ChildAllergyEntry? _milk = _had?.allergies
      .where((ChildAllergyEntry a) => a.milk)
      .firstOrNull;
  late final TextEditingController _milkWords = TextEditingController(
    text: _milk?.aliases.join(', ') ?? '',
  );
  late final TextEditingController _others = TextEditingController(
    text: _had?.allergies
        .where((ChildAllergyEntry a) => !a.milk)
        .map((ChildAllergyEntry a) => a.name)
        .join(', '),
  );
  late MayContain? _mayContain = _had?.mayContain;
  late bool? _soya = _had?.soya;
  late bool? _bakedMilk = _had?.bakedMilk;
  late LadderStep? _ladder = _had?.ladder;
  late MainMilk? _mainMilk = _had?.mainMilk;
  late final TextEditingController _formula = TextEditingController(
    text: _mainMilk?.formula ?? '',
  );
  late final TextEditingController _ml = TextEditingController(
    text: _mainMilk?.ml?.toString() ?? '',
  );
  late FoodTexture? _texture = _had?.texture;
  late final TextEditingController _supplements = TextEditingController(
    text: _had?.supplements.join(', ') ?? '',
  );
  late final TextEditingController _dislikes = TextEditingController(
    text: _had?.dislikes ?? '',
  );
  late final TextEditingController _notes = TextEditingController(
    text: _had?.notes ?? '',
  );
  late final TextEditingController _checked = TextEditingController(
    text: _had?.checked.join(', ') ?? '',
  );
  bool _busy = false;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _name,
      _milkWords,
      _others,
      _formula,
      _ml,
      _supplements,
      _dislikes,
      _notes,
      _checked,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _text(TextEditingController c, int max) {
    final String t = c.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return t.isEmpty ? null : (t.length <= max ? t : t.substring(0, max));
  }

  Dependent? get _edited {
    final String? name = _text(_name, DependentBounds.name);
    final DateTime? born = _born;
    if (name == null || born == null) return null;
    final MainMilk? m = _mainMilk;
    final int? ml = int.tryParse(_ml.text.trim());
    return Dependent(
      name: name,
      born: born,
      at: clock.now(),
      eats: _eats,
      snacks: _snacks,
      nameToCoach: _nameToCoach,
      allergies: _allergies(),
      mayContain: _mayContain,
      soya: _soya,
      bakedMilk: _bakedMilk,
      ladder: _ladder,
      mainMilk: m == null
          ? null
          : MainMilk(
              kind: m.kind,
              formula: m.kind == MilkKind.formula
                  ? _text(_formula, DependentBounds.formula)
                  : null,
              plant: m.kind == MilkKind.plant ? m.plant : null,
              ml:
                  m.kind == MilkKind.breast ||
                      m.kind == MilkKind.none ||
                      ml == null
                  ? null
                  : ml.clamp(0, DependentBounds.maxMl),
            ),
      texture: _texture,
      supplements: _list(
        _supplements.text,
        DependentBounds.supplements,
        DependentBounds.supplement,
      ),
      dislikes: _text(_dislikes, DependentBounds.dislikes),
      notes: _text(_notes, DependentBounds.notes),
      checked: _list(
        _checked.text,
        DependentBounds.checked,
        DependentBounds.checkedName,
      ),
    );
  }

  // Milk typed under other allergies ("dairy", "cow's milk") is the milk
  // allergy, so its words are the checks' whole list.
  List<ChildAllergyEntry> _allergies() {
    final List<String> others = _list(
      _others.text,
      DependentBounds.allergies - 1,
      DependentBounds.allergyName,
    );
    final ChildAllergyEntry? milk =
        _milk ??
        (others.any((String o) => canonicalAllergen(o) == 'milk')
            ? const ChildAllergyEntry(name: 'milk')
            : null);
    return <ChildAllergyEntry>[
      if (milk != null)
        ChildAllergyEntry(
          name: 'milk',
          kind: milk.kind,
          aliases: _list(
            _milkWords.text,
            DependentBounds.aliases,
            DependentBounds.allergyName,
          ),
        ),
      for (final String other in others)
        if (canonicalAllergen(other) != 'milk') ChildAllergyEntry(name: other),
    ];
  }

  Future<void> _write(DependentWrite change, String done) async {
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final DependentStore store = ref.read(dependentStoreProvider);
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    final SentWrite sent;
    try {
      sent = await store.write(uid, change);
    } on CoachStateRefused {
      if (mounted) setState(() => _busy = false);
      showUndoBar(messenger, const TextSpan(text: ChildrenWords.noKey));
      return;
    }
    navigator.pop();
    showUndoBar(messenger, TextSpan(text: done));
    unawaited(settleDependent(rejected, sent, change));
  }

  void _save() {
    final Dependent? d = _edited;
    if (d == null) return;
    final LoggedDependent? had = widget.child;
    unawaited(
      _write(
        DependentWrite(
          had?.id ?? ref.read(dependentStoreProvider).newId(),
          createdAt: had?.createdAt ?? clock.now(),
          creates: had == null,
          entry: d,
          baseRev: had?.rev,
        ),
        ChildrenWords.saved,
      ),
    );
  }

  void _remove() {
    final LoggedDependent? had = widget.child;
    if (had == null) return;
    unawaited(
      _write(
        DependentWrite(
          had.id,
          createdAt: had.createdAt,
          creates: false,
          baseRev: had.rev,
        ),
        ChildrenWords.removed,
      ),
    );
  }

  Future<void> _pickBorn() async {
    final DateTime now = clock.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _born ?? DateTime(now.year - 1, now.month, now.day),
      firstDate: DateTime(now.year - 18, now.month, now.day),
      lastDate: now,
    );
    if (picked != null) setState(() => _born = picked);
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    int max = 200,
    Key? key,
    TextInputType? keyboard,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(top: DialSpace.s),
    child: TextField(
      key: key,
      controller: c,
      keyboardType: keyboard,
      maxLines: lines,
      minLines: 1,
      inputFormatters: <TextInputFormatter>[
        LengthLimitingTextInputFormatter(max),
      ],
      decoration: InputDecoration(labelText: label, hintText: hint),
      onChanged: (_) => setState(() {}),
    ),
  );

  Widget _chips<T>(
    String label,
    List<(T, String)> options,
    T? selected,
    ValueChanged<T?> onPick,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      SectionLabel(label),
      TrainChoiceChips<T>(
        options: options,
        selected: <T>{?selected},
        dense: true,
        onTap: (T v) => setState(() => onPick(v == selected ? null : v)),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final DateTime now = clock.now();
    final DateTime? born = _born;
    final MainMilk? milk = _mainMilk;
    final bool ready = _edited != null && !_busy;
    final List<(bool?, String)> yesNo = <(bool?, String)>[
      (true, ChildrenWords.allowed),
      (false, ChildrenWords.notAllowed),
    ];
    return TrainRoute(
      eyebrow: ChildrenWords.title,
      title: _had?.name ?? ChildrenWords.newTitle,
      pinned: TrainButton(
        key: ChildEditPage.saveButton,
        label: ChildrenWords.save,
        large: true,
        onPressed: ready ? _save : null,
      ),
      children: <Widget>[
        _field(
          _name,
          ChildrenWords.name,
          max: DependentBounds.name,
          key: ChildEditPage.nameField,
        ),
        DialCard(
          top: DialSpace.m,
          children: <Widget>[
            CardRow(
              label: ChildrenWords.born,
              subtitle: born == null
                  ? null
                  : ChildrenWords.age(
                      Dependent(name: '-', born: born, at: now).ageMonths(now),
                    ),
              value: Text(
                born == null
                    ? ChildrenWords.pickBorn
                    : DateFormat.yMMMd(formatLocale).format(born),
              ),
              glyph: DialGlyph.right,
              onTap: _pickBorn,
            ),
            TrainSwitchRow(
              title: ChildrenWords.eats,
              detail: ChildrenWords.eatsDetail,
              value: _eats,
              onChanged: (bool v) => setState(() => _eats = v),
            ),
            if (_eats)
              TrainStepperRow(
                key: ChildEditPage.snacksRow,
                label: ChildrenWords.snacks,
                detail: ChildrenWords.snacksDetail,
                values: <String>[
                  for (int n = 0; n <= DependentBounds.maxSnacks; n++) '$n',
                ],
                index:
                    _snacks ??
                    Dependent(
                      name: '-',
                      born: born ?? now,
                      at: now,
                    ).snacksADay(now),
                width: 120,
                onChanged: (int n) => setState(() => _snacks = n),
              ),
            TrainSwitchRow(
              title: ChildrenWords.nameToCoach,
              detail: ChildrenWords.nameToCoachDetail,
              value: _nameToCoach,
              onChanged: (bool v) => setState(() => _nameToCoach = v),
            ),
          ],
        ),
        const SectionLabel(ChildrenWords.allergies),
        DialCard(
          top: 0,
          children: <Widget>[
            TrainSwitchRow(
              title: ChildrenWords.milk,
              value: _milk != null,
              onChanged: (bool v) => setState(
                () => _milk = v
                    ? const ChildAllergyEntry(
                        name: 'milk',
                        kind: AllergyKind.unknown,
                      )
                    : null,
              ),
            ),
          ],
        ),
        if (_milk case final ChildAllergyEntry m) ...<Widget>[
          _chips<AllergyKind>(
            ChildrenWords.kind,
            <(AllergyKind, String)>[
              for (final AllergyKind k in AllergyKind.values)
                (k, _kindLabel(k)),
            ],
            m.kind,
            (AllergyKind? k) => _milk = ChildAllergyEntry(
              name: 'milk',
              kind: k ?? AllergyKind.unknown,
            ),
          ),
          _field(
            _milkWords,
            ChildrenWords.milkWords,
            max: DependentBounds.allergyName * 4,
          ),
        ],
        _field(
          _others,
          ChildrenWords.others,
          hint: ChildrenWords.othersHint,
          max: 300,
        ),
        _chips<MayContain>(
          ChildrenWords.mayContain,
          <(MayContain, String)>[
            for (final MayContain m in MayContain.values) (m, _mayLabel(m)),
          ],
          _mayContain,
          (MayContain? m) => _mayContain = m,
        ),
        _chips<bool?>(ChildrenWords.soya, yesNo, _soya, (bool? v) => _soya = v),
        if (_milk != null) ...<Widget>[
          _chips<bool?>(
            ChildrenWords.bakedMilk,
            yesNo,
            _bakedMilk,
            (bool? v) => _bakedMilk = v,
          ),
          _chips<int>(
            ChildrenWords.ladder,
            <(int, String)>[
              for (int s = 0; s <= DependentBounds.maxLadderStep; s++)
                (s, '$s'),
            ],
            _ladder?.step,
            (int? s) => _ladder = s == null
                ? null
                : LadderStep(
                    step: s,
                    at: DateTime(now.year, now.month, now.day),
                    by: _ladder?.by,
                  ),
          ),
          if (_ladder case final LadderStep l)
            _chips<LadderBy>(
              ChildrenWords.ladderBy,
              <(LadderBy, String)>[
                for (final LadderBy b in LadderBy.values) (b, _byLabel(b)),
              ],
              l.by,
              (LadderBy? b) =>
                  _ladder = LadderStep(step: l.step, at: l.at, by: b),
            ),
        ],
        _field(
          _notes,
          ChildrenWords.notes,
          max: DependentBounds.notes,
          lines: 3,
        ),
        _chips<MilkKind>(
          ChildrenWords.milkTitle,
          <(MilkKind, String)>[
            for (final MilkKind k in MilkKind.values)
              if (k != MilkKind.cows || _milk == null) (k, _milkLabel(k)),
          ],
          milk?.kind,
          (MilkKind? k) => _mainMilk = k == null ? null : MainMilk(kind: k),
        ),
        if (milk?.kind == MilkKind.formula)
          _field(_formula, ChildrenWords.formula, max: DependentBounds.formula),
        if (milk?.kind == MilkKind.plant)
          _chips<PlantDrink>(
            ChildrenWords.plant,
            <(PlantDrink, String)>[
              for (final PlantDrink p in PlantDrink.values)
                if (p != PlantDrink.soya || _soya != false) (p, _plantLabel(p)),
            ],
            milk!.plant,
            (PlantDrink? p) =>
                _mainMilk = MainMilk(kind: MilkKind.plant, plant: p),
          ),
        if (milk != null &&
            milk.kind != MilkKind.breast &&
            milk.kind != MilkKind.none)
          _field(_ml, ChildrenWords.ml, max: 4, keyboard: TextInputType.number),
        _chips<FoodTexture>(
          ChildrenWords.texture,
          <(FoodTexture, String)>[
            for (final FoodTexture t in FoodTexture.values)
              (t, _textureLabel(t)),
          ],
          _texture,
          (FoodTexture? t) => _texture = t,
        ),
        _field(
          _supplements,
          ChildrenWords.supplements,
          hint: ChildrenWords.supplementsHint,
          max: 240,
        ),
        _field(
          _dislikes,
          ChildrenWords.dislikes,
          max: DependentBounds.dislikes,
        ),
        _field(
          _checked,
          ChildrenWords.checked,
          hint: ChildrenWords.checkedHint,
          max: 600,
          lines: 2,
        ),
        if (widget.child != null) ...<Widget>[
          const SizedBox(height: DialSpace.l),
          TrainButton(
            label: ChildrenWords.delete,
            kind: TrainButtonKind.quiet,
            danger: true,
            onPressed: _busy ? null : _remove,
          ),
        ],
      ],
    );
  }
}
