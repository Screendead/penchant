import SwiftUI

// Hosts the Store's emulator tests in an iOS Simulator: a test bundle without a host app has no keychain
// entitlement, and Firebase Auth keeps the signed-in user in the keychain.
@main
struct HostApp: App {
    var body: some Scene { WindowGroup { Text("Store emulator tests") } }
}
