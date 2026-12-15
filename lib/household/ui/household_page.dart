import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart' show coachStoreProvider;
import 'package:tracker/train/food/food.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/household_move.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/ui/bring_in_page.dart';
import 'package:tracker/household/ui/invite_page.dart';
import 'package:tracker/household/ui/join_page.dart';
import 'package:tracker/household/ui/share_page.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/widgets/settings_card.dart';

/// How long the leaver's copy may take before leaving is called off: each
/// write waits for the server, which never answers offline.
const Duration leaveCopyTimeout = Duration(seconds: 30);

/// How long starting a household or making a code may wait for the server,
/// which never answers offline; the step is then said to have failed.
const Duration householdStepTimeout = Duration(seconds: 20);

/// Settings > Household: start or join one, or, once in one, its members,
/// what you share, pairing a device again and leaving.
class HouseholdPage extends ConsumerStatefulWidget {
  const HouseholdPage({super.key});

  static const String route = '/settings/household';

  static const Key startButton = Key('household-start');
  static const Key joinButton = Key('household-join');

  /// The settings row's value for [state].
  static String rowValue(AsyncValue<HouseholdState> state) =>
      switch (state.value) {
        HouseholdOpen() => HouseholdCopy.settingsOn,
        HouseholdLocked() => HouseholdCopy.settingsLocked,
        _ => HouseholdCopy.settingsOff,
      };

  @override
  ConsumerState<HouseholdPage> createState() => _HouseholdPageState();
}

/// Back to [HouseholdPage] from a page pushed above it, or to the first
/// route when it is not on the stack.
void popToHousehold(BuildContext context) => Navigator.of(context).popUntil(
  (Route<dynamic> r) => r.settings.name == HouseholdPage.route || r.isFirst,
);

class _HouseholdPageState extends ConsumerState<HouseholdPage> {
  bool _busy = false;
  String? _busyWords;

