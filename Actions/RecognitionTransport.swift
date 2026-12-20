import Foundation
import ImageIO
import UniformTypeIdentifiers

enum RecognitionTransport {
    struct Page: Codable { let image: String; let lines: [OCRLine]; let barcodes: [DetectedBarcode] }
    struct Manifest: Codable { let pages: [Page]; let text: String; let notice: String?; let total: Int }
    static func write(_ report: RecognitionReport, folder: URL) throws -> [URL] {
        var pages: [Page] = [], images: [URL] = []
        for (index, page) in report.pages.enumerated() {
            try Task.checkCancellation()
            let url = folder.appendingPathComponent("preview-\(index).png")
            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw ScanError.exportFailed }
            CGImageDestinationAddImage(destination, page.image, nil)
            guard CGImageDestinationFinalize(destination) else { throw ScanError.exportFailed }
            pages.append(.init(image: url.lastPathComponent, lines: page.lines, barcodes: page.barcodes)); images.append(url)
        }
        let manifest = folder.appendingPathComponent("recognition.json")
        try JSONEncoder().encode(Manifest(pages: pages, text: report.text, notice: report.languageNotice, total: report.totalPages)).write(to: manifest)
        return [manifest] + images
    }
    static func read(_ url: URL) throws -> RecognitionReport {
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url))
        let pages = try manifest.pages.map { page -> RecognitionPage in
            let imageURL = url.deletingLastPathComponent().appendingPathComponent(page.image)
            guard imageURL.deletingLastPathComponent() == url.deletingLastPathComponent(),
                  let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { throw ScanError.unreadable }
            return RecognitionPage(image: image, lines: page.lines, barcodes: page.barcodes)
        }
        return RecognitionReport(pages: pages, languageNotice: manifest.notice, completeText: manifest.text, totalPages: manifest.total)
    }
}
