import Kit
import SwiftUI

/// The label reader, one flow: take or pick a photo, read it on the phone (`\.labelReader`), show what was read to
/// correct, then hand it on. As a flow of its own (`FlowRoute.label`, from the Log chooser) it goes on to pick or
/// make the habit and log. Inside another flow (the habit form's strength line, the amount flow's More) the caller
/// shows it as one of its pages and gets the values from `done`; `back` returns to the caller's page.
struct LabelFlow: View {
    let target: LabelTarget
    var back: (() -> Void)?
    var done: ((LabelFields) -> Void)?
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Read a label", close: back ?? { navigator.endFlow() }) }
}
