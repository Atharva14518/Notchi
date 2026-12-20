import Foundation
import PDFKit
import ImageIO
import UniformTypeIdentifiers

enum PDFActions {
    private static func open(_ url: URL) throws -> PDFDocument {
        try PDFSource.open(url)
    }
    static func merge(_ urls: [URL], destination: URL, progress: ActionProgress.Reporter) throws {
        guard urls.count >= 2 else { throw ActionError.failed(String(localized: "Select at least two PDFs with ⌘-click.")) }
        guard let output = CGContext(destination as CFURL, mediaBox: nil, nil) else { throw ScanError.exportFailed }
        defer { output.closePDF() }
        for (index, url) in urls.enumerated() {
            try autoreleasepool {
                let document = try open(url)
                for p in 0..<document.pageCount {
                    try Task.checkCancellation()
                    try autoreleasepool {
                        guard let page = document.page(at: p), let ref = page.pageRef else { throw ScanError.unreadable }
                        // Preserve links and selectable text. Interactive forms
                        // require a dedicated structural merger, never flatten silently.
                        guard page.annotations.allSatisfy({ $0.type == "Link" && $0.url != nil }) else {
                            throw ActionError.failed(String(localized: "Interactive PDF needs Preview"))
                        }
                        var box = ref.getBoxRect(.mediaBox)
                        if abs(ref.rotationAngle % 180) == 90 { box.size = CGSize(width: box.height, height: box.width) }
                        box.origin = .zero
                        output.beginPDFPage([kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary)
                        let transform = ref.getDrawingTransform(.mediaBox, rect: box, rotate: 0, preserveAspectRatio: true)
                        output.saveGState(); output.concatenate(transform); output.drawPDFPage(ref); output.restoreGState()
                        for annotation in page.annotations { if let url = annotation.url { output.setURL(url as CFURL, for: annotation.bounds.applying(transform)) } }
                        output.endPDFPage()
                    }
                    progress.yield(.init(fraction: (Double(index) + Double(p + 1) / Double(document.pageCount)) / Double(urls.count), message: String(localized: "Page \(p + 1)/\(document.pageCount)")))
                }
            }
        }
    }
    static func split(_ source: URL, folder: URL, progress: ActionProgress.Reporter) throws -> [URL] {
        let document = try open(source)
        var outputs: [URL] = []
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            let url = folder.appendingPathComponent(String(format: String(localized: "Page %03d.pdf"), index + 1))
            try autoreleasepool {
                guard let page = document.page(at: index)?.copy() as? PDFPage else { throw ScanError.unreadable }
                let output = PDFDocument(); output.insert(page, at: 0)
                guard output.write(to: url) else { throw ScanError.exportFailed }
            }
            outputs.append(url)
            progress.yield(.init(fraction: Double(index + 1) / Double(document.pageCount), message: String(localized: "splitting page \(index + 1)…")))
        }
        return outputs
    }
    static func extractText(_ source: URL, destination: URL, progress: ActionProgress.Reporter) throws {
        let document = try open(source)
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        var foundText = false
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            try autoreleasepool {
                let text = document.page(at: index)?.string ?? ""
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { foundText = true }
                if index > 0 { try output.write(contentsOf: Data("\n\n".utf8)) }
                try output.write(contentsOf: Data(text.utf8))
            }
            progress.yield(.init(fraction: Double(index + 1) / Double(document.pageCount), message: String(localized: "reading page \(index + 1)…")))
        }
        guard foundText else {
            throw ActionError.failed(String(localized: "This PDF has no selectable text. Scanned pages need OCR first."))
        }
    }
}
