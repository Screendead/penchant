import Foundation
import Store

/// Fourteen months of entries for previews and renders of History: coffee every day, wine at weekends with some
/// of it after midnight, a vape most days, and notes on a few. Stored shapes, written straight to the store so a
/// render does not run a thousand actions.
public enum HistorySeed {
    public static let days = 420

    /// `habits`: the ids of Coffee, Wine and Vape, in that order.
    public static func writes(uid: String, habits: [String], now: Date, timeZone: TimeZone, sealer: Sealer) -> [DocumentWrite] {
        guard habits.count == 3 else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let midnight = calendar.startOfDay(for: now)
        var out: [DocumentWrite] = []
        var n = 0
        func log(_ habit: String, _ quantity: Double, back: Int, hour: Int, minute: Int = 0, note: String? = nil, tags: [String] = []) {
            guard let day = calendar.date(byAdding: .day, value: -back, to: midnight),
                let at = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), at < now
            else { return }
            var content = EntryContent(JSONObject(), keepRest: true)
            content.note = note
            content.triggers = tags
            n += 1
            if let write = try? Writes.createEntry(
                id: "seed-history-\(n)", ownerID: uid, viceID: habit, measure: Measure.whole(Int(quantity)).stored(),
                createdAt: at, content: content, sealer: sealer)
            {
                out.append(write)
            }
        }
        // Day 1 and before are the base seed's (last night's wine, this morning's coffee).
        for back in 2..<days {
            let weekday = calendar.component(.weekday, from: calendar.date(byAdding: .day, value: -back, to: midnight)!)
            log(habits[0], back % 5 == 0 ? 3 : 2, back: back, hour: 8, minute: 10 + back % 40)
            // Friday and Saturday evenings; the Saturday night runs past midnight into Sunday.
            if weekday == 6 { log(habits[1], back < 120 ? 3 : 2, back: back, hour: 20, minute: 30) }
            if weekday == 7 {
                log(
                    habits[1], 2, back: back, hour: 21, note: back % 28 < 7 ? "Dinner at Sam's. Stayed later than I meant to." : nil,
                    tags: back % 14 < 7 ? ["social"] : [])
            }
            if weekday == 1 { log(habits[1], 1, back: back, hour: 0, minute: 40) }
            if weekday == 4, back % 21 < 7 { log(habits[1], 1, back: back, hour: 19, note: "Long day at work.", tags: ["work"]) }
            if back % 3 != 0 { log(habits[2], Double(3 + back % 4), back: back, hour: 13) }
        }
        return out
    }
}
