import SwiftUI
import UIKit
import UserNotifications

// Probe 5: "Your reply is ready". After the person sends a message and leaves
// the app, does a background task begun at Send keep the app running long
// enough to post a local notification when a reply (simulated here by a timer)
// arrives 20 to 60 s later? The notification is added with no trigger at the
// moment the reply arrives, so it can only appear if the app was still running.
struct ReplyResult: Codable {
    var sentAt: Date
    var delay: Double
    var backgroundAt: Date?
    var firstRemaining: Double?     // backgroundTimeRemaining at the first tick in the background
    var lastTickAt: Date?
    var lastTickState: String?
    var expiredAt: Date?
    var returnedAt: Date?
    var replyAt: Date?
    var replyState: String?
    var posted: Bool?
    var postError: String?

    /// YES: the reply arrived on time with the app off screen and the
    /// notification was posted. NO: it arrived late (the app was suspended) or
    /// never, and the person came back. nil: still waiting, or the app was open.
    var passed: Bool? {
        if let r = replyAt {
            let onTime = r.timeIntervalSince(sentAt) < delay + 3
            if replyState == "active" { return nil }
            return onTime && posted == true
        }
        if returnedAt != nil || expiredAt != nil { return false }
        return nil
    }

    var granted: Double? {
        guard let b = backgroundAt else { return nil }
        let end = expiredAt ?? lastTickAt
        return end.map { $0.timeIntervalSince(b) }
    }
}

@MainActor
enum ReplyProbe {
    static let file = "reply-result.json"
    static let run = BackgroundRun()
    static var delays: [Double] {
        var d: [Double] = [20, 30, 45, 60]
        if let a = Args.double("replyDelay"), !d.contains(a) { d.insert(a, at: 0) }
        return d
    }

    static func load() -> ReplyResult? { ProbeFile.load(ReplyResult.self, file) }
    static func save(_ r: ReplyResult) { ProbeFile.save(r, file) }

    static func send(delay: Double) async -> String? {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return "Notifications are off for Probe. Turn them on in Settings." }
        let sent = Date()
        save(ReplyResult(sentAt: sent, delay: delay))
        run.onTick = { t in
            guard var r = load() else { return }
            r.backgroundAt = run.backgroundAt
            if t.state == "background", r.firstRemaining == nil { r.firstRemaining = t.remaining }
            r.lastTickAt = t.at
            r.lastTickState = t.state
            save(r)
            if r.replyAt == nil, t.at.timeIntervalSince(sent) >= delay { replyArrived() }
        }
        run.onExpire = { at in
            guard var r = load() else { return }
            r.expiredAt = at
            save(r)
        }
        run.onReturn = { at in
            guard var r = load() else { return }
            r.returnedAt = at
            save(r)
        }
        // A limit past the longest delay, so the run also measures how long the
        // system lets it go on.
        run.start(name: "probe.reply", limit: 300)
        return nil
    }

    private static func replyArrived() {
        guard var r = load() else { return }
        r.replyAt = Date()
        r.replyState = BackgroundRun.stateName(UIApplication.shared.applicationState)
        save(r)
        let content = UNMutableNotificationContent()
        content.title = "Probe"
        content.body = "Your reply is ready (\(Int(r.delay)) s)."
        content.sound = .default
        let req = UNNotificationRequest(identifier: "probe.reply", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req) { error in
            Task { @MainActor in
                guard var r = load() else { return }
                r.posted = error == nil
                r.postError = error.map { "\($0)" }
                save(r)
            }
        }
    }

    static func clear() {
        run.stop()
        ProbeFile.remove(file)
    }
}

struct ReplyProbeView: View {
    @Environment(\.scenePhase) private var phase
    @State private var result = ReplyProbe.load()
    @State private var delay: Double = Args.double("replyDelay") ?? 30
    @State private var message: String?
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        List {
            Section {
                Verdict(title: "Reply notified in background", value: result?.passed)
                if let r = result, r.replyState == "active" {
                    Text("The app was open when the reply came, so this run does not count. Leave the app right after Send.")
                        .foregroundStyle(.orange)
                }
            }
            Section("Steps") {
                Text("1. Pick a wait. 2. Tap Send. 3. Go to the Home Screen at once (swipe up) and use another app or leave the phone. 4. If \"Your reply is ready\" arrives, note it. 5. After 2 minutes open Probe › 5 and screenshot. Repeat with 60 s.")
                Picker("Reply arrives after", selection: $delay) {
                    ForEach(ReplyProbe.delays, id: \.self) { Text("\(Int($0)) s").tag($0) }
                }
                .pickerStyle(.segmented)
                Button("Send") {
                    Task {
                        message = await ReplyProbe.send(delay: delay)
                        result = ReplyProbe.load()
                    }
                }
                Button("Clear", role: .destructive) {
                    ReplyProbe.clear()
                    result = nil
                }
                if let message { Text(message).foregroundStyle(.red) }
            }
            if let r = result {
                Section("Record") {
                    row("Sent", clock(r.sentAt))
                    row("Reply due after", "\(Int(r.delay)) s")
                    row("Left the screen", clock(r.backgroundAt))
                    row("Time offered at first", r.firstRemaining.map { "\(Int($0)) s" } ?? "—")
                    row("Reply arrived", r.replyAt.map { "\(clock($0)), +\(Int($0.timeIntervalSince(r.sentAt).rounded())) s" } ?? "not yet")
                    row("App state then", r.replyState ?? "—")
                    row("Notification posted", r.posted.map { $0 ? "yes" : "no" } ?? "—")
                    if let e = r.postError { Text(e).font(.caption).monospaced() }
                    row("Background time ended", clock(r.expiredAt))
                    row("Last tick", r.lastTickAt.map { "\(clock($0)) \(r.lastTickState ?? "")" } ?? "—")
                    row("Time granted", r.granted.map { "\(Int($0.rounded())) s" } ?? "—")
                    row("Came back", clock(r.returnedAt))
                }
            }
        }
        .navigationTitle("Reply ready")
        .onReceive(tick) { _ in result = ReplyProbe.load() }
        .onChange(of: phase) { _, p in if p == .active { result = ReplyProbe.load() } }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).monospaced() }
    }
}
