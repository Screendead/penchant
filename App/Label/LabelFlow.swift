import Kit
import SwiftUI

/// The label reader, one flow: take or pick a photo, read it on the phone (`\.labelReader`), show what was read to
/// correct, then hand it to `target`: `.log` goes on to pick or make the habit, `.amount` logs the entry,
/// `.habitStrength` sets `navigator.labelResult` and closes.
struct LabelFlow: View {
    let target: LabelTarget
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Read a label", close: { navigator.endFlow() }) }
}
