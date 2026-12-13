import SwiftUI

// Train on the watch, drawn from plain values (TrainModel.swift) so that
// tools/watch-render.sh draws every screen on the Mac: today's sessions, the
// workout under way, the stop, and the summary. TrainRoot.swift joins them
// to the workout itself.

struct TrainActions {
  var pause: () -> Void = {}
  var resume: () -> Void = {}
  var done: () -> Void = {}
  var next: () -> Void = {}
  var end: () -> Void = {}
  var carryOn: () -> Void = {}
}

func trainGlyph(kind: String, activity: String?) -> String {
  if kind == "strength" { return "figure.strengthtraining.traditional" }
  switch activity {
  case "running": return "figure.run"
  case "cycling": return "figure.outdoor.cycle"
  case "elliptical": return "figure.elliptical"
  case "rowing": return "figure.rower"
  case "stairs": return "figure.stair.stepper"
  default: return "figure.walk"
  }
}

// MARK: Today's sessions

struct TrainList: View {
  let sessions: [TrainToday.Session]
  // False until the iPhone has ever sent a list.
  let heard: Bool
  var healthRefused = false
  var failed = false
  let start: (TrainToday.Session) -> Void

  var body: some View {
    NavigationStack {
      content
        .navigationTitle("Train")
        #if os(watchOS)
          .navigationBarTitleDisplayMode(.inline)
        #endif
    }
    .tint(WatchPalette.text)
  }

  @ViewBuilder private var content: some View {
    if sessions.isEmpty {
      if heard {
        WatchNotice(title: "Nothing left today", detail: "Today’s sessions from Train show here.")
      } else {
        WatchNotice(title: "Open Train on your iPhone", detail: "Today’s sessions show here once it has been opened.")
      }
    } else {
      ScrollView {
        VStack(spacing: 6) {
          if healthRefused {
            Footnote("Allow Penchant to save workouts: Settings, Health, Apps on this watch.")
          } else if failed {
            Footnote("The workout could not start. Try again.")
          }
          ForEach(sessions) { session in
            Button {
              start(session)
            } label: {
              TrainRow(session: session)
            }
            .buttonStyle(RowPress())
            .accessibilityLabel("\(session.title), \(session.minutes) minutes")
            .accessibilityHint("Starts the workout")
          }
        }
        .padding(.horizontal, 2)
      }
    }
  }
}

private struct TrainRow: View {
  let session: TrainToday.Session

  private var detail: String {
    let length = "\(session.minutes) min"
    return session.at.map { "\(length) · \(trainTime($0))" } ?? length
  }

