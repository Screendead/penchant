import Foundation

// Compiled with the watch's model and the iPhone's totals by tools/watch-model.test.sh. It plays the
// iPhone (the stored snapshot, the queue, the tally, the seen list) and the watch (the context it last
// got, its outbox) by hand, as ios/Runner/WatchLink.swift and ios/PenchantWatch/WatchSession.swift do.

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Europe/London")!
var failures = 0

func at(_ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0) -> Date {
  calendar.date(from: DateComponents(year: 2026, month: 11, day: d, hour: h, minute: mi, second: s))!
}

func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
  if !ok {
    failures += 1
    print("FAIL: \(name) \(detail())")
  }
}

func snapshot(endingOn day: Int, coffee: Double, uid: String? = "u1") -> Snapshot {
  let days = (0..<7).reversed().map { dayKey(at(day - $0), calendar) }
  let json: [String: Any] = [
    "version": 1, "uid": uid as Any, "days": days, "top": ["coffee", "wine"],
    "habits": [
      [
        "id": "coffee", "name": "Coffee", "unitOne": "cup", "unitOther": "cups", "slot": 0, "style": "filled",
        "week": [0, 0, 0, 0, 0, 0, coffee], "weekEntries": [0, 0, 0, 0, 0, 0, Int(coffee)], "entries30": 9,
      ],
      [
        "id": "wine", "name": "Wine", "unitOne": "glass", "unitOther": "glasses", "slot": 1, "style": "ring",
        "week": [0, 0, 0, 0, 0, 0, 0], "weekEntries": [0, 0, 0, 0, 0, 0, 0], "entries30": 2,
      ],
      [
        "id": "tea", "name": "Tea", "unitOne": "cup", "unitOther": "cups", "slot": 2, "style": "filled",
        "week": [0, 0, 0, 0, 0, 0, 5], "weekEntries": [0, 0, 0, 0, 0, 0, 5], "entries30": 1,
      ],
    ],
  ]
  return try! JSONDecoder().decode(Snapshot.self, from: JSONSerialization.data(withJSONObject: json))
}

struct Phone {
  var stored: Snapshot?
  var queue: [QueuedLog] = []
  var tally = WatchTally()
  var seen = WatchSeen()

  func context(_ now: Date) -> WatchContext {
    WatchContext.build(
      snapshot: stored, queue: queue, tally: tally, received: seen.received, now: now, calendar: calendar)
  }

  // WatchLink.receive, with LogQueue.undo's rule for an Undo.
  mutating func receive(_ dictionary: [String: Any], now: Date) {
    guard let message = WatchMessage(dictionary: dictionary) else { return }
    switch message.op {
    case .log:
      guard seen.take(message.id) else { return }
      queue.append(
        QueuedLog(
          op: .log, id: message.id, uid: message.uid, viceID: message.viceID, createdAt: message.at, via: "watch"))
    case .undo:
      guard seen.undo(message.id) else { return }
      let last = LastLog(id: message.id, viceID: message.viceID, at: message.at)
      if now < last.undoUntil, let i = queue.firstIndex(where: { $0.op == .log && $0.id == message.id }) {
        queue.remove(at: i)
      } else {
        queue.append(
          QueuedLog(op: .delete, id: message.id, uid: message.uid, viceID: message.viceID, createdAt: message.at))
      }
    }
  }

  // The flush took these off the queue (removeLogs).
  mutating func remove(_ done: [QueuedLog], now: Date) {
    queue.removeAll { done.contains($0) }
    tally.removed(done, now: now, calendar: calendar)
  }

  // Dart saved a snapshot that counts every written entry.
  mutating func save(_ snapshot: Snapshot) {
    stored = snapshot
    tally.snapshotSaved(queue: queue)
  }
}

struct Watch {
  var context: WatchContext?
  var outbox: [WatchLog] = []

  func coffee(_ now: Date) -> Double? {
    WatchBoard(context: context, outbox: outbox, now: now, calendar: calendar).row("coffee")?.total
  }

  mutating func take(_ context: WatchContext, now: Date) {
    self.context = context
    outbox = WatchLog.pruned(outbox, context: context, now: now, calendar: calendar)
  }

