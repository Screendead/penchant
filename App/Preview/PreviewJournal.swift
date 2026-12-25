import Actions
import Engine
import Foundation
import Store
import SwiftUI

/// An in-memory store that behaves as Firestore does for the actions' writes: a create on an existing id and an
/// update of a missing document fail, an update merges only its fields. Every write must fit the collection table.
actor PreviewStore: Journal {
    let sealer: Sealer
    private var now: Date
    private var docs: [StoreCollection: [String: StoredFields]] = [:]
    private var habitWatchers: [UUID: AsyncStream<Snapshot<Habit>>.Continuation] = [:]
    private var entryWatchers: [UUID: (from: Date, to: Date, sink: AsyncStream<Snapshot<Entry>>.Continuation)] = [:]

    private var recordWatchers:
        [UUID: (collection: StoreCollection, from: Date, sink: AsyncStream<Snapshot<SealedRecord>>.Continuation)] = [:]

    private var noteWatchers: [UUID: AsyncStream<Snapshot<DayNote>>.Continuation] = [:]

    struct Rejected: Error {}

    init(sealer: Sealer, start: Date) {
        self.sealer = sealer
        now = start
    }

    private var shelves: MemoryFoodShelves?

    func use(_ shelves: MemoryFoodShelves) { self.shelves = shelves }

    func foodShelves() async throws -> any FoodShelves {
        guard let shelves else { throw ShelfError.unavailable }
        return shelves
    }

    /// A test's full disk: every write throws.
    private var full = false
    func fill(_ on: Bool) { full = on }

    func apply(_ w: DocumentWrite, action: String) async throws {
        guard !full, CollectionTable.violations(w).isEmpty else { throw Rejected() }
        let existing = docs[w.collection]?[w.id]
        let stamp = StoredValue.timestamp(seconds: Int64(now.timeIntervalSince1970.rounded(.down)), nanoseconds: 0)
        func value(_ v: WriteValue) -> StoredValue? {
            switch v {
            case .value(let s): s
            case .serverTime: stamp
            case .delete: nil
            }
        }
        switch w.op {
        case .create:
            guard existing == nil else { throw Rejected() }
            docs[w.collection, default: [:]][w.id] = w.fields.compactMap { f in value(f.value).map { (f.name, $0) } }
        case .update:
            guard var fields = existing else { throw Rejected() }
            for f in w.fields {
                fields.removeAll { $0.key == f.name }
                if let v = value(f.value) { fields.append((f.name, v)) }
            }
            docs[w.collection]![w.id] = fields
        case .delete:
            docs[w.collection]?[w.id] = nil
        }
        // Each write gets its own second, so creation order, and with it habit colour, is the same every run.
        now = now.addingTimeInterval(1)
        publish()
    }

    private func revState(_ c: StoreCollection) -> (plaintext: Data, rev: Int64)? {
        guard let (id, fields) = docs[c]?.first else { return nil }
        let document = StoredDocument(id: id, data: fields)
        guard let envelope = document["sealed"]?.bytes, case .int(let rev)? = document["rev"],
            let plaintext = try? sealer.openFile(envelope, context: SealContext.document(c.rawValue, id))
        else { return nil }
        return (plaintext, rev)
    }

    func coachState() async throws -> CoachStateCopy? {
        revState(.coachState).map { CoachStateCopy(plaintext: $0.plaintext, rev: $0.rev) }
    }

    func applyCoachState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        guard revState(.coachState)?.rev == rev else { throw CoachStateWriteError.stale }
        try await apply(write, action: action)
    }

    func appState() async throws -> AppStateCopy? {
        revState(.appState).map { AppStateCopy(plaintext: $0.plaintext, rev: $0.rev) }
    }

    func applyAppState(_ write: DocumentWrite, basedOn rev: Int64?, action: String) async throws {
        guard revState(.appState)?.rev == rev else { throw CoachStateWriteError.stale }
        try await apply(write, action: action)
    }

    private func opened(_ d: StoredDocument, _ c: StoreCollection) -> JSONObject? {
        DocumentContent.open(d, collection: c.rawValue, sealer: sealer)
    }

    func habits() async throws -> [Habit] {
        (docs[.vices] ?? [:]).map { id, fields in
            let d = StoredDocument(id: id, data: fields)
            return Habit(id: id, document: d, opened: opened(d, .vices))
        }.sorted {
            ($0.createdAt.seconds, $0.createdAt.nanoseconds, $0.id) < ($1.createdAt.seconds, $1.createdAt.nanoseconds, $1.id)
        }
    }

    func entries() -> [Entry] {
        (docs[.activities] ?? [:]).map { id, fields in
            let d = StoredDocument(id: id, data: fields)
            return Entry(id: id, document: d, opened: opened(d, .activities))
        }.sorted {
            ($0.createdAt.seconds, $0.createdAt.nanoseconds, $0.id) < ($1.createdAt.seconds, $1.createdAt.nanoseconds, $1.id)
        }
    }

    func entry(id: String) async throws -> Entry? { entries().first { $0.id == id } }

    func hasEntries(habitID: String) async throws -> Bool { entries().contains { $0.viceID == habitID } }

    func dayNote(id: String) async throws -> DayNote? {
        docs[.dayNotes]?[id].map {
            let d = StoredDocument(id: id, data: $0)
            return DayNote(id: id, document: d, opened: opened(d, .dayNotes))
        }
    }

    func dayNotes() -> [DayNote] {
        (docs[.dayNotes] ?? [:]).map { id, fields in
            let d = StoredDocument(id: id, data: fields)
            return DayNote(id: id, document: d, opened: opened(d, .dayNotes))
        }.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
    }

    nonisolated func dayNoteStream() -> AsyncStream<Snapshot<DayNote>> {
        let (stream, continuation) = AsyncStream<Snapshot<DayNote>>.makeStream()
        let id = UUID()
        Task { await watchNotes(id, continuation) }
        continuation.onTermination = { _ in Task { await self.unwatch(id) } }
        return stream
    }

    private func watchNotes(_ id: UUID, _ sink: AsyncStream<Snapshot<DayNote>>.Continuation) {
        noteWatchers[id] = sink
        sink.yield(Snapshot(rows: dayNotes()))
    }

    func record(_ c: StoreCollection, id: String) async throws -> SealedRecord? {
        docs[c]?[id].map { SealedRecord(c, document: StoredDocument(id: id, data: $0), sealer: sealer) }
    }

    func photo(_ id: String) -> PhotoRead {
        PhotoRead.open(docs[.coachPhotos]?[id].map { StoredDocument(id: id, data: $0) }, sealer: sealer)
    }

    func records(_ c: StoreCollection, _ from: Date) -> [SealedRecord] {
        (docs[c] ?? [:]).map { SealedRecord(c, document: StoredDocument(id: $0.key, data: $0.value), sealer: sealer) }
            .filter { $0.createdAt.date >= from }
            .sorted { ($0.createdAt.seconds, $0.createdAt.nanoseconds, $0.id) < ($1.createdAt.seconds, $1.createdAt.nanoseconds, $1.id) }
    }

    nonisolated func recordStream(_ c: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        let (stream, continuation) = AsyncStream<Snapshot<SealedRecord>>.makeStream()
        let id = UUID()
        Task { await watch(id, c, from, continuation) }
        continuation.onTermination = { _ in Task { await self.unwatch(id) } }
        return stream
    }

    private func watch(_ id: UUID, _ c: StoreCollection, _ from: Date, _ sink: AsyncStream<Snapshot<SealedRecord>>.Continuation) {
        recordWatchers[id] = (c, from, sink)
        sink.yield(Snapshot(rows: records(c, from)))
    }

    // MARK: Listeners

    nonisolated func habitStream() -> AsyncStream<Snapshot<Habit>> {
        let (stream, continuation) = AsyncStream<Snapshot<Habit>>.makeStream()
        let id = UUID()
        Task { await watch(id, continuation) }
        continuation.onTermination = { _ in Task { await self.unwatch(id) } }
        return stream
    }

    nonisolated func entryStream(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> {
        let (stream, continuation) = AsyncStream<Snapshot<Entry>>.makeStream()
        let id = UUID()
        Task { await watch(id, from, to, continuation) }
        continuation.onTermination = { _ in Task { await self.unwatch(id) } }
        return stream
    }

    private func watch(_ id: UUID, _ c: AsyncStream<Snapshot<Habit>>.Continuation) async {
        habitWatchers[id] = c
        c.yield(Snapshot(rows: (try? await habits()) ?? []))
    }

    private func watch(_ id: UUID, _ from: Date, _ to: Date, _ c: AsyncStream<Snapshot<Entry>>.Continuation) {
        entryWatchers[id] = (from, to, c)
        c.yield(Snapshot(rows: entries(from, to)))
    }

    private func unwatch(_ id: UUID) {
        habitWatchers[id] = nil
        entryWatchers[id] = nil
        recordWatchers[id] = nil
        noteWatchers[id] = nil
    }

    private func entries(_ from: Date, _ to: Date) -> [Entry] {
        entries().filter { $0.createdAt.date >= from && $0.createdAt.date < to }
    }

    private func publish() {
        let all = (docs[.vices] ?? [:]).map { id, fields in
            let d = StoredDocument(id: id, data: fields)
            return Habit(id: id, document: d, opened: opened(d, .vices))
        }.sorted {
            ($0.createdAt.seconds, $0.createdAt.nanoseconds, $0.id) < ($1.createdAt.seconds, $1.createdAt.nanoseconds, $1.id)
        }
        for c in habitWatchers.values { c.yield(Snapshot(rows: all)) }
        for w in entryWatchers.values { w.sink.yield(Snapshot(rows: entries(w.from, w.to))) }
        for w in recordWatchers.values { w.sink.yield(Snapshot(rows: records(w.collection, w.from))) }
        if !noteWatchers.isEmpty {
            let notes = dayNotes()
            for sink in noteWatchers.values { sink.yield(Snapshot(rows: notes)) }
        }
    }
}

