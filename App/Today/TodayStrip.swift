import Engine
import Kit
import Store
import SwiftUI

/// Today's strip lines that M6 owns (`today-and-needs.md` section 3, ranks 3, 3b, 4, 6 and 7): one line, the
/// highest rank that applies, and a tap opens what explains it. Every figure comes from the engine.
struct StripLine: Hashable {
    enum Opens: Hashable {
        case patterns(habitID: String?)
        case habit(String)
        case week(DayKey)
        case year(Int)
    }

    let words: String
    /// "Description, not a finding" under a description; nil otherwise.
    let label: String?
    let opens: Opens

    /// The days the plain comparison looks back over.
    static let comparisonDays = 7

    @MainActor static func choose(_ journal: JournalModel, _ models: ModelOutputs) -> StripLine? {
        if let week = models.weeklyCardReady {
            return StripLine(words: "Your week is ready", label: nil, opens: .week(week))
        }
        if let line = comparison(journal) { return line }
        // A description takes rank 4 only as a fallback, so it never keeps the year off the strip in season.
        if let year = models.yearReady {
            return StripLine(words: "Your \(year) is ready", label: nil, opens: .year(year))
        }
        if let line = description(journal, models.report) { return line }
        return nil
    }

    @MainActor static func comparison(_ journal: JournalModel) -> StripLine? { journal.derived.stripComparison.value }

    /// The habit furthest from its usual over the last week, when any is outside its usual band. It counts evenings, as
    /// the habit page it opens does. The week that is judged ends yesterday, so a day half over never reads as less; the
    /// one in the words ends today, so they never disagree with the tile above them.
    @MainActor static func compare(_ journal: JournalModel) -> StripLine? {
        let days = journal.derived.eveningDays.value
        let first = journal.today.adding(days: 1 - comparisonDays)
        let finished = first.adding(days: -1)...journal.today.adding(days: -1)
        var best: (habit: Habit, usual: Double, gap: Double)?
        for habit in journal.activeHabits where !habit.locked {
            let judged = days.plainComparison(habit.id, span: finished)
            guard let band = judged.band, band != .aboutUsual, let usual = judged.usualPerDay,
                days.plainComparison(habit.id, span: first...journal.today).band?.above == band.above
            else { continue }
            let gap: Double = abs(judged.perDay - usual) / max(usual, 0.5)
            if best.map({ gap > $0.gap }) ?? true { best = (habit, usual, gap) }
        }
        guard let best else { return nil }
        let total = days.total(best.habit.id, from: first, through: journal.today)
        let had = total == 0 ? "No \(best.habit.name)" : WeekWords.phrase(total, best.habit, journal: journal)
        return StripLine(
            words: "\(had) in 7 days. Usually \(WeekWords.usual(best.usual * 7)).", label: nil, opens: .habit(best.habit.id))
    }

    /// One description, a different one each day, when no habit is outside its usual band.
    @MainActor static func description(_ journal: JournalModel, _ report: InsightsReport?) -> StripLine? {
        guard let report else { return nil }
        let live = Set(journal.activeHabits.filter { !$0.locked }.map(\.id))
        let shown = report.descriptions.filter { live.contains($0.habitID) }
        guard !shown.isEmpty else { return nil }
        let pick = shown[DayKey(year: 2000, month: 1, day: 1)!.days(to: journal.today) % shown.count]
        let name = journal.habit(pick.habitID)?.name ?? ""
        return StripLine(words: "\(name): \(pick.text)", label: nil, opens: .patterns(habitID: pick.habitID))
    }
}

extension JournalModel {
    /// What the Needs and the strip read from this person's patterns (`ModelOutputs`).
    var modelOutputs: ModelOutputs {
        _ = patternsSet
        return modelOutputs(patterns)
    }

    func modelOutputs(_ patterns: PatternsModel?) -> ModelOutputs {
        guard let patterns else { return ModelOutputs() }
        let monday = today.monday
        let guessed = patterns.calls.contains { $0.week == monday.text && !$0.guesses.isEmpty }
        let report = patterns.report
        let year = Year.inSeason(today).flatMap { y in began.map { $0.adding(days: 30) <= today } == true ? y : nil }
        return ModelOutputs(
            callItOpen: !activeHabits.isEmpty && CallIt.open(monday, today: today) && !guessed, report: report,
            weeklyCardReady: patterns.weekWaiting.flatMap { holds(week: $0) ? $0 : nil }, yearReady: year)
    }

    /// The day of the first entry.
    private var began: DayKey? {
        let logged = derived.eveningDays.value
        return logged.habitIDs.compactMap { logged.span(of: $0)?.lowerBound }.min()
    }

    /// A week from before the first thing logged has nothing to look back on.
    private func holds(week monday: DayKey) -> Bool {
        let logged = derived.eveningDays.value
        let week = (0..<7).map { monday.adding(days: $0) }
        return week.contains { day in logged.habitIDs.contains { logged.total($0, on: day) > 0 } }
            || sessionLogs.contains { log in week.contains { $0.text == log.plannedFor } }
    }
}

/// The strip on Today: the line, and under a description its label.
struct TodayStrip: View {
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(Navigator.self) private var navigator
    @Environment(\.stripLine) private var drawn

    var body: some View {
        if journal.day == journal.today, let line = drawn ?? StripLine.choose(journal, outputs) {
            Button { open(line.opens) } label: {
                HStack(spacing: Space.s) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(line.words).type(TypeScale.body).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if let label = line.label { Text(label).type(TypeScale.bodyS, .muted) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .type(TypeScale.bodyS, .muted)
                        .fontWeight(.semibold)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Space.m)
                .padding(.vertical, Space.s)
                .frame(minHeight: Sizes.hitTarget)
                .card(.tile)
            }
            .buttonStyle(SkinPress(.card))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("today.strip")
        }
    }

    private var outputs: ModelOutputs { journal.modelOutputs(patterns) }

    private func open(_ opens: StripLine.Opens) {
        switch opens {
        case .patterns(let habitID): navigator.open(.patterns(habitID: habitID))
        case .habit(let id): navigator.open(.habit(id: id))
        case .week(let monday): navigator.start(.week(monday))
        case .year(let year): navigator.open(.year(year))
        }
    }
}

extension EnvironmentValues {
    /// For renders: the strip line to draw in place of the one the journal would choose.
    @Entry var stripLine: StripLine?
}

extension View {
    /// Keeps this person's report current while Today is mounted: once a day, at the first launch whose window the
    /// server has confirmed or as the day turns. Each run reads the whole journal off the main actor.
    func patternsUpkeep() -> some View { modifier(PatternsUpkeep()) }
}

private struct UpkeepKey: Hashable {
    let confirmed: Bool
    let model: ObjectIdentifier
}

private struct PatternsUpkeep: ViewModifier {
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns

    func body(content: Content) -> some View {
        // A new patterns model (an abandoned erase builds one) starts its own upkeep.
        content.task(id: UpkeepKey(confirmed: journal.windowConfirmed, model: ObjectIdentifier(patterns))) {
            journal.patterns = patterns
            guard journal.windowConfirmed else { return }
            await patterns.refresh(journal)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(PatternsModel.reportEvery))
                guard !Task.isCancelled else { return }
                await patterns.runReport(journal)
            }
        }
    }
}
