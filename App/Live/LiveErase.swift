import CoachPhone
import Engine
import Foundation
import Store
import StoreFirebase
import WidgetKit
import Wire

/// Whether the signed-in account still exists. The SDK signs out by itself the moment the server says it does not, so one
/// check serves every caller and `settled` waits for its mark: the sign-out alone would leave the journal on this phone.
actor GoneCheck {
    private var asking: Task<Bool, Never>?

    static func marks(_ files: URL) -> FileEraseMarks { FileEraseMarks(url: files.appending(path: "erase-mark.json")) }

    func check(_ auth: AccountAuth, files: URL) async -> Bool {
        if let asking { return await asking.value }
        let task = Task {
            guard let uid = await auth.goneUser() else { return false }
            try? Self.marks(files).write(EraseMark(uid: uid, next: .device))
            return true
        }
        asking = task
        defer { asking = nil }
        return await task.value
    }

    func settled() async { _ = await asking?.value }
}

/// Files outside the journal's own folders: exports and reports waiting to be shared, Health's reading places, and what
/// the older app kept in the same container.
enum LooseFiles {
    /// The frameworks' own, which hold no journal, and the two folders with steps of their own.
    static let kept = ["com.", "firebase", "google", "firestore", "journal"]

    static func wipe(home: URL = .homeDirectory) throws(EraseFailure) {
        let fm = FileManager.default
        // iOS's pictures of the last pages seen, for the app switcher.
        for item in (try? fm.contentsOfDirectory(at: home.appending(path: "Library/SplashBoard/Snapshots"), includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: item)
        }
        for folder in ["Documents", "Library/Caches", "Library/Application Support", "tmp"] {
            let url = home.appending(path: folder)
            for item in (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [] {
                let name = item.lastPathComponent.lowercased()
                if kept.contains(where: name.hasPrefix) { continue }
                do { try fm.removeItem(at: item) } catch {
                    if fm.fileExists(atPath: item.path) { throw .failed }
                }
            }
        }
    }
}

/// The App Group past the snapshot's own files: today's sessions, Screen Time's steps, and the older app's widget and
/// Night out records.
enum AppGroupStore {
    static func wipe() {
        if let defaults = UserDefaults(suiteName: AppGroup.id) {
            for key in defaults.dictionaryRepresentation().keys { defaults.removeObject(forKey: key) }
        }
        let fm = FileManager.default
        guard let folder = fm.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) else { return }
        // The hidden file there is iOS's own record of the container.
        for item in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        where item.lastPathComponent != "Library" { try? fm.removeItem(at: item) }
    }
}

extension LiveAccount {
    /// Beside the journal's folders, not inside one: the wipe removes those and the mark must outlive them.
    var marks: FileEraseMarks { GoneCheck.marks(files) }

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
        await backend.gone.settled()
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
            reopen: { [firebase = backend.firebase] in
                firebase.reopen()
                return firebase.handles.firestore
            },
            wipeApp: { items throws(EraseFailure) in
                await Self.wipeSystem(items)
                await Self.wipeSurfaces(items, watch: PhoneWatchLink.shared)
                PhoneWatchLink.shared.erased(uid)
                if items.contains(.looseFiles) { try LooseFiles.wipe() }
                // Last: what the others stop may still write a setting.
                Self.wipeDefaults(uid: uid, items: items, in: .standard)
            })
    }

    /// Another phone deleted the account this one is signed in to: clears this phone, as the erase's last step does.
    func leaveIfGone() async -> Bool { await backend.gone.check(auth, files: files) }

    /// Every setting but the system's own and those naming another sign-in: a key that names no one, the older app's
    /// among them, was this person's too.
    static func wipeDefaults(uid: String, items: [EraseTable.DeviceItem], in defaults: UserDefaults) {
        if items.contains(.settings) {
            for key in defaults.dictionaryRepresentation().keys where !namesAnother(key, than: uid) && !isSystem(key) {
                defaults.removeObject(forKey: key)
            }
        }
        if items.contains(.appLockSetting) {
            defaults.removeObject(forKey: DefaultsAppLockStore.onKey)
            defaults.removeObject(forKey: DefaultsAppLockStore.turnedOffKey)
        }
    }

    /// Firebase's uids are 28 letters and digits, alone or as a part of a key between dots.
    private static func namesAnother(_ key: String, than uid: String) -> Bool {
        !key.contains(uid)
            && key.split(separator: ".").contains { $0.count == 28 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }
    }

    private static func isSystem(_ key: String) -> Bool { key.hasPrefix("Apple") || key.hasPrefix("NS") || key.hasPrefix("com.apple.") }

    @MainActor private static func wipeSystem(_ items: [EraseTable.DeviceItem]) async {
        if items.contains(.notifications) {
            await SystemNotifier.shared.cancelEverything()
            await SessionRuntime.endActivities()
        }
        // A workout left running by a session whose app was killed.
        if await PhoneWorkout.shared.recovered() != nil { await PhoneWorkout.shared.end(save: false) }
        if items.contains(.screenTime) { await ScreenTimeSource().forget() }
    }

    /// A resumed run or a finished wipe may start with no journal open, so no `SurfaceFeed` has cleared these.
    static func wipeSurfaces(_ items: [EraseTable.DeviceItem], watch: any WatchLinking) async {
        if items.contains(.widgetSnapshot) {
            await MainActor.run {
                SurfaceHost.shared.forget()
                AppGroupStore.wipe()
                WidgetCenter.shared.reloadAllTimelines()
                PenchantShortcuts.updateAppShortcutParameters()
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
