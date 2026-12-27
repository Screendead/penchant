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
                .background(look.palette.surface.color.ignoresSafeArea(edges: .bottom))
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
            LogButton { navigator.start(.log(day: journal.day)) }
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
        .background(look.palette.bg.color, in: shape)
        .overlay { if !look.skin.drawsEdge(.field) { shape.strokeBorder(look.palette.outline.color, lineWidth: 1.5) } }
        .skinned(.field)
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

/// The bar: Today, History, and Training and Food for people who chose them, shared evenly across the window. Each is
/// its icon over its name, or the theme's own writing of it, and the one shown stands in what the theme lights it with.
struct AppBar: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(places.enumerated()), id: \.element) { index, place in
                let on = navigator.place == place
                Button { open(place) } label: {
                    PlaceFace(place: place, index: index, on: on, pill: pill)
                }
                .buttonStyle(SkinPress(on ? .placeOn : .place))
                .environment(\.skinSeed, index)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(place.name)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("bar.\(place.rawValue)")
                .accessibilityShowsLargeContentViewer {
                    AppIcon(place.glyph, on: on, size: Sizes.hitTarget)
                    Text(place.name)
                }
            }
        }
        .padding(.horizontal, Space.xxs + 2)
        .padding(.top, Space.xxs)
        .animation(look.change(milliseconds: Durations.placeSwitch), value: navigator.place)
    }

    private var places: [Place] {
        [.today, .history] + (journal.chosen.contains(.training) ? [.training] : []) + (journal.chosen.contains(.food) ? [.food] : [])
    }

    private func open(_ place: Place) {
        if place == .today { app.home() } else { navigator.show(place) }
    }
}

extension Place {
    fileprivate var glyph: AppGlyph {
        switch self {
        case .today: .today
        case .history: .history
        case .training: .training
        case .food: .food
        }
    }
}

private struct PlaceFace: View {
    let place: Place
    let index: Int
    let on: Bool
    let pill: Namespace.ID
    @Environment(\.look) private var look

    var body: some View {
        Group {
            if let words = look.skin.placeWords(place.name, index: index, on: on) {
                Text(words).type(Self.name, on ? .onAccent : .text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Space.xs)
                    .frame(minHeight: Space.xl)
                    .background { if on { look.palette.accent.color.matchedGeometryEffect(id: "place", in: pill) } }
                    .frame(maxWidth: .infinity)
                    .background(look.palette.accent.color.opacity(0.13))
            } else {
                VStack(spacing: 3) {
                    AppIcon(place.glyph, on: on, size: 22)
                        .frame(width: 52, height: Space.xxl)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: look.corner(Radius.pill)).fill(look.palette.surface2.color)
                                    .matchedGeometryEffect(id: "place", in: pill)
                            }
                        }
                    Text(place.name).type(Self.name, on ? .text : .muted).fontWeight(on ? .bold : nil).lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(look.color(on ? .text : .muted))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.vertical, Space.xxs + 2)
        .frame(maxWidth: .infinity, minHeight: Sizes.tabBar)
        .contentShape(Rectangle())
    }

    static let name = TypeScale.label.scaled(0.8)
}

struct LineRule: View {
    @Environment(\.look) private var look
    var body: some View { look.palette.line.color.frame(height: 1) }
}
