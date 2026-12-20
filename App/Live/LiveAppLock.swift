import Foundation
import LocalAuthentication

/// `.deviceOwnerAuthentication`: biometry first if available and enrolled, else the passcode.
struct LiveDeviceOwnerAuth: DeviceOwnerAuthing {
    func canAsk() -> Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

    func ask(reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }
}
