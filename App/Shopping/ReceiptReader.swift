import Engine
import Kit
import PhotosUI
import SwiftUI
import Vision

/// Text recognition on the phone, then the total picked out of the lines. The photo lives only for this call; no
/// line is logged or sent.
enum ReceiptReader {
    static func read(_ image: Data) async -> ReceiptReading {
        await Task.detached(priority: .userInitiated) { ReceiptReading.read(lines(image)) }.value
    }

    /// Read top to bottom; a receipt's columns come back as separate observations, so those whose middles sit within
    /// half a line of each other are one line, read left to right.
    private static func lines(_ image: Data) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        guard (try? VNImageRequestHandler(data: image).perform([request])) != nil, let observations = request.results else {
            return []
        }
        let read = observations
            .compactMap { o in o.topCandidates(1).first.map { (text: $0.string, box: o.boundingBox) } }
            .sorted { $0.box.midY > $1.box.midY }
        var rows: [[(text: String, box: CGRect)]] = []
        for line in read {
            if let last = rows.last?.first, abs(last.box.midY - line.box.midY) < min(last.box.height, line.box.height) / 2 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ") }
    }
}

/// The camera over a receipt, with a shutter; with no camera the shutter picks a photo.
struct ReceiptPage: View {
    let back: () -> Void
    let leave: () -> Void
    let done: (ReceiptReading) -> Void
    @State private var camera = LabelCamera()
    @State private var reading = false
    @State private var picking = false
    @State private var photo: PhotosPickerItem?
    @Environment(\.look) private var look

    var body: some View {
        FlowPage("", eyebrow: "Read a receipt", back: back, leave: FlowAction("Close") { leave() }) {
            VStack(spacing: Space.xl) {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(red: 0.086, green: 0.075, blue: 0.059))
                    .overlay {
                        if camera.usable { CameraPreview(session: camera.session).clipShape(RoundedRectangle(cornerRadius: 28)) }
                    }
                    .overlay {
                        if reading {
                            Text("Reading").type(TypeScale.body).foregroundStyle(.white)
                        } else if camera.denied {
                            Text("The camera is off for Penchant in Settings.").type(TypeScale.body)
                                .foregroundStyle(.white).multilineTextAlignment(.center).padding(Space.xxl)
                        }
                    }
                    .aspectRatio(0.6, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(camera.usable ? "Camera" : "No camera")
                Button {
                    if camera.usable {
                        Task { if let data = await camera.capture() { await read(data) } }
                    } else {
                        picking = true
                    }
                } label: {
                    Circle().strokeBorder(look.palette.text.color, lineWidth: 3)
                        .background(Circle().fill(look.palette.surface.color).padding(6))
                        .frame(width: 72, height: 72)
                }
                .buttonStyle(SkinPress(.glyph))
                .disabled(reading)
                .accessibilityLabel(camera.usable ? "Take the photo" : "Choose a photo")
            }
            .frame(maxWidth: .infinity)
        }
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
        .photosPicker(isPresented: $picking, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await read(data) }
                photo = nil
            }
        }
    }

    private func read(_ data: Data) async {
        reading = true
        let got = await ReceiptReader.read(data)
        reading = false
        camera.stop()
        done(got)
    }
}
