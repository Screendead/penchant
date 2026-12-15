import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/account/account_copy.dart';
import 'package:tracker/account/auth_errors.dart';
import 'package:tracker/account/export_action.dart';
import 'package:tracker/account/sign_out.dart';
import 'package:tracker/account_settings.dart';
import 'package:tracker/app_lock/app_lock.dart';
import 'package:tracker/app_lock/device_auth.dart';
import 'package:tracker/appearance_settings.dart';
import 'package:tracker/backup/backup_page.dart';
import 'package:tracker/claude/claude_settings_page.dart';
import 'package:tracker/crypto/e2ee_enabled.dart';
import 'package:tracker/crypto/plaintext_migration.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/journal_key/recovery_key_screens.dart';
import 'package:tracker/manage_data.dart';
import 'package:tracker/mood/mood_preview_settings.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/mac_calendar_provider.dart';
import 'package:tracker/providers/package_info_provider.dart';
import 'package:tracker/providers/reduce_motion_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/reduce_motion_settings.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/reminder_settings.dart';
import 'package:tracker/report/report_page.dart';
import 'package:tracker/settings_food_rows.dart';
import 'package:tracker/train/coach/coach_data_copy_setting.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/widgets/settings_card.dart';

// Nothing signs a guest back in, so signing out erases their journal rather
// than leave it on the server under a uid nothing can reach.
Future<bool> _confirmGuestSignOut(BuildContext context) async {
  final bool? leave = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text(AccountCopy.guestSignOutTitle),
      content: const Text(AccountCopy.guestSignOutBody),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text(AccountCopy.cancel),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text(AccountCopy.guestSignOutAction),
        ),
      ],
    ),
  );
  return leave ?? false;
}

class Settings extends ConsumerStatefulWidget {
  const Settings({super.key});

  static const String lockLabel = 'App lock';
  static String lockSubtitle(Biometry biometry) =>
      'Ask for ${unlockMethod(biometry)} when Penchant opens';
  static const String lockUnavailable =
      'Set a passcode on this device to use App lock.';
  static const String lockNotConfirmed = 'App lock stays off.';

  static const String route = '/settings';
  static const String title = 'Settings';
  static const String accountLabel = 'Account';
  static const String habitsSection = 'Habits';
  static const String habitsLabel = 'Your habits';
  static const String reminderLabel = 'Reminder';
  static const String trainingSection = 'Training';
  static const String foodSection = 'Food';
  static const String claudeSection = 'Claude';
  static const String coachLabel = 'Coach';
  static const String coachSubtitle =
      'Whether it runs your plan, and what it sees';
  static const String dataSection = 'Privacy and data';
  static const String dataFoot =
      'Delete your account and journal under Account.';
  static const String appSection = 'App';

  static const String calendarLabel = 'Suggest tags from Calendar';
  static const String calendarBody =
      'Get Meeting suggested when you log just after an event. Penchant reads '
      'only when each event starts and ends and how many people it lists, on '
      'this Mac, never writes to your calendar, and sends none of it anywhere.';
  static const String calendarDenied =
      'To get Meeting suggested, give Penchant full access to Calendars in '
      'System Settings › Privacy & Security.';

  @override
  ConsumerState<Settings> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<Settings> {
  bool _signingOut = false;
  bool _exporting = false;
  final GlobalKey _exportRow = GlobalKey();
  // Access may be granted in System Settings while this page stays open.
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      _lifecycle = AppLifecycleListener(
        onResume: () => ref.invalidate(macCalendarAccessProvider),
      );
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _setLock(bool on) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final LockToggleResult result = await ref
        .read(appLockProvider.notifier)
        .setEnabled(on);
    final String? note = switch (result) {
      LockToggleResult.done => null,
      LockToggleResult.unavailable => Settings.lockUnavailable,
      LockToggleResult.notConfirmed => Settings.lockNotConfirmed,
    };
    if (note != null) {
      messenger.showSnackBar(SnackBar(content: Text(note)));
    }
  }

