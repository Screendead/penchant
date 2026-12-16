import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/reminder/check_ins.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// Whether the wheel is offered after a habit log made in the app.
enum MoodAtEntries {
  everyTime,
  sometimes,
  never;

  /// The chance a log is followed by the wheel.
  double get odds => switch (this) {
    everyTime => 1,
    sometimes => moodSometimesOdds,
    never => 0,
  };
}

/// "Sometimes": about one log in three, drawn afresh at each.
const double moodSometimesOdds = 1 / 3;

/// The odds stored on the prompt when [setting] asks after this log, drawn
/// from [random]; null when it does not ask.
double? drawEntryPrompt(MoodAtEntries setting, Random random) =>
    switch (setting) {
      MoodAtEntries.everyTime => 1,
      MoodAtEntries.sometimes =>
        random.nextDouble() < moodSometimesOdds ? moodSometimesOdds : null,
      MoodAtEntries.never => null,
    };

/// Prompts are drawn from it; seeded in tests.
final moodPromptRandomProvider = Provider<Random>((Ref ref) => Random.secure());

/// Settings › Preview › Mood › At habit logs, on this device; forgotten at
/// sign-out like check-ins, so the next account is never asked on this one's
/// say-so.
final moodAtEntriesProvider =
    NotifierProvider<MoodAtEntriesSetting, MoodAtEntries>(
      MoodAtEntriesSetting.new,
    );

class MoodAtEntriesSetting extends Notifier<MoodAtEntries> {
  static const String key = 'moodPrompts.atEntries';
  static const MoodAtEntries byDefault = MoodAtEntries.sometimes;

  late Future<void> _loaded;

  @override
  MoodAtEntries build() {
    _loaded = _load();
    return byDefault;
  }

  Future<void> _load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      state =
          MoodAtEntries.values.asNameMap()[prefs.getString(key)] ?? byDefault;
    } catch (e, stack) {
      reportError(e, stack, context: 'while reading the mood prompt setting');
    }
  }

  Future<void> set(MoodAtEntries value) async {
    await _loaded;
    state = value;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value.name);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving the mood prompt setting');
    }
  }

  Future<void> forget() async {
    await _loaded;
    state = byDefault;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e, stack) {
      reportError(e, stack, context: 'while forgetting mood prompts');
    }
  }
}

/// One prompted wheel: [id] is where its log, or its silence, is written.
@immutable
class MoodPromptRequest {
  const MoodPromptRequest({
    required this.id,
    required this.kind,
    required this.promptedAt,
    required this.odds,
    this.activityID,
    this.viceID,
  });

  final String id;
  final MoodPromptKind kind;
  final DateTime promptedAt;
  final double odds;

  /// The habit entry an [MoodPromptKind.entry] prompt followed, and its
  /// habit.
  final String? activityID;
  final String? viceID;

  MoodVia get via =>
      kind == MoodPromptKind.checkIn ? MoodVia.checkIn : MoodVia.wheel;

  /// [draft] as the wheel built it, marked as asked by this prompt.
  MoodLog asked(MoodLog draft) => MoodLog(
    feelings: draft.feelings,
    cantSay: draft.cantSay,
    span: draft.span,
    day: draft.day,
    about: draft.about,
    via: via,
    prompted: true,
    promptKind: kind,
    promptedAt: promptedAt,
    odds: odds,
    activityID: activityID ?? draft.activityID,
    vocab: draft.vocab,
    note: draft.note,
    zone: draft.zone,
  );
}

/// Opens the wheel for [request] over [context], writing its log at
/// [MoodPromptRequest.id] through [MoodPromptRequest.asked]; completes when
/// the wheel closes.
typedef MoodWheelOpener =
    Future<void> Function(BuildContext context, MoodPromptRequest request);

/// The wheel's way in: the app sets `openPromptedMoodWheel` at its root, and
/// a test sets its own. Unset, nothing is asked: a prompt with no wheel to
/// show would only be a silence.
final moodWheelOpenerProvider = Provider<MoodWheelOpener?>((Ref ref) => null);

/// Whether prompts are drawn: Mood on in Preview, and a wheel to open.
final moodPromptsActiveProvider = Provider<bool>(
  (Ref ref) =>
      ref.watch(moodPreviewProvider) &&
      ref.watch(moodWheelOpenerProvider) != null,
);

