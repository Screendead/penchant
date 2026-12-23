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
        .buttonStyle(SkinPress(.primaryButton))
        .opacity(enabled ? 1 : 0.4)
        .disabled(!enabled)
    }
}

/// An underlined text button: a page's one secondary, a way out, Undo.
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
            Text(title).underline().type(TypeScale.body, ink).frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
        }
        .buttonStyle(SkinPress(.quietButton))
    }
}

/// An outlined circle holding a short label: +1, Settings. At the accessibility text sizes the circle grows to hold
/// its label.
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
            CircleFit(diameter: diameter) {
                Text(label).type(TypeScale.label).lineLimit(1).fixedSize().padding(Space.xs)
            }
            .background(look.palette.surface.color, in: ring)
            .overlay(ring.strokeBorder(look.palette.outline.color, lineWidth: 1))
            .frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
        }
        .buttonStyle(SkinPress(.roundButton))
        .accessibilityLabel(says)
    }

    private var ring: RoundOrSquare { RoundOrSquare(square: look.theme.square) }
}

/// A circle, or a square in a square theme.
struct RoundOrSquare: InsettableShape {
    let square: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        return square ? Path(r) : Circle().path(in: r)
    }

    func inset(by amount: CGFloat) -> RoundOrSquare { RoundOrSquare(square: square, inset: inset + amount) }
}

/// Back at a page's top left: a bare chevron, the theme's where the app supplies one.
public struct BackButton: View {
    let action: () -> Void
    @Environment(\.look) private var look
    @Environment(\.kitGlyph) private var glyph

    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        Button(action: action) {
            Group {
                if let glyph { glyph(.back, Sizes.tabIcon) } else { Text("\u{2039}").type(TypeScale.monoL, .muted) }
            }
            .foregroundStyle(look.palette.muted.color)
            .frame(width: Sizes.hitTarget, height: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
    }
}

/// A square no smaller than `diameter` and no smaller than its one child, the child centred.
struct CircleFit: Layout {
    let diameter: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let fit = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        let side = max(diameter, fit.width, fit.height)
        return CGSize(width: side, height: side)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
    }
}

/// The bar's round Log button.
public struct LogButton: View {
    let action: () -> Void
    @Environment(\.look) private var look
    @Environment(\.kitGlyph) private var glyph

    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        Button(action: action) {
            Group {
                if let glyph {
                    glyph(.log, Sizes.tabIcon)
                } else {
                    Image(systemName: "plus").font(.system(size: 22, weight: .semibold))
                }
            }
                .foregroundStyle(look.palette.onAccent.color)
                .frame(width: Sizes.logButton, height: Sizes.logButton)
                .background(look.palette.accent.color, in: Circle())
        }
        .buttonStyle(SkinPress(.logButton))
        .skinAnchor(.logButton)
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
/// non-nil makes it a tick row, a ring at the trailing edge that fills when on. `quiet` is for the way past the
/// answers ("Something else"): muted, never ticked.
public struct ChoiceRow: View {
    let title: String
    let habitSlot: Int?
    let selected: Bool?
    let quiet: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    public static let height: CGFloat = 60
    public static let gap: CGFloat = 10
    static let tick: CGFloat = 22

    public init(
        _ title: String, habitSlot: Int? = nil, selected: Bool? = nil, quiet: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.habitSlot = habitSlot
        self.selected = quiet ? nil : selected
        self.quiet = quiet
        self.action = action
    }

