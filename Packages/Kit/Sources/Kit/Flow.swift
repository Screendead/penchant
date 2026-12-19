import SwiftUI

/// A button a flow page offers at its foot.
public struct FlowAction {
    public let title: String
    public let enabled: Bool
    public let ink: Ink
    public let action: () -> Void

    /// `ink` colours a quiet secondary or way out: `.danger` for one that deletes.
    public init(_ title: String, enabled: Bool = true, ink: Ink = .muted, action: @escaping () -> Void) {
        self.title = title
        self.enabled = enabled
        self.ink = ink
        self.action = action
    }
}

/// One page of a flow: the whole window, one question, a dash per page at the top, Back at top left, the way out
/// at top right, the answer slot, and at most one primary and one quiet secondary pinned at the foot. A page whose
/// answer is a choice passes no primary: tapping the answer advances.
public struct FlowPage<Content: View>: View {
    let title: String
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
    /// without it. `centered` is for a cover: the title in the middle of the window.
    public init(
        _ title: String, lead: String? = nil, page: Int = 0, of pages: Int = 1, centered: Bool = false,
        back: (() -> Void)? = nil, leave: FlowAction? = nil, primary: FlowAction? = nil, secondary: FlowAction? = nil,
        @ViewBuilder content: () -> Content = { EmptyView() }
    ) {
        self.title = title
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
        VStack(spacing: 0) {
            head
            GeometryReader { window in
                ScrollView {
                    VStack(alignment: centered ? .center : .leading, spacing: 0) {
                        if centered { Spacer(minLength: Space.xxxl) }
                        Text(title)
                            .type(TypeScale.displayXL)
                            .multilineTextAlignment(centered ? .center : .leading)
                            .accessibilityAddTraits(.isHeader)
                        if let lead {
                            Text(lead).type(TypeScale.bodyL, .muted).padding(.top, Space.s)
                        }
                        if Content.self != EmptyView.self { content.padding(.top, Space.xxxl) }
                        if centered { Spacer(minLength: Space.xxxl) }
                    }
                    .frame(
                        maxWidth: .infinity,
                        minHeight: centered ? max(0, window.size.height - Self.top - Self.bottom) : nil,
                        alignment: centered ? .center : .leading
                    )
                    .padding(.horizontal, Self.margin)
                    .padding(.top, Self.top)
                    .padding(.bottom, Self.bottom)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            foot
        }
        .background(look.palette.bg.color.ignoresSafeArea())
        .haptic(.pageTurn, trigger: page)
    }

    private static var top: CGFloat { Space.m }
    private static var bottom: CGFloat { Space.xl }

    private var head: some View {
        ZStack {
            if pages > 1 {
                HStack(spacing: Space.xxs) {
                    ForEach(0..<pages, id: \.self) { i in
                        Capsule()
                            .fill(i <= page ? look.palette.text.color : look.palette.line.color)
                            .frame(width: 18, height: 3)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(pages)")
            }
            HStack {
                if let back { RoundButton("\u{2039}", says: "Back", diameter: Sizes.circleButton, action: back) }
                Spacer()
                if let leave { QuietButton(leave.title, ink: leave.ink, action: leave.action).disabled(!leave.enabled) }
            }
        }
        .frame(minHeight: Sizes.hitTarget)
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.xs)
    }

    @ViewBuilder private var foot: some View {
        if primary != nil || secondary != nil {
            VStack(spacing: Space.xs) {
                if let primary { PrimaryButton(primary.title, enabled: primary.enabled, action: primary.action) }
                if let secondary {
                    QuietButton(secondary.title, ink: secondary.ink, action: secondary.action).disabled(!secondary.enabled)
                }
            }
            .padding(.horizontal, Self.margin)
            .padding(.bottom, Space.m)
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
                RoundButton("\u{2039}", says: "Back", diameter: Sizes.circleButton, action: back)
                Text(eyebrow).type(TypeScale.label, .muted)
                Spacer()
                trailing
            }
            .frame(minHeight: Sizes.hitTarget)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.xs)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Space.gutter)
                    .padding(.vertical, Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(look.palette.bg.color.ignoresSafeArea())
    }
}
