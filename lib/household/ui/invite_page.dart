import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/household/ui/household_qr.dart';
import 'package:tracker/household/ui/share_page.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Sends [text] to the system share sheet; tests replace it.
typedef ShareCode = Future<void> Function(String text, Rect? origin);

final Provider<ShareCode> shareCodeProvider = Provider<ShareCode>(
  (Ref ref) => (String text, Rect? origin) async {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: HouseholdCopy.shareSubject,
        sharePositionOrigin: origin,
      ),
    );
  },
);

/// A one-time code for [household] as a QR and as text, live for
/// [inviteShownFor], with "Send code instead" for a code that lives a day.
/// For [repair], the code pairs a device of a member whose journal key
/// changed.
class InvitePage extends ConsumerStatefulWidget {
  const InvitePage({super.key, required this.household, this.repair = false});

  final HouseholdOpen household;
  final bool repair;

  static const Key codeText = Key('household-code-text');
  static const Key sendButton = Key('household-send-code');

  @override
  ConsumerState<InvitePage> createState() => _InvitePageState();
}

class _InvitePageState extends ConsumerState<InvitePage> {
  MadeInvite? _shown;
  bool _sent = false;
  bool _failed = false;
  bool _joined = false;

  /// They joined and then were not kept (their phone refused the household
  /// and left): the spent code gives way to a new one, made once a move to
  /// a fresh key that their leaving started has finished.
  bool _notAdded = false;
  bool _awaitingNew = false;
  Timer? _tick;
  late HouseholdService _service;

  @override
  void initState() {
    super.initState();
    _service = ref.read(householdServiceProvider);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    unawaited(_makeShown());
  }

  @override
  void dispose() {
    _tick?.cancel();
    final MadeInvite? shown = _shown;
    // An unspent shown code is withdrawn; a sent one stays for its day.
    if (shown != null && !_joined && _left(shown) > Duration.zero) {
      unawaited(_cancel(shown));
    }
    super.dispose();
  }

  Future<void> _cancel(MadeInvite made) async {
    try {
      await _service.cancelInvite(made);
    } on Object {
      // Already spent or gone: the rules refuse deleting what is not there,
      // and it expires on its own.
    }
  }

  String? get _uid => ref.read(userProvider).value?.uid;

  /// The household as it is now: a move to a fresh key gives it a new id
  /// while this page is open.
  HouseholdOpen get _household => switch (ref.read(householdProvider).value) {
    final HouseholdOpen now => now,
    _ => widget.household,
  };

  Duration _left(MadeInvite made) => made.expiresAt.difference(clock.now());

