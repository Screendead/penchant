import Kit
import SwiftUI

/// The dragged controls over every kind of range they are used for. `PENCHANT_LATENCY_SCREEN=controls` opens the bench live.
enum ControlRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("control-amounts") { _ in ControlBench() },
            RenderCase("control-weight") { _ in FlowPage("Weigh-in", primary: FlowAction("Save 82.4 kg") {}) { ControlBench.weight(.constant(82.4)) } },
            RenderCase("control-time") { _ in
                FlowPage("What time?", back: {}, primary: FlowAction("Done") {}) { TimeDial(minutes: .constant(480), limit: 552, now: 552) }
            },
        ] + [Theme.neon, .terminal].flatMap { theme in
            [
                RenderCase("control-amounts-\(theme.id)", theme: theme, time: 2.3) { _ in ControlBench() },
                RenderCase("control-time-\(theme.id)", theme: theme, time: 2.3) { _ in
                    FlowPage("What time?", back: {}, primary: FlowAction("Done") {}) { TimeDial(minutes: .constant(480), limit: 552, now: 552) }
                },
            ]
        }
    }
}

struct ControlBench: View {
    @State private var cups = 2.0
    @State private var kilos = 82.4
    @State private var minutes = 45.0
    @State private var sets = 3.0
    @State private var time = 480

    var body: some View {
        FlowPage("How much?", primary: FlowAction("Log \(cups.formatted()) cups") {}) {
            VStack(spacing: Space.xxxl) {
                AmountStepper(value: $cups, unit: cups == 1 ? "cup" : "cups", in: 0.5...99, step: 0.5)
                Self.weight($kilos)
                TimeDial(minutes: $time, limit: 552, now: 552)
                AmountStepper(value: $minutes, unit: "minutes", in: 5...600, step: 5)
                AmountStepper(value: $sets, unit: "sets", in: 1...6, whole: true)
            }
        }
    }

    static func weight(_ kilos: Binding<Double>) -> some View {
        AmountStepper(value: kilos, unit: "kg", in: 20...400, step: 0.1, text: { $0.formatted(.number.precision(.fractionLength(0...1))) })
    }
}
