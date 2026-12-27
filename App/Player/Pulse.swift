import Engine
import Kit
import Store
import SwiftUI

/// The heart rate as the player draws it at one moment.
struct Pulse {
    let run: SessionRun
    let now: Date
    /// Why there is no rate, where the link knows; nil when only the readings can say.
    let link: String?
    /// The Watch records, so a rate is to be expected.
    var watched = false

    var bpm: Int? { run.heart.reading(at: now) }
    var zone: Int? { bpm.flatMap { b in run.hrMax.map { heartZone(b, of: $0) } } }
    var range: BoundRange? { run.watch.bounds?.hr }

    /// -1 under the step's range, 1 over it, 0 inside it; nil with nothing to judge.
    var side: Int? {
        guard let bpm = bpm.map(Double.init), let range, range.low != nil || range.high != nil else { return nil }
        return range.high.map { bpm > $0 } == true ? 1 : range.low.map { bpm < $0 } == true ? -1 : 0
    }

    var sideWords: String? { side.map { $0 == 0 ? "In range" : $0 > 0 ? "Above your range" : "Below your range" } }

    /// "Range 114–133", "Up to 130", "At least 120".
    var rangeWords: String? {
        guard let range else { return nil }
        return switch (range.low.map { Int($0.rounded()) }, range.high.map { Int($0.rounded()) }) {
        case (let l?, let h?): "Range \(l)–\(h)"
        case (nil, let h?): "Up to \(h)"
        case (let l?, nil): "At least \(l)"
        case (nil, nil): nil
        }
    }

    /// Why there is no rate to show.
    var quiet: String? {
        guard bpm == nil else { return nil }
        if let link { return link }
        guard watched || run.heart.takenAt != nil else { return nil }
        guard let last = run.heart.takenAt else { return "Waiting for your Watch" }
        return "No reading for \(playerClock(now.timeIntervalSince(last)))"
    }
}

extension SessionRun {
    /// What the session was doing from each moment on, the step under way carrying its range.
    func heartSpans(to now: Date, band: Bool = true) -> [HeartSpan] {
        let phases = Dictionary(steps.filter { $0.kind != .rest }.map { ($0.specStep, $0.phase) }) { a, _ in a }
        let end = max(now.timeIntervalSince(startedAt), 1)
        return marks.enumerated().map { i, m in
            let last = i + 1 == marks.count, range = last && band ? watch.bounds?.hr : nil
            return HeartSpan(
                from: Double(m.atSec), to: last ? end : Double(marks[i + 1].atSec), phase: m.rest ? .rest : phases[m.step] ?? .work,
                low: range?.low, high: range?.high)
        }
    }
}

/// The live rate at every step: the rate, its zone and the session so far. With no rate it says why in words.
struct PulseBar: View {
    let pulse: Pulse
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: Space.s) {
            if let bpm = pulse.bpm {
                AppIcon(.heart, on: true, size: 18).foregroundStyle((pulse.zone.map(look.hue(zone:)) ?? look.train.flare).ink.color)
                HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                    Text("\(bpm)").type(TrainType.numeralM).monospacedDigit()
                    Text("bpm").type(TypeScale.bodyS, .muted)
                }
                if let zone = pulse.zone { HueTag(words: "Zone \(zone)", hue: look.hue(zone: zone)) }
                Spacer(minLength: 0)
            } else {
                Text(pulse.quiet ?? "").type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let most = pulse.run.hrMax, pulse.run.heart.line.count > 1 {
                HeartChart(
                    line: pulse.run.heart.line, most: most, spans: pulse.run.heartSpans(to: pulse.now, band: false),
                    end: pulse.now.timeIntervalSince(pulse.run.startedAt), ghost: LastTimeRun.shared.line(pulse.run, to: pulse.now)
                )
                .frame(width: 104, height: 30)
            }
        }
        .padding(.horizontal, Space.m).padding(.vertical, Space.xxs)
        .frame(minHeight: Sizes.hitTarget)
        .card(.tile)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            pulse.bpm.map { b in
                (["Heart rate \(b)", pulse.zone.map { "zone \($0)" }, pulse.sideWords] as [String?]).compactMap(\.self).joined(separator: ", ")
            } ?? "Heart rate. \(pulse.quiet ?? "")")
    }
}

/// A cardio step's heart rate opened out: the rate, the range asked with the side it is on in words, and the session so far.
struct PulseCard: View {
    let pulse: Pulse
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let bpm = pulse.bpm {
                AdaptiveRow(spacing: Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                        Text("\(bpm)").type(TrainType.numeralL, hue: (pulse.zone.map(look.hue(zone:)) ?? look.train.flare).ink.color).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("bpm").type(TypeScale.bodyL, .muted)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: Space.xxs) {
                        if let words = pulse.sideWords { HueTag(words: words, hue: pulse.side == 0 ? look.train.leaf : look.train.sun) }
                        if let zone = pulse.zone { HueTag(words: "Zone \(zone)", hue: look.hue(zone: zone)) }
                    }
                }
            } else {
                Text(pulse.quiet ?? "").type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true)
            }
            if let words = pulse.rangeWords { Text("\(words) bpm").type(TypeScale.label, .muted) }
            if let most = pulse.run.hrMax, pulse.run.heart.line.count > 1 {
                HeartChart(
                    line: pulse.run.heart.line, most: most, spans: pulse.run.heartSpans(to: pulse.now),
                    stop: pulse.run.watch.stopBpm.map(Double.init), end: pulse.now.timeIntervalSince(pulse.run.startedAt),
                    ghost: LastTimeRun.shared.line(pulse.run, to: pulse.now)
                )
                .frame(height: 64)
            }
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.tile)
        .accessibilityElement(children: .combine)
    }
}
