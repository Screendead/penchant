import Actions
import CoachPhone
import Kit
import PhotosUI
import SwiftUI
import UIKit

/// A photo given to the coach, as it is sent and as it is kept.
struct CoachPhoto: Equatable, Identifiable, Sendable {
    /// Its `coachPhotos` document, once a message takes it.
    let id = ActionContext.firestoreID()
    /// JPEG, inside what the server takes.
    let jpeg: Data

    /// The server's `MAX_PHOTO_CHARS`, 200,000 characters of base64.
    static let mostBytes = 148_000
    static let longEdge: CGFloat = 1400
    /// The server's `MAX_NEW_PHOTOS`.
    static let most = 6

    /// Nil when the bytes are no picture.
    init?(_ data: Data) {
        // Words on a label survive a smaller picture better than a coarser one; only the noisiest goes past the third.
        for edge in [Self.longEdge, 1000, 700, 500] {
            guard let image = Picture.sized(data, edge: edge) else { return nil }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let size = CGSize(width: image.width, height: image.height)
            // Drawn again, so the camera's place and time do not travel with it.
            let drawn = UIGraphicsImageRenderer(size: size, format: format).image { c in
                UIColor.white.setFill()
                c.fill(CGRect(origin: .zero, size: size))
                UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
            }
            for quality in stride(from: 0.8, through: edge > 500 ? 0.4 : 0.1, by: -0.1) {
                if let out = drawn.jpegData(compressionQuality: quality), out.count <= Self.mostBytes {
                    jpeg = out
                    return
                }
            }
        }
        return nil
    }

    /// Off the main actor: a camera's picture takes a moment to make smaller.
    static func made(from data: Data) async -> CoachPhoto? { await Task.detached { CoachPhoto(data) }.value }

    /// A kept photo as it may be sent again: the older app kept larger ones.
    static func sendable(_ kept: Data) async -> Data? {
        kept.count <= mostBytes ? kept : await made(from: kept)?.jpeg
    }

    static let words = "This photo is sent to Claude to read."
}

/// The composer's camera: take a photo or choose some for the next message.
struct AttachButton: View {
    /// The conversation was opened for a photo.
    var asks = false
    @Environment(ConversationModel.self) private var conversation
    @Environment(\.look) private var look
    @State private var asking = false
    @State private var choosing = false
    @State private var taking = false
    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        let room = CoachPhoto.most - conversation.attached.count
        Button {
            ask()
        } label: {
            AppIcon(.camera).foregroundStyle(look.palette.text.color).opacity(room > 0 ? 1 : 0.4)
                .frame(width: Sizes.hitTarget, height: Sizes.pillHeight).contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.glyph))
        .disabled(room <= 0)
        .asks("Add photos", isPresented: $asking, AskAnswer("Take a photo") { taking = true }, AskAnswer("Choose photos") { choosing = true })
        .accessibilityLabel("Add photos")
        .accessibilityIdentifier("coach.photo")
        .photosPicker(isPresented: $choosing, selection: $picked, maxSelectionCount: max(room, 1), selectionBehavior: .ordered, matching: .images)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            conversation.attach(items.map { item in { try? await item.loadTransferable(type: Data.self) } })
        }
        .task { if asks, room > 0 { ask() } }
        .fullScreenCover(isPresented: $taking) {
            Camera { data in
                if let data { conversation.attach([{ data }]) }
                taking = false
            }
            .ignoresSafeArea()
        }
    }

    private func ask() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) { asking = true } else { choosing = true }
    }

    private struct Camera: UIViewControllerRepresentable {
        let done: (Data?) -> Void

        func makeCoordinator() -> Coordinator { Coordinator(done) }
        func makeUIViewController(context: Context) -> UIImagePickerController {
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.delegate = context.coordinator
            return picker
        }
        func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

        final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
            let done: (Data?) -> Void
            init(_ done: @escaping (Data?) -> Void) { self.done = done }
            func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
                done((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
            }
            func imagePickerControllerDidCancel(_ p: UIImagePickerController) { done(nil) }
        }
    }
}

/// The photos waiting to go with the next message: each with a way to drop it, what sending does, and Send for photos with
/// no words.
struct AttachedPhotos: View {
    let send: () -> Void
    @Environment(ConversationModel.self) private var conversation
    @Environment(\.look) private var look

    private static let side: CGFloat = 72

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(Array(conversation.attached.enumerated()), id: \.element.id) { n, photo in
                        PhotoThumb(photo: photo, side: Self.side)
                            .overlay(alignment: .topTrailing) { drop(photo, n) }
                            .transition(look.transition(.scale(scale: 0.8).combined(with: .opacity)))
                    }
                    if conversation.attaching { ProgressView().frame(width: Self.side, height: Self.side) }
                }
                .padding(.horizontal, Space.gutter)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            AdaptiveRow(spacing: Space.m) {
                Text("Sent to Claude, and kept sealed in your journal").type(TypeScale.bodyS, .muted)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                // With words the field has its own.
                if conversation.draft.allSatisfy(\.isWhitespace) { Pill("Send", filled: true, action: send) }
            }
            .padding(.horizontal, Space.gutter)
        }
        // It stands over the conversation: at the largest sizes it would leave none of it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.top, Space.s)
    }

    private func drop(_ photo: CoachPhoto, _ n: Int) -> some View {
        Button { withAnimation(look.change()) { conversation.detach(photo.id) } } label: {
            AppIcon(.close, size: 14).foregroundStyle(look.palette.text.color)
                .frame(width: 26, height: 26)
                .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(13)))
                .overlay(RoundedRectangle(cornerRadius: look.corner(13)).strokeBorder(look.palette.outline.color, lineWidth: 1))
                .frame(width: Sizes.hitTarget, height: Sizes.hitTarget, alignment: .topTrailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.card))
        .accessibilityLabel("Remove photo \(n + 1)")
    }
}

struct PhotoThumb: View {
    let photo: CoachPhoto
    let side: CGFloat
    /// The whole picture, `side` tall, rather than a square cut from it.
    var whole = false
    @Environment(\.look) private var look

    var body: some View {
        if let image = UIImage(data: photo.jpeg) {
            Image(uiImage: image).resizable().aspectRatio(contentMode: whole ? .fit : .fill)
                .frame(width: whole ? nil : side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: look.corner(Radius.tile), style: .continuous))
                .accessibilityLabel("Your photo")
        }
    }
}
