import Foundation
import Store
import UIKit

/// The event log: in memory from launch, kept in the sealed device file `diag-events` once a journal's key is
/// loaded, and the debug bundle written from it.
final class LiveDiagnostics: DiagnosticsLogging, @unchecked Sendable {
    /// Guards the rings, the file and the pending write.
    private let lock = NSLock()
    /// Held across a file write and by `forget`, so a write already under way never lands after the file is gone.
    private let writing = NSLock()
    private let queue = DispatchQueue(label: "diagnostics.file", qos: .utility)
    private var rings = DiagRings()
    private var runs: [String: DiagRun]
    private var seq = 0
    private var file: SealedDeviceFile?
    /// Memory holds something the file lacks.
    private var dirty = false
    private var flushPending = false
    /// Advanced by `forget` and by another journal's attach: a write scheduled before either is dropped.
    private var generation = 0
    private var observer: NSObjectProtocol?
    private let launch: LaunchCheck

    let run: String
    let build: String
    let version: String
    let folder: URL
    let flushDelay: TimeInterval

    init(
        folder: URL = FileManager.default.temporaryDirectory.appending(path: "penchant-debug"),
        flushDelay: TimeInterval = 10, now: Date = Date()
    ) {
        let info = Bundle.main.infoDictionary
        build = info?["CFBundleVersion"] as? String ?? "0"
        version = info?["CFBundleShortVersionString"] as? String ?? "0"
        launch = LaunchCheck(build: build, now: now)
        run = Self.runID()
        runs = [run: DiagRun(build: build, startedAt: now)]
        self.folder = folder
        self.flushDelay = flushDelay
    }

    static func runID() -> String {
        let letters = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<8).map { _ in letters.randomElement()! })
    }

    func start() {
        launch.start()
        Diag.setSink { [weak self] event in self?.record(event) }
        observer = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: nil
        ) { [weak self] _ in self?.flushNow() }
        emptyFolder()
    }

    func record(_ event: DiagEvent) {
        lock.withLock {
            seq += 1
            rings.record(event.stamped(run: run, seq: seq))
            rings.prune(now: event.at)
            dirty = true
        }
        scheduleFlush()
        launch.record(event)
    }

    /// The signed-in journal's file: what it holds joins memory, and memory is written back. Another journal's file
    /// starts from that file alone.
    func attach(_ next: SealedDeviceFile?) {
        guard let next else { return }
        let same = lock.withLock { file?.url == next.url }
        if same { return }
        let stored = next.read().flatMap { try? JSON.decode($0) }.flatMap(DiagLogFile.read)
        lock.withLock {
            if file != nil {
                generation += 1
                rings = DiagRings()
                runs = runs.filter { $0.key == run }
            }
            file = next
            if let stored {
                rings.merge(stored.events)
                for (id, r) in stored.runs where id != run { runs[id] = r }
            }
            rings.prune(now: Date())
            dirty = true
        }
        flushNow()
    }

    func recent(area: DiagArea?) async -> [DiagEvent] { lock.withLock { rings.recent(200, area: area) } }

    /// The log as its file holds it: the bundle's `events` section.
    func logJSON() -> JSONValue { lock.withLock { DiagLogFile.json(rings, runs: runs) } }

    func bundle(_ scope: DiagScope, journal: JournalModel?) async -> URL? {
        let file: SealedDeviceFile? = await MainActor.run { journal?.deviceFile(.diagEvents) }
        attach(file)
        let log = logJSON()
        let (run, build, version) = (run, build, version)
        let made: JSONValue = await MainActor.run {
            let context = DiagContext(journal: journal, log: log, run: run, build: build, now: Date())
            return DiagBundle.envelope(
                version: version, build: build, os: "ios", osVersion: Self.osVersion, createdAt: context.now,
                utcOffsetMinutes: TimeZone.current.secondsFromGMT(for: context.now) / 60, scope: scope,
                sections: DiagSections.collect(scope, context))
        }
        emptyFolder()
        let url = folder.appending(path: DiagSections.fileName(build: build, at: Date(), scope: scope))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSON.encode(made).write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            emptyFolder()
            return nil
        }
    }

    func discard(_ bundle: URL) async { emptyFolder() }

    func forget() async {
        writing.withLock {
            let gone: SealedDeviceFile? = lock.withLock {
                generation += 1
                let gone = file
                file = nil
                rings = DiagRings()
                runs = runs.filter { $0.key == run }
                dirty = false
                return gone
            }
            gone?.delete()
        }
        emptyFolder()
    }

    // MARK: The file

    private func scheduleFlush() {
        let due: Int? = lock.withLock {
            guard file != nil, !flushPending else { return nil }
            flushPending = true
            return generation
        }
        guard let due else { return }
        queue.asyncAfter(deadline: .now() + flushDelay) { [weak self] in self?.write(generation: due) }
    }

    private func flushNow() {
        let due = lock.withLock { generation }
        queue.async { [weak self] in self?.write(generation: due) }
    }

    private func write(generation due: Int) {
        writing.withLock {
            let pending: (file: SealedDeviceFile, bytes: Data)? = lock.withLock {
                flushPending = false
                guard due == generation, dirty, let file else { return nil }
                dirty = false
                return (file, JSON.encode(DiagLogFile.json(rings, runs: runs)))
            }
            if let pending { pending.file.write(pending.bytes) }
        }
    }

    /// Returns once every write already asked for has landed.
    func waitForWrites() { queue.sync {} }

    private func emptyFolder() {
        let manager = FileManager.default
        for url in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
            try? manager.removeItem(at: url)
        }
    }

    static var osVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
}
