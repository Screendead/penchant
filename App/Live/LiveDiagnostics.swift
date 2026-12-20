import Foundation
import Store

/// The event log in memory. Its sealed device file and the bundle are the diagnostics owner's.
final class LiveDiagnostics: DiagnosticsLogging, @unchecked Sendable {
    private let lock = NSLock()
    private var rings = DiagRings()

    func start() {
        Diag.setSink { [weak self] event in
            guard let self else { return }
            self.lock.withLock {
                self.rings.record(event)
                self.rings.prune(now: event.at)
            }
        }
    }

    func recent(area: DiagArea?) async -> [DiagEvent] { lock.withLock { rings.recent(200, area: area) } }
    func bundle(_ scope: DiagScope, journal: JournalModel?) async -> URL? { nil }
    func discard(_ bundle: URL) async {}
    func forget() async { lock.withLock { rings = DiagRings() } }
}
