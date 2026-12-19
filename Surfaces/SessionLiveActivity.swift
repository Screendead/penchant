import ActivityKit
import SwiftUI
import Wire

#if canImport(WidgetKit)
    import WidgetKit
#endif

/// The Lock Screen player's attributes; the state is the app's `SessionActivityState`, names and counts only.
struct SessionActivityAttributes: ActivityAttributes {
    typealias ContentState = SessionActivityState
    var sessionID: String
}

/// The Lock Screen face, a plain view over the state so renders draw it. The countdown is the system's timer, so it
/// ticks with no update from the app.
struct SessionActivityView: View {
    let state: SessionActivityState

    private var endsAt: Date? { state.endsAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(state.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(state.step).font(.title3.weight(.semibold)).lineLimit(2)
                Text("Step \(state.stepIndex + 1) of \(state.steps)").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            clock.font(.largeTitle.monospacedDigit().weight(.semibold))
        }
        .padding(16)
    }

    @ViewBuilder private var clock: some View {
        if state.paused {
            Image(systemName: "pause.fill").accessibilityLabel("Paused")
        } else if let endsAt, endsAt > Date() {
            Text(timerInterval: Date()...endsAt, countsDown: true).multilineTextAlignment(.trailing).frame(maxWidth: 110)
        }
    }
}

#if canImport(WidgetKit) && !os(watchOS)
    struct SessionLiveActivity: Widget {
        var body: some WidgetConfiguration {
            ActivityConfiguration(for: SessionActivityAttributes.self) { context in
                SessionActivityView(state: context.state)
            } dynamicIsland: { context in
                DynamicIsland {
                    DynamicIslandExpandedRegion(.center) { SessionActivityView(state: context.state) }
                } compactLeading: {
                    Image(systemName: context.state.paused ? "pause.fill" : "figure.run")
                } compactTrailing: {
                    if let ms = context.state.endsAtMs, !context.state.paused {
                        let end = Date(timeIntervalSince1970: Double(ms) / 1000)
                        Text(timerInterval: Date()...max(end, Date()), countsDown: true).monospacedDigit().frame(width: 44)
                    }
                } minimal: {
                    Image(systemName: "figure.run")
                }
            }
        }
    }
#endif
