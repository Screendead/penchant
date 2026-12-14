import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/train/model.dart' show HouseholdShare;

/// The words of Settings > Household and the pairing pages.
class HouseholdCopy {
  static const String settingsLabel = 'Household';
  static const String settingsOff = 'Off';
  static const String settingsOn = 'Sharing a kitchen';
  static const String settingsLocked = 'Needs pairing again';

  static const String pageTitle = 'Household';
  static const String intro =
      'Share a kitchen with someone you live with. Your coaches plan meals '
      'for you both. Your journal, habits, weight and training stay yours.';
  static const String start = 'Start a household';
  static const String join = 'Join a household';
  static const String needsKey =
      'This device needs your journal key first: the household key is kept '
      'locked under it.';
  static const String twoOnly =
      'A household is two people, each on their own phone and account. '
      'Pairing happens in person: one phone shows a code, the other scans it.';
  static const String loadFailed = "Couldn't load your household. Try again.";
  static const String tryAgain = 'Try again';

  static const String membersLabel = 'Members';
  static const String you = 'You';
  static const String otherMember = 'The other member';
  static const String waitingForSecond = 'Nobody has joined yet';
  static const String showCode = 'Show a code';
  static const String shareLabel = 'What you share';
  static const String pairAgain = 'Pair a device again';
  static const String pairAgainBody =
      'For a phone where you started a new journal: it scans a code from '
      'here.';
  static const String leave = 'Leave household';
  static const String moving = 'Moving the household to a fresh key…';
  static const String moveFailed =
      "Couldn't finish moving the household to a fresh key. It tries again "
      'when you next open the app or this page.';
  static const String kitchenShared =
      'The kitchen and the meal plan belong to the household: both of you '
      'see and change them. Changes need a connection.';

  static String lockedWhy(String why) => switch (why) {
    'no_key' => needsKey,
    'wrap_wont_open' =>
      'This device has a new journal key, so it cannot open the household '
          'key. Pair it again from the other phone in the household.',
    'key_mismatch' =>
      "The household key on this device doesn't match the household's. Pair "
          'it again from the other phone in the household.',
    _ =>
      'This device has not finished pairing. Pair it again from the other '
          'phone in the household.',
  };
  static const String pairThisAgain = 'Pair this device again';

  // Bring your kitchen in?
  static const String bringTitle = 'Bring your kitchen in?';
  static String bringBody(int mine) =>
      'You have ${_items(mine)} in your kitchen. Bring them into the '
      'household, or start it empty and keep yours as it is.';
  static String bringMerge(int household, int mine, int already) =>
      '${_items(household)} in the household, $mine here, $already already '
      'there. Items already there keep the household’s amount.';
  static const String bringThem = 'Bring them';
  static const String startEmpty = 'Start empty';
  static const String bringing = 'Bringing your kitchen in…';
  static const String bringFailed =
      "Couldn't bring your kitchen in. Your own kitchen is as it was.";
  static String brought(int n) => 'Brought in ${_items(n)}.';

  // Showing a code.
  static const String inviteTitle = 'Show this to them';
  static const String repairTitle = 'Pair a device again';
  static const String inviteHeading =
      'On their phone: Settings > Household > Join a household, then scan '
      'this.';
  static const String repairHeading =
      'On the other device: Settings > Household > Pair this device again, '
      'then scan this.';
  static String expiresIn(Duration left) {
    final int s = left.inSeconds.clamp(0, 24 * 3600);
    final String mm = (s ~/ 60).toString().padLeft(2, '0');
    final String ss = (s % 60).toString().padLeft(2, '0');
    return 'Works for $mm:$ss';
  }

  static const String sendInstead = 'Send code instead';
  static const String sentNote =
      'Sent a code that works for 24 hours. Send it only in a private, '
      'end-to-end encrypted message: anyone with it can join once.';
  static String shareText(String code) =>
      'Join my household in Penchant: Settings > Household > Join a '
      'household > Type the code instead.\n\n$code\n\nIt works once, for 24 '
      'hours.';
  static const String shareSubject = 'Penchant household code';
  static const String waiting = 'Waiting for them to scan.';
  static const String waitingSent = 'Waiting for them to type it in.';
  static const String expired = 'This code has expired.';
  static const String newCode = 'Show a new code';
  static const String codeFailed = "Couldn't make a code. Try again.";
  static const String joined = 'Joined.';
  static const String next = 'Next';
  static const String done = 'Done';
  static const String qrLabel = 'Household code as a QR code';

