import SwiftUI

/// How a done action turned out, for the status tag a skin may set before it.
public enum TranscriptStatus: String, Sendable, Hashable, CaseIterable { case ok, warn, fail }

/// What a skin adds to the thread beyond `TranscriptStyle`: the working line's spinner and the tags before a done
/// action. A skin that does not conform adds neither.
@MainActor public protocol TranscriptMarks {
    /// Frames the working line's spinner steps through, one every `spinnerMs` (calmer under Dim Flashing Lights);
    /// empty draws none.
    func spinner(look: Look) -> (frames: [String], ms: Int)
    /// The tag set before a line that reports `status`, and its colour; nil sets none.
    func statusTag(_ status: TranscriptStatus, look: Look) -> (text: String, color: Color)?
}

/// One line of the coach's thread, set as the theme's skin sets that role: Paper's bubble and plain lines,
/// Terminal's prompt lines, Neon's outline and glass. A style with `typedMs` types the line in the first time these
/// words are shown in this process, between 240 ms and 1 s; Reduce Motion and fixed-time renders show it at once.
/// A working line steps the skin's spinner before it; a line with a `status` carries the skin's tag.
public struct TranscriptLine: View {
    let words: String
    let role: TranscriptRole
    let status: TranscriptStatus?
    let time: String?
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed
    @State private var typedFrom: Date?

    /// `time` stands before the line where the thread is a session.
    public init(_ words: String, role: TranscriptRole, status: TranscriptStatus? = nil, time: String? = nil) {
        self.words = words
        self.role = role
        self.status = status
        self.time = time
    }

    public var body: some View {
        let style = look.skin.transcript(role)
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.card))
        let text = typed(style)
        Group {
            switch style.shape {
            case .line:
                text
            case .bubble:
                text.padding(.horizontal, Space.l).padding(.vertical, Space.s).background(look.palette.surface2.color, in: shape)
            case .outline:
                text.padding(.horizontal, Space.l).padding(.vertical, Space.s)
                    .background(look.palette.surface.color, in: shape)
                    .overlay { edge ?? AnyView(shape.strokeBorder(look.palette.accent.color, lineWidth: 1)) }
            case .glass:
                text.padding(.horizontal, Space.l).padding(.vertical, Space.s)
                    .background(look.palette.surface.color, in: shape)
                    .overlay { edge ?? AnyView(shape.strokeBorder(look.palette.line.color, lineWidth: 1)) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenStatus.map { "\($0), \(words)" } ?? words)
        .onAppear {
            guard style.typedMs > 0, fixed == nil, !look.reduceMotion, TypedWords.first(words) else { return }
            typedFrom = Date()
        }
    }

    @ViewBuilder private func typed(_ style: TranscriptStyle) -> some View {
        if let typedFrom {
            let total = min(1, max(0.24, Double(words.count * style.typedMs) / 1000))
            TimelineView(.animation(minimumInterval: 1 / 30, paused: Date().timeIntervalSince(typedFrom) > total)) { context in
                let shown = min(1, context.date.timeIntervalSince(typedFrom) / total)
                // The full line stays laid out underneath, so the bubble never grows while it types.
                line(style, count: words.count).hidden()
                    .overlay(alignment: .topLeading) { line(style, count: Int(Double(words.count) * shown)) }
            }
        } else {
            line(style, count: words.count)
        }
    }

    private var edge: AnyView? { look.skin.transcriptEdge(role, look: look) }

    private var marks: (any TranscriptMarks)? { look.skin as? any TranscriptMarks }

    private var spokenStatus: String? {
        guard let status, marks?.statusTag(status, look: look) != nil else { return nil }
        return switch status {
        case .ok: String(localized: "Done")
        case .warn: String(localized: "Warning")
        case .fail: String(localized: "Failed")
        }
    }

    @ViewBuilder private func line(_ style: TranscriptStyle, count: Int) -> some View {
        let spinner = role == .working ? marks?.spinner(look: look) : nil
        if let spinner, !spinner.frames.isEmpty {
            let step = Double(max(spinner.ms, 16)) / 1000
            if let fixed {
                said(style, count: count, lead: spinner.frames[Self.frame(fixed, step: step, count: spinner.frames.count)])
            } else if look.reduceMotion {
                said(style, count: count, lead: spinner.frames[0])
            } else {
                TimelineView(.periodic(from: .distantPast, by: step)) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    said(style, count: count, lead: spinner.frames[Self.frame(t, step: step, count: spinner.frames.count)])
                }
            }
        } else {
            said(style, count: count, lead: nil)
        }
    }

    static func frame(_ t: TimeInterval, step: Double, count: Int) -> Int {
        Int((t / step).rounded(.down)) % count
    }

    private func said(_ style: TranscriptStyle, count: Int, lead: String?) -> some View {
        let tag = status.flatMap { marks?.statusTag($0, look: look) }
        let prompt = Text(verbatim: style.prefix).foregroundStyle(look.palette.accent.color)
        let spin = Text(verbatim: lead.map { $0 + " " } ?? "").foregroundStyle(look.palette.accent.color)
        let mark = Text(verbatim: tag.map { $0.text + " " } ?? "").foregroundStyle(tag?.color ?? .clear)
        let session = look.skin.session
        let said = Text(verbatim: String(words.prefix(count)))
            .foregroundStyle(session && role == .person ? TermAnsi.brightWhite.color : look.color(style.ink))
        let stamp = Text(verbatim: session ? time.map { $0 + " " } ?? "" : "").foregroundStyle(look.palette.muted.color)
        return Text("\(stamp)\(prompt)\(spin)\(mark)\(said)").type(style.type, style.ink)
    }
}

