import Kit
import SwiftUI

/// The editable card of what was read when a phrase was not read whole: a row per `ReviewItem` to tick or change,
/// then "Save ticked". `save` gets the rows as left.
struct ReviewCard: View {
    let heard: String
    let items: [ReviewItem]
    let save: ([ReviewItem]) -> Void

    var body: some View { Text(heard).type(TypeScale.body) }
}
