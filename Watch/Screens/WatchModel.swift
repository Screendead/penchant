import Foundation
import Observation
import Wire

/// How the Watch sends to the iPhone. The Watch holds no key, token or entry: it only asks.
protocol WatchSending: Sendable {
    /// Queued until the phone is reachable; delivered once.
    func send(_ message: WatchMessage)
    /// Sent only while the phone is reachable; false when it was not.
    func send(_ answer: WatchCheckInAnswer) async -> Bool
    /// Cancels a log still waiting to transfer. False when it had already gone.
    func cancel(id: String) -> Bool
}

/// What the Watch's screens read: the phone's last context, and this watch's own logs the phone has not counted.
@MainActor @Observable final class WatchModel {
    /// Undo stays this long after a tap.
    static let undoSeconds: TimeInterval = 8
    /// A log the phone has not counted after this long shows as waiting.
    static let waitingSeconds: TimeInterval = 20

    private(set) var context: WatchContext?
    private(set) var extras = WatchExtras()
    /// Logs made here that the phone's context does not list as received, oldest first.
    private(set) var uncounted: [WatchMessage] = [] { didSet { if uncounted != oldValue { keep?(uncounted) } } }
    /// The last log made here, which Undo takes back whether or not the phone has counted it.
    private var last: WatchMessage?
    /// Saves `uncounted`, which the complication adds to the phone's total and the next launch starts from.
    @ObservationIgnored var keep: (([WatchMessage]) -> Void)?
    /// The habit a complication was tapped for, so the list can scroll to it.
    var focus: String?
    /// The check-in answered here, so its row goes at once.
    private(set) var answeredCheckIn: String?

    /// Moved when the check-in's window opens or closes, since the clock is not observed.
    private var edges = 0
    @ObservationIgnored private var edgeTask: Task<Void, Never>?
    @ObservationIgnored private let sender: any WatchSending
    @ObservationIgnored let clock: @Sendable () -> Date
    /// The Watch's local days, for the phone's `day`.
    @ObservationIgnored var calendar = Calendar.current

    init(
        context: WatchContext? = nil, extras: WatchExtras = WatchExtras(), sender: any WatchSending,
        clock: @escaping @Sendable () -> Date = Date.init
    ) {
        self.context = context
        self.extras = extras
        self.sender = sender
        self.clock = clock
        scheduleEdge()
    }

    /// Logs an earlier run left uncounted; `uncounted` made since stay after them.
    func restore(_ saved: [WatchMessage]) {
        let week = clock().timeIntervalSince1970 - 7 * 86_400
        let ids = Set(uncounted.map(\.id))
        uncounted = saved.filter { $0.at > week && $0.uid == context?.uid && !ids.contains($0.id) } + uncounted
    }

    var signedIn: Bool { context?.uid != nil }
    var habits: [WatchContext.Habit] { Array((context?.habits ?? []).prefix(8)) }

    /// A new application context from the phone. Anything but version 1 keeps the last one.
    func take(_ dictionary: [String: Any]) {
        guard let next = WatchContext(dictionary: dictionary) else { return }
        context = next
        extras = WatchExtras(dictionary: dictionary)
        uncounted.removeAll { next.received.contains($0.id) || $0.uid != next.uid }
        if last?.uid != next.uid { last = nil }
        if extras.checkIn?.id != answeredCheckIn { answeredCheckIn = nil }
        scheduleEdge()
    }