struct PreviewSource: JournalSource {
    let uid: String
    let store: PreviewStore
    var account = PreviewAccount()
    /// Nil keeps sealed device files in memory, as previews and renders want.
    var deviceFiles: URL? = nil

    /// Nil: no food shelves are read, as before M7b.
    var shelves: MemoryFoodShelves? = nil

    var journal: any Journal { store }
    var sealer: Sealer { store.sealer }
    func foodShelves() -> AsyncStream<FoodShelvesView>? { shelves?.views() }

    func habits() -> AsyncStream<Snapshot<Habit>> { store.habitStream() }
    func entries(from: Date, to: Date) -> AsyncStream<Snapshot<Entry>> { store.entryStream(from: from, to: to) }
    func records(_ collection: StoreCollection, from: Date) -> AsyncStream<Snapshot<SealedRecord>> {
        store.recordStream(collection, from: from)
    }
    func dayNotes() -> AsyncStream<Snapshot<DayNote>> { store.dayNoteStream() }
    func photo(_ doc: String) async throws -> PhotoRead { await store.photo(doc) }
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry> {
        let rows = await store.entries().filter { e in
            e.viceID == habitID
                && through.map { (e.createdAt.seconds, e.createdAt.nanoseconds) <= ($0.seconds, $0.nanoseconds) } ?? true
        }
        return Snapshot(rows: Array(rows.reversed().prefix(limit)))
    }

