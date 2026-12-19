import CoachPhone
import Kit
import SwiftUI

// Owner 1. Settings › Privacy › What leaves the device: the same switches as the consent, then the last twenty
// "what I read" lines; and the footer under a Claude reply.

struct WhatLeavesScreen: View {
    @Environment(CoachCenter.self) private var coach
    @Environment(Navigator.self) private var navigator

    var body: some View {
        SettingsPage(title: "What leaves the device") {
            VStack(alignment: .leading, spacing: 0) {
                // Switches with no record would give the consent without Jack's sentence being seen.
                if coach.consent.given {
                    ForEach(CoachArea.allCases, id: \.self) { area in
                        SwitchRow(ConsentWords.row(area), on: binding(area))
                    }
                    QuietButton("Turn off your coach's reading") { coach.consent.withdraw() }
                        .padding(.top, Space.m)
                } else {
                    LinkRow("Let your coach read your journal") { navigator.start(.consent) }
                }
                Text("Never sent: your keys, your photo library, single Health readings.")
                    .type(TypeScale.body, .muted)
                    .padding(.top, Space.l)
                Text("The older Penchant app on another device still sends under its own settings.")
                    .type(TypeScale.body, .muted)
                    .padding(.top, Space.s)
                if !coach.consent.frozenKept.isEmpty {
                    Text("The older Penchant app still shares what you turned off here. Turn it off there too.")
                        .type(TypeScale.body)
                        .padding(.top, Space.s)
                }
                if !coach.readLines.isEmpty {
                    Text("What it read").type(TypeScale.rowTitle).padding(.top, Space.xxl).accessibilityAddTraits(.isHeader)
                    ForEach(coach.readLines) { entry in
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(entry.line.words).type(TypeScale.body)
                            ForEach(entry.line.counts, id: \.words) { Text($0.words).type(TypeScale.bodyS, .muted) }
                            Text(entry.at.formatted(date: .abbreviated, time: .shortened)).type(TypeScale.bodyS, .muted)
                        }
                        .padding(.vertical, Space.s)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.top, Space.xxl)
        }
    }

    /// Unticking the last area withdraws the consent: an empty record would still count as given.
    private func binding(_ area: CoachArea) -> Binding<Bool> {
        Binding(
            get: { coach.consent.ticked(area) },
            set: { on in
                let rest = (coach.consent.record?.areas ?? []).subtracting([area])
                if !on && rest.isEmpty { coach.consent.withdraw() } else { coach.consent.set(area, on) }
            })
    }
}

/// A Claude reply's footer: "Claude · read: habits, mood". A tap lists what went, in counts.
struct ReadFooter: View {
    let read: ReadLine
    @Environment(\.readFooterOpen) private var startOpen
    @State private var tapped: Bool?

    private var open: Bool { tapped ?? startOpen }

    /// The counts, then "No notes." when notes stayed on the phone.
    private var lines: [String] {
        read.counts.map(\.words) + (read.areas.contains(.notes) ? [] : ["No notes."])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Button { tapped = !open } label: {
                Text(read.words).type(TypeScale.bodyS, .muted)
            }
            .buttonStyle(.plain)
            .disabled(read.counts.isEmpty)
            .accessibilityHint(read.counts.isEmpty ? "" : "Lists what was sent")
            .accessibilityIdentifier("coach.read")
            if open { ForEach(lines, id: \.self) { Text($0).type(TypeScale.bodyS, .muted) } }
        }
    }
}
