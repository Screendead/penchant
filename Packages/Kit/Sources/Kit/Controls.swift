import SwiftUI

/// The one filled button a page may have.
public struct PrimaryButton: View {
    let title: String
    let enabled: Bool
    let danger: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    /// `danger` is for one that deletes.
    public init(_ title: String, enabled: Bool = true, danger: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.enabled = enabled
        self.danger = danger
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .buttonWords(.onAccent)
                .frame(maxWidth: .infinity, minHeight: Sizes.pillHeight)
                .padding(.horizontal, Space.l)
                .background(
                    danger ? look.palette.danger.color : look.palette.accent.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
        }
        .buttonStyle(SkinPress(.primaryButton))
        .opacity(enabled ? 1 : 0.4)
        // Faded, it would let a skin's backdrop through its words.
        .background { if !enabled { RoundedRectangle(cornerRadius: look.corner(Radius.pill)).fill(look.palette.bg.color) } }
        .disabled(!enabled)
    }
}

/// The outlined button beside or under a page's filled one: Skip, Move a session. `wide` fills the width it is given.
public struct SecondButton: View {
    let title: String
    let ink: Ink
    let wide: Bool
    let action: () -> Void
    @Environment(\.look) private var look
    @Environment(\.isEnabled) private var enabled
    @Environment(\.inTranscript) private var inTranscript

    public init(_ title: String, ink: Ink = .text, wide: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.ink = ink
        self.wide = wide
        self.action = action
    }

    public var body: some View {
        if inTranscript, look.skin.session {
            Button(action: action) { BracketWord(title: title, ink: nil) }.buttonStyle(SkinPress(.glyph))
        } else {
            pill
        }
    }

    private var pill: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        return Button(action: action) {
            Text(title)
                .buttonWords(ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: Sizes.pillHeight)
                .padding(.horizontal, Space.xl)
                .background {
                    // A skin's backdrop is a picture: the page's dark stands behind the words.
                    if look.skin.drawsEdge(.secondButton) { shape.fill(look.palette.bg.color.opacity(0.85)) }
                }
                .overlay {
                    if !look.skin.drawsEdge(.secondButton) {
                        shape.strokeBorder(ink == .danger ? look.palette.danger.color : look.palette.outline.color, lineWidth: 1.5)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(SkinPress(.secondButton))
        .opacity(enabled ? 1 : 0.4)
    }
}

/// Words that act, with no edge of their own: a way out, Cancel, Undo.
public struct QuietButton: View {
    let title: String
    let ink: Ink
    let action: () -> Void
    @Environment(\.look) private var look
    @Environment(\.inTranscript) private var inTranscript

    private var bracketed: Bool { inTranscript && look.skin.session }

    public init(_ title: String, ink: Ink = .text, action: @escaping () -> Void) {
        self.title = title
        self.ink = ink
        self.action = action
    }

    public var body: some View {
        if bracketed {
            Button(action: action) { BracketWord(title: title, ink: ink == .danger ? look.palette.danger.color : nil) }
                .buttonStyle(SkinPress(.glyph))
        } else {
            Button(action: action) {
                Text(title).buttonWords(ink).frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.quietButton))
        }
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
                Text(label).buttonWords().lineLimit(1).fixedSize().padding(Space.xs)
            }
            .background(look.raised(look.palette.surface), in: ring)
            .overlay { if !look.skin.drawsEdge(.roundButton) { ring.strokeBorder(look.palette.outline.color, lineWidth: 1) } }
            .frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
        }
        .buttonStyle(SkinPress(.roundButton))
        .accessibilityLabel(says)
    }

    private var ring: RoundOrSquare { look.dot }
}

/// A circle, or a square in a square theme.
public struct RoundOrSquare: InsettableShape {
    let square: Bool
    var inset: CGFloat = 0

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        return square ? Path(r) : Circle().path(in: r)
    }

    public func inset(by amount: CGFloat) -> RoundOrSquare { RoundOrSquare(square: square, inset: inset + amount) }
}

extension Look {
    /// A dot, a tick or a day: round, or square in a theme that has no curves.
    public var dot: RoundOrSquare { RoundOrSquare(square: theme.square) }
}

/// Back at a page's top left, the theme's chevron where the app supplies one.
public struct BackButton: View {
    let action: () -> Void
    @Environment(\.kitGlyph) private var glyph

