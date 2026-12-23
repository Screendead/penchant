import AVFoundation
import SwiftUI
import UIKit
import Vision

/// The back camera for the label page. While it runs, each frame goes to the reader on this phone, and `steady` is
/// called once two readings agree; the shutter takes a photo instead. A frame or a photo is held in memory only
/// until the reader has it.
@MainActor @Observable final class LabelCamera {
    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    @ObservationIgnored private let frames = AVCaptureVideoDataOutput()
    @ObservationIgnored private let reader = FrameReader()
    @ObservationIgnored private var configured = false
    @ObservationIgnored private var pending: PhotoTaker?
    private(set) var denied = false
    private(set) var running = false

    /// False on the Simulator, where there is no camera, and while access is refused.
    var usable: Bool { running && !denied }

    /// With no `steady` the frames go unread: only the shutter takes a picture.
    func start(steady: (@MainActor (LabelFields) -> Void)? = nil) {
        if let steady {
            reader.begin { [weak self] fields in
                // One already on its way when the page moved on.
                guard self?.running == true else { return }
                steady(fields)
            }
        }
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
        reader.end()
        guard running else { return }
        running = false
        // AVCaptureSession is thread-safe to start and stop; Apple asks for it off the main thread.
        nonisolated(unsafe) let session = session
        Task.detached { session.stopRunning() }
    }

    func capture() async -> Data? {
        guard running else { return nil }
        reader.end()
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
            session.sessionPreset = session.canSetSessionPreset(.hd4K3840x2160) ? .hd4K3840x2160 : .photo
            session.addOutput(output)
            frames.alwaysDiscardsLateVideoFrames = true
            frames.setSampleBufferDelegate(reader, queue: reader.queue)
            if session.canAddOutput(frames) { session.addOutput(frames) }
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

/// Reads the frames one at a time on its own queue; those that arrive while one is being read are dropped.
private final class FrameReader: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "label.frames", qos: .userInitiated)
    // Both only on `queue`.
    private var read = SteadyRead()
    private var steady: (@MainActor @Sendable (LabelFields) -> Void)?

    func begin(_ steady: @escaping @MainActor @Sendable (LabelFields) -> Void) {
        queue.async {
            self.read = SteadyRead()
            self.steady = steady
        }
    }

    func end() { queue.async { self.steady = nil } }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let steady, let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        // The back camera's frames lie on their side while the phone is upright.
        let seen = VisionLabelReader.recognise(VNImageRequestHandler(cvPixelBuffer: image, orientation: .right))
        guard let fields = read.take(seen) else { return }
        self.steady = nil
        Task { @MainActor in steady(fields) }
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
