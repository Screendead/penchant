import Kit
import Store
import SwiftUI

enum EraseRenders {
    @MainActor static var cases: [RenderCase] {
        let details = PreviewAccountBackend().shown
        let themed = [Theme.neon, .terminal].flatMap { theme in
            [
                RenderCase("delete-account-\(theme.id)", theme: theme) { _ in DeleteAccountFlow(details: details) },
                RenderCase("delete-account-prove-\(theme.id)", theme: theme) { _ in
                    DeleteAccountFlow(page: .prove, details: details)
                },
                RenderCase("delete-account-confirm-\(theme.id)", theme: theme) { _ in
                    DeleteAccountFlow(page: .confirm, details: details)
                },
                RenderCase("erasing-\(theme.id)", phase: .erasing, theme: theme) { _ in
                    ErasingScreen(event: .progress(EraseProgress(step: .collections, collectionsDone: 9)))
                },
                RenderCase("erasing-stopped-\(theme.id)", phase: .erasing, theme: theme) { _ in
                    ErasingScreen(event: .stopped(.offline, removing: true))
                },
            ]
        }
        return themed + [
            RenderCase("delete-account") { _ in DeleteAccountFlow(details: details) },
            RenderCase("delete-account-confirm") { _ in DeleteAccountFlow(page: .confirm, details: details) },
            RenderCase("erasing", phase: .erasing) { _ in
                ErasingScreen(event: .progress(EraseProgress(step: .collections, collectionsDone: 9)))
            },
            RenderCase("erasing-stopped", phase: .erasing) { _ in ErasingScreen(event: .stopped(.offline, removing: true)) },
            RenderCase("erasing-not-deleted", phase: .erasing) { _ in
                ErasingScreen(event: .stopped(.unsynced(3), removing: false))
            },
            RenderCase("erasing-finished", phase: .erasing) { _ in ErasingScreen(event: .finished) },
            RenderCase("erasing-sign-in-again", phase: .erasing) { _ in
                ErasingScreen(event: .stopped(.needsProof, removing: true))
            },
        ]
    }
}
