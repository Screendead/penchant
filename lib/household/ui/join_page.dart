import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/qr_scanner.dart';
import 'package:tracker/household/ui/bring_in_page.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/household/ui/share_page.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/settings_card.dart';

/// What is wrong with a typed household code, in the recovery key's typo
/// checks; null when it reads.
String? householdCodeProblem(RecoveryKeyParse parse) => switch (parse) {
  RecoveryKeyOk() => null,
  RecoveryKeyBadCharacter(:final String character, :final int position) =>
    HouseholdCopy.badCharacter(
      character,
      (position - 1) % RecoveryKey.groupSize + 1,
      (position - 1) ~/ RecoveryKey.groupSize + 1,
    ),
  RecoveryKeyWrongLength(:final int length) => HouseholdCopy.wrongLength(
    length,
  ),
  RecoveryKeyTypo(:final int? position) =>
    position == null
        ? HouseholdCopy.typo
        : HouseholdCopy.typoAt(
            (position - 1) % RecoveryKey.groupSize + 1,
            (position - 1) ~/ RecoveryKey.groupSize + 1,
          ),
};

/// The joining phone: the camera opens on an iPhone, with "Type the code
/// instead" under it; the Mac types the code. With [repair], a member whose
/// journal key changed takes the household key again.
class JoinPage extends ConsumerStatefulWidget {
  const JoinPage({super.key, this.repair = false});

  final bool repair;

  static const Key codeField = Key('household-code-field');

  @override
  ConsumerState<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends ConsumerState<JoinPage> {
  final TextEditingController _typed = TextEditingController();
  String? _error;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    if (ref.read(qrScannerProvider).available) {
      _scanning = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_scan());
      });
    }
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
    });
    final QrScan scan = await ref.read(qrScannerProvider).scan();
    if (!mounted) return;
    setState(() => _scanning = false);
    switch (scan.status) {
      case QrScanStatus.scanned:
        final HouseholdInvite? invite = HouseholdInvite.parse(scan.text ?? '');
        if (invite == null) {
          setState(() => _error = HouseholdCopy.scanFailed);
        } else {
          _confirm(invite);
        }
      case QrScanStatus.cancelled:
        Navigator.of(context).pop();
      case QrScanStatus.typeInstead:
        break;
      case QrScanStatus.denied:
        setState(() => _error = HouseholdCopy.cameraDenied);
      case QrScanStatus.noCamera:
        setState(() => _error = HouseholdCopy.noCamera);
      case QrScanStatus.failed:
        setState(() => _error = HouseholdCopy.scanFailed);
    }
  }

  void _continue() {
    final String? problem = householdCodeProblem(
      RecoveryKey.parse(_typed.text),
    );
    final HouseholdInvite? invite = HouseholdInvite.parse(_typed.text);
    if (problem != null || invite == null) {
      setState(() => _error = problem ?? HouseholdCopy.typo);
      return;
    }
    _confirm(invite);
  }

  Future<void> _confirm(HouseholdInvite invite) async {
    final bool? spent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => JoinConfirmPage(invite: invite, repair: widget.repair),
      ),
    );
    if (spent == true && mounted) _typed.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool canScan = ref.watch(qrScannerProvider).available;
    return CardPage(
      title: widget.repair
          ? HouseholdCopy.pairThisAgain
          : HouseholdCopy.joinTitle,
      children: <Widget>[
        if (_scanning)
          const Padding(
            padding: EdgeInsets.all(DialSpace.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, DialSpace.xs, 6, DialSpace.l),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  HouseholdCopy.typeHeading,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  HouseholdCopy.typeBody,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: DialColors.of(context).muted,
                  ),
                ),
              ],
            ),
          ),
          TextField(
            key: JoinPage.codeField,
            controller: _typed,
            autocorrect: false,
            enableSuggestions: false,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _continue(),
            style: const TextStyle(
              fontFamily: DialFonts.mono,
              fontFeatures: DialFonts.tabular,
              fontSize: 20,
              letterSpacing: 1.5,
              height: 1.4,
            ),
            decoration: InputDecoration(
              labelText: HouseholdCopy.codeLabel,
              errorText: _error,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: DialSpace.l),
          FilledButton(
            onPressed: _continue,
            child: const Text(HouseholdCopy.continueLabel),
          ),
          if (canScan) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            OutlinedButton(
              onPressed: _scan,
              child: const Text(HouseholdCopy.scan),
            ),
          ],
        ],
      ],
    );
  }
}

/// "Join this household?": what joining means in one line, then Join or
/// Cancel.
class JoinConfirmPage extends ConsumerStatefulWidget {
  const JoinConfirmPage({super.key, required this.invite, this.repair = false});

  final HouseholdInvite invite;
  final bool repair;

  static const Key joinButton = Key('household-join-confirm');
  static const Key anotherCodeButton = Key('household-join-another-code');

  @override
  ConsumerState<JoinConfirmPage> createState() => _JoinConfirmPageState();
}

class _JoinConfirmPageState extends ConsumerState<JoinConfirmPage> {
  bool _busy = false;
  String? _error;

  /// The code cannot admit anyone now (used, expired, wrong, or refused), so
  /// Join gives way to going back for another; only a step that never
  /// reached the server is worth trying again.
  bool _spent = false;

  Future<void> _join() async {
    final String? uid = ref.read(userProvider).value?.uid;
    final JournalKey? key = ref.read(householdJournalKeyProvider);
    if (uid == null || key == null) {
      setState(() => _error = HouseholdCopy.needsKey);
      return;
    }
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final String hid;
    try {
      hid = await ref
          .read(householdServiceProvider)
          .join(uid: uid, journalKey: key, invite: widget.invite);
    } on HouseholdRefused catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = HouseholdCopy.refused(e.code);
          _spent = e.code != 'failed';
        });
      }
      return;
    } on Object catch (e, stack) {
      reportError(e, stack, context: 'while joining a household');
      if (mounted) {
        setState(() {
          _busy = false;
          _error = HouseholdCopy.refused('failed');
        });
      }
      return;
    }
    if (!mounted) return;
    if (widget.repair) {
      messenger.showSnackBar(
        const SnackBar(content: Text(HouseholdCopy.repaired)),
      );
      popToHousehold(context);
      return;
    }
    popToHousehold(context);
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => BringInPage(
            hid: hid,
            creator: false,
            next: (_) => const SharePage(pairing: true),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return CardPage(
      title: widget.repair
          ? HouseholdCopy.repairConfirmTitle
          : HouseholdCopy.confirmTitle,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, DialSpace.l, 6, 0),
          child: Text(
            widget.repair
                ? HouseholdCopy.repairConfirmBody
                : HouseholdCopy.confirmBody,
            style: theme.textTheme.bodyLarge,
          ),
        ),
        if (_error case final String error)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, DialSpace.m, 6, 0),
            child: Text(
              error,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: DialSpace.l),
        if (_spent)
          FilledButton(
            key: JoinConfirmPage.anotherCodeButton,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(HouseholdCopy.anotherCode),
          )
        else
          FilledButton(
            key: JoinConfirmPage.joinButton,
            onPressed: _busy ? null : _join,
            child: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    widget.repair
                        ? HouseholdCopy.pairAction
                        : HouseholdCopy.joinAction,
                  ),
          ),
        const SizedBox(height: DialSpace.s),
        OutlinedButton(
          onPressed: _busy ? null : () => popToHousehold(context),
          child: const Text(HouseholdCopy.cancel),
        ),
      ],
    );
  }
}
