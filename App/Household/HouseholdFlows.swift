import Actions
import Kit
import Store
import SwiftUI

/// Start or invite: what you share, then the code as a QR and as text, until the other person joins. `again` shows a code
/// at once for the phone of someone already in the household that can no longer open it.
struct HouseholdStartFlow: View {
    var again = false
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.householdDoor) private var door
    @State private var chosen: HouseholdWords.Chosen?
    @State private var shown: ShownInvite?
    @State private var made: HouseholdOpened?
    @State private var sent = false
    @State private var busy = false
    @State private var problem: String?
    /// When the shown code runs out, a new one is offered in its place.
    @State private var expired = false

    /// `shown` opens on the code, for renders.
    init(again: Bool = false, shown: ShownInvite? = nil) {
        self.again = again
        _shown = State(initialValue: shown)
    }

    var body: some View {
        FlowSteps(shown, id: shown == nil ? 0 : joined == nil ? 1 : 2, content: page)
            .task { if again, shown == nil { show() } }
            .task(id: shown?.expiresAt) {
                expired = false
                guard let until = shown?.expiresAt, (try? await Task.sleep(for: .seconds(max(0, until.timeIntervalSinceNow)))) != nil else { return }
                expired = true
            }
    }

    @ViewBuilder private func page(_ shown: ShownInvite?) -> some View {
        if let shown {
            if let partner = joined {
                FlowPage("\(journal.memberName(partner)) joined", centered: true, primary: FlowAction("Done") { navigator.endFlow() })
            } else {
                code(shown)
            }
        } else if again {
            FlowPage(
                "Pair a device again", lead: problem, leave: FlowAction("Close") { navigator.endFlow() },
                primary: problem == nil ? nil : FlowAction("Try again", enabled: !busy) { show() })
        } else {
            FlowPage(
                "What you share", page: 0, of: 2, leave: FlowAction("Close") { navigator.endFlow() },
                primary: FlowAction("Show the code", enabled: door != nil && !busy) { start() }
            ) {
                HouseholdShareRows(chosen: Binding(get: { chosen ?? HouseholdWords.chosen(journal) }, set: { chosen = $0 }))
                if let problem { Text(problem).type(TypeScale.body, .danger).padding(.top, Space.l) }
            }
        }
    }

    private var joined: String? {
        guard !again, case .open(let members) = HouseholdWords.standing(journal), members.count > 1 else { return nil }
        return members.first { $0 != journal.uid }
    }

    private func code(_ shown: ShownInvite) -> some View {
        FlowPage(
            expired ? "This code has run out" : sent ? "Send them the code" : again ? "Scan this on the other phone" : "Show them this code",
            lead: again && !expired ? "Settings, What you track, Food settings, Household, Pair again with a code." : nil, page: again ? 0 : 1, of: again ? 1 : 2,
            leave: FlowAction("Close") {
                if !sent, let door, let opened = made ?? journal.household?.opened { Task { await door.cancel(shown, in: opened) } }
                navigator.endFlow()
            },
            primary: expired ? FlowAction("Show a new code", enabled: !busy) { show() } : nil,
            secondary: sent || expired ? nil : FlowAction("Send it instead", enabled: !busy) { send() }
        ) {
            if !expired {
                VStack(alignment: .leading, spacing: Space.l) {
                    if !sent { HouseholdQR(payload: shown.invite.qrPayload) }
                    Text(Self.twoLines(shown.invite.text)).type(TypeScale.displayM).textSelection(.enabled)
                    Text("Works until \(shown.expiresAt.formatted(date: sent ? .abbreviated : .omitted, time: .shortened))")
                        .type(TypeScale.body, .muted)
                    if sent {
                        ShareLink(item: shown.invite.text) { Text("Send the code").type(TypeScale.rowTitle, .accent) }
                            .frame(minHeight: Sizes.hitTarget)
                    }
                    if let problem { Text(problem).type(TypeScale.body, .danger) }
                }
            }
        }
    }

    /// The code's eight groups as two lines of four, so no group breaks across lines.
    static func twoLines(_ code: String) -> String {
        let groups = code.split(separator: "-")
        guard groups.count > 4 else { return code }
        return groups.prefix(4).joined(separator: "-") + "-\n" + groups.dropFirst(4).joined(separator: "-")
    }

    private func start() {
        guard let door else { return }
        busy = true
        problem = nil
        let choice = chosen ?? HouseholdWords.chosen(journal)
        Task {
            defer { busy = false }
            guard await journal.run(HouseholdSetShares.self, choice.input) != nil else { return }
            do {
                var opened = journal.household?.opened
                if opened == nil { opened = try await door.create() }
                if let opened {
                    made = opened
                    shown = try await door.invite(to: opened, sent: false)
                }
            } catch {
                problem = HouseholdWords.refusal(error)
            }
        }
    }

    /// A fresh code for the household as it is, in place of any shown.
    private func show() {
        guard let door, let opened = made ?? journal.household?.opened else { return }
        busy = true
        problem = nil
        let old = shown
        Task {
            defer { busy = false }
            do {
                shown = try await door.invite(to: opened, sent: false)
                sent = false
                if let old { await door.cancel(old, in: opened) }
            } catch {
                problem = HouseholdWords.refusal(error)
            }
        }
    }

    private func send() {
        guard let door, let opened = made ?? journal.household?.opened, let old = shown else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let next = try await door.invite(to: opened, sent: true)
                await door.cancel(old, in: opened)
                shown = next
                sent = true
            } catch {
                problem = HouseholdWords.refusal(error)
            }
        }
    }
}

