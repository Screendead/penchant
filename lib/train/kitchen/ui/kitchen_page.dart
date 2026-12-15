// The kitchen (docs/fitness/coach-kitchen.md, "What the person sees"): what
// the coach has recorded from photos of the fridge, freezer and cupboards, by
// place. Each row opens its editor. Editing, not logging: nothing here counts
// toward any total.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/shopping.dart' show kitchenAmountWords;
import 'package:tracker/train/kitchen/ui/cookbook_page.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

class KitchenWords {
  static const String title = 'Kitchen';
  static const String emptyTitle = 'Nothing recorded yet';
  static const String emptyBody =
      'Send your coach photos of your fridge, freezer and cupboards. It notes '
      'what it sees and takes out what your meals use, so one set of photos '
      'lasts.';
  static const String send = 'Send photos to your coach';
  static const String foot =
      'Your coach keeps this list: it takes out what your meals use, and a '
      'new photo of a shelf brings that place up to date.';
  static const String failed = 'Your kitchen didn’t load';
  static const String offline =
      'You’re offline. Changes are kept on this device and saved once you’re '
      'back.';
  static const String opened = 'opened';
  static String place(KitchenPlace p) => switch (p) {
    KitchenPlace.fridge => 'Fridge',
    KitchenPlace.freezer => 'Freezer',
    KitchenPlace.cupboard => 'Cupboards',
  };
  static String placeOne(KitchenPlace p) => switch (p) {
    KitchenPlace.fridge => 'Fridge',
    KitchenPlace.freezer => 'Freezer',
    KitchenPlace.cupboard => 'Cupboard',
  };

  // The editor.
  static const String change = 'Change item';
  static const String name = 'Name';
  static const String amount = 'Amount';
  static const String where = 'Where it is';
  static const String some = 'Some';
  static const String items = 'Items';
  static const String save = 'Save';
  static const String remove = 'Remove from kitchen';
  static const String saved = 'Kitchen item changed';
  static const String removed = 'Removed from your kitchen';
  static const String nameError = 'Give it a name of up to 60 characters.';
  static const String amountError = 'Enter an amount above 0.';
  static const String noKey =
      'Your journal key hasn’t loaded on this device yet, so nothing can be '
      'saved. Try again in a moment.';
}

/// "use by 11 Dec", or that it has passed.
String useByWords(DateTime useBy, DateTime today) => useBy.isBefore(today)
    ? 'use by ${DateFormat.MMMd(formatLocale).format(useBy)}, passed'
    : 'use by ${DateFormat.MMMd(formatLocale).format(useBy)}';

/// The kitchen as a page of its own, for a link from outside the Food place;
/// in the place it is its Kitchen tab ([KitchenView]).
class KitchenPage extends StatelessWidget {
  const KitchenPage({super.key});

  static const String route = '/train/kitchen';

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: route),
      builder: (_) => const KitchenPage(),
    ),
  );

  @override
  Widget build(BuildContext context) => const TrainRoute(
    title: KitchenWords.title,
    children: <Widget>[KitchenView()],
  );
}

/// The kitchen by place, with its own loading: it never waits on the food
/// log.
class KitchenView extends ConsumerWidget {
  const KitchenView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LoggedKitchenItem>> items = ref.watch(
      kitchenItemsProvider,
    );
    final bool locked = ref.watch(sealerProvider) == null;
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final DateTime today = ref.watch(todayProvider);

