import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/household/household_remote.dart';

FirebaseException _denied(String why) =>
    FirebaseException(plugin: 'fake', code: 'permission-denied', message: why);

// The household's documents in memory, refusing what firestore.rules
// refuses: a join without a live invite to this household (which the batch
// spends), a third member, a leave by a non-member or the last one, a
// dissolve by anyone but the last member, and a shelf write whose `rev` is
// not the stored one plus one. Each batch applies whole or not at all.
class FakeHouseholdRemote implements HouseholdRemote {
  FakeHouseholdRemote({DateTime Function()? now}) : now = now ?? DateTime.now;

  DateTime Function() now;

  final Map<String, HouseholdRecord> households = <String, HouseholdRecord>{};
  final Map<String, Uint8List> wraps = <String, Uint8List>{};

  /// Every summary document, by `hid/uid`.
  final Map<String, SealedRecord> summaryRecords = <String, SealedRecord>{};

  Set<String> get summaries => summaryRecords.keys.toSet();

  /// Stores a summary at `hid/uid` [key] without the rules' checks, holding
  /// [sealed] (empty bytes by default).
  void seedSummary(String key, [Uint8List? sealed]) {
    summaryRecords[key] = SealedRecord(
      id: key.substring(key.indexOf('/') + 1),
      rev: 0,
      sealed: sealed ?? Uint8List(0),
      createdAt: now(),
    );
  }

  final Map<String, InviteRecord> invites = <String, InviteRecord>{};
  final Map<String, Map<String, SealedRecord>> shelves =
      <String, Map<String, SealedRecord>>{};

  /// Runs once, inside the next [change] between its read and its commit,
  /// as the other member's write landing in that gap would.
  Future<void> Function(String hid, HouseholdShelf shelf, String id)?
  betweenReadAndCommit;

  /// Lets this many more shelf writes through, then throws on each, as a
  /// phone killed mid-move would stop.
  int? failAfter;

  /// Each leave and dissolve commits, then is sent again and refused, as the
  /// SDK resends a batch whose answer was lost after the commit.
  bool resendLeaves = false;

  /// With no connection: every transaction and server read fails with
  /// `unavailable`, and plain writes of ticks wait in order until [online].
  bool offline = false;
  final List<void Function()> _queued = <void Function()>[];
  Completer<void>? _flushed;

  /// The connection back: queued writes reach the store in order.
  void online() {
    offline = false;
    for (final void Function() write in _queued) {
      write();
    }
    _queued.clear();
    _flushed?.complete();
    _flushed = null;
  }

  void _needsServer() {
    if (offline) throw FirebaseException(plugin: 'fake', code: 'unavailable');
  }

  int _ids = 0;
  int transactionAttempts = 0;
  final StreamController<void> _changed = StreamController<void>.broadcast();

  Map<String, SealedRecord> shelf(String hid, HouseholdShelf shelf) =>
      shelves.putIfAbsent('$hid/${shelf.name}', () => <String, SealedRecord>{});

  void _notify() => _changed.add(null);

  Stream<T> _live<T>(T Function() read) async* {
    yield read();
    yield* _changed.stream.map((_) => read());
  }

  List<HouseholdRecord> _of(String uid) => <HouseholdRecord>[
    for (final HouseholdRecord h in households.values)
      if (h.members.contains(uid)) h,
  ];

  @override
  Stream<List<HouseholdRecord>> householdsOf(String uid) =>
      _live(() => _of(uid));

  @override
  Future<List<HouseholdRecord>> householdsOnce(String uid) async => _of(uid);

  @override
  Future<HouseholdRecord?> household(String hid) async => households[hid];

  @override
  String newId() => 'id${++_ids}';

  HouseholdRecord _with(
    HouseholdRecord h, {
    List<String>? members,
    String? joinedWith,
  }) => HouseholdRecord(
    hid: h.hid,
    members: members ?? h.members,
    createdBy: h.createdBy,
    keyID: h.keyID,
    createdAt: h.createdAt,
    joinedWith: joinedWith ?? h.joinedWith,
  );

  @override
  Future<void> create(
    HouseholdRecord household, {
    required Uint8List wrap,
  }) async {
    if (households.containsKey(household.hid)) {
      throw _denied('exists');
    }
    households[household.hid] = HouseholdRecord(
      hid: household.hid,
      members: <String>[household.createdBy],
      createdBy: household.createdBy,
      keyID: household.keyID,
      createdAt: now(),
    );
    wraps['${household.hid}/${household.createdBy}'] = wrap;
    _notify();
  }

