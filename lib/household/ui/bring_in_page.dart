import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/settings_card.dart';

/// "Bring your kitchen in?" after starting or joining household [hid]: only
/// when the person has a kitchen of their own and the merge is there
/// ([kitchenBringInProvider]); otherwise it gives way to [next] at once.
class BringInPage extends ConsumerStatefulWidget {
  const BringInPage({
    super.key,
    required this.hid,
    required this.creator,
    required this.next,
  });

  final String hid;

  /// The one who started the household sees how many items they have; the
  /// one joining sees how theirs merge with the household's.
  final bool creator;
  final WidgetBuilder next;

  static const Key bringButton = Key('household-bring-in');
  static const Key emptyButton = Key('household-start-empty');

  @override
  ConsumerState<BringInPage> createState() => _BringInPageState();
}

class _BringInPageState extends ConsumerState<BringInPage> {
  Future<BringInPreview>? _preview;
  bool _busy = false;
  bool _gone = false;

  HouseholdOpen? get _household => switch (ref.read(householdProvider).value) {
    final HouseholdOpen h when h.hid == widget.hid => h,
    _ => null,
  };

  void _goOn() {
    if (_gone) return;
    _gone = true;
    unawaited(
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute<void>(builder: widget.next)),
    );
  }

  void _load(KitchenBringIn bringIn, HouseholdOpen household, String uid) {
    _preview = bringIn.preview(household, uid: uid).then((BringInPreview p) {
      if (p.mine == 0 && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _goOn();
        });
      }
      return p;
    });
  }

  Future<void> _bring(KitchenBringIn bringIn, String uid) async {
    final HouseholdOpen? household = _household;
    if (household == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final int n = await bringIn.bringIn(household, uid: uid);
      messenger.showSnackBar(SnackBar(content: Text(HouseholdCopy.brought(n))));
    } on Object catch (e, stack) {
      reportError(e, stack, context: 'while bringing a kitchen in');
      messenger.showSnackBar(
        const SnackBar(content: Text(HouseholdCopy.bringFailed)),
      );
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (mounted) _goOn();
  }

  @override
  Widget build(BuildContext context) {
    final KitchenBringIn? bringIn = ref.watch(kitchenBringInProvider);
    final String? uid = ref.watch(userProvider).value?.uid;
    ref.watch(householdProvider);
    final HouseholdOpen? household = _household;
    if (bringIn == null || uid == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _goOn();
      });
      return const CardPage(
        title: HouseholdCopy.bringTitle,
        children: <Widget>[],
      );
    }
    if (household != null && _preview == null) _load(bringIn, household, uid);
    return CardPage(
      title: HouseholdCopy.bringTitle,
      children: <Widget>[
        FutureBuilder<BringInPreview>(
          future: _preview,
          builder: (BuildContext context, AsyncSnapshot<BringInPreview> snap) {
            final BringInPreview? p = snap.data;
            if (snap.hasError) {
              return Padding(
                padding: const EdgeInsets.only(top: DialSpace.l),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(HouseholdCopy.bringFailed),
                    const SizedBox(height: DialSpace.l),
                    FilledButton(
                      onPressed: _goOn,
                      child: const Text(HouseholdCopy.next),
                    ),
                  ],
                ),
              );
            }
            if (p == null || p.mine == 0) {
              return const Padding(
                padding: EdgeInsets.all(DialSpace.xl),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, DialSpace.l, 6, 0),
                  child: Text(
                    widget.creator
                        ? HouseholdCopy.bringBody(p.mine)
                        : HouseholdCopy.bringMerge(
                            p.inHousehold,
                            p.mine,
                            p.alreadyThere,
                          ),
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                const SizedBox(height: DialSpace.l),
                FilledButton(
                  key: BringInPage.bringButton,
                  onPressed: _busy ? null : () => _bring(bringIn, uid),
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(HouseholdCopy.bringThem),
                ),
                const SizedBox(height: DialSpace.s),
                OutlinedButton(
                  key: BringInPage.emptyButton,
                  onPressed: _busy ? null : _goOn,
                  child: const Text(HouseholdCopy.startEmpty),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
