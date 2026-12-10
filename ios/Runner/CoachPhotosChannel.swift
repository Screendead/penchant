import AVFoundation
import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers

// The Dart side is lib/train/photos/photo_source.dart; the Mac twin is
// macos/Runner/CoachPhotosChannel.swift. Photos the person takes or picks for
// a message to Train's coach, held in memory, re-encoded by CoachPhotoEncoder
// and never written to disk. The library picker runs out of process and hands
// over only what was picked, so it needs no library access.
enum CoachPhotosChannel {
  static let channelName = "com.screendead.penchant/coach_photos"
  private static let queue = DispatchQueue(
    label: "com.screendead.penchant.coach-photos", qos: .userInitiated)
  // The picker in front, kept alive until it answers.
  private static var pending: CoachPhotoPick?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "camera":
        camera(result)
      case "library":
        library(limit: args["limit"] as? Int ?? 1, result)
      case "share":
        share(args, result)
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

  private static func camera(_ result: @escaping FlutterResult) {
    guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
      result(["status": "noCamera"])
      return
    }
    // Refused access would open the camera on a black screen.
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .denied, .restricted:
      result(["status": "denied"])
      return
    default:
      break
    }
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    present(picker, result) { picker.delegate = $0 }
  }

  private static func library(limit: Int, _ result: @escaping FlutterResult) {
    var config = PHPickerConfiguration()
    config.filter = .images
    config.selection = .ordered
    config.selectionLimit = max(1, limit)
    // The stored file as it is: the encoder reads HEIC, so the system need
    // not make a JPEG of it first.
    config.preferredAssetRepresentationMode = .current
    let picker = PHPickerViewController(configuration: config)
    present(picker, result) { picker.delegate = $0 }
  }

  private static func present(
    _ picker: UIViewController, _ result: @escaping FlutterResult,
    delegate: (CoachPhotoPick) -> Void
  ) {
    guard pending == nil, let host = host() else {
      result(["status": "failed"])
      return
    }
    let pick = CoachPhotoPick { loads in
      pending = nil
      guard !loads.isEmpty else {
        result(["status": "cancelled"])
        return
      }
      encode(loads, at: 0, photos: [], result)
    }
    pending = pick
    delegate(pick)
    picker.presentationController?.delegate = pick
    host.present(picker, animated: true)
  }

  // One at a time, in the order picked, so only one original is ever held.
  private static func encode(
    _ loads: [CoachPhotoPick.Load], at index: Int, photos: [[String: Any]],
    _ result: @escaping FlutterResult
  ) {
    guard index < loads.count else {
      DispatchQueue.main.async {
        result([
          "status": photos.isEmpty ? "failed" : "picked",
          "photos": photos,
          "unread": loads.count - photos.count,
        ])
      }
      return
    }
    let load = loads[index]
    load { data in
      queue.async {
        let photo = autoreleasepool { data.flatMap { CoachPhotoEncoder.encode($0) } }
        encode(loads, at: index + 1, photos: photos + [photo].compactMap { $0.map(wire) }, result)
      }
    }
  }

  private static func wire(_ photo: CoachPhotoEncoder.Photo) -> [String: Any] {
    [
      "bytes": FlutterStandardTypedData(bytes: photo.jpeg),
      "width": photo.width,
      "height": photo.height,
    ]
  }

  private static func share(_ args: [String: Any], _ result: @escaping FlutterResult) {
    guard let bytes = args["bytes"] as? FlutterStandardTypedData,
      let image = UIImage(data: bytes.data), let host = host()
    else {
      result(false)
      return
    }
    let sheet = UIActivityViewController(activityItems: [image], applicationActivities: nil)
    // An iPad shows the sheet as a popover, which must say where from.
    sheet.popoverPresentationController?.sourceView = host.view
    sheet.popoverPresentationController?.sourceRect = CGRect(
      x: args["x"] as? Double ?? 0, y: args["y"] as? Double ?? 0,
      width: args["width"] as? Double ?? 1, height: args["height"] as? Double ?? 1)
    host.present(sheet, animated: true) { result(true) }
  }
}

// Answers once, after its picker has gone, with a way to load each photo.
final class CoachPhotoPick: NSObject, UIImagePickerControllerDelegate,
  UINavigationControllerDelegate, PHPickerViewControllerDelegate,
  UIAdaptivePresentationControllerDelegate
{
  typealias Load = (@escaping (Data?) -> Void) -> Void

  private var done: (([Load]) -> Void)?

  init(done: @escaping ([Load]) -> Void) {
    self.done = done
  }

  private func answer(_ loads: [Load]) {
    done?(loads)
    done = nil
  }

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    let image = info[.originalImage] as? UIImage
    picker.dismiss(animated: true) {
      self.answer(
        image.map { image in
          [{ then in DispatchQueue.global(qos: .userInitiated).async { then(image.jpegData(compressionQuality: 0.95)) } }]
        } ?? [])
    }
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true) { self.answer([]) }
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    let loads: [Load] = results.map { picked in
      { then in
        let provider = picked.itemProvider
        let type = provider.registeredTypeIdentifiers.first {
          UTType($0)?.conforms(to: .image) ?? false
        }
        // As data, since a file representation is a copy in tmp.
        _ = provider.loadDataRepresentation(
          forTypeIdentifier: type ?? UTType.image.identifier
        ) { data, _ in then(data) }
      }
    }
    picker.dismiss(animated: true) { self.answer(loads) }
  }

  // Swiped away.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    answer([])
  }
}
