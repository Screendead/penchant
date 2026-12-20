import Engine
import Foundation
import LocalAuthentication

/// `.deviceOwnerAuthentication`: biometry first if available and enrolled, else the passcode.
/// https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication
/// https://developer.apple.com/documentation/localauthentication/lacontext/canevaluatepolicy(_:error:)
struct LiveDeviceOwnerAuth: DeviceOwnerAuthing, DeviceCheckNaming {
    func canAsk() -> Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

    func ask(reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    /// `biometryType` is only meaningful after a biometric policy evaluates; one that fails (none enrolled, locked
    /// out) means the passcode is what gets asked.
    func deviceCheck() -> DeviceCheck {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .passcode }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        default: return .passcode
        }
    }
}
