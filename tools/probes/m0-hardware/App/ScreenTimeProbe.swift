import Combine
import DeviceActivity
import FamilyControls
import SwiftUI
import UserNotifications

// Probe 4: do a DeviceActivityMonitor extension's threshold crossings reach the
// host through the App Group on a real phone? The extension writes; this screen
// only reads.
enum ScreenTimeProbe {
    static let activity = DeviceActivityName("probe.today")
    static let ladder = [1, 5, 15, 30, 60]
    static func eventName(_ minutes: Int) -> String { "threshold.\(minutes)min" }

    static let startedKey = "monitoringStartedAt"
    static let usedKey = "personSaysUsedAt"

    static func start(_ selection: FamilyActivitySelection) throws {
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0),
            intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: true)
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        for m in ladder {
            // Only use from now on counts, so the ladder starts at zero for the test.
            events[.init(eventName(m))] = DeviceActivityEvent(
                applications: selection.applicationTokens,
                categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: DateComponents(minute: m),
                includesPastActivity: false)
        }
        let center = DeviceActivityCenter()
        center.stopMonitoring([activity])
        ScreenTimeLog.clear()
        try center.startMonitoring(activity, during: schedule, events: events)
        ScreenTimeLog.defaults?.set(Date(), forKey: startedKey)
        ScreenTimeLog.defaults?.removeObject(forKey: usedKey)
    }

    static func reset() {
        DeviceActivityCenter().stopMonitoring([activity])
        ScreenTimeLog.clear()
        ScreenTimeLog.defaults?.removeObject(forKey: startedKey)
        ScreenTimeLog.defaults?.removeObject(forKey: usedKey)
    }
}

struct ScreenTimeProbeView: View {
    @Environment(\.scenePhase) private var phase
    @State private var status = AuthorizationCenter.shared.authorizationStatus
    @State private var selection = FamilyActivitySelection()
    @State private var picking = false
    @State private var message: String?
    @State private var file: [Crossing] = []
    @State private var defaults: [Crossing] = []
    @State private var errors: [String] = []
    @State private var startedAt: Date?
    @State private var usedAt: Date?
    @State private var asking: Date?
    @State private var now = Date()
    @State private var before: AuthorizationStatus?
    @State private var authError: String?
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var picked: Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    private func thresholds(_ list: [Crossing]) -> [Crossing] { list.filter { $0.event.hasPrefix("threshold.") } }

    /// YES once any threshold crossing is in the channel. NO only after the
    /// person says they used the apps and over 5 minutes have passed since Start.
    private func verdict(_ list: [Crossing]) -> Bool? {
        if !thresholds(list).isEmpty { return true }
        guard let s = startedAt, let u = usedAt, u.timeIntervalSince(s) > 5 * 60 else { return nil }
        return false
    }

