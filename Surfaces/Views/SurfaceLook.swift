import Kit
import SwiftUI
import Wire

extension View {
    /// Dresses a widget or a control in the theme the phone chose: colour, type and shape, nothing moving.
    func surfaceLook(_ state: SurfaceState?) -> some View { dressed(Theme.named(state?.theme ?? Theme.paper.id)) }
}

/// A snapshot and state for previews and renders: Coffee, Wine and Vape, a check-in due.
enum SurfacePreview {
    static let now = Date(timeIntervalSince1970: 1_797_674_400)

    static var snapshot: WidgetSnapshot {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        let made = now.addingTimeInterval(-90 * 86400)
        let habits = [("coffee", "Coffee", "cup", "cups"), ("wine", "Wine", "glass", "glasses"), ("vape", "Vape", "puff", "puffs")]
            .enumerated().map { index, h in
                WidgetSnapshot.Source(
                    id: h.0, name: h.1, unitOne: h.2, unitOther: h.3, createdAt: made.addingTimeInterval(Double(index)),
                    archived: false, locked: false)
            }
        let entries =
            [("coffee", -3600.0), ("coffee", -7200), ("vape", -1800), ("vape", -5400), ("vape", -9000), ("wine", -50_000)]
            .map { WidgetSnapshot.Entry(viceID: $0.0, measure: 1, at: now.addingTimeInterval($0.1)) }
        return WidgetSnapshot.build(uid: "preview", habits: habits, entries: entries, today: now, calendar: calendar)
    }

    static func state(theme: String = "paper", justLogged: Bool = false) -> SurfaceState {
        SurfaceState(
            theme: theme, next: NextNeed(kind: "checkIn", words: "Check-in", more: 2),
            checkIn: DueCheckIn(
                id: "preview-check-in", promptedAt: now.timeIntervalSince1970 - 600,
                closesAt: now.timeIntervalSince1970 + 3000),
            lastLog: justLogged ? LastLog(requestId: "AAAAAAAAAAAAAAAAAAAA", habitId: "coffee", at: now.timeIntervalSince1970 - 2) : nil)
    }
}