  mutating func tap(_ now: Date) -> [String: Any] {
    var log = WatchLog(uid: context!.uid!, viceID: "coffee", at: now)
    log.handed = true
    outbox.append(log)
    return WatchMessage(op: .log, log: log).dictionary
  }

  mutating func undoLast() -> [String: Any] {
    outbox[outbox.count - 1].undone = true
    return WatchMessage(op: .undo, log: outbox[outbox.count - 1]).dictionary
  }
}

// The morning coffee with the iPhone closed: its snapshot is yesterday's.
do {
  var phone = Phone(stored: snapshot(endingOn: 15, coffee: 4))
  var watch = Watch()
  watch.take(phone.context(at(15, 22)), now: at(15, 22))
  check("yesterday's total while it is yesterday", watch.coffee(at(15, 22)) == 4)
  check("a new day starts at none", watch.coffee(at(16, 7)) == 0)
  check("a new day is said", !WatchBoard(context: watch.context, outbox: [], now: at(16, 7), calendar: calendar).current)

  let log = watch.tap(at(16, 7, 30))
  check("the tap shows at once", watch.coffee(at(16, 7, 30, 1)) == 1)

  phone.receive(log, now: at(16, 7, 30, 2))
  watch.take(phone.context(at(16, 7, 30, 2)), now: at(16, 7, 30, 2))
  check("the iPhone has it queued", watch.coffee(at(16, 7, 30, 3)) == 1, "\(String(describing: watch.coffee(at(16, 7, 30, 3))))")
  check("a counted log stays while it can be undone", watch.outbox.count == 1)

  // The headless flush writes it and saves no snapshot.
  phone.remove(phone.queue, now: at(16, 7, 30, 9))
  watch.take(phone.context(at(16, 7, 30, 9)), now: at(16, 7, 30, 9))
  check("written with the app closed", watch.coffee(at(16, 7, 31)) == 1, "\(String(describing: watch.coffee(at(16, 7, 31))))")
  check("then leaves the outbox", watch.outbox.isEmpty)

  // The app opens and saves a snapshot that counts the entry.
  phone.save(snapshot(endingOn: 16, coffee: 1))
  watch.take(phone.context(at(16, 9)), now: at(16, 9))
  check("counted once after the app opens", watch.coffee(at(16, 9)) == 1, "\(String(describing: watch.coffee(at(16, 9))))")
  check("the ledger ends with the save", phone.tally.ledger.isEmpty)

  // A second delivery of the same log is dropped.
  phone.receive(log, now: at(16, 9, 1))
  check("a redelivered log is not queued", phone.queue.isEmpty)
}

// The app running: its flush writes, a snapshot follows, the server answers.
do {
  var phone = Phone(stored: snapshot(endingOn: 16, coffee: 2))
  var watch = Watch()
  watch.take(phone.context(at(16, 10)), now: at(16, 10))
  phone.receive(watch.tap(at(16, 10)), now: at(16, 10, 0, 1))
  check("queued over a current snapshot", phone.context(at(16, 10, 0, 2)).habits[0].today == 3)

  phone.tally.handedOut(phone.queue, now: at(16, 10, 0, 3))
  check("a log in its hold is not being written", phone.tally.flushing.isEmpty)
  phone.tally.handedOut(phone.queue, now: at(16, 10, 0, 8))
  phone.save(snapshot(endingOn: 16, coffee: 3))
  check("not twice while the server has yet to answer", phone.context(at(16, 10, 0, 9)).habits[0].today == 3)
  phone.remove(phone.queue, now: at(16, 10, 0, 10))
  check("nor after it has", phone.context(at(16, 10, 0, 10)).habits[0].today == 3)
  check("a counted write leaves no ledger", phone.tally.ledger.isEmpty)

  // The server answers before the next snapshot is saved.
  phone.receive(watch.tap(at(16, 11)), now: at(16, 11, 0, 1))
  phone.tally.handedOut(phone.queue, now: at(16, 11, 0, 8))
  phone.remove(phone.queue, now: at(16, 11, 0, 8))
  check("held by the ledger until the save", phone.context(at(16, 11, 0, 8)).habits[0].today == 4)
  phone.save(snapshot(endingOn: 16, coffee: 4))
  check("then by the snapshot", phone.context(at(16, 11, 0, 9)).habits[0].today == 4)
}

