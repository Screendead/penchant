import Kit
import SwiftUI

/// The bar with History in it: three places for habits only, five with Training and Food.
enum HistoryRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("history-bar-three-places") { _ in Placed(.today) { Shell() } },
            RenderCase("history-bar-five-places", seed: .switchBuild) { _ in Placed(.today) { Shell() } },
            RenderCase("history-bar-five-places-terminal", seed: .switchBuild, theme: .terminal, time: 2.3) { _ in
                Placed(.today) { Shell() }
            },
            RenderCase("history-bar-five-places-neon", seed: .switchBuild, theme: .neon, time: 2.3) { _ in
                Placed(.today) { Shell() }
            },
            RenderCase("history-bar-on-training", seed: .switchBuild) { _ in Placed(.training) { Shell() } },
            // Every glyph, resting then selected, in each theme's drawing.
            RenderCase("history-bar-icons") { _ in IconSheet() },
            RenderCase("history-bar-icons-terminal", theme: .terminal, time: 2.3) { _ in IconSheet() },
            RenderCase("history-bar-icons-neon", theme: .neon, time: 2.3) { _ in IconSheet() },
        ]
    }
}

private struct IconSheet: View {
    @Environment(\.look) private var look

    var body: some View {
        VStack(spacing: Space.s) {
            ForEach(AppGlyph.allCases, id: \.self) { glyph in
                HStack(spacing: Space.xl) {
                    AppIcon(glyph)
                    AppIcon(glyph, on: true)
                    AppIcon(glyph, size: Sizes.hitTarget)
                    AppIcon(glyph, on: true, size: Sizes.hitTarget)
                    Text(glyph.rawValue).type(TypeScale.bodyS, .muted).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .foregroundStyle(look.palette.text.color)
        .padding(Space.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ground()
    }
}
