import Actions
import Engine
import Foundation
import Store

/// One time the app asked how someone feels by itself: after a check-in's answer or after a log. Its mood, or its
/// silence, is written under `id`, so an ask is counted once either way.
struct MoodAsk: Codable, Equatable {
    enum Kind: String, Codable { case checkIn, entry }

    let id: String
    let kind: Kind
    let promptedAt: Date
    /// After it the ask can no longer be answered.
    var until: Date
    /// The chance it was asked when it was.
    let odds: Double
    var checkInID: String?
    var entryID: String?
    /// The habit logged, which its mood starts out being about.
    var habitID: String?
    /// Its wheel has been opened.
    var opened = false
}

/// The asks not yet settled, in a sealed file on this phone. A check-in's is entered when the check-in is drawn; a log's
/// when its wheel is asked for.
@MainActor enum MoodAsks {
    private static func file(_ journal: JournalModel) -> SealedDeviceFile? { journal.deviceFile(.moodAsks) }
    private static func all(_ journal: JournalModel) -> [MoodAsk] { file(journal)?.read([MoodAsk].self) ?? journal.moodAsksHeld }

    private static func change(_ journal: JournalModel, _ edit: (inout [MoodAsk]) -> Void) {
        let was = all(journal)
        var now = was
        edit(&now)
        guard now != was else { return }
        journal.moodAsksHeld = now
        file(journal)?.write(now)
    }

    static func waiting(_ journal: JournalModel, _ which: (MoodAsk) -> Bool) -> MoodAsk? { all(journal).last(where: which) }

    static func add(_ ask: MoodAsk, _ journal: JournalModel) { change(journal) { $0.append(ask) } }

    /// A check-in this phone did not draw, answered here: its mood is asked too, while its day lasts.
    static func enter(_ checkInID: String, _ at: Date, _ odds: Double, _ journal: JournalModel) {
        guard journal.tracksMood, waiting(journal, { $0.checkInID == checkInID }) == nil else { return }
        add(
            MoodAsk(id: ActionContext.firestoreID(), kind: .checkIn, promptedAt: at, until: until(at, journal), odds: odds, checkInID: checkInID),
            journal)
    }

    /// A check-in's mood can be given until its day ends, as late answers count.
    static func until(_ at: Date, _ journal: JournalModel) -> Date { journal.days.start(of: journal.days.day(containing: at).adding(days: 1)) }

    /// The asks of check-ins still to come become exactly `coming`; one withdrawn after it came is closed.
    static func match(_ coming: [CheckInSchedule.Moment], odds: Double, _ journal: JournalModel) {
        let now = journal.clock()
        change(journal) { asks in
            let ids = Set(coming.map(\.id))
            asks.removeAll { $0.kind == .checkIn && $0.promptedAt > now && !ids.contains($0.checkInID ?? "") }
            let had = Set(asks.compactMap(\.checkInID))
            for m in coming where m.at > now && !had.contains(m.id) {
                asks.append(
                    MoodAsk(id: ActionContext.firestoreID(), kind: .checkIn, promptedAt: m.at, until: until(m.at, journal), odds: odds, checkInID: m.id))
            }
        }
    }

    static func opened(_ ask: MoodAsk, _ journal: JournalModel) {
        open.insert(ask.id)
        change(journal) { asks in
            for i in asks.indices where asks[i].id == ask.id { asks[i].opened = true }
        }
    }

    /// The wheel closed, so nothing more is asked by it: with no mood under its id, its silence is written.
    static func closed(_ ask: MoodAsk, _ journal: JournalModel) async {
        open.remove(ask.id)
        let now = journal.clock()
        change(journal) { asks in
            for i in asks.indices where asks[i].id == ask.id { asks[i].until = min(asks[i].until, now) }
        }
        await settle(journal)
    }

    /// Asks whose wheel is on screen: no silence is written under one.
    private static var open: Set<String> = []

    /// Writes the silence of every ask that can no longer be answered, and forgets the ones settled. None is written
    /// while Mood is off, when nothing was asked.
    static func settle(_ journal: JournalModel) async {
        let now = journal.clock()
        let due = all(journal).filter { $0.promptedAt <= now && $0.until <= now && !open.contains($0.id) }
        guard !due.isEmpty else { return }
        var settled: Set<String> = []
        for ask in due {
            guard journal.tracksMood else {
                settled.insert(ask.id)
                continue
            }
            let input = MoodMissed.Input(
                id: ask.id, prompt: MoodPrompted(kind: ask.kind == .checkIn ? .checkIn : .entry, at: ask.promptedAt, odds: ask.odds))
            let receipt = try? await journal.runner.run(MoodMissed.self, input, ctx: journal.context(via: .sheet), confirmed: true)
            if receipt?.outcome == .applied { settled.insert(ask.id) }
        }
        change(journal) { asks in asks.removeAll { settled.contains($0.id) } }
    }

    /// A check-in answered where no wheel could follow (a widget, the Watch), its mood still to be asked today.
    static func owed(_ journal: JournalModel) -> MoodAsk? {
        guard journal.tracksMood else { return nil }
        let now = journal.clock()
        let answered = Set(journal.checkIns.map { CheckInAnswer.promptID(ofRecord: $0.id, person: journal.uid) })
        return all(journal).last { ask in
            ask.kind == .checkIn && !ask.opened && ask.promptedAt <= now && now < ask.until && ask.checkInID.map(answered.contains) == true
        }
    }
}
