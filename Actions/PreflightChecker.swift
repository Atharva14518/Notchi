import Foundation
import ImageIO
import CoreGraphics
import AVFoundation
import Darwin

enum WorkClass: String, Codable, Sendable { case smooth, heavy, blocked }
struct PreflightReport: Codable, Sendable {
    let kind: Limits.Kind
    let bytes: Int64
    var pages: Int = 0
    var pixels: Int64 = 0
    var duration: Double? = nil
    var classification: WorkClass
    var reason: String? = nil
    var detail: String? = nil
    var requiredDisk: Int64 = 0
    var lowMemory = false
    var estimatedSeconds: Double? = nil
    var estimate: String {
        guard let seconds = estimatedSeconds else { return String(localized: "Estimate unavailable") }
        return seconds < 60 ? String(localized: "About \(max(1, Int(seconds.rounded()))) sec") : String(localized: "About \(max(1, Int(ceil(seconds / 60)))) min")
    }
}
struct PreflightError: LocalizedError {
    let report: PreflightReport
    var errorDescription: String? { report.reason ?? String(localized: "Action unavailable") }
}

actor ThroughputHistory {
    static let shared = ThroughputHistory()
    private func key(_ action: String, _ kind: Limits.Kind) -> String { "notchi.throughput.\(kind.rawValue).\(action)" }
    func estimate(action: String, kind: Limits.Kind, bytes: Int64) -> Double? {
        let rate = UserDefaults.standard.double(forKey: key(action, kind))
        return rate > 0 ? Double(bytes) / rate : nil
    }
    func record(action: String, kind: Limits.Kind, bytes: Int64, seconds: Double) {
        guard bytes > 0, seconds > 0 else { return }
        let name = key(action, kind), old = UserDefaults.standard.double(forKey: name), rate = Double(bytes) / seconds
        UserDefaults.standard.set(old > 0 ? (old * Double(Limits.timingSamples - 1) + rate) / Double(Limits.timingSamples) : rate, forKey: name)
    }
}

actor PreflightChecker {
    static let shared = PreflightChecker()
    static func classify(kind: Limits.Kind, bytes: Int64, pages: Int = 0, pixels: Int64 = 0,
                         available: Int64? = nil, writes: Bool = true, allowHeavy: Bool = true,
                         lowMemory: Bool = false) -> PreflightReport {
        let limit = Limits.files[kind]!
        let heavy = bytes > limit.smoothMax || (kind == .pdf && pages > Limits.pdfSmoothPages) || (kind == .image && pixels > Limits.imageTileThreshold)
        var report = PreflightReport(kind: kind, bytes: bytes, pages: pages, pixels: pixels,
                                    classification: heavy ? .heavy : .smooth, lowMemory: lowMemory)
        if bytes > limit.heavyMax || (kind == .image && pixels > Limits.imageMaxPixels) {
            report.classification = .blocked; report.reason = String(localized: "Too large for this action")
            report.detail = kind == .image && pixels > Limits.imageMaxPixels ? String(localized: "\(Limits.imageMaxPixels / Limits.MB) megapixels maximum") : String(localized: "Limit \(Limits.label(limit.heavyMax))")
        } else if heavy && !allowHeavy {
            report.classification = .blocked; report.reason = String(localized: "Large files are off")
            report.detail = String(localized: "Enable in Actions settings")
        } else if writes {
            let needed = Int64(ceil(Double(max(0, bytes)) * Limits.diskMultiplier))
            report.requiredDisk = needed
            if let available, available < needed + Limits.diskReserve {
                report.classification = .blocked; report.reason = String(localized: "Not enough disk space")
                report.detail = String(localized: "Need \(Limits.label(needed + Limits.diskReserve)) free")
            }
        }
        // Memory pressure selects bounded/isolated paths, never a full bitmap.
        return report
    }
    func inspect(_ item: ShelfItem, action: NativeFileAction, output: URL = FileManager.default.temporaryDirectory,
                 allowHeavy: Bool = true) async throws -> PreflightReport {
        try Task.checkCancellation()
        let kind = Limits.kind(item)
        if action.isReferenceOnly { return .init(kind: kind, bytes: item.size ?? 0, classification: .smooth) }
        let batch: [ShelfItem]
        switch action.operation {
        case .mergePDFs(let items): batch = items
        case .scanPDF(let urls, _): batch = urls.map { ShelfItem(url: $0) }
        default: batch = []
        }
        if batch.count > 1 {
            var reports: [PreflightReport] = []
            for input in batch {
                reports.append(try await inspect(input, action: NativeFileAction(operation: .zip), output: output, allowHeavy: true))
            }
            let disk = try output.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            var result = Self.classify(kind: kind, bytes: reports.reduce(0) { $0 + $1.bytes },
                pages: reports.reduce(0) { $0 + $1.pages }, pixels: reports.map(\.pixels).max() ?? 0,
                available: disk, allowHeavy: allowHeavy, lowMemory: Self.memoryPressure())
            result.estimatedSeconds = await ThroughputHistory.shared.estimate(action: action.id, kind: kind, bytes: result.bytes)
            if result.classification == .blocked { throw PreflightError(report: result) }
            return result
        }
        try FileAvailability.requireLocal(item.url)
        var bytes = try CompressionPolicy.bytes(item.url)
        if item.isDirectory { bytes = try directoryBytes(item.url) }
        var pages = 0, pixels: Int64 = 0
        if kind == .image, let source = CGImageSourceCreateWithURL(item.url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? NSNumber, let height = properties[kCGImagePropertyPixelHeight] as? NSNumber {
            pixels = width.int64Value.multipliedReportingOverflow(by: height.int64Value).overflow ? Int64.max : width.int64Value * height.int64Value
        }
        if kind == .pdf, bytes <= Limits.files[kind]!.heavyMax { pages = autoreleasepool { CGPDFDocument(item.url as CFURL)?.numberOfPages ?? 0 } }
        let disk = try output.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        var result = Self.classify(kind: kind, bytes: bytes, pages: pages, pixels: pixels, available: disk, allowHeavy: allowHeavy, lowMemory: Self.memoryPressure())
        if (kind == .video || kind == .audio), bytes <= Limits.files[kind]!.heavyMax,
           let duration = try? await AVURLAsset(url: item.url).load(.duration) {
            let seconds = CMTimeGetSeconds(duration)
            if seconds.isFinite && seconds > 0 { result.duration = seconds }
        }
        result.estimatedSeconds = await ThroughputHistory.shared.estimate(action: action.id, kind: kind, bytes: bytes)
        if result.classification == .blocked { throw PreflightError(report: result) }
        return result
    }
    private func directoryBytes(_ root: URL) throws -> Int64 {
        var bytes: Int64 = 0
        if let entries = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]) {
            for case let url as URL in entries {
                try Task.checkCancellation()
                let v = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
                if v.isRegularFile == true && v.isSymbolicLink != true { bytes += Int64(v.fileSize ?? 0) }
                if bytes > Limits.files[.other]!.heavyMax { break }
            }
        }
        return bytes
    }
    nonisolated static func memoryPressure() -> Bool {
        var free: UInt32 = 100, size = MemoryLayout<UInt32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &free, &size, nil, 0) == 0 else { return false }
        return free >= 2
    }
}
