import Actions
import Kit
import Store
import SwiftUI

/// Start or invite: what you share, then the code as a QR and as text, until the other person joins.
struct HouseholdStartFlow: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.householdDoor) private var door
    @State private var chosen: HouseholdWords.Chosen?
    @State private var shown: ShownInvite?
    @State private var made: HouseholdOpened?
    @State private var sent = false
    @State private var busy = false
    @State private var problem: String?

    /// `shown` opens on the code, for renders.
    init(shown: ShownInvite? = nil) { _shown = State(initialValue: shown) }

    var body: some View {
        FlowSteps(shown, id: shown == nil ? 0 : joined == nil ? 1 : 2, content: page)
    }

    @ViewBuilder private func page(_ shown: ShownInvite?) -> some View {
        if let shown {
            if let partner = joined {
                FlowPage("\(journal.memberName(partner)) joined", centered: true, primary: FlowAction("Done") { navigator.endFlow() })
            } else {
                code(shown)
            }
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
        guard case .open(let members) = HouseholdWords.standing(journal), members.count > 1 else { return nil }
        return members.first { $0 != journal.uid }
    }

    private func code(_ shown: ShownInvite) -> some View {
        FlowPage(
            sent ? "Send them the code" : "Show them this code", page: 1, of: 2,
            leave: FlowAction("Close") {
                if !sent, let door, let opened = made ?? journal.household?.opened { Task { await door.cancel(shown, in: opened) } }
                navigator.endFlow()
            },
            secondary: sent ? nil : FlowAction("Send it instead", enabled: !busy) { send() }
        ) {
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

/// Join: scan the other phone's code, or type it.
struct HouseholdJoinFlow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(\.householdDoor) private var door
    @State private var code = ""
    @State private var typing: Bool
    @State private var busy = false
    @State private var problem: String?

    init(typing: Bool = !HouseholdScanner.available) { _typing = State(initialValue: typing) }

    var body: some View { FlowSteps(typing, content: page) }

    @ViewBuilder private func page(_ typing: Bool) -> some View {
        if typing {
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
        Task {
            defer { busy = false }
            do {
                _ = try await door.join(with: invite)
                navigator.endFlow()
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
