import Kit
import SwiftUI
import UIKit

/// What sits under every place and pushed page: the coach row on a place's root, and the bar. After a change the
/// offer to undo it stands where the coach's field was, so it covers nothing and nothing moves; a pushed page has no
/// field, so there it lies over the page (`PageOffer`). The keyboard takes the row's and the bar's room while it is up.
struct BottomChrome: View {
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var typing = false

    var body: some View {
        let root = navigator.path.isEmpty
        VStack(spacing: 0) {
            if !typing {
                VStack(spacing: 0) {
                    ReadTroubleLine()
                    RunningSessionBar().padding(.horizontal, Space.gutter).padding(.top, Space.s)
                    if root {
                        CoachRow().modifier(OfferHaptics())
                            .transition(look.transition(.move(edge: .bottom).combined(with: .opacity)))
                    }
                    AppBar()
                }
                .background(look.palette.bg.color.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { LineRule() }
                .skinned(.bar)
            }
        }
        .changes(on: root)
        .followsKeyboard($typing)
    }
}

/// The offer to undo where no coach field holds it: on a pushed page, and above the keyboard. It lies over the foot of
/// the page, whose height and ground would jump if it took a row. An overlay on the page, since a touch on something
/// hung outside the bar's own frame goes to the page under it.
struct PageOffer: View {
    @Environment(Navigator.self) private var navigator
    @State private var typing = false

    var body: some View {
        ZStack {
            if typing || !navigator.path.isEmpty { UndoSlot(gap: Space.xs) }
        }
        .followsKeyboard($typing)
    }
}

extension View {
    fileprivate func followsKeyboard(_ up: Binding<Bool>) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in up.wrappedValue = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in up.wrappedValue = false }
    }
}

/// What of the journal the server keeps refusing, in a few words, while it does.
private struct ReadTroubleLine: View {
    @Environment(JournalModel.self) private var journal

    var body: some View {
        ZStack {
            if let trouble = journal.readTrouble {
                Text(trouble).type(TypeScale.bodyS, .muted).multilineTextAlignment(.center)
                    .padding(.horizontal, Space.gutter).padding(.top, Space.xs)
                    .accessibilityIdentifier("read.trouble")
            }
        }
        .changes(on: journal.readTrouble)
    }
}

/// "Ask or tell your coach" above the bar, with the label reader's camera and the microphone in it and the Log button
/// beside it. It is a way into the conversation, not a field: a tap opens the conversation with the keyboard up, the
/// microphone opens it listening.
struct CoachRow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: Space.s) {
            ZStack {
                if let offer = journal.offer {
                    OfferField(offer: offer).id(offer.id).transition(look.transition(.move(edge: .bottom).combined(with: .opacity)))
                } else {
                    CoachField().transition(.opacity)
                }
            }
            .changes(on: journal.offer, Curves.enter, milliseconds: Durations.bannerDrop)
            // Now, whichever day is showing: a past day is filled in from its own +1 held, the time page or Earlier days.
            LogButton { navigator.start(.log(day: journal.today)) }
                .onGeometryChange(for: CGPoint.self, of: { CGPoint(x: $0.frame(in: .global).midX, y: $0.frame(in: .global).midY) }) {
                    journal.logButton = $0
                }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.s)
        .padding(.bottom, Space.xxs)
    }
}

private struct CoachField: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @Environment(\.dictation) private var dictation
    @Environment(\.look) private var look

    static let prompt = "Ask or tell your coach"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.input))
        HStack(spacing: 0) {
            Button { navigator.openCoach(.typing) } label: {
                HStack(spacing: Space.xs) {
                    if conversation.unseenReply {
                        look.dot.fill(look.palette.accent.color).frame(width: Space.xs, height: Space.xs)
                    }
                    if let said = conversation.unseenWords {
                        Text(said).type(TypeScale.body).lineLimit(1)
                    } else {
                        Text(Self.prompt).type(TypeScale.body, .muted).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Sizes.pillHeight, alignment: .leading)
                .padding(.leading, Space.l)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Self.prompt)
            .accessibilityValue(conversation.unseenReply ? conversation.unseenWords ?? "New reply" : "")
            .accessibilityIdentifier("coach.open")
            glyph(.camera, says: "Read a label", id: "coach.label") { navigator.start(.label(.log(day: journal.day))) }
            if dictation.available(for: .current) {
                glyph(.mic, says: "Say it", id: "coach.say") { navigator.openCoach(.listening) }
            }
        }
        .padding(.trailing, Space.xxs)
        .background(look.palette.surface.color, in: shape)
        .overlay(shape.strokeBorder(look.palette.outline.color, lineWidth: 1.5))
    }

    private func glyph(_ glyph: AppGlyph, says: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            AppIcon(glyph, size: Sizes.tabIcon - Space.xxs)
                .foregroundStyle(look.palette.text.color)
                .frame(width: Sizes.hitTarget, height: Sizes.pillHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(says)
        .accessibilityIdentifier(id)
    }
}

/// What just changed, in the coach field's place: its words with Undo, and under them, where an entry was logged,
/// "What was going on?".
private struct OfferField: View {
    let offer: UndoOffer
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(offer.words).type(TypeScale.bodyS)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, offer.entryID == nil ? 0 : Space.xs)
                if let id = offer.entryID {
                    button(WhatWasGoingOn.title, ink: .accent) { navigator.askAbout(id, journal) }.padding(.leading, -Space.xs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if offer.undoable { button("Undo") { Task { await journal.takeBack() } } }
        }
        .padding(.leading, Space.m)
        .padding(.trailing, Space.xs)
        .padding(.vertical, offer.entryID == nil ? Space.xxs : 0)
        .frame(minHeight: Sizes.pillHeight)
        .background(look.palette.surface2.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        .overlay(RoundedRectangle(cornerRadius: look.corner(Radius.tile)).strokeBorder(look.palette.line.color, lineWidth: 1))
        .skinned(.undoBar)
        .accessibilityElement(children: .contain)
    }

    private func button(_ title: String, ink: Ink = .text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).type(TypeScale.label, ink).fixedSize()
                .padding(.horizontal, Space.xs)
                .frame(minHeight: Sizes.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.quietButton))
    }
}

/// The bar: Today, History, and Training and Food for people who chose them, as icons shared evenly across the
/// window.
struct AppBar: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @Environment(\.look) private var look

    /// How many things wait on the person, seen from any place.
    private var waiting: Int { journal.answerable(journal.walkThrough, account).count + journal.waitingItems.count }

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
                .overlay(alignment: .topTrailing) {
                    if place == .today, waiting > 0 {
                        Text("\(waiting)").type(TypeScale.monoS, .onAccent)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(look.palette.accent.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
                            .offset(x: 12, y: -6)
                            .dynamicTypeSize(...DynamicTypeSize.large)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place.name)
        .accessibilityValue(place == .today && waiting > 0 ? "\(waiting) waiting" : "")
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
