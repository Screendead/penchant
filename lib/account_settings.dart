import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/backup/backup_page.dart';
import 'package:tracker/crypto/e2ee_enabled.dart';
import 'package:tracker/journal_key/recovery_key_screens.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/account/account_copy.dart';
import 'package:tracker/account/auth_errors.dart';
import 'package:tracker/account/email.dart';
import 'package:tracker/account/export_action.dart';
import 'package:tracker/account/password_prompt.dart';
import 'package:tracker/data/free_text_triggers.dart';
import 'package:tracker/design/apple_button.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/auth_parts.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/settings_card.dart';

class AccountSettings extends ConsumerWidget {
  const AccountSettings({super.key});

  static const String route = '/settings/account';
  static const Key appleRow = Key('account-apple');
  static const Key appleSave = Key('account-apple-save');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<User?> userValue = ref.watch(userProfileProvider);
    final User? user = userValue.value;
    return CardPage(
      title: 'Account Settings',
      children: <Widget>[
        switch ((user, userValue.error)) {
          (final User user, _) => _AccountSettingsBody(
            key: ValueKey<String>(user.uid),
            user: user,
          ),
          (null, final Object _) => ErrorView(
            message: AccountCopy.profileLoadFailed,
            onRetry: () => ref.invalidate(userProfileProvider, asReload: true),
          ),
          (null, null) => const Padding(
            padding: EdgeInsets.only(top: DialSpace.xxxl),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ],
    );
  }
}

class _AccountSettingsBody extends ConsumerStatefulWidget {
  const _AccountSettingsBody({super.key, required this.user});

  final User user;

  @override
  ConsumerState<_AccountSettingsBody> createState() =>
      _AccountSettingsBodyState();
}

class _AccountSettingsBodyState extends ConsumerState<_AccountSettingsBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final GlobalKey _exportTile = GlobalKey();
  late final TextEditingController _displayName = TextEditingController(
    text: widget.user.displayName,
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.user.email,
  );
  late final TextEditingController _photoURL = TextEditingController(
    text: widget.user.photoURL,
  );
  final TextEditingController _linkEmail = TextEditingController();
  final TextEditingController _linkPassword = TextEditingController();
  final TextEditingController _linkConfirmation = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  String? _busy;

  // A verification link is usually opened outside the app, so the address's
  // status is fetched on opening and again on returning to the app.
  @override
  void initState() {
    super.initState();
    _account.reloadUser();
    _lifecycle = AppLifecycleListener(onResume: _account.reloadUser);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _displayName.dispose();
    _email.dispose();
    _photoURL.dispose();
    _linkEmail.dispose();
    _linkPassword.dispose();
    _linkConfirmation.dispose();
    super.dispose();
  }

  Account get _account => ref.read(accountProvider);

  String? _blankToNull(String text) => text.trim().isEmpty ? null : text.trim();

  void _show(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  // Runs [action] with the screen locked behind [label], so a second tap
  // cannot start a second copy of it.
  Future<void> _run(String label, Future<void> Function() action) async {
    if (_busy != null) {
      return;
    }
    setState(() => _busy = label);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busy = null);
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final User user = widget.user;
    final String? displayName = _blankToNull(_displayName.text);
    final String? photoURL = _blankToNull(_photoURL.text);
    final String email = _email.text.trim();
    // An account without a password cannot change its address here; its
    // field is read-only and may hold no address at all.
    final bool emailChanged =
        signsInWithPassword(user) && email != (user.email ?? '');

    String? password;
    if (emailChanged) {
      password = await promptForPassword(
        context,
        message: AccountCopy.emailChangePasswordPrompt(user.email ?? ''),
        action: 'Change email',
      );
      if (password == null) {
        return;
      }
    }

    await _run('Saving…', () async {
      final List<String> done = <String>[];
      try {
        if (displayName != _blankToNull(user.displayName ?? '')) {
          await _account.updateDisplayName(displayName);
          done.add('Display name saved.');
        }
        if (photoURL != user.photoURL) {
          await _account.updatePhotoURL(photoURL);
          done.add('Photo URL saved.');
        }
        if (emailChanged) {
          await _account.changeEmail(email, password: password!);
          // user.email changes only once the link is followed; until then a
          // field still holding the new address would re-send on every save.
          _email.text = user.email ?? '';
          done.add(AccountCopy.emailChangeSent(email));
        }
        _show(done.isEmpty ? 'Nothing to save.' : done.join(' '));
      } catch (e, stack) {
        reportError(e, stack, context: 'while saving the profile');
        _show(<String>[...done, 'Not saved: ${authErrorMessage(e)}'].join(' '));
      }
    });
  }

  Future<void> _resendVerification() => _run('Sending…', () async {
    try {
      await _account.sendEmailVerification();
      _show(AccountCopy.verificationSent(widget.user.email ?? ''));
    } catch (e, stack) {
      reportError(e, stack, context: 'while sending a verification email');
      _show(authErrorMessage(e));
    }
  });