// Undo.
do {
  var phone = Phone(stored: snapshot(endingOn: 16, coffee: 2))
  var watch = Watch()
  watch.take(phone.context(at(16, 12)), now: at(16, 12))

  // Before the iPhone has the log.
  let first = watch.tap(at(16, 12))
  let firstUndo = watch.undoLast()
  check("undone before it left", watch.coffee(at(16, 12, 0, 2)) == 2)
  // The cancel worked: only the undo arrives, and counts for nothing.
  phone.receive(firstUndo, now: at(16, 12, 0, 3))
  check("an undo for a log never received is ignored", phone.queue.isEmpty)
  _ = first

  // Inside the iPhone's hold: the log leaves the queue unwritten.
  let second = watch.tap(at(16, 13))
  phone.receive(second, now: at(16, 13, 0, 1))
  watch.take(phone.context(at(16, 13, 0, 1)), now: at(16, 13, 0, 1))
  let secondUndo = watch.undoLast()
  check("undone on the watch before the iPhone knows", watch.coffee(at(16, 13, 0, 3)) == 2)
  phone.receive(secondUndo, now: at(16, 13, 0, 4))
  check("dropped from the queue", phone.queue.isEmpty)
  watch.take(phone.context(at(16, 13, 0, 4)), now: at(16, 13, 0, 4))
  check("and from the total", watch.coffee(at(16, 13, 0, 5)) == 2, "\(String(describing: watch.coffee(at(16, 13, 0, 5))))")

  // After the app wrote it: the delete waits in the queue, then is done.
  let third = watch.tap(at(16, 14))
  phone.receive(third, now: at(16, 14, 0, 1))
  phone.tally.handedOut(phone.queue, now: at(16, 14, 0, 7))
  phone.save(snapshot(endingOn: 16, coffee: 3))
  phone.remove(phone.queue, now: at(16, 14, 0, 7))
  watch.take(phone.context(at(16, 14, 0, 7)), now: at(16, 14, 0, 7))
  check("written", watch.coffee(at(16, 14, 0, 7)) == 3)
  phone.receive(watch.undoLast(), now: at(16, 14, 0, 7).addingTimeInterval(0.5))
  check("a late undo queues a delete", phone.queue.map(\.op) == [.delete])
  watch.take(phone.context(at(16, 14, 0, 8)), now: at(16, 14, 0, 8))
  check("the delete already counts", watch.coffee(at(16, 14, 0, 8)) == 2, "\(String(describing: watch.coffee(at(16, 14, 0, 8))))")
  // Headless: deleted with no snapshot saved.
  phone.remove(phone.queue, now: at(16, 14, 0, 20))
  check("deleted with the app closed", phone.context(at(16, 14, 0, 20)).habits[0].today == 2)
  phone.save(snapshot(endingOn: 16, coffee: 2))
  check("and after the app opens", phone.context(at(16, 14, 1)).habits[0].today == 2)
}

// A log and its own delete, both dropped unwritten, change nothing.
do {
  let log = QueuedLog(op: .log, id: "a", uid: "u1", viceID: "coffee", createdAt: at(16, 9).timeIntervalSince1970 * 1000)
  let delete = QueuedLog(op: .delete, id: "a", uid: "u1", viceID: "coffee", createdAt: log.createdAt)
  check("a cancelled pair", WatchLedgerEntry.written([log, delete], reflected: []).isEmpty)
  var tally = WatchTally()
  tally.handedOut([log, delete], now: at(16, 10))
  check("is never being written", tally.flushing.isEmpty)
  let both = WatchContext.build(
    snapshot: snapshot(endingOn: 16, coffee: 2), queue: [log, delete], tally: tally, received: [], now: at(16, 10),
    calendar: calendar)
  check("and counts nothing", both.habits[0].today == 2)
}

