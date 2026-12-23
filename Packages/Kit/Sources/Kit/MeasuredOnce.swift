import SwiftUI

extension View {
    /// Keeps this view's size for each space it is offered until its own content changes. For a `ViewThatFits`, which
    /// otherwise builds and measures every candidate again whenever anything beside it is laid out. The view gives its
    /// container no text baseline.
    public func measuredOnce() -> some View { MeasuredOnce { self } }
}

private struct MeasuredOnce: Layout {
    struct Offer: Hashable {
        let width: CGFloat?
        let height: CGFloat?
    }

    func makeCache(subviews: Subviews) -> [Offer: CGSize] { [:] }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [Offer: CGSize]) -> CGSize {
        let offer = Offer(width: proposal.width, height: proposal.height)
        if let size = cache[offer] { return size }
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        cache[offer] = size
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [Offer: CGSize]) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }

    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout [Offer: CGSize]
    ) -> CGFloat? { nil }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout [Offer: CGSize]
    ) -> CGFloat? { nil }
}
