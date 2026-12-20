import XCTest
import PDFKit
import ImageIO
import AVFoundation
import AppKit
import CoreText

final class CompressionEngineTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private var fixtures: URL { root.appendingPathComponent("Tests/Fixtures") }
    private func run(_ file: URL, preset: QualityPreset, engine: SmartCompressionEngine) async throws -> ActionResult {
        let (_, reporter) = AsyncStream<ActionProgress>.makeStream(bufferingPolicy: .bufferingNewest(1))
        defer { reporter.finish() }
        return try await engine.compress(ShelfItem(url: file), preset: preset, progress: reporter)
    }
    func testCorpusAllPresetsValidateShrinkPreserveOriginalsAndRejectSecondCompression() async throws {
        let engine = SmartCompressionEngine(resourceDirectory: root.appendingPathComponent("Resources"))
        let files = ["text-heavy.pdf", "scanned.pdf", "vector-slides.pdf", "large.jpg", "screenshot.png", "photo.heic", "video.mp4", "audio.wav", "images.docx", "images.pptx", "archive.zip", "optimized.pdf"]
        var rows = ["file,preset,before,after,saved_percent,state"]
        for file in files {
            let source = fixtures.appendingPathComponent(file)
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "Generate fixtures first: \(file)")
            let original = try CompressionPolicy.digest(source), before = try CompressionPolicy.bytes(source)
            for preset in QualityPreset.allCases {
                let result = try await run(source, preset: preset, engine: engine)
                defer { if let output = result.outputs.first { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) } }
                XCTAssertEqual(result.beforeBytes, before)
                XCTAssertLessThanOrEqual(result.afterBytes, before, "\(file) / \(preset)")
                XCTAssertEqual(try CompressionPolicy.digest(source), original)
                XCTAssertNil(CompressionPolicy.marker(source))
                if let output = result.outputs.first {
                    XCTAssertTrue(CompressionPolicy.accepts(before: before, after: result.afterBytes))
                    XCTAssertTrue(try CompressionPolicy.wasCompressed(output))
                    switch ShelfItem(url: output).kind {
                    case .pdf:
                        let inputPDF = try XCTUnwrap(PDFDocument(url: source))
                        XCTAssertTrue(PDFCompression.valid(output, against: inputPDF))
                    case .image: XCTAssertTrue(ImageCompression.valid(output))
                    case .video, .audio: let playable = try await AVURLAsset(url: output).load(.isPlayable); XCTAssertTrue(playable)
                    default:
                        if ArchiveCompression.officeExtensions.contains(output.pathExtension) {
                            XCTAssertNoThrow(try ArchiveCompression.validateOffice(output, extension: output.pathExtension))
                        } else { XCTAssertFalse(try ArchiveCompression.entries(output).isEmpty) }
                    }
                    let second = try await run(output, preset: preset, engine: engine)
                    XCTAssertTrue(second.outputs.isEmpty)
                    XCTAssertEqual(second.message, String(localized: "Already compressed"))
                    XCTAssertEqual(second.unchangedURL, output)
                } else {
                    XCTAssertEqual(result.unchangedURL, source)
                    XCTAssertNil(result.comparison)
                }
                let percent = SizeComparison(before: before, after: result.afterBytes).percent
                let row = "\(file),\(preset.rawValue),\(before),\(result.afterBytes),\(percent),\(result.outputs.isEmpty ? result.message : "Smaller")"
                rows.append(row); print("COMPRESSION_BENCHMARK \(row)")
            }
        }
        try (rows.joined(separator: "\n") + "\n").write(to: root.appendingPathComponent("build/compression-benchmark.csv"), atomically: true, encoding: .utf8)
    }
    func testOneMBTextPDFRegressionNeverRasterizesOrLosesText() async throws {
        let source = fixtures.appendingPathComponent("text-heavy.pdf")
        let before = try CompressionPolicy.bytes(source)
        XCTAssertGreaterThan(before, 900_000); XCTAssertLessThan(before, 1_200_000)
        let result = try await run(source, preset: .balanced, engine: SmartCompressionEngine(resourceDirectory: root.appendingPathComponent("Resources")))
        defer { if let output = result.outputs.first { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) } }
        XCTAssertLessThanOrEqual(result.afterBytes, before)
        let output = try XCTUnwrap(result.outputs.first ?? result.unchangedURL)
        XCTAssertEqual(PDFDocument(url: output)?.string, PDFDocument(url: source)?.string)
    }
    func testPDFPaintInspectionProtectsVectorsAndTextFromRasterization() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        var bounds = CGRect(x: 0, y: 0, width: 300, height: 300)
        let imageContext = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        imageContext.setFillColor(CGColor(gray: 0.5, alpha: 1)); imageContext.fill(bounds)
        let image = try XCTUnwrap(imageContext.makeImage())
        let output = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &bounds, nil))
        for index in 0..<3 {
            output.beginPDFPage(nil); output.draw(image, in: bounds)
            if index == 1 { output.strokeEllipse(in: CGRect(x: 20, y: 20, width: 200, height: 200)) }
            if index == 2 {
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Keep selectable text", attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 16, nil)]))
                output.textPosition = CGPoint(x: 10, y: 100); CTLineDraw(line, output)
            }
            output.endPDFPage()
        }
        output.closePDF()
        let doc = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertTrue(PDFCompression.imageOnly(try XCTUnwrap(doc.page(at: 0)?.pageRef)))
        XCTAssertFalse(PDFCompression.imageOnly(try XCTUnwrap(doc.page(at: 1)?.pageRef)))
        XCTAssertFalse(PDFCompression.imageOnly(try XCTUnwrap(doc.page(at: 2)?.pageRef)))
    }
    func testStrictThreePercentGateAndTamperedMarker() throws {
        XCTAssertFalse(CompressionPolicy.accepts(before: 1000, after: 1000))
        XCTAssertFalse(CompressionPolicy.accepts(before: 1000, after: 970))
        XCTAssertTrue(CompressionPolicy.accepts(before: 1000, after: 969))
        XCTAssertFalse(CompressionPolicy.accepts(before: 1000, after: 0))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("compressed".utf8).write(to: file); try CompressionPolicy.mark(file)
        XCTAssertTrue(try CompressionPolicy.wasCompressed(file))
        try Data("changed externally".utf8).write(to: file)
        XCTAssertFalse(try CompressionPolicy.wasCompressed(file))
    }
    func testOfficeArchiveRejectsTraversalSymlinksEncryptionAndExpansionBombs() throws {
        func entry(name: String, mode: UInt32 = 0, flags: UInt16 = 0, expanded: UInt32 = 1) -> Data {
            var data = Data()
            func u16(_ n: UInt16) { var v = n.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
            func u32(_ n: UInt32) { var v = n.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
            let bytes = Data(name.utf8)
            u32(0x02014b50); u16(0x0314); u16(20); u16(flags); u16(0); u16(0); u16(0)
            u32(0); u32(1); u32(expanded); u16(UInt16(bytes.count)); u16(0); u16(0); u16(0); u16(0); u32(mode << 16); u32(0); data.append(bytes)
            let centralLength = data.count
            u32(0x06054b50); u16(0); u16(0); u16(1); u16(1); u32(UInt32(centralLength)); u32(0); u16(0)
            return data
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        defer { try? FileManager.default.removeItem(at: url) }
        for data in [entry(name: "../escape"), entry(name: "/absolute"), entry(name: "symlink", mode: 0xa1ff), entry(name: "encrypted", flags: 1), entry(name: "huge", expanded: UInt32.max)] {
            try data.write(to: url); XCTAssertThrowsError(try ArchiveCompression.entries(url))
        }
    }
    func testCompressionMediaRatesNeverExceedSourceOrUpscale() throws {
        let info = MediaInfo(duration: 10, hasVideo: true, hasAudio: true, width: 640, height: 360, videoBitrate: 300_000, audioBitrate: 48_000)
        for preset in QualityPreset.allCases {
            let plan = try MediaPlanner.command(operation: .compress(preset), info: info)
            let i = try XCTUnwrap(plan.arguments.firstIndex(of: "-b:v"))
            XCTAssertLessThanOrEqual(try XCTUnwrap(Int(plan.arguments[i+1])), 270_000)
            let a = try XCTUnwrap(plan.arguments.firstIndex(of: "-b:a"))
            XCTAssertLessThanOrEqual(try XCTUnwrap(Int(plan.arguments[a+1])), 48_000)
            XCTAssertTrue(plan.arguments.contains { $0.contains("min(") })
        }
    }
    func testInvalidPDFAndImageReturnActionableErrorsWithoutChangingInput() async throws {
        let engine = SmartCompressionEngine()
        for ext in ["pdf", "png"] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).\(ext)")
            defer { try? FileManager.default.removeItem(at: url) }
            let data = Data("not a document".utf8); try data.write(to: url)
            do { _ = try await run(url, preset: .tiny, engine: engine); XCTFail("Must reject damaged input") } catch { XCTAssertFalse(error.localizedDescription.isEmpty) }
            XCTAssertEqual(try Data(contentsOf: url), data)
        }
    }

    func testTransparentPNGKeepsAlphaAndOrientationAndNoGainAddsNoCard() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("alpha.png")
        let c = try XCTUnwrap(CGContext(data: nil, width: 128, height: 96, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.clear(CGRect(x: 0, y: 0, width: 128, height: 96))
        c.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.5)); c.fill(CGRect(x: 20, y: 20, width: 60, height: 40))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(source as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(c.makeImage()), [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let candidates = try ImageCompression.candidates(source, in: folder, preset: .tiny, allowConversion: true)
        XCTAssertFalse(candidates.isEmpty)
        for candidate in candidates {
            XCTAssertEqual(candidate.pathExtension, "png")
            let decoded = try XCTUnwrap(CGImageSourceCreateWithURL(candidate as CFURL, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
            XCTAssertEqual(image.width, 96); XCTAssertEqual(image.height, 128)
            XCTAssertTrue([CGImageAlphaInfo.last, .first, .premultipliedLast, .premultipliedFirst].contains(image.alphaInfo))
        }
    }

    func testImageOnlyPDFGetsSearchableLayerWithoutTouchingOriginal() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("scan.pdf")
        let c = try XCTUnwrap(CGContext(data: nil, width: 1800, height: 2400, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1800, height: 2400))
        let pixels = try XCTUnwrap(c.data).assumingMemoryBound(to: UInt8.self)
        var noise: UInt32 = 1281
        for y in 0..<2400 { for x in 0..<1800 {
            noise = 1664525 &* noise &+ 1013904223
            let value = UInt8(245 + noise % 11), i = y * c.bytesPerRow + x * 4
            pixels[i] = value; pixels[i+1] = value; pixels[i+2] = value
        } }
        c.textPosition = CGPoint(x: 120, y: 2100)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "NOTCHI SEARCHABLE DOCUMENT", attributes: [.font: NSFont.systemFont(ofSize: 65)])), c)
        var box = CGRect(x: 0, y: 0, width: 540, height: 720)
        let pdf = try XCTUnwrap(CGContext(source as CFURL, mediaBox: &box, nil))
        pdf.beginPDFPage(nil); pdf.draw(try XCTUnwrap(c.makeImage()), in: box); pdf.endPDFPage(); pdf.closePDF()
        let original = try CompressionPolicy.digest(source)
        let (_, reporter) = AsyncStream<ActionProgress>.makeStream(bufferingPolicy: .bufferingNewest(1)); defer { reporter.finish() }
        let candidates = try await PDFCompression.candidates(source, in: folder, preset: .balanced, progress: reporter)
        let hybrid = try XCTUnwrap(candidates.first(where: \.rasterized))
        XCTAssertTrue((PDFDocument(url: hybrid.url)?.string ?? "").contains("SEARCHABLE"))
        XCTAssertEqual(try CompressionPolicy.digest(source), original)
    }

    @MainActor
    func testNoGainSuccessDoesNotAddNewShelfCardAndCancelWorksForNativeJobs() async throws {
        let store = ShelfStore(persistence: MemoryShelfPersistence()); defer { store.shutdown() }
        let source = fixtures.appendingPathComponent("optimized.pdf")
        store.add([source]); let item = try XCTUnwrap(store.files.first)
        let coordinator = ActionCoordinator()
        let result = try await coordinator.execute(NativeFileAction(operation: .compressPDF(.best)), item: item, store: store)
        XCTAssertTrue(result.outputs.isEmpty); XCTAssertEqual(store.files.count, 1)
        XCTAssertEqual(coordinator.job?.phase, .success); XCTAssertNil(coordinator.outputURL)
        coordinator.dismissResult(); XCTAssertNil(coordinator.job)
        coordinator.run(NativeFileAction(operation: .compressPDF(.tiny)), item: item, store: store)
        coordinator.cancel()
        XCTAssertFalse(coordinator.isBusy); XCTAssertEqual(coordinator.job?.phase, .cancelled)
    }
}
