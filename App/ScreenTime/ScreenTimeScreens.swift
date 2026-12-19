import Actions
import DeviceActivity
import Engine
import FamilyControls
import Kit
import Store
import SwiftUI
import UIKit
import Wire

struct ScreenTimeSettingsScreen: View {
    enum Shown: Equatable { case unavailable, off, on, denied }

    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.screenTime) private var screenTime
    @State private var shown: Shown?
    @State private var days = ScreenDays()
    @State private var picking = false

    init(shown: Shown? = nil) { _shown = State(initialValue: shown) }

    var body: some View {
        SettingsPage(title: "Screen Time") {
            VStack(alignment: .leading, spacing: 0) {
                switch shown {
                case nil: EmptyView()
                case .unavailable:
                    LinkRow("Not available on this device", chevron: false) {}.disabled(true)
                case .off, .denied:
                    SwitchRow(
                        "Log Screen Time", value: shown == .denied ? "Not allowed" : nil,
                        on: Binding(get: { false }, set: { if $0 { navigator.start(.screenTimeSetup) } }))
                case .on:
                    SwitchRow("Log Screen Time", on: Binding(get: { true }, set: { if !$0 { turnOff() } }))
                    LinkRow("What counts") { picking = true }
                    recent
                }
            }
            .padding(.top, Space.xxl)
        }
        .modifier(ScreenTimePicker(isPresented: $picking) { Task { await screenTime.watch() } })
        .task(id: navigator.flow == nil) { await load() }
    }

    @ViewBuilder private var recent: some View {
        let today = journal.today
        let kept = (0..<7).compactMap { back -> (DayKey, Int32)? in
            let day = today.adding(days: -back)
            return days.days[day.text]?.top.map { (day, $0) }
        }
        if !kept.isEmpty {
            VStack(spacing: 0) {
                ForEach(kept, id: \.0) { day, top in
                    LinkRow(journal.dayWords(day), value: ScreenStepWords.over(top), chevron: false) {}
                        .disabled(true)
                }
            }
            .padding(.top, Space.xl)
        }
    }

    private func load() async {
        days = ScreenDayStore.days(journal)
        switch await screenTime.access() {
        case .unavailable: shown = .unavailable
        case .denied: shown = .denied
        case .notAsked: shown = .off
        case .allowed: shown = await screenTime.hasSelection() ? .on : .off
        }
    }

    private func turnOff() {
        shown = .off
        Task { await screenTime.stop() }
    }
}

struct ScreenTimeSetupFlow: View {
    enum Step: Equatable { case ask, choose, denied, unavailable }

    @Environment(Navigator.self) private var navigator
    @Environment(\.screenTime) private var screenTime
    @State private var step: Step?
    @State private var busy = false
    @State private var picking = false

    init(step: Step? = nil) { _step = State(initialValue: step) }

    var body: some View {
        Group {
            switch step {
            case nil: Color.clear
            case .ask: ask
            case .choose: choose
            case .denied:
                FlowPage(
                    "Screen Time isn't allowed", lead: "Allow Penchant in Settings › Screen Time.",
                    leave: FlowAction("Close") { navigator.endFlow() },
                    primary: FlowAction("Try again", enabled: !busy) { allow() })
            case .unavailable:
                FlowPage(
                    "Screen Time isn't available on this device", centered: true,
                    primary: FlowAction("Close") { navigator.endFlow() })
            }
        }
        .changes(on: step)
        .modifier(ScreenTimePicker(isPresented: $picking) { chosen() })
        .task {
            guard step == nil else { return }
            switch await screenTime.access() {
            case .unavailable: step = .unavailable
            case .denied: step = .denied
            case .notAsked: step = .ask
            case .allowed: step = .choose
            }
        }
    }

    private var ask: some View {
        FlowPage(
            "Log Screen Time", page: 0, of: 2, leave: FlowAction("Not now") { navigator.endFlow() },
            primary: FlowAction("Allow", enabled: !busy) { allow() }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                ScreenLadderMarks()
                Text("Never which apps, and never the minutes.").type(TypeScale.body, .muted)
            }
        }
    }

    private var choose: some View {
        FlowPage(
            "Choose what counts", page: 1, of: 2, leave: FlowAction("Not now") { navigator.endFlow() },
            primary: FlowAction("Choose apps", enabled: !busy) { picking = true })
    }

    private func allow() {
        busy = true
        Task {
            let access = await screenTime.ask()
            busy = false
            switch access {
            case .allowed: step = .choose
            case .denied, .notAsked: step = .denied
            case .unavailable: step = .unavailable
            }
        }
    }

    private func chosen() {
        Task {
            guard await screenTime.hasSelection() else { return }
            await screenTime.watch()
            navigator.endFlow()
        }
    }
}

