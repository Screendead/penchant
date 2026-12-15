import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tracker/account/sign_out.dart';
import 'package:tracker/crypto/e2ee_enabled.dart';
import 'package:tracker/crypto/key_store.dart';
import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/journal_key/recovery_key_state.dart';
import 'package:tracker/journal_key/secret_clipboard.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/design/skins/skin_shape.dart';

class RecoveryKeyCopy {
  static const String cardTitle = 'Save your recovery key';
  static const String cardBody =
      'Your entries are encrypted on this phone. If you lose it and your '
      'iCloud Keychain, the recovery key is the only way back in.';
  static const String notNow = 'Not now';
  static const String saveKey = 'Save key';
  static const String pageTitle = 'Recovery key';
  static const String settingsRow = 'Recovery key';
  static const String settingsSubtitle = 'Opens your journal on a new device';
  static const String intro =
      'Keep it somewhere other than this phone: a password manager, or '
      'printed and put away.';
  static const String noKey =
      'This device has no recovery key yet. One is made with your journal key '
      'and shows here.';
  static const String keptInICloud = 'Journal key kept in iCloud Keychain.';
  static const String keptOnDevice = 'Journal key kept on this device only.';
  static String keychainStatus(int? status) => status == null
      ? 'iCloud Keychain refused it.'
      : 'iCloud Keychain refused it (status $status).';
  static const String copy = 'Copy';
  static const String copied =
      'Recovery key copied to this device only. It clears in 2 minutes.';
  // macOS has no local-only pasteboard item: Universal Clipboard carries the
  // copy to the user's other Apple devices.
  static const String copiedOnMac =
      'Recovery key copied. Your other Apple devices can paste it too. It '
      'clears from this Mac in 2 minutes.';
  static const String copyFailed =
      "Couldn't copy the recovery key. Write it down or use Share.";
  static const String share = 'Share';
  static const String shareSubject = 'Penchant recovery key';
  static const String savedIt = "I've saved it";
  static const String confirmTitle = 'Check your copy';
  static String confirmPrompt(int group) =>
      'From the copy you just saved, type group $group, the last block of '
      'four characters.';
  static String confirmLabel(int group) => 'Group $group';
  static const String confirm = 'Confirm';
  static String confirmWrong(int group) =>
      "That doesn't match group $group. Check your saved copy.";
  static const String showAgain = 'Show the key again';
  static const String checked = 'Recovery key checked';
  static const String saveFailed =
      "Couldn't record that you saved the key. Try again.";
  static const String unlockFailed =
      "Couldn't open the journal with that key. Try again.";
  static const String entryTitle = 'Unlock your journal';
  static const String entryHeading = 'This device needs your journal key';
  static const String entryBody =
      'Your other devices pass it on through iCloud Keychain. If none of them '
      'is signed in, enter the recovery key you saved.';
  static const String entryLabel = 'Recovery key';
  static const String unlock = 'Unlock';
  static String badCharacter(String c, int inGroup, int group) =>
      '"$c" (character $inGroup of group $group) is not used in recovery '
      'keys.';
  static String wrongLength(int length) =>
      'A recovery key has ${RecoveryKey.characters} characters; this has '
      '$length.';
  static String typoAt(int inGroup, int group) =>
      'Character $inGroup of group $group looks wrong. The rest checks out.';
  static const String typo =
      'This is not a valid recovery key. Check it against your saved copy.';
  static const String notThisJournal =
      'That is a recovery key, but for a different journal.';
  static const String waitingTitle = 'Opening your journal';
  static const String waitingHeading =
      'Waiting for your journal key from iCloud Keychain…';
  static const String waitingBody =
      'Your other devices pass it on. Your journal opens when it arrives.';
  static const String stillWaiting =
      'Still waiting. iCloud Keychain can take a while; you can enter your '
      'recovery key instead.';
  static const String enterInstead = 'Enter recovery key instead';
  static const String lostKey = "I've lost my key";
  static const String signOut = 'Sign out';
  static const String lostTitle = 'Lost your recovery key?';
  static const String lostBody =
      "Without it, the entries in your journal can't be opened by anyone, "
      'including us.';
  static const String lostWayForward =
      'The only way forward is to start a new journal. Your old entries stay '
      'unreadable for good.';
  static const String startNewJournal = 'Start a new journal';
  static const String keepLooking = 'Keep looking';
  static const String startNewFailed =
      "Couldn't start a new journal. Try again.";
}

