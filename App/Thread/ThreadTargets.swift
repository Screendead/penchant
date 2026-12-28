import Foundation
import Store

/// Where a stored `link`, `flow`, `guide` or receipt's Change goes: `{place}`, `{day}`, `{route, id?, day?}` or
/// `{flow, id?, day?}`. A label read's flow is not stored (its target holds a draft), so that block shows its `alt`.
extension ThreadCoding {
    /// Threads stored while the conversation was a place hold it under this name.
    private static let coachPlace = "coach"

    static func target(_ t: BlockTarget) -> JSONValue? {
        switch t {
        case .coach: return .object(JSONObject(["place": .string(Self.coachPlace)]))
        case .place(let p): return .object(JSONObject(["place": .string(p.rawValue)]))
        case .day(let d): return .object(JSONObject(["day": .string(d.text)]))
        case .route(let r):
            let (name, id, day) = parts(r)
            return named("route", name, id, day)
        case .flow(let f):
            guard let (name, id, day) = parts(f) else { return nil }
            return named("flow", name, id, day)
        }
    }

    static func target(_ v: JSONValue) -> BlockTarget? {
        guard let o = v.object else { return nil }
        if let p = o["place"]?.string { return p == coachPlace ? .coach : Place(rawValue: p).map { .place($0) } }
        if o["route"] != nil { return route(o).map { .route($0) } }
        if o["flow"] != nil { return flowRoute(v).map { .flow($0) } }
        return o["day"]?.string.flatMap(DayKey.init(parsing:)).map { .day($0) }
    }

    private static func named(_ key: String, _ name: String, _ id: String?, _ day: DayKey?) -> JSONValue {
        var o = JSONObject([key: .string(name)])
        if let id { o["id"] = .string(id) }
        if let day { o["day"] = .string(day.text) }
        return .object(o)
    }

    private static func parts(_ r: Route) -> (String, String?, DayKey?) {
        switch r {
        case .habit(let id): ("habit", id, nil)
        case .settings: ("settings", nil, nil)
        case .settingsReminders: ("settingsReminders", nil, nil)
        case .settingsAppearance: ("settingsAppearance", nil, nil)
        case .settingsTracking: ("settingsTracking", nil, nil)
        case .settingsYou: ("settingsYou", nil, nil)
        case .settingsPrivacy: ("settingsPrivacy", nil, nil)
        case .settingsLeaves: ("settingsLeaves", nil, nil)
        case .settingsData: ("settingsData", nil, nil)
        case .settingsAbout: ("settingsAbout", nil, nil)
        case .settingsScreenTime: ("settingsScreenTime", nil, nil)
        case .trainingPlan: ("trainingPlan", nil, nil)
        case .trainingProgress: ("trainingProgress", nil, nil)
        case .lifts: ("lifts", nil, nil)
        case .lift(let id): ("lift", id, nil)
        case .medals: ("medals", nil, nil)
        case .trainingSettings: ("trainingSettings", nil, nil)
        case .trainingAbout: ("trainingAbout", nil, nil)
        case .sessionLog(let id): ("sessionLog", id, nil)
        case .foodDay(let d): ("foodDay", nil, d)
        case .foods: ("foods", nil, nil)
        case .food(let name): ("food", name, nil)
        case .mealGuide: ("mealGuide", nil, nil)
        case .nutritionGoals: ("nutritionGoals", nil, nil)
        case .foodTrends(let id): ("foodTrends", id, nil)
        case .trendsCompare: ("trendsCompare", nil, nil)
        case .trendsWhen: ("trendsWhen", nil, nil)
        case .trendsTriggers: ("trendsTriggers", nil, nil)
        case .historyDay(let d, let habitID): ("historyDay", habitID, d)
        case .habitEntries(let id): ("habitEntries", id, nil)
        case .journal: ("journal", nil, nil)
        case .moodHistory: ("moodHistory", nil, nil)
        case .stillInYou: ("stillInYou", nil, nil)
        case .kitchen: ("kitchen", nil, nil)
        case .mealWeek: ("mealWeek", nil, nil)
        case .recipe(let planID, let mealID): ("recipe", planID + "/" + mealID, nil)
        case .shopping: ("shopping", nil, nil)
        case .weight: ("weight", nil, nil)
        case .whenYouEat: ("whenYouEat", nil, nil)
        case .foodSettings: ("foodSettings", nil, nil)
        case .household: ("household", nil, nil)
        case .householdShare: ("householdShare", nil, nil)
        case .children: ("children", nil, nil)
        case .child(let id): ("child", id, nil)
        case .settingsAppLock: ("settingsAppLock", nil, nil)
        case .settingsLicences: ("settingsLicences", nil, nil)
        case .settingsDiagnostics: ("settingsDiagnostics", nil, nil)
        case .patterns(let habitID): ("patterns", habitID, nil)
        case .lookBack: ("lookBack", nil, nil)
        case .year(let year): ("year", year.map(String.init), nil)
        case .letter(let id): ("letter", id, nil)
        case .photos: ("photos", nil, nil)
        case .bodyPhotos: ("bodyPhotos", nil, nil)
        }
    }

