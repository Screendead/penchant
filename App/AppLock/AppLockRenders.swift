import SwiftUI

enum AppLockRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("app-lock") { _ in AppLockScreen() },
            RenderCase("app-lock-cover") { _ in
                AppLockCover(lock: AppLockModel(store: MemoryAppLockStore(on: true), auth: PreviewDeviceOwnerAuth()))
            },
        ]
    }
}
