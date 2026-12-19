import Kit
import SwiftUI
import WidgetKit
import Wire

/// "Next on your list": the top Need in the engine's Lock Screen words, never a habit, amount, mood or note, and the
/// check-in's answers while one is open. On the Lock Screen it shows the words only.
struct NextWidgetView: View {
    enum Size { case small, medium, lock }

    let state: SurfaceState?
    let size: Size
    let now: Date

    var body: some View {
        Group {
            if size == .lock { lock } else { home }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .widgetURL(SurfaceLink.needs.url)
        .surfaceLook(state)
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Next").type(TypeScale.label, .muted)
            if let next = state?.next {
                Text(next.words).type(size == .small ? TypeScale.displayM : TypeScale.displayL)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .widgetAccentable()
                // An open check-in needs the room at the largest text sizes.
                if next.more > 0, checkIn == nil || (size == .medium && week == nil) {
                    Text(more(next.more)).type(TypeScale.bodyS, .muted).lineLimit(1)
                }
            } else {
                Text("Nothing waiting").type(TypeScale.displayM, .muted)
            }
            if size == .medium, let week = week { Text(week).type(TypeScale.bodyS, .muted).lineLimit(1).minimumScaleFactor(0.8) }
            Spacer(minLength: 0)
            if let checkIn { NextCheckInButtons(checkIn: checkIn, twoRows: size == .small) }
        }
    }

    private var lock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Next").type(TypeScale.label).widgetAccentable()
            if let next = state?.next {
                Text(next.words).type(TypeScale.body).lineLimit(1)
                if next.more > 0 { Text(more(next.more)).type(TypeScale.bodyS).lineLimit(1) }
            } else {
                Text("Nothing waiting").type(TypeScale.body).lineLimit(1)
            }
        }
    }

    private func more(_ count: Int32) -> String { "\(count) more waiting" }

    /// The check-in while it is open: not before it is asked, not after it closes.
    private var checkIn: DueCheckIn? {
        guard let checkIn = state?.checkIn else { return nil }
        let at = now.timeIntervalSince1970
        return checkIn.promptedAt <= at && at < checkIn.closesAt ? checkIn : nil
    }

    /// The plan's week, nil without a plan.
    private var week: String? {
        let parts = [
            state?.weekStreak.flatMap { $0 < 1 ? nil : $0 == 1 ? "1 week in a row" : "\($0) weeks in a row" },
            state?.owed.map { $0 == 0 ? "Week done" : $0 == 1 ? "1 session left this week" : "\($0) sessions left this week" },
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension NextWidgetView.Size {
    init(_ family: WidgetFamily) {
        switch family {
        case .systemSmall: self = .small
        case .systemMedium: self = .medium
        default: self = .lock
        }
    }
}
