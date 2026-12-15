/// The drawing for an exercise this build has no entry for, read from its id and name: a step stored by a newer
/// build, one whose variant was retired, or one written before steps carried ids. Rules run most specific first, so a
/// leg swing is not a kettlebell swing and a band walk is not a walk; the kit named in the words picks the variant
/// that draws it (a dumbbell goblet squat, a kettlebell swing). Null when nothing matches.
String? figureForExercise(String words) {
  final String w =
      ' ${words.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim()} ';
  final _Kit kit = _kitIn(w);
  for (final _Rule r in _rules) {
    if (r.pattern.hasMatch(w)) return r.figure(kit);
  }
  return null;
}

enum _Kit { none, db, kb, bb, machine }

_Kit _kitIn(String w) {
  if (RegExp(r' (kettlebells?|kb) ').hasMatch(w)) return _Kit.kb;
  if (RegExp(r' (dumbbells?|db) ').hasMatch(w)) return _Kit.db;
  if (RegExp(r' (barbells?|bb|ez bar|trap bar) ').hasMatch(w)) return _Kit.bb;
  return RegExp(r' (machine|cable|seated|lying) ').hasMatch(w)
      ? _Kit.machine
      : _Kit.none;
}

/// One rule: words that name a movement, and the drawing for it with each kit.
class _Rule {
  _Rule(String pattern, this.plain, {this.db, this.kb, this.bb, this.machine})
    : pattern = RegExp(' (?:$pattern)');

  final RegExp pattern;
  final String plain;
  final String? db, kb, bb, machine;

  String figure(_Kit kit) =>
      switch (kit) {
        _Kit.db => db,
        _Kit.kb => kb,
        _Kit.bb => bb,
        _Kit.machine => machine,
        _Kit.none => null,
      } ??
      plain;

  Iterable<String> get figures =>
      <String?>[plain, db, kb, bb, machine].whereType<String>();
}

/// Every drawing a rule can give, each one of `figureIds` (test/train_figure_match_test.dart).
Iterable<String> get figureMatchTargets =>
    _rules.expand((_Rule r) => r.figures);