    func refusedChanges() -> AsyncStream<[RefusedChange]> { account.refusedChanges() }
    func dismiss(_ change: RefusedChange) async { await account.dismiss(change) }
    func recoveryKey() -> AsyncStream<RecoveryKeyFacts> { account.recoveryKey() }
    func markRecoveryKeySaved() async -> Bool { await account.markRecoveryKeySaved() }
}

/// Refused changes and the key record, held in memory for previews and renders.
actor PreviewAccount: AccountSource {
    /// A recovery key in its typed form; not any real journal's.
    static let keyText = RecoveryKeyText.format(Data((0..<16).map { UInt8($0 * 17 % 256) }))

    private var refused: [RefusedChange]
    private var key: RecoveryKeyFacts
    private var refusedSinks: [UUID: AsyncStream<[RefusedChange]>.Continuation] = [:]
    private var keySinks: [UUID: AsyncStream<RecoveryKeyFacts>.Continuation] = [:]

    init(refused: [RefusedChange] = [], key: RecoveryKeyFacts = RecoveryKeyFacts(text: PreviewAccount.keyText)) {
        self.refused = refused
        self.key = key
    }

    nonisolated func refusedChanges() -> AsyncStream<[RefusedChange]> {
        let (stream, continuation) = AsyncStream<[RefusedChange]>.makeStream()
        let id = UUID()
        Task { await self.watch(id, continuation) }
        continuation.onTermination = { _ in Task { await self.unwatch(id) } }
        return stream
    }

    nonisolated func recoveryKey() -> AsyncStream<RecoveryKeyFacts> {
        let (stream, continuation) = AsyncStream<RecoveryKeyFacts>.makeStream()
        let id = UUID()
        Task { await self.watch(id, continuation) }
        continuation.onTermination = { _ in Task { await self.unwatch(id) } }
        return stream
    }

    func dismiss(_ change: RefusedChange) {
        refused.removeAll { $0.id == change.id }
        for sink in refusedSinks.values { sink.yield(refused) }
    }

    func markRecoveryKeySaved() -> Bool {
        key.savedAt = PreviewJournal.now
        for sink in keySinks.values { sink.yield(key) }
        return true
    }

    private func watch(_ id: UUID, _ sink: AsyncStream<[RefusedChange]>.Continuation) {
        refusedSinks[id] = sink
        sink.yield(refused)
    }

    private func watch(_ id: UUID, _ sink: AsyncStream<RecoveryKeyFacts>.Continuation) {
        keySinks[id] = sink
        sink.yield(key)
    }

    private func unwatch(_ id: UUID) {
        refusedSinks[id] = nil
        keySinks[id] = nil
    }
}

