import AppIntents
import Foundation
import Wire

/// The Watch Log control's tap. It runs on the Watch and only asks the phone, as a row tap does.
struct WatchLogIntent: AppIntent {
    static let title: LocalizedStringResource = "Log one"

    @Parameter(title: "Habit") var habitID: String?

    init() {}

    func perform() async throws -> some IntentResult { .result() }
}