// What the watch is told, and what it shows of it.
do {
  let context = Phone(stored: snapshot(endingOn: 16, coffee: 2)).context(at(16, 10))
  check("the top habits in the app's order", context.habits.map(\.id) == ["coffee", "wine"])
  check("with their marks", context.habits.map(\.style) == ["filled", "ring"])
  check("survives the transfer", WatchContext(dictionary: context.dictionary) == context)

  let nobody = Phone(stored: nil).context(at(16, 10))
  check("signed out says so", nobody.uid == nil && nobody.habits.isEmpty)
  check("and the watch shows nothing", WatchBoard(context: nobody, outbox: [], now: at(16, 10), calendar: calendar).state == .signedOut)
  check("no context yet", WatchBoard(context: nil, outbox: [], now: at(16, 10), calendar: calendar).state == .noData)

  // Another account signs in on the iPhone: the first one's logs count for nothing here.
  var watch = Watch()
  watch.take(context, now: at(16, 10))
  _ = watch.tap(at(16, 10))
  let other = Phone(stored: snapshot(endingOn: 16, coffee: 7, uid: "u2")).context(at(16, 10, 1))
  watch.take(other, now: at(16, 10, 1))
  check("another account's total is its own", watch.coffee(at(16, 10, 1)) == 7)
  check("and the outbox forgets the first", watch.outbox.isEmpty)

  var waiting = Watch()
  waiting.take(context, now: at(16, 10))
  _ = waiting.tap(at(16, 10))
  let soon = WatchBoard(context: waiting.context, outbox: waiting.outbox, now: at(16, 10, 0, 5), calendar: calendar)
  let later = WatchBoard(context: waiting.context, outbox: waiting.outbox, now: at(16, 10, 1), calendar: calendar)
  check("a transfer gets a moment", soon.waiting == 0)
  check("then the log is waiting", later.waiting == 1)
}

// Only a well-formed message is taken.
do {
  let good: [String: Any] = ["op": "log", "id": "abcdefghij0123456789", "uid": "u1", "viceID": "coffee", "at": 1.0e12]
  check("a message parses", WatchMessage(dictionary: good) != nil)
  for (key, value) in [("op", "write"), ("id", "short"), ("id", "abcdefghij012345678/"), ("uid", ""), ("viceID", "a/b")] {
    var bad = good
    bad[key] = value
    check("a bad \(key) is refused", WatchMessage(dictionary: bad) == nil, value)
  }
}

// Train: the shapes in test/train_live_fixture.json, which the Dart side's
// test (test/train_live_workout_test.dart) reads too.
let fixturePath = CommandLine.arguments.dropFirst().first ?? "test/train_live_fixture.json"
let fixture =
  (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: fixturePath)))) as? [String: Any]
  ?? [:]
check("the Train fixture is read", !fixture.isEmpty, fixturePath)

func bytes(_ name: String, in parent: [String: Any]? = nil) -> Data {
  (try? JSONSerialization.data(withJSONObject: (parent ?? fixture)[name] ?? [:])) ?? Data()
}

// Today's sessions ride beside the habits, and neither disturbs the other.
do {
  let today = TrainToday(data: bytes("today"))
  check("today's sessions parse", today?.sessions.map(\.id) == ["2026-12-09_n-w07-int", "2026-12-09_n-w07-str"])
  check("with the maximum and each stop", today?.max == 186 && today?.sessions.first?.stop == 181)
  check("a strength session names no activity", today?.sessions.last?.activity == nil)
  check(
    "strength runs indoors as strength training",
    TrainActivity(kind: "strength", activity: nil) == TrainActivity(name: "strength", indoor: true))
  check(
    "cardio runs as the person's own activity",
    TrainActivity(kind: "intervals", activity: "running") == TrainActivity(name: "running", indoor: false)
      && TrainActivity(kind: "easy", activity: "rowing") == TrainActivity(name: "rowing", indoor: true)
      && TrainActivity(kind: "walk", activity: "skating") == TrainActivity(name: "walking", indoor: false))

  let habits = WatchContext(uid: "u1", day: "2026-12-09", habits: [], received: [])
  var dictionary = habits.dictionary
  check("the habits' context keeps its version", habits.version == 1)
  check("a context with no Train part has none", TrainToday(dictionary: dictionary) == nil)
  dictionary[TrainToday.key] = bytes("today")
  check("the habits still parse beside it", WatchContext(dictionary: dictionary) == habits)
  check("and Train's part parses beside them", TrainToday(dictionary: dictionary) == today)

  var london = Calendar(identifier: .gregorian)
  london.timeZone = TimeZone(identifier: "Europe/London")!
  let ninth = london.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 23))!
  check("the list shows on its day", today?.current(ninth, london).count == 2)
  check("and not the day after", today?.current(ninth.addingTimeInterval(7200), london).isEmpty == true)
  check("an oversized list is refused", TrainToday(data: Data(count: TrainToday.maxBytes + 1)) == nil)
}

