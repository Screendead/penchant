import FlutterMacOS
import Foundation

// Low Power Mode and the device's thermal state, for Dart to cut a theme's
// motion by (lib/providers/power_provider.dart). Nothing else is read and
// nothing is kept.
enum PowerChannel {
  private static var observers: [NSObjectProtocol] = []

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.screendead.penchant/power", binaryMessenger: registrar.messenger)
    channel.setMethodCallHandler { call, result in
      call.method == "state" ? result(state()) : result(FlutterMethodNotImplemented)
    }
    for name in [
      Notification.Name.NSProcessInfoPowerStateDidChange,
      ProcessInfo.thermalStateDidChangeNotification,
    ] {
      // Both are posted off the main thread; the channel speaks only on it.
      observers.append(
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
          channel.invokeMethod("changed", arguments: state())
        })
    }
  }

  // thermal: 0 nominal, 1 fair, 2 serious, 3 critical.
  private static func state() -> [String: Any] {
    let info = ProcessInfo.processInfo
    return ["lowPower": info.isLowPowerModeEnabled, "thermal": info.thermalState.rawValue]
  }
}
