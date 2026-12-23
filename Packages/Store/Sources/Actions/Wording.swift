import Foundation
import Store

/// The words a receipt is built from, as the Flutter app says them (`lib/data/unit.dart`, `lib/writes/log_one.dart`).
enum Wording {
    /// "2 drinks", "1 cup", "1.5 glasses". English plural rules whatever the region, as the Flutter app.
    static func amount(_ count: Double, of habit: Habit?, ctx: ActionContext) -> String {
        "\(number(count, ctx: ctx)) \(unit(count, of: habit))"
    }

    /// "2 glasses of Wine", "3 vapes", "Cannabis": an amount with the habit it is of.
    static func logged(_ count: Double, of habit: Habit?, ctx: ActionContext) -> String {
        amountPhrase(number(count, ctx: ctx), unit: unit(count, of: habit), name: name(habit))
    }

    private static func unit(_ count: Double, of habit: Habit?) -> String {
        if let custom = habit?.unitLabel { return count == 1 ? habit?.unitSingular ?? custom : custom }
        let unit = (habit?.unit ?? .item).rawValue
        return count == 1 ? unit : unit + "s"
    }

    static func number(_ x: Double, ctx: ActionContext) -> String {
        let f = NumberFormatter()
        f.locale = ctx.locale
        f.numberStyle = .decimal
        f.maximumFractionDigits = 3
        return f.string(from: NSNumber(value: x)) ?? String(x)
    }

    /// "" today, " yesterday", or " on 3 March", then " at 21:40" (24-hour, as the dial).
    static func when(_ date: Date, ctx: ActionContext) -> String {
        let day = ctx.day(of: date)
        let days = day.days(to: ctx.today)
        let f = DateFormatter()
        f.locale = ctx.locale
        f.timeZone = ctx.timeZone
        f.calendar = ctx.calendar
        f.dateFormat = "HH:mm"
        let time = f.string(from: date)
        switch days {
        case 0: return " at \(time)"
        case 1: return " yesterday at \(time)"
        default:
            f.setLocalizedDateFormatFromTemplate("dMMMM")
            return " on \(f.string(from: date)) at \(time)"
        }
    }

    static func day(_ day: DayKey, ctx: ActionContext) -> String {
        switch day.days(to: ctx.today) {
        case 0: return "today"
        case 1: return "yesterday"
        default:
            let f = DateFormatter()
            f.locale = ctx.locale
            f.calendar = ctx.calendar
            f.timeZone = ctx.timeZone
            f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
            let date = ctx.calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
            return f.string(from: date)
        }
    }

    static func name(_ habit: Habit?) -> String { habit?.name ?? "that habit" }
}
