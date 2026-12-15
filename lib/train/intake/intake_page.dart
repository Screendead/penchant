import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/providers/insights_provider.dart'
    show askHealthAgainOnce;
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/intake/intake_answer_field.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_prefill.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/intake/intake_suggestions_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_setup.dart' show saveTrainingProfile;
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The intake, full screen: one section to a page, every question
/// skippable, each answer saved as it is given, and a last page of every
/// answer to tap and change.
class IntakePage extends ConsumerStatefulWidget {
  const IntakePage({super.key, this.mode = IntakeMode.full});

  final IntakeMode mode;

  static const String route = '/train/intake';
  static const String reaskRoute = '/train/intake/now';
  static const String answersRoute = '/train/answers';

  static const String fullTitle = 'Brief your coach';
  static const String reaskTitle = 'Where you are now';
  static const String answersTitle = 'Your answers';
  static const String coachSection = 'From your coach';
  static const String coachLead =
      'Questions your coach added. Answer here or in the chat.';
  static const String close = 'Save and finish later';
  static const String back = 'Back';
  static const String next = 'Next';
  static const String toAnswers = 'Review answers';
  static const String backToAnswers = 'Back to answers';
  static const String finish = 'Finish';
  static const String done = 'Done';
  static const String skip = 'Skip';
  static const String skipped = 'Skipped';
  static const String undo = 'Undo';
  static const String notAnswered = 'Not answered';
  static const String lastTime = 'Last time';
  static const String lastTitle = 'Last step';
  static const String reaskEnd = 'That’s it';
  static const String runsPlan = 'Let the coach run my plan';
  static const String runsPlanWhat =
      'It writes your weeks, moves sessions, chases you when you go quiet '
      'and grades each week, without waiting to be asked. Each time, with no '
      'tap from you, it sends Penchant’s server and Anthropic’s Claude your '
      'age, weight, training days and kit, your answers, its notes on you, '
      'your plan for the next two weeks, the last four weeks’ sessions with '
      'your notes, your meals for the last week with the food and drink your '
      'taps log and the time of each, the foods you’ve saved, your last 20 '
      'messages, what it noted of your photos and any it asks to see again, '
      'and Health and habits if they are on in Train settings, where '
      'taps can be switched off habit by habit. Off, nothing goes until you '
      'message it.';
  static const String offline = 'Saved when you’re back online';
  static const String readOnly =
      'A newer Penchant wrote these answers. Update to change them.';
  static const String failed = 'Not saved. Try again in a moment.';
  static const String loadFailed = 'Your answers didn’t load.';

  static const String useThis = 'Use this';
  static const String matches = 'Matches';

  /// The line on the first page shown, naming only the sources used.
  static String prefilled(int n, Set<PrefillFrom> from) {
    final String where = <String>[
      if (from.contains(PrefillFrom.health)) 'Apple Health',
      if (from.contains(PrefillFrom.log)) 'your log',
    ].join(' and ');
    return '$n ${n == 1 ? 'answer' : 'answers'} filled in from $where. '
        'Check them as you go.';
  }

  static String sectionOf(int i, int n) => 'Section $i of $n';
  static String counts(int answered, int skipped, int left) => <String>[
    '$answered answered',
    if (skipped > 0) '$skipped skipped',
    if (left > 0) '$left left',
  ].join(' · ');

  @override
  ConsumerState<IntakePage> createState() => _IntakePageState();
}

sealed class _Page {
  const _Page();
}

class _SectionPage extends _Page {
  const _SectionPage(this.section, this.questions);
  final IntakeSection section;
  final List<IntakeQuestion> questions;
}

class _CoachPage extends _Page {
  const _CoachPage(this.questions);
  final List<IntakeQuestion> questions;
}

class _EndPage extends _Page {
  const _EndPage();
}

class _IntakePageState extends ConsumerState<IntakePage> {
  final DateTime _opened = clock.now();
  final Map<String, Timer> _timers = <String, Timer>{};
  final Map<String, CoachEdit> _pending = <String, CoachEdit>{};
  final Set<String> _skippedInRound = <String>{};
  final Set<String> _touched = <String>{};
  final Map<String, GlobalKey> _questionKeys = <String, GlobalKey>{};
  final ScrollController _scroll = ScrollController();

