import Foundation
import Vision

/// Text recognition with Vision, then the label's numbers picked out of the lines. The image is never stored: the
/// bytes live only for this call, and no line is logged.
struct VisionLabelReader: LabelReading {
    func read(image: Data) async -> LabelFields {
        await Task.detached(priority: .userInitiated) { Self.recognise(VNImageRequestHandler(data: image)) }.value
    }

    /// One reading, a photo's or a camera frame's, on the calling thread.
    static func recognise(_ image: VNImageRequestHandler) -> LabelFields {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Correction turns "13.5%" into words often enough to lose the figure.
        request.usesLanguageCorrection = false
        guard (try? image.perform([request])) != nil,
            let observations = request.results
        else { return LabelFields() }
        // Vision's boxes are bottom-up; read top to bottom.
        let read = observations
            .compactMap { o in o.topCandidates(1).first.map { Line(text: $0.string, box: o.boundingBox) } }
            .sorted { $0.box.midY > $1.box.midY }
        return LabelText.fields(rows(read), name: name(read))
    }

    /// A table's row comes back as one observation per cell: cells whose middles sit within half a line of each
    /// other are one row, read left to right.
    private static func rows(_ read: [Line]) -> [String] {
        var rows: [[Line]] = []
        for line in read {
            if let last = rows.last?.first, abs(last.box.midY - line.box.midY) < min(last.box.height, line.box.height) / 2 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ") }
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
