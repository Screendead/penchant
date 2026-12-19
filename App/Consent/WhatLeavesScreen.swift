import CoachPhone
import Kit
import SwiftUI

// Owner 1. Settings › Privacy › What leaves the device: the same switches as the consent, then the last twenty
// "what I read" lines; and the footer under a Claude reply.

struct WhatLeavesScreen: View {
    @Environment(CoachCenter.self) private var coach

    var body: some View {
        SettingsPage(title: "What leaves the device") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(ConsentArea.allCases, id: \.self) { area in
                    SwitchRow(
                        ConsentWords.row(area),
                        on: Binding(get: { coach.consent.ticked(area) }, set: { coach.consent.set(area, $0) }))
                }
                ForEach(coach.readLines) { entry in
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(entry.line.words).type(TypeScale.body)
                        Text(entry.at.formatted(date: .abbreviated, time: .shortened)).type(TypeScale.bodyS, .muted)
                    }
                    .padding(.vertical, Space.s)
                }
            }
            .padding(.top, Space.xxl)
        }
    }
}

/// A Claude reply's footer: "Claude · read: habits, mood". A tap lists what went, in counts.
struct ReadFooter: View {
    let read: ReadLine
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Button { open.toggle() } label: {
                Text(read.words).type(TypeScale.bodyS, .muted)
            }
            .buttonStyle(.plain)
            .disabled(read.counts.isEmpty)
            if open { ForEach(read.counts, id: \.words) { Text($0.words).type(TypeScale.bodyS, .muted) } }
        }
    }
}
