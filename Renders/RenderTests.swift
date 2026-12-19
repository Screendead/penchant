import Kit
import SwiftUI
import UIKit
import XCTest

@testable import Penchant

/// Draws every case in `RenderCatalog` at 402x874 points (iPhone 18 Pro) in light and dark, at the default and the
/// largest accessibility text size, as PNGs in `$RENDER_DIR`. Run it with `tools/render-screens.sh`.
@MainActor final class RenderTests: XCTestCase {
    static let size = CGSize(width: 402, height: 874)

    func testRenderEveryScreen() async throws {
        guard let path = ProcessInfo.processInfo.environment["RENDER_DIR"], !path.isEmpty else {
            throw XCTSkip("RENDER_DIR is not set")
        }
        let only = ProcessInfo.processInfo.environment["RENDER_ONLY"].map { $0.split(separator: ",").map(String.init) }
        let directory = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for family in [Faces.display, Faces.text, Faces.mono] {
            XCTAssertTrue(FontProbe.isAvailable(family), "\(family) is not registered")
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for item in RenderCatalog.all where only?.contains(where: { item.name.hasPrefix($0) }) ?? true {
            for style in [UIUserInterfaceStyle.light, .dark] {
                for (suffix, text) in [("", DynamicTypeSize.large), ("-ax5", .accessibility5)] {
                    let journal = await PreviewJournal.model(item.seed)
                    let app = AppModel(preview: item.phase, journal: journal)
                    let view = item.view(journal)
                        .environment(app).environment(app.navigator).environment(journal)
                        .themed()
                        .environment(\.dynamicTypeSize, text)
                    let window = UIWindow(windowScene: scene)
                    window.frame = CGRect(origin: .zero, size: Self.size)
                    window.overrideUserInterfaceStyle = style
                    window.rootViewController = UIHostingController(rootView: view)
                    window.isHidden = false
                    window.layoutIfNeeded()
                    try await Task.sleep(for: .milliseconds(250))
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 2
                    let image = UIGraphicsImageRenderer(size: Self.size, format: format).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    let name = "\(item.name)-\(style == .dark ? "dark" : "light")\(suffix).png"
                    try XCTUnwrap(image.pngData()).write(to: directory.appendingPathComponent(name))
                    window.isHidden = true
                    journal.close()
                }
            }
        }
    }
}
