import Engine
import EventKit
import Foundation
import os
import Store

/// The calendar through EventKit with full access: each day's busy minutes (overlaps counted once, all-day events
/// left out), busy minutes from 17:00, how many events and how many people. Titles, notes, places and names are
/// never read. Read on each run; nothing is kept.
struct LiveCalendar: CalendarSource {
    /// Allowed since launch: the system goes on giving the old answer until the app is opened again.
    private static let granted = OSAllocatedUnfairLock(initialState: false)

    func access() -> CalendarAccess {
        if Self.granted.withLock({ $0 }) { return .allowed }
        return status()
    }

    private func status() -> CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    func ask() async -> CalendarAccess {
        let granted = (try? await EKEventStore().requestFullAccessToEvents()) ?? false
        guard granted else { return status() }
        Self.granted.withLock { $0 = true }
        return .allowed
    }

    func meetingEnded(before at: Date) async -> Bool {
        guard access() == .allowed else { return false }
        let store = EKEventStore()
        // A day back, so an event that began well before the hour is found.
        let near = store.predicateForEvents(withStart: at.addingTimeInterval(-86_400), end: at.addingTimeInterval(60), calendars: nil)
        return store.events(matching: near).contains { event in
            guard !event.isAllDay, let start = event.startDate, let end = event.endDate else { return false }
            return end.timeIntervalSince(start) >= 15 * 60 && end <= at && at < end.addingTimeInterval(3600)
        }
    }

    func days(_ range: ClosedRange<DayKey>, in zone: TimeZone) async -> [CalendarDay] {
        guard access() == .allowed else { return [] }
        let model = DayModel(timeZone: zone)
        let store = EKEventStore()
        let predicate = store.predicateForEvents(
            withStart: model.start(of: range.lowerBound), end: model.start(of: range.upperBound.adding(days: 1)), calendars: nil)
        let spans: [(start: Date, end: Date, people: Int)] = store.events(matching: predicate).compactMap { event in
            guard !event.isAllDay, let start = event.startDate, let end = event.endDate, end > start else { return nil }
            return (start, end, event.attendees?.count ?? 0)
        }
        var out: [CalendarDay] = []
        var day = range.lowerBound
        while day <= range.upperBound {
            let from = model.start(of: day)
            let to = model.start(of: day.adding(days: 1))
            let evening = from.addingTimeInterval(17 * 3600)
            let mine = spans.filter { $0.end > from && $0.start < to }
            let clipped = mine.map { (max($0.start, from), min($0.end, to)) }
            out.append(CalendarDay(
                day: day, busyMinutes: Self.minutes(clipped), eveningBusyMinutes: Self.minutes(clipped, from: evening),
                events: mine.count, people: mine.reduce(0) { $0 + $1.people }))
            day = day.adding(days: 1)
        }
        return out
    }

    func busy(from: Date, to: Date) async -> [DateInterval] {
        guard access() == .allowed else { return [] }
        let store = EKEventStore()
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: nil)).compactMap { event in
            guard !event.isAllDay, let start = event.startDate, let end = event.endDate, end > start else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    /// Minutes covered by any span at or after `from`, overlaps counted once.
    static func minutes(_ spans: [(Date, Date)], from: Date = .distantPast) -> Int {
        let cut = spans.compactMap { s, e -> (Date, Date)? in
            let a = max(s, from)
            return e > a ? (a, e) : nil
        }.sorted { $0.0 < $1.0 }
        var total: TimeInterval = 0
        var open: (Date, Date)?
        for (s, e) in cut {
            if let o = open, s <= o.1 {
                open = (o.0, max(o.1, e))
            } else {
                if let o = open { total += o.1.timeIntervalSince(o.0) }
                open = (s, e)
            }
        }
        if let o = open { total += o.1.timeIntervalSince(o.0) }
        return Int((total / 60).rounded())
    }
}