    final List<Widget> body;
    if (items case AsyncError<List<LoggedKitchenItem>>(:final Object error)) {
      body = <Widget>[
        TrainNotice(
          title: KitchenWords.failed,
          body: firestoreErrorMessage(error),
        ),
      ];
    } else if (locked || !items.hasValue) {
      body = const <Widget>[
        Padding(
          padding: EdgeInsets.only(top: 96),
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      ];
    } else if (items.requireValue.isEmpty) {
      body = <Widget>[
        TrainEmpty(
          art: InkArt.shelf,
          hue: TrainColors.of(context).sun,
          title: KitchenWords.emptyTitle,
          body: KitchenWords.emptyBody,
          action: KitchenWords.send,
          onAction: () => tellCoach(Navigator.of(context), photo: true),
        ),
      ];
    } else {
      final List<LoggedKitchenItem> all = byPlace(items.requireValue);
      body = <Widget>[
        if (offline) ...<Widget>[
          const TrainNotice(title: KitchenWords.offline),
          const SizedBox(height: DialSpace.m),
        ],
        for (final KitchenPlace p in KitchenPlace.values)
          if (all.where((LoggedKitchenItem i) => i.place == p).toList()
              case final List<LoggedKitchenItem> here
              when here.isNotEmpty) ...<Widget>[
            TrainSectionLabel(
              KitchenWords.place(p),
              trailing: Text(
                formatCount(here.length),
                style: foodSmall(context),
              ),
            ),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: DialSpace.m,
                children: <Widget>[
                  for (final LoggedKitchenItem i in here)
                    _ItemRow(item: i, today: today),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.l),
          ],
        const FoodFoot(KitchenWords.foot),
        const SizedBox(height: DialSpace.m),
        TrainButton(
          label: KitchenWords.send,
          kind: TrainButtonKind.outline,
          icon: const TrainIcon(TrainGlyph.camera),
          onPressed: () => tellCoach(Navigator.of(context), photo: true),
        ),
      ];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // First, since people come here to decide what to cook. No count: one
        // would open the book's year-long watch on every visit.
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainInboxRow(
            icon: const TrainIcon(TrainGlyph.book),
            hue: TrainColors.of(context).sun,
            title: CookbookWords.title,
            detail: CookbookWords.link,
            onTap: () => unawaited(CookbookPage.open(context)),
          ),
        ),
        const SizedBox(height: DialSpace.l),
        ...body,
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.today});

  final LoggedKitchenItem item;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final KitchenItem e = item.entry;
    final bool passed = e.useBy != null && e.useBy!.isBefore(today);
    final String detail = <String>[
      if (e.opened) KitchenWords.opened,
      if (e.useBy case final DateTime d) useByWords(d, today),
    ].join(' · ');
    final String amount = kitchenAmountWords(e);
    void open() => unawaited(showKitchenItemSheet(context, item));
    return Semantics(
      button: true,
      label: <String>[e.name, amount, if (detail.isNotEmpty) detail].join(', '),
      hint: 'Changes or removes it',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(DialSpace.m, 12, 12, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(e.name, style: foodTitle(context)),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        style: foodSmall(context).copyWith(
                          color: passed
                              ? TrainColors.of(context).sun.ink
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: DialSpace.s),
              Text(
                amount,
                style: DialTypeScale.label.copyWith(
                  color: amount == 'some'
                      ? dial.muted
                      : Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 6),
              StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showKitchenItemSheet(
  BuildContext context,
  LoggedKitchenItem item,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => KitchenItemSheet(item: item),
);

/// The one editor of a kitchen item: its name, amount and place, or its
/// removal, with Undo.
class KitchenItemSheet extends ConsumerStatefulWidget {
  const KitchenItemSheet({super.key, required this.item});

  final LoggedKitchenItem item;

  @override
  ConsumerState<KitchenItemSheet> createState() => _KitchenItemSheetState();
}

class _KitchenItemSheetState extends ConsumerState<KitchenItemSheet> {
  late final KitchenItem _was = widget.item.entry;
  late final TextEditingController _name = TextEditingController(
    text: _was.name,
  );
  late final TextEditingController _amount = TextEditingController(
    text: _was.amount == null ? '' : formatAmount(_was.amount!),
  );
  late KitchenUnit? _unit = _was.unit;
  late KitchenPlace _place = _was.place;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  double? get _number => switch (parseAmount(_amount.text.trim())) {
    final num n => kitchenAmount(n),
    null => null,
  };

  bool get _amountOk => _unit == null || _number != null;

  KitchenItem? get _edited {
    final String? name = kitchenName(_name.text);
    if (name == null || !_amountOk) return null;
    final KitchenUnit? unit = _unit;
    return _was.copyWith(
      name: name,
      place: _place,
      measure: () => unit == null ? null : (_number!, unit),
      at: clock.now(),
      via: KitchenVia.person,
    );
  }

  Future<void> _write(
    KitchenWrite change,
    String done, {
    KitchenWrite? undo,
  }) async {
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final KitchenStore store = ref.read(kitchenStoreProvider);
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    final bool offline = ref.read(offlineProvider).value ?? false;
    final SentWrite sent;
    try {
      sent = await store.write(uid, change);
    } on CoachStateRefused {
      if (mounted) setState(() => _busy = false);
      showUndoBar(messenger, const TextSpan(text: KitchenWords.noKey));
      return;
    }
    navigator.pop();
    showUndoBar(
      messenger,
      TextSpan(text: done),
      detail: offline ? KitchenWords.offline : null,
      onUndo: undo == null
          ? null
          : () async {
              final SentWrite back = await store.write(uid, undo);
              unawaited(settleKitchen(rejected, back, undo));
            },
    );
    unawaited(settleKitchen(rejected, sent, change));
  }

  void _save() {
    final KitchenItem? e = _edited;
    if (e == null) return;
    unawaited(
      _write(
        KitchenWrite(
          widget.item.id,
          createdAt: widget.item.createdAt,
          creates: false,
          entry: e,
          baseRev: widget.item.rev,
        ),
        KitchenWords.saved,
      ),
    );
  }

  void _remove() => unawaited(
    _write(
      KitchenWrite(
        widget.item.id,
        createdAt: widget.item.createdAt,
        creates: false,
        baseRev: widget.item.rev,
      ),
      KitchenWords.removed,
      undo: KitchenWrite(
        widget.item.id,
        createdAt: widget.item.createdAt,
        creates: true,
        entry: _was,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TrainHue sun = TrainColors.of(context).sun;
    final bool nameOk = kitchenName(_name.text) != null;
    final bool ready = _edited != null && !_busy;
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
                    KitchenWords.change,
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
            key: const ValueKey<String>('kitchen-name'),
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: <TextInputFormatter>[
              LengthLimitingTextInputFormatter(maxKitchenName),
            ],
            decoration: InputDecoration(
              labelText: KitchenWords.name,
              errorText: nameOk ? null : KitchenWords.nameError,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: DialSpace.l),
          const TrainSectionLabel(KitchenWords.amount),
          TrainChoiceChips<KitchenUnit?>(
            even: true,
            hue: sun,
            options: const <(KitchenUnit?, String)>[
              (null, KitchenWords.some),
              (KitchenUnit.g, 'g'),
              (KitchenUnit.ml, 'ml'),
              (KitchenUnit.item, KitchenWords.items),
            ],
            selected: <KitchenUnit?>{_unit},
            onTap: (KitchenUnit? u) => setState(() => _unit = u),
          ),
          if (_unit case final KitchenUnit unit) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            TextField(
              key: const ValueKey<String>('kitchen-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                LengthLimitingTextInputFormatter(7),
              ],
              decoration: InputDecoration(
                labelText: KitchenWords.amount,
                suffixText: unit == KitchenUnit.item ? null : unit.name,
                errorText: _amount.text.trim().isEmpty || _amountOk
                    ? null
                    : KitchenWords.amountError,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: DialSpace.l),
          const TrainSectionLabel(KitchenWords.where),
          TrainChoiceChips<KitchenPlace>(
            even: true,
            hue: sun,
            options: <(KitchenPlace, String)>[
              for (final KitchenPlace p in KitchenPlace.values)
                (p, KitchenWords.placeOne(p)),
            ],
            selected: <KitchenPlace>{_place},
            onTap: (KitchenPlace p) => setState(() => _place = p),
          ),
          const SizedBox(height: DialSpace.xl),
          TrainButton(
            label: KitchenWords.save,
            large: true,
            onPressed: ready ? _save : null,
          ),
          const SizedBox(height: DialSpace.xs),
          TrainButton(
            label: KitchenWords.remove,
            kind: TrainButtonKind.quiet,
            danger: true,
            onPressed: _busy ? null : _remove,
          ),
        ],
      ),
    );
  }
}
