@preconcurrency import FirebaseFirestore
import Foundation
import Testing
import StoreFirebase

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

@Test(.enabled(if: Emulators.enabled)) func aTerminatedFirestoreReopensWithTheSameSettings() async throws {
    let h = try Emulators.app("reopen", persistent: true)
    #expect(h.reopened().firestore === h.firestore)
    let uid = try await Emulators.signUp(h)
    try await h.firestore.terminate()
    try await h.firestore.clearPersistence()
    let next = h.reopened()
    #expect(next.firestore !== h.firestore)
    #expect(next.firestore.settings.host == h.firestore.settings.host)
    #expect(next.firestore.settings.isSSLEnabled == false)
    let doc = next.firestore.collection("keys").document(uid)
    _ = try await doc.getDocument(source: .server)
}
