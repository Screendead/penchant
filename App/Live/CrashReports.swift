@preconcurrency import FirebaseCore
@preconcurrency import FirebaseCrashlytics
import Foundation

/// Crash reporting for a running app, through Crashlytics. It follows Settings › Privacy's switch
/// (`SettingKey.crashReports`) and carries codes and counts only. A build on a `demo-` project never collects: the
/// emulators have no Crashlytics behind them.
struct CrashReports: CrashReporting {
    /// Made after Firebase is configured; collection stays off from launch until Settings is read.
    init() {
        guard FirebaseApp.app() != nil, !collects else { return }
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(false)
    }

    private var collects: Bool {
        guard let project = FirebaseApp.app()?.options.projectID else { return false }
        return !project.hasPrefix("demo-")
    }

    func setEnabled(_ on: Bool) {
        guard FirebaseApp.app() != nil else { return }
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(on && collects)
    }

    func record(_ code: String, _ values: [String: Int]) {
        guard collects else { return }
        Crashlytics.crashlytics().record(
            error: NSError(domain: code, code: 0, userInfo: values.mapValues { NSNumber(value: $0) }))
    }
}