    private static func route(_ o: JSONObject) -> Route? {
        let id = o["id"]?.string
        let day = o["day"]?.string.flatMap(DayKey.init(parsing:))
        switch o["route"]?.string {
        case "habit": return id.map { .habit(id: $0) }
        case "settings": return .settings
        case "settingsReminders": return .settingsReminders
        case "settingsAppearance": return .settingsAppearance
        case "settingsTracking": return .settingsTracking
        case "settingsYou": return .settingsYou
        case "settingsPrivacy": return .settingsPrivacy
        case "settingsLeaves": return .settingsLeaves
        case "settingsData": return .settingsData
        case "settingsAbout": return .settingsAbout
        case "settingsScreenTime": return .settingsScreenTime
        case "trainingPlan": return .trainingPlan
        case "trainingProgress": return .trainingProgress
        case "lifts": return .lifts
        case "lift": return id.map { .lift($0) }
        case "medals": return .medals
        case "trainingSettings": return .trainingSettings
        case "trainingAbout": return .trainingAbout
        case "sessionLog": return id.map { .sessionLog(id: $0) }
        case "foodDay": return day.map { .foodDay($0) }
        case "foods": return .foods
        case "food": return id.map { .food($0) }
        case "mealGuide": return .mealGuide
        case "nutritionGoals": return .nutritionGoals
        case "foodTrends": return .foodTrends(id ?? "")
        case "trendsCompare": return .trendsCompare
        case "trendsWhen": return .trendsWhen
        case "trendsTriggers": return .trendsTriggers
        case "historyDay": return day.map { .historyDay($0, habitID: id) }
        case "habitEntries": return id.map { .habitEntries(id: $0) }
        case "journal": return .journal
        case "moodHistory": return .moodHistory
        case "stillInYou": return .stillInYou
        case "kitchen": return .kitchen
        case "mealWeek": return .mealWeek
        case "recipe":
            // A plan's id never holds "/" (a Monday or an auto id); a meal's id never does either.
            guard let parts = id?.split(separator: "/", maxSplits: 1), parts.count == 2 else { return nil }
            return .recipe(planID: String(parts[0]), mealID: String(parts[1]))
        case "shopping": return .shopping
        case "weight": return .weight
        case "whenYouEat": return .whenYouEat
        case "foodSettings": return .foodSettings
        case "household": return .household
        case "householdShare": return .householdShare
        case "children": return .children
        case "child": return id.map { .child(id: $0) }
        case "settingsAppLock": return .settingsAppLock
        case "settingsLicences": return .settingsLicences
        case "settingsDiagnostics": return .settingsDiagnostics
        case "patterns": return .patterns(habitID: id)
        case "lookBack": return .lookBack
        case "year": return .year(id.flatMap(Int.init))
        case "letter": return id.map { .letter(id: $0) }
        case "photos": return .photos
        case "bodyPhotos": return .bodyPhotos
        default: return nil
        }
    }

    private static func parts(_ f: FlowRoute) -> (String, String?, DayKey?)? {
        switch f {
        case .log(let d): ("log", nil, d)
        case .logHabit(let id, let d): ("logHabit", id, d)
        case .entryEdit(let id): ("entryEdit", id, nil)
        case .entryNote(let id): ("entryNote", id, nil)
        case .habitNew: ("habitNew", nil, nil)
        case .habitEdit(let id): ("habitEdit", id, nil)
        case .habitLine(let id): ("habitLine", id, nil)
        case .needs: ("needs", nil, nil)
        case .mood(let id): ("mood", id, nil)
        case .moodEdit(let id): ("moodEdit", id, nil)
        case .urge(let id): ("urge", id, nil)
        case .stillThere(let id): ("stillThere", id, nil)
        case .urgeEdit(let id): ("urgeEdit", id, nil)
        case .entryFood(let id): ("entryFood", id, nil)
        case .entryFoodChange(let id): ("entryFoodChange", id, nil)
        case .foodCounts(let food, _): ("foodCounts", food, nil)
        case .earlierDays: ("earlierDays", nil, nil)
        case .checkIn(let id), .checkInMood(let id): ("checkIn", id, nil)
        case .dayNote(let d): ("dayNote", nil, d)
        case .weight: ("weight", nil, nil)
        case .weighIn, .householdPair: nil
        case .supermarket: ("supermarket", nil, nil)
        case .workout: ("workout", nil, nil)
        case .label: nil
        case .backup: ("backup", nil, nil)
        case .restore: ("restore", nil, nil)
        case .consent: ("consent", nil, nil)
        case .tagTidy: ("tagTidy", nil, nil)
        case .meal(let d): ("meal", nil, d)
        case .mealEdit(let id): ("mealEdit", id, nil)
        case .foodEdit(let id): ("foodEdit", id, nil)
        case .foodAnswers: ("foodAnswers", nil, nil)
        case .coachQuestions: ("coachQuestions", nil, nil)
        case .trainingSetup: ("trainingSetup", nil, nil)
        case .startWeek: ("startWeek", nil, nil)
        case .sessionPreview(let ref): ("sessionPreview", ref, nil)
        case .player: ("player", nil, nil)
        case .sessionFeedback(let id): ("sessionFeedback", id, nil)
        case .morningCheck(let id): ("morningCheck", id, nil)
        case .screenTimeSetup: ("screenTimeSetup", nil, nil)
        case .plannedSession(let ref): ("plannedSession", ref, nil)
        case .addSession: ("addSession", nil, nil)
        case .planDay(let id): ("planDay", id, nil)
        case .report(let habitID): ("report", habitID, nil)
        case .kitchenItem(let id): ("kitchenItem", id, nil)
        case .planSlot: nil
        case .dinners(let week): ("dinners", nil, week)
        case .dinnerTime: ("dinnerTime", nil, nil)
        case .shop(let id): ("shop", id, nil)
        case .householdStart: ("householdStart", nil, nil)
        case .householdJoin: ("householdJoin", nil, nil)
        case .householdLeave: ("householdLeave", nil, nil)
        case .childEdit(let id, _): ("childEdit", id, nil)
        case .ladderStep(let id): ("ladderStep", id, nil)
        case .export: ("export", nil, nil)
        // A stored block never reopens a security flow: the person goes there by the row.
        case .deleteAccount, .changeEmail, .debugBundle, .recoveryKey: nil
        case .week(let week, _): ("week", nil, week)
        case .markDate(let habitID): ("markDate", habitID, nil)
        case .letterWrite: ("letterWrite", nil, nil)
        case .connectCalendar, .photo: nil
        }
    }

