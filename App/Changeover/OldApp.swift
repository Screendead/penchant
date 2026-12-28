import Actions
import Engine
import Foundation
import Store
import Wire

/// What the older, Flutter Penchant left on this phone, which this app takes over when it is installed over it. Its
/// preferences lie in the same defaults under `flutter.<key>`. Nothing of it is changed or deleted, so going back to
/// it finds everything as it was.
@MainActor struct OldApp {
    let defaults: UserDefaults
    /// Where its files are.
    var files = URL.applicationSupportDirectory

    nonisolated static let lockKey = "flutter.appLock"

    private func value(_ key: String) -> Any? { defaults.object(forKey: "flutter." + key) }
    private func text(_ key: String) -> String? { value(key) as? String }
    private func on(_ key: String) -> Bool? { value(key) as? Bool }
    private func whole(_ key: String) -> Int? { value(key) as? Int }
    private func date(_ key: String) -> Date? { whole(key).map { Date(timeIntervalSince1970: Double($0) / 1000) } }

    /// Whether it ever ran here: it keeps something from its first launch on.
    var wasHere: Bool { defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("flutter.") } }

    // MARK: Settings

    static func takenKey(_ uid: String) -> String { "changeover.\(uid)" }

    /// The settings it kept, in this app's words. An absent key is that app's default, which is this app's too.
    func settings(_ uid: String) -> [SettingKey: SettingValue] {
        var out: [SettingKey: SettingValue] = [:]
        if let theme = text("theme") { out[.theme] = .name(theme) }
        if let motion = text("reduceMotion").flatMap(MotionChoice.init) { out[.reduceMotion] = .name(motion.rawValue) }
        if on("checkIns.enabled") == true {
            let pace: CheckInPace = switch text("checkIns.frequency") {
            case "once": .once
            case "hourly": .hourly
            default: .three
            }
            out[.checkInPace] = .name(pace.rawValue)
        }
        if let start = whole("checkIns.start"), let end = whole("checkIns.end"), end - start >= CheckInSchedule.shortestWindow {
            out[.checkInWindowStart] = .number(start)
            out[.checkInWindowEnd] = .number(end)
        }
        switch text("moodPrompts.atEntries") {
        case "everyTime": out[.moodPrompts] = .name(MoodPromptPace.always.rawValue)
        case "never": out[.moodPrompts] = .name(MoodPromptPace.never.rawValue)
        default: break
        }
        if on("preview.inYourSystem") == true { out[.stillInYouOnToday] = .on(true) }
        if on("urge.checkIn") == true { out[.stillThereReminders] = .on(true) }
        if let json = text("weighInNotice.\(uid)"),
            let kept = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        {
            let day = kept["weekday"] as? Int ?? 1, minute = kept["minute"] as? Int ?? 8 * 60
            out[.weighInDay] = .number(kept["on"] as? Bool == false ? 0 : (1...7).contains(day) ? day : 1)
            if (0..<1440).contains(minute) { out[.weighInTime] = .number(minute) }
        }
        return out
    }

    /// Takes over for this person, before their journal opens, each setting made over there since this app last looked:
    /// all of them the first time, and after a spell back on the older app what was changed in it. The rest stay as
    /// chosen here.
    func takeSettings(_ uid: String) {
        guard wasHere else { return }
        var theirs = Dictionary(uniqueKeysWithValues: settings(uid).map { ($0.key.rawValue, $0.value) })
        theirs["appearance"] = text("appearance").map(SettingValue.name)
        let mood = "mood"
        theirs[mood] = on("preview.mood").map(SettingValue.on)
        let key = Self.takenKey(uid)
        let seen = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([String: SettingValue].self, from: $0) } ?? [:]
        if theirs != seen {
            var new = theirs.filter { seen[$0.key] != $0.value }
            if case .on(let on)? = new.removeValue(forKey: mood) { defaults.set(on, forKey: JournalModel.moodKey(uid)) }
            SettingsModel.take(new, for: uid, in: defaults)
            defaults.set(try? JSONEncoder().encode(theirs), forKey: key)
        }
        if defaults.object(forKey: JournalModel.moodKey(uid)) == nil { defaults.set(false, forKey: JournalModel.moodKey(uid)) }
        if let saved = date("backup.savedAt.\(uid)"), saved > BackupDates.saved(uid, defaults) ?? .distantPast {
            BackupDates.setSaved(saved, uid, defaults)
        }
        if let put = date("backup.offerDismissedAt.\(uid)"), put > BackupDates.dismissed(uid, defaults) ?? .distantPast {
            BackupDates.setDismissed(put, uid, defaults)
        }
    }

    /// The older app had one switch for a session's notices, kept in the training profile, which nothing here turns: off
    /// there, both of this app's go off with it once and can be turned on again.
    static func takeTrainingNotices(_ journal: JournalModel, _ settings: SettingsModel) {
        guard let profile = journal.trainingProfile, let defaults = journal.defaults else { return }
        let key = "changeover.training.\(journal.uid)"
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        guard !profile.notify else { return }
        let untouched = [SettingKey.sessionReminders, .morningChecks].filter { settings.values[$0] == nil }
        settings.set(Dictionary(uniqueKeysWithValues: untouched.map { ($0, .on(false)) }))
    }

    /// iOS keeps what was allowed in Health under the app's id, which both share: every kind it asked for on one sheet
    /// counts as asked here. `HealthSource.access` still checks each kind with the system.
    func takeHealth(_ journal: JournalModel) {
        guard on("healthConnected") == true, let asked = journal.healthFiles.asked, asked.read([String].self) == nil,
            !asked.heldByLock
        else { return }
        asked.write(HealthTopic.allCases.map(\.rawValue).sorted())
    }

    // MARK: Sealed files

    /// `Application Support/sealed/<the uid in base64url>`, kept out of the way of this app's own folder.
    func folder(_ uid: String) -> URL {
        let name = Data(uid.utf8).base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        return files.appending(path: "sealed").appending(path: name)
    }

    /// The bytes of one of its sealed files, when it was written since it was last taken. Marked taken by `took`.
    private func opened(_ name: String, _ journal: JournalModel) -> (bytes: Data, took: () -> Void)? {
        guard let sealer = journal.deviceFile(.letters)?.sealer else { return nil }
        let url = folder(journal.uid).appending(path: name), mark = "changeover.\(name).\(journal.uid)"
        guard let written = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
            defaults.object(forKey: mark) as? Date != written, let envelope = try? Data(contentsOf: url),
            let bytes = try? sealer.openFile(envelope, context: SealContext.deviceFile(uid: journal.uid, name: name))
        else { return nil }
        return (bytes, { defaults.set(written, forKey: mark) })
    }

    /// Its letters, beside this app's own. One deleted here since it was taken stays deleted.
    func takeLetters(_ journal: JournalModel) {
        guard let file = journal.deviceFile(.letters), !file.heldByLock, let old = opened("letters", journal) else { return }
        let key = "changeover.letterIDs.\(journal.uid)"
        let known = Set(defaults.stringArray(forKey: key) ?? [])
        let theirs = LettersFile.read(old.bytes)
        let mine = LettersFile.read(file.read())
        let new = theirs.filter { letter in !known.contains(letter.id) && !mine.contains { $0.id == letter.id } }
        if !new.isEmpty { file.write(LettersFile.payload((mine + new).sorted { $0.writtenAtMs > $1.writtenAtMs })) }
        defaults.set(known.union(theirs.map(\.id)).sorted(), forKey: key)
        old.took()
    }

    /// Its weekly guesses, into the journal. A week's guess already made here for the same habit stays.
    func takeGuesses(_ journal: JournalModel) async {
        guard let old = opened("call-it", journal) else { return }
        let weeks = Self.guesses(old.bytes, days: journal.days)
        if !weeks.isEmpty {
            let receipt = try? await journal.runner.run(
                CallItTakeOver.self, .init(weeks: weeks), ctx: journal.context(via: .sheet), confirmed: true)
            guard receipt?.outcome == .applied else { return }
            journal.refreshWhole(receipt?.refs ?? [])
        }
        old.took()
    }

    static func guesses(_ bytes: Data, days: DayModel) -> [CallItTakeOver.Week] {
        CallItFile.read(bytes, zone: days.timeZone).compactMap { call in
            guard let week = DayKey(parsing: call.weekStart), week == week.monday else { return nil }
            let made = days.day(containing: Date(timeIntervalSince1970: Double(call.madeAtMicros) / 1_000_000))
            let guesses = call.items.compactMap { item -> CallItTakeOver.Guess? in
                guard let lo = item.lo.number, let mid = item.mid.number, let hi = item.hi.number else { return nil }
                return .init(habitId: item.id, low: Int64(lo.rounded()), high: Int64(hi.rounded()), mid: Int64(mid.rounded()))
            }
            return guesses.isEmpty ? nil : .init(week: week.text, madeOn: made.text, guesses: guesses)
        }
    }

    // MARK: Taps not yet logged

    /// Logs the taps on its widgets, its controls and the Watch that it had not yet written, each once, under the id
    /// they were queued with. The queue file stays as it is.
    func takeQueue(_ journal: JournalModel, from folder: URL?) async {
        guard let url = folder?.appending(path: "log-queue.json"), let data = try? Data(contentsOf: url) else { return }
        let key = "changeover.queue.\(journal.uid)"
        var done = Set(defaults.stringArray(forKey: key) ?? [])
        let queue = QueuedLog.ready(
            QueuedLog.decodeAll(data), uid: journal.uid, nowMs: Int64(journal.clock().timeIntervalSince1970 * 1000))
        for log in queue.ready where !done.contains(log.key) {
            let via: LoggedVia = log.via == QueuedLog.viaWatch ? .watch : .widget
            let there = await journal.entry(byID: log.id) != nil
            var receipt: ActionReceipt?
            switch log.op {
            case .log where !there:
                let at = min(Date(timeIntervalSince1970: log.createdAt / 1000), journal.clock())
                var ctx = journal.context(via: via)
                ctx.newID = { log.id }
                receipt = try? await journal.runner.run(
                    EntryLog.self, .init(habitId: log.viceID, quantity: 1, at: at), ctx: ctx, confirmed: true)
                if receipt == nil { continue }
            case .delete where there:
                receipt = try? await journal.runner.run(EntryDelete.self, .init(entryId: log.id), ctx: journal.context(via: via), confirmed: true)
                if receipt == nil { continue }
            default: break
            }
            journal.refreshWhole(receipt?.refs ?? [])
            done.insert(log.key)
        }
        defaults.set(done.sorted(), forKey: key)
    }
}