// What the iPhone sends is read; what the watch sends is what Dart reads.
do {
  let begin = LiveMessage(data: bytes("begin"))
  check("a begin parses", begin?.kindRead == .begin && begin?.id == "2026-12-09_n-w07-int")
  check("with the ceiling and the maximum", begin?.ceiling == 181 && begin?.max == 186 && begin?.kind == "intervals")

  let cue = LiveMessage(data: bytes("cue"))?.cue
  check("a cue parses", cue?.title == "Hard effort" && cue?.label == "Round 2 of 4" && cue?.next == "Easy jog")
  check("with its end, length and range", cue?.ends == 1_765_274_552 && cue?.total == 240 && cue?.lo == 158 && cue?.hi == 171)
  check("and its order", cue?.n == 1_765_274_400_000)
  check("with its step, words and what follows", cue?.s == "4.0" && cue?.now == "Hard effort" && cue?.ahead?.count == 2)
  check("and the taps turned off", cue?.taps == false)
  if let cue {
    let end = 1_765_274_552.0
    let at = { (seconds: Double) in Date(timeIntervalSince1970: end + seconds) }
    check("before its end the cue is shown as sent", cue.shown(at: at(-1)) == cue)
    let lead = cue.shown(at: at(1))
    check("past it the watch moves on alone", lead.s == "5.0" && lead.title == "Easy jog" && lead.next == "Goblet squat")
    check("through the lead-in first", lead.label == "Get ready" && lead.ends == end + 183 && lead.total == 180)
    check("then the step itself", cue.shown(at: at(10)).label == "Round 2 of 4")
    let set = cue.shown(at: at(200))
    check("and stops at a set, which waits for Done", set.s == "6.0" && set.ends == nil && set.set == 1 && set.next == nil)
    check("which stays put", cue.shown(at: at(4000)) == set)
    var paused = cue
    paused.paused = true
    check("a paused cue never moves on", paused.shown(at: at(60)) == paused)
    check("the words before the next step", cue.words(for: "4.0", soon: true) == "Easy jog next, 3 minutes")
    check("and as one begins", cue.words(for: "5.0", soon: false) == "Easy jog")
    check("an unknown step has none", cue.words(for: "9.0", soon: false) == nil)
  }
  let held = LiveMessage(data: bytes("cueHeld"))?.cue
  check("a held cue has seconds left and no end", held?.left == 42 && held?.ends == nil && held?.paused == true)
  check("and its set", held?.set == 2 && held?.sets == 3 && held?.timed == true)

  check("an unknown kind is dropped", LiveMessage(data: Data(#"{"t":"later-kind","bpm":120}"#.utf8)) == nil)
  check(
    "an unknown key is read past",
    LiveMessage(data: Data(#"{"t":"hello","cadence":172}"#.utf8))?.kindRead == .hello)

  let fromWatch = fixture["fromWatch"] as? [String: Any] ?? [:]
  let id = "2026-12-09_n-w07-int"
  var vitals = LiveMessage(.vitals)
  (vitals.id, vitals.at, vitals.bpm, vitals.kcal) = (id, 1_765_274_410, 163, 141.5)
  (vitals.st, vitals.t0, vitals.by) = ("running", 1_765_273_800, "watch")
  var state = LiveMessage(.state)
  (state.id, state.at, state.st, state.t0, state.by, state.ceiling) = (id, 1_765_274_420, "paused", 1_765_273_800, "watch", 181)
  var command = LiveMessage(.command)
  (command.id, command.at, command.c) = (id, 1_765_274_430, LiveMessage.Command.done.rawValue)
  var stop = LiveMessage(.stop)
  (stop.id, stop.at, stop.bpm, stop.ceiling) = (id, 1_765_274_440, 183, 181)
  var ended = LiveMessage(.ended)
  (ended.id, ended.at, ended.save, ended.secs) = (id, 1_765_276_084, true, 2284)
  (ended.avg, ended.peak, ended.kcal, ended.st) = (148, 176, 412.3, "ended")
  (ended.t0, ended.by) = (1_765_273_800, "watch")
  var failed = LiveMessage(.failed)
  (failed.id, failed.at, failed.why) = (id, 1_765_273_790, "health")
  for (name, message) in [
    ("vitals", vitals), ("state", state), ("command", command), ("stop", stop), ("ended", ended), ("failed", failed),
  ] {
    let sent = (try? JSONSerialization.jsonObject(with: message.data)) as? NSDictionary
    check("the watch's \(name) is the fixture's", sent == fromWatch[name] as? NSDictionary, "\(sent ?? [:])")
    check("and reads back", LiveMessage(data: message.data) == message)
  }
}

// The stop ceiling: a whole window of readings at or over it, never one.
do {
  let t0 = at(9, 18)
  func feed(_ ceiling: inout StopCeiling, _ readings: [(TimeInterval, Int)]) -> [Int?] {
    readings.map { ceiling.add(bpm: $0.1, at: t0.addingTimeInterval($0.0)) }
  }
  var none = StopCeiling()
  check("no ceiling, no stop", feed(&none, [(0, 220), (10, 220), (20, 220)]).allSatisfy { $0 == nil })

  var one = StopCeiling(ceiling: 180)
  check("one reading over is not a stop", feed(&one, [(0, 150), (5, 190), (10, 150)]).allSatisfy { $0 == nil })

  var held = StopCeiling(ceiling: 180)
  let fired = feed(&held, [(0, 181), (5, 183), (10, 185), (15, 184), (19, 184), (20, 182)])
  check("it holds until the window is full", fired.prefix(5).allSatisfy { $0 == nil })
  check("then stops with the stretch's mean", fired.last == 183, "\(fired)")
  check("and not again while over", feed(&held, [(25, 190), (40, 190)]).allSatisfy { $0 == nil })
  check("nor after a dip that has not settled", feed(&held, [(45, 175), (50, 185), (60, 185), (70, 185)]).allSatisfy { $0 == nil })
  check("but again once it has settled", feed(&held, [(75, 170), (80, 181), (88, 181), (96, 181), (100, 181)]).last == 181)

  var dipped = StopCeiling(ceiling: 180)
  check(
    "a reading under it breaks the stretch",
    feed(&dipped, [(0, 185), (6, 185), (12, 179), (13, 185), (19, 185), (27, 185)]).allSatisfy { $0 == nil })
  check("until a whole window follows", feed(&dipped, [(33, 185)]).last == 185)

  var gappy = StopCeiling(ceiling: 180)
  check(
    "a gap in the readings breaks it too",
    feed(&gappy, [(0, 185), (5, 185), (30, 185), (36, 185)]).allSatisfy { $0 == nil })
  check("two readings are not enough", {
    var sparse = StopCeiling(ceiling: 180)
    return feed(&sparse, [(0, 185), (20, 185)]).allSatisfy { $0 == nil }
  }())
  var moved = StopCeiling(ceiling: 180)
  _ = feed(&moved, [(0, 185), (8, 185)])
  moved.ceiling = 182
  check("a new ceiling starts the window again", feed(&moved, [(16, 185), (24, 185)]).allSatisfy { $0 == nil })
}

// The zones the watch colours by.
do {
  check("zones", [100, 115, 135, 155, 175].map { HeartZone.of(bpm: $0, max: 186) } == [1, 2, 3, 4, 5])
  check("no maximum, no zone", HeartZone.of(bpm: 150, max: nil) == nil)
  check("clocks", trainClock(152) == "2:32" && trainClock(3725) == "1:02:05" && trainClock(-3) == "0:00")
}

if failures > 0 {
  print("\(failures) failed")
  exit(1)
}
print("watch model: ok")
