import Engine
import Kit
import Store
import SwiftUI

/// "What's still in you": the 24 hours around now, a band per substance, bedtime marked, and What if.
struct StillInYouScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings: SettingsModel?
    @Environment(\.look) private var look

    var body: some View {
        Page("Habit", back: { navigator.back() }) {
            Text("What's still in you").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            let bands = journal.bodyLoad(bedtimeMinute: settings?.number(.bedtime))
            if bands.isEmpty {
                Text("Give a habit a strength to see it here.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
            }
            ForEach(bands, id: \.substance) { band in
                VStack(alignment: .leading, spacing: Space.s) {
                    Text(band.substance == .caffeine ? "Caffeine" : "Alcohol").type(TypeScale.label, .muted)
                    if !band.sentence.isEmpty { Text(band.sentence).type(TypeScale.bodyL) }
                    look.palette.line.color.frame(height: 1).frame(maxWidth: .infinity)
                        .frame(height: 140, alignment: .bottom)
                        .accessibilityHidden(true)
                }
                .padding(.top, Space.xxl)
            }
        }
    }
}

extension JournalModel {
    /// A band for each substance some habit has a strength in, from the last day's entries.
    func bodyLoad(bedtimeMinute: Int?, pretend: [BodyLoad.Substance: [BodyLoad.Dose]] = [:]) -> [BodyLoad.Band] {
        let now = clock()
        let figureHabits = habits.map(FigureHabit.init(habit:))
        let uses = entries.filter { $0.createdAt.date > now.addingTimeInterval(-48 * 3600) }.map(HabitUse.init(entry:))
        let bedtime = bedtimeMinute.map { days.start(of: today).addingTimeInterval(Double($0) * 60) }
        return BodyLoad.Substance.allCases.compactMap { substance in
            let has = habits.contains { h in
                guard !h.archived, let unit = h.strength?.unit else { return false }
                return (unit == .mg) == (substance == .caffeine)
            }
            guard has else { return nil }
            let read = BodyLoad.doses(substance, uses: uses, habits: figureHabits)
            return BodyLoad.band(
                substance, doses: read.doses + (pretend[substance] ?? []), uncounted: read.uncounted, now: now,
                bedtime: bedtime, locale: locale, timeZone: timeZone)
        }
    }
}