/// When a backup was last saved from this phone, and when its offer was last put away.
enum BackupDates {
    static func saved(_ uid: String, _ defaults: UserDefaults = .standard) -> Date? { defaults.object(forKey: "backup.savedAt.\(uid)") as? Date }
    static func setSaved(_ at: Date, _ uid: String, _ defaults: UserDefaults = .standard) { defaults.set(at, forKey: "backup.savedAt.\(uid)") }
    static func dismissed(_ uid: String, _ defaults: UserDefaults = .standard) -> Date? {
        defaults.object(forKey: "backup.offerDismissedAt.\(uid)") as? Date
    }
    static func setDismissed(_ at: Date, _ uid: String, _ defaults: UserDefaults = .standard) {
        defaults.set(at, forKey: "backup.offerDismissedAt.\(uid)")
    }
}

extension JournalModel {
    /// When a backup was last saved here.
    var backupSavedAt: Date? { defaults.flatMap { BackupDates.saved(uid, $0) } }

    /// The backup's offer counts a month from the last one saved here, or from the last time it was put away.
    func readBackupDates() {
        guard let defaults else { return }
        account.lastBackupAt = [BackupDates.saved(uid, defaults), BackupDates.dismissed(uid, defaults)].compactMap { $0 }.max()
    }

    func backupSaved() {
        if let defaults { BackupDates.setSaved(clock(), uid, defaults) }
        readBackupDates()
    }
}

