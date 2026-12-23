import Foundation
import Store

public enum NutritionGoal: String, CaseIterable, Sendable { case lose, loseSlowly, keep, gain }

public enum Feeding: String, Sendable { case only, partly, no }

/// What the nutrition goals need to know about the person, read from the intake answers in `appState` and the
/// weigh-ins, never from the training profile document itself.
public struct FoodAnswers: Equatable, Sendable {
    /// The intake ids and choice words the frozen app stores (master `lib/train/coach/intake_bank.dart`); an answer
    /// is matched by these exact strings.
    public enum Intake {
        public static let look = "goals.look"
        public static let height = "body.height"
        public static let weight = "body.weight"
        public static let sex = "body.sex"
        public static let pregnancy = "body.pregnancy"
        public static let menopause = "body.menopause"
        public static let feeding = "body.feeding"
        public static let babyMonths = "body.babyMonths"
        public static let dairyFree = "body.dairyFree"
        public static let meals = "diet.meals"
        public static let way = "diet.way"

        public static let loseFat = "Lose fat"
        public static let buildMuscle = "Build muscle"
        public static let stronger = "Get stronger"
        public static let male = "Male"
        public static let female = "Female"
        public static let pregnantFirst = "Pregnant: first trimester"
        public static let pregnantSecond = "Pregnant: second trimester"
        public static let pregnantThird = "Pregnant: third trimester"
        public static let hadBaby = "I had a baby in the last year"
        public static let feedingOnly = "Yes, only breast milk"
        public static let feedingPartly = "Partly: breast milk and formula or food"
        public static let feedingNo = "No"
        public static let menopauseIn = "Going through it"
        public static let menopausePast = "Past it"
    }

    public var goal: NutritionGoal?
    /// `body.currentKg()`: the latest weigh-in, else a `body.weight` answer, else the profile's undated number.
    public var bodyKg: Double?
    public var ageYears: Int?
    public var heightCm: Double?
    /// Nil when not said, or when neither fits.
    public var male: Bool?
    /// Chosen in `goals.look`: the protein range for building and keeping muscle applies with a keep goal too.
    public var stronger = false
    public var trimester: Int?
    public var hadBaby = false
    public var feeding: Feeding?
    public var babyWeeks: Int?
    public var menopause = false
    public var dairyFree = false
    public var mealsADay: Int?
    /// `diet.way` as chosen: "Anything", "Vegetarian", "Vegan", …
    public var way: String?
    public init() {}

    public var feeds: Bool { feeding == .only || feeding == .partly }

    /// `nutritionGoalOf` and the intake readers, each answer read only while its question applies (with no age, as
    /// the frozen readers do). `profileKg` and `birthYear` come from a training profile when one exists.
    public static func of(
        _ intake: CoachState.Intake, weighIns: [WeighIn], profileKg: Double? = nil, birthYear: Int? = nil, now: Date = Date(),
        calendar: Calendar = .current
    ) -> FoodAnswers {
        let given = Dictionary(
            intake.answers.filter { !$0.answer.skipped }.map { ($0.id, $0.answer) }, uniquingKeysWith: { a, _ in a })
        func choices(_ id: String) -> [String] { given[id]?.choices ?? [] }
        func choice(_ id: String) -> String? { choices(id).first }
        func number(_ id: String) -> Double? { given[id]?.number?.number }

        var a = FoodAnswers()
        let look = choices(Intake.look)
        let lose = look.contains(Intake.loseFat)
        let build = look.contains(Intake.buildMuscle) || look.contains(Intake.stronger)
        a.goal = lose ? (build ? .loseSlowly : .lose) : look.contains(Intake.buildMuscle) ? .gain : .keep
        a.stronger = look.contains(Intake.stronger)

        let latest = weighIns.max { $0.atMs < $1.atMs }?.kg
        a.bodyKg = [latest, number(Intake.weight), profileKg].compactMap { $0 }.first { $0 > 0 }
        a.heightCm = number(Intake.height)
        if let birthYear { a.ageYears = calendar.component(.year, from: now) - birthYear }

        let male = choice(Intake.sex) == Intake.male
        a.male = male ? true : choice(Intake.sex) == Intake.female ? false : nil
        let pregnancy = male ? nil : choice(Intake.pregnancy)
        a.trimester = switch pregnancy {
        case Intake.pregnantFirst: 1
        case Intake.pregnantSecond: 2
        case Intake.pregnantThird: 3
        default: nil
        }
        a.hadBaby = pregnancy == Intake.hadBaby
        if a.hadBaby {
            a.feeding = switch choice(Intake.feeding) {
            case Intake.feedingOnly: .only
            case Intake.feedingPartly: .partly
            case Intake.feedingNo: .no
            default: nil
            }
        }
        a.dairyFree = a.feeds && choice(Intake.dairyFree) == "Yes"
        if let months = number(Intake.babyMonths), let at = given[Intake.babyMonths]?.atMs {
            let then = Date(timeIntervalSince1970: Double(at) / 1000)
            let elapsed = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: then), to: calendar.startOfDay(for: now)
            ).day ?? 0
            let days = Int((months * 30.44).rounded(.down)) + elapsed
            a.babyWeeks = max(days, 0) / 7
        }
        if !male && a.trimester == nil {
            let m = choice(Intake.menopause)
            a.menopause = m == Intake.menopauseIn || m == Intake.menopausePast
        }
        if let n = number(Intake.meals), n >= 1, n <= 8 { a.mealsADay = Int(n.rounded()) }
        a.way = choice(Intake.way)
        return a
    }
}

/// The protein aim in grams a day; `rough` while no weight is known and the 65 kg stand-in is used.
public struct ProteinAim: Equatable, Sendable {
    public var low: Int
    public var high: Int
    public var rough: Bool
    /// The daily floor under the aim.
    public var floor: Int
    public init(low: Int, high: Int, rough: Bool, floor: Int? = nil) {
        self.low = low
        self.high = high
        self.rough = rough
        self.floor = floor ?? low
    }

    /// Never nil: without a weight the aim is worked from the stand-in and marked rough.
    public static func of(_ answers: FoodAnswers) -> ProteinAim? { MealGuide.of(answers).aim }
}
