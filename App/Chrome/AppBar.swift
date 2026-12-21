import Kit
import SwiftUI
import UIKit

/// What sits under every place and pushed page: the Undo bar, the coach row on a place's root, and the bar. The
/// keyboard takes the row's and the bar's room while it is up.
struct BottomChrome: View {
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var typing = false

    var body: some View {
        VStack(spacing: 0) {
            UndoSlot(gap: Space.xs)
            if !typing {
                VStack(spacing: 0) {
                    if navigator.path.isEmpty { CoachRow().transition(look.transition(.move(edge: .bottom).combined(with: .opacity))) }
                    AppBar()
                }
                .background(look.palette.bg.color.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { LineRule() }
                .skinned(.bar)
            }
        }
        .changes(on: navigator.path.isEmpty)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}

/// "Ask or tell your coach" above the bar, with the microphone in it and the Log button beside it. It is a way
/// into the conversation, not a field: a tap opens the conversation with the keyboard up, the microphone opens it
/// listening.
struct CoachRow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @Environment(\.dictation) private var dictation
    @Environment(\.look) private var look

    static let prompt = "Ask or tell your coach"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.input))
        HStack(spacing: Space.s) {
            HStack(spacing: 0) {
                Button { navigator.openCoach(.typing) } label: {
                    HStack(spacing: Space.xs) {
                        if conversation.unseenReply {
                            Circle().fill(look.palette.accent.color).frame(width: Space.xs, height: Space.xs)
                        }
                        Text(Self.prompt).type(TypeScale.bodyL, .muted).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: Sizes.pillHeight, alignment: .leading)
                    .padding(.leading, Space.l)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.prompt)
                .accessibilityValue(conversation.unseenReply ? "New reply" : "")
                .accessibilityIdentifier("coach.open")
                if dictation.available(for: .current) {
                    Button { navigator.openCoach(.listening) } label: {
                        AppIcon(.mic, size: Sizes.tabIcon - Space.xxs)
                            .foregroundStyle(look.palette.text.color)
                            .frame(width: Sizes.pillHeight, height: Sizes.pillHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Say it")
                    .accessibilityIdentifier("coach.say")
                } else {
                    Color.clear.frame(width: Space.l, height: 1)
                }
            }
            .background(look.palette.surface.color, in: shape)
            .overlay(shape.strokeBorder(look.palette.outline.color, lineWidth: 1.5))
            LogButton { navigator.start(.log(day: journal.day)) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.s)
        .padding(.bottom, Space.xxs)
    }
}

/// The bar: Today, History, and Training and Food for people who chose them, as icons shared evenly across the
/// window.
struct AppBar: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    static let mark = CGSize(width: Space.l, height: 2)

    var body: some View {
        HStack(spacing: 0) {
            place(.today, .today) { app.home() }
            place(.history, .history) { navigator.show(.history) }
            if journal.chosen.contains(.training) { place(.training, .training) { navigator.show(.training) } }
            if journal.chosen.contains(.food) { place(.food, .food) { navigator.show(.food) } }
        }
        .frame(height: Sizes.tabBar)
        .padding(.horizontal, Space.xs)
    }

    private func place(_ place: Place, _ glyph: AppGlyph, action: @escaping () -> Void) -> some View {
        let here = navigator.place == place
        return Button(action: action) {
            AppIcon(glyph, on: here)
                .foregroundStyle(here ? look.palette.text.color : look.palette.muted.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) {
                    if here {
                        RoundedRectangle(cornerRadius: look.corner(Self.mark.height / 2))
                            .fill(look.palette.text.color)
                            .frame(width: Self.mark.width, height: Self.mark.height)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place.name)
        .accessibilityAddTraits(here ? .isSelected : [])
        .accessibilityIdentifier("bar.\(place.rawValue)")
        .accessibilityShowsLargeContentViewer {
            AppIcon(glyph, on: here, size: Sizes.hitTarget)
            Text(place.name)
        }
    }
}

struct LineRule: View {
    @Environment(\.look) private var look
    var body: some View { look.palette.line.color.frame(height: 1) }
}