/// A prompted wheel waiting for Today, which opens it once signed in with
/// the journal key. An id stays open from its request until its wheel
/// closes, so no sweep writes a silence under an open wheel.
final pendingMoodPromptProvider =
    NotifierProvider<PendingMoodPrompt, MoodPromptRequest?>(
      PendingMoodPrompt.new,
    );

class PendingMoodPrompt extends Notifier<MoodPromptRequest?> {
  final Set<String> _open = <String>{};

  @override
  MoodPromptRequest? build() => null;

  void request(MoodPromptRequest request) {
    _open.add(request.id);
    state = request;
  }

  MoodPromptRequest? take() {
    final MoodPromptRequest? r = state;
    state = null;
    return r;
  }

  bool isOpen(String id) => _open.contains(id);

  void closed(String id) => _open.remove(id);
}

/// A check-in's mood prompt can be answered until the end of its day: late
/// answers count, as the check-in's own do, and the log keeps its own time.
DateTime checkInMoodUntil(DateTime at) => addDays(startOfDay(at), 1);

/// A prompt asked, or due to be, whose log or silence is not yet written.
@immutable
class MoodPromptEntry {
  const MoodPromptEntry({
    required this.kind,
    required this.id,
    required this.promptedAt,
    required this.until,
    required this.odds,
    this.checkInID,
  });

  final MoodPromptKind kind;
  final String id;
  final DateTime promptedAt;

  /// After it the prompt can no longer be answered.
  final DateTime until;
  final double odds;

  /// The check-in whose answer opens the wheel.
  final String? checkInID;

  MoodPromptEntry closedAt(DateTime at) => MoodPromptEntry(
    kind: kind,
    id: id,
    promptedAt: promptedAt,
    until: at.isBefore(until) ? at : until,
    odds: odds,
    checkInID: checkInID,
  );

  String encode() => <Object>[
    kind.name,
    id,
    promptedAt.millisecondsSinceEpoch,
    until.millisecondsSinceEpoch,
    odds,
    checkInID ?? '',
  ].join('|');

  static MoodPromptEntry? decode(String s) {
    final List<String> p = s.split('|');
    if (p.length != 6 || p[1].isEmpty) return null;
    final MoodPromptKind? kind = MoodPromptKind.values.asNameMap()[p[0]];
    final int? asked = int.tryParse(p[2]);
    final int? until = int.tryParse(p[3]);
    final double? odds = double.tryParse(p[4]);
    if (kind == null || asked == null || until == null || odds == null) {
      return null;
    }
    return MoodPromptEntry(
      kind: kind,
      id: p[1],
      promptedAt: DateTime.fromMillisecondsSinceEpoch(asked),
      until: DateTime.fromMillisecondsSinceEpoch(until),
      odds: odds,
      checkInID: p[5].isEmpty ? null : p[5],
    );
  }
}

final moodPromptLedgerProvider = Provider<MoodPromptLedger>(
  (Ref ref) => MoodPromptLedger(ref.read(moodPromptRandomProvider)),
);

/// The prompts asked and not yet settled, on this device. A check-in's mood
/// prompt is entered when the check-in is drawn, with its own id drawn then;
/// an entry's when the wheel is asked for. Once a prompt can no longer be
/// answered, [sweep] writes its silence unless a log is at its id.
class MoodPromptLedger {
  MoodPromptLedger(this._random);

  static const String key = 'moodPrompts.ledger';

  final Random _random;

  // Read, change, write in turn: a sync and a sweep may overlap.
  Future<void> _turn = Future<void>.value();

  Future<T> _locked<T>(Future<T> Function() body) {
    final Future<T> next = _turn.then((_) => body());
    _turn = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<List<MoodPromptEntry>> entries() => _locked(_read);

  Future<List<MoodPromptEntry>> _read() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return <MoodPromptEntry>[
      for (final String s in prefs.getStringList(key) ?? const <String>[])
        ?MoodPromptEntry.decode(s),
    ];
  }