final List<_Rule> _rules = <_Rule>[
  // Warm-up, mobility and stretches named for one move, before the lifts whose words they share.
  _Rule('breath', 'breathe'),
  _Rule('cat cow|cat camel', 'catCow'),
  _Rule('child', 'childsPose'),
  _Rule('down(ward)? dog|downward', 'downDog'),
  _Rule('hip flexor|couch stretch|lunge stretch', 'hipFlexorStretch'),
  _Rule('hamstring stretch|toe touch|forward fold', 'hamstringStretch'),
  _Rule('world', 'worldsGreatest'),
  _Rule('open book|thread the needle|thoracic', 'openBook'),
  _Rule('inchworm|walk ?outs? ', 'inchworm'),
  _Rule('leg swing', 'legSwings'),
  _Rule('arm (circle|swing)', 'armCircles'),
  _Rule('shoulder roll|shrug', 'shoulderRolls'),
  _Rule('hip (circle|rotation)', 'hipCircles'),
  _Rule('side bend', 'sideBend'),
  _Rule('(torso|trunk) (twist|rotation)', 'torsoTwist'),
  _Rule('ankle (bounce|hop)|pogo', 'ankleBounce'),
  // Cardio moves named by what they are, before the lifts and walks they could be read as.
  _Rule('jumping jack|star jump', 'jumpingJack'),
  _Rule('high knee', 'highKnees'),
  _Rule('mountain climb', 'mountainClimber'),
  _Rule('burpee', 'burpee'),
  _Rule('skip|jump ?rope|rope jump|double under', 'skipRope'),
  _Rule('swim|breaststroke|front crawl|backstroke|freestyle', 'swim'),
  _Rule('ellipt|cross ?trainer', 'elliptical'),
  _Rule('row(ing)? (machine|erg)|erg |rowing |rower', 'rowErg'),
  _Rule('bicycle crunch', 'bicycleCrunch'),
  // Core.
  _Rule('side plank', 'sidePlank'),
  _Rule('plank|bear (hold|crawl)', 'plank'),
  _Rule('hollow', 'hollowHold'),
  _Rule('dead ?bug', 'deadBug'),
  _Rule('bird ?dog', 'birdDog'),
  _Rule('superman|back extension|hyperextension', 'superman'),
  _Rule('russian|twist|wood ?chop', 'russianTwist'),
  _Rule(
    'side( lying)? leg (raise|lift)|side lying|abduction|fire hydrant',
    'sideLegRaise',
  ),
  _Rule('clam', 'clamshell'),
  _Rule('band(ed)? walk|monster walk|crab walk|lateral walk', 'bandWalk'),
  _Rule('crunch|sit ?ups? |v ?ups? |toes to bar', 'bicycleCrunch'),
  _Rule('leg raise', 'hollowHold'),
  // Legs: squats, lunges and steps.
  _Rule('wall (sit|squat)', 'wallSit'),
  _Rule(
    'bulgarian|rear foot|rfe |split squat',
    'splitSquatBodyweight',
    db: 'splitSquat',
    kb: 'splitSquat',
  ),
  _Rule('lunge', 'reverseLunge', db: 'reverseLungeDb', kb: 'reverseLungeDb'),
  _Rule('step ?ups? |box step', 'stepUp', db: 'stepUpDb', kb: 'stepUpDb'),
  _Rule('front squat', 'frontSquat'),
  _Rule('back squat|barbell squat|high bar|low bar', 'backSquat'),
  _Rule('goblet', 'gobletSquat', kb: 'gobletSquatKb'),
  _Rule(
    'heels? (up|raised|elevated)|cyclist',
    'heelsUpSquat',
    db: 'heelsUpSquatDb',
    kb: 'heelsUpSquatKb',
  ),
  _Rule('leg press|hack squat', 'legPress'),
  _Rule(
    'squat|thruster|(box|tuck|broad) jump',
    'squat',
    db: 'gobletSquat',
    kb: 'gobletSquatKb',
    bb: 'backSquat',
  ),
  // Hinges.
  _Rule('(single|one) leg(ged)? (rdl|deadlift|romanian)', 'oneLegDeadlift'),
  _Rule(
    'romanian|rdl |stiff leg|good ?morning',
    'romanianDeadlift',
    kb: 'romanianDeadliftKb',
    bb: 'romanianDeadliftBar',
  ),
  _Rule(
    'dead ?lift',
    'deadlift',
    db: 'romanianDeadlift',
    kb: 'romanianDeadliftKb',
  ),
  _Rule('swing|clean|snatch|high pull', 'swing', db: 'swingDb'),
  _Rule('hip thrust', 'hipThrust', db: 'hipThrustDb', bb: 'hipThrustBar'),
  _Rule('bridge', 'gluteBridge'),
  _Rule('calf|heel raise', 'calfRaise', db: 'calfRaiseDb'),
  _Rule('nordic|(leg|hamstring) curl', 'legCurl', machine: 'legCurlMachine'),
  _Rule('(leg|quad) extension', 'legExtension'),
  // Pushing.
  _Rule('pike', 'pikePushUp'),
  _Rule('knee(ling)? push', 'kneePushUp'),
  _Rule('(incline|wall|bench) push', 'inclinePushUp'),
  _Rule('(push|press) ?ups? |dips? ', 'pushUp'),
  _Rule('floor press', 'floorPress'),
  _Rule('incline (bench|press|chest)', 'inclinePress'),
  _Rule('bench press|chest (press|fly)|pec ', 'benchPress', db: 'floorPress'),
  _Rule('band(ed)? (press|chest)|pallof', 'bandPress'),
  _Rule(
    '(overhead|shoulder|military|arnold|push) press|ohp ',
    'overheadPress',
    bb: 'overheadPressBar',
  ),
  // Pulling and arms.
  _Rule('face pull', 'facePull'),
  _Rule('pull ?aparts? |reverse fly|rear delt', 'bandPullApart'),
  _Rule('(lateral|side|front|delt|y) raise', 'lateralRaise'),
  _Rule('triceps?|skull|kickback|push ?down', 'tricepsExtension'),
  _Rule('curl', 'bicepsCurl'),
  _Rule('assisted pull|band(ed)? pull ?up|negative', 'assistedPullUp'),
  _Rule('(pull|chin) ?ups? |muscle ?up|dead hang|hang ', 'pullUp'),
  _Rule('pull ?down', 'latPulldown'),
  _Rule('cable row|seated row|low row', 'cableRow'),
  _Rule(
    'inverted row|body ?weight row|towel|door row|table row|australian',
    'towelRow',
  ),
  _Rule('band(ed)? row', 'bandRow'),
  _Rule('(one|single) arm( [a-z]+)? row|kroc', 'oneArmRow'),
  _Rule('row ', 'row', bb: 'rowBar', machine: 'cableRow'),
  _Rule('press ', 'overheadPress', bb: 'overheadPressBar'),
  // Steady cardio, after every lift and core move that names a walk or a bike.
  _Rule('cycl|bike|spin', 'cycle'),
  _Rule('stair|stepmill|step machine', 'stairs'),
  _Rule('run |running|jog|sprint|treadmill', 'run'),
  _Rule('brisk|power walk|hik(e|ing)|incline walk|ruck', 'briskWalk'),
  _Rule('walk|carry|farmer|suitcase', 'walk'),
  // Whatever is left of a warm-up or a stretch.
  _Rule('march', 'march'),
  _Rule('warm ?up', 'march'),
  _Rule('stretch|mobility|yoga|pose |pigeon|cobra|cool ?down', 'stretch'),
];
