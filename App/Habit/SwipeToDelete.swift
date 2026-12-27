import Kit
import SwiftUI
import UIKit

/// A row that deletes when it is swiped away to the left; a short swipe settles back. For rows on a page that scrolls, not
/// a system list.
struct SwipeToDelete<Content: View>: View {
    let delete: () -> Void
    @ViewBuilder let content: Content
    @State private var x: CGFloat = 0
    @State private var width: CGFloat = 1
    @Environment(\.look) private var look

    init(delete: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.delete = delete
        self.content = content()
    }

    private var far: Bool { -x > width * 0.35 }

    var body: some View {
        content
            .background(look.palette.surface.color.opacity(x == 0 ? 0 : 1))
            .offset(x: x)
            .background(alignment: .trailing) {
                if x < 0 {
                    Text("Delete").type(TypeScale.label, .danger).padding(.trailing, Space.m).opacity(far ? 1 : 0.6)
                }
            }
            // Inside its card while it slides; at rest a press shows past the row's own edges.
            .mask { Rectangle().padding(x == 0 ? -Space.xxl : 0) }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .gesture(LeftwardPan(moved: { x = min($0, 0) }, ended: { finished in
                let gone = finished && far
                withAnimation(look.change()) { x = gone ? -width : 0 }
                if gone { delete() }
            }))
            .haptic(.pageTurn, trigger: far)
            .accessibilityAction(named: "Delete", delete)
    }
}

/// A drag that begins only when it goes left, so the row's own tap and the page's scroll keep theirs. A SwiftUI drag
/// loses to the button inside the row.
private struct LeftwardPan: UIGestureRecognizerRepresentable {
    let moved: (CGFloat) -> Void
    let ended: (_ finished: Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .changed: moved(pan.translation(in: pan.view).x)
        case .ended: ended(true)
        case .cancelled, .failed: ended(false)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return v.x < 0 && abs(v.x) > abs(v.y) * 1.5
        }
    }
}
