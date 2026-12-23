#if DEBUG
    import Kit
    import OSLog
    import QuartzCore
    import SwiftUI
    import UIKit

    /// The app on the preview journal with a probe timing every tap, for `tools/latency.sh`. On only when the launch
    /// environment names a theme in `PENCHANT_LATENCY_THEME`; it never reaches a backend.
    enum LatencyHarness {
        static var theme: String? { ProcessInfo.processInfo.environment["PENCHANT_LATENCY_THEME"] }

        struct Root: View {
            let theme: String
            @State private var app: AppModel?

            var body: some View {
                Group {
                    let screen = ProcessInfo.processInfo.environment["PENCHANT_LATENCY_SCREEN"]
                    if screen == "controls" {
                        ControlBench().themed(Theme.named(theme))
                    } else if screen == "lens" {
                        if let app, let journal = app.journal {
                            LensWorking(word: "Counting") {}.padding(Space.gutter).frame(maxHeight: .infinity)
                                .environment(journal).themed(Theme.named(theme))
                        } else {
                            Color.clear
                        }
                    } else if let app {
                        RootView().environment(app).environment(app.navigator).themed()
                    } else {
                        Color.clear
                    }
                }
                .background(WindowHook())
                .task {
                    let journal = await PreviewJournal.model(.switchBuild)
                    let app = AppModel(preview: .ready, journal: journal)
                    app.settings?.set(.theme, .name(theme))
                    self.app = app
                }
            }
        }

        private struct WindowHook: UIViewRepresentable {
            func makeUIView(context: Context) -> HookView { HookView() }
            func updateUIView(_ view: HookView, context: Context) {}
        }

        final class HookView: UIView {
            override func didMoveToWindow() {
                super.didMoveToWindow()
                if let window { LatencyProbe.shared.install(on: window) }
            }
        }
    }

    /// Times each tap from the finger lifting: to the first frame after it (the main thread's work for the tap) and,
    /// when the tap pushes, pops, presents or dismisses, to the first frame of that transition; then counts the frames
    /// that ran long over the next 0.6 s. Results go to the unified log, subsystem `com.screendead.penchant.latency`.
    @MainActor final class LatencyProbe: NSObject {
        static let shared = LatencyProbe()

        private let log = Logger(subsystem: "com.screendead.penchant.latency", category: "tap")
        private weak var window: UIWindow?
        private var link: CADisplayLink?
        private var upAt: CFTimeInterval = 0
        private var firstFrame: Double?
        /// Each transition the tap set off, in order, with when it started; a flow opening another can dismiss and
        /// present.
        private var chain: [(kind: String, ms: Double)] = []
        private var running: String?
        private var lastTick: CFTimeInterval = 0
        private var long = 0
        private var worst: Double = 0
        private var label = ""
        private var downAt: CFTimeInterval = 0
        private var pressedAt: CFTimeInterval?

        func install(on window: UIWindow) {
            guard self.window !== window else { return }
            self.window = window
            window.addGestureRecognizer(
                TouchWatcher(
                    down: { [weak self] at in
                        self?.downAt = at
                        self?.pressedAt = nil
                    },
                    lifted: { [weak self] at, label in self?.lifted(at: at, label: label) }))
            PressProbe.changed = { [weak self] pressed in
                if pressed, self?.pressedAt == nil { self?.pressedAt = CACurrentMediaTime() }
            }
        }

        private func lifted(at: CFTimeInterval, label: String) {
            finish()
            upAt = at
            self.label = label
            firstFrame = nil
            chain = []
            running = nil
            long = 0
            worst = 0
            lastTick = 0
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func tick(_ link: CADisplayLink) {
            let now = CACurrentMediaTime()
            let ms = (now - upAt) * 1000
            if firstFrame == nil { firstFrame = ms }
            if lastTick > 0, let last = chain.last, ms - last.ms < 600 {
                let gap = (link.timestamp - lastTick) * 1000
                let frame = (link.targetTimestamp - link.timestamp) * 1000
                if gap > frame * 1.5 {
                    long += 1
                    worst = max(worst, gap)
                }
            }
            lastTick = link.timestamp
            let kind = window.flatMap { Self.transitioning($0.rootViewController) }
            if let kind, kind != running { chain.append((kind, ms)) }
            running = kind
            let quiet = running == nil && (chain.last.map { ms - $0.ms > 600 } ?? (ms > 1500))
            if quiet || ms > 4000 { finish() }
        }

        private func finish() {
            guard let link else { return }
            link.invalidate()
            self.link = nil
            let first = String(format: "%.0f", firstFrame ?? -1)
            let held = String(format: "%.0f", (upAt - downAt) * 1000)
            let press = pressedAt.map { String(format: "%.0f", ($0 - downAt) * 1000) } ?? "none"
            let head = "tap \(label) held_ms=\(held) pressed_ms=\(press) frame_ms=\(first)"
            if let last = chain.last {
                let steps = chain.map { "\($0.kind)@\(String(format: "%.0f", $0.ms))" }.joined(separator: ",")
                let tail = "screen_ms=\(String(format: "%.0f", last.ms)) chain=\(steps) long_frames=\(long) worst_ms=\(String(format: "%.0f", worst))"
                log.notice("\(head, privacy: .public) \(tail, privacy: .public)")
            } else {
                log.notice("\(head, privacy: .public) no_transition")
            }
        }

        /// The kind of the transition running anywhere under `controller`, if one is.
        private static func transitioning(_ controller: UIViewController?) -> String? {
            guard let controller else { return nil }
            if let coordinator = controller.transitionCoordinator {
                let from = coordinator.viewController(forKey: .from)
                let to = coordinator.viewController(forKey: .to)
                if let nav = controller as? UINavigationController ?? controller.navigationController {
                    return from.map { nav.viewControllers.contains($0) } == true ? "push" : "pop"
                }
                return to?.presentingViewController === from ? "present" : "dismiss"
            }
            for child in controller.children {
                if let kind = transitioning(child) { return kind }
            }
            return transitioning(controller.presentedViewController)
        }
    }

    /// Sees every touch lift in the window and never takes part: it fails at once and delays nothing.
    private final class TouchWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
        let down: (CFTimeInterval) -> Void
        let lifted: (CFTimeInterval, String) -> Void

        init(down: @escaping (CFTimeInterval) -> Void, lifted: @escaping (CFTimeInterval, String) -> Void) {
            self.down = down
            self.lifted = lifted
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if let touch = touches.first { down(touch.timestamp) }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            if let touch = touches.first, let view = touch.window {
                let point = touch.location(in: view)
                lifted(touch.timestamp, "\(Int(point.x)),\(Int(point.y))")
            }
            state = .failed
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
#endif
