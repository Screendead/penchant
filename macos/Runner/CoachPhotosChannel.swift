import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers

// The Dart side is lib/train/photos/photo_source.dart; the iPhone twin is
// ios/Runner/CoachPhotosChannel.swift. Photos chosen in the open panel,
// pasted, or dropped on the window for a message to Train's coach. Each is
// read where it is, re-encoded by CoachPhotoEncoder and never written to
// disk.
enum CoachPhotosChannel {
  static let channelName = "com.screendead.penchant/coach_photos"
  private static let queue = DispatchQueue(
    label: "com.screendead.penchant.coach-photos", qos: .userInitiated)
  private static var channel: FlutterMethodChannel?
  // Photos a drop may add; 0 while no composer is in front.
  private static var dropLimit = 0

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger)
    CoachPhotosChannel.channel = channel
    channel.setMethodCallHandler { [weak registrar] call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      let limit = args["limit"] as? Int ?? 1
      switch call.method {
      case "library":
        choose(limit: limit, result)
      case "paste":
        encode(Array(pasted(NSPasteboard.general).prefix(limit)), result)
      case "drops":
        dropLimit = limit
        result(nil)
      case "share":
        share(args, from: registrar?.view, result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func choose(limit: Int, _ result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.allowsMultipleSelection = limit > 1
    panel.canChooseDirectories = false
    panel.prompt = "Attach"
    panel.message =
      limit > 1 ? "Choose up to \(limit) photos for your coach" : "Choose a photo for your coach"
    panel.begin { response in
      let urls = response == .OK ? panel.urls : []
      encode(urls.prefix(limit).map { url in { CoachPhotoEncoder.encode(contentsOf: url) } }, result)
    }
  }

  private typealias Encode = () -> CoachPhotoEncoder.Photo?

  private static func encode(_ encodes: [Encode], _ result: @escaping FlutterResult) {
    guard !encodes.isEmpty else {
      result(["status": "cancelled"])
      return
    }
    queue.async {
      let photos = encodes.compactMap { encode in autoreleasepool { encode() } }.map(wire)
      DispatchQueue.main.async {
        result([
          "status": photos.isEmpty ? "failed" : "picked",
          "photos": photos,
          "unread": encodes.count - photos.count,
        ])
      }
    }
  }

  static let dropTypes: [NSPasteboard.PasteboardType] = [.fileURL, .png, .tiff]

  private static func images(_ pasteboard: NSPasteboard) -> [Encode] {
    let urls =
      pasteboard.readObjects(
        forClasses: [NSURL.self],
        options: [
          .urlReadingFileURLsOnly: true,
          .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]) as? [URL] ?? []
    if !urls.isEmpty { return urls.map { url in { CoachPhotoEncoder.encode(contentsOf: url) } } }
    guard let type = pasteboard.availableType(from: [.png, .tiff]),
      let data = pasteboard.data(forType: type)
    else { return [] }
    return [{ CoachPhotoEncoder.encode(data) }]
  }

  // Text copied from a document often carries a picture of itself: only an
  // image file, or an image with no words beside it, is a photo.
  private static func pasted(_ pasteboard: NSPasteboard) -> [Encode] {
    let isFile = pasteboard.availableType(from: [.fileURL]) != nil
    if !isFile, pasteboard.availableType(from: [.string]) != nil { return [] }
    return images(pasteboard)
  }

  static func canDrop(_ pasteboard: NSPasteboard) -> Bool {
    dropLimit > 0 && !images(pasteboard).isEmpty
  }

  static func drop(_ pasteboard: NSPasteboard) -> Bool {
    let dropped = images(pasteboard)
    guard dropLimit > 0, !dropped.isEmpty else { return false }
    encode(Array(dropped.prefix(dropLimit))) { channel?.invokeMethod("dropped", arguments: $0) }
    return true
  }

  private static func wire(_ photo: CoachPhotoEncoder.Photo) -> [String: Any] {
    [
      "bytes": FlutterStandardTypedData(bytes: photo.jpeg),
      "width": photo.width,
      "height": photo.height,
    ]
  }

  private static func share(
    _ args: [String: Any], from view: NSView?, _ result: @escaping FlutterResult
  ) {
    guard let bytes = args["bytes"] as? FlutterStandardTypedData,
      let image = NSImage(data: bytes.data), let view = view
    else {
      result(false)
      return
    }
    var rect = CGRect(
      x: args["x"] as? Double ?? 0, y: args["y"] as? Double ?? 0,
      width: args["width"] as? Double ?? 1, height: args["height"] as? Double ?? 1)
    // Flutter measures from the top.
    if !view.isFlipped { rect.origin.y = view.bounds.height - rect.maxY }
    NSSharingServicePicker(items: [image]).show(relativeTo: rect, of: view, preferredEdge: .minY)
    result(true)
  }
}

// The window takes the drop, since Flutter's view registers for none.
extension MainFlutterWindow: NSDraggingDestination {
  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    CoachPhotosChannel.canDrop(sender.draggingPasteboard) ? .copy : []
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    CoachPhotosChannel.drop(sender.draggingPasteboard)
  }
}
