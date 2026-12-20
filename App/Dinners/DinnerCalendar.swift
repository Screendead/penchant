import EventKit
import Engine
import Foundation
import Store
import SwiftUI

/// The person's own calendar, as the dinners flow uses it: busy times (start and end, never a title) and the meal
/// blocks this phone adds. Each phone writes only to its own calendar.
protocol DinnerCalendar: Sendable {
    var hasAccess: Bool { get }
    /// Full access: finding its own events again needs reading them.
    func requestAccess() async -> Bool
    /// Busy spans over `interval`, leaving out all-day events, free time and the blocks Penchant added.
    func busy(in interval: DateInterval) async -> [BusySpan]
    /// Makes the calendar hold exactly `want` for `planID` (`CalendarSync`): moves its own events, deletes the ones
    /// nothing wants, adds only what is missing.
    func sync(_ want: [CalendarBlock], planID: String, within interval: DateInterval) async throws
}

final class EventKitDinnerCalendar: DinnerCalendar, @unchecked Sendable {
    static let shared = EventKitDinnerCalendar()
    private let store = EKEventStore()

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func requestAccess() async -> Bool {
        if hasAccess { return true }
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    private func events(in interval: DateInterval) -> [EKEvent] {
        guard hasAccess else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil))
    }

    func busy(in interval: DateInterval) async -> [BusySpan] {
        events(in: interval)
            .filter { !$0.isAllDay && $0.availability != .free && $0.url.flatMap(RecipeLink.init) == nil }
            .map { BusySpan(startMs: ms($0.startDate), endMs: ms($0.endDate)) }
            .filter { $0.startMs < $0.endMs }
    }

    func sync(_ want: [CalendarBlock], planID: String, within interval: DateInterval) async throws {
        guard hasAccess else { return }
        var byID: [String: EKEvent] = [:]
        var found: [CalendarSync.Found] = []
        for event in events(in: interval) {
            guard let link = event.url.flatMap(RecipeLink.init), let id = event.eventIdentifier else { continue }
            byID[id] = event
            found.append(
                .init(eventID: id, block: CalendarBlock(link: link, title: event.title ?? "", startMs: ms(event.startDate), endMs: ms(event.endDate))))
        }
        for step in CalendarSync.steps(want: want, found: found, planID: planID) {
            switch step {
            case .add(let block):
                let event = EKEvent(eventStore: store)
                event.calendar = store.defaultCalendarForNewEvents
                fill(event, block)
                try store.save(event, span: .thisEvent, commit: false)
            case .update(let id, let block):
                guard let event = byID[id] else { continue }
                fill(event, block)
                try store.save(event, span: .thisEvent, commit: false)
            case .delete(let id):
                guard let event = byID[id] else { continue }
                try store.remove(event, span: .thisEvent, commit: false)
            }
        }
        try store.commit()
    }

    private func fill(_ event: EKEvent, _ block: CalendarBlock) {
        event.title = block.title
        event.startDate = Date(timeIntervalSince1970: Double(block.startMs) / 1000)
        event.endDate = Date(timeIntervalSince1970: Double(block.endMs) / 1000)
        event.url = block.link.url
    }
}

/// A calendar in memory: previews, renders and tests.
final class MemoryDinnerCalendar: DinnerCalendar, @unchecked Sendable {
    private let lock = NSLock()
    private var access: Bool
    private var spans: [BusySpan]
    private(set) var events: [String: CalendarBlock] = [:]

    init(access: Bool = true, busy: [BusySpan] = []) {
        self.access = access
        spans = busy
    }

    var hasAccess: Bool { lock.withLock { access } }

    func requestAccess() async -> Bool { lock.withLock { access } }

    func busy(in interval: DateInterval) async -> [BusySpan] {
        let from = ms(interval.start), to = ms(interval.end)
        return lock.withLock { spans.filter { $0.endMs > from && $0.startMs < to } }
    }

    func sync(_ want: [CalendarBlock], planID: String, within interval: DateInterval) async throws {
        lock.withLock {
            let found = events.map { CalendarSync.Found(eventID: $0.key, block: $0.value) }
            for step in CalendarSync.steps(want: want, found: found, planID: planID) {
                switch step {
                case .add(let b): events[UUID().uuidString] = b
                case .update(let id, let b): events[id] = b
                case .delete(let id): events[id] = nil
                }
            }
        }
    }
}

private func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

extension EnvironmentValues {
    /// The live calendar; renders and previews set a `MemoryDinnerCalendar`.
    @Entry var dinnerCalendar: any DinnerCalendar = EventKitDinnerCalendar.shared
}
