import CoachPhone
import Engine
import Foundation
import Store
import StoreFirebase
import WidgetKit
import Wire

extension LiveAccount {
    /// Beside the journal's folders, not inside one: the wipe removes those and the mark must outlive them.
    var marks: FileEraseMarks { FileEraseMarks(url: files.appending(path: "erase-mark.json")) }

    func pendingErase() -> EraseMark? { marks.read() }

    func erase(_ source: (any JournalSource)?, uid: String, appleCode: String?) -> AsyncStream<EraseEvent> {
        let run = EraseRun(uid: uid, door: door(uid: uid, store: (source as? LiveSource)?.store), marks: marks)
        if !run.resuming { Diag.event(.eraseStarted) }
        let firebase = backend.firebase
        return AsyncStream { continuation in
            // Not cancelled with the stream: a step cut short would only be repeated by the next run.
            Task {
                let outcome = await run.run(appleCode: appleCode) { progress in
                    Diag.event(.eraseStep, ["step": .reason(progress.step.rawValue), "done": .int(progress.collectionsDone)])
                    continuation.yield(.progress(progress))
                }
                // The wipe terminates Firestore; a later sign-in in this process needs a live instance.
                firebase.reopen()
                switch outcome {
                case .finished:
                    continuation.yield(.finished)
                case .stopped(let failure, let removing):
                    Diag.event(.eraseStopped, ["reason": .reason(Self.reason(failure)), "removing": .bool(removing)])
                    continuation.yield(.stopped(failure, removing: removing))
                }
                continuation.finish()
            }
        }
    }

    func finishWipe() async {
        guard let mark = marks.read() else { return }
        _ = await EraseRun.finishWipe(door: door(uid: mark.uid, store: nil), marks: marks)
        backend.firebase.reopen()
    }

    private func door(uid: String, store: FirestoreStore?) -> FirestoreEraseDoor {
        FirestoreEraseDoor(
            handles: backend.handles, uid: uid, store: store,
            files: EraseFiles(
                outbox: files.appending(path: "outbox"), deviceFiles: DeviceFileName.directory(in: files, uid: uid)),
            keys: KeychainJournalKeyStore(),
            allowance: { () async throws(EraseFailure) in
                do { try await LiveCoachCalls.forThisBuild.eraseAllowance() } catch {
                    throw (error as? TransportError) == .offline ? .offline : .failed
                }
            },
            wipeApp: { items in
                Self.wipeDefaults(uid: uid, items: items, in: .standard)
                await Self.wipeSurfaces(items, watch: PhoneWatchLink.shared)
                PhoneWatchLink.shared.erased(uid)
            })
    }

    /// This sign-in's settings are every key naming its uid (`setting.<uid>.`, `firstRunDone.<uid>`, the consent
    /// keys); App lock's keys belong to the phone and name no one.
    static func wipeDefaults(uid: String, items: [EraseTable.DeviceItem], in defaults: UserDefaults) {
        if items.contains(.settings) {
            for key in defaults.dictionaryRepresentation().keys where key.contains(uid) { defaults.removeObject(forKey: key) }
        }
        if items.contains(.appLockSetting) {
            defaults.removeObject(forKey: DefaultsAppLockStore.onKey)
            defaults.removeObject(forKey: DefaultsAppLockStore.turnedOffKey)
        }
    }

    /// A resumed run or a finished wipe may start with no journal open, so no `SurfaceFeed` has cleared these.
    static func wipeSurfaces(_ items: [EraseTable.DeviceItem], watch: any WatchLinking) async {
        if items.contains(.widgetSnapshot) {
            await MainActor.run {
                SurfaceHost.shared.files.clear()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        if items.contains(.watchContext) {
            let day = DayModel(timeZone: .current).day(containing: Date()).text
            await watch.push(.signedOut(day: day), extras: WatchExtras())
        }
    }

    private static func reason(_ failure: EraseFailure) -> String {
        switch failure {
        case .offline: "offline"
        case .unsynced: "unsynced"
        case .needsProof: "needsProof"
        case .failed: "failed"
        }
    }
}
