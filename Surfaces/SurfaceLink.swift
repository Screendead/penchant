import Foundation

/// Where a tap on a widget opens the app. Ids only.
enum SurfaceLink: Equatable, Sendable {
    case today
    case needs
    case checkIn(promptID: String)
    /// "What was going on?" for the entry a widget just logged.
    case entryNote(entryID: String)

    static let scheme = "penchant"

    var url: URL {
        let path =
            switch self {
            case .today: "today"
            case .needs: "needs"
            case .checkIn(let id): "checkin/\(id)"
            case .entryNote(let id): "entry/\(id)/note"
            }
        return URL(string: "\(Self.scheme)://\(path)")!
    }

    init?(_ url: URL) {
        guard url.scheme == Self.scheme, let host = url.host() else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch (host, parts.count) {
        case ("today", 0): self = .today
        case ("needs", 0): self = .needs
        case ("checkin", 1): self = .checkIn(promptID: parts[0])
        case ("entry", 2) where parts[1] == "note": self = .entryNote(entryID: parts[0])
        default: return nil
        }
    }
}
