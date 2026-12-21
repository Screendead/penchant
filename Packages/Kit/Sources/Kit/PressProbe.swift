import Foundation

/// Told each time a skinned control's press starts or ends, for the app's latency probe. Nil outside it.
@MainActor public enum PressProbe {
    public static var changed: ((_ pressed: Bool) -> Void)?
}
