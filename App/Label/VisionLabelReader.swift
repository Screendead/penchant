import Foundation
import Vision

/// Text recognition with Vision, then the label's numbers picked out of the lines. The image is never stored: the
/// bytes live only for this call, and no line is logged.
struct VisionLabelReader: LabelReading {
    func read(image: Data) async -> LabelFields {
        await Task.detached(priority: .userInitiated) { Self.recognise(image) }.value
    }

    private static func recognise(_ image: Data) -> LabelFields {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Correction turns "13.5%" into words often enough to lose the figure.
        request.usesLanguageCorrection = false
        guard (try? VNImageRequestHandler(data: image).perform([request])) != nil,
            let observations = request.results
        else { return LabelFields() }
        // Vision's boxes are bottom-up; read top to bottom.
        let read = observations
            .compactMap { o in o.topCandidates(1).first.map { Line(text: $0.string, box: o.boundingBox) } }
            .sorted { $0.box.midY > $1.box.midY }
        return LabelText.fields(read.map(\.text), name: name(read))
    }

    private struct Line {
        let text: String
        let box: CGRect
    }

    /// The words printed largest: every wordy line with no digits at least 80% as tall as the tallest such line.
    private static func name(_ read: [Line]) -> String? {
        let words = read.filter { line in
            line.text.rangeOfCharacter(from: .decimalDigits) == nil && line.text.filter(\.isLetter).count >= 3
        }
        guard let tallest = words.map(\.box.height).max() else { return nil }
        let name = words.filter { $0.box.height >= tallest * 0.8 }.prefix(3).map(\.text).joined(separator: " ")
        return name.isEmpty ? nil : name
    }
}
