import SwiftUI

/// The system's switch in the theme's accent; in a square theme, a square one.
public struct ThemeSwitch: ToggleStyle {
    @Environment(\.look) private var look

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        if look.theme.square {
            Button {
                configuration.isOn.toggle()
            } label: {
                HStack(spacing: Space.s) {
                    configuration.label
                    Spacer(minLength: Space.s)
                    let on = configuration.isOn
                    Rectangle()
                        .fill(on ? look.palette.accent.color.opacity(0.22) : .clear)
                        .overlay(Rectangle().strokeBorder(on ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5))
                        .overlay(alignment: on ? .trailing : .leading) {
                            Rectangle().fill(on ? look.palette.accent.color : look.palette.muted.color).frame(width: 22).padding(4)
                        }
                        .frame(width: 54, height: 30)
                        .changes(on: on, milliseconds: 160)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.linkRow))
            .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        } else {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch).tint(look.palette.accent.color)
        }
    }
}

extension ToggleStyle where Self == ThemeSwitch {
    public static var theme: ThemeSwitch { ThemeSwitch() }
}
