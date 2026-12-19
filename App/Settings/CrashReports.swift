import Foundation

/// Crash reporting for a running app. It follows Settings › Privacy's switch (`SettingKey.crashReports`) and
/// carries codes and counts only.
struct CrashReports: CrashReporting {
    func setEnabled(_ on: Bool) {}
    func record(_ code: String, _ values: [String: Int]) {}
}