  var body: some View {
    HStack(spacing: 6) {
      VStack(alignment: .leading, spacing: 1) {
        Text(session.title)
          .font(WatchType.text(16, .semibold))
          .foregroundStyle(WatchPalette.text)
          .lineLimit(2)
          .minimumScaleFactor(0.85)
        HStack(spacing: 4) {
          Image(systemName: trainGlyph(kind: session.kind, activity: session.activity))
            .font(.system(size: 11, weight: .semibold))
          Text(detail)
            .font(WatchType.text(13))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .foregroundStyle(WatchPalette.muted)
      }
      Spacer(minLength: 2)
      Image(systemName: "play.fill")
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(WatchPalette.onAccent)
        .frame(width: 26, height: 26)
        .background(WatchPalette.text, in: Circle())
    }
    .padding(.leading, 10)
    .padding(.trailing, 8)
    .padding(.vertical, 6)
    .frame(maxWidth: .infinity, minHeight: 52)
    .background(WatchPalette.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

// MARK: The workout

struct WorkoutScreen: View {
  let face: TrainFace
  let actions: TrainActions

  @State private var page = 1

  var body: some View {
    if let reading = face.stopped {
      StopScreen(reading: reading, face: face, actions: actions)
    } else if face.phase == .starting || face.phase == .saving {
      WorkoutWait(face: face)
    } else {
      TabView(selection: $page) {
        WorkoutControls(face: face, actions: actions) { page = 1 }
          .tag(0)
        WorkoutMetrics(face: face, actions: actions)
          .tag(1)
      }
      #if os(watchOS)
        .tabViewStyle(.page)
      #endif
    }
  }
}

struct WorkoutWait: View {
  let face: TrainFace

  var body: some View {
    VStack(spacing: 8) {
      ProgressView()
        .tint(WatchPalette.text)
      Text(face.title)
        .font(WatchType.display(18, .bold))
        .foregroundStyle(WatchPalette.text)
        .multilineTextAlignment(.center)
        .lineLimit(3)
      Text(face.phase == .saving ? "Saving to Health" : "Starting")
        .font(WatchType.text(15))
        .foregroundStyle(WatchPalette.muted)
    }
    .padding(.horizontal, 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

// The step, its countdown and what comes next at the top, the heart rate
// against the step's range at the foot, and a button only when the step waits
// on one: Done for a set or for the session's last step once its time is up
// (it runs on until then), Resume when paused. Pause, End and Skip are a swipe
// away (WorkoutControls), so the whole face fits the smallest watch without
// scrolling. The steps move on with the clock while the iPhone sleeps
// (TrainCue.shown); the session's own clock shows only before any step has
// come from the iPhone.
struct WorkoutMetrics: View {
  let face: TrainFace
  let actions: TrainActions
  // The render draws one moment.
  var now: Date?

  var body: some View {
    if let now {
      page(now)
    } else {
      TimelineView(.periodic(from: .now, by: 1)) { page($0.date) }
    }
  }

  private var paused: Bool { face.phase == .paused }

  // The last step past its end before the iPhone has said so: it runs on
  // until the wearer finishes.
  private func overTime(_ cue: TrainCue?, _ now: Date) -> Bool {
    cue?.next == nil && cue?.more != true && face.overdue(now)
  }

  private func page(_ now: Date) -> some View {
    let cue = face.shown(now)
    return GeometryReader { box in
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Text(cue?.title ?? face.title)
            .font(WatchType.text(17, .semibold))
            .foregroundStyle(WatchPalette.text)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
          if let label = label(cue, now), !label.isEmpty {
            Text(label)
              .font(WatchType.text(13))
              .foregroundStyle(WatchPalette.muted)
              .lineLimit(1)
              .minimumScaleFactor(0.75)
              .padding(.top, 1)
          }
          clock(cue, now)
            .font(WatchType.mono(46, .semibold))
            .foregroundStyle(paused ? WatchPalette.muted : WatchPalette.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.vertical, -4)
          StepBar(share: share(cue, now))
          if let next = cue?.next, !overTime(cue, now) {
            (Text("Next ").foregroundColor(WatchPalette.muted) + Text(next).foregroundColor(WatchPalette.text))
              .font(WatchType.text(14, .semibold))
              .lineLimit(2)
              .minimumScaleFactor(0.8)
              .padding(.top, 5)
              .accessibilityLabel("Next: \(next)")
          }
          Spacer(minLength: 6)
          HeartRow(face: face, cue: cue, gauge: !paused)
          button(cue, now)
        }
        .padding(.horizontal, 6)
        // Clear of the page dots.
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, minHeight: box.size.height, alignment: .topLeading)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
  }

  private func label(_ cue: TrainCue?, _ now: Date) -> String? {
    if paused { return "Paused" }
    guard let cue else { return "Steps show from your iPhone" }
    if overTime(cue, now) { return "Over time" }
    if face.overdue(now) { return "Open Penchant on your iPhone" }
    return cue.label
  }

  // The step's countdown, the set it waits on, or the session's clock.
  @ViewBuilder private func clock(_ cue: TrainCue?, _ now: Date) -> some View {
    if let cue, let left = cue.left {
      Text(trainClock(TimeInterval(left)))
    } else if let end = cue?.endDate {
      if overTime(cue, now) {
        Text(timerInterval: end...end.addingTimeInterval(86_400), countsDown: false)
      } else if paused || end <= now {
        Text(trainClock(max(0, end.timeIntervalSince(now))))
      } else {
        Text(timerInterval: now...end, countsDown: true)
      }
    } else if let cue, let set = cue.set, let sets = cue.sets {
      Text("\(set)").foregroundColor(WatchPalette.text)
        + Text("/\(sets)").foregroundColor(WatchPalette.muted)
    } else {
      elapsed(now)
    }
  }

  @ViewBuilder private func elapsed(_ now: Date) -> some View {
    if !paused, let started = face.started, started <= now {
      Text(timerInterval: started...started.addingTimeInterval(86_400), countsDown: false)
    } else {
      Text(trainClock(face.held))
    }
  }

  // How much of a timed step is left.
  private func share(_ cue: TrainCue?, _ now: Date) -> Double? {
    guard let cue, let total = cue.total, total > 0 else { return nil }
    if let left = cue.left { return min(1, Double(left) / Double(total)) }
    guard let end = cue.endDate else { return nil }
    return min(1, max(0, end.timeIntervalSince(now) / Double(total)))
  }

  @ViewBuilder private func button(_ cue: TrainCue?, _ now: Date) -> some View {
    if paused {
      WorkoutButton(title: "Resume", glyph: "play.fill", action: actions.resume)
        .padding(.top, 6)
    } else if let cue, !cue.timed || overTime(cue, now) {
      WorkoutButton(title: "Done", glyph: "checkmark", action: actions.done)
        .padding(.top, 6)
    }
  }
}

private struct StepBar: View {
  let share: Double?

  var body: some View {
    GeometryReader { box in
      ZStack(alignment: .leading) {
        Capsule().fill(WatchPalette.surface2)
        if let share {
          Capsule().fill(WatchPalette.text)
            .frame(width: max(3, box.size.width * share))
        }
      }
    }
    .frame(height: 3)
    .opacity(share == nil ? 0 : 1)
    .accessibilityHidden(true)
  }
}

// The heart rate in its zone's colour, with the step's range and where the
// rate sits against it.
private struct HeartRow: View {
  let face: TrainFace
  // The step shown, whose range this is: a step the watch moved on to by
  // itself has none until the iPhone sends it.
  let cue: TrainCue?
  var gauge = true

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var beat = false

  private var colour: Color { face.bpm == nil ? WatchPalette.muted : WatchPalette.zone(face.zone) }

  private var range: String? {
    switch (cue?.lo, cue?.hi) {
    case (let lo?, let hi?): return "\(lo)–\(hi)"
    case (let lo?, nil): return "\(lo)+"
    case (nil, let hi?): return "to \(hi)"
    default: return nil
    }
  }

  var body: some View {
    VStack(spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Image(systemName: "heart.fill")
          .font(.system(size: 14, weight: .bold))
          .foregroundStyle(colour)
          .scaleEffect(beat ? 1.18 : 1)
        Text(face.bpm.map(String.init) ?? "--")
          .font(WatchType.mono(26, .semibold))
          .foregroundStyle(colour)
          .contentTransition(.numericText())
          .lineLimit(1)
          .minimumScaleFactor(0.6)
        Spacer(minLength: 2)
        if let range {
          Text(range)
            .font(WatchType.mono(14))
            .foregroundStyle(WatchPalette.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else if let zone = face.zone {
          Text("Zone \(zone)")
            .font(WatchType.text(14))
            .foregroundStyle(WatchPalette.muted)
            .lineLimit(1)
        }
      }
      if gauge, let lo = cue?.lo, let hi = cue?.hi, hi > lo {
        RangeGauge(lo: lo, hi: hi, bpm: face.bpm, colour: colour)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(face.bpm.map { "Heart rate \($0)" } ?? "No heart rate yet")
    .accessibilityValue(range ?? face.zone.map { "Zone \($0)" } ?? "")
    .onAppear {
      guard !reduceMotion, face.bpm != nil, face.phase == .running else { return }
      withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { beat = true }
    }
  }
}

// The step's range as a band, a span of the same width either side of it,
// and the heart rate as a dot that stops at the ends.
private struct RangeGauge: View {
  let lo: Int
  let hi: Int
  let bpm: Int?
  let colour: Color

  var body: some View {
    GeometryReader { box in
      let span = Double(max(hi - lo, 10))
      let from = Double(lo) - span
      let width = box.size.width
      let place = { (value: Double) in width * min(1, max(0, (value - from) / (3 * span))) }
      ZStack(alignment: .leading) {
        Capsule().fill(WatchPalette.surface2)
        Capsule().fill(WatchPalette.text.opacity(0.4))
          .frame(width: place(Double(hi)) - place(Double(lo)))
          .offset(x: place(Double(lo)))
        if let bpm {
          Circle().fill(colour)
            .overlay(Circle().strokeBorder(Color.black, lineWidth: 1.5))
            .frame(width: 11, height: 11)
            .offset(x: min(width - 11, max(0, place(Double(bpm)) - 5.5)))
        }
      }
      .frame(height: 11)
    }
    .frame(height: 11)
    .accessibilityHidden(true)
  }
}

private struct WorkoutButton: View {
  let title: String
  let glyph: String
  var filled = true
  var ink = WatchPalette.text
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: glyph)
          .font(.system(size: 13, weight: .bold))
        Text(title)
          .font(WatchType.text(16, .bold))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .foregroundStyle(filled ? WatchPalette.onAccent : ink)
      .frame(maxWidth: .infinity, minHeight: 38)
      .background(filled ? ink : WatchPalette.surface2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    .buttonStyle(RowPress())
  }
}

// A swipe from the metrics: end, pause, and past this step.
struct WorkoutControls: View {
  let face: TrainFace
  let actions: TrainActions
  var back: () -> Void = {}

  var body: some View {
    ScrollView {
      VStack(spacing: 6) {
        WorkoutButton(title: "End", glyph: "xmark", filled: false, ink: WatchPalette.danger, action: actions.end)
        if face.phase == .paused {
          WorkoutButton(title: "Resume", glyph: "play.fill") {
            actions.resume()
            back()
          }
        } else {
          WorkoutButton(title: "Pause", glyph: "pause.fill", filled: false) {
            actions.pause()
            back()
          }
        }
        if face.cue != nil {
          WorkoutButton(title: "Skip step", glyph: "forward.end.fill", filled: false) {
            actions.next()
            back()
          }
        }
        if !face.linked {
          Footnote("Not reaching your iPhone. The workout is still recording.")
        }
      }
      .padding(.horizontal, 6)
      .padding(.bottom, 6)
    }
  }
}

// MARK: The stop

// The heart rate held over the session's ceiling. It fills the screen until
// the wearer answers it, or the iPhone does.
struct StopScreen: View {
  let reading: Int
  let face: TrainFace
  let actions: TrainActions

  var body: some View {
    VStack(spacing: 2) {
      Text("STOP")
        .font(WatchType.display(26, .black))
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text("\(face.bpm ?? reading)")
          .font(WatchType.mono(40, .semibold))
          .contentTransition(.numericText())
        Text("bpm")
          .font(WatchType.text(15, .semibold))
      }
      .padding(.top, -4)
      Text(face.ceiling.map { "Over your limit of \($0). Slow right down." } ?? "Slow right down.")
        .font(WatchType.text(14, .semibold))
        .multilineTextAlignment(.center)
        .lineLimit(3)
        .minimumScaleFactor(0.8)
      Spacer(minLength: 4)
      HStack(spacing: 6) {
        Button(action: actions.end) {
          Text("End")
            .font(WatchType.text(16, .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(WatchPalette.danger)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(WatchPalette.onAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(RowPress())
        Button(action: actions.carryOn) {
          Text("Carry on")
            .font(WatchType.text(16, .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(WatchPalette.onAccent)
            .padding(.horizontal, 8)
            .frame(minHeight: 38)
            .overlay(
              RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(WatchPalette.onAccent, lineWidth: 1.5))
        }
        .buttonStyle(RowPress())
        .layoutPriority(1)
      }
    }
    .foregroundStyle(WatchPalette.onAccent)
    .padding(.horizontal, 6)
    .padding(.bottom, 4)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .background(WatchPalette.danger.ignoresSafeArea())
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Stop. Heart rate \(face.bpm ?? reading)")
  }
}

// MARK: After

struct SummaryScreen: View {
  let summary: TrainSummary
  let done: () -> Void

  private var figures: [(String, String)] {
    var all = [("Time", trainClock(summary.seconds))]
    if let avg = summary.avg { all.append(("Average", "\(avg)")) }
    if let peak = summary.peak { all.append(("Peak", "\(peak)")) }
    if let kcal = summary.kcal, kcal >= 1 { all.append(("Kcal", "\(Int(kcal.rounded()))")) }
    return all
  }

  private var detail: String {
    switch summary.outcome {
    case .saved: return summary.title
    case .short: return "Under a minute, so nothing was kept."
    case .discarded: return "Ended on your iPhone without saving."
    case .failed: return "Health could not save this workout."
    }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 6) {
          Image(systemName: summary.saved ? "checkmark.circle.fill" : "minus.circle")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(summary.saved ? WatchPalette.clearInk : WatchPalette.muted)
          Text(summary.saved ? "Saved to Health" : "Not saved")
            .font(WatchType.display(17, .bold))
            .foregroundStyle(WatchPalette.text)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        Text(detail)
          .font(WatchType.text(14))
          .foregroundStyle(WatchPalette.muted)
          .lineLimit(2)
        if summary.saved {
          LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
            ForEach(figures, id: \.0) { figure in
              VStack(alignment: .leading, spacing: 0) {
                Text(figure.1)
                  .font(WatchType.mono(20, .semibold))
                  .foregroundStyle(WatchPalette.text)
                  .lineLimit(1)
                  .minimumScaleFactor(0.6)
                Text(figure.0)
                  .font(WatchType.text(12))
                  .foregroundStyle(WatchPalette.muted)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, 8)
              .padding(.vertical, 5)
              .background(WatchPalette.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
          }
        }
        WorkoutButton(title: "Done", glyph: "checkmark", action: done)
          .padding(.top, 2)
      }
      .padding(.horizontal, 6)
    }
  }
}

#if DEBUG
  // Made-up values for `-penchantDemo train-…` and tools/watch-render.sh.
  enum TrainDemo {
    static let sessions = [
      TrainToday.Session(
        id: "demo_1", title: "Intervals 4×4", kind: "intervals", activity: "running", minutes: 38, at: 7 * 60 + 30,
        stop: 181),
      TrainToday.Session(
        id: "demo_2", title: "Strength: full body", kind: "strength", activity: nil, minutes: 45, at: 18 * 60,
        stop: 181),
    ]

    static func cue(
      _ title: String, _ label: String, ends: TimeInterval? = nil, total: Int? = nil, set: Int? = nil,
      sets: Int? = nil, lo: Int? = nil, hi: Int? = nil, next: String? = nil, now: Date = Date()
    ) -> TrainCue {
      TrainCue(
        n: 1, title: title, label: label, ends: ends.map { now.addingTimeInterval($0).timeIntervalSince1970 },
        left: nil, total: total, set: set, sets: sets, lo: lo, hi: hi, next: next, paused: nil)
    }

    static func running(now: Date = Date()) -> TrainFace {
      TrainFace(
        phase: .running, title: "Intervals 4×4", kind: "intervals", started: now.addingTimeInterval(-754), bpm: 163,
        kcal: 141, max: 186, ceiling: 181,
        cue: cue("Hard effort", "Round 2 of 4", ends: 152, total: 240, lo: 158, hi: 171, next: "Easy jog", now: now),
        linked: true)
    }

    // A walk with its steps ahead, as the iPhone sends them.
    static func walk(now: Date = Date()) -> TrainFace {
      var cue = cue("Slow walk", "Round 1 of 3", ends: 94, total: 180, lo: 100, hi: 115, next: "Brisk walk", now: now)
      cue.s = "3.0"
      cue.ahead = [
        TrainStep(s: "4.0", title: "Brisk walk", label: "Round 1 of 3", secs: 600, lead: 3),
        TrainStep(s: "5.0", title: "Slow walk", label: "Round 2 of 3", secs: 180, lead: 3),
      ]
      cue.more = true
      return TrainFace(
        phase: .running, title: "Walk intervals", kind: "walk", started: now.addingTimeInterval(-806), bpm: 108,
        kcal: 61, max: 186, ceiling: 181, cue: cue, linked: true)
    }

    static func set(now: Date = Date()) -> TrainFace {
      TrainFace(
        phase: .running, title: "Strength: full body", kind: "strength", started: now.addingTimeInterval(-1130),
        bpm: 118, kcal: 96, max: 186, ceiling: 181,
        cue: cue("Goblet squat", "8 reps · 16 kg", set: 2, sets: 3, next: "Rest", now: now), linked: true)
    }

    static func paused(now: Date = Date()) -> TrainFace {
      var face = running(now: now)
      face.phase = .paused
      face.held = 754
      face.bpm = 139
      face.cue?.ends = nil
      face.cue?.left = 152
      return face
    }

    // Started on the wrist, the iPhone not yet following.
    static func open(now: Date = Date()) -> TrainFace {
      TrainFace(
        phase: .running, title: "Easy run", kind: "easy", started: now.addingTimeInterval(-312), bpm: 128,
        kcal: 44, max: 186, ceiling: 181)
    }

    static func stop(now: Date = Date()) -> TrainFace {
      var face = running(now: now)
      face.bpm = 184
      face.stopped = 183
      return face
    }

    static let summary = TrainSummary(
      title: "Intervals 4×4", outcome: .saved, seconds: 2284, avg: 148, peak: 176, kcal: 412)
  }
#endif
