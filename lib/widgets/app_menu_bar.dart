import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/app_lock/app_lock.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/ui/train_scaffold.dart' show TrainPlace;

// Cmd-1 to Cmd-9 log one of the habit in that place on Today; the rest go
// through the fan.
const List<LogicalKeyboardKey> _digits = <LogicalKeyboardKey>[
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

int get habitKeyCount => _digits.length;

// Not on repeats: holding the key down would log an entry for each one, and
// only the last could be undone.
SingleActivator habitKey(int index) =>
    SingleActivator(_digits[index], meta: true, includeRepeats: false);

// Option as well: the urge sheet for the habit in that place.
SingleActivator urgeKey(int index) => SingleActivator(
  _digits[index],
  meta: true,
  alt: true,
  includeRepeats: false,
);

// A key the framework leaves unhandled goes on to the native menu, which
// would log on each repeat, so the repeats stop here.
KeyEventResult _swallowHabitKeyRepeats(FocusNode node, KeyEvent event) =>
    event is KeyRepeatEvent &&
        HardwareKeyboard.instance.isMetaPressed &&
        _digits.contains(event.logicalKey)
    ? KeyEventResult.handled
    : KeyEventResult.ignored;

/// Today's tally order: the habits in use, oldest first, as their colours
/// are given.
List<Vice> tallyOrder(List<Vice> listed, Map<String, HabitMark> marks) =>
    <Vice>[...listed]..sort(
      (Vice a, Vice b) => (marks[a.id]?.creationIndex ?? 0).compareTo(
        marks[b.id]?.creationIndex ?? 0,
      ),
    );

/// Logs one of [vice]; [from], in global coordinates, is where its bead
/// leaves from.
typedef LogTarget = void Function(Vice vice, {Offset? from});

/// Where the Log button and the menu bar's Log items send a habit: Today registers its log here
/// while it is mounted, so a log from the menu also brings Today back to the
/// current day, and the status item's popover does while it is open, so the
/// Undo shows where it can be seen. The last registered wins. Held, not
/// state: nothing rebuilds when it changes.
class TodayLogTarget {
  final List<LogTarget> _targets = <LogTarget>[];

  LogTarget? get log => _targets.isEmpty ? null : _targets.last;

  void add(LogTarget target) => _targets.add(target);

  void remove(LogTarget target) => _targets.remove(target);

  final List<void Function(Vice vice)> _urgeTargets = <void Function(Vice)>[];

  void Function(Vice vice)? get urge =>
      _urgeTargets.isEmpty ? null : _urgeTargets.last;

  void addUrge(void Function(Vice vice) target) => _urgeTargets.add(target);

  void removeUrge(void Function(Vice vice) target) =>
      _urgeTargets.remove(target);

  final List<void Function(Vice? vice)> _holdTargets =
      <void Function(Vice?)>[];

  /// The Log button held: the amount sheet, with [vice] chosen when given.
  void Function(Vice? vice)? get hold =>
      _holdTargets.isEmpty ? null : _holdTargets.last;

  void addHold(void Function(Vice? vice) target) => _holdTargets.add(target);

  void removeHold(void Function(Vice? vice) target) =>
      _holdTargets.remove(target);
}

final todayLogTargetProvider = Provider<TodayLogTarget>(
  (Ref ref) => TodayLogTarget(),
);

/// The macOS menu bar, with a Log menu naming the first nine habits beside
/// their shortcuts. A PlatformMenuBar replaces the whole native menu, so it
/// carries the app, Edit, View and Window menus too; elsewhere it adds
/// nothing.
class AppMenuBar extends ConsumerWidget {
  const AppMenuBar({super.key, required this.child, this.onFind, this.onPlace});

  final Widget child;

  /// Opens note search from Edit > Find (Cmd-F); null while nobody is
  /// signed in.
  final VoidCallback? onFind;

  /// Shows one of the app's places from the View menu; null while nobody is
  /// signed in.
  final ValueChanged<TrainPlace>? onPlace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (defaultTargetPlatform != TargetPlatform.macOS) {
      return child;
    }
    // The Log menu names habits, so it goes while the app is locked, as
    // does Find, which opens notes.
    final bool covered = ref.watch(
      appLockProvider.select((AppLockState s) => s.covered),
    );
    final List<Vice>? listed = covered
        ? null
        : ref.watch(unarchivedViceListProvider).value;
    final List<Vice>? all = ref.watch(viceListProvider).value;
    final List<Vice> habits = listed == null
        ? const <Vice>[]
        : tallyOrder(listed, habitMarks(all ?? listed));

    return PlatformMenuBar(
      menus: appMenus(
        ref,
        habits,
        onFind: covered ? null : onFind,
        onPlace: covered ? null : onPlace,
      ),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _swallowHabitKeyRepeats,
        child: child,
      ),
    );
  }
}

