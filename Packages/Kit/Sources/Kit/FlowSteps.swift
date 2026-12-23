import SwiftUI

/// The pages of one flow, one shown at a time. A step not seen before arrives from the trailing edge; going to one
/// already visited sends the page back out the way it came. The skin plays its page turn over either.
///
/// Every flow of more than one page draws them through this: a transition written on each page cannot know which way
/// the flow is going.
public struct FlowSteps<Step: Hashable, Content: View>: View {
    let step: Step
    let content: (Step) -> Content
    @State private var shown: Step
    /// The steps gone through to reach `shown`, it last.
    @State private var path: [Step]
    @State private var turn = FlowTurn()
    @State private var turned = false
    @Environment(\.look) private var look
    @Environment(\.navDirection) private var direction

    public init(_ step: Step, @ViewBuilder content: @escaping (Step) -> Content) {
        self.step = step
        self.content = content
        _shown = State(initialValue: step)
        _path = State(initialValue: [step])
    }

    public var body: some View {
        ZStack {
            content(shown)
                // A pushed page's own entrance is not played again by a flow coming back to it.
                .environment(\.navDirection, turned ? .back : direction)
                .id(shown)
                .transition(look.reduceMotion ? AnyTransition.opacity : AnyTransition(FlowSlide(turn: turn)))
        }
        .skinTransition(.pageTurned, back: .pageTurnedBack, on: path.count)
        .haptic(.pageTurn, trigger: shown)
        .onChange(of: step) { _, next in
            turned = true
            if let visited = path.firstIndex(of: next) {
                turn.back = true
                path.removeSubrange((visited + 1)...)
            } else {
                turn.back = false
                path.append(next)
            }
            withAnimation(look.change()) { shown = next }
        }
    }
}

/// Which way the flow is turning. Observed, so the page on its way out reads the turn under way and not the one it
/// arrived on.
@MainActor @Observable final class FlowTurn {
    var back = false
}

private struct FlowSlide: Transition {
    let turn: FlowTurn

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(FlowSlidePage(turn: turn, phase: phase))
    }
}

private struct FlowSlidePage: ViewModifier {
    let turn: FlowTurn
    let phase: TransitionPhase
    @Environment(\.layoutDirection) private var layout

    func body(content: Content) -> some View { content.modifier(Slide(share: share)) }

    /// Page widths from its place: the page arriving starts on one side as the one leaving ends on the other.
    private var share: CGFloat {
        let trailing: CGFloat = layout == .rightToLeft ? -1 : 1
        let ahead = turn.back ? -trailing : trailing
        switch phase {
        case .willAppear: return ahead
        case .identity: return 0
        case .didDisappear: return -ahead
        }
    }
}

private struct Slide: GeometryEffect {
    var share: CGFloat
    var animatableData: CGFloat {
        get { share }
        set { share = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: share * size.width, y: 0))
    }
}
