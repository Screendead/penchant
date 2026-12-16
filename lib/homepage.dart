import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_sheet.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/ask/ask_journal_setting.dart';
import 'package:tracker/ask/ask_page.dart';
import 'package:tracker/insights_page.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/say_it/entry_reader.dart';
import 'package:tracker/settings.dart';
import 'package:tracker/say_it/entry_words_page.dart';
import 'package:tracker/letter/letter_page.dart';
import 'package:tracker/letter/letter_setting.dart';
import 'package:tracker/chapters/chapters_page.dart';
import 'package:tracker/chapters/chapters_preview.dart';
import 'package:tracker/notes/note_search_page.dart';
import 'package:tracker/onboarding/onboarding.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/sync_status_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/body/weigh_in_sheet.dart';
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/food/ui/food_sheet.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/train_host.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/home/training_place.dart';
import 'package:tracker/train/home/workout_sheet.dart';
import 'package:tracker/train/ui/train_scaffold.dart';
import 'package:tracker/vice_tracker.dart';
import 'package:tracker/widgets/app_menu_bar.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/widgets/place_switch.dart';
import 'package:tracker/widgets/penchant_mark.dart';
import 'package:tracker/design/skins/skin_shape.dart';

class Homepage extends ConsumerStatefulWidget {
  const Homepage({super.key});

  static const String menuLabel = 'Penchant menu';
  static const Key menuKey = ValueKey<String>('penchant-menu');
  static const String insightsItem = 'Insights';
  static const String searchItem = 'Search';
  static const String askItem = 'Ask your journal';
  static const String letterItem = 'Letter';

  @override
  ConsumerState<Homepage> createState() => _HomepageState();
}

