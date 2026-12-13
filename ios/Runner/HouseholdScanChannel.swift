import AVFoundation
import Flutter
import UIKit

// The Dart side is lib/household/qr_scanner.dart. A camera view with a
// frame that reads one QR code on this device and hands back its text;
// nothing is recorded, kept or sent from here. The text is a household code,
// a secret, so it never goes into a log.
enum HouseholdScanChannel {
  static let channelName = "com.screendead.penchant/household_scan"
  // The scanner in front, kept alive until it answers.
  private static var pending: HouseholdScanController?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "scan":
        scan(result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func host() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  private static func scan(_ result: @escaping FlutterResult) {
    guard pending == nil else {
      result(["status": "failed"])
      return
    }
    guard AVCaptureDevice.default(for: .video) != nil else {
      result(["status": "noCamera"])
      return
    }
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      present(result)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async {
          if granted {
            present(result)
          } else {
            result(["status": "denied"])
          }
        }
      }
    default:
      result(["status": "denied"])
    }
  }

  private static func present(_ result: @escaping FlutterResult) {
    guard let host = host() else {
      result(["status": "failed"])
      return
    }
    let controller = HouseholdScanController { answer in
      pending = nil
      result(answer)
    }
    pending = controller
    controller.modalPresentationStyle = .fullScreen
    host.present(controller, animated: true)
  }
}

final class HouseholdScanController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  private let session = AVCaptureSession()
  private let sessionQueue = DispatchQueue(label: "com.screendead.penchant.household-scan")
  private var preview: AVCaptureVideoPreviewLayer?
  private let frameView = UIView()
  private var answer: (([String: Any]) -> Void)?

  init(answer: @escaping ([String: Any]) -> Void) {
    self.answer = answer
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    guard
      let device = AVCaptureDevice.default(for: .video),
      let input = try? AVCaptureDeviceInput(device: device),
      session.canAddInput(input)
    else {
      finish(["status": "failed"])
      return
    }
    session.addInput(input)
    let output = AVCaptureMetadataOutput()
    guard session.canAddOutput(output) else {
      finish(["status": "failed"])
      return
    }
    session.addOutput(output)
    output.setMetadataObjectsDelegate(self, queue: .main)
    output.metadataObjectTypes = [.qr]

    let layer = AVCaptureVideoPreviewLayer(session: session)
    layer.videoGravity = .resizeAspectFill
    view.layer.addSublayer(layer)
    preview = layer

    frameView.layer.borderColor = UIColor.white.cgColor
    frameView.layer.borderWidth = 3
    frameView.layer.cornerRadius = 24
    view.addSubview(frameView)

    let hint = UILabel()
    hint.text = "Point at the code on their phone"
    hint.textColor = .white
    hint.font = .preferredFont(forTextStyle: .headline)
    hint.adjustsFontForContentSizeCategory = true
    hint.textAlignment = .center
    hint.numberOfLines = 0

    var typeConfig = UIButton.Configuration.filled()
    typeConfig.title = "Type the code instead"
    typeConfig.baseBackgroundColor = .white
    typeConfig.baseForegroundColor = .black
    typeConfig.cornerStyle = .capsule
    let type = UIButton(configuration: typeConfig)
    type.addAction(UIAction { [weak self] _ in self?.finish(["status": "typeInstead"]) }, for: .touchUpInside)

    var cancelConfig = UIButton.Configuration.plain()
    cancelConfig.title = "Cancel"
    cancelConfig.baseForegroundColor = .white
    let cancel = UIButton(configuration: cancelConfig)
    cancel.addAction(UIAction { [weak self] _ in self?.finish(["status": "cancelled"]) }, for: .touchUpInside)

    let stack = UIStackView(arrangedSubviews: [hint, type, cancel])
    stack.axis = .vertical
    stack.spacing = 12
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
      stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
      type.heightAnchor.constraint(greaterThanOrEqualToConstant: 50),
    ])
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    preview?.frame = view.bounds
    let side = min(view.bounds.width, view.bounds.height) * 0.7
    frameView.frame = CGRect(
      x: (view.bounds.width - side) / 2,
      y: view.safeAreaInsets.top + (view.bounds.height - view.safeAreaInsets.top - 220 - side) / 2,
      width: side, height: side)
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    sessionQueue.async { [session] in
      if !session.isRunning { session.startRunning() }
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    sessionQueue.async { [session] in
      if session.isRunning { session.stopRunning() }
    }
  }

  func metadataOutput(
    _ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    guard
      let code = metadataObjects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first,
      code.type == .qr,
      let text = code.stringValue
    else { return }
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    finish(["status": "scanned", "text": text])
  }

  // Answers once, then closes; the answer goes back after the dismissal so
  // Flutter's next page is not pushed under a closing camera.
  private func finish(_ result: [String: Any]) {
    guard let answer = answer else { return }
    self.answer = nil
    sessionQueue.async { [session] in
      if session.isRunning { session.stopRunning() }
    }
    if presentingViewController != nil {
      dismiss(animated: true) { answer(result) }
    } else {
      answer(result)
    }
  }
}
