import Foundation
import Store

/// One recommendation and the reasons for it; every text at most 300 characters, as the coach's request takes.
public struct GuideItem: Equatable, Sendable {
    public enum Topic: String, Sendable {
        case protein, meals, sources, b12, energy, feedingAsk, breastfeeding, dairyFree, caffeine, creatine, afterLifting
        case weight, weightAsk
    }
    public var topic: Topic
    public var what: String
    public var why: String?
    public var does: String?
    public var wont: String?
    public var evidence: String?
    /// The nutrient a dose of this supplement is logged as.
    public var taken: Nutrient?

    public init(
        topic: Topic, what: String, why: String? = nil, does: String? = nil, wont: String? = nil, evidence: String? = nil,
        taken: Nutrient? = nil
    ) {
        self.topic = topic
        self.what = what
        self.why = why
        self.does = does
        self.wont = wont
        self.evidence = evidence
        self.taken = taken
    }
}

/// The meal guide (master `lib/train/nutrition.dart`, `nutritionFor`; evidence.md section 6), worded and rounded as
/// the frozen app does. Three lines name what the switch build has in place of Train's settings and the meal plan.
public struct MealGuide: Equatable, Sendable {
    public var goal: NutritionGoal
    public var aim: ProteinAim
    /// 0.5 to 1.5 g per kg a day (Iraki 2019).
    public var fatLow: Int
    public var fatHigh: Int
    /// What a page draws: the day's range for each nutrient the guide or UK advice gives one for, the protein first.
    public var goals: [NutrientGoal] = []
    /// In reading order, the protein first.
    public var items: [GuideItem]
    /// How thin the evidence under this guide is, when it is.
    public var caveat: String?

    public var protein: GuideItem { items[0] }

    static let fallbackKg = 65.0
    static let muscle = "building and keeping muscle"

