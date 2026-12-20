import Store
import SwiftUI

enum ExportRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("export") { _ in ExportFlow() },
            RenderCase("export-writing") { _ in
                ExportFlow(event: .writing(collection: "activities", file: 2, of: 5, documents: 1240, photos: 0))
            },
            RenderCase("export-writing-marked-dates") { _ in
                ExportFlow(event: .writing(collection: "dateMarkers", file: 13, of: 14, documents: 4, photos: 0))
            },
            RenderCase("export-saved") { _ in ExportFlow(step: .answered(5)) },
            RenderCase("export-not-saved") { _ in ExportFlow(step: .answered(nil)) },
            RenderCase("export-offline") { _ in ExportFlow(step: .failed(.offline)) },
        ]
    }
}