/// Cmd-1 to Cmd-9 log one of the habit in that place, and with Option open
/// its urge sheet, whichever of the app's places shows. On macOS the Log menu
/// has the same keys, and takes them when focus is elsewhere.
class HabitKeys extends ConsumerWidget {
  const HabitKeys({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Vice> listed =
        ref.watch(unarchivedViceListProvider).value ?? const <Vice>[];
    final List<Vice> habits = tallyOrder(
      listed,
      habitMarks(ref.watch(viceListProvider).value ?? listed),
    );
    final TodayLogTarget target = ref.watch(todayLogTargetProvider);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        for (final (int i, Vice vice) in habits.indexed.take(habitKeyCount))
          habitKey(i): () => target.log?.call(vice),
        for (final (int i, Vice vice) in habits.indexed.take(habitKeyCount))
          urgeKey(i): () => target.urge?.call(vice),
      },
      child: child,
    );
  }
}

@visibleForTesting
List<PlatformMenuItem> appMenus(
  WidgetRef ref,
  List<Vice> habits, {
  VoidCallback? onFind,
  ValueChanged<TrainPlace>? onPlace,
}) {
  PlatformMenuItem provided(PlatformProvidedMenuItemType type) =>
      PlatformProvidedMenuItem(type: type);

  // The native Edit items would look for a responder Flutter does not
  // provide, so these hand the focused text field its own intent. A key the
  // field takes never reaches the menu.
  PlatformMenuItem edit(String label, SingleActivator key, Intent intent) =>
      PlatformMenuItem(
        label: label,
        shortcut: key,
        onSelected: () {
          final BuildContext? focused =
              FocusManager.instance.primaryFocus?.context;
          if (focused != null) {
            Actions.maybeInvoke(focused, intent);
          }
        },
      );
  const SelectionChangedCause keyboard = SelectionChangedCause.keyboard;

  return <PlatformMenuItem>[
    PlatformMenu(
      label: 'Penchant',
      menus: <PlatformMenuItem>[
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            provided(PlatformProvidedMenuItemType.about),
          ],
        ),
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            provided(PlatformProvidedMenuItemType.servicesSubmenu),
          ],
        ),
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            provided(PlatformProvidedMenuItemType.hide),
            provided(PlatformProvidedMenuItemType.hideOtherApplications),
            provided(PlatformProvidedMenuItemType.showAllApplications),
          ],
        ),
        provided(PlatformProvidedMenuItemType.quit),
      ],
    ),
    PlatformMenu(
      label: 'Edit',
      menus: <PlatformMenuItem>[
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            edit(
              'Undo',
              const SingleActivator(LogicalKeyboardKey.keyZ, meta: true),
              const UndoTextIntent(keyboard),
            ),
            edit(
              'Redo',
              const SingleActivator(
                LogicalKeyboardKey.keyZ,
                meta: true,
                shift: true,
              ),
              const RedoTextIntent(keyboard),
            ),
          ],
        ),
        edit(
          'Cut',
          const SingleActivator(LogicalKeyboardKey.keyX, meta: true),
          const CopySelectionTextIntent.cut(keyboard),
        ),
        edit(
          'Copy',
          const SingleActivator(LogicalKeyboardKey.keyC, meta: true),
          CopySelectionTextIntent.copy,
        ),
        edit(
          'Paste',
          const SingleActivator(LogicalKeyboardKey.keyV, meta: true),
          const PasteTextIntent(keyboard),
        ),
        edit(
          'Select All',
          const SingleActivator(LogicalKeyboardKey.keyA, meta: true),
          const SelectAllTextIntent(keyboard),
        ),
        if (onFind != null)
          PlatformMenuItemGroup(
            members: <PlatformMenuItem>[
              PlatformMenuItem(
                label: 'Find…',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyF,
                  meta: true,
                ),
                onSelected: onFind,
              ),
            ],
          ),
      ],
    ),
    if (habits.isNotEmpty)
      PlatformMenu(
        label: 'Log',
        menus: <PlatformMenuItem>[
          for (final (int i, Vice vice) in habits.indexed.take(habitKeyCount))
            PlatformMenuItem(
              label: vice.name,
              shortcut: habitKey(i),
              onSelected: () =>
                  ref.read(todayLogTargetProvider).log?.call(vice),
            ),
          PlatformMenu(
            label: 'Urge',
            menus: <PlatformMenuItem>[
              for (final (int i, Vice vice) in habits.indexed.take(
                habitKeyCount,
              ))
                PlatformMenuItem(
                  label: vice.name,
                  shortcut: urgeKey(i),
                  onSelected: () =>
                      ref.read(todayLogTargetProvider).urge?.call(vice),
                ),
            ],
          ),
        ],
      ),
    PlatformMenu(
      label: 'View',
      menus: <PlatformMenuItem>[
        if (onPlace != null)
          PlatformMenuItemGroup(
            members: <PlatformMenuItem>[
              for (final TrainPlace p in TrainPlace.values)
                PlatformMenuItem(label: p.label, onSelected: () => onPlace(p)),
            ],
          ),
        provided(PlatformProvidedMenuItemType.toggleFullScreen),
      ],
    ),
    PlatformMenu(
      label: 'Window',
      menus: <PlatformMenuItem>[
        provided(PlatformProvidedMenuItemType.minimizeWindow),
        provided(PlatformProvidedMenuItemType.zoomWindow),
        PlatformMenuItemGroup(
          members: <PlatformMenuItem>[
            provided(PlatformProvidedMenuItemType.arrangeWindowsInFront),
          ],
        ),
      ],
    ),
  ];
}