  Future<void> _write(List<MoodPromptEntry> entries) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(key, <String>[
      for (final MoodPromptEntry e in entries) e.encode(),
    ]);
  }

  Future<void> _change(
    List<MoodPromptEntry> Function(List<MoodPromptEntry>) f,
    String what,
  ) => _locked(() async {
    try {
      await _write(f(await _read()));
    } catch (e, stack) {
      reportError(e, stack, context: what);
    }
  });

  Future<void> add(MoodPromptEntry entry) => _change(
    (List<MoodPromptEntry> all) => <MoodPromptEntry>[
      for (final MoodPromptEntry e in all)
        if (e.id != entry.id) e,
      entry,
    ],
    'while noting a mood prompt',
  );

  /// The prompt [id] can no longer be answered after [at].
  Future<void> close(String id, DateTime at) => _change(
    (List<MoodPromptEntry> all) => <MoodPromptEntry>[
      for (final MoodPromptEntry e in all) e.id == id ? e.closedAt(at) : e,
    ],
    'while closing a mood prompt',
  );

  Future<MoodPromptEntry?> ofCheckIn(String checkInID) async {
    try {
      for (final MoodPromptEntry e in await entries()) {
        if (e.checkInID == checkInID) return e;
      }
    } catch (e, stack) {
      reportError(e, stack, context: 'while reading mood prompts');
    }
    return null;
  }

  /// Makes the check-in prompts not yet come exactly [waiting], each with a
  /// mood id of its own: kept if already entered, drawn if new. A prompt
  /// already come is left to run out, or closed now when [withdrawn], as
  /// its notification was taken away.
  Future<void> syncCheckIns(
    List<CheckInPrompt> waiting, {
    required double odds,
    bool withdrawn = false,
  }) {
    final DateTime now = clock.now();
    return _change((List<MoodPromptEntry> all) {
      final Map<String, MoodPromptEntry> had = <String, MoodPromptEntry>{
        for (final MoodPromptEntry e in all)
          if (e.checkInID case final String c) c: e,
      };
      return <MoodPromptEntry>[
        for (final MoodPromptEntry e in all)
          if (e.kind != MoodPromptKind.checkIn)
            e
          else if (!e.promptedAt.isAfter(now))
            withdrawn ? e.closedAt(now) : e,
        for (final CheckInPrompt p in waiting)
          if (p.at.isAfter(now))
            if (had[p.id] case final MoodPromptEntry e
                when e.promptedAt.isAfter(now))
              e
            else
              MoodPromptEntry(
                kind: MoodPromptKind.checkIn,
                id: drawCheckInID(_random),
                promptedAt: p.at,
                until: checkInMoodUntil(p.at),
                odds: odds,
                checkInID: p.id,
              ),
      ];
    }, 'while matching mood prompts to check-ins');
  }

  bool _sweeping = false;

  /// Writes the silence of every prompt past answering whose wheel is not
  /// open and at whose id nothing is written; drops the ones answered. When
  /// nothing answers the query (offline, nothing cached) they wait for the
  /// next sweep. [writes] and [rejected] are read only once a prompt is due,
  /// so a launch with nothing to settle touches no Firebase; the query runs
  /// outside the lock, so a check-in's answer never waits on it.
  Future<void> sweep({
    required TrackerWrites Function() writes,
    required RejectedWrites Function() rejected,
    required String ownerID,
    required bool Function(String id) isOpen,
  }) async {
    if (_sweeping) return;
    _sweeping = true;
    try {
      final DateTime now = clock.now();
      final List<MoodPromptEntry> due;
      try {
        due = <MoodPromptEntry>[
          for (final MoodPromptEntry e in await entries())
            if (!e.promptedAt.isAfter(now) &&
                !e.until.isAfter(now) &&
                !isOpen(e.id))
              e,
        ];
      } catch (e, stack) {
        reportError(e, stack, context: 'while reading mood prompts');
        return;
      }
      if (due.isEmpty) return;
      final TrackerWrites w = writes();
      if (!w.canCreate) return;
      final Set<String>? written = await w.moodIDsSince(
        ownerID,
        due.map((MoodPromptEntry e) => e.promptedAt).reduce(_earlier),
      );
      if (written == null) return;
      final RejectedWrites refused = rejected();
      for (final MoodPromptEntry e in due) {
        if (written.contains(e.id)) continue;
        unawaited(
          refused
              .settle(
                w.recordUnansweredMoodPrompt(
                  e.id,
                  ownerID: ownerID,
                  promptedAt: e.promptedAt,
                  kind: e.kind,
                  odds: e.odds,
                ),
                'Not saved: an unanswered mood prompt',
              )
              .then(
                (_) {},
                onError: (Object error, StackTrace stack) => reportError(
                  error,
                  stack,
                  context: 'while noting an unanswered mood prompt',
                ),
              ),
        );
      }
      final Set<String> settled = <String>{
        for (final MoodPromptEntry e in due) e.id,
      };
      await _change(
        (List<MoodPromptEntry> all) => <MoodPromptEntry>[
          for (final MoodPromptEntry e in all)
            if (!settled.contains(e.id)) e,
        ],
        'while settling mood prompts',
      );
    } finally {
      _sweeping = false;
    }
  }

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

  /// At sign-out: the prompts were this account's.
  Future<void> forget() => _locked(() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e, stack) {
      reportError(e, stack, context: 'while forgetting mood prompts');
    }
  });
}

