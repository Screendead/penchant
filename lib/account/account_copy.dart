// What Account Settings, sign-in and sign-out say about the account and its
// data. Jack approves the deletion copy before release.
abstract final class AccountCopy {
  static const String dataSection = 'Your data';

  static const String profileLoadFailed =
      'Could not load your account. Try again.';

  static const String exportTitle = 'Export my data';
  static const String exportSubtitle =
      'A spreadsheet of every entry and a full copy of your account, '
      'through the share sheet.';
  static const String exportFormats = 'CSV, JSON';
  static const String exportSubject = 'Penchant data export';
  static String exportFailed(String reason) =>
      "Couldn't export your data. $reason";

  static const String deleteTitle = 'Delete account';
  static const String deleteSubtitle =
      'Permanently remove your account and everything you have logged.';

  static const String deleteConfirmTitle = 'Delete your account?';
  static const String deleteConfirmBody =
      'This permanently deletes your account and everything in it: every habit '
      'and every entry you have logged, from our servers and from this '
      'device.\n\n'
      'It cannot be undone, and we cannot recover anything afterwards. If you '
      'want a copy, export your data first.';
  static const String deleteConfirmExportFirst = 'Export first';
  static const String deleteConfirmContinue = 'Continue';

  static const String passwordPromptTitle = 'Confirm it is you';
  static String deletePasswordPrompt(String email) =>
      'Enter the password for $email to delete the account.';
  static String emailChangePasswordPrompt(String email) =>
      'Enter the password for $email to change its email address.';
  static const String deleteConfirmAction = 'Delete account';

  static const String deleting = 'Deleting your account…';
  static const String deleted = 'Your account and all of its data are deleted.';
  static String deleteFailed(String reason) =>
      'Your account is not deleted. $reason Nothing was removed.';
  static String deleteIncomplete(String reason) =>
      'Your account is not deleted. $reason Some entries may already be gone; '
      'try again to finish.';

  static const String continueWithApple = 'Continue with Apple';
  static const String orUseEmail = 'or use email';
  static const String appleHint =
      'Already use email? Sign in with it below, then add Apple in Account '
      'Settings.';
  static const String appleEmailHasAccount =
      'The email on this Apple ID already has a Penchant account. Sign in with '
      'that email and password, then add Apple in Account Settings.';
  static String appleSignInFailed(String reason) =>
      "Couldn't sign in with Apple. $reason";

  static const String appleRow = 'Sign in with Apple';
  static const String appleRowOff =
      'Add your Apple ID to sign in to this journal with it.';
  static const String appleRowOn =
      'On. Your Apple ID signs in to this journal.';
  static const String appleAdd = 'Add';
  static const String appleLinked =
      'Sign in with Apple is on. Use it to sign in to this journal from now '
      'on.';
  static const String appleTaken =
      "That Apple ID already has its own Penchant account, so it can't join "
      'this one. Nothing was changed. If that account holds nothing you need, '
      'sign in to it with Apple, delete it in Account Settings, then sign back '
      'in here with your email and add Apple again.';
  static const String appleEmailTaken =
      "The email on that Apple ID belongs to another Penchant account, so it "
      "can't join this one. Nothing was changed.";
  static const String appleAlreadyOn =
      'This journal already signs in with an Apple ID.';
  static String appleLinkFailed(String reason) => 'Apple not added. $reason';
  static const String emailFromApple = 'Your Apple ID manages this address.';

  static const String startAsGuest = 'Start without an account';
  static String startAsGuestFailed(String reason) =>
      "Couldn't start without an account. $reason";

  static const String guest = 'Guest';
  static const String guestTitle = 'Save your journal';
  static const String guestBody =
      'You are using Penchant without an account. Continue with Apple, or add '
      'an email and password, to keep your journal if you sign out, lose this '
      'device or reinstall.';
  static const String guestSavedToApple =
      'Your journal is saved to your Apple ID.';
  static const String guestAppleTaken =
      'That Apple ID already has an account. Signing in to it would leave this '
      'journal behind, so save it another way.';
  static const String linkAction = 'Add email and password';
  static String linked(String email) =>
      'Your journal is saved to $email. We sent a link to verify it.';
  static const String linkEmailTaken =
      'That email already has an account. Signing in to it would leave this '
      'journal behind, so choose another email.';
  static String linkFailed(String reason) => 'Not saved. $reason';

  static String guestExpiry(int daysLeft) => switch (daysLeft) {
    <= 0 =>
      'Your guest journal can be erased at any moment. Save it to an email '
          'to keep it.',
    1 =>
      'Your guest journal will be erased in 1 day. Save it to an email to '
          'keep it.',
    _ =>
      'Your guest journal will be erased in $daysLeft days. Save it to an '
          'email to keep it.',
  };
  static const String guestExpiryTitle = 'Save your journal';
  static const String guestExpiryAction = 'Save it to an email';
  static const String guestExpiryLater = 'Not now';

  static const String guestDeleteConfirmBody =
      'This permanently deletes your guest journal: every habit and every '
      'entry you have logged, from our servers and from this device.\n\n'
      'It cannot be undone, and we cannot recover anything afterwards. If you '
      'want a copy, export your data first.';

  static const String guestSignOutTitle = 'Erase your guest journal?';
  static const String guestSignOutBody =
      'You have no email or password, so nothing can sign you back in to this '
      'journal. Signing out erases every habit and entry in it, from our '
      'servers and from this device, and needs a connection. It cannot be '
      'undone. Add an email and password in Account Settings to keep it.';
  static const String guestSignOutAction = 'Erase and sign out';
  static const String guestErased = 'Your guest journal is erased.';
  static String guestSignOutFailed(String reason) =>
      'You are still signed in. $reason Nothing was erased.';
  static String guestSignOutIncomplete(String reason) =>
      'You are still signed in. $reason Some entries may already be erased; '
      'sign out again to finish.';

  static const String cancel = 'Cancel';
  static const String password = 'Password';

  static const String forgotPassword = 'Forgot password?';
  static const String resetTitle = 'Reset your password';
  static const String resetBody =
      'We will email you a link to choose a new password.';
  static const String resetSend = 'Send link';
  static String resetSent(String email) =>
      'If an account exists for $email, a link to reset its password is on '
      'its way.';

  static const String verified = 'Email verified';
  static const String notVerified = 'Email not verified';
  static const String resendVerification = 'Resend link';
  static String verificationSent(String email) =>
      'We sent a verification link to $email.';

  static String emailChangeSent(String email) =>
      'Follow the link we sent to $email to finish changing your address.';

  static const String signOutUnsyncedTitle = 'Entries not synced';
  static const String signOutUnsyncedBody =
      'Some entries on this device have not reached the server yet. Signing '
      'out now deletes them. Connect to the internet and wait a moment to keep '
      'them.';
  static const String signOutAnyway = 'Sign out anyway';
  static String signOutFailed(String reason) => "Couldn't sign out. $reason";
}
