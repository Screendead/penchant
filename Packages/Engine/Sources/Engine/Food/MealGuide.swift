import Foundation

/// One recommendation and the reasons for it; every text at most 300 characters, as the coach's request takes.
public struct GuideItem: Equatable, Sendable {
    public enum Topic: String, Sendable { case protein, meals }
    public var topic: Topic
    public var what: String
    public var why: String?
    public var does: String?
    public var wont: String?
    public var evidence: String?

    public init(topic: Topic, what: String, why: String? = nil, does: String? = nil, wont: String? = nil, evidence: String? = nil) {
        self.topic = topic
        self.what = what
        self.why = why
        self.does = does
        self.wont = wont
        self.evidence = evidence
    }
}

/// The meal guide (master `lib/train/nutrition.dart`, `nutritionFor`; evidence.md section 6): the protein item and
/// the meals split, worded and rounded as the frozen app does.
public struct MealGuide: Equatable, Sendable {
    public var goal: NutritionGoal
    public var aim: ProteinAim
    /// 0.5 to 1.5 g per kg a day (Iraki 2019).
    public var fatLow: Int
    public var fatHigh: Int
    /// In reading order, the protein first.
    public var items: [GuideItem]

    public var protein: GuideItem { items[0] }

    static let fallbackKg = 65.0
    static let muscle = "building and keeping muscle"

    public static func of(_ a: FoodAnswers) -> MealGuide {
        let known = (a.bodyKg ?? 0) > 0
        let kg = known ? a.bodyKg! : fallbackKg
        let kgWords = known ? "your \(kgText(kg)) kg" : "65 kg (a stand-in until you add your weight)"
        let goal = a.goal ?? .keep
        let feeds = a.feeds
        let firstSix = a.babyWeeks.map { $0 < 26 } ?? true
        let extraProtein = !feeds ? 0 : a.feeding == .partly ? 10 : firstSix ? 20 : 15
        let milk =
            a.feeding == .partly
            ? "the milk you make alongside formula or food"
            : firstSix ? "the milk you make in the first six months" : "the milk you make after six months"
        let obese = known && (a.heightCm ?? 0) > 0 && kg / pow(a.heightCm! / 100, 2) >= 30
        let training = goal != .keep || a.stronger
        let age = a.ageYears ?? 0

        var p: (Double, Double, Double, String) =
            switch goal {
            case .lose where obese, .loseSlowly where obese: (1.2, 1.2, 1.6, "losing fat")
            case .lose where feeds: (1.2, 1.2, 1.6, "losing fat gently")
            case _ where training: (1.6, 1.85, 2.15, muscle)
            case _ where age >= 65: (1.2, 1.2, 1.6, "keeping muscle after 65")
            default: (1.2, 1.2, 1.6, "health")
            }
        if a.menopause { p.2 = 2.2 }
        let pregnant = a.trimester != nil
        let least = a.trimester == 3 ? 1.5 : 1.2
        if pregnant && p.0 < least { p = (least, p.1 < least ? least : p.1, p.2, p.3) }
        let floorPerKg = feeds && p.0 < 1.3 ? 1.3 : p.0

        let floor = Int((floorPerKg * kg).rounded())
        let five = toFive(p.1 * kg + Double(extraProtein))
        let aimLow = five < floor ? (floor + 4) / 5 * 5 : five
        let aimHigh = toFive(p.2 * kg + Double(extraProtein))

        var why = "\(p.1)–\(p.2) g per kg for \(p.3) × \(kgWords)"
        if extraProtein > 0 { why += ", plus \(extraProtein) g for \(milk)" }
        if pregnant { why += ", and at least \(least) g per kg in this trimester" }
        if a.menopause { why += ", up to 2.2 around the menopause" }
        why += ". "
        if feeds { why += "The floor is 1.3 g per kg, the reference intake while breastfeeding. " }
        why += "Anywhere in the range is fine."

        let protein = GuideItem(
            topic: .protein,
            what: "Protein: at least \(floor) g a day, aiming for \(aimLow)–\(aimHigh) g.",
            why: why,
            does: feeds
                ? "Keeps you fuller on the same food, helps you keep the muscle you have and recover between sessions, and covers the protein your milk carries."
                : p.3 == muscle
                    ? "With your lifting, it lets muscle grow and recover; in a deficit it keeps the muscle you have while the fat goes."
                    : "Keeps you fuller on the same food, and helps you keep your muscle and recover between sessions.",
            wont: goal == .gain
                ? "Protein builds nothing alone: the muscle comes from lifting, and the size from eating a little more than you burn for months."
                : "It won’t make you bigger: muscle grows only with lifting plus eating more than you burn. At your intake, lifting makes you stronger and firmer, not bulkier.",
            evidence: feeds
                ? "The range rests on reviews of many trials. The extra for breastfeeding is an official reference value worked out from the protein in milk; no trial has tested protein with training while breastfeeding."
                : pregnant
                    ? "One small study measured what pregnant women need (29 women); the rest rests on reviews."
                    : p.3 == muscle
                        ? "Good: in a meta-analysis of 49 trials gains levelled off around 1.6 g per kg, though where exactly is uncertain."
                        : "Good: an expert review of many trials, a step above the basic reference intake of 0.8 g per kg.")

        let meals: GuideItem =
            switch a.mealsADay {
            case 1:
                GuideItem(
                    topic: .meals, what: "You eat one meal, so all of it goes in that one.",
                    evidence: "The day’s total matters most; no trial has tested one meal a day for muscle.")
            case let n?:
                GuideItem(
                    topic: .meals,
                    what: "Over \(n) meals, about \(toFive(Double(aimLow) / Double(n)))–\(toFive(Double(aimHigh) / Double(n))) g in each.",
                    why: "Your \(aimLow)–\(aimHigh) g over the \(n) meals you eat.",
                    does: "Even amounts through the day build a little more muscle protein than most of it at dinner.",
                    evidence: "Small studies; the daily total is better supported than the split.")
            case nil:
                GuideItem(
                    topic: .meals, what: "Split it over the meals you eat: fewer meals means bigger portions.",
                    evidence: "The day’s total matters most.")
            }

        return MealGuide(
            goal: goal, aim: ProteinAim(low: aimLow, high: aimHigh, rough: !known, floor: floor),
            fatLow: Int((0.5 * kg).rounded()), fatHigh: Int((1.5 * kg).rounded()), items: [protein, meals])
    }

    static func toFive(_ grams: Double) -> Int { Int((grams / 5).rounded()) * 5 }

    static func kgText(_ kg: Double) -> String {
        kg == kg.rounded() ? String(format: "%.0f", kg) : String(format: "%.1f", kg)
    }
}
