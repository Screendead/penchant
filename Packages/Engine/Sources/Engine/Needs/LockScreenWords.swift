extension NeedKind {
    /// What a widget or the Watch may show for this Need on a locked screen: never a habit, an amount, a mood, a
    /// note or a session's name.
    public var lockScreenWords: String {
        switch self {
        case .checkIn: "Check-in"
        case .stillThere: "Still there?"
        case .nextMorningCheck: "This morning"
        case .sessionFeedback: "How was the session?"
        case .todaysSession: "Session today"
        case .tonight: "Tonight"
        case .weighIn: "Weigh-in"
        case .yesterdaysGaps: "Yesterday"
        case .guessThisWeek: "This week's guess"
        case .refusedChanges: "Changes that didn't save"
        case .logFirstOne: "Log your first one"
        case .verifyEmail: "Verify your email"
        case .saveRecoveryKey: "Save your recovery key"
        case .saveBackup: "Save a backup"
        case .ladderConfirm: "A setting to confirm"
        }
    }
}

extension Need {
    public var lockScreenWords: String { kind.lockScreenWords }
}
