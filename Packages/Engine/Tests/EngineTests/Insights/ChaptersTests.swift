import Foundation
import Testing
@testable import Engine
import Store

@Test func aMarkedDateComparesTheFourWeeksEachSide() {
    let j = insightsJournal()
    let marked = Chapters.compare("wine", around: insightsToday.adding(days: -40), journal: j, today: insightsToday)
    #expect(marked.before != nil && marked.after != nil)
    #expect(marked.line == "1.3 a day before. 1.3 a day after.")
    let early = Chapters.compare("wine", around: insightsToday.adding(days: -110), journal: j, today: insightsToday)
    #expect(early.before == nil && early.after != nil)
    let recent = Chapters.compare("wine", around: insightsToday.adding(days: -5), journal: j, today: insightsToday)
    #expect(recent.after == nil && recent.line == "1.3 a day before.")
}

// Chapters' segmentation against the frozen app's `segmentWeeks` (`lib/chapters/chapters_math.dart` on master), run by
// hand on these series. Starts, centres and scales use no random draw, so they are pinned exactly; a boundary's share
// and give-or-take rest on the bootstrap, whose draws differ from `dart:math`'s, so they are held to a tolerance.
// Dart-made goldens over synthetic journals replace these once `tools/rebuild/` has the tool.

private func rep(_ pattern: [Double], _ n: Int) -> [Double?] { (0..<n).map { pattern[$0 % pattern.count] } }

private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

@Test func aStepInOneSeriesIsOneBoundary() {
    let s = Segmentation([rep([2, 3], 12) + rep([6, 7], 12)])
    #expect(s.starts == [0, 12])
    #expect(s.centres == [4.5] && close(s.scales[0], 0.820922069065))
    #expect(s.boundaries.count == 1 && s.boundaries[0].sure && s.boundaries[0].giveOrTake == 1)
}

@Test func aFlatNoisySeriesIsOneChapter() {
    let s = Segmentation([rep([1, 3, 2, 0, 2, 1, 3, 2, 1], 30)])
    #expect(s.starts == [0] && s.boundaries.isEmpty)
    #expect(s.centres == [2] && close(s.scales[0], 1.058626305725))
}

@Test func twoSeriesWithGapsShiftTogether() {
    let habit: [Double?] = [nil, nil, nil, nil] + rep([5, 6, 4], 14) + rep([1, 2, 1, 0], 16) + rep([3, 4], 14)
    let weight: [Double?] = rep([80, 80.4, 79.8], 18) + rep([79, 78.6], 16) + [nil, nil] + rep([77, 77.2], 12)
    let s = Segmentation([habit, weight])
    #expect(s.starts == [0, 18, 34])
    #expect(s.centres == [3, 79] && close(s.scales[0], 1.005797150014) && close(s.scales[1], 0.277979724571))
    #expect(s.boundaries.map(\.giveOrTake) == [1, 1] && s.boundaries.allSatisfy { $0.share > 0.95 })
}

@Test func tooFewWeeksIsNeverSplit() {
    let s = Segmentation([rep([1, 2], 6)])
    #expect(s.starts == [0] && close(s.scales[0], 0.707106781187))
}

@Test func theRobustScaleMatchesDart() {
    let a = Segmentation.robustScale([1, 2, nil, 4, 4, 10, 2])
    #expect(a.centre == 3 && close(a.scale, 3.553167600887974))
    let b = Segmentation.robustScale([3, 3, 3, 5])
    #expect(b.centre == 3 && close(b.scale, 0.816496580927726))
}

