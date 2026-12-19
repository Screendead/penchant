import SwiftUI

/// The one filled button a page may have.
public struct PrimaryButton: View {
    let title: String
    let enabled: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    public init(_ title: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.enabled = enabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .type(TypeScale.label, .onAccent)
                .frame(maxWidth: .infinity, minHeight: Sizes.pillHeight)
                .padding(.horizontal, Space.l)
                .background(look.palette.accent.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .disabled(!enabled)
    }
}

/// A text-only button: a page's one secondary, Back, a way out.
public struct QuietButton: View {
    let title: String
    let ink: Ink
    let action: () -> Void

    public init(_ title: String, ink: Ink = .muted, action: @escaping () -> Void) {
        self.title = title
        self.ink = ink
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title).type(TypeScale.label, ink).frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
        }
        .buttonStyle(.plain)
    }
}

/// An outlined circle holding a short label: +1, Back, Settings.
public struct RoundButton: View {
    let label: String
    let says: String
    let diameter: CGFloat
    let action: () -> Void
    @Environment(\.look) private var look

    /// `says` is what a screen reader reads.
    public init(_ label: String, says: String, diameter: CGFloat = Sizes.hitTarget, action: @escaping () -> Void) {
        self.label = label
        self.says = says
        self.diameter = diameter
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(label)
                .type(TypeScale.label)
                .frame(width: diameter, height: diameter)
                .background(look.palette.surface.color, in: Circle())
                .overlay(Circle().strokeBorder(look.palette.outline.color, lineWidth: 1))
                .frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(says)
    }
}

/// The bar's round Log button.
public struct LogButton: View {
    let action: () -> Void
    @Environment(\.look) private var look

    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(look.palette.onAccent.color)
                .frame(width: Sizes.logButton, height: Sizes.logButton)
                .background(look.palette.accent.color, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log")
    }
}

/// A habit's filled bead.
public struct HabitDot: View {
    let slot: Int
    let diameter: CGFloat
    @Environment(\.look) private var look

    public init(slot: Int, diameter: CGFloat = 14) {
        self.slot = slot
        self.diameter = diameter
    }

    public var body: some View {
        Circle().fill(look.habitFill(slot: slot)).frame(width: diameter, height: diameter).accessibilityHidden(true)
    }
}

/// One answer on a flow page: 60 pt tall, full width. With `habitSlot` it leads with the habit's bead; `selected`
/// non-nil makes it a tick row.
public struct ChoiceRow: View {
    let title: String
    let habitSlot: Int?
    let selected: Bool?
    let action: () -> Void
    @Environment(\.look) private var look

    public static let height: CGFloat = 60
    public static let gap: CGFloat = 10

    public init(_ title: String, habitSlot: Int? = nil, selected: Bool? = nil, action: @escaping () -> Void) {
        self.title = title
        self.habitSlot = habitSlot
        self.selected = selected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                if let habitSlot { HabitDot(slot: habitSlot) }
                Text(title).type(TypeScale.bodyL).multilineTextAlignment(.leading)
                Spacer(minLength: Space.xs)
                if selected == true {
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold))
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
            .overlay(
                RoundedRectangle(cornerRadius: look.corner(Radius.tile))
                    .strokeBorder(selected == true ? look.palette.text.color : look.palette.line.color, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected == true ? .isSelected : [])
    }
}

/// A single-line text field in the theme.
public struct KitField: View {
    let prompt: String
    @Binding var text: String
    @Environment(\.look) private var look

    public init(_ prompt: String, text: Binding<String>) {
        self.prompt = prompt
        _text = text
    }

    public var body: some View {
        TextField(prompt, text: $text)
            .font(look.font(TypeScale.bodyL))
            .padding(.horizontal, Space.l)
            .frame(minHeight: Sizes.pillHeight)
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.input)))
            .overlay(
                RoundedRectangle(cornerRadius: look.corner(Radius.input))
                    .strokeBorder(look.palette.outline.color, lineWidth: 1))
    }
}

/// Lays its children in a row, or in a column once text reaches the accessibility sizes.
public struct AdaptiveRow<Content: View>: View {
    let spacing: CGFloat
    let content: Content
    @Environment(\.dynamicTypeSize) private var size

    public init(spacing: CGFloat = Space.s, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if size.isAccessibilitySize {
            VStack(alignment: .leading, spacing: spacing) { content }
        } else {
            HStack(spacing: spacing) { content }
        }
    }
}

/// After an action: what happened, in full, and Undo.
public struct UndoBar: View {
    let message: String
    let undo: (() -> Void)?
    @Environment(\.look) private var look

    /// `undo` nil shows the message alone, as for a refusal.
    public init(_ message: String, undo: (() -> Void)?) {
        self.message = message
        self.undo = undo
    }

    public var body: some View {
        AdaptiveRow(spacing: Space.s) {
            Text(message).type(TypeScale.body).frame(maxWidth: .infinity, alignment: .leading)
            if let undo { QuietButton("Undo", ink: .text, action: undo) }
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.xs)
        .frame(minHeight: Sizes.pillHeight)
        .background(look.palette.surface2.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        .overlay(
            RoundedRectangle(cornerRadius: look.corner(Radius.tile)).strokeBorder(look.palette.line.color, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

/// A large amount with a round minus and plus either side and its unit under it.
public struct AmountStepper: View {
    @Binding var value: Double
    let unit: String
    let range: ClosedRange<Double>
    let step: Double
    let text: (Double) -> String

    /// `text` words the figure ("2", "1.5") in the person's number format.
    public init(
        value: Binding<Double>, unit: String, in range: ClosedRange<Double> = 1...99, step: Double = 1,
        text: @escaping (Double) -> String = { $0.formatted(.number.precision(.fractionLength(0...3))) }
    ) {
        _value = value
        self.unit = unit
        self.range = range
        self.step = step
        self.text = text
    }

    public var body: some View {
        HStack(spacing: Space.xl) {
            RoundButton("\u{2212}", says: "Less", diameter: Sizes.logButton) {
                value = max(range.lowerBound, value - step)
            }
            .disabled(value <= range.lowerBound)
            VStack(spacing: Space.xxs) {
                Text(text(value)).type(TypeScale.monoXL).contentTransition(.numericText())
                Text(unit).type(TypeScale.body, .muted)
            }
            .frame(minWidth: 96)
            .accessibilityElement(children: .combine)
            RoundButton("+", says: "More", diameter: Sizes.logButton) {
                value = min(range.upperBound, value + step)
            }
            .disabled(value >= range.upperBound)
        }
        .frame(maxWidth: .infinity)
        .changes(on: value, Curves.enter, milliseconds: Durations.tallyRoll)
        .haptic(.pageTurn, trigger: value)
    }
}
