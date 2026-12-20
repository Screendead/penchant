import Engine
import Kit
import SwiftUI

/// The plain cover: over the window while locked, and in the app switcher's snapshot while the scene is inactive.
/// It asks once by itself, then waits for its button.
struct AppLockCover: View {
    let lock: AppLockModel
    @Environment(\.look) private var look

    var body: some View {
        ZStack {
            look.palette.bg.color.ignoresSafeArea()
            if case .locked(asking: false) = lock.lock.phase {
                VStack(spacing: Space.xl) {
                    Text("Penchant").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                    PrimaryButton(AppLockWords.unlock) { lock.unlock() }
                }
                .padding(.horizontal, FlowPage<EmptyView>.margin)
            }
        }
    }
}

extension View {
    /// Draws the cover above this view whenever App lock says so. What is underneath keeps its state: a link or a
    /// notification that opened the app carries on once the cover lifts.
    func appLockCover(_ lock: AppLockModel) -> some View {
        overlay { if lock.covered { AppLockCover(lock: lock) } }
    }
}
