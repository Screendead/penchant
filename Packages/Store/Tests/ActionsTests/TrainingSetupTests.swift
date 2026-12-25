import Foundation
import Store
import Testing

@testable import Actions

/// What setup and settings write must read back through the frozen app's profile reader, and a change must keep
/// every key it did not touch.
@Test func aProfileMadeAndChangedReadsBackWithItsLoadsInTheFrozenShape() async throws {
    let (j, run) = try await World.journal()
    let make = try await run.run(
        TrainingSetProfile.self,
        .init(weekdays: [5, 1, 3], trainAtMinute: 420, equipment: [.dumbbells, .gym], cardio: .running, birthYear: 1990, startWeek: 5),
        ctx: World.ctx(), confirmed: true)
    #expect(make.outcome == .applied)
    let stored = try #require(try await j.record(.trainingProfiles, id: "uid-1")?.opened)
    let p = try #require(TrainingProfile.read(stored))
    #expect(p.weekdays == [1, 3, 5] && p.trainAtMinute == 420 && p.cardio == .running && p.startWeek == 5)
    #expect(p.equipment == [.dumbbells, .gym] && p.birthYear == 1990 && p.startedOn == World.ctx().today.text)

    let loads = try await run.run(TrainingSetLoads.self, .init(dumbbells: [10, 2.5, 5, 5], pairs: true), ctx: World.ctx())
    #expect(loads.words == "Dumbbells: pairs of 2.5, 5 and 10 kg.")
    _ = try await run.run(TrainingSetProfile.self, .init(weekdays: [2]), ctx: World.ctx(), confirmed: true)
    let changed = try #require(try await j.record(.trainingProfiles, id: "uid-1")?.opened)
    let after = try #require(TrainingProfile.read(changed))
    #expect(after.weekdays == [2] && after.startWeek == 5 && after.cardio == .running && after.birthYear == 1990)
    #expect(after.kit?["db"] == .object(JSONObject(["t": .string("list"), "n": .int(2), "w": .array([.double(2.5), .double(5), .double(10)])])))

    let kit = try await run.run(TrainingSetProfile.self, .init(trainAtMinute: 420, equipment: [.dumbbells, .pullUpBar]), ctx: World.ctx(), confirmed: true)
    #expect(kit.words == "Added to your kit: pull-up bar. Taken out of your kit: a gym", "only what changed is said")

    let refused = try await run.run(TrainingSetLoads.self, .init(kettlebells: [250]), ctx: World.ctx())
    #expect(refused.outcome == .refused([.amount]))
}

@Test func aNewProfileNeedsABirthYear() async throws {
    let (_, run) = try await World.journal()
    let r = try await run.run(TrainingSetProfile.self, .init(weekdays: [1]), ctx: World.ctx(), confirmed: true)
    #expect(r.outcome == .refused([.amount]))
}