/// A backend that never signs anyone in: for `AppModel(preview:journal:)`.
struct PreviewBackend: Backend {
    func people() -> AsyncStream<Person?> { AsyncStream { $0.finish() } }
    func signIn(email: String, password: String) async -> SignInFailure? { .offline }
    func createAccount(email: String, password: String) async -> SignInFailure? { .offline }
    func signInWithApple(idToken: String, rawNonce: String, fullName: PersonNameComponents?) async -> SignInFailure? {
        .offline
    }
    func keyStates(uid: String, newJournalConfirmed: Bool) -> AsyncStream<KeyState> { AsyncStream { $0.finish() } }
    func unlock(uid: String, record: KeyRecord, recoveryKey: RecoveryKey) throws -> StoredKey? { nil }
    func startNewJournal(uid: String, replacing record: KeyRecord) async throws -> StoredKey {
        throw KeyDirectoryError.unavailable
    }
    func open(uid: String, key: StoredKey) throws -> any JournalSource { throw KeyDirectoryError.unavailable }
    func signOut(_ source: (any JournalSource)?, discardUnsynced: Bool) async -> SignOutFailure? { nil }
    func sendVerificationEmail() async -> Bool { true }
    func reloadPerson() async -> Person? { nil }
    var account: (any AccountBackend)? { PreviewAccountBackend() }
}

/// The journals previews and renders draw from. The same seed gives the same journal every time: Thursday
/// 10 December 2026, 09:12 in London, as the prototype.
enum PreviewJournal {
    enum Seed: Sendable {
        /// Coffee, Wine and Vape; five entries this morning, two glasses of wine last night, and four vapes by 09:00
        /// on each of the 8 Thursdays before.
        case threeHabits
        /// The same habits with nothing logged today.
        case emptyDay
        /// No habits yet.
        case firstRun
        /// Coffee, Wine and Vape with nothing ever logged: "Log your first one."
        case noEntries
        /// `threeHabits`, with a vape on each of the 7 days before yesterday and none yesterday (yesterday's gap),
        /// an urge 20 minutes old whose "Ask me in 15 minutes?" was accepted, a check-in open since 08:50, an
        /// unverified email and no saved recovery key: the walk-through is due.
        case needsDue
        /// `threeHabits`, with today's mood, urge, weight, workout and note, and yesterday saved as clean.
        case fullDay
        /// `threeHabits`, with a training profile (three mornings a week, entered at programme week 5) and a
        /// breakfast logged: Training and Food are both in the bar.
        case switchBuild
        /// `fullDay` over fourteen months (`HistorySeed`): Coffee with its caffeine, Wine with a strength and a
        /// price, wine after midnight on Sundays, notes, and moods across the last three weeks.
        case longHistory
        /// `switchBuild` in a household of two with a child: this week's dinners, a kitchen, a shop logged and a
        /// hand-added shopping line (`MealWeekSeed`).
        case mealWeek
        /// `mealWeek` for a person alone: the same shelves in their own account.
        case mealWeekAlone
    }

    static var today: DayKey { DayModel(timeZone: timeZone).day(containing: now) }

    /// The check-in the `needsDue` seed has open.
    static let checkInPromptID = "preview-check-in"

    static let uid = "preview-person"
    static let timeZone = TimeZone(identifier: "Europe/London")!
    static let locale = Locale(identifier: "en_GB")
    static let now = Date(timeIntervalSince1970: 1_796_893_920)

