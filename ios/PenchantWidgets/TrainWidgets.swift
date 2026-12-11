import ActivityKit
import SwiftUI
import WidgetKit

// The session player on the Lock Screen and in the Dynamic Island
// (TrainCues.swift). Exercise names only: nothing from the journal or Health.
@available(iOS 17.0, *)
struct TrainSessionWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TrainSessionAttributes.self) { context in
      TrainSessionLockScreen(context: context)
        .activityBackgroundTint(Palette.bg)
        .activitySystemActionForegroundColor(Palette.text)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          TrainStepLabel(context: context).padding(.leading, 4)
        }
        DynamicIslandExpandedRegion(.trailing) {
          TrainCountdown(context: context, size: 28).padding(.trailing, 4)
        }
        DynamicIslandExpandedRegion(.bottom) {
          TrainNextLine(context: context)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
      } compactLeading: {
        Image(systemName: "figure.strengthtraining.functional")
          .foregroundStyle(Palette.text)
      } compactTrailing: {
        TrainCountdown(context: context, size: 14).frame(maxWidth: 48)
      } minimal: {
        TrainCountdown(context: context, size: 12)
      }
    }
  }
}

// Past the step's end with no update, the app is suspended: the step shown has
// ended, so the next one leads.
@available(iOS 17.0, *)
private func stepEnded(_ context: ActivityViewContext<TrainSessionAttributes>) -> Bool {
  context.isStale && context.state.over != nil && !context.state.done
    && context.state.runsOn != true
}

// Past the last step's planned end: it runs on until finished in the app.
@available(iOS 17.0, *)
private func overTime(_ context: ActivityViewContext<TrainSessionAttributes>) -> Bool {
  context.isStale && context.state.runsOn == true && !context.state.done
}

@available(iOS 17.0, *)
private struct TrainSessionLockScreen: View {
  let context: ActivityViewContext<TrainSessionAttributes>

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 14) {
        TrainStepLabel(context: context)
        Spacer(minLength: 8)
        TrainCountdown(context: context, size: 34)
      }
      TrainNextLine(context: context)
      if let from = context.state.from, let ends = context.state.ends, from < ends, !stepEnded(context) {
        ProgressView(timerInterval: from...ends, countsDown: false) { EmptyView() } currentValueLabel: {
          EmptyView()
        }
        .tint(Palette.text)
      }
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 14)
  }
}

@available(iOS 17.0, *)
private struct TrainStepLabel: View {
  let context: ActivityViewContext<TrainSessionAttributes>

  var body: some View {
    let state = context.state
    VStack(alignment: .leading, spacing: 2) {
      Text(
        overTime(context)
          ? (state.left == nil ? "Over time" : "Paused")
          : stepEnded(context) ? "Step over" : (state.detail ?? context.attributes.title))
        .font(Typeface.text(13))
        .foregroundStyle(Palette.muted)
        .lineLimit(1)
      Text(state.done ? "Session done" : state.step)
        .font(Typeface.display(20, .heavy))
        .foregroundStyle(Palette.text)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
  }
}

@available(iOS 17.0, *)
private struct TrainNextLine: View {
  let context: ActivityViewContext<TrainSessionAttributes>

  var body: some View {
    let ended = stepEnded(context)
    let loud = ended || overTime(context)
    if let line = ended
      ? context.state.over.map({ "\($0) · open Penchant" })
      : overTime(context) ? context.state.over : context.state.next,
      !context.state.done
    {
      Text(line)
        .font(Typeface.text(13, loud ? .semibold : .regular))
        .foregroundStyle(loud ? Palette.text : Palette.muted)
        .lineLimit(2)
    }
  }
}

// The system's timer text from the wall-clock end, so it ticks with no update
// and stops at zero, or for a last step that runs on, counts down to the end
// and then up past it; the time left (or over) while paused; nothing for a set.
@available(iOS 17.0, *)
private struct TrainCountdown: View {
  let context: ActivityViewContext<TrainSessionAttributes>
  let size: CGFloat

  var body: some View {
    let state = context.state
    Group {
      if state.done {
        Image(systemName: "checkmark").font(.system(size: size * 0.8, weight: .bold))
      } else if let left = state.left {
        Text(clock(left))
      } else if state.runsOn == true, let ends = state.ends {
        Text(ends, style: .timer)
      } else if let ends = state.ends {
        let from = min(state.from ?? ends, ends)
        Text(timerInterval: from...ends, countsDown: true, showsHours: false)
      } else {
        Image(systemName: "hand.tap").font(.system(size: size * 0.7, weight: .semibold))
      }
    }
    .font(Typeface.mono(size, .semibold))
    .foregroundStyle(Palette.text)
    .multilineTextAlignment(.trailing)
    .lineLimit(1)
    .minimumScaleFactor(0.6)
  }

  private func clock(_ seconds: Int) -> String {
    String(format: "%d:%02d", seconds / 60, seconds % 60)
  }
}

// MARK: - Standing

// The coach's record at a glance: standing level and bar, week streak, owed
// sessions, the next session. Read from TrainStanding; nothing else.
@available(iOS 17.0, *)
struct TrainStandingWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: TrainStanding.widgetKind, provider: StandingProvider()) { entry in
      StandingView(entry: entry)
        .containerBackground(Palette.bg, for: .widget)
    }
    .configurationDisplayName("Training standing")
    .description("Your standing, streak, owed sessions and next session.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
  }
}

