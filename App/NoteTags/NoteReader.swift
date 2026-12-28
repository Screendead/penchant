import Engine
import Kit
import SwiftUI

/// A note read while it is still being written: the tags it bears out, arriving one by one from the words they came
/// from, and the one question about it. One reading for one wording; leaving the page part-way drops what had not
/// arrived, and the next visit reads again.
@MainActor @Observable final class NoteReader {
    /// `closed`: nothing may be sent (no consent, offline, unverified), so tags are picked by hand and nothing is said.
    enum State { case idle, reading, read, failed, closed }

    private(set) var state = State.idle
    /// The words as last read.
    private(set) var note: String?
    private(set) var tags: [CheckedTag] = []
    private(set) var question: CheckedQuestion?
    /// Set once per reading, as its tags come back.
    private(set) var arrived: [CheckedTag] = []
    /// The tags on their chips: the rest are still in the words.
    private(set) var shown: Set<String> = []
    private(set) var lit: CheckedTag?
    private(set) var flying: CheckedTag?
    @ObservationIgnored private var task: Task<Void, Never>?

    static let patience: Duration = .seconds(10)
    static let litFor: Duration = .milliseconds(260)
    static let flight: Duration = .milliseconds(320)
    static let settles: Duration = .milliseconds(140)

    init() {}

    /// A reading already back, for renders.
    init(note: String, tags: [CheckedTag], question: CheckedQuestion? = nil, lit: CheckedTag? = nil) {
        state = .read
        self.note = note
        self.tags = tags
        self.question = question
        self.lit = lit
        shown = Set(tags.map(\.path)).subtracting(lit.map { [$0.path] } ?? [])
    }

    /// Whether the note is shown above the tags: while it is read, and once it gave some.
    var echoes: Bool { state == .reading || !tags.isEmpty }

    var line: String? {
        switch state {
        case .reading: "Reading\u{2026}"
        case .failed: "Couldn\u{2019}t read the note. Pick tags by hand."
        case .read: tags.isEmpty ? "Nothing recognised. Pick tags by hand." : nil
        case .idle, .closed: nil
        }
    }

    /// The tags an earlier reading gave, when `words` are to be read again.
    func unread(_ words: String) -> Set<String> { words == note ? [] : Set(tags.map(\.path)) }

    func read(_ target: NoteTarget, coach: CoachCenter, context: PhoneTierContext, still: Bool) {
        guard target.text != note else { return }
        stop()
        (tags, arrived, shown, question) = ([], [], [], nil)
        note = target.text
        guard NoteChecks.sendable(target.text) != nil else {
            state = .idle
            return
        }
        state = .reading
        task = Task { [weak self] in
            let found = await Self.inTime { await NoteReading.findings(target, coach: coach, context: context) }
            guard !Task.isCancelled, let self else { return }
            switch found {
            case .closed: self.state = .closed
            case .failed: self.state = .failed
            case .found(let tags, let question):
                self.question = question
                await self.land(tags, still: still)
            }
        }
    }

    /// Ends a reading. One cut short is forgotten, so the same words are read again on the next visit.
    func stop() {
        task?.cancel()
        task = nil
        if state == .reading || flying != nil || lit != nil {
            note = nil
            state = .idle
        }
        (lit, flying) = (nil, nil)
    }

    /// Each tag's words light up, then the tag flies to its chip, then a beat before the next.
    private func land(_ found: [CheckedTag], still: Bool) async {
        tags = found
        arrived = found
        state = .read
        if still {
            shown = Set(found.map(\.path))
            return
        }
        for tag in found {
            lit = tag
            try? await Task.sleep(for: Self.litFor)
            guard !Task.isCancelled else { return }
            flying = tag
            try? await Task.sleep(for: Self.flight)
            guard !Task.isCancelled else { return }
            shown.insert(tag.path)
            (lit, flying) = (nil, nil)
            try? await Task.sleep(for: Self.settles)
            guard !Task.isCancelled else { return }
        }
    }

    private static func inTime(_ work: @escaping @MainActor @Sendable () async -> NoteReading.Findings) async -> NoteReading.Findings {
        await withTaskGroup(of: NoteReading.Findings.self) { group in
            group.addTask { await work() }
            group.addTask {
                try? await Task.sleep(for: patience)
                return .failed
            }
            let first = await group.next() ?? .failed
            group.cancelAll()
            return first
        }
    }
}

/// Where the words lit and the chips stand on the page, for a tag to fly from one to the other.
@MainActor @Observable final class FlightPlaces {
    static let space = "note-tags"
    var words: CGRect?
    var chips: [String: CGRect] = [:]
}

/// A note as it is read: the words a tag came from marked, and a line of ink passing under the rest.
struct NoteEcho: View {
    let text: String
    let lit: String?
    let sweeping: Bool
    let places: FlightPlaces?
    @State private var swept = 0.0
    @Environment(\.look) private var look

