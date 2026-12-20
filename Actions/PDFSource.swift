import Foundation
import PDFKit

enum PDFSource {
    static func open(_ url: URL) throws -> PDFDocument {
        try FileAvailability.requireLocal(url)
        guard let document = PDFDocument(url: url) else { throw ActionError.failed(String(localized: "PDF unreadable")) }
        guard !document.isLocked else { throw ActionError.failed(String(localized: "PDF needs a password")) }
        guard document.pageCount > 0 else { throw ActionError.failed(String(localized: "PDF has no pages")) }
        return document
    }
}