    public init(action: @escaping () -> Void) { self.action = action }

    public var body: some View {
        GlyphButton(says: "Back", action: action) {
            if let glyph { glyph(.back, Sizes.tabIcon - Space.xxs) } else { Text("\u{2039}").type(TypeScale.monoL) }
        }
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

/// A habit's bead: filled, a ring or a dotted ring by its place, so the sixth is told from the first by more than shade.
public struct HabitDot: View {
    let slot: Int
    let diameter: CGFloat
    @Environment(\.look) private var look

    public init(slot: Int, diameter: CGFloat = 14) {
        self.slot = slot
        self.diameter = diameter
    }

    public var body: some View {
        HabitBead(slot: slot, line: max(2, diameter * 0.18))
            .frame(width: diameter, height: diameter)
            .accessibilityHidden(true)
    }
}

/// The mark itself, filling its frame.
struct HabitBead: View {
    let slot: Int
    let line: CGFloat
    @Environment(\.look) private var look

    var body: some View {
        let ink = look.palette.dataInk[HabitMark.hue(slot: slot)].color
        switch HabitMark(slot: slot) {
        case .filled: look.dot.fill(look.habitFill(slot: slot))
        case .ring: look.dot.strokeBorder(ink, lineWidth: line)
        case .dotted: look.dot.strokeBorder(ink, style: StrokeStyle(lineWidth: line, lineCap: .round, dash: [0.01, line * 1.7]))
        }
    }
}

/// One answer on a flow page: 60 pt tall, full width. With `habitSlot` it leads with the habit's bead; `selected`
/// non-nil makes it a tick row, a ring at the trailing edge that fills when on. `quiet` is for the way past the
/// answers ("Something else"): muted, never ticked.
public struct ChoiceRow: View {
    let title: String
    let detail: String?
    let habitSlot: Int?
    let selected: Bool?
    let quiet: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    public static let height: CGFloat = 60
    public static let gap: CGFloat = 10
    static let tick: CGFloat = 22

    public init(
        _ title: String, detail: String? = nil, habitSlot: Int? = nil, selected: Bool? = nil, quiet: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.detail = detail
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).type(TypeScale.rowTitle, quiet ? .muted : .text)
                    if let detail { Text(detail).type(TypeScale.bodyS, .muted) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Space.xs)
                if selected != nil {
                    let ring = look.dot
                    ring.fill(on ? look.palette.accent.color : .clear)
                        .overlay(ring.strokeBorder(on ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5))
                        .frame(width: Self.tick, height: Self.tick)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, detail == nil ? Space.xs : Space.s)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
            .overlay {
                if on || !look.skin.drawsEdge(.choiceRow) {
                    RoundedRectangle(cornerRadius: look.corner(Radius.tile))
                        .strokeBorder(on ? look.palette.accent.color : look.palette.line.color, lineWidth: on ? 2 : 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        }
        .buttonStyle(SkinPress(.choiceRow))
        .accessibilityAddTraits(on ? .isSelected : [])
        .changes(on: on)
    }
}

/// A text field in the theme. `.long` grows with what is typed; `.password` and `.newPassword` hide it; `.code` is the mono face, wrapping
/// to three lines so a recovery key's eight groups stay in view.
public struct KitField: View {
    public enum Kind: Sendable { case text, long, password, newPassword, code }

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
        let shape = RoundedRectangle(cornerRadius: look.corner(kind == .code || kind == .long ? Radius.card : Radius.input))
        field
            .padding(.horizontal, Space.l)
            .padding(.vertical, kind == .code || kind == .long ? Space.s : 0)
            .frame(minHeight: Sizes.pillHeight)
            .fieldGround(look.palette.surface.color, in: shape)
            .overlay { if !look.skin.drawsEdge(.field) { shape.strokeBorder(look.palette.outline.color, lineWidth: 1) } }
            .skinned(.field)
    }

    private var asked: Text { Text(prompt).foregroundStyle(look.palette.muted.color) }

    @ViewBuilder private var field: some View {
        switch kind {
        case .text:
            TextField(prompt, text: $text, prompt: asked).font(look.font(TypeScale.bodyL))
        case .long:
            TextField(prompt, text: $text, prompt: asked, axis: .vertical).font(look.font(TypeScale.bodyL)).lineLimit(3...8)
        case .password, .newPassword:
            SecureField(prompt, text: $text, prompt: asked)
                .font(look.font(TypeScale.bodyL))
                #if os(iOS)
                    .textContentType(kind == .newPassword ? .newPassword : .password)
                #endif
        case .code:
            TextField(prompt, text: $text, prompt: asked, axis: .vertical)
                .font(look.font(TypeScale.monoM))
                .lineLimit(1...3)
                .autocorrectionDisabled()
                #if os(iOS)
                    .textInputAutocapitalization(.characters)
                #endif
        }
    }
}

/// A field's box: a pill round one line, a card's corners round several.
public struct FieldShape: InsettableShape {
    private let one: CGFloat
    private let several: CGFloat
    private var inset: CGFloat = 0

    public init(_ look: Look) {
        one = look.corner(Radius.input)
        several = look.corner(Radius.card)
    }

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let corner = rect.height > 1.3 * Sizes.pillHeight ? several - inset : min(one, r.height / 2)
        return Path(roundedRect: r, cornerRadius: max(0, corner), style: .continuous)
    }

    public func inset(by amount: CGFloat) -> FieldShape {
        var next = self
        next.inset += amount
        return next
    }
}

private struct FieldGround<S: Shape>: ViewModifier {
    let fill: Color
    let shape: S
    @FocusState private var typing: Bool

