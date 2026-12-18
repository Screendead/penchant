import SwiftUI
import UIKit
import UserNotifications

// Launch arguments, for a quick Simulator pass only:
//   -replyDelay <seconds>    probe 5's starting wait instead of 30
//   -runSeconds <seconds>    shader run length instead of 180
enum Args {
    static func double(_ name: String) -> Double? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-" + name), i + 1 < a.count else { return nil }
        return Double(a[i + 1])
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

@main
struct ProbeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    NavigationLink("1. Key read on a locked phone") { KeyProbeView() }
                    NavigationLink("2. Haptics") { HapticsView() }
                    NavigationLink("3. Shader cost") { ShaderProbeView() }
                    NavigationLink("4. Screen Time") { ScreenTimeProbeView() }
                    NavigationLink("5. Reply ready in background") { ReplyProbeView() }
                }
                .navigationTitle("Probe")
            }
        }
    }
}

/// A big YES / NO / waiting line for screenshots.
struct Verdict: View {
    let title: String
    let value: Bool?
    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Text(value == nil ? "—" : (value! ? "YES" : "NO"))
                .font(.system(size: 34, weight: .heavy, design: .monospaced))
                .foregroundStyle(value == nil ? Color.secondary : (value! ? Color.green : Color.red))
        }
    }
}
