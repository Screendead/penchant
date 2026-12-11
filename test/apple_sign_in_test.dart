import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/account_copy.dart';
import 'package:tracker/account_settings.dart';
import 'package:tracker/authenticate.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/user_provider.dart';

import 'fake_account.dart';
import 'fake_writes.dart';
import 'fakes.dart';

// Sign in with Apple must never cost anyone their uid: an email account adds
// Apple to itself, and an Apple ID that already has an account is refused with
// words saying what to do, never merged.

Future<void> _pump(
  WidgetTester tester,
  FakeAccount account,
  Widget home, {
  User? user,
}) async {
  final User signedIn = user ?? FakeUser(ownerID);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountProvider.overrideWithValue(account),
        exportShareProvider.overrideWithValue(FakeExportShare()),
        userProvider.overrideWith((ref) => Stream.value(signedIn)),
        userProfileProvider.overrideWith((ref) => Stream.value(signedIn)),
      ],
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

FakeAccount _refusing(String code) =>
    FakeAccount()
      ..respond = (_) async => throw FirebaseAuthException(code: code);

void main() {
  group('the sign-in screen', () {
    testWidgets('puts Apple first, above the email forms and the guest start', (
      tester,
    ) async {
      await _pump(tester, FakeAccount(), const Authenticate());
      final double apple = tester
          .getTopLeft(find.byKey(Authenticate.appleStart))
          .dy;
      for (final Finder after in <Finder>[
        find.byKey(Authenticate.signInTab),
        find.widgetWithText(TextFormField, 'Email'),
        find.byKey(Authenticate.guestStart),
      ]) {
        expect(tester.getTopLeft(after).dy, greaterThan(apple));
      }
    });

    testWidgets('Continue with Apple signs in with Apple', (tester) async {
      final FakeAccount account = FakeAccount();
      await _pump(tester, account, const Authenticate());
      await _tap(tester, find.byKey(Authenticate.appleStart));
      expect(account.ops, <String>['signInWithApple']);
    });

    testWidgets('an Apple ID whose email has an account points to signing in '
        'with that email and adding Apple', (tester) async {
      await _pump(
        tester,
        _refusing('account-exists-with-different-credential'),
        const Authenticate(),
      );
      await _tap(tester, find.byKey(Authenticate.appleStart));
      expect(
        find.text(
          AccountCopy.appleSignInFailed(AccountCopy.appleEmailHasAccount),
        ),
        findsOneWidget,
      );
    });

    testWidgets('closing Apple\'s sheet says nothing', (tester) async {
      await _pump(tester, _refusing('canceled'), const Authenticate());
      await _tap(tester, find.byKey(Authenticate.appleStart));
      expect(find.textContaining('Apple.'), findsNothing);
      expect(find.textContaining("Couldn't"), findsNothing);
    });
  });

  group('adding Apple to an email account', () {
    testWidgets('links Apple to the signed-in account', (tester) async {
      final FakeAccount account = FakeAccount();
      await _pump(tester, account, const AccountSettings());
      expect(find.text(AccountCopy.appleRowOff), findsOneWidget);
      await _tap(tester, find.text(AccountCopy.appleAdd));
      expect(account.ops, <String>['linkApple']);
      expect(find.text(AccountCopy.appleLinked), findsOneWidget);
    });

    for (final (String code, String words) in <(String, String)>[
      ('credential-already-in-use', AccountCopy.appleTaken),
      ('email-already-in-use', AccountCopy.appleEmailTaken),
      ('provider-already-linked', AccountCopy.appleAlreadyOn),
    ]) {
      testWidgets('$code says so in plain words', (tester) async {
        await _pump(tester, _refusing(code), const AccountSettings());
        await _tap(tester, find.text(AccountCopy.appleAdd));
        expect(find.text(words), findsOneWidget);
      });
    }

    testWidgets('closing Apple\'s sheet says nothing', (tester) async {
      await _pump(tester, _refusing('canceled'), const AccountSettings());
      await _tap(tester, find.text(AccountCopy.appleAdd));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('an account with Apple shows it on and offers no Add', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeAccount()..hasApple = true,
        const AccountSettings(),
        user: FakeUser(
          ownerID,
          emailVerified: true,
          providers: const <String>['password', 'apple.com'],
        ),
      );
      expect(find.text(AccountCopy.appleRowOn), findsOneWidget);
      expect(find.text(AccountCopy.appleAdd), findsNothing);
    });
  });

  group('a guest saving the journal', () {
    testWidgets('can save it to Apple, and an Apple ID with an account says '
        'the journal would be left behind', (tester) async {
      final User guest = FakeUser(ownerID, email: null, isAnonymous: true);
      final FakeAccount account = _refusing('credential-already-in-use')
        ..isGuest = true;
      await _pump(tester, account, const AccountSettings(), user: guest);
      await _tap(tester, find.byKey(AccountSettings.appleSave));
      expect(account.ops, <String>['linkApple']);
      expect(find.text(AccountCopy.guestAppleTaken), findsOneWidget);
    });
  });

  group('deleting an account with Apple', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    Future<FakeAccount> startDeletion(
      WidgetTester tester, {
      Future<void> Function(Write call)? respond,
    }) async {
      final FakeAccount account = FakeAccount()
        ..hasApple = true
        ..respond = respond;
      await _pump(
        tester,
        account,
        const AccountSettings(),
        user: FakeUser(ownerID, providers: const <String>['apple.com']),
      );
      await _tap(tester, find.text(AccountCopy.deleteTitle));
      await _tap(tester, find.text(AccountCopy.deleteConfirmContinue));
      return account;
    }

    // Apple's sheet, inside deleteAccount, confirms it is them and gives the
    // code that revokes the token.
    testWidgets('asks no password', (tester) async {
      final FakeAccount account = await startDeletion(tester);
      expect(find.text(AccountCopy.passwordPromptTitle), findsNothing);
      expect(account.calls, <Write>[
        const Write('deleteAccount', '', {'password': null}),
      ]);
    });

    testWidgets('closing Apple\'s sheet keeps the account and says nothing', (
      tester,
    ) async {
      await startDeletion(
        tester,
        respond: (_) async => throw FirebaseAuthException(code: 'canceled'),
      );
      expect(find.byType(AccountSettings), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}