class _HomepageState extends ConsumerState<Homepage>
    with SingleTickerProviderStateMixin {
  // Today's day and the Trends selection outlive their widgets here, as when
  // a load error replaces them. It lives and dies with the signed-in session.
  final PageStorageBucket tabState = PageStorageBucket();

  // Decided by the first list that loads, and kept while the flow runs: its
  // first step creates habits, which would otherwise swap Today in under it.
  bool? onboarding;

  // The places keep their state and scroll across the bar and the rail.
  final GlobalKey _placesKey = GlobalKey(debugLabel: 'places');
  final Map<TrainPlace, FocusNode> _focus = <TrainPlace, FocusNode>{
    for (final TrainPlace p in TrainPlace.values)
      p: FocusNode(debugLabel: p.label, skipTraversal: true),
  };

  // Today is always there, to hear a notice's tap and the menu bar's Log;
  // another place is built when it is first shown.
  final Set<TrainPlace> _built = <TrainPlace>{TrainPlace.today};

  // The place being left stays painted, inert, until the switch is over.
  // Its own clock ignores the platform's flag, which would cut it to 5%:
  // the saved Reduce motion choice picks the length instead.
  late final AnimationController _switch =
      AnimationController(
        vsync: this,
        value: 1,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((AnimationStatus status) {
        if (status.isCompleted && _leaving != null) {
          setState(() => _leaving = null);
        }
      });
  TrainPlace? _leaving;
  bool _reduced = false;
  // A theme with its own place transition (SkinPlaceTransition) moves the
  // places itself; running this one inside it would play both at once.
  bool _skinMoves = false;

  @override
  void initState() {
    super.initState();
    // A hidden place gives up the keyboard, so the one shown takes it.
    ref.listenManual<TrainPlace>(trainPlaceProvider, (
      TrainPlace? was,
      TrainPlace place,
    ) {
      if (was != null && was != place && !(_skinMoves && !_reduced)) {
        setState(() => _leaving = was);
        _switch.duration = _reduced
            ? DialMotion.reducedFade
            : DialMotion.placeSwitch;
        _switch.forward(from: 0);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // After any field in the place that asked for it in this frame, as
        // the coach's does to take a reply, has got it.
        scheduleMicrotask(() {
          final FocusNode node = _focus[place]!;
          if (mounted && !node.hasFocus) node.requestFocus();
        });
      });
    });
  }

  @override
  void dispose() {
    _switch.dispose();
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _go(TrainPlace place) => ref.read(trainPlaceProvider.notifier).go(place);

  Widget _place(TrainPlace place, TrainShell shell) => switch (place) {
    TrainPlace.today => PageStorage(
      bucket: tabState,
      child: ViceTracker(focusNode: _focus[place]!),
    ),
    TrainPlace.training => TrainingPlace(shell: shell),
    TrainPlace.food => FoodPage(shell: shell),
    TrainPlace.coach => CoachPlace(shell: shell),
  };

  Widget _places(TrainPlace shown) {
    _built.add(shown);
    final TrainShell shell = TrainShell(
      onPlace: _go,
      onSettings: () => Navigator.of(context).pushNamed(Settings.route),
    );
    final TrainPlace? leaving = _leaving == shown ? null : _leaving;
    Widget one(TrainPlace p) => Offstage(
      key: ValueKey<TrainPlace>(p),
      offstage: p != shown && p != leaving,
      child: TickerMode(
        enabled: p == shown,
        child: ExcludeFocus(
          excluding: p != shown,
          child: IgnorePointer(
            ignoring: p != shown,
            child: ExcludeSemantics(
              excluding: p != shown,
              child: PlaceMotion(
                switching: _switch,
                role: p == leaving
                    ? PlaceRole.leaving
                    : leaving == null
                    ? PlaceRole.shown
                    : PlaceRole.entering,
                reduced: _reduced,
                // Today places its own node, under its arrow keys.
                child: p == TrainPlace.today
                    ? _place(p, shell)
                    : Focus(focusNode: _focus[p], child: _place(p, shell)),
              ),
            ),
          ),
        ),
      ),
    );
    return Stack(
      key: _placesKey,
      fit: StackFit.expand,
      children: <Widget>[
        // The place shown is painted last, over the one it replaces.
        for (final TrainPlace p in TrainPlace.values)
          if (_built.contains(p) && p != shown) one(p),
        one(shown),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (onboarding == null) {
      final List<Vice>? all = ref.watch(viceListProvider).value;
      final List<Vice>? unarchived = ref
          .watch(unarchivedViceListProvider)
          .value;
      // offlineProvider is false only once the server has answered the
      // vices query. Before that an empty list can be an empty cache (a
      // reinstall keeps the iOS session in the keychain), and an existing
      // account would be offered presets it may already have.
      final bool serverAnswered = ref.watch(offlineProvider).value == false;
      if (all != null && unarchived != null) {
        if (all.isNotEmpty) {
          // An account whose habits are all archived is not new.
          onboarding = false;
        } else if (serverAnswered) {
          onboarding = true;
        }
      }
    }
    if (onboarding ?? false) {
      return Onboarding(onDone: () => setState(() => onboarding = false));
    }

    final TrainPlace place = ref.watch(trainPlaceProvider);
    _reduced = MediaQuery.disableAnimationsOf(context);
    final Skin skin = Skin.of(context);
    _skinMoves = skin.placeReveal != null || skin.placeSwitch != null;
    final int waiting = ref.watch(
      trainHomeProvider.select(
        (AsyncValue<TrainHome?> home) => home.value?.waiting.length ?? 0,
      ),
    );
    final Map<TrainPlace, int> counts = <TrainPlace, int>{
      TrainPlace.coach: waiting,
    };
    final bool wide = trainIsWide(context);

    return TrainHost(
      child: HabitKeys(
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Material(
                    child: PlaceRail(
                      place: place,
                      onPlace: _go,
                      waiting: counts,
                      menu: PenchantMenu(named: PlaceRail.isFull(context)),
                      log: ShellLog(
                        look: PlaceRail.isFull(context)
                            ? LogButtonLook.pill
                            : LogButtonLook.disc,
                      ),
                      onSettings: () =>
                          Navigator.of(context).pushNamed(Settings.route),
                    ),
                  ),
                  // The rail is outside the Scaffold, whose floating bars
                  // would lie across it.
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeLeft: true,
                      child: Scaffold(
                        body: SkinPlaceTransition(
                          place: place,
                          child: _places(place),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : Scaffold(
                body: SkinPlaceTransition(place: place, child: _places(place)),
                bottomNavigationBar: PlaceBar(
                  place: place,
                  onPlace: _go,
                  waiting: counts,
                  log: const ShellLog(),
                ),
              ),
      ),
    );
  }
}

/// The one Log button, over the habits in use. What it logs goes through
/// Today, which is always mounted, so the bead lands on its dial.
class ShellLog extends ConsumerWidget {
  const ShellLog({super.key, this.look = LogButtonLook.disc});

  final LogButtonLook look;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Vice> listed =
        ref.watch(unarchivedViceListProvider).value ?? const <Vice>[];
    final Map<String, HabitMark> marks = habitMarks(
      ref.watch(viceListProvider).value ?? listed,
    );
    return LogButton(
      look: look,
      habits: <FanHabit>[
        for (final Vice v in tallyOrder(listed, marks))
          (vice: v, mark: marks[v.id] ?? const HabitMark(0)),
      ],
      onLog: (Vice vice, Offset from) =>
          ref.read(todayLogTargetProvider).log?.call(vice, from: from),
      onRecord: (Vice? vice) =>
          ref.read(todayLogTargetProvider).hold?.call(vice),
      onFood: () => unawaited(showFoodSheet(context)),
      onWorkout: ref.watch(trainHomeProvider.select((h) => h.value == null))
          ? null
          : () => unawaited(
              WorkoutSheet.show(context, TrainActions(ref, context)),
            ),
      onSay:
          ref.watch(entryReaderProvider(EntryMode.now)) == null &&
              ref.watch(entryReaderProvider(EntryMode.days)) == null
          ? null
          : () => Navigator.of(context).pushNamed(EntryWordsPage.sayRoute),
      // Weigh-ins are Train's: offered once a plan is set up.
      onWeight: ref.watch(trainingProfileProvider).value == null
          ? null
          : () => unawaited(showWeighInSheet(context)),
      onMood: ref.watch(moodPreviewProvider)
          ? () => unawaited(showMoodSheet(context))
          : null,
    );
  }
}

/// Today's top row on a phone: the menu, [picker], then the gear into
/// Settings, where the other places have theirs.
class TodayHeader extends StatelessWidget {
  const TodayHeader({super.key, required this.picker});

  final Widget picker;

  @override
  Widget build(BuildContext context) {
    final Widget gear = SettingsGear(
      onPressed: () => Navigator.of(context).pushNamed(Settings.route),
    );
    // Past twice the text size the picker would wrap too tall beside both,
    // so the menu and the gear take a row over it.
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 18, 0),
      child: stacked
          ? Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const PenchantMenu(),
                    const Spacer(),
                    gear,
                  ],
                ),
                picker,
              ],
            )
          : Row(
              children: <Widget>[
                const PenchantMenu(),
                const SizedBox(width: DialSpace.xxs),
                Expanded(child: picker),
                const SizedBox(width: DialSpace.xxs),
                gear,
              ],
            ),
    );
  }
}

