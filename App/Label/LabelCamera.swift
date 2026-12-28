import AVFoundation
import SwiftUI
import UIKit

/// The back camera for a label or a receipt: a live view and a shutter. A photo is held in memory only until it is read.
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
        guard Self.device != nil else { return }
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

    /// A camera that focuses close where the phone has one: a Pro's lenses as one device switch to the macro lens by
    /// themselves.
    private static var device: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera], mediaType: .video, position: .back
        ).devices.first
    }

    private func run() {
        if !configured {
            guard let device = Self.device, let input = try? AVCaptureDeviceInput(device: device),
                session.canAddInput(input), session.canAddOutput(output)
            else { return }
            session.beginConfiguration()
            session.addInput(input)
            session.sessionPreset = .photo
            session.addOutput(output)
            session.commitConfiguration()
            Self.focus(device)
            configured = true
        }
        running = true
        nonisolated(unsafe) let session = session
        Task.detached { session.startRunning() }
    }

    private static func focus(_ device: AVCaptureDevice) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        // A lens group starts on its widest lens; its first switch is to the main one.
        if let main = device.virtualDeviceSwitchOverVideoZoomFactors.first { device.videoZoomFactor = CGFloat(truncating: main) }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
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
