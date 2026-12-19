import Kit
import SwiftUI
import WidgetKit

/// The check-in's face in the Smart Stack.
struct CheckInRelevantView: View {
    var body: some View {
        Text("Check-in due").type(TypeScale.label).widgetAccentable()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            // A Smart Stack card has a fixed height.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