/// The ladder's steps as the person reads them.
enum ScreenStepWords {
    static func step(_ minutes: Int32) -> String {
        if minutes < 60 { return "\(minutes) min" }
        switch minutes % 60 {
        case 0: return "\(minutes / 60) h"
        case 30: return "\(minutes / 60)½ h"
        default: return "\(minutes) min"
        }
    }

    static func over(_ minutes: Int32) -> String { "Over \(step(minutes))" }
}

private struct ScreenLadderMarks: View {
    @Environment(\.look) private var look

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.xs) { marks(ScreenLadder.steps) }
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(spacing: Space.xs) { marks(Array(ScreenLadder.steps.prefix(3))) }
                HStack(spacing: Space.xs) { marks(Array(ScreenLadder.steps.suffix(3))) }
            }
            VStack(alignment: .leading, spacing: Space.xs) { marks(ScreenLadder.steps) }
        }
        .accessibilityElement(children: .combine)
    }

    private func marks(_ steps: [Int32]) -> some View {
        ForEach(steps, id: \.self) { step in
            Text(ScreenStepWords.step(step))
                .type(TypeScale.bodyS)
                .fixedSize()
                .padding(.horizontal, Space.s)
                .padding(.vertical, Space.xxs)
                .overlay(Capsule().stroke(look.palette.line.color, lineWidth: 1))
        }
    }
}

/// The system's app and category picker. It exists only over the live source; in previews and renders choosing
/// finishes at once, as the preview source already reports a selection once allowed.
private struct ScreenTimePicker: ViewModifier {
    @Binding var isPresented: Bool
    let done: () -> Void
    @Environment(\.screenTime) private var screenTime
    @State private var selection = FamilyActivitySelection()

    func body(content: Content) -> some View {
        if screenTime is ScreenTimeSource {
            content
                .familyActivityPicker(isPresented: $isPresented, selection: $selection)
                .onAppear { selection = ScreenTimeSource.saved() ?? FamilyActivitySelection() }
                .onChange(of: isPresented) { _, open in
                    guard !open else { return }
                    ScreenTimeSource.save(selection)
                    done()
                }
        } else {
            content.onChange(of: isPresented) { _, open in
                guard open else { return }
                isPresented = false
                done()
            }
        }
    }
}

/// Where sealed days are kept: `screenDays` in the journal, one record per local day, which syncs and is backed up.
@MainActor enum ScreenDayStore {
    /// The sealed device file days were kept in before they moved into the journal.
    static let oldFileName = "screen-days"

    /// The window's days, by `yyyy-MM-dd`.
    static func days(_ journal: JournalModel) -> ScreenDays {
        var out = ScreenDays()
        for record in journal.records[.screenDays] ?? [] {
            guard let o = record.opened, let day = o["day"]?.string, let list = o["steps"]?.array else { continue }
            let steps = list.compactMap { v -> ScreenStep? in
                guard let s = v.object, let step = s["step"]?.int, let at = s["at"]?.int else { return nil }
                return ScreenStep(step: Int32(clamping: step), at: at)
            }
            out.days[day] = ScreenDay(steps: steps)
        }
        return out
    }

    /// False unless every crossing's day is saved, so the crossings stay in the App Group for the next try.
    static func keep(_ crossings: [ScreenCrossing], in journal: JournalModel) async -> Bool {
        let model = journal.days
        let days = ScreenDays().adding(crossings) { ms in
            model.day(containing: Date(timeIntervalSince1970: Double(ms) / 1000)).text
        }
        return await keep(days, in: journal)
    }

    private static func keep(_ days: ScreenDays, in journal: JournalModel) async -> Bool {
        for (day, kept) in days.days.sorted(by: { $0.key < $1.key }) {
            let input = ScreenDayKeep.Input(
                day: day, steps: kept.steps.map { ScreenDayKeep.Step(step: Int64($0.step), at: $0.at) })
            let receipt = try? await journal.runner.run(
                ScreenDayKeep.self, input, ctx: journal.context(via: .sheet), confirmed: true)
            guard receipt?.outcome == .applied else { return false }
        }
        return true
    }

