import Engine
import SwiftUI
import UIKit

/// The report as a PDF in a folder of its own under the temporary directory. The folder goes as soon as the share
/// sheet answers or the report closes, so no copy outlives the person's tap.
struct ReportFile {
    let folder: URL
    let url: URL

    /// One `ImageRenderer` call a page into one PDF context.
    @MainActor static func write(_ data: ReportData, paper: ReportOptions.Paper) throws -> ReportFile {
        discardAll()
        let folder = FileManager.default.temporaryDirectory.appending(path: "report-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "penchant-report-\(data.made.text).pdf")
        var box = CGRect(x: 0, y: 0, width: paper.size.width, height: paper.size.height)
        let info = [kCGPDFContextTitle as String: "Penchant report", kCGPDFContextCreator as String: "Penchant"]
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, info as CFDictionary) else {
            try? FileManager.default.removeItem(at: folder)
            throw CocoaError(.fileWriteUnknown)
        }
        let sheets = ReportSheet.pages(data, paper: paper)
        for (i, sheet) in sheets.enumerated() {
            let renderer = ImageRenderer(
                content: ReportPage(data: data, sheet: sheet, number: i + 1, of: sheets.count, paper: paper))
            renderer.render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        return ReportFile(folder: folder, url: url)
    }

    func discard() { try? FileManager.default.removeItem(at: folder) }

    /// Every report folder left behind, as by a quit while the share sheet was up.
    static func discardAll() {
        let temporary = FileManager.default.temporaryDirectory
        let left = (try? FileManager.default.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)) ?? []
        for url in left where url.lastPathComponent.hasPrefix("report-") { try? FileManager.default.removeItem(at: url) }
    }
}

/// The system share sheet over whatever is on screen; `done` runs once it answers, shared or not.
@MainActor enum ShareSheet {
    static func present(_ url: URL, done: @escaping () -> Void) { present([url], done: done) }

    static func present(_ items: [Any], done: @escaping () -> Void) {
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in done() }
        guard
            let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
        else {
            done()
            return
        }
        var top = root
        while let next = top.presentedViewController { top = next }
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 0, height: 0)
        }
        top.present(sheet, animated: true)
    }
}