/// Who a reply is from and when, where the thread is a session; nothing elsewhere.
public struct TranscriptHeader: View {
    let who: String
    let time: String
    @Environment(\.look) private var look

    public init(who: String, time: String) {
        self.who = who
        self.time = time
    }

    public var body: some View {
        if look.skin.session {
            Text("\(Text(verbatim: time + " ").foregroundStyle(look.palette.muted.color))\(Text(verbatim: who).foregroundStyle(TermAnsi.magenta.color))")
                .type(TypeScale.monoM)
                .accessibilityHidden(true)
        }
    }
}

/// A day's mark across a session: `-- Today ------`.
public struct TranscriptRule: View {
    let words: String
    @Environment(\.look) private var look

    public init(_ words: String) { self.words = words }

    public var body: some View {
        if look.skin.session {
            HStack(spacing: Space.xs) {
                look.palette.muted.color.opacity(0.5).frame(width: 14, height: 1)
                Text(words).type(TypeScale.monoM, .muted).fixedSize()
                look.palette.muted.color.opacity(0.5).frame(height: 1)
            }
        }
    }
}

extension EnvironmentValues {
    /// Set over the coach's thread, where a session writes its buttons as words in brackets.
    @Entry public var inTranscript = false
}

/// `[undo]`: a word that acts, in a session.
struct BracketWord: View {
    let title: String
    let ink: Color?
    @Environment(\.look) private var look
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Text(verbatim: "[\(title.lowercased())]").font(look.font(TypeScale.monoM.weighing(700)))
            .foregroundStyle(enabled ? ink ?? TermAnsi.cyan.color : look.palette.muted.color)
            .multilineTextAlignment(.leading)
            .frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
    }
}

struct TranscriptCard: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        if look.skin.session { content } else { content.padding(.horizontal, Space.l).padding(.vertical, Space.xs).card() }
    }
}

extension View {
    /// The card a reply's changes stand on; a session prints them as lines.
    public func transcriptCard() -> some View { modifier(TranscriptCard()) }
}

/// The mark before a done change: the session's tag, or `mark`.
public struct StatusMark<Mark: View>: View {
    let status: TranscriptStatus
    let mark: Mark
    @Environment(\.look) private var look

    public init(_ status: TranscriptStatus, @ViewBuilder mark: () -> Mark) {
        self.status = status
        self.mark = mark()
    }

    public var body: some View {
        if look.skin.session, let tag = (look.skin as? any TranscriptMarks)?.statusTag(status, look: look) {
            Text(verbatim: tag.text).font(look.font(TypeScale.monoM.weighing(700))).foregroundStyle(tag.color).fixedSize()
        } else {
            mark
        }
    }
}

/// Words already typed in once in this process, so a thread scrolled back or opened again shows them at once.
@MainActor enum TypedWords {
    private static var seen: Set<String> = []

    static func first(_ words: String) -> Bool { seen.insert(words).inserted }
}

/// The app is at work and cannot say how far along it is: Terminal's spinner, Neon's running tube, a turning arc.
public struct WaitMark: View {
    let side: CGFloat
    @Environment(\.look) private var look
    @Environment(\.ambientTime) private var fixed

    public init(side: CGFloat = 32) { self.side = side }

    public var body: some View {
        let spinner = (look.skin as? any TranscriptMarks)?.spinner(look: look)
        Group {
            if let fixed {
                mark(at: fixed, spinner)
            } else if look.reduceMotion {
                mark(at: 0, spinner)
            } else {
                TimelineView(.animation(minimumInterval: spinner.map { Double(max($0.ms, 16)) / 1000 } ?? 1 / 30)) { context in
                    mark(at: context.date.timeIntervalSinceReferenceDate, spinner)
                }
            }
        }
        .frame(width: side, height: side)
        .accessibilityLabel("Working")
    }

    @ViewBuilder private func mark(at t: TimeInterval, _ spinner: (frames: [String], ms: Int)?) -> some View {
        if let spinner, !spinner.frames.isEmpty {
            Text(verbatim: spinner.frames[TranscriptLine.frame(t, step: Double(max(spinner.ms, 16)) / 1000, count: spinner.frames.count)])
                .type(TypeScale.monoL, .accent)
        } else {
            Circle().trim(from: 0, to: 0.7)
                .stroke(look.palette.outline.color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .padding(2)
                .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 1.1) / 1.1 * 360))
        }
    }
}