    /// `strengthDay`: a strength session is planned today. `planKcal`: the day's energy the person's meal plan is
    /// written to, which stands over the estimate.
    public static func of(_ a: FoodAnswers, strengthDay: Bool = false, planKcal: Int? = nil) -> MealGuide {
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

        let fatLow = Int((0.5 * kg).rounded())
        let fatHigh = Int((1.5 * kg).rounded())
        let extraKcal = !feeds ? 0 : a.feeding == .partly ? 250 : firstSix ? 500 : 400
        let feedingUnknown = a.hadBaby && a.feeding == nil
        let way = a.way ?? ""
        let plant = way == "Vegan" || way == "Vegetarian"
        let tooSoon = feeds && (a.babyWeeks.map { $0 < 6 } ?? false)
        let losing = goal == .lose || goal == .loseSlowly
        let feedLow = Int((0.4 * kg).rounded())
        let feedHigh = Int((0.55 * kg).rounded())
        func perWeek(_ low: Double, _ high: Double) -> String { "\(fixed2(low * kg))–\(fixed2(high * kg))" }
        let weigh = "Weigh yourself weekly under the same conditions"

        var items = [protein, meals, sources(way: way, dairyFree: a.dairyFree)]
        if way == "Vegan" || (feeds && plant) {
            items.append(
                GuideItem(
                    topic: .b12,
                    what: way == "Vegan"
                        ? "Take vitamin B12: a planned vegan diet covers the rest."
                        : "Take vitamin B12 while you breastfeed, as a vegetarian.",
                    why: feeds
                        ? "Your baby gets B12 only through your milk, and a \(way.lowercased()) diet gives little of it."
                        : "Plants don’t provide it.",
                    does: feeds
                        ? "Prevents a deficiency that builds slowly and can harm a breastfed baby’s development."
                        : "Prevents a deficiency that builds slowly over years.",
                    evidence: "Official guidance.", taken: .b12Ug))
        }
        items.append(
            energy(
                goal: goal, pregnant: pregnant, extraKcal: extraKcal, milk: milk, tooSoon: tooSoon,
                babyWeeks: a.babyWeeks, fatLow: fatLow, fatHigh: fatHigh))
        if feedingUnknown {
            items.append(
                GuideItem(
                    topic: .feedingAsk,
                    what: "Say whether you are feeding your baby breast milk, and the guide fits your energy, protein and supplements to it.",
                    why: "You had a baby in the last year. Breastfeeding takes about 500 kcal a day more and more protein, and changes what is worth taking.",
                    does: "Until then, creatine is left out."))
        }
        if feeds { items.append(feedingSupplements(plant: plant)) }
        if a.dairyFree {
            items.append(
                GuideItem(
                    topic: .dairyFree,
                    what: "While you cut out dairy: about 1,250 mg of calcium and 200 µg of iodine a day, from fortified plant drinks and yoghurts, tinned fish with bones, calcium-set tofu, eggs and white fish, with your breastfeeding vitamin.",
                    why: "Milk is where most calcium and iodine in a UK diet come from, and your milk passes iodine to your baby.",
                    does: "A breastfeeding vitamin gives about 150 µg of iodine and some calcium; food makes up the rest. The day’s food counts both.",
                    wont: "Organic plant drinks are often not fortified: check the label says calcium and iodine.",
                    evidence: "NHS dietitians’ guidance for breastfeeding mothers avoiding cow’s milk (UH Sussex, Cambridge University Hospitals).",
                    taken: .calciumMg))
        }
        if feeds || pregnant {
            items.append(
                GuideItem(
                    topic: .caffeine,
                    what: "Caffeine: at most 200 mg a day from everything (a mug of coffee is about 90, tea 55, a can of energy drink 80). No pre-workout or fat-burner products.",
                    why: feeds
                        ? "Caffeine passes into your milk, and babies clear it slowly, newborns most of all."
                        : "The limit for pregnancy.",
                    wont: "You don’t need to cut it out.",
                    evidence: feeds
                        ? "Official UK guidance; studies in babies are small, with fussiness reported at very high intakes."
                        : "Official UK guidance."))
        }
        if !pregnant && !feeds && !feedingUnknown {
            items.append(
                GuideItem(
                    topic: .creatine, what: "Creatine: 3–5 g a day, if you like. It adds a little scale weight.",
                    why: "If you lift: it adds a little to what training builds.",
                    does: "A few more reps at the same weight over weeks. The scale rises a kilo or so, water held in muscle.",
                    wont: "It builds nothing without the lifting, and it is not a stimulant or a hormone.",
                    evidence: "Strong: many trials, and safe long term in adults.", taken: .creatineG))
        }
        if strengthDay {
            items.append(
                GuideItem(
                    topic: .afterLifting,
                    what: "If you like, \(feedLow)–\(feedHigh) g of protein, such as \(way == "Vegan" ? "soya or pea" : "whey or soya"), within 2 hours after lifting. It probably helps a little; it is not essential.",
                    why: "0.4–0.55 g per kg × \(kgWords), counted in the day’s total.",
                    evidence: "Trials point both ways; the day’s total matters more."))
        }
        if !pregnant {
            let item: GuideItem =
                switch goal {
                case _ where losing && tooSoon:
                    GuideItem(
                        topic: .weight, what: "\(weigh): holding steady is the aim until about 6 weeks after the birth.",
                        why: "Feeding is still settling in.")
                case _ where losing && feeds:
                    GuideItem(
                        topic: .weight, what: "\(weigh): lose at most 0.5 kg a week.",
                        why: "The pace a trial of breastfeeding mothers lost at, with their babies growing just the same.",
                        wont: "Faster isn’t better here: if your supply drops or you are unusually tired, eat what you burn again.",
                        evidence: "One trial, in overweight mothers feeding only breast milk: it showed this pace safe, not that faster harms. Leaner mothers should lose more slowly (judgement).")
                case .gain:
                    GuideItem(
                        topic: .weight, what: "\(weigh): aim to gain \(perWeek(0.0025, 0.005)) kg a week.",
                        why: "0.25–0.5 % of \(kgWords) a week.", wont: "Faster mostly adds fat, not muscle.",
                        evidence: "Expert review of lifters’ trials.")
                case .lose:
                    GuideItem(
                        topic: .weight, what: "\(weigh): aim to lose \(perWeek(0.005, 0.01)) kg a week.",
                        why: "0.5–1 % of \(kgWords) a week.", does: "Keeps the most muscle while the fat goes.",
                        evidence: "Expert review of trials.")
                case .loseSlowly:
                    GuideItem(
                        topic: .weight, what: "\(weigh): aim to lose \(perWeek(0.005, 0.007)) kg a week.",
                        why: "0.5–0.7 % of \(kgWords) a week, slow enough to keep strength.",
                        evidence: "A trial in lifting athletes.")
                case .keep:
                    GuideItem(
                        topic: .weight, what: "\(weigh): holding steady is the aim.",
                        why: "The weekly average shows whether you eat what you burn.")
                }
            items.append(item)
        }
        if !known {
            items.append(
                GuideItem(
                    topic: .weightAsk, what: "Add your weight to fit these numbers to you.",
                    why: "Until then the numbers use 65 kg."))
        }

        return MealGuide(
            goal: goal, aim: ProteinAim(low: aimLow, high: aimHigh, rough: !known, floor: floor),
            fatLow: fatLow, fatHigh: fatHigh,
            goals: NutrientGoal.all(
                a, goal: goal, protein: ProteinAim(low: aimLow, high: aimHigh, rough: !known, floor: floor), fat: fatLow...fatHigh,
                extraKcal: extraKcal, planKcal: planKcal),
            items: items,
            caveat: a.mealsADay == 1 && (goal == .gain || goal == .loseSlowly)
                ? "No trial has tested one meal a day while building muscle, so this is the best reading of thin evidence."
                : nil)
    }

