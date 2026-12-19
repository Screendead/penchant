/// An entry's measure: a whole count, or a finer amount. The two stay distinct because the Flutter app writes and
/// reads them differently (a whole number is stored as `quantity` alone).
public enum Measure: Hashable, Sendable {
    case whole(Int)
    case fine(Double)

    public var value: Double {
        switch self {
        case .whole(let n): Double(n)
        case .fine(let x): x
        }
    }

    /// What an entry's stored fields mean. Every write of an amount sets `quantity` to `storedMeasure`'s rounding
    /// of it, so a quantity that disagrees was edited later by a build that knows nothing of `amount`, and wins.
    public init(quantity: Int, amount: Double?) {
        if let amount, let rounded = Measure.roundedQuantity(amount), quantity == rounded {
            self = .fine(amount)
        } else {
            self = .whole(quantity)
        }
    }

    /// How a value is written: a whole number as `quantity` alone, the shape every build reads; anything finer also
    /// as `amount`, with `quantity` rounded up so a build reading `quantity` alone still counts it. `keepAmount` is
    /// for an entry that already carries an amount, which a whole number then replaces.
    public func stored(keepAmount: Bool = false) -> StoredMeasure {
        switch self {
        case .whole(let n) where !keepAmount:
            StoredMeasure(quantity: n, amount: nil)
        default:
            // A non-finite value is refused before any write reaches here.
            StoredMeasure(quantity: Measure.roundedQuantity(value)!, amount: value)
        }
    }

    // Nil where Dart's ceil would throw: a stored amount that is not finite reads as no amount.
    static func roundedQuantity(_ amount: Double) -> Int? {
        let up = amount.rounded(.up)
        guard up.isFinite, abs(up) < 9_007_199_254_740_992 else { return nil }
        return max(1, Int(up))
    }
}

public struct StoredMeasure: Hashable, Sendable {
    public let quantity: Int
    public let amount: Double?

    public init(quantity: Int, amount: Double?) {
        self.quantity = quantity
        self.amount = amount
    }
}

/// The rules' string bounds, counted in UTF-16 code units as the rules and Dart count them.
public struct TextBound: Hashable, Sendable {
    public static let habitName = TextBound(limit: 60)
    public static let unitLabel = TextBound(limit: 20)
    public static let note = TextBound(limit: 500)
    public static let trigger = TextBound(limit: 60)
    public static let alias = TextBound(limit: 60)

    public let limit: Int

    public func accepts(_ text: String) -> Bool {
        text.utf16.count <= limit
    }
}