/// Join: scan the other phone's code, or type it, then what you share. A phone pairing again goes back in as it was.
struct HouseholdJoinFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.householdDoor) private var door
    @State private var code = ""
    @State private var typing: Bool
    @State private var busy = false
    @State private var problem: String?
    /// Joined: what is shared, as it is being chosen.
    @State private var chosen: HouseholdWords.Chosen?

    init(typing: Bool = !HouseholdScanner.available) { _typing = State(initialValue: typing) }

    var body: some View { FlowSteps(chosen == nil ? typing ? 1 : 0 : 2) { page($0) } }

    @ViewBuilder private func page(_ step: Int) -> some View {
        if step == 2 {
            FlowPage(
                "What you share",
                primary: FlowAction("Done", enabled: !busy) {
                    guard let chosen else { return }
                    busy = true
                    Task {
                        _ = await journal.run(HouseholdSetShares.self, chosen.input)
                        navigator.endFlow()
                    }
                }
            ) {
                HouseholdShareRows(chosen: Binding(get: { chosen ?? HouseholdWords.chosen(journal) }, set: { chosen = $0 }))
            }
        } else if step == 1 {
            FlowPage(
                "Type the code", leave: FlowAction("Close") { navigator.endFlow() },
                primary: FlowAction("Join", enabled: door != nil && !busy && HouseholdInvite.parse(code) != nil) {
                    HouseholdInvite.parse(code).map(join)
                }
            ) {
                KitField("ABCD-EFGH-…", text: $code, kind: .code).startsTyping()
                if let problem { Text(problem).type(TypeScale.body, .danger).padding(.top, Space.l) }
            }
        } else {
            FlowPage(
                "Scan their code", leave: FlowAction("Close") { navigator.endFlow() },
                secondary: FlowAction("Type it instead") { self.typing = true }
            ) {
                HouseholdScanner { payload in
                    if !busy, let invite = HouseholdInvite.parse(payload) { join(invite) }
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card))
                if let problem { Text(problem).type(TypeScale.body, .danger).padding(.top, Space.l) }
            }
        }
    }

    private func join(_ invite: HouseholdInvite) {
        guard let door else { return }
        busy = true
        problem = nil
        let again = if case .locked = HouseholdWords.standing(journal) { true } else { false }
        Task {
            defer { busy = false }
            do {
                _ = try await door.join(with: invite)
                if again { navigator.endFlow() } else { chosen = HouseholdWords.chosen(journal) }
            } catch {
                problem = HouseholdWords.refusal(error)
            }
        }
    }
}

/// Leave: keep a copy of the kitchen and the plan, or not; then leave. Works with the household's key locked, when
/// nothing can be copied.
struct HouseholdLeaveFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.householdDoor) private var door
    /// For renders: a phone that cannot open the household.
    var locked: Bool?
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        let standing = journal.household?.standing
        let isLocked: Bool = locked ?? { if case .locked = standing { true } else { false } }()
        FlowPage(
            isLocked ? "Leave the household?" : "Keep a copy of the kitchen and the plan?",
            leave: FlowAction("Close") { navigator.endFlow() }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                if isLocked {
                    ChoiceRow("Leave") { leave(copy: false) }
                } else {
                    ChoiceRow("Copy them, then leave") { leave(copy: true) }
                    ChoiceRow("Leave without a copy") { leave(copy: false) }
                }
            }
            .disabled(busy || door == nil)
            if let problem { Text(problem).type(TypeScale.body, .danger).padding(.top, Space.l) }
        }
    }

    private func leave(copy: Bool) {
        guard let door else { return }
        let opened = journal.household?.opened
        let hid: String? =
            switch journal.household?.standing {
            case .open(let o): o.hid
            case .locked(let hid, _): hid
            default: nil
            }
        guard let hid else { return navigator.endFlow() }
        busy = true
        problem = nil
        Task {
            defer { busy = false }
            do {
                if copy, let opened { _ = try await door.copyOut(of: opened) }
                try await door.leave(hid: hid, opened: opened)
                navigator.endFlow()
            } catch {
                problem = HouseholdWords.refusal(error)
            }
        }
    }
}
