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
        // Vision's boxes are bottom-up; read top to bottom, as if the photo were held straight.
        let slope = tilt(observations)
        let read = observations
            .compactMap { o in o.topCandidates(1).first.map { Line(text: $0.string, of: o, slope: slope) } }
            .sorted { $0.y > $1.y }
        return LabelText.fields(rows(read), name: name(read))
    }

    /// How far the text climbs for each unit across: of the slopes a hand might hold a phone at, the one that brings the
    /// most cells level with each other, and the least when several do. A photo two degrees off level otherwise splits a
    /// table's row between its columns, and gives each name the next row's figures.
    private static func tilt(_ observations: [VNRecognizedTextObservation]) -> Double {
        let cells = observations.map { (x: $0.boundingBox.midX, y: $0.boundingBox.midY, h: $0.topLeft.y - $0.bottomLeft.y) }
        func level(_ slope: Double) -> Double {
            var score = 0.0
            for i in cells.indices {
                for j in cells.indices.dropFirst(i + 1) where abs(cells[i].x - cells[j].x) > 0.08 {
                    let off = abs((cells[i].y - cells[j].y) - slope * (cells[i].x - cells[j].x)) / min(cells[i].h, cells[j].h)
                    if off < 0.5 { score += 1 - 2 * off }
                }
            }
            return score
        }
        var best = (slope: 0.0, score: level(0))
        for step in 1...30 {
            for slope in [Double(step) * 0.006, Double(step) * -0.006] {
                let score = level(slope)
                if score > best.score * 1.02 { best = (slope, score) }
            }
        }
        return best.slope
    }

    /// A table's row comes back as one observation per cell: cells whose middles sit within half a line of each
    /// other are one row, read left to right.
    private static func rows(_ read: [Line]) -> [String] {
        var rows: [[Line]] = []
        for line in read {
            if let last = rows.last?.first, abs(last.y - line.y) < min(last.height, line.height) / 2 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.x < $1.x }.map(\.text).joined(separator: " ") }
    }

    private struct Line {
        let text: String
        let x: Double
        /// The middle, once the photo is level.
        let y: Double
        /// The letters' own height, which a tilted line's box overstates.
        let height: Double

        init(text: String, of o: VNRecognizedTextObservation, slope: Double) {
            self.text = text
            x = o.boundingBox.minX
            y = o.boundingBox.midY - slope * o.boundingBox.midX
            height = o.topLeft.y - o.bottomLeft.y
        }
    }

    /// The words printed largest: every wordy line with no digits at least 80% as tall as the tallest such line.
    private static func name(_ read: [Line]) -> String? {
        let words = read.filter { line in
            line.text.rangeOfCharacter(from: .decimalDigits) == nil && line.text.filter(\.isLetter).count >= 3
                && !LabelText.isPanel(line.text)
        }
        guard let tallest = words.map(\.height).max() else { return nil }
        let name = words.filter { $0.height >= tallest * 0.8 }.prefix(3).map(\.text).joined(separator: " ")
        return name.isEmpty ? nil : name
    }
}
