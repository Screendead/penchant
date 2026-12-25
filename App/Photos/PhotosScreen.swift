import Engine
import Kit
import Store
import SwiftUI

/// Every photo sent to the coach, newest first, a month at a time.
struct PhotosScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let photos = journal.photosSent
        Page(navigator.path.count > 1 ? "About you" : navigator.place.name, back: { navigator.back() }) {
            Text("Photos").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if photos.isEmpty {
                Text("None sent yet").type(TypeScale.bodyL, .muted).padding(.top, Space.m)
                Pill("Open Coach", filled: false) { navigator.openCoach() }.padding(.top, Space.m)
            }
            LazyVStack(alignment: .leading, spacing: Space.xl) {
                ForEach(months(photos), id: \.name) { month in
                    VStack(alignment: .leading, spacing: Space.xs) {
                        GroupLabel(month.name)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: size.isAccessibilitySize ? 2 : 3), spacing: Space.xs) {
                            ForEach(month.photos, id: \.doc) { p in
                                PhotoTile(doc: p.doc, among: photos.map(\.doc), says: [journal.photoDay(p.at), p.note].compactMap(\.self).joined(separator: ", "))
                            }
                        }
                    }
                }
            }
            .padding(.top, RowGroup<EmptyView>.gap)
        }
    }

    private func months(_ photos: [CoachState.AlbumPhoto]) -> [(name: String, photos: [CoachState.AlbumPhoto])] {
        var out: [(name: String, photos: [CoachState.AlbumPhoto])] = []
        var style = Date.FormatStyle.dateTime.month(.wide).year().locale(journal.locale)
        style.timeZone = journal.timeZone
        for p in photos {
            let name = p.at.formatted(style)
            if out.last?.name == name { out[out.count - 1].photos.append(p) } else { out.append((name, [p])) }
        }
        return out
    }
}

/// The photos of the person's body, two side by side; a tap below changes the side whose day is lit.
struct BodyPhotosScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var size
    /// The photo on each side; nil for the first and the latest.
    @State private var chosen: [String?] = [nil, nil]
    @State private var side = 1

    var body: some View {
        let photos = journal.bodyPhotos
        Page("Progress", back: { navigator.back() }) {
            Text("You, over time").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let first = photos.first, let last = photos.last {
                let pair = [photos.first { $0.doc == chosen[0] } ?? first, photos.first { $0.doc == chosen[1] } ?? last]
                if photos.count == 1 {
                    pane(first, 0, among: photos, chooses: false).padding(.top, Space.l)
                } else {
                    HStack(alignment: .top, spacing: Space.xs) {
                        ForEach([0, 1], id: \.self) { i in pane(pair[i], i, among: photos, chooses: photos.count > 2) }
                    }
                    .padding(.top, Space.l)
                    Text(journal.apart(pair[0].at, pair[1].at)).type(TypeScale.bodyL, .muted)
                        .frame(maxWidth: .infinity).padding(.top, Space.s)
                    if photos.count > 2 {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: size.isAccessibilitySize ? 3 : 4), spacing: Space.s) {
                            ForEach(photos, id: \.doc) { p in
                                PhotoTile(doc: p.doc, among: [], chosen: p.doc == pair[side].doc, says: "Photo from \(journal.photoDay(p.at))") {
                                    withAnimation(look.change()) { chosen[side] = p.doc }
                                }
                            }
                        }
                        .padding(.top, Space.xl)
                    }
                }
            } else {
                Text("None yet").type(TypeScale.bodyL, .muted).padding(.top, Space.m)
                Pill("Open Coach", filled: false) { navigator.openCoach() }.padding(.top, Space.m)
            }
        }
    }

    private func pane(_ photo: CoachState.AlbumPhoto, _ i: Int, among: [CoachState.AlbumPhoto], chooses: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.tile), style: .continuous)
        let day = journal.photoDay(photo.at)
        return VStack(spacing: Space.xs) {
            Button { navigator.start(.photo(doc: photo.doc, among: among.map(\.doc))) } label: {
                KeptPhoto(doc: photo.doc, edge: among.count == 1 ? 420 : 280)
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .background(look.palette.surface.color, in: shape)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(look.palette.line.color, lineWidth: 1))
                    .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Photo from \(day)")
            if !chooses {
                Text(day).type(TypeScale.label)
            } else {
                Button { withAnimation(look.change()) { side = i } } label: {
                    Text(day).type(TypeScale.label, side == i ? .onAccent : .text)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Space.m).padding(.vertical, Space.xs)
                        .frame(minHeight: Sizes.hitTarget)
                        .background(side == i ? look.palette.accent.color : .clear, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Changes the photo on the \(i == 0 ? "left" : "right")")
                .accessibilityAddTraits(side == i ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The first and the latest photo of the person's body on Progress, while there are any.
struct BodyPhotosTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let photos = journal.bodyPhotos
        if let first = photos.first, let last = photos.last {
            let ends = photos.count == 1 ? [first] : [first, last]
            Button { navigator.open(.bodyPhotos) } label: {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("You, over time").type(TypeScale.bodyS, .muted).fontWeight(.semibold)
                    HStack(alignment: .top, spacing: Space.xs) {
                        ForEach(ends, id: \.doc) { p in
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                KeptPhoto(doc: p.doc, edge: 200)
                                    .aspectRatio(ends.count == 1 ? 3 / 2 : 1, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile), style: .continuous))
                                Text(journal.photoDay(p.at)).type(TypeScale.bodyS, .muted)
                            }
                        }
                    }
                }
                .padding(Space.m)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .card(.tile)
            }
            .buttonStyle(SkinPress(.linkRow))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "You, over time: \(photos.count) \(photos.count == 1 ? "photo" : "photos")" + (photos.count > 1 ? ", \(journal.apart(first.at, last.at))" : ""))
            .accessibilityAddTraits(.isButton)
        }
    }
}
