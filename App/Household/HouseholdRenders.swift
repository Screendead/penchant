import Store
import SwiftUI

enum HouseholdRenders {
    /// A fixed code and expiry, so the code page draws the same every run.
    static let invite = ShownInvite(
        invite: try! HouseholdInvite(code: Data((0..<16).map { UInt8($0 * 13 + 7) })),
        expiresAt: Date(timeIntervalSince1970: 1_797_005_700))

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("household", seed: .mealWeek) { _ in HouseholdScreen().door() },
            RenderCase("household-terminal", seed: .mealWeek, theme: .terminal) { _ in HouseholdScreen().door() },
            RenderCase("household-none", seed: .mealWeekAlone) { _ in HouseholdScreen().door() },
            RenderCase("household-locked", seed: .mealWeekAlone) { _ in HouseholdScreen(standing: .locked).door() },
            RenderCase("household-waiting", seed: .mealWeekAlone) { j in HouseholdScreen(standing: .open(members: [j.uid])).door() },
            RenderCase("household-share", seed: .mealWeek) { _ in HouseholdShareScreen().door() },
            RenderCase("household-start", seed: .mealWeekAlone) { _ in HouseholdStartFlow().door() },
            RenderCase("household-code", seed: .mealWeekAlone) { _ in HouseholdStartFlow(shown: invite).door() },
            RenderCase("household-join", seed: .mealWeekAlone) { _ in HouseholdJoinFlow(typing: true).door() },
            RenderCase("household-leave", seed: .mealWeek) { _ in HouseholdLeaveFlow().door() },
            RenderCase("household-leave-locked", seed: .mealWeek) { _ in HouseholdLeaveFlow(locked: true).door() },
        ]
    }
}

extension View {
    /// Renders and previews get a door that answers at once, so every primary is live.
    fileprivate func door() -> some View { environment(\.householdDoor, PreviewHouseholdDoor()) }
}

/// A household door that changes nothing: starting gives a household of one, inviting gives the render's code.
struct PreviewHouseholdDoor: HouseholdDoor {
    private static let opened = HouseholdOpened(
        record: HouseholdRecord(hid: "preview", members: ["me"], createdBy: "me", keyID: "", createdAtMs: nil),
        key: HouseholdKey.generate())

    func create() async throws(HouseholdRefusal) -> HouseholdOpened { Self.opened }
    func invite(to household: HouseholdOpened, sent: Bool) async throws(HouseholdRefusal) -> ShownInvite { HouseholdRenders.invite }
    func cancel(_ invite: ShownInvite, in household: HouseholdOpened) async {}
    func join(with invite: HouseholdInvite) async throws(HouseholdRefusal) -> HouseholdOpened { throw .offline }
    func bringIn(to household: HouseholdOpened) async throws(HouseholdRefusal) {}
    func copyOut(of household: HouseholdOpened) async throws(HouseholdRefusal) -> Int { 0 }
    func leave(hid: String, opened: HouseholdOpened?) async throws(HouseholdRefusal) { throw .offline }
    func moveToFreshKey(from household: HouseholdOpened) async throws(HouseholdRefusal) -> HouseholdOpened { household }
    func owedMove(in household: HouseholdOpened) async -> HouseholdOpened? { nil }
}
