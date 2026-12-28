import Foundation

/// App lock as a state machine over what the scene and the device report (`history-and-settings.md` section 8).
/// It covers the app only: widgets, Controls, the Watch and log intents keep showing and logging tallies, and a
/// notification tap, a link or an intent that opens the app lands behind the cover and carries on once it lifts.
public struct AppLock: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case off
        /// `asking`: the system's sheet is up.
        case locked(asking: Bool)
        case open
    }

    public enum Event: Equatable, Sendable {
        /// The scene left the foreground: the app switcher, another app, the lock button, or the system's own sheet.
        case becameInactive(at: Date)
        /// `deviceCanAsk` is false when the phone has no passcode.
        case becameActive(at: Date, deviceCanAsk: Bool)
        /// The system's sheet answered.
        case asked(passed: Bool)
        /// The cover's button.
        case unlockTapped
        /// The switch, after its one check passed (on) or with no check (off). The coach never sends this: App lock
        /// is UI-only.
        case switched(on: Bool)
    }

    public enum Effect: Equatable, Sendable {
        case none
        /// Raise the system's sheet (`.deviceOwnerAuthentication`: biometry if enrolled, else the passcode).
        case ask
        /// The passcode is gone, so the lock turned itself off: store the setting off and say so in the strip.
        case turnedItselfOff
    }

    /// Away this long, the app locks again.
    public static let awayLimit: TimeInterval = 60

    public private(set) var phase: Phase
    /// The scene is not active: the switcher's snapshot must show the cover, locked or not.
    public private(set) var inactive = false
    private var awaySince: Date?
    /// The cover asks once by itself, then waits for its button.
    private var askedUnprompted = false

    /// `on` is the per-device setting, read before the first frame so a locked journal never flashes.
    public init(on: Bool) { phase = on ? .locked(asking: false) : .off }

    public var on: Bool { phase != .off }

    /// Whether the cover is drawn above the root.
    public var covered: Bool {
        switch phase {
        case .off: false
        case .locked: true
        case .open: inactive
        }
    }

    public mutating func handle(_ event: Event) -> Effect {
        switch (event, phase) {
        case (.switched(let on), _):
            phase = on ? .open : .off
            awaySince = nil
            askedUnprompted = false
            return .none
        case (_, .off):
            return .none
        case (.becameInactive(let at), .open):
            inactive = true
            if awaySince == nil { awaySince = at }
            return .none
        case (.becameInactive, .locked):
            // The system's sheet makes the scene inactive too, and must not start the clock.
            inactive = true
            return .none
        case (.becameActive(let at, let deviceCanAsk), _):
            inactive = false
            guard deviceCanAsk else {
                phase = .off
                awaySince = nil
                return .turnedItselfOff
            }
            if phase == .open {
                defer { awaySince = nil }
                guard let awaySince, at.timeIntervalSince(awaySince) >= Self.awayLimit else { return .none }
                phase = .locked(asking: false)
                askedUnprompted = false
            }
            guard phase == .locked(asking: false), !askedUnprompted else { return .none }
            askedUnprompted = true
            phase = .locked(asking: true)
            return .ask
        case (.asked(let passed), .locked):
            phase = passed ? .open : .locked(asking: false)
            if passed { askedUnprompted = false }
            return .none
        case (.unlockTapped, .locked(asking: false)):
            phase = .locked(asking: true)
            return .ask
        case (.asked, .open), (.unlockTapped, _):
            return .none
        }
    }
}

/// What `.deviceOwnerAuthentication` asks for first on this phone: biometry when it is there and enrolled, else
/// the passcode. The words name it, so the switch never promises Face ID on a phone that asks for the passcode.
public enum DeviceCheck: Equatable, Sendable {
    case faceID, touchID, opticID, passcode

    var name: String? {
        switch self {
        case .faceID: "Face ID"
        case .touchID: "Touch ID"
        case .opticID: "Optic ID"
        case .passcode: nil
        }
    }
}

/// The words on Settings › You › App lock, its cover and Today's line; one place, so the label always says what is
/// asked.
public enum AppLockWords {
    public static let row = "App lock"

    public static func switchTitle(_ check: DeviceCheck) -> String {
        guard let name = check.name else { return "Ask for your passcode when Penchant opens" }
        return "Ask for \(name) or your passcode when Penchant opens"
    }

    public static let under = "Widgets, your Watch and Siri still show and log your tallies."
    public static let noPasscode = "Set a passcode on this iPhone first."
    public static let notConfirmed = "App lock stays off."
    public static let turnedItselfOff = "App lock turned off: this iPhone has no passcode."
    public static let turnedOffSeen = "OK"
    public static let reason = "Open Penchant"
    public static let switchReason = "Turn on App lock"
    public static let keyReason = "Show your recovery key"
    public static let unlock = "Unlock"
    public static let title = "Penchant"
}
