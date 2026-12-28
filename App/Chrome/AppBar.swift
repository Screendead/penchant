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

/// Where the coach's field stands; nil while it is not on screen.
struct OfferSpot: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// The offer to undo over the coach's field, its foot on the field's own. One with more to say runs up over the page, whose
/// height never changes: a bar that grew would shrink the dial on every log. Drawn over the whole shell, since a touch above
/// the row's own frame would go to the page under it.
struct FieldOffer: View {
    let spot: Anchor<CGRect>?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        GeometryReader { shell in
            if let spot {
                let field = shell[spot]
                ZStack(alignment: .bottom) {
                    if let offer = journal.offer {
                        UndoBar(offer: offer, navigator, journal)
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            .transition(look.transition(.move(edge: .bottom).combined(with: .opacity)))
                            .id(offer.id)
                    }
                }
                .frame(width: field.width, height: max(field.maxY, 0), alignment: .bottom)
                .offset(x: field.minX)
                .changes(on: journal.offer, Curves.enter, milliseconds: Durations.bannerDrop)
            }
        }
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
            // What was just logged lies over the field (`FieldOffer`).
            CoachField()
                .opacity(journal.offer == nil ? 1 : 0)
                .allowsHitTesting(journal.offer == nil)
                .accessibilityHidden(journal.offer != nil)
                .changes(on: journal.offer, Curves.enter, milliseconds: Durations.bannerDrop)
                .anchorPreference(key: OfferSpot.self, value: .bounds) { $0 }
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
            .buttonStyle(SkinPress(.linkRow))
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
        .buttonStyle(SkinPress(.glyph))
        .accessibilityLabel(says)
        .accessibilityIdentifier(id)
    }
}

extension UndoBar {
    /// What just changed: its words with Undo, and under them, where an entry was logged, what went with it, the way to change
    /// or add that, and "What was going on?".
    init(offer: UndoOffer, _ navigator: Navigator, _ journal: JournalModel) {
        let asks: [(title: String, action: () -> Void)] = offer.steps.map { step in
            switch step {
            case .wentOn(let id): (WhatWasGoingOn.title, { navigator.askAbout(id, journal) })
            case .changeFood(let id): ("Change", { navigator.step(.entryFoodChange(id: id), journal) })
            case .addFood(let id): ("Add food", { navigator.step(.entryFood(id: id), journal) })
            case .countsAs(let food, let meal): ("What does it count as?", { navigator.step(.foodCounts(food: food, mealID: meal), journal) })
            case .changeMeal(let id): ("Change", { navigator.step(.mealEdit(id: id), journal) })
            }
        }
        self.init(
            offer.words, detail: offer.coachHas.map { "Your coach has one at \(journal.timeWords($0))." } ?? offer.detail,
            undoTitle: offer.coachHas == nil ? "Undo" : "Same one", asks: asks,
            since: journal.offerSince, undo: offer.undoable ? { Task { await journal.takeBack() } } : nil)
    }
}

/// The bar: Today, History, and Training and Food for people who chose them, shared evenly across the window. Each is
/// its icon over its name, or the theme's own writing of it, and the one shown stands in what the theme lights it with.
struct AppBar: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @Environment(\.look) private var look
    @Namespace private var pill

    /// How many things wait on the person, seen from any place.
    private var waiting: Int { journal.answerable(journal.walkThrough, account).count + journal.waitingItems.count }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(places.enumerated()), id: \.element) { index, place in
                let on = navigator.place == place
                Button { open(place) } label: {
                    PlaceFace(place: place, index: index, on: on, waiting: place == .today ? waiting : 0, pill: pill)
                }
                .buttonStyle(SkinPress(on ? .placeOn : .place))
                .environment(\.skinSeed, index)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(place.name)
                .accessibilityValue(place == .today && waiting > 0 ? "\(waiting) waiting" : "")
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
    let waiting: Int
    let pill: Namespace.ID
    @Environment(\.look) private var look

    var body: some View {
        Group {
            if let words = look.skin.placeWords(place.name, index: index, on: on) {
                HStack(spacing: Space.xxs) {
                    Text(words).type(Self.name, on ? .onAccent : .text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, Space.xs)
                        .frame(minHeight: Space.xl)
                        .background { if on { look.palette.accent.color.matchedGeometryEffect(id: "place", in: pill) } }
                    badge
                }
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
                        .overlay(alignment: .topTrailing) { badge.offset(x: 2, y: -4) }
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

    @ViewBuilder private var badge: some View {
        if waiting > 0 {
            Text("\(waiting)").font(look.font(TypeScale.monoS)).foregroundStyle(look.palette.bg.color)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(look.palette.text.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
                .dynamicTypeSize(...DynamicTypeSize.large)
        }
    }
}

struct LineRule: View {
    @Environment(\.look) private var look
    var body: some View { look.palette.line.color.frame(height: 1) }
}
