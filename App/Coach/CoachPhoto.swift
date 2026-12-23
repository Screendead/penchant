import CoachPhone
import Kit
import PhotosUI
import SwiftUI
import UIKit

/// A photo given to the coach: held in memory for the one message it goes with, never stored, and sent once.
struct CoachPhoto: Equatable, Sendable {
    /// JPEG, inside what the server takes.
    let jpeg: Data

    /// The server's `MAX_PHOTO_CHARS`, 200,000 characters of base64.
    static let mostBytes = 148_000
    static let longEdge: CGFloat = 1400

    /// Nil when the bytes are no picture.
    init?(_ data: Data) {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, Self.longEdge / max(image.size.width, image.size.height, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Drawn again, so the camera's place and time do not travel with it.
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        for quality in stride(from: 0.8, through: 0.2, by: -0.1) {
            if let out = drawn.jpegData(compressionQuality: quality), out.count <= Self.mostBytes {
                jpeg = out
                return
            }
        }
        return nil
    }

    /// A label, food or a fridge is Food's; kit is Training's.
    @MainActor static func domain(_ words: String) -> TalkDomain { CoachRouter.domain(PhoneTier.plain(words)) == .train ? .train : .food }

    func part(for domain: TalkDomain) -> (name: String, part: AttachedPart) {
        let value = WireValue.string(jpeg.base64EncodedString())
        return domain == .train
            ? ("kitPhoto", AttachedPart(.training, value, count: "1 photo")) : ("labelPhoto", AttachedPart(.food, value, count: "1 photo"))
    }

    static let words = "This photo is sent to Claude to read."
}

/// The composer's camera: take or choose a photo for the next message.
struct AttachButton: View {
    @Binding var photo: CoachPhoto?
    @Environment(\.look) private var look
    @State private var choosing = false
    @State private var taking = false
    @State private var picked: PhotosPickerItem?

    var body: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Take a photo") { taking = true } }
            Button("Choose a photo") { choosing = true }
        } label: {
            AppIcon(.camera).foregroundStyle(look.palette.text.color)
                .frame(width: Sizes.hitTarget, height: Sizes.pillHeight).contentShape(Rectangle())
        }
        .accessibilityLabel("Add a photo")
        .accessibilityIdentifier("coach.photo")
        .photosPicker(isPresented: $choosing, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { photo = CoachPhoto(data) }
                picked = nil
            }
        }
        .fullScreenCover(isPresented: $taking) {
            Camera { data in
                photo = data.flatMap(CoachPhoto.init)
                taking = false
            }
            .ignoresSafeArea()
        }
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

/// The photo waiting to go with the next message: what sending it does, Send for a photo with no words, and a way out.
struct AttachedPhoto: View {
    let photo: CoachPhoto
    let drop: () -> Void
    let send: () -> Void

    var body: some View {
        AdaptiveRow(spacing: Space.m) {
            HStack(spacing: Space.m) {
                PhotoThumb(photo: photo, side: 64)
                Text(CoachPhoto.words).type(TypeScale.bodyS, .muted).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: Space.m) {
                QuietButton("Remove", action: drop)
                Pill("Send", filled: true, action: send)
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.s)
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
