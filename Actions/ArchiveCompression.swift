import Foundation

enum ArchiveCompression {
    static let officeExtensions: Set<String> = ["docx", "pptx", "xlsx"]
    /// Central-directory inspection precedes extraction. Reject traversal,
    /// symlinks, encrypted entries, ZIP64 and oversized archives, not just ../.
    static func entries(_ url: URL) throws -> [String] { try inspect(url).names }
    private static func inspect(_ url: URL) throws -> (names: [String], expandedBytes: Int64) {
        let handle = try FileHandle(forReadingFrom: url); defer { try? handle.close() }
        let fileSize = try handle.seekToEnd()
        guard fileSize >= 22 else { throw ActionError.failed(String(localized: "Archive unreadable")) }
        let tailLength = min(fileSize, 65_557)
        try handle.seek(toOffset: fileSize - tailLength)
        let tail = try handle.read(upToCount: Int(tailLength)) ?? Data()
        func short(_ data: Data, _ p: Int) -> Int { Int(data[p]) | Int(data[p+1]) << 8 }
        func long(_ data: Data, _ p: Int) -> Int { short(data, p) | short(data, p+2) << 16 }
        let record = stride(from: tail.count - 22, through: 0, by: -1).first { long(tail, $0) == 0x06054b50 && $0 + 22 + short(tail, $0+20) == tail.count }
        guard let record, short(tail,record+4) == 0, short(tail,record+6) == 0,
              short(tail,record+8) == short(tail,record+10), short(tail,record+10) < Limits.archiveMaxEntries else {
            throw ActionError.failed(String(localized: "Archive too complex"))
        }
        let count = short(tail,record+10), location = long(tail,record+16), length = long(tail,record+12)
        guard length <= Limits.archiveDirectoryBytes, UInt64(location) + UInt64(length) == fileSize - tailLength + UInt64(record) else {
            throw ActionError.failed(String(localized: "Archive unreadable"))
        }
        try handle.seek(toOffset: UInt64(location))
        let data = try handle.read(upToCount: length) ?? Data()
        guard data.count == length else { throw ActionError.failed(String(localized: "Archive unreadable")) }
        func u16(_ p: Int) -> Int { short(data, p) }
        func u32(_ p: Int) -> Int { long(data, p) }
        let start = 0, end = data.count
        var offset = start, total: Int64 = 0, names: [String] = []
        for _ in 0..<count {
            try Task.checkCancellation()
            guard offset >= 0, offset + 46 <= end, u32(offset) == 0x02014b50 else { throw ActionError.failed(String(localized: "Archive unreadable")) }
            let nameLength = u16(offset+28), extra = u16(offset+30), comment = u16(offset+32), size = u32(offset+24)
            guard offset + 46 + nameLength + extra + comment <= end,
                  u16(offset+8) & 1 == 0, [0, 8].contains(u16(offset+10)), size != 0xffffffff,
                  ((u32(offset+38) >> 16) & 0xf000) != 0xa000,
                  let name = String(data: data[offset+46..<offset+46+nameLength], encoding: .utf8),
                  !name.hasPrefix("/"), !name.contains("\\"), !name.contains("\0"),
                  !name.split(separator: "/").contains(".."), !names.contains(name) else {
                throw ActionError.failed(String(localized: "Unsafe archive"))
            }
            total += Int64(size)
            guard total <= Limits.archiveExpandedMax else { throw ActionError.failed(String(localized: "Archive too large")) }
            names.append(name); offset += 46 + nameLength + extra + comment
        }
        guard offset == end else { throw ActionError.failed(String(localized: "Archive unreadable")) }
        return (names, total)
    }
    static func validateOffice(_ url: URL, extension ext: String) throws {
        let names = try entries(url)
        let required = ext == "docx" ? "word/document.xml" : (ext == "pptx" ? "ppt/presentation.xml" : "xl/workbook.xml")
        guard names.contains("[Content_Types].xml"), names.contains("_rels/.rels"), names.contains(required) else {
            throw ActionError.failed(String(localized: "Office file unreadable"))
        }
    }
    static func office(_ source: URL, folder: URL, preset: QualityPreset, progress: ActionProgress.Reporter) async throws -> URL {
        let ext = source.pathExtension.lowercased()
        try validateOffice(source, extension: ext)
        try OutputSafety.preflight(at: folder, expectedBytes: try inspect(source).expandedBytes)
        let work = folder.appendingPathComponent("package", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        _ = try await command("/usr/bin/unzip", ["-qq", source.path, "-d", work.path])
        let files = (FileManager.default.enumerator(at: work, includingPropertiesForKeys: [.isRegularFileKey])?.allObjects as? [URL] ?? [])
            .filter { ["jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }
        for (i, image) in files.enumerated() {
            try Task.checkCancellation()
            progress.yield(.init(fraction: 0.1 + 0.7 * Double(i) / Double(max(1, files.count)), message: String(localized: "Images")))
            let staging = folder.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: staging) }
            let candidates = try autoreleasepool { try ImageCompression.candidates(image, in: staging, preset: preset, allowConversion: false) }
            if let best = try candidates.sorted(by: { try CompressionPolicy.bytes($0) < CompressionPolicy.bytes($1) }).first,
               try CompressionPolicy.accepts(before: CompressionPolicy.bytes(image), after: CompressionPolicy.bytes(best)) {
                // Only an extracted working copy is replaced; names and formats
                // remain unchanged, preserving Office content-type relationships.
                try FileManager.default.removeItem(at: image); try FileManager.default.copyItem(at: best, to: image)
            }
        }
        progress.yield(.init(fraction: 0.85, message: String(localized: "Archive")))
        let output = folder.appendingPathComponent("office." + ext)
        _ = try await command("/usr/bin/zip", ["-q", "-9", "-r", output.path, "."], directory: work)
        try validateOffice(output, extension: ext)
        _ = try await command("/usr/bin/unzip", ["-tqq", output.path])
        return output
    }
    static func zip(_ source: URL, folder: URL) async throws -> URL {
        let output = folder.appendingPathComponent("archive.zip")
        _ = try await command("/usr/bin/zip", ["-q", "-9", "-r", "-y", output.path, "--", source.lastPathComponent], directory: source.deletingLastPathComponent())
        _ = try await command("/usr/bin/unzip", ["-tqq", output.path])
        return output
    }
    private static func command(_ executable: String, _ arguments: [String], directory: URL? = nil) async throws -> Data {
        let process = MediaProcess(executable: URL(fileURLWithPath: executable), arguments: arguments, captureOutput: true, directory: directory)
        do { return try await withTaskCancellationHandler { try await process.execute() } onCancel: { process.cancel() } }
        catch is CancellationError { throw CancellationError() }
        catch let error as MediaError {
            if case .engine = error { throw ActionError.failed(String(localized: "Couldn’t archive. Check file access and disk space.")) }
            throw error
        }
    }
}