  bool get _linkReady =>
      emailError(_linkEmail.text.trim()) == null &&
      PasswordRules.check(
        _linkPassword.text,
        _linkConfirmation.text,
      ).values.every((bool met) => met);

  Future<void> _link() => _run('Saving…', () async {
    final String email = _linkEmail.text.trim();
    try {
      await _account.linkEmail(email: email, password: _linkPassword.text);
      _email.text = email;
      _linkPassword.clear();
      _linkConfirmation.clear();
      _show(AccountCopy.linked(email));
    } on FirebaseAuthException catch (e, stack) {
      reportError(e, stack, context: 'while adding an email to a guest');
      _show(switch (e.code) {
        'email-already-in-use' ||
        'credential-already-in-use' => AccountCopy.linkEmailTaken,
        _ => AccountCopy.linkFailed(authErrorMessage(e)),
      });
    } catch (e, stack) {
      reportError(e, stack, context: 'while adding an email to a guest');
      _show(AccountCopy.linkFailed(authErrorMessage(e)));
    }
  });

  // Linking keeps the uid, so the journal and its key stay this account's. An
  // Apple ID with an account of its own is refused, never merged.
  Future<void> _linkApple() => _run('Saving…', () async {
    final bool guest = _account.isGuest;
    try {
      await _account.linkApple();
      _show(guest ? AccountCopy.guestSavedToApple : AccountCopy.appleLinked);
    } catch (e, stack) {
      if (isAppleCancel(e)) {
        return;
      }
      reportError(e, stack, context: 'while adding Sign in with Apple');
      _show(switch (e) {
        FirebaseAuthException(code: 'credential-already-in-use') =>
          guest ? AccountCopy.guestAppleTaken : AccountCopy.appleTaken,
        FirebaseAuthException(code: 'email-already-in-use') =>
          guest ? AccountCopy.guestAppleTaken : AccountCopy.appleEmailTaken,
        FirebaseAuthException(code: 'provider-already-linked') =>
          AccountCopy.appleAlreadyOn,
        _ => AccountCopy.appleLinkFailed(authErrorMessage(e)),
      });
    }
  });

  Future<void> _export() {
    final Rect? origin = exportOrigin(_exportTile);
    return _run('Preparing your export…', () async {
      final String? failure = await shareAccountExport(ref, origin: origin);
      if (failure != null) {
        _show(failure);
      }
    });
  }

  Future<void> _delete() async {
    // Live: right after linking, the snapshot can still read anonymous.
    final bool guest = _account.isGuest;
    // Apple's own sheet confirms it is them, inside deleteAccount.
    final bool apple = _account.hasApple;
    final _DeleteChoice? choice = await showDialog<_DeleteChoice>(
      context: context,
      builder: (BuildContext context) => _DeleteConfirmation(guest: guest),
    );
    if (!mounted) {
      return;
    }
    if (choice == _DeleteChoice.exportFirst) {
      await _export();
      return;
    }
    if (choice != _DeleteChoice.proceed) {
      return;
    }
    final String? password = guest || apple
        ? null
        : await promptForPassword(
            context,
            message: AccountCopy.deletePasswordPrompt(widget.user.email ?? ''),
            action: AccountCopy.deleteConfirmAction,
          );
    if ((!guest && !apple && password == null) || !mounted) {
      return;
    }
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final FreeTextTriggers freeText = ref.read(freeTextTriggersProvider);
    final String uid = widget.user.uid;
    await _run(AccountCopy.deleting, () async {
      try {
        await _account.deleteAccount(password: password);
        freeText.forget(uid).catchError((Object e, StackTrace stack) {
          reportError(e, stack, context: 'while forgetting free-text triggers');
        });
      } on DeletionIncompleteException catch (e, stack) {
        reportError(e.cause, stack, context: 'while deleting the account');
        _show(AccountCopy.deleteIncomplete(authErrorMessage(e.cause)));
        return;
      } catch (e, stack) {
        if (isAppleCancel(e)) {
          return;
        }
        reportError(e, stack, context: 'while deleting the account');
        _show(AccountCopy.deleteFailed(authErrorMessage(e)));
        return;
      }
      navigator.popUntil((Route<dynamic> route) => route.isFirst);
      messenger.showSnackBar(
        const SnackBar(content: Text(AccountCopy.deleted)),
      );
    });
  }

