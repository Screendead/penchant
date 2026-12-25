import CoreGraphics
import Foundation
import ImageIO
import Observation
import Store

/// What a photo's place shows: the photo, or why not.
enum PhotoState: Equatable, Sendable {
    case jpeg(Data)
    /// Deleted.
    case gone
    /// Sealed with another key.
    case locked
    /// The server did not answer.
    case unreached

    var bytes: Data? { if case .jpeg(let bytes) = self { bytes } else { nil } }
}

/// The coach's photos as this phone has read them: the last forty in memory, never on disk in the clear, and gone with
/// the journal.
@MainActor @Observable final class PhotoShelf {
    static let most = 40

    private(set) var states: [String: PhotoState] = [:]
    @ObservationIgnored private var order: [String] = []
    @ObservationIgnored private var reading: [String: Task<PhotoState, Never>] = [:]
    @ObservationIgnored private let source: @Sendable (String) async throws -> PhotoRead

    init(_ source: @escaping @Sendable (String) async throws -> PhotoRead) { self.source = source }

    /// Reads a photo unless it is here; one that did not load is asked for again.
    @discardableResult
    func read(_ doc: String) async -> PhotoState {
        if let state = states[doc], state != .unreached {
            touch(doc)
            return state
        }
        if let task = reading[doc] { return await task.value }
        let task = Task { [source] in
            switch try? await source(doc) {
            case .jpeg(let bytes)?: PhotoState.jpeg(bytes)
            case .gone?: PhotoState.gone
            case .locked?: PhotoState.locked
            case nil: PhotoState.unreached
            }
        }
        reading[doc] = task
        let state = await task.value
        reading[doc] = nil
        put(doc, state)
        return state
    }

    func keep(_ doc: String, _ jpeg: Data) { put(doc, .jpeg(jpeg)) }
    func deleted(_ doc: String) { put(doc, .gone) }

    func empty() {
        states = [:]
        order = []
    }

    private func put(_ doc: String, _ state: PhotoState) {
        states[doc] = state
        touch(doc)
        while order.count > Self.most { states[order.removeFirst()] = nil }
    }

    private func touch(_ doc: String) {
        order.removeAll { $0 == doc }
        order.append(doc)
    }
}

enum Picture {
    /// The picture upright and no longer than `edge` pixels, decoded once at that size: a whole photo behind every small
    /// tile of a page would be hundreds of megabytes.
    static func sized(_ data: Data, edge: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(
            source, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: edge,
            ] as CFDictionary)
    }
}
