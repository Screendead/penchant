import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Compiled into both apps. Makes the one form a photo takes before it leaves
// the platform side: an upright sRGB JPEG, long edge at most 2000 px, at most
// 520,000 bytes (docs/fitness/coach-food-photos.md), drawn afresh so nothing
// of the original's metadata (place, time, camera) can come along.
enum CoachPhotoEncoder {
  struct Photo {
    let jpeg: Data
    let width: Int
    let height: Int
  }

  static let longEdge = 2000
  static let maxBytes = 520_000

  // Quality falls first, then size. Each size is thumbnailed from the source,
  // never from a smaller copy.
  private static let steps: [(edge: Int, qualities: [Double])] = [
    (longEdge, [0.82, 0.7, 0.58, 0.46]),
    (1600, [0.6, 0.46]),
    (1200, [0.6, 0.46]),
    (800, [0.6, 0.4]),
  ]

  static func encode(_ data: Data) -> Photo? {
    CGImageSourceCreateWithData(data as CFData, uncached).flatMap(encode)
  }

  static func encode(contentsOf url: URL) -> Photo? {
    CGImageSourceCreateWithURL(url as CFURL, uncached).flatMap(encode)
  }

  private static let uncached = [kCGImageSourceShouldCache: false] as CFDictionary

  private static func encode(_ source: CGImageSource) -> Photo? {
    for step in steps {
      let done: Photo?? = autoreleasepool {
        guard let image = upright(source, edge: step.edge) else { return .some(nil) }
        for quality in step.qualities {
          guard let jpeg = jpeg(image, quality: quality) else { return .some(nil) }
          if jpeg.count <= maxBytes {
            return Photo(jpeg: jpeg, width: image.width, height: image.height)
          }
        }
        return nil
      }
      if let done = done { return done }
    }
    return nil
  }

  // A thumbnail decodes at about the size asked for, so a 48-megapixel photo
  // is never held whole. It never enlarges.
  private static func upright(_ source: CGImageSource, edge: Int) -> CGImage? {
    let options =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: edge,
      ] as CFDictionary
    guard
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, CGImageSourceGetPrimaryImageIndex(source), options),
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    let frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    // JPEG has no transparency: what was clear turns white, not black.
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    context.fill(frame)
    context.draw(image, in: frame)
    return context.makeImage()
  }

  private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(
        data, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(
      destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
  }
}