  Future<void> _makeShown() async {
    // The page can open before the signed-in user has loaded.
    final String? uid = _uid ?? (await ref.read(userProvider.future))?.uid;
    if (!mounted) return;
    if (uid == null) return;
    final MadeInvite? old = _shown;
    setState(() {
      _failed = false;
      _shown = null;
    });
    if (old != null) unawaited(_cancel(old));
    try {
      final MadeInvite made = await _service
          .invite(_household, uid: uid)
          .timeout(householdStepTimeout);
      if (!mounted) {
        unawaited(_cancel(made));
        return;
      }
      setState(() => _shown = made);
    } on Object catch (e, stack) {
      if (e is! TimeoutException) {
        reportError(e, stack, context: 'while making a household code');
      }
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _send(Rect? origin) async {
    final String? uid = _uid;
    if (uid == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ShareCode share = ref.read(shareCodeProvider);
    final MadeInvite sent;
    try {
      sent = await _service
          .invite(_household, uid: uid, sent: true)
          .timeout(householdStepTimeout);
    } on Object catch (e, stack) {
      if (e is! TimeoutException) {
        reportError(e, stack, context: 'while making a household code to send');
      }
      messenger.showSnackBar(
        const SnackBar(content: Text(HouseholdCopy.codeFailed)),
      );
      return;
    }
    if (!mounted) return;
    final MadeInvite? shown = _shown;
    if (shown != null) unawaited(_cancel(shown));
    setState(() {
      _shown = null;
      _sent = true;
    });
    await share(HouseholdCopy.shareText(sent.invite.text), origin);
  }

  @override
  Widget build(BuildContext context) {
    final HouseholdState? now = ref.watch(householdProvider).value;
    if (!widget.repair && now is HouseholdOpen) {
      final bool grown = now.members.length > widget.household.members.length;
      if (!_joined && grown) {
        _joined = true;
        _notAdded = false;
      } else if (_joined && !grown) {
        _joined = false;
        _notAdded = true;
        _awaitingNew = true;
        _shown = null;
        _sent = false;
      }
      if (_awaitingNew && !now.needsMove) {
        _awaitingNew = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_makeShown());
        });
      }
    }
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final MadeInvite? shown = _shown;
    final bool expired = shown != null && _left(shown) <= Duration.zero;
    return CardPage(
      title: widget.repair
          ? HouseholdCopy.repairTitle
          : HouseholdCopy.inviteTitle,
      children: <Widget>[
        if (_joined) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.xl),
            child: Text(
              HouseholdCopy.joined,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: DialSpace.l),
          FilledButton(
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const SharePage(pairing: true),
              ),
            ),
            child: const Text(HouseholdCopy.next),
          ),
        ] else ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, DialSpace.m, 6, DialSpace.l),
            child: Text(
              widget.repair
                  ? HouseholdCopy.repairHeading
                  : HouseholdCopy.inviteHeading,
              style: theme.textTheme.bodyLarge,
            ),
          ),
          if (_notAdded) const CardFoot(HouseholdCopy.notAdded),
          if (_sent && shown == null)
            const CardFoot(HouseholdCopy.sentNote)
          else if (_failed)
            ..._retry(HouseholdCopy.codeFailed)
          else if (shown == null)
            const SizedBox(
              height: 280,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (expired)
            ..._retry(HouseholdCopy.expired)
          else ...<Widget>[
            Center(
              child: HouseholdQr(
                data: shown.invite.qrPayload,
                size: 264,
                label: HouseholdCopy.qrLabel,
              ),
            ),
            const SizedBox(height: DialSpace.m),
            SelectableText(
              key: InvitePage.codeText,
              RecoveryKey.groupsOf(shown.invite.text).join(' '),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: DialFonts.mono,
                fontFeatures: DialFonts.tabular,
                fontSize: 18,
                letterSpacing: 1,
                height: 1.5,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: DialSpace.xs),
            Text(
              HouseholdCopy.expiresIn(_left(shown)),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: DialFonts.mono,
                fontFeatures: DialFonts.tabular,
                color: colors.muted,
              ),
            ),
          ],
          const SizedBox(height: DialSpace.l),
          if (!widget.repair)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: DialSpace.s),
                Flexible(
                  child: Text(
                    _sent ? HouseholdCopy.waitingSent : HouseholdCopy.waiting,
                    style: TextStyle(color: colors.muted),
                  ),
                ),
              ],
            ),
          const SizedBox(height: DialSpace.l),
          if (!_sent)
            Builder(
              builder: (BuildContext context) => OutlinedButton(
                key: InvitePage.sendButton,
                onPressed: () {
                  final RenderBox? box =
                      context.findRenderObject() as RenderBox?;
                  unawaited(
                    _send(
                      box == null
                          ? null
                          : box.localToGlobal(Offset.zero) & box.size,
                    ),
                  );
                },
                child: const Text(HouseholdCopy.sendInstead),
              ),
            ),
          if (widget.repair) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            FilledButton(
              onPressed: () => popToHousehold(context),
              child: const Text(HouseholdCopy.done),
            ),
          ],
        ],
      ],
    );
  }

  List<Widget> _retry(String why) => <Widget>[
    SizedBox(
      height: 200,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(why, textAlign: TextAlign.center),
          const SizedBox(height: DialSpace.m),
          OutlinedButton(
            onPressed: _makeShown,
            child: const Text(HouseholdCopy.newCode),
          ),
        ],
      ),
    ),
  ];
}
