import Foundation
import Store

/// A training profile and one meal in the frozen app's stored shapes, for previews and renders until the
/// switch build's own actions can make them.
public enum SwitchSeed {
    public static func writes(uid: String, day: DayKey, now: Date, sealer: Sealer) -> [DocumentWrite] {
        let ms = Int64(now.timeIntervalSince1970 * 1000)
        var out: [DocumentWrite] = []
        let profile = TrainingProfile.read(
            JSONObject([
                "startedOn": .string(day.adding(days: -9).text), "birthYear": .int(1990), "startWeek": .int(5),
                "screenedAt": .int(ms - 9 * 86_400_000), "trainAtMinute": .int(420),
                "weekdays": .array([.int(1), .int(3), .int(5)]), "cardio": .string("running"),
            ]))
        if let profile,
            let write = try? Writes.createRecord(
                .trainingProfiles, id: uid, ownerID: uid, createdAt: now, content: profile.json, sealer: sealer)
        {
            out.append(write)
        }
        let meal = Meal.read(
            .object(
                JSONObject([
                    "v": .int(1), "day": .string(day.text), "time": .string("08:10"), "text": .string("Porridge and a coffee"),
                    "items": .array([]), "at": .int(ms - 62 * 60_000),
                ])))
        if let meal,
            let write = try? Writes.createRecord(
                .meals, id: "seed-meal", ownerID: uid, createdAt: now, content: meal.json, sealer: sealer)
        {
            out.append(write)
        }
        return out
    }
}
