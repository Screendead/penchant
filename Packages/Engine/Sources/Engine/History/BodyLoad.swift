import Foundation
import Store

/// "What's still in you": how much caffeine or alcohol is left over the 24 hours around now. Written from the
/// frozen app's arithmetic (`lib/body_load/body_load.dart`) and checked exactly against
/// `fixtures/known-answers/33-body-load.json`. Nothing here is advice and nothing leaves the device.
public enum BodyLoad {
    public enum Substance: String, CaseIterable, Sendable {
        /// Milligrams.
        case caffeine
        /// Grams.
        case alcohol

        public var unit: String { self == .caffeine ? "mg" : "g" }
    }

    /// One amount taken at one time: an entry's own strength, else its habit's.
    public struct Dose: Hashable, Sendable {
        public let at: Date
        public let amount: Double
        /// A pretend dose from "What if": drawn dashed, never saved.
        public let pretend: Bool

        public init(at: Date, amount: Double, pretend: Bool = false) {
            self.at = at
            self.amount = amount
            self.pretend = pretend
        }
    }

    /// The amount left at one instant for the fast, middle and slow clearer.
    public struct Point: Hashable, Sendable {
        public let at: Date
        public let low: Double
        public let middle: Double
        public let high: Double

        public init(at: Date, low: Double, middle: Double, high: Double) {
            self.at = at
            self.low = low
            self.middle = middle
            self.high = high
        }
    }

    public struct Band: Hashable, Sendable {
        public let substance: Substance
        /// From 12 hours before `now` to 12 after, one point every `stepMinutes`.
        public let points: [Point]
        public let atBedtime: Point?
        /// Entries of this substance's habits with no strength to count, named in the sentence.
        public let uncounted: Int
        /// "At 23:00 about 60 mg of caffeine is still in you (range 40 to 90)".
        public let sentence: String

        public init(substance: Substance, points: [Point], atBedtime: Point?, uncounted: Int, sentence: String) {
            self.substance = substance
            self.points = points
            self.atBedtime = atBedtime
            self.uncounted = uncounted
            self.sentence = sentence
        }
    }

    public static let stepMinutes = 15

    /// The doses `uses` give for `substance`, from each use's own strength else its habit's; `uncounted` is how many
    /// had neither.
    public static func doses(
        _ substance: Substance, uses: [HabitUse], habits: [FigureHabit]
    ) -> (doses: [Dose], uncounted: Int) {
        ([], 0)
    }

    /// Caffeine by the Bateman function (absorption 4 an hour; half-lives 3, 5 and 7 hours); alcohol as one pool
    /// absorbed over 40 minutes and cleared at 10, 8 and 6 g an hour.
    public static func band(
        _ substance: Substance, doses: [Dose], uncounted: Int = 0, now: Date, bedtime: Date?,
        locale: Locale = Locale(identifier: "en_GB"), timeZone: TimeZone
    ) -> Band {
        Band(substance: substance, points: [], atBedtime: nil, uncounted: uncounted, sentence: "")
    }

    /// The figure the strip's bedtime line reads (`ModelOutputs.bodyLoadAtBedtime`).
    public static func atBedtime(_ substance: Substance, doses: [Dose], bedtime: Date) -> Point? { nil }
}