struct StandingEntry: TimelineEntry {
  let date: Date
  let standing: TrainStanding?
}

@available(iOS 17.0, *)
struct StandingProvider: TimelineProvider {
  func placeholder(in context: Context) -> StandingEntry {
    StandingEntry(date: Date(), standing: Self.sample)
  }

  func getSnapshot(in context: Context, completion: @escaping (StandingEntry) -> Void) {
    completion(StandingEntry(date: Date(), standing: TrainStanding.load() ?? Self.sample))
  }

  // One entry now and one at each midnight until the next session's day has
  // passed, so "Today" and "Tomorrow" stay true and a past session drops.
  func getTimeline(in context: Context, completion: @escaping (Timeline<StandingEntry>) -> Void) {
    let standing = TrainStanding.load()
    let calendar = Calendar.current
    let now = Date()
    var entries = [StandingEntry(date: now, standing: standing)]
    var day = calendar.startOfDay(for: now)
    for _ in 0..<3 {
      day = calendar.date(byAdding: .day, value: 1, to: day)!
      entries.append(StandingEntry(date: day, standing: standing))
    }
    completion(Timeline(entries: entries, policy: .after(day)))
  }

  static let sample = TrainStanding(
    version: TrainStanding.supportedVersion, level: "Steady", progress: 0.6, toNext: "120 to Consistent",
    streak: 3, owed: 1,
    next: .init(title: "Strength A", at: (Date().timeIntervalSince1970 + 86_400) * 1000, minutes: 35))
}

@available(iOS 17.0, *)
private struct StandingView: View {
  let entry: StandingEntry
  @Environment(\.widgetFamily) private var family

  var body: some View {
    if let standing = entry.standing {
      switch family {
      case .accessoryRectangular: rectangular(standing)
      case .systemMedium: medium(standing)
      default: small(standing)
      }
    } else {
      Text("Open Train in Penchant to see your standing.")
        .font(Typeface.text(13))
        .foregroundStyle(Palette.muted)
    }
  }

  private func next(_ standing: TrainStanding) -> TrainStanding.Next? {
    guard let next = standing.next,
      Calendar.current.startOfDay(for: next.date) >= Calendar.current.startOfDay(for: entry.date)
    else { return nil }
    return next
  }

  private func dayWords(_ date: Date) -> String {
    let calendar = Calendar.current
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: entry.date), to: calendar.startOfDay(for: date)
    ).day ?? 0
    switch days {
    case 0: return "Today"
    case 1: return "Tomorrow"
    default: return date.formatted(.dateTime.weekday(.abbreviated).day())
    }
  }

  private func figures(_ standing: TrainStanding) -> some View {
    HStack(spacing: 14) {
      figure("\(standing.streak)", "week streak")
      figure("\(standing.owed)", "owed")
    }
  }

  private func figure(_ value: String, _ word: String) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(value).font(Typeface.mono(17, .semibold)).foregroundStyle(Palette.text)
      Text(word).font(Typeface.text(11)).foregroundStyle(Palette.muted).lineLimit(1)
    }
  }

  private func header(_ standing: TrainStanding) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Standing").font(Typeface.text(12, .semibold)).foregroundStyle(Palette.muted)
      Text(standing.level)
        .font(Typeface.display(20, .heavy))
        .foregroundStyle(Palette.text)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
      StandingBar(progress: standing.progress)
      Text(standing.toNext).font(Typeface.text(11)).foregroundStyle(Palette.muted).lineLimit(1)
    }
  }

  private func small(_ standing: TrainStanding) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      header(standing)
      Spacer(minLength: 0)
      figures(standing)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func medium(_ standing: TrainStanding) -> some View {
    HStack(alignment: .top, spacing: 18) {
      VStack(alignment: .leading, spacing: 10) {
        header(standing)
        Spacer(minLength: 0)
        figures(standing)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: 4) {
        Text("Next session").font(Typeface.text(12, .semibold)).foregroundStyle(Palette.muted)
        if let next = next(standing) {
          Text(dayWords(next.date)).font(Typeface.text(13)).foregroundStyle(Palette.muted)
          Text(next.title)
            .font(Typeface.display(17, .heavy))
            .foregroundStyle(Palette.text)
            .lineLimit(2)
          Text("\(next.minutes) min").font(Typeface.mono(13)).foregroundStyle(Palette.muted)
        } else {
          Text("None planned").font(Typeface.text(13)).foregroundStyle(Palette.muted)
        }
        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func rectangular(_ standing: TrainStanding) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(standing.level).font(.headline).lineLimit(1)
      Gauge(value: min(max(standing.progress, 0), 1)) { EmptyView() }
        .gaugeStyle(.accessoryLinearCapacity)
      if let next = next(standing) {
        Text("\(dayWords(next.date)): \(next.title)").font(.caption).lineLimit(1)
      } else {
        Text("\(standing.streak) wk streak · \(standing.owed) owed").font(.caption).lineLimit(1)
      }
    }
    .widgetAccentable()
  }
}

private struct StandingBar: View {
  let progress: Double

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(Palette.line)
        Capsule().fill(Palette.text)
          .frame(width: geometry.size.width * min(max(progress, 0), 1))
      }
    }
    .frame(height: 6)
  }
}
