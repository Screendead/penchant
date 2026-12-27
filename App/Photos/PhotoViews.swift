import Engine
import Kit
import Store
import SwiftUI

/// A kept photo filling the frame it is given, or what stands in its place.
struct KeptPhoto: View {
    let doc: String
    /// The longest it is drawn, in points.
    let edge: CGFloat
    /// The whole photo, rather than filled to the frame.
    var whole = false
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @Environment(\.displayScale) private var scale
    /// Decoded once and held while the tile lives, whatever the shelf lets go.
    @State private var drawn: (doc: String, image: CGImage)?

    var body: some View {
        let state = journal.photos.states[doc]
        ZStack {
            if let drawn, drawn.doc == doc, state != .gone {
                let picture = Image(decorative: drawn.image, scale: scale).resizable()
                if whole {
                    picture.aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile), style: .continuous))
                } else {
                    Color.clear.overlay { picture.aspectRatio(contentMode: .fill) }.clipped()
                }
            } else if let words = state.flatMap(Self.words) {
                Text(words).type(TypeScale.bodyS, .muted).multilineTextAlignment(.center).padding(Space.xs)
                    .minimumScaleFactor(0.6)
            } else if whole {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: Wanted(doc: doc, read: drawn?.doc != doc && state?.bytes != nil)) {
            guard drawn?.doc != doc, let bytes = await journal.photos.read(doc).bytes else { return }
            let doc = doc, edge = edge * scale
            guard let image = await Task.detached(operation: { Picture.sized(bytes, edge: edge) }).value else { return }
            drawn = (doc, image)
        }
    }

    private struct Wanted: Hashable {
        let doc: String
        let read: Bool
    }

    static func words(_ state: PhotoState) -> String? {
        switch state {
        case .jpeg: nil
        case .gone: "Photo deleted"
        case .locked: "Can't be opened"
        case .unreached: "Didn't load"
        }
    }
}

/// A photo as a square that opens it.
struct PhotoTile: View {
    let doc: String
    /// The photos it opens among.
    let among: [String]
    var side: CGFloat?
    var chosen = false
    var says = "Photo"
    /// Instead of opening it.
    var tap: (() -> Void)?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile), style: .continuous)
        let state = journal.photos.states[doc]
        Button {
            if let tap { return tap() }
            if state == .unreached { Task { await journal.photos.read(doc) } } else { navigator.start(.photo(doc: doc, among: among)) }
        } label: {
            KeptPhoto(doc: doc, edge: side ?? 160)
                .frame(width: side, height: side)
                .aspectRatio(1, contentMode: .fit)
                .background(look.palette.surface.color, in: shape)
                .clipShape(shape)
                .overlay(shape.strokeBorder(chosen ? look.palette.accent.color : look.palette.line.color, lineWidth: chosen ? 3 : 1))
                .contentShape(shape)
        }
        .buttonStyle(SkinPress(.card))
        // Not disabled, which would fade its words.
        .allowsHitTesting(state != .gone || tap != nil)
        .accessibilityLabel(state.flatMap(KeptPhoto.words) ?? says)
        .accessibilityHint(state == .unreached ? "Tries again" : "")
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityRemoveTraits(state == .gone && tap == nil ? .isButton : [])
    }
}

/// The photos of one message, at the trailing edge: one large, several three to a row.
struct MessagePhotos: View {
    let docs: [String]
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let side: CGFloat = docs.count == 1 ? 160 : size.isAccessibilitySize ? 128 : 96
        let across = docs.count == 1 ? 1 : size.isAccessibilitySize ? 2 : docs.count == 2 || docs.count == 4 ? 2 : 3
        VStack(alignment: .trailing, spacing: Space.xs) {
            ForEach(Array(stride(from: 0, to: docs.count, by: across)), id: \.self) { i in
                HStack(spacing: Space.xs) {
                    ForEach(Array(docs[i..<min(i + across, docs.count)].enumerated()), id: \.element) { n, doc in
                        PhotoTile(doc: doc, among: docs, side: side, says: docs.count == 1 ? "Your photo" : "Your photo \(i + n + 1) of \(docs.count)")
                    }
                }
            }
        }
    }
}

extension JournalModel {
    /// "Today", "Tue 1 Dec", with the year when it is another one.
    func photoDay(_ at: Date) -> String {
        let day = days.day(containing: at)
        return day.year == today.year ? dayWords(day) : at.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }

    /// The album, newest first.
    var photosSent: [CoachState.AlbumPhoto] { coachState.album.reversed() }
    /// The photos of the person's body, oldest first.
    var bodyPhotos: [CoachState.AlbumPhoto] { coachState.album.filter { $0.kind == .body }.sorted { $0.atMs < $1.atMs } }

    /// "5 weeks apart".
    func apart(_ a: Date, _ b: Date) -> String {
        let n = abs(days.day(containing: a).days(to: days.day(containing: b)))
        if n == 0 { return "The same day" }
        return n < 14 ? "\(n) \(n == 1 ? "day" : "days") apart" : "\(n / 7) weeks apart"
    }
}
