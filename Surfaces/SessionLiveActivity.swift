import ActivityKit
import AppIntents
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

/// The Lock Screen face, a plain view over the state so renders draw it. The ring and the countdown are the system's
/// own timers, so they run with no word from the app; `over` is past the step's end with none since.
struct SessionActivityView: View {
    let state: SessionActivityState
    var over = false

    private var endsAt: Date? { state.endsAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
    private var waits: Bool { state.endsAtMs == nil && !state.paused }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(over ? state.next ?? state.step : state.step).font(.title3.weight(.semibold)).lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let detail = over ? nil : state.detail {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                if !over, let next = state.next {
                    Text("Next: \(next)").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                ProgressView(value: Double(state.stepIndex), total: Double(max(state.steps, 1))).padding(.top, 6)
            }
            Spacer(minLength: 0)
            clock
            if waits {
                button(.done, "Done", "checkmark")
            } else if state.paused {
                button(.resume, "Go on", "play.fill")
            } else {
                button(.pause, "Pause", "pause.fill")
            }
        }
        .padding(16)
    }

    @ViewBuilder private var clock: some View {
        if !over, !state.paused, let endsAt, endsAt > Date() {
            Text(timerInterval: Date()...endsAt, countsDown: true)
                .font(.title.monospacedDigit().weight(.semibold)).multilineTextAlignment(.trailing).frame(maxWidth: 92)
        } else if state.paused, let left = state.secondsLeft {
            Text(Duration.seconds(left), format: .time(pattern: .minuteSecond))
                .font(.title.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary)
        }
    }

    private func button(_ control: SessionControl, _ says: String, _ symbol: String) -> some View {
        Button(intent: SessionControlIntent(control)) {
            Image(systemName: symbol).font(.headline).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .background(.fill.secondary, in: Circle())
        .accessibilityLabel(says)
    }
}

#if canImport(WidgetKit) && !os(watchOS)
    struct SessionLiveActivity: Widget {
        var body: some WidgetConfiguration {
            ActivityConfiguration(for: SessionActivityAttributes.self) { context in
                SessionActivityView(state: context.state, over: context.isStale)
            } dynamicIsland: { context in
                DynamicIsland {
                    DynamicIslandExpandedRegion(.center) { SessionActivityView(state: context.state, over: context.isStale) }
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