    func body(content: Content) -> some View {
        content
            .focused($typing)
            .background {
                shape.fill(fill).contentShape(shape).onTapGesture { typing = true }.accessibilityHidden(true)
            }
    }
}

extension View {
    /// The filled box behind a padded text field. A tap anywhere in it starts the typing: the system's field answers
    /// only on its own line of text.
    public func fieldGround(_ fill: Color, in shape: some Shape) -> some View { modifier(FieldGround(fill: fill, shape: shape)) }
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
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
            .overlay {
                if !look.skin.drawsEdge(.chip) {
                    RoundedRectangle(cornerRadius: look.corner(Radius.pill)).strokeBorder(look.palette.outline.color, lineWidth: 1.5)
                }
            }
            .skinned(.chip)
    }
}

/// One of a few choices on its own chip: filled when on, outlined when not.
public struct ChoiceChip: View {
    let title: String
    let on: Bool
    let slot: Int?
    let tight: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    /// `slot` leads with that habit's bead. `tight` is for four to a line.
    public init(_ title: String, on: Bool, slot: Int? = nil, tight: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.on = on
        self.slot = slot
        self.tight = tight
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            HStack(spacing: Space.xs) {
                if let slot {
                    HabitDot(slot: slot, diameter: 10)
                        // A bead's hue is lost on the accent: it keeps the theme's dark or light round it.
                        .background { if on { look.dot.fill(look.palette.onAccent.color).padding(-2) } }
                }
                Text(title).buttonWords(on ? .onAccent : .text)
            }
                .padding(.horizontal, tight ? Space.s : Space.m)
                .frame(minHeight: Sizes.hitTarget)
                .background(on ? look.palette.accent.color : look.palette.surface.color, in: shape)
                .overlay {
                    if !on, !look.skin.drawsEdge(.chip) { shape.strokeBorder(look.palette.outline.color, lineWidth: 1.5) }
                }
                .contentShape(shape)
        }
        .buttonStyle(SkinPress(on ? .chipOn : .chip))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One row leading on: a title, an optional value, a chevron. `lead` sits before the
/// title in the mono face, as an entry's time.
public struct LinkRow: View {
    let title: String
    let detail: String?
    let lead: String?
    let value: String?
    let ink: Ink
    let chevron: Bool
    let action: () -> Void
    @Environment(\.look) private var look

