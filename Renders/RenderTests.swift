import SwiftUI
import UIKit
import XCTest

@testable import Penchant

/// Draws every case in `RenderCatalog` at 402x874 points (iPhone 18 Pro) in light and dark, at the default and the
/// largest accessibility text size, as PNGs in `$RENDER_DIR`. Run it with `tools/render-screens.sh`.
@MainActor final class RenderTests: XCTestCase {
    static let size = CGSize(width: 402, height: 874)
    static let insets = UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)

    func testRenderEveryScreen() async throws {
        guard let path = ProcessInfo.processInfo.environment["RENDER_DIR"], !path.isEmpty else {
            throw XCTSkip("RENDER_DIR is not set")
        }
        let only = ProcessInfo.processInfo.environment["RENDER_ONLY"].flatMap { $0.isEmpty ? nil : $0.split(separator: ",").map(String.init) }
        let directory = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        XCTAssertTrue(RenderCatalog.facesRegistered, "the Red Hat faces are not registered")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for item in RenderCatalog.all where only?.contains(where: { item.name.hasPrefix($0) }) ?? true {
            let size = item.size ?? Self.size
            let styles: [UIUserInterfaceStyle] =
                item.theme.map { $0.brightnesses.count == 1 ? [$0.brightnesses[0] == .dark ? .dark : .light] : [.light, .dark] }
                ?? [.light, .dark]
            for style in styles {
                for (suffix, text) in [("", DynamicTypeSize.large), ("-ax5", .accessibility5)] {
                    let journal = await PreviewJournal.model(item.seed)
                    await item.prepare?(journal)
                    let view = RenderCatalog.host(item, journal: journal, text: text)
                    let window = UIWindow(windowScene: scene)
                    window.frame = CGRect(origin: .zero, size: size)
                    window.overrideUserInterfaceStyle = style
                    let host = UIHostingController(rootView: view)
                    window.rootViewController = host
                    window.isHidden = false
                    // The same insets whichever simulator hosts the window.
                    let insets =
                        item.size == nil ? Self.insets
                        : item.size == RenderCase.proMax ? UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0) : .zero
                    host.additionalSafeAreaInsets = UIEdgeInsets(
                        top: insets.top - window.safeAreaInsets.top, left: 0,
                        bottom: insets.bottom - window.safeAreaInsets.bottom, right: 0)
                    window.layoutIfNeeded()
                    try await Task.sleep(for: .milliseconds(250))
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 2
                    format.preferredRange = .standard
                    format.opaque = true
                    let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    let name = "\(item.name)-\(style == .dark ? "dark" : "light")\(suffix).png"
                    try XCTUnwrap(image.pngData()).write(to: directory.appendingPathComponent(name))
                    XCTAssertFalse(Self.blank(image), "\(name) drew nothing: its journal no longer holds what the page shows")
                    window.isHidden = true
                    journal.close()
                }
            }
        }
    }

    /// One flat colour all over.
    private static func blank(_ image: UIImage) -> Bool {
        let (w, h) = (60, 130)
        var pixels = [UInt8](repeating: 0, count: w * h)
        return pixels.withUnsafeMutableBytes { bytes in
            guard let drawn = image.cgImage,
                let context = CGContext(
                    data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return true }
            context.draw(drawn, in: CGRect(x: 0, y: 0, width: w, height: h))
            return Int(bytes.max() ?? 0) - Int(bytes.min() ?? 0) < 6
        }
    }
}