  @override
  void initState() {
    super.initState();
    // A move that failed elsewhere tries again when this page opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(householdMoveProvider.notifier).retry();
    });
  }

  String? get _uid => ref.read(userProvider).value?.uid;

  Future<void> _start() async {
    final String? uid = _uid;
    final JournalKey? key = ref.read(householdJournalKeyProvider);
    if (uid == null || key == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _busy = true);
    final HouseholdOpen household;
    try {
      household = await ref
          .read(householdServiceProvider)
          .create(uid: uid, journalKey: key)
          .timeout(householdStepTimeout);
    } on HouseholdRefused catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(HouseholdCopy.refused(e.code))),
      );
      return;
    } on Object catch (e, stack) {
      if (e is! TimeoutException) {
        reportError(e, stack, context: 'while starting a household');
      }
      messenger.showSnackBar(
        SnackBar(content: Text(HouseholdCopy.refused('failed'))),
      );
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => BringInPage(
            hid: household.hid,
            creator: true,
            next: (_) => InvitePage(household: household),
          ),
        ),
      ),
    );
  }

  void _join({required bool repair}) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => JoinPage(repair: repair)));

  void _invite(HouseholdOpen household, {required bool repair}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => InvitePage(household: household, repair: repair),
        ),
      );

  void _share() => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const SharePage()));

  Future<void> _leave(HouseholdOpen household) async {
    final String? uid = _uid;
    if (uid == null) return;
    final bool? keep = await showDialog<bool>(
      context: context,
      builder: (_) => const LeaveHouseholdDialog(),
    );
    if (keep == null || !mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final HouseholdService service = ref.read(householdServiceProvider);
    setState(() {
      _busy = true;
      _busyWords = HouseholdCopy.leaving;
    });
    try {
      if (keep) {
        try {
          await service
              .copyToOwnAccount(
                household,
                uid: uid,
                kitchen: ref.read(personalKitchenStoreProvider),
                plans: ref.read(personalMealPlanStoreProvider),
                children: ref.read(personalDependentStoreProvider),
                personal: ref.read(personalShelvesProvider),
                keepBatches: (List<Food> batches) => ref
                    .read(coachStoreProvider)
                    .update(
                      uid,
                      (CoachState s) => s.copyWith(
                        foods: batches.fold<List<Food>>(
                          s.foods,
                          (List<Food> all, Food f) => withFood(all, f),
                        ),
                      ),
                    ),
              )
              .timeout(leaveCopyTimeout);
        } on Object catch (e, stack) {
          if (e is! TimeoutException) {
            reportError(e, stack, context: 'while copying a household out');
          }
          messenger.showSnackBar(
            const SnackBar(content: Text(HouseholdCopy.copyFailed)),
          );
          return;
        }
      }
      try {
        await service.leave(household, uid: uid);
      } on Object catch (e, stack) {
        reportError(e, stack, context: 'while leaving a household');
        messenger.showSnackBar(
          const SnackBar(content: Text(HouseholdCopy.leaveFailed)),
        );
        return;
      }
      messenger.showSnackBar(const SnackBar(content: Text(HouseholdCopy.left)));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyWords = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<HouseholdState> state = ref.watch(householdProvider);
    final HouseholdMovePhase move = ref.watch(householdMoveProvider);
    return CardPage(
      title: HouseholdCopy.pageTitle,
      children: <Widget>[
        if (_busyWords case final String words)
          _BusyLine(words)
        else if (move == HouseholdMovePhase.moving)
          const _BusyLine(HouseholdCopy.moving),
        ...switch (state) {
          AsyncValue(value: final HouseholdState s?) => switch (s) {
            NoHousehold() => _none(context),
            HouseholdOpen() => _open(context, s),
            HouseholdLocked() => _locked(context, s),
          },
          AsyncValue(hasError: true) => <Widget>[
            const _Lead(HouseholdCopy.loadFailed),
            Padding(
              padding: const EdgeInsets.only(top: DialSpace.m),
              child: OutlinedButton(
                onPressed: () => ref.invalidate(householdForUserProvider),
                child: const Text(HouseholdCopy.tryAgain),
              ),
            ),
          ],
          _ => const <Widget>[
            Padding(
              padding: EdgeInsets.all(DialSpace.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        },
      ],
    );
  }

  List<Widget> _none(BuildContext context) {
    final bool hasKey = ref.watch(householdJournalKeyProvider) != null;
    return <Widget>[
      InkEmpty(art: InkArt.house, wash: TrainColors.of(context).leaf.wash),
      const _Lead(HouseholdCopy.intro),
      const SizedBox(height: DialSpace.l),
      FilledButton(
        key: HouseholdPage.startButton,
        onPressed: hasKey && !_busy ? _start : null,
        child: const Text(HouseholdCopy.start),
      ),
      const SizedBox(height: DialSpace.s),
      OutlinedButton(
        key: HouseholdPage.joinButton,
        onPressed: hasKey && !_busy ? () => _join(repair: false) : null,
        child: const Text(HouseholdCopy.join),
      ),
      CardFoot(hasKey ? HouseholdCopy.twoOnly : HouseholdCopy.needsKey),
    ];
  }

  List<Widget> _open(BuildContext context, HouseholdOpen household) {
    final String? partner = _uid == null ? null : household.partnerOf(_uid!);
    return <Widget>[
      const CardSectionLabel(HouseholdCopy.membersLabel),
      DialCard(
        top: 0,
        children: <Widget>[
          const CardRow(label: HouseholdCopy.you),
          if (partner != null)
            const CardRow(label: HouseholdCopy.otherMember)
          else
            CardRow(
              label: HouseholdCopy.waitingForSecond,
              glyph: DialGlyph.right,
              value: const Text(HouseholdCopy.showCode),
              enabled: !_busy && !household.needsMove,
              onTap: () => _invite(household, repair: false),
            ),
        ],
      ),
      if (ref.watch(householdMoveProvider) == HouseholdMovePhase.failed)
        const CardFoot(HouseholdCopy.moveFailed),
      DialCard(
        children: <Widget>[
          CardRow(
            label: HouseholdCopy.shareLabel,
            value: switch (ref.watch(trainingProfileProvider).value) {
              final TrainingProfile p
                  when p.householdShareSeen < householdShareWords =>
                const Text(HouseholdCopy.shareNotAgreed),
              _ => null,
            },
            glyph: DialGlyph.right,
            onTap: _share,
          ),
          CardRow(
            label: HouseholdCopy.pairAgain,
            subtitle: HouseholdCopy.pairAgainBody,
            glyph: DialGlyph.right,
            enabled: !_busy && !household.needsMove,
            onTap: () => _invite(household, repair: true),
          ),
        ],
      ),
      const CardFoot(HouseholdCopy.kitchenShared),
      DialCard(
        children: <Widget>[
          CardRow(
            label: HouseholdCopy.leave,
            danger: true,
            enabled: !_busy,
            onTap: () => _leave(household),
          ),
        ],
      ),
    ];
  }

  List<Widget> _locked(BuildContext context, HouseholdLocked household) =>
      <Widget>[
        _Lead(HouseholdCopy.lockedWhy(household.why)),
        if (household.why != 'no_key') ...<Widget>[
          const SizedBox(height: DialSpace.l),
          FilledButton(
            onPressed: _busy ? null : () => _join(repair: true),
            child: const Text(HouseholdCopy.pairThisAgain),
          ),
        ],
      ];
}

class _Lead extends StatelessWidget {
  const _Lead(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, DialSpace.l, 6, 0),
    child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
  );
}

class _BusyLine extends StatelessWidget {
  const _BusyLine(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, DialSpace.m, 6, 0),
    child: Row(
      children: <Widget>[
        const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: DialSpace.s),
        Expanded(
          child: Text(
            words,
            style: TextStyle(color: DialColors.of(context).muted),
          ),
        ),
      ],
    ),
  );
}

/// Asks before leaving; pops true to keep a copy of the kitchen and plan,
/// false to leave without one, null to stay.
class LeaveHouseholdDialog extends StatefulWidget {
  const LeaveHouseholdDialog({super.key});

  static const Key keepBox = Key('household-keep-copy');

  @override
  State<LeaveHouseholdDialog> createState() => _LeaveHouseholdDialogState();
}

class _LeaveHouseholdDialogState extends State<LeaveHouseholdDialog> {
  bool _keep = true;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(HouseholdCopy.leaveTitle),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(HouseholdCopy.leaveBody),
        const SizedBox(height: DialSpace.m),
        CheckboxListTile(
          key: LeaveHouseholdDialog.keepBox,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _keep,
          onChanged: (bool? v) => setState(() => _keep = v ?? false),
          title: const Text(HouseholdCopy.keepCopy),
        ),
      ],
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(HouseholdCopy.cancel),
      ),
      TextButton(
        style: TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.error,
        ),
        onPressed: () => Navigator.of(context).pop(_keep),
        child: const Text(HouseholdCopy.leave),
      ),
    ],
  );
}
