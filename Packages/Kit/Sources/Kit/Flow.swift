import SwiftUI

/// A button a flow page offers at its foot.
public struct FlowAction {
    public let title: String
    public let enabled: Bool
    public let ink: Ink
    public let action: () -> Void

    /// `ink` colours a quiet secondary or way out: `.danger` for one that deletes.
    public init(_ title: String, enabled: Bool = true, ink: Ink = .text, action: @escaping () -> Void) {
        self.title = title
        self.enabled = enabled
        self.ink = ink
        self.action = action
    }
}

/// One page of a flow: the whole window, one question, a dash per page at the top, Back at top left, the way out
/// at top right, the answer slot, and at most one primary and one quiet secondary at the foot, pinned except at the
/// accessibility text sizes. A page whose answer is a choice passes no primary: tapping the answer advances.
public struct FlowPage<Content: View>: View {
    let title: String
    let titleStyle: TypeStyle
    let eyebrow: String?
    let lead: String?
    let page: Int
    let pages: Int
    let centered: Bool
    let back: (() -> Void)?
    let leave: FlowAction?
    let primary: FlowAction?
    let secondary: FlowAction?
    let content: Content
    @Environment(\.look) private var look

    public static var margin: CGFloat { Space.xxl }

    /// `page` counts from 0; `pages` under 2 hides the progress mark. `lead` only where the page cannot be answered
    /// without it. `centered` is for a cover: the title in the middle of the window. `eyebrow` is a short context
    /// line above the title, such as a date or what the page is about; it is drawn in capitals. `titleStyle` is smaller for
    /// a question written for the moment, which can run to four lines.
    public init(
        _ title: String, titleStyle: TypeStyle = TypeScale.displayXL, eyebrow: String? = nil, lead: String? = nil, page: Int = 0, of pages: Int = 1, centered: Bool = false,
        back: (() -> Void)? = nil, leave: FlowAction? = nil, primary: FlowAction? = nil, secondary: FlowAction? = nil,
        @ViewBuilder content: () -> Content = { EmptyView() }
    ) {
        self.title = title
        self.titleStyle = titleStyle
        self.eyebrow = eyebrow
        self.lead = lead
        self.page = page
        self.pages = pages
        self.centered = centered
        self.back = back
        self.leave = leave
        self.primary = primary
        self.secondary = secondary
        self.content = content()
    }