    static func flowRoute(_ v: JSONValue) -> FlowRoute? {
        guard let o = v.object else { return nil }
        let id = o["id"]?.string
        let day = o["day"]?.string.flatMap(DayKey.init(parsing:))
        switch o["flow"]?.string {
        case "log": return day.map { .log(day: $0) }
        case "logHabit": return id.flatMap { i in day.map { .logHabit(id: i, day: $0) } }
        case "entryEdit": return id.map { .entryEdit(id: $0) }
        case "entryNote": return id.map { .entryNote(id: $0) }
        case "habitNew": return .habitNew
        case "habitEdit": return id.map { .habitEdit(id: $0) }
        case "habitLine": return id.map { .habitLine(id: $0) }
        case "needs": return .needs
        case "mood": return .mood(entryID: id)
        case "moodEdit": return id.map { .moodEdit(id: $0) }
        case "urge": return .urge(habitID: id)
        case "stillThere": return id.map { .stillThere(urgeID: $0) }
        case "entryFood": return id.map { .entryFood(id: $0) }
        case "entryFoodChange": return id.map { .entryFoodChange(id: $0) }
        case "foodCounts": return id.map { .foodCounts(food: $0) }
        case "earlierDays": return .earlierDays
        case "urgeEdit": return id.map { .urgeEdit(id: $0) }
        case "checkIn": return id.map { .checkIn(promptID: $0) }
        case "dayNote": return day.map { .dayNote(day: $0) }
        case "weight": return .weight
        case "workout": return .workout
        case "backup": return .backup
        case "restore": return .restore
        case "consent": return .consent
        case "tagTidy": return .tagTidy
        case "meal": return day.map { .meal(day: $0) }
        case "mealEdit": return id.map { .mealEdit(id: $0) }
        case "foodEdit": return .foodEdit(id: id)
        case "foodAnswers": return .foodAnswers
        case "coachQuestions": return .coachQuestions
        case "export": return .export
        case "week": return day.map { .week($0) }
        case "markDate": return .markDate(habitID: id)
        case "letterWrite": return .letterWrite(nil)
        case "trainingSetup": return .trainingSetup
        case "startWeek": return .startWeek
        case "sessionPreview": return id.map { .sessionPreview(ref: $0) }
        case "player": return .player
        case "sessionFeedback": return id.map { .sessionFeedback(logID: $0) }
        case "morningCheck": return id.map { .morningCheck(logID: $0) }
        case "screenTimeSetup": return .screenTimeSetup
        case "plannedSession": return id.map { .plannedSession(ref: $0) }
        case "addSession": return .addSession
        case "planDay": return id.map { .planDay(id: $0) }
        case "report": return .report(habitID: id)
        case "kitchenItem": return .kitchenItem(id: id)
        case "dinners": return day.map { .dinners(week: $0) }
        case "dinnerTime": return .dinnerTime
        case "shop": return .shop(id: id)
        case "supermarket": return .supermarket
        case "householdStart": return .householdStart
        case "householdJoin": return .householdJoin
        case "householdLeave": return .householdLeave
        case "childEdit": return .childEdit(id: id)
        case "ladderStep": return id.map { .ladderStep(childID: $0) }
        default: return nil
        }
    }
}