  @override
  Future<Uint8List?> wrap(String hid, String uid) async {
    if (!(households[hid]?.members.contains(uid) ?? false)) {
      throw _denied('not a member');
    }
    return wraps['$hid/$uid'];
  }

  @override
  Future<Uint8List?> summary(String hid, String uid) async {
    if (!(households[hid]?.members.contains(uid) ?? false)) {
      throw _denied('not a member');
    }
    return summaryRecords['$hid/$uid']?.sealed;
  }

  @override
  Future<void> putInvite(
    String inviteId, {
    required String hid,
    required Uint8List sealedKey,
    required String createdBy,
    required DateTime expiresAt,
  }) async {
    if (!(households[hid]?.members.contains(createdBy) ?? false)) {
      throw _denied('not a member');
    }
    if (expiresAt.isAfter(now().add(const Duration(hours: 24)))) {
      throw _denied('lives too long');
    }
    invites[inviteId] = InviteRecord(
      hid: hid,
      sealedKey: sealedKey,
      createdBy: createdBy,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<InviteRecord?> invite(String inviteId) async => invites[inviteId];

  @override
  Future<void> deleteInvite(String inviteId) async => invites.remove(inviteId);

  void _liveInvite(String hid, String inviteId) {
    final InviteRecord? invite = invites[inviteId];
    if (invite == null || invite.hid != hid) throw _denied('no such invite');
    if (!invite.expiresAt.isAfter(now())) throw _denied('expired');
  }

  @override
  Future<void> join({
    required String hid,
    required String uid,
    required String inviteId,
    required Uint8List wrap,
  }) async {
    final HouseholdRecord? h = households[hid];
    if (h == null) throw _denied('no household');
    _liveInvite(hid, inviteId);
    if (h.members.contains(uid)) throw _denied('already a member');
    if (h.members.length >= 2) throw _denied('full');
    households[hid] = _with(
      h,
      members: <String>[...h.members, uid],
      joinedWith: inviteId,
    );
    wraps['$hid/$uid'] = wrap;
    invites.remove(inviteId);
    _notify();
  }

  @override
  Future<void> repair({
    required String hid,
    required String uid,
    required String inviteId,
    required Uint8List wrap,
  }) async {
    if (!(households[hid]?.members.contains(uid) ?? false)) {
      throw _denied('not a member');
    }
    _liveInvite(hid, inviteId);
    wraps['$hid/$uid'] = wrap;
    invites.remove(inviteId);
    _notify();
  }

  @override
  Future<void> leave({required String hid, required String uid}) async {
    final HouseholdRecord? h = households[hid];
    if (h == null || !h.members.contains(uid) || h.members.length < 2) {
      throw _denied('cannot leave');
    }
    households[hid] = _with(
      h,
      members: <String>[...h.members.where((String m) => m != uid)],
    );
    wraps.remove('$hid/$uid');
    summaryRecords.remove('$hid/$uid');
    _notify();
    if (resendLeaves) await leave(hid: hid, uid: uid);
  }

  @override
  Future<void> dissolve({required String hid, required String uid}) async {
    final HouseholdRecord? h = households[hid];
    if (h == null || h.members.length != 1 || h.members.single != uid) {
      throw _denied('not the last member');
    }
    for (final HouseholdShelf s in HouseholdShelf.values) {
      shelves.remove('$hid/${s.name}');
    }
    summaryRecords.removeWhere((String k, _) => k.startsWith('$hid/'));
    wraps.remove('$hid/$uid');
    households.remove(hid);
    _notify();
    if (resendLeaves) await dissolve(hid: hid, uid: uid);
  }

  void _member(String hid) {
    if (!households.containsKey(hid)) throw _denied('no household');
  }

  @override
  Stream<List<SealedRecord>> watch(
    String hid,
    HouseholdShelf shelf, {
    String? fromId,
  }) => _live(
    () => <SealedRecord>[
      for (final SealedRecord r in this.shelf(hid, shelf).values)
        if (fromId == null || r.id.compareTo(fromId) >= 0) r,
    ],
  );

  @override
  Future<List<SealedRecord>> list(String hid, HouseholdShelf shelf) async {
    _needsServer();
    _member(hid);
    return this.shelf(hid, shelf).values.toList();
  }

  /// A plain write that skips the transaction, as a stale phone's would,
  /// checked against the rules' `rev` rule.
  void put(String hid, HouseholdShelf shelf, SealedRecord record) {
    final SealedRecord? had = this.shelf(hid, shelf)[record.id];
    if (record.rev != (had == null ? 1 : had.rev + 1)) {
      throw _denied('rev');
    }
    this.shelf(hid, shelf)[record.id] = record;
    _notify();
  }

  @override
  Future<int?> change(
    String hid,
    HouseholdShelf shelf,
    String id,
    Future<SealedChange?> Function(SealedRecord? current) apply,
  ) async {
    _needsServer();
    _member(hid);
    for (int attempt = 0; attempt < 5; attempt++) {
      transactionAttempts++;
      final SealedRecord? read = this.shelf(hid, shelf)[id];
      final SealedChange? next = await apply(read);
      final Future<void> Function(String, HouseholdShelf, String)? race =
          betweenReadAndCommit;
      if (race != null) {
        betweenReadAndCommit = null;
        await race(hid, shelf, id);
      }
      // The server refuses a commit whose read went stale; the SDK retries.
      if (!identical(this.shelf(hid, shelf)[id], read)) continue;
      if (failAfter case final int left) {
        if (left <= 0) {
          throw FirebaseException(plugin: 'fake', code: 'unavailable');
        }
        failAfter = left - 1;
      }
      switch (next) {
        case null:
          return null;
        case SealedDelete():
          this.shelf(hid, shelf).remove(id);
          _notify();
          return null;
        case SealedPut(:final Uint8List sealed, :final DateTime createdAt):
          final int rev = (read?.rev ?? 0) + 1;
          this.shelf(hid, shelf)[id] = SealedRecord(
            id: id,
            rev: rev,
            sealed: sealed,
            createdAt: read?.createdAt ?? createdAt,
            ticks: read?.ticks,
          );
          _notify();
          return rev;
      }
    }
    throw FirebaseException(plugin: 'fake', code: 'aborted');
  }

  @override
  Future<Map<ShelfDoc, int?>> changeAll(
    String hid,
    List<ShelfDoc> docs,
    Future<Map<ShelfDoc, SealedChange>> Function(
      Map<ShelfDoc, SealedRecord?> current,
    )
    apply,
  ) async {
    _needsServer();
    _member(hid);
    if (docs.length > householdTransactionDocs) throw _denied('access calls');
    for (int attempt = 0; attempt < 5; attempt++) {
      transactionAttempts++;
      final Map<ShelfDoc, SealedRecord?> read = <ShelfDoc, SealedRecord?>{
        for (final ShelfDoc d in docs) d: shelf(hid, d.$1)[d.$2],
      };
      final Map<ShelfDoc, SealedChange> next = await apply(read);
      final Future<void> Function(String, HouseholdShelf, String)? race =
          betweenReadAndCommit;
      if (race != null) {
        betweenReadAndCommit = null;
        await race(hid, docs.first.$1, docs.first.$2);
      }
      if (docs.any(
        (ShelfDoc d) => !identical(shelf(hid, d.$1)[d.$2], read[d]),
      )) {
        continue;
      }
      final Map<ShelfDoc, int?> revs = <ShelfDoc, int?>{};
      for (final MapEntry<ShelfDoc, SealedChange> e in next.entries) {
        final Map<String, SealedRecord> s = shelf(hid, e.key.$1);
        final SealedRecord? had = read[e.key];
        switch (e.value) {
          case SealedDelete():
            s.remove(e.key.$2);
            revs[e.key] = null;
          case SealedPut(:final Uint8List sealed, :final DateTime createdAt):
            final int rev = (had?.rev ?? 0) + 1;
            s[e.key.$2] = SealedRecord(
              id: e.key.$2,
              rev: rev,
              sealed: sealed,
              createdAt: had?.createdAt ?? createdAt,
              ticks: had?.ticks,
            );
            revs[e.key] = rev;
        }
      }
      _notify();
      return revs;
    }
    throw FirebaseException(plugin: 'fake', code: 'aborted');
  }

  @override
  Stream<Map<String, SealedRecord>> watchSummaries(String hid) => _live(
    () => <String, SealedRecord>{
      for (final MapEntry<String, SealedRecord> e in summaryRecords.entries)
        if (e.key.startsWith('$hid/')) e.key.substring(hid.length + 1): e.value,
    },
  );

  /// As the rules: a member's update of an existing plan's `ticks` alone,
  /// bounded, leaving `rev` as it is.
  @override
  Future<void> putTicks(String hid, String id, Uint8List ticks) {
    if (!offline) return _putTicks(hid, id, ticks);
    final Completer<void> done = Completer<void>();
    _queued.add(() => done.complete(_putTicks(hid, id, ticks)));
    return done.future;
  }

  @override
  Future<void> waitForPendingWrites() async {
    if (_queued.isEmpty) return;
    await (_flushed ??= Completer<void>()).future;
  }

  /// As the rules: the item and settings writes `rev`-checked, the plan's
  /// ticks alone, all or nothing.
  @override
  Future<void> changeWithTicks(
    String hid,
    String planId,
    List<ShelfDoc> docs,
    Future<TicksChange?> Function(
      Uint8List? ticks,
      Map<ShelfDoc, SealedRecord?> current,
    )
    apply,
  ) async {
    _needsServer();
    _member(hid);
    if (docs.length + 1 > householdTransactionDocs) {
      throw _denied('access calls');
    }
    final Map<String, SealedRecord> plans = shelf(
      hid,
      HouseholdShelf.mealPlans,
    );
    for (int attempt = 0; attempt < 5; attempt++) {
      transactionAttempts++;
      final SealedRecord? plan = plans[planId];
      final Map<ShelfDoc, SealedRecord?> read = <ShelfDoc, SealedRecord?>{
        for (final ShelfDoc d in docs) d: shelf(hid, d.$1)[d.$2],
      };
      final TicksChange? next = await apply(plan?.ticks, read);
      final Future<void> Function(String, HouseholdShelf, String)? race =
          betweenReadAndCommit;
      if (race != null) {
        betweenReadAndCommit = null;
        await race(hid, HouseholdShelf.mealPlans, planId);
      }
      if (!identical(plans[planId], plan) ||
          docs.any(
            (ShelfDoc d) => !identical(shelf(hid, d.$1)[d.$2], read[d]),
          )) {
        continue;
      }
      if (next == null || plan == null) return;
      for (final MapEntry<ShelfDoc, SealedChange> e in next.docs.entries) {
        final Map<String, SealedRecord> s = shelf(hid, e.key.$1);
        final SealedRecord? had = read[e.key];
        switch (e.value) {
          case SealedDelete():
            s.remove(e.key.$2);
          case SealedPut(:final Uint8List sealed, :final DateTime createdAt):
            s[e.key.$2] = SealedRecord(
              id: e.key.$2,
              rev: (had?.rev ?? 0) + 1,
              sealed: sealed,
              createdAt: had?.createdAt ?? createdAt,
              ticks: had?.ticks,
            );
        }
      }
      plans[planId] = SealedRecord(
        id: planId,
        rev: plan.rev,
        sealed: plan.sealed,
        createdAt: plan.createdAt,
        ticks: next.ticks,
      );
      _notify();
      return;
    }
    throw FirebaseException(plugin: 'fake', code: 'aborted');
  }

  Future<void> _putTicks(String hid, String id, Uint8List ticks) async {
    _member(hid);
    final Map<String, SealedRecord> plans = shelf(
      hid,
      HouseholdShelf.mealPlans,
    );
    final SealedRecord? had = plans[id];
    if (had == null) {
      throw FirebaseException(plugin: 'fake', code: 'not-found');
    }
    if (ticks.length <= 29 || ticks.length > 65536 + 29) {
      throw _denied('ticks size');
    }
    plans[id] = SealedRecord(
      id: id,
      rev: had.rev,
      sealed: had.sealed,
      createdAt: had.createdAt,
      ticks: ticks,
    );
    _notify();
  }

  /// Every summary written, in order, by `hid/uid`.
  final List<String> summaryWrites = <String>[];

  @override
  Future<void> putSummary(
    String hid,
    String uid,
    Uint8List sealed, {
    required bool exists,
  }) async {
    if (!(households[hid]?.members.contains(uid) ?? false)) {
      throw _denied('not a member');
    }
    final String key = '$hid/$uid';
    if (exists != summaryRecords.containsKey(key)) {
      throw _denied(exists ? 'no summary to update' : 'summary exists');
    }
    summaryRecords[key] = SealedRecord(
      id: uid,
      rev: 0,
      sealed: sealed,
      createdAt: summaryRecords[key]?.createdAt ?? now(),
    );
    summaryWrites.add(key);
    _notify();
  }
}
