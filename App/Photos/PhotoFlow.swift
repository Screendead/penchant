import Actions
import Kit
import Store
import SwiftUI

/// One photo over the whole window, among those it was opened with: its day, what the coach noted, Share, Delete.
struct PhotoFlow: View {
    @State private var at: String
    let among: [String]
    @State private var deleting: Bool
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(doc: String, among: [String], deleting: Bool = false) {
        _at = State(initialValue: doc)
        self.among = among.contains(doc) ? among : [doc]
        _deleting = State(initialValue: deleting)
    }

    var body: some View {
        FlowSteps(deleting) { asking in
            if asking {
                FlowPage(
                    "Delete this photo?", lead: "It goes from the conversation, and your coach can't look at it again. This can't be undone.",
                    back: { deleting = false }, primary: FlowAction("Delete it", action: delete)
                ) {
                    KeptPhoto(doc: at, edge: 280, whole: true).frame(height: 280)
                }
            } else {
                PhotoPage(at: $at, among: among, delete: { deleting = true })
            }
        }
    }

    private func delete() {
        let doc = at
        Task {
            let done = await journal.run(PhotoDelete.self, .init(photo: doc), confirmed: true)
            guard done?.outcome == .applied else { return deleting = false }
            journal.photos.deleted(doc)
            navigator.endFlow()
        }
    }
}

private struct PhotoPage: View {
    @Binding var at: String
    let among: [String]
    let delete: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let row = journal.coachState.photo(doc: at)
        let state = journal.photos.states[at]
        VStack(spacing: Space.m) {
            HStack(spacing: Space.s) {
                Button { navigator.endFlow() } label: {
                    AppIcon(.close).foregroundStyle(look.palette.text.color)
                        .frame(width: Sizes.hitTarget, height: Sizes.hitTarget, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(SkinPress(.glyph))
                .accessibilityLabel("Close")
                Spacer(minLength: 0)
                if !journal.coachState.album.isEmpty { QuietButton("All photos", action: all) }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, Space.gutter)
            TabView(selection: $at) {
                ForEach(Array(among.enumerated()), id: \.element) { n, doc in
                    ZoomedPhoto(doc: doc)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(among.count == 1 ? "Photo" : "Photo \(n + 1) of \(among.count)")
                        .accessibilityAddTraits(.isImage)
                        .tag(doc)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            VStack(alignment: .leading, spacing: Space.xs) {
                AdaptiveRow(spacing: Space.xs) {
                    if let row {
                        Text("\(journal.photoDay(row.at)), \(journal.timeWords(row.at))").type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                    if among.count > 1, let n = among.firstIndex(of: at) { Text("\(n + 1) of \(among.count)").type(TypeScale.bodyS, .muted) }
                }
                if let note = row?.note { Text(note).type(TypeScale.bodyL, .muted).fixedSize(horizontal: false, vertical: true) }
                AdaptiveRow(spacing: Space.l) {
                    if case .jpeg(let bytes)? = state { Pill("Share", filled: false) { share(bytes) } }
                    if state == .unreached { Pill("Try again", filled: false) { Task { await journal.photos.read(at) } } }
                    if case .jpeg? = state { QuietButton("Delete", ink: .danger, action: delete) }
                    if state == .locked { QuietButton("Delete", ink: .danger, action: delete) }
                }
                .padding(.top, Space.s)
                .frame(minHeight: Sizes.hitTarget)
                .fixedSize(horizontal: false, vertical: true)
            }
            // The photo is the page: its words leave it at least half.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.m)
        }
        .ground()
    }

    private func share(_ bytes: Data) {
        guard let image = UIImage(data: bytes) else { return }
        ShareSheet.present([image]) {}
    }

    private func all() {
        navigator.endFlow()
        navigator.closeCoach()
        if navigator.path.last != .photos { navigator.open(.photos) }
    }
}

/// A photo that a pinch or two taps bring closer.
private struct ZoomedPhoto: View {
    let doc: String
    @Environment(JournalModel.self) private var journal

    var body: some View {
        if case .jpeg(let bytes)? = journal.photos.states[doc] {
            Zoom(bytes: bytes)
        } else {
            KeptPhoto(doc: doc, edge: 400, whole: true)
        }
    }

    private struct Zoom: UIViewRepresentable {
        let bytes: Data

        func makeCoordinator() -> Coordinator { Coordinator() }

        func makeUIView(context: Context) -> Scroller {
            let scroll = Scroller()
            scroll.delegate = context.coordinator
            scroll.maximumZoomScale = 5
            scroll.showsHorizontalScrollIndicator = false
            scroll.showsVerticalScrollIndicator = false
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.backgroundColor = .clear
            scroll.picture.contentMode = .scaleAspectFit
            scroll.picture.image = UIImage(data: bytes)
            scroll.addSubview(scroll.picture)
            context.coordinator.scroll = scroll
            let twice = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.twice))
            twice.numberOfTapsRequired = 2
            scroll.addGestureRecognizer(twice)
            return scroll
        }

        func updateUIView(_ scroll: Scroller, context: Context) {}

        final class Scroller: UIScrollView {
            let picture = UIImageView()
            override func layoutSubviews() {
                super.layoutSubviews()
                if zoomScale == 1, picture.frame.size != bounds.size {
                    picture.frame = CGRect(origin: .zero, size: bounds.size)
                    contentSize = bounds.size
                }
            }
        }

        final class Coordinator: NSObject, UIScrollViewDelegate {
            weak var scroll: Scroller?
            func viewForZooming(in scrollView: UIScrollView) -> UIView? { scroll?.picture }
            @objc func twice(_ tap: UITapGestureRecognizer) {
                guard let scroll else { return }
                if scroll.zoomScale > 1 { return scroll.setZoomScale(1, animated: true) }
                let by: CGFloat = 2.5, point = tap.location(in: scroll.picture)
                let size = CGSize(width: scroll.bounds.width / by, height: scroll.bounds.height / by)
                scroll.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }
    }
}