  // Joining.
  static const String joinTitle = 'Join a household';
  static const String scan = 'Scan their code';
  static const String typeInstead = 'Type the code instead';
  static const String typeHeading = 'Type the code from their phone';
  static const String typeBody =
      'Settings > Household on their phone shows it under the QR code, or '
      'they can send it to you.';
  static const String codeLabel = 'Household code';
  static const String continueLabel = 'Continue';
  static const String cameraDenied =
      'Penchant is not allowed to use the camera. Allow it in Settings > '
      'Privacy > Camera, or type the code instead.';
  static const String noCamera = 'This device has no camera to scan with.';
  static const String scanFailed = "Couldn't read that as a household code.";

  static String badCharacter(String c, int inGroup, int group) =>
      '"$c" (character $inGroup of group $group) is not used in household '
      'codes.';
  static String wrongLength(int length) =>
      'A household code has ${RecoveryKey.characters} characters; this has '
      '$length.';
  static String typoAt(int inGroup, int group) =>
      'Character $inGroup of group $group looks wrong. The rest checks out.';
  static const String typo =
      'This is not a valid household code. Check it against their phone.';

  static const String confirmTitle = 'Join this household?';
  static const String confirmBody =
      'You and the other member share one kitchen and meal plan, and your '
      'coaches plan for you both. Your journal, habits, weight and training '
      'stay yours.';
  static const String repairConfirmTitle = 'Pair this device again?';
  static const String repairConfirmBody =
      'This device takes the household key again under your new journal '
      'key. Nothing in the household changes.';
  static const String joinAction = 'Join';
  static const String pairAction = 'Pair';
  static const String cancel = 'Cancel';
  static const String repaired = 'Paired again.';
  static const String anotherCode = 'Use another code';
  static const String notAdded =
      'They were not added: their phone could not confirm the household. '
      'Show them this new code.';

  static String refused(String code) => switch (code) {
    'invite_gone' =>
      'That code has been used or cancelled. Ask them to show a new one.',
    'invite_expired' => 'That code has expired. Ask them to show a new one.',
    'wrong_code' =>
      "That code doesn't open the household. Check it against their phone.",
    'refused' =>
      'The household refused the join: the code was used in the meantime, '
          'or the household already has two members.',
    'already_in_household' =>
      'You are already in a household. Leave it before joining another.',
    'key_mismatch' =>
      'That household’s key did not check out, so you were not added. Ask '
          'them to show a new code.',
    _ => "Couldn't reach the server. Check the connection and try again.",
  };

  // What you share.
  static const String shareTitle = 'What you share';
  static const String shareIntro =
      'Each part you leave on goes to the other member’s phone, sealed so '
      'only your two phones can read it, and from there to their coach '
      '(Claude) whenever they talk to it. Their coach uses it to plan meals '
      'for you both. Turn a part off and it leaves on the next update.';
  static const String nameLabel = 'Your name';
  static const String nameHint = 'First name or nickname';
  static const String nameFoot =
      'The other member sees this name, and their coach plans your portions '
      'under it.';
  static String shareSwitch(HouseholdShare part) => switch (part) {
    HouseholdShare.diet => 'My diet and allergies',
    HouseholdShare.targets => 'My nutrition targets',
    HouseholdShare.cooking => 'My cooking',
  };
  static String shareWords(HouseholdShare part) => switch (part) {
    HouseholdShare.diet =>
      'How you eat, what you avoid, your allergies and dislikes, and how '
          'many meals a day.',
    HouseholdShare.targets =>
      'Your daily calories and protein, and the other targets your coach '
          'set. These hint at your weight and goals.',
    HouseholdShare.cooking =>
      'How well you cook, how long you’ll spend on a weeknight and at the '
          'weekend, and what you’re willing to make.',
  };
  static const String shareAlways =
      'The kitchen and the meal plan are the household’s and always shared '
      'between you; they go to a coach only on that person’s turn. Nothing '
      'else of yours goes: not your journal, habits, weight, body or health '
      'answers, training or photos.';
  static const String shareNoProfile =
      'Set up Training first: your diet, targets and cooking come from it. '
      'Until then nothing of yours is shared.';
  static const String shareSaveFailed = "Couldn't save. Try again.";
  static const String shareNotAgreed = 'Not agreed yet';
  static const String shareAgree = 'Share these';
  static const String shareAgreeNote =
      'Nothing of yours goes until you agree to these words.';

  // Leaving.
  static const String leaveTitle = 'Leave the household?';
  static const String leaveBody =
      'The other member keeps the household; it moves to a fresh key so '
      'nothing written from now on opens for you. Your coach stops planning '
      'for two.';
  static const String keepCopy = 'Keep a copy of the kitchen and plan';
  static const String leaving = 'Leaving…';
  static const String copyFailed =
      "Couldn't copy the kitchen and plan, so you're still in the household. "
      'Try again with a connection, or leave without a copy.';
  static const String leaveFailed = "Couldn't leave. Try again.";
  static const String left = 'You left the household.';

  static String _items(int n) => n == 1 ? '1 item' : '$n items';
}
