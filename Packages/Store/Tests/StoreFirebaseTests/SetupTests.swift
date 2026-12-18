@preconcurrency import FirebaseFirestore
import Foundation
import Testing
@testable import StoreFirebase

@Test func emulatorFlagRefusesALiveProject() {
    let emulators = FirebaseTarget.emulators(host: "127.0.0.1", firestorePort: 8080, authPort: 9099)
    #expect(throws: FirebaseSetupError.notDemoProject("screendead-vice-tracker")) {
        try FirebaseSetup.check(emulators, projectID: "screendead-vice-tracker")
    }
    #expect(throws: FirebaseSetupError.notDemoProject("")) { try FirebaseSetup.check(emulators, projectID: nil) }
    #expect(throws: Never.self) { try FirebaseSetup.check(emulators, projectID: "demo-tracker") }
    #expect(throws: Never.self) { try FirebaseSetup.check(.production, projectID: "screendead-vice-tracker") }
}

@Test func emulatorSetupNeverConfiguresALiveProject() {
    let options = Emulators.options(projectID: "screendead-vice-tracker")
    #expect(throws: FirebaseSetupError.notDemoProject("screendead-vice-tracker")) {
        _ = try FirebaseSetup.configure(Emulators.target, options: options, name: "refused")
    }
}

@Test(.enabled(if: Emulators.enabled)) func signsUpAndWritesAgainstTheEmulators() async throws {
    let h = try Emulators.app("spike")
    let uid = try await Emulators.signUp(h)
    #expect(!uid.isEmpty)
    #expect(h.firestore.settings.host.hasSuffix(":\(Emulators.firestorePort)"))
    #expect(h.firestore.settings.isSSLEnabled == false)
}
