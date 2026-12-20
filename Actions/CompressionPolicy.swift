import Foundation
import CryptoKit
import OSLog
import Darwin

enum CompressionPolicy {
    static func bytes(_ url: URL) throws -> Int64 { Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
    static func accepts(before: Int64, after: Int64) -> Bool { after > 0 && Double(after) < Double(before) * 0.97 }
    private static let attribute = "com.notchi.compressed.sha256"
    private static let logger = Logger(subsystem: "com.notchi.Notchi", category: "Compression")
    // Stage names are constants, never user filenames, paths, contents or URLs.
    static func record(_ stage: String, bytes: Int64) { logger.info("stage=\(stage, privacy: .public) bytes=\(bytes, privacy: .public)") }
    static func marker(_ url: URL) -> String? {
        let count = getxattr(url.path, attribute, nil, 0, 0, 0)
        guard count == 64 else { return nil }
        var data = [UInt8](repeating: 0, count: count)
        guard getxattr(url.path, attribute, &data, count, 0, 0) == count else { return nil }
        return String(bytes: data, encoding: .utf8)
    }
    static func digest(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url); defer { try? file.close() }
        var hash = SHA256()
        while try autoreleasepool(invoking: { () throws -> Bool in
            guard let data = try file.read(upToCount: Limits.hashBlock), !data.isEmpty else { return false }
            try Task.checkCancellation(); hash.update(data: data); return true
        }) { }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    static func wasCompressed(_ url: URL) throws -> Bool {
        guard let value = marker(url) else { return false }
        return value == (try digest(url))
    }
    static func mark(_ url: URL) throws {
        let value = try digest(url)
        let status = value.withCString { setxattr(url.path, attribute, $0, 64, 0, 0) }
        guard status == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
    static func unchanged(_ source: URL, message: String = String(localized: "Already small")) throws -> ActionResult {
        let size = try bytes(source)
        return ActionResult(beforeBytes: size, afterBytes: size, message: message, hasSizeComparison: false, unchangedURL: source)
    }
    /// The only exit for compression outputs. Never publish a candidate until
    /// it is validated, measured, and marked. Original data is never written.
    static func finish(source: URL, candidate: URL?, message: String = String(localized: "Done")) throws -> ActionResult {
        try Task.checkCancellation()
        let before = try bytes(source)
        guard let candidate else { return try unchanged(source) }
        let after = try bytes(candidate)
        record("final", bytes: after)
        guard accepts(before: before, after: after) else {
            try FileManager.default.removeItem(at: candidate)
            return try unchanged(source)
        }
        try mark(candidate)
        return ActionResult(outputs: [candidate], beforeBytes: before, afterBytes: after, message: message)
    }
}
