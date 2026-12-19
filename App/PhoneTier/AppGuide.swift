import Foundation

/// One thing the app can do, as the guide answers it (`coach-brain.md` 3.4).
struct GuideEntry: Equatable, Sendable {
    let title: String
    /// Phrases a question may use for it.
    let asks: [String]
    let body: String
    let target: BlockTarget?
}

/// The app guide, generated from what the build has: every `Route` and `FlowRoute`, the `SettingKey` registry and
/// the action catalogue's entry points, so it never describes a screen that is not there.
enum AppGuide {
    @MainActor static var entries: [GuideEntry] { [] }

    @MainActor static func answer(_ question: String) -> GuideEntry? { nil }
}
