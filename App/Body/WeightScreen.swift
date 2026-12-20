import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Weight: the latest weigh-in, the trend, every weigh-in; Health's body mass joins as hollow points.
struct WeightScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            let all = journal.weighIns.map(\.weighIn).sorted { $0.atMs < $1.atMs }
            let trend = WeightTrend.trend(WeightTrend.series(all, healthDays: [], zone: journal.timeZone)).last
            Text("Weight").type(TrainType.eyebrow, .muted).textCase(.uppercase).padding(.top, Space.l)
            Text(all.last.map { BodyWords.mass($0.kg, settings.units, journal) } ?? "No weigh-ins yet")
                .type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.s)
            if let trend, all.count > 1 {
                Text("Trend \(BodyWords.mass(trend, settings.units, journal))").type(TypeScale.bodyL, .muted).padding(.top, Space.s)
            }
            PrimaryButton("Weigh in") { navigator.start(.weight) }.padding(.top, Space.xxl)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(all.reversed().prefix(12).enumerated()), id: \.offset) { _, w in
                    LinkRow(
                        journal.dayWords(journal.days.day(containing: Date(timeIntervalSince1970: Double(w.atMs) / 1000))),
                        value: BodyWords.mass(w.kg, settings.units, journal), chevron: false
                    ) {}
                }
            }
            .padding(.top, Space.xl)
        }
    }
}

enum BodyNeeds {
    /// `.weighIn` joins once its page saves a weigh-in.
    static let built: Set<NeedKind> = []
    /// The Day page shows its "When you eat" row once this is true.
    static let whenYouEatBuilt = false
}

enum BodyWords {
    @MainActor static func mass(_ kg: Double, _ units: MassUnits, _ journal: JournalModel) -> String {
        units == .pounds
            ? "\(journal.number((kg / 0.45359237 * 10).rounded() / 10)) lb" : "\(journal.number((kg * 10).rounded() / 10)) kg"
    }
}

/// "When you eat": the usual first and last meal, late nights counted, each day a row by its date.
struct WhenYouEatScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Food", back: { navigator.back() }) {
            let clock = EatingClock.of(journal.meals.map(\.meal), today: journal.today, zone: journal.timeZone)
            Text("When you eat").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            if let usual = clock.usual {
                Text("\(DinnerWords.clock(usual.first)) to \(DinnerWords.clock(usual.last))").type(TypeScale.displayL).padding(.top, Space.l)
            } else {
                Text("Log meals on \(EatingClock.minDays) days to see it.").type(TypeScale.bodyL, .muted).padding(.top, Space.l)
            }
        }
    }
}

/// The weigh-in Need's page: the weight, Save, Skip this week.
struct WeighInPage: View {
    let done: () -> Void
    @Environment(\.walkThroughStep) private var step
    @State private var weight = ""

    var body: some View {
        FlowPage(
            "Weigh-in", page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: done), primary: FlowAction("Save", enabled: false) {},
            secondary: step?.more ?? FlowAction("Skip this week", action: done)
        ) {
            KitField("0.0", text: $weight)
        }
    }
}
