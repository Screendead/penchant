import Foundation
@preconcurrency import HealthKit
import Store

/// A chosen habit's entries in Apple Health, as the older app wrote them. Neither type is in `HealthSource`'s read
/// set, so an entry is never read back as an outcome.
final class HealthWriter: HealthWriting, @unchecked Sendable {
    private let store = HKHealthStore()

    var available: Bool { HKHealthStore.isHealthDataAvailable() }

    static func type(_ kind: HealthWriteKind) -> (type: HKQuantityType, unit: HKUnit) {
        switch kind {
        case .alcohol: (HKQuantityType(.numberOfAlcoholicBeverages), .count())
        case .caffeine: (HKQuantityType(.dietaryCaffeine), .gramUnit(with: .milli))
        }
    }

    @concurrent func permission(_ kind: HealthWriteKind) async -> HealthWritePermission {
        guard available else { return .refused }
        return switch store.authorizationStatus(for: Self.type(kind).type) {
        case .sharingAuthorized: .allowed
        case .sharingDenied: .refused
        default: .notAsked
        }
    }

    func request(_ kind: HealthWriteKind) async -> Bool {
        guard available else { return false }
        do {
            try await store.requestAuthorization(toShare: [Self.type(kind).type], read: [])
        } catch {
            return false
        }
        return await permission(kind) == .allowed
    }

    func write(_ sample: HealthSample, entry id: String, version: Int64) async -> Bool {
        guard await permission(sample.kind) == .allowed else { return false }
        let (type, unit) = Self.type(sample.kind)
        let object = HKQuantitySample(
            type: type, quantity: HKQuantity(unit: unit, doubleValue: sample.value), start: sample.at, end: sample.at,
            metadata: [
                HKMetadataKeySyncIdentifier: HealthWrite.syncID(entry: id),
                HKMetadataKeySyncVersion: NSNumber(value: version),
                HealthWrite.habitKey: HealthWrite.habitTag(sample.habitID),
            ])
        do {
            try await store.save(object)
            return true
        } catch {
            return false
        }
    }

    func delete(entry id: String) async -> Bool {
        // With nothing ever allowed there is nothing of ours to remove.
        await delete(
            HKQuery.predicateForObjects(
                withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [HealthWrite.syncID(entry: id)])) ?? true
    }

    func delete(habit id: String) async -> Bool {
        await delete(
            HKQuery.predicateForObjects(withMetadataKey: HealthWrite.habitKey, allowedValues: [HealthWrite.habitTag(id)]))
            ?? false
    }

    /// Deletes what matches among Penchant's own samples of the types it may write; nil when it may write neither.
    private func delete(_ matching: NSPredicate) async -> Bool? {
        var allowed: [HealthWriteKind] = []
        for kind in HealthWriteKind.allCases where await permission(kind) == .allowed { allowed.append(kind) }
        if allowed.isEmpty { return nil }
        let own = NSCompoundPredicate(andPredicateWithSubpredicates: [
            matching, HKQuery.predicateForObjects(from: HKSource.default()),
        ])
        var done = true
        for kind in allowed {
            do {
                _ = try await store.deleteObjects(of: Self.type(kind).type, predicate: own)
            } catch {
                if (error as? HKError)?.code != .errorNoData { done = false }
            }
        }
        return done
    }
}
