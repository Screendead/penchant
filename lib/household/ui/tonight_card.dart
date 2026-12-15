import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/tonight.dart';
import 'package:tracker/household/ui/household_page.dart'
    show householdStepTimeout;
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart' show MealMade;
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart' show ChildPortions;
import 'package:tracker/train/kitchen/ui/plan_parts.dart' show leftoverWords;
import 'package:tracker/train/ui/train_buttons.dart';
import 'package:tracker/train/ui/train_glyphs.dart';
import 'package:tracker/design/skins/skin_shape.dart';

abstract final class TonightWords {
  static const String tonight = 'Tonight';
  static const String claim = 'I’ll cook';
  static const String release = 'Not me';
  static String leave(String? name) => 'Leave it to ${name ?? 'them'}';
  static const String undo = 'Undo';
  static const String useFirst = 'Use first';
  static const String offline = 'Offline. Saying who cooks needs a connection.';
  static const String notSaved =
      'Not saved. Saying who cooks needs a connection.';
  static String alreadyCooked(String who) => '$who already marked it cooked.';
  static const String gone =
      'Tonight’s dinner changed on the other phone. This is the new plan.';
  static const String failed = 'Not saved. Try again in a moment.';

  static String other(String? name) => name ?? 'The other member';

  static const String nobody = 'Nobody’s cooking yet';
  static const String you = 'You’re cooking';
  static String them(String? name) => '${other(name)} is cooking';
  static String both(String? name) =>
      'You and ${name ?? 'the other member'} are cooking';

  static String saved(Set<String> cooks, Tonight t) => switch (cooks) {
    final Set<String> c when c.isEmpty => 'Nobody is cooking tonight yet.',
    final Set<String> c when c.length > 1 => 'You’re both cooking tonight.',
    final Set<String> c when c.single == t.uid => 'You’re cooking tonight.',
    _ => 'Left to ${t.partnerName ?? 'the other member'} tonight.',
  };
}

/// The household's dinner on Today, the note on the fridge door both phones
/// show: what it is, who said they'll cook it or who made it, and what in
/// the shared kitchen to use first. Nothing outside an open household of
/// two, or with no dinner planned today.
class TonightCard extends ConsumerStatefulWidget {
  const TonightCard({super.key});

  @override
  ConsumerState<TonightCard> createState() => _TonightCardState();
}

