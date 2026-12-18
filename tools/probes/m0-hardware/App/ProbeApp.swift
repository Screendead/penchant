import SwiftUI
import UIKit
import UserNotifications

// Launch arguments, for a quick Simulator pass only:
//   -notifyDelay <seconds>   instead of 60
//   -runSeconds <seconds>    shader run length instead of 180
enum Args {
    static func double(_ name: String) -> Double? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-" + name), i + 1 < a.count else { return nil }
        return Double(a[i + 1])
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    // A background action can launch the app without building any view, so the
    // delegate and category must be in place here, not in onAppear.
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([KeyProbe.category])
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        // The Screen Time extension's notifications land here too; only probe 1's count.
        if response.notification.request.content.categoryIdentifier == KeyProbe.categoryID {
            KeyProbe.handle(actionID: response.actionIdentifier)
        }
        completionHandler()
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