  Future<void> _export() async {
    if (_exporting) {
      return;
    }
    final Rect? origin = exportOrigin(_exportRow);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final String? failure = await shareAccountExport(ref, origin: origin);
      if (failure != null) {
        messenger.showSnackBar(SnackBar(content: Text(failure)));
      }
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _signOut() async {
    final NavigatorState navigator = Navigator.of(context);
    final Account account = ref.read(accountProvider);
    final ModalRoute<dynamic>? route = ModalRoute.of(context);
    if (account.isGuest) {
      await _eraseGuest(
        account,
        navigator,
        route,
        ScaffoldMessenger.of(context),
      );
      return;
    }
    if (await signOutAsking(context, account, busy: _whileSigningOut)) {
      _popToHome(navigator, route);
    }
  }

  // Deleting the guest's Auth user signs it out. A failure leaves it signed in,
  // so whatever remains stays reachable for another try.
  Future<void> _eraseGuest(
    Account account,
    NavigatorState navigator,
    ModalRoute<dynamic>? route,
    ScaffoldMessengerState messenger,
  ) async {
    if (!await _confirmGuestSignOut(context) || !mounted) {
      return;
    }
    try {
      await _whileSigningOut(account.deleteAccount);
    } on DeletionIncompleteException catch (e, stack) {
      reportError(e.cause, stack, context: 'while erasing a guest journal');
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              AccountCopy.guestSignOutIncomplete(authErrorMessage(e.cause)),
            ),
          ),
        );
      }
      return;
    } catch (e, stack) {
      reportError(e, stack, context: 'while erasing a guest journal');
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(AccountCopy.guestSignOutFailed(authErrorMessage(e))),
          ),
        );
      }
      return;
    }
    _popToHome(navigator, route);
    if (messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text(AccountCopy.guestErased)),
      );
    }
  }

  // MyApp pops every page once the uid changes, which is usually before the
  // sign-out returns (it clears the cache after Auth signs out). A pop after
  // that would close whatever the sign-in screen has opened since, such as
  // the reset-password dialog.
  void _popToHome(NavigatorState navigator, ModalRoute<dynamic>? route) {
    if (route?.isActive ?? false) {
      navigator.popUntil((Route<dynamic> r) => r.isFirst);
    }
  }

  // Waiting for unsynced entries can take seconds; the tile stays disabled
  // meanwhile so a second tap cannot start a second sign-out.
  Future<void> _whileSigningOut(Future<void> Function() signOut) async {
    setState(() => _signingOut = true);
    try {
      await signOut();
    } finally {
      if (mounted) {
        setState(() => _signingOut = false);
      }
    }
  }

  Widget _lockRow() {
    final AppLockState lock = ref.watch(appLockProvider);
    final bool on = lock.enabled;
    final Biometry biometry =
        ref.watch(deviceAuthStatusProvider).value?.biometry ?? Biometry.none;
    return MergeSemantics(
      child: CardRow(
        label: Settings.lockLabel,
        subtitle: Settings.lockSubtitle(biometry),
        enabled: !lock.authenticating,
        onTap: () => _setLock(!on),
        trailing: Switch.adaptive(
          value: on,
          activeTrackColor: Theme.of(context).colorScheme.primary,
          onChanged: lock.authenticating ? null : _setLock,
        ),
      ),
    );
  }

  // Off until turned on here, which asks macOS for access.
  Widget _calendarRow() {
    final bool chosen = ref.watch(calendarSuggestionsProvider);
    final CalendarAccess? access = ref.watch(macCalendarAccessProvider).value;
    final bool on = chosen && access == CalendarAccess.full;
    final bool refused =
        chosen &&
        access != null &&
        access != CalendarAccess.full &&
        access != CalendarAccess.notDetermined;
    void set(bool value) =>
        ref.read(calendarSuggestionsProvider.notifier).choose(value);
    return MergeSemantics(
      child: CardRow(
        label: Settings.calendarLabel,
        subtitle: refused ? Settings.calendarDenied : Settings.calendarBody,
        onTap: () => set(!on),
        trailing: Switch.adaptive(
          value: on,
          activeTrackColor: Theme.of(context).colorScheme.primary,
          onChanged: set,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? version = ref
        .watch(packageInfoProvider)
        .whenOrNull(data: (info) => '${info.version} (${info.buildNumber})');
    // The profile stream, since linking a guest or changing the address
    // leaves the auth-state User as it was.
    final String? email = ref.watch(
      userProfileProvider.select(
        (AsyncValue<User?> user) => (user.value?.isAnonymous ?? false)
            ? AccountCopy.guest
            : user.value?.email,
      ),
    );
    final String? sealing = migrationNote(
      ref.watch(plaintextMigrationProvider),
    );
    final NudgeSettings nudge = ref.watch(dailyNudgeProvider);
    final bool e2ee = ref.watch(e2eeEnabledProvider);
    final List<Widget> food = foodSettingsRows(context, ref);
    void open(String route) => Navigator.of(context).pushNamed(route);
    return CardPage(
      title: Settings.title,
      children: <Widget>[
        DialCard(
          children: <Widget>[
            CardRow(
              label: Settings.accountLabel,
              value: email == null || email.isEmpty
                  ? null
                  : Text(email, overflow: TextOverflow.ellipsis),
              glyph: DialGlyph.right,
              onTap: () => open(AccountSettings.route),
            ),
          ],
        ),
        const CardSectionLabel(Settings.habitsSection),
        DialCard(
          top: 0,
          children: <Widget>[
            CardRow(
              label: Settings.habitsLabel,
              glyph: DialGlyph.right,
              onTap: () => open(ManageData.route),
            ),
            CardRow(
              label: Settings.reminderLabel,
              value: Text(
                nudge.enabled ? nudgeTimeLabel(context, nudge.time) : 'Off',
              ),
              glyph: DialGlyph.right,
              onTap: () => open(ReminderSettings.route),
            ),
            if (defaultTargetPlatform == TargetPlatform.macOS) _calendarRow(),
          ],
        ),
        const CardSectionLabel(Settings.trainingSection),
        DialCard(
          top: 0,
          children: switch (ref.watch(trainingProfileProvider)) {
            AsyncData<TrainingProfile?>(value: final TrainingProfile p) =>
              trainingSettingsRows(context, ref, p),
            AsyncData<TrainingProfile?>() => const <Widget>[
              CardRow(label: TrainSettingsPage.noProfile),
            ],
            AsyncError<TrainingProfile?>() => const <Widget>[
              CardRow(label: TrainSettingsPage.loadFailed),
            ],
            _ => const <Widget>[CardRow(label: Settings.trainingSection)],
          },
        ),
        if (food.isNotEmpty) ...<Widget>[
          const CardSectionLabel(Settings.foodSection),
          DialCard(top: 0, children: food),
        ],
        const CardSectionLabel(Settings.claudeSection),
        DialCard(
          top: 0,
          children: <Widget>[
            CardRow(
              label: Settings.coachLabel,
              subtitle: Settings.coachSubtitle,
              glyph: DialGlyph.right,
              onTap: () =>
                  pushSettings<void>(context, const TrainCoachSettingsPage()),
            ),
            CardRow(
              label: ClaudeSettingsPage.title,
              subtitle: ClaudeSettingsPage.rowValue,
              glyph: DialGlyph.right,
              onTap: () => open(ClaudeSettingsPage.route),
            ),
          ],
        ),
        const CardSectionLabel(Settings.dataSection),
        DialCard(
          top: 0,
          children: <Widget>[
            CardRow(
              key: _exportRow,
              label: AccountCopy.exportTitle,
              value: const Text(AccountCopy.exportFormats),
              enabled: !_exporting,
              glyph: _exporting ? null : DialGlyph.share,
              trailing: _exporting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _export,
            ),
            CardRow(
              label: ReportOptionsPage.settingsLabel,
              value: const Text(ReportOptionsPage.settingsValue),
              glyph: DialGlyph.right,
              onTap: () => open(ReportOptionsPage.route),
            ),
            if (e2ee)
              CardRow(
                label: BackupCopy.settingsRow,
                glyph: DialGlyph.right,
                onTap: () => open(BackupPage.route),
              ),
            if (e2ee)
              CardRow(
                label: RecoveryKeyCopy.settingsRow,
                glyph: DialGlyph.right,
                onTap: () => open(RecoveryKeyPage.route),
              ),
            if (sealing != null)
              CardRow(label: 'Encryption', value: Text(sealing)),
            ...coachDataCopyRows(ref),
          ],
        ),
        const CardFoot(Settings.dataFoot),
        const CardSectionLabel(Settings.appSection),
        DialCard(
          top: 0,
          children: <Widget>[
            _lockRow(),
            CardRow(
              label: 'Appearance',
              value: Text(
                appearanceSummary(
                  ref.watch(themeChoiceProvider),
                  ref.watch(appearanceProvider),
                ),
              ),
              glyph: DialGlyph.right,
              onTap: () => open(AppearanceSettings.route),
            ),
            CardRow(
              label: 'Reduce motion',
              value: Text(motionRowValue(ref.watch(reduceMotionProvider))),
              glyph: DialGlyph.right,
              onTap: () => open(ReduceMotionSettings.route),
            ),
            CardRow(
              label: 'About',
              value: version == null
                  ? null
                  : Text(
                      version,
                      style: TextStyle(
                        fontFamily: DialFonts.mono,
                        fontFeatures: DialFonts.tabular,
                      ),
                    ),
              glyph: DialGlyph.right,
              onTap: () {
                showAboutDialog(
                  context: context,
                  applicationVersion: version == null
                      ? null
                      : 'Version $version',
                );
              },
            ),
          ],
        ),
        ...previewSettingsRows(context, ref),
        DialCard(
          top: DialSpace.xl,
          children: <Widget>[
            CardRow(
              label: 'Sign out',
              danger: true,
              enabled: !_signingOut,
              trailing: _signingOut
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _signOut,
            ),
          ],
        ),
        const CardFoot(
          'Your journal is private to your account. A household shares only '
          'its kitchen, meal plan and children, and what each of you chooses '
          'to share.',
        ),
      ],
    );
  }
}

/// Settings' one-line note on sealing existing entries, or null when there is
/// nothing to say.
String? migrationNote(MigrationStatus status) => switch (status.phase) {
  MigrationPhase.idle => null,
  MigrationPhase.waiting => 'Sealing waits for a connection',
  MigrationPhase.sealing =>
    status.sealed == 0 ? 'Sealing habits' : 'Sealing habits: ${status.sealed}',
  MigrationPhase.failed => 'Sealing will try again',
  MigrationPhase.done =>
    status.sealed == 0 ? null : 'Habits sealed: ${status.sealed}',
};