  List<Widget> _profile() {
    final bool apple = signsInWithApple(widget.user);
    final bool password = signsInWithPassword(widget.user);
    return <Widget>[
      const CardSectionLabel('Profile'),
      Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextFormField(
              controller: _displayName,
              decoration: const InputDecoration(labelText: 'Display Name'),
            ),
            const SizedBox(height: DialSpace.m),
            // Changing the address asks for a password, which an account
            // that signs in only with Apple does not have.
            TextFormField(
              controller: _email,
              readOnly: !password,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Email',
                helperText: password ? null : AccountCopy.emailFromApple,
              ),
              validator: (String? value) =>
                  password ? emailError(value?.trim()) : null,
            ),
            const SizedBox(height: DialSpace.m),
            TextFormField(
              controller: _photoURL,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Photo URL'),
            ),
            const SizedBox(height: DialSpace.m),
            ElevatedButton(
              onPressed: _saveProfile,
              child: const Text('Update Profile'),
            ),
          ],
        ),
      ),
      DialCard(
        top: DialSpace.xl,
        children: <Widget>[
          if (password)
            CardRow(
              label: widget.user.emailVerified
                  ? AccountCopy.verified
                  : AccountCopy.notVerified,
              trailing: widget.user.emailVerified
                  ? null
                  : TextButton(
                      onPressed: _resendVerification,
                      child: const Text(AccountCopy.resendVerification),
                    ),
            ),
          CardRow(
            key: AccountSettings.appleRow,
            label: AccountCopy.appleRow,
            subtitle: apple ? AccountCopy.appleRowOn : AccountCopy.appleRowOff,
            onTap: apple ? null : _linkApple,
            trailing: apple
                ? null
                : TextButton(
                    onPressed: _linkApple,
                    child: const Text(AccountCopy.appleAdd),
                  ),
          ),
        ],
      ),
    ];
  }

  // A guest has no address to show or verify; this replaces the profile.
  List<Widget> _saveJournal() => <Widget>[
    const CardSectionLabel(AccountCopy.guestTitle),
    Text(AccountCopy.guestBody, style: CardStyles.foot(context)),
    const SizedBox(height: DialSpace.m),
    AppleSignInButton(
      key: AccountSettings.appleSave,
      label: AccountCopy.continueWithApple,
      onPressed: _linkApple,
    ),
    const AuthOrDivider(AccountCopy.orUseEmail),
    TextFormField(
      controller: _linkEmail,
      keyboardType: TextInputType.emailAddress,
      autocorrect: false,
      autofillHints: const <String>[AutofillHints.email],
      decoration: const InputDecoration(labelText: 'Email'),
      onChanged: (_) => setState(() {}),
    ),
    const SizedBox(height: DialSpace.m),
    TextFormField(
      controller: _linkPassword,
      obscureText: true,
      autofillHints: const <String>[AutofillHints.newPassword],
      decoration: const InputDecoration(labelText: 'Password'),
      onChanged: (_) => setState(() {}),
    ),
    const SizedBox(height: DialSpace.m),
    TextFormField(
      controller: _linkConfirmation,
      obscureText: true,
      autofillHints: const <String>[AutofillHints.newPassword],
      decoration: const InputDecoration(labelText: 'Confirm password'),
      onChanged: (_) => setState(() {}),
    ),
    PasswordChecklist(
      checks: PasswordRules.check(_linkPassword.text, _linkConfirmation.text),
    ),
    const SizedBox(height: DialSpace.m),
    ElevatedButton(
      onPressed: _linkReady ? _link : null,
      child: const Text(AccountCopy.linkAction),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final String? busy = _busy;
    if (busy != null) {
      return Padding(
        padding: const EdgeInsets.only(top: DialSpace.xxxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(busy),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.user.isAnonymous) ..._saveJournal() else ..._profile(),
        const CardSectionLabel(AccountCopy.dataSection),
        DialCard(
          top: 0,
          children: <Widget>[
            if (ref.watch(e2eeEnabledProvider))
              CardRow(
                label: RecoveryKeyCopy.settingsRow,
                subtitle: RecoveryKeyCopy.settingsSubtitle,
                glyph: DialGlyph.right,
                onTap: () =>
                    Navigator.of(context).pushNamed(RecoveryKeyPage.route),
              ),
            if (ref.watch(e2eeEnabledProvider))
              CardRow(
                label: BackupCopy.settingsRow,
                subtitle: BackupCopy.settingsSubtitle,
                glyph: DialGlyph.right,
                onTap: () => Navigator.of(context).pushNamed(BackupPage.route),
              ),
            CardRow(
              key: _exportTile,
              label: AccountCopy.exportTitle,
              subtitle: AccountCopy.exportSubtitle,
              glyph: DialGlyph.share,
              onTap: _export,
            ),
            CardRow(
              label: AccountCopy.deleteTitle,
              subtitle: AccountCopy.deleteSubtitle,
              danger: true,
              onTap: _delete,
            ),
          ],
        ),
      ],
    );
  }
}

enum _DeleteChoice { exportFirst, proceed }

class _DeleteConfirmation extends StatelessWidget {
  const _DeleteConfirmation({required this.guest});

  final bool guest;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(AccountCopy.deleteConfirmTitle),
      content: Text(
        guest
            ? AccountCopy.guestDeleteConfirmBody
            : AccountCopy.deleteConfirmBody,
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AccountCopy.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_DeleteChoice.exportFirst),
          child: const Text(AccountCopy.deleteConfirmExportFirst),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(_DeleteChoice.proceed),
          child: const Text(AccountCopy.deleteConfirmContinue),
        ),
      ],
    );
  }
}
