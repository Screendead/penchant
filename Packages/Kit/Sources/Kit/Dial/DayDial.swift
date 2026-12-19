import SwiftUI

/// The 24-hour face.
public struct DayDial: View {
    let beads: [DialBead]
    let centre: String
    let diameter: CGFloat
    @Environment(\.look) private var look

    /// `centre` is the line in the hub; `diameter` is the drawn size in points.
    public init(beads: [DialBead], centre: String = "", diameter: CGFloat = DialGeometry.diameter) {
        self.beads = beads
        self.centre = centre
        self.diameter = diameter
    }

    public var body: some View {
        Circle()
            .strokeBorder(look.palette.line.color, lineWidth: 1)
            .overlay(Text("Day Dial").type(TypeScale.label, .muted))
            .frame(width: diameter, height: diameter)
    }
}
