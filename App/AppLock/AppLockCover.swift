import Engine
import Kit
import SwiftUI
import UIKit

/// The plain cover: over the window while locked, and in the app switcher's snapshot while the scene is inactive.
/// It asks once by itself, then waits for its button. The name stays put whether or not the button shows, so a
/// cancelled check changes nothing but the button.
struct AppLockCover: View {
    let lock: AppLockModel

    var body: some View {
        FlowPage(AppLockWords.title, centered: true, primary: waiting ? FlowAction(AppLockWords.unlock) { lock.unlock() } : nil)
            .accessibilityAddTraits(.isModal)
    }

    private var waiting: Bool {
        if case .locked(asking: false) = lock.lock.phase { return true }
        return false
    }
}

extension View {
    /// Draws the cover above this view whenever App lock says so. What is underneath keeps its state: a link or a
    /// notification that opened the app carries on once the cover lifts.
    func appLockCover(_ lock: AppLockModel) -> some View {
        modifier(AppLockCovering(lock: lock))
    }
}

/// The overlay is there from the first frame, before a window exists to put anything above. The window above it
/// also hides what an overlay cannot: sheets, dialogs, the share sheet and the keyboard.
private struct AppLockCovering: ViewModifier {
    let lock: AppLockModel
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let covered = lock.covered
        content
            .accessibilityHidden(covered)
            .overlay { if covered { AppLockCover(lock: lock) } }
            .background { AppLockWindow(lock: lock, covered: covered, look: look) }
            .onChange(of: covered) { _, covered in
                guard covered else { return }
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
    }
}

/// One window per scene above every other, holding the cover while it shows and hidden otherwise so touches reach
/// the app. The root and each flow cover both carry the modifier; the first to reach the scene makes the window.
private struct AppLockWindow: UIViewRepresentable {
    let lock: AppLockModel
    let covered: Bool
    let look: Look

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.lock = lock
        probe.covered = covered
        probe.look = look
        probe.apply()
    }

    final class Probe: UIView {
        var lock: AppLockModel?
        var covered = false
        var look: Look?
        private static var windows: [ObjectIdentifier: UIWindow] = [:]

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        func apply() {
            guard let scene = window?.windowScene, let lock, let look else { return }
            let key = ObjectIdentifier(scene)
            let cover = Self.windows[key] ?? Self.make(scene: scene)
            Self.windows[key] = cover
            let host = cover.rootViewController as? UIHostingController<AnyView>
            host?.rootView = AnyView(AppLockCover(lock: lock).environment(\.look, look))
            cover.isHidden = !covered
        }

        private static func make(scene: UIWindowScene) -> UIWindow {
            let cover = UIWindow(windowScene: scene)
            cover.windowLevel = .alert + 1
            let host = UIHostingController(rootView: AnyView(EmptyView()))
            host.view.backgroundColor = .clear
            cover.rootViewController = host
            cover.isHidden = true
            return cover
        }
    }
}