    static func sources(way: String, dairyFree: Bool) -> GuideItem {
        let what: String =
            if dairyFree && way != "Vegan" {
                "Use two or more sources, such as \(way == "Vegetarian" ? "eggs" : "meat or fish, eggs"), tofu and beans, with no dairy while you cut it out. Add it up from the labels."
            } else {
                switch way {
                case "Vegan":
                    "Use two or more sources, such as tofu, tempeh, soya milk, lentils and beans. Add it up from the labels."
                case "Vegetarian":
                    "Use two or more sources, such as eggs, skyr, Greek yoghurt or milk, tofu and beans. Add it up from the labels."
                case "Pescatarian":
                    "Use two or more sources, such as fish, eggs, and skyr, Greek yoghurt or milk. Add it up from the labels."
                default:
                    "Use two or more sources, such as meat or fish, eggs, and skyr, Greek yoghurt or milk. Add it up from the labels."
                }
            }
        return GuideItem(
            topic: .sources, what: what,
            why: way.isEmpty || way == "Anything" ? nil : "Picked for how you eat: \(way.lowercased()).",
            evidence: way == "Vegan" ? "Soya matched whey for muscle gain in a trial at the same protein." : nil)
    }

    static func energy(
        goal: NutritionGoal, pregnant: Bool, extraKcal: Int, milk: String, tooSoon: Bool, babyWeeks: Int?, fatLow: Int,
        fatHigh: Int
    ) -> GuideItem {
        if pregnant { return GuideItem(topic: .energy, what: "Eat to your appetite: no deficit while you are pregnant.") }
        if extraKcal > 0 {
            let plus = "plus about \(extraKcal) kcal for your milk"
            let source =
                extraKcal == 500
                ? "An official reference value: the EU’s 500 kcal for the first six months of feeding only breast milk."
                : extraKcal == 400
                    ? "An official reference value: the US figure after six months."
                    : "About half the full figure, a judgement for feeding partly."
            switch goal {
            case .lose where tooSoon, .loseSlowly where tooSoon:
                return GuideItem(
                    topic: .energy,
                    what: "Eat what you burn \(plus) for now: a deficit waits until about 6 weeks after the birth.",
                    why: "Feeding is still settling in.",
                    evidence: "The trials of losing weight while breastfeeding began at 4–8 weeks.")
            case .lose, .loseSlowly:
                return GuideItem(
                    topic: .energy,
                    what: "Eat up to 500 kcal a day under what you burn \(plus), with fat at \(fatLow) g or more\(babyWeeks == nil ? ", from 6 weeks after the birth" : "").",
                    why: "Making milk burns about \(extraKcal) kcal a day: count it, then take at most 500 off.",
                    does: "About 0.5 kg a week, with your supply kept.",
                    wont: "No crash diet: a bigger deficit risks your supply.",
                    evidence: "Official reference values for the milk; in two small trials milk and babies’ growth held at this deficit.")
            case .gain:
                return GuideItem(
                    topic: .energy,
                    what: "Let fat (\(fatLow)–\(fatHigh) g) and carbohydrate make the day about a tenth more than you burn, \(plus).",
                    why: "Building muscle needs a small surplus, and \(milk) needs its own.", evidence: source)
            case .keep:
                return GuideItem(
                    topic: .energy,
                    what: "Eat about what you burn \(plus), with fat at \(fatLow)–\(fatHigh) g and carbohydrate for the rest.",
                    why: "Making milk burns about \(extraKcal) kcal a day.",
                    does: "Keeps your energy and supply up while your weight holds.", evidence: source)
            }
        }
        return switch goal {
        case .gain:
            GuideItem(
                topic: .energy,
                what: "Let fat (\(fatLow)–\(fatHigh) g) and carbohydrate make the day about a tenth more than you burn.",
                why: "Muscle grows a little faster with a small surplus.", wont: "A bigger surplus mostly adds fat.",
                evidence: "Expert review; one small trial.")
        case .lose:
            GuideItem(
                topic: .energy,
                what: "Eat less than you burn, enough to lose the amount below, with fat at \(fatLow) g or more.",
                why: "Fat goes only when you eat less than you burn.")
        case .loseSlowly:
            GuideItem(
                topic: .energy,
                what: "Eat a little less than you burn: a small deficit keeps your strength. Keep fat at \(fatLow) g or more.",
                why: "You want to lose fat and get stronger at once.", evidence: "A trial in lifting athletes.")
        case .keep:
            GuideItem(
                topic: .energy,
                what: "Eat about what you burn, with fat at \(fatLow)–\(fatHigh) g and carbohydrate for the rest.",
                why: "Your goal doesn’t need your weight to change.")
        }
    }