/// PELT's pruning must give exactly the optimal partition: checked against every partition of short series.
@Test func prunedPartitioningIsOptimal() {
    var rng = SplitMix64(seed: 11)
    for _ in 0..<40 {
        let n = 8 + Segmentation.draw(7, &rng)
        let z: [[Double?]] = (0..<2).map { _ in
            (0..<n).map { t in Double(Segmentation.draw(5, &rng)) + (t >= n / 2 ? 3 : 0) }
        }
        let penalty = 2.0
        let p = Segmentation.Prefix(z)
        func best(_ end: Int) -> Double {
            if end == 0 { return -penalty }
            var low = Double.infinity
            for s in stride(from: 0, through: end - Segmentation.minChapterWeeks, by: 1) where s == 0 || s >= Segmentation.minChapterWeeks {
                low = min(low, best(s) + p.cost(s, end) + penalty)
            }
            return low
        }
        let starts = Segmentation.partition(z, penalty: penalty)
        let ends = Array(starts.dropFirst()) + [n]
        let cost = zip(starts, ends).reduce(-penalty) { $0 + p.cost($1.0, $1.1) + penalty }
        #expect(abs(cost - best(n)) < 1e-9)
        #expect(zip(starts, ends).allSatisfy { $1 - $0 >= Segmentation.minChapterWeeks })
    }
}

@Test func theSameJournalGivesTheSameChapters() {
    let series = [rep([1, 2, 0, 3], 20) + rep([4, 3, 5], 20)]
    #expect(Segmentation(series).boundaries == Segmentation(series).boundaries)
}

/// Wine at two a night for 20 weeks, then one; a week of nothing marked clean; weekly sessions from the switch.
private func steppedInput(clean: [DayKey: Set<String>?] = [:], gap: ClosedRange<Int>? = nil) -> InsightsInput {
    let thisWeek = insightsToday.monday
    let first = thisWeek.adding(days: -7 * 36)
    var uses: [HabitUse] = []
    var sessions: [SessionMoment] = []
    for n in 0..<(36 * 7) {
        let day = first.adding(days: n)
        if let gap, gap.contains(n) { continue }
        uses.append(HabitUse(habitID: "wine", at: insightsWhen(day, 20), measure: n < 20 * 7 ? 2 : 1))
        if n >= 20 * 7, day.weekdayIndex == 2 { sessions.append(SessionMoment(day: day, state: .done)) }
    }
    let habits = [HabitInfo(id: "wine", createdAt: insightsWhen(first, 9), archived: false)]
    return InsightsInput(
        today: insightsToday, journal: JournalDays(dayModel: insightsZone, habits: habits, uses: uses), cleanDays: clean,
        sessions: sessions)
}

@Test func chaptersFoldTheJournalIntoWholeWeeks() {
    let found = Chapters.find(steppedInput())
    #expect(found.count == 2)
    let start = insightsToday.monday.adding(days: -7 * 16)
    #expect(found.last?.start == start && found.last?.sure == true)
    #expect(found.first?.end == start.adding(days: -1) && found.last?.end == insightsToday.monday.adding(days: -1))
    #expect(found.last?.startRange?.contains(start) == true)
    // Wine moved from 2 a day to 1, and sessions began: both take part, a habit a day and sessions a week.
    let wine = found.last?.levels.first { $0.series == "wine" }
    #expect(wine?.value == 1 && found.first?.levels.first { $0.series == "wine" }?.value == 2)
    #expect(found.last?.levels.first { $0.series == Chapters.sessions }?.value == 1)
}

@Test func aShortJournalHasNoChapters() {
    let j = insightsJournal(days: 15 * 7)
    #expect(Chapters.find(InsightsInput(today: insightsToday, journal: j)).isEmpty)
}

@Test func anUnloggedStretchLeavesTheFitOnceCleanDaysAreUsed() {
    let gap = (25 * 7)...(28 * 7 - 1)
    let marked = insightsToday.monday.adding(days: -7 * 2)
    // Without clean marks three unlogged weeks read as nothing. With one, the days within 3 of logging still count
    // as zero, and the week with none of those leaves the fit.
    let zeros = WeeklyHistory(steppedInput(gap: gap))!.series[0].weekly
    let unknown = WeeklyHistory(steppedInput(clean: [marked: ["wine"]], gap: gap))!.series[0].weekly
    #expect(zeros[25] == 0 && zeros[26] == 0 && zeros[27] == 0)
    #expect(unknown[24] == 7 && unknown[25] == 0 && unknown[26] == nil && unknown[27] == 0 && unknown[28] == 7)
}