    var body: some View {
        List {
            Section {
                Verdict(title: "Crossings in App Group file", value: verdict(file))
                Verdict(title: "Crossings in App Group defaults", value: verdict(defaults))
            }
            Section("Steps") {
                Text("1. Tap Allow. 2. Tap Choose and pick one app you will use now. 3. Tap Start. 4. Use that app for 6 minutes. 5. Come back, tap \"I used it\", screenshot.")
                HStack {
                    Text("Screen Time access")
                    Spacer()
                    Text(describe(status)).foregroundStyle(.secondary).monospaced()
                }
                Button(asking == nil ? "Allow" : "Asking… \(Int(now.timeIntervalSince(asking!))) s") { allow() }
                    .disabled(asking != nil)
                row("Status before the last ask", before.map(describe) ?? "—")
                row("Profile grants Family Controls", Self.profileGrantsFamilyControls)
                if let authError { Text(authError).font(.caption).monospaced().foregroundStyle(.red) }
                Button("Choose apps (\(picked) chosen)") { picking = true }
                    .disabled(status != .approved)
                Button("Start") {
                    do {
                        try ScreenTimeProbe.start(selection)
                        message = nil
                    } catch { message = "Could not start: \(error)" }
                    refresh()
                }
                .disabled(status != .approved || picked == 0)
                Button("I used it for 6 minutes") {
                    ScreenTimeLog.defaults?.set(Date(), forKey: ScreenTimeProbe.usedKey)
                    refresh()
                }
                .disabled(startedAt == nil)
                Button("Stop and clear", role: .destructive) {
                    ScreenTimeProbe.reset()
                    refresh()
                }
                if let message { Text(message).foregroundStyle(.red) }
            }
            Section("Record") {
                row("Started", startedAt?.formatted(date: .omitted, time: .standard) ?? "not yet")
                row("Says used", usedAt?.formatted(date: .omitted, time: .standard) ?? "not yet")
                row("App Group container", ScreenTimeLog.fileURL == nil ? "MISSING" : "found")
            }
            Section("File (\(file.count))") { crossings(file) }
            Section("UserDefaults (\(defaults.count))") { crossings(defaults) }
            if !errors.isEmpty {
                Section("Write errors in the extension") {
                    ForEach(errors, id: \.self) { Text($0).font(.caption).monospaced() }
                }
            }
        }
        .navigationTitle("Screen Time")
        .familyActivityPicker(isPresented: $picking, selection: $selection)
        .onAppear(perform: refresh)
        .onReceive(tick) { t in
            now = t
            refresh()
        }
        .onReceive(AuthorizationCenter.shared.$authorizationStatus) { status = $0 }
        .onChange(of: phase) { _, p in if p == .active { refresh() } }
    }

    @ViewBuilder private func crossings(_ list: [Crossing]) -> some View {
        if list.isEmpty {
            Text("nothing yet").foregroundStyle(.secondary)
        } else {
            ForEach(list, id: \.self) { c in row(c.event, c.at.formatted(date: .omitted, time: .standard)) }
        }
    }

    /// Shows what the ask did: the time it has been waiting, the status before
    /// and after, and the whole error (a FamilyControlsError's
    /// localizedDescription says nothing useful).
    private func allow() {
        before = AuthorizationCenter.shared.authorizationStatus
        authError = nil
        asking = Date()
        Task { @MainActor in
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                authError = "Returned with no error after \(elapsedAsking()) s."
            } catch {
                let ns = error as NSError
                authError = "Threw after \(elapsedAsking()) s: \(String(describing: error)) [\(ns.domain) \(ns.code)]"
            }
            asking = nil
            status = AuthorizationCenter.shared.authorizationStatus
            // The extension's notifications are the channel that shows it ran.
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
    }

    private func elapsedAsking() -> String {
        String(format: "%.1f", asking.map { Date().timeIntervalSince($0) } ?? 0)
    }

    /// Whether the embedded provisioning profile names the entitlement. The
    /// profile is a signed plist, so a byte search is enough; nil off a device.
    static let profileGrantsFamilyControls: String = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let d = try? Data(contentsOf: url) else { return "no profile (Simulator)" }
        return d.range(of: Data("com.apple.developer.family-controls".utf8)) != nil ? "yes" : "NO"
    }()

    private func refresh() {
        status = AuthorizationCenter.shared.authorizationStatus
        file = ScreenTimeLog.fileCrossings()
        defaults = ScreenTimeLog.defaultsCrossings()
        errors = ScreenTimeLog.writeErrors()
        startedAt = ScreenTimeLog.defaults?.object(forKey: ScreenTimeProbe.startedKey) as? Date
        usedAt = ScreenTimeLog.defaults?.object(forKey: ScreenTimeProbe.usedKey) as? Date
    }

    private func describe(_ s: AuthorizationStatus) -> String {
        switch s {
        case .approved: "approved"
        case .denied: "denied"
        case .notDetermined: "not asked"
        default: "\(s)"
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).monospaced() }
    }
}
