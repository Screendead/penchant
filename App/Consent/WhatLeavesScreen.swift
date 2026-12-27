import Actions
import CoachPhone
import Kit
import Store
import SwiftUI

// Owner 1. Settings › Privacy › What leaves the device: the same switches as the consent, then the last twenty
// "what I read" lines; and the footer under a Claude reply.

struct WhatLeavesScreen: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.health) private var health

    /// The habits a food counts as, or was once kept back for.
    private var tapped: [Habit] {
        let state = journal.coachState
        let ids = Set(state.usuals.map(\.habit) + state.unshared + state.foods.flatMap { $0.counts?.habits.map(\.habit) ?? [] })
        return journal.activeHabits.filter { ids.contains($0.id) }
    }

    private func taps(_ habit: Habit) -> Binding<Bool> {
        Binding(
            get: { !journal.coachState.unshared.contains(habit.id) },
            set: { on in Task { await journal.run(CoachShareTaps.self, .init(habitId: habit.id, on: on), confirmed: true) } })
    }

    var body: some View {
        SettingsPage(title: "What leaves the device") {
            // Switches with no record would give the consent without Jack's sentence being seen.
            if coach.consent.given {
                RowGroup("Your coach reads") {
                    ForEach(ConsentWords.asked, id: \.self) { area in
                        SwitchRow(ConsentWords.row(area), on: binding(area))
                    }
                }
            } else {
                RowGroup {
                    LinkRow("Let your coach read your journal") { navigator.start(.consent) }
                }
            }
            if coach.consent.ticked(.food), !tapped.isEmpty {
                RowGroup("Each tap your coach sees") {
                    ForEach(tapped, id: \.id) { habit in SwitchRow(habit.name, on: taps(habit)) }
                }
            }
            if !coach.consent.frozenKept.isEmpty {
                Text("The older Penchant app still shares what you turned off here. Turn it off there too.")
                    .type(TypeScale.body)
                    .padding(.top, Space.m)
            }
            if !coach.readLines.isEmpty {
                RowGroup("What it read") {
                    ForEach(coach.readLines) { entry in
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(entry.line.words).type(TypeScale.body)
                            if !entry.line.counts.isEmpty { Text(entry.line.counts.map(\.words).joined(separator: ", ")).type(TypeScale.bodyS, .muted) }
                            Text(entry.at.formatted(date: .abbreviated, time: .shortened)).type(TypeScale.bodyS, .muted)
                        }
                        .padding(.vertical, Space.s)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if coach.consent.given {
                RowGroup {
                    LinkRow("Turn off your coach's reading", ink: .danger, chevron: false) { coach.consent.withdraw() }
                }
            }
        }
    }

    /// Unticking the last area withdraws the consent: an empty record would still count as given.
    private func binding(_ area: CoachArea) -> Binding<Bool> {
        Binding(
            get: { coach.consent.ticked(area) },
            set: { on in
                let rest = (coach.consent.record?.areas ?? []).subtracting([area])
                if !on && rest.isEmpty { coach.consent.withdraw() } else { coach.consent.set(area, on) }
                if on { Task { await SharedReads.ask([area], journal, health) } }
            })
    }
}

/// A Claude reply's footer: "Claude · read: habits, mood". A tap lists what went, in counts.
struct ReadFooter: View {
    let read: ReadLine
    @Environment(\.readFooterOpen) private var startOpen
    @State private var tapped: Bool?

    private var open: Bool { tapped ?? startOpen }

    /// The counts, then "none of your notes" when they stayed on the phone.
    private var lines: [String] {
        read.counts.map(\.words) + (read.areas.contains(.notes) ? [] : ["none of your notes"])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Button { tapped = !open } label: {
                Text(read.words).type(TypeScale.bodyS, .muted)
            }
            .buttonStyle(SkinPress(.linkRow))
            .disabled(read.counts.isEmpty)
            .accessibilityHint(read.counts.isEmpty ? "" : "Lists what was sent")
            .accessibilityIdentifier("coach.read")
            if open { ForEach(lines, id: \.self) { Text($0).type(TypeScale.bodyS, .muted) } }
        }
    }
}
