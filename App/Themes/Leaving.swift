import Kit
import SwiftUI
import UIKit

/// What the window looked like just before the last change of page, place or theme, for as long as the theme takes to do
/// away with it: the new one is already there underneath, and the old one is torn off it, written over or faded.
@MainActor @Observable final class Leaving {
    static let shared = Leaving()

    struct Change {
        let transition: SkinTransition
        let picture: Image
        let at = Date()
    }

    private(set) var change: Change?
    /// The window in the theme being left, for the show the chosen one plays over it.
    private(set) var oldTheme: Image?

    /// Pictures the window and says whether it did: the caller then makes its change at once, with none of the system's
    /// own movement. False where the theme leaves that change to the system.
    func take(_ transition: SkinTransition, look: Look) -> Bool {
        let span = look.leavingSpan(transition)
        guard span > 0, let picture = Self.window() else { return false }
        let next = Change(transition: transition, picture: picture)
        change = next
        Task {
            try? await Task.sleep(for: .seconds(span + 0.03))
            if change?.at == next.at { change = nil }
        }
        return true
    }

    func takeTheme() {
        oldTheme = Self.window()
        let taken = Date()
        themeTaken = taken
        Task {
            try? await Task.sleep(for: .seconds(4))
            if themeTaken == taken { oldTheme = nil }
        }
    }

    @ObservationIgnored private var themeTaken: Date?

    /// At one pixel a point: it is on its way out, and a full-size one would hold up the tap that takes it.
    private static func window() -> Image? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.first(where: { $0.activationState == .foregroundActive })?.keyWindow else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        return Image(uiImage: picture)
    }
}

extension Look {
    /// Seconds the page or place being left takes to go; 0 leaves the change to the system. Under Reduce Motion a place
    /// still fades, as every change does.
    @MainActor func leavingSpan(_ transition: SkinTransition) -> TimeInterval {
        if reduceMotion { return transition == .placeSwitched ? Double(Durations.reducedFade) / 1000 : 0 }
        return skin.transitionSpan(transition, look: self)
    }
}

/// The page or place being left, over the one that took its place.
struct LeavingLayer: View {
    @Environment(\.look) private var look

    var body: some View {
        if let change = Leaving.shared.change {
            let span = max(look.leavingSpan(change.transition), 0.01)
            TimelineView(.animation) { context in
                let k = min(1, max(0, context.date.timeIntervalSince(change.at) / span))
                if look.reduceMotion {
                    GeometryReader { geo in change.picture.resizable().frame(width: geo.size.width) }.opacity(1 - k)
                } else {
                    look.skin.transition(change.transition, look: look, progress: k, leaving: change.picture)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