    private func scheduleEdge() {
        edgeTask?.cancel()
        edgeTask = nil
        guard let due = extras.checkIn else { return }
        let now = clock().timeIntervalSince1970
        guard let at = [due.promptedAt, due.closesAt].filter({ $0 > now }).min() else { return }
        edgeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(at - now + 0.05))
            guard !Task.isCancelled, let self else { return }
            self.edges += 1
            self.scheduleEdge()
        }
    }

    /// The phone's count, whatever its day, plus this watch's logs it has not counted; `today(_:)` applies the day rule.
    func total(_ habit: WatchContext.Habit) -> Double {
        habit.today + Double(uncounted.filter { $0.viceID == habit.id && $0.op == .log }.count)
    }

    /// The phone's totals are for a day other than today here, so they count for nothing.
    var phoneDayIsStale: Bool {
        guard let day = context?.day else { return false }
        return day != dayKey(clock())
    }

    /// Today's total for a row: the phone's count while it is for today, plus this watch's logs made today that
    /// it has not counted. On a day the phone has not reported, only this watch's logs.
    func today(_ habit: WatchContext.Habit) -> Double {
        let key = dayKey(clock())
        let mine = uncounted.filter {
            $0.viceID == habit.id && $0.op == .log && dayKey(Date(timeIntervalSince1970: $0.at)) == key
        }.count
        return (phoneDayIsStale ? 0 : habit.today) + Double(mine)
    }

    func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    func isWaiting(_ habit: WatchContext.Habit) -> Bool {
        let now = clock().timeIntervalSince1970
        return uncounted.contains { $0.viceID == habit.id && now - $0.at > Self.waitingSeconds }
    }

    /// The log Undo would take back, while its 8 s last.
    var undoable: WatchMessage? {
        guard let last, clock().timeIntervalSince1970 - last.at < Self.undoSeconds else { return nil }
        return last
    }

    func log(_ habit: WatchContext.Habit) {
        guard let uid = context?.uid else { return }
        let message = WatchMessage(
            op: .log, id: ActionRequest.mintID(), uid: uid, viceID: habit.id, at: clock().timeIntervalSince1970)
        uncounted.append(message)
        last = message
        sender.send(message)
    }

    /// Cancels the transfer if it has not gone, else sends an undo.
    func undo() {
        guard let last = undoable else { return }
        self.last = nil
        uncounted.removeAll { $0.id == last.id }
        if !sender.cancel(id: last.id) {
            sender.send(WatchMessage(op: .undo, id: last.id, uid: last.uid, viceID: last.viceID, at: clock().timeIntervalSince1970))
        }
    }

    /// The due check-in, only while the phone says it takes the answer and its window is open.
    var checkIn: DueCheckIn? {
        _ = edges
        return checkInNow
    }

    private var checkInNow: DueCheckIn? {
        guard extras.caps.contains(WatchExtras.checkInCap), let due = extras.checkIn, due.id != answeredCheckIn,
            due.promptedAt <= clock().timeIntervalSince1970, due.open(at: clock())
        else { return nil }
        return due
    }

    /// False when the phone could not be reached: the row stays.
    func answer(_ value: Int32) async -> Bool {
        guard let due = checkIn, let uid = context?.uid else { return false }
        let sent = await sender.send(
            WatchCheckInAnswer(id: due.id, uid: uid, answer: value, at: clock().timeIntervalSince1970))
        if sent { answeredCheckIn = due.id }
        return sent
    }
}

/// Sends nowhere; for previews and renders.
struct PreviewWatchSender: WatchSending {
    func send(_ message: WatchMessage) {}
    func send(_ answer: WatchCheckInAnswer) async -> Bool { true }
    func cancel(id: String) -> Bool { true }
}

extension WatchModel {
    /// Coffee, Wine and Vape at the preview clock, with a check-in due when `checkIn`.
    static func preview(checkIn: Bool = false, theme: String = "paper") -> WatchModel {
        let now = Date(timeIntervalSince1970: 1_797_674_400)
        let habits = [("coffee", "Coffee", "cup", "cups", 2.0), ("wine", "Wine", "glass", "glasses", 0), ("vape", "Vape", "puff", "puffs", 3)]
            .enumerated().map { index, h in
                WatchContext.Habit(
                    id: h.0, name: h.1, unitOne: h.2, unitOther: h.3, slot: Int32(index), style: "filled", today: h.4)
            }
        let due = DueCheckIn(id: "preview-check-in", promptedAt: now.timeIntervalSince1970 - 600, closesAt: now.timeIntervalSince1970 + 3000)
        return WatchModel(
            context: WatchContext(uid: "preview", day: "2026-12-19", habits: habits, received: []),
            extras: WatchExtras(caps: checkIn ? [WatchExtras.checkInCap] : [], checkIn: checkIn ? due : nil, theme: theme),
            sender: PreviewWatchSender(), clock: { now })
    }
}
