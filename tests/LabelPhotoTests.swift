import UIKit
import XCTest

@testable import Penchant

/// A photo held a few degrees off level once gave each row of a nutrition panel the next row's figures, and nothing on
/// the page said so.
final class LabelPhotoTests: XCTestCase {
    func testATiltedPanelKeepsEachRowsOwnFigures() async throws {
        for degrees in [-4.0, 0, 3] {
            let fields = await VisionLabelReader().read(image: try XCTUnwrap(Self.photo(degrees).jpegData(compressionQuality: 0.8)))
            XCTAssertEqual(fields.per100["kcal"], 129, "\(degrees)")
            XCTAssertEqual(fields.perServing["kcal"], 516, "\(degrees)")
            XCTAssertEqual(fields.perServing["fatG"], 16.4, "\(degrees)")
            XCTAssertEqual(fields.perServing["proteinG"], 27.6, "\(degrees)")
            XCTAssertEqual(fields.servingAmount, 400, "\(degrees)")
            XCTAssertEqual(fields.name, "Chicken Tikka Masala", "\(degrees)")
        }
    }

    private static func photo(_ degrees: Double) -> UIImage {
        let rows = [
            ["Typical values", "per 100g", "per pack (400g)"], ["Energy", "540kJ", "2160kJ"], ["", "129kcal", "516kcal"],
            ["Fat", "4.1g", "16.4g"], ["of which saturates", "1.9g", "7.6g"], ["Carbohydrate", "15.2g", "60.8g"],
            ["of which sugars", "2.4g", "9.6g"], ["Protein", "6.9g", "27.6g"], ["Salt", "0.55g", "2.2g"],
        ]
        let size = CGSize(width: 1400, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.translateBy(x: size.width / 2, y: size.height / 2)
            context.cgContext.rotate(by: degrees * .pi / 180)
            context.cgContext.translateBy(x: -size.width / 2, y: -size.height / 2)
            func write(_ words: String, _ x: CGFloat, _ y: CGFloat, _ points: CGFloat) {
                (words as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: points)])
            }
            write("Chicken Tikka Masala", 120, 130, 72)
            for (r, row) in rows.enumerated() {
                for (c, words) in row.enumerated() { write(words, [120, 640, 940][c], 280 + CGFloat(r) * 82, 42) }
            }
        }
    }
}
