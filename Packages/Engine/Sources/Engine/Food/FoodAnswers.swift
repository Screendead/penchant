import Foundation
import Store

public enum NutritionGoal: String, CaseIterable, Sendable { case lose, loseSlowly, keep, gain }

/// What the nutrition goals need to know about the person, read from the intake answers in `coachState` and the
/// weigh-ins, never from the training profile.
public struct FoodAnswers: Equatable, Sendable {
    public var goal: NutritionGoal?
    public var bodyKg: Double?
    public var ageYears: Int?
    public var heightCm: Double?
    public init() {}

    public static func of(_ state: CoachState, weighIns: [WeighIn]) -> FoodAnswers { FoodAnswers() }
}

/// The protein aim in grams a day; `rough` until the answers it needs are given.
public struct ProteinAim: Equatable, Sendable {
    public var low: Int
    public var high: Int
    public var rough: Bool
    public init(low: Int, high: Int, rough: Bool) {
        self.low = low
        self.high = high
        self.rough = rough
    }

    public static func of(_ answers: FoodAnswers) -> ProteinAim? { nil }
}