/// The Penchant menu: the mark, and beside it the name where there is room
/// ([named]).
class PenchantMenu extends ConsumerWidget {
  const PenchantMenu({super.key, this.named = false});

  final bool named;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool ask =
        ref.watch(askJournalEnabledProvider) &&
        ref.watch(claudeAllowedProvider);
    final bool letter =
        ref.watch(letterEnabledProvider) && ref.watch(claudeAllowedProvider);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors colors = DialColors.of(context);
    final ButtonStyle itemStyle = MenuItemButton.styleFrom(
      padding: const EdgeInsets.all(12),
      minimumSize: const Size(228, DialSize.minTapTarget),
      // Padded, Material grows each row to 48; the mock-up's rows are 44.
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: skinRadius(context, 16)),
      textStyle: DialTypeScale.bodyL.copyWith(fontSize: 15.5, height: 1.2),
      foregroundColor: scheme.onSurface,
      iconColor: colors.muted,
      overlayColor: colors.surface2,
    );

    return MenuAnchor(
      // The card 15 from the screen's edge and 2 under the bar, as the
      // mock-up's. The panel's padding is room for the card's shadow, which
      // the panel would clip; the menu is kept on screen, so the left padding
      // is the card's distance from the edge.
      alignmentOffset: const Offset(-14, 2 - 8),
      style: const MenuStyle(
        // The panel is bare so the card inside it can carry the pop shadow.
        backgroundColor: WidgetStatePropertyAll<Color>(Colors.transparent),
        surfaceTintColor: WidgetStatePropertyAll<Color>(Colors.transparent),
        shadowColor: WidgetStatePropertyAll<Color>(Colors.transparent),
        elevation: WidgetStatePropertyAll<double>(0),
        padding: WidgetStatePropertyAll<EdgeInsets>(
          EdgeInsets.fromLTRB(15, 8, 24, 40),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(RoundedRectangleBorder()),
      ),
      menuChildren: <Widget>[
        Container(
          width: 244,
          padding: const EdgeInsets.all(DialSpace.xs),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: skinRadius(context, DialRadius.card),
            border: Border.all(color: colors.line),
            boxShadow: DialShadows.pop(theme.brightness),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MenuItemButton(
                style: itemStyle,
                leadingIcon: const StrokeIcon(DialGlyph.insights, size: 20),
                onPressed: () =>
                    Navigator.of(context).pushNamed(InsightsPage.route),
                child: const Text(Homepage.insightsItem),
              ),
              MenuItemButton(
                style: itemStyle,
                leadingIcon: const StrokeIcon(DialGlyph.search, size: 20),
                onPressed: () =>
                    Navigator.of(context).pushNamed(NoteSearchPage.route),
                child: const Text(Homepage.searchItem),
              ),
              if (ref.watch(chaptersPreviewProvider))
                MenuItemButton(
                  style: itemStyle,
                  leadingIcon: const StrokeIcon(DialGlyph.chapters, size: 20),
                  onPressed: () =>
                      Navigator.of(context).pushNamed(ChaptersPage.route),
                  child: const Text(ChaptersPage.menuItem),
                ),
              if (ask)
                MenuItemButton(
                  style: itemStyle,
                  leadingIcon: const StrokeIcon(DialGlyph.pencil, size: 20),
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AskPage.route),
                  child: const Text(Homepage.askItem),
                ),
              if (letter)
                MenuItemButton(
                  style: itemStyle,
                  leadingIcon: const StrokeIcon(DialGlyph.mail, size: 20),
                  onPressed: () =>
                      Navigator.of(context).pushNamed(LetterPage.route),
                  child: const Text(Homepage.letterItem),
                ),
              const SyncFooter(),
            ],
          ),
        ),
      ],
      builder: (BuildContext context, MenuController menu, Widget? child) {
        void toggle() => menu.isOpen ? menu.close() : menu.open();
        return Semantics(
          button: true,
          label: Homepage.menuLabel,
          expanded: menu.isOpen,
          excludeSemantics: true,
          onTap: toggle,
          child: InkWell(
            key: Homepage.menuKey,
            customBorder: Skin.of(context).pill(),
            onTap: toggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: DialSize.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    PenchantMark(size: named ? 28 : 30),
                    if (named) ...<Widget>[
                      const SizedBox(width: 9),
                      Flexible(
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: PlaceRail.maxTextScale,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Penchant',
                              maxLines: 1,
                              style: DialTypeScale.displayL.copyWith(
                                fontSize: 21,
                                height: 1.15,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 3),
                    StrokeIcon(DialGlyph.down, size: 15, color: colors.muted),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SyncFooter extends ConsumerWidget {
  const SyncFooter({super.key});

  static String? text(SyncStatus status, {required bool offline}) {
    if (offline) {
      return 'Offline. New entries sync when you reconnect.';
    }
    return switch (status.state) {
      SyncState.unknown => null,
      SyncState.pending => 'Sending entries to the server',
      SyncState.synced => switch (status.lastSynced) {
        final DateTime at => 'All entries synced · last at ${formatClock(at)}',
        null => 'All entries synced',
      },
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final SyncStatus status = ref.watch(syncStatusProvider);
    final String? line = text(status, offline: offline);
    if (line == null) {
      return const SizedBox.shrink();
    }
    final DialColors colors = DialColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DialSpace.s,
            vertical: DialSpace.xxs,
          ),
          child: Divider(height: 1, thickness: 1, color: colors.line),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              StrokeIcon(
                SyncPill.glyph(status.state, offline: offline),
                size: 16,
                color: colors.muted,
              ),
              const SizedBox(width: DialSpace.xs),
              Expanded(
                child: Text(
                  line,
                  style: DialTypeScale.bodyS.copyWith(
                    fontSize: 12.5,
                    height: 1.3,
                    color: colors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// It shows nothing until the app knows.
class SyncPill extends ConsumerStatefulWidget {
  const SyncPill({super.key});

  static const String synced = 'Synced';
  static const String syncing = 'Syncing';
  static const String offlineLabel = 'Offline';

  static DialGlyph glyph(SyncState state, {required bool offline}) => offline
      ? DialGlyph.cloudOff
      : state == SyncState.pending
      ? DialGlyph.cloudUp
      : DialGlyph.cloudOk;

  @override
  ConsumerState<SyncPill> createState() => _SyncPillState();
}

class _SyncPillState extends ConsumerState<SyncPill> {
  // AnimatedSwitcher keeps each outgoing label until its fade ends and
  // only drops one keyed like the incoming label, so a label that comes back
  // twice within the fade would put two children with one key in its Stack.
  String? _label;
  int _appearance = 0;

  @override
  Widget build(BuildContext context) {
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final SyncState state = ref.watch(syncStatusProvider).state;
    final String? label = offline
        ? SyncPill.offlineLabel
        : switch (state) {
            SyncState.unknown => null,
            SyncState.pending => SyncPill.syncing,
            SyncState.synced => SyncPill.synced,
          };
    if (label != _label) {
      _label = label;
      _appearance++;
    }
    final DialColors colors = DialColors.of(context);

    return AnimatedSwitcher(
      duration: DialMotion.reducedFade,
      child: label == null
          ? const SizedBox.shrink()
          : Semantics(
              key: ValueKey<(String, int)>((label, _appearance)),
              container: true,
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    StrokeIcon(
                      SyncPill.glyph(state, offline: offline),
                      size: 18,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      // Larger, the pill leaves the menu beside it too
                      // narrow for its mark and chevron on a phone.
                      textScaler: MediaQuery.textScalerOf(
                        context,
                      ).clamp(maxScaleFactor: 2),
                      style: DialTypeScale.bodyS.copyWith(
                        fontSize: 12,
                        height: 1,
                        fontWeight: FontWeight.w500,
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