extension OldApp {
    /// What a tap on one of its notifications opens here. `action`: the button pressed, if one was.
    nonisolated static func tap(payload: String?, action: String, id: String) -> NotificationTap? {
        func after(_ prefix: String) -> String? {
            guard let payload, payload.hasPrefix(prefix), payload.count > prefix.count else { return nil }
            return String(payload.dropFirst(prefix.count))
        }
        if let urge = after("urge:") {
            let outcomes: [String: UrgeOutcome] = ["urge-passed": .passed, "urge-still-there": .stillThere, "urge-had-one": .hadOne]
            return NotificationTap(id: urge, kind: .stillThere, outcome: outcomes[action])
        }
        if let parts = after("check-in:")?.split(separator: ":"), parts.count == 2, let ms = Double(parts[1]) {
            let answer = action.hasPrefix("check-in-") ? Int(action.dropFirst("check-in-".count)) : nil
            return NotificationTap(
                id: String(parts[0]), kind: .checkIn, answer: answer, askedAt: Date(timeIntervalSince1970: ms / 1000))
        }
        if let log = after("train-check:") { return NotificationTap(id: log, kind: .morningCheck) }
        if after("train:") != nil { return NotificationTap(id: id, kind: .training) }
        if after("coach:") != nil || payload == "train-reask" { return NotificationTap(id: id, kind: .coachCheckIn) }
        if payload == "train-weigh-in" { return action == "weigh-in-later" ? nil : NotificationTap(id: id, kind: .weighIn) }
        if payload == "weekly-review" { return NotificationTap(id: id, kind: .week) }
        if let day = after("heavy-day:") { return NotificationTap(id: String(day.prefix(10)), kind: .dayNote) }
        return action == "log" ? NotificationTap(id: id, kind: .log) : nil
    }
}
