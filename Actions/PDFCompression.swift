import AppKit
import PDFKit
import Quartz
import ImageIO
import UniformTypeIdentifiers
import CoreText

enum PDFCompression {
    struct Candidate { let url: URL; let rasterized: Bool }
    static func candidates(_ source: URL, in folder: URL, preset: QualityPreset,
                           progress: ActionProgress.Reporter) async throws -> [Candidate] {
        let original = try PDFSource.open(source)
        if (try CompressionPolicy.bytes(source)) >= Limits.pdfStreamingBytes || original.pageCount > Limits.pdfStreamingPages {
            return try incremental(original, in: folder, preset: preset, progress: progress)
        }
        var results: [Candidate] = []
        func save(_ document: PDFDocument, name: String, options: [PDFDocumentWriteOption: Any] = [:], rasterized: Bool = false) throws -> URL? {
            try Task.checkCancellation()
            let url = folder.appendingPathComponent(name + ".pdf")
            guard document.write(to: url, withOptions: options), valid(url, against: original) else {
                try? FileManager.default.removeItem(at: url); return nil
            }
            CompressionPolicy.record(name, bytes: try CompressionPolicy.bytes(url))
            results.append(Candidate(url: url, rasterized: rasterized)); return url
        }
        progress.yield(.init(fraction: 0.02, message: String(localized: "Structure")))
        // PDFKit's native structural rewrite; it does not expose qpdf's object
        // stream/unused-object controls. No extra binary or AGPL code is bundled.
        _ = try save(original, name: "structure")
        var bases: [(PDFDocument, String)] = [(original, "hybrid")]
        let filterURL = URL(fileURLWithPath: "/System/Library/Filters/Reduce File Size.qfilter")
        if FileManager.default.fileExists(atPath: filterURL.path), let filter = QuartzFilter(url: filterURL),
           let url = try save(original, name: "quartz", options: [PDFDocumentWriteOption(rawValue: "QuartzFilter"): filter]),
           let document = PDFDocument(url: url) { bases.append((document, "quartz-hybrid")) }
        for (baseIndex, pair) in bases.enumerated() {
            let (base, name) = pair
            let hybrid = PDFDocument()
            var flattened = false
            for index in 0..<base.pageCount {
                try Task.checkCancellation()
                progress.yield(.init(fraction: 0.1 + 0.85 * (Double(baseIndex) + Double(index) / Double(base.pageCount)) / Double(bases.count), message: String(localized: "Pages")))
                guard let page = base.page(at: index), let copy = page.copy() as? PDFPage else { throw ActionError.failed(String(localized: "Page unreadable")) }
                // Never flatten existing selectable text, vectors, annotations,
                // links or forms. Only image-only pages can benefit from OCR.
                if page.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false,
                   page.annotations.isEmpty, let ref = page.pageRef, let dictionary = ref.dictionary, containsImage(dictionary),
                   let image = raster(ref, dpi: preset.pdfDPI) {
                    let single = PDFDocument(); single.insert(copy, at: 0)
                    let originalBytes = single.dataRepresentation()?.count ?? 0
                    let jpegURL = folder.appendingPathComponent("page.jpg")
                    defer { try? FileManager.default.removeItem(at: jpegURL) }
                    if let encoder = CGImageDestinationCreateWithURL(jpegURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
                        CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: preset.pdfQuality] as CFDictionary)
                        if CGImageDestinationFinalize(encoder), let src = CGImageSourceCreateWithURL(jpegURL as CFURL, nil),
                           let compressed = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                            // OCR is cancellable and bounded by the same watchdog
                            // used for scanning. Failure leaves this original page.
                            do {
                                let text = try await ScanVisionWorker.shared.recognize(.file(jpegURL), mode: .text)
                                let data = try pageData(compressed, size: displayBounds(ref).size, lines: text.pages.flatMap(\.lines))
                                if data.count < Int(Double(originalBytes) * 0.75), let pdf = PDFDocument(data: data), let rasterPage = pdf.page(at: 0) {
                                    hybrid.insert(rasterPage, at: hybrid.pageCount); flattened = true; continue
                                }
                            } catch is CancellationError { throw CancellationError() }
                            catch { /* A strategy failing must not fail the entire file. */ }
                        }
                    }
                }
                hybrid.insert(copy, at: hybrid.pageCount)
            }
            if flattened { _ = try save(hybrid, name: name, rasterized: true) }
        }
        return results
    }
    static func valid(_ url: URL, against original: PDFDocument) -> Bool {
        guard let doc = PDFDocument(url: url), !doc.isLocked, doc.pageCount == original.pageCount else { return false }
        for i in 0..<doc.pageCount {
            guard let p = doc.page(at: i), p.pageRef != nil, p.annotations.count == original.page(at: i)?.annotations.count else { return false }
            let a = original.page(at: i)?.bounds(for: .mediaBox).size ?? .zero, b = p.bounds(for: .mediaBox).size
            guard abs(a.width - b.width) < 1, abs(a.height - b.height) < 1 else { return false }
            let text = original.page(at: i)?.string ?? ""
            if !text.isEmpty && p.string != text { return false }
        }
        return true
    }
    /// One native vector/text-preserving pass. No page image collection, OCR
    /// loop, or whole-document PDFKit rewrite. Quartz recompresses embedded
    /// images as the output context writes each page to disk.
    private static func incremental(_ original: PDFDocument, in folder: URL, preset: QualityPreset,
                                    progress: ActionProgress.Reporter) throws -> [Candidate] {
        let target = folder.appendingPathComponent("incremental.pdf")
        guard let output = CGContext(target as CFURL, mediaBox: nil, nil) else { throw ActionError.failed(String(localized: "PDF output unavailable")) }
        let properties: [AnyHashable: Any] = ["Name": "Notchi compression", "FilterType": 1,
            "Domains": ["Applications": true], "FilterData": ["ColorSettings": ["ImageSettings": [
                "Compression Quality": preset.pdfQuality, "ImageCompression": "ImageJPEGCompress",
                "ImageScaleSettings": ["ImageResolution": preset.pdfDPI, "ImageScaleInterpolate": true,
                                       "ImageSizeMax": Limits.pdfMaxRasterDimension, "ImageSizeMin": 0]
            ]]]]
        guard let filter = QuartzFilter(properties: properties), filter.apply(to: output) else {
            output.closePDF(); throw ActionError.failed(String(localized: "PDF filter unavailable"))
        }
        do {
            for index in 0..<original.pageCount {
                try Task.checkCancellation()
                try autoreleasepool {
                    guard let page = original.page(at: index), let ref = page.pageRef else { throw ActionError.failed(String(localized: "Page unreadable")) }
                    // Link annotations can be retained with the public context
                    // API. Refuse unsupported interactive features honestly.
                    guard page.annotations.allSatisfy({ $0.type == "Link" && $0.url != nil }) else {
                        throw ActionError.failed(String(localized: "Interactive PDF needs Preview"))
                    }
                    var box = displayBounds(ref)
                    let data = Data(bytes: &box, count: MemoryLayout<CGRect>.size)
                    output.beginPDFPage([kCGPDFContextMediaBox: data] as CFDictionary)
                    let transform = ref.getDrawingTransform(.mediaBox, rect: box, rotate: 0, preserveAspectRatio: true)
                    if page.annotations.isEmpty, (page.string ?? "").isEmpty,
                       imageOnly(ref), let bitmap = raster(ref, dpi: preset.pdfDPI) {
                        // Only image-painting pages may use a bounded raster.
                        // Text, vector paths, forms and links retain native drawing.
                        let jpeg = folder.appendingPathComponent("page.jpg")
                        defer { try? FileManager.default.removeItem(at: jpeg) }
                        guard let encoder = CGImageDestinationCreateWithURL(jpeg as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw ScanError.exportFailed }
                        CGImageDestinationAddImage(encoder, bitmap, [kCGImageDestinationLossyCompressionQuality: preset.pdfQuality] as CFDictionary)
                        guard CGImageDestinationFinalize(encoder), let source = CGImageSourceCreateWithURL(jpeg as CFURL, nil),
                              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw ScanError.exportFailed }
                        output.draw(image, in: box)
                    } else {
                        output.saveGState(); output.concatenate(transform); output.drawPDFPage(ref); output.restoreGState()
                    }
                    for annotation in page.annotations { if let url = annotation.url { output.setURL(url as CFURL, for: annotation.bounds.applying(transform)) } }
                    output.endPDFPage()
                }
                progress.yield(.init(fraction: 0.85 * Double(index + 1) / Double(original.pageCount), message: String(localized: "Page \(index + 1)/\(original.pageCount)")))
            }
            output.closePDF(); filter.remove(from: output)
            guard let check = PDFDocument(url: target), check.pageCount == original.pageCount else {
                try? FileManager.default.removeItem(at: target); return []
            }
            for index in 0..<original.pageCount {
                try Task.checkCancellation()
                let valid = autoreleasepool { () -> Bool in
                    guard let a = original.page(at: index), let b = check.page(at: index), let ar = a.pageRef, let br = b.pageRef else { return false }
                    let left = displayBounds(ar), right = displayBounds(br)
                    return abs(left.width - right.width) < 1 && abs(left.height - right.height) < 1
                        && a.string == b.string && a.annotations.count == b.annotations.count
                }
                guard valid else {
                    // Quartz can change Unicode mappings or extraction order.
                    // Keep the original; do not label an unsafe rewrite "small".
                    try? FileManager.default.removeItem(at: target); return []
                }
                progress.yield(.init(fraction: 0.85 + 0.14 * Double(index + 1) / Double(original.pageCount), message: String(localized: "Checking \(index + 1)/\(original.pageCount)")))
            }
            CompressionPolicy.record("incremental", bytes: try CompressionPolicy.bytes(target))
            return [Candidate(url: target, rasterized: false)]
        } catch { output.closePDF(); try? FileManager.default.removeItem(at: target); throw error }
    }
    /// Scan actual PDF paint operators, not just absence of selectable text:
    /// outlined text, vector drawings, shading and Form XObjects must stay native.
    static func imageOnly(_ page: CGPDFPage) -> Bool {
        guard let table = CGPDFOperatorTableCreate() else { return false }
        let state = PDFRasterSafety()
        for op in ["BT", "S", "s", "f", "F", "f*", "B", "B*", "b", "b*", "sh", "BI", "d0", "d1"] {
            CGPDFOperatorTableSetCallback(table, op, { scanner, raw in
                guard let raw else { return }
                Unmanaged<PDFRasterSafety>.fromOpaque(raw).takeUnretainedValue().unsafe = true
                CGPDFScannerStop(scanner)
            })
        }
        CGPDFOperatorTableSetCallback(table, "Do", { scanner, raw in
            guard let raw else { return }
            let state = Unmanaged<PDFRasterSafety>.fromOpaque(raw).takeUnretainedValue()
            var name: UnsafePointer<CChar>?, stream: CGPDFStreamRef?, subtype: UnsafePointer<CChar>?
            if CGPDFScannerPopName(scanner, &name), let name,
               let object = CGPDFContentStreamGetResource(CGPDFScannerGetContentStream(scanner), "XObject", name),
               CGPDFObjectGetValue(object, .stream, &stream), let stream,
               let dictionary = CGPDFStreamGetDictionary(stream), CGPDFDictionaryGetName(dictionary, "Subtype", &subtype),
               let subtype, String(cString: subtype) == "Image" { state.images += 1 }
            else { state.unsafe = true; CGPDFScannerStop(scanner) }
        })
        let scanner = CGPDFScannerCreate(CGPDFContentStreamCreateWithPage(page), table, Unmanaged.passUnretained(state).toOpaque())
        _ = CGPDFScannerScan(scanner)
        return !state.unsafe && state.images > 0
    }
    private static func containsImage(_ dictionary: CGPDFDictionaryRef, depth: Int = 0) -> Bool {
        guard depth < 8 else { return false }
        var resources: CGPDFDictionaryRef?, objects: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources,
              CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects else { return false }
        let state = PDFImageSearch(depth)
        CGPDFDictionaryApplyFunction(objects, { _, object, raw in
            let state = Unmanaged<PDFImageSearch>.fromOpaque(raw!).takeUnretainedValue()
            var stream: CGPDFStreamRef?
            if CGPDFObjectGetValue(object, .stream, &stream), let stream, let d = CGPDFStreamGetDictionary(stream) {
                var subtype: UnsafePointer<CChar>?
                if CGPDFDictionaryGetName(d, "Subtype", &subtype), let subtype, String(cString: subtype) == "Image" { state.found = true }
                else if PDFCompression.containsImage(d, depth: state.depth + 1) { state.found = true }
            }
        }, Unmanaged.passUnretained(state).toOpaque())
        return state.found
    }
    private static func displayBounds(_ ref: CGPDFPage) -> CGRect {
        let box = ref.getBoxRect(.mediaBox)
        return CGRect(origin: .zero, size: abs(ref.rotationAngle % 180) == 90 ? CGSize(width: box.height, height: box.width) : box.size)
    }
    private static func raster(_ ref: CGPDFPage, dpi: Int) -> CGImage? {
        let bounds = displayBounds(ref), scale = CGFloat(dpi) / 72
        let w = bounds.width * scale, h = bounds.height * scale
        guard w.isFinite, h.isFinite, w > 0, h > 0, w <= CGFloat(Limits.pdfMaxRasterDimension), h <= CGFloat(Limits.pdfMaxRasterDimension),
              let c = CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: Int(w), height: Int(h)))
        c.concatenate(ref.getDrawingTransform(.mediaBox, rect: CGRect(x: 0, y: 0, width: Int(w), height: Int(h)), rotate: 0, preserveAspectRatio: true))
        c.drawPDFPage(ref); return c.makeImage()
    }
    private static func pageData(_ image: CGImage, size: CGSize, lines: [OCRLine]) throws -> Data {
        let data = NSMutableData(); var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: data), let c = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw ScanError.exportFailed }
        c.beginPDFPage(nil); c.draw(image, in: box)
        for line in lines {
            let text = CTLineCreateWithAttributedString(NSAttributedString(string: line.text, attributes: [.font: NSFont.systemFont(ofSize: 12)]))
            let glyphs = CTLineGetBoundsWithOptions(text, [.useGlyphPathBounds])
            guard glyphs.width > 0, glyphs.height > 0 else { continue }
            let target = CGRect(x: line.bounds.minX * size.width, y: line.bounds.minY * size.height, width: line.bounds.width * size.width, height: line.bounds.height * size.height)
            c.saveGState(); let sx = target.width / glyphs.width, sy = target.height / glyphs.height
            c.translateBy(x: target.minX - glyphs.minX * sx, y: target.minY - glyphs.minY * sy); c.scaleBy(x: sx, y: sy)
            c.textMatrix = .identity; c.textPosition = .zero; c.setTextDrawingMode(.invisible); CTLineDraw(text, c); c.restoreGState()
        }
        c.endPDFPage(); c.closePDF(); return data as Data
    }
}

private final class PDFImageSearch { var found = false; let depth: Int; init(_ depth: Int) { self.depth = depth } }
private final class PDFRasterSafety { var unsafe = false; var images = 0 }
