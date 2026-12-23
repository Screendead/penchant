import Engine
import Foundation
import Store

/// What a weekly card reads: the week and the six before it, every urge and mood log of the week, and the training
/// record. Counted in evenings, as History counts, so the card and Trends agree about a drink after midnight.
@MainActor enum WeekReads {
    /// Every day the review counts from: the card's six weeks before, each week guessed at, and what a guess's line and
    /// the practice round look back on.
    static func days(for week: DayKey, calls: [WeekCalls], journal: JournalModel) async -> JournalDays {
        let line = journal.today.monday.adding(days: -7 * CallIt.lineWeeks)
        let first = ([week.adding(days: -42), line] + calls.compactMap { DayKey(parsing: $0.week) }).min()!
        return days(await journal.entries(from: first), journal: journal)
    }

    static func card(_ week: DayKey, days: JournalDays, journal: JournalModel, skipped: Bool) async -> WeeklyCard {
        let urges = await journal.allRecords(.urges).compactMap(\.urge)
        let moods = moodWords(week, records: await journal.allRecords(.moods), journal: journal)
        var training: WeeklyCard.Training?
        if journal.chosen.contains(.training) {
            let record = journal.record(await journal.everySessionLog())
            training = WeeklyCard.Training(statuses: record.statuses, keptWeeks: record.keptWeeks, week: week)
        }
        return WeeklyCard(
            week: week, journal: days, urges: Self.urges(urges), moodWords: moods,
            training: training, skipped: skipped)
    }

    static func days(_ entries: [Entry], journal: JournalModel) -> JournalDays {
        JournalDays(
            dayModel: journal.days, habits: journal.habits.map(HabitInfo.init(habit:)),
            uses: entries.map(HabitUse.init(entry:)), counting: .evening)
    }

    static func urges(_ urges: [Urge]) -> [UrgeMoment] {
        urges.filter { !$0.locked }.map { u in
            let outcome: UrgeMoment.Outcome = switch u.content.outcome {
            case .passed: .passed
            case .hadOne: .hadOne
            case .stillThere, nil: .unknown
            }
            return UrgeMoment(habitID: u.viceID, at: u.createdAt.date, strength: Int(u.content.strength ?? 0), outcome: outcome)
        }
    }

    /// Each feeling named in the week's mood logs, by its word; "Can't say" and a locked log name none.
    static func moodWords(_ week: DayKey, records: [SealedRecord], journal: JournalModel) -> [String] {
        let vocabulary = MoodVocabulary.shared
        let end = week.adding(days: 6)
        var words: [String] = []
        for record in records {
            guard let mood = record.mood, case .log(let log)? = mood.content, !log.cantSay else { continue }
            let described = log.span == .today ? log.day.flatMap(DayKey.init(parsing:)) : nil
            let day = described ?? journal.days.day(containing: mood.createdAt.date)
            guard day >= week, day <= end else { continue }
            for f in log.feelings { words.append(vocabulary.label(word: f.word, family: f.family)) }
        }
        return words
    }
}