    /// Moves the days an earlier build kept on this phone into the journal, then removes the file.
    static func moveDeviceFile(_ journal: JournalModel) async {
        guard let file = journal.deviceFile(oldFileName), let days = file.read(ScreenDays.self) else { return }
        if await keep(days, in: journal) { file.delete() }
    }
}

/// Seals the steps the extension recorded into the journal, at launch and each time the app comes forward.
@MainActor enum ScreenTimeSealing {
    private static var draining = false

    static func attach(_ journal: JournalModel, _ screenTime: any ScreenTimeWatching) {
        Task { @MainActor [weak journal] in
            if await screenTime.access() == .allowed, await screenTime.hasSelection() { await screenTime.watch() }
            await drain(journal, screenTime)
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
                guard journal != nil else { return }
                await drain(journal, screenTime)
            }
        }
    }

    private static func drain(_ journal: JournalModel?, _ screenTime: any ScreenTimeWatching) async {
        guard let journal, !draining else { return }
        draining = true
        defer { draining = false }
        await ScreenDayStore.moveDeviceFile(journal)
        let crossings = await screenTime.crossings()
        guard !crossings.isEmpty, await ScreenDayStore.keep(crossings, in: journal) else { return }
        await screenTime.sealed(crossings.count)
    }
}

/// Family Controls and DeviceActivity for the app; the only code that imports them. The Simulator cannot grant
/// Family Controls, so there it reports unavailable.
struct ScreenTimeSource: ScreenTimeWatching {
    private static let selectionKey = "screenTime.selection"
    private static let group = "group.com.screendead.penchant"

    func access() async -> ScreenTimeAccess { await Self.status() }

    func ask() async -> ScreenTimeAccess {
        #if targetEnvironment(simulator)
            return .unavailable
        #else
            try? await Self.request()
            return await Self.status()
        #endif
    }

    func hasSelection() async -> Bool { await Self.chosen() }

    func watch() async { await Self.schedule() }

    func stop() async { await Self.unschedule() }

    func crossings() async -> [ScreenCrossing] {
        Self.container.map { ScreenCrossingLog.read(in: $0) } ?? []
    }

    func sealed(_ count: Int) async {
        if let container = Self.container { ScreenCrossingLog.drop(count, in: container) }
    }

    private static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    @MainActor private static func status() -> ScreenTimeAccess {
        #if targetEnvironment(simulator)
            return .unavailable
        #else
            switch AuthorizationCenter.shared.authorizationStatus {
            case .approved: return .allowed
            case .denied: return .denied
            default: return .notAsked
            }
        #endif
    }

    @MainActor private static func request() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }

    @MainActor private static func chosen() -> Bool { saved().map(counts) ?? false }

    private static func counts(_ selection: FamilyActivitySelection) -> Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty
            || !selection.webDomainTokens.isEmpty
    }

    @MainActor static func saved() -> FamilyActivitySelection? {
        UserDefaults.standard.data(forKey: selectionKey).flatMap {
            try? JSONDecoder().decode(FamilyActivitySelection.self, from: $0)
        }
    }

    @MainActor static func save(_ selection: FamilyActivitySelection) {
        UserDefaults.standard.set(try? JSONEncoder().encode(selection), forKey: selectionKey)
    }

    /// One daily activity with one event per step. Past use that day counts, so starting mid-day loses nothing; a
    /// restart can fire steps already passed today again, which the day fold ignores.
    @MainActor private static func schedule() {
        let center = DeviceActivityCenter()
        let activity = DeviceActivityName(ScreenLadder.activity)
        center.stopMonitoring([activity])
        guard status() == .allowed, let selection = saved(), counts(selection) else { return }
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        for step in ScreenLadder.steps {
            events[DeviceActivityEvent.Name(ScreenLadder.event(step))] = DeviceActivityEvent(
                applications: selection.applicationTokens, categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: DateComponents(hour: Int(step) / 60, minute: Int(step) % 60), includesPastActivity: true)
        }
        let day = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0), intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: true)
        try? center.startMonitoring(activity, during: day, events: events)
    }

    @MainActor private static func unschedule() {
        DeviceActivityCenter().stopMonitoring([DeviceActivityName(ScreenLadder.activity)])
        UserDefaults.standard.removeObject(forKey: selectionKey)
    }
}
