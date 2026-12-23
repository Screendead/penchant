import Kit
import SwiftUI
import UIKit

extension EnvironmentValues {
    /// False in a place kept out of sight, which SwiftUI goes on updating: figures that cost work wait until it is back.
    @Entry var placeShown = true
}

/// The bar's places, each left as it was: going back to one is instant and finds its scroll where it stood. The ones not
/// yet visited are made once the app has settled, so the first visit is as quick.
struct Places: View {
    let shown: Place
    @Environment(JournalModel.self) private var journal
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.ambientTime) private var fixed
    @State private var made: Set<Place> = []

    var body: some View {
        ZStack {
            // Not held like the others: the dial's place in the window is where the theme's moments play.
            TodayScreen()
                .environment(\.scenePhase, shown == .today ? scenePhase : .inactive)
                .environment(\.placeShown, shown == .today)
                .opacity(shown == .today ? 1 : 0)
                .allowsHitTesting(shown == .today)
                .accessibilityHidden(shown != .today)
                .skinAnchors(live: shown == .today)
            ForEach(Place.allCases.filter { $0 != .today && ($0 == shown || made.contains($0) && journal.chosen($0)) }, id: \.self) { place in
                HeldPlace(place: place, shown: place == shown)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(place == shown)
            }
        }
        .onChange(of: shown, initial: true) { made.insert(shown) }
        .task {
            // Not in a render, which draws one place.
            guard fixed == nil else { return }
            for place in Place.allCases where place != shown {
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                made.insert(place)
            }
        }
    }
}

/// A place in a hosting view of its own, out of the window while another is shown: it keeps its state and scroll, and
/// nothing in it is laid out or ticks.
private struct HeldPlace: UIViewControllerRepresentable {
    let place: Place
    let shown: Bool

    func makeUIViewController(context: Context) -> Holder { Holder() }

    func updateUIViewController(_ holder: Holder, context: Context) {
        holder.show(shown, AnyView(page.environment(\.placeShown, shown).environment(\.self, context.environment)))
    }

    @ViewBuilder private var page: some View {
        switch place {
        case .today: TodayScreen()
        case .history: TrendsScreen()
        case .training: TrainingScreen()
        case .food: FoodScreen()
        }
    }

    final class Holder: UIViewController {
        private var host: UIHostingController<AnyView>?

        func show(_ shown: Bool, _ page: AnyView) {
            if let host {
                host.rootView = page
            } else {
                let made = UIHostingController(rootView: page)
                made.view.backgroundColor = .clear
                host = made
                // Building the page is most of a first visit; done here, before anyone asks for it.
                if !shown { _ = made.sizeThatFits(in: UIScreen.main.bounds.size) }
            }
            guard let host, shown != (host.parent != nil) else { return }
            if shown {
                addChild(host)
                host.view.frame = view.bounds
                host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                view.addSubview(host.view)
                host.didMove(toParent: self)
            } else {
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
        }
    }
}