class _TonightCardState extends ConsumerState<TonightCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final Tonight? t = ref.watch(tonightProvider);
    if (t == null) return const SizedBox.shrink();
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final DialColors dial = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TrainColors train = TrainColors.of(context);
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: dial.muted);

    final (String detail, String? action, Set<String>? next) = _state(t, h24);
    final Widget? button = action == null
        ? null
        : TrainButton(
            label: action,
            kind: TrainButtonKind.outline,
            expand: false,
            onPressed: offline || _busy ? null : () => _set(t, next!),
          );
    final String when = <String>[
      TonightWords.tonight,
      ?t.meal.time,
    ].join(' · ');
    void open() => unawaited(
      showMealSheet(context, plan: t.plan, day: t.day, meal: t.meal),
    );

    final Widget info = Semantics(
      button: true,
      label: '$when, ${t.meal.name}, $detail',
      hint: 'Shows the recipe',
      onTap: open,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 20,
                child: Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: TrainIcon(
                    TrainGlyph.food,
                    size: 20,
                    color: train.sun.ink,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        when,
                        style: DialTypeScale.monoM.copyWith(
                          fontSize: 13,
                          color: dial.muted,
                        ),
                      ),
                      Text(
                        t.meal.name,
                        style: DialTypeScale.label.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(detail, style: small),
                      ChildPortions(meal: t.meal),
                      if (offline && button != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            TonightWords.offline,
                            style: small.copyWith(color: scheme.onSurface),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.xs),
      child: SkinChrome(
        part: SkinPart.card,
        radius: DialRadius.tile,
        onTap: true,
        child: Material(
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: skinRadius(context, DialRadius.tile),
            side: BorderSide(color: dial.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (button == null || stacked) ...<Widget>[
                info,
                if (button != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(42, 0, 14, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: button,
                    ),
                  ),
              ] else
                Row(
                  children: <Widget>[
                    Expanded(child: info),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: button,
                    ),
                  ],
                ),
              if (t.useFirst.isNotEmpty) ...<Widget>[
                Divider(height: 1, thickness: 1, indent: 42, color: dial.line),
                _UseFirst(items: t.useFirst, today: t.day.day),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // What the card says of who cooks, the button's word, and who cooks once
  // it is tapped.
  (String, String?, Set<String>?) _state(Tonight t, bool h24) {
    final String? name = t.partnerName;
    if (t.meal.made case final MealMade m) {
      final String at = formatTime(m.at, alwaysUse24HourFormat: h24);
      final String who = m.by == t.uid
          ? 'You'
          : m.by == t.partner
          ? TonightWords.other(name)
          : '';
      return (
        who.isEmpty ? 'Cooked at $at' : '$who cooked it at $at',
        null,
        null,
      );
    }
    if (!t.meal.cooked) return (leftoverWords(t.plan, t.meal), null, null);
    final String? minutes = t.meal.minutes == null
        ? null
        // A number never parts from its unit at a wrap.
        : '${t.meal.minutes}\u00a0min';
    String line(String words) => <String>[words, ?minutes].join(' · ');
    if (t.mine && t.theirs) {
      return (
        line(TonightWords.both(name)),
        TonightWords.leave(name),
        <String>{t.partner},
      );
    }
    if (t.mine) {
      return (line(TonightWords.you), TonightWords.release, const <String>{});
    }
    return (
      line(t.theirs ? TonightWords.them(name) : TonightWords.nobody),
      TonightWords.claim,
      <String>{t.uid},
    );
  }

  Future<void> _set(Tonight t, Set<String> cooks, {bool undo = false}) async {
    final HouseholdState? h = ref.read(householdProvider).value;
    if (h is! HouseholdOpen) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final Set<String> before = t.meal.cooks;
    setState(() => _busy = true);
    String? message;
    bool saved = false;
    try {
      final String? refused = await setCooks(
        ref.read(householdServiceProvider).remote,
        h,
        t.ref,
        cooks,
      ).timeout(householdStepTimeout);
      switch (refused) {
        case null:
          saved = true;
          message = undo ? null : TonightWords.saved(cooks, t);
        case 'already_cooked':
          message = TonightWords.alreadyCooked(
            TonightWords.other(t.partnerName),
          );
        default:
          message = TonightWords.gone;
      }
    } on Object catch (e, stack) {
      final bool connection =
          e is TimeoutException ||
          e is FirebaseException && e.code == 'unavailable';
      if (!connection) {
        reportError(e, stack, context: 'while saving who cooks tonight');
      }
      message = connection ? TonightWords.notSaved : TonightWords.failed;
    }
    if (mounted) setState(() => _busy = false);
    if (message == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: saved && !setEquals(before, cooks)
            ? SnackBarAction(
                label: TonightWords.undo,
                onPressed: () => unawaited(_set(t, before, undo: true)),
              )
            : null,
      ),
    );
  }
}

// The kitchen's items closest to their use-by date; a tap opens the kitchen.
class _UseFirst extends StatelessWidget {
  const _UseFirst({required this.items, required this.today});

  final List<KitchenItem> items;
  final DateTime today;

  String _by(DateTime d) => switch (d.difference(today).inDays) {
    0 => 'today',
    1 => 'tomorrow',
    _ => 'by ${formatWeekdayShort(d)}',
  };

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String list = items
        .map((KitchenItem i) => '${i.name} ${_by(i.useBy!)}')
        .join(' · ');
    void open() => unawaited(KitchenPage.open(context));
    return Semantics(
      button: true,
      label: '${TonightWords.useFirst}: $list',
      hint: 'Opens the kitchen',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: DialSize.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 14, 9),
            child: Row(
              // Many lines at a large text size: the icon heads them.
              crossAxisAlignment:
                  MediaQuery.textScalerOf(context).scale(1) > 1.3
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: 20,
                  child: TrainIcon(
                    TrainGlyph.fridge,
                    size: 18,
                    color: TrainColors.of(context).sun.ink,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        TextSpan(
                          text: '${TonightWords.useFirst}  ',
                          style: DialTypeScale.label.copyWith(
                            fontSize: 14,
                            color: scheme.onSurface,
                          ),
                        ),
                        TextSpan(text: list),
                      ],
                    ),
                    style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                  ),
                ),
                const SizedBox(width: 6),
                StrokeIcon(DialGlyph.right, size: 16, color: dial.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