/// The dismissible offer on Today, shown once [recoveryCardDue] says so.
class RecoveryKeyCard extends ConsumerWidget {
  const RecoveryKeyCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(e2eeEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final bool due = recoveryCardDue(
      ref.watch(recoveryKeyStatusProvider),
      ref.watch(todayProvider),
    );
    if (!due || ref.watch(recoveryCardHiddenProvider)) {
      return const SizedBox.shrink();
    }
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.s),
      child: DialCard(
        top: 0,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, DialSpace.m, 8, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    StrokeIcon(
                      DialGlyph.lock,
                      size: 20,
                      color: theme.colorScheme.onSurface,
                    ),
                    const SizedBox(width: DialSpace.xs),
                    Expanded(
                      child: Text(
                        RecoveryKeyCopy.cardTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    RecoveryKeyCopy.cardBody,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    TextButton(
                      onPressed: () {
                        ref.read(recoveryCardHiddenProvider.notifier).hide();
                        ref.read(recoveryKeyActionsProvider).dismissCard();
                      },
                      child: const Text(RecoveryKeyCopy.notNow),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(
                        context,
                      ).pushNamed(RecoveryKeyPage.route),
                      child: const Text(RecoveryKeyCopy.saveKey),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyGroups extends StatelessWidget {
  const _KeyGroups(this.groups);

  final List<String> groups;

  static const int _perRow = 4;

  Widget _tile(
    BuildContext context,
    String group,
    ThemeData theme,
    DialColors colors,
  ) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      color: colors.surface2,
      borderRadius: skinRadius(context, 12),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        group,
        style: TextStyle(
          fontFamily: DialFonts.mono,
          fontFeatures: DialFonts.tabular,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.5,
          color: theme.colorScheme.onSurface,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    return Semantics(
      label: 'Recovery key: ${groups.join(', ')}',
      excludeSemantics: true,
      child: Column(
        children: <Widget>[
          for (int row = 0; row < groups.length; row += _perRow) ...<Widget>[
            if (row > 0) const SizedBox(height: DialSpace.xs),
            Row(
              children: <Widget>[
                for (int i = row; i < row + _perRow; i++) ...<Widget>[
                  if (i > row) const SizedBox(width: DialSpace.xs),
                  Expanded(
                    child: i < groups.length
                        ? _tile(context, groups[i], theme, colors)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows the recovery key with Copy and Share, then asks for its last group
/// back. Reached from Today's card and from Account settings.
class RecoveryKeyPage extends ConsumerStatefulWidget {
  const RecoveryKeyPage({super.key});

  static const String route = '/settings/recovery-key';
  static const Key confirmField = Key('recovery-confirm-field');

  @override
  ConsumerState<RecoveryKeyPage> createState() => _RecoveryKeyPageState();
}

class _RecoveryKeyPageState extends ConsumerState<RecoveryKeyPage> {
  bool _confirming = false;
  String? _error;
  final TextEditingController _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _confirm(List<String> groups) async {
    if (RecoveryKey.normalise(_typed.text) != groups.last) {
      setState(() => _error = RecoveryKeyCopy.confirmWrong(groups.length));
      return;
    }
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(recoveryKeyActionsProvider).markSaved();
    } on Object {
      if (mounted) {
        setState(() => _error = RecoveryKeyCopy.saveFailed);
      }
      return;
    }
    ref.read(recoveryCardHiddenProvider.notifier).hide();
    messenger.showSnackBar(
      const SnackBar(content: Text(RecoveryKeyCopy.checked)),
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final RecoveryKeyStatus? status = ref.watch(recoveryKeyStatusProvider);
    if (status == null) {
      return const CardPage(
        title: RecoveryKeyCopy.pageTitle,
        children: <Widget>[CardFoot(RecoveryKeyCopy.noKey)],
      );
    }
    final List<String> groups = RecoveryKey.groupsOf(status.formatted);
    return _confirming ? _confirmStep(groups) : _showStep(status, groups);
  }

  Widget _showStep(RecoveryKeyStatus status, List<String> groups) {
    final ThemeData theme = Theme.of(context);
    return CardPage(
      title: RecoveryKeyCopy.pageTitle,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, DialSpace.xs, 6, 0),
          child: Text(
            RecoveryKeyCopy.intro,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
        ),
        DialCard(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(DialSpace.m),
              child: _KeyGroups(groups),
            ),
          ],
        ),
        const SizedBox(height: DialSpace.m),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                child: const Text(RecoveryKeyCopy.copy),
                onPressed: () async {
                  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
                    context,
                  );
                  try {
                    await const SecretClipboard().copy(status.formatted);
                  } on SecretClipboardException {
                    messenger.showSnackBar(
                      const SnackBar(content: Text(RecoveryKeyCopy.copyFailed)),
                    );
                    return;
                  }
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        defaultTargetPlatform == TargetPlatform.macOS
                            ? RecoveryKeyCopy.copiedOnMac
                            : RecoveryKeyCopy.copied,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: DialSpace.s),
            Expanded(
              child: Builder(
                builder: (BuildContext context) => OutlinedButton(
                  child: const Text(RecoveryKeyCopy.share),
                  onPressed: () {
                    final RenderBox? box =
                        context.findRenderObject() as RenderBox?;
                    SharePlus.instance.share(
                      ShareParams(
                        text: status.formatted,
                        subject: RecoveryKeyCopy.shareSubject,
                        sharePositionOrigin: box == null
                            ? null
                            : box.localToGlobal(Offset.zero) & box.size,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: DialSpace.xl),
        FilledButton(
          onPressed: () => setState(() {
            _confirming = true;
            _error = null;
            _typed.clear();
          }),
          child: const Text(RecoveryKeyCopy.savedIt),
        ),
        if (status.location case final KeyLocation location)
          CardFoot(
            location == KeyLocation.synced
                ? RecoveryKeyCopy.keptInICloud
                : RecoveryKeyCopy.keptOnDevice,
          ),
        if (status.location == KeyLocation.thisDevice && status.syncRefused)
          CardFoot(RecoveryKeyCopy.keychainStatus(status.syncRefusalStatus)),
      ],
    );
  }

  Widget _confirmStep(List<String> groups) {
    final ThemeData theme = Theme.of(context);
    final int last = groups.length;
    return CardPage(
      title: RecoveryKeyCopy.confirmTitle,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, DialSpace.xs, 6, DialSpace.l),
          child: Text(
            RecoveryKeyCopy.confirmPrompt(last),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
        ),
        TextField(
          key: RecoveryKeyPage.confirmField,
          controller: _typed,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          style: TextStyle(
            fontFamily: DialFonts.mono,
            fontFeatures: DialFonts.tabular,
            fontSize: 22,
            letterSpacing: 3,
          ),
          decoration: InputDecoration(
            labelText: RecoveryKeyCopy.confirmLabel(last),
            errorText: _error,
            errorMaxLines: 3,
          ),
          onChanged: (_) {
            if (_error != null) {
              setState(() => _error = null);
            }
          },
          onSubmitted: (_) => _confirm(groups),
        ),
        const SizedBox(height: DialSpace.xl),
        FilledButton(
          onPressed: () => _confirm(groups),
          child: const Text(RecoveryKeyCopy.confirm),
        ),
        const SizedBox(height: DialSpace.xs),
        TextButton(
          onPressed: () => setState(() => _confirming = false),
          child: const Text(RecoveryKeyCopy.showAgain),
        ),
      ],
    );
  }
}

/// The message for text that is not this journal's recovery key, or null
/// when [parse] is a well-formed key.
String? recoveryKeyProblem(RecoveryKeyParse parse) => switch (parse) {
  RecoveryKeyOk() => null,
  RecoveryKeyBadCharacter(:final String character, :final int position) =>
    RecoveryKeyCopy.badCharacter(
      character,
      (position - 1) % RecoveryKey.groupSize + 1,
      (position - 1) ~/ RecoveryKey.groupSize + 1,
    ),
  RecoveryKeyWrongLength(:final int length) => RecoveryKeyCopy.wrongLength(
    length,
  ),
  RecoveryKeyTypo(:final int? position, :final int? group) =>
    position == null
        ? RecoveryKeyCopy.typo
        : RecoveryKeyCopy.typoAt(
            (position - 1) % RecoveryKey.groupSize + 1,
            group!,
          ),
};

/// Asks for the recovery key on a device that has no journal key.
class RecoveryKeyEntryPage extends ConsumerStatefulWidget {
  const RecoveryKeyEntryPage({super.key});

  static const Key field = Key('recovery-entry-field');

  @override
  ConsumerState<RecoveryKeyEntryPage> createState() =>
      _RecoveryKeyEntryPageState();
}

class _RecoveryKeyEntryPageState extends ConsumerState<RecoveryKeyEntryPage> {
  final TextEditingController _typed = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _whileBusy(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _signOut() =>
      signOutAsking(context, ref.read(accountProvider), busy: _whileBusy);

  Future<void> _unlock() async {
    final RecoveryKeyParse parse = RecoveryKey.parse(_typed.text);
    final String? problem = recoveryKeyProblem(parse);
    if (problem != null || parse is! RecoveryKeyOk) {
      setState(() => _error = problem);
      return;
    }
    setState(() => _busy = true);
    UnlockOutcome outcome;
    try {
      outcome = await ref.read(recoveryKeyActionsProvider).unlock(parse.key);
    } on Object {
      // A throw must not leave Unlock disabled: this page is the only way in.
      outcome = const UnlockFailed(RecoveryKeyCopy.unlockFailed);
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (outcome) {
        UnlockOpened() => null,
        UnlockNotThisJournal() => RecoveryKeyCopy.notThisJournal,
        UnlockFailed(:final String message) => message,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return CardPage(
      title: RecoveryKeyCopy.entryTitle,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, DialSpace.xs, 6, DialSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                RecoveryKeyCopy.entryHeading,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                RecoveryKeyCopy.entryBody,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: DialColors.of(context).muted,
                ),
              ),
            ],
          ),
        ),
        TextField(
          key: RecoveryKeyEntryPage.field,
          controller: _typed,
          autocorrect: false,
          enableSuggestions: false,
          // One line where the key fits, so the pill hugs it; it grows
          // only where the key wraps.
          minLines: 1,
          maxLines: 3,
          textCapitalization: TextCapitalization.characters,
          style: TextStyle(
            fontFamily: DialFonts.mono,
            fontFeatures: DialFonts.tabular,
            fontSize: 20,
            letterSpacing: 1.5,
            height: 1.4,
          ),
          decoration: InputDecoration(
            labelText: RecoveryKeyCopy.entryLabel,
            errorText: _error,
            errorMaxLines: 3,
          ),
          onChanged: (_) {
            if (_error != null) {
              setState(() => _error = null);
            }
          },
        ),
        const SizedBox(height: DialSpace.xl),
        FilledButton(
          onPressed: _busy ? null : _unlock,
          child: const Text(RecoveryKeyCopy.unlock),
        ),
        const SizedBox(height: DialSpace.xs),
        TextButton(
          onPressed: _busy
              ? null
              : () => Navigator.of(context).push(
                  DialPageRoute<void>(
                    builder: (_) => const RecoveryKeyLostPage(),
                  ),
                ),
          child: const Text(RecoveryKeyCopy.lostKey),
        ),
        TextButton(
          onPressed: _busy ? null : _signOut,
          child: const Text(RecoveryKeyCopy.signOut),
        ),
      ],
    );
  }
}

/// Says what losing the recovery key costs, and offers the one way on: a
/// new journal.
class RecoveryKeyLostPage extends ConsumerStatefulWidget {
  const RecoveryKeyLostPage({super.key});

  @override
  ConsumerState<RecoveryKeyLostPage> createState() =>
      _RecoveryKeyLostPageState();
}

class _RecoveryKeyLostPageState extends ConsumerState<RecoveryKeyLostPage> {
  bool _busy = false;
  String? _error;

  Future<void> _startNewJournal() async {
    final NavigatorState navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(recoveryKeyActionsProvider).startNewJournal();
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = RecoveryKeyCopy.startNewFailed;
        });
      }
      return;
    }
    _forgetCoach();
    if (mounted) {
      navigator.pop();
    }
  }

  // Not awaited: offline, the deletes wait for the connection, and the new
  // journal must not wait on them.
  void _forgetCoach() {
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return;
    try {
      unawaited(
        ref
            .read(coachStoreProvider)
            .forget(uid)
            .catchError(
              (Object e, StackTrace stack) => reportError(
                e,
                stack,
                context: 'while clearing the coach for a new journal',
              ),
            ),
      );
    } catch (e, stack) {
      reportError(e, stack, context: 'while clearing the coach');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    return CardPage(
      title: RecoveryKeyCopy.lostTitle,
      children: <Widget>[
        DialCard(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(DialSpace.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    RecoveryKeyCopy.lostBody,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: DialSpace.xs),
                  Text(
                    RecoveryKeyCopy.lostWayForward,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, DialSpace.s, 6, 0),
            child: Text(
              _error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: DialSpace.xl),
        FilledButton(
          style: filledIn(
            context,
            fill: theme.colorScheme.error,
            ink: theme.colorScheme.onError,
          ),
          onPressed: _busy ? null : _startNewJournal,
          child: const Text(RecoveryKeyCopy.startNewJournal),
        ),
        const SizedBox(height: DialSpace.xs),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text(RecoveryKeyCopy.keepLooking),
        ),
      ],
    );
  }
}

/// Shown on a device holding no journal key while the server says one exists:
/// iCloud Keychain may not have delivered it yet. The key service keeps
/// reading the keychain, and the gate opens once the right key is there.
class RecoveryKeyWaitingPage extends ConsumerStatefulWidget {
  const RecoveryKeyWaitingPage({super.key});

  static const Duration slowAfter = Duration(minutes: 2);

  @override
  ConsumerState<RecoveryKeyWaitingPage> createState() =>
      _RecoveryKeyWaitingPageState();
}

class _RecoveryKeyWaitingPageState
    extends ConsumerState<RecoveryKeyWaitingPage> {
  late final Timer _slow;
  bool _isSlow = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _slow = Timer(
      RecoveryKeyWaitingPage.slowAfter,
      () => setState(() => _isSlow = true),
    );
  }

  @override
  void dispose() {
    _slow.cancel();
    super.dispose();
  }

  Future<void> _whileBusy(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return CardPage(
      title: RecoveryKeyCopy.waitingTitle,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, DialSpace.xs, 6, DialSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: DialSpace.s),
                  Expanded(
                    child: Text(
                      RecoveryKeyCopy.waitingHeading,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Semantics(
                liveRegion: true,
                child: Text(
                  _isSlow
                      ? RecoveryKeyCopy.stillWaiting
                      : RecoveryKeyCopy.waitingBody,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: DialColors.of(context).muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        FilledButton(
          onPressed: _busy
              ? null
              : () => Navigator.of(context).push(
                  DialPageRoute<void>(
                    builder: (_) => const RecoveryKeyEntryPage(),
                  ),
                ),
          child: const Text(RecoveryKeyCopy.enterInstead),
        ),
        const SizedBox(height: DialSpace.xs),
        TextButton(
          onPressed: _busy
              ? null
              : () => signOutAsking(
                  context,
                  ref.read(accountProvider),
                  busy: _whileBusy,
                ),
          child: const Text(RecoveryKeyCopy.signOut),
        ),
      ],
    );
  }
}

/// Holds [child], the app's navigator, closed behind [RecoveryKeyEntryPage]
/// (or [RecoveryKeyWaitingPage] first, while this device holds no key) while
/// a signed-in user's journal needs its recovery key on this device.
/// For [MaterialApp.builder], so no route shows while the journal is locked.
class RecoveryKeyGate extends ConsumerWidget {
  const RecoveryKeyGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool applies =
        ref.watch(e2eeEnabledProvider) && ref.watch(userProvider).value != null;
    if (applies && ref.watch(journalKeyPendingProvider)) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!applies || !ref.watch(journalNeedsRecoveryKeyProvider)) {
      return child;
    }
    final bool waiting = ref.watch(journalKeyAwaitingSyncProvider);
    // Above the app's navigator: the entry page needs one of its own for its
    // dialogs and the lost-key page. Keyed, since onGenerateRoute builds the
    // first page only once.
    return Navigator(
      key: ValueKey<bool>(waiting),
      onGenerateRoute: (RouteSettings settings) => DialPageRoute<void>(
        settings: settings,
        builder: (_) => waiting
            ? const RecoveryKeyWaitingPage()
            : const RecoveryKeyEntryPage(),
      ),
    );
  }
}
