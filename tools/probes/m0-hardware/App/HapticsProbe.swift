import SwiftUI

// Probe 2: how the planned haptics feel on the phone. The plan routes haptics
// through sensoryFeedback; which feedback each moment gets is not yet written
// down anywhere, so the first five rows are a proposal. The theme presses are
// today's patterns, kept as they are.
struct HapticPattern: Identifiable {
    let id: String
    let name: String
    let use: String
    let feedback: SensoryFeedback
    let repeatAfter: Double?        // seconds; a second tick, as today's theme presses do
}

let hapticPatterns: [HapticPattern] = [
    .init(id: "log", name: "+1 log", use: "A tile's +1, a quick log", feedback: .increase, repeatAfter: nil),
    .init(id: "log-impact", name: "+1 log, firmer", use: "Same, as a medium tap", feedback: .impact(weight: .medium), repeatAfter: nil),
    .init(id: "undo", name: "Undo", use: "Undo on the bar", feedback: .decrease, repeatAfter: nil),
    .init(id: "confirm", name: "Confirm", use: "Saved, done, plan accepted", feedback: .success, repeatAfter: nil),
    .init(id: "page", name: "Flow page turn", use: "Next page in a flow", feedback: .selection, repeatAfter: nil),
    .init(id: "warning", name: "Check this", use: "Far above usual, asks to confirm", feedback: .warning, repeatAfter: nil),
    .init(id: "error", name: "Error", use: "Refused or failed", feedback: .error, repeatAfter: nil),
    .init(id: "terminal-press", name: "Terminal press", use: "Today: tick, tick at +55 ms", feedback: .selection, repeatAfter: 0.055),
    .init(id: "neon-press", name: "Neon press", use: "Today: light, light at +65 ms", feedback: .impact(weight: .light), repeatAfter: 0.065),
    .init(id: "neon-row", name: "Neon row press", use: "Today: tick, tick at +65 ms", feedback: .selection, repeatAfter: 0.065),
]

struct HapticRow: View {
    let pattern: HapticPattern
    // A plain value, not a Binding: rows in a List built from a computed
    // Binding(get:set:) were not redrawn when the vote changed.
    let vote: Int
    let onVote: (Int) -> Void
    @State private var trigger = 0

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pattern.name).font(.headline)
                Text(pattern.use).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Play") {
                trigger += 1
                if let gap = pattern.repeatAfter {
                    DispatchQueue.main.asyncAfter(deadline: .now() + gap) { trigger += 1 }
                }
            }
            .buttonStyle(.borderedProminent)
            Button { onVote(vote == 1 ? 0 : 1) } label: {
                Image(systemName: vote == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
            }
            .tint(.green)
            .accessibilityLabel("\(pattern.name) good")
            Button { onVote(vote == -1 ? 0 : -1) } label: {
                Image(systemName: vote == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
            }
            .tint(.red)
            .accessibilityLabel("\(pattern.name) bad")
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(pattern.feedback, trigger: trigger)
    }
}

struct HapticsView: View {
    private static let key = "hapticVotes"
    @State private var votes: [String: Int] = HapticsView.loadVotes()

    private static func loadVotes() -> [String: Int] {
        guard let s = UserDefaults.standard.string(forKey: key) else { return [:] }
        return (try? JSONDecoder().decode([String: Int].self, from: Data(s.utf8))) ?? [:]
    }

    private func setVote(_ id: String, _ v: Int) {
        votes[id] = v
        if let d = try? JSONEncoder().encode(votes) {
            UserDefaults.standard.set(String(decoding: d, as: UTF8.self), forKey: Self.key)
        }
    }

    var body: some View {
        List {
            Section {
                let up = hapticPatterns.filter { votes[$0.id] == 1 }.count
                let down = hapticPatterns.filter { votes[$0.id] == -1 }.count
                Text("\(up) good, \(down) bad, \(hapticPatterns.count - up - down) not rated")
                    .font(.system(.title3, design: .monospaced).weight(.bold))
            }
            Section("Play each, then rate it") {
                ForEach(hapticPatterns) { p in
                    HapticRow(pattern: p, vote: votes[p.id] ?? 0) { setVote(p.id, $0) }
                }
            }
        }
        .navigationTitle("Haptics")
    }
}
