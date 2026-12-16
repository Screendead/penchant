import SwiftUI

// Launched as: PersonaSeeder --persona <id> [--days <n>] [--no-health] [--no-calendar]
// Progress goes to stdout and to Documents/seed-status.txt in the app's data
// container; the last line is "SEED DONE ..." or "SEED FAILED ...".
@main
struct PersonaSeederApp: App {
  @StateObject private var run = SeedRun()

  var body: some Scene {
    WindowGroup {
      Text(run.status).font(.system(.body, design: .monospaced)).padding()
        .task { await run.start() }
    }
  }
}

@MainActor
final class SeedRun: ObservableObject {
  @Published var status = "starting"
  private let statusFile = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("seed-status.txt")
  private var started = false

  private func log(_ line: String) {
    status = line
    print(line)
    fflush(stdout)
    let data = (line + "\n").data(using: .utf8)!
    if let h = try? FileHandle(forWritingTo: statusFile) {
      h.seekToEndOfFile(); h.write(data); try? h.close()
    } else {
      try? data.write(to: statusFile)
    }
  }

  private func arg(_ name: String) -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
  }

  func start() async {
    guard !started else { return }
    started = true
    try? FileManager.default.removeItem(at: statusFile)
    guard let id = arg("--persona") else { return log("idle: launch with --persona <id>") }
    var persona = personas[id] ?? defaultPersona(id, days: 60)
    if let d = arg("--days").flatMap(Int.init) { persona.days = d }
    let flags = CommandLine.arguments
    let now = Date()
    log("seeding \(id) days=\(persona.days)")
    var summary: [String] = ["persona=\(id)", "days=\(persona.days)"]
    if personas[id] == nil { summary.append("profile=default") }
    var failed: [String] = []
    let t0 = Date()

    if !flags.contains("--no-health") {
      let health = HealthWriter()
      do {
        if try await health.needsSheet() { log("AUTH NEEDED: tap Select All, scroll down, tap Allow") }
        try await health.authorize()
        log("health authorized")
        let removed = try await health.wipe()
        log("health: removed \(removed) earlier samples")
        if persona.days > 0 { try await health.seed(persona, now: now, log: log) }
        if !health.firstWorkoutCheck.isEmpty { log(health.firstWorkoutCheck) }
        summary += health.counts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
      } catch {
        failed.append("health: \(error)")
      }
    }

    if !flags.contains("--no-calendar") {
      let cal = CalendarWriter()
      do {
        try await cal.authorize()
        try cal.wipe()
        try cal.seed(persona, now: now)
        summary.append("calendarEvents=\(cal.count)")
      } catch {
        failed.append("calendar: \(error)")
      }
    }

    summary.append(String(format: "seconds=%.0f", Date().timeIntervalSince(t0)))
    if failed.isEmpty {
      finish("SEED DONE " + summary.joined(separator: " "), 0)
    } else {
      finish("SEED FAILED " + failed.joined(separator: "; ") + " | " + summary.joined(separator: " "), 1)
    }
  }

  private func finish(_ line: String, _ code: Int32) {
    log(line)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { exit(code) }
  }
}
