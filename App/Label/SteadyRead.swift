/// Decides when the camera has read a label: when two readings running say the same figures.
struct SteadyRead {
    private var last: LabelFields?

    /// Rows a nutrition panel must have read alike: fewer may be a panel half in view.
    static let rows = 3

    /// Takes one frame's reading; the label's fields once it agrees with the one before.
    mutating func take(_ next: LabelFields) -> LabelFields? {
        defer { last = next }
        guard let last, Self.agree(last, next) else { return nil }
        var both = next
        both.volumeMl = next.volumeMl ?? last.volumeMl
        both.servingAmount = next.servingAmount ?? last.servingAmount
        both.name = next.name ?? last.name
        both.per100.merge(last.per100) { new, _ in new }
        both.perServing.merge(last.perServing) { new, _ in new }
        return both
    }

    /// Figures only: the name and the lines differ a little in every frame.
    private static func agree(_ a: LabelFields, _ b: LabelFields) -> Bool {
        guard a.abv == b.abv, a.caffeineMg == b.caffeineMg, a.nicotineMg == b.nicotineMg,
            let hundred = shared(a.per100, b.per100), let serving = shared(a.perServing, b.perServing)
        else { return false }
        if max(hundred, serving) >= rows { return true }
        // A strength with part of a panel beside it: wait for the rest.
        let noPanel = a.per100.isEmpty && b.per100.isEmpty && a.perServing.isEmpty && b.perServing.isEmpty
        return noPanel && (b.abv != nil || b.caffeineMg != nil || b.nicotineMg != nil)
    }

    /// How many figures both have; nil when one differs.
    private static func shared(_ a: [String: Double], _ b: [String: Double]) -> Int? {
        let keys = a.keys.filter { b[$0] != nil }
        return keys.allSatisfy { a[$0] == b[$0] } ? keys.count : nil
    }
}
