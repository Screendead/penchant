#if DEBUG
    import Darwin
    import Kit
    import OSLog
    import QuartzCore
    import SwiftUI
    import UIKit

    /// The app on the preview journal with a probe timing every tap, for `tools/latency.sh`. On only when the launch
    /// environment names a theme in `PENCHANT_LATENCY_THEME`; it never reaches a backend.
    enum LatencyHarness {
        static var theme: String? { ProcessInfo.processInfo.environment["PENCHANT_LATENCY_THEME"] }
        /// `PENCHANT_LATENCY_PROBE` times the taps of a signed-in app too, on whatever journal it has.
        static var probesLiveApp: Bool { ProcessInfo.processInfo.environment["PENCHANT_LATENCY_PROBE"] != nil }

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
                    let journal = await PreviewJournal.model(.switchBuild, running: true)
                    let app = AppModel(preview: .ready, journal: journal)
                    app.settings?.set(.theme, .name(theme))
                    self.app = app
                }
            }
        }

        struct WindowHook: UIViewRepresentable {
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
        private let sampler = ProcessInfo.processInfo.environment["PENCHANT_LATENCY_PROFILE"] == nil ? nil : MainThreadSampler()
        private var link: CADisplayLink?
        private var upAt: CFTimeInterval = 0
        private var firstFrame: Double?
        /// The main thread's processor time at the lift and at the first frame: what the tap cost whatever else the Mac
        /// was doing.
        private var cpuAtLift: Double = 0
        private var cpuFirst: Double = 0
        private var cpuAtTick: Double = 0
        /// The most processor time one frame took, and when: a hitch that is the app's own.
        private var cpuWorst: (ms: Double, at: Double) = (0, 0)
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
            cpuAtLift = Self.mainThreadCPU()
            cpuAtTick = cpuAtLift
            cpuWorst = (0, 0)
            sampler?.start()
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
            let cpuNow = Self.mainThreadCPU()
            if cpuNow - cpuAtTick > cpuWorst.ms { cpuWorst = (cpuNow - cpuAtTick, ms) }
            cpuAtTick = cpuNow
            if firstFrame == nil {
                firstFrame = ms
                cpuFirst = Self.mainThreadCPU() - cpuAtLift
            }
            if lastTick > 0, ms - (chain.last?.ms ?? 0) < 600 {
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
            for line in sampler?.stop() ?? [] { log.notice("prof \(line, privacy: .public)") }
            let first = String(format: "%.0f", firstFrame ?? -1)
            let held = String(format: "%.0f", (upAt - downAt) * 1000)
            let press = pressedAt.map { String(format: "%.0f", ($0 - downAt) * 1000) } ?? "none"
            let head = "tap \(label) held_ms=\(held) pressed_ms=\(press) frame_ms=\(first)"
            let cpu = String(
                format: "first_cpu_ms=%.0f all_cpu_ms=%.0f frame_cpu_ms=%.0f@%.0f", cpuFirst, Self.mainThreadCPU() - cpuAtLift,
                cpuWorst.ms, cpuWorst.at)
            let frames = "\(cpu) long_frames=\(long) worst_ms=\(String(format: "%.0f", worst))"
            if let last = chain.last {
                let steps = chain.map { "\($0.kind)@\(String(format: "%.0f", $0.ms))" }.joined(separator: ",")
                let tail = "screen_ms=\(String(format: "%.0f", last.ms)) chain=\(steps) \(frames)"
                log.notice("\(head, privacy: .public) \(tail, privacy: .public)")
            } else {
                log.notice("\(head, privacy: .public) no_transition \(frames, privacy: .public)")
            }
        }

        private static func mainThreadCPU() -> Double {
            var info = thread_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<integer_t>.size)
            let thread = mach_thread_self()
            defer { mach_port_deallocate(mach_task_self_, thread) }
            _ = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &count)
                }
            }
            func ms(_ t: time_value_t) -> Double { Double(t.seconds) * 1000 + Double(t.microseconds) / 1000 }
            return ms(info.user_time) + ms(info.system_time)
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

    /// Where the main thread's time goes while a tap is timed: every 2 ms its stack, then the heaviest of the app's own
    /// functions, with everything they called. In the process because `sample` and Instruments stop a Simulator app for
    /// so long on a busy Mac that its taps wait until they have finished.
    private final class MainThreadSampler: @unchecked Sendable {
        private static let depth = 400, most = 1500
        /// `PENCHANT_LATENCY_PROFILE=all` lists the system's functions too.
        private static let everyone = ProcessInfo.processInfo.environment["PENCHANT_LATENCY_PROFILE"] == "all"
        private let main = pthread_mach_thread_np(pthread_self())
        /// Filled while the main thread is suspended, which may hold any lock, so nothing here may allocate.
        private let frames = UnsafeMutablePointer<UInt>.allocate(capacity: depth * most)
        private let counts = UnsafeMutablePointer<Int>.allocate(capacity: most)
        private let lock = NSLock()
        private var taken = 0
        private var running = false

        func start() {
            lock.withLock {
                taken = 0
                running = true
            }
            Thread.detachNewThread { [self] in
                while lock.withLock({ running && taken < Self.most }) {
                    lock.withLock { take() }
                    usleep(2000)
                }
            }
        }

        #if !arch(arm64)
            /// The walk reads an Apple chip's registers.
            private func take() {}
        #else
        private func take() {
            guard running, thread_suspend(main) == KERN_SUCCESS else { return }
            var state = arm_thread_state64_t()
            var size = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
            let read = withUnsafeMutablePointer(to: &state) {
                $0.withMemoryRebound(to: natural_t.self, capacity: Int(size)) {
                    thread_get_state(main, ARM_THREAD_STATE64, $0, &size)
                }
            }
            var n = 0
            if read == KERN_SUCCESS {
                let into = frames + taken * Self.depth
                into[0] = UInt(state.__pc)
                n = 1
                var fp = UInt(state.__fp)
                while n < Self.depth, fp > 4096, fp % 8 == 0 {
                    let at = UnsafePointer<UInt>(bitPattern: fp)!
                    into[n] = at[1]
                    n += 1
                    guard at[0] > fp else { break }
                    fp = at[0]
                }
            }
            thread_resume(main)
            counts[taken] = n
            taken += 1
        }
        #endif

        func stop() -> [String] {
            lock.withLock {
                running = false
                var own: [String: Int] = [:], top: [String: Int] = [:]
                var names: [UInt: (String, Bool)] = [:]
                var busy = 0
                for i in 0..<taken {
                    var seen: Set<String> = []
                    for f in 0..<counts[i] {
                        let address = frames[i * Self.depth + f]
                        let (name, ours) = names[address] ?? Self.name(address)
                        names[address] = (name, ours)
                        if f == 0 {
                            if name.contains("mach_msg") { break }
                            busy += 1
                            top[name, default: 0] += 1
                        }
                        if ours || Self.everyone, seen.insert(name).inserted { own[name, default: 0] += 1 }
                    }
                }
                func list(_ of: [String: Int], _ n: Int) -> [String] {
                    of.sorted { $0.value > $1.value }.prefix(n).filter { $0.value > 1 }.map { "\($0.value) \($0.key.prefix(170))" }
                }
                return ["\(busy) busy of \(taken)"] + list(own, Self.everyone ? 140 : 45) + ["-- top"] + list(top, 12)
            }
        }

        private static func name(_ address: UInt) -> (String, Bool) {
            var info = Dl_info()
            guard dladdr(UnsafeRawPointer(bitPattern: address), &info) != 0, let raw = info.dli_sname else { return ("?", false) }
            let ours = info.dli_fname.map { String(cString: $0).contains("Penchant.app/") && !String(cString: $0).contains("Frameworks") } ?? false
            let mangled = String(cString: raw)
            guard let plain = demangle(mangled, UInt(mangled.utf8.count), nil, nil, 0) else { return (mangled, ours) }
            defer { free(plain) }
            return (String(cString: plain), ours)
        }
    }

    @_silgen_name("swift_demangle")
    private func demangle(
        _ name: UnsafePointer<CChar>, _ length: UInt, _ out: UnsafeMutablePointer<CChar>?, _ size: UnsafeMutablePointer<UInt>?, _ flags: UInt32
    ) -> UnsafeMutablePointer<CChar>?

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