/// After a habit log made in the app: draws whether to ask how the person
/// feels, by Settings' "At habit logs", and if so asks Today to open the
/// wheel, the entry's prompt closing when it closes.
void askMoodAfterLog(
  WidgetRef ref, {
  required String activityID,
  required String viceID,
}) {
  if (!ref.read(moodPromptsActiveProvider)) return;
  final double? odds = drawEntryPrompt(
    ref.read(moodAtEntriesProvider),
    ref.read(moodPromptRandomProvider),
  );
  if (odds == null) return;
  final DateTime now = clock.now();
  final MoodPromptRequest request = MoodPromptRequest(
    id: ref.read(trackerWritesProvider).newMoodID(),
    kind: MoodPromptKind.entry,
    promptedAt: now,
    odds: odds,
    activityID: activityID,
    viceID: viceID,
  );
  ref.read(pendingMoodPromptProvider.notifier).request(request);
  unawaited(
    ref
        .read(moodPromptLedgerProvider)
        .add(
          MoodPromptEntry(
            kind: request.kind,
            id: request.id,
            promptedAt: now,
            // Answerable only while its wheel is open.
            until: now,
            odds: odds,
          ),
        ),
  );
}

/// After a random check-in is answered at [heardAt]: its mood prompt opens
/// the wheel, while its block of the window lasts.
Future<void> askMoodAfterCheckIn(
  WidgetRef ref, {
  required String checkInID,
  required DateTime heardAt,
}) async {
  if (!ref.read(moodPromptsActiveProvider)) return;
  // Read now: [ref] may be a sheet's, gone once it closes.
  final PendingMoodPrompt pending = ref.read(
    pendingMoodPromptProvider.notifier,
  );
  final MoodPromptEntry? e = await ref
      .read(moodPromptLedgerProvider)
      .ofCheckIn(checkInID);
  if (e == null || !heardAt.isBefore(e.until)) return;
  pending.request(
    MoodPromptRequest(
      id: e.id,
      kind: MoodPromptKind.checkIn,
      promptedAt: e.promptedAt,
      odds: e.odds,
    ),
  );
}

/// Writes the silences now due, once signed in with the journal key. Takes
/// the app's container, which outlives the screen that asks.
Future<void> sweepMoodPrompts(ProviderContainer c) async {
  final User? user = c.read(userProvider).value;
  if (user == null) return;
  await c
      .read(moodPromptLedgerProvider)
      .sweep(
        writes: () => c.read(trackerWritesProvider),
        rejected: () => c.read(rejectedWritesProvider.notifier),
        ownerID: user.uid,
        isOpen: c.read(pendingMoodPromptProvider.notifier).isOpen,
      );
}

/// Opens the waiting prompt's wheel over [context], once signed in with the
/// journal key; the prompt closes when the wheel does, and a sweep then
/// writes its silence if nothing was logged at its id.
Future<void> openPendingMoodPrompt(
  BuildContext context,
  ProviderContainer c,
) async {
  final MoodWheelOpener? open = c.read(moodWheelOpenerProvider);
  if (open == null ||
      c.read(pendingMoodPromptProvider) == null ||
      c.read(userProvider).value == null ||
      !c.read(trackerWritesProvider).canCreate) {
    return;
  }
  final PendingMoodPrompt pending = c.read(pendingMoodPromptProvider.notifier);
  final MoodPromptLedger ledger = c.read(moodPromptLedgerProvider);
  final MoodPromptRequest request = pending.take()!;
  try {
    await open(context, request);
  } finally {
    pending.closed(request.id);
    await ledger.close(request.id, clock.now());
    await sweepMoodPrompts(c);
  }
}
