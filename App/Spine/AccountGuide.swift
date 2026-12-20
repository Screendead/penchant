import Store

/// M9's pages in the app guide: the account, export, App lock, About. The words are final: the guide is exported to
/// one fixture the server caches, so a change here is one change to that file, made by whoever holds the spine.
/// Delete account, change email, sign out and App lock are UI-only: the guide says where the row is and the coach
/// links to it, never does it.
enum AccountGuide {
    static var routes: [Route] { [.settingsAppLock, .settingsLicences, .settingsDiagnostics] }

    static var flows: [FlowRoute] { [.export, .deleteAccount, .changeEmail, .debugBundle] }

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .settingsAppLock:
            GuideEntry(
                title: "App lock",
                asks: ["app lock", "face id", "passcode", "lock the app", "lock penchant"],
                body: "Settings, then You, then App lock. It asks for Face ID or your passcode when Penchant opens. Widgets, your Watch and Siri still show and log your tallies. Only you can turn it on or off.",
                target: .route(route))
        case .settingsLicences:
            GuideEntry(
                title: "Licences", asks: ["licences", "licenses", "open source", "fonts"],
                body: "Settings, then About, then Licences.", target: .route(route))
        case .settingsDiagnostics:
            GuideEntry(
                title: "Diagnostics",
                asks: ["diagnostics", "debug bundle", "send a debug bundle", "what happened recently", "report a bug"],
                body: "Settings, then About, then Diagnostics: what happened recently, and Send a debug bundle. A bundle leaves the phone only when you share it.",
                target: .route(route))
        default: nil
        }
    }

    static func entry(_ flow: FlowRoute) -> GuideEntry? {
        switch flow {
        case .export:
            GuideEntry(
                title: "Export my data",
                asks: ["export", "export my data", "download my data", "csv", "spreadsheet", "get my data out"],
                body: "History, then Export my data, or Settings, then Your data. Your entries as CSV and JSON files, read from the server, so it needs a connection.",
                target: .flow(flow))
        case .deleteAccount where DeleteAccountFlow.offered:
            GuideEntry(
                title: "Delete your account",
                asks: ["delete my account", "delete account", "close my account", "delete my data", "erase my data"],
                body: "Settings, then You, then Delete account. It offers an export first and asks you to prove it's you. It can't be undone.",
                target: .route(.settingsYou))
        case .changeEmail:
            GuideEntry(
                title: "Change your email", asks: ["change my email", "change email", "new email", "email"],
                body: "Settings, then You, then Email. A link goes to the new address; your email changes when you open it.",
                target: .route(.settingsYou))
        default: nil
        }
    }

    /// Rows with no page of their own.
    static var rows: [GuideEntry] {
        [
            GuideEntry(
                title: "Sign out", asks: ["sign out", "log out", "signing out"],
                body: "Settings, then You, then Sign out. Entries that haven't been sent are sent first.",
                target: .route(.settingsYou))
        ]
    }
}
