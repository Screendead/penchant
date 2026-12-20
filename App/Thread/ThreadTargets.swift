import Foundation
import Store

/// Where a stored `link`, `flow`, `guide` or receipt's Change goes: `{place}`, `{day}`, `{route, id?, day?}` or
/// `{flow, id?, day?}`. A label read's flow is not stored (its target holds a draft), so that block shows its `alt`.
extension ThreadCoding {
    static func target(_ t: BlockTarget) -> JSONValue? {
        switch t {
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
        if let p = o["place"]?.string { return Place(rawValue: p).map { .place($0) } }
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
        case .trainingSettings: ("trainingSettings", nil, nil)
        case .trainingAbout: ("trainingAbout", nil, nil)
        case .sessionLog(let id): ("sessionLog", id, nil)
        case .foodDay(let d): ("foodDay", nil, d)
        case .foods: ("foods", nil, nil)
        case .nutritionGoals: ("nutritionGoals", nil, nil)
        case .trendsViews: ("trendsViews", nil, nil)
        case .trendsCompare: ("trendsCompare", nil, nil)
        case .trendsWhen: ("trendsWhen", nil, nil)
        case .trendsTriggers: ("trendsTriggers", nil, nil)
        case .historyDay(let d, let habitID): ("historyDay", habitID, d)
        case .habitEntries(let id): ("habitEntries", id, nil)
        case .journal: ("journal", nil, nil)
        case .moodHistory: ("moodHistory", nil, nil)
        case .stillInYou: ("stillInYou", nil, nil)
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
        case "trainingSettings": return .trainingSettings
        case "trainingAbout": return .trainingAbout
        case "sessionLog": return id.map { .sessionLog(id: $0) }
        case "foodDay": return day.map { .foodDay($0) }
        case "foods": return .foods
        case "nutritionGoals": return .nutritionGoals
        case "trendsViews": return .trendsViews
        case "trendsCompare": return .trendsCompare
        case "trendsWhen": return .trendsWhen
        case "trendsTriggers": return .trendsTriggers
        case "historyDay": return day.map { .historyDay($0, habitID: id) }
        case "habitEntries": return id.map { .habitEntries(id: $0) }
        case "journal": return .journal
        case "moodHistory": return .moodHistory
        case "stillInYou": return .stillInYou
        default: return nil
        }
    }

    private static func parts(_ f: FlowRoute) -> (String, String?, DayKey?)? {
        switch f {
        case .log(let d): ("log", nil, d)
        case .logHabit(let id, let d): ("logHabit", id, d)
        case .entryEdit(let id): ("entryEdit", id, nil)
        case .habitNew: ("habitNew", nil, nil)
        case .habitEdit(let id): ("habitEdit", id, nil)
        case .habitLine(let id): ("habitLine", id, nil)
        case .needs: ("needs", nil, nil)
        case .mood(let id): ("mood", id, nil)
        case .moodEdit(let id): ("moodEdit", id, nil)
        case .urge(let id): ("urge", id, nil)
        case .stillThere(let id): ("stillThere", id, nil)
        case .checkIn(let id): ("checkIn", id, nil)
        case .dayNote(let d): ("dayNote", nil, d)
        case .weight: ("weight", nil, nil)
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
        case .trainingSetup: ("trainingSetup", nil, nil)
        case .startWeek: ("startWeek", nil, nil)
        case .sessionPreview(let ref): ("sessionPreview", ref, nil)
        case .player: ("player", nil, nil)
        case .sessionFeedback(let id): ("sessionFeedback", id, nil)
        case .morningCheck(let id): ("morningCheck", id, nil)
        case .screenTimeSetup: ("screenTimeSetup", nil, nil)
        case .plannedSession(let ref): ("plannedSession", ref, nil)
        case .addSession: ("addSession", nil, nil)
        case .planProposal(let id): ("planProposal", id, nil)
        case .report(let habitID): ("report", habitID, nil)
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
        case "habitNew": return .habitNew
        case "habitEdit": return id.map { .habitEdit(id: $0) }
        case "habitLine": return id.map { .habitLine(id: $0) }
        case "needs": return .needs
        case "mood": return .mood(entryID: id)
        case "moodEdit": return id.map { .moodEdit(id: $0) }
        case "urge": return .urge(habitID: id)
        case "stillThere": return id.map { .stillThere(urgeID: $0) }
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
        case "trainingSetup": return .trainingSetup
        case "startWeek": return .startWeek
        case "sessionPreview": return id.map { .sessionPreview(ref: $0) }
        case "player": return .player
        case "sessionFeedback": return id.map { .sessionFeedback(logID: $0) }
        case "morningCheck": return id.map { .morningCheck(logID: $0) }
        case "screenTimeSetup": return .screenTimeSetup
        case "plannedSession": return id.map { .plannedSession(ref: $0) }
        case "addSession": return .addSession
        case "planProposal": return id.map { .planProposal(id: $0) }
        case "report": return .report(habitID: id)
        default: return nil
        }
    }
}
