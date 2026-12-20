import Foundation
import AVFoundation

actor SmartCompressionEngine {
    static let shared = SmartCompressionEngine()
    private let runner: FFmpegRunner
    init(resourceDirectory: URL? = Bundle.main.resourceURL) { runner = FFmpegRunner(resourceDirectory: resourceDirectory) }

    func compress(_ item: ShelfItem, preset: QualityPreset, allowConversion: Bool = false,
                  archiveOnly: Bool = false, progress: ActionProgress.Reporter) async throws -> ActionResult {
        try Task.checkCancellation()
        try FileAvailability.requireLocal(item.url)
        guard FileManager.default.isReadableFile(atPath: item.url.path) else { throw ActionError.failed(String(localized: "File access denied")) }
        if try CompressionPolicy.wasCompressed(item.url) { return try CompressionPolicy.unchanged(item.url, message: String(localized: "Already compressed")) }
        try OutputSafety.preflight(at: FileManager.default.temporaryDirectory, expectedBytes: try CompressionPolicy.bytes(item.url))
        let folder = JobWorkspace.resultFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var retained: URL?
        defer {
            if let retained {
                for url in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where url.lastPathComponent != retained.lastPathComponent { try? FileManager.default.removeItem(at: url) }
            } else { try? FileManager.default.removeItem(at: folder) }
        }
        CompressionPolicy.record("input", bytes: try CompressionPolicy.bytes(item.url))
        var candidates: [URL] = [], flattened = Set<URL>()
        let ext = item.url.pathExtension.lowercased()
        if archiveOnly && !item.isDirectory && ["zip", "gz", "bz2", "xz", "7z", "rar", "dmg"].contains(ext) {
            return try CompressionPolicy.unchanged(item.url, message: String(localized: "Already compressed"))
        }
        if archiveOnly || item.isDirectory {
            progress.yield(.init(fraction: nil, message: String(localized: "Archive")))
            candidates = [try await ArchiveCompression.zip(item.url, folder: folder)]
        } else {
            switch item.kind {
            case .image:
                progress.yield(.init(fraction: 0.1, message: String(localized: "Images")))
                candidates = try autoreleasepool { try ImageCompression.candidates(item.url, in: folder, preset: preset, allowConversion: allowConversion) }
            case .pdf:
                let results = try await PDFCompression.candidates(item.url, in: folder, preset: preset, progress: progress)
                candidates = results.map(\.url); flattened = Set(results.filter(\.rasterized).map(\.url))
            case .video, .audio:
                let info = try await runner.inspect(item.url)
                let limit = preset == .tiny ? 64_000 : (preset == .balanced ? 96_000 : 128_000)
                let videoLimit = preset == .tiny ? 600_000 : (preset == .balanced ? 1_500_000 : 4_000_000)
                let height = preset == .tiny ? 480 : (preset == .balanced ? 720 : 1080)
                if info.hasVideo && info.videoBitrate > 0 && info.videoBitrate <= videoLimit && info.width <= height * 16 / 9 && info.height <= height {
                    return try CompressionPolicy.unchanged(item.url, message: String(localized: "Already efficient"))
                }
                if !info.hasVideo && info.audioBitrate > 0 && info.audioBitrate <= limit {
                    return try CompressionPolicy.unchanged(item.url, message: String(localized: "Already efficient"))
                }
                let command = try MediaPlanner.command(operation: .compress(preset), info: info)
                let url = folder.appendingPathComponent("media." + command.format.rawValue)
                _ = try await runner.run(input: item.url, output: url, command: command, progress: progress)
                guard try await AVURLAsset(url: url).load(.isPlayable) else { throw ActionError.failed(String(localized: "Media output unreadable")) }
                let verified = try await runner.inspect(url)
                guard abs(verified.duration - info.duration) < max(0.2, info.duration * 0.01), verified.hasVideo == info.hasVideo,
                      !info.hasAudio || verified.hasAudio else { throw ActionError.failed(String(localized: "Media output incomplete")) }
                candidates = [url]
            default:
                if ArchiveCompression.officeExtensions.contains(ext) {
                    candidates = [try await ArchiveCompression.office(item.url, folder: folder, preset: preset, progress: progress)]
                } else if ["zip", "gz", "bz2", "xz", "7z", "rar", "dmg", "mp3", "aac"].contains(ext) {
                    return try CompressionPolicy.unchanged(item.url, message: String(localized: "Already compressed"))
                } else { candidates = [try await ArchiveCompression.zip(item.url, folder: folder)] }
            }
        }
        try Task.checkCancellation()
        let best = try candidates.sorted { try CompressionPolicy.bytes($0) < CompressionPolicy.bytes($1) }.first
        guard let best else {
            if item.kind == .pdf { return try CompressionPolicy.unchanged(item.url, message: String(localized: "No safe reduction")) }
            throw ActionError.failed(String(localized: "No safe compression found"))
        }
        let output = folder.appendingPathComponent(item.url.deletingPathExtension().lastPathComponent + "-compressed." + best.pathExtension)
        try FileManager.default.moveItem(at: best, to: output)
        let result: ActionResult
        if item.isDirectory {
            // Folder size is not its directory inode size. Explicit ZIP of a
            // folder remains an archive operation, not a byte-saving claim.
            result = ActionResult(outputs: [output], afterBytes: try CompressionPolicy.bytes(output), hasSizeComparison: false)
        } else {
            result = try CompressionPolicy.finish(source: item.url, candidate: output,
                message: (ExecutionContext.report?.pixels ?? 0) > Limits.imageBitmapMaxPixels ? String(localized: "Downsampled for safe export") : flattened.contains(best) ? String(localized: "Scans made searchable") : String(localized: "Done"))
        }
        retained = result.outputs.first
        progress.yield(.init(fraction: 1, message: result.message))
        return result
    }
}
