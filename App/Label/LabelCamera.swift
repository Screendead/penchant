import AVFoundation
import SwiftUI
import UIKit

/// The back camera for the label page. A photo is held in memory only until the reader has it.
@MainActor @Observable final class LabelCamera {
    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    @ObservationIgnored private var configured = false
    @ObservationIgnored private var pending: PhotoTaker?
    private(set) var denied = false
    private(set) var running = false

    /// False on the Simulator, where there is no camera, and while access is refused.
    var usable: Bool { running && !denied }

    func start() {
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined:
            Task {
                if await AVCaptureDevice.requestAccess(for: .video) { run() } else { denied = true }
            }
        default: denied = true
        }
    }

    func stop() {
        guard running else { return }
        running = false
        // AVCaptureSession is thread-safe to start and stop; Apple asks for it off the main thread.
        nonisolated(unsafe) let session = session
        Task.detached { session.stopRunning() }
    }

    func capture() async -> Data? {
        guard running else { return nil }
        return await withCheckedContinuation { done in
            let taker = PhotoTaker { [weak self] data in
                self?.pending = nil
                done.resume(returning: data)
            }
            pending = taker
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: taker)
        }
    }

    private func run() {
        if !configured {
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input),
                session.canAddOutput(output)
            else { return }
            session.beginConfiguration()
            session.sessionPreset = .photo
            session.addInput(input)
            session.addOutput(output)
            session.commitConfiguration()
            configured = true
        }
        running = true
        nonisolated(unsafe) let session = session
        Task.detached { session.startRunning() }
    }
}

private final class PhotoTaker: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let done: @MainActor (Data?) -> Void
    init(done: @escaping @MainActor (Data?) -> Void) { self.done = done }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in done(data) }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Preview {
        let view = Preview()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: Preview, context: Context) {}
}