    /// A loaded journal. Changes made to it go through the same actions and Undo as the real one.
    /// `wrap` stands between the journal and the preview's source: a test's flaky server.
    @MainActor static func model(
        _ seed: Seed = .threeHabits, running: Bool = false, wrap: (PreviewSource) -> any JournalSource = { $0 }
    ) async -> JournalModel {
        let opened = running ? Date() : nil
        let clock: @Sendable () -> Date = { opened.map { now.addingTimeInterval(Date().timeIntervalSince($0)) } ?? now }
        let sealer = try! Sealer(key: Data(repeating: 7, count: 32))
        let store = PreviewStore(
            sealer: sealer, start: now.addingTimeInterval(-Double(seed == .longHistory ? HistorySeed.days : 60) * 86400))
        let runner = ActionRunner(journal: store, sealer: sealer)
        let ctx = ActionContext(person: uid, locale: locale, timeZone: timeZone, now: now, via: .sheet)
        if seed != .firstRun {
            for (name, label, one) in [("Coffee", "cups", "cup"), ("Wine", "glasses", "glass"), ("Vape", "vapes", "vape")] {
                var input = HabitCreate.Input(name: name, unit: "item", unitLabel: label, unitSingular: one)
                if seed == .longHistory, name == "Coffee" {
                    input.category = "caffeine"
                    input.strength = StrengthInput(unit: "mg", caffeineMg: 95)
                }
                if seed == .longHistory, name == "Wine" {
                    input.category = "alcohol"
                    input.costPerUnit = 6.5
                    input.currency = "GBP"
                    input.strength = StrengthInput(unit: "ukUnit", servingMl: 175, abv: 13)
                }
                let made = try? await runner.run(HabitCreate.self, input, ctx: ctx, confirmed: true)
                assert(made?.outcome == .applied, "preview seed: \(name) \(String(describing: made))")
            }
            let ids = Dictionary(
                uniqueKeysWithValues: ((try? await store.habits()) ?? []).map { ($0.name, $0.id) })
            var logs: [(String, Double, Date)] =
                seed == .noEntries ? [] : [("Wine", 2, now.addingTimeInterval(-12.2 * 3600))]
            if seed != .emptyDay && seed != .noEntries {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = timeZone
                // By wall clock, since October's Thursdays are in summer time.
                for week in 1...8 {
                    let thursday = calendar.date(byAdding: .day, value: -7 * week, to: now)!
                    for minutes in [-112, -77, -42, -12] {
                        logs.append(("Vape", 1, calendar.date(byAdding: .minute, value: minutes, to: thursday)!))
                    }
                }
                let morning: [(String, Double, TimeInterval)] = [
                    ("Coffee", 1, -120 * 60), ("Vape", 1, -96 * 60), ("Vape", 1, -66 * 60), ("Coffee", 1, -36 * 60),
                    ("Vape", 1, -18 * 60),
                ]
                logs += morning.map { ($0.0, $0.1, now.addingTimeInterval($0.2)) }
            }
            for (name, quantity, at) in logs {
                let logged = try? await runner.run(
                    EntryLog.self, .init(habitId: ids[name] ?? "", quantity: quantity, at: at),
                    ctx: ctx, confirmed: true)
                assert(logged?.outcome == .applied, "preview seed: \(name) \(String(describing: logged))")
            }
        }
        if seed == .needsDue {
            let ids = Dictionary(uniqueKeysWithValues: ((try? await store.habits()) ?? []).map { ($0.name, $0.id) })
            for day in 2...8 {
                _ = try? await runner.run(
                    EntryLog.self, .init(habitId: ids["Vape"] ?? "", quantity: 1, at: now.addingTimeInterval(-Double(day) * 86400)),
                    ctx: ctx, confirmed: true)
            }
            _ = try? await runner.run(
                UrgeLog.self, .init(habitId: ids["Vape"] ?? "", level: 4, at: now.addingTimeInterval(-20 * 60)), ctx: ctx)
        }
        if seed == .longHistory {
            let all = (try? await store.habits()) ?? []
            let ids = ["Coffee", "Wine", "Vape"].compactMap { name in all.first { $0.name == name }?.id }
            for write in HistorySeed.writes(uid: uid, habits: ids, now: now, timeZone: timeZone, sealer: sealer) {
                try? await store.apply(write, action: "seed")
            }
            let moods: [(String, String, Int64, Double, String?)] = [
                ("fear", "anxious", 4, 1.5, "Review tomorrow. Can't switch off."), ("fear", "anxious", 3, 3.4, nil),
                ("joy", "content", 3, 4.6, nil), ("sadness", "sad", 2, 6.4, "Nothing wrong, just flat."),
                ("fear", "anxious", 4, 8.5, nil), ("joy", "content", 4, 11.6, nil), ("fear", "worried", 3, 13.4, nil),
                ("anger", "irritable", 3, 17.5, nil), ("joy", "content", 3, 20.6, nil),
            ]
            for (family, word, strength, daysBack, note) in moods {
                _ = try? await runner.run(
                    MoodNew.self,
                    .init(family: family, word: word, strength: strength, note: note, at: now.addingTimeInterval(-daysBack * 86400)),
                    ctx: ctx)
            }
            for (back, text) in [(3, "Slept badly. Two coffees before nine."), (9, "Good run this morning."), (40, "Manager moved the deadline again.")] {
                _ = try? await runner.run(DayNoteSet.self, .init(day: ctx.today.adding(days: -back).text, text: text), ctx: ctx)
            }
        }
        if seed == .fullDay || seed == .longHistory {
            let ids = Dictionary(uniqueKeysWithValues: ((try? await store.habits()) ?? []).map { ($0.name, $0.id) })
            _ = try? await runner.run(
                MoodNew.self, .init(family: "joy", word: "content", strength: 4, at: now.addingTimeInterval(-50 * 60)), ctx: ctx)
            _ = try? await runner.run(
                UrgeLog.self, .init(habitId: ids["Vape"] ?? "", level: 3, at: now.addingTimeInterval(-70 * 60)), ctx: ctx)
            _ = try? await runner.run(WeightLog.self, .init(value: 82.4, unit: .kilograms, at: now.addingTimeInterval(-110 * 60)), ctx: ctx)
            _ = try? await runner.run(
                WorkoutLog.self, .init(kind: "run", start: now.addingTimeInterval(-150 * 60), minutes: 30, distanceM: 5000),
                ctx: ctx, confirmed: true)
            _ = try? await runner.run(DayNoteSet.self, .init(day: ctx.today.text, text: "Slept badly, early start."), ctx: ctx)
            _ = try? await runner.run(DayMarkClean.self, .init(day: ctx.today.adding(days: -1).text, habitIds: [ids["Coffee"] ?? ""]), ctx: ctx)
        }
        var shelves: MemoryFoodShelves?
        if seed == .mealWeek || seed == .mealWeekAlone {
            let home: ShelfHome = seed == .mealWeek ? .household(hid: MealWeekSeed.hid, members: [uid, MealWeekSeed.partner]) : .own(uid: uid)
            let made = MemoryFoodShelves(home: home, docs: MealWeekSeed.docs(home: home, today: today, now: now))
            await store.use(made)
            shelves = made
        }
        if seed == .switchBuild || seed == .mealWeek || seed == .mealWeekAlone {
            for write in SwitchSeed.writes(uid: uid, day: today, now: now, sealer: sealer) {
                try? await store.apply(write, action: "seed")
            }
        }
        let model = JournalModel(
            source: wrap(PreviewSource(uid: uid, store: store, shelves: shelves)), clock: clock,
            timeZone: timeZone, locale: locale)
        if seed == .needsDue {
            model.account = AccountFacts(emailVerified: false)
            model.checkInFacts = CheckInFacts(moments: [CheckInMoment(id: checkInPromptID, at: now.addingTimeInterval(-22 * 60))])
        } else {
            model.account = AccountFacts(
                emailVerified: true, recoveryKeySavedAt: now.addingTimeInterval(-30 * 86400),
                lastBackupAt: now.addingTimeInterval(-86400))
        }
        await model.firstLoad()
        await model.recordsLoaded()
        if let shelves {
            model.foodShelves = await shelves.view
            model.weighInWeekday = today.weekdayIndex
        }
        if seed == .needsDue { model.urgeFollowUps = Set(model.urges.map(\.id)) }
        return model
    }
}

/// Draws `content` over a seeded journal in a held session phase, with everything a screen reads in the
/// environment: `#Preview { Previewed { TodayScreen() } }`.
struct Previewed<Content: View>: View {
    let seed: PreviewJournal.Seed
    let phase: AppModel.Phase
    let content: () -> Content
    @State private var app: AppModel?

    init(_ seed: PreviewJournal.Seed = .threeHabits, phase: AppModel.Phase = .ready, @ViewBuilder content: @escaping () -> Content) {
        self.seed = seed
        self.phase = phase
        self.content = content
    }

    var body: some View {
        ZStack {
            if let app, let journal = app.journal {
                content().session(app, journal)
            }
        }
        .themed()
        .task { app = AppModel(preview: phase, journal: await PreviewJournal.model(seed)) }
    }
}
