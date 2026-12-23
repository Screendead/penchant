import Engine
import Foundation
import Store

/// What the Needs engine and Today's line read about training: today's and owed sessions with their state, from
/// the profile, the logs and the coach's weeks.
@MainActor enum TrainingNeeds {
    /// The session Need kinds whose pages are built; a kind joins the walk-through once it is here.
    static let builtKinds: Set<NeedKind> = [.todaysSession, .sessionFeedback, .nextMorningCheck]

    /// Today's sessions not yet logged, by their ref; and sessions logged in the last 48 hours, by log id, which
    /// the feedback and next-morning pages open.
    static func sessions(_ journal: JournalModel) -> [SessionFact] {
        let now = journal.clock()
        let today = journal.today
        var out: [SessionFact] = journal.scheduled(count: 1).map {
            SessionFact(id: $0.ref ?? $0.plan.key, title: $0.plan.title, minutes: $0.plan.minutes, day: today, at: $0.at)
        }
        for log in journal.sessionLogs where log.outcome != .skipped {
            guard let ms = log.loggedAtMs, let day = DayKey(parsing: log.plannedFor) else { continue }
            let doneAt = Date(timeIntervalSince1970: Double(ms) / 1000)
            guard now.timeIntervalSince(doneAt) < 48 * 3600 else { continue }
            out.append(
                SessionFact(
                    id: log.id, title: log.served?.spec.title ?? "Session", minutes: log.served?.minutes ?? 0, day: day,
                    doneAt: doneAt, feedbackSaved: log.feedback != nil, morningCheckAnswered: log.feltNextDay != nil))
        }
        return out
    }

    static func doneToday(_ journal: JournalModel) -> Bool {
        let today = journal.today.text
        return journal.sessionLogs.contains { $0.plannedFor == today && $0.outcome != .skipped }
    }

    static func next(_ journal: JournalModel) -> ScheduledMoment? {
        journal.needs.nextUp.first { $0.kind == .session }
    }
}

extension JournalModel {
    /// The next `count` days' sessions from today, today's eased by readiness unless the coach wrote them.
    func scheduled(count: Int = 7) -> [ScheduledSession] {
        guard let profile = trainingProfile else { return [] }
        let state = coachState
        return upcoming(
            profile: profile, logs: sessionLogs, readiness: readiness, now: clock(), count: count, days: days,
            authored: state.weeks, coachRuns: state.runsPlan)
    }

    var trainingHeadline: PlanHeadline? {
        trainingProfile.flatMap {
            planHeadline(profile: $0, state: coachState, logs: sessionLogs, now: clock(), days: days)
        }
    }

    /// This morning's readiness from the sealed `health-daily` file and last evening's drinks; `.unknown` (go)
    /// without Health. HRV is the day's mean SDNN: the file keeps no in-bed samples.
    var readiness: Readiness {
        guard let file = healthFiles.daily, let daily = file.read(HealthDaily.self) else { return .unknown }
        var inputs = RecoveryInputs()
        for (key, values) in daily.days {
            guard let day = DayKey(parsing: key) else { continue }
            if let v = values["heartRateVariabilitySDNN"] { inputs.hrv.append((day, v)) }
            if let v = values["restingHeartRate"] { inputs.restingHr.append((day, v)) }
        }
        inputs.hrv.sort { $0.day < $1.day }
        inputs.restingHr.sort { $0.day < $1.day }
        let today = self.today
        let night = daily.days[today.text]
        inputs.sleepHoursLastNight = night?["sleepAsleep"].map { $0 / 60 }
        inputs.alcoholGramsLastEvening = alcoholGramsLastEvening(onsetMinutes: night?["sleepOnset"])
        inputs.bodyKg = trainingProfile?.bodyKg
        return readinessFrom(inputs, today: today)
    }

    /// Grams of alcohol from 12:00 yesterday to last night's sleep onset (now without one), from habits with an
    /// alcohol strength; nil when there is no such habit.
    private func alcoholGramsLastEvening(onsetMinutes: Double?) -> Double? {
        var grams: [String: FigureStrength] = [:]
        for habit in habits {
            guard let s = habit.strength, s.unit != .mg, let serving = s.servingMl else { continue }
            grams[habit.id] = FigureStrength(unit: .grams, servingMl: serving, abv: s.abv)
        }
        guard !grams.isEmpty else { return nil }
        let from = days.start(of: today.adding(days: -1)).addingTimeInterval(12 * 3600)
        let bedtime = onsetMinutes.map { from.addingTimeInterval($0.rounded() * 60) }
        var total = 0.0
        for entry in entries {
            guard let strength = grams[entry.viceID] else { continue }
            let use = HabitUse(entry: entry)
            guard use.at >= from, bedtime.map({ use.at < $0 }) ?? true else { continue }
            total += strength.of(use) ?? 0
        }
        return total
    }

    /// Closed sessions still owed: not kept, made up, excused or written off.
    var owedSessions: [LedgerEntry] {
        let index = LogIndex(sessionLogs.compactMap(\.fact))
        return coachState.ledger.filter { entryStatus($0, index) == .owed }
    }

    /// The ledger's verdict on each closed session, by ref.
    var ledgerStatus: [SessionRef: EntryStatus] {
        let index = LogIndex(sessionLogs.compactMap(\.fact))
        return Dictionary(coachState.ledger.map { ($0.ref, entryStatus($0, index)) }, uniquingKeysWith: { _, b in b })
    }
}

extension SessionLog {
    var fact: LogFact? {
        guard let day = DayKey(parsing: plannedFor) else { return nil }
        return LogFact(
            day: day, key: sessionKey, outcome: outcome, ref: SessionRef.parse(ref.map(JSONValue.string)),
            makesUp: SessionRef.parse(makesUp.map(JSONValue.string)))
    }
}
