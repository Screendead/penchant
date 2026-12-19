import Kit
import SwiftUI
import WidgetKit

@main
struct PenchantWatchWidgets: WidgetBundle {
    init() { Fonts.register(in: .main) }

    var body: some Widget {
        HabitComplication()
        WatchLogControl()
        CheckInRelevantWidget()
    }
}