    public init(
        _ title: String, detail: String? = nil, lead: String? = nil, value: String? = nil, ink: Ink = .text, chevron: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.detail = detail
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).type(TypeScale.cardRow, ink)
                        if let detail { Text(detail).type(TypeScale.bodyS, .muted) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let value {
                        Text(Self.breakable(value)).type(TypeScale.body, .muted).multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(look.palette.muted.color)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity, minHeight: Sizes.cardRow, alignment: .leading)
        }
        .rowPress()
        .rowRule()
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

/// After an action: what happened, in full, and Undo with the time it has left. Set apart from the page's cards in the
/// theme's own way: ink in Paper, a lit block in Terminal, a cyan tube in Neon.
public struct UndoBar: View {
    let message: String
    let detail: String?
    let undoTitle: String
    let asks: [(title: String, action: () -> Void)]
    let undo: (() -> Void)?
    let since: Date?
    /// More to say than the words and one step: the steps stand under both, with room to press each.
    private var tall: Bool { detail != nil || asks.count > 1 }
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `undo` nil shows the message alone, as for a refusal. `detail` is what came with the change, and `asks` the steps on
    /// from it, under its words.
    /// `since` is when the time to undo began, for a bar that has moved.
    public init(
        _ message: String, detail: String? = nil, undoTitle: String = "Undo", asks: [(title: String, action: () -> Void)] = [],
        since: Date? = nil, undo: (() -> Void)?
    ) {
        self.detail = detail
        self.undoTitle = undoTitle
        self.since = since
        self.message = message
        self.asks = asks
        self.undo = undo
    }

    public var body: some View {
        if asks.isEmpty || tall || typeSize.isAccessibilitySize {
            bar(line: nil)
        } else {
            // One line and its step fill the field's own height, so that nothing around the bar moves; words too long for
            // one take the lines they need.
            ViewThatFits(in: .horizontal) {
                bar(line: TypeScale.body)
                bar(line: TypeScale.bodyS)
                bar(line: nil)
            }
        }
    }

    private func bar(line: TypeStyle?) -> some View {
        let colours = look.skin.notice(look)
        let ink = colours.ink.color
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile))
        return VStack(alignment: .leading, spacing: 0) {
            AdaptiveRow(spacing: Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(message).font(look.font(line ?? TypeScale.body)).foregroundStyle(ink)
                        .lineLimit(line == nil ? nil : 1).fixedSize(horizontal: line != nil, vertical: true)
                    if let detail {
                        Text(detail).font(look.font(TypeScale.bodyS)).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
                    }
                    if !tall { steps(ink) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let undo { UndoButton(title: undoTitle, ink: ink, since: since, action: undo) }
            }
            if tall { steps(ink).padding(.vertical, Space.s) }
        }
        .padding(.leading, Space.l)
        .padding(.trailing, Space.xs)
        .padding(.vertical, tall ? Space.xs : Space.xxs)
        .frame(minHeight: Sizes.pillHeight)
        .background(colours.ground.color, in: shape)
        .skinned(.undoBar)
        // It lies over a page: a touch beside Undo must not open the row underneath.
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func steps(_ ink: Color) -> some View {
        if !asks.isEmpty {
            AdaptiveRow(spacing: Space.l) {
                ForEach(asks, id: \.title) { ask in
                    Button(action: ask.action) {
                        Text(ask.title).font(look.font(TypeScale.label)).foregroundStyle(ink)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
                            .contentShape(Rectangle().inset(by: -Space.s))
                    }
                    .buttonStyle(SkinPress(.glyph))
                }
            }
        }
    }
}

/// Undo in a pill, with a ring that empties over the time it can still be pressed.
private struct UndoButton: View {
    let title: String
    let ink: Color
    let since: Date?
    let action: () -> Void
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed
    @State private var left = 1.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            HStack(spacing: Space.xs) {
                Circle().stroke(ink.opacity(0.3), lineWidth: 2.2)
                    .overlay { Circle().trim(from: 0, to: left).stroke(ink, lineWidth: 2.2).rotationEffect(.degrees(-90)) }
                    .frame(width: 18, height: 18)
                    .accessibilityHidden(true)
                Text(title).font(look.font(TypeScale.label)).foregroundStyle(ink)
                    .textCase(look.faces.upperCaseLabels ? .uppercase : nil).fixedSize()
            }
            .padding(.leading, Space.s)
            .padding(.trailing, Space.m)
            .frame(minHeight: Sizes.hitTarget)
            .background(ink.opacity(0.14), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(SkinPress(.glyph))
        .onChange(of: since, initial: true) {
            guard fixed == nil else { return }
            let whole = Double(Durations.undoWindow) / 1000
            let remains = max(0, whole - (since.map { Date().timeIntervalSince($0) } ?? 0))
            var plain = Transaction()
            plain.disablesAnimations = true
            withTransaction(plain) { left = remains / whole }
            withAnimation(.linear(duration: remains)) { left = 0 }
        }
    }
}
