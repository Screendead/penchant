import Kit
import SwiftUI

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
            .background(look.palette.bg.color.opacity(x == 0 ? 0 : 1))
            .offset(x: x)
            .background(alignment: .trailing) {
                if x < 0 {
                    Text("Delete").type(TypeScale.label, .danger).padding(.trailing, Space.m).opacity(far ? 1 : 0.6)
                }
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { drag in
                        guard abs(drag.translation.width) > abs(drag.translation.height) * 1.5 || x < 0 else { return }
                        x = min(drag.translation.width + 24, 0)
                    }
                    .onEnded { _ in
                        if far {
                            withAnimation(look.change()) { x = -width }
                            delete()
                        } else {
                            withAnimation(look.change()) { x = 0 }
                        }
                    })
            .haptic(.pageTurn, trigger: far)
            .accessibilityAction(named: "Delete", delete)
    }
}
