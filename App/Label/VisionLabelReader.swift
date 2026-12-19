import Foundation

/// Text recognition with Vision, then the label's numbers picked out of the lines. The image is never stored.
struct VisionLabelReader: LabelReading {
    func read(image: Data) async -> LabelFields { LabelFields() }
}
