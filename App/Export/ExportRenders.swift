import Store
import SwiftUI

enum ExportRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("export") { _ in ExportFlow() },
            RenderCase("export-writing") { _ in
                ExportFlow(event: .writing(collection: "activities", file: 2, of: 5, documents: 1240, photos: 0))
            },
        ]
    }
}
