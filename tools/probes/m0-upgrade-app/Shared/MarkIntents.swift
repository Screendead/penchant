import AppIntents
import Foundation

enum Marker {
    static let group = UserDefaults(suiteName: "group.com.screendead.penchant")!

    static func record(_ key: String) {
        let who = Bundle.main.bundleIdentifier ?? "?"
        group.set("\(who) pid \(getpid()) at \(Date().formatted(date: .omitted, time: .standard))", forKey: key)
    }
}

// Apple: a LiveActivityIntent run from a widget button is performed in the app's process.
struct MarkInAppIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Mark (LiveActivityIntent)"
    func perform() async throws -> some IntentResult {
        Marker.record("mark.liveActivityIntent")
        return .result()
    }
}

// Control: a plain AppIntent, which Apple says runs in the widget extension.
struct MarkPlainIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark (AppIntent)"
    func perform() async throws -> some IntentResult {
        Marker.record("mark.plainAppIntent")
        return .result()
    }
}