    public var body: some View {
        let on = selected == true
        Button(action: action) {
            HStack(spacing: Space.s) {
                if let habitSlot { HabitDot(slot: habitSlot) }
                Text(title).type(TypeScale.rowTitle, quiet ? .muted : .text).multilineTextAlignment(.leading)
                Spacer(minLength: Space.xs)
                if selected != nil {
                    Circle()
                        .fill(on ? look.palette.accent.color : .clear)
                        .overlay(
                            Circle().strokeBorder(on ? look.palette.accent.color : look.palette.line.color, lineWidth: 1.5)
                        )
                        .frame(width: Self.tick, height: Self.tick)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
            .overlay(
                RoundedRectangle(cornerRadius: look.corner(Radius.tile))
                    .strokeBorder(on ? look.palette.accent.color : look.palette.line.color, lineWidth: on ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        }
        .buttonStyle(SkinPress(.choiceRow))
        .accessibilityAddTraits(on ? .isSelected : [])
        .changes(on: on)
    }
}

/// A text field in the theme. `.password` and `.newPassword` hide what is typed; `.code` is the mono face, wrapping
/// to three lines so a recovery key's eight groups stay in view.
public struct KitField: View {
    public enum Kind: Sendable { case text, password, newPassword, code }

    let prompt: String
    let kind: Kind
    @Binding var text: String
    @Environment(\.look) private var look

    public init(_ prompt: String, text: Binding<String>, kind: Kind = .text) {
        self.prompt = prompt
        self.kind = kind
        _text = text
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(kind == .code ? Radius.card : Radius.input))
        field
            .padding(.horizontal, Space.l)
            .padding(.vertical, kind == .code ? Space.s : 0)
            .frame(minHeight: Sizes.pillHeight)
            .background(look.palette.surface.color, in: shape)
            .overlay(shape.strokeBorder(look.palette.outline.color, lineWidth: 1))
            .skinned(.field)
    }

    @ViewBuilder private var field: some View {
        switch kind {
        case .text:
            TextField(prompt, text: $text).font(look.font(TypeScale.bodyL))
        case .password, .newPassword:
            SecureField(prompt, text: $text)
                .font(look.font(TypeScale.bodyL))
                #if os(iOS)
                    .textContentType(kind == .newPassword ? .newPassword : .password)
                #endif
        case .code:
            TextField(prompt, text: $text, axis: .vertical)
                .font(look.font(TypeScale.monoM))
                .lineLimit(1...3)
                .autocorrectionDisabled()
                #if os(iOS)
                    .textInputAutocapitalization(.characters)
                #endif
        }
    }
}

/// A short figure or fact in an outlined capsule.
public struct Chip: View {
    let words: String
    @Environment(\.look) private var look

    public init(_ words: String) { self.words = words }

    public var body: some View {
        Text(words)
            .type(TypeScale.label)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xxs)
            .frame(minHeight: Sizes.chipHeight)
            .background(look.palette.surface.color, in: Capsule())
            .overlay(Capsule().strokeBorder(look.palette.line.color, lineWidth: 1.5))
            .skinned(.chip)
    }
}

/// One row leading on: a bold title, an optional value, a chevron, a hairline under it. `lead` sits before the
/// title in the mono face, as an entry's time.
public struct LinkRow: View {
    let title: String
    let lead: String?
    let value: String?
    let ink: Ink
    let chevron: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    public init(
        _ title: String, lead: String? = nil, value: String? = nil, ink: Ink = .text, chevron: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.lead = lead
        self.value = value
        self.ink = ink
        self.chevron = chevron
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                AdaptiveRow(spacing: Space.s) {
                    if let lead { Text(lead).type(TypeScale.monoM, .muted) }
                    Text(title).type(TypeScale.rowTitle, ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let value {
                        Text(Self.breakable(value)).type(TypeScale.body, .muted).multilineTextAlignment(.leading)
                    }
                }
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(look.palette.muted.color)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity, minHeight: ChoiceRow.height, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
        .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
    }

    /// An email has no spaces, so at large text it broke mid-word; zero-width spaces let it break after the "@"
    /// and before each ".".
    static func breakable(_ value: String) -> String {
        guard value.contains("@") else { return value }
        return value.replacingOccurrences(of: "@", with: "@\u{200B}").replacingOccurrences(of: ".", with: "\u{200B}.")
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
        .skinned(.undoBar)
        .accessibilityElement(children: .contain)
    }
}

/// A large amount with its unit under it and a round minus and plus either side, or under it where the figure
/// needs the width.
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
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.xxl - Space.xxs) {
                less
                figure(fixed: true)
                more
            }
            VStack(spacing: Space.xl) {
                figure(fixed: false)
                HStack(spacing: Space.xxl) {
                    less
                    more
                }
            }
        }
        .frame(maxWidth: .infinity)
        .skinned(.stepper)
        .changes(on: value, Curves.enter, milliseconds: Durations.tallyRoll)
        .haptic(.pageTurn, trigger: value)
    }

    /// `fixed` false shrinks the figure to the width rather than wrap it, for the stacked layout.
    @ViewBuilder private func figure(fixed: Bool) -> some View {
        let words = VStack(spacing: Space.xxs) {
            Text(text(value)).type(TypeScale.stepperFigure).contentTransition(.numericText())
            Text(unit).type(TypeScale.bodyL, .muted)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        if fixed {
            words.fixedSize().frame(minWidth: 96)
        } else {
            words.minimumScaleFactor(0.4)
        }
    }

    private var less: some View {
        RoundButton("\u{2212}", says: "Less", diameter: Sizes.logButton) {
            value = max(range.lowerBound, value - step)
        }
        .disabled(value <= range.lowerBound)
    }

    private var more: some View {
        RoundButton("+", says: "More", diameter: Sizes.logButton) {
            value = min(range.upperBound, value + step)
        }
        .disabled(value >= range.upperBound)
    }
}
