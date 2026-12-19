import Engine
import Kit
import SwiftUI

// Owner 8. The Trends chart component and its place in a reply. Every mark and the caption come from the engine's
// figure functions; the model names a spec and never a number. No tap target until Trends exists (M5).

struct ChartBlock: View {
    let spec: ChartSpec

    var body: some View {
        CoachCard { TrendsChart(spec: spec) }
    }
}

struct TrendsChart: View {
    let spec: ChartSpec
    @Environment(\.look) private var look

    var body: some View {
        look.palette.line.color.frame(height: 160).accessibilityLabel("Chart")
    }
}