    public var body: some View {
        GeometryReader { screen in
            let inset = screen.safeAreaInsets.top
            let typing = screen.safeAreaInsets.bottom > 120
            VStack(spacing: 0) {
                head(inset: inset)
                GeometryReader { window in
                    ScrollView {
                        VStack(alignment: centered ? .center : .leading, spacing: 0) {
                            if centered { Spacer(minLength: Space.xxxl) }
                            if let eyebrow {
                                Eyebrow(words: eyebrow)
                                    .multilineTextAlignment(centered ? .center : .leading)
                                    .padding(.bottom, Space.s)
                            }
                            Text(title)
                                .type(titleStyle)
                                .multilineTextAlignment(centered ? .center : .leading)
                                .accessibilityAddTraits(.isHeader)
                            if let lead {
                                Text(lead)
                                    .type(TypeScale.bodyL, .muted)
                                    .multilineTextAlignment(centered ? .center : .leading)
                                    .padding(.top, Space.s)
                            }
                            if Content.self != EmptyView.self { content.padding(.top, titleStyle == TypeScale.displayXL ? Self.slotGap : Space.xl) }
                            if centered { Spacer(minLength: Space.xxxl) }
                            if footScrolls && hasFoot { buttons(sideBySide: false).padding(.top, Self.slotGap) }
                        }
                        .frame(
                            maxWidth: .infinity,
                            minHeight: centered ? max(0, window.size.height - Self.top - Self.bottom) : nil,
                            alignment: centered ? .center : .leading
                        )
                        .padding(.horizontal, Self.margin)
                        .padding(.top, max(Self.top, Self.markY(inset) + Space.xl - Self.headHeight(inset)))
                        .padding(.bottom, footScrolls ? Space.m : Self.bottom)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDismissesKeyboard(.interactively)
                    // iOS brings the line being typed into view, not the box drawn round it.
                    .contentMargins(.bottom, typing ? Space.m : 0, for: .scrollContent)
                    // The edge blur would reach up over the head, which sits in the top inset.
                    .scrollEdgeEffectHidden(true, for: .top)
                }
                if !footScrolls && hasFoot {
                    buttons(sideBySide: typing).padding(.horizontal, Self.margin).padding(.top, Space.s).padding(.bottom, Space.m)
                }
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .ground(under: centered || bareWords ? .words : .cards)
        .edgeBack(back)
    }

    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.bareWords) private var bareWords

    /// At the accessibility sizes a pinned foot would take much of the window, so it scrolls with the page.
    private var footScrolls: Bool { size.isAccessibilitySize }
    private var hasFoot: Bool { primary != nil || secondary != nil }

    private static var top: CGFloat { 36 }
    private static var bottom: CGFloat { Space.s }
    private static var slotGap: CGFloat { 36 }
    private static var rowHeight: CGFloat { 52 }

    /// Back and the way out sit just under the status bar: iOS keeps touches in the status bar's row beside the
    /// camera even with the bar hidden, so a button there never answers.
    private static func rowTop(_ inset: CGFloat) -> CGFloat { inset }
    private static func headHeight(_ inset: CGFloat) -> CGFloat { rowTop(inset) + rowHeight }
    private static func markY(_ inset: CGFloat) -> CGFloat { rowTop(inset) + rowHeight / 2 }

    private func head(inset: CGFloat) -> some View {
        HStack {
            if let back { BackButton(action: back) } else { Color.clear.frame(width: Sizes.hitTarget, height: 1) }
            Spacer()
            if let leave { QuietButton(leave.title, ink: leave.ink, action: leave.action).disabled(!leave.enabled) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(minHeight: Self.rowHeight)
        .overlay {
            if pages > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<pages, id: \.self) { i in
                        Capsule()
                            .fill(i <= page ? look.palette.text.color : look.palette.line.color)
                            .frame(width: 18, height: 3)
                    }
                }
                .offset(y: Self.markY(inset) - Self.rowTop(inset) - Self.rowHeight / 2)
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(pages)")
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Self.rowTop(inset))
    }

    /// Over the keyboard two short ones share a row, or they would cover what is being typed.
    @ViewBuilder private func buttons(sideBySide: Bool) -> some View {
        let first = primary.map { PrimaryButton($0.title, enabled: $0.enabled, action: $0.action) }
        let second = secondary.map { SecondButton($0.title, ink: $0.ink, action: $0.action).disabled(!$0.enabled) }
        if sideBySide, let primary, let secondary, primary.title.count <= 12, secondary.title.count <= 12 {
            HStack(spacing: Space.s) {
                second
                first
            }
        } else {
            VStack(spacing: Space.s) {
                first
                second
            }
        }
    }
}

/// A place pushed inside Today: Back at top left, an eyebrow, at most one round button at top right, then the page.
public struct Page<Trailing: View, Content: View>: View {
    let eyebrow: String
    let back: () -> Void
    let trailing: Trailing
    let content: Content
    @Environment(\.look) private var look

    public init(
        _ eyebrow: String, back: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) {
        self.eyebrow = eyebrow
        self.back = back
        self.trailing = trailing()
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.s) {
                BackButton(action: back)
                Text(eyebrow).type(TypeScale.label, .muted)
                Spacer()
                trailing
            }
            .frame(minHeight: Sizes.hitTarget)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.xs)
            // VoiceOver finds what is on top, and a row scrolled away still reaches up behind Back.
            .zIndex(1)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Space.gutter)
                    .padding(.vertical, Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .ground()
    }
}

/// A drag in from the leading edge goes back, as a pushed page's does: for full-window pages with their own Back.
struct EdgeBack: ViewModifier {
    let back: (() -> Void)?
    @Environment(\.layoutDirection) private var layout

    static let strip: CGFloat = Space.l
    static let pull: CGFloat = 60

    func body(content: Content) -> some View {
        content.overlay(alignment: .leading) {
            if let back {
                Color.clear
                    .frame(width: Self.strip)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: Space.s).onEnded { drag in
                            let dx = layout == .rightToLeft ? -drag.translation.width : drag.translation.width
                            if dx > Self.pull, dx > abs(drag.translation.height) { back() }
                        }
                    )
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// Lets a drag in from the leading edge call `back`; nil adds nothing.
    public func edgeBack(_ back: (() -> Void)?) -> some View { modifier(EdgeBack(back: back)) }
}

extension EnvironmentValues {
    /// Its flow pages set words straight on the ground, down to the foot, and so need it dark enough to read them on.
    @Entry public var bareWords = false
}