  IntakeState? _draft;
  Map<String, IntakeSuggestion> _suggestions =
      const <String, IntakeSuggestion>{};
  int _startAt = 0;
  bool _runsPlan = false;
  bool _writable = true;
  List<_Page> _pages = const <_Page>[];
  int _at = 0;
  int? _age;
  IntakeSave? _save;
  late final IntakeStore _store;

  @override
  void initState() {
    super.initState();
    _store = ref.read(intakeStoreProvider);
  }

  bool get _reask => widget.mode == IntakeMode.reask;
  DateTime? get _roundStart => _reask ? _opened : null;

  // What the round asks, as it stood when the page opened: answering a
  // marked question unmarks it, and its page must stay.
  bool _due = true;
  Set<String> _stale = const <String>{};

  @override
  void dispose() {
    _flushAll();
    for (final Timer t in _timers.values) {
      t.cancel();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _start(CoachState state, Map<String, IntakeSuggestion> suggestions) {
    _draft = state.intake;
    if (ref.read(trainingProfileProvider).value case final TrainingProfile p) {
      _age = clock.now().year - p.birthYear;
    }
    _suggestions = suggestions;
    _runsPlan = state.runsPlan;
    _writable = state.writable;
    if (!_writable) _save = IntakeSave.readOnly;
    _stale = state.intake.staleIds;
    _due = state.intake.reaskDue(_opened) || _stale.isEmpty;
    _pages = _build(state.intake);
    _at = switch (widget.mode) {
      IntakeMode.review => _pages.length - 1,
      IntakeMode.reask => 0,
      IntakeMode.full => _firstOpen(state.intake),
    };
    _startAt = _at;
  }

  // What the data suggests for [q], while its field would otherwise show
  // nothing and the person has not touched it.
  IntakeSuggestion? _suggestionFor(IntakeQuestion q) {
    final IntakeSuggestion? s = _suggestions[q.id];
    if (s == null || _touched.contains(q.id)) return null;
    if (_skippedInRound.contains(q.id)) return null;
    final IntakeAnswer? a = _draft!.answers[q.id];
    if (a == null) return s;
    return _reask && !a.skipped && a == _earlier(q.id) ? s : null;
  }

  // Leaving a page forward accepts what it still shows suggested.
  void _acceptShown() {
    for (final IntakeQuestion q in _questionsOn(_pages[_at])) {
      if (_suggestionFor(q) case final IntakeSuggestion s) {
        _set(q, s.answerAt(clock.now()));
      }
    }
  }

  // The data's answer for [q] where none was given, or where it differs
  // enough from the one given to offer it.
  IntakeSuggestion? _disagreeing(IntakeQuestion q) {
    final IntakeSuggestion? s = _suggestions[q.id];
    final IntakeAnswer? a = _draft!.answers[q.id];
    if (s == null) return null;
    if (!given(a)) return s;
    return prefillDisagrees(q, a!, s.answer) ? s : null;
  }

  List<_Page> _build(IntakeState intake) {
    // Every question the mode holds: one that applies only after an answer
    // on its page (the cycle after sex) shows as soon as it is given.
    final List<IntakeQuestion> asked = askedIn(
      widget.mode,
      intake,
      all: true,
      due: _due,
      stale: _stale,
    );
    return <_Page>[
      for (final IntakeSection s in IntakeSection.values)
        if (<IntakeQuestion>[
              for (final IntakeQuestion q in asked)
                if (!q.coachAdded && q.section == s) q,
            ]
            case final List<IntakeQuestion> qs when qs.isNotEmpty)
          _SectionPage(s, qs),
      if (<IntakeQuestion>[
            for (final IntakeQuestion q in asked)
              if (q.coachAdded) q,
          ]
          case final List<IntakeQuestion> qs when qs.isNotEmpty)
        _CoachPage(qs),
      const _EndPage(),
    ];
  }

  // Picks up where the person left off: the first page with a question
  // neither answered nor skipped.
  int _firstOpen(IntakeState intake) {
    for (int i = 0; i < _pages.length; i++) {
      final List<IntakeQuestion> qs = _questionsOn(_pages[i]);
      if (qs.any((IntakeQuestion q) => intake.answers[q.id] == null)) return i;
    }
    return _pages.length - 1;
  }

  List<IntakeQuestion> _questionsOn(_Page p) => switch (p) {
    _SectionPage(:final List<IntakeQuestion> questions) => <IntakeQuestion>[
      for (final IntakeQuestion q in questions)
        if (q.asks(_draft!, age: _age)) q,
    ],
    _CoachPage(:final List<IntakeQuestion> questions) => questions,
    _EndPage() => const <IntakeQuestion>[],
  };

  List<IntakeQuestion> get _asked => <IntakeQuestion>[
    for (final _Page p in _pages) ..._questionsOn(p),
  ];

  void _set(IntakeQuestion q, IntakeAnswer? a) {
    if (!_writable) return;
    // Undoing a re-ask skip only drops the mark: the skip stored nothing.
    if (_reask && a == null && _skippedInRound.contains(q.id)) {
      setState(() => _skippedInRound.remove(q.id));
      return;
    }
    _touched.add(q.id);
    setState(() {
      _draft = withAnswer(_draft!, q.id, a, roundStart: _roundStart);
      if (a?.skipped ?? false) {
        _skippedInRound.add(q.id);
      } else {
        _skippedInRound.remove(q.id);
      }
    });
    _pending[q.id] = answerEdit(q.id, a, roundStart: _roundStart);
    _timers.remove(q.id)?.cancel();
    final bool typed = q.kind == IntakeKind.text || q.kind == IntakeKind.number;
    if (typed && a != null && !a.skipped) {
      _timers[q.id] = Timer(
        const Duration(milliseconds: 800),
        () => _flush(q.id),
      );
    } else {
      _flush(q.id);
    }
  }

  void _flush(String id) {
    _timers.remove(id)?.cancel();
    final CoachEdit? edit = _pending.remove(id);
    if (edit != null) unawaited(_send(edit));
  }

  void _flushAll() {
    for (final String id in _pending.keys.toList()) {
      _flush(id);
    }
  }

  Future<IntakeSave> _send(CoachEdit edit) async {
    final IntakeSave result = await _store.update(edit);
    if (mounted && (result != IntakeSave.saved || _save != null)) {
      setState(() => _save = result == IntakeSave.saved ? null : result);
    }
    return result;
  }

  Future<void> _setRunsPlan(bool on) async {
    if (!_writable) return;
    setState(() => _runsPlan = on);
    await _send(runsPlanEdit(on, clock.now()));
  }

  void _go(int page, {String? question}) {
    _flushAll();
    setState(() => _at = page.clamp(0, _pages.length - 1));
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (question == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final BuildContext? target = _questionKeys[question]?.currentContext;
      if (target != null && target.mounted) {
        Scrollable.ensureVisible(target, alignment: 0.1);
      }
    });
  }

  Future<void> _saveProfile(ScaffoldMessengerState? messenger) async {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    if (profile == null || messenger == null || _draft == null) return;
    // Only what was answered here: settings may have changed since.
    final TrainingProfile? changed =
        profileFromIntake(profile, <String, IntakeAnswer>{
          for (final String id in _touched)
            if (_draft!.answers[id] case final IntakeAnswer a) id: a,
        });
    if (changed != null) await saveTrainingProfile(ref, messenger, changed);
  }

  Future<void> _close() async {
    _flushAll();
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (_writable) await _saveProfile(messenger);
    if (mounted) navigator.maybePop();
  }

  Future<void> _finish() async {
    _flushAll();
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    if (_writable && widget.mode != IntakeMode.review) {
      final bool first = _draft!.finishedAt == null;
      final IntakeSave saved = await _send(
        finishEdit(
          clock.now(),
          reask: _reask,
          due: _due,
          roundStart: _roundStart,
        ),
      );
      if (saved == IntakeSave.saved && (first || _reask)) {
        unawaited(_store.intakeDone(reask: _reask));
      }
    }
    if (_writable) await _saveProfile(messenger);
    if (mounted) navigator.maybePop();
  }

  String get _title => switch (widget.mode) {
    IntakeMode.full => IntakePage.fullTitle,
    IntakeMode.reask => IntakePage.reaskTitle,
    IntakeMode.review => IntakePage.answersTitle,
  };

  @override
  Widget build(BuildContext context) {
    askHealthAgainOnce(ref, context);
    final AsyncValue<CoachState> state = ref.watch(intakeCoachStateProvider);
    final AsyncValue<Map<String, IntakeSuggestion>> suggestions = ref.watch(
      intakeSuggestionsProvider,
    );
    if (_draft == null && !suggestions.isLoading) {
      if (state.value case final CoachState s) {
        _start(s, suggestions.value ?? const <String, IntakeSuggestion>{});
      }
    }
    if (_draft == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: <Widget>[
              _top(context, progress: null),
              Expanded(
                child: Center(
                  child: state.hasError
                      ? Text(IntakePage.loadFailed)
                      : const CircularProgressIndicator(),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final _Page page = _pages[_at];
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _top(
              context,
              progress: widget.mode == IntakeMode.review
                  ? null
                  : (_at + 1) / _pages.length,
            ),
            Expanded(
              child: Scrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    DialSpace.gutter,
                    DialSpace.l,
                    DialSpace.gutter,
                    DialSpace.xxl,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: KeyedSubtree(
                        key: ValueKey<int>(_at),
                        child: switch (page) {
                          _SectionPage() ||
                          _CoachPage() => _questions(context, page),
                          _EndPage() => _end(context),
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _bottom(context, page),
          ],
        ),
      ),
    );
  }

  Widget _top(BuildContext context, {required double? progress}) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final String? status = switch (_save) {
      IntakeSave.offline => IntakePage.offline,
      IntakeSave.readOnly => IntakePage.readOnly,
      IntakeSave.failed => IntakePage.failed,
      IntakeSave.saved || null => null,
    };
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(DialSpace.xs),
            child: Row(
              children: <Widget>[
                CircleButton(
                  icon: DialGlyph.close,
                  tooltip: IntakePage.close,
                  onPressed: _close,
                ),
                const SizedBox(width: DialSpace.s),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (status != null)
                        Text(
                          status,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall!.copyWith(
                            color: _save == IntakeSave.failed
                                ? theme.colorScheme.error
                                : colors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: DialSpace.xxl),
              ],
            ),
          ),
          if (progress != null)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DialSpace.gutter,
                  ),
                  child: SkinProgress(
                    value: progress,
                    semanticsLabel: 'Page ${_at + 1} of ${_pages.length}',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(DialRadius.pill),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: colors.line,
                        semanticsLabel: 'Page ${_at + 1} of ${_pages.length}',
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _questions(BuildContext context, _Page page) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final List<IntakeQuestion> qs = _questionsOn(page);
    final int sections = _pages.length - 1;
    final (String title, String lead) = switch (page) {
      _SectionPage(:final IntakeSection section) => (
        intakeSectionTitle(section),
        intakeSectionLead(section),
      ),
      _ => (IntakePage.coachSection, IntakePage.coachLead),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          IntakePage.sectionOf(_at + 1, sections).toUpperCase(),
          style: type.monoS.copyWith(color: colors.muted, letterSpacing: 0.8),
        ),
        const SizedBox(height: DialSpace.xxs),
        Semantics(
          header: true,
          headingLevel: 1,
          child: Text(title, style: CardStyles.heading(context)),
        ),
        const SizedBox(height: DialSpace.xs),
        Text(
          lead,
          style: theme.textTheme.bodyMedium!.copyWith(color: colors.muted),
        ),
        if (_at == _startAt ? _prefilledLine() : null case final String line)
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.m),
            child: _PrefilledNote(line),
          ),
        for (int i = 0; i < qs.length; i++)
          _QuestionBlock(
            key: _questionKeys.putIfAbsent(qs[i].id, GlobalKey.new),
            number: i + 1,
            question: qs[i],
            sectionLabel: qs[i].coachAdded
                ? intakeSectionTitle(qs[i].section)
                : null,
            answer: _draft!.answers[qs[i].id],
            skippedInRound: _skippedInRound.contains(qs[i].id),
            earlier: _reask ? _earlier(qs[i].id) : null,
            suggestion: _suggestionFor(qs[i]),
            enabled: _writable,
            onChanged: (IntakeAnswer? a) => _set(qs[i], a),
          ),
      ],
    );
  }

  String? _prefilledLine() {
    final List<IntakeSuggestion> shown = <IntakeSuggestion>[
      for (final IntakeQuestion q in _asked)
        if (_suggestionFor(q) case final IntakeSuggestion s) s,
    ];
    if (shown.isEmpty) return null;
    return IntakePage.prefilled(shown.length, <PrefillFrom>{
      for (final IntakeSuggestion s in shown) s.from,
    });
  }

  // In a re-ask round, the answer given before it.
  IntakeAnswer? _earlier(String id) {
    final IntakeAnswer? now = _draft!.answers[id];
    if (given(now) && now!.at.isBefore(_opened)) return now;
    final List<IntakeAnswer>? h = _draft!.history[id];
    return h == null || h.isEmpty ? null : h.last;
  }

  Widget _end(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final IntakeState draft = _draft!;
    final List<IntakeQuestion> asked = _asked;
    int answered = 0;
    int skipped = 0;
    for (final IntakeQuestion q in asked) {
      final IntakeAnswer? a = draft.answers[q.id];
      if (a == null) continue;
      a.skipped ? skipped++ : answered++;
    }
    final String title = switch (widget.mode) {
      IntakeMode.full => IntakePage.lastTitle,
      IntakeMode.reask => IntakePage.reaskEnd,
      IntakeMode.review => IntakePage.answersTitle,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          headingLevel: 1,
          child: Text(title, style: CardStyles.heading(context)),
        ),
        const SizedBox(height: DialSpace.xs),
        Text(
          IntakePage.counts(
            answered,
            skipped,
            asked.length - answered - skipped,
          ),
          style: theme.textTheme.bodyMedium!.copyWith(color: colors.muted),
        ),
        if (!_reask) ...<Widget>[
          DialCard(
            children: <Widget>[
              MergeSemantics(
                child: CardRow(
                  label: IntakePage.runsPlan,
                  onTap: _writable ? () => _setRunsPlan(!_runsPlan) : null,
                  trailing: Switch(
                    value: _runsPlan,
                    onChanged: _writable ? _setRunsPlan : null,
                  ),
                ),
              ),
            ],
          ),
          const CardFoot(IntakePage.runsPlanWhat),
        ],
        for (int p = 0; p < _pages.length - 1; p++) ..._answerList(context, p),
      ],
    );
  }

  List<Widget> _answerList(BuildContext context, int p) {
    final _Page page = _pages[p];
    final String title = switch (page) {
      _SectionPage(:final IntakeSection section) => intakeSectionTitle(section),
      _ => IntakePage.coachSection,
    };
    return <Widget>[
      CardSectionLabel(title),
      DialCard(
        top: 0,
        children: <Widget>[
          for (final IntakeQuestion q in _questionsOn(page))
            _AnswerRow(
              question: q,
              answer: _draft!.answers[q.id],
              data: _suggestions[q.id],
              differs: _disagreeing(q) != null,
              onTap: () => _go(p, question: q.id),
              onUse: _writable
                  ? (IntakeSuggestion s) {
                      _set(q, s.answerAt(clock.now()));
                      _flush(q.id);
                    }
                  : null,
            ),
        ],
      ),
    ];
  }

  Widget _bottom(BuildContext context, _Page page) {
    final bool last = page is _EndPage;
    final bool review = widget.mode == IntakeMode.review;
    final String primary = last
        ? (review
              ? IntakePage.done
              : _reask
              ? IntakePage.done
              : IntakePage.finish)
        : review
        ? IntakePage.backToAnswers
        : _at == _pages.length - 2
        ? IntakePage.toAnswers
        : IntakePage.next;
    final VoidCallback onPrimary = last
        ? _finish
        : review
        ? () {
            _acceptShown();
            _go(_pages.length - 1);
          }
        : () {
            _acceptShown();
            _go(_at + 1);
          };
    final bool showBack = _at > 0 && !review;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: DialColors.of(context).line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          DialSpace.gutter,
          DialSpace.s,
          DialSpace.gutter,
          DialSpace.s,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Row(
              children: <Widget>[
                if (showBack) ...<Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _go(_at - 1),
                      child: const ButtonWords(IntakePage.back),
                    ),
                  ),
                  const SizedBox(width: DialSpace.xs),
                ],
                Expanded(
                  flex: showBack ? 2 : 1,
                  child: FilledButton(
                    onPressed: onPrimary,
                    child: ButtonWords(primary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuestionBlock extends StatelessWidget {
  const _QuestionBlock({
    super.key,
    required this.number,
    required this.question,
    required this.answer,
    required this.skippedInRound,
    required this.enabled,
    required this.onChanged,
    this.sectionLabel,
    this.earlier,
    this.suggestion,
  });

  final int number;
  final IntakeQuestion question;
  final IntakeAnswer? answer;
  final bool skippedInRound;
  final bool enabled;
  final ValueChanged<IntakeAnswer?> onChanged;
  final String? sectionLabel;
  final IntakeAnswer? earlier;

  /// Shown as the answer, with its source beneath, until accepted or changed.
  final IntakeSuggestion? suggestion;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final IntakeSuggestion? suggested = suggestion;
    final bool skipped = (answer?.skipped ?? false) || skippedInRound;
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (sectionLabel case final String label)
            Padding(
              padding: const EdgeInsets.only(bottom: DialSpace.xxs),
              child: Text(label, style: quiet),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              SizedBox(
                width: 28,
                child: Text(
                  '$number',
                  style: type.monoM.copyWith(color: colors.muted),
                ),
              ),
              Expanded(
                child: Text(question.text, style: theme.textTheme.titleMedium),
              ),
            ],
          ),
          if (earlier case final IntakeAnswer e)
            Padding(
              padding: const EdgeInsets.only(left: 28, top: DialSpace.xxs),
              child: Text(
                '${IntakePage.lastTime}: ${intakeAnswerWords(question, e)}',
                style: quiet,
              ),
            ),
          const SizedBox(height: DialSpace.s),
          AnimatedOpacity(
            opacity: skipped ? 0.45 : 1,
            duration: MediaQuery.disableAnimationsOf(context)
                ? DialMotion.reducedFade
                : const Duration(milliseconds: 180),
            child: IgnorePointer(
              ignoring: !enabled,
              child: IntakeAnswerField(
                question: question,
                answer: suggested != null
                    ? suggested.answer
                    : skippedInRound || earlier == answer
                    ? null
                    : answer,
                onChanged: onChanged,
              ),
            ),
          ),
          if (suggested != null)
            Padding(
              padding: const EdgeInsets.only(left: 2, top: DialSpace.xs),
              child: Text(suggested.source, style: quiet),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: skipped
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(IntakePage.skipped, style: quiet),
                      TextButton(
                        onPressed: enabled ? () => onChanged(null) : null,
                        child: const Text(IntakePage.undo),
                      ),
                    ],
                  )
                : TextButton(
                    onPressed: enabled
                        ? () => onChanged(IntakeAnswer.skipped(clock.now()))
                        : null,
                    child: const Text(IntakePage.skip),
                  ),
          ),
        ],
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.question,
    required this.answer,
    required this.onTap,
    this.data,
    this.differs = false,
    this.onUse,
  });

  final IntakeQuestion question;
  final IntakeAnswer? answer;
  final VoidCallback onTap;

  /// What the data says about [question], shown whether or not it agrees.
  final IntakeSuggestion? data;

  /// Whether [data] differs enough from [answer] to offer it.
  final bool differs;
  final ValueChanged<IntakeSuggestion>? onUse;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final IntakeAnswer? a = answer;
    final bool has = given(a);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    question.text,
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: colors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    has
                        ? intakeAnswerWords(question, a!)
                        : a == null
                        ? IntakePage.notAnswered
                        : IntakePage.skipped,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: has ? null : colors.muted,
                    ),
                  ),
                  if (data case final IntakeSuggestion d)
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '${d.source}: '
                            '${intakeAnswerWords(question, d.answer)}',
                            style: theme.textTheme.bodySmall!.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ),
                        if (differs)
                          TextButton(
                            onPressed: onUse == null ? null : () => onUse!(d),
                            child: const Text(IntakePage.useThis),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(left: DialSpace.xs),
                            child: Text(
                              IntakePage.matches,
                              style: theme.textTheme.bodySmall!.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: DialSpace.xs),
            StrokeIcon(DialGlyph.right, size: 18, color: colors.muted),
          ],
        ),
      ),
    );
  }
}

class _PrefilledNote extends StatelessWidget {
  const _PrefilledNote(this.line);

  final String line;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(DialRadius.tile),
        border: Border.all(color: colors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(DialSpace.s),
        child: Row(
          children: <Widget>[
            StrokeIcon(DialGlyph.insights, size: 18, color: colors.muted),
            const SizedBox(width: DialSpace.xs),
            Expanded(
              child: Text(line, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}