    static func feedingSupplements(plant: Bool) -> GuideItem {
        GuideItem(
            topic: .breastfeeding,
            what: "While you breastfeed: vitamin D 10 µg a day, iodine 150 µg a day, and oily fish once or twice a week or an algae or fish oil with about 250–375 mg of DHA and EPA.",
            why: plant
                ? "Your milk carries what you eat, and these run short most often, iodine and DHA most of all without fish."
                : "Your milk carries what you eat, and these are what breastfeeding mothers most often run short of.",
            does: "Iodine and DHA reach your baby through your milk; vitamin D is for your own bones. Your baby needs vitamin D drops of their own.",
            wont: "Creatine is left out while you breastfeed: no one has measured how much reaches breast milk, and the breastfeeding drug database advises waiting.",
            evidence: "Official guidance (UK, US and the American Thyroid Association) and LactMed, the US breastfeeding drug database.")
    }

    /// Dart's `toStringAsFixed(2)`: the exact value rounded, a tie away from zero, where `%.2f` takes the even digit.
    static func fixed2(_ x: Double) -> String {
        let down = (x * 100).rounded(.down)
        if (down + 0.5).addingProduct(-x, 100) == 0 {
            return String(format: "%.2f", (down + 1) / 100)
        }
        return String(format: "%.2f", x)
    }

    static func toFive(_ grams: Double) -> Int { Int((grams / 5).rounded()) * 5 }

    static func kgText(_ kg: Double) -> String {
        kg == kg.rounded() ? String(format: "%.0f", kg) : String(format: "%.1f", kg)
    }
}