    var body: some View {
        let (before, marked, after) = Self.split(text, lit)
        Text(
            "\(Text(before))\(Text(marked).foregroundStyle(look.palette.onAccent.color).customAttribute(LitWords()))\(Text(after))"
        )
        .type(TypeScale.bodyL, .muted)
        .textRenderer(NoteInk(swept: swept, mark: look.palette.accent.color, line: look.palette.text.color))
        .overlayPreferenceValue(Text.LayoutKey.self) { laid in
            GeometryReader { geo in
                let place = Self.place(laid, in: geo)
                Color.clear.onChange(of: place, initial: true) { _, place in places?.words = place }
            }
        }
        .onAppear {
            guard sweeping, !look.reduceMotion else { return }
            withAnimation(.linear(duration: max(1.2, 0.16 * Double(text.split(separator: " ").count)))) { swept = 1 }
        }
        .accessibilityLabel(text)
    }

    /// All of a short note; of a long one the words around the lit ones, so an answer typed under it stays in view.
    static func near(_ lit: String?, in text: String, most: Int = 110) -> String {
        guard text.count > most else { return text }
        let at = lit.flatMap { text.range(of: $0) } ?? text.startIndex..<text.startIndex
        let room = max(0, most - text[at].count) / 2
        var from = text.index(at.lowerBound, offsetBy: -room, limitedBy: text.startIndex) ?? text.startIndex
        var to = text.index(at.upperBound, offsetBy: room, limitedBy: text.endIndex) ?? text.endIndex
        if from > text.startIndex { from = text[from..<at.lowerBound].firstIndex(of: " ").map(text.index(after:)) ?? at.lowerBound }
        if to < text.endIndex { to = text[at.upperBound..<to].lastIndex(of: " ") ?? at.upperBound }
        return (from > text.startIndex ? "…" : "") + text[from..<to] + (to < text.endIndex ? "…" : "")
    }

    static func split(_ text: String, _ lit: String?) -> (String, String, String) {
        guard let lit, let at = text.range(of: lit) else { return (text, "", "") }
        return (String(text[..<at.lowerBound]), lit, String(text[at.upperBound...]))
    }

    private static func place(_ laid: Text.LayoutKey.Value, in geo: GeometryProxy) -> CGRect? {
        var out: CGRect?
        let home = geo.frame(in: .named(FlightPlaces.space)).origin
        for text in laid {
            let from = geo[text.origin]
            for run in text.layout.flatMap({ Array($0) }) where run[LitWords.self] != nil {
                let r = run.typographicBounds.rect.offsetBy(dx: from.x + home.x, dy: from.y + home.y)
                out = out?.union(r) ?? r
            }
        }
        return out
    }
}

private struct LitWords: TextAttribute {}

private struct NoteInk: TextRenderer, Animatable {
    /// How far the line has passed under the words, 0 to 1; still at either end.
    var swept: Double
    let mark: Color
    let line: Color

    var animatableData: Double {
        get { swept }
        set { swept = newValue }
    }

    private static let reach: CGFloat = 56

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        let whole = layout.reduce(0) { $0 + $1.typographicBounds.width }
        var gone: CGFloat = 0
        for row in layout {
            for run in row where run[LitWords.self] != nil {
                let r = run.typographicBounds.rect.insetBy(dx: -3, dy: -1)
                ctx.fill(Path(roundedRect: r, cornerRadius: 5), with: .color(mark))
            }
            for run in row { ctx.draw(run) }
            let bounds = row.typographicBounds.rect
            if swept > 0, swept < 1 {
                let head = (whole + Self.reach) * swept - gone
                let from = max(0, head - Self.reach)
                let to = min(bounds.width, head)
                if to > from {
                    ctx.fill(Path(CGRect(x: bounds.minX + from, y: bounds.maxY, width: to - from, height: 2)), with: .color(line))
                }
            }
            gone += bounds.width
        }
    }
}

/// A tag on its way from the words to its chip, on an arc lifted most half-way.
struct FlyingTag: View {
    let words: String
    let places: FlightPlaces
    let path: String
    @State private var t = 0.0

    var body: some View {
        if let from = places.words, let to = places.chips[path] {
            WordChip(words, selected: true) {}
                .modifier(Flight(t: t, from: from, to: to))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear { withAnimation(.easeOut(duration: 0.32)) { t = 1 } }
        }
    }
}

private struct Flight: ViewModifier, @MainActor Animatable {
    var t: Double
    let from: CGRect
    let to: CGRect

    var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(0.9 + 0.1 * t)
            .position(
                x: from.midX + (to.midX - from.midX) * t,
                y: from.midY + (to.midY - from.midY) * t - sin(.pi * t) * 24)
    }
}
